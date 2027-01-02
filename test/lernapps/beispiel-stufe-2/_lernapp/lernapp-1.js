// SPDX-FileCopyrightText: 2026 Autor:innen des Schul-Dashboards
// SPDX-License-Identifier: MIT
//
// lernapp-1.js – die Schnittstelle zwischen einer Lern-App und dem
// Schul-Dashboard (Vorgaben: doc/Lern-Apps.md, »Die Schnittstelle«).
//
// Eingebunden als <script src="_lernapp/lernapp-1.js"></script>. Auf der
// Plattform liefert der App-Host neben dieser Datei _lernapp/app.json aus
// (Stufe, Zweck, Adresse des Dashboards). Fehlt sie (lokal, anderer Server),
// läuft das Skript lokal: niemand wird angemeldet, gespeichert wird im
// localStorage, Meldungen landen in der Konsole; ?lernapp-debug zeigt eine
// Leiste zum Ausprobieren.

(function () {
    'use strict';
    if (window.LernApp) return;

    var VERSION = 1;
    // starts already counted for »Nutzung« on this page (opened())
    var sentStarts = {};
    var STATE_MAX = 100 * 1024;
    var KEY_PATTERN = /^[a-z][a-z0-9_]{0,39}$/;
    var START_PATTERN = /^[a-z0-9][a-z0-9-]{0,38}[a-z0-9]$|^[a-z0-9]$/;
    var LEVEL_NAMES = {
        0: 'Stufe 0: Nur auf dem Gerät',
        1: 'Stufe 1: Lernstand im Dashboard',
        2: 'Stufe 2: Lernstand und Zahlen für die Lehrkraft'
    };

    var script = document.currentScript;
    var base = new URL('.', script && script.src ? script.src : location.href);
    var root = new URL('..', base);
    var params = new URLSearchParams(location.search);
    var debug = params.has('lernapp-debug');

    // the page's last errors: technical details of a report (»Fehler
    // melden«); on the platform each kind also goes to the app's teacher by
    // itself, once per page view, without a name (sendErrors)
    var pageErrors = [];
    var errorQueue = [];
    var errorsSeen = {};
    var ERRORS_PER_PAGE = 5;
    function noteError(text, source) {
        text = String(text).slice(0, 300);
        source = source ? String(source).slice(0, 200) : '';
        pageErrors.push(text + (source ? ' (' + source + ')' : ''));
        if (pageErrors.length > 5) pageErrors.shift();
        var key = text + '|' + source;
        if (errorsSeen[key] || Object.keys(errorsSeen).length >= ERRORS_PER_PAGE) return;
        errorsSeen[key] = true;
        errorQueue.push({ text: text, quelle: source });
        sendErrors();
    }
    window.addEventListener('error', function (e) {
        // not from the app: browser extensions, scripts of other sites
        if (e.filename && e.filename.indexOf(location.origin + '/') !== 0) return;
        if (!e.filename && (!e.message || e.message === 'Script error.')) return;
        if (/ResizeObserver loop/.test(e.message || '')) return;
        noteError(e.message || 'Fehler', e.filename ? e.filename.slice(location.origin.length) + ':' + e.lineno + ':' + e.colno : '');
    });
    window.addEventListener('unhandledrejection', function (e) {
        var r = e.reason;
        noteError('Promise: ' + (r && r.message ? r.message : String(r)), '');
    });
    // what the browser blocked (the app may only load its own files): without
    // this only a missing picture or sound shows it. Of the blocked address
    // only the server – the rest may hold what somebody typed.
    window.addEventListener('securitypolicyviolation', function (e) {
        var blocked = e.blockedURI || '';
        var file = e.sourceFile || '';
        // browser extensions
        if (/^[a-z-]*extension/i.test(blocked) || /^[a-z-]*extension:/i.test(file)) return;
        var server = (/^(?:https?|wss?):\/\/[^\/?#]+/i.exec(blocked) || [])[0];
        var what = server ? 'Zugriff auf einen anderen Server blockiert: ' + server : 'Vom Browser blockiert: ' + blocked.split(':')[0];
        var own = file.indexOf(location.origin + '/') === 0;
        noteError(what + ' (' + (e.effectiveDirective || e.violatedDirective) + ')',
            own ? file.slice(location.origin.length).split(/[?#]/)[0] + ':' + e.lineNumber + ':' + e.columnNumber : '');
    });

    // ---------- small helpers ----------

    function storageGet(store, key) {
        try { return window[store].getItem(key); } catch (e) { return null; }
    }
    function storageSet(store, key, value) {
        try {
            if (value === null) window[store].removeItem(key);
            else window[store].setItem(key, value);
        } catch (e) { /* storage off: nothing to keep */ }
    }
    function fetchJson(url, options) {
        return fetch(url, Object.assign({ credentials: 'omit', cache: 'no-cache' }, options || {})).then(function (r) {
            if (!r.ok) {
                var error = new Error('HTTP ' + r.status);
                error.status = r.status;
                throw error;
            }
            return r.status === 204 ? null : r.json();
        });
    }
    function isPlainObject(x) {
        return x !== null && typeof x === 'object' && !Array.isArray(x);
    }
    function fail(message) {
        return Promise.reject(new Error('LernApp: ' + message));
    }
    function systemTheme() {
        return window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
    }
    function setTheme(theme) {
        document.documentElement.setAttribute('data-theme', theme === 'dark' ? 'dark' : 'light');
    }
    // light or dark: the debug bar's choice, the one made in the info panel
    // (for this app on this device), the dashboard's, else the device's
    var THEME_KEY = 'lernapp:farben';
    var sessionTheme = null;
    function chosenTheme() {
        try {
            var t = deviceStorage.getItem(THEME_KEY);
            return t === 'light' || t === 'dark' ? t : null;
        } catch (e) { return null; }
    }
    function currentTheme() {
        return debugTheme || chosenTheme() || sessionTheme || systemTheme();
    }
    // while the app is open; an app sees it at data-theme
    function applyTheme() {
        info.theme = currentTheme();
        setTheme(info.theme);
        document.querySelectorAll('lernapp-info').forEach(function (host) {
            host.classList.toggle('dark', info.theme === 'dark');
        });
    }
    function chooseTheme(theme) {
        try {
            if (theme) deviceStorage.setItem(THEME_KEY, theme);
            else deviceStorage.removeItem(THEME_KEY);
        } catch (e) { /* storage off: it can't be kept */ }
        applyTheme();
    }
    // the device switches between light and dark while the app is open (some
    // do in the evening)
    function followSystemTheme() {
        if (!window.matchMedia) return;
        var query = window.matchMedia('(prefers-color-scheme: dark)');
        var changed = applyTheme;
        // (older Safari only has addListener)
        if (query.addEventListener) query.addEventListener('change', changed);
        else if (query.addListener) query.addListener(changed);
    }

    // ---------- the student view ----------

    // a teacher opened the app as the students of her assignment get it (the
    // dashboard says so in the fragment, beside the token): nothing is saved
    // or reported, everything stays in this tab until she ends it. Known
    // before the app's own scripts run, so that an app that keeps something in
    // localStorage starts empty too and doesn't touch what is there.
    var VIEW_KEY = 'lernapp:ansicht';
    var studentView = (function () {
        var old = storageGet('sessionStorage', VIEW_KEY);
        var h = new URLSearchParams(location.hash.replace(/^#/, ''));
        if (!h.has('lernapp_token')) return old;
        var now = /^[0-9A-Za-z]{8,64}$/.test(h.get('lernapp_ansicht') || '') ? h.get('lernapp_ansicht') : null;
        // another view, or none any more: nothing of the old one stays
        if (now !== old) clearView();
        if (now) storageSet('sessionStorage', VIEW_KEY, now);
        return now;
    })();
    // what this browser keeps also while the student view is on
    var deviceStorage = null;
    try { deviceStorage = window.localStorage; } catch (e) { /* storage off */ }
    function clearView() {
        try {
            Object.keys(sessionStorage).forEach(function (k) { sessionStorage.removeItem(k); });
        } catch (e) { /* storage off */ }
    }
    if (studentView) {
        try {
            Object.defineProperty(window, 'localStorage', { configurable: true, get: function () { return window.sessionStorage; } });
            // an app that empties it (»Von vorn beginnen«) stays in the
            // view: what this script keeps isn't the app's
            Storage.prototype.clear = function () {
                var store = this;
                Object.keys(store).forEach(function (k) { if (k.indexOf('lernapp:') !== 0) store.removeItem(k); });
            };
        } catch (e) { /* the browser doesn't allow it: the app sees its own */ }
    }

    // no flicker at the start: included in <head> (as the guide says), the
    // page's content stays hidden until ready() is settled – or the browser
    // went to the login – and shows at once with what the app built by then.
    // A start that takes longer than 0.4 s shows a quiet bar at the top, over
    // the page (nothing moves); after eight seconds the page shows anyway.
    var START_BAR_AFTER = 400;
    var START_SHOW_AFTER = 8000;
    var startStyle = null;
    var startBar = null;
    function showPage() {
        if (startStyle && startStyle.parentNode) startStyle.parentNode.removeChild(startStyle);
        if (startBar && startBar.parentNode) startBar.parentNode.removeChild(startBar);
        startStyle = null;
        startBar = null;
    }
    function addStartBar() {
        if (!startStyle || startBar) return;
        // its own element with a shadow root: the app's styles don't reach it
        startBar = document.createElement('lernapp-startet');
        startBar.setAttribute('role', 'progressbar');
        startBar.setAttribute('aria-label', 'Die App startet');
        startBar.setAttribute('data-testid', 'lernapp_startet');
        startBar.style.cssText = 'display: block; position: fixed; top: 0; left: 0; right: 0; height: 3px; ' +
            'overflow: hidden; visibility: visible; pointer-events: none; z-index: 2147483647;';
        var shadow = startBar.attachShadow ? startBar.attachShadow({ mode: 'open' }) : startBar;
        shadow.innerHTML = '<style>' +
            '.lauf { position: absolute; top: 0; bottom: 0; left: -30%; width: 30%; border-radius: 2px; ' +
            'background: #8a94a3; opacity: 0.8; animation: lauf 1.4s ease-in-out infinite; }' +
            '@keyframes lauf { from { left: -30%; } to { left: 100%; } }' +
            '@media (prefers-reduced-motion: reduce) { .lauf { animation: none; left: 0; width: 100%; opacity: 0.4; } }' +
            '</style><div class="lauf"></div>';
        document.body.appendChild(startBar);
    }
    if (!document.body && document.head) {
        startStyle = document.createElement('style');
        startStyle.textContent = 'body { visibility: hidden !important; }';
        document.head.appendChild(startStyle);
        setTimeout(function () { if (startStyle) whenBodyReady(addStartBar); }, START_BAR_AFTER);
        setTimeout(showPage, START_SHOW_AFTER);
    }

    // a script file of the app that doesn't arrive (the connection was gone
    // for a moment) would leave the page empty without a word, and the
    // browser doesn't ask for it again. Once, the page reloads by itself –
    // only if the file can be reached again: without a connection a reload
    // ends on the browser's own error page. Otherwise a message with a
    // button. A file that isn't there at all (404) goes to the app's teacher
    // as an error, the rest of the app runs on. Only what the page itself
    // loads (until its load event): later the app handles it.
    var RELOAD_AFTER = 1000;
    var PROBE_MAX = 8000;
    var reloadedKey = 'lernapp:' + root.pathname + ':neu_geladen';
    var missing = false;
    function onMissing(e) {
        var s = e.target;
        if (missing || !(s instanceof HTMLScriptElement)) return;
        // not the app's: browser extensions, blocked scripts of other servers
        if (s.src && s.src.indexOf(location.origin + '/') !== 0) return;
        missing = true;
        // (an inline module: one of its imports, the browser doesn't say which)
        var file = s.src || location.href;
        console.error('LernApp: Eine Skriptdatei ist nicht angekommen: ' + file);
        setTimeout(function () {
            probe(file).then(function (status) {
                var reachable = status > 0 && status < 500;
                if (reachable && !storageGet('sessionStorage', reloadedKey)) {
                    storageSet('sessionStorage', reloadedKey, '1');
                    // storage off: nothing would stop the next reload
                    if (storageGet('sessionStorage', reloadedKey)) { location.reload(); return; }
                }
                if (status === 404) noteError('Skriptdatei fehlt', file.slice(location.origin.length));
                else whenBodyReady(askToLoadAgain);
            });
        }, RELOAD_AFTER);
    }
    window.addEventListener('error', onMissing, true);
    window.addEventListener('load', function () {
        window.removeEventListener('error', onMissing, true);
        if (!missing) storageSet('sessionStorage', reloadedKey, null);
    });

    // the status the server answers with, 0 without an answer
    function probe(url) {
        return Promise.race([
            fetch(url, { cache: 'reload', credentials: 'same-origin', redirect: 'manual' }).then(function (r) {
                // the way to the login
                return r.type === 'opaqueredirect' ? 302 : r.status;
            }, function () { return 0; }),
            new Promise(function (resolve) { setTimeout(function () { resolve(0); }, PROBE_MAX); })
        ]);
    }

    // as early as possible, so the page doesn't flash in the wrong colours
    var debugTheme = debug ? storageGet('sessionStorage', 'lernapp-debug:theme') : null;
    setTheme(currentTheme());

    // ---------- what the app declares ----------

    // the parts of lernapp.json the script needs, checked
    function cleanManifest(m) {
        var out = { feedback: 'mit_namen', starts: [], settings: [], teacher_view: [], results: [] };
        if (!isPlainObject(m)) return out;
        if (['mit_namen', 'anonym'].indexOf(m.feedback) >= 0) out.feedback = m.feedback;
        if (Array.isArray(m.starts)) {
            out.starts = m.starts.filter(function (s) {
                return isPlainObject(s) && typeof s.id === 'string' && START_PATTERN.test(s.id);
            });
        }
        if (Array.isArray(m.settings)) {
            out.settings = m.settings.filter(function (s) {
                return isPlainObject(s) && typeof s.key === 'string' && KEY_PATTERN.test(s.key);
            });
        }
        ['teacher_view', 'results'].forEach(function (k) {
            if (Array.isArray(m[k])) {
                out[k] = m[k].filter(function (v) {
                    return isPlainObject(v) && typeof v.key === 'string' && KEY_PATTERN.test(v.key);
                });
            }
        });
        return out;
    }

    function defaultSettings(manifest) {
        var settings = {};
        manifest.settings.forEach(function (s) {
            if (s.default !== undefined) settings[s.key] = s.default;
            else if (s.type === 'lines' || s.type === 'tasks') settings[s.key] = [];
            else settings[s.key] = null;
        });
        return settings;
    }

    // the values of report() and result(): only declared keys; numbers,
    // grids with declared rows and values, tables with declared rows and
    // columns and whole numbers (rows from a file, »rows_from«: the dashboard
    // knows them and leaves out others)
    function checkValues(values, declared, extra) {
        if (!isPlainObject(values)) return 'erwartet ein Objekt';
        var byKey = {};
        declared.forEach(function (d) { byKey[d.key] = d; });
        var keys = Object.keys(values).filter(function (k) { return !(extra && k in extra); });
        for (var i = 0; i < keys.length; i++) {
            var key = keys[i];
            var d = byKey[key];
            if (!d) return '»' + key + '« ist in lernapp.json nicht deklariert';
            var v = values[key];
            if (d.type === 'grid' || d.type === 'table') {
                var word = d.type === 'grid' ? 'Raster' : 'Tabelle';
                if (!isPlainObject(v)) return '»' + key + '« ist ein Objekt mit den Zeilen (' + word + ')';
                var rows = (d.rows || []).map(function (r) { return r.key; });
                var allowed = (d.values || d.columns || []).map(function (r) { return r.key; });
                for (var row in v) {
                    if (!d.rows_from && rows.indexOf(row) < 0) return word + ' »' + key + '«: unbekannte Zeile »' + row + '«';
                    if (d.type === 'grid') {
                        if (allowed.indexOf(v[row]) < 0) return 'Raster »' + key + '«: unbekannter Wert in »' + row + '«';
                        continue;
                    }
                    if (!isPlainObject(v[row])) return 'Tabelle »' + key + '«: »' + row + '« ist ein Objekt mit den Spalten';
                    for (var column in v[row]) {
                        if (allowed.indexOf(column) < 0) return 'Tabelle »' + key + '«: unbekannte Spalte »' + column + '« in »' + row + '«';
                        var n = v[row][column];
                        if (typeof n !== 'number' || !isFinite(n) || n < 0 || Math.floor(n) !== n) return 'Tabelle »' + key + '«: »' + row + '«, »' + column + '« ist keine ganze Zahl ab 0';
                    }
                }
            } else if (typeof v !== 'number' || !isFinite(v)) {
                return '»' + key + '« ist keine Zahl';
            }
        }
        return null;
    }

    // ---------- start: platform or local ----------

    var app = null;          // _lernapp/app.json on the platform, else null
    var manifest = cleanManifest(null);
    var level = null;        // null: unknown (local without lernapp.json)
    var info = null;         // what ready() gives
    var token = null;
    var prefix = 'lernapp:' + root.pathname + ':';
    var problem = null;      // a message for the info panel
    var reported = { report: null, result: null };

    function loginUrl() {
        var path = location.pathname + location.search;
        return app.dashboard + '/lernapp/login?app=' + encodeURIComponent(app.id) +
            (app.test ? '&test=' + encodeURIComponent(app.test.commit) : '') +
            (studentView ? '&ansicht=' + encodeURIComponent(studentView) : '') +
            '&path=' + encodeURIComponent(path);
    }

    function api(method, path, body, keepalive) {
        var options = {
            method: method,
            headers: { 'Authorization': 'Bearer ' + token },
            keepalive: !!keepalive
        };
        if (body !== undefined) {
            options.headers['Content-Type'] = 'application/json';
            options.body = JSON.stringify(body);
        }
        return fetchJson(app.dashboard + '/api/lernapp/v1/' + path, options);
    }

    // errors the page ran into, to the app's teacher (no name; once ready()
    // is there, with a login – locally nothing is sent)
    function sendErrors() {
        if (!info || !app || !token) return;
        while (errorQueue.length) {
            api('PUT', 'fehler', errorQueue.shift(), true).catch(function () { /* nothing to do */ });
        }
    }

    // a teacher comes to choose exercises for an assignment (»Zuweisen«, a
    // setting with "choose": true): what is chosen so far, in the fragment.
    // Kept for this tab, the way over the login would lose it
    var choice = (function () {
        var key = 'lernapp-auswahl';
        var hash = location.hash.replace(/^#/, '');
        if (/^lernapp_auswahl(=|$)/.test(hash)) {
            storageSet('sessionStorage', key, new URLSearchParams(hash).get('lernapp_auswahl') || '{}');
            history.replaceState(history.state, '', location.pathname + location.search);
        }
        var c = storageGet('sessionStorage', key);
        try { c = c ? JSON.parse(c) : null; } catch (e) { c = null; }
        if (!isPlainObject(c)) return null;
        return {
            tasks: Array.isArray(c.tasks) ? c.tasks.filter(function (k) { return typeof k === 'string'; }) : [],
            count: typeof c.count === 'number' ? c.count : null,
            grades: Array.isArray(c.grades) ? c.grades.filter(function (g) { return typeof g === 'number'; }) : [],
            course: c.course === 'LK' || c.course === 'GK' ? c.course : null,
            // (for the bar, not for the app)
            label: typeof c.label === 'string' ? c.label.slice(0, 100) : '',
            // what the group already had, and when last
            given: Array.isArray(c.given) ? c.given.filter(function (g) { return isPlainObject(g) && typeof g.key === 'string'; }).map(function (g) {
                return { key: g.key, date: typeof g.date === 'string' ? g.date : null };
            }) : []
        };
    })();

    // the token comes back from the dashboard in the fragment
    function takeTokenFromFragment() {
        var hash = location.hash.replace(/^#/, '');
        if (hash.indexOf('lernapp_token=') < 0) return false;
        var h = new URLSearchParams(hash);
        var t = h.get('lernapp_token');
        h.delete('lernapp_token');
        h.delete('lernapp_ansicht');
        var rest = h.toString();
        history.replaceState(history.state, '', location.pathname + location.search + (rest ? '#' + rest : ''));
        if (t && /^[0-9A-Za-z]{16,64}$/.test(t)) {
            storageSet('sessionStorage', prefix + 'token', t);
            // the host's login page counts its tries (a cookie that doesn't
            // stay): this one arrived
            try { sessionStorage.removeItem('lernapp-anmelden'); } catch (e) { /* nothing kept */ }
            return true;
        }
        return false;
    }

    function goLogin() {
        // at most once a minute: a loop would keep the page jumping
        var last = Number(storageGet('sessionStorage', prefix + 'login_at') || 0);
        if (Date.now() - last < 60 * 1000) {
            problem = 'Die Anmeldung über das Dashboard hat nicht geklappt. Lade die Seite in einer Minute neu.';
            return false;
        }
        storageSet('sessionStorage', prefix + 'login_at', String(Date.now()));
        location.replace(loginUrl());
        return true;
    }

    // on the platform every app needs the dashboard's login (all levels)
    function startOnline() {
        var fresh = takeTokenFromFragment();
        token = storageGet('sessionStorage', prefix + 'token');
        if (!token) {
            if (goLogin()) return new Promise(function () {});
            return Promise.resolve(null);
        }
        var assignment = params.get('freischaltung');
        var query = [];
        if (assignment && /^[0-9A-Za-z]{8,64}$/.test(assignment)) query.push('freischaltung=' + assignment);
        // the start it was opened with counts for »Nutzung« (the dashboard
        // takes only starts the app declares)
        var opening = params.get('start');
        if (opening && START_PATTERN.test(opening)) {
            query.push('start=' + encodeURIComponent(opening));
            sentStarts[opening] = true;
        }
        query = query.length ? '?' + query.join('&') : '';
        return api('GET', 'session' + query).then(function (session) {
            storageSet('sessionStorage', prefix + 'login_at', null);
            return session;
        }, function (error) {
            if (error.status === 401) {
                storageSet('sessionStorage', prefix + 'token', null);
                token = null;
                if (!fresh && goLogin()) return new Promise(function () {});
                problem = problem || 'Die Anmeldung über das Dashboard hat nicht geklappt.';
                return null;
            }
            problem = 'Das Dashboard ist gerade nicht erreichbar. Gespeichert wird, sobald es wieder da ist.';
            return null;
        });
    }

    function startLocal() {
        var role = debug ? storageGet('sessionStorage', 'lernapp-debug:role') : null;
        var withAssignment = debug && storageGet('sessionStorage', 'lernapp-debug:assignment') === '1';
        return Promise.resolve({
            // (#lernapp_auswahl: to try the page for choosing)
            role: choice ? 'teacher' : ['guest', 'student', 'teacher'].indexOf(role) >= 0 ? role : 'guest',
            first_name: null,
            // »7«, »12 LK« in the debug bar
            grade: parseInt((debug && storageGet('sessionStorage', 'lernapp-debug:grade')) || '', 10) || null,
            course: /[LG]K$/.test((debug && storageGet('sessionStorage', 'lernapp-debug:grade')) || '') ? storageGet('sessionStorage', 'lernapp-debug:grade').slice(-2) : null,
            theme: debugTheme,
            assignment: withAssignment ? { id: 'lokal', start: null, class_totals: null } : null
        });
    }

    // locally, an app that serves a folder ("dir": "app"): lernapp.json lies
    // above it, as in the repository – only if its "dir" is this folder
    function localManifestAbove(levels) {
        if (levels > 3) return Promise.reject(new Error('no lernapp.json'));
        var up = new Array(levels + 1).join('../');
        return fetchJson(new URL(up + 'lernapp.json', root)).then(function (m) {
            var dir = isPlainObject(m) && typeof m.dir === 'string' ? m.dir.replace(/^\.\//, '').replace(/\/+$/, '') : '';
            var folders = root.pathname.replace(/\/+$/, '').split('/').slice(-levels).join('/');
            if (!dir || dir === '.' || dir !== folders) throw new Error('not this folder');
            return m;
        }, function () {
            return localManifestAbove(levels + 1);
        });
    }

    // ---------- back closes the platform's panels first ----------

    // The back gesture, key or button closes an open panel (info, »Fehler
    // melden«) instead of leaving the app's view: while one is open, an entry
    // of its own lies on top of the history, a copy of the app's entry with a
    // mark. The app's own popstate handlers never hear of it – this listener
    // is the first one (the script stands in the <head>).
    var LAYER_MARK = 'lernapp_fenster';
    var layer = null;          // the open panel: { id, close, length }
    var ownBack = null;        // our own history.back() is under way: what comes after it

    var historyGo = history.go;

    function layerMark(state) {
        return isPlainObject(state) && typeof state[LAYER_MARK] === 'string' ? state[LAYER_MARK] : null;
    }

    function removeEntry(then) {
        ownBack = then ? [then] : [];
        var mine = ownBack;
        historyGo.call(history, -1);
        // should the browser not answer: go on without
        setTimeout(function () { if (ownBack === mine) backDone(); }, 1000);
    }

    function backDone() {
        var todo = ownBack;
        ownBack = null;
        todo.forEach(function (f) { f(); });
    }

    window.addEventListener('popstate', function (e) {
        if (ownBack) {
            e.stopImmediatePropagation();
            backDone();
            return;
        }
        if (!layer || layerMark(e.state) === layer.id) return;
        e.stopImmediatePropagation();
        var l = layer;
        layer = null;
        l.close(true);
    });

    // close(byBack): hides the panel. Only one panel at a time.
    function openLayer(close) {
        var l = { id: Math.random().toString(36).slice(2), close: close, length: 0 };
        var old = layer;
        layer = l;
        if (old) {
            old.close(false);
            if (layerMark(history.state) === old.id) {
                // the new panel takes the entry over
                l.id = old.id;
                l.length = old.length;
                return l;
            }
        }
        function add() {
            if (layer !== l) return;
            // entries nobody touched the page for: Chrome skips them anyway
            if (navigator.userActivation && !navigator.userActivation.hasBeenActive) return;
            var state = history.state;
            if (state !== null && !isPlainObject(state)) return;
            state = Object.assign({}, state);
            state[LAYER_MARK] = l.id;
            try { history.pushState(state, ''); } catch (e) { return; }
            l.length = history.length;
        }
        if (ownBack) ownBack.push(add); else add();
        return l;
    }

    // the panel goes another way (its button, Escape, a reload): its entry
    // goes too, if it is still the top one
    function closeLayer(l, then) {
        var mine = !!l && layer === l;
        if (mine) layer = null;
        if (mine && !ownBack && layerMark(history.state) === l.id && history.length === l.length) removeEntry(then);
        else if (then) then();
    }

    // the app itself goes back while a panel is open (its key, a timer): the
    // panel closes and its entry goes first, so the app's steps are its own
    function appGoes(steps) {
        var go = function () { historyGo.call(history, steps); };
        if (ownBack) { ownBack.push(go); return; }
        if (!layer || !(steps < 0)) { go(); return; }
        var l = layer;
        l.close(false);
        closeLayer(l, go);
    }
    history.go = function (steps) { appGoes(Number(steps) || 0); };
    history.back = function () { appGoes(-1); };

    // reloaded while a panel was open: its entry is left over
    var cleanHistory = new Promise(function (resolve) {
        if (layerMark(history.state)) removeEntry(resolve); else resolve();
    });

    var readyPromise = cleanHistory.then(function () {
        return fetchJson(new URL('app.json', base));
    }).then(function (a) {
        if (!isPlainObject(a) || typeof a.id !== 'string' || typeof a.dashboard !== 'string') throw new Error('no app');
        return a;
    }).then(function (a) {
        app = a;
        // the test address (test-<id>): a version tried with the login and
        // test data only; the test bar says so
        if (!isPlainObject(app.test) || !/^[0-9a-f]{40}$/.test(app.test.commit || '')) app.test = null;
        return a.manifest;
    }, function () {
        return fetchJson(new URL('lernapp.json', root)).catch(function () {
            return localManifestAbove(1);
        }).catch(function () { return null; });
    }).then(function (m) {
        manifest = cleanManifest(m);
        if (app) {
            level = app.level;
            prefix = 'lernapp:' + (app.test ? 'test:' : '') + app.id + ':';
        } else if (isPlainObject(m)) {
            level = [0, 1, 2].indexOf(m.level) >= 0 ? m.level : null;
            if (typeof m.id === 'string') prefix = 'lernapp:' + m.id + ':';
        }
        return app ? startOnline() : startLocal();
    }).then(function (session) {
        session = session || {};
        var start = params.get('start');
        var known = manifest.starts.map(function (s) { return s.id; });
        if (!start || (known.length > 0 ? known.indexOf(start) < 0 : !START_PATTERN.test(start))) start = null;
        var assignment = level === 2 || level === null ? (session.assignment || null) : null;
        sessionTheme = session.theme === 'dark' || session.theme === 'light' ? session.theme : null;
        info = {
            level: level === null ? 0 : level,
            role: session.role || 'guest',
            first_name: session.first_name || null,
            // the student's year (5–12), and in the upper school whether
            // they take the app's subject as 'LK' or 'GK'
            grade: typeof session.grade === 'number' ? session.grade : null,
            course: session.course === 'LK' || session.course === 'GK' ? session.course : null,
            theme: null,
            online: !!app,
            start: start,
            assignment: assignment,
            settings: isPlainObject(session.settings) ? session.settings : defaultSettings(manifest),
            choose: session.role === 'teacher' && !studentView && choice ?
                { tasks: choice.tasks, count: choice.count, grades: choice.grades, course: choice.course, given: choice.given } : null
        };
        applyTheme();
        followSystemTheme();
        // what went wrong before
        sendErrors();
        whenBodyReady(function () {
            addInfoButton();
            if (debug && !app) addDebugBar();
            if (app && app.test) addTestBar(session.test || {});
            if (studentView) addViewBar();
            if (info.choose) {
                selection = { tasks: info.choose.tasks, count: info.choose.count, text: null, details: null };
                showChooseBar();
            }
            // back from the login a report needed: the form again, as it was
            var draft = storageGet('sessionStorage', prefix + 'feedback');
            if (draft) {
                storageSet('sessionStorage', prefix + 'feedback', null);
                try { draft = JSON.parse(draft); } catch (e) { draft = null; }
                if (isPlainObject(draft)) openFeedback({ text: draft.text, view: draft.view, details: draft.details, afterLogin: true });
            }
        });
        return JSON.parse(JSON.stringify(info));
    });
    // before the app's own handlers: what they build comes in the same frame
    readyPromise.then(showPage, showPage);

    // ---------- the state ----------

    var pendingState;        // undefined: nothing waiting
    var saveTimer = null;
    var wiped = false;       // the state was reset, the page reloads: keep nothing more

    // The dashboard names what is saved (a revision, '' for nothing) and
    // takes a new state only from a page that knows the saved one: the
    // revision it loaded, or one it wrote itself (also one it got no answer
    // for). Otherwise the state changed elsewhere – another device, another
    // window – or never loaded; then the app combines both (merge()) or
    // this page stops saving and asks to reload.
    var REVS_MAX = 20;
    var MERGES_MAX = 3;
    var stateRevs = [''];
    var stateLoaded = false;
    var stateSent = 0;       // the number of the last save on its way
    var stateQueue = Promise.resolve();
    var merging = false;
    var merges = 0;          // in a row, without a save that arrived
    var mergeStates = null;  // the app's function
    var stopped = false;     // this page saves and reports nothing more

    function newRev() {
        return Array.prototype.map.call(crypto.getRandomValues(new Uint8Array(10)), function (b) {
            return ('0' + b.toString(16)).slice(-2);
        }).join('');
    }

    // one request about the state after the other
    function queued(f) {
        var p = stateQueue.then(f);
        stateQueue = p.catch(function () { /* whoever asked hears about it */ });
        return p;
    }

    function knowRev(r) {
        stateRevs = [r && typeof r.rev === 'string' ? r.rev : ''];
    }

    function putState(stand, keepalive) {
        var n = ++stateSent;
        var rev = newRev();
        var body = { stand: stand, rev: rev, revs: stateRevs.slice() };
        stateRevs.push(rev);
        if (stateRevs.length > REVS_MAX) stateRevs.splice(1, 1);
        return api('PUT', 'state', body, keepalive).then(function () {
            merges = 0;
            if (n === stateSent) stateRevs = [rev];
        }, function (error) {
            // a later save is on its way: that one decides
            if (n !== stateSent) return;
            if (error.status === 409) return changedElsewhere(stand);
            // keep it for the next try
            if (pendingState === undefined) pendingState = stand;
        });
    }

    function changedElsewhere(mine) {
        if (wiped || stopped) return;
        if (pendingState === undefined) pendingState = mine;
        if (!mergeStates || !stateLoaded || merges >= MERGES_MAX) return stopSaving();
        merging = true;
        return api('GET', 'state').then(function (r) {
            merging = false;
            if (wiped || stopped) return;
            var saved = r && isPlainObject(r.stand) ? r.stand : null;
            // deleted elsewhere, or saved by a newer version of the app
            if (!saved || Number(saved.version || 0) > Number(pendingState.version || 0)) return stopSaving();
            var both;
            try {
                both = JSON.parse(JSON.stringify(mergeStates(JSON.parse(JSON.stringify(pendingState)), saved)));
            } catch (e) {
                noteError('merge(): ' + (e && e.message ? e.message : String(e)), '');
                return stopSaving();
            }
            if (!isPlainObject(both) || new Blob([JSON.stringify(both)]).size > STATE_MAX) return stopSaving();
            merges += 1;
            pendingState = undefined;
            knowRev(r);
            return putState(both, false);
        }, function () {
            // not reachable: the next save asks again
            merging = false;
        });
    }

    function stopSaving() {
        stopped = true;
        pendingReports = {};
        askToReload();
    }

    // two states of this app that grew apart become one: f(mine, saved)
    // gives the state both go on with, and the app goes on with it as well
    function merge(f) {
        return readyPromise.then(function () {
            var e = levelAtLeast(1, 'merge()');
            if (e) return fail(e);
            if (typeof f !== 'function') return fail('merge() erwartet eine Funktion.');
            mergeStates = f;
        });
    }

    function levelAtLeast(n, what) {
        if (level !== null && level < n) return what + ' gibt es erst ab Stufe ' + n + ' (lernapp.json: "level": ' + level + ').';
        return null;
    }

    function flushState(keepalive) {
        if (saveTimer) { clearTimeout(saveTimer); saveTimer = null; }
        if (pendingState === undefined) return Promise.resolve();
        if (!app || studentView) {
            storageSet('localStorage', prefix + 'stand', JSON.stringify(pendingState));
            pendingState = undefined;
            return Promise.resolve();
        }
        if (!token) {
            pendingState = undefined;
            return Promise.resolve();
        }
        function send() {
            if (pendingState === undefined || merging || stopped || wiped) return;
            var stand = pendingState;
            pendingState = undefined;
            return putState(stand, keepalive);
        }
        // the page goes: at once, without waiting for an answer
        return keepalive ? Promise.resolve(send()) : queued(send);
    }

    window.addEventListener('pagehide', function () { flushState(true); });
    document.addEventListener('visibilitychange', function () {
        if (document.visibilityState === 'hidden') flushState(true);
    });

    function load() {
        return readyPromise.then(function () {
            var e = levelAtLeast(1, 'load()');
            if (e) return fail(e);
            return readState(true);
        });
    }

    // forApp: the app goes on with what it gets, so it may replace it
    // (not for the download, which changes nothing in the app)
    function readState(forApp) {
        if (pendingState !== undefined) return Promise.resolve(JSON.parse(JSON.stringify(pendingState)));
        if (!app || studentView) {
            var raw = storageGet('localStorage', prefix + 'stand');
            try { return Promise.resolve(raw ? JSON.parse(raw) : null); } catch (x) { return Promise.resolve(null); }
        }
        if (!token) return Promise.resolve(null);
        return queued(function () {
            return api('GET', 'state').then(function (r) {
                if (forApp) {
                    knowRev(r);
                    stateLoaded = true;
                }
                return r && isPlainObject(r.stand) ? r.stand : null;
            });
        });
    }

    function save(stand) {
        return readyPromise.then(function () {
            var e = levelAtLeast(1, 'save()');
            if (e) return fail(e);
            if (!isPlainObject(stand)) return fail('save() erwartet ein Objekt.');
            var json;
            try { json = JSON.stringify(stand); } catch (x) { return fail('save(): Der Stand lässt sich nicht als JSON speichern.'); }
            if (new Blob([json]).size > STATE_MAX) return fail('save(): Der Stand ist größer als 100 KB.');
            if (stand.version === undefined) console.warn('LernApp: Der Stand hat keine »version« (siehe »Alte Stände«).');
            if (wiped || stopped) return;
            pendingState = JSON.parse(json);
            if (saveTimer) clearTimeout(saveTimer);
            saveTimer = setTimeout(function () { flushState(false); }, 1000);
        });
    }

    function reset() {
        return readyPromise.then(function () {
            var e = levelAtLeast(1, 'reset()');
            if (e) return fail(e);
            pendingState = undefined;
            if (saveTimer) { clearTimeout(saveTimer); saveTimer = null; }
            if (!app || studentView) {
                storageSet('localStorage', prefix + 'stand', null);
                return;
            }
            if (token) {
                return queued(function () {
                    return api('DELETE', 'state').then(function () {
                        stateSent += 1;
                        stateRevs = [''];
                        stateLoaded = true;
                    });
                });
            }
        });
    }

    // ---------- what the teacher sees (level 2) ----------

    // the latest report and the latest result wait here for two seconds (a
    // newer one takes its place), then go out; without an answer they wait
    // for the next try, unless there is a newer one by then
    var REPORT_AFTER = 2000;
    var REPORT_AGAIN = 30000;
    // browsers send at most 64 KB while a page goes away
    var KEEPALIVE_MAX = 60 * 1024;
    var reportTimer = null;
    var pendingReports = {};

    function queueReport(kind, data) {
        pendingReports[kind] = data;
        scheduleReports(REPORT_AFTER);
    }

    function scheduleReports(delay) {
        if (!reportTimer) reportTimer = setTimeout(function () { sendReports(false); }, delay);
    }

    function sendReports(leaving) {
        if (reportTimer) { clearTimeout(reportTimer); reportTimer = null; }
        if (stopped) return;
        var waiting = pendingReports;
        pendingReports = {};
        Object.keys(waiting).forEach(function (kind) {
            var data = waiting[kind];
            var small = leaving && new Blob([JSON.stringify(data)]).size <= KEEPALIVE_MAX;
            api('PUT', kind, data, small).then(function (answer) {
                // only what lernapp.json or the assignment doesn't know
                var left = answer && answer.weggelassen;
                if (left) noteError(kind + '(): nicht gezählt, weil lernapp.json oder die Zuweisung es nicht kennt: ' + left.was.join('; ') + (left.n > left.was.length ? ' und ' + (left.n - left.was.length) + ' mehr' : ''), '');
            }, function (e) {
                if (e.status && e.status < 500 && e.status !== 429) {
                    if (e.status !== 401 && e.status !== 403) noteError(kind + '(): nicht angenommen (' + e.status + ')', '');
                    return;
                }
                if (pendingReports[kind] === undefined) pendingReports[kind] = data;
                scheduleReports(REPORT_AGAIN);
            });
        });
    }
    window.addEventListener('pagehide', function () { sendReports(true); });
    window.addEventListener('online', function () { if (Object.keys(pendingReports).length) sendReports(false); });

    // the app went to one of its starts by itself (a menu, the next unit):
    // counts for »Nutzung« like a link with ?start=; each start once per page
    function opened(start) {
        return readyPromise.then(function () {
            var known = manifest.starts.map(function (s) { return s.id; });
            if (typeof start !== 'string' || known.indexOf(start) < 0) return fail('opened(): »' + start + '« steht nicht unter starts in lernapp.json.');
            if (!app || !token || studentView || info.role !== 'student' || sentStarts[start]) return;
            sentStarts[start] = true;
            return api('PUT', 'start', { start: start }).then(function () {}, function () { sentStarts[start] = false; });
        });
    }

    function report(values) {
        return readyPromise.then(function () {
            var e = levelAtLeast(2, 'report()');
            if (e) return fail(e);
            var error = checkValues(values, manifest.teacher_view, null);
            if (error) return fail('report(): ' + error + '.');
            reported.report = JSON.parse(JSON.stringify(values));
            if (!app) {
                console.info('LernApp.report', reported.report);
                updateDebugBar();
                return;
            }
            if (!token || studentView || info.role !== 'student') return;
            queueReport('report', { werte: reported.report });
        });
    }

    function result(ergebnis) {
        return readyPromise.then(function () {
            var e = levelAtLeast(2, 'result()');
            if (e) return fail(e);
            if (!info.assignment) return fail('result() nur, wenn die App über eine Zuweisung geöffnet wurde (ready().assignment).');
            if (!isPlainObject(ergebnis) || typeof ergebnis.erledigt !== 'boolean') return fail('result() braucht »erledigt« (true oder false).');
            var error = checkValues(ergebnis, manifest.results, { erledigt: true });
            if (error) return fail('result(): ' + error + '.');
            reported.result = JSON.parse(JSON.stringify(ergebnis));
            if (!app) {
                console.info('LernApp.result', reported.result);
                updateDebugBar();
                return;
            }
            if (!token || studentView || info.role !== 'student') return;
            queueReport('result', { freischaltung: info.assignment.id, ergebnis: reported.result });
        });
    }

    // ---------- downloading and loading the state ----------

    function ownLocalStorage() {
        var out = {};
        try {
            for (var i = 0; i < localStorage.length; i++) {
                var key = localStorage.key(i);
                if (key.indexOf('lernapp:') !== 0) out[key] = localStorage.getItem(key);
            }
        } catch (e) { /* storage off */ }
        return out;
    }

    // the same format as the samples in lernapp-tests/staende/
    function exportState() {
        if (level >= 1) return readState(false).then(function (stand) { return { stand: stand }; });
        return Promise.resolve({ localStorage: ownLocalStorage() });
    }

    // what »Stand zurücksetzen« deletes: the same as the download holds.
    // From here on nothing is saved any more (the page reloads): a save()
    // while the deletion is on its way would bring the old state back
    function resetState() {
        if (level >= 1) {
            if (app && !token) return fail('Du bist nicht angemeldet.');
            wiped = true;
            return reset().catch(function (e) { wiped = false; throw e; });
        }
        try {
            Object.keys(ownLocalStorage()).forEach(function (k) { localStorage.removeItem(k); });
        } catch (e) {
            return fail('Der Browser lässt die App nichts löschen.');
        }
        return Promise.resolve();
    }

    function importState(data) {
        if (!isPlainObject(data)) return fail('Die Datei enthält keinen Stand.');
        if (level >= 1) {
            if (!isPlainObject(data.stand)) return fail('Die Datei enthält keinen Stand dieser App.');
            // on purpose: it replaces whatever is saved now
            return (app && token && !studentView ? queued(function () { return api('GET', 'state').then(knowRev); }) : Promise.resolve()).then(function () {
                stopped = false;
                return save(data.stand);
            }).then(function () { return flushState(false); });
        }
        if (!isPlainObject(data.localStorage)) return fail('Die Datei enthält keinen Stand dieser App.');
        try {
            Object.keys(ownLocalStorage()).forEach(function (k) { localStorage.removeItem(k); });
            Object.keys(data.localStorage).forEach(function (k) {
                if (k.indexOf('lernapp:') !== 0) localStorage.setItem(k, String(data.localStorage[k]));
            });
        } catch (e) {
            return fail('Der Browser lässt die App nichts speichern.');
        }
        return Promise.resolve();
    }

    // ---------- the info button ----------

    var ICON_INFO = '<svg viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 12a9 9 0 1 0 18 0a9 9 0 0 0 -18 0"/><path d="M12 9h.01"/><path d="M11 12h1v4h1"/></svg>';
    var ICON_X = '<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 6l-12 12"/><path d="M6 6l12 12"/></svg>';

    var STYLE = [
        ':host { all: initial; font-family: system-ui, sans-serif; font-size: 15px; line-height: 1.45; }',
        ':host { --bg: #ffffff; --fg: #1f2328; --muted: #59636e; --line: #d1d9e0; --soft: #f3f5f7; }',
        ':host(.dark) { --bg: #1f2328; --fg: #f0f3f6; --muted: #9ea7b3; --line: #3d444d; --soft: #2a3038; }',
        '.knopf { width: 44px; height: 44px; border-radius: 50%; border: 1px solid var(--line); background: var(--bg); color: var(--fg); display: inline-flex; align-items: center; justify-content: center; cursor: pointer; padding: 0; box-shadow: 0 1px 4px rgba(0,0,0,.15); }',
        '.knopf:focus-visible, button:focus-visible, a:focus-visible { outline: 2px solid currentColor; outline-offset: 2px; }',
        '.fest { position: fixed; right: max(12px, env(safe-area-inset-right)); bottom: max(12px, env(safe-area-inset-bottom)); z-index: 2147483000; }',
        '.panel { position: fixed; z-index: 2147483001; right: 12px; bottom: 12px; width: min(380px, calc(100vw - 24px)); max-height: calc(100vh - 24px); overflow: auto; box-sizing: border-box; background: var(--bg); color: var(--fg); border: 1px solid var(--line); border-radius: 12px; padding: 16px; box-shadow: 0 4px 24px rgba(0,0,0,.25); }',
        '.panel[hidden], .dahinter[hidden] { display: none; }',
        // the app behind an open panel: seen, not used (a tap closes the panel)
        '.dahinter { position: fixed; inset: 0; z-index: 2147483000; }',
        '@media (max-width: 480px) { .panel { left: 0; right: 0; bottom: 0; width: 100%; border-radius: 12px 12px 0 0; max-height: 85vh; overscroll-behavior: contain; }',
        // the handle of the sheet: it closes with a swipe down (swipeDown)
        '  .panel::before { content: ""; position: absolute; top: 7px; left: 50%; width: 36px; height: 4px; margin-left: -18px; border-radius: 2px; background: var(--line); } .panel { padding-top: 22px; } }',
        '.panel.zurueck { transition: transform .16s ease-out; }',
        '@media (prefers-reduced-motion: reduce) { .panel.zurueck { transition: none; } }',
        '.stopp { box-sizing: border-box; width: min(440px, calc(100vw - 24px)); max-height: calc(100vh - 24px); overflow: auto; background: var(--bg); color: var(--fg); border: 1px solid var(--line); border-radius: 12px; padding: 16px; }',
        '.stopp::backdrop { background: rgba(0,0,0,.45); }',
        '.stopp h2 { margin: 0; font-size: 17px; }',
        '.kopf { display: flex; align-items: flex-start; gap: 8px; }',
        '.kopf h2 { flex: 1; margin: 0; font-size: 17px; }',
        '.zu { width: 44px; height: 44px; margin: -10px -10px 0 0; border: 0; background: none; color: var(--fg); cursor: pointer; display: inline-flex; align-items: center; justify-content: center; }',
        'p { margin: 8px 0; }',
        '.stufe { font-weight: 600; margin-top: 12px; }',
        '.leise { color: var(--muted); }',
        'ul { margin: 4px 0 8px; padding-left: 20px; }',
        '.knoepfe { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 12px; }',
        '.knoepfe button { min-height: 44px; padding: 0 14px; border: 1px solid var(--line); border-radius: 8px; background: var(--soft); color: var(--fg); font: inherit; cursor: pointer; }',
        '.auswahl { display: flex; flex-wrap: wrap; gap: 4px; padding: 4px; border-radius: 10px; background: var(--soft); }',
        '.auswahl button { flex: 1 1 auto; min-height: 40px; padding: 0 10px; border: 1px solid transparent; border-radius: 7px; background: none; color: var(--fg); font: inherit; cursor: pointer; }',
        '.auswahl button[aria-pressed="true"] { background: var(--bg); border-color: var(--muted); font-weight: 600; }',
        '.hinweis { background: var(--soft); border-radius: 8px; padding: 8px 10px; }',
        '.frage { margin-top: 12px; }',
        '.knoepfe button:disabled { opacity: .5; cursor: default; }',
        '.knoepfe button.gefahr { background: #b42318; border-color: #b42318; color: #ffffff; }',
        '.feld { display: block; font-weight: 600; margin: 12px 0 4px; }',
        'textarea { display: block; width: 100%; box-sizing: border-box; min-height: 96px; resize: vertical; font: inherit; color: var(--fg); background: var(--bg); border: 1px solid var(--line); border-radius: 8px; padding: 8px; }',
        '.wahl { display: flex; gap: 8px; align-items: flex-start; margin-top: 12px; }',
        '.wahl input { margin: 4px 0 0; width: 18px; height: 18px; flex: none; }',
        '.angaben { white-space: pre-wrap; word-break: break-word; font-size: 12px; background: var(--soft); border-radius: 8px; padding: 8px; max-height: 160px; overflow: auto; margin: 6px 0 0; }',
        '.debug { position: fixed; left: 8px; top: 8px; z-index: 2147483000; display: flex; flex-wrap: wrap; gap: 6px; align-items: center; max-width: calc(100vw - 16px); background: var(--bg); color: var(--fg); border: 1px dashed var(--muted); border-radius: 8px; padding: 6px 8px; font-size: 13px; }',
        '.debug select, .debug button { font: inherit; min-height: 32px; }',
        '.debug pre { flex-basis: 100%; max-height: 40vh; overflow: auto; margin: 4px 0 0; white-space: pre-wrap; }',
        '.test { position: fixed; left: max(8px, env(safe-area-inset-left)); top: max(8px, env(safe-area-inset-top)); z-index: 2147483000; display: flex; flex-wrap: wrap; gap: 6px; align-items: center; max-width: calc(100vw - 16px); box-sizing: border-box; background: var(--bg); color: var(--fg); border: 2px dashed var(--muted); border-radius: 8px; padding: 6px 8px; font-size: 13px; box-shadow: 0 1px 4px rgba(0,0,0,.15); }',
        '.test select, .test button, .test a { font: inherit; min-height: 32px; color: var(--fg); background: var(--soft); border: 1px solid var(--line); border-radius: 6px; padding: 0 8px; }',
        '.test a { display: inline-flex; align-items: center; box-sizing: border-box; text-decoration: none; }',
        '.test .leise { flex-basis: 100%; margin: 0; }',
        '.test .mehr { display: contents; }',
        '.test.klein .mehr { display: none; }',
        '.ansicht { display: flex; align-items: center; gap: 8px; box-sizing: border-box; background: var(--soft); color: var(--fg); border-bottom: 1px solid var(--line); padding: 4px max(12px, env(safe-area-inset-right)) 4px max(12px, env(safe-area-inset-left)); font-size: 14px; }',
        '.ansicht span { flex: 1; font-weight: 600; }',
        '.ansicht svg { flex: none; }',
        '.ansicht button { font: inherit; min-height: 36px; color: var(--fg); background: var(--bg); border: 1px solid var(--line); border-radius: 6px; padding: 0 12px; cursor: pointer; }',
        // an app that fills the window and doesn't scroll: a small one in the corner
        '.ansicht.ecke { position: fixed; left: max(8px, env(safe-area-inset-left)); bottom: max(8px, env(safe-area-inset-bottom)); z-index: 2147483000; border: 1px solid var(--line); border-radius: 8px; padding: 4px 4px 4px 10px; box-shadow: 0 1px 4px rgba(0,0,0,.15); }',
        // a teacher chooses exercises: a card at the lower edge, always in
        // sight, on phones the buttons below the text
        '.waehlen { position: fixed; z-index: 2147483000; left: max(8px, env(safe-area-inset-left)); right: max(8px, env(safe-area-inset-right)); bottom: max(8px, env(safe-area-inset-bottom)); max-width: 760px; margin: 0 auto; display: flex; flex-wrap: wrap; align-items: center; gap: 12px; box-sizing: border-box; background: var(--bg); color: var(--fg); border: 1px solid var(--line); border-radius: 12px; box-shadow: 0 4px 18px rgba(0,0,0,.22); padding: 14px 16px; font-size: 16px; line-height: 1.35; }',
        '.waehlen { animation: waehlen-auf .22s ease-out; }',
        '@keyframes waehlen-auf { from { transform: translateY(120%); } }',
        '@media (prefers-reduced-motion: reduce) { .waehlen { animation: none; } }',
        '.waehlen .text { flex: 1 1 15rem; min-width: 0; }',
        '.waehlen .text b { font-size: 18px; }',
        '.waehlen .text b, .waehlen .text span { display: block; overflow-wrap: anywhere; }',
        '.waehlen .text span { margin-top: 2px; color: var(--muted); font-size: 14px; }',
        '.waehlen .text span:empty { display: none; }',
        '.waehlen .tasten { flex: 0 1 auto; display: flex; gap: 8px; }',
        '.waehlen button { display: inline-flex; align-items: center; justify-content: center; gap: 6px; font: inherit; min-height: 44px; color: var(--fg); background: var(--soft); border: 1px solid var(--line); border-radius: 8px; padding: 0 16px; cursor: pointer; }',
        '.waehlen button.haupt { font-weight: 600; color: var(--bg); background: var(--fg); border-color: var(--fg); }',
        '.waehlen button:disabled { opacity: .45; cursor: default; }',
        '.waehlen button svg { flex: none; }',
        '@media (max-width: 560px) { .waehlen .tasten { flex: 1 1 100%; } .waehlen button { flex: 1 1 auto; } }',
        '.waehlen.klein { padding: 6px 6px 6px 14px; flex-wrap: nowrap; }',
        '.waehlen.klein .text { flex-basis: 0; } .waehlen.klein .text b { font-size: 16px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }',
        '.waehlen.klein .text span, .waehlen.klein .abbrechen { display: none; }',
        '.waehlen.klein .tasten { flex: none; }',
        // no room beside the card: the corners move above it
        '@media (max-width: 900px) { .fest, .ansicht.ecke { margin-bottom: var(--lernapp-leiste, 0px); } }'
    ].join('\n');

    function el(tag, attrs, text) {
        var e = document.createElement(tag);
        Object.keys(attrs || {}).forEach(function (k) { e.setAttribute(k, attrs[k]); });
        if (text !== undefined) e.textContent = text;
        return e;
    }

    function whenBodyReady(f) {
        if (document.body) f();
        else document.addEventListener('DOMContentLoaded', f);
    }

    function makeHost(target) {
        var host = el('lernapp-info', {});
        if ((info ? info.theme : document.documentElement.getAttribute('data-theme')) === 'dark') host.className = 'dark';
        target.appendChild(host);
        var shadow = host.attachShadow({ mode: 'open' });
        shadow.appendChild(el('style', {}, STYLE));
        return { host: host, shadow: shadow };
    }

    function title() {
        return (app && app.title) || document.title || 'Lern-App';
    }

    function settingLabel(s, value) {
        if (s.type === 'choice' && Array.isArray(s.options)) {
            var o = s.options.filter(function (x) { return x && x.value === value; })[0];
            if (o) return o.label;
        }
        if (s.type === 'tasks') return value && value.length ? (value.length === 1 ? '1 Aufgabe' : value.length + ' Aufgaben') : 'freie Wahl';
        if (Array.isArray(value)) return value.length + (value.length === 1 ? ' Eintrag' : ' Einträge');
        return value === null || value === undefined ? '–' : String(value);
    }

    function fillPanel(panel, close) {
        panel.textContent = '';
        var kopf = el('div', { 'class': 'kopf' });
        kopf.appendChild(el('h2', { id: 'lernapp-info-titel' }, title()));
        var zu = el('button', { 'class': 'zu', type: 'button', 'aria-label': 'Schließen' });
        zu.innerHTML = ICON_X;
        zu.addEventListener('click', close);
        kopf.appendChild(zu);
        panel.appendChild(kopf);

        if (problem) panel.appendChild(el('p', { 'class': 'hinweis', 'data-testid': 'lernapp_problem' }, problem));
        if (!app) panel.appendChild(el('p', { 'class': 'hinweis' }, 'Lokaler Test: Niemand ist angemeldet, gespeichert wird nur in diesem Browser.'));
        if (studentView) panel.appendChild(el('p', { 'class': 'hinweis', 'data-testid': 'lernapp_ansicht_hinweis' },
            'Schüleransicht: So sehen Schüler:innen die App mit deiner Zuweisung, am Anfang ohne Lernstand. Was du hier machst, wird nicht gezählt und ist nach »Beenden« weg.'));

        var lv = level === null ? 0 : level;
        panel.appendChild(el('p', { 'class': 'stufe', 'data-testid': 'lernapp_stufe' }, LEVEL_NAMES[lv]));
        if (versionName()) panel.appendChild(el('p', { 'class': 'leise', 'data-testid': 'lernapp_version' }, 'Version ' + versionName()));
        if (lv === 0) {
            panel.appendChild(el('p', {}, 'Die App speichert nichts im Dashboard. Was sie sich merkt, bleibt in diesem Browser.'));
        } else {
            panel.appendChild(el('p', {}, 'Die App speichert deinen Lernstand im Dashboard. Nur du siehst ihn.'));
            var purpose = app ? app.purpose : null;
            if (purpose) panel.appendChild(el('p', { 'data-testid': 'lernapp_zweck' }, 'Wozu: ' + purpose));
        }
        if (lv === 2) {
            var shown = manifest.teacher_view.concat(manifest.results);
            if (shown.length > 0) {
                panel.appendChild(el('p', {}, 'Deine Lehrkraft sieht davon nur diese Werte:'));
                var ul = el('ul', { 'data-testid': 'lernapp_werte' });
                shown.forEach(function (v) {
                    // a table: also what is counted per row
                    var columns = v.type === 'table' ? ' (' + (v.columns || []).map(function (c) { return c.label || c.key; }).join(', ') + ')' : '';
                    ul.appendChild(el('li', {}, (v.label || v.key) + columns));
                });
                panel.appendChild(ul);
            }
        }
        if (info.first_name) {
            panel.appendChild(el('p', { 'class': 'leise' }, 'Die App kennt deinen Vornamen, um dich anzusprechen. Sie speichert ihn nicht.'));
        }
        if (app && info.grade) {
            panel.appendChild(el('p', { 'class': 'leise', 'data-testid': 'lernapp_klassenstufe' }, 'Sie kennt auch deine Klassenstufe' +
                (info.course ? ' und weiß, dass du das Fach als ' + info.course + ' hast' : '') + ', damit sie dir passende Aufgaben zeigt.'));
        }
        if (app) {
            panel.appendChild(el('p', { 'class': 'leise', 'data-testid': 'lernapp_nutzung_hinweis' },
                'Die Lehrkraft der App sieht, wie viele Schüler:innen sie je Woche öffnen, und Programmfehler der App, beides ohne Namen.'));
        }
        var settings = manifest.settings.filter(function (s) { return s.key in info.settings; });
        if (settings.length > 0) {
            panel.appendChild(el('p', {}, 'Einstellungen:'));
            var su = el('ul', { 'data-testid': 'lernapp_einstellungen' });
            settings.forEach(function (s) { su.appendChild(el('li', {}, (s.label || s.key) + ': ' + settingLabel(s, info.settings[s.key]))); });
            panel.appendChild(su);
        }

        // (the debug bar has its own)
        if (!debugTheme) panel.appendChild(themeChoice());

        var knoepfe = el('div', { 'class': 'knoepfe' });
        var down = el('button', { type: 'button', 'data-testid': 'lernapp_herunterladen' }, 'Stand herunterladen');
        down.addEventListener('click', function () { downloadState(panel); });
        knoepfe.appendChild(down);
        var file = el('input', { type: 'file', accept: '.json,application/json', hidden: '' });
        var up = el('button', { type: 'button', 'data-testid': 'lernapp_laden' }, 'Stand laden');
        up.addEventListener('click', function () { file.click(); });
        file.addEventListener('change', function () {
            var f = file.files && file.files[0];
            file.value = '';
            if (!f) return;
            f.text().then(function (text) {
                var data;
                try { data = JSON.parse(text); } catch (e) { data = null; }
                askToLoad(panel, data);
            });
        });
        knoepfe.appendChild(up);
        knoepfe.appendChild(file);
        var wipe = el('button', { type: 'button', 'data-testid': 'lernapp_zuruecksetzen' }, 'Stand zurücksetzen');
        wipe.addEventListener('click', function () { askToReset(panel); });
        knoepfe.appendChild(wipe);
        panel.appendChild(knoepfe);
    }

    // light or dark for this app on this device, whatever the dashboard and
    // the device say (the projector, a bright room); at once
    function themeChoice() {
        var box = el('div', { role: 'group', 'aria-labelledby': 'lernapp-farben', 'data-testid': 'lernapp_farben' });
        box.appendChild(el('p', { id: 'lernapp-farben' }, 'Farben auf diesem Gerät:'));
        var row = el('div', { 'class': 'auswahl' });
        [[null, app ? 'wie im Dashboard' : 'wie das Gerät'], ['light', 'hell'], ['dark', 'dunkel']].forEach(function (o) {
            var b = el('button', { type: 'button', 'aria-pressed': String(chosenTheme() === o[0]), 'data-farben': o[0] || 'auto' }, o[1]);
            b.addEventListener('click', function () {
                chooseTheme(o[0]);
                row.querySelectorAll('button').forEach(function (x) { x.setAttribute('aria-pressed', String(x === b)); });
            });
            row.appendChild(b);
        });
        box.appendChild(row);
        return box;
    }

    // a question in the panel before the state changes: »Abbrechen« has
    // the focus; one at a time
    function askInPanel(panel, o) {
        var old = panel.querySelector('.frage');
        if (old) old.remove();
        var box = el('div', { 'class': 'hinweis frage', role: 'alertdialog', 'aria-label': o.label });
        o.text.forEach(function (t) { box.appendChild(el('p', {}, t)); });
        var knoepfe = el('div', { 'class': 'knoepfe' });
        var cancel = el('button', { type: 'button' }, 'Abbrechen');
        var ok = el('button', { type: 'button', 'data-testid': o.testid + '_ok', 'class': o.danger ? 'gefahr' : '' }, o.ok);
        cancel.addEventListener('click', function () { box.remove(); });
        ok.addEventListener('click', function () {
            ok.disabled = true;
            o.action().then(function () {
                closeLayer(layer, function () { location.reload(); });
            }, function (e) {
                box.textContent = '';
                box.appendChild(el('p', { 'data-testid': o.testid + '_fehler' }, e.message.replace(/^LernApp: /, '')));
            });
        });
        knoepfe.appendChild(cancel);
        knoepfe.appendChild(ok);
        box.appendChild(knoepfe);
        panel.appendChild(box);
        cancel.focus();
    }

    // replacing the state
    function askToLoad(panel, data) {
        askInPanel(panel, {
            label: 'Stand laden', ok: 'Laden', testid: 'lernapp_laden',
            text: ['Damit ersetzt du deinen jetzigen Stand. Die Seite lädt danach neu.'],
            action: function () { return importState(data); }
        });
    }

    // deleting it: the app starts as the first time
    function askToReset(panel) {
        var lv = level === null ? 0 : level;
        var text = [lv >= 1
            ? 'Dein ganzer Lernstand in dieser App wird gelöscht, die App fängt von vorn an.'
            : 'Alles, was sich die App in diesem Browser gemerkt hat, wird gelöscht, die App fängt von vorn an.'];
        if (lv === 2) text.push('Was deine Lehrkraft schon bekommen hat, bleibt bei ihr.');
        text.push('Das lässt sich nicht rückgängig machen. Lade dir vorher den Stand herunter, wenn du ihn behalten willst.');
        askInPanel(panel, {
            label: 'Stand zurücksetzen', ok: 'Zurücksetzen', testid: 'lernapp_zuruecksetzen', danger: true,
            text: text,
            action: resetState
        });
    }

    // the saved state isn't the one this page knows: nothing is saved here
    // any more; the page reloads with the saved one. What is only here can
    // be downloaded first.
    function askToReload() {
        var made = makeHost(document.body);
        var box = el('dialog', { 'class': 'stopp', 'aria-labelledby': 'lernapp-stopp-titel', 'data-testid': 'lernapp_neuer_stand' });
        box.addEventListener('cancel', function (e) { e.preventDefault(); });
        box.appendChild(el('h2', { id: 'lernapp-stopp-titel' }, stateLoaded ? 'Es gibt einen neueren Stand' : 'Dein Stand ist nicht geladen'));
        box.appendChild(el('p', {}, stateLoaded
            ? 'Dein Lernstand wurde inzwischen an anderer Stelle geändert, zum Beispiel auf einem anderen Gerät oder in einem anderen Fenster. Damit er erhalten bleibt, speichert die App hier nichts mehr.'
            : 'Für dich ist schon ein Lernstand gespeichert, aber die App hat ihn beim Start nicht geladen. Damit er erhalten bleibt, speichert die App hier nichts mehr.'));
        box.appendChild(el('p', {}, 'Lade neu, dann machst du mit dem gespeicherten Stand weiter. Was du hier zuletzt gemacht hast, ist darin nicht enthalten.'));
        var knoepfe = el('div', { 'class': 'knoepfe' });
        var down = el('button', { type: 'button', 'data-testid': 'lernapp_neuer_stand_herunterladen' }, 'Stand von hier herunterladen');
        down.addEventListener('click', function () { downloadState(box); });
        var again = el('button', { type: 'button', 'data-testid': 'lernapp_neuer_stand_laden' }, 'Neu laden');
        again.addEventListener('click', function () { location.reload(); });
        knoepfe.appendChild(down);
        knoepfe.appendChild(again);
        box.appendChild(knoepfe);
        made.shadow.appendChild(box);
        if (box.showModal) box.showModal(); else box.setAttribute('open', '');
        again.focus();
    }

    // a part of the app is missing, and reloading by itself didn't help
    function askToLoadAgain() {
        showPage();
        var made = makeHost(document.body);
        var box = el('dialog', { 'class': 'stopp', 'aria-labelledby': 'lernapp-fehlt-titel', 'data-testid': 'lernapp_unvollstaendig' });
        box.addEventListener('cancel', function (e) { e.preventDefault(); });
        box.appendChild(el('h2', { id: 'lernapp-fehlt-titel' }, 'Die App ist nicht ganz geladen'));
        box.appendChild(el('p', {}, 'Ein Teil der App ist nicht angekommen, wahrscheinlich war die Verbindung kurz weg. Was du gespeichert hast, ist noch da.'));
        var status = el('p', { 'class': 'hinweis', role: 'status', 'data-testid': 'lernapp_unvollstaendig_status', hidden: '' });
        box.appendChild(status);
        var knoepfe = el('div', { 'class': 'knoepfe' });
        var again = el('button', { type: 'button', 'data-testid': 'lernapp_unvollstaendig_laden' }, 'Neu laden');
        again.addEventListener('click', function () {
            again.disabled = true;
            probe(location.href).then(function (answer) {
                if (answer > 0 && answer < 500) { location.reload(); return; }
                status.textContent = 'Es gibt gerade keine Verbindung. Versuch es gleich noch einmal.';
                status.hidden = false;
                again.disabled = false;
                again.focus();
            });
        });
        knoepfe.appendChild(again);
        box.appendChild(knoepfe);
        made.shadow.appendChild(box);
        if (box.showModal) box.showModal(); else box.setAttribute('open', '');
        again.focus();
    }

    function downloadState(parent) {
        return exportState().then(function (data) {
            var blob = new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' });
            var a = el('a', { download: (app ? app.id : 'lernapp') + '-stand.json' });
            a.href = URL.createObjectURL(blob);
            parent.appendChild(a);
            a.click();
            setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
        });
    }

    // On phones a panel is a sheet at the lower edge: it follows a finger that
    // pulls it down and closes when let go far enough down (or quickly),
    // otherwise it goes back. Only while its content is at the top: below
    // that, pulling down scrolls
    var SWIPE_CLOSE = 80;      // px
    function swipeDown(panel, close) {
        var pull = null;       // { x, y, dy, at, moved }
        function still() {
            pull = null;
            panel.classList.remove('zurueck');
            panel.style.transform = '';
        }
        panel.addEventListener('touchstart', function (e) {
            if (pull && pull.moved) return;
            pull = e.touches.length === 1 && panel.scrollTop <= 0 && window.matchMedia('(max-width: 480px)').matches
                ? { x: e.touches[0].clientX, y: e.touches[0].clientY, dy: 0, at: Date.now(), moved: false } : null;
        }, { passive: true });
        panel.addEventListener('touchmove', function (e) {
            if (!pull) return;
            var dy = e.touches[0].clientY - pull.y;
            if (!pull.moved) {
                // up or sideways: not for the sheet
                if (!e.cancelable || dy < 0 || dy < Math.abs(e.touches[0].clientX - pull.x)) { pull = null; return; }
                if (dy === 0) return;
                pull.moved = true;
                panel.classList.remove('zurueck');
            }
            e.preventDefault();
            pull.dy = Math.max(0, dy);
            panel.style.transform = 'translateY(' + pull.dy + 'px)';
        }, { passive: false });
        function end(e) {
            if (!pull) return;
            // (a second finger let go)
            if (e.touches.length > 0) return;
            var p = pull;
            pull = null;
            if (!p.moved) return;
            var quick = p.dy > 30 && p.dy / Math.max(1, Date.now() - p.at) > 0.5;
            if (e.type === 'touchend' && (p.dy > SWIPE_CLOSE || quick)) {
                close();
                still();
                return;
            }
            panel.classList.add('zurueck');
            panel.style.transform = '';
        }
        panel.addEventListener('touchend', end);
        panel.addEventListener('touchcancel', end);
    }

    function addInfoButton() {
        var spot = document.querySelector('[data-lernapp-info]');
        var made = makeHost(spot || document.body);
        var knopf = el('button', { 'class': 'knopf' + (spot ? '' : ' fest'), type: 'button', 'aria-label': 'Über diese App',
                                   'aria-expanded': 'false', 'data-testid': 'lernapp_info' });
        knopf.innerHTML = ICON_INFO;
        var panel = el('div', { 'class': 'panel', role: 'dialog', 'aria-labelledby': 'lernapp-info-titel', hidden: '' });
        var behind = el('div', { 'class': 'dahinter', hidden: '', 'data-testid': 'lernapp_dahinter' });
        var open = null;
        function hide() {
            open = null;
            panel.hidden = true;
            behind.hidden = true;
            knopf.setAttribute('aria-expanded', 'false');
            knopf.focus({ preventScroll: true });
        }
        function close() {
            var l = open;
            hide();
            closeLayer(l);
        }
        behind.addEventListener('click', close);
        swipeDown(panel, close);
        knopf.addEventListener('click', function () {
            if (!panel.hidden) { close(); return; }
            fillPanel(panel, close);
            panel.hidden = false;
            behind.hidden = false;
            open = openLayer(hide);
            knopf.setAttribute('aria-expanded', 'true');
            panel.querySelector('.zu').focus();
        });
        panel.addEventListener('keydown', function (e) { if (e.key === 'Escape') close(); });
        made.shadow.appendChild(knopf);
        made.shadow.appendChild(behind);
        made.shadow.appendChild(panel);
        if (problem) knopf.setAttribute('data-problem', '1');
    }

    // ---------- reports to the app's teacher (all levels) ----------

    // the live version's branch or tag, or the tested one
    function versionName() {
        if (!app) return null;
        return (app.test && app.test.tag) || app.version || null;
    }

    // view: given by the app (always sent); technical: the platform's
    function feedbackDetails(view, technical) {
        var lines = [];
        if (view) lines.push('Ansicht: ' + view);
        if (!technical) return lines.join('\n');
        lines.push('Version: ' + (versionName() || (app ? '–' : 'lokal')));
        lines.push('Seite: ' + location.pathname);
        lines.push('Browser: ' + navigator.userAgent);
        lines.push('Fenster: ' + window.innerWidth + ' × ' + window.innerHeight + ', ' + (info.theme === 'dark' ? 'dunkel' : 'hell'));
        if (pageErrors.length > 0) lines.push('Fehler auf der Seite:\n' + pageErrors.map(function (e) { return '- ' + e; }).join('\n'));
        return lines.join('\n');
    }

    // sends a report: true once it arrived; when the login ran out, first
    // the login again, and the platform's form comes back with the report
    // as it was
    function sendFeedback(text, view, technical) {
        var payload = { text: text };
        var details = feedbackDetails(view, technical);
        if (details) payload.details = details;
        if (!app) {
            console.info('LernApp.feedback', payload);
            return Promise.resolve(true);
        }
        function viaLogin() {
            storageSet('sessionStorage', prefix + 'feedback', JSON.stringify({ text: text, view: view || '', details: !!technical }));
            closeLayer(layer, function () { location.replace(loginUrl()); });
            return new Promise(function () {});
        }
        if (!token) return viaLogin();
        return api('PUT', 'feedback', payload).then(function () { return true; }, function (error) {
            if (error.status === 401) {
                storageSet('sessionStorage', prefix + 'token', null);
                token = null;
                return viaLogin();
            }
            throw new Error(error.status === 429
                ? 'Du hast heute schon viele Meldungen zu dieser App geschickt. Versuch es morgen wieder.'
                : 'Das hat nicht geklappt. Versuch es gleich noch einmal.');
        });
    }

    var feedbackOpen = null;
    var feedbackDraft = '';    // left with »back«: there again the next time

    // the form: what is sent, shown as it is sent; resolves true once sent
    function openFeedback(o) {
        return new Promise(function (resolve) {
            var made = makeHost(document.body);
            var panel = el('div', { 'class': 'panel', role: 'dialog', 'aria-labelledby': 'lernapp-melden-titel', 'data-testid': 'lernapp_melden' });
            var opener = document.activeElement;
            var sent = false;
            function hide(byBack) {
                if (feedbackOpen !== hide) return;
                feedbackOpen = null;
                feedbackDraft = byBack && !sent ? text.value : '';
                made.host.remove();
                if (opener && opener.focus) opener.focus({ preventScroll: true });
                resolve(sent);
            }
            function close() {
                if (feedbackOpen !== hide) return;
                hide(false);
                closeLayer(open);
            }
            // (a form already open goes, this one takes its place)
            var open = openLayer(hide);
            feedbackOpen = hide;
            var behind = el('div', { 'class': 'dahinter' });
            behind.addEventListener('click', function () { if (sent || text.value.trim() === '') close(); });
            made.shadow.appendChild(behind);
            panel.addEventListener('keydown', function (e) { if (e.key === 'Escape') close(); });

            var kopf = el('div', { 'class': 'kopf' });
            kopf.appendChild(el('h2', { id: 'lernapp-melden-titel' }, 'Fehler melden'));
            var zu = el('button', { 'class': 'zu', type: 'button', 'aria-label': 'Schließen' });
            zu.innerHTML = ICON_X;
            zu.addEventListener('click', close);
            kopf.appendChild(zu);
            panel.appendChild(kopf);
            if (o.afterLogin) panel.appendChild(el('p', { 'class': 'hinweis' }, 'Du bist wieder angemeldet. Schau die Meldung noch einmal an und sende sie.'));
            var named = manifest.feedback === 'mit_namen';
            panel.appendChild(el('p', { 'data-testid': 'lernapp_melden_wer' },
                'Die Meldung geht an die Lehrkraft, die die App gemacht hat' +
                (named ? ', mit deinem Namen. ' : '. Wer sie geschickt hat, sieht sie nicht. ') +
                'Auch Ideen und Wünsche sind willkommen.'));
            if (!app) panel.appendChild(el('p', { 'class': 'hinweis' }, 'Lokaler Test: Gesendet wird nichts, die Meldung steht in der Konsole.'));
            panel.appendChild(el('label', { 'class': 'feld', 'for': 'lernapp-melden-text' }, 'Was ist passiert?'));
            var text = el('textarea', { id: 'lernapp-melden-text', maxlength: '2000', rows: '4', 'data-testid': 'lernapp_melden_text' });
            text.value = typeof o.text === 'string' ? o.text : feedbackDraft;
            panel.appendChild(text);
            if (!named) panel.appendChild(el('p', { 'class': 'leise' }, 'Bitte ohne Namen oder andere persönliche Angaben.'));
            var wahl = el('label', { 'class': 'wahl' });
            var box = el('input', { type: 'checkbox', 'data-testid': 'lernapp_melden_angaben' });
            box.checked = o.details !== false;
            wahl.appendChild(box);
            wahl.appendChild(el('span', {}, 'Technische Angaben mitschicken (hilft beim Finden des Fehlers)'));
            panel.appendChild(wahl);
            // exactly what goes along
            var pre = el('pre', { 'class': 'angaben', 'data-testid': 'lernapp_melden_details' });
            function showDetails() {
                pre.textContent = feedbackDetails(o.view, box.checked);
                pre.hidden = pre.textContent === '';
            }
            box.addEventListener('change', showDetails);
            showDetails();
            panel.appendChild(pre);
            var status = el('p', { 'class': 'hinweis', role: 'status', 'data-testid': 'lernapp_melden_status', hidden: '' });
            panel.appendChild(status);
            var knoepfe = el('div', { 'class': 'knoepfe' });
            var cancel = el('button', { type: 'button' }, 'Abbrechen');
            cancel.addEventListener('click', close);
            var send = el('button', { type: 'button', 'data-testid': 'lernapp_melden_senden' }, 'Senden');
            function update() { send.disabled = text.value.trim() === ''; }
            text.addEventListener('input', update);
            update();
            function say(message) {
                status.textContent = message;
                status.hidden = false;
            }
            function thanks() {
                sent = true;
                panel.textContent = '';
                var k = el('div', { 'class': 'kopf' });
                k.appendChild(el('h2', { id: 'lernapp-melden-titel' }, 'Danke!'));
                panel.appendChild(k);
                panel.appendChild(el('p', { 'data-testid': 'lernapp_melden_danke' }, app ? 'Deine Meldung ist angekommen.' : 'Lokaler Test: Die Meldung steht in der Konsole.'));
                var ok = el('button', { type: 'button' }, 'Schließen');
                ok.addEventListener('click', close);
                var kk = el('div', { 'class': 'knoepfe' });
                kk.appendChild(ok);
                panel.appendChild(kk);
                ok.focus();
            }
            send.addEventListener('click', function () {
                send.disabled = true;
                if (app && !token) say('Zum Senden meldest du dich kurz im Dashboard an …');
                sendFeedback(text.value.trim(), o.view, box.checked).then(thanks, function (error) {
                    say(error.message);
                    send.disabled = false;
                });
            });
            knoepfe.appendChild(cancel);
            knoepfe.appendChild(send);
            panel.appendChild(knoepfe);
            made.shadow.appendChild(panel);
            text.focus();
        });
    }

    // with text: the app's own form sends it (and shows what is sent);
    // without: the platform's form
    function feedback(o) {
        return readyPromise.then(function () {
            o = isPlainObject(o) ? o : {};
            var text = typeof o.text === 'string' ? o.text.trim().slice(0, 2000) : '';
            var view = typeof o.view === 'string' ? o.view.slice(0, 200) : '';
            if (text) return sendFeedback(text, view, o.details === true);
            return openFeedback({ view: view });
        });
    }

    // ---------- ?lernapp-debug (local only) ----------

    var debugOut = null;

    function updateDebugBar() {
        if (!debugOut || debugOut.hidden) return;
        readState(false).catch(function () { return undefined; }).then(function (stand) {
            debugOut.textContent = JSON.stringify({
                stand: level >= 1 ? stand : undefined,
                localStorage: level >= 1 ? undefined : ownLocalStorage(),
                report: reported.report,
                result: reported.result
            }, null, 2);
        });
    }

    function addDebugBar() {
        var made = makeHost(document.body);
        var bar = el('div', { 'class': 'debug', 'data-testid': 'lernapp_debug' });
        bar.appendChild(el('strong', {}, 'lernapp-debug'));
        function choice(label, key, options, current) {
            var select = el('select', { 'aria-label': label });
            options.forEach(function (o) {
                var option = el('option', { value: o[0] }, o[1]);
                if (o[0] === current) option.selected = true;
                select.appendChild(option);
            });
            select.addEventListener('change', function () {
                storageSet('sessionStorage', 'lernapp-debug:' + key, select.value || null);
                location.reload();
            });
            bar.appendChild(select);
        }
        choice('Rolle', 'role', [['guest', 'Gast'], ['student', 'Schüler:in'], ['teacher', 'Lehrkraft']], info.role);
        if (info.role === 'student') {
            choice('Klassenstufe', 'grade', [['', 'ohne Klassenstufe']].concat(['5', '6', '7', '8', '9', '10', '11 GK', '11 LK', '12 GK', '12 LK']
                .map(function (g) { return [g, 'Klasse ' + g]; })), info.grade ? info.grade + (info.course ? ' ' + info.course : '') : '');
        }
        choice('Farben', 'theme', [['', 'wie System'], ['light', 'hell'], ['dark', 'dunkel']], debugTheme || '');
        if (level === 2 || level === null) {
            choice('Zuweisung', 'assignment', [['', 'direkt geöffnet'], ['1', 'über Zuweisung']], info.assignment ? '1' : '');
        }
        var show = el('button', { type: 'button' }, 'Stand und Meldungen');
        debugOut = el('pre', { hidden: '' });
        show.addEventListener('click', function () {
            debugOut.hidden = !debugOut.hidden;
            updateDebugBar();
        });
        bar.appendChild(show);
        var clear = el('button', { type: 'button' }, 'Stand löschen');
        clear.addEventListener('click', function () {
            resetState().then(function () { location.reload(); });
        });
        bar.appendChild(clear);
        bar.appendChild(debugOut);
        made.shadow.appendChild(bar);
    }

    // ---------- the test mode (test-<id>.<app domain>) ----------

    // always visible while testing: what is tested, the role played, and
    // the own test data; can be made small
    function addTestBar(test) {
        var made = makeHost(document.body);
        var bar = el('div', { 'class': 'test', role: 'region', 'aria-label': 'Testmodus', 'data-testid': 'lernapp_test' });
        var toggle = el('button', { type: 'button', 'aria-expanded': 'true', 'data-testid': 'lernapp_test_toggle' },
                        'Testmodus' + (app.test.tag ? ' ' + app.test.tag : ''));
        toggle.addEventListener('click', function () {
            var small = bar.classList.toggle('klein');
            toggle.setAttribute('aria-expanded', small ? 'false' : 'true');
        });
        bar.appendChild(toggle);
        var more = el('span', { 'class': 'mehr' });
        if (level >= 1) {
            var select = el('select', { 'aria-label': 'Rolle im Test', 'data-testid': 'lernapp_test_rolle' });
            [['schueler', 'als Schüler:in'], ['lehrkraft', 'als Lehrkraft']].forEach(function (o) {
                var option = el('option', { value: o[0] }, o[1]);
                if (o[0] === (test.rolle || 'schueler')) option.selected = true;
                select.appendChild(option);
            });
            select.addEventListener('change', function () {
                select.disabled = true;
                api('PUT', 'test/role', { rolle: select.value }).then(function () { location.reload(); },
                    function () { select.disabled = false; });
            });
            more.appendChild(select);
            var del = el('button', { type: 'button', 'data-testid': 'lernapp_test_loeschen' }, 'Testdaten löschen');
            del.addEventListener('click', function () {
                if (del.getAttribute('data-sicher') !== '1') {
                    del.setAttribute('data-sicher', '1');
                    del.textContent = 'Wirklich löschen?';
                    return;
                }
                del.disabled = true;
                api('DELETE', 'test/data').then(function () { location.reload(); },
                    function () { del.disabled = false; });
            });
            more.appendChild(del);
            // level 2: what the students reported is shown in the dashboard,
            // not in the app
            if (level >= 2) {
                more.appendChild(el('a', { href: app.dashboard + '/lernapps?test_rueckmeldungen=' + encodeURIComponent(app.id),
                                           target: '_blank', rel: 'noopener', 'data-testid': 'lernapp_test_rueckmeldungen' },
                                    'Rückmeldungen ansehen'));
            }
            var role = test.rolle === 'lehrkraft'
                ? 'Als Lehrkraft siehst du die App so, wie Lehrkräfte sie selbst ausprobieren, ohne Aufgabe.' +
                  (level >= 2 ? ' Was die Schüler:innen gemeldet haben, steht im Dashboard (»Rückmeldungen ansehen«).' : '') + ' '
                : '';
            more.appendChild(el('p', { 'class': 'leise' }, role + 'Gespeichert wird nur in deinen Testdaten (nach 7 Tagen gelöscht).'));
        } else {
            more.appendChild(el('p', { 'class': 'leise' }, 'Diese Version speichert nichts im Dashboard.'));
        }
        bar.appendChild(more);
        made.shadow.appendChild(bar);
    }

    // ---------- the bar of the student view ----------

    var ICON_EYE = '<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M10 12a2 2 0 1 0 4 0a2 2 0 0 0 -4 0"/><path d="M21 12c-2.4 4 -5.4 6 -9 6c-3.6 0 -6.6 -2 -9 -6c2.4 -4 5.4 -6 9 -6c3.6 0 6.6 2 9 6"/></svg>';

    // above the page, not over it: before <body>, so the app's own layout
    // stays as it is. No name of the course or students: it may be on the
    // projector.
    function addViewBar() {
        var made = makeHost(document.documentElement);
        document.documentElement.insertBefore(made.host, document.body);
        made.host.style.display = 'block';
        var bar = el('div', { 'class': 'ansicht', role: 'region', 'aria-label': 'Schüleransicht', 'data-testid': 'lernapp_ansicht' });
        bar.innerHTML = ICON_EYE;
        bar.appendChild(el('span', {}, 'Schüleransicht'));
        var end = el('button', { type: 'button', 'data-testid': 'lernapp_ansicht_beenden' }, 'Beenden');
        end.addEventListener('click', function () {
            // nothing the page still wants to keep while it goes
            pendingState = undefined;
            stopped = true;
            clearView();
            location.replace(app.dashboard + '/lernapps#freigeschaltet');
        });
        bar.appendChild(end);
        made.shadow.appendChild(bar);
        function place() {
            var fixed = [document.documentElement, document.body].some(function (e) {
                return /hidden|clip/.test(getComputedStyle(e).overflowY);
            });
            bar.classList.toggle('ecke', fixed);
        }
        place();
        window.addEventListener('load', place);
        readyPromise.then(function () { setTimeout(place, 300); });
    }

    // ---------- a teacher chooses exercises ----------

    // The app says what is chosen now (each time it changes), the platform
    // has the bar with the way back to the dashboard, the same in every app:
    // from »Zuweisen« (info.choose) at once, with »Übernehmen« and
    // »Abbrechen«; for a teacher who chose something in the app on her own
    // as soon as there is something, with »Als Hausaufgabe stellen«.
    var selection = null;      // { tasks, count, text, details }
    var chooseFolded = false;  // choose(null): the bar in one line
    var chooseBar = null;
    var ICON_CHECK = '<svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12l5 5l10 -10"/></svg>';

    function taskSetting() {
        return manifest.settings.find(function (s) { return s.type === 'tasks'; });
    }

    function choose(chosen) {
        return readyPromise.then(function () {
            if (!taskSetting()) return fail('choose(): in lernapp.json fehlt eine Einstellung vom Typ »tasks«.');
            if (info.role !== 'teacher') return fail('choose(): nur für Lehrkräfte.');
            if (chosen === null) {
                // the selection page was left: from the dashboard the way back
                // stays, in one line
                if (info.choose) chooseFolded = true; else selection = null;
                whenBodyReady(showChooseBar);
                return;
            }
            if (!isPlainObject(chosen) || !Array.isArray(chosen.tasks) || !chosen.tasks.every(function (k) { return typeof k === 'string'; })) {
                return fail('choose(): »tasks« ist eine Liste von Schlüsseln.');
            }
            var has = chosen.count !== undefined && chosen.count !== null;
            if (has && (typeof chosen.count !== 'number' || !isFinite(chosen.count))) return fail('choose(): »count« ist eine Zahl.');
            if (['text', 'details'].some(function (k) { return chosen[k] !== undefined && chosen[k] !== null && typeof chosen[k] !== 'string'; })) {
                return fail('choose(): »text« und »details« sind Texte.');
            }
            chooseFolded = false;
            selection = { tasks: chosen.tasks.slice(), count: has ? chosen.count : null, text: chosen.text || null, details: chosen.details || null };
            whenBodyReady(showChooseBar);
        });
    }

    function showChooseBar() {
        var shown = !!info.choose || (selection !== null && selection.tasks.length > 0);
        if (!chooseBar) {
            if (!shown) return;
            chooseBar = addChooseBar();
        }
        chooseBar.host.style.display = shown ? 'block' : 'none';
        chooseBar.bar.classList.toggle('klein', chooseFolded);
        if (shown) {
            var n = selection.tasks.length;
            chooseBar.number.textContent = selection.text ? selection.text.slice(0, 80) : n === 0 ? 'Noch nichts ausgewählt' : n === 1 ? '1 ausgewählt' : n + ' ausgewählt';
            chooseBar.details.textContent = n === 0 ? '' : (selection.details || '').slice(0, 160);
            // (nothing chosen and nothing before: nothing to take)
            chooseBar.take.disabled = n === 0 && !(info.choose && info.choose.tasks.length > 0);
        }
        chooseBar.place();
    }

    function addChooseBar() {
        var made = makeHost(document.documentElement);
        made.host.style.display = 'block';
        var bar = el('div', { 'class': 'waehlen', role: 'region', 'aria-label': 'Aufgaben auswählen', 'data-testid': 'lernapp_auswahl' });
        var text = el('div', { 'class': 'text' });
        var number = el('b', { 'aria-live': 'polite', 'data-testid': 'lernapp_auswahl_zahl' });
        var details = el('span', { 'data-testid': 'lernapp_auswahl_details' });
        text.appendChild(number);
        text.appendChild(details);
        if (info.choose && choice.label) text.appendChild(el('span', { 'data-testid': 'lernapp_auswahl_fuer' }, 'Für ' + choice.label));
        bar.appendChild(text);
        var buttons = el('div', { 'class': 'tasten' });
        if (info.choose) {
            var cancel = el('button', { type: 'button', 'class': 'abbrechen', 'data-testid': 'lernapp_auswahl_abbrechen' }, 'Abbrechen');
            cancel.addEventListener('click', cancelChoice);
            buttons.appendChild(cancel);
        }
        var take = el('button', { type: 'button', 'class': 'haupt', 'data-testid': 'lernapp_auswahl_uebernehmen' });
        take.innerHTML = ICON_CHECK;
        take.appendChild(el('span', {}, info.choose ? 'Übernehmen' : 'Als Hausaufgabe stellen'));
        take.addEventListener('click', takeChoice);
        buttons.appendChild(take);
        bar.appendChild(buttons);
        made.shadow.appendChild(bar);
        // room for it at the end of the page; the variable is for what an app
        // keeps at the lower edge itself (and for the info button)
        function place() {
            var h = made.host.style.display === 'none' ? 0 : bar.offsetHeight + 16;
            document.documentElement.style.setProperty('--lernapp-leiste', h + 'px');
            document.documentElement.style.paddingBottom = h ? h + 'px' : '';
        }
        window.addEventListener('load', place);
        window.addEventListener('resize', place);
        return { host: made.host, bar: bar, number: number, details: details, take: take, place: place };
    }

    function takeChoice() {
        var setting = taskSetting();
        var settings = {};
        settings[setting.key] = selection.tasks;
        if (selection.count !== null && typeof setting.count_setting === 'string') settings[setting.count_setting] = selection.count;
        if (!app) {
            console.info('LernApp.choose', settings);
            return;
        }
        storageSet('sessionStorage', 'lernapp-auswahl', null);
        location.assign(app.dashboard + '/lernapps#zuweisen=' + encodeURIComponent(app.id) +
            '&einstellungen=' + encodeURIComponent(JSON.stringify(settings)));
    }

    // the dialog in the other tab stays as it was
    function cancelChoice() {
        storageSet('sessionStorage', 'lernapp-auswahl', null);
        window.close();
        // (a browser that doesn't let the page close itself)
        setTimeout(function () {
            chooseBar.number.textContent = 'Abgebrochen. Du kannst diesen Tab schließen.';
            chooseBar.details.textContent = '';
            chooseBar.take.disabled = true;
        }, 300);
    }

    window.LernApp = Object.freeze({
        version: VERSION,
        // (the theme as it is now: followSystemTheme)
        ready: function () { return readyPromise.then(function (i) { i.theme = info.theme; return i; }); },
        load: load,
        save: save,
        reset: reset,
        merge: merge,
        report: report,
        result: result,
        opened: opened,
        choose: choose,
        feedback: feedback
    });
})();
