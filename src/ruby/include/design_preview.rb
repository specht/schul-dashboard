# The new design: the template loads its tokens and styles (design_tokens.rb,
# /preview.css) on every page except the monitors, which keep their own
# layout (monitor_neu.rb). It was an opt-in preview until 1 December 2026,
# then everyone's; the switch, the test persons and the feedback form are gone.
class Main < Sinatra::Base
    # every page has the new design, except the monitors: they keep their own
    # layout, also when an admin views them (manage_monitor embeds them with
    # the admin's session) – for what the template adds to every page (head,
    # body classes, tab bar, hints)
    def new_design_page?
        !((request.path rescue '') || '').start_with?('/monitor')
    end

    # pages with a look of their own, the puzzles »Dashboard Hackers« and
    # »Dashboard Code Crackers«: the new design without its frame (no
    # sidebar, tab bar, footer, surface or backdrop), always dark, on the
    # page's own ground (preview/standalone.css)
    STANDALONE_PAGES = %w(/h4ck /cyph3r).freeze

    def standalone_page?
        path = (request.path rescue '') || ''
        STANDALONE_PAGES.any? { |p| path == p || path.start_with?(p + '/') }
    end

    # dark.css and new_design.css (an earlier »Design neu« of the account):
    # the monitors only
    def monitor_look_stylesheets
        return '' if new_design_page?
        links = []
        links << "<link href=\"/dark.css\" rel=\"stylesheet\" />" if ui_dark?
        links << "<link href=\"/new_design.css\" rel=\"stylesheet\" />" if (@session_user || {})[:new_design]
        links.join("\n    ")
    end

    # The monitors' own look from before the new design (their layout is
    # Jonas' area): the account's colour filters, the grain, the backdrop,
    # the font and the base look of boxes and tables. Pages have their own
    # (design tokens, preview.css).
    def monitor_look_css(font_family, color_scheme)
        return '' if new_design_page?
        u = @session_user || {}
        filter = "hue-rotate(#{u[:hue] || 0}deg) saturate(#{u[:saturation] || 1.0}) brightness(#{u[:brightness] || 1.0}) contrast(#{u[:contrast] || 1.0}) sepia(#{u[:sepia] || 0.0})"
        <<~END_OF_CSS
            html {
                -moz-filter: #{filter};
                -webkit-filter: #{filter};
                filter: #{filter};
                transition: filter 0.25s ease-out;
            }
            :root {
                --analog-opacity: #{u[:analog] || 0};
            }
            .navbar::after,
            .foot::after,
            #main_container::after,
            .container::after,
            .dropdown-menu::after,
            .modal::after {
                pointer-events: none;
                opacity: var(--analog-opacity);
                transition: opacity 0.25s ease-out;
                content: "";
                background-image: url("/grain/grain.jpg");
                background-size: 2000px;
                background-position: 50% 50%;
                position: absolute;
                left: 0;
                top: 0;
                right: 0;
                bottom: 0;
                border-radius: inherit;
            }
            body {
                background-image: url(#{File.exist?('/gen/bg/bg-' + color_scheme + '.jpg') ? "/gen/bg/bg-#{color_scheme}.jpg" : "/gen/bg/bg-#{color_scheme[0, color_scheme.size - 1]}0.svg"});
                background-color: #{color_scheme[0] == 'l' ? '#f8f8f8' : '#080808'};
                background-repeat: no-repeat;
                background-size: max(100vw, 1920px);
                background-position: 50% 0%;
                #{css_for_font(font_family).map { |k, v| "#{k}: #{v};" }.join(' ')}
            }
            .fc-view-harness,
            table {
                background-color: rgba(255, 255, 255, 0.3);
            }
            .navbar {
                background-color: #e8e8e8;
            }
            .text-muted {
                color: #666 !important;
            }
            .container {
                border-bottom-left-radius: 16px;
                border-bottom-right-radius: 16px;
                padding-top: 30px;
                background-color: rgba(255, 255, 255, 0.85);
                padding-bottom: 30px;
                box-shadow: 0 0 30px rgba(0, 0, 0, 0.3);
            }
            .container-fluid {
                padding-top: 30px;
                padding-bottom: 30px;
            }
            .container-fluid.solid {
                background-color: rgba(255, 255, 255, 0.75);
            }
            .form-control:disabled {
                opacity: 0.7;
            }
            .form-control[readonly] {
                background-color: rgba(255, 255, 255, 0.5);
            }
            hr {
                border-top: 1px solid rgba(0, 0, 0, 0.2);
            }
            @media (max-width: 575px) {
                .container {
                    border-bottom-left-radius: 0;
                    border-bottom-right-radius: 0;
                }
            }
        END_OF_CSS
    end

    # Logged out (the login and code pages) there is no account to ask, so
    # the browser remembers light or dark: a long-lived cookie with nothing in
    # it but "light" or "dark" – no session data, no name, never written into
    # a page. It follows the account while someone is logged in.
    UI_PREVIEW_COOKIE = 'ui_preview'

    # Hell / Auto / Dunkel (new design: the menu and the profile; preview.js
    # switches in place). »Auto« follows the device.
    DARK_MODE_CHOICES = [['light', 'sun', 'Hell'], ['auto', 'sun-moon', 'Auto'], ['dark', 'moon', 'Dunkel']]

    def print_dark_mode_switch(cls, label = 'Darstellung')
        mode = (@session_user || {})[:dark_mode] || 'light'
        StringIO.open do |io|
            io.print "<div class='#{cls}' role='group' aria-label='#{label}'>"
            io.print "<span class='pv-mode-label'>#{label}</span>"
            io.print "<span class='pv-mode' data-mode='#{mode}'>"
            DARK_MODE_CHOICES.each do |key, icon, label|
                title = key == 'auto' ? 'Automatisch: wie das Gerät' : label
                io.print "<button type='button' class='pv-mode-#{key}' data-mode='#{key}' aria-pressed='#{key == mode}' title='#{title}'><i class='ti ti-#{icon}' aria-hidden='true'></i><span>#{label}</span></button>"
            end
            io.print "</span></div>"
            io.string
        end
    end

    # »Auto«, in the head of every page: the device's setting into the cookie
    # the server reads (Main.effective_dark). Did the server guess wrong (first
    # visit, the device switched meanwhile), the page loads once more before
    # it is drawn; a guard stops a loop. Later switches: pages follow in place
    # (preview.js), the monitors load again.
    def dark_mode_auto_head
        return '' unless (@session_user || {})[:dark_mode] == 'auto'
        <<~END_OF_HTML
            <script>
            (function () {
                var q = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)');
                if (!q) return;
                var shown = #{ui_dark? ? 'true' : 'false'};
                var remember = function () {
                    document.cookie = '#{Main::PREFERS_DARK_COOKIE}=' + (q.matches ? '1' : '0') + '; path=/; max-age=31536000; SameSite=Lax' + (location.protocol === 'https:' ? '; Secure' : '');
                };
                remember();
                if (q.matches !== shown) {
                    var last = 0;
                    try { last = parseInt(sessionStorage.getItem('pv_auto_dark_reload') || '0', 10); } catch (e) {}
                    if (Date.now() - last > 10000) {
                        try { sessionStorage.setItem('pv_auto_dark_reload', String(Date.now())); } catch (e) {}
                        location.reload();
                        return;
                    }
                }
                if (#{new_design_page? ? 'true' : 'false'}) return;
                q.addEventListener('change', function () { remember(); location.reload(); });
            })();
            </script>
        END_OF_HTML
    end

    # dark mode: the account's setting, logged out the remembered look
    def ui_dark?
        return true if standalone_page?
        return !!@session_user[:dark] if user_logged_in?
        ui_preview_cookie == 'dark'
    end

    def ui_preview_cookie
        (host_cookie(UI_PREVIEW_COOKIE) rescue nil)
    end

    # on every page while logged in: the cookie follows the account (light /
    # dark changed on another device)
    def sync_ui_preview_cookie
        return unless user_logged_in?
        look = @session_user[:dark] ? 'dark' : 'light'
        return if look == ui_preview_cookie
        set_host_cookie(UI_PREVIEW_COOKIE, look)
    end

    # body classes of the new design; pv-public: logged out (no navigation)
    def design_preview_body_class
        return '' unless new_design_page?
        # the font pair (UI_FONTS, preview.css); logged out the default
        standalone = standalone_page? ? ' pv-standalone' : ''
        (user_logged_in? ? " ui-preview pv-font-#{ui_font}" : ' ui-preview pv-public') + standalone
    end

    # the login pages logged out (no navigation): the school's name and icon
    # at the top of the card, a way back to the start
    def design_preview_public_brand
        return '' if user_logged_in?
        "<a class='pv-login-brand' href='/'><img src='/#{ui_dark? ? DARK_SCHUL_ICON : SCHUL_ICON}' alt=''><span>#{CGI.escapeHTML(SCHUL_NAME)}</span></a>"
    end

    # a page's own part of the new design (src/static/preview/<name>.js), for
    # pages that need no data of their own for it (Klassenmemory)
    def design_preview_page_script(name)
        assert(name =~ /\A[a-z0-9_]+\z/)
        "\n<script src='#{preview_asset("/preview/#{name}.js")}'></script>"
    end

    # code fields (c.html): a text field with the numeric keyboard (a number
    # field shows spin arrows and changes on scrolling) that phones can fill
    # from an SMS or mail
    def design_preview_code_input_type
        'type="text" inputmode="numeric" autocomplete="one-time-code" spellcheck="false"'
    end

    # <style> with the tokens and the new design's styles (not on the monitors)
    # static files (served by nginx) with their modification time, so that
    # browsers fetch them again after every change instead of keeping an old copy
    def preview_asset(path)
        "#{path}?v=#{File.mtime(File.join('/static', path)).to_i}"
    rescue StandardError
        path
    end

    # In the new design the backdrop follows light / dark mode (one switch
    # instead of "Hintergrund" and "Helligkeit"): the light or dark variant
    # of the scheme's backdrop, the ground below it to match.
    # A scheme chosen a moment ago has its SVGs at once, the JPG comes a
    # little later from the image bot: until then the SVG of the chosen
    # pattern (or the first pattern's). Returns [code, css, url, final] –
    # final: the JPG, nothing better will come (preview.js asks again until).
    def design_preview_backdrop_css(color_scheme, dark)
        code = (dark ? 'd' : 'l') + color_scheme.to_s[1..].to_s
        jpg = "/gen/bg/bg-#{code}.jpg"
        svg = "/gen/bg/bg-#{code}.svg"
        final = File.exist?(jpg)
        url = final ? jpg : (File.exist?(svg) ? svg : "/gen/bg/bg-#{code[0, code.size - 1]}0.svg")
        [code, "body.ui-preview { background-image: url(#{url}); background-color: #{dark ? '#0e131a' : '#f3f5f8'}; }", url, final]
    end

    def design_preview_backdrop(color_scheme, dark)
        code, css, _url, _final = design_preview_backdrop_css(color_scheme, dark)
        [code, "<style id='design_backdrop'>#{css}</style>\n"]
    end

    # The colours for a scheme and Farbigkeit, for the profile to show a change
    # at once (without loading the page again)
    get '/api/design_tokens' do
        require_user!
        scheme = params['scheme'].to_s.downcase
        assert(scheme =~ /\A[ld][0-9a-f]{18}[0-9]?\z/)
        vivid = params['vivid'].nil? ? ui_vividness : (params['vivid'].to_i.clamp(0, 100) / 100.0)
        dark = !!(@session_user || {})[:dark]
        backdrop, backdrop_css, backdrop_url, backdrop_final = design_preview_backdrop_css(scheme, dark)
        respond(:tokens => DesignTokens.css(DesignTokens.effective_scheme(scheme), dark, backdrop, vivid),
                :backdrop => backdrop_css, :backdrop_url => backdrop_url, :backdrop_final => backdrop_final,
                :theme_color => '#' + backdrop[1, 6])
    end

    def design_preview_head(color_scheme)
        sync_ui_preview_cookie
        return '' unless new_design_page?
        dark = ui_dark?
        backdrop, backdrop_css = design_preview_backdrop(color_scheme, dark)
        # the page reaches behind the island / status bar (safe areas in
        # preview.css); in a browser tab the browser's own bar stays, on the
        # home screen the backdrop shows behind the status bar
        status_colour = '#' + backdrop.to_s[1, 6]
        # the standalone pages have their own ground
        backdrop_css = '' if standalone_page?
        "<meta name='viewport' content='width=device-width, initial-scale=1, viewport-fit=cover'>\n" +
        "<meta name='apple-mobile-web-app-capable' content='yes'>\n" +
        "<meta name='apple-mobile-web-app-status-bar-style' content='black-translucent'>\n" +
        "<script>(function () { var m = document.querySelector('meta[name=viewport]'); if (m) m.setAttribute('content', 'width=device-width, initial-scale=1, viewport-fit=cover'); var t = document.querySelector('meta[name=theme-color]'); if (t) t.setAttribute('content', '#{status_colour}'); })();</script>\n" +
        backdrop_css +
        "<style id='design_tokens'>#{DesignTokens.css(DesignTokens.effective_scheme(color_scheme), dark, backdrop, ui_vividness)}</style>\n" +
        # one's own subject colours on top (lesson dialog, timetable.html)
        "<style id='subject_colours'>#{DesignTokens.subject_overrides_css(ui_subject_colours)}</style>\n" +
        "<script>window.PV_SUBJECT_COLOURS = #{ui_subject_colours.to_json};</script>\n" +
            "<link href='#{preview_asset('/include/fonts-v2/fonts.css')}' rel='stylesheet' />\n" +
            "<link href='#{preview_asset('/preview.css')}' rel='stylesheet' />\n" +
            # one stylesheet per area of the new design (messages, polls, login …)
            Dir[File.join('/static', 'preview', '*.css')].sort.map { |f| "<link href='#{preview_asset('/preview/' + File.basename(f))}' rel='stylesheet' />\n" }.join +
            "<script src='#{preview_asset('/preview.js')}'></script>\n" +
            # date and time fields in German writing, whatever the browser's language
            "<script src='#{preview_asset('/preview/datum-zeit.js')}'></script>\n"
    end

end

class Main < Sinatra::Base
    # Phones in the new design: a tab bar at the bottom with the most used
    # places; "Mehr" opens the full menu (the same nav_items as in the sidebar).
    # Also marks the current page in the menu.
    def design_preview_tabbar_html(new_messages_count)
        return '' unless new_design_page? && user_logged_in? && !standalone_page?
        # as in the mockups: teachers Heute, Woche, Nachrichten, Unterricht, Mehr,
        # students Heute, Woche, Aufgaben, Nachrichten, Mehr; the profile is
        # the picture in the day's header (and in "Mehr"), the search an icon there
        tabs = []
        unless external_user_logged_in?
            # no count of what is open: »Zu erledigen« is on the page itself
            tabs << ['/', 'Heute', 'ti-calendar', nil]
            tabs << ['/#woche', 'Woche', 'ti-layout-grid', nil]
        end
        tabs << ['/#aufgaben', 'Aufgaben', 'ti-square-check', nil] if schueler_logged_in?
        tabs << ['/messages', 'Nachrichten', 'ti-message', new_messages_count] if user_with_role_logged_in?(:can_receive_messages)
        tabs << ['#kurse', 'Unterricht', 'ti-book', nil] if teacher_logged_in?
        tabs << ['/profil', 'Profil', 'ti-user', nil] unless teacher_logged_in? || schueler_logged_in?
        StringIO.open do |io|
            io.puts "<nav class='pv-tabbar' aria-label='Hauptbereiche'>"
            tabs.each do |href, label, icon, badge|
                badge_html = (badge.to_i > 0) ? "<span class='pv-badge'>#{badge.to_i}</span>" : ''
                if href == '#kurse'
                    io.puts "<button type='button' class='pv-tab' id='bu_pv_courses'><i class='ti #{icon}'></i>#{label}</button>"
                else
                    io.puts "<a class='pv-tab' href='#{href}'>#{badge_html}<i class='ti #{icon}'></i>#{label}</a>"
                end
            end
            io.puts "<button type='button' class='pv-tab' id='bu_pv_more' aria-controls='navbarTogglerDemo02' aria-expanded='false'><i class='ti ti-menu-2'></i>Mehr</button>"
            io.puts "</nav>"
            io.puts <<~END_OF_HTML
                <script>
                    window.addEventListener('load', function () {
                        // the current page, in the sidebar and the tab bar
                        let here = location.pathname.replace(/\\/$/, '') || '/';
                        document.querySelectorAll('.navbar .nav-link[href], .navbar .dropdown-item[href]').forEach(function (a) {
                            let target = (a.getAttribute('href') || '').replace(/\\/$/, '') || '/';
                            if (target === here) a.classList.add('pv-active');
                        });
                        // tabs: Woche and Aufgaben are parts of the start page (#woche, #aufgaben)
                        let mark_tabs = function () {
                            let hash = here === '/' ? location.hash : '';
                            document.querySelectorAll('.pv-tab[href]').forEach(function (a) {
                                let parts = a.getAttribute('href').split('#');
                                let target = parts[0].replace(/\\/$/, '') || '/';
                                let wanted = parts[1] ? '#' + parts[1] : '';
                                a.classList.toggle('pv-active', target === here && (wanted === hash || (wanted === '' && !/^#(woche|aufgaben)$/.test(hash))));
                            });
                        };
                        mark_tabs();
                        window.addEventListener('hashchange', mark_tabs);
                        // "Unterricht": the Kursbuch of one's courses and the class lists as a sheet
                        $('#bu_pv_courses').on('click', function () {
                            if (document.querySelector('.pv-link-sheet')) { window.pv_close_plan_menu(true); return; }
                            let groups = window.pv_menu_links('navbarDropdownKlassen');
                            window.pv_open_link_sheet('Unterricht', [
                                ['Mein Unterricht', window.pv_menu_links('navbarDropdownKurse')],
                                ['Meine Lerngruppen', groups.filter(function (g) { return g[3]; })],
                                ['Weitere Lerngruppen', groups.filter(function (g) { return !g[3]; }), {folded: true}],
                            ]);
                        });
                        // "Mehr": the menu as a sheet – slides up over a veil, slides
                        // down again (tap on "Mehr" or the veil, or pull it down, preview.js)
                        let menu = $('#navbarTogglerDemo02');
                        let veil = $('<div class="pv-menu-veil" hidden></div>').appendTo('body');
                        window.pv_menu_hide_now = function () {
                            menu.collapse('hide');
                            menu[0].classList.remove('pv-closing');
                            menu[0].style.transform = '';
                            menu[0].style.transition = '';
                            veil.prop('hidden', true).removeClass('pv-veil-out');
                            document.body.classList.remove('pv-sheet-open');
                            $('#bu_pv_more').attr('aria-expanded', 'false');
                        };
                        let close_menu = function () {
                            menu[0].classList.add('pv-closing');
                            // the veil fades with the sheet instead of vanishing at the end
                            veil.addClass('pv-veil-out');
                            setTimeout(window.pv_menu_hide_now, 180);
                        };
                        $('#bu_pv_more').on('click', function (e) {
                            if (menu.hasClass('show')) {
                                close_menu();
                            } else {
                                menu.collapse('show');
                                veil.prop('hidden', false);
                                document.body.classList.add('pv-sheet-open');
                                e.currentTarget.setAttribute('aria-expanded', 'true');
                            }
                        });
                        veil.on('click', close_menu);
                        // the search (teachers): an icon in the day's header and elsewhere
                        // at the top of "Mehr"; a native click – jQuery's trigger() skips it on
                        // links, and the search listens with addEventListener (code.js)
                        $(document).on('click', '.pv-search-button', function () { document.getElementById('bu_quick_search').click(); });
                    });
                </script>
            END_OF_HTML
            io.string
        end
    end
end

class Main < Sinatra::Base
    # Quick switch between the designs, for admins who want it (setting in the
    # profile): a button on every page, in both designs, to check that today's
    # design keeps working while the new one grows.
    # "Farbigkeit" (profile, new design): 0 calm … 100 colourful (default)
    def ui_vividness
        v = (@session_user || {})[:ui_vividness]
        v.nil? ? 1.0 : (v.to_i.clamp(0, 100) / 100.0)
    end

    # the school's period grids for the phone's day (timetable.html): the
    # distinct lists of [start, end] in force today, times only
    def preview_period_grids_json
        keys = HOURS_FOR_KLASSE.keys.sort
        key = keys.select { |d| d <= Date.today.to_s }.last || keys.first
        return '[]' if key.nil?
        HOURS_FOR_KLASSE[key].values.uniq.to_json
    end

    # One's own colour for a subject (new design: profile): a colour of the
    # Cling palette or any #rrggbb per subject key (DesignTokens::SUBJECT_SPOTS),
    # kept as JSON on the user; without a colour the scheme's applies again
    def ui_subject_colours
        raw = (@session_user || {})[:subject_colours]
        parsed = raw.is_a?(String) ? (JSON.parse(raw) rescue {}) : {}
        parsed = {} unless parsed.is_a?(Hash)
        parsed.select { |key, hex| DesignTokens::SUBJECT_SPOTS.include?(key) && hex.is_a?(String) && hex =~ /\A#[0-9a-f]{6}\z/ }
    end

    # profile: one's own subjects (from one's lessons) as chips in their
    # colours; a tap folds out the Cling palette for that subject, »Wie im
    # Farbschema« takes it back, »Alle zurücksetzen« all of them
    def own_subjects_for_colours
        email = (@session_user || {})[:email]
        # students: their lessons; teachers: the lessons they teach
        keys = (@@lessons_for_user[email] || []).to_a
        keys += (@@lessons_for_shorthand[(@session_user || {})[:shorthand]] || []).to_a if teacher_logged_in?
        seen = {}
        keys.each do |lesson_key|
            fach = ((@@lessons[:lesson_keys][lesson_key] || {})[:fach]).to_s
            key = DesignTokens.subject_key(fach)
            next if key.nil? || seen[key]
            code = fach.split(/[\s_-]/).first.to_s
            # as in the timetable: »La«, not the advanced course's »LA«
            code = code[0] + code[1..].downcase if code.size > 1 && code == code.upcase
            seen[key] = [code, (@@faecher[fach] || fach).to_s]
        end
        # also those with an own colour one has no lesson in (any more)
        ui_subject_colours.each_key { |key| seen[key] ||= [key.capitalize, (@@faecher[key.capitalize] || key.capitalize).to_s] }
        seen.sort_by { |key, _| DesignTokens::SUBJECT_SPOTS[key] }
    end

    def design_preview_subject_colours_html
        subjects = own_subjects_for_colours
        return '' if subjects.empty?
        own = ui_subject_colours
        chips = subjects.map do |key, (code, name)|
            "<button type='button' class='pv-subject-chip' data-key='#{key}' data-name='#{CGI.escapeHTML(name)}' aria-pressed='false' aria-controls='pv_subject_palette' title='#{CGI.escapeHTML(name)}' style='background: var(--subj-#{key}); color: var(--subj-#{key}-ink)'>#{CGI.escapeHTML(code)}</button>"
        end.join
        swatches = CLING_COLOURS.map { |hex, name| "<button type='button' class='pv-cling-colour pv-subj-swatch#{cling_light?(hex) ? ' pv-cling-light' : ''}' data-hex='#{hex}' style='--sw: #{hex}; background: #{hex}' title='#{name}' aria-label='#{name}' aria-pressed='false'><i class='ti ti-check' aria-hidden='true'></i></button>" }.join
        <<~END_OF_HTML
            <div class='pv-subject-own'>
                <label>Farben der Fächer</label>
                <p class='text-muted'>Tipp ein Fach an und wähle eine Farbe. Das gilt nur bei dir.</p>
                <div class='pv-subject-chips'>#{chips}</div>
                <div class='pv-subj-palette' id='pv_subject_palette' hidden>
                    <div class='pv-subj-palette-head'>
                        <span>Farbe für <b class='pv-subj-name'></b></span>
                        <button type='button' class='btn btn-secondary btn-sm' id='bu_pv_subject_colour_reset'>Wie im Farbschema</button>
                    </div>
                    <div class='pv-cling' role='group' aria-label='Farben zur Auswahl'>#{swatches}<button type='button' class='pv-subj-custom' id='bu_pv_subject_custom' title='Eigene Farbe' aria-label='Eigene Farbe'><i class='ti ti-color-picker' aria-hidden='true'></i></button></div>
                </div>
                <button type='button' class='btn btn-secondary btn-sm' id='bu_reset_subject_colours' #{own.empty? ? 'hidden' : ''}>Alle zurücksetzen</button>
            </div>
        END_OF_HTML
    end

    post '/api/reset_subject_colours' do
        require_user!
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email])
            MATCH (u:User {email: $email})
            REMOVE u.subject_colours;
        END_OF_QUERY
        respond(:ok => true)
    end

    post '/api/set_subject_colour' do
        require_user!
        data = parse_request_data(:required_keys => [:subject], :optional_keys => [:colour],
                                  :max_value_lengths => {:subject => 32, :colour => 7}, :max_body_length => 256)
        key = DesignTokens.subject_key(data[:subject])
        assert(!key.nil?, 'unknown subject')
        colour = data[:colour].to_s.downcase
        # a palette colour or, for the pros, any colour as #rrggbb (the text on
        # it stays readable: DesignTokens.subject_display)
        assert(colour.empty? || colour =~ /\A#[0-9a-f]{6}\z/, 'not a colour')
        colours = ui_subject_colours
        if colour.empty?
            colours.delete(key)
        else
            colours[key] = colour
        end
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :value => colours.empty? ? nil : colours.to_json)
            MATCH (u:User {email: $email})
            SET u.subject_colours = $value;
        END_OF_QUERY
        respond(:ok => true, :key => key, :colour => colour, :colours => colours,
                :css => DesignTokens.subject_overrides_css(colours))
    end

    post '/api/set_ui_vividness' do
        require_user!
        data = parse_request_data(:required_keys => [:value], :types => {:value => Integer}, :max_body_length => 64)
        value = data[:value].to_i
        assert(value >= 0 && value <= 100)
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :value => value)
            MATCH (u:User {email: $email})
            SET u.ui_vividness = $value;
        END_OF_QUERY
        respond(:ok => true)
    end

    # "Schrift" (profile, new design): six pairs of fonts for headings and
    # text, all with accents and Greek (preview.css, include/fonts-v2). The
    # first is the default; the old design keeps its own choice (u.font).
    UI_FONTS = [
        ['klar', 'Klar', 'Bricolage Grotesque und Atkinson Hyperlegible'],
        ['sachlich', 'Sachlich', 'Inter Tight und Inter'],
        ['buch', 'Buch', 'Literata'],
        ['freundlich', 'Freundlich', 'M PLUS Rounded und Manrope'],
        ['feder', 'Feder', 'Alegreya und Alegreya Sans'],
        ['verspielt', 'Verspielt', 'Comfortaa und Playpen Sans'],
    ]
    UI_FONT_KEYS = UI_FONTS.map(&:first)

    def ui_font
        f = (@session_user || {})[:ui_font]
        UI_FONT_KEYS.include?(f) ? f : UI_FONT_KEYS.first
    end

    post '/api/set_ui_font' do
        require_user!
        data = parse_request_data(:required_keys => [:font], :max_body_length => 64,
                                  :max_value_lengths => {:font => 16})
        assert(UI_FONT_KEYS.include?(data[:font]))
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :font => data[:font])
            MATCH (u:User {email: $email})
            SET u.ui_font = $font;
        END_OF_QUERY
        respond(:ok => true)
    end

    # one tile per pair, each in its own fonts: a heading and a line with accents
    # and Greek; switching applies at once (profil.html, preview.js)
    def design_preview_font_picker_html
        current = ui_font
        tiles = UI_FONTS.map do |key, name, fonts|
            active = key == current
            "<button type='button' class='pv-font-tile' data-font='#{key}' role='radio' aria-checked='#{active}'>" +
                "<span class='pv-font-head'><span class='pv-font-name'>#{name}</span><i class='ti ti-check' aria-hidden='true'></i></span>" +
                "<span class='pv-font-sample' lang='de'>Größe, café, <span lang='el'>Ελληνικά, Αθήνα</span></span>" +
                "<span class='pv-font-families'>#{fonts}</span>" +
            "</button>"
        end.join
        <<~END_OF_HTML
            <div class='pv-fonts'>
                <div class='pv-fonts-label' id='pv_fonts_label'>Schrift</div>
                <div class='pv-font-tiles' role='radiogroup' aria-labelledby='pv_fonts_label'>#{tiles}</div>
            </div>
        END_OF_HTML
    end

    # Marks on /design_palettes: which schemes go into the curated set
    # ('keep' as they are, 'tune' with adjusted colours) and which go ('drop')
    DESIGN_PALETTE_MARKS = %w(keep tune drop)

    post '/api/design_palette_mark' do
        require_admin!
        data = parse_request_data(:required_keys => [:code, :mark], :max_body_length => 256,
                                  :max_value_lengths => {:code => 19, :mark => 8})
        assert(@@color_scheme_info.include?(data[:code]))
        assert((DESIGN_PALETTE_MARKS + ['none']).include?(data[:mark]))
        if data[:mark] == 'none'
            neo4j_query(<<~END_OF_QUERY, :code => data[:code])
                MATCH (p:DesignPaletteMark {code: $code})
                DELETE p;
            END_OF_QUERY
        else
            neo4j_query(<<~END_OF_QUERY, :code => data[:code], :mark => data[:mark], :by => @session_user[:display_name], :ts => Time.now.to_i)
                MERGE (p:DesignPaletteMark {code: $code})
                SET p.mark = $mark, p.by = $by, p.ts = $ts;
            END_OF_QUERY
        end
        respond(:ok => true)
    end

    # Admin page /design_palettes: the new design in every colour scheme, light
    # and dark, sorted by how many accounts use the scheme (counts only), to
    # choose and tune the curated palettes (review/2026-11/redesign.md).
    PALETTE_SAMPLE_SUBJECTS = [['de', 'De'], ['en', 'En'], ['la', 'La'], ['frz', 'Fr'], ['ph', 'Ph'], ['ch', 'Ch'],
                               ['ma', 'Ma'], ['bio', 'Bio'], ['in', 'Inf'], ['ge', 'Ge'], ['ek', 'Ek'], ['pw', 'PW'],
                               ['eth', 'Eth'], ['ku', 'Ku'], ['mu', 'Mu'], ['sp', 'Sp']]

    def design_palettes_html
        require_admin!
        counts = Hash.new(0)
        random = 0
        neo4j_query(<<~END_OF_QUERY).each do |row|
            MATCH (u:User) RETURN u.color_scheme AS s, count(*) AS n
        END_OF_QUERY
            if row['s'].is_a?(String) && row['s'].size >= 19
                counts[row['s'][1, 18]] += row['n']
            else
                random += row['n']
            end
        end
        # COLOR_SCHEME_COLORS is rewritten at startup (main.rb); the codes and
        # names are kept in @@color_scheme_info
        # accounts without a choice of their own have the standard scheme (Sky)
        counts[@@standard_color_scheme[1, 18]] += random
        schemes = @@color_scheme_info.map { |code, info| [code, info[0]] }.sort_by { |code, name| [DesignTokens.curated?(code) ? 0 : 1, -counts[code[1, 18]], name.to_s] }
        names = schemes.to_h
        marks = {}
        neo4j_query(<<~END_OF_QUERY).each { |row| marks[row['code']] = {'mark' => row['mark'], 'by' => row['by'], 'ts' => row['ts']} }
            MATCH (p:DesignPaletteMark)
            RETURN p.code AS code, p.mark AS mark, p.by AS by, p.ts AS ts;
        END_OF_QUERY
        StringIO.open do |io|
            tally = Hash.new(0)
            accounts = Hash.new(0)
            schemes.each do |code, _|
                m = (marks[code] || {})['mark'] || 'none'
                tally[m] += 1
                accounts[m] += counts[code[1, 18]]
            end
            curated_accounts = schemes.select { |code, _| DesignTokens.curated?(code) }.sum { |code, _| counts[code[1, 18]] }
            io.puts "<p class='text-muted'>#{schemes.size} Farbschemata, sortiert nach Nutzung (#{random} Konten ohne eigene Wahl zählen zum Standard Sky). <b>Kuratierte Auswahl: #{DesignTokens::CURATED.size} Schemata, #{curated_accounts} von #{counts.values.sum} Konten.</b> Alle anderen bleiben als eigenes Schema nutzbar; im Profil wird das ähnlichste aus der Auswahl vorgeschlagen.</p>"
            io.puts "<p class='pal-tally'>"
            [['keep', 'Behalten'], ['tune', 'Anpassen'], ['drop', 'Weg'], ['none', 'Offen']].each do |m, label|
                io.puts "<span class='pal-mark-#{m}'>#{label}: <b>#{tally[m]}</b> Schemata, #{accounts[m]} Konten</span>"
            end
            io.puts "</p>"
            shown_rest = false
            io.puts "<h3 class='pal-section'>Kuratierte Auswahl</h3>"
            schemes.each do |code, name|
                curated = DesignTokens.curated?(code)
                if !curated && !shown_rest
                    io.puts "<h3 class='pal-section'>Weitere Schemata (bleiben als eigene nutzbar)</h3>"
                    shown_rest = true
                end
                effective = DesignTokens.effective_scheme(code)
                mark = marks[code] || {}
                io.puts "<div class='pal-row' data-code='#{code}' data-mark='#{mark['mark'] || 'none'}'>"
                io.puts "<div class='pal-head'><b>#{CGI.escapeHTML(name.to_s)}</b>"
                io.puts "<span class='pal-dots'>" + [1, 7, 13].map { |i| "<i style='background: ##{code[i, 6]}'></i>" }.join + "</span>"
                if effective != code
                    io.puts "<span class='pal-tuned'>angepasst <i class='ti ti-chevron-right' aria-hidden='true'></i> " + [1, 7, 13].map { |i| "<i style='background: ##{effective[i, 6]}'></i>" }.join + "</span>"
                end
                io.puts "<span class='pal-count'>#{counts[code[1, 18]]} Konten</span>"
                io.puts "<span class='pal-marks btn-group btn-group-sm' role='group' aria-label='Auswahl für #{CGI.escapeHTML(name.to_s)}'>"
                [['keep', 'Behalten'], ['tune', 'Anpassen'], ['drop', 'Weg']].each do |m, label|
                    active = mark['mark'] == m
                    io.puts "<button type='button' class='btn btn-outline-secondary bu_palette_mark#{active ? ' active' : ''}' data-mark='#{active ? 'none' : m}' aria-pressed='#{active}'>#{label}</button>"
                end
                io.puts "</span></div>"
                if mark['mark']
                    io.puts "<div class='pal-by'>#{CGI.escapeHTML(mark['by'].to_s)}, #{Time.at(mark['ts'].to_i).strftime('%d.%m.%Y')}</div>"
                end
                unless curated
                    key, cname, _ = DesignTokens.closest_curated(code)
                    io.puts "<div class='pal-target'>ähnlich in der Auswahl: <b>#{CGI.escapeHTML(cname)}</b> " + [0, 6, 12].map { |i| "<i style='background: ##{key[i, 6]}'></i>" }.join + "</div>"
                end
                io.puts "<div class='pal-cards'>"
                [false, true].each do |dark|
                    t = DesignTokens.tokens(effective, dark)
                    vars = t.map { |k, v| "#{k}: #{v}" }.join('; ')
                    surface = '#' + DesignTokens::SURFACE[dark]
                    paper = '#' + DesignTokens::PAPER[dark]
                    ink = '#' + DesignTokens::INK[dark]
                    on_subject = dark ? '#0a1222' : '#ffffff'
                    io.puts "<div class='pal-card' style='#{vars}; --paper: #{paper}; --surface: #{surface}; --ink: #{ink}; --on-subject: #{on_subject}'>"
                    io.puts "<div class='pal-band'><span>#{dark ? 'dunkel' : 'hell'}</span></div>"
                    io.puts "<div class='pal-body'>"
                    io.puts "<div class='pal-actions'><span class='pal-btn'>Speichern</span><span class='pal-chip'>Heute</span><span class='pal-link'>Alle Klassen</span></div>"
                    io.puts "<div class='pal-subjects'>" + PALETTE_SAMPLE_SUBJECTS.map { |k, label| "<span style='background: var(--subj-#{k})'>#{label}</span>" }.join + "</div>"
                    io.puts "<div class='pal-agenda'><div class='pal-when'><b>8:00</b><span>8:45</span></div><div class='pal-lesson' style='--c: var(--subj-ma)'><span class='pal-subj'>Ma</span><div><b>Mathematik (6a)</b><small>111</small></div></div></div>"
                    io.puts "<div class='pal-agenda'><div class='pal-when'><b>8:50</b><span>10:20</span></div><div class='pal-lesson' style='--c: var(--subj-in)'><span class='pal-subj'>Inf</span><div><b>Informatik (11)</b><small>223</small></div></div></div>"
                    io.puts "</div></div>"
                end
                io.puts "</div></div>"
            end
            io.string
        end
    end
    # Profile, new design: the curated set comes first (profil.html filters
    # the swatches), a note when one's own scheme is not in it, and a picker
    # for an own scheme – three colours, the new design keeps them readable.
    # colours to pick for one's own scheme: the Cling palette, as in the
    # Hackschule sprite editor (http://clingeverything.com/color-palette),
    # without black and white (weak as scheme colours): 42, six rows of seven
    # on phones
    CLING_COLOURS = Cling::COLOURS

    # light colours get a dark check mark, dark ones a white one
    def cling_light?(hex)
        Cling.light?(hex)
    end

    def design_preview_scheme_picker_html
        code = (@session_user || {})[:color_scheme] || @@standard_color_scheme
        note = ''
        unless DesignTokens.curated?(code)
            name = (@@color_scheme_info[code[0, 19]] || @@color_scheme_info['l' + code[1, 18]] || [])[0]
            key, cname, _ = DesignTokens.closest_curated(code)
            # kept as one's own scheme of three colours (adjustable below)
            mine = name ? "Dein eigenes Farbschema »#{CGI.escapeHTML(name)}«" : 'Dein eigenes Farbschema'
            note = "<p class='pv-scheme-note'>#{mine} besteht aus drei Farben, du kannst sie unten anpassen. Ähnlich in der Auswahl: <b>#{CGI.escapeHTML(cname)}</b>.</p>"
        end
        colours = [1, 7, 13].map { |i| '#' + code[i, 6].to_s }
        <<~END_OF_HTML
            #{note}
            <div class='pv-vividness'>
                <label for='ti_ui_vividness'>Farbigkeit der Fächer und Menüs</label>
                <div class='pv-vividness-row'>
                    <span>ruhig</span>
                    <input type='range' id='ti_ui_vividness' min='0' max='100' step='25' value='#{(ui_vividness * 100).round}' aria-describedby='pv_vividness_hint'>
                    <span>bunt</span>
                </div>
                <div class='pv-vivid-sample' aria-hidden='true'>
                    #{[%w(de De), %w(en En), %w(la La), %w(ma Ma), %w(bio Bio), %w(ge Ge), %w(ku Ku), %w(sp Sp)].map { |k, l| "<span style='background: var(--subj-#{k}); color: var(--subj-#{k}-ink)'>#{l}</span>" }.join}
                </div>
                <p class='text-muted' id='pv_vividness_hint'>Wie weit sich die Farben der Fächer über das Farbspektrum verteilen. Lesbar bleibt es in jeder Stufe.</p>
            </div>
            #{design_preview_subject_colours_html}
            <div class='pv-scheme-own'>
                <div class='pv-scheme-own-head'>
                    <h3>Eigenes Farbschema</h3>
                    <p class='text-muted'>Drei Farben: links, Mitte (Hauptfarbe), rechts. Wähle eine aus und tippe eine Farbe an oder stelle sie mit den Reglern ein; die Pfeile tauschen zwei. Das neue Design macht daraus Akzent- und Fächerfarben, die gut lesbar bleiben.</p>
                </div>
                <div class='pv-scheme-inputs' role='radiogroup' aria-label='Welche Farbe du änderst'>
                    <button type='button' class='pv-scheme-slot' data-slot='left' role='radio' aria-checked='false'><span class='pv-scheme-chip' style='background: #{colours[0]}'></span><span class='pv-scheme-slot-name'>Links</span></button>
                    <button type='button' class='pv-scheme-swap' data-a='left' data-b='main' aria-label='Links und Mitte tauschen'><i class='ti ti-arrows-exchange'></i></button>
                    <button type='button' class='pv-scheme-slot' data-slot='main' role='radio' aria-checked='true'><span class='pv-scheme-chip' style='background: #{colours[1]}'></span><span class='pv-scheme-slot-name'>Mitte</span></button>
                    <button type='button' class='pv-scheme-swap' data-a='main' data-b='right' aria-label='Mitte und rechts tauschen'><i class='ti ti-arrows-exchange'></i></button>
                    <button type='button' class='pv-scheme-slot' data-slot='right' role='radio' aria-checked='false'><span class='pv-scheme-chip' style='background: #{colours[2]}'></span><span class='pv-scheme-slot-name'>Rechts</span></button>
                </div>
                <input type='hidden' id='ti_scheme_left' value='#{colours[0]}'>
                <input type='hidden' id='ti_scheme_main' value='#{colours[1]}'>
                <input type='hidden' id='ti_scheme_right' value='#{colours[2]}'>
                <div class='pv-scheme-strip' aria-hidden='true'></div>
                <div class='pv-cling' role='group' aria-label='Farben zur Auswahl'>
                    #{CLING_COLOURS.map { |hex, name| "<button type='button' class='pv-cling-colour#{cling_light?(hex) ? ' pv-cling-light' : ''}' data-hex='#{hex}' style='--sw: #{hex}; background: #{hex}' title='#{name}' aria-label='#{name}' aria-pressed='false'><i class='ti ti-check' aria-hidden='true'></i></button>" }.join}
                </div>
                <div class='pv-hsl'>
                    <label for='ti_hsl_h'>Farbton</label>
                    <input type='range' id='ti_hsl_h' class='pv-hsl-h' min='0' max='359' step='1'>
                    <label for='ti_hsl_s'>Sättigung</label>
                    <input type='range' id='ti_hsl_s' class='pv-hsl-s' min='0' max='100' step='1'>
                    <label for='ti_hsl_l'>Helligkeit</label>
                    <input type='range' id='ti_hsl_l' class='pv-hsl-l' min='0' max='100' step='1'>
                    <label for='ti_scheme_hex'>Farbcode</label>
                    <input type='text' id='ti_scheme_hex' class='form-control pv-hsl-hex' maxlength='7' spellcheck='false' autocomplete='off' inputmode='text'>
                </div>
                <div class='pv-scheme-actions'>
                    <button type='button' class='btn btn-outline-secondary' id='bu_reverse_own_scheme'><i class='ti ti-repeat'></i>&nbsp;&nbsp;Umdrehen</button>
                    <button type='button' class='btn btn-primary' id='bu_apply_own_scheme'>Übernehmen</button>
                </div>
            </div>
        END_OF_HTML
    end
end
