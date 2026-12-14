# Login attempts for the admins (admin page, »Anmeldeversuche« per person):
# when someone asked for a code, how it went out, wrong codes, resends, and
# whether they got in. Never the code or the address typed. Recorded in
# include/login.rb (LoginAttempt nodes), kept for KEEP_DAYS days and at most
# KEEP_PER_USER per person.
module LoginLog
    KEEP_DAYS = 30
    KEEP_PER_USER = 20

    def self.clock(ts)
        Time.at(ts.to_i).strftime('%H:%M')
    end

    # entry: :ts, :valid_to, :method ('email', 'sms', 'otp'), :sent (true,
    # false or nil), :sms_fallback, :resends, :wrong, :step ('second' once
    # the first of two factors was right), :done (ts), :blocked
    def self.describe(entry, now = Time.now)
        e = entry.transform_keys(&:to_sym)
        head = "#{Time.at(e[:ts].to_i).strftime('%d.%m., %H:%M')}: "
        return head + 'Kein Code verschickt, es waren schon zu viele Anmeldeversuche offen.' if e[:blocked]
        parts = []
        way = e[:method] == 'sms' ? 'SMS' : 'E-Mail'
        if e[:method] == 'otp'
            parts << 'Anmeldung mit Code aus der Authenticator-App'
        elsif e[:sent] == false
            parts << "Die #{way} mit dem Code konnte nicht verschickt werden"
        else
            parts << "Code per #{way} verschickt" + (e[:sms_fallback] ? ' (SMS war gerade nicht möglich)' : '')
        end
        resends = e[:resends].to_i
        parts << "#{resends}-mal noch einmal per E-Mail geschickt" if resends > 0
        wrong = e[:wrong].to_i
        parts << (wrong == 1 ? '1 falscher Code' : "#{wrong} falsche Codes") if wrong > 0
        parts << 'Erster Code richtig, der zweite Faktor fehlt' if e[:step] == 'second' && !e[:done]
        parts << if e[:done]
            "Angemeldet um #{clock(e[:done])}"
        elsif e[:valid_to].to_i >= now.to_i
            "Noch offen, der Code gilt bis #{clock(e[:valid_to])}"
        else
            'Nicht angemeldet, der Code ist abgelaufen'
        end
        head + parts.join('. ') + '.'
    end
end
