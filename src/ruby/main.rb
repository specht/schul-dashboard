require 'base64'
require 'cgi'
require 'csv'
require 'curb'
require 'ipaddr'
require 'socket'
require 'date'
require 'digest/sha1'
require 'faye/websocket'
require 'htmlentities'
require 'i18n'
require 'json'
require 'jwt'
require 'kramdown'
require 'mail'
require './lesson_mail_templates.rb'
require './design_tokens.rb'
require './cling.rb'
require './fach_code.rb'
require './vertretung_lesson_key.rb'
require './student_lessons.rb'
require './mail_guard.rb'
require './course_groups.rb'
require './login_log.rb'
require './website_refresh.rb'
require './mail_profile.rb'
require './email_letter.rb'
require './mail_text.rb'
require './ical_import.rb'
require './page_template.rb'
require './service_status.rb'
require './monitor_effekte.rb'
require './tablet_set_sync.rb'
require './switch_weeks.rb'
require './lernapp_rules.rb'
require './lernapp_versions.rb'
require 'neo4j_bolt'
require 'net/http'
require 'net/imap'
require './nextcloud_client.rb'
require 'nokogiri'
require 'open3'
require 'prawn/qrcode'
require 'prawn/measurement_extensions'
require 'prawn-styled-text'
require 'pry'
require 'rotp'
require 'rqrcode'
require 'set'
require 'sinatra/base'
require 'sinatra/cookies'
require 'time'
require 'telephone_number'
require 'timeout'
require 'user_agent_parser'
require 'write_xlsx'
require 'yaml'
require 'zip'

def sanitize_pdf_with_ghostscript(pdf_data)
    cmd = [
        "gs",
        "-sDEVICE=pdfwrite",
        "-dCompatibilityLevel=1.5",
        "-dNOPAUSE",
        "-dBATCH",
        "-dQUIET",
        "-sOutputFile=%stdout",
        "-"
    ]

    stdout_str, stderr_str, status = Open3.capture3(*cmd, stdin_data: pdf_data)

    unless status.success?
        raise "Ghostscript failed: #{stderr_str}"
    end

    stdout_str
end

def assert(condition, message = 'assertion failed', suppress_backtrace = false, delay = nil)
    unless condition
        debug_error message
        e = StandardError.new(message)
        e.set_backtrace([]) if suppress_backtrace
        sleep delay unless delay.nil?
        raise e
    end
end

def assert_with_delay(condition, message = 'assertion failed', suppress_backtrace = false)
    assert(condition, message, suppress_backtrace, DEVELOPMENT ? 0.0 : 3.0)
end

require './credentials.template.rb'
warn_level = $VERBOSE
$VERBOSE = nil
# DASHBOARD_CREDENTIALS is only set by the test stack (see doc/Tests.md)
require ENV['DASHBOARD_CREDENTIALS'] || './credentials.rb'
require '/data/config.rb'
require '/data/lab8/config.rb'
require '/data/lab9/config.rb'
require '/data/phishing/config.rb'
require '/data/pk5/config.rb'
require '/data/projekte/config.rb'
require '/data/unterstufenparty/config.rb'
require '/data/zeugnisse/config.rb'
$VERBOSE = warn_level
DASHBOARD_SERVICE = ENV['DASHBOARD_SERVICE']
# every running service reports once a minute (see service_status.rb and the
# watchdog below); not scripts and not the console
if DASHBOARD_SERVICE && DASHBOARD_SERVICE != 'script' && File.basename($0) != 'pry.rb'
    ServiceStatus.start_heartbeat(DASHBOARD_SERVICE)
end

Neo4jBolt.bolt_host = 'neo4j'
Neo4jBolt.bolt_port = 7687

BIB_JWT_TTL = 60
BIB_JWT_TTL_EXTRA = 20

TRESOR_SECOND_FACTOR_TTL = DEVELOPMENT ? 60 * 15 : 60 * 15
TRESOR_JWT_TTL = 60
TRESOR_JWT_TTL_EXTRA = 20

require './background-renderer.rb'
# development only: hot reload of include/*.rb (must come before the includes)
require './dev_reloader.rb'
require './data_version.rb'
require './include/admin.rb'
require './include/angebote.rb'
require './include/at.rb'
require './include/course_groups.rb'
require './include/aula.rb'
require './include/bib_login.rb'
require './include/bib_preview.rb'
require './include/color.rb'
require './include/color-schemes.rb'
require './include/comment.rb'
require './include/cypher.rb'
require './include/datenpflege.rb'
require './include/datenpflege_stundenplan.rb'
require './include/schuelerliste.rb'
require './include/development.rb'
require './include/directory.rb'
require './include/schueler_seite.rb'
require './include/typing.rb'
require './include/problem_report.rb'
require './include/email.rb'
require './include/event.rb'
require './include/ext_user.rb'
require './include/file.rb'
require './include/gev.rb'
require './include/groups.rb'
require './include/hack.rb'
require './include/homework.rb'
require './include/ical.rb'
require './include/image.rb'
require './include/image_converter.rb'
require './include/jitsi.rb'
require './include/student_groups.rb'
require './include/lab8.rb'
require './include/lab9.rb'
require './include/lehrbuchverein.rb'
require './include/lernapps.rb'
require './include/lernapp_publish.rb'
require './include/lernapp_test.rb'
require './include/lernapp_feedback.rb'
require './include/lernapp_zugang.rb'
require './include/lernapp_nutzung.rb'
require './include/lernapp_ansicht.rb'
require './include/lesson.rb'
require './include/login.rb'
require './include/mail_password_reset.rb'
require './include/mailbox_check.rb'
require './include/mail_account_creation.rb'
require './include/mail_setup.rb'
require './include/message.rb'
require './include/mittagessen.rb'
require './include/monitor.rb'
require './include/monitor_neu.rb'
require './include/otp.rb'
require './include/otp_nudge.rb'
require './include/design_preview.rb'
require './include/phishing.rb'
require './include/poll.rb'
require './include/pk5.rb'
require './include/quick_search.rb'
require './include/projekte.rb'
require './include/public_event.rb'
require './include/roles.rb'
require './include/salzh.rb'
require './include/school_wifi.rb'
require './include/session_user_tag.rb'
require './include/sitzplan_daten.rb'
require './include/sitzplaneditor.rb'
require './include/sitzplanhelfer.rb'
require './include/zufallsgruppen.rb'
require './include/sms.rb'
require './include/start_todo.rb'
require './include/techpost.rb'
require './include/stats.rb'
require './include/tablet.rb'
require './include/tablet_set.rb'
require './include/ical_import.rb'
require './include/terminfinder.rb'
require './include/tests.rb'
require './include/test_events.rb'
require './include/theme.rb'
require './include/tresor.rb'
require './include/unterrichtsmails.rb'
require './include/unterstufenparty.rb'
require './include/user.rb'
require './include/website.rb'
require './include/zeugnisse.rb'
require './parser.rb'

Faye::WebSocket.load_adapter('puma')

# remove_accents: parser.rb

def debug(message, index = 0)
    index = 0
    begin
        while index < caller_locations.size - 1 && ['transaction', 'neo4j_query', 'neo4j_query_expect_one'].include?(caller_locations[index].base_label)
            index += 1
        end
    rescue
        index = 0
    end
    l = caller_locations[index]
    ls = ''
    begin
        ls = "#{l.path.sub('/app/', '').sub('.rb', '')}:#{l.lineno}"
    rescue
        ls = "#{l[0].sub('/app/', '').sub('.rb', '')}:#{l[1]}"
    end
    STDERR.puts "#{log_timestamp} [#{ls}] #{message}"
end

# Date and time in every log line, so `docker logs` (without -t) and
# copied log excerpts can be placed in time.
def log_timestamp
    Time.now.strftime('%Y-%m-%d %H:%M:%S')
end

def debug_ruby(message, index = 0)
    if ENV['DASHBOARD_SERVICE'] == 'ruby'
        debug(message, index)
    end
end

def debug_error(message)
    l = caller_locations.first
    ls = ''
    begin
        ls = "#{l.path.sub('/app/', '').sub('.rb', '')}:#{l.lineno} @ #{l.base_label}"
    rescue
        ls = "#{l[0].sub('/app/', '').sub('.rb', '')}:#{l[1]}"
    end
    STDERR.puts "#{log_timestamp} [ERROR] [#{ls}] #{message}"
end

def fix_h_to_hh(s)
    return nil if s.nil?
    if s =~ /^\d:\d\d$/
        '0' + s
    else
        s
    end
end

USER_AGENT_PARSER = UserAgentParser::Parser.new
WEEKDAYS = ['So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa']
WEEKDAYS_LONG = ['Sonntag', 'Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag']
MONTHS = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember']
HOMEWORK_FEEDBACK_STATES = ['good', 'hmmm', 'lost']
HOMEWORK_FEEDBACK_EMOJIS = {'good' => '🙂',
                            'hmmm' => '🤔',
                            'lost' => '😕'}

HOURS_FOR_KLASSE = {}

class Neo4jGlobal
    include Neo4jBolt
end

$neo4j = Neo4jGlobal.new

class RandomTag
    BASE_31_ALPHABET = '0123456789bcdfghjklmnpqrstvwxyz'
    def self.to_base31(i)
        result = ''
        while i > 0
            result += BASE_31_ALPHABET[i % 31]
            i /= 31
        end
        result
    end

    def self.generate(length = 12)
        self.to_base31(SecureRandom.hex(length).to_i(16))[0, length]
    end

    # a numeric code for logins and confirmations, e.g. "042917"
    def self.digits(count = 6)
        Array.new(count) { SecureRandom.random_number(10) }.join('')
    end
end

def mail_html_to_plain_text(s)
    MailText.html_to_plain_text(s)
end

def deliver_mail(plain_text = nil, &block)
    mail = Mail.new do
        charset = 'UTF-8'
        message = self.instance_eval(&block)
        if plain_text.nil?
            html_part do
                content_type 'text/html; charset=UTF-8'
                body message
            end

            text_part do
                content_type 'text/plain; charset=UTF-8'
                body mail_html_to_plain_text(message)
            end
        else
            text_part do
                content_type 'text/plain; charset=UTF-8'
                body plain_text
            end
        end
    end
    deliver_with_development_guard!(mail)
end

# Every mail is sent through here. In development, recipients that are not on
# DEVELOPMENT_MAIL_DELIVERY_POSITIVE_LIST are removed (to, cc and bcc); if
# nobody is left, the mail is only printed to the log. Returns whether the
# mail was sent – with :return_response in the SMTP settings the server's
# reply instead (the mail forwarder keeps it per recipient).
def deliver_with_development_guard!(mail)
    if DEVELOPMENT
        original = mail.to_s
        removed = MailGuard.restrict!(mail, DEVELOPMENT_MAIL_DELIVERY_POSITIVE_LIST)
        unless MailGuard.deliverable?(mail)
            debug "Development: not sending mail (no recipient on DEVELOPMENT_MAIL_DELIVERY_POSITIVE_LIST): #{mail.subject}"
            debug original
            return false
        end
        debug "Development: sending mail to #{MailGuard.recipients(mail).join(' / ')}" +
              (removed.empty? ? '' : " (#{removed.size} other recipient(s) removed)")
    end
    result = mail.deliver!
    mail.delivery_method.settings[:return_response] ? result : true
end

def parse_markdown(s)
    s ||= ''
    s.gsub!(/\w\*in/) { |x| x.sub('*', '\\*') }
    Kramdown::Document.new(s, :smart_quotes => %w{sbquo lsquo bdquo ldquo}).to_html.strip
end

def join_with_sep(list, a, b)
    list.size == 1 ? list.first : [list[0, list.size - 1].join(a), list.last].join(b)
end

module UserRoleHelper
    def user_has_role(email, role)
        Main.user_has_role(email, role)
    end
end

class SetupDatabase
    include Neo4jBolt

    CONSTRAINTS_LIST = [
        'Angebot/key',
        'AudioComment/key',
        'DeviceLoginToken/token',
        'DeviceToken/token',
        'Event/key',
        'Group/key',
        'KnownEmailAddress/email',
        'Lab8Projekt/nr',
        'Lab9Projekt/nr',
        'LernApp/id',
        'LernAppAssignment/id',
        'Lesson/key',
        'LessonMailTemplate/reason',
        'LoginAttempt/id',
        'LoginCode/tag',
        'Mail/tag',
        'Message/key',
        'NewsEntry/timestamp',
        'Poll/key',
        'PollRun/key',
        'PresenceToken/token',
        'Projekt/nr',
        'Projekttage/nr',
        'PublicEventPerson/tag',
        'PublicEventTrack/track',
        'RandomGroups/key',
        'RandomGroupsAccess/id',
        'SchulTablet/code',
        'SeatingCycle/id',
        'SeatingGroups/klasse',
        'SeatingRules/key',
        'SecondLoginCode/tag',
        'SelfTestDay/datum',
        'Session/sid',
        'SmsDay/ds',
        'Tablet/id',
        'TabletSet/id',
        'TechProblem/token',
        'TestEvent/key',
        'TextComment/key',
        'Unterstufenparty/id',
        'CourseGroup/key',
        'CourseGroupImport/source',
        'User/email',
        'WebsiteEvent/key',
        'ZeugnisDelegate/path'
    ]

    INDEX_LIST = [
        'AT/datum',
        'ATPlaceholder/datum',
        'AudioComment/offset',
        'Booking/confirmed',
        'Booking/datum',
        'Booking/updated',
        'ExternalUser/email',
        'ExternalUser/entered_by',
        'LessonInfo/offset',
        'LoginCode/code',
        'SecondFactor/ts_expire',
        'SmsSend/ts',
        'SecondLoginCode/code',
        'Mail/ts_sent',
        'MailAccountBotLog/ts',
        'News/date',
        'NextcloudLoginCode/code',
        'Pk5/betreuende_lehrkraft',
        'Pk5/betreuende_lehrkraft_fas',
        'PkChange/ts',
        'PollRun/end_date',
        'PollRun/start_date',
        'PredefinedExternalUser/email',
        'SeatingCycle/klasse',
        'SeatingCycle/raum',
        'SeatingCycle/saved_at',
        'Test/datum',
        'Test/fach',
        'Test/klasse',
        'TextComment/offset',
        'User/ev',
        'User/foto_path',
        'MittagessenTag/datum',
    ]

    def setup(main)
        return if ENV['DASHBOARD_SERVICE'] == 'script'

        delay = 1
        10.times do
            begin
                neo4j_query("MATCH (n) RETURN n LIMIT 1;")
                break unless ENV['DASHBOARD_SERVICE'] == 'ruby'
                transaction do
                    duplicate_peu = neo4j_query(<<~END_OF_QUERY)
                        MATCH (n:PredefinedExternalUser)
                        WITH n.email AS email, COLLECT(n) AS nodes
                        WHERE SIZE(nodes) > 1
                        RETURN nodes;
                    END_OF_QUERY
                    duplicate_peu.each do |entry|
                        entry['nodes'].select do |node|
                            STDERR.puts node.to_yaml
                            node[:name] != (main.class_variable_get(:@@predefined_external_users)[:recipients][node[:email]] || {})[:label]
                        end.each do |node|
                            debug "DELETING PEU #{node[:name]}"
                            neo4j_query(<<~END_OF_QUERY, {:name => node[:name], :email => node[:email]})
                                MATCH (n:PredefinedExternalUser {name: $name, email: $email})
                                DETACH DELETE n;
                            END_OF_QUERY
                        end
                    end
                end
                setup_constraints_and_indexes(CONSTRAINTS_LIST, INDEX_LIST)
                transaction do
                    # texts and rules of the lesson mails live in the database;
                    # the built-in reasons start with their defaults (once –
                    # whatever is already there stays as it is)
                    LessonMailTemplates::REASONS.each do |reason|
                        default = LessonMailTemplates::DEFAULTS[reason]
                        rules = LessonMailTemplates::BUILTIN_RULES[reason]
                        neo4j_query(<<~END_OF_QUERY, rules.merge({:reason => reason, :subject => default[:subject], :body => default[:body].strip, :ts => Time.now.to_i}))
                            MERGE (t:LessonMailTemplate {reason: $reason})
                            ON CREATE SET t.ts_created = $ts
                            SET t.subject = COALESCE(t.subject, $subject), t.body = COALESCE(t.body, $body),
                                t.label = COALESCE(t.label, $label), t.color = COALESCE(t.color, $color),
                                t.status = COALESCE(t.status, $status), t.sender = COALESCE(t.sender, $sender),
                                t.cc_klassenleitung = COALESCE(t.cc_klassenleitung, $cc_klassenleitung),
                                t.note_hint = COALESCE(t.note_hint, $note_hint)
                        END_OF_QUERY
                        # once: the old default with »heute« becomes the one
                        # with {Datum} – only where nobody changed it
                        neo4j_query(<<~END_OF_QUERY, {:reason => reason, :old => LessonMailTemplates::LEGACY_DEFAULT_BODIES[reason], :body => default[:body].strip})
                            MATCH (t:LessonMailTemplate {reason: $reason})
                            WHERE t.body IN $old
                            SET t.body = $body
                        END_OF_QUERY
                    end
                    # once: colours from before the Cling palette become
                    # their replacement (the built-in ones as chosen, others
                    # the nearest)
                    neo4j_query("MATCH (t:LessonMailTemplate) RETURN t.reason AS reason, t.color AS color;").each do |row|
                        next if row['color'].nil? || Cling.include?(row['color'])
                        replacement = LessonMailTemplates.cling_color(row['color'])
                        next unless replacement
                        neo4j_query("MATCH (t:LessonMailTemplate {reason: $reason}) SET t.color = $color;", :reason => row['reason'], :color => replacement)
                    end
                end
                transaction do
                    main.class_variable_get(:@@user_info).keys.each do |email|
                        neo4j_query(<<~END_OF_QUERY, :email => email)
                            MERGE (u:User {email: $email})
                        END_OF_QUERY
                    end
                end
                # group courses from kurswahl/wahlpflicht.yaml into the
                # database, once (include/course_groups.rb)
                main.import_course_groups
                main.store_course_group_list_names
                transaction do
                    main.class_variable_get(:@@tablets).keys.each do |id|
                        neo4j_query(<<~END_OF_QUERY, :id => id)
                            MERGE (u:Tablet {id: $id})
                        END_OF_QUERY
                    end
                end
                transaction do
                    # create tablet sets
                    main.class_variable_get(:@@tablet_sets).keys.each do |id|
                        neo4j_query(<<~END_OF_QUERY, :id => id)
                            MERGE (t:TabletSet {id: $id})
                        END_OF_QUERY
                    end
                    # remove tablet sets which are no more present,
                    # this automatically invalidates all tablet set bookings
                    configured = main.class_variable_get(:@@tablet_sets).keys
                    existing = neo4j_query(<<~END_OF_QUERY).map { |x| x['id'] }
                        MATCH (t:TabletSet) RETURN t.id AS id;
                    END_OF_QUERY
                    if configured.empty? && !existing.empty?
                        debug_error "No tablet sets configured (/data/tablets/tablet_sets.yaml missing or empty?) – keeping the #{existing.size} tablet sets and their bookings"
                    end
                    remove = TabletSetSync.ids_to_remove(existing, configured)
                    unless remove.empty?
                        debug "Removing tablet sets that are no longer configured: #{remove.join(', ')}"
                        neo4j_query(<<~END_OF_QUERY, :ids => remove)
                            MATCH (t:TabletSet)
                            WHERE t.id IN $ids
                            DETACH DELETE t;
                        END_OF_QUERY
                    end
                end
                transaction do
                    neo4j_query(<<~END_OF_QUERY, :email => "lehrer.tablet@#{SCHUL_MAIL_DOMAIN}")
                        MERGE (u:User {email: $email})
                    END_OF_QUERY
                    neo4j_query(<<~END_OF_QUERY, :email => "kurs.tablet@#{SCHUL_MAIL_DOMAIN}")
                        MERGE (u:User {email: $email})
                    END_OF_QUERY
                    neo4j_query(<<~END_OF_QUERY, :email => "tablet@#{SCHUL_MAIL_DOMAIN}")
                        MERGE (u:User {email: $email})
                    END_OF_QUERY
                    neo4j_query(<<~END_OF_QUERY, :email => "klassenraum@#{SCHUL_MAIL_DOMAIN}")
                        MERGE (u:User {email: $email})
                    END_OF_QUERY
                    neo4j_query(<<~END_OF_QUERY, :email => "monitor@#{SCHUL_MAIL_DOMAIN}")
                        MERGE (u:User {email: $email})
                    END_OF_QUERY
                    neo4j_query(<<~END_OF_QUERY, :email => "monitor-sek@#{SCHUL_MAIL_DOMAIN}")
                        MERGE (u:User {email: $email})
                    END_OF_QUERY
                    neo4j_query(<<~END_OF_QUERY, :email => "monitor-lz@#{SCHUL_MAIL_DOMAIN}")
                        MERGE (u:User {email: $email})
                    END_OF_QUERY
                    neo4j_query(<<~END_OF_QUERY, :email => "monitor-silentium@#{SCHUL_MAIL_DOMAIN}")
                        MERGE (u:User {email: $email})
                    END_OF_QUERY
                end
                transaction do
                    present_users = neo4j_query(<<~END_OF_QUERY).map { |x| x['u.email'] }
                        MATCH (u:User)
                        RETURN u.email;
                    END_OF_QUERY
                    wanted_users = Set.new(main.class_variable_get(:@@user_info).keys)
                    wanted_users << "lehrer.tablet@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "kurs.tablet@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "tablet@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "klassenraum@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "monitor@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "monitor-sek@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "monitor-lz@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "monitor-silentium@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "bib-mobile@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "bib-station@#{SCHUL_MAIL_DOMAIN}"
                    wanted_users << "bib-station-with-printer@#{SCHUL_MAIL_DOMAIN}"
                    users_to_be_deleted = Set.new(present_users) - wanted_users
                    unless users_to_be_deleted.empty?
                        debug "Deleting #{users_to_be_deleted.size} users (not really)"
                        # users_to_be_deleted.each do |email|
                        #     debug "Deleting #{email}"
                        #     neo4j_query(<<~END_OF_QUERY, :email => email)
                        #         MATCH (u:User {email: $email})
                        #         DETACH DELETE u;
                        #     END_OF_QUERY
                        # end
                    end
                end
                transaction do
                    main.class_variable_get(:@@predefined_external_users)[:recipients].each_pair do |k, v|
                        next if v[:entries]
                        neo4j_query(<<~END_OF_QUERY, :email => k, :name => v[:label])
                            MERGE (n:PredefinedExternalUser {email: $email, name: $name})
                        END_OF_QUERY
                    end
                end
                # purge sessions which have not been used within the past 7 days
                purged_session_count = neo4j_query_expect_one(<<~END_OF_QUERY, {:today => (Date.today - 7).strftime('%Y-%m-%d')})['count']
                    MATCH (s:Session)-[:BELONGS_TO]->(u:User)
                    WHERE s.last_access IS NULL OR s.last_access < $today
                    AND NOT ((u.email = 'lehrer.tablet@#{SCHUL_MAIL_DOMAIN}') OR (u.email = 'kurs.tablet@#{SCHUL_MAIL_DOMAIN}') OR (u.email = 'tablet@#{SCHUL_MAIL_DOMAIN}'))
                    DETACH DELETE s
                    RETURN COUNT(s) as count;
                END_OF_QUERY
                debug "Purged #{purged_session_count} stale sessions..."
                purged_login_code_count = neo4j_query_expect_one(<<~END_OF_QUERY, :now => Time.now.to_i)['count']
                    MATCH (l:LoginCode)
                    WHERE l.valid_to <= $now
                    DETACH DELETE l
                    RETURN COUNT(l) as count;
                END_OF_QUERY
                debug "Purged #{purged_login_code_count} stale login codes..."
                neo4j_query(<<~END_OF_QUERY, :before => Time.now.to_i - LoginLog::KEEP_DAYS * 24 * 3600)
                    MATCH (a:LoginAttempt) WHERE a.ts < $before
                    DETACH DELETE a;
                END_OF_QUERY
                debug "Setup finished."
                break
            rescue
                debug $!
                debug "Retrying setup after #{delay} seconds..."
                sleep delay
                delay += 1
            end
        end
    end
end

class Main < Sinatra::Base
    include Neo4jBolt
    helpers Sinatra::Cookies

    configure do
        set :show_exceptions, false
    end
    helpers do
        def issue_dashboard_sso_cookie!(ttl_seconds: 4 * 60 * 60)
            raise "No user for SSO cookie" unless @session_user

            now = Time.now.to_i
            exp = now + ttl_seconds

            payload = {
                email: @session_user[:email],
                display_name:  @session_user[:display_name],
                first_name: @session_user[:first_name],
                last_name:  @session_user[:last_name],
                roles: [:admin, :teacher, :schueler, :sv_editor, :sv_admin].map { |x| @session_user[:roles].include?(x) ? x.to_s : nil }.compact,
                avatar: "#{NEXTCLOUD_URL}/index.php/avatar/#{@session_user[:nc_login]}/64",
                iat:  now,
                exp:  exp,
                iss:  WEB_ROOT
            }

            headers = { kid: "2025-01" }

            token = JWT.encode(payload, ES256_PRIVATE_KEY, "ES256", headers)

            cookie_opts = {
                value: token,
                path: "/",
                httponly: true,
                same_site: :lax,
                expires: Time.at(exp)
            }

            if DEVELOPMENT
                cookie_opts[:secure] = false
                # do NOT set :domain on localhost/dev unless you're actually using your real domain locally
            else
                cookie_opts[:secure] = true
                cookie_opts[:domain] = cookie_domain # ".gymnasiumsteglitz.de"
            end

            response.set_cookie("dashboard_sso", cookie_opts)

            token
        end

        def dashboard_sso_needs_refresh?(leeway_seconds: 15 * 60)
            return false unless @session_user && @session_user[:email]

            raw = request.cookies["dashboard_sso"]
            return true if raw.nil? || raw.empty?

            payload = begin
                JWT.decode(raw, nil, false).first
            rescue
                return true
            end

            token_email = payload["email"].to_s.downcase
            session_email = @session_user[:email].to_s.downcase
            return true if token_email.empty? || token_email != session_email

            exp = payload["exp"].to_i
            return true if exp <= 0

            now = Time.now.to_i
            (exp - now) < leeway_seconds
        end
    end

    def self.iterate_school_days(options = {}, &block)
        day = Date.parse(@@config[:first_day])
        last_day = Date.parse(@@config[:last_day])
        while day <= last_day do
            ds = day.to_s
            off_day = @@off_days.include?(ds)
            unless off_day
                yield ds, (day.wday + 6) % 7
            end
            day += 1
        end
    end

    def iterate_school_days(options = {}, &block)
        self.class.iterate_school_days(options, &block)
    end

    def self.gen_password_for_email(email)
        chars = 'BCDFGHJKMNPQRSTVWXYZ23456789'.split('')
        sha2 = Digest::SHA256.new()
        sha2 << EMAIL_PASSWORD_SALT
        sha2 << email
        srand(sha2.hexdigest.to_i(16))
        password = ''
        while true do
            if password =~ /[a-z]/ &&
            password =~ /[A-Z]/ &&
            password =~ /[0-9]/ &&
            password.include?('-')
                break
            end
            password = ''
            8.times do
                c = chars.sample.dup
                c.downcase! if [0, 1].sample == 1
                password += c
            end
            password += '-'
            4.times do
                c = chars.sample.dup
                c.downcase! if [0, 1].sample == 1
                password += c
            end
        end
        password
    end

    def tr_klasse(klasse)
        KLASSEN_TR[klasse] || klasse
    end

    def self.tr_klasse(klasse)
        KLASSEN_TR[klasse] || klasse
    end

    def self.tr_bildungsgang(x)
        {:altsprachlich => 'altsprachlich',
         :sesb => 'SESB',
         :regulaer_la => 'regulär (la)',
         :regulaer_frz => 'regulär (frz)',
         :regulaer => 'regulär',
        }[x] || x
    end

    def tr_bildungsgang(x)
        Main.tr_bildungsgang(x)
    end

    # Who is in which lesson, from the classes, the Kurswahl (11/12) and the
    # group courses ({lesson key => Set of emails}, include/course_groups.rb):
    # students per lesson and lessons per student, the teachers' students and
    # courses (»Lerngruppen«), the courses' mailing list addresses. At every
    # data load, and again when a group changes (rebuild_group_memberships).
    def self.apply_group_memberships(wahlpflicht_sus_for_lesson_key)
        wahlpflicht_lesson_ids = wahlpflicht_sus_for_lesson_key.keys

        kurse_for_lehrer = {}
        @@lessons[:lesson_keys].keys.each do |lesson_key|
            info = @@lessons[:lesson_keys][lesson_key]
            next unless info[:klassen].include?('11') || info[:klassen].include?('12') || wahlpflicht_sus_for_lesson_key.include?(lesson_key)
            info[:lehrer].each do |shorthand|
                kurse_for_lehrer[@@shorthands[shorthand]] ||= []
                kurse_for_lehrer[@@shorthands[shorthand]] << lesson_key
            end
        end

        materialamt_for_lesson = {}
        $neo4j.neo4j_query(<<~END_OF_QUERY).each do |row|
            MATCH (u:User {has_dashboard_amt: TRUE}) RETURN u.email;
        END_OF_QUERY
            email = row['u.email']
            if @@user_info[email]
                (@@lessons_for_klasse[@@user_info[email][:klasse]] || []).each do |lesson_key|
                    materialamt_for_lesson[lesson_key] ||= Set.new()
                    materialamt_for_lesson[lesson_key] << row['u.email']
                end
            end
        end

        lessons_for_user = {}
        schueler_for_lesson = {}
        schueler_offset_in_lesson = {}
        @@user_info.keys.sort do |a, b|
            (@@user_info[a][:last_name].downcase == @@user_info[b][:last_name].downcase) ?
            (@@user_info[a][:first_name].downcase <=> @@user_info[b][:first_name].downcase) :
            (@@user_info[a][:last_name].downcase <=> @@user_info[b][:last_name].downcase)
        end.each do |email|
            user = @@user_info[email]
            # abroad: in no course until back
            next if user[:abroad]
            lessons = nil
            if user_has_role(email, :teacher)
                lessons = @@lessons_for_shorthand[user[:shorthand]].dup
            elsif user_has_role(email, :schueler)
                lessons = @@lessons_for_klasse[user[:klasse]].dup
            end
            if user_has_role(email, :schueler)
                if ['11', '12'].include?(user[:klasse])
                    lessons = (@@kurse_for_schueler[email] || Set.new()).to_a
                end
            end
            lessons ||= []
            if user_has_role(email, :schueler)
                lessons.reject! do |lesson_key|
                    lesson = @@lessons[:lesson_keys][lesson_key]
                    # girls' and boys' sport: divers students keep both
                    (lesson[:fach] == 'SpoM' && user[:geschlecht] == 'm') ||
                    (lesson[:fach] == 'SpoJ' && user[:geschlecht] == 'w')
                end
            end
            lessons += wahlpflicht_sus_for_lesson_key.keys
            lessons.uniq!
            if user_has_role(email, :schueler)
                lessons.each do |lesson_key|
                    if wahlpflicht_sus_for_lesson_key.include?(lesson_key)
                        next unless wahlpflicht_sus_for_lesson_key[lesson_key].include?(email)
                    end
                    schueler_for_lesson[lesson_key] ||= []
                    schueler_for_lesson[lesson_key] << email
                    lessons_for_user[email] ||= Set.new()
                    lessons_for_user[email] << lesson_key
                end
            end
        end
        schueler_for_lesson.each_pair do |lesson_key, emails|
            schueler_offset_in_lesson[lesson_key] ||= {}
            sorted_emails = emails.sort do |a, b|
                @@user_info[a][:display_name] <=> @@user_info[b][:display_name]
            end
            sorted_emails.each.with_index do |email, i|
                schueler_offset_in_lesson[lesson_key][email] = i
            end
        end

        schueler_for_teacher = {}
        @@lessons_for_shorthand.each_pair do |shorthand, lesson_keys|
            schueler_for_teacher[shorthand] ||= Set.new()
            lesson_keys.each do |lesson_key|
                (schueler_for_lesson[lesson_key] || []).each do |email|
                    schueler_for_teacher[shorthand] << email
                end
            end
        end

        # mailing list names: the courses of 11/12 numbered per subject, group
        # courses keep the name stored with them (CourseGroups.list_names)
        kurse = []
        Main.iterate_kurse do |lesson_key|
            kurse << lesson_key
        end
        stored = (defined?(@@course_group_list_names) && @@course_group_list_names) || {}
        CourseGroups.list_names(kurse, wahlpflicht_lesson_ids, stored).each_pair do |lesson_key, list_email|
            @@lessons[:lesson_keys][lesson_key][:list_email] = list_email
        end

        # all at once: requests running meanwhile see the old or the new state
        @@kurse_for_lehrer = kurse_for_lehrer
        @@materialamt_for_lesson = materialamt_for_lesson
        @@schueler_offset_in_lesson = schueler_offset_in_lesson
        @@schueler_for_lesson = schueler_for_lesson
        @@lessons_for_user = lessons_for_user
        @@schueler_for_teacher = schueler_for_teacher
        @@wahlpflicht_lesson_ids = wahlpflicht_lesson_ids
    end

    def self.collect_data
        @@user_info = {}
        @@login_shortcuts = {}
        @@shorthands = {}
        @@shorthand_order = []
        @@shorthands_for_fach = {}
        @@schueler_for_klasse = {}
        @@faecher = {}
        @@ferien_feiertage = []
        @@tablets = {}
        @@tablet_sets = {}
        @@lehrer_order = []
        @@klassen_order = []
        @@current_email_addresses = []
        @@antikenfahrt_recipients = {}
        @@antikenfahrt_mailing_lists = {}
        @@forschertage_recipients = {}
        @@forschertage_mailing_lists = {}
        @@techpost_recipients = {}
        @@techpost_mailing_lists = {}
        @@birthday_entries = {}
        @@server_etag = RandomTag.generate(24)

        @@index_for_klasse = {}
        @@predefined_external_users = {}
        @@bib_summoned_books = {}
        @@bib_unconfirmed_books = {}
        @@bib_summoned_books_last_ts = 0

        if File.exist?('/data/login-shortcuts.txt')
            File.open('/data/login-shortcuts.txt') do |f|
                f.each_line do |line|
                    line.strip!
                    next if line.empty? || line[0] == '#'
                    parts = line.split(' ')
                    next if parts.size != 2
                    @@login_shortcuts[parts[0]] = parts[1]
                end
            end
        end

        parser = Parser.new()
        parser.parse_faecher do |fach, bezeichnung|
            @@faecher[fach] = bezeichnung
        end
        @@off_days = Set.new()
        parser.parse_ferien_feiertage do |t0, t1, title|
            @@ferien_feiertage << {:from => t0, :to => t1, :title => title}
            day = Date.parse(t0)
            last = Date.parse(t1)
            while day <= last
                @@off_days << day.to_s
                day += 1
            end
        end
        @@tage_infos = []
        parser.parse_tage_infos do |t0, t1, title|
            @@tage_infos << {:from => t0, :to => t1, :title => title}
        end
        begin
            @@config = YAML::load_file('/data/config.yaml')
        rescue
            @@config = {
                :first_day => '2020-06-25',
                :first_school_day => '2020-08-10',
                :last_day => '2021-08-06'
            }
            debug "Can't read /data/config.yaml, using a few default values:"
            debug @@config.to_yaml
        end
        parser.parse_lehrer do |record|
            next unless record[:can_log_in]
            @@user_info[record[:email]] = {
                :teacher => true,
                :shorthand => record[:shorthand],
                :first_name => record[:first_name],
                :last_name => record[:last_name],
                :titel => record[:titel],
                :display_name => record[:display_name],
                :display_name_official => record[:display_name_official],
                :display_name_official_dativ => record[:display_name_official].sub('Herr', 'Herrn'),
                :display_last_name => record[:display_last_name],
                :display_last_name_dativ => record[:display_last_name_dativ],
                :geschlecht => record[:geschlecht],
                :email => record[:email],
                :can_log_in => record[:can_log_in],
                :nc_login => record[:nc_login],
                :initial_nc_password => record[:initial_nc_password],
                :roles => Set.new([:teacher]),
            }
            @@shorthands[record[:shorthand]] = record[:email]
            @@lehrer_order << record[:email]
        end
        @@klassenleiter = {}
        parser.parse_klassenleiter do |record|
            @@klassenleiter[record[:klasse]] = record[:klassenleiter]
            record[:klassenleiter].each do |shorthand|
                if @@shorthands[shorthand]
                    email = @@shorthands[shorthand]
                    @@user_info[email][:klassenleitung] ||= []
                    @@user_info[email][:klassenleitung] << record[:klasse]
                end
            end
        end
        @@shorthand_order = @@shorthands.keys.sort do |a, b|
            a.downcase <=> b.downcase
        end

        @@lehrer_order.sort!() do |a, b|
            la = @@user_info[a][:last_name].downcase
            lb = @@user_info[b][:last_name].downcase
            la = 'zzz' + la if @@user_info[a][:shorthand][0] == '_'
            lb = 'zzz' + lb if @@user_info[b][:shorthand][0] == '_'
            la <=> lb
        end
        @@klassen_order = KLASSEN_ORDER
        @@klassen_index = {}
        KLASSEN_ORDER.each_with_index do |klasse, i|
            @@klassen_index[klasse] = i
        end
        @@klassen_order.each.with_index { |k, i| @@index_for_klasse[k] = i }
        @@klassen_id = {}
        @@klassen_order.each do |klasse|
            @@klassen_id[klasse] = Digest::SHA2.hexdigest(KLASSEN_ID_SALT + klasse).to_i(16).to_s(36)[0, 16]
        end

        self.fix_stundenzeiten()

        disable_jitsi_for_email = Set.new()
        if File.exist?('/data/schueler/disable-jitsi.txt')
            File.open('/data/schueler/disable-jitsi.txt') do |f|
                f.each_line do |line|
                    line.strip!
                    next if line.empty?
                    disable_jitsi_for_email << line
                end
            end
        end

        force_klassenstufe = {}
        if File.exist?('/data/schueler/klassenstufe.yaml')
            data = YAML.load(File.read('/data/schueler/klassenstufe.yaml'))
            data.each_pair do |stufe, sus|
                sus.each do |email|
                    force_klassenstufe[email] = stufe
                end
            end
        end

        # which students this service has (address and class): a change of
        # the Datenpflege that leaves them as they are needs no restart
        @@loaded_students = Set.new
        # abroad for a while (Datenpflege): the account stays, but no class,
        # course, list, report card or birthday until the return date
        abroad = Parser.abroad_now
        parser.parse_schueler do |record|
            unless KLASSEN_ORDER.include?(record[:klasse])
                next
                # raise "Klasse #{record[:klasse]} is included in KLASSEN_ORDER"
            end
            @@loaded_students << [record[:email], record[:klasse]] unless abroad.include?(record[:email])
            @@user_info[record[:email]] = {
                :teacher => false,
                :first_name => record[:first_name],
                :official_first_name => record[:official_first_name],
                :display_first_name => record[:display_first_name],
                :display_last_name => record[:display_last_name],
                :display_name_official => record[:display_name_official],
                :display_name_official_dativ => record[:display_name_official],
                :last_name => record[:last_name],
                :display_name => record[:display_name],
                :email => record[:email],
                :id => record[:id],
                :klasse => record[:klasse],
                :klassenstufe => force_klassenstufe[record[:email]] || (record[:klasse] =~ /^\d/ ? record[:klasse].to_i : 9),
                # from LUSD (dated lists), else bildungsgaenge.yaml below
                :bildungsgang => record[:bildungsgang] || :altsprachlich,
                :geschlecht => record[:geschlecht],
                :nc_login => record[:nc_login],
                :initial_nc_password => record[:initial_nc_password],
                :biber_password => Main.gen_password_for_email(record[:email] + 'biber')[0, 4].downcase,
                :jitsi_disabled => disable_jitsi_for_email.include?(record[:email]),
                :geburtstag => record[:geburtstag],
                :roles => Set.new([:schueler]),
            }
            if abroad.include?(record[:email])
                @@user_info[record[:email]][:abroad] = abroad[record[:email]]
                next
            end
            @@schueler_for_klasse[record[:klasse]] ||= []
            @@schueler_for_klasse[record[:klasse]] << record[:email]
            birthday = record[:geburtstag]
            if birthday
                birthday_md = birthday[5, 5]
                @@birthday_entries[birthday_md] ||= []
                @@birthday_entries[birthday_md] << record[:email]
            end
        end

        parser.parse_extra_accounts do |record|
            if @@user_info[record[:email]]
                raise "Extra account already exists: #{record[:email]}!"
            end
            @@user_info[record[:email]] = {
                :teacher => false,
                :first_name => record[:first_name],
                :last_name => record[:last_name],
                :titel => record[:titel],
                :display_name => record[:display_name],
                :display_name_official => record[:display_name_official],
                :display_name_official_dativ => record[:display_name_official].sub('Herr', 'Herrn'),
                :display_last_name => record[:display_last_name],
                :display_last_name_dativ => record[:display_last_name_dativ],
                :geschlecht => record[:geschlecht],
                :email => record[:email],
                :can_log_in => true,
                :nc_login => record[:nc_login],
                :initial_nc_password => record[:initial_nc_password],
                :roles => Set.new(),
            }
        end

        # Now we have schueler, teacher, and extra accounts, now assign the roles
        File.open('/data/roles/roles.txt') do |f|
            role = nil
            unknown_for_role = {}
            f.each_line do |line|
                line.strip!
                next if line.empty?
                if line[0, 2] == '>>'
                    role = line[2, line.size - 2].strip.downcase.to_sym
                    raise "Unknown role: #{role.to_s.upcase} in /data/roles/roles.txt!" unless AVAILABLE_ROLES.include?(role)
                else
                    email = line.downcase
                    if @@user_info.include?(email)
                        @@user_info[email][:roles] << role
                    else
                        (unknown_for_role[role] ||= []) << email
                    end
                end
            end
            # one line per role instead of one per address
            unknown_for_role.each_pair do |r, emails|
                debug "Warning: role #{r.to_s.upcase} not assigned to #{emails.size} unknown e-mail addresses: #{emails.sort.join(', ')}"
            end
        end

        # Add roles from database
        self.get_technikamt_users.each do |email|
            next unless @@user_info[email]
            @@user_info[email][:roles] << :technikamt
        end

        @@user_info.keys.each do |email|
            @@user_info[email][:role_transitive_origin] = {}
        end
        # now apply transitive roles
        loop do
            upgraded_someone = false
            ROLE_TRANSITIONS.split("\n").each do |line|
                line.strip!
                next if line[0] == '#' || line.empty?
                parts = line.split("=>")
                role_from = parts[0].strip.to_sym
                roles_to = parts[1].split(/\s+/).map { |x| x.strip }.reject { |x| x.empty? }.map { |x| x.to_sym }
                raise "Unknown role in ROLE_TRANSITIONS: #{role_from}" unless AVAILABLE_ROLES.include?(role_from)
                roles_to.each do |role|
                    raise "Unknown role in ROLE_TRANSITIONS: #{role}" unless  AVAILABLE_ROLES.include?(role)
                end
                @@user_info.keys.each do |email|
                    if @@user_info[email][:roles].include?(role_from)
                        roles_to.each do |role|
                            unless @@user_info[email][:roles].include?(role)
                                @@user_info[email][:role_transitive_origin][role] = role_from
                                @@user_info[email][:roles] << role
                                upgraded_someone = true
                            end
                        end
                    end
                end
            end
            break unless upgraded_someone
        end

        @@users_for_role = {}
        @@user_info.each_pair do |email, info|
            info[:roles].each do |role|
                @@users_for_role[role] ||= Set.new()
                @@users_for_role[role] << email
            end
        end

        all_prefixes = {}
        @@user_info.keys.each do |email|
            @@user_info[email][:id] = Digest::SHA2.hexdigest(USER_ID_SALT + email).to_i(16).to_s(36)[0, 16]
            @@user_info[email][:public_id] = Digest::SHA2.hexdigest(USER_ID_SALT + 'public' + email).to_i(16).to_s(36)[0, 16]
            (1..email.size).each do |length|
                prefix = email[0, length]
                all_prefixes[prefix] ||= Set.new()
                all_prefixes[prefix] << email
            end
        end
        @@login_shortcuts.keys.each do |email|
            (1..email.size).each do |length|
                prefix = email[0, length]
                all_prefixes[prefix] ||= Set.new()
                all_prefixes[prefix] << email
            end
        end
        @@user_info.keys.each do |email|
            length = 1
            while all_prefixes[email[0, length]].size > 1
                length += 1
            end
            @@user_info[email][:shortest_prefix] = email[0, length]
        end
        parser.parse_geschwister(@@user_info)

        @@tablets_for_school_streaming = Set.new()
        @@tablets_which_are_lehrer_tablets = Set.new()
        parser.parse_tablets do |record|
            if @@tablets.include?(record[:id])
                raise "Ooops: already got this tablet called #{record[:id]}"
            end
            @@tablets[record[:id]] = record
            bg_color = TABLET_COLORS[record[:color]] || TABLET_DEFAULT_COLOR
            rgb = @@renderer.hex_to_rgb(bg_color).map { |x| x / 255.0 }
            gray = rgb[0] * 0.299 + rgb[1] * 0.587 + rgb[2] * 0.114
            @@tablets[record[:id]][:bg_color] = bg_color
            @@tablets[record[:id]][:fg_color] = gray < 0.5 ? '#ffffff' : '#000000'
            if record[:status].index('Klassenstreaming') == 0
                @@tablets[record[:id]][:klassen_stream] = record[:status].sub('Klassenstreaming', '').strip
            end
            if record[:school_streaming]
                @@tablets_for_school_streaming << record[:id]
            end
            if record[:lehrer_modus]
                @@tablets_which_are_lehrer_tablets << record[:id]
            end
        end

        @@tablet_sets = parser.parse_tablet_sets || {}

        # add Eltern
        @@predefined_external_users = {:groups => [], :recipients => {}}
        @@klassen_order.each do |klasse|
            next unless @@schueler_for_klasse.include?(klasse)
            @@predefined_external_users[:groups] << "/eltern/#{klasse}"
            @@predefined_external_users[:recipients]["/eltern/#{klasse}"] = {
                :label => "Eltern der Klasse #{self.tr_klasse(klasse)}",
                :entries => @@schueler_for_klasse[klasse].map { |x| 'eltern.' + @@user_info[x][:email] }
            }
            @@schueler_for_klasse[klasse].each do |x|
                eltern_email = 'eltern.' + @@user_info[x][:email]
                @@predefined_external_users[:recipients][eltern_email] = {
                    :label => "Eltern von #{@@user_info[x][:display_name]}"
                }
            end
        end

        lesson_key_tr = {}
        lesson_key_tr = self.fix_lesson_key_tr(lesson_key_tr)
        # if DASHBOARD_SERVICE == 'ruby'
        #     debug lesson_key_tr.to_yaml
        # end

        @@lessons, @@vertretungen, @@vplan_timestamp, @@day_messages, @@lesson_key_back_tr, @@original_lesson_key_for_lesson_key, @@shorthands_for_fach = parser.parse_timetable(@@config, lesson_key_tr, @@shorthands)
        @@original_fach_for_lesson_key = {}
        @@original_lesson_key_for_lesson_key.each_pair do |k, vl|
            vl.each do |v|
                @@original_fach_for_lesson_key[v] = k
            end
        end
        @@current_lesson_key_order = []
        @@current_lesson_key_info = {}
        if DASHBOARD_SERVICE == 'ruby'
            @@lessons[:lesson_keys].keys.sort do |a, b|
                afach = (a.split('_').first || '').downcase
                bfach = (b.split('_').first || '').downcase
                astufe = a.split('_')[1].to_i
                bstufe = b.split('_')[1].to_i
                afach == bfach ? ((astufe == bstufe) ? (a <=> b) : (astufe <=> bstufe)) : (afach <=> bfach)
            end.each do |lesson_key|
                lesson = @@lessons[:lesson_keys][lesson_key]
                stunden = Set.new()
                ((@@lessons[:timetables][@@lessons[:timetables].keys.sort.last][lesson_key] || {})[:stunden] || {}).each_pair do |dow, h|
                    h.each_pair do |stunde, info|
                        stunden << sprintf('%d/%02d', info[:tag], info[:stunde])
                    end
                end
                unless stunden.empty?
                    @@current_lesson_key_order << lesson_key
                    @@current_lesson_key_info[lesson_key] = {}
                    @@current_lesson_key_info[lesson_key][:stunden] = stunden.to_a.sort
                end
            end
        end

        # patch lesson_keys in @@lessons and @@vertretungen
        @@lessons, @@vertretungen = parser.parse_timetable(@@config, lesson_key_tr, @@shorthands)
        # patch @@faecher
        @@lessons[:lesson_keys].each_pair do |lesson_key, info|
            # STDERR.puts "[#{lesson_key}]"
            unless @@faecher[lesson_key]
                x = lesson_key.split('_').first.split('-').first
                @@faecher[info[:fach]] = @@faecher[x] if @@faecher[x]
            end
        end
        today = Time.now.strftime('%Y-%m-%d')
        today = @@config[:first_school_day] if today < @@config[:first_school_day]
        today = @@config[:last_day] if today > @@config[:last_day]
        today = @@lessons[:start_date_for_date][today]
        timetable_today = @@lessons[:timetables][today]
        pretty_folder_names_for_teacher = {}

        # sportkurse_tr = {}
        # if File.exist?('/data/kurswahl/untis/sportkurse.csv')
        #     File.open('/data/kurswahl/untis/sportkurse.csv') do |f|
        #         f.each_line do |line|
        #             parts = line.strip.split(',')
        #             sportkurse_tr[parts[0]] = parts[1]
        #         end
        #     end
        # end
        @@lessons[:lesson_keys].keys.each do |lesson_key|
            @@lessons[:lesson_keys][lesson_key][:id] = Digest::SHA2.hexdigest(LESSON_ID_SALT + lesson_key).to_i(16).to_s(36)[0, 16]
            lesson_info = @@lessons[:lesson_keys][lesson_key]
            fach = lesson_info[:fach]
            fach = @@faecher[fach] || fach
            try_fach = lesson_info[:orig_fach].split('_')
            try_fach.pop
            try_fach = try_fach.join('_')
            # if sportkurse_tr[try_fach]
            #     fach = sportkurse_tr[try_fach]
            # end
            pretty_fach = "#{fach.gsub('/', '-')}"
            pretty_folder_name = "#{fach} (#{lesson_info[:klassen].sort.map { |x| tr_klasse(x) }.join(', ')})".gsub('/', '-')
            lesson_info[:lehrer].each do |shorthand|
                pretty_folder_names_for_teacher[shorthand] ||= {}
                pretty_folder_names_for_teacher[shorthand][pretty_folder_name] ||= Set.new()
                pretty_folder_names_for_teacher[shorthand][pretty_folder_name] << lesson_key
            end
            pretty_fach_short = "#{pretty_fach}"
            pretty_fach_short.gsub!('Sport Jungen', 'Sport')
            pretty_fach_short.gsub!('Sport Mädchen', 'Sport')
            pretty_fach_short.gsub!('Evangelische Religionslehre', 'Religion')
            pretty_fach_short.gsub!('Katholische Religionslehre', 'Religion')
            pretty_fach_short.gsub!('Politikwissenschaft', 'Politik')
            pretty_fach_short.gsub!('Informationstechnischer Grundkurs', 'ITG')
            pretty_fach_short.gsub!('Politische Bildung', 'Politik')
            pretty_fach_short.gsub!('Gesellschaftswissenschaften', 'Gewi')
            pretty_fach_short.gsub!('Naturwissenschaften', 'Nawi')
            pretty_fach_short.gsub!('Streicher Anfänger', 'AGs')
            pretty_fach_short.gsub!('Basketball', 'AGs')
            pretty_fach_short.gsub!('Schach', 'AGs')
            pretty_fach_short.gsub!('Unterstufenorchester', 'AGs')
            pretty_fach_short.gsub!('AG Garten', 'AGs')
            pretty_fach_short.gsub!('BlblA', 'AGs')
            pretty_fach_short.gsub!('neugriechisch', 'ngr')
            pretty_fach_short.gsub!('(ngr)', '')
            pretty_fach_short.gsub!('Partnersprache', 'PS')
            pretty_fach_short.gsub!('Förderstunde', 'Fö')
            pretty_fach_short.strip!

            @@lessons[:lesson_keys][lesson_key][:pretty_fach] = pretty_fach
            @@lessons[:lesson_keys][lesson_key][:pretty_fach_short] = pretty_fach_short
            @@lessons[:lesson_keys][lesson_key][:pretty_folder_name] = pretty_folder_name
        end
        # if we have 2x Chemie GK (11) for one teacher, differentiate with A and B
        @@lessons[:lesson_keys].keys.each do |lesson_key|
            lesson_info = @@lessons[:lesson_keys][lesson_key]
            pretty_folder_name = lesson_info[:pretty_folder_name]
            more_than_one = false
            lesson_info[:lehrer].each do |shorthand|
                if ((pretty_folder_names_for_teacher[shorthand] || {})[pretty_folder_name] || Set.new()).size > 1
                    (pretty_folder_names_for_teacher[shorthand] || {})[pretty_folder_name].sort.each.with_index do |lesson_key, _|
                        @@lessons[:lesson_keys][lesson_key][:pretty_folder_name] = pretty_folder_name.dup.insert(pretty_folder_name.rindex('('), ('A'.ord + _).chr + ' ')
                    end
                    pretty_folder_names_for_teacher[shorthand].delete(pretty_folder_name)
                end
            end
        end
        @@lessons_for_klasse = {}
        @@lessons[:lesson_keys].each_pair do |lesson_key, lesson|
            lesson[:klassen].each do |klasse|
                @@lessons_for_klasse[klasse] ||= []
                @@lessons_for_klasse[klasse] << lesson_key
            end
        end
        @@lessons_for_shorthand = {}
        @@lessons[:lesson_keys].each_pair do |lesson_key, lesson|
            lesson[:lehrer].each do |lehrer|
                @@lessons_for_shorthand[lehrer] ||= []
                @@lessons_for_shorthand[lehrer] << lesson_key
            end
        end

        @@klassen_for_shorthand = {}
        @@teachers_for_klasse = {}

        self.fix_lessons_for_shorthand()

        @@lessons_for_shorthand.keys.each do |shorthand|
            @@lessons_for_shorthand[shorthand].sort! do |_a, _b|
                a = @@lessons[:lesson_keys][_a] || {}
                b = @@lessons[:lesson_keys][_b] || {}
                (a[:fach] == b[:fach]) ?
                (((a[:klassen] || []).map { |x| @@klassen_order.index(x) || -1}.min || 0) <=> ((b[:klassen] || []).map { |x| @@klassen_order.index(x) || -1 }.min || 0)) :
                (a[:fach] <=> b[:fach])
            end
        end
        @@lessons[:lesson_keys].each_pair do |lesson_key, lesson|
            next if lesson_key[0, 8] == 'Testung_'
            lesson[:klassen].each do |klasse|
                if @@klassen_order.include?(klasse)
                    lesson[:lehrer].each do |lehrer|
                        @@klassen_for_shorthand[lehrer] ||= Set.new()
                        @@klassen_for_shorthand[lehrer] << klasse
                    end
                end
            end
        end
        @@klassen_for_shorthand.keys.each do |shorthand|
            @@klassen_for_shorthand[shorthand] = @@klassen_for_shorthand[shorthand].to_a.sort do |a, b|
                @@klassen_order.index(a) <=> @@klassen_order.index(b)
            end
        end
        unless @@lessons[:start_dates].empty?
            @@lessons[:timetables][@@lessons[:start_dates].last].each_pair do |lesson_key, lesson_info|
                lesson = @@lessons[:lesson_keys][lesson_key]
                next if lesson[:fach] == 'Testung'
                lesson[:klassen].each do |klasse|
                    @@teachers_for_klasse[klasse] ||= {}
                    lesson[:lehrer].each do |lehrer|
                        @@teachers_for_klasse[klasse][lehrer] ||= {}
                        @@teachers_for_klasse[klasse][lehrer][lesson[:fach]] ||= 0
                        lesson_info[:stunden].each_pair do |dow, stunden|
                            stunden.each_pair do |i, stunde|
                                @@teachers_for_klasse[klasse][lehrer][lesson[:fach]] += stunde[:count]
                            end
                        end
                    end
                end
            end
        end

        last_start_date = nil
        @@lessons[:start_dates].each do |start_date|
            if last_start_date
                added_lesson_keys = Set.new(@@lessons[:timetables][start_date].keys) - Set.new(@@lessons[:timetables][last_start_date].keys)
                removed_lesson_keys = Set.new(@@lessons[:timetables][last_start_date].keys) - Set.new(@@lessons[:timetables][start_date].keys)
                (added_lesson_keys + removed_lesson_keys).to_a.sort.each do |lesson_key|
                end
            end
            last_start_date = start_date
        end

        # only for ASCII.TXT: the lists uploaded from LUSD carry the Bildungsgang
        unless Parser.dated_schueler_list?(Parser.schueler_path)
            bildungsgaenge_sus = parser.parse_bildungsgaenge(@@user_info.reject { |x, y| y[:teacher] }, @@schueler_for_klasse)
            bildungsgaenge_sus.each_pair do |email, bildungsgang|
                @@user_info[email][:bildungsgang] = bildungsgang
            end
        end

        kurse_for_schueler, schueler_for_kurs, tutor_for_schueler = parser.parse_kurswahl(@@user_info.reject { |x, y| y[:teacher] }, @@lessons, lesson_key_tr, @@original_lesson_key_for_lesson_key, @@shorthands)
        tutor_for_schueler.each_pair do |sus, tutor|
            @@user_info[sus][:tutor] = tutor
        end
        @@kurse_for_schueler = kurse_for_schueler
        # group courses: from the database (include/course_groups.rb; before
        # its import from kurswahl/wahlpflicht.yaml, from the file)
        wahlpflicht_sus_for_lesson_key = course_group_members(parser, lesson_key_tr, @@user_info.reject { |x, y| y[:teacher] }, @@schueler_for_klasse)
        apply_group_memberships(wahlpflicht_sus_for_lesson_key)

        @@pausenaufsichten = parser.parse_pausenaufsichten(@@config)


        @@mailing_lists = {}
        self.update_antikenfahrt_groups()
        self.update_forschertage_groups()
        self.update_techpost_groups()
        self.update_mailing_lists()
        @@current_email_addresses = parser.parse_current_email_addresses()

        @@holiday_dates = Set.new()
        @@ferien_feiertage.each do |entry|
            temp0 = Date.parse(entry[:from])
            temp1 = Date.parse(entry[:to])
            while temp0 <= temp1
                @@holiday_dates << temp0.strftime('%Y-%m-%d')
                temp0 += 1
            end
        end

        @@room_ids = {}
        @@room_ids_rev = {}
        ROOM_ORDER.each do |room|
            @@room_ids[room] = Digest::SHA2.hexdigest(KLASSEN_ID_SALT + room).to_i(16).to_s(36)[0, 16]
            @@room_ids_rev[@@room_ids[room]] = room
        end
        @@rooms_for_shorthand = {}
        @@rooms_for_klasse = {}
        room_slots_for_klasse = {}
        rooms_for_klasse_and_shorthand = {}
        room_order_set = Set.new(ROOM_ORDER)
        undeclared_rooms = Set.new()
        unless timetable_today.nil?
            timetable_today.each_pair do |lesson_key, info|
                info[:stunden].each_pair do |wday, day_info|
                    day_info.each_pair do |stunde, lesson_info|
                        lesson_info[:lehrer].each do |shorthand|
                            (lesson_info[:raum] || '').split('/').each do |room|
                                unless (room || '').strip.empty?
                                    if room_order_set.include?(room)
                                        @@rooms_for_shorthand[shorthand] ||= Set.new()
                                        @@rooms_for_shorthand[shorthand] << room
                                    else
                                        undeclared_rooms << room
                                    end
                                end
                            end
                        end
                        lesson_info[:klassen].each do |klasse|
                            (lesson_info[:raum] || '').split('/').each do |room|
                                unless (room || '').strip.empty?
                                    if room_order_set.include?(room)
                                        @@rooms_for_klasse[klasse] ||= Set.new()
                                        @@rooms_for_klasse[klasse] << room
                                        # Jede Stunde nur einmal zählen: Bei Teilung oder Kopplung
                                        # stehen zur selben Zeit mehrere Einträge der Klasse im Plan.
                                        room_slots_for_klasse[klasse] ||= {}
                                        (room_slots_for_klasse[klasse][room] ||= Set.new) << [wday, stunde]
                                        # Wer die Klasse in welchem Raum unterrichtet (Sitzplan im
                                        # Fachraum); bei Teilung bekommt jede Lehrkraft ihren Raum.
                                        lesson_info[:lehrer].each do |shorthand|
                                            ((rooms_for_klasse_and_shorthand[klasse] ||= {})[shorthand] ||= Set.new) << room
                                        end
                                    else
                                        undeclared_rooms << room
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        # erst komplett aufbauen, dann austauschen: Anfragen sehen nie eine halbe Liste
        @@room_hours_for_klasse = room_slots_for_klasse.transform_values { |rooms| rooms.transform_values(&:size) }
        @@rooms_for_klasse_and_shorthand = rooms_for_klasse_and_shorthand
        unless undeclared_rooms.empty?
            debug("Undeclared rooms: #{undeclared_rooms.to_a.sort.join(' ')}")
        end
        @@lesson_keys_with_sus_feedback = {}
        if File.exist?('/data/kurswahl/sus_feedback.yaml')
            @@lesson_keys_with_sus_feedback = YAML::load_file('/data/kurswahl/sus_feedback.yaml')
        end

        @@pk5_faecher = {}
        @@pk5_faecher_for_email = {}
        if File.exist?('/data/pk5/faecher.csv')
            File.open('/data/pk5/faecher.csv', 'r') do |f|
                f.each_line do |line|
                    line.strip!
                    next if line.empty?
                    parts = line.split(';')
                    fach = parts[0].strip
                    @@pk5_faecher[fach] ||= []
                    (1...parts.size).each do |i|
                        email = @@shorthands[parts[i]]
                        assert(!(email.nil?))
                        @@pk5_faecher[fach] << email
                        @@pk5_faecher_for_email[email] ||= Set.new()
                        @@pk5_faecher_for_email[email] << fach
                    end
                end
            end
        end

        if ENV['DASHBOARD_SERVICE'] == 'ruby'
            # TODO: Temporarily disabled
            self.parse_zeugnisformulare()
        end

        if ENV['DASHBOARD_SERVICE'] == 'ruby'
            FileUtils.rm_rf('/internal/debug/')
            FileUtils.mkpath('/internal/debug/')
            Main.class_variables.each do |x|
                File.open(File.join('/internal/debug', "#{x.to_s}.yaml"), 'w') do |f|
                    f.write Main.class_variable_get(x).to_yaml
                end
            end
            File::open('/internal/debug/emails.txt', 'w') do |f|
                @@user_info.keys.sort.each do |email|
                    f.puts "#{email}"
                end
            end
        end
    end

    # lessons per week of a lesson in the timetable valid today (0 if it
    # has none now)
    def self.lesson_hours_now(lesson_key)
        today = Date.today.strftime('%Y-%m-%d')
        timetables = @@lessons[:timetables] || {}
        start_date = (@@lessons[:start_date_for_date] || {})[today] || timetables.keys.select { |d| d <= today }.max
        return 0 if start_date.nil?
        lesson = (timetables[start_date] || {})[lesson_key]
        return 0 if lesson.nil?
        (lesson[:stunden] || {}).values.map(&:size).sum
    end

    # a student's lessons in the timetable valid now (all of them while
    # there is none, in the summer)
    def self.current_lessons_of_student(email)
        keys = (@@lessons_for_user[email] || []).select { |key| @@lessons[:lesson_keys][key] }
        now = keys.select { |key| lesson_hours_now(key) > 0 }
        now.empty? ? keys : now
    end

    def self.update_mailing_lists()
        self.update_antikenfahrt_groups()
        self.update_forschertage_groups()
        self.update_angebote_groups()
        self.determine_lehrmittelverein_state_for_all()
        self.update_lehrbuchverein_groups()
        self.update_projekttage_groups()
        @@mailing_lists = {}
        @@angebote_mailing_lists.each_pair do |k, v|
            @@mailing_lists[k] = v
        end
        @@lehrbuchverein_mailing_lists.each_pair do |k, v|
            @@mailing_lists[k] = v
        end
        all_kl = Set.new()
        klassen_for_klassenstufe = {}
        @@klassen_order.each do |klasse|
            next unless @@schueler_for_klasse.include?(klasse)
            @@mailing_lists["klasse.#{klasse}@#{MAILING_LIST_DOMAIN}".downcase] = {
                :label => "SuS der Klasse #{tr_klasse(klasse)}",
                :recipients => @@schueler_for_klasse[klasse]
            }
            @@mailing_lists["eltern.#{klasse}@#{MAILING_LIST_DOMAIN}".downcase] = {
                :label => "Eltern der Klasse #{tr_klasse(klasse)}",
                :recipients => @@schueler_for_klasse[klasse].map do |email|
                    "eltern.#{email}"
                end
            }
            @@mailing_lists["lehrer.#{klasse}@#{MAILING_LIST_DOMAIN}".downcase] = {
                :label => "Lehrer der Klasse #{tr_klasse(klasse)}",
                :recipients => ((@@teachers_for_klasse[klasse] || {}).keys.sort).map do |shorthand|
                    email = @@shorthands[shorthand]
                end.reject do |email|
                    email.nil?
                end
            }
            if klasse.to_i > 0
                klassenstufe = klasse.to_i
                klassen_for_klassenstufe[klassenstufe] ||= []
                klassen_for_klassenstufe[klassenstufe] << klasse
                if @@klassenleiter[klasse]
                    @@mailing_lists["team.#{klasse.to_i}@#{MAILING_LIST_DOMAIN}".downcase] ||= {
                        :label => "Klassenleiterteam der Klassenstufe #{klasse.to_i}",
                        :recipients => []
                    }
                    @@klassenleiter[klasse].each do |shorthand|
                        if @@shorthands[shorthand]
                            @@mailing_lists["team.#{klasse.to_i}@#{MAILING_LIST_DOMAIN}".downcase][:recipients] << @@shorthands[shorthand]
                            all_kl << @@shorthands[shorthand]
                        end
                    end
                end
            end
        end

        klassen_for_klassenstufe.each_pair do |klassenstufe, klassen|
            ['sus', 'eltern'].each do |extra|
                email = "#{extra}.klassenstufe.#{klassenstufe}@#{MAILING_LIST_DOMAIN}".downcase
                @@mailing_lists[email] = {
                    :label => "Alle #{{'sus' => 'SuS', 'eltern' => 'Eltern'}[extra]} der Klassenstufe #{klassenstufe}",
                    :recipients => [],
                }
                klassen.each do |klasse|
                    if @@schueler_for_klasse[klasse]
                        @@mailing_lists[email][:recipients] += @@schueler_for_klasse[klasse].map do |email|
                            extra == 'eltern' ? "eltern.#{email}" : email
                        end
                    end
                end
            end
            email = "lehrer.klassenstufe.#{klassenstufe}@#{MAILING_LIST_DOMAIN}".downcase
            @@mailing_lists[email] = {
                :label => "Alle Lehrer der Klassenstufe #{klassenstufe}",
                :recipients => [],
            }
            all_teachers = Set.new()
            klassen.each do |klasse|
                (@@teachers_for_klasse[klasse] || {}).each_pair do |shorthand, _|
                    teacher_email = @@shorthands[shorthand]
                    all_teachers << teacher_email if teacher_email
                end
            end
            @@mailing_lists[email][:recipients] = all_teachers.to_a.sort
        end

        # the teachers of an upper-school student (lehrer.<the address's
        # name>@…): who teaches them now, and the tutor. For teachers (the
        # student's page shows it, include/schueler_seite.rb), not in the
        # overview of all lists (:teachers_of, directory.rb)
        @@user_info.each_pair do |email, user|
            next if user[:teacher] || user[:klasse].nil? || (user[:klassenstufe] || 0) < 11
            teachers = Set.new()
            Main.current_lessons_of_student(email).each do |lesson_key|
                (@@lessons[:lesson_keys][lesson_key][:lehrer] || []).each do |shorthand|
                    teachers << @@shorthands[shorthand] if @@shorthands[shorthand]
                end
            end
            teachers << user[:tutor] if user[:tutor] && @@user_info[user[:tutor]]
            next if teachers.empty?
            list_email = "lehrer.#{email.split('@').first}@#{MAILING_LIST_DOMAIN}".downcase
            next if @@mailing_lists.include?(list_email)
            @@mailing_lists[list_email] = {
                :label => "Lehrkräfte von #{user[:display_name]}",
                :recipients => teachers.to_a.sort,
                :teachers_of => email,
            }
        end
        @@mailing_lists["lehrer@#{MAILING_LIST_DOMAIN}"] = {
            :label => "Gesamtes Kollegium",
            :recipients => @@user_info.keys.select do |email|
                @@user_info[email][:teacher] && @@user_info[email][:can_log_in]
            end
        }
        @@mailing_lists["sus@#{MAILING_LIST_DOMAIN}"] = {
            :label => "Alle Schülerinnen und Schüler",
            :recipients => @@user_info.keys.select do |email|
                @@user_info[email][:klasse] != nil
            end
        }
        @@mailing_lists["eltern@#{MAILING_LIST_DOMAIN}"] = {
            :label => "Alle Eltern",
            :recipients => @@user_info.keys.select do |email|
                @@user_info[email][:klasse] != nil
            end.map do |email|
                "eltern.#{email}"
            end
        }
        temp = $neo4j.neo4j_query(<<~END_OF_QUERY).map { |x| { :email => x['u.email'] } }
            MATCH (u:User {ev: true})
            RETURN u.email;
        END_OF_QUERY
        @@mailing_lists["ev@#{MAILING_LIST_DOMAIN}"] = {
            :label => "Alle Elternvertreter:innen",
            :recipients => temp.map { |x| 'eltern.' + x[:email] }
        }
        @@mailing_lists["kl@#{MAILING_LIST_DOMAIN}"] = {
            :label => "Alle Klassenleiter:innen",
            :recipients => all_kl.to_a.sort
        }
        @@shorthands_for_fach.each_pair do |fach, shorthands|
            @@mailing_lists[remove_accents("lehrer.#{fach.downcase}@#{MAILING_LIST_DOMAIN}")] = {
                :label => "Alle Lehrkräfte im Fach #{fach}",
                :recipients => shorthands.map { |x| @@shorthands[x] }
            }
        end
        @@antikenfahrt_mailing_lists.each_pair do |k, v|
            @@mailing_lists[k] = v
        end
        @@forschertage_mailing_lists.each_pair do |k, v|
            @@mailing_lists[k] = v
        end
        @@techpost_mailing_lists.each_pair do |k, v|
            @@mailing_lists[k] = v
        end
        @@projekttage_mailing_lists.each_pair do |k, v|
            @@mailing_lists[k] = v
        end
        VERTEILER_TEST_EMAILS.each do |m|
            @@mailing_lists[m] = {
                :label => "Verteiler-Test",
                :recipients => VERTEILER_DEVELOPMENT_EMAILS
            }
        end

        # @@mailing_lists["dein-song-lt-14@#{MAILING_LIST_DOMAIN}"] = {
        #     :label => "Dein Song (unter 14)",
        #     :recipients => @@users_for_role[:schueler].to_a.select do |email|
        #         @@user_info[email][:geburtstag] > "2011-03-14"
        #     end
        # }
        # @@mailing_lists["dein-song-lt-16@#{MAILING_LIST_DOMAIN}"] = {
        #     :label => "Dein Song (unter 16)",
        #     :recipients => @@users_for_role[:schueler].to_a.select do |email|
        #         @@user_info[email][:geburtstag] <= "2011-03-14" && @@user_info[email][:geburtstag] > "2009-03-14"
        #     end
        # }
        # @@mailing_lists["dein-song-ge-16@#{MAILING_LIST_DOMAIN}"] = {
        #     :label => "Dein Song (ab 16)",
        #     :recipients => @@users_for_role[:schueler].to_a.select do |email|
        #         @@user_info[email][:geburtstag] <= "2009-03-14"
        #     end
        # }

        @@lessons[:lesson_keys].keys.each do |lesson_key|
            next if @@schueler_for_lesson[lesson_key].nil?
            info = @@lessons[:lesson_keys][lesson_key]
            list_email = info[:list_email]
            next if list_email.nil?
            ['', 'eltern.'].each do |extra|
                email = "#{extra}#{list_email}@#{MAILING_LIST_DOMAIN}"
                @@mailing_lists[email] = {
                    :label => "#{info[:pretty_fach]} (#{info[:klassen].map { |x| tr_klasse(x) }.join(', ')}) [#{info[:lehrer].join(', ')}]#{extra.empty? ? '' : ' (Eltern)'}",
                    :recipients => @@schueler_for_lesson[lesson_key].map { |x| extra + x },
                }
            end
        end

        projekte = {}
        $neo4j.neo4j_query(<<~END_OF_QUERY).each do |row|
            MATCH (u:User)-[:ASSIGNED_TO]->(p:Projekttage)
            RETURN u.email, p.nr, p.name;
        END_OF_QUERY
            nr = row['p.nr']
            projekte[nr] ||= {
                :title => row['p.name'],
                :participants => [],
                :organized_by => [],
            }
            projekte[nr][:participants] << row['u.email']
        end
        $neo4j.neo4j_query(<<~END_OF_QUERY).each do |row|
            MATCH (p:Projekttage)-[:BELONGS_TO]->(u:User)
            RETURN u.email, p.nr;
        END_OF_QUERY
            nr = row['p.nr']
            next unless projekte[nr]
            projekte[nr][:organized_by] << row['u.email']
        end
        projekte.each_pair do |nr, info|
            ['', 'eltern.'].each do |prefix|
                email = "#{prefix}projekt-#{nr}@#{MAILING_LIST_DOMAIN}"
                @@mailing_lists[email] = {
                    :label => "Alle Teilnehmer:innen im Projekt »#{info[:title]}#{prefix == '' ? '' : ' (Eltern)'}«",
                    :recipients => info[:participants].map { |x|  prefix + x },
                    :extra_allowed_users => info[:organized_by],
                }
            end
        end
        if File.exist?('/internal/projekttage/votes/assign-result.json')
            assign_results = JSON.parse(File.read('/internal/projekttage/votes/assign-result.json'))
            users_for_error = {}
            assign_results['error_for_email'].each_pair do |email, error|
                users_for_error[error] ||= []
                users_for_error[error] << email
            end
            users_for_error.each_pair do |error, emails|
                emails_sorted = emails.select do |email|
                    @@user_info[email]
                end.sort do |a, b|
                    (@@user_info[a][:last_name] == @@user_info[b][:last_name]) ?
                    (@@user_info[a][:first_name] <=> @@user_info[b][:first_name]) :
                    (@@user_info[a][:last_name] <=> @@user_info[b][:last_name])
                end
                ['', 'eltern.'].each do |prefix|
                    email = "#{prefix}projekt-abweichung-#{error}@#{MAILING_LIST_DOMAIN}"
                    @@mailing_lists[email] = {
                        :label => "Alle Projektteilnehmer:innen mit Abweichung #{error}#{prefix == '' ? '' : ' (Eltern)'}",
                        :recipients => emails_sorted.map { |x|  prefix + x },
                    }
                end
            end
        end

        if DASHBOARD_SERVICE == 'ruby'
            File.open('/internal/mailing_lists.yaml.tmp', 'w') do |f|
                f.puts @@mailing_lists.to_yaml
            end
            FileUtils::mv('/internal/mailing_lists.yaml.tmp', '/internal/mailing_lists.yaml', force: true)
        end
    end

    # Checks the services' heartbeats (service_status.rb) once a minute and mails
    # the maintainer once per problem and once when it is resolved. Starts
    # after a grace period: after a restart, the others need time as well.
    # Cannot report its own outage – that needs a check from outside.
    def self.start_service_watchdog
        Thread.new do
            sleep ServiceStatus::STALE_AFTER
            known = {}
            loop do
                begin
                    current = ServiceStatus.problems(ServiceStatus.read_all)
                    new_problems, resolved = ServiceStatus.changes(known, current)
                    known = current
                    self.notify_service_problems(new_problems, resolved) unless new_problems.empty? && resolved.empty?
                rescue StandardError => e
                    STDERR.puts "Service watchdog: #{e.class}: #{e}"
                end
                sleep ServiceStatus::INTERVAL
            end
        end
    end

    def self.notify_service_problems(new_problems, resolved)
        new_problems.each_pair { |service, reason| debug_error "Service problem: #{service}: #{reason}" }
        resolved.each { |service| debug "Service OK again: #{service}" }
        # in development, services are stopped and started all the time
        return if DEVELOPMENT
        mail_subject = if new_problems.empty?
            "Dashboard: wieder in Ordnung (#{resolved.join(', ')})"
        else
            "Dashboard: Problem mit #{new_problems.keys.join(', ')}"
        end
        mail_body = StringIO.open do |io|
            io.puts "<p>Hallo!</p>"
            unless new_problems.empty?
                io.puts "<p>Bei folgenden Diensten des Dashboards gibt es ein Problem:</p><ul>"
                new_problems.each_pair { |service, reason| io.puts "<li><b>#{service}</b>: #{CGI.escapeHTML(reason)}</li>" }
                io.puts "</ul>"
            end
            unless resolved.empty?
                io.puts "<p>Wieder in Ordnung: #{resolved.join(', ')}</p>"
            end
            io.puts "<p>Übersicht: #{WEB_ROOT}/dienste</p>"
            io.string
        end
        deliver_mail do
            to WEBSITE_MAINTAINER_EMAIL
            from SMTP_FROM
            subject mail_subject
            mail_body
        end
    end

    # Table of the services' heartbeats for /dienste (admins only).
    def print_service_status
        require_admin!
        statuses = ServiceStatus.read_all
        problems = ServiceStatus.problems(statuses)
        now = Time.now.to_i
        ago = lambda do |t|
            s = now - t.to_i
            s < 120 ? "vor #{s} s" : (s < 7200 ? "vor #{s / 60} min" : "vor #{s / 3600} h")
        end
        StringIO.open do |io|
            if statuses.empty?
                io.puts "<p class='text-muted'>Noch keine Rückmeldungen.</p>"
                next io.string
            end
            io.puts "<div class='table-responsive'><table class='table table-sm' data-testid='service-status'>"
            io.puts "<thead><tr><th>Dienst</th><th>Zustand</th><th>Letzte Rückmeldung</th><th>Läuft seit</th><th>Überwachte Threads</th></tr></thead><tbody>"
            statuses.each do |s|
                problem = problems[s['service']]
                state = problem ? "<span class='badge badge-danger'>#{CGI.escapeHTML(problem)}</span>" : "<span class='badge badge-success'>in Ordnung</span>"
                io.puts "<tr data-service='#{CGI.escapeHTML(s['service'].to_s)}'>"
                io.puts "<td><b>#{CGI.escapeHTML(s['service'].to_s)}</b></td><td>#{state}</td>"
                io.puts "<td>#{s['time'].to_i > 0 ? ago.call(s['time']) : '–'}</td>"
                io.puts "<td>#{s['started'] ? Time.at(s['started']).strftime('%d.%m.%Y %H:%M') : '–'}</td>"
                io.puts "<td>#{CGI.escapeHTML((s['threads'] || []).join(', '))}</td></tr>"
            end
            io.puts "</tbody></table></div>"
            io.string
        end
    end

    def self.compile_files(key, mimetype, paths)
        @@compiled_files[key] ||= {:timestamp => nil, :content => nil}

        latest_file_timestamp = paths.map do |path|
            File.mtime(File.join('/static', path))
        end.max

        if @@compiled_files[key][:timestamp].nil? || @@compiled_files[key][:timestamp] < latest_file_timestamp
            @@compiled_files[key][:content] = StringIO.open do |io|
                paths.each do |path|
                    io.puts File.read(File.join('/static', path))
                end
                io.string
            end
            @@compiled_files[key][:sha1] = Digest::SHA1.hexdigest(@@compiled_files[key][:content])[0, 16]
            @@compiled_files[key][:timestamp] = latest_file_timestamp
        end
    end

    def self.refresh_bib_data()
        begin
            now = Time.now.to_i
            return if now - @@bib_summoned_books_last_ts < 60 * (DEVELOPMENT ? 1 : 60)
            @@bib_summoned_books_last_ts = now
            @@bib_summoned_books = {}
            debug "Refreshing bib data..."
            url = "#{BIB_HOST}/api/get_summoned_books"
            res = Curl.get(url) do |http|
                payload = {:exp => Time.now.to_i + 60, :email => 'timetable'}
                http.headers['X-JWT'] = JWT.encode(payload, JWT_APPKEY_BIB, "HS256")
            end
            raise 'oops' if res.response_code != 200
            @@bib_summoned_books = JSON.parse(res.body)

            @@bib_unconfirmed_books = {}
            url = "#{BIB_HOST}/api/get_unconfirmed_books"
            res = Curl.get(url) do |http|
                payload = {:exp => Time.now.to_i + 60, :email => 'timetable'}
                http.headers['X-JWT'] = JWT.encode(payload, JWT_APPKEY_BIB, "HS256")
            end
            raise 'oops' if res.response_code != 200
            @@bib_unconfirmed_books = JSON.parse(res.body)
            # debug @@bib_summoned_books.to_yaml
        rescue StandardError => e
            debug e
        end
    end

    def self.compile_js()
        files = [
            '/include/jquery/jquery-3.6.1.min.js',
            '/include/jquery-ui/jquery-ui.min.js',
            '/include/popper.js/popper.min.js',
            '/include/bootstrap/bootstrap.min.js',
            '/include/fullcalendar/main.min.js',
            '/include/fullcalendar/de.js',
            '/include/pako/pako_inflate.min.js',
            '/include/bootstrap4-toggle/bootstrap4-toggle.min.js',
            '/include/summernote/summernote-bs4.min.js',
            '/include/summernote/summernote-de-DE.min.js',
            '/include/clipboard/clipboard.min.js',
            '/include/moment/moment-with-locales.min.js',
            '/include/dropzone/dropzone.min.js',
            '/include/chart.js/Chart.min.js',
            '/include/jszip/dist/jszip.min.js',
            '/include/flowbite/flowbite.js',
            '/code.js',
            '/include/zxing.min.js',
            '/barcode-widget.js',
            '/sound.js',
            '/include/howler.core.min.js',
            '/sortable-table.js',
            '/include/print.min.js',
            '/include/odometer.min.js',
            '/include/zoom.min.js',
            '/include/turn.min.js',
            '/include/scissor.min.js',
            '/include/hash.js',
            '/include/typewriter.js',
            '/include/bootstrap-autocomplete.min.js',
        ]

        self.compile_files(:js, 'application/javascript', files)
        FileUtils::rm_rf('/gen/js/')
        FileUtils::mkpath('/gen/js/')
        File.open("/gen/js/compiled-#{@@compiled_files[:js][:sha1]}.js", 'w') do |f|
            f.print(@@compiled_files[:js][:content])
        end
    end

    def self.compile_css()
        files = [
            '/include/flowbite/flowbite.min.css',
            '/include/bootstrap/bootstrap.min.css',
            '/include/summernote/summernote-bs4.min.css',
            '/include/fullcalendar/main.min.css',
            '/include/bootstrap4-toggle/bootstrap4-toggle.min.css',
            '/include/dropzone/dropzone.min.css',
            '/include/chart.js/Chart.min.css',
            '/styles.css',
            '/cling.css',
            '/include/print.min.css',
            '/include/odometer-theme-default.css',
        ]

        self.compile_files(:css, 'text/css', files)
        FileUtils::rm_rf('/gen/css/')
        FileUtils::mkpath('/gen/css/')
        File.open("/gen/css/compiled-#{@@compiled_files[:css][:sha1]}.css", 'w') do |f|
            f.print(@@compiled_files[:css][:content])
        end
    end

    configure do
        setup = SetupDatabase.new()
        setup.wait_for_neo4j()
        begin
            STDERR.puts "Reading SSO private key..."
            ES256_PRIVATE_KEY = OpenSSL::PKey::EC.new(File.read("/internal/sso-keys/sso_private.pem"))
        rescue
            STDERR.puts "WARNING: Could not read SSO private key!"
        end
        @@renderer = BackgroundRenderer.new
        # remembered before reading, so a change while starting isn't lost
        @@data_version = DataVersion.read
        @@data_schueler_path = Parser.schueler_path
        # who is abroad today: back on their return date by itself
        @@data_abroad = Parser.abroad_now.keys.sort
        @@data_loaded_at = Time.now
        self.collect_data() unless defined?(SKIP_COLLECT_DATA) && SKIP_COLLECT_DATA
        # long-running services start again when the data changes or another
        # dated student list becomes current (not scripts run with
        # ./config.rb exec)
        if ENV['DASHBOARD_SERVICE'] && ['puma', 'rackup'].include?(File.basename($0)) && DataVersion.restarts?
            DataVersion.watch(@@data_version, state: -> { [Parser.schueler_path, Parser.abroad_now.keys.sort] },
                              known_state: [@@data_schueler_path, @@data_abroad]) { DataVersion.restart! }
        end
        @@ws_clients = {}
        @@color_scheme_info = {}
        @@compiled_files = {}
        debug "DASHBOARD_SERVICE: #{ENV['DASHBOARD_SERVICE']}"
        debug "File.basename($0): #{File.basename($0)}"
        if ENV['DASHBOARD_SERVICE'] == 'ruby' && ['pry.rb', 'puma', 'rackup'].include?(File.basename($0))
            setup.setup(self)
            COLOR_SCHEME_COLORS.each do |entry|
                @@color_scheme_info[entry[0]] = [entry[1], entry[2]]
            end
            @@color_scheme_colors = COLOR_SCHEME_COLORS
            @@standard_color_scheme = STANDARD_COLOR_SCHEME
            @@color_scheme_colors.map! do |s|
                ['#' + s[0][1, 6], '#' + s[0][7, 6], '#' + s[0][13, 6], s[1], s[0][0], s[2]]
            end
            COLOR_SCHEME_COLORS.each do |palette|
                @@renderer.render(palette)
            end
            rows = $neo4j.neo4j_query(<<~END_OF_QUERY).map { |x| x['u.color_scheme'] }
                MATCH (u:User)
                WHERE u.color_scheme IS NOT NULL
                RETURN u.color_scheme;
            END_OF_QUERY
            missing_color_schemes = Set.new(rows.map { |x| x[1, 18]} )
            missing_color_schemes = missing_color_schemes.map do |x|
                ["##{x[0, 6]}", "##{x[6, 6]}", "##{x[12, 6]}"]
            end
            missing_color_schemes = missing_color_schemes.to_a.sort
            missing_color_schemes.each do |palette|
                @@renderer.render(palette)
            end

            # Looks for static/errors/neustart.html, which nginx shows while
            # we're restarting: the same light schemes logged-out visitors
            # get from pick_random_color_scheme.
            begin
                looks = @@color_scheme_colors.reject { |s| s[4] == 'd' || s[1] == '#ff0040' }.map do |s|
                    scheme = "l#{s[0, 3].join('').gsub('#', '')}0"
                    ext = File.exist?("/gen/bg/bg-#{scheme}.jpg") ? 'jpg' : 'svg'
                    { :scheme => scheme, :bg => "/gen/bg/bg-#{scheme}.#{ext}" }
                end
                File.write('/gen/bg/neustart-looks.json.tmp', looks.to_json)
                File.rename('/gen/bg/neustart-looks.json.tmp', '/gen/bg/neustart-looks.json')
            rescue StandardError => e
                STDERR.puts e
            end

            begin
                http = Net::HTTP.new('image_bot', 8080)
                response = http.request(Net::HTTP::Get.new("/api/update_all"))
            rescue StandardError => e
                STDERR.puts e
            end

            self.refresh_bib_data()

            self.compile_js()
            self.compile_css()
            self.determine_lehrmittelverein_state_for_all()
            # STDERR.puts @@color_scheme_info.to_yaml
            self.start_service_watchdog()
            self.start_lernapp_poller()
            begin
                # hosts.txt and permissions.map as the registrations say
                self.lernapp_write_host_files()
            rescue StandardError => e
                STDERR.puts "Lern-Apps host files: #{e.class}: #{e}"
            end
        end

        if ['puma', 'rackup'].include?(File.basename($0))
            debug('Server is up and running!')
        end
        if ENV['DASHBOARD_SERVICE'] == 'ruby' && File.basename($0) == 'pry.rb'
            binding.pry
        end
    end

    def test_request_parameter(data, key, options)
        type = ((options[:types] || {})[key]) || String
        assert(data[key.to_s].is_a?(type), "#{key.to_s} is a #{type}")
        if type == String
            assert(data[key.to_s].size <= (options[:max_value_lengths][key] || options[:max_string_length]), 'too_much_data')
        end
    end

    def parse_request_data(options = {})
        options[:max_body_length] ||= 512
        options[:max_string_length] ||= 512
        options[:required_keys] ||= []
        options[:optional_keys] ||= []
        options[:max_value_lengths] ||= {}
        data_str = request.body.read(options[:max_body_length]).to_s
        # if @session_user
        #     unless ['/api/send_message', '/api/update_message', '/api/submit_poll_run'].include?(request.path)
        #         begin
        #             ip_short = request.ip.to_s.split('.').map { |x| sprintf('%02x', x.to_i) }.join('')
        #             STDERR.puts sprintf("%s [%s] [%s] %s %s", DateTime.now.strftime('%Y-%m-%d %H:%M:%S'), ip_short, @session_user[:nc_login], request.path, data_str)
        #         rescue
        #         end
        #     end
        # end
#         debug data_str
        @latest_request_body = data_str.dup
        begin
            assert(data_str.is_a? String)
            assert(data_str.size < options[:max_body_length], 'too_much_data')
            data = JSON::parse(data_str)
            @latest_request_body_parsed = data.dup
            result = {}
            options[:required_keys].each do |key|
                assert(data.include?(key.to_s))
                test_request_parameter(data, key, options)
                result[key.to_sym] = data[key.to_s]
            end
            options[:optional_keys].each do |key|
                if data.include?(key.to_s)
                    test_request_parameter(data, key, options)
                    result[key.to_sym] = data[key.to_s]
                end
            end
            result
        rescue
            debug "Request was:"
            debug data_str
            raise
        end
    end

    def session_user_has_streaming_button?
        return false unless PROVIDE_CLASS_STREAM
        return false unless user_logged_in?
        return false if teacher_logged_in?
        return false if class_stream_link_for_session_user.nil?
        return false unless @session_user[:homeschooling]
        return true
    end

    def class_stream_link_for_session_user
        require_user!
        if PROVIDE_CLASS_STREAM && schueler_logged_in? && (!['11', '12'].include?(@session_user[:klasse]))
            "/jitsi/Klassenstreaming#{@session_user[:klasse]}"
        else
            nil
        end
    end

    def redirect_on_error(&block)
        begin
            yield
        rescue
            redirect "#{WEB_ROOT}/", 302
            raise 'redirected'
        end
    end

    # Cross-origin requests that a browser may send with the session cookie
    # and that are wanted anyway: path => allowed origins.
    CROSS_ORIGIN_POSTS = {
        '/api/get_current_jitsi_users_for_presence_token' => defined?(JITSI_HOST) ? ["https://#{JITSI_HOST}"] : [],
    }

    # Requests that change something have to come from the dashboard's own
    # pages. SameSite=Lax sends the session cookie along from every subdomain
    # of the school's domain, so check where a browser request comes from:
    # its Origin header, or Sec-Fetch-Site where a browser sends no Origin.
    # Programs without a browser (bots, other servers) send neither and pass –
    # they don't carry anybody's browser cookies.
    def foreign_browser_request?
        return false if request.get? || request.head? || request.options?
        # the Lern-Apps' interface: called from the apps' own addresses, with
        # a bearer token and never with the session (include/lernapps.rb)
        return false if request.path.start_with?('/api/lernapp/v1/')
        origin = request.env['HTTP_ORIGIN']
        if origin
            return false if (CROSS_ORIGIN_POSTS[request.path] || []).include?(origin)
            origin_host = (URI.parse(origin).host rescue nil)
            return true if origin_host.nil?
            own_hosts = [request.host, (URI.parse(WEB_ROOT).host rescue nil)].compact.map(&:downcase)
            return !own_hosts.include?(origin_host.downcase)
        end
        site = request.env['HTTP_SEC_FETCH_SITE']
        !(site.nil? || ['same-origin', 'none'].include?(site))
    end

    before '*' do
        if foreign_browser_request?
            debug "Refused #{request.request_method} #{request.path} from another site (#{request.env['HTTP_ORIGIN'] || request.env['HTTP_SEC_FETCH_SITE']})"
            halt 403, 'Forbidden'
        end
        if DEVELOPMENT
            # reload on every request; silence the "already initialized
            # constant" warnings this causes
            warn_level = $VERBOSE
            $VERBOSE = nil
            Kernel.send(:load, '/app/fragments/fragments.rb')
            Kernel.send(:load, '/data/config.rb')
            Kernel.send(:load, '/data/lab8/config.rb')
            Kernel.send(:load, '/data/lab9/config.rb')
            Kernel.send(:load, '/data/phishing/config.rb')
            Kernel.send(:load, '/data/pk5/config.rb')
            Kernel.send(:load, '/data/projekte/config.rb')
            Kernel.send(:load, '/data/zeugnisse/config.rb')
            $VERBOSE = warn_level
        end
        if DEVELOPMENT && request.path[0, 5] != '/api/'
            self.class.compile_js()
            self.class.compile_css()
        end

        @latest_request_body = nil
        @latest_request_body_parsed = nil

        self.class.refresh_bib_data()

        @session_device = nil
        @session_device_token = nil
        token, plain = host_cookie_with_origin('device_token')
        unless token.nil?
            if (token.is_a? String) && (token =~ /^[0-9A-Za-z,]+$/)
                results = neo4j_query(<<~END_OF_QUERY, :token => token, :today => Date.today.to_s).to_a
                    MATCH (s:DeviceToken {token: $token})
                    SET s.last_access = $today
                    RETURN s;
                END_OF_QUERY
                if results.size == 1
                    @session_device = results.first['s'][:device]
                    @session_device_token = token
                    set_host_cookie('device_token', token) if plain
                end
            end
        end

        # before any API request, determine currently logged in user via the provided session ID
        @session_user = nil
        @used_session = nil
        sid, plain = host_cookie_with_origin('sid')
        unless sid.nil?
            set_host_cookie('sid', sid) if plain && sid =~ /\A[0-9A-Za-z,]+\z/
            if (sid.is_a? String) && (sid =~ /^[0-9A-Za-z,]+$/)
                first_sid = sid.split(',').first
                if first_sid =~ /^[0-9A-Za-z]+$/
                    results = neo4j_query(<<~END_OF_QUERY, :sid => first_sid, :today => Date.today.to_s).to_a
                        MATCH (s:Session {sid: $sid})-[:BELONGS_TO]->(u:User)
                        SET u.last_access = $today
                        SET s.last_access = $today
                        RETURN s, u;
                    END_OF_QUERY
                    if results.size == 1
                        begin
                            session = results.first['s']
                            if session[:tied_to_device_token]
                                assert(session[:tied_to_device_token] == @session_device_token)
                            end
                            session_expiry = session[:expires]
                            if DateTime.parse(session_expiry) > DateTime.now
                                @used_session = session.to_h
                                @used_session[:method] ||= 'email'
                                email = results.first['u'][:email]
                                if email == "tablet@#{SCHUL_MAIL_DOMAIN}"
                                    if @@tablets_which_are_lehrer_tablets.include?(session[:tablet_id])
                                        email = "lehrer.tablet@#{SCHUL_MAIL_DOMAIN}"
                                    else
                                        @session_user = {
                                            :email => email,
                                            :is_tablet => true,
                                            :tablet_type => :specific,
                                            :tablet_id => session[:tablet_id],
                                            :color_scheme => 'la2c6e80d60aea2c6e80',
                                            :can_see_all_timetables => false,
                                            :teacher => false,
                                            :id => @@klassen_id[@@tablets[session[:tablet_id]][:klassen_stream]]
                                        }
                                    end
                                end
                                if email == "lehrer.tablet@#{SCHUL_MAIL_DOMAIN}"
                                    @session_user = {
                                        :email => email,
                                        :is_tablet => true,
                                        :tablet_id => session[:tablet_id],
                                        :tablet_type => :teacher,
                                        :color_scheme => 'lfcbf499e0001eeba30',
                                        :can_see_all_timetables => true,
                                        :teacher => true
                                    }
                                elsif email == "kurs.tablet@#{SCHUL_MAIL_DOMAIN}"
                                    @session_user = {
                                        :email => email,
                                        :is_tablet => true,
                                        :tablet_id => session[:tablet_id],
                                        :tablet_type => :kurs,
                                        :color_scheme => 'la86fd07638a15a2b7a',
                                        :can_see_all_timetables => false,
                                        :teacher => false,
                                        :shorthands => session[:shorthands] || []
                                    }
                                elsif email == "klassenraum@#{SCHUL_MAIL_DOMAIN}"
                                    @session_user = {
                                        :email => email,
                                        :is_tablet => true,
                                        :tablet_id => session[:tablet_id],
                                        :tablet_type => :klassenraum,
                                        :color_scheme => 'l7146749f6976cc8b79',
                                        :can_see_all_timetables => false,
                                        :teacher => false,
                                    }
                                elsif email == "monitor@#{SCHUL_MAIL_DOMAIN}"
                                    @session_user = {
                                        :email => email,
                                        :is_monitor => true,
                                        :teacher => false,
                                    }
                                elsif email == "monitor-sek@#{SCHUL_MAIL_DOMAIN}"
                                    @session_user = {
                                        :email => email,
                                        :is_monitor => true,
                                        :teacher => false,
                                    }
                                elsif email == "monitor-lz@#{SCHUL_MAIL_DOMAIN}"
                                    @session_user = {
                                        :email => email,
                                        :is_monitor => true,
                                        :teacher => false,
                                    }
                                elsif email == "monitor-silentium@#{SCHUL_MAIL_DOMAIN}"
                                    @session_user = {
                                        :email => email,
                                        :is_monitor => true,
                                        :teacher => false,
                                    }
                                elsif email != "tablet@#{SCHUL_MAIL_DOMAIN}"
                                    @session_user = @@user_info[email].dup
                                    if @session_user
                                        @session_user[:font] = results.first['u'][:font]
                                        @session_user[:color_scheme] = results.first['u'][:color_scheme]
                                        @session_user[:new_design] = results.first['u'][:new_design]
                                        @session_user[:ui_vividness] = results.first['u'][:ui_vividness]
                                        @session_user[:subject_colours] = results.first['u'][:subject_colours]
                                        @session_user[:problem_hint_seen] = results.first['u'][:problem_hint_seen]
                                        @session_user[:ui_font] = results.first['u'][:ui_font]
                                        # light, dark or auto (the device's setting, which the
                                        # browser keeps in a cookie: preview.js / _template.html)
                                        @session_user[:dark_mode] = Main.dark_mode_of(results.first['u'])
                                        @session_user[:dark] = Main.effective_dark(@session_user[:dark_mode], request.cookies[PREFERS_DARK_COOKIE])
                                        @session_user[:hue] = results.first['u'][:hue]
                                        @session_user[:saturation] = results.first['u'][:saturation]
                                        @session_user[:brightness] = results.first['u'][:brightness]
                                        @session_user[:contrast] = results.first['u'][:contrast]
                                        @session_user[:sepia] = results.first['u'][:sepia]
                                        @session_user[:analog] = results.first['u'][:analog]
                                        # if DEVELOPMENT || Date.today.strftime('%Y-%m-%d') == '2024-03-20'
                                        #     @session_user[:dark] = true
                                        #     @session_user[:color_scheme][0] = 'd'
                                        # end
                                        @session_user[:recognize_stats_public] = results.first['u'][:recognize_stats_public]
                                        @session_user[:ical_token] = results.first['u'][:ical_token]
                                        @session_user[:otp_token] = results.first['u'][:otp_token]
                                        @session_user[:otp_token_changed] = results.first['u'][:otp_token_changed] || '2023-02-02'
                                        @session_user[:telephone_number] = results.first['u'][:telephone_number]
                                        @session_user[:telephone_number_changed] = results.first['u'][:telephone_number_changed] || '2023-02-02'
                                        @session_user[:homeschooling] = results.first['u'][:homeschooling]
                                        @session_user[:group2] = results.first['u'][:group2] || 'A'
                                        @session_user[:group_af] = results.first['u'][:group_af] || ''
                                        @session_user[:group_ft] = results.first['u'][:group_ft] || ''
                                        @session_user[:user_agent] = results.first['s'][:user_agent]
                                        @session_user[:ip] = request.ip
                                        @session_user[:force_2fa_exception_deadline] = results.first['u'][:force_2fa_exception_deadline] || 0
                                    end
                                end
                            end
                        rescue
                            # something went wrong, delete the session
                            results = neo4j_query(<<~END_OF_QUERY, :sid => first_sid).to_a
                                MATCH (s:Session {sid: $sid})
                                DETACH DELETE s;
                            END_OF_QUERY
                        end
                    end
                end
            end
        end
        if @session_user
            @session_user[:roles] ||= Set.new()
        end
        if @session_user && dashboard_sso_needs_refresh?
            issue_dashboard_sso_cookie!
        end
        # A page belongs to whoever it was loaded for, and its requests say so
        # (X-Dashboard-User, code.js). After a login as someone else in
        # another tab, the cookie's first session is theirs: the old tab must
        # neither get their data in the background nor change anything in
        # their name.
        expected = request.env['HTTP_X_DASHBOARD_USER']
        if expected && !expected.empty? && request.path.start_with?('/api/') && expected != Main.session_user_tag(@session_user)
            # (the body as every API answer: after '/api/*' writes @respond_hash)
            respond(:error => 'wrong_user', :logged_in => !@session_user.nil?)
            content_type :json
            halt 409
        end
        debug "[#{(@session_user || {})[:nc_login] || (@session_user || {})[:email] || 'anon'}] #{request.request_method} #{request.path}"
    end


    get "/.well-known/sso_public_key.pem" do
        content_type "text/plain"
        File.read("/internal/sso-keys/sso_public.pem")
    end

    def base64url(bin)
        Base64.urlsafe_encode64(bin).delete("=")
    end

    def load_es256_jwks
        pub = OpenSSL::PKey::EC.new(File.read("/internal/sso-keys/sso_public.pem"))
        point = pub.public_key

        # Convert EC point → uncompressed format → extract x and y
        bn = point.to_bn
        raw = bn.to_s(2).bytes
        raw.shift  # remove 0x04 prefix

        x = raw[0, 32].pack("C*")
        y = raw[32, 32].pack("C*")

        {
            keys: [
                {
                    kty: "EC",
                    crv: "P-256",
                    alg: "ES256",
                    use: "sig",
                    kid: "2025-01",  # match the kid in your JWT header
                    x: base64url(x),
                    y: base64url(y)
                }
            ]
        }
    end

    get "/.well-known/jwks.json" do
        content_type "application/json"
        load_es256_jwks.to_json
    end

    def cookie_domain
        uri = URI(WEB_ROOT)
        host = uri.host

        # Localhost cannot have a Domain attribute
        return nil if host == "localhost"

        # If it's already a subdomain (e.g. dashboard.gymnasiumsteglitz.de)
        # you want the parent domain:
        #   .gymnasiumsteglitz.de
        parts = host.split(".")
        return nil if parts.length < 2  # weird cases like "server" without TLD

        # Top-level domain = last two (or more if needed)
        # gymnasiumsteglitz.de → 2 parts
        # co.uk domain? You can adapt, but not needed here.
        base_domain = parts.last(2).join(".")

        ".#{base_domain}"
    end

    # The dashboard's own cookies (session, device, look) carry the __Host-
    # prefix outside development: the browser keeps them for this host only,
    # Secure, for Path=/ and without Domain. Development runs over plain
    # http and keeps the plain names.
    #
    # Until HOST_COOKIE_TRANSITION_UNTIL the plain name is still read when
    # the prefixed one is missing (cookies set before the change), and
    # replaced: nobody has to log in again.
    HOST_COOKIE_TRANSITION_UNTIL = Date.new(2027, 3, 1)

    def self.host_cookie_name(name)
        DEVELOPMENT ? name : "__Host-#{name}"
    end

    # the value of the dashboard's cookie, and whether it came under the
    # plain name (to be replaced)
    def host_cookie_with_origin(name)
        prefixed = Main.host_cookie_name(name)
        return [request.cookies[prefixed], false] if request.cookies.include?(prefixed) || prefixed == name
        return [nil, false] unless Date.today < HOST_COOKIE_TRANSITION_UNTIL
        value = request.cookies[name]
        [value, !value.nil?]
    end

    def host_cookie(name)
        host_cookie_with_origin(name).first
    end

    def set_host_cookie(name, value, expires: Time.new + COOKIE_EXPIRY_TIME)
        response.set_cookie(Main.host_cookie_name(name),
                            :value => value,
                            :expires => expires,
                            :path => '/',
                            :httponly => true,
                            :same_site => :lax,
                            :secure => DEVELOPMENT ? false : true)
        drop_plain_host_cookie(name)
    end

    def delete_host_cookie(name)
        response.delete_cookie(Main.host_cookie_name(name), :path => '/', :secure => !DEVELOPMENT)
        drop_plain_host_cookie(name)
    end

    # the cookie under its plain name, from before the prefix
    def drop_plain_host_cookie(name)
        return if Main.host_cookie_name(name) == name || !request.cookies.include?(name)
        response.delete_cookie(name, :path => '/')
    end

    get "/sso/refresh" do
        return_to = params["return_to"] || "/"

        return_to = nil unless return_to.start_with?("https://sv.gymnasiumsteglitz.de/", "https://dashboard.gymnasiumsteglitz.de/")

        if @session_user.nil?
            # redirect to your normal login flow; preserve return_to
            if return_to.nil?
                redirect "/login"
            else
                redirect "/login?return_to=#{Rack::Utils.escape(return_to)}"
            end
        end

        issue_dashboard_sso_cookie!
        redirect return_to
    end

    after '*' do
        cleanup_neo4j()
    end

    after '/api/*' do
        if @respond_content
            response.body = @respond_content
            response.headers['Content-Type'] = @respond_mimetype
            if @respond_filename
                response.headers['Content-Disposition'] = "attachment; filename=\"#{@respond_filename}\""
            end
        else
            @respond_hash ||= {}
            response.body = @respond_hash.to_json
            if DEVELOPMENT
                STDERR.puts "#{request.path} => #{@respond_hash.to_json}"
            end
        end
    end

    def respond(hash = {})
        @respond_hash = hash
    end

    def respond_raw_with_mimetype(content, mimetype)
        @respond_content = content
        @respond_mimetype = mimetype
    end

    def respond_raw_with_mimetype_and_filename(content, mimetype, filename)
        @respond_content = content
        @respond_mimetype = mimetype
        @respond_filename = filename
    end

    def htmlentities(s)
        @html_entities_coder ||= HTMLEntities.new
        @html_entities_coder.encode(s)
    end

    post '/api/reset_nc_password' do
        require_user!
        ocs = DashboardNextcloud.admin
        result = ocs.user.update(@session_user[:nc_login], 'password', @session_user[:initial_nc_password])
        # the client raises nothing when Nextcloud refuses – check the answer
        meta = result.respond_to?(:meta) ? (result.meta || {}) : {}
        if meta['status'] == 'ok'
            respond(:ok => 'yay')
        else
            debug "Nextcloud password reset for #{@session_user[:nc_login]} refused: #{meta['statuscode']} #{meta['message']}"
            respond(:error => 'nextcloud_refused')
        end
    end

    post '/api/parse_markdown' do
        require_user_who_can_manage_news!
        data = parse_request_data(:required_keys => [:markdown],
                                  :max_body_length => 64 * 1024,
                                  :max_string_length => 64 * 1024)
        respond(:html => parse_markdown(data[:markdown]))
    end

    def trigger_update(which)
        begin
            http = Net::HTTP.new('timetable', 8080)
            response = http.request(Net::HTTP::Get.new("/api/update/#{which}"))
        rescue StandardError => e
            STDERR.puts e
        end
    end

    def trigger_stats_update(which)
        begin
            http = Net::HTTP.new('stats_bot', 8080)
            response = http.request(Net::HTTP::Get.new("/api/update/#{which}"))
        rescue StandardError => e
            STDERR.puts e
        end
    end

    def trigger_update_images()
        begin
            http = Net::HTTP.new('image_bot', 8080)
            response = http.request(Net::HTTP::Get.new("/api/update_all"))
        rescue StandardError => e
            STDERR.puts e
        end
    end

    def trigger_send_invites()
        begin
            http = Net::HTTP.new('invitation_bot', 8080)
            response = http.request(Net::HTTP::Get.new("/api/send_invites"))
        rescue StandardError => e
            STDERR.puts e
        end
    end

    # returns 0 if before Dec 1
    # returns 1 .. 24 if in range
    # returns 24 if Dec 25 .. 31
    def advents_calendar_date_today()
        date = DateTime.now.to_s[0, 10]
        # if DEVELOPMENT
            # date = '2021-12-24'
        # end
        return 0 if date < '2021-12-01'
        return 0 if date > '2021-12-31'
        day = date[8, 2].to_i
        day = 24 if day > 24
        return day
    end

    def nav_items(primary_color, now, new_messages_count)
        if tablet_logged_in?
            tablet_id = @session_user[:tablet_id]
            tablet = @@tablets[tablet_id] || {}
            tablet_id_span = "<span class='tablet-id-indicator' style='background-color: #{tablet[:bg_color]}; color: #{tablet[:fg_color]}'>#{tablet_id}</span>"
            if teacher_tablet_logged_in?
                return "<div style='margin-right: 15px;'><b>Lehrer-Tablet-Modus</b>#{tablet_id_span}</div>"
            elsif kurs_tablet_logged_in?
                return "<div style='margin-right: 15px;'><b>Kurs-Tablet-Modus</b>#{tablet_id_span}</div>"
            elsif klassenraum_logged_in?
                return "<div style='margin-right: 15px;'><b>Klassenraum-Modus</b>#{tablet_id_span}</div>"
            elsif tablet_logged_in?
                description = ''
                if tablet[:klassen_stream]
                    description = " (Klassenstreaming #{tablet[:klassen_stream]})"
                end
                if @session_user[:tablet_type] == :bib_mobile
                    return ""
                else
                    return "<div style='margin-right: 15px;'><b>Tablet-Modus</b>#{description}#{tablet_id_span}</div>"
                end
            end
        end
        if monitor_logged_in?
            return ''
        end
        StringIO.open do |io|
            new_messages_count_s = nil
            nav_items = []
            if user_logged_in?
                unless external_user_logged_in?
                    # the new design: a badge with what is open (include/start_todo.rb)
                    nav_items << ['/', 'Stundenplan', 'ti ti-calendar']
                end
                if teacher_logged_in?
                    nav_items << :kurse
                    nav_items << :directory
                end
                if user_with_role_logged_in?(:can_receive_messages)
                    nav_items << :messages
                end
                if user_is_eligible_for_tresor?
                    nav_items << :tresor
                end
                # the typing trainer (include/typing.rb) for who has the role
                # (teachers may open /typing without it, but get no entry)
                if user_with_role_logged_in?(:can_use_typing)
                    nav_items << ['/typing', 'Tipptrainer', 'ti ti-keyboard']
                end
                # if schueler_logged_in? && @session_user[:klassenstufe] <= 6
                #     nav_items << ['/mittagessen', 'Mittagessen', 'ti ti-tools-kitchen-2']
                # end
                if admin_logged_in? || user_who_can_upload_files_logged_in? || user_who_can_manage_news_logged_in? || user_who_can_manage_monitors_logged_in? || user_who_can_manage_tablets_logged_in? || user_with_role_logged_in?(:developer) || user_with_role_logged_in?(:can_manage_data) || user_with_role_logged_in?(:can_manage_timetable) || user_with_role_logged_in?(:can_approve_lernapps)
                    nav_items << :admin
                end
                if (schueler_logged_in? && @session_user[:klasse] == PK5_CURRENT_KLASSE)
                    nav_items << :pk5
                end
                if schueler_logged_in?
                    # if email_is_eligible_for_lab8?(@@user_info, @session_user[:email])
                    #     nav_items << :lab8
                    # end
                    # if email_is_eligible_for_lab9?(@@user_info, @session_user[:email])
                    #     nav_items << :lab9
                    # end
                    if email_is_projekttage_organizer?(@@user_info, @session_user[:email])
                        nav_items << :projekttage
                    elsif projekttage_phase() >= 2 && @session_user[:klassenstufe] < 10
                        nav_items << :projekttage
                    end
                end
                if user_who_can_use_aula_logged_in?
                    nav_items << :aula
                end
                if user_who_can_report_tech_problems_logged_in?
                    unless admin_logged_in?
                        nav_items << :techteam
                    end
                end
                if running_phishing_training?
                    nav_items << :phishing
                end
                # nav_items << :advent_calendar #if advents_calendar_date_today > 0
                # second to last, right before the profile menu
                # a problem to report, for everyone (include/problem_report.rb)
                nav_items << :problem_report
                nav_items << :quick_search if teacher_logged_in?
                nav_items << :profile
                if user_with_role_logged_in?(:can_receive_messages)
                    new_messages_count_s = new_messages_count.to_s
                    new_messages_count_s = '99+' if new_messages_count > 99
                    # always there (hidden when 0), so pages can update it
                    io.puts "<a href='/messages' class='new-messages-indicator-mini'#{new_messages_count > 0 ? '' : ' hidden'}><i class='ti ti-message' style='color: #{primary_color};'></i><span>#{new_messages_count > 0 ? new_messages_count_s : ''}</span></a>"
                end
                if teacher_logged_in?
                    # on phones, code.js moves the search here, outside the collapsed menu
                    io.puts "<ul class='navbar-nav nav-quick-search-nav'></ul>"
                end
            else
                nav_items << ['/hilfe', 'Hilfe', 'ti ti-help-circle']
                nav_items << ['/', 'Anmelden', 'ti ti-login']
            end
            return nil if nav_items.empty?
            io.puts "<button class='navbar-toggler' type='button' data-toggle='collapse' data-target='#navbarTogglerDemo02' aria-controls='navbarTogglerDemo02' aria-expanded='false' aria-label='Toggle navigation'>"
            io.puts "<span class='navbar-toggler-icon'></span>"
            io.puts "</button>"
            io.puts "<div class='collapse navbar-collapse my-0 flex-grow-0' id='navbarTogglerDemo02'>"
            io.puts "<ul class='navbar-nav mr-auto'>"
            nav_items.each do |x|
                if x == :admin
                    io.puts "<li class='nav-item dropdown'>"
                    io.puts "<a class='nav-link nav-icon dropdown-toggle' href='#' id='navbarDropdownAdmin' role='button' data-toggle='dropdown' aria-haspopup='true' aria-expanded='false'>"
                    io.puts "<div class='icon'><i class='ti ti-tool'></i></div>Administration"
                    io.puts "</a>"
                    io.puts "<div class='dropdown-menu dropdown-menu-right' aria-labelledby='navbarDropdownAdmin'>"
                    printed_something = false
                    if user_who_can_manage_news_logged_in?
                        io.puts "<a class='dropdown-item nav-icon' href='/manage_news'><div class='icon'><i class='ti ti-news'></i></div><span class='label'>News verwalten</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/manage_calendar'><div class='icon'><i class='ti ti-calendar'></i></div><span class='label'>Termine verwalten</span></a>"
                        printed_something = true
                    end
                    if user_who_can_upload_files_logged_in?
                        io.puts "<div class='dropdown-divider'></div>" if printed_something
                        io.puts "<a class='dropdown-item nav-icon' href='/upload_images'><div class='icon'><i class='ti ti-photo'></i></div><span class='label'>Bilder hochladen</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/upload_files'><div class='icon'><i class='ti ti-file-type-pdf'></i></div><span class='label'>Dateien hochladen</span></a>"
                        printed_something = true
                    end
                    if user_who_can_manage_monitors_logged_in?
                        io.puts "<div class='dropdown-divider'></div>" if printed_something
                        io.puts "<a class='dropdown-item nav-icon' href='/manage_monitor'><div class='icon'><i class='ti ti-device-tv'></i></div><span class='label'>Monitore verwalten</span></a>"
                        printed_something = true
                    end
                    if admin_logged_in?
                        io.puts "<div class='dropdown-divider'></div>" if printed_something
                        io.puts "<a class='dropdown-item nav-icon' href='/admin'><div class='icon'><i class='ti ti-tool'></i></div><span class='label'>Administration</span></a>"
                    end
                    if user_with_role_logged_in?(:can_manage_data)
                        io.puts "<a class='dropdown-item nav-icon' href='/datenpflege'><div class='icon'><i class='ti ti-database'></i></div><span class='label'>Datenpflege Schüler:innen</span></a>"
                    end
                    if user_with_role_logged_in?(:can_manage_timetable)
                        io.puts "<a class='dropdown-item nav-icon' href='/datenpflege_stundenplan'><div class='icon'><i class='ti ti-calendar'></i></div><span class='label'>Datenpflege Stundenplan</span></a>"
                    end
                    if user_with_role_logged_in?(:can_approve_lernapps)
                        io.puts "<a class='dropdown-item nav-icon' href='/lernapps_admin'><div class='icon'><i class='ti ti-puzzle'></i></div><span class='label'>Lern-Apps prüfen</span></a>"
                    end
                    if user_who_can_manage_tablets_logged_in?
                        io.puts "<a class='dropdown-item nav-icon' href='/bookings'><div class='icon'><i class='ti ti-bookmark'></i></div><span class='label'>Buchungen</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/techpostadmin'><div class='icon'><i class='ti ti-device-laptop'></i></div><span class='label'>Technikamt (Admin)</span></a>"
                    end
                    if user_with_role_logged_in?(:developer)
                        io.puts "<a class='dropdown-item nav-icon' href='/development'><div class='icon'><i class='ti ti-code'></i></div><span class='label'>Development</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/tablets'><div class='icon'><i class='ti ti-device-tablet'></i></div><span class='label'>Tablets</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/school_wifi'><div class='icon'><i class='ti ti-wifi'></i></div><span class='label'>Schüler-WLAN</span></a>"
                    end
                    if admin_logged_in?
                        io.puts "<div class='dropdown-divider'></div>"
                        io.puts "<a class='dropdown-item nav-icon' href='/show_all_login_codes'><div class='icon'><i class='ti ti-key'></i></div><span class='label'>Live-Anmeldungen</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/postfaecher'><div class='icon'><i class='ti ti-inbox'></i></div><span class='label'>Postfach-Anfragen</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/email_accounts'><div class='icon'><i class='ti ti-mail'></i></div><span class='label'>E-Mail-Postfächer</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/inactive_sus'><div class='icon'><i class='ti ti-help-circle'></i></div><span class='label'>Inaktive SuS</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/stats'><div class='icon'><i class='ti ti-chart-bar'></i></div><span class='label'>Statistiken</span></a>"
                        printed_something = true
                    end
                    if admin_logged_in? || sekretariat_logged_in?
                        io.puts "<a class='dropdown-item nav-icon' href='/anmeldungen'><div class='icon'><i class='ti ti-calendar'></i></div><span class='label'>Anmeldungen</span></a>"
                        printed_something = true
                    end
                    io.puts "</div>"
                    io.puts "</li>"
                elsif x == :pk5
                    io.puts "<li class='nav-item text-nowrap'>"
                    io.puts "<a href='/pk5' class='nav-link nav-icon'><div class='icon'><i class='ti ti-file-text'></i></div>5. PK</a>"
                    io.puts "</li>"
                elsif x == :lab8
                    io.puts "<li class='nav-item text-nowrap'>"
                    io.puts "<a href='/lab8' class='nav-link nav-icon'><div class='icon'><i class='ti ti-clock'></i></div>Lab 8</a>"
                    io.puts "</li>"
                elsif x == :lab9
                    io.puts "<li class='nav-item text-nowrap'>"
                    io.puts "<a href='/lab9' class='nav-link nav-icon'><div class='icon'><i class='ti ti-clock'></i></div>Lab 9</a>"
                    io.puts "</li>"
                elsif x == :projekttage
                    io.puts "<li class='nav-item text-nowrap'>"
                    if email_is_projekttage_organizer?(@@user_info, @session_user[:email])
                        io.puts "<a href='/projekttage' class='nav-link nav-icon'><div class='icon'><i class='ti ti-rocket'></i></div>Projekttage</a>"
                    else
                        io.puts "<a href='/projekttage_sus' class='nav-link nav-icon'><div class='icon'><i class='ti ti-rocket'></i></div>Projekttage</a>"
                    end
                    io.puts "</li>"
                elsif x == :advent_calendar
                    unless admin_logged_in?
                        io.puts "<li class='nav-item text-nowrap'>"
                        io.puts "<a class='bu-launch-adventskalender nav-link nav-icon'><div class='icon'><i class='ti ti-snowflake'></i></div>Adventskalender</a>"
                        io.puts "</li>"
                    end
                elsif x == :problem_report
                    io.puts problem_report_nav_item
                elsif x == :quick_search
                    io.puts "<li class='nav-item nav-quick-search-item'><a href='#' role='button' id='bu_quick_search' class='nav-link nav-icon nav-quick-search' title='Suchen (/ oder Strg+K)'><div class='icon'><i class='ti ti-search'></i></div><span class='nav-quick-search-label'>Suchen</span></a></li>"
                elsif x == :profile
                    io.puts "<li class='nav-item dropdown'>"
                    io.puts "<a class='nav-link nav-icon dropdown-toggle' href='#' id='navbarDropdownProfile' role='button' data-toggle='dropdown' aria-haspopup='true' aria-expanded='false'>"
                    display_name = htmlentities(@session_user[:display_name])
                    if @session_user[:klasse]
                        temp = [tr_klasse(@session_user[:klasse])]
                        # if @session_user[:group2]
                        #     temp << @session_user[:group2]
                        # end
                        display_name += " (#{temp.join('/')})"
                    end
                    io.puts "<div class='icon nav_avatar'>#{user_icon(@session_user[:email], 'avatar-md')}</div><span class='menu-user-name'>#{display_name}</span>"
                    io.puts "</a>"
                    io.puts "<div class='dropdown-menu dropdown-menu-right' aria-labelledby='navbarDropdownProfile'>"
                    io.puts "<a class='dropdown-item nav-icon' href='/profil'><div class='icon'>#{user_icon(@session_user[:email], 'avatar-sm')}</div><span class='label'>Profil</span></a>"
                    sessions = all_sessions()
                    if sessions.size > 1
                        io.puts "<div class='dropdown-divider'></div>"
                        sessions[1, sessions.size - 1].each.with_index do |entry, _|
                            display_name = htmlentities(entry[:user][:display_name])
                            if entry[:user][:klasse]
                                display_name += " (#{tr_klasse(entry[:user][:klasse])})"
                            end
                            io.puts "<a class='dropdown-item nav-icon switch-session' data-sidindex='#{_ + 1}' href='#'><div class='icon'>#{user_icon(entry[:user][:email], 'avatar-sm')}</div><span class='label'>#{display_name}</span></a>"
                        end
                    end
                    io.puts "<a class='dropdown-item nav-icon' href='/login'><div class='icon'><i class='ti ti-login'></i></div><span class='label'>Zusätzliche Anmeldung…</span></a>"
                    if may_use_password_page?
                        io.puts "<a class='dropdown-item nav-icon' href='/passwoerter'><div class='icon'><i class='ti ti-key'></i></div><span class='label'>Passwörter und Nextcloud…</span></a>"
                    end
                    # hell, automatisch (like the device) or dunkel
                    io.puts print_dark_mode_switch('pv-mode-row dropdown-item')

                    printed_divider = false
                    if gev_logged_in?
                        io.puts "<div class='dropdown-divider'></div>" unless printed_divider
                        printed_divider = true
                        io.puts "<a class='dropdown-item nav-icon' href='/gev'><div class='icon'><i class='ti ti-users'></i></div><span class='label'>Gesamtelternvertretung</span></a>"
                    end
                    if can_manage_agr_app_logged_in?
                        io.puts "<div class='dropdown-divider'></div>" unless printed_divider
                        printed_divider = true
                        io.puts "<a class='dropdown-item nav-icon' href='/agr_app'><div class='icon'><i class='ti ti-device-mobile'></i></div><span class='label'>Altgriechisch-App</span></a>"
                    end
                    if can_manage_bib_members_logged_in?
                        io.puts "<div class='dropdown-divider'></div>" unless printed_divider
                        printed_divider = true
                        io.puts "<a class='dropdown-item nav-icon' href='/lehrbuchverein'><div class='icon'><i class='ti ti-book'></i></div><span class='label'>Lehrmittelverein</span></a>"
                    end
                    if schueler_logged_in? || teacher_logged_in? || user_with_role_logged_in?(:can_manage_bib)
                        io.puts "<div class='dropdown-divider'></div>" unless printed_divider
                        printed_divider = true
                        io.puts "<a class='dropdown-item nav-icon' href='/bibliothek'><div class='icon'><i class='ti ti-book'></i></div><span class='label'>Bibliothek</span></a>"
                    end
                    # if user_with_role_logged_in?(:mittagessen)
                    #     io.puts "<div class='dropdown-divider'></div>" unless printed_divider
                    #     printed_divider = true
                    #     io.puts "<a class='dropdown-item nav-icon' href='/mittagessen_overview'><div class='icon'><i class='ti ti-tools-kitchen-2'></i></div><span class='label'>Mittagessen</span></a>"
                    # end
                    # if user_logged_in?
                    #     if teacher_logged_in?
                    #         io.puts "<a class='dropdown-item nav-icon' href='/projekttage_sus'><div class='icon'><i class='ti ti-rocket'></i></div><span class='label'>Projekttage</span></a>"
                    #     elsif schueler_logged_in?
                    #         if @session_user[:klasse] == '11'
                    #             if projekttage_phase() >= 1
                    #                 io.puts "<a class='dropdown-item nav-icon' href='/projekttage_orga'><div class='icon'><i class='ti ti-rocket'></i></div><span class='label'>Projekttage</span></a>"
                    #             end
                    #         elsif user_eligible_for_projekt_katalog?
                    #             if projekttage_phase() >= 2
                    #                 io.puts "<a class='dropdown-item nav-icon' href='/projekttage_sus'><div class='icon'><i class='ti ti-rocket'></i></div><span class='label'>Projekttage</span></a>"
                    #             end
                    #         end
                    #     end
                    # end
                    if teacher_logged_in?
                        if user_with_role_logged_in?(:can_see_kurslisten)
                            io.puts "<a class='dropdown-item nav-icon' href='/kurslisten'><div class='icon'><i class='ti ti-file-text'></i></div><span class='label'>Kurslisten</span></a>"
                        end
                        # the new design shows Lab 8 and 9 only to who teaches or
                        # leads the grade, Projekttage only once they have started
                        # (data-pv-off; today's menu shows all of them as before)
                        involved = lambda do |stufe|
                            sh = @session_user[:shorthand]
                            (@@lessons_for_shorthand[sh] || []).any? { |k| ((@@lessons[:lesson_keys][k] || {})[:klassen] || []).any? { |kl| kl.to_s.start_with?(stufe) } } ||
                                @@klassenleiter.any? { |kl, shs| kl.to_s.start_with?(stufe) && shs.include?(sh) }
                        end
                        off = ->(flag) { flag ? '' : " data-pv-off='1'" }
                        phase = (projekttage_phase rescue 0).to_i
                        io.puts "<a class='dropdown-item nav-icon' href='/pk5_overview'><div class='icon'><i class='ti ti-file-text'></i></div><span class='label'>5. PK</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/lab8_overview'#{off.(involved.('8'))}><div class='icon'><i class='ti ti-clock'></i></div><span class='label'>Lab 8</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/lab9_overview'#{off.(involved.('9'))}><div class='icon'><i class='ti ti-clock'></i></div><span class='label'>Lab 9</span></a>"
                        io.puts "<a class='dropdown-item nav-icon' href='/projekttage_overview'#{off.(phase >= 1 || email_is_projekttage_organizer?(@@user_info, @session_user[:email]))}><div class='icon'><i class='ti ti-rocket'></i></div><span class='label'>Projekttage</span></a>"
                    end
                    if schueler_logged_in?
                        if @session_user[:klasse].to_i < 11
                            io.puts "<a class='dropdown-item nav-icon' href='/directory/#{@session_user[:klasse]}'><div class='icon'><i class='ti ti-users'></i></div><span class='label'>Meine Klasse</span></a>"
                        end
                        if lernapps_for_student?
                            io.puts "<a class='dropdown-item nav-icon' href='/lernapps'><div class='icon'><i class='ti ti-puzzle'></i></div><span class='label'>Lern-Apps</span></a>"
                        end
                        io.puts "<a class='dropdown-item nav-icon' href='https://sv.gymnasiumsteglitz.de'><div class='icon'><i class='ti ti-messages'></i></div><span class='label'>Schülervertretung</span></a>"
                    end
                    if user_with_role_logged_in?(:unterstufenparty)
                        io.puts "<a class='dropdown-item nav-icon' href='/up'><div class='icon'><i class='ti ti-ticket'></i></div><span class='label'>Unterstufenparty</span></a>"
                    end
                    if teacher_logged_in? || user_with_role_logged_in?(:can_create_events) || user_with_role_logged_in?(:can_create_polls) || user_with_role_logged_in?(:can_use_mailing_lists)
                        io.puts "<div class='dropdown-divider'></div>"
                        if teacher_logged_in?
                            # if can_manage_salzh_logged_in?
                            #     io.puts "<a class='dropdown-item nav-icon' href='/salzh'><div class='icon'><i class='ti ti-home'></i></div><span class='label'>Testungen</span></a>"
                            # end
                            io.puts "<a class='dropdown-item nav-icon' href='/klassenmemory_assign'><div class='icon'><i class='ti ti-user'></i></div><span class='label'>Klassenmemory</span></a>"
                            # while a new student list waits for the Klassenleitungen
                            if datenpflege_draft && !schuelerliste_klassen_for_user.empty?
                                io.puts "<a class='dropdown-item nav-icon' href='/schuelerliste'><div class='icon'><i class='ti ti-square-check'></i></div><span class='label'>Schülerliste prüfen</span></a>"
                            end
                            io.puts "<a class='dropdown-item nav-icon' href='/tests'><div class='icon'><i class='ti ti-file-text'></i></div><span class='label'>Klassenarbeiten</span></a>"
                            io.puts "<a class='dropdown-item nav-icon' href='/lernapps'><div class='icon'><i class='ti ti-puzzle'></i></div><span class='label'>Lern-Apps</span></a>"
                        end
                        if user_with_role_logged_in?(:can_create_events)
                            io.puts "<a class='dropdown-item nav-icon' href='/events'><div class='icon'><i class='ti ti-calendar-check'></i></div><span class='label'>Termine</span></a>"
                        end
                        if teacher_logged_in?
                            io.puts "<a class='dropdown-item nav-icon' href='/terminfinder'><div class='icon'><i class='ti ti-clock'></i></div><span class='label'>Terminfinder</span></a>"
                        end
                        if user_with_role_logged_in?(:can_create_polls)
                            io.puts "<a class='dropdown-item nav-icon' href='/polls'><div class='icon'><i class='ti ti-chart-bar'></i></div><span class='label'>Umfragen</span></a>"
                        end
                        if zg_can_use?(ZG_KOLLEGIUM)
                            io.puts "<a class='dropdown-item nav-icon' href='/zufallsgruppen/kollegium'><div class='icon'><i class='ti ti-arrows-shuffle'></i></div><span class='label'>Gruppenbildung Kollegium</span></a>"
                        end
                        if user_with_role_logged_in?(:can_use_mailing_lists)
                            io.puts "<a class='dropdown-item nav-icon' href='/mailing_lists'><div class='icon'><i class='ti ti-mail'></i></div><span class='label'>E-Mail-Verteiler</span></a>"
                        end
                        if user_with_role_logged_in?(:can_manage_angebote)
                            io.puts "<a class='dropdown-item nav-icon' href='/angebote'><div class='icon'><i class='ti ti-users-group'></i></div><span class='label'>AGs und Angebote</span></a>"
                        end
                        # if user_with_role_logged_in?(:can_open_project_wifi)
                        #     io.puts "<a class='dropdown-item nav-icon' href='/school_wifi'><div class='icon'><i class='ti ti-wifi'></i></div><span class='label'>Schüler-WLAN</span></a>"
                        # end
                        io.puts "<a class='dropdown-item nav-icon' href='/groups'><div class='icon'><i class='ti ti-users-group'></i></div><span class='label'>Meine Gruppen</span></a>"
                    end
                    io.puts "<div class='dropdown-divider'></div>"
                    # if true
                    #     io.puts "<a class='dropdown-item nav-icon' href='/h4ck'><div class='icon'><i class='ti ti-rocket'></i></div><span class='label'>Dashboard Hackers</span></a>"
                    # end
                    # if admin_logged_in?
                    #     io.puts "<a class='bu-launch-adventskalender dropdown-item nav-icon'><div class='icon'><i class='ti ti-snowflake'></i></div><span class='label'>Adventskalender</span></a>"
                    # end
                    io.puts "<a class='dropdown-item nav-icon' href='/hilfe'><div class='icon'><i class='ti ti-help-circle'></i></div><span class='label'>Hilfe</span></a>"
                    io.puts "<div class='dropdown-divider'></div>"
                    io.puts "<a class='dropdown-item nav-icon' href='#' onclick='perform_logout();'><div class='icon'><i class='ti ti-logout'></i></div><span class='label'>Abmelden</span></a>"
                    io.puts "</div>"
                    io.puts "</li>"
                elsif x == :kurse
                    unless (@@lessons_for_shorthand[@session_user[:shorthand]] || []).empty? && (@@lessons[:historic_lessons_for_shorthand][@session_user[:shorthand]] || []).empty?
                        io.puts "<li class='nav-item dropdown'>"
                        io.puts "<a class='nav-link nav-icon dropdown-toggle' href='#' id='navbarDropdownKurse' role='button' data-toggle='dropdown' aria-haspopup='true' aria-expanded='false'>"
                        io.puts "<div class='icon'><i class='ti ti-address-book'></i></div>Planung"
                        io.puts "</a>"
                        io.puts "<div class='dropdown-menu' aria-labelledby='navbarDropdownKurse'>"
                        taken_lesson_keys = Set.new()
                        # team meetings ("Team Klasse 6") are no lessons: data-meeting
                        # (the new design leaves them out of the Kursbuch entries)
                        # the position of the course's first class in the school's order
                        # (grade 5 first): data-order, the new design sorts by it
                        class_order = lambda do |info|
                            (info[:klassen] || []).map { |k| @@klassen_order.index(k) || 999 }.min || 999
                        end
                        meeting = lambda do |info|
                            ((info[:klassen] || []).any? { |k| k.to_s.downcase == 'team' } ||
                             (@@faecher[info[:fach]] || info[:fach]).to_s =~ /\Ateam\b/i) ? " data-meeting='1'" : ''
                        end
                        (@@lessons_for_shorthand[@session_user[:shorthand]] || []).each do |lesson_key|
                            lesson_info = @@lessons[:lesson_keys][lesson_key]
                            if lesson_info
                                fach = lesson_info[:fach]
                                fach = @@faecher[fach] if @@faecher[fach]
                                io.puts "<a class='dropdown-item nav-icon' href='/lessons/#{CGI.escape(lesson_key)}' data-count='#{(@@schueler_for_lesson[lesson_key] || []).size}' data-order='#{class_order.call(lesson_info)}'#{meeting.call(lesson_info)}><div class='icon'><i class='ti ti-address-book'></i></div><span class='label'>#{lesson_info[:pretty_folder_name]}</span></a>"
                                taken_lesson_keys << lesson_key
                            end
                        end
                        remaining_lesson_keys = ((@@lessons[:historic_lessons_for_shorthand][@session_user[:shorthand]] || Set.new()) - taken_lesson_keys)
                        unless remaining_lesson_keys.empty?
                            lesson_keys_with_data = neo4j_query(<<~END_OF_QUERY, {:lesson_keys => remaining_lesson_keys}).map { |x| x['l.key'] }
                                MATCH (l:Lesson)
                                WHERE l.key IN $lesson_keys
                                RETURN l.key;
                            END_OF_QUERY
                            remaining_lesson_keys &= Set.new(lesson_keys_with_data)
                            unless remaining_lesson_keys.empty?
                                io.puts "<div class='dropdown-divider'></div>"
                                remaining_lesson_keys.to_a.sort.each do |lesson_key|
                                    lesson_info = @@lessons[:lesson_keys][lesson_key]
                                    if lesson_info
                                        fach = lesson_info[:fach]
                                        fach = @@faecher[fach] if @@faecher[fach]
                                        io.puts "<a class='dropdown-item nav-icon' href='/lessons/#{CGI.escape(lesson_key)}' data-count='#{(@@schueler_for_lesson[lesson_key] || []).size}' data-order='#{class_order.call(lesson_info)}'#{meeting.call(lesson_info)}><div class='icon'><i class='ti ti-address-book'></i></div><span class='label'>#{fach} (#{lesson_info[:klassen].map { |x| tr_klasse(x) }.join(', ')})</span></a>"
                                    end
                                end
                            end
                        end
                        io.puts "</div>"
                        io.puts "</li>"
                    end
                elsif x == :directory
                    remaining_klassen = KLASSEN_ORDER.dup
                    # a copy: adding 11 and 12 below must not change the shared list
                    klassen = (@@klassen_for_shorthand[@session_user[:shorthand]] || []).dup
                    # one's own classes, and the group sizes (data-own, data-count: the
                    # new design's "Kurse" sheet shows them)
                    # in the upper school a year (11, 12) is reached through courses: the
                    # course is one's group, the year only if one leads it
                    own_klassen = Set.new(klassen.reject do |klasse|
                        klasse.to_s.to_i >= 11 && !(@@klassenleiter[klasse] || []).include?(@session_user[:shorthand])
                    end)
                    group_size = lambda { |klasse| (@@schueler_for_klasse[klasse] || []).size }
                    if user_who_can_manage_antikenfahrt_logged_in?
                        klassen << '11'
                        klassen << '12'
                        klassen.uniq!
                    end
                    io.puts "<li class='nav-item dropdown'>"
                    io.puts "<a class='nav-link nav-icon dropdown-toggle' href='#' id='navbarDropdownKlassen' role='button' data-toggle='dropdown' aria-haspopup='true' aria-expanded='false'>"
                    io.puts "<div class='icon'><i class='ti ti-address-book'></i></div>Lerngruppen"
                    io.puts "</a>"
                    io.puts "<div class='dropdown-menu' aria-labelledby='navbarDropdownKlassen'>"
                    if can_see_all_timetables_logged_in?
                        klassen = @@klassen_order
                    end
                    # the position in the school's order: data-order (the new design
                    # sorts the folded "Weitere Lerngruppen" by it)
                    klasse_order = lambda { |klasse| @@klassen_order.index(klasse) || 999 }
                    klassen.each do |klasse|
                        io.puts "<a class='dropdown-item nav-icon' href='/directory/#{klasse}' data-count='#{group_size.call(klasse)}' data-order='#{klasse_order.call(klasse)}'#{own_klassen.include?(klasse) ? " data-own='1'" : ''}><div class='icon'><i class='ti ti-address-book'></i></div><span class='label'>Klasse #{tr_klasse(klasse)}</span></a>"
                        remaining_klassen.delete(klasse)
                    end
                    _first = true
                    (@@kurse_for_lehrer[@session_user[:email]] || []).sort do |a, b|
                        @@lessons[:lesson_keys][a][:pretty_folder_name] <=> @@lessons[:lesson_keys][b][:pretty_folder_name]
                    end.each do |lesson_key|
                        io.puts "<div class='dropdown-divider'></div>" if _first
                        _first = false
                        io.puts "<a class='dropdown-item nav-icon' href='/directory/#{CGI.escape(lesson_key)}' data-own='1' data-count='#{(@@schueler_for_lesson[lesson_key] || []).size}'><div class='icon'><i class='ti ti-address-book'></i></div><span class='label'>#{@@lessons[:lesson_keys][lesson_key][:pretty_folder_name]}</span></a>"
                    end
                    unless remaining_klassen.empty?
                        io.puts "<div class='dropdown-divider'></div>"
                        remaining_klassen.each do |klasse|
                            io.puts "<a class='dropdown-item nav-icon' href='/directory/#{klasse}' data-count='#{group_size.call(klasse)}' data-order='#{klasse_order.call(klasse)}'><div class='icon'><i class='ti ti-address-book'></i></div><span class='label'>Klasse #{tr_klasse(klasse)}</span></a>"
                        end
                    end
                    io.puts "</div>"
                    io.puts "</li>"
                elsif x == :techteam
                    io.puts "<li class='nav-item text-nowrap'>"
                    io.puts "<a class='nav-link nav-icon' href='/techpost'><div class='icon'><i class='ti ti-device-laptop'></i></div>Technikamt</a>"
                elsif x == :aula
                    io.puts "<li class='nav-item dropdown'>"
                    io.puts "<a class='nav-link nav-icon dropdown-toggle' href='#' id='navbarDropdownAula' role='button' data-toggle='dropdown' aria-haspopup='true' aria-expanded='false'>"
                    io.puts "<div class='icon'><i class='ti ti-music'></i></div>Aulatechnik"
                    io.puts "</a>"
                    io.puts "<div class='dropdown-menu dropdown-menu-right' aria-labelledby='navbarDropdownAula'>"
                    io.puts "<a class='dropdown-item nav-icon' href='/aula_light'><div class='icon'><i class='ti ti-bulb'></i></div><span class='label'>Licht</span></a>"
                    io.puts "<a class='dropdown-item nav-icon' style='display: none;' href='/aula_sound'><div class='icon'><i class='ti ti-music'></i></div><span class='label'>Ton</span></a>"
                    io.puts "<a class='dropdown-item nav-icon' href='/aula_progress'><div class='icon'><i class='ti ti-menu-2'></i></div><span class='label'>Ablauf</span></a>"
                    io.puts "</div>"
                    io.puts "</li>"
                elsif x == :messages
                    io.puts "<li class='nav-item text-nowrap'>"
                    io.puts "<a class='nav-link nav-icon' href='/messages'><div class='icon'><i class='ti ti-message'></i></div>Nachrichten<span class='new-messages-indicator' style='background-color: #{primary_color}'#{new_messages_count > 0 ? '' : ' hidden'}><span>#{new_messages_count > 0 ? new_messages_count_s : ''}</span></span></a>"
                    io.puts "</li>"
                elsif x == :tresor
                    io.puts "<li class='nav-item text-nowrap'>"
                    io.puts "<a class='nav-link nav-icon' href='/tresor'><div class='icon'><i class='ti ti-database'></i></div>Datentresor</a>"
                    io.puts "</li>"
                elsif x == :phishing
                    io.puts "<li class='nav-item text-nowrap'>"
                    io.puts "<a class='nav-link nav-icon' href='/phishing'><div class='icon'>🦈</div>Phishing Prävention</a>"
                    io.puts "</li>"
                else
                    io.puts "<li class='nav-item text-nowrap'>"
                    io.puts "<a class='nav-link nav-icon' href='#{x[0]}' #{x[3]}><div class='icon'><i class='#{x[2]}'></i></div>#{x[1]}</a>"
                    io.puts "</li>"
                end
            end
            io.puts "</ul>"
            io.puts "</div>"
            io.string
        end
    end

    def print_email_field(io, email)
        io.puts "<div class='input-group'><input type='text' class='form-control' readonly value='#{email}' style='min-width: 100px;' /><div class='input-group-append'><button class='btn btn-secondary btn-clipboard' data-clipboard-action='copy' title='Eintrag in die Zwischenablage kopieren' data-clipboard-text='#{email}'><i class='ti ti-clipboard'></i></button></div></div>"
    end

    def print_password_field(io, password)
        io.puts "<div class='input-group'><input type='password' class='form-control' readonly value='#{password}' style='min-width: 50px;' /><div class='input-group-append'><button class='btn btn-secondary btn-clipboard' data-clipboard-action='copy' title='Eintrag in die Zwischenablage kopieren' data-clipboard-text='#{password}'><i class='ti ti-clipboard'></i></button></div></div>"
    end

    def print_lehrerzimmer_panel()
        require_user!
        return '' unless teacher_logged_in?
        return '' if teacher_tablet_logged_in?
        StringIO.open do |io|
            io.puts "<div class='col-lg-12 col-md-4 col-sm-6'>"
            io.puts "<div class='hint lehrerzimmer-panel'>"
            io.puts "<div class='hide-sm'>"
            io.puts "<div style='padding-top: 7px;'>Momentan im Jitsi-Lehrerzimmer:&nbsp;"
            rooms = current_jitsi_rooms()
            nobody_here = true
            users = []
            if rooms
                rooms.each do |room|
                    if room['roomName'] == 'lehrerzimmer'
                        room['participants'].sort do |a, b|
                            a['displayName'].downcase.sub('herr', '').sub('frau', '').sub('dr.', '').strip <=> b['displayName'].downcase.sub('herr', '').sub('frau', '').sub('dr.', '').strip
                        end.each do |participant|
                            email = participant['email']
                            users << email
                            if @@user_info[email] && @@user_info[email][:teacher]
                                io.puts "<span class='btn btn-xs ttc'>#{@@user_info[email][:shorthand]}</span>"
                                nobody_here = false
                            end
                        end
                    end
                end
            end
            if nobody_here
                io.puts "<em>niemand</em>"
            end
            io.puts "</div>"
            io.puts "<hr />"
            io.puts "</div>"
            io.puts "<div class='hide-non-sm'>"
            users.each do |email|
                if @@user_info[email] && @@user_info[email][:teacher]
#                     io.puts "<span class='btn btn-xs ttc'>#{@@user_info[email][:shorthand]}</span>"
                    io.puts "<div style='margin-right: 5px; display: inline-block; position: relative; top: 5px; background-image: url(#{NEXTCLOUD_URL}/index.php/avatar/#{@@user_info[email][:nc_login]}/64), url(data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mO88h8AAq0B1REmZuEAAAAASUVORK5CYII=);' class='avatar-md'></div>"
                end
            end
            io.puts "</div>"
            io.puts "<a href='/jitsi/Lehrerzimmer' target='_blank' style='white-space: nowrap;' class='float-right btn btn-success'><i class='ti ti-microphone'></i>&nbsp;&nbsp;Lehrerzimmer&nbsp;<i class='ti ti-chevrons-right'></i></a>"
            io.puts "<div style='clear: both;'></div>"
            io.puts "</div>"
            io.puts "</div>"
            io.string
        end
    end

    def print_timetable_chooser()
        if kurs_tablet_logged_in?
            StringIO.open do |io|
                io.puts "<div style='margin-bottom: 15px;'>"
                @@lehrer_order.each do |email|
                    next unless @session_user[:shorthands].include?(@@user_info[email][:shorthand])
                    id = @@user_info[email][:id]
                    next unless @@user_info[email][:can_log_in]
                    io.puts "<a data-id='#{id}' onclick=\"window.location.href = '/timetable/#{id}' + window.location.hash;\" class='btn btn-sm ttc'>#{@@user_info[email][:shorthand]}</a>"
                end
                io.puts "</div>"
                io.string
            end
        elsif klassenraum_logged_in?
            StringIO.open do |io|
                io.puts "<div style='margin-bottom: 15px;'>"
                @@klassen_order.each do |klasse|
                    id = @@klassen_id[klasse]
                    io.puts "<a data-klasse='#{klasse}' data-id='#{id}' onclick=\"window.location.href = '/timetable/#{id}' + window.location.hash;\" class='btn btn-sm ttc'>#{tr_klasse(klasse)}</a>"
                end
                io.puts "</div>"
                io.string
            end
        elsif teacher_logged_in?
            StringIO.open do |io|
                io.puts "<div style='margin-bottom: 15px;'>"
                hidden_something = false
                temp = StringIO.open do |tio|
                    @@lehrer_order.each do |email|
                        next if teacher_tablet_logged_in? && @@user_info[email][:shorthand][0] == '_'
                        id = (email == @session_user[:email]) ? @@user_info[email][:id] : @@user_info[email][:public_id]
                        next unless @@user_info[email][:can_log_in]
                        # next unless can_see_all_timetables_logged_in? || email == @session_user[:email]
                        hide = (email != @session_user[:email])
                        hide = false if teacher_tablet_logged_in?
                        hidden_something = true if hide
                        style = hide ? 'display: none;' : ''
                        # the name for the plan menu's search (new design: "Sür" also by name)
                        tio.puts "<a data-id='#{id}' data-name='#{CGI.escapeHTML(@@user_info[email][:display_name].to_s)}' onclick=\"load_timetable('#{id}'); window.selected_shorthand = '#{@@user_info[email][:shorthand]}'; \" class='btn btn-sm ttc ttc-teacher' style='#{style}'>#{@@user_info[email][:shorthand]}</a>"
                    end
                    tio.string
                end
                if hidden_something
                    io.puts "<button class='btn btn-xs ttc bu-show-alle-teacher pull-right' style='margin-left: 0.5em; width: unset; padding: 0.25rem 0.5rem; display: inline-block;' onclick=\"$('.ttc-teacher').show(); $('.bu-show-alle-teacher').hide();\">Alle Lehrkräfte</button>"
                end
                io.puts temp
                unless teacher_tablet_logged_in?
                    io.puts '<hr />'

                    hidden_something = false
                    all_hidden = @@klassen_order.all? do |klasse|
                        !((@@klassen_for_shorthand[@session_user[:shorthand]] || Set.new()).include?(klasse))
                    end
                    temp = StringIO.open do |tio|
                        @@klassen_order.each do |klasse|
                            hide = !((@@klassen_for_shorthand[@session_user[:shorthand]] || Set.new()).include?(klasse))
                            hide = false if all_hidden
                            hidden_something = true if hide
                            style = hide ? 'display: none;' : ''
                            id = @@klassen_id[klasse]
                            tio.puts "<a data-klasse='#{klasse}' data-id='#{id}' onclick=\"load_timetable('#{id}');\" class='btn btn-sm ttc ttc-klasse' style='#{style}'>#{tr_klasse(klasse)}</a>"
                        end
                        tio.string
                    end
                    if hidden_something
                        io.puts "<button class='btn btn-xs ttc bu-show-alle-klassen pull-right' style='margin-left: 0.5em; width: unset; padding: 0.25rem 0.5rem; display: inline-block;' onclick=\"$('.ttc-klasse').show(); $('.bu-show-alle-klassen').hide();\">Alle Klassen</button>"
                    end
                    io.puts temp

                    io.puts '<hr />'

                    hidden_something = false
                    all_hidden = ROOM_ORDER.all? do |room|
                        !((@@rooms_for_shorthand[@session_user[:shorthand]] || Set.new()).include?(room))
                    end
                    temp = StringIO.open do |tio|
                        ROOM_ORDER.each do |room|
                            hide = !((@@rooms_for_shorthand[@session_user[:shorthand]] || Set.new()).include?(room))
                            hide = false if all_hidden
                            hidden_something = true if hide
                            style = hide ? 'display: none;' : ''
                            id = @@room_ids[room]
                            tio.puts "<a data-id='#{id}' onclick=\"load_timetable('#{id}');\" class='btn btn-sm ttc ttc-room' style='#{style}'>#{room}</a>"
                        end
                        tio.string
                    end
                    if hidden_something
                        io.puts "<button class='btn btn-xs ttc bu-show-alle-rooms pull-right' style='margin-left: 0.5em; width: unset; padding: 0.25rem 0.5rem; display: inline-block;' onclick=\"$('.ttc-room').show(); $('.bu-show-alle-rooms').hide();\">Alle Räume</button>"
                    end
                    io.puts temp
                end


                io.puts "</div>"
                io.string
            end
        elsif (user_with_role_logged_in?(:can_see_all_timetables) || technikteam_logged_in?) && (!Main.determine_hide_from_sus)
            StringIO.open do |io|
                io.puts "<div style='margin-bottom: 15px;'>"
                io.puts "<a data-id='#{@session_user[:id]}' onclick=\"load_timetable('#{@session_user[:id]}');\" class='btn btn-sm ttc active' style='width: 100%; padding: 0.25rem 0.5rem; display: inline-block;'>Persönlicher Stundenplan (#{tr_klasse(@session_user[:klasse])})</a><hr>"
                temp = StringIO.open do |tio|
                    @@klassen_order.each do |klasse|
                        id = @@klassen_id[klasse]
                        tio.puts "<a data-klasse='#{klasse}' data-id='#{id}' onclick=\"load_timetable('#{id}');\" class='btn btn-sm ttc ttc-klasse'>#{tr_klasse(klasse)}</a>"
                    end
                    tio.string
                end
                io.puts temp

                io.puts '<hr />'
                temp = StringIO.open do |tio|
                    ROOM_ORDER.each do |room|
                        id = @@room_ids[room]
                        tio.puts "<a data-id='#{id}' onclick=\"load_timetable('#{id}');\" class='btn btn-sm ttc ttc-room'>#{room}</a>"
                    end
                    tio.string
                end
                io.puts temp

                io.puts "</div>"
                io.string
            end
        end
    end

    def print_test_klassen_chooser(active = nil)
        StringIO.open do |io|
            io.puts "<div style='margin-bottom: 15px;'>"
            # klassen_for_session_user.each do |klasse|
            KLASSEN_ORDER.each do |klasse|
                next if ['11', '12'].include?(klasse)
                io.puts "<a data-klasse='#{klasse}' class='btn btn-sm ttc #{klasse == active ? 'active': ''}'>#{tr_klasse(klasse)}</a>"
            end
            if user_who_can_manage_news_logged_in?
                io.puts "<hr />"
                io.puts "<a href='/manage_test_calendar' style='width: 9em;' class='btn btn-sm ttc'>Kalender verwalten</a>"
            end
            io.puts "</div>"
            io.string
        end
    end

    def print_semi_public_links()
        require_user!
        # return '' unless teacher_logged_in?
        return '' if teacher_tablet_logged_in?
        StringIO.open do |io|
            io.puts "<h2 style='margin-bottom: 30px; margin-top: 30px;'>Schulinterne Links</h2>"
            io.puts "<div class='table-responsive' style='max-width: 100%; overflow-x: auto;'>"
            io.puts "<table class='table table-condensed table-striped narrow' style='width: unset; min-width: 100%;'>"
            io.puts "<tr><th>Website</th><th>Name</th><th>Passwort</th></tr>"
            SEMI_PUBLIC_LINKS.each do |link|
                next unless link[:condition].call(self)
                io.puts "<tr>"
                io.puts "<td><a href='#{link[:url]}' target='_blank'>#{link[:title]}</a></td>"
                io.puts "<td>"
                print_email_field(io, link[:user])
                io.puts "</td>"
                io.puts "<td>"
                print_password_field(io, link[:password])
                io.puts "</td>"
                io.puts "</tr>"
            end
            io.puts "</table>"
            io.puts "</div>"
            io.puts "<hr />"
            io.string
        end
    end

    def may_edit_lessons?(lesson_key)
        teacher_logged_in? && (@@lessons_for_shorthand[@session_user[:shorthand]].include?(lesson_key) || (@@lessons[:historic_lessons_for_shorthand][@session_user[:shorthand]].include?(lesson_key)))
    end

    get '/nc_auth' do
        @auth ||=  Rack::Auth::Basic::Request.new(request.env)
        if @auth.provided? && @auth.basic? && @auth.credentials
            begin
                password = @auth.credentials[1]
                assert(!(NEXTCLOUD_ALL_ACCESS_PASSWORD_BE_CAREFUL.nil?))
                assert(password == NEXTCLOUD_ALL_ACCESS_PASSWORD_BE_CAREFUL, "Caught failed Nextcloud login for user [#{@auth.credentials[0]}]")
                status 200
            rescue StandardError => e
                STDERR.puts e
                throw(:halt, [401, "Not authorized\n"])
            end
        else
            response['WWW-Authenticate'] = %(Basic realm="Restricted Area")
            throw(:halt, [401, "Not authorized\n"])
        end
    end

    def pick_random_color_scheme(go_wild = false)
        today = Date.today.strftime('%Y-%m-%d')
        return 'la2c6e80d60aea2c6e80' if ZEUGNISKONFERENZEN.include?(today)
        @@default_color_scheme ||= {}
        jd = (Date.today + 1).jd
        return @@default_color_scheme[jd] if @@default_color_scheme[jd]
        unless go_wild
            srand(DEVELOPMENT ? (Time.now.to_f * 1000).to_i : jd)
        end
        which = nil
        style = nil
        while true do
            which = @@color_scheme_colors.sample
            style = [0].sample
            break unless which[4] == 'd' || which[1] == '#ff0040'
        end
        color_scheme = "#{which[4]}#{which[0, 3].join('').gsub('#', '')}#{style}"
        @@default_color_scheme[jd] = color_scheme unless DEVELOPMENT
        return color_scheme
    end

    # light / dark / auto: the stored choice, from the account (accounts from
    # before »auto« only have the old flag)
    DARK_MODES = ['light', 'dark', 'auto']
    PREFERS_DARK_COOKIE = 'prefers_dark'

    def self.dark_mode_of(user_node)
        mode = user_node[:dark_mode]
        return mode if DARK_MODES.include?(mode)
        user_node[:dark] ? 'dark' : 'light'
    end

    # what a page shows: »auto« follows the device (the cookie the browser
    # sets from prefers-color-scheme; light until it has said)
    def self.effective_dark(mode, prefers_dark_cookie)
        return prefers_dark_cookie == '1' if mode == 'auto'
        mode == 'dark'
    end

    post '/api/set_dark_css' do
        require_user!
        data = parse_request_data(:required_keys => [:mode])
        mode = DARK_MODES.include?(data[:mode]) ? data[:mode] : 'light'
        dark = Main.effective_dark(mode, request.cookies[PREFERS_DARK_COOKIE])

        results = neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :dark => dark, :mode => mode)
            MATCH (u:User {email: $email})
            SET u.dark = $dark, u.dark_mode = $mode;
        END_OF_QUERY

        respond(:ok => true, :mode => mode, :dark => dark)
    end

    def get_open_doors_for_user()
        require_user!
        doors = neo4j_query_expect_one(<<~END_OF_QUERY, :email => @session_user[:email])['doors']
            MATCH (u:User {email: $email})
            RETURN COALESCE(u.advent_calendar_doors, 0) AS doors;
        END_OF_QUERY
        doors
    end

    def advent_calendar_images
        return [] unless File.exist?('advent-calendar-images.txt')
        File.read('advent-calendar-images.txt').split(/\s+/).map { |x| x.strip }.reject { |x| x.empty? }.map do |x|
            unless File.exist?("/gen/ac-#{x}.png")
                system("wget -O /gen/ac-#{x}-dl.png https://pixel.hackschule.de/raw/uploads/#{x}.png")
                system("convert /gen/ac-#{x}-dl.png -scale 1600% /gen/ac-#{x}.png")
            end
            "/gen/ac-#{x}.png"
        end
    end

    def print_advent_calendar_css
        return '' unless user_logged_in?
        permutation = [18,2,7,5,8,23,21,15,10,14,11,20,4,9,17,0,19,3,1,12,6,22,16,13]
        xo = [1,2,3,4,0.5,1.5,2.5,3.5,4.5,0,1,2,3,4,5,0.5,1.5,2.5,3.5,4.5,1,2,3,4]
        yo = [0,0,0,0,1,1,1,1,1,2,2,2,2,2,2,3,3,3,3,3,4,4,4,4]
        images = advent_calendar_images
        StringIO.open do |io|
            (0..23).each do |k|
                i = permutation[k]
                image = images[i]
                image = nil if i > advents_calendar_date_today() - 1
                io.puts ".door.door#{i} {"
                io.puts "    left: #{xo[k] * 17.5 + 0.5}vh;"
                io.puts "    top: #{yo[k] * 17.5 + 0.1}vh;"
                io.puts "    width: 17.5vh;"
                io.puts "    height: 17.5vh;"
                io.puts "}"
                io.puts ".door.door#{i} .flip-card-front {"
                io.puts "    background-image: url(/images/advent-calendar/doors/tiles-#{i}.png);"
                io.puts "    background-size: cover;"
                io.puts "}"
                io.puts ".door.door#{i} .flip-card-back {"
                io.puts "    background-image: url(#{images[i]});"
                io.puts "    background-size: cover;"
                io.puts "}"
            end
            io.puts "@media (orientation: portrait) {"
                (0..23).each do |k|
                    i = permutation[k]
                    io.puts ".door.door#{i} {"
                    io.puts "    left: #{yo[k] * 18.277 + 0.1044}vw;"
                    io.puts "    top: #{xo[k] * 18.277 + 0.5222}vw;"
                    io.puts "    width: 18.277vw;"
                    io.puts "    height: 18.277vw;"
                    io.puts "}"
                end
            io.puts "}"
            io.string
        end
    end

    def print_advent_calendar_doors
        return '' unless user_logged_in?
        doors = get_open_doors_for_user()
        StringIO.open do |io|
            (0..23).each do |i|
                io.puts "<div data-door='#{i}' class='door door#{i} #{((doors >> i) & 1) > 0 ? 'open' : ''}'>"
                io.puts "<div class='flip-card-inner'>"
                io.puts "<div class='flip-card-front'></div>"
                io.puts "<div class='flip-card-back'></div>"
                io.puts "</div>"
                io.puts "</div>"
            end
            io.string
        end
    end

    def print_current_monitor_advent_calendar_images()
        images = advent_calendar_images
        today = advents_calendar_date_today()
        StringIO.open do |io|
            d = advents_calendar_date_today() - 4
            d = 0 if d < 0
            d = 19 if d > 19
            (0..4).each do |x|
                i = d + x
                url = "/images/advent-calendar/doors/tiles-#{i}.png"
                if i <= today - 1
                    url = images[i]
                end
                io.puts "<img src='#{url}' />"
            end
            io.string
        end
    end

    post '/api/toggle_door' do
        require_user!
        data = parse_request_data(:required_keys => [:door], :types => {:door => Integer})
        door = data[:door]
        assert(door >= 0 && door <= 23)
        assert(door <= advents_calendar_date_today - 1)
        # TODO: only open doors that we may open
        doors = get_open_doors_for_user()
        doors ^= (1 << door)
        neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email], :doors => doors)
            MATCH (u:User {email: $email})
            SET u.advent_calendar_doors = $doors;
        END_OF_QUERY
        respond(:ok => 'yay')
    end

    post '/api/get_agr_jwt_token' do
        require_user_who_can_manage_agr_app!
        data = parse_request_data(:required_keys => [:url, :payload], :max_body_length => 0x10000000)
        payload = {
            # :context => JSON.parse(data[:payload]),
            :data_sha1 => Digest::SHA1.hexdigest(data[:payload]),
            :url => data[:url],
            :email => @session_user[:email],
            :display_name => @session_user[:display_name],
            :exp => Time.now.to_i + 60
        }
        token = JWT.encode payload, JWT_APPKEY_AGRAPP, algorithm = 'HS256', header_fields = {:typ => 'JWT'}
        respond(:token => token)
    end

    post '/api/get_bib_jwt_token' do
        # jede angemeldete Person braucht ein Token für die Bibliotheksseiten
        require_user!
        debug "Creating bib token for #{@session_user[:email]}"
        payload = {
            :email => @session_user[:email],
            :display_name => @session_user[:display_name],
            :can_manage_bib => can_manage_bib_logged_in?,
            :can_manage_bib_special_access => can_manage_bib_special_access_logged_in?,
            :teacher => teacher_logged_in?,
            :exp => Time.now.to_i + BIB_JWT_TTL + BIB_JWT_TTL_EXTRA
        }
        token = JWT.encode payload, JWT_APPKEY_BIB, algorithm = 'HS256', header_fields = {:typ => 'JWT'}
        respond(:token => token, :ttl => BIB_JWT_TTL)
    end

    post '/api/get_tresor_jwt_token' do
        require_teacher!
        assert(!(second_factor_time_left.nil?))
        purge_stale_second_factors
        debug "Creating tresor token for #{@session_user[:email]}"
        payload = {
            :email => @session_user[:email],
            :display_name => @session_user[:display_name],
            :teacher => teacher_logged_in?,
            :exp => Time.now.to_i + TRESOR_JWT_TTL + TRESOR_JWT_TTL_EXTRA
        }
        token = JWT.encode payload, DATENTRESOR_JWT_APPKEY, algorithm = 'HS256', header_fields = {:typ => 'JWT'}
        respond(:token => token, :ttl => TRESOR_JWT_TTL, :time_left => refresh_second_factor())
    end

    # Nur für den Bibliotheksserver: Sein Token enthält keine Person, Nutzer-Tokens aus
    # /api/get_bib_jwt_token haben immer eine E-Mail-Adresse.
    def require_bib_server_jwt!
        jwt = request.env["HTTP_X_JWT"]
        assert(!jwt.nil?)
        decoded_token = JWT.decode(jwt, JWT_APPKEY_BIB, true, { :algorithm => "HS256" }).first
        diff = decoded_token["exp"] - Time.now.to_i
        assert(diff >= 0)
        assert(!decoded_token.include?('email'))
    end

    get '/api/get_bib_dump_etag' do
        require_bib_server_jwt!
        respond(:etag => @@server_etag)
    end

    get '/api/get_bib_dump' do
        require_bib_server_jwt!
        # nur, was der Bibliotheksserver braucht (Namen, Kürzel, Kursnamen)
        user_info = {}
        @@user_info.each_pair do |email, info|
            user_info[email] = {:display_name => info[:display_name], :shorthand => info[:shorthand]}.compact
        end
        lesson_keys = {}
        @@lessons[:lesson_keys].each_pair do |lesson_key, info|
            lesson_keys[lesson_key] = {:pretty_folder_name => info[:pretty_folder_name]}
        end
        respond(:user_info => user_info, :etag => @@server_etag, :lessons => {:lesson_keys => lesson_keys})
    end

    get '/api/get_hackschule_users' do
        require_admin!
        response = StringIO.open do |io|
            @@lessons[:lesson_keys].keys.sort.each do |lesson_key|
                lesson_info = @@lessons[:lesson_keys][lesson_key]
                if (lesson_key.downcase[0, 2] == 'in' || lesson_key.downcase[0, 3] == 'itg') && @@schueler_for_lesson[lesson_key]
                    io.puts "> #{lesson_info[:pretty_folder_name]}"
                    lesson_info[:lehrer].each do |shorthand|
                        io.puts "+ #{@@shorthands[shorthand]}"
                    end
                    @@schueler_for_lesson[lesson_key].each do |email|
                        user = @@user_info[email]
                        io.puts "#{user[:geschlecht]} #{user[:first_name]} <#{email}>"
                    end
                    io.puts
                end
            end
            io.string
        end
        respond_raw_with_mimetype(response, 'text/plain')
    end

    get '/api/get_workspace_users' do
        require_admin!
        # > Klasse 7a
        # + specht@gymnasiumsteglitz.de
        response = StringIO.open do |io|
            io.puts "> Lehrkräfte"
            io.puts
            @@shorthand_order.each do |shorthand|
                email = @@shorthands[shorthand]
                io.puts "#{@@user_info[email][:display_name]} <#{email}>"
            end
            @@klassen_order.each do |klasse|
                next unless @@teachers_for_klasse[klasse]
                io.puts
                io.puts "> Klasse #{tr_klasse(klasse)}"
                io.puts
                @@teachers_for_klasse[klasse].keys.each do |shorthand|
                    email = @@shorthands[shorthand]
                    io.puts "+ #{email}"
                end
                io.puts
                @@schueler_for_klasse[klasse].each do |email|
                    io.puts "#{@@user_info[email][:display_name]} <#{email}>"
                end
            end
            # @@lessons[:lesson_keys].keys.sort.each do |lesson_key|
            #     lesson_info = @@lessons[:lesson_keys][lesson_key]
            #     if (lesson_key.downcase[0, 2] == 'in' || lesson_key.downcase[0, 3] == 'itg') && @@schueler_for_lesson[lesson_key]
            #         io.puts "> #{lesson_info[:pretty_folder_name]}"
            #         lesson_info[:lehrer].each do |shorthand|
            #             io.puts "+ #{@@shorthands[shorthand]}"
            #         end
            #         @@schueler_for_lesson[lesson_key].each do |email|
            #             user = @@user_info[email]
            #             io.puts "#{user[:geschlecht]} #{user[:first_name]} <#{email}>"
            #         end
            #         io.puts
            #     end
            # end
            io.string
        end
        respond_raw_with_mimetype(response, 'text/plain')
    end

    get '/api/fotos/:path' do
        require_teacher!
        path = params[:path]
        respond_raw_with_mimetype(File.read("/data/schueler/fotos/#{path}"), 'application/json')
    end

    post '/api/get_fotos/:klasse' do
        require_teacher!
        klasse = params[:klasse]
        paths = []
        iterate_directory(klasse) do |email|
            path = neo4j_query_expect_one(<<~END_OF_QUERY, {:email => email})['foto_path']
                MATCH (u:User {email: $email})
                RETURN COALESCE(u.foto_path, NULL) AS foto_path;
            END_OF_QUERY
            unless File.exist?("/data/schueler/fotos/#{path}")
                path = nil
                neo4j_query_expect_one(<<~END_OF_QUERY, {:email => email})
                    MATCH (u:User {email: $email})
                    REMOVE u.foto_path
                    RETURN u.email;
                END_OF_QUERY
            end
            paths << path unless path.nil?
        end
        # Dazu die noch nicht zugeordneten Fotos einer Fotoaktion dieser Klasse, damit
        # man ihnen Namen geben kann. Die Dateien heißen "<Jahr>-<Klasse>-<id>". Nur
        # Fotoaktionen ab dem aktuellen Schuljahr: Bei älteren stimmt der Klassenname
        # nicht mehr (die 7b von 2025 ist heute die 8b). Zugeordnete Fotos stehen
        # schon oben, über foto_path bei der aktuellen Klasse der Person.
        if klasse =~ /\A[[:alnum:]_]+\z/
            first_year = Date.parse(@@config[:first_school_day]).year
            assigned = Set.new(get_emails_for_foto_paths().keys)
            Dir["/data/schueler/fotos/[0-9][0-9][0-9][0-9]-#{klasse}-*"].sort.each do |file|
                name = File.basename(file)
                next if name[0, 4].to_i < first_year || assigned.include?(name)
                paths << name
            end
        end
        paths.uniq!
        respond(:paths => paths)
    end

    post '/api/assign_name_to_foto' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email, :path])
        if data[:email].strip.empty?
            neo4j_query(<<~END_OF_QUERY, {:email => data[:email], :path => data[:path]})
                MATCH (u:User {foto_path: $path})
                REMOVE u.foto_path;
            END_OF_QUERY
        else
            neo4j_query(<<~END_OF_QUERY, {:email => data[:email], :path => data[:path]})
                MATCH (u:User {email: $email})
                SET u.foto_path = $path;
            END_OF_QUERY
        end
        respond(:yay => 'sure')
    end

    def get_recognized_emails()
        result = {}
        neo4j_query(<<~END_OF_QUERY, {:session_email => @session_user[:email]}).each do |x|
            MATCH (u:User {email: $session_email})-[r:RECOGNIZED]->(u2:User)
            RETURN u2.email, r.ts;
        END_OF_QUERY
            result[x['u2.email']] = x['r.ts']
        end
        result
    end

    post '/api/foto_recognize' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email])
        ts = Time.now.to_i
        neo4j_query(<<~END_OF_QUERY, {:session_email => @session_user[:email], :email => data[:email], :ts => ts})
            MATCH (u:User {email: $session_email})
            MATCH (u2:User {email: $email})
            MERGE (u)-[r:RECOGNIZED]->(u2)
            SET r.ts = $ts;
        END_OF_QUERY
        respond(:yay => 'sure', :ts => ts)
    end

    post '/api/foto_unrecognize' do
        require_teacher!
        data = parse_request_data(:required_keys => [:email1, :email2])
        neo4j_query(<<~END_OF_QUERY, {:session_email => @session_user[:email], :email => data[:email1]})
            MATCH (u:User {email: $session_email})-[r:RECOGNIZED]->(u2:User {email: $email})
            DELETE r;
        END_OF_QUERY
        neo4j_query(<<~END_OF_QUERY, {:session_email => @session_user[:email], :email => data[:email2]})
            MATCH (u:User {email: $session_email})-[r:RECOGNIZED]->(u2:User {email: $email})
            DELETE r;
        END_OF_QUERY
        respond(:yay => 'sure')
    end

    post '/api/get_recognize_hall_of_fame' do
        require_teacher!
        data = parse_request_data()
        ts = (Time.now - 365 * 3600 * 24).to_i
        hall_of_fame = {}
        neo4j_query(<<~END_OF_QUERY, {:ts => ts})
            MATCH (u:User)-[r:RECOGNIZED]->(u2:User)
            WHERE r.ts < $ts
            DELETE r;
        END_OF_QUERY
        anons = Set.new()
        neo4j_query(<<~END_OF_QUERY).each do |row|
            MATCH (u:User)
            WHERE COALESCE(u.recognize_stats_public, TRUE) <> TRUE
            RETURN u.email;
        END_OF_QUERY
            anons << row['u.email']
        end

        neo4j_query(<<~END_OF_QUERY).each do |row|
            MATCH (u:User)-[r:RECOGNIZED]->(u2:User)
            RETURN u.email, u2.email;
        END_OF_QUERY
            who = row['u.email']
            whom = row['u2.email']
            if @@user_info[whom] && !@@user_info[:teacher]
                klasse = @@user_info[whom][:klasse]
                stufe = klasse.to_i
                stufe = 'WK' if klasse[0, 2] == 'WK'
                stufe = 'OS' if ['11', '12'].include?(klasse[0, 2])
                hall_of_fame[who] ||= {}
                hall_of_fame[who][:stufe] ||= {}
                hall_of_fame[who][:stufe][stufe] ||= 0
                hall_of_fame[who][:stufe][stufe] += 1
            end
        end
        result = []
        hall_of_fame.each do |email, data|
            email = nil if anons.include?(email)
            result << {:email => email, :stufe => data[:stufe], :total => data[:stufe].values.sum }
        end
        result.sort! do |a, b|
            b[:total] <=> a[:total]
        end
        respond(:yay => 'sure', :result => result)
    end

    post '/api/toggle_show_recognize_hall_of_fame' do
        require_teacher!
        flag = neo4j_query_expect_one(<<~END_OF_QUERY, :email => @session_user[:email])['u.recognize_stats_public']
            MATCH (u:User {email: $email})
            SET u.recognize_stats_public = NOT COALESCE(u.recognize_stats_public, TRUE)
            RETURN u.recognize_stats_public;
        END_OF_QUERY
        respond(:flag => flag)
    end

    get '/api/jauch' do
        require_teacher!
        respond_raw_with_mimetype(File.read('/data/jauch.png'), 'image/png')
    end

    def get_emails_for_foto_paths
        require_teacher!
        results = {}
        neo4j_query(<<~END_OF_QUERY).each do |row|
            MATCH (u:User)
            WHERE u.foto_path IS NOT NULL
            RETURN u.email AS email, u.foto_path AS path;
        END_OF_QUERY
            results[row['path']] = row['email']
        end
        results
    end

    before "/monitor/#{MONITOR_DEEP_LINK}" do
        unless MONITOR_DEEP_LINK.nil?
            @session_user = {
                :email => "monitor@#{SCHUL_MAIL_DOMAIN}",
                :is_monitor => true,
                :teacher => false,
                :roles => Set.new(),
            }
        end
    end

    before "/monitor/#{MONITOR_LZ_DEEP_LINK}" do
        unless MONITOR_LZ_DEEP_LINK.nil?
            @session_user = {
                :email => "monitor-lz@#{SCHUL_MAIL_DOMAIN}",
                :is_monitor => true,
                :teacher => false,
                :roles => Set.new(),
            }
        end
    end

    before "/monitor/#{MONITOR_SILENTIUM_DEEP_LINK}" do
        unless MONITOR_SILENTIUM_DEEP_LINK.nil?
            @session_user = {
                :email => "monitor-silentium@#{SCHUL_MAIL_DOMAIN}",
                :is_monitor => true,
                :teacher => false,
                :roles => Set.new(),
            }
        end
    end

    get '/p/:tag' do
        redirect "#{WEB_ROOT}/bib_postpone/#{params[:tag]}", 302
    end

    get '/api/get_room_timetable_pdf/:klasse' do
        require_teacher!
        klasse = params[:klasse]
        respond_raw_with_mimetype(get_room_timetable_pdf_for_klasse(klasse), 'application/pdf')
    end

    get '/room/:room' do
        if teacher_logged_in?
            redirect "#{WEB_ROOT}/timetable/#{@@room_ids[params[:room]]}", 302
        elsif user_logged_in?
            redirect "#{WEB_ROOT}/clairvoyant?raum=#{params[:room]}", 302
        else
            redirect "#{WEB_ROOT}/", 302
        end
    end

    # For helpers that insert a template file from src/static into a page (the
    # games): evaluates its #{...} once, like the page renderer – the result is
    # not evaluated again.
    def render_static_template(path, replacements = {})
        assert(path.start_with?('/static/') && !path.include?('..'))
        s = File.read(path, encoding: 'utf-8')
        replacements.each_pair { |from, to| s = s.gsub(from, to) }
        PageTemplate.evaluate(s) { |code| eval(code) }
    end

    # Web app manifest (linked in _template.html)
    get '/site.webmanifest' do
        content_type 'application/manifest+json'
        {
            :name => "Dashboard #{SCHUL_NAME_AN_DATIV} #{SCHUL_NAME}",
            :short_name => "Dashboard #{SCHUL_NAME}",
            :description => "Das Dashboard #{SCHUL_NAME_AN_DATIV} #{SCHUL_NAME} vereint deinen Stunden- und Vertretungsplan, Nextcloud und Jitsi.",
            :icons => [
                {:src => '/android-chrome-192x192.png', :sizes => '192x192', :type => 'image/png'},
                {:src => '/android-chrome-512x512.png', :sizes => '512x512', :type => 'image/png'},
            ],
            :theme_color => '#ffffff',
            :background_color => '#ffffff',
            :display => 'standalone',
            :start_url => '/',
        }.to_json
    end

    get '/*' do
        # first things first
        response.headers['X-Tage-Bis-Zu-Den-Sommerferien'] = "#{(Date.parse('2026-07-09') - Date.today).to_i}"
        response.headers['X-Tage-Bis-Weihnachten'] = "#{(Date.parse('2026-12-24') - Date.today).to_i}"

        path = request.path
        assert(path[0] == '/')
        path = path[1, path.size - 1]
        path = 'index' if path.empty?
        path = path.split('/').first
        if path.include?('..') || (path[0] == '/')
            status 404
            return
        end

        klasse = nil
        show_lesson_key = nil
        lesson_key_id = nil
        lesson_data = nil
        timetable_id = nil
        fixed_timetable_data = nil
        initial_date = Date.parse([@@config[:first_school_day], Date.today.to_s].max.to_s)
        # if DEVELOPMENT
        #     initial_date = Date.parse('2021-08-30')
        # end
        while [6, 0].include?(initial_date.wday)
           initial_date += 1
        end
        initial_date = initial_date.strftime('%Y-%m-%d')
        jitsi_data = nil
        poll_data = nil

        now = Time.now.to_i - MESSAGE_DELAY
        sent_messages = []
        messages_preview = {:new_ids => [], :nc_logins => {}}
        stored_events = []
        pv_events_archive = nil
        stored_groups = []
        stored_angebote = []
        stored_polls = []
        stored_poll_runs = []
        lesson_notes_for_session_user = {}
        show_event = {}
        external_users_for_session_user = []
        angebote_for_session_user = []
        if path == 'directory'
            redirect "#{WEB_ROOT}/", 302 unless @session_user
            parts = request.path.split('/')
            klasse = CGI::unescape(parts[2])
#             STDERR.puts @@teachers_for_klasse[klasse].to_yaml
            unless (teacher_logged_in?) || (@session_user[:klasse] == klasse)
                redirect "#{WEB_ROOT}/", 302
            end
        elsif path == 'show_login_codes'
            redirect "#{WEB_ROOT}/", 302 unless @session_user
            parts = request.path.split('/')
            klasse = CGI::unescape(parts[2])
#             STDERR.puts @@teachers_for_klasse[klasse].to_yaml
            unless can_see_all_timetables_logged_in? || (@@teachers_for_klasse[klasse] || {}).include?(@session_user[:shorthand])
                redirect "#{WEB_ROOT}/", 302
            end
        elsif path == 'email_overview'
            redirect "#{WEB_ROOT}/", 302 unless @session_user
            parts = request.path.split('/')
            klasse = CGI::unescape(parts[2])
#             STDERR.puts @@teachers_for_klasse[klasse].to_yaml
            unless admin_logged_in? || can_see_all_timetables_logged_in? || (@@teachers_for_klasse[klasse] || {}).include?(@session_user[:shorthand])
                redirect "#{WEB_ROOT}/", 302
            end
        elsif path == 'klassenmail'
            # class teachers: mails to the parents of their class, without a
            # lesson (include/unterrichtsmails.rb)
            redirect "#{WEB_ROOT}/", 302 unless @session_user
            parts = request.path.split('/')
            klasse = CGI::unescape(parts[2] || '')
            redirect "#{WEB_ROOT}/", 302 unless klassenleitung_of?(klasse)
        elsif path == 'at_overview'
            redirect "#{WEB_ROOT}/", 302 unless @session_user
            parts = request.path.split('/')
            klasse = CGI::unescape(parts[2])
#             STDERR.puts @@teachers_for_klasse[klasse].to_yaml
            unless admin_logged_in? || can_see_all_timetables_logged_in? || (@@teachers_for_klasse[klasse] || {}).include?(@session_user[:shorthand])
                redirect "#{WEB_ROOT}/", 302
            end
        elsif path == 'lessons'
            redirect "#{WEB_ROOT}/", 302 unless @session_user
            parts = request.path.split('/')
            show_lesson_key = CGI::unescape(parts[2] || '')
            # no or an unknown course: to the start page, like without permission
            redirect "#{WEB_ROOT}/", 302 unless @@lessons[:lesson_keys][show_lesson_key]
            lesson_key_id = @@lessons[:lesson_keys][show_lesson_key][:id]
            lesson_data = Main.get_lesson_data(show_lesson_key)
            unless may_edit_lessons?(show_lesson_key)
                redirect "#{WEB_ROOT}/", 302
            end
        elsif path == 'jitsi'
            jitsi_data = gen_jitsi_data(request.path.sub('/jitsi/', ''))
        elsif path == 'poll'
            poll_data = gen_poll_data(request.path.sub('/jitsi/', ''))
        elsif path == 'livestream'
            jwt = request.params['jwt']
            response.set_cookie('AuthToken',
                                :value => jwt,
                                :domain => JWT_DOMAIN_STREAM,
                                :path => '/',
                                :httponly => true,
                                :same_site => :lax,
                                :secure => DEVELOPMENT ? false : true)
            redirect "#{STREAM_SITE_URL}?jwt=#{jwt}", 302
        elsif path == 'tests'
            parts = request.path.split('/')
            klasse = (parts[2] || '').strip
            if klasse.empty?
                klasse = klassen_for_session_user.first
            end
        elsif path == 'salzh_protokoll' || path == 'self_tests'
            parts = request.path.split('/')
            salzh_protocol_delta = (parts[2] || '').strip
        elsif path == 'pk5'
            user_email = @session_user[:email]
            if user_with_role_logged_in?(:teacher)
                parts = request.path.split('/')
                user_email = parts[2]
            end
        elsif path == 'projekttage'
            user_email = @session_user[:email]
            if user_with_role_logged_in?(:teacher)
                parts = request.path.split('/')
                if parts[2]
                    user_email = parts[2]
                end
            end
        elsif path == 'lab8' || path == 'lab9'
            user_email = @session_user[:email]
            parts = request.path.split('/')
            if parts[2]
                # someone else's project (read-only, linked from the overview): only for
                # existing accounts – the address is also used in the page's JavaScript
                assert(@@user_info.include?(parts[2]))
                user_email = parts[2]
            end
        elsif path == 'index'
            if @session_user
                if @session_device
                    if @session_device == 'bib-mobile'
                        redirect "#{WEB_ROOT}/bib_scan", 302
                        return
                    end
                    redirect "#{WEB_ROOT}/bib_browse", 302
                    return
                elsif user_with_role_logged_in?(:schulbuchverein)
                    path = 'upload_schulbuchverein_bank_statement'
                else
                    path = 'timetable'
                end
            else
                if @session_device
                    path = 'bib_login'
                else
                    path = 'login'
                end
            end
        elsif path == 'schema'
            if admin_logged_in?
                command = "neo4j_bolt -h neo4j:7687 visualize | dot -Tsvg > /gen/schema-i6wbb4YtA5l2BzdNjedMtd.svg"
                system(command)
            end
        end
        if user_logged_in? && @session_user[:is_monitor]
            if @session_user[:email] == "monitor-silentium@#{SCHUL_MAIL_DOMAIN}"
                # Buchungen-Monitor, außer der Zeugniskonferenzen-Schalter fürs Silentium ist an
                path = get_monitor_zeugniskonferenzen()['silentium'] ? 'monitor' : 'monitor_buchungen'
            else
                path = 'monitor'
            end
        elsif path == 'monitor' && request.path.split('/')[2] == 'silentium'
            # Vorschau in manage_monitor.html; die Templates prüfen selbst per require_monitor_or_user_who_can_manage_monitors!
            path = get_monitor_zeugniskonferenzen()['silentium'] ? 'monitor' : 'monitor_buchungen'
        end
        if path == 'timetable'
            redirect "#{WEB_ROOT}/", 302 unless @session_user
            if teacher_logged_in? || tablet_logged_in? || can_see_all_timetables_logged_in?
                parts = request.path.split('/')
                timetable_id = parts[2]
                if tablet_logged_in?
                    tablet_id = @session_user[:tablet_id]
                    tablet_info = @@tablets[tablet_id] || {}
                    if tablet_info[:school_streaming]
                        today = DateTime.now.strftime('%Y-%m-%d')
                        results = neo4j_query(<<~END_OF_QUERY, {:tablet_id => tablet_id, :today => today})
                            MATCH (t:Tablet {id: $tablet_id})<-[:WHICH]-(b:Booking {datum: $today, confirmed: true})-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
                            RETURN b, i, l
                        END_OF_QUERY
                        fixed_timetable_data = {:events => []}
                        results.each do |item|
                            booking = item['b']
                            lesson = item['l']
                            lesson_key = lesson[:key]
                            lesson_info = item['i']
                            lesson_data = @@lessons[:lesson_keys][lesson_key]
                            event = {
                                :lesson => true,
                                :lesson_key => lesson_key,
                                :lesson_offset => lesson_info[:offset],
                                :datum => booking[:datum],
                                :start => "#{booking[:datum]}T#{booking[:start_time]}",
                                :end => "#{booking[:datum]}T#{booking[:end_time]}",
                                :label => "<b>#{@@faecher[lesson_data[:fach]] || lesson_data[:fach]}</b> (#{lesson_data[:klassen].join(', ')})",
                                :data => {:lesson_jitsi => true}
                            }
                            fixed_timetable_data[:events] << event
                        end
                    end
                end
            end
            if schueler_logged_in?
                @@lesson_notes_for_session_user_cache ||= {}
                @@lesson_notes_for_session_user_last_timestamp ||= 0
                rows = neo4j_query(<<~END_OF_QUERY, {:ts => @@lesson_notes_for_session_user_last_timestamp})
                    MATCH (u:User)<-[:BY]-(n:LessonNote)-[:FOR]->(i:LessonInfo)-[:BELONGS_TO]->(l:Lesson)
                    WHERE n.updated >= $ts
                    RETURN u.email, n.text, i.offset, l.key, n.updated;
                END_OF_QUERY
                rows.each do |row|
                    @@lesson_notes_for_session_user_last_timestamp = row['n.updated'] if row['n.updated'] > @@lesson_notes_for_session_user_last_timestamp
                    @@lesson_notes_for_session_user_cache[row['u.email']] ||= {}
                    @@lesson_notes_for_session_user_cache[row['u.email']][row['l.key']] ||= {}
                    @@lesson_notes_for_session_user_cache[row['u.email']][row['l.key']][row['i.offset']] = row['n.text']
                end
                lesson_notes_for_session_user = @@lesson_notes_for_session_user_cache[@session_user[:email]] || {}
            end
        elsif path == 'messages'
            unless @session_user
                redirect "#{WEB_ROOT}/", 302
            else
                # which messages are new (before this visit marks them as
                # seen) and the senders' profile pictures
                messages_preview[:new_ids] = get_unread_messages(Time.now.to_i + 1)
                neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email]).each do |row|
                    MATCH (c)-[:TO]->(:User {email: $email})
                    WHERE (c:TextComment OR c:AudioComment OR c:Message)
                    MATCH (c)-[:FROM]->(a:User)
                    RETURN DISTINCT a.email
                END_OF_QUERY
                    nc_login = (@@user_info[row['a.email']] || {})[:nc_login]
                    next if nc_login.nil? || nc_login.empty?
                    messages_preview[:nc_logins][row['a.email']] = nc_login
                end
                neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email])
                    MATCH (c)-[ruc:TO]->(:User {email: $email})
                    WHERE (c:TextComment OR c:AudioComment OR c:Message)
                    SET ruc.seen = true
                END_OF_QUERY
                sent_messages = neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email]).map { |x| {:info => x['m'], :recipient => x['r.email']} }
                    MATCH (m:Message)-[:FROM]->(u:User {email: $email})
                    WHERE COALESCE(m.deleted, false) = false
                    WITH m
                    OPTIONAL MATCH (m)-[:TO]->(r:User)
                    RETURN m, r.email
                    ORDER BY m.created DESC, m.id;
                END_OF_QUERY
                temp = {}
                temp_order = []
                sent_messages.each do |x|
                    unless temp[x[:info][:id]]
                        t = Time.at(x[:info][:created])
                        temp[x[:info][:id]] = {
                            :recipients => [],
                            :date => t.strftime('%Y-%m-%d'),
                            :dow => t.wday,
                            :mid => x[:info][:id]
                        }
                        # the time in the list of sent messages
                        temp[x[:info][:id]][:timestamp] = x[:info][:created]
                        temp_order << x[:info][:id]
                    end
                    temp[x[:info][:id]][:recipients] << x[:recipient]
                end
                sent_messages = temp_order.map { |x| temp[x] }
            end
        elsif path == 'events'
            unless user_with_role_logged_in?(:can_create_events)
                redirect "#{WEB_ROOT}/", 302
            else
                # what is coming and the last four weeks, older events on
                # demand (/api/get_events_archive)
                stored_events = organized_events(@session_user[:email], events_recent_from, nil)
                pv_events_archive = organized_events_archive_years(@session_user[:email], events_recent_from)
                external_users_for_session_user = external_users_for_session_user()
            end
        elsif path == 'groups'
            unless user_with_role_logged_in?(:can_write_messages)
                redirect "#{WEB_ROOT}/", 302
            else
                stored_groups = neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email]).map { |x| {:info => x['g'], :recipient => x['u.email']} }
                    MATCH (g:Group)-[:DEFINED_BY]->(ou:User {email: $email})
                    WHERE COALESCE(g.deleted, false) = false
                    WITH g
                    OPTIONAL MATCH (u)-[r:IS_PART_OF]->(g)
                    WHERE (u:User OR u:ExternalUser OR u:PredefinedExternalUser) AND COALESCE(r.deleted, false) = false
                    RETURN g, u.email
                    ORDER BY g.created DESC, g.id;
                END_OF_QUERY
                external_users_for_session_user = external_users_for_session_user()
                temp = {}
                temp_order = []
                stored_groups.each do |x|
                    unless temp[x[:info][:id]]
                        temp[x[:info][:id]] = {
                            :recipients => [],
                            :gid => x[:info][:id],
                            :info => x[:info]
                        }
                        temp_order << x[:info][:id]
                    end
                    temp[x[:info][:id]][:recipients] << x[:recipient]
                end
                stored_groups = temp_order.map do |x|
                    e = temp[x]
                    e
                end
            end
        elsif path == 'angebote'
            unless user_with_role_logged_in?(:can_manage_angebote)
                redirect "#{WEB_ROOT}/", 302
            else
                stored_angebote = get_angebote()
            end
        elsif path == 'profil'
            unless user_logged_in?
                redirect "#{WEB_ROOT}/", 302
            else
                angebote_for_session_user = get_angebote_for_session_user()
            end
        elsif path == 'polls'
            unless user_with_role_logged_in?(:can_create_polls)
                redirect "#{WEB_ROOT}/", 302
            else
                stored_polls = neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email]).map { |x| {:info => x['p'], :recipient => x['u.email']} }
                    MATCH (p:Poll)-[:ORGANIZED_BY]->(ou:User {email: $email})
                    WHERE COALESCE(p.deleted, false) = false
                    WITH p
                    OPTIONAL MATCH (u)-[r:IS_PARTICIPANT]->(p)
                    WHERE (u:User OR u:ExternalUser OR u:PredefinedExternalUser) AND COALESCE(r.deleted, false) = false
                    RETURN p, u.email
                    ORDER BY p.created DESC, p.id;
                END_OF_QUERY
                external_users_for_session_user = external_users_for_session_user()
                temp = {}
                temp_order = []
                stored_polls.each do |x|
                    unless temp[x[:info][:id]]
                        temp[x[:info][:id]] = {
                            :pid => x[:info][:id],
                            :poll => x[:info],
                            :created => Time.at(x[:info][:created]).strftime('%Y-%m-%d')
                        }
                        temp_order << x[:info][:id]
                    end
                end
                stored_polls = temp_order.map { |x| temp[x] }

                # Two part query, step one: first, fetch all polls and poll runs, but without the participants
                # (otherwise we'll get lots of redundancy and traffic galore)
                stored_poll_runs = neo4j_query(<<~END_OF_QUERY, :email => @session_user[:email]).map { |x| {:info => x['pr'], :pid => x['pid'], :response_count => x['response_count']} }
                    MATCH (pr:PollRun)-[:RUNS]->(p:Poll)-[:ORGANIZED_BY]->(ou:User {email: $email})
                    WHERE COALESCE(pr.deleted, false) = false
                    AND COALESCE(p.deleted, false) = false
                    WITH pr, p
                    OPTIONAL MATCH (pu)<-[:RESPONSE_BY]-(prs:PollResponse)-[:RESPONSE_TO]->(pr)
                    WHERE (pu:User OR pu:ExternalUser OR pu:PredefinedExternalUser)
                    RETURN pr, p.id AS pid, COUNT(prs) as response_count
                    ORDER BY pr.start_date ASC, pr.start_time ASC;
                END_OF_QUERY
                temp = {}
                temp_order = []
                stored_poll_runs.each do |x|
                    unless temp[x[:info][:id]]
                        temp[x[:info][:id]] = {
                            :recipients => [],
                            :prid => x[:info][:id],
                            :pid => x[:pid],
                            :info => x[:info],
                            :response_count => x[:response_count]
                        }
                        temp_order << x[:info][:id]
                    end
                end

                # Step 2: now fetch participants for every poll run
                participants = neo4j_query(<<~END_OF_QUERY, :poll_run_ids => temp_order).map { |x| {:prid => x['prid'], :user_email => x['user_email']} }
                    MATCH (pr:PollRun)
                    WHERE pr.id IN $poll_run_ids
                    WITH pr
                    OPTIONAL MATCH (u)-[r:IS_PARTICIPANT]->(pr)
                    WHERE (u:User OR u:ExternalUser OR u:PredefinedExternalUser) AND COALESCE(r.deleted, false) = false
                    RETURN pr.id AS prid, u.email AS user_email;
                END_OF_QUERY
                participants.each do |row|
                    temp[row[:prid]][:recipients] << row[:user_email]
                end

                stored_poll_runs = temp_order.map { |x| temp[x] }
            end
        end

        new_messages_count = 0
        unread_message_ids = []
        if user_logged_in?
            timetable_id ||= @session_user[:id]
            unread_message_ids = get_unread_messages(now)
            new_messages_count = unread_message_ids.size
        end

        @page_title = ''
        @page_description = ''

        font_family = (@session_user || {})[:font]
        font_family = 'Alegreya' if path == 'monitor'
        font_family = 'Alegreya' if %w(bib-mobile bib-station bib-station-with-printer).include?(@session_device)
        color_scheme = (@session_user || {})[:color_scheme]
        font_family = 'Alegreya' unless AVAILABLE_FONTS.include?(font_family)
        unless color_scheme =~ /^[ld][0-9a-f]{18}[0-9]?$/
            unless user_logged_in?
                color_scheme = pick_random_color_scheme()
            else
                color_scheme = @@standard_color_scheme
            end
        end
        if color_scheme.size < 20
            color_scheme += '0'
        end
        if path == 'monitor' || path == 'monitor_buchungen'
            # the hallway monitor in the new design: only curated schemes
            color_scheme = monitor_neu? ? monitor_neu_color_scheme : pick_random_color_scheme()
        end
        rendered_something = @@renderer.render(["##{color_scheme[1, 6]}", "##{color_scheme[7, 6]}", "##{color_scheme[13, 6]}"], (@session_user || {})[:email])
        trigger_update_images() if rendered_something
        color_palette = color_palette_for_color_scheme(color_scheme)

        unless path.include?('/')
            unless path.include?('.') || path[0] == '_'
                original_path = path.dup

                path = File::join('/static', path) + '.html'
                # a page that doesn't exist: a page that says so (in the
                # template, with the navigation for whoever is logged in)
                unless File::exist?(path)
                    path = '/static/404.html'
                    status 404
                end
                if File::exist?(path)
                    content = File::read(path, :encoding => 'utf-8')

                    if original_path == 'c'
                        parts = request.path.split('/')
                        login_tag = parts[2]
                        login_code = parts[3]

                        login_row = neo4j_query_expect_one(<<~END_OF_QUERY, {:tag => login_tag})
                            MATCH (l:LoginCode {tag: $tag})-[:BELONGS_TO]->(u:User)
                            RETURN COALESCE(l.method, 'email') AS method, l.sms_fallback AS sms_fallback, u.email AS email;
                        END_OF_QUERY
                        login_method = login_row['method']
                        login_hint = otp_login_hint(login_row['email'], login_method, login_row['sms_fallback'])
                    end

                    template_path = '_template'
                    template_path = "/static/#{template_path}.html"
                    @template ||= {}
                    @template[template_path] ||= File::read(template_path, :encoding => 'utf-8')

                    s = @template[template_path].dup
                    s.sub!('#{CONTENT}', content)
                    s.gsub!('{BRAND}', SCHUL_NAME)
                    purge_missing_sessions()
                    page_css = ''
                    if File::exist?(path.sub('.html', '.css'))
                        page_css = "<style>\n#{File::read(path.sub('.html', '.css'))}\n</style>"
                    end
                    s.sub!('#{PAGE_CSS_HERE}', page_css)
                    compiled_js_sha1 = @@compiled_files[:js][:sha1]
                    compiled_css_sha1 = @@compiled_files[:css][:sha1]
                    meta_tags = ''
                    # the typing trainer: its own manifest (before the site's – the first counts)
                    meta_tags = "<link href=\"/typing.webmanifest\" rel=\"manifest\">" if path == '/static/typing.html'

                    # Shared sub-templates are part of the page source; then every #{...}
                    # is evaluated once, never its output (see page_template.rb).
                    s = PageTemplate.expand_includes(s)
                    s = PageTemplate.evaluate(s) do |code|
                        begin
                            eval(code)
                        rescue
                            debug "Error while evaluating for #{(@session_user || {})[:email]}:"
                            debug code
                            raise
                        end
                    end
                    s.gsub!('<!--PAGE_TITLE-->', @page_title)
                    s.gsub!('<!--PAGE_DESCRIPTION-->', @page_description)
                    s
                else
                    status 404
                end
            else
                status 404
            end
        else
            status 404
        end
    end
end
