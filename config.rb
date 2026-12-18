#!/usr/bin/env ruby

require 'fileutils'
require 'json'
require 'yaml'

# DASHBOARD_ENV=env.test.rb ./config.rb … uses another environment file,
# e.g. for the isolated test stack (see doc/Tests.md). Without it,
# everything behaves exactly as before.
if ENV['DASHBOARD_ENV']
    require File.expand_path(ENV['DASHBOARD_ENV'])
else
    require './env.rb'
end

# Optional settings an environment file may define (defaults = previous behaviour)
COMPOSE_FILE_PATH = defined?(COMPOSE_FILE) ? COMPOSE_FILE : 'docker-compose.yaml'
NGINX_CONFIG_PATH = defined?(NGINX_CONFIG_FILE) ? NGINX_CONFIG_FILE : 'docker/nginx/default.conf'
# development: only this machine by default (fixed login codes work for every
# account there); NGINX_HOST_ADDRESS = '0.0.0.0' opts in to the network
DEV_NGINX_ADDRESS = defined?(NGINX_HOST_ADDRESS) ? NGINX_HOST_ADDRESS : '127.0.0.1'
PUBLISH_EXTRA_DEV_PORTS = defined?(PUBLISH_DEV_PORTS) ? PUBLISH_DEV_PORTS : true

DEV_NGINX_PORT = defined?(NGINX_HOST_PORT) ? NGINX_HOST_PORT : (DEVELOPMENT ? 8025 : 8020)
DEV_NEO4J_PORT = 8021
NEO4J_DATA_PATH = File::join(DATA_PATH, 'neo4j')
NEO4J_LOGS_PATH = File::join(LOGS_PATH, 'neo4j')
RAW_FILES_PATH = File::join(DATA_PATH, 'raw')
GEN_FILES_PATH = File::join(DATA_PATH, 'gen')
VPLAN_FILES_PATH = File::join(DATA_PATH, 'vplan')
MAIL_FORWARDER_PATH = File::join(DATA_PATH, 'mails')

docker_compose = {
    :version => '3',
    :services => {},
}

docker_compose[:services][:nginx] = {
    :build => './docker/nginx',
    :volumes => [
        './src/static:/usr/share/nginx/html:ro',
        "#{RAW_FILES_PATH}:/raw:ro",
        "#{GEN_FILES_PATH}:/gen:ro",
        "#{LOGS_PATH}:/var/log/nginx",
    ]
}
if !DEVELOPMENT
    docker_compose[:services][:nginx][:environment] = [
        "VIRTUAL_HOST=#{WEBSITE_HOST}",
        "LETSENCRYPT_HOST=#{WEBSITE_HOST}",
        "LETSENCRYPT_EMAIL=#{LETSENCRYPT_EMAIL}"
    ]
    docker_compose[:services][:nginx][:expose] = ['80']
end

# Generated files (timetables, messages …): browsers may cache them for a
# minute in production; in development always fetch the current version.
GEN_CACHE_CONTROL = DEVELOPMENT ? 'no-cache' : 'max-age=60'

nginx_config = <<~eos
    # Uploaded files keep the name the uploader chose. Pages, SVG and other
    # files a browser would run are only offered for download, and even then
    # without scripts and without the dashboard's origin.
    map $uri $upload_disposition {
        default "";
        ~*\\.(s?html?|xht|xhtml|svgz?|xml|xsl|xslt|js|mjs|wasm|swf)$ "attachment";
    }
    map $uri $upload_csp {
        default "";
        ~*\\.(s?html?|xht|xhtml|svgz?|xml|xsl|xslt|js|mjs|wasm|swf)$ "sandbox";
    }

    log_format custom '$http_x_forwarded_for - $remote_user [$time_local] "$request" '
                        '$status $body_bytes_sent "$http_referer" '
                        '"$http_user_agent" "$request_time"';

    server {
        listen 80;
        server_name localhost;
        server_tokens off;
        client_max_body_size 32M;

        access_log /var/log/nginx/access.log custom;

        charset utf-8;
    
        gzip on;
        gzip_disable "msie6";

        gzip_vary on;
        gzip_proxied expired no-cache no-store private auth;
        # compression level
        gzip_comp_level 6;
        gzip_min_length 1000;
        gzip_buffers 16 8k;
        gzip_http_version 1.1;
        # files to gzip
        gzip_types text/plain
                   text/css
                   application/json
                   application/javascript
                   text/xml 
                   application/xml 
                   application/xml+rss 
                   text/javascript
                   image/x-icon
                   image/svg+xml;

        location /raw/ {
            rewrite ^/raw(.*)$ $1 break;
            root /raw;
            add_header X-Content-Type-Options "nosniff" always;
            add_header Content-Disposition $upload_disposition always;
            add_header Content-Security-Policy $upload_csp always;
        }

        location /f/ {
            rewrite ^/f(.*)$ $1 break;
            root /raw/uploads/files;
            add_header X-Content-Type-Options "nosniff" always;
            add_header Content-Disposition $upload_disposition always;
            add_header Content-Security-Policy $upload_csp always;
        }

        location /gen/ {
            add_header Cache-Control #{GEN_CACHE_CONTROL};
            rewrite ^/gen(.*)$ $1 break;
            root /gen;
        }

        location /ical/ {
            rewrite ^/ical(.*)$ $1 break;
            root /gen/ical;
        }

        # nginx answers 502 while the Ruby container is (re)starting –
        # show a friendly page that reloads itself once /api/ping works.
        error_page 502 /errors/neustart.html;

        location /errors/ {
            root /usr/share/nginx/html;
            internal;
            add_header Cache-Control "no-store" always;
            # Maintenance window: while /gen/wartung.json exists, show the
            # maintenance page instead (see doc/Betrieb.md).
            if (-f /gen/wartung.json) {
                rewrite ^/errors/neustart\\.html$ /errors/wartung.html break;
            }
        }

        location / {
            root /usr/share/nginx/html;
            # pages are Ruby templates – never send their source
            location ~* \\.html?$ {
                return 404;
            }
            try_files $uri @ruby;
        }

        location /favicon.ico {
            root /usr/share/nginx/html;
            expires 365d;
        }

        location @ruby {
            proxy_pass http://#{PROJECT_NAME}_ruby_1:3000;
            proxy_set_header Host $host;
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection Upgrade;
        }
    }

eos

# Lern-Apps (optional; review/2026-12/learning-apps.md): one server block for
# every app host <id>.<LERNAPPS_DOMAIN>. Each serves the live version of its
# app from internal/lernapps/live/<id>, static only, with a fixed Content
# Security Policy: nothing can be loaded from or sent to another host except
# the dashboard. Without LERNAPPS_DOMAIN the generated files stay as before.
LERNAPPS_PATH = File::join(INTERNAL_PATH, 'lernapps')
if defined?(LERNAPPS_DOMAIN) && LERNAPPS_DOMAIN
    raise "LERNAPPS_DOMAIN: #{LERNAPPS_DOMAIN.inspect}" unless LERNAPPS_DOMAIN =~ /\A[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+\z/
    lernapps_dashboard = defined?(LERNAPPS_DASHBOARD_ORIGIN) ? LERNAPPS_DASHBOARD_ORIGIN : "https://#{WEBSITE_HOST}"
    raise "LERNAPPS_DASHBOARD_ORIGIN: #{lernapps_dashboard.inspect}" unless lernapps_dashboard =~ /\Ahttps?:\/\/[a-z0-9.-]+(:\d+)?\z/
    lernapps_csp = [
        "default-src 'self'",
        "script-src 'self' 'unsafe-inline' 'unsafe-eval'",
        "style-src 'self' 'unsafe-inline'",
        "img-src 'self' data: blob:",
        "media-src 'self' data: blob:",
        "font-src 'self' data:",
        "connect-src 'self' #{lernapps_dashboard}",
        "form-action 'none'",
        "frame-ancestors 'none'",
        "base-uri 'none'",
    ].join('; ')
    # no device permissions unless an app's approval grants them
    # (permissions.map: one line per app with the WHOLE policy – a line
    # replaces the default, and what it leaves out falls back to the
    # browser's defaults: »<id> "camera=(), microphone=(self), midi=(), …";«)
    lernapps_permissions = 'camera=(), microphone=(), midi=(), geolocation=(), usb=(), serial=(), hid=(), payment=()'
    lernapps_headers = <<~eos.strip
            add_header Content-Security-Policy "#{lernapps_csp}" always;
            add_header X-Content-Type-Options "nosniff" always;
            add_header Referrer-Policy "no-referrer" always;
            add_header Cross-Origin-Opener-Policy "same-origin" always;
            add_header Cache-Control "no-cache" always;
    eos
    # a friendly page instead of nginx's plain 404 (src/static/lernapps/fehlt.html,
    # with the dashboard's address through SSI)
    lernapps_404 = <<~eos.strip
            error_page 404 /_lernapp/fehlt.html;
            location = /_lernapp/fehlt.html {
                internal;
                alias /usr/share/nginx/html/lernapps/fehlt.html;
                set $lernapp_dashboard "#{lernapps_dashboard}";
                ssi on;
            }
    eos
    # no app is public (include/lernapp_zugang.rb): nginx asks the dashboard
    # before it serves a file (with the cookie only this address sees);
    # without one, a page sends the browser to the dashboard's login, which
    # comes back over /_lernapp/zugang (sets the cookie)
    lernapps_zugang = <<~eos.strip
            location = /_lernapp/zugang-pruefen {
                internal;
                rewrite ^ /api/lernapp/v1/zugang? break;
                proxy_pass_request_body off;
                proxy_set_header Content-Length "";
                proxy_set_header Authorization "";
                proxy_set_header Cookie "lernapp_zugang=$cookie_lernapp_zugang";
                proxy_set_header X-Lernapp-Host $host;
                proxy_set_header X-Lernapp-Pfad $request_uri;
                proxy_pass http://#{PROJECT_NAME}_ruby_1:3000;
            }
            location = /_lernapp/zugang {
                if ($request_method !~ ^(GET|HEAD)$) {
                    return 405;
                }
                rewrite ^ /api/lernapp/v1/zugang/setzen break;
                proxy_set_header Cookie "";
                proxy_set_header Authorization "";
                proxy_set_header X-Lernapp-Host $host;
                proxy_pass http://#{PROJECT_NAME}_ruby_1:3000;
            }
            location = /_lernapp/anmelden.html {
                internal;
                alias /usr/share/nginx/html/lernapps/anmelden.html;
                set $lernapp_dashboard "#{lernapps_dashboard}";
                ssi on;
            }
    eos
    # in each location that serves an app's files
    lernapps_geschuetzt = <<~eos.strip
            if ($request_method !~ ^(GET|HEAD)$) {
                return 405;
            }
            auth_request /_lernapp/zugang-pruefen;
            error_page 401 /_lernapp/anmelden.html;
            error_page 403 =404 /_lernapp/fehlt.html;
            error_page 404 /_lernapp/fehlt.html;
    eos
    nginx_config += <<~eos
        # the preview of every checked version, in a subfolder:
        # vorschau.<domain>/<id>/<commit>/ (a reserved name, never an app's)
        server {
            listen 80;
            server_name vorschau.#{LERNAPPS_DOMAIN};
            server_tokens off;
            access_log /var/log/nginx/access.log custom;
            charset utf-8;
            root /lernapps/versions;
            index index.html;
            #{lernapps_headers.gsub("\n", "\n    ")}
            add_header Permissions-Policy "#{lernapps_permissions}" always;
            add_header X-Robots-Tag "noindex" always;
            #{lernapps_404.gsub("\n", "\n    ")}
            #{lernapps_zugang.gsub("\n", "\n    ")}
            location ~ "^/[a-z0-9-]+/[0-9a-f]{40}/" {
                #{lernapps_geschuetzt.gsub("\n", "\n        ")}
                location ~ /\\. {
                    return 404;
                }
                try_files $uri $uri/ =404;
            }
            location / {
                return 404;
            }
        }

        map $lernapp_host $lernapp_permissions {
            default "#{lernapps_permissions}";
            include /lernapps/permissions.map;
        }

        # the test address of every registered app: test-<id>.<domain>/<commit>/
        # serves a checked version with the platform's interface; its owner
        # logs in there and saves test data only (include/lernapp_test.rb).
        # Before the block below, which would take test-<id> for an app id.
        server {
            listen 80;
            server_name "~^(?<lernapp_host>test-(?<lernapp>[a-z0-9][a-z0-9-]{1,38}[a-z0-9]))\\.#{LERNAPPS_DOMAIN.gsub('.', '\\.')}$";
            server_tokens off;
            access_log /var/log/nginx/access.log custom;
            charset utf-8;
            root /lernapps/versions/$lernapp;
            index index.html;
            #{lernapps_headers.gsub("\n", "\n    ")}
            add_header Permissions-Policy $lernapp_permissions always;
            add_header X-Robots-Tag "noindex" always;
            #{lernapps_404.gsub("\n", "\n    ")}
            #{lernapps_zugang.gsub("\n", "\n    ")}
            location ~ "^/[0-9a-f]{40}/_lernapp/lernapp-1\\.js$" {
                alias /usr/share/nginx/html/lernapps/lernapp-1.js;
            }
            location ~ "^/(?<lernapp_commit>[0-9a-f]{40})/_lernapp/app\\.json$" {
                limit_except GET {
                    deny all;
                }
                rewrite ^ /api/lernapp/v1/app/$lernapp?test=$lernapp_commit break;
                proxy_set_header Cookie "";
                proxy_set_header Authorization "";
                proxy_pass http://#{PROJECT_NAME}_ruby_1:3000;
            }
            location ~ "^/[0-9a-f]{40}/_lernapp/" {
                return 404;
            }
            location ~ "^/[0-9a-f]{40}/" {
                #{lernapps_geschuetzt.gsub("\n", "\n        ")}
                location ~ /\\. {
                    return 404;
                }
                try_files $uri $uri/ =404;
            }
            location / {
                return 404;
            }
        }

        server {
            listen 80;
            server_name "~^(?<lernapp_host>(?<lernapp>[a-z0-9][a-z0-9-]{1,38}[a-z0-9]))\\.#{LERNAPPS_DOMAIN.gsub('.', '\\.')}$";
            server_tokens off;
            access_log /var/log/nginx/access.log custom;
            charset utf-8;

            gzip on;
            gzip_vary on;
            gzip_min_length 1000;
            gzip_types text/plain text/css application/json application/javascript text/javascript image/svg+xml;

            root /lernapps/live/$lernapp;
            index index.html;

            add_header Content-Security-Policy "#{lernapps_csp}" always;
            add_header Permissions-Policy $lernapp_permissions always;
            add_header X-Content-Type-Options "nosniff" always;
            add_header Referrer-Policy "no-referrer" always;
            add_header Cross-Origin-Opener-Policy "same-origin" always;
            add_header Cache-Control "no-cache" always;

            #{lernapps_404.gsub("\n", "\n    ")}
            #{lernapps_zugang.gsub("\n", "\n    ")}
            # the platform's interface, never a copy inside the app
            location = /_lernapp/lernapp-1.js {
                alias /usr/share/nginx/html/lernapps/lernapp-1.js;
            }
            # what the script needs to know about the app, from the dashboard
            location = /_lernapp/app.json {
                limit_except GET {
                    deny all;
                }
                rewrite ^ /api/lernapp/v1/app/$lernapp break;
                proxy_set_header Cookie "";
                proxy_set_header Authorization "";
                proxy_pass http://#{PROJECT_NAME}_ruby_1:3000;
            }
            location ^~ /_lernapp/ {
                return 404;
            }
            # hidden files and folders of the repository
            location ~ /\\. {
                return 404;
            }
            location / {
                # static only, after the login check
                #{lernapps_geschuetzt.gsub("\n", "\n        ")}
                try_files $uri $uri/ =404;
            }
        }

    eos
    docker_compose[:services][:nginx][:volumes] << "#{LERNAPPS_PATH}:/lernapps:ro"
end

File::open(NGINX_CONFIG_PATH, 'w') do |f|
    f.write nginx_config
end
if NGINX_CONFIG_PATH != 'docker/nginx/default.conf'
    # the image contains docker/nginx/default.conf – mount the other one over it
    docker_compose[:services][:nginx][:volumes] << "./#{NGINX_CONFIG_PATH}:/etc/nginx/conf.d/default.conf:ro"
end
docker_compose[:services][:nginx][:depends_on] = [:ruby]

env = []
env << 'DEVELOPMENT=1' if DEVELOPMENT
env << 'PUMA_MIN_THREADS=0'
env << 'PUMA_MAX_THREADS=16'
# lets main.rb/parser.rb load another credentials file (test stack)
env << "DASHBOARD_CREDENTIALS=#{CREDENTIALS_FILE}" if defined?(CREDENTIALS_FILE)
rackup_command = lambda do |rackup_file, port|
    "rackup #{rackup_file} --server puma --env production --host 0.0.0.0 --port #{port}"
end
development_command = lambda do |command|
    "rerun -b --dir /app --ignore \"fragments/*\" -s SIGTERM -- #{command}"
end
docker_compose[:services][:ruby] = {
    :build => './docker/ruby',
    :volumes => ['./src/ruby:/app:ro',
                 './src/static:/static:ro',
                 "#{INPUT_DATA_PATH}:/data:ro",
                 "#{RAW_FILES_PATH}:/raw",
                 "#{VPLAN_FILES_PATH}:/vplan",
                 "#{INTERNAL_PATH}:/internal",
                 "#{GEN_FILES_PATH}:/gen"],
    :environment => env,
    :working_dir => '/app',
    :entrypoint =>  DEVELOPMENT ?
        development_command.call(rackup_command.call('config.ru', 3000)) :
        rackup_command.call('config.ru', 3000)}
docker_compose[:services][:ruby][:depends_on] ||= []
docker_compose[:services][:ruby][:depends_on] << :neo4j

docker_compose[:services][:neo4j] = {
    :build => './docker/neo4j',
    :volumes => ["#{NEO4J_DATA_PATH}:/data",
                 "#{NEO4J_LOGS_PATH}:/logs"],
    # Neo4j needs time for its checkpoint when stopping; Docker kills after
    # 10 s by default, which can leave damaged transaction logs behind
    :stop_grace_period => '120s',
}
# Neo4j 5 refuses to start with unknown settings (strict validation) – the
# 4.4 settings dbms_logs__timezone / dbms_allow__upgrade must not come back
docker_compose[:services][:neo4j][:environment] = [
    'NEO4J_AUTH=none',
]
docker_compose[:services][:neo4j][:user] = "#{UID}"

docker_compose[:services][:timetable] = YAML.load(docker_compose[:services][:ruby].to_yaml)
docker_compose[:services][:timetable]['entrypoint'] = DEVELOPMENT ?
            development_command.call(rackup_command.call('timetable-repl.ru', 8080)) :
            rackup_command.call('timetable-repl.ru', 8080)

docker_compose[:services][:ruby][:user] = "#{UID}"
docker_compose[:services][:timetable][:user] = "#{UID}"

if ENABLE_IMAGE_BOT
    docker_compose[:services][:image_bot] = YAML.load(docker_compose[:services][:ruby].to_yaml)
    docker_compose[:services][:image_bot]['entrypoint'] = DEVELOPMENT ?
                development_command.call(rackup_command.call('image-bot-repl.ru', 8080)) :
                rackup_command.call('image-bot-repl.ru', 8080)
end
docker_compose[:services][:mail_bot] = YAML.load(docker_compose[:services][:ruby].to_yaml)
docker_compose[:services][:mail_bot]['entrypoint'] = DEVELOPMENT ?
            development_command.call(rackup_command.call('mail-bot-repl.ru', 8080)) :
            rackup_command.call('mail-bot-repl.ru', 8080)

docker_compose[:services][:stats_bot] = YAML.load(docker_compose[:services][:ruby].to_yaml)
docker_compose[:services][:stats_bot]['entrypoint'] = DEVELOPMENT ?
            development_command.call(rackup_command.call('stats-bot-repl.ru', 8080)) :
            rackup_command.call('stats-bot-repl.ru', 8080)

docker_compose[:services][:vplan_watcher] = YAML.load(docker_compose[:services][:ruby].to_yaml)
docker_compose[:services][:vplan_watcher]['entrypoint'] = DEVELOPMENT ?
            'rerun -b --dir /app --ignore "fragments/*" -s SIGKILL \'ruby vplan-watcher.rb\'' :
            'ruby vplan-watcher.rb'

docker_compose[:services][:invitation_bot] = YAML.load(docker_compose[:services][:ruby].to_yaml)
docker_compose[:services][:invitation_bot]['entrypoint'] = DEVELOPMENT ?
            development_command.call(rackup_command.call('invitation-repl.ru', 8080)) :
            rackup_command.call('invitation-repl.ru', 8080)
docker_compose[:services][:ruby][:user] = "#{UID}"
docker_compose[:services][:invitation_bot][:user] = "#{UID}"

if ENABLE_MAIL_FORWARDER
    docker_compose[:services][:mail_forwarder] = YAML.load(docker_compose[:services][:ruby].to_yaml)
    docker_compose[:services][:mail_forwarder].delete(:depends_on)
    docker_compose[:services][:mail_forwarder]['entrypoint'] = DEVELOPMENT ? 'rerun -b --dir /app --ignore "fragments/*" -s SIGTERM \'ruby mail-forwarder.rb\'' : 'ruby mail-forwarder.rb'
    docker_compose[:services][:mail_forwarder][:user] = "#{UID}"
    docker_compose[:services][:mail_forwarder][:volumes] << "#{MAIL_FORWARDER_PATH}:/mails"
end

if ENABLE_NEXTCLOUD_SANDBOX
    FileUtils::mkpath(File::join(DATA_PATH, 'nextcloud', 'nextcloud'))
    FileUtils::mkpath(File::join(DATA_PATH, 'nextcloud', 'apps'))
    FileUtils::mkpath(File::join(DATA_PATH, 'nextcloud', 'config'))
    FileUtils::mkpath(File::join(DATA_PATH, 'nextcloud', 'data'))
    docker_compose[:services][:nextcloud] = {
        :build => './docker/nextcloud',
        :volumes => [
                     "#{File::join(DATA_PATH, 'nextcloud', 'nextcloud')}:/var/www/html",
                     "#{File::join(DATA_PATH, 'nextcloud', 'apps')}:/var/www/html/custom_apps",
                     "#{File::join(DATA_PATH, 'nextcloud', 'config')}:/var/www/html/config",
                     "#{File::join(DATA_PATH, 'nextcloud', 'data')}:/var/www/html/data",
                     ]
    }
    docker_compose[:services][:nextcloud][:environment] = [
        "SQLITE_DATABASE=nextcloud",
        "NEXTCLOUD_TRUSTED_DOMAINS=nextcloud",
        "NEXTCLOUD_ADMIN_USER=#{NEXTCLOUD_SANDBOX_INSTALL_ADMIN_USER}",
        "NEXTCLOUD_ADMIN_PASSWORD=#{NEXTCLOUD_SANDBOX_INSTALL_ADMIN_PASSWORD}",
    ]
    docker_compose[:services][:nextcloud][:user] = "#{UID}"
    # the same address as the dev nginx: this machine only, unless the
    # instance's owner opted in to the network (NGINX_HOST_ADDRESS)
    docker_compose[:services][:nextcloud][:ports] = ["#{DEV_NGINX_ADDRESS}:8024:80"]
end

unless DOCKER_NETWORK_SUBNET.nil?
    docker_compose[:networks] = {DOCKER_NETWORK_NAME => {:ipam => {:config => [{:subnet => DOCKER_NETWORK_SUBNET}]}}}
else
    docker_compose[:networks] = {DOCKER_NETWORK_NAME => {}}
end

docker_compose[:services][:weasyprint] = {:image => 'lgatica/weasyprint'}

# additional services an environment file may define (e.g. a test mail server)
# Development only, on by default (DEV_HOT_RELOAD = false in env.rb turns it
# off): changed include/*.rb files are reloaded in the web service on the next
# request instead of restarting it (src/ruby/dev_reloader.rb). Set here, after
# the bots were copied from the ruby service, so that only the web service
# gets it. Production output is unaffected.
if DEVELOPMENT && (!defined?(DEV_HOT_RELOAD) || DEV_HOT_RELOAD)
    docker_compose[:services][:ruby][:environment] = docker_compose[:services][:ruby][:environment] + ['DASHBOARD_HOT_RELOAD=1']
    docker_compose[:services][:ruby][:entrypoint] =
        "rerun -b --dir /app --ignore \"fragments/*\" --ignore \"include/*\" -s SIGTERM -- #{rackup_command.call('config.ru', 3000)}"
end

docker_compose[:services].merge!(EXTRA_SERVICES) if defined?(EXTRA_SERVICES)

docker_compose[:services][:nginx][:ports] = ["127.0.0.1:#{DEV_NGINX_PORT}:80"]
if DEVELOPMENT
    docker_compose[:services][:nginx][:ports] = ["#{DEV_NGINX_ADDRESS}:#{DEV_NGINX_PORT}:80"]
    if PUBLISH_EXTRA_DEV_PORTS
        docker_compose[:services][:neo4j][:ports] = ["127.0.0.1:#{DEV_NEO4J_PORT}:7474",
                                                     "127.0.0.1:7687:7687"]
        docker_compose[:services][:timetable][:ports] = ['127.0.0.1:8022:8080']
        docker_compose[:services][:invitation_bot][:ports] = ['127.0.0.1:8023:8080']
    end
elsif !defined?(RESTART_SERVICES) || RESTART_SERVICES
    docker_compose[:services].each_pair do |k, x|
        x[:restart] = :always
    end
end

# docker_compose[:services][:ruby][:extra_hosts] = ['host.docker.internal:host-gateway']

docker_compose[:services].each_pair do |k, v|
    v[:networks] = {DOCKER_NETWORK_NAME => {:aliases => [k]}}
    v[:environment] ||= []
    v[:environment] << "DASHBOARD_SERVICE=#{k}"
end
# Optional (env.rb), for uploading data in the dashboard (/datenpflege,
# src/ruby/data_repo.rb):
# - DATA_REPO_WRITABLE = true: the web service (only it) gets the data repo
#   a second time, writable, at /data-repo; /data stays read-only everywhere
# - DATA_REPO_PUSH = true: it pushes its commits (needs a deploy key); ssh
#   needs an entry for the services' user (UID) in /etc/passwd, which the
#   image doesn't have: a minimal one, mounted from this file (no file on
#   disk; docker compose 2.23 or newer)
# - DATA_REPO_GROUP = 33: the group the data repo belongs to (e.g. www-data);
#   the web service joins it, to write there
# - DATA_RELOAD_RESTARTS = false: services don't restart when the data
#   changes (test stack, whose services the E2E tests share)
# Without them the generated files stay as they were.
if defined?(DATA_REPO_WRITABLE) && DATA_REPO_WRITABLE
    docker_compose[:services][:ruby][:volumes] += ["#{INPUT_DATA_PATH}:/data-repo"]
    group = defined?(DATA_REPO_GROUP) ? DATA_REPO_GROUP : nil
    docker_compose[:services][:ruby][:group_add] = [group.to_s] if group
    if defined?(DATA_REPO_PUSH) && DATA_REPO_PUSH
        docker_compose[:services][:ruby][:environment] << 'DASHBOARD_DATA_REPO_PUSH=1'
        gid = group || UID
        docker_compose[:configs] = {
            'ruby_passwd' => { 'content' => "root:x:0:0:root:/root:/sbin/nologin\ndashboard:x:#{UID}:#{gid}:Dashboard:/tmp:/sbin/nologin\n" },
            'ruby_group' => { 'content' => "root:x:0:\ndashboard:x:#{gid}:\n" },
        }
        docker_compose[:services][:ruby][:configs] = [
            { 'source' => 'ruby_passwd', 'target' => '/etc/passwd' },
            { 'source' => 'ruby_group', 'target' => '/etc/group' },
        ]
    end
end
if defined?(DATA_RELOAD_RESTARTS) && !DATA_RELOAD_RESTARTS
    docker_compose[:services].each_value do |v|
        v[:environment] << 'DASHBOARD_DATA_RELOAD=off'
    end
end
unless DOCKER_NETWORK_RUBY_IP.nil?
    docker_compose[:services][:ruby][:networks][DOCKER_NETWORK_NAME][:ipv4_address] = DOCKER_NETWORK_RUBY_IP
end

# Optional: rotate the container logs (Docker keeps them forever otherwise),
# e.g. DOCKER_LOG_MAX_SIZE = '50m' and DOCKER_LOG_MAX_FILES = 5 in env.rb.
if defined?(DOCKER_LOG_MAX_SIZE) && DOCKER_LOG_MAX_SIZE
    docker_compose[:services].each_pair do |k, v|
        v[:logging] = {
            :driver => 'json-file',
            :options => {
                'max-size' => DOCKER_LOG_MAX_SIZE.to_s,
                'max-file' => (defined?(DOCKER_LOG_MAX_FILES) ? DOCKER_LOG_MAX_FILES : 5).to_s,
            },
        }
    end
end

File::open(COMPOSE_FILE_PATH, 'w') do |f|
    f.puts "# NOTICE: don't edit this file directly, use config.rb instead!\n"
    f.write(JSON::parse(docker_compose.to_json).to_yaml)
end

FileUtils::mkpath(LOGS_PATH)
FileUtils::cp('src/ruby/Gemfile', 'docker/ruby/')
FileUtils::cp('src/ruby/Gemfile.lock', 'docker/ruby/')
FileUtils::mkpath(File::join(RAW_FILES_PATH, 'uploads'))
FileUtils::mkpath(File::join(RAW_FILES_PATH, 'uploads/audio_comment'))
FileUtils::mkpath(File::join(RAW_FILES_PATH, 'uploads/images'))
FileUtils::mkpath(File::join(RAW_FILES_PATH, 'uploads/files'))
FileUtils::mkpath(GEN_FILES_PATH)
FileUtils::mkpath(File::join(GEN_FILES_PATH, 'i'))
FileUtils::mkpath(VPLAN_FILES_PATH)
FileUtils::mkpath(MAIL_FORWARDER_PATH)
FileUtils::mkpath(INTERNAL_PATH)
FileUtils::mkpath(File::join(INTERNAL_PATH, 'debug'))
FileUtils::mkpath(File::join(INTERNAL_PATH, 'sus_uploads/images'))
FileUtils::mkpath(File::join(INTERNAL_PATH, 'sus_uploads/pdf'))
FileUtils::mkpath(File::join(INTERNAL_PATH, 'poll_uploads/images'))
FileUtils::mkpath(NEO4J_DATA_PATH)
FileUtils::mkpath(NEO4J_LOGS_PATH)
FileUtils::mkpath(File::join(INTERNAL_PATH, 'aula_light'))
if defined?(LERNAPPS_DOMAIN) && LERNAPPS_DOMAIN
    # nginx refuses to start without the included map
    FileUtils::mkpath(File::join(LERNAPPS_PATH, 'live'))
    FileUtils::mkpath(File::join(LERNAPPS_PATH, 'versions'))
    permissions_map = File::join(LERNAPPS_PATH, 'permissions.map')
    FileUtils::touch(permissions_map) unless File.exist?(permissions_map)
end

if DEVELOPMENT && ARGV == ['up']
    Process.spawn('bash', './tailwind.sh')
end

# Neo4j 5 migration (review/2026-11/neo4j-5-migration.md): while the old 4.4
# store has been moved aside to neo4j-4.4 and the new one has not been marked
# as loaded, refuse to start anything – the dashboard would come up on an
# empty database and take writes the real data never sees. The steps of the
# window that start Neo4j and load the dump set NEO4J_MIGRATION=1. Without a
# neo4j-4.4 directory this changes nothing.
NEO4J_LEGACY_DATA_PATH = File::join(DATA_PATH, 'neo4j-4.4')
NEO4J_LOADED_MARKER = File::join(NEO4J_DATA_PATH, '.dashboard-data-loaded')
if %w(up start restart run create).include?(ARGV.first) &&
   Dir.exist?(File::join(NEO4J_LEGACY_DATA_PATH, 'databases')) &&
   !File.exist?(NEO4J_LOADED_MARKER) &&
   ENV['NEO4J_MIGRATION'] != '1'
    STDERR.puts <<~EOS
        Refusing to start: #{NEO4J_DATA_PATH} has not been marked as loaded
        (#{File.basename(NEO4J_LOADED_MARKER)}), but #{NEO4J_LEGACY_DATA_PATH}
        still holds the Neo4j 4.4 data. Follow review/2026-11/neo4j-5-migration.md.
        Set NEO4J_MIGRATION=1 to override, e.g. to start only neo4j for loading.
    EOS
    exit 1
end

`docker compose 2> /dev/null`
DOCKER_COMPOSE = ($? == 0) ? 'docker compose' : 'docker-compose'
compose_file_arg = COMPOSE_FILE_PATH == 'docker-compose.yaml' ? '' : " -f #{COMPOSE_FILE_PATH}"
system("#{DOCKER_COMPOSE} --compatibility#{compose_file_arg} --project-name #{PROJECT_NAME} #{ARGV.map { |x| '"' + x + '"'}.join(' ')}")
# pass on docker compose's result: ./test.sh unit (compose run) and scripts
# that call ./config.rb must see a failure as one
exit($?.exitstatus || 1) unless $?.success?
