require_relative 'test_helper'

# The typing trainer's rules (typing_rules.rb): when the next keys open, what the
# summary says about days, streaks and keys.
class TypingTest < Minitest::Test
    def setup
        skip 'needs the test stack (./test.sh unit)' unless in_test_stack?
        require_app 'typing_rules'
    end

    def round(level, chars: 80, ms: 60_000, first_ok: 80, days_ago: 0, errors: {}, times: {})
        ts = (Date.today - days_ago).to_time.to_i + 12 * 3600
        { :ts => ts, :date => (Date.today - days_ago).strftime('%Y-%m-%d'), :level => level, :mode => 'drill',
          :chars => chars, :ms => ms, :first_ok => first_ok, :errors => errors, :times => times }
    end

    def test_three_good_rounds_in_a_row_open_the_next_keys
        target = TypingRules.target(2)
        fast = (80 * 60_000.0 / target).floor - 100
        good = round(2, ms: fast)
        slow = round(2, ms: fast * 3)
        sloppy = round(2, ms: fast, first_ok: 60)
        assert TypingRules.level_up?([good, good, good], 2)
        refute TypingRules.level_up?([good, good], 2)
        # newest first: the latest three count
        refute TypingRules.level_up?([good, slow, good, good], 2)
        refute TypingRules.level_up?([good, good, sloppy], 2)
        # rounds on another level don't count
        refute TypingRules.level_up?([good, good, round(1, ms: fast)], 2)
        # rounds from before the level was set (by a teacher) don't count
        assert TypingRules.level_up?([good, good, good], 2, good[:ts])
        refute TypingRules.level_up?([good, good, good], 2, good[:ts] + 1)
        # no keys after the last
        refute TypingRules.level_up?([round(TypingRules::LEVELS.size, ms: 1000)] * 3, TypingRules::LEVELS.size)
    end

    def test_summary_days_streak_keys
        rounds = [
            round(3, ms: 60_000, first_ok: 76, errors: { 'k' => 3 }, times: { 'k' => [3000, 10], 'f' => [2000, 10] }),
            round(3, ms: 60_000, first_ok: 80, days_ago: 1),
            round(3, ms: 120_000, first_ok: 72, days_ago: 3),
        ]
        s = TypingRules.summary(rounds, 3)
        assert_equal 2, s[:streak]
        assert_equal 1.0, s[:today_minutes]
        assert_equal 80, s[:best_apm]
        assert_equal %w(today yesterday three), s[:days].map { |d| { 0 => 'today', 1 => 'yesterday', 3 => 'three' }[(Date.today - Date.parse(d[:date])).to_i] }
        assert_in_delta 3.0 / 13, s[:keys]['k'][:error_rate], 0.001
        assert_equal 300, s[:keys]['k'][:ms]
        assert_equal 0, s[:keys]['f'][:error_rate]
        # no practice yesterday or today: no streak
        assert_equal 0, TypingRules.summary([round(3, days_ago: 2)], 3)[:streak]
    end

    def test_the_number_row_needs_no_more_speed_than_step_18
        assert_equal TypingRules.target(18), TypingRules.target(22)
        assert TypingRules.target(18) <= 90
        assert TypingRules.target(1) < TypingRules.target(10)
    end

    def test_milestones_on_the_last_step_with_few_mistakes
        last = TypingRules::LEVELS.size
        fast = round(last, ms: 80 * 60_000 / 110)          # 110 per minute
        sloppy = round(last, ms: 80 * 60_000 / 160, first_ok: 60)
        earlier = round(last - 1, ms: 80 * 60_000 / 160)
        assert_equal [80, 100], TypingRules.milestones([fast, sloppy, earlier])
        assert_equal [], TypingRules.milestones([sloppy, earlier])
        refute TypingRules.level_up?([fast] * 3, last)
    end
end
