# The setup page of a school mailbox, /postfach/<token> (see MailProfile):
# reached by the QR code next to the mailbox in the E-Mail-Brief, without a
# login. It shows the access data of exactly that mailbox – what the letter
# shows – and gives Apple devices a profile with everything filled in. The
# mailboxes: every student's and their parents' (eltern.…).
class Main < Sinatra::Base
    # unknown tokens per address and hour before it is refused
    MAIL_SETUP_MISSES_PER_HOUR = 20
    @@mail_setup_misses = {}
    @@mail_setup_mutex = Mutex.new

    def self.mail_setup_token(address)
        MailProfile.token(EMAIL_PASSWORD_SALT, address)
    end

    def self.mail_setup_url(address)
        "#{WEB_ROOT}/postfach/#{mail_setup_token(address)}"
    end

    # token => address of every mailbox of the E-Mail-Briefe, made again
    # when the users are read again
    def mail_setup_mailbox(token)
        return nil unless token.to_s =~ MailProfile::TOKEN
        @@mail_setup_mutex.synchronize do
            unless @@mail_setup_index && @@mail_setup_index[:for].equal?(@@user_info)
                index = {}
                @@user_info.each do |email, info|
                    next unless Main.user_has_role(email, :schueler)
                    [email, "eltern.#{email}"].each { |address| index[Main.mail_setup_token(address)] = address }
                end
                @@mail_setup_index = { :for => @@user_info, :tokens => index }
            end
            @@mail_setup_index[:tokens][token]
        end
    end
    @@mail_setup_index = nil

    # Unknown tokens per address in the last hour; true if this was one too
    # many. A valid token always works: many share one address (the school's
    # network), one of them trying codes must not lock out the others – and
    # with 128 bits guessing is hopeless anyway; this only answers »too many
    # attempts« instead of »not found« to someone who keeps trying.
    def mail_setup_too_many_misses?
        ip = request.ip.to_s
        now = Time.now.to_i
        @@mail_setup_mutex.synchronize do
            @@mail_setup_misses.delete_if { |_, times| times.reject! { |t| t < now - 3600 }; times.empty? }
            times = (@@mail_setup_misses[ip] ||= [])
            times << now
            times.size > MAIL_SETUP_MISSES_PER_HOUR
        end
    end

    # The first line of postfach.html: the mailbox of the token, or 404.
    # Never cached, never passed on as referrer, not for search engines –
    # the page shows a password.
    def this_is_a_mail_setup_page
        response.headers['Cache-Control'] = 'no-store'
        response.headers['Referrer-Policy'] = 'no-referrer'
        response.headers['X-Robots-Tag'] = 'noindex, nofollow'
        token = request.path.split('/')[2].to_s
        address = mail_setup_mailbox(token)
        unless address
            halt 429, 'Zu viele Versuche. Bitte versuche es später noch einmal.' if mail_setup_too_many_misses?
            halt 404
        end
        @mail_setup = { :token => token, :address => address, :password => Main.gen_password_for_email(address),
                        :parents => address.start_with?('eltern.') }
        ''
    end

    def mail_setup_profile_settings
        { :school => SCHUL_NAME, :domain => SCHUL_MAIL_DOMAIN,
          :imap_host => SCHUL_MAIL_LOGIN_IMAP_HOST, :smtp_host => SCHUL_MAIL_LOGIN_SMTP_HOST }
    end

    get %r{/postfach/([0-9a-f]{32})/Schul-Postfach\.mobileconfig} do |token|
        address = mail_setup_mailbox(token)
        unless address
            halt 429 if mail_setup_too_many_misses?
            halt 404
        end
        response.headers['Cache-Control'] = 'no-store'
        response.headers['Referrer-Policy'] = 'no-referrer'
        response.headers['X-Robots-Tag'] = 'noindex, nofollow'
        profile = MailProfile.mobileconfig(mail_setup_profile_settings, address, Main.gen_password_for_email(address))
        # (not under /api: the after filter doesn't set the body here)
        content_type 'application/x-apple-aspen-config'
        attachment 'Schul-Postfach.mobileconfig'
        profile
    end
end
