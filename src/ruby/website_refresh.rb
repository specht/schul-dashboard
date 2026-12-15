# The website's update buttons (news, Termine, admin): the dashboard asks the
# website to render its pages again. The website runs that as a job in the
# background and answers with its id at once (a full update can take longer
# than a request may – the connection was cut after 30 s and the button
# reported a failure although the update worked). The dashboard waits a
# while for the job; if it is still running, the page keeps asking.
#
# post: -> (path) { [http status, body] }, get: the same; both raise when
# the website can't be reached.
module WebsiteRefresh
    JOB_ID = /\A[0-9]+-[0-9]+\z/

    # Starts the update and waits up to wait seconds. Returns
    # {:website_ok => true} when it is done, {:website_ok => false} when it
    # failed or the website doesn't answer, {:website_job => id} while it
    # is still running.
    def self.start(what, staging, post:, get:, wait: 40, pause: 1, now: -> { Time.now.to_f }, sleeper: ->(s) { sleep s })
        status, body = post.call("/api/update_#{what}_#{staging ? 'staging' : 'live'}")
        return { :website_ok => false } unless status == 200
        job = (JSON.parse(body) rescue {})['job']
        # a website that still renders while the request waits: done
        return { :website_ok => true } if job.nil?
        return { :website_ok => false } unless job.to_s =~ JOB_ID
        deadline = now.call + wait
        loop do
            result = self.state(job, get: get)
            return result unless result[:website_job]
            return result if now.call >= deadline
            sleeper.call(pause)
        end
    end

    # {:website_ok => true|false} once the job is over, {:website_job => id}
    # while it is waiting or running
    def self.state(job, get:)
        return { :website_ok => false } unless job.to_s =~ JOB_ID
        status, body = get.call("/api/update_job/#{job}")
        return { :website_ok => false } unless status == 200
        case (JSON.parse(body) rescue {})['state']
        when 'done' then { :website_ok => true }
        when 'queued', 'running' then { :website_job => job }
        else { :website_ok => false }
        end
    end
end
