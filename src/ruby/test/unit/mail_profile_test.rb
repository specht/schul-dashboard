require_relative 'test_helper'
require 'rexml/document'
require_app 'mail_profile'

# Setting up a mailbox without typing: the token of the setup page and the
# profile for Apple devices.
class MailProfileTest < Minitest::Test
    SETTINGS = { :school => 'Beispielschule', :domain => 'mail.beispielschule.de',
                 :imap_host => 'imap.example.de', :smtp_host => 'smtp.example.de' }
    STUDENT = 'anna.muster@mail.beispielschule.de'
    PARENTS = 'eltern.anna.muster@mail.beispielschule.de'

    # plist <dict> → Ruby hash (enough for these profiles)
    def parse(node)
        case node.name
        when 'dict' then node.elements.to_a.each_slice(2).map { |k, v| [k.text, parse(v)] }.to_h
        when 'array' then node.elements.map { |e| parse(e) }
        when 'integer' then node.text.to_i
        when 'true' then true
        when 'false' then false
        else node.text.to_s
        end
    end

    def profile(address = STUDENT, password = 'KbXq7mPt-R4zW', settings = SETTINGS)
        parse(REXML::Document.new(MailProfile.mobileconfig(settings, address, password)).root.elements.first)
    end

    def test_token_cannot_be_guessed_and_stays_the_same
        t = MailProfile.token('secret', STUDENT)
        assert_match MailProfile::TOKEN, t
        assert_equal t, MailProfile.token('secret', " #{STUDENT.upcase} ")
        refute_equal t, MailProfile.token('other secret', STUDENT)
        refute_equal t, MailProfile.token('secret', PARENTS)
    end

    def test_everything_filled_in
        mail = profile['PayloadContent'].first
        assert_equal 'com.apple.mail.managed', mail['PayloadType']
        assert_equal [STUDENT, STUDENT, STUDENT], mail.values_at('EmailAddress', 'IncomingMailServerUsername', 'OutgoingMailServerUsername')
        assert_equal 'KbXq7mPt-R4zW', mail['IncomingPassword']
        assert_equal true, mail['OutgoingPasswordSameAsIncomingPassword']
        assert_equal ['imap.example.de', 993, true], mail.values_at('IncomingMailServerHostName', 'IncomingMailServerPortNumber', 'IncomingMailServerUseSSL')
        assert_equal ['smtp.example.de', 465, true], mail.values_at('OutgoingMailServerHostName', 'OutgoingMailServerPortNumber', 'OutgoingMailServerUseSSL')
    end

    # reported risk: one profile for both mailboxes – installing it for the
    # parents would have replaced the student's account
    def test_student_and_parents_coexist_reinstalling_replaces
        a, b = profile(STUDENT), profile(PARENTS)
        refute_equal a['PayloadIdentifier'], b['PayloadIdentifier']
        refute_equal a['PayloadUUID'], b['PayloadUUID']
        assert_equal a['PayloadIdentifier'], profile(STUDENT, 'other')['PayloadIdentifier']
        assert_equal a['PayloadUUID'], profile(STUDENT, 'other')['PayloadUUID']
        assert_match(/\A[0-9A-F]{8}-[0-9A-F]{4}-5[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}\z/, a['PayloadUUID'])
        assert_includes b['PayloadContent'].first['EmailAccountDescription'], 'Eltern'
    end

    def test_text_is_escaped
        xml = MailProfile.mobileconfig(SETTINGS.merge(:school => 'A & B <Schule>'), STUDENT, 'a<b&c')
        assert_includes xml, 'A &amp; B &lt;Schule&gt;'
        assert_equal 'a<b&c', profile(STUDENT, 'a<b&c', SETTINGS)['PayloadContent'].first['IncomingPassword']
    end
end
