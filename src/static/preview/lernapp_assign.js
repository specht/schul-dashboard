// Lern-Apps: giving an app to a group (»Zuweisen«) – the dialog with its
// settings and exercises, the same for every app and in both places: on
// /lernapps and in the Kursbuch (preview/lessons.js). Its markup is in
// preview/lernapp_assign.html (lernapp_assign_dialog). The page has LA
// ({catalog, targets, assignments}) and LA.assignments_changed().
var la_assigning = null;    // {app_id, app, id (when changing), lesson_key}
var la_lesson = null;       // {datum, offset, label, lesson_key}: from the Kursbuch
var la_task_seq = 0;

// ---------- the dialog: for whom, until when, a note ----------

function la_assign_options() {
    var fill = function (select, items, value, label) {
        items.forEach(function (item) {
            var o = lernapps.el('option', null, item[label]);
            o.value = item[value];
            select.appendChild(o);
        });
    };
    fill(document.getElementById('ti_lernapp_course'), LA.targets.courses, 'key', 'label');
    var root = document.getElementById('lernapp_students');
    var last = null;
    LA.targets.students.forEach(function (st, i) {
        if (st.klasse !== last) {
            root.appendChild(lernapps.el('div', 'pv-la-students-klasse', st.klasse ? 'Klasse ' + st.klasse : ''));
            last = st.klasse;
        }
        var check = lernapps.el('div', 'form-check');
        var box = lernapps.el('input', 'form-check-input');
        box.type = 'checkbox';
        box.id = 'ti_lernapp_student_' + i;
        box.setAttribute('data-email', st.email);
        var label = lernapps.el('label', 'form-check-label', st.name);
        label.setAttribute('for', box.id);
        check.appendChild(box);
        check.appendChild(label);
        check.setAttribute('data-name', st.name.toLowerCase());
        root.appendChild(check);
        box.addEventListener('change', function () { la_students_count(); la_group_changed(); });
    });
    var available = { course: LA.targets.courses.length > 0, students: LA.targets.students.length > 0 };
    Object.keys(available).forEach(function (kind) {
        var radio = document.getElementById('ti_lernapp_kind_' + kind);
        radio.disabled = !available[kind];
        radio.addEventListener('change', la_kind_changed);
    });
    document.getElementById('ti_lernapp_course').addEventListener('change', la_group_changed);
    window.addEventListener('storage', la_choose_arrived);
    ['input', 'change'].forEach(function (type) { document.getElementById('ti_lernapp_due').addEventListener(type, la_due_changed); });
    document.getElementById('ti_lernapp_student_filter').addEventListener('input', la_student_filter);
    document.getElementById('bu_save_lernapp_assign').addEventListener('click', la_assign_submit);
    document.getElementById('bu_save_lernapp_my_settings').addEventListener('click', la_my_settings_submit);
    // from the assign dialog: back there, with the new choices
    $('#lernappMySettingsModal').on('hidden.bs.modal', function () {
        var shown = la_my_settings_app;
        la_my_settings_app = null;
        if (!shown || !shown.back) return;
        la_render_my_settings_lines(shown.app);
        $('#lernappAssignModal').modal('show');
    });
}

function la_kind() {
    var checked = document.querySelector('input[name=ti_lernapp_kind]:checked');
    return checked ? checked.value : null;
}

function la_kind_changed() {
    var kind = la_kind();
    document.querySelectorAll('.pv-la-kind-detail').forEach(function (d) {
        // (in the Kursbuch the course is given)
        d.hidden = d.getAttribute('data-kind') !== kind || (kind === 'course' && !!la_lesson);
    });
    la_group_changed();
}

// the group chosen: {grades, course, days}; the exercises start with its
// year, a course offers its next lessons
function la_group() {
    var kind = la_kind();
    if (la_lesson || kind === 'course') {
        var key = la_lesson ? la_lesson.lesson_key : document.getElementById('ti_lernapp_course').value;
        return LA.targets.courses.find(function (c) { return c.key === key; }) || {};
    }
    var grade = function (k) { return parseInt(k, 10); };
    var emails = la_emails();
    var grades = LA.targets.students.filter(function (st) { return emails.indexOf(st.email) >= 0; }).map(function (st) { return grade(st.klasse); });
    return { grades: grades.filter(function (g, i) { return g && grades.indexOf(g) === i; }) };
}

function la_group_changed() {
    var group = la_group();
    var days = document.getElementById('lernapp_days');
    days.textContent = '';
    days.hidden = !(group.days && group.days.length);
    if (!days.hidden) {
        days.appendChild(lernapps.el('span', 'pv-la-days-label', 'Nächste Stunden:'));
        group.days.forEach(function (d) {
            var b = lernapps.el('button', 'btn btn-secondary btn-sm pv-la-btn', la_day_short(d));
            b.type = 'button';
            b.setAttribute('data-day', d);
            b.addEventListener('click', function () {
                document.getElementById('ti_lernapp_due').value = d;
                la_due_changed();
            });
            days.appendChild(b);
        });
    }
    document.querySelectorAll('#lernapp_assign_settings .pv-la-tasks').forEach(function (t) { if (t.la_load) t.la_load(); });
    // (what this group already had)
    document.querySelectorAll('#lernapp_assign_settings .pv-la-rows-list').forEach(la_rows_list_update);
}

// What the group already had of this setting's exercises: {key: [{due,
// created}]}, the oldest first. A course: what it got as a whole; single
// students: also what their courses got. Not the assignment that is open
function la_given(s) {
    var kind = la_lesson && la_kind() !== 'students' ? 'course' : la_kind();
    var courses = [], emails = [];
    if (kind === 'course') courses = [la_group().key];
    else {
        emails = la_emails();
        LA.targets.students.forEach(function (st) {
            if (emails.indexOf(st.email) >= 0) courses = courses.concat(st.courses || []);
        });
    }
    var out = {};
    LA.assignments.filter(function (x) {
        if (x.app_id !== la_assigning.app_id || x.id === la_assigning.id) return false;
        if (x.kind === 'course') return courses.indexOf(x.lesson_key) >= 0;
        return x.kind === 'students' && x.emails.some(function (e) { return emails.indexOf(e) >= 0; });
    }).sort(function (a, b) { return la_given_day(a).localeCompare(la_given_day(b)); }).forEach(function (x) {
        var keys = (x.settings || {})[s.key];
        (Array.isArray(keys) ? keys : []).forEach(function (k) { (out[k] = out[k] || []).push(x); });
    });
    return out;
}

function la_given_day(x) {
    return x.due || new Date(x.created * 1000).toLocaleDateString('sv-SE');
}

// »zum 14.12. und 5.1.« (g: {from: [keys]} from the server); the latest three
function la_given_when(g, given) {
    var all = [];
    g.from.forEach(function (k) {
        (given[k] || []).forEach(function (x) { if (all.indexOf(x) < 0) all.push(x); });
    });
    all.sort(function (a, b) { return la_given_day(a).localeCompare(la_given_day(b)); });
    var words = [];
    all.forEach(function (x) {
        var d = la_given_day(x).split('-').map(Number);
        var w = (x.due ? 'zum ' : 'am ') + d[2] + '.' + d[1] + '.';
        if (words.indexOf(w) < 0) words.push(w);
    });
    words = words.slice(-3);
    return words.length > 1 ? words.slice(0, -1).join(', ') + ' und ' + words[words.length - 1] : words.join('');
}

// »schon aufgegeben zum 5.1.«, »2 davon schon aufgegeben zum 5.1.«
function la_given_text(g, given) {
    return ((g.all ? '' : g.tasks + ' davon ') + 'schon aufgegeben ' + la_given_when(g, given)).trim();
}

// »Fr, 8.1.«
function la_day_short(iso) {
    var p = iso.split('-').map(Number);
    return ['So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa'][new Date(p[0], p[1] - 1, p[2]).getDay()] + ', ' + p[2] + '.' + p[1] + '.';
}

// with a date it is homework and stands there; the start page is for
// assignments without one
function la_due_changed() {
    document.getElementById('lernapp_start_page_group').hidden = !!la_lesson || document.getElementById('ti_lernapp_due').value !== '';
}

function la_emails() {
    return Array.prototype.map.call(document.querySelectorAll('#lernapp_students input:checked'), function (box) { return box.getAttribute('data-email'); });
}

function la_students_count() {
    var n = document.querySelectorAll('#lernapp_students input:checked').length;
    document.getElementById('lernapp_students_count').textContent = n === 0 ? '' : (n === 1 ? '1 ausgewählt' : n + ' ausgewählt');
}

function la_student_filter(e) {
    var q = e.currentTarget.value.trim().toLowerCase();
    document.querySelectorAll('#lernapp_students .form-check').forEach(function (c) {
        c.hidden = q !== '' && c.getAttribute('data-name').indexOf(q) < 0;
    });
}

function la_assign_error(text) {
    var p = document.getElementById('lernapp_assign_error');
    p.textContent = text || '';
    p.hidden = !text;
    if (text) p.scrollIntoView({ block: 'nearest' });
}

// preset: settings to fill in for a new assignment (from a link, see
// la_assign_from_link)
// o: {emails} single students to start with, {lesson} the lesson of the
// Kursbuch it is for ({datum, offset, label}): course and date are given
function la_assign_open(app, x, preset, o) {
    o = o || {};
    la_assigning = { app_id: app.id, id: x ? x.id : null, app: app, lesson_key: x && x.kind === 'students' ? x.lesson_key : o.lesson_key };
    la_lesson = o.lesson || null;
    la_choosing = null;
    document.getElementById('lernapp_assign_title').textContent = la_lesson ? 'Hausaufgabe zur Stunde am ' + la_lesson.label
        : x ? 'Zuweisung ändern' : o.emails ? 'Extra-Aufgaben stellen' : 'App zuweisen';
    document.getElementById('lernapp_assign_app').textContent = app.title || (x ? x.app_title : '');
    document.getElementById('lernapp_kind_course_label').textContent = la_lesson ? 'Alle im Kurs' : 'Einen Kurs';
    document.getElementById('lernapp_due_group').hidden = !!la_lesson;
    var none = LA.targets.courses.length + LA.targets.students.length === 0;
    document.getElementById('lernapp_assign_none').hidden = !none;
    document.getElementById('lernapp_assign_kinds').hidden = none;
    document.getElementById('bu_save_lernapp_assign').disabled = none;
    // (from before apps were for courses only: to a class)
    var kind = x ? (x.kind === 'class' ? 'course' : x.kind) : o.emails ? 'students' : ['course', 'students'].filter(function (k) { return !document.getElementById('ti_lernapp_kind_' + k).disabled; })[0];
    document.querySelectorAll('input[name=ti_lernapp_kind]').forEach(function (r) { r.checked = r.value === kind; });
    var course = document.getElementById('ti_lernapp_course');
    course.selectedIndex = 0;
    if (x && x.kind === 'course') course.value = x.lesson_key;
    if (x && x.kind === 'class') {
        var same = LA.targets.courses.find(function (c) { return c.klassen.length === 1 && c.klassen[0] === x.klasse; });
        if (same) course.value = same.key;
    }
    var emails = x && x.kind === 'students' ? x.emails : (o.emails || []);
    document.querySelectorAll('#lernapp_students input').forEach(function (box) {
        box.checked = emails.indexOf(box.getAttribute('data-email')) >= 0;
    });
    var filter = document.getElementById('ti_lernapp_student_filter');
    filter.value = '';
    document.querySelectorAll('#lernapp_students .form-check').forEach(function (c) { c.hidden = false; });
    la_students_count();
    document.getElementById('ti_lernapp_due').value = la_lesson ? la_lesson.datum : (x && x.due ? x.due : '');
    document.getElementById('ti_lernapp_start_page').checked = x ? x.start_page === true : true;
    document.getElementById('ti_lernapp_assign_note').value = x && x.note ? x.note : '';
    la_settings_render(app, x && x.settings ? x.settings : (preset || {}));
    la_kind_changed();
    la_due_changed();
    document.getElementById('bu_save_lernapp_assign').textContent = x ? 'Speichern' : 'Zuweisen';
    la_assign_error(null);
    $('#lernappAssignModal').modal('show');
}

// ---------- the app's settings in the dialog ----------

var la_settings_shown = [];   // the settings of the assignment in the dialog
var la_my_settings_app = null; // {app, back} in »Deine Einstellungen«

function la_setting_value(s, values) {
    return Object.prototype.hasOwnProperty.call(values, s.key) ? values[s.key] : s['default'];
}

// »scope": "teacher«: chosen once by each teacher, not per assignment
function la_my_settings_declared(app) {
    return (app.settings || []).filter(function (s) { return s.scope === 'teacher'; });
}

// a value as the teacher reads it
function la_setting_text(s, v) {
    if (s.type === 'choice') {
        var o = s.options.find(function (x) { return x.value === v; });
        return o ? o.label : '';
    }
    if (s.type === 'lines' || s.type === 'tasks') {
        var n = Array.isArray(v) ? v.length : 0;
        return n === 1 ? '1 Eintrag' : n + ' Einträge';
    }
    return v === null || v === undefined ? '' : String(v);
}

// the assign dialog: the settings of the assignment as a form, those the
// teacher chooses once as lines with »Ändern«
function la_settings_render(app, values) {
    var root = document.getElementById('lernapp_assign_settings');
    root.textContent = '';
    var all = app.settings || [];
    la_settings_shown = all.filter(function (s) { return s.scope !== 'teacher'; });
    root.hidden = all.length === 0;
    if (all.length === 0) return;
    // (exercises come first, under their own name)
    if (!all.some(function (s) { return s.rows_list; })) root.appendChild(lernapps.el('h6', 'pv-la-settings-title', 'Einstellungen der App'));
    if (la_my_settings_declared(app).length > 0) {
        var mine = lernapps.el('div', 'pv-la-my-settings');
        mine.id = 'lernapp_assign_my_settings';
        mine.setAttribute('data-testid', 'lernapp_assign_my_settings');
        root.appendChild(mine);
        la_render_my_settings_lines(app);
    }
    // the exercises first
    la_settings_form(root, la_settings_shown.slice().sort(function (a, b) { return (b.rows_list ? 1 : 0) - (a.rows_list ? 1 : 0); }), values, 'ti_lernapp_setting_');
}

function la_render_my_settings_lines(app) {
    var box = document.getElementById('lernapp_assign_my_settings');
    if (!box) return;
    box.textContent = '';
    var values = app.my_settings || {};
    var lines = lernapps.el('div', 'pv-la-my-settings-lines');
    la_my_settings_declared(app).forEach(function (s) {
        var line = lernapps.el('div', 'pv-la-my-settings-line');
        line.appendChild(lernapps.el('span', 'pv-la-my-settings-label', s.label + ': '));
        line.appendChild(lernapps.el('span', null, la_setting_text(s, la_setting_value(s, values))));
        lines.appendChild(line);
    });
    lines.appendChild(lernapps.el('p', 'pv-la-hint', 'Deine Einstellungen: Sie gelten für alle deine Zuweisungen dieser App.'));
    box.appendChild(lines);
    var change = lernapps.el('button', 'btn btn-secondary btn-sm pv-la-btn', 'Ändern');
    change.type = 'button';
    change.id = 'bu_lernapp_assign_my_settings';
    change.addEventListener('click', function () {
        $('#lernappAssignModal').one('hidden.bs.modal', function () { la_my_settings_open(app, true); });
        $('#lernappAssignModal').modal('hide');
    });
    box.appendChild(change);
}

// the fields of settings into root; prefix: of the ids
function la_settings_form(root, settings, values, prefix) {
    settings.forEach(function (s) {
        var id = prefix + s.key;
        var value = la_setting_value(s, values);
        var group;
        if (s.type === 'choice') {
            group = lernapps.el('fieldset', 'form-group pv-la-setting');
            group.appendChild(lernapps.el('legend', 'pv-la-legend', s.label));
            if (s.description) group.appendChild(lernapps.el('p', 'pv-la-hint', s.description));
            var choices = lernapps.el('div', 'pv-la-choices');
            s.options.forEach(function (o, i) {
                var card = lernapps.el('label', 'pv-la-choice');
                card.setAttribute('for', id + '_' + i);
                var head = lernapps.el('span', 'pv-la-choice-head');
                var radio = lernapps.el('input', 'form-check-input');
                radio.type = 'radio';
                radio.name = id;
                radio.id = id + '_' + i;
                radio.value = o.value;
                radio.checked = o.value === value;
                head.appendChild(radio);
                head.appendChild(lernapps.el('span', 'pv-la-choice-label', o.label + (o.value === s['default'] ? ' (Standard)' : '')));
                card.appendChild(head);
                if (o.description) card.appendChild(lernapps.el('span', 'pv-la-choice-text', o.description));
                if (o.example) {
                    var img = lernapps.el('img', 'pv-la-choice-example');
                    img.src = o.example;
                    img.alt = 'Beispiel: ' + o.label;
                    img.loading = 'lazy';
                    card.appendChild(img);
                }
                choices.appendChild(card);
            });
            group.appendChild(choices);
        } else {
            group = lernapps.el('div', 'form-group pv-la-setting');
            var label = lernapps.el('label', null, s.label);
            label.setAttribute('for', id);
            group.appendChild(label);
            var input;
            if (s.type === 'lines' || s.type === 'tasks') {
                input = lernapps.el('textarea', 'form-control');
                input.rows = 4;
                input.value = (Array.isArray(value) ? value : []).join('\n');
            } else {
                input = lernapps.el('input', 'form-control');
                input.type = s.type === 'number' ? 'number' : 'text';
                if (s.type === 'number') {
                    if (s.min !== undefined) input.min = s.min;
                    if (s.max !== undefined) input.max = s.max;
                    input.step = 'any';
                }
                if (s.type === 'text' && s.max_length) input.maxLength = s.max_length;
                input.value = value === null || value === undefined ? '' : String(value);
            }
            input.id = id;
            if (s.rows_list) {
                la_rows_list_field(group, s, input, prefix);
            } else {
                group.appendChild(input);
            }
            if (s.description && !s.rows_list) group.appendChild(lernapps.el('p', 'pv-la-hint', s.description));
        }
        group.setAttribute('data-key', s.key);
        root.appendChild(group);
    });
    root.querySelectorAll('.pv-la-rows-list').forEach(function (list) { la_rows_list_update(list); });
}

// ---------- the rows a »lines« setting names, as a list with the time ----------

// the exercises of an app (»rows_list«: a »tasks« setting, or a »lines« one
// that names rows of a grid): what is chosen, with the number of tasks and
// the time. Choosing happens in the app itself, which shows its exercises
// best (la_choose_field); a small app without a page for it has a short
// list to tick here. The chosen keys stand in a hidden field, as the server
// gets them
function la_rows_list_field(group, s, input, prefix) {
    var list = lernapps.el('div', 'pv-la-rows-list');
    list.setAttribute('data-testid', 'lernapp_rows_list');
    list.setAttribute('aria-live', 'polite');
    list.la_setting = s;
    list.la_input = input;
    list.la_count = s.rows_list.count_setting ? prefix + s.rows_list.count_setting : null;
    group.appendChild(list);
    input.hidden = true;
    group.classList.add('pv-la-exercises');
    group.appendChild(input);
    group.appendChild(s.choose || s.type === 'lines' ? la_choose_field(s, input, list) : la_tasks_field(s, input, list));
}

// ---------- choosing in the app itself (»choose«) ----------

// An app with a page of its own to choose exercises on (Karo: every
// exercise to look at) is opened there in a new tab, with what is chosen
// now; it comes back with LernApp.choose() as /lernapps#zuweisen=… in that
// tab, which hands the choice to this dialog through the browser's storage
// (la_choose_return) and closes. Without this dialog (its tab closed, or
// asleep on a phone) the dialog opens over there, as it was left here.
var LA_CHOOSING = 'la_choosing';   // the dialog that waits: {nonce, app, at, state}
var LA_CHOSEN = 'la_chosen';       // what the app sent: {nonce, settings}
var LA_CHOOSE_HOURS = 12;
var la_choosing = null;            // the nonce this dialog waits for

function la_store(key, value) {
    try {
        if (value === undefined) return JSON.parse(localStorage.getItem(key) || 'null');
        if (value === null) localStorage.removeItem(key); else localStorage.setItem(key, JSON.stringify(value));
    } catch (e) { /* no storage: the dialog opens over there */ }
    return null;
}

function la_choose_field(s, input, list) {
    var box = lernapps.el('div', 'pv-la-choose');
    var b = lernapps.el('button', 'btn btn-secondary pv-la-btn');
    b.type = 'button';
    b.setAttribute('data-testid', 'lernapp_choose');
    var i = lernapps.el('i', 'ti ti-external-link');
    i.setAttribute('aria-hidden', 'true');
    b.appendChild(i);
    b.appendChild(lernapps.el('span', null, 'In ' + la_assigning.app.title + ' auswählen'));
    var hint = lernapps.el('p', 'pv-la-hint');
    hint.setAttribute('aria-live', 'polite');
    hint.setAttribute('data-testid', 'lernapp_choose_hint');
    hint.hidden = true;
    box.appendChild(b);
    box.appendChild(hint);
    b.addEventListener('click', function () {
        var count = list.la_count ? document.getElementById(list.la_count) : null;
        var group = la_group();
        la_choosing = String(Date.now()) + Math.random().toString(36).slice(2, 10);
        la_store(LA_CHOOSING, { nonce: la_choosing, app: la_assigning.app_id, at: Date.now(), state: la_assign_state() });
        hint.textContent = 'Wähl in ' + la_assigning.app.title + (s.choose ? ' aus und tippe dort unten auf »Übernehmen«.' : ' aus und geh dort zurück zum Dashboard.') +
            ' Dann steht deine Auswahl hier.';
        hint.hidden = false;
        // (a »lines« setting: an app from before »choose«, it has a way of
        // its own to its page)
        window.open(!s.choose ? la_assigning.app.url : la_assigning.app.url + '#lernapp_auswahl=' + encodeURIComponent(JSON.stringify({
            tasks: la_rows_list_items(list),
            count: count && count.value !== '' ? Number(count.value) : null,
            grades: group.grades || [],
            course: group.course || null,
            given: la_given_list(s),
            // for the bar in the app (no names of students)
            label: (la_kind() === 'students' ? 'einzelne Schüler:innen' + (la_group().label ? ' in ' + la_group().label : '') : group.label || '') + (la_lesson ? ', ' + la_lesson.label : ''),
        })), '_blank');
    });
    // the choice came back: only the exercises and their number
    box.la_take = function (settings) {
        if (Array.isArray(settings[s.key])) input.value = settings[s.key].join('\n');
        var n = s.rows_list.count_setting;
        var count = list.la_count ? document.getElementById(list.la_count) : null;
        if (count && typeof settings[n] === 'number') count.value = settings[n];
        hint.textContent = 'Auswahl übernommen.';
        hint.hidden = false;
        la_rows_list_update(list);
        list.scrollIntoView({ block: 'center' });
    };
    return box;
}

// what the group already had, for the app's own page: [{key, date}]
function la_given_list(s) {
    var given = la_given(s);
    return Object.keys(given).map(function (k) { return { key: k, date: la_given_day(given[k][given[k].length - 1]) }; });
}

// in the waiting tab: the other one wrote the choice
function la_choose_arrived(e) {
    if (e.key !== LA_CHOSEN || !la_choosing) return;
    var chosen = la_store(LA_CHOSEN);
    var waiting = la_store(LA_CHOOSING);
    if (!chosen || !waiting || chosen.nonce !== la_choosing || waiting.nonce !== la_choosing) return;
    var box = document.querySelector('#lernappAssignModal.show .pv-la-choose');
    if (!box) return;
    box.la_take(chosen.settings);
    // taken: the other tab may close
    la_choosing = null;
    la_store(LA_CHOOSING, null);
}

// in the tab the app came back in; otherwise(state): nobody took it (state:
// how the dialog was left, or null)
function la_choose_return(app_id, settings, taken, otherwise) {
    var waiting = la_store(LA_CHOOSING);
    if (!waiting || waiting.app !== app_id || Date.now() - waiting.at > LA_CHOOSE_HOURS * 3600 * 1000) { otherwise(null); return; }
    var timer = null;
    var heard = function (e) {
        if (e.key !== LA_CHOOSING || la_store(LA_CHOOSING)) return;
        clearTimeout(timer);
        window.removeEventListener('storage', heard);
        la_store(LA_CHOSEN, null);
        taken();
    };
    window.addEventListener('storage', heard);
    timer = setTimeout(function () {
        window.removeEventListener('storage', heard);
        la_store(LA_CHOOSING, null);
        la_store(LA_CHOSEN, null);
        otherwise(waiting.state);
    }, 1500);
    la_store(LA_CHOSEN, { nonce: waiting.nonce, settings: settings });
}

// the dialog as it is filled in, to open it again elsewhere
function la_assign_state() {
    return {
        id: la_assigning.id, lesson_key: la_assigning.lesson_key, lesson: la_lesson,
        kind: la_kind(), course: document.getElementById('ti_lernapp_course').value, emails: la_emails(),
        due: document.getElementById('ti_lernapp_due').value,
        start_page: document.getElementById('ti_lernapp_start_page').checked,
        note: document.getElementById('ti_lernapp_assign_note').value,
        settings: la_settings_values() || {},
    };
}

function la_assign_reopen(app, state, settings) {
    var x = state.id ? LA.assignments.find(function (a) { return a.id === state.id; }) : null;
    la_assign_open(app, x ? Object.assign({}, x, { settings: Object.assign({}, state.settings, settings) }) : null,
        Object.assign({}, state.settings, settings), { lesson: state.lesson, lesson_key: state.lesson_key });
    document.querySelectorAll('input[name=ti_lernapp_kind]').forEach(function (r) { r.checked = r.value === state.kind; });
    if (state.course) document.getElementById('ti_lernapp_course').value = state.course;
    document.querySelectorAll('#lernapp_students input').forEach(function (box) {
        box.checked = state.emails.indexOf(box.getAttribute('data-email')) >= 0;
    });
    document.getElementById('ti_lernapp_due').value = state.due;
    document.getElementById('ti_lernapp_start_page').checked = state.start_page;
    document.getElementById('ti_lernapp_assign_note').value = state.note;
    la_students_count();
    la_kind_changed();
    la_due_changed();
}

// a small app's exercises to tick: under their headings, what isn't for
// the group's year or kind of course at the end
function la_tasks_field(s, input, list) {
    var box = lernapps.el('div', 'pv-la-tasks');
    box.setAttribute('data-testid', 'lernapp_tasks');
    var chosen = function () { return la_rows_list_items(list); };
    var part_of = function (r, keys) { return (r['in'] || []).some(function (k) { return keys.indexOf(k) >= 0; }); };
    // part of a chosen topic: it comes with it
    var show = function () {
        var keys = chosen();
        box.querySelectorAll('input').forEach(function (tick) {
            var inside = part_of(tick.la_row, keys);
            tick.checked = inside || keys.indexOf(tick.la_row.key) >= 0;
            tick.disabled = inside;
        });
    };
    var row = function (r, given) {
        var check = lernapps.el('div', 'form-check pv-la-task' + ((r['in'] || []).length ? ' pv-la-task-part' : ''));
        check.setAttribute('data-key', r.key);
        var tick = lernapps.el('input', 'form-check-input');
        tick.type = 'checkbox';
        tick.id = input.id + '_' + (la_task_seq += 1);
        tick.la_row = r;
        var label = lernapps.el('label', 'form-check-label', r.label);
        label.setAttribute('for', tick.id);
        if (r.tasks > 1) label.appendChild(lernapps.el('span', 'pv-la-task-facts', la_tasks_text(r.tasks)));
        if (r.given) {
            var had = lernapps.el('span', 'pv-la-task-given');
            had.setAttribute('data-testid', 'lernapp_task_given');
            var mark = lernapps.el('i', 'ti ti-history');
            mark.setAttribute('aria-hidden', 'true');
            had.appendChild(mark);
            had.appendChild(document.createTextNode(la_given_text(r.given, given)));
            label.appendChild(had);
        }
        check.appendChild(tick);
        check.appendChild(label);
        tick.addEventListener('change', function () {
            // (a topic chosen: its parts needn't be named as well)
            var keys = chosen().filter(function (k) {
                if (k === r.key) return false;
                var other = (box.la_rows || []).find(function (x) { return x.key === k; });
                return !(tick.checked && other && part_of(other, [r.key]));
            });
            if (tick.checked) keys.push(r.key);
            input.value = keys.join('\n');
            show();
            la_rows_list_update(list);
        });
        return check;
    };
    var fits = function (r, g) {
        if (r.grades && g.grades && g.grades.length && !r.grades.some(function (x) { return g.grades.indexOf(x) >= 0; })) return false;
        return !(r.course && g.course && r.course !== g.course);
    };
    var asked = 0;
    box.la_show = show;
    box.la_load = function () {
        var mine = (asked += 1);
        var given = la_given(s);
        api_call('/api/lernapp_tasks', { app_id: la_assigning.app_id, key: s.key, given: Object.keys(given) }, function (data) {
            if (!data.success || mine !== asked) return;
            box.la_rows = data.rows;
            var g = la_group();
            var by_key = {};
            data.rows.forEach(function (r) { by_key[r.key] = r; });
            // (a part is for the years of its topic)
            var here = function (r) { return fits(r, g) && (r['in'] || []).every(function (k) { return !by_key[k] || fits(by_key[k], g); }); };
            box.textContent = '';
            var part = function (rows) {
                var heading = null;
                rows.forEach(function (r) {
                    if (r.group && r.group !== heading) box.appendChild(lernapps.el('div', 'pv-la-students-klasse', r.group));
                    heading = r.group;
                    box.appendChild(row(r, given));
                });
            };
            part(data.rows.filter(here));
            var others = data.rows.filter(function (r) { return !here(r); });
            if (others.length) {
                box.appendChild(lernapps.el('h6', 'pv-la-tasks-others', 'Für andere Klassenstufen'));
                part(others);
            }
            show();
        });
    };
    return box;
}

function la_rows_list_items(list) {
    return list.la_input.value.split('\n').map(function (x) { return x.trim(); }).filter(function (x) { return x !== ''; });
}

function la_rows_list_update(list) {
    var items = la_rows_list_items(list);
    if (items.length === 0 || !la_assigning) {
        list.la_asked = null;
        list.la_data = la_rows_none();
        la_rows_list_render(list);
        return;
    }
    var given = la_given(list.la_setting);
    var asked = list.la_asked = {};
    api_call('/api/lernapp_rows_list', { app_id: la_assigning.app_id, key: list.la_setting.key, items: items, given: Object.keys(given) }, function (data) {
        if (!data.success || list.la_asked !== asked) return;
        list.la_given = given;
        list.la_data = data;
        la_rows_list_render(list);
    });
}

// »4 Minuten«, from 10 on in fives, from two hours on in half hours: the
// estimate isn't more exact
function la_minutes_text(m) {
    if (m < 9.5) {
        var n = Math.max(1, Math.round(m));
        return n + (n === 1 ? ' Minute' : ' Minuten');
    }
    var r = Math.round(m / 5) * 5;
    if (r < 120) return r + ' Minuten';
    return String(Math.round(m / 30) / 2).replace('.', ',') + ' Stunden';
}

function la_tasks_text(n) {
    return n === 1 ? '1 Aufgabe' : n + ' Aufgaben';
}

// where the tasks come from; how long it takes stands at the number each
// student does (»count_setting«), one time only
function la_rows_list_render(list) {
    var data = list.la_data || la_rows_none();
    list.textContent = '';
    if (data.tasks === 0 && data.unknown === 0) {
        list.appendChild(lernapps.el('p', 'pv-la-hint pv-la-rows-empty', 'Noch nichts ausgewählt. Dann suchen sich die Schüler:innen selbst etwas aus.'));
    }
    if (data.groups.length > 0) {
        var lines = lernapps.el('ul', 'pv-la-rows-groups');
        data.groups.forEach(function (g) {
            lines.appendChild(lernapps.el('li', 'pv-la-rows-group', g.name + ': ' + la_tasks_text(g.tasks)));
        });
        list.appendChild(lines);
    }
    // not by accident twice
    if ((data.again || []).length > 0) {
        var again = lernapps.el('div', 'pv-la-rows-again');
        again.setAttribute('data-testid', 'lernapp_rows_again');
        var mark = lernapps.el('i', 'ti ti-history');
        mark.setAttribute('aria-hidden', 'true');
        again.appendChild(mark);
        var lines_again = lernapps.el('ul');
        data.again.forEach(function (g) {
            lines_again.appendChild(lernapps.el('li', null, g.label + ': ' + la_given_text(g, list.la_given)));
        });
        again.appendChild(lines_again);
        list.appendChild(again);
    }
    if (data.unknown > 0) {
        list.appendChild(lernapps.el('p', 'pv-la-hint pv-la-bad', data.unknown === 1
            ? '1 Eintrag kennt die App nicht, er zählt nicht.'
            : data.unknown + ' Einträge kennt die App nicht, sie zählen nicht.'));
    }
    if (data.groups.length > 0 || data.unknown > 0) {
        var clear = lernapps.el('button', 'btn btn-secondary btn-sm pv-la-btn', 'Auswahl leeren');
        clear.type = 'button';
        clear.addEventListener('click', function () {
            list.la_input.value = '';
            la_rows_list_update(list);
            var tree = list.parentNode.querySelector('.pv-la-tasks');
            if (tree) tree.la_show();
        });
        list.appendChild(clear);
    }
    var count = list.la_count ? document.getElementById(list.la_count) : null;
    if (!list.la_time) {
        list.la_time = lernapps.el('p', 'pv-la-rows-time');
        list.la_time.setAttribute('data-testid', 'lernapp_rows_time');
        list.la_time.setAttribute('aria-live', 'polite');
        (count || list).insertAdjacentElement('afterend', list.la_time);
        if (count) count.addEventListener('input', function () { la_rows_list_render(list); });
    }
    list.la_time.textContent = la_rows_time_text(data.tasks, data.minutes, count ? Number(count.value) : 0);
    list.la_time.hidden = list.la_time.textContent === '';
}

function la_rows_none() {
    return { groups: [], tasks: 0, minutes: null, unknown: 0 };
}

// minutes: of all chosen tasks, or null; count: how many each student does
// (0: nothing said)
function la_rows_time_text(tasks, minutes, count) {
    if (tasks === 0) return '';
    var n = count > 0 ? Math.min(count, tasks) : tasks;
    var time = typeof minutes === 'number' ? 'das dauert etwa ' + la_minutes_text(minutes / tasks * n) + '.' : null;
    if (!(count > 0)) return time ? 'Zusammen ' + la_tasks_text(tasks) + ', ' + time : '';
    return 'Jede:r löst ' + (tasks === 1 ? '1 Aufgabe' : n === tasks ? (tasks === 2 ? 'beide' : 'alle ' + tasks) + ' Aufgaben' : n + ' von ' + tasks + ' Aufgaben') +
        (time ? ', ' + time : '.');
}

// what the form holds: {key: value}; the server checks it
function la_settings_read(settings, prefix) {
    var out = {};
    settings.forEach(function (s) {
        var id = prefix + s.key;
        if (s.type === 'choice') {
            var checked = document.querySelector('input[name=' + id + ']:checked');
            out[s.key] = checked ? checked.value : s['default'];
        } else if (s.type === 'lines' || s.type === 'tasks') {
            out[s.key] = document.getElementById(id).value.split('\n').map(function (x) { return x.trim(); }).filter(function (x) { return x !== ''; });
        } else if (s.type === 'number') {
            var v = document.getElementById(id).value.trim();
            out[s.key] = v === '' ? null : Number(v);
        } else {
            out[s.key] = document.getElementById(id).value.trim();
        }
    });
    return out;
}

// what the teacher chose for the assignment, or null if it has no settings
function la_settings_values() {
    return la_settings_shown.length === 0 ? null : la_settings_read(la_settings_shown, 'ti_lernapp_setting_');
}

// »Deine Einstellungen« of an app; back: from the assign dialog, which
// opens again afterwards (with what was filled in)
function la_my_settings_open(app, back) {
    la_my_settings_app = { app: app, back: back };
    document.getElementById('lernapp_my_settings_app').textContent = app.title || '';
    var root = document.getElementById('lernapp_my_settings');
    root.textContent = '';
    la_settings_form(root, la_my_settings_declared(app), app.my_settings || {}, 'ti_lernapp_my_setting_');
    la_my_settings_error(null);
    $('#lernappMySettingsModal').modal('show');
}

function la_my_settings_error(text) {
    var p = document.getElementById('lernapp_my_settings_error');
    p.textContent = text || '';
    p.hidden = !text;
    if (text) p.scrollIntoView({ block: 'nearest' });
}

function la_my_settings_submit() {
    var shown = la_my_settings_app;
    if (!shown) return;
    var button = document.getElementById('bu_save_lernapp_my_settings');
    button.disabled = true;
    var settings = la_settings_read(la_my_settings_declared(shown.app), 'ti_lernapp_my_setting_');
    api_call('/api/lernapp_teacher_settings', { app_id: shown.app.id, settings: settings }, function (result) {
        button.disabled = false;
        if (!result.success) return;
        if (!result.ok) { la_my_settings_error(result.message); return; }
        shown.app.my_settings = result.my_settings;
        $('#lernappMySettingsModal').modal('hide');
    });
}

function la_assign_submit() {
    var kind = la_kind();
    if (!kind) { la_assign_error('Bitte wähle, für wen.'); return; }
    var data = {
        kind: kind,
        due: document.getElementById('ti_lernapp_due').value || '',
        start_page: document.getElementById('ti_lernapp_start_page').checked,
        note: document.getElementById('ti_lernapp_assign_note').value.trim(),
    };
    if (kind === 'course') data.lesson_key = document.getElementById('ti_lernapp_course').value;
    if (kind === 'students') {
        data.emails = la_emails();
        if (data.emails.length === 0) { la_assign_error('Bitte wähle mindestens eine Person.'); return; }
    }
    // in the Kursbuch: the lesson it moves with; single students of a
    // course: it stands in the course's lesson
    if (la_lesson) {
        data.lesson_key = la_lesson.lesson_key;
        data.lesson_offset = la_lesson.offset;
    } else if (kind === 'students' && la_assigning.lesson_key) {
        data.lesson_key = la_assigning.lesson_key;
    }
    var settings = la_settings_values();
    if (settings) data.settings = settings;
    if (la_assigning.id) data.id = la_assigning.id; else data.app_id = la_assigning.app_id;
    var button = document.getElementById('bu_save_lernapp_assign');
    button.disabled = true;
    api_call(la_assigning.id ? '/api/lernapp_assignment_update' : '/api/lernapp_assign', data, function (result) {
        button.disabled = false;
        if (!result.success) return;
        if (!result.ok) { la_assign_error(result.message); return; }
        LA.assignments = result.assignments;
        LA.assignments_changed();
        $('#lernappAssignModal').modal('hide');
    });
}
