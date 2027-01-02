// Homework in Lern-Apps (include/lernapp_hausaufgaben.rb) on the timetable
// page: among all other homework in the panel »Hausaufgaben«, and in the
// course's lesson on that day. Data: pv_todo_data.lernapps, refreshed with
// the start page. Everything from the server goes in as text.
(function () {
    function el(tag, cls, text) {
        var e = document.createElement(tag);
        if (cls) e.className = cls;
        if (text !== undefined && text !== null) e.textContent = text;
        return e;
    }

    function icon(name) {
        var i = el('i', 'ti ti-' + name);
        i.setAttribute('aria-hidden', 'true');
        return i;
    }

    function items() {
        return (window.pv_todo_data || {}).lernapps || [];
    }

    // »3 Aufgaben«, »für 2 Schüler:innen« (teacher), »extra für dich«
    function facts(x) {
        var out = [];
        if (x.tasks) out.push(x.tasks === 1 ? '1 Aufgabe' : x.tasks + ' Aufgaben');
        if (x['for']) out.push(x['for']);
        else if (x.personal) out.push('extra für dich');
        return out.join(', ');
    }

    // one line for the lesson: »Karo: 3 Aufgaben (Übe Brüche)«
    function text(x) {
        var f = facts(x);
        return x.title + (f ? ': ' + f : '') + (x.note ? ' – ' + x.note : '');
    }

    function open_button(x, label) {
        var a = el('a', 'btn btn-sm btn-primary pv-hw-open');
        a.href = x.url;
        a.target = '_blank';
        a.rel = 'noopener noreferrer';
        a.setAttribute('data-testid', 'lernapp_hw_open');
        a.appendChild(icon('puzzle'));
        a.appendChild(el('span', null, label));
        return a;
    }

    // the lessons of the week: the homework of an app in the first lesson of
    // its course on that day, with the text every view shows (the chip »HA«,
    // the dialog, the agenda)
    function annotate(events) {
        var first = {};
        events.forEach(function (e) {
            if (!e.lesson || !e.lesson_key || !e.datum) return;
            var key = e.lesson_key + '/' + e.datum;
            if (!first[key] || e.start < first[key].start) first[key] = e;
        });
        events.forEach(function (e) {
            if (e.pv_hw_text !== undefined) {
                // the same week again, after a change
                e.data = Object.assign({}, e.data, { hausaufgaben_text: e.pv_hw_text });
                e.lernapps = null;
            }
        });
        items().forEach(function (x) {
            var e = x.lesson_key ? first[x.lesson_key + '/' + x.due] : null;
            if (!e) return;
            e.data = e.data || {};
            if (e.pv_hw_text === undefined) e.pv_hw_text = e.data.hausaufgaben_text || '';
            e.lernapps = (e.lernapps || []).concat([x]);
            e.data = Object.assign({}, e.data, { hausaufgaben_text: [e.pv_hw_text].concat(e.lernapps.map(text)).filter(Boolean).join('\n') });
        });
    }

    // the lesson dialog: a button for each app
    function dialog_buttons(event) {
        if (!event.lernapps || !event.lernapps.length) return null;
        var box = el('div', 'pv-hw-buttons');
        event.lernapps.forEach(function (x) { box.appendChild(open_button(x, x.title + ' öffnen')); });
        return box;
    }

    // for the panel: {datum, lernapp}, from today on
    function entries() {
        var d = new Date();
        var today = d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2);
        return items().filter(function (x) { return x.due >= today; }).map(function (x) { return { datum: x.due, lernapp: x }; });
    }

    function done_menu(x) {
        var box = el('div', 'dropdown');
        var b = el('button', 'btn btn-sm dropdown-toggle');
        b.type = 'button';
        b.setAttribute('data-toggle', 'dropdown');
        b.setAttribute('data-testid', 'lernapp_hw_done');
        var menu = el('div', 'dropdown-menu');
        var choice = function (done, label, name) {
            var c = el('button', 'dropdown-item');
            c.type = 'button';
            c.appendChild(icon(name));
            c.appendChild(document.createTextNode(label));
            c.addEventListener('click', function () {
                api_call('/api/lernapp_homework_done', { id: x.id, done: done }, function (data) {
                    if (!data.success) return;
                    x.done = done;
                    show();
                });
            });
            menu.appendChild(c);
            return c;
        };
        var undone = choice(false, 'noch nicht erledigt', 'clock');
        var done = choice(true, 'erledigt', 'check');
        var show = function () {
            b.classList.toggle('btn-success', !!x.done);
            b.classList.toggle('btn-outline-secondary', !x.done);
            b.textContent = '';
            b.appendChild(icon(x.done ? 'check' : 'clock'));
            b.appendChild(document.createTextNode('\u00a0\u00a0' + (x.done ? 'erledigt' : 'noch nicht erledigt')));
            done.style.display = x.done ? 'none' : '';
            undone.style.display = x.done ? '' : 'none';
        };
        show();
        box.appendChild(b);
        box.appendChild(menu);
        return box;
    }

    function panel_entry(x) {
        var box = el('div', 'pv-hw-app');
        box.setAttribute('data-testid', 'lernapp_hw');
        box.setAttribute('data-assignment', x.id);
        var p = el('p', 'pv-hw-app-text');
        p.appendChild(el('b', null, x.subject + ': '));
        p.appendChild(document.createTextNode(x.title + (facts(x) ? ', ' + facts(x) : '')));
        box.appendChild(p);
        if (x.note) box.appendChild(el('p', 'pv-hw-app-note', x.note));
        if (x.minutes) box.appendChild(el('p', null, 'Geplanter Zeitaufwand: etwa ' + x.minutes + (x.minutes === 1 ? ' Minute' : ' Minuten')));
        var buttons = el('div', 'pv-hw-buttons');
        // (teachers: the app as their students get it)
        buttons.appendChild(open_button(x, x.done === undefined ? 'Schüleransicht' : 'Öffnen'));
        if (x.done !== undefined) buttons.appendChild(done_menu(x));
        box.appendChild(buttons);
        return box;
    }

    window.pv_lernapp_homework = { annotate: annotate, dialog_buttons: dialog_buttons, entries: entries, panel_entry: panel_entry };
})();
