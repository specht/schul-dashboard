# Lern-Apps (doc/Lern-Apps.md): the rules for a registration that need no
# database – the app's id (also the name of its address, <id>.<app domain>),
# the repository's address, tiers, capabilities and the subject list. Used by
# include/lernapps.rb and tested on their own (test/unit/lernapp_rules_test.rb).
require 'date'
require 'fileutils'
require 'json'
require 'uri'

module LernAppRules
    ID_MIN = 3
    ID_MAX = 40

    # names an app can't have: the infrastructure's own host names and words
    # that could be mistaken for the dashboard or the school (one list, also
    # for the check while typing)
    RESERVED_IDS = %w(
        www www1 www2 api apis mail mails email smtp imap pop pop3 mx webmail autoconfig autodiscover
        ns ns1 ns2 dns ftp sftp ssh vpn proxy gateway router git
        dashboard admin administrator administration root system sysadmin
        app apps lernapp lernapps static assets cdn media files file img images upload uploads download downloads
        test tests testing dev development staging stage beta demo preview vorschau
        status health ping metrics monitor monitoring logs
        auth oauth sso login logout signin signup register account accounts konto anmelden anmeldung
        cloud nextcloud jitsi meet bib bibliothek website web portal intranet schule school
        support hilfe help info docs doc wiki localhost acme
    ).freeze

    # the repository: public, on one of these hosts
    REPO_HOSTS = %w(codeberg.org github.com gitlab.com).freeze
    REPO_MAX = 300

    # doc/Lern-Apps.md, »Die drei Stufen«
    LEVELS = {
        0 => { :name => 'Nur auf dem Gerät', :hint => 'Die App speichert nichts im Dashboard. Was sie sich merkt, etwa Einstellungen oder Punkte, bleibt im Browser des Geräts und fehlt auf einem anderen Gerät. Angemeldet wird wie bei jeder App über das Dashboard, aber die App erfährt nicht, wer sie benutzt.' },
        1 => { :name => 'Lernstand im Dashboard', :hint => 'Die App speichert den Lernstand der Schüler:in im Dashboard, zum Beispiel welche Aufgaben schon sitzen. So geht es auf jedem Gerät dort weiter, wo sie aufgehört hat. Den Lernstand sieht nur die Schüler:in selbst; sie kann ihn jederzeit löschen, mit dem Schuljahr wird er gelöscht. Dafür meldet sie sich über das Dashboard an.' },
        2 => { :name => 'Lernstand und Zahlen für die Lehrkraft', :hint => 'Wie Stufe 1. Dazu sieht die Lehrkraft, die die App zugewiesen hat, je Schüler:in höchstens 5 Zahlen je Woche oder je Aufgabe, zum Beispiel Übungszeit oder gelöste Aufgaben. Welche Zahlen das sind, steht an der App.' },
    }.freeze

    CAPABILITIES = {
        'microphone' => 'Mikrofon',
        'camera' => 'Kamera',
        'midi' => 'MIDI',
    }.freeze

    STATUSES = %w(angemeldet zurückgegeben aktiv).freeze

    TITLE_MAX = 60
    PURPOSE_MAX = 300
    NOTE_MAX = 2000
    REVIEW_NOTE_MAX = 2000

    # nil if the id is fine, else what is wrong (German, for the form)
    def self.id_error(id)
        id = id.to_s
        return 'Bitte gib eine Adresse ein.' if id.empty?
        return "Die Adresse braucht mindestens #{ID_MIN} Zeichen." if id.size < ID_MIN
        return "Die Adresse hat höchstens #{ID_MAX} Zeichen." if id.size > ID_MAX
        return 'Erlaubt sind nur Kleinbuchstaben ohne Umlaute, Ziffern und Bindestriche.' unless id =~ /\A[a-z0-9-]+\z/
        return 'Die Adresse beginnt und endet mit einem Buchstaben oder einer Ziffer.' if id.start_with?('-') || id.end_with?('-')
        return 'Zwei Bindestriche hintereinander gehen nicht.' if id.include?('--')
        return 'Diese Adresse ist für die Technik reserviert. Bitte wähle eine andere.' if RESERVED_IDS.include?(id)
        # test-<id> is the test address of every app (LernAppOrigin.test_of)
        return 'Adressen, die mit »test-« beginnen, sind für den Testmodus reserviert. Bitte wähle eine andere.' if id.start_with?(LernAppOrigin::TEST_PREFIX)
        nil
    end

    # [normalised address, nil] or [nil, what is wrong]: https only, one of
    # REPO_HOSTS, the path /<owner>/<repo> (GitLab: also subgroups); without
    # a trailing slash or .git
    def self.normalize_repo(url)
        s = url.to_s.strip
        return [nil, 'Bitte gib die Adresse des Repositorys ein.'] if s.empty?
        return [nil, 'Die Adresse des Repositorys ist zu lang.'] if s.size > REPO_MAX
        s = s.sub(/\/+\z/, '').sub(/\.git\z/i, '').sub(/\/+\z/, '')
        m = s.match(%r{\Ahttps://([^/?#]+)(/[^?#]*)?\z}i)
        return [nil, 'Die Adresse des Repositorys beginnt mit https://.'] unless m
        host = m[1].downcase
        unless REPO_HOSTS.include?(host)
            return [nil, 'Das Repository muss bei Codeberg, GitHub oder GitLab liegen (codeberg.org, github.com, gitlab.com).']
        end
        parts = (m[2] || '').split('/', -1).drop(1)
        valid = parts.all? { |p| p =~ /\A[A-Za-z0-9_.-]+\z/ && p !~ /\A[.-]/ }
        count_ok = host == 'gitlab.com' ? parts.size >= 2 : parts.size == 2
        unless valid && count_ok
            return [nil, 'Gib die Adresse des Repositorys selbst an, etwa https://codeberg.org/name/meine-app.']
        end
        ["https://#{host}/#{parts.join('/')}", nil]
    end

    # the dashboard's subject names (@@faecher.values: »Chemie LK«, »Chemie
    # GK«, »Schulleitung« …) as a list to choose from: one entry per subject,
    # without LK/GK and without what is no subject
    NOT_SUBJECTS = /leitung|bereitschaft|aufsicht|vertretung|\Ateam\b/i

    def self.subject_names(names)
        names.map { |n| n.to_s.strip.sub(/\s+(LK|GK)\z/, '') }
            .reject { |n| n.empty? || n =~ NOT_SUBJECTS }
            .uniq
            .sort_by { |n| sort_key(n) }
    end

    # alphabetical order with umlauts where they belong
    def self.sort_key(text)
        text.to_s.downcase.tr('äöüß', 'aous')
    end

    def self.capabilities_label(list)
        list = (list || []).map { |c| CAPABILITIES[c] }.compact
        list.empty? ? 'keine' : list.join(', ')
    end

    def self.level_label(level)
        info = LEVELS[level.to_i]
        info ? "Stufe #{level.to_i}: #{info[:name]}" : "Stufe #{level}"
    end
end

# The read-only deploy key of an app whose repository is private: one ed25519
# key pair per app, made with ssh-keygen (openssh-client is in the ruby
# image). The private key stays on the server, outside the database and the
# repository (BASE_DIR/<id>, mode 0600, OpenSSH format); the teacher enters
# the public key in the repository as a deploy key without write access.
module LernAppKeys
    @base_dir = '/internal/lernapps/keys'
    class << self
        # tests point this at a temporary directory
        attr_accessor :base_dir
    end

    def self.path(id)
        raise ArgumentError, 'bad Lern-App id' unless id.to_s =~ /\A[a-z0-9-]{1,40}\z/
        File.join(base_dir, id)
    end

    def self.public_key(id)
        p = "#{path(id)}.pub"
        File.exist?(p) ? File.read(p).strip : nil
    end

    # the public key (»ssh-ed25519 AAAA… comment«); a key pair is made if
    # there is none yet
    def self.ensure(id, comment)
        p = path(id)
        existing = public_key(id)
        return existing if existing && File.exist?(p)
        FileUtils.mkdir_p(base_dir, :mode => 0o700)
        remove(id)
        ok = system('ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-C', comment.to_s, '-f', p,
                    :in => File::NULL, :out => File::NULL, :err => File::NULL)
        raise 'ssh-keygen failed' unless ok && File.exist?(p) && File.exist?("#{p}.pub")
        File.chmod(0o600, p)
        public_key(id)
    end

    def self.remove(id)
        p = path(id)
        [p, "#{p}.pub"].each { |f| File.delete(f) if File.exist?(f) }
    end
end

# The hosts of the enabled apps: the dashboard writes their ids into
# DIR/hosts.txt (one per line, sorted) whenever the set of active apps
# changes; lernapps_hosts.rb on the host reads it, sets up each address and
# writes DIR/hosts-status.json ({id => {state: ok | fehler, message,
# checked_at}}), which the review page shows.
module LernAppHosts
    PREVIEW = 'vorschau'
    @dir = '/internal/lernapps'
    class << self
        # tests point this at a temporary directory
        attr_accessor :dir
    end

    def self.list_path
        File.join(dir, 'hosts.txt')
    end

    def self.status_path
        File.join(dir, 'hosts-status.json')
    end

    # apps: [{:id, :status}] – the active ones go into the list, and the
    # test address test-<id> of every registered one; written to a
    # temporary file first and renamed, so the host script never reads half
    # a list
    def self.write(apps)
        valid = apps.select { |a| LernAppRules.id_error(a[:id].to_s).nil? }
        ids = valid.select { |a| a[:status] == 'aktiv' }.map { |a| a[:id].to_s }
        ids += valid.map { |a| "#{LernAppOrigin::TEST_PREFIX}#{a[:id]}" }
        # the previews of all versions (a reserved name, never an app's)
        ids = ([PREVIEW] + ids).uniq.sort
        FileUtils.mkdir_p(dir)
        tmp = "#{list_path}.#{Process.pid}.#{Thread.current.object_id}.tmp"
        File.open(tmp, 'w') { |f| f.write(ids.map { |id| "#{id}\n" }.join) }
        File.rename(tmp, list_path)
        ids
    ensure
        File.delete(tmp) if tmp && File.exist?(tmp)
    end

    # {id => {'state', 'message'}}; a missing or broken file is no status
    def self.read_status
        data = JSON.parse(File.read(status_path))
        return {} unless data.is_a?(Hash)
        data.select { |id, s| id.is_a?(String) && s.is_a?(Hash) && %w(ok fehler).include?(s['state']) }
    rescue StandardError
        {}
    end
end

# Who a teacher may give an app to (doc/Lern-Apps.md, »Apps freischalten«)
# and whom an assignment reaches. Assignments name a course, a class or
# students; who that is, is worked out when it is read, so changes of
# courses and classes count at once.
module LernAppTargets
    KINDS = %w(course class students).freeze
    NOTE_MAX = 200
    STUDENTS_MAX = 200

    # what the teacher with this shorthand may choose from:
    # {:courses => [lesson_key], :klassen => [klasse], :students => [email]}
    #   d: :lessons_for_shorthand, :lesson_keys, :schueler_for_lesson,
    #      :klassen_for_shorthand, :klassenleiter, :klassen_order
    def self.allowed(shorthand, d)
        courses = (d[:lessons_for_shorthand][shorthand] || []).select do |key|
            d[:lesson_keys][key] && !(d[:schueler_for_lesson][key] || []).empty?
        end
        led = d[:klassenleiter].select { |_klasse, shorthands| (shorthands || []).include?(shorthand) }.keys
        # as in the class directory: in the upper school (11, 12) the course
        # is the group, the whole year only for those who lead it
        taught = (d[:klassen_for_shorthand][shorthand] || []).to_a.reject { |k| k.to_s.to_i >= 11 }
        klassen = (taught + led).uniq
        klassen = klassen.select { |k| d[:klassen_order].include?(k) }.sort_by { |k| d[:klassen_order].index(k) }
        students = courses.flat_map { |key| d[:schueler_for_lesson][key] || [] }.uniq
        {:courses => courses, :klassen => klassen, :students => students}
    end

    # does the assignment reach this student (their class, their courses)?
    def self.applies?(assignment, email, klasse, lesson_keys)
        case assignment[:kind]
        when 'course' then lesson_keys.include?(assignment[:lesson_key])
        when 'class' then !klasse.nil? && klasse == assignment[:klasse]
        when 'students' then (assignment[:emails] || []).include?(email)
        else false
        end
    end

    # the students an assignment reaches (their emails)
    #   d: :schueler_for_lesson, :schueler_for_klasse
    def self.reached(assignment, d)
        list = case assignment[:kind]
               when 'course' then d[:schueler_for_lesson][assignment[:lesson_key]]
               when 'class' then d[:schueler_for_klasse][assignment[:klasse]]
               when 'students' then assignment[:emails]
               end
        (list || []).to_a.uniq
    end

    # a due date is past once its day is over
    def self.current?(assignment, today)
        assignment[:due].nil? || assignment[:due].to_s.empty? || assignment[:due].to_s >= today
    end

    # one entry per app, when several assignments reach the same student
    # (course and class, two teachers): a current one before a past one, one
    # with a due date (the nearest) before one without, otherwise the order
    # given
    def self.one_per_app(items, today)
        items.each_with_index.sort_by do |x, i|
            [current?(x, today) ? 0 : 1, x[:due].to_s.empty? ? 1 : 0, x[:due].to_s, i]
        end.map(&:first).uniq { |x| x[:app_id] }
    end

    # the start page: what the teacher put there (»Auf der Startseite
    # zeigen«), until the due date if there is one; assignments from before
    # the choice (start_page nil) are there when they have a due date
    def self.start_page?(assignment)
        return assignment[:start_page] == true unless assignment[:start_page].nil?
        !assignment[:due].to_s.empty?
    end

    def self.on_start_page?(assignment, today)
        start_page?(assignment) && current?(assignment, today)
    end

    # nil or the problem with a due date ('' = none; else YYYY-MM-DD, not
    # before today)
    def self.due_error(due, today)
        return nil if due.nil? || due.empty?
        return 'Das Datum ist ungültig.' unless due =~ /\A\d{4}-\d{2}-\d{2}\z/ && (Date.parse(due) rescue nil)
        return 'Das Datum liegt in der Vergangenheit.' if due < today
        nil
    end

    def self.note_error(note)
        return "Die Notiz hat höchstens #{NOTE_MAX} Zeichen." if note.size > NOTE_MAX
        return 'Die Notiz passt in eine Zeile.' if note =~ /[[:cntrl:]]/
        nil
    end
end

# The address of an app: <id>.<app domain>, with the scheme and port of the
# dashboard's own address (https in production; the test stack serves the
# apps at http://<id>.apps.localhost:8125).
module LernAppOrigin
    ID = /[a-z0-9](?:[a-z0-9-]{1,38})[a-z0-9]/
    # the test address of an app: test-<id>.<domain>, where its owner tries
    # a checked version with the dashboard's login and test data only
    TEST_PREFIX = 'test-'

    def self.of(id, domain, web_root)
        uri = URI.parse(web_root)
        port = uri.port && uri.port != uri.default_port ? ":#{uri.port}" : ''
        "#{uri.scheme}://#{id}.#{domain}#{port}"
    end

    def self.test_of(id, domain, web_root)
        of("#{TEST_PREFIX}#{id}", domain, web_root)
    end

    # the id of an app from a browser's Origin header, or nil (for a test
    # address: test-<id>, which is never an app's id)
    def self.id_from(origin, domain, web_root)
        return nil unless origin.is_a?(String)
        pattern = Regexp.escape(of('ID', domain, web_root)).sub('ID', "(#{ID.source})")
        m = origin.match(/\A#{pattern}\z/)
        m ? m[1] : nil
    end

    # where the login sends the browser back to: a path on the app's own
    # address (with its query, without a fragment), else its start
    def self.return_path(path)
        path = path.to_s.split('#', 2).first.to_s
        return '/' unless path.start_with?('/') && !path.start_with?('//', '/\\')
        return '/' if path.size > 2000 || path =~ /[[:cntrl:][:space:]]/
        path
    end
end

# Which app an address of the app hosts belongs to (the login check of the
# app hosts, include/lernapp_zugang.rb): <id>.<domain> (live), test-<id>.<domain>
# (the test address) or vorschau.<domain>/<id>/<commit>/ (the preview);
# {:art, :app} or nil
module LernAppZugang
    ARTEN = %w(live test vorschau).freeze

    def self.where(host, path, domain)
        return nil unless host.is_a?(String) && domain.is_a?(String)
        host = host.downcase.sub(/:\d+\z/, '')
        suffix = ".#{domain}"
        return nil unless host.end_with?(suffix)
        sub = host[0, host.size - suffix.size]
        return nil unless sub =~ /\A#{LernAppOrigin::ID.source}\z/
        if sub == 'vorschau'
            id = path.to_s[/\A\/(#{LernAppOrigin::ID.source})\//, 1]
            id ? {:art => 'vorschau', :app => id} : nil
        elsif sub.start_with?(LernAppOrigin::TEST_PREFIX)
            id = sub[LernAppOrigin::TEST_PREFIX.size..]
            id =~ /\A#{LernAppOrigin::ID.source}\z/ ? {:art => 'test', :app => id} : nil
        else
            {:art => 'live', :app => sub}
        end
    end

    # the token's kind: a test token, a preview token or one for the app
    def self.art_of(token_node)
        return 'test' if token_node[:test] == true
        return 'vorschau' if token_node[:vorschau] == true
        'live'
    end
end

# What the script lernapp-1.js needs from an app's lernapp.json (doc/Lern-Apps.md,
# »lernapp.json«): the starts, the teacher's settings and the values teachers
# see. Read from the app's folder, checked, and passed on in /_lernapp/app.json;
# anything not understood is left out.
module LernAppManifest
    MAX_BYTES = 64 * 1024
    KEY = /\A[a-z][a-z0-9_]{0,39}\z/
    START = /\A[a-z0-9](?:[a-z0-9-]{0,38}[a-z0-9])?\z/
    LABEL_MAX = 100
    VALUES_MAX = 5
    STARTS_MAX = 40
    SETTINGS_MAX = 20
    GRID_ROWS_MAX = 40
    GRID_VALUES_MAX = 4
    SETTING_TYPES = %w(number choice text lines).freeze

    # the parsed file or nil (missing, too big, not an object)
    def self.read(path)
        return nil unless File.file?(path) && File.size(path) <= MAX_BYTES
        data = JSON.parse(File.read(path))
        data.is_a?(Hash) ? data : nil
    rescue StandardError
        nil
    end

    def self.label(x)
        x.is_a?(String) && !x.strip.empty? && x.size <= LABEL_MAX && x !~ /[[:cntrl:]]/ ? x.strip : nil
    end

    def self.keyed(list, pattern, max)
        return [] unless list.is_a?(Array)
        seen = {}
        list.select do |x|
            ok = x.is_a?(Hash) && x['key'].is_a?(String) && x['key'] =~ pattern && !seen[x['key']]
            seen[x['key']] = true if ok
            ok
        end.first(max)
    end

    def self.starts(list)
        return [] unless list.is_a?(Array)
        list.select { |s| s.is_a?(Hash) && s['id'].is_a?(String) && s['id'] =~ START && label(s['label']) }
            .uniq { |s| s['id'] }.first(STARTS_MAX).map { |s| {'id' => s['id'], 'label' => label(s['label'])} }
    end

    def self.number(x)
        x.is_a?(Numeric) && x.finite? ? x : nil
    end

    def self.settings(list)
        keyed(list, KEY, SETTINGS_MAX).map do |s|
            next nil unless SETTING_TYPES.include?(s['type']) && label(s['label'])
            out = {'key' => s['key'], 'label' => label(s['label']), 'type' => s['type']}
            case s['type']
            when 'number'
                out['min'] = number(s['min'])
                out['max'] = number(s['max'])
                out['default'] = number(s['default'])
            when 'choice'
                options = (s['options'].is_a?(Array) ? s['options'] : []).select do |o|
                    o.is_a?(Hash) && o['value'].is_a?(String) && o['value'].size <= LABEL_MAX && label(o['label'])
                end.first(SETTINGS_MAX).map { |o| {'value' => o['value'], 'label' => label(o['label'])} }
                next nil if options.empty?
                out['options'] = options
                out['default'] = options.any? { |o| o['value'] == s['default'] } ? s['default'] : options.first['value']
            when 'text'
                out['max_length'] = number(s['max_length'])
                out['default'] = s['default'].is_a?(String) ? s['default'] : ''
            when 'lines'
                out['max_items'] = number(s['max_items'])
                out['max_length'] = number(s['max_length'])
                out['default'] = s['default'].is_a?(Array) ? s['default'].select { |x| x.is_a?(String) } : []
            end
            out.compact
        end.compact
    end

    def self.values(list)
        keyed(list, KEY, VALUES_MAX).map do |v|
            next nil unless label(v['label'])
            out = {'key' => v['key'], 'label' => label(v['label'])}
            out['class_total'] = true if v['class_total'] == true
            if v['type'] == 'grid'
                rows = keyed(v['rows'], KEY, GRID_ROWS_MAX).select { |r| label(r['label']) }
                values = keyed(v['values'], KEY, GRID_VALUES_MAX).select { |r| label(r['label']) }
                next nil if rows.empty? || values.empty?
                out['type'] = 'grid'
                out['rows'] = rows.map { |r| {'key' => r['key'], 'label' => label(r['label'])} }
                out['values'] = values.map { |r| {'key' => r['key'], 'label' => label(r['label'])} }
            end
            out
        end.compact
    end

    # the part for /_lernapp/app.json; values only at level 2
    # »feedback«: reports to the app's teacher (LernApp.feedback()) with the
    # sender's name (default: everyone is logged in, the form says so) or,
    # if the teacher wants it, without
    FEEDBACK = %w(mit_namen anonym).freeze

    def self.feedback(x)
        FEEDBACK.include?(x) ? x : 'mit_namen'
    end

    def self.public_part(m, level)
        m = {} unless m.is_a?(Hash)
        {
            'feedback' => feedback(m['feedback']),
            'starts' => starts(m['starts']),
            'settings' => settings(m['settings']),
            'teacher_view' => level == 2 ? values(m['teacher_view']) : [],
            'results' => level == 2 ? values(m['results']) : [],
        }
    end
end

# What a level 2 app tells teachers (doc/Lern-Apps.md, »Was die Lehrkraft
# sieht«): report() each week, result() each assignment. Only declared keys,
# numbers or grids with declared rows and values – the same checks as in
# lernapp-1.js, made again on the server.
module LernAppReports
    CLASS_TOTAL_MIN = 5
    NUMBER_MAX = 1_000_000_000

    # nil if the values fit the declaration (LernAppManifest.values), else
    # what is wrong; extra: keys checked elsewhere (erledigt)
    def self.error(values, declared, extra = [])
        return 'erwartet ein Objekt' unless values.is_a?(Hash)
        by_key = declared.to_h { |d| [d['key'], d] }
        keys = values.keys.map(&:to_s) - extra
        return "höchstens #{LernAppManifest::VALUES_MAX} Werte" if keys.size > LernAppManifest::VALUES_MAX
        keys.each do |key|
            d = by_key[key]
            return "»#{key}« ist nicht deklariert" unless d
            v = values[key] || values[key.to_sym]
            if d['type'] == 'grid'
                return "»#{key}« ist ein Raster" unless v.is_a?(Hash)
                rows = d['rows'].map { |r| r['key'] }
                allowed = d['values'].map { |r| r['key'] }
                v.each do |row, value|
                    return "Raster »#{key}«: unbekannte Zeile »#{row}«" unless rows.include?(row.to_s)
                    return "Raster »#{key}«: unbekannter Wert in »#{row}«" unless allowed.include?(value)
                end
            else
                return "»#{key}« ist keine Zahl" unless v.is_a?(Numeric) && v.finite? && v.abs <= NUMBER_MAX
            end
        end
        nil
    end

    # only the declared keys, as given (after error() said nil)
    def self.clean(values, declared)
        keys = declared.map { |d| d['key'] }
        values.to_h { |k, v| [k.to_s, v] }.select { |k, _| keys.include?(k) }
    end

    # the ISO week of a date, »2026-W51«
    def self.week(date)
        date.strftime('%G-W%V')
    end

    # the weeks from the one of `from` to the one of `to`, newest first
    def self.weeks(from, to, max)
        out = []
        day = to - to.cwday + 1
        first = from - from.cwday + 1
        while day >= first && out.size < max
            out << week(day)
            day -= 7
        end
        out
    end

    # the sums of the numbers declared with class_total over everyone's
    # values (a list of hashes); grids don't add up
    def self.class_totals(declared, values_list)
        declared.select { |d| d['class_total'] && d['type'] != 'grid' }.to_h do |d|
            sum = values_list.sum { |v| x = v[d['key']]; x.is_a?(Numeric) ? x : 0 }
            [d['key'], sum]
        end
    end
end
