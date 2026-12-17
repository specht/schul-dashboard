# Lern-Apps, reports (doc/Lern-Apps.md, »LernApp.feedback()«): from any
# app, at every level, people report a bug or an idea to the teacher who
# registered the app, through the app's own form or the platform's. The
# platform only carries them and keeps them for the teacher in the
# dashboard. »feedback« in lernapp.json decides: "anonym" (the default) or
# "mit_namen" (the review approves it once). lernapp-1.js shows the form (in the info button, or
# when the app calls LernApp.feedback()) with exactly what is sent, and
# sends it with the app's token; level 0 apps open without a login get one
# for this through the usual login (/lernapp/login).
#
#   (:LernAppFeedback {id, app, text, details, commit, tag, role, named,
#                      test, created, at, school_year})-[:FOR]->(:LernApp)
#
# (at: the time to the microsecond, so two in one second keep their order)
#   (:LernAppFeedback)-[:FROM]->(:User)
#
# The teacher sees the text, the technical details the person chose to send,
# the version and whether a student or a teacher sent it; who sent it only
# if the version it came from said "mit_namen" (named – the form told the
# sender). Otherwise FROM only limits how many a person sends. Gone when she marks it done, with
# the school year, or with the app. A mail only for the first open one, so a
# busy day brings one mail, not twenty.

class Main < Sinatra::Base
    LERNAPP_FEEDBACK_PER_DAY = 10
    LERNAPP_FEEDBACK_TEXT_MAX = 2000
    LERNAPP_FEEDBACK_DETAILS_MAX = 3000

    def lernapp_feedback_drop_old(id)
        neo4j_query(<<~END_OF_QUERY, :id => id, :school_year => lernapp_school_year)
            MATCH (f:LernAppFeedback {app: $id})
            WHERE coalesce(f.school_year, '') <> $school_year
            DETACH DELETE f;
        END_OF_QUERY
    end

    # app id => number of open reports, for »Meine Apps«
    def lernapp_feedback_counts(email)
        neo4j_query(<<~END_OF_QUERY, :email => email, :school_year => lernapp_school_year).map { |row| [row['id'], row['n']] }.to_h
            MATCH (f:LernAppFeedback)-[:FOR]->(a:LernApp)-[:REGISTERED_BY]->(:User {email: $email})
            WHERE f.school_year = $school_year
            RETURN a.id AS id, count(f) AS n;
        END_OF_QUERY
    end

    put '/api/lernapp/v1/feedback' do
        t = lernapp_token!
        data = parse_request_data(:required_keys => [:text], :optional_keys => [:details],
                                  :max_body_length => 16 * 1024,
                                  :max_value_lengths => {:text => LERNAPP_FEEDBACK_TEXT_MAX, :details => LERNAPP_FEEDBACK_DETAILS_MAX})
        text = data[:text].to_s.strip
        halt 422, 'text' if text.empty?
        app = t[:app]
        now = Time.now.to_i
        sent = neo4j_query(<<~END_OF_QUERY, :email => t[:email], :app => app[:id], :since => now - 86400).first['n']
            MATCH (f:LernAppFeedback {app: $app})-[:FROM]->(:User {email: $email})
            WHERE f.created > $since
            RETURN count(f) AS n;
        END_OF_QUERY
        halt 429 if sent >= LERNAPP_FEEDBACK_PER_DAY
        manifest = t[:test] ? (lernapp_test_version(app[:id], t[:commit]) || [])[1]
                            : LernAppManifest.read(LernAppStore.live_manifest_path(app[:id]))
        mode = LernAppManifest.feedback((manifest || {})['feedback'])
        lernapp_feedback_drop_old(app[:id])
        commit = t[:test] ? t[:commit] : app[:live_commit]
        tag = nil
        if commit
            row = neo4j_query("MATCH (v:LernAppVersion {app: $app, commit: $commit}) RETURN v.tag AS tag;",
                              :app => app[:id], :commit => commit).first
            tag = row && row['tag']
        end
        values = {:email => t[:email], :app => app[:id], :id => RandomTag.generate(16), :text => text,
                  :details => data[:details].to_s.strip, :commit => commit, :tag => tag,
                  :role => t[:as_teacher] ? 'teacher' : 'student', :named => mode == 'mit_namen', :test => t[:test] == true,
                  :created => now, :at => Time.now.to_f, :school_year => lernapp_school_year}
        row = neo4j_query_expect_one(<<~END_OF_QUERY, values)
            MATCH (u:User {email: $email})
            MATCH (a:LernApp {id: $app})-[:REGISTERED_BY]->(owner:User)
            CREATE (f:LernAppFeedback {id: $id, app: $app, text: $text, details: $details, commit: $commit, tag: $tag,
                                       role: $role, named: $named, test: $test, created: $created, at: $at, school_year: $school_year})
            CREATE (f)-[:FOR]->(a)
            CREATE (f)-[:FROM]->(u)
            WITH a, owner
            OPTIONAL MATCH (open:LernAppFeedback)-[:FOR]->(a)
            WHERE coalesce(open.test, false) = false
            RETURN a.title AS title, owner.email AS owner, count(open) AS open;
        END_OF_QUERY
        # the first open one (tests: the teacher sends them herself)
        if !t[:test] && row['open'] == 1
            Main.lernapp_mail(row['owner'], "Neue Meldung zu deiner Lern-App »#{row['title']}«", <<~END_OF_TEXT.strip)
                zu deiner Lern-App »#{row['title']}« ist eine Meldung gekommen (ein Fehler oder eine Idee). Du findest sie im Dashboard bei der App unter „Lern-Apps“ → „Meine Apps“:

                #{WEB_ROOT}/lernapps#meine

                Bis du sie als erledigt markierst, kommt zu weiteren Meldungen keine Mail.
            END_OF_TEXT
        end
        content_type 'application/json'
        respond(:ok => true)
    end

    def lernapp_feedback_list(id)
        lernapp_feedback_drop_old(id)
        neo4j_query(<<~END_OF_QUERY, :id => id).map do |row|
            MATCH (f:LernAppFeedback {app: $id})
            OPTIONAL MATCH (f)-[:FROM]->(u:User)
            RETURN f, CASE WHEN f.named = true THEN u.email ELSE null END AS email
            ORDER BY f.created DESC, f.at DESC;
        END_OF_QUERY
            f = row['f']
            name = row['email'] && ((@@user_info[row['email']] || {})[:display_name] || row['email'])
            {:id => f[:id], :text => f[:text], :details => f[:details], :tag => f[:tag], :commit => f[:commit],
             :role => f[:role], :name => name, :test => f[:test] == true, :created => f[:created]}
        end
    end

    # only the teacher who registered the app
    def require_lernapp_owner!(id)
        found = lernapp_with_owner(id)
        assert(found && found[1] == @session_user[:email], 'not your Lern-App')
        found[0]
    end

    post '/api/lernapp_inbox' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        app = require_lernapp_owner!(data[:id])
        respond(:ok => true, :feedback => lernapp_feedback_list(app[:id]))
    end

    # »Erledigt«: gone
    post '/api/lernapp_inbox_done' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id, :feedback_id],
                                  :max_value_lengths => {:id => 100, :feedback_id => 32})
        app = require_lernapp_owner!(data[:id])
        neo4j_query(<<~END_OF_QUERY, :id => app[:id], :feedback_id => data[:feedback_id])
            MATCH (f:LernAppFeedback {app: $id, id: $feedback_id})
            DETACH DELETE f;
        END_OF_QUERY
        respond(:ok => true, :feedback => lernapp_feedback_list(app[:id]), :apps => lernapps_mine)
    end
end
