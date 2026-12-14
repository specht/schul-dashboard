require 'mail'
require 'net/smtp'
require 'socket'
require 'timeout'
require 'openssl'
require 'digest'
require 'yaml'
require 'stringio'
require 'date'

# Sending part of the mail forwarder (mail-forwarder.rb): a mail to a mailing
# list address is stored once and then sent to every member separately.
#
# - copy_for: the copy for one member keeps the original intact (multipart,
#   attachments). Mails from outside the school's domains get our own sender
#   address (the provider would refuse foreign senders), the original sender
#   becomes Reply-To.
# - deliver_pending: sends to the pending members of one stored mail. A
#   member's address that is refused permanently is skipped; temporary errors
#   (provider busy or limiting, timeouts, lost connections) stop this pass and
#   the rest is retried later, with growing pauses, until MAX_ATTEMPTS.
#   Every address gets an entry in the state's :log – when, and the mail
#   server's reply (with the ID its support can trace) or the error.
# - report: what happened to the list mails, for questions like »family X
#   did not get the mail from Sunday« (mail-forward-report.rb).
module MailForwarding
    MAX_ATTEMPTS = 8
    # pause after the n-th failed attempt: 2, 4, 8 … minutes, at most 60
    def self.retry_pause(attempts)
        [2**attempts, 60].min * 60
    end

    TEMPORARY_ERRORS = [
        Net::SMTPServerBusy, Net::SMTPUnknownError, Net::OpenTimeout, Net::ReadTimeout,
        Timeout::Error, EOFError, IOError, SocketError, SystemCallError, OpenSSL::SSL::SSLError,
    ].freeze
    # only this address is refused (5xx) – the others can still be sent
    RECIPIENT_ERRORS = [Net::SMTPFatalError, Net::SMTPSyntaxError].freeze

    # headers of the original transport that are wrong for a copy we send ourselves
    TRANSPORT_HEADERS = %w(DKIM-Signature ARC-Seal ARC-Message-Signature ARC-Authentication-Results
                           Authentication-Results Return-Path Sender Delivered-To X-Original-To).freeze

    # Directory for a received mail: named after its Message-ID (hashed – IDs
    # may contain '/' or be missing; then the content decides).
    def self.storage_dir(message_id, raw, base = '/mails')
        key = message_id.to_s.empty? ? "content:#{Digest::SHA1.hexdigest(raw.to_s)}" : "id:#{message_id}"
        File.join(base, Digest::SHA1.hexdigest(key))
    end

    HANDLED_MARKER = 'handled'

    # A received mail counts as handled once it is completely processed: the
    # marker is written last; mails from before the marker existed have a
    # recipients.yaml in some state (pending, .archived, .failed).
    def self.handled?(dir)
        return true if File.exist?(File.join(dir, HANDLED_MARKER))
        # a leftover .tmp is an interrupted write, not a stored state
        Dir[File.join(dir, 'recipients.yaml*')].any? { |path| !path.end_with?('.tmp') }
    end

    def self.mark_handled(dir)
        File.write(File.join(dir, HANDLED_MARKER), Time.now.to_i.to_s)
    end

    def self.write_atomically(path, content)
        tmp = "#{path}.tmp"
        File.write(tmp, content)
        File.rename(tmp, path)
    end

    def self.copy_for(raw, recipient, own_domain:, sender_for_foreign: nil)
        mail = Mail.read_from_string(raw)
        original_from = mail[:from].formatted.first
        mail.to = recipient
        mail.cc = []
        mail.bcc = []
        mail.reply_to = original_from
        TRANSPORT_HEADERS.each do |name|
            mail.header[name] = nil while mail.header[name]
        end
        mail.from = sender_for_foreign unless own_domain
        mail
    end

    # Turns a received mail into a bounce to its sender, sent by us: without
    # the transport headers, the envelope sender (MAIL FROM) is our address.
    # Otherwise the mail gem takes the original Return-Path as the envelope
    # sender and the provider refuses it – which once crashed the forwarder
    # in a loop on the same mail.
    def self.prepare_bounce(mail, from:, reply_to:)
        mail.to = [mail.from.first]
        mail.from = [from]
        mail.reply_to = reply_to
        mail.cc = []
        mail.bcc = []
        TRANSPORT_HEADERS.each do |name|
            mail.header[name] = nil while mail.header[name]
        end
        # only the address: SMTP_FROM has a display name, MAIL FROM must not
        mail.smtp_envelope_from = Mail::Address.new(from).address
        mail
    end

    # Who may send to which mailing list. Lists are checked one by one:
    # - full_senders (role can_use_mailing_lists, mail-forwarder-emails.txt):
    #   every list
    # - ev_klassen {sender => [klasse, …]}, parent representatives (their
    #   eltern.<child> address, the class's ev.<klasse>@ address): the lists
    #   of their own class (parents, students, teachers) and all parent
    #   representatives (ev@)
    # - extra_allowed_users of a list (e.g. the organisers of a project): that
    #   list
    # lists: the mailing lists ({address => {:recipients, :extra_allowed_users}}),
    # list_addresses: the existing lists the mail is addressed to.
    # Returns [:ok, []], [:unknown_sender, []] (may use no list at all) or
    # [:refused, [list addresses the sender may not use]].
    def self.check_sender(sender, list_addresses, full_senders:, ev_klassen:, lists:, domain:)
        sender = sender.to_s.downcase
        return [:ok, []] if full_senders.include?(sender)
        klassen = (ev_klassen[sender] || []).map { |k| k.to_s.downcase }
        extra = lambda do |address|
            ((lists[address] || {})[:extra_allowed_users] || []).any? { |x| x.to_s.downcase == sender }
        end
        known = !klassen.empty? || lists.keys.any? { |address| extra.call(address) }
        return [:unknown_sender, []] unless known
        domain = domain.downcase
        own = klassen.flat_map { |k| %w(eltern klasse lehrer).map { |x| "#{x}.#{k}@#{domain}" } }
        own << "ev@#{domain}" unless klassen.empty?
        refused = list_addresses.map(&:downcase).reject { |address| own.include?(address) || extra.call(address) }
        refused.empty? ? [:ok, []] : [:refused, refused.sort]
    end

    # A bounce that is refused (5xx) must not stop the receiving: log it and
    # go on with the next mail. Temporary errors still end the pass (the
    # mail is tried again).
    def self.deliver_bounce(log: nil)
        yield
        true
    rescue *RECIPIENT_ERRORS => e
        log&.call("Bounce refused: #{e.class}: #{e.message.to_s.lines.first.to_s.strip}")
        false
    end

    # SMTP settings for sending the copies: the server checks a mail before it
    # confirms it, which takes long for large attachments – the mail gem's
    # default of 5 seconds made a 35 MB mail time out at every try. Timeouts
    # given in the settings (credentials.rb) win; the server's reply is
    # returned (kept per recipient).
    def self.smtp_settings(base)
        {:open_timeout => 30, :read_timeout => 180}.merge(base).merge(:return_response => true)
    end

    # The mail to the sender when not everyone got a list mail (after
    # MAX_ATTEMPTS): which list, how many got it, and the addresses that did
    # not, so the mail can go to them directly. Returns [subject, body].
    def self.failure_notice(original, state, list_domain:, size: nil, contact: nil)
        missing = (state[:pending] || []) + (state[:failed] || [])
        total = missing.size + (state[:sent] || []).size
        lists = ((original.to || []) + (original.cc || [])).map(&:downcase).select { |a| a.end_with?("@#{list_domain.downcase}") }
        date = (original.date.to_time rescue nil)
        what = "»#{original.subject}«"
        what += " vom #{date.strftime('%d.%m.%Y, %H:%M')} Uhr" if date
        what += " an #{lists.join(', ')}" unless lists.empty?
        body = StringIO.open do |io|
            io.puts "Hallo!\r\n\r\n"
            io.puts "Die E-Mail #{what} konnte nicht an alle weitergeleitet werden: #{(state[:sent] || []).size} von #{total} haben sie erhalten, diese #{missing.size} nicht:\r\n\r\n"
            missing.each { |address| io.puts "#{address}\r\n" }
            io.puts "\r\n"
            if size && size > 10_000_000
                io.puts "Die E-Mail ist mit #{(size / 1_048_576.0).round} MB sehr groß, das kann der Grund sein. Große Dateien kommen als Link (z. B. aus der Nextcloud) sicherer an.\r\n\r\n"
            end
            advice = 'Wir haben es mehrfach versucht. Bitte schicken Sie die E-Mail direkt an die Adressen oben (nicht noch einmal an den Verteiler, sonst bekommen sie die anderen doppelt).'
            advice += " Bei Fragen schreiben Sie bitte an #{contact}." if contact
            io.puts "#{advice}\r\n\r\n"
            io.puts "Vielen Dank für Ihr Verständnis!\r\n"
            io.string
        end
        ["E-Mail-Weiterleitung fehlgeschlagen: #{original.subject}", body]
    end

    # Mails above this size (as received, attachments included) are not
    # forwarded; the sender is asked to send a link instead (too_large_reply).
    MAX_MAIL_BYTES = 20 * 1024 * 1024

    def self.too_large?(raw)
        raw.to_s.bytesize > MAX_MAIL_BYTES
    end

    # The answer to a mail that is too large: sent by us, to the sender,
    # without the original (it would carry the large attachment back).
    def self.too_large_reply(original, size:, lists:, from:, reply_to:)
        mb = (size / 1_048_576.0).round
        max_mb = MAX_MAIL_BYTES / 1_048_576
        text = "Hallo!\r\n\r\n" \
               "Ihre E-Mail an #{lists.empty? ? 'den Verteiler' : lists.join(', ')} ist mit #{mb} MB zu groß für den Verteiler " \
               "(höchstens #{max_mb} MB). Die E-Mail wurde an niemanden verschickt.\r\n\r\n" \
               "Bitte legen Sie die Dateien in die Nextcloud (oder einen anderen Cloud-Speicher), teilen Sie sie dort als Link " \
               "und schicken Sie nur den Link an den Verteiler. So kommt die E-Mail sicher bei allen an, und niemandes Postfach läuft voll.\r\n\r\n" \
               "Vielen Dank!\r\n"
        mail = Mail.new
        mail.charset = 'UTF-8'
        mail.to = [original.from.first]
        mail.from = [from]
        mail.reply_to = reply_to
        mail.subject = "[Nicht zustellbar: E-Mail zu groß] #{original.subject}"
        mail.body = text
        # only the address: the sender may come with a display name
        mail.smtp_envelope_from = Mail::Address.new(from).address
        mail
    end

    def self.one_line(text)
        text.to_s.strip.gsub(/\s*\n\s*/, ' ')[0, 300]
    end

    # state: {:pending => [...], :sent => [...], :failed => [...], :attempts => n,
    #         :retry_at => unix time, :log => [{:ts, :to, :result, :reply}]}
    # (recipients.yaml). Yields each pending recipient to the block, which
    # sends the mail and returns the server's reply (a String or something
    # with #string, e.g. Net::SMTP::Response) if it has one; after every
    # recipient the block given as on_progress may write the state to disk.
    # Returns :done, :retry_later, :gave_up or :not_yet (pause still running).
    def self.deliver_pending(state, now: Time.now.to_i, on_progress: nil, log: nil)
        state[:sent] ||= []
        state[:failed] ||= []
        state[:attempts] ||= 0
        state[:log] ||= []
        return :not_yet if state[:retry_at] && now < state[:retry_at]
        note = lambda do |recipient, result, reply|
            reply = reply.string if reply.respond_to?(:string)
            reply = nil unless reply.is_a?(String) && !reply.strip.empty?
            state[:log] << {:ts => Time.now.to_i, :to => recipient, :result => result, :reply => reply && one_line(reply)}
        end
        until state[:pending].empty?
            recipient = state[:pending].first
            begin
                reply = yield recipient
                state[:pending].shift
                state[:sent] << recipient
                note.call(recipient, 'sent', reply)
            rescue *RECIPIENT_ERRORS => e
                log&.call("Refused for #{recipient}: #{e.class}: #{e.message.to_s.strip}")
                state[:pending].shift
                state[:failed] << recipient
                note.call(recipient, 'refused', "#{e.class}: #{e.message}")
            rescue *TEMPORARY_ERRORS => e
                state[:attempts] += 1
                note.call(recipient, 'retry', "#{e.class}: #{e.message}")
                log&.call("Temporary error (attempt #{state[:attempts]}): #{e.class}: #{e.message.to_s.strip}")
                return :gave_up if state[:attempts] >= MAX_ATTEMPTS
                state[:retry_at] = now + retry_pause(state[:attempts])
                on_progress&.call(state)
                return :retry_later
            end
            on_progress&.call(state)
        end
        state.delete(:retry_at)
        :done
    end

    # The stored list mails (base: /mails), oldest first, each with sender,
    # lists, subject, counts and state; with to: (part of an address) only the
    # mails to a matching address, with what happened to it (:matches); with
    # list: only the mails to a matching list. Lists: the addresses in To and
    # Cc on list_domain (all of them without it).
    def self.report(base = '/mails', since: nil, to: nil, list: nil, list_domain: nil)
        to = to.to_s.downcase
        list = list.to_s.downcase
        rows = []
        Dir[File.join(base, '*', 'mail')].each do |path|
            dir = File.dirname(path)
            state_path = Dir[File.join(dir, 'recipients.yaml*')].reject { |x| x.end_with?('.tmp') }.first
            next unless state_path
            state = YAML.safe_load(File.read(state_path), permitted_classes: [Symbol]) || {}
            mail = Mail.read_from_string(File.read(path))
            date = (mail.date.to_time rescue File.mtime(path))
            next if since && date < since.to_time
            lists = ((mail.to || []) + (mail.cc || [])).map(&:downcase)
            lists = lists.select { |a| a.end_with?("@#{list_domain.downcase}") } if list_domain
            next if !list.empty? && lists.none? { |a| a.include?(list) }
            row = {
                :dir => File.basename(dir), :date => date, :from => (Mail::Address.new(mail.from.first).address rescue nil),
                :lists => lists, :subject => mail.subject.to_s,
                :sent => (state[:sent] || []).size, :failed => (state[:failed] || []).size, :pending => (state[:pending] || []).size,
                :state => File.basename(state_path).sub('recipients.yaml', '').sub('.', '').then { |x| x.empty? ? 'pending' : x },
            }
            unless to.empty?
                found = {}
                [[:sent, 'sent'], [:failed, 'refused'], [:pending, 'pending']].each do |key, result|
                    (state[key] || []).each { |a| found[a] = {:to => a, :result => result, :reply => nil, :ts => nil} if a.downcase.include?(to) }
                end
                (state[:log] || []).each do |entry|
                    next unless found[entry[:to]]
                    found[entry[:to]] = found[entry[:to]].merge(:reply => entry[:reply], :ts => entry[:ts])
                end
                next if found.empty?
                row[:matches] = found.values
            end
            rows << row
        end
        rows.sort_by { |r| r[:date] }
    end
end
