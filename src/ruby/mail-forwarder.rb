#!/usr/bin/env ruby

require 'mail'
require 'yaml'
require 'net/imap'
require './main.rb'
require './mail_forwarding.rb'

MAIL_FORWARDER_SLEEP = DEVELOPMENT ? 10 : 60
MAIL_FORWARD_BATCH_SIZE = 30
# at most this long for one pass over the inbox (seconds)
IMAP_PASS_TIMEOUT = 600

Mail.defaults do
    # delivery_method :logger
    delivery_method :smtp, {
        :address => SMTP_SERVER,
        :port => 587,
        :domain => SMTP_DOMAIN,
        :user_name => SMTP_USER,
        :password => SMTP_PASSWORD,
        :authentication => 'login',
        :enable_starttls_auto => true
    }
end

class Script
    def initialize
#         @shutdown = false
#         Signal.trap("TERM") do
#             STDERR.puts "Caught SIGTERM"
#             @shutdown = true
#         end
        @@schueler_for_klasse = Main.class_variable_get(:@@schueler_for_klasse)
        @@klassen_order = Main.class_variable_get(:@@klassen_order)
        @@teachers_for_klasse = Main.class_variable_get(:@@teachers_for_klasse)
        @@shorthands = Main.class_variable_get(:@@shorthands)
        @@user_info = Main.class_variable_get(:@@user_info)
        @@users_for_role = Main.class_variable_get(:@@users_for_role)
        @@mailing_lists = nil
        @@mailing_list_mtime = 0
        begin
            imap = Net::IMAP.new(SCHUL_MAIL_LOGIN_IMAP_HOST)
        rescue
            STDERR.puts "Unable to resolve #{SCHUL_MAIL_LOGIN_IMAP_HOST}, exiting..."
            exit(1)
        end
        STDERR.puts "Mail forwarder ready with #{fresh_mailing_list().size} mailing lists at #{MAILING_LIST_EMAIL}!"
    end

    def fresh_mailing_list()
        refresh = false
        path = '/internal/mailing_lists.yaml'
        if @@mailing_lists.nil?
            refresh = true
        elsif File.mtime(path) > @@mailing_list_mtime
            refresh = true
        end
        if refresh
            STDERR.puts "Re-reading mailing lists from disk..."
            @@mailing_list = YAML.load(File.read(path), aliases: true)
            @@mailing_list_mtime = File.mtime(path)
        end
        @@mailing_list
    end

    # [full_senders, ev_klassen] for MailForwarding.check_sender: who may use
    # every list, and the parent representatives with their classes
    def sender_permissions()
        full = Set.new(@@users_for_role[:can_use_mailing_lists])
        path = '/app/mail-forwarder-emails.txt'
        if File.exist?(path)
            File.open(path) do |f|
                f.each do |line|
                    line.strip!
                    next if line[0] == '#' || line.empty?
                    full << line
                end
            end
        end
        ev_klassen = {}
        $neo4j.neo4j_query("MATCH (u:User {ev: true}) RETURN u.email;").each do |row|
            klasse = (@@user_info[row['u.email']] || {})[:klasse]
            next unless klasse
            (ev_klassen["eltern.#{row['u.email']}".downcase] ||= []) << klasse
        end
        @@klassen_order.each do |klasse|
            (ev_klassen["ev.#{klasse}@#{SCHUL_MAIL_DOMAIN}".downcase] ||= []) << klasse
        end
        [Set.new(full.map(&:downcase)), ev_klassen]
    end

    # Sends one stored mail to its pending recipients (one pass; temporary
    # errors are retried in later passes, see MailForwarding.deliver_pending).
    def forward_stored_mail(path)
        dir = File.dirname(path)
        raw = File.read(File.join(dir, 'mail'))
        original = Mail.read_from_string(raw)
        original_sender = original[:from].formatted.first
        from_address = Mail::Address.new(original.from.first).address
        from_address_suffix_with_at = '@' + from_address.split('@').last
        # mails from our own domains keep their sender, others are sent as SMTP_USER
        own_domain = MAILING_LIST_FORWARDER_ACCOUNTS.include?(from_address_suffix_with_at)
        smtp_settings = MAILING_LIST_FORWARDER_ACCOUNTS[own_domain ? from_address_suffix_with_at : 'default']
        state = YAML::load(File.read(path))
        save = lambda do |st|
            tmp = "#{path}.tmp"
            File.write(tmp, st.to_yaml)
            File.rename(tmp, path)
        end
        log = lambda { |message| STDERR.puts "[#{Time.now.strftime('%Y-%m-%d %H:%M')}] #{message}" }
        # the block's result is the mail server's reply, kept per recipient
        # in recipients.yaml (see mail-forward-report.rb)
        result = MailForwarding.deliver_pending(state, on_progress: save, log: log) do |recipient|
            if DEVELOPMENT && !(VERTEILER_DEVELOPMENT_EMAILS.include?(recipient))
                STDERR.puts "(skipping mail forwarding because we're in development mode)"
                nil
            else
                copy = MailForwarding.copy_for(raw, recipient, own_domain: own_domain, sender_for_foreign: SMTP_USER)
                copy.delivery_method :smtp, MailForwarding.smtp_settings(smtp_settings)
                reply = deliver_with_development_guard!(copy)
                sleep 0.1
                reply
            end
        end
        case result
        when :done
            log.call("Forwarded #{File.basename(dir)} \"#{original.subject}\": #{state[:sent].size} sent, #{state[:failed].size} refused")
            FileUtils::mv(path, path + '.archived')
        when :retry_later
            log.call("Forwarding \"#{original.subject}\" paused, #{state[:pending].size} recipients left, next try at #{Time.at(state[:retry_at]).strftime('%H:%M')}")
        when :gave_up
            log.call("Giving up on \"#{original.subject}\": #{state[:pending].size} recipients left")
            notify_forwarding_failed(original, original_sender, state, raw.bytesize)
            FileUtils::mv(path, path + '.failed')
        end
    end

    # The sender learns that not everyone got the mail, and who did not
    # (MailForwarding.failure_notice) – to send it to them directly.
    def notify_forwarding_failed(original, original_sender, state, size)
        notice_subject, body = MailForwarding.failure_notice(original, state, list_domain: MAILING_LIST_EMAIL.split('@').last,
                                                             size: size, contact: WEBSITE_MAINTAINER_EMAIL)
        deliver_mail(body) do
            to original_sender
            cc WEBSITE_MAINTAINER_EMAIL
            bcc SMTP_FROM
            from SMTP_FROM
            subject notice_subject
        end
    end

    def run
        bounce_log = lambda { |message| STDERR.puts "[#{Time.now.strftime('%Y-%m-%d %H:%M')}] #{message}" }
        t1 = Thread.new do
            # First thread: check for new mails
            # - if /mails/<message-id> does not exist:
            #   - write mail to /mails/<message-id>/mail
            #   - write recipients to /mails/<message-id>/recipients.yaml
            #     - pending: [...]
            #     - sent: []
            # - delete mail from Inbox
            loop do
                # a hanging IMAP connection must not stop receiving for hours: after the
                # time limit the thread fails, the process ends and Docker restarts it
                Timeout.timeout(IMAP_PASS_TIMEOUT) do
                    imap = Net::IMAP.new(SCHUL_MAIL_LOGIN_IMAP_HOST, :ssl => true)
                    imap.authenticate('PLAIN', MAILING_LIST_EMAIL, MAILING_LIST_PASSWORD)
                    imap.select('INBOX')
                    imap.search(['NOT', 'DELETED']).each do |mid|
                        body = imap.fetch(mid, 'RFC822')[0].attr['RFC822']
                        mail = Mail.read_from_string(body)
                        from_address = Mail::Address.new(mail.from.first).address
                        from_address_suffix_with_at = '@' + from_address.split('@').last
                        mail_body = mail.body
                        mail_subject = mail.subject
                        message_id = mail.message_id
                        storage_path = MailForwarding.storage_dir(message_id, body)
                        mail_path = File.join(storage_path, 'mail')
                        recipients_path = File.join(storage_path, 'recipients.yaml')
                        # handled = completely processed (marker written last): after a crash
                        # in between, the mail is processed again instead of being lost
                        unless MailForwarding.handled?(storage_path)
                            FileUtils.mkpath(storage_path)
                            File.open(mail_path, 'w') do |f|
                                f.puts body
                            end
                            # which lists the mail goes to, and may this sender use each of them?
                            lists = fresh_mailing_list()
                            list_suffix = MAILING_LIST_EMAIL.split('@').last.downcase
                            addressed = ((mail.to || []) + (mail.cc || []) + (mail.bcc || [])).map(&:downcase).uniq.select do |m|
                                m.split('@').last == list_suffix && m != MAILING_LIST_EMAIL.downcase && lists.include?(m)
                            end
                            full_senders, ev_klassen = sender_permissions()
                            decision, refused_lists = MailForwarding.check_sender(from_address, addressed, full_senders: full_senders,
                                                                                  ev_klassen: ev_klassen, lists: lists, domain: list_suffix)
                            if decision == :refused
                                STDERR.puts "[#{Time.now.strftime('%Y-%m-%d %H:%M')}] Bouncing mail back to sender #{mail.from[0]} (#{refused_lists.size} list(s) not allowed): #{mail.subject}"
                                MailForwarding.deliver_bounce(log: bounce_log) do
                                    deliver_mail do |m2|
                                        m2.reply_to = "#{MAIL_SUPPORT_NAME} <#{MAIL_SUPPORT_EMAIL}>"
                                        m2.to = ["#{mail.from[0]}"]
                                        m2.from = [SMTP_FROM]
                                        m2.cc = []
                                        m2.bcc = []
                                        m2.subject = "[Nicht zustellbar: Verteiler nicht freigeschaltet] #{mail.subject}"
                                        m2.body = "Sie haben versucht, eine E-Mail an Verteiler zu schicken, für die Ihre Absender-Adresse nicht freigeschaltet ist:\r\n\r\n#{refused_lists.join("\r\n")}\r\n\r\nDie E-Mail wurde an niemanden verschickt.\r\n\r\nElternvertreter:innen können die Verteiler ihrer Klasse (Eltern, Schüler:innen, Lehrkräfte) und den Verteiler aller Elternvertreter:innen verwenden, Projektleitungen die Verteiler ihres Projekts. Bei Fragen schreiben Sie bitte an #{MAIL_SUPPORT_EMAIL}.\r\n\r\n"
                                    end
                                end
                                imap.copy(mid, 'Bounced')
                            elsif decision == :unknown_sender
                                STDERR.puts "[#{Time.now.strftime('%Y-%m-%d %H:%M')}] Bouncing mail back to invalid sender #{mail.from[0]}: #{mail.subject}"
                                MailForwarding.deliver_bounce(log: bounce_log) do
                                    deliver_mail do |m2|
                                        m2.reply_to = "#{MAIL_SUPPORT_NAME} <#{MAIL_SUPPORT_EMAIL}>"
                                        m2.to = ["#{mail.from[0]}"]
                                        m2.from = [SMTP_FROM]
                                        m2.cc = []
                                        m2.bcc = []
                                        m2.subject = "[Nicht zustellbar: Ungültige Absender-Adresse] #{mail.subject}"
                                        m2.body = "Sie haben versucht, eine E-Mail an den Verteiler zu schicken,  allerdings ist Ihre Absender-Adresse nicht für den Versand an Verteileradressen freigeschaltet.\r\n\r\nBitte verwenden Sie Ihre schulische E-Mail-Adresse oder schreiben Sie eine E-Mail an #{MAIL_SUPPORT_EMAIL}, um sich für den Versand freischalten zu lassen.\r\n\r\n"
                                    end
                                end
                                imap.copy(mid, 'Bounced')
                            elsif MailForwarding.too_large?(body)
                                # a link instead of a large attachment (MailForwarding::MAX_MAIL_BYTES)
                                STDERR.puts "[#{Time.now.strftime('%Y-%m-%d %H:%M')}] Too large (#{(body.bytesize / 1_048_576.0).round} MB), not forwarded, answering sender #{from_address}: #{mail.subject}"
                                MailForwarding.deliver_bounce(log: bounce_log) do
                                    deliver_with_development_guard!(MailForwarding.too_large_reply(mail, size: body.bytesize, lists: addressed,
                                        from: SMTP_FROM, reply_to: "#{MAIL_SUPPORT_NAME} <#{MAIL_SUPPORT_EMAIL}>"))
                                end
                                imap.copy(mid, 'Bounced')
                            else
                                all_recipients = Set.new
                                recipients = ((mail.to || []) + (mail.cc || []) + (mail.bcc || []))
                                mailing_list_email_suffix = MAILING_LIST_EMAIL.split('@').last
                                non_existing_mailing_list_addresses = Set.new()
                                existing_mailing_list_addresses = Set.new()
                                relocated_mailing_list_addresses = Set.new()
                                recipients.each do |m|
                                    suffix = m.downcase.split('@').last
                                    if suffix == mailing_list_email_suffix
                                        if m.downcase != MAILING_LIST_EMAIL.downcase
                                            if fresh_mailing_list().include?(m.downcase)
                                                all_recipients |= Set.new(fresh_mailing_list()[m.downcase][:recipients])
                                                existing_mailing_list_addresses << m.downcase
                                            else
                                                non_existing_mailing_list_addresses << m.downcase
                                            end
                                        end
                                    else
                                        # if suffix == mailing_list_email_suffix.split('.').map.with_index { |x, i| i == 0 ? 'mail' : x }.join('.')
                                        #     relocated_mailing_list_addresses << m.split('@').first + '@' + mailing_list_email_suffix
                                        # end
                                    end
                                end
                                unless all_recipients.empty?
                                    data = {:pending => all_recipients.to_a.sort, :sent => []}
                                    MailForwarding.write_atomically(recipients_path, data.to_yaml)
                                    STDERR.puts "[#{Time.now.strftime('%Y-%m-%d %H:%M')}] Received #{File.basename(storage_path)} from #{from_address} to #{existing_mailing_list_addresses.to_a.sort.join(', ')}: \"#{mail_subject}\" for #{all_recipients.size} recipients"
                                    imap.copy(mid, 'Forwarded')
                                end
                                if all_recipients.empty? || (!non_existing_mailing_list_addresses.empty?) || (!relocated_mailing_list_addresses.empty?)
                                    STDERR.puts "[#{Time.now.strftime('%Y-%m-%d %H:%M')}] Bouncing mail back to sender #{mail.from[0]}: #{mail.subject}"
                                    MailForwarding.prepare_bounce(mail, from: SMTP_FROM, reply_to: "#{MAIL_SUPPORT_NAME} <#{MAIL_SUPPORT_EMAIL}>")
                                    if non_existing_mailing_list_addresses.empty? && relocated_mailing_list_addresses.empty?
                                        mail.subject = "[Nicht zustellbar: Keine Empfänger] #{mail.subject}"
                                    else
                                        mail.subject = "[Nicht zustellbar: Ungültige Verteiler-Adresse] #{mail.subject}"
                                    end
                                    mail.body = StringIO.open do |io|
                                        io.puts "Sie haben versucht, eine E-Mail an den Verteiler zu senden.\r\n\r\n"
                                        unless existing_mailing_list_addresses.empty?
                                            io.puts "Die E-Mail wurde an folgende Verteiler ausgeliefert:\r\n\r\n"
                                            io.puts existing_mailing_list_addresses.to_a.sort.join("\r\n")
                                            io.puts "\r\n"
                                        end
                                        unless non_existing_mailing_list_addresses.empty?
                                            io.puts "Die E-Mail wurde an folgende Verteiler nicht ausgeliefert, da diese Verteiler nicht existieren:\r\n\r\n"
                                            io.puts non_existing_mailing_list_addresses.to_a.sort.join("\r\n")
                                            io.puts "\r\n"
                                        end
                                        unless relocated_mailing_list_addresses.empty?
                                            io.puts "Bitte beachten Sie, dass sich alle Verteileradressen geändert haben. Statt @#{MAILING_LIST_DOMAIN.split('.').map.with_index { |x, i| i == 0 ? 'mail' : x }.join('.')} verwenden Sie nun bitte immer @#{MAILING_LIST_DOMAIN}. Die neue Verteileradresse lautet also:\r\n\r\n"
                                            io.puts relocated_mailing_list_addresses.to_a.sort.join("\r\n")
                                            io.puts "\r\n"
                                        end
                                        if all_recipients.empty?
                                            io.puts "Die E-Mail wurde an niemanden weitergeleitet."
                                            io.puts "\r\n"
                                        end
                                        io.string
                                    end
                                    MailForwarding.deliver_bounce(log: bounce_log) do
                                        deliver_with_development_guard!(mail)
                                    end
                                    imap.copy(mid, 'Bounced')
                                end
                            end
                            MailForwarding.mark_handled(storage_path)
                        end
                        imap.store(mid, '+FLAGS', [:Deleted])
                    end
                    imap.expunge
                    imap.logout
                    imap.disconnect
                end
                sleep MAIL_FORWARDER_SLEEP
            end
        end
        t2 = Thread.new do
            # Second thread: send stored mails (/mails/<id>/recipients.yaml) to their
            # recipients, see forward_stored_mail and mail_forwarding.rb
            loop do
                Dir["/mails/*/recipients.yaml"].each do |path|
                    begin
                        forward_stored_mail(path)
                    rescue StandardError => e
                        # one broken mail must neither stop the others nor this thread
                        STDERR.puts "[#{Time.now.strftime('%Y-%m-%d %H:%M')}] Forwarding #{File.dirname(path)} failed: #{e.class}: #{e}"
                        STDERR.puts e.backtrace.first(8)
                        FileUtils::mv(path, path + '.failed') if File.exist?(path)
                    end
                end
                sleep MAIL_FORWARDER_SLEEP
            end
        end
        # If a thread dies anyway, end the whole process (Docker restarts it) –
        # before, a dead sending thread went unnoticed while new mails kept
        # being received and nothing was sent.
        t1.abort_on_exception = true
        t2.abort_on_exception = true
        ServiceStatus.watch('receive', t1)
        ServiceStatus.watch('send', t2)
        t1.join
        t2.join
    end
end

script = Script.new
script.run
