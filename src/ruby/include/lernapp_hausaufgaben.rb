# Lern-Apps as homework (doc/Lern-Apps.md, »Hausaufgaben«): an assignment
# with a date (include/lernapps.rb) is homework for that day and stands where
# all homework stands – the panel »Hausaufgaben« beside the timetable, the
# lesson of the course on that day, and the Kursbuch, where teachers set it
# (preview/lernapp_homework.js, preview/lessons.js). One way for every app:
# the dashboard knows the app's exercises from its »tasks« setting and hands
# over what was chosen, the app only reads it.
#
#   (:User)-[:LERNAPP_HOMEWORK {done}]->(:LernAppAssignment)
#       the student's own »erledigt«, as for other homework; teachers don't
#       see it
#   x.lesson_key, x.lesson_offset (course, students): the lesson of the
#       Kursbuch it was set in; it moves with that lesson (timetable.rb
#       keeps x.due up to date)
class Main < Sinatra::Base
    # ---------- the exercises of an app ----------

    # where an app's exercises are: {:key, :count_setting, :rows}, or nil –
    # its »tasks« setting, or a »lines« setting that names rows of a grid
    # (»rows_setting«); key: that setting only
    def lernapp_tasks(app_id, key = nil)
        @lernapp_tasks ||= {}
        @lernapp_tasks[[app_id, key]] ||= begin
            declared = lernapp_values_declared(app_id)
            read = lernapp_rows_reader(LernAppStore.live_path(app_id))
            s = (declared['settings'] || []).find { |x| x['type'] == 'tasks' && (key.nil? || x['key'] == key) }
            if s
                {:key => s['key'], :count_setting => s['count_setting'],
                 :rows => (s['from'] ? read.(s['from']) : LernAppRows.check(s['list'])[0]) || []}
            else
                # (a grid and a table may share the setting)
                same = (declared['results'] || []).select { |d| d['rows_from'] && d['rows_setting'] && (key.nil? || d['rows_setting'] == key) }
                next_one = same.first
                next_one ? {:key => next_one['rows_setting'], :count_setting => same.filter_map { |d| d['count_setting'] }.first,
                            :rows => read.(next_one['rows_from']) || []} : {}
            end
        end
        @lernapp_tasks[[app_id, key]].empty? ? nil : @lernapp_tasks[[app_id, key]]
    end

    LERNAPP_WORKLOAD_CACHE = {}
    LERNAPP_WORKLOAD_CACHE_MAX = 500
    LERNAPP_WORKLOAD_LOCK = Mutex.new

    # {:tasks, :minutes} of an assignment, {} without exercises chosen
    def lernapp_workload(x, app_id)
        stored = lernapp_assignment_settings(x)
        return {} if stored.nil? || !LernAppStore.published?(app_id)
        tasks = lernapp_tasks(app_id)
        return {} if tasks.nil?
        settings = LernAppSettings.effective(lernapp_live_settings(app_id), stored)
        items, count = settings[tasks[:key]], tasks[:count_setting] && settings[tasks[:count_setting]]
        return {} unless items.is_a?(Array) && !items.empty?
        key = [app_id, LernAppStore.live_commit(app_id), items, count]
        LERNAPP_WORKLOAD_LOCK.synchronize do
            unless LERNAPP_WORKLOAD_CACHE.key?(key)
                LERNAPP_WORKLOAD_CACHE.shift while LERNAPP_WORKLOAD_CACHE.size >= LERNAPP_WORKLOAD_CACHE_MAX
                LERNAPP_WORKLOAD_CACHE[key] = LernAppRows.workload(tasks[:rows], items, count) || {}
            end
            LERNAPP_WORKLOAD_CACHE[key]
        end
    end

    # ---------- the homework of the session user ----------

    # for the timetable page; never breaks it
    def lernapp_homework
        list = if schueler_logged_in?
                   lernapp_homework_of_student
               elsif teacher_logged_in?
                   lernapp_homework_of_teacher
               end
        (list || []).sort_by { |x| [x[:due], x[:personal] ? 1 : 0, x[:title].to_s, x[:id]] }
    rescue StandardError => e
        debug "lernapp_homework: #{e}"
        []
    end

    def lernapp_homework_of_student
        rows = lernapp_assignment_rows_for_me.select { |row| LernAppTargets.homework?(row['x']) }
        return [] if rows.empty?
        email = @session_user[:email]
        marks = neo4j_query(<<~END_OF_QUERY, :email => email, :ids => rows.map { |row| row['x'][:id] }).to_h { |r| [r['id'], r] }
            MATCH (x:LernAppAssignment) WHERE x.id IN $ids
            OPTIONAL MATCH (:User {email: $email})-[d:LERNAPP_HOMEWORK]->(x)
            OPTIONAL MATCH (r:LernAppResult {assignment: x.id, erledigt: true})-[:OF]->(:User {email: $email})
            RETURN x.id AS id, d.done AS done, count(r) > 0 AS reported;
        END_OF_QUERY
        keys = @@lessons_for_user[email] || []
        rows.map do |row|
            x, a = row['x'], row['a']
            m = marks[x[:id]] || {}
            # (given to single students in a course: its lesson only if
            # they are still in it)
            key = keys.include?(x[:lesson_key]) ? x[:lesson_key] : nil
            lernapp_homework_entry(x, a).merge(
                :lesson_key => key,
                :subject => key ? lernapp_course_subject(key) : a[:subject],
                :teacher => lernapp_teacher_name(row['teacher']),
                :url => lernapp_url_for_student(x, a),
                :done => LernAppTargets.done?(m['done'], m['reported']),
            )
        end
    end

    # what the teacher set; for single students without names (the
    # timetable may be on the projector)
    def lernapp_homework_of_teacher
        rows = neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email])
            MATCH (u:User {email: $email})<-[:BY]-(x:LernAppAssignment)-[:FOR_APP]->(a:LernApp {status: 'aktiv'})
            WHERE x.due IS NOT NULL
            RETURN x, a;
        END_OF_QUERY
        rows.map do |row|
            x, a = row['x'], row['a']
            lernapp_homework_entry(x, a).merge(
                :lesson_key => x[:lesson_key],
                :subject => x[:kind] == 'class' ? lernapp_target_label(x) : (x[:lesson_key] ? lernapp_course_label(x[:lesson_key]) : a[:subject]),
                :for => lernapp_for_some(x),
                :url => lernapp_ansicht_url(a[:id], x[:id]),
            )
        end
    end

    def lernapp_homework_entry(x, a)
        h = {:id => x[:id], :app_id => a[:id], :title => a[:title], :due => x[:due], :note => x[:note], :personal => x[:kind] == 'students'}
        # (how long it takes matters until the day)
        h.merge!(lernapp_workload(x, a[:id])) if LernAppTargets.current?(x, Date.today.strftime('%Y-%m-%d'))
        h
    end

    # »für 3 Schüler:innen«, nil for a whole group
    def lernapp_for_some(x)
        return nil unless x[:kind] == 'students'
        n = (x[:emails] || []).size
        n == 1 ? 'für eine Person' : "für #{n} Schüler:innen"
    end

    # as the other homework names it: »Mathematik«
    def lernapp_course_subject(key)
        fach = (@@lessons[:lesson_keys][key] || {})[:fach]
        (@@faecher[fach] || fach).to_s
    end

    def lernapp_teacher_name(email)
        info = @@user_info[email] || {}
        info[:display_name_official] || info[:display_name] || ''
    end

    # the address of the app for a student: with the assignment where it
    # matters to the app – level 2 reports its result to it, and another
    # assignment of the same app may have other settings
    def lernapp_url_for_student(x, a)
        a[:level].to_i == 2 || lernapp_assignment_settings(x) ? "#{lernapp_url(a[:id])}?freischaltung=#{x[:id]}" : lernapp_url(a[:id])
    end

    post '/api/lernapp_homework_done' do
        assert(schueler_logged_in?, 'students only')
        data = parse_request_data(:required_keys => [:id, :done], :types => {:done => Object},
                                  :max_body_length => 1024, :max_value_lengths => {:id => 100})
        assert([true, false].include?(data[:done]), 'done: true or false')
        assert(lernapp_assignment_rows_for_me.any? { |row| row['x'][:id] == data[:id] && LernAppTargets.homework?(row['x']) }, 'not your homework')
        neo4j_query_expect_one(<<~END_OF_QUERY, :email => @session_user[:email], :id => data[:id], :done => data[:done])
            MATCH (u:User {email: $email}), (x:LernAppAssignment {id: $id})
            MERGE (u)-[d:LERNAPP_HOMEWORK]->(x)
            SET d.done = $done
            RETURN x.id;
        END_OF_QUERY
        respond(:ok => true)
    end

    # ---------- setting homework: the Kursbuch and »Zuweisen« ----------

    # the short list to tick in »Zuweisen«, for apps without a page of their
    # own for choosing (»choose«); given: what the group already had
    LERNAPP_TASKS_SHOWN = 300

    post '/api/lernapp_tasks' do
        require_teacher!
        data = parse_request_data(:required_keys => [:app_id, :key, :given], :types => {:given => Array},
                                  :max_body_length => 256 * 1024, :max_value_lengths => {:app_id => 100, :key => 100})
        require_lernapp_to_assign!(data[:app_id])
        tasks = lernapp_tasks(data[:app_id], data[:key])
        assert(tasks, 'no tasks for this setting')
        rows = tasks[:rows].first(LERNAPP_TASKS_SHOWN)
        had = LernAppRows.given(tasks[:rows], lernapp_keys(data[:given]), rows.map { |r| r['key'] })
        respond(:rows => rows.map { |r| r.merge({'given' => had[r['key']]}.compact) })
    end

    # a list of keys from the page
    def lernapp_keys(list)
        (list || []).select { |x| x.is_a?(String) && x.size <= 200 }.map(&:strip)
    end

    # the markup of the dialog (preview/lernapp_assign.js), for teachers
    def lernapp_assign_dialog
        teacher_logged_in? ? File.read('/static/preview/lernapp_assign.html') : ''
    end

    # an active, published app the teacher may give to others: its node
    def require_lernapp_to_assign!(id)
        app = lernapp_with_owner(id)
        assert(app && app[0][:status] == 'aktiv', 'Lern-App is not active')
        assert(app[0][:catalog_hidden] != true || app[1] == @session_user[:email] || lernapp_reviewer_logged_in?, 'Lern-App is not in the catalog')
        assert(LernAppStore.published?(app[0][:id]), 'Lern-App is not published')
        app[0]
    end

    # the next lessons of a course, for »Bis wann?«
    def lernapp_lesson_days(key)
        LernAppTargets.lesson_days(key, @@lessons[:timetables], @@lessons[:start_date_for_date], @@holiday_dates, Date.today, 3)
    end

    # the year and course kind of a course, for the exercises shown first
    def lernapp_course_level(key)
        info = @@lessons[:lesson_keys][key] || {}
        {:grades => (info[:klassen] || []).filter_map { |k| LernAppTargets.grade(k) }.uniq.sort, :course => lernapp_lesson_kind(key)}
    end

    # 'LK', 'GK' or nil
    def lernapp_lesson_kind(key)
        info = @@lessons[:lesson_keys][key] || {}
        return nil if ((info[:klassen] || []) & OBERSTUFE).empty?
        Main.schuelerliste_lk_lesson?(info) ? 'LK' : (info[:pretty_fach].to_s =~ /\sGK\z/ ? 'GK' : nil)
    end

    # what ready() tells an app beside the name: the student's year and, in
    # the upper school, whether they take the app's subject as LK or GK
    def lernapp_student_level(email, subject)
        lessons = Main.current_lessons_of_student(email).map do |key|
            kind = lernapp_lesson_kind(key)
            [(@@lessons[:lesson_keys][key] || {})[:pretty_fach], kind == 'LK', kind == 'GK']
        end
        grade = LernAppTargets.grade((@@user_info[email] || {})[:klasse])
        {:grade => grade, :course => grade.to_i >= 11 ? LernAppTargets.course_kind(subject, lessons) : nil}
    end

    # the same for the student view of an assignment: what all it reaches
    # have in common
    def lernapp_assignment_level(x, subject)
        return {:grade => nil, :course => nil} if x.nil?
        all = lernapp_reached(x).map { |email| lernapp_student_level(email, subject) }.uniq
        [:grade, :course].to_h { |k| v = all.map { |h| h[k] }.uniq; [k, v.size == 1 ? v.first : nil] }
    end

    # the Kursbuch of a course the teacher teaches: the apps switched on for
    # it and the homework set with them (preview/lessons.js), or nil
    def lernapp_course_book(key)
        return nil unless teacher_logged_in? && lernapp_allowed_targets[:courses].include?(key)
        klassen = (@@lessons[:lesson_keys][key] || {})[:klassen] || []
        mine = lernapp_assignments_mine.select do |x|
            x[:lesson_key] == key || (x[:kind] == 'class' && klassen == [x[:klasse]])
        end
        ids = mine.map { |x| x[:app_id] }.uniq
        catalog = lernapps_catalog
        students = lernapp_target_choices[:students].select { |s| (@@schueler_for_lesson[key] || []).include?(s[:email]) }
        {
            :role => 'teacher', :lesson_key => key,
            :catalog => catalog.select { |a| ids.include?(a[:id]) }, :available => !catalog.empty?,
            :assignments => mine,
            :targets => {:courses => [lernapp_course_choice(key)], :students => students},
        }
    rescue StandardError => e
        debug "lernapp_course_book: #{e}"
        nil
    end

    # apps switched on and off: for a course as a whole, without
    # a date. Students find the app under »Lern-Apps«, the Kursbuch has its
    # button. An undated assignment to the group is just that.
    post '/api/lernapp_switch' do
        require_teacher!
        data = parse_request_data(:required_keys => [:app_id, :courses], :types => {:courses => Array},
                                  :max_body_length => 16 * 1024, :max_value_lengths => {:app_id => 100})
        a = require_lernapp_to_assign!(data[:app_id])
        allowed = lernapp_allowed_targets
        assert(data[:courses].all? { |k| allowed[:courses].include?(k) }, 'not your course')
        on = lernapp_assignments_mine.select { |x| x[:app_id] == a[:id] && x[:kind] == 'course' && LernAppTargets.switch?(x) }
        (data[:courses].uniq - on.map { |x| x[:lesson_key] }).each do |k|
            f, error = lernapp_assignment_fields({:kind => 'course', :lesson_key => k, :due => '', :note => '', :start_page => false}, a[:id])
            assert(error.nil?, 'not possible')
            lernapp_create_assignment(a[:id], f)
        end
        on.each { |x| lernapp_delete_assignment(x[:id]) unless data[:courses].include?(x[:lesson_key]) }
        respond(:ok => true, :assignments => lernapp_assignments_mine)
    end

    # the Kursbuch moves lessons: what was set in them moves along. In a
    # removed lesson it loses only its place there, not its date
    def lernapp_shift_lessons(key, offset, shift)
        neo4j_query(<<~END_OF_QUERY, :key => key, :offset => offset, :shift => shift)
            MATCH (x:LernAppAssignment {lesson_key: $key})
            WHERE x.lesson_offset >= $offset
            SET x.lesson_offset = x.lesson_offset + $shift;
        END_OF_QUERY
    end

    def lernapp_forget_lesson(key, offset)
        neo4j_query(<<~END_OF_QUERY, :key => key, :offset => offset)
            MATCH (x:LernAppAssignment {lesson_key: $key, lesson_offset: $offset})
            REMOVE x.lesson_offset;
        END_OF_QUERY
    end
end
