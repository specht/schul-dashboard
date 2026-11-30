// Tipptrainer (/typing, typing.html, include/typing.rb). Reads the keys
// directly from the keyboard, without a text field (no autocorrect, no
// on-screen keyboard on the iPad; /typing_test showed that every key arrives
// there, accents as finished characters on Safari, as dead keys elsewhere).
//
// A round: letter drills or real words from the keys open so far, more of the
// newest keys and of the ones someone misses or is slow on. A wrong key is
// marked, the right one has to follow. Measured: time between right keys
// (pauses count at most 3 s), right at the first try, errors and time per key.
// Sent after the round: numbers only, never the text.
(function () {
    'use strict';
    var D = window.typing_data;
    if (!D) return;

    var ROUND_CHARS = 80;
    var PAUSE_CAP_MS = 3000;
    var SHIFT = '⇧';

    // ---------- the keyboard: rows, fingers ----------
    // finger: l4 l3 l2 l1 (left pinky … index), r1 … r4, t (thumbs)
    var ROWS = [
        [['^', 'l4'], ['1', 'l4'], ['2', 'l3'], ['3', 'l2'], ['4', 'l1'], ['5', 'l1'], ['6', 'r1'], ['7', 'r1'], ['8', 'r2'], ['9', 'r3'], ['0', 'r4'], ['ß', 'r4'], ['´', 'r4']],
        [['q', 'l4'], ['w', 'l3'], ['e', 'l2'], ['r', 'l1'], ['t', 'l1'], ['z', 'r1'], ['u', 'r1'], ['i', 'r2'], ['o', 'r3'], ['p', 'r4'], ['ü', 'r4'], ['+', 'r4']],
        [['a', 'l4'], ['s', 'l3'], ['d', 'l2'], ['f', 'l1'], ['g', 'l1'], ['h', 'r1'], ['j', 'r1'], ['k', 'r2'], ['l', 'r3'], ['ö', 'r4'], ['ä', 'r4'], ['#', 'r4']],
        [['⇧L', 'l4', 'wide'], ['y', 'l4'], ['x', 'l3'], ['c', 'l2'], ['v', 'l1'], ['b', 'l1'], ['n', 'r1'], ['m', 'r1'], [',', 'r2'], ['.', 'r3'], ['-', 'r4'], ['⇧R', 'r4', 'wide']],
        [[' ', 't', 'space']],
    ];
    var FINGER = {};
    ROWS.forEach(function (row) { row.forEach(function (k) { FINGER[k[0]] = k[1]; }); });
    // after »mit dem«
    var FINGER_NAME = {
        l4: 'linken kleinen Finger', l3: 'linken Ringfinger', l2: 'linken Mittelfinger', l1: 'linken Zeigefinger',
        r1: 'rechten Zeigefinger', r2: 'rechten Mittelfinger', r3: 'rechten Ringfinger', r4: 'rechten kleinen Finger', t: 'Daumen',
    };
    var HOME = { f: true, j: true };
    // characters typed with shift: on which key
    var SHIFTED = { '!': '1', '?': 'ß' };
    var LEFT = { l4: 1, l3: 1, l2: 1, l1: 1 };

    // the key a character is on, and whether it needs shift
    function key_of(ch) {
        if (ch === ' ') return { key: ' ', shift: false };
        if (SHIFTED[ch]) return { key: SHIFTED[ch], shift: true };
        var low = ch.toLowerCase();
        if (low !== ch && FINGER[low]) return { key: low, shift: true };
        return { key: ch, shift: false };
    }
    // shift with the other hand's pinky
    function shift_for(key) { return LEFT[FINGER[key]] ? '⇧R' : '⇧L'; }

    // ---------- words ----------
    // common German words; nouns with their capital (they come once capitals
    // are open – never written small)
    var WORDS = ('ab aber acht alle allein alles als also alt am an andere anders auch auf aus bald bei beide bis bitte blau ' +
        'da dabei dafür damit danke dann darf das dass dein dem den denn der des dich die dies dir doch dort drei du durch ' +
        'eben ein eine einen einer eins elf ende er erst es essen etwas euch fall falls fast fein fertig fest finden fragen frei froh früh für ' +
        'gab ganz gar geben gegen gehen gelb genau gern gestern gibt ging glas gleich groß gut haben hallo halt hat hatte heiß heißen helfen her heute hier hin hoch hören ' +
        'ich ihm ihn ihr ihre im immer in ins ist ja jede jeder jetzt kalt kam kann kaum kein keine klar klein kommen können kurz ' +
        'lachen lang lange lass lassen laut leben legen leicht leise lesen lieb lies los machen mal man mehr mein mich mir mit morgen müde muss ' +
        'nach nah nein neu neun nicht nichts nie noch nun nur ob oder oft ohne rad rasch rot ruhig sagen sah sehr sein seit selbst sich sie sieben sind so sofort soll ' +
        'spielen still sitzen schon schnell schön schreiben sehen sechs süß tag tief toll tun über um und uns unten viel vier vom von vor wahr ' +
        'wann war warm was weil weit welche wenn wer wie wieder will wir wo wohl zehn zu zum zur zwei zwölf ' +
        'als lass das fall falls all las saß ja da kalk lad sad öl aal ss dad salsa alfa ' +
        'Affe Angst Apfel Arm Auto Ball Baum Berg Bett Bild Blatt Blume Boot Brief Brot Buch Bus Dach Dorf Ei Eis Ende Ente Erde Essen Fahrrad Farbe Feld Fenster Feuer Film Fisch Frage Frau Freund Fuß ' +
        'Garten Gast Geld Glas Glück Gras Haar Hals Hand Haus Heft Herbst Herz Himmel Hof Hose Hund Hut Insel Jahr Junge Kaffee Kakao Katze Kind Kino Klasse Kopf Kuchen Kuh ' +
        'Lamm Land Laus Lehrer Licht Lied Löwe Luft Mädchen Maus Meer Milch Mond Mund Musik Mutter Nacht Nase Nest Obst Ohr Onkel Papa Pferd Pizza Platz Rad Regen Rose ' +
        'Saft Salz Satz Schaf Schiff Schuh Schule See Sonne Spiel Stadt Stein Stern Stift Straße Stuhl Sturm Tag Tante Tasche Tee Tier Tisch Tor Turm Uhr Vater Vogel Wald Wasser Weg Wind Winter Wolke Wort Zahl Zeit Zug').split(' ');

    // ---------- state ----------
    var state = D.state;
    var level = state.level;
    var mode_turn = 0;
    var round = null;      // {text, pos, mode, missed:Set, errors:{}, times:{}, first_ok, ms, last, started}
    var busy = false;
    var dead = null;       // a dead key waiting (Chrome, Firefox): ´ ^ `
    var COMBINE = {
        '´': { a: 'á', e: 'é', i: 'í', o: 'ó', u: 'ú', ' ': '´' },
        '^': { a: 'â', e: 'ê', i: 'î', o: 'ô', u: 'û', ' ': '^' },
        '`': { a: 'à', e: 'è', i: 'ì', o: 'ò', u: 'ù', ' ': '`' },
    };

    function el(tag, cls, text) {
        var e = document.createElement(tag);
        if (cls) e.className = cls;
        if (text !== undefined && text !== null) e.textContent = text;
        return e;
    }
    function $id(id) { return document.getElementById(id); }
    // Tabler in the new design, Fork Awesome in today's
    var FA = { star: 'fa-star', keyboard: 'fa-keyboard-o', flame: 'fa-fire', trophy: 'fa-trophy', 'arrow-up': 'fa-arrow-up',
        'arrows-maximize': 'fa-expand', 'arrows-minimize': 'fa-compress' };
    function icon(name) {
        var preview = document.body.classList.contains('ui-preview');
        var i = el('i', preview ? 'ti ti-' + name : 'fa ' + (FA[name] || ''));
        i.setAttribute('aria-hidden', 'true');
        return i;
    }

    // the open keys (letters and signs; '⇧' means capitals)
    function open_keys() {
        var keys = [];
        D.levels.slice(0, level).forEach(function (pair) { keys = keys.concat(pair); });
        return keys;
    }
    function newest_keys() { return D.levels[level - 1] || []; }
    function capitals_open() { return open_keys().indexOf(SHIFT) >= 0; }
    function letters_open() {
        return open_keys().filter(function (k) { return k !== SHIFT && /[a-zäöüß]/.test(k); });
    }
    function signs_open() {
        return open_keys().filter(function (k) { return k !== SHIFT && !/[a-zäöüß]/.test(k); });
    }

    // how much a key should come up: the newest more, the ones missed or
    // slow more (from the last rounds, include/typing.rb)
    function weights() {
        var w = {};
        var stats = state.keys || {};
        var times = Object.keys(stats).map(function (k) { return stats[k].ms; }).filter(function (x) { return x > 0; });
        var avg = times.length ? times.reduce(function (a, b) { return a + b; }, 0) / times.length : 0;
        var fresh = newest_keys();
        letters_open().concat(signs_open()).forEach(function (k) {
            var s = stats[k] || null;
            var x = 1;
            if (fresh.indexOf(k) >= 0) x += 2.5;
            if (!s || s.n < 10) x += 1;
            if (s) {
                x += 8 * s.error_rate;
                if (avg > 0 && s.ms > avg) x += Math.min(2, (s.ms - avg) / avg * 2);
            }
            w[k] = x;
        });
        return w;
    }
    function pick(w) {
        var keys = Object.keys(w);
        var sum = keys.reduce(function (a, k) { return a + w[k]; }, 0);
        var r = Math.random() * sum;
        for (var i = 0; i < keys.length; i++) {
            r -= w[keys[i]];
            if (r <= 0) return keys[i];
        }
        return keys[keys.length - 1];
    }

    // letter drill: groups of 2 to 5 letters, no letter three times in a row
    function drill_text() {
        var w = weights();
        var letters = {};
        Object.keys(w).forEach(function (k) { if (/[a-zäöüß]/.test(k)) letters[k] = w[k]; });
        var out = [];
        var len = 0;
        while (len < ROUND_CHARS) {
            var n = 2 + Math.floor(Math.random() * 4);
            var g = '';
            while (g.length < n) {
                var c = pick(letters);
                if (g.length >= 2 && g[g.length - 1] === c && g[g.length - 2] === c) continue;
                g += c;
            }
            if (capitals_open() && Math.random() < 0.15) g = g[0].toUpperCase() + g.slice(1);
            out.push(g);
            len += g.length + 1;
        }
        return finish(out);
    }

    function word_ok(word) {
        var open = letters_open();
        var first = word[0];
        if (first !== first.toLowerCase() && !capitals_open()) return false;
        for (var i = 0; i < word.length; i++) {
            if (open.indexOf(word[i].toLowerCase()) < 0) return false;
        }
        return true;
    }
    function words_available() {
        var seen = {};
        return WORDS.filter(function (x) { if (seen[x] || !word_ok(x)) return false; seen[x] = true; return true; });
    }
    // words: the ones with the keys that need practice more often
    function words_text() {
        var w = weights();
        var list = words_available();
        var scored = {};
        list.forEach(function (word) {
            var s = 0;
            for (var i = 0; i < word.length; i++) s += w[word[i].toLowerCase()] || 1;
            scored[word] = Math.pow(s / word.length, 2);
        });
        var out = [];
        var len = 0;
        var last = null;
        while (len < ROUND_CHARS) {
            var word = pick(scored);
            if (word === last && list.length > 1) continue;
            last = word;
            out.push(word);
            len += word.length + 1;
        }
        return finish(out);
    }
    // with , . open: now and then after a word
    function finish(parts) {
        var signs = signs_open().filter(function (s) { return s === ',' || s === '.' || s === '!' || s === '?'; });
        if (signs.length) {
            for (var i = 0; i < parts.length - 1; i++) {
                if (Math.random() < 0.18) parts[i] += signs[Math.floor(Math.random() * signs.length)];
            }
        }
        var minus = signs_open().indexOf('-') >= 0;
        if (minus && parts.length > 3) parts[1] = parts[1] + '-' + parts[2];
        return parts.join(' ');
    }

    // ---------- a round ----------
    function new_round() {
        // first only drills; once there are enough real words, every other round
        var can_words = words_available().length >= 12;
        var mode = (can_words && mode_turn % 2 === 1) ? 'words' : 'drill';
        mode_turn += 1;
        round = {
            text: mode === 'words' ? words_text() : drill_text(), pos: 0, mode: mode,
            missed: {}, errors: {}, times: {}, first_ok: 0, ms: 0, last: null, started: false,
        };
        $id('ty_kind').textContent = mode === 'words' ? 'Wörter' : 'Buchstaben';
        $id('ty_card').hidden = false;
        $id('ty_result').hidden = true;
        $id('ty_start').hidden = false;
        render_text();
        render_keyboard();
    }

    function render_text() {
        var box = $id('ty_text');
        box.textContent = '';
        for (var i = 0; i < round.text.length; i++) {
            var ch = round.text[i];
            var s = el('span', null, ch === ' ' ? ' ' : ch);
            if (i < round.pos) s.className = 'ty-done' + (round.missed[i] ? ' ty-missed' : '');
            else if (i === round.pos) s.className = 'ty-now' + (ch === ' ' ? ' ty-space' : '');
            box.appendChild(s);
        }
        var next = round.text[round.pos];
        var hint = $id('ty_hint');
        hint.textContent = '';
        if (next !== undefined) {
            var k = key_of(next);
            var b = el('b', null, next === ' ' ? 'Leertaste' : next);
            hint.appendChild(b);
            hint.appendChild(document.createTextNode(' mit dem ' + FINGER_NAME[FINGER[k.key]] +
                (k.shift ? ', dazu die Umschalttaste mit dem ' + (shift_for(k.key) === '⇧R' ? 'rechten' : 'linken') + ' kleinen Finger' : '')));
        }
    }

    // keys she has mastered show no help (only the frame of the next key)
    function mastered(key) {
        var s = (state.keys || {})[key];
        return !!(s && s.n >= 40 && s.error_rate < 0.03);
    }

    // the keyboard: built once, then only its classes change (so that a key
    // can be seen going down)
    var key_els = {};
    function build_keyboard() {
        var kb = $id('ty_kb');
        kb.textContent = '';
        ROWS.forEach(function (row) {
            var r = el('div', 'ty-row');
            row.forEach(function (k) {
                var name = k[0];
                var key = el('div', 'ty-key ty-f-' + k[1] + (k[2] === 'wide' ? ' ty-wide' : '') + (k[2] === 'space' ? ' ty-space-key' : ''));
                if (name === '⇧L' || name === '⇧R') key.appendChild(icon('arrow-up'));
                else if (name !== ' ') key.textContent = name;
                if (HOME[name]) key.classList.add('ty-home');
                key_els[name] = key;
                r.appendChild(key);
            });
            kb.appendChild(r);
        });
    }

    function render_keyboard() {
        var open = open_keys();
        var fresh = newest_keys();
        var next = round ? round.text[round.pos] : undefined;
        var nk = next !== undefined && !$id('ty_card').hidden ? key_of(next) : null;
        Object.keys(key_els).forEach(function (name) {
            var key = key_els[name];
            var is_shift = name === '⇧L' || name === '⇧R';
            var is_open = name === ' ' || open.indexOf(name) >= 0 || (is_shift && open.indexOf(SHIFT) >= 0) ||
                Object.keys(SHIFTED).some(function (s) { return SHIFTED[s] === name && open.indexOf(s) >= 0; });
            key.classList.toggle('ty-locked', !is_open);
            key.classList.toggle('ty-new', fresh.indexOf(name) >= 0 || (is_shift && fresh.indexOf(SHIFT) >= 0));
            var is_next = !!(nk && (name === nk.key || (nk.shift && name === shift_for(nk.key))));
            key.classList.toggle('ty-next', is_next);
            key.classList.toggle('ty-quiet', is_next && name !== ' ' && mastered(name));
        });
    }

    // a right key goes down for a moment
    function press(ch) {
        var k = key_of(ch);
        [k.key, k.shift ? shift_for(k.key) : null].forEach(function (name) {
            var key = name && key_els[name];
            if (!key) return;
            key.classList.add('ty-press');
            setTimeout(function () { key.classList.remove('ty-press'); }, 110);
        });
    }

    function typed(ch) {
        if (!round || busy || $id('ty_card').hidden) return;
        var expected = round.text[round.pos];
        var now = performance.now();
        if (!round.started) {
            round.started = true;
            round.last = now;
            $id('ty_start').hidden = true;
        }
        var key = expected === ' ' ? ' ' : expected;
        if (ch === expected) {
            var dt = Math.min(PAUSE_CAP_MS, now - round.last);
            // the first key has no time before it
            if (round.pos > 0 || round.ms > 0) {
                round.ms += dt;
                var t = (round.times[key] = round.times[key] || [0, 0]);
                t[0] += Math.round(dt);
                t[1] += 1;
            }
            round.last = now;
            press(ch);
            if (!round.missed[round.pos]) round.first_ok += 1;
            round.pos += 1;
            if (round.pos >= round.text.length) { finish_round(); return; }
            render_text();
            render_keyboard();
        } else {
            if (!round.missed[round.pos]) round.errors[key] = (round.errors[key] || 0) + 1;
            round.missed[round.pos] = true;
            var now_span = $id('ty_text').querySelector('.ty-now');
            if (now_span) {
                now_span.classList.remove('ty-wrong');
                void now_span.offsetWidth;
                now_span.classList.add('ty-wrong');
            }
        }
    }

    function stars(apm, acc) {
        var target = state.target;
        if (acc >= 0.97 && apm >= target) return 3;
        if (acc >= D.good_accuracy) return 2;
        return 1;
    }

    function finish_round() {
        busy = true;
        var chars = round.text.length;
        var ms = Math.max(500, Math.round(round.ms));
        var apm = Math.round(chars * 60000 / ms);
        var acc = round.first_ok / chars;
        var best_before = state.best_apm || 0;
        var level_before = level;
        api_call('/api/typing/round', {
            level: level, mode: round.mode, chars: chars, ms: ms, first_ok: round.first_ok,
            errors: round.errors, times: round.times,
        }, function (data) {
            busy = false;
            if (!data.success || !data.ok) return;
            state = data.state;
            level = state.level;
            show_result(apm, acc, best_before, level > level_before);
            render_head();
        });
    }

    function show_result(apm, acc, best_before, level_up) {
        $id('ty_card').hidden = true;
        $id('ty_result').hidden = false;
        var n = stars(apm, acc);
        var sbox = $id('ty_stars');
        sbox.textContent = '';
        for (var i = 0; i < 3; i++) {
            var st = icon('star');
            if (i < n) st.classList.add('ty-star-on');
            sbox.appendChild(st);
        }
        $id('ty_result_title').textContent = n === 3 ? 'Super!' : (n === 2 ? 'Gut gemacht!' : 'Geschafft!');
        $id('ty_apm').textContent = apm;
        $id('ty_acc').textContent = Math.round(acc * 100) + ' %';
        var praise = [];
        if (best_before > 0 && apm > best_before) praise.push('Neue Bestleistung!');
        if (acc >= 0.99) praise.push('Fast ohne Fehler!');
        $id('ty_praise').textContent = praise.join(' ');
        // the keys she missed most in this round
        var missed = Object.keys(round.errors).sort(function (a, b) { return round.errors[b] - round.errors[a]; }).slice(0, 3);
        $id('ty_practice').textContent = missed.length
            ? 'Üb noch: ' + missed.map(function (k) { return k === ' ' ? 'Leertaste' : k; }).join(', ') + ' – die kommen jetzt öfter.'
            : '';
        var lu = $id('ty_levelup');
        if (level_up) {
            var keys = newest_keys().map(function (k) { return k === SHIFT ? 'Großbuchstaben' : k; });
            lu.textContent = 'Neue ' + (keys.length === 1 && keys[0] === 'Großbuchstaben' ? 'Tasten: Großbuchstaben mit der Umschalttaste!' : 'Tasten: ' + keys.join(' und ') + '!');
            lu.hidden = false;
        } else {
            lu.hidden = true;
        }
        $id('bu_ty_next').focus();
        render_keyboard();
    }

    // ---------- the head: today, days in a row, best, the way to the next keys ----------
    function render_head() {
        set_fact('ty_today', 'keyboard', 'Heute ' + String(state.today_minutes).replace('.', ',') + ' Min.');
        set_fact('ty_streak', 'flame', state.streak > 1 ? state.streak + ' Tage in Folge' : '');
        set_fact('ty_best', 'trophy', state.best_apm > 0 ? 'Beste: ' + state.best_apm + ' Anschläge/Min.' : '');
        var total = 0, open = 0;
        D.levels.forEach(function (pair, i) { total += pair.length; if (i < level) open += pair.length; });
        $id('ty_keys_label').textContent = open + ' von ' + total + ' Tasten';
        var bar = $id('ty_bar');
        bar.firstChild.style.width = Math.round(open / total * 100) + '%';
        bar.setAttribute('aria-valuemax', String(total));
        bar.setAttribute('aria-valuenow', String(open));
        var next_pair = D.levels[level];
        $id('ty_target_label').textContent = next_pair
            ? 'Nächste Tasten: ' + next_pair.map(function (k) { return k === SHIFT ? 'Großbuchstaben' : k; }).join(' ') + ' – bei ' + state.target + ' Anschlägen pro Minute und wenig Fehlern'
            : 'Alle Tasten frei!';
        var dots = $id('ty_dots');
        dots.textContent = '';
        if (next_pair) {
            for (var i = 0; i < D.good_rounds; i++) dots.appendChild(el('span', 'ty-dot' + (i < state.good_in_a_row ? ' ty-dot-on' : '')));
            dots.appendChild(el('span', null, state.good_in_a_row + ' von ' + D.good_rounds + ' guten Runden hintereinander'));
        }
    }
    function set_fact(id, name, text) {
        var e = $id(id);
        e.textContent = '';
        e.hidden = !text;
        if (!text) return;
        e.appendChild(icon(name));
        e.appendChild(document.createTextNode(text));
    }

    // ---------- keys ----------
    document.addEventListener('keydown', function (e) {
        if (e.metaKey || e.ctrlKey || e.altKey) return;
        // after a round: space or Enter for the next one
        if (!$id('ty_result').hidden) {
            if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); if (!busy) new_round(); }
            return;
        }
        if (e.key === 'Dead') {
            dead = e.code === 'Backquote' ? '^' : (e.code === 'Equal' ? '´' : '´');
            e.preventDefault();
            return;
        }
        if (!e.key || e.key.length !== 1) return;
        e.preventDefault();
        var ch = e.key;
        if (dead) {
            var c = (COMBINE[dead] || {})[ch];
            ch = c !== undefined ? c : dead + ch;
            dead = null;
        }
        typed(ch);
    });
    $id('bu_ty_next').addEventListener('click', function () { if (!busy) new_round(); });

    // ---------- distraction free ----------
    // the trainer covers the dashboard; »Vollbild« hides the browser's bars
    // (Safari on the iPad: the webkit names)
    document.body.classList.add('ty-focus');
    var root = document.documentElement;
    var fs_button = $id('bu_ty_fullscreen');
    function in_fullscreen() { return !!(document.fullscreenElement || document.webkitFullscreenElement); }
    function fullscreen_label() {
        fs_button.textContent = '';
        fs_button.appendChild(icon(in_fullscreen() ? 'arrows-minimize' : 'arrows-maximize'));
        fs_button.appendChild(el('span', null, in_fullscreen() ? 'Vollbild beenden' : 'Vollbild'));
    }
    if (!(root.requestFullscreen || root.webkitRequestFullscreen)) {
        fs_button.hidden = true;
    } else {
        fs_button.addEventListener('click', function () {
            if (in_fullscreen()) {
                (document.exitFullscreen || document.webkitExitFullscreen).call(document);
            } else {
                var r = (root.requestFullscreen || root.webkitRequestFullscreen).call(root);
                if (r && r.catch) r.catch(function () {});
            }
            fs_button.blur();
        });
        ['fullscreenchange', 'webkitfullscreenchange'].forEach(function (t) { document.addEventListener(t, fullscreen_label); });
        fullscreen_label();
    }

    build_keyboard();
    render_head();
    new_round();
})();
