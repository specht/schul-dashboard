#!/usr/bin/env ruby
require './main.rb'
require './parser.rb'
require 'json'
require 'zlib'
require 'fileutils'
require './gz_output.rb'

# Read-only view of a hash with string keys, whatever its keys are (symbols
# or strings) – like after JSON.parse(hash.to_json), without the cost of
# serializing. Nested hashes are wrapped as well.
class IndifferentKeys
    def initialize(hash)
        @hash = hash
    end

    def [](key)
        value = if @hash.include?(key.to_sym) then @hash[key.to_sym] else @hash[key.to_s] end
        value.is_a?(Hash) ? IndifferentKeys.new(value) : value
    end
end

class Timetable
    include Neo4jBolt
    include UserRoleHelper

    def initialize
        @lesson_cache = []
        @lesson_events = nil
        update_timetables()
    end

    def strike(s)
        (s && s.size > 0) ? "<s>#{s}</s>" : s
    end

    def bold(s)
        (s && s.size > 0) ? "<b>#{s}</b>" : s
    end

    def paren(s)
        (s && s.size > 0) ? "(#{s})" : s
    end

    def fix_label_for_unicode(original)
        s = original.gsub('<b>', '').gsub('</b>', '')
        while true do
            i0 = s.index('<s>')
            break if i0.nil?
            i1 = s.index('</s>', i0)
            span = s[i0, i1 - i0 + 4]
            span = span.gsub('<s>', '').gsub('</s>', '').split('').map { |x| x + "\u0336" }.join('')
            s[i0, i1 - i0 + 4] = span
        end
        s.strip
    end

    def fix_h_to_hh(s)
        return nil if s.nil?
        if s =~ /^\d:\d\d$/
            '0' + s
        else
            s
        end
    end

    def gen_label_lehrer(a, b)
        # a: fach, b: lehrer
        a0 = ''; a1 = ''; b0 = []; b1 = [];
        begin; a0 = a.first; rescue; end;
        begin; a1 = a.last; rescue; end;
        begin; b0 = b.first || []; rescue; end;
        begin; b1 = b.last || []; rescue; end;
        s = if a0 == a1 && b0 == b1
            "#{bold(a0)} #{paren(b0.join(', '))}".strip
        elsif a0 == a1 && b0 != b1
            "#{bold(a0)} <s>(#{b0.join(', ')})</s> #{paren(b1.join(', '))}".strip
        elsif a0 != a1 && b0 == b1
            "#{strike(bold(a0))} #{bold(a1)} #{paren(b0.join(', '))}".strip
        else
            "#{strike(bold(a0) + ' ' + paren(b0.join(', ')))} #{bold(a1)} #{paren(b1.join(', '))}".strip
        end
        s.gsub('<s>()</s>', '').strip
    end

    def gen_label_klasse(a, b, c)
        # a: fach, b: klassen, c: lehrer
        b = [[]] if b.nil?
        b = [[]] if b == [nil]
        a0 = ''; a1 = ''; b0 = []; b1 = []; c0 = []; c1 = [];
        b = b.map do |x|
            x.map { |y| KLASSEN_TR[y] || y }
        end
        begin; a0 = a.first; rescue; end;
        begin; a1 = a.last; rescue; end;
        begin; b0 = b.first || []; rescue; end;
        begin; b1 = b.last || []; rescue; end;
        begin; c0 = c.first || []; rescue; end;
        begin; c1 = c.last || []; rescue; end;
        s = if a0 == a1 && b0 == b1
            "#{bold(a0)} #{paren(b0.join(', '))}".strip
        elsif a0 == a1 && b0 != b1
            ba = b0.dup
            b1.each { |b| ba << b unless ba.include?(b) }
            "#{bold(a0)} #{paren(ba.map { |x| b1.include?(x) ? x : '<s>' + x + '</s>' }.reject { |x| (x || '').strip.size == 0}.join(', '))}".strip
        elsif a0 != a1 && b0 == b1
            "#{strike(bold(a0))} #{bold(a1)} #{paren(b0.join(', '))}".strip
        else
            _temp = "#{strike(bold(a0))} #{bold(a1)}"
            ba = b0.dup
            b1.each { |b| ba << b unless ba.include?(b) }
            _temp += " #{paren(ba.map { |x| b1.include?(x) ? x : '<s>' + x + '</s>' }.reject { |x| (x || '').strip.size == 0}.join(', '))}"
            _temp.strip!
            _temp
        end
        if c0 != c1
            s += " #{strike(c0.join(', '))} #{c1.join(', ')}"
        end
        s.gsub('<s>()</s>', '').strip
    end

    def gen_label_room(a, b, c)
        # a: fach, b: klassen, c: lehrer
        b = [[]] if b.nil?
        b = [[]] if b == [nil]
        a0 = ''; a1 = ''; b0 = []; b1 = []; c0 = []; c1 = [];
        b = b.map do |x|
            x.map { |y| KLASSEN_TR[y] || y }
        end
        begin; a0 = "#{a.first} #{(b.first || []).join(', ')}"; rescue; end;
        begin; a1 = "#{a.last} #{(b.last || []).join(', ')}"; rescue; end;
        begin; b0 = b.first || []; rescue; end;
        begin; b1 = b.last || []; rescue; end;
        begin; c0 = c.first || []; rescue; end;
        begin; c1 = c.last || []; rescue; end;
        s = if a0 == a1 && c0 == c1
            "#{bold(a0)} #{paren(c0.join(', '))}".strip
        elsif a0 == a1 && c0 != c1
            ca = c0.dup
            c1.each { |c| ca << c unless ca.include?(c) }
            "#{bold(a0)} (#{strike(c0.join(', '))} #{c1.join(', ')})".strip
        elsif a0 != a1 && c0 == c1
            "#{strike(bold(a0))} #{bold(a1)} #{paren(c0.join(', '))}".strip
        else
            _temp = "#{strike(bold(a0))} #{bold(a1)}"
            ca = c0.dup
            c1.each { |c| ca << b unless ca.include?(c) }
            _temp += " (#{strike(c0.join(', '))} #{c1.join(', ')})"
            _temp.strip!
            _temp
        end
        s.gsub('<s>()</s>', '').strip
    end

    def merge_same_events(cache_indices)
        # in / out: cache indices
        merged_event_indices = []
        cache_indices.sort do |_a, _b|
            a = @lesson_cache[_a]
            b = @lesson_cache[_b]
            sprintf("#{a[:fach]},#{a[:raum]},#{a[:label_klasse]},#{a[:label_lehrer]},%02d", a[:stunde]) <=> sprintf("#{b[:fach]},#{b[:raum]},#{b[:label_klasse]},#{b[:label_lehrer]},%02d", b[:stunde])
        end.each do |cache_index|
            event = @lesson_cache[cache_index]
            unless merged_event_indices.empty?
                last_event = @lesson_cache[merged_event_indices.last]
                if last_event[:fach] == event[:fach] &&
                    last_event[:lesson_key] == event[:lesson_key] &&
                    last_event[:raum] == event[:raum] &&
                    last_event[:klassen] == event[:klassen] &&
                    last_event[:lehrer] == event[:lehrer] &&
                    last_event[:label_lehrer] == event[:label_lehrer] &&
                    last_event[:label_klasse] == event[:label_klasse] &&
                    last_event[:vertretungs_text] == event[:vertretungs_text] &&
                    last_event[:stunde] + last_event[:count] == event[:stunde]

                    a = last_event[:start].split('T')[1].split(':').map { |x| x.to_i }
                    a = a[0] * 60 + a[1]
                    b = last_event[:end].split('T')[1].split(':').map { |x| x.to_i }
                    b = b[0] * 60 + b[1]
                    c = event[:start].split('T')[1].split(':').map { |x| x.to_i }
                    c = c[0] * 60 + c[1]
                    pause = [b - a, c - a]
                    if (pause[0] - pause[1]).abs > 5
                        last_event[:pausen] ||= []
                        last_event[:pausen] << pause
                    end
                    last_event[:count] += 1
                    last_event[:end] = event[:end]
                    if event[:hausaufgaben_text]
                        last_event[:hausaufgaben_text] ||= Set.new()
                        last_event[:hausaufgaben_text] |= event[:hausaufgaben_text]
                    end
                    if event[:homework_est_time] && (!event[:homework_est_time].strip.empty?)
                        last_event[:homework_est_time] ||= '0'
                        last_event[:homework_est_time] = (last_event[:homework_est_time].to_i + event[:homework_est_time].to_i).to_s
                    end
                    if event[:stundenthema_text]
                        last_event[:stundenthema_text] ||= Set.new()
                        last_event[:stundenthema_text] |= event[:stundenthema_text]
                    end
                    if event[:notizen]
                        last_event[:notizen] ||= Set.new()
                        last_event[:notizen] |= event[:notizen]
                    end
                    event[:deleted] = true
                else
                    merged_event_indices << cache_index
                end
            else
                merged_event_indices << cache_index
            end
        end
        Set.new(merged_event_indices)
    end

    def update_monitor()
        debug "Updating monitor..."

        monitor_data_package = {:data => {}}
        ts = DateTime.now.to_s

        salzh_info = Main.get_current_salzh_status_for_all_teachers()

        (0..1).each do |offset|
            monitor_date = Date.parse([@@config[:first_school_day], Date.today.to_s].max.to_s)
            while [6, 0].include?(monitor_date.wday) do
                monitor_date += 1
            end
            monitor_date += offset
            while [6, 0].include?(monitor_date.wday) do
                monitor_date += 1
            end
            monitor_date = monitor_date.strftime('%Y-%m-%d')
            if offset == 0
                monitor_data_package[:today] = monitor_date
            else
                monitor_data_package[:tomorrow] = monitor_date
            end

            monitor_timestamp = ''
            monitor_data = {:klassen => {}, :lehrer => {}, :timestamp => ts}
            monitor_data_package[:timestamp] ||= ts
            vplan_timestamp_path = '/vplan/timestamp.txt'
            if File.exist?(vplan_timestamp_path)
                vplan_timestamp = File.read(vplan_timestamp_path)
                parts = vplan_timestamp.split('-')

                monitor_data[:vplan_timestamp] = DateTime.parse("#{parts[0]}-#{parts[1]}-#{parts[2]}T#{parts[3]}:#{parts[4]}:#{parts[5]}+#{DateTime.now.to_s.split('+')[1]}").to_s
                monitor_data_package[:vplan_timestamp] ||= monitor_data[:vplan_timestamp]
            end

            temp_data = {:klassen => {}, :lehrer => {}}
            (@@vertretungen[monitor_date] || []).sort do |a, b|
                a[:stunde] <=> b[:stunde]
            end.each do |ventry|
                klassen = Set.new(ventry[:klassen_alt] || []) | Set.new(ventry[:klassen_neu] || [])
                klassen.each do |klasse|
                    next unless KLASSEN_ORDER.include?(klasse)
                    temp_data[:klassen][klasse] ||= {}
                    key = ventry.keys.sort.reject { |k| k == :stunde }.map { |k| [k, ventry[k]] }.to_json
                    temp_data[:klassen][klasse][key] ||= []
                    temp_data[:klassen][klasse][key] << ventry
                end
                lehrer = Set.new(ventry[:lehrer_alt] || []) | Set.new(ventry[:lehrer_neu] || [])
                lehrer.each do |shorthand|
                    next unless @@shorthands.include?(shorthand)
                    temp_data[:lehrer][shorthand] ||= {}
                    key = ventry.keys.sort.reject { |k| k == :stunde }.map { |k| [k, ventry[k]] }.to_json
                    temp_data[:lehrer][shorthand][key] ||= []
                    temp_data[:lehrer][shorthand][key] << ventry
                end
            end
            [:klassen, :lehrer].each do |which|
                it = temp_data[which]
                if which == :lehrer
                    it = {}
                    @@lehrer_order.each do |email|
                        shorthand = @@user_info[email][:shorthand]
                        it[shorthand] = temp_data[which][shorthand] || {}
                    end
                end
                it.each_pair do |key, entries|
                    monitor_data[which][key] = []
                    # if which == :lehrer && salzh_info[key]
                    #     filtered = salzh_info[key].select do |x|
                    #         x[:status] == :salzh && x[:status_end_date] >= monitor_date
                    #     end
                    #     unless filtered.empty?
                    #         klassen = {}
                    #         filtered.each do |entry|
                    #             klassen[entry[:klasse]] ||= {}
                    #             klassen[entry[:klasse]][entry[:email]] = entry
                    #         end
                    #         klassen_sorted = klassen.keys.sort do |a, b|
                    #             KLASSEN_ORDER.index(a) <=> KLASSEN_ORDER.index(b)
                    #         end
                    #         label = "<i class='ti ti-home'></i>&nbsp;&nbsp;Sie haben momentan <strong>#{filtered.size} SuS</strong> in <strong>#{klassen.size} Klasse#{klassen.size == 1 ? '' : 'n'} (#{klassen_sorted.map { |x| Main.tr_klasse(x) }.join(', ')})</strong> im saLzH."
                    #         monitor_data[which][key] << {:type => 'extra', :salzh_sus => filtered, :salzh_sus_label => label}
                    #     end
                    # end
                    entries.values.each do |tuple|
                        tuple.each.with_index do |entry, i|
                            if i > 0
                                if monitor_data[which][key].last[:stunde_range].last + 1 == entry[:stunde]
                                    monitor_data[which][key].last[:stunde_range][1] += 1
                                else
                                    monitor_data[which][key] << entry
                                    monitor_data[which][key].last[:stunde_range] = [monitor_data[which][key].last[:stunde], monitor_data[which][key].last[:stunde]]
                                end
                            else
                                monitor_data[which][key] << entry
                                monitor_data[which][key].last[:stunde_range] = [monitor_data[which][key].last[:stunde], monitor_data[which][key].last[:stunde]]
                            end
                        end
                    end
                    monitor_data[which][key].map! do |entry|
                        if entry[:type] == 'extra'
                            entry
                        else
                            if entry[:stunde_range].first == entry[:stunde_range].last
                                entry[:stunde_label] = "#{entry[:stunde_range].first}."
                            else
                                entry[:stunde_label] = "#{entry[:stunde_range].first}. – #{entry[:stunde_range].last}."
                            end
                            entry.delete(:stunde_range)
                            entry
                        end
                    end
                end
            end
            monitor_data_package[:data][monitor_date] = monitor_data
        end

        FileUtils.mkpath('/vplan/monitor')
        File.open('/vplan/monitor/monitor.json', 'w') { |f| f.write(monitor_data_package.to_json) }
        if ENV['DASHBOARD_SERVICE'] == 'timetable'
            STDERR.puts "service: [#{ENV['DASHBOARD_SERVICE']}]"
            system("curl -s http://ruby:3000/api/update_monitors")
        end
        # update_monitors()
    end

    def update_timetables()
        debug "Updating timetables..."
        # refresh vplan data
        Main.collect_data()
        @@ferien_feiertage = Main.class_variable_get(:@@ferien_feiertage)
        @@tage_infos = Main.class_variable_get(:@@tage_infos)
        @@config = Main.class_variable_get(:@@config)
        @@user_info = Main.class_variable_get(:@@user_info)
        @@users_for_role = Main.class_variable_get(:@@users_for_role)
        @@birthday_entries = Main.class_variable_get(:@@birthday_entries)
        @@schueler_for_teacher = Main.class_variable_get(:@@schueler_for_teacher)
        @@lessons = Main.class_variable_get(:@@lessons)
        @@original_lesson_key_for_lesson_key = Main.class_variable_get(:@@original_lesson_key_for_lesson_key)
        @@vertretungen = Main.class_variable_get(:@@vertretungen)
        @@vplan_timestamp = Main.class_variable_get(:@@vplan_timestamp)
        @@day_messages = Main.class_variable_get(:@@day_messages)
        @@lessons_for_klasse = Main.class_variable_get(:@@lessons_for_klasse)
        @@lessons_for_user = Main.class_variable_get(:@@lessons_for_user)
        @@lessons_for_shorthand = Main.class_variable_get(:@@lessons_for_shorthand)
        @@shorthands = Main.class_variable_get(:@@shorthands)
        @@klassen_order = Main.class_variable_get(:@@klassen_order)
        @@klassen_id = Main.class_variable_get(:@@klassen_id)
        @@faecher = Main.class_variable_get(:@@faecher)
        @@klassen_for_shorthand = Main.class_variable_get(:@@klassen_for_shorthand)
        @@schueler_for_klasse = Main.class_variable_get(:@@schueler_for_klasse)
        @@schueler_for_lesson = Main.class_variable_get(:@@schueler_for_lesson)
        @@teachers_for_klasse = Main.class_variable_get(:@@teachers_for_klasse)
        @@schueler_offset_in_lesson = Main.class_variable_get(:@@schueler_offset_in_lesson)
        @@pausenaufsichten = Main.class_variable_get(:@@pausenaufsichten)
        @@tablets = Main.class_variable_get(:@@tablets)
        @@tablet_sets = Main.class_variable_get(:@@tablet_sets)
        @@current_salzh_status = Main.get_current_salzh_status()
        @@current_salzh_status_by_email = {}
        @@current_salzh_status.each do |entry|
            @@current_salzh_status_by_email[entry[:email]] = entry
        end
        @@lehrer_order = Main.class_variable_get(:@@lehrer_order)
        @@room_ids = Main.class_variable_get(:@@room_ids)
        @@lesson_keys_with_sus_feedback = Main.class_variable_get(:@@lesson_keys_with_sus_feedback)

        lesson_offset = {}

        @lesson_cache = []
        @lesson_events = {}
        @lesson_events_regular = {}
        @agenda_export_lessons = []
        hfk_ds = HOURS_FOR_KLASSE.keys.sort.first

        update_monitor()

        Main.iterate_school_days do |ds, dow|
            HOURS_FOR_KLASSE.keys.sort.each do |k|
                hfk_ds = k if ds >= k
            end
            ds_date = Date.parse(ds)
            ds_yw = ds_date.strftime('%G-%V')
            day_events = {}
            day_lesson_keys_for_stunde = {}
            day_events_regular = {}
            # 1. add all regular lessons for today
            @@lessons[:lesson_keys].each_pair do |lesson_key, lesson_info|
                unr = lesson_info[:unr]
                lesson_offset[lesson_key] ||= 0
                start_date = @@lessons[:start_date_for_date][ds]
                next if start_date.nil?
                lesson = @@lessons[:timetables][start_date][lesson_key]
                next if lesson.nil? || lesson[:stunden][dow].nil?
                lesson[:stunden][dow].keys.sort.each.with_index do |stunde, o|
                    entry = lesson[:stunden][dow][stunde]
                    hfk_klasse = entry[:klassen].first
                    if HOURS_FOR_KLASSE[hfk_ds][hfk_klasse]
                        entry[:start_time] = HOURS_FOR_KLASSE[hfk_ds][hfk_klasse][stunde][0]
                        entry[:end_time] = HOURS_FOR_KLASSE[hfk_ds][hfk_klasse][stunde][1]
                    else
                        entry[:start_time] = (HOURS_FOR_KLASSE[hfk_ds]['7a'] || HOURS_FOR_KLASSE[hfk_ds]['5a'])[stunde][0]
                        entry[:end_time] = (HOURS_FOR_KLASSE[hfk_ds]['7a'] || HOURS_FOR_KLASSE[hfk_ds]['5a'])[stunde][1]
                    end
                    event = {
                        :lesson => true,
                        :datum => ds,
                        :stunde => stunde,
                        :start => "#{ds}T#{entry[:start_time]}",
                        :end => "#{ds}T#{entry[:end_time]}",
                        :fach => ["#{lesson_info[:fach]}"],
                        :raum => ["#{entry[:raum]}"],
                        :klassen => [entry[:klassen].to_a.sort],
                        :lehrer => [entry[:lehrer].to_a.sort],
                        :lesson_key => lesson_key,
                        :orig_lesson_key => lesson_key,
                        :lesson_offset => nil,
                        :count => entry[:count],
                        :cache_index => @lesson_cache.size,
                        :regular => false
                    }
                    @lesson_cache << event
                    event[:pausen] = entry[:pausen] unless entry[:pausen].empty?
                    day_events[stunde] ||= Set.new()
                    day_events[stunde] << event[:cache_index]
                    day_lesson_keys_for_stunde
                    day_lesson_keys_for_stunde[stunde] ||= Set.new()
                    day_lesson_keys_for_stunde[stunde] << lesson_key

                    event_regular = {
                        :lesson => true,
                        :datum => ds,
                        :stunde => stunde,
                        :start => "#{ds}T#{entry[:start_time]}",
                        :end => "#{ds}T#{entry[:end_time]}",
                        :fach => "#{lesson_info[:fach]}",
                        :raum => "#{entry[:raum]}",
                        :klassen => entry[:klassen].to_a.sort,
                        :lehrer => entry[:lehrer].to_a.sort,
                        :lesson_key => lesson_key,
                        :count => entry[:count],
                        :cache_index => @lesson_cache.size,
                        :regular => true
                    }
                    @lesson_cache << event_regular
                    day_events_regular[stunde] ||= Set.new()
                    day_events_regular[stunde] << event_regular[:cache_index]
                end
            end

            # # 1b. add all Pausenaufsichten for today
            start_date = @@pausenaufsichten[:start_date_for_date][ds]
            if start_date
                @@pausenaufsichten[:aufsichten][start_date].each_pair do |shorthand, entries|
                    (entries[dow] || {}).each_pair do |stunde, entry|
                        # STDERR.puts "#{shorthand} #{stunde} #{entry.to_json}"
                        event = {
                            :lesson => true,
                            :datum => ds,
                            :stunde => stunde,
                            :pausenaufsicht => true,
                            :fach => ['Pausenaufsicht'],
                            :start => "#{ds}T#{entry[:start_time]}",
                            :end => "#{ds}T#{entry[:end_time]}",
                            :raum => [entry[:where]],
                            :lehrer => [[shorthand]],
                            :lesson_key => 0,
                            :cache_index => @lesson_cache.size,
                            :count => 1,
                            :regular => false
                        }
                        @lesson_cache << event
                        day_events[stunde] ||= Set.new()
                        day_events[stunde] << event[:cache_index]
                    end
                end
            end

            # 2. patch today's lessons based on vertretungsplan
            if @@vertretungen[ds]
                @@vertretungen[ds].each do |ventry|
                    # if ventry[:sha1] == '11534e41' && DASHBOARD_SERVICE == 'timetable'
                    #     STDERR.puts '-' * 50
                    #     STDERR.puts ventry.to_json
                    # end
                    handled_ventry = false
                    if ventry[:before_stunde]
                        # ventry refers to a Pausenaufsichtsvertretung
                        matching_indices = (day_events[ventry[:stunde]] || []).select do |index|
                            event = @lesson_cache[index]
                            flag = false
                            if event[:pausenaufsicht]
                                if event[:stunde] == ventry[:stunde]
                                    vlehrer = ventry[:lehrer_alt]
                                    unless (Set.new(event[:lehrer].last) & Set.new(vlehrer)).empty?
                                        flag = true
                                    end
                                end
                            end
                            flag
                        end
                        if matching_indices.size == 1
                            event = @lesson_cache[matching_indices.first]
                            # LEHRER
                            event[:lehrer] = [ventry[:lehrer_alt] || [], ventry[:lehrer_neu] || []]
                            if ventry[:vertretungs_text]
                                event[:vertretungs_text] = ventry[:vertretungs_text]
                            end
                            handled_ventry = true
                        end
                    end
                    unless handled_ventry
                        # ventry refers to a lesson OR we did not find a matching pausenaufsicht
                        # find matching day_events entry (the lesson that matches this ventry)
                        matching_indices = (day_events[ventry[:stunde]] || []).select do |index|
                            event = @lesson_cache[index]
                            # if ventry[:sha1] == '11534e41' && DASHBOARD_SERVICE == 'timetable'
                            #     STDERR.puts event.to_json
                            # end
                            flag = false
                            if !event[:regular]
                                if event[:stunde] == ventry[:stunde]
                                    vfach = ventry[:fach_alt] || ventry[:fach_neu]
                                    # # UPDATE 2023-02-21: Match fewer lessons (Pn Klausur AGR)
                                    # if ds >= '2023-02-21'
                                    #     vfach = ventry[:fach_alt]
                                    # end
                                    vlehrer = ventry[:lehrer_alt] || ventry[:lehrer_neu] || []
                                    # # UPDATE 2023-02-21: Match fewer lessons (Pn Klausur AGR)
                                    # if ds >= '2023-02-21'
                                    #     vlehrer = ventry[:lehrer_alt]
                                    # end
                                    # the same subject (in 11/12 also the course's code) and a
                                    # teacher in common (vertretung_lesson_key.rb)
                                    flag = VertretungLessonKey.same_lesson?(ds, (event[:fach] || []).first, event[:lesson_key],
                                        (event[:lehrer] || []).first, vfach, vlehrer, @@original_lesson_key_for_lesson_key)
                                end
                            end
                            flag
                        end
                        # if ventry[:sha1] == '0305b407' && DASHBOARD_SERVICE == 'timetable'
                        #     STDERR.puts "matching_indices: #{matching_indices.to_json}"
                        # end
                        if matching_indices.size == 1
                            event = @lesson_cache[matching_indices.first]

                            # LEHRER
                            if ventry[:lehrer_alt] && ventry[:lehrer_neu].nil?
                                event[:lehrer] = [ventry[:lehrer_alt], []]
                            elsif ventry[:lehrer_alt] && ventry[:lehrer_neu]
                                # Lehrerwechsel
                                event[:lehrer] = [ventry[:lehrer_alt], ventry[:lehrer_neu] ]
                            elsif ventry[:lehrer_alt].nil? && ventry[:lehrer_neu]
                                # Lehrerwechsel: mehr Lehrer als vorher
                                event[:lehrer] = [[], ventry[:lehrer_neu] ]
                            end

                            # KLASSEN
                            if ventry[:klassen_alt] && ventry[:klassen_neu].nil?
                                event[:klassen] = [ventry[:klassen_alt], []]
                            elsif ventry[:klassen_alt] && ventry[:klassen_neu]
                                # Klassenwechsel
                                event[:klassen] = [ventry[:klassen_alt], ventry[:klassen_neu] ]
                            elsif ventry[:klassen_alt].nil? && ventry[:klassen_neu]
                                # Klassenwechsel: mehr Klassen
                                event[:klassen] = [[], ventry[:klassen_neu] ]
                            end

                            # FACH
                            if ventry[:fach_alt] && ventry[:fach_neu]
                                # Fachwechsel
                                event[:fach] = [ventry[:fach_alt], ventry[:fach_neu] ]
                                # the lesson now belongs to the new subject's course (its
                                # homework and lesson count); nil: no such course, keep the key
                                new_lesson_key = VertretungLessonKey.for(ds, ventry[:fach_neu],
                                    ventry[:klassen_neu], ventry[:klassen_alt], ventry[:lehrer_neu],
                                    @@lessons_for_klasse, @@lessons[:lesson_keys])
                                event[:lesson_key] = new_lesson_key unless new_lesson_key.nil?
                            end
                            if ventry[:fach_alt] && ventry[:fach_neu].nil?
                                event[:fach] = [ventry[:fach_alt], ventry[:fach_neu] ]
                            end

                            # RAUM
                            if ventry[:raum_alt] && ventry[:raum_neu]
                                # Raumwechsel
                                event[:raum] = [ventry[:raum_alt], ventry[:raum_neu] ]
                            end

                            # Vertretungstext
                            if ventry[:vertretungs_text]
                                event[:vertretungs_text] = ventry[:vertretungs_text]
                            end
                        elsif matching_indices.size == 0
                            # We found no matching indices, add as custom entry
                            hfk_klasse = nil
                            hfk_klasse = ventry[:klassen_neu].first if ventry[:klassen_neu]
                            start_time = nil
                            end_time = nil
                            if (HOURS_FOR_KLASSE[hfk_ds] || {})[hfk_klasse]
                                start_time = HOURS_FOR_KLASSE[hfk_ds][hfk_klasse][ventry[:stunde]][0]
                                end_time = HOURS_FOR_KLASSE[hfk_ds][hfk_klasse][ventry[:stunde]][1]
                            else
                                start_time = (HOURS_FOR_KLASSE[hfk_ds]['7a'] || HOURS_FOR_KLASSE[hfk_ds]['5a'])[ventry[:stunde]][0]
                                end_time = (HOURS_FOR_KLASSE[hfk_ds]['7a'] || HOURS_FOR_KLASSE[hfk_ds]['5a'])[ventry[:stunde]][1]
                            end
                            event = {
                                :lesson => true,
                                :datum => ventry[:datum],
                                :stunde => ventry[:stunde],
                                :start => "#{ds}T#{start_time}",
                                :end => "#{ds}T#{end_time}",
                                :fach => ["#{ventry[:fach_alt]}", "#{ventry[:fach_neu]}"],
                                :raum => ["#{ventry[:raum_alt]}", "#{ventry[:raum_neu]}"],
                                :klassen => [ventry[:klassen_alt].to_a.sort, ventry[:klassen_neu].to_a.sort],
                                :lehrer => [ventry[:lehrer_alt] || [], ventry[:lehrer_neu] || []],
                                :lesson_key => (@@original_lesson_key_for_lesson_key[ventry[:fach_neu]] || Set.new()).first || 0,
                                # the course it is about: who sees it (not its count)
                                :orig_lesson_key => VertretungLessonKey.course_of_entry([ventry[:fach_alt], ventry[:fach_neu]],
                                    (ventry[:klassen_alt].to_a + ventry[:klassen_neu].to_a).uniq,
                                    @@original_lesson_key_for_lesson_key, @@lessons[:lesson_keys]),
                                :lesson_offset => nil,
                                :count => 1,
                                :cache_index => @lesson_cache.size,
                                :vertretungs_text => ventry[:vertretungs_text],
                                :regular => false
                            }

                            # for some reason, some teacher entries may end up as ["AB, CD"]
                            # instead of ["AB", "CD"], this gets fixed here:
                            event[:lehrer].map! do |x|
                                x.flatten.map { |y| y.split(',') }.flatten.map { |x| x.strip }.uniq
                            end

                            @lesson_cache << event
                            day_events[ventry[:stunde]] ||= Set.new()
                            day_events[ventry[:stunde]] << event[:cache_index]
                        else
                            # We found NO matching lesson entry
                        end
                    end
                end
            end

            # mark lessons as 'entfall'
            day_events.each_pair do |stunde, event_indices|
                event_indices.each do |cache_index|
                    e = @lesson_cache[cache_index]
                    if e[:lesson] && e[:lesson_key] && e[:lesson_key] != 0
                        if e[:datum] >= '2022-03-15'
                            if (e[:vertretungs_text] || '').include?('entfällt')
                                e[:entfall] = true
                                e[:lesson_key] = 0
                            end
                        else
                            if (e[:klassen] && e[:klassen][1] && e[:klassen][1].empty?) || (e[:lehrer] && e[:lehrer][1] && e[:lehrer][1].empty?)
                                e[:entfall] = true
                                e[:lesson_key] = 0
                            end
                        end
                    end
                    if e[:lehrer]
                        if e[:lehrer][0]
                            e[:lehrer][0].sort!
                        end
                        if e[:lehrer][1]
                            e[:lehrer][1].sort!
                        end
                    end
                end
            end

            # keep the actual lessons for the agenda export: 2b turns fach and lehrer into labels
            day_events.each_value do |event_indices|
                event_indices.each do |cache_index|
                    entry = agenda_export_entry(@lesson_cache[cache_index])
                    @agenda_export_lessons << entry if entry
                end
            end

            # 2b. patch fach, raum, klassen, lehrer
            day_events.each_pair do |stunde, event_indices|
                event_indices.each do |cache_index|
                    e = @lesson_cache[cache_index]
                    e[:lehrer_list] = Set.new((e[:lehrer] || []).flatten)
                    e[:klassen_list] = Set.new((e[:klassen] || []).flatten)
                    e[:raum_list] = Set.new((e[:raum] || []).flatten)
                    if e[:lehrer] && e[:lehrer].size > 1
                        e[:lehrer_removed] = e[:lehrer].first
                    end
                    if e[:klassen] && e[:klassen].size > 1
                        e[:klassen_removed] = (Set.new(e[:klassen].first) - Set.new(e[:klassen].last)).to_a
                    end
                    if e[:raum] && e[:raum].size > 1
                        e[:raum_removed] = e[:raum].first
                    end

                    # a course only in the Vertretungsplan comes as its key ('agr_22')
                    e[:fach] = e[:fach].map { |x| FachCode.normalize(x, @@faecher, @@lessons[:lesson_keys]) }
                    fach_lang = e[:fach].map do |x|
                        @@faecher[x] || x
                    end
                    lehrer_lang = e[:lehrer].map do |x|
                        x.map do |y|
                            (@@user_info[@@shorthands[y]] || {})[:display_last_name] || y
                        end
                    end
                    lehrer_name = e[:lehrer].map do |x|
                        x.map do |y|
                            (@@user_info[@@shorthands[y]] || {})[:last_name] || y
                        end
                    end
                    e[:label_lehrer_short] = gen_label_lehrer(e[:fach], e[:lehrer])
                    e[:label_klasse_short] = gen_label_klasse(e[:fach], e[:klassen], e[:lehrer])
                    e[:label_room_short] = gen_label_room(e[:fach], e[:klassen], e[:lehrer])
                    e[:label_lehrer] = gen_label_lehrer(fach_lang, lehrer_name)
                    e[:label_klasse] = gen_label_klasse(fach_lang, e[:klassen], lehrer_name)
                    e[:label_room] = gen_label_room(fach_lang, e[:klassen], e[:lehrer])
                    e[:label_lehrer_lang] = gen_label_lehrer(fach_lang, lehrer_lang)
                    e[:label_klasse_lang] = gen_label_klasse(fach_lang, e[:klassen], lehrer_lang)
                    e[:label_room_lang] = gen_label_room(fach_lang, e[:klassen], lehrer_lang)
                    [:raum].each do |k|
                        if e[k].first == e[k].last
                            e[k] = e[k].first
                        else
                            e[k] = "#{strike(e[k].first)} #{e[k].last}".strip
                        end
                    end

                    e.delete(:fach)
                    e.delete(:lehrer)

                    lesson_key = e[:lesson_key]
                    if lesson_key && lesson_key != 0
                        lesson_info = @@lessons[:lesson_keys][lesson_key]
                        fach = lesson_info[:fach]
                        fach = @@faecher[fach] || fach
                        e[:nc_folder] = {
                            :teacher => "#{fach} (#{lesson_info[:klassen].sort.join(', ')})",
                            :sus => "#{fach}"
                        }
                        e[:nc_collect_folder] = {
                            :teacher => "Auto-Einsammelordner (von SuS an mich)",
                            :sus => "Einsammelordner"
                        }
                        e[:nc_return_folder] = {
                            :teacher => "Auto-Rückgabeordner (von mir an SuS)",
                            :sus => "Rückgabeordner"
                        }
                    end
                end
            end
            day_events_regular.each_pair do |stunde, event_indices|
                event_indices.each do |cache_index|
                    e = @lesson_cache[cache_index]
                    fach_lang = @@faecher[e[:fach]] || e[:fach]
                    lehrer_lang = e[:lehrer].map do |y|
                        (@@user_info[@@shorthands[y]] || {})[:display_last_name] || y
                    end
                    lehrer_name = e[:lehrer].map do |y|
                        (@@user_info[@@shorthands[y]] || {})[:last_name] || y
                    end
                    e[:label_lehrer_short] = gen_label_lehrer([e[:fach]], [e[:lehrer]])
                    e[:label_klasse_short] = gen_label_klasse([e[:fach]], [e[:klassen]], [e[:lehrer]])
                    e[:label_lehrer] = gen_label_lehrer([fach_lang], [lehrer_name])
                    e[:label_klasse] = gen_label_klasse([fach_lang], [e[:klassen]], [lehrer_name])
                    e[:label_lehrer_lang] = gen_label_lehrer([fach_lang], [lehrer_lang])
                    e[:label_klasse_lang] = gen_label_klasse([fach_lang], [e[:klassen]], [lehrer_lang])
                    e[:klassen] = [e[:klassen]]

                    e.delete(:fach)
                    e.delete(:lehrer)
                end
            end

            day_events_by_lesson_key = {}
            day_events.each_pair do |stunde, event_indices|
                event_indices.each do |cache_index|
                    event = @lesson_cache[cache_index]
                    day_events_by_lesson_key[event[:lesson_key]] ||= Set.new()
                    day_events_by_lesson_key[event[:lesson_key]] << cache_index
                end
            end

            day_events = day_events_by_lesson_key
            # ----------------------------------------------------------------------------
            # ATTENTION: FROM HERE ON, day_events are associated by lesson_key, not stunde
            # ----------------------------------------------------------------------------

            day_events_regular_by_lesson_key = {}
            day_events_regular.each_pair do |stunde, event_indices|
                event_indices.each do |cache_index|
                    event = @lesson_cache[cache_index]
                    day_events_regular_by_lesson_key[event[:lesson_key]] ||= Set.new()
                    day_events_regular_by_lesson_key[event[:lesson_key]] << cache_index
                end
            end
            day_events_regular = day_events_regular_by_lesson_key

            # 2c. sort events # NOT NECESSARY
#             day_events.each_pair do |lesson_key, events|
#                 events.sort! do |a, b|
#                     a[:stunde] <=> b[:stunde]
#                 end
#             end
#
            # 2c. find doppelstunden
            day_events.each_pair do |lesson_key, event_indices|
                next if lesson_key == 0
                day_events[lesson_key] = merge_same_events(event_indices.to_a.sort)
                day_events[lesson_key].each do |cache_index|
                    e = @lesson_cache[cache_index]
                    if e[:hausaufgaben_text]
                        e[:hausaufgaben_text] = e[:hausaufgaben_text].to_a.join('<br />')
                    end
                    if e[:stundenthema_text]
                        e[:stundenthema_text] = e[:stundenthema_text].to_a.join('<br />')
                    end
                    if e[:notizen]
                        e[:notizen] = e[:notizen].to_a.join('<br />')
                    end
                end
            end

            day_events_regular.each_pair do |lesson_key, event_indices|
                day_events_regular[lesson_key] = merge_same_events(event_indices.to_a.sort)
            end

            day_events_special = {}

            # 3. add today's events to lesson_events, collect lehrer and klassen events
            day_events.each_pair do |lesson_key, event_indices|
                if lesson_key != 0
                    @lesson_events[lesson_key] ||= {}
                    @lesson_events[lesson_key][ds_yw] ||= Set.new()
                    @lesson_events[lesson_key][ds_yw] += event_indices
                end
                event_indices.each do |cache_index|
                    event = @lesson_cache[cache_index]
                    (event[:lehrer_list] || Set.new()).each do |lehrer|
                        key = "_#{lehrer}"
                        day_events_special[key] ||= Set.new()
                        day_events_special[key] << cache_index
                    end
                    (event[:klassen_list] || Set.new()).each do |klasse|
                        key = "_#{klasse}"
                        day_events_special[key] ||= Set.new()
                        day_events_special[key] << cache_index
                    end
                    (event[:raum_list] || Set.new()).each do |raum|
                        key = "_@#{raum}"
                        day_events_special[key] ||= Set.new()
                        day_events_special[key] << cache_index
                    end
                end
            end
            day_events_regular.each_pair do |lesson_key, event_indices|
                @lesson_events_regular[lesson_key] ||= {}
                @lesson_events_regular[lesson_key][ds_yw] ||= Set.new()
                @lesson_events_regular[lesson_key][ds_yw] += event_indices
            end

            # 3b. merge same lehrer, klassen and room events and add them to lesson_events
            day_events_special.each_pair do |key, event_indices|
                day_events_special[key] = merge_same_events(event_indices)
                @lesson_events[key] ||= {}
                @lesson_events[key][ds_yw] ||= Set.new()
                @lesson_events[key][ds_yw] += day_events_special[key]
            end

            # 4. increment lesson offsets
            day_events.each_pair do |lesson_key, event_indices|
                next if lesson_key == 0
                events = event_indices.map { |x| @lesson_cache[x] }
                events.sort do |a, b|
                    a[:stunde] <=> b[:stunde]
                end.each do |event|
                    next if event[:pausenaufsicht]
                    event[:lesson_offset] = lesson_offset[lesson_key]
                    lesson_offset[lesson_key] += event[:count]
                end
            end
        end
        # The *_list Sets were only needed for the index (step 3). In the timetable
        # files they end up as their text ("#<Set: {...}>") – JSON knows no Sets.
        # Convert them once here instead of on every serialization (about
        # 100,000 files per update, ~80 % of the JSON time). Same output.
        @lesson_cache.each do |event|
            [:lehrer_list, :klassen_list, :raum_list].each do |key|
                event[key] = event[key].to_s if event[key].is_a?(Set)
            end
        end
        @events_by_lesson_key_and_offset = {}
        @regular_days_for_lesson_key = {}
        @lesson_cache.each.with_index do |event, cache_index|
            next if event[:lesson_offset].nil?
            @events_by_lesson_key_and_offset[event[:lesson_key]] ||= {}
            @events_by_lesson_key_and_offset[event[:lesson_key]][event[:lesson_offset]] = cache_index
        end
        @lesson_events_regular.each_pair do |lesson_key, ds_yw_info|
            ds_yw_info.values.each do |cache_indices|
                cache_indices.each do |cache_index|
                    event = @lesson_cache[cache_index]
                    @regular_days_for_lesson_key[event[:lesson_key]] ||= Set.new()
                    @regular_days_for_lesson_key[event[:lesson_key]] << event[:datum]
                end
            end
        end
        @regular_days_for_lesson_key.keys.each do |lesson_key|
            @regular_days_for_lesson_key[lesson_key] = @regular_days_for_lesson_key[lesson_key].to_a.sort
        end
        # Now purge all tablet bookings which have moved and send a message
        rows = neo4j_query(<<~END_OF_QUERY, {})
            MATCH (:Tablet)<-[:WHICH]-(b:Booking {confirmed: true})-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            RETURN i.offset, l.key, b
        END_OF_QUERY
        rows.each do |row|
            lesson_key = row['l.key']
            offset = row['i.offset']
            booking = row['b']
            cache_index = (@events_by_lesson_key_and_offset[lesson_key] || {})[offset]
            if cache_index
                entry = @lesson_cache[cache_index]
                b0 = "#{booking[:datum]}T#{booking[:start_time]}"
                b1 = "#{booking[:datum]}T#{booking[:end_time]}"
                l0 = entry[:start]
                l1 = entry[:end]
                shorthands = @@lessons[:lesson_keys][lesson_key][:lehrer]
                if b0 != l0 || b1 != l1
                    ds = "#{b0[8, 2]}.#{b0[5, 2]}.#{b0[0, 4]}"
                    fach = entry[:label_klasse_lang].gsub(/<[^>]+>/, '').strip
                    # lesson has moved, purge the tablet booking
                    neo4j_query(<<~END_OF_QUERY, {:lesson_key => lesson_key, :offset => offset, :timestamp => Time.now.to_i})
                        MATCH (:Tablet)<-[:WHICH]-(b:Booking {confirmed: true})-[:FOR]->(i:LessonInfo {offset: $offset})-[:BELONGS_TO]->(l:Lesson {key: $lesson_key})
                        SET i.updated = $timestamp
                        DETACH DELETE b;
                    END_OF_QUERY

                    # don't send mails if the booking was in the past for whatever reason
                    next if booking[:datum] < Date.today.to_s
                    
                    shorthands.each do |shorthand|
                        email = @@shorthands[shorthand]
                        user_info = @@user_info[email]
                        deliver_mail do
                            to email
                            bcc SMTP_FROM
                            from SMTP_FROM

                            subject "Tablet-Reservierung aufgehoben: #{fach}"

                            StringIO.open do |io|
                                io.puts "<p>Hallo!</p>"
                                io.puts "<p>Es tut mir leid, aber Ihre Lehrer-Tablet-Reservierung für #{fach} am #{ds} wurde aufgehoben, da die Stunde aufgrund von Änderungen am Vertretungsplan nun zu einem anderen Zeitpunkt stattfindet. Sie können ggfs. ein neues Tablet buchen.</p>"
                                io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                                io.string
                            end
                        end
                    end
                end
            end
        end

        # Now purge all tablet set bookings which have moved and send a message
        rows = neo4j_query(<<~END_OF_QUERY, {})
            MATCH (:TabletSet)<-[:BOOKED]-(b:Booking)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            RETURN i.offset, l.key, b
        END_OF_QUERY
        purged_tablet_set_bookings = Set.new()
        rows.each do |row|
            lesson_key = row['l.key']
            offset = row['i.offset']
            booking = row['b']
            cache_index = (@events_by_lesson_key_and_offset[lesson_key] || {})[offset]
            if cache_index
                entry = @lesson_cache[cache_index]
                b0 = "#{booking[:datum]}T#{booking[:start_time]}"
                b1 = "#{booking[:datum]}T#{booking[:end_time]}"
                l0 = entry[:start]
                l1 = entry[:end]
                shorthands = @@lessons[:lesson_keys][lesson_key][:lehrer]
                if b0 != l0 || b1 != l1

                    # only cancel a tablet set booking once even if multiple tablet sets have been booked for that lesson
                    temp = "#{lesson_key}/#{offset}"
                    next if purged_tablet_set_bookings.include?(temp)
                    purged_tablet_set_bookings << temp

                    ds = "#{b0[8, 2]}.#{b0[5, 2]}.#{b0[0, 4]}"
                    fach = entry[:label_klasse_lang].gsub(/<[^>]+>/, '').strip
                    # lesson has moved, purge the tablet set booking
                    neo4j_query(<<~END_OF_QUERY, {:lesson_key => lesson_key, :offset => offset, :timestamp => Time.now.to_i})
                        MATCH (b:Booking)-[:FOR]->(i:LessonInfo {offset: $offset})-[:BELONGS_TO]->(l:Lesson {key: $lesson_key})
                        SET i.updated = $timestamp
                        DETACH DELETE b;
                    END_OF_QUERY

                    # don't send mails if the booking was in the past for whatever reason
                    next if booking[:datum] < Date.today.to_s
                    
                    shorthands.each do |shorthand|
                        email = @@shorthands[shorthand]
                        deliver_mail do
                            to email
                            bcc SMTP_FROM
                            from SMTP_FROM

                            subject "Tabletsatz-Reservierung aufgehoben: #{fach}"

                            StringIO.open do |io|
                                io.puts "<p>Hallo!</p>"
                                io.puts "<p>Es tut mir leid, aber Ihre Lehrer-Tabletsatz-Reservierung für #{fach} am #{ds} wurde aufgehoben, da die Stunde aufgrund von Änderungen am Vertretungsplan nun zu einem anderen Zeitpunkt stattfindet. Sie können ggfs. einen neuen Tabletsatz buchen.</p>"
                                io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                                io.string
                            end
                        end
                    end
                end
            end
        end

        # Now detect all fixed lesson infos that have moved to another day, disabled lesson_fixed and send an e-mail
        rows = neo4j_query(<<~END_OF_QUERY, {})
            MATCH (i:LessonInfo {lesson_fixed: true})-[:BELONGS_TO]->(l:Lesson)
            RETURN i.offset, l.key, i.lesson_fixed_for, i.stundenthema_text;
        END_OF_QUERY
        rows.each do |row|
            # debug row.to_json
            lesson_key = row['l.key']
            offset = row['i.offset']
            fixed_for = row['i.lesson_fixed_for']
            stundenthema = row['i.stundenthema_text']
            cache_index = (@events_by_lesson_key_and_offset[lesson_key] || {})[offset]
            if cache_index
                entry = @lesson_cache[cache_index]
                shorthands = @@lessons[:lesson_keys][lesson_key][:lehrer]
                if fixed_for != entry[:datum]
                    ds = "#{fixed_for[8, 2]}.#{fixed_for[5, 2]}.#{fixed_for[0, 4]}"
                    ds_to = "#{entry[:datum][8, 2]}.#{entry[:datum][5, 2]}.#{entry[:datum][0, 4]}"
                    fach = entry[:label_klasse_lang].gsub(/<[^>]+>/, '').strip
                    # lesson has moved, set lesson_fixed to false
                    neo4j_query(<<~END_OF_QUERY, {:lesson_key => lesson_key, :offset => offset, :timestamp => Time.now.to_i})
                        MATCH (i:LessonInfo {offset: $offset})-[:BELONGS_TO]->(l:Lesson {key: $lesson_key})
                        SET i.lesson_fixed = false
                        SET i.updated = $timestamp;
                    END_OF_QUERY

                    # don't send mails if the booking was in the past for whatever reason
                    next if fixed_for < Date.today.to_s

                    shorthands.each do |shorthand|
                        email = @@shorthands[shorthand]
                        deliver_mail do
                            to email
                            bcc SMTP_FROM
                            from SMTP_FROM

                            subject "Stunde mit festem Termin verschoben: #{fach}"

                            StringIO.open do |io|
                                io.puts "<p>Hallo!</p>"
                                io.puts "<p>Es tut mir leid, aber Ihre mit einem festen Termin geplante Stunde für #{fach} wurde aufgrund von Änderungen am Vertretungsplan vom #{ds} auf den #{ds_to} verschoben:</p>"
                                io.puts "<p>#{stundenthema}</p>"
                                io.puts "<p>Bitte korrigieren Sie ggfs. den Stundeneintrag im Dashboard.</p>"
                                io.puts "<p>Viele Grüße,<br />#{WEBSITE_MAINTAINER_NAME}</p>"
                                io.string
                            end
                        end
                    end
                end
            end
        end
    end

    # The whole school's lessons as they actually take place (Vertretungsplan
    # applied), one file per ISO week in /internal/agenda (not served by nginx).
    # The Fachbegleitung tool pulls them read-only to search for lesson swaps.
    # No students and no Vertretungstexte: only classes, teacher shorthands,
    # subjects, rooms, times and whether a lesson is cancelled or substituted.
    AGENDA_EXPORT_DIR = '/internal/agenda'

    # One lesson as it actually takes place, read before step 2b of
    # update_timetables replaces fach and lehrer by labels.
    def agenda_export_entry(e)
        return nil unless e && e[:lesson] && !e[:regular] && e[:datum] && e[:stunde]
        current = lambda do |list|
            list = [list] unless list.is_a?(Array)
            values = (e[:entfall] ? list.first : list.last) || list.first || []
            [values].flatten.map { |x| x.to_s.strip }.reject { |x| x.empty? }.uniq
        end
        {
            :datum => e[:datum],
            :stunde => e[:stunde],
            :start => e[:start].to_s[11, 5],
            :end => e[:end].to_s[11, 5],
            :klassen => current.call(e[:klassen] || []),
            :lehrer => current.call(e[:lehrer] || []),
            :fach => current.call(e[:fach] || []).first,
            :raum => current.call(e[:raum] || []).first,
            :entfall => e[:entfall] ? true : false,
            :vertretung => (e[:lehrer] || []).size > 1 || (e[:klassen] || []).size > 1 || !e[:vertretungs_text].nil?,
            :aufsicht => e[:pausenaufsicht] ? true : false
        }
    end

    def write_agenda_export()
        weeks = {}
        (@agenda_export_lessons || []).each do |entry|
            yw = Date.parse(entry[:datum]).strftime('%G-%V')
            weeks[yw] ||= []
            weeks[yw] << entry
        end
        FileUtils.mkpath(AGENDA_EXPORT_DIR)
        generated = Time.now.strftime('%Y-%m-%dT%H:%M:%S%z')
        weeks.each_pair do |yw, lessons|
            path = File.join(AGENDA_EXPORT_DIR, "#{yw}.json.gz")
            temp = "#{path}.tmp"
            Zlib::GzipWriter.open(temp) do |f|
                f.print({:version => 1, :week => yw, :generated => generated,
                         :lessons => lessons.sort_by { |x| [x[:datum], x[:stunde]] }}.to_json)
            end
            FileUtils.mv(temp, path)
        end
        Dir[File.join(AGENDA_EXPORT_DIR, '*.json.gz')].each do |path|
            FileUtils.rm_f(path) unless weeks.include?(File.basename(path, '.json.gz'))
        end
        debug "agenda export: #{weeks.size} weeks, #{weeks.values.map(&:size).sum} lessons"
    end

    # homework in Lern-Apps set in the Kursbuch (include/lernapp_hausaufgaben.rb)
    # belongs to its lesson like the homework text: when the lesson moves, so
    # does its date
    def update_lernapp_homework_dates(regular_events_from)
        rows = neo4j_query(<<~END_OF_QUERY)
            MATCH (x:LernAppAssignment)
            WHERE x.lesson_offset IS NOT NULL AND x.due IS NOT NULL
            RETURN x.id AS id, x.lesson_key AS lesson_key, x.lesson_offset AS offset, x.due AS due;
        END_OF_QUERY
        today = Date.today.strftime('%Y-%m-%d')
        rows.each do |row|
            # (what is over stays)
            next if row['due'] < today
            cache_index = (@events_by_lesson_key_and_offset[row['lesson_key']] || {})[row['offset']]
            next if cache_index.nil?
            datum = @lesson_cache[cache_index][:datum]
            if datum >= regular_events_from
                days = @regular_days_for_lesson_key[row['lesson_key']] || []
                datum = days.select { |x| x <= datum }.last || days.select { |x| x >= regular_events_from }.first
            end
            next if datum.nil? || datum == row['due']
            neo4j_query(<<~END_OF_QUERY, {:id => row['id'], :due => datum})
                MATCH (x:LernAppAssignment {id: $id})
                SET x.due = $due;
            END_OF_QUERY
        end
    end

    def update_weeks(only_these_lesson_keys)
        hide_from_sus = Main.determine_hide_from_sus()
        debug "Updating weeks: #{only_these_lesson_keys.to_a.join(', ')} (hide_from_sus: #{hide_from_sus})"

        ical_info = {}
        result = neo4j_query(<<~END_OF_QUERY)
            MATCH (u:User)
            WHERE u.ical_token IS NOT NULL
            RETURN u.email, u.ical_token, COALESCE(u.omit_ical_types, []) AS omit_ical_types;
        END_OF_QUERY
        result.each do |entry|
            next unless entry['u.ical_token'] =~ /^[a-zA-Z0-9]+$/
            ical_info[entry['u.email']] = {:token => entry['u.ical_token'], :omit_ical_types => Set.new(entry['omit_ical_types']) }
        end

        all_stream_restrictions = Main.get_all_stream_restrictions()
        all_homeschooling_users = Main.get_all_homeschooling_users()
        lesson_homework_feedback = {}

        group_for_sus = {}
        results = neo4j_query(<<~END_OF_QUERY)
            MATCH (u:User)
            RETURN u.email, COALESCE(u.group2, 'A') AS group2;
        END_OF_QUERY
        results.each do |x|
            group_for_sus[x['u.email']] = x['group2']
        end

        events_with_data_cache = {}
        events_with_data_per_user_cache = {}
        start_date = Date.parse(@@config[:first_day])
        end_date = Date.parse(@@config[:last_day])
        start_yw = start_date.strftime('%G-%V')
        end_yw = end_date.strftime('%G-%V')
        jitsi_count_for_dh = {}
        p = start_date
        while p.wday != 1
            p -= 1
        end
        file_count = 0
        today_date = Date.today.strftime('%Y-%m-%d')
        today_plus_7_days = (Date.today + TIMETABLE_ENTRIES_VISIBLE_AHEAD_DAYS + 1).strftime('%Y-%m-%d')
        regular_events_from = Date.today + TIMETABLE_ENTRIES_VISIBLE_AHEAD_DAYS + 1
        regular_events_from = regular_events_from.strftime('%Y-%m-%d')
        # lesson events of a lesson key in a week as SuS see them (depends only on
        # lesson key and week, not on the person) – computed once per update
        sus_lesson_events = {}
        # per person: lesson keys of their timetable; directories already created
        user_lesson_keys = {}
        made_dirs = Set.new
        # appointments from an external calendar, per person (ical_import.rb)
        ical_weeks = {}
        # website events (three queries, two of them cleanups) – once per update, not per week
        all_website_events = nil
        aufsicht_start_date_index = 0
        all_homework = {}
        @@lessons[:lesson_keys].keys.each do |lesson_key|
            (@lesson_info[lesson_key] || {}).keys.sort.each do |offset|
                data = @lesson_info[lesson_key][offset][:data] || {}
                collected = {}
                [:hausaufgaben_text, :homework_nc].each do |k|
                    if data[k]
                        if data[k].class == String
                            unless data[k].strip.empty?
                                collected[k] = data[k]
                            end
                        else
                            if data[k]
                                collected[k] = data[k]
                            end
                        end
                    end
                end
                unless collected.empty?
                    [:homework_est_time].each do |k|
                        if data[k]
                            if data[k].class == String
                                unless data[k].strip.empty?
                                    collected[k] = data[k]
                                end
                            else
                                if data[k]
                                    collected[k] = data[k]
                                end
                            end
                        end
                    end
                    collected[:offset] = offset
                    cache_index = (@events_by_lesson_key_and_offset[lesson_key] || {})[offset]
                    if cache_index
                        datum = @lesson_cache[cache_index][:datum]
                        # if necessary, move datum to front until we hit a regular lesson
                        if datum >= regular_events_from
                            datum = @regular_days_for_lesson_key[lesson_key].select { |x| x <= datum }.last
                            datum = @regular_days_for_lesson_key[lesson_key].select { |x| x >= regular_events_from }.first if datum.nil?
                        end
                        all_homework[lesson_key] ||= {}
                        all_homework[lesson_key][datum] = collected
                    end
                end
            end
        end

        update_lernapp_homework_dates(regular_events_from)

        ical_events = {}
#         logged_emails = Set.new()
        while p <= end_date do
            p1 = p + 7
            p_yw = p.strftime('%G-%V')
            p_md = p.strftime('%m-%d')
            p_y = p.strftime('%Y')
            # aufsicht_start_date_for_dow = {}
            # (0..4).each do |dow|
            #     pt = p + dow
            #     pt_s = pt.strftime('%Y-%m-%d')
            #     while aufsicht_start_date_index < @@pausenaufsichten[:start_dates].size - 1 && @@pausenaufsichten[:start_dates][aufsicht_start_date_index + 1] >= pt_s
            #         aufsicht_start_date_index += 1
            #     end
            #     aufsicht_start_date_for_dow[dow] = @@pausenaufsichten[:start_dates][aufsicht_start_date_index]
            # end
            holidays = []
            holiday_dates = Set.new()
            @@ferien_feiertage.each do |entry|
                unless (entry[:from] >= p1.strftime('%Y-%m-%d') || entry[:to] < p.strftime('%Y-%m-%d'))
                    holidays << {
                        :start => entry[:from],
                        :end => (Date.parse(entry[:to]) + 1).strftime('%Y-%m-%d'),
                        :title => entry[:title]
                    }
                    temp0 = Date.parse(entry[:from])
                    temp1 = Date.parse(entry[:to])
                    while temp0 <= temp1
                        if temp0 >= p && temp0 <= p1
                            holiday_dates << temp0.strftime('%Y-%m-%d')
                        end
                        temp0 += 1
                    end
                end
            end
            @@tage_infos.each do |entry|
                unless (entry[:from] >= p1.strftime('%Y-%m-%d') || entry[:to] < p.strftime('%Y-%m-%d'))
                    holidays << {
                        :start => entry[:from],
                        :end => (Date.parse(entry[:to]) + 1).strftime('%Y-%m-%d'),
                        :title => entry[:title],
                        :label => entry[:title]
                    }
                end
            end
            website_events = []
            (all_website_events ||= Main.get_website_events).each do |entry|
                td0 = entry[:date]
                td1 = entry[:date_end] ? (Date.parse(entry[:date_end]) + 1).strftime('%Y-%m-%d') : (Date.parse(entry[:date]) + 1).strftime('%Y-%m-%d')
                unless (td0 >= p1.strftime('%Y-%m-%d') || td1 < p.strftime('%Y-%m-%d'))
                    website_events << {
                        :start => td0,
                        :end => td1,
                        :title => entry[:title],
                        :label => entry[:title],
                        # editable right in the timetable (new design, can_manage_news)
                        :website_event_id => entry[:id]
                    }
                end
            end
            public_test_events_for_klasse = {}
            @@klassen_order.each do |klasse|
                public_test_events_for_klasse[klasse] = (@public_test_entries_for_klasse[klasse] || {}).values.reject do |entry|
                    (entry[:datum] >= p1.strftime('%Y-%m-%d') || entry[:end_datum] < p.strftime('%Y-%m-%d')) || entry[:public_for_klasse] != 'yes'
                end.map do |entry|
                    title = entry[:typ]
                    unless (entry[:fach] || '').strip.empty?
                        title += " (#{entry[:fach]})"
                    end
                    {
                        :start => entry[:datum],
                        :end => (Date.parse(entry[:end_datum]) + 1).strftime('%Y-%m-%d'),
                        :title => title,
                        :label => title
                    }
                end
            end
            # write timetable info for each user (one file per week)
            temp = @@user_info.dup
            @@klassen_order.each do |klasse|
                temp["_#{klasse}"] = {
                    :is_klasse => true,
                    :klasse => klasse,
                    :id => @@klassen_id[klasse]
                }
            end
            ROOM_ORDER.each do |room|
                temp["_@#{room}"] = {
                    :is_room => true,
                    :room => room,
                    :id => @@room_ids[room]
                }
            end
            temp.each_pair do |email, user|
                [:private, :public].each do |mode|
                    file_id = user[(mode == :private) ? :id : :public_id]
                    # classes and rooms have no public view (no public_id) –
                    # they all wrote to the same /gen/w/<week>.json.gz before
                    next if file_id.nil? || file_id.to_s.empty?
                    path = "/gen/w/#{file_id}/#{p_yw}.json.gz"
                    if @@user_info[email] && (!@@user_info[email][:teacher]) && hide_from_sus
                        # # Blank all schueler timetables on the weekend before school starts
                        # if now.strftime('%Y-%m-%d') >= (Date.parse(@@config[:first_school_day]) - 2).strftime('%Y-%m-%d')
                        #     FileUtils::rm_f(path)
                        #     next
                        # end
                    end
                    # the same for every week and both modes – computed once per person
                    lesson_keys = user_lesson_keys[email] ||= begin
                        lesson_keys = @@lessons_for_user[email].dup
                        if email[0] == '_'
                            lesson_keys = Set.new(@@lessons_for_klasse[user[:klasse]])
                        end
                        lesson_keys ||= Set.new()
                        lesson_keys << "_#{user[:klasse]}" if user_has_role(email, :schueler)
                        lesson_keys << "_@#{user[:room]}" if user[:is_room]
                        if user_has_role(email, :praktikum)
                            lesson_keys |= Set.new(@@lessons[:lesson_keys].keys)
                        end
                        if user_has_role(email, :teacher)
                            lesson_keys << "_#{user[:shorthand]}"
                            (@@lessons_for_shorthand[user[:shorthand]] || []).each do |lesson_key|
                                lesson_keys << lesson_key
                            end
                        end
                        lesson_keys << "_#{user[:email]}"
                        lesson_keys
                    end
                    next if only_these_lesson_keys && (lesson_keys & only_these_lesson_keys).empty?
    #                 unless logged_emails.include?(email)
    #                     STDERR.puts email
    #                     logged_emails << email
    #                 end
                    dir = File.dirname(path)
                    FileUtils.mkpath(dir) if made_dirs.add?(dir)
                    file_count += 1
                    write_gz(path) do |f|
                        # per-user setup before this file (and the checksum compare of the previous one)
                        tick(:between_week_files)
                        events = []
                        cache_indices = Set.new()
                        lesson_keys.each do |lesson_key|
                            if (@@user_info[email] || {})[:teacher]
                                cache_indices.merge((@lesson_events[lesson_key] || {})[p_yw] || [])
                            else
                                cache_indices.merge(sus_lesson_events[[lesson_key, p_yw]] ||= (
                                    ((@lesson_events[lesson_key] || {})[p_yw] || []).select do |x|
                                        @lesson_cache[x][:datum] < regular_events_from
                                    end +
                                    ((@lesson_events_regular[lesson_key] || {})[p_yw] || []).select do |x|
                                        @lesson_cache[x][:datum] >= regular_events_from
                                    end
                                ))
                            end
                        end
                        if user[:is_room]
                            cache_indices += ((@lesson_events["_@#{user[:room]}"] || {})[p_yw] || Set.new())
                        end
                        tick(:w_cache_indices)
                        events += cache_indices.map { |x| @lesson_cache[x] }
                        holidays.each do |e|
                            e2 = e.dup
                            e2[:event_type] = :holiday
                            events << e2
                        end
                        website_events.each do |e|
                            e2 = e.dup
                            e2[:event_type] = :website_event
                            events << e2
                        end
                        if user[:klasse]
                            (public_test_events_for_klasse[user[:klasse]] || []).each do |e|
                                e2 = e.dup
                                e2[:event_type] = :public_test_event
                                events << e2
                            end
                        end
                        # add events
                        if mode == :private
                            ((@events_for_user[email] || {})[p_yw] || {}).each_pair do |eid, info|
                                event = info[:event]
                                organized_by = info[:organized_by]
                                if @@user_info[organized_by]
                                    if @@user_info[organized_by][:teacher]
                                        organized_by = @@user_info[organized_by][:display_last_name]
                                    else
                                        organized_by = @@user_info[organized_by][:display_name]
                                    end
                                end
                                event[:start_time] = fix_h_to_hh(event[:start_time])
                                event[:end_time] = fix_h_to_hh(event[:end_time])
                                events << {:lesson => false,
                                        :start => "#{event[:date]}T#{event[:start_time]}",
                                        :end => "#{event[:date]}T#{event[:end_time]}",
                                        :event_title => "#{event[:title]}",
                                        :description => "#{event[:description]}",
                                        :organized_by => organized_by,
                                        :organized_by_email => info[:organized_by],
                                        :eid => event[:id],
                                        :is_event => true,
                                        :room_name => event[:title].gsub(/\s/, '_').gsub(/[^a-zA-Z0-9_]/, '') + '_' + event[:id][0, 8],
                                        :datum => event[:date],
                                        :start_time => event[:start_time],
                                        :end_time => event[:end_time],
                                        :jitsi => event[:jitsi],
                                        :event_type => :event
                                        }
                            end
                        end

                        # an external calendar (ical_import.rb): only in the
                        # person's private file, never in the public one
                        if mode == :private && @@user_info[email] && user_has_role(email, :can_import_ical)
                            ical_weeks[email] ||= (IcalImport.events_by_week(email) rescue {})
                            (ical_weeks[email][p_yw] || []).each { |e| events << e.dup }
                        end

                        day_message_target = nil
                        if @@user_info[email]
                            if @@user_info[email][:teacher]
                                day_message_target = @@user_info[email][:shorthand]
                            else
                                day_message_target = @@user_info[email][:klasse]
                            end
                        else
                            if email[0] == '_' && KLASSEN_ORDER.include?(email[1, email.size - 1])
                                day_message_target = email[1, email.size- 1]
                            end
                        end

                        ((@@day_messages[p_yw] || {})[day_message_target] || {}).each_pair do |datum, messages|
                            events << {
                                :start => datum,
                                :end => (Date.parse(datum) + 1).strftime('%Y-%m-%d'),
                                :title => messages.join("<br />").gsub("\n", "<br />"),
                                :event_type => :website_event
                            }
                        end

                        tick(:w_collect_other_events)
                        # roles don't change during an update – look it up once per file, not per event
                        is_teacher = user_has_role(email, :teacher)
                        fixed_events = events.map do |e_old|
                            e = e_old.dup
                            if e[:lesson]
                                e[:event_type] = :lesson
                                e[:label] = is_teacher ? e[:label_klasse].dup : e[:label_lehrer].dup
                                e[:label_lang] = is_teacher ? e[:label_klasse_lang].dup : e[:label_lehrer_lang].dup
                                # if is_teacher
                                    # if e[:lesson_key] && @@lessons[:lesson_keys][e[:lesson_key]]
                                        # e[:label] = "<b>#{@@lessons[:lesson_keys][e[:lesson_key]][:pretty_folder_name].gsub(/\([^\)]+\)/, '').strip}</b> #{e[:label_klasse].scan(/\([^\)]+\)/)[0]}"
                                        # e[:label_lang] = "<b>#{@@lessons[:lesson_keys][e[:lesson_key]][:pretty_folder_name].gsub(/\([^\)]+\)/, '').strip}</b> #{e[:label_klasse].scan(/\([^\)]+\)/)[0]}"
                                    # end
                                # end
                                e[:label_short] = is_teacher ? e[:label_klasse_short].dup : e[:label_lehrer_short].dup
                                if user[:is_room]
                                    e[:label] = e[:label_room].dup
                                    e[:label_lang] = e[:label_room_lang].dup
                                    e[:label_short] = e[:label_room_short].dup
                                end
                                if e[:nc_folder]
                                    e[:nc_folder] = is_teacher ? e[:nc_folder][:teacher].dup : e[:nc_folder][:sus].dup
                                end
                                if e[:nc_collect_folder]
                                    e[:nc_collect_folder] = is_teacher ? e[:nc_collect_folder][:teacher].dup : e[:nc_collect_folder][:sus].dup
                                end
                                if e[:nc_return_folder]
                                    e[:nc_return_folder] = is_teacher ? e[:nc_return_folder][:teacher].dup : e[:nc_return_folder][:sus].dup
                                end
                                lesson_key = e[:lesson_key]
                                if e[:lesson] && (lesson_key != 0) && e[:lesson_offset]
                                    # 5. add information from database
                                    events_with_data_cache[lesson_key] ||= {}
                                    unless events_with_data_cache[lesson_key].include?(e[:lesson_offset])
                                        data = {}
                                        [:hausaufgaben_text, :stundenthema_text, :notizen].each do |k|
                                            values = Set.new()
                                            (0...e[:count]).each do |o|
                                                v = (((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:data] || {})[k] || ''
                                                values << v unless v.empty?
                                            end
                                            unless values.empty?
                                                data[k] = values.to_a.join('<br />')
                                            end
                                        end
                                        [:lesson_jitsi, :lesson_nc, :homework_nc, :breakout_rooms_roaming].each do |k|
                                            flag = false
                                            (0...e[:count]).each do |o|
                                                if (((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:data] || {})[k]
                                                    flag = true
                                                end
                                            end
                                            if flag
                                                data[k] = true
                                            end
                                        end
                                        [:homework_est_time].each do |k|
                                            sum = 0
                                            (0...e[:count]).each do |o|
                                                v = ((((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:data] || {})[k] || '').strip
                                                sum += v.to_i unless v.empty?
                                            end
                                            if sum > 0
                                                data[k] = sum.to_s
                                            end
                                        end
                                        [:breakout_rooms, :breakout_room_participants].each do |k|
                                            (0...e[:count]).each do |o|
                                                v = (((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:data] || {})[k] || []
                                                if v && (!v.empty?)
                                                    data[k] = v
                                                end
                                            end
                                        end
                                        [:booked_tablet].each do |k|
                                            (0...e[:count]).each do |o|
                                                v = (((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:data] || {})[k] || []
                                                if v && (!v.empty?)
                                                    tablet_id = v
                                                    data[k] = v
                                                    tablet_info = @@tablets[tablet_id]
                                                    data[:booked_tablet_label_long] = "<span class='tis' style='background-color: #{tablet_info[:bg_color]}; color: #{tablet_info[:fg_color]};'>#{tablet_id}</span> (#{tablet_info[:lagerort]})"
                                                    data[:booked_tablet_label_short] = "<span class='tis' style='background-color: #{tablet_info[:bg_color]}; color: #{tablet_info[:fg_color]};'>#{tablet_id}</span>"
                                                end
                                            end
                                        end
                                        [:booked_tablet_sets].each do |k|
                                            (0...e[:count]).each do |o|
                                                v = (((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:data] || {})[k] || []
                                                if v && (!v.empty?)
                                                    data[k] = v
                                                    # tablet_info = @@tablets[tablet_id]
                                                    # data[:booked_tablet_label_long] = "<span class='tis' style='background-color: #{tablet_info[:bg_color]}; color: #{tablet_info[:fg_color]};'>#{tablet_id}</span> (#{tablet_info[:lagerort]})"
                                                    # data[:booked_tablet_label_short] = "<span class='tis' style='background-color: #{tablet_info[:bg_color]}; color: #{tablet_info[:fg_color]};'>#{tablet_id}</span>"
                                                end
                                            end
                                        end
                                        [:booked_tablet_sets_total_count].each do |k|
                                            (0...e[:count]).each do |o|
                                                v = (((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:data] || {})[k]
                                                data[k] = v if v
                                            end
                                        end
                                        events_with_data_cache[lesson_key][e[:lesson_offset]] = data
                                    end
                                    events_with_data_per_user_cache[lesson_key] ||= {}
                                    events_with_data_per_user_cache[lesson_key][e[:lesson_offset]] ||= {}
                                    unless events_with_data_per_user_cache[lesson_key][e[:lesson_offset]].include?(email)
                                        user_data = {}
                                        (0...e[:count]).each do |o|
                                            comment_info = (((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:comments] || {})[email] || {}
                                            if comment_info[:text_comment]
                                                user_data[:text_comments] ||= []
                                                fach = @@lessons[:lesson_keys][lesson_key][:fach]
                                                fach = @@faecher[fach] if @@faecher[fach]
                                                from = "#{(@@user_info[comment_info[:tcf] || ''] || {})[:display_last_name]} (#{fach})"
                                                user_data[:text_comments] << {
                                                    :comment => comment_info[:text_comment],
                                                    :from => from,
                                                    :timestamp => comment_info[:timestamp],
                                                    :id => comment_info[:id]
                                                }
                                            end
                                        end
                                        (0...e[:count]).each do |o|
                                            comment_info = (((@lesson_info[lesson_key] || {})[e[:lesson_offset] + o] || {})[:comments] || {})[email] || {}
                                            if comment_info[:audio_comment_tag]
                                                user_data[:audio_comments] ||= []
                                                fach = @@lessons[:lesson_keys][lesson_key][:fach]
                                                fach = @@faecher[fach] if @@faecher[fach]
                                                from = "#{(@@user_info[comment_info[:acf] || ''] || {})[:display_last_name]} (#{fach})"
                                                user_data[:audio_comments] << {
                                                    :tag => comment_info[:audio_comment_tag],
                                                    :duration => comment_info[:duration],
                                                    :from => from,
                                                    :timestamp => comment_info[:timestamp],
                                                    :id => comment_info[:id]
                                                }
                                            end
                                        end
                                        # add homework feedback
                                        if is_teacher
                                            lesson_homework_feedback[e[:lesson_key]] ||= Main.get_homework_feedback_for_lesson_key(e[:lesson_key])
                                            if lesson_homework_feedback[e[:lesson_key]] && lesson_homework_feedback[e[:lesson_key]][e[:lesson_offset]]
                                                user_data[:homework_feedback] = lesson_homework_feedback[e[:lesson_key]][e[:lesson_offset]]
                                            end
                                        end

                                        # add lesson notes
                                        if @@lesson_keys_with_sus_feedback[e[:lesson_key]]
                                            if @@lesson_keys_with_sus_feedback[e[:lesson_key]].include?(Date.parse(e[:datum]).wday)
                                                user_data[:can_have_sus_feedback] = true
                                                if is_teacher
                                                    # teacher
                                                    user_data[:lesson_notes] = ((@lesson_notes_for_lesson_key[e[:lesson_key]] || {})[e[:lesson_offset]] || {}).reject do |email, text|
                                                        text.empty?
                                                    end
                                                else
                                                    # SuS
                                                    lesson_note = ((@lesson_notes_for_lesson_key[e[:lesson_key]] || {})[e[:lesson_offset]] || {})[user[:email]]
                                                    if lesson_note
                                                        user_data[:lesson_note] = lesson_note
                                                    end
                                                end
                                            end
                                        end

                                        events_with_data_per_user_cache[lesson_key][e[:lesson_offset]][email] = user_data
                                    end
                                    e[:data] = events_with_data_cache[lesson_key][e[:lesson_offset]]
                                    e[:per_user] = events_with_data_per_user_cache[lesson_key][e[:lesson_offset]][email]
                                end
                            end
                            e
                        end
                        tick(:w_fixed_events_with_data)
                        if user_has_role(email, :teacher)
                            fixed_events.map! do |event|
                                if event[:lesson] && event[:lesson_key]
                                    event[:schueler_for_lesson] = (@@schueler_for_lesson[event[:lesson_key]] || []).map do |email|
                                        {:email => email,
                                         :display_name => @@user_info[email][:display_name],
                                         :display_last_name => @@user_info[email][:display_last_name],
                                         :display_first_name => @@user_info[email][:display_first_name],
                                         :nc_login => @@user_info[email][:nc_login]
                                        }
                                    end
                                end
                                # mark event as entfall FOR THIS PERSON only
                                if event[:lehrer_removed]
                                    if event[:lehrer_removed].include?(@@user_info[email][:shorthand])
                                        event[:entfall] = true
                                    end
                                end
                                event
                            end
                            # inject saLzH SuS for this lesson, if any
                            fixed_events.map! do |event|
                                if event[:lesson] && event[:lesson_key]
                                    lesson_sus = Set.new(@@schueler_for_lesson[event[:lesson_key]] || [])
                                    salzh_sus = Set.new(@@current_salzh_status_by_email.keys)
                                    intersection = (lesson_sus & salzh_sus).select do |email|
                                        @@current_salzh_status_by_email[email][:status_end_date] >= event[:datum]
                                    end
                                    if intersection.size > 0
                                        intersection_sorted = intersection.to_a.sort
                                        contact_person_sus = intersection_sorted.select do |email|
                                            @@current_salzh_status_by_email[email][:status] == :contact_person
                                        end
                                        unless contact_person_sus.empty?
                                            event[:contact_person_sus] = contact_person_sus.map do |email|
                                                @@user_info[email][:display_name]
                                            end
                                        end
                                        salzh_sus = intersection_sorted.select do |email|
                                            @@current_salzh_status_by_email[email][:status] == :salzh
                                        end
                                        unless contact_person_sus.empty?
                                            event[:salzh_sus] = salzh_sus.map do |email|
                                                @@user_info[email][:display_name]
                                            end
                                        end
                                    end
                                end
                                event
                            end
                            # inject birthdays
                            p0 = p - 2
                            while p0 < p1 - 2 do
                                p_md = p0.strftime('%m-%d')
                                p_y = p0.strftime('%Y')
                                pt_md = p0.strftime('%m-%d')
                                pt_y = p0.strftime('%Y')
                                day_label = nil
                                if [0, 6].include?(p0.wday)
                                    day_label = p0.strftime('%d.%m.')
                                    pt_md = p.strftime('%m-%d')
                                    pt_y = p.strftime('%Y')
                                end
                                if @@birthday_entries[p_md]
                                    @@birthday_entries[p_md].each do |email|
                                        next unless (@@schueler_for_teacher[user[:shorthand]] || {}).include?(email)
                                        title = "🎂 #{@@user_info[email][:display_name]} (#{Main.tr_klasse(@@user_info[email][:klasse])})"
                                        if day_label
                                            title += " (am #{day_label})"
                                        end
                                        fixed_events << {
                                            :start => "#{pt_y}-#{pt_md}",
                                            :end => (Date.parse("#{pt_y}-#{pt_md}") + 1).strftime('%Y-%m-%d'),
                                            :title => title,
                                            :event_type => :birthday
                                        }
                                    end
                                end
                                p0 += 1
                            end
                        end
                        tick(:w_teacher_part)
                        if user[:is_room]
                            fixed_events.reject! do |event|
                                event[:lesson] && (!(event[:raum] || '').split('/').include?(user[:room]))
                            end
                            fixed_events.map! do |event|
                                event.delete(:data)
                                event.delete(:per_user)
                                event.delete(:lesson_offset)
                                event
                            end
                        end
                        if user[:is_klasse]
                            fixed_events.map! do |event|
                                # event.delete(:data)
                                event.delete(:per_user)
                                # event.delete(:lesson_offset)
                                event
                            end
                        end
                        tick(:w_room_klasse_part)
                        if user_has_role(email, :schueler)
                            # if it's a schüler, remove pausenaufsichten
                            fixed_events.reject! do |event|
                                event[:pausenaufsicht]
                            end
                            # if it's a schüler, only add events which have the right klasse
                            # (unless it's a phantom event)
                            fixed_events.reject! do |event|
                                flag = if event[:lesson] && (!event[:phantom_event]) && (!event[:pausenaufsicht])
                                    !((event[:klassen].first).include?(user[:klasse]) || (event[:klassen].last).include?(user[:klasse]))
                                else
                                    false
                                end
                                if flag
                                    if event[:lesson] && (@@lessons_for_user[email] || {}).include?(event[:lesson_key])
                                        flag = false
                                    end
                                end
                                # if flag
                                    # debug "Reject (klasse) :#{event.to_json}"
                                # end
                                flag
                            end
                            # also delete course events for SuS who don't take that course
                            # (unless it's a phantom event), see student_lessons.rb
                            own_lessons = @@lessons_for_user[user[:email]]
                            fixed_events.reject! do |event|
                                event[:lesson] && (!event[:phantom_event]) && (!event[:pausenaufsicht]) &&
                                    StudentLessons.foreign?(event, own_lessons)
                            end
                            # delete Notizen and booked tablet info for SuS
                            fixed_events.map! do |event|
                                if event[:data]
                                    event[:data].delete(:notizen)
                                    event[:data].delete(:booked_tablet)
                                    event[:data].delete(:booked_tablet_label_long)
                                    event[:data].delete(:booked_tablet_label_short)
                                    event[:data].delete(:booked_tablet_sets)
                                end
                                event
                            end
                            # unless SuS is permanently at home delete lesson_jitsi flag
                            # in some cases
                            # fixed_events.map! do |event|
                            #     if event[:lesson] && event[:data]
                            #         unless Main.stream_allowed_for_date_lesson_key_and_email(event[:datum], event[:lesson_key], email, all_stream_restrictions[event[:lesson_key]], all_homeschooling_users.include?(email), group_for_sus[email])
                            #             event[:data] = event[:data].reject { |x| x == :lesson_jitsi }
                            #         end
                            #     end
                            #     event
                            # end
                            # add schueler_offset_in_lesson for SuS
                            fixed_events.map! do |event|
                                if event[:lesson_key]
                                    event[:schueler_offset_in_lesson] = (@@schueler_offset_in_lesson[event[:lesson_key]] || {})[user[:email]] || 0
                                end
                                event
                            end
                            # Here used to be a JSON round trip of every event
                            # (JSON.parse(event.to_json).symbolize_keys) followed by merging future
                            # homework into the lesson data. It was the most expensive step of a full
                            # update. Since the round trip turned all keys inside :data into strings,
                            # the homework merge (which looked up symbols) never matched – SuS see
                            # homework in homework.json, not in the lesson events – and the iCal
                            # export found no lesson data for SuS (see sus_ical_without_lesson_data).
                            # Nothing below changes nested hashes; top-level changes only touch the
                            # per-user copies made in fixed_events, so no copy is needed.
                            fixed_events.map! do |event|
                                # mark event as entfall FOR THIS PERSON only
                                if @@user_info[email] && event[:klassen_removed]
                                    if event[:klassen_removed].include?(@@user_info[email][:klasse])
                                        event[:entfall] = true
                                    end
                                end
                                event
                            end
                        end
                        tick(:w_sus_part)
                        write_events = fixed_events.reject { |x| x[:deleted] || x['deleted']}
                        if mode == :public || user_has_role(email, :praktikum)
                            write_events.map! do |e|
                                e.delete(:data)
                                e.delete(:per_user)
                                e
                            end
                        end
                        if @@user_info[email] && (!@@user_info[email][:teacher]) && hide_from_sus
                            write_events.map! do |e|
                                if e[:lesson]
                                    e.delete(:raum)
                                    e.delete(:lesson_key)
                                    e.delete(:label_lehrer_short)
                                    e.delete(:label_klasse_short)
                                    e.delete(:label_lehrer)
                                    e.delete(:label_klasse)
                                    e.delete(:label_lehrer_lang)
                                    e.delete(:label_klasse_lang)
                                    e.delete(:label)
                                    e.delete(:label_lang)
                                    e.delete(:label_short)
                                    e.delete(:label_room)
                                    e.delete(:label_room_lang)
                                    e.delete(:label_room_short)
                                    e.delete(:lehrer_list)
                                    e.delete(:nc_folder)
                                    e.delete(:orig_lesson_key)
                                    e.delete(:vertretungs_text)
                                    e.delete(:data)
                                    subject = [
                                        ['Zauberkunst', 'Flitwick'],
                                        ['Wahrsagen', 'Trelawney'],
                                        ['Kräuterkunde', 'Sprout'],
                                        ['Muggelkunde', 'Burbage'],
                                        ['Pflege magischer Geschöpfe', 'Hagrid'],
                                        ['Zaubertränke', 'Snape'],
                                        ['Besenflug', 'Hooch'],
                                        ['Verteidigung gegen die dunklen Künste', 'Lupin']
                                        # ['Kreatives Chaos', 'Herr Dr. Wirrwarr'],
                                        # ['Schlafen für Fortgeschrittene', 'Frau Schlummer'],
                                        # ['Haustierpflege', 'Herr Tierlieb'],
                                        # ['Nonsenskunde', 'Frau Dr. Quatsch'],
                                        # ['Schokoladenwissenschaft', 'Herr Zuckerschnute'],
                                        # ['Zeitreisen', 'Frau Dr. Chronos'],
                                        # ['Unsichtbarkeitstraining für Anfänger', 'Frau Nebel-Schleierhaft'],
                                        # ['Pflanzenflüstern und Kräuterschnack', 'Frau Grünkraut'],
                                    ].sample
                                    e[:label_lehrer_lang] = "#{subject[1]}"
                                    e[:label_lehrer_short] = "#{subject[1]}"
                                    e[:label_lang] = "<b>#{subject[0]}</b> (#{subject[1]})"
                                    e[:label_short] = "<b>#{subject[0]}</b> (#{subject[1]})"
                                    e[:label] = "<b>#{subject[0]}</b> (#{subject[1]})"
                                end
                                e
                            end
                        end


                        # if user[:is_room]
                        #     STDERR.puts write_events.to_yaml
                        # end

                        tick(:week_events)
                        f.print({:events => write_events,
                                :switch_week => Main.get_switch_week_for_date(p)}.to_json)
                        tick(:week_to_json)
                        if only_these_lesson_keys.nil? && email[0] != '_'
                            today_s = Date.today.strftime('%Y-%m-%d')
                            write_events.each do |_event|
                                # keys are strings for SuS and symbols for LuL – read both (this
                                # replaces a JSON round trip of every event, which was slow)
                                event = IndifferentKeys.new(_event)
                                next if event['start'][0, 10] < today_s

                                key = nil
                                date = nil
                                tstart = nil
                                tend = nil
                                if event['lesson']
                                    if (event['data'] || {})['lesson_jitsi']
                                        key = "#{event['lesson_key']}/#{event['lesson_offset']}"
                                        date = event['start'][0, 10]
                                        tstart = event['start'][11, 5]
                                        tend = event['end'][11, 5]
                                    end
                                elsif event['is_event']
                                    if event['jitsi']
                                        key = "#{event['eid']}"
                                        date = event['start'][0, 10]
                                        tstart = event['start'][11, 5]
                                        tend = event['end'][11, 5]
                                    end
                                end
                                if key
                                    jitsi_count_for_dh[date] ||= {}
                                    jitsi_count_for_dh[date][key] ||= {:start => tstart, :end => tend, :count => 0}
                                    jitsi_count_for_dh[date][key][:count] += 1
                                end
                            end
                        end
                        tick(:week_jitsi_count)

                        if ical_info[email] && mode == :private
                            # same condition as the SuS part above
                            sus_ical_without_lesson_data = user_has_role(email, :schueler)
                            ical_events[email] ||= []
                            write_events.each do |event|
                                # what came from an external calendar does not go out again
                                next if event[:event_type].to_s == 'agenda'
                                # STDERR.puts event.keys.to_json
                                event_str = StringIO.open do |io|
                                    # if event[:is_event]
                                    #     io.puts "BEGIN:VEVENT"
                                    #     io.puts "DTSTART;TZID=Europe/Berlin:#{event[:start].gsub('-', '').gsub(':', '')}00"
                                    #     io.puts "DTEND;TZID=Europe/Berlin:#{event[:end].gsub('-', '').gsub(':', '')}00"
                                    #     io.puts "SUMMARY:#{fix_label_for_unicode(event[:event_title])}"
                                    #     io.puts "DESCRIPTION:#{event[:description].gsub("\n", "\\n")}"
                                    #     io.puts "END:VEVENT"
                                    # end
                                    next if event[:label].nil? && event[:title].nil? && event[:event_title].nil?
                                    io.puts "BEGIN:VEVENT"
                                    if event[:start].include?('T')
                                        io.puts "DTSTART;TZID=Europe/Berlin:#{event[:start].gsub('-', '').gsub(':', '')}00"
                                        io.puts "DTEND;TZID=Europe/Berlin:#{event[:end].gsub('-', '').gsub(':', '')}00"
                                    else
                                        io.puts "DTSTART;TZID=Europe/Berlin:#{event[:start].gsub('-', '')}"
                                        io.puts "DTEND;TZID=Europe/Berlin:#{event[:end].gsub('-', '')}"
                                    end
                                    io.puts "SUMMARY:#{fix_label_for_unicode(event[:label] || event[:title] || event[:event_title])}"
                                    temp = StringIO.open do |io2|
                                        # SuS: no lesson data in the iCal export (as before, see above)
                                        data = sus_ical_without_lesson_data ? {} : (event[:data] || {})
                                        if data[:stundenthema_text]
                                            io2.puts data[:stundenthema_text]
                                            io2.puts
                                        end
                                        if data[:lesson_jitsi] || data[:lesson_nc]
                                            options = []
                                            options << 'Jitsi' if data[:lesson_jitsi]
                                            options << 'Nextcloud' if data[:lesson_nc]
                                            io2.puts "Die Stunde wird per #{options.join(' / ')} durchgeführt."
                                            io2.puts
                                        end
                                        if data[:notizen]
                                            io2.puts data[:notizen]
                                            io2.puts
                                        end
                                        if data[:hausaufgaben_text] || data[:homework_nc]
                                            options = []
                                            options << 'Nextcloud' if data[:homework_nc]
                                            options_label = ''
                                            options_label = " (#{options.join(' / ')})" unless options.empty?
                                            io2.print "Hausaufgaben#{options_label}"
                                            if data[:hausaufgaben_text]
                                                io2.print ': '
                                                io2.puts data[:hausaufgaben_text]
                                            else
                                                io2.puts
                                            end
                                            io2.puts
                                        end
                                        if event[:vertretungs_text]
                                            io2.puts event[:vertretungs_text]
                                            io2.puts
                                        end
                                        if event[:description]
                                            io2.puts event[:description].gsub(/<\/?[^>]+>/, '')
                                            io2.puts
                                            io.puts "X-ALT-DESC;FMTTYPE=text/html:#{event[:description].gsub("\n", ' ')}"
                                        end
                                        io2.string.strip
                                    end
                                    unless temp.empty?
                                        io.puts "DESCRIPTION:#{temp.gsub("\n", "\\n")}"
                                    end
    #                                 io.puts "UID:#{tag}-#{event[:tag]}"
                                    io.puts "END:VEVENT"
                                    io.string.strip
                                end
                                # debug ical_info[email][:omit_ical_types].to_json
                                # debug event[:event_type].class
                                unless ical_info[email][:omit_ical_types].include?(event[:event_type].to_s)
                                    ical_events[email] << event_str unless event_str.nil?
                                end
                            end
                        end
                        tick(:week_ical)
                    end
                end
            end
            p += 7
        end
        tick(:between_week_files)
        ical_events.each_pair do |email, events|
            next if @@user_info[email] && (!@@user_info[email][:teacher]) && hide_from_sus
            FileUtils::mkpath('/gen/ical')
            File.open("/gen/ical/#{ical_info[email][:token]}.ics", 'w') do |f|
                f.puts "BEGIN:VCALENDAR"
                f.puts "VERSION:2.0"
                f.puts "CALSCALE:GREGORIAN"
                f.puts "X-WR-CALNAME:Dashboard #{SCHUL_NAME}"
                events.each do |e|
                    x = e.strip
                    f.puts x unless x.empty?
                end
                f.puts "END:VCALENDAR"
            end
        end
        if only_these_lesson_keys.nil?
            File.open('/gen/jitsi_projection.json', 'w') do |f|
                f.write(jitsi_count_for_dh.to_json)
            end
        end

        holidays = []
        @@ferien_feiertage.each do |entry|
            unless (entry[:to] < @@config[:first_day] || entry[:from] > @@config[:last_day])
                holidays << {
                    :start => entry[:from],
                    :end => Date.parse(entry[:to]).strftime('%Y-%m-%d'),
                    :title => entry[:title]
                }
            end
        end
        @@tage_infos.each do |entry|
            unless (entry[:to] < @@config[:first_day] || entry[:from] > @@config[:last_day])
                holidays << {
                    :start => entry[:from],
                    :end => Date.parse(entry[:to]).strftime('%Y-%m-%d'),
                    :title => entry[:title]
                }
            end
        end
        # write timetable info for each lesson series (entire time range: all.json.gz)
        @lesson_events.each_pair do |lesson_key, levents|
            next if only_these_lesson_keys && (!only_these_lesson_keys.include?(lesson_key))
            lesson_info = @@lessons[:lesson_keys][lesson_key]
            next if lesson_info.nil?
            path = "/gen/w/#{lesson_info[:id]}/all.json.gz"
            FileUtils.mkpath(File.dirname(path))
            write_gz(path) do |f|
                events = []
                events += holidays
                levents.keys.sort.each do |yw|
                    events += levents[yw].map { |x| @lesson_cache[x] }
                end
                events.sort! do |a, b|
                    "#{a[:datum] || a[:start]}/#{a[:stunde]}" <=> "#{b[:datum] || b[:start]}/#{b[:stunde]}"
                end
                events.map! do |e|
                    e[:label] = e[:label_klasse_short].dup
                    e
                end
                f.print(events.reject { |x| x[:deleted] }.to_json)
            end
        end
        # write messages for each user
        @@user_info.each_pair do |email, user|
            next unless user_has_role(email, :can_receive_messages)
            lesson_keys = @@lessons_for_user[email].dup
            lesson_keys ||= Set.new()
            lesson_keys << "_#{user[:klasse]}" if user_has_role(email, :schueler)
            lesson_keys << "_#{user[:shorthand]}" if user_has_role(email, :teacher)
            if only_these_lesson_keys && (lesson_keys & only_these_lesson_keys).empty?
                unless only_these_lesson_keys.include?(:all_messages) || only_these_lesson_keys.include?(:event)
                    next
                end
            end
            path = "/gen/w/#{user[:id]}/messages.json.gz"
            FileUtils.mkpath(File.dirname(path))
            write_gz(path) do |f|
                messages = []
                (@text_comments_for_user[email] || {}).each_pair do |lesson_key, e0|
                    e0.each_pair do |offset, e1|
                        messages << e1
                        messages.last[:lesson_key] = lesson_key
                    end
                end
                (@audio_comments_for_user[email] || {}).each_pair do |lesson_key, e0|
                    e0.each_pair do |offset, e1|
                        messages << e1
                        messages.last[:lesson_key] = lesson_key
                    end
                end
                (@messages_for_user[email] || {}).each_pair do |mid, info|
                    messages << {:mid => mid, :timestamp => info[:timestamp], :from => info[:from] }
                end
                messages.sort! do |a, b|
                    b[:timestamp] <=> a[:timestamp]
                end
                messages.map! do |x|
                    t = Time.at(x[:timestamp])
                    x[:date] = t.strftime('%Y-%m-%d')
                    x[:dow] = t.wday
                    x[:from_email] = x[:from]
                    x[:from] = "#{(@@user_info[x[:from]] || {})[:display_name] || x[:from]}"
                    x
                end
                f.print(messages.to_json)
            end
        end
        # write homework for each user
        temp = @@user_info.dup
        @@klassen_order.each do |klasse|
            temp["_#{klasse}"] = {
                :klasse => klasse,
                :id => @@klassen_id[klasse]
            }
        end
        temp.each_pair do |email, user|
            next if @@user_info[email] && (!@@user_info[email][:teacher]) && hide_from_sus
            lesson_keys = @@lessons_for_user[email].dup
            if email[0] == '_'
                lesson_keys = Set.new(@@lessons_for_klasse[user[:klasse]])
            end
            lesson_keys ||= Set.new()
            lesson_keys << "_#{user[:klasse]}" if user_has_role(email, :schueler)
            lesson_keys << "_#{user[:shorthand]}" if user_has_role(email, :teacher)
            if only_these_lesson_keys && (lesson_keys & only_these_lesson_keys).empty?
                unless only_these_lesson_keys.include?(:all_messages) || only_these_lesson_keys.include?(:event)
                    next
                end
            end
            path = "/gen/w/#{user[:id]}/homework.json.gz"
            FileUtils.mkpath(File.dirname(path))
            write_gz(path) do |f|
                homework = {}
                lesson_keys.each do |lesson_key|
                    (all_homework[lesson_key] || {}).keys.sort.each do |datum|
                        next if datum < today_date || datum >= today_plus_7_days
                        homework[datum] ||= []
                        homework[datum] << {:lesson_key => lesson_key, :info => all_homework[lesson_key][datum]}
                    end
                end
                chronological_homework = []
                homework.keys.sort.each do |datum|
                    homework[datum].each do |entry|
                        fach = @@lessons[:lesson_keys][entry[:lesson_key]][:fach]
                        fach = @@faecher[fach] if @@faecher[fach]
                        if user_has_role(email, :teacher)
                            klassen = @@lessons[:lesson_keys][entry[:lesson_key]][:klassen]
                            fach = "#{fach} (#{klassen.sort.map { |x| Main.tr_klasse(x) }.join(', ')})"
                        end
                        lehrer = @@lessons[:lesson_keys][entry[:lesson_key]][:lehrer]
                        if entry[:info]
                            homework_text = []
                            homework_text << entry[:info][:hausaufgaben_text] if entry[:info][:hausaufgaben_text]
                            homework_text << "Es befinden sich Hausaufgaben in der Nextcloud." if entry[:info][:homework_nc]
                            chronological_homework << {
                                :datum => datum,
                                :text => homework_text,
                                :fach => fach,
                                :lehrer => lehrer.map { |x| (@@user_info[@@shorthands[x]] || {})[:display_last_name]}.join(', '),
                                :est_time => entry[:info][:homework_est_time].to_i,
                                :lesson_key => entry[:lesson_key],
                                :offset => entry[:info][:offset],
                            }
                        end
                    end
                end
                f.print(chronological_homework.to_json)
            end
        end
        STDERR.puts
        return file_count
    end

    def update_recipients(only_this_email = nil)
        debug "Updating recipients"
        # write recipients for each user
        group_for_sus = {}
        results = neo4j_query(<<~END_OF_QUERY)
            MATCH (u:User)
            RETURN u.email, COALESCE(u.group2, 'A') AS group2;
        END_OF_QUERY
        results.each do |x|
            group_for_sus[x['u.email']] = x['group2']
        end
        groups_for_user = {}
        # TODO: Also handle angebote!
        users_with_defined_groups = nil
        if only_this_email
            users_with_defined_groups = [only_this_email]
        else
            users_with_defined_groups = neo4j_query(<<~END_OF_QUERY).map { |x| x['ou.email'] }
                MATCH (g:Group)-[:DEFINED_BY]->(ou:User)
                WHERE COALESCE(g.deleted, false) = false
                WITH g, ou
                RETURN DISTINCT ou.email;
            END_OF_QUERY
        end
        # debug users_with_defined_groups.to_yaml
        stored_groups = neo4j_query(<<~END_OF_QUERY, {:emails => users_with_defined_groups}).map { |x| {:email => x['ou.email'], :info => x['g'], :recipient => x['u.email']} }
            MATCH (g:Group)-[:DEFINED_BY]->(ou:User)
            WHERE COALESCE(g.deleted, false) = false
            AND ou.email IN $emails
            WITH g, ou
            OPTIONAL MATCH (u)-[r:IS_PART_OF]->(g)
            WHERE (u:User OR u:ExternalUser OR u:PredefinedExternalUser) AND COALESCE(r.deleted, false) = false
            RETURN g, u.email, ou.email
            ORDER BY g.created DESC, g.id;
        END_OF_QUERY
        # debug stored_groups.to_yaml
        stored_groups.each do |x|
            groups_for_user[x[:email]] ||= {}
            groups_for_user[x[:email]][x[:info][:id]] ||= { :name => x[:info][:name], :recipients => []}
            groups_for_user[x[:email]][x[:info][:id]][:recipients] << x[:recipient]
        end
        # debug groups_for_user.to_yaml

        ev_users = Set.new()
        ev_name_for_email = {}
        temp = neo4j_query(<<~END_OF_QUERY) do |row|
            MATCH (u:User {ev: true})
            RETURN u.email, u.ev_name;
        END_OF_QUERY
            email = "eltern.#{row['u.email']}"
            ev_users << email
            ev_name_for_email[email] = row['u.ev_name']
        end

        @@user_info.each_pair do |email, user|
            next if only_this_email && only_this_email != email
            # who may write messages or run polls (CAN_CREATE_POLLS also for
            # students who aren't in the SV: polls choose their participants here)
            next unless user_has_role(email, :can_write_messages) || user_has_role(email, :gev) || user_has_role(email, :can_create_polls)
            path = "/gen/w/#{user[:id]}/recipients.json.gz"
            FileUtils.mkpath(File.dirname(path))
            write_gz(path) do |f|
                recipients = {}
                klassen = @@klassen_order
                klassen.each do |klasse|
                    # a class without students must still have a list (the
                    # message page calls .length on it)
                    recipients["/klasse/#{klasse}"] = {:label => "Klasse #{klasse}",
                                                       :entries => @@schueler_for_klasse[klasse] || []
                                                       }
                    # we don't need A/B groups anymore
                    # groups_for_klasse = Set.new()
                    # (@@schueler_for_klasse[klasse] || []).each do |email|
                    #     if group_for_sus[email]
                    #         groups_for_klasse << group_for_sus[email]
                    #     end
                    # end
                    # if groups_for_klasse.size > 1
                    #     groups_for_klasse.each do |group|
                    #         recipients["/klasse/#{klasse}/#{group}"] =
                    #                 {:label => "Klasse #{klasse} (Gruppe #{group})",
                    #                  :entries => @@schueler_for_klasse[klasse].select { |email| group_for_sus[email] == group }
                    #                 }
                    #     end
                    # end
                    teacher_emails = []
                    (@@teachers_for_klasse[klasse] || {}).keys.each do |shorthand|
                        next unless @@shorthands[shorthand]
                        teacher_emails << @@user_info[@@shorthands[shorthand]][:email]
                    end
                    recipients["/klasse/#{klasse}/lehrer"] =
                            {:label => "Lehrer der Klasse #{klasse}",
                             :entries => teacher_emails
                            }
                end
                klassen.each do |klasse|
                    (@@schueler_for_klasse[klasse] || []).each do |email|
                        recipients[email] = {:label => @@user_info[email][:display_name]}
                    end
                end
                if user_has_role(email, :teacher) || user_has_role(email, :technikteam)
                    @@user_info.each_pair do |email, user|
                        next unless user_has_role(email, :teacher)
                        recipients[email] = {:label => @@user_info[email][:display_name],
                                             :teacher => true}
                    end
                end
                recipients['/schueler/*'] = {:label => 'Gesamte Schülerschaft',
                                             :entries => @@user_info.select { |k, v| !v[:teacher]}.map { |k, v| k }}
                if user_has_role(email, :teacher) || user_has_role(email, :gev)
                    recipients['/eltern/*'] = {:label => 'Gesamte Elternschaft',
                                               :entries => @@user_info.select { |k, v| !v[:teacher]}.map { |k, v| 'eltern.' + k }}
                    recipients['/ev/*'] = {:label => 'Gesamte Elternvertreter:innenschaft',
                                               :entries => ev_users.to_a.sort}
                end
                recipients['/lehrer/*'] = {:label => 'Gesamtes Kollegium',
                                            :teacher => true,
                                            :entries => @@user_info.select { |k, v| v[:teacher]}.map { |k, v| k }}
                (groups_for_user[email] || {}).each_pair do |gid, g|
                    recipients["/custom/#{gid}"] = {:label => g[:name], :entries => g[:recipients]}
                end

                groups = recipients.keys.select do |key|
                    recipients[key].include?(:entries)
                end.sort do |a, b|
                    (recipients[b][:entries] || []).size <=> (recipients[a][:entries] || []).size
                end
                data = {:recipients => recipients, :groups => groups}
                f.print(data.to_json)
            end
        end
    end

    # Enters an event for a person in a week and remembers where it went.
    def place_event(email, yw, eid, entry)
        @events_for_user[email] ||= {}
        @events_for_user[email][yw] ||= {}
        @events_for_user[email][yw][eid] = entry
        (@event_placements[eid] ||= Set.new) << [email, yw]
    end

    # Removes an event from every person and week it was entered in.
    def remove_event_placements(eid)
        (@event_placements.delete(eid) || []).each do |email, yw|
            ((@events_for_user[email] || {})[yw] || {}).delete(eid)
        end
    end

    # Writes a generated gzip file only if its content changed (see
    # gz_output.rb) and counts written/unchanged files for the log.
    # Enters one text comment row (from the database) into the caches.
    def apply_text_comment_row(row)
        @lesson_info[row[:key]] ||= {}
        @lesson_info[row[:key]][row[:info][:offset]] ||= {}
        @lesson_info[row[:key]][row[:info][:offset]][:comments] ||= {}
        @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]] ||= {}
        @text_comments_for_user[row[:schueler]] ||= {}
        @text_comments_for_user[row[:schueler]][row[:key]] ||= {}
        if row[:info][:comment]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:text_comment] = row[:info][:comment]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:tcf] = row[:tcf]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:timestamp] = row[:info][:updated]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:id] = row[:info][:id]
            @text_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]] ||= {}
            @text_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:text_comment] = row[:info][:comment]
            @text_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:from] = row[:tcf]
            @text_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:timestamp] = row[:info][:updated]
            @text_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:id] = row[:info][:id]
        else
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:text_comment)
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:tcf)
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:timestamp)
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:id)
            @text_comments_for_user[row[:schueler]][row[:key]].delete(row[:info][:offset])
            if @text_comments_for_user[row[:schueler]][row[:key]].empty?
                @text_comments_for_user[row[:schueler]].delete(row[:key])
            end
        end
    end

    # Enters one audio comment row (from the database) into the caches.
    def apply_audio_comment_row(row)
        @lesson_info[row[:key]] ||= {}
        @lesson_info[row[:key]][row[:info][:offset]] ||= {}
        @lesson_info[row[:key]][row[:info][:offset]][:comments] ||= {}
        @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]] ||= {}
        @audio_comments_for_user[row[:schueler]] ||= {}
        @audio_comments_for_user[row[:schueler]][row[:key]] ||= {}
        if row[:info][:tag]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:audio_comment_tag] = row[:info][:tag]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:duration] = row[:info][:duration]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:acf] = row[:acf]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:timestamp] = row[:info][:updated]
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]][:id] = row[:info][:id]
            @audio_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]] ||= {}
            @audio_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:audio_comment_tag] = row[:info][:tag]
            @audio_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:duration] = row[:info][:duration]
            @audio_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:from] = row[:acf]
            @audio_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:timestamp] = row[:info][:updated]
            @audio_comments_for_user[row[:schueler]][row[:key]][row[:info][:offset]][:id] = row[:info][:id]
        else
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:audio_comment_tag)
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:duration)
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:acf)
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:timestamp)
            @lesson_info[row[:key]][row[:info][:offset]][:comments][row[:schueler]].delete(:id)
            @audio_comments_for_user[row[:schueler]][row[:key]].delete(row[:info][:offset])
            if @audio_comments_for_user[row[:schueler]][row[:key]].empty?
                @audio_comments_for_user[row[:schueler]].delete(row[:key])
            end
        end
    end

    # Takes the comments of a lesson completely from the database: inserting or
    # deleting lessons shifts their offsets (/api/insert_lesson, delete_lessons),
    # and incremental updates would keep them at their old offsets as well.
    def reload_comments_for_lesson_key(lesson_key)
        (@lesson_info[lesson_key] || {}).each_value { |info| info.delete(:comments) }
        [@text_comments_for_user, @audio_comments_for_user].each do |per_user|
            per_user.each_value { |per_key| per_key.delete(lesson_key) }
        end
        neo4j_query(<<~END_OF_QUERY, {:key => lesson_key}).each do |x|
            MATCH (s:User)<-[:TO]-(c:TextComment)-[:BELONGS_TO]->(l:Lesson {key: $key})
            OPTIONAL MATCH (c)-[:FROM]->(tcf:User)
            RETURN c, l.key AS key, s.email, tcf.email;
        END_OF_QUERY
            apply_text_comment_row({:info => x['c'], :key => x['key'], :schueler => x['s.email'], :tcf => x['tcf.email']})
        end
        neo4j_query(<<~END_OF_QUERY, {:key => lesson_key}).each do |x|
            MATCH (s:User)<-[:TO]-(c:AudioComment)-[:BELONGS_TO]->(l:Lesson {key: $key})
            OPTIONAL MATCH (c)-[:FROM]->(acf:User)
            RETURN c, l.key AS key, s.email, acf.email;
        END_OF_QUERY
            apply_audio_comment_row({:info => x['c'], :key => x['key'], :schueler => x['s.email'], :acf => x['acf.email']})
        end
    end

    def write_gz(path, &block)
        t0 = clock
        inner = 0.0
        written = GzOutput.write_if_changed(path) do |io|
            t1 = clock
            block.call(io)
            inner += clock - t1
        end
        @phase_times[:gz_checksum_compare_write] += (clock - t0) - inner if @phase_times
        @gz_stats ||= Hash.new(0)
        @gz_stats[written ? :written : :unchanged] += 1
        written
    end

    # Timing of a full update by phase (logged at the end), to see where the
    # time goes: mark! starts a section, tick(:phase) adds the time since the
    # last mark to that phase.
    def clock
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def mark!
        @mark = clock
    end

    def tick(phase)
        now = clock
        @phase_times[phase] += now - @mark if @phase_times && @mark
        @mark = now
    end

    def log_phase_times
        return unless @phase_times
        parts = @phase_times.sort_by { |_, t| -t }.map { |phase, t| sprintf('%s %.1f s', phase, t) }
        debug "Timing: #{parts.join(', ')}"
    end

    def update(only_these_lesson_keys)
        @gz_stats = Hash.new(0)
        @phase_times = Hash.new(0.0)
        mark!
        if only_these_lesson_keys.nil?
            begin
                update_timetables()
            rescue StandardError => e
                STDERR.puts e
            end
            tick(:update_timetables)
            begin
                write_agenda_export()
            rescue StandardError => e
                STDERR.puts "agenda export: #{e}"
            end
            tick(:agenda_export)
            begin
                update_recipients()
            rescue StandardError => e
                STDERR.puts e
            end
            tick(:recipients)
            begin
                Main.log_freiwillig_salzh_sus_for_today()
            rescue StandardError => e
                STDERR.puts e
            end
            tick(:salzh_log)
        end

        add_these_lesson_keys = Set.new()

        @lesson_info ||= {}
        @text_comments_for_user ||= {}
        @audio_comments_for_user ||= {}
        @messages_for_user ||= {}
        @events_for_user ||= {}
        # where each event is entered in @events_for_user: eid => Set[[email, yw]]
        @event_placements ||= {}
        # for whom each message is entered in @messages_for_user: mid => Set[email]
        @message_placements ||= {}
        @lesson_info_last_timestamp ||= 0
        @public_test_entries_for_klasse ||= {}
        # in which class each class test is entered: test id => klasse
        @public_test_klasse ||= {}
        @lesson_notes_for_lesson_key ||= {}
        fetched_lesson_info_count = 0
        fetched_text_comments_count = 0
        fetched_audio_comments_count = 0
        fetched_message_count = 0
        # refresh lesson info from database
        # first delete all info entries which are not present anymore
        (only_these_lesson_keys || []).each do |lesson_key|
            if @lesson_info[lesson_key]
                present_offsets = neo4j_query(<<~END_OF_QUERY, {:lesson_key => lesson_key}).map { |x| x['i.offset'] }
                    MATCH (i:LessonInfo)-[:BELONGS_TO]->(l:Lesson {key: $lesson_key})
                    RETURN i.offset;
                END_OF_QUERY
                present_offsets = Set.new(present_offsets)
                @lesson_info[lesson_key].select! do |offset, info|
                    present_offsets.include?(offset)
                end
            elsif lesson_key =~ /^_event_/
                event_id = lesson_key.sub('_event_', '')
                rows = neo4j_query(<<~END_OF_QUERY, {:eid => event_id}).map { |x| x['u.email'] }
                    MATCH (u:User)-[:IS_PARTICIPANT]->(e:Event {id: $eid})
                    RETURN u.email;
                END_OF_QUERY
                rows.each do |email|
                    add_these_lesson_keys << "_#{email}"
                end
                ou_email = neo4j_query_expect_one(<<~END_OF_QUERY, {:eid => event_id})['u.email']
                    MATCH (e:Event {id: $eid})-[:ORGANIZED_BY]->(u:User)
                    RETURN u.email;
                END_OF_QUERY
                add_these_lesson_keys << "_#{ou_email}"
                # people who saw the event before (removed participants, old
                # organizer) need their files rewritten as well
                (@event_placements[event_id] || []).each do |email, _yw|
                    add_these_lesson_keys << "_#{email}"
                end
            elsif lesson_key =~ /^_poll_run_/
                poll_run_id = lesson_key.sub('_poll_run_', '')
                rows = neo4j_query(<<~END_OF_QUERY, {:prid => poll_run_id}).map { |x| x['u.email'] }
                    MATCH (u:User)-[:IS_PARTICIPANT]->(pr:PollRun {id: $prid})
                    RETURN u.email;
                END_OF_QUERY
                rows.each do |email|
                    add_these_lesson_keys << "_#{email}"
                end
                ou_email = neo4j_query_expect_one(<<~END_OF_QUERY, {:prid => poll_run_id})['u.email']
                    MATCH (pr:PollRun {id: $prid})-[:RUNS]->(p:Poll)-[:ORGANIZED_BY]->(u:User)
                    RETURN u.email;
                END_OF_QUERY
                add_these_lesson_keys << "_#{ou_email}"
            elsif lesson_key =~ /^_groups_/
                email = lesson_key.sub('_groups_/', '')
                update_recipients(email)
            elsif lesson_key =~ /^_angebote_/
                email = lesson_key.sub('_angebote_/', '')
                update_recipients(email)
            elsif lesson_key =~ /^_klasse_/
                klasse = lesson_key.sub('_klasse_', '')
                add_these_lesson_keys << "_#{klasse}"
                (@@schueler_for_klasse[klasse] || []).each do |email|
                    add_these_lesson_keys << "_#{email}"
                end
            end
        end
        # now fetch all updated info nodes with booked tablet sets
        rows = neo4j_query(<<~END_OF_QUERY, {:ts => @lesson_info_last_timestamp}).map { |x| {:info => x['i'], :key => x['key'], :tablet_set_id => x['tablet_set_id'] } }
            MATCH (t:TabletSet)<-[:BOOKED]-(b:Booking)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            WHERE i.updated >= $ts
            RETURN i, l.key AS key, t.id AS tablet_set_id;
        END_OF_QUERY
        updated_booked_tablet_sets_for_lesson_key_and_offset = {}
        rows.each do |row|
            updated_booked_tablet_sets_for_lesson_key_and_offset[row[:key]] ||= {}
            updated_booked_tablet_sets_for_lesson_key_and_offset[row[:key]][row[:info][:offset]] ||= []
            updated_booked_tablet_sets_for_lesson_key_and_offset[row[:key]][row[:info][:offset]] << row[:tablet_set_id]
        end
        # now fetch all updated info nodes
        rows = neo4j_query(<<~END_OF_QUERY, {:ts => @lesson_info_last_timestamp}).map { |x| {:info => x['i'], :key => x['key'], :tablet_id => x['tablet_id'] } }
            MATCH (i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            WHERE i.updated >= $ts
            WITH i, l
            OPTIONAL MATCH (t:Tablet)<-[:WHICH]-(b:Booking {confirmed: true})-[:FOR]->(i)
            RETURN i, l.key AS key, t.id AS tablet_id;
        END_OF_QUERY
        fetched_lesson_info_count = rows.size
        rows.each do |row|
            @lesson_info[row[:key]] ||= {}
            @lesson_info_last_timestamp = row[:info][:updated] if row[:info][:updated] > @lesson_info_last_timestamp
            h = row[:info].reject do |k, v|
                [:offset, :updated].include?(k)
            end
            @lesson_info[row[:key]][row[:info][:offset]] ||= {}
            @lesson_info[row[:key]][row[:info][:offset]][:data] = h
            if @lesson_info[row[:key]][row[:info][:offset]][:data][:ha_amt_text]
                parts = []
                parts << @lesson_info[row[:key]][row[:info][:offset]][:data][:hausaufgaben_text]
                parts << @lesson_info[row[:key]][row[:info][:offset]][:data][:ha_amt_text]
                parts.reject! { |x| x.nil? || x.empty? }
                @lesson_info[row[:key]][row[:info][:offset]][:data][:hausaufgaben_text] = parts.join("\n")
            end

            if row[:tablet_id]
                tablet_info = @@tablets[row[:tablet_id]]
                @lesson_info[row[:key]][row[:info][:offset]][:data][:booked_tablet] = row[:tablet_id]
            end
            tablet_set_ids = (updated_booked_tablet_sets_for_lesson_key_and_offset[row[:key]] || {})[row[:info][:offset]]
            if tablet_set_ids
                tablet_set_ids.sort!
                @lesson_info[row[:key]][row[:info][:offset]][:data][:booked_tablet_sets] = tablet_set_ids
                @lesson_info[row[:key]][row[:info][:offset]][:data][:booked_tablet_sets_total_count] = tablet_set_ids.inject(0) { |sum, x| sum + ((@@tablet_sets[x] || {}) [:count] || 0)}
            end
        end
        # refresh text comments from database
        @text_comments_last_timestamp ||= 0
        rows = neo4j_query(<<~END_OF_QUERY, {:ts => @text_comments_last_timestamp}).map { |x| {:info => x['c'], :key => x['key'], :schueler => x['s.email'], :tcf => x['tcf.email'] } }
            MATCH (s:User)<-[:TO]-(c:TextComment)-[:BELONGS_TO]->(l:Lesson)
            WHERE c.updated >= $ts
            WITH s, c, l
            OPTIONAL MATCH (c)-[:FROM]->(tcf:User)
            RETURN c, l.key AS key, s.email, tcf.email;
        END_OF_QUERY
        fetched_text_comments_count = rows.size
        rows.each do |row|
            @text_comments_last_timestamp = row[:info][:updated] if row[:info][:updated] > @text_comments_last_timestamp
            apply_text_comment_row(row)
        end
        # refresh audio comments from database
        @audio_comments_last_timestamp ||= 0
        rows = neo4j_query(<<~END_OF_QUERY, {:ts => @audio_comments_last_timestamp}).map { |x| {:info => x['c'], :key => x['key'], :schueler => x['s.email'], :acf => x['acf.email'] } }
            MATCH (s:User)<-[:TO]-(c:AudioComment)-[:BELONGS_TO]->(l:Lesson)
            WHERE c.updated >= $ts
            WITH s, c, l
            OPTIONAL MATCH (c)-[:FROM]->(acf:User)
            RETURN c, l.key AS key, s.email, acf.email;
        END_OF_QUERY
        fetched_audio_comments_count = rows.size
        rows.each do |row|
            @audio_comments_last_timestamp = row[:info][:updated] if row[:info][:updated] > @audio_comments_last_timestamp
            apply_audio_comment_row(row)
        end
        # comments of updated lessons: completely from the database (offsets may have shifted)
        (only_these_lesson_keys || []).each do |lesson_key|
            next unless @@lessons[:lesson_keys].include?(lesson_key)
            reload_comments_for_lesson_key(lesson_key)
        end
        begin
            # refresh messages from database
            @messages_last_timestamp ||= 0
            messages_query_ts = @messages_last_timestamp
            new_rows = neo4j_query(<<~END_OF_QUERY, {:ts => @messages_last_timestamp})
                MATCH (u:User)<-[rt:TO]-(m:Message)-[:FROM]->(mf:User)
                WHERE m.updated >= $ts OR rt.updated >= $ts
                RETURN m, mf.email, COLLECT(u.email), COLLECT(rt)
                ORDER BY m.created DESC;
            END_OF_QUERY
            new_rows.map! do |x|
                {:info => x['m'],
                 :from => x['mf.email'],
                 :to_list => x['COLLECT(u.email)'],
                 :rt_list => x['COLLECT(rt)'].map { |x| x.transform_keys { |y| y.to_sym }}
                }
            end
            fetched_message_count = rows.size
            new_rows.each do |row|
                mid = row[:info][:id]
                # A changed message comes with its complete recipient list: take it out
                # for everyone no longer on it – otherwise removed recipients kept seeing
                # it until the service restarted (like @event_placements for events).
                # If only single recipient edges changed, the list is not complete.
                if mid && (row[:info][:updated] || 0) >= messages_query_ts
                    ((@message_placements[mid] || Set.new) - Set.new(row[:to_list])).each do |email|
                        (@messages_for_user[email] || {}).delete(mid)
                    end
                    @message_placements[mid] = Set.new
                end
                row[:to_list].each.with_index do |to, to_index|
                    rt = row[:rt_list][to_index]
                    @messages_for_user[to] ||= {}
                    @messages_last_timestamp = row[:info][:updated] if row[:info][:updated] > @messages_last_timestamp
                    if (rt || {})[:updated]
                        @messages_last_timestamp = rt[:updated] if rt[:updated] > @messages_last_timestamp
                    end
                    if row[:info][:id] && !row[:info][:deleted] && !(rt || {})[:deleted]
                        @messages_for_user[to][row[:info][:id]] = {
                            :timestamp => row[:info][:created],
                            :from => row[:from]
                        }
                        (@message_placements[mid] ||= Set.new) << to if mid
                    else
                        @messages_for_user[to].delete(row[:info][:id])
                        @message_placements[mid]&.delete(to) if mid
                    end
                end
            end
            # rows = neo4j_query(<<~END_OF_QUERY, {:ts => @messages_last_timestamp}).map { |x| {:info => x['m'], :from => x['mf.email'], :to => x['u.email'], :rt => x['rt'] } }
            #     MATCH (u:User)<-[rt:TO]-(m:Message)-[:FROM]->(mf:User)
            #     WHERE m.updated >= $ts OR rt.updated >= $ts
            #     RETURN m, mf.email, u.email, rt
            #     ORDER BY m.created DESC
            # END_OF_QUERY
            # fetched_message_count = rows.size
            # rows.each do |row|
            #     @messages_for_user[row[:to]] ||= {}
            #     @messages_last_timestamp = row[:info][:updated] if row[:info][:updated] > @messages_last_timestamp
            #     if (row[:rt] || {})[:updated]
            #         @messages_last_timestamp = row[:rt][:updated] if row[:rt][:updated] > @messages_last_timestamp
            #     end
            #     if row[:info][:id] && !row[:info][:deleted] && !(row[:rt] || {})[:deleted]
            #         @messages_for_user[row[:to]][row[:info][:id]] = {
            #             :timestamp => row[:info][:created],
            #             :from => row[:from]
            #         }
            #     else
            #         @messages_for_user[row[:to]].delete(row[:info][:id])
            #     end
            # end
        rescue StandardError => e
            STDERR.puts e
        end
        # refresh public tests from database
        @public_tests_last_timestamp ||= 0
        rows = neo4j_query(<<~END_OF_QUERY, {:ts => @public_tests_last_timestamp}).map { |x| x['t'] }
            MATCH (t:Test)
            WHERE t.updated >= $ts
            RETURN t;
        END_OF_QUERY
        fetched_public_test_entries = rows.size
        rows.each do |row|
            @public_test_entries_for_klasse[row[:klasse]] ||= {}
            @public_tests_last_timestamp = row[:updated] if row[:updated] > @public_tests_last_timestamp
            # moved to another class: out of the old one (it stayed there before)
            old_klasse = @public_test_klasse[row[:id]]
            if old_klasse && old_klasse != row[:klasse]
                (@public_test_entries_for_klasse[old_klasse] || {}).delete(row[:id])
            end
            @public_test_klasse[row[:id]] = row[:klasse]
            if (row[:deleted] || false) || (row[:public_for_klasse] || 'no') != 'yes'
                @public_test_entries_for_klasse[row[:klasse]].delete(row[:id])
            else
                row[:end_datum] ||= row[:datum]
                @public_test_entries_for_klasse[row[:klasse]][row[:id]] = row
            end
        end
        # refresh events from database
        @events_last_timestamp ||= 0
        rows = neo4j_query(<<~END_OF_QUERY, {:ts => @events_last_timestamp}).map { |x| {:info => x['e'], :organized_by => x['ou.email'] } }
            MATCH (e:Event)-[:ORGANIZED_BY]->(ou:User)
            WHERE e.updated >= $ts
            RETURN e, ou.email
            ORDER BY e.created DESC
        END_OF_QUERY
        fetched_event_count = rows.size
        eids = Set.new()
        rows.each do |row|
            eids << row[:info][:id]
        end
        temp = neo4j_query(<<~END_OF_QUERY, {:eids => eids.to_a.sort}).map { |x| {:eid => x['e.id'], :participant => x['u.email'], :rt => x['rt'] } }
            MATCH (u:User)-[rt:IS_PARTICIPANT]->(e:Event)
            WHERE e.id IN $eids
            RETURN e.id, u.email, rt
        END_OF_QUERY
        all_prows = {}
        temp.each do |entry|
            all_prows[entry[:eid]] ||= []
            all_prows[entry[:eid]] << {:participant => entry[:participant],
                                       :rt => entry[:rt]}
        end
        rows.each do |row|
            eid = row[:info][:id]
            ds_date = Date.parse(row[:info][:date])
            ds_yw = ds_date.strftime('%G-%V')
            entry = {:event => row[:info], :organized_by => row[:organized_by]}
            # Take the event out of every week it was entered in before, then
            # enter it again where it belongs now. Otherwise a moved event
            # stays in its old week and removed participants keep seeing it
            # ("ghost events") until the service restarts.
            remove_event_placements(eid) if eid
            # add event to organizer's events
            if eid && !row[:info][:deleted]
                place_event(row[:organized_by], ds_yw, eid, entry)
            end
            prows = all_prows[eid] || []
            prows.each do |prow|
                @events_last_timestamp = row[:info][:updated] if row[:info][:updated] > @events_last_timestamp
                if (prow[:rt] || {})[:updated]
                    @events_last_timestamp = prow[:rt][:updated] if prow[:rt][:updated] > @events_last_timestamp
                end
                if eid && !row[:info][:deleted] && !(prow[:rt] || {})[:deleted]
                    place_event(prow[:participant], ds_yw, eid, entry)
                end
            end
        end
        # now fetch all updated lesson
        @lesson_notes_last_timestamp ||= 0
        rows = neo4j_query(<<~END_OF_QUERY, {:ts => @lesson_notes_last_timestamp})
            MATCH (u:User)<-[:BY]-(n:LessonNote)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
            WHERE n.updated >= $ts
            RETURN u.email, n.text, i.offset, l.key, n.updated;
        END_OF_QUERY
        fetched_lesson_note_count = rows.size
        rows.each do |row|
            @lesson_notes_last_timestamp = row['n.updated'] if row['n.updated'] > @lesson_notes_last_timestamp
            @lesson_notes_for_lesson_key[row['l.key']] ||= {}
            @lesson_notes_for_lesson_key[row['l.key']][row['i.offset']] ||= {}
            @lesson_notes_for_lesson_key[row['l.key']][row['i.offset']][row['u.email']] = row['n.text']
        end
        debug "Fetched #{fetched_lesson_info_count} updated lesson events, #{fetched_text_comments_count} updated text comments, #{fetched_audio_comments_count} updated audio comments, #{fetched_message_count} updated messages, #{fetched_event_count} updated events, #{fetched_public_test_entries} public test entries and #{fetched_lesson_note_count} lesson notes."

        unless add_these_lesson_keys.empty?
            only_these_lesson_keys = (only_these_lesson_keys || Set.new()) | add_these_lesson_keys
        end
        tick(:fetch_from_database)
        file_count = update_weeks(only_these_lesson_keys)
        tick(:after_week_loop)
        debug "Files: #{@gz_stats[:written]} written, #{@gz_stats[:unchanged]} unchanged"
        log_phase_times
        return file_count
    end
end
