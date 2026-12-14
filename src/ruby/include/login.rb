# open login attempts (login codes) per person at a time, see /api/login
MAX_OPEN_LOGIN_ATTEMPTS = 5 unless defined?(MAX_OPEN_LOGIN_ATTEMPTS)

LOGIN_METHODS = {:email => 'Code per E-Mail', :sms => 'Code per SMS', :otp => 'OTP-Code'}
LOGIN_METHODS_SHORT = {:email => 'E-Mail', :sms => 'SMS', :otp => 'OTP'}

class Main < Sinatra::Base
    # Login attempts for the admins (login_log.rb): written along the way,
    # never in the way of a login – a failure here is only logged.
    def login_log_start(email, log_id, props)
        neo4j_query(<<~END_OF_QUERY, :email => email, :props => props.merge(:id => log_id, :ts => Time.now.to_i))
            MATCH (u:User {email: $email})
            CREATE (a:LoginAttempt)-[:BELONGS_TO]->(u)
            SET a = $props;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :email => email, :keep => LoginLog::KEEP_PER_USER, :before => Time.now.to_i - LoginLog::KEEP_DAYS * 24 * 3600)
            MATCH (a:LoginAttempt)-[:BELONGS_TO]->(:User {email: $email})
            WITH a ORDER BY a.ts DESC
            WITH collect(a) AS attempts
            UNWIND range(0, size(attempts) - 1) AS i
            WITH attempts[i] AS a, i
            WHERE i >= $keep OR a.ts < $before
            DETACH DELETE a;
        END_OF_QUERY
    rescue StandardError => e
        debug "Login log: #{e.class}"
    end

    def login_log_update(log_id, props, increment = nil)
        return if log_id.nil?
        neo4j_query(<<~END_OF_QUERY, :id => log_id, :props => props, :key => increment.to_s)
            MATCH (a:LoginAttempt {id: $id})
            SET a += $props
            FOREACH (_ IN CASE WHEN $key = 'wrong' THEN [1] ELSE [] END | SET a.wrong = COALESCE(a.wrong, 0) + 1)
            FOREACH (_ IN CASE WHEN $key = 'resends' THEN [1] ELSE [] END | SET a.resends = COALESCE(a.resends, 0) + 1);
        END_OF_QUERY
    rescue StandardError => e
        debug "Login log: #{e.class}"
    end

    def create_session(email, expire_hours)
        sid = RandomTag::generate(24)
        assert(sid =~ /^[0-9A-Za-z]+$/)
        data = {:sid => sid,
                :expires => (DateTime.now() + expire_hours / 24.0).to_s}
        begin
            ua = USER_AGENT_PARSER.parse(request.env['HTTP_USER_AGENT'])
            usa = "#{ua.family} #{ua.version.segments.first} (#{ua.os.family}"
            usa += " / #{ua.device.family}" if ua.device.family.downcase != 'other'
            usa += ')'
            data[:user_agent] = usa
        rescue
        end

        all_sessions().each do |session|
            other_sid = session[:sid]
            result = neo4j_query(<<~END_OF_QUERY, :email => email, :other_sid => other_sid).map { |x| x['sid'] }
                MATCH (s:Session {sid: $other_sid})-[:BELONGS_TO]->(u:User {email: $email})
                DETACH DELETE s;
            END_OF_QUERY
        end
        neo4j_query_expect_one(<<~END_OF_QUERY, :email => email, :data => data)
            MATCH (u:User {email: $email})
            CREATE (s:Session $data)-[:BELONGS_TO]->(u)
            RETURN s;
        END_OF_QUERY
        sid
    end

    def create_device_token(device, expire_hours)
        token = RandomTag::generate(24)
        assert(token =~ /^[0-9A-Za-z]+$/)
        data = {:device => device,
                :token => token,
                :expires => (DateTime.now() + expire_hours / 24.0).to_s}

        neo4j_query_expect_one(<<~END_OF_QUERY, :data => data)
            CREATE (t:DeviceToken $data)
            RETURN t;
        END_OF_QUERY
        token
    end

    post '/api/revert_login_to_email' do
        data = parse_request_data(:required_keys => [:tag])
        result = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag])
            MATCH (l:LoginCode {tag: $tag})-[:BELONGS_TO]->(u:User)
            SET l.tries = COALESCE(l.tries, 0) + 1
            SET l.method = 'email'
            RETURN l, u;
        END_OF_QUERY
        # every resend counts as a try – no more mails once the attempt is used up
        assert_with_delay(result['l'][:tries] <= MAX_LOGIN_TRIES, "Too many code resends for #{result['u'][:email]}", true)
        email_recipient = result['u'][:email]
        random_code = result['l'][:code]
        log_id = result['l'][:log_id]
        begin
            deliver_mail do
                to email_recipient
                bcc SMTP_FROM
                from SMTP_FROM

                subject "Dein Anmeldecode lautet #{random_code}"

                StringIO.open do |io|
                    io.puts "<p>Hallo!</p>"
                    io.puts "<p>Dein Anmeldecode lautet:</p>"
                    io.puts "<p style='font-size: 200%;'>#{random_code}</p>"
                    io.puts "<p>Der Code ist für zehn Minuten gültig. Nachdem du eingeloggt bist, bleibst du für ein ganzes Jahr eingeloggt.</p>"
    #                 link = "#{WEB_ROOT}/c/#{tag}/#{random_code}"
    #                 io.puts "<p><a href='#{link}'>#{link}</a></p>"
                    io.puts "<p>Falls du diese E-Mail nicht angefordert hast, hat jemand versucht, sich mit deiner E-Mail-Adresse anzumelden. In diesem Fall musst du nichts weiter tun (es sei denn, du befürchtest, dass jemand anderes Zugriff auf dein E-Mail-Konto hat – dann solltest du dein E-Mail-Passwort ändern).</p>"
                    io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                    io.string
                end
            end
            login_log_update(log_id, {:method => 'email', :sent => true}, :resends)
        rescue StandardError => e
            login_log_update(log_id, {:method => 'email', :sent => false}, :resends)
            if DEVELOPMENT
                debug "Cannot send e-mail in DEVELOPMENT mode, continuing anyway:"
                STDERR.puts e
            else
                raise e
            end
        end
    end

    post '/api/confirm_login' do
        data = parse_request_data(:required_keys => [:tag, :code])
        data[:code] = data[:code].gsub(/[^0-9]/, '')
        begin
            result = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag])
                MATCH (l:LoginCode {tag: $tag})-[:BELONGS_TO]->(u:User)
                SET l.tries = COALESCE(l.tries, 0) + 1
                RETURN l, u;
            END_OF_QUERY
        rescue
            respond({:error => 'code_expired'})
            assert_with_delay(false, "Code expired", true)
        end
        user = result['u']
        login_code = result['l']
        if login_code[:tries] > MAX_LOGIN_TRIES
            neo4j_query(<<~END_OF_QUERY, :tag => data[:tag])
                MATCH (l:LoginCode {tag: $tag})
                DETACH DELETE l;
            END_OF_QUERY
            respond({:error => 'code_expired'})
            assert_with_delay(false, "Code expired", true)
        end
        if login_code[:tries] == MAX_LOGIN_TRIES
            respond({:error => 'code_expired'})
        end

        assert(login_code[:tries] <= MAX_LOGIN_TRIES)
        if login_code[:method] == 'otp'
            otp_token = user[:otp_token]
            assert(!otp_token.nil?)
            totp = ROTP::TOTP.new(otp_token, issuer: "Dashboard")
            code_ok = totp.verify(data[:code], drift_behind: 15, drift_ahead: 15)
            login_log_update(login_code[:log_id], {}, :wrong) unless code_ok
            assert_with_delay(code_ok, "Wrong OTP code entered for #{user[:email]}", true)
        else
            code_ok = data[:code] == login_code[:code]
            login_log_update(login_code[:log_id], {}, :wrong) unless code_ok
            assert_with_delay(code_ok, "Wrong e-mail code entered for #{user[:email]}", true)
        end
        if Time.at(login_code[:valid_to]) < Time.now
            respond({:error => 'code_expired'})
        end
        assert(Time.at(login_code[:valid_to]) >= Time.now, 'code expired', true)
        exception_for_first_teacher_login = false
        if user[:last_access].nil?
            deadline = Time.now.to_i + 60 * 60 * 24 * 3
            user[:force_2fa_exception_deadline] = deadline
            neo4j_query_expect_one(<<~END_OF_QUERY, :email => user[:email], :deadline => deadline)
                MATCH (u:User {email: $email})
                SET u.force_2fa_exception_deadline = $deadline
                RETURN u;
            END_OF_QUERY
        end
        if Time.now.to_i < (user[:force_2fa_exception_deadline] || 0)
            exception_for_first_teacher_login = true
        end
        if (!DEVELOPMENT) && user_has_role(user[:email], :teacher) && (!exception_for_first_teacher_login)
            first_method = login_code[:method]
            available_second_methods = []
            telephone_number = user[:telephone_number]
            if first_method != 'sms' && telephone_number && telephone_number.size > 0 && Main.sms_gateway_ready?
                available_second_methods << 'sms'
            end
            if first_method != 'otp' && user[:otp_token]
                available_second_methods << 'otp'
            end
            if first_method != 'email'
                available_second_methods << 'email'
            end
            random_code = RandomTag::digits(6)
            random_code = '654321' if DEVELOPMENT
            result = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag], :code2 => random_code)
                MATCH (l:LoginCode {tag: $tag})-[:BELONGS_TO]->(u:User)
                SET l.code2 = $code2
                RETURN l;
            END_OF_QUERY
            login_log_update(login_code[:log_id], {:step => 'second'})
            response = {
                :force_2fa => true,
                :first_method => first_method,
                :available_second_methods => available_second_methods,
            }

            if available_second_methods == ['sms']
                send_sms(telephone_number.deobfuscate(SMS_PHONE_NUMBER_PASSPHRASE), "Dein Anmeldecode lautet #{random_code}", email: user[:email], purpose: 'login_2fa')
                response[:sent] = :sms
            elsif available_second_methods == ['email']
                deliver_mail do
                    to user[:email]
                    bcc SMTP_FROM
                    from SMTP_FROM

                    subject "Dein Anmeldecode lautet #{random_code}"

                    StringIO.open do |io|
                        io.puts "<p>Hallo!</p>"
                        io.puts "<p>Dein Anmeldecode lautet:</p>"
                        io.puts "<p style='font-size: 200%;'>#{random_code}</p>"
                        io.puts "<p>Der Code ist für zehn Minuten gültig. Nachdem du eingeloggt bist, bleibst du für ein ganzes Jahr eingeloggt.</p>"
        #                 link = "#{WEB_ROOT}/c/#{tag}/#{random_code}"
        #                 io.puts "<p><a href='#{link}'>#{link}</a></p>"
                        io.puts "<p>Falls du diese E-Mail nicht angefordert hast, hat jemand versucht, sich mit deiner E-Mail-Adresse anzumelden. In diesem Fall musst du nichts weiter tun (es sei denn, du befürchtest, dass jemand anderes Zugriff auf dein E-Mail-Konto hat – dann solltest du dein E-Mail-Passwort ändern).</p>"
                        io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                        io.string
                    end
                end
                response[:sent] = :email
            elsif available_second_methods.empty?
                response[:sent] = :no_methods_available
            end
            # waiting for an SMS, or no SMS possible right now: suggest a code app
            if response[:sent] == :sms
                response[:hint] = otp_nudge_html(:waiting_sms)
            elsif response[:sent] == :no_methods_available && first_method != 'sms' && telephone_number && telephone_number.size > 0 && !Main.sms_gateway_ready?
                response[:sent] = :sms_unavailable
                response[:hint] = otp_nudge_html(:sms_down_second)
            end

            respond(response)
        else
            login_log_update(login_code[:log_id], {:done => Time.now.to_i})
        session_id = create_session(user[:email], login_code[:tainted] ? 2 : 365 * 24)
            neo4j_query(<<~END_OF_QUERY, :session_id => session_id, :method => login_code[:method])
                MATCH (s:Session {sid: $session_id})
                SET s.method = $method;
            END_OF_QUERY
            return_to = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag])['return_to']
                MATCH (l:LoginCode {tag: $tag})
                WITH l, l.return_to AS return_to
                DETACH DELETE l
                RETURN return_to;
            END_OF_QUERY
            STDERR.puts "Return to: #{return_to.inspect}"
            purge_missing_sessions(session_id)
            respond(:ok => 'yeah', :return_to => return_to)
        end
    end

    post '/api/confirm_forced_2fa_login' do
        data = parse_request_data(:required_keys => [:tag, :code, :code2])
        data[:code] = data[:code].gsub(/[^0-9]/, '')
        data[:code2] = data[:code2].gsub(/[^0-9]/, '')
        begin
            result = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag])
                MATCH (l:LoginCode {tag: $tag})-[:BELONGS_TO]->(u:User)
                SET l.tries = COALESCE(l.tries, 0) + 1
                RETURN l, u;
            END_OF_QUERY
        rescue
            respond({:error => 'code_expired'})
            assert_with_delay(false, "Code expired", true)
        end
        user = result['u']
        login_code = result['l']
        if login_code[:tries] > MAX_LOGIN_TRIES + 1
            neo4j_query(<<~END_OF_QUERY, :tag => data[:tag])
                MATCH (l:LoginCode {tag: $tag})
                DETACH DELETE l;
            END_OF_QUERY
            respond({:error => 'code_expired'})
            assert_with_delay(false, "Code expired", true)
        end
        if login_code[:tries] == MAX_LOGIN_TRIES + 1
            respond({:error => 'code_expired'})
        end

        assert(login_code[:tries] <= MAX_LOGIN_TRIES + 1)
        # code2 is only set by /api/confirm_login after the first factor
        # was verified – without it, this would be a one-factor login.
        assert_with_delay(!login_code[:code2].nil?, "Second factor without first factor for #{user[:email]}", true)
        found_match = false
        otp_token = user[:otp_token]
        # The same factor must not count twice.
        if otp_token && login_code[:method] != 'otp'
            totp = ROTP::TOTP.new(otp_token, issuer: "Dashboard")
            if totp.verify(data[:code2], drift_behind: 15, drift_ahead: 15)
                found_match = true
            end
        end
        if data[:code2] == login_code[:code2]
            found_match = true
        end
        if Time.at(login_code[:valid_to]) < Time.now
            respond({:error => 'code_expired'})
        end
        assert(Time.at(login_code[:valid_to]) >= Time.now, 'code expired', true)
        login_log_update(login_code[:log_id], {}, :wrong) unless found_match
        assert(found_match)

        login_log_update(login_code[:log_id], {:done => Time.now.to_i})
        session_id = create_session(user[:email], login_code[:tainted] ? 2 : 365 * 24)
        neo4j_query(<<~END_OF_QUERY, :session_id => session_id, :method => login_code[:method])
            MATCH (s:Session {sid: $session_id})
            SET s.method = $method;
        END_OF_QUERY
        return_to = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag])['return_to']
            MATCH (l:LoginCode {tag: $tag})
            WITH l, l.return_to AS return_to
            DETACH DELETE l
            RETURN return_to;
        END_OF_QUERY
        STDERR.puts "Return to: #{return_to.inspect}"
        purge_missing_sessions(session_id)
        respond(:ok => 'yeah', :return_to => return_to)
    end

    post '/api/send_forced_code2' do
        data = parse_request_data(:required_keys => [:tag, :method])
        assert(['sms', 'email'].include?(data[:method]))
        begin
            result = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag])
                MATCH (l:LoginCode {tag: $tag})-[:BELONGS_TO]->(u:User)
                RETURN l, u;
            END_OF_QUERY
        rescue
            respond({:error => 'code_expired'})
            assert_with_delay(false, "Code expired", true)
        end
        login_code = result['l']
        user = result['u']
        assert(data[:method] != login_code[:method])
        # code2 only exists once the first factor is confirmed (/api/confirm_login);
        # and only a few resends per login attempt
        assert_with_delay(!login_code[:code2].nil?, "Second code requested without first factor for #{user[:email]}", true)
        sends = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag])['sends']
            MATCH (l:LoginCode {tag: $tag})
            SET l.code2_sends = COALESCE(l.code2_sends, 0) + 1
            RETURN l.code2_sends AS sends;
        END_OF_QUERY
        assert_with_delay(sends <= MAX_LOGIN_TRIES, "Too many second code resends for #{user[:email]}", true)
        if data[:method] == 'sms'
            telephone_number = user[:telephone_number]
            if telephone_number.size > 0
                send_sms(telephone_number.deobfuscate(SMS_PHONE_NUMBER_PASSPHRASE), "Dein Anmeldecode lautet #{login_code[:code2]}", email: user[:email], purpose: 'login_2fa')
            end
        elsif data[:method] == 'email'
            deliver_mail do
                to user[:email]
                bcc SMTP_FROM
                from SMTP_FROM

                subject "Dein Anmeldecode lautet #{login_code[:code2]}"

                StringIO.open do |io|
                    io.puts "<p>Hallo!</p>"
                    io.puts "<p>Dein Anmeldecode lautet:</p>"
                    io.puts "<p style='font-size: 200%;'>#{login_code[:code2]}</p>"
                    io.puts "<p>Der Code ist für zehn Minuten gültig. Nachdem du eingeloggt bist, bleibst du für ein ganzes Jahr eingeloggt.</p>"
                    io.puts "<p>Falls du diese E-Mail nicht angefordert hast, hat jemand versucht, sich mit deiner E-Mail-Adresse anzumelden. In diesem Fall musst du nichts weiter tun (es sei denn, du befürchtest, dass jemand anderes Zugriff auf dein E-Mail-Konto hat – dann solltest du dein E-Mail-Passwort ändern).</p>"
                    io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                    io.string
                end
            end
        end
    end

    post '/api/login_as_teacher_tablet' do
        require_user_who_can_manage_tablets!
        logout()
        session_id = create_session("lehrer.tablet@#{SCHUL_MAIL_DOMAIN}", 365 * 24)
        purge_missing_sessions(session_id, true)
        respond(:ok => 'yay')
    end

    if KLASSENRAUM_ACCOUNT_DEEP_LINK_CODE
        get "/api/klassenraum_account/#{KLASSENRAUM_ACCOUNT_DEEP_LINK_CODE}" do
            logout()
            session_id = create_session("klassenraum@#{SCHUL_MAIL_DOMAIN}", 365 * 24)
            purge_missing_sessions(session_id, true)
            redirect "#{WEB_ROOT}/", 302
        end
    end

    post '/api/login_as_kurs_tablet' do
        require_user_who_can_manage_tablets!
        data = parse_request_data(:required_keys => [:shorthands],
                                  :max_body_length => 1024,
                                  :types => {:shorthands => Array})
        logout()
        session_id = create_session("kurs.tablet@#{SCHUL_MAIL_DOMAIN}", 365 * 24)
        neo4j_query(<<~END_OF_QUERY, :sid => session_id, :shorthands => data[:shorthands])
            MATCH (s:Session {sid: $sid})
            SET s.shorthands = $shorthands;
        END_OF_QUERY
        purge_missing_sessions(session_id, true)
        respond(:ok => 'yeah')
    end

    post '/api/login_as_tablet' do
        require_user_who_can_manage_tablets!
        data = parse_request_data(:required_keys => [:id])
        assert(@@tablets.include?(data[:id]))
        logout()
        session_id = create_session("tablet@#{SCHUL_MAIL_DOMAIN}", 365 * 24)
        neo4j_query(<<~END_OF_QUERY, :sid => session_id, :tablet_id => data[:id])
            MATCH (s:Session {sid: $sid})
            SET s.tablet_id= $tablet_id;
        END_OF_QUERY
        purge_missing_sessions(session_id, true)
        respond(:ok => 'yeah')
    end

    post '/api/login_as_special' do
        require_user_who_can_manage_tablets!
        data = parse_request_data(:required_keys => [:prefix])
        assert(%w(monitor monitor-sek monitor-lz monitor-silentium).include?(data[:prefix]))
        logout()
        session_id = create_session("#{data[:prefix]}@#{SCHUL_MAIL_DOMAIN}", 365 * 24)
        purge_missing_sessions(session_id, true)
        respond(:ok => 'yeah')
    end

    post '/api/login_as_device' do
        require_user_who_can_manage_tablets!
        data = parse_request_data(:required_keys => [:device])
        assert(%w(bib-mobile bib-station bib-station-with-printer).include?(data[:device]))
        logout()
        token = create_device_token(data[:device], 365 * 24)
        purge_missing_sessions(nil, true)
        response.set_cookie('device_token',
            :value => token,
            :expires => Time.new + COOKIE_EXPIRY_TIME,
            :path => '/',
            :httponly => true,
            :same_site => :lax,
            :secure => DEVELOPMENT ? false : true)
        respond(:ok => 'yeah')
    end

    post '/api/get_device_login_qrcode' do
        require_device!
        login_token = RandomTag::generate(24)
        assert(login_token =~ /^[0-9A-Za-z]+$/)

        # delete all login tokens for this device
        neo4j_query(<<~END_OF_QUERY, :device_token => @session_device_token)
            MATCH (lt:DeviceLoginToken)-[:FOR]->(dt:DeviceToken {token: $device_token})
            DETACH DELETE lt;
        END_OF_QUERY
        # store login token
        neo4j_query_expect_one(<<~END_OF_QUERY, :login_token => login_token, :device_token => @session_device_token)
            MATCH (dt:DeviceToken {token: $device_token})
            CREATE (lt:DeviceLoginToken {token: $login_token})-[:FOR]->(dt)
            RETURN lt;
        END_OF_QUERY

        url = "#{WEB_ROOT}/api/login_for_device/#{login_token}"

        qrcode = RQRCode::QRCode.new(url, 7)
        svg = qrcode.as_svg(offset: 0, color: '000', shape_rendering: 'crispEdges',
                            module_size: 4, standalone: true).gsub("\n", '')

        respond(:ok => 'yeah', :url => url, :qrcode => svg)
    end

    def all_sessions
        sids = request.cookies['sid']
        users = []
        if (sids.is_a? String) && (sids =~ /^[0-9A-Za-z,]+$/)
            sids.split(',').each do |sid|
                if sid =~ /^[0-9A-Za-z]+$/
                    results = neo4j_query(<<~END_OF_QUERY, :sid => sid).map { |x| {:sid => x['sid'], :email => x['email'] } }
                        MATCH (s:Session {sid: $sid})-[:BELONGS_TO]->(u:User)
                        RETURN s.sid AS sid, u.email AS email;
                    END_OF_QUERY
                    results.each do |entry|
                        if entry[:email] && @@user_info[entry[:email]]
                            users << {:sid => entry[:sid], :user => @@user_info[entry[:email]].dup, :method => entry[:method]}
                        end
                    end
                end
            end
        end
        users
    end

    def purge_missing_sessions(current_sid = nil, remove_other = false)
        sid = request.cookies['sid']
        existing_sids = []
        unless remove_other
            if (sid.is_a? String) && (sid =~ /^[0-9A-Za-z,]+$/)
                sids = sid.split(',')
                sids.each do |sid|
                    if sid =~ /^[0-9A-Za-z]+$/
                        results = neo4j_query(<<~END_OF_QUERY, :sid => sid).map { |x| x['sid'] }
                            MATCH (s:Session {sid: $sid})-[:BELONGS_TO]->(u:User)
                            RETURN s.sid AS sid;
                        END_OF_QUERY
                        existing_sids << sid unless results.empty?
                    end
                end
            end
            existing_sids.uniq!
        end
        if current_sid
            # insert current SID if it's not there yet (new sessions ID)
            unless existing_sids.include?(current_sid)
                existing_sids.unshift(current_sid)
            end
            # move current SID to front
            existing_sids -= [current_sid]
            existing_sids.unshift(current_sid)
        end
        new_cookie_value = existing_sids.join(',')
        if new_cookie_value.empty? && request.cookies['sid']
            response.delete_cookie('sid')
        end
        if (request.cookies['sid'] || '') != new_cookie_value
            response.set_cookie('sid',
                                :value => new_cookie_value,
                                :expires => Time.new + COOKIE_EXPIRY_TIME,
                                :path => '/',
                                :httponly => true,
                                :same_site => :lax,
                                :secure => DEVELOPMENT ? false : true)
        end
    end

    def logout()
        sid = request.cookies['sid']
        if sid =~ /^[0-9A-Za-z,]+$/
            current_sid = sid.split(',').first
            if current_sid =~ /^[0-9A-Za-z]+$/
                result = neo4j_query(<<~END_OF_QUERY, :sid => current_sid)
                    MATCH (s:Session {sid: $sid})
                    DETACH DELETE s;
                END_OF_QUERY
            end
        end
        response.set_cookie(
            'dashboard_sso',
            value: '',
            domain: cookie_domain,
            path: '/',
            expires: Time.at(0)
        )
        purge_missing_sessions()
    end

    post '/api/logout' do
        logout()
        respond(:ok => 'yeah')
    end

    post '/api/switch_current_session' do
        data = parse_request_data(:required_keys => [:sid_index],
                                  :types => {:sid_index => Integer})
        sid = request.cookies['sid']
        if sid =~ /^[0-9A-Za-z,]+$/
            sids = sid.split(',')
            if data[:sid_index] < sids.size
                purge_missing_sessions(sids[data[:sid_index]])
            end
        end
        response.set_cookie(
            'dashboard_sso',
            value: '',
            domain: cookie_domain,
            path: '/',
            expires: Time.at(0)
        )
        respond(:ok => 'yeah')
    end

    post '/api/login' do
        data = parse_request_data(:required_keys => [:email], :optional_keys => [:return_to])
        return_to = data[:return_to]
        return_to = nil if return_to.nil? || return_to.strip == ''
        if return_to
            raise 'invalid return target' unless return_to.index('https://dashboard.gymnasiumsteglitz.de/') == 0 || return_to.index('https://sv.gymnasiumsteglitz.de/') == 0
        end
        data[:email] = data[:email].strip.downcase
        if @@login_shortcuts.include?(data[:email])
            data[:email] = @@login_shortcuts[data[:email]]
        else
            unless @@user_info.include?(data[:email])
                candidates = @@user_info.keys.select do |x|
                    x[0, data[:email].size] == data[:email]
                end
                if candidates.size == 1
                    data[:email] = candidates.first
                end
            end
        end
        # :can_log_in only exists for teachers (lehrer.csv, column 'Deaktiviert');
        # for everyone else it is nil – only an explicit false blocks
        unless @@user_info.include?(data[:email]) && @@user_info[data[:email]][:can_log_in] != false
            sleep 3.0
            respond(:error => 'no_invitation_found')
            return
        end
        # At most a few open login attempts per person at a time (each is valid for
        # ten minutes): limits code mails and SMS to someone else's address, and the
        # guessing of OTP codes (each attempt allows MAX_LOGIN_TRIES codes).
        open_attempts = neo4j_query_expect_one(<<~END_OF_QUERY, :email => data[:email], :now => Time.now.to_i)['n']
            MATCH (l:LoginCode)-[:BELONGS_TO]->(:User {email: $email})
            WHERE l.valid_to >= $now
            RETURN count(l) AS n;
        END_OF_QUERY
        if open_attempts >= MAX_OPEN_LOGIN_ATTEMPTS
            debug "Too many open login attempts for #{data[:email]}"
            login_log_start(data[:email], RandomTag::generate(12), :blocked => true)
            sleep 3.0
            respond(:error => 'too_many_login_attempts')
            return
        end
        random_code = RandomTag::digits(6)
        random_code = '123456' if DEVELOPMENT
        random_code = DEMO_ACCOUNT_FIXED_PIN if data[:email] == DEMO_ACCOUNT_EMAIL
        tag = RandomTag::generate(8)
        log_id = RandomTag::generate(12)
        # debug "!!!!! #{data[:email]} => #{tag} / #{random_code} !!!!!"
        valid_to = Time.now + 600
        # was causing problems with a user... maybe? huh...
#         neo4j_query(<<~END_OF_QUERY, :email => data[:email])
#             MATCH (l:LoginCode)-[:BELONGS_TO]->(n:User {email: $email})
#             DETACH DELETE l;
#         END_OF_QUERY
        result = neo4j_query_expect_one(<<~END_OF_QUERY, :email => data[:email], :tag => tag, :code => random_code, :valid_to => valid_to.to_i, :return_to => return_to, :log_id => log_id)
            MATCH (n:User {email: $email})
            CREATE (l:LoginCode {tag: $tag, code: $code, valid_to: $valid_to, return_to: $return_to, log_id: $log_id})-[:BELONGS_TO]->(n)
            RETURN n, l;
        END_OF_QUERY
        telephone_number = result['n'][:telephone_number]
        preferred_login_method = result['n'][:preferred_login_method] || 'email'
        # SMS preferred, but the gateway is offline: e-mail instead, and the
        # login page says why (otp_login_hint)
        sms_fallback = false
        if preferred_login_method == 'sms'
            unless telephone_number && telephone_number.size > 0 && Main.sms_gateway_ready?
                sms_fallback = !!(telephone_number && telephone_number.size > 0)
                preferred_login_method = 'email'
            end
        end
        neo4j_query(<<~END_OF_QUERY, :email => data[:email], :tag => tag, :method => preferred_login_method, :sms_fallback => sms_fallback)
            MATCH (l:LoginCode {tag: $tag})-[:BELONGS_TO]->(n:User {email: $email})
            SET l.method = $method, l.sms_fallback = $sms_fallback;
        END_OF_QUERY
        email_recipient = data[:email]
        login_log_start(data[:email], log_id, :method => preferred_login_method, :valid_to => valid_to.to_i, :sms_fallback => sms_fallback)
        begin
            if preferred_login_method == 'sms'
                send_sms(telephone_number.deobfuscate(SMS_PHONE_NUMBER_PASSPHRASE), "Dein Anmeldecode lautet #{random_code}", email: data[:email], purpose: 'login')
            elsif preferred_login_method == 'otp'
            else
                deliver_mail do
                    to email_recipient
                    bcc SMTP_FROM
                    from SMTP_FROM

                    subject "Dein Anmeldecode lautet #{random_code}"

                    StringIO.open do |io|
                        io.puts "<p>Hallo!</p>"
                        io.puts "<p>Dein Anmeldecode lautet:</p>"
                        io.puts "<p style='font-size: 200%;'>#{random_code}</p>"
                        io.puts "<p>Der Code ist für zehn Minuten gültig. Nachdem du eingeloggt bist, bleibst du für ein ganzes Jahr eingeloggt.</p>"
                        io.puts "<p>Falls du diese E-Mail nicht angefordert hast, hat jemand versucht, sich mit deiner E-Mail-Adresse anzumelden. In diesem Fall musst du nichts weiter tun (es sei denn, du befürchtest, dass jemand anderes Zugriff auf dein E-Mail-Konto hat – dann solltest du dein E-Mail-Passwort ändern).</p>"
                        io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                        io.string
                    end
                end
            end
            login_log_update(log_id, {:sent => true}) unless preferred_login_method == 'otp'
        rescue StandardError => e
            login_log_update(log_id, {:sent => false})
            if DEVELOPMENT
                debug "Cannot send e-mail in DEVELOPMENT mode, continuing anyway:"
                STDERR.puts e
            else
                raise e
            end
        end
        respond(:tag => tag, :method => preferred_login_method)
    end

    def get_sessions_for_user(email)
        require_user!
        sessions = neo4j_query(<<~END_OF_QUERY, :email => email).map { |x| x['s'] }
            MATCH (s:Session)-[:BELONGS_TO]->(u:User {email: $email})
            RETURN s
            ORDER BY s.last_access DESC;
        END_OF_QUERY
        sessions.map do |s|
            s[:scrambled_sid] = Digest::SHA2.hexdigest(SESSION_SCRAMBLER + s[:sid]).to_i(16).to_s(36)[0, 16]
            s[:method] ||= 'email'
            s
        end
    end

    def get_current_user_sessions()
        require_user!
        get_sessions_for_user(@session_user[:email])
    end

    def print_sessions()
        require_user!
        StringIO.open do |io|
            io.puts "<div class='table-responsive' style='max-width: 100%; overflow-x: auto;'>"
            io.puts "<table class='table table-condensed table-striped table-narrow'>"
            io.puts "<thead>"
            io.puts "<tr>"
            io.puts "<th>Gültig bis</th>"
            io.puts "<th>Zuletzt verwendet</th>"
            io.puts "<th>Gerät</th>"
            io.puts "<th>Art</th>"
            io.puts "<th>Abmelden</th>"
            io.puts "</tr>"
            io.puts "</thead>"
            io.puts "<tbody>"
            sessions = get_current_user_sessions()

            sessions.each do |s|
                io.puts "<tr>"
                d = s[:expires] ? Time.parse(s[:expires]).strftime('%d.%m.%Y') : '&ndash;'
                io.puts "<td>#{d}</td>"
                d = s[:last_access] ? Time.parse(s[:last_access]).strftime('%d.%m.%Y') : '&ndash;'
                io.puts "<td>#{d}</td>"
                io.puts "<td style='text-overflow: ellipsis;'>#{(s[:sid] == @used_session[:sid]) ? '<i class=\'text-success ti ti-check\'></i>&nbsp;&nbsp;' : ''}#{s[:user_agent] || 'unbekanntes Gerät'}#{(s[:sid] == @used_session[:sid]) ? '<div style=\'font-size: 85%; margin-top: -5px;\'>(dieses Gerät)</div>' : ''}</td>"
                io.puts "<td>#{LOGIN_METHODS[s[:method].to_sym] || '&ndash;'}</td>"
                io.puts "<td><button class='btn btn-danger btn-xs btn-purge-session' data-purge-session='#{s[:scrambled_sid]}'><i class='ti ti-logout'></i>&nbsp;&nbsp;Gerät abmelden</button></td>"
                io.puts "</tr>"
            end
            if sessions.size > 1
                io.puts "<tr>"
                io.puts "<td colspan='5'><button class='float-right btn btn-danger btn-xs btn-purge-session' data-purge-session='_all'><i class='ti ti-logout'></i>&nbsp;&nbsp;Alle Geräte abmelden</button></td>"
                io.puts "</tr>"
            end
            io.puts "</tbody>"
            io.puts "</table>"
            io.puts "</div>"
            io.string
        end
    end

    post '/api/purge_session' do
        require_user!
        data = parse_request_data(:required_keys => [:scrambled_sid])
        if data[:scrambled_sid] == '_all'
            neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email])
                MATCH (s:Session)-[:BELONGS_TO]->(:User {email: $email})
                DETACH DELETE s;
            END_OF_QUERY
        else
            sessions = get_current_user_sessions().select { |x| x[:scrambled_sid] == data[:scrambled_sid] }
            sessions.each do |s|
                neo4j_query(<<~END_OF_QUERY, :sid => s[:sid])
                    MATCH (s:Session {sid: $sid})
                    DETACH DELETE s;
                END_OF_QUERY
            end
        end
        respond(:ok => true)
    end

    # an admin's look at someone's login attempts (admin page), newest first
    post '/api/admin_login_attempts' do
        require_admin!
        data = parse_request_data(:required_keys => [:email], :max_body_length => 512)
        assert(@@user_info.include?(data[:email]))
        rows = neo4j_query(<<~END_OF_QUERY, :email => data[:email]).map { |x| x['a'] }
            MATCH (a:LoginAttempt)-[:BELONGS_TO]->(:User {email: $email})
            RETURN a ORDER BY a.ts DESC;
        END_OF_QUERY
        now = Time.now
        respond(:name => @@user_info[data[:email]][:display_name], :lines => rows.map { |a| LoginLog.describe(a, now) })
    end

    post '/api/purge_session_for_user' do
        require_user_who_can_manage_tablets!
        data = parse_request_data(:required_keys => [:scrambled_sid, :email])
        sessions = get_sessions_for_user(data[:email]).select { |x| x[:scrambled_sid] == data[:scrambled_sid] }
        sessions.each do |s|
            neo4j_query(<<~END_OF_QUERY, :sid => s[:sid])
                MATCH (s:Session {sid: $sid})
                DETACH DELETE s;
            END_OF_QUERY
        end
        respond(:ok => true)
    end

    def print_roles()
        require_user!
        StringIO.open do |io|
            io.puts "<div class='table-responsive' style='max-width: 100%; overflow-x: auto;'>"
            io.puts "<table class='table table-condensed table-striped table-narrow'>"
            io.puts "<thead>"
            io.puts "<tr>"
            io.puts "<th>Beschreibung</th>"
            io.puts "<th>Aktiv</th>"
            io.puts "<th>Ursprung</th>"
            if admin_logged_in? || user_with_role_logged_in?(:developer)
                io.puts "<th>Nutzer</th>"
            end
            io.puts "</tr>"
            io.puts "</thead>"
            io.puts "<tbody>"
            AVAILABLE_ROLES.each_pair do |role, description|
                unless admin_logged_in?
                    next unless @session_user[:roles].include?(role)
                end
                io.puts "<tr>"
                io.puts "<td>#{description}</td>"
                if @session_user[:roles].include?(role)
                    io.puts "<td><i class='ti ti-check text-success'></i></td>"
                    if @session_user[:role_transitive_origin][role]
                        io.puts "<td>#{AVAILABLE_ROLES[@session_user[:role_transitive_origin][role]]}</td>"
                    else
                        io.puts "<td>direkt gesetzt</td>"
                    end
                else
                    io.puts "<td><i class='ti ti-x text-danger'></i></td>"
                    io.puts "<td></td>"
                end
                if admin_logged_in? || user_with_role_logged_in?(:developer)
                    io.puts "<td><button class='btn-toggle-tr-below btn btn-xs btn-warning' style='width: 8em;'>#{(@@users_for_role[role] || []).size} Nutzer&nbsp;&nbsp;<i class='ti ti-chevron-down'></i></button></td>"
                    io.puts "</tr>"
                    io.puts "<tr style='display: none;'>"
                    io.puts "<td colspan='4' style='font-style: italic; font-size: 90%;'>#{(@@users_for_role[role] || []).map { |x| @@user_info[x][:display_name] }.join(', ')}</td>"
                end
                io.puts "</tr>"
            end
            io.puts "</tbody>"
            io.puts "</table>"
            io.puts "</div>"
            io.string
        end
    end

    post '/api/get_login_codes_for_klasse' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse])
        klasse = data[:klasse]
        assert(can_see_all_timetables_logged_in? || (@@teachers_for_klasse[klasse] || {}).include?(@session_user[:shorthand]))
        neo4j_query(<<~END_OF_QUERY, {:timestamp => Time.now.to_i})
            MATCH (n:LoginCode)
            WHERE n.valid_to < $timestamp
            DETACH DELETE n;
        END_OF_QUERY
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (n:LoginCode)-[:BELONGS_TO]->(u:User)
            RETURN n, u
            ORDER BY n.valid_to;
        END_OF_QUERY
        sus = []
        rows.each do |row|
            code = row['n'][:code]
            email = row['u'][:email]
            if (!@@user_info[email][:teacher]) && @@user_info[email][:klasse] == klasse
                sus << [@@user_info[email][:display_name], code]
                rows = neo4j_query(<<~END_OF_QUERY, {:email => email, :tag => row['n'][:tag]})
                    MATCH (n:LoginCode {tag: $tag})-[:BELONGS_TO]->(u:User {email: $email})
                    SET n.tainted = true
                END_OF_QUERY
            end
        end
        respond(:codes => sus)
    end

    post '/api/get_all_pending_login_codes' do
        require_admin!
        neo4j_query(<<~END_OF_QUERY, {:timestamp => Time.now.to_i})
            MATCH (n:LoginCode)
            WHERE n.valid_to < $timestamp
            DETACH DELETE n;
        END_OF_QUERY
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (n:LoginCode)-[:BELONGS_TO]->(u:User)
            RETURN n, u
            ORDER BY n.valid_to;
        END_OF_QUERY
        users = []
        rows.each do |row|
            code = row['n'][:code]
            email = row['u'][:email]
            users << [@@user_info[email][:display_name], code]
        end
        respond(:codes => users)
    end

    post '/api/second_login' do
        require_user!
        data = parse_request_data(:required_keys => [:method])
        method = data[:method]
        assert(%w(email sms otp).include?(method))
        random_code = RandomTag::digits(6)
        random_code = '654321' if DEVELOPMENT
        tag = RandomTag::generate(8)
        # debug "!!!!! #{data[:email]} => #{tag} / #{random_code} !!!!!"
        valid_to = Time.now + 600
        result = neo4j_query_expect_one(<<~END_OF_QUERY, :sid => @used_session[:sid], :tag => tag, :code => random_code, :valid_to => valid_to.to_i, :method => data[:method])
            MATCH (u:User)<-[:BELONGS_TO]-(s:Session {sid: $sid})
            CREATE (l:SecondLoginCode {tag: $tag, code: $code, valid_to: $valid_to, method: $method})-[:BELONGS_TO]->(s)
            RETURN u, s, l;
        END_OF_QUERY
        telephone_number = result['u'][:telephone_number]
        email_recipient = @session_user[:email]
        begin
            if method == 'sms'
                assert(session_user_telephone_number_good_for_tresor)
                send_sms(telephone_number.deobfuscate(SMS_PHONE_NUMBER_PASSPHRASE), "Dein Anmeldecode lautet #{random_code}", email: @session_user[:email], purpose: 'tresor')
            elsif method == 'otp'
                assert(session_user_otp_token_good_for_tresor)
            else
                deliver_mail do
                        to email_recipient
                    # no copy to SMTP_FROM: a mailbox collecting everyone's login codes
                    from SMTP_FROM

                    subject "Dein Anmeldecode lautet #{random_code}"

                    StringIO.open do |io|
                        io.puts "<p>Hallo!</p>"
                        io.puts "<p>Dein Anmeldecode lautet:</p>"
                        io.puts "<p style='font-size: 200%;'>#{random_code}</p>"
                        io.puts "<p>Der Code ist für zehn Minuten gültig. Nachdem du eingeloggt bist, bleibst du für ein ganzes Jahr eingeloggt.</p>"
        #                 link = "#{WEB_ROOT}/c/#{tag}/#{random_code}"
        #                 io.puts "<p><a href='#{link}'>#{link}</a></p>"
                        io.puts "<p>Falls du diese E-Mail nicht angefordert hast, hat jemand versucht, sich mit deiner E-Mail-Adresse anzumelden. In diesem Fall musst du nichts weiter tun (es sei denn, du befürchtest, dass jemand anderes Zugriff auf dein E-Mail-Konto hat – dann solltest du dein E-Mail-Passwort ändern).</p>"
                        io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                        io.string
                    end
                end
            end
        rescue StandardError => e
            if DEVELOPMENT
                debug "Cannot send e-mail in DEVELOPMENT mode, continuing anyway:"
                STDERR.puts e
                STDERR.puts e.backtrace
            else
                raise e
            end
        end
        response_hash = {:tag => tag}
        respond(response_hash)
    end

    def tresor_second_factor_ttl
        today = Date.today.strftime('%Y-%m-%d')
        if DEVELOPMENT
            TRESOR_SECOND_FACTOR_TTL * 4
        elsif zeugnis_admin_logged_in? && ZEUGNISKONFERENZEN.include?(today)
            TRESOR_SECOND_FACTOR_TTL * 4
        else
            TRESOR_SECOND_FACTOR_TTL
        end
    end

    post '/api/confirm_second_login' do
        data = parse_request_data(:required_keys => [:tag, :code])
        data[:code] = data[:code].gsub(/[^0-9]/, '')
        begin
            result = neo4j_query_expect_one(<<~END_OF_QUERY, :tag => data[:tag])
                MATCH (l:SecondLoginCode {tag: $tag})-[:BELONGS_TO]->(s:Session)-[:BELONGS_TO]->(u:User)
                SET l.tries = COALESCE(l.tries, 0) + 1
                RETURN l, s, u;
            END_OF_QUERY
        rescue
            respond({:error => 'code_expired'})
            assert_with_delay(false, "Code expired", true)
        end
        user = result['u']
        login_code = result['l']
        if login_code[:tries] > MAX_LOGIN_TRIES
            neo4j_query(<<~END_OF_QUERY, :tag => data[:tag])
                MATCH (l:SecondLoginCode {tag: $tag})
                DETACH DELETE l;
            END_OF_QUERY
            respond({:error => 'code_expired'})
            assert_with_delay(false, "Code expired", true)
        end
        if login_code[:tries] == MAX_LOGIN_TRIES
            respond({:error => 'code_expired'})
        end

        assert(login_code[:tries] <= MAX_LOGIN_TRIES)
        if login_code[:method] == 'otp'
            otp_token = user[:otp_token]
            assert(!otp_token.nil?)
            totp = ROTP::TOTP.new(otp_token, issuer: "Dashboard")
            assert_with_delay(totp.verify(data[:code], drift_behind: 15, drift_ahead: 15), "Wrong OTP code entered for #{user[:email]}", true)
        else
            assert_with_delay(data[:code] == login_code[:code], "Wrong e-mail code entered for #{user[:email]}", true)
        end
        if Time.at(login_code[:valid_to]) < Time.now
            respond({:error => 'code_expired'})
        end
        assert(Time.at(login_code[:valid_to]) >= Time.now, 'code expired', true)
        neo4j_query(<<~END_OF_QUERY, :tag => data[:tag])
            MATCH (l:SecondLoginCode {tag: $tag})
            DETACH DELETE l;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :sid => @used_session[:sid])
            MATCH (sf:SecondFactor)-[:BELONGS_TO]->(s:Session {sid: $sid})
            DETACH DELETE sf;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :sid => @used_session[:sid], :method => login_code[:method], :ts_expire => Time.now.to_i + tresor_second_factor_ttl())
            MATCH (s:Session {sid: $sid})
            CREATE (sf:SecondFactor {method: $method, ts_expire: $ts_expire})-[:BELONGS_TO]->(s)
        END_OF_QUERY
        respond(:ok => 'yeah')
    end

    def purge_stale_second_factors
        neo4j_query(<<~END_OF_QUERY, :ts_now => Time.now.to_i)
            MATCH (sf:SecondFactor)
            WHERE sf.ts_expire < $ts_now
            DETACH DELETE sf;
        END_OF_QUERY
    end

    def second_factor_time_left
        require_user!
        purge_stale_second_factors
        factors = neo4j_query(<<~END_OF_QUERY, :sid => @used_session[:sid])
            MATCH (sf:SecondFactor)-[:BELONGS_TO]->(s:Session {sid: $sid})
            WHERE COALESCE(s.method, 'email') <> sf.method
            RETURN sf;
        END_OF_QUERY
        return nil if factors.empty?
        return factors.first['sf'][:ts_expire] - Time.now.to_i
    end

    post '/api/second_factor_time_left' do
        require_user!
        respond(:time_left => second_factor_time_left())
    end

    def refresh_second_factor
        factors = neo4j_query(<<~END_OF_QUERY, :sid => @used_session[:sid], :ts_expire => Time.now.to_i + tresor_second_factor_ttl())
            MATCH (sf:SecondFactor)-[:BELONGS_TO]->(s:Session {sid: $sid})
            WHERE COALESCE(s.method, 'email') <> sf.method
            SET sf.ts_expire = $ts_expire
            RETURN sf;
        END_OF_QUERY
        return factors.first['sf'][:ts_expire] - Time.now.to_i
    end

    post '/api/refresh_second_factor' do
        require_user!
        purge_stale_second_factors
        respond(:time_left => refresh_second_factor())
    end

    post '/api/delete_second_factor' do
        require_user!
        purge_stale_second_factors
        neo4j_query(<<~END_OF_QUERY, :sid => @used_session[:sid])
            MATCH (sf:SecondFactor)-[:BELONGS_TO]->(s:Session {sid: $sid})
            DETACH DELETE sf;
        END_OF_QUERY
        respond(:yay => 'sure')
    end

    post '/api/create_ad_hoc_2fa_request' do
        require_teacher!
        ts_expire = Time.now.to_i + 10 * 60
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email])
            MATCH (ahr:AdHocTwoFaRequest)-[:BELONGS_TO]->(s:Session)-[:BELONGS_TO]->(u:User {email: $email})
            DETACH DELETE ahr;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :sid => @used_session[:sid], :ts_expire => ts_expire)
            MATCH (s:Session {sid: $sid})
            CREATE (ahr:AdHocTwoFaRequest {ts_expire: $ts_expire})-[:BELONGS_TO]->(s);
        END_OF_QUERY
        respond(:yay => 'sure')
    end

    post '/api/clear_ad_hoc_2fa_request' do
        require_teacher!
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email])
            MATCH (ahr:AdHocTwoFaRequest)-[:BELONGS_TO]->(s:Session)-[:BELONGS_TO]->(u:User {email: $email})
            DETACH DELETE ahr;
        END_OF_QUERY
        respond(:yay => 'sure')
    end

    post '/api/fresh_2fa_credentials_for_user' do
        require_admin_2fa_hotline!
        data = parse_request_data(:required_keys => [:email])
        today = DateTime.now.strftime('%Y-%m-%d')
        result = neo4j_query_expect_one(<<~END_OF_QUERY, {:email => data[:email]})
            MATCH (u:User {email: $email})
            RETURN u.telephone_number, u.telephone_number_changed, u.otp_token, u.otp_token_changed;
        END_OF_QUERY
        respond({
            :has_fresh_sms => result['u.telephone_number'] && result['u.telephone_number_changed'] == today,
            :has_fresh_otp => result['u.otp_token'] && result['u.otp_token_changed'] == today
        })
    end

    post '/api/unlock_2fa_sms_now' do
        require_admin_2fa_hotline!
        data = parse_request_data(:required_keys => [:email])
        yesterday = (DateTime.now - 1).strftime('%Y-%m-%d')
        result = neo4j_query_expect_one(<<~END_OF_QUERY, {:email => data[:email], :day => yesterday})
            MATCH (u:User {email: $email})
            SET u.telephone_number_changed = $day
            RETURN u;
        END_OF_QUERY
        respond(:yay => 'sure')
    end

    post '/api/unlock_2fa_otp_now' do
        require_admin_2fa_hotline!
        data = parse_request_data(:required_keys => [:email])
        yesterday = (DateTime.now - 1).strftime('%Y-%m-%d')
        result = neo4j_query_expect_one(<<~END_OF_QUERY, {:email => data[:email], :day => yesterday})
            MATCH (u:User {email: $email})
            SET u.otp_token_changed = $day
            RETURN u;
        END_OF_QUERY
        respond(:yay => 'sure')
    end

    post '/api/allow_ad_hoc_2fa_request' do
        require_admin_2fa_hotline!
        data = parse_request_data(:required_keys => [:email])
        ts = Time.now.to_i
        neo4j_query(<<~END_OF_QUERY, {:ts => ts})
            MATCH (ahr:AdHocTwoFaRequest)-[:BELONGS_TO]->(s:Session)-[:BELONGS_TO]->(u:User)
            WHERE $ts > ahr.ts_expire
            DETACH DELETE ahr;
        END_OF_QUERY
        sid = neo4j_query_expect_one(<<~END_OF_QUERY, :email => data[:email])['s.sid']
            MATCH (ahr:AdHocTwoFaRequest)-[:BELONGS_TO]->(s:Session)-[:BELONGS_TO]->(u:User {email: $email})
            RETURN s.sid;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :email => data[:email])
            MATCH (ahr:AdHocTwoFaRequest)-[:BELONGS_TO]->(s:Session)-[:BELONGS_TO]->(u:User {email: $email})
            DETACH DELETE ahr;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :sid => sid)
            MATCH (sf:SecondFactor)-[:BELONGS_TO]->(s:Session {sid: $sid})
            DETACH DELETE sf;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, :sid => sid, :method => 'ad-hoc', :ts_expire => Time.now.to_i + tresor_second_factor_ttl())
            MATCH (s:Session {sid: $sid})
            CREATE (sf:SecondFactor {method: $method, ts_expire: $ts_expire})-[:BELONGS_TO]->(s)
        END_OF_QUERY
    end

end
