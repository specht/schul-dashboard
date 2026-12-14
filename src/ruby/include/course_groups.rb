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

    def self.course_group_lessons(lessons)
        lessons[:lesson_keys].to_h { |key, info| [key, {:fach => info[:fach].to_s, :klassen => info[:klassen] || []}] }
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
        imported = !$neo4j.neo4j_query("MATCH (i:CourseGroupImport {source: $s}) RETURN i.at AS at;", :s => COURSE_GROUP_IMPORT).empty?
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
        groups = $neo4j.neo4j_query(<<~END_OF_QUERY).to_h { |row| [row['key'], row['emails']] }
            MATCH (g:CourseGroup)
            OPTIONAL MATCH (u:User)-[:IN_GROUP]->(g)
            RETURN g.key AS key, collect(u.email) AS emails;
        END_OF_QUERY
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
end
