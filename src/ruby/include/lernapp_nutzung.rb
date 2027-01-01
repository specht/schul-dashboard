# Lern-Apps, how much an app is used (doc/Lern-Apps.md, »Nutzung«): how many
# students opened it, per week, without names, from five on (below:
# »unter 5«), also per grade and per start; the teacher who registered it and
# the review see it, a teacher who gave it sees the students of her
# assignment, the review all apps at once. Teachers trying it (also in the
# student view) and the test mode don't count.
#
# Who opened it (and which starts) is kept for the running week only, so
# nobody counts twice; once the week is over only the numbers stay
# (LernAppUsage in lernapp_rules.rb: all, per grade, per start, per
# assignment), on the next start of any app or when someone looks, and after
# LERNAPP_NUTZUNG_WOCHEN weeks they go too.
#
#   (:LernAppNutzung {app, woche, n, klassen, starts, zuweisungen})
#       -[:VON {starts}]->(:User)            (VON: this week only)

class Main < Sinatra::Base
    LERNAPP_NUTZUNG_WOCHEN = 10
    LERNAPP_NUTZUNG_MIN = LernAppUsage::MIN
    # on app starts the weeks are tidied at most this often
    LERNAPP_NUTZUNG_AUFRAEUMEN_SECONDS = 600
    @@lernapp_nutzung_aufgeraeumt = 0
    @@lernapp_nutzung_mutex = Mutex.new

    # »2026-W51« (ISO weeks: sorted as text, in order)
    def self.lernapp_woche(time = Time.now)
        d = time.to_date
        format('%d-W%02d', d.cwyear, d.cweek)
    end

    # the starts the live app declares (ids)
    def lernapp_nutzung_start_ids(app_id)
        (lernapp_values_declared(app_id)['starts'] || []).map { |s| s['id'] }
    rescue StandardError
        []
    end

    # start: a start the app declares, or nil (then only that it was opened)
    def lernapp_nutzung_merken(t, start = nil)
        return if t[:test] || t[:as_teacher] || t[:ansicht]
        start = nil unless start.is_a?(String) && lernapp_nutzung_start_ids(t[:app][:id]).include?(start)
        woche = Main.lernapp_woche
        neo4j_query(<<~END_OF_QUERY, :app => t[:app][:id], :woche => woche, :email => t[:email], :start => start)
            MERGE (n:LernAppNutzung {app: $app, woche: $woche})
            WITH n
            MATCH (u:User {email: $email})
            MERGE (n)-[r:VON]->(u)
            SET r.starts = CASE
                WHEN $start IS NULL OR $start IN coalesce(r.starts, []) THEN coalesce(r.starts, [])
                ELSE coalesce(r.starts, []) + $start END;
        END_OF_QUERY
        if Time.now.to_i - @@lernapp_nutzung_aufgeraeumt > LERNAPP_NUTZUNG_AUFRAEUMEN_SECONDS
            @@lernapp_nutzung_aufgeraeumt = Time.now.to_i
            lernapp_nutzung_zusammenfassen
        end
    end

    # the numbers of these people (one week of one app)
    def lernapp_nutzung_zaehlen(app_id, rows, cache = {})
        cache[app_id] ||= {
            :start_ids => lernapp_nutzung_start_ids(app_id),
            :assignments => neo4j_query(<<~END_OF_QUERY, :app => app_id).map { |row| row['x'] },
                MATCH (x:LernAppAssignment)-[:FOR_APP]->(:LernApp {id: $app})
                RETURN x;
            END_OF_QUERY
        }
        LernAppUsage.count(rows, cache[app_id].merge(:user_info => @@user_info, :lessons_for_user => @@lessons_for_user))
    end

    # who opened it, by week: {[app, woche] => [{:email, :starts}]}; the
    # weeks that are over (vorbei) or the running one, of these apps (nil: all)
    def lernapp_nutzung_personen(vorbei, app_ids = nil)
        values = {:woche => Main.lernapp_woche, :vorbei => vorbei, :alle => app_ids.nil?, :apps => app_ids || []}
        neo4j_query(<<~END_OF_QUERY, values).group_by { |row| [row['app'], row['woche']] }
            MATCH (n:LernAppNutzung)-[r:VON]->(u:User)
            WHERE (n.woche <> $woche) = $vorbei AND ($alle OR n.app IN $apps)
            RETURN n.app AS app, n.woche AS woche, u.email AS email, r.starts AS starts;
        END_OF_QUERY
            .transform_values { |rows| rows.map { |row| {:email => row['email'], :starts => row['starts'] || []} } }
    end

    # weeks that are over: the numbers instead of who (every app); weeks
    # older than LERNAPP_NUTZUNG_WOCHEN: gone
    def lernapp_nutzung_zusammenfassen
        # one at a time: two would add the same people twice
        @@lernapp_nutzung_mutex.synchronize { lernapp_nutzung_zusammenfassen_jetzt }
    end

    def lernapp_nutzung_zusammenfassen_jetzt
        cache = {}
        lernapp_nutzung_personen(true).each do |(app, woche), rows|
            row = neo4j_query(<<~END_OF_QUERY, :app => app, :woche => woche).first
                MATCH (n:LernAppNutzung {app: $app, woche: $woche})
                RETURN n;
            END_OF_QUERY
            next unless row
            sum = LernAppUsage.add(LernAppUsage.from_node(row['n']), lernapp_nutzung_zaehlen(app, rows, cache))
            neo4j_query(<<~END_OF_QUERY, LernAppUsage.to_node(sum).merge(:app => app, :woche => woche, :emails => rows.map { |r| r[:email] }))
                MATCH (n:LernAppNutzung {app: $app, woche: $woche})
                SET n.n = $n, n.klassen = $klassen, n.starts = $starts, n.zuweisungen = $zuweisungen
                WITH n
                MATCH (n)-[r:VON]->(u:User)
                WHERE u.email IN $emails
                DELETE r;
            END_OF_QUERY
        end
        neo4j_query(<<~END_OF_QUERY, :oldest => Main.lernapp_woche(Time.now - LERNAPP_NUTZUNG_WOCHEN * 7 * 86400))
            MATCH (n:LernAppNutzung)
            WHERE n.woche <= $oldest
            DETACH DELETE n;
        END_OF_QUERY
    end

    # the last weeks of these apps (nil: all), the newest first: {app =>
    # [{:woche, :montag, :count}]}, the running week counted from who
    def lernapp_nutzung_wochen(app_ids = nil)
        lernapp_nutzung_zusammenfassen
        stored = neo4j_query(<<~END_OF_QUERY, :alle => app_ids.nil?, :apps => app_ids || [])
            MATCH (n:LernAppNutzung)
            WHERE $alle OR n.app IN $apps
            RETURN n;
        END_OF_QUERY
            .to_h { |row| [[row['n'][:app], row['n'][:woche]], LernAppUsage.from_node(row['n'])] }
        cache = {}
        lernapp_nutzung_personen(false, app_ids).each do |(app, w), rows|
            stored[[app, w]] = LernAppUsage.add(stored[[app, w]] || {}, lernapp_nutzung_zaehlen(app, rows, cache))
        end
        apps = app_ids || stored.keys.map(&:first).uniq
        apps.to_h do |app|
            weeks = (0...LERNAPP_NUTZUNG_WOCHEN).map do |i|
                time = Time.now - i * 7 * 86400
                d = time.to_date
                monday = d - (d.cwday - 1)
                {:woche => Main.lernapp_woche(time), :montag => monday.strftime('%Y-%m-%d'),
                 :count => stored[[app, Main.lernapp_woche(time)]] || {:n => 0, :klassen => {}, :starts => {}, :zuweisungen => {}}}
            end
            [app, weeks]
        end
    end

    def lernapp_nutzung_woche_json(w, n)
        {:woche => w[:woche], :montag => w[:montag]}.merge(LernAppUsage.shown(n))
    end

    # the app's teacher and the review: per week; per grade and per start over
    # the weeks shown (each student once per week)
    def lernapp_nutzung_liste(id)
        weeks = lernapp_nutzung_wochen([id])[id]
        sum = weeks.map { |w| w[:count] }.reduce { |a, b| LernAppUsage.add(a, b) }
        starts = (lernapp_values_declared(id)['starts'] rescue nil) || []
        {
            :wochen => weeks.map { |w| lernapp_nutzung_woche_json(w, w[:count][:n]) },
            :klassen => sum[:klassen].keys.sort_by(&:to_i).map { |k| {:klasse => k}.merge(LernAppUsage.shown(sum[:klassen][k])) },
            :starts => starts.map { |s| {:id => s['id'], :label => s['label']}.merge(LernAppUsage.shown(sum[:starts][s['id']])) },
        }
    end

    # the app went to one of its starts without being opened anew
    # (LernApp.opened(start) in lernapp-1.js)
    put '/api/lernapp/v1/start' do
        t = lernapp_token!
        data = parse_request_data(:required_keys => [:start], :max_body_length => 1024, :max_value_lengths => {:start => 100})
        lernapp_nutzung_merken(t, data[:start])
        content_type 'application/json'
        respond(:ok => true)
    end

    post '/api/lernapp_nutzung' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        found = require_lernapp_owner_or_reviewer!(data[:id])
        respond({:ok => true}.merge(lernapp_nutzung_liste(found[0][:id])))
    end

    # a teacher who gave it: the students of her assignment, per week since
    # she gave it (and the whole school for comparison)
    post '/api/lernapp_nutzung_zuweisung' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 64})
        row = neo4j_query(<<~END_OF_QUERY, :id => data[:id], :email => @session_user[:email]).first
            MATCH (:User {email: $email})<-[:BY]-(x:LernAppAssignment {id: $id})-[:FOR_APP]->(a:LernApp)
            RETURN x, a;
        END_OF_QUERY
        assert(row, 'not your assignment')
        x, a = row['x'], row['a']
        given = Main.lernapp_woche(Time.at(x[:created].to_i))
        weeks = lernapp_nutzung_wochen([a[:id]])[a[:id]].select { |w| w[:woche] >= given }
        respond(:ok => true, :title => a[:title], :target => lernapp_target_label(x),
                :wochen => weeks.map do |w|
                    lernapp_nutzung_woche_json(w, w[:count][:zuweisungen][x[:id]]).merge(:schule => LernAppUsage.shown(w[:count][:n]))
                end)
    end

    # the review: every active app, this week, last week and the weeks shown
    # added up
    post '/api/lernapp_nutzung_alle' do
        require_lernapp_reviewer!
        apps = neo4j_query(<<~END_OF_QUERY).map { |row| row['a'] }
            MATCH (a:LernApp {status: 'aktiv'})
            RETURN a
            ORDER BY toLower(a.title);
        END_OF_QUERY
        weeks = lernapp_nutzung_wochen(apps.map { |a| a[:id] })
        respond(:ok => true, :apps => apps.map do |a|
            w = weeks[a[:id]]
            {:id => a[:id], :title => a[:title], :subject => a[:subject],
             :diese => LernAppUsage.shown(w[0][:count][:n]), :letzte => LernAppUsage.shown(w[1][:count][:n]),
             :zusammen => LernAppUsage.shown(w.sum { |x| x[:count][:n] })}
        end)
    end
end
