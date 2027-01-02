# Lern-Apps (doc/Lern-Apps.md): the rules for a registration that need no
# database – the app's id (also the name of its address, <id>.<app domain>),
# the repository's address, tiers, capabilities and the subject list. Used by
# include/lernapps.rb and tested on their own (test/unit/lernapp_rules_test.rb).
require 'date'
require 'digest'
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
        2 => { :name => 'Lernstand und Zahlen für die Lehrkraft', :hint => 'Wie Stufe 1. Dazu sieht die Lehrkraft, die die App zugewiesen hat, was die App je Schüler:in zusammenzählt, zum Beispiel Übungszeit, gelöste Aufgaben, welche Themen schon klappen und welche Fehler noch oft vorkommen. Einzelne Antworten sieht sie nicht. Was genau sie sieht, steht an der App, und die Schüler:in sieht ihre Zeile genauso.' },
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

    # the next days on which a course has a lesson, after today (»Bis wann?«
    # offers them): timetables {start date => {lesson_key => {:stunden =>
    # {weekday from 0 => …}}}}, start_dates {date => start date}
    def self.lesson_days(lesson_key, timetables, start_dates, holidays, today, limit, days = 42)
        (1..days).lazy.map { |i| today + i }.select do |d|
            ds = d.strftime('%Y-%m-%d')
            next false if holidays.include?(ds)
            lesson = ((timetables || {})[(start_dates || {})[ds]] || {})[lesson_key]
            lesson && !(lesson[:stunden] || {})[d.cwday - 1].to_h.empty?
        end.first(limit).map { |d| d.strftime('%Y-%m-%d') }
    end

    # the start page (»Zu erledigen«): what the teacher put there (»Auf der
    # Startseite zeigen«) without a date. With a date it is homework
    # (homework?) and stands there, whatever was chosen
    def self.start_page?(assignment)
        return assignment[:start_page] == true unless assignment[:start_page].nil?
        !assignment[:due].to_s.empty?
    end

    def self.on_start_page?(assignment)
        start_page?(assignment) && !homework?(assignment)
    end

    # an assignment with a date is homework for that day
    def self.homework?(assignment)
        !assignment[:due].to_s.empty?
    end

    # an undated assignment to a whole group: the app is switched on for it
    def self.switch?(assignment)
        %w(course class).include?(assignment[:kind]) && !homework?(assignment)
    end

    # the student's own mark counts; without one, what the app reported
    def self.done?(mark, reported)
        mark.nil? ? reported == true : mark == true
    end

    # the course of the upper school an app gets to know (ready()): 'LK',
    # 'GK' or nil. lessons: [[subject name, LK?, GK?]] of the student
    def self.course_kind(subject, lessons)
        name = subject.to_s.strip.downcase
        return nil if name.empty?
        kinds = lessons.select { |fach, _, _| fach.to_s.sub(/\s+(LK|GK)\z/, '').strip.downcase == name }
        return 'LK' if kinds.any? { |_, lk, _| lk }
        kinds.any? { |_, _, gk| gk } ? 'GK' : nil
    end

    # the year of a class (5–12), or nil
    def self.grade(klasse)
        n = klasse.to_s[/\A\d+/].to_i
        n.between?(5, 13) ? n : nil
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
    SETTINGS_MAX = 20
    SETTING_TYPES = %w(number choice text lines tasks).freeze
    DESCRIPTION_MAX = 300
    EXAMPLE_TYPES = %w(png jpg jpeg webp svg).freeze
    EXAMPLE = /\A[A-Za-z0-9_-][A-Za-z0-9_.-]*(?:\/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*\.(?:png|jpe?g|webp|svg)\z/
    EXAMPLE_MAX_BYTES = 200 * 1024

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

    def self.keyed(list, pattern, max = nil)
        return [] unless list.is_a?(Array)
        seen = {}
        list.select do |x|
            ok = x.is_a?(Hash) && x['key'].is_a?(String) && x['key'] =~ pattern && !seen[x['key']]
            seen[x['key']] = true if ok
            ok
        end.first(max || list.size)
    end

    # the same, each with a label: [{'key' =>, 'label' =>}]
    def self.labelled(list)
        keyed(list, KEY).select { |x| label(x['label']) }.map { |x| {'key' => x['key'], 'label' => label(x['label'])} }
    end

    def self.starts(list)
        return [] unless list.is_a?(Array)
        list.select { |s| s.is_a?(Hash) && s['id'].is_a?(String) && s['id'] =~ START && label(s['label']) }
            .uniq { |s| s['id'] }.map { |s| {'id' => s['id'], 'label' => label(s['label'])} }
    end

    def self.number(x)
        x.is_a?(Numeric) && x.finite? ? x : nil
    end

    # a sentence or two that explains a setting or a choice: plain text
    def self.description(x)
        x.is_a?(String) && !x.strip.empty? && x.size <= DESCRIPTION_MAX && x !~ /[[:cntrl:]]/ ? x.strip : nil
    end

    # a picture that shows what a choice means: a file in the served folder,
    # relative, no ».« or »..« (the check makes sure it is served)
    def self.example(x)
        x.is_a?(String) && x.size <= 200 && x =~ EXAMPLE ? x : nil
    end

    def self.settings(list)
        keyed(list, KEY, SETTINGS_MAX).map do |s|
            next nil unless SETTING_TYPES.include?(s['type']) && label(s['label'])
            out = {'key' => s['key'], 'label' => label(s['label']), 'type' => s['type'], 'description' => description(s['description'])}
            # chosen once by each teacher for all her assignments, not per assignment
            out['scope'] = 'teacher' if s['scope'] == 'teacher'
            # the app has a page of its own to choose the exercises on
            # (LernApp.choose): the dialog opens it instead of its own list
            out['choose'] = true if s['choose'] == true && s['type'] == 'tasks'
            case s['type']
            when 'number'
                out['min'] = number(s['min'])
                out['max'] = number(s['max'])
                out['default'] = number(s['default'])
            when 'choice'
                options = (s['options'].is_a?(Array) ? s['options'] : []).select do |o|
                    o.is_a?(Hash) && o['value'].is_a?(String) && o['value'].size <= LABEL_MAX && label(o['label'])
                end.uniq { |o| o['value'] }.first(SETTINGS_MAX).map do |o|
                    {'value' => o['value'], 'label' => label(o['label']),
                     'description' => description(o['description']), 'example' => example(o['example'])}.compact
                end
                next nil if options.empty?
                out['options'] = options
                out['default'] = options.any? { |o| o['value'] == s['default'] } ? s['default'] : options.first['value']
            when 'text'
                out['max_length'] = number(s['max_length'])
                out['default'] = s['default'].is_a?(String) ? s['default'] : ''
            when 'tasks'
                # exercises the teacher picks in »Zuweisen«: from a file in
                # the served folder (»from«, LernAppRows) or given here
                # (»list«); the app gets the chosen keys
                from = rows_file(s['from'])
                list = s['list'].is_a?(Array) ? LernAppRows.check(s['list'])[0] : nil
                next nil if from.nil? == (list.nil? || list.empty?)
                from ? out['from'] = from : out['list'] = list
                out['count_setting'] = s['count_setting'] if s['count_setting'].is_a?(String) && s['count_setting'] =~ KEY
                out['max_items'] = number(s['max_items']) || 100
                out['max_length'] = 100
                out['default'] = []
            when 'lines'
                out['max_items'] = number(s['max_items'])
                out['max_length'] = number(s['max_length'])
                out['default'] = s['default'].is_a?(Array) ? s['default'].select { |x| x.is_a?(String) } : []
            end
            out.compact
        end.compact
    end

    # a file with the rows of a grid (»rows_from«): a JSON file in the
    # served folder, relative, no ».« or »..«
    ROWS_FILE = /\A[A-Za-z0-9_-][A-Za-z0-9_.-]*(?:\/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*\.json\z/

    def self.rows_file(x)
        x.is_a?(String) && x.size <= 200 && x =~ ROWS_FILE ? x : nil
    end

    # what teachers see: numbers, grids (one of »values« per row) and tables
    # (a count per row and column). No limit on how many: an app says what
    # helps, the review approves it, a report has a size (LernAppReports).
    # settings: the declared ones (settings()), or nil for teacher_view
    def self.values(list, settings = nil)
        keyed(list, KEY).map do |v|
            next nil unless label(v['label']) && [nil, 'number', 'grid', 'table'].include?(v['type'])
            out = {'key' => v['key'], 'label' => label(v['label'])}
            out['class_total'] = true if v['class_total'] == true
            if %w(grid table).include?(v['type'])
                part = v['type'] == 'grid' ? 'values' : 'columns'
                cells = labelled(v[part])
                rows = value_rows(v, settings)
                next nil if cells.empty? || rows.nil?
                if v['type'] == 'grid'
                    # a value the teacher should notice
                    marked = v['values'].select { |x| x.is_a?(Hash) && x['mark'] == 'attention' }.map { |x| x['key'] }
                    cells = cells.map { |c| marked.include?(c['key']) ? c.merge('mark' => 'attention') : c }
                end
                out.merge!('type' => v['type'], part => cells).merge!(rows)
            end
            out
        end.compact
    end

    # the rows of a grid or table, or nil: »rows«, or a file with all of
    # them (»rows_from«). With »rows_setting« (only in results) an assignment
    # has those its »lines« setting names, without it every row counts and
    # those with values are shown. From a file there are no rows here,
    # LernAppRows.fill() adds them.
    def self.value_rows(v, settings)
        unless v.key?('rows_from') || v.key?('rows_setting')
            rows = labelled(v['rows'])
            return rows.empty? ? nil : {'rows' => rows}
        end
        from = rows_file(v['rows_from'])
        return nil if from.nil? || v.key?('rows')
        out = {'rows_from' => from, 'rows' => []}
        if v.key?('rows_setting')
            setting = (settings || []).find { |s| s['key'] == v['rows_setting'] && %w(lines tasks).include?(s['type']) && s['scope'] != 'teacher' }
            return nil unless setting
            out['rows_setting'] = setting['key']
        end
        # how many tasks each student does (for the time in »Zuweisen«)
        if v.key?('count_setting')
            count = (settings || []).find { |s| s['key'] == v['count_setting'] && s['type'] == 'number' && s['scope'] != 'teacher' }
            return nil unless count && out['rows_setting']
            out['count_setting'] = count['key']
        end
        out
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
            'results' => level == 2 ? values(m['results'], settings(m['settings'])) : [],
        }
    end
end

# The teacher's settings of an assignment (doc/Lern-Apps.md, »Einstellungen
# der Lehrkraft«): checked against what the app declares
# (LernAppManifest.settings) when the teacher saves them, and again when the
# app starts – the app may have changed its settings in between.
module LernAppSettings
    MAX_BYTES = 20 * 1024
    TEXT_MAX = 200
    LINES_MAX = 200
    LINE_MAX = 200

    def self.number_text(x)
        x.is_a?(Integer) || x == x.to_i ? x.to_i.to_s : x.to_s.sub('.', ',')
    end

    # [value, nil] or [nil, message]; nil and '' mean the default
    def self.value(s, v)
        return [s['default'], nil] if v.nil? || v == ''
        name = "»#{s['label']}«"
        case s['type']
        when 'number'
            v = (Float(v.strip.tr(',', '.')) rescue nil) if v.is_a?(String)
            return [nil, "#{name}: Bitte gib eine Zahl ein."] unless v.is_a?(Numeric) && v.finite?
            v = v.to_i if v == v.to_i
            min, max = s['min'], s['max']
            if (min && v < min) || (max && v > max)
                range = min && max ? "von #{number_text(min)} bis #{number_text(max)}" : (min ? "ab #{number_text(min)}" : "bis #{number_text(max)}")
                return [nil, "#{name}: eine Zahl #{range}."]
            end
            [v, nil]
        when 'choice'
            s['options'].any? { |o| o['value'] == v } ? [v, nil] : [nil, "#{name}: Bitte wähle eine der Möglichkeiten."]
        when 'text'
            return [nil, "#{name}: Bitte nur eine Zeile Text."] unless v.is_a?(String) && v !~ /[[:cntrl:]]/
            v = v.strip
            max = (s['max_length'] || TEXT_MAX).to_i.clamp(1, TEXT_MAX * 10)
            v.size > max ? [nil, "#{name}: höchstens #{max} Zeichen."] : [v, nil]
        when 'lines', 'tasks'
            v = v.split("\n") if v.is_a?(String)
            return [nil, "#{name}: Bitte eine Zeile je Eintrag."] unless v.is_a?(Array) && v.all? { |x| x.is_a?(String) }
            v = v.map { |x| x.gsub(/[[:cntrl:]]/, ' ').strip }.reject(&:empty?)
            items = (s['max_items'] || LINES_MAX).to_i.clamp(1, LINES_MAX * 10)
            length = (s['max_length'] || LINE_MAX).to_i.clamp(1, LINE_MAX * 10)
            return [nil, "#{name}: höchstens #{items} Zeilen."] if v.size > items
            return [nil, "#{name}: höchstens #{length} Zeichen je Zeile."] if v.any? { |x| x.size > length }
            [v, nil]
        else
            [nil, "#{name}: unbekannte Einstellung."]
        end
    end

    # what the teacher sent: [values of every declared setting, nil] or
    # [nil, message]; keys the app doesn't declare are left out
    def self.clean(declared, given)
        given = {} if given.nil?
        return [nil, 'Die Einstellungen sind nicht lesbar.'] unless given.is_a?(Hash)
        out = {}
        declared.each do |s|
            v, message = value(s, given[s['key']])
            return [nil, message] if message
            out[s['key']] = v
        end
        return [nil, 'Die Einstellungen sind zu lang.'] if out.to_json.bytesize > MAX_BYTES
        [out, nil]
    end

    # »scope": "teacher"«: each teacher chooses once for all her
    # assignments of the app (»Deine Einstellungen«); the others are chosen
    # per assignment
    def self.teacher?(s)
        s['scope'] == 'teacher'
    end

    def self.per_assignment(declared)
        declared.reject { |s| teacher?(s) }
    end

    def self.per_teacher(declared)
        declared.select { |s| teacher?(s) }
    end

    # what the app gets: every declared setting, the stored value if it
    # still fits, else the default; teacher: the teacher's own choices,
    # which come first for the settings chosen per teacher (an assignment
    # made before a setting was one of them may still hold a value)
    def self.effective(declared, stored, teacher = nil)
        sources = [stored, teacher].map { |h| h.is_a?(Hash) ? h : {} }
        declared.to_h do |s|
            v = nil
            found = (teacher?(s) ? sources.reverse : sources.first(1)).any? do |h|
                next false unless h.key?(s['key'])
                v, message = value(s, h[s['key']])
                message.nil?
            end
            [s['key'], found ? v : s['default']]
        end
    end

    # the settings of an assignment that differ from the default, for the
    # teacher's list: [[label, value as text]] (the ones chosen per teacher
    # aren't part of an assignment)
    def self.summary(declared, stored)
        return [] unless stored.is_a?(Hash)
        declared = per_assignment(declared)
        effective(declared, stored).filter_map do |key, v|
            s = declared.find { |d| d['key'] == key }
            next nil if v == s['default'] || (v.is_a?(Array) && v.empty? && s['default'].nil?)
            text = case s['type']
                   when 'choice' then (s['options'].find { |o| o['value'] == v } || {})['label']
                   when 'lines' then v.size == 1 ? '1 Eintrag' : "#{v.size} Einträge"
                   when 'tasks' then v.size == 1 ? '1 ausgewählt' : "#{v.size} ausgewählt"
                   when 'number' then number_text(v)
                   else v.to_s
                   end
            [s['label'], text]
        end
    end
end

# The revisions of a learning state (include/lernapps.rb): each save names
# the new one itself (rev) and what may be saved now (revs: the one it
# loaded, and its own saves it got no answer for).
module LernAppStateRev
    # nothing is saved
    NONE = ''
    # saved before there were revisions
    UNNAMED = '0'
    REVS_MAX = 20

    # both, or neither (a page still open from before)
    def self.valid?(rev, revs)
        return true if rev.nil? && revs.nil?
        rev.is_a?(String) && rev.match?(/\A[0-9A-Za-z]{8,32}\z/) &&
            revs.is_a?(Array) && revs.size.between?(1, REVS_MAX) &&
            revs.all? { |r| r.is_a?(String) && r.match?(/\A[0-9A-Za-z]{0,32}\z/) }
    end
end

# What a level 2 app tells teachers (doc/Lern-Apps.md, »Was die Lehrkraft
# sieht«): report() each week, result() each assignment. Only declared keys,
# numbers, grids and tables with declared rows, values and columns – checked
# in lernapp-1.js (strictly, so mistakes show while building) and here.
module LernAppReports
    CLASS_TOTAL_MIN = 5
    NUMBER_MAX = 1_000_000_000

    # a technical guard only: one report of one student
    MAX_BYTES = 100 * 1024

    # [what fits the declaration (LernAppManifest.values), what was left out]
    # or nil (not an object); extra: keys checked elsewhere (erledigt). What
    # doesn't fit is left out, the rest counts: a row the teacher took out of
    # the assignment meanwhile shouldn't cost the whole report. The app's
    # page hears what was left out and tells the app's teacher.
    def self.accept(values, declared, extra = [])
        return nil unless values.is_a?(Hash)
        by_key = declared.to_h { |d| [d['key'], d] }
        left_out = []
        out = {}
        values.each do |key, v|
            key = key.to_s
            next if extra.include?(key)
            d = by_key[key]
            if d.nil?
                left_out << name(key)
            elsif d['type'].nil?
                if v.is_a?(Numeric) && v.finite? && v.abs <= NUMBER_MAX then out[key] = v else left_out << name(key) end
            elsif !v.is_a?(Hash)
                left_out << name(key)
            else
                rows = d['rows'].to_h { |r| [r['key'], true] }
                cells = (d['values'] || d['columns']).to_h { |c| [c['key'], true] }
                out[key] = {}
                v.each do |row, x|
                    row = row.to_s
                    if !rows[row]
                        left_out << name(key, row)
                    elsif d['type'] == 'grid'
                        if x.is_a?(String) && cells[x] then out[key][row] = x else left_out << name(key, row) end
                    elsif !x.is_a?(Hash)
                        left_out << name(key, row)
                    else
                        bad, good = x.to_h { |c, n| [c.to_s, n] }.partition { |c, n| !cells[c] || !n.is_a?(Integer) || !n.between?(0, NUMBER_MAX) }
                        bad.each { |c, _| left_out << name(key, row, c) }
                        good = good.reject { |_, n| n == 0 }.to_h
                        out[key][row] = good unless good.empty?
                    end
                end
            end
        end
        [out, left_out]
    end

    # »themen«, Zeile »a/b«
    def self.name(key, row = nil, column = nil)
        [[nil, key], ['Zeile', row], ['Spalte', column]].select { |_, x| x }
            .map { |word, x| [word, "»#{x.to_s.gsub(/[[:cntrl:]]/, ' ')[0, 100]}«"].compact.join(' ') }.join(', ')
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
    # values (a list of hashes); grids and tables don't add up
    def self.class_totals(declared, values_list)
        declared.select { |d| d['class_total'] && d['type'].nil? }.to_h do |d|
            sum = values_list.sum { |v| x = v[d['key']]; x.is_a?(Numeric) ? x : 0 }
            [d['key'], sum]
        end
    end
end

# The rows of a grid per assignment (doc/Lern-Apps.md, »Zeilen je
# Zuweisung«): the file »rows_from« lists every row the app knows as
# {key, label} (and, for the list in »Zuweisen«, group, tasks, minutes);
# an assignment's rows are the items of its »lines« setting »rows_setting«
# that the file has, in the setting's order (without »rows_setting«: every
# row, shown are those with values). The
# labels come only from the file (checked and approved with the version),
# the app reports keys.
module LernAppRows
    KEY = /\A[A-Za-z0-9][A-Za-z0-9_.\/:-]{0,99}\z/
    MAX_BYTES = 2 * 1024 * 1024
    MAX_ROWS = 10_000
    TASKS_MAX = 100_000
    MINUTES_MAX = 100_000
    IN_MAX = 50

    # [rows, nil] or [nil, what is wrong]
    def self.parse(text)
        data = begin
            JSON.parse(text)
        rescue JSON::ParserError
            return [nil, 'ist kein gültiges JSON']
        end
        check(data)
    end

    # the same for a list that is already parsed (»list« of a »tasks« setting)
    def self.check(data)
        return [nil, 'ist keine Liste'] unless data.is_a?(Array)
        return [nil, "hat mehr als #{MAX_ROWS} Zeilen"] if data.size > MAX_ROWS
        seen = {}
        rows = data.each_with_index.map do |r, i|
            ok = r.is_a?(Hash) && r['key'].is_a?(String) && r['key'] =~ KEY
            return [nil, "Zeile #{i + 1}: »key« fehlt oder passt nicht (A–Z, a–z, 0–9, _ . / : -, höchstens 100 Zeichen)"] unless ok
            return [nil, "Zeile #{i + 1}: »#{r['key']}« gibt es schon"] if seen[r['key']]
            seen[r['key']] = true
            label = LernAppManifest.label(r['label'])
            return [nil, "Zeile #{i + 1}: »label« fehlt (eine Zeile, höchstens #{LernAppManifest::LABEL_MAX} Zeichen)"] unless label
            row = {'key' => r['key'], 'label' => label}
            # for the list in »Zuweisen«: a heading, how many tasks the row
            # stands for, how many minutes they take (estimated; null: unknown)
            if r.key?('group')
                group = LernAppManifest.label(r['group'])
                return [nil, "Zeile #{i + 1}: »group« ist eine Zeile, höchstens #{LernAppManifest::LABEL_MAX} Zeichen"] unless group
                row['group'] = group
            end
            if r.key?('tasks')
                return [nil, "Zeile #{i + 1}: »tasks« ist eine ganze Zahl ab 1"] unless r['tasks'].is_a?(Integer) && r['tasks'].between?(1, TASKS_MAX)
                row['tasks'] = r['tasks']
            end
            if r.key?('minutes') && !r['minutes'].nil?
                m = r['minutes']
                return [nil, "Zeile #{i + 1}: »minutes« ist eine Zahl ab 0 oder null"] unless m.is_a?(Numeric) && m.finite? && m >= 0 && m <= MINUTES_MAX
                row['minutes'] = m
            end
            # the years it is for, and if only for LK or GK (the list in
            # »Zuweisen« starts with what fits the course)
            if r.key?('grades')
                ok = r['grades'].is_a?(Array) && !r['grades'].empty? && r['grades'].all? { |g| g.is_a?(Integer) && g.between?(5, 13) }
                return [nil, "Zeile #{i + 1}: »grades« ist eine Liste von Klassenstufen, etwa [7, 8]"] unless ok
                row['grades'] = r['grades'].uniq.sort
            end
            if r.key?('course') && !r['course'].nil?
                return [nil, "Zeile #{i + 1}: »course« ist \"LK\" oder \"GK\""] unless %w(LK GK).include?(r['course'])
                row['course'] = r['course']
            end
            # the rows this one is part of (chosen together, it doesn't count again)
            if r.key?('in')
                list = r['in']
                ok = list.is_a?(Array) && list.size <= IN_MAX && list.all? { |k| k.is_a?(String) && k =~ KEY } && list.uniq.size == list.size
                return [nil, "Zeile #{i + 1}: »in« ist eine Liste von höchstens #{IN_MAX} verschiedenen »key«"] unless ok
                return [nil, "Zeile #{i + 1}: »in« nennt die Zeile selbst"] if list.include?(r['key'])
                row['in'] = list
            end
            row
        end
        rows.each_with_index do |row, i|
            missing = (row['in'] || []).find { |k| !seen[k] }
            return [nil, "Zeile #{i + 1}: »in« nennt »#{missing}«, das gibt es in der Datei nicht"] if missing
        end
        [rows, nil]
    end

    # the rows of the file a server folder keeps, or nil
    def self.read(path)
        return nil unless File.file?(path) && File.size(path) <= MAX_BYTES
        parse(File.read(path, :encoding => 'UTF-8'))[0]
    rescue StandardError
        nil
    end

    def self.digest(rows)
        Digest::SHA256.hexdigest(rows.to_json)
    end

    # items: of the setting, or nil (the test mode: every row of the file)
    def self.for_items(rows, items)
        return rows if items.nil?
        by_key = rows.to_h { |r| [r['key'], r] }
        (items.is_a?(Array) ? items : []).uniq.filter_map { |k| by_key[k] }
    end

    # for the summary in »Zuweisen«: how many tasks the items name together,
    # each counted once, per group, the estimated minutes of all of them
    # (nil: no row says), how many items the file doesn't have
    def self.preview(rows, items)
        by_key = rows.to_h { |r| [r['key'], r] }
        items = (items.is_a?(Array) ? items : []).uniq
        known = items.filter_map { |k| by_key[k] }
        counted = count_once(rows, known)
        groups = counted.group_by { |r| r['group'] || r['label'] }.map { |name, list| {:name => name, :tasks => list.sum { |r| r['tasks'] || 1 }} }
        # a row without minutes counts as the others per task
        timed = counted.select { |r| r['minutes'] }
        tasks = groups.sum { |g| g[:tasks] }
        minutes = timed.empty? ? nil : timed.sum { |r| r['minutes'] }.to_f / timed.sum { |r| r['tasks'] || 1 } * tasks
        {:groups => groups, :tasks => tasks, :minutes => minutes, :unknown => items.size - known.size}
    end

    # what an assignment asks for: {:tasks, :minutes} (minutes nil: no row
    # says) – of the chosen rows, or as many as each student does (count)
    def self.workload(rows, items, count = nil)
        all = preview(rows, items)
        return nil if all[:tasks] == 0
        n = count.to_i > 0 ? [count.to_i, all[:tasks]].min : all[:tasks]
        {:tasks => n, :minutes => all[:minutes] && minutes(all[:minutes] / all[:tasks] * n)}
    end

    # rounded as in »Zuweisen«: from 10 on in fives
    def self.minutes(m)
        m < 9.5 ? [1, m.round].max : (m / 5.0).round * 5
    end

    # what the group already had (given: the keys of its assignments), of
    # the rows with these keys: {key => {:from => [given keys], :tasks => how
    # many of its tasks, :all => every one}}. A row is given with each row it
    # is part of, a topic in part with its tasks
    def self.given(rows, given, keys)
        given = (given || []).to_h { |k| [k, true] }
        return {} if given.empty?
        holds = {}
        rows.each { |r| (r['in'] || []).each { |k| (holds[k] ||= []) << r } }
        from = ->(r) { ([r['key']] + (r['in'] || [])).select { |k| given[k] } }
        wanted = keys.to_h { |k| [k, true] }
        rows.select { |r| wanted[r['key']] }.each_with_object({}) do |r, out|
            n, all = r['tasks'] || 1, from.(r)
            next out[r['key']] = {:from => all, :tasks => n, :all => true} unless all.empty?
            single = (holds[r['key']] || []).reject { |x| holds[x['key']] || from.(x).empty? }
            next if single.empty?
            had = single.sum { |x| x['tasks'] || 1 }
            out[r['key']] = {:from => single.flat_map(&from).uniq, :tasks => [had, n].min, :all => had >= n}
        end
    end

    # The rows that stand for the chosen ones without counting a task twice:
    # a row part of another chosen one (»in«) counts there. Two topics can
    # share tasks: where the file has a row for each of a topic's tasks (as
    # many as its »tasks«), these count instead, each once.
    def self.count_once(rows, chosen)
        keys = chosen.to_h { |r| [r['key'], true] }
        holds = {}
        rows.each { |r| (r['in'] || []).each { |k| (holds[k] ||= []) << r } }
        chosen.reject { |r| (r['in'] || []).any? { |k| keys[k] } }.flat_map do |r|
            single = (holds[r['key']] || []).reject { |x| holds[x['key']] }
            single.sum { |x| x['tasks'] || 1 } == (r['tasks'] || 1) ? single : [r]
        end.uniq { |r| r['key'] }
    end

    PARTS = %w(teacher_view results).freeze

    # declared (public_part) with the rows from files: with »rows_setting«
    # those of one assignment (settings: its effective settings, nil: every
    # row of the file), else every row; read: path in the served folder ->
    # rows or nil
    def self.fill(declared, settings, read)
        return declared unless PARTS.any? { |part| (declared[part] || []).any? { |d| d['rows_from'] } }
        declared.merge(PARTS.to_h do |part|
            [part, (declared[part] || []).map do |d|
                next d unless d['rows_from']
                items = d['rows_setting'] && settings ? settings[d['rows_setting']] : nil
                d.merge('rows' => for_items(read.(d['rows_from']) || [], d['rows_setting'] && settings ? items || [] : nil))
            end]
        end)
    end

    # where every row of a file counts (no »rows_setting«; all: also the
    # others, the test mode), only the rows with values are shown;
    # values: {part => [a student's values]}
    def self.used(declared, values, all = false)
        declared.merge(PARTS.to_h do |part|
            [part, (declared[part] || []).map do |d|
                next d unless d['rows_from'] && (all || !d['rows_setting'])
                used = {}
                (values[part] || []).each { |v| v[d['key']].each_key { |k| used[k.to_s] = true } if v.is_a?(Hash) && v[d['key']].is_a?(Hash) }
                d.merge('rows' => d['rows'].select { |r| used[r['key']] })
            end]
        end)
    end
end

# How much an app is used (doc/Lern-Apps.md, »Nutzung«): from who opened it
# in a week, the numbers that stay once the week is over (the people go):
# all, per grade, per start, per assignment. Shown only from MIN on.
module LernAppUsage
    MIN = 5

    #   rows: [{:email, :starts => [start id]}], one per student
    #   d: :user_info, :lessons_for_user, :assignments (of this app),
    #      :start_ids (declared, others don't count)
    # -> {:n, :klassen => {'7' => n}, :starts => {id => n}, :zuweisungen => {id => n}}
    def self.count(rows, d)
        out = {:n => 0, :klassen => Hash.new(0), :starts => Hash.new(0), :zuweisungen => Hash.new(0)}
        rows.each do |row|
            email = row[:email]
            info = d[:user_info][email] || {}
            out[:n] += 1
            out[:klassen][info[:klassenstufe].to_s] += 1 if info[:klassenstufe]
            ((row[:starts] || []) & (d[:start_ids] || [])).each { |s| out[:starts][s] += 1 }
            keys = (d[:lessons_for_user][email] || []).to_a
            (d[:assignments] || []).each do |x|
                out[:zuweisungen][x[:id]] += 1 if LernAppTargets.applies?(x, email, info[:klasse], keys)
            end
        end
        out.transform_values { |v| v.is_a?(Hash) ? v.to_h : v }
    end

    # two counts of the same week added up (maps by key)
    def self.add(a, b)
        sum = ->(x, y) { (x || {}).merge(y || {}) { |_k, p, q| p.to_i + q.to_i } }
        {:n => a[:n].to_i + b[:n].to_i, :klassen => sum.(a[:klassen], b[:klassen]),
         :starts => sum.(a[:starts], b[:starts]), :zuweisungen => sum.(a[:zuweisungen], b[:zuweisungen])}
    end

    # as shown: {:n => n or nil below MIN, :wenige => below MIN but someone}
    def self.shown(n)
        n = n.to_i
        {:n => n >= MIN ? n : nil, :wenige => n > 0 && n < MIN}
    end

    # from a stored week (JSON maps), and back
    def self.from_node(node)
        parse = ->(s) { s.is_a?(String) ? ((JSON.parse(s) rescue {}) || {}) : {} }
        {:n => node[:n].to_i, :klassen => parse.(node[:klassen]), :starts => parse.(node[:starts]),
         :zuweisungen => parse.(node[:zuweisungen])}
    end

    def self.to_node(c)
        {:n => c[:n].to_i, :klassen => c[:klassen].to_json, :starts => c[:starts].to_json,
         :zuweisungen => c[:zuweisungen].to_json}
    end
end
