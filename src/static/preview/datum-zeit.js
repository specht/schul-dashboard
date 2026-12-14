// Date and time fields in German writing on every page, whatever the
// browser's or the device's language (reported: in a Firefox set to English
// the time field had AM/PM, »0800« was saved as 8 PM).
//
// Every <input type="time"> and <input type="date"> – also ones a page adds
// later – becomes a text field showing 20:00 and 17.12.2026. Typing is
// forgiving: »8«, »800«, »0800«, »8.00«, »20:00« for times; »17.12.2026«,
// »17.12.26«, »17.12.« (this year), »17122026« for dates. The page's code is
// unchanged: .value and jQuery's .val() still read and take »20:00« and
// »2026-12-17«. Dates keep the browser's calendar: the icon at the field's
// end opens it. Something that is no time or date shows the field as wrong
// (and reads as empty). A field with data-native="1" stays as it is.
(function () {
    'use strict';
    var NATIVE = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value');

    function pad(n) { return (n < 10 ? '0' : '') + n; }

    // a time in any of the forms above → "HH:MM"; '' when empty, null when it is none
    function parse_time(text) {
        var s = String(text == null ? '' : text).trim().toLowerCase().replace(/\s*uhr$/, '');
        if (!s) return '';
        var pm = /\s*(pm|p\.m\.)$/.test(s), am = /\s*(am|a\.m\.)$/.test(s);
        s = s.replace(/\s*([ap]\.?m\.?)$/, '');
        var h, m, x;
        if ((x = s.match(/^(\d{1,2})(?:\s*[:.h ]\s*(\d{2}))?(?::\d{2})?$/))) {
            h = +x[1]; m = x[2] === undefined ? 0 : +x[2];
        } else if ((x = s.match(/^(\d{1,2})(\d{2})$/))) {
            h = +x[1]; m = +x[2];
        } else return null;
        if (pm && h < 12) h += 12;
        if (am && h === 12) h = 0;
        if (h > 23 || m > 59) return null;
        return pad(h) + ':' + pad(m);
    }

    // a date in any of the forms above → "YYYY-MM-DD"; '' when empty, null when it is none
    function parse_date(text) {
        var s = String(text == null ? '' : text).trim();
        if (!s) return '';
        var d, mo, y, x;
        if ((x = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/))) {
            y = +x[1]; mo = +x[2]; d = +x[3];
        } else if ((x = s.match(/^(\d{1,2})\.\s*(\d{1,2})\.?\s*(\d{2}|\d{4})?$/))) {
            d = +x[1]; mo = +x[2]; y = x[3] === undefined ? new Date().getFullYear() : +x[3];
        } else if ((x = s.match(/^(\d{2})(\d{2})(\d{2}|\d{4})$/))) {
            d = +x[1]; mo = +x[2]; y = +x[3];
        } else return null;
        if (y < 100) y += 2000;
        var date = new Date(y, mo - 1, d);
        if (date.getFullYear() !== y || date.getMonth() !== mo - 1 || date.getDate() !== d) return null;
        return y + '-' + pad(mo) + '-' + pad(d);
    }

    function shown(kind, iso) {
        if (!iso) return '';
        if (kind === 'time') return iso;
        var p = iso.split('-');
        return p[2] + '.' + p[1] + '.' + p[0];
    }

    var PARSE = { time: parse_time, date: parse_date };
    // typed far enough to be meant: hours and minutes, a date with its year
    var COMPLETE = {
        time: /^(\d{1,2}\s*[:.h ]\s*\d{2}|\d{4})(\s*([ap]\.?m\.?|uhr))?$/i,
        date: /^(\d{1,2}\.\s*\d{1,2}\.\s*\d{4}|\d{4}-\d{1,2}-\d{1,2}|\d{8})$/,
    };
    var HINT = { time: 'Bitte als Uhrzeit eingeben, z. B. 20:00', date: 'Bitte als Datum eingeben, z. B. 17.12.2026' };

    // the browser's calendar for a date field: a hidden native field over it
    var picker = null;
    function open_calendar(input) {
        if (!picker) {
            picker = document.createElement('input');
            picker.type = 'date';
            picker.tabIndex = -1;
            picker.setAttribute('aria-hidden', 'true');
            picker.className = 'pv-date-picker';
            document.body.appendChild(picker);
            picker.addEventListener('change', function () {
                var target = picker._for;
                if (!target || !NATIVE.get.call(picker)) return;
                target.value = NATIVE.get.call(picker);
                target.dispatchEvent(new Event('input', { bubbles: true }));
                target.dispatchEvent(new Event('change', { bubbles: true }));
            });
        }
        var r = input.getBoundingClientRect();
        picker.style.left = r.left + 'px';
        picker.style.top = r.top + 'px';
        picker.style.width = r.width + 'px';
        picker.style.height = r.height + 'px';
        picker._for = input;
        NATIVE.set.call(picker, input.value);
        if (input.min) picker.min = input.min; else picker.removeAttribute('min');
        if (input.max) picker.max = input.max; else picker.removeAttribute('max');
        try { picker.showPicker(); } catch (e) { picker.focus(); picker.click(); }
    }

    function check(input) {
        var kind = input.dataset.pvDatum;
        var ok = PARSE[kind](NATIVE.get.call(input)) !== null;
        input.classList.toggle('is-invalid', !ok);
        input.setCustomValidity(ok ? '' : HINT[kind]);
        return ok;
    }

    function convert(input) {
        if (input.dataset.pvDatum || input.dataset.native === '1') return;
        var kind = (input.getAttribute('type') || '').toLowerCase();
        if (kind !== 'time' && kind !== 'date') return;
        var initial = NATIVE.get.call(input) || input.getAttribute('value') || '';
        input.dataset.pvDatum = kind;
        input.type = 'text';
        input.autocomplete = 'off';
        input.spellcheck = false;
        if (!input.placeholder) input.placeholder = kind === 'time' ? 'hh:mm' : 'tt.mm.jjjj';
        input.classList.add('pv-datum', 'pv-datum-' + kind);
        if (kind === 'time') input.setAttribute('inputmode', 'numeric');
        // the value the page last heard of through »change«
        var told = null;
        Object.defineProperty(input, 'value', {
            configurable: true,
            get: function () { return PARSE[kind](NATIVE.get.call(this)) || ''; },
            set: function (v) {
                var iso = PARSE[kind](v);
                NATIVE.set.call(this, iso === null ? String(v == null ? '' : v) : shown(kind, iso));
                told = iso;
                check(this);
            },
        });
        input.value = initial;
        // like the browser's own fields: »change« as soon as a complete time
        // or date is typed (»17:00«, »0800«, »17.12.2026«), not only when one
        // leaves the field – and not twice for the same value
        input.addEventListener('input', function () {
            var text = NATIVE.get.call(input).trim();
            var iso = PARSE[kind](text);
            if (!iso || iso === told || !COMPLETE[kind].test(text)) return;
            told = iso;
            input.dispatchEvent(new Event('change', { bubbles: true }));
        });
        input.addEventListener('change', function (e) {
            if (!e.isTrusted) return;
            var iso = PARSE[kind](NATIVE.get.call(input));
            if (iso === told) { e.stopImmediatePropagation(); return; }
            told = iso;
        }, true);
        // written out in full once one leaves the field (»0800« → »08:00«)
        input.addEventListener('blur', function () {
            var iso = PARSE[kind](NATIVE.get.call(input));
            if (iso) NATIVE.set.call(input, shown(kind, iso));
            check(input);
        });
        input.addEventListener('input', function () {
            if (input.classList.contains('is-invalid')) check(input);
        });
        if (kind === 'date') {
            input.addEventListener('click', function (e) {
                // the calendar icon at the end (preview.css, .pv-datum-date)
                var r = input.getBoundingClientRect();
                if (e.clientX > r.right - 36 && !input.disabled && !input.readOnly) open_calendar(input);
            });
            input.addEventListener('keydown', function (e) {
                if (e.altKey && e.key === 'ArrowDown') { e.preventDefault(); open_calendar(input); }
            });
        }
    }

    function convert_all(root) {
        if (root.matches && root.matches('input[type=time], input[type=date]')) convert(root);
        if (root.querySelectorAll) root.querySelectorAll('input[type=time], input[type=date]').forEach(convert);
    }

    window.pv_datum = { parse_time: parse_time, parse_date: parse_date, convert: convert };

    function start() {
        convert_all(document);
        new MutationObserver(function (records) {
            records.forEach(function (r) {
                if (r.type === 'attributes') convert_all(r.target);
                else r.addedNodes.forEach(function (n) { if (n.nodeType === 1) convert_all(n); });
            });
        }).observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['type'] });
    }
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
})();
