# Lern-Apps (doc/Lern-Apps.md): the rules for a registration that need no
# database – the app's id (also the name of its address, <id>.<app domain>),
# the repository's address, tiers, capabilities and the subject list. Used by
# include/lernapps.rb and tested on their own (test/unit/lernapp_rules_test.rb).
require 'fileutils'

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
        0 => { :name => 'Bleibt auf dem Gerät', :hint => 'Speichert nichts oder nur im Browser des Geräts. Eine Anmeldung ist nicht nötig.' },
        1 => { :name => 'Privat gespeichert', :hint => 'Speichert den Lernstand im Dashboard. Ihn sieht nur die Schüler:in selbst.' },
        2 => { :name => 'Mit Rückmeldung an die Lehrkraft', :hint => 'Wie Stufe 1, dazu höchstens 5 Zahlen je Woche oder Aufgabe für die Lehrkräfte, die die App freigeschaltet haben.' },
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
            .sort_by { |n| n.downcase.tr('äöüß', 'aous') }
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
