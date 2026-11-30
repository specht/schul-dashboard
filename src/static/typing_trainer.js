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
// A wrong key is marked, the right one has to follow. Sent after a round:
// numbers only, never the text.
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
        Array.prototype.forEach.call(document.querySelectorAll('.ty-subject'), function (b) {
            var on = b.dataset.subject === subject;
            b.classList.toggle('active', on);
            b.setAttribute('aria-checked', on ? 'true' : 'false');
        });
        var note = $id('ty_subject_note');
        note.textContent = (subject !== 'mixed' && !subject_words())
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
        round = {
            text: text, pos: 0, mode: mode, combo: 0, best_combo: 0,
            missed: {}, errors: {}, times: {}, first_ok: 0, ms: 0, last: null, started: false,
        };
        var from = subject !== 'mixed' && (mode === 'text' || ((mode === 'words' || mode === 'review') && subject_words())) ? ': ' + TEXTS[subject].label : '';
        var fresh = newest_keys().map(function (k) { return k === SHIFT ? 'Großbuchstaben' : k; }).join(' ');
        $id('ty_kind').textContent = {
            intro: 'Neue Tasten: ' + fresh, practice: 'Grundübung', syllables: 'Silben',
            words: 'Wörter' + from, text: 'Sätze' + from, para: 'Text' + (subject !== 'mixed' ? ': ' + TEXTS[subject].label : ''),
            review: 'Wiederholung: ' + weak_keys().join(', '),
        }[mode];
        render_subjects();
        $id('ty_card').hidden = false;
        $id('ty_result').hidden = true;
        render_text();
        render_keyboard();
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
        }
        mark_now();
        render_hint();
        render_round_progress();
        render_combo(false);
    }
    function mark_now() {
        var sp = round.spans[round.pos];
        if (sp) sp.className = 'ty-now' + (round.text[round.pos] === ' ' ? ' ty-space' : '');
    }
    // a character done: quiet (red if it was missed), the next one marked;
    // a word typed without a mistake lights up for a moment
    function update_text(prev) {
        round.spans[prev].className = 'ty-done' + (round.missed[prev] ? ' ty-missed' : '');
        mark_now();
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
        var next = round.text[round.pos];
        var hint = $id('ty_hint');
        hint.textContent = '';
        var text = function (t) { hint.appendChild(document.createTextNode(t)); };
        if (next === undefined) return;
        var k = key_of(next);
        if (!round.started && round.pos === 0) {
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
    function render_round_progress() {
        $id('ty_roundbar').firstChild.style.width = Math.round(round.pos / round.text.length * 100) + '%';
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
    function build_keyboard() {
        var kb = $id('ty_kb');
        kb.textContent = '';
        ROWS.forEach(function (row) {
            var r = el('div', 'ty-row');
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
            // before the first key: where the fingers rest
            key.classList.toggle('ty-rest', !!(round && !round.started && REST[name]));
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
            if (!round.missed[round.pos]) {
                round.first_ok += 1;
                round.combo = (round.combo || 0) + 1;
                round.best_combo = Math.max(round.best_combo || 0, round.combo);
            }
            round.pos += 1;
            update_text(round.pos - 1);
            render_combo(true);
            if (round.pos >= round.text.length) { finish_round(); return; }
            render_keyboard();
        } else {
            if (!round.missed[round.pos]) round.errors[key] = (round.errors[key] || 0) + 1;
            round.missed[round.pos] = true;
            // the streak starts again, quietly
            round.combo = 0;
            render_combo(false);
            var now_span = $id('ty_text').querySelector('.ty-now');
            if (now_span) {
                now_span.classList.remove('ty-wrong');
                void now_span.offsetWidth;
                now_span.classList.add('ty-wrong');
            }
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
        api_call('/api/typing/round', {
            level: level, mode: round.mode, chars: chars, ms: ms, first_ok: round.first_ok,
            errors: round.errors, times: round.times,
        }, function (data) {
            busy = false;
            if (!data.success || !data.ok) return;
            state = data.state;
            level = state.level;
            var goal = D.goal || 30;
            var new_ms = (state.milestones || []).filter(function (m) { return milestones_before.indexOf(m) < 0; });
            show_result(apm, acc, best_before, recent_before, level > level_before, minutes_before < goal && state.today_minutes >= goal, new_ms);
            render_head();
        });
    }

    function show_result(apm, acc, best_before, recent, level_up, goal_reached, new_milestones) {
        $id('ty_card').hidden = true;
        $id('ty_result').hidden = false;
        var n = stars(apm, acc, recent);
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
            dots.appendChild(el('span', null, state.good_in_a_row + ' von ' + D.good_rounds + ' guten Runden hintereinander'));
        }
    }

    // today against the daily goal (set by the teacher) as a ring; the goal
    // is no limit: past it, the minutes go on counting
    function render_goal() {
        var box = $id('ty_goal');
        var goal = D.goal || 30;
        var minutes = Math.floor(state.today_minutes);
        var done = state.today_minutes >= goal;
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
                c.setAttribute('stroke-dashoffset', String(circ * (1 - Math.min(1, state.today_minutes / goal))));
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
        // after a round: only a tap on »Nächste Runde« goes on (space is part
        // of the exercise – a key typed on must not skip the result)
        if (!$id('ty_result').hidden) {
            e.preventDefault();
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
    Array.prototype.forEach.call(document.querySelectorAll('.ty-subject'), function (b) {
        b.addEventListener('click', function (e) {
            subject = e.currentTarget.dataset.subject;
            try { localStorage.setItem(STORE_SUBJECT, subject); } catch (err) {}
            // the keys go to the trainer, not to the button
            e.currentTarget.blur();
            // nothing typed yet: a round from the new subject right away
            if (round && !round.started && !$id('ty_card').hidden && ['words', 'text', 'review'].indexOf(round.mode) >= 0) new_round();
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
                    text = 'Hier bist du: ' + state.good_in_a_row + ' von ' + D.good_rounds + ' guten Runden – ab ' + (D.targets[lv - 1]) + ' Anschlägen pro Minute und wenig Fehlern';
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
