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

    # test-<id> is every app's test address
    def test_test_prefix_is_reserved
        assert_match(/Testmodus/, LernAppRules.id_error('test-noten'))
        assert_nil LernAppRules.id_error('testnoten')
        assert_nil LernAppRules.id_error('noten-test')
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
        assert_equal 'Stufe 0: Nur auf dem Gerät', LernAppRules.level_label(0)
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

# The list of active apps for the host script (hosts.txt) and its answer
# (hosts-status.json).
class LernAppHostsTest < Minitest::Test
    def setup
        @old_dir = LernAppHosts.dir
        @dir = Dir.mktmpdir('lernapp-hosts')
        LernAppHosts.dir = File.join(@dir, 'lernapps')
    end

    def teardown
        LernAppHosts.dir = @old_dir
        FileUtils.rm_rf(@dir)
    end

    def test_writes_active_ids_and_every_test_address_sorted
        ids = LernAppHosts.write([
            {:id => 'zahlenstrahl', :status => 'aktiv'},
            {:id => 'angemeldet-app', :status => 'angemeldet'},
            {:id => 'intervalle', :status => 'aktiv'},
            {:id => 'zurueck', :status => 'zurückgegeben'},
            {:id => 'intervalle', :status => 'aktiv'},
        ])
        # the previews' host always, a reserved name; the test address of
        # every registered app, also before it is enabled
        expected = %w(intervalle test-angemeldet-app test-intervalle test-zahlenstrahl test-zurueck vorschau zahlenstrahl)
        assert_equal expected, ids
        assert_equal expected.map { |id| "#{id}\n" }.join, File.read(LernAppHosts.list_path)
    end

    def test_no_apps_give_only_the_previews
        LernAppHosts.write([{:id => 'abc', :status => 'aktiv'}])
        LernAppHosts.write([])
        assert_equal "vorschau\n", File.read(LernAppHosts.list_path)
    end

    def test_invalid_ids_never_reach_the_list
        LernAppHosts.write([{:id => "a\nb", :status => 'aktiv'}, {:id => '../x', :status => 'aktiv'}, {:id => 'www', :status => 'aktiv'}])
        assert_equal "vorschau\n", File.read(LernAppHosts.list_path)
    end

    # written to a temporary file and renamed: no half list, no leftovers
    def test_written_atomically
        LernAppHosts.write([{:id => 'abc', :status => 'aktiv'}])
        renamed = []
        File.singleton_class.alias_method(:orig_rename, :rename)
        File.define_singleton_method(:rename) { |a, b| renamed << [a, b]; orig_rename(a, b) }
        begin
            LernAppHosts.write([{:id => 'def', :status => 'aktiv'}])
        ensure
            File.singleton_class.alias_method(:rename, :orig_rename)
        end
        assert_equal 1, renamed.size
        assert_equal LernAppHosts.list_path, renamed[0][1]
        assert_equal File.dirname(LernAppHosts.list_path), File.dirname(renamed[0][0])
        assert_equal ['hosts.txt'], Dir.children(LernAppHosts.dir)
        assert_equal "def\ntest-def\nvorschau\n", File.read(LernAppHosts.list_path)
    end

    def test_status_missing_or_broken_is_empty
        assert_equal({}, LernAppHosts.read_status)
        FileUtils.mkdir_p(LernAppHosts.dir)
        File.write(LernAppHosts.status_path, '{"abc": {"state": "ok"')
        assert_equal({}, LernAppHosts.read_status)
        File.write(LernAppHosts.status_path, '["abc"]')
        assert_equal({}, LernAppHosts.read_status)
    end

    def test_status_entries
        FileUtils.mkdir_p(LernAppHosts.dir)
        File.write(LernAppHosts.status_path, {
            'abc' => {'state' => 'ok', 'message' => '', 'checked_at' => '2026-12-17T10:00:00Z'},
            'def' => {'state' => 'fehler', 'message' => 'Zertifikat fehlt', 'checked_at' => '2026-12-17T10:00:00Z'},
            'ghi' => {'state' => 'unbekannt'},
            'jkl' => 'ok',
        }.to_json)
        status = LernAppHosts.read_status
        assert_equal %w(abc def), status.keys.sort
        assert_equal 'fehler', status['def']['state']
        assert_equal 'Zertifikat fehlt', status['def']['message']
    end
end

# Who a teacher may give an app to, and whom an assignment reaches.
class LernAppTargetsTest < Minitest::Test
    DATA = {
        :lessons_for_shorthand => {'Mül' => ['ma-5a', 'de-11', 'team-5', 'old'], 'Sch' => ['bio-6b']},
        :lesson_keys => {'ma-5a' => {}, 'de-11' => {}, 'team-5' => {}, 'bio-6b' => {}},
        :schueler_for_lesson => {'ma-5a' => %w(a@s b@s), 'de-11' => %w(c@s a@s), 'team-5' => [], 'bio-6b' => %w(d@s)},
        :klassen_for_shorthand => {'Mül' => %w(5a 11), 'Sch' => %w(6b)},
        :klassenleiter => {'7c' => %w(Mül Kra), '12' => %w(Sch), '6b' => []},
        :klassen_order => %w(5a 6b 7c 11 12),
    }

    def test_allowed_targets
        allowed = LernAppTargets.allowed('Mül', DATA)
        # a meeting without students and a lesson that no longer exists are no courses
        assert_equal %w(ma-5a de-11), allowed[:courses]
        # taught 5a, leads 7c; year 11 only through its course
        assert_equal %w(5a 7c), allowed[:klassen]
        assert_equal %w(a@s b@s c@s), allowed[:students]
    end

    def test_leading_an_upper_school_year
        assert_equal %w(6b 12), LernAppTargets.allowed('Sch', DATA)[:klassen]
    end

    def test_nothing_for_unknown_teachers
        assert_equal({:courses => [], :klassen => [], :students => []}, LernAppTargets.allowed('Xyz', DATA))
    end

    def test_applies
        course = {:kind => 'course', :lesson_key => 'ma-5a'}
        klasse = {:kind => 'class', :klasse => '5a'}
        students = {:kind => 'students', :emails => %w(b@s)}
        assert LernAppTargets.applies?(course, 'a@s', '5a', ['ma-5a'])
        refute LernAppTargets.applies?(course, 'c@s', '11', ['de-11'])
        assert LernAppTargets.applies?(klasse, 'x@s', '5a', [])
        refute LernAppTargets.applies?(klasse, 'x@s', '5b', ['ma-5a'])
        refute LernAppTargets.applies?(klasse, 'x@s', nil, [])
        assert LernAppTargets.applies?(students, 'b@s', '5a', [])
        refute LernAppTargets.applies?(students, 'a@s', '5a', ['ma-5a'])
        refute LernAppTargets.applies?({:kind => 'other'}, 'a@s', '5a', ['ma-5a'])
    end

    def test_due_dates
        assert LernAppTargets.current?({:due => nil}, '2026-12-17')
        assert LernAppTargets.current?({:due => '2026-12-17'}, '2026-12-17')
        refute LernAppTargets.current?({:due => '2026-12-16'}, '2026-12-17')
        assert_nil LernAppTargets.due_error('', '2026-12-17')
        assert_nil LernAppTargets.due_error('2026-12-17', '2026-12-17')
        assert_match(/Vergangenheit/, LernAppTargets.due_error('2026-12-16', '2026-12-17'))
        assert_match(/ungültig/, LernAppTargets.due_error('2026-02-30', '2026-12-17'))
        assert_match(/ungültig/, LernAppTargets.due_error('17.12.2026', '2026-12-17'))
    end

    def test_start_page_as_chosen
        assert LernAppTargets.on_start_page?({:start_page => true, :due => nil})
        assert LernAppTargets.on_start_page?({:start_page => true, :due => ''})
        refute LernAppTargets.on_start_page?({:start_page => false, :due => nil})
        # with a date it is homework and stands there, whatever was chosen
        refute LernAppTargets.on_start_page?({:start_page => true, :due => '2026-12-17'})
        # from before the choice: only with a due date, so never here
        refute LernAppTargets.on_start_page?({:due => nil})
        refute LernAppTargets.on_start_page?({:due => '2026-12-17'})
    end

    def test_switched_on_or_homework
        assert LernAppTargets.switch?({:kind => 'course', :due => nil})
        assert LernAppTargets.switch?({:kind => 'class', :due => ''})
        refute LernAppTargets.switch?({:kind => 'course', :due => '2026-12-17'})
        refute LernAppTargets.switch?({:kind => 'students', :due => nil})
        assert LernAppTargets.homework?({:kind => 'students', :due => '2026-12-17'})
        refute LernAppTargets.homework?({:due => nil})
    end

    # the student's own mark counts over what the app reported
    def test_done
        assert LernAppTargets.done?(nil, true)
        refute LernAppTargets.done?(nil, nil)
        refute LernAppTargets.done?(nil, false)
        assert LernAppTargets.done?(true, false)
        refute LernAppTargets.done?(false, true)
    end

    def test_next_lessons_of_a_course
        # Mon, Wed until the plan changes on 2027-01-11: then Thu only
        timetables = {'2026-08-24' => {'ma' => {:stunden => {0 => {1 => {}}, 2 => {3 => {}}, 4 => {}}}},
                      '2027-01-11' => {'ma' => {:stunden => {3 => {1 => {}}}}}}
        starts = (Date.new(2026, 12, 1)..Date.new(2027, 2, 28)).to_h { |d| [d.to_s, d < Date.new(2027, 1, 11) ? '2026-08-24' : '2027-01-11'] }
        days = ->(today, limit, holidays = []) { LernAppTargets.lesson_days('ma', timetables, starts, holidays, Date.parse(today), limit) }
        # not today's own lesson; a day without lessons (Friday, empty) isn't one
        assert_equal %w(2027-01-06 2027-01-14 2027-01-21), days.('2027-01-04', 3)
        assert_equal %w(2027-01-14), days.('2027-01-04', 1, %w(2027-01-06))
        assert_equal [], LernAppTargets.lesson_days('fehlt', timetables, starts, [], Date.new(2027, 1, 4), 3)
        assert_equal [], LernAppTargets.lesson_days('ma', nil, nil, [], Date.new(2027, 1, 4), 3)
    end

    # what ready() tells an app about the student
    def test_grade_and_kind_of_course
        assert_equal [5, 12, 10], %w(5a 12 10c).map { |k| LernAppTargets.grade(k) }
        assert_equal [nil, nil, nil, nil], ['WK', nil, '', '4a'].map { |k| LernAppTargets.grade(k) }
        lessons = [['Mathematik LK', true, false], ['Deutsch GK', false, true], ['Sport', false, false]]
        assert_equal 'LK', LernAppTargets.course_kind('Mathematik', lessons)
        assert_equal 'GK', LernAppTargets.course_kind('deutsch ', lessons)
        assert_nil LernAppTargets.course_kind('Sport', lessons)
        assert_nil LernAppTargets.course_kind('Musik', lessons)
        assert_nil LernAppTargets.course_kind(nil, lessons)
        assert_nil LernAppTargets.course_kind('', [['', true, false]])
    end

    def test_one_entry_per_app
        today = '2026-12-17'
        items = [
            {:id => 'kurs-ohne', :app_id => 'terzen', :due => nil},
            {:id => 'klasse-spaet', :app_id => 'terzen', :due => '2026-12-24'},
            {:id => 'klasse-bald', :app_id => 'terzen', :due => '2026-12-19'},
            {:id => 'vorbei', :app_id => 'vokabeln', :due => '2026-12-01'},
            {:id => 'neu-ohne', :app_id => 'vokabeln', :due => nil},
            {:id => 'nur-eine', :app_id => 'brueche', :due => nil},
        ]
        picked = LernAppTargets.one_per_app(items, today).map { |x| x[:id] }
        # the nearest current due date; a current one without a date before a
        # past one; a single assignment as it is
        assert_equal %w(klasse-bald neu-ohne nur-eine), picked
        assert_equal [], LernAppTargets.one_per_app([], today)
    end

    def test_notes
        assert_nil LernAppTargets.note_error('')
        assert_nil LernAppTargets.note_error('x' * 200)
        assert_match(/200/, LernAppTargets.note_error('x' * 201))
        assert_match(/Zeile/, LernAppTargets.note_error("a\nb"))
    end
end

# the app's address takes scheme and port from the dashboard's own
class LernAppOriginTest < Minitest::Test
    def test_production
        assert_equal 'https://noten.apps.example.org', LernAppOrigin.of('noten', 'apps.example.org', 'https://dashboard.example.org')
    end

    def test_test_stack
        assert_equal 'http://noten.apps.localhost:8125', LernAppOrigin.of('noten', 'apps.localhost', 'http://localhost:8125')
    end

    def test_id_from_origin
        web = 'https://dashboard.example.org'
        assert_equal 'noten-2', LernAppOrigin.id_from('https://noten-2.apps.example.org', 'apps.example.org', web)
        assert_nil LernAppOrigin.id_from('http://noten.apps.example.org', 'apps.example.org', web)
        assert_nil LernAppOrigin.id_from('https://noten.apps.example.org:8443', 'apps.example.org', web)
        assert_nil LernAppOrigin.id_from('https://a.b.apps.example.org', 'apps.example.org', web)
        assert_nil LernAppOrigin.id_from('https://noten.appsXexample.org', 'apps.example.org', web)
        assert_nil LernAppOrigin.id_from('https://dashboard.example.org', 'apps.example.org', web)
        assert_nil LernAppOrigin.id_from(nil, 'apps.example.org', web)
        assert_equal 'noten', LernAppOrigin.id_from('http://noten.apps.localhost:8125', 'apps.localhost', 'http://localhost:8125')
        # the test address
        assert_equal 'https://test-noten.apps.example.org', LernAppOrigin.test_of('noten', 'apps.example.org', web)
        assert_equal 'test-noten', LernAppOrigin.id_from('https://test-noten.apps.example.org', 'apps.example.org', web)
    end

    def test_return_path
        assert_equal '/', LernAppOrigin.return_path(nil)
        assert_equal '/uebung/?start=terzen', LernAppOrigin.return_path('/uebung/?start=terzen#oben')
        ['//andere.example.org/', '/\\andere.example.org', 'https://andere.example.org/', 'relativ',
         "/a\nb", '/a b', '/' + 'x' * 2000].each do |path|
            assert_equal '/', LernAppOrigin.return_path(path), path.inspect
        end
    end
end

# what lernapp-1.js gets from lernapp.json: checked, the rest left out
class LernAppManifestTest < Minitest::Test
    def test_read
        Dir.mktmpdir do |dir|
            path = File.join(dir, 'lernapp.json')
            assert_nil LernAppManifest.read(path)
            File.write(path, '{"level": 1}')
            assert_equal({'level' => 1}, LernAppManifest.read(path))
            File.write(path, '[1]')
            assert_nil LernAppManifest.read(path)
            File.write(path, '{"x": ')
            assert_nil LernAppManifest.read(path)
            File.write(path, '{"x": "' + 'a' * LernAppManifest::MAX_BYTES + '"}')
            assert_nil LernAppManifest.read(path)
        end
    end

    def test_starts
        part = LernAppManifest.public_part({'starts' => [
            {'id' => 'terzen', 'label' => 'Nur Terzen'},
            {'id' => 'terzen', 'label' => 'doppelt'},
            {'id' => 'Gross', 'label' => 'Großbuchstaben'},
            {'id' => 'ohne-name'},
            {'id' => 'quinten', 'label' => "zwei\nZeilen"},
            'quarten',
        ]}, 0)
        assert_equal [{'id' => 'terzen', 'label' => 'Nur Terzen'}], part['starts']
    end

    # no limit on the number of starts (an app with one per unit has many;
    # lernapp.json itself stays small: LernAppManifest::MAX_BYTES)
    def test_many_starts
        list = (1..120).map { |k| {'id' => "einheit-#{k}", 'label' => "Einheit #{k}"} }
        assert_equal list, LernAppManifest.public_part({'starts' => list}, 0)['starts']
    end

    def test_settings
        part = LernAppManifest.public_part({'settings' => [
            {'key' => 'ziel', 'label' => 'Minuten am Tag', 'type' => 'number', 'min' => 5, 'max' => 60, 'default' => 15},
            {'key' => 'stufe', 'label' => 'Ab Stufe', 'type' => 'choice',
             'options' => [{'value' => '1', 'label' => 'Grundreihe'}, {'value' => 2, 'label' => 'keine Zeichenkette'}], 'default' => '9'},
            {'key' => 'woerter', 'label' => 'Eigene Wörter', 'type' => 'lines', 'max_items' => 200, 'max_length' => 60,
             'default' => ['a', 3]},
            {'key' => 'farbe', 'label' => 'Farbe', 'type' => 'color'},
            {'key' => 'leer', 'label' => 'Ohne Auswahl', 'type' => 'choice', 'options' => []},
            {'key' => 'ziel', 'label' => 'doppelt', 'type' => 'text'},
        ]}, 0)
        assert_equal [
            {'key' => 'ziel', 'label' => 'Minuten am Tag', 'type' => 'number', 'min' => 5, 'max' => 60, 'default' => 15},
            {'key' => 'stufe', 'label' => 'Ab Stufe', 'type' => 'choice', 'options' => [{'value' => '1', 'label' => 'Grundreihe'}], 'default' => '1'},
            {'key' => 'woerter', 'label' => 'Eigene Wörter', 'type' => 'lines', 'max_items' => 200, 'max_length' => 60, 'default' => ['a']},
        ], part['settings']
    end

    def test_settings_explained_with_examples
        part = LernAppManifest.public_part({'settings' => [
            {'key' => 'subtraktion', 'label' => 'Subtraktion', 'type' => 'choice', 'default' => 'b', 'description' => ' Wie im Heft. ',
             'options' => [
                 {'value' => 'a', 'label' => 'A', 'description' => 'So.', 'example' => 'einstellungen/a.png'},
                 {'value' => 'b', 'label' => 'B', 'description' => "zwei\nZeilen", 'example' => '../b.png'},
                 {'value' => 'c', 'label' => 'C', 'example' => 'c.gif'},
                 {'value' => 'd', 'label' => 'D', 'example' => '.versteckt/d.svg'},
                 {'value' => 'a', 'label' => 'doppelt'},
             ]},
        ]}, 0)
        assert_equal [{'key' => 'subtraktion', 'label' => 'Subtraktion', 'type' => 'choice', 'description' => 'Wie im Heft.',
                       'options' => [{'value' => 'a', 'label' => 'A', 'description' => 'So.', 'example' => 'einstellungen/a.png'},
                                     {'value' => 'b', 'label' => 'B'}, {'value' => 'c', 'label' => 'C'}, {'value' => 'd', 'label' => 'D'}],
                       'default' => 'b'}], part['settings']
    end

    SETTINGS = [
        {'key' => 'ziel', 'label' => 'Minuten', 'type' => 'number', 'min' => 5, 'max' => 60, 'default' => 15},
        {'key' => 'art', 'label' => 'Subtraktion', 'type' => 'choice', 'options' => [{'value' => 'uebertrag', 'label' => 'Mit Übertrag'}, {'value' => 'entbuendeln', 'label' => 'Mit Entbündeln'}], 'default' => 'uebertrag'},
        {'key' => 'titel', 'label' => 'Titel', 'type' => 'text', 'max_length' => 10, 'default' => ''},
        {'key' => 'woerter', 'label' => 'Wörter', 'type' => 'lines', 'max_items' => 3, 'max_length' => 5, 'default' => []},
    ].freeze

    def test_teacher_settings_checked
        values, message = LernAppSettings.clean(SETTINGS, {'ziel' => '20', 'art' => 'entbuendeln', 'titel' => ' Hallo ', 'woerter' => ['Haus', ' ', 'Maus '], 'fremd' => 1})
        assert_nil message
        assert_equal({'ziel' => 20, 'art' => 'entbuendeln', 'titel' => 'Hallo', 'woerter' => %w(Haus Maus)}, values)
        # nothing sent: the defaults
        assert_equal [{'ziel' => 15, 'art' => 'uebertrag', 'titel' => '', 'woerter' => []}, nil], LernAppSettings.clean(SETTINGS, nil)
        assert_equal({'ziel' => 15, 'art' => 'uebertrag', 'titel' => '', 'woerter' => []}, LernAppSettings.clean(SETTINGS, {'ziel' => nil})[0])
        {
            {'ziel' => 4} => '»Minuten«: eine Zahl von 5 bis 60.',
            {'ziel' => 'viel'} => '»Minuten«: Bitte gib eine Zahl ein.',
            {'ziel' => [1]} => '»Minuten«: Bitte gib eine Zahl ein.',
            {'art' => 'borgen'} => '»Subtraktion«: Bitte wähle eine der Möglichkeiten.',
            {'titel' => 'zu lang für das'} => '»Titel«: höchstens 10 Zeichen.',
            {'titel' => "zwei\nZeilen"} => '»Titel«: Bitte nur eine Zeile Text.',
            {'woerter' => %w(a b c d)} => '»Wörter«: höchstens 3 Zeilen.',
            {'woerter' => %w(Elefant)} => '»Wörter«: höchstens 5 Zeichen je Zeile.',
            {'woerter' => [1]} => '»Wörter«: Bitte eine Zeile je Eintrag.',
        }.each do |given, expected|
            assert_equal [nil, expected], LernAppSettings.clean(SETTINGS, given), given.inspect
        end
        assert_equal [nil, 'Die Einstellungen sind nicht lesbar.'], LernAppSettings.clean(SETTINGS, [1])
        many = [{'key' => 'liste', 'label' => 'Liste', 'type' => 'lines', 'max_items' => 2000, 'max_length' => 2000}]
        assert_equal [nil, 'Die Einstellungen sind zu lang.'], LernAppSettings.clean(many, {'liste' => ['x' * 1000] * 30})
    end

    # what the app gets: stored values that still fit the app, else defaults
    def test_teacher_settings_for_the_app
        assert_equal({'ziel' => 30, 'art' => 'entbuendeln', 'titel' => '', 'woerter' => []},
                     LernAppSettings.effective(SETTINGS, {'ziel' => 30, 'art' => 'entbuendeln', 'alt' => 1}))
        # the app changed: an option that's gone, a range that's smaller
        assert_equal({'ziel' => 15, 'art' => 'uebertrag', 'titel' => '', 'woerter' => []},
                     LernAppSettings.effective(SETTINGS, {'ziel' => 99, 'art' => 'borgen'}))
        assert_equal({'ziel' => 15, 'art' => 'uebertrag', 'titel' => '', 'woerter' => []}, LernAppSettings.effective(SETTINGS, nil))
        # the teacher's list: only what differs from the default
        assert_equal [['Subtraktion', 'Mit Entbündeln'], ['Wörter', '2 Einträge']],
                     LernAppSettings.summary(SETTINGS, {'ziel' => 15, 'art' => 'entbuendeln', 'woerter' => %w(a b)})
        assert_equal [['Minuten', '7,5']], LernAppSettings.summary(SETTINGS, {'ziel' => 7.5})
        assert_equal [], LernAppSettings.summary(SETTINGS, nil)
    end

    # »scope": "teacher«: each teacher chooses once for all her assignments
    def test_settings_chosen_per_teacher
        list = [SETTINGS[0], SETTINGS[1].merge('scope' => 'teacher'), SETTINGS[2].merge('scope' => 'klasse')]
        part = LernAppManifest.public_part({'settings' => list}, 0)['settings']
        assert_equal 'teacher', part[1]['scope']
        # anything else: chosen per assignment (the check reports it)
        assert_nil part[0]['scope']
        assert_nil part[2]['scope']
        assert_equal %w(art), LernAppSettings.per_teacher(part).map { |s| s['key'] }
        assert_equal %w(ziel titel), LernAppSettings.per_assignment(part).map { |s| s['key'] }
        # the teacher's choice first, then what an older assignment holds,
        # then the default; per assignment only the assignment counts
        assert_equal 'entbuendeln', LernAppSettings.effective(part, {'art' => 'uebertrag'}, {'art' => 'entbuendeln'})['art']
        assert_equal 'entbuendeln', LernAppSettings.effective(part, {'art' => 'entbuendeln'}, {})['art']
        assert_equal 'entbuendeln', LernAppSettings.effective(part, {'art' => 'entbuendeln'}, {'art' => 'borgen'})['art']
        assert_equal 'uebertrag', LernAppSettings.effective(part, nil, nil)['art']
        assert_equal 15, LernAppSettings.effective(part, {}, {'ziel' => 30})['ziel']
        assert_equal 30, LernAppSettings.effective(part, {'ziel' => 30}, {'ziel' => 40})['ziel']
        # the list of assignments leaves them out
        assert_equal [], LernAppSettings.summary(part, {'art' => 'entbuendeln'})
        # a grid's rows come from a setting chosen per assignment
        rows = [{'key' => 'aufgaben', 'label' => 'Aufgaben', 'type' => 'lines', 'scope' => 'teacher'}]
        grid = {'key' => 'g', 'label' => 'G', 'type' => 'grid', 'rows_from' => 'raster.json', 'rows_setting' => 'aufgaben',
                'values' => [{'key' => 'a', 'label' => 'A'}]}
        assert_equal [], LernAppManifest.public_part({'settings' => rows, 'results' => [grid]}, 2)['results']
    end

    def test_values_only_at_level_2
        manifest = {
            'teacher_view' => [
                {'key' => 'minuten', 'label' => 'Übungszeit (Minuten)'},
                {'key' => 'intervalle', 'label' => 'Intervalle', 'type' => 'grid',
                 'rows' => [{'key' => 'terz', 'label' => 'Terzen'}], 'values' => [{'key' => 'sicher', 'label' => 'sicher'}]},
                {'key' => 'Fehler', 'label' => 'Großbuchstabe'},
                {'key' => 'raster', 'label' => 'Raster ohne Zeilen', 'type' => 'grid', 'rows' => [], 'values' => [{'key' => 'a', 'label' => 'a'}]},
            ],
            'results' => [{'key' => 'geloest', 'label' => 'Gelöste Aufgaben', 'class_total' => true}],
        }
        assert_equal [], LernAppManifest.public_part(manifest, 1)['teacher_view']
        part = LernAppManifest.public_part(manifest, 2)
        assert_equal [
            {'key' => 'minuten', 'label' => 'Übungszeit (Minuten)'},
            {'key' => 'intervalle', 'label' => 'Intervalle', 'type' => 'grid',
             'rows' => [{'key' => 'terz', 'label' => 'Terzen'}], 'values' => [{'key' => 'sicher', 'label' => 'sicher'}]},
        ], part['teacher_view']
        assert_equal [{'key' => 'geloest', 'label' => 'Gelöste Aufgaben', 'class_total' => true}], part['results']
    end

    # no limit on values, rows, a grid's values or a table's columns
    def test_as_many_values_as_the_app_says
        many = ->(n) { (1..n).map { |i| {'key' => "w#{i}", 'label' => "Wert #{i}"} } }
        assert_equal 30, LernAppManifest.public_part({'teacher_view' => many.(30)}, 2)['teacher_view'].size
        grid = {'key' => 'g', 'label' => 'G', 'type' => 'grid', 'rows' => many.(300), 'values' => many.(7)}
        table = {'key' => 't', 'label' => 'T', 'type' => 'table', 'rows' => many.(300), 'columns' => many.(40)}
        g, t = LernAppManifest.public_part({'results' => [grid, table]}, 2)['results']
        assert_equal [300, 7], [g['rows'].size, g['values'].size]
        assert_equal [300, 40], [t['rows'].size, t['columns'].size]
    end

    def test_tables_and_marked_values
        columns = [{'key' => 'vorzeichen', 'label' => 'Vorzeichen', 'extra' => 1}]
        rows = [{'key' => 'gl', 'label' => 'Gleichungen'}]
        table = {'key' => 't', 'label' => 'Daran üben wir noch', 'type' => 'table', 'rows' => rows, 'columns' => columns}
        expected = {'key' => 't', 'label' => 'Daran üben wir noch', 'type' => 'table', 'rows' => rows, 'columns' => [{'key' => 'vorzeichen', 'label' => 'Vorzeichen'}]}
        part = ->(v) { LernAppManifest.public_part({'teacher_view' => [v]}, 2)['teacher_view'] }
        assert_equal [expected], part.(table)
        assert_equal [], part.(table.reject { |k, _| k == 'columns' })
        assert_equal [], part.(table.reject { |k, _| k == 'rows' })
        # an unknown type isn't taken for a number
        assert_equal [], part.(table.merge('type' => 'liste'))
        # every row of a file, also without an assignment; no setting there
        from = table.reject { |k, _| k == 'rows' }.merge('rows_from' => 'raster.json')
        assert_equal [expected.merge('rows' => [], 'rows_from' => 'raster.json')], part.(from)
        assert_equal [], part.(from.merge('rows_setting' => 'aufgaben'))
        # a value the teacher should notice
        grid = {'key' => 'g', 'label' => 'G', 'type' => 'grid', 'rows' => rows,
                'values' => [{'key' => 'neu', 'label' => 'neu', 'mark' => 'rot'}, {'key' => 'hakt', 'label' => 'noch schwierig', 'mark' => 'attention'}]}
        assert_equal [{'key' => 'neu', 'label' => 'neu'}, {'key' => 'hakt', 'label' => 'noch schwierig', 'mark' => 'attention'}], part.(grid)[0]['values']
    end

    def test_nothing_usable
        assert_equal({'feedback' => 'mit_namen', 'starts' => [], 'settings' => [], 'teacher_view' => [], 'results' => []}, LernAppManifest.public_part(nil, 2))
    end

    def test_feedback
        assert_equal 'anonym', LernAppManifest.public_part({'feedback' => 'anonym'}, 0)['feedback']
        assert_equal 'mit_namen', LernAppManifest.public_part({'feedback' => 'aus'}, 2)['feedback']
        assert_equal 'mit_namen', LernAppManifest.public_part({}, 0)['feedback']
    end
end

# Level 2: what apps report to teachers
class LernAppReportsTest < Minitest::Test
    DECLARED = LernAppManifest.values([
        {'key' => 'minuten', 'label' => 'Übungszeit', 'class_total' => true},
        {'key' => 'stufe', 'label' => 'Stufe'},
        {'key' => 'reihen', 'label' => 'Reihen', 'type' => 'grid',
         'rows' => [{'key' => 'r2', 'label' => '2er'}, {'key' => 'r3', 'label' => '3er'}],
         'values' => [{'key' => 'neu', 'label' => 'neu'}, {'key' => 'sicher', 'label' => 'sicher'}]},
        {'key' => 'fehler', 'label' => 'Fehler', 'type' => 'table', 'class_total' => true,
         'rows' => [{'key' => 'gl', 'label' => 'Gleichungen'}, {'key' => 'te', 'label' => 'Terme'}],
         'columns' => [{'key' => 'vorzeichen', 'label' => 'Vorzeichen'}, {'key' => 'klammer', 'label' => 'Klammern'}]},
    ])

    def accept(values, extra = [])
        LernAppReports.accept(values, DECLARED, extra)
    end

    def test_declared_values_are_kept
        [{'minuten' => 23, 'stufe' => 2.5}, {'reihen' => {'r2' => 'sicher', 'r3' => 'neu'}}, {},
         {'fehler' => {'gl' => {'vorzeichen' => 2, 'klammer' => 1}}}].each { |v| assert_equal [v, []], accept(v) }
        # nothing counted: not kept, nothing wrong with it
        assert_equal [{'fehler' => {'gl' => {'klammer' => 1}}}, []], accept({'fehler' => {'gl' => {'vorzeichen' => 0, 'klammer' => 1}, 'te' => {'klammer' => 0}}})
    end

    # what isn't declared is left out (and named), the rest counts
    def test_left_out
        assert_nil accept([1])
        assert_equal [{'stufe' => 1}, ['»name«']], accept({'name' => 1, 'stufe' => 1})
        assert_equal [{}, ['»minuten«']], accept({'minuten' => '23'})
        assert_equal [{}, ['»minuten«']], accept({'minuten' => 10**12})
        assert_equal [{}, ['»reihen«']], accept({'reihen' => 3})
        assert_equal [{'reihen' => {'r2' => 'neu'}}, ['»reihen«, Zeile »r9«', '»reihen«, Zeile »r3«']],
                     accept({'reihen' => {'r9' => 'neu', 'r2' => 'neu', 'r3' => 'super'}})
        assert_equal [{'fehler' => {'gl' => {'klammer' => 1}}},
                      ['»fehler«, Zeile »gl«, Spalte »tippfehler«', '»fehler«, Zeile »te«', '»fehler«, Zeile »fehlt«']],
                     accept({'fehler' => {'gl' => {'klammer' => 1, 'tippfehler' => 2}, 'te' => 4, 'fehlt' => {'klammer' => 1}}})
        [-1, 1.5, '2', nil, true].each do |n|
            assert_equal [{'fehler' => {}}, ['»fehler«, Zeile »gl«, Spalte »klammer«']], accept({'fehler' => {'gl' => {'klammer' => n}}}), n.inspect
        end
        # named on one line, short
        assert_equal 102, accept({"zwei\nZeilen" + 'x' * 200 => 1})[1][0].size
        refute_includes accept({"zwei\nZeilen" => 1})[1][0], "\n"
    end

    def test_extra_keys
        assert_equal [{'stufe' => 1}, []], accept({'erledigt' => true, 'stufe' => 1}, ['erledigt'])
        assert_equal [{}, ['»erledigt«']], accept({'erledigt' => true})
    end

    def test_weeks
        assert_equal '2026-W51', LernAppReports.week(Date.new(2026, 12, 17))
        assert_equal '2026-W53', LernAppReports.week(Date.new(2027, 1, 1))
        assert_equal %w(2026-W51 2026-W50 2026-W49), LernAppReports.weeks(Date.new(2026, 12, 4), Date.new(2026, 12, 17), 8)
        assert_equal %w(2026-W51), LernAppReports.weeks(Date.new(2026, 12, 14), Date.new(2026, 12, 20), 8)
        assert_equal %w(2026-W51 2026-W50), LernAppReports.weeks(Date.new(2026, 1, 1), Date.new(2026, 12, 17), 2)
    end

    def test_class_totals
        values = [{'minuten' => 20, 'stufe' => 3, 'fehler' => {'gl' => {'klammer' => 1}}}, {'minuten' => 5}, {}]
        assert_equal({'minuten' => 25}, LernAppReports.class_totals(DECLARED, values))
    end
end

class LernAppReachedTest < Minitest::Test
    def test_reached
        d = {:schueler_for_lesson => {'k' => ['a', 'b']}, :schueler_for_klasse => {'7a' => ['c']}}
        assert_equal %w(a b), LernAppTargets.reached({:kind => 'course', :lesson_key => 'k'}, d)
        assert_equal %w(c), LernAppTargets.reached({:kind => 'class', :klasse => '7a'}, d)
        assert_equal %w(d), LernAppTargets.reached({:kind => 'students', :emails => ['d', 'd']}, d)
        assert_equal [], LernAppTargets.reached({:kind => 'course', :lesson_key => 'x'}, d)
    end
end

class LernAppPermissionsTest < Minitest::Test
    def setup
        @old_dir = LernAppHosts.dir
        @dir = Dir.mktmpdir('lernapp-permissions')
        LernAppHosts.dir = @dir
    end

    def teardown
        LernAppHosts.dir = @old_dir
        FileUtils.rm_rf(@dir)
    end

    def test_one_line_per_app_with_the_whole_policy
        LernAppPermissions.write([['zz-app', ['midi']], ['aa-app', ['microphone', 'internet']], ["x\ny", ['camera']]])
        lines = File.read(LernAppPermissions.path).lines
        assert_equal 2, lines.size
        assert_equal 'aa-app "camera=(), microphone=(self), midi=(), geolocation=(), usb=(), serial=(), hid=(), payment=()";', lines[0].chomp
        assert lines[1].start_with?('zz-app "camera=(), microphone=(), midi=(self),')
    end
end

# The login check of the app hosts: which app an address belongs to
class LernAppZugangTest < Minitest::Test
    D = 'apps.example.de'

    def test_live_test_and_preview
        assert_equal({:art => 'live', :app => 'kopfrechnen'}, LernAppZugang.where('kopfrechnen.apps.example.de', '/x.html', D))
        assert_equal({:art => 'live', :app => 'kopfrechnen'}, LernAppZugang.where('Kopfrechnen.apps.example.de:8125', '/', D))
        assert_equal({:art => 'test', :app => 'kopfrechnen'}, LernAppZugang.where('test-kopfrechnen.apps.example.de', '/abc/', D))
        assert_equal({:art => 'vorschau', :app => 'kopfrechnen'}, LernAppZugang.where('vorschau.apps.example.de', "/kopfrechnen/#{'a' * 40}/", D))
    end

    def test_nothing_else
        assert_nil LernAppZugang.where('kopfrechnen.example.de', '/', D)
        assert_nil LernAppZugang.where('a.b.apps.example.de', '/', D)
        assert_nil LernAppZugang.where('apps.example.de', '/', D)
        assert_nil LernAppZugang.where('vorschau.apps.example.de', '/', D)
        assert_nil LernAppZugang.where('vorschau.apps.example.de', '/../x/', D)
        assert_nil LernAppZugang.where(nil, '/', D)
        assert_nil LernAppZugang.where('xapps.example.de', '/', D)
    end

    def test_token_kinds
        assert_equal 'live', LernAppZugang.art_of({})
        assert_equal 'test', LernAppZugang.art_of({:test => true})
        assert_equal 'vorschau', LernAppZugang.art_of({:vorschau => true})
    end
end

# Level 2: a grid with rows per assignment (»rows_from«, »rows_setting«)
class LernAppRowsTest < Minitest::Test
    SETTINGS = [{'key' => 'aufgaben', 'label' => 'Nur diese Aufgaben', 'type' => 'lines', 'max_items' => 100, 'max_length' => 60},
                {'key' => 'bis', 'label' => 'Bis', 'type' => 'number', 'default' => 10}]
    GRID = {'key' => 'aufgaben', 'label' => 'Aufgaben', 'type' => 'grid', 'rows_from' => 'raster.json', 'rows_setting' => 'aufgaben',
            'values' => [{'key' => 'offen', 'label' => 'offen'}, {'key' => 'geloest', 'label' => 'gelöst'}]}
    FILE = [{'key' => '10-01-trigonometrie/TR-03', 'label' => 'TR-03: Sinus'},
            {'key' => '10-01-trigonometrie/TR-05', 'label' => 'TR-05: Kosinus'},
            {'key' => 'TR-07', 'label' => 'TR-07: Tangens'}]

    def manifest(grid)
        {'settings' => SETTINGS, 'results' => [grid]}
    end

    def test_declared_with_a_lines_setting_only_in_results
        part = LernAppManifest.public_part(manifest(GRID), 2)
        assert_equal [{'key' => 'aufgaben', 'label' => 'Aufgaben', 'type' => 'grid', 'rows_from' => 'raster.json', 'rows_setting' => 'aufgaben',
                       'rows' => [], 'values' => GRID['values']}], part['results']
        # not in teacher_view (no assignment there), not with a setting
        # that isn't »lines«, not with a path outside the folder, not
        # together with »rows«
        assert_equal [], LernAppManifest.public_part({'settings' => SETTINGS, 'teacher_view' => [GRID]}, 2)['teacher_view']
        assert_equal [], LernAppManifest.public_part(manifest(GRID.merge('rows_setting' => 'bis')), 2)['results']
        assert_equal [], LernAppManifest.public_part(manifest(GRID.merge('rows_setting' => 'fehlt')), 2)['results']
        %w(../raster.json /raster.json raster.txt).each do |path|
            assert_equal [], LernAppManifest.public_part(manifest(GRID.merge('rows_from' => path)), 2)['results'], path
        end
        assert_equal [], LernAppManifest.public_part(manifest(GRID.merge('rows' => [{'key' => 'a', 'label' => 'A'}])), 2)['results']
        assert_equal 'raster/teil-1.json', LernAppManifest.rows_file('raster/teil-1.json')
    end

    def test_the_file
        rows, error = LernAppRows.parse(FILE.to_json)
        assert_nil error
        assert_equal FILE, rows
        assert_match(/kein gültiges JSON/, LernAppRows.parse('[{')[1])
        assert_match(/keine Liste/, LernAppRows.parse('{}')[1])
        assert_match(/Zeile 2: »key«/, LernAppRows.parse([FILE[0], {'key' => 'mit leerzeichen', 'label' => 'x'}].to_json)[1])
        assert_match(/Zeile 2: »TR-07« gibt es schon/, LernAppRows.parse([FILE[2], FILE[2]].to_json)[1])
        assert_match(/Zeile 1: »label«/, LernAppRows.parse([{'key' => 'a'}].to_json)[1])
        assert_match(/Zeile 1: »label«/, LernAppRows.parse([{'key' => 'a', 'label' => 'x' * 101}].to_json)[1])
        assert_match(/mehr als/, LernAppRows.parse(Array.new(LernAppRows::MAX_ROWS + 1) { |i| {'key' => "k#{i}", 'label' => 'x'} }.to_json)[1])
    end

    # for the list in »Zuweisen«: a heading, the number of tasks, the minutes
    def test_groups_tasks_and_minutes
        file = [{'key' => 'nz', 'label' => 'Natürliche Zahlen: alles', 'group' => 'Natürliche Zahlen', 'tasks' => 12, 'minutes' => 40.5},
                {'key' => 'nz/NZ-01', 'label' => 'Große Zahlen', 'group' => 'Natürliche Zahlen', 'tasks' => 3, 'minutes' => nil},
                {'key' => 'br/BR-01', 'label' => 'Brüche', 'extra' => 1}]
        rows, error = LernAppRows.parse(file.to_json)
        assert_nil error
        assert_equal [file[0], file[1].reject { |k, _| k == 'minutes' }, {'key' => 'br/BR-01', 'label' => 'Brüche'}], rows
        # a file with key and label only keeps its digest
        assert_equal LernAppRows.digest(FILE), LernAppRows.digest(LernAppRows.parse(FILE.to_json)[0])
        refute_equal LernAppRows.digest(rows), LernAppRows.digest(rows.map { |r| r.slice('key', 'label') })
        {
            {'group' => ''} => /Zeile 1: »group«/, {'group' => "zwei\nZeilen"} => /Zeile 1: »group«/,
            {'tasks' => 0} => /Zeile 1: »tasks«/, {'tasks' => 1.5} => /Zeile 1: »tasks«/, {'tasks' => '3'} => /Zeile 1: »tasks«/,
            {'minutes' => -1} => /Zeile 1: »minutes«/, {'minutes' => '5'} => /Zeile 1: »minutes«/,
            {'in' => 'b'} => /Zeile 1: »in« ist eine Liste/, {'in' => %w(b b)} => /Zeile 1: »in« ist eine Liste/,
            {'in' => ['a']} => /Zeile 1: »in« nennt die Zeile selbst/, {'in' => ['fehlt']} => /Zeile 1: »in« nennt »fehlt«, das gibt es in der Datei nicht/,
        }.each do |extra, expected|
            assert_match expected, LernAppRows.parse([{'key' => 'a', 'label' => 'A'}.merge(extra)].to_json)[1], extra.inspect
        end
        # part of other rows: kept (the list counts it once)
        nested = [{'key' => 'u', 'label' => 'U: alles'}, {'key' => 'u/t', 'label' => 'T', 'in' => ['u']}, {'key' => 'u/t/a', 'label' => 'A', 'in' => %w(u u/t)}]
        assert_equal nested, LernAppRows.parse(nested.to_json)[0]
        # the tasks the items name, what the file doesn't have; all of them
        p = LernAppRows.preview(rows, ['br/BR-01', 'fehlt', 'nz', 'br/BR-01'])
        assert_equal [{:name => 'Brüche', :tasks => 1}, {:name => 'Natürliche Zahlen', :tasks => 12}], p[:groups]
        assert_equal [13, 1], [p[:tasks], p[:unknown]]
        assert_in_delta 40.5 / 12 * 13, p[:minutes]
        many = Array.new(120) { |i| {'key' => "a#{i}", 'label' => "A #{i}"} }
        p = LernAppRows.preview(many, many.map { |r| r['key'] })
        assert_equal [120, nil, 0], [p[:tasks], p[:minutes], p[:unknown]]
        assert_equal({:groups => [], :tasks => 0, :minutes => nil, :unknown => 0}, LernAppRows.preview(many, nil))
        # how many tasks each student does: a number setting per assignment
        grid = GRID.merge('count_setting' => 'bis')
        assert_equal 'bis', LernAppManifest.public_part(manifest(grid), 2)['results'][0]['count_setting']
        assert_equal [], LernAppManifest.public_part(manifest(grid.merge('count_setting' => 'aufgaben')), 2)['results']
        assert_equal [], LernAppManifest.public_part(manifest(grid.merge('count_setting' => 'fehlt')), 2)['results']
        per_teacher = {'settings' => [SETTINGS[0], SETTINGS[1].merge('scope' => 'teacher')], 'results' => [grid]}
        assert_equal [], LernAppManifest.public_part(per_teacher, 2)['results']
    end

    # two topics that share tasks: each task counts once (the sum of the
    # topics' rows said 11 tasks where there are 7)
    def test_tasks_of_two_topics_count_once
        row = ->(key, tasks, minutes, *of) { {'key' => key, 'label' => key.upcase, 'group' => 'Brüche', 'tasks' => tasks, 'minutes' => minutes, 'in' => of} }
        topics = [row.('u', 9, 90), row.('u/a', 6, 60, 'u'), row.('u/b', 5, 60, 'u')]
        single = (1..9).map do |i|
            row.("u/#{i}", 1, 10, *['u', ('u/a' if i <= 6), ('u/b' if i.between?(3, 7))].compact)
        end
        file = topics + single
        sum = ->(rows, *items) { LernAppRows.preview(rows, items).then { |p| [p[:tasks], p[:minutes].round(6)] } }
        assert_equal [7, 70.0], sum.(file, 'u/a', 'u/b')
        assert_equal [{:name => 'Brüche', :tasks => 7}], LernAppRows.preview(file, %w(u/a u/b))[:groups]
        assert_equal [6, 60.0], sum.(file, 'u/a')
        # a task of its own besides: once, whether the topic has it or not
        assert_equal [6, 60.0], sum.(file, 'u/a', 'u/3')
        assert_equal [7, 70.0], sum.(file, 'u/a', 'u/9')
        # all of them: the whole unit
        assert_equal [9, 90.0], sum.(file, 'u', 'u/a', 'u/b', 'u/9')
        # no row for each task: the topics' own numbers, as they are
        assert_equal [11, 120.0], sum.(topics, 'u/a', 'u/b')
        assert_equal [6, 60.0], sum.(topics + single.first(2), 'u/a')
    end

    # »tasks«: the exercises a teacher chooses from, in a file or a short list
    def test_a_setting_of_tasks
        settings = ->(s) { LernAppManifest.settings([{'key' => 'aufgaben', 'label' => 'Übungen', 'type' => 'tasks'}.merge(s)]) }
        assert_equal [{'key' => 'aufgaben', 'label' => 'Übungen', 'type' => 'tasks', 'from' => 'aufgaben.json', 'count_setting' => 'anzahl',
                       'max_items' => 100, 'max_length' => 100, 'default' => []}],
                     settings.({'from' => 'aufgaben.json', 'count_setting' => 'anzahl', 'default' => ['x']})
        list = [{'key' => 'terzen', 'label' => 'Terzen', 'grades' => [6, 5, 5], 'course' => nil}]
        assert_equal [{'key' => 'terzen', 'label' => 'Terzen', 'grades' => [5, 6]}], settings.({'list' => list})[0]['list']
        # one of both
        [{}, {'from' => 'a.json', 'list' => list}, {'from' => '../a.json'}, {'list' => []}, {'list' => [{'key' => 'a'}]}].each do |s|
            assert_equal [], settings.(s), s.inspect
        end
        # its own page for choosing: for this type only
        assert_equal true, settings.({'from' => 'a.json', 'choose' => true})[0]['choose']
        refute settings.({'from' => 'a.json', 'choose' => 'ja'})[0].key?('choose')
        refute settings.({'type' => 'lines', 'choose' => true})[0].key?('choose')
        # a grid can take its rows from it
        declared = {'settings' => [{'key' => 'aufgaben', 'label' => 'Übungen', 'type' => 'tasks', 'from' => 'raster.json'}], 'results' => [GRID]}
        assert_equal 1, LernAppManifest.public_part(declared, 2)['results'].size
        # the chosen keys are checked as a list and reach the app
        kept = settings.({'from' => 'a.json'})
        assert_equal [{'aufgaben' => %w(terzen quinten)}, nil], LernAppSettings.clean(kept, {'aufgaben' => ['terzen', ' ', 'quinten']})
        assert_equal({'aufgaben' => []}, LernAppSettings.effective(kept, {}))
    end

    def test_years_and_kind_of_course_of_a_row
        check = ->(x) { LernAppRows.check([{'key' => 'a', 'label' => 'A'}.merge(x)]) }
        assert_equal({'key' => 'a', 'label' => 'A', 'grades' => [11, 12], 'course' => 'LK'}, check.({'grades' => [12, 11], 'course' => 'LK'})[0][0])
        [{'grades' => []}, {'grades' => [4]}, {'grades' => ['7']}, {'grades' => 7}].each { |x| assert_match(/Zeile 1: »grades«/, check.(x)[1], x.inspect) }
        assert_match(/Zeile 1: »course«/, check.({'course' => 'Leistungskurs'})[1])
    end

    # what an assignment asks for: as many tasks as each student does
    def test_workload
        rows = [{'key' => 'a', 'label' => 'A', 'tasks' => 10, 'minutes' => 60}, {'key' => 'b', 'label' => 'B'}]
        assert_equal({:tasks => 10, :minutes => 60}, LernAppRows.workload(rows, %w(a)))
        assert_equal({:tasks => 3, :minutes => 20}, LernAppRows.workload(rows, %w(a), 3))
        assert_equal({:tasks => 10, :minutes => 60}, LernAppRows.workload(rows, %w(a), 50))
        assert_equal({:tasks => 1, :minutes => nil}, LernAppRows.workload(rows, %w(b), 5))
        assert_nil LernAppRows.workload(rows, %w(fehlt), 5)
        assert_equal [1, 4, 10, 15, 35], [0.2, 4.4, 9.6, 13, 34].map { |m| LernAppRows.minutes(m) }
    end

    # what the group already had: so that nothing is given twice by accident
    def test_given_before
        rows = [{'key' => 'br', 'label' => 'Brüche', 'tasks' => 3},
                {'key' => 'br/a', 'label' => 'A', 'in' => %w(br)}, {'key' => 'br/b', 'label' => 'B', 'in' => %w(br)}, {'key' => 'br/c', 'label' => 'C', 'in' => %w(br)},
                {'key' => 'za', 'label' => 'Zahlen', 'tasks' => 2}]
        given = ->(had, *keys) { LernAppRows.given(rows, had, keys) }
        assert_equal({}, given.([], 'br'))
        assert_equal({}, given.(nil, 'br'))
        assert_equal({}, given.(%w(za fehlt), 'br', 'br/a'))
        # a task, and its topic in part
        assert_equal({'br' => {:from => %w(br/b), :tasks => 1, :all => false}, 'br/b' => {:from => %w(br/b), :tasks => 1, :all => true}},
                     given.(%w(br/b), 'br', 'br/a', 'br/b', 'za'))
        # every task one by one: the whole topic
        assert_equal({:from => %w(br/a br/b br/c), :tasks => 3, :all => true}, given.(%w(br/a br/b br/c), 'br')['br'])
        # the topic: each of its tasks
        assert_equal({:from => %w(br), :tasks => 1, :all => true}, given.(%w(br), 'br/c')['br/c'])
        assert_equal({:from => %w(br), :tasks => 3, :all => true}, given.(%w(br), 'br')['br'])
    end

    def test_rows_of_an_assignment
        declared = LernAppManifest.public_part(manifest(GRID), 2)
        read = ->(path) { path == 'raster.json' ? FILE : nil }
        # the items of the setting the file has, in the setting's order
        filled = LernAppRows.fill(declared, {'aufgaben' => ['TR-07', 'unbekannt', '10-01-trigonometrie/TR-03', 'TR-07'], 'bis' => 10}, read)
        assert_equal [{'key' => 'TR-07', 'label' => 'TR-07: Tangens'}, {'key' => '10-01-trigonometrie/TR-03', 'label' => 'TR-03: Sinus'}],
                     filled['results'][0]['rows']
        assert_equal [], declared['results'][0]['rows']
        # nothing chosen: no rows (the grid isn't shown, nothing to report)
        assert_equal [], LernAppRows.fill(declared, {'aufgaben' => []}, read)['results'][0]['rows']
        # the test mode: every row of the file, shown only where there are values
        all = LernAppRows.fill(declared, nil, read)
        assert_equal FILE, all['results'][0]['rows']
        used = LernAppRows.used(all, {'results' => [{'aufgaben' => {'TR-07' => 'geloest'}}, {}, nil]}, true)
        assert_equal [FILE[2]], used['results'][0]['rows']
        # the rows of an assignment stay, with values or without
        assert_equal filled['results'], LernAppRows.used(filled, {'results' => []})['results']
        many = Array.new(700) { |i| {'key' => "a#{i}", 'label' => "A #{i}"} }
        assert_equal 700, LernAppRows.fill(declared, {'aufgaben' => many.map { |r| r['key'] }}, ->(_) { many })['results'][0]['rows'].size
        # a missing file: no rows
        assert_equal [], LernAppRows.fill(declared, {'aufgaben' => ['TR-07']}, ->(_) { nil })['results'][0]['rows']
        # what is reported is checked against the assignment's rows
        assert_equal [{'aufgaben' => {'TR-07' => 'geloest'}}, ['»aufgaben«, Zeile »10-01-trigonometrie/TR-05«']],
                     LernAppReports.accept({'aufgaben' => {'TR-07' => 'geloest', '10-01-trigonometrie/TR-05' => 'offen'}}, filled['results'])
        # without »rows_setting« every row counts, shown are those with values
        table = {'key' => 'fehler', 'label' => 'Fehler', 'type' => 'table', 'rows_from' => 'raster.json', 'columns' => [{'key' => 'k', 'label' => 'K'}]}
        weekly = LernAppRows.fill(LernAppManifest.public_part({'teacher_view' => [table]}, 2), nil, read)
        assert_equal FILE, weekly['teacher_view'][0]['rows']
        assert_equal [FILE[1]], LernAppRows.used(weekly, {'teacher_view' => [{'fehler' => {FILE[1]['key'] => {'k' => 1}}}, nil]})['teacher_view'][0]['rows']
        # fixed rows stay as they are
        fixed = {'results' => [{'key' => 'r', 'label' => 'R', 'type' => 'grid', 'rows' => [{'key' => 'a', 'label' => 'A'}], 'values' => []}]}
        assert_same fixed, LernAppRows.fill(fixed, nil, read)
        assert_equal fixed['results'], LernAppRows.used(fixed, {}, true)['results']
    end
end

# the revisions of a learning state
class LernAppStateRevTest < Minitest::Test
    def test_valid
        assert LernAppStateRev.valid?(nil, nil)
        assert LernAppStateRev.valid?('abcdef0123', [''])
        assert LernAppStateRev.valid?('abcdef0123', ['0', 'abcdef0122'])
        [[nil, ['']], ['abcdef0123', nil], ['kurz', ['']], ["abcdef0123\n", ['']], ['a' * 33, ['']], [7, ['']],
         ['abcdef0123', []], ['abcdef0123', [nil]], ['abcdef0123', ['a b']], ['abcdef0123', [''] * 21], ['abcdef0123', '']].each do |rev, revs|
            refute LernAppStateRev.valid?(rev, revs), [rev, revs].inspect
        end
    end
end
