require_relative 'test_helper'
require 'tmpdir'
require_app 'lernapp_rules'
require_app 'lernapp_versions'

# Lern-Apps, publishing (lernapp_versions.rb): fetching an app from its
# repository (here a local one, as in the test stack), checking a commit and
# keeping the checked versions, with the link the address serves.
module LernAppRepoHelper
    GIT_USER = ['-c', 'user.name=Test', '-c', 'user.email=test@example.org', '-c', 'init.defaultBranch=main']

    def git!(dir, *args)
        out, status = Open3.capture2e('git', *GIT_USER, '-C', dir, *args)
        raise "git #{args.join(' ')}: #{out}" unless status.success?
        out
    end

    def write(dir, path, content)
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), content)
    end

    MANIFEST = {
        'id' => 'test-app', 'title' => 'Test', 'description' => 'Eine Test-App.', 'subject' => 'Mathematik',
        'version' => '1.0.0', 'level' => 0, 'entry' => 'index.html', 'dir' => '.', 'capabilities' => [],
    }

    # a working app in a new repository: the work tree
    def new_app(manifest = {})
        work = File.join(@dir, "work-#{SecureRandom.hex(3)}")
        FileUtils.mkdir_p(work)
        git!(work, 'init', '-q')
        write(work, 'lernapp.json', JSON.pretty_generate(MANIFEST.merge(manifest)))
        write(work, 'index.html', "<!doctype html>\n<!--\nSPDX-FileCopyrightText: 2026 Test\nSPDX-License-Identifier: MIT\n-->\n<html><body><script src=\"_lernapp/lernapp-1.js\"></script><a href=\"https://example.org/\">Link</a></body></html>\n")
        write(work, '_lernapp/lernapp-1.js', "// SPDX-FileCopyrightText: 2026 Test\n// SPDX-License-Identifier: MIT\nwindow.LernApp = {};\n")
        write(work, 'bild.png', 'PNG')
        write(work, 'README.md', "# Test\n")
        write(work, 'LICENSE', "MIT\n")
        write(work, 'LICENSES/MIT.txt', "MIT License\n")
        write(work, 'REUSE.toml', "version = 1\n\n[[annotations]]\npath = [\"lernapp.json\", \"README.md\", \"*.png\"]\nSPDX-FileCopyrightText = \"2026 Test\"\nSPDX-License-Identifier = \"MIT\"\n")
        commit(work, 'Erste Version')
        work
    end

    def commit(work, message)
        git!(work, 'add', '-A')
        git!(work, 'commit', '-q', '-m', message)
        git!(work, 'rev-parse', 'HEAD').strip
    end

    # a bare repository the »https://codeberg.org/lehrkraft/<name>« address leads to
    def publish_repo(work, name)
        bare = File.join(@remotes, 'lehrkraft', name)
        FileUtils.mkdir_p(File.dirname(bare))
        FileUtils.rm_rf(bare)
        Open3.capture2e('git', 'clone', '-q', '--bare', work, bare)
        "https://codeberg.org/lehrkraft/#{name}"
    end

    def push(work, name)
        git!(work, 'push', '-q', '--force', '--tags', File.join(@remotes, 'lehrkraft', name), 'HEAD:main')
    end

    # fetches, checks the commit, keeps it: the check's result
    def check(id, commit)
        root = File.join(@dir, "export-#{SecureRandom.hex(3)}")
        assert LernAppGit.export(id, commit, root)
        LernAppCheck.run(LernAppGit.tree(id, commit), root, id)
    ensure
        FileUtils.rm_rf(root) if root
    end

    def setup
        @old_dir = LernAppHosts.dir
        @old_rewrite = LernAppGit.rewrite
        @dir = Dir.mktmpdir('lernapp-versions')
        LernAppHosts.dir = File.join(@dir, 'lernapps')
        @remotes = File.join(@dir, 'remotes')
        LernAppGit.rewrite = {"file://#{@remotes}/" => 'https://codeberg.org/'}
    end

    def teardown
        LernAppHosts.dir = @old_dir
        LernAppGit.rewrite = @old_rewrite
        FileUtils.rm_rf(@dir)
    end
end

class LernAppGitTest < Minitest::Test
    include LernAppRepoHelper

    def test_fetch_branches_and_tags
        work = new_app
        git!(work, 'tag', 'v1.0.0')
        git!(work, 'tag', '-a', 'v1.0.1', '-m', 'annotiert')
        git!(work, 'tag', 'irgendein-name')
        git!(work, 'tag', '-a', 'baum', '-m', 'zeigt auf keinen Commit', 'HEAD^{tree}')
        repo = publish_repo(work, 'test-app')
        assert_nil LernAppGit.fetch('test-app', repo, false)
        head = LernAppGit.head('test-app')
        assert_match(/\A[0-9a-f]{40}\z/, head)
        refs = LernAppGit.refs('test-app')
        # any name, annotated tags peeled, the tag before the branch
        assert_equal [['irgendein-name', 'tag'], ['v1.0.0', 'tag'], ['v1.0.1', 'tag'], ['main', 'branch']],
                     refs.map { |r| [r[:name], r[:kind]] }
        assert refs.all? { |r| r[:commit] == head && r[:time] > 0 }
        assert_equal 'main', LernAppGit.default_branch('test-app')

        # a new commit is there after the next fetch
        write(work, 'index.html', File.read(File.join(work, 'index.html')) + "<!-- neu -->\n")
        newer = commit(work, 'Änderung')
        push(work, 'test-app')
        assert_nil LernAppGit.fetch('test-app', repo, false)
        assert_equal newer, LernAppGit.head('test-app')
    end

    def test_unreachable
        message = LernAppGit.fetch('test-app', 'https://codeberg.org/lehrkraft/gibt-es-nicht', false)
        assert_match(/nicht erreichbar/, message)
        refute File.exist?(LernAppGit.mirror('test-app'))
    end

    def test_private_over_ssh
        assert_equal 'git@github.com:name/app.git', LernAppGit.remote('https://github.com/name/app', true)
        assert_equal 'git@gitlab.com:gruppe/unter/app.git', LernAppGit.remote('https://gitlab.com/gruppe/unter/app', true)
        assert_equal 'https://github.com/name/app', LernAppGit.remote('https://github.com/name/app', false)
        assert_match(%r{-i /.*/keys/meine-app }, LernAppGit.env('meine-app', true)['GIT_SSH_COMMAND'])
        assert_equal '0', LernAppGit.env('meine-app', false)['GIT_TERMINAL_PROMPT']
        assert_raises(ArgumentError) { LernAppGit.mirror('../x') }
    end
end

class LernAppCheckTest < Minitest::Test
    include LernAppRepoHelper

    def fetch_and_check(work, id = 'test-app')
        repo = publish_repo(work, id)
        assert_nil LernAppGit.fetch(id, repo, false)
        check(id, LernAppGit.head(id))
    end

    def errors(result)
        result[:messages].select { |m| m['art'] == 'fehler' }
    end

    def test_a_good_app
        result = fetch_and_check(new_app)
        # »version« is free: any text, or none
        assert_equal [], errors(fetch_and_check(new_app('version' => 'Herbst 2026')))
        assert_equal [], errors(fetch_and_check(new_app('version' => nil)))
        assert_equal [], errors(result), result[:messages].inspect
        assert_equal '', result[:dir]
        # served: not README, LICENSE, LICENSES/, REUSE.toml
        assert_equal %w(_lernapp/lernapp-1.js bild.png index.html lernapp.json), result[:files].sort
    end

    def test_manifest
        assert_match(/lernapp.json fehlt/, errors(fetch_and_check(new_app.tap { |w| FileUtils.rm(File.join(w, 'lernapp.json')); commit(w, 'x') })).first['text'])
        result = fetch_and_check(new_app('id' => 'andere-app', 'version' => 7, 'level' => 1))
        texts = errors(result).map { |m| m['text'] }.join("\n")
        # another id: only a hint, the dashboard goes by the registered address
        refute_match(/angemeldet ist die App als/, texts)
        hints = result[:messages].select { |m| m['art'] == 'hinweis' }.map { |m| m['text'] }.join("\n")
        assert_match(/angemeldet ist die App als »test-app«. Im Dashboard gilt »test-app«/, hints)
        assert_match(/»version«/, texts)
        assert_match(/»purpose« fehlt/, texts)
        result = fetch_and_check(new_app('capabilities' => ['internet'], 'entry' => 'start.html', 'dir' => '../x'))
        texts = errors(result).map { |m| m['text'] }.join("\n")
        assert_match(/capabilities/, texts)
        assert_match(/»dir«/, texts)
        result = fetch_and_check(new_app('entry' => 'start.html'))
        assert_match(/Einstieg »start.html« fehlt/, errors(result).map { |m| m['text'] }.join)
        result = fetch_and_check(new_app('teacher_view' => [{'key' => 'x', 'label' => 'X'}]))
        assert_match(/nur auf Stufe 2/, errors(result).map { |m| m['text'] }.join)
        # »feedback«: who sent a report (LernApp.feedback())
        assert_match(/»feedback« ist "mit_namen" oder "anonym"/, errors(fetch_and_check(new_app('feedback' => 'aus'))).map { |m| m['text'] }.join)
        assert_equal [], errors(fetch_and_check(new_app('feedback' => 'mit_namen')))
    end

    # »settings«: what the dashboard can't use is an error, not left out
    # silently; example pictures are small served files
    def test_settings_and_example_pictures
        choice = lambda do |example|
            [{'key' => 'subtraktion', 'label' => 'Schriftliche Subtraktion', 'type' => 'choice', 'default' => 'uebertrag',
              'description' => 'Wie im Heft subtrahiert wird.',
              'options' => [
                  {'value' => 'uebertrag', 'label' => 'Mit Übertrag', 'description' => 'Der Übertrag steht klein in der nächsten Spalte.', 'example' => example},
                  {'value' => 'entbuendeln', 'label' => 'Mit Entbündeln'},
              ]}]
        end
        assert_equal [], errors(fetch_and_check(new_app('settings' => choice.call('bild.png'))))
        texts = errors(fetch_and_check(new_app('settings' => choice.call('fehlt.png')))).map { |m| m['text'] }.join("\n")
        assert_match(/Beispielbild »fehlt.png« fehlt/, texts)
        # not served, not a picture, outside the folder
        %w(README.md index.html ../bild.png /bild.png).each do |path|
            texts = errors(fetch_and_check(new_app('settings' => choice.call(path)))).map { |m| m['text'] }.join("\n")
            assert_match(/»example« ist der Pfad eines Bildes|Beispielbild/, texts, path)
        end
        big = new_app('settings' => choice.call('gross.png'))
        File.write(File.join(big, 'gross.png'), 'x' * (LernAppManifest::EXAMPLE_MAX_BYTES + 1))
        commit(big, 'groß')
        assert_match(/größer als 200 KB/, errors(fetch_and_check(big)).map { |m| m['text'] }.join)
        texts = errors(fetch_and_check(new_app('settings' => [{'key' => 'Farbe', 'label' => 'Farbe', 'type' => 'color'}]))).map { |m| m['text'] }.join
        assert_match(/»Farbe« in »settings« fehlt etwas/, texts)
        texts = errors(fetch_and_check(new_app('settings' => [{'key' => 'ziel', 'label' => 'Ziel', 'type' => 'number', 'description' => 'x' * 301}]))).map { |m| m['text'] }.join
        assert_match(/»description« ist ein Text/, texts)
        assert_match(/»settings« ist eine Liste/, errors(fetch_and_check(new_app('settings' => {'a' => 1}))).map { |m| m['text'] }.join)
        # chosen once by each teacher
        assert_equal [], errors(fetch_and_check(new_app('settings' => [choice.call('bild.png')[0].merge('scope' => 'teacher')])))
        texts = errors(fetch_and_check(new_app('settings' => [choice.call('bild.png')[0].merge('scope' => 'schule')]))).map { |m| m['text'] }.join
        assert_match(/»subtraktion«: »scope« ist "teacher"/, texts)
    end

    # a grid with rows per assignment: the file is served, readable, small
    def test_rows_per_assignment
        settings = [{'key' => 'aufgaben', 'label' => 'Nur diese Aufgaben', 'type' => 'lines'},
                    {'key' => 'bis', 'label' => 'Bis', 'type' => 'number'}]
        grid = {'key' => 'aufgaben', 'label' => 'Aufgaben', 'type' => 'grid', 'rows_from' => 'raster.json', 'rows_setting' => 'aufgaben',
                'values' => [{'key' => 'offen', 'label' => 'offen'}, {'key' => 'geloest', 'label' => 'gelöst'}]}
        rows = [{'key' => 'TR-03', 'label' => 'Sinus'}, {'key' => 'TR-05', 'label' => 'Kosinus'}]
        app = lambda do |g, file|
            work = new_app('level' => 2, 'purpose' => 'Üben.', 'settings' => settings, 'results' => [g])
            unless file.nil?
                write(work, 'raster.json', file)
                write(work, 'REUSE.toml', File.read(File.join(work, 'REUSE.toml')).sub('"*.png"', '"*.png", "raster.json"'))
                commit(work, 'Zeilen')
            end
            fetch_and_check(work)
        end
        result = app.call(grid, rows.to_json)
        assert_equal [], errors(result), result[:messages].inspect
        assert_includes result[:files], 'raster.json'
        assert_equal({'aufgaben' => LernAppRows.digest(rows)}, result[:rows_digests])
        texts = ->(r) { errors(r).map { |m| m['text'] }.join("\n") }
        assert_match(/»raster.json« fehlt/, texts.(app.call(grid, nil)))
        assert_match(/Zeilen ist kein gültiges JSON/, texts.(app.call(grid, '[{')))
        assert_match(/Zeilen ist leer/, texts.(app.call(grid, '[]')))
        assert_match(/Zeile 1: »label«/, texts.(app.call(grid, [{'key' => 'TR-03'}].to_json)))
        assert_match(/»rows_setting« ist der »key« einer Einstellung vom Typ »tasks« oder »lines«/, texts.(app.call(grid.merge('rows_setting' => 'bis'), rows.to_json)))
        assert_match(/»rows_from« ist der Pfad einer JSON-Datei/, texts.(app.call(grid.merge('rows_from' => '../raster.json'), rows.to_json)))
        # the number of tasks per student: a number setting
        assert_equal [], errors(app.call(grid.merge('count_setting' => 'bis'), rows.to_json))
        assert_match(/»count_setting« ist der »key« einer Einstellung vom Typ »number«/, texts.(app.call(grid.merge('count_setting' => 'aufgaben'), rows.to_json)))
        # group, tasks, minutes: checked, part of the digest
        more = [rows[0].merge('group' => 'Trigonometrie', 'tasks' => 4, 'minutes' => 12.5), rows[1]]
        result = app.call(grid, more.to_json)
        assert_equal [], errors(result)
        assert_equal LernAppRows.digest(more), result[:rows_digests]['aufgaben']
        assert_match(/Zeile 1: »tasks« ist eine ganze Zahl ab 1/, texts.(app.call(grid, [rows[0].merge('tasks' => 0)].to_json)))
        # the rows come from a setting chosen per assignment
        settings[0] = settings[0].merge('scope' => 'teacher')
        assert_match(/die je Zuweisung gewählt wird/, texts.(app.call(grid, rows.to_json)))
        settings[0] = settings[0].reject { |k, _| k == 'scope' }
        assert_match(/entweder »rows« oder »rows_from«/, texts.(app.call(grid.merge('rows' => rows), rows.to_json)))
        work = new_app('level' => 2, 'purpose' => 'Üben.', 'settings' => settings, 'teacher_view' => [grid])
        assert_match(/gibt es nur in »results«/, texts.(fetch_and_check(work)))
        # a table for the weeks: every row of the file, its own digest
        table = {'key' => 'aufgaben', 'label' => 'Fehler', 'type' => 'table', 'rows_from' => 'raster.json', 'columns' => [{'key' => 'klammer', 'label' => 'Klammern'}]}
        weekly = lambda do |t|
            work = new_app('level' => 2, 'purpose' => 'Üben.', 'settings' => settings, 'teacher_view' => [t], 'results' => [grid])
            write(work, 'raster.json', rows.to_json)
            write(work, 'REUSE.toml', File.read(File.join(work, 'REUSE.toml')).sub('"*.png"', '"*.png", "raster.json"'))
            commit(work, 'Zeilen')
            fetch_and_check(work)
        end
        result = weekly.(table)
        assert_equal [], errors(result), result[:messages].inspect
        assert_equal({'teacher_view/aufgaben' => LernAppRows.digest(rows), 'aufgaben' => LernAppRows.digest(rows)}, result[:rows_digests])
        assert_match(/»aufgaben« in »teacher_view« passt nicht/, texts.(weekly.(table.reject { |k, _| k == 'columns' })))
    end

    # »tasks«: the file with the exercises is there and readable
    def test_tasks_to_choose_from
        rows = [{'key' => 'terzen', 'label' => 'Terzen', 'grades' => [5], 'tasks' => 4, 'minutes' => 6}]
        count = {'key' => 'anzahl', 'label' => 'Anzahl', 'type' => 'number', 'default' => 5}
        app = lambda do |setting, file|
            work = new_app('level' => 0, 'settings' => [count, {'key' => 'aufgaben', 'label' => 'Übungen', 'type' => 'tasks'}.merge(setting)])
            if file
                write(work, 'aufgaben.json', file)
                write(work, 'REUSE.toml', File.read(File.join(work, 'REUSE.toml')).sub('"*.png"', '"*.png", "aufgaben.json"'))
                commit(work, 'Aufgaben')
            end
            errors(fetch_and_check(work)).map { |m| m['text'] }.join("\n")
        end
        from = {'from' => 'aufgaben.json'}
        assert_equal '', app.(from.merge('count_setting' => 'anzahl', 'choose' => true), rows.to_json)
        assert_equal '', app.({'list' => rows}, nil)
        assert_match(/»aufgaben.json« fehlt/, app.(from, nil))
        assert_match(/Aufgaben ist leer/, app.(from, '[]'))
        assert_match(/Zeile 1: »grades«/, app.(from, [rows[0].merge('grades' => ['5a'])].to_json))
        assert_match(/»count_setting« ist der »key« einer Einstellung vom Typ »number«/, app.(from.merge('count_setting' => 'fehlt'), rows.to_json))
        assert_match(/»choose« ist true oder false/, app.(from.merge('choose' => 'ja'), rows.to_json))
        assert_match(/bei »tasks« entweder »from«/, app.({}, nil))
    end

    # entries the dashboard can't use are said, not just left out
    def test_unusable_values_and_starts
        texts = ->(extra) { errors(fetch_and_check(new_app({'level' => 2, 'purpose' => 'Üben.'}.merge(extra)))).map { |m| m['text'] }.join("\n") }
        fine = {'key' => 'minuten', 'label' => 'Minuten'}
        assert_equal '', texts.('teacher_view' => (1..9).map { |i| {'key' => "w#{i}", 'label' => "W#{i}"} }, 'starts' => [{'id' => 'a', 'label' => 'A'}])
        assert_match(/»Minuten« in »teacher_view« passt nicht/, texts.('teacher_view' => [fine, fine.merge('key' => 'Minuten')]))
        assert_match(/»von« in »results« passt nicht/, texts.('results' => [{'key' => 'von'}]))
        assert_match(/»minuten« in »results« passt nicht/, texts.('results' => [fine.merge('type' => 'liste')]))
        assert_match(/»minuten« in »results« gibt es schon/, texts.('results' => [fine, fine]))
        assert_match(/Eintrag 2 in »starts« passt nicht/, texts.('starts' => [{'id' => 'a', 'label' => 'A'}, 'b']))
        assert_match(/»teacher_view« ist eine Liste/, texts.('teacher_view' => {}))
        grid = {'key' => 'g', 'label' => 'G', 'type' => 'grid', 'rows' => [{'key' => 'a', 'label' => 'A'}, {'key' => 'B', 'label' => 'B'}], 'values' => [{'key' => 'x', 'label' => 'X'}]}
        assert_match(/»g« in »results«: In »rows« passt nicht jeder Eintrag/, texts.('results' => [grid]))
    end

    def test_served_folder
        work = new_app('dir' => 'dist')
        FileUtils.mkdir_p(File.join(work, 'dist'))
        %w(index.html _lernapp bild.png).each { |f| FileUtils.mv(File.join(work, f), File.join(work, 'dist', f)) }
        write(work, 'REUSE.toml', File.read(File.join(work, 'REUSE.toml')).sub('"*.png"', '"dist/**"'))
        write(work, 'src/main.ts', 'export {}')
        commit(work, 'dist')
        result = fetch_and_check(work)
        assert_equal [], errors(result), result[:messages].inspect
        assert_equal 'dist', result[:dir]
        assert_equal %w(_lernapp/lernapp-1.js bild.png index.html), result[:files].sort
    end

    def test_files
        work = new_app
        write(work, 'tool.exe', 'MZ')
        write(work, '.github/workflow.yml', 'x')
        File.symlink('index.html', File.join(work, 'link.html'))
        commit(work, 'Dateien')
        texts = errors(fetch_and_check(work)).map { |m| [m['datei'], m['text']] }
        assert_includes texts, ['tool.exe', 'Dateityp ».exe« ist nicht erlaubt.']
        assert_includes texts, ['link.html', 'Symbolische Links sind nicht erlaubt.']
        refute texts.any? { |d, _| d.to_s.start_with?('.github') }
    end

    # own files instead of one big HTML file (doc/Lern-Apps.md, »Repository«)
    def test_big_and_embedded
        work = new_app
        head = "<!-- SPDX-FileCopyrightText: 2026 Test -->\n<!-- SPDX-License-Identifier: MIT -->\n"
        sample = 'QUJD' * 40_000 # 160 KB of Base64
        write(work, 'gross.html', head + "<script type='application/json'>{\"a\": \"#{sample * 34}\"}</script>\n<script src='https://cdn.example.org/x.js'></script>\n")
        write(work, 'klaenge.js', "// SPDX-FileCopyrightText: 2026 Test\n// SPDX-License-Identifier: MIT\nconst k = '#{sample}';\n")
        write(work, 'ohne-endung', 'Lizenztext')
        commit(work, 'gross')
        messages = fetch_and_check(work)[:messages]
        texts = messages.map { |m| [m['art'], m['datei'], m['text']] }
        assert texts.any? { |a, d, t| a == 'fehler' && d == 'gross.html' && t.start_with?('Die Datei ist größer als 5 MB (5.2 MB).') }
        assert texts.any? { |a, d, t| a == 'hinweis' && d == 'klaenge.js' && t.include?('eingebettete Daten (156 KB Base64)') }
        assert_includes texts, ['fehler', 'ohne-endung', 'Dateien ohne Endung sind nicht erlaubt (Lizenztexte gehören nach LICENSES/).']
        # small symbols stay quiet
        refute texts.any? { |_, d, _| d == 'index.html' }
    end

    def test_other_servers
        work = new_app
        write(work, 'index.html', File.read(File.join(work, 'index.html')) + <<~HTML)
            <script src="https://cdn.example.org/lib.js"></script>
            <link rel="stylesheet" href="//fonts.example.org/a.css">
            <img srcset="a.png 1x, https://x.example.org/b.png 2x">
            <base href="/">
            <style>body { background: url('https://x.example.org/b.png'); }</style>
            <svg xmlns="http://www.w3.org/2000/svg"><use href="#a"/></svg>
        HTML
        write(work, 'app.js', "// SPDX-FileCopyrightText: 2026 Test\n// SPDX-License-Identifier: MIT\nfetch('https://api.example.org/x');\nfetch('daten.json');\nimport x from 'https://esm.example.org/x.js';\nnew WebSocket(adresse);\n")
        write(work, 'style.css', "/* SPDX-FileCopyrightText: 2026 Test */\n/* SPDX-License-Identifier: MIT */\n@import url(\"https://fonts.example.org/x.css\");\n.a { background: url(bild.png); }\n")
        commit(work, 'fremd')
        found = errors(fetch_and_check(work)).map { |m| [m['datei'], m['zeile']] }
        assert_includes found, ['index.html', 7]
        assert_includes found, ['index.html', 8]
        assert_includes found, ['index.html', 9]
        assert_includes found, ['index.html', 10]
        assert_includes found, ['index.html', 11]
        refute_includes found, ['index.html', 12] # the SVG namespace loads nothing
        refute_includes found, ['index.html', 6]  # a link to click is fine
        assert_includes found, ['app.js', 3]
        refute_includes found, ['app.js', 4]
        assert_includes found, ['app.js', 5]
        assert_includes found, ['app.js', 6]
        assert_includes found, ['style.css', 3]
        refute_includes found, ['style.css', 4]
    end

    def test_licenses
        work = new_app
        write(work, 'ohne.js', "window.x = 1;\n")
        write(work, 'gpl.js', "// SPDX-FileCopyrightText: 2026 Test\n// SPDX-License-Identifier: GPL-3.0-or-later\n")
        write(work, 'unfrei.js', "// SPDX-FileCopyrightText: 2026 Test\n// SPDX-License-Identifier: LicenseRef-Proprietaer\n")
        write(work, 'klang.mp3', 'ID3')
        write(work, 'klang.mp3.license', "SPDX-FileCopyrightText: 2026 Test\nSPDX-License-Identifier: CC-BY-4.0\n")
        # the school's logo: allowed, but only for an image
        write(work, 'logo.png', 'PNG')
        write(work, 'logo.png.license', "SPDX-FileCopyrightText: Beispielschule\nSPDX-License-Identifier: LicenseRef-Schullogo\n")
        write(work, 'logo.js', "// SPDX-FileCopyrightText: 2026 Test\n// SPDX-License-Identifier: LicenseRef-Schullogo\n")
        write(work, 'LICENSES/LicenseRef-Schullogo.txt', "Das Logo der Schule.\n")
        FileUtils.rm(File.join(work, 'LICENSE'))
        commit(work, 'Lizenzen')
        result = fetch_and_check(work)
        texts = errors(result).map { |m| [m['datei'], m['text']] }
        assert texts.any? { |d, t| d == 'ohne.js' && t =~ /Lizenzangabe fehlt/ }
        assert texts.any? { |d, t| d == 'gpl.js' && t == 'Der Lizenztext fehlt: LICENSES/GPL-3.0-or-later.txt' }
        assert texts.any? { |d, t| d == 'unfrei.js' && t =~ /nicht erlaubt/ }
        assert texts.any? { |d, t| d == 'klang.mp3' && t == 'Der Lizenztext fehlt: LICENSES/CC-BY-4.0.txt' }
        assert texts.any? { |d, _| d == 'LICENSE' }
        refute texts.any? { |d, _| d == 'logo.png' }
        assert_includes texts, ['logo.js', '»LicenseRef-Schullogo« gilt nur für das Logo der Schule, als Bilddatei.']
        refute_includes result[:files], 'klang.mp3.license'
    end

    def test_reuse_toml_globs
        assert LernAppReuseToml.match?('noten/**', 'noten/a/b.png')
        refute LernAppReuseToml.match?('noten/*', 'noten/a/b.png')
        assert LernAppReuseToml.match?('*.png', 'bild.png')
        refute LernAppReuseToml.match?('*.png', 'bilder/bild.png')
        parsed = LernAppReuseToml.parse(<<~TOML)
            version = 1
            [[annotations]]
            path = [
              "a/**",
              "b.png",
            ]
            SPDX-FileCopyrightText = "2026 \\"Test\\""
            SPDX-License-Identifier = "CC-BY-4.0" # Kommentar
        TOML
        assert_equal [{'path' => ['a/**', 'b.png'], 'SPDX-FileCopyrightText' => '2026 "Test"', 'SPDX-License-Identifier' => 'CC-BY-4.0'}], parsed
    end

    def test_approval
        base = {'level' => 2, 'purpose' => 'Wozu.', 'capabilities' => ['midi'],
                'teacher_view' => [{'key' => 'minuten', 'label' => 'Minuten'}], 'results' => []}
        approved = LernAppCheck.approval_values(base)
        assert_equal ['Erste Version der App.'], LernAppCheck.approval_reasons(approved, nil)
        assert_equal [], LernAppCheck.approval_reasons(LernAppCheck.approval_values(base.merge('title' => 'Neu')), approved)
        reasons = LernAppCheck.approval_reasons(LernAppCheck.approval_values(base.merge(
            'level' => 1, 'capabilities' => ['midi', 'microphone'], 'purpose' => 'Anders.')), approved)
        assert_equal ['Die Stufe ändert sich (2 → 1).', 'Die Berechtigungen ändern sich (MIDI → Mikrofon, MIDI).',
                      'Der Zweck (»purpose«) ändert sich.', 'Was Lehrkräfte sehen (»teacher_view«, »results«), ändert sich.'], reasons
        # who sent a report (»feedback«) is the teacher's choice, no review:
        # neither way, nor a switch, nor an approval from when it was one
        named = LernAppCheck.approval_values(base.merge('feedback' => 'mit_namen'))
        anonymous = LernAppCheck.approval_values(base.merge('feedback' => 'anonym'))
        assert_equal ['Erste Version der App.'], LernAppCheck.approval_reasons(named, nil)
        assert_equal [], LernAppCheck.approval_reasons(named, anonymous)
        assert_equal [], LernAppCheck.approval_reasons(anonymous, named)
        assert_equal [], LernAppCheck.approval_reasons(named, approved.merge('feedback' => 'anonym'))
        assert_nil approved['feedback']
        # rows per assignment: another file (a new row, another label) is
        # a change of what teachers see
        grid = {'settings' => [{'key' => 'aufgaben', 'label' => 'Aufgaben', 'type' => 'lines'}],
                'results' => [{'key' => 'raster', 'label' => 'Raster', 'type' => 'grid', 'rows_from' => 'raster.json',
                               'rows_setting' => 'aufgaben', 'values' => [{'key' => 'ok', 'label' => 'ok'}]}]}
        with_grid = LernAppCheck.approval_values(base.merge(grid), {'raster' => 'a' * 64})
        assert_equal 'a' * 64, with_grid['results'][0]['rows_digest']
        assert_equal [], LernAppCheck.approval_reasons(LernAppCheck.approval_values(base.merge(grid), {'raster' => 'a' * 64}), with_grid)
        assert_equal ['Was Lehrkräfte sehen (»teacher_view«, »results«), ändert sich.'],
                     LernAppCheck.approval_reasons(LernAppCheck.approval_values(base.merge(grid), {'raster' => 'b' * 64}), with_grid)
        # apps without such a grid: as before
        assert_equal approved, LernAppCheck.approval_values(base, {})
    end
end

class LernAppStoreTest < Minitest::Test
    include LernAppRepoHelper

    def test_install_publish_and_switch_back
        work = new_app
        repo = publish_repo(work, 'test-app')
        assert_nil LernAppGit.fetch('test-app', repo, false)
        first = LernAppGit.head('test-app')
        root = File.join(@dir, 'export')
        LernAppGit.export('test-app', first, root)
        result = LernAppCheck.run(LernAppGit.tree('test-app', first), root, 'test-app')
        LernAppStore.install('test-app', first, root, result[:dir], result[:files])
        assert LernAppStore.present?('test-app', first)
        refute File.exist?(File.join(LernAppStore.path('test-app', first), 'README.md'))
        assert_equal 'test-app', JSON.parse(File.read(LernAppStore.manifest_path('test-app', first)))['id']

        # an older folder made by hand goes when the first version is published
        FileUtils.mkdir_p(File.join(LernAppStore.live_path('test-app'), 'alt'))
        assert_nil LernAppStore.live_commit('test-app')
        LernAppStore.publish('test-app', first)
        assert_equal first, LernAppStore.live_commit('test-app')
        assert File.exist?(File.join(LernAppStore.live_path('test-app'), 'index.html'))
        assert_equal LernAppStore.manifest_path('test-app', first), LernAppStore.live_manifest_path('test-app')

        write(work, 'index.html', File.read(File.join(work, 'index.html')) + "<!-- 2 -->\n")
        second = commit(work, 'zwei')
        push(work, 'test-app')
        LernAppGit.fetch('test-app', repo, false)
        root2 = File.join(@dir, 'export2')
        LernAppGit.export('test-app', second, root2)
        result = LernAppCheck.run(LernAppGit.tree('test-app', second), root2, 'test-app')
        LernAppStore.install('test-app', second, root2, result[:dir], result[:files])
        LernAppStore.publish('test-app', second)
        assert_equal second, LernAppStore.live_commit('test-app')
        LernAppStore.publish('test-app', first)
        assert_equal first, LernAppStore.live_commit('test-app')

        LernAppStore.prune('test-app', [first])
        refute LernAppStore.present?('test-app', second)
        assert LernAppStore.present?('test-app', first)
        assert_raises(RuntimeError) { LernAppStore.publish('test-app', second) }
        assert_raises(ArgumentError) { LernAppStore.path('test-app', '../../x') }

        LernAppStore.remove('test-app')
        refute File.exist?(LernAppStore.live_path('test-app'))
        refute File.exist?(LernAppStore.versions_dir('test-app'))
        refute File.exist?(LernAppGit.mirror('test-app'))
    end
end
