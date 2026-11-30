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
            :good_rounds => TYPING_GOOD_ROUNDS,
            :good_accuracy => TYPING_GOOD_ACCURACY,
            :first_name => @session_user[:first_name],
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
        assert(%w(drill words).include?(data[:mode]))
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

    # a teacher sets a student's level (the student's page)
    post '/api/typing/set_level' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email, :level], :types => { :level => Integer })
        assert(@@user_info[data[:email]] && !@@user_info[data[:email]][:teacher])
        assert(data[:level].between?(1, TYPING_LEVELS.size))
        set_typing_level(data[:email], data[:level])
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
        end
        io.puts "<p class='sp-typing-facts'>Freie Tasten: #{h.(typing_keys_label(level))}#{has_role ? '' : ' (ohne die Rolle »Tipptrainer« lässt sich der Trainer nicht öffnen)'}</p>"
        io.puts "<div class='sp-typing-level'><label for='ti_sp_typing_level'>Stufe</label><select class='form-control' id='ti_sp_typing_level'>"
        TYPING_LEVELS.each_with_index do |keys, i|
            label = keys.map { |k| k == '⇧' ? 'Großbuchstaben' : k }.join(' ')
            io.puts "<option value='#{i + 1}'#{i + 1 == level ? ' selected' : ''}>#{i + 1}: #{h.(label)}</option>"
        end
        io.puts "</select><button type='button' class='btn btn-secondary' id='bu_sp_typing_level'>Stufe setzen</button></div>"
        io.puts "</div>"
    end
end
