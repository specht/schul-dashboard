require_relative 'test_helper'
require_app 'lernapp_rules'

# »Nutzung« of a Lern-App (lernapp_rules.rb, LernAppUsage): from who opened
# it in a week, the numbers that stay – all, per grade, per start, per
# assignment; shown only from five on.
class LernAppUsageTest < Minitest::Test
    USERS = {
        'a@s' => {:klasse => '7a', :klassenstufe => 7},
        'b@s' => {:klasse => '7a', :klassenstufe => 7},
        'c@s' => {:klasse => '8b', :klassenstufe => 8},
        'd@s' => {},
    }.freeze
    LESSONS = {'c@s' => ['Ma-8b'], 'd@s' => ['Ma-8b']}.freeze
    ASSIGNMENTS = [
        {:id => 'x7a', :kind => 'class', :klasse => '7a'},
        {:id => 'xkurs', :kind => 'course', :lesson_key => 'Ma-8b'},
        {:id => 'xeinzeln', :kind => 'students', :emails => ['a@s', 'd@s']},
    ].freeze

    def count(rows, start_ids = %w(kleines quadrate))
        LernAppUsage.count(rows, :user_info => USERS, :lessons_for_user => LESSONS, :assignments => ASSIGNMENTS, :start_ids => start_ids)
    end

    def test_counts_per_grade_start_and_assignment
        c = count([
            {:email => 'a@s', :starts => %w(kleines quadrate)},
            {:email => 'b@s', :starts => %w(kleines)},
            {:email => 'c@s', :starts => []},
            {:email => 'd@s', :starts => %w(unbekannt)},
        ])
        assert_equal 4, c[:n]
        # without a grade (d@s) only in the total
        assert_equal({'7' => 2, '8' => 1}, c[:klassen])
        # undeclared starts don't count
        assert_equal({'kleines' => 2, 'quadrate' => 1}, c[:starts])
        assert_equal({'x7a' => 2, 'xkurs' => 2, 'xeinzeln' => 2}, c[:zuweisungen])
        # a student counts once per week, also with a start twice
        assert_equal({'kleines' => 1}, count([{:email => 'a@s', :starts => %w(kleines kleines)}])[:starts])
    end

    def test_add_and_store
        a = count([{:email => 'a@s', :starts => %w(kleines)}])
        b = count([{:email => 'b@s', :starts => %w(kleines)}, {:email => 'c@s', :starts => %w(quadrate)}])
        sum = LernAppUsage.add(a, b)
        assert_equal 3, sum[:n]
        assert_equal({'7' => 2, '8' => 1}, sum[:klassen])
        assert_equal({'kleines' => 2, 'quadrate' => 1}, sum[:starts])
        node = LernAppUsage.to_node(sum)
        assert_kind_of String, node[:klassen]
        assert_equal sum, LernAppUsage.from_node(node)
        # a week stored before grades and starts were counted: only n
        assert_equal({:n => 12, :klassen => {}, :starts => {}, :zuweisungen => {}}, LernAppUsage.from_node({:n => 12}))
        assert_equal 3, LernAppUsage.add({}, sum)[:n]
    end

    def test_shown_from_five_on
        assert_equal({:n => nil, :wenige => false}, LernAppUsage.shown(0))
        assert_equal({:n => nil, :wenige => true}, LernAppUsage.shown(1))
        assert_equal({:n => nil, :wenige => true}, LernAppUsage.shown(4))
        assert_equal({:n => 5, :wenige => false}, LernAppUsage.shown(5))
        assert_equal({:n => nil, :wenige => false}, LernAppUsage.shown(nil))
    end
end
