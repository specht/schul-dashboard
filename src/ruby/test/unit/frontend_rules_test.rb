require_relative 'test_helper'
require 'digest'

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
