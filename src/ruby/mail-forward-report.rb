#!/usr/bin/env ruby
# What happened to the mails sent to mailing lists (stored by the mail
# forwarder in /mails, see mail_forwarding.rb). Runs in the mail_forwarder
# container:
#
#   ./config.rb exec mail_forwarder ruby mail-forward-report.rb [options]
#
#   --since 2026-11-15   only mails from that day on (default: 30 days ago)
#   --to krishna         only mails to addresses containing this, and for each
#                        what happened to that address (sent with the mail
#                        server's reply, refused, still pending)
#   --list eltern.5b     only mails to lists containing this
#
# "sent" means the mail server accepted the mail for that address; whatever
# happens afterwards (spam filter, full mailbox, a forwarding rule of that
# mailbox) is up to the provider – its reply below carries an ID its
# support can trace. Server replies are kept since mid-December 2026; older mails
# only know sent or refused.

require 'mail'
require 'date'
require './mail_forwarding.rb'

options = {:since => Date.today - 30}
args = ARGV.dup
until args.empty?
    key = args.shift
    value = args.shift
    abort "Missing value for #{key}" if value.nil?
    case key
    when '--since' then options[:since] = Date.parse(value)
    when '--to' then options[:to] = value
    when '--list' then options[:list] = value
    else abort "Unknown option #{key} (--since, --to, --list)"
    end
end

list_domain = nil
begin
    require './credentials.rb'
    list_domain = MAILING_LIST_EMAIL.split('@').last
rescue LoadError, NameError
end

rows = MailForwarding.report(ENV['MAILS_DIR'] || '/mails', since: options[:since], to: options[:to], list: options[:list], list_domain: list_domain)
rows.each do |row|
    puts "#{row[:date].strftime('%d.%m.%Y %H:%M')}  #{row[:subject]}"
    puts "    from #{row[:from]} to #{row[:lists].join(', ')}"
    puts "    #{row[:sent]} sent, #{row[:failed]} refused, #{row[:pending]} pending (#{row[:state]}, /mails/#{row[:dir]})"
    (row[:matches] || []).each do |m|
        at = m[:ts] ? " at #{Time.at(m[:ts]).strftime('%d.%m. %H:%M:%S')}" : ''
        puts "    #{m[:to]}: #{m[:result]}#{at}#{m[:reply] ? " – #{m[:reply]}" : ''}"
    end
end
puts "#{rows.size} mail(s)"
