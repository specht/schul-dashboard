require 'set'

# Group courses: lessons whose students are not simply everyone in their
# classes (Religion, languages, Wahlfächer, courses across classes). Their
# students are kept in the database (include/course_groups.rb, plan in
# review/2026-12/course-groups.md); this part finds the course a stored list
# belongs to when Untis names it differently than when the list was made.
#
# lessons: {lesson key => {:fach, :klassen}} (the timetable's lesson keys)
module CourseGroups
    UPPER_SCHOOL = %w(11 12)

    def self.fach_of(key)
        key.to_s.split('_', 2).first.to_s
    end

    def self.klassen_of(key)
        rest = key.to_s.split('_', 2)[1]
        rest ? rest.split('~') : []
    end

    # The current lessons a list made for key belongs to: the lesson itself
    # while it exists; else the lessons of the same subject (outside 11/12,
    # whose courses come from the Kurswahl) with a class in common – any
    # class if the key names none (»Pol«, »WF Biol«).
    def self.successors(key, lessons)
        return [key] if lessons.include?(key)
        fach = fach_of(key)
        klassen = klassen_of(key)
        lessons.select do |_, lesson|
            lesson[:fach] == fach && (lesson[:klassen] & UPPER_SCHOOL).empty? &&
                (klassen.empty? || !(lesson[:klassen] & klassen).empty?)
        end.keys.sort
    end

    # The students of a list made for key, per current lesson: all of them
    # if there is one successor; a split course gives each student to the
    # part that has their class (klasse_of: email => class).
    def self.distribute(key, emails, lessons, klasse_of)
        keys = successors(key, lessons)
        return {} if keys.empty?
        return {keys.first => Set.new(emails)} if keys.size == 1
        result = {}
        emails.each do |email|
            keys.each do |k|
                next unless lessons[k][:klassen].include?(klasse_of[email])
                (result[k] ||= Set.new) << email
            end
        end
        result
    end

    # The lessons taught now or later: those of the current timetable and of
    # the ones after it (timetables: {start date => {lesson key => …}}). A
    # lesson only in an earlier timetable of the year is no longer taught –
    # a list made for it goes to the lessons that follow it (reported: the
    # list of »WF Frz 9a/9b/9c/9l« stayed on it after the course was split).
    def self.live_lesson_keys(timetables, today)
        starts = timetables.keys.sort
        current = starts.select { |d| d <= today }.last || starts.first
        keys = Set.new
        starts.each { |d| keys.merge(timetables[d].keys) if current.nil? || d >= current }
        keys
    end

    def self.list_prefix(key)
        'kurs-' + key.to_s.downcase.split('_').first.to_s.gsub('~', '-').gsub('_', '-').gsub(' ', '-')
    end

    # The courses' mailing list names (without the domain): the courses of
    # 11/12 numbered per subject in their order, as always; a group course
    # keeps the name stored with it (stored: {key => name}, also of groups
    # no longer taught – their names are never given to another course);
    # one without gets the next number nobody has (in key order, so every
    # service gives the same). Returns {key => name}.
    def self.list_names(kurse, groups, stored)
        names = {}
        used = Set.new(stored.values)
        count = Hash.new(0)
        kurse.each do |key|
            prefix = list_prefix(key)
            count[prefix] += 1
            names[key] = "#{prefix}-#{count[prefix]}"
            used << names[key]
        end
        groups.each do |key|
            next unless stored[key] && !names.values.include?(stored[key])
            names[key] = stored[key]
        end
        groups.reject { |key| names.include?(key) }.sort.each do |key|
            prefix = list_prefix(key)
            n = 1
            n += 1 while used.include?("#{prefix}-#{n}")
            names[key] = "#{prefix}-#{n}"
            used << names[key]
        end
        names
    end
end
