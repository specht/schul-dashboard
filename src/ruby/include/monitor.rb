class Main < Sinatra::Base

    MONITOR_MESSAGE_PATH = '/vplan/message.json'

    def get_monitor_messages()
        data = {}
        if File.exist?(MONITOR_MESSAGE_PATH)
            data = JSON.parse(File.read(MONITOR_MESSAGE_PATH))
        end
        result = {
            :messages => [],
            :images => []
        }
        [:messages, :images].each do |key|
            (data[key.to_s] || '').split("\n").each do |line|
                line.strip!
                result[key] << line unless line.empty?
            end
        end
        result
    end

    def self.force_reload_monitors
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            ws = info[:ws]
            ws.send({:command => 'force_reload'}.to_json)
        end
    end

    post '/api/force_reload_monitors' do
        require_user_who_can_manage_monitors!
        self.class.force_reload_monitors()
    end

    def update_monitors_message
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            ws = info[:ws]
            ws.send({:command => 'update_monitor_messages', :data => get_monitor_messages}.to_json)
        end
    end

    def update_monitors_vplan
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            ws = info[:ws]
            monitor_data = {:klassen => {}, :timestamp => ''}
            monitor_data_path = '/vplan/monitor/monitor.json'
            if File.exist?(monitor_data_path)
                monitor_data = JSON.parse(File.read(monitor_data_path))
            end
            ws.send({:command => 'update_vplan', :data => monitor_data}.to_json)
        end
    end

    def update_monitors
        update_monitors_message()
        update_monitors_vplan()
    end

    # Signalisiert den Monitoren nur, DASS sich Buchungen geändert haben - die Daten
    # selbst werden bewusst nicht über diesen Kanal verschickt, da /ws_monitor ohne
    # Anmeldung erreichbar ist. Der Buchungen-Monitor lädt daraufhin neu und bekommt
    # die Daten serverseitig gerendert, also erst nach der Rechteprüfung.
    def update_monitors_bookings
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            ws = info[:ws]
            ws.send({:command => 'update_bookings'}.to_json)
        end
    end

    post '/api/update_monitor_messages' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:messages, :images],
            :max_body_length => 64 * 1024,
            :max_string_length => 64 * 1024)
        File.open(MONITOR_MESSAGE_PATH, 'w') do |f|
            d = {:messages => data[:messages], :images => data[:images]}
            f.print d.to_json
        end
        update_monitors_message()
    end

    post '/api/get_monitor_messages_raw' do
        require_user_who_can_manage_monitors!
        data = {'messages': '', 'images': ''}
        if File.exist?(MONITOR_MESSAGE_PATH)
            data = JSON.parse(File.read(MONITOR_MESSAGE_PATH))
        end
        respond(:data => data)
    end

    get '/api/update_monitors' do
        update_monitors()
    end

    get '/ws_monitor' do
        if Faye::WebSocket.websocket?(request.env)
            ws = Faye::WebSocket.new(request.env)

            ws.on(:open) do |event|
                client_id = request.env['HTTP_SEC_WEBSOCKET_KEY']
                @@ws_clients[:monitor] ||= {}
                @@ws_clients[:monitor][client_id] = {:ws => ws}
                STDERR.puts "Got #{@@ws_clients[:monitor].size} connected monitors."
                ws.send({command: 'update_time', time: Time.now.to_i }.to_json)
                update_monitors()
            end

            ws.on(:message) do |msg|
                client_id = request.env['HTTP_SEC_WEBSOCKET_KEY']
                data = nil
                begin
                    data = JSON.parse(msg.data)
                rescue
                end
                if data
                    STDERR.puts data.to_yaml
                end
            end

            ws.on(:close) do |event|
                client_id = request.env['HTTP_SEC_WEBSOCKET_KEY']
                @@ws_clients[:monitor] ||= {}
                @@ws_clients[:monitor].delete(client_id)
                STDERR.puts "Got #{@@ws_clients[:monitor].size} connected monitors."
            end

            ws.rack_response
        end
    end

    def get_monitor_zeugniskonferenzen
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (m:MonitorZeugniskonferenz)
            RETURN m.key, COALESCE(m.value, FALSE) AS value;
        END_OF_QUERY
        result = {}
        rows.each do |row|
            result[row['m.key']] = row['value']
        end
        result['flur'] ||= false
        result['lz'] ||= false
        result['sek'] ||= false
        result['silentium'] ||= false
        result
    end

    post '/api/get_monitor_zeugniskonferenzen' do
        respond(:result => get_monitor_zeugniskonferenzen())
    end

    post '/api/toggle_monitor_zeugniskonferenzen' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:key])
        result = neo4j_query_expect_one(<<~END_OF_QUERY, {:key => data[:key]})
            MERGE (m:MonitorZeugniskonferenz {key: $key})
            SET m.value = NOT COALESCE(m.value, FALSE)
            RETURN COALESCE(m.value, FALSE) AS result;
        END_OF_QUERY
        self.class.force_reload_monitors()
        respond(:result => result['result'])
    end

    def running_zeugniskonferenzen
        sha1_and_t0_list = neo4j_query(<<~END_OF_QUERY, {:t1 => Time.now.to_i}).map { |x| [x['m.sha1'], x['m.t0']] }
            MATCH (m:MonitorZeugniskonferenzState)
            WHERE m.t1 IS NULL
            RETURN m.sha1, m.t0;
        END_OF_QUERY
        sha1_list = Set.new(sha1_and_t0_list.map { |x| x[0] })
        t0_for_sha1 = {}
        sha1_and_t0_list.each do |entry|
            t0_for_sha1[entry[0]] = entry[1]
        end
        result = {}
        today = Date.today.strftime('%Y-%m-%d')
        (ZEUGNISKONFERENZEN[today] || []).each do |entry|
            sha1 = Digest::SHA1.hexdigest([today, entry].to_json)[0, 16]
            if sha1_list.include?(sha1)
                result[entry[0]] = t0_for_sha1[sha1]
            end
        end
        result
    end

    def finished_zeugniskonferenzen
        sha1_list = neo4j_query(<<~END_OF_QUERY, {:t1 => Time.now.to_i}).map { |x| x['m.sha1'] }
            MATCH (m:MonitorZeugniskonferenzState)
            WHERE m.t1 IS NOT NULL
            RETURN m.sha1;
        END_OF_QUERY
        sha1_list = Set.new(sha1_list)
        result = []
        today = Date.today.strftime('%Y-%m-%d')
        (ZEUGNISKONFERENZEN[today] || []).each do |entry|
            sha1 = Digest::SHA1.hexdigest([today, entry].to_json)[0, 16]
            if sha1_list.include?(sha1)
                result << entry[0]
            end
        end
        result
    end

    post '/api/start_zeugniskonferenz' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:start_time])
        start_time = data[:start_time]
        today = Date.today.strftime('%Y-%m-%d')
        found_entry = nil
        (ZEUGNISKONFERENZEN[today] || []).each do |entry|
            if entry[0] == start_time
                found_entry = entry
                break
            end
        end
        result = neo4j_query(<<~END_OF_QUERY, {:t1 => Time.now.to_i})
            MATCH (m:MonitorZeugniskonferenzState)
            WHERE m.t1 IS NULL
            SET m.t1 = $t1;
        END_OF_QUERY
        if found_entry
            sha1 = Digest::SHA1.hexdigest([today, found_entry].to_json)[0, 16]
            result = neo4j_query_expect_one(<<~END_OF_QUERY, {:sha1 => sha1, :t0 => Time.now.to_i})
                MERGE (m:MonitorZeugniskonferenzState {sha1: $sha1})
                SET m.t0 = $t0
                REMOVE m.t1
                RETURN m;
            END_OF_QUERY
            self.class.force_reload_monitors()
            klasse = found_entry[1]
            if @@zeugnisliste_for_klasse[klasse]
                lehrer_for_fach = @@zeugnisliste_for_klasse[klasse][:lehrer_for_fach]
                lehrer_set = Set.new()
                if lehrer_for_fach
                    lehrer_for_fach.each_pair do |fach, lehrer_list|
                        lehrer_list.each do |shorthand|
                            lehrer_set << @@shorthands[shorthand]
                        end
                    end
                end
                lehrer_set.each do |email|
                    begin
                        telephone_number = neo4j_query_expect_one(<<~END_OF_QUERY, {:email => email})['telephone_number']
                            MATCH (u:User {email: $email})
                            RETURN u.telephone_number AS telephone_number;
                        END_OF_QUERY
                        if telephone_number
                            begin
                                send_sms(telephone_number.deobfuscate(SMS_PHONE_NUMBER_PASSPHRASE), "Die Zensurenkonferenz der Klasse #{klasse} beginnt jetzt.", email: email, purpose: 'conference')
                            rescue
                                STDERR.puts "Failed to send SMS to #{telephone_number}"
                            end
                        end
                    rescue
                        STDERR.puts "Failed to send SMS to #{email}"
                    end
                end
            end
        end
        respond()
    end

    post '/api/stop_zeugniskonferenz' do
        require_user_who_can_manage_monitors!
        today = Date.today.strftime('%Y-%m-%d')

        result = neo4j_query(<<~END_OF_QUERY, {:t1 => Time.now.to_i})
            MATCH (m:MonitorZeugniskonferenzState)
            WHERE m.t1 IS NULL
            SET m.t1 = $t1;
        END_OF_QUERY
        self.class.force_reload_monitors()
        respond()
    end
    # ---- Wetter- und Festeffekte (monitor_effekte.rb, static/monitor_effekte.js) ----

    MONITOR_WETTER_ABRUF_ALLE = 10 * 60
    @@monitor_wetter = {:versucht => 0, :geholt => 0, :daten => nil, :laeuft => false}
    @@monitor_wetter_mutex = Mutex.new

    # Liefert die zuletzt geholten Warnungen des DWD. Sind sie älter als zehn
    # Minuten, holt ein Hintergrund-Thread neue – keine Anfrage wartet auf den
    # DWD, und ist er nicht erreichbar, bleibt es einfach bei den alten Daten.
    def monitor_wetter_daten
        return nil unless MONITOR_DWD_WARNCELL
        @@monitor_wetter_mutex.synchronize do
            jetzt = Time.now.to_i
            if !@@monitor_wetter[:laeuft] && jetzt - @@monitor_wetter[:versucht] > MONITOR_WETTER_ABRUF_ALLE
                @@monitor_wetter[:laeuft] = true
                @@monitor_wetter[:versucht] = jetzt
                Thread.new do
                    daten = nil
                    begin
                        c = Curl::Easy.new(MonitorEffekte::DWD_WARNINGS_URL)
                        c.connect_timeout = 10
                        c.timeout = 30
                        c.follow_location = false
                        c.perform
                        daten = MonitorEffekte.parse_dwd(c.body_str) if c.response_code == 200
                        STDERR.puts "DWD-Warnungen: Antwort #{c.response_code}" unless daten
                    rescue StandardError => e
                        STDERR.puts "DWD-Warnungen nicht abrufbar: #{e.class}"
                    ensure
                        @@monitor_wetter_mutex.synchronize do
                            if daten
                                @@monitor_wetter[:daten] = daten
                                @@monitor_wetter[:geholt] = Time.now.to_i
                            end
                            @@monitor_wetter[:laeuft] = false
                        end
                    end
                end
            end
            if jetzt - @@monitor_wetter[:geholt] > MonitorEffekte::HOECHSTALTER
                nil
            else
                @@monitor_wetter[:daten]
            end
        end
    end

    def monitor_effekte_an?
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (m:MonitorEinstellung {key: 'effekte_aus'})
            RETURN COALESCE(m.value, FALSE) AS aus;
        END_OF_QUERY
        !(rows.first && rows.first['aus'])
    end

    # Storys (kleine Geschichten auf den Kacheln) haben einen eigenen Schalter, Standard: an
    def monitor_storys_an?
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (m:MonitorEinstellung {key: 'storys_aus'})
            RETURN COALESCE(m.value, FALSE) AS aus;
        END_OF_QUERY
        !(rows.first && rows.first['aus'])
    end

    # Pausen für die Storys (Monitore verwalten); ohne Eintrag gelten Jonas' Standardzeiten
    def monitor_story_pausen
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (m:MonitorEinstellung {key: 'story_pausen'})
            RETURN m.value AS wert;
        END_OF_QUERY
        wert = rows.first && rows.first['wert']
        liste = begin; wert ? JSON.parse(wert) : nil; rescue JSON::ParserError; nil; end
        MonitorEffekte.pausen_pruefen(liste) || MonitorEffekte::STORY_PAUSEN
    end

    # Wie viele Storys außerhalb der Pausen (Monitore verwalten); ohne Eintrag keine
    def monitor_storys_ausserhalb
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (m:MonitorEinstellung {key: 'storys_ausserhalb'})
            RETURN m.value AS wert;
        END_OF_QUERY
        n = rows.first && rows.first['wert'].to_i
        [[n || 0, 0].max, MonitorEffekte::AUSSERHALB_MAX].min
    end

    # Einzeln ausgeschaltete Storys (Monitore verwalten); ohne Eintrag sind alle an
    def monitor_storys_aus
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (m:MonitorEinstellung {key: 'storys_einzeln_aus'})
            RETURN m.value AS wert;
        END_OF_QUERY
        wert = rows.first && rows.first['wert']
        liste = begin; wert ? JSON.parse(wert) : nil; rescue JSON::ParserError; nil; end
        MonitorEffekte.storys_aus_pruefen(liste) || []
    end

    # Je Effekt: an/aus und ab welcher Warnstufe (MonitorEffekte::REGELN_STANDARD)
    # Schultermine für die Monitore (Adventskonzert, Forschertag …), je ein Tag
    def monitor_schultermine
        neo4j_query(<<~END_OF_QUERY).map { |r| {:id => r['id'], :datum => r['datum'], :bis => r['bis'] || '', :motiv => r['motiv'], :titel => r['titel'] || ''} }
            MATCH (t:MonitorSchultermin)
            RETURN t.id AS id, t.datum AS datum, t.bis AS bis, t.motiv AS motiv, t.titel AS titel
            ORDER BY t.datum;
        END_OF_QUERY
    end

    # Einstellungen je Fest (Monitore verwalten): automatisch (ohne Eintrag), eigener Tag/Zeitraum oder aus
    def monitor_fest_einstellungen
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (f:MonitorFestEinstellung)
            RETURN f.fest AS fest, f.modus AS modus, f.von AS von, f.bis AS bis;
        END_OF_QUERY
        h = {}
        rows.each { |r| h[r['fest']] = {:modus => r['modus'], :von => r['von'] || '', :bis => r['bis'] || ''} }
        h
    end

    post '/api/set_monitor_fest' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:fest, :modus], :optional_keys => [:von, :bis], :max_string_length => 20)
        assert(MonitorEffekte::FESTE_UEBERSICHT.map(&:first).include?(data[:fest]), 'unbekanntes_fest')
        assert(MonitorEffekte::FEST_MODI.include?(data[:modus]), 'unbekannter_modus')
        if data[:modus] == 'auto'
            neo4j_query(<<~END_OF_QUERY, :fest => data[:fest])
                MATCH (f:MonitorFestEinstellung {fest: $fest})
                DETACH DELETE f;
            END_OF_QUERY
        else
            von = bis = nil
            if data[:modus] == 'eigen'
                von = Date.parse(data[:von].to_s) rescue nil
                assert(!von.nil?, 'datum_fehlt')
                bis = data[:bis].to_s.strip.empty? ? nil : (Date.parse(data[:bis].to_s) rescue nil)
                assert(data[:bis].to_s.strip.empty? || (!bis.nil? && bis >= von && bis - von <= MonitorEffekte::FEST_EIGEN_MAX_TAGE), 'ungueltiger_zeitraum')
            end
            neo4j_query(<<~END_OF_QUERY, :fest => data[:fest], :modus => data[:modus], :von => von ? von.to_s : '', :bis => bis ? bis.to_s : '')
                MERGE (f:MonitorFestEinstellung {fest: $fest})
                SET f.modus = $modus, f.von = $von, f.bis = $bis;
            END_OF_QUERY
        end
        monitor_effekte_neu_melden
        respond(:ok => true)
    end

    # Die Monitore fragen sofort neu ab (ohne die Seite neu zu laden): ein Tages-Design erscheint oder
    # verschwindet an Ort und Stelle, Wetter, Storys und Scrollen laufen ungestört weiter.
    def monitor_effekte_neu_melden
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            info[:ws].send({:command => 'monitor_effekte_neu'}.to_json)
        end
    end

    # Tages-Designs: je ein Eintrag mit Design, Datum und optional „bis“ (höchstens 31 Tage)
    def monitor_look_termine
        neo4j_query(<<~END_OF_QUERY).map { |r| {:id => r['id'], :look => r['look'], :datum => r['datum'], :bis => r['bis'] || ''} }
            MATCH (t:MonitorLookTermin)
            RETURN t.id AS id, t.look AS look, t.datum AS datum, t.bis AS bis
            ORDER BY t.datum;
        END_OF_QUERY
    end

    post '/api/add_monitor_look_termin' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:look, :datum], :optional_keys => [:bis], :max_string_length => 20)
        assert(MonitorEffekte::LOOKS.include?(data[:look]))
        datum = Date.parse(data[:datum]) rescue nil
        assert(!datum.nil?)
        bis = data[:bis].to_s.strip.empty? ? nil : (Date.parse(data[:bis]) rescue nil)
        assert(data[:bis].to_s.strip.empty? || (!bis.nil? && bis >= datum && bis - datum <= 31))
        neo4j_query(<<~END_OF_QUERY, :id => RandomTag.generate(12), :look => data[:look], :datum => datum.to_s, :bis => bis ? bis.to_s : '')
            CREATE (t:MonitorLookTermin {id: $id, look: $look, datum: $datum, bis: $bis});
        END_OF_QUERY
        monitor_effekte_neu_melden
        respond(:ok => true)
    end

    post '/api/delete_monitor_look_termin' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:id], :max_string_length => 32)
        neo4j_query(<<~END_OF_QUERY, :id => data[:id])
            MATCH (t:MonitorLookTermin {id: $id})
            DETACH DELETE t;
        END_OF_QUERY
        monitor_effekte_neu_melden
        respond(:ok => true)
    end

    post '/api/add_monitor_schultermin' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:datum, :motiv], :optional_keys => [:titel, :bis], :max_string_length => 80)
        datum = Date.parse(data[:datum]) rescue nil
        assert(!datum.nil?)
        bis = data[:bis].to_s.strip.empty? ? nil : (Date.parse(data[:bis]) rescue nil)
        assert(data[:bis].to_s.strip.empty? || (!bis.nil? && bis >= datum && bis - datum <= 14))
        assert(MonitorEffekte::SCHULTERMIN_MOTIVE.include?(data[:motiv]))
        neo4j_query(<<~END_OF_QUERY, :id => RandomTag.generate(12), :datum => datum.to_s, :bis => bis ? bis.to_s : '', :motiv => data[:motiv], :titel => (data[:titel] || '').strip)
            CREATE (t:MonitorSchultermin {id: $id, datum: $datum, bis: $bis, motiv: $motiv, titel: $titel});
        END_OF_QUERY
        respond(:ok => true)
    end

    post '/api/delete_monitor_schultermin' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:id], :max_string_length => 32)
        neo4j_query(<<~END_OF_QUERY, :id => data[:id])
            MATCH (t:MonitorSchultermin {id: $id})
            DETACH DELETE t;
        END_OF_QUERY
        respond(:ok => true)
    end

    def monitor_effekt_regeln
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (m:MonitorEffektRegel)
            RETURN m.effekt AS effekt, m.an AS an, m.ab AS ab;
        END_OF_QUERY
        gespeichert = {}
        rows.each do |row|
            g = {}
            g[:an] = row['an'] unless row['an'].nil?
            g[:ab] = row['ab'] unless row['ab'].nil?
            gespeichert[row['effekt']] = g
        end
        MonitorEffekte.regeln(gespeichert)
    end

    # Monitore, die über einen geheimen Monitor-Link laufen (MONITOR_*_DEEP_LINK),
    # haben keine Sitzung – sie schicken den Link als Ausweis mit.
    def monitor_deep_link?(link)
        return false unless link.is_a?(String) && link.size >= 8
        [MONITOR_DEEP_LINK, MONITOR_LZ_DEEP_LINK, MONITOR_SILENTIUM_DEEP_LINK].any? do |l|
            l.is_a?(String) && l.size == link.size && Rack::Utils.secure_compare(l, link)
        end
    end

    # Fragen die Flur-Monitore alle zehn Minuten ab. Antwort:
    # an: Effekte eingeschaltet (Monitore verwalten)
    # wetter: {effekt, staerke, titel, bis} oder null
    # fest: {fest, nah} oder null
    # bereit: false, solange noch keine Daten vom DWD da sind
    # Für die Verwaltung zusätzlich: warnungen (alle aktuellen und kommenden
    # Warnungen des DWD fürs Warngebiet, mit Texten), abgerufen (Zeitpunkt in ms)
    get '/api/monitor_effekte' do
        verwaltung = false
        unless monitor_deep_link?(params['link'])
            require_monitor_or_user_who_can_manage_monitors!
            verwaltung = user_who_can_manage_monitors_logged_in?
        end
        daten = monitor_wetter_daten()
        regeln = monitor_effekt_regeln()
        # Wetter und Fest zugleich: Einzeltage (Valentinstag, Fasching, letzter Schultag)
        # gehen vor, bei Advent und Ostern hat das Wetter Vorrang
        termine = monitor_schultermine()
        fest_einstellungen = monitor_fest_einstellungen
        heute = MonitorEffekte.schultermin(Date.today, termine) || MonitorEffekte.fest(Date.today, @@ferien_feiertage, Time.now, fest_einstellungen)
        wetter, fest, ruht = MonitorEffekte.vorrang(MonitorEffekte.wetter(daten, MONITOR_DWD_WARNCELL, Time.now, regeln), heute)
        antwort = {:an => monitor_effekte_an?,
                   :storys => monitor_storys_an?,
                   :wetter => wetter,
                   :fest => fest,
                   # Tages-Design (Jonas, 24.11./29.11.): Wetter und besondere Tage gehen vor und schalten das Design ab
                   :look => (monitor_effekte_an? && (wetter || fest)) ? nil : MonitorEffekte.look_heute(Date.today, monitor_look_termine),
                   :ruht => ruht,
                   :bereit => !daten.nil? || !MONITOR_DWD_WARNCELL,
                   :vorschau => @@monitor_effekte_vorschau,
                   :jetzt_ms => (Time.now.to_f * 1000).to_i}
        # Storys: Tagesplan (nur in den Pausen, alle Plätze zufällig gemischt) – aber nicht,
        # solange ein Wettereffekt oder ein besonderer Tag zu sehen ist (Wunsch Jonas)
        pausen = monitor_story_pausen()
        storys_aus = monitor_storys_aus()
        # an Design-Tagen kommen nur das Design und keine Storys; Wetter und Feste lassen sie ebenfalls ruhen
        antwort[:storys_ruhen] = !!((antwort[:an] && (wetter || fest)) || antwort[:look])
        if antwort[:storys] && !antwort[:storys_ruhen]
            heute = Date.today
            mitternacht = Time.local(heute.year, heute.month, heute.day)
            # einzeln ausgeschaltete Storys kommen nicht in den Tagesplan
            antwort[:storyplan] = MonitorEffekte.story_plan(heute, MonitorEffekte::STORYS - storys_aus, pausen, monitor_storys_ausserhalb).map { |e| {:ms => ((mitternacht + e[:sekunde]).to_f * 1000).to_i, :story => e[:story]} }
        else
            antwort[:storyplan] = []
        end
        # Test auf den echten Monitoren: läuft für ein paar Minuten statt des echten Stands
        test = monitor_effekte_test()
        if test
            antwort[:an] = true
            antwort[:wetter], antwort[:fest], antwort[:story] = MonitorEffekte.test_soll(test[:effekt])
            # ein Design lässt sich im Schulhaus ebenfalls einmal zeigen; bei einem Effekt-Test bleibt das Design des Tages
            antwort[:look] = nil if antwort[:wetter] || antwort[:fest]     # ein Wetter- oder Fest-Test geht vor dem Design des Tages
            antwort[:look] = test[:effekt] if MonitorEffekte::LOOKS.include?(test[:effekt])
            antwort[:ruht] = nil
            antwort[:test] = {:effekt => test[:effekt], :rest_ms => ((test[:bis] - Time.now) * 1000).to_i, :bis => (test[:bis].to_f * 1000).to_i}
        end
        if verwaltung
            antwort[:warnungen] = MonitorEffekte.warnungen(daten, MONITOR_DWD_WARNCELL, Time.now, regeln)
            antwort[:regeln] = regeln
            antwort[:schultermine] = termine.select { |t| (t[:bis].to_s.empty? ? t[:datum] : t[:bis]) >= Date.today.to_s }
            antwort[:schultermin_motive] = MonitorEffekte::SCHULTERMIN_MOTIVE
            antwort[:feste] = MonitorEffekte.feste_uebersicht(Date.today, @@ferien_feiertage, fest_einstellungen)
            antwort[:story_pausen] = pausen
            antwort[:storys_ausserhalb] = monitor_storys_ausserhalb
            antwort[:looks] = MonitorEffekte::LOOKS
            antwort[:look_termine] = monitor_look_termine.select { |t| (t[:bis].to_s.empty? ? t[:datum] : t[:bis]) >= Date.today.to_s }
            antwort[:storys_aus] = storys_aus
            antwort[:phaenomene] = MonitorEffekte::PHAENOMENE
            antwort[:phaenomene_ohne_effekt] = MonitorEffekte::PHAENOMENE_OHNE_EFFEKT
            antwort[:abgerufen] = daten ? @@monitor_wetter[:geholt] * 1000 : nil
            antwort[:dwd_aus] = !MONITOR_DWD_WARNCELL
        end
        respond(antwort)
    end

    # Schalter auf „Monitore verwalten“: an = 'ja' oder 'nein'. Die Monitore laden
    # danach neu, damit laufende Effekte sofort verschwinden.
    post '/api/set_monitor_effekte' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:an], :max_string_length => 4)
        assert(%w(ja nein).include?(data[:an]))
        result = neo4j_query_expect_one(<<~END_OF_QUERY, {:aus => data[:an] == 'nein'})
            MERGE (m:MonitorEinstellung {key: 'effekte_aus'})
            SET m.value = $aus
            RETURN m.value AS aus;
        END_OF_QUERY
        self.class.force_reload_monitors()
        respond(:an => !result['aus'])
    end

    # Schalter für die Storys auf „Monitore verwalten“: an = 'ja' oder 'nein'
    post '/api/set_monitor_storys' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:an], :max_string_length => 4)
        assert(%w(ja nein).include?(data[:an]))
        result = neo4j_query_expect_one(<<~END_OF_QUERY, {:aus => data[:an] == 'nein'})
            MERGE (m:MonitorEinstellung {key: 'storys_aus'})
            SET m.value = $aus
            RETURN m.value AS aus;
        END_OF_QUERY
        self.class.force_reload_monitors()
        respond(:storys => !result['aus'])
    end

    # Eine einzelne Story ein- oder ausschalten: story = Name, an = 'ja' oder 'nein'
    post '/api/set_monitor_story_an' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:story, :an], :max_string_length => 16)
        assert(MonitorEffekte::STORYS.include?(data[:story]))
        assert(%w(ja nein).include?(data[:an]))
        aus = monitor_storys_aus()
        aus = data[:an] == 'ja' ? aus - [data[:story]] : aus + [data[:story]]
        aus = MonitorEffekte.storys_aus_pruefen(aus)
        neo4j_query_expect_one(<<~END_OF_QUERY, {:wert => aus.to_json})
            MERGE (m:MonitorEinstellung {key: 'storys_einzeln_aus'})
            SET m.value = $wert
            RETURN m.value AS wert;
        END_OF_QUERY
        # die Monitore holen sich den neuen Tagesplan
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            info[:ws].send({:command => 'monitor_effekte_neu'}.to_json)
        end
        respond(:storys_aus => aus)
    end

    # Pausen für die Storys speichern: pausen = JSON-Text [[von, bis, anzahl], …]; '' = Standard
    post '/api/set_monitor_story_pausen' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:pausen], :max_body_length => 4000, :max_string_length => 3000)
        if data[:pausen] == ''
            neo4j_query("MATCH (m:MonitorEinstellung {key: 'story_pausen'}) DETACH DELETE m;")
        else
            liste = begin; JSON.parse(data[:pausen]); rescue JSON::ParserError; nil; end
            pausen = MonitorEffekte.pausen_pruefen(liste)
            assert(!pausen.nil?, 'ungueltige_pausen')
            neo4j_query_expect_one(<<~END_OF_QUERY, {:wert => pausen.to_json})
                MERGE (m:MonitorEinstellung {key: 'story_pausen'})
                SET m.value = $wert
                RETURN m.value AS wert;
            END_OF_QUERY
        end
        # die Monitore holen sich den neuen Tagesplan
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            info[:ws].send({:command => 'monitor_effekte_neu'}.to_json)
        end
        respond(:story_pausen => monitor_story_pausen)
    end

    post '/api/set_monitor_storys_ausserhalb' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:anzahl], :types => {:anzahl => Integer})
        anzahl = data[:anzahl]
        assert(anzahl >= 0 && anzahl <= MonitorEffekte::AUSSERHALB_MAX, 'ungueltige_anzahl')
        neo4j_query_expect_one(<<~END_OF_QUERY, {:wert => anzahl})
            MERGE (m:MonitorEinstellung {key: 'storys_ausserhalb'})
            SET m.value = $wert
            RETURN m.value AS wert;
        END_OF_QUERY
        # die Monitore holen sich den neuen Tagesplan
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            info[:ws].send({:command => 'monitor_effekte_neu'}.to_json)
        end
        respond(:storys_ausserhalb => monitor_storys_ausserhalb)
    end

    # Vorschau auf „Monitore verwalten“: Fenster im Folgen-Modus (/monitor…?effekt=folgen)
    # zeigen den gewählten Effekt; die echten Monitore reagieren nicht darauf.
    @@monitor_effekte_vorschau = ''
    MONITOR_VORSCHAU_NAMEN = (MonitorEffekte::EFFEKTE + MonitorEffekte::FESTE + MonitorEffekte::STORYS + MonitorEffekte::LOOKS.keys + %w(zeus rundgang)).freeze

    # Test auf den echten Monitoren im Schulhaus: Ein Klick auf „Monitore verwalten“
    # zeigt einen Effekt für ein paar Minuten auf allen Flur-Monitoren; danach (oder
    # mit „Test beenden“) kehren sie von selbst zum echten Stand zurück. Gilt nur bis
    # zum nächsten Neustart des Servers.
    @@monitor_effekte_test = nil

    def monitor_effekte_test
        t = @@monitor_effekte_test
        t && t[:bis] > Time.now ? t : nil
    end

    post '/api/monitor_effekte_test' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:effekt], :max_string_length => 16)
        effekt = data[:effekt]
        assert(effekt == '' || MonitorEffekte::EFFEKTE.include?(effekt) || MonitorEffekte::FESTE.include?(effekt) || MonitorEffekte::STORYS.include?(effekt) || MonitorEffekte::LOOKS.include?(effekt))
        @@monitor_effekte_test = effekt == '' ? nil : {:effekt => effekt, :bis => Time.now + MonitorEffekte.test_dauer(effekt)}
        # die Monitore fragen sofort neu ab
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            info[:ws].send({:command => 'monitor_effekte_neu'}.to_json)
        end
        test = monitor_effekte_test()
        respond(:test => test ? {:effekt => test[:effekt], :bis => (test[:bis].to_f * 1000).to_i} : nil)
    end

    post '/api/monitor_effekte_vorschau' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:effekt], :max_string_length => 16)
        assert(data[:effekt] == '' || MONITOR_VORSCHAU_NAMEN.include?(data[:effekt]))
        @@monitor_effekte_vorschau = data[:effekt]
        (@@ws_clients[:monitor] || {}).each_pair do |client_id, info|
            info[:ws].send({:command => 'monitor_effekte_vorschau', :effekt => @@monitor_effekte_vorschau}.to_json)
        end
        respond(:effekt => @@monitor_effekte_vorschau)
    end

    # Ein Wetter-Effekt an/aus und ab welcher Stufe (Tabelle auf „Monitore verwalten“)
    post '/api/set_monitor_effekt_regel' do
        require_user_who_can_manage_monitors!
        data = parse_request_data(:required_keys => [:effekt, :an, :ab], :types => {:ab => Integer},
                                  :max_string_length => 16)
        effekt = data[:effekt]
        assert(MonitorEffekte::EFFEKTE.include?(effekt))
        assert(%w(ja nein).include?(data[:an]))
        erlaubt = effekt == 'hitze' ? MonitorEffekte::STUFEN_HITZE : MonitorEffekte::STUFEN_WAEHLBAR
        assert(erlaubt.include?(data[:ab]))
        neo4j_query(<<~END_OF_QUERY, {:effekt => effekt, :an => data[:an] == 'ja', :ab => data[:ab]})
            MERGE (m:MonitorEffektRegel {effekt: $effekt})
            SET m.an = $an, m.ab = $ab;
        END_OF_QUERY
        self.class.force_reload_monitors()
        respond(:regeln => monitor_effekt_regeln())
    end
end
