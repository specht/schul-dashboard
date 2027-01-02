# Lern-Apps, phase 1 (doc/Lern-Apps.md, »Ablauf«, step 4; plan in
# review/2026-12/learning-apps.md): a teacher registers an app once (/lernapps,
# »Meine Apps«) – its address <id>.<LERNAPPS_DOMAIN>, the repository, the tier –
# and the administration reviews it (/lernapps_admin, role
# can_approve_lernapps): »Zurückgeben« with a note, or »Freischalten«. Nothing
# is fetched from git yet: the files of the released version are put into the
# app's folder by hand. The rules without a database are in lernapp_rules.rb.
#
# Addresses: whenever the set of active apps changes (enabling, deleting),
# the dashboard writes their ids to /internal/lernapps/hosts.txt
# (LernAppHosts); lernapps_hosts.rb on the host sets up each address within a
# few minutes and answers in hosts-status.json, which the pages show.
#
#   (:LernApp {id, title, subject, repo, repo_private, deploy_key_public,
#              deploy_key_added, level, purpose,
#              capabilities, note, rights_confirmed, status, review_note,
#              created, updated, enabled_at})-[:REGISTERED_BY]->(:User)
#
# status: angemeldet | zurückgegeben | aktiv
#
# A private repository gets a read-only deploy key (LernAppKeys in
# lernapp_rules.rb): the private key in /internal/lernapps/keys/<id>, only the
# public key on the node. The teacher enters it in the repository and says so
# (deploy_key_added); nothing checks the access yet.
#
# Teachers give an active app to a group (»Zuweisen« in »Alle Apps«):
#
#   (:LernAppAssignment {id, kind, lesson_key, klasse, emails, due, note,
#                        start_page, settings, created, updated})-[:FOR_APP]->(:LernApp)
#   (:LernAppAssignment)-[:BY]->(:User)
#
# kind: course (lesson_key: a course the teacher teaches) | class (klasse: a
# class the teacher teaches or leads; 11 and 12 only to those who lead them)
# | students (emails: students of the teacher's courses). Checked on the
# server (LernAppTargets.allowed); who it reaches is worked out when it is
# read, so changes to courses and classes count at once. due: YYYY-MM-DD or
# nil, note: one line or nil. Students see their assignments on /lernapps
# (one entry per app) and, when the teacher chose it (start_page), on the
# start page until the due date; deleting an app deletes them. settings: the
# teacher's settings as JSON (LernAppSettings), nil if the app has none; the
# app gets them in ready(): those of the assignment it was opened through,
# else of the newest assignment that reaches the student, else the defaults.
#
# Settings with »scope": "teacher« each teacher chooses once for all her
# assignments of the app (»Deine Einstellungen«), not per assignment:
#
#   (:LernAppTeacherSettings {app, json, updated})-[:OF]->(:User)
#
# A student gets those of the teacher of the assignment found above (then
# what an older assignment holds, then the default); a teacher opening the
# app gets her own. Deleting an app deletes them.

# where the apps live, each at https://<id>.<LERNAPPS_DOMAIN>/ (optional
# setting in credentials.rb; scheme and port as in WEB_ROOT)
LERNAPPS_DOMAIN = 'apps.gymnasiumsteglitz.de' unless defined?(LERNAPPS_DOMAIN)
LERNAPPS_SPEC_URL = 'https://github.com/specht/schul-dashboard/blob/master/doc/Lern-Apps.md'

class Main < Sinatra::Base
    def lernapp_origin(id)
        LernAppOrigin.of(id, LERNAPPS_DOMAIN, WEB_ROOT)
    end

    def lernapp_url(id)
        "#{lernapp_origin(id)}/"
    end

    # the folder an active app is served from (the app hosts' nginx: /lernapps/live/<id>)
    def lernapp_live_dir(id)
        File.join(LernAppHosts.dir, 'live', id)
    end

    def lernapp_reviewer_logged_in?
        user_with_role_logged_in?(:can_approve_lernapps)
    end

    def require_lernapp_reviewer!
        assert(lernapp_reviewer_logged_in?)
    end

    # the subjects to choose from (the dashboard's list, without LK/GK)
    def lernapps_subjects
        LernAppRules.subject_names(@@faecher.values)
    end

    def lernapp_hash(node, email, with_teacher)
        h = {
            :id => node[:id],
            :title => node[:title],
            :subject => node[:subject],
            :repo => node[:repo],
            :repo_private => node[:repo_private] == true,
            :deploy_key_public => node[:repo_private] == true ? node[:deploy_key_public] : nil,
            :deploy_key_added => node[:deploy_key_added] == true,
            # nil until the first check read lernapp.json
            :level => node[:level].nil? ? nil : node[:level].to_i,
            :purpose => node[:purpose],
            :capabilities => node[:capabilities] || [],
            :note => node[:note],
            :status => node[:status],
            :review_note => node[:review_note],
            :created => node[:created],
            :updated => node[:updated],
            :enabled_at => node[:enabled_at],
            :url => lernapp_url(node[:id]),
            :catalog_hidden => node[:catalog_hidden] == true,
            :published => LernAppStore.published?(node[:id]),
            :live_tag => node[:live_tag],
        }
        # where it stands and who acts next (»Meine Apps«)
        h.merge!(lernapp_stage(node)) unless with_teacher
        if node[:status] == 'aktiv'
            # the address, as the host script reports it (none yet: being set up)
            host = lernapp_host_status[node[:id]] || {}
            h[:host_state] = host['state'] || 'wartet'
            h[:host_message] = host['message'].to_s[0, 300] if with_teacher && host['state'] == 'fehler'
        end
        if with_teacher
            h[:teacher_email] = email
            h[:teacher] = (@@user_info[email] || {})[:display_name] || email
        end
        h
    end

    # hosts-status.json, once per request
    def lernapp_host_status
        @lernapp_host_status ||= LernAppHosts.read_status
    end

    # hosts.txt (the host script's list: active apps, every app's test
    # address) and permissions.map (the app hosts' nginx: the device
    # permissions of each live version and each test address), after every
    # change of the registrations and at startup
    def self.lernapp_write_host_files
        rows = $neo4j.neo4j_query(<<~END_OF_QUERY).to_a
            MATCH (a:LernApp)
            RETURN a.id AS id, a.status AS status, a.capabilities AS capabilities, a.live_commit AS live_commit;
        END_OF_QUERY
        LernAppHosts.write(rows.map { |row| {:id => row['id'], :status => row['status']} })
        with_caps = rows.reject { |row| (row['capabilities'] || []).empty? }
        live = with_caps.select { |row| row['status'] == 'aktiv' && row['live_commit'] }.map { |row| [row['id'], row['capabilities']] }
        test = with_caps.map { |row| ["#{LernAppOrigin::TEST_PREFIX}#{row['id']}", row['capabilities']] }
        LernAppPermissions.write(live + test)
    end

    def lernapp_write_hosts
        Main.lernapp_write_host_files
    end

    # one registration with the email of the teacher who registered it, or nil
    def lernapp_with_owner(id)
        row = neo4j_query(<<~END_OF_QUERY, :id => id).first
            MATCH (a:LernApp {id: $id})-[:REGISTERED_BY]->(u:User)
            RETURN a, u.email AS email;
        END_OF_QUERY
        row ? [row['a'], row['email']] : nil
    end

    # the session user's own registrations, newest first
    def lernapps_mine
        feedback = lernapp_feedback_counts(@session_user[:email])
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email]).map do |row|
            MATCH (a:LernApp)-[:REGISTERED_BY]->(u:User {email: $email})
            RETURN a
            ORDER BY a.created DESC, a.id;
        END_OF_QUERY
            # open reports (include/lernapp_feedback.rb)
            counts = feedback[row['a'][:id]]
            lernapp_hash(row['a'], @session_user[:email], false).merge(:feedback_open => counts[:feedback], :fehler_open => counts[:fehler])
        end
    end

    # every registration for the review: open ones first (the oldest on top),
    # then the returned ones, then the active ones (newest first)
    def lernapps_all
        rows = neo4j_query(<<~END_OF_QUERY).map { |row| lernapp_hash(row['a'], row['email'], true) }
            MATCH (a:LernApp)-[:REGISTERED_BY]->(u:User)
            RETURN a, u.email AS email;
        END_OF_QUERY
        rows.sort_by do |a|
            rank = LernAppRules::STATUSES.index(a[:status]) || 9
            [rank, rank == 0 ? a[:updated].to_i : -a[:updated].to_i, a[:id].to_s]
        end
    end

    # what the pages need from the server, as JSON for a <script>: the review
    # page (admin), the teachers' and the students' /lernapps
    def lernapps_page_json(admin)
        data = {
            :domain => LERNAPPS_DOMAIN,
            :levels => LernAppRules::LEVELS,
            :capabilities => LernAppRules::CAPABILITIES,
        }
        if admin
            data[:apps] = lernapps_all
        elsif teacher_logged_in?
            data[:role] = 'teacher'
            data[:apps] = lernapps_mine
            data[:subjects] = lernapps_subjects
            data[:catalog] = lernapps_catalog
            data[:assignments] = lernapp_assignments_mine
            data[:targets] = lernapp_target_choices
            data[:note_max] = LernAppTargets::NOTE_MAX
            # the text for an app's AI (»Text für deine KI«)
            data[:web_root] = WEB_ROOT
            data[:spec_url] = LERNAPPS_SPEC_URL
            data[:states] = lernapp_my_states
        else
            data[:role] = 'schueler'
            data[:catalog] = lernapps_catalog
            data[:assigned] = lernapps_assigned_to_me
            data[:states] = lernapp_my_states
        end
        data.to_json.gsub('</', '<\\/')
    end

    # /lernapps: teachers (their apps, all apps, what they gave) and students
    # (what was given to them, all apps); parents nothing
    # students see »Lern-Apps« (menu, page) only once a teacher has given
    # them an app – or when an app keeps data for them this school year (so
    # they can see and delete it); once per request
    def lernapps_for_student?
        return false unless schueler_logged_in?
        return @lernapps_for_student unless @lernapps_for_student.nil?
        @lernapps_for_student = !lernapps_assigned_to_me.empty? || neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :school_year => lernapp_school_year).first['n'] > 0
            MATCH (s:LernAppState {school_year: $school_year})-[:OF]->(:User {email: $email})
            RETURN count(s) AS n;
        END_OF_QUERY
    end

    def this_is_a_page_for_lernapps
        redirect "#{WEB_ROOT}/", 303 unless teacher_logged_in? || lernapps_for_student?
    end

    # ---------- the active apps, and who may use them ----------

    # what a teacher gives their AI to start (»Meine Apps«): the guide, with
    # this school's addresses for <dashboard> and <app-domain>; for a new
    # app or one that exists already
    def lernapps_ai_prompt(kind = :neu)
        dashboard = WEB_ROOT.sub(%r{\Ahttps?://}, '').chomp('/')
        addresses = "Bei uns ist <dashboard> #{dashboard} und <app-domain> #{LERNAPPS_DOMAIN}."
        if kind == :vorhanden
            <<~END_OF_TEXT.strip
                Ich habe schon eine Lern-App in diesem Repository und möchte sie im Schul-Dashboard meiner Schule veröffentlichen. Pass sie an die Vorgaben dieser Anleitung an, vor allem an den Teil »Für die KI«:
                #{LERNAPPS_SPEC_URL}

                #{addresses}

                Die Anleitung wird weiterentwickelt: Lies sie zu Beginn jeder Arbeit an der App neu von dieser Adresse, nicht aus dem Gedächtnis, und übernimm, was unter »Änderungen an diesen Vorgaben« neu ist.

                Geh so vor:
                1. Lies die Anleitung und das Repository. Sag mir, was sich ändern muss und welche Stufe passt, bevor du etwas änderst.
                2. Besteht die App aus einer großen Datei, teile sie zuerst auf, in einem eigenen Commit und ohne sonst etwas zu ändern, und prüfe, dass alles wie vorher funktioniert.
                3. Ergänze dann lernapp.json, die Lizenzangaben, die Schnittstelle und automatische Tests.
                4. Frag mich, ob ich einzelne Übungen als Hausaufgabe auswählen möchte (Einstellung vom Typ »tasks«), und rüste das dann nach.
                5. Frag mich, wenn eine Vorgabe der App im Weg steht, statt sie zu umgehen.

                Lade jeden Stand hoch (git push), damit ich ihn in der Vorschau ausprobieren kann. Was live geht, entscheide ich im Dashboard.
            END_OF_TEXT
        else
            <<~END_OF_TEXT.strip
                Bau mit mir eine Lern-App für das Schul-Dashboard meiner Schule. Halte dich genau an die Vorgaben in dieser Anleitung, vor allem an den Teil »Für die KI«:
                #{LERNAPPS_SPEC_URL}

                #{addresses}

                Die Anleitung wird weiterentwickelt: Lies sie zu Beginn jeder Arbeit an der App neu von dieser Adresse, nicht aus dem Gedächtnis, und übernimm, was unter »Änderungen an diesen Vorgaben« neu ist. Schreib in die AGENTS.md des Repositorys, nach welchem Stand der Anleitung die App gebaut ist (Vorlage in der Anleitung).

                Frag mich, wenn eine Vorgabe der App im Weg steht, statt sie zu umgehen. Leg das Repository an und hilf mir, es bei Codeberg, GitHub oder GitLab hochzuladen. Schreib automatische Tests, wie es die Anleitung empfiehlt, und lass sie vor jedem Hochladen laufen.

                Die App soll:
            END_OF_TEXT
        end
    end

    # every active app with a published version, by subject and name: what
    # the list shows (before the first publishing its address shows
    # nothing). Apps the review keeps out of the catalog (»Nur zum Testen«)
    # only the teacher who registered them and the review see
    def lernapps_catalog
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :all => lernapp_reviewer_logged_in?).map do |row|
            MATCH (a:LernApp {status: 'aktiv'})-[:REGISTERED_BY]->(u:User)
            WHERE $all OR u.email = $email OR coalesce(a.catalog_hidden, false) = false
            RETURN a, u.email AS email;
        END_OF_QUERY
            a = row['a']
            next nil unless LernAppStore.published?(a[:id])
            info = @@user_info[row['email']] || {}
            {
                :id => a[:id], :title => a[:title], :subject => a[:subject], :level => a[:level].to_i,
                :capabilities => a[:capabilities] || [], :url => lernapp_url(a[:id]),
                :teacher => info[:display_name_official] || info[:display_name] || '',
                # the form in »Zuweisen«
                :settings => teacher_logged_in? ? lernapp_settings_for_page(a[:id]) : nil,
                # what the teacher chose once for the app (»Deine Einstellungen«)
                :my_settings => teacher_logged_in? ? lernapp_my_teacher_settings(a[:id]) : nil,
            }.compact
        end.compact.sort_by { |a| [LernAppRules.sort_key(a[:subject]), LernAppRules.sort_key(a[:title]), a[:id]] }
    end

    # the settings of the live version (LernAppManifest.settings)
    def lernapp_live_settings(app_id)
        @lernapp_live_settings ||= {}
        @lernapp_live_settings[app_id] ||= lernapp_values_declared(app_id)['settings']
    end

    # the same for the dialog: example pictures as addresses of the dashboard
    # (the app's own address needs its own login)
    # (exercises to choose from, »rows_list«: a »tasks« setting, or a »lines«
    # one whose items are the rows of a grid; lernapp_tasks)
    def lernapp_settings_for_page(app_id)
        version = LernAppStore.live_commit(app_id) || 'x'
        lernapp_live_settings(app_id).map do |s|
            tasks = %w(lines tasks).include?(s['type']) ? lernapp_tasks(app_id, s['key']) : nil
            s = s.reject { |k, _| k == 'list' }.merge('rows_list' => {'count_setting' => tasks[:count_setting]}.compact) if tasks
            next s unless s['options']
            s.merge('options' => s['options'].each_with_index.map do |o, i|
                o['example'] ? o.merge('example' => "/api/lernapp_beispielbild/#{app_id}/#{s['key']}/#{i}?v=#{version[0, 12]}") : o
            end)
        end
    end

    # the settings a teacher chose once for an app (»scope": "teacher«),
    # as stored: {app id => Hash}
    def lernapp_teacher_settings_of(email)
        @lernapp_teacher_settings_of ||= {}
        @lernapp_teacher_settings_of[email] ||= neo4j_query(<<~END_OF_QUERY, :email => email).to_h do |row|
            MATCH (s:LernAppTeacherSettings)-[:OF]->(:User {email: $email})
            RETURN s.app AS app, s.json AS json
            ORDER BY s.updated;
        END_OF_QUERY
            v = JSON.parse(row['json'].to_s) rescue nil
            [row['app'], v.is_a?(Hash) ? v : {}]
        end
    end

    # the logged-in teacher's choices for the settings chosen per teacher:
    # {key => value} (the default where she hasn't chosen), nil if the app
    # has none
    def lernapp_my_teacher_settings(app_id)
        declared = LernAppSettings.per_teacher(lernapp_live_settings(app_id))
        return nil if declared.empty?
        LernAppSettings.effective(declared, {}, lernapp_teacher_settings_of(@session_user[:email])[app_id])
    end

    # the stored settings of an assignment (a Hash) or nil
    def lernapp_assignment_settings(x)
        return nil unless x[:settings].is_a?(String)
        v = JSON.parse(x[:settings]) rescue nil
        v.is_a?(Hash) ? v : nil
    end

    def lernapp_target_data
        {
            :lessons_for_shorthand => @@lessons_for_shorthand, :lesson_keys => @@lessons[:lesson_keys],
            :schueler_for_lesson => @@schueler_for_lesson, :klassen_for_shorthand => @@klassen_for_shorthand,
            :klassenleiter => @@klassenleiter, :klassen_order => @@klassen_order,
        }
    end

    # the session teacher's courses, classes and students
    def lernapp_allowed_targets
        @lernapp_allowed_targets ||= LernAppTargets.allowed(@session_user[:shorthand], lernapp_target_data)
    end

    def lernapp_course_label(key)
        ((@@lessons[:lesson_keys][key] || {})[:pretty_folder_name] || key).to_s
    end

    def lernapp_student_name(email)
        (@@user_info[email] || {})[:display_name] || email
    end

    # a course in the dialog, with its next lessons and its year
    def lernapp_course_choice(key)
        {:key => key, :label => lernapp_course_label(key), :days => lernapp_lesson_days(key),
         :klassen => (@@lessons[:lesson_keys][key] || {})[:klassen] || []}.merge(lernapp_course_level(key))
    end

    # the choices of the dialog: courses and single students (an app is given
    # to courses, not to classes; assignments to a class from before
    # 2027-01-02 keep working until they are changed or removed)
    def lernapp_target_choices
        allowed = lernapp_allowed_targets
        courses_of = Hash.new { |h, k| h[k] = [] }
        allowed[:courses].each { |key| (@@schueler_for_lesson[key] || []).each { |email| courses_of[email] << key } }
        {
            :courses => allowed[:courses].map { |key| lernapp_course_choice(key) },
            :students => allowed[:students].map do |email|
                info = @@user_info[email] || {}
                {:email => email, :name => lernapp_student_name(email), :klasse => tr_klasse(info[:klasse].to_s), :courses => courses_of[email].uniq}
            end.sort_by { |x| [@@klassen_order.index((@@user_info[x[:email]] || {})[:klasse]) || 999, LernAppRules.sort_key(x[:name])] },
        }
    end

    # whom an assignment names, in words
    def lernapp_target_label(x)
        case x[:kind]
        when 'course' then lernapp_course_label(x[:lesson_key])
        when 'class' then "Klasse #{tr_klasse(x[:klasse].to_s)}"
        else
            names = (x[:emails] || []).map { |e| lernapp_student_name(e) }
            names.size <= 3 ? names.join(', ') : "#{names.size} Schüler:innen"
        end
    end

    def lernapp_assignment_hash(x, a)
        {
            :id => x[:id], :kind => x[:kind], :lesson_key => x[:lesson_key], :klasse => x[:klasse],
            :ansicht_url => lernapp_ansicht_url(a[:id], x[:id]),
            :emails => x[:emails] || [], :due => x[:due], :note => x[:note], :created => x[:created],
            :start_page => LernAppTargets.start_page?(x), :lesson_offset => x[:lesson_offset],
            :for => lernapp_for_some(x),
            :target => lernapp_target_label(x), :app_id => a[:id], :app_title => a[:title], :url => lernapp_url(a[:id]),
            :level => a[:level].to_i,
            :settings => lernapp_assignment_settings(x),
            :workload => lernapp_workload(x, a[:id]),
            # (the exercises are in :workload)
            :settings_summary => LernAppSettings.summary(lernapp_live_settings(a[:id]).reject { |s| s['type'] == 'tasks' }, lernapp_assignment_settings(x)),
        }
    end

    # what the session teacher gave (active apps only), newest first
    def lernapp_assignments_mine
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email]).map { |row| lernapp_assignment_hash(row['x'], row['a']) }
            MATCH (u:User {email: $email})<-[:BY]-(x:LernAppAssignment)-[:FOR_APP]->(a:LernApp {status: 'aktiv'})
            RETURN x, a
            ORDER BY x.created DESC, x.id;
        END_OF_QUERY
    end

    # what was given to the session student (active apps only), one entry per
    # app: those with a due date first (the nearest on top), then the newest
    def lernapps_assigned_to_me
        LernAppTargets.one_per_app(lernapp_assignments_for_me, Date.today.strftime('%Y-%m-%d'))
    end

    # the assignments that reach the student: {'x', 'a', 'teacher'} (read
    # once per request)
    def lernapp_assignment_rows_for_me
        return @lernapp_assignment_rows_for_me if @lernapp_assignment_rows_for_me
        email = @session_user[:email]
        klasse = (@@user_info[email] || {})[:klasse]
        keys = (@@lessons_for_user[email] || []).to_a
        rows = neo4j_query(<<~END_OF_QUERY, :email => email, :klasse => klasse.to_s, :keys => keys)
            MATCH (u:User)<-[:BY]-(x:LernAppAssignment)-[:FOR_APP]->(a:LernApp {status: 'aktiv'})
            WHERE (x.kind = 'course' AND x.lesson_key IN $keys)
               OR (x.kind = 'class' AND x.klasse = $klasse)
               OR (x.kind = 'students' AND $email IN x.emails)
            RETURN x, a, u.email AS teacher;
        END_OF_QUERY
        @lernapp_assignment_rows_for_me = rows.select { |row| LernAppTargets.applies?(row['x'], email, klasse, keys) }
    end

    # the same for the pages, the newest first
    def lernapp_assignments_for_me
        lernapp_assignment_rows_for_me.map do |row|
            x, a = row['x'], row['a']
            {
                :id => x[:id], :app_id => a[:id], :title => a[:title], :subject => a[:subject], :level => a[:level].to_i,
                :url => lernapp_url_for_student(x, a),
                :teacher => lernapp_teacher_name(row['teacher']),
                :note => x[:note], :due => x[:due], :created => x[:created],
                :start_page => LernAppTargets.start_page?(x),
            }
        end.sort_by { |x| -x[:created].to_i }
    end

    # the start page, »Zu erledigen«: what was put there without a date (with
    # one it is homework: lernapp_homework)
    def lernapp_start_page_items
        return [] unless schueler_logged_in?
        LernAppTargets.one_per_app(lernapp_assignments_for_me.select { |x| LernAppTargets.on_start_page?(x) }, Date.today.strftime('%Y-%m-%d')).map do |x|
            {:kind => 'lernapp', :key => x[:id], :title => x[:title], :teacher => x[:teacher], :note => x[:note], :url => x[:url]}
        end
    end

    # is the id free (no registration has it)?
    def lernapp_id_taken?(id)
        !neo4j_query(<<~END_OF_QUERY, :id => id).first.nil?
            MATCH (a:LernApp {id: $id})
            RETURN a.id;
        END_OF_QUERY
    end

    # the fields of the form, checked; [fields, nil] or [nil, {field,
    # message}]. Name, subject, level, purpose and permissions come from
    # lernapp.json (lernapp_take_manifest, include/lernapp_publish.rb)
    def lernapp_fields_from(data)
        repo, repo_error = LernAppRules.normalize_repo(data[:repo])
        return [nil, {:field => 'repo', :message => repo_error}] if repo_error
        unless [true, false].include?(data[:repo_private])
            return [nil, {:field => 'repo_private', :message => 'Ist das Repository öffentlich oder privat?'}]
        end
        unless data[:rights_confirmed] == true
            return [nil, {:field => 'rights', :message => 'Bitte bestätige, dass du alle Inhalte verwenden darfst.'}]
        end
        note = data[:note].to_s.strip
        return [nil, {:field => 'note', :message => "Die Notiz hat höchstens #{LernAppRules::NOTE_MAX} Zeichen."}] if note.size > LernAppRules::NOTE_MAX
        [{
            :repo => repo,
            :repo_private => data[:repo_private],
            :note => note.empty? ? nil : note,
        }, nil]
    end

    LERNAPP_FORM_KEYS = {
        :required_keys => [:repo, :repo_private, :rights_confirmed],
        # (title, subject, level, purpose, capabilities: from lernapp.json;
        # open_without_login: gone, every app needs the login; all still
        # accepted from older pages, and ignored)
        :optional_keys => [:open_without_login, :note, :title, :subject, :level, :purpose, :capabilities],
        :types => {:rights_confirmed => Object, :open_without_login => Object, :repo_private => Object,
                   :level => Object, :capabilities => Array},
        :max_body_length => 8 * 1024,
        :max_value_lengths => {:id => 100, :title => 200, :subject => 100, :repo => 400,
                               :purpose => 1000, :note => 4000},
    }

    def parse_lernapp_form
        parse_request_data(:required_keys => [:id] + LERNAPP_FORM_KEYS[:required_keys],
                           :optional_keys => LERNAPP_FORM_KEYS[:optional_keys],
                           :types => LERNAPP_FORM_KEYS[:types],
                           :max_body_length => LERNAPP_FORM_KEYS[:max_body_length],
                           :max_value_lengths => LERNAPP_FORM_KEYS[:max_value_lengths])
    end

    # every field of a registration, as lines for the mails
    def lernapp_mail_fields(id, f)
        lines = []
        lines << "Adresse: #{lernapp_url(id)}"
        lines << "Repository: #{f[:repo]} (#{f[:repo_private] ? 'privat' : 'öffentlich'})"
        if f[:repo_private]
            lines << "Deploy-Schlüssel eingetragen: #{f[:deploy_key_added] ? 'ja' : 'nein'}"
        end
        lines << 'Name, Fach, Stufe, Zweck und Berechtigungen: aus lernapp.json (siehe Prüfseite)'
        lines << 'Rechte an allen Inhalten: bestätigt'
        lines << ''
        lines << "Notiz: #{f[:note]}" if f[:note]
        lines.join("\n").strip
    end

    # to the maintainer, an answer goes to the teacher
    def lernapp_mail_registered(id, f, changed)
        email = @session_user[:email]
        name = @session_user[:display_name] || email
        plain = <<~END_OF_TEXT
            #{name} hat #{changed ? 'die Anmeldung einer Lern-App geändert' : 'eine Lern-App angemeldet'}.

            #{lernapp_mail_fields(id, f)}

            Von: #{name}, #{email}
            Prüfen: #{WEB_ROOT}/lernapps_admin##{id}

            Antworten geht direkt an #{name}.
        END_OF_TEXT
        reply = Mail::Address.new(email)
        reply.display_name = name
        mail_subject = "Lern-App #{changed ? 'geändert' : 'angemeldet'}: #{f[:title]} (#{id})"
        deliver_mail(plain) do
            to WEBSITE_MAINTAINER_EMAIL
            from SMTP_FROM
            reply_to reply.to_s
            subject mail_subject
        end
    end

    # to the teacher, an answer goes to the reviewer
    def lernapp_mail_to_teacher(teacher_email, mail_subject, text)
        name = @session_user[:display_name] || @session_user[:email]
        plain = <<~END_OF_TEXT
            Hallo,

            #{text}

            Viele Grüße,
            #{name}
        END_OF_TEXT
        reply = Mail::Address.new(@session_user[:email])
        reply.display_name = name
        deliver_mail(plain) do
            to teacher_email
            from SMTP_FROM
            reply_to reply.to_s
            subject mail_subject
        end
    end

    # ---------- teachers ----------

    post '/api/lernapp_check_id' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        id = data[:id].strip.downcase
        message = LernAppRules.id_error(id)
        message ||= 'Diese Adresse ist schon vergeben.' if lernapp_id_taken?(id)
        respond(:ok => true, :id => id, :free => message.nil?, :message => message)
    end

    post '/api/lernapp_register' do
        require_teacher!
        data = parse_lernapp_form
        id = data[:id].strip.downcase
        id_error = LernAppRules.id_error(id)
        id_error ||= 'Diese Adresse ist schon vergeben.' if lernapp_id_taken?(id)
        if id_error
            respond(:ok => false, :field => 'id', :message => id_error)
            return
        end
        f, error = lernapp_fields_from(data)
        if error
            respond(error.merge(:ok => false))
            return
        end
        ts = Time.now.to_i
        key = f[:repo_private] ? lernapp_deploy_key(id) : nil
        begin
            neo4j_query_expect_one(<<~END_OF_QUERY, f.merge(:id => id, :email => @session_user[:email], :ts => ts, :key => key))
                MATCH (u:User {email: $email})
                CREATE (a:LernApp {id: $id})
                SET a.title = $id, a.repo = $repo, a.repo_private = $repo_private,
                    a.deploy_key_public = $key, a.deploy_key_added = false,
                    a.capabilities = [],
                    a.catalog_hidden = true,
                    a.note = $note, a.rights_confirmed = true,
                    a.status = 'angemeldet', a.created = $ts, a.updated = $ts
                CREATE (a)-[:REGISTERED_BY]->(u)
                RETURN a.id;
            END_OF_QUERY
        rescue
            LernAppKeys.remove(id) if key
            raise
        end
        lernapp_mail_registered(id, f.merge(:deploy_key_added => false, :title => id), false)
        # its test address
        lernapp_write_hosts
        # the first check right away, not only in the next round
        lernapp_request_fetch(id)
        respond(:ok => true, :id => id, :apps => lernapps_mine)
    end

    # the public deploy key for a private repository (made once per app)
    def lernapp_deploy_key(id)
        LernAppKeys.ensure(id, "lernapp-#{id}@#{LERNAPPS_DOMAIN}")
    end

    # the teacher's own registration
    def require_own_lernapp!(id)
        found = lernapp_with_owner(id)
        assert(found && found[1] == @session_user[:email], 'not your Lern-App')
        found[0]
    end

    # … while it waits or was returned
    def require_own_open_lernapp!(id)
        app = require_own_lernapp!(id)
        assert(%w(angemeldet zurückgegeben).include?(app[:status]), 'Lern-App is active')
        app
    end

    post '/api/lernapp_update' do
        require_teacher!
        data = parse_lernapp_form
        id = data[:id].strip.downcase
        app = require_own_open_lernapp!(id)
        f, error = lernapp_fields_from(data)
        if error
            respond(error.merge(:ok => false))
            return
        end
        # public → private: a key if there is none; kept the other way round
        # (a key already entered stays valid when switching back)
        key = f[:repo_private] ? lernapp_deploy_key(id) : app[:deploy_key_public]
        # a key entered in another repository is not entered in this one
        added = app[:deploy_key_added] == true && app[:repo] == f[:repo]
        neo4j_query_expect_one(<<~END_OF_QUERY, f.merge(:id => id, :email => @session_user[:email], :ts => Time.now.to_i, :key => key, :added => added))
            MATCH (a:LernApp {id: $id})-[:REGISTERED_BY]->(:User {email: $email})
            SET a.repo = $repo, a.repo_private = $repo_private,
                a.deploy_key_public = $key, a.deploy_key_added = $added,
                a.note = $note, a.rights_confirmed = true,
                a.status = 'angemeldet', a.updated = $ts
            REMOVE a.open_without_login
            RETURN a.id;
        END_OF_QUERY
        lernapp_mail_registered(id, f.merge(:deploy_key_added => added, :title => app[:title]), true)
        # the test address' permissions
        lernapp_write_hosts
        lernapp_request_fetch(id) if app[:repo] != f[:repo]
        respond(:ok => true, :id => id, :apps => lernapps_mine)
    end

    # »Schlüssel ist eingetragen« (or not anymore), at any status
    post '/api/lernapp_deploy_key_added' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id, :added], :types => {:added => Object},
                                  :max_value_lengths => {:id => 100})
        assert([true, false].include?(data[:added]))
        app = require_own_lernapp!(data[:id])
        assert(app[:repo_private] == true, 'public repository')
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :email => @session_user[:email], :added => data[:added])
            MATCH (a:LernApp {id: $id})-[:REGISTERED_BY]->(:User {email: $email})
            SET a.deploy_key_added = $added
            RETURN a.id;
        END_OF_QUERY
        # with the key, the dashboard can fetch it now
        lernapp_request_fetch(app[:id]) if data[:added]
        respond(:ok => true, :apps => lernapps_mine)
    end

    # »Zurückziehen« (while it waits or was returned) or »Löschen« (once
    # it is active): the teacher who registered it, with everything (the
    # review: /api/lernapp_delete)
    post '/api/lernapp_withdraw' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        app = require_own_lernapp!(data[:id])
        lernapp_delete!(data[:id])
        if app[:status] == 'aktiv'
            Main.lernapp_mail(WEBSITE_MAINTAINER_EMAIL, "Lern-App gelöscht: #{app[:title]} (#{app[:id]})", <<~END_OF_TEXT.strip)
                #{@session_user[:display_name] || @session_user[:email]} hat die Lern-App »#{app[:title]}« gelöscht, mit ihren Zuweisungen und allem, was sie für Schüler:innen gespeichert hat. Die Adresse #{lernapp_url(app[:id])} ist wieder frei.
            END_OF_TEXT
        end
        respond(:ok => true, :apps => lernapps_mine, :catalog => lernapps_catalog, :assignments => lernapp_assignments_mine)
    end

    # ---------- review ----------

    post '/api/lernapp_return' do
        require_lernapp_reviewer!
        data = parse_request_data(:required_keys => [:id, :review_note],
                                  :max_body_length => 8 * 1024,
                                  :max_value_lengths => {:id => 100, :review_note => 4000})
        found = lernapp_with_owner(data[:id])
        assert(found && found[0][:status] == 'angemeldet', 'Lern-App is not waiting')
        app, teacher_email = found
        review_note = data[:review_note].strip
        if review_note.empty?
            respond(:ok => false, :field => 'review_note', :message => 'Bitte schreib, was noch fehlt.')
            return
        end
        if review_note.size > LernAppRules::REVIEW_NOTE_MAX
            respond(:ok => false, :field => 'review_note', :message => "Die Notiz hat höchstens #{LernAppRules::REVIEW_NOTE_MAX} Zeichen.")
            return
        end
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :review_note => review_note, :ts => Time.now.to_i)
            MATCH (a:LernApp {id: $id})
            SET a.status = 'zurückgegeben', a.review_note = $review_note, a.updated = $ts
            RETURN a.id;
        END_OF_QUERY
        lernapp_mail_to_teacher(teacher_email, "Lern-App zurückgegeben: #{app[:title]} (#{app[:id]})", <<~END_OF_TEXT.strip)
            deine Anmeldung der Lern-App »#{app[:title]}« (#{lernapp_url(app[:id])}) kommt mit dieser Anmerkung zurück:

            #{review_note}

            Du kannst die Anmeldung im Dashboard unter »Lern-Apps« ändern und wieder einreichen:
            #{WEB_ROOT}/lernapps
        END_OF_TEXT
        respond(:ok => true, :apps => lernapps_all)
    end

    post '/api/lernapp_enable' do
        require_lernapp_reviewer!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        found = lernapp_with_owner(data[:id])
        assert(found && found[0][:status] == 'angemeldet', 'Lern-App is not waiting')
        app, teacher_email = found
        ts = Time.now.to_i
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :ts => ts)
            MATCH (a:LernApp {id: $id})
            SET a.status = 'aktiv', a.enabled_at = $ts, a.updated = $ts
            RETURN a.id;
        END_OF_QUERY
        # one step for the review: enabling approves the version the teacher
        # handed in too, which the teacher can then publish
        first = Main.lernapp_versions_of(app[:id]).find { |v| v[:check] == 'ok' && v[:review] == 'wartet' }
        lernapp_approve_version!(app, first) if first
        lernapp_write_hosts
        next_step = if first
            "Die Version #{first[:tag]} ist freigegeben. Probier sie in der Vorschau aus und veröffentliche sie im Dashboard unter »Lern-Apps«, »Meine Apps«. Dann ist sie unter dieser Adresse erreichbar:"
        else
            "Sobald eine Version freigegeben ist, veröffentlichst du sie im Dashboard unter »Lern-Apps«, »Meine Apps«. Dann ist sie unter dieser Adresse erreichbar:"
        end
        lernapp_mail_to_teacher(teacher_email, "Lern-App freigegeben: #{app[:title]} (#{app[:id]})", <<~END_OF_TEXT.strip)
            deine Lern-App »#{app[:title]}« ist freigegeben. #{next_step}

            #{lernapp_url(app[:id])}

            #{WEB_ROOT}/lernapps#meine
        END_OF_TEXT
        respond(:ok => true, :apps => lernapps_all)
    end

    # whether other teachers see the app in »Alle Apps« (and can give it):
    # the teacher who registered it decides (»Für andere Lehrkräfte«; new
    # apps start hidden), nobody else – not the review either. Hidden: only
    # she and the review see it there
    post '/api/lernapp_catalog_hidden' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id, :hidden], :types => {:hidden => Object},
                                  :max_value_lengths => {:id => 100})
        found = lernapp_with_owner(data[:id])
        assert(found, 'no such Lern-App')
        assert(found[1] == @session_user[:email], 'not your Lern-App')
        assert([true, false].include?(data[:hidden]))
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => data[:id], :hidden => data[:hidden])
            MATCH (a:LernApp {id: $id})
            SET a.catalog_hidden = $hidden
            RETURN a.id;
        END_OF_QUERY
        respond(:ok => true, :apps => lernapps_mine, :catalog => lernapps_catalog)
    end

    # a registration removed by the review (any status), with what teachers
    # gave of it; the host script takes its address down
    # an app with everything: its assignments, what it kept for people,
    # their logins to it, its versions, test data, key and files
    # ---------- handing an app over (doc/Lern-Apps.md, »Was bleibt, wenn …«) ----------

    # the teachers an app can go to: name and address, by name
    post '/api/lernapp_teachers' do
        require_teacher!
        teachers = @@user_info.select { |email, u| u[:teacher] == true && email != @session_user[:email] }.map do |email, u|
            {:email => email, :name => u[:display_name] || email}
        end
        respond(:ok => true, :teachers => teachers.sort_by { |x| x[:name].downcase })
    end

    # the app's teacher or the review gives the app to another teacher: from
    # now on it is hers – »Meine Apps«, the mails, the reports, the decision
    # about »Alle Apps«; both hear of it
    post '/api/lernapp_handover' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id, :email], :max_value_lengths => {:id => 100, :email => 200})
        app, owner = require_lernapp_owner_or_reviewer!(data[:id])
        target = data[:email].to_s
        assert(@@user_info[target] && @@user_info[target][:teacher] == true, 'not a teacher')
        assert(target != owner, 'already hers')
        neo4j_query_expect_one(<<~END_OF_QUERY, :id => app[:id], :target => target, :ts => Time.now.to_i)
            MATCH (a:LernApp {id: $id})
            OPTIONAL MATCH (a)-[r:REGISTERED_BY]->(:User)
            DELETE r
            WITH DISTINCT a
            MATCH (u:User {email: $target})
            CREATE (a)-[:REGISTERED_BY]->(u)
            SET a.updated = $ts
            RETURN a.id;
        END_OF_QUERY
        name = ->(email) { (@@user_info[email] || {})[:display_name] || email }
        Main.lernapp_mail(target, "Lern-App übernommen: #{app[:title]}", <<~END_OF_TEXT.strip)
            #{name.(@session_user[:email])} hat dir die Lern-App »#{app[:title]}« übergeben. Ab jetzt findest du sie im Dashboard unter „Lern-Apps“ → „Meine Apps“: Du veröffentlichst neue Versionen, bekommst die Meldungen aus der App und entscheidest, ob andere Lehrkräfte sie sehen.

            #{WEB_ROOT}/lernapps#meine

            Repository: #{app[:repo]}
            Adresse: #{lernapp_url(app[:id])}
        END_OF_TEXT
        if owner && owner != @session_user[:email]
            Main.lernapp_mail(owner, "Lern-App übergeben: #{app[:title]}", <<~END_OF_TEXT.strip)
                die Administration hat deine Lern-App »#{app[:title]}« an #{name.(target)} übergeben. Sie steht jetzt nicht mehr unter deinen Apps.
            END_OF_TEXT
        end
        respond(:ok => true, :apps => lernapps_mine)
    end

    def lernapp_delete!(id)
        data = {:id => id}
        neo4j_query(<<~END_OF_QUERY, :id => data[:id])
            MATCH (a:LernApp {id: $id})
            OPTIONAL MATCH (x:LernAppAssignment)-[:FOR_APP]->(a)
            DETACH DELETE x, a;
        END_OF_QUERY
        # what the app kept for people, and their logins to it
        neo4j_query(<<~END_OF_QUERY, :id => data[:id])
            MATCH (s:LernAppState {app: $id})
            DETACH DELETE s;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :id => data[:id])
            MATCH (t:LernAppToken {app: $id})
            DETACH DELETE t;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :id => data[:id])
            MATCH (r) WHERE (r:LernAppReport OR r:LernAppResult OR r:LernAppVersion OR r:LernAppFeedback OR r:LernAppFehler OR r:LernAppNutzung OR r:LernAppTeacherSettings) AND r.app = $id
            DETACH DELETE r;
        END_OF_QUERY
        lernapp_test_delete(data[:id])
        if data[:id] =~ /\A[a-z0-9-]{1,40}\z/
            LernAppKeys.remove(data[:id])
            LernAppStore.remove(data[:id])
        end
        lernapp_write_hosts
    end

    post '/api/lernapp_delete' do
        require_lernapp_reviewer!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        lernapp_delete!(data[:id])
        respond(:ok => true, :apps => lernapps_all)
    end

    # ---------- the interface of the apps (lernapp-1.js) ----------

    # /_lernapp/app.json on the app's own address (the app hosts' nginx
    # passes it on): what the script needs to know about an active app. Its
    # answer tells the script it runs on the platform – without it (another
    # server, local), the script runs on its own. Public: nothing in it is
    # about people.
    get '/api/lernapp/v1/app/:id' do
        id = params[:id].to_s
        halt 404 unless id =~ /\A[a-z0-9-]{3,40}\z/
        # the test address (include/lernapp_test.rb)
        if params['test']
            lernapp_test_app_json(id, params['test'].to_s)
            return
        end
        row = neo4j_query(<<~END_OF_QUERY, :id => id).first
            MATCH (a:LernApp {id: $id, status: 'aktiv'})
            RETURN a;
        END_OF_QUERY
        halt 404 if row.nil?
        a = row['a']
        level = a[:level].to_i
        manifest = LernAppManifest.read(LernAppStore.live_manifest_path(id))
        content_type 'application/json'
        respond(
            :id => id,
            :title => a[:title],
            :level => level,
            :purpose => level >= 1 ? a[:purpose] : nil,
            :capabilities => a[:capabilities] || [],
            :dashboard => WEB_ROOT,
            # the live version's branch or tag (info button, reports)
            :version => a[:live_tag],
            :manifest => LernAppManifest.public_part(manifest, level),
        )
    end

    # ---------- logging in to an app (doc/Lern-Apps.md, »LernApp.ready()«) ----------
    #
    # Every app (every level; none is open without a login) sends the
    # browser to /lernapp/login. The dashboard asks for the login as on
    # any page and sends the browser back to the app's own address only, with
    # a token in the fragment (browsers don't send fragments to servers, so it
    # stays out of logs). lernapp-1.js uses it as a bearer token for
    # /api/lernapp/v1/; those routes read nothing else, no cookies – so
    # requests from other sites gain nothing (main.rb lets them through).
    #
    #   (:LernAppToken {token, app, created, expires})-[:FOR]->(:User)
    #   (:LernAppState {app, json, rev, updated})-[:OF]->(:User)
    #
    # rev: names what is saved, a new one with each save. A page may only
    # replace the state it knows (LernAppStateRev in lernapp_rules.rb), so an
    # older copy on another device, or an app that couldn't load the state,
    # doesn't overwrite a newer one.

    LERNAPP_TOKEN_SECONDS = 12 * 3600
    LERNAPP_STATE_MAX = 100 * 1024

    # an active app (all of them need the dashboard's login), or nil
    def lernapp_needing_login(id)
        return nil unless id.is_a?(String) && id =~ /\A[a-z0-9-]{3,40}\z/
        row = neo4j_query(<<~END_OF_QUERY, :id => id).first
            MATCH (a:LernApp {id: $id, status: 'aktiv'})
            RETURN a;
        END_OF_QUERY
        return nil if row.nil?
        app = row['a']
        app
    end

    # a new token for the logged-in person (extra: what a test token adds)
    def lernapp_new_token(app_id, extra = {})
        token = RandomTag.generate(32)
        now = Time.now.to_i
        token_data = {:email => @session_user[:email], :app => app_id, :token => token, :now => now,
                      :expires => now + LERNAPP_TOKEN_SECONDS, :extra => extra.transform_keys(&:to_s)}
        neo4j_query_expect_one(<<~END_OF_QUERY, token_data)
            MATCH (u:User {email: $email})
            OPTIONAL MATCH (old:LernAppToken)-[:FOR]->(u)
            WHERE old.expires < $now
            DETACH DELETE old
            WITH DISTINCT u
            CREATE (t:LernAppToken {token: $token, app: $app, created: $now, expires: $expires})-[:FOR]->(u)
            SET t += $extra
            RETURN t.token;
        END_OF_QUERY
        token
    end

    get '/lernapp/login' do
        # the test address (include/lernapp_test.rb)
        if params['test']
            lernapp_test_login(params['app'], params['test'].to_s, params['path'])
            return
        end
        # the preview (include/lernapp_zugang.rb)
        if params['vorschau']
            lernapp_vorschau_login(params['app'], params['path'])
            return
        end
        # the student view of an assignment (include/lernapp_ansicht.rb)
        if params['ansicht']
            lernapp_ansicht_login(params['app'], params['ansicht'], params['path'])
            return
        end
        app = lernapp_needing_login(params['app'])
        halt 404, 'Diese Lern-App gibt es nicht.' if app.nil?
        path = LernAppOrigin.return_path(params['path'])
        unless user_logged_in?
            here = "#{WEB_ROOT}/lernapp/login?app=#{CGI.escape(app[:id])}&path=#{CGI.escape(path)}"
            redirect "#{WEB_ROOT}/login?return_to=#{CGI.escape(here)}", 303
        end
        unless teacher_logged_in? || schueler_logged_in?
            halt 403, 'Lern-Apps gibt es für Schüler:innen und Lehrkräfte.'
        end
        token = lernapp_new_token(app[:id])
        # over the app's address, which sets its cookie (include/lernapp_zugang.rb)
        redirect lernapp_zugang_url(lernapp_origin(app[:id]), token, path), 303
    end

    # every answer to an app names its own origin (CORS); the token decides
    # what it gets
    before '/api/lernapp/v1/*' do
        origin = request.env['HTTP_ORIGIN']
        if LernAppOrigin.id_from(origin, LERNAPPS_DOMAIN, WEB_ROOT)
            headers 'Access-Control-Allow-Origin' => origin, 'Vary' => 'Origin'
        end
    end

    options '/api/lernapp/v1/*' do
        headers 'Access-Control-Allow-Methods' => 'GET, PUT, DELETE',
                'Access-Control-Allow-Headers' => 'Authorization, Content-Type',
                'Access-Control-Max-Age' => '600'
        respond({})
    end

    # {email, user, user_node, app, level, data_app, as_teacher, test} for
    # the bearer token of lernapp-1.js; 401 without a valid one, 403 from
    # another app's address. data_app: where its data goes (the app's id, or
    # its test data); level: of the live app or of the tested version
    def lernapp_token!
        token = request.env['HTTP_AUTHORIZATION'].to_s[/\ABearer ([0-9A-Za-z]{16,64})\z/, 1]
        halt 401 if token.nil?
        row = neo4j_query(<<~END_OF_QUERY, :token => token, :now => Time.now.to_i).first
            MATCH (t:LernAppToken {token: $token})-[:FOR]->(u:User)
            WHERE t.expires > $now AND coalesce(t.vorschau, false) = false
            MATCH (a:LernApp {id: t.app})
            WHERE a.status = 'aktiv' OR t.test = true
            RETURN t, u, a;
        END_OF_QUERY
        halt 401 if row.nil?
        app = row['a']
        test = row['t'][:test] == true
        origin = request.env['HTTP_ORIGIN']
        halt 403 if origin && origin != (test ? lernapp_test_origin(app[:id]) : lernapp_origin(app[:id]))
        email = row['u'][:email]
        user = @@user_info[email]
        halt 401 if user.nil?
        t = {:email => email, :user => user, :user_node => row['u'], :app => app, :test => false,
             :level => app[:level].to_i, :data_app => app[:id], :as_teacher => user[:teacher] == true}
        return lernapp_ansicht_token!(t, row['t'][:ansicht]) if row['t'][:ansicht]
        test ? lernapp_test_token!(t, row['t']) : t
    end

    # the values an app declares for teachers: of the live version, or of
    # the tested one
    def lernapp_declared(t)
        t[:test] ? t[:declared] : lernapp_values_declared(t[:app][:id])
    end

    # what apps keep is deleted at the start of a new school year: each
    # state notes the school year it was saved in (its first day, from the
    # config), older ones are gone
    def lernapp_school_year
        @@config[:first_school_day].to_s
    end

    def lernapp_drop_old_states(email)
        neo4j_query(<<~END_OF_QUERY, :email => email, :school_year => lernapp_school_year)
            MATCH (s:LernAppState)-[:OF]->(:User {email: $email})
            WHERE coalesce(s.school_year, '') <> $school_year
            DETACH DELETE s;
        END_OF_QUERY
    end

    # one person's state of an app: [json, rev]; without one [nil, NONE]
    def lernapp_state_with_rev(email, app_id)
        lernapp_drop_old_states(email)
        row = neo4j_query(<<~END_OF_QUERY, :email => email, :app => app_id, :unnamed => LernAppStateRev::UNNAMED).first
            MATCH (s:LernAppState {app: $app})-[:OF]->(:User {email: $email})
            RETURN s.json AS json, coalesce(s.rev, $unnamed) AS rev;
        END_OF_QUERY
        row ? [row['json'], row['rev']] : [nil, LernAppStateRev::NONE]
    end

    def lernapp_state_json(email, app_id)
        lernapp_state_with_rev(email, app_id)[0]
    end

    # saves a state if what is saved now is one of revs (nil: a page still
    # open from before there were revisions, always); false: it isn't.
    # Setting a property first locks the state, so of two saves at the same
    # moment the second one sees what the first one wrote.
    def lernapp_save_state(email, app_id, json, rev, revs)
        lernapp_drop_old_states(email)
        values = {:email => email, :app => app_id, :json => json, :rev => rev, :revs => revs, :ts => Time.now.to_i,
                  :school_year => lernapp_school_year, :unnamed => LernAppStateRev::UNNAMED}
        rows = neo4j_query(<<~END_OF_QUERY, values)
            MATCH (s:LernAppState {app: $app})-[:OF]->(:User {email: $email})
            SET s.checked = $ts
            WITH s
            WHERE $revs IS NULL OR coalesce(s.rev, $unnamed) IN $revs
            SET s.json = $json, s.rev = $rev, s.updated = $ts, s.school_year = $school_year
            RETURN s.rev;
        END_OF_QUERY
        return true unless rows.empty?
        return false unless revs.nil? || revs.include?(LernAppStateRev::NONE)
        # none saved yet: another page may be making it right now
        row = neo4j_query_expect_one(<<~END_OF_QUERY, values)
            MATCH (u:User {email: $email})
            MERGE (s:LernAppState {app: $app})-[:OF]->(u)
            ON CREATE SET s.json = $json, s.rev = $rev, s.updated = $ts, s.school_year = $school_year
            RETURN coalesce(s.rev, $unnamed) AS rev;
        END_OF_QUERY
        row['rev'] == rev
    end

    # »Deine gespeicherten Daten« on /lernapps: what apps keep for the person
    def lernapp_my_states
        email = @session_user[:email]
        lernapp_drop_old_states(email)
        neo4j_query(<<~END_OF_QUERY, :email => email).map do |row|
            MATCH (s:LernAppState)-[:OF]->(:User {email: $email})
            MATCH (a:LernApp {id: s.app})
            RETURN a.id AS id, a.title AS title, s.updated AS updated, size(s.json) AS size
            ORDER BY toLower(a.title);
        END_OF_QUERY
            {:app_id => row['id'], :title => row['title'], :updated => row['updated'], :size => row['size']}
        end
    end

    def require_lernapp_user!
        assert(teacher_logged_in? || schueler_logged_in?, 'Lern-Apps: teachers and students')
    end

    post '/api/lernapp_state_show' do
        require_lernapp_user!
        data = parse_request_data(:required_keys => [:app_id], :max_value_lengths => {:app_id => 100})
        json = lernapp_state_json(@session_user[:email], data[:app_id])
        assert(json, 'no state')
        respond(:ok => true, :stand => (JSON.parse(json) rescue nil))
    end

    post '/api/lernapp_state_delete' do
        require_lernapp_user!
        data = parse_request_data(:required_keys => [:app_id], :max_value_lengths => {:app_id => 100})
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :app => data[:app_id])
            MATCH (s:LernAppState {app: $app})-[:OF]->(:User {email: $email})
            DETACH DELETE s;
        END_OF_QUERY
        respond(:ok => true, :states => lernapp_my_states)
    end

    def require_lernapp_level!(t, level)
        halt 403 if t[:level] < level
    end

    # what ready() tells the app about the person: role, first name (from
    # level 1 on: a level 0 app never learns who uses it), colours
    get '/api/lernapp/v1/session' do
        t = lernapp_token!
        # how many students open it, and through which start (include/lernapp_nutzung.rb)
        lernapp_nutzung_merken(t, params['start'])
        mode = Main.dark_mode_of(t[:user_node])
        settings = if t[:test]
                       nil
                   elsif t[:ansicht]
                       lernapp_settings_of_assignment(t[:ansicht], t[:app][:id])
                   elsif t[:as_teacher]
                       lernapp_settings_for_teacher(t[:app][:id], t[:email])
                   else
                       lernapp_settings_for_student(params['freischaltung'], t[:app][:id], t[:email])
                   end
        assignment = nil
        if t[:level] == 2 && !t[:as_teacher]
            if t[:test]
                assignment = lernapp_test_assignment(t)
            elsif t[:ansicht]
                # no sums: nothing of the real students
                assignment = {:id => t[:ansicht][:id], :start => nil, :class_totals => nil}
            else
                x = lernapp_assignment_for_student(params['freischaltung'], t[:app][:id], t[:email])
                assignment = {:id => x[:id], :start => nil, :class_totals => lernapp_class_totals(x, t[:app][:id])} if x
            end
        end
        # the year and LK or GK: of the student, in the student view of those
        # the assignment reaches
        level = if t[:level] == 0 || t[:test] || t[:as_teacher]
                    {}
                elsif t[:ansicht]
                    lernapp_assignment_level(t[:ansicht], t[:app][:subject])
                else
                    lernapp_student_level(t[:email], t[:app][:subject])
                end
        content_type 'application/json'
        respond(
            :role => t[:as_teacher] ? 'teacher' : 'student',
            # (the student view may be on the projector: no name)
            :first_name => t[:level] >= 1 && !t[:ansicht] ? t[:user][:first_name] : nil,
            :grade => level[:grade], :course => level[:course],
            :theme => %w(light dark).include?(mode) ? mode : nil,
            :settings => settings,
            :assignment => assignment,
            :test => t[:test] ? {:rolle => t[:as_teacher] ? 'lehrkraft' : 'schueler'} : nil,
            :ansicht => t[:ansicht] ? t[:ansicht][:id] : nil,
        )
    end

    get '/api/lernapp/v1/state' do
        t = lernapp_token!
        require_lernapp_level!(t, 1)
        json, rev = lernapp_state_with_rev(t[:email], t[:data_app])
        stand = json ? (JSON.parse(json) rescue nil) : nil
        content_type 'application/json'
        respond(:stand => stand, :rev => rev)
    end

    put '/api/lernapp/v1/state' do
        t = lernapp_token!
        require_lernapp_level!(t, 1)
        halt 413 if request.content_length.to_i > LERNAPP_STATE_MAX + 1024
        data = parse_request_data(:required_keys => [:stand], :optional_keys => [:rev, :revs],
                                  :types => {:stand => Hash, :revs => Array},
                                  :max_body_length => LERNAPP_STATE_MAX + 1024)
        json = data[:stand].to_json
        halt 413 if json.bytesize > LERNAPP_STATE_MAX
        halt 422, 'rev' unless LernAppStateRev.valid?(data[:rev], data[:revs])
        # not what the page knows: it must load first (lernapp-1.js says so)
        halt 409 unless lernapp_save_state(t[:email], t[:data_app], json, data[:rev] || RandomTag.generate(20), data[:revs])
        content_type 'application/json'
        respond(:ok => true)
    end

    delete '/api/lernapp/v1/state' do
        t = lernapp_token!
        require_lernapp_level!(t, 1)
        neo4j_query(<<~END_OF_QUERY, :email => t[:email], :app => t[:data_app])
            MATCH (s:LernAppState {app: $app})-[:OF]->(:User {email: $email})
            DETACH DELETE s;
        END_OF_QUERY
        content_type 'application/json'
        respond(:ok => true)
    end

    # ---------- what the teacher sees (level 2; doc/Lern-Apps.md, »Was die Lehrkraft sieht«) ----------
    #
    #   (:LernAppReport {app, week, json, updated, school_year})-[:OF]->(:User)
    #   (:LernAppResult {app, assignment, json, erledigt, updated, school_year})-[:OF]->(:User)
    #
    # report(): one per app, student and ISO week, the last one counts;
    # result(): one per assignment and student. The declared keys come from
    # the app's lernapp.json in its folder (what the review approved). Both
    # go with the school year like states; a result goes with its
    # assignment, both with the app. Teachers see reports of the students
    # their assignment reaches, from the week it was made on; results of
    # their own assignment only. Students see their own line.

    LERNAPP_REPORT_WEEKS = 8

    def lernapp_values_declared(app_id)
        manifest = LernAppManifest.read(LernAppStore.live_manifest_path(app_id))
        LernAppManifest.public_part(manifest, 2)
    end

    # the rows of a grid or table with »rows_from« (LernAppRows), from the
    # served folder of a version (dir: LernAppStore.path or live_path);
    # versions don't change, so the parsed file is kept a while
    LERNAPP_ROWS_CACHE = {}
    LERNAPP_ROWS_CACHE_MAX = 20
    LERNAPP_ROWS_LOCK = Mutex.new

    def lernapp_rows_reader(dir)
        lambda do |rel|
            next nil unless LernAppManifest.rows_file(rel) && File.file?(File.join(dir, rel))
            path = File.realpath(File.join(dir, rel))
            next nil unless path.start_with?(File.realpath(dir) + '/')
            key = "#{path}:#{File.mtime(path).to_i}"
            LERNAPP_ROWS_LOCK.synchronize do
                unless LERNAPP_ROWS_CACHE.key?(key)
                    LERNAPP_ROWS_CACHE.shift while LERNAPP_ROWS_CACHE.size >= LERNAPP_ROWS_CACHE_MAX
                    LERNAPP_ROWS_CACHE[key] = LernAppRows.read(path)
                end
                LERNAPP_ROWS_CACHE[key]
            end
        end
    end

    # declared with the rows from files: those of this assignment; x nil or
    # test: every row of the file (the test assignment has no settings)
    def lernapp_declared_for(declared, x, dir, test: false)
        settings = test || x.nil? ? nil : LernAppSettings.effective(declared['settings'] || [], lernapp_assignment_settings(x))
        LernAppRows.fill(declared, settings, lernapp_rows_reader(dir))
    end

    def lernapp_reached(x)
        LernAppTargets.reached(x, {:schueler_for_lesson => @@schueler_for_lesson, :schueler_for_klasse => @@schueler_for_klasse})
    end

    # the settings an app gets (every declared key) or nil (the app takes its
    # defaults): of the assignment it was opened through, else of the newest
    # one of this app that reaches the student
    def lernapp_settings_for_student(id, app_id, email)
        declared = lernapp_live_settings(app_id)
        return nil if declared.empty?
        x = id ? lernapp_assignment_for_student(id, app_id, email) : nil
        unless x
            info = @@user_info[email] || {}
            keys = (@@lessons_for_user[email] || []).to_a
            rows = neo4j_query(<<~END_OF_QUERY, :app => app_id, :email => email, :klasse => info[:klasse].to_s, :keys => keys)
                MATCH (x:LernAppAssignment)-[:FOR_APP]->(:LernApp {id: $app, status: 'aktiv'})
                WHERE (x.kind = 'course' AND x.lesson_key IN $keys)
                   OR (x.kind = 'class' AND x.klasse = $klasse)
                   OR (x.kind = 'students' AND $email IN x.emails)
                RETURN x
                ORDER BY x.created DESC, x.id;
            END_OF_QUERY
            # opened directly: what is to be done next, as in the lists
            x = rows.map { |row| row['x'] }.select { |y| LernAppTargets.applies?(y, email, info[:klasse], keys) }
            x = LernAppTargets.one_per_app(x.map { |y| {:app_id => app_id, :due => y[:due], :x => y} }, Date.today.strftime('%Y-%m-%d')).map { |y| y[:x] }.first
        end
        x ? lernapp_settings_of_assignment(x, app_id) : nil
    end

    # the settings of an assignment as its students get them, or nil (none
    # declared)
    def lernapp_settings_of_assignment(x, app_id)
        declared = lernapp_live_settings(app_id)
        return nil if declared.empty?
        # the settings chosen per teacher: those of the assignment's teacher
        teacher = nil
        unless LernAppSettings.per_teacher(declared).empty?
            row = neo4j_query(<<~END_OF_QUERY, :id => x[:id]).first
                MATCH (:LernAppAssignment {id: $id})-[:BY]->(u:User)
                RETURN u.email AS email;
            END_OF_QUERY
            teacher = row && lernapp_teacher_settings_of(row['email'])[app_id]
        end
        LernAppSettings.effective(declared, lernapp_assignment_settings(x), teacher)
    end

    # a teacher opening the app: the defaults, with her own choices for the
    # settings chosen per teacher; nil if the app has none of those
    def lernapp_settings_for_teacher(app_id, email)
        declared = lernapp_live_settings(app_id)
        return nil if LernAppSettings.per_teacher(declared).empty?
        LernAppSettings.effective(declared, {}, lernapp_teacher_settings_of(email)[app_id])
    end

    # the assignment of this app that reaches the student, or nil
    def lernapp_assignment_for_student(id, app_id, email)
        return nil unless id.is_a?(String) && id =~ /\A[0-9A-Za-z]{8,64}\z/
        row = neo4j_query(<<~END_OF_QUERY, :id => id, :app => app_id).first
            MATCH (x:LernAppAssignment {id: $id})-[:FOR_APP]->(a:LernApp {id: $app, status: 'aktiv'})
            RETURN x;
        END_OF_QUERY
        return nil if row.nil?
        x = row['x']
        info = @@user_info[email] || {}
        keys = (@@lessons_for_user[email] || []).to_a
        LernAppTargets.applies?(x, email, info[:klasse], keys) ? x : nil
    end

    def lernapp_drop_old_reports(app_id)
        neo4j_query(<<~END_OF_QUERY, :app => app_id, :school_year => lernapp_school_year)
            MATCH (r) WHERE (r:LernAppReport OR r:LernAppResult) AND r.app = $app
              AND coalesce(r.school_year, '') <> $school_year
            DETACH DELETE r;
        END_OF_QUERY
    end

    # {email => values} of these students: results of an assignment, or
    # reports of a week
    def lernapp_results_of(x_id, app_id)
        lernapp_drop_old_reports(app_id)
        neo4j_query(<<~END_OF_QUERY, :id => x_id).to_h { |row| [row['email'], {:erledigt => row['erledigt'], :werte => (JSON.parse(row['json']) rescue {})}] }
            MATCH (r:LernAppResult {assignment: $id})-[:OF]->(u:User)
            RETURN u.email AS email, r.erledigt AS erledigt, r.json AS json;
        END_OF_QUERY
    end

    def lernapp_reports_of(app_id, emails, weeks)
        lernapp_drop_old_reports(app_id)
        rows = neo4j_query(<<~END_OF_QUERY, :app => app_id, :emails => emails, :weeks => weeks)
            MATCH (r:LernAppReport {app: $app})-[:OF]->(u:User)
            WHERE u.email IN $emails AND r.week IN $weeks
            RETURN u.email AS email, r.week AS week, r.json AS json;
        END_OF_QUERY
        out = {}
        rows.each { |row| (out[row['week']] ||= {})[row['email']] = (JSON.parse(row['json']) rescue {}) }
        out
    end

    # the sums for a common goal, only from CLASS_TOTAL_MIN students on
    def lernapp_class_totals(x, app_id)
        reached = lernapp_reached(x)
        return nil if reached.size < LernAppReports::CLASS_TOTAL_MIN
        declared = lernapp_values_declared(app_id)
        week = LernAppReports.week(Date.today)
        totals = LernAppReports.class_totals(declared['results'], lernapp_results_of(x[:id], app_id).select { |e, _| reached.include?(e) }.values.map { |r| r[:werte] })
        totals.merge(LernAppReports.class_totals(declared['teacher_view'], (lernapp_reports_of(app_id, reached, [week])[week] || {}).values))
    end

    def lernapp_report_student!(t)
        require_lernapp_level!(t, 2)
        halt 403 if t[:as_teacher]
    end

    # the served folder of the version a token belongs to
    def lernapp_token_dir(t)
        t[:test] ? LernAppStore.path(t[:app][:id], t[:commit]) : LernAppStore.live_path(t[:app][:id])
    end

    # what was left out of a report (LernAppReports.accept): the app's page
    # tells the app's teacher
    def lernapp_report_answer(left_out)
        content_type 'application/json'
        respond({:ok => true, :weggelassen => left_out.empty? ? nil : {:n => left_out.size, :was => left_out.first(3)}}.compact)
    end

    put '/api/lernapp/v1/report' do
        t = lernapp_token!
        lernapp_report_student!(t)
        data = parse_request_data(:required_keys => [:werte], :types => {:werte => Hash}, :max_body_length => LernAppReports::MAX_BYTES)
        declared = lernapp_declared_for(lernapp_declared(t), nil, lernapp_token_dir(t))['teacher_view']
        werte, left_out = LernAppReports.accept(data[:werte], declared)
        halt 422, 'werte' if werte.nil?
        values = {:email => t[:email], :app => t[:data_app], :week => LernAppReports.week(Date.today),
                  :json => werte.to_json, :ts => Time.now.to_i,
                  :school_year => lernapp_school_year}
        neo4j_query_expect_one(<<~END_OF_QUERY, values)
            MATCH (u:User {email: $email})
            MERGE (r:LernAppReport {app: $app, week: $week})-[:OF]->(u)
            SET r.json = $json, r.updated = $ts, r.school_year = $school_year
            RETURN r.app;
        END_OF_QUERY
        lernapp_report_answer(left_out)
    end

    put '/api/lernapp/v1/result' do
        t = lernapp_token!
        lernapp_report_student!(t)
        data = parse_request_data(:required_keys => [:freischaltung, :ergebnis], :types => {:ergebnis => Hash},
                                  :max_body_length => LernAppReports::MAX_BYTES, :max_value_lengths => {:freischaltung => 64})
        if t[:test]
            x = data[:freischaltung] == lernapp_test_assignment_id(t[:app][:id]) ? {:id => data[:freischaltung]} : nil
        else
            x = lernapp_assignment_for_student(data[:freischaltung], t[:app][:id], t[:email])
        end
        halt 403 if x.nil?
        declared = lernapp_declared_for(lernapp_declared(t), x, lernapp_token_dir(t), :test => t[:test])['results']
        erledigt = data[:ergebnis]['erledigt']
        halt 422, 'erledigt' unless erledigt == true || erledigt == false
        ergebnis, left_out = LernAppReports.accept(data[:ergebnis], declared, ['erledigt'])
        values = {:email => t[:email], :app => t[:data_app], :id => x[:id], :erledigt => erledigt,
                  :json => ergebnis.to_json, :ts => Time.now.to_i,
                  :school_year => lernapp_school_year}
        neo4j_query_expect_one(<<~END_OF_QUERY, values)
            MATCH (u:User {email: $email})
            MERGE (r:LernAppResult {assignment: $id})-[:OF]->(u)
            SET r.app = $app, r.json = $json, r.erledigt = $erledigt, r.updated = $ts, r.school_year = $school_year
            RETURN r.app;
        END_OF_QUERY
        lernapp_report_answer(left_out)
    end

    # what the teacher of an assignment sees, or (only: email) the line of
    # one student
    # declared, data_app: for the test mode (the tested version's values,
    # the test data)
    # test_dir: the served folder of the tested version (the test mode)
    def lernapp_feedback(x, a, only = nil, declared: nil, data_app: nil, test_dir: nil)
        declared ||= lernapp_values_declared(a[:id])
        data_app ||= a[:id]
        emails = only ? [only] : lernapp_reached(x).sort_by do |e|
            [@@klassen_order.index((@@user_info[e] || {})[:klasse]) || 999, LernAppRules.sort_key(lernapp_student_name(e))]
        end
        results = lernapp_results_of(x[:id], data_app)
        declared = lernapp_declared_for(declared, x, test_dir || LernAppStore.live_path(a[:id]), :test => !test_dir.nil?)
        weeks = LernAppReports.weeks(Time.at(x[:created].to_i).to_date, Date.today, LERNAPP_REPORT_WEEKS)
        reports = lernapp_reports_of(data_app, emails, weeks)
        declared = LernAppRows.used(declared, {'results' => emails.filter_map { |e| results[e] && results[e][:werte] },
                                               'teacher_view' => reports.values.flat_map(&:values)}, !test_dir.nil?)
        students = emails.map do |email|
            r = results[email]
            # (the address: for »Extra-Aufgaben«, in the teacher's own list only)
            (only ? {} : {:email => email}).merge(
                :name => only ? 'Du' : lernapp_student_name(email),
                :klasse => tr_klasse(((@@user_info[email] || {})[:klasse]).to_s),
                :status => r.nil? ? 'offen' : (r[:erledigt] ? 'erledigt' : 'begonnen'),
                :ergebnis => r ? r[:werte] : {},
            )
        end
        weeks_out = weeks.map do |week|
            year, number = week.split('-W').map(&:to_i)
            {:week => week, :monday => Date.commercial(year, number, 1).strftime('%Y-%m-%d'),
             :werte => emails.map { |e| (reports[week] || {})[e] }}
        end
        {:results => declared['results'], :teacher_view => declared['teacher_view'],
         :students => students, :weeks => weeks_out}
    end

    post '/api/lernapp_feedback' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        row = require_own_lernapp_assignment!(data[:id])
        assert(row['a'][:level].to_i == 2, 'not a level 2 app')
        respond(:ok => true, :feedback => lernapp_feedback(row['x'], row['a']))
    end

    post '/api/lernapp_feedback_mine' do
        assert(schueler_logged_in?, 'students only')
        data = parse_request_data(:required_keys => [:id, :app_id], :max_value_lengths => {:id => 100, :app_id => 100})
        x = lernapp_assignment_for_student(data[:id], data[:app_id], @session_user[:email])
        assert(x, 'not your assignment')
        a = lernapp_with_owner(data[:app_id])[0]
        assert(a[:level].to_i == 2, 'not a level 2 app')
        respond(:ok => true, :feedback => lernapp_feedback(x, a, @session_user[:email]))
    end

    # the example picture of a choice in »settings« (»Zuweisen«): from the
    # live version, for teachers; the app's own address needs its own login
    LERNAPP_EXAMPLE_TYPES = {'png' => 'image/png', 'jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg',
                             'webp' => 'image/webp', 'svg' => 'image/svg+xml'}.freeze

    get '/api/lernapp_beispielbild/:id/:key/:n' do
        halt 403 unless teacher_logged_in?
        id = params['id']
        halt 404 unless id =~ /\A[a-z0-9-]{1,40}\z/ && params['n'] =~ /\A\d{1,2}\z/
        app = lernapp_with_owner(id)
        halt 404 unless app && app[0][:status] == 'aktiv' && LernAppStore.published?(id)
        s = lernapp_live_settings(id).find { |x| x['key'] == params['key'] }
        option = s && (s['options'] || [])[params['n'].to_i]
        path = option && option['example']
        halt 404 unless path
        root = File.realpath(LernAppStore.live_path(id))
        file = File.realpath(File.join(root, path)) rescue nil
        halt 404 unless file && file.start_with?("#{root}/") && File.file?(file) &&
                        File.size(file) <= LernAppManifest::EXAMPLE_MAX_BYTES
        type = LERNAPP_EXAMPLE_TYPES[File.extname(file).delete('.').downcase]
        halt 404 unless type
        # only ever a picture: an SVG opened on its own runs nothing
        headers 'Content-Security-Policy' => "default-src 'none'; img-src data:; style-src 'unsafe-inline'; sandbox",
                'X-Content-Type-Options' => 'nosniff',
                'Cache-Control' => 'private, max-age=86400'
        respond_raw_with_mimetype(File.binread(file), type)
    end

    # ---------- giving an app to a group ----------

    LERNAPP_ASSIGNMENT_KEYS = {
        :optional_keys => [:lesson_key, :lesson_offset, :klasse, :emails, :start_page, :settings],
        :types => {:lesson_offset => Integer, :emails => Array, :start_page => Object, :settings => Hash},
        :max_body_length => 64 * 1024,
        :max_value_lengths => {:id => 100, :app_id => 100, :kind => 20, :lesson_key => 200, :klasse => 20,
                               :due => 20, :note => 1000},
    }

    def parse_lernapp_assignment(first_key)
        parse_request_data({:required_keys => [first_key, :kind, :due, :note]}.merge(LERNAPP_ASSIGNMENT_KEYS))
    end

    # the fields of the dialog: [fields, nil] or [nil, {field, message}]; a
    # group the teacher doesn't teach is refused outright (the page never
    # offers one)
    def lernapp_assignment_fields(data, app_id)
        allowed = lernapp_allowed_targets
        f = {:kind => data[:kind], :lesson_key => nil, :lesson_offset => nil, :klasse => nil, :emails => nil}
        case data[:kind]
        when 'course'
            assert(allowed[:courses].include?(data[:lesson_key]), 'not your course')
            f[:lesson_key] = data[:lesson_key]
        when 'students'
            emails = data[:emails] || []
            assert(emails.all? { |e| e.is_a?(String) && allowed[:students].include?(e) }, 'not your students')
            emails = emails.uniq
            return [nil, {:field => 'emails', :message => 'Bitte wähle mindestens eine Person.'}] if emails.empty?
            return [nil, {:field => 'emails', :message => "Höchstens #{LernAppTargets::STUDENTS_MAX} Personen."}] if emails.size > LernAppTargets::STUDENTS_MAX
            f[:emails] = emails
            # set in a course: it stands in the course's lesson and Kursbuch
            unless data[:lesson_key].to_s.empty?
                assert(allowed[:courses].include?(data[:lesson_key]), 'not your course')
                # (as long as all of them are in it)
                f[:lesson_key] = data[:lesson_key] if (emails - (@@schueler_for_lesson[data[:lesson_key]] || []).to_a).empty?
            end
        else
            assert(false, 'unknown kind')
        end
        due = data[:due].strip
        message = LernAppTargets.due_error(due, Date.today.strftime('%Y-%m-%d'))
        return [nil, {:field => 'due', :message => message}] if message
        # set in the Kursbuch: the lesson it moves with
        f[:lesson_offset] = data[:lesson_offset] if f[:lesson_key] && !due.empty? && data[:lesson_offset].to_i >= 0
        note = data[:note].strip
        message = LernAppTargets.note_error(note)
        return [nil, {:field => 'note', :message => message}] if message
        start_page = data.key?(:start_page) ? data[:start_page] : !due.empty?
        assert([true, false].include?(start_page), 'start_page: true or false')
        # the teacher's settings, as the live version declares them (those
        # chosen per teacher aren't part of an assignment)
        declared = LernAppSettings.per_assignment(lernapp_live_settings(app_id))
        settings, message = LernAppSettings.clean(declared, data[:settings])
        return [nil, {:field => 'settings', :message => message}] if message
        settings = declared.empty? ? nil : settings.to_json
        [f.merge(:due => due.empty? ? nil : due, :note => note.empty? ? nil : note, :start_page => start_page, :settings => settings), nil]
    end

    # the session teacher's assignment
    def require_own_lernapp_assignment!(id)
        row = neo4j_query(<<~END_OF_QUERY, :id => id, :email => @session_user[:email]).first
            MATCH (u:User {email: $email})<-[:BY]-(x:LernAppAssignment {id: $id})-[:FOR_APP]->(a:LernApp)
            RETURN x, a;
        END_OF_QUERY
        assert(row, 'not your assignment')
        row
    end

    post '/api/lernapp_assign' do
        require_teacher!
        data = parse_lernapp_assignment(:app_id)
        app = lernapp_with_owner(data[:app_id])
        assert(app && app[0][:status] == 'aktiv', 'Lern-App is not active')
        assert(app[0][:catalog_hidden] != true || app[1] == @session_user[:email] || lernapp_reviewer_logged_in?, 'Lern-App is not in the catalog')
        assert(LernAppStore.published?(app[0][:id]), 'Lern-App is not published')
        f, error = lernapp_assignment_fields(data, data[:app_id])
        if error
            respond(error.merge(:ok => false))
            return
        end
        lernapp_create_assignment(data[:app_id], f)
        respond(:ok => true, :assignments => lernapp_assignments_mine)
    end

    def lernapp_create_assignment(app_id, f)
        neo4j_query_expect_one(<<~END_OF_QUERY, f.merge(:id => RandomTag.generate(12), :app_id => app_id, :email => @session_user[:email], :ts => Time.now.to_i))
            MATCH (u:User {email: $email}), (a:LernApp {id: $app_id})
            CREATE (x:LernAppAssignment {id: $id})
            SET x.kind = $kind, x.lesson_key = $lesson_key, x.klasse = $klasse, x.emails = $emails,
                x.lesson_offset = $lesson_offset,
                x.due = $due, x.note = $note, x.start_page = $start_page, x.settings = $settings,
                x.created = $ts, x.updated = $ts
            CREATE (x)-[:FOR_APP]->(a)
            CREATE (x)-[:BY]->(u)
            RETURN x.id;
        END_OF_QUERY
    end

    post '/api/lernapp_assignment_update' do
        require_teacher!
        data = parse_lernapp_assignment(:id)
        row = require_own_lernapp_assignment!(data[:id])
        assert(row['a'][:status] == 'aktiv', 'Lern-App is not active')
        f, error = lernapp_assignment_fields(data, row['a'][:id])
        if error
            respond(error.merge(:ok => false))
            return
        end
        neo4j_query_expect_one(<<~END_OF_QUERY, f.merge(:id => data[:id], :ts => Time.now.to_i))
            MATCH (x:LernAppAssignment {id: $id})
            SET x.kind = $kind, x.lesson_key = $lesson_key, x.klasse = $klasse, x.emails = $emails,
                x.lesson_offset = $lesson_offset,
                x.due = $due, x.note = $note, x.start_page = $start_page, x.settings = $settings, x.updated = $ts
            RETURN x.id;
        END_OF_QUERY
        respond(:ok => true, :assignments => lernapp_assignments_mine)
    end

    # the summary in »Zuweisen«: the tasks the items of a »lines« setting
    # name (LernAppRows.preview), from the live version's file
    post '/api/lernapp_rows_list' do
        require_teacher!
        data = parse_request_data(:required_keys => [:app_id, :key, :items], :optional_keys => [:given], :types => {:items => Array, :given => Array},
                                  :max_body_length => 256 * 1024, :max_value_lengths => {:app_id => 100, :key => 100})
        app = lernapp_with_owner(data[:app_id])
        assert(app && app[0][:status] == 'aktiv', 'Lern-App is not active')
        assert(app[0][:catalog_hidden] != true || app[1] == @session_user[:email] || lernapp_reviewer_logged_in?, 'Lern-App is not in the catalog')
        assert(LernAppStore.published?(app[0][:id]), 'Lern-App is not published')
        tasks = lernapp_tasks(app[0][:id], data[:key])
        assert(tasks, 'no rows for this setting')
        items = lernapp_keys(data[:items]).first(LernAppSettings::LINES_MAX * 10)
        # of these, what the group already had
        had = LernAppRows.given(tasks[:rows], lernapp_keys(data[:given]), items)
        again = LernAppRows.for_items(tasks[:rows], had.keys).map { |r| had[r['key']].merge(:label => r['label']) }
        respond(LernAppRows.preview(tasks[:rows], items).merge(:again => again))
    end

    # »Deine Einstellungen«: what the teacher chooses once for all her
    # assignments of an app (the settings with »scope": "teacher«)
    post '/api/lernapp_teacher_settings' do
        require_teacher!
        data = parse_request_data(:required_keys => [:app_id, :settings], :types => {:settings => Hash},
                                  :max_body_length => 32 * 1024, :max_value_lengths => {:app_id => 100})
        app = lernapp_with_owner(data[:app_id])
        assert(app && app[0][:status] == 'aktiv', 'Lern-App is not active')
        assert(app[0][:catalog_hidden] != true || app[1] == @session_user[:email] || lernapp_reviewer_logged_in?, 'Lern-App is not in the catalog')
        assert(LernAppStore.published?(app[0][:id]), 'Lern-App is not published')
        declared = LernAppSettings.per_teacher(lernapp_live_settings(app[0][:id]))
        assert(!declared.empty?, 'Lern-App has no settings per teacher')
        settings, message = LernAppSettings.clean(declared, data[:settings])
        if message
            respond(:ok => false, :field => 'settings', :message => message)
            return
        end
        neo4j_query_expect_one(<<~END_OF_QUERY, :app => app[0][:id], :email => @session_user[:email], :json => settings.to_json, :ts => Time.now.to_i)
            MATCH (u:User {email: $email})
            MERGE (s:LernAppTeacherSettings {app: $app})-[:OF]->(u)
            SET s.json = $json, s.updated = $ts
            RETURN s.app;
        END_OF_QUERY
        @lernapp_teacher_settings_of = nil
        respond(:ok => true, :my_settings => lernapp_my_teacher_settings(app[0][:id]))
    end

    post '/api/lernapp_assignment_delete' do
        require_teacher!
        data = parse_request_data(:required_keys => [:id], :max_value_lengths => {:id => 100})
        require_own_lernapp_assignment!(data[:id])
        lernapp_delete_assignment(data[:id])
        respond(:ok => true, :assignments => lernapp_assignments_mine)
    end

    def lernapp_delete_assignment(id)
        neo4j_query(<<~END_OF_QUERY, :id => id)
            MATCH (x:LernAppAssignment {id: $id})
            DETACH DELETE x;
        END_OF_QUERY
        # what students reported for it
        neo4j_query(<<~END_OF_QUERY, :id => id)
            MATCH (r:LernAppResult {assignment: $id})
            DETACH DELETE r;
        END_OF_QUERY
    end
end
