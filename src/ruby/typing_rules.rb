# The typing trainer's rules (include/typing.rb, typing_trainer.js), apart
# from the web part so that unit tests need no Sinatra: the order of the keys,
# when the next keys open, what the summary of the rounds says.
require 'date'
require 'json'

module TypingRules
    # the keys in the order they open: the home row first, then pairs that
    # give many German words; '⇧' is the shift key (capitals)
    LEVELS = [
        %w(f j), %w(d k), %w(s l), %w(a ö),
        %w(e i), %w(r n), %w(t h), %w(u g),
        %w(o c), %w(m w), %w(z b), %w(p v),
        %w(ü ä), %w(ß y), %w(x q),
        %w(⇧), %w(, .), %w(- ? !),
    ].freeze
    GOOD_ROUNDS = 3
    GOOD_ACCURACY = 0.93

    # characters per minute a round needs to count as good on a level
    def self.target(level)
        [40 + 4 * (level - 1), 120].min
    end

    # a round's numbers from the database: {:ts, :date, :level, :mode,
    # :chars, :ms, :first_ok, :errors => {key => n}, :times => {key => [ms, n]}}
    def self.round(r)
        {
            :ts => r[:ts].to_i, :date => Time.at(r[:ts].to_i).strftime('%Y-%m-%d'),
            :level => r[:level].to_i, :mode => r[:mode].to_s,
            :chars => r[:chars].to_i, :ms => r[:ms].to_i, :first_ok => r[:first_ok].to_i,
            :errors => (JSON.parse(r[:errors] || '{}') rescue {}),
            :times => (JSON.parse(r[:times] || '{}') rescue {}),
        }
    end

    def self.apm(round)
        round[:ms] > 0 ? (round[:chars] * 60_000.0 / round[:ms]) : 0
    end

    def self.accuracy(round)
        round[:chars] > 0 ? round[:first_ok].to_f / round[:chars] : 0
    end

    # a good round on a level: few mistakes and fast enough
    def self.good?(round, level)
        round[:level] == level && accuracy(round) >= GOOD_ACCURACY && apm(round) >= target(level)
    end

    # the next pair opens after GOOD_ROUNDS good rounds in a row on the
    # current level since it was set (rounds newest first; since: unix time)
    def self.level_up?(rounds, level, since = 0)
        return false if level >= LEVELS.size
        on_level = rounds.select { |r| r[:level] == level && r[:ts] >= since }.first(GOOD_ROUNDS)
        on_level.size == GOOD_ROUNDS && on_level.all? { |r| good?(r, level) }
    end

    # everything the page and the teacher's view need, from the rounds
    # (newest first): per key the error rate and time, per day the practice
    def self.summary(rounds, level, today = Date.today, since = 0)
        keys = {}
        rounds.first(40).each do |r|
            r[:times].each_pair do |k, (ms, n)|
                e = (keys[k] ||= { :n => 0, :ms => 0, :errors => 0 })
                e[:n] += n.to_i
                e[:ms] += ms.to_i
            end
            r[:errors].each_pair do |k, n|
                (keys[k] ||= { :n => 0, :ms => 0, :errors => 0 })[:errors] += n.to_i
            end
        end
        key_stats = keys.to_h do |k, e|
            typed = [e[:n], 1].max
            [k, { :n => e[:n], :error_rate => (e[:errors].to_f / (typed + e[:errors])).round(3), :ms => (e[:ms].to_f / typed).round }]
        end
        days = {}
        rounds.each do |r|
            d = (days[r[:date]] ||= { :date => r[:date], :rounds => 0, :ms => 0, :chars => 0, :first_ok => 0 })
            d[:rounds] += 1
            d[:ms] += r[:ms]
            d[:chars] += r[:chars]
            d[:first_ok] += r[:first_ok]
        end
        day_list = days.values.sort_by { |d| d[:date] }.reverse.map do |d|
            d.merge(:minutes => (d[:ms] / 60_000.0).round(1),
                    :apm => d[:ms] > 0 ? (d[:chars] * 60_000.0 / d[:ms]).round : 0,
                    :accuracy => d[:chars] > 0 ? (d[:first_ok].to_f / d[:chars]).round(3) : 0)
        end
        # days in a row with practice, up to today (or yesterday)
        streak = 0
        day = today
        day -= 1 unless days.include?(day.strftime('%Y-%m-%d'))
        while days.include?(day.strftime('%Y-%m-%d'))
            streak += 1
            day -= 1
        end
        on_level = rounds.select { |r| r[:level] == level && r[:ts] >= since }
        good_in_a_row = on_level.take_while { |r| good?(r, level) }.size
        {
            :level => level,
            :target => target(level),
            :good_in_a_row => [good_in_a_row, GOOD_ROUNDS].min,
            :best_apm => rounds.map { |r| apm(r) }.max.to_i,
            :rounds => rounds.size,
            :today_minutes => ((days[today.strftime('%Y-%m-%d')] || { :ms => 0 })[:ms] / 60_000.0).round(1),
            :streak => streak,
            :keys => key_stats,
            :days => day_list,
        }
    end
end
