// The page belongs to whoever it was loaded for: its own requests (jQuery
// and fetch, to this server only) name that user (X-Dashboard-User, a hash;
// main.rb, before). Logged in as someone else in another tab, the server
// refuses (409 wrong_user) – this tab shows a note instead of the other
// person's data.
(function () {
    var meta = document.querySelector("meta[name='dashboard-user']");
    var tag = meta ? meta.getAttribute('content') : '';
    if (!tag) return;
    var own = function (url) {
        url = String(url || '');
        return url.charAt(0) === '/' && url.charAt(1) !== '/';
    };
    var shown = false;
    window.dashboard_wrong_user = function (logged_in) {
        if (shown) return;
        shown = true;
        var text = logged_in === false
            ? 'In diesem Browser wurdest du inzwischen abgemeldet (in einem anderen Tab). Diese Seite ist deshalb angehalten; neu laden führt zur Anmeldung.'
            : 'In diesem Browser hat sich inzwischen jemand anderes angemeldet (in einem anderen Tab). Diese Seite gehört noch zur vorherigen Anmeldung; damit hier keine fremden Daten erscheinen und nichts im falschen Namen gespeichert wird, ist sie angehalten. Neu laden zeigt die aktuelle Anmeldung.';
        if (typeof dashboardConfirm === 'function')
            dashboardConfirm(text, function () { window.location.reload(); }, { title: 'Andere Anmeldung', confirm: 'Neu laden', cancel: 'Schließen' });
    };
    var wrong = function (status, body) {
        return status === 409 && body && body.error === 'wrong_user';
    };
    var hook = function () {
        if (!window.jQuery) return false;
        jQuery(document).ajaxSend(function (e, xhr, settings) {
            if (own(settings.url)) xhr.setRequestHeader('X-Dashboard-User', tag);
        });
        jQuery(document).ajaxError(function (e, xhr) {
            if (wrong(xhr.status, xhr.responseJSON)) window.dashboard_wrong_user(xhr.responseJSON.logged_in);
        });
        return true;
    };
    if (!hook()) document.addEventListener('DOMContentLoaded', hook);
    if (window.fetch) {
        var original = window.fetch;
        window.fetch = function (input, init) {
            var url = typeof input === 'string' ? input : (input && input.url);
            if (own(url)) {
                init = Object.assign({}, init || {});
                var headers = new Headers(init.headers || (typeof input !== 'string' && input ? input.headers : undefined));
                headers.set('X-Dashboard-User', tag);
                init.headers = headers;
            }
            return original.call(this, input, init).then(function (response) {
                if (response.status === 409 && own(url)) {
                    response.clone().json().then(function (body) {
                        if (wrong(response.status, body)) window.dashboard_wrong_user(body.logged_in);
                    }).catch(function () { });
                }
                return response;
            });
        };
    }
})();

var editor = null;
var term = null;
var fitAddon = null;
var process_running = false;
var ws = null;
var input = null;
var message_queue = [];
var shown_passed_modal = false;
window.interval = null;
window.message_to_append = null;
window.message_to_append_index = 0;
window.message_to_append_timestamp = 0.0;

var CLING_COLORS = {"daffodil-100":"#262203","daffodil-200":"#413a05","daffodil-300":"#72670a","daffodil-400":"#b3a110","daffodil-500":"#ffe617","daffodil-600":"#ffeb45","daffodil-700":"#fff073","daffodil-800":"#fff5a2","daffodil-900":"#fffad0","daisy-100":"#251f04","daisy-200":"#403607","daisy-300":"#705f0c","daisy-400":"#af9413","daisy-500":"#fad31c","daisy-600":"#fbdb49","daisy-700":"#fce476","daisy-800":"#fdeda4","daisy-900":"#fef6d1","mustard-100":"#251b03","mustard-200":"#402e05","mustard-300":"#71520a","mustard-400":"#b18010","mustard-500":"#fdb717","mustard-600":"#fdc545","mustard-700":"#fdd373","mustard-800":"#fee2a2","mustard-900":"#fef0d0","circus-zest-100":"#251904","circus-zest-200":"#402b08","circus-zest-300":"#704c0e","circus-zest-400":"#af7717","circus-zest-500":"#faaa21","circus-zest-600":"#fbbb4d","circus-zest-700":"#fccc79","circus-zest-800":"#fddda6","circus-zest-900":"#feeed2","pumpkin-100":"#241109","pumpkin-200":"#3d1d10","pumpkin-300":"#6c341c","pumpkin-400":"#a9522c","pumpkin-500":"#f1753f","pumpkin-600":"#f39065","pumpkin-700":"#f6ac8b","pumpkin-800":"#f9c7b2","pumpkin-900":"#fce3d8","tangerine-100":"#230d05","tangerine-200":"#3c1609","tangerine-300":"#6a2710","tangerine-400":"#a63d19","tangerine-500":"#ed5724","tangerine-600":"#f0784f","tangerine-700":"#f49a7b","tangerine-800":"#f7bba7","tangerine-900":"#fbddd3","salmon-100":"#230a08","salmon-200":"#3d110e","salmon-300":"#6b1f19","salmon-400":"#a73027","salmon-500":"#ef4538","salmon-600":"#f26a5f","salmon-700":"#f58f87","salmon-800":"#f8b4af","salmon-900":"#fbd9d7","persimmon-100":"#230607","persimmon-200":"#3b0a0c","persimmon-300":"#691215","persimmon-400":"#a41c21","persimmon-500":"#ea2830","persimmon-600":"#ee5359","persimmon-700":"#f27e82","persimmon-800":"#f6a9ac","persimmon-900":"#fad4d5","rouge-100":"#1c0505","rouge-200":"#300809","rouge-300":"#540f11","rouge-400":"#83181a","rouge-500":"#bc2326","rouge-600":"#c94f51","rouge-700":"#d67b7c","rouge-800":"#e4a7a8","rouge-900":"#f1d3d3","scarlet-100":"#150100","scarlet-200":"#230300","scarlet-300":"#3f0501","scarlet-400":"#620802","scarlet-500":"#8c0c03","scarlet-600":"#a33c35","scarlet-700":"#ba6d67","scarlet-800":"#d19d9a","scarlet-900":"#e8cecc","hot-pink-100":"#22030d","hot-pink-200":"#3a0617","hot-pink-300":"#670a29","hot-pink-400":"#a01041","hot-pink-500":"#e5185d","hot-pink-600":"#ea467d","hot-pink-700":"#ef749d","hot-pink-800":"#f4a2be","hot-pink-900":"#f9d0de","princess-100":"#24131a","princess-200":"#3e212c","princess-300":"#6d3b4e","princess-400":"#aa5c7a","princess-500":"#f384ae","princess-600":"#f59cbe","princess-700":"#f7b5ce","princess-800":"#facdde","princess-900":"#fce6ee","petal-100":"#251d1f","petal-200":"#403235","petal-300":"#70595e","petal-400":"#af8b93","petal-500":"#fac6d2","petal-600":"#fbd1db","petal-700":"#fcdce4","petal-800":"#fde8ed","petal-900":"#fef3f6","lilac-100":"#1a161d","lilac-200":"#2d2632","lilac-300":"#504359","lilac-400":"#7c698b","lilac-500":"#b296c7","lilac-600":"#c1abd2","lilac-700":"#d0c0dd","lilac-800":"#e0d5e8","lilac-900":"#efeaf3","lavender-100":"#120f1a","lavender-200":"#1f1a2c","lavender-300":"#372e4e","lavender-400":"#56487a","lavender-500":"#7b67ae","lavender-600":"#9585be","lavender-700":"#afa3ce","lavender-800":"#cac2de","lavender-900":"#e4e0ee","violet-100":"#0e0711","violet-200":"#180d1e","violet-300":"#2a1735","violet-400":"#422553","violet-500":"#5f3577","violet-600":"#7f5d92","violet-700":"#9f85ad","violet-800":"#bfaec8","violet-900":"#dfd6e3","ceadon-100":"#1c1f14","ceadon-200":"#313523","ceadon-300":"#565e3e","ceadon-400":"#879260","ceadon-500":"#c1d18a","ceadon-600":"#cddaa1","ceadon-700":"#d9e3b8","ceadon-800":"#e6ecd0","ceadon-900":"#f2f5e7","olive-100":"#12150c","olive-200":"#1f2515","olive-300":"#364126","olive-400":"#54653b","olive-500":"#799155","olive-600":"#93a777","olive-700":"#aebd99","olive-800":"#c9d3bb","olive-900":"#e4e9dd","bamboo-100":"#131c09","bamboo-200":"#203010","bamboo-300":"#39541d","bamboo-400":"#59832e","bamboo-500":"#80bc42","bamboo-600":"#99c967","bamboo-700":"#b2d68d","bamboo-800":"#cce4b3","bamboo-900":"#e5f1d9","grass-100":"#0b1809","grass-200":"#122910","grass-300":"#21481c","grass-400":"#33702c","grass-500":"#4aa03f","grass-600":"#6eb365","grass-700":"#92c68b","grass-800":"#b6d9b2","grass-900":"#daecd8","kelly-100":"#03140b","kelly-200":"#052212","kelly-300":"#093d21","kelly-400":"#0f5f33","kelly-500":"#16884a","kelly-600":"#449f6e","kelly-700":"#73b792","kelly-800":"#a1cfb6","kelly-900":"#d0e7da","forrest-100":"#000906","forrest-200":"#00100b","forrest-300":"#001c14","forrest-400":"#002c20","forrest-500":"#003f2e","forrest-600":"#336557","forrest-700":"#668b81","forrest-800":"#99b2ab","forrest-900":"#ccd8d5","cloud-100":"#1d2124","cloud-200":"#31383d","cloud-300":"#57646c","cloud-400":"#889ba9","cloud-500":"#c3def1","cloud-600":"#cfe4f3","cloud-700":"#dbebf6","cloud-800":"#e7f1f9","cloud-900":"#f3f8fc","dream-100":"#0c1c23","dream-200":"#15303c","dream-300":"#26556a","dream-400":"#3b85a6","dream-500":"#55beed","dream-600":"#77cbf0","dream-700":"#99d8f4","dream-800":"#bbe5f7","dream-900":"#ddf2fb","gulf-100":"#071921","gulf-200":"#0c2b39","gulf-300":"#164b64","gulf-400":"#22759d","gulf-500":"#31a8e0","gulf-600":"#5ab9e6","gulf-700":"#83caec","gulf-800":"#acdcf2","gulf-900":"#d5edf8","turquoise-100":"#05141e","turquoise-200":"#082334","turquoise-300":"#0f3e5b","turquoise-400":"#18608f","turquoise-500":"#238acc","turquoise-600":"#4fa1d6","turquoise-700":"#7bb8e0","turquoise-800":"#a7d0ea","turquoise-900":"#d3e7f4","sky-100":"#010e1a","sky-200":"#03182c","sky-300":"#052b4e","sky-400":"#09437a","sky-500":"#0d60ae","sky-600":"#3d7fbe","sky-700":"#6d9fce","sky-800":"#9ebfde","sky-900":"#cedfee","indigo-100":"#030814","indigo-200":"#050f22","indigo-300":"#091a3c","indigo-400":"#0e295e","indigo-500":"#143b86","indigo-600":"#43629e","indigo-700":"#7289b6","indigo-800":"#a1b0ce","indigo-900":"#d0d7e6","navy-100":"#00040b","navy-200":"#000612","navy-300":"#000c21","navy-400":"#001233","navy-500":"#001b4a","navy-600":"#33486e","navy-700":"#667692","navy-800":"#99a3b6","navy-900":"#ccd1da","sea-foam-100":"#121e1d","sea-foam-200":"#203431","sea-foam-300":"#385c57","sea-foam-400":"#578f88","sea-foam-500":"#7dcdc2","sea-foam-600":"#97d7ce","sea-foam-700":"#b1e1da","sea-foam-800":"#cbebe6","sea-foam-900":"#e5f5f2","teal-100":"#001919","teal-200":"#002b2b","teal-300":"#004b4b","teal-400":"#007575","teal-500":"#00a8a8","teal-600":"#33b9b9","teal-700":"#66caca","teal-800":"#99dcdc","teal-900":"#cceded","peacock-100":"#021617","peacock-200":"#042628","peacock-300":"#084347","peacock-400":"#0c686f","peacock-500":"#12959f","peacock-600":"#41aab2","peacock-700":"#70bfc5","peacock-800":"#a0d4d8","peacock-900":"#cfe9eb","cyan-100":"#010b0c","cyan-200":"#021315","cyan-300":"#042325","cyan-400":"#06363a","cyan-500":"#094e54","cyan-600":"#3a7176","cyan-700":"#6b9498","cyan-800":"#9cb8ba","cyan-900":"#cddbdc","chocolate-100":"#080402","chocolate-200":"#0e0704","chocolate-300":"#190d07","chocolate-400":"#27150b","chocolate-500":"#381e11","chocolate-600":"#5f4b40","chocolate-700":"#877870","chocolate-800":"#afa59f","chocolate-900":"#d7d2cf","terra-cotta-100":"#1c0d04","terra-cotta-200":"#311708","terra-cotta-300":"#56290e","terra-cotta-400":"#864016","terra-cotta-500":"#c05c20","terra-cotta-600":"#cc7c4c","terra-cotta-700":"#d99d79","terra-cotta-800":"#e5bda5","terra-cotta-900":"#f2ded2","camel-100":"#1c1710","camel-200":"#30271b","camel-300":"#564530","camel-400":"#866c4b","camel-500":"#bf9b6b","camel-600":"#cbaf88","camel-700":"#d8c3a6","camel-800":"#e5d7c3","camel-900":"#f2ebe1","linen-100":"#221f19","linen-200":"#3b362a","linen-300":"#685f4b","linen-400":"#a39475","linen-500":"#e9d4a7","linen-600":"#eddcb8","linen-700":"#f1e5ca","linen-800":"#f6eddb","linen-900":"#faf6ed","stone-100":"#222221","stone-200":"#3b3a39","stone-300":"#686765","stone-400":"#a2a19d","stone-500":"#e7e6e1","stone-600":"#ebebe7","stone-700":"#f0f0ed","stone-800":"#f5f5f3","stone-900":"#fafaf9","smoke-100":"#1f1f1f","smoke-200":"#353535","smoke-300":"#5d5d5e","smoke-400":"#919293","smoke-500":"#cfd0d2","smoke-600":"#d8d9db","smoke-700":"#e2e2e4","smoke-800":"#ebeced","smoke-900":"#f5f5f6","steel-100":"#141415","steel-200":"#232324","steel-300":"#3e3e40","steel-400":"#606164","steel-500":"#8a8b8f","steel-600":"#a1a2a5","steel-700":"#b8b9bb","steel-800":"#d0d0d2","steel-900":"#e7e7e8","slate-100":"#111315","slate-200":"#1e2224","slate-300":"#353b40","slate-400":"#535d65","slate-500":"#778590","slate-600":"#929da6","slate-700":"#adb5bc","slate-800":"#c8ced2","slate-900":"#e3e6e8","charcoal-100":"#0a0b0b","charcoal-200":"#121313","charcoal-300":"#1f2222","charcoal-400":"#313636","charcoal-500":"#474d4d","charcoal-600":"#6b7070","charcoal-700":"#909494","charcoal-800":"#b5b7b7","charcoal-900":"#dadbdb","black-100":"#000001","black-200":"#010102","black-300":"#020203","black-400":"#030405","black-500":"#050608","black-600":"#373739","black-700":"#69696a","black-800":"#9b9b9c","black-900":"#cdcdcd","white-100":"#262626","white-200":"#414141","white-300":"#727272","white-400":"#b3b3b3","white-500":"#ffffff","white-600":"#ffffff","white-700":"#ffffff","white-800":"#ffffff","white-900":"#ffffff"};

jQuery.extend({
    getQueryParameters: function (str) {
        return (str || document.location.search).replace(/(^\?)/, '').split("&").map(function (n) {
            return n = n.split("="), this[n[0]] = n[1], this
        }.bind({}))[0];
    }
});

function show_error_message(message) {
    var div = $('<div>').css('text-align', 'center').css('padding', '15px').addClass('bg-light text-danger').html(message);
    $('.api_messages').empty();
    let button = $("<button class='text-stone-400 btn pull-right form-control' style='width: unset; margin: 8px;' ><i class='ti ti-x'></i></button>");
    $('.api_messages').append(button).append(div).show();
    button.click(function(e) { $('.api_messages').hide(); });
}

function show_success_message(message) {
    var div = $('<div>').css('text-align', 'center').css('padding', '15px').addClass('bg-light text-success').html(message);
    $('.api_messages').empty();
    $('.api_messages').append(div).show();
}

function api_call(url, data, callback, options) {
    if (typeof (options) === 'undefined')
        options = {};

    if (typeof (window.please_wait_timeout) !== 'undefined')
        clearTimeout(window.please_wait_timeout);

    if (options.no_please_wait !== true) {
        // show 'please wait' message after 500 ms
        (function () {
            window.please_wait_timeout = setTimeout(function () {
                var div = $('<div>').css('text-align', 'center').css('padding', '15px').addClass('text-muted').html("<i class='ti ti-settings ti-spin'></i>&nbsp;&nbsp;Einen Moment bitte...");
                $('.api_messages').empty().show();
                $('.api_messages').append(div);
            }, 500);
        })();
    }

    if (typeof(data) !== 'string')
        data = JSON.stringify(data);

    let conf = {
        url: url,
        data: data,
        contentType: 'application/json',
        dataType: 'json',
    };
    if (options.dataType)
        conf.dataType = options.dataType;
    if (options.contentType)
        conf.contentType = options.contentType;

    if (typeof (options.headers) !== 'undefined') {
        conf.beforeSend = function (xhr) {
            for (let key in options.headers)
                xhr.setRequestHeader(key, options.headers[key]);
        };
    }
    let jqxhr = null;
    if (options.method === 'GET')
        jqxhr = jQuery.get(conf);
    else
        jqxhr = jQuery.post(conf);

    jqxhr.done(function (data) {
        clearTimeout(window.please_wait_timeout);
        $('.api_messages').empty().hide();
        if (typeof (callback) !== 'undefined') {
            if (options.method !== 'GET')
                data.success = true;
            callback(data);
        }
    });

    jqxhr.fail(function (http) {
        clearTimeout(window.please_wait_timeout);
        $('.api_messages').empty();
        console.log(http.responseText);
        // someone else logged in in another tab: the note says so (above)
        if (http.status === 409 && (http.responseJSON || {}).error === 'wrong_user') {
            if (typeof (callback) !== 'undefined') callback({ success: false, error: 'wrong_user' });
            return;
        }
        show_error_message('Bei der Bearbeitung der Anfrage ist ein Fehler aufgetreten.');
        if (typeof (callback) !== 'undefined') {
            var error_message = 'unknown_error';
            try {
                error_message = JSON.parse(http.responseText)['error'];
            } catch (err) {
            }
            console.log(error_message);
            callback({ success: false, error: error_message });
        }
    });
}

// The website's refresh buttons (news, Termine, admin): the arrow turns
// until the website has rendered its pages, then a check mark for a moment;
// the button stays disabled meanwhile, so a second click doesn't queue
// another update. A long update (all pages) goes on in the background:
// the page asks every 2 seconds whether it is done (WebsiteRefresh).
function refresh_school_website(button, route, staging) {
    var icon = $(button).find('.ti').first();
    $(button).prop('disabled', true);
    icon.removeClass('ti-check').addClass('ti-refresh ti-spin');
    var finish = function (data) {
        $(button).prop('disabled', false);
        icon.removeClass('ti-spin');
        if (data.success && data.website_ok === false) {
            dashboardAlert('Die Website hat nicht geantwortet oder konnte die Seiten nicht erstellen, sie sind nicht aktualisiert. Bitte versuche es in ein paar Minuten noch einmal.', 'Website aktualisieren');
        } else if (data.success) {
            icon.removeClass('ti-refresh').addClass('ti-check');
            setTimeout(function () { icon.removeClass('ti-check').addClass('ti-refresh'); }, 2000);
        }
    };
    var tries = 0;
    var handle = function (data) {
        if (data.success && data.website_job && tries < 300) {
            tries += 1;
            setTimeout(function () {
                api_call('/api/website_refresh_state', { job: data.website_job }, handle, { no_please_wait: true });
            }, 2000);
            return;
        }
        if (data.success && data.website_job) data.website_ok = false;
        finish(data);
    };
    api_call(route, { staging: staging ? 'yes' : 'no' }, handle);
}

function agr_api_call(url, data, callback, options) {
    let data_json = JSON.stringify(data);
    api_call('/api/get_agr_jwt_token', { url: url, payload: data_json }, function (data) {
        if (data.success) {
            let token = data.token;
            let headers = {headers: {'X-JWT': token}};
            api_call(AGR_HOST + url, data_json, callback, { ...options, ...headers });
        } else {
            show_error_message(data.error);
        }
    });
}

function bib_api_call(url, data, callback, options) {
    let data_json = JSON.stringify(data);
    let expired = localStorage.getItem('bib_jwt_expired') || 0;
    if (Date.now() > expired) {
        // request new JWT
        api_call('/api/get_bib_jwt_token', {}, function (data) {
            if (data.success) {
                localStorage.setItem('bib_jwt_token', data.token);
                localStorage.setItem('bib_jwt_expired', Date.now() + data.ttl * 1000);
                let headers = {headers: {'X-JWT': data.token}};
                api_call(BIB_HOST + url, data_json, callback, { ...options, ...headers });
            } else {
                show_error_message(data.error);
            }
        });
    } else {
        // re-use existing JWT
        let headers = {headers: {'X-JWT': localStorage.getItem('bib_jwt_token')}};
        api_call(BIB_HOST + url, data_json, callback, { ...options, ...headers });
    }
}

function bib_api_call_no_jwt(url, data, callback, options) {
    let data_json = JSON.stringify(data);
    api_call(BIB_HOST + url, data_json, callback, { ...options});
}

function tresor_api_call(url, data, callback, options) {
    let data_json = JSON.stringify(data);
    let expired = localStorage.getItem('tresor_jwt_expired') || 0;
    if (Date.now() > expired) {
        // request new JWT
        api_call('/api/get_tresor_jwt_token', {}, function (data) {
            if (data.success) {
                second_factor_expires = Math.round((Date.now() / 1000.0) + data.time_left);
                update_time_left();
                localStorage.setItem('tresor_jwt_token', data.token);
                localStorage.setItem('tresor_jwt_expired', Date.now() + data.ttl * 1000);
                let headers = {headers: {'X-JWT': data.token}};
                api_call(TRESOR_HOST + url, data_json, callback, { ...options, ...headers });
            } else {
                show_error_message(data.error);
            }
        });
    } else {
        // re-use existing JWT
        let headers = {headers: {'X-JWT': localStorage.getItem('tresor_jwt_token')}};
        api_call(TRESOR_HOST + url, data_json, callback, { ...options, ...headers });
    }
}

function tresor_api_call_no_jwt(url, data, callback, options) {
    let data_json = JSON.stringify(data);
    api_call(TRESOR_HOST + url, data_json, callback, { ...options});
}

function perform_logout() {
    // clear any short-lived JWT from local storage
    localStorage.clear();
    api_call('/api/logout', {}, function (data) {
        if (data.success)
            window.location.href = '/';
    });
}

function teletype() {
    var messages = $('#messages');
    var div = messages.children().last();
    var t = Date.now() / 1000.0;
    while ((window.message_to_append_index < window.message_to_append.length) && window.message_to_append_index < (t - window.message_to_append_timestamp) * window.rate_limit) {
        var c = document.createTextNode(window.message_to_append.charAt(window.message_to_append_index));
        div.append(c);
        window.message_to_append_index += 1;
    }
    if (window.message_to_append_index >= window.message_to_append.length) {
        clearInterval(window.interval);
        window.interval = null;
        window.message_to_append = null;
        if (message_queue.length > 0)
            setTimeout(handle_message, 0);
    }
    $("html, body").stop().animate({ scrollTop: $(document).height() }, 0);
}

function handle_message() {
    if (message_queue.length === 0 || window.interval !== null || window.message_to_append !== null)
        return;
    var message = message_queue[0];
    message_queue = message_queue.slice(1);
    which = message.which;
    msg = message.msg;
    timestamp = message.timestamp;
    var messages = $('#messages');
    var div = messages.children().last();
    if ((which === 'note') || (which === 'error') || (!div.hasClass(which))) {
        div = $('<div>').addClass('message ' + which);
        messages.append(div);
        $('<div>').addClass('timestamp').html(timestamp).appendTo(div);
        if (which === 'server' || which == 'client')
            $('<div>').addClass('tick').appendTo(div);
    }
    if (which === 'server' || which === 'client') {
        window.message_to_append = msg;
        if (which === 'client')
            window.message_to_append += "\n";
        window.message_to_append_timestamp = Date.now() / 1000.0;
        window.message_to_append_index = 0;
        var d = 1000 / window.rate_limit;
        if (d < 1)
            d = 1;
        console.log(d);
        window.interval = setInterval(teletype, d);
    }
    else {
        div.append(document.createTextNode(msg));
        div.append("<br />");
        if (message_queue.length > 0)
            setTimeout(handle_message, 0);
    }

    $("html, body").stop().animate({ scrollTop: $(document).height() }, 400);
}

function append(which, msg) {
    var d = new Date();
    var timestamp = ('0' + d.getHours()).slice(-2) + ':' +
        ('0' + d.getMinutes()).slice(-2) + ':' +
        ('0' + d.getSeconds()).slice(-2);
    message_queue.push({ which: which, timestamp: timestamp, msg: msg });
    if (message_queue.length === 1)
        setTimeout(handle_message, 0);
}

function append_client(msg) {
    append('client', msg);
}

function append_server(msg) {
    append('server', msg);
}

function append_note(msg) {
    append('note', msg);
}

function append_error(msg) {
    append('error', msg);
}

Date.prototype.getWeek = function () {
    var date = new Date(this.getTime());
    date.setHours(0, 0, 0, 0);
    // Thursday in current week decides the year.
    date.setDate(date.getDate() + 3 - (date.getDay() + 6) % 7);
    // January 4 is always in week 1.
    var week1 = new Date(date.getFullYear(), 0, 4);
    // Adjust to Thursday in week 1 and count number of weeks from date to week1.
    return 1 + Math.round(((date.getTime() - week1.getTime()) / 86400000
        - 3 + (week1.getDay() + 6) % 7) / 7);
}

function duration_to_str(duration) {
    let min = '' + Math.floor(duration / 60);
    let sec = '' + Math.floor(duration - min * 60);
    if (sec.length < 2)
        sec = '0' + sec;
    return min + ':' + sec;
}

function create_audio_player(from, tag, duration) {
    let url = '/raw/uploads/audio_comment/' + tag.substr(0, 2) + '/' + tag.substr(2, tag.length - 2) + '.mp3';
    let player = $('<div>').addClass('audio-player');
    let top = $('<div>').addClass('player-top').appendTo(player);
    let icon = $('<i>').addClass('ti').addClass('ti-player-play');
    let play_button = $('<button>').addClass('player-button').addClass('btn').addClass('btn-primary').addClass('btn-sm').append(icon).append("&#8203;");
    top.append($('<span>').addClass('player-from').html(from));
    top.append(play_button);
    let seek = $('<div>').addClass('player-seek').appendTo(player);
    let progress = $('<div>').addClass('player-progress').appendTo(seek);
    top.append(' ');
    top.append($('<a>').attr('href', url).attr('target', '_blank').addClass('btn btn-secondary btn-xs').html("<i class='ti ti-download'></i>&nbsp;&nbsp;mp3"));
    top.append(play_button);
    let indicator_container = $('<div>').addClass('player-indicator-container').appendTo(progress);
    let indicator = $('<div>').addClass('player-indicator').appendTo(indicator_container);
    indicator.css('left', '0%');
    let duration_div = $('<div>').addClass('player-duration').html(duration_to_str(duration)).appendTo(player);
    (function (url, duration, button, icon, indicator, duration_div, seek) {
        function activate() {
            if (pb_url !== url) {
                if (pb_url !== null) {
                    pb_audio.currentTime = 0;
                }
                pb_widget = { button: button, icon: icon, indicator: indicator, duration_div: duration_div };
                pb_duration = duration;
                pb_url = url;
                pb_audio.src = url;
                console.log(`Setting pb_audio.src to ${url}`);
            }
        }

        seek.mousedown(function (e) {
            if (url == pb_url) {
                pb_audio.currentTime = pb_duration * e.offsetX / seek.width();
            } else {
                pb_audio.pause();
                pb_audio.currentTime = 0;
                setTimeout(function () {
                    activate();
                    pb_audio.currentTime = pb_duration * e.offsetX / seek.width();
                }, 0);
            }
        });
        button.click(function (e) {
            if (url == pb_url) {
                if (!pb_playing) {
                    pb_want_to_play = true;
                    activate();
                    pb_audio.play();
                } else {
                    pb_audio.pause();
                }
            } else {
                pb_audio.pause();
                pb_audio.currentTime = 0;
                setTimeout(function () {
                    pb_want_to_play = true;
                    activate();
                    // pb_audio.play();
                }, 0);
            }
        });
    })(url, duration, play_button, icon, indicator, duration_div, seek);
    if (pb_audio === null) {
        pb_audio = document.createElement('audio');
        pb_audio.controls = false;
        pb_audio.loop = false;
        pb_audio.addEventListener('play', function (e) {
            pb_playing = true;
            pb_widget.icon.removeClass('ti-player-play').addClass('ti-player-pause');
        });
        pb_audio.addEventListener('ended', function () {
            pb_audio.currentTime = 0;
            pb_widget.indicator.css('left', '0%');
            pb_widget.button.find('.ti').removeClass('ti-player-pause').addClass('ti-player-play');
            pb_widget.duration_div.html(duration_to_str(pb_duration));
            pb_playing = false;
            pb_want_to_play = false;
        });
        pb_audio.addEventListener('pause', function () {
            pb_playing = false;
            pb_widget.button.find('.ti').removeClass('ti-player-pause').addClass('ti-player-play');
        });
        pb_audio.addEventListener('timeupdate', function (e) {
            pb_widget.indicator.css('left', '' + (100.0 * pb_audio.currentTime / pb_duration) + '%');
            if (pb_audio.currentTime > 0)
                pb_widget.duration_div.html(duration_to_str(pb_audio.currentTime));
        });
        pb_audio.addEventListener('canplay', function(e) {
            console.log('canplay!');
            if (pb_want_to_play) {
                pb_want_to_play = false;
                pb_audio.play();
            }
        });
    }
    return player;
}

function filter_events_by_timestamp(events, now) {
    let filtered = [];
    for (event of events) {
        if (event.timestamp <= now)
            filtered.push(event);
    }
    return (filtered.length === 0) ? null : filtered;
}


function load_recipients(id, callback, also_load_ext_users, sus_only, parents_only) {
    let antikenfahrt_recipients = window.antikenfahrt_recipients;
    if (typeof (antikenfahrt_recipients) === 'undefined')
        antikenfahrt_recipients = { recipients: {}, groups: [] };
    if (typeof (also_load_ext_users) === 'undefined' || also_load_ext_users === null)
        also_load_ext_users = { groups: [], recipients: {}, order: [] };
    if (typeof (can_handle_external_users) === 'undefined')
        can_handle_external_users = false;
    if (typeof (sus_only) === 'undefined')
        sus_only = false;
    if (typeof (parents_only) === 'undefined')
        parents_only = false;
    let uri = '/gen/w/' + id + '/recipients.json.gz';
    var oReq = new XMLHttpRequest();
    oReq.open('GET', uri, true);
    oReq.responseType = 'arraybuffer';

    oReq.onload = function (e) {
        if (e.target.status === 200) {
            let data = pako.ungzip(oReq.response);
            let bb = new Blob([new Uint8Array(data)]);
            let f = new FileReader();
            f.onload = function (e) {
                let entries = JSON.parse(e.target.result);
                for (let group of antikenfahrt_recipients.groups) {
                    if (CAN_HANDLE_EXTERNAL_USERS == false && antikenfahrt_recipients.recipients[group].external === true)
                        continue;
                    entries.groups.push(group);
                    entries.recipients[group] = antikenfahrt_recipients.recipients[group];
                }
                if (sus_only) {
                    entries.groups = [];
                    let new_recipients = {};
                    for (let key in entries.recipients) {
                        if (key.charAt(0) != '/' && (entries.recipients[key].teacher || false) === false) {
                            new_recipients[key] = entries.recipients[key];
                        }
                    }
                    entries.recipients = new_recipients;
                }
                if (parents_only) {
                    entries.groups = [];
                    let new_recipients = {};
                    for (let key in entries.recipients) {
                        if (key.charAt(0) != '/' && (entries.recipients[key].teacher || false) === false) {
                            new_recipients['eltern.' + key] = entries.recipients[key];
                            new_recipients['eltern.' + key].label = "Eltern von " + new_recipients['eltern.' + key].label;
                        }
                    }
                    entries.recipients = new_recipients;
                }
                // console.log(entries);
                for (let group of also_load_ext_users.groups)
                    entries.groups.push(group);
                for (let key in also_load_ext_users.recipients) {
                    if (!(key in entries.recipients)) {
                        entries.recipients[key] = {
                            label: also_load_ext_users.recipients[key].label + ' (extern)',
                            external: true
                        };
                        if (typeof (also_load_ext_users.recipients[key].entries) !== 'undefined') {
                            entries.recipients[key].entries = also_load_ext_users.recipients[key].entries;
                        }
                    }
                }
                recipients = entries.recipients;
                recipients_cache = { index: {}, keys: [], index_for_key: {} };
                recipients_cache.groups = entries.groups;
                for (let key of Object.keys(entries.recipients)) {
                    let label = entries.recipients[key].label.trim().toLowerCase();
                    for (let word of label.split(/\s+/)) {
                        word = word.trim();
                        let index = label.lastIndexOf(word);
                        for (let l = 1; l <= word.length; l++) {
                            let span = word.substr(0, l);
                            if (typeof (recipients_cache.index[span]) === 'undefined')
                                recipients_cache.index[span] = {};
                            if (typeof (recipients_cache.index_for_key[key]) === 'undefined') {
                                recipients_cache.index_for_key[key] = recipients_cache.keys.length;
                                recipients_cache.keys.push(key);
                            }
                            recipients_cache.index[span][recipients_cache.index_for_key[key]] = index + l;
                        }
                    }
                }
                delete recipients_cache.index_for_key;
                callback();
            };
            f.readAsText(bb);
        }
    };
    oReq.send();
}

function fix_bad_html(e) {
    for (let attr of ['style', 'face']) {
        $.each(e.find(`[${attr}]`), function (_, x) {
            $(x).removeAttr(attr);
        });
    }
    $.each(e.find('style'), function (_, x) {
        $(x).remove();
    });
    return e;
}

function email_field(email) {
    return `<div class='input-group'><input type='text' class='form-control' readonly value='${email}' style='min-width: 100px;' /><div class='input-group-append'><button class='btn btn-secondary btn-clipboard' data-clipboard-action='copy' title='Eintrag in die Zwischenablage kopieren' data-clipboard-text='${email}'><i class='ti ti-clipboard'></i></button></div></div>`;
}

// receives a string and returns a hash of stem, bnr and optional checksum if valid, null otherwise
function fix_scanned_book_barcode(s) {
    let parts = s.split(/[^\w\d]/);
    if (parts.length < 2)
        return null;
    let stem = parts[0];
    let bnr = parts[1];
    let checksum = parts[2] || null;
    if (!/^\d+$/.test(stem))
        return null;
    if (!/^\d+$/.test(bnr))
        return null;
    if (checksum !== null)
        if (!/^\w\w$/.test(checksum))
            return null;
    let result = { stem: parseInt(stem), bnr: parseInt(bnr) };
    if (checksum !== null)
        result.checksum = checksum;
    return result;
}

function create_book_div(book, shelf, options = {}) {
    let stem = $(`<span class='text-slate-500 pl-2 pr-1 py-1 absolute text-sm' style='z-index: 100; '>`).css('right', '0.5em').text(book.stem);
    if (options.exemplar && options.exemplar.bnr) {
        if (options.r && options.r.ts_summoned) {
            stem.html($(`<div class='bg-persimmon-500 text-white px-2'>`).text('Bitte bringe dieses Buch in die Bibliothek zurück.'));
        } else
            stem.html(`<i class='ti ti-barcode'></i>&nbsp;&nbsp;${book.stem}-${options.exemplar.bnr}`);
    }
    let cover_path = `${BIB_HOST}/gen/covers/${book.stem}-400.jpg`;
    let hover_classes = '';
    if (options.clickable) {
        hover_classes = 'hover:outline hover:outline-1 hover:shadow-lg hover:outline-gray-400 cursor-pointer ';
    }
    let div = $(`<div class="${hover_classes} book border overflow-hidden col-span-12 md:col-span-6 xl:col-span-4 shadow-md bg-white rounded" style="overflow-wrap: break-word; position: relative;">`);
    if (options.compact) {
        div = $(`<div class="${hover_classes} book border shadow-md overflow-hidden col-span-6 sm:col-span-3 md:col-span-2 xl:col-span-2 bg-white" style="overflow-wrap: break-word; position: relative;">`);
    }
    if (!options.compact) {
        if (options.show_bib_entry) {
            let bib_entry = $(`<div class="text-sm px-2 bg-stone-700 text-stone-300 py-1 relative" style='border-bottom: 1px solid #ddd; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;'>`);
            if (!(options.preview)) {
                bib_entry.text(book.bib_entry);
                bib_entry.append(stem);
            }
            else
                bib_entry.html('&nbsp;');
            div.append(bib_entry);
        } else {
            div.append(stem.addClass('rounded bg-white bottom-0'));
        }
    }
    let cover = $(`<div class='${options.compact ? 'book-cover compact' : 'book-cover'} bg-stone-800 shadow-md mr-3 border-r-2 relative' style="float: left; background-position: center center; background-size: contain; background-repeat: no-repeat; border-right: 1px solid #ddd; "></div>`);
    if (!(options.preview)) {
        if (book.has_cover) {
            cover.css('background-image', `url(${cover_path})`);
        } else {
            cover.addClass('text-center italic text-sm');
            cover.append($('<div>').text(book.title).addClass('text-slate-400 pt-3 pb-2'));
            if (book.author) {
                cover.append($('<hr />'));
                cover.append($('<div>').text(book.author).addClass('text-slate-600'));
            }
        }
    }
    div.append(cover);
    if (!(options.compact)) {
        if (!(options.preview)) {
            let details = $(`<div class="w-full p-2" style="height: 200px;">`);
            let title_div = $(`<div style="max-height: 60px; overflow: hidden;">`);
            title_div.append($(`<span class="font-bold text-xl">`).text(book.title));
            if (book.subtitle)
                title_div.append($(`<span class='text-lg'>`).text(` – ${book.subtitle}`));
            details.append(title_div);
            if (book.author)
                details.append($(`<div class="font-italic truncate">`).text(book.author));
            let parts = [];
            if (book.verlag)
                parts.push(book.verlag);
            if (book.published)
                parts.push(book.published);
            if (parts.length > 0)
                details.append($(`<div style='white-space: nowrap; overflow: hidden; text-overflow: ellipsis;'>`).text(parts.join(', ')));
            parts = [];
            if (book.page_count)
                parts.push(`${book.page_count} Seiten`);
            if (parts.length > 0)
                details.append($(`<div>`).text(parts.join(', ')));
            let discarded_span = '';
            if (options.exemplar && options.exemplar.ts_discarded) {
                let t = moment.unix(options.exemplar.ts_discarded);
                discarded_span = $(`<span class='bg-red-300 text-red-900 px-2 py-1 rounded mr-2'>`).text(`ausgemustert am ${t.format('L')}`);
            }
            let shelf_span = '';
            if (typeof(shelf) !== 'undefined' && shelf !== null) {
                console.log(shelf);
                shelf_span = $(`<span class='bg-violet-700 px-2 py-1 rounded mr-2 font-bold'>`).text(shelf.location);
            }

            let available_count = $(`<span class='bg-sky-800 px-2 py-1 rounded mr-2 font-bold'>`).text(`${book.bib_available} / ${book.bib_count}`);
            let ausleih_count = $(`<span class='bg-bamboo-800 px-2 py-1 rounded mr-2 font-bold'>`).text(book.ausleih_count);
            let isbn = $(`<span>`).text(`ISBN: ${book.isbn}`);
            // let count_div = $('<span>').append(available_count).append(ausleih_count);
            // if (book.ausleih_count != book.bib_count - book.bib_available)
            //     count_div.addClass('bg-red-500 px-1 py-2 rounded');
            let count_div = '';
            details.append($(`<div style='white-space: nowrap; overflow: hidden; text-overflow: ellipsis;'>`).append(discarded_span).append(shelf_span).append(count_div));
            if (book.isbn) {
                details.append($(`<div>`).append(isbn));
            }
            if (book.description) {
                details.append($(`<hr class='my-2'>`));
                details.append($(`<div class="font-italic" style='white-space: nowrap; overflow: hidden; text-overflow: ellipsis;'>`).text(book.description));
            }
            else if (book.text_snippet) {
                details.append($(`<hr class='my-2'>`));
                details.append($(`<div class="font-italic" style='white-space: nowrap; overflow: hidden; text-overflow: ellipsis;'>`).text(book.text_snippet));
            }
            div.append(details);
        }
    }
    if (options.clickable) {
        div.click(function(e) {
            options.callback(book);
        });
    }
    return div;
}

function currency_string_plain(preis) {
    if (preis) {
        let pre = `${Math.floor(preis / 100)}`;
        let post = `${preis % 100}`;
        while (post.length < 2)
            post = '0' + post;
        return `${pre},${post}`;
    } else return null;
}

function currency_string(preis, waehrung) {
    let s = currency_string_plain(preis);
    if (s) {
        return `${s} ${waehrung}`;
    } else {
        return null;
    }
}

function create_location_span(location) {
    return `<span class='bg-lilac-600 text-lilac-200 text-sm mr-2 px-1.5 py-0.5 rounded'>${location}</span>`;
}

function join_with_sep(list, a, b) {
    return list.length == 1 ? list[0] : [list.slice(0, list.length - 1).join(a), list[list.length - 1]].join(b);
}

function lerpColor(a, b, amount) {
   let ah = parseInt(a.replace(/#/g, ''), 16),
       ar = ah >> 16, ag = ah >> 8 & 0xff, ab = ah & 0xff,
       bh = parseInt(b.replace(/#/g, ''), 16),
       br = bh >> 16, bg = bh >> 8 & 0xff, bb = bh & 0xff,
       rr = ar + amount * (br - ar),
       rg = ag + amount * (bg - ag),
       rb = ab + amount * (bb - ab);

    return '#' + ((1 << 24) + (rr << 16) + (rg << 8) + rb | 0).toString(16).slice(1);
}

function red_green_ramp(x) {
    if (x < 0.5)
        return lerpColor('#a40000', '#fdb717', x / 0.5);
    else
        return lerpColor('#fdb717', '#4aa03f', (x - 0.5) / 0.5);
}

function padWithZeroes(num, length) {
    let s = '' + num;
    while (s.length < length)
        s = '0' + s;
    return s;
}

// Search in the navigation bar (teachers): students with their class,
// teachers, classes, courses and the pages of the person's own menu. The list
// comes from /api/quick_search_index on first use and stays in this page.
// Pages beyond the menu and keywords per page come with the index, so
// "Bücher" finds the library. "/" or Ctrl+K (Cmd+K) opens it, arrow keys
// choose, Enter opens, Escape closes.
var quick_search = { items: null, loading: false, failed: false, results: [], active: 0 };
var QUICK_SEARCH_KIND_ORDER = { klasse: 0, lehrer: 1, schueler: 2, kurs: 3, raum: 4, seite: 5 };
var QUICK_SEARCH_ICONS = { klasse: 'ti-users', lehrer: 'ti-id-badge', schueler: 'ti-user', kurs: 'ti-book', raum: 'ti-map-pin', seite: 'ti-link' };

function quick_search_normalize(s) {
    return (s || '').toString().toLowerCase().replace(/ß/g, 'ss')
        .normalize('NFD').replace(/[\u0300-\u036f]/g, '');
}

function quick_search_words(s) {
    return quick_search_normalize(s).split(/[\s\-.,·()\/:]+/).filter(function (w) { return w.length > 0; });
}

// the keywords of a page: by its href (without #part), or by a prefix ending in *
function quick_search_keywords_for(href, keywords) {
    if (!keywords || !href) return '';
    let path = href.split('#')[0];
    let found = [];
    for (let key in keywords) {
        if (key === href || key === path || (key.slice(-1) === '*' && path.indexOf(key.slice(0, -1)) === 0))
            found.push(keywords[key]);
    }
    return found.join(' ');
}

function quick_search_prepare(item, keywords) {
    let extra = quick_search_keywords_for(item.href, keywords);
    item.words = quick_search_words(item.label + ' ' + (item.terms || '') + ' ' + (item.shorthand || '') + ' ' + extra);
    item.label_norm = quick_search_normalize(item.label);
    item.shorthand_norm = item.shorthand ? quick_search_normalize(item.shorthand) : null;
    return item;
}

// the links of the person's own menu (only what they may open anyway)
function quick_search_menu_items(known_hrefs, keywords) {
    let items = [];
    $('#navbarTogglerDemo02 a[href]').each(function (_, a) {
        let href = a.getAttribute('href');
        if (!href || href.charAt(0) !== '/' || known_hrefs[href]) return;
        known_hrefs[href] = true;
        // the entry's name only: not its badges (e.g. "0 offen" on
        // Stundenplan), hidden parts or text for screen readers
        let copy = (a.querySelector('.label') || a).cloneNode(true);
        copy.querySelectorAll('.badge, .pv-nav-badge, .sr-only, [hidden]').forEach(function (x) { x.remove(); });
        let label = copy.textContent.replace(/\s+/g, ' ').trim();
        if (label.length === 0) return;
        let toggle = $(a).closest('.dropdown').find('.dropdown-toggle').first();
        let section = 'Menü';
        if (toggle.length > 0)
            section = toggle.attr('id') === 'navbarDropdownProfile' ? 'Profil' : toggle.text().trim();
        items.push(quick_search_prepare({ kind: 'seite', label: label, sub: section, href: href }, keywords));
    });
    return items;
}

function quick_search_load() {
    if (quick_search.items !== null || quick_search.loading) return;
    quick_search.loading = true;
    fetch('/api/quick_search_index', { credentials: 'same-origin' }).then(function (response) {
        if (!response.ok) throw new Error(response.status);
        return response.json();
    }).then(function (data) {
        let known_hrefs = {};
        let items = data.items.map(function (item) {
            known_hrefs[item.href] = true;
            return quick_search_prepare(item, item.kind === 'seite' ? data.keywords : null);
        });
        quick_search.items = items.concat(quick_search_menu_items(known_hrefs, data.keywords));
        quick_search.loading = false;
        quick_search_update();
    }).catch(function () {
        quick_search.loading = false;
        quick_search.failed = true;
        quick_search_update();
    });
}

function quick_search_find(query) {
    let query_words = quick_search_words(query);
    if (query_words.length === 0) return [];
    let q = quick_search_normalize(query).trim();
    let found = [];
    for (let item of quick_search.items) {
        let exact = item.shorthand_norm === q || item.label_norm === q;
        let matches = exact || query_words.every(function (qw) {
            return item.words.some(function (w) { return w.indexOf(qw) === 0; });
        });
        if (matches) found.push({ item: item, exact: exact });
    }
    found.sort(function (a, b) {
        if (a.exact !== b.exact) return a.exact ? -1 : 1;
        let ka = QUICK_SEARCH_KIND_ORDER[a.item.kind], kb = QUICK_SEARCH_KIND_ORDER[b.item.kind];
        if (ka !== kb) return ka - kb;
        return a.item.label.localeCompare(b.item.label, 'de');
    });
    return found.slice(0, 20).map(function (x) { return x.item; });
}

function quick_search_message(cls, text) {
    return $('<div>').addClass(cls).addClass('text-muted').text(text);
}

function quick_search_update() {
    let list = $('#quick_search_panel .quick-search-results');
    if (list.length === 0) return;
    list.empty();
    let query = $('#ti_quick_search').val();
    quick_search.results = [];
    // on the timetable, nothing typed yet: one's own plans to tap (timetable.html)
    let plans = (quick_search_words(query).length === 0 && window.quick_search_plans) ? window.quick_search_plans(quick_search_close) : null;
    if (plans) list.append(plans);
    if (quick_search.failed) {
        list.append(quick_search_message('quick-search-hint', 'Die Suche ist gerade nicht verfügbar.'));
        return;
    }
    if (quick_search.items === null) {
        list.append(quick_search_message('quick-search-hint', 'Wird geladen…'));
        return;
    }
    if (quick_search_words(query).length === 0) {
        // (with the plans above, the field's placeholder says it already)
        if (!plans) list.append(quick_search_message('quick-search-hint', 'Name, Kürzel, Klasse, Kurs, Raum oder Seite eingeben'));
        // only where there is a keyboard (same as the keys line)
        list.append($('<div class="quick-search-hint quick-search-tip text-muted">').append(
            'Tipp: Die Suche öffnet sich auf jeder Seite mit ', $('<kbd>').text('/'), ' oder ', $('<kbd>').text('Strg'), '+', $('<kbd>').text('K'), '.'));
        return;
    }
    quick_search.results = quick_search_find(query);
    // a resting pointer must not pick a row of the new list
    quick_search.pointer = quick_search.last_pointer;
    quick_search.active = 0;
    if (quick_search.results.length === 0) {
        list.append(quick_search_message('quick-search-empty', 'Keine Treffer'));
        return;
    }
    quick_search.results.forEach(function (item, index) {
        let row = $('<div class="quick-search-row">').toggleClass('active', index === 0);
        let main = $('<a class="quick-search-main">').attr('href', item.href);
        if (item.external) main.attr('target', '_blank').attr('rel', 'noopener');
        main.append($('<i class="ti">').addClass(QUICK_SEARCH_ICONS[item.kind] || 'ti-link'));
        main.append($('<span class="quick-search-label">').text(item.label));
        if (item.sub) main.append($('<span class="quick-search-sub">').text(item.sub));
        row.append(main);
        for (let action of (item.actions || []))
            row.append($('<a class="btn btn-xs btn-outline-secondary quick-search-action">').attr('href', action[1]).text(action[0]));
        // only real mouse movement – not rows appearing under a resting pointer
        row.on('mousemove', function (e) {
            if (quick_search.pointer === e.screenX + ',' + e.screenY) return;
            quick_search.pointer = e.screenX + ',' + e.screenY;
            if (quick_search.active !== index) quick_search_set_active(index, false);
        });
        list.append(row);
    });
}

function quick_search_set_active(index, scroll) {
    let rows = $('#quick_search_panel .quick-search-row');
    if (rows.length === 0) return;
    quick_search.active = (index + rows.length) % rows.length;
    rows.removeClass('active');
    let row = rows.eq(quick_search.active).addClass('active');
    if (scroll) row[0].scrollIntoView({ block: 'nearest' });
}

function quick_search_open() {
    let panel = $('#quick_search_panel');
    if (panel.length === 0) {
        panel = $('<div id="quick_search_panel" class="quick-search-panel dropdown-menu show" role="dialog" aria-label="Suche" hidden>');
        let input = $('<input id="ti_quick_search" type="text" class="form-control" autocomplete="off" spellcheck="false">')
            .attr('placeholder', 'Name, Kürzel, Klasse, Kurs, Raum oder Seite').attr('aria-label', 'Suchen');
        panel.append(input);
        panel.append('<div class="quick-search-results"></div>');
        let key = function (text) { return $('<kbd>').text(text); };
        panel.append($('<div class="quick-search-keys text-muted">').append(
            key('↑'), ' ', key('↓'), ' auswählen, ', key('Enter'), ' öffnen, ', key('Esc'), ' schließen, ',
            key('/'), ' oder ', key('Strg'), '+', key('K'), ' öffnet die Suche auf jeder Seite'));
        $('body').append(panel);
        input.on('input', quick_search_update);
        // also when the link only changes the #part of this page
        panel.on('click', 'a', function () { quick_search_close(); });
        input.on('keydown', function (e) {
            if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
                e.preventDefault();
                quick_search_set_active(quick_search.active + (e.key === 'ArrowDown' ? 1 : -1), true);
            } else if (e.key === 'Enter') {
                e.preventDefault();
                let item = quick_search.results[quick_search.active];
                if (item) {
                    quick_search_close();
                    if (item.external) window.open(item.href, '_blank', 'noopener');
                    else window.location.href = item.href;
                }
            } else if (e.key === 'Escape') {
                e.preventDefault();
                quick_search_close();
                $('#bu_quick_search').focus();
            }
        });
    }
    let navbar = document.querySelector('nav.navbar');
    if (navbar) panel.css('top', (navbar.getBoundingClientRect().bottom + 4) + 'px');
    panel.prop('hidden', false);
    $('#ti_quick_search').trigger('focus').trigger('select');
    quick_search_load();
    quick_search_update();
}

function quick_search_close() {
    $('#quick_search_panel').prop('hidden', true);
}

// /directory/5a#quick=<id>: mark the person's row and scroll to it
function quick_search_highlight_from_hash() {
    let match = /^#quick=([a-z0-9]+)$/.exec(window.location.hash);
    if (!match) return;
    let row = document.querySelector('[data-user-id="' + match[1] + '"]');
    if (!row) return;
    $('.quick-search-highlight').removeClass('quick-search-highlight');
    row.classList.add('quick-search-highlight');
    row.scrollIntoView({ block: 'center' });
}

document.addEventListener('DOMContentLoaded', function () {
    quick_search_highlight_from_hash();
    window.addEventListener('hashchange', quick_search_highlight_from_hash);
    let button = document.getElementById('bu_quick_search');
    if (!button) return;
    // the label only while the bar has room for it (long admin menus)
    let navbar = button.closest('nav');
    // right-aligned: what doesn't fit sticks out on the left
    let overflows = function () {
        let bar = navbar.getBoundingClientRect();
        return Array.from(navbar.children).some(function (el) {
            let r = el.getBoundingClientRect();
            return r.width > 0 && (r.left < bar.left - 0.5 || r.right > bar.right + 0.5);
        });
    };
    // desktop: right before the profile menu; phones: next to the menu
    // button, outside the collapsed menu
    let item = button.closest('li');
    let menu_place = item.nextElementSibling;
    let phone_place = navbar.querySelector('.nav-quick-search-nav');
    let place_item = function () {
        if (window.innerWidth < 768) {
            if (phone_place && item.parentNode !== phone_place) phone_place.appendChild(item);
        } else if (menu_place && item.nextElementSibling !== menu_place) {
            menu_place.parentNode.insertBefore(item, menu_place);
        }
    };
    // phones: the bar wraps instead – logo, search and menu button must
    // share the first row (the opened menu is a row of its own)
    let wraps = function () {
        let tops = [], bottoms = [];
        Array.from(navbar.children).forEach(function (el) {
            if (el.classList.contains('navbar-collapse')) return;
            let r = el.getBoundingClientRect();
            if (r.width === 0) return;
            tops.push(r.top);
            bottoms.push(r.bottom);
        });
        return tops.length > 0 && Math.max.apply(null, tops) >= Math.min.apply(null, bottoms) - 0.5;
    };
    // first without the search label, then without the menu icons (and
    // with the label again if it fits then)
    let fit_label = function () {
        place_item();
        button.classList.remove('no-label');
        navbar.classList.remove('hide_icons', 'hide_brand');
        if (window.innerWidth < 768) {
            // phones: the icon only; the logo without the name if even
            // that doesn't fit
            button.classList.add('no-label');
            if (wraps()) navbar.classList.add('hide_brand');
            return;
        }
        if (!overflows()) return;
        button.classList.add('no-label');
        if (!overflows()) return;
        // without icons, the label may fit again
        navbar.classList.add('hide_icons');
        button.classList.remove('no-label');
        if (overflows()) button.classList.add('no-label');
        // last resort: the logo without the school's name
        if (overflows()) navbar.classList.add('hide_brand');
    };
    fit_label();
    window.addEventListener('resize', fit_label);
    window.addEventListener('load', fit_label);
    // the brand font changes the width of the school's name
    if (document.fonts) document.fonts.ready.then(fit_label);
    button.addEventListener('click', function (e) {
        e.preventDefault();
        if ($('#quick_search_panel').is(':visible')) quick_search_close(); else quick_search_open();
    });
    document.addEventListener('keydown', function (e) {
        // Ctrl+K / Cmd+K: also from a text field, as in most apps
        if ((e.ctrlKey || e.metaKey) && !e.altKey && !e.shiftKey && (e.key === 'k' || e.key === 'K')) {
            if ($('.modal.show').length > 0) return;
            e.preventDefault();
            quick_search_open();
            return;
        }
        if (e.key !== '/' || e.ctrlKey || e.metaKey || e.altKey) return;
        let el = document.activeElement;
        if (el && (el.isContentEditable || /^(input|textarea|select)$/i.test(el.tagName))) return;
        if ($('.modal.show').length > 0) return;
        e.preventDefault();
        quick_search_open();
    });
    document.addEventListener('mousemove', function (e) {
        quick_search.last_pointer = e.screenX + ',' + e.screenY;
    });
    document.addEventListener('mousedown', function (e) {
        let panel = document.getElementById('quick_search_panel');
        if (!panel || panel.hidden) return;
        if (panel.contains(e.target) || button.contains(e.target)) return;
        quick_search_close();
    });
});
