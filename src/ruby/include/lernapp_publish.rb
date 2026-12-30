# Lern-Apps, publishing (doc/Lern-Apps.md, »Veröffentlichen«): the dashboard
# fetches each registered app's repository (every LERNAPPS_FETCH_INTERVAL
# seconds and on request), checks the newest commit of every branch and tag
# (the newest LernAppGit::REFS_MAX, lernapp_versions.rb) and keeps what
# passes in its own folder, with a preview at
# https://vorschau.<app domain>/<id>/<commit>/. Nothing goes live by itself:
# the teacher chooses what to publish, also an older version again.
#
#   (:LernAppVersion {app, commit, tag, kind, refs, committed_at, version,
#                     check, messages, values, review, note, created,
#                     checked_at, submitted_at, approved_at,
#                     published_at})-[:OF]->(:LernApp)
#
# One node per checked commit. tag: the name it was found under (a tag's
# before a branch's), kind: tag | branch, refs: JSON of the names that point
# to it now ([] once they moved on). check: ok | fehler. What may happen with
# a version that passed (lernapp_version_status) follows from the approval:
#   neu                 – the first version, or one that changes what the
#                         review approved (reasons): the teacher hands it in
#                         (review: wartet)
#   wartet auf Freigabe – handed in; the review approves it (approved_at)
#                         or returns it (review: zurückgegeben, note)
#   bereit              – approved, published before, or unchanged against
#                         the approval: the teacher can publish it
# Kept: what a branch or tag points to, the live version, what was approved,
# handed in or published (the newest LERNAPP_PUBLISHED_KEEP of those). On
# the app: approved (JSON of LernAppCheck.approval_values), live_commit,
# live_tag, latest_commit (HEAD), default_branch, fetch_error, fetched_at,
# fetch_requested_at, status_key (private repositories),
# review_every_version. Publishing sets level, capabilities and purpose
# from the version.

# seconds between two rounds of fetching every app (0: only on request)
LERNAPPS_FETCH_INTERVAL = (DEVELOPMENT ? 0 : 600) unless defined?(LERNAPPS_FETCH_INTERVAL)
# the test stack fetches from local repositories (git's insteadOf)
LernAppGit.rewrite = LERNAPPS_GIT_REWRITE if defined?(LERNAPPS_GIT_REWRITE)

class Main < Sinatra::Base
    LERNAPP_FETCH_LOCK = Mutex.new
    # at most one check on request per app in this many seconds (the test
    # stack waits less)
    LERNAPP_FETCH_SECONDS = defined?(LERNAPPS_FETCH_SECONDS) ? LERNAPPS_FETCH_SECONDS : 60
    @@lernapp_fetching = Set.new

    def self.lernapp_preview_url(id, commit)
        "#{LernAppOrigin.of('vorschau', LERNAPPS_DOMAIN, WEB_ROOT)}/#{id}/#{commit}/"
    end

    def self.lernapp_versions_of(id)
        $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id).map { |row| row['v'] }
            MATCH (v:LernAppVersion {app: $id})
            RETURN v;
        END_OF_QUERY
    end

    def self.lernapp_json(s, default)
        s.nil? ? default : (JSON.parse(s) rescue default)
    end

    # checks one commit and keeps its files if it passes: [messages,
    # manifest, digests of rows files]
    def self.lernapp_check_commit(id, commit)
        root = File.join(LernAppHosts.dir, 'tmp', "#{id}-#{commit}-#{SecureRandom.hex(4)}")
        entries = LernAppGit.tree(id, commit)
        unless entries && LernAppGit.export(id, commit, root)
            return [[LernAppCheck.message('fehler', 'Der Commit konnte nicht gelesen werden.')], nil, {}]
        end
        result = LernAppCheck.run(entries, root, id)
        if LernAppCheck.ok?(result[:messages])
            LernAppStore.install(id, commit, root, result[:dir], result[:files])
        end
        [result[:messages], result[:manifest], result[:rows_digests] || {}]
    ensure
        FileUtils.rm_rf(root) if root
    end

    # fetches the app's repository and checks what is new; one at a time
    # (»running« from the request on, also while waiting for another app)
    def self.lernapp_fetch(id)
        @@lernapp_fetching << id
        LERNAPP_FETCH_LOCK.synchronize { lernapp_fetch_now(id) }
    rescue StandardError => e
        STDERR.puts "Lern-App #{id}: fetch failed: #{e.class}: #{e}"
    ensure
        @@lernapp_fetching.delete(id)
    end

    # versions published before that stay to go back to (besides the live one)
    LERNAPP_PUBLISHED_KEEP = 5

    def self.lernapp_fetch_now(id)
        row = $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id).first
            MATCH (a:LernApp {id: $id})
            RETURN a;
        END_OF_QUERY
        return if row.nil?
        app = row['a']
        now = Time.now.to_i
        error = LernAppGit.fetch(id, app[:repo], app[:repo_private] == true)
        if error
            $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id, :error => error, :now => now)
                MATCH (a:LernApp {id: $id})
                SET a.fetch_error = $error, a.fetched_at = $now;
            END_OF_QUERY
            return
        end
        head = LernAppGit.head(id)
        refs = LernAppGit.refs(id)
        known = lernapp_versions_of(id).to_h { |v| [v[:commit], v] }
        # one version per commit, under its tag's name if it has one
        refs.group_by { |r| r[:commit] }.each do |commit, rs|
            first = rs.find { |r| r[:kind] == 'tag' } || rs.first
            values = {
                :id => id, :commit => commit, :tag => first[:name], :kind => first[:kind],
                :refs => rs.map { |r| r[:name] }.to_json, :committed_at => first[:time], :now => now,
                :check => nil, :messages => nil, :values => nil, :version => nil, :rules => LernAppCheck::RULES,
            }
            # new, or failed under older rules: check (again)
            old = known[commit]
            if old.nil? || (old[:check] != 'ok' && old[:rules].to_i < LernAppCheck::RULES)
                messages, manifest, rows_digests = lernapp_check_commit(id, commit)
                manifest_values = manifest ? LernAppCheck.approval_values(manifest, rows_digests) : nil
                version = manifest.is_a?(Hash) && manifest['version'].is_a?(String) ? manifest['version'] : nil
                values.merge!(:check => LernAppCheck.ok?(messages) ? 'ok' : 'fehler', :messages => messages.to_json,
                              :values => manifest_values&.to_json, :version => version)
            end
            $neo4j.neo4j_query_expect_one(<<~END_OF_QUERY, values)
                MATCH (a:LernApp {id: $id})
                MERGE (v:LernAppVersion {app: $id, commit: $commit})-[:OF]->(a)
                ON CREATE SET v.created = $now
                SET v.tag = $tag, v.kind = $kind, v.refs = $refs, v.committed_at = $committed_at
                FOREACH (_ IN CASE WHEN $check IS NULL THEN [] ELSE [1] END |
                    SET v.check = $check, v.messages = $messages, v.values = $values, v.version = $version,
                        v.checked_at = $now, v.rules = $rules)
                RETURN v.commit;
            END_OF_QUERY
        end

        # what no branch or tag points to any more: kept if it is live, was
        # approved or handed in, or was published (the newest few)
        live = LernAppStore.live_commit(id)
        current = refs.map { |r| r[:commit] }.uniq
        $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id, :current => current)
            MATCH (v:LernAppVersion {app: $id})
            WHERE NOT v.commit IN $current
            SET v.refs = '[]';
        END_OF_QUERY
        published = lernapp_versions_of(id).select { |v| v[:published_at] }.sort_by { |v| -v[:published_at].to_i }
                                           .first(LERNAPP_PUBLISHED_KEEP).map { |v| v[:commit] }
        keep = current + published + [live].compact
        $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id, :keep => keep)
            MATCH (v:LernAppVersion {app: $id})
            WHERE NOT v.commit IN $keep AND v.approved_at IS NULL AND coalesce(v.review, '') <> 'wartet'
            DETACH DELETE v;
        END_OF_QUERY
        files = lernapp_versions_of(id).select { |v| v[:check] == 'ok' || v[:commit] == live }.map { |v| v[:commit] }
        LernAppStore.prune(id, files + [live].compact)
        lernapp_take_manifest(id, head)
        $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id, :head => head, :branch => LernAppGit.default_branch(id), :now => now)
            MATCH (a:LernApp {id: $id})
            SET a.latest_commit = $head, a.default_branch = $branch, a.fetch_error = null, a.fetched_at = $now;
        END_OF_QUERY
    end

    # name, subject, level, purpose and permissions come from lernapp.json:
    # until the first publishing from the newest version that passed (the
    # main branch's if it did), then from what is published
    # (lernapp_publish!)
    def self.lernapp_take_manifest(id, head)
        return if LernAppStore.published?(id)
        ok = lernapp_versions_of(id).select { |v| v[:check] == 'ok' && v[:values] }
        v = ok.find { |x| x[:commit] == head } || ok.max_by { |x| x[:committed_at].to_i }
        return unless v
        values = lernapp_json(v[:values], {})
        $neo4j.neo4j_query(<<~END_OF_QUERY, lernapp_manifest_params(id, values))
            MATCH (a:LernApp {id: $id})
            SET a.title = coalesce($title, a.title), a.subject = $subject, a.level = $level,
                a.capabilities = $capabilities, a.purpose = $purpose;
        END_OF_QUERY
    end

    def self.lernapp_manifest_params(id, values)
        {
            :id => id, :title => values['title'], :subject => values['subject'], :level => values['level'].to_i,
            :capabilities => values['capabilities'] || [], :purpose => values['purpose'],
        }
    end

    # every registered app, one after the other
    def self.lernapp_fetch_all
        ids = $neo4j.neo4j_query(<<~END_OF_QUERY).map { |row| row['id'] }
            MATCH (a:LernApp)
            RETURN a.id AS id;
        END_OF_QUERY
        ids.each { |id| lernapp_fetch(id) }
    end

    def self.start_lernapp_poller
        return unless LERNAPPS_FETCH_INTERVAL.to_i > 0
        Thread.new do
            loop do
                sleep LERNAPPS_FETCH_INTERVAL.to_i
                begin
                    lernapp_fetch_all
                rescue StandardError => e
                    STDERR.puts "Lern-Apps poller: #{e.class}: #{e}"
                end
            end
        end
    end

    # a fetch on request, at most once a minute per app: true, or false if
    # it is too soon
    def lernapp_request_fetch(id)
        now = Time.now.to_i
        row = neo4j_query(<<~END_OF_QUERY, :id => id, :now => now, :since => now - LERNAPP_FETCH_SECONDS).first
            MATCH (a:LernApp {id: $id})
            WHERE coalesce(a.fetch_requested_at, 0) <= $since
            SET a.fetch_requested_at = $now
            RETURN a.id AS id;
        END_OF_QUERY
        return false if row.nil?
        @@lernapp_fetching << id
        Thread.new { Main.lernapp_fetch(id) }
        true
    end

    # ---------- mails ----------

    def self.lernapp_mail(to, mail_subject, text)
        plain = "Hallo,\n\n#{text}\n\nDein Dashboard\n"
        deliver_mail(plain) do
            to to
            from SMTP_FROM
            subject mail_subject
        end
    rescue StandardError => e
        STDERR.puts "Lern-App mail: #{e.class}: #{e}"
    end

    # the teacher handed a version in
    def self.lernapp_mail_about_submitted(app, v, reasons)
        lernapp_mail(WEBSITE_MAINTAINER_EMAIL, "Lern-App-Version wartet auf Freigabe: #{app[:title]} #{v[:tag]} (#{app[:id]})", <<~END_OF_TEXT.strip)
            die Version #{v[:tag]} (#{v[:commit][0, 7]}) von »#{app[:title]}« wartet auf Freigabe:

            #{reasons.map { |r| "- #{r}" }.join("\n")}

            Vorschau: #{lernapp_preview_url(app[:id], v[:commit])}
            Prüfen: #{WEB_ROOT}/lernapps_admin##{app[:id]}
        END_OF_TEXT
    end

    # ---------- what teachers, the review and the app's AI see ----------

    # what may happen with a version (see above): [status, reasons]; status
    # nil if it failed the check
    def lernapp_version_status(app, v, approved = Main.lernapp_json(app[:approved], nil))
        return [nil, []] unless v[:check] == 'ok'
        values = Main.lernapp_json(v[:values], {})
        reasons = LernAppCheck.approval_reasons(values, approved)
        if !approved.nil? && app[:review_every_version] == true
            reasons << 'Die Administration gibt jede Version dieser App selbst frei.'
        end
        return ['wartet auf Freigabe', reasons] if v[:review] == 'wartet'
        return ['zurückgegeben', reasons] if v[:review] == 'zurückgegeben'
        return ['bereit', []] if v[:approved_at] || v[:published_at]
        [reasons.empty? ? 'bereit' : 'neu', reasons]
    end

    # the app's versions with what may happen with them, newest commit first
    def lernapp_versions_list(app)
        approved = Main.lernapp_json(app[:approved], nil)
        live = LernAppStore.live_commit(app[:id])
        Main.lernapp_versions_of(app[:id]).map do |v|
            status, reasons = lernapp_version_status(app, v, approved)
            v.merge(:status => status, :reasons => reasons, :live => v[:commit] == live,
                    :current_refs => Main.lernapp_json(v[:refs], []))
        end.sort_by { |v| [-v[:committed_at].to_i, v[:tag].to_s] }
    end

    def lernapp_versions_hash(app)
        id = app[:id]
        fetching = @@lernapp_fetching.include?(id)
        versions = lernapp_versions_list(app).map do |v|
            h = {
                :tag => v[:tag], :kind => v[:kind], :refs => v[:current_refs], :commit => v[:commit],
                :committed_at => v[:committed_at], :version => v[:version], :check => v[:check],
                :messages => Main.lernapp_json(v[:messages], []), :status => v[:status],
                :needs_approval => %w(neu wartet\ auf\ Freigabe).include?(v[:status]),
                :approval_reasons => v[:reasons], :live => v[:live], :published_at => v[:published_at],
                :checked_at => v[:checked_at],
            }
            if v[:check] == 'ok' && LernAppStore.present?(id, v[:commit])
                h[:preview] = Main.lernapp_preview_url(id, v[:commit])
                # from level 1 on: with the login and test data (include/lernapp_test.rb)
                h[:level] = Main.lernapp_json(v[:values], {})['level'].to_i
                h[:test] = Main.lernapp_test_url(id, v[:commit]) if h[:level] >= 1
            end
            h[:note] = v[:note] if v[:note]
            h
        end
        {
            :id => id,
            :versions => versions,
            :default_branch => app[:default_branch],
            :live => versions.find { |t| t[:live] }&.dig(:tag),
            :running => fetching,
            :fetched_at => app[:fetched_at],
            :fetch_error => app[:fetch_error],
        }
    end

    # where a registration stands and who acts next (»Meine Apps«):
    # {stage:, stage_tag:, stage_note:}. stage, by what to do first:
    #   zurueckgegeben   – the review returned the registration (teacher)
    #   schluessel       – private, key not entered yet (teacher)
    #   holen_fehler     – the repository can't be fetched (teacher)
    #   wartet_freigabe  – a version was handed in (the review)
    #   bereit           – a version newer than the live one can be published (teacher)
    #   einreichen       – a version newer than the live one needs the review (teacher)
    #   version_zurueck  – the review returned the newest version (the AI)
    #   pruefung_fehler  – the newest state fails the check (the AI)
    #   live             – published, nothing new (teacher: give it to classes)
    #   kein_stand       – nothing fetched yet (the AI pushes)
    def lernapp_stage(app)
        id = app[:id]
        versions = lernapp_versions_list(app)
        live = versions.find { |v| v[:live] }
        newer = live ? versions.select { |v| v[:committed_at].to_i > live[:committed_at].to_i } : versions
        result = lambda { |stage, v = nil| {:stage => stage, :stage_tag => v && v[:tag], :stage_note => v && v[:note]}.compact }
        return result.('zurueckgegeben') if app[:status] == 'zurückgegeben'
        # a private repository can't be fetched before its key is entered
        return result.('schluessel') if app[:repo_private] == true && app[:deploy_key_added] != true
        return result.('holen_fehler') if app[:fetch_error]
        waiting = versions.find { |v| v[:status] == 'wartet auf Freigabe' }
        return result.('wartet_freigabe', waiting) if waiting
        if app[:status] == 'aktiv'
            ready = newer.find { |v| v[:status] == 'bereit' }
            return result.('bereit', ready) if ready
        end
        submit = newer.find { |v| v[:status] == 'neu' }
        return result.('einreichen', submit) if submit
        newest = versions.find { |v| v[:current_refs].any? }
        return result.('version_zurueck', newest) if newest && newest[:status] == 'zurückgegeben' && !newest[:live]
        return result.('pruefung_fehler', newest) if newest && newest[:check] != 'ok' && !newest[:live]
        latest = versions.find { |v| v[:commit] == app[:latest_commit] }
        return result.('pruefung_fehler', latest) if latest && latest[:check] != 'ok'
        return result.('live', live) if live
        return result.('live') if LernAppStore.published?(id)
        result.('kein_stand')
    end

    def lernapp_status_key(app)
        return nil unless app[:repo_private] == true
        return app[:status_key] if app[:status_key]
        key = RandomTag.generate(24)
        neo4j_query(<<~END_OF_QUERY, :id => app[:id], :key => key)
            MATCH (a:LernApp {id: $id})
            SET a.status_key = coalesce(a.status_key, $key);
        END_OF_QUERY
        neo4j_query("MATCH (a:LernApp {id: $id}) RETURN a.status_key AS key;", :id => app[:id]).first&.dig('key')
    end

    # for the app's AI: what the platform found (public; for a private
    # repository only with its status key)
    get '/lernapps/:id/status.json' do
        id = params[:id].to_s
        halt 404 unless id =~ /\A[a-z0-9-]{3,40}\z/
        row = neo4j_query("MATCH (a:LernApp {id: $id}) RETURN a;", :id => id).first
        halt 404 if row.nil?
        app = row['a']
        if app[:repo_private] == true
            given = params['schluessel'].to_s
            halt 403 unless app[:status_key] && given.size == app[:status_key].size &&
                            Rack::Utils.secure_compare(given, app[:status_key])
        end
        content_type 'application/json'
        headers 'Cache-Control' => 'no-store'
        JSON.pretty_generate(lernapp_versions_hash(app))
    end

    # »jetzt prüfen«: anyone (the app's AI with curl), only the registered
    # repository, at most once a minute
    post '/api/lernapp/:id/fetch' do
        id = params[:id].to_s
        halt 404 unless id =~ /\A[a-z0-9-]{3,40}\z/
        halt 404 if neo4j_query("MATCH (a:LernApp {id: $id}) RETURN a.id;", :id => id).empty?
        content_type 'application/json'
        if lernapp_request_fetch(id)
            respond(:ok => true, :message => "Wird geprüft. Das Ergebnis steht gleich unter #{WEB_ROOT}/lernapps/#{id}/status.json.")
        else
            status 429
            respond(:ok => false, :message => 'Höchstens einmal pro Minute. Versuche es gleich noch einmal.')
        end
    end

    # the owner (or the review)
    def require_lernapp_owner_or_reviewer!(id)
        found = lernapp_with_owner(id)
        assert(found, 'no such Lern-App')
        assert(found[1] == @session_user[:email] || lernapp_reviewer_logged_in?, 'not your Lern-App')
        found
    end

    # nil if the app is gone (withdrawn or deleted at the same moment)
    def lernapp_versions_answer(app)
        row = neo4j_query("MATCH (a:LernApp {id: $id}) RETURN a;", :id => app[:id]).first
        return nil unless row
        app = row['a']
        h = lernapp_versions_hash(app)
        h[:status_key] = lernapp_status_key(app)
        h[:review_every_version] = app[:review_every_version] == true
        h[:fetch_requested_at] = app[:fetch_requested_at]
        h.merge!(lernapp_stage(app))
        h[:published] = LernAppStore.published?(app[:id])
        h
    end

    post '/api/lernapp_versions' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        # withdrawn or deleted while a page still shows it (and looks again
        # while a check runs), also in the same moment: no versions, the
        # page stops asking
        gone = {:ok => false, :message => 'Diese App ist nicht mehr angemeldet.'}
        unless lernapp_with_owner(data[:id])
            respond(gone)
            return
        end
        app, = require_lernapp_owner_or_reviewer!(data[:id])
        answer = lernapp_versions_answer(app)
        respond(answer ? {:ok => true, :versions => answer} : gone)
    end

    post '/api/lernapp_fetch_now' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        app, = require_lernapp_owner_or_reviewer!(data[:id])
        started = lernapp_request_fetch(app[:id])
        respond(:ok => true, :started => started, :versions => lernapp_versions_answer(app))
    end

    def lernapp_version!(id, commit)
        assert(commit.is_a?(String) && commit =~ /\A[0-9a-f]{40}\z/, 'bad commit')
        row = neo4j_query(<<~END_OF_QUERY, :id => id, :commit => commit).first
            MATCH (v:LernAppVersion {app: $id, commit: $commit})-[:OF]->(:LernApp {id: $id})
            RETURN v;
        END_OF_QUERY
        assert(row, 'no such version')
        row['v']
    end

    # the address serves this version from now on
    def lernapp_publish!(app, v)
        values = Main.lernapp_json(v[:values], {})
        LernAppStore.publish(app[:id], v[:commit])
        neo4j_query_expect_one(<<~END_OF_QUERY, Main.lernapp_manifest_params(app[:id], values).merge(:commit => v[:commit], :tag => v[:tag], :now => Time.now.to_i))
            MATCH (a:LernApp {id: $id})
            MATCH (v:LernAppVersion {app: $id, commit: $commit})
            SET a.live_commit = $commit, a.live_tag = $tag, a.level = $level, a.capabilities = $capabilities,
                a.purpose = $purpose, a.title = coalesce($title, a.title),
                a.subject = CASE WHEN $title IS NULL THEN a.subject ELSE $subject END, a.updated = $now,
                v.published_at = $now
            RETURN a.id;
        END_OF_QUERY
        lernapp_write_permissions
    end

    # »Veröffentlichen«: the teacher (or the review) a version that may go
    # live without the review: approved, published before, or unchanged
    # against the approval – also an older one, to go back
    post '/api/lernapp_publish' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id, :commit], :max_value_lengths => {:id => 100, :commit => 40})
        app, = require_lernapp_owner_or_reviewer!(data[:id])
        assert(app[:status] == 'aktiv', 'Lern-App is not active')
        v = lernapp_version!(app[:id], data[:commit])
        status, = lernapp_version_status(app, v)
        assert(status == 'bereit', 'needs the review')
        assert(LernAppStore.present?(app[:id], v[:commit]), 'version missing')
        lernapp_publish!(app, v)
        answer = lernapp_versions_answer(app)
        # »Alle Apps« on the same page lists it from now on
        answer[:catalog] = lernapps_catalog if answer
        respond(:ok => true, :versions => answer)
    end

    # »Zur Freigabe geben«: the teacher hands in a version that needs the
    # review (one at a time: an earlier one waiting is taken back)
    post '/api/lernapp_version_submit' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id, :commit], :max_value_lengths => {:id => 100, :commit => 40})
        app, = require_lernapp_owner_or_reviewer!(data[:id])
        assert(%w(angemeldet aktiv).include?(app[:status]), 'Lern-App is returned')
        v = lernapp_version!(app[:id], data[:commit])
        status, reasons = lernapp_version_status(app, v)
        assert(status == 'neu', 'nothing to hand in')
        neo4j_query(<<~END_OF_QUERY, :id => app[:id], :commit => v[:commit], :now => Time.now.to_i)
            MATCH (v:LernAppVersion {app: $id})
            WHERE v.review = 'wartet' AND v.commit <> $commit
            SET v.review = null
            WITH count(v) AS n
            MATCH (w:LernAppVersion {app: $id, commit: $commit})
            SET w.review = 'wartet', w.submitted_at = $now, w.note = null;
        END_OF_QUERY
        Main.lernapp_mail_about_submitted(app, v, reasons)
        respond(:ok => true, :versions => lernapp_versions_answer(app))
    end

    # ---------- the review ----------

    # approves a version (a.approved: what it may do); the first one only
    # with the registration (»Freigeben«, include/lernapps.rb)
    def lernapp_approve_version!(app, v)
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :commit => v[:commit], :values => v[:values], :now => Time.now.to_i)
            MATCH (a:LernApp {id: $id})
            MATCH (v:LernAppVersion {app: $id, commit: $commit})
            SET a.approved = $values, v.review = null, v.approved_at = $now, v.note = null
            RETURN a.id;
        END_OF_QUERY
    end

    post '/api/lernapp_version_approve' do
        require_lernapp_reviewer!
        data = parse_request_data(:required_keys => [:id, :commit], :max_value_lengths => {:id => 100, :commit => 40})
        app, teacher_email = lernapp_with_owner(data[:id])
        assert(app[:status] == 'aktiv', 'Lern-App is not active')
        v = lernapp_version!(app[:id], data[:commit])
        status, = lernapp_version_status(app, v)
        assert(%w(neu wartet\ auf\ Freigabe zurückgegeben).include?(status), 'not waiting')
        lernapp_approve_version!(app, v)
        lernapp_mail_to_teacher(teacher_email, "Lern-App: #{v[:tag]} ist freigegeben (#{app[:id]})", <<~END_OF_TEXT.strip)
            die Version #{v[:tag]} von »#{app[:title]}« ist freigegeben. Probier sie in der Vorschau aus:

            #{Main.lernapp_preview_url(app[:id], v[:commit])}

            Veröffentlichen kannst du sie im Dashboard unter »Lern-Apps«, »Meine Apps«:
            #{WEB_ROOT}/lernapps#meine
        END_OF_TEXT
        respond(:ok => true, :versions => lernapp_versions_answer(app))
    end

    post '/api/lernapp_version_return' do
        require_lernapp_reviewer!
        data = parse_request_data(:required_keys => [:id, :commit, :note], :max_value_lengths => {:id => 100, :commit => 40, :note => LernAppRules::REVIEW_NOTE_MAX})
        note = data[:note].strip
        if note.empty?
            respond(:ok => false, :message => 'Bitte schreib dazu, was noch fehlt.')
            return
        end
        app, teacher_email = lernapp_with_owner(data[:id])
        v = lernapp_version!(app[:id], data[:commit])
        assert(v[:review] == 'wartet', 'not waiting')
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :commit => v[:commit], :note => note)
            MATCH (v:LernAppVersion {app: $id, commit: $commit})
            SET v.review = 'zurückgegeben', v.note = $note
            RETURN v.commit;
        END_OF_QUERY
        lernapp_mail_to_teacher(teacher_email, "Lern-App: #{v[:tag]} kommt zurück (#{app[:id]})", <<~END_OF_TEXT.strip)
            die Version #{v[:tag]} von »#{app[:title]}« ist nicht freigegeben, mit dieser Anmerkung:

            #{note}

            Gib deiner KI die Anmerkung. Den verbesserten Stand gibst du wieder zur Freigabe.
        END_OF_TEXT
        respond(:ok => true, :versions => lernapp_versions_answer(app))
    end

    post '/api/lernapp_review_every_version' do
        require_lernapp_reviewer!
        data = parse_request_data(:required_keys => [:id, :on], :types => {:on => Object}, :max_value_lengths => {:id => 100})
        assert([true, false].include?(data[:on]), 'on: true or false')
        app, = lernapp_with_owner(data[:id])
        assert(app, 'no such Lern-App')
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :on => data[:on])
            MATCH (a:LernApp {id: $id})
            SET a.review_every_version = $on
            RETURN a.id;
        END_OF_QUERY
        respond(:ok => true, :versions => lernapp_versions_answer(app))
    end

    # permissions.map for the app hosts' nginx (with hosts.txt,
    # include/lernapps.rb); takes effect when nginx reloads (the host script)
    def lernapp_write_permissions
        Main.lernapp_write_host_files
    end
end
