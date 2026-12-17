#!/usr/bin/env ruby
# Lern-Apps: sets up the address of every enabled app on a host whose web
# server (Apache, outside Docker) terminates TLS – see
# review/2026-12/learning-apps.md, »Hosting«. Runs on the host, as root, from
# a timer; not loaded by the dashboard. Install a root-owned copy (e.g. in
# /usr/local/sbin) rather than running it from the checkout.
#
# The dashboard writes the ids of all enabled apps into a list (one per line).
# For each id this script
#   1. gets a certificate for <id>.<domain> over HTTP-01 (acme.sh, stateless
#      – the port-80 site answers the challenge – or with a webroot),
#   2. writes an Apache site from a template (proxy to the dashboard's nginx,
#      which serves the app files and their Content Security Policy),
#   3. switches off the sites of ids that left the list (certificates stay),
#   4. tests the configuration and reloads Apache – if the test fails, the
#      sites switched on in this run are switched off again,
#   5. writes a status file the dashboard shows on its review page.
#
# The list comes from the web application, so it is not trusted: every id is
# checked against the id pattern again, ids never reach a shell string, and at
# most »a certificate and a site for a valid name under <domain>« can follow
# from it. Only sites this script wrote (marker line) are switched off.
#
#   lernapps_hosts.rb --domain apps.example.org --list …/hosts.txt \
#       --status …/hosts-status.json --acme /root/.acme.sh/acme.sh \
#       (--stateless | --webroot /var/www/letsencrypt) --cert-dir /etc/ssl/dashboard-lernapps \
#       --listen 192.0.2.1 --backend http://localhost:8020/ \
#       [--ssl-include /etc/apache2/ssl.include] [--sites-dir /etc/apache2/sites-available]
#       [--template site.conf] [--also vorschau] [--dry-run]
#       [--nginx-reload <dashboard's nginx container> --permissions …/permissions.map]
#
# acme.sh finds its account through HOME: a systemd unit needs
# Environment=HOME=/root (without it, acme.sh looks in /.acme.sh and fails
# with »Only RSA or EC key is supported«).
#
# --also (repeatable) names an address that is set up in any case, whatever
# the list says: the platform's preview (vorschau.<domain>), which the review
# needs before the first app is enabled.

require 'digest'
require 'json'
require 'optparse'
require 'fileutils'
require 'open3'
require 'time'

module LernappsHosts
    # an app's id, or test-<id> (its test address): one DNS label
    ID_PATTERN = /\A[a-z0-9][a-z0-9-]{1,61}[a-z0-9]\z/
    CONTAINER_PATTERN = /\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}\z/
    MARKER = '# managed by lernapps_hosts.rb – changes are overwritten'
    # the Apache sites it writes: dashboard-lernapp-<id>.conf (the host runs
    # other things too; everything of this script carries the dashboard's name)
    SITE_PREFIX = 'dashboard-lernapp-'
    DEFAULT_TEMPLATE = <<~EOS
        #{MARKER}
        <VirtualHost {{LISTEN}}:443>
            ServerName {{HOST}}
            {{SSL}}
            SSLCertificateFile {{CERT}}
            SSLCertificateKeyFile {{KEY}}
            SSLCertificateChainFile {{CHAIN}}
            ProxyPreserveHost On
            RequestHeader set X-Forwarded-Proto "https"
            RequestHeader set Connection ""
            ProxyPass / {{BACKEND}}
            ProxyPassReverse / {{BACKEND}}
        </VirtualHost>
    EOS

    def self.valid_id?(id)
        !!(id =~ ID_PATTERN) && !id.include?('--')
    end

    # [ids, rejected lines] – invalid lines are reported, never used
    def self.read_ids(path)
        return [[], []] unless File.exist?(path)
        ids = []
        rejected = []
        File.readlines(path, chomp: true).each do |line|
            line = line.strip
            next if line.empty? || line.start_with?('#')
            valid_id?(line) ? ids << line : rejected << line[0, 60]
        end
        [ids.uniq.sort, rejected]
    end

    def self.site_text(template, host:, cert:, key:, chain:, backend:, listen: '*', ssl_include: nil)
        ssl = ssl_include ? "Include #{ssl_include}" : 'SSLEngine on'
        text = template.gsub('{{HOST}}', host).gsub('{{CERT}}', cert).gsub('{{KEY}}', key)
                       .gsub('{{CHAIN}}', chain).gsub('{{BACKEND}}', backend)
                       .gsub('{{LISTEN}}', listen).gsub('{{SSL}}', ssl)
        text.start_with?(MARKER) ? text : "#{MARKER}\n#{text}"
    end

    # runs commands (argument arrays, never shell strings) and writes files
    class Runner
        attr_reader :log

        def initialize(dry_run: false)
            @dry_run = dry_run
            @log = []
        end

        # [ok, output]
        def run(*cmd)
            @log << cmd.join(' ')
            return [true, ''] if @dry_run
            out, status = Open3.capture2e(*cmd)
            [status.success?, out]
        end

        def write(path, text)
            @log << "write #{path}"
            return if @dry_run
            tmp = "#{path}.tmp"
            File.write(tmp, text)
            File.rename(tmp, path)
        end
    end

    # after a failed certificate, wait before the next try (Let's Encrypt
    # allows only a few failed validations per name and hour)
    RETRY_AFTER = 3600

    def self.read_status(path)
        JSON.parse(File.read(path))
    rescue StandardError
        {}
    end

    def self.short(out)
        out.to_s.lines.last(3).join.strip[0, 300]
    end

    # one pass; returns the status per id (also written to options[:status])
    def self.sync(options, runner)
        template = options[:template] ? File.read(options[:template]) : DEFAULT_TEMPLATE
        sites_dir = options[:sites_dir]
        enabled_dir = options[:enabled_dir] || File.join(File.dirname(sites_dir), 'sites-enabled')
        ids, rejected = read_ids(options[:list])
        rejected.each { |line| warn "ignored invalid id: #{line.inspect}" }
        ids = (ids + (options[:also] || [])).uniq.sort
        now = options[:now] || Time.now
        previous = read_status(options[:status])
        status = {}
        changed = false
        enabled_now = []

        ids.each do |id|
            host = "#{id}.#{options[:domain]}"
            cert = File.join(options[:cert_dir], "#{id}.cer")
            key = File.join(options[:cert_dir], "#{id}.key")
            chain = File.join(options[:cert_dir], "#{id}.fullchain.cer")
            name = "#{SITE_PREFIX}#{id}"
            site = File.join(sites_dir, "#{name}.conf")
            unless File.exist?(cert) && File.exist?(key)
                before = previous[id] || {}
                if before['state'] == 'fehler' && before['failed_at'] &&
                   now - Time.iso8601(before['failed_at']) < RETRY_AFTER
                    status[id] = before
                    next
                end
                challenge = options[:stateless] ? ['--stateless'] : ['--webroot', options[:webroot]]
                ok, out = runner.run(options[:acme], '--issue', '-d', host, *challenge)
                # a certificate issued before but not installed: acme.sh skips
                unless ok || out.include?('Domains not changed')
                    status[id] = { 'state' => 'fehler', 'message' => "Zertifikat: #{short(out)}", 'failed_at' => now.iso8601 }
                    next
                end
                ok, out = runner.run(options[:acme], '--install-cert', '-d', host,
                                     '--cert-file', cert, '--key-file', key, '--fullchain-file', chain,
                                     '--reloadcmd', 'systemctl reload apache2')
                unless ok
                    status[id] = { 'state' => 'fehler', 'message' => "Zertifikat einspielen: #{short(out)}" }
                    next
                end
            end
            text = site_text(template, host: host, cert: cert, key: key, chain: chain, backend: options[:backend],
                             listen: options[:listen], ssl_include: options[:ssl_include])
            unless File.exist?(site) && File.read(site) == text
                runner.write(site, text)
                changed = true
            end
            unless File.exist?(File.join(enabled_dir, "#{name}.conf"))
                runner.run('a2ensite', '-q', name)
                enabled_now << id
                changed = true
            end
            status[id] = { 'state' => 'ok' }
        end

        # sites of ids that left the list
        Dir[File.join(sites_dir, "#{SITE_PREFIX}*.conf")].sort.each do |path|
            name = File.basename(path, '.conf')
            id = name.delete_prefix(SITE_PREFIX)
            next if ids.include?(id)
            next unless File.read(path).start_with?(MARKER)
            next unless File.exist?(File.join(enabled_dir, "#{name}.conf"))
            runner.run('a2dissite', '-q', name)
            changed = true
        end

        if changed
            ok, out = runner.run('apachectl', 'configtest')
            if ok
                runner.run('systemctl', 'reload', 'apache2')
            else
                enabled_now.each do |id|
                    runner.run('a2dissite', '-q', "#{SITE_PREFIX}#{id}")
                    status[id] = { 'state' => 'fehler', 'message' => "Konfiguration: #{short(out)}" }
                end
            end
        end

        reload_nginx_if_permissions_changed(options, runner)

        status.each_value { |s| s['checked_at'] = now.iso8601 }
        runner.write(options[:status], JSON.pretty_generate(status) + "\n")
        status
    end

    # the dashboard's nginx reads the apps' device permissions from a map
    # (permissions.map) only when it starts or reloads: after it changed,
    # reload it (remembered by its digest next to the certificates)
    def self.reload_nginx_if_permissions_changed(options, runner)
        return unless options[:nginx_container] && options[:permissions]
        digest = File.exist?(options[:permissions]) ? Digest::SHA256.file(options[:permissions]).hexdigest : ''
        mark = File.join(options[:cert_dir], '.permissions.sha256')
        return if File.exist?(mark) && File.read(mark).strip == digest
        ok, out = runner.run('docker', 'exec', options[:nginx_container], 'nginx', '-s', 'reload')
        if ok
            runner.write(mark, "#{digest}\n")
        else
            warn "nginx reload failed: #{short(out)}"
        end
    end

    def self.parse_options(argv)
        options = { :sites_dir => '/etc/apache2/sites-available', :dry_run => false }
        OptionParser.new do |o|
            o.on('--domain D') { |v| options[:domain] = v }
            o.on('--list PATH') { |v| options[:list] = v }
            o.on('--status PATH') { |v| options[:status] = v }
            o.on('--acme PATH') { |v| options[:acme] = v }
            o.on('--webroot PATH') { |v| options[:webroot] = v }
            o.on('--stateless') { options[:stateless] = true }
            o.on('--listen ADDRESS') { |v| options[:listen] = v }
            o.on('--ssl-include PATH') { |v| options[:ssl_include] = v }
            o.on('--cert-dir PATH') { |v| options[:cert_dir] = v }
            o.on('--sites-dir PATH') { |v| options[:sites_dir] = v }
            o.on('--backend URL') { |v| options[:backend] = v }
            o.on('--template PATH') { |v| options[:template] = v }
            o.on('--also ID') { |v| (options[:also] ||= []) << v }
            o.on('--nginx-reload CONTAINER') { |v| options[:nginx_container] = v }
            o.on('--permissions PATH') { |v| options[:permissions] = v }
            o.on('--dry-run') { options[:dry_run] = true }
        end.parse!(argv)
        %i(domain list status acme cert_dir listen backend).each do |k|
            raise ArgumentError, "missing --#{k.to_s.tr('_', '-')}" unless options[k]
        end
        (options[:also] || []).each { |id| raise ArgumentError, "bad --also #{id.inspect}" unless valid_id?(id) }
        raise ArgumentError, 'bad --nginx-reload' if options[:nginx_container] && options[:nginx_container] !~ CONTAINER_PATTERN
        raise ArgumentError, '--nginx-reload and --permissions go together' unless !!options[:nginx_container] == !!options[:permissions]
        raise ArgumentError, 'either --stateless or --webroot' unless !!options[:stateless] ^ !!options[:webroot]
        raise ArgumentError, 'bad --listen' unless options[:listen] =~ /\A(\*|\d{1,3}(\.\d{1,3}){3}|\[[0-9a-f:]+\])\z/
        raise ArgumentError, 'bad --domain' unless options[:domain] =~ /\A[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+\z/
        raise ArgumentError, 'bad --backend' unless options[:backend] =~ /\Ahttp:\/\/[a-z0-9.-]+(:\d+)?\/\z/
        options
    end
end

if __FILE__ == $0
    begin
        options = LernappsHosts.parse_options(ARGV)
    rescue ArgumentError, OptionParser::ParseError => e
        abort e.message
    end
    runner = LernappsHosts::Runner.new(dry_run: options[:dry_run])
    FileUtils.mkpath(options[:cert_dir]) unless options[:dry_run]
    LernappsHosts.sync(options, runner)
    puts runner.log if options[:dry_run]
end
