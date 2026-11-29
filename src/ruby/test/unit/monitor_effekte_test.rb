require_relative 'test_helper'
require_app 'monitor_effekte'

class MonitorEffekteTest < Minitest::Test
    JETZT = Time.at(1_800_000_000)
    MS = 1_800_000_000_000

    def warnung(event, level, start: MS - 3_600_000, ende: MS + 3_600_000)
        {'event' => event, 'level' => level, 'start' => start, 'end' => ende, 'type' => 0}
    end

    def daten(*warnungen)
        {'warnings' => {'111000000' => warnungen, '106535000' => [warnung('STARKER SCHNEEFALL', 4)]}}
    end

    def test_reads_the_jsonp_answer_of_the_dwd
        text = 'warnWetter.loadWarnings({"time":1,"warnings":{"111000000":[{"event":"WINDBÖEN","level":2}]},"vorabInformation":{}});'
        d = MonitorEffekte.parse_dwd(text.b)
        assert_equal 'WINDBÖEN', d['warnings']['111000000'][0]['event']
        assert_nil MonitorEffekte.parse_dwd('Wartungsarbeiten')
        assert_nil MonitorEffekte.parse_dwd(nil)
    end

    def test_only_strong_weather_gets_an_effect
        # Schnee schon ab gelb (Wunsch Jonas 18.11.)
        assert_equal 'schnee', MonitorEffekte.wetter(daten(warnung('SCHNEEFALL', 2)), '111000000', JETZT)[:effekt]
        assert_nil MonitorEffekte.wetter(daten(warnung('GEWITTER', 2)), '111000000', JETZT)
        assert_nil MonitorEffekte.wetter(daten(warnung('STURMBÖEN', 3)), '111000000', JETZT)
        assert_nil MonitorEffekte.wetter(daten(warnung('SCHWERE STURMBÖEN', 3)), '111000000', JETZT)
        assert_nil MonitorEffekte.wetter(daten(warnung('DICHTER NEBEL', 3)), '111000000', JETZT)
        assert_nil MonitorEffekte.wetter(daten(warnung('STARKES TAUWETTER', 3)), '111000000', JETZT)
        assert_equal 'schnee', MonitorEffekte.wetter(daten(warnung('STARKER SCHNEEFALL', 3)), '111000000', JETZT)[:effekt]
        assert_equal 'regen', MonitorEffekte.wetter(daten(warnung('STARKREGEN', 3)), '111000000', JETZT)[:effekt]
        assert_equal 'gewitter', MonitorEffekte.wetter(daten(warnung('STARKES GEWITTER', 3)), '111000000', JETZT)[:effekt]
        assert_equal 'sturm', MonitorEffekte.wetter(daten(warnung('ORKANARTIGE BÖEN', 4)), '111000000', JETZT)[:effekt]
        assert_equal 'glatteis', MonitorEffekte.wetter(daten(warnung('GLATTEIS', 4)), '111000000', JETZT)[:effekt]
        assert_equal 'frost', MonitorEffekte.wetter(daten(warnung('STRENGER FROST', 3)), '111000000', JETZT)[:effekt]
        assert_nil MonitorEffekte.wetter(daten(warnung('FROST', 2)), '111000000', JETZT)
        # die DWD-Stufe geht mit (Schnee: Streufahrzeug ab orange, Pistenraupen ab rot)
        assert_equal 4, MonitorEffekte.wetter(daten(warnung('STARKER SCHNEEFALL', 4)), '111000000', JETZT)[:stufe]
        assert_equal 'hitze', MonitorEffekte.wetter(daten(warnung('STARKE HITZE', 10)), '111000000', JETZT)[:effekt]
    end

    def test_strength_follows_the_warning_level
        assert_equal 1, MonitorEffekte.wetter(daten(warnung('STARKER SCHNEEFALL', 3)), '111000000', JETZT)[:staerke]
        assert_equal 2, MonitorEffekte.wetter(daten(warnung('EXTREM STARKER SCHNEEFALL', 4)), '111000000', JETZT)[:staerke]
        assert_equal 3, MonitorEffekte.wetter(daten(warnung('EXTREM STARKER SCHNEEFALL', 5)), '111000000', JETZT)[:staerke]
        assert_equal 2, MonitorEffekte.wetter(daten(warnung('STARKE HITZE', 10)), '111000000', JETZT)[:staerke]
        assert_equal 3, MonitorEffekte.wetter(daten(warnung('EXTREME HITZE', 11)), '111000000', JETZT)[:staerke]
    end

    def test_only_warnings_of_the_own_cell_that_apply_now
        assert_nil MonitorEffekte.wetter(daten, '111000000', JETZT)
        assert_nil MonitorEffekte.wetter(daten, '999999999', JETZT)
        spaeter = warnung('STARKER SCHNEEFALL', 3, start: MS + 60_000)
        vorbei = warnung('STARKER SCHNEEFALL', 3, ende: MS)
        assert_nil MonitorEffekte.wetter(daten(spaeter, vorbei), '111000000', JETZT)
        assert_nil MonitorEffekte.wetter(nil, '111000000', JETZT)
    end

    def test_thunderstorm_wins_and_title_and_end_are_given
        w = MonitorEffekte.wetter(daten(warnung('STARKREGEN', 3), warnung('SCHWERES GEWITTER mit HEFTIGEM STARKREGEN', 4)), '111000000', JETZT)
        assert_equal 'gewitter', w[:effekt]
        assert_equal 'Schweres Gewitter mit heftigem Starkregen', w[:titel]
        assert_equal MS + 3_600_000, w[:bis]
        assert_equal 'Orkanartige Böen', MonitorEffekte.titel('ORKANARTIGE BÖEN')
    end

    def test_settings_switch_effects_off_and_move_the_threshold
        regeln = MonitorEffekte.regeln('schnee' => {:an => false}, 'regen' => {:ab => 2}, 'sturm' => {:ab => 3},
                                       'hitze' => {:ab => 11}, 'frost' => {:ab => 99})
        assert_nil MonitorEffekte.wetter(daten(warnung('STARKER SCHNEEFALL', 4)), '111000000', JETZT, regeln)
        assert_equal 'regen', MonitorEffekte.wetter(daten(warnung('DAUERREGEN', 2)), '111000000', JETZT, regeln)[:effekt]
        assert_equal 'sturm', MonitorEffekte.wetter(daten(warnung('STURMBÖEN', 3)), '111000000', JETZT, regeln)[:effekt]
        assert_nil MonitorEffekte.wetter(daten(warnung('STARKE HITZE', 10)), '111000000', JETZT, regeln)
        assert_equal 'hitze', MonitorEffekte.wetter(daten(warnung('EXTREME HITZE', 11)), '111000000', JETZT, regeln)[:effekt]
        # unbekannte Stufe → Standard (orange)
        assert_equal 3, regeln['frost'][:ab]
        assert_equal({:an => true, :ab => 2}, MonitorEffekte.regeln({})['schnee'])
    end

    def test_warning_list_for_the_admin_page
        liste = MonitorEffekte.warnungen(daten(warnung('WINDBÖEN', 2), warnung('STARKER SCHNEEFALL', 3, start: MS + 3_600_000)), '111000000', JETZT)
        assert_equal ['Windböen', 'Starker Schneefall'], liste.map { |w| w[:titel] }
        assert_equal [nil, 'schnee'], liste.map { |w| w[:effekt] }
        assert_equal ['sturm', 'schnee'], liste.map { |w| w[:art] }
        assert_equal [true, false], liste.map { |w| w[:gilt_jetzt] }
        assert_equal 'Wetterwarnung (gelb)', liste[0][:stufe_text]
    end

    def test_zeus_comes_with_every_thunderstorm
        (0...20).each do |i|
            w = warnung('STARKES GEWITTER', 3, start: MS - i * 60_000)
            assert_equal true, MonitorEffekte.wetter(daten(w), '111000000', JETZT)[:zeus]
        end
        assert_nil MonitorEffekte.wetter(daten(warnung('STARKER SCHNEEFALL', 3)), '111000000', JETZT)[:zeus]
    end

    def test_easter_bunny_starts_a_week_before_the_easter_holidays
        # Berlin 2027: Osterferien 22.3.–2.4., Ostersonntag 28.3.
        ferien = [{:from => '2027-03-22', :to => '2027-04-02', :title => 'Osterferien'},
                  {:from => '2027-02-01', :to => '2027-02-06', :title => 'Winterferien'}]
        assert_nil MonitorEffekte.fest(Date.new(2027, 3, 14), ferien)
        assert_equal 'ostern', MonitorEffekte.fest(Date.new(2027, 3, 15), ferien)[:fest]
        assert_equal 'ostern', MonitorEffekte.fest(Date.new(2027, 3, 29), ferien)[:fest]
        assert_nil MonitorEffekte.fest(Date.new(2027, 3, 30), ferien)
        assert_equal Date.new(2027, 3, 22), MonitorEffekte.osterferien_beginn(Date.new(2027, 3, 28), ferien)
        assert_nil MonitorEffekte.osterferien_beginn(Date.new(2027, 3, 28), [])
    end

    def test_valentine_carnival_and_last_school_day
        assert_equal 'valentinstag', MonitorEffekte.fest(Date.new(2028, 2, 14))[:fest]          # ein Montag
        assert_equal 'valentinstag', MonitorEffekte.fest(Date.new(2027, 2, 12))[:fest]          # der 14.2.2027 ist ein Sonntag: Freitag davor
        assert_nil MonitorEffekte.fest(Date.new(2027, 2, 14))
        # Ostern 2027: 28.3. → Rosenmontag 8.2., Faschingsdienstag 9.2.
        assert_equal 'fasching', MonitorEffekte.fest(Date.new(2027, 2, 8))[:fest]
        assert_equal 'fasching', MonitorEffekte.fest(Date.new(2027, 2, 9))[:fest]
        assert_nil MonitorEffekte.fest(Date.new(2027, 2, 10))
        # Sommerferien beginnen an einem Donnerstag; der Mittwoch davor ist Feiertag
        ferien = [{:from => '2027-07-08', :to => '2027-08-20', :title => 'Sommerferien'},
                  {:from => '2027-07-07', :to => '2027-07-07', :title => 'Unterrichtsfrei'}]
        assert_equal Date.new(2027, 7, 6), MonitorEffekte.letzter_schultag_vor_sommerferien(2027, ferien)
        assert_equal 'sommerferien', MonitorEffekte.fest(Date.new(2027, 7, 6), ferien)[:fest]
        assert_nil MonitorEffekte.fest(Date.new(2027, 7, 5), ferien)
        assert_nil MonitorEffekte.letzter_schultag_vor_sommerferien(2027, [])
    end

    def test_single_days_beat_the_weather_feast_periods_give_way
        sturm = {:effekt => 'sturm', :staerke => 2, :titel => 'Orkanböen', :bis => nil}
        assert_equal [nil, {:fest => 'valentinstag', :nah => true}, 'wetter'],
                     MonitorEffekte.vorrang(sturm, {:fest => 'valentinstag', :nah => true})
        assert_equal [nil, {:fest => 'fasching', :nah => true}, 'wetter'],
                     MonitorEffekte.vorrang(sturm, {:fest => 'fasching', :nah => true})
        assert_equal [nil, {:fest => 'sommerferien', :nah => true}, 'wetter'],
                     MonitorEffekte.vorrang(sturm, {:fest => 'sommerferien', :nah => true})
        assert_equal [sturm, nil, 'fest'], MonitorEffekte.vorrang(sturm, {:fest => 'weihnachten', :nah => true})
        assert_equal [sturm, nil, 'fest'], MonitorEffekte.vorrang(sturm, {:fest => 'ostern', :nah => false})
        assert_equal [sturm, nil, nil], MonitorEffekte.vorrang(sturm, nil)
        assert_equal [nil, {:fest => 'ostern', :nah => true}, nil], MonitorEffekte.vorrang(nil, {:fest => 'ostern', :nah => true})
        assert_equal [nil, nil, nil], MonitorEffekte.vorrang(nil, nil)
    end

    def test_nikolaus_moves_to_the_nearest_school_day
        assert_equal Date.new(2027, 12, 6), MonitorEffekte.nikolaustag(2027)   # Montag
        assert_equal Date.new(2025, 12, 5), MonitorEffekte.nikolaustag(2025)   # Samstag → Freitag
        assert_equal Date.new(2026, 12, 7), MonitorEffekte.nikolaustag(2026)   # Sonntag → Montag
        assert_equal({:fest => 'nikolaus', :nah => true}, MonitorEffekte.fest(Date.new(2026, 12, 7)))
        assert_nil MonitorEffekte.fest(Date.new(2026, 12, 6))
        assert_nil MonitorEffekte.fest(Date.new(2026, 12, 8))
        assert_equal [nil, {:fest => 'nikolaus', :nah => true}, 'wetter'],
                     MonitorEffekte.vorrang({:effekt => 'schnee', :staerke => 1}, {:fest => 'nikolaus', :nah => true})
    end

    def test_first_school_day_after_summer_until_noon
        ferien = [{:title => 'Sommerferien', :from => '2027-07-08', :to => '2027-08-20'}]
        assert_equal Date.new(2027, 8, 23), MonitorEffekte.erster_schultag_nach_sommerferien(2027, ferien)
        tag = Date.new(2027, 8, 23)
        assert_equal({:fest => 'schulanfang', :nah => true}, MonitorEffekte.fest(tag, ferien))
        assert_equal({:fest => 'schulanfang', :nah => true}, MonitorEffekte.fest(tag, ferien, Time.new(2027, 8, 23, 11, 59)))
        assert_nil MonitorEffekte.fest(tag, ferien, Time.new(2027, 8, 23, 12, 0))
        assert_nil MonitorEffekte.fest(Date.new(2027, 8, 24), ferien, Time.new(2027, 8, 24, 9, 0))
        assert_equal [nil, {:fest => 'schulanfang', :nah => true}, 'wetter'],
                     MonitorEffekte.vorrang({:effekt => 'hitze', :staerke => 2}, {:fest => 'schulanfang', :nah => true})
    end

    def test_rain_storm_and_freezing_rain_map_to_the_right_effect
        art = ->(ereignis) { MonitorEffekte.effekt_art('event' => ereignis) }
        %w(STARKREGEN DAUERREGEN).each { |e| assert_equal 'regen', art.call(e) }
        assert_equal 'regen', art.call('EXTREM ERGIEBIGER DAUERREGEN')
        assert_equal 'glatteis', art.call('GEFRIERENDER REGEN')
        assert_equal 'glatteis', art.call('GLATTEIS')
        assert_equal 'glatteis', art.call('GLÄTTE')
        assert_equal 'frost', art.call('STRENGER FROST')
        assert_equal 'schnee', art.call('SCHNEEREGEN')
        %w(ORKANBÖEN STURMBÖEN WINDBÖEN STARKWIND).each { |e| assert_equal 'sturm', art.call(e) }
        assert_equal 'sturm', art.call('EXTREME ORKANBÖEN')
        assert_equal 'gewitter', art.call('SCHWERES GEWITTER mit ORKANBÖEN')
    end

    def test_school_dates_beat_feasts_and_weather
        termine = [{:datum => '2026-12-09', :motiv => 'adventskonzert', :titel => 'Adventskonzert'},
                   {:datum => '2027-02-24', :motiv => 'forschertag', :titel => ''},
                   {:datum => '2027-03-01', :motiv => 'unbekannt'}]
        assert_equal({:fest => 'adventskonzert', :nah => true}, MonitorEffekte.schultermin(Date.new(2026, 12, 9), termine))
        assert_equal({:fest => 'forschertag', :nah => true}, MonitorEffekte.schultermin(Date.new(2027, 2, 24), termine))
        assert_nil MonitorEffekte.schultermin(Date.new(2027, 3, 1), termine)
        assert_nil MonitorEffekte.schultermin(Date.new(2026, 12, 10), termine)
        assert_nil MonitorEffekte.schultermin(Date.new(2026, 12, 9), nil)
        # Forschertage über drei Tage
        drei = [{:datum => '2027-06-14', :bis => '2027-06-16', :motiv => 'forschertag'}]
        assert_nil MonitorEffekte.schultermin(Date.new(2027, 6, 13), drei)
        (14..16).each { |d| assert_equal 'forschertag', MonitorEffekte.schultermin(Date.new(2027, 6, d), drei)[:fest] }
        assert_nil MonitorEffekte.schultermin(Date.new(2027, 6, 17), drei)
        assert_equal [nil, {:fest => 'adventskonzert', :nah => true}, 'wetter'],
                     MonitorEffekte.vorrang({:effekt => 'schnee', :staerke => 2}, {:fest => 'adventskonzert', :nah => true})
    end

    def test_test_on_real_monitors
        assert_equal [{:effekt => 'sturm', :staerke => 2, :titel => 'Test', :bis => nil}, nil], MonitorEffekte.test_soll('sturm')
        assert_equal true, MonitorEffekte.test_soll('gewitter')[0][:zeus]
        assert_equal [nil, {:fest => 'nikolaus', :nah => true}], MonitorEffekte.test_soll('nikolaus')
        assert_equal [nil, nil], MonitorEffekte.test_soll('rundgang')
        assert_equal [nil, nil, 'roehre'], MonitorEffekte.test_soll('roehre')
        # ein Test ist genau ein Durchlauf, keine fünf Minuten
        assert_equal MonitorEffekte::STORY_DAUER + 10, MonitorEffekte.test_dauer('roehre')
        assert_equal MonitorEffekte.story_dauer('abflug') + 10, MonitorEffekte.test_dauer('abflug')
        assert MonitorEffekte.test_dauer('gewitter') <= 60
        assert MonitorEffekte.test_dauer('nikolaus') <= 60
    end

    def test_story_plan_outside_breaks
        montag = Date.new(2026, 11, 16)
        sek = lambda { |z| h, m = z.split(':').map(&:to_i); (h * 60 + m) * 60 }
        pausen = MonitorEffekte::STORY_PAUSEN
        plan = MonitorEffekte.story_plan(montag, MonitorEffekte::STORYS, pausen, 10)
        assert_equal 27, plan.size, '17 in den Pausen + 10 außerhalb'
        assert_equal plan, MonitorEffekte.story_plan(montag, MonitorEffekte::STORYS, pausen, 10), 'gleicher Plan für dasselbe Datum'
        plan.each { |e| assert e[:sekunde] >= sek.call('07:30') && e[:sekunde] <= sek.call('15:00') }
        # keine zwei überschneiden sich
        plan.each_cons(2) { |x, y| assert y[:sekunde] - x[:sekunde] >= MonitorEffekte.story_dauer(x[:story]), "#{x} / #{y}" }
        assert_equal 17, MonitorEffekte.story_plan(montag, MonitorEffekte::STORYS, pausen, 0).size
    end

    def test_overlapping_breaks_are_merged
        p = MonitorEffekte.pausen_pruefen([['10:20', '10:30', 2], ['10:25', '10:40', 1], ['12:00', '12:05', 1]])
        assert_equal [['10:20', '10:40', 3], ['12:00', '12:05', 1]], p
        assert_equal [['10:00', '10:10', 9]], MonitorEffekte.pausen_pruefen([['10:00', '10:10', 6], ['10:05', '10:08', 5]])
    end

    def test_story_plan_only_in_breaks
        montag = Date.new(2026, 11, 16)
        plan = MonitorEffekte.story_plan(montag)
        assert_equal 17, plan.size, 'alle Plätze belegt'
        plan.each_cons(2) { |x, y| refute_equal x[:story], y[:story], 'nie zweimal hintereinander' }
        assert_equal plan, MonitorEffekte.story_plan(montag), 'gleicher Plan für dasselbe Datum'
        pausen = MonitorEffekte::STORY_PAUSEN.map { |v, b, _| [v, b].map { |z| h, m = z.split(':').map(&:to_i); (h * 60 + m) * 60 } }
        plan.each do |e|
            assert pausen.any? { |a, b| e[:sekunde] >= a && e[:sekunde] + MonitorEffekte.story_dauer(e[:story]) <= b }, "#{e[:sekunde]} liegt nicht in einer Pause"
        end
        plan.each_cons(2) { |x, y| assert y[:sekunde] - x[:sekunde] >= MonitorEffekte.story_dauer(x[:story]) }
        assert_equal [], MonitorEffekte.story_plan(Date.new(2026, 11, 21)), 'samstags keine Storys'
        # mit genug Storys sind alle 17 Plätze belegt: 3 + 1 + 1 + 2 · 6
        viele = (1..20).map { |i| "s#{i}" }
        voll = MonitorEffekte.story_plan(montag, viele)
        assert_equal 17, voll.size
        assert_equal 3, voll.count { |e| e[:sekunde] < 8 * 3600 }
        # eingestellte Pausen werden geprüft und genutzt
        assert_equal [['09:00', '09:10', 2], ['11:00', '11:05', 1]], MonitorEffekte.pausen_pruefen([['11:00', '11:05', '1'], ['9:00', '09:10', 2]])
        assert_nil MonitorEffekte.pausen_pruefen([['10:00', '09:00', 1]])
        assert_nil MonitorEffekte.pausen_pruefen([['10:00', '10:05', 0]])
        assert_nil MonitorEffekte.pausen_pruefen([['25:00', '25:05', 1]])
        assert_nil MonitorEffekte.pausen_pruefen('kaputt')
        eigene = MonitorEffekte.story_plan(montag, viele, [['09:00', '09:10', 2]])
        assert_equal 2, eigene.size
        assert eigene.all? { |e| e[:sekunde] >= 9 * 3600 && e[:sekunde] + MonitorEffekte.story_dauer(e[:story]) <= 9 * 3600 + 600 }
        # wenige Storys verteilen sich über den Tag, nicht nur auf die ersten Pausen
        tage = (0..20).map { |i| MonitorEffekte.story_plan(montag + i * 7, %w(a b c d e f)) }
        assert tage.any? { |tp| tp.last[:sekunde] > 12 * 3600 }
    end

    def test_story_plan_long_story
        # die Abflugtafel darf 90 s dauern und bekommt in ihrer Pause so viel Platz
        assert_equal 90, MonitorEffekte.story_dauer('abflug')
        assert_equal MonitorEffekte::STORY_DAUER, MonitorEffekte.story_dauer('roehre')
        (0..30).each do |i|
            tag = Date.new(2026, 11, 16) + i
            plan = MonitorEffekte.story_plan(tag, %w(abflug roehre), [['10:35', '10:38', 2]])
            next if plan.empty?
            a = (10 * 60 + 35) * 60
            plan.each { |e| assert e[:sekunde] >= a && e[:sekunde] + MonitorEffekte.story_dauer(e[:story]) <= a + 180 }
            plan.each_cons(2) { |x, y| assert y[:sekunde] - x[:sekunde] >= MonitorEffekte.story_dauer(x[:story]) + MonitorEffekte::STORY_LUECKE - 1 }
        end
        # sechs Storys normaler Länge passen in 7 Minuten (415 s), mit der langen nicht mehr (440 s):
        # dann fällt die lange für heute aus
        voll = MonitorEffekte.story_plan(Date.new(2026, 11, 16), %w(abflug a b c d e), [['10:00', '10:07', 6]])
        assert_equal %w(a b c d e), voll.map { |e| e[:story] }.sort
    end

    def test_story_plan_blocked_times
        # die Abflugtafel kommt nie zwischen 7:45 und 8:00 Uhr, aber an Schultagen trotzdem
        # (gibt es mehr Storys als Plätze, fällt jeden Tag eine andere aus – auch mal die Abflugtafel)
        tage = (0..60).map { |i| Date.new(2026, 11, 16) + i }.reject { |d| d.saturday? || d.sunday? }
        mit_abflug = 0
        tage.each do |tag|
            plan = MonitorEffekte.story_plan(tag)
            abflug = plan.select { |e| e[:story] == 'abflug' }
            mit_abflug += [abflug.size, 1].min
            abflug.each { |e| assert e[:sekunde] >= 8 * 3600, "#{tag}: Abflugtafel um #{e[:sekunde] / 3600}:#{e[:sekunde] % 3600 / 60}" }
            plan.each_cons(2) { |x, y| refute_equal x[:story], y[:story] }
        end
        # 17 Plätze für alle Storys: jede kommt etwa an 17/Anzahl der Tage, die Abflugtafel ebenso
        assert mit_abflug >= tage.size * [1.0, 17.0 / MonitorEffekte::STORYS.size].min * 0.8, "Abflugtafel nur an #{mit_abflug} von #{tage.size} Tagen"
        # nur die gesperrte Pause: dann fällt sie aus
        nur_frueh = MonitorEffekte.story_plan(Date.new(2026, 11, 16), %w(abflug roehre), [['07:46', '08:00', 3]])
        assert nur_frueh.any?
        assert nur_frueh.all? { |e| e[:story] == 'roehre' }
    end

    def test_storys_gleich_in_js_und_ruby
        # dieselben Storys auf dem Server und auf den Monitoren (sonst fehlen sie im Tagesplan)
        datei = ['/static/monitor_effekte.js', File.join(__dir__, '../../../static/monitor_effekte.js')].find { |f| File.exist?(f) }
        js = File.read(datei)
        liste = js[/const STORYS = \[([^\]]*)\]/, 1].scan(/'([a-z]+)'/).flatten
        assert_equal liste, MonitorEffekte::STORYS
        bauer = js[/const STORY_BAUER = \{([^}]*)\}/, 1].scan(/(\w+):/).flatten
        assert_equal liste.sort, bauer.sort
    end

    def test_story_plan_mischt_immer
        # wenige Storys: trotzdem alle Plätze belegt, jede kommt mehrmals, nie zweimal hintereinander,
        # und jede erst wieder, wenn alle anderen dran waren
        tage = (0..30).map { |i| Date.new(2026, 11, 16) + i }.reject { |d| d.saturday? || d.sunday? }
        tage.each do |tag|
            plan = MonitorEffekte.story_plan(tag, %w(a b c))
            assert_equal 17, plan.size
            plan.each_cons(2) { |x, y| refute_equal x[:story], y[:story] }
            plan.map { |e| e[:story] }.each_slice(3) { |s| assert_equal s.size, s.uniq.size }
            assert_equal plan, MonitorEffekte.story_plan(tag, %w(a b c)), 'gleicher Plan für dasselbe Datum'
        end
        # verschiedene Tage, verschiedene Reihenfolge
        assert tage.map { |tag| MonitorEffekte.story_plan(tag, %w(a b c)).map { |e| e[:story] } }.uniq.size > 1
        # nur eine Story: dann eben die immer
        assert_equal 17, MonitorEffekte.story_plan(Date.new(2026, 11, 16), %w(a)).size
    end

    def test_tages_designs
        termine = [{:look => 'klotzchen', :datum => '2026-12-03', :bis => '2026-12-04'}, {:look => 'gibtsnicht', :datum => '2026-12-10', :bis => ''},
                   {:look => 'klotzchen', :datum => '2026-12-15', :bis => ''}]
        assert_equal 'klotzchen', MonitorEffekte.look_heute(Date.new(2026, 12, 3), termine)
        assert_equal 'klotzchen', MonitorEffekte.look_heute(Date.new(2026, 12, 4), termine)
        assert_nil MonitorEffekte.look_heute(Date.new(2026, 12, 5), termine)
        assert_nil MonitorEffekte.look_heute(Date.new(2026, 12, 10), termine), 'unbekanntes Design wird ignoriert'
        assert_equal 'klotzchen', MonitorEffekte.look_heute(Date.new(2026, 12, 15), termine), 'einzelner Tag ohne „bis“'
        assert_nil MonitorEffekte.look_heute(Date.new(2026, 12, 16), termine)
        assert_nil MonitorEffekte.look_heute(Date.new(2026, 12, 3), [])
        assert_nil MonitorEffekte.look_heute(Date.new(2026, 12, 3), nil)
        # die Designs sind eigene Gestaltungen: keine fremden Namen in den Bezeichnungen
        MonitorEffekte::LOOKS.each_value { |name| refute_match(/minecraft|mojang/i, name) }
        css = File.read(['/static/monitor_looks.css', File.join(__dir__, '../../../static/monitor_looks.css')].find { |f| File.exist?(f) })
        refute_match(/minecraft|mojang|creeper/i, css)
        MonitorEffekte::LOOKS.each_key { |k| assert_includes css, "look-#{k}" }
    end

    def test_storys_einzeln_aus
        # nur bekannte Namen, jeder einmal, in fester Reihenfolge; Unsinn wird abgelehnt
        assert_equal %w(brand brom), MonitorEffekte.storys_aus_pruefen(%w(brom quatsch brand brom))
        assert_equal [], MonitorEffekte.storys_aus_pruefen([])
        assert_nil MonitorEffekte.storys_aus_pruefen('brom')
        assert_nil MonitorEffekte.storys_aus_pruefen([1, 2])
        # ausgeschaltete Storys kommen nie in den Tagesplan, die anderen weiterhin
        aus = %w(brom diebstahl brand)
        tage = (0..30).map { |i| Date.new(2026, 11, 16) + i }.reject { |d| d.saturday? || d.sunday? }
        tage.each do |tag|
            plan = MonitorEffekte.story_plan(tag, MonitorEffekte::STORYS - aus)
            assert plan.size >= 10, "#{tag}: nur #{plan.size} Storys"
            assert_empty plan.map { |e| e[:story] } & aus
        end
        # alle aus: keine Storys
        assert_empty MonitorEffekte.story_plan(Date.new(2026, 11, 16), [])
    end

    def test_easter_sunday
        assert_equal Date.new(2026, 4, 5), MonitorEffekte.ostersonntag(2026)
        assert_equal Date.new(2027, 3, 28), MonitorEffekte.ostersonntag(2027)
        assert_equal Date.new(2028, 4, 16), MonitorEffekte.ostersonntag(2028)
        assert_equal Date.new(2038, 4, 25), MonitorEffekte.ostersonntag(2038)
    end

    def test_feasts
        assert_nil MonitorEffekte.fest(Date.new(2026, 11, 30))
        assert_nil MonitorEffekte.fest(Date.new(2026, 12, 1))
        assert_nil MonitorEffekte.fest(Date.new(2026, 12, 15))
        assert_equal({:fest => 'weihnachten', :nah => true}, MonitorEffekte.fest(Date.new(2026, 12, 16)))
        assert_equal({:fest => 'weihnachten', :nah => true}, MonitorEffekte.fest(Date.new(2026, 12, 18)))
        assert_nil MonitorEffekte.fest(Date.new(2026, 12, 27))
        assert_nil MonitorEffekte.fest(Date.new(2027, 3, 13))
        assert_equal({:fest => 'ostern', :nah => false}, MonitorEffekte.fest(Date.new(2027, 3, 15)))
        assert_equal({:fest => 'ostern', :nah => true}, MonitorEffekte.fest(Date.new(2027, 3, 26)))
        assert_equal 'ostern', MonitorEffekte.fest(Date.new(2027, 3, 29))[:fest]
        assert_nil MonitorEffekte.fest(Date.new(2027, 3, 30))
    end

    # Feste und besondere Tage: eigener Termin statt Automatik, aus, Übersicht
    def test_feast_settings
        nik = Date.new(2026, 12, 7)     # der 6.12.2026 ist ein Sonntag
        assert_equal 'nikolaus', MonitorEffekte.fest(nik)[:fest]
        aus = {'nikolaus' => {:modus => 'aus', :von => '', :bis => ''}}
        assert_nil MonitorEffekte.fest(nik, [], nil, aus)
        eigen = {'nikolaus' => {:modus => 'eigen', :von => '2026-12-04', :bis => ''}}
        assert_equal 'nikolaus', MonitorEffekte.fest(Date.new(2026, 12, 4), [], nil, eigen)[:fest]
        assert_nil MonitorEffekte.fest(nik, [], nil, eigen)                        # der automatische Termin entfällt in diesem Jahr
        assert_equal 'nikolaus', MonitorEffekte.fest(Date.new(2027, 12, 6), [], nil, eigen)[:fest]   # im nächsten Jahr wieder automatisch
        weih = {'weihnachten' => {:modus => 'eigen', :von => '2026-12-18', :bis => '2026-12-23'}}
        assert_nil MonitorEffekte.fest(Date.new(2026, 12, 16), [], nil, weih)
        assert_equal 'weihnachten', MonitorEffekte.fest(Date.new(2026, 12, 18), [], nil, weih)[:fest]
        assert_nil MonitorEffekte.fest(Date.new(2026, 12, 24), [], nil, weih)
    end

    def test_feast_overview
        u = MonitorEffekte.feste_uebersicht(Date.new(2026, 11, 29), [])
        assert_equal MonitorEffekte::FESTE_UEBERSICHT.map(&:first), u.map { |f| f[:fest] }
        n = u.find { |f| f[:fest] == 'nikolaus' }
        assert_equal ['2026-12-07', '2026-12-07', 'auto', false], [n[:von], n[:bis], n[:modus], n[:heute]]
        w = u.find { |f| f[:fest] == 'weihnachten' }
        assert_equal ['2026-12-16', '2026-12-26'], [w[:von], w[:bis]]
        assert_equal '2027-02-12', u.find { |f| f[:fest] == 'valentinstag' }[:von]
        assert_nil u.find { |f| f[:fest] == 'sommerferien' }[:von]               # ohne Ferienkalender kein Termin
        u2 = MonitorEffekte.feste_uebersicht(Date.new(2026, 12, 7), [], {'weihnachten' => {:modus => 'aus', :von => '', :bis => ''}})
        assert u2.find { |f| f[:fest] == 'nikolaus' }[:heute]
        w2 = u2.find { |f| f[:fest] == 'weihnachten' }
        assert_equal ['aus', nil], [w2[:modus], w2[:von]]                       # ausgeschaltet: kein Termin
    end
end
