class Main < Sinatra::Base
    # the admin page's own pages (also found by the search, quick_search.rb)
    ADMIN_PAGE_LINKS = [['/dienste', 'Dienste', 'ti-heartbeat'], ['/sus_ohne_kurse', 'SuS ohne Kurse'], ['/sms_anmeldung', 'SMS-Anmeldung', 'ti-device-mobile'], ['/unterrichtsmails', 'Mails aus dem Unterricht', 'ti-mail'], ['/design_palettes', 'Farbschemata neues Design', 'ti-brush'], ['/datenpflege', 'Datenpflege Schüler:innen', 'ti-upload'], ['/datenpflege_stundenplan', 'Datenpflege Stundenplan', 'ti-calendar']]

    # Reloads the input data (/data) in every service, see data_version.rb.
    post '/api/reload_data' do
        require_admin!
        DataVersion.bump!(DataVersion::PATH, "by #{@session_user[:email]}")
        respond(:ok => true)
    end

    # When this service read the data (the admin page polls it while the
    # services start again).
    post '/api/data_status' do
        require_data_or_timetable_manager!
        respond(:loaded_at => @@data_loaded_at.strftime('%d.%m.%Y, %H:%M:%S'))
    end

    post '/api/impersonate' do
        require_admin!
        data = parse_request_data(:required_keys => [:email])
        session_id = create_session(data[:email], 365 * 24)
        purge_missing_sessions(session_id)
        respond(:ok => 'yeah')
    end

    # An administrator can restore the existing three-day first-login grace
    # period without touching the teacher's last_access or any other account.
    def reset_teacher_two_factor!(email)
        require_admin!
        assert(@@lehrer_order.include?(email), '2FA reset is only allowed for teachers')
        assert(email != @session_user[:email], 'Cannot reset your own 2FA')

        timestamp = Time.now.to_i
        deadline = timestamp + 3 * 24 * 60 * 60

        transaction do
            neo4j_query_expect_one(<<~END_OF_QUERY, :email => email, :admin_email => @session_user[:email], :timestamp => timestamp, :deadline => deadline)
                MATCH (u:User {email: $email}), (admin:User {email: $admin_email})
                SET u.force_2fa_exception_deadline = $deadline
                REMOVE u.otp_token, u.otp_token_changed,
                       u.telephone_number, u.telephone_number_changed,
                       u.preferred_login_method
                CREATE (event:AdminSecurityEvent {action: 'reset_teacher_2fa', ts: $timestamp, deadline: $deadline})-[:PERFORMED_BY]->(admin)
                CREATE (event)-[:AFFECTS]->(u)
                RETURN u.email AS email;
            END_OF_QUERY

            # Ad-hoc approvals must not be left orphaned by session deletion.
            neo4j_query(<<~END_OF_QUERY, :email => email)
                MATCH (a:AdHocTwoFaRequest)-[:BELONGS_TO]->(s:Session)-[:BELONGS_TO]->(u:User {email: $email})
                DETACH DELETE a;
            END_OF_QUERY

            # Revoke every existing session and pending login/enrolment code.
            # The next login starts with a fresh e-mail code.
            neo4j_query(<<~END_OF_QUERY, :email => email)
                MATCH (n)-[:BELONGS_TO]->(u:User {email: $email})
                WHERE n:Session OR n:LoginCode OR n:PhoneNumberConfirmation
                DETACH DELETE n;
            END_OF_QUERY
        end

        STDERR.puts "Admin 2FA reset: #{@session_user[:email]} reset #{email}; grace until #{Time.at(deadline)}"
        deadline
    end

    post '/api/admin_reset_teacher_2fa' do
        require_admin!
        data = parse_request_data(:required_keys => [:email])
        email = data[:email].strip.downcase
        deadline = reset_teacher_two_factor!(email)
        headers 'Cache-Control' => 'no-store'

        # Do not report a failed reset if only the notification fails:
        # the database transaction has already committed.
        notification_sent = true
        begin
            deliver_mail do
                to email
                bcc SMTP_FROM
                from SMTP_FROM
                subject "Dashboard: Zwei-Faktor-Anmeldung zurückgesetzt"

                StringIO.open do |io|
                    io.puts "<p>Hallo!</p>"
                    io.puts "<p>Die Zwei-Faktor-Anmeldung für dein Dashboard-Konto wurde von der Administration zurückgesetzt.</p>"
                    io.puts "<p>Deine bisherige Authenticator-Verknüpfung und deine hinterlegte SMS-Nummer wurden entfernt; bestehende Anmeldungen sind beendet.</p>"
                    io.puts "<p>Du kannst dich jetzt wieder mit einem Code an deine schulische E-Mail-Adresse anmelden. Bitte hinterlege <strong>bis zum #{Time.at(deadline).strftime('%d.%m.%Y um %H:%M Uhr')}</strong> in deinem Profil einen neuen zweiten Faktor.</p>"
                    io.puts "<p>Falls du diese Zurücksetzung nicht angefordert hast, wende dich bitte an die Administration.</p>"
                    io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                    io.string
                end
            end
        rescue StandardError => e
            notification_sent = false
            STDERR.puts "Unable to notify #{email} of 2FA reset: #{e.class}: #{e.message}"
        end
        respond(:ok => 'yeah', :deadline => deadline, :notification_sent => notification_sent)
    end
    
    def print_admin_dashboard()
        require_admin!
        temp = neo4j_query(<<~END_OF_QUERY).map { |x| {:session => x['s'], :email => x['u.email'] } }
            MATCH (s:Session)-[:BELONGS_TO]->(u:User)
            RETURN s, u.email
        END_OF_QUERY
        all_sessions = {}
        temp.each do |s|
            all_sessions[s[:email]] ||= []
            all_sessions[s[:email]] << s[:session]
        end
        all_homeschooling_users = Main.get_all_homeschooling_users()
        users_with_telephone_number = Set.new(neo4j_query("MATCH (u:User) WHERE u.telephone_number IS NOT NULL RETURN u.email").map { |x| x['u.email']})
        users_with_otp = Set.new(neo4j_query("MATCH (u:User) WHERE u.otp_token IS NOT NULL RETURN u.email").map { |x| x['u.email']})
        twofa_status = {}
        (users_with_telephone_number | users_with_otp).each do |email|
            methods = []
            methods << "<i class='ti ti-device-mobile'></i>&nbsp;&nbsp;SMS" if users_with_telephone_number.include?(email)
            methods << "<i class='ti ti-qrcode'></i>&nbsp;&nbsp;OTP" if users_with_otp.include?(email)
            twofa_status[email] = methods.join(' / ')
        end
        StringIO.open do |io|
            bolt_connections = neo4j_query("CALL dbms.listConnections();").size
            io.puts "<span style='float: right;'>SMS Gateway: #{Main.sms_gateway_ready? ? 'online' : 'offline'} / Aktive Bolt-Verbindungen: #{bolt_connections} / <a href='/schema'>Schema</a></span>"
            # sections of this page, lists, and the exports per external tool
            link_rows = [
                ['Springen zu', [
                    ['#teachers', 'Lehrkräfte'], ['#sus', 'Schüler:innen'], ['#external_users', 'Externe'],
                    ['#website', 'Website'], ['#tablets', 'Tablets'], ['#monitor', 'Monitor'], ['#bibliothek', 'Bibliothek'],
                ], nil],
                ['Seiten', ADMIN_PAGE_LINKS, nil],
                ['LogoDIDACT', [['/api/all_sus_logo_didact', 'Alle SuS'], ['/api/all_lul_logo_didact', 'Alle Lehrkräfte']], 'ti-download'],
                ['Untis', [['/api/all_sus_untis', 'Alle SuS'], ['/api/all_kurse_untis', 'Alle Kurse']], 'ti-download'],
                ['Informatik-Biber', [['/api/all_users_informatik_biber.xlsx', 'Anmeldungen (Excel)'], ['/api/all_users_informatik_biber', 'Zugangsdaten (Text)']], 'ti-download'],
            ]
            io.puts "<style>"
            # below the floating status line, not squeezed next to it
            io.puts ".admin-links { margin: 1em 0; clear: both; }"
            io.puts ".admin-link-row { display: flex; flex-wrap: wrap; align-items: center; margin-bottom: 0.4em; }"
            io.puts ".admin-link-label { width: 9em; flex-shrink: 0; font-weight: bold; }"
            io.puts ".admin-link-row .btn { margin: 0 0.4em 0.3em 0; }"
            io.puts "@media (max-width: 575px) { .admin-link-label { width: 100%; margin-bottom: 0.2em; } }"
            io.puts "</style>"
            io.puts "<div class='admin-links'>"
            link_rows.each do |label, links, icon|
                io.puts "<div class='admin-link-row'><span class='admin-link-label'>#{label}</span>"
                links.each do |href, text, link_icon|
                    icon_html = (link_icon || icon) ? "<i class='ti #{link_icon || icon}'></i>&nbsp;&nbsp;" : ''
                    io.puts "<a class='btn btn-sm btn-outline-secondary' href='#{href}'>#{icon_html}#{text}</a>"
                end
                io.puts "</div>"
            end
            io.puts "<div class='admin-link-row'><span class='admin-link-label'>Daten</span>"
            io.puts "<button class='btn btn-sm btn-outline-secondary' id='bu_reload_data'><i class='ti ti-refresh'></i>&nbsp;&nbsp;Neu laden</button>"
            io.puts "<span class='text-muted' id='data_loaded_at'>Gelesen am #{@@data_loaded_at.strftime('%d.%m.%Y, %H:%M:%S')}</span>"
            io.puts "</div>"
            io.puts "</div>"
            io.puts "<hr />"
            io.puts "<h3 id='teachers'>Lehrerinnen und Lehrer</h3>"
            io.puts "<div style='max-width: 100%; overflow-x: auto;'>"
            io.puts "<table class='table table-condensed table-striped narrow' style='width: unset; min-width: 100%;'>"
            io.puts "<thead>"
            io.puts "<tr>"
            # io.puts "<th></th>"
            io.puts "<th>Kürzel</th>"
            io.puts "<th>Name</th>"
            io.puts "<th>Vorname</th>"
            io.puts "<th>E-Mail-Adresse</th>"
            io.puts "<th>Stundenplan</th>"
            io.puts "<th>Anmelden</th>"
            io.puts "<th>2FA</th>"
            io.puts "<th>Sessions</th>"
            io.puts "</tr>"
            io.puts "</thead>"
            io.puts "<tbody>"
            @@lehrer_order.each do |email|
                io.puts "<tr class='user_row'>"
                user = @@user_info[email]
                # io.puts "<td>#{user_icon(email, 'avatar-md')}</td>"
                io.puts "<td>#{user[:shorthand]}</td>"
                io.puts "<td>#{user[:last_name]}</td>"
                io.puts "<td>#{user[:first_name]}</td>"
                if USE_MOCK_NAMES
                    io.puts "<td>#{user[:first_name].downcase}.#{user[:last_name].downcase}@#{SCHUL_MAIL_DOMAIN}</td>"
                else
                    io.print "<td>"
                    print_email_field(io, user[:email])
                    io.puts "</td>"
                end
                io.puts "<td><a class='btn btn-xs btn-secondary' href='/timetable/#{user[:public_id]}'><i class='ti ti-calendar'></i>&nbsp;&nbsp;Stundenplan</a></td>"
                io.puts "<td><button class='btn btn-warning btn-xs btn-impersonate' data-impersonate-email='#{user[:email]}'><i class='ti ti-id-badge'></i>&nbsp;&nbsp;Anmelden</button></td>"
                # status and button on one line, the buttons aligned on the right
                io.puts "<td class='teacher-2fa' style='white-space: nowrap;'><div class='d-flex align-items-center'>"
                io.puts "<span class='teacher-2fa-status' style='margin-right: 1em;'>#{twofa_status[email] || 'Nicht eingerichtet'}</span>"
                unless email == @session_user[:email]
                    io.puts "<button type='button' class='btn btn-xs btn-outline-secondary ml-auto btn-reset-teacher-2fa' data-email='#{htmlentities(email)}'>2FA zurücksetzen…</button>"
                end
                io.puts "</div>"
                io.puts "</td>"
                io.puts "<td style='white-space: nowrap;'>"
                if all_sessions.include?(email)
                    io.puts "<button class='btn-sessions btn btn-xs btn-secondary' data-sessions-id='#{@@user_info[email][:id]}'>#{all_sessions[email].size} Session#{all_sessions[email].size == 1 ? '' : 's'}</button>"
                end
                io.puts "<button type='button' class='btn btn-xs btn-secondary btn-login-attempts' data-email='#{htmlentities(email)}'>Anmeldeversuche</button>"
                io.puts "</td>"
                io.puts "</tr>"
                (all_sessions[email] || []).each do |s|
                    scrambled_sid = Digest::SHA2.hexdigest(SESSION_SCRAMBLER + s[:sid]).to_i(16).to_s(36)[0, 16]
                    io.puts "<tr class='session-row sessions-#{@@user_info[email][:id]}' style='display: none;'>"
                    io.puts "<td colspan='4'></td>"
                    io.puts "<td colspan='2'>"
                    io.puts "#{s[:user_agent] || '(unbekanntes Gerät)'}"
                    io.puts "</td>"
                    io.puts "<td>"
                    io.puts "<button class='btn btn-xs btn-danger btn-purge-session' data-email='#{email}' data-scrambled-sid='#{scrambled_sid}'>Abmelden</button>"
                    io.puts "</td>"
                    io.puts "</tr>"
                end
            end
            io.puts "</tbody>"
            io.puts "</table>"
            io.puts "</div>"
            io.puts "<h3 id='sus'>Schülerinnen und Schüler</h3>"
            io.puts "<div style='max-width: 100%; overflow-x: auto;'>"
            io.puts "<table class='table table-condensed table-striped narrow' style='width: unset; min-width: 100%;'>"
            io.puts "<thead>"
            io.puts "<tr>"
            # io.puts "<th></th>"
            io.puts "<th>Name</th>"
            io.puts "<th>Vorname</th>"
            io.puts "<th>E-Mail-Adresse</th>"
            io.puts "<th>Stundenplan</th>"
            io.puts "<th>Anmelden</th>"
            # io.puts "<th>Homeschooling</th>"
            io.puts "<th>2FA</th>"
            io.puts "<th>Sessions</th>"
            io.puts "</tr>"
            io.puts "</thead>"
            io.puts "<tbody>"
            @@klassen_order.each do |klasse|
                io.puts "<tr>"
                io.puts "<th colspan='7'>Klasse #{tr_klasse(klasse)}</th>"
                io.puts "</tr>"
                (@@schueler_for_klasse[klasse] || []).each do |email|
                    io.puts "<tr class='user_row'>"
                    user = @@user_info[email]
                    # io.puts "<td>#{user_icon(email, 'avatar-md')}</td>"
                    io.puts "<td>#{user[:last_name]}</td>"
                    io.puts "<td>#{user[:first_name]}</td>"
                    io.print "<td>"
                    print_email_field(io, user[:email])
                    io.puts "</td>"
                    io.puts "<td><a class='btn btn-xs btn-secondary' href='/timetable/#{user[:public_id]}'><i class='ti ti-calendar'></i>&nbsp;&nbsp;Stundenplan</a></td>"
                    io.puts "<td><button class='btn btn-warning btn-xs btn-impersonate' data-impersonate-email='#{user[:email]}'><i class='ti ti-id-badge'></i>&nbsp;&nbsp;Anmelden</button></td>"
                    # if all_homeschooling_users.include?(email)
                    #     io.puts "<td><button class='btn btn-info btn-xs btn-toggle-homeschooling' data-email='#{user[:email]}'><i class='ti ti-home'></i>&nbsp;&nbsp;zu Hause</button></td>"
                    # else
                    #     io.puts "<td><button class='btn btn-secondary btn-xs btn-toggle-homeschooling' data-email='#{user[:email]}'><i class='ti ti-building'></i>&nbsp;&nbsp;Präsenz</button></td>"
                    # end
                    io.puts "<td>#{twofa_status[email]}</td>"
                    io.puts "<td style='white-space: nowrap;'>"
                    if all_sessions.include?(email)
                        io.puts "<button class='btn-sessions btn btn-xs btn-secondary' data-sessions-id='#{@@user_info[email][:id]}'>#{all_sessions[email].size} Session#{all_sessions[email].size == 1 ? '' : 's'}</button>"
                    end
                    io.puts "<button type='button' class='btn btn-xs btn-secondary btn-login-attempts' data-email='#{htmlentities(email)}'>Anmeldeversuche</button>"
                    io.puts "</td>"
                    io.puts "</tr>"
                    (all_sessions[email] || []).each do |s|
                        scrambled_sid = Digest::SHA2.hexdigest(SESSION_SCRAMBLER + s[:sid]).to_i(16).to_s(36)[0, 16]
                        io.puts "<tr class='session-row sessions-#{@@user_info[email][:id]}' style='display: none;'>"
                        io.puts "<td colspan='3'></td>"
                        io.puts "<td colspan='2'>"
                        io.puts "#{s[:user_agent] || '(unbekanntes Gerät)'}"
                        io.puts "</td>"
                        io.puts "<td>"
                        io.puts "<button class='btn btn-xs btn-danger btn-purge-session' data-email='#{email}' data-scrambled-sid='#{scrambled_sid}'>Abmelden</button>"
                        io.puts "</td>"
                        io.puts "</tr>"
                    end
                end
            end
            io.puts "</tbody>"
            io.puts "</table>"
            io.puts "</div>"
            io.puts "<hr />"
            io.puts "<h3 id='external_users'>Externe Nutzer</h3>"
            io.puts "<div style='max-width: 100%; overflow-x: auto;'>"
            io.puts "<table class='table table-condensed table-striped narrow' style='width: unset; min-width: 100%;'>"
            io.puts "<thead>"
            io.puts "<tr>"
            # io.puts "<th></th>"
            io.puts "<th>Name</th>"
            io.puts "<th>Vorname</th>"
            io.puts "<th>E-Mail-Adresse</th>"
            io.puts "<th>Rollen</th>"
            io.puts "<th>Anmelden</th>"
            io.puts "<th>2FA</th>"
            io.puts "<th>Sessions</th>"
            io.puts "</tr>"
            io.puts "</thead>"
            io.puts "<tbody>"
            @@user_info.keys.sort.each do |email|
                user = @@user_info[email]
                next if user[:roles].include?(:teacher) || user[:roles].include?(:schueler)
                io.puts "<tr class='user_row'>"
                # io.puts "<td>#{user_icon(email, 'avatar-md')}</td>"
                io.puts "<td>#{user[:last_name]}</td>"
                io.puts "<td>#{user[:first_name]}</td>"
                if USE_MOCK_NAMES
                    io.puts "<td>#{user[:first_name].downcase}.#{user[:last_name].downcase}@#{SCHUL_MAIL_DOMAIN}</td>"
                else
                    io.print "<td>"
                    print_email_field(io, user[:email])
                    io.puts "</td>"
                end
                io.puts "<td style='white-space: normal;'>#{user[:roles].to_a.sort.map { |x| AVAILABLE_ROLES[x] }.join(', ')}</td>"
                io.puts "<td><button class='btn btn-warning btn-xs btn-impersonate' data-impersonate-email='#{user[:email]}'><i class='ti ti-id-badge'></i>&nbsp;&nbsp;Anmelden</button></td>"
                io.puts "<td>#{twofa_status[email]}</td>"
                io.puts "<td style='white-space: nowrap;'>"
                if all_sessions.include?(email)
                    io.puts "<button class='btn-sessions btn btn-xs btn-secondary' data-sessions-id='#{@@user_info[email][:id]}'>#{all_sessions[email].size} Session#{all_sessions[email].size == 1 ? '' : 's'}</button>"
                end
                io.puts "<button type='button' class='btn btn-xs btn-secondary btn-login-attempts' data-email='#{htmlentities(email)}'>Anmeldeversuche</button>"
                io.puts "</td>"
                io.puts "</tr>"
                (all_sessions[email] || []).each do |s|
                    scrambled_sid = Digest::SHA2.hexdigest(SESSION_SCRAMBLER + s[:sid]).to_i(16).to_s(36)[0, 16]
                    io.puts "<tr class='session-row sessions-#{@@user_info[email][:id]}' style='display: none;'>"
                    io.puts "<td colspan='4'></td>"
                    io.puts "<td colspan='2'>"
                    io.puts "#{s[:user_agent] || '(unbekanntes Gerät)'}"
                    io.puts "</td>"
                    io.puts "<td>"
                    io.puts "<button class='btn btn-xs btn-danger btn-purge-session' data-email='#{email}' data-scrambled-sid='#{scrambled_sid}'>Abmelden</button>"
                    io.puts "</td>"
                    io.puts "</tr>"
                end
            end
            io.puts "</tbody>"
            io.puts "</table>"
            io.puts "</div>"
            io.puts "<hr>"
            io.puts "<h3 id='website'>Website</h3>"
            io.puts "<button class='btn btn-secondary bu-refresh-staging'><i id='refresh-icon-staging' class='ti ti-refresh'></i>&nbsp;&nbsp;Vorschau-Seite aktualisieren</button>"
            io.puts "<button class='btn btn-success bu-refresh-live'><i id='refresh-icon-live' class='ti ti-refresh'></i>&nbsp;&nbsp;Live-Seite aktualisieren</button>"
            io.puts "<hr />"
            io.puts "<h3 id='tablets'>Tablets</h3>"
            io.puts "<hr />"
            io.puts "<p>Mit einem Klick auf diesen Button kannst du dieses Gerät dauerhaft als Lehrer-Tablet anmelden.</p>"
            io.puts "<button class='btn btn-success bu_login_teacher_tablet'><i class='ti ti-login'></i>&nbsp;&nbsp;Lehrer-Tablet-Modus aktivieren</button>"
            io.puts "<hr />"
            io.puts "<p>Bitte wähle ein oder mehrere Kürzel, um dieses Gerät dauerhaft als Kurs-Tablet anzumelden.</p>"
            @@shorthands.keys.sort.each do |shorthand|
                io.puts "<button class='btn-teacher-for-kurs-tablet-login btn btn-xs btn-outline-secondary' data-shorthand='#{shorthand}'>#{shorthand}</button>"
            end
            io.puts "<br /><br >"
            io.puts "<button class='btn btn-success bu_login_kurs_tablet' disabled><i class='ti ti-login'></i>&nbsp;&nbsp;Kurs-Tablet-Modus aktivieren</button>"
            io.puts "<hr />"
            io.puts "<p>Bitte wähle ein Tablet, um dieses Gerät dauerhaft als dieses Tablet anzumelden.</p>"
            @@tablets.keys.each do |id|
                tablet = @@tablets[id]
                io.puts "<button class='btn-tablet-login btn btn-xs btn-outline-secondary' data-id='#{id}' style='background-color: #{tablet[:bg_color]}; color: #{tablet[:fg_color]};'>#{id}</button>"
            end
            io.puts "<hr />"
            io.puts "<div style='max-width: 100%; overflow-x: auto;'>"
            io.puts "<table class='table table-condensed table-striped narrow' style='width: unset; min-width: 100%;'>"
            io.puts "<thead>"
            io.puts "<tr>"
            io.puts "<th>Typ</th>"
            io.puts "<th>Gerät</th>"
            io.puts "<th>Abmelden</th>"
            io.puts "</tr>"
            io.puts "</thead>"
            io.puts "<tbody>"
            get_sessions_for_user("lehrer.tablet@#{SCHUL_MAIL_DOMAIN}").each do |session|
                io.puts "<tr>"
                io.puts "<td>Lehrer-Tablet</td>"
                io.puts "<td>#{session[:user_agent]}</td>"
                io.puts "<td><button class='btn btn-xs btn-danger btn-purge-session' data-email='lehrer.tablet@#{SCHUL_MAIL_DOMAIN}' data-scrambled-sid='#{session[:scrambled_sid]}'>Abmelden</button></td>"
                io.puts "</tr>"
            end
            get_sessions_for_user("kurs.tablet@#{SCHUL_MAIL_DOMAIN}").each do |session|
                io.puts "<tr>"
                io.puts "<td>Kurs-Tablet (#{(session[:shorthands] || []).sort.join(', ')})</td>"
                io.puts "<td>#{session[:user_agent]}</td>"
                io.puts "<td><button class='btn btn-xs btn-danger btn-purge-session' data-email='kurs.tablet@#{SCHUL_MAIL_DOMAIN}' data-scrambled-sid='#{session[:scrambled_sid]}'>Abmelden</button></td>"
                io.puts "</tr>"
            end
            io.puts "</tbody>"
            io.puts "</table>"
            io.puts "</div>"
            io.puts "<h3 id='monitor'>Monitor</h3>"
            io.puts "<button class='btn btn-success bu-login-as-monitor'><i class='ti ti-login'></i>&nbsp;&nbsp;Als Flur-Monitor anmelden</button>"
            io.puts "<button class='btn btn-success bu-login-as-monitor-sek'><i class='ti ti-login'></i>&nbsp;&nbsp;Als Sek-Monitor anmelden</button>"
            io.puts "<button class='btn btn-success bu-login-as-monitor-lz'><i class='ti ti-login'></i>&nbsp;&nbsp;Als LZ-Monitor anmelden</button>"
            io.puts "<button class='btn btn-success bu-login-as-monitor-silentium'><i class='ti ti-login'></i>&nbsp;&nbsp;Als Silentium-Monitor anmelden</button>"
            io.puts "<hr />"
            io.puts "<h3 id='bibliothek'>Bibliothek</h3>"
            io.puts "<button class='btn btn-success bu-login-as-bib-mobile'><i class='ti ti-login'></i>&nbsp;&nbsp;Als Bibliotheks-Handy anmelden</button>"
            io.puts "<button class='btn btn-success bu-login-as-bib-station'><i class='ti ti-login'></i>&nbsp;&nbsp;Als Bibliotheks-Station anmelden</button>"
            io.puts "<button class='btn btn-success bu-login-as-bib-station-with-printer'><i class='ti ti-login'></i>&nbsp;&nbsp;Als Bibliotheks-Station mit Labeldrucker anmelden</button>"
            io.puts "<hr />"
            io.string
        end
    end
    
    def print_lesson_keys_history
        require_admin!
        StringIO.open do |io|
            start_dates = @@lessons[:timetables].keys.sort
            data = {}
            start_dates.each do |start_date|
                @@lessons[:timetables][start_date].each_pair do |lesson_key, info|
                    info[:stunden].each_pair do |dow, info2|
                        info2.each_pair do |stunde, info3|
                            klassen = info3[:klassen]
                            lehrer = info3[:lehrer]
                            fach = @@lessons[:lesson_keys][lesson_key][:fach]
                            klassen.each do |klasse|
                                data[klasse] ||= {}
                                data[klasse][fach] ||= {}
                                data[klasse][fach][start_date] ||= {}
                                lehrer.each do |l|
                                    data[klasse][fach][start_date][l] = true
                                end
                            end
                        end
                    end
                end
            end
            KLASSEN_ORDER.each do |klasse|
                next if klasse.to_i > 10
                # a class without lessons (yet): an empty table, not an error
                data[klasse] ||= {}
                io.puts "<h3>Klasse #{tr_klasse(klasse)}</h3>"
                io.puts "<table class='table table-condensed table-striped table-sm'>"
                io.puts "<thead>"
                io.puts "<tr>"
                io.puts "<th>ab</th>"
                data[klasse].keys.sort.each do |fach|
                    io.puts "<th>#{fach}</th>"
                end
                io.puts "</tr>"
                io.puts "</thead>"
                io.puts "<tbody>"
                start_dates.each do |start_date|
                    io.puts "<tr>"
                    io.puts "<td>#{start_date}</td>"
                    data[klasse].keys.sort.each do |fach|
                        io.puts "<td>#{(data[klasse][fach][start_date] || {'-' => true}).keys.sort.join(', ')}</td>"
                    end
                    io.puts "</tr>"
                end
                io.puts "</tbody>"
                io.puts "</table>"
            end
            io.string
        end
    end

    def print_all_users
        require_admin!
        StringIO.open do |io|
            @@user_info.keys.sort.each do |email|
                io.puts "#{email} #{@@user_info[email][:nc_login]} #{@@user_info[email][:display_name]}"
            end
            io.string
        end
    end

    # Entwürfe zum Dashboard (Ideensammlung, für Admins): Die Seite liegt nur
    # auf dem Server in /internal, nicht im öffentlichen Repository.
    WERKSTATT_PATH = '/internal/werkstatt.html'

    get '/api/werkstatt' do
        require_admin!
        if File.exist?(WERKSTATT_PATH)
            respond_raw_with_mimetype(File.read(WERKSTATT_PATH), 'text/html; charset=utf-8')
        else
            respond_raw_with_mimetype("Die Seite liegt noch nicht auf dem Server (#{WERKSTATT_PATH}).", 'text/plain; charset=utf-8')
        end
    end

    get '/api/all_users' do
        require_admin!
        respond_raw_with_mimetype(print_all_users, 'text/plain')
    end

    def print_all_sus_untis
        require_admin!
        StringIO.open do |io|
            count = 0
            @@klassen_order.each do |klasse|
                @@schueler_for_klasse[klasse].each do |email|
                    count += 1
                    user = @@user_info[email]
                    parts = []
                    parts << "#{user[:last_name]}#{user[:first_name]}".gsub(' ', '').gsub('-', '').gsub(',', '')
                    parts << user[:last_name]
                    parts << ""
                    parts << ""
                    parts << ""
                    parts << ""
                    parts << user[:geschlecht].upcase
                    parts << user[:first_name]
                    parts << "#{count}"
                    parts << "#{user[:klasse]}"
                    parts << "#{count}"
                    parts << ""
                    parts << "#{user[:geburtstag][0, 4]}#{user[:geburtstag][5, 2]}#{user[:geburtstag][8, 2]}"
                    parts << ""
                    # ["\"Mustermann\"", "\"Mustermann\"", "", "", "", "", "\"W\"", "\"Max\"", "\"1\"", "\"5a\"", "\"1\"", "", "\"19670101\"", "", "\r"]
                    # io.puts "#{user[:last_name]}\t#{user[:first_name]}\t#{user[:klasse]}\t#{user[:geschlecht]}\t#{geburtstag}"
                    io.puts parts.map { |x| '"' + x + '"'}.join("\t")
                end
            end
            io.string
        end
    end

    get '/api/all_sus_untis' do
        require_admin!
        respond_raw_with_mimetype(print_all_sus_untis, 'text/plain')
    end

    def print_all_kurse_untis
        require_admin!
        StringIO.open do |io|
            count = 0
            @@klassen_order.each do |klasse|
                next unless ['11', '12'].include?(klasse)
                @@schueler_for_klasse[klasse].each do |email|
                    @@kurse_for_schueler[email].each do |lesson_key|
                        count += 1
                        user = @@user_info[email]
                        parts = []
                        parts << "#{user[:last_name]}#{user[:first_name]}".gsub(' ', '').gsub('-', '').gsub(',', '')
                        parts << ""
                        parts << @@original_fach_for_lesson_key[lesson_key] || lesson_key
                        parts << ""
                        parts << "#{klasse}"
                        parts << ""
                        parts << ""
                        parts << ""
                        parts << ""
                        parts << ""
                        parts << @@original_fach_for_lesson_key[lesson_key] || lesson_key
                        parts << ""
                        parts << "1"
                        io.puts parts.map { |x| '"' + x + '"'}.join("\t")
                    end
                end
            end
            io.string
        end
    end

    get '/api/all_kurse_untis' do
        require_admin!
        respond_raw_with_mimetype(print_all_kurse_untis, 'text/plain')
    end

    def print_all_sus_logo_didact
        require_admin!
        StringIO.open do |io|
            @@klassen_order.each do |klasse|
                (@@schueler_for_klasse[klasse] || []).each do |email|
                    user = @@user_info[email]
                    # the student list of new 5th graders may lack birthdays:
                    # export them anyway, with an empty field
                    geburtstag = user[:geburtstag] ? "#{user[:geburtstag][8, 2]}.#{user[:geburtstag][5, 2]}.#{user[:geburtstag][0, 4]}" : ''
                    io.puts "#{user[:last_name]};#{user[:first_name]};#{user[:klasse]};#{user[:geschlecht]};#{geburtstag}"
                end
            end
            io.string
        end
    end

    get '/api/all_sus_logo_didact' do
        require_admin!
        respond_raw_with_mimetype(print_all_sus_logo_didact, 'text/plain')
    end

    def print_all_lul_logo_didact
        require_admin!
        StringIO.open do |io|
            @@lehrer_order.sort do |a, b|
                au = @@user_info[a]
                bu = @@user_info[b]
                au[:last_name].downcase <=> bu[:last_name].downcase
            end.each do |email|
                user = @@user_info[email]
                shorthand = user[:shorthand]
                shorthand = 'Mand' if shorthand == 'Man'
                shorthand = 'FH' if shorthand == '_FH'
                next if shorthand[0] == '_'
                io.puts "#{user[:last_name]};#{user[:first_name].strip.empty? ? user[:last_name] : user[:first_name]};#{shorthand}"
            end
            path = '/data/lehrer/extra-ldc-accounts.csv'
            if File.exist?(path)
                File.open(path) do |f|
                    f.each_line do |line|
                        io.puts line
                    end
                end
            end
            io.string
        end
    end

    get '/api/all_lul_logo_didact' do
        require_admin!
        respond_raw_with_mimetype(print_all_lul_logo_didact, 'text/plain')
    end

    get '/api/get_all_sus_emails' do
        require_admin!
        emails = StringIO.open do |io|
            KLASSEN_ORDER.each do |klasse|
                io.puts "Klasse #{tr_klasse(klasse)}"
                io.puts
                @@schueler_for_klasse[klasse].sort.each do |email|
                    user = @@user_info[email]
                    io.print "#{user[:official_first_name]}"
                    if user[:first_name] != user[:official_first_name]
                        io.print " (#{user[:first_name]})"
                    end
                    io.puts " #{user[:last_name]}"
                    io.puts "#{email}"
                    io.puts
                end
                # io.puts
            end
            io.string
        end
        respond_raw_with_mimetype(emails, 'text/plain')
    end

    get '/api/get_all_entries_for_phishing_training' do
        require_admin!
        entries = []
        @@user_info.each_pair do |email, info|
            level = nil
            if info[:teacher]
                level = 'teacher'
            elsif [5, 6].include?(info[:klassenstufe])
                level = '5_6'
            elsif [7, 8].include?(info[:klassenstufe])
                level = '7_8'
            elsif [9, 10].include?(info[:klassenstufe])
                level = '9_10'
            elsif [11, 12].include?(info[:klassenstufe])
                level = '11_12'
            end
            if level.nil?
                STDERR.puts "Cannot determine level for #{info[:klasse]} #{email}, skipping..."
                next
            end
            entry = {
                :email => email,
                :geschlecht => info[:geschlecht],
                :level => level
            }
            entries << entry
        end
        entries.shuffle!
        respond_raw_with_mimetype(entries.to_json, 'application/json')
    end

    def print_email_accounts()
        require_admin!
        StringIO.open do |io|
            all_marked_known = Set.new
            all_termination_dates = {}
            neo4j_query('MATCH (n:KnownEmailAddress) RETURN n;').each do |row|
                info = row['n']
                email = info[:email]
                if info[:known]
                    all_marked_known << email
                end
                if info[:scheduled_termination]
                    all_termination_dates[email] = info[:scheduled_termination]
                end
            end

            Set.new(neo4j_query('MATCH (n:KnownEmailAddress {known: true}) RETURN n.email;').map { |x| x['n.email'] })
            # the mail provider's list as uploaded by the Postfach-Bot (else the file)
            email_addresses = mail_address_list[:addresses].to_a
            required_email_addresses = []
            data_for_required_email_address = {}
            @@user_info.each_pair do |email, info|
                next unless email.include?(SMTP_DOMAIN)
                required_email_addresses << email
                if user_has_role(email, :teacher)
                    data_for_required_email_address[email] = {
                        :first_name => info[:first_name],
                        :last_name => info[:last_name],
                        :email => email,
                        :password => Main.gen_password_for_email(email)
                    }
                elsif user_has_role(email, :schueler)
                    data_for_required_email_address[email] = {
                        :first_name => info[:first_name],
                        :last_name => info[:last_name],
                        :email => email,
                        :password => Main.gen_password_for_email(email)
                    }
                    eltern_email = "eltern.#{email}"
                    required_email_addresses << eltern_email
                    data_for_required_email_address[eltern_email] = {
                        :first_name => '',
                        :last_name => info[:last_name],
                        :email => eltern_email,
                        :password => Main.gen_password_for_email(eltern_email)
                    }
                end
            end
            @@klassen_order.each do |klasse|
                email = "ev.#{klasse}@#{SCHUL_MAIL_DOMAIN}"
                data_for_required_email_address[email] = {
                    :first_name => '',
                    :last_name => "Elternvertreter:innen #{klasse}",
                    :email => email,
                    :password => Main.gen_password_for_email(email + Date.today.year.to_s)
                }
            end
            @@mailing_lists.keys.each { |email| required_email_addresses << email }
            @@klassen_order.each do |klasse|
                required_email_addresses << "ev.#{klasse.downcase}@#{SCHUL_MAIL_DOMAIN}"
            end

            known_email_association = {}
            email_addresses.each do |email|
                if @@user_info.include?(email)
                    if user_has_role(email, :teacher)
                        known_email_association[email] = :teacher
                    elsif user_has_role(email, :schueler)
                        known_email_association[email] = :sus
                    end
                elsif email[0, 7] == 'eltern.' && @@user_info.include?(email.sub('eltern.', ''))
                    known_email_association[email] = :parents
                elsif @@mailing_lists.include?(email)
                    known_email_association[email] = :mailing_list
                elsif email[0, 3] == 'ev.' && @@klassen_order.include?(email.split('@').first.sub('ev.', ''))
                    known_email_association[email] = :ev
                end
            end
            required_email_addresses = (Set.new(required_email_addresses) - Set.new(email_addresses)).to_a.sort
            unknown_addresses = email_addresses.reject { |email| known_email_association.include?(email) }
            io.puts "<h3>Fehlende Postfächer</h3>"

            # io.puts "<table class='table'>"
            # io.puts "<tr><th>E-Mail-Adresse</th></tr>"
            # required_email_addresses.each do |email|
            #     io.puts "<tr>"
            #     io.puts "<td>#{email}</td>"
            #     io.puts "</tr>"
            # end
            # io.puts "</table>"
            io.puts "<pre>"
            required_email_addresses.each do |email|
                if data_for_required_email_address[email]
                    io.puts data_for_required_email_address[email].to_json + ','
                else
                    # io.puts "// no data for #{email}"
                end
            end
            io.puts "</pre>"

            io.puts "<hr />"

            today_str = Date.today.strftime('%Y-%m-%d')
            [false, true].each do |known|
                if known
                    io.puts "<h3>Bekannte Postfächer</h3>"
                else
                    io.puts "<h3>Unbekannte / nicht mehr benötigte Postfächer</h3>"
                end
                io.puts "<table class='table'>"
                io.puts "<tr><th>E-Mail-Adresse</th><th></th></tr>"
                unknown_addresses.sort.each do |email|
                    next if email[0] == '*'
                    next unless all_marked_known.include?(email) == known
                    io.puts "<tr>"
                    classes = ''
                    if all_termination_dates[email]
                        if (today_str <= all_termination_dates[email])
                            classes = 'bg-warning'
                        else
                            classes = 'bg-danger'
                        end
                    end
                    io.puts "<td class='#{classes}'>"
                    io.puts "#{email}"
                    if all_termination_dates[email]
                        io.puts "(Löschung zum #{all_termination_dates[email]})"
                    end
                    io.puts "<td>"
                    io.puts "<td>"
                    if known
                        io.puts "<button class='btn btn-xs btn-warning bu-mark-unknown-address' data-email='#{email}'>Unbekannt</button>"
                    else
                        io.puts "<button class='btn btn-xs btn-success bu-mark-known-address' data-email='#{email}'>Bekannt</button>"
                        unless all_termination_dates[email]
                            io.puts "<button class='btn btn-xs btn-danger bu-mark-for-termination' data-email='#{email}' data-weeks='4'>Löschen in 4 Wochen</button>"
                            io.puts "<button class='btn btn-xs btn-danger bu-mark-for-termination' data-email='#{email}' data-weeks='1'>Löschen in 1 Woche</button>"
                        end
                    end
                    if all_termination_dates[email]
                        io.puts "<button class='btn btn-xs btn-warning bu-unmark-for-termination' data-email='#{email}'>Nicht löschen</button>"
                    end
                io.puts "</td>"
                    io.puts "</tr>"
                end
                io.puts "</table>"

                io.puts "<hr />"
            end
            io.string
        end
    end

    post '/api/mark_email_address_known' do
        require_admin!
        data = parse_request_data(:required_keys => [:email, :known])
        if data[:known] == 'yes'
            neo4j_query(<<~END_OF_QUERY, :email => data[:email])
                MERGE (n:KnownEmailAddress {email: $email})
                SET n.known = true;
            END_OF_QUERY
        else
            neo4j_query(<<~END_OF_QUERY, :email => data[:email])
                MERGE (n:KnownEmailAddress {email: $email})
                SET n.known = false;
            END_OF_QUERY
        end
        respond(:ok => 'yeah')
    end

    post '/api/mark_email_address_for_termination' do
        require_admin!
        data = parse_request_data(:required_keys => [:email], :optional_keys => [:weeks], :types => {:weeks => Integer})
        email = data[:email]
        deletion_delay_weeks = data[:weeks] || 4
        termination_date = (Date.today + deletion_delay_weeks * 7)
        termination_date_str = termination_date.strftime('%d.%m.%Y')
        deliver_mail do
            to email
            bcc SMTP_FROM
            from SMTP_FROM

            subject "Löschung des E-Mail-Postfaches in #{deletion_delay_weeks} Woche#{deletion_delay_weeks == 1 ? '' : 'n'}"

            StringIO.open do |io|
                io.puts "<p>Hallo!</p>"
                io.puts "<p>Hiermit möchten wir Ihnen mitteilen, dass Ihr Postfach #{email} zum #{termination_date_str} dauerhaft gelöscht wird. Falls es sich um einen Irrtum handeln sollte, antworten Sie bitte auf diese E-Mail. Anderenfalls sichern Sie ggfs. Ihre E-Mails vor Ablauf des genannten Datums. Sie müssen dann nichts weiter tun, das E-Mail-Postfach wird dann automatisch gelöscht.</p>"
                io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                io.string
            end
        end
        neo4j_query(<<~END_OF_QUERY, :email => data[:email], :termination_date => termination_date.strftime('%Y-%m-%d'))
            MERGE (n:KnownEmailAddress {email: $email})
            SET n.scheduled_termination = $termination_date;
        END_OF_QUERY
        respond(:ok => 'yeah')
    end

    post '/api/unmark_email_address_for_termination' do
        require_admin!
        data = parse_request_data(:required_keys => [:email])
        email = data[:email]
        deliver_mail do
            to email
            bcc SMTP_FROM
            from SMTP_FROM

            subject "Beibehaltung des E-Mail-Postfaches"

            StringIO.open do |io|
                io.puts "<p>Hallo!</p>"
                io.puts "<p>Hiermit möchten wir Ihnen mitteilen, dass Ihr Postfach #{email}, anders als zuvor angekündigt, nun doch nicht gelöscht wird. Sie müssen nichts weiter tun.</p>"
                io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                io.string
            end
        end
        neo4j_query(<<~END_OF_QUERY, :email => data[:email])
            MERGE (n:KnownEmailAddress {email: $email})
            REMOVE n.scheduled_termination;
        END_OF_QUERY
        respond(:ok => 'yeah')
    end

    # The union of the memberships of all matching offers, in the usual class order.
    # An empty result must stay empty: never fall back to all students.
    def informatik_biber_student_emails
        registered = Set.new(neo4j_query(<<~END_OF_QUERY).map { |row| row['u.email'] })
            MATCH (u:User)-[:IS_PART_OF]->(a:Angebot)
            WHERE a.name CONTAINS 'Informatik-Biber'
            RETURN DISTINCT u.email;
        END_OF_QUERY
        @@klassen_order.flat_map do |klasse|
            (@@schueler_for_klasse[klasse] || []).select do |email|
                registered.include?(email) && @@user_info.include?(email)
            end
        end.uniq
    end

    # Matches the column names from the Informatik-Biber import instructions.
    # "Anonym" is No because these rows contain real names; any anonymous
    # registrations must be prepared separately using pseudonyms.
    def informatik_biber_user_rows
        genders = {'m' => 'male', 'w' => 'female', 'd' => 'divers'}
        informatik_biber_student_emails.map do |email|
            user = @@user_info[email]
            gender = genders[user[:geschlecht]]
            raise "Unknown gender in Informatik-Biber export for #{email}" unless gender
            raise "Missing Informatik-Biber password for #{email}" if user[:biber_password].to_s.empty?
            [
                Main.tr_klasse(user[:klasse]), user[:klasse].to_i,
                user[:first_name], user[:last_name], email, user[:biber_password],
                gender, 'No'
            ]
        end
    end

    def print_all_users_informatik_biber
        require_admin!
        rows = informatik_biber_user_rows
        StringIO.open do |io|
            rows.each { |row| io.puts row.first(7).join(';') }
            @@klassen_order.each do |klasse|
                klasse_rows = rows.select { |row| row[0] == Main.tr_klasse(klasse) }
                next if klasse_rows.empty?
                io.puts
                io.puts "Informatik-Biber Klasse #{Main.tr_klasse(klasse)}"
                io.puts '-' * "Informatik-Biber Klasse #{Main.tr_klasse(klasse)}".size
                io.puts
                io.puts "Anmeldung mit schulischer E-Mail-Adresse und 4-stelligem Passwort"
                io.puts
                klasse_rows.each { |row| io.puts "#{row[5]} #{row[4]}" }
            end
            io.string
        end
    end

    def informatik_biber_xlsx(rows)
        file = Tempfile.new('biber')
        begin
            workbook = WriteXLSX.new(file.path)
            sheet = workbook.add_worksheet('SuS')
            headers = [
                'Klassen-/Kursname', 'Stufe', 'Vorname', 'Nachname',
                'Benutzername', 'Passwort', 'Geschlecht', 'Anonym'
            ]
            format_header = workbook.add_format(:bold => true)
            sheet.set_column(0, 0, 22)
            sheet.set_column(1, 1, 8)
            sheet.set_column(2, 3, 18)
            sheet.set_column(4, 4, 42)
            sheet.set_column(5, 7, 12)
            headers.each_with_index do |heading, col|
                sheet.write_string(0, col, heading, format_header)
            end
            rows.each_with_index do |row, index|
                row.each_with_index do |value, col|
                    # Keep usernames/passwords as strings, even if numeric-looking.
                    if col == 1
                        sheet.write_number(index + 1, col, value)
                    else
                        sheet.write_string(index + 1, col, value.to_s)
                    end
                end
            end
            workbook.close
            File.binread(file.path)
        ensure
            file.close
            file.unlink
        end
    end

    get '/api/all_users_informatik_biber' do
        require_admin!
        headers 'Cache-Control' => 'private, no-store'
        respond_raw_with_mimetype(print_all_users_informatik_biber, 'text/plain')
    end

    get '/api/all_users_informatik_biber.xlsx' do
        require_admin!
        headers 'Cache-Control' => 'private, no-store'
        xlsx = informatik_biber_xlsx(informatik_biber_user_rows)
        respond_raw_with_mimetype_and_filename(
            xlsx, 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'Informatik-Biber-Teilnehmende.xlsx'
        )
    end

    get '/api/get_all_user_ids' do
        require_admin!
        result = []
        @@user_info.each_pair do |email, info|
            path = 'unknown'
            if info[:teacher]
                path = 'Lehrer'
            else
                path = "Klasse #{info[:klasse]}"
            end
            result << [email, info[:id], path, info[:display_name]]
        end
        respond(:users => result)
    end
end
