require_relative 'test_helper'
require_app 'mail_forwarding'
require 'tmpdir'

class MailForwardingTest < Minitest::Test
    # an HTML mail with a PDF attachment from outside the school, sent to a list
    def external_mail
        mail = Mail.new do
            from 'Eva Extern <eva@example.org>'
            to 'eltern.5a@verteiler.example.com'
            subject 'Ausflug'
            text_part { body 'Hallo zusammen' }
            html_part do
                content_type 'text/html; charset=UTF-8'
                body '<p>Hallo <b>zusammen</b></p>'
            end
            add_file filename: 'plan.pdf', content: "%PDF-1.4 test"
        end
        mail.header['DKIM-Signature'] = 'v=1; d=example.org; b=abc'
        mail.to_s
    end

    def test_copy_keeps_multipart_and_attachments
        copy = MailForwarding.copy_for(external_mail, 'max@example.com', own_domain: false,
                                       sender_for_foreign: 'verteiler@example.com')
        assert copy.multipart?
        assert_equal ['plan.pdf'], copy.attachments.map(&:filename)
        assert_includes copy.html_part.decoded, '<b>zusammen</b>'
        assert_equal ['max@example.com'], copy.to
        assert_equal ['verteiler@example.com'], copy.from
        assert_equal ['eva@example.org'], copy.reply_to
        assert_nil copy.header['DKIM-Signature']
        assert_empty copy.cc.to_a
    end

    # a mail to a list only in Bcc (no To/Cc), as received: bounced to the
    # sender, sent from our address – also in the SMTP envelope
    def test_bounce_is_sent_from_our_address
        raw = "Return-Path: <kim@schueler.example.com>\r\nSender: kim@schueler.example.com\r\n" \
              "DKIM-Signature: v=1; b=abc\r\nFrom: Kim <kim@schueler.example.com>\r\nSubject: Frage\r\n\r\nHallo"
        # SMTP_FROM comes with a display name
        bounce = MailForwarding.prepare_bounce(Mail.read_from_string(raw), from: 'Dashboard Beispielschule <verteiler@example.com>', reply_to: 'Support <support@example.com>')
        assert_equal 'verteiler@example.com', bounce.smtp_envelope_from
        assert_equal ['verteiler@example.com'], bounce.from
        assert_equal ['kim@schueler.example.com'], bounce.to
        assert_equal ['kim@schueler.example.com'], bounce.smtp_envelope_to
        %w(Return-Path Sender DKIM-Signature).each { |name| assert_nil bounce.header[name], name }
        assert_nil Mail.read_from_string(bounce.to_s).header['Return-Path']
    end

    def test_a_refused_bounce_does_not_stop_receiving
        logged = []
        assert_equal false, MailForwarding.deliver_bounce(log: ->(m) { logged << m }) { raise Net::SMTPFatalError.new('550-Requested action not taken: mailbox unavailable') }
        assert_match(/Bounce refused/, logged.first)
        assert_equal true, MailForwarding.deliver_bounce { :sent }
        assert_raises(Net::ReadTimeout) { MailForwarding.deliver_bounce { raise Net::ReadTimeout } }
    end

    def test_copy_from_own_domain_keeps_the_sender
        copy = MailForwarding.copy_for(external_mail, 'max@example.com', own_domain: true)
        assert_equal ['eva@example.org'], copy.from
    end

    def test_storage_dir_is_safe_for_every_message_id
        a = MailForwarding.storage_dir('<abc/def@example.org>', 'x', '/mails')
        b = MailForwarding.storage_dir('<other@example.org>', 'x', '/mails')
        assert_match %r{\A/mails/[0-9a-f]{40}\z}, a
        refute_equal a, b
        # without Message-ID the content decides – two different mails don't collide
        refute_equal MailForwarding.storage_dir(nil, 'mail one'), MailForwarding.storage_dir(nil, 'mail two')
        assert_equal MailForwarding.storage_dir(nil, 'same'), MailForwarding.storage_dir('', 'same')
    end

    def test_a_mail_counts_as_handled_only_when_complete
        Dir.mktmpdir do |dir|
            File.write(File.join(dir, 'mail'), 'raw')
            refute MailForwarding.handled?(dir), 'only the mail file: processing was interrupted'
            File.write(File.join(dir, 'recipients.yaml.tmp'), 'half')
            refute MailForwarding.handled?(dir), 'an interrupted write does not count'
            File.unlink(File.join(dir, 'recipients.yaml.tmp'))
            MailForwarding.write_atomically(File.join(dir, 'recipients.yaml'), {:pending => ['a']}.to_yaml)
            assert MailForwarding.handled?(dir)
            assert_equal ['mail', 'recipients.yaml'], Dir.children(dir).sort
        end
        Dir.mktmpdir do |dir|
            MailForwarding.mark_handled(dir) # e.g. bounced, no recipients
            assert MailForwarding.handled?(dir)
        end
        Dir.mktmpdir do |dir|
            File.write(File.join(dir, 'recipients.yaml.archived'), '') # stored before the marker existed
            assert MailForwarding.handled?(dir)
        end
    end

    def state(*pending)
        { :pending => pending, :sent => [] }
    end

    def test_everyone_gets_it
        s = state('a', 'b', 'c')
        sent = []
        assert_equal :done, MailForwarding.deliver_pending(s) { |r| sent << r }
        assert_equal %w(a b c), sent
        assert_equal %w(a b c), s[:sent]
        assert_empty s[:pending]
    end

    def test_a_refused_address_does_not_stop_the_others
        s = state('a', 'kaputt', 'c')
        result = MailForwarding.deliver_pending(s) do |r|
            raise Net::SMTPFatalError, '550 no such user' if r == 'kaputt'
        end
        assert_equal :done, result
        assert_equal %w(a c), s[:sent]
        assert_equal %w(kaputt), s[:failed]
    end

    def test_temporary_error_pauses_and_continues_later
        s = state('a', 'b', 'c')
        calls = 0
        result = MailForwarding.deliver_pending(s, now: 1000) do |r|
            calls += 1
            raise Net::SMTPServerBusy, '451 rate limit' if r == 'b'
        end
        assert_equal :retry_later, result
        assert_equal %w(a), s[:sent]
        assert_equal %w(b c), s[:pending]
        assert_equal 1000 + MailForwarding.retry_pause(1), s[:retry_at]
        # too early: nothing happens
        assert_equal :not_yet, MailForwarding.deliver_pending(s, now: 1001) { |_| flunk 'sent too early' }
        # later: the rest goes out
        assert_equal :done, MailForwarding.deliver_pending(s, now: s[:retry_at]) { |_| }
        assert_equal %w(a b c), s[:sent]
        assert_nil s[:retry_at]
    end

    def test_gives_up_after_many_attempts
        s = state('a')
        now = 0
        result = nil
        MailForwarding::MAX_ATTEMPTS.times do
            result = MailForwarding.deliver_pending(s, now: now) { |_| raise Net::ReadTimeout }
            now = s[:retry_at] || now
        end
        assert_equal :gave_up, result
        assert_equal %w(a), s[:pending]
    end

    def test_progress_is_saved_after_every_recipient
        s = state('a', 'b')
        saved = []
        MailForwarding.deliver_pending(s, on_progress: ->(st) { saved << st[:sent].dup }) { |_| }
        assert_equal [%w(a), %w(a b)], saved
    end

    # every address gets a line: when, and what the mail server said (its
    # reply carries an ID the provider can trace) or why it failed
    def test_delivery_log_per_recipient
        s = state('a', 'kaputt', 'c')
        replies = {'a' => "250 Requested mail action okay, completed: id=1Abc-2Def\n", 'c' => true}
        MailForwarding.deliver_pending(s, now: 1000) do |r|
            raise Net::SMTPFatalError, "550 no such user\n" if r == 'kaputt'
            replies[r]
        end
        log = s[:log]
        assert_equal %w(a kaputt c), log.map { |x| x[:to] }
        assert_equal %w(sent refused sent), log.map { |x| x[:result] }
        assert_equal '250 Requested mail action okay, completed: id=1Abc-2Def', log[0][:reply]
        assert_equal 'Net::SMTPFatalError: 550 no such user', log[1][:reply]
        assert_nil log[2][:reply]
        log.each { |x| assert_kind_of Integer, x[:ts] }
    end

    def test_delivery_log_notes_temporary_errors
        s = state('a', 'b')
        MailForwarding.deliver_pending(s, now: 1000) { |r| raise Net::SMTPServerBusy, '451 rate limit' if r == 'b' }
        assert_equal %w(sent retry), s[:log].map { |x| x[:result] }
        assert_equal 'Net::SMTPServerBusy: 451 rate limit', s[:log][1][:reply]
    end

    # large mails: the server checks a mail before it confirms it – the mail
    # gem's 5 seconds were too short for 35 MB, every try timed out
    def test_smtp_settings_wait_long_enough_for_large_mails
        base = {:address => 'smtp.example.com', :port => 587, :user_name => 'u'}
        s = MailForwarding.smtp_settings(base)
        assert_operator s[:read_timeout], :>=, 120
        assert_operator s[:open_timeout], :>=, 15
        assert_equal true, s[:return_response]
        assert_equal 'smtp.example.com', s[:address]
        assert_equal 7, MailForwarding.smtp_settings(base.merge(:read_timeout => 7))[:read_timeout]
        assert_nil base[:read_timeout]
    end

    # the sender learns which list, how many got it, and who did not – so the
    # mail can go to them directly
    def test_failure_notice_names_list_and_missing_addresses
        original = Mail.new do
            from 'Lehrer Lempel <lempel@example.com>'
            to "kurs.ph1@#{D}"
            subject 'Material Theorie'
            date Time.new(2026, 11, 30, 15, 24)
            body 'x'
        end
        state = {:pending => ['b@mail.example.com', 'c@mail.example.com'], :sent => ['a@mail.example.com'], :failed => ['kaputt@mail.example.com']}
        subject, body = MailForwarding.failure_notice(original, state, list_domain: D, size: 35_921_059)
        assert_equal 'E-Mail-Weiterleitung fehlgeschlagen: Material Theorie', subject
        assert_includes body, "»Material Theorie« vom 30.11.2026, 15:24 Uhr an kurs.ph1@#{D}"
        assert_includes body, '1 von 4 haben sie erhalten, diese 3 nicht:'
        %w(b@mail.example.com c@mail.example.com kaputt@mail.example.com).each { |a| assert_includes body, a }
        refute_includes body, 'a@mail.example.com'
        assert_includes body, '34 MB'
        refute_includes body, '·'
        # small mails: no hint about the size
        refute_includes MailForwarding.failure_notice(original, state, list_domain: D, size: 200_000)[1], 'MB'
    end

    # very large mails are not forwarded: a link to the file is better for
    # everyone (and a 35 MB mail once failed for most of a list)
    def test_too_large_mails_are_answered_not_forwarded
        limit = MailForwarding::MAX_MAIL_BYTES
        assert_equal 20 * 1024 * 1024, limit
        refute MailForwarding.too_large?('x' * limit)
        assert MailForwarding.too_large?('x' * (limit + 1))

        original = Mail.new do
            from 'Lehrer Lempel <lempel@example.com>'
            to "kurs.ph1@#{D}"
            subject 'Material Theorie'
            body 'x'
        end
        reply = MailForwarding.too_large_reply(original, size: 35_921_059, lists: ["kurs.ph1@#{D}"],
                                               from: 'Dashboard <verteiler@example.com>', reply_to: 'Support <support@example.com>')
        assert_equal ['lempel@example.com'], reply.to
        assert_equal ['verteiler@example.com'], reply.from
        assert_equal 'verteiler@example.com', reply.smtp_envelope_from
        assert_equal '[Nicht zustellbar: E-Mail zu groß] Material Theorie', reply.subject
        text = reply.body.decoded
        assert_includes text, "kurs.ph1@#{D}"
        assert_includes text, '34 MB'
        assert_includes text, '20 MB'
        assert_includes text, 'Nextcloud'
        assert_includes text, 'an niemanden verschickt'
        # the reply does not carry the large original back
        assert_empty reply.attachments
        assert_operator reply.to_s.bytesize, :<, 10_000
    end

    # ---- looking up what happened to list mails (mail-forward-report.rb) ----

    def stored_mail(base, subject:, date:, to_list:, state:)
        raw = Mail.new do
            from 'Erika Vertreterin <ev.5b@mail.example.com>'
            to to_list
            subject subject
            date date
            body 'Hallo'
        end.to_s
        dir = MailForwarding.storage_dir("<#{subject}@example.com>", raw, base)
        FileUtils.mkpath(dir)
        File.write(File.join(dir, 'mail'), raw)
        File.write(File.join(dir, 'recipients.yaml.archived'), state.to_yaml)
        MailForwarding.mark_handled(dir)
    end

    def test_report_finds_mails_and_what_happened_to_an_address
        Dir.mktmpdir do |base|
            ts = Time.new(2026, 11, 15, 23, 9).to_i
            stored_mail(base, subject: 'Studientag: kein Otium', date: Time.new(2026, 11, 15, 23, 8), to_list: "eltern.5b@#{D}",
                        state: {:pending => [], :sent => ['eltern.kim.beispiel@mail.example.com', 'eltern.max@mail.example.com'], :failed => [],
                                :log => [{:ts => ts, :to => 'eltern.kim.beispiel@mail.example.com', :result => 'sent', :reply => '250 ok id=XY'}]})
            stored_mail(base, subject: 'Älteres', date: Time.new(2026, 10, 1, 8, 0), to_list: "eltern.5b@#{D}",
                        state: {:pending => [], :sent => ['eltern.kim.beispiel@mail.example.com'], :failed => []})
            stored_mail(base, subject: 'Andere Klasse', date: Time.new(2026, 11, 20, 8, 0), to_list: "eltern.6a@#{D}",
                        state: {:pending => [], :sent => ['eltern.max@mail.example.com'], :failed => ['eltern.kaputt@mail.example.com']})

            all = MailForwarding.report(base, since: Date.new(2026, 11, 1), list_domain: D)
            assert_equal ['Studientag: kein Otium', 'Andere Klasse'], all.map { |m| m[:subject] }
            first = all.first
            assert_equal ["eltern.5b@#{D}"], first[:lists]
            assert_equal 'ev.5b@mail.example.com', first[:from]
            assert_equal [2, 0, 0], [first[:sent], first[:failed], first[:pending]]
            assert_equal 'archived', first[:state]
            assert_equal 1, all.last[:failed]

            kim = MailForwarding.report(base, since: Date.new(2026, 9, 1), to: 'kim.beispiel')
            assert_equal ['Älteres', 'Studientag: kein Otium'], kim.map { |m| m[:subject] }
            assert_equal [['eltern.kim.beispiel@mail.example.com', 'sent', nil, nil]],
                kim.first[:matches].map { |x| [x[:to], x[:result], x[:reply], x[:ts]] }
            assert_equal [['eltern.kim.beispiel@mail.example.com', 'sent', '250 ok id=XY', ts]],
                kim.last[:matches].map { |x| [x[:to], x[:result], x[:reply], x[:ts]] }

            assert_equal ['eltern.kaputt@mail.example.com', 'refused'],
                MailForwarding.report(base, to: 'kaputt').first[:matches].first.values_at(:to, :result)
            assert_equal ['Andere Klasse'], MailForwarding.report(base, list: 'eltern.6a').map { |m| m[:subject] }
        end
    end

    # ---- who may send to which list (check_sender) ----

    D = 'verteiler.example.com'
    LISTS = {
        "eltern.10a@#{D}" => {:recipients => []}, "klasse.10a@#{D}" => {:recipients => []},
        "lehrer.10a@#{D}" => {:recipients => []}, "eltern.9a@#{D}" => {:recipients => []},
        "eltern@#{D}" => {:recipients => []}, "sus@#{D}" => {:recipients => []}, "ev@#{D}" => {:recipients => []},
        "projekt-3@#{D}" => {:recipients => [], :extra_allowed_users => ['orga@mail.example.com']},
        "eltern.projekt-3@#{D}" => {:recipients => [], :extra_allowed_users => ['orga@mail.example.com']},
        "projekt-4@#{D}" => {:recipients => [], :extra_allowed_users => ['andere@mail.example.com']},
    }

    def check(sender, *lists)
        MailForwarding.check_sender(sender, lists.map { |x| "#{x}@#{D}" }, domain: D, lists: LISTS,
                                    full_senders: Set.new(['lehrkraft@example.com']),
                                    ev_klassen: {'eltern.kind@mail.example.com' => ['10a'], 'ev.10a@mail.example.com' => ['10a']})
    end

    def test_parent_representative_only_own_class_and_all_representatives
        %w(eltern.10a klasse.10a lehrer.10a ev).each do |list|
            assert_equal [:ok, []], check('eltern.kind@mail.example.com', list), list
            assert_equal [:ok, []], check('EV.10a@Mail.Example.com', list), list
        end
        assert_equal [:refused, ["eltern.9a@#{D}"]], check('eltern.kind@mail.example.com', 'eltern.9a')
        assert_equal [:refused, ["eltern@#{D}", "sus@#{D}"]], check('eltern.kind@mail.example.com', 'sus', 'eltern', 'eltern.10a')
        assert_equal [:refused, ["projekt-3@#{D}"]], check('ev.10a@mail.example.com', 'projekt-3')
    end

    def test_organisers_only_their_own_project
        assert_equal [:ok, []], check('orga@mail.example.com', 'projekt-3', 'eltern.projekt-3')
        assert_equal [:refused, ["projekt-4@#{D}"]], check('orga@mail.example.com', 'projekt-4')
        assert_equal [:refused, ["eltern.10a@#{D}"]], check('Orga@mail.example.com', 'eltern.10a')
    end

    def test_full_senders_every_list_unknown_senders_none
        assert_equal [:ok, []], check('Lehrkraft@example.com', 'eltern', 'sus', 'eltern.9a', 'projekt-4')
        assert_equal [:unknown_sender, []], check('fremd@example.org', 'eltern.10a')
        # a class 11 student is not a sender of their own any more
        assert_equal [:unknown_sender, []], check('schueler.11@mail.example.com', 'sus')
    end

end
