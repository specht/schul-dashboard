# Tipptrainer (/typing, typing.html, typing_trainer.js): ten-finger typing in
# short rounds for students with the role CAN_USE_TYPING (teachers may try it).
# The keys come in pairs (TYPING_LEVELS); a round mixes letter drills and real
# words from the keys unlocked so far, more of the keys someone misses or is
# slow on. After three good rounds in a row the next pair opens by itself; a
# teacher can set the level on the student's page (include/schueler_seite.rb).
#
# Stored per round: numbers only – when, level, kind, how many characters, how
# long, how many right at the first try, errors and time per key. Never what
# was typed. Shown: this school year.
require_relative '../typing_rules'

class Main < Sinatra::Base
    TYPING_LEVELS = TypingRules::LEVELS
    TYPING_GOOD_ROUNDS = TypingRules::GOOD_ROUNDS
    TYPING_GOOD_ACCURACY = TypingRules::GOOD_ACCURACY
    # minutes a day, set by a teacher on the student's page
    TYPING_GOALS = [10, 15, 20, 30, 45, 60].freeze
    TYPING_DEFAULT_GOAL = 30

    def typing_allowed?
        user_with_role_logged_in?(:can_use_typing) || teacher_logged_in?
    end

    def this_is_a_page_for_typing
        redirect "#{WEB_ROOT}/", 303 unless typing_allowed?
        ''
    end

    def typing_since
        @@config[:first_school_day].to_s
    end

    def typing_rounds(email)
        neo4j_query(<<~END_OF_QUERY, :email => email, :since => Date.parse(typing_since).to_time.to_i).map { |x| TypingRules.round(x['r']) }
            MATCH (r:TypingRound)-[:BY]->(u:User {email: $email})
            WHERE r.ts >= $since
            RETURN r
            ORDER BY r.ts DESC
            LIMIT 2000;
        END_OF_QUERY
    end

    # [level, since]: the level and when it was set (by moving up or by a
    # teacher) – only rounds since then count for the next keys
    def typing_level_since(email)
        row = neo4j_query(<<~END_OF_QUERY, :email => email).first || {}
            MATCH (u:User {email: $email})
            RETURN u.typing_level AS level, u.typing_level_since AS since;
        END_OF_QUERY
        level = row['level'].to_i
        [level.between?(1, TYPING_LEVELS.size) ? level : 1, row['since'].to_i]
    end

    def typing_level(email)
        typing_level_since(email).first
    end

    def typing_goal(email)
        goal = (neo4j_query(<<~END_OF_QUERY, :email => email).first || {})['goal'].to_i
            MATCH (u:User {email: $email})
            RETURN u.typing_goal AS goal;
        END_OF_QUERY
        TYPING_GOALS.include?(goal) ? goal : TYPING_DEFAULT_GOAL
    end

    def set_typing_level(email, level)
        neo4j_query(<<~END_OF_QUERY, :email => email, :level => level, :since => Time.now.to_i)
            MATCH (u:User {email: $email})
            SET u.typing_level = $level, u.typing_level_since = $since;
        END_OF_QUERY
    end

    def typing_state(email)
        level, since = typing_level_since(email)
        TypingRules.summary(typing_rounds(email), level, Date.today, since)
    end

    # what typing.html hands to typing_trainer.js
    def typing_page_data
        assert(typing_allowed?)
        {
            :levels => TYPING_LEVELS,
            :stages => TypingRules::STAGES,
            :fluent_stage => TypingRules::FLUENT_STAGE,
            :milestones => TypingRules::MILESTONES,
            :targets => (1..TYPING_LEVELS.size).map { |l| TypingRules.target(l) },
            :good_rounds => TYPING_GOOD_ROUNDS,
            :good_accuracy => TYPING_GOOD_ACCURACY,
            :test_ms => TypingRules::TEST_MS,
            :first_name => @session_user[:first_name],
            :goal => typing_goal(@session_user[:email]),
            :state => typing_state(@session_user[:email]),
        }.to_json.gsub('</', '<\/')
    end

    post '/api/typing/round' do
        assert(typing_allowed?)
        data = parse_request_data(:required_keys => [:level, :mode, :chars, :ms, :first_ok, :errors, :times],
                                  :types => { :level => Integer, :chars => Integer, :ms => Integer, :first_ok => Integer,
                                              :errors => Hash, :times => Hash },
                                  :max_body_length => 16 * 1024,
                                  :max_value_lengths => { :mode => 10 })
        level, since = typing_level_since(@session_user[:email])
        assert(data[:level] == level, 'level changed')
        assert(TypingRules::MODES.include?(data[:mode]))
        assert(data[:chars].between?(1, 2000) && data[:ms].between?(500, 30 * 60_000) && data[:first_ok].between?(0, data[:chars]))
        # per key: a character (or ' '), small numbers only
        errors = data[:errors].select { |k, v| k.to_s.size.between?(1, 2) && v.is_a?(Integer) && v.between?(0, 2000) }
        times = data[:times].select { |k, v| k.to_s.size.between?(1, 2) && v.is_a?(Array) && v.size == 2 && v.all? { |x| x.is_a?(Integer) && x.between?(0, 30 * 60_000) } }
        assert(errors.size <= 80 && times.size <= 80)
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :ts => Time.now.to_i, :level => level, :mode => data[:mode], :chars => data[:chars], :ms => data[:ms], :first_ok => data[:first_ok], :errors => errors.to_json, :times => times.to_json)
            MATCH (u:User {email: $email})
            CREATE (r:TypingRound {ts: $ts, level: $level, mode: $mode, chars: $chars, ms: $ms, first_ok: $first_ok, errors: $errors, times: $times})-[:BY]->(u);
        END_OF_QUERY
        rounds = typing_rounds(@session_user[:email])
        up = TypingRules.level_up?(rounds, level, since)
        if up
            level += 1
            set_typing_level(@session_user[:email], level)
            since = Time.now.to_i
        end
        respond(:ok => true, :level_up => up, :state => TypingRules.summary(rounds, level, Date.today, since))
    end

    # a teacher sets a student's level and daily goal (the student's page);
    # the same level again keeps the good rounds so far
    post '/api/typing/set_level' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email, :level], :optional_keys => [:goal],
                                  :types => { :level => Integer, :goal => Integer })
        assert(@@user_info[data[:email]] && !@@user_info[data[:email]][:teacher])
        assert(data[:level].between?(1, TYPING_LEVELS.size))
        set_typing_level(data[:email], data[:level]) if data[:level] != typing_level(data[:email])
        if data.include?(:goal)
            assert(TYPING_GOALS.include?(data[:goal]))
            neo4j_query(<<~END_OF_QUERY, :email => data[:email], :goal => data[:goal])
                MATCH (u:User {email: $email})
                SET u.typing_goal = $goal;
            END_OF_QUERY
        end
        respond(:ok => true)
    end

    def typing_keys_label(level)
        TYPING_LEVELS.first(level).flatten.map { |k| k == '⇧' ? 'Großbuchstaben' : k }.join(' ')
    end

    # the student's page: practice, progress, weak keys, the level to set
    def print_typing_for_student(io, email)
        require_teacher!
        has_role = user_has_role(email, :can_use_typing)
        rounds = typing_rounds(email)
        return if !has_role && rounds.empty?
        level, since = typing_level_since(email)
        s = TypingRules.summary(rounds, level, Date.today, since)
        h = ->(x) { CGI.escapeHTML(x.to_s) }
        io.puts "<h4>Tippen</h4>"
        io.puts "<div class='sp-typing' data-email='#{h.(email)}'>"
        if rounds.empty?
            io.puts "<p class='sp-none'>Noch keine Runde im Tipptrainer (/typing).</p>"
        else
            last = rounds.first
            facts = []
            facts << "#{s[:rounds]} #{s[:rounds] == 1 ? 'Runde' : 'Runden'} in diesem Schuljahr"
            facts << "zuletzt am #{Date.parse(last[:date]).strftime('%d.%m.')}"
            facts << "#{s[:streak]} #{s[:streak] == 1 ? 'Tag' : 'Tage'} in Folge" if s[:streak] > 1
            facts << "Bestleistung #{s[:best_apm]} Anschläge pro Minute"
            io.puts "<p class='sp-typing-facts'>#{facts.join(', ')}.</p>"
            weak = s[:keys].select { |_, v| v[:n] >= 8 }.sort_by { |_, v| -v[:error_rate] }.first(5).select { |_, v| v[:error_rate] >= 0.05 }
            unless weak.empty?
                io.puts "<p class='sp-typing-facts'>Noch unsicher: #{weak.map { |k, v| "#{h.(k == ' ' ? 'Leertaste' : k)} (#{(v[:error_rate] * 100).round} % Fehler)" }.join(', ')}</p>"
            end
            io.puts "<div class='sp-scroll'><table class='table table-sm sp-typing-days'>"
            io.puts "<thead><tr><th>Tag</th><th class='sp-num'>Minuten</th><th class='sp-num'>Runden</th><th class='sp-num'>Anschläge/Min.</th><th class='sp-num'>Richtig</th></tr></thead><tbody>"
            s[:days].first(14).each do |d|
                day = Date.parse(d[:date])
                io.puts "<tr><td>#{%w(So Mo Di Mi Do Fr Sa)[day.wday]}, #{day.strftime('%d.%m.')}</td><td class='sp-num'>#{d[:minutes].to_s.sub('.', ',')}</td><td class='sp-num'>#{d[:rounds]}</td><td class='sp-num'>#{d[:apm]}</td><td class='sp-num'>#{(d[:accuracy] * 100).round} %</td></tr>"
            end
            io.puts "</tbody></table></div>"
            # the typing test: three minutes, mixed words – comparable over the year
            unless s[:tests].empty?
                io.puts "<p class='sp-typing-facts'>Tipptests (je 3 Minuten, gemischte Wörter):</p>"
                io.puts "<div class='sp-scroll'><table class='table table-sm sp-typing-tests'>"
                io.puts "<thead><tr><th>Tag</th><th class='sp-num'>Stufe</th><th class='sp-num'>Anschläge/Min.</th><th class='sp-num'>Richtig</th></tr></thead><tbody>"
                s[:tests].first(12).each do |t|
                    io.puts "<tr><td>#{Date.parse(t[:date]).strftime('%d.%m.')}</td><td class='sp-num'>#{t[:level]}</td><td class='sp-num'>#{t[:apm]}</td><td class='sp-num'>#{(t[:accuracy] * 100).round} %</td></tr>"
                end
                io.puts "</tbody></table></div>"
            end
            extra = []
            games = s[:games].values.sum { |g| g[:rounds] }
            extra << "#{games} #{games == 1 ? 'Spiel' : 'Spiele'}" if games > 0
            if s[:dictations][:rounds] > 0
                extra << "#{s[:dictations][:rounds]} #{s[:dictations][:rounds] == 1 ? 'Diktat' : 'Diktate'} (zuletzt #{(s[:dictations][:accuracy] * 100).round} % gleich richtig)"
            end
            io.puts "<p class='sp-typing-facts'>Außerdem: #{extra.join(', ')}. Sie zählen zur Übungszeit, nicht für die nächsten Tasten.</p>" unless extra.empty?
        end
        # the way: every step with its keys, where she is, how it went
        io.puts "<p class='sp-typing-facts'>Lernweg#{has_role ? '' : ' (ohne die Rolle »Tipptrainer« lässt sich der Trainer nicht öffnen)'}:</p>"
        io.puts "<div class='sp-scroll'><table class='table table-sm sp-typing-way'>"
        io.puts "<thead><tr><th class='sp-num'>Stufe</th><th>Tasten</th><th>Stand</th><th class='sp-num'>Runden</th><th class='sp-num'>Minuten</th><th class='sp-num'>Beste Anschläge/Min.</th><th class='sp-num'>Richtig</th></tr></thead><tbody>"
        TypingRules::STAGES.each do |name, first, last|
            io.puts "<tr class='sp-typing-stage'><td></td><td colspan='6'>#{h.(name)}</td></tr>"
            (first..last).each do |lv|
                keys = TYPING_LEVELS[lv - 1].map { |k| k == '⇧' ? 'Großbuchstaben' : k }.join(' ')
                st = s[:levels][lv]
                state = if lv < level
                    'geschafft'
                elsif lv == level
                    "jetzt: #{s[:good_in_a_row]} von #{TYPING_GOOD_ROUNDS} guten Runden, Ziel #{TypingRules.target(lv)} Anschläge/Min."
                else
                    'kommt noch'
                end
                io.puts "<tr class='sp-typing-#{lv < level ? 'done' : (lv == level ? 'now' : 'later')}'><td class='sp-num'>#{lv}</td><td>#{h.(keys)}</td><td>#{h.(state)}</td>" +
                        "<td class='sp-num'>#{st ? st[:rounds] : ''}</td><td class='sp-num'>#{st ? st[:minutes].to_s.sub('.', ',') : ''}</td>" +
                        "<td class='sp-num'>#{st ? st[:best_apm] : ''}</td><td class='sp-num'>#{st ? "#{(st[:accuracy] * 100).round} %" : ''}</td></tr>"
            end
        end
        # after the last key: speed milestones
        io.puts "<tr class='sp-typing-stage'><td></td><td colspan='6'>#{h.(TypingRules::FLUENT_STAGE)}</td></tr>"
        TypingRules::MILESTONES.each do |m|
            reached = s[:milestones].include?(m)
            at_end = level == TYPING_LEVELS.size
            io.puts "<tr class='sp-typing-#{reached ? 'done' : (at_end ? 'now' : 'later')}'><td></td><td>#{m} Anschläge/Min.</td><td>#{reached ? 'geschafft' : (at_end ? 'jetzt: mit wenig Fehlern so schnell' : 'kommt noch')}</td><td colspan='4'></td></tr>"
        end
        io.puts "</tbody></table></div>"
        io.puts "<div class='sp-typing-level'><label for='ti_sp_typing_level'>Stufe</label><select class='form-control' id='ti_sp_typing_level'>"
        TYPING_LEVELS.each_with_index do |keys, i|
            label = keys.map { |k| k == '⇧' ? 'Großbuchstaben' : k }.join(' ')
            io.puts "<option value='#{i + 1}'#{i + 1 == level ? ' selected' : ''}>#{i + 1}: #{h.(label)}</option>"
        end
        goal = typing_goal(email)
        io.puts "</select><label for='ti_sp_typing_goal'>Tagesziel</label><select class='form-control' id='ti_sp_typing_goal'>"
        TYPING_GOALS.each { |m| io.puts "<option value='#{m}'#{m == goal ? ' selected' : ''}>#{m} Minuten</option>" }
        io.puts "</select><button type='button' class='btn btn-secondary' id='bu_sp_typing_level'>Übernehmen</button></div>"
        io.puts "</div>"
    end
end
