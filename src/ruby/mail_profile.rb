require 'cgi'
require 'digest'
require 'openssl'

# Setting up a school mailbox without typing (reported: mailboxes with simple
# self-chosen passwords were locked by the provider – people typed the long
# password at every webmail login, or replaced it with a simple one).
#
# Every mailbox of the E-Mail-Brief (a student's and the parents' eltern.…)
# has a setup page /postfach/<token> without a login, reached by the QR code
# next to it in the letter. It shows what the letter shows – address and
# password, to copy – and gives Apple devices a profile with both filled in.
# The token is derived from the address with a server secret: it can't be
# guessed and is the same in every letter printed for the mailbox, nothing is
# stored. It never leads into the dashboard.
module MailProfile
    TOKEN = /\A[0-9a-f]{32}\z/

    # 128 bits of HMAC-SHA256(secret, address)
    def self.token(secret, address)
        OpenSSL::HMAC.hexdigest('SHA256', "mail-setup\0#{secret}", address.to_s.strip.downcase)[0, 32]
    end

    # A configuration profile for Apple devices (iPhone, iPad, Mac) that sets
    # up the mailbox in Apple Mail. Its identifier names the mailbox: the
    # student's and the parents' profile coexist, installing one again
    # replaces only that one (e.g. after a reset).
    #
    # settings: {:school, :domain, :imap_host, :smtp_host}
    def self.mobileconfig(settings, address, password)
        school = settings[:school].to_s
        domain = settings[:domain].to_s
        address = address.to_s.strip.downcase
        base = "de.#{domain.split('.').reverse.join('.')}.schul-postfach"
        id = "#{base}.#{Digest::SHA1.hexdigest(address)[0, 12]}"
        mail = {
            'PayloadType' => 'com.apple.mail.managed',
            'PayloadVersion' => 1,
            'PayloadIdentifier' => "#{id}.mail",
            'PayloadUUID' => uuid("#{id}.mail"),
            'PayloadDisplayName' => address,
            'PayloadDescription' => "E-Mail-Postfach #{address}",
            'EmailAccountDescription' => address.start_with?('eltern.') ? "Schule, Eltern (#{school})" : "Schule (#{school})",
            'EmailAccountType' => 'EmailTypeIMAP',
            'EmailAddress' => address,
            'IncomingMailServerHostName' => settings[:imap_host].to_s,
            'IncomingMailServerPortNumber' => 993,
            'IncomingMailServerUseSSL' => true,
            'IncomingMailServerAuthentication' => 'EmailAuthPassword',
            'IncomingMailServerUsername' => address,
            'IncomingPassword' => password.to_s,
            'OutgoingMailServerHostName' => settings[:smtp_host].to_s,
            'OutgoingMailServerPortNumber' => 465,
            'OutgoingMailServerUseSSL' => true,
            'OutgoingMailServerAuthentication' => 'EmailAuthPassword',
            'OutgoingMailServerUsername' => address,
            'OutgoingPasswordSameAsIncomingPassword' => true,
            'PreventMove' => false,
            'SMIMEEnabled' => false,
        }
        profile = {
            'PayloadType' => 'Configuration',
            'PayloadVersion' => 1,
            'PayloadIdentifier' => id,
            'PayloadUUID' => uuid(id),
            'PayloadDisplayName' => "Schul-Postfach #{address}",
            'PayloadDescription' => "Richtet das E-Mail-Postfach #{address} in Apple Mail ein.",
            'PayloadOrganization' => school,
            'PayloadRemovalDisallowed' => false,
            'PayloadContent' => [mail],
        }
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" +
        "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n" +
        "<plist version=\"1.0\">\n" + plist(profile, 0) + "</plist>\n"
    end

    # the same id for the same name, so a second install replaces the first
    def self.uuid(name)
        h = Digest::SHA1.hexdigest("schul-postfach #{name}")
        "#{h[0, 8]}-#{h[8, 4]}-5#{h[13, 3]}-#{(8 + h[16].to_i(16) % 4).to_s(16)}#{h[17, 3]}-#{h[20, 12]}".upcase
    end

    def self.plist(value, depth)
        pad = '    ' * depth
        case value
        when Hash
            pad + "<dict>\n" + value.map do |k, v|
                pad + "    <key>#{CGI.escapeHTML(k)}</key>\n" + plist(v, depth + 1)
            end.join + pad + "</dict>\n"
        when Array
            pad + "<array>\n" + value.map { |v| plist(v, depth + 1) }.join + pad + "</array>\n"
        when true then pad + "<true/>\n"
        when false then pad + "<false/>\n"
        when Integer then pad + "<integer>#{value}</integer>\n"
        else pad + "<string>#{CGI.escapeHTML(value.to_s)}</string>\n"
        end
    end
end
