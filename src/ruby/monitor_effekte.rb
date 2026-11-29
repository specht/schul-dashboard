require 'date'
require 'json'

# Wetter- und Festeffekte für die Monitore im Schulhaus.
#
# Das Wetter kommt aus den amtlichen Warnungen des Deutschen Wetterdienstes
# (Open Data, frei nutzbar mit Quellenangabe, ohne Schlüssel). Nur der Server
# fragt dort an, die Monitore selbst sprechen nie mit dem DWD. Die Effekte
# erscheinen nur bei markanten Warnungen (orange und höher), damit sie etwas
# Besonderes bleiben.
#
# Hier stehen nur reine Funktionen (ohne Netz und Datenbank), damit sie sich
# testen lassen. Abruf, Zwischenspeicher und Route: include/monitor.rb,
# Darstellung: src/static/monitor_effekte.js.
module MonitorEffekte
    DWD_WARNINGS_URL = 'https://www.dwd.de/DWD/warnungen/warnapp/json/warnings.json'
    # Das Warngebiet steht in MONITOR_DWD_WARNCELL (credentials.template.rb).
    # Länger als so viele Sekunden nicht erneuerte Warnungen gelten nicht mehr
    # (falls der DWD eine Warnung vorzeitig aufhebt und wir ihn nicht erreichen).
    HOECHSTALTER = 2 * 60 * 60

    EFFEKTE = %w(schnee regen gewitter hitze sturm glatteis frost).freeze
    FESTE = %w(weihnachten nikolaus ostern valentinstag fasching sommerferien schulanfang adventskonzert forschertag).freeze
    # Storys: kleine Geschichten, die die Monitore von selbst ab und zu zeigen
    STORYS = %w(roehre kiesel rohrbruch gondel spinne schief taube maus raupe ballon blasen heissluft ufo abflug brand kran bienen diebstahl brom ballspiel strom schatz umzug graffiti nixe handys flieger foto elster tausch kaugummi flurrennen horde schwaenzen naschen sechssieben).freeze
    # Storys nur in den Pausen (Jonas, 18.11.): [von, bis, wie viele]; zufällig im Zeitraum,
    # alle Plätze immer zufällig gemischt belegt (Jonas, 19.11.: nicht mehr „jede höchstens einmal
    # am Tag“), nie dieselbe zweimal hintereinander, alle Flur-Monitore nach demselben Plan
    STORY_PAUSEN = [['07:46', '08:00', 3], ['08:45', '08:50', 1], ['10:20', '10:23', 1], ['10:35', '10:40', 2],
                    ['12:10', '12:15', 2], ['12:45', '12:50', 2], ['13:05', '13:10', 2], ['13:35', '13:40', 2],
                    ['14:25', '14:35', 2]].freeze
    STORY_DAUER = 65     # Sekunden: so lange läuft eine Story höchstens; sie endet vor dem Pausenende
    STORY_LUECKE = 5     # Sekunden zwischen zwei Storys in derselben Pause
    # einzelne Storys dürfen länger dauern (Jonas, 18.11.: die Abflugtafel läuft 75–80 s;
    # höchstens 30 s normal, kaputt und Reparatur, danach 15 s gut) – mit etwas Reserve
    STORY_DAUER_JE = {'abflug' => 90, 'kran' => 70, 'elster' => 85, 'naschen' => 105, 'sechssieben' => 230}.freeze
    # Zeiten, in denen eine Story nicht kommen darf (Jonas, 18.11.: die Abflugtafel nicht
    # zwischen 7:45 und 8:00 Uhr); gilt für jede Pause, die diese Zeit berührt
    STORY_SPERRZEITEN = {'abflug' => [['07:45', '08:00']]}.freeze

    def self.story_dauer(story)
        STORY_DAUER_JE.fetch(story, STORY_DAUER)
    end

    # Pausen aus „Monitore verwalten“ prüfen: [[von, bis, anzahl], …] mit HH:MM, von < bis,
    # Anzahl 1–9, höchstens 20 Pausen; nach Beginn sortiert. Ungültig → nil
    def self.pausen_pruefen(liste)
        return nil unless liste.is_a?(Array) && liste.size <= 20
        minuten = lambda { |z| z.is_a?(String) && z =~ /\A([01]?\d|2[0-3]):([0-5]\d)\z/ ? $1.to_i * 60 + $2.to_i : nil }
        pausen = liste.map do |p|
            return nil unless p.is_a?(Array) && p.size == 3
            von, bis, anzahl = minuten.call(p[0]), minuten.call(p[1]), p[2]
            anzahl = anzahl.to_i if anzahl.is_a?(String) && anzahl =~ /\A\d+\z/
            return nil unless von && bis && von < bis && anzahl.is_a?(Integer) && anzahl >= 1 && anzahl <= 9
            [format('%02d:%02d', von / 60, von % 60), format('%02d:%02d', bis / 60, bis % 60), anzahl]
        end
        # überlappende oder aneinanderstoßende Pausen werden zu einer zusammengefasst (die Anzahl addiert sich, höchstens 9)
        zusammen = []
        pausen.sort_by { |p| p[0] }.each do |p|
            if zusammen.any? && p[0] <= zusammen.last[1]
                zusammen.last[1] = [zusammen.last[1], p[1]].max
                zusammen.last[2] = [zusammen.last[2] + p[2], 9].min
            else
                zusammen << p.dup
            end
        end
        zusammen
    end

    # Einzeln ausgeschaltete Storys aus „Monitore verwalten“ prüfen (Wunsch Jonas, 18.11.):
    # nur bekannte Namen, jeder einmal, in der Reihenfolge von STORYS. Ungültig → nil
    def self.storys_aus_pruefen(liste)
        return nil unless liste.is_a?(Array) && liste.size <= STORYS.size * 2 && liste.all? { |x| x.is_a?(String) }
        STORYS.select { |s| liste.include?(s) }
    end

    # Tagesplan: [{:sekunde (seit Mitternacht), :story}], gleich für dasselbe Datum
    # Storys außerhalb der Pausen (Jonas, 29.11.): so viele am Tag zwischen 7:30 und 15:00, zufällig verteilt, nie in einer Pause
    # und so, dass sich keine zwei überschneiden; einstellbar auf „Monitore verwalten“ (0 = keine)
    AUSSERHALB_VON = '07:30'
    AUSSERHALB_BIS = '15:00'
    AUSSERHALB_MAX = 40
    def self.story_plan(datum, storys = STORYS, pausen = STORY_PAUSEN, ausserhalb = 0)
        return [] if datum.saturday? || datum.sunday? || storys.empty?
        rng = Random.new(datum.strftime('%Y%m%d').to_i * 7919 + 17)
        sek = lambda { |z| z.split(':').map(&:to_i).inject { |h, m| h * 60 + m } * 60 }
        # Plätze je Pause: so viele, wie Storys normaler Länge hineinpassen
        plaetze = []
        pausen.each_with_index do |(von, bis, anzahl), pi|
            frei = sek.call(bis) - sek.call(von)
            anzahl -= 1 while anzahl > 0 && anzahl * STORY_DAUER + (anzahl - 1) * STORY_LUECKE > frei
            anzahl.times { plaetze << pi }
        end
        # alle Plätze belegen: immer wieder neu gemischt, jede kommt erst wieder, wenn alle
        # anderen dran waren; an der Nahtstelle nie zweimal dieselbe hintereinander
        reihe = []
        while reihe.size < plaetze.size
            runde = storys.shuffle(random: rng)
            runde.push(runde.shift) if reihe.any? && runde.size > 1 && runde.first == reihe.last
            reihe.concat(runde)
        end
        reihe = reihe.first(plaetze.size)
        belegung = plaetze.each_with_index.map { |pi, i| [pi, reihe[i]] }
        # gesperrte Pausen: mit einer Story aus einer erlaubten Pause tauschen; geht das nicht,
        # fällt die Story heute aus
        gesperrt = lambda do |story, pi|
            von, bis = sek.call(pausen[pi][0]), sek.call(pausen[pi][1])
            (STORY_SPERRZEITEN[story] || []).any? { |a, b| von < sek.call(b) && bis > sek.call(a) }
        end
        belegung.each_with_index do |(pi, story), i|
            next unless story && gesperrt.call(story, pi)
            j = belegung.each_index.find { |k| k != i && !gesperrt.call(story, belegung[k][0]) && !gesperrt.call(belegung[k][1], pi) }
            if j
                belegung[i][1], belegung[j][1] = belegung[j][1], story
            else
                belegung[i][1] = nil
            end
        end
        je_pause = Hash.new { |h, k| h[k] = [] }
        belegung.each { |pi, story| je_pause[pi] << story if story }
        plan = []
        je_pause.keys.sort.each do |pi|
            liste = je_pause[pi]
            a = sek.call(pausen[pi][0])
            frei = sek.call(pausen[pi][1]) - a
            brauchen = lambda { liste.sum { |x| story_dauer(x) } + (liste.size - 1) * STORY_LUECKE }
            # passt eine lange Story nicht in diese Pause, fällt sie heute aus
            liste.delete_at(liste.index(liste.max_by { |x| story_dauer(x) })) while liste.any? && brauchen.call > frei
            next if liste.empty?
            platz = frei - brauchen.call
            versatz = Array.new(liste.size) { rng.rand * platz }.sort
            schon = 0
            liste.each_with_index do |x, i|
                plan << {:sekunde => (a + versatz[i] + schon).floor, :story => x}
                schon += story_dauer(x) + STORY_LUECKE
            end
        end
        # außerhalb der Pausen: freie Zeitstücke zwischen den Pausen, darin zufällige Startzeiten mit genug Abstand
        if ausserhalb.to_i > 0
            belegt = pausen.map { |von, bis, _| [sek.call(von), sek.call(bis)] }
            plan.each { |e| belegt << [e[:sekunde], e[:sekunde] + story_dauer(e[:story]) + STORY_LUECKE] }
            a0, a1 = sek.call(AUSSERHALB_VON), sek.call(AUSSERHALB_BIS)
            n = ausserhalb.to_i
            # zuerst Storys, die heute noch nicht dran waren (Beutel), nie zweimal hintereinander
            beutel = (storys - plan.map { |e| e[:story] }).shuffle(random: rng)
            letzte = nil
            # gleichmäßig verteilt: das Zeitfenster in n gleiche Abschnitte, in jedem eine zufällige Startzeit
            n.times do |i|
                beutel = storys.shuffle(random: rng) if beutel.empty?
                story = beutel.find { |x| x != letzte } || beutel.first
                dauer = story_dauer(story) + STORY_LUECKE
                b0 = a0 + (a1 - a0) * i / n
                b1 = [a0 + (a1 - a0) * (i + 1) / n, a1 - dauer].min
                40.times do |versuch|
                    # nach vielen Fehlversuchen (Abschnitt voller Pausen) auch im ganzen Fenster suchen
                    von, bis = versuch < 25 ? [b0, b1] : [a0, a1 - dauer]
                    next if bis <= von
                    s0 = von + (rng.rand * (bis - von)).floor
                    next if belegt.any? { |x, y| s0 < y + 30 && s0 + dauer + 30 > x }
                    plan << {:sekunde => s0, :story => story}
                    belegt << [s0, s0 + dauer]
                    beutel.delete_at(beutel.index(story))
                    letzte = story
                    break
                end
            end
            plan.sort_by! { |e| e[:sekunde] }
        end
        plan
    end
    # Treffen Wetter und Fest zusammen: Einzeltage haben Vorrang vor dem Wetter,
    # Festzeiten über mehrere Tage (Advent, Ostern) lassen dem Wetter den Vortritt.
    FESTE_EINZELTAG = %w(valentinstag fasching sommerferien nikolaus schulanfang adventskonzert forschertag).freeze
    # Schultermine, die auf „Monitore verwalten“ eingetragen werden (je ein Tag)
    SCHULTERMIN_MOTIVE = {'adventskonzert' => 'Adventskonzert', 'forschertag' => 'Forschertag'}.freeze

    # Reihenfolge, wenn mehrere Warnungen gleichzeitig gelten: das, was man
    # draußen am deutlichsten merkt, gewinnt.
    VORRANG = %w(gewitter schnee regen sturm glatteis frost hitze).freeze

    # Level im warnings.json des DWD: 1 Vorabinformation, 2 Wetterwarnung (gelb),
    # 3 markantes Wetter (orange), 4 Unwetter (rot), 5 extremes Unwetter (violett),
    # 10 starke Hitze, 11 extreme Hitze.
    #
    # Je Effekt lässt sich auf „Monitore verwalten“ einstellen, ob er erscheint
    # und ab welcher Stufe. Ohne Einstellung gilt das hier. Sturm erst ab rot,
    # weil Sturmböen (orange) in Berlin häufig sind; Schnee schon ab gelb (beim
    # Schnee zeigt die Stufe sich am Monitor: Streufahrzeug ab orange, Pistenraupen ab rot).
    REGELN_STANDARD = {
        'schnee' => {:an => true, :ab => 2}, 'regen' => {:an => true, :ab => 3},
        'gewitter' => {:an => true, :ab => 3}, 'sturm' => {:an => true, :ab => 4},
        'glatteis' => {:an => true, :ab => 3}, 'frost' => {:an => true, :ab => 3},
        'hitze' => {:an => true, :ab => 10},
    }.freeze
    STUFEN_WAEHLBAR = [2, 3, 4, 5].freeze
    STUFEN_HITZE = [10, 11].freeze

    # Welche Meldungen des DWD zu welchem Effekt gehören (für die Verwaltungsseite;
    # die Zuordnung selbst macht effekt_art an den Wörtern im Ereignisnamen fest).
    PHAENOMENE = {
        'schnee' => ['Leichter Schneefall', 'Schneefall', 'Starker Schneefall', 'Extrem starker Schneefall', 'Schneeverwehung', 'Starke Schneeverwehung'],
        'regen' => ['Starkregen', 'Heftiger Starkregen', 'Extrem heftiger Starkregen', 'Dauerregen', 'Ergiebiger Dauerregen', 'Extrem ergiebiger Dauerregen'],
        'gewitter' => ['Gewitter', 'Starkes Gewitter', 'Schweres Gewitter (mit Orkanböen, Starkregen oder Hagel)', 'Extremes Gewitter'],
        'sturm' => ['Windböen', 'Sturmböen', 'Schwere Sturmböen', 'Orkanartige Böen', 'Orkanböen', 'Extreme Orkanböen', 'Sturm, Starkwind'],
        'glatteis' => ['Glätte', 'Glatteis', 'Gefrierender Regen'],
        'frost' => ['Frost', 'Strenger Frost'],
        'hitze' => ['Starke Hitze', 'Extreme Hitze'],
    }.freeze
    PHAENOMENE_OHNE_EFFEKT = ['Nebel', 'Tauwetter', 'UV-Strahlung', 'Leiterseilschwingungen'].freeze

    # Einstellungen aus der Datenbank mit den Standardwerten ergänzen und prüfen
    def self.regeln(gespeichert = {})
        REGELN_STANDARD.each_with_object({}) do |(effekt, standard), r|
            g = (gespeichert || {})[effekt] || {}
            erlaubt = effekt == 'hitze' ? STUFEN_HITZE : STUFEN_WAEHLBAR
            ab = g[:ab].to_i
            r[effekt] = {
                :an => g.key?(:an) ? !!g[:an] : standard[:an],
                :ab => erlaubt.include?(ab) ? ab : standard[:ab],
            }
        end
    end

    # Liest die Antwort des DWD. Sie ist JSONP: warnWetter.loadWarnings({...});
    def self.parse_dwd(text)
        text = text.to_s.dup.force_encoding('UTF-8')
        text = text.encode('UTF-8', 'ISO-8859-1') unless text.valid_encoding?
        start = text.index('{')
        stop = text.rindex('}')
        return nil unless start && stop && stop > start
        JSON.parse(text[start..stop])
    rescue JSON::ParserError
        nil
    end

    # Zu welchem Effekt eine Meldung gehört, egal wie stark – oder nil
    # (Nebel, Tauwetter, UV, …)
    def self.effekt_art(w)
        event = w['event'].to_s.upcase
        if event.include?('HITZE') then 'hitze'
        elsif event.include?('GEWITTER') then 'gewitter'
        elsif event.include?('SCHNEE') then 'schnee'
        # gefrierender Regen ist Glatteis (vor „Regen“ prüfen)
        elsif event.include?('GEFRIER') || event.include?('GLATTEIS') || event.include?('GLÄTTE') then 'glatteis'
        elsif event.include?('FROST') then 'frost'
        elsif event.include?('REGEN') then 'regen'
        elsif event.include?('ORKAN') || event.include?('STURM') || event.include?('BÖEN') || event.include?('STARKWIND') then 'sturm'
        end
    end

    # Ordnet eine einzelne Warnung einem Effekt zu – oder nil, wenn der Effekt
    # ausgeschaltet ist oder die Warnung unter der eingestellten Stufe liegt.
    # Ergebnis: [effekt, staerke 1..3]
    def self.effekt_fuer_warnung(w, regeln = REGELN_STANDARD)
        art = effekt_art(w)
        return nil unless art
        regel = regeln[art] || REGELN_STANDARD[art]
        level = w['level'].to_i
        return nil unless regel[:an] && level >= regel[:ab]
        if art == 'hitze'
            [art, level >= 11 ? 3 : 2]
        else
            [art, [[level - 2, 1].max, 3].min]
        end
    end

    # Sucht aus allen Warnungen die für die Warnzelle heraus, die gerade gelten,
    # und liefert den wichtigsten Effekt:
    # {:effekt, :staerke, :titel, :bis} oder nil
    def self.wetter(daten, warncell, now = Time.now, regeln = REGELN_STANDARD)
        return nil unless daten.is_a?(Hash)
        liste = (daten['warnings'] || {})[warncell.to_s] || []
        now_ms = (now.to_f * 1000).to_i
        kandidaten = []
        liste.each do |w|
            next unless w.is_a?(Hash)
            start = w['start']
            ende = w['end']
            next if start && now_ms < start.to_i
            next if ende && now_ms >= ende.to_i
            e = effekt_fuer_warnung(w, regeln)
            next unless e
            k = {
                :effekt => e[0],
                :staerke => e[1],
                :titel => titel(w['event']),
                :bis => ende ? ende.to_i : nil,
                :stufe => w['level'].to_i,
            }
            k[:zeus] = true if e[0] == 'gewitter'   # Zeus kommt bei jedem Gewitter (Wunsch Jonas)
            kandidaten << k
        end
        kandidaten.min_by { |k| [VORRANG.index(k[:effekt]), -k[:staerke]] }
    end

    STUFEN = {
        1 => 'Vorabinformation', 2 => 'Wetterwarnung (gelb)', 3 => 'Markantes Wetter (orange)',
        4 => 'Unwetterwarnung (rot)', 5 => 'Warnung vor extremem Unwetter (violett)',
        10 => 'Hitzewarnung', 11 => 'Warnung vor extremer Hitze',
    }.freeze

    # Alle Warnungen des DWD für die Warnzelle, die jetzt gelten oder noch
    # kommen – für die Verwaltungsseite, damit man sieht, was der DWD meldet und
    # warum (nicht) etwas auf den Monitoren passiert. Texte kommen vom DWD.
    def self.warnungen(daten, warncell, now = Time.now, regeln = REGELN_STANDARD)
        return [] unless daten.is_a?(Hash)
        now_ms = (now.to_f * 1000).to_i
        liste = (daten['warnings'] || {})[warncell.to_s] || []
        liste.select { |w| w.is_a?(Hash) && !(w['end'] && now_ms >= w['end'].to_i) }.map do |w|
            e = effekt_fuer_warnung(w, regeln)
            {
                :titel => titel(w['event']),
                :stufe => w['level'].to_i,
                :stufe_text => STUFEN[w['level'].to_i] || "Stufe #{w['level']}",
                :beginn => w['start'] ? w['start'].to_i : nil,
                :ende => w['end'] ? w['end'].to_i : nil,
                :gilt_jetzt => !(w['start'] && now_ms < w['start'].to_i),
                :gebiet => w['regionName'].to_s[0, 200],
                :ueberschrift => w['headline'].to_s[0, 300],
                :beschreibung => w['description'].to_s[0, 2000],
                :hinweise => w['instruction'].to_s[0, 2000],
                :effekt => e ? e[0] : nil,
                :art => effekt_art(w),
            }
        end.sort_by { |w| [w[:gilt_jetzt] ? 0 : 1, -w[:stufe], w[:beginn] || 0] }
    end


    # „STARKER SCHNEEFALL“ → „Starker Schneefall“
    NOMEN =%w(schneefall schneeverwehung regen starkregen dauerregen gewitter hagel
               hitze frost glatteis glätte sturm sturmböen orkanböen böen).freeze

    def self.titel(event)
        woerter = event.to_s.downcase.split(' ')
        woerter.each_with_index.map { |w, i| (i == 0 || NOMEN.include?(w)) ? w.capitalize : w }.join(' ')
    end

    # Test auf den echten Monitoren („Monitore verwalten“): wie lange er läuft und
    # was er zeigt – [wetter, fest] wie bei echtem Wetter bzw. einem echten Fest,
    # bei einer Story [nil, nil, name].
    # Test auf den echten Monitoren: genau ein Durchlauf (Jonas, 19.11.) – eine Story so lange,
    # wie sie höchstens dauert, ein Wetter- oder Festeffekt so lange wie in der Vorschau
    TEST_EFFEKT_SEKUNDEN = 45
    def self.test_dauer(name)
        STORYS.include?(name) ? story_dauer(name) + 10 : TEST_EFFEKT_SEKUNDEN
    end
    def self.test_soll(name)
        if EFFEKTE.include?(name)
            w = {:effekt => name, :staerke => 2, :titel => 'Test', :bis => nil}
            w[:zeus] = true if name == 'gewitter'
            return [w, nil]
        end
        return [nil, {:fest => name, :nah => true}] if FESTE.include?(name)
        return [nil, nil, name] if STORYS.include?(name)
        [nil, nil]
    end

    # Ostersonntag nach dem gregorianischen Kalender (Algorithmus von Meeus,
    # Jones und Butcher)
    def self.ostersonntag(jahr)
        a = jahr % 19
        b = jahr / 100
        c = jahr % 100
        d = b / 4
        e = b % 4
        f = (b + 8) / 25
        g = (b - f + 1) / 3
        h = (19 * a + b - d - g + 15) % 30
        i = c / 4
        k = c % 4
        l = (32 + 2 * e + 2 * i - h - k) % 7
        m = (a + 11 * h + 22 * l) / 451
        monat = (h + l - 7 * m + 114) / 31
        tag = ((h + l - 7 * m + 114) % 31) + 1
        Date.new(jahr, monat, tag)
    end

    # Welches Fest gerade ist: {:fest, :nah} oder nil.
    # Weihnachten: 1. bis 26. Dezember die Lichterkette; „nah“ ab dem
    # 16. Dezember, erst dann fliegt der Weihnachtsmann (Wunsch der Schule).
    # Ostern: der Osterhase hoppelt ab einer Woche vor Beginn der Osterferien
    # (aus dem Ferienkalender des Dashboards, für uns Berlin) bis Ostermontag.
    # Ohne Ferienkalender: ab zwei Wochen vor Ostersonntag.
    # ferien: [{:from => 'JJJJ-MM-TT', :to => …, :title => 'Osterferien'}, …]
    #
    # Valentinstag: 14. Februar. Fasching: Rosenmontag und Faschingsdienstag
    # (48 und 47 Tage vor Ostersonntag). Letzter Schultag vor den Sommerferien:
    # der letzte Werktag vor Beginn der Sommerferien laut Ferienkalender, der kein
    # Ferien- oder Feiertag ist.
    # Liefert [wetter, fest, zurueckgestellt]: höchstens einer von beiden läuft;
    # zurueckgestellt nennt den Effekt, der gerade ruht ('wetter' oder 'fest'), sonst nil.
    def self.vorrang(wetter, fest)
        return [wetter, fest, nil] unless wetter && fest
        if FESTE_EINZELTAG.include?(fest[:fest])
            [nil, fest, 'wetter']
        else
            [wetter, nil, 'fest']
        end
    end

    # zeit: aktuelle Uhrzeit (Time); der Schulanfang endet um 12 Uhr, danach sind
    # Einschulungen. Ohne zeit (Tests) gilt der ganze Tag.
    # Tages-Designs (Jonas, 24.11.): ein eigener Look für den ganzen Flur-Monitor an bestimmten Tagen,
    # datumsbezogen auf „Monitore verwalten“ eingetragen. Weitere Designs kommen später hier dazu.
    # Die Looks sind eigene Gestaltungen (keine Namen, Figuren oder Bilder aus Spielen oder Filmen).
    LOOKS = {'klotzchen' => 'Klötzchen-Tag', 'kreide' => 'Kreidetafel-Tag', 'bahnhof' => 'Bahnhofs-Tag', 'flughafen' => 'Flughafen-Tag', 'konzert' => 'Konzert-Tag'}.freeze

    # Welches Design gilt an diesem Tag? termine: [{:look, :datum, :bis}]; der erste passende gewinnt.
    def self.look_heute(datum, termine)
        tag = datum.to_s
        t = (termine || []).find do |x|
            bis = x[:bis].to_s.empty? ? x[:datum].to_s : x[:bis].to_s
            x[:datum].to_s <= tag && tag <= bis && LOOKS.include?(x[:look])
        end
        t ? t[:look] : nil
    end

    # Ein eingetragener Schultermin geht an seinen Tagen allen Festen vor.
    # termine: [{:datum => 'JJJJ-MM-TT', :bis => 'JJJJ-MM-TT' oder leer, :motiv => …}]
    def self.schultermin(datum, termine)
        tag = datum.to_s
        t = (termine || []).find do |x|
            bis = x[:bis].to_s.empty? ? x[:datum].to_s : x[:bis].to_s
            x[:datum].to_s <= tag && tag <= bis && SCHULTERMIN_MOTIVE.include?(x[:motiv])
        end
        t ? {:fest => t[:motiv], :nah => true} : nil
    end

    # Übersicht „Feste und besondere Tage“ (Monitore verwalten): je Fest Name, was gezeigt wird, Regel der Automatik.
    # Je Fest lässt sich einstellen: automatisch, eigener Tag/Zeitraum (statt des automatischen Termins in der Nähe) oder aus.
    FESTE_UEBERSICHT = [
        ['nikolaus', 'Nikolaus', 'Geputzte Stiefel voller Süßigkeiten, im Laufe des Tages bleiben die Verpackungen übrig.', '6. Dezember (fällt er aufs Wochenende: der Freitag davor bzw. der Montag danach)'],
        ['weihnachten', 'Weihnachten', 'Lichterkette, alle 1,5–2 Minuten bringt der Weihnachtsmann Geschenke, ein Wichtel sammelt sie wieder ein.', '16. bis 26. Dezember'],
        ['valentinstag', 'Valentinstag', 'Herzen, Herzballons und Amor, der jede Minute eine andere Klasse trifft.', '14. Februar (fällt er aufs Wochenende: der Freitag davor)'],
        ['fasching', 'Fasching', 'Konfetti, Luftschlangen und Konfettikanonen.', 'Rosenmontag und Faschingsdienstag'],
        ['ostern', 'Ostern', 'Der Osterhase hoppelt durchs Bild und versteckt Eier.', 'eine Woche vor den Osterferien bis Ostermontag'],
        ['sommerferien', 'Letzter Schultag vor den Sommerferien', 'Sonne und Flugzeug mit Banner.', 'aus dem Ferienkalender'],
        ['schulanfang', 'Erster Schultag nach den Sommerferien', 'Flugzeug mit „Willkommen zurück!“.', 'aus dem Ferienkalender, bis 12 Uhr'],
    ].freeze
    FEST_MODI = %w(auto eigen aus).freeze
    # so weit um einen eigenen Zeitraum herum entfällt der automatische Termin (in anderen Jahren gilt wieder die Automatik)
    FEST_EIGEN_UMKREIS = 90
    FEST_EIGEN_MAX_TAGE = 31

    # einstellungen: {'nikolaus' => {:modus => 'eigen', :von => 'JJJJ-MM-TT', :bis => 'JJJJ-MM-TT' oder ''}, …}
    def self.fest(datum = Date.today, ferien = [], zeit = nil, einstellungen = {})
        einstellungen ||= {}
        eigene = {}
        einstellungen.each do |key, e|
            next unless e[:modus] == 'eigen'
            von = (Date.parse(e[:von].to_s) rescue nil)
            bis = e[:bis].to_s.empty? ? von : (Date.parse(e[:bis].to_s) rescue nil)
            eigene[key] = [von, bis] if von && bis
        end
        # ein eigener Tag/Zeitraum gilt immer an seinen Tagen
        FESTE_UEBERSICHT.each do |key, *_|
            von, bis = eigene[key]
            return {:fest => key, :nah => true} if von && datum >= von && datum <= bis
        end
        f = fest_automatisch(datum, ferien, zeit)
        return f unless f
        e = einstellungen[f[:fest]]
        return nil if e && e[:modus] == 'aus'
        if eigene[f[:fest]]
            von, bis = eigene[f[:fest]]
            return nil if datum >= von - FEST_EIGEN_UMKREIS && datum <= bis + FEST_EIGEN_UMKREIS
        end
        f
    end

    # Für die Übersicht: je Fest der nächste Zeitraum (ab heute), an dem es auf den Monitoren läuft – mit den Einstellungen
    def self.feste_uebersicht(heute, ferien, einstellungen = {})
        einstellungen ||= {}
        naechste = {}
        (0..400).each do |i|
            d = heute + i
            f = fest(d, ferien, nil, einstellungen)
            FESTE_UEBERSICHT.each do |key, *_|
                n = naechste[key]
                next if n && n[:fertig]
                if f && f[:fest] == key
                    if n then n[:bis] = d else naechste[key] = {:von => d, :bis => d} end
                elsif n
                    n[:fertig] = true
                end
            end
            break if naechste.size == FESTE_UEBERSICHT.size && naechste.values.all? { |n| n[:fertig] }
        end
        FESTE_UEBERSICHT.map do |key, name, zeigt, regel|
            e = einstellungen[key] || {}
            n = naechste[key]
            {:fest => key, :name => name, :zeigt => zeigt, :regel => regel,
             :modus => FEST_MODI.include?(e[:modus]) ? e[:modus] : 'auto',
             :eigen_von => e[:von].to_s, :eigen_bis => e[:bis].to_s,
             :von => n ? n[:von].to_s : nil, :bis => n ? n[:bis].to_s : nil,
             :heute => !!(n && n[:von] == heute)}
        end
    end

    def self.fest_automatisch(datum = Date.today, ferien = [], zeit = nil)
        # Nikolaus (Stiefel mit Süßigkeiten) geht der Adventsdeko vor
        return {:fest => 'nikolaus', :nah => true} if datum == nikolaustag(datum.year)
        # Advent erst ab dem 16. Dezember (Jonas, 29.11.: die Lichterkette ab 1.12. war zu lang); dann mit Weihnachtsmann
        if datum.month == 12 && datum.day >= 16 && datum.day <= 26
            return {:fest => 'weihnachten', :nah => true}
        end
        return {:fest => 'valentinstag', :nah => true} if datum == valentinstag(datum.year)
        ostern = ostersonntag(datum.year)
        return {:fest => 'fasching', :nah => true} if datum == ostern - 48 || datum == ostern - 47
        return {:fest => 'sommerferien', :nah => true} if datum == letzter_schultag_vor_sommerferien(datum.year, ferien)
        if datum == erster_schultag_nach_sommerferien(datum.year, ferien) && (zeit.nil? || zeit.hour < 12)
            return {:fest => 'schulanfang', :nah => true}
        end
        ferienbeginn = osterferien_beginn(ostern, ferien)
        beginn = ferienbeginn ? ferienbeginn - 7 : ostern - 14
        if datum >= beginn && datum <= ostern + 1
            return {:fest => 'ostern', :nah => datum >= beginn + 4}
        end
        nil
    end

    # Letzter Schultag vor den Sommerferien eines Jahres – oder nil ohne Ferienkalender
    def self.letzter_schultag_vor_sommerferien(jahr, ferien)
        frei = []
        beginn = nil
        (ferien || []).each do |f|
            von = Date.parse(f[:from].to_s) rescue nil
            bis = Date.parse((f[:to] || f[:from]).to_s) rescue nil
            next unless von && bis
            frei << (von..bis)
            beginn = von if f[:title].to_s =~ /sommer/i && von.year == jahr
        end
        return nil unless beginn
        tag = beginn - 1
        tag -= 1 while tag.saturday? || tag.sunday? || frei.any? { |r| r.cover?(tag) }
        tag
    end

    # Beginn der Osterferien im Jahr dieses Osterfests (die Ferien mit „Oster“
    # im Titel, die am nächsten an Ostern liegen) – oder nil
    # Erster Schultag nach den Sommerferien (in Berlin der Montag nach den Ferien)
    def self.erster_schultag_nach_sommerferien(jahr, ferien)
        frei = []
        ende = nil
        (ferien || []).each do |f|
            von = Date.parse(f[:from].to_s) rescue nil
            bis = Date.parse((f[:to] || f[:from]).to_s) rescue nil
            next unless von && bis
            frei << (von..bis)
            ende = bis if f[:title].to_s =~ /sommer/i && von.year == jahr
        end
        return nil unless ende
        tag = ende + 1
        tag += 1 while tag.saturday? || tag.sunday? || frei.any? { |r| r.cover?(tag) }
        tag
    end

    # Nikolaus am 6. Dezember; fällt er aufs Wochenende, der nächstgelegene Schultag
    # (Samstag → Freitag davor, Sonntag → Montag danach)
    # Valentinstag; fällt der 14. Februar aufs Wochenende, der Freitag davor (Jonas, 29.11.)
    def self.valentinstag(jahr)
        tag = Date.new(jahr, 2, 14)
        tag -= 1 while tag.saturday? || tag.sunday?
        tag
    end

    def self.nikolaustag(jahr)
        tag = Date.new(jahr, 12, 6)
        return tag - 1 if tag.saturday?
        return tag + 1 if tag.sunday?
        tag
    end

    def self.osterferien_beginn(ostern, ferien)
        kandidaten = (ferien || []).map do |f|
            next nil unless f[:title].to_s =~ /oster/i
            beginn = Date.parse(f[:from].to_s) rescue nil
            next nil unless beginn && (beginn - ostern).abs <= 21
            beginn
        end.compact
        kandidaten.min_by { |b| (b - ostern).abs }
    end
end
