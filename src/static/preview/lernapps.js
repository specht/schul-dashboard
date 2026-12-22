// Lern-Apps (lernapps.html for teachers and students, lernapps_admin.html
// for the review): what the pages show the same way – the status in words,
// the facts of a registration as labelled lines, the steps for a deploy key,
// the state of an app's address, the apps by subject.
// Everything from the server goes in as text (textContent), never as HTML.
(function () {
    var STATUS = {
        'angemeldet': 'Wartet auf Prüfung',
        'zurückgegeben': 'Zurückgegeben',
        'aktiv': 'Freigegeben',
    };

    function el(tag, cls, text) {
        var e = document.createElement(tag);
        if (cls) e.className = cls;
        if (text !== undefined && text !== null) e.textContent = text;
        return e;
    }

    function link(href, text) {
        var a = el('a', null, text || href);
        a.href = href;
        a.target = '_blank';
        a.rel = 'noopener noreferrer';
        return a;
    }

    // »17.12.2026«
    function date(ts) {
        if (!ts) return '';
        var d = new Date(ts * 1000);
        return d.getDate() + '.' + (d.getMonth() + 1) + '.' + d.getFullYear();
    }

    function host_of(repo) {
        try { return new URL(repo).hostname; } catch (e) { return ''; }
    }

    function address(app, domain) {
        return app.id + '.' + domain;
    }

    function level_label(level, levels) {
        if (level === null || level === undefined) return 'aus lernapp.json, sobald geprüft';
        var info = levels[level] || levels[String(level)];
        return 'Stufe ' + level + (info ? ': ' + info.name : '');
    }

    function capabilities_label(list, capabilities) {
        var names = (list || []).map(function (c) { return capabilities[c]; }).filter(Boolean);
        return names.length ? names.join(', ') : 'keine';
    }

    // [[label, text or node], …] as a list of labelled lines
    function facts(rows) {
        var dl = el('dl', 'pv-la-facts');
        rows.forEach(function (r) {
            if (r[1] === null || r[1] === undefined || r[1] === '') return;
            dl.appendChild(el('dt', null, r[0]));
            var dd = el('dd');
            if (typeof r[1] === 'string') dd.textContent = r[1]; else dd.appendChild(r[1]);
            if (r[2]) dd.setAttribute('data-testid', r[2]);
            dl.appendChild(dd);
        });
        return dl;
    }

    // every field of a registration; o.admin adds the teacher
    function app_facts(app, data, o) {
        o = o || {};
        var addr = app.url;
        var repo = el('span');
        repo.appendChild(link(app.repo));
        repo.appendChild(document.createTextNode(app.repo_private ? ', privat' : ', öffentlich'));
        var rows = [
            ['Adresse', app.status === 'aktiv' ? link(addr) : addr, 'la_fact_address'],
            ['Fach', app.subject],
            ['Repository', repo, 'la_fact_repo'],
        ];
        if (app.repo_private) rows.push(['Deploy-Schlüssel eingetragen', app.deploy_key_added ? 'ja' : 'nein', 'la_fact_key_added']);
        rows.push(['Stufe', level_label(app.level, data.levels), 'la_fact_level']);
        if (app.level >= 1) rows.push(['Wozu gespeichert wird', app.purpose, 'la_fact_purpose']);
        rows.push(['Berechtigungen', app.level === null || app.level === undefined ? 'aus lernapp.json, sobald geprüft' : capabilities_label(app.capabilities, data.capabilities), 'la_fact_capabilities']);
        if (o.admin) {
            var who = el('span');
            who.appendChild(document.createTextNode(app.teacher + ', '));
            var mail = el('a', null, app.teacher_email);
            mail.href = 'mailto:' + app.teacher_email;
            who.appendChild(mail);
            rows.push(['Lehrkraft', who, 'la_fact_teacher']);
            // her decision alone, shown here only
            rows.push(['Für andere Lehrkräfte', app.catalog_hidden ? 'nein, nur für die Lehrkraft (entscheidet sie selbst)' : 'ja, in »Alle Apps«', 'la_fact_shared']);
        }
        if (app.status === 'aktiv') rows.push(['Einrichtung', host_note(app, o), 'la_fact_host']);
        rows.push(['Notiz zur Prüfung', app.note, 'la_fact_note']);
        rows.push(['Angemeldet', date(app.created)]);
        if (app.updated && app.updated !== app.created) rows.push(['Zuletzt geändert', date(app.updated)]);
        if (app.enabled_at) rows.push(['Freigegeben', date(app.enabled_at)]);
        return facts(rows);
    }

    // »18.12.2026« from »2026-12-18«
    function day(iso) {
        var m = /^(\d{4})-(\d\d)-(\d\d)$/.exec(iso || '');
        return m ? (+m[3]) + '.' + (+m[2]) + '.' + m[1] : '';
    }

    // the address of an active app, as the host reports it: set up, failed
    // (only the review sees why), or still being set up
    function host_label(app, o) {
        o = o || {};
        if (app.status !== 'aktiv') return null;
        if (app.host_state === 'ok') return 'Adresse eingerichtet';
        if (app.host_state === 'fehler' && o.admin) return 'Adresse: Fehler – ' + (app.host_message || 'unbekannt');
        return 'Adresse wird eingerichtet';
    }

    function host_note(app, o) {
        var text = host_label(app, o);
        if (!text) return null;
        var state = app.host_state === 'fehler' && o && o.admin ? 'fehler' : (app.host_state === 'ok' ? 'ok' : 'wartet');
        var span = el('span', 'pv-la-host pv-la-host-' + state, text);
        span.setAttribute('data-testid', 'la_host_state');
        span.setAttribute('data-state', state);
        return span;
    }

    var CAP_ICONS = { microphone: 'microphone', camera: 'camera', midi: 'music' };

    // what an app may use, as small icons with their names
    function capability_icons(list, capabilities) {
        if (!list || !list.length) return null;
        var span = el('span', 'pv-la-caps');
        list.forEach(function (c) {
            var cap = el('span', 'pv-la-cap');
            cap.setAttribute('data-cap', c);
            var i = el('i', 'ti ti-' + (CAP_ICONS[c] || 'puzzle'));
            i.setAttribute('aria-hidden', 'true');
            cap.appendChild(i);
            cap.appendChild(document.createTextNode(capabilities[c] || c));
            span.appendChild(cap);
        });
        return span;
    }

    // apps by subject: [[subject, [app, …]], …] (the server sorts them)
    function by_subject(apps) {
        var groups = [];
        apps.forEach(function (app) {
            var last = groups[groups.length - 1];
            if (last && last[0] === (app.subject || 'Ohne Fach')) last[1].push(app);
            else groups.push([app.subject || 'Ohne Fach', [app]]);
        });
        return groups;
    }

    // a link that looks like a quiet button, opening in a new tab
    function link_button(href, label, testid) {
        var a = link(href, label);
        a.className = 'btn btn-secondary btn-sm pv-la-btn';
        if (testid) a.setAttribute('data-testid', testid);
        return a;
    }

    // where a deploy key goes, per host (read access only)
    function key_steps(host) {
        if (host === 'github.com')
            return 'Öffne das Repository auf GitHub: »Settings«, »Deploy keys«, »Add deploy key«. Füge den Schlüssel ein und lass »Allow write access« aus.';
        if (host === 'codeberg.org')
            return 'Öffne das Repository auf Codeberg: »Einstellungen«, »Deploy-Schlüssel«, »Deploy-Schlüssel hinzufügen«. Füge den Schlüssel ein, nur mit Lesezugriff (ohne Schreibzugriff).';
        if (host === 'gitlab.com')
            return 'Öffne das Projekt auf GitLab: »Settings«, »Repository«, »Deploy keys«. Füge den Schlüssel ein, ohne »Grant write permissions to this key«.';
        return 'Trag den Schlüssel im Repository als Deploy-Schlüssel ein, nur mit Lesezugriff.';
    }

    // ---------- versions (include/lernapp_publish.rb) ----------

    var VERSION_STATE = {
        'bereit': 'Bereit zum Veröffentlichen',
        'neu': 'Braucht die Freigabe',
        'wartet auf Freigabe': 'Wartet auf Freigabe',
        'zurückgegeben': 'Zurückgegeben',
    };

    function short(commit) {
        return (commit || '').slice(0, 7);
    }

    // the messages of a check: »index.html:12: lädt von einem anderen Server«
    function messages_list(messages) {
        var ul = el('ul', 'pv-la-messages');
        messages.forEach(function (m) {
            var where = m.datei ? m.datei + (m.zeile ? ':' + m.zeile : '') + ': ' : '';
            var li = el('li', 'pv-la-message pv-la-message-' + (m.art === 'hinweis' ? 'hinweis' : 'fehler'));
            if (m.art === 'hinweis') li.appendChild(el('span', 'pv-la-message-art', 'Hinweis: '));
            li.appendChild(document.createTextNode(where + m.text));
            ul.appendChild(li);
        });
        return ul;
    }

    function small_button(label, testid, run) {
        var b = el('button', 'btn btn-secondary btn-sm pv-la-btn', label);
        b.type = 'button';
        if (testid) b.setAttribute('data-testid', testid);
        b.addEventListener('click', run);
        return b;
    }

    // every branch and tag with its check, what can go live, what is live;
    // with »Jetzt prüfen«. o.review: the review page (approve, return)
    function versions_section(app, o) {
        o = o || {};
        var sec = el('section', 'pv-la-versions');
        sec.setAttribute('data-testid', 'la_versions');
        sec.appendChild(el('h6', 'pv-la-key-title', 'Versionen'));
        var body = el('div', 'pv-la-versions-body');
        sec.appendChild(body);
        body.appendChild(el('p', 'pv-la-hint', 'Wird geladen …'));
        var polls = 0;

        function call(url, payload, then) {
            api_call(url, payload, function (data) {
                if (!data.success) return;
                if (data.versions) render(data.versions);
                if (then) then(data);
            });
        }
        function refresh() {
            call('/api/lernapp_versions', { id: app.id });
        }

        function render(v) {
            body.textContent = '';
            var live = v.versions.find(function (t) { return t.live; });
            var top = el('p', 'pv-la-versions-live');
            top.setAttribute('data-testid', 'la_versions_live');
            top.textContent = live ? 'Live: ' + live.tag : 'Noch keine Version veröffentlicht.';
            body.appendChild(top);
            if (!o.review) {
                body.appendChild(el('p', 'pv-la-hint pv-la-versions-intro', 'Hier steht jeder Branch und jedes Tag deines Repositorys mit dem Ergebnis der Prüfung. Probier eine Version mit »Vorschau« aus. Live geht nur, was du veröffentlichst, auch eine frühere Version wieder.'));
            }

            var checked = el('div', 'pv-la-versions-checked');
            var text = v.running ? 'Wird gerade geprüft …' : (v.fetched_at ? 'Zuletzt geprüft am ' + date(v.fetched_at) + ', ' + new Date(v.fetched_at * 1000).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) + ' Uhr' : 'Noch nicht geprüft.');
            var line = el('span', 'pv-la-hint', text);
            line.setAttribute('data-testid', 'la_versions_checked');
            checked.appendChild(line);
            var now = small_button('Jetzt prüfen', 'la_fetch_now', function (e) {
                e.currentTarget.disabled = true;
                call('/api/lernapp_fetch_now', { id: app.id }, function (data) {
                    polls = 0;
                    if (!data.started) {
                        var note = el('p', 'pv-la-hint', 'Gerade erst geprüft – in einer Minute geht es wieder.');
                        body.insertBefore(note, body.children[2] || null);
                    }
                    poll();
                });
            });
            now.disabled = !!v.running;
            checked.appendChild(now);
            body.appendChild(checked);
            if (v.fetch_error) {
                var err = el('p', 'pv-la-error', v.fetch_error);
                err.setAttribute('data-testid', 'la_fetch_error');
                body.appendChild(err);
            }

            v.versions.forEach(function (t) { body.appendChild(version_row(t)); });
            if (v.versions.length === 0 && !v.running) {
                body.appendChild(el('p', 'pv-la-hint', 'Noch nichts im Repository gefunden.'));
            }

            // the test mode (from level 1 on): what the own test data looks like
            var tested = v.versions.filter(function (t) { return t.test; });
            if (tested.length && o.test_feedback) {
                var tb = el('div', 'pv-la-test');
                tb.setAttribute('data-testid', 'la_test_data');
                tb.appendChild(el('p', 'pv-la-hint', '»Testen« öffnet eine Version mit deiner Anmeldung: Du spielst Schüler:in oder Lehrkraft, gespeichert wird nur in deinen Testdaten (nach 7 Tagen gelöscht).'));
                var tbb = el('div', 'pv-la-row-buttons');
                if (tested.some(function (t) { return t.level === 2; })) {
                    tbb.appendChild(small_button('Rückmeldungen (Test)', 'la_test_feedback', function () { o.test_feedback(app); }));
                }
                tbb.appendChild(small_button('Testdaten löschen', 'la_test_delete', function () {
                    dashboardConfirm('Deine Testdaten von »' + app.title + '« löschen?', function () {
                        api_call('/api/lernapp_test_delete', { id: app.id }, function () {});
                    }, { title: 'Testdaten löschen', confirm: 'Löschen', danger: true });
                }));
                tb.appendChild(tbb);
                body.appendChild(tb);
            }

            if (v.status_key) {
                var key = el('div', 'pv-la-status-key');
                key.appendChild(el('p', 'pv-la-hint', 'Statusschlüssel für deine KI (das Repository ist privat): Sie liest das Ergebnis der Prüfung unter /lernapps/' + app.id + '/status.json?schluessel=… Gib ihn ihr, schreib ihn aber nicht ins Repository.'));
                var field = window.pv_copy ? pv_copy.field(v.status_key, { what: 'Statusschlüssel' }) : el('code', null, v.status_key);
                field.setAttribute('data-testid', 'la_status_key');
                key.appendChild(field);
                body.appendChild(key);
            }

            if (o.review) {
                var every = el('div', 'form-check pv-la-every');
                var box = el('input', 'form-check-input');
                box.type = 'checkbox';
                box.id = 'ti_lernapp_review_every_' + app.id;
                box.checked = !!v.review_every_version;
                var label = el('label', 'form-check-label', 'Jede neue Version erst nach meiner Freigabe');
                label.setAttribute('for', box.id);
                every.appendChild(box);
                every.appendChild(label);
                every.appendChild(el('p', 'pv-la-hint', 'Sonst veröffentlicht die Lehrkraft neue Versionen selbst, solange sich Stufe, Berechtigungen, Zweck und die Zahlen für Lehrkräfte nicht ändern; dann kommt die Version wieder hierher. Setz den Haken, wenn du jede Version vorher sehen willst.'));
                box.addEventListener('change', function (e) {
                    call('/api/lernapp_review_every_version', { id: app.id, on: e.currentTarget.checked });
                });
                body.appendChild(every);
            }
            if (v.running) poll();
            if (o.changed) o.changed(v);
        }

        // while the dashboard checks: look again shortly
        function poll() {
            if (polls++ > 40 || !document.body.contains(sec)) return;
            setTimeout(refresh, 1500);
        }

        // where a version comes from: »Branch main, 3f2a1bc, 17.12.2026«
        function origin(t) {
            var parts = [];
            if (t.refs.length) {
                parts.push((t.kind === 'tag' ? 'Tag' : 'Branch') + (t.refs.length > 1 ? ', auch ' + t.refs.filter(function (r) { return r !== t.tag; }).join(', ') : ''));
            } else {
                parts.push('früherer Stand von ' + t.tag);
            }
            parts.push(short(t.commit));
            if (t.committed_at) parts.push(date(t.committed_at));
            if (t.version) parts.push('Version ' + t.version);
            return parts.join(', ');
        }

        function version_row(t) {
            var row = el('div', 'pv-la-version');
            row.setAttribute('data-testid', 'la_version');
            row.setAttribute('data-tag', t.tag);
            row.setAttribute('data-commit', t.commit);
            var head = el('div', 'pv-la-version-head');
            head.appendChild(el('span', 'pv-la-version-tag', t.tag));
            var state = t.check !== 'ok' ? 'Prüfung nicht bestanden' :
                (t.live ? 'Live' : (t.status === 'bereit' && t.published_at ? 'War live' : (VERSION_STATE[t.status] || '')));
            var chip = el('span', 'pv-la-version-state', state);
            chip.setAttribute('data-state', t.check !== 'ok' ? 'fehler' : (t.live ? 'live' : t.status));
            chip.setAttribute('data-testid', 'la_version_state');
            head.appendChild(chip);
            row.appendChild(head);
            var from = el('div', 'pv-la-version-origin', origin(t));
            from.setAttribute('data-testid', 'la_version_origin');
            row.appendChild(from);
            if (t.check !== 'ok') {
                row.appendChild(el('p', 'pv-la-hint', 'Deine KI behebt die Meldungen und lädt den neuen Stand hoch. Er erscheint hier nach der nächsten Prüfung.'));
            }
            if (t.messages.length) row.appendChild(messages_list(t.messages));
            if ((t.status === 'neu' || t.status === 'wartet auf Freigabe') && t.approval_reasons.length) {
                var why = el('ul', 'pv-la-reasons');
                why.setAttribute('data-testid', 'la_version_reasons');
                t.approval_reasons.forEach(function (r) { why.appendChild(el('li', null, r)); });
                row.appendChild(why);
            }
            if (t.note) {
                var note = el('div', 'pv-la-note');
                note.appendChild(el('span', 'pv-la-note-label', 'Anmerkung der Administration: '));
                note.appendChild(document.createTextNode(t.note));
                row.appendChild(note);
            }
            var buttons = el('div', 'pv-la-row-buttons');
            if (t.preview) buttons.appendChild(link_button(t.preview, 'Vorschau', 'la_preview'));
            if (t.test) buttons.appendChild(link_button(t.test, 'Testen', 'la_test'));
            var can_publish = app.status === 'aktiv' && t.check === 'ok' && !t.live && t.status === 'bereit';
            if (can_publish) {
                var label = t.published_at ? 'Wieder veröffentlichen' : 'Veröffentlichen';
                buttons.appendChild(small_button(label, 'la_publish', function () {
                    dashboardConfirm(t.tag + ' (' + short(t.commit) + ') von »' + app.title + '« veröffentlichen? Die App läuft danach unter ihrer Adresse in dieser Version.', function () {
                        call('/api/lernapp_publish', { id: app.id, commit: t.commit });
                    }, { title: 'Veröffentlichen', confirm: label });
                }));
            }
            // the teacher hands in what needs the review
            if (!o.review && t.status === 'neu' && (app.status === 'angemeldet' || app.status === 'aktiv')) {
                buttons.appendChild(small_button('Zur Freigabe geben', 'la_version_submit', function () {
                    dashboardConfirm(t.tag + ' (' + short(t.commit) + ') zur Freigabe geben? Die Administration probiert die Version aus und gibt sie frei oder schreibt dir, was noch fehlt. Du bekommst eine Mail.', function () {
                        call('/api/lernapp_version_submit', { id: app.id, commit: t.commit });
                    }, { title: 'Zur Freigabe geben', confirm: 'Zur Freigabe geben' });
                }));
            }
            // a waiting registration: »Freigeben« approves its first version as well
            if (o.review && t.status === 'wartet auf Freigabe' && app.status !== 'aktiv') {
                row.appendChild(el('p', 'pv-la-hint', 'Wird mit »Freigeben« unten zusammen mit der Anmeldung freigegeben; »Zurückgeben« gibt die Anmeldung zurück.'));
            }
            if (o.review && t.status === 'wartet auf Freigabe' && app.status === 'aktiv') {
                buttons.appendChild(small_button('Freigeben', 'la_version_approve', function () {
                    call('/api/lernapp_version_approve', { id: app.id, commit: t.commit });
                }));
                buttons.appendChild(small_button('Zurückgeben', 'la_version_return', function () {
                    if (row.querySelector('.pv-la-version-return')) return;
                    var form = el('div', 'pv-la-version-return');
                    var area = el('textarea', 'form-control');
                    area.rows = 2;
                    area.maxLength = 2000;
                    area.setAttribute('aria-label', 'Was fehlt noch?');
                    area.placeholder = 'Was fehlt noch?';
                    var error = el('p', 'pv-la-error');
                    error.hidden = true;
                    form.appendChild(area);
                    form.appendChild(error);
                    var send = small_button('Zurückgeben', 'la_version_return_send', function () {
                        call('/api/lernapp_version_return', { id: app.id, commit: t.commit, note: area.value }, function (data) {
                            if (data.ok === false) { error.textContent = data.message; error.hidden = false; }
                        });
                    });
                    form.appendChild(send);
                    row.appendChild(form);
                    area.focus();
                }));
            }
            if (buttons.children.length) row.appendChild(buttons);
            return row;
        }

        refresh();
        return sec;
    }

    // »Nutzung«: how many students opened the app, per week, without names;
    // below five only »unter 5« (include/lernapp_nutzung.rb); then per grade
    // and per start, the weeks added up
    // many: with # for the number (»# Schüler:innen«, »#-mal«)
    function usage_count(w, one, many) {
        if (w.n !== null && w.n !== undefined) return w.n === 1 ? one : many.replace('#', w.n);
        return w.wenige ? 'unter 5' : 'niemand';
    }
    function usage_week_label(w, i) {
        var monday = w.montag.split('-');
        return i === 0 ? 'Diese Woche' : (i === 1 ? 'Letzte Woche' : 'Woche ab ' + Number(monday[2]) + '.' + Number(monday[1]) + '.');
    }
    function usage_rows(list, rows, testid) {
        rows.forEach(function (r) {
            var row = el('div', 'pv-la-usage-row');
            row.setAttribute('data-testid', testid);
            row.appendChild(el('span', 'pv-la-usage-week', r[0]));
            row.appendChild(el('span', 'pv-la-usage-n', r[1]));
            list.appendChild(row);
        });
    }
    function usage_section(app) {
        var sec = el('details', 'pv-la-usage');
        sec.setAttribute('data-testid', 'la_usage');
        sec.appendChild(el('summary', null, 'Nutzung'));
        sec.appendChild(el('p', 'pv-la-hint', 'Wie viele Schüler:innen die App je Woche geöffnet haben, ohne Namen. Unter fünf steht nur »unter 5«; Lehrkräfte und der Testmodus zählen nicht mit.'));
        var list = el('div', 'pv-la-usage-list');
        sec.appendChild(list);
        var more = el('div', 'pv-la-usage-more');
        sec.appendChild(more);
        var loaded = false;
        sec.addEventListener('toggle', function () {
            if (!sec.open || loaded) return;
            loaded = true;
            api_call('/api/lernapp_nutzung', { id: app.id }, function (data) {
                if (!data.success) { loaded = false; return; }
                list.textContent = '';
                usage_rows(list, data.wochen.map(function (w, i) {
                    return [usage_week_label(w, i), usage_count(w, '1 Schüler:in', '# Schüler:innen')];
                }), 'la_usage_week');
                more.textContent = '';
                var weeks = data.wochen.length;
                var hint = 'Die ' + weeks + ' Wochen zusammengezählt: jede Woche zählt jede Schüler:in einmal.';
                if ((data.klassen || []).length) {
                    more.appendChild(el('h4', 'pv-la-usage-heading', 'Nach Klasse'));
                    more.appendChild(el('p', 'pv-la-hint', hint));
                    var k = el('div', 'pv-la-usage-list');
                    usage_rows(k, data.klassen.map(function (x) { return ['Klasse ' + x.klasse, usage_count(x, '1-mal', '#-mal')]; }), 'la_usage_klasse');
                    more.appendChild(k);
                }
                if ((data.starts || []).length) {
                    more.appendChild(el('h4', 'pv-la-usage-heading', 'Nach Einstieg'));
                    more.appendChild(el('p', 'pv-la-hint', 'Über einen Link mit Einstieg geöffnet oder in der App dorthin gewechselt. ' + hint));
                    var st = el('div', 'pv-la-usage-list');
                    usage_rows(st, data.starts.map(function (x) { return [x.label, usage_count(x, '1-mal', '#-mal')]; }), 'la_usage_start');
                    more.appendChild(st);
                }
            });
        });
        return sec;
    }

    // »App übergeben«: to another teacher, by her teacher or the review; it
    // is hers from then on (done(data) afterwards)
    function handover_section(app, o) {
        o = o || {};
        var sec = el('details', 'pv-la-handover');
        sec.setAttribute('data-testid', 'la_handover');
        sec.appendChild(el('summary', null, 'App übergeben'));
        sec.appendChild(el('p', 'pv-la-hint', o.admin
            ? 'An eine andere Lehrkraft, etwa wenn die Lehrkraft der App die Schule verlässt. Die App bleibt, wie sie ist; die neue Lehrkraft veröffentlicht künftige Versionen, bekommt die Meldungen und entscheidet über »Alle Apps«. Beide bekommen eine Mail.'
            : 'An eine andere Lehrkraft, etwa wenn du die Schule verlässt oder jemand die App weiterentwickelt. Die App bleibt, wie sie ist, mit allen Zuweisungen; ab dann steht sie unter ihren Apps statt unter deinen. Gib ihr auch das Repository (bei einem privaten).'));
        var group = el('div', 'form-group');
        var label = el('label', null, 'Lehrkraft');
        label.setAttribute('for', 'ti_lernapp_handover');
        var select = el('select', 'form-control');
        select.id = 'ti_lernapp_handover';
        group.appendChild(label);
        group.appendChild(select);
        sec.appendChild(group);
        var button = el('button', 'btn btn-secondary pv-la-btn', 'Übergeben');
        button.type = 'button';
        button.id = 'bu_lernapp_handover';
        button.disabled = true;
        sec.appendChild(button);
        var loaded = false;
        sec.addEventListener('toggle', function () {
            if (!sec.open || loaded) return;
            loaded = true;
            api_call('/api/lernapp_teachers', {}, function (data) {
                if (!data.success) { loaded = false; return; }
                var none = el('option', null, 'Lehrkraft wählen');
                none.value = '';
                select.appendChild(none);
                data.teachers.forEach(function (t) {
                    var option = el('option', null, t.name);
                    option.value = t.email;
                    select.appendChild(option);
                });
            });
        });
        select.addEventListener('change', function () { button.disabled = !select.value; });
        button.addEventListener('click', function () {
            var name = select.options[select.selectedIndex].textContent;
            dashboardConfirm('»' + app.title + '« an ' + name + ' übergeben? Ab dann ist es ihre App: ' + (o.admin ? 'Die bisherige Lehrkraft' : 'Du') + ' ' + (o.admin ? 'sieht' : 'siehst') + ' sie nicht mehr unter »Meine Apps«.', function () {
                button.disabled = true;
                api_call('/api/lernapp_handover', { id: app.id, email: select.value }, function (data) {
                    if (!data.success) { button.disabled = false; return; }
                    if (o.done) o.done(data);
                });
            }, { title: 'App übergeben', confirm: 'Übergeben' });
        });
        return sec;
    }

    window.lernapps = {
        versions_section: versions_section,
        STATUS: STATUS, el: el, link: link, date: date, host_of: host_of, address: address,
        level_label: level_label, capabilities_label: capabilities_label,
        facts: facts, app_facts: app_facts, key_steps: key_steps,
        day: day, host_label: host_label, host_note: host_note, capability_icons: capability_icons,
        by_subject: by_subject, link_button: link_button,
        usage_section: usage_section, usage_count: usage_count, usage_week_label: usage_week_label, usage_rows: usage_rows,
        handover_section: handover_section,
    };
})();
