// Tipptrainer (/typing, typing.html, include/typing.rb). Reads the keys
// directly from the keyboard, without a text field (no autocorrect, no
// on-screen keyboard on the iPad; /typing_test showed that every key arrives
// there, accents as finished characters on Safari, as dead keys elsewhere).
//
// The curriculum: the keys in steps (include/typing_rules.rb: home row,
// frequent letters, capitals, full stop and comma, the rarer ones). Each step
// begins with an introduction (the new keys from the finger's home key and
// back, the first words with them); then real words and, once capitals and
// full stop are open, sentences – from the subject chosen (typing_texts.js)
// or the base vocabulary (typing_words_de.js), more of the new keys and of
// the ones missed or slow; every fourth round a review of the keys missed
// most. Ordered alternations only on the first steps (no vowel yet),
// pronounceable syllables only while there are too few words. Three good
// rounds in a row (accuracy first, then speed) open the next step.
// A wrong key is marked, the right one has to follow (or, with corrections
// on, deleted with the backspace first). Sent after a round: numbers only,
// never the text.
//
// Besides the rounds of the curriculum: games (Tastenjagd, Wörterregen, a
// race against her own ghost), a typing test of three minutes (comparable
// over the year, on her student page) and dictation (the browser reads
// aloud). They count as practice time, never for the next keys
// (typing_rules.rb). Settings on this device: keyboard, hands, corrections,
// sounds.
(function () {
    'use strict';
    var D = window.typing_data;
    if (!D) return;

    var ROUND_CHARS = 80;
    var PAUSE_CAP_MS = 3000;
    var SHIFT = '⇧';

    // ---------- the keyboard: rows, fingers ----------
    // finger: l4 l3 l2 l1 (left pinky … index), r1 … r4, t (thumbs)
    // a German keyboard, staggered as a real one: [key, finger, width in key
    // units]; every row 15 units wide (Tab 1.5, Caps 1.75, shift 1.25 – so Q
    // starts half a key further right than 1, A a quarter key further than Q);
    // keys starting with '~' are not practised (drawn quietly)
    var ROWS = [
        [['^', 'l4'], ['1', 'l4'], ['2', 'l3'], ['3', 'l2'], ['4', 'l1'], ['5', 'l1'], ['6', 'r1'], ['7', 'r1'], ['8', 'r2'], ['9', 'r3'], ['0', 'r4'], ['ß', 'r4'], ['´', 'r4'], ['~back', 'r4', 2]],
        [['~tab', 'l4', 1.5], ['q', 'l4'], ['w', 'l3'], ['e', 'l2'], ['r', 'l1'], ['t', 'l1'], ['z', 'r1'], ['u', 'r1'], ['i', 'r2'], ['o', 'r3'], ['p', 'r4'], ['ü', 'r4'], ['+', 'r4'], ['~enter', 'r4', 1.5]],
        [['~caps', 'l4', 1.75], ['a', 'l4'], ['s', 'l3'], ['d', 'l2'], ['f', 'l1'], ['g', 'l1'], ['h', 'r1'], ['j', 'r1'], ['k', 'r2'], ['l', 'r3'], ['ö', 'r4'], ['ä', 'r4'], ['#', 'r4'], ['~enter2', 'r4', 1.25]],
        [['⇧L', 'l4', 1.25], ['<', 'l4'], ['y', 'l4'], ['x', 'l3'], ['c', 'l2'], ['v', 'l1'], ['b', 'l1'], ['n', 'r1'], ['m', 'r1'], [',', 'r2'], ['.', 'r3'], ['-', 'r4'], ['⇧R', 'r4', 2.75]],
        [[' ', 't', 6.25]],
    ];
    var MOD_LABEL = { '~back': ['icon', 'arrow-left'], '~tab': ['text', 'Tab'], '~enter': ['text', 'Enter'], '~enter2': ['text', ''], '~caps': ['icon', 'lock'] };
    var FINGER = {};
    ROWS.forEach(function (row) { row.forEach(function (k) { FINGER[k[0]] = k[1]; }); });
    // after »mit dem«
    var FINGER_NAME = {
        l4: 'linken kleinen Finger', l3: 'linken Ringfinger', l2: 'linken Mittelfinger', l1: 'linken Zeigefinger',
        r1: 'rechten Zeigefinger', r2: 'rechten Mittelfinger', r3: 'rechten Ringfinger', r4: 'rechten kleinen Finger', t: 'Daumen',
    };
    var HOME = { f: true, j: true };
    var REST = { a: 1, s: 1, d: 1, f: 1, j: 1, k: 1, l: 1, 'ö': 1 };
    // characters typed with shift: on which key
    var SHIFTED = { '!': '1', '?': 'ß', ':': '.', ';': ',', '"': '2', "'": '#', '(': '8', ')': '9', '/': '7' };
    var LEFT = { l4: 1, l3: 1, l2: 1, l1: 1 };

    // the key a character is on, and whether it needs shift
    var BACK = '\b';
    function key_of(ch) {
        if (ch === ' ') return { key: ' ', shift: false };
        if (ch === BACK) return { key: '~back', shift: false };
        if (SHIFTED[ch]) return { key: SHIFTED[ch], shift: true };
        var low = ch.toLowerCase();
        if (low !== ch && FINGER[low]) return { key: low, shift: true };
        return { key: ch, shift: false };
    }
    // shift with the other hand's pinky
    function shift_for(key) { return LEFT[FINGER[key]] ? '⇧R' : '⇧L'; }

    // ---------- words ----------
    // frequent German words (typing_words_de.js); nouns with their capital –
    // they come once capitals are open, never written small
    var WORDS = window.TYPING_WORDS_DE || [];

    // ---------- state ----------
    var state = D.state;
    var level = state.level;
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
    var FA = { bolt: 'fa-bolt', check: 'fa-check', list: 'fa-list', x: 'fa-times', star: 'fa-star', keyboard: 'fa-keyboard-o', flame: 'fa-fire', trophy: 'fa-trophy', 'arrow-up': 'fa-arrow-up',
        'arrows-maximize': 'fa-expand', 'arrows-minimize': 'fa-compress', 'arrow-left': 'fa-arrow-left', lock: 'fa-lock',
        target: 'fa-bullseye', 'cloud-rain': 'fa-tint', 'ghost-2': 'fa-snapchat-ghost', clock: 'fa-clock-o', headphones: 'fa-headphones',
        heart: 'fa-heart', 'player-play': 'fa-play', refresh: 'fa-refresh', backspace: 'fa-long-arrow-left', 'flag-3': 'fa-flag-checkered',
        volume: 'fa-volume-up', 'device-gamepad-2': 'fa-gamepad' };
    function icon(name) {
        var preview = document.body.classList.contains('ui-preview');
        var i = el('i', preview ? 'ti ti-' + name : 'fa ' + (FA[name] || ''));
        i.setAttribute('aria-hidden', 'true');
        return i;
    }

    // ---------- settings (this device): keyboard, hands, corrections, sounds ----------
    var STORE_SETTINGS = 'pv_typing_settings';
    var settings = { keyboard: true, hands: true, backspace: false, sound: false };
    try {
        var saved = JSON.parse(localStorage.getItem(STORE_SETTINGS) || '{}');
        Object.keys(settings).forEach(function (k) { if (typeof saved[k] === 'boolean') settings[k] = saved[k]; });
    } catch (e) {}
    function save_settings() {
        try { localStorage.setItem(STORE_SETTINGS, JSON.stringify(settings)); } catch (e) {}
    }
    function apply_settings() {
        var app = $id('ty_app');
        app.classList.toggle('ty-no-kb', !settings.keyboard);
        app.classList.toggle('ty-no-hands', !settings.hands);
        Object.keys(settings).forEach(function (k) { $id('ti_ty_' + k).checked = settings[k]; });
    }

    // ---------- time at the trainer (the daily goal) ----------
    // every key and tap counts the time since the one before – reading,
    // thinking, looking at the result – up to 90 s (longer is a break)
    var IDLE_MS = 90000;
    var active = { ms: 0, last: performance.now() };
    function touch() {
        var now = performance.now();
        active.ms += Math.min(IDLE_MS, now - active.last);
        active.last = now;
    }
    function pending_active() { return active.ms + Math.min(IDLE_MS, performance.now() - active.last); }
    function take_active() {
        touch();
        var ms = Math.round(active.ms);
        active.ms = 0;
        return ms;
    }
    document.addEventListener('keydown', touch, true);
    document.addEventListener('pointerdown', touch, true);
    document.addEventListener('visibilitychange', function () {
        if (document.hidden) touch(); else active.last = performance.now();
    });

    // ---------- sounds (off unless switched on) ----------
    var audio = null;
    function tone(freq, start, dur, type, gain, to_freq) {
        var t0 = audio.currentTime + start;
        var o = audio.createOscillator();
        var g = audio.createGain();
        o.type = type || 'sine';
        o.frequency.setValueAtTime(freq, t0);
        if (to_freq) o.frequency.exponentialRampToValueAtTime(to_freq, t0 + dur);
        g.gain.setValueAtTime(0.0001, t0);
        g.gain.exponentialRampToValueAtTime(gain || 0.05, t0 + 0.006);
        g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
        o.connect(g);
        g.connect(audio.destination);
        o.start(t0);
        o.stop(t0 + dur + 0.02);
    }
    function sound(kind) {
        if (!settings.sound) return;
        try {
            if (!audio) {
                var AC = window.AudioContext || window.webkitAudioContext;
                if (!AC) return;
                audio = new AC();
            }
            if (audio.state === 'suspended') audio.resume();
            if (kind === 'key') tone(1500, 0, 0.03, 'triangle', 0.03);
            else if (kind === 'error') tone(170, 0, 0.14, 'square', 0.025);
            else if (kind === 'word') { tone(660, 0, 0.07, 'sine', 0.05); tone(990, 0.06, 0.1, 'sine', 0.05); }
            else if (kind === 'win') [523, 659, 784, 1047].forEach(function (f, i) { tone(f, i * 0.09, 0.18, 'triangle', 0.05); });
            else if (kind === 'lose') tone(392, 0, 0.35, 'sine', 0.05, 196);
        } catch (e) {}
    }

    // ---------- reading aloud (dictation): the browser's own voices ----------
    var LANG = { de: 'de-DE', gewi: 'de-DE', en: 'en-GB' };
    function can_speak() { return !!(window.speechSynthesis && window.SpeechSynthesisUtterance); }
    function voice_for(lang) {
        var voices = [];
        try { voices = window.speechSynthesis.getVoices() || []; } catch (e) {}
        var norm = function (v) { return (v.lang || '').replace('_', '-').toLowerCase(); };
        var exact = voices.filter(function (v) { return norm(v) === lang.toLowerCase(); });
        var near = voices.filter(function (v) { return norm(v).indexOf(lang.slice(0, 2).toLowerCase()) === 0; });
        var list = exact.length ? exact : near;
        return list.filter(function (v) { return v.localService; })[0] || list[0] || null;
    }
    // several pieces one after the other (the whole sentence, then a part)
    function say(texts, lang) {
        if (!can_speak()) return;
        var s = window.speechSynthesis;
        try {
            s.cancel();
            texts.forEach(function (t, i) {
                var u = new SpeechSynthesisUtterance(t);
                u.lang = lang;
                var v = voice_for(lang);
                if (v) u.voice = v;
                u.rate = texts.length > 1 && i === 0 ? 0.9 : 0.8;
                s.speak(u);
            });
        } catch (e) {}
    }
    if (can_speak()) { try { window.speechSynthesis.getVoices(); } catch (e) {} }

    // ---------- what is on screen: practice, the games, the test, dictation ----------
    var activity = 'practice';
    var play = null;       // a game without a text: {mode, next(), typed(ch), …}
    var timers = [];
    function every(fn, ms) { timers.push(setInterval(fn, ms)); }
    var VIEWS = ['ty_card', 'ty_result', 'ty_games', 'ty_panel', 'ty_play', 'ty_rivals'];
    function show_only(id) {
        VIEWS.forEach(function (v) { $id(v).hidden = v !== id; });
        fit_soon();
    }

    // ---------- the page fits the screen, never scrolls ----------
    // the keycap size (--ty-k: text, keyboard, hands follow it) as large as
    // there is room for – after every change of view, size, full screen
    function fit() {
        var app = $id('ty_app');
        app.style.removeProperty('--ty-k');
        if (app.scrollHeight <= app.clientHeight) return;
        var k0 = parseFloat(getComputedStyle($id('ty_text')).fontSize) / 0.62;
        var lo = 16, hi = Math.max(lo, k0), best = lo;
        for (var i = 0; i < 8; i++) {
            var mid = (lo + hi) / 2;
            app.style.setProperty('--ty-k', mid.toFixed(1) + 'px');
            if (app.scrollHeight <= app.clientHeight) { best = mid; lo = mid; } else hi = mid;
        }
        app.style.setProperty('--ty-k', best.toFixed(1) + 'px');
    }
    var fit_pending = false;
    function fit_soon() {
        if (fit_pending) return;
        fit_pending = true;
        requestAnimationFrame(function () { fit_pending = false; fit(); lock_hint(); });
    }
    window.addEventListener('resize', fit_soon);
    window.addEventListener('orientationchange', fit_soon);
    ['fullscreenchange', 'webkitfullscreenchange'].forEach(function (t) { document.addEventListener(t, fit_soon); });
    // whatever runs stops (a round not finished is not stored)
    function stop_all() {
        timers.forEach(function (t) { clearInterval(t); });
        timers = [];
        if (play) {
            play.over = true;
            if (play.raf) cancelAnimationFrame(play.raf);
        }
        play = null;
        round = null;
        $id('ty_app').classList.remove('ty-playing');
        if (can_speak()) { try { window.speechSynthesis.cancel(); } catch (e) {} }
        $id('ty_race').hidden = true;
        $id('ty_clock').hidden = true;
        $id('bu_ty_say').hidden = true;
        $id('ty_text').classList.remove('ty-scroll');
    }
    function fmt_date(d) { return d.slice(8, 10) + '.' + d.slice(5, 7) + '.'; }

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

    // ---------- the rounds of a step (the curriculum) ----------
    // Einführung: the new keys from the finger's home key and back, then
    //   with each other and with the keys before, then the first real words
    // Grundübung: only while no vowel is open (f j, d k, s l): alternations
    //   of the open keys, ordered, never a random string
    // Silben: while there are too few words: pronounceable syllables
    // Wörter, Sätze: real ones, more of the new and the missed keys
    // Wiederholung: words with the keys missed most so far
    var HOME_OF = { l4: 'a', l3: 's', l2: 'd', l1: 'f', r1: 'j', r2: 'k', r3: 'l', r4: 'ö' };
    var VOWELS = 'aeiouäöü';
    function fill(groups, limit) {
        var out = [], len = 0, i = 0;
        if (!groups.length) return '';
        while (len < (limit || ROUND_CHARS)) {
            out.push(groups[i % groups.length]);
            len += groups[i % groups.length].length + 1;
            i += 1;
        }
        return out.join(' ');
    }
    function shuffle(a) {
        for (var i = a.length - 1; i > 0; i--) {
            var j = Math.floor(Math.random() * (i + 1));
            var t = a[i]; a[i] = a[j]; a[j] = t;
        }
        return a;
    }
    function new_letters() { return newest_keys().filter(function (k) { return /[a-zäöüß]/.test(k); }); }
    function words_with(keys, list) {
        return words_available(list).filter(function (w) {
            return keys.some(function (k) { return w.toLowerCase().indexOf(k) >= 0; });
        });
    }

    function intro_text() {
        var fresh = new_letters();
        // capitals: nouns, the shift key with the other hand's little finger
        if (newest_keys().indexOf(SHIFT) >= 0) {
            var nouns = shuffle(words_available().filter(function (w) { return w[0] !== w[0].toLowerCase(); }));
            return fill(nouns.slice(0, 14));
        }
        // digits and signs: the finger's way from its home key up and back,
        // then the way they are written in texts
        var signs = newest_keys().filter(function (k) { return k !== SHIFT && !/[a-zäöüß]/.test(k); });
        if (!fresh.length && signs.some(function (k) { return /[0-9:;"'()\/]/.test(k); })) {
            var sg = [];
            signs.forEach(function (k) {
                var base = SHIFTED[k] || k;
                var h = HOME_OF[FINGER[base]];
                if (h) sg.push(h + k + h, h + k + h);
            });
            var ws = shuffle(words_available()).slice(0, 12);
            ws.forEach(function (w, i) { sg.push(with_signs(w, signs, 1)); });
            return fill(sg);
        }
        // full stop and comma: short words, a comma, a full stop and a capital after it
        if (!fresh.length) return words_text();
        var groups = [];
        fresh.forEach(function (k) {
            var h = HOME_OF[FINGER[k]];
            if (h && h !== k) {
                groups.push(h + k + h, h + k + h, k + k + h, h + k + k);
            } else {
                groups.push(k + k + k, k + k + k);
            }
        });
        if (fresh.length === 2) {
            var a = fresh[0], b = fresh[1];
            groups.push(a + b + a, b + a + b, a + a + b, b + b + a);
        }
        // with the keys before (home row first)
        var before = letters_open().filter(function (k) { return fresh.indexOf(k) < 0; });
        if (before.length) {
            fresh.forEach(function (k) {
                for (var i = 0; i < 2; i++) {
                    var o = before[Math.floor(Math.random() * before.length)];
                    groups.push(o + k + o, k + o + k);
                }
            });
        }
        // the patterns about half the round, then the first real words with the new keys
        var words = shuffle(words_with(fresh)).slice(0, 10);
        if (!words.length) return fill(groups);
        var out = [], len = 0, i = 0;
        while (len < ROUND_CHARS * 0.5) { out.push(groups[i % groups.length]); len += groups[i % groups.length].length + 1; i += 1; }
        i = 0;
        while (len < ROUND_CHARS) { out.push(words[i % words.length]); len += words[i % words.length].length + 1; i += 1; }
        return out.join(' ');
    }

    // steps 1–3: ordered alternations of the open keys
    function practice_text() {
        var open = letters_open();
        var w = weights();
        var groups = [];
        for (var i = 0; i < 24; i++) {
            var a = pick(w), b = pick(w);
            if (a === b) b = open[(open.indexOf(a) + 1) % open.length];
            var forms = [a + a + b, a + b + a, a + b + b + a, b + a + a + b, a + a + b + b];
            groups.push(forms[Math.floor(Math.random() * forms.length)]);
        }
        return fill(groups);
    }

    // pronounceable syllables (consonant–vowel(–consonant)) plus the words there are
    function syllables_text() {
        var open = letters_open();
        var vowels = open.filter(function (k) { return VOWELS.indexOf(k) >= 0; });
        var cons = open.filter(function (k) { return VOWELS.indexOf(k) < 0; });
        if (!vowels.length || !cons.length) return practice_text();
        var w = weights();
        var cw = {}, vw = {};
        cons.forEach(function (k) { cw[k] = w[k] || 1; });
        vowels.forEach(function (k) { vw[k] = w[k] || 1; });
        var groups = [];
        for (var i = 0; i < 18; i++) {
            var syl = pick(cw) + pick(vw);
            if (Math.random() < 0.5) syl += pick(cw);
            if (Math.random() < 0.3) syl += pick(cw) + pick(vw);
            groups.push(syl);
        }
        var words = words_available();
        words.forEach(function (x) { groups.splice(Math.floor(Math.random() * groups.length), 0, x); });
        return fill(groups);
    }

    // the keys missed most (with enough tries), at most three
    function weak_keys() {
        var stats = state.keys || {};
        return Object.keys(stats).filter(function (k) {
            return k !== ' ' && stats[k].n >= 10 && stats[k].error_rate >= 0.04 && letters_open().indexOf(k) >= 0;
        }).sort(function (a, b) { return stats[b].error_rate - stats[a].error_rate; }).slice(0, 3);
    }
    function review_text() {
        var keys = weak_keys();
        var list = shuffle(words_with(keys));
        if (list.length < 6) return words_text();
        return finish(fill(list.slice(0, 20)).split(' '));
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
    function words_available(list) {
        var seen = {};
        return (list || WORDS).filter(function (x) { if (seen[x] || !word_ok(x)) return false; seen[x] = true; return true; });
    }

    // ---------- subjects: Deutsch, Gewi, Latein, Englisch (typing_texts.js) ----------
    var TEXTS = window.TYPING_TEXTS || {};
    var STORE_SUBJECT = 'pv_typing_subject';
    var subject = 'mixed';
    try { subject = localStorage.getItem(STORE_SUBJECT) || 'mixed'; } catch (e) {}
    if (subject !== 'mixed' && !TEXTS[subject]) subject = 'mixed';
    var MIN_SUBJECT_WORDS = 8;
    function subject_words() {
        if (subject === 'mixed') return null;
        var list = words_available(TEXTS[subject].words);
        return list.length >= MIN_SUBJECT_WORDS ? TEXTS[subject].words : null;
    }
    // a sentence fits when every character is on an open key
    function sentence_ok(text) {
        var letters = letters_open();
        var signs = signs_open();
        for (var i = 0; i < text.length; i++) {
            var c = text[i];
            if (c === ' ') continue;
            var low = c.toLowerCase();
            if (low !== c.toUpperCase()) {
                if (letters.indexOf(low) < 0) return false;
                if (c !== low && !capitals_open()) return false;
            } else if (signs.indexOf(c) < 0) {
                return false;
            }
        }
        return true;
    }
    function sentences_available() {
        var keys = subject === 'mixed' ? Object.keys(TEXTS) : [subject];
        var list = [];
        keys.forEach(function (k) { (TEXTS[k].sentences || []).forEach(function (t) { if (sentence_ok(t)) list.push(t); }); });
        return list;
    }
    // fluent writing (after the last key): a short connected text
    function paragraphs_available() {
        var keys = subject === 'mixed' ? Object.keys(TEXTS) : [subject];
        var list = [];
        keys.forEach(function (k) { (TEXTS[k].paragraphs || []).forEach(function (t) { if (sentence_ok(t)) list.push(t); }); });
        return list;
    }
    function paragraph_text() {
        var list = paragraphs_available();
        return list.length ? list[Math.floor(Math.random() * list.length)] : sentences_text();
    }
    function sentences_text() {
        var list = sentences_available().slice();
        var out = [];
        var len = 0;
        while (len < ROUND_CHARS * 0.8 && list.length) {
            var i = Math.floor(Math.random() * list.length);
            out.push(list[i]);
            len += list[i].length + 1;
            list.splice(i, 1);
        }
        return out.join(' ');
    }
    function render_subjects() {
        $id('ty_subjects').hidden = activity === 'test' || !!(play && play.mode === 'g_keys');
        Array.prototype.forEach.call(document.querySelectorAll('.ty-subject'), function (b) {
            var on = b.dataset.subject === subject;
            b.classList.toggle('active', on);
            b.setAttribute('aria-checked', on ? 'true' : 'false');
        });
        var note = $id('ty_subject_note');
        note.textContent = (subject !== 'mixed' && !subject_words() && !$id('ty_subjects').hidden)
            ? 'Für ' + TEXTS[subject].label + ' fehlen noch Tasten – bis dahin gemischte Wörter.'
            : '';
    }
    // words: the ones with the keys that need practice more often
    function words_text() {
        var w = weights();
        var list = words_available(subject_words());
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
    // a word as signs are written with it (chance: how often)
    function random_number(digits) {
        var n = 1 + Math.floor(Math.random() * 3);
        var out = '';
        for (var i = 0; i < n; i++) out += digits[Math.floor(Math.random() * digits.length)];
        return out.replace(/^0+(?=\d)/, '');
    }
    function with_signs(word, signs, chance) {
        var digits = signs.filter(function (k) { return /[0-9]/.test(k); });
        var r = Math.random();
        if (r > chance) return word;
        var options = [];
        if (digits.length) options.push(function () { return word + ' ' + random_number(digits); });
        if (signs.indexOf(':') >= 0) options.push(function () { return word + ':'; });
        if (signs.indexOf(';') >= 0) options.push(function () { return word + ';'; });
        if (signs.indexOf('"') >= 0) options.push(function () { return '"' + word + '"'; });
        if (signs.indexOf('(') >= 0 && signs.indexOf(')') >= 0) options.push(function () { return '(' + word + ')'; });
        if (signs.indexOf('/') >= 0) {
            var other = words_available().filter(function (w) { return w !== word && /^[a-zäöüß]+$/.test(w) === /^[a-zäöüß]+$/.test(word); });
            if (other.length) options.push(function () { return word + '/' + other[Math.floor(Math.random() * other.length)]; });
        }
        if (!options.length) return word;
        return options[Math.floor(Math.random() * options.length)]();
    }

    // with , . open: now and then after a word; digits and the other signs
    // as they come in texts
    function finish(parts) {
        var extra = signs_open().filter(function (k) { return /[0-9:;"()\/]/.test(k); });
        if (extra.length) parts = parts.map(function (w) { return with_signs(w, extra, 0.15); });
        var signs = signs_open().filter(function (s) { return s === ',' || s === '.' || s === '!' || s === '?'; });
        if (signs.length) {
            for (var i = 0; i < parts.length - 1; i++) {
                // never after a sign that ends a word already (»zum;.«)
                if (Math.random() < 0.18 && !/[:;\/]$/.test(parts[i])) parts[i] += signs[Math.floor(Math.random() * signs.length)];
            }
        }
        // a hyphen between two plain words (»Mathe-Heft«), not after signs
        var minus = signs_open().indexOf('-') >= 0;
        var plain = /^[A-Za-zÄÖÜäöüß]+$/;
        if (minus && parts.length > 3 && plain.test(parts[1]) && plain.test(parts[2])) parts[1] = parts[1] + '-' + parts[2];
        return parts.join(' ');
    }

    // ---------- a round ----------
    function new_round() {
        // the first round of a step introduces its keys; then words and
        // sentences when there are enough, every fourth round a review
        var r = state.rounds_on_level || 0;
        var has_words = words_available().length >= 12;
        var has_text = sentences_available().length >= 3;
        var fluent = level >= D.levels.length && paragraphs_available().length > 0;
        var cycle;
        if (fluent) cycle = ['para', 'words', 'text', 'para', 'review'];
        else if (has_words) cycle = has_text ? ['words', 'text', 'words', 'review'] : ['words', 'words', 'words', 'review'];
        else if (letters_open().some(function (k) { return VOWELS.indexOf(k) >= 0; })) cycle = ['syllables', 'intro'];
        else cycle = ['practice', 'intro'];
        var mode = r === 0 ? 'intro' : cycle[(r - 1) % cycle.length];
        if (mode === 'review' && !weak_keys().length) mode = 'words';
        // the last step's introduction is over once its keys are known: then texts
        if (mode === 'intro' && fluent && r > 0) mode = 'para';
        var text = { intro: intro_text, practice: practice_text, syllables: syllables_text, words: words_text,
            text: sentences_text, para: paragraph_text, review: review_text }[mode]();
        var from = subject !== 'mixed' && (mode === 'text' || ((mode === 'words' || mode === 'review') && subject_words())) ? ': ' + TEXTS[subject].label : '';
        var fresh = newest_keys().map(function (k) { return k === SHIFT ? 'Großbuchstaben' : k; }).join(' ');
        begin_round(text, mode, {
            intro: 'Neue Tasten: ' + fresh, practice: 'Grundübung', syllables: 'Silben',
            words: 'Wörter' + from, text: 'Sätze' + from, para: 'Text' + (subject !== 'mixed' ? ': ' + TEXTS[subject].label : ''),
            review: 'Wiederholung: ' + weak_keys().join(', '),
        }[mode]);
    }

    // a text to type: the curriculum's rounds, the test, the race, dictation
    // (extra: hide – the letters hidden until typed; scroll – a long text in
    // three lines; on_start, on_finish)
    function begin_round(text, mode, label, extra) {
        stop_all();
        round = {
            text: text, pos: 0, mode: mode, combo: 0, best_combo: 0,
            missed: {}, errors: {}, times: {}, first_ok: 0, ms: 0, last: null, started: false,
            wrong: [], wrong_el: null, hide: false, shown: {}, revealed: {}, tries: {}, ghost: -1,
        };
        Object.keys(extra || {}).forEach(function (k) { round[k] = extra[k]; });
        // practice: what a good round needs, while typing
        round.guide = activity === 'practice';
        if (round.guide) round.on_start = start_pace;
        $id('ty_budget').hidden = !round.guide;
        $id('ty_pacer').hidden = !round.guide;
        $id('ty_pace').style.width = '0';
        $id('ty_pacer').style.left = '0';
        $id('ty_kind').textContent = label;
        $id('ty_dots').hidden = activity !== 'practice';
        $id('ty_text').classList.toggle('ty-scroll', !!round.scroll);
        $id('ty_text').scrollTop = 0;
        render_subjects();
        show_only('ty_card');
        render_text();
        render_keyboard();
    }

    // the next character to type – or the backspace (a wrong key to delete),
    // or nothing to show (dictation: what she hears)
    function current_next() {
        if (play) return play.next ? play.next() : undefined;
        if (!round || $id('ty_card').hidden) return undefined;
        if (round.wrong.length) return BACK;
        if (round.hide && !round.shown[round.pos] && !round.revealed[round.pos]) return undefined;
        return round.text[round.pos];
    }

    function reduced_motion() {
        return !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
    }

    // the text: built once per round, then only the changed characters
    function render_text() {
        var box = $id('ty_text');
        box.textContent = '';
        round.spans = [];
        for (var i = 0; i < round.text.length; i++) {
            var ch = round.text[i];
            // a normal space: lines break between words, never inside one
            var sp = el('span', null, ch);
            round.spans.push(sp);
            box.appendChild(sp);
            paint(i);
        }
        // the hint before the first key is the longest: its height stays for
        // the round (set after fitting), so that nothing moves on the first key
        $id('ty_hint').style.minHeight = '';
        render_hint();
        render_round_progress();
        render_combo(false);
        render_budget();
        fit_soon();
    }
    function lock_hint() {
        if (!round || round.started) return;
        var hb = $id('ty_hint');
        hb.style.minHeight = '';
        hb.style.minHeight = hb.offsetHeight + 'px';
    }
    // a character's look: done (red if missed), now, hidden (dictation),
    // shown after two tries, where the ghost is (race)
    function paint(i) {
        var sp = round.spans[i];
        if (!sp) return;
        var c = [];
        if (i < round.pos) {
            c.push('ty-done');
            if (round.missed[i]) c.push('ty-missed');
        } else {
            if (i === round.pos) c.push('ty-now');
            if (round.text[i] === ' ') c.push('ty-space');
            if (round.hide && !round.shown[i]) c.push(round.revealed[i] ? 'ty-reveal' : 'ty-hidden');
        }
        if (i === round.ghost) c.push('ty-ghost');
        sp.className = c.join(' ');
    }
    // a long text (the test): three lines, the line being typed on top
    function keep_in_view() {
        var box = $id('ty_text');
        if (!box.classList.contains('ty-scroll')) return;
        var sp = round.spans[round.pos];
        if (!sp) return;
        var lh = sp.offsetHeight || 1;
        var top = Math.max(0, sp.offsetTop - lh * 0.2);
        if (Math.abs(box.scrollTop - top) > lh * 0.5) box.scrollTop = top;
    }
    // with corrections on: the wrong keys stay until deleted
    function render_wrong() {
        if (!round.wrong.length) {
            if (round.wrong_el) round.wrong_el.remove();
            round.wrong_el = null;
            return;
        }
        if (!round.wrong_el) {
            round.wrong_el = el('span', 'ty-wrongs');
            $id('ty_text').insertBefore(round.wrong_el, round.spans[round.pos]);
        }
        round.wrong_el.textContent = round.wrong.join('');
    }
    function backspace() {
        if (!round || !round.wrong.length) return;
        round.wrong.pop();
        render_wrong();
        render_hint();
        render_keyboard();
    }
    // a character done: quiet (red if it was missed), the next one marked;
    // a word typed without a mistake lights up for a moment
    function update_text(prev) {
        paint(prev);
        paint(round.pos);
        keep_in_view();
        if (round.text[prev] === ' ' || prev === round.text.length - 1) {
            var end = round.text[prev] === ' ' ? prev - 1 : prev;
            var start = end;
            while (start > 0 && round.text[start - 1] !== ' ') start -= 1;
            var clean = true;
            for (var i = start; i <= end; i++) if (round.missed[i]) clean = false;
            if (clean && end >= start) {
                for (var j = start; j <= end; j++) {
                    var w = round.spans[j];
                    w.classList.add('ty-flash');
                    (function (x) { setTimeout(function () { x.classList.remove('ty-flash'); }, 700); })(w);
                }
            }
        }
        render_hint();
        render_round_progress();
    }
    // keys in the hint: small keycaps in their finger's colour, labelled
    // like the keyboard below
    function hint_caps(hint, keys) {
        keys.forEach(function (k, i) {
            if (i > 0) hint.appendChild(document.createTextNode(' '));
            hint.appendChild(el('span', 'ty-mini-key ty-f-' + (FINGER[k] || 't'), cap_label(k)));
        });
    }
    function hint_next(hint, next) {
        if (next === ' ') hint.appendChild(el('span', 'ty-mini-key ty-mini-space ty-f-t', 'Leertaste'));
        else hint.appendChild(el('span', 'ty-mini-key ty-f-' + (FINGER[key_of(next).key] || 't'), cap_label(next)));
    }
    function render_hint() {
        var hint = $id(play ? 'ty_play_hint' : 'ty_hint');
        hint.textContent = '';
        var text = function (t) { hint.appendChild(document.createTextNode(t)); };
        var next = current_next();
        if (next === BACK) {
            hint.classList.remove('ty-hint-start');
            text('Erst den Fehler löschen: ');
            var back = el('span', 'ty-mini-key ty-mini-space ty-f-r4');
            back.appendChild(icon('backspace'));
            hint.appendChild(back);
            text(' mit dem rechten kleinen Finger');
            return;
        }
        if (next === undefined) {
            hint.classList.remove('ty-hint-start');
            if (play && play.hint) text(play.hint);
            if (!play && round && round.mode === 'dictation') {
                text('Hör zu und schreib, was du hörst. ');
                hint.appendChild(el('span', 'ty-mini-key ty-mini-space ty-f-r4', 'Enter'));
                text(' nochmal hören');
            }
            return;
        }
        var k = key_of(next);
        if (!play && !round.started && round.pos === 0 && !round.hide) {
            hint.classList.add('ty-hint-start');
            text('Leg die Finger auf ');
            hint_caps(hint, ['a', 's', 'd', 'f']);
            text(' und ');
            hint_caps(hint, ['j', 'k', 'l', 'ö']);
            text(' – die Striche auf ');
            hint_caps(hint, ['f']);
            text(' und ');
            hint_caps(hint, ['j']);
            text(' kannst du fühlen. Dann tipp ');
            hint_next(hint, next);
            text(' mit dem ' + FINGER_NAME[FINGER[k.key]] + '.');
        } else {
            hint.classList.remove('ty-hint-start');
            hint_next(hint, next);
            text(' mit dem ' + FINGER_NAME[FINGER[k.key]] +
                (k.shift ? ', dazu die Umschalttaste mit dem ' + (shift_for(k.key) === '⇧R' ? 'rechten' : 'linken') + ' kleinen Finger' : ''));
        }
    }
    // the speed a good round needs on this step (after the last key: the next milestone)
    function pace_target() {
        if (D.levels[level]) return state.target;
        var reached = state.milestones || [];
        return (D.milestones || []).filter(function (m) { return reached.indexOf(m) < 0; })[0] || 0;
    }
    function allowed_errors(len) { return Math.floor(len * (1 - D.good_accuracy) + 1e-9); }
    // the flag on the bar moves at that speed (pauses count as in the result:
    // up to three seconds) – staying ahead of it is fast enough
    function start_pace() {
        var target = pace_target();
        if (!target) { $id('ty_pacer').hidden = true; return; }
        every(function () {
            if (!round || !round.guide || round.pos >= round.text.length) return;
            var ms = round.ms + Math.min(PAUSE_CAP_MS, performance.now() - round.last);
            var p = Math.min(1, ms * target / 60000 / round.text.length);
            $id('ty_pace').style.width = (p * 100).toFixed(2) + '%';
            $id('ty_pacer').style.left = 'calc(' + (p * 100).toFixed(2) + '% - 0.7rem)';
        }, 150);
    }
    function render_budget() {
        var b = $id('ty_budget');
        if (!round.guide) return;
        var n = Object.keys(round.missed).length;
        var max = allowed_errors(round.text.length);
        b.textContent = n > max ? 'Fehler: ' + n + ', zu viele für eine gute Runde' : 'Fehler: ' + n + ' von ' + max + ' erlaubten';
        b.className = 'ty-budget' + (n > max ? ' ty-budget-over' : (n === max ? ' ty-budget-last' : ''));
    }
    function render_round_progress() {
        $id('ty_roundbar').firstChild.style.width = Math.round(round.pos / round.text.length * 100) + '%';
        if (round.mode === 'g_race') runner('ty_runner_me', round.pos / round.text.length);
    }
    // right at the first try in a row: from 5 on, in colours that rise with it
    function render_combo(bump) {
        var c = $id('ty_combo');
        var n = round.combo || 0;
        c.hidden = n < 5;
        if (n < 5) return;
        c.textContent = '';
        c.appendChild(icon('bolt'));
        c.appendChild(document.createTextNode(n + ' richtig in Folge'));
        c.className = 'ty-combo ty-combo-' + (n >= 60 ? 4 : n >= 30 ? 3 : n >= 15 ? 2 : 1);
        if (bump && n % 5 === 0 && !reduced_motion()) {
            void c.offsetWidth;
            c.classList.add('ty-bump');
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
    // the keycaps as printed on a German keyboard: capital letters, the
    // shifted sign small on top
    var UPPER_SIGN = {'^':'°','1':'!','2':'"','3':'§','4':'$','5':'%','6':'&','7':'/','8':'(','9':')','0':'=',
        'ß':'?','´':'`','+':'*','#':"'",'<':'>',',':';','.':':','-':'_'};
    function cap_label(k) {
        return k.length === 1 && k !== 'ß' && k.toUpperCase() !== k ? k.toUpperCase() : k;
    }
    // two hands beside the space bar: the finger for the next key lights up
    var hand_fingers = [];
    function build_hand(side) {
        var NS = 'http://www.w3.org/2000/svg';
        var svg = document.createElementNS(NS, 'svg');
        svg.setAttribute('viewBox', '0 0 112 104');
        svg.setAttribute('aria-hidden', 'true');
        var g = document.createElementNS(NS, 'g');
        // drawn as the left hand; the right one mirrored
        if (side === 'r') g.setAttribute('transform', 'translate(112 0) scale(-1 1)');
        function rect(x, y, w, h, rx, cls, finger, rot) {
            var r = document.createElementNS(NS, 'rect');
            r.setAttribute('x', x); r.setAttribute('y', y);
            r.setAttribute('width', w); r.setAttribute('height', h);
            r.setAttribute('rx', rx);
            r.setAttribute('class', cls);
            if (finger) {
                r.setAttribute('data-finger', finger);
                hand_fingers.push(r);
            }
            // turned in a group of its own: the rect's own transform is CSS's
            if (rot) {
                var turned = document.createElementNS(NS, 'g');
                turned.setAttribute('transform', rot);
                turned.appendChild(r);
                g.appendChild(turned);
            } else {
                g.appendChild(r);
            }
        }
        // the fingers come out of the palm (drawn over them): pinky, ring,
        // middle, index finger; the thumb towards the space bar
        var f = side === 'l' ? ['l4', 'l3', 'l2', 'l1'] : ['r4', 'r3', 'r2', 'r1'];
        rect(8, 30, 16, 44, 8, 'ty-hf ty-f-' + f[0], f[0]);
        rect(26, 12, 17, 60, 8.5, 'ty-hf ty-f-' + f[1], f[1]);
        rect(45, 4, 17, 66, 8.5, 'ty-hf ty-f-' + f[2], f[2]);
        rect(64, 12, 17, 60, 8.5, 'ty-hf ty-f-' + f[3], f[3]);
        rect(76, 52, 17, 42, 8.5, 'ty-hf ty-f-t', 't', 'rotate(48 84 94)');
        rect(6, 56, 78, 46, 14, 'ty-palm');
        svg.appendChild(g);
        var box = el('div', 'ty-hand ty-hand-' + side);
        box.appendChild(svg);
        return box;
    }
    function build_keyboard() {
        var kb = $id('ty_kb');
        kb.textContent = '';
        hand_fingers = [];
        ROWS.forEach(function (row, ri) {
            var r = el('div', 'ty-row');
            if (ri === ROWS.length - 1) r.appendChild(build_hand('l'));
            row.forEach(function (k) {
                var name = k[0];
                var key = el('div', 'ty-key ty-f-' + k[1] + (name.charAt(0) === '~' ? ' ty-mod' : ''));
                key.style.setProperty('--u', String(k[2] || 1));
                if (name === '⇧L' || name === '⇧R') key.appendChild(icon('arrow-up'));
                else if (MOD_LABEL[name]) {
                    if (MOD_LABEL[name][0] === 'icon') key.appendChild(icon(MOD_LABEL[name][1]));
                    else key.textContent = MOD_LABEL[name][1];
                }
                else if (UPPER_SIGN[name]) {
                    key.classList.add('ty-two');
                    key.appendChild(el('span', 'ty-up', UPPER_SIGN[name]));
                    key.appendChild(el('span', null, name));
                }
                else if (name !== ' ') key.textContent = cap_label(name);
                if (HOME[name]) key.classList.add('ty-home');
                key_els[name] = key;
                r.appendChild(key);
            });
            if (ri === ROWS.length - 1) r.appendChild(build_hand('r'));
            kb.appendChild(r);
        });
    }

    function render_keyboard() {
        var open = open_keys();
        var fresh = newest_keys();
        var next = current_next();
        var nk = next !== undefined ? key_of(next) : null;
        Object.keys(key_els).forEach(function (name) {
            var key = key_els[name];
            var is_shift = name === '⇧L' || name === '⇧R';
            var is_open = name === ' ' || open.indexOf(name) >= 0 || (is_shift && open.indexOf(SHIFT) >= 0) ||
                (name === '~back' && settings.backspace) ||
                Object.keys(SHIFTED).some(function (s) { return SHIFTED[s] === name && open.indexOf(s) >= 0; });
            key.classList.toggle('ty-locked', !is_open);
            key.classList.toggle('ty-new', fresh.indexOf(name) >= 0 || (is_shift && fresh.indexOf(SHIFT) >= 0));
            var is_next = !!(nk && (name === nk.key || (nk.shift && name === shift_for(nk.key))));
            key.classList.toggle('ty-next', is_next);
            key.classList.toggle('ty-quiet', is_next && name !== ' ' && mastered(name));
            // before the first key: where the fingers rest
            key.classList.toggle('ty-rest', !!(round && !round.started && !round.hide && activity === 'practice' && REST[name]));
        });
        // the hands: the finger for the next key (and the one for shift)
        var fingers = {};
        if (nk) {
            fingers[nk.key === ' ' ? 't' : FINGER[nk.key]] = true;
            if (nk.shift) fingers[FINGER[shift_for(nk.key)]] = true;
        }
        hand_fingers.forEach(function (f) {
            f.classList.toggle('ty-hf-on', !!fingers[f.getAttribute('data-finger')]);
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
            if (round.on_start) round.on_start();
        }
        var key = expected === ' ' ? ' ' : expected;
        // a wrong key not deleted yet: whatever comes is wrong too
        if (round.wrong.length) {
            if (round.wrong.length < 8) round.wrong.push(ch);
            render_wrong();
            sound('error');
            return;
        }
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
            if (!round.missed[round.pos]) {
                round.first_ok += 1;
                round.combo = (round.combo || 0) + 1;
                round.best_combo = Math.max(round.best_combo || 0, round.combo);
            }
            round.pos += 1;
            sound('key');
            update_text(round.pos - 1);
            render_combo(true);
            if (round.pos >= round.text.length) { (round.on_finish || finish_round)(); return; }
            if (round.on_move) round.on_move();
            render_keyboard();
        } else {
            if (!round.missed[round.pos]) round.errors[key] = (round.errors[key] || 0) + 1;
            round.missed[round.pos] = true;
            render_budget();
            // the streak starts again, quietly
            round.combo = 0;
            render_combo(false);
            sound('error');
            // dictation: the letter shows after two tries (at once when only
            // its case was wrong)
            if (round.hide && !round.shown[round.pos]) {
                round.tries[round.pos] = (round.tries[round.pos] || 0) + 1;
                if (round.tries[round.pos] >= 2 || ch.toLowerCase() === expected.toLowerCase()) {
                    round.revealed[round.pos] = true;
                    paint(round.pos);
                }
            }
            if (settings.backspace) {
                round.wrong.push(ch);
                render_wrong();
            } else {
                var now_span = round.spans[round.pos];
                now_span.classList.remove('ty-wrong');
                void now_span.offsetWidth;
                now_span.classList.add('ty-wrong');
            }
            render_hint();
            render_keyboard();
        }
    }

    // stars: accuracy first; the third one for being at least as fast as
    // her own speed of late (she measures against herself)
    function stars(apm, acc, recent) {
        if (acc >= 0.97 && (!recent || apm >= recent * 0.95)) return 3;
        if (acc >= D.good_accuracy) return 2;
        return 1;
    }
    var TITLES = {
        3: ['Stark!', 'Spitze!', 'Klasse!', 'Super!'],
        2: ['Gut gemacht!', 'Weiter so!', 'Genau so!', 'Prima!'],
        1: ['Geschafft!', 'Dranbleiben!', 'Schritt für Schritt!', 'Gut, weiter!'],
    };
    function one_of(list) { return list[Math.floor(Math.random() * list.length)]; }

    // a number counts up to its value
    function count_up(el2, to, suffix) {
        if (reduced_motion()) { el2.textContent = to + (suffix || ''); return; }
        var start = performance.now();
        function step(t) {
            var p = Math.min(1, (t - start) / 700);
            el2.textContent = Math.round(to * (1 - Math.pow(1 - p, 3))) + (suffix || '');
            if (p < 1) requestAnimationFrame(step);
        }
        requestAnimationFrame(step);
    }

    // confetti in the fingers' colours: new keys, the daily goal
    function confetti() {
        if (reduced_motion()) return;
        var app = $id('ty_app');
        var colours = ['#9b6dd6', '#3f8fe0', '#2fae6a', '#f0a030', '#e5484d', '#f5c542'];
        for (var i = 0; i < 70; i++) {
            var c = el('span', 'ty-confetti');
            c.style.left = (Math.random() * 100) + '%';
            c.style.background = colours[i % colours.length];
            c.style.setProperty('--ty-drift', (Math.random() * 30 - 15) + 'vw');
            c.style.setProperty('--ty-spin', (Math.random() * 720 - 360) + 'deg');
            c.style.animationDelay = (Math.random() * 0.4) + 's';
            c.style.animationDuration = (1.8 + Math.random() * 1.2) + 's';
            app.appendChild(c);
            (function (x) { setTimeout(function () { x.remove(); }, 3600); })(c);
        }
    }

    function finish_round() {
        busy = true;
        var chars = round.text.length;
        var ms = Math.max(500, Math.round(round.ms));
        var apm = Math.round(chars * 60000 / ms);
        var acc = round.first_ok / chars;
        var best_before = state.best_apm || 0;
        var recent_before = state.recent_apm || 0;
        var level_before = level;
        var minutes_before = state.today_minutes;
        var milestones_before = (state.milestones || []).slice();
        var exact_apm = chars * 60000 / ms;
        var target_before = pace_target();
        var errors_n = Object.keys(round.missed).length;
        api_call('/api/typing/round', {
            level: level, mode: round.mode, chars: chars, ms: ms, first_ok: round.first_ok,
            errors: round.errors, times: round.times, active_ms: take_active(),
        }, function (data) {
            busy = false;
            if (!data.success || !data.ok) return;
            state = data.state;
            level = state.level;
            var goal = D.goal || 30;
            var new_ms = (state.milestones || []).filter(function (m) { return milestones_before.indexOf(m) < 0; });
            // does the round count for the next keys (after the last key: always)
            var counts = level > level_before || state.good_in_a_row > 0 || !D.levels[level_before];
            show_result(apm, acc, best_before, recent_before, level > level_before, minutes_before < goal && state.today_minutes >= goal, new_ms, counts);
            render_check({ apm: exact_apm, acc: acc, target: target_before, errors: errors_n, allowed: allowed_errors(chars),
                at_end: !D.levels[level_before], level_up: level > level_before, good: level > level_before || state.good_in_a_row > 0 });
            render_head();
        });
    }

    function show_result(apm, acc, best_before, recent, level_up, goal_reached, new_milestones, counts) {
        show_only('ty_result');
        $id('ty_result_face').hidden = true;
        result_buttons('Nächste Runde', new_round);
        $id('ty_apm_label').textContent = 'Anschläge pro Minute';
        $id('ty_acc_label').textContent = 'gleich richtig';
        var n = stars(apm, acc, recent);
        // three stars only for a round that counts – no »Klasse!« above
        // »zählt noch nicht«
        if (counts === false) n = Math.min(n, 2);
        var sbox = $id('ty_stars');
        sbox.textContent = '';
        for (var i = 0; i < 3; i++) {
            var st = icon('star');
            if (i < n) st.classList.add('ty-star-on');
            sbox.appendChild(st);
        }
        $id('ty_result').dataset.stars = String(n);
        $id('ty_result_title').textContent = one_of(TITLES[n]);
        count_up($id('ty_apm'), apm);
        count_up($id('ty_acc'), Math.round(acc * 100), ' %');
        var praise = [];
        if (best_before > 0 && apm > best_before) praise.push('Neue Bestleistung!');
        else if (recent > 0 && apm > recent) praise.push((apm - recent) + ' Anschläge pro Minute schneller als dein Schnitt!');
        if (acc >= 0.99) praise.push('Fast ohne Fehler!');
        if ((round.best_combo || 0) >= 10) praise.push('Längste Serie: ' + round.best_combo + ' richtig in Folge.');
        if (goal_reached) praise.push('Tagesziel geschafft!');
        if (new_milestones && new_milestones.length) praise.push('Meilenstein geschafft: ' + new_milestones[new_milestones.length - 1] + ' Anschläge pro Minute!');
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
        if (level_up || goal_reached || (new_milestones && new_milestones.length)) confetti();
        render_keyboard();
    }


    // after a practice round: the two conditions of a good round, ticked or
    // not, and what it means for the next keys
    function render_check(c) {
        var box = $id('ty_check');
        box.textContent = '';
        box.hidden = false;
        var acc_ok = c.acc >= D.good_accuracy;
        var apm_ok = c.target > 0 && c.apm >= c.target;
        function row(ok, label, value, goal) {
            var r = el('div', 'ty-check-row' + (ok ? ' ty-check-ok' : ' ty-check-no'));
            var mark = el('span', 'ty-check-mark');
            mark.appendChild(icon(ok ? 'check' : 'x'));
            r.appendChild(mark);
            var t = el('span', 'ty-check-text');
            t.appendChild(el('b', null, label + ': '));
            t.appendChild(document.createTextNode(value));
            r.appendChild(t);
            r.appendChild(el('span', 'ty-check-goal', goal));
            box.appendChild(r);
        }
        row(acc_ok, 'Genau', c.errors + (c.errors === 1 ? ' Fehler' : ' Fehler'), 'erlaubt: ' + c.allowed);
        if (c.target > 0) row(apm_ok, 'Tempo', Math.floor(c.apm) + ' Anschläge pro Minute', 'Ziel: ' + c.target);
        var say = '';
        if (c.level_up) {
            say = '';
        } else if (c.at_end) {
            say = acc_ok && apm_ok ? 'Meilenstein geschafft!' : (acc_ok ? 'Bis zum nächsten Meilenstein fehlen noch ' + Math.ceil(c.target - c.apm) + ' Anschläge pro Minute.' : 'Für einen Meilenstein: höchstens ' + c.allowed + ' Fehler.');
        } else if (c.good) {
            var left = D.good_rounds - state.good_in_a_row;
            var keys = (D.levels[level] || []).map(function (k) { return k === SHIFT ? 'die Großbuchstaben' : k; }).join(' und ');
            say = 'Gute Runde! ' + (left === 1 ? 'Noch eine gute Runde' : 'Noch ' + left + ' gute Runden') + ' hintereinander, heute noch, dann kommen ' + keys + '.';
        } else {
            var why = !acc_ok && !apm_ok ? 'zu viele Fehler und noch etwas zu langsam' : (!acc_ok ? 'mehr als ' + c.allowed + ' Fehler' : 'noch ' + Math.ceil(c.target - c.apm) + ' Anschläge pro Minute zu langsam');
            say = 'Diese Runde zählt noch nicht: ' + why + '. Die Reihe fängt wieder bei 0 an – die nächste kann schon eine gute sein. ' +
                (!acc_ok ? 'Tipp: lieber etwas langsamer und dafür genau.' : 'Tipp: gleichmäßig weitertippen und vor der Fahne auf dem Balken bleiben.');
        }
        var v = el('p', 'ty-check-say' + (c.good ? ' ty-check-say-good' : ''), say);
        if (say) box.appendChild(v);
    }

    // ---------- the result of a test, a game, a dictation ----------
    var result_next = null, result_other = null;
    function result_buttons(next_label, on_next, other_label, on_other) {
        $id('ty_next_label').textContent = next_label;
        result_next = on_next;
        result_other = on_other || null;
        $id('bu_ty_other').hidden = !other_label;
        $id('bu_ty_other').textContent = other_label || '';
    }
    // o: {stars, title, a: [number, label, suffix], b: [...], praise: [], note,
    //     next: [label, fn], other: [label, fn], before (the state before), win}
    function show_custom(o) {
        show_only('ty_result');
        var face = $id('ty_result_face');
        face.textContent = '';
        face.hidden = !o.face;
        if (o.face) {
            face.appendChild(rival_art(o.face[0]));
            face.appendChild(el('span', 'ty-face-say', o.face[1]));
        }
        var sbox = $id('ty_stars');
        sbox.textContent = '';
        for (var i = 0; i < 3; i++) {
            var st = icon('star');
            if (i < o.stars) st.classList.add('ty-star-on');
            sbox.appendChild(st);
        }
        $id('ty_result').dataset.stars = String(o.stars);
        $id('ty_result_title').textContent = o.title;
        [['ty_apm', o.a], ['ty_acc', o.b]].forEach(function (x) {
            var b = $id(x[0]);
            if (typeof x[1][0] === 'number') count_up(b, x[1][0], x[1][2]); else b.textContent = x[1][0];
            $id(x[0] + '_label').textContent = x[1][1];
        });
        var praise = (o.praise || []).slice();
        var goal = D.goal || 30;
        var goal_reached = o.before && o.before.today_minutes < goal && state.today_minutes >= goal;
        if (goal_reached) praise.push('Tagesziel geschafft!');
        $id('ty_praise').textContent = praise.join(' ');
        $id('ty_practice').textContent = o.note || '';
        $id('ty_levelup').hidden = true;
        $id('ty_check').hidden = true;
        result_buttons(o.next[0], o.next[1], o.other && o.other[0], o.other && o.other[1]);
        if (o.stars === 3 || goal_reached) confetti();
        sound(o.win === false ? 'lose' : 'win');
        render_keyboard();
    }
    // a round stored (numbers only); done(state before, stored)
    function save(mode, chars, ms, first_ok, errors, times, done) {
        var before = state;
        if (chars < 1) { done(before, false); return; }
        busy = true;
        api_call('/api/typing/round', {
            level: level, mode: mode, chars: Math.min(2000, chars),
            ms: Math.max(500, Math.min(30 * 60000, Math.round(ms))),
            first_ok: Math.max(0, Math.min(first_ok, chars)), errors: errors, times: times,
            active_ms: take_active(),
        }, function (data) {
            busy = false;
            if (!data.success || !data.ok) { done(before, false); return; }
            state = data.state;
            level = state.level;
            render_head();
            done(before, true);
        });
    }
    function record_note(best, now, unit) {
        if (best > 0 && now > best) return 'Neuer Rekord! Vorher: ' + best + ' ' + unit + '.';
        if (best > 0) return 'Dein Rekord: ' + best + ' ' + unit + '.';
        return '';
    }
    // the curriculum's kind of text for the keys open (without introduction)
    function plain_text() {
        if (words_available().length >= 12) return sentences_available().length >= 3 && Math.random() < 0.5 ? sentences_text() : words_text();
        return letters_open().some(function (k) { return VOWELS.indexOf(k) >= 0; }) ? syllables_text() : practice_text();
    }

    // ---------- the panels before the test and dictation ----------
    var panel_start = null;
    function show_panel(o) {
        show_only('ty_panel');
        var ic = $id('ty_panel_icon');
        ic.textContent = '';
        ic.appendChild(icon(o.icon));
        $id('ty_panel_title').textContent = o.title;
        $id('ty_panel_text').textContent = o.text;
        $id('ty_panel_facts').textContent = o.facts || '';
        $id('ty_start_label').textContent = o.start;
        $id('bu_ty_start').disabled = !!o.disabled;
        panel_start = o.on_start;
        render_subjects();
        render_keyboard();
    }

    // ---------- the test: three minutes, always mixed words ----------
    function show_test_panel() {
        var t = state.tests || [];
        var facts;
        if (t.length) {
            var best = Math.max.apply(null, t.map(function (x) { return x.apm; }));
            facts = 'Dein letzter Test am ' + fmt_date(t[0].date) + ': ' + t[0].apm + ' Anschläge pro Minute, ' + Math.round(t[0].accuracy * 100) + ' % gleich richtig.' +
                (t.length > 1 ? ' Dein bester: ' + best + ' Anschläge pro Minute.' : '');
        } else {
            facts = 'Noch kein Test – der erste zeigt, wo du gerade stehst.';
        }
        show_panel({
            icon: 'clock', title: 'Tipptest: 3 Minuten',
            text: 'Schreib drei Minuten lang, so viel du schaffst – ruhig und genau, Fehler zählen mit. Die Zeit läuft ab der ersten Taste. Einmal in der Woche reicht: dann siehst du, wie du besser wirst.',
            facts: facts, start: 'Test starten', on_start: start_test,
        });
    }
    function test_text() {
        var keep = subject;
        subject = 'mixed';
        var parts = [], len = 0, guard = 0;
        while (len < 1600 && guard++ < 80) {
            var t = plain_text();
            parts.push(t);
            len += t.length + 1;
        }
        subject = keep;
        return parts.join(' ');
    }
    function start_test() {
        begin_round(test_text(), 'test', 'Tipptest', { scroll: true, on_start: test_clock, on_finish: finish_test });
        $id('ty_clock').hidden = false;
        render_clock(D.test_ms);
    }
    function render_clock(left) {
        var c = $id('ty_clock');
        var s = Math.max(0, Math.ceil(left / 1000));
        c.textContent = '';
        c.appendChild(icon('clock'));
        c.appendChild(document.createTextNode(Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2)));
        c.classList.toggle('ty-clock-end', s <= 10);
    }
    function test_clock() {
        round.t0 = performance.now();
        every(function () {
            if (!round || round.mode !== 'test') return;
            var left = D.test_ms - (performance.now() - round.t0);
            render_clock(left);
            if (left <= 0) finish_test();
        }, 250);
    }
    function finish_test() {
        var r = round;
        if (!r || r.done) return;
        r.done = true;
        timers.forEach(function (t) { clearInterval(t); });
        timers = [];
        var chars = r.pos;
        // the whole text typed before the time is up (hardly): its own time
        var ms = r.pos >= r.text.length ? Math.max(500, performance.now() - r.t0) : D.test_ms;
        var apm = chars ? Math.round(chars * 60000 / ms) : 0;
        var acc = chars ? r.first_ok / chars : 0;
        save('test', chars, ms, r.first_ok, r.errors, r.times, function (before) {
            var last = (before.tests || [])[0];
            var praise = [];
            if (last && apm > last.apm) praise.push((apm - last.apm) + ' Anschläge pro Minute mehr als beim letzten Test!');
            if (acc >= 0.97) praise.push('Sehr genau!');
            show_custom({
                stars: stars(apm, acc, last ? last.apm : 0), title: 'Test geschafft!',
                a: [apm, 'Anschläge pro Minute'], b: [Math.round(acc * 100), 'gleich richtig', ' %'],
                praise: praise, note: last ? 'Beim letzten Test am ' + fmt_date(last.date) + ': ' + last.apm + ' Anschläge pro Minute.' : 'Dein erster Test – der nächste zeigt, was du dazugelernt hast.',
                next: ['Weiter üben', function () { set_activity('practice'); }], before: before,
            });
        });
    }

    // ---------- the race: a text against a rival at her own speed of late ----------
    // the rival she picks sets how hard it is: slower than her, as fast,
    // faster – four drawn characters with a name and a few things to say
    var INK = 'stroke="#3b2f2a" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round"';
    var RIVALS = {
        snail: {
            name: 'Schnecke', the: 'die', den: 'die', dat: 'der', factor: 0.85, finger: 'l2',
            art: '<path d="M71 50 L67 32 M85 50 L89 32" stroke="#7cc46a" stroke-width="4.5" stroke-linecap="round"/>' +
                '<rect x="6" y="68" width="82" height="18" rx="9" fill="#9ad67f" ' + INK + '/>' +
                '<circle cx="78" cy="60" r="14" fill="#9ad67f" ' + INK + '/>' +
                '<circle cx="40" cy="52" r="26" fill="#f6a44c" ' + INK + '/>' +
                '<path d="M37 52 a3 3 0 1 1 6 0 a7 7 0 1 1 -14 0 a11 11 0 1 1 22 0 a15 15 0 1 1 -30 0" fill="none" stroke="#c8661d" stroke-width="3" stroke-linecap="round"/>' +
                '<circle cx="67" cy="30" r="6.5" fill="#fff" ' + INK + '/><circle cx="68.5" cy="30.5" r="3" fill="#3b2f2a"/>' +
                '<circle cx="89" cy="30" r="6.5" fill="#fff" ' + INK + '/><circle cx="90.5" cy="30.5" r="3" fill="#3b2f2a"/>' +
                '<path d="M73 64 Q79 69 85 64" fill="none" stroke="#3b2f2a" stroke-width="2.2" stroke-linecap="round"/>' +
                '<circle cx="87" cy="59" r="3.2" fill="#ff9fb0" opacity="0.85"/>',
            say: { start: 'Los geht\'s – ganz gemütlich!', ahead: 'Schneckentempo? Von wegen!', behind: 'Huch, du bist ja schnell!',
                lost: 'Du warst schneller als ich. Gut gemacht!', won: 'Langsam, aber gewonnen!' },
        },
        cat: {
            name: 'Katze', the: 'die', den: 'die', dat: 'der', factor: 1, finger: 'l1',
            art: '<path d="M20 44 L24 8 L46 28 Z" fill="#f5a24b" ' + INK + '/><path d="M80 44 L76 8 L54 28 Z" fill="#f5a24b" ' + INK + '/>' +
                '<path d="M26 34 L28 17 L39 28 Z M74 34 L72 17 L61 28 Z" fill="#ffb3c1"/>' +
                '<ellipse cx="50" cy="56" rx="35" ry="31" fill="#f5a24b" ' + INK + '/>' +
                '<path d="M50 28 V37 M41 30 L43 37 M59 30 L57 37" stroke="#c8701d" stroke-width="3.2" stroke-linecap="round"/>' +
                '<ellipse cx="50" cy="69" rx="15" ry="11" fill="#fff3e0"/>' +
                '<ellipse cx="37" cy="54" rx="5.5" ry="7.5" fill="#3b2f2a"/><circle cx="38.8" cy="51" r="2" fill="#fff"/>' +
                '<ellipse cx="63" cy="54" rx="5.5" ry="7.5" fill="#3b2f2a"/><circle cx="64.8" cy="51" r="2" fill="#fff"/>' +
                '<path d="M46.5 63.5 H53.5 L50 67.5 Z" fill="#ff7b93" stroke="#3b2f2a" stroke-width="1.5" stroke-linejoin="round"/>' +
                '<path d="M50 67.5 Q46.5 73 42.5 70 M50 67.5 Q53.5 73 57.5 70" fill="none" stroke="#3b2f2a" stroke-width="2" stroke-linecap="round"/>' +
                '<path d="M30 66 H13 M31 71 L15 76 M70 66 H87 M69 71 L85 76" stroke="#3b2f2a" stroke-width="1.6" stroke-linecap="round"/>' +
                '<circle cx="27" cy="61" r="4" fill="#ff9fb0" opacity="0.75"/><circle cx="73" cy="61" r="4" fill="#ff9fb0" opacity="0.75"/>',
            say: { start: 'Miau! Fang mich doch!', ahead: 'Hihi, ich bin vorne!', behind: 'Miau?! Warte auf mich!',
                lost: 'Schnurr … du warst schneller!', won: 'Miau! Diesmal war ich schneller.' },
        },
        fox: {
            name: 'Fuchs', the: 'der', den: 'den', dat: 'dem', factor: 1.1, finger: 'l3',
            art: '<path d="M18 46 L16 6 L44 30 Z" fill="#ee7a2e" ' + INK + '/><path d="M82 46 L84 6 L56 30 Z" fill="#ee7a2e" ' + INK + '/>' +
                '<path d="M21 36 L20 15 L35 29 Z M79 36 L80 15 L65 29 Z" fill="#5a3020"/>' +
                '<path d="M50 93 Q28 88 16 62 Q12 40 30 29 H70 Q88 40 84 62 Q72 88 50 93 Z" fill="#ee7a2e" ' + INK + '/>' +
                '<path d="M50 93 Q35 89 24 70 Q38 76 50 66 Q62 76 76 70 Q65 89 50 93 Z" fill="#fff" ' + INK + '/>' +
                '<ellipse cx="37" cy="53" rx="5" ry="6.5" fill="#3b2f2a"/><circle cx="38.6" cy="50.5" r="1.9" fill="#fff"/>' +
                '<ellipse cx="63" cy="53" rx="5" ry="6.5" fill="#3b2f2a"/><circle cx="64.6" cy="50.5" r="1.9" fill="#fff"/>' +
                '<path d="M30 44 L41 42 M70 44 L59 42" stroke="#3b2f2a" stroke-width="2.4" stroke-linecap="round"/>' +
                '<ellipse cx="50" cy="83" rx="5.5" ry="4.2" fill="#3b2f2a"/>' +
                '<circle cx="28" cy="63" r="3.6" fill="#ff9fb0" opacity="0.7"/><circle cx="72" cy="63" r="3.6" fill="#ff9fb0" opacity="0.7"/>',
            say: { start: 'Ich bin schlau UND schnell!', ahead: 'Na, kommst du hinterher?', behind: 'Nicht schlecht, gar nicht schlecht!',
                lost: 'Respekt! Revanche?', won: 'Fuchsschlau gewonnen!' },
        },
        rocket: {
            name: 'Rakete', the: 'die', den: 'die', dat: 'der', factor: 1.25, finger: 'l4',
            // drawn pointing right, turned to point up and to the right (taking off)
            art: '<g transform="rotate(-40 50 50)">' +
                '<g class="ty-c-flame"><path d="M26 39 C12 40 3 50 3 50 C3 50 12 60 26 61 Z" fill="#ff7a1a"/>' +
                '<path d="M26 44 C18 45 11 50 11 50 C11 50 18 55 26 56 Z" fill="#ffd23f"/></g>' +
                '<path d="M32 38 L22 20 L50 34 Z M32 62 L22 80 L50 66 Z" fill="#e5484d" ' + INK + '/>' +
                '<path d="M24 37 H62 Q86 37 97 50 Q86 63 62 63 H24 Q19 50 24 37 Z" fill="#eef2f8" ' + INK + '/>' +
                '<path d="M36 37.5 V62.5" stroke="#e5484d" stroke-width="5"/>' +
                '<circle cx="64" cy="50" r="10.5" fill="#7cc4ff" ' + INK + '/>' +
                '<path d="M58.5 46 A7 7 0 0 1 64 42.5" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" opacity="0.9"/>' +
                '</g>',
            say: { start: '3, 2, 1 … Start!', ahead: 'Wuuusch!', behind: 'Mehr Schub! Mehr Schub!',
                lost: 'Schneller als eine Rakete – wow!', won: 'Raketentempo! Nochmal?' },
        },
    };
    function rival_art(key) {
        var box = el('span', 'ty-char ty-char-' + key);
        box.innerHTML = '<svg viewBox="0 0 100 100" aria-hidden="true">' + RIVALS[key].art + '</svg>';
        return box;
    }
    var RIVAL_ORDER = ['snail', 'cat', 'fox', 'rocket'];
    var STORE_RIVAL = 'pv_typing_rival';
    var rival = 'cat';
    try { rival = localStorage.getItem(STORE_RIVAL) || 'cat'; } catch (e) {}
    if (!RIVALS[rival]) rival = 'cat';
    function base_apm() { return Math.round(state.recent_apm || state.target || 25); }
    function rival_apm(key) { return Math.max(10, Math.round(base_apm() * RIVALS[key].factor)); }
    function runner(id, p) {
        $id(id).style.left = 'calc((100% - 2rem) * ' + Math.max(0, Math.min(1, p)).toFixed(4) + ')';
    }
    function show_rivals() {
        stop_all();
        show_only('ty_rivals');
        Array.prototype.forEach.call(document.querySelectorAll('.ty-rival'), function (b) {
            var key = b.dataset.rival;
            b.classList.toggle('active', key === rival);
            var pic = b.querySelector('.ty-rival-icon');
            if (!pic.firstChild) pic.appendChild(rival_art(key));
            b.querySelector('.ty-rival-speed').textContent = rival_apm(key) + ' Anschläge pro Minute';
        });
        render_subjects();
        render_keyboard();
    }
    function start_race(key) {
        rival = RIVALS[key] ? key : rival;
        try { localStorage.setItem(STORE_RIVAL, rival); } catch (e) {}
        var r = RIVALS[rival];
        var apm = rival_apm(rival);
        begin_round(plain_text(), 'g_race', 'Wettrennen gegen ' + r.den + ' ' + r.name + ': ' + apm + ' Anschläge pro Minute',
            { ghost_apm: apm, rival: rival, on_start: start_ghost, on_finish: finish_race, leader: null, said_at: -1e9 });
        $id('ty_race').hidden = false;
        $id('ty_race').classList.remove('ty-racing');
        $id('ty_rival_name').textContent = r.name;
        var run = $id('ty_runner_rival');
        run.textContent = '';
        run.className = 'ty-runner ty-runner-rival';
        run.appendChild(rival_art(rival));
        $id('ty_bubble').hidden = true;
        runner('ty_runner_me', 0);
        runner('ty_runner_rival', 0);
        $id('ty_bubble').style.left = '3.2rem';
    }
    // the rival talks now and then: at the start, when it takes the lead,
    // when she overtakes it (not more than every six seconds, a moment each)
    function bubble(text) {
        var b = $id('ty_bubble');
        var p = round ? Math.max(0, round.ghost) / round.text.length : 0;
        b.textContent = text;
        b.hidden = false;
        b.classList.toggle('ty-bubble-left', p > 0.55);
        b.style.left = p > 0.55 ? 'auto' : 'calc((100% - 2.8rem) * ' + p.toFixed(4) + ' + 3.2rem)';
        b.style.right = p > 0.55 ? 'calc((100% - 2.8rem) * ' + (1 - p).toFixed(4) + ' + 3.2rem)' : 'auto';
        b.classList.remove('ty-bubble-in');
        void b.offsetWidth;
        b.classList.add('ty-bubble-in');
        clearTimeout(bubble.t);
        bubble.t = setTimeout(function () { b.hidden = true; }, 2600);
    }
    function start_ghost() {
        round.t0 = performance.now();
        $id('ty_race').classList.add('ty-racing');
        bubble(RIVALS[round.rival].say.start);
        round.said_at = round.t0;
        every(function () {
            if (!round || round.mode !== 'g_race') return;
            var now = performance.now();
            var g = Math.min(round.text.length, Math.floor((now - round.t0) * round.ghost_apm / 60000));
            if (g !== round.ghost) {
                var old = round.ghost;
                round.ghost = g;
                paint(old);
                paint(g);
            }
            runner('ty_runner_rival', g / round.text.length);
            var lead = g - round.pos;
            var leader = lead > 4 ? 'rival' : (lead < -4 ? 'her' : round.leader);
            if (leader !== round.leader) {
                if (round.leader !== null && now - round.said_at > 6000) {
                    bubble(RIVALS[round.rival].say[leader === 'rival' ? 'ahead' : 'behind']);
                    round.said_at = now;
                }
                round.leader = leader;
            }
        }, 100);
    }
    function finish_race() {
        var r = round;
        var who = RIVALS[r.rival];
        timers.forEach(function (t) { clearInterval(t); });
        timers = [];
        $id('ty_race').classList.remove('ty-racing');
        $id('ty_bubble').hidden = true;
        var her = performance.now() - r.t0;
        var other = r.text.length * 60000 / r.ghost_apm;
        var diff = (other - her) / 1000;
        var win = diff > 0;
        runner('ty_runner_rival', Math.min(1, her / other));
        var chars = r.text.length;
        var ms = Math.max(500, Math.round(r.ms));
        var apm = Math.round(chars * 60000 / ms);
        var acc = r.first_ok / chars;
        var harder = RIVAL_ORDER[RIVAL_ORDER.indexOf(r.rival) + 1];
        save('g_race', chars, ms, r.first_ok, r.errors, r.times, function (before) {
            var praise = [];
            if (win && harder) praise.push('Traust du dich an ' + RIVALS[harder].den + ' ' + RIVALS[harder].name + '?');
            show_custom({
                stars: win && acc >= D.good_accuracy ? 3 : (win || acc >= D.good_accuracy ? 2 : 1),
                title: win ? 'Gewonnen!' : (diff > -3 ? 'Knapp verloren!' : who.the.charAt(0).toUpperCase() + who.the.slice(1) + ' ' + who.name + ' war schneller'),
                face: [r.rival, win ? who.say.lost : who.say.won],
                a: [apm, 'Anschläge pro Minute'],
                b: [Math.abs(diff).toFixed(1).replace('.', ',') + ' s', (win ? 'vor ' : 'hinter ') + who.dat + ' ' + who.name],
                praise: praise,
                note: win ? '' : 'Mit wenig Fehlern bist du am schnellsten – nochmal?',
                next: ['Nochmal', function () { start_race(r.rival); }], other: ['Anderer Gegner', show_rivals],
                before: before, win: win,
            });
        });
    }

    // ---------- dictation: read aloud, the letters hidden until typed ----------
    // sentences from the subject (Latin: German ones, the browser can't read
    // Latin), single words while there are no sentences yet
    function dictation_items() {
        var keys = subject === 'mixed' ? ['de', 'gewi', 'en'] : (LANG[subject] ? [subject] : ['de']);
        var items = [];
        keys.forEach(function (k) {
            (TEXTS[k].sentences || []).forEach(function (t) { if (sentence_ok(t)) items.push({ text: t, lang: LANG[k], sentence: true }); });
        });
        if (items.length >= 3) return shuffle(items);
        var sw = LANG[subject] ? subject_words() : null;
        var lang = sw ? LANG[subject] : 'de-DE';
        var words = words_available(sw);
        if (words.length < 12) return [];
        return shuffle(words).map(function (w) { return { text: w, lang: lang, sentence: false }; });
    }
    function show_dictation_panel() {
        var items = dictation_items();
        var facts = '';
        if (!can_speak()) facts = 'Dieser Browser kann leider nicht vorlesen.';
        else if (!items.length) facts = 'Fürs Diktat fehlen noch Tasten – es geht los, sobald es genug Wörter gibt.';
        else if (!items[0].sentence) facts = 'Noch keine Sätze: erst einmal einzelne Wörter.';
        else if (subject === 'la') facts = 'Latein kann der Browser nicht vorlesen – das Diktat nimmt deutsche Sätze.';
        // no voice in this browser (Firefox on Linux often): say so; the
        // voices may also still be loading – then the panel comes again
        if (can_speak()) {
            var voices = [];
            try { voices = window.speechSynthesis.getVoices() || []; } catch (e) {}
            if (!voices.length) {
                facts += (facts ? ' ' : '') + 'Hinweis: Dieser Browser bietet gerade keine Stimme zum Vorlesen an. Wenn nichts zu hören ist, probier Safari, Chrome oder Edge.';
                try {
                    window.speechSynthesis.onvoiceschanged = function () {
                        window.speechSynthesis.onvoiceschanged = null;
                        if (activity === 'dictation' && !$id('ty_panel').hidden) show_dictation_panel();
                    };
                } catch (e) {}
            }
        }
        var d = state.dictations || {};
        if (d.rounds) facts += (facts ? ' ' : '') + 'Bisher ' + d.rounds + (d.rounds === 1 ? ' Diktat' : ' Diktate') + ', zuletzt ' + Math.round(d.accuracy * 100) + ' % gleich richtig.';
        show_panel({
            icon: 'headphones', title: 'Diktat',
            text: 'Der Tipptrainer liest dir vor – erst den ganzen Satz, dann in kurzen Stücken. Schreib, was du hörst. Die Satzzeichen stehen schon da; wenn du nicht weiterweißt, zeigt sich der Buchstabe nach zwei Versuchen. Mit Enter hörst du es nochmal.',
            facts: facts, start: 'Diktat starten', on_start: start_dictation, disabled: !can_speak() || !items.length,
        });
    }
    function start_dictation() {
        var items = dictation_items();
        if (!items.length) return;
        var chosen = [], len = 0;
        var limit = items[0].sentence ? 90 : 60;
        while (len < limit && items.length) {
            var it = items.shift();
            chosen.push(it);
            len += it.text.length + 1;
        }
        // the pieces read aloud: about three words, up to a comma
        var text = '', chunks = [];
        chosen.forEach(function (it) {
            var words = it.text.split(' ');
            var piece = [], first = true;
            words.forEach(function (w, i) {
                piece.push(w);
                if (piece.length >= 3 || /[,;:]$/.test(w) || i === words.length - 1) {
                    if (text.length) text += ' ';
                    var start = text.length;
                    text += piece.join(' ');
                    // a piece ends after the space behind it
                    chunks.push({ start: start, end: text.length + 1, say: piece.join(' '), lang: it.lang, sentence: first ? it.text : null });
                    first = false;
                    piece = [];
                }
            });
        });
        begin_round(text, 'dictation', 'Diktat', { hide: true, chunks: chunks, chunk: null, on_move: dictation_move, on_finish: finish_dictation });
        // punctuation and digits stand there from the start
        for (var i = 0; i < text.length; i++) {
            var c = text[i];
            if (c !== ' ' && c.toLowerCase() === c.toUpperCase()) round.shown[i] = true;
            paint(i);
        }
        $id('bu_ty_say').hidden = false;
        render_hint();
        render_keyboard();
        dictation_move();
    }
    // a new piece reached: read it (a new sentence: the whole one first)
    function dictation_move() {
        var c = round.chunks.filter(function (x) { return round.pos >= x.start && round.pos < x.end; })[0];
        if (!c || c === round.chunk) return;
        round.chunk = c;
        say(c.sentence && c.sentence !== c.say ? [c.sentence, c.say] : [c.say], c.lang);
    }
    function say_again() {
        if (round && round.chunk) say([round.chunk.say], round.chunk.lang);
    }
    function finish_dictation() {
        var r = round;
        var chars = r.text.length;
        var acc = r.first_ok / chars;
        var words = r.text.split(' ').length;
        save('dictation', chars, Math.max(500, Math.round(r.ms)), r.first_ok, r.errors, r.times, function (before) {
            show_custom({
                stars: acc >= 0.97 ? 3 : (acc >= 0.88 ? 2 : 1),
                title: acc >= 0.97 ? 'Super zugehört!' : (acc >= 0.88 ? 'Gut gemacht!' : 'Geschafft!'),
                a: [Math.round(acc * 100), 'gleich richtig', ' %'], b: [words, words === 1 ? 'Wort' : 'Wörter'],
                praise: acc >= 0.99 ? ['Fast ohne Fehler!'] : [],
                next: ['Nächstes Diktat', start_dictation], other: ['Weiter üben', function () { set_activity('practice'); }],
                before: before,
            });
        });
    }

    // ---------- the games ----------
    function show_games() {
        show_only('ty_games');
        var g = state.games || {};
        var best = function (id, text) { $id(id).textContent = text; };
        best('ty_best_g_keys', g.g_keys && g.g_keys.rounds ? 'Rekord: ' + g.g_keys.best_chars + ' Tasten' : '');
        best('ty_best_g_rain', g.g_rain && g.g_rain.rounds ? 'Rekord: ' + g.g_rain.best_chars + ' Buchstaben' : '');
        best('ty_best_g_race', g.g_race && g.g_race.rounds ? 'Bestes Rennen: ' + g.g_race.best_apm + ' Anschläge/Min.' : '');
        render_subjects();
        render_keyboard();
    }
    function begin_play(p, title) {
        stop_all();
        play = p;
        $id('ty_app').classList.add('ty-playing');
        p.errors = {};
        p.times = {};
        show_only('ty_play');
        $id('ty_play_title').textContent = title;
        $id('ty_field').textContent = '';
        render_subjects();
    }
    function plus(text, x, y) {
        if (reduced_motion()) return;
        var e = el('span', 'ty-plus', text);
        e.style.left = x + 'px';
        e.style.top = y + 'px';
        $id('ty_field').appendChild(e);
        setTimeout(function () { e.remove(); }, 800);
    }
    function shake(e) {
        e.classList.remove('ty-shake');
        void e.offsetWidth;
        e.classList.add('ty-shake');
    }
    function count_time(p, key, now) {
        var dt = Math.min(PAUSE_CAP_MS, now - p.last);
        p.last = now;
        var t = (p.times[key] = p.times[key] || [0, 0]);
        t[0] += Math.round(dt);
        t[1] += 1;
    }

    // Tastenjagd: a key lights up – hit it; as many as you can in 60 seconds
    var KEYS_MS = 60000;
    function start_keys() {
        begin_play({ mode: 'g_keys', target: null, hits: 0, first_ok: 0, missed: false, combo: 0, best_combo: 0, started: false,
            hint: 'Drück die Taste, die leuchtet. Die Zeit läuft ab der ersten Taste.',
            next: function () { return play.target; }, typed: keys_typed }, 'Tastenjagd');
        var t = el('div', 'ty-target-key');
        t.id = 'ty_target_key';
        $id('ty_field').appendChild(t);
        $id('ty_play_score').textContent = '0';
        keys_side(KEYS_MS);
        keys_next();
    }
    function keys_side(left) {
        var side = $id('ty_play_side');
        side.textContent = '';
        side.appendChild(icon('clock'));
        var s = Math.max(0, Math.ceil(left / 1000));
        side.appendChild(document.createTextNode(Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2)));
        side.classList.toggle('ty-clock-end', s <= 10);
    }
    function keys_next() {
        var w = weights();
        delete w[play.target && play.target.toLowerCase()];
        delete w[' '];
        var k = pick(w);
        if (capitals_open() && /[a-zäöü]/.test(k) && Math.random() < 0.2) k = k.toUpperCase();
        play.target = k;
        play.missed = false;
        var t = $id('ty_target_key');
        t.className = 'ty-target-key ty-f-' + (FINGER[key_of(k).key] || 't');
        t.dataset.char = k;
        t.textContent = cap_label(k);
        if (key_of(k).shift) {
            var sh = el('span', 'ty-target-shift');
            sh.appendChild(icon('arrow-up'));
            t.insertBefore(sh, t.firstChild);
        }
        if (!reduced_motion()) { void t.offsetWidth; t.classList.add('ty-target-in'); }
        render_hint();
        render_keyboard();
    }
    function keys_typed(ch) {
        var p = play;
        var now = performance.now();
        if (!p.started) {
            p.started = true;
            p.t0 = now;
            p.last = now;
            every(function () {
                if (play !== p) return;
                var left = KEYS_MS - (performance.now() - p.t0);
                keys_side(left);
                if (left <= 0) keys_end();
            }, 200);
        }
        if (ch === p.target) {
            count_time(p, p.target, now);
            p.hits += 1;
            if (!p.missed) {
                p.first_ok += 1;
                p.combo += 1;
                p.best_combo = Math.max(p.best_combo, p.combo);
            }
            press(ch);
            sound(p.combo > 0 && p.combo % 10 === 0 ? 'word' : 'key');
            $id('ty_play_score').textContent = String(p.hits);
            var t = $id('ty_target_key');
            plus(p.combo >= 10 && p.combo % 10 === 0 ? p.combo + ' in Folge!' : '+1', t.offsetLeft + t.offsetWidth * 0.8, t.offsetTop);
            keys_next();
        } else {
            if (!p.missed) p.errors[p.target] = (p.errors[p.target] || 0) + 1;
            p.missed = true;
            p.combo = 0;
            sound('error');
            shake($id('ty_target_key'));
        }
    }
    function keys_end() {
        var p = play;
        stop_all();
        var acc = p.hits ? p.first_ok / p.hits : 0;
        save('g_keys', p.hits, KEYS_MS, p.first_ok, p.errors, p.times, function (before) {
            var best = ((before.games || {}).g_keys || {}).best_chars || 0;
            show_custom({
                stars: best === 0 ? (acc >= 0.9 ? 3 : 2) : (p.hits > best ? 3 : (p.hits >= best * 0.8 ? 2 : 1)),
                title: best > 0 && p.hits > best ? 'Neuer Rekord!' : one_of(['Stark gejagt!', 'Zeit um!', 'Gut getroffen!']),
                a: [p.hits, 'Tasten in 60 Sekunden'], b: [Math.round(acc * 100), 'gleich richtig', ' %'],
                praise: p.best_combo >= 10 ? ['Längste Serie: ' + p.best_combo + ' in Folge.'] : [],
                note: record_note(best, p.hits, 'Tasten'),
                next: ['Nochmal', start_keys], other: ['Andere Spiele', function () { set_activity('games'); }],
                before: before,
            });
        });
    }

    // Wörterregen: words fall – type them away before they land; three lives
    function rain_words() {
        var list = words_available(subject_words());
        if (list.length >= 8) return list;
        // too few words yet: the drills' groups (fjf, jkj …)
        var vowel = letters_open().some(function (k) { return VOWELS.indexOf(k) >= 0; });
        var groups = (vowel ? syllables_text() : practice_text()).split(' ').filter(function (g) { return g.length > 1; });
        return list.concat(groups);
    }
    function start_rain() {
        var now = performance.now();
        begin_play({ mode: 'g_rain', words: rain_words(), drops: [], target: null, lives: 3, caught: 0, letters: 0, err: 0,
            t0: now, last: now, spawn_in: 400, ft: 0, started: true,
            hint: 'Tipp die Wörter, bevor sie unten ankommen.',
            next: function () { var t = play.target; return t ? t.word[t.done] : undefined; }, typed: rain_typed }, 'Wörterregen');
        $id('ty_field').appendChild(el('div', 'ty-ground'));
        $id('ty_play_score').textContent = '0';
        rain_lives();
        render_hint();
        render_keyboard();
        play.raf = requestAnimationFrame(rain_frame);
    }
    function rain_lives() {
        var side = $id('ty_play_side');
        side.textContent = '';
        side.classList.remove('ty-clock-end');
        for (var i = 0; i < 3; i++) {
            var h = icon('heart');
            h.classList.add('ty-life');
            if (i >= play.lives) h.classList.add('ty-lost');
            side.appendChild(h);
        }
    }
    function rain_spawn() {
        var p = play;
        var field = $id('ty_field');
        var falling = p.drops.map(function (d) { return d.word; });
        var choices = p.words.filter(function (w) { return falling.indexOf(w) < 0; });
        if (!choices.length) return;
        var word = choices[Math.floor(Math.random() * choices.length)];
        var e = el('span', 'ty-drop');
        e.appendChild(el('span', 'ty-drop-done', ''));
        e.appendChild(el('span', null, word));
        field.appendChild(e);
        var W = field.clientWidth, w = e.offsetWidth;
        // where there is room: away from the words near the top
        var best_x = 0, best_d = -1;
        for (var i = 0; i < 8; i++) {
            var x = Math.random() * Math.max(1, W - w);
            var d = p.drops.filter(function (o) { return o.y < o.h * 3; }).reduce(function (m, o) { return Math.min(m, Math.abs(o.x - x)); }, W);
            if (d > best_d) { best_d = d; best_x = x; }
        }
        var drop = { word: word, done: 0, el: e, x: best_x, y: -e.offsetHeight, h: e.offsetHeight };
        e.style.left = best_x + 'px';
        e.style.top = drop.y + 'px';
        p.drops.push(drop);
    }
    function rain_frame(t) {
        var p = play;
        if (!p || p.mode !== 'g_rain' || p.over) return;
        var dt = p.ft ? Math.min(100, t - p.ft) : 16;
        p.ft = t;
        var H = $id('ty_field').clientHeight;
        // faster with every word caught
        var fall_ms = Math.max(4500, 11000 - p.caught * 250);
        var every_ms = Math.max(1300, 3200 - p.caught * 80);
        p.spawn_in -= dt;
        if (p.spawn_in <= 0 && p.drops.length < 6) {
            rain_spawn();
            p.spawn_in = every_ms;
        }
        p.drops.slice().forEach(function (d) {
            if (p.over) return;
            d.y += dt / fall_ms * H;
            d.el.style.top = d.y + 'px';
            if (d.y + d.h >= H - 4) rain_lost(d);
        });
        if (play === p && !p.over) p.raf = requestAnimationFrame(rain_frame);
    }
    function rain_drop_render(d) {
        d.el.firstChild.textContent = d.word.slice(0, d.done);
        d.el.lastChild.textContent = d.word.slice(d.done);
    }
    function rain_typed(ch) {
        var p = play;
        var now = performance.now();
        if (!p.target) {
            var cands = p.drops.filter(function (d) { return d.word[0] === ch; }).sort(function (a, b) { return b.y - a.y; });
            if (!cands.length) {
                p.err += 1;
                sound('error');
                shake($id('ty_field'));
                return;
            }
            p.target = cands[0];
            p.target.el.classList.add('ty-drop-target');
        }
        var d = p.target;
        var expected = d.word[d.done];
        if (ch === expected) {
            count_time(p, expected, now);
            d.done += 1;
            p.letters += 1;
            press(ch);
            rain_drop_render(d);
            if (d.done >= d.word.length) rain_caught(d); else sound('key');
        } else {
            p.errors[expected] = (p.errors[expected] || 0) + 1;
            p.err += 1;
            sound('error');
            shake(d.el);
        }
        render_hint();
        render_keyboard();
    }
    function rain_remove(d, cls) {
        play.drops.splice(play.drops.indexOf(d), 1);
        if (play.target === d) play.target = null;
        d.el.classList.add(cls);
        setTimeout(function () { d.el.remove(); }, 500);
    }
    function rain_caught(d) {
        var p = play;
        rain_remove(d, 'ty-drop-pop');
        p.caught += 1;
        $id('ty_play_score').textContent = String(p.caught);
        plus('+' + d.word.length, d.x + d.el.offsetWidth / 2, d.y);
        sound('word');
    }
    function rain_lost(d) {
        var p = play;
        rain_remove(d, 'ty-drop-lost');
        p.lives -= 1;
        rain_lives();
        sound('lose');
        if (p.lives <= 0) rain_end();
        else render_keyboard();
    }
    function rain_end() {
        var p = play;
        var ms = performance.now() - p.t0;
        stop_all();
        save('g_rain', p.letters, ms, p.letters - p.err, p.errors, p.times, function (before) {
            var best = ((before.games || {}).g_rain || {}).best_chars || 0;
            show_custom({
                stars: best === 0 ? (p.caught >= 5 ? 3 : 2) : (p.letters > best ? 3 : (p.letters >= best * 0.7 ? 2 : 1)),
                title: best > 0 && p.letters > best ? 'Neuer Rekord!' : one_of(['Gut gefangen!', 'Der Regen ist vorbei!', 'Stark!']),
                a: [p.caught, p.caught === 1 ? 'Wort gefangen' : 'Wörter gefangen'], b: [p.letters, 'Buchstaben'],
                note: record_note(best, p.letters, 'Buchstaben'),
                next: ['Nochmal', start_rain], other: ['Andere Spiele', function () { set_activity('games'); }],
                before: before,
            });
        });
    }

    // ---------- switching: practice, games, test, dictation ----------
    function set_activity(a) {
        stop_all();
        activity = a;
        Array.prototype.forEach.call(document.querySelectorAll('.ty-mode'), function (b) {
            var on = b.dataset.activity === a;
            b.classList.toggle('active', on);
            b.setAttribute('aria-checked', on ? 'true' : 'false');
        });
        if (a === 'practice') new_round();
        else if (a === 'games') show_games();
        else if (a === 'test') show_test_panel();
        else show_dictation_panel();
    }

    // ---------- the head: today, days in a row, best, the way to the next keys ----------
    function render_head() {
        render_goal();
        stat('ty_streak', 'flame', state.streak > 1 ? String(state.streak) : '', 'Tage in Folge');
        stat('ty_best', 'trophy', state.best_apm > 0 ? String(state.best_apm) : '', 'Rekord pro Min.');
        var total = 0, open = 0;
        D.levels.forEach(function (pair, i) { total += pair.length; if (i < level) open += pair.length; });
        $id('ty_keys_label').textContent = open + ' von ' + total + ' Tasten';
        // the stage she is in
        var stage = (D.stages || []).filter(function (st) { return level >= st[1] && level <= st[2]; })[0];
        $id('ty_stage_chip').textContent = stage ? stage[0] + ', Stufe ' + level + ' von ' + D.levels.length : '';
        if (level >= D.levels.length && (state.rounds_on_level || 0) > 0) $id('ty_stage_chip').textContent = D.fluent_stage;
        // every step a segment: done, now, to come; a gap between the stages
        var steps = $id('ty_steps');
        steps.textContent = '';
        var firsts = (D.stages || []).map(function (st) { return st[1]; });
        D.levels.forEach(function (pair, i) {
            var lv = i + 1;
            var seg = el('span', 'ty-seg' + (lv < level ? ' ty-seg-done' : (lv === level ? ' ty-seg-now' : '')) + (lv > 1 && firsts.indexOf(lv) >= 0 ? ' ty-seg-stage' : ''));
            seg.title = 'Stufe ' + lv + ': ' + pair.map(function (k) { return k === SHIFT ? 'Großbuchstaben' : k; }).join(' ');
            steps.appendChild(seg);
        });
        // after the last key: the speed milestones
        var reached = state.milestones || [];
        var at_end = level >= D.levels.length;
        var next_ms = (D.milestones || []).filter(function (m) { return reached.indexOf(m) < 0; })[0];
        (D.milestones || []).forEach(function (m, i) {
            var done = reached.indexOf(m) >= 0;
            var seg = el('span', 'ty-seg' + (done ? ' ty-seg-done' : (at_end && m === next_ms ? ' ty-seg-now' : '')) + (i === 0 ? ' ty-seg-stage' : ''));
            seg.title = D.fluent_stage + ': ' + m + ' Anschläge pro Minute';
            steps.appendChild(seg);
        });
        steps.setAttribute('aria-valuemax', String(D.levels.length));
        steps.setAttribute('aria-valuenow', String(level));
        // the next keys as small keycaps, and what it takes
        var next_pair = D.levels[level];
        var nx = $id('ty_target_label');
        nx.textContent = '';
        if (next_pair) {
            nx.appendChild(document.createTextNode('Als Nächstes'));
            next_pair.forEach(function (k) {
                var cap = el('span', 'ty-mini-key ty-f-' + (k === SHIFT ? 'l4' : (FINGER[k] || (SHIFTED[k] ? FINGER[SHIFTED[k]] : 't'))));
                if (k === SHIFT) cap.appendChild(icon('arrow-up')); else cap.textContent = cap_label(k);
                nx.appendChild(cap);
            });
            nx.appendChild(document.createTextNode('ab ' + state.target + ' Anschlägen/Min.'));
        } else {
            nx.textContent = next_ms ? 'Alle Tasten frei! Nächstes Ziel: ' + next_ms + ' Anschläge/Min.' : 'Alle Tasten und alle Ziele geschafft!';
        }
        var dots = $id('ty_dots');
        dots.textContent = '';
        if (next_pair) {
            for (var i = 0; i < D.good_rounds; i++) dots.appendChild(el('span', 'ty-dot' + (i < state.good_in_a_row ? ' ty-dot-on' : '')));
            dots.appendChild(el('span', null, 'heute ' + state.good_in_a_row + ' von ' + D.good_rounds + ' guten Runden hintereinander'));
        }
    }

    // today against the daily goal (set by the teacher) as a ring; the goal
    // is no limit: past it, the minutes go on counting
    function render_goal() {
        var box = $id('ty_goal');
        var goal = D.goal || 30;
        var today = state.today_minutes + pending_active() / 60000;
        var minutes = Math.floor(today);
        var done = today >= goal;
        box.textContent = '';
        box.classList.toggle('ty-goal-done', done);
        var ring = el('span', 'ty-ring');
        var NS = 'http://www.w3.org/2000/svg';
        var svg = document.createElementNS(NS, 'svg');
        svg.setAttribute('viewBox', '0 0 40 40');
        svg.setAttribute('aria-hidden', 'true');
        var circ = 2 * Math.PI * 16;
        ['ty-ring-track', 'ty-ring-fill'].forEach(function (cls) {
            var c = document.createElementNS(NS, 'circle');
            c.setAttribute('cx', '20'); c.setAttribute('cy', '20'); c.setAttribute('r', '16');
            c.setAttribute('class', cls);
            if (cls === 'ty-ring-fill') {
                c.setAttribute('stroke-dasharray', String(circ));
                c.setAttribute('stroke-dashoffset', String(circ * (1 - Math.min(1, today / goal))));
            }
            svg.appendChild(c);
        });
        ring.appendChild(svg);
        ring.appendChild(icon(done ? 'trophy' : 'keyboard'));
        box.appendChild(ring);
        var t = el('span', 'ty-stat-text');
        t.appendChild(el('b', null, done ? minutes + ' Min.' : minutes + '/' + goal + ' Min.'));
        t.appendChild(el('span', null, done ? 'Tagesziel geschafft!' : 'heute geübt'));
        box.appendChild(t);
        box.title = done ? 'Tagesziel geschafft, heute ' + minutes + ' Min.' : 'Heute ' + minutes + ' von ' + goal + ' Min.';
    }

    function stat(id, name, number, label) {
        var e = $id(id);
        e.textContent = '';
        e.hidden = !number;
        if (!number) return;
        e.appendChild(icon(name));
        var t = el('span', 'ty-stat-text');
        t.appendChild(el('b', null, number));
        t.appendChild(el('span', null, label));
        e.appendChild(t);
    }

    // ---------- keys ----------
    document.addEventListener('keydown', function (e) {
        if (e.metaKey || e.ctrlKey || e.altKey) return;
        if (way_open()) {
            if (e.key === 'Escape') { e.preventDefault(); close_way(); }
            return;
        }
        if (settings_open()) {
            if (e.key === 'Escape') { e.preventDefault(); close_settings(); }
            return;
        }
        // after a round: only a tap on »Nächste Runde« goes on (space is part
        // of the exercise – a key typed on must not skip the result)
        if (!$id('ty_result').hidden) {
            e.preventDefault();
            return;
        }
        // the list of games and the panels: nothing to type
        if (!play && $id('ty_card').hidden) return;
        if (e.key === 'Backspace') {
            e.preventDefault();
            if (!play) backspace();
            return;
        }
        if (e.key === 'Enter' && !play && round && round.mode === 'dictation') {
            e.preventDefault();
            say_again();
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
        if (play) { if (!busy && !play.over) play.typed(ch); }
        else typed(ch);
    });
    $id('bu_ty_next').addEventListener('click', function (e) {
        e.currentTarget.blur();
        if (!busy) (result_next || new_round)();
    });
    $id('bu_ty_other').addEventListener('click', function (e) {
        e.currentTarget.blur();
        if (!busy && result_other) result_other();
    });
    $id('bu_ty_start').addEventListener('click', function (e) {
        e.currentTarget.blur();
        if (panel_start) panel_start();
    });
    $id('bu_ty_say').addEventListener('click', function (e) {
        e.currentTarget.blur();
        say_again();
    });
    Array.prototype.forEach.call(document.querySelectorAll('.ty-mode'), function (b) {
        b.addEventListener('click', function (e) {
            e.currentTarget.blur();
            set_activity(e.currentTarget.dataset.activity);
        });
    });
    Array.prototype.forEach.call(document.querySelectorAll('.ty-rival'), function (b) {
        b.addEventListener('click', function (e) {
            e.currentTarget.blur();
            start_race(e.currentTarget.dataset.rival);
        });
    });
    Array.prototype.forEach.call(document.querySelectorAll('.ty-game'), function (b) {
        b.addEventListener('click', function (e) {
            e.currentTarget.blur();
            ({ g_keys: start_keys, g_rain: start_rain, g_race: show_rivals })[e.currentTarget.dataset.game]();
        });
    });

    // ---------- settings: a small panel below its button (phones: a sheet) ----------
    function settings_open() { return !$id('ty_settings').hidden; }
    function open_settings() {
        var box = $id('ty_settings');
        box.hidden = false;
        if (!(window.matchMedia && window.matchMedia('(max-width: 600px)').matches)) {
            var r = $id('bu_ty_settings').getBoundingClientRect();
            box.style.top = (r.bottom + 8) + 'px';
            box.style.right = Math.max(8, window.innerWidth - r.right) + 'px';
        }
        $id('ti_ty_keyboard').focus();
    }
    function close_settings() {
        $id('ty_settings').hidden = true;
        if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
    }
    // admins: their own step, to try the later ones
    if (D.admin) {
        var sel = $id('ti_ty_admin_level');
        D.levels.forEach(function (keys, i) {
            var o = el('option', null, (i + 1) + ': ' + keys.map(function (k) { return k === SHIFT ? 'Großbuchstaben' : k; }).join(' '));
            o.value = String(i + 1);
            if (i + 1 === level) o.selected = true;
            sel.appendChild(o);
        });
        $id('ty_admin_level').hidden = false;
        sel.addEventListener('change', function (e) {
            api_call('/api/typing/set_own_level', { level: parseInt(e.currentTarget.value, 10) }, function (data) {
                if (data.success) location.reload();
            });
        });
    }
    $id('bu_ty_settings').addEventListener('click', function (e) {
        e.stopPropagation();
        if (settings_open()) close_settings(); else open_settings();
    });
    document.addEventListener('click', function (e) {
        if (settings_open() && !$id('ty_settings').contains(e.target) && !$id('bu_ty_settings').contains(e.target)) close_settings();
    });
    Object.keys(settings).forEach(function (k) {
        $id('ti_ty_' + k).addEventListener('change', function (e) {
            settings[k] = e.currentTarget.checked;
            save_settings();
            apply_settings();
            if (k === 'backspace' && !settings.backspace && round) {
                round.wrong = [];
                render_wrong();
            }
            if (k === 'sound' && settings.sound) sound('word');
            fit_soon();
            if (round || play) render_hint();
            render_keyboard();
        });
    });
    Array.prototype.forEach.call(document.querySelectorAll('.ty-subject'), function (b) {
        b.addEventListener('click', function (e) {
            subject = e.currentTarget.dataset.subject;
            try { localStorage.setItem(STORE_SUBJECT, subject); } catch (err) {}
            // the keys go to the trainer, not to the button
            e.currentTarget.blur();
            // a round from the new subject right away (also when it has begun:
            // the choice is meant now)
            if (activity === 'practice' && round && !$id('ty_card').hidden && ['words', 'text', 'para', 'review'].indexOf(round.mode) >= 0) new_round();
            else if (activity === 'dictation' && !$id('ty_panel').hidden) show_dictation_panel();
            else render_subjects();
        });
    });

    // ---------- the way: all steps, where she is, how it went ----------
    function render_way() {
        var box = $id('ty_way_list');
        box.textContent = '';
        var stats = state.levels || {};
        (D.stages || []).forEach(function (stage) {
            box.appendChild(el('h4', null, stage[0]));
            for (var lv = stage[1]; lv <= stage[2]; lv++) {
                var status = lv < level ? 'done' : (lv === level ? 'now' : 'later');
                var row = el('div', 'ty-step ty-step-' + status);
                row.dataset.level = String(lv);
                var mark = el('span', 'ty-step-mark');
                if (status === 'done') mark.appendChild(icon('check')); else mark.textContent = String(lv);
                row.appendChild(mark);
                var body = el('div', 'ty-step-body');
                var keys = el('div', 'ty-step-keys');
                D.levels[lv - 1].forEach(function (k) {
                    var cap = el('span', 'ty-mini-key ty-f-' + (k === SHIFT ? 'l4' : (FINGER[k] || (SHIFTED[k] ? FINGER[SHIFTED[k]] : 't'))));
                    if (k === SHIFT) { cap.appendChild(icon('arrow-up')); cap.appendChild(document.createTextNode(' Großbuchstaben')); }
                    else cap.textContent = cap_label(k);
                    keys.appendChild(cap);
                });
                body.appendChild(keys);
                var st = stats[String(lv)];
                var text = '';
                if (status === 'now') {
                    text = 'Hier bist du: heute ' + state.good_in_a_row + ' von ' + D.good_rounds + ' guten Runden hintereinander – ab ' + (D.targets[lv - 1]) + ' Anschlägen pro Minute und wenig Fehlern';
                } else if (status === 'later') {
                    text = 'kommt noch';
                }
                if (st) {
                    var facts = st.rounds + (st.rounds === 1 ? ' Runde' : ' Runden') + ', beste ' + st.best_apm + ' Anschläge/Min., ' + Math.round(st.accuracy * 100) + ' % gleich richtig';
                    text = text ? text + '. ' + facts : facts;
                }
                if (text) body.appendChild(el('div', 'ty-step-text', text));
                row.appendChild(body);
                box.appendChild(row);
            }
        });
        // after the last key: writing fluently, milestones of speed
        box.appendChild(el('h4', null, D.fluent_stage));
        var reached = state.milestones || [];
        var at_end = level >= D.levels.length;
        var next_ms = (D.milestones || []).filter(function (m) { return reached.indexOf(m) < 0; })[0];
        (D.milestones || []).forEach(function (m) {
            var status = reached.indexOf(m) >= 0 ? 'done' : (at_end && m === next_ms ? 'now' : 'later');
            var row = el('div', 'ty-step ty-step-' + status);
            row.dataset.milestone = String(m);
            var mark = el('span', 'ty-step-mark');
            mark.appendChild(icon(status === 'done' ? 'check' : 'trophy'));
            row.appendChild(mark);
            var body = el('div', 'ty-step-body');
            body.appendChild(el('div', 'ty-step-title', m + ' Anschläge pro Minute'));
            body.appendChild(el('div', 'ty-step-text', status === 'done' ? 'geschafft' :
                (status === 'now' ? 'Hier bist du: Texte schreiben, mit wenig Fehlern so schnell' : 'kommt nach allen Tasten')));
            row.appendChild(body);
            box.appendChild(row);
        });
    }
    function way_open() { return $id('ty_app').classList.contains('ty-way-open'); }
    // a drawer from the right: shown, then slid in (and the other way round)
    function open_way() {
        render_way();
        $id('ty_way').hidden = false;
        $id('ty_way_veil').hidden = false;
        void $id('ty_way').offsetWidth;
        $id('ty_app').classList.add('ty-way-open');
        var now = $id('ty_way_list').querySelector('.ty-step-now');
        if (now) now.scrollIntoView({ block: 'center' });
        $id('bu_ty_way_close').focus();
    }
    function close_way() {
        $id('ty_app').classList.remove('ty-way-open');
        $id('bu_ty_way').blur();
        setTimeout(function () {
            if (way_open()) return;
            $id('ty_way').hidden = true;
            $id('ty_way_veil').hidden = true;
        }, reduced_motion() ? 0 : 300);
    }
    $id('ty_way_veil').addEventListener('click', close_way);
    $id('bu_ty_way').addEventListener('click', open_way);
    $id('bu_ty_way_close').addEventListener('click', close_way);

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
        var label = in_fullscreen() ? 'Vollbild beenden' : 'Vollbild';
        fs_button.title = label;
        fs_button.setAttribute('aria-label', label);
    }
    // the iPad: Safari leaves full screen when keys are typed – the trainer as
    // an app on the home screen instead (typing.webmanifest), there it has no bars
    var ios = /iPad|iPhone|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    var standalone = navigator.standalone === true || !!(window.matchMedia && window.matchMedia('(display-mode: standalone)').matches);
    function home_screen_hint() {
        dashboardAlert('Tippe in Safari auf das Teilen-Symbol und dann auf »Zum Home-Bildschirm«. ' +
            'Dort erscheint der Tipptrainer als eigenes Symbol: Wenn du ihn darüber öffnest, ist er ganz ohne Safari-Leisten zu sehen. ' +
            'Beim ersten Mal meldest du dich dort einmal an.', 'Vollbild auf dem iPad');
    }
    if (standalone) {
        fs_button.hidden = true;
    } else if (ios || !(root.requestFullscreen || root.webkitRequestFullscreen)) {
        fs_button.addEventListener('click', function () {
            fs_button.blur();
            home_screen_hint();
        });
        fullscreen_label();
    } else {
        fs_button.addEventListener('click', function () {
            if (in_fullscreen()) {
                (document.exitFullscreen || document.webkitExitFullscreen).call(document);
            } else {
                var r = (root.requestFullscreen || root.webkitRequestFullscreen).call(root);
                if (r && r.catch) r.catch(home_screen_hint);
            }
            fs_button.blur();
        });
        ['fullscreenchange', 'webkitfullscreenchange'].forEach(function (t) { document.addEventListener(t, fullscreen_label); });
        fullscreen_label();
    }

    apply_settings();
    build_keyboard();
    render_head();
    set_activity('practice');
    // the time today goes on counting between the rounds
    setInterval(render_goal, 15000);
})();
