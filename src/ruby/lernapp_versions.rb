# Lern-Apps: fetching an app from its repository, checking a commit and
# keeping the checked versions (doc/Lern-Apps.md, »Veröffentlichen« and »So
# prüft die Plattform«, steps 1 and 4) – without a database.
# include/lernapp_publish.rb keeps the results and offers them to teachers
# and the review. Tested in test/unit/lernapp_versions_test.rb.
#
# On disk (LernAppHosts.dir, /internal/lernapps):
#   repos/<id>.git                    a mirror of the repository
#   versions/<id>/<commit>/           the files a checked commit serves
#   versions/<id>/<commit>.lernapp.json  its lernapp.json (also when "dir"
#                                     is a subfolder)
#   live/<id> -> ../versions/<id>/<commit>  what the app's address serves
#                                     (a link, switched in one step)
require 'fileutils'
require 'json'
require 'open3'
require 'securerandom'
require 'rubygems'

# git, always with an argument list (never a shell string), without asking
# for passwords, with a time limit
module LernAppGit
    TIMEOUT = 120
    # a repository bigger than this is not kept
    REPO_MAX_BYTES = 500 * 1024 * 1024

    @rewrite = {}
    class << self
        # the test stack fetches from local repositories instead:
        # {'file:///…/' => 'https://codeberg.org/'} (git's url.<to>.insteadOf <from>)
        attr_accessor :rewrite
    end

    def self.dir
        LernAppHosts.dir
    end

    def self.mirror(id)
        raise ArgumentError, 'bad Lern-App id' unless id.to_s =~ /\A[a-z0-9-]{1,40}\z/
        File.join(dir, 'repos', "#{id}.git")
    end

    # where git fetches from: the https address for a public repository,
    # ssh with the deploy key for a private one
    def self.remote(repo, private_repo)
        return repo unless private_repo
        m = repo.to_s.match(%r{\Ahttps://([a-z0-9.-]+)/([A-Za-z0-9_.\-/]+)\z})
        raise ArgumentError, 'bad repository address' unless m
        "git@#{m[1]}:#{m[2]}.git"
    end

    def self.env(id, private_repo)
        env = {
            'GIT_TERMINAL_PROMPT' => '0', 'GIT_ASKPASS' => '/bin/false', 'SSH_ASKPASS' => '/bin/false',
            'GIT_CONFIG_NOSYSTEM' => '1', 'LC_ALL' => 'C',
        }
        # the key's path is made from the checked id only
        known = File.join(dir, 'known_hosts')
        key = private_repo ? LernAppKeys.path(id) : '/dev/null'
        env['GIT_SSH_COMMAND'] = "ssh -i #{key} -o IdentitiesOnly=yes -o BatchMode=yes " \
                                 "-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=#{known}"
        env
    end

    # [success, stdout, stderr]; out: a file for stdout instead
    def self.run(env, args, timeout: TIMEOUT, out: nil)
        options = {:pgroup => true, :in => File::NULL}
        stdout_r, stdout_w = out ? [nil, nil] : IO.pipe
        stderr_r, stderr_w = IO.pipe
        options[:out] = out ? [out, 'w'] : stdout_w
        options[:err] = stderr_w
        pid = Process.spawn(env, *args, options)
        stdout_w&.close
        stderr_w.close
        readers = [stdout_r, stderr_r].compact.map { |io| Thread.new { io.read.to_s } }
        waiter = Process.detach(pid)
        unless waiter.join(timeout)
            begin
                Process.kill('KILL', -pid)
            rescue StandardError
                nil
            end
            waiter.join
            readers.each(&:join)
            return [false, '', 'Zeitüberschreitung']
        end
        texts = readers.map(&:value)
        [waiter.value.success?, out ? '' : texts.first, texts.last]
    ensure
        [stdout_r, stderr_r].compact.each { |io| io.close unless io.closed? }
    end

    def self.git(id, private_repo, *args, **options)
        config = (rewrite || {}).flat_map { |to, from| ['-c', "url.#{to}.insteadOf=#{from}"] }
        run(env(id, private_repo), ['git', *config, *args], **options)
    end

    # the repository's address in a message, without anything secret
    def self.problem(stderr, private_repo)
        text = stderr.to_s
        if text =~ /Zeitüberschreitung/
            'Das Repository hat nicht rechtzeitig geantwortet.'
        elsif private_repo && text =~ /Permission denied|publickey|Could not read from remote|not found|does not exist/i
            'Das Repository ist nicht erreichbar. Ist der Deploy-Schlüssel im Repository eingetragen (nur lesen)?'
        elsif text =~ /not found|does not exist|not appear to be a git repository|could not read Username|Authentication failed|terminal prompts disabled/i
            'Das Repository ist nicht erreichbar. Ist es öffentlich, und stimmt die Adresse?'
        else
            'Das Repository konnte nicht abgerufen werden.'
        end
    end

    # brings the mirror up to date (makes it the first time): nil or a message
    def self.fetch(id, repo, private_repo)
        m = mirror(id)
        url = remote(repo, private_repo)
        FileUtils.mkdir_p(File.dirname(m))
        if File.directory?(m)
            git(id, private_repo, '--git-dir', m, 'remote', 'set-url', 'origin', url)
            ok, _, err = git(id, private_repo, '--git-dir', m, 'fetch', '--prune', '--quiet', 'origin')
        else
            tmp = "#{m}.tmp-#{SecureRandom.hex(4)}"
            ok, _, err = git(id, private_repo, 'clone', '--mirror', '--quiet', '--no-hardlinks', url, tmp)
            ok ? File.rename(tmp, m) : FileUtils.rm_rf(tmp)
        end
        return problem(err, private_repo) unless ok
        return 'Das Repository ist größer als 500 MB.' if size(id) > REPO_MAX_BYTES
        nil
    end

    def self.size(id)
        ok, out, = git(id, false, '--git-dir', mirror(id), 'count-objects', '-v')
        return 0 unless ok
        out.scan(/^(size|size-pack): (\d+)/).sum { |_, kib| kib.to_i * 1024 }
    end

    # the newest commit of the main branch, or nil
    def self.head(id)
        ok, out, = git(id, false, '--git-dir', mirror(id), 'rev-parse', '--verify', '--quiet', 'HEAD^{commit}')
        ok && out.strip =~ /\A[0-9a-f]{40}\z/ ? out.strip : nil
    end

    # a branch or tag name the dashboard shows and offers (anything else is
    # left out)
    REF_NAME = %r{\A[A-Za-z0-9][A-Za-z0-9._/+-]{0,99}\z}
    # only the newest branches and tags are checked
    REFS_MAX = 20

    # the branches and tags, newest commit first (a tag before a branch on
    # the same commit): [{:name, :kind ('branch' | 'tag'), :commit, :time}]
    def self.refs(id)
        format = "%(refname)\t%(objecttype)\t%(objectname)\t%(committerdate:unix)\t%(*objecttype)\t%(*objectname)\t%(*committerdate:unix)"
        ok, out, = git(id, false, '--git-dir', mirror(id), 'for-each-ref', "--format=#{format}", 'refs/heads', 'refs/tags')
        return [] unless ok
        list = out.lines.map do |line|
            ref, type, object, time, peeled_type, peeled, peeled_time = line.chomp.split("\t", -1)
            kind = ref.start_with?('refs/heads/') ? 'branch' : 'tag'
            name = ref.sub(%r{\Arefs/(heads|tags)/}, '')
            commit, time = type == 'tag' ? (peeled_type == 'commit' ? [peeled, peeled_time] : nil) : (type == 'commit' ? [object, time] : nil)
            next unless commit =~ /\A[0-9a-f]{40}\z/ && name =~ REF_NAME && !name.include?('..')
            {:name => name, :kind => kind, :commit => commit, :time => time.to_i}
        end.compact
        list.sort_by { |r| [-r[:time], r[:kind] == 'tag' ? 0 : 1, r[:name]] }.first(REFS_MAX)
    end

    # the name of the branch HEAD points to (main, master, …) or nil
    def self.default_branch(id)
        ok, out, = git(id, false, '--git-dir', mirror(id), 'symbolic-ref', '--quiet', 'HEAD')
        ok && out.strip.start_with?('refs/heads/') ? out.strip.sub('refs/heads/', '') : nil
    end

    # the files of a commit: [{:path, :mode, :size}] (submodules with :mode '160000')
    def self.tree(id, commit)
        ok, out, = git(id, false, '--git-dir', mirror(id), 'ls-tree', '-r', '-l', '-z', '--full-tree', commit)
        return nil unless ok
        out.split("\0").map do |entry|
            meta, path = entry.split("\t", 2)
            mode, _type, _sha, size = meta.split(' ')
            {:path => path, :mode => mode, :size => size.to_i}
        end
    end

    # the commit's files into the (empty) folder target
    def self.export(id, commit, target)
        FileUtils.mkdir_p(target)
        tar = "#{target}.tar"
        ok, = git(id, false, '--git-dir', mirror(id), 'archive', '--format=tar', commit, out: tar)
        ok &&= run({}, ['tar', '-x', '-f', tar, '-C', target])[0]
        ok
    ensure
        File.delete(tar) if tar && File.exist?(tar)
    end
end

# The minimal part of TOML that REUSE.toml uses: [[annotations]] with
# path (a string or a list of strings) and the SPDX keys as strings.
module LernAppReuseToml
    def self.string(s)
        s = s.strip
        return nil unless s =~ /\A"((?:[^"\\]|\\.)*)"\z/
        $1.gsub(/\\(["\\nt])/) { { '"' => '"', '\\' => '\\', 'n' => "\n", 't' => "\t" }[$1] }
    end

    def self.value(s)
        s = s.strip
        if s.start_with?('[')
            return nil unless s.end_with?(']')
            s[1..-2].scan(/"(?:[^"\\]|\\.)*"/).map { |x| string(x) }
        else
            string(s)
        end
    end

    # [{'path' => [..], 'SPDX-License-Identifier' => .., 'SPDX-FileCopyrightText' => ..}]
    def self.parse(text)
        annotations = []
        current = nil
        pending = nil
        text.each_line do |line|
            line = line.sub(/\s+#[^"]*\z/, '').strip
            if pending
                pending[1] += ' ' + line
                next unless line.end_with?(']')
                line = "#{pending[0]} = #{pending[1]}"
                pending = nil
            end
            next if line.empty? || line.start_with?('#')
            if line == '[[annotations]]'
                current = {}
                annotations << current
            elsif current && line =~ /\A"?([A-Za-z0-9_-]+)"?\s*=\s*(.*)\z/
                key, raw = $1, $2
                if raw.start_with?('[') && !raw.end_with?(']')
                    pending = [key, raw]
                    next
                end
                v = value(raw)
                current[key] = key == 'path' && v.is_a?(String) ? [v] : v
            end
        end
        annotations
    end

    # REUSE's globs: * within a folder, ** across folders
    def self.match?(pattern, path)
        re = Regexp.escape(pattern).gsub('\*\*', "\0").gsub('\*', '[^/]*').gsub("\0", '.*')
        path =~ /\A#{re}\z/ ? true : false
    end
end

# The checks of a commit before it can be submitted (doc/Lern-Apps.md, »So
# prüft die Plattform«, step 1). Messages: {art: fehler | hinweis, datei,
# zeile, text}.
module LernAppCheck
    EXTENSIONS = %w(html css js mjs json svg png jpg jpeg webp gif ico mp3 ogg wav m4a mid woff2 txt md webmanifest).freeze
    TEXT = %w(html css js mjs json svg txt md webmanifest).freeze
    MAX_BYTES = 200 * 1024 * 1024
    # a text file at most (doc/Lern-Apps.md, »Repository«: own files instead
    # of one big HTML file); embedded data from this size on gets a hint
    MAX_TEXT_BYTES = 5 * 1024 * 1024
    EMBEDDED_HINT = 100 * 1024
    MAX_MESSAGES = 50
    # raised when a rule gets milder: versions that failed under older
    # rules are checked again (include/lernapp_publish.rb)
    RULES = 3
    # doc/Lern-Apps.md, »Lizenzangaben«: OSI licences for code, OFL for
    # fonts, CC for content, public domain with a source
    LICENSES = %w(
        MIT MIT-0 0BSD ISC BSD-2-Clause BSD-3-Clause Apache-2.0 MPL-2.0 EUPL-1.2 Zlib BSL-1.0 Unlicense
        LGPL-2.1-only LGPL-2.1-or-later LGPL-3.0-only LGPL-3.0-or-later GPL-2.0-only GPL-2.0-or-later
        GPL-3.0-only GPL-3.0-or-later AGPL-3.0-only AGPL-3.0-or-later
        OFL-1.1 CC0-1.0 CC-BY-3.0 CC-BY-4.0 CC-BY-SA-3.0 CC-BY-SA-4.0 LicenseRef-PublicDomain
        LicenseRef-Schullogo
    ).freeze
    # the school's logo (the dashboard shows it too): allowed in apps, as an
    # image only
    SCHOOL_LOGO = 'LicenseRef-Schullogo'
    IMAGES = %w(png jpg jpeg webp gif svg ico).freeze

    # what loads from or sends to another server, by file type; each with
    # what the message says (doc/Lern-Apps.md, »So prüft die Plattform« 1)
    FOREIGN = '(?:(?:https?|wss?):)?//'
    QUOTE = %q{["'`]}
    CSS_RULES = [
        [/url\(\s*["']?\s*#{FOREIGN}/i, 'url() lädt von einem anderen Server'],
        [/@import\s+(?:url\()?\s*["']?\s*#{FOREIGN}/i, '@import lädt von einem anderen Server'],
    ].freeze
    JS_RULES = [
        [/\bimport\s*(?:[\w*{}\s,$]+\s+from\s*)?#{QUOTE}#{FOREIGN}/, 'import lädt von einem anderen Server'],
        [/\bimport\s*\(\s*#{QUOTE}#{FOREIGN}/, 'import() lädt von einem anderen Server'],
        [/\bfetch\s*\(\s*#{QUOTE}#{FOREIGN}/, 'fetch() an einen anderen Server'],
        [/\.open\s*\(\s*["'][A-Za-z]+["']\s*,\s*#{QUOTE}#{FOREIGN}/, 'XMLHttpRequest an einen anderen Server'],
        [/\bnew\s+WebSocket\s*\(/, 'WebSocket (Verbindungen zu anderen Servern sind nicht erlaubt)'],
        [/\bnew\s+(?:EventSource|Worker|SharedWorker)\s*\(\s*#{QUOTE}#{FOREIGN}/, 'lädt von einem anderen Server'],
        [/\b(?:importScripts|sendBeacon)\s*\(\s*#{QUOTE}#{FOREIGN}/, 'lädt von einem anderen Server oder schickt dorthin'],
    ].freeze
    HTML_RULES = [
        [/\b(?:src|poster|data|action|formaction|background)\s*=\s*["']?\s*#{FOREIGN}/i, 'lädt von einem anderen Server'],
        [/\bsrcset\s*=\s*["'][^"']*#{FOREIGN}/i, 'srcset lädt von einem anderen Server'],
        [/<link\b[^>]*\bhref\s*=\s*["']?\s*#{FOREIGN}/i, '<link> lädt von einem anderen Server'],
        [/<(?:use|image|feImage|script)\b[^>]*\b(?:xlink:)?href\s*=\s*["']?\s*#{FOREIGN}/i, 'SVG-Verweis auf einen anderen Server'],
        [/<base\b/i, '<base> ist nicht erlaubt'],
        [/<meta\b[^>]*http-equiv/i, '<meta http-equiv> ist nicht erlaubt'],
    ].freeze
    MANIFEST_RULES = [
        [/"(?:src|start_url|scope)"\s*:\s*"#{FOREIGN}/, 'verweist auf einen anderen Server'],
    ].freeze

    def self.message(art, text, datei = nil, zeile = nil)
        {'art' => art, 'datei' => datei, 'zeile' => zeile, 'text' => text}.compact
    end

    def self.ext(path)
        File.extname(path).delete('.').downcase
    end

    # a relative path inside the repository, or nil
    def self.clean_dir(dir)
        return '' if dir.nil? || dir == '.' || dir == './'
        return nil unless dir.is_a?(String) && dir.size <= 200
        parts = dir.sub(%r{\A\./}, '').sub(%r{/\z}, '').split('/')
        return nil if parts.empty? || parts.any? { |p| p.empty? || p == '.' || p == '..' || p.start_with?('.') }
        parts.join('/')
    end

    NOT_SERVED = %w(README.md AGENTS.md LICENSE LICENSE.md LICENSE.txt COPYING REUSE.toml).freeze

    # not served: hidden files and folders, README.md, AGENTS.md,
    # lernapp-tests/ and the licensing (LICENSE, LICENSES/, REUSE.toml,
    # .license files)
    def self.served?(rel)
        parts = rel.split('/')
        return false if parts.any? { |p| p.start_with?('.') }
        return false if NOT_SERVED.include?(rel) || %w(lernapp-tests LICENSES).include?(parts.first)
        return false if rel.end_with?('.license')
        true
    end

    # the scans for one text file: [[line, text]]
    def self.scan_foreign(path, content)
        rules = case ext(path)
                when 'html' then HTML_RULES + CSS_RULES + JS_RULES
                when 'svg' then HTML_RULES + CSS_RULES
                when 'css' then CSS_RULES
                when 'js', 'mjs' then JS_RULES
                when 'webmanifest' then MANIFEST_RULES
                else []
                end
        found = []
        content.each_line.with_index(1) do |line, number|
            rules.each do |re, text|
                found << [number, text] if line =~ re
            end
        end
        found.uniq
    end

    # the SPDX identifiers of an expression (»MIT OR Apache-2.0«)
    def self.license_ids(expression)
        expression.to_s.gsub(/[()]/, ' ').split(/\s+/).reject { |w| w.empty? || %w(AND OR WITH).include?(w) }
    end

    # the head of a text file: [license, copyright] (either may be nil)
    def self.header(content)
        head = content.each_line.first(30).join
        license = head[/SPDX-License-Identifier:\s*([^\n*]+?)\s*(?:-->|\*\/)?\s*$/, 1]
        copyright = head =~ /SPDX-FileCopyrightText:\s*\S/ ? true : nil
        [license, copyright]
    end

    # licensing per REUSE: each served file named in its head, a .license
    # file next to it or REUSE.toml, with an allowed licence whose text is in
    # LICENSES/
    def self.check_licenses(root, files_repo, paths, messages)
        messages << message('fehler', 'Es fehlt die Datei LICENSE mit der Lizenz der App.', 'LICENSE') unless files_repo.include?('LICENSE') || files_repo.any? { |p| p =~ /\ALICENSE\.(md|txt)\z/ }
        license_texts = files_repo.select { |p| p =~ %r{\ALICENSES/[^/]+\.txt\z} }.map { |p| File.basename(p, '.txt') }
        messages << message('fehler', 'Es fehlt der Ordner LICENSES/ mit den Lizenztexten.', 'LICENSES/') if license_texts.empty?
        annotations = []
        if files_repo.include?('REUSE.toml')
            annotations = LernAppReuseToml.parse(File.read(File.join(root, 'REUSE.toml'))) rescue []
            messages << message('fehler', 'REUSE.toml ist nicht lesbar.', 'REUSE.toml') if annotations.empty? && File.size(File.join(root, 'REUSE.toml')) > 20
        end
        missing = []
        used = {}
        paths.each do |path|
            license = nil
            copyright = nil
            full = File.join(root, path)
            if TEXT.include?(ext(path)) && File.size(full) <= MAX_TEXT_BYTES
                license, copyright = header(File.read(full, :encoding => 'UTF-8').scrub)
            end
            if license.nil? && files_repo.include?("#{path}.license")
                license, copyright = header(File.read("#{full}.license", :encoding => 'UTF-8').scrub)
            end
            if license.nil? || copyright.nil?
                # the last matching annotation wins (REUSE.toml)
                a = annotations.reverse.find { |x| (x['path'] || []).any? { |pattern| LernAppReuseToml.match?(pattern, path) } }
                if a
                    license ||= a['SPDX-License-Identifier']
                    copyright ||= a['SPDX-FileCopyrightText'] ? true : nil
                end
            end
            if license.nil? || copyright.nil?
                missing << path
                next
            end
            ids = license_ids(license)
            if ids.include?(SCHOOL_LOGO) && !IMAGES.include?(ext(path))
                messages << message('fehler', "»#{SCHOOL_LOGO}« gilt nur für das Logo der Schule, als Bilddatei.", path)
            end
            ids.each { |l| (used[l] ||= []) << path }
        end
        unless missing.empty?
            missing.first(10).each { |p| messages << message('fehler', 'Lizenzangabe fehlt (SPDX-License-Identifier und SPDX-FileCopyrightText im Kopf der Datei oder in REUSE.toml).', p) }
            messages << message('fehler', "… und #{missing.size - 10} weitere Dateien ohne Lizenzangabe.") if missing.size > 10
        end
        used.each do |l, files|
            if !LICENSES.include?(l)
                messages << message('fehler', "Die Lizenz »#{l}« ist nicht erlaubt (erlaubt sind die Kennungen unter »Lizenzangaben«).", files.first)
            elsif !license_texts.include?(l)
                messages << message('fehler', "Der Lizenztext fehlt: LICENSES/#{l}.txt", files.first)
            end
        end
    end

    # entries: LernAppGit.tree; root: the exported commit; id: the
    # registered id. {:manifest, :dir, :files (served, relative to dir), :messages}
    def self.run(entries, root, id)
        messages = []
        result = {:manifest => nil, :dir => nil, :files => [], :messages => messages}
        by_path = entries.to_h { |e| [e[:path], e] }
        unless by_path['lernapp.json']
            messages << message('fehler', 'lernapp.json fehlt (im obersten Ordner des Repositorys).', 'lernapp.json')
            return result
        end
        m = LernAppManifest.read(File.join(root, 'lernapp.json'))
        unless m
            messages << message('fehler', 'lernapp.json ist kein gültiges JSON-Objekt (höchstens 64 KB).', 'lernapp.json')
            return result
        end
        result[:manifest] = m
        # the dashboard goes by the registered address; the id only counts
        # where the app runs on its own (lernapp-1.js)
        messages << message('hinweis', "»id« ist »#{m['id']}«, angemeldet ist die App als »#{id}«. Im Dashboard gilt »#{id}«; trag es auch in lernapp.json ein, damit die App überall dieselbe id hat.", 'lernapp.json') unless m['id'] == id
        # »version« is free (shown with the version, no rule for it)
        messages << message('fehler', '»version« ist ein Text, höchstens 40 Zeichen lang.', 'lernapp.json') unless m['version'].nil? || (m['version'].is_a?(String) && m['version'].size <= 40)
        messages << message('fehler', '»level« ist 0, 1 oder 2.', 'lernapp.json') unless [0, 1, 2].include?(m['level'])
        # (»subject« is optional)
        %w(title description).each do |k|
            messages << message('fehler', "»#{k}« fehlt.", 'lernapp.json') unless m[k].is_a?(String) && !m[k].strip.empty?
        end
        if [1, 2].include?(m['level'])
            unless m['purpose'].is_a?(String) && !m['purpose'].strip.empty? && m['purpose'].size <= LernAppRules::PURPOSE_MAX
                messages << message('fehler', "»purpose« fehlt (ab Stufe 1 Pflicht, höchstens #{LernAppRules::PURPOSE_MAX} Zeichen).", 'lernapp.json')
            end
        end
        unless m['feedback'].nil? || LernAppManifest::FEEDBACK.include?(m['feedback'])
            messages << message('fehler', '»feedback« ist "mit_namen" oder "anonym".', 'lernapp.json')
        end
        caps = m['capabilities'].nil? ? [] : m['capabilities']
        unless caps.is_a?(Array) && caps.all? { |c| LernAppRules::CAPABILITIES.key?(c) }
            messages << message('fehler', '»capabilities« enthält nur "microphone", "camera" oder "midi".', 'lernapp.json')
        end
        if m['level'] != 2 && ((m['teacher_view'].is_a?(Array) && !m['teacher_view'].empty?) || (m['results'].is_a?(Array) && !m['results'].empty?))
            messages << message('fehler', '»teacher_view« und »results« gibt es nur auf Stufe 2.', 'lernapp.json')
        end
        dir = clean_dir(m['dir'])
        if dir.nil?
            messages << message('fehler', '»dir« ist ein Ordner im Repository, relativ, ohne »..«.', 'lernapp.json')
            return result
        end
        result[:dir] = dir
        prefix = dir.empty? ? '' : "#{dir}/"
        served = entries.select { |e| e[:path].start_with?(prefix) }.map { |e| [e[:path][prefix.size..], e] }
                        .select { |rel, _| served?(rel) }
        if served.empty?
            messages << message('fehler', "Der Ordner »#{m['dir']}« ist leer oder fehlt.", 'lernapp.json')
            return result
        end
        entry = m['entry'].is_a?(String) ? m['entry'] : 'index.html'
        unless entry =~ /\A[^\/][^?#]*\.html\z/ && served.any? { |rel, _| rel == entry }
            messages << message('fehler', "Der Einstieg »#{entry}« fehlt im ausgelieferten Ordner (»entry«).", 'lernapp.json')
        end
        total = 0
        served.each do |rel, e|
            path = e[:path]
            if e[:mode] == '120000'
                messages << message('fehler', 'Symbolische Links sind nicht erlaubt.', path)
            elsif e[:mode] == '160000'
                messages << message('fehler', 'Submodule sind nicht erlaubt; lege die Dateien selbst ins Repository.', path)
            elsif ext(rel).empty?
                messages << message('fehler', 'Dateien ohne Endung sind nicht erlaubt (Lizenztexte gehören nach LICENSES/).', path)
            elsif !EXTENSIONS.include?(ext(rel))
                messages << message('fehler', "Dateityp ».#{ext(rel)}« ist nicht erlaubt.", path)
            elsif TEXT.include?(ext(rel)) && e[:size] > MAX_TEXT_BYTES
                messages << message('fehler', "Die Datei ist größer als 5 MB (#{(e[:size] / 1024.0 / 1024).round(1)} MB). Lege eingebettete Klänge, Schriften und Bilder als eigene Dateien ab und teile den Code auf.", path)
                total += e[:size]
            else
                total += e[:size]
            end
        end
        messages << message('fehler', "Der ausgelieferte Ordner ist größer als 200 MB (#{(total / 1024.0 / 1024).round(1)} MB).") if total > MAX_BYTES
        files = served.select { |_, e| e[:mode] !~ /\A(120000|160000)\z/ && EXTENSIONS.include?(ext(e[:path])) }
        files.each do |rel, e|
            next unless TEXT.include?(ext(rel)) && e[:size] <= MAX_TEXT_BYTES
            content = File.read(File.join(root, e[:path]), :encoding => 'UTF-8').scrub
            scan_foreign(rel, content).each { |line, text| messages << message('fehler', text, e[:path], line) }
            # runs of Base64 of 4 KB and more (no code has those)
            embedded = content.scan(/[A-Za-z0-9+\/]{4096,}/).sum(&:size)
            if embedded >= EMBEDDED_HINT
                messages << message('hinweis', "Die Datei enthält eingebettete Daten (#{(embedded / 1024.0).round} KB Base64). Lege Klänge, Schriften und Bilder als eigene Dateien ab.", e[:path])
            end
        end
        check_settings(m['settings'], served.to_h, prefix.empty? ? root : File.join(root, dir), messages)
        check_values(m, messages)
        result[:rows_digests] = check_rows(m, served.to_h, prefix.empty? ? root : File.join(root, dir), messages)
        unless served.any? { |rel, _| rel == '_lernapp/lernapp-1.js' }
            messages << message('hinweis', 'Die Kopie der Schnittstelle fehlt (_lernapp/lernapp-1.js); ohne sie läuft die App nur im Dashboard.', "#{prefix}_lernapp/lernapp-1.js")
        end
        check_licenses(root, entries.map { |e| e[:path] }, files.map { |_, e| e[:path] }, messages)
        result[:files] = files.map(&:first)
        if messages.size > MAX_MESSAGES
            rest = messages.size - MAX_MESSAGES
            messages.slice!(MAX_MESSAGES..)
            messages << message('fehler', "… und #{rest} weitere Meldungen.")
        end
        result
    end

    # »settings«: what the dashboard can't use is said here, not just left
    # out; an example picture is a served file, an image, small
    def self.check_settings(list, served, served_root, messages)
        return if list.nil?
        unless list.is_a?(Array)
            messages << message('fehler', '»settings« ist eine Liste.', 'lernapp.json')
            return
        end
        kept = LernAppManifest.settings(list).to_h { |s| [s['key'], s] }
        list.each do |s|
            name = s.is_a?(Hash) && s['key'].is_a?(String) ? "»#{s['key'][0, 40]}«" : 'Ein Eintrag'
            k = kept[s['key']] if s.is_a?(Hash)
            unless k
                messages << message('fehler', "#{name} in »settings« fehlt etwas: »key« (klein, a–z, 0–9, _), »label«, ein »type« (number, choice, text, lines, tasks), bei »choice« »options« mit »value« und »label«, bei »tasks« entweder »from« (eine JSON-Datei im ausgelieferten Ordner) oder »list« (je Aufgabe »key« und »label«).", 'lernapp.json')
                next
            end
            if s.key?('description') && !k['description']
                messages << message('fehler', "#{name}: »description« ist ein Text, höchstens #{LernAppManifest::DESCRIPTION_MAX} Zeichen, eine Zeile.", 'lernapp.json')
            end
            if s.key?('scope') && s['scope'] != 'teacher'
                messages << message('fehler', "#{name}: »scope« ist \"teacher\" (jede Lehrkraft wählt einmal für alle ihre Zuweisungen) oder fehlt (gewählt wird je Zuweisung).", 'lernapp.json')
            end
            if s.key?('choose') && ![true, false].include?(s['choose']) || s['choose'] == true && !k['choose']
                messages << message('fehler', "#{name}: »choose« ist true oder false und gehört zu einer Einstellung vom Typ »tasks« (die App hat eine eigene Seite zum Auswählen).", 'lernapp.json')
            end
            check_tasks(k, kept, served, served_root, messages) if k['type'] == 'tasks'
            next unless s['options'].is_a?(Array)
            s['options'].each do |o|
                next unless o.is_a?(Hash)
                ko = (k['options'] || []).find { |x| x['value'] == o['value'] }
                next unless ko
                if o.key?('description') && !ko['description']
                    messages << message('fehler', "#{name}, »#{ko['value']}«: »description« ist ein Text, höchstens #{LernAppManifest::DESCRIPTION_MAX} Zeichen, eine Zeile.", 'lernapp.json')
                end
                next unless o.key?('example')
                path = ko['example']
                e = served[path] if path
                if path.nil?
                    messages << message('fehler', "#{name}, »#{ko['value']}«: »example« ist der Pfad eines Bildes (png, jpg, webp, svg) im ausgelieferten Ordner, relativ zu ihm.", 'lernapp.json')
                elsif e.nil? || e[:mode] =~ /\A(120000|160000)\z/
                    messages << message('fehler', "Das Beispielbild »#{path}« fehlt im ausgelieferten Ordner.", 'lernapp.json')
                elsif e[:size] > LernAppManifest::EXAMPLE_MAX_BYTES
                    messages << message('fehler', "Das Beispielbild ist größer als #{LernAppManifest::EXAMPLE_MAX_BYTES / 1024} KB (#{(e[:size] / 1024.0).round} KB).", path)
                end
            end
        end
    end

    # a »tasks« setting: its file served and readable, »count_setting« a number
    def self.check_tasks(k, kept, served, served_root, messages)
        name = "»#{k['key']}«"
        if k['count_setting']
            count = kept[k['count_setting']]
            unless count && count['type'] == 'number' && count['scope'] != 'teacher'
                messages << message('fehler', "#{name}: »count_setting« ist der »key« einer Einstellung vom Typ »number«, die je Zuweisung gewählt wird.", 'lernapp.json')
            end
        end
        return unless k['from']
        e = served[k['from']]
        if e.nil? || e[:mode] =~ /\A(120000|160000)\z/
            messages << message('fehler', "Die Datei mit den Aufgaben »#{k['from']}« fehlt im ausgelieferten Ordner.", 'lernapp.json')
        elsif e[:size] > LernAppRows::MAX_BYTES
            messages << message('fehler', "Die Datei mit den Aufgaben ist größer als #{LernAppRows::MAX_BYTES / 1024 / 1024} MB.", k['from'])
        else
            rows, error = LernAppRows.parse(File.read(File.join(served_root, k['from']), :encoding => 'UTF-8').scrub)
            messages << message('fehler', "Die Datei mit den Aufgaben #{error || 'ist leer'}.", k['from']) if error || rows.empty?
        end
    end

    # »starts«, »teacher_view«, »results«: an entry the dashboard can't use
    # is said here, not just left out
    def self.check_values(m, messages)
        kept = LernAppManifest.public_part(m, 2)
        entry = ->(x, i, key) { x.is_a?(Hash) && x[key].is_a?(String) ? "»#{x[key][0, 40]}«" : "Eintrag #{i + 1}" }
        %w(starts teacher_view results).each do |part|
            list = m[part]
            next if list.nil?
            unless list.is_a?(Array)
                messages << message('fehler', "»#{part}« ist eine Liste.", 'lernapp.json')
                next
            end
            id = part == 'starts' ? 'id' : 'key'
            seen = {}
            list.each_with_index do |x, i|
                name = "#{entry.(x, i, id)} in »#{part}«"
                k = x.is_a?(Hash) ? kept[part].find { |y| y[id] == x[id] } : nil
                if k && seen[x[id]]
                    messages << message('fehler', "#{name} gibt es schon.", 'lernapp.json')
                elsif k.nil? && part == 'starts'
                    messages << message('fehler', "#{name} passt nicht: »id« (klein, a–z, 0–9, Bindestriche, höchstens 40 Zeichen) und »label« (eine Zeile, höchstens #{LernAppManifest::LABEL_MAX} Zeichen).", 'lernapp.json')
                elsif k.nil? && !(x.is_a?(Hash) && (x.key?('rows_from') || x.key?('rows_setting')))
                    # (with »rows_from«: check_rows says what is wrong)
                    messages << message('fehler', "#{name} passt nicht: »key« (klein, a–z, 0–9, _) und »label«; bei »type« \"grid\" auch »rows« und »values«, bei \"table\" »rows« und »columns«.", 'lernapp.json')
                elsif k
                    %w(rows values columns).each do |list_name|
                        next unless x[list_name].is_a?(Array) && k[list_name] && x[list_name].size != k[list_name].size
                        messages << message('fehler', "#{name}: In »#{list_name}« passt nicht jeder Eintrag: »key« (klein, a–z, 0–9, _, jeder nur einmal) und »label« (eine Zeile, höchstens #{LernAppManifest::LABEL_MAX} Zeichen).", 'lernapp.json')
                    end
                end
                seen[x[id]] = true if k
            end
        end
    end

    # grids and tables with their rows in a file (»rows_from«): the file
    # served, readable and small, »rows_setting« (only in »results«) a
    # »lines« setting; {key => digest of the rows} for the approval
    def self.check_rows(m, served, served_root, messages)
        digests = {}
        settings = LernAppManifest.settings(m['settings'])
        %w(teacher_view results).each do |part|
            next unless m[part].is_a?(Array)
            m[part].each do |v|
                next unless v.is_a?(Hash) && (v.key?('rows_from') || v.key?('rows_setting'))
                name = v['key'].is_a?(String) ? "»#{v['key'][0, 40]}«" : 'Ein Raster'
                if part == 'teacher_view' && (v.key?('rows_setting') || v.key?('count_setting'))
                    messages << message('fehler', "#{name}: »rows_setting« und »count_setting« gibt es nur in »results«; in »teacher_view« zählt jede Zeile der Datei.", 'lernapp.json')
                    next
                end
                if v.key?('rows')
                    messages << message('fehler', "#{name}: entweder »rows« oder »rows_from«, nicht beides.", 'lernapp.json')
                    next
                end
                unless !v.key?('rows_setting') || settings.any? { |s| s['key'] == v['rows_setting'] && %w(lines tasks).include?(s['type']) && s['scope'] != 'teacher' }
                    messages << message('fehler', "#{name}: »rows_setting« ist der »key« einer Einstellung vom Typ »tasks« oder »lines«, die je Zuweisung gewählt wird (ohne »scope«).", 'lernapp.json')
                    next
                end
                if v.key?('count_setting') && !v.key?('rows_setting')
                    messages << message('fehler', "#{name}: »count_setting« gibt es nur zusammen mit »rows_setting«.", 'lernapp.json')
                    next
                end
                if v.key?('count_setting') && settings.none? { |s| s['key'] == v['count_setting'] && s['type'] == 'number' && s['scope'] != 'teacher' }
                    messages << message('fehler', "#{name}: »count_setting« ist der »key« einer Einstellung vom Typ »number«, die je Zuweisung gewählt wird.", 'lernapp.json')
                    next
                end
                path = LernAppManifest.rows_file(v['rows_from'])
                e = served[path] if path
                if path.nil?
                    messages << message('fehler', "#{name}: »rows_from« ist der Pfad einer JSON-Datei im ausgelieferten Ordner, relativ zu ihm.", 'lernapp.json')
                    next
                elsif e.nil? || e[:mode] =~ /\A(120000|160000)\z/
                    messages << message('fehler', "Die Datei mit den Zeilen »#{path}« fehlt im ausgelieferten Ordner.", 'lernapp.json')
                    next
                elsif e[:size] > LernAppRows::MAX_BYTES
                    messages << message('fehler', "Die Datei mit den Zeilen ist größer als #{LernAppRows::MAX_BYTES / 1024 / 1024} MB.", path)
                    next
                end
                rows, error = LernAppRows.parse(File.read(File.join(served_root, path), :encoding => 'UTF-8').scrub)
                if error
                    messages << message('fehler', "Die Datei mit den Zeilen #{error}.", path)
                elsif rows.empty?
                    messages << message('fehler', 'Die Datei mit den Zeilen ist leer.', path)
                elsif v['key'].is_a?(String)
                    digests[digest_key(part, v['key'])] = LernAppRows.digest(rows)
                    parsed = LernAppManifest.public_part(m, 2)[part].any? { |d| d['key'] == v['key'] }
                    messages << message('fehler', "#{name} in »#{part}« passt nicht: »key« (klein, a–z, 0–9, _), »label«, »type« \"grid\" mit »values« oder \"table\" mit »columns«.", 'lernapp.json') unless parsed
                end
            end
        end
        digests
    end

    # the same key may be in both parts
    def self.digest_key(part, key)
        part == 'results' ? key : "#{part}/#{key}"
    end

    def self.ok?(messages)
        messages.none? { |x| x['art'] == 'fehler' }
    end

    # what the review approves: stage, capabilities, purpose and what
    # teachers see
    # rows_digests: of grids and tables with rows from a file (check_rows) – a new
    # row or label in the file is a change of what teachers see
    def self.approval_values(manifest, rows_digests = {})
        m = manifest.is_a?(Hash) ? manifest : {}
        values = LernAppManifest.public_part(m, m['level'])
        shown = lambda do |part|
            values[part].map { |d| d['rows_from'] ? d.merge('rows_digest' => (rows_digests || {})[digest_key(part, d['key'])]) : d }
        end
        {
            'level' => m['level'],
            'capabilities' => (m['capabilities'].is_a?(Array) ? m['capabilities'] : []).sort,
            'purpose' => m['level'].to_i >= 1 && m['purpose'].is_a?(String) ? m['purpose'].strip : nil,
            'teacher_view' => shown.('teacher_view'),
            'results' => shown.('results'),
            # what the dashboard shows (not part of the approval)
            'title' => m['title'].is_a?(String) ? m['title'].strip[0, LernAppRules::TITLE_MAX] : nil,
            'subject' => m['subject'].is_a?(String) && !m['subject'].strip.empty? ? m['subject'].strip[0, 100] : nil,
        }
    end

    # why a version needs the review again: [text]
    def self.approval_reasons(values, approved)
        return ['Erste Version der App.'] if approved.nil?
        reasons = []
        if values['level'] != approved['level']
            reasons << "Die Stufe ändert sich (#{approved['level']} → #{values['level']})."
        end
        if values['capabilities'] != (approved['capabilities'] || []).sort
            words = ->(list) { list.empty? ? 'keine' : LernAppRules.capabilities_label(list) }
            reasons << "Die Berechtigungen ändern sich (#{words.(approved['capabilities'] || [])} → #{words.(values['capabilities'])})."
        end
        reasons << 'Der Zweck (»purpose«) ändert sich.' if values['purpose'].to_s != approved['purpose'].to_s
        if values['teacher_view'] != approved['teacher_view'] || values['results'] != approved['results']
            reasons << 'Was Lehrkräfte sehen (»teacher_view«, »results«), ändert sich.'
        end
        reasons
    end
end

# permissions.map for the app hosts' nginx (config.rb): one line per app
# whose live version may use a device, with the whole policy.
module LernAppPermissions
    # (no »bluetooth«: Chrome doesn't know it in Permissions-Policy and warns)
    FEATURES = %w(camera microphone midi geolocation usb serial hid payment).freeze

    def self.path
        File.join(LernAppHosts.dir, 'permissions.map')
    end

    def self.policy(capabilities)
        FEATURES.map { |f| capabilities.include?(f) ? "#{f}=(self)" : "#{f}=()" }.join(', ')
    end

    # rows: [[host, capabilities]] – host: an app's id (its live version) or
    # test-<id> (its test address)
    def self.write(rows)
        lines = rows.select { |id, _| id.to_s =~ /\A[a-z0-9-]{1,45}\z/ }.sort.map do |id, caps|
            caps = (caps || []) & LernAppRules::CAPABILITIES.keys
            "#{id} \"#{policy(caps)}\";\n"
        end
        FileUtils.mkdir_p(File.dirname(path))
        tmp = "#{path}.#{SecureRandom.hex(4)}.tmp"
        File.write(tmp, lines.join)
        File.rename(tmp, path)
    end
end

# The checked versions on disk and the link the app's address serves.
module LernAppStore
    def self.dir
        LernAppHosts.dir
    end

    def self.check_id!(id)
        raise ArgumentError, 'bad Lern-App id' unless id.to_s =~ /\A[a-z0-9-]{1,40}\z/
    end

    def self.check_commit!(commit)
        raise ArgumentError, 'bad commit' unless commit.to_s =~ /\A[0-9a-f]{40}\z/
    end

    def self.versions_dir(id)
        check_id!(id)
        File.join(dir, 'versions', id)
    end

    def self.path(id, commit)
        check_commit!(commit)
        File.join(versions_dir(id), commit)
    end

    def self.manifest_path(id, commit)
        "#{path(id, commit)}.lernapp.json"
    end

    def self.live_path(id)
        check_id!(id)
        File.join(dir, 'live', id)
    end

    # something is live under the app's address (a published version)
    def self.published?(id)
        File.exist?(live_path(id))
    end

    def self.present?(id, commit)
        File.directory?(path(id, commit)) && File.exist?(manifest_path(id, commit))
    end

    # keeps the served files of a checked commit (from the exported root):
    # files relative to the served folder
    def self.install(id, commit, root, served_dir, files)
        return if present?(id, commit)
        target = path(id, commit)
        tmp = "#{versions_dir(id)}/.tmp-#{commit}-#{SecureRandom.hex(4)}"
        FileUtils.mkdir_p(tmp)
        source = served_dir.empty? ? root : File.join(root, served_dir)
        files.each do |rel|
            FileUtils.mkdir_p(File.join(tmp, File.dirname(rel)))
            FileUtils.cp(File.join(source, rel), File.join(tmp, rel))
        end
        FileUtils.cp(File.join(root, 'lernapp.json'), "#{tmp}.lernapp.json")
        FileUtils.rm_rf(target)
        File.rename("#{tmp}.lernapp.json", manifest_path(id, commit))
        File.rename(tmp, target)
    ensure
        FileUtils.rm_rf(tmp) if tmp && File.exist?(tmp)
        File.delete("#{tmp}.lernapp.json") if tmp && File.exist?("#{tmp}.lernapp.json")
    end

    # what the address serves from now on, in one step
    def self.publish(id, commit)
        raise 'version missing' unless present?(id, commit)
        live = live_path(id)
        FileUtils.mkdir_p(File.dirname(live))
        tmp = "#{File.dirname(live)}/.#{id}-#{SecureRandom.hex(4)}"
        File.symlink("../versions/#{id}/#{commit}", tmp)
        # an older, hand-made folder goes first
        FileUtils.rm_rf(live) if File.directory?(live) && !File.symlink?(live)
        File.rename(tmp, live)
    ensure
        File.delete(tmp) if tmp && File.symlink?(tmp)
    end

    # the commit the address serves, or nil (none, or a hand-made folder)
    def self.live_commit(id)
        live = live_path(id)
        return nil unless File.symlink?(live)
        commit = File.basename(File.readlink(live))
        commit =~ /\A[0-9a-f]{40}\z/ ? commit : nil
    end

    # the lernapp.json the address serves
    def self.live_manifest_path(id)
        commit = live_commit(id)
        commit ? manifest_path(id, commit) : File.join(live_path(id), 'lernapp.json')
    end

    # versions no longer needed
    def self.prune(id, keep)
        Dir.glob(File.join(versions_dir(id), '*')).each do |p|
            commit = File.basename(p).sub(/\.lernapp\.json\z/, '')
            next unless commit =~ /\A[0-9a-f]{40}\z/
            FileUtils.rm_rf(p) unless keep.include?(commit)
        end
    end

    def self.remove(id)
        FileUtils.rm_rf(versions_dir(id))
        FileUtils.rm_rf(live_path(id))
        FileUtils.rm_rf(LernAppGit.mirror(id))
    end
end
