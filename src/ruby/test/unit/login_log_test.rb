require_relative 'test_helper'
require_app 'login_log'

# The admins' view of someone's login attempts (admin page, »Anmeldeversuche«):
# one line per attempt, in words a person can pass on to whoever cannot log in.
class LoginLogTest < Minitest::Test
    T = Time.new(2026, 12, 14, 15, 37, 0).to_i

    def line(entry, now = T + 3600)
        LoginLog.describe({:ts => T, :valid_to => T + 600}.merge(entry), Time.at(now))
    end

    def test_code_mailed_and_used
        assert_equal '14.12., 15:37: Code per E-Mail verschickt. Angemeldet um 15:39.',
            line(:method => 'email', :sent => true, :done => T + 120)
    end

    def test_code_mailed_never_entered
        assert_equal '14.12., 15:37: Code per E-Mail verschickt. Nicht angemeldet, der Code ist abgelaufen.',
            line(:method => 'email', :sent => true)
    end

    def test_still_open
        assert_equal '14.12., 15:37: Code per E-Mail verschickt. Noch offen, der Code gilt bis 15:47.',
            line({:method => 'email', :sent => true}, T + 60)
    end

    def test_mail_failed
        assert_equal '14.12., 15:37: Die E-Mail mit dem Code konnte nicht verschickt werden. Nicht angemeldet, der Code ist abgelaufen.',
            line(:method => 'email', :sent => false)
    end

    def test_wrong_codes_and_resends
        assert_equal '14.12., 15:37: Code per E-Mail verschickt. 2-mal noch einmal per E-Mail geschickt. 1 falscher Code. Angemeldet um 15:39.',
            line(:method => 'email', :sent => true, :resends => 2, :wrong => 1, :done => T + 120)
        assert_includes line(:method => 'email', :sent => true, :wrong => 3), '3 falsche Codes.'
    end

    def test_sms_and_sms_fallback
        assert_includes line(:method => 'sms', :sent => true), 'Code per SMS verschickt.'
        assert_includes line(:method => 'email', :sent => true, :sms_fallback => true),
            'Code per E-Mail verschickt (SMS war gerade nicht möglich).'
    end

    def test_authenticator_app
        assert_includes line(:method => 'otp', :done => T + 30), 'Anmeldung mit Code aus der Authenticator-App. Angemeldet um 15:37.'
    end

    def test_second_factor_missing
        assert_includes line(:method => 'email', :sent => true, :step => 'second'),
            'Erster Code richtig, der zweite Faktor fehlt. Nicht angemeldet, der Code ist abgelaufen.'
    end

    def test_blocked
        assert_equal '14.12., 15:37: Kein Code verschickt, es waren schon zu viele Anmeldeversuche offen.',
            line(:blocked => true)
    end

    def test_no_middle_dot_and_no_code
        text = line(:method => 'email', :sent => true, :code => '123456', :done => T + 120)
        refute_includes text, '·'
        refute_includes text, '123456'
    end
end
