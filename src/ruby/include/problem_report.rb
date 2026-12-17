# Problem melden: everyone logged in can report a problem from any page – a
# note, the page, the device, and if they want a screenshot of the page (taken
# in the browser with modern-screenshot, include/modern-screenshot.min.js) or a
# picture of their own. It goes by mail to the maintainer, with the reporter as
# Reply-To, so that an answer reaches them. Nothing is stored on the server:
# a screenshot can show private things.
require 'base64'

class Main < Sinatra::Base
    PROBLEM_REPORT_MAX_TEXT = 4000
    PROBLEM_REPORT_MAX_IMAGE = 4 * 1024 * 1024
    PROBLEM_REPORTS_PER_HOUR = 10

    # the hint bubble about »Problem melden« (new design): once »Verstanden«,
    # never again for this person – on every device, after switching accounts
    # (seen: 0 shows one's own hint again – for the tests)
    post '/api/problem_hint_seen' do
        require_user!
        data = parse_request_data(:optional_keys => [:seen], :types => {:seen => Integer}, :max_body_length => 64)
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :ts => data[:seen] == 0 ? nil : Time.now.to_i)
            MATCH (u:User {email: $email})
            SET u.problem_hint_seen = $ts;
        END_OF_QUERY
        respond(:ok => true)
    end

    post '/api/report_problem' do
        require_user!
        data = parse_request_data(:required_keys => [:text, :page], :optional_keys => [:image, :device],
                                  :max_body_length => 6 * 1024 * 1024,
                                  :max_value_lengths => { :text => PROBLEM_REPORT_MAX_TEXT, :page => 300, :device => 400,
                                                          :image => 6 * 1024 * 1024 })
        text = data[:text].strip
        assert(!text.empty?, 'empty report')
        image = problem_report_image(data[:image])
        email = @session_user[:email]
        # a few an hour per person
        @@problem_reports ||= {}
        now = Time.now.to_i
        recent = (@@problem_reports[email] || []).select { |t| t > now - 3600 }
        assert(recent.size < PROBLEM_REPORTS_PER_HOUR, 'too many reports')
        @@problem_reports[email] = recent + [now]

        name = @session_user[:display_name] || email
        page = data[:page].to_s.sub(/[?#].*/, '')
        klasse = @session_user[:klasse] ? ", Klasse #{tr_klasse(@session_user[:klasse])}" : ''
        plain = <<~END_OF_TEXT
            #{text}

            Von: #{name}, #{email}
            Rolle: #{problem_report_role}#{klasse}
            Seite: #{WEB_ROOT}#{page}
            Darstellung: #{@session_user[:dark] ? 'dunkel' : 'hell'}
            Gerät: #{data[:device]}
            Zeit: #{Time.now.strftime('%d.%m.%Y, %H:%M Uhr')}

            Antworten geht direkt an #{name}.#{image ? ' Das Bildschirmfoto hängt an.' : ''}
        END_OF_TEXT
        reply = Mail::Address.new(email)
        reply.display_name = name
        deliver_mail(plain) do
            to WEBSITE_MAINTAINER_EMAIL
            from SMTP_FROM
            reply_to reply.to_s
            subject "Problem gemeldet: #{name}, #{page}"
            add_file(:content_type => "image/#{image[1] == 'png' ? 'png' : 'jpeg'}", :content => image[0], :filename => "bildschirmfoto.#{image[1]}") if image
        end
        respond(:ok => true)
    end

    # [bytes, 'png' | 'jpg'] from a data URL, or nil; only real PNG and JPEG
    def problem_report_image(data_url)
        return nil if data_url.nil? || data_url.empty?
        m = data_url.match(/\Adata:image\/(png|jpeg);base64,([A-Za-z0-9+\/=]+)\z/)
        assert(m, 'image')
        bytes = Base64.strict_decode64(m[2]) rescue nil
        assert(bytes && bytes.bytesize <= PROBLEM_REPORT_MAX_IMAGE, 'image')
        png = bytes.start_with?("\x89PNG\r\n\x1a\n".b)
        jpg = bytes.start_with?("\xFF\xD8\xFF".b)
        assert(m[1] == 'png' ? png : jpg, 'image')
        [bytes, m[1] == 'png' ? 'png' : 'jpg']
    end

    # the maintainer as the dashboard names them officially, in the dative
    # (»an Herrn Dr. …«); the configured name where the address has no account
    def problem_report_to
        info = @@user_info[WEBSITE_MAINTAINER_EMAIL] || {}
        name = info[:display_name_official_dativ].to_s.strip
        name.empty? ? WEBSITE_MAINTAINER_NAME_AKKUSATIV : name
    end

    # not on the monitors (their screens log in, nobody reports there)
    def problem_report_here?
        return false unless user_logged_in?
        return false if (@session_user || {})[:is_monitor]
        !((request.path rescue '') || '').start_with?('/monitor')
    end

    # the role a report is filed under
    def problem_report_role
        return 'Lehrkraft' if teacher_logged_in?
        return 'Schüler:in' if schueler_logged_in?
        return 'Elternvertretung' if gev_logged_in?
        'andere'
    end

    def problem_report_icon(tabler, cls = '')
        "<i class='ti ti-#{tabler}#{cls.empty? ? '' : ' ' + cls}' aria-hidden='true'></i>"
    end

    # the turning icon: Tabler's »loader-2« as SVG – its centre is the box's
    # centre, so it turns on the spot (the font's glyph sits off the middle)
    PROBLEM_REPORT_SPINNER = "<svg class='pr-spin' viewBox='0 0 24 24' fill='none' stroke='currentColor' stroke-width='2' stroke-linecap='round' aria-hidden='true'><path d='M12 3a9 9 0 1 0 9 9'/></svg>"

    # the entry in the navigation (next to the search)
    def problem_report_nav_item
        return '' unless problem_report_here?
        "<li class='nav-item nav-report-item'><a href='#' role='button' id='bu_report_problem' class='nav-link nav-icon' title='Problem melden'><div class='icon'><i class='ti ti-bug'></i></div><span class='nav-report-label'>Problem melden</span></a></li>"
    end

    # the dialog (every page, logged in); in the new design also the bubble
    # that points at the entry
    def problem_report_html
        return '' unless problem_report_here?
        h = ->(x) { CGI.escapeHTML(x.to_s) }
        to = h.(problem_report_to)
        name = h.(@session_user[:display_name] || @session_user[:email])
        email = h.(@session_user[:email])
        # once per account, a bubble that points at the entry (not on the
        # monitors, not on pages without the sidebar)
        hint = new_design_page? && !standalone_page? ? <<~END_OF_HTML : ''
            <div class="pr-bubble" id="pr_hint" role="status" hidden>
                <i class="ti ti-arrow-left pr-bubble-arrow" id="pr_hint_arrow" aria-hidden="true"></i>
                <div class="pr-bubble-text"><b>Das Dashboard sieht jetzt neu aus.</b> <span id="pr_hint_where">Wenn etwas nicht klappt oder fehlt: Hier unter »Problem melden« schreibst du direkt #{to}.</span></div>
                <div class="pr-bubble-buttons">
                    <button type="button" class="btn btn-sm pr-bubble-button" id="bu_pr_hint_ok">Verstanden</button>
                </div>
            </div>
            <script>window.PR_HINT_AUTO = true; window.PR_HINT_SEEN = #{(@session_user || {})[:problem_hint_seen] ? 'true' : 'false'}; window.PR_TO = #{problem_report_to.to_json.gsub('</', '<\\/')};</script>
        END_OF_HTML
        <<~END_OF_HTML
            <style>
                .pr-to { color: var(--pv-muted, #6c757d); margin-bottom: 0.8em; }
                .pr-label { font-weight: 600; margin-bottom: 0.3em; }
                /* the screenshot in full above its tools; pen and eraser draw on a layer of their own */
                .pr-shot { margin-top: 0.9em; }
                .pr-shot-bar { display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem 0.9rem; margin-bottom: 0.5rem; }
                .pr-shot-bar .form-check { margin: 0; }
                .pr-tools { display: inline-flex; gap: 2px; padding: 3px; border-radius: 10px; background: var(--pv-hover, #eef0f3); }
                .pr-tool { display: inline-flex; align-items: center; gap: 0.3rem; border: 0; border-radius: 8px; padding: 0.25rem 0.6rem; background: transparent; color: var(--pv-muted, #5f6368); font-weight: 600; font-size: 0.88rem; cursor: pointer; }
                .pr-tool i { font-size: 1.05rem; }
                .pr-tool.active { background: var(--pv-surface, #fff); color: var(--pv-ink, #212529); box-shadow: 0 1px 3px rgba(0, 0, 0, 0.15); }
                .pr-tool:disabled { opacity: 0.45; cursor: default; }
                .pr-shot-button { display: inline-flex; align-items: center; gap: 0.35rem; }
                .pr-shot-button[hidden], .pr-with-image[hidden], .pr-shot-note[hidden] { display: none; }
                .pr-shot-note { color: var(--pv-ink, #212529); font-size: 0.9em; margin: 0.4em 0 0; }
                .pr-tools-row { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem 0.6rem; margin: 0.6rem 0 0.5rem; }
                .pr-tools-label { font-weight: 600; font-size: 0.9rem; }
                /* touch screens, no tool chosen: how to mark, on the picture */
                .pr-draw-tip { position: absolute; left: 50%; top: 0.6rem; transform: translateX(-50%); max-width: calc(100% - 1.2rem); padding: 0.35rem 0.8rem; border-radius: 999px; background: rgba(20, 24, 29, 0.82); color: #fff; font-size: 0.85rem; font-weight: 600; line-height: 1.3; text-align: center; pointer-events: none; }
                .pr-shot-preview.pr-drawing .pr-draw-tip, .pr-shot-preview.pr-off .pr-draw-tip { display: none; }
                .pr-shot-preview { min-height: 9rem; border-radius: 10px; background: var(--pv-hover, #eef0f3); display: flex; flex-direction: column; gap: 0.45rem; align-items: center; justify-content: center; color: var(--pv-muted, #6c757d); font-size: 0.9em; text-align: center; padding: 0.4em; box-shadow: inset 0 0 0 1px var(--pv-line, #dee2e6); }
                .pr-shot-preview.pr-has-image { padding: 0; background: transparent; box-shadow: none; }
                .pr-canvas { position: relative; display: inline-block; max-width: 100%; line-height: 0; border-radius: 8px; overflow: hidden; box-shadow: 0 0 0 1px var(--pv-line, #dee2e6), 0 4px 14px rgba(0, 0, 0, 0.12); }
                .pr-canvas canvas { display: block; }
                #pr_base { max-width: 100%; max-height: min(40vh, calc(100vh - 32rem)); width: auto; height: auto; }
                #pr_draw { position: absolute; inset: 0; width: 100%; height: 100%; touch-action: pan-y; }
                /* a tool chosen: the finger draws (else it scrolls the dialog) */
                .pr-shot-preview.pr-drawing #pr_draw { touch-action: none; cursor: crosshair; }
                .pr-shot-preview.pr-off .pr-canvas { opacity: 0.25; }
                .pr-shot-preview.pr-off #pr_draw { pointer-events: none; }
                /* the dialog lies outside the page's container: calm like the page's secondary buttons */
                .ui-preview #problemReportModal .modal-body .btn-secondary { background-color: var(--pv-hover); border-color: var(--pv-line); color: var(--pv-ink); }
                .pr-spin { display: block; flex: none; width: 1.8rem; height: 1.8rem; transform-origin: 50% 50%; color: var(--acc, #1a73e8); animation: pr-spin 0.9s linear infinite; }
                /* above the open dialog (.modal: 8100) – it was hidden behind it */
                /* while the picture is taken (before the dialog, the page held up for a
                   moment): the page dimmed, a card that says so – the turning runs in
                   the browser's compositor, also while the page is busy */
                .pr-taking { position: fixed; inset: 0; z-index: 8200; display: flex; align-items: center; justify-content: center; padding: 1rem; background: rgba(15, 18, 22, 0.35); }
                .pr-taking[hidden] { display: none; }
                .pr-taking-card { display: flex; align-items: center; gap: 0.9rem; max-width: 24rem; padding: 1rem 1.3rem; border-radius: 16px; background: var(--pv-surface, #fff); color: var(--pv-ink, #212529); box-shadow: 0 14px 44px rgba(0, 0, 0, 0.28); }
                .pr-taking-card b { display: block; }
                .pr-taking-card span { color: var(--pv-muted, #5f6368); font-size: 0.92em; }
                .pr-taking .pr-spin { width: 2rem; height: 2rem; will-change: transform; }
                @keyframes pr-spin { to { transform: rotate(360deg); } }
                @media (prefers-reduced-motion: reduce) { .pr-spin { animation-duration: 2.5s; } }
                .pr-hint { color: var(--pv-muted, #6c757d); font-size: 0.88em; margin: 0.35em 0 0; }
                .pr-thanks { font-weight: 600; }
                .pr-thanks[hidden], .pr-form[hidden], .pr-bubble[hidden] { display: none; }
                @media (max-width: 575px) { #pr_base { max-height: none; width: 100%; } .pr-canvas { display: block; } }
                .pr-bubble { position: fixed; z-index: 8030; width: min(22rem, calc(100vw - 1.5rem)); display: flex; flex-wrap: wrap; align-items: flex-start; gap: 0.6rem 0.7rem; padding: 0.85rem 0.95rem; border-radius: 16px; background: var(--pv-surface, #fff); color: var(--pv-ink, #212529); box-shadow: 0 14px 44px rgba(0, 0, 0, 0.24), 0 0 0 2px var(--acc, #1a73e8); }
                .pr-bubble-arrow { flex: none; font-size: 1.5rem; line-height: 1; color: var(--acc, #1a73e8); animation: pr-nudge 1.2s ease-in-out infinite; }
                .pr-bubble.pr-bubble-below .pr-bubble-arrow { order: 3; margin-left: auto; }
                @keyframes pr-nudge { 50% { transform: translateX(-4px); } }
                .pr-bubble.pr-bubble-below .pr-bubble-arrow { animation-name: pr-nudge-down; }
                @keyframes pr-nudge-down { 50% { transform: translateY(4px); } }
                .pr-bubble-text { flex: 1 1 12rem; line-height: 1.4; }
                .pr-bubble-buttons { flex: 1 1 100%; display: flex; gap: 0.5rem; justify-content: flex-end; }
                .pr-bubble .pr-bubble-button { background: color-mix(in srgb, var(--pv-ink, #212529) 7%, transparent); border: 1px solid color-mix(in srgb, var(--pv-ink, #212529) 16%, transparent); color: var(--pv-ink, #212529); font-weight: 600; border-radius: 10px; }
                .pr-bubble .pr-bubble-button:hover { background: color-mix(in srgb, var(--pv-ink, #212529) 12%, transparent); }
                @media (prefers-reduced-motion: reduce) { .pr-bubble-arrow { animation: none; } }
            </style>
            <div class="modal" id="problemReportModal" tabindex="-1" role="dialog" aria-labelledby="problemReportTitle">
                <div class="modal-dialog modal-lg" role="document">
                    <div class="modal-content">
                        <div class="modal-header"><h5 class="modal-title" id="problemReportTitle">Problem melden</h5></div>
                        <div class="modal-body">
                            <div class="pr-form" id="pr_form">
                                <p class="pr-to">Von #{name} an #{to}. Die Antwort kommt per E-Mail an #{email}.</p>
                                <label class="pr-label" for="ti_problem_text">Was ist passiert?</label>
                                <textarea class="form-control" id="ti_problem_text" rows="3" maxlength="#{PROBLEM_REPORT_MAX_TEXT}" placeholder="Was wolltest du tun, und was ist stattdessen passiert?"></textarea>
                                <div class="pr-shot">
                                    <div class="pr-shot-bar">
                                        <button type="button" class="btn btn-secondary btn-sm pr-shot-button" id="bu_problem_shot">#{problem_report_icon('camera')} Bildschirmfoto anhängen</button>
                                        <button type="button" class="btn btn-secondary btn-sm pr-shot-button" id="bu_problem_file">#{problem_report_icon('photo')} Anderes Bild</button>
                                        <button type="button" class="btn btn-secondary btn-sm pr-shot-button" id="bu_problem_noshot" hidden>#{problem_report_icon('x')} Bild entfernen</button>
                                        <input type="file" id="ti_problem_file" accept="image/png,image/jpeg,image/*" hidden>
                                    </div>
                                    <p class="pr-hint">Ein Bildschirmfoto zeigt, was gerade auf der Seite steht. Häng es nur an, wenn nichts Privates darauf ist.</p>
                                    <p class="pr-shot-note" id="pr_shot_note" hidden></p>
                                    <div class="pr-with-image" id="pr_with_image" hidden>
                                        <div class="pr-tools-row">
                                            <span class="pr-tools-label">Markieren:</span>
                                            <div class="pr-tools" role="group" aria-label="Auf dem Bild markieren">
                                                <button type="button" class="pr-tool active" id="bu_pr_pen" aria-pressed="true" title="Stift: zeig, wo das Problem ist">#{problem_report_icon('pencil')}<span>Stift</span></button>
                                                <button type="button" class="pr-tool" id="bu_pr_eraser" aria-pressed="false" title="Radierer: löscht nur, was du gemalt hast">#{problem_report_icon('eraser')}<span>Radierer</span></button>
                                                <button type="button" class="pr-tool" id="bu_pr_undo" title="Rückgängig" disabled>#{problem_report_icon('arrow-back-up')}<span>Rückgängig</span></button>
                                            </div>
                                        </div>
                                        <div class="pr-shot-preview pr-has-image" id="pr_shot_preview"></div>
                                    </div>
                                </div>
                            </div>
                            <p class="pr-thanks" id="pr_thanks" hidden>Danke! Deine Meldung ist bei #{to} angekommen. Eine Antwort bekommst du per E-Mail an #{email}.</p>
                            <div class="api_messages" style="display: none;"></div>
                        </div>
                        <div class="modal-footer">
                            <button type="button" class="btn btn-secondary" data-dismiss="modal" id="bu_problem_close">Abbrechen</button>
                            <button type="button" class="btn btn-primary" id="bu_send_problem">Senden</button>
                        </div>
                    </div>
                </div>
            </div>
            <div class="pr-taking" id="pr_taking" role="status" aria-live="polite" hidden><div class="pr-taking-card">#{PROBLEM_REPORT_SPINNER}<div><b>Einen Moment …</b><span>Das Bildschirmfoto wird aufgenommen, gleich geht es weiter.</span></div></div></div>
            #{hint}
            <script>
                window.addEventListener('load', function () {
                    var modal = $('#problemReportModal');
                    var shot = null;
                    var MAX_SIDE = 2000;
                    // phones: the "Mehr" sheet was open – it stays out of the picture
                    var without_menu = false;
                    // touch screens: no tool at first, the finger scrolls; a mouse: the pen
                    var COARSE = !!(window.matchMedia && window.matchMedia('(pointer: coarse)').matches);
                    var base = null, draw = null, tool = COARSE ? null : 'pen', undo = [];
                    function set_undo() { document.getElementById('bu_pr_undo').disabled = !undo.length; }
                    // a picture: in full on a canvas, a second one above it to draw on;
                    // none: the buttons to take or choose one (and why not, if it failed)
                    function set_shot(data_url, note) {
                        shot = data_url;
                        base = draw = null;
                        undo = [];
                        set_undo();
                        var box = document.getElementById('pr_shot_preview');
                        box.textContent = '';
                        box.classList.toggle('pr-drawing', !!tool);
                        document.getElementById('pr_with_image').hidden = !data_url;
                        document.getElementById('bu_problem_shot').hidden = !!data_url;
                        document.getElementById('bu_problem_noshot').hidden = !data_url;
                        var n = document.getElementById('pr_shot_note');
                        n.textContent = note || '';
                        n.hidden = !note;
                        if (!data_url) return;
                        var img = new Image();
                        img.onload = function () {
                            if (shot !== data_url) return;
                            var wrap = document.createElement('div');
                            wrap.className = 'pr-canvas';
                            base = document.createElement('canvas');
                            base.id = 'pr_base';
                            base.width = img.naturalWidth;
                            base.height = img.naturalHeight;
                            base.getContext('2d').drawImage(img, 0, 0);
                            base.setAttribute('role', 'img');
                            base.setAttribute('aria-label', 'Bildschirmfoto');
                            draw = document.createElement('canvas');
                            draw.id = 'pr_draw';
                            draw.width = img.naturalWidth;
                            draw.height = img.naturalHeight;
                            wrap.appendChild(base);
                            wrap.appendChild(draw);
                            if (COARSE) {
                                var tip = document.createElement('span');
                                tip.className = 'pr-draw-tip';
                                tip.textContent = 'Tipp auf »Stift« und zeig, wo das Problem ist.';
                                wrap.appendChild(tip);
                            }
                            box.appendChild(wrap);
                            drawing(draw);
                        };
                        img.src = data_url;
                    }
                    // pen (red) and eraser (takes away only what was drawn), the
                    // same width on screen whatever the picture's size
                    function drawing(c) {
                        var ctx = c.getContext('2d');
                        var last = null;
                        var at = function (e) {
                            var r = c.getBoundingClientRect();
                            return { x: (e.clientX - r.left) * c.width / r.width, y: (e.clientY - r.top) * c.height / r.height, f: c.width / r.width };
                        };
                        c.addEventListener('pointerdown', function (e) {
                            if (!tool) return;
                            e.preventDefault();
                            c.setPointerCapture(e.pointerId);
                            undo.push(ctx.getImageData(0, 0, c.width, c.height));
                            if (undo.length > 20) undo.shift();
                            set_undo();
                            last = at(e);
                            ctx.globalCompositeOperation = tool === 'eraser' ? 'destination-out' : 'source-over';
                            ctx.strokeStyle = '#e5484d';
                            ctx.lineCap = ctx.lineJoin = 'round';
                            ctx.lineWidth = (tool === 'eraser' ? 26 : 5) * last.f;
                            ctx.beginPath();
                            ctx.moveTo(last.x, last.y);
                            ctx.lineTo(last.x + 0.01, last.y);
                            ctx.stroke();
                        });
                        c.addEventListener('pointermove', function (e) {
                            if (!last) return;
                            var p = at(e);
                            ctx.beginPath();
                            ctx.moveTo(last.x, last.y);
                            ctx.lineTo(p.x, p.y);
                            ctx.stroke();
                            last = p;
                        });
                        var end = function () { last = null; };
                        c.addEventListener('pointerup', end);
                        c.addEventListener('pointercancel', end);
                    }
                    function pick_tool(t) {
                        // touch screens: the same tool again puts it away (scrolling again)
                        if (COARSE && t && t === tool) t = null;
                        tool = t;
                        document.getElementById('pr_shot_preview').classList.toggle('pr-drawing', !!t);
                        [['bu_pr_pen', 'pen'], ['bu_pr_eraser', 'eraser']].forEach(function (x) {
                            var b = document.getElementById(x[0]);
                            b.classList.toggle('active', x[1] === t);
                            b.setAttribute('aria-pressed', x[1] === t ? 'true' : 'false');
                        });
                    }
                    document.getElementById('bu_pr_pen').addEventListener('click', function () { pick_tool('pen'); });
                    document.getElementById('bu_pr_eraser').addEventListener('click', function () { pick_tool('eraser'); });
                    document.getElementById('bu_pr_undo').addEventListener('click', function () {
                        if (!draw || !undo.length) return;
                        draw.getContext('2d').putImageData(undo.pop(), 0, 0);
                        set_undo();
                    });
                    // the picture as sent: the screenshot with what was drawn on it
                    function picture() {
                        if (!shot) return '';
                        if (!base) return shot;
                        var c = document.createElement('canvas');
                        c.width = base.width;
                        c.height = base.height;
                        var ctx = c.getContext('2d');
                        ctx.drawImage(base, 0, 0);
                        ctx.drawImage(draw, 0, 0);
                        return c.toDataURL('image/jpeg', 0.85);
                    }
                    // a picture as JPEG, at most 2000 px on its longer side (also
                    // leaves out what a photo knows besides: place, camera)
                    function as_jpeg(source, w, h) {
                        var f = Math.min(1, MAX_SIDE / Math.max(w, h));
                        var c = document.createElement('canvas');
                        c.width = Math.round(w * f);
                        c.height = Math.round(h * f);
                        var ctx = c.getContext('2d');
                        ctx.fillStyle = '#fff';
                        ctx.fillRect(0, 0, c.width, c.height);
                        ctx.drawImage(source, 0, 0, c.width, c.height);
                        return c.toDataURL('image/jpeg', 0.85);
                    }
                    function load_library(done) {
                        if (window.modernScreenshot) { done(); return; }
                        var s = document.createElement('script');
                        s.src = '/include/modern-screenshot.min.js';
                        s.onload = done;
                        s.onerror = function () { set_shot(null, 'Ein Bildschirmfoto ging hier nicht. Du kannst ein Bild wählen, zum Beispiel eines, das du selbst gemacht hast.'); if (window.pr_shot_done) window.pr_shot_done(); };
                        document.head.appendChild(s);
                    }
                    // what is on the screen, without this dialog
                    function take_shot(done) {
                        done = done || function () {};
                        var w = window.innerWidth, h = window.innerHeight, y = window.scrollY || 0;
                        // with the page's fonts loaded (else lines measure differently and wrap)
                        var fonts = document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve();
                        load_library(function () { fonts.then(function () {
                            window.modernScreenshot.domToCanvas(document.body, {
                                width: w, height: h, backgroundColor: getComputedStyle(document.body).backgroundColor || '#fff',
                                // shifted up by the scrolling; the page's box at least as high as
                                // scrolling plus window, or it cuts off what lies below
                                style: { marginTop: (-y) + 'px', minHeight: (y + h) + 'px' },
                                // the copy measures text a hair differently: buttons keep to one line
                                onCloneNode: function (clone) {
                                    var st = document.createElement('style');
                                    st.textContent = 'button, .btn, .nav-link, .badge { white-space: nowrap !important; }';
                                    clone.appendChild(st);
                                },
                                // fetching and encoding images and fonts in a worker, not on the page
                                workerUrl: '/include/modern-screenshot-worker.js', workerNumber: 1,
                                filter: function (node) {
                                    // what the page hides stays hidden (the search's panel is »hidden«
                                    // and »show« at once – the copy would draw it)
                                    if (node.hidden) return false;
                                    // only what is in the window: copying the rest (long lists, the
                                    // week's other days) only holds the page up longer
                                    if (node.nodeType === 1 && node !== document.body && node.getBoundingClientRect) {
                                        var r = node.getBoundingClientRect();
                                        if ((r.width || r.height) && (r.bottom < -40 || r.top > h + 40 || r.right < -40 || r.left > w + 40)) return false;
                                    }
                                    if (without_menu && (node.id === 'navbarTogglerDemo02' || (node.classList && node.classList.contains('pv-menu-veil')))) return false;
                                    return !(node.classList && (node.classList.contains('modal') || node.classList.contains('modal-backdrop') || node.classList.contains('pr-bubble') || node.classList.contains('pr-taking')));
                                },
                            }).then(function (canvas) {
                                set_shot(as_jpeg(canvas, canvas.width, canvas.height));
                                done();
                            }).catch(function () {
                                set_shot(null, 'Ein Bildschirmfoto ging hier nicht. Du kannst ein Bild wählen, zum Beispiel eines, das du selbst gemacht hast.');
                                done();
                            });
                        }); });
                    }
                    function open_report() {
                        if (window.pv_menu_hide_now) window.pv_menu_hide_now();
                        document.getElementById('pr_form').hidden = false;
                        document.getElementById('pr_thanks').hidden = true;
                        document.getElementById('bu_send_problem').hidden = false;
                        document.getElementById('bu_problem_close').textContent = 'Abbrechen';
                        tool = null;
                        pick_tool(COARSE ? null : 'pen');
                        set_shot(null);
                        modal.modal('show');
                    }
                    // the screenshot, when asked for: copying the page holds it up for a
                    // moment – a card says so, nobody types meanwhile; the dialog stays
                    // out of the picture
                    function screenshot() {
                        if (taking) return;
                        taking = true;
                        var note = document.getElementById('pr_taking');
                        note.hidden = false;
                        var finished = false;
                        var done = window.pr_shot_done = function () {
                            if (finished) return;
                            finished = true;
                            taking = false;
                            note.hidden = true;
                        };
                        // the card on the screen before the page is held up (two frames); never longer than 15 s
                        requestAnimationFrame(function () { requestAnimationFrame(function () { setTimeout(function () { take_shot(done); }, 0); }); });
                        setTimeout(done, 15000);
                    }
                    document.getElementById('bu_problem_shot').addEventListener('click', function (e) { e.currentTarget.blur(); screenshot(); });
                    document.getElementById('bu_problem_noshot').addEventListener('click', function (e) {
                        e.currentTarget.blur();
                        set_shot(null);
                        document.getElementById('bu_problem_shot').focus();
                    });
                    var taking = false;
                    window.pv_open_problem_report = open_report;
                    $(document).on('click', '#bu_report_problem, .bu-report-problem', function (e) {
                        e.preventDefault();
                        open_report();
                    });
                    modal.on('shown.bs.modal', function () { document.getElementById('ti_problem_text').focus(); });
                    document.getElementById('bu_problem_file').addEventListener('click', function () {
                        document.getElementById('ti_problem_file').click();
                    });
                    document.getElementById('ti_problem_file').addEventListener('change', function (e) {
                        var file = e.currentTarget.files[0];
                        e.currentTarget.value = '';
                        if (!file) return;
                        var url = URL.createObjectURL(file);
                        var img = new Image();
                        img.onload = function () {
                            set_shot(as_jpeg(img, img.naturalWidth, img.naturalHeight));
                            URL.revokeObjectURL(url);
                        };
                        img.onerror = function () { set_shot(null, 'Dieses Bild lässt sich nicht öffnen.'); };
                        img.src = url;
                    });
                    document.getElementById('bu_send_problem').addEventListener('click', function (e) {
                        var text = document.getElementById('ti_problem_text').value.trim();
                        if (!text) { document.getElementById('ti_problem_text').focus(); return; }
                        var button = e.currentTarget;
                        button.disabled = true;
                        api_call('/api/report_problem', {
                            text: text,
                            page: location.pathname,
                            device: window.innerWidth + '×' + window.innerHeight + ', ' + navigator.userAgent.slice(0, 300),
                            image: shot ? picture() : '',
                        }, function (data) {
                            button.disabled = false;
                            if (!data.success) return;
                            document.getElementById('ti_problem_text').value = '';
                            document.getElementById('pr_form').hidden = true;
                            document.getElementById('pr_thanks').hidden = false;
                            button.hidden = true;
                            document.getElementById('bu_problem_close').textContent = 'Schließen';
                        });
                    });
                    // the new design: once, from the switch on, a bubble at the entry –
                    // in the sidebar (desktop, tablet) or above "Mehr" (phones)
                    var hint = document.getElementById('pr_hint');
                    if (hint) {
                        var KEY = 'pv_problem_hint_switch';
                        var visible = function (el) { if (!el) return null; var r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0 ? r : null; };
                        var place = function () {
                            if (hint.hidden) return;
                            var entry = visible(document.getElementById('bu_report_problem'));
                            var more = visible(document.getElementById('bu_pv_more'));
                            var arrow = document.getElementById('pr_hint_arrow');
                            var where = document.getElementById('pr_hint_where');
                            hint.style.left = hint.style.top = hint.style.bottom = '';
                            if (entry && entry.left < window.innerWidth / 2) {
                                // beside the entry in the sidebar, the arrow pointing at it
                                hint.classList.remove('pr-bubble-below');
                                arrow.className = 'ti ti-arrow-left pr-bubble-arrow';
                                where.textContent = 'Wenn etwas nicht klappt oder fehlt: Hier unter »Problem melden« schreibst du direkt ' + window.PR_TO + '.';
                                var h = hint.offsetHeight;
                                hint.style.left = (entry.right + 12) + 'px';
                                hint.style.top = Math.max(8, Math.min(window.innerHeight - h - 8, entry.top + entry.height / 2 - 20)) + 'px';
                            } else {
                                // above "Mehr" (phones), the arrow pointing down at it
                                hint.classList.add('pr-bubble-below');
                                arrow.className = 'ti ti-arrow-down pr-bubble-arrow';
                                where.textContent = 'Wenn etwas nicht klappt oder fehlt: Unter »Mehr« findest du »Problem melden« und schreibst direkt ' + window.PR_TO + '.';
                                var w = hint.offsetWidth;
                                var x = more ? more.left + more.width / 2 - w + 28 : (window.innerWidth - w) / 2;
                                hint.style.left = Math.max(8, Math.min(window.innerWidth - w - 8, x)) + 'px';
                                hint.style.bottom = (more ? window.innerHeight - more.top + 10 : 16) + 'px';
                            }
                        };
                        // remembered with the account (switching accounts and logging
                        // out clear the browser's storage), and here for this page
                        var done = function () {
                            hint.hidden = true;
                            try { localStorage.setItem(KEY, '1'); } catch (err) {}
                            fetch('/api/problem_hint_seen', { method: 'POST', credentials: 'same-origin',
                                headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(function () {});
                        };
                        // shows the bubble (tests call it directly; the page from the day on)
                        window.pv_show_problem_hint = function () {
                            hint.hidden = false;
                            place();
                        };
                        window.pv_problem_hint_auto = function () {
                            var seen = !!window.PR_HINT_SEEN;
                            try { seen = seen || localStorage.getItem(KEY) === '1'; } catch (err) {}
                            if (!seen) window.pv_show_problem_hint();
                        };
                        window.addEventListener('resize', place);
                        document.getElementById('bu_pr_hint_ok').addEventListener('click', done);
                        if (window.PR_HINT_AUTO) setTimeout(window.pv_problem_hint_auto, 600);
                    }
                });
            </script>
        END_OF_HTML
    end
end
