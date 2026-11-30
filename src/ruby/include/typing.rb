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
            # admins may jump to any step of their own (to try the later ones)
            :admin => admin_logged_in?,
            :first_name => @session_user[:first_name],
            :goal => typing_goal(@session_user[:email]),
            :state => typing_state(@session_user[:email]),
        }.to_json.gsub('</', '<\/')
    end

    # the trainer as an app of its own on the iPad's home screen (Safari keeps
    # pages in full screen from typing): opens /typing without Safari's bars
    get '/typing.webmanifest' do
        content_type 'application/manifest+json'
        {
            :name => 'Tipptrainer',
            :short_name => 'Tipptrainer',
            :icons => [
                { :src => '/android-chrome-192x192.png', :sizes => '192x192', :type => 'image/png' },
                { :src => '/android-chrome-512x512.png', :sizes => '512x512', :type => 'image/png' },
            ],
            :theme_color => '#ffffff',
            :background_color => '#ffffff',
            :display => 'standalone',
            :start_url => '/typing',
            :scope => '/',
        }.to_json
    end

    post '/api/typing/round' do
        assert(typing_allowed?)
        data = parse_request_data(:required_keys => [:level, :mode, :chars, :ms, :first_ok, :errors, :times],
                                  :optional_keys => [:active_ms],
                                  :types => { :level => Integer, :chars => Integer, :ms => Integer, :first_ok => Integer,
                                              :errors => Hash, :times => Hash, :active_ms => Integer },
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
        # the time at the trainer since the round before (at least the typing time)
        active = [[data[:active_ms].to_i, 0].max, 60 * 60_000].min
        active = [active, data[:ms]].max
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :ts => Time.now.to_i, :level => level, :mode => data[:mode], :chars => data[:chars], :ms => data[:ms], :active_ms => active, :first_ok => data[:first_ok], :errors => errors.to_json, :times => times.to_json)
            MATCH (u:User {email: $email})
            CREATE (r:TypingRound {ts: $ts, level: $level, mode: $mode, chars: $chars, ms: $ms, active_ms: $active_ms, first_ok: $first_ok, errors: $errors, times: $times})-[:BY]->(u);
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

    # admins try the later steps: their own step, from the trainer's settings
    post '/api/typing/set_own_level' do
        require_admin!
        data = parse_request_data(:required_keys => [:level], :types => { :level => Integer })
        assert(data[:level].between?(1, TYPING_LEVELS.size))
        set_typing_level(@session_user[:email], data[:level])
        respond(:ok => true)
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

    # a small chart of the last 14 days for the student's page, as inline SVG
    # with the colours from the tokens: bars for the minutes (the daily goal as
    # a line) or dots for the speed (the step's target as a line); each day
    # tells its numbers on hover
    def typing_chart(days, kind, ref)
        by_date = days.to_h { |d| [d[:date], d] }
        list = (0..13).map { |i| Date.today - 13 + i }
        w, h = 560, 176
        left, right, top, bottom = 34, 64, 12, 26
        pw = w - left - right
        ph = h - top - bottom
        values = list.map do |d|
            x = by_date[d.strftime('%Y-%m-%d')]
            x ? (kind == :minutes ? x[:minutes] : x[:apm]) : nil
        end
        max = [values.compact.max || 0, ref || 0, kind == :minutes ? 10 : 20].max
        step = kind == :minutes ? 10 : 20
        max = (max / step.to_f).ceil * step
        y = ->(v) { (top + ph - v.to_f / max * ph).round(1) }
        slot = pw / 14.0
        out = StringIO.new
        title = kind == :minutes ? 'Übungszeit pro Tag in Minuten' : 'Tempo pro Tag in Anschlägen pro Minute'
        out.print "<svg class='sp-ch' viewBox='0 0 #{w} #{h}' role='img' aria-label='#{title}'>"
        [0, max / 2.0, max].each do |g|
            out.print "<line class='sp-ch-grid' x1='#{left}' x2='#{left + pw}' y1='#{y.(g)}' y2='#{y.(g)}'/>"
            out.print "<text class='sp-ch-text' x='#{left - 6}' y='#{y.(g) + 4}' text-anchor='end'>#{g.round}</text>"
        end
        days_de = %w(So Mo Di Mi Do Fr Sa)
        points = []
        list.each_with_index do |d, i|
            v = values[i]
            cx = (left + slot * i + slot / 2).round(1)
            if kind == :minutes
                if v && v > 0
                    bw = (slot * 0.62).round(1)
                    x0 = (cx - bw / 2).round(1)
                    y0 = y.(v)
                    hgt = (top + ph - y0).round(1)
                    r = [4, hgt, bw / 2].min
                    out.print "<path class='sp-ch-bar' d='M#{x0},#{top + ph} V#{(y0 + r).round(1)} Q#{x0},#{y0} #{(x0 + r).round(1)},#{y0} H#{(x0 + bw - r).round(1)} Q#{(x0 + bw).round(1)},#{y0} #{(x0 + bw).round(1)},#{(y0 + r).round(1)} V#{top + ph} Z'/>"
                end
            elsif v && v > 0
                points << [cx, y.(v), i]
            end
            label = i == 13 ? 'heute' : days_de[d.wday]
            out.print "<text class='sp-ch-text#{i == 13 ? ' sp-ch-today' : ''}' x='#{cx}' y='#{h - 6}' text-anchor='middle'>#{label}</text>"
        end
        if kind == :apm
            # a line through days next to each other, a gap where she didn't type
            points.chunk_while { |a, b| b[2] == a[2] + 1 }.each do |run|
                out.print "<polyline class='sp-ch-line' points='#{run.map { |p| "#{p[0]},#{p[1]}" }.join(' ')}'/>" if run.size > 1
            end
            points.each { |p| out.print "<circle class='sp-ch-dot' cx='#{p[0]}' cy='#{p[1]}' r='4.5'/>" }
        end
        if ref && ref > 0
            out.print "<line class='sp-ch-ref' x1='#{left}' x2='#{left + pw}' y1='#{y.(ref)}' y2='#{y.(ref)}'/>"
            out.print "<text class='sp-ch-text sp-ch-reflabel' x='#{left + pw + 6}' y='#{y.(ref) + 4}'>Ziel #{ref}</text>"
        end
        # hover: the day's numbers
        list.each_with_index do |d, i|
            x = by_date[d.strftime('%Y-%m-%d')]
            text = "#{days_de[d.wday]}, #{d.strftime('%d.%m.')}: " +
                (x ? "#{x[:minutes].to_s.sub('.', ',')} Min., #{x[:rounds]} #{x[:rounds] == 1 ? 'Runde' : 'Runden'}" +
                     (x[:apm] > 0 ? ", #{x[:apm]} Anschläge/Min., #{(x[:accuracy] * 100).round} % gleich richtig" : '') : 'nicht geübt')
            out.print "<rect class='sp-ch-hit' x='#{(left + slot * i).round(1)}' y='#{top}' width='#{slot.round(1)}' height='#{ph}'><title>#{CGI.escapeHTML(text)}</title></rect>"
        end
        out.print "</svg>"
        out.string
    end

    # the student's page: where she is, how much and how well she practises,
    # the charts of the last two weeks, the details folded; the level to set
    def print_typing_for_student(io, email)
        require_teacher!
        has_role = user_has_role(email, :can_use_typing)
        rounds = typing_rounds(email)
        return if !has_role && rounds.empty?
        level, since = typing_level_since(email)
        s = TypingRules.summary(rounds, level, Date.today, since)
        h = ->(x) { CGI.escapeHTML(x.to_s) }
        goal = typing_goal(email)
        keys_of = ->(lv) { TYPING_LEVELS[lv - 1].map { |k| k == '⇧' ? 'Großbuchstaben' : k }.join(' ') }
        stage = TypingRules::STAGES.find { |_, first, last| level.between?(first, last) }
        at_end = level == TYPING_LEVELS.size
        next_ms = TypingRules::MILESTONES.find { |m| !s[:milestones].include?(m) }
        target = at_end ? next_ms : TypingRules.target(level)
        io.puts "<h4>Tipptrainer</h4>"
        io.puts "<div class='sp-typing' data-email='#{h.(email)}'>"
        status = ["Stufe #{level} von #{TYPING_LEVELS.size}#{stage ? " (#{h.(stage[0])})" : ''}"]
        if rounds.empty?
            status << 'noch keine Runde'
        else
            last = Date.parse(rounds.first[:date])
            status << "#{s[:rounds]} #{s[:rounds] == 1 ? 'Runde' : 'Runden'} in diesem Schuljahr"
            status << "zuletzt #{last == Date.today ? 'heute' : (last == Date.today - 1 ? 'gestern' : 'am ' + last.strftime('%d.%m.'))}"
        end
        status << 'ohne die Rolle »Tipptrainer« lässt sich der Trainer nicht öffnen' unless has_role
        io.puts "<p class='sp-typing-status'>#{status.join(', ')}.</p>"
        unless rounds.empty?
            # the numbers that matter, large
            week = s[:days].select { |d| Date.parse(d[:date]) > Date.today - 7 }.sum { |d| d[:minutes] }
            figures = [
                ["#{s[:today_minutes].floor}<small> / #{goal} Min.</small>", 'heute geübt'],
                ["#{week.round}<small> Min.</small>", 'in den letzten 7 Tagen'],
                ["#{s[:recent_apm]}<small>#{target ? " / #{target}" : ''}</small>", 'Anschläge pro Minute zuletzt'],
                ["#{(s[:recent_accuracy] * 100).round}<small> %</small>", 'gleich richtig zuletzt'],
            ]
            figures << ["#{s[:streak]}", 'Tage in Folge'] if s[:streak] > 1
            io.puts "<div class='sp-ty-figures'>"
            figures.each { |v, l| io.puts "<div class='sp-ty-fig'><b>#{v}</b><span>#{l}</span></div>" }
            io.puts "</div>"
        end
        # the way: a segment per step, then the milestones
        io.puts "<div class='sp-ty-way' aria-hidden='true'>"
        firsts = TypingRules::STAGES.map { |_, f, _| f }
        (1..TYPING_LEVELS.size).each do |lv|
            cls = lv < level ? 'done' : (lv == level ? 'now' : 'later')
            io.puts "<span class='sp-ty-seg sp-ty-seg-#{cls}#{lv > 1 && firsts.include?(lv) ? ' sp-ty-seg-stage' : ''}' title='Stufe #{lv}: #{h.(keys_of.(lv))}'></span>"
        end
        TypingRules::MILESTONES.each_with_index do |m, i|
            cls = s[:milestones].include?(m) ? 'done' : (at_end && m == next_ms ? 'now' : 'later')
            io.puts "<span class='sp-ty-seg sp-ty-seg-#{cls}#{i == 0 ? ' sp-ty-seg-stage' : ''}' title='#{h.(TypingRules::FLUENT_STAGE)}: #{m} Anschläge pro Minute'></span>"
        end
        io.puts "</div>"
        allowed = (100 - TYPING_GOOD_ACCURACY * 100).round
        way = if at_end
            next_ms ? "Alle Tasten frei, jetzt flüssig schreiben: nächstes Ziel #{next_ms} Anschläge pro Minute mit höchstens #{allowed} % Fehlern." : 'Alle Tasten frei und alle Ziele geschafft.'
        else
            "Jetzt: #{h.(keys_of.(level))}, heute #{s[:good_in_a_row]} von #{TYPING_GOOD_ROUNDS} guten Runden hintereinander " +
            "(eine gute Runde: höchstens #{allowed} % Fehler und mindestens #{target} Anschläge pro Minute; die #{TYPING_GOOD_ROUNDS} müssen am selben Tag hintereinander kommen). Danach: #{h.(keys_of.(level + 1))}."
        end
        io.puts "<p class='sp-typing-facts'>#{way}</p>"
        unless rounds.empty?
            io.puts "<div class='sp-ty-charts'>"
            io.puts "<figure><figcaption>Übungszeit pro Tag, Minuten</figcaption>#{typing_chart(s[:days], :minutes, goal)}</figure>"
            io.puts "<figure><figcaption>Tempo pro Tag, Anschläge pro Minute</figcaption>#{typing_chart(s[:days], :apm, target)}</figure>"
            io.puts "</div>"
            weak = s[:keys].select { |_, v| v[:n] >= 8 }.sort_by { |_, v| -v[:error_rate] }.first(5).select { |_, v| v[:error_rate] >= 0.05 }
            unless weak.empty?
                io.puts "<p class='sp-typing-facts'>Noch unsicher: #{weak.map { |k, v| "<b class='sp-ty-key'>#{h.(k == ' ' ? 'Leertaste' : k)}</b> (#{(v[:error_rate] * 100).round} % Fehler)" }.join(', ')}.</p>"
            end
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
            io.puts "<details class='sp-ty-more'><summary>Alle Tage</summary>"
            io.puts "<div class='sp-scroll'><table class='table table-sm sp-typing-days'>"
            io.puts "<thead><tr><th>Tag</th><th class='sp-num'>Minuten</th><th class='sp-num'>Runden</th><th class='sp-num'>Anschläge/Min.</th><th class='sp-num'>Richtig</th></tr></thead><tbody>"
            s[:days].first(60).each do |d|
                day = Date.parse(d[:date])
                io.puts "<tr><td>#{%w(So Mo Di Mi Do Fr Sa)[day.wday]}, #{day.strftime('%d.%m.')}</td><td class='sp-num'>#{d[:minutes].to_s.sub('.', ',')}</td><td class='sp-num'>#{d[:rounds]}</td><td class='sp-num'>#{d[:apm] > 0 ? d[:apm] : ''}</td><td class='sp-num'>#{d[:apm] > 0 ? "#{(d[:accuracy] * 100).round} %" : ''}</td></tr>"
            end
            io.puts "</tbody></table></div></details>"
        end
        # the way: every step with its keys, where she is, how it went
        io.puts "<details class='sp-ty-more'><summary>Alle Stufen</summary>"
        io.puts "<div class='sp-scroll'><table class='table table-sm sp-typing-way'>"
        io.puts "<thead><tr><th class='sp-num'>Stufe</th><th>Tasten</th><th>Stand</th><th class='sp-num'>Runden</th><th class='sp-num'>Minuten</th><th class='sp-num'>Beste Anschläge/Min.</th><th class='sp-num'>Richtig</th></tr></thead><tbody>"
        TypingRules::STAGES.each do |name, first, last|
            io.puts "<tr class='sp-typing-stage'><td></td><td colspan='6'>#{h.(name)}</td></tr>"
            (first..last).each do |lv|
                st = s[:levels][lv]
                state = if lv < level
                    'geschafft'
                elsif lv == level
                    "jetzt: heute #{s[:good_in_a_row]} von #{TYPING_GOOD_ROUNDS} guten Runden, Ziel #{TypingRules.target(lv)} Anschläge/Min."
                else
                    'kommt noch'
                end
                io.puts "<tr class='sp-typing-#{lv < level ? 'done' : (lv == level ? 'now' : 'later')}'><td class='sp-num'>#{lv}</td><td>#{h.(keys_of.(lv))}</td><td>#{h.(state)}</td>" +
                        "<td class='sp-num'>#{st ? st[:rounds] : ''}</td><td class='sp-num'>#{st ? st[:minutes].to_s.sub('.', ',') : ''}</td>" +
                        "<td class='sp-num'>#{st ? st[:best_apm] : ''}</td><td class='sp-num'>#{st ? "#{(st[:accuracy] * 100).round} %" : ''}</td></tr>"
            end
        end
        io.puts "<tr class='sp-typing-stage'><td></td><td colspan='6'>#{h.(TypingRules::FLUENT_STAGE)}</td></tr>"
        TypingRules::MILESTONES.each do |m|
            reached = s[:milestones].include?(m)
            io.puts "<tr class='sp-typing-#{reached ? 'done' : (at_end ? 'now' : 'later')}'><td></td><td>#{m} Anschläge/Min.</td><td>#{reached ? 'geschafft' : (at_end ? 'jetzt: mit wenig Fehlern so schnell' : 'kommt noch')}</td><td colspan='4'></td></tr>"
        end
        io.puts "</tbody></table></div></details>"
        io.puts "<div class='sp-typing-level'><label for='ti_sp_typing_level'>Stufe</label><select class='form-control' id='ti_sp_typing_level'>"
        TYPING_LEVELS.each_with_index do |keys, i|
            label = keys.map { |k| k == '⇧' ? 'Großbuchstaben' : k }.join(' ')
            io.puts "<option value='#{i + 1}'#{i + 1 == level ? ' selected' : ''}>#{i + 1}: #{h.(label)}</option>"
        end
        io.puts "</select><label for='ti_sp_typing_goal'>Tagesziel</label><select class='form-control' id='ti_sp_typing_goal'>"
        TYPING_GOALS.each { |m| io.puts "<option value='#{m}'#{m == goal ? ' selected' : ''}>#{m} Minuten</option>" }
        io.puts "</select><button type='button' class='btn btn-secondary' id='bu_sp_typing_level'>Übernehmen</button></div>"
        io.puts "</div>"
    end
end
