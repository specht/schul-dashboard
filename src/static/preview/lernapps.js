// Lern-Apps (lernapps.html for teachers, lernapps_admin.html for the
// review): what both pages show the same way – the status in words, the
// facts of a registration as labelled lines, the steps for a deploy key.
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
        rows.push(['Notiz zur Prüfung', app.note, 'la_fact_note']);
        rows.push(['Angemeldet', date(app.created)]);
        if (app.updated && app.updated !== app.created) rows.push(['Zuletzt geändert', date(app.updated)]);
        if (app.enabled_at) rows.push(['Freigeschaltet', date(app.enabled_at)]);
        return facts(rows);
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
    };
})();
