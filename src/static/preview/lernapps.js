// Lern-Apps (lernapps.html for teachers and students, lernapps_admin.html
// for the review): what the pages show the same way – the status in words,
// the facts of a registration as labelled lines, the steps for a deploy key,
// the state of an app's address, the apps by subject.
// Everything from the server goes in as text (textContent), never as HTML.
(function () {
    var STATUS = {
        'angemeldet': 'Wartet auf Prüfung',
        'zurückgegeben': 'Zurückgegeben',
        'aktiv': 'Freigeschaltet',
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
        var addr = 'https://' + address(app, data.domain) + '/';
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
        if (app.level === 0) rows.push(['Ohne Anmeldung offen', app.open_without_login ? 'ja' : 'nein', 'la_fact_open']);
        if (app.level >= 1) rows.push(['Wozu gespeichert wird', app.purpose, 'la_fact_purpose']);
        rows.push(['Berechtigungen', capabilities_label(app.capabilities, data.capabilities), 'la_fact_capabilities']);
        if (o.admin) {
            var who = el('span');
            who.appendChild(document.createTextNode(app.teacher + ', '));
            var mail = el('a', null, app.teacher_email);
            mail.href = 'mailto:' + app.teacher_email;
            who.appendChild(mail);
            rows.push(['Lehrkraft', who, 'la_fact_teacher']);
        }
        if (app.status === 'aktiv') rows.push(['Einrichtung', host_note(app, o), 'la_fact_host']);
        rows.push(['Notiz zur Prüfung', app.note, 'la_fact_note']);
        rows.push(['Angemeldet', date(app.created)]);
        if (app.updated && app.updated !== app.created) rows.push(['Zuletzt geändert', date(app.updated)]);
        if (app.enabled_at) rows.push(['Freigeschaltet', date(app.enabled_at)]);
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
            if (last && last[0] === app.subject) last[1].push(app);
            else groups.push([app.subject, [app]]);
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

    window.lernapps = {
        STATUS: STATUS, el: el, link: link, date: date, host_of: host_of, address: address,
        level_label: level_label, capabilities_label: capabilities_label,
        facts: facts, app_facts: app_facts, key_steps: key_steps,
        day: day, host_label: host_label, host_note: host_note, capability_icons: capability_icons,
        by_subject: by_subject, link_button: link_button,
    };
})();
