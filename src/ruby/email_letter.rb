require 'prawn'
require 'prawn/measurement_extensions'
require 'prawn/qrcode'
require 'rqrcode'
require 'cgi'

# The E-Mail-Brief: one page per student with the access data of their
# mailbox and of their parents' (eltern.…) – in class 5 the parents set up
# both. Main.print_email_letters collects the data, this lays it out.
#
# The message (reported: mailboxes with simple self-chosen passwords were
# locked by the provider): keep the password, let the app or the browser
# store it, never type it. Next to each mailbox a QR code leads to its setup
# page (/postfach/<token>, see MailProfile): Apple devices install a profile
# with everything filled in, others copy address and password. That page
# shows what the letter shows; it never leads into the dashboard.
#
# Printed in black and white mostly: only black, greys and white, nothing
# that needs colour to be understood.
#
# letters: [{:first_name, :display_name, :klasse,
#   :mailboxes => [[address, password, setup_url], …]}] (the student's
#   mailbox, then the parents')
# settings: {:school_an_dativ, :school, :web_root, :domain, :imap, :smtp,
#   :contact_akkusativ, :contact_email, :fonts}
# reset: addresses reset to the password in the letter, at reset_at (they
#   are marked: a password chosen by oneself no longer applies)
module EmailLetter
    def self.settings_from_config
        {
            :school_an_dativ => SCHUL_NAME_AN_DATIV, :school => SCHUL_NAME, :web_root => WEB_ROOT, :domain => SCHUL_MAIL_DOMAIN,
            :imap => SCHUL_MAIL_LOGIN_IMAP_HOST, :smtp => SCHUL_MAIL_LOGIN_SMTP_HOST,
            :contact_akkusativ => WEBSITE_MAINTAINER_NAME_AKKUSATIV, :contact_email => WEBSITE_MAINTAINER_EMAIL,
            :fonts => '/app/fonts',
        }
    end

    # colours: one deep blue for accents, soft tints for surfaces – on a
    # black-and-white printer the tints become light grey, the blue dark
    # grey; nothing depends on colour alone
    INK = '1A1A1A'
    MUTED = '4A4A4A'
    ACCENT = '1E4E8C'
    TINT = 'EAF1F9'
    DO_TINT = 'EAF5EE'
    DO_INK = '1E6B3A'
    DONT_TINT = 'FBEDEC'
    DONT_INK = 'A8322A'
    LINE = 'C9D3DE'
    # the longest address: eltern. + 23 characters (the provider's limit,
    # enforced when the dashboard makes an address) + @ + the domain
    LONGEST_LOCAL_PART = 7 + 23

    def self.render(letters, settings, reset: [], reset_at: nil)
        reset = reset.map { |x| x.to_s.downcase }
        reset_day = Time.at((reset_at || Time.now).to_i).strftime('%d.%m.%Y')
        st = settings
        e = lambda { |x| CGI.escapeHTML(x.to_s) }
        Prawn::Document.new(:page_size => 'A4', :page_layout => :portrait, :margin => 0) do
            font_families.update('AlegreyaSans' => {
                :normal => "#{st[:fonts]}/AlegreyaSans-Regular.ttf",
                :italic => "#{st[:fonts]}/AlegreyaSans-Italic.ttf",
                :bold => "#{st[:fonts]}/AlegreyaSans-Bold.ttf",
                :bold_italic => "#{st[:fonts]}/AlegreyaSans-BoldItalic.ttf",
            })
            # address and password: a typewriter font (0/O, l/1), the one of
            # the dashboard (src/static/fonts, as TTF for Prawn)
            font_families.update('Mono' => { :normal => "#{st[:fonts]}/0xProtoNerdFontMono-Regular.ttf" })
            left = 18.mm
            width = 174.mm
            # the text column of a mailbox card (see below) and the size at
            # which the longest possible address fits on one line: the same
            # on every letter
            text_column = width - 5.mm - 27.mm - 8.mm - 5.mm
            longest = 'm' * (LONGEST_LOCAL_PART + 1 + [st[:domain].to_s.size, 25].max)
            mono_size = 12.0
            font('Mono') { mono_size = [12.0, text_column / width_of(longest, size: 1) * 0.98].min }

            # text in a box at (x, y) with a known width; returns its height
            put = lambda do |t, x, y, w, size: 10.5, style: :normal, color: INK, leading: 1.5, align: :left, family: 'AlegreyaSans'|
                h = 0
                font(family) do
                    h = height_of(t, width: w, size: size, style: style, leading: leading, inline_format: true)
                    fill_color color
                    text_box(t, at: [x, y], width: w, height: h + 2, size: size, style: style, leading: leading,
                             inline_format: true, align: align, overflow: :expand)
                end
                fill_color INK
                h
            end

            check = lambda do |x, y, color|
                stroke_color color
                line_width 1.6
                cap_style :round
                join_style :round
                stroke { move_to(x, y - 2.2.mm); line_to(x + 1.3.mm, y - 3.4.mm); line_to(x + 3.4.mm, y - 0.9.mm) }
                stroke_color INK
            end
            cross = lambda do |x, y, color|
                stroke_color color
                line_width 1.6
                cap_style :round
                stroke { move_to(x + 0.4.mm, y - 0.8.mm); line_to(x + 3.0.mm, y - 3.4.mm) }
                stroke { move_to(x + 3.0.mm, y - 0.8.mm); line_to(x + 0.4.mm, y - 3.4.mm) }
                stroke_color INK
            end

            letters.each_with_index do |letter, page|
                start_new_page if page > 0
                font('AlegreyaSans') do
                    y = 297.mm

                    # a thin band of the accent colour at the top
                    fill_color ACCENT
                    fill_rectangle([0, y], 210.mm, 4.mm)
                    y -= 14.mm

                    # header: school, title, for whom
                    y -= put.(e.(st[:school]), left, y, width, size: 10.5, color: MUTED) + 1.mm
                    y -= put.('<b>Dein E-Mail-Postfach</b>', left, y, width, size: 24, color: ACCENT, leading: 0) + 1.5.mm
                    y -= put.("für #{e.(letter[:display_name])} (#{e.(letter[:klasse])}) und die Eltern", left, y, width, size: 12, color: INK) + 6.mm

                    # new students get a welcome; a letter sent again after a
                    # reset says so instead
                    again = letter[:mailboxes].any? { |address, _, _| reset.include?(address.downcase) }
                    intro = if again
                        "Hallo #{e.(letter[:first_name])}, hier sind noch einmal die Zugangsdaten eurer beiden Postfächer. " +
                        'Was sich geändert hat, steht beim Postfach.'
                    else
                        "Hallo #{e.(letter[:first_name])}, herzlich willkommen #{e.(st[:school_an_dativ])} #{e.(st[:school])}! " +
                        'Du bekommst ein eigenes E-Mail-Postfach und deine Eltern eins für sich. Darüber kommt alles Wichtige ' +
                        'aus der Schule, auch die Anmeldecodes für das Dashboard. Richtet bitte beide gleich ein, am besten zusammen: ' +
                        'Es dauert nur ein paar Minuten.'
                    end
                    y -= put.(intro, left, y, width, size: 11, leading: 2) + 6.mm

                    # the two mailboxes: QR code first (the first thing to do),
                    # then address and password
                    letter[:mailboxes].each_with_index do |(address, password, url), i|
                        was_reset = reset.include?(address.downcase)
                        h = was_reset ? 44.mm : 38.mm
                        fill_color TINT
                        fill_rounded_rectangle([left, y], width, h, 3.mm)
                        # the QR code on white, the call to action under it
                        qr = 27.mm
                        qx = left + 5.mm
                        qy = y - (h - qr - 5.mm) / 2
                        fill_color 'FFFFFF'
                        fill_rounded_rectangle([qx - 1.5.mm, qy + 1.5.mm], qr + 3.mm, qr + 3.mm, 2.mm)
                        fill_color INK
                        bounding_box([qx, qy], width: qr, height: qr) do
                            render_qr_code(RQRCode::QRCode.new(url, level: :m), stroke: false, extent: qr)
                        end
                        put.('<b>Scannen und einrichten</b>', qx - 4.mm, qy - qr - 2.mm, qr + 8.mm, size: 8.5, color: ACCENT, align: :center)
                        # the data
                        tx = qx + qr + 8.mm
                        tw = left + width - tx - 5.mm
                        ty = y - 5.mm
                        ty -= put.("<b>#{i == 0 ? 'Dein Postfach' : 'Postfach deiner Eltern'}</b>", tx, ty, tw, size: 13, color: ACCENT) + 2.5.mm
                        ty -= put.('E-Mail-Adresse', tx, ty, tw, size: 8.5, color: MUTED) + 0.5.mm
                        ty -= put.(e.(address), tx, ty, tw, size: mono_size, family: 'Mono') + 2.5.mm
                        ty -= put.('Passwort', tx, ty, tw, size: 8.5, color: MUTED) + 1.mm
                        # the password as large as the address, not highlighted (the QR
                        # code saves typing it); a typewriter font tells 0/O and l/1 apart
                        ty -= put.(e.(password), tx, ty, tw, size: mono_size, family: 'Mono') + 2.mm
                        if was_reset
                            put.("<b>Seit dem #{reset_day} gilt wieder dieses Passwort.</b> Ein selbst gewähltes gilt nicht mehr.", tx, ty - 0.5.mm, tw, size: 9.5, color: DONT_INK)
                        end
                        y -= h + 4.mm
                    end

                    # three steps side by side
                    y -= 2.mm
                    y -= put.('<b>So geht es</b>', left, y, width, size: 14, color: ACCENT) + 3.mm
                    steps = [
                        ['Scannen', 'Den QR-Code neben dem Postfach mit der Kamera des Handys scannen.'],
                        ['Einrichten', '<b>iPhone, iPad, Mac:</b> »Auf diesem Gerät einrichten« tippen. <b>Android:</b> Adresse und Passwort kopieren und in der Mail-App einfügen.'],
                        ['Wiederholen', 'Das Gleiche mit dem zweiten QR-Code.' + (again ? ' Läuft ein Postfach schon in eurer Mail-App, ist dort nichts zu tun.' : '')],
                    ]
                    col = (width - 2 * 6.mm) / 3
                    heights = steps.each_with_index.map do |(title, body), k|
                        x = left + k * (col + 6.mm)
                        fill_color ACCENT
                        fill_circle([x + 3.8.mm, y - 3.8.mm], 3.8.mm)
                        put.("<b>#{k + 1}</b>", x, y - 1.4.mm, 7.6.mm, size: 11.5, color: 'FFFFFF', align: :center, leading: 0)
                        put.("<b>#{title}</b>", x + 10.mm, y - 1.6.mm, col - 10.mm, size: 11.5, leading: 0)
                        10.mm + put.(body, x, y - 10.mm, col, size: 10, leading: 1.5)
                    end
                    y -= heights.max + 7.mm

                    # keeping it safe: do and don't
                    y -= put.('<b>Damit eure Postfächer sicher bleiben</b>', left, y, width, size: 14, color: ACCENT) + 3.mm
                    dos = ['<b>Das Passwort speichern lassen:</b> von der Mail-App, dem Browser oder einem Passwort-Manager. Dann müsst ihr es nie eintippen.',
                           '<b>Diesen Brief sicher aufbewahren.</b> Er ist der Schlüssel zu euren E-Mails und damit auch zum Dashboard.']
                    donts = ['<b>Kein einfaches Passwort wählen,</b> auch nicht fürs Webmail. Es wird von außen erraten, dann sperrt der E-Mail-Anbieter das Postfach.',
                             '<b>Den Brief nicht weitergeben,</b> nicht abfotografieren und verschicken, nicht herumliegen lassen.']
                    half = (width - 5.mm) / 2
                    box_h = [[dos, half], [donts, half]].map do |items, w|
                        12.mm + items.map { |t| height_of(t, width: w - 16.mm, size: 10, leading: 1.5, inline_format: true) + 2.5.mm }.sum + 2.mm
                    end.max
                    [[dos, 'So ist es richtig', DO_TINT, DO_INK, check], [donts, 'Bitte nicht', DONT_TINT, DONT_INK, cross]].each_with_index do |(items, title, tint, ink, mark), k|
                        x = left + k * (half + 5.mm)
                        fill_color tint
                        fill_rounded_rectangle([x, y], half, box_h, 3.mm)
                        put.("<b>#{title}</b>", x + 5.mm, y - 4.mm, half - 10.mm, size: 11.5, color: ink)
                        iy = y - 12.mm
                        items.each do |t|
                            mark.(x + 5.mm, iy, ink)
                            iy -= put.(t, x + 11.mm, iy, half - 16.mm, size: 10, leading: 1.5) + 2.5.mm
                        end
                    end
                    y -= box_h + 7.mm

                    # stuck: small print at the bottom
                    stroke_color LINE
                    line_width 0.6
                    stroke_horizontal_line(left, left + width, at: y)
                    y -= 3.5.mm
                    y -= put.("<b>Passwort geändert und vergessen oder Postfach gesperrt?</b> Sag deiner Klassenleitung Bescheid oder schreibt an " +
                              "#{e.(st[:contact_akkusativ])} (#{e.(st[:contact_email])}). Dann gilt wieder das Passwort aus diesem Brief.",
                              left, y, width, size: 9.5, color: MUTED) + 1.5.mm
                    put.("<b>Ohne QR-Code:</b> eingehend #{e.(st[:imap])} (Port 993, SSL/TLS), ausgehend #{e.(st[:smtp])} (Port 465, SSL/TLS), " +
                         "Benutzername ist die E-Mail-Adresse. Anleitungen: #{e.(st[:web_root])}/hilfe",
                         left, y, width, size: 9.5, color: MUTED)

                    # name and class in the corner, as before: for sorting the
                    # printed letters of a class
                    put.("#{e.(letter[:display_name])} <b>(#{e.(letter[:klasse])})</b>", left, 13.mm, width, size: 10, color: MUTED, align: :right)
                end
            end
        end.render
    end
end
