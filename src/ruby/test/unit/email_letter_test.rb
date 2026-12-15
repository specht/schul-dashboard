require_relative 'test_helper'
require 'tmpdir'
require_app 'email_letter'

# The E-Mail-Brief. Reported: mailboxes with simple self-chosen passwords
# were locked by the provider – the letter asked everybody to change the
# password first. Now: keep it, let the app store it; reset mailboxes are
# marked; the QR code leads to the public help page.
class EmailLetterTest < Minitest::Test
    SETTINGS = {
        :school_an_dativ => 'an der', :school => 'Beispielschule', :web_root => 'https://dashboard.beispielschule.de', :domain => 'mail.beispielschule.de',
        :imap => 'imap.example.de', :smtp => 'smtp.example.de',
        :contact_akkusativ => 'Frau Beispiel', :contact_email => 'it@beispielschule.de',
        :fonts => File.join(APP_ROOT, 'fonts'),
    }
    LETTER = {
        :first_name => 'Anna', :display_name => 'Anna Muster', :klasse => '5a',
        :mailboxes => [['anna.muster@mail.beispielschule.de', 'KbXq7mPt-R4zW', 'https://dashboard.beispielschule.de/postfach/aaaa'],
                       ['eltern.anna.muster@mail.beispielschule.de', 'TzN8hwQc-M2pD', 'https://dashboard.beispielschule.de/postfach/bbbb']],
    }

    def text_of(pdf)
        skip 'pdftotext not available' unless system('command -v pdftotext > /dev/null 2>&1')
        Dir.mktmpdir do |dir|
            File.binwrite(File.join(dir, 'b.pdf'), pdf)
            assert system('pdftotext', '-layout', File.join(dir, 'b.pdf'), File.join(dir, 'b.txt'))
            File.read(File.join(dir, 'b.txt')).gsub(/\s+/, ' ')
        end
    end

    def test_both_mailboxes_and_the_advice
        text = text_of(EmailLetter.render([LETTER], SETTINGS))
        assert_includes text, 'Hallo Anna, herzlich willkommen an der Beispielschule!'
        LETTER[:mailboxes].each do |address, password, _|
            assert_includes text, address
            assert_includes text, password
        end
        assert_includes text, 'Das Passwort speichern lassen'
        assert_includes text, 'Diesen Brief sicher aufbewahren.'
        assert_includes text, 'Scannen und einrichten'
        assert_includes text, 'https://dashboard.beispielschule.de/hilfe'
        assert_includes text, 'imap.example.de (Port 993, SSL/TLS)'
        assert_includes text, 'smtp.example.de (Port 465, SSL/TLS)'
        # the longest possible address on one line
        assert_includes text, LETTER[:mailboxes][1][0]
        # no invitation to change it any more
        refute_match(/[Pp]asswort ändern|ändere/, text)
        refute_includes text, 'gilt wieder dieses Passwort'
    end

    def test_a_reset_mailbox_is_marked
        reset_at = Time.new(2026, 12, 14, 17, 15).to_i
        text = text_of(EmailLetter.render([LETTER], SETTINGS, reset: ['ELTERN.anna.muster@mail.beispielschule.de'], reset_at: reset_at))
        assert_equal 1, text.scan('Seit dem 14.12.2026 gilt wieder dieses Passwort.').size
        # sent again: no welcome
        assert_includes text, 'hier sind noch einmal die Zugangsdaten'
        refute_includes text, 'willkommen'
        # under the parents' mailbox, not the student's
        assert text.index('eltern.anna.muster@') < text.index('Seit dem 14.12.2026')
    end

    def test_one_page_per_student
        other = LETTER.merge(:first_name => 'Ben', :display_name => 'Ben Beispiel',
                             :mailboxes => [['ben@x.de', 'a', 'https://x/1'], ['eltern.ben@x.de', 'b', 'https://x/2']])
        pdf = EmailLetter.render([LETTER, other], SETTINGS)
        assert_equal 2, pdf.scan(%r{/Type\s*/Page\b}).size
    end

end
