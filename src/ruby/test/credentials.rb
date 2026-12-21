# Credentials for the isolated test stack (env.test.rb, ./test.sh).
#
# Loaded instead of credentials.rb via DASHBOARD_CREDENTIALS. Starts from the
# template and makes sure tests never talk to a real server: every external
# host points to the reserved .invalid TLD (RFC 6761), and WEB_ROOT points to
# the test stack, not to a development instance on port 8025.

require './credentials.template.rb'

warn_level = $VERBOSE
$VERBOSE = nil

# must match NGINX_HOST_PORT in env.test.rb
WEB_ROOT = 'http://localhost:8125'

# the website's read-only news feed (test/e2e/tests/website-news-feed.spec.ts)
WEBSITE_READ_INFO_SECRET = 'test-website-read-secret'

# the fake SMS gateway in test/e2e/tests/sms-usage.spec.ts
SMS_GATEWAY_SECRET = 'test-sms-gateway-secret'
# short heartbeat, so the tests needn't wait a minute
SMS_GATEWAY_PING_INTERVAL = 1
SMS_GATEWAY_STALE_AFTER = 3
# the login page's notice about it, after 2 seconds instead of 2 minutes
SMS_GATEWAY_NOTICE_AFTER = 2

SCHUL_MAIL_LOGIN_URL = 'https://mail.test.invalid'
SCHUL_MAIL_LOGIN_SMTP_HOST = 'smtp.test.invalid'
SCHUL_MAIL_LOGIN_IMAP_HOST = 'imap.test.invalid'
SMTP_SERVER = 'smtp.test.invalid'
WEBSITE_HOST = 'dashboard.test.invalid'
TECHNIK_HILFE_WEBSITE_URL = 'https://hilfe.test.invalid'
SCHOOL_WEBSITE_URL = 'https://website.test.invalid'
WEBSITE_ARTICLE_LINKS = true
NEXTCLOUD_URL = 'http://nextcloud.test.invalid'
# the stand-in of the test stack (src/ruby/test/fake_nextcloud.ru)
NEXTCLOUD_URL_FROM_RUBY_CONTAINER = 'http://nextcloud'
JITSI_HOST = 'meet.test.invalid'
STREAM_SITE_URL = 'https://info.test.invalid/'
BIB_HOST = 'https://bibliothek.test.invalid'
# Lern-Apps: each app at http://<id>.<LERNAPPS_DOMAIN>:8125/ (scheme and port of
# WEB_ROOT; nginx serves them, env.test.rb)
LERNAPPS_DOMAIN = 'apps.localhost'
# publishing (include/lernapp_publish.rb): fetched only on request, from
# local repositories the tests make (test/e2e: /remotes)
LERNAPPS_FETCH_INTERVAL = 0
LERNAPPS_GIT_REWRITE = {'file:///internal/lernapp-remotes/codeberg.org/' => 'https://codeberg.org/'}
LERNAPPS_FETCH_SECONDS = 5
# the app hosts check the login (include/lernapp_zugang.rb) – except for these
# copies nobody registered (test.sh), which run as on another server
LERNAPPS_OHNE_ANMELDUNG = %w(lokal-stufe-0 lokal-stufe-1 lokal-stufe-2 lokal-ordner demo-app).freeze
UNTIS_VERTRETUNGSPLAN_BASE_URL = 'https://vertretungsplan.test.invalid'

# The rooms used in the example timetable (the template declares others,
# so no class would have a room and seating plans would be unavailable).
ROOM_ORDER = %w(108 129 317 323)

# the mailbox check on /postfaecher talks to the IMAP stand-in
# (test/fake_imap.ru, service "imap" in env.test.rb), plain IMAP inside the stack
MAILBOX_CHECK_IMAP = {:host => 'imap', :port => 1143, :ssl => false}

# for the fake bot in test/e2e/tests/mail-password-reset.spec.ts
MAIL_ACCOUNT_BOT_TOKEN = 'test-mail-password-reset-bot-token-0123456789'

# the test stack never asks the Deutscher Wetterdienst – monitor effects are
# tested with ?effekt=… (test/e2e/tests/monitor-effekte.spec.ts)
MONITOR_DWD_WARNCELL = nil

# All mail goes to the Mailpit container of the test stack, where the tests
# read login codes from (see test/e2e/tests/fixtures.ts).
SMTP_SERVER = 'mailpit'
SMTP_DOMAIN = 'test.invalid'
if defined? Mail
    Mail.defaults do
        delivery_method :smtp, {
            :address => SMTP_SERVER,
            :port => 587,
            :domain => SMTP_DOMAIN,
            :user_name => 'test',
            :password => 'test',
            :authentication => 'login',
            :enable_starttls_auto => false
        }
    end
end

$VERBOSE = warn_level

# External calendars (ical_import.rb): the fake Nextcloud serves the feeds of
# the tests (/cal/<name>.ics) – an internal address, allowed in the test
# stack only
ICAL_IMPORT_TEST_HOSTS = ['nextcloud']
