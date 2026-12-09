# TODO: move these to credentials
TABLET_SET_WARNING_BEFORE_MINUTES = 15
TABLET_SET_WARNING_AFTER_MINUTES = 15

class Main < Sinatra::Base

    post '/api/get_tablet_set_bookings' do
        require_user_who_can_manage_tablets!
        d0 = (DateTime.now - 28).strftime('%Y-%m-%d')
        rows = neo4j_query(<<~END_OF_QUERY, {:d0 => d0})
            MATCH (t:TabletSet)<-[:BOOKED]-(b:Booking)-[:BOOKED_BY]->(u:User)
            WHERE b.datum >= $d0
            OPTIONAL MATCH (b)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            RETURN t, l, b, i, u.email;
        END_OF_QUERY
        results = {}
        rows.each do |row|
            booking = row['b']
            tablet_set = row['t']
            email = row['u.email']
            results[booking[:datum]] ||= {}
            results[booking[:datum]][tablet_set[:id]] ||= []
            entry = {
                :booking => booking,
                :last_name => (@@user_info[email] || {})[:shorthand] ? (@@user_info[email] || {})[:display_last_name] || 'NN' : (@@user_info[email] || {})[:display_name] || 'NN',
                :shorthand => (@@user_info[email] || {})[:shorthand] || '<i class="ti ti-user"></i>',
                :tablet_set => tablet_set[:id]
            }
            if row['l']
                lesson = row['l']
                lesson_key = lesson[:key]
                lesson_info = row['i']
                lesson_data = @@lessons[:lesson_keys][lesson_key] || {}
                entry[:lesson] = lesson_data[:pretty_folder_name]
            end
            results[booking[:datum]][tablet_set[:id]] << entry
        end
        respond(:bookings => results)
    end

    # bookings for today only, in the shape needed by the read-only "Buchungen"-Monitor.
    # wird beim serverseitigen Rendern der Seite aufgerufen (also nach der Rechteprüfung
    # in monitor_buchungen.html); ändert sich eine Buchung, lädt der Monitor neu -
    # siehe update_monitors_bookings in monitor.rb.
    def todays_tablet_set_bookings_for_monitor
        datum = Date.today.strftime('%Y-%m-%d')
        rows = neo4j_query(<<~END_OF_QUERY, {:datum => datum})
            MATCH (t:TabletSet)<-[:BOOKED]-(b:Booking {datum: $datum})-[:BOOKED_BY]->(u:User)
            OPTIONAL MATCH (b)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            RETURN t, l, b, u.email;
        END_OF_QUERY
        results = {}
        # In tablet_sets.yaml stehen neben den Tabletsätzen auch Einzelgeräte
        # (Beamer, Computer, DVD-Player ...). Auf den Monitor gehören nur die
        # Tabletsätze, erkennbar an :is_tablet_set.
        @@tablet_sets.each_pair do |id, info|
            results[id] = [] if info[:is_tablet_set]
        end
        rows.each do |row|
            booking = row['b']
            tablet_set = row['t']
            email = row['u.email']
            # Buchungen für Einzelgeräte überspringen - und ebenso solche für Sätze,
            # die inzwischen aus der Konfiguration verschwunden sind.
            next unless (@@tablet_sets[tablet_set[:id]] || {})[:is_tablet_set]
            # bewusst nur die Felder, die der Monitor wirklich anzeigt - nicht den ganzen Knoten.
            # Von der buchenden Person geht nur das Kürzel raus, kein Name: der Monitor hängt
            # unter Umständen öffentlich einsehbar im Gebäude.
            entry = {
                :booking => {
                    :start_time => booking[:start_time],
                    :end_time => booking[:end_time],
                    :reason => booking[:reason]
                },
                :shorthand => (@@user_info[email] || {})[:shorthand],
                :tablet_set => tablet_set[:id],
                :tablet_set_count => (@@tablet_sets[tablet_set[:id]] || {})[:count]
            }
            if row['l']
                lesson_key = row['l'][:key]
                entry[:lesson] = (@@lessons[:lesson_keys][lesson_key] || {})[:pretty_folder_name]
                begin
                    timetable_date = @@lessons[:start_date_for_date][datum]
                    wday = (Date.parse(datum).wday + 6) % 7
                    raeume = @@lessons[:timetables][timetable_date][lesson_key][:stunden][wday].values.map { |x| x[:raum] }.compact.uniq
                    # Findet der Kurs an dem Tag in mehreren Räumen statt, lässt sich der Raum
                    # nicht eindeutig zuordnen - dann lieber keinen anzeigen als den falschen.
                    entry[:raum] = raeume.first if raeume.size == 1
                rescue StandardError
                    # ohne Stundenplandaten bleibt das Feld einfach leer
                end
            end
            results[tablet_set[:id]] << entry
        end
        # Reihenfolge der Spalten: nach der Nummer, die im Namen des Satzes steht -
        # "Satz 1 / Koffer A" vor "Satz 2" vor "Halbsatz 4". Also so, wie man die
        # Namen auf dem Monitor liest, statt alphabetisch nach der Bauform, wo alle
        # Halbsätze vor allen Sätzen landen.
        # Bewusst nicht über :prefix, obwohl das Feld dafür gemacht scheint: es ist
        # nicht in jeder Installation als Zahl gepflegt, und dann fiele die Sortierung
        # stillschweigend auf den Namen zurück. Der angezeigte Name ist immer da.
        # Bei gleicher Nummer entscheidet der Name, damit Koffer A vor Koffer B steht;
        # Sätze ganz ohne Nummer kommen danach.
        order = results.keys.sort_by do |id|
            nummer = id.to_s[/\d+/]
            [nummer.nil? ? 1 : 0, nummer.to_i, id.to_s]
        end
        {:bookings => results, :order => order, :datum => datum}
    end

    # Stundenraster im Hintergrund des Buchungen-Monitors, aus denselben Schulzeiten wie der Stundenplan.
    def todays_booking_monitor_periods
        datum = Date.today.strftime('%Y-%m-%d')
        hours_key = HOURS_FOR_KLASSE.keys.reject { |x| datum < x }.max
        return [] unless hours_key
        # der Monitor gehört zu keiner Klasse - daher dasselbe Standardraster wie in timetable.rb
        hours = HOURS_FOR_KLASSE[hours_key]['7a'] || HOURS_FOR_KLASSE[hours_key]['5a'] || HOURS_FOR_KLASSE[hours_key].values.first
        return [] unless hours
        periods = []
        # der Index ist die Untis-Stundennummer (Index 0 = 0. Stunde), wie bei HOURS_FOR_KLASSE[..][stunde] in timetable.rb
        hours.each_with_index do |(start_time, end_time), stunde|
            if stunde > 0 && hours[stunde - 1][1] < start_time
                periods << {:start => hours[stunde - 1][1], :end => start_time, :label => 'Pause', :is_break => true}
            end
            periods << {:start => start_time, :end => end_time, :label => "#{stunde}. Stunde"}
        end
        periods
    end

    # check whether we can book a list of tablet sets for a specific time span
    def already_booked_tablet_sets_for_timespan(datum, start_time, end_time)
        require_user_with_role!(:can_book_tablets)
        data = {
            :datum => datum,
            :start_time => start_time,
            :end_time => end_time
        }
        rows = neo4j_query(<<~END_OF_QUERY, data).map { |x| {:tablet_set_id => x['t.id'], :lesson_key => x['l.key'], :reason => x['b.reason'], :email => x['u.email'] } }
            MATCH (t:TabletSet)<-[:BOOKED]-(b:Booking {datum: $datum})-[:BOOKED_BY]->(u:User)
            WHERE NOT ((b.end_time <= $start_time) OR (b.start_time >= $end_time))
            OPTIONAL MATCH (b)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            RETURN t.id, l.key, b.reason, u.email;
        END_OF_QUERY
        debug rows
        result = {}
        rows.each do |row|
            result[row[:tablet_set_id]] ||= []
            result[row[:tablet_set_id]] << {
                :lesson_key => row[:lesson_key],
                :reason => row[:reason],
                :email => row[:email],
                :display_name => (@@user_info[row[:email]] || {})[:display_last_name_dativ] || (@@user_info[row[:email]] || {})[:display_name] || 'NN'
            }
        end
        result
    end

    # return all booked tablet sets for a specific day
    def already_booked_tablet_sets_for_day(datum)
        require_user_with_role!(:can_book_tablets)
        rows = neo4j_query(<<~END_OF_QUERY, { :datum => datum }).map { |x| {:tablet_set_id => x['t.id'], :lesson_key => x['l.key'], :reason =>x['b.reason'], :start_time => x['b.start_time'], :end_time => x['b.end_time'], :email => x['u.email'] } }
            MATCH (t:TabletSet)<-[:BOOKED]-(b:Booking {datum: $datum})-[:BOOKED_BY]->(u:User)
            OPTIONAL MATCH (b)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            RETURN t.id, l.key, b.start_time, b.end_time, u.email;
        END_OF_QUERY
        result = {}
        rows.each do |row|
            result[row[:tablet_set_id]] ||= []
            result[row[:tablet_set_id]] << {
                :lesson_key => row[:lesson_key],
                :reason => row[:reason],
                :email => row[:email],
                :display_name => (@@user_info[row[:email]] || {})[:display_last_name_dativ] || (@@user_info[row[:email]] || {})[:display_name] || 'NN',
                :start_time => row[:start_time],
                :end_time => row[:end_time]
            }
        end
        result
    end

    # Tablet set ids come from the client: only sets from the configuration.
    def assert_known_tablet_sets(tablet_sets)
        tablet_sets = (tablet_sets || []).map(&:to_s)
        assert(tablet_sets.all? { |id| @@tablet_sets.include?(id) }, 'unknown tablet set')
        tablet_sets
    end

    # book a list of tablet sets for a specific lesson, or unbook all tablet sets
    def book_tablet_set_for_lesson(datum, start_time, end_time, tablet_sets = [], lesson_key, offset)
        require_user_with_role!(:can_book_tablets)
        tablet_sets = assert_known_tablet_sets(tablet_sets)
        conflicting_tablets = []
        unless tablet_sets.empty?
            # check if it's bookable
            temp = already_booked_tablet_sets_for_timespan(datum, start_time, end_time)
            conflicting_tablets = temp.keys.reject do |x|
                temp[x].reject do |y|
                    y[:lesson_key] == lesson_key
                end.empty?
            end
            conflicting_tablets.select! { |x| tablet_sets.include?(x) }
        end
        if conflicting_tablets.empty?
            transaction do
                # make sure tablet sets exist in database
                tablet_sets.each do |tablet_set_id|
                    neo4j_query("MERGE (:TabletSet {id: $id})", :id => tablet_set_id)
                end
                timestamp = Time.now.to_i
                data = {
                    :email => @session_user[:email],
                    :lesson_key => lesson_key,
                    :offset => offset,
                    :tablet_set_ids => tablet_sets,
                    :timestamp => timestamp,
                    :datum => datum,
                    :start_time => start_time,
                    :end_time => end_time
                }
                # create booking node
                neo4j_query(<<~END_OF_QUERY, data)
                    MATCH (u:User {email: $email})
                    MERGE (l:Lesson {key: $lesson_key})
                    MERGE (i:LessonInfo {offset: $offset})-[:BELONGS_TO]->(l)
                    MERGE (b:Booking)-[:FOR]->(i)
                    MERGE (u)<-[:BOOKED_BY]-(b)
                    SET i.updated = $timestamp
                    SET b.updated = $timestamp
                    SET b.datum = $datum
                    SET b.start_time = $start_time
                    SET b.end_time = $end_time

                    WITH b
                    MATCH (b)-[r:BOOKED]->(:TabletSet)
                    DELETE r
                END_OF_QUERY
                # connect booked tablet sets to booking node
                neo4j_query(<<~END_OF_QUERY, data)
                    MATCH (l:Lesson {key: $lesson_key})
                    MATCH (i:LessonInfo {offset: $offset})-[:BELONGS_TO]->(l)
                    MATCH (b:Booking)-[:FOR]->(i)
                    MATCH (t:TabletSet)
                    WHERE t.id IN $tablet_set_ids
                    MERGE (b)-[:BOOKED]->(t)
                END_OF_QUERY
            end
            update_monitors_bookings()
        else
            debug "Cannot book tablet sets because of these:"
            debug conflicting_tablets.to_yaml
            raise :unable_to_book_tablet_sets
        end
    end

    # book a list of tablet sets for a specific lesson, or unbook all tablet sets
    def book_tablet_set_for_timespan(datum, start_time, end_time, reason, tablet_sets)
        require_user_who_can_manage_tablets!
        tablet_sets = assert_known_tablet_sets(tablet_sets)
        conflicting_tablets = []
        unless tablet_sets.empty?
            # check if it's bookable
            temp = already_booked_tablet_sets_for_timespan(datum, start_time, end_time)
            conflicting_tablets = temp.keys
            conflicting_tablets.select! { |x| tablet_sets.include?(x) }
        end
        if conflicting_tablets.empty?
            transaction do
                # make sure tablet sets exist in database
                tablet_sets.each do |tablet_set_id|
                    neo4j_query("MERGE (:TabletSet {id: $id})", :id => tablet_set_id)
                end
                timestamp = Time.now.to_i
                data = {
                    :email => @session_user[:email],
                    :tablet_set_ids => tablet_sets,
                    :timestamp => timestamp,
                    :datum => datum,
                    :start_time => start_time,
                    :end_time => end_time,
                    :reason => reason
                }
                # create booking node
                neo4j_query(<<~END_OF_QUERY, data)
                    MATCH (u:User {email: $email})
                    CREATE (u)<-[:BOOKED_BY]-(b:Booking {datum: $datum, start_time: $start_time, end_time: $end_time, reason: $reason})
                    SET b.updated = $timestamp

                    WITH b
                    MATCH (t:TabletSet)
                    WHERE t.id IN $tablet_set_ids
                    CREATE (b)-[:BOOKED]->(t)
                END_OF_QUERY
            end
            update_monitors_bookings()
        else
            debug "Cannot book tablet sets because of these:"
            debug conflicting_tablets.to_yaml
            raise :unable_to_book_tablet_sets
        end
    end

    def hh_mm_to_i(s)
        parts = s.split(':').map { |x| x.to_i }
        parts[0] * 60 + parts[1]
    end

    def fach_for_lesson_key(lesson_key)
        (@@lessons[:lesson_keys][lesson_key] || {})[:pretty_folder_name] || 'NN'
    end

    post '/api/already_booked_tablet_sets_for_timespan' do
        require_user_who_can_manage_tablets!
        data = parse_request_data(:required_keys => [:datum, :start_time, :end_time])
        respond(:bookings => already_booked_tablet_sets_for_timespan(data[:datum], data[:start_time], data[:end_time]))
    end

    def find_available_tablet_sets(datum, start_time, end_time, lesson_key = nil, offset = nil)
        available_tablet_sets = []
        @@tablet_sets.keys.each do |tablet_id|
            available_tablet_sets << tablet_id
        end

        booked_tablet_sets_timespan = already_booked_tablet_sets_for_timespan(datum, start_time, end_time)
        booked_tablet_sets_day = already_booked_tablet_sets_for_day(datum)
        klasse5or6 = nil

        if lesson_key
            # consider klasse
            klassen = @@lessons[:lesson_keys][lesson_key][:klassen]
            klasse5or6 = klassen.any? { |x| [5, 6].include?(x.to_i) }

            # sort by :prio_unterstufe
            # available_tablet_sets.sort! do |a, b|
            #     a_prio = (!!@@tablet_sets[a][:prio_unterstufe]) ? 1 : 0
            #     b_prio = (!!@@tablet_sets[b][:prio_unterstufe]) ? 1 : 0
            #     dir = a_prio <=> b_prio
            #     if dir == 0
            #         a <=> b
            #     else
            #         dir * (klasse5or6 ? -1 : 1)
            #     end
            # end

            # also consider room
            begin
                timetable_date = @@lessons[:start_date_for_date][datum]
                wday = (Date.parse(datum).wday + 6) % 7
                raum = @@lessons[:timetables][timetable_date][lesson_key][:stunden][wday].values.first[:raum]
                available_tablet_sets.select! do |x|
                    if @@tablet_sets[x][:only_these_rooms_strict]
                        if @@tablet_sets[x][:only_these_rooms]
                            @@tablet_sets[x][:only_these_rooms].include?(raum)
                        else
                            true
                        end
                    else
                        true
                    end
                end
            rescue StandardError => e
                debug("An error occured while trying to determine the room for a lesson: #{e}, ignoring the room now...")
            end
        end

        tablet_sets = {}
        available_tablet_sets.each do |x|
            blocked_by = booked_tablet_sets_timespan[x]
            if lesson_key
                if blocked_by
                    blocked_by.reject! { |x| x[:lesson_key] == lesson_key}
                end
            end
            tablet_sets[x] = {
                :count => @@tablet_sets[x][:count],
                :standort => @@tablet_sets[x][:standort],
                :is_tablet_set => @@tablet_sets[x][:is_tablet_set],
                :label => @@tablet_sets[x][:label],
                :blocked_by => blocked_by
            }
            hints = []
            if booked_tablet_sets_timespan[x]
                booked_tablet_sets_timespan[x].to_a.each do |entry|
                    debug entry[:reason]
                    if entry[:lesson_key]
                        pretty_fach = fach_for_lesson_key(entry[:lesson_key])
                        if @@tablet_sets[x][:is_tablet_set] == true
                            hints << "<span class='text-danger'><i class='ti ti-alert-triangle'></i></span>&nbsp;&nbsp;Dieser Tabletsatz wurde bereits von <b>#{entry[:display_name]}</b> gebucht#{entry[:lesson_key] ? ': ' + pretty_fach : ''}."
                        else
                            hints << "<span class='text-danger'><i class='ti ti-alert-triangle'></i></span>&nbsp;&nbsp;Dieses Gerät wurde bereits von <b>#{entry[:display_name]}</b> gebucht#{entry[:lesson_key] ? ': ' + pretty_fach : ''}."
                        end
                    else
                        if @@tablet_sets[x][:is_tablet_set] == true
                            hints << "<span class='text-danger'><i class='ti ti-alert-triangle'></i></span>&nbsp;&nbsp;Dieser Tabletsatz wurde bereits von <b>#{entry[:display_name]}</b> gebucht#{entry[:reason] != "" ? ': ' : ''} #{entry[:reason]}."
                        else
                            hints << "<span class='text-danger'><i class='ti ti-alert-triangle'></i></span>&nbsp;&nbsp;Dieses Gerät wurde bereits von <b>#{entry[:display_name]}</b> gebucht#{entry[:reason] != "" ? ': ' : ''} #{entry[:reason]}."
                        end
                    end
                end
            elsif booked_tablet_sets_day[x]
                bookings_before = []
                bookings_after = []
                booked_tablet_sets_day[x].each do |entry|
                    if entry[:end_time] <= start_time
                        bookings_before << entry
                    else
                        bookings_after << entry
                    end
                end
                unless bookings_before.empty?
                    booking = bookings_before.last
                    t = hh_mm_to_i(start_time) - hh_mm_to_i(booking[:end_time])
                    if t <= TABLET_SET_WARNING_BEFORE_MINUTES
                        pretty_fach = fach_for_lesson_key(booking[:lesson_key])
                        if @@tablet_sets[x][:is_tablet_set] == true
                            hints << "<span class='text-danger'><i class='ti ti-clock'></i></span>&nbsp;&nbsp;Dieser Tabletsatz wird bis #{t} Minuten vor Stundenbeginn noch von <b>#{booking[:display_name]}</b> benötigt#{booking[:lesson_key] ? ': ' + pretty_fach : ''}."
                        else
                            hints << "<span class='text-danger'><i class='ti ti-clock'></i></span>&nbsp;&nbsp;Dieses Gerät wird bis #{t} Minuten vor Stundenbeginn noch von <b>#{booking[:display_name]}</b> benötigt#{booking[:lesson_key] ? ': ' + pretty_fach : ''}."
                        end
                    end
                end
                unless bookings_after.empty?
                    booking = bookings_after.first
                    t = hh_mm_to_i(booking[:start_time]) - hh_mm_to_i(end_time)
                    if t <= TABLET_SET_WARNING_AFTER_MINUTES
                        pretty_fach = fach_for_lesson_key(booking[:lesson_key])
                        if @@tablet_sets[x][:is_tablet_set] == true
                            hints << "<span class='text-danger'><i class='ti ti-clock'></i></span>&nbsp;&nbsp;Dieser Tabletsatz wird bereits #{t} Minuten nach Stundenende von <b>#{booking[:display_name]}</b> benötigt#{booking[:lesson_key] ? ': ' + pretty_fach : ''}."
                        else
                            hints << "<span class='text-danger'><i class='ti ti-clock'></i></span>&nbsp;&nbsp;Dieses Gerät wird bereits #{t} Minuten nach Stundenende von <b>#{booking[:display_name]}</b> benötigt#{booking[:lesson_key] ? ': ' + pretty_fach : ''}."
                        end
                    end
                end
            end
            unless !@@tablet_sets[x][:is_tablet_set]
                if lesson_key && @@tablet_sets[x][:only_these_rooms]
                    timetable_date = @@lessons[:start_date_for_date][datum]
                    wday = (Date.parse(datum).wday + 6) % 7
                    raum = nil
                    begin
                        raum = @@lessons[:timetables][timetable_date][lesson_key][:stunden][wday].values.first[:raum]
                    rescue
                    end
                    if raum
                        unless @@tablet_sets[x][:only_these_rooms].include?(raum)
                            hints << "<span class='text-danger'><i class='ti ti-alert-triangle'></i></span>&nbsp;&nbsp;Dieser Tabletsatz ist weit vom Raum #{raum} entfernt. Bitte wähle deshalb – falls möglich – einen anderen Tabletsatz."
                        end
                    end
                end
            end
            unless !@@tablet_sets[x][:is_tablet_set]
                unless klasse5or6.nil?
                    if klasse5or6 && !@@tablet_sets[x][:prio_unterstufe]
                        hints << "<span class='text-danger'><i class='ti ti-alert-triangle'></i></span>&nbsp;&nbsp;Du buchst einen Tabletsatz für eine Unterstufenklasse, dieser Tabletsatz ist allerdings für die Unterstufe nicht so leicht zu transportieren. Bitte wähle deshalb – falls möglich – einen anderen Tabletsatz."
                    elsif !klasse5or6 && @@tablet_sets[x][:prio_unterstufe]
                        hints << "<span class='text-danger'><i class='ti ti-alert-triangle'></i></span>&nbsp;&nbsp;Du buchst einen Tabletsatz für die Mittel- oder Oberstufe, dieser Tabletsatz ist allerdings für die Unterstufe besonders leicht zu transportieren. Bitte wähle deshalb – falls möglich – einen anderen Tabletsatz."
                    end
                end
            end
            if hints.empty?
                if @@tablet_sets[x][:is_tablet_set] == true
                    hints << "<span class='text-success'><i class='ti ti-check'></i></span>&nbsp;&nbsp;Dieser Tabletsatz ist eine gute Wahl für deine Unterrichtsstunde."
                end
            end
            if @@tablet_sets[x][:hint]
                hints << "<span class='text-info'><i class='ti ti-info-circle'></i></span>&nbsp;&nbsp;#{@@tablet_sets[x][:hint]}"
            end
            unless hints.empty?
                tablet_sets[x][:hint] = hints.join('<br />')
            end
        end
        return tablet_sets, available_tablet_sets
    end

    post '/api/find_available_tablet_sets_for_lesson' do
        require_user_with_role!(:can_book_tablets)
        data = parse_request_data(:required_keys => [:lesson_key, :offset, :datum, 
                                                     :start_time, :end_time],
                                  :types => {:offset => Integer})

        tablet_sets, available_tablet_sets = find_available_tablet_sets(
            data[:datum], data[:start_time], data[:end_time], data[:lesson_key], data[:offset])

        respond(:available_tablet_sets => tablet_sets,
            :available_tablet_sets_order => available_tablet_sets)
    end

    post '/api/find_available_tablet_sets_for_timespan' do
        require_user_with_role!(:can_book_tablets)
        data = parse_request_data(:required_keys => [:datum, :start_time, :end_time])

        tablet_sets, available_tablet_sets = find_available_tablet_sets(
            data[:datum], data[:start_time], data[:end_time])

        respond(:available_tablet_sets => tablet_sets,
            :available_tablet_sets_order => available_tablet_sets)
    end

    post '/api/unbook_tablet_set_booking' do
        require_user_who_can_manage_tablets!
        data = parse_request_data(:required_keys => [:datum, :start_time, :end_time, :tablet_set])
        data[:timestamp] = Time.now.to_i
        result = neo4j_query_expect_one(<<~END_OF_QUERY, data)
            MATCH (u:User)<-[:BOOKED_BY]-(b:Booking {datum: $datum, start_time: $start_time, end_time: $end_time})-[r:BOOKED]->(t:TabletSet {id: $tablet_set})
            OPTIONAL MATCH (b)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            WITH DISTINCT r, u, l, i, b
            SET b.updated = $timestamp
            SET i.updated = $timestamp
            DELETE r
            RETURN u.email, l.key
        END_OF_QUERY

        lesson_key = result['l.key']
        email = result['u.email']
        session_user_name = @session_user[:display_last_name_dativ] || @session_user[:display_name]

        if lesson_key
            trigger_update(lesson_key)
            fach = fach_for_lesson_key(lesson_key)
            deliver_mail do
                to email
                bcc SMTP_FROM
                from SMTP_FROM
                
                subject "Tabletsatz-Reservierung aufgehoben: #{fach}"

                StringIO.open do |io|
                    io.puts "<p>Hallo!</p>"
                    io.puts "<p>Es tut mir leid, aber Ihre Tabletsatz-Reservierung für #{fach} am #{data[:datum]} von #{data[:start_time]} bis #{data[:end_time]} wurde von #{session_user_name} aufgehoben. Sie können ggfs. einen neuen Tabletsatz buchen.</p>"
                    io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                    io.string
                end
            end
        else
            deliver_mail do
                to email
                bcc SMTP_FROM
                from SMTP_FROM
                
                subject "Tabletsatz-Reservierung aufgehoben"
    
                StringIO.open do |io|
                    io.puts "<p>Hallo!</p>"
                    io.puts "<p>Es tut mir leid, aber Ihre Tabletsatz-Reservierung am #{data[:datum]} von #{data[:start_time]} bis #{data[:end_time]} wurde von #{session_user_name} aufgehoben. Sie können ggfs. einen neuen Tabletsatz buchen.</p>"
                    io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                    io.string
                end
            end
        end

        update_monitors_bookings()
        STDERR.puts result.to_yaml
        respond(:ok => 'yay')
    end

    post '/api/book_tablet_sets_for_timespan' do
        require_user_who_can_manage_tablets!
        data = parse_request_data(:required_keys => [:datum, :start_time, :end_time, :reason, :tablet_sets],
            :types => {:tablet_sets => Array})

        book_tablet_set_for_timespan(data[:datum], data[:start_time], data[:end_time], data[:reason], data[:tablet_sets])
        respond(:yay => 'ok')
    end
end
