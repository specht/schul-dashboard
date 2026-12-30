# Lern-Apps, test mode (doc/Lern-Apps.md, »Testen«): the teacher who
# registered an app (and the review) tries a checked version with the
# dashboard's login before it is handed in or published, at
# https://test-<id>.<app domain>/<commit>/ (the app hosts' nginx serves the
# version's files there with the platform's interface, config.rb). The login
# gives a test token:
#
#   (:LernAppToken {token, app, test: true, commit, role, created, expires})-[:FOR]->(:User)
#
# role: schueler | lehrkraft – the teacher plays either and switches in the
# app's test bar (lernapp-1.js). Everything saved goes to the test data of
# the app: states, reports and results under app »test:<id>« (never an app's
# id, so no list of real data shows them), deleted after LERNAPP_TEST_DAYS or
# on request. The level and the declared values come from the tested
# version's lernapp.json. Students get no test token.

class Main < Sinatra::Base
    LERNAPP_TEST_DAYS = 7

    def lernapp_test_origin(id)
        LernAppOrigin.test_of(id, LERNAPPS_DOMAIN, WEB_ROOT)
    end

    def self.lernapp_test_url(id, commit)
        "#{LernAppOrigin.test_of(id, LERNAPPS_DOMAIN, WEB_ROOT)}/#{commit}/"
    end

    # where an app's test data is kept: never an app's id
    def lernapp_test_key(id)
        "test:#{id}"
    end

    # the assignment of the test mode (level 2): one per app
    def lernapp_test_assignment_id(id)
        "test-#{id}"
    end

    # [version, manifest] of a checked version that is on disk, or nil
    def lernapp_test_version(id, commit)
        return nil unless id.is_a?(String) && id =~ /\A[a-z0-9-]{3,40}\z/
        return nil unless commit.is_a?(String) && commit =~ /\A[0-9a-f]{40}\z/
        row = neo4j_query(<<~END_OF_QUERY, :id => id, :commit => commit).first
            MATCH (v:LernAppVersion {app: $id, commit: $commit})-[:OF]->(:LernApp {id: $id})
            RETURN v;
        END_OF_QUERY
        return nil if row.nil? || row['v'][:check] != 'ok' || !LernAppStore.present?(id, commit)
        manifest = LernAppManifest.read(LernAppStore.manifest_path(id, commit))
        return nil if manifest.nil?
        [row['v'], manifest]
    end

    def lernapp_test_level(manifest)
        [0, 1, 2].include?(manifest['level']) ? manifest['level'] : 0
    end

    # test data older than LERNAPP_TEST_DAYS goes
    def lernapp_test_drop_old(id)
        neo4j_query(<<~END_OF_QUERY, :key => lernapp_test_key(id), :limit => Time.now.to_i - LERNAPP_TEST_DAYS * 86400)
            MATCH (r) WHERE (r:LernAppState OR r:LernAppReport OR r:LernAppResult) AND r.app = $key
              AND coalesce(r.updated, 0) < $limit
            DETACH DELETE r;
        END_OF_QUERY
    end

    # all test data of an app (only_email: of one person)
    def lernapp_test_delete(id, only_email = nil)
        neo4j_query(<<~END_OF_QUERY, :key => lernapp_test_key(id), :email => only_email)
            MATCH (r)-[:OF]->(u:User)
            WHERE (r:LernAppState OR r:LernAppReport OR r:LernAppResult) AND r.app = $key
              AND ($email IS NULL OR u.email = $email)
            DETACH DELETE r;
        END_OF_QUERY
    end

    # /_lernapp/app.json on the test address: what lernapp-1.js needs about
    # the tested version (any registered app, any checked version)
    def lernapp_test_app_json(id, commit)
        row = neo4j_query("MATCH (a:LernApp {id: $id}) RETURN a;", :id => id).first
        halt 404 if row.nil?
        found = lernapp_test_version(id, commit)
        halt 404 if found.nil?
        v, manifest = found
        level = lernapp_test_level(manifest)
        content_type 'application/json'
        respond(
            :id => id,
            :title => row['a'][:title],
            :level => level,
            :purpose => level >= 1 && manifest['purpose'].is_a?(String) ? manifest['purpose'] : nil,
            :capabilities => manifest['capabilities'].is_a?(Array) ? manifest['capabilities'] : [],
            :dashboard => WEB_ROOT,
            :manifest => LernAppManifest.public_part(manifest, level),
            :test => {:commit => commit, :tag => v[:tag]},
        )
    end

    # /lernapp/login?app=…&test=<commit>&path=…: a test token for the
    # teacher who registered the app, or the review
    def lernapp_test_login(id, commit, path)
        found = id.is_a?(String) && id =~ /\A[a-z0-9-]{3,40}\z/ ? lernapp_with_owner(id) : nil
        halt 404, 'Diese Lern-App gibt es nicht.' if found.nil?
        app, owner = found
        halt 404, 'Diese Version gibt es nicht (mehr).' if lernapp_test_version(id, commit).nil?
        path = LernAppOrigin.return_path(path)
        path = "/#{commit}/" unless path.start_with?("/#{commit}/")
        unless user_logged_in?
            here = "#{WEB_ROOT}/lernapp/login?app=#{CGI.escape(id)}&test=#{commit}&path=#{CGI.escape(path)}"
            redirect "#{WEB_ROOT}/login?return_to=#{CGI.escape(here)}", 303
        end
        unless teacher_logged_in? && (@session_user[:email] == owner || lernapp_reviewer_logged_in?)
            halt 403, 'Den Testmodus gibt es nur für die Lehrkraft, die die App angemeldet hat, und für die Administration.'
        end
        token = lernapp_new_token(id, :test => true, :commit => commit, :role => 'schueler')
        redirect lernapp_zugang_url(lernapp_test_origin(id), token, path), 303
    end

    # what lernapp_token! adds for a test token: the tested version's level
    # and values, the role played, where the data goes
    def lernapp_test_token!(t, token_node)
        found = lernapp_test_version(t[:app][:id], token_node[:commit])
        halt 401 if found.nil?
        level = lernapp_test_level(found[1])
        lernapp_test_drop_old(t[:app][:id])
        t.merge(
            :test => true,
            :token => token_node[:token],
            :commit => token_node[:commit],
            :level => level,
            :declared => LernAppManifest.public_part(found[1], 2),
            :data_app => lernapp_test_key(t[:app][:id]),
            :as_teacher => token_node[:role] == 'lehrkraft',
        )
    end

    # ready().assignment in the test mode (level 2, as a student): the test
    # assignment, with the sums of the own test data (no minimum: the »class«
    # is the person testing)
    def lernapp_test_assignment(t)
        id = lernapp_test_assignment_id(t[:app][:id])
        results = lernapp_results_of(id, t[:data_app]).select { |e, _| e == t[:email] }.values.map { |r| r[:werte] }
        week = LernAppReports.week(Date.today)
        reports = (lernapp_reports_of(t[:data_app], [t[:email]], [week])[week] || {}).values
        totals = LernAppReports.class_totals(t[:declared]['results'], results)
                               .merge(LernAppReports.class_totals(t[:declared]['teacher_view'], reports))
        {:id => id, :start => nil, :class_totals => totals}
    end

    # the test bar: play the student or the teacher
    put '/api/lernapp/v1/test/role' do
        t = lernapp_token!
        halt 403 unless t[:test]
        data = parse_request_data(:required_keys => [:rolle], :max_value_lengths => {:rolle => 20})
        halt 422 unless %w(schueler lehrkraft).include?(data[:rolle])
        neo4j_query_expect_one(<<~END_OF_QUERY, :token => t[:token], :role => data[:rolle])
            MATCH (t:LernAppToken {token: $token})
            SET t.role = $role
            RETURN t.token;
        END_OF_QUERY
        content_type 'application/json'
        respond(:ok => true)
    end

    # the test bar: »Testdaten löschen« (own test data of this app)
    delete '/api/lernapp/v1/test/data' do
        t = lernapp_token!
        halt 403 unless t[:test]
        lernapp_test_delete(t[:app][:id], t[:email])
        content_type 'application/json'
        respond(:ok => true)
    end

    # the dashboard: what the own test data looks like for the teacher
    # (»Rückmeldungen (Test)«), with the values of the last tested version
    post '/api/lernapp_test_feedback' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        app, = require_lernapp_owner_or_reviewer!(data[:id])
        lernapp_test_drop_old(app[:id])
        row = neo4j_query(<<~END_OF_QUERY, :id => app[:id], :email => @session_user[:email]).first
            MATCH (t:LernAppToken {app: $id, test: true})-[:FOR]->(:User {email: $email})
            RETURN t.commit AS commit
            ORDER BY t.created DESC LIMIT 1;
        END_OF_QUERY
        found = row && lernapp_test_version(app[:id], row['commit'])
        assert(found, 'nothing tested yet')
        x = {:id => lernapp_test_assignment_id(app[:id]), :created => Time.now.to_i - LERNAPP_TEST_DAYS * 86400}
        feedback = lernapp_feedback(x, app, @session_user[:email],
                                    :declared => LernAppManifest.public_part(found[1], 2),
                                    :data_app => lernapp_test_key(app[:id]),
                                    :test_dir => LernAppStore.path(app[:id], row['commit']))
        respond(:ok => true, :feedback => feedback)
    end

    post '/api/lernapp_test_delete' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        app, = require_lernapp_owner_or_reviewer!(data[:id])
        lernapp_test_delete(app[:id], @session_user[:email])
        respond(:ok => true)
    end
end
