# Lern-Apps, publishing (doc/Lern-Apps.md, »Veröffentlichen«): the dashboard
# fetches each registered app's repository (every LERNAPPS_FETCH_INTERVAL
# seconds and on request), checks the newest commit of the main branch and
# every new version tag (lernapp_versions.rb) and keeps what passes in its own
# folder, with a preview at https://vorschau.<app domain>/<id>/<commit>/.
#
#   (:LernAppVersion {app, commit, tag, version, check, messages, values,
#                     status, reasons, note, created, checked_at, approved_at,
#                     published_at})-[:OF]->(:LernApp)
#
# One node per checked commit; tag is nil for a commit of the main branch
# without one (only the newest is kept). check: ok | fehler. A tag that
# passes is submitted, status:
#   wartet auf Freigabe – the first version, or one that changes what the
#                         review approved (reasons); the review approves
#                         (→ bereit) or returns it (→ zurückgegeben, note)
#   bereit              – the teacher can publish it
#   veröffentlicht      – is or was live
# Only the exact commit of a tag goes live; a moved tag keeps its first
# commit. On the app: approved (JSON of LernAppCheck.approval_values),
# live_commit, live_tag, latest_commit, fetch_error, fetched_at,
# fetch_requested_at, status_key (private repositories), review_every_version.
# Publishing sets level, capabilities and purpose from the version.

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

    # checks one commit and keeps its files if it passes: [messages, manifest]
    def self.lernapp_check_commit(id, commit)
        root = File.join(LernAppHosts.dir, 'tmp', "#{id}-#{commit}-#{SecureRandom.hex(4)}")
        entries = LernAppGit.tree(id, commit)
        unless entries && LernAppGit.export(id, commit, root)
            return [[LernAppCheck.message('fehler', 'Der Commit konnte nicht gelesen werden.')], nil]
        end
        result = LernAppCheck.run(entries, root, id)
        if LernAppCheck.ok?(result[:messages])
            LernAppStore.install(id, commit, root, result[:dir], result[:files])
        end
        [result[:messages], result[:manifest]]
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

    def self.lernapp_fetch_now(id)
        row = $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id).first
            MATCH (a:LernApp {id: $id})-[:REGISTERED_BY]->(u:User)
            RETURN a, u.email AS email;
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
        tags = LernAppGit.tags(id)
        known = lernapp_versions_of(id).to_h { |v| [v[:commit], v] }
        tagged = known.values.select { |v| v[:tag] }.to_h { |v| [v[:tag], v[:commit]] }
        submitted = known.values.select { |v| v[:tag] && v[:check] == 'ok' }.map { |v| v[:version] }
        approved = lernapp_json(app[:approved], nil)

        jobs = []
        jobs << [head, nil] if head && !known[head]
        tags.sort_by { |tag, _| Gem::Version.new(tag[1..]) }.each do |tag, commit|
            # a tag counts once, with its first commit (tags are not moved)
            next if tagged[tag]
            next if known[commit] && known[commit][:tag]
            jobs << [commit, tag]
        end
        news = []
        jobs.each do |commit, tag|
            v = known[commit]
            if v
                messages = lernapp_json(v[:messages], [])
                manifest_values = lernapp_json(v[:values], nil)
                version = v[:version]
            else
                messages, manifest = lernapp_check_commit(id, commit)
                manifest_values = manifest ? LernAppCheck.approval_values(manifest) : nil
                version = manifest.is_a?(Hash) && manifest['version'].is_a?(String) ? manifest['version'] : nil
                manifest_for_tag = manifest
            end
            status = nil
            reasons = []
            if tag
                messages += LernAppCheck.tag_messages(tag, manifest_for_tag || {'version' => version}, submitted)
                if LernAppCheck.ok?(messages)
                    submitted << version
                    reasons = LernAppCheck.approval_reasons(manifest_values, approved)
                    if approved.nil?
                        # what the registration said, for the review
                        reasons << "Angemeldet als Stufe #{app[:level]}, lernapp.json sagt Stufe #{manifest_values['level']}." if manifest_values['level'] != app[:level].to_i
                    elsif app[:review_every_version] == true
                        reasons << 'Die Administration gibt jede Version dieser App selbst frei.'
                    end
                    status = reasons.empty? ? 'bereit' : 'wartet auf Freigabe'
                end
            end
            check = LernAppCheck.ok?(messages) ? 'ok' : 'fehler'
            values = {
                :id => id, :commit => commit, :tag => tag, :version => version, :check => check,
                :messages => messages.to_json, :values => manifest_values&.to_json, :status => status,
                :reasons => reasons.to_json, :now => now,
            }
            $neo4j.neo4j_query_expect_one(<<~END_OF_QUERY, values)
                MATCH (a:LernApp {id: $id})
                MERGE (v:LernAppVersion {app: $id, commit: $commit})-[:OF]->(a)
                ON CREATE SET v.created = $now
                SET v.tag = $tag, v.version = $version, v.check = $check, v.messages = $messages,
                    v.values = $values, v.status = $status, v.reasons = $reasons, v.checked_at = $now
                RETURN v.commit;
            END_OF_QUERY
            news << {:tag => tag, :version => version, :commit => commit, :check => check, :status => status, :reasons => reasons, :messages => messages} if tag
        end

        # only the newest untagged commit is kept, with the tagged ones
        live = LernAppStore.live_commit(id)
        $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id, :head => head.to_s, :live => live.to_s)
            MATCH (v:LernAppVersion {app: $id})
            WHERE v.tag IS NULL AND v.commit <> $head AND v.commit <> $live
            DETACH DELETE v;
        END_OF_QUERY
        keep = lernapp_versions_of(id).select { |v| v[:check] == 'ok' || v[:commit] == live }.map { |v| v[:commit] }
        LernAppStore.prune(id, keep + [live].compact)
        $neo4j.neo4j_query(<<~END_OF_QUERY, :id => id, :head => head, :now => now)
            MATCH (a:LernApp {id: $id})
            SET a.latest_commit = $head, a.fetch_error = null, a.fetched_at = $now;
        END_OF_QUERY
        news.each { |x| lernapp_mail_about_version(app, row['email'], x) }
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

    def self.lernapp_mail_about_version(app, teacher_email, x)
        id = app[:id]
        name = "»#{app[:title]}« #{x[:tag]}"
        if x[:check] == 'fehler'
            lines = x[:messages].select { |m| m['art'] == 'fehler' }.first(10).map do |m|
                "- #{[m['datei'], m['zeile']].compact.join(':')}#{m['datei'] ? ': ' : ''}#{m['text']}"
            end
            lernapp_mail(teacher_email, "Lern-App: #{x[:tag]} hat die Prüfung nicht bestanden (#{id})", <<~END_OF_TEXT.strip)
                die Version #{name} hat die Prüfung nicht bestanden und ist deshalb nicht eingereicht:

                #{lines.join("\n")}

                Alle Meldungen (auch für deine KI): #{WEB_ROOT}/lernapps/#{id}/status.json
                Nach dem Beheben braucht es ein neues Tag mit höherer Version.
            END_OF_TEXT
        elsif x[:status] == 'bereit'
            lernapp_mail(teacher_email, "Lern-App: #{x[:tag]} ist bereit (#{id})", <<~END_OF_TEXT.strip)
                die Version #{name} hat die Prüfung bestanden. Probier sie in der Vorschau aus:

                #{lernapp_preview_url(id, x[:commit])}

                Veröffentlichen kannst du sie im Dashboard unter »Lern-Apps«, »Meine Apps«:
                #{WEB_ROOT}/lernapps#meine
            END_OF_TEXT
        elsif x[:status] == 'wartet auf Freigabe'
            lernapp_mail(WEBSITE_MAINTAINER_EMAIL, "Lern-App-Version wartet auf Freigabe: #{app[:title]} #{x[:tag]} (#{id})", <<~END_OF_TEXT.strip)
                die Version #{name} hat die Prüfung bestanden und wartet auf Freigabe:

                #{x[:reasons].map { |r| "- #{r}" }.join("\n")}

                Vorschau: #{lernapp_preview_url(id, x[:commit])}
                Prüfen: #{WEB_ROOT}/lernapps_admin##{id}
            END_OF_TEXT
        end
    end

    # ---------- what teachers, the review and the app's AI see ----------

    def lernapp_versions_hash(app)
        id = app[:id]
        fetching = @@lernapp_fetching.include?(id)
        versions = Main.lernapp_versions_of(id)
        live = LernAppStore.live_commit(id)
        to_h = lambda do |v|
            h = {
                :commit => v[:commit], :check => v[:check],
                :messages => Main.lernapp_json(v[:messages], []),
            }
            if v[:check] == 'ok' && LernAppStore.present?(id, v[:commit])
                h[:preview] = Main.lernapp_preview_url(id, v[:commit])
                # from level 1 on: with the login and test data (include/lernapp_test.rb)
                h[:level] = Main.lernapp_json(v[:values], {})['level'].to_i
                h[:test] = Main.lernapp_test_url(id, v[:commit]) if h[:level] >= 1
            end
            h
        end
        latest = versions.find { |v| v[:commit] == app[:latest_commit] }
        tags = versions.select { |v| v[:tag] }.sort_by { |v| Gem::Version.new(v[:tag][1..]) }.reverse.map do |v|
            h = to_h.(v).merge(:tag => v[:tag], :version => v[:version], :status => v[:status],
                               :needs_approval => v[:status] == 'wartet auf Freigabe',
                               :approval_reasons => Main.lernapp_json(v[:reasons], []),
                               :live => v[:commit] == live, :published_at => v[:published_at],
                               :checked_at => v[:checked_at])
            h[:note] = v[:note] if v[:note]
            h
        end
        {
            :id => id,
            :latest => latest ? to_h.(latest) : nil,
            :tags => tags,
            :live => tags.find { |t| t[:live] }&.dig(:tag),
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
    #   bereit           – a version is approved, newer than the live one (teacher)
    #   wartet_freigabe  – the review (registration or a version)
    #   version_zurueck  – the review returned the newest version (the AI)
    #   pruefung_fehler  – the newest state fails the check (the AI)
    #   live             – published, nothing new (teacher: give it to classes)
    #   kein_stand       – nothing fetched yet (the AI pushes)
    #   ohne_tag         – checked, no version handed in yet (the AI tags)
    def lernapp_stage(app)
        id = app[:id]
        versions = Main.lernapp_versions_of(id)
        order = lambda { |v| Gem::Version.new(v[:tag][1..]) rescue Gem::Version.new('0') }
        tags = versions.select { |v| v[:tag] }.sort_by { |v| order.(v) }.reverse
        live_commit = LernAppStore.live_commit(id)
        live_index = tags.index { |v| v[:commit] == live_commit } || tags.size
        newer = tags[0...live_index]
        result = lambda { |stage, v = nil| {:stage => stage, :stage_tag => v && v[:tag], :stage_note => v && v[:note]}.compact }
        return result.('zurueckgegeben') if app[:status] == 'zurückgegeben'
        # a private repository can't be fetched before its key is entered
        return result.('schluessel') if app[:repo_private] == true && app[:deploy_key_added] != true
        return result.('holen_fehler') if app[:fetch_error]
        if app[:status] == 'aktiv'
            ready = newer.find { |v| v[:check] == 'ok' && v[:status] == 'bereit' }
            return result.('bereit', ready) if ready
            waiting = newer.find { |v| v[:check] == 'ok' && v[:status] == 'wartet auf Freigabe' }
            return result.('wartet_freigabe', waiting) if waiting
        else
            # the review approves the first version and enables the app
            submitted = tags.find { |v| v[:check] == 'ok' && v[:status] != 'zurückgegeben' }
            return result.('wartet_freigabe', submitted) if submitted
        end
        newest = tags.first
        return result.('version_zurueck', newest) if newest && newest[:check] == 'ok' && newest[:status] == 'zurückgegeben' && newest[:commit] != live_commit
        latest = versions.find { |v| v[:commit] == app[:latest_commit] }
        return result.('pruefung_fehler', newest) if newest && newest[:check] != 'ok' && newest[:commit] != live_commit
        return result.('pruefung_fehler') if latest && latest[:check] != 'ok'
        return result.('live', tags[live_index]) if live_commit
        return result.('live') if LernAppStore.published?(id)
        return result.('kein_stand') if versions.empty?
        result.('ohne_tag')
    end

    def lernapp_status_key(app)
        return nil unless app[:repo_private] == true
        return app[:status_key] if app[:status_key]
        key = RandomTag.generate(24)
        neo4j_query(<<~END_OF_QUERY, :id => app[:id], :key => key)
            MATCH (a:LernApp {id: $id})
            SET a.status_key = coalesce(a.status_key, $key);
        END_OF_QUERY
        neo4j_query("MATCH (a:LernApp {id: $id}) RETURN a.status_key AS key;", :id => app[:id]).first['key']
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

    def lernapp_versions_answer(app)
        app = neo4j_query("MATCH (a:LernApp {id: $id}) RETURN a;", :id => app[:id]).first['a']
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
        app, = require_lernapp_owner_or_reviewer!(data[:id])
        respond(:ok => true, :versions => lernapp_versions_answer(app))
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
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :commit => v[:commit], :tag => v[:tag], :now => Time.now.to_i, :level => values['level'].to_i, :capabilities => values['capabilities'] || [], :purpose => values['purpose'])
            MATCH (a:LernApp {id: $id})
            MATCH (v:LernAppVersion {app: $id, commit: $commit})
            SET a.live_commit = $commit, a.live_tag = $tag, a.level = $level, a.capabilities = $capabilities,
                a.purpose = $purpose, a.updated = $now,
                v.status = 'veröffentlicht', v.published_at = $now
            RETURN a.id;
        END_OF_QUERY
        lernapp_write_permissions
    end

    # »Veröffentlichen«: the teacher a ready version or one that was live
    # before (unchanged against the approval); the review any version that
    # was approved
    post '/api/lernapp_publish' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id, :commit], :max_value_lengths => {:id => 100, :commit => 40})
        app, = require_lernapp_owner_or_reviewer!(data[:id])
        assert(app[:status] == 'aktiv', 'Lern-App is not active')
        v = lernapp_version!(app[:id], data[:commit])
        assert(v[:check] == 'ok' && v[:tag], 'not a submitted version')
        if lernapp_reviewer_logged_in?
            assert(%w(bereit veröffentlicht).include?(v[:status]), 'not approved')
        else
            assert(v[:status] == 'bereit' || (v[:status] == 'veröffentlicht' &&
                LernAppCheck.approval_reasons(Main.lernapp_json(v[:values], {}), Main.lernapp_json(app[:approved], nil)).empty?), 'needs the review')
        end
        lernapp_publish!(app, v)
        answer = lernapp_versions_answer(app)
        # »Alle Apps« on the same page lists it from now on
        answer[:catalog] = lernapps_catalog
        respond(:ok => true, :versions => answer)
    end

    # ---------- the review ----------

    post '/api/lernapp_version_approve' do
        require_lernapp_reviewer!
        data = parse_request_data(:required_keys => [:id, :commit], :max_value_lengths => {:id => 100, :commit => 40})
        app, teacher_email = lernapp_with_owner(data[:id])
        v = lernapp_version!(app[:id], data[:commit])
        assert(v[:check] == 'ok' && %w(wartet\ auf\ Freigabe zurückgegeben).include?(v[:status]), 'not waiting')
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :commit => v[:commit], :values => v[:values], :now => Time.now.to_i)
            MATCH (a:LernApp {id: $id})
            MATCH (v:LernAppVersion {app: $id, commit: $commit})
            SET a.approved = $values, v.status = 'bereit', v.approved_at = $now, v.note = null
            RETURN a.id;
        END_OF_QUERY
        # the first version: the review enables the registration as well;
        # the mail about that one says what to do
        if app[:status] == 'aktiv'
            lernapp_mail_to_teacher(teacher_email, "Lern-App: #{v[:tag]} ist freigegeben (#{app[:id]})", <<~END_OF_TEXT.strip)
                die Version #{v[:tag]} von »#{app[:title]}« ist freigegeben. Probier sie in der Vorschau aus:

                #{Main.lernapp_preview_url(app[:id], v[:commit])}

                Veröffentlichen kannst du sie im Dashboard unter »Lern-Apps«, »Meine Apps«:
                #{WEB_ROOT}/lernapps#meine
            END_OF_TEXT
        end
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
        assert(v[:status] == 'wartet auf Freigabe', 'not waiting')
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :commit => v[:commit], :note => note)
            MATCH (v:LernAppVersion {app: $id, commit: $commit})
            SET v.status = 'zurückgegeben', v.note = $note
            RETURN v.commit;
        END_OF_QUERY
        lernapp_mail_to_teacher(teacher_email, "Lern-App: #{v[:tag]} kommt zurück (#{app[:id]})", <<~END_OF_TEXT.strip)
            die Version #{v[:tag]} von »#{app[:title]}« ist nicht freigegeben, mit dieser Anmerkung:

            #{note}

            Nach dem Ändern braucht es ein neues Tag mit höherer Version.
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
