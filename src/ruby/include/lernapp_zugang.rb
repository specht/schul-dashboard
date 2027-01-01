# Lern-Apps, the login check of the app hosts (doc/Lern-Apps.md, »Anmeldung«):
# no app is public. nginx asks before it serves a file of an app
# (auth_request to /api/lernapp/v1/zugang, config.rb) – with a cookie that
# only this app's address sees, holding the app's token. Without one, the
# host's page /_lernapp/anmelden.html sends the browser to the dashboard's
# login (/lernapp/login); the dashboard sends it back to
# /_lernapp/zugang?code=… on the app's address, a code for one use and two
# minutes, and there the cookie is set (HttpOnly: the app's own scripts never
# see it; lernapp-1.js gets the token in the fragment as before).
#
# The same for the test address (test tokens, owner and review only) and the
# preview (vorschau.<domain>/<id>/<commit>/: preview tokens, owner and review
# only, a cookie for the app's folder; preview tokens open no interface).
#
#   (:LernAppToken {…, code, code_expires, vorschau})

class Main < Sinatra::Base
    LERNAPP_ZUGANG_COOKIE = 'lernapp_zugang'
    LERNAPP_ZUGANG_CODE_SECONDS = 120
    # nginx asks for every file: the answers are kept for a minute
    LERNAPP_ZUGANG_CACHE_SECONDS = 60
    @@lernapp_zugang_cache = {}
    @@lernapp_zugang_mutex = Mutex.new

    def lernapp_zugang_cached(key)
        now = Time.now.to_i
        @@lernapp_zugang_mutex.synchronize do
            hit = @@lernapp_zugang_cache[key]
            return hit[1] if hit && hit[0] > now
        end
        value, seconds = yield
        @@lernapp_zugang_mutex.synchronize do
            @@lernapp_zugang_cache.delete_if { |_, v| v[0] <= now } if @@lernapp_zugang_cache.size > 5000
            @@lernapp_zugang_cache[key] = [now + [seconds, LERNAPP_ZUGANG_CACHE_SECONDS].min, value]
        end
        value
    end

    # a code for one use: what the app's address exchanges for its cookie
    def lernapp_token_code(token)
        code = RandomTag.generate(32)
        neo4j_query_expect_one(<<~END_OF_QUERY, :token => token, :code => code, :expires => Time.now.to_i + LERNAPP_ZUGANG_CODE_SECONDS)
            MATCH (t:LernAppToken {token: $token})
            SET t.code = $code, t.code_expires = $expires
            RETURN t.token;
        END_OF_QUERY
        code
    end

    # where the login sends the browser: the app's address, which sets its
    # cookie and goes on to path
    def lernapp_zugang_url(origin, token, path)
        "#{origin}/_lernapp/zugang?code=#{lernapp_token_code(token)}&path=#{CGI.escape(path)}"
    end

    def lernapp_zugang_origin(where)
        case where[:art]
        when 'test' then lernapp_test_origin(where[:app])
        when 'vorschau' then lernapp_origin('vorschau')
        else lernapp_origin(where[:app])
        end
    end

    # is there such an app (live: an active one)?
    def lernapp_zugang_app?(where)
        lernapp_zugang_cached("app/#{where[:art]}/#{where[:app]}") do
            row = neo4j_query("MATCH (a:LernApp {id: $id}) RETURN a.status AS status;", :id => where[:app]).first
            [!row.nil? && (where[:art] != 'live' || row['status'] == 'aktiv'), LERNAPP_ZUGANG_CACHE_SECONDS]
        end
    end

    def lernapp_zugang_token?(token, where)
        lernapp_zugang_cached("token/#{token}/#{where[:art]}/#{where[:app]}") do
            now = Time.now.to_i
            row = neo4j_query(<<~END_OF_QUERY, :token => token, :app => where[:app], :now => now).first
                MATCH (t:LernAppToken {token: $token, app: $app})-[:FOR]->(:User)
                WHERE t.expires > $now
                RETURN t;
            END_OF_QUERY
            ok = !row.nil? && LernAppZugang.art_of(row['t']) == where[:art]
            [ok, ok ? row['t'][:expires] - now : LERNAPP_ZUGANG_CACHE_SECONDS]
        end
    end

    # nginx (auth_request): 204 serve it, 401 log in first, 403 no such app
    # (nginx shows its page »Hier ist gerade keine Lern-App«)
    get '/api/lernapp/v1/zugang' do
        where = LernAppZugang.where(request.env['HTTP_X_LERNAPP_HOST'], request.env['HTTP_X_LERNAPP_PFAD'], LERNAPPS_DOMAIN)
        halt 403 if where.nil?
        # the test stack: copies that run as on another server
        halt 204 if where[:art] == 'live' && defined?(LERNAPPS_OHNE_ANMELDUNG) && LERNAPPS_OHNE_ANMELDUNG.include?(where[:app])
        halt 403 unless lernapp_zugang_app?(where)
        token = request.cookies[LERNAPP_ZUGANG_COOKIE].to_s
        halt 401 unless token =~ /\A[0-9A-Za-z]{16,64}\z/ && lernapp_zugang_token?(token, where)
        204
    end

    # back from the login, on the app's address (nginx: /_lernapp/zugang):
    # the code for the cookie, then on to the page
    get '/api/lernapp/v1/zugang/setzen' do
        path = LernAppOrigin.return_path(params['path'])
        where = LernAppZugang.where(request.env['HTTP_X_LERNAPP_HOST'], path, LERNAPPS_DOMAIN)
        code = params['code'].to_s
        halt 404, 'Diese Lern-App gibt es nicht.' unless where && code =~ /\A[0-9A-Za-z]{16,64}\z/
        now = Time.now.to_i
        row = neo4j_query(<<~END_OF_QUERY, :code => code, :now => now).first
            MATCH (t:LernAppToken {code: $code})
            WITH t, t.code_expires > $now AND t.expires > $now AS fresh
            REMOVE t.code, t.code_expires
            WITH t, fresh
            WHERE fresh
            RETURN t;
        END_OF_QUERY
        t = row && row['t']
        unless t && t[:app] == where[:app] && LernAppZugang.art_of(t) == where[:art]
            halt 404, 'Der Link zur Anmeldung gilt nicht mehr. Öffne die App bitte noch einmal.'
        end
        origin = lernapp_zugang_origin(where)
        response.set_cookie(LERNAPP_ZUGANG_COOKIE,
                            :value => t[:token],
                            :path => where[:art] == 'vorschau' ? "/#{where[:app]}/" : '/',
                            :httponly => true,
                            :secure => origin.start_with?('https://'),
                            :same_site => :lax,
                            :max_age => (t[:expires] - now).to_s)
        fragment = where[:art] == 'vorschau' ? '' : "#lernapp_token=#{t[:token]}"
        # the script knows from the start that it is the student view
        fragment += "&lernapp_ansicht=#{t[:ansicht]}" if t[:ansicht]
        redirect "#{origin}#{path}#{fragment}", 303
    end

    # the preview: for the app's teacher and the review (as the test mode)
    def lernapp_vorschau_login(id, path)
        found = id.is_a?(String) && id =~ /\A[a-z0-9-]{3,40}\z/ ? lernapp_with_owner(id) : nil
        halt 404, 'Diese Lern-App gibt es nicht.' if found.nil?
        owner = found[1]
        path = LernAppOrigin.return_path(path)
        path = "/#{id}/" unless path.start_with?("/#{id}/")
        unless user_logged_in?
            here = "#{WEB_ROOT}/lernapp/login?app=#{CGI.escape(id)}&vorschau=1&path=#{CGI.escape(path)}"
            redirect "#{WEB_ROOT}/login?return_to=#{CGI.escape(here)}", 303
        end
        unless teacher_logged_in? && (@session_user[:email] == owner || lernapp_reviewer_logged_in?)
            halt 403, 'Die Vorschau gibt es nur für die Lehrkraft, die die App angemeldet hat, und für die Administration.'
        end
        token = lernapp_new_token(id, :vorschau => true)
        redirect lernapp_zugang_url(lernapp_origin('vorschau'), token, path), 303
    end
end
