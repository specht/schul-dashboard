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
            Rolle: #{design_feedback_role}#{klasse}
            Seite: #{WEB_ROOT}#{page}
            Design: #{ui_preview? ? 'neu' : 'alt'}, #{@session_user[:dark] ? 'dunkel' : 'hell'}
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

    # the entry in the navigation (next to the search)
    def problem_report_nav_item
        return '' unless user_logged_in?
        "<li class='nav-item nav-report-item'><a href='#' role='button' id='bu_report_problem' class='nav-link nav-icon' title='Problem melden'><div class='icon'><i class='fa fa-bug'></i></div><span class='nav-report-label'>Problem melden</span></a></li>"
    end

    # the dialog (every page, logged in); in the new design also the bubble
    # that points at the entry
    def problem_report_html
        return '' unless user_logged_in?
        h = ->(x) { CGI.escapeHTML(x.to_s) }
        to = h.(problem_report_to)
        name = h.(@session_user[:display_name] || @session_user[:email])
        email = h.(@session_user[:email])
        # the new design: once, from the day of the switch on, a bubble that
        # points at the entry (also for those who had the new design before)
        hint = ui_preview? ? <<~END_OF_HTML : ''
            <div class="pr-bubble" id="pr_hint" role="status" hidden>
                <i class="ti ti-arrow-left pr-bubble-arrow" id="pr_hint_arrow" aria-hidden="true"></i>
                <div class="pr-bubble-text"><b>Das Dashboard sieht jetzt neu aus.</b> <span id="pr_hint_where">Wenn etwas nicht klappt oder fehlt: Hier unter »Problem melden« schreibst du direkt #{to}.</span></div>
                <div class="pr-bubble-buttons">
                    <button type="button" class="btn btn-sm pr-bubble-button" id="bu_pr_hint_ok">Verstanden</button>
                </div>
            </div>
            <script>window.PR_HINT_AUTO = #{Main.new_design_for_all? ? 'true' : 'false'}; window.PR_TO = #{problem_report_to.to_json.gsub('</', '<\\/')};</script>
        END_OF_HTML
        <<~END_OF_HTML
            <style>
                .pr-to { margin-bottom: 0.3em; }
                .pr-from { color: var(--pv-muted, #6c757d); margin-bottom: 0.9em; }
                .pr-label { font-weight: 600; margin-bottom: 0.3em; }
                .pr-shot { display: flex; gap: 1em; align-items: flex-start; margin-top: 0.9em; }
                .pr-shot-preview { flex: none; width: 11rem; aspect-ratio: 4 / 3; border-radius: 10px; overflow: hidden; background: var(--pv-hover, #eef0f3); display: flex; align-items: center; justify-content: center; color: var(--pv-muted, #6c757d); font-size: 0.85em; text-align: center; padding: 0.4em; box-shadow: inset 0 0 0 1px var(--pv-line, #dee2e6); }
                .pr-shot-preview { flex-direction: column; gap: 0.45rem; }
                /* the dialog lies outside the page's container: calm like the page's secondary buttons */
                .ui-preview #problemReportModal .modal-body .btn-secondary { background-color: var(--pv-hover); border-color: var(--pv-line); color: var(--pv-ink); }
                .pr-spin { font-size: 1.7rem; line-height: 1; color: var(--acc, #1a73e8); animation: pr-spin 0.9s linear infinite; }
                @keyframes pr-spin { to { transform: rotate(360deg); } }
                @media (prefers-reduced-motion: reduce) { .pr-spin { animation-duration: 2.5s; } }
                .pr-shot-preview img { width: 100%; height: 100%; object-fit: cover; object-position: top left; }
                .pr-shot-preview.pr-off img { opacity: 0.25; }
                .pr-shot-side { min-width: 0; }
                .pr-shot-side .form-check { margin-bottom: 0.3em; }
                .pr-hint { color: var(--pv-muted, #6c757d); font-size: 0.88em; margin-bottom: 0.5em; }
                .pr-thanks { font-weight: 600; }
                .pr-thanks[hidden], .pr-form[hidden], .pr-bubble[hidden] { display: none; }
                @media (max-width: 575px) { .pr-shot { flex-direction: column; } .pr-shot-preview { width: 100%; aspect-ratio: auto; height: 9rem; } }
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
                <div class="modal-dialog" role="document">
                    <div class="modal-content">
                        <div class="modal-header"><h5 class="modal-title" id="problemReportTitle">Problem melden</h5></div>
                        <div class="modal-body">
                            <div class="pr-form" id="pr_form">
                                <p class="pr-to">Deine Meldung geht an #{to}, die Antwort kommt per E-Mail.</p>
                                <p class="pr-from">Von: #{name}, #{email}</p>
                                <label class="pr-label" for="ti_problem_text">Was ist passiert?</label>
                                <textarea class="form-control" id="ti_problem_text" rows="4" maxlength="#{PROBLEM_REPORT_MAX_TEXT}" placeholder="Was wolltest du tun, und was ist stattdessen passiert?"></textarea>
                                <div class="pr-shot">
                                    <div class="pr-shot-preview" id="pr_shot_preview" aria-live="polite"><i class="ti ti-loader-2 pr-spin" aria-hidden="true"></i><span id="pr_shot_state">Bildschirmfoto wird aufgenommen …</span></div>
                                    <div class="pr-shot-side">
                                        <div class="form-check">
                                            <input class="form-check-input" type="checkbox" id="ti_problem_shot" checked disabled>
                                            <label class="form-check-label" for="ti_problem_shot">Bildschirmfoto mitschicken</label>
                                        </div>
                                        <p class="pr-hint">Darauf ist zu sehen, was gerade auf der Seite steht. Nimm das Häkchen heraus, wenn etwas Privates darauf ist.</p>
                                        <button type="button" class="btn btn-secondary btn-sm" id="bu_problem_file">Anderes Bild wählen</button>
                                        <input type="file" id="ti_problem_file" accept="image/png,image/jpeg,image/*" hidden>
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
            #{hint}
            <script>
                window.addEventListener('load', function () {
                    var modal = $('#problemReportModal');
                    var shot = null;
                    var MAX_SIDE = 1600;
                    // busy: the picture is being taken (a turning icon above the text)
                    function set_shot(data_url, text, busy) {
                        shot = data_url;
                        var box = document.getElementById('pr_shot_preview');
                        box.textContent = '';
                        box.setAttribute('aria-busy', busy ? 'true' : 'false');
                        if (busy) {
                            var spin = document.createElement('i');
                            spin.className = 'ti ti-loader-2 pr-spin';
                            spin.setAttribute('aria-hidden', 'true');
                            box.appendChild(spin);
                        }
                        if (data_url) {
                            var img = document.createElement('img');
                            img.src = data_url;
                            img.alt = 'Bildschirmfoto';
                            box.appendChild(img);
                        } else {
                            var s = document.createElement('span');
                            s.textContent = text || 'Kein Bild';
                            box.appendChild(s);
                        }
                        var check = document.getElementById('ti_problem_shot');
                        check.disabled = !data_url;
                        check.checked = !!data_url;
                        box.classList.remove('pr-off');
                    }
                    // a picture as JPEG, at most 1600 px on its longer side (also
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
                        return c.toDataURL('image/jpeg', 0.82);
                    }
                    function load_library(done) {
                        if (window.modernScreenshot) { done(); return; }
                        var s = document.createElement('script');
                        s.src = '/include/modern-screenshot.min.js';
                        s.onload = done;
                        s.onerror = function () { set_shot(null, 'Kein Bildschirmfoto möglich – du kannst ein Bild wählen.'); };
                        document.head.appendChild(s);
                    }
                    // what is on the screen, without this dialog
                    function take_shot() {
                        set_shot(null, 'Bildschirmfoto wird aufgenommen …', true);
                        var w = window.innerWidth, h = window.innerHeight, y = window.scrollY || 0;
                        load_library(function () {
                            window.modernScreenshot.domToCanvas(document.body, {
                                width: w, height: h, backgroundColor: getComputedStyle(document.body).backgroundColor || '#fff',
                                // shifted up by the scrolling; the page's box at least as high as
                                // scrolling plus window, or it cuts off what lies below
                                style: { marginTop: (-y) + 'px', minHeight: (y + h) + 'px' },
                                filter: function (node) {
                                    return !(node.classList && (node.classList.contains('modal') || node.classList.contains('modal-backdrop') || node.classList.contains('pr-bubble')));
                                },
                            }).then(function (canvas) {
                                set_shot(as_jpeg(canvas, canvas.width, canvas.height));
                            }).catch(function () {
                                set_shot(null, 'Kein Bildschirmfoto möglich – du kannst ein Bild wählen.');
                            });
                        });
                    }
                    function open_report() {
                        if (window.pv_menu_hide_now) window.pv_menu_hide_now();
                        document.getElementById('pr_form').hidden = false;
                        document.getElementById('pr_thanks').hidden = true;
                        document.getElementById('bu_send_problem').hidden = false;
                        document.getElementById('bu_problem_close').textContent = 'Abbrechen';
                        modal.modal('show');
                        take_shot();
                    }
                    window.pv_open_problem_report = open_report;
                    $(document).on('click', '#bu_report_problem, .bu-report-problem', function (e) {
                        e.preventDefault();
                        open_report();
                    });
                    modal.on('shown.bs.modal', function () { document.getElementById('ti_problem_text').focus(); });
                    document.getElementById('ti_problem_shot').addEventListener('change', function (e) {
                        document.getElementById('pr_shot_preview').classList.toggle('pr-off', !e.currentTarget.checked);
                    });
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
                            image: document.getElementById('ti_problem_shot').checked && shot ? shot : '',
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
                        var done = function () {
                            hint.hidden = true;
                            try { localStorage.setItem(KEY, '1'); } catch (err) {}
                        };
                        // shows the bubble (tests call it directly; the page from the day on)
                        window.pv_show_problem_hint = function () {
                            hint.hidden = false;
                            place();
                        };
                        window.pv_problem_hint_auto = function () {
                            var seen = false;
                            try { seen = localStorage.getItem(KEY) === '1'; } catch (err) {}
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
