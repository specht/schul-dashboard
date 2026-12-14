require_relative 'test_helper'
require 'set'
require_app 'course_groups'

# Group courses (Religion, languages, Wahlfächer, mixed classes): their
# students are kept in the database (include/course_groups.rb). When Untis
# names a course differently (other classes, a course split in two), its
# students go to the course that follows it – before, the old list in
# kurswahl/wahlpflicht.yaml was skipped silently (Pol, WF Biol, WF La).
class CourseGroupsTest < Minitest::Test
    LESSONS = {
        'WF Frz_9a~9b' => {:fach => 'WF Frz', :klassen => %w(9a 9b)},
        'WF Frz_9c~9l' => {:fach => 'WF Frz', :klassen => %w(9c 9l)},
        'WF Biol_9l~9w' => {:fach => 'WF Biol', :klassen => %w(9l 9w)},
        'WF La_9w' => {:fach => 'WF La', :klassen => %w(9w)},
        'Pol_10a~10b~10c~10e' => {:fach => 'Pol', :klassen => %w(10a 10b 10c 10e)},
        'pol_11~12' => {:fach => 'pol', :klassen => %w(11 12)},
        'Ma_9a' => {:fach => 'Ma', :klassen => %w(9a)},
    }
    KLASSE = {
        'a@x' => '9a', 'b@x' => '9b', 'c@x' => '9c', 'l@x' => '9l', 'w@x' => '9w', 'p@x' => '10c',
    }

    def test_a_course_that_still_exists_keeps_its_name
        assert_equal ['WF Frz_9a~9b'], CourseGroups.successors('WF Frz_9a~9b', LESSONS)
    end

    def test_a_name_without_classes_finds_its_course
        assert_equal ['Pol_10a~10b~10c~10e'], CourseGroups.successors('Pol', LESSONS)
        assert_equal ['WF Biol_9l~9w'], CourseGroups.successors('WF Biol', LESSONS)
        assert_equal ['WF La_9w'], CourseGroups.successors('WF La', LESSONS)
    end

    def test_other_classes_still_the_same_course
        assert_equal ['WF Biol_9l~9w'], CourseGroups.successors('WF Biol_9l~9o', LESSONS)
    end

    def test_a_split_course_gives_its_students_to_the_part_with_their_class
        assert_equal ['WF Frz_9a~9b', 'WF Frz_9c~9l'], CourseGroups.successors('WF Frz_9a~9b~9c~9l', LESSONS)
        result = CourseGroups.distribute('WF Frz_9a~9b~9c~9l', %w(a@x b@x c@x l@x w@x), LESSONS, KLASSE)
        assert_equal Set.new(%w(a@x b@x)), result['WF Frz_9a~9b']
        assert_equal Set.new(%w(c@x l@x)), result['WF Frz_9c~9l']
        # in none of the parts' classes: in none
        refute result.values.any? { |s| s.include?('w@x') }
    end

    def test_one_successor_takes_everyone
        assert_equal({'Pol_10a~10b~10c~10e' => Set.new(%w(p@x a@x))}, CourseGroups.distribute('Pol', %w(p@x a@x), LESSONS, KLASSE))
    end

    def test_upper_school_and_other_subjects_are_never_successors
        # »pol« of 11/12 is another course (Kurswahl), »Ma« another subject
        assert_equal [], CourseGroups.successors('pol', LESSONS)
        assert_equal [], CourseGroups.successors('WF Spa', LESSONS)
        assert_equal({}, CourseGroups.distribute('WF Spa', %w(a@x), LESSONS, KLASSE))
    end

    def test_subject_and_classes_of_a_key
        assert_equal 'WF Frz', CourseGroups.fach_of('WF Frz_9a~9b')
        assert_equal %w(9a 9b), CourseGroups.klassen_of('WF Frz_9a~9b')
        assert_equal [], CourseGroups.klassen_of('Pol')
    end
end
