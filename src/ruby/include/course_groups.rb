# Group courses in the database (plan: review/2026-12/course-groups.md):
# Religion, languages, Wahlfächer, courses across classes – lessons whose
# students are not simply everyone in their classes.
#
#   (:CourseGroup {key, fach, klassen, source, imported_from, created_at})
#   (:User)-[:IN_GROUP]->(:CourseGroup)
#   (:CourseGroupImport {source, at})   the file was read into the database
#
# - Until now the lists were kept by hand in kurswahl/wahlpflicht.yaml (data
#   repository). The first data load with this code reads the file once into
#   the database (CourseGroups.distribute finds the current course for an
#   outdated name); afterwards the file is no longer read.
# - At every data load the groups are the students of their courses. A group
#   whose course Untis now names differently goes to the course that follows
#   it (same rule) and is listed for the admins (»bitte prüfen«) – nothing is
#   dropped silently any more.
# - The web service and the bots load the data at the same time: the import
#   only MERGEs (constraints CourseGroup/key, CourseGroupImport/source), so
#   running it twice gives the same result.
class Main < Sinatra::Base
    WAHLPFLICHT_YAML = '/data/kurswahl/wahlpflicht.yaml'
    COURSE_GROUP_IMPORT = 'wahlpflicht.yaml'

    # the lessons taught now or later (CourseGroups.live_lesson_keys): a list
    # made for one only in an earlier timetable goes to the ones after it
    def self.course_group_lessons(lessons)
        live = CourseGroups.live_lesson_keys(lessons[:timetables] || {}, Date.today.to_s)
        lessons[:lesson_keys].select { |key, _| live.include?(key) }.to_h { |key, info| [key, {:fach => info[:fach].to_s, :klassen => info[:klassen] || []}] }
    end

    # the students of the group courses: {lesson key => Set of emails}.
    # Before the import (the first start with this code) from the file, the
    # same way the import will store them; the web service then writes them
    # into the database (import_course_groups, after the users exist).
    def self.course_group_members(parser, lesson_key_tr, user_info, schueler_for_klasse)
        lessons = course_group_lessons(@@lessons)
        klasse_of = user_info.to_h { |email, info| [email, info[:klasse]] }
        @@course_groups_from_file = nil
        @@course_groups_moved = {}
        @@course_group_list_names = {}
        imported = !$neo4j.neo4j_query("MATCH (i:CourseGroupImport {source: $s}) RETURN i.at AS at;", :s => COURSE_GROUP_IMPORT).empty?
        # at runtime (rebuild_group_memberships) the import is long done
        raise 'course groups: not imported yet' if !imported && parser.nil?
        unless imported
            from_file = {}
            if File.exist?(WAHLPFLICHT_YAML)
                raw = parser.parse_wahlpflichtkurswahl(user_info, @@lessons, lesson_key_tr, schueler_for_klasse, keep_unknown: true)
                raw.each_pair do |old_key, emails|
                    parts = CourseGroups.distribute(old_key, emails.to_a, lessons, klasse_of)
                    if parts.empty?
                        debug "Course groups: #{old_key} (#{emails.size}) has no course in the timetable"
                    elsif parts.keys != [old_key]
                        debug "Course groups: #{old_key} (#{emails.size}) goes to #{parts.map { |k, m| "#{k} (#{m.size})" }.join(', ')}"
                    end
                    parts.each_pair { |k, m| (from_file[k] ||= {:members => Set.new, :from => old_key})[:members].merge(m) }
                end
            end
            @@course_groups_from_file = from_file
            return from_file.transform_values { |g| g[:members] }
        end
        rows = $neo4j.neo4j_query(<<~END_OF_QUERY).to_a
            MATCH (g:CourseGroup)
            OPTIONAL MATCH (u:User)-[:IN_GROUP]->(g)
            RETURN g.key AS key, g.list_email AS list_email, collect(u.email) AS emails;
        END_OF_QUERY
        groups = rows.to_h { |row| [row['key'], row['emails']] }
        # the mailing list names stored with the groups (CourseGroups.list_names)
        @@course_group_list_names = rows.select { |row| row['list_email'] }.to_h { |row| [row['key'], row['list_email']] }
        members = {}
        groups.each_pair do |key, emails|
            emails = emails.select { |email| user_info.include?(email) }
            if lessons.include?(key)
                (members[key] ||= Set.new).merge(emails)
                next
            end
            parts = CourseGroups.distribute(key, emails, lessons, klasse_of)
            # a group of its own for the new course wins
            parts.reject! { |k, _| groups.include?(k) }
            debug "Course groups: #{key} is no longer in the timetable, its students go to #{parts.keys.join(', ')}" unless parts.empty?
            debug "Course groups: #{key} is no longer in the timetable and has no successor" if parts.empty?
            @@course_groups_moved[key] = parts.keys
            parts.each_pair { |k, m| (members[k] ||= Set.new).merge(m) }
        end
        members
    end

    # After a group changed: the groups from the database, the memberships
    # anew (apply_group_memberships, main.rb). The web service then writes
    # the mailing lists and asks the timetable bot to do the same and write
    # the students' timetables again (trigger_course_groups_reload).
    def self.rebuild_group_memberships
        members = course_group_members(nil, nil, @@user_info.reject { |_, info| info[:teacher] }, @@schueler_for_klasse)
        apply_group_memberships(members)
    end

    # The mailing list names of the group courses stored with them once, so
    # they never change (CourseGroups.list_names): in the web service after
    # every data load and after a teacher saved a list.
    def self.store_course_group_list_names
        names = @@wahlpflicht_lesson_ids.to_h { |key| [key, (@@lessons[:lesson_keys][key] || {})[:list_email]] }.compact
        return if names.empty?
        $neo4j.neo4j_query(<<~END_OF_QUERY, :names => names.map { |k, v| {'key' => k, 'name' => v} })
            UNWIND $names AS n
            MATCH (g:CourseGroup {key: n.key})
            WHERE g.list_email IS NULL
            SET g.list_email = n.name;
        END_OF_QUERY
        @@course_group_list_names = (@@course_group_list_names || {}).merge(names) { |_, old, _| old }
    end

    # Once, in the web service after the users exist: the lists read from
    # the file go into the database; from then on the file is not read.
    # MERGE only: another service doing the same at the same time is fine.
    def self.import_course_groups
        from_file = @@course_groups_from_file rescue nil
        return if from_file.nil?
        lessons = course_group_lessons(@@lessons)
        from_file.each_pair do |key, group|
            $neo4j.neo4j_query(<<~END_OF_QUERY, :key => key, :fach => lessons[key][:fach], :klassen => lessons[key][:klassen], :from => group[:from], :ts => Time.now.to_i, :emails => group[:members].to_a)
                MERGE (g:CourseGroup {key: $key})
                ON CREATE SET g.fach = $fach, g.klassen = $klassen, g.source = 'wahlpflicht.yaml',
                              g.imported_from = $from, g.created_at = $ts
                WITH g
                UNWIND $emails AS email
                MATCH (u:User {email: email})
                MERGE (u)-[:IN_GROUP]->(g);
            END_OF_QUERY
        end
        $neo4j.neo4j_query("MERGE (i:CourseGroupImport {source: $s}) ON CREATE SET i.at = $ts;", :s => COURSE_GROUP_IMPORT, :ts => Time.now.to_i)
        debug "Course groups: #{from_file.size} groups read from #{COURSE_GROUP_IMPORT} into the database"
        @@course_groups_from_file = nil
    end

    # Religion and Ethik: the students choose, the class has them in parallel
    COURSE_GROUP_SUBJECTS = %w(evr katr eth)

    # May the person logged in set this course's students? Its teachers and
    # admins, for courses outside 11/12 (Kurswahl) that are group courses
    # already, span several classes, or are Religion or Ethik.
    def course_group_editable?(lesson_key)
        info = @@lessons[:lesson_keys][lesson_key]
        return false unless info && teacher_logged_in?
        klassen = info[:klassen] || []
        return false if klassen.empty? || !(klassen & CourseGroups::UPPER_SCHOOL).empty?
        return false unless admin_logged_in? || (info[:lehrer] || []).include?(@session_user[:shorthand])
        (@@wahlpflicht_lesson_ids || []).include?(lesson_key) || klassen.size > 1 ||
            COURSE_GROUP_SUBJECTS.include?(DesignTokens.subject_key(info[:fach]))
    end

    def course_group_candidates(lesson_key)
        klassen = @@lessons[:lesson_keys][lesson_key][:klassen] || []
        klassen.flat_map { |k| (@@schueler_for_klasse[k] || []).map { |email| [email, k] } }
    end

    # the timetable bot: the memberships anew, then every timetable
    def trigger_course_groups_reload
        Thread.new do
            begin
                Net::HTTP.new('timetable', 8080).request(Net::HTTP::Get.new('/api/reload_course_groups'))
            rescue StandardError => e
                debug "Course groups: timetable bot not reached (#{e.class})"
            end
        end
    end

    # the course's students as the dialog on the lesson page shows them
    post '/api/course_group' do
        require_teacher!
        data = parse_request_data(:required_keys => [:lesson_key], :max_body_length => 1024)
        key = data[:lesson_key]
        assert(course_group_editable?(key))
        group = neo4j_query("MATCH (g:CourseGroup {key: $key}) RETURN g;", :key => key).map { |x| x['g'] }.first
        members = Set.new(@@schueler_for_lesson[key] || [])
        students = course_group_candidates(key).map do |email, klasse|
            {:email => email, :name => (@@user_info[email] || {})[:display_name], :klasse => tr_klasse(klasse), :member => members.include?(email)}
        end
        by = group && group[:updated_by] ? (@@user_info[group[:updated_by]] || {})[:display_name] : nil
        respond(:defined => !group.nil?, :klassen => (@@lessons[:lesson_keys][key][:klassen] || []).map { |k| tr_klasse(k) },
                :students => students, :updated_by => by,
                :updated_at => group && group[:updated_at] ? Time.at(group[:updated_at]).strftime('%d.%m.%Y') : nil)
    end

    # the course's students as set by its teacher (or an admin): stored, in
    # effect at once here, then in the mailing lists and the timetables
    post '/api/save_course_group' do
        require_teacher!
        data = parse_request_data(:required_keys => [:lesson_key, :emails], :types => {:emails => Array}, :max_body_length => 64 * 1024)
        key = data[:lesson_key]
        assert(course_group_editable?(key))
        allowed = Set.new(course_group_candidates(key).map(&:first))
        emails = data[:emails].map(&:to_s).uniq
        assert(emails.all? { |email| allowed.include?(email) })
        info = @@lessons[:lesson_keys][key]
        transaction do
            neo4j_query(<<~END_OF_QUERY, :key => key, :fach => info[:fach].to_s, :klassen => info[:klassen] || [], :ts => Time.now.to_i, :by => @session_user[:email])
                MERGE (g:CourseGroup {key: $key})
                ON CREATE SET g.fach = $fach, g.klassen = $klassen, g.source = 'dashboard', g.created_at = $ts
                SET g.updated_at = $ts, g.updated_by = $by;
            END_OF_QUERY
            neo4j_query(<<~END_OF_QUERY, :key => key, :emails => emails)
                MATCH (u:User)-[r:IN_GROUP]->(:CourseGroup {key: $key})
                WHERE NOT u.email IN $emails
                DELETE r;
            END_OF_QUERY
            neo4j_query(<<~END_OF_QUERY, :key => key, :emails => emails)
                MATCH (g:CourseGroup {key: $key})
                UNWIND $emails AS email
                MATCH (u:User {email: email})
                MERGE (u)-[:IN_GROUP]->(g);
            END_OF_QUERY
        end
        Main.rebuild_group_memberships
        Main.store_course_group_list_names
        Main.update_mailing_lists
        trigger_course_groups_reload
        respond(:ok => true, :count => emails.size)
    end
end
