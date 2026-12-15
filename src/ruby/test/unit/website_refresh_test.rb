require_relative 'test_helper'
require 'json'
require_app 'website_refresh'

# The website's update buttons: the website runs an update as a job and
# answers at once; the dashboard waits a while, then the page keeps asking.
# Reported: a full update took longer than 30 s, the connection was cut and
# the button said it had failed although the website went on and finished.
class WebsiteRefreshTest < Minitest::Test
    # a website whose job takes `takes` seconds of fake time
    def website(takes:, result: 'done', job: '1797357678-1')
        clock = { :t => 0.0 }
        posted = []
        post = lambda { |path| posted << path; [200, { 'job' => job }.to_json] }
        get = lambda do |path|
            raise 'wrong job' unless path == "/api/update_job/#{job}"
            [200, { 'state' => clock[:t] >= takes ? result : 'running' }.to_json]
        end
        { :clock => clock, :posted => posted, :post => post, :get => get,
          :now => -> { clock[:t] }, :sleeper => ->(s) { clock[:t] += s } }
    end

    def start(w, what: 'all', staging: false)
        WebsiteRefresh.start(what, staging, post: w[:post], get: w[:get], wait: 40, pause: 1, now: w[:now], sleeper: w[:sleeper])
    end

    def test_a_quick_update_is_done_before_the_answer
        w = website(takes: 3)
        assert_equal({ :website_ok => true }, start(w, what: 'news', staging: true))
        assert_equal ['/api/update_news_staging'], w[:posted]
    end

    def test_a_long_update_is_still_running_not_failed
        w = website(takes: 75)
        assert_equal({ :website_job => '1797357678-1' }, start(w))
        assert_equal ['/api/update_all_live'], w[:posted]
        # the page asks again later
        w[:clock][:t] = 80
        assert_equal({ :website_ok => true }, WebsiteRefresh.state('1797357678-1', get: w[:get]))
    end

    def test_a_failed_update_says_so
        w = website(takes: 2, result: 'failed')
        assert_equal({ :website_ok => false }, start(w))
    end

    def test_a_website_that_answers_without_a_job_has_finished
        post = ->(_) { [200, { 'hey' => 'there' }.to_json] }
        get = ->(_) { raise 'not asked' }
        assert_equal({ :website_ok => true }, WebsiteRefresh.start('news', false, post: post, get: get))
    end

    def test_errors_and_odd_answers
        assert_equal({ :website_ok => false }, WebsiteRefresh.start('all', true, post: ->(_) { [502, ''] }, get: ->(_) { raise 'no' }))
        assert_equal({ :website_ok => false }, WebsiteRefresh.start('all', true, post: ->(_) { [200, { 'job' => '../x' }.to_json] }, get: ->(_) { raise 'no' }))
        assert_equal({ :website_ok => false }, WebsiteRefresh.state('../../etc', get: ->(_) { raise 'not asked' }))
        assert_equal({ :website_ok => false }, WebsiteRefresh.state('1-2', get: ->(_) { [200, { 'state' => 'unknown' }.to_json] }))
    end
end
