# The typing trainer's rules (include/typing.rb, typing_trainer.js), apart
# from the web part so that unit tests need no Sinatra: the order of the keys,
# when the next keys open, what the summary of the rounds says.
require 'date'
require 'json'

module TypingRules
    # the keys in the order they open (the curriculum): the home row first,
    # then the most frequent letters, so that real words come early – capitals
    # after h (German nouns), full stop and comma after u g (sentences), then
    # the rarer letters; '⇧' is the shift key
    LEVELS = [
        %w(f j), %w(d k), %w(s l), %w(a ö),
        %w(e i), %w(r n), %w(t h), %w(⇧),
        %w(u g), %w(. ,), %w(o c), %w(m w),
        %w(z b), %w(p v), %w(ü ä), %w(ß y),
        %w(x q), %w(- ? !),
        # digits and the signs school texts need: dates, pages, direct
        # speech, English apostrophes, brackets
        %w(1 2 3 4 5), %w(6 7 8 9 0), %w(: ; "), %w(' ( ) /),
    ].freeze
    # the way through the keys in stages: [name, first level, last level]
    STAGES = [
        ['Grundreihe', 1, 4],
        ['Erste Wörter', 5, 8],
        ['Sätze', 9, 12],
        ['Weitere Buchstaben', 13, 16],
        ['Seltene Zeichen', 17, 18],
        ['Zahlen und Zeichen', 19, 22],
    ].freeze
    # after the last key: writing fluently – milestones of speed instead of
    # new keys (a round counts with few mistakes only)
    FLUENT_STAGE = 'Flüssig schreiben'
    MILESTONES = [80, 100, 125, 150].freeze
    GOOD_ROUNDS = 3
    GOOD_ACCURACY = 0.93

    # the kinds of rounds: the curriculum's rounds open the next keys; besides
    # them a typing test (always mixed words, the same length – comparable over
    # the year), dictation and games. All of them count as practice time; the
    # speed (best, of late, milestones) only from rounds where the text is
    # seen and typed straight on (curriculum, test, the race against the
    # ghost) – not from dictation (listening takes time) or the key hunt and
    # the falling words (looking for keys and words)
    PRACTICE_MODES = %w(intro practice syllables words text para review drill).freeze
    TEST_MODE = 'test'
    GAME_MODES = %w(g_keys g_rain g_race).freeze
    DICTATION_MODE = 'dictation'
    MODES = (PRACTICE_MODES + [TEST_MODE, DICTATION_MODE] + GAME_MODES).freeze
    MEASURED_MODES = (PRACTICE_MODES + [TEST_MODE, 'g_race']).freeze
    TEST_MS = 180_000

    def self.practice?(round)
        PRACTICE_MODES.include?(round[:mode])
    end

    def self.measured?(round)
        MEASURED_MODES.include?(round[:mode])
    end

    # characters per minute a round needs to count as good on a level: low
    # and rising slowly – accuracy comes first, speed follows (a slow but
    # steady typist moves on)
    def self.target(level)
        # the number row is slow for everyone: no more than at step 18
        [25 + 3 * ([level, 18].min - 1), 90].min
    end

    # the milestones reached: a round on the last step, few mistakes, that fast
    def self.milestones(rounds)
        MILESTONES.select do |m|
            rounds.any? { |r| measured?(r) && r[:level] == LEVELS.size && accuracy(r) >= GOOD_ACCURACY && apm(r) >= m }
        end
    end

    # a round's numbers from the database: {:ts, :date, :level, :mode,
    # :chars, :ms, :active_ms, :first_ok, :errors => {key => n}, :times => {key => [ms, n]}}
    # ms: the typing time (pauses count up to 3 s – for the speed); active_ms:
    # the time at the trainer since the round before (reading, thinking, the
    # result – breaks over 90 s left out; for the practice time). Older rounds
    # have no active_ms: their typing time stands in.
    def self.round(r)
        ms = r[:ms].to_i
        active = r[:active_ms].to_i
        {
            :ts => r[:ts].to_i, :date => Time.at(r[:ts].to_i).strftime('%Y-%m-%d'),
            :level => r[:level].to_i, :mode => r[:mode].to_s,
            :chars => r[:chars].to_i, :ms => ms, :active_ms => [active, ms].max, :first_ok => r[:first_ok].to_i,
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
    # current level since it was set, all on the same day – one good round a
    # day for three days doesn't open them (rounds newest first; since: unix time)
    def self.level_up?(rounds, level, since = 0)
        return false if level >= LEVELS.size
        on_level = rounds.select { |r| practice?(r) && r[:level] == level && r[:ts] >= since }.first(GOOD_ROUNDS)
        on_level.size == GOOD_ROUNDS && on_level.all? { |r| good?(r, level) && r[:date] == on_level.first[:date] }
    end

    # everything the page and the teacher's view need, from the rounds
    # (newest first): per key the error rate and time, per day the practice
    def self.summary(rounds, level, today = Date.today, since = 0)
        all_rounds = rounds
        # speed, keys, steps: from the measured rounds; time: from all
        rounds = all_rounds.select { |r| measured?(r) }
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
        all_rounds.each do |r|
            d = (days[r[:date]] ||= { :date => r[:date], :rounds => 0, :ms => 0, :all_ms => 0, :chars => 0, :first_ok => 0, :extra => 0 })
            d[:rounds] += 1
            d[:all_ms] += r[:active_ms] || r[:ms]
            if measured?(r)
                d[:ms] += r[:ms]
                d[:chars] += r[:chars]
                d[:first_ok] += r[:first_ok]
            end
            d[:extra] += 1 unless practice?(r)
        end
        day_list = days.values.sort_by { |d| d[:date] }.reverse.map do |d|
            d.merge(:minutes => (d[:all_ms] / 60_000.0).round(1),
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
        levels = {}
        rounds.each do |r|
            l = (levels[r[:level]] ||= { :rounds => 0, :ms => 0, :active_ms => 0, :chars => 0, :first_ok => 0, :best_apm => 0 })
            l[:rounds] += 1
            l[:ms] += r[:ms]
            l[:active_ms] += r[:active_ms] || r[:ms]
            l[:chars] += r[:chars]
            l[:first_ok] += r[:first_ok]
            l[:best_apm] = [l[:best_apm], apm(r).round].max
        end
        # the tests, newest first; per game the rounds and the best
        tests = all_rounds.select { |r| r[:mode] == TEST_MODE }.first(30).map do |r|
            { :date => r[:date], :level => r[:level], :apm => apm(r).round, :accuracy => accuracy(r).round(3) }
        end
        games = GAME_MODES.to_h do |m|
            list = all_rounds.select { |r| r[:mode] == m }
            [m, { :rounds => list.size, :best_chars => list.map { |r| r[:chars] }.max.to_i, :best_apm => list.map { |r| apm(r).round }.max.to_i }]
        end
        dictations = all_rounds.select { |r| r[:mode] == DICTATION_MODE }
        level_stats = levels.to_h do |lv, l|
            [lv, { :rounds => l[:rounds], :minutes => (l[:active_ms] / 60_000.0).round(1), :best_apm => l[:best_apm],
                   :accuracy => l[:chars] > 0 ? (l[:first_ok].to_f / l[:chars]).round(3) : 0 }]
        end
        on_level = rounds.select { |r| practice?(r) && r[:level] == level && r[:ts] >= since }
        # the good rounds in a row today (yesterday's don't carry over)
        good_in_a_row = on_level.take_while { |r| good?(r, level) && r[:date] == today.strftime('%Y-%m-%d') }.size
        {
            :level => level,
            :target => target(level),
            :good_in_a_row => [good_in_a_row, GOOD_ROUNDS].min,
            # rounds on this level since it was set: the first one introduces its keys
            :rounds_on_level => on_level.size,
            # her own speed of late (the last ten rounds): the third star and
            # »schneller als dein Schnitt« measure against it
            :recent_apm => rounds.first(10).empty? ? 0 : (rounds.first(10).sum { |r| apm(r) } / rounds.first(10).size).round,
            :recent_accuracy => rounds.first(10).sum { |r| r[:chars] } > 0 ? (rounds.first(10).sum { |r| r[:first_ok] }.to_f / rounds.first(10).sum { |r| r[:chars] }).round(3) : 0,
            :best_apm => rounds.map { |r| apm(r) }.max.to_i,
            :rounds => all_rounds.size,
            :today_minutes => ((days[today.strftime('%Y-%m-%d')] || { :all_ms => 0 })[:all_ms] / 60_000.0).round(1),
            :streak => streak,
            :keys => key_stats,
            :days => day_list,
            :levels => level_stats,
            :milestones => milestones(rounds),
            :tests => tests,
            :games => games,
            :dictations => { :rounds => dictations.size,
                             :accuracy => dictations.empty? ? 0 : (dictations.first(10).sum { |r| accuracy(r) } / dictations.first(10).size).round(3) },
        }
    end
end
