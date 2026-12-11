class Main < Sinatra::Base

    # Darf diese Person den Sitzplan der Klasse machen (Helfer, Shuffler mit
    # rules/bff)? Nur die Klassenleitung der eigenen Klasse, dazu Admins.
    def sph_can_manage?(klasse)
        admin_logged_in? || klassenleiter_for_klasse_or_admin_logged_in?(klasse)
    end

    # Den gespeicherten Plan ansehen dürfen auch die übrigen Lehrkräfte der
    # Klasse - sie sollen wissen, wer wo sitzt.
    def sph_can_view?(klasse)
        sph_can_manage?(klasse) || can_see_all_timetables_logged_in? || (@@teachers_for_klasse[klasse] || {}).include?(@session_user[:shorthand])
    end

    def require_sph_access!(klasse)
        require_teacher!
        assert(sph_can_manage?(klasse), 'Kein Zugriff auf den Sitzplanhelfer für diese Klasse.')
    end

    # Zugriff auf die Sitzpläne von Klasse+Raum. Liefert, wessen Pläne gemeint
    # sind (lehrer): '' für die der Klasse (Klassenleitung, Admin), sonst die
    # E-Mail der Lehrkraft in ihrem Fachraum (siehe sitzplan_owner). Pläne
    # einer Lehrkraft tragen sie in sc.lehrer; die der Klasse haben keins.
    def sph_scope!(klasse, raum)
        require_teacher!
        owner = sitzplan_owner(klasse, raum)
        return owner if owner
        require_sph_access!(klasse)
        assert(sitzplan_allowed_rooms(klasse).include?(raum), 'Dieser Raum gehört nicht zur Klasse.')
        ''
    end

    # Zugriff auf einen einzelnen Plan: den einer Lehrkraft nur sie selbst,
    # solange sie die Klasse in dem Raum unterrichtet.
    def require_sph_cycle_access!(sc)
        require_teacher!
        if sc[:lehrer]
            assert(sc[:lehrer] == @session_user[:email] && sitzplan_owner(sc[:klasse], sc[:raum]) == sc[:lehrer],
                   'Kein Zugriff auf diesen Sitzplan.')
        else
            require_sph_access!(sc[:klasse])
        end
    end

    # Bedingung für Abfragen nach Plänen von Klasse+Raum ($lehrer, siehe
    # sph_scope!). Im Fachraum zählen dazu auch Pläne, die die Lehrkraft dort
    # angelegt hat, bevor es Fachraum-Pläne gab (ohne lehrer): Sie bleiben so
    # für sie sichtbar, verändert oder gelöscht wird dabei nichts.
    def sph_scope_cond(var)
        older = "#{var}.lehrer IS NULL AND EXISTS { MATCH (#{var})-[:STARTED_BY]->(:User {email: $lehrer}) }"
        "(coalesce(#{var}.lehrer, '') = $lehrer OR ($lehrer <> '' AND #{older}))"
    end

    # Vorgaben und Schalter (SeatingRules) je Klasse+Raum, im Fachraum
    # zusätzlich je Lehrkraft.
    def sph_rules_key(klasse, raum, lehrer)
        lehrer.to_s.empty? ? "#{klasse}/#{raum}" : "#{klasse}/#{raum}/#{lehrer}"
    end

    # Bricht mit einer Meldung ab, die die Lehrkraft tatsächlich zu sehen
    # bekommt. Ein blosses assert landet nur im Server-Log - im Browser käme
    # dann nur "Bei der Bearbeitung der Anfrage ist ein Fehler aufgetreten" an
    # (siehe api_call in code.js). Gleiches Muster wie in login.rb: respond()
    # setzt die Antwort, assert bricht die Verarbeitung ab. Bewusst nur für
    # erwartete, behebbare Situationen - nicht für Zugriffsschutz, wo eine
    # generische Meldung richtig ist.
    def sph_fail!(message)
        respond(:error => message)
        assert(false, message, true)
    end

    # Hinweis: Ein eigener "hier ist dein Sitzplatzwunsch"-Banner ist nicht
    # nötig - #{print_current_polls()} (poll.rb) zeigt jeder eingeloggten
    # Person (auch SuS) bereits automatisch jede offene Umfrage an, bei der
    # sie Teilnehmer:in ist, inkl. "Zur Umfrage"-Knopf. Da sph_start_cycle
    # unten eine ganz normale PollRun mit IS_PARTICIPANT-Kanten anlegt,
    # erscheint der Sitzplatzwunsch dort von selbst.

    # Liest eine laufende Wunschrunde aus und löst die Umfrage-Antworten zu
    # E-Mail-Adressen der Klasse auf. Umfrage-Antworten für radio/checkbox
    # werden von _template.html als ANTWORT-INDIZES gespeichert (Index in
    # item['answers']), nicht als Namens-Strings - siehe collect_poll_run_data()
    # in _template.html.
    def sph_read_wishes(klasse, cycle, poll_run_items)
        sus_emails = @@schueler_for_klasse[klasse] || []
        name_to_email = {}
        sus_emails.each { |e| name_to_email[@@user_info[e][:display_name_official]] = e }
        # Welche Frage ist was? Die Form „Junge, Mädchen, nicht neben“
        # (sph_start_cycle, wish_form 'gender') trägt das in sph_role; ältere
        # und normale Runden: erst die Wünsche (Mehrfachauswahl), dann „nicht neben“.
        roles = poll_run_items.each_with_index.map do |item, i|
            (item || {})['sph_role'] || {0 => 'want', 1 => 'avoid'}[i]
        end
        answers_of = lambda do |item_index, value|
            answers = (poll_run_items[item_index] || {})['answers'] || []
            [value].flatten.compact.map { |i| name_to_email[answers[i]] }.compact
        end

        status_by_email = {}
        neo4j_query(<<~END_OF_QUERY, :cycle_id => cycle[:id]).each do |row|
            MATCH (sw:SeatWish)-[:FOR_CYCLE]->(:SeatingCycle {id: $cycle_id})
            MATCH (sw)-[:BELONGS_TO_USER]->(u:User)
            RETURN u.email AS email, sw;
        END_OF_QUERY
            status_by_email[row['email']] = row['sw']
        end

        wishes = {}
        neo4j_query(<<~END_OF_QUERY, :prid => cycle[:poll_run_id]).each do |row|
            MATCH (u:User)<-[:RESPONSE_BY]-(prs:PollResponse)-[:RESPONSE_TO]->(:PollRun {id: $prid})
            RETURN u.email AS email, prs.response AS response;
        END_OF_QUERY
            email = row['email']
            next unless sus_emails.include?(email)
            response = JSON.parse(row['response'] || '{}')
            # Alle genannten Wunschpartner sind gleichberechtigt (kein 1./2./3.
            # Wunsch) - da an einem Tisch ohnehin nur 1 Nachbar möglich ist,
            # zählt ohnehin immer nur "trifft mindestens einer".
            wants = []
            avoids = []
            roles.each_with_index do |role, i|
                wants += answers_of.call(i, response[i.to_s]) if role == 'want'
                avoids += answers_of.call(i, response[i.to_s]) if role == 'avoid'
            end
            wants = wants.uniq.reject { |e| e == email }
            avoids = avoids.uniq.reject { |e| e == email }
            status = status_by_email[email] || {}
            wishes[email] = {
                :want1 => wants[0], :want1_status => status[:want1_status] || 'pending',
                :want2 => wants[1], :want2_status => status[:want2_status] || 'pending',
                :want3 => wants[2], :want3_status => status[:want3_status] || 'pending',
                :avoid1 => avoids[0], :avoid1_status => status[:avoid1_status] || 'pending',
            }
        end
        wishes
    end

    # Namen der Klassenleitung(en) für Anzeige/Fehlermeldungen.
    def sph_klassenleiter_names(klasse)
        (@@klassenleiter[klasse] || []).map { |sh| @@user_info[@@shorthands[sh]] }.compact.map { |u| u[:display_name_official] }
    end

    # Ein neuer Sitzplan entsteht auf einem dieser Wege (mode): 'wishes'
    # startet eine Wunschrunde (Umfrage an die Klasse); 'spread' (nach den
    # Vorgaben im Raum verteilt), 'manual' (von Hand) und 'random' (früher
    # „Zufällig würfeln“, für noch offene Pläne) legen nur einen offenen Zyklus
    # ohne Umfrage an - gewürfelt bzw. gesetzt wird im Browser.
    SPH_MODES = %w(wishes spread manual random)

    post '/api/sph_start_cycle' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :raum], :optional_keys => [:duration_days, :mode, :wish_form, :both_lists],
                                  :types => {:duration_days => Integer},
                                  :max_body_length => 64 * 1024, :max_string_length => 32 * 1024)
        klasse = data[:klasse]
        raum = data[:raum]
        mode = data[:mode] || 'wishes'
        assert(SPH_MODES.include?(mode), 'Unbekannter Weg.')
        # 'gender': statt bis zu drei beliebigen Wunschpartnern je einen Jungen
        # und ein Mädchen (Pflicht) und „nicht neben“ – nur für diese Runde.
        wish_form = data[:wish_form] || 'standard'
        assert(%w(standard gender).include?(wish_form), 'Unbekannte Form der Umfrage.')
        # Wen die Lehrkraft in beiden Listen zeigen will (Kinder, die sich
        # keinem Geschlecht zugehörig fühlen); fehlt die Angabe, alle ohne m/w.
        both_lists = nil
        if data[:both_lists]
            both_lists = (JSON.parse(data[:both_lists]) rescue nil)
            assert(both_lists.is_a?(Array) && both_lists.all? { |e| e.is_a?(String) }, 'Ungültige Auswahl.')
        end
        duration_days = data[:duration_days] || 4
        sph_fail!('Die Umfragedauer muss zwischen 1 und 60 Tagen liegen.') unless (1..60).include?(duration_days)
        lehrer = sitzplan_owner(klasse, raum) || ''
        if lehrer.empty?
            assert(sitzplan_allowed_rooms(klasse).include?(raum), 'Dieser Raum gehört nicht zur Klasse.')
            # Nur die Klassenleitung (oder Admin) darf eine Wunschrunde STARTEN -
            # sonst könnte jede Fachlehrkraft, die die Klasse aufruft, spontan eine
            # Umfrage an alle SuS auslösen. Das Verwalten (Wünsche, Paare, Regeln,
            # Plan erzeugen und speichern) ist ebenfalls der Klassenleitung
            # vorbehalten (sph_can_manage?).
            unless klassenleiter_for_klasse_or_admin_logged_in?(klasse)
                namen = sph_klassenleiter_names(klasse).join(', ')
                sph_fail!("Nur die Klassenleitung (#{namen.empty? ? 'nicht hinterlegt' : namen}) kann eine Sitzplatzwunsch-Umfrage starten.")
            end
        else
            # Im eigenen Fachraum: keine Wunschrunde, keine Verteilungslisten.
            assert(%w(manual random).include?(mode), 'Diesen Weg gibt es im Fachraum nicht.')
        end
        lehrer_prop = lehrer.empty? ? nil : lehrer
        sus_emails = @@schueler_for_klasse[klasse] || []
        sph_fail!('Für diese Klasse sind keine SuS hinterlegt.') if sus_emails.empty?

        existing = neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :raum => raum, :lehrer => lehrer)
            MATCH (sc:SeatingCycle {klasse: $klasse, raum: $raum})
            WHERE sc.saved_at IS NULL AND #{sph_scope_cond('sc')}
            RETURN sc
            ORDER BY sc.created_at DESC
            LIMIT 1;
        END_OF_QUERY

        if existing.size > 0
            sc = existing.first['sc']
            respond(:ok => true, :cycle_id => sc[:id], :poll_run_id => sc[:poll_run_id])
        else
            answers = sus_emails.map { |e| @@user_info[e][:display_name_official] }.sort
            items = [
                {'type' => 'checkbox', 'title' => 'Neben wem würdest du gerne sitzen? (bis zu 3 Personen, alle gleich wichtig)', 'answers' => answers, 'max_checks' => 3, 'hide_self' => true},
                {'type' => 'radio', 'title' => 'Neben wem möchtest du auf keinen Fall sitzen? (optional)', 'answers' => answers, 'hide_self' => true},
            ]
            if mode == 'wishes' && wish_form == 'gender'
                # In beiden Listen steht, wen die Lehrkraft angehakt hat (ohne
                # Angabe: wer weder als m noch als w eingetragen ist).
                in_both = lambda do |e|
                    both_lists ? both_lists.include?(e) : !%w(m w).include?(@@user_info[e][:geschlecht])
                end
                names_for = lambda do |g|
                    other = (%w(m w) - [g]).first
                    sus_emails.reject { |e| !in_both.call(e) && @@user_info[e][:geschlecht] == other }.map { |e| @@user_info[e][:display_name_official] }.sort
                end
                boys = names_for.call('m')
                girls = names_for.call('w')
                sph_fail!('In dieser Klasse ist kein Junge eingetragen – dann geht diese Form der Umfrage nicht.') if boys.empty?
                sph_fail!('In dieser Klasse ist kein Mädchen eingetragen – dann geht diese Form der Umfrage nicht.') if girls.empty?
                items = [
                    {'type' => 'radio', 'title' => 'Neben welchem Jungen würdest du gerne sitzen?', 'answers' => boys, 'required' => true, 'sph_role' => 'want', 'hide_self' => true},
                    {'type' => 'radio', 'title' => 'Neben welchem Mädchen würdest du gerne sitzen?', 'answers' => girls, 'required' => true, 'sph_role' => 'want', 'hide_self' => true},
                    {'type' => 'radio', 'title' => 'Neben wem möchtest du auf keinen Fall sitzen? (optional)', 'answers' => answers, 'sph_role' => 'avoid', 'hide_self' => true},
                ]
            end
            poll_id = RandomTag.generate(12)
            cycle_id = RandomTag.generate(12)
            poll_run_id = RandomTag.generate(12)
            timestamp = Time.now.to_i
            now_date = Date.today.strftime('%Y-%m-%d')
            now_time = Time.now.strftime('%H:%M')
            end_date = (Date.today + duration_days).strftime('%Y-%m-%d')

            # Vorgaben gelten, bis die Klassenleitung sie ändert: Jeder neue
            # Plan übernimmt den geltenden Stand (siehe sph_current_rules).
            # Bewusst je Klasse+Raum, da die Koordinaten fester Plätze
            # raumspezifisch sind.
            carry_over = sph_current_rules(klasse, raum, lehrer)

            if mode != 'wishes'
                neo4j_query_expect_one(<<~END_OF_QUERY, :session_email => @session_user[:email], :timestamp => timestamp, :id => cycle_id, :klasse => klasse, :raum => raum, :lehrer => lehrer_prop, :mode => mode, :forced_pairs => carry_over[:forced_pairs], :forbidden_pairs => carry_over[:forbidden_pairs], :fixed_rules => carry_over[:fixed_rules])
                    MATCH (a:User {email: $session_email})
                    CREATE (sc:SeatingCycle {id: $id, klasse: $klasse, raum: $raum, lehrer: $lehrer, mode: $mode, created_at: $timestamp, forced_pairs: $forced_pairs, forbidden_pairs: $forbidden_pairs, fixed_rules: $fixed_rules})
                    CREATE (sc)-[:STARTED_BY]->(a)
                    RETURN sc;
                END_OF_QUERY
                respond(:ok => true, :cycle_id => cycle_id)
                return
            end

            transaction do
                neo4j_query_expect_one(<<~END_OF_QUERY, :session_email => @session_user[:email], :timestamp => timestamp, :pid => poll_id, :title => "Sitzplatzwunsch #{klasse} (Raum #{raum})", :items => items.to_json)
                    MATCH (a:User {email: $session_email})
                    CREATE (p:Poll {id: $pid, title: $title, items: $items})
                    SET p.created = $timestamp
                    SET p.updated = $timestamp
                    CREATE (p)-[:ORGANIZED_BY]->(a)
                    RETURN p;
                END_OF_QUERY
                neo4j_query_expect_one(<<~END_OF_QUERY, :pid => poll_id, :prid => poll_run_id, :timestamp => timestamp, :items => items.to_json, :now_date => now_date, :now_time => now_time, :end_date => end_date)
                    MATCH (p:Poll {id: $pid})
                    CREATE (pr:PollRun {id: $prid, anonymous: false, start_date: $now_date, start_time: $now_time, end_date: $end_date, end_time: '23:59', visible: 'yes', items: $items})
                    SET pr.created = $timestamp
                    SET pr.updated = $timestamp
                    CREATE (pr)-[:RUNS]->(p)
                    RETURN pr;
                END_OF_QUERY
                neo4j_query(<<~END_OF_QUERY, :prid => poll_run_id, :emails => sus_emails)
                    MATCH (pr:PollRun {id: $prid})
                    WITH pr
                    MATCH (u:User)
                    WHERE u.email IN $emails
                    CREATE (u)-[:IS_PARTICIPANT]->(pr);
                END_OF_QUERY
                neo4j_query_expect_one(<<~END_OF_QUERY, :session_email => @session_user[:email], :timestamp => timestamp, :id => cycle_id, :klasse => klasse, :raum => raum, :pid => poll_id, :prid => poll_run_id, :forced_pairs => carry_over[:forced_pairs], :forbidden_pairs => carry_over[:forbidden_pairs], :fixed_rules => carry_over[:fixed_rules])
                    MATCH (a:User {email: $session_email})
                    CREATE (sc:SeatingCycle {id: $id, klasse: $klasse, raum: $raum, poll_id: $pid, poll_run_id: $prid, created_at: $timestamp, forced_pairs: $forced_pairs, forbidden_pairs: $forbidden_pairs, fixed_rules: $fixed_rules})
                    CREATE (sc)-[:STARTED_BY]->(a)
                    RETURN sc;
                END_OF_QUERY
            end
            respond(:ok => true, :cycle_id => cycle_id, :poll_run_id => poll_run_id)
        end
    end

    # Setzt das Enddatum/-zeit der zur Wunschrunde gehörenden Umfrage auf
    # "jetzt", damit sie sofort aus #{print_current_polls()} verschwindet.
    # Wird sowohl vom expliziten "Wunschrunde schließen"-Knopf als auch beim
    # Speichern eines Plans aufgerufen - ein gespeicherter/abgeschlossener
    # Zyklus darf NIE eine noch tagelang laufende Umfrage hinterlassen, sonst
    # sehen SuS nach dem Start einer neuen Runde plötzlich zwei gleichzeitig.
    def sph_close_poll_run!(poll_run_id)
        # Datum und Uhrzeit aus demselben Zeitpunkt: kurz nach Mitternacht läge
        # "vor einer Minute" sonst auf 23:59 des NEUEN Tages, und die Umfrage
        # wäre noch einen ganzen Tag offen.
        t = Time.now - 60
        end_s = t.strftime('%Y-%m-%dT%H:%M')
        # Nur eine noch laufende Umfrage schließen. Beim Speichern oder
        # Verwerfen einer Bearbeitung ist sie längst zu - ihr echtes Ende soll
        # dann erhalten bleiben.
        neo4j_query(<<~END_OF_QUERY, :prid => poll_run_id, :end_date => t.strftime('%Y-%m-%d'), :end_time => t.strftime('%H:%M'), :end_s => end_s)
            MATCH (pr:PollRun {id: $prid})
            WHERE pr.end_date + 'T' + pr.end_time > $end_s
            SET pr.end_date = $end_date
            SET pr.end_time = $end_time;
        END_OF_QUERY
    end

    post '/api/sph_close_wishes' do
        require_teacher!
        data = parse_request_data(:required_keys => [:cycle_id])
        rows = neo4j_query(<<~END_OF_QUERY, :id => data[:cycle_id])
            MATCH (sc:SeatingCycle {id: $id})
            RETURN sc;
        END_OF_QUERY
        assert(rows.size > 0, 'Zyklus nicht gefunden.')
        sc = rows.first['sc']
        require_sph_cycle_access!(sc)
        sph_close_poll_run!(sc[:poll_run_id])
        respond(:ok => true)
    end

    post '/api/sph_get_state' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :raum])
        klasse = data[:klasse]
        raum = data[:raum]
        lehrer = sph_scope!(klasse, raum)
        fachraum = !lehrer.empty?

        sus_emails = (@@schueler_for_klasse[klasse] || []).sort do |a, b|
            @@user_info[a][:last_name].downcase <=> @@user_info[b][:last_name].downcase
        end
        # Vor- und Nachname getrennt, damit die Sitzkarte sie in zwei Zeilen
        # setzen kann; nc_login für das Foto (wie im Shuffler).
        sus = sus_emails.map do |e|
            info = @@user_info[e]
            {:email => e, :display_name => info[:display_name_official],
             :first_name => info[:display_first_name] || info[:first_name],
             :last_name => info[:display_last_name] || info[:last_name],
             :nc_login => info[:nc_login], :geschlecht => info[:geschlecht]}
        end

        can_start_cycle = fachraum || klassenleiter_for_klasse_or_admin_logged_in?(klasse)
        klassenleiter_names = sph_klassenleiter_names(klasse)

        open_cycle = nil
        wishes = {}
        rows = neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :raum => raum, :lehrer => lehrer)
            MATCH (sc:SeatingCycle {klasse: $klasse, raum: $raum})
            WHERE sc.saved_at IS NULL AND #{sph_scope_cond('sc')}
            OPTIONAL MATCH (sc)-[:REOPENED_FROM]->(src:SeatingCycle)
            RETURN sc, src.saved_at AS reopened_from, src.seats AS reopened_seats, src.id AS reopened_id
            ORDER BY sc.created_at DESC
            LIMIT 1;
        END_OF_QUERY
        unless rows.empty?
            sc = rows.first['sc']
            # Gesetzt, wenn dieser offene Zyklus per "Bearbeiten" aus einem
            # gespeicherten Plan entstanden ist (Zeitstempel des Originals).
            # Dann ist es KEINE laufende Wunschrunde, sondern eine Bearbeitung -
            # die Oberfläche muss das anders benennen, sonst droht sie mit dem
            # Verlust von Wünschen, die in Wirklichkeit gar nicht betroffen sind.
            reopened_from = rows.first['reopened_from']
            # Die Sitzordnung des Originals ist der Ausgangspunkt der
            # Bearbeitung - die Lehrkraft will den bewährten Plan anpassen, nicht
            # bei einem leeren Raum anfangen.
            reopened_seats = rows.first['reopened_seats']
            pr_rows = neo4j_query(<<~END_OF_QUERY, :prid => sc[:poll_run_id])
                MATCH (pr:PollRun {id: $prid})
                RETURN pr;
            END_OF_QUERY
            pr = pr_rows.empty? ? nil : pr_rows.first['pr']
            now_s = DateTime.now.strftime('%Y-%m-%dT%H:%M:%S')
            wishes_open = pr && now_s >= "#{pr[:start_date]}T#{pr[:start_time]}:00" && now_s <= "#{pr[:end_date]}T#{pr[:end_time]}:00"
            open_cycle = {
                :id => sc[:id],
                :poll_run_id => sc[:poll_run_id],
                :start_date => pr && pr[:start_date],
                :start_time => pr && pr[:start_time],
                :end_date => pr && pr[:end_date],
                :end_time => pr && pr[:end_time],
                :wishes_open => !!wishes_open,
                # 'wishes', 'spread', 'manual', 'random' (siehe sph_start_cycle).
                # Ein gespeicherter Plan, der wieder bearbeitet wird, läuft im
                # Werkzeug, mit dem er entstanden ist - als wäre er nie
                # gespeichert worden; reopened_from/reopened_id sagen, welcher.
                :mode => reopened_from ? sph_base_mode(sc) : (sc[:mode] || 'wishes'),
                :base_mode => sph_base_mode(sc),
                :reopened_from => reopened_from,
                :reopened_id => rows.first['reopened_id'],
                # Ausgangspunkt: der bearbeitete Plan oder, im Fachraum, was der
                # Shuffler ausgelost hat (sph_adopt_shuffle).
                :seats => reopened_seats ? JSON.parse(reopened_seats) : (sc[:start_seats] ? JSON.parse(sc[:start_seats]) : nil),
                :from_shuffle => !reopened_from && !!sc[:start_seats],
                :forced_pairs => JSON.parse(sc[:forced_pairs] || '[]'),
                :forbidden_pairs => JSON.parse(sc[:forbidden_pairs] || '[]'),
                :fixed_rules => JSON.parse(sc[:fixed_rules] || '[]'),
            }
            wishes = sph_read_wishes(klasse, sc, pr ? JSON.parse(pr[:items]) : [])
        end

        # Der aktuell für SuS sichtbare Plan - wird angezeigt, solange keine
        # Runde offen ist.
        last_cycle = sph_saved_cycle_summary(klasse, raum, lehrer, nil)
        # Bezugsplan für die Fairness beim Würfeln (vorne/hinten-Rotation,
        # Vorrang für SuS, die zuletzt leer ausgingen): der Plan VOR dieser
        # Runde. Bei einer Bearbeitung ist das der Vorgänger des bearbeiteten
        # Plans - sonst würde der Plan beim Nachbessern gegen sich selbst
        # ausgeglichen, und wer darin seinen Wunsch bekam, würde beim
        # Neuwürfeln benachteiligt.
        saved_before = open_cycle && open_cycle[:reopened_from]
        previous_cycle = saved_before ? sph_saved_cycle_summary(klasse, raum, lehrer, saved_before) : last_cycle
        # Vorrang (👑) gibt es nur für Wünsche: Maßstab ist der letzte
        # gespeicherte Plan, in den Wünsche eingeflossen sind. Ein zufällig oder
        # von Hand gesetzter Plan dazwischen hat keine Wünsche und sagt deshalb
        # nichts darüber, wer zuletzt leer ausging.
        priority_cycle = sph_saved_cycle_summary(klasse, raum, lehrer, saved_before, true)

        # Im eigenen Fachraum plant die Lehrkraft für sich: ohne Wünsche und
        # ohne die Verteilungslisten der Klassenleitung.
        respond(:ok => true, :klasse => klasse, :raum => raum, :sus => sus, :fachraum => fachraum,
                :can_copy_class_rules => fachraum && sph_is_klassenleitung?(klasse),
                :can_start_cycle => can_start_cycle, :klassenleiter_names => klassenleiter_names,
                :open_cycle => open_cycle, :wishes => wishes, :last_cycle => last_cycle,
                :previous_cycle => previous_cycle, :priority_cycle => priority_cycle,
                :current_rules => sph_current_rules(klasse, raum, lehrer).transform_values { |v| JSON.parse(v) rescue [] },
                :rule_areas => sph_rule_areas(klasse, raum, lehrer),
                :rotate => sph_rotate?(klasse, raum, lehrer),
                :seating_groups => fachraum ? [] : sph_load_seating_groups(klasse))
    end

    # Verteilung im Raum: SuS auf derselben Liste werden im Raum verteilt. Die Listen
    # gehören zur Klasse (nicht zu einer Wunschrunde) und gelten, bis die
    # Klassenleitung sie ändert. Nur über require_sph_access! erreichbar und
    # nie Teil eines gespeicherten Plans, den andere Lehrkräfte oder SuS sehen.
    # Mitglieder, die die Klasse inzwischen verlassen haben, fallen weg.
    def sph_load_seating_groups(klasse)
        rows = neo4j_query(<<~END_OF_QUERY, :klasse => klasse)
            MATCH (g:SeatingGroups {klasse: $klasse})
            RETURN g.groups AS groups;
        END_OF_QUERY
        return [] if rows.empty? || rows.first['groups'].nil?
        sus_emails = @@schueler_for_klasse[klasse] || []
        groups = JSON.parse(rows.first['groups']) rescue []
        return [] unless groups.is_a?(Array)
        groups.select { |g| g.is_a?(Array) }.map { |g| g.select { |e| sus_emails.include?(e) }.uniq }
    end

    post '/api/sph_save_seating_groups' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :groups],
                                  :max_body_length => 64 * 1024, :max_string_length => 64 * 1024)
        klasse = data[:klasse]
        require_sph_access!(klasse)
        begin
            groups = JSON.parse(data[:groups])
        rescue JSON::ParserError
            assert(false, 'Ungültige Verteilungslisten.')
        end
        assert(groups.is_a?(Array) && groups.size <= 30 && groups.all? { |g| g.is_a?(Array) }, 'Ungültige Verteilungslisten.')
        # Nur SuS dieser Klasse, jede Person höchstens einmal je Liste.
        sus_emails = @@schueler_for_klasse[klasse] || []
        groups = groups.map { |g| g.select { |e| e.is_a?(String) && sus_emails.include?(e) }.uniq }
        neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :groups => groups.to_json, :ts => Time.now.to_i)
            MERGE (g:SeatingGroups {klasse: $klasse})
            SET g.groups = $groups
            SET g.updated = $ts;
        END_OF_QUERY
        respond(:ok => true, :groups => groups)
    end

    # Zuletzt gespeicherter Plan für Klasse+Raum - mit saved_before nur unter
    # den Plänen, die davor gespeichert wurden; mit with_wishes nur unter
    # Plänen aus einer Wunschrunde (auch deren spätere Änderungen).
    def sph_saved_cycle_summary(klasse, raum, lehrer, saved_before, with_wishes = false)
        rows = neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :raum => raum, :lehrer => lehrer, :before => saved_before || 2**62, :with_wishes => with_wishes)
            MATCH (sc:SeatingCycle {klasse: $klasse, raum: $raum})
            WHERE sc.saved_at IS NOT NULL AND sc.saved_at < $before AND #{sph_scope_cond('sc')}
              AND (NOT $with_wishes OR sc.poll_run_id IS NOT NULL)
            RETURN sc
            ORDER BY sc.saved_at DESC
            LIMIT 1;
        END_OF_QUERY
        return nil if rows.empty?
        sc = rows.first['sc']
        {
            :id => sc[:id],
            :saved_at => sc[:saved_at],
            :updated_at => sc[:updated_at],
            :seats => JSON.parse(sc[:seats] || '{}'),
            :unresolved => JSON.parse(sc[:unresolved] || '[]'),
            :satisfied_emails => JSON.parse(sc[:satisfied_emails] || '[]'),
        }
    end

    # Wunsch-freie Sicht auf einen GESPEICHERTEN Sitzplan für die Lehrkräfte
    # der Klasse (sitzplananzeige.html, auch zum Drucken). SuS sehen den Plan
    # im Dashboard nicht. Absichtlich getrennt von sph_get_state: liefert NUR
    # Namen + Plätze, nichts zu Wünschen/Paaren/Regeln.
    # Ohne cycle_id: der zuletzt gespeicherte Plan. Mit cycle_id: genau
    # dieser (frühere) Plan - für die Liste früherer Pläne.
    post '/api/sph_get_public_plan' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :raum], :optional_keys => [:cycle_id])
        klasse = data[:klasse]
        raum = data[:raum]
        assert(sph_can_view?(klasse), 'Kein Zugriff auf den Sitzplan dieser Klasse.')
        # Im eigenen Fachraum der eigene Plan, sonst der der Klasse.
        lehrer = sitzplan_owner(klasse, raum) || ''

        if data[:cycle_id]
            rows = neo4j_query(<<~END_OF_QUERY, :id => data[:cycle_id], :klasse => klasse, :raum => raum, :lehrer => lehrer)
                MATCH (sc:SeatingCycle {id: $id, klasse: $klasse, raum: $raum})
                WHERE sc.saved_at IS NOT NULL AND #{sph_scope_cond('sc')}
                RETURN sc;
            END_OF_QUERY
        else
            rows = neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :raum => raum, :lehrer => lehrer)
                MATCH (sc:SeatingCycle {klasse: $klasse, raum: $raum})
                WHERE sc.saved_at IS NOT NULL AND #{sph_scope_cond('sc')}
                RETURN sc
                ORDER BY sc.saved_at DESC
                LIMIT 1;
            END_OF_QUERY
        end
        if rows.empty?
            respond(:ok => true, :klasse => klasse, :raum => raum, :saved_at => nil, :places => [])
        else
            sc = rows.first['sc']
            seats_by_email = JSON.parse(sc[:seats] || '{}')
            places = seats_by_email.map do |email, idx|
                info = @@user_info[email]
                next nil unless info
                {:display_name => info[:display_name_official],
                 :first_name => info[:display_first_name] || info[:first_name],
                 :last_name => info[:display_last_name] || info[:last_name],
                 :nc_login => info[:nc_login], :seat_index => idx}
            end.compact
            respond(:ok => true, :klasse => klasse, :raum => raum, :saved_at => sc[:saved_at],
                    :updated_at => sc[:updated_at], :places => places)
        end
    end

    post '/api/sph_set_wish_status' do
        require_teacher!
        data = parse_request_data(:required_keys => [:cycle_id, :email, :slot, :status])
        assert(['want1_status', 'want2_status', 'want3_status', 'avoid1_status'].include?(data[:slot]), 'Unbekannter Wunsch-Slot.')
        # Wünsche gelten automatisch ("pending" zählt also wie ein normaler,
        # aktiver Wunsch) - nur "rejected" nimmt einen Wunsch aus der Planung.
        assert(['pending', 'rejected'].include?(data[:status]), 'Unbekannter Status.')
        rows = neo4j_query(<<~END_OF_QUERY, :id => data[:cycle_id])
            MATCH (sc:SeatingCycle {id: $id})
            RETURN sc;
        END_OF_QUERY
        assert(rows.size > 0, 'Zyklus nicht gefunden.')
        sc = rows.first['sc']
        require_sph_cycle_access!(sc)
        slot = data[:slot]
        neo4j_query(<<~END_OF_QUERY, :cycle_id => data[:cycle_id], :email => data[:email], :status => data[:status])
            MATCH (sc:SeatingCycle {id: $cycle_id})
            MATCH (u:User {email: $email})
            MERGE (u)<-[:BELONGS_TO_USER]-(sw:SeatWish)-[:FOR_CYCLE]->(sc)
            SET sw.#{slot} = $status;
        END_OF_QUERY
        respond(:ok => true)
    end

    def sph_load_cycle_for_edit!(cycle_id)
        rows = neo4j_query(<<~END_OF_QUERY, :id => cycle_id)
            MATCH (sc:SeatingCycle {id: $id})
            RETURN sc;
        END_OF_QUERY
        assert(rows.size > 0, 'Zyklus nicht gefunden.')
        sc = rows.first['sc']
        require_sph_cycle_access!(sc)
        sc
    end

    # Vorgaben (Zwangspaare, Verbote, feste Plätze) gelten für Klasse+Raum,
    # bis die Klassenleitung sie ändert - auch wenn der Plan, in dem sie
    # geändert wurden, danach verworfen wird. Deshalb nach jeder Änderung den
    # Stand des Zyklus in SeatingRules merken; neue Pläne starten von dort.
    def sph_remember_rules!(cycle_id)
        neo4j_query(<<~END_OF_QUERY, :id => cycle_id)
            MATCH (sc:SeatingCycle {id: $id})
            MERGE (r:SeatingRules {key: sc.klasse + '/' + sc.raum + coalesce('/' + sc.lehrer, '')})
            SET r.forced_pairs = sc.forced_pairs
            SET r.forbidden_pairs = sc.forbidden_pairs
            SET r.fixed_rules = sc.fixed_rules;
        END_OF_QUERY
    end

    # Die geltenden Vorgaben für Klasse+Raum: zuletzt geänderter Stand, sonst
    # der des zuletzt gespeicherten Plans (Pläne aus der Zeit davor).
    def sph_current_rules(klasse, raum, lehrer)
        rows = neo4j_query(<<~END_OF_QUERY, :key => sph_rules_key(klasse, raum, lehrer))
            MATCH (r:SeatingRules {key: $key})
            RETURN r;
        END_OF_QUERY
        source = rows.empty? ? nil : rows.first['r']
        # Der Knoten kann auch nur die Schalter je Werkzeug enthalten (areas).
        if source.nil? || source[:forced_pairs].nil?
            last_rows = neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :raum => raum, :lehrer => lehrer)
                MATCH (sc:SeatingCycle {klasse: $klasse, raum: $raum})
                WHERE sc.saved_at IS NOT NULL AND #{sph_scope_cond('sc')}
                RETURN sc
                ORDER BY sc.saved_at DESC
                LIMIT 1;
            END_OF_QUERY
            source = last_rows.empty? ? {} : last_rows.first['sc']
        end
        {
            :forced_pairs => source[:forced_pairs] || '[]',
            :forbidden_pairs => source[:forbidden_pairs] || '[]',
            :fixed_rules => source[:fixed_rules] || '[]',
        }
    end

    # Ziel einer Änderung an den Vorgaben: der offene Plan (cycle_id) oder,
    # ohne offenen Plan, direkt die geltenden Vorgaben von Klasse+Raum - so
    # lassen sich Vorgaben auch ohne Wunschrunde oder neuen Plan pflegen.
    # Liefert das Ziel und die Vorgaben (JSON-Texte) wie in einem Zyklus.
    def sph_rules_target!(data)
        if data[:cycle_id]
            sc = sph_load_cycle_for_edit!(data[:cycle_id])
            rules = {:forced_pairs => sc[:forced_pairs] || '[]', :forbidden_pairs => sc[:forbidden_pairs] || '[]',
                     :fixed_rules => sc[:fixed_rules] || '[]'}
            return [{:cycle_id => sc[:id]}, rules]
        end
        klasse = data[:klasse]
        raum = data[:raum]
        assert(klasse.is_a?(String) && raum.is_a?(String), 'Klasse und Raum fehlen.')
        lehrer = sph_scope!(klasse, raum)
        [{:klasse => klasse, :raum => raum, :lehrer => lehrer}, sph_current_rules(klasse, raum, lehrer)]
    end

    SPH_RULE_PROPS = [:forced_pairs, :forbidden_pairs, :fixed_rules]

    # Klassenleitung dieser Klasse - selbst, nicht nur als Admin.
    def sph_is_klassenleitung?(klasse)
        teacher_logged_in? && (@@klassenleiter[klasse] || []).include?(@session_user[:shorthand])
    end

    # Die Bereiche „vorne“, „hinten“, „links“, „rechts“ in einer Bestuhlung,
    # wie sie area_for_rule in sitzplanhelfer.html berechnet.
    def sph_named_areas(seats)
        return {} unless seats.is_a?(Array) && !seats.empty?
        w = [seats.map { |s| s[0] + 1 }.max, 1].max
        h = [seats.map { |s| s[1] + 1 }.max, 1].max
        mid_x = (w - 1) / 2.0
        mid_y = (h - 1) / 2.0
        rows = seats.map { |s| s[1] }.uniq.sort
        areas = {
            'front' => [[0, w - 1], [rows[0], rows[[1, rows.size - 1].min]]],
            'back' => [[0, w - 1], [mid_y.ceil, h - 1]],
            'left' => [[0, mid_x.floor], [0, h - 1]],
            'right' => [[mid_x.ceil, w - 1], [0, h - 1]],
        }
        # Vorgaben sind ganze Zahlen; halbe Positionen passen nicht dazu.
        areas.select { |_, r| r.flatten.all? { |v| v == v.to_i } }.transform_values { |r| r.map { |a| a.map(&:to_i) } }
    end

    # Im eigenen Fachraum: Wer dort unterrichtet und zugleich Klassenleitung
    # der Klasse ist, darf die eigenen Vorgaben aus dem Klassenraum als Kopie
    # übernehmen - sonst niemand, auch kein Admin, denn sie können
    # vertrauliche Absprachen enthalten. Übernommen werden Paare und Bereiche
    # (vorne, hinten …), umgerechnet auf die eigenen Tische; genaue Plätze
    # nicht, weil sie zu den Tischen des Klassenraums gehören. Was im
    # Fachraum schon festgelegt ist, bleibt. Danach sind beide getrennt.
    post '/api/sph_copy_class_rules' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :raum])
        klasse = data[:klasse]
        raum = data[:raum]
        lehrer = sph_scope!(klasse, raum)
        assert(!lehrer.empty? && sph_is_klassenleitung?(klasse), 'Nur die Klassenleitung kann ihre Vorgaben in den eigenen Fachraum übernehmen.')
        open = neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :raum => raum, :lehrer => lehrer)
            MATCH (sc:SeatingCycle {klasse: $klasse, raum: $raum})
            WHERE sc.saved_at IS NULL AND #{sph_scope_cond('sc')}
            RETURN sc
            ORDER BY sc.created_at DESC
            LIMIT 1;
        END_OF_QUERY
        if open.empty?
            target = {:klasse => klasse, :raum => raum, :lehrer => lehrer}
            rules = sph_current_rules(klasse, raum, lehrer)
        else
            sc = open.first['sc']
            target = {:cycle_id => sc[:id]}
            rules = {:forced_pairs => sc[:forced_pairs] || '[]', :forbidden_pairs => sc[:forbidden_pairs] || '[]',
                     :fixed_rules => sc[:fixed_rules] || '[]'}
        end
        own = rules.transform_values { |v| JSON.parse(v) rescue [] }
        target_areas = sph_named_areas(SitzplanDaten.teacher_room(raum, lehrer))
        sus_emails = @@schueler_for_klasse[klasse] || []
        counts = {:pairs => 0, :areas => 0, :skipped => 0, :kept => 0}
        klassenraeume_for_klasse(klasse).each do |kr|
            source = sph_current_rules(klasse, kr, '').transform_values { |v| JSON.parse(v) rescue [] }
            [[:forced_pairs, :forbidden_pairs], [:forbidden_pairs, :forced_pairs]].each do |prop, other|
                source[prop].each do |p|
                    next unless p.is_a?(Array) && p.size == 2 && p.all? { |e| sus_emails.include?(e) }
                    next if own[prop].any? { |q| q.sort == p.sort }
                    if own[other].any? { |q| q.sort == p.sort }
                        counts[:kept] += 1
                        next
                    end
                    own[prop] << p
                    counts[:pairs] += 1
                end
            end
            source_areas = sph_named_areas(SitzplanDaten.room(kr))
            source[:fixed_rules].each do |r|
                next unless r.is_a?(Array) && r.size == 3 && sus_emails.include?(r[0])
                if r[1][0] == r[1][1] && r[2][0] == r[2][1]
                    counts[:skipped] += 1
                    next
                end
                name = source_areas.keys.find { |k| source_areas[k] == [r[1], r[2]] }
                if name.nil? || target_areas[name].nil?
                    counts[:skipped] += 1
                    next
                end
                if own[:fixed_rules].any? { |o| o[0] == r[0] }
                    counts[:kept] += 1
                    next
                end
                own[:fixed_rules] << [r[0]] + target_areas[name]
                counts[:areas] += 1
            end
        end
        SPH_RULE_PROPS.each do |prop|
            sph_write_rule!(target, rules, prop, own[prop])
            rules = rules.merge(prop => own[prop].to_json)
        end
        respond({:ok => true}.merge(counts))
    end

    # Wer den Shuffler eines Raums nutzt, darf sein Ergebnis als Plan
    # übernehmen: im eigenen Fachraum die Lehrkraft, im Klassenraum die
    # Klassenleitung (wie beim Start eines Plans, siehe sph_start_cycle).
    def sph_can_adopt_shuffle?(klasse, raum)
        return false unless teacher_logged_in?
        return true if sitzplan_owner(klasse, raum)
        sitzplan_allowed_rooms(klasse).include?(raum) && klassenleiter_for_klasse_or_admin_logged_in?(klasse)
    end

    # Was der Shuffler ausgelost hat, wird ein offener Plan, den die
    # Lehrkraft von Hand nachbessert und dann speichert. Ist schon ein neuer
    # Plan offen, ersetzt ihn das Ergebnis erst nach Rückfrage (replace:
    # 'yes'); eine laufende Wunschrunde und die Bearbeitung eines
    # gespeicherten Plans bleiben unangetastet.
    post '/api/sph_adopt_shuffle' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :raum, :seats], :optional_keys => [:replace],
                                  :max_body_length => 64 * 1024, :max_string_length => 64 * 1024)
        klasse = data[:klasse]
        raum = data[:raum]
        assert(sph_can_adopt_shuffle?(klasse, raum), 'Kein Zugriff auf diesen Sitzplan.')
        lehrer = sitzplan_owner(klasse, raum) || ''
        room_seats = sitzplan_seats_for(klasse, raum) || []
        begin
            seats = JSON.parse(data[:seats])
        rescue JSON::ParserError
            assert(false, 'Ungültige Plandaten.')
        end
        assert(seats.is_a?(Hash), 'Ungültige Plandaten.')
        sus_emails = @@schueler_for_klasse[klasse] || []
        seats = seats.select { |email, idx| sus_emails.include?(email) && idx.is_a?(Integer) && idx >= 0 && idx < room_seats.size }
        assert(!seats.empty? && seats.values.uniq.size == seats.size, 'Ungültige Plandaten.')
        open = neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :raum => raum, :lehrer => lehrer)
            MATCH (sc:SeatingCycle {klasse: $klasse, raum: $raum})
            WHERE sc.saved_at IS NULL AND #{sph_scope_cond('sc')}
            OPTIONAL MATCH (sc)-[:REOPENED_FROM]->(src:SeatingCycle)
            RETURN sc, src.id AS src_id
            ORDER BY sc.created_at DESC
            LIMIT 1;
        END_OF_QUERY
        if open.empty?
            rules = sph_current_rules(klasse, raum, lehrer)
            neo4j_query_expect_one(<<~END_OF_QUERY, rules.merge(:session_email => @session_user[:email], :timestamp => Time.now.to_i, :id => RandomTag.generate(12), :klasse => klasse, :raum => raum, :lehrer => lehrer.empty? ? nil : lehrer, :start_seats => seats.to_json))
                MATCH (a:User {email: $session_email})
                CREATE (sc:SeatingCycle {id: $id, klasse: $klasse, raum: $raum, lehrer: $lehrer, mode: 'manual', created_at: $timestamp, start_seats: $start_seats, forced_pairs: $forced_pairs, forbidden_pairs: $forbidden_pairs, fixed_rules: $fixed_rules})
                CREATE (sc)-[:STARTED_BY]->(a)
                RETURN sc;
            END_OF_QUERY
        else
            # Kein Fehler, sondern ein Hinweis: Der Shuffler zeigt ihn an.
            blocked = if open.first['src_id']
                'Du bearbeitest dort gerade einen gespeicherten Sitzplan. Speichere oder verwirf ihn zuerst im Sitzplanhelfer.'
            elsif open.first['sc'][:poll_run_id]
                'In diesem Raum läuft gerade eine Wunschrunde. Speichere oder verwirf deren Plan zuerst im Sitzplanhelfer.'
            end
            if blocked
                respond(:ok => false, :error => blocked)
                return
            end
            unless data[:replace] == 'yes'
                respond(:ok => true, :needs_confirm => true)
                return
            end
            neo4j_query(<<~END_OF_QUERY, :id => open.first['sc'][:id], :start_seats => seats.to_json)
                MATCH (sc:SeatingCycle {id: $id})
                SET sc.mode = 'manual', sc.start_seats = $start_seats;
            END_OF_QUERY
        end
        respond(:ok => true)
    end

    def sph_write_rule!(target, rules, prop, value)
        assert(SPH_RULE_PROPS.include?(prop), 'Unbekannte Vorgabe.')
        if target[:cycle_id]
            neo4j_query(<<~END_OF_QUERY, :id => target[:cycle_id], :value => value.to_json)
                MATCH (sc:SeatingCycle {id: $id})
                SET sc.#{prop} = $value;
            END_OF_QUERY
            sph_remember_rules!(target[:cycle_id])
        else
            rules = rules.merge(prop => value.to_json)
            neo4j_query(<<~END_OF_QUERY, :key => sph_rules_key(target[:klasse], target[:raum], target[:lehrer]), :fp => rules[:forced_pairs], :fb => rules[:forbidden_pairs], :fr => rules[:fixed_rules])
                MERGE (r:SeatingRules {key: $key})
                SET r.forced_pairs = $fp
                SET r.forbidden_pairs = $fb
                SET r.fixed_rules = $fr;
            END_OF_QUERY
        end
    end

    # Mit welchem Werkzeug ist ein Plan entstanden? Ältere Pläne haben kein
    # mode: mit Umfrage war es eine Wunschrunde, sonst von Hand („Verteilen“).
    def sph_base_mode(sc)
        sc[:mode] || (sc[:poll_run_id] ? 'wishes' : 'manual')
    end

    # Welche Bereiche der Vorgaben nutzt welches Werkzeug? Die Vorgaben selbst
    # gelten für alle; je Werkzeug lassen sich Paare, feste Plätze und die
    # Verteilung im Raum ein- und ausschalten, ohne sie zu löschen. Fehlt ein
    # Eintrag, ist der Bereich eingeschaltet.
    SPH_AREA_MODES = %w(manual spread wishes random)
    SPH_AREAS = %w(pairs fixed spread)

    def sph_rule_areas(klasse, raum, lehrer)
        rows = neo4j_query(<<~END_OF_QUERY, :key => sph_rules_key(klasse, raum, lehrer))
            MATCH (r:SeatingRules {key: $key})
            RETURN r.areas AS areas;
        END_OF_QUERY
        areas = rows.empty? ? nil : (JSON.parse(rows.first['areas'] || '{}') rescue nil)
        areas.is_a?(Hash) ? areas : {}
    end

    post '/api/sph_set_rule_area' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :raum, :mode, :area, :active])
        klasse = data[:klasse]
        raum = data[:raum]
        lehrer = sph_scope!(klasse, raum)
        assert(SPH_AREA_MODES.include?(data[:mode]) && SPH_AREAS.include?(data[:area]) && %w(yes no).include?(data[:active]),
               'Ungültige Einstellung.')
        areas = sph_rule_areas(klasse, raum, lehrer)
        areas[data[:mode]] = {} unless areas[data[:mode]].is_a?(Hash)
        areas[data[:mode]][data[:area]] = data[:active] == 'yes'
        neo4j_query(<<~END_OF_QUERY, :key => sph_rules_key(klasse, raum, lehrer), :areas => areas.to_json)
            MERGE (r:SeatingRules {key: $key})
            SET r.areas = $areas;
        END_OF_QUERY
        respond(:ok => true, :areas => areas)
    end

    # „Vorne und hinten tauschen“ bei „Im Raum verteilen“: ein Schalter je
    # Klasse+Raum (im Fachraum je Lehrkraft). Fehlt er, ist er aus – bei
    # niemandem ändert sich etwas, bis er bewusst eingeschaltet wird.
    def sph_rotate?(klasse, raum, lehrer)
        rows = neo4j_query(<<~END_OF_QUERY, :key => sph_rules_key(klasse, raum, lehrer))
            MATCH (r:SeatingRules {key: $key})
            RETURN r.rotate AS rotate;
        END_OF_QUERY
        !rows.empty? && rows.first['rotate'] == true
    end

    post '/api/sph_set_rotate' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :raum, :active])
        klasse = data[:klasse]
        raum = data[:raum]
        lehrer = sph_scope!(klasse, raum)
        assert(%w(yes no).include?(data[:active]), 'Ungültige Einstellung.')
        neo4j_query(<<~END_OF_QUERY, :key => sph_rules_key(klasse, raum, lehrer), :rotate => data[:active] == 'yes')
            MERGE (r:SeatingRules {key: $key})
            SET r.rotate = $rotate;
        END_OF_QUERY
        respond(:ok => true, :rotate => data[:active] == 'yes')
    end

    post '/api/sph_set_pair' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email_a, :email_b, :kind], :optional_keys => [:cycle_id, :klasse, :raum])
        assert(['forced', 'forbidden'].include?(data[:kind]), 'Unbekannte Paar-Art.')
        target, sc = sph_rules_target!(data)
        prop = data[:kind] == 'forced' ? :forced_pairs : :forbidden_pairs
        other_prop = data[:kind] == 'forced' ? :forbidden_pairs : :forced_pairs
        wanted_pair = [data[:email_a], data[:email_b]].sort
        # Ein Paar darf nie gleichzeitig Zwangs- UND Verbotspaar sein - das
        # wäre ein direkter Widerspruch der Lehrkraft mit sich selbst.
        other_pairs = JSON.parse(sc[other_prop] || '[]')
        name_a = (@@user_info[data[:email_a]] || {})[:display_name_official] || data[:email_a]
        name_b = (@@user_info[data[:email_b]] || {})[:display_name_official] || data[:email_b]
        if other_pairs.any? { |p| p.sort == wanted_pair }
            sph_fail!("#{name_a} und #{name_b} sind bereits als " \
                      "\"#{data[:kind] == 'forced' ? 'darf nicht zusammensitzen' : 'muss zusammensitzen'}\" gesetzt - " \
                      "bitte das zuerst entfernen.")
        end
        # Ein Verbotspaar widerspricht sich auch, wenn beide bereits über
        # exakte feste Plätze (siehe sph_set_fixed_rule) zu Tischnachbarn
        # gemacht wurden - genau der umgekehrte Fall zur Prüfung dort.
        if data[:kind] == 'forbidden'
            fixed = JSON.parse(sc[:fixed_rules] || '[]')
            rule_a = fixed.find { |r| r[0] == data[:email_a] && r[1][0] == r[1][1] && r[2][0] == r[2][1] }
            rule_b = fixed.find { |r| r[0] == data[:email_b] && r[1][0] == r[1][1] && r[2][0] == r[2][1] }
            if rule_a && rule_b && rule_a[2][0] == rule_b[2][0] && (rule_a[1][0] - rule_b[1][0]).abs == 1
                sph_fail!("#{name_a} und #{name_b} sitzen bereits über feste Plätze nebeneinander - " \
                          "bitte zuerst einen der beiden festen Plätze entfernen.")
            end
        end
        pairs = JSON.parse(sc[prop] || '[]')
        pairs << [data[:email_a], data[:email_b]] unless pairs.any? { |p| p.sort == wanted_pair }
        sph_write_rule!(target, sc, prop, pairs)
        respond(:ok => true, :pairs => pairs)
    end

    post '/api/sph_remove_pair' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email_a, :email_b, :kind], :optional_keys => [:cycle_id, :klasse, :raum])
        assert(['forced', 'forbidden'].include?(data[:kind]), 'Unbekannte Paar-Art.')
        target, sc = sph_rules_target!(data)
        prop = data[:kind] == 'forced' ? :forced_pairs : :forbidden_pairs
        pairs = JSON.parse(sc[prop] || '[]')
        pairs.reject! { |p| p.sort == [data[:email_a], data[:email_b]].sort }
        sph_write_rule!(target, sc, prop, pairs)
        respond(:ok => true, :pairs => pairs)
    end

    post '/api/sph_set_fixed_rule' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email, :x_min, :x_max, :y_min, :y_max], :optional_keys => [:cycle_id, :klasse, :raum],
                                  :types => {:x_min => Integer, :x_max => Integer, :y_min => Integer, :y_max => Integer})
        target, sc = sph_rules_target!(data)
        rules = JSON.parse(sc[:fixed_rules] || '[]')
        # Ein exakter Platz (x_min == x_max und y_min == y_max, siehe
        # sitzplanhelfer.html/#sph_rule_seatmap) ist physisch nur einer Person
        # zuweisbar - anders als eine grobe Bereichsvorgabe (z. B. "vorne"),
        # die für mehrere SuS gleichzeitig gelten darf.
        if data[:x_min] == data[:x_max] && data[:y_min] == data[:y_max]
            conflict = rules.find { |r| r[0] != data[:email] && r[1] == [data[:x_min], data[:x_max]] && r[2] == [data[:y_min], data[:y_max]] }
            if conflict
                conflict_name = (@@user_info[conflict[0]] || {})[:display_name_official] || conflict[0]
                sph_fail!("Dieser Platz ist bereits #{conflict_name} fest zugewiesen - bitte das zuerst entfernen.")
            end
            # Genauso widersprüchlich: der Nachbarplatz ist bereits fest an
            # jemanden vergeben, mit dem diese Person als Verbotspaar
            # ("dürfen nicht zusammensitzen") markiert ist - umgekehrter Fall
            # zur Prüfung in sph_set_pair.
            neighbor_rule = rules.find { |r| r[0] != data[:email] && r[1][0] == r[1][1] && r[2][0] == r[2][1] && r[2][0] == data[:y_min] && (r[1][0] - data[:x_min]).abs == 1 }
            if neighbor_rule
                forbidden_pairs = JSON.parse(sc[:forbidden_pairs] || '[]')
                if forbidden_pairs.any? { |p| p.sort == [data[:email], neighbor_rule[0]].sort }
                    neighbor_name = (@@user_info[neighbor_rule[0]] || {})[:display_name_official] || neighbor_rule[0]
                    sph_fail!("#{neighbor_name} sitzt bereits fest auf dem Nachbarplatz, ist aber als \"dürfen nicht zusammensitzen\" markiert - bitte das zuerst entfernen.")
                end
            end
        end
        rules.reject! { |r| r[0] == data[:email] }
        rules << [data[:email], [data[:x_min], data[:x_max]], [data[:y_min], data[:y_max]]]
        sph_write_rule!(target, sc, :fixed_rules, rules)
        respond(:ok => true, :rules => rules)
    end

    post '/api/sph_remove_fixed_rule' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email], :optional_keys => [:cycle_id, :klasse, :raum])
        target, sc = sph_rules_target!(data)
        rules = JSON.parse(sc[:fixed_rules] || '[]')
        rules.reject! { |r| r[0] == data[:email] }
        sph_write_rule!(target, sc, :fixed_rules, rules)
        respond(:ok => true, :rules => rules)
    end

    # Verwirft einen noch offenen (nicht gespeicherten) Zyklus komplett - für
    # "das wollte ich so nicht, nochmal von vorne". Anders als sph_delete_cycle
    # (nur für bereits gespeicherte Pläne) gibt es sonst keinen Weg, einen
    # begonnenen Zyklus loszuwerden: sph_start_cycle liefert für dieselbe
    # Klasse+Raum immer denselben offenen Zyklus zurück, solange er nicht
    # gespeichert ist. Poll/PollRun bleiben unangetastet (werden bei
    # sph_reopen_saved_cycle mit dem Ursprungsplan geteilt, dürfen also nicht
    # mitgelöscht werden).
    post '/api/sph_discard_open_cycle' do
        require_teacher!
        data = parse_request_data(:required_keys => [:cycle_id])
        sc = sph_load_cycle_for_edit!(data[:cycle_id])
        assert(sc[:saved_at].nil?, 'Nur eine noch offene (nicht gespeicherte) Wunschrunde kann verworfen werden.')
        # Erst die Umfrage schließen, dann den Zyklus löschen: sonst bliebe eine
        # Umfrage ohne zugehörigen Zyklus tagelang bei den SuS sichtbar, deren
        # Antworten nirgends mehr ankommen - und beim Start der nächsten Runde
        # sähen sie zwei gleichzeitig. Bei einem per sph_reopen_saved_cycle
        # geöffneten Zyklus ist die Umfrage ohnehin längst geschlossen, ein
        # erneutes Schließen ändert dort nichts.
        sph_close_poll_run!(sc[:poll_run_id])
        neo4j_query(<<~END_OF_QUERY, :id => data[:cycle_id])
            MATCH (sc:SeatingCycle {id: $id})
            OPTIONAL MATCH (sw:SeatWish)-[:FOR_CYCLE]->(sc)
            DETACH DELETE sw, sc;
        END_OF_QUERY
        respond(:ok => true)
    end

    post '/api/sph_save_cycle' do
        require_teacher!
        data = parse_request_data(:required_keys => [:cycle_id, :seats, :unresolved],
                                  :optional_keys => [:satisfied_emails],
                                  :max_body_length => 256 * 1024, :max_string_length => 256 * 1024)
        sc = sph_load_cycle_for_edit!(data[:cycle_id])
        # Doppelklick oder ein zweites, veraltetes Browserfenster würde sonst
        # einen bereits gespeicherten Plan nachträglich überschreiben.
        sph_fail!('Dieser Sitzplan wurde bereits gespeichert. Bitte die Seite neu laden.') if sc[:saved_at]
        # Die drei JSON-Felder kommen roh vom Client. Ungeprüft abgelegt würde
        # kaputtes JSON später JEDE Anzeige dieses Plans mit einem Fehler
        # abbrechen lassen - auch die der SuS -, und fremde E-Mail-Adressen im
        # seats-Feld würden Namen aus anderen Klassen in die SuS-Ansicht
        # tragen. Deshalb einmal parsen, auf SuS dieser Klasse beschränken und
        # neu serialisiert speichern.
        begin
            seats = JSON.parse(data[:seats])
            unresolved = JSON.parse(data[:unresolved])
            satisfied = JSON.parse(data[:satisfied_emails] || '[]')
        rescue JSON::ParserError
            assert(false, 'Ungültige Plandaten.')
        end
        assert(seats.is_a?(Hash) && unresolved.is_a?(Array) && satisfied.is_a?(Array), 'Ungültige Plandaten.')
        sus_emails = @@schueler_for_klasse[sc[:klasse]] || []
        seats = seats.select { |email, idx| sus_emails.include?(email) && idx.is_a?(Integer) }
        satisfied = satisfied.select { |email| sus_emails.include?(email) }
        unresolved = unresolved.select { |f| f.is_a?(Hash) && sus_emails.include?(f['email']) }
        sph_close_poll_run!(sc[:poll_run_id])
        timestamp = Time.now.to_i
        params = {:id => data[:cycle_id], :seats => seats.to_json, :unresolved => unresolved.to_json,
                  :satisfied_emails => satisfied.to_json, :timestamp => timestamp}
        source = neo4j_query(<<~END_OF_QUERY, :id => data[:cycle_id])
            MATCH (:SeatingCycle {id: $id})-[:REOPENED_FROM]->(src:SeatingCycle)
            WHERE src.saved_at IS NOT NULL
            RETURN src.id AS src_id;
        END_OF_QUERY
        unless source.empty?
            # Ein wieder geöffneter Plan wird an seiner alten Stelle
            # gespeichert: Der bearbeitete Plan bekommt Sitzordnung, Vorgaben
            # und Wunsch-Ablehnungen der Bearbeitung, behält aber seinen Platz
            # in der Liste (saved_at) und merkt sich, wann er geändert wurde.
            # Die Bearbeitungskopie verschwindet danach.
            params[:src_id] = source.first['src_id']
            transaction do
                neo4j_query(<<~END_OF_QUERY, params)
                    MATCH (sc:SeatingCycle {id: $id})
                    MATCH (src:SeatingCycle {id: $src_id})
                    SET src.seats = $seats
                    SET src.unresolved = $unresolved
                    SET src.satisfied_emails = $satisfied_emails
                    SET src.forced_pairs = sc.forced_pairs
                    SET src.forbidden_pairs = sc.forbidden_pairs
                    SET src.fixed_rules = sc.fixed_rules
                    SET src.updated_at = $timestamp;
                END_OF_QUERY
                neo4j_query(<<~END_OF_QUERY, params)
                    MATCH (sw:SeatWish)-[:FOR_CYCLE]->(:SeatingCycle {id: $src_id})
                    DETACH DELETE sw;
                END_OF_QUERY
                neo4j_query(<<~END_OF_QUERY, params)
                    MATCH (sw:SeatWish)-[r:FOR_CYCLE]->(:SeatingCycle {id: $id})
                    MATCH (src:SeatingCycle {id: $src_id})
                    CREATE (sw)-[:FOR_CYCLE]->(src)
                    DELETE r;
                END_OF_QUERY
                neo4j_query(<<~END_OF_QUERY, params)
                    MATCH (sc:SeatingCycle {id: $id})
                    DETACH DELETE sc;
                END_OF_QUERY
            end
            respond(:ok => true, :cycle_id => params[:src_id], :overwritten => true)
            return
        end
        neo4j_query(<<~END_OF_QUERY, params)
            MATCH (sc:SeatingCycle {id: $id})
            SET sc.seats = $seats
            SET sc.unresolved = $unresolved
            SET sc.satisfied_emails = $satisfied_emails
            SET sc.saved_at = $timestamp;
        END_OF_QUERY
        respond(:ok => true, :cycle_id => data[:cycle_id], :overwritten => false)
    end

    # Liste aller GESPEICHERTEN Sitzpläne für Klasse+Raum, neueste zuerst -
    # für die Historien-Ansicht im Sitzplanhelfer (nachträglich einsehbar,
    # löschbar, pro Eintrag einzeln für SuS anzeigbar).
    post '/api/sph_list_saved_cycles' do
        require_teacher!
        data = parse_request_data(:required_keys => [:klasse, :raum])
        klasse = data[:klasse]
        raum = data[:raum]
        lehrer = sph_scope!(klasse, raum)
        rows = neo4j_query(<<~END_OF_QUERY, :klasse => klasse, :raum => raum, :lehrer => lehrer)
            MATCH (sc:SeatingCycle {klasse: $klasse, raum: $raum})
            WHERE sc.saved_at IS NOT NULL AND #{sph_scope_cond('sc')}
            RETURN sc
            ORDER BY sc.saved_at DESC;
        END_OF_QUERY
        cycles = rows.map do |row|
            sc = row['sc']
            {
                :id => sc[:id],
                :saved_at => sc[:saved_at],
                :updated_at => sc[:updated_at],
                :seats_count => JSON.parse(sc[:seats] || '{}').size,
                :satisfied_count => JSON.parse(sc[:satisfied_emails] || '[]').size,
                :unresolved_count => JSON.parse(sc[:unresolved] || '[]').map { |f| f['email'] }.uniq.size,
                # Pläne ohne Wunschrunde (zufällig, von Hand, früher "Verteilen")
                :with_wishes => !sc[:poll_run_id].nil?,
            }
        end
        respond(:ok => true, :cycles => cycles)
    end

    # Löscht einen versehentlich gespeicherten Sitzplan wieder. Bewusst nur
    # für bereits GESPEICHERTE Zyklen (nie den gerade offenen/laufenden) -
    # sonst könnte man sich die laufende Wunschrunde unter dem Bearbeiten
    # wegreißen.
    post '/api/sph_delete_cycle' do
        require_teacher!
        data = parse_request_data(:required_keys => [:cycle_id])
        sc = sph_load_cycle_for_edit!(data[:cycle_id])
        assert(sc[:saved_at], 'Nur gespeicherte Sitzpläne können gelöscht werden.')
        # Wird dieser Plan gerade bearbeitet, hinge die Bearbeitung danach in
        # der Luft: Sie sähe aus wie eine beendete Wunschrunde, und die
        # Ausgangs-Sitzordnung wäre nach dem Neuladen weg.
        in_edit = neo4j_query(<<~END_OF_QUERY, :id => data[:cycle_id])
            MATCH (nc:SeatingCycle)-[:REOPENED_FROM]->(:SeatingCycle {id: $id})
            WHERE nc.saved_at IS NULL
            RETURN nc.id;
        END_OF_QUERY
        sph_fail!('Dieser Sitzplan wird gerade bearbeitet. Bitte die Bearbeitung zuerst speichern oder verwerfen.') unless in_edit.empty?
        neo4j_query(<<~END_OF_QUERY, :id => data[:cycle_id])
            MATCH (sc:SeatingCycle {id: $id})
            OPTIONAL MATCH (sw:SeatWish)-[:FOR_CYCLE]->(sc)
            DETACH DELETE sw, sc;
        END_OF_QUERY
        respond(:ok => true)
    end

    # Öffnet einen bereits gespeicherten Sitzplan erneut zur Bearbeitung -
    # OHNE eine neue Umfrage zu starten. Dafür wird ein Bearbeitungszyklus
    # angelegt, der dieselbe (bereits geschlossene) Wunschrunde referenziert
    # sowie die Wunsch-Ablehnungen des Ursprungs übernimmt. Bis zum Speichern
    # bleibt der Ursprung unverändert; Speichern überschreibt ihn (siehe
    # sph_save_cycle), Verwerfen lässt ihn, wie er war.
    post '/api/sph_reopen_saved_cycle' do
        require_teacher!
        data = parse_request_data(:required_keys => [:cycle_id])
        sc = sph_load_cycle_for_edit!(data[:cycle_id])
        assert(sc[:saved_at], 'Nur gespeicherte Sitzpläne können erneut bearbeitet werden.')
        existing_open = neo4j_query(<<~END_OF_QUERY, :klasse => sc[:klasse], :raum => sc[:raum], :lehrer => sc[:lehrer] || '')
            MATCH (x:SeatingCycle {klasse: $klasse, raum: $raum})
            WHERE x.saved_at IS NULL AND #{sph_scope_cond('x')}
            RETURN x
            LIMIT 1;
        END_OF_QUERY
        unless existing_open.empty?
            sph_fail!('Es ist bereits eine Wunschrunde oder eine Bearbeitung offen. Bitte diese zuerst speichern oder verwerfen, bevor du einen anderen Plan bearbeitest.')
        end

        new_id = RandomTag.generate(12)
        timestamp = Time.now.to_i
        # Die geltenden Vorgaben, nicht die vom Zeitpunkt des Originals.
        rules = sph_current_rules(sc[:klasse], sc[:raum], sc[:lehrer] || '')
        params = rules.merge({
            :base_mode => sph_base_mode(sc),
            :id => new_id, :klasse => sc[:klasse], :raum => sc[:raum], :lehrer => sc[:lehrer],
            :poll_id => sc[:poll_id], :poll_run_id => sc[:poll_run_id],
            :timestamp => timestamp,
            :session_email => @session_user[:email], :source_id => sc[:id],
        })
        neo4j_query(<<~END_OF_QUERY, params)
            MATCH (a:User {email: $session_email})
            MATCH (old:SeatingCycle {id: $source_id})
            CREATE (nc:SeatingCycle {id: $id, klasse: $klasse, raum: $raum, lehrer: $lehrer, poll_id: $poll_id, poll_run_id: $poll_run_id,
                                      created_at: $timestamp, forced_pairs: $forced_pairs, forbidden_pairs: $forbidden_pairs,
                                      fixed_rules: $fixed_rules, mode: $base_mode})
            CREATE (nc)-[:STARTED_BY]->(a)
            CREATE (nc)-[:REOPENED_FROM]->(old);
        END_OF_QUERY
        # Bisherige Wunsch-Ablehnungen mit in die Kopie übernehmen, damit die
        # Lehrkraft nicht wieder bei Null anfängt.
        neo4j_query(<<~END_OF_QUERY, :old_id => sc[:id], :new_id => new_id)
            MATCH (sw:SeatWish)-[:FOR_CYCLE]->(:SeatingCycle {id: $old_id})
            MATCH (sw)-[:BELONGS_TO_USER]->(u:User)
            MATCH (nc:SeatingCycle {id: $new_id})
            CREATE (u)<-[:BELONGS_TO_USER]-(:SeatWish {
                want1_status: sw.want1_status, want2_status: sw.want2_status,
                want3_status: sw.want3_status, avoid1_status: sw.avoid1_status
            })-[:FOR_CYCLE]->(nc);
        END_OF_QUERY
        respond(:ok => true, :cycle_id => new_id)
    end
end
