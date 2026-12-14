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
end
