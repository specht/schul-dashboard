require_relative 'test_helper'
require_app 'lernapps_hosts'
require 'tmpdir'

# The host script that sets up Lern-App addresses (lernapps_hosts.rb), with a
# runner that only pretends to run acme.sh, a2ensite and apachectl.
class LernappsHostsTest < Minitest::Test
    class FakeRunner
        attr_reader :commands

        def initialize(dirs, configtest_ok: true, issue_ok: true)
            @dirs = dirs
            @configtest_ok = configtest_ok
            @issue_ok = issue_ok
            @commands = []
        end

        def run(*cmd)
            @commands << cmd
            case cmd[0..1]
            in [_, '--issue'] then [@issue_ok, @issue_ok ? 'Cert success.' : "Verify error: Invalid response\n"]
            in [_, '--install-cert']
                %w(--cert-file --key-file --fullchain-file).each { |f| File.write(cmd[cmd.index(f) + 1], 'x') }
                [true, '']
            in ['a2ensite', _]
                File.write(File.join(@dirs[:enabled], "#{cmd[2]}.conf"), 'link')
                [true, '']
            in ['a2dissite', _]
                FileUtils.rm_f(File.join(@dirs[:enabled], "#{cmd[2]}.conf"))
                [true, '']
            in ['apachectl', 'configtest'] then [@configtest_ok, @configtest_ok ? 'Syntax OK' : 'AH00526: Syntax error']
            else [true, '']
            end
        end

        def write(path, text)
            File.write(path, text)
        end
    end

    def with_host
        Dir.mktmpdir do |root|
            dirs = { :sites => File.join(root, 'sites-available'), :enabled => File.join(root, 'sites-enabled'),
                     :certs => File.join(root, 'certs') }
            dirs.each_value { |d| FileUtils.mkpath(d) }
            options = {
                :domain => 'apps.example.org', :list => File.join(root, 'hosts.txt'),
                :status => File.join(root, 'hosts-status.json'), :acme => '/opt/acme.sh',
                :stateless => true, :cert_dir => dirs[:certs], :sites_dir => dirs[:sites],
                :listen => '192.0.2.1', :ssl_include => '/etc/apache2/ssl.include',
                :backend => 'http://localhost:8020/', :now => Time.at(0),
            }
            yield options, dirs
        end
    end

    def test_id_rules
        %w(abc musik-werkstatt a1b intervalle-hoeren).each { |id| assert LernappsHosts.valid_id?(id), id }
        ['ab', '-abc', 'abc-', 'a--b', 'ABC', 'a_b', 'a.b', 'a b', 'x' * 64, '../etc', 'abc;rm', "abc\nx"].each do |id|
            refute LernappsHosts.valid_id?(id), id.inspect
        end
    end

    def test_new_app_gets_certificate_and_site
        with_host do |options, dirs|
            File.write(options[:list], "musikwerkstatt\n")
            runner = FakeRunner.new(dirs)
            status = LernappsHosts.sync(options, runner)
            assert_equal 'ok', status['musikwerkstatt']['state']
            issue = runner.commands.find { |c| c[1] == '--issue' }
            assert_equal ['/opt/acme.sh', '--issue', '-d', 'musikwerkstatt.apps.example.org', '--stateless'], issue
            site = File.read(File.join(dirs[:sites], 'dashboard-lernapp-musikwerkstatt.conf'))
            assert site.start_with?(LernappsHosts::MARKER)
            assert_includes site, '<VirtualHost 192.0.2.1:443>'
            assert_includes site, 'ServerName musikwerkstatt.apps.example.org'
            assert_includes site, 'Include /etc/apache2/ssl.include'
            assert_includes site, 'ProxyPreserveHost On'
            assert_includes site, "SSLCertificateKeyFile #{dirs[:certs]}/musikwerkstatt.key"
            assert_includes site, 'ProxyPass / http://localhost:8020/'
            assert_includes runner.commands, ['a2ensite', '-q', 'dashboard-lernapp-musikwerkstatt']
            assert_equal ['apachectl', 'configtest'], runner.commands[-2]
            assert_equal ['systemctl', 'reload', 'apache2'], runner.commands[-1]
            assert_equal 'ok', JSON.parse(File.read(options[:status]))['musikwerkstatt']['state']
        end
    end

    def test_nothing_to_do_changes_nothing
        with_host do |options, dirs|
            File.write(options[:list], "musikwerkstatt\n")
            LernappsHosts.sync(options, FakeRunner.new(dirs))
            runner = FakeRunner.new(dirs)
            LernappsHosts.sync(options, runner)
            assert_empty runner.commands
        end
    end

    def test_invalid_ids_never_reach_a_command
        with_host do |options, dirs|
            File.write(options[:list], "# Kommentar\n\nok-app\n../../etc/passwd\nx;reboot\nAb\n$(id)\n")
            runner = FakeRunner.new(dirs)
            _, err = capture_io { LernappsHosts.sync(options, runner) }
            assert_match(/ignored invalid id/, err)
            hosts = runner.commands.select { |c| c[1] == '--issue' }.map { |c| c[3] }
            assert_equal ['ok-app.apps.example.org'], hosts
            assert_equal ['dashboard-lernapp-ok-app.conf'], Dir.children(dirs[:sites])
        end
    end

    def test_failed_certificate_is_reported_and_no_site_written
        with_host do |options, dirs|
            File.write(options[:list], "musikwerkstatt\n")
            status = LernappsHosts.sync(options, FakeRunner.new(dirs, issue_ok: false))
            assert_equal 'fehler', status['musikwerkstatt']['state']
            assert_match(/Zertifikat: Verify error/, status['musikwerkstatt']['message'])
            assert_empty Dir.children(dirs[:sites])
        end
    end

    def test_failed_certificate_waits_an_hour_before_the_next_try
        with_host do |options, dirs|
            File.write(options[:list], "musikwerkstatt\n")
            LernappsHosts.sync(options, FakeRunner.new(dirs, issue_ok: false))
            runner = FakeRunner.new(dirs)
            status = LernappsHosts.sync(options.merge(:now => Time.at(30 * 60)), runner)
            assert_empty runner.commands.select { |c| c[1] == '--issue' }
            assert_equal 'fehler', status['musikwerkstatt']['state']
            status = LernappsHosts.sync(options.merge(:now => Time.at(61 * 60)), runner)
            assert_equal 1, runner.commands.count { |c| c[1] == '--issue' }
            assert_equal 'ok', status['musikwerkstatt']['state']
        end
    end

    def test_failed_configtest_switches_new_sites_off_again
        with_host do |options, dirs|
            File.write(options[:list], "musikwerkstatt\n")
            runner = FakeRunner.new(dirs, configtest_ok: false)
            status = LernappsHosts.sync(options, runner)
            assert_equal 'fehler', status['musikwerkstatt']['state']
            assert_includes runner.commands, ['a2dissite', '-q', 'dashboard-lernapp-musikwerkstatt']
            refute_includes runner.commands, ['systemctl', 'reload', 'apache2']
            assert_empty Dir.children(dirs[:enabled])
        end
    end

    def test_removed_app_is_switched_off_but_foreign_sites_stay
        with_host do |options, dirs|
            File.write(options[:list], "musikwerkstatt\n")
            LernappsHosts.sync(options, FakeRunner.new(dirs))
            # a site of the same name pattern that this script did not write
            File.write(File.join(dirs[:sites], 'dashboard-lernapp-handarbeit.conf'), "<VirtualHost *:443>\n</VirtualHost>\n")
            File.write(File.join(dirs[:enabled], 'dashboard-lernapp-handarbeit.conf'), 'link')
            File.write(options[:list], "")
            runner = FakeRunner.new(dirs)
            LernappsHosts.sync(options, runner)
            assert_includes runner.commands, ['a2dissite', '-q', 'dashboard-lernapp-musikwerkstatt']
            refute_includes runner.commands, ['a2dissite', '-q', 'dashboard-lernapp-handarbeit']
            assert_equal ['systemctl', 'reload', 'apache2'], runner.commands.last
        end
    end

    # the preview is needed before the first app is enabled: with an empty
    # list, --also still sets it up, and it is never switched off
    def test_also_sets_up_the_preview_with_an_empty_list
        with_host do |options, dirs|
            File.write(options[:list], "")
            options[:also] = ['vorschau']
            runner = FakeRunner.new(dirs)
            status = LernappsHosts.sync(options, runner)
            assert_equal 'ok', status['vorschau']['state']
            assert_includes runner.commands, ['/opt/acme.sh', '--issue', '-d', 'vorschau.apps.example.org', '--stateless']
            assert_includes runner.commands, ['a2ensite', '-q', 'dashboard-lernapp-vorschau']
            File.write(options[:list], "musikwerkstatt\n")
            LernappsHosts.sync(options, FakeRunner.new(dirs))
            File.write(options[:list], "")
            runner = FakeRunner.new(dirs)
            LernappsHosts.sync(options, runner)
            assert_includes runner.commands, ['a2dissite', '-q', 'dashboard-lernapp-musikwerkstatt']
            refute_includes runner.commands, ['a2dissite', '-q', 'dashboard-lernapp-vorschau']
        end
    end

    # the test address of an app with a long id is still one valid name
    def test_test_addresses_of_long_ids
        assert LernappsHosts.valid_id?("test-#{'a' * 40}")
        refute LernappsHosts.valid_id?('a' * 64)
    end

    # permissions.map changed: the dashboard's nginx reloads once
    def test_nginx_reloads_when_the_permissions_change
        with_host do |options, dirs|
            File.write(options[:list], "")
            options[:permissions] = File.join(dirs[:certs], '..', 'permissions.map')
            options[:nginx_container] = 'dashboard_nginx_1'
            File.write(options[:permissions], "test-abc \"microphone=(self)\";\n")
            reload = ['docker', 'exec', 'dashboard_nginx_1', 'nginx', '-s', 'reload']
            runner = FakeRunner.new(dirs)
            LernappsHosts.sync(options, runner)
            assert_includes runner.commands, reload
            runner = FakeRunner.new(dirs)
            LernappsHosts.sync(options, runner)
            refute_includes runner.commands, reload
            File.write(options[:permissions], "")
            runner = FakeRunner.new(dirs)
            LernappsHosts.sync(options, runner)
            assert_includes runner.commands, reload
        end
    end

    def test_options_are_checked
        base = %w(--domain apps.example.org --list l --status s --acme a --stateless --cert-dir c --listen 192.0.2.1 --backend http://localhost:8020/)
        assert_equal 'apps.example.org', LernappsHosts.parse_options(base.dup)[:domain]
        assert_raises(ArgumentError) { LernappsHosts.parse_options(base[2..]) }
        assert_raises(ArgumentError) { LernappsHosts.parse_options(base + %w(--webroot w)) }
        assert_raises(ArgumentError) { LernappsHosts.parse_options(base.map { |x| x == '192.0.2.1' ? '1.2.3.4 x' : x }) }
        bad_domain = base.dup.tap { |b| b[1] = 'apps.example.org;x' }
        assert_raises(ArgumentError) { LernappsHosts.parse_options(bad_domain) }
        bad_backend = base.dup.tap { |b| b[-1] = 'http://localhost:8020/ x' }
        assert_raises(ArgumentError) { LernappsHosts.parse_options(bad_backend) }
        assert_equal %w(vorschau), LernappsHosts.parse_options(base + %w(--also vorschau))[:also]
        assert_raises(ArgumentError) { LernappsHosts.parse_options(base + ['--also', 'x;y']) }
        assert_equal 'gyst_nginx_1', LernappsHosts.parse_options(base + %w(--nginx-reload gyst_nginx_1 --permissions p))[:nginx_container]
        assert_raises(ArgumentError) { LernappsHosts.parse_options(base + %w(--nginx-reload gyst_nginx_1)) }
        assert_raises(ArgumentError) { LernappsHosts.parse_options(base + ['--nginx-reload', 'x;y', '--permissions', 'p']) }
    end
end
