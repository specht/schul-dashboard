require_relative 'test_helper'
require 'digest'
require 'set'

# Static checks for rules from AGENTS.md that are easy to break unnoticed.
class FrontendRulesTest < Minitest::Test
    STATIC_DIR = File.expand_path('../../../static', __dir__)

    # our own pages and scripts, not the third-party libraries in include/
    def own_frontend_files
        Dir[File.join(STATIC_DIR, '**', '*.{html,js}')].reject do |path|
            path.include?('/include/')
        end
    end

    def test_no_native_browser_dialogs
        offenders = []
        own_frontend_files.each do |path|
            File.readlines(path, encoding: 'utf-8').each_with_index do |line, i|
                next if line.strip.start_with?('//', '*', '#')
                if line =~ /(?<![\w.$])(window\.)?(alert|confirm|prompt)\(/
                    offenders << "#{path.sub(STATIC_DIR + '/', '')}:#{i + 1}: #{line.strip[0, 80]}"
                end
            end
        end
        assert_empty offenders, "Use dashboardAlert()/dashboardConfirm() instead of native dialogs:\n" + offenders.join("\n")
    end

    # The icon font is cached for a year: its URL in the stylesheet carries the
    # file's checksum, so that browsers fetch a changed subset (new icons were
    # missing until the cache ran out)
    def test_icon_font_url_follows_its_content
        font = File.join(STATIC_DIR, 'include', 'tabler', 'tabler-icons-subset.woff2')
        css = File.read(File.join(STATIC_DIR, 'include', 'tabler', 'tabler-icons.css'), encoding: 'utf-8')
        sha = Digest::SHA1.file(font).hexdigest[0, 10]
        assert_includes css, "tabler-icons-subset.woff2?v=#{sha}", 'after changing the icon subset: set ?v= in tabler-icons.css to the first 10 hex digits of its SHA-1'
    end

    # Tabler is the only icon font (Fork Awesome and the script that swapped
    # its icons in the browser are gone): no fa classes anymore, and every
    # Tabler icon a page, script or Ruby file names is in the subset – one
    # that is missing shows as an empty square.
    NOT_ICONS = %w(spin mail-text mail-pick mail-comment).freeze

    def own_icon_files
        root = File.expand_path('../..', __dir__)
        Dir[File.join(STATIC_DIR, '**', '*.{html,js,css}')].reject { |p| p.include?('/include/') } +
            Dir[File.join(root, '**', '*.rb')].reject { |p| p.include?('/test/') }
    end

    def test_no_fork_awesome_icons
        offenders = []
        own_icon_files.each do |path|
            File.readlines(path, encoding: 'utf-8').each_with_index do |line, i|
                found = line =~ /(?<![\w-])fa-[a-z][a-z0-9-]*(?![\w-])|['"\s]fa\s+(fa|ti)-/
                # .fa as a class (a selector, also 'i.fa' in a string) – not a
                # property like pose.fa in a script
                line.to_enum(:scan, /\.fa(?![\w-])/).each do
                    before = line[0, Regexp.last_match.begin(0)]
                    in_string = before.count("'").odd? || before.count('"').odd? || before.count('`').odd?
                    found = true if in_string || before !~ /[\w)\]]\z/ || path.end_with?('.css')
                end
                offenders << "#{path}:#{i + 1}: #{line.strip[0, 80]}" if found
            end
        end
        assert_empty offenders, "Icons are Tabler only (ti ti-…):\n" + offenders.join("\n")
    end

    # "ti" is an icon class, never a property: the switch from Fork Awesome
    # turned pose.fa (a foot position in monitor_effekte.js) into pose.ti
    def test_no_ti_property
        offenders = []
        own_icon_files.reject { |p| p.end_with?('.css') }.each do |path|
            File.readlines(path, encoding: 'utf-8').each_with_index do |line, i|
                line.to_enum(:scan, /[A-Za-z0-9_)\]]\.ti\b(?!-)/).each do
                    before = line[0, Regexp.last_match.begin(0)]
                    # outside of strings only (selectors like '.foo .ti' are fine)
                    next if before.count("'").odd? || before.count('"').odd? || before.count('`').odd?
                    offenders << "#{path}:#{i + 1}: #{line.strip[0, 80]}"
                end
            end
        end
        assert_empty offenders, "a property named ti (was it fa?):\n" + offenders.join("\n")
    end

    # No "·" as a separator in the UI (doc/Gestaltung.md): commas, words or
    # spacing instead. Pages, the new design's styles and scripts, Ruby; not
    # the monitor effects (their sums use "·" as the multiplication sign).
    def test_no_middle_dot_separators
        root = File.expand_path('../..', __dir__)
        files = Dir[File.join(STATIC_DIR, '*.html')] + Dir[File.join(STATIC_DIR, 'preview.{js,css}')] +
            Dir[File.join(STATIC_DIR, 'preview', '**', '*.{js,css}')] +
            Dir[File.join(root, '**', '*.rb')].reject { |p| p.include?('/test/') }
        offenders = []
        files.each do |path|
            File.readlines(path, encoding: 'utf-8').each_with_index do |line, i|
                offenders << "#{path}:#{i + 1}: #{line.strip[0, 80]}" if line.include?('·')
            end
        end
        assert_empty offenders, "No »·« separators in the UI:\n" + offenders.join("\n")
    end

    def test_every_tabler_icon_is_in_the_subset
        css = File.read(File.join(STATIC_DIR, 'include', 'tabler', 'tabler-icons.css'), encoding: 'utf-8')
        known = css.scan(/\.ti-([a-z0-9-]+):before/).flatten.to_set
        missing = {}
        own_icon_files.each do |path|
            File.read(path, encoding: 'utf-8').scan(/(?<![\w-])ti-([a-z0-9-]+)(?![\w-])/).flatten.each do |name|
                next if known.include?(name) || NOT_ICONS.include?(name)
                (missing[name] ||= []) << File.basename(path)
            end
        end
        assert_empty missing, "Tabler icons missing from the subset (add them to tabler-icons-subset.woff2 and tabler-icons.css):\n" +
            missing.map { |k, v| "ti-#{k} (#{v.uniq.join(', ')})" }.join("\n")
    end

    # A block left open (a missing "}" after an @media) silently moves every
    # rule below it into that block – e.g. desktop styles that only apply on
    # phones. Our own stylesheets (not include/) must close what they open.
    # The monitors' browsers (TV sets) can be older than color-mix(): a rule
    # they don't know is dropped whole, and a background drawn with it alone
    # is gone. Every color-mix() in the monitors' stylesheets comes right
    # after the same property without it.
    def test_monitor_colour_mix_has_a_fallback
        Dir[File.join(STATIC_DIR, 'preview', 'monitor', '*.css')].each do |path|
            lines = File.readlines(path).map(&:strip).reject { |l| l.start_with?('/*') || l.start_with?('*') || l.empty? }
            lines.each_with_index do |line, i|
                next unless line.include?('color-mix(')
                property = line.split(':').first
                before = i > 0 ? lines[i - 1] : ''
                assert before.start_with?(property + ':') && !before.include?('color-mix('),
                       "#{File.basename(path)}: #{line} needs a fallback line before it"
            end
        end
    end

    def test_stylesheets_close_every_block
        offenders = []
        Dir[File.join(STATIC_DIR, '**', '*.css')].reject { |path| path.include?('/include/') }.each do |path|
            # comments and strings may hold braces
            text = File.read(path, encoding: 'utf-8')
            text = text.gsub(%r{/\*.*?\*/}m, '').gsub(/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/, '""')
            depth = 0
            text.each_char do |c|
                depth += 1 if c == '{'
                depth -= 1 if c == '}'
                break if depth < 0
            end
            next if depth == 0
            offenders << "#{path.sub(STATIC_DIR + '/', '')}: " + (depth > 0 ? "#{depth} block(s) not closed" : 'a "}" without "{"')
        end
        assert_empty offenders, "Unbalanced braces in stylesheets:\n" + offenders.join("\n")
    end
end
