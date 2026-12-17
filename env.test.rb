# ------------------------------------------------------------------
# Umgebung für den isolierten Test-Stack (siehe doc/Tests.md).
# Wird von ./test.sh über DASHBOARD_ENV=env.test.rb verwendet.
#
# - nur Beispieldaten (src/example-data), nie echte Schuldaten
# - eigener Projektname, eigene Compose-Datei, eigene Daten unter
#   .test-stack/ – eine laufende Entwicklungsinstanz bleibt unberührt
# - nginx nur auf 127.0.0.1:8125, Mailpit (Test-Postfach) auf 127.0.0.1:8126
# ------------------------------------------------------------------

# Produktionsmodus, damit die Tests prüfen, was in der Schule läuft:
# zufällige Anmeldecodes per E-Mail, Zwei-Faktor-Pflicht für Lehrkräfte,
# JS/CSS einmal beim Start gebündelt. Die Tests lesen die Codes aus Mailpit.
DEVELOPMENT = false

PROJECT_NAME = 'schuldashboardtest'
UID = Process::UID.eid

WEBSITE_HOST = 'dashboard.test.invalid'
LETSENCRYPT_EMAIL = 'admin@test.invalid'

# Kopie von src/example-data mit einem Schuljahr rund um heute,
# erzeugt von test/prepare_example_data.rb (./test.sh)
INPUT_DATA_PATH = './.test-stack/input'
LOGS_PATH = './.test-stack/logs'
DATA_PATH = './.test-stack/data'
INTERNAL_PATH = './.test-stack/internal'

# Datenpflege (/datenpflege): die Kopie der Beispieldaten ist ein Git-Repo
# (./test.sh), in das der Webdienst schreiben darf. Die Dienste starten nach
# einer Änderung nicht neu – alle E2E-Tests teilen sich diesen Stack.
DATA_REPO_WRITABLE = true
DATA_RELOAD_RESTARTS = false

NEXTCLOUD_INSTALL_PATH = nil
NEXTCLOUD_PHP_COMMAND = ['true']

ENABLE_MAIL_FORWARDER = false
ENABLE_IMAGE_BOT = false
ENABLE_NEXTCLOUD_SANDBOX = false
NEXTCLOUD_SANDBOX_INSTALL_ADMIN_USER = 'dashboard'
NEXTCLOUD_SANDBOX_INSTALL_ADMIN_PASSWORD = 'unused'

DOCKER_NETWORK_NAME = :dashboard
DOCKER_NETWORK_SUBNET = nil
DOCKER_NETWORK_RUBY_IP = nil

# Optionale Einstellungen, die config.rb auswertet
COMPOSE_FILE = 'docker-compose.test.yaml'
NGINX_CONFIG_FILE = 'docker/nginx/default.test.conf'
# muss zu WEB_ROOT in src/ruby/test/credentials.rb passen
NGINX_HOST_PORT = 8125
NGINX_HOST_ADDRESS = '127.0.0.1'

# Lern-Apps: jede App unter http://<id>.apps.localhost:8125/ (Chromium löst
# *.localhost auf diesen Rechner auf), aus .test-stack/internal/lernapps/live
LERNAPPS_DOMAIN = 'apps.localhost'
LERNAPPS_DASHBOARD_ORIGIN = 'http://localhost:8125'

PUBLISH_DEV_PORTS = false
CREDENTIALS_FILE = './test/credentials.rb'
# Test-Stack nicht nach einem Neustart des Rechners wieder hochfahren
RESTART_SERVICES = false
# Container-Logs rotieren wie empfohlen (env.template.rb)
DOCKER_LOG_MAX_SIZE = '10m'
DOCKER_LOG_MAX_FILES = 3

# Test-Postfach: nimmt alle Mails an (SMTP mailpit:587), Web/API für die Tests
EXTRA_SERVICES = {
    :mailpit => {
        :image => 'axllent/mailpit:v1.27.0',
        :environment => [
            'MP_SMTP_BIND_ADDR=0.0.0.0:587',
            'MP_SMTP_AUTH_ACCEPT_ANY=true',
            'MP_SMTP_AUTH_ALLOW_INSECURE=true',
        ],
        :ports => ['127.0.0.1:8126:8025'],
    },
    # Nextcloud-Attrappe: nimmt nur das Setzen von Passwörtern an und merkt
    # es sich (src/ruby/test/fake_nextcloud.ru), API für die Tests auf 8127
    :nextcloud => {
        :build => './docker/ruby',
        :volumes => ['./src/ruby/test:/fake:ro'],
        :working_dir => '/fake',
        :entrypoint => 'rackup fake_nextcloud.ru --server puma --env production --host 0.0.0.0 --port 80',
        :user => '1000',
        :ports => ['127.0.0.1:8127:80'],
    },
    # IMAP-Ersatz für die Postfach-Prüfung (src/ruby/test/fake_imap.ru):
    # IMAP auf imap:1143 im Stack, API für die Tests auf 8128
    :imap => {
        :build => './docker/ruby',
        :volumes => ['./src/ruby:/app:ro'],
        :working_dir => '/app',
        :entrypoint => 'rackup test/fake_imap.ru --server puma --env production --host 0.0.0.0 --port 80',
        :user => '1000',
        :ports => ['127.0.0.1:8128:80'],
    },
}
