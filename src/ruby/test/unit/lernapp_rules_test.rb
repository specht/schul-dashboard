require_relative 'test_helper'
require 'tmpdir'
require_app 'lernapp_rules'

# Lern-Apps (lernapp_rules.rb): the id is also the app's address
# (<id>.<app domain>), so it follows the rules for a host name and keeps
# clear of the infrastructure's names; the repository is a public https
# address on Codeberg, GitHub or GitLab, normalised.
class LernAppRulesTest < Minitest::Test
    def test_valid_ids
        %w(abc intervalle-hoeren kopfrechnen 5er-reihe a1b noten-lesen-2).each do |id|
            assert_nil LernAppRules.id_error(id), id
        end
        assert_nil LernAppRules.id_error('a' * 40)
    end

    def test_too_short_or_too_long
        refute_nil LernAppRules.id_error('')
        refute_nil LernAppRules.id_error(nil)
        refute_nil LernAppRules.id_error('ab')
        refute_nil LernAppRules.id_error('a' * 41)
    end

    def test_bad_characters
        %w(Intervalle noten_lesen über a.b a/b a+b).each do |id|
            refute_nil LernAppRules.id_error(id), id
        end
        refute_nil LernAppRules.id_error('mit leerzeichen')
    end

    def test_hyphens
        refute_nil LernAppRules.id_error('-abc')
        refute_nil LernAppRules.id_error('abc-')
        refute_nil LernAppRules.id_error('ab--cd')
        refute_nil LernAppRules.id_error('xn--abc')
        assert_nil LernAppRules.id_error('ab-cd')
    end

    def test_reserved
        %w(www api mail dashboard admin apps app static cdn test preview vorschau status auth login).each do |id|
            assert_includes LernAppRules::RESERVED_IDS, id
            assert_match(/reserviert/, LernAppRules.id_error(id), id)
        end
    end

    def test_repo_normalised
        assert_equal ['https://codeberg.org/name/meine-app', nil], LernAppRules.normalize_repo('https://codeberg.org/name/meine-app')
        assert_equal ['https://github.com/Name/App.Repo', nil], LernAppRules.normalize_repo(' https://github.com/Name/App.Repo.git/ ')
        assert_equal ['https://github.com/name/app', nil], LernAppRules.normalize_repo('https://GitHub.com/name/app/')
        assert_equal ['https://gitlab.com/gruppe/untergruppe/app', nil], LernAppRules.normalize_repo('https://gitlab.com/gruppe/untergruppe/app.git')
    end

    def test_repo_refused
        [
            '',
            'http://codeberg.org/name/app',
            'git@github.com:name/app.git',
            'ssh://github.com/name/app',
            'https://example.com/name/app',
            'https://github.com.example.com/name/app',
            'https://user@github.com/name/app',
            'https://github.com:443/name/app',
            'https://github.com/name',
            'https://github.com/name/app/tree/main',
            'https://github.com//app',
            'https://github.com/name/app?tab=readme',
            'https://github.com/name/..',
            'https://gitlab.com/gruppe/app/-/tree/main',
            'https://codeberg.org/' + 'a' * 300,
        ].each do |url|
            repo, error = LernAppRules.normalize_repo(url)
            assert_nil repo, url
            refute_nil error, url
        end
    end

    def test_subjects_without_lk_gk_and_non_subjects
        names = ['Chemie LK', 'Chemie GK', 'Chemie', 'Musik', 'Schulleitung', 'Bereitschaft', 'Erweiterte Schulleitung', 'Ästhetik', 'Biologie']
        assert_equal ['Ästhetik', 'Biologie', 'Chemie', 'Musik'], LernAppRules.subject_names(names)
    end

    def test_labels
        assert_equal 'Stufe 0: Bleibt auf dem Gerät', LernAppRules.level_label(0)
        assert_equal 'Mikrofon, MIDI', LernAppRules.capabilities_label(%w(microphone midi))
        assert_equal 'keine', LernAppRules.capabilities_label([])
    end
end

# The deploy key of a private repository: ed25519, the private key only on
# the server with mode 0600, the public key in OpenSSH format.
class LernAppKeysTest < Minitest::Test
    def setup
        skip 'ssh-keygen not installed' unless system('sh', '-c', 'command -v ssh-keygen', :out => File::NULL, :err => File::NULL)
        @old = LernAppKeys.base_dir
        @dir = Dir.mktmpdir('lernapp-keys')
        LernAppKeys.base_dir = File.join(@dir, 'keys')
    end

    def teardown
        return unless @dir
        LernAppKeys.base_dir = @old
        FileUtils.rm_rf(@dir)
    end

    def test_key_pair
        pub = LernAppKeys.ensure('kopfrechnen', 'lernapp-kopfrechnen@apps.example')
        assert_match(/\Assh-ed25519 AAAA[A-Za-z0-9+\/=]+ lernapp-kopfrechnen@apps\.example\z/, pub)
        path = File.join(LernAppKeys.base_dir, 'kopfrechnen')
        assert_equal 0o600, File.stat(path).mode & 0o777
        assert_match(/\A-----BEGIN OPENSSH PRIVATE KEY-----/, File.read(path))
        # once per app: asked again, the same key
        assert_equal pub, LernAppKeys.ensure('kopfrechnen', 'x')
        assert_equal pub, LernAppKeys.public_key('kopfrechnen')
        LernAppKeys.remove('kopfrechnen')
        refute File.exist?(path)
        assert_nil LernAppKeys.public_key('kopfrechnen')
    end

    def test_only_valid_ids_become_paths
        assert_raises(ArgumentError) { LernAppKeys.path('../etc') }
        assert_raises(ArgumentError) { LernAppKeys.path('') }
    end
end
