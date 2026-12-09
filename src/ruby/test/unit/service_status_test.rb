require_relative 'test_helper'
require_app 'service_status'
require 'tmpdir'

class ServiceStatusTest < Minitest::Test
    def test_heartbeat_is_written_and_read
        Dir.mktmpdir do |dir|
            ServiceStatus.write('timetable', dir: dir, now: Time.at(1000))
            statuses = ServiceStatus.read_all(dir: dir)
            assert_equal ['timetable'], statuses.map { |s| s['service'] }
            assert_equal 1000, statuses.first['time']
            assert_equal ['timetable.json'], Dir.children(dir)
        end
    end

    def test_healthy_service_has_no_problem
        s = [{'service' => 'timetable', 'time' => 1000, 'dead_threads' => []}]
        assert_empty ServiceStatus.problems(s, now: Time.at(1000 + 60))
    end

    def test_silent_service_is_a_problem
        s = [{'service' => 'mail_bot', 'time' => 1000, 'dead_threads' => []}]
        problems = ServiceStatus.problems(s, now: Time.at(1000 + ServiceStatus::STALE_AFTER + 60))
        assert_match(/keine Rückmeldung seit 6 Minuten/, problems['mail_bot'])
    end

    def test_dead_worker_thread_is_a_problem
        s = [{'service' => 'mail_forwarder', 'time' => 1000, 'dead_threads' => ['send']}]
        assert_equal 'Arbeits-Thread beendet: send', ServiceStatus.problems(s, now: Time.at(1010))['mail_forwarder']
    end

    def test_watched_threads_are_reported
        t = Thread.new { }
        t.join
        ServiceStatus.watch('test-worker', t)
        assert_includes ServiceStatus.snapshot('x')['dead_threads'], 'test-worker'
    ensure
        ServiceStatus.instance_variable_get(:@threads).delete('test-worker')
    end

    # vplan_watcher: the Vertretungsplan's host drops connections for a few
    # minutes now and then. The watcher crashed on each, was restarted, its
    # heartbeat went missing for five minutes – and the maintainer got
    # »Problem mit vplan_watcher« / »wieder in Ordnung« several times an hour.
    def test_short_source_outage_is_no_problem
        since = 1000
        s = [{'service' => 'vplan_watcher', 'time' => since + 600, 'dead_threads' => [],
              'source_error_since' => since, 'source_error' => 'Net::OpenTimeout'}]
        assert_empty ServiceStatus.problems(s, now: Time.at(since + 10 * 60))
    end

    def test_long_source_outage_is_a_problem
        since = 1000
        now = since + ServiceStatus::SOURCE_STALE_AFTER + 60
        s = [{'service' => 'vplan_watcher', 'time' => now - 30, 'dead_threads' => [],
              'source_error_since' => since, 'source_error' => 'Net::OpenTimeout'}]
        assert_equal 'Quelle nicht erreichbar seit 31 Minuten (Net::OpenTimeout)',
                     ServiceStatus.problems(s, now: Time.at(now))['vplan_watcher']
    end

    def test_source_keeps_the_start_of_an_outage
        source = ServiceStatus::Source.new
        assert_equal({}, source.to_h)
        source.failed!(Net::OpenTimeout.new, now: Time.at(1000))
        source.failed!(Errno::ECONNRESET.new, now: Time.at(1060))
        assert_equal({'source_error_since' => 1000, 'source_error' => 'Errno::ECONNRESET'}, source.to_h)
        source.ok!
        assert_equal({}, source.to_h)
    end

    def test_source_state_is_written_with_the_heartbeat
        Dir.mktmpdir do |dir|
            ServiceStatus.write('vplan_watcher', dir: dir, now: Time.at(1000),
                                extra: {'source_error_since' => 900, 'source_error' => 'SocketError'})
            s = ServiceStatus.read_all(dir: dir).first
            assert_equal 1000, s['time']
            assert_equal 900, s['source_error_since']
        end
    end

    # only network errors are kept: a changed format must still end the
    # watcher (and show up as a missing heartbeat)
    def test_only_network_errors_count_as_source_errors
        [Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED,
         Errno::ECONNRESET, OpenSSL::SSL::SSLError, ServiceStatus::SourceUnavailable].each do |klass|
            assert ServiceStatus::SOURCE_ERRORS.any? { |e| klass <= e }, klass.name
        end
        [NoMethodError, JSON::ParserError, ArgumentError, RuntimeError].each do |klass|
            refute ServiceStatus::SOURCE_ERRORS.any? { |e| klass <= e }, klass.name
        end
    end

    def test_changes_report_each_problem_once
        new_problems, resolved = ServiceStatus.changes({}, {'mail_bot' => 'down'})
        assert_equal({'mail_bot' => 'down'}, new_problems)
        assert_empty resolved
        # still the same problem (only the minutes changed): nothing new
        assert_equal [{}, []], ServiceStatus.changes({'mail_bot' => 'seit 6 Minuten'}, {'mail_bot' => 'seit 7 Minuten'})
        # resolved
        assert_equal [{}, ['mail_bot']], ServiceStatus.changes({'mail_bot' => 'down'}, {})
    end
end
