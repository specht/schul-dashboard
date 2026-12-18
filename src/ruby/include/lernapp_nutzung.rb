# Lern-Apps, how much an app is used (doc/Lern-Apps.md, »Nutzung«): the
# teacher who registered it sees how many students opened it, per week,
# without names, from five on (below: »unter 5«). Teachers trying it and the
# test mode don't count.
#
# Who opened it is kept for the running week only, so nobody counts twice;
# once the week is over only the number stays (on the next start of any
# app, or when the teacher looks), and after LERNAPP_NUTZUNG_WOCHEN weeks
# that goes too.
#
#   (:LernAppNutzung {app, woche, n})-[:VON]->(:User)   (VON: this week only)

class Main < Sinatra::Base
    LERNAPP_NUTZUNG_WOCHEN = 10
    LERNAPP_NUTZUNG_MIN = 5
    # on app starts the weeks are tidied at most this often
    LERNAPP_NUTZUNG_AUFRAEUMEN_SECONDS = 600
    @@lernapp_nutzung_aufgeraeumt = 0

    # »2026-W51« (ISO weeks: sorted as text, in order)
    def self.lernapp_woche(time = Time.now)
        d = time.to_date
        format('%d-W%02d', d.cwyear, d.cweek)
    end

    def lernapp_nutzung_merken(t)
        return if t[:test] || t[:as_teacher]
        woche = Main.lernapp_woche
        neo4j_query(<<~END_OF_QUERY, :app => t[:app][:id], :woche => woche, :email => t[:email])
            MERGE (n:LernAppNutzung {app: $app, woche: $woche})
            WITH n
            MATCH (u:User {email: $email})
            MERGE (n)-[:VON]->(u);
        END_OF_QUERY
        if Time.now.to_i - @@lernapp_nutzung_aufgeraeumt > LERNAPP_NUTZUNG_AUFRAEUMEN_SECONDS
            @@lernapp_nutzung_aufgeraeumt = Time.now.to_i
            lernapp_nutzung_zusammenfassen
        end
    end

    # weeks that are over: the number instead of who (every app); weeks
    # older than LERNAPP_NUTZUNG_WOCHEN: gone
    def lernapp_nutzung_zusammenfassen
        woche = Main.lernapp_woche
        neo4j_query(<<~END_OF_QUERY, :woche => woche)
            MATCH (n:LernAppNutzung)-[r:VON]->(:User)
            WHERE n.woche <> $woche
            WITH n, count(r) AS c
            SET n.n = coalesce(n.n, 0) + c
            WITH n
            MATCH (n)-[r:VON]->(:User)
            DELETE r;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :oldest => Main.lernapp_woche(Time.now - LERNAPP_NUTZUNG_WOCHEN * 7 * 86400))
            MATCH (n:LernAppNutzung)
            WHERE n.woche <= $oldest
            DETACH DELETE n;
        END_OF_QUERY
    end

    # the last weeks, newest first: [{:woche, :montag, :n (nil below five),
    # :wenige}]
    def lernapp_nutzung_liste(id)
        lernapp_nutzung_zusammenfassen
        counts = neo4j_query(<<~END_OF_QUERY, :id => id).map { |row| [row['woche'], row['n']] }.to_h
            MATCH (n:LernAppNutzung {app: $id})
            OPTIONAL MATCH (n)-[r:VON]->(:User)
            WITH n, count(r) AS c
            RETURN n.woche AS woche, coalesce(n.n, 0) + c AS n;
        END_OF_QUERY
        (0...LERNAPP_NUTZUNG_WOCHEN).map do |i|
            time = Time.now - i * 7 * 86400
            d = time.to_date
            monday = d - (d.cwday - 1)
            n = counts[Main.lernapp_woche(time)] || 0
            {:woche => Main.lernapp_woche(time), :montag => monday.strftime('%Y-%m-%d'),
             :n => n >= LERNAPP_NUTZUNG_MIN ? n : nil, :wenige => n > 0 && n < LERNAPP_NUTZUNG_MIN}
        end
    end

    # the app's teacher (and the review)
    post '/api/lernapp_nutzung' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        found = require_lernapp_owner_or_reviewer!(data[:id])
        respond(:ok => true, :wochen => lernapp_nutzung_liste(found[0][:id]))
    end
end
