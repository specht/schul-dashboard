# Gestaltung: Regeln für das neue Design

Dieses Handbuch hält fest, wie das neue Design des Dashboards aussieht und
sich verhält. Es gilt für alles, was im neuen Design läuft, und für alle, die
daran arbeiten, Menschen wie KI-Agenten. Wer eine Seite umbaut oder neu
anlegt, richtet sich danach; wer eine neue Entscheidung trifft, trägt sie hier
ein, damit die nächste Änderung sie kennt.

Das neue Design ist zunächst eine Vorschau, die man im Profil einschaltet.
Beide Designs laufen nebeneinander, mit denselben Seiten.

## 1. Grundsätze

- **Ruhig.** Wenig Rahmen, wenig Farbe, keine Effekte um ihrer selbst willen.
  Farbe zeigt, was wichtig ist: die eine Hauptaktion, das Fach, den Status.
- **Inhalt vor Rahmen.** Kästen, Linien und Schatten trennen nur, wo es
  nötig ist. Was zusammengehört, steht beieinander; was getrennt ist, hat
  Abstand.
- **Gleiches sieht gleich aus.** Ein Knopf, eine Liste, ein Dialog verhalten
  sich auf jeder Seite gleich.
- **Für alle Geräte.** Jede Seite funktioniert am Handy, am Tablet und am
  Desktop, hell und dunkel, mit jedem Farbschema.
- **Das alte Design bleibt, wie es ist.** Solange beide Designs laufen, darf
  eine Änderung für das neue Design das alte nicht verändern, auch nicht um
  ein Pixel.

## 2. Wohin der Code gehört

- **Eine Seite, zwei Rahmen.** Seiten werden nicht kopiert (keine
  `foo.v2.html`). `_template.html` lädt den Rahmen, den die Person gewählt
  hat.
- **Server:** `ui_preview?` (`include/design_preview.rb`) entscheidet. Alles,
  was nur das neue Design braucht, steht hinter dieser Abfrage.
- **Browser:** Seitenverhalten für das neue Design prüft
  `document.body.classList.contains('ui-preview')`.
- **Styles:**
  - `src/static/preview.css`: Rahmen, Tokens und alles, was viele Seiten
    teilen (Knöpfe, Dialoge, Tabellen, Formulare).
  - `src/static/preview/<bereich>.css`: was nur einen Bereich betrifft
    (Nachrichten, Umfragen, Anmeldung …). Diese Dateien werden automatisch
    geladen. Regeln darin beginnen mit `.ui-preview` oder mit einer Klasse,
    die nur die Seite im neuen Design setzt, damit sie nicht in andere
    Seiten durchschlagen.
- **Skripte:** `src/static/preview.js` enthält nur Allgemeines (Navigation,
  Sheets, Menüs). Seitenlogik bleibt in der Seite. Muss eine Seite im alten
  Design Byte für Byte gleich bleiben, steht ihr Teil für das neue Design in
  `src/static/preview/<seite>.js`, den die Seite nur im neuen Design lädt
  (Beispiel: Termine). Braucht der Teil keine eigenen Daten vom Server,
  genügt `#{design_preview_page_script('<seite>')}` am Ende der Seite
  (Beispiel: Klassenmemory).
- **Achtung Tailwind:** Die Entwicklungsinstanz erzeugt `tailwind.css` neu,
  sobald sich Dateien unter `src/static` ändern, und liest dabei jedes Wort
  als möglichen Klassennamen, auch in Skripten (`if (!grid)` ergibt eine
  Klasse `!grid`). Ändert sich `tailwind.css` unerwartet, das Wort im Code
  umbenennen und die Datei zurücksetzen, nicht mit einchecken.
- **Seiten, die es nur im neuen Design gibt** (Beispiel: Terminfinder):
  in der ersten Zeile die Zugangsprüfung, direkt dahinter
  `#{this_page_is_only_in_the_new_design}` (alle anderen landen auf der
  Startseite); der Menüeintrag steht nur mit `ui_preview?` im Menü. Die
  Seite selbst lädt ihr Skript mit `design_preview_page_script`.
- **Prüfen, dass das alte Design gleich bleibt:** dieselbe Seite mit
  ausgeschalteter Vorschau vor und nach der Änderung vergleichen
  (Screenshots oder DOM), am Desktop und am Handy.

## 3. Der Rahmen

- **Desktop:** eine Seitenleiste links. Oben die Schule, dann Stundenplan,
  Nachrichten und Datentresor, darunter nach einer Linie je ein Eintrag für
  Unterricht, Lerngruppen, Schule und Verwaltung. Jeder öffnet sich wie ein
  Menü als Feld rechts daneben, nicht nach unten in der Leiste;
  Untergruppen darin nur als kleine Überschrift. Der Eintrag, in dem die
  aktuelle Seite liegt, ist in der Akzentfarbe markiert. Klassenarbeiten
  gehören zu »Schule«. Unten fest: Suche,
  die eigene Person (das Menü öffnet sich nach oben, unten bündig) und ganz
  unten eine leise Zeile mit ©, Impressum und dem GitHub-Symbol. Nur die
  Liste darüber scrollt. Menüs öffnen sich als Feld neben der Leiste, auf
  Höhe ihres Eintrags; sind sie länger als das Fenster, in Spalten.
- **Tablet:** dieselbe Leiste als schmale Symbolleiste, die Namen als
  Tooltip; die Felder öffnen sich genauso daneben.
- **Handy:** keine Kopfleiste. Unten eine Tab-Leiste (Lehrkräfte: Heute,
  Woche, Nachrichten, Unterricht, Mehr; Schülerinnen und Schüler: Heute, Woche,
  Aufgaben, Nachrichten, Mehr). »Mehr« ist ein Sheet mit Suche oben und den
  Einträgen als Kacheln, farbig nach Gruppe. Alle Kacheln folgen einem
  Muster (Symbol mittig über der Beschriftung, gleiche Höhe, die Symbole
  einer Reihe auf einer Linie, auch bei zweizeiliger Beschriftung), und jede
  Reihe ist voll: Bleiben in einer Gruppe Kacheln übrig, werden die
  letzten breiter (zwei übrig: je halbe Breite; eine übrig: die letzten
  vier als zwei Reihen zu zwei).
- **Suche:** überall mit `/` oder `Strg+K`. Sie findet Seiten, Lerngruppen,
  Personen und Links nach Name und Stichwort.
- **Die Seite selbst** steht auf einem Panel (`--pv-surface`, Radius 14 bis
  16 px) über dem Hintergrund des Farbschemas.

## 4. Farben

Farben kommen aus Tokens, nie als feste Werte in die Seite. Die Tokens
werden aus dem Farbschema berechnet (`design_tokens.rb`) und sind für hell
und dunkel auf Kontrast geprüft.

| Token | Wofür |
|---|---|
| `--pv-surface` | Fläche von Panels, Dialogen, Menüs |
| `--pv-ink`, `--pv-muted` | Text, leiser Text |
| `--pv-line` | Haarlinien und Rahmen |
| `--pv-hover` | Hover, leise Flächen (Chips, Status) |
| `--acc`, `--acc-ink` | die Hauptaktion und ihre Schrift |
| `--acc-soft`, `--acc-text` | leise Akzentflächen, Akzent als Textfarbe |
| `--subj-<fach>`, `--subj-<fach>-ink` | Fachfarbe und Schrift darauf |
| `--band-ink`, `--band-scrim` … | Schrift auf dem Hintergrundbild |

- **Kontrast:** Text mindestens 4,5 : 1, große Schrift 3 : 1. Wer die Tokens
  benutzt, hält das ein.
- **Rot** gibt es nur für Löschen und Fehler: als rote Schrift auf ruhigem
  Grund (`#b42318`, dunkel `#ff8f8f`), als volles Rot nur im
  Bestätigungsdialog.
- **Fächer** haben feste Farben aus dem Schema; das Fachkürzel steht immer
  dabei, Farbe ist nie das einzige Merkmal.
- **Farbschemata:** eine kuratierte Auswahl, dazu eigene Schemata aus drei
  Farben. Der Regler »Farbigkeit« dämpft die Spreizung der Fachfarben.
  Änderungen an Schema, Farbigkeit und hell/dunkel wirken sofort, ohne
  Neuladen; neue Elemente müssen das mitmachen (Tokens statt berechneter
  Werte).
- **Hell und dunkel** gibt es für jede Seite, unabhängig vom Farbschema
  (`body.dark`). Man wählt »Hell«, »Auto« oder »Dunkel« (im Menü als Zeile
  »Darstellung«, im Profil); »Auto« folgt dem Gerät, auch wenn es
  umschaltet, während die Seite offen ist. Der Server erfährt die
  Einstellung des Geräts über ein Cookie und liefert die Seite gleich
  passend aus; der übrige Code fragt weiter nur »hell oder dunkel?«
  (`@session_user[:dark]`, `ui_dark?`).

## 5. Schrift und Zahlen

- Text in `--pv-text`, Überschriften in `--pv-display`, Code und Kürzel bei
  Bedarf in `--pv-mono`. Nie eine Schrift fest eintragen: die Variablen
  wechseln mit der gewählten Schrift.
- Im Profil (»Darstellung«, »Schrift«) gibt es sechs Schriftpaare
  (Überschrift und Text), gespeichert in `u.ui_font`, auf der Seite als
  Klasse `pv-font-…` am `body` (`preview.css`, `include/fonts-v2/fonts.css`):
  - **Klar** (Standard): Bricolage Grotesque und Atkinson Hyperlegible Next.
    Beide haben kein Griechisch und einige Akzente nicht (ō, Vokale mit
    Breve wie ĕ ĭ ŏ ŭ); Fira Sans springt in der Schriftliste dahinter ein,
    in der Größe angeglichen (`size-adjust`).
  - **Sachlich**: Inter Tight und Inter.
  - **Buch**: Literata (Serifenschrift für das Lesen am Bildschirm).
  - **Freundlich**: M PLUS Rounded 1c (gerundet) und Manrope.
  - **Feder**: Alegreya (kalligrafische Überschriften) und Alegreya Sans.
  - **Verspielt**: Comfortaa (gerundete Überschriften) und Playpen Sans
    (lebhafte Handschrift für den Text, ohne ihre wechselnden Buchstabenformen,
    damit sie ruhig lesbar und klein bleibt).
  Manrope, Comfortaa und Playpen Sans haben kein polytonisches Griechisch,
  Manrope auch einzelne seltene Akzente nicht; dafür springt Fira Sans ein.
- Pflicht für jede Schrift: Latin-1 und Latin Extended-A (Akzente
  europäischer Sprachen, Makron ā ē ī ō ū für Latein) und Griechisch mit
  Tonos (U+0386–U+03CE, z. B. Ελληνικά, ά έ ή ί ό ύ ώ). Polytonisches
  Griechisch (Greek Extended, z. B. ἀρετή, ῥῆμα, ᾠδή) ist erwünscht, aber
  keine Bedingung; Fira Sans springt ein, wo eine Schrift es nicht hat. Eine neue Schrift kommt nur
  dazu, wenn ihre Dateien das nachweislich abdecken (mit fontTools geprüft,
  nicht nach Angabe der Anbieter), unter freier Lizenz (SIL OFL o. ä.),
  selbst gehostet als woff2 in den Teilmengen latin, latin-ext, greek (und
  greek-ext, wenn vorhanden) mit `unicode-range` und `font-display: swap`,
  damit Browser nur laden, was eine Seite braucht.
- Die Paare haben ungefähr dieselbe x-Höhe (`size-adjust`), damit Tab-Leiste,
  Tage, Chips und Karten bei jeder Schrift dieselben Breiten behalten.
- Zahlen, die untereinander stehen oder sich ändern (Uhrzeiten, Daten,
  Zähler), mit `font-variant-numeric: tabular-nums`.
- Wochentage vor Daten in fester Breite (`.pv-weekday`), damit die Daten
  eine Spalte bilden.
- **Gleiche Rolle, gleiche Größe:** Text mit derselben Aufgabe (Titel,
  Details, Zeit, Marker) hat in allen Varianten eines Bausteins dieselbe
  Größe, z. B. in Stunden, Terminen und Terminen aus einem externen
  Kalender. Die Größe steht einmal als Variable am Baustein, die Varianten
  nehmen die Variable, keine eigene Größe je Variante. Ein E2E-Test misst
  das, wo es schon einmal auseinanderlief.

## 6. Flächen und Abstände

- **Eine Fläche.** Auf dem Panel einer Seite liegt keine weitere Karte mit
  Rahmen, und in einer Karte keine graue Box. Wer gliedern will, nimmt
  Abschnitte mit Überschrift, eine Haarlinie (`--pv-line`) oder Abstand.
- **Listen** sind Zeilen mit Haarlinien dazwischen, keine Kästen. Ein Status
  darf eine schmale Akzentlinie am linken Rand bekommen.
- **Fakten** in einer leisen Zeile mit Kommas (»26 Teilnehmer, mit Namen«),
  nicht als Reihe von Pillen. Chips nur für Dinge, die man anklickt oder
  entfernt (Empfänger, Filter) oder für einen einzelnen Status.
- **Radien:** Panels und Dialoge 14 bis 16 px, Elemente darin 8 bis 12 px,
  Chips rund.
- **Leere Zustände:** ein kurzer, hilfreicher Satz, was hier erscheint und
  wie man anfängt. Keine gestrichelten Kästen.

## 6a. Seitentypen

Die meisten Seiten gehören zu einem dieser Typen; er bestimmt Breite,
Aktionen und das Verhalten am Handy.

| Typ | Beispiele | Breite am Desktop |
|---|---|---|
| Liste mit Aktionen | Umfragen, Termine, Verteiler, Gruppen | höchstens etwa 980 px |
| Tabelle | Kurslisten, Klassenlisten, Statistiken, Admin-Übersichten | volle Breite |
| Formular und Editor | Umfrage bearbeiten, Termin anlegen, Profil | höchstens etwa 980 px |
| Lesen und Verlauf | Nachrichten, Kursbuch, Hilfe | höchstens etwa 980 px (Nachrichten: Liste und Nachricht nebeneinander) |
| Überblick | Stundenplan, Monitore | volle Breite |

**Liste mit Aktionen**

- **Desktop und Tablet:** Titel und Hauptaktion in einer Zeile, darunter
  bei Bedarf Filter als Chips. Jede Zeile zeigt Titel und eine leise
  Faktenzeile, rechts ein bis zwei sichtbare Aktionen als leise
  Textknöpfe und »•••« für den Rest. Löschen, Kopieren und seltene
  Aktionen stehen immer im »•••«-Menü, nie in der Zeile.
- **Handy:** die Zeile selbst öffnet das Element (Pfeil »›« am Ende), alle
  Aktionen stehen im »•••«-Sheet. Die Hauptaktion steht im Seitenkopf
  neben dem Titel, kurz beschriftet (»Neu«); kein schwebender Knopf.
- **Unterelemente** (Durchführungen einer Umfrage, Termine einer Reihe):
  laufende und geplante als Zeilen unter dem Element, beendete gefaltet
  (»2 beendete Durchführungen anzeigen«).
- **Eigenes zuerst:** Wo alle die Einträge aller sehen, stehen die eigenen
  (und die mit einem geteilten) als Abschnitt »Meine …« oben, darunter
  »Alle anderen« mit Suche (Beispiel: AGs und Angebote).
- **Mitglieder** (Teilnehmer einer AG) stehen nie als Namensliste in der
  Zeile: die Anzahl ist ein leiser Knopf in der Faktenzeile und klappt sie
  unter der Zeile auf, eine Zeile pro Klasse, die Klasse in fester Spalte.

**Formular und Editor**

- Kurze Formulare in einem Dialog, am Handy als Sheet.
- Lange Editoren als Dialog in voller Höhe, am Handy als Sheet über den
  ganzen Bildschirm; »Speichern« bleibt immer sichtbar.
- **Editoren aus Bausteinen** (Beispiel: Website-News): Man setzt den Inhalt
  aus Bausteinen zusammen (Absatz, Bild, Galerie …), jeder mit Symbol,
  Namen und leisen Knöpfen zum Verschieben, Einfügen und Entfernen.
  Zu jedem Baustein steht ein kurzer Hinweis, wie er wirkt; Prüfungen
  erscheinen leise darunter, nie blockierend, wo möglich mit einem Knopf,
  der das Problem behebt – erst, wenn man im Baustein etwas eingetragen
  hat; ein frisch hinzugefügter Baustein mahnt noch nicht (die Übersicht
  unter der Vorschau nennt alles). Bilder wählt man als Bilder: die Kachel
  mit dem Bild (leer: das Bild-Symbol) öffnet die hochgeladenen Bilder mit
  Suche, der Name steht daneben zum Tippen. In der Fußzeile: »Verwerfen«
  ruhig rot am Anfang und nur mit Ungespeichertem, »Schließen« nur ohne,
  »Speichern« als einzige Hauptaktion am Ende (am Handy über die Breite).
  Angeboten wird nur, was auf jeder Breite gut
  aussieht. Gespeichert wird das bisherige Textformat; »Text bearbeiten«
  bleibt als Ausweg. Die Vorschau zeigt Handy, Tablet und Desktop; am
  Handy sind »Bearbeiten« und »Vorschau« zwei Reiter, und nur das Sheet
  selbst scrollt.

**Tabelle**

- Am Handy werden Zeilen zu Listenzeilen: Name und die zwei oder drei
  wichtigsten Werte, der Rest beim Öffnen der Zeile.
- Echte Matrizen (Noten pro Arbeit, Anwesenheit pro Tag) scrollen am Handy
  seitlich, die erste Spalte bleibt stehen.
- Ob Tabelle oder Listenzeilen, entscheidet die Breite der Liste
  (Container-Abfrage), nicht das Gerät: Tablets hochkant zeigen schon
  Listenzeilen. Eine Listenzeile öffnet einen Dialog (am Handy ein Sheet)
  mit allen Angaben und Aktionen (Beispiel: Klassenliste).
- Einfache Tabellen ohne eigenen Dialog (Bibliothek) werden in schmalen
  Listen zu Listenzeilen: die erste Spalte als Titel, die übrigen als
  leise Angaben mit ihrem Spaltennamen davor; die Zeile öffnet, was sie
  vorher geöffnet hat.

- **Seiten, die noch nicht umgebaut sind,** bekommen dieses Verhalten
  allgemein (`plain_tables` in `preview.js`): jede Bootstrap-Tabelle mit
  einer Kopfzeile wird in schmalen Listen zu Listenzeilen, Bedienelemente
  stehen am Ende der Zeile, leere Angaben (»–«) fallen weg. Tabellen mit
  mehr als zehn Spalten gelten als Matrix und scrollen in ihrem Rahmen
  seitlich, die erste Spalte bleibt stehen. Eine Tabelle ohne Zeilen zeigt
  »Keine Einträge.« statt eines leeren Kopfes. Die Seite selbst scrollt nie
  seitlich. Tabellen mit eigener Gestaltung (Klassen mit `pv-`, Kursbuch,
  Klassenliste, Kalender, Dialoge) bleiben unberührt; wer eine Seite
  umbaut, ersetzt das durch eine eigene Lösung.
- Seiten in einem weißen Streifen über die ganze Breite
  (`.container-fluid.white`) bekommen die Fläche wie alle anderen Seiten.
- Schwebende Meldungen (`.api_messages`, die über der Seite liegen) stehen
  als ruhige Karte unten: am Handy über der Tab-Leiste, sonst neben der
  Seitenleiste – nie über Titel und Reitern der Seite.

**Bereiche mit eigener Navigation** (Beispiel: Bibliothek)

- Zwei Ebenen, nie zwei gleich schwere Zeilen. Oben auf dem Panel stehen
  die eigenen Seiten des Bereichs als Umschalter (wie Posteingang und
  Postausgang): eine leise Spur, das aktuelle Segment hervorgehoben. Wer
  den Bereich verwaltet, hat darin ein Segment mehr, »Verwaltung«; es
  führt zur ersten Seite der Verwaltung. Nur innerhalb der Verwaltung
  stehen deren Seiten als zweite Zeile darunter, als Reiter auf einer
  Haarlinie, der aktuelle unterstrichen in der Akzentfarbe. Wer nichts
  verwaltet, sieht nur den Umschalter.
- Die aktuelle Seite ist immer markiert, auch Unterseiten ohne eigenen
  Reiter (ein Buch gehört zum Katalog, eine Person zu »Nutzer«).
- Reiter sind keine Textlinks: nie in der Linkfarbe, nie unterstrichen
  außer der aktuelle Reiter der zweiten Ebene.
- Am Handy bleibt jede Zeile eine Zeile und scrollt seitlich, das aktuelle
  Segment im Blick; der Umschalter füllt die Breite, solange er passt.
- Links, die nur eine Seite hat (»Metadaten bearbeiten«), stehen als
  dritte, kleinere Zeile darunter.
- Geräte eines Bereichs (die Ausleihstation der Bibliothek) zeigen keine
  Navigation des Dashboards, nur ihre Leiste mit der angemeldeten Person.

**Scannen**

- Kamera und Eingabefeld sind eine ruhige Fläche; ein Scanner tippt wie
  eine Tastatur. Nach jedem Scan bleibt der Fokus im Feld, an Geräten der
  Bibliothek hat es ihn schon beim Laden.
- Ein Modus, der das Scannen ändert (Rückgabe: zurückbuchen oder nur
  prüfen), ist ein Schalter, der seinen Zustand in Worten sagt; »nur
  prüfen« ist leise hervorgehoben, damit man ihn nicht vergisst.

**Gemeinsame Zeit finden** (Beispiel: Terminfinder)

- Oben, wer dabei ist (Suche wie bei Termine, Gruppen als ein Chip mit
  Anzahl, man selbst ist von Anfang an dabei), darunter die Dauer als
  Umschalter, dann die Woche wie im Stundenplan (am Handy wischbar).
- Je Tag eine Zeile: eine Leiste über den Tag (frei für alle in der
  Akzentfarbe, belegt grau, dunkler, je mehr Personen belegt sind) und die
  gemeinsamen freien Zeiten als Knöpfe. Gibt es keine, nennt die Zeile die
  Zeiten, in denen alle bis auf eine Person frei sind, leiser und mit
  »ohne …«. Vergangene Tage sind eine leise Zeile.
- Räume lassen sich wie Personen hinzufügen; ein Raum ist belegt, solange
  dort Unterricht ist.
- Zwei Ansichten, als Umschalter neben der Dauer: »Freie Zeiten« (die
  Leisten) und »Stundenpläne«: die Woche wie im Stundenplan, je Person,
  Klasse oder Raum eine Spalte nebeneinander (höchstens zehn), oben mit
  kurzem Namen, die Stunden in ihrer Fachfarbe, Ausfall leise und
  durchgestrichen, Aufsichten schraffiert; andere Gruppen als eine Spalte,
  dunkler, je mehr belegt sind. Die gemeinsamen freien Zeiten liegen in der
  Akzentfarbe hinter den Spalten und lassen sich anklicken. Am Handy ein Tag
  mit den Tagen als Umschalter darüber.
- Es zählt nur der Stundenplan, Termine bleiben privat. Für »Freie Zeiten«
  schickt der Server nur belegte Zeiten; »Stundenpläne« zeigt, was eine
  Lehrkraft im Stundenplan der Person, Klasse oder des Raums ohnehin sieht.
  Eine Zeit öffnet einen kleinen Dialog (am Handy ein
  Sheet) mit dem Beginn und »Termin anlegen«, das Datum, Zeit und
  Teilnehmer an »Neuer Termin« übergibt (über `sessionStorage`, nicht über
  die Adresse).

**Lange Listen und Archiv**

- Nie alles auf einmal zeigen: Aktuelles zuerst, Älteres nach Schuljahr
  gefaltet oder nachgeladen. Lange Listen werden in Blöcken von 50 Zeilen
  gezeigt, weitere beim Scrollen, mit einem Knopf »Ältere …« als Rückfall.
- Eine Suche über die ganze Liste, wo Listen lang werden können.
- Das alte Design behält seine Datenwege; Nachladen für das neue Design
  kommt über zusätzliche, nur lesende Abfragen.

**Bausteine** (`pv_list` in `preview.js`, Styles in `preview.css`; Beispiele:
Umfragen, Termine, News verwalten)

- `pv_list.page`: setzt den Seitentyp (`.pv-page-list`, höchstens etwa
  980 px) und stellt Titel und Hauptaktion in eine Zeile, am Handy »Neu«.
- `pv_list.row`: eine Zeile (`.pv-lrow`) mit Titel, leiser Faktenzeile,
  sichtbaren Aktionen und »•••«; am Handy öffnet die Zeile das Element.
- `pv_list.row({sub: true, chip})`: eine Unterzeile, eingerückt, mit
  Status-Chip; laufende mit Akzentlinie links.
- `pv_list.menu`: das »•••«-Menü neben dem Knopf, am Handy ein Sheet mit dem
  Titel oben; Pfeiltasten, Escape schließt, »Zurück« schließt das Sheet,
  Löschen in ruhigem Rot am Ende.
- `pv_list.confirm_delete`: Löschen immer mit `dashboardConfirm` und
  `danger: true`.
- `pv_list.fold`: Gefaltetes hinter »2 beendete Durchführungen anzeigen«.
- `pv_list.group`: ein Abschnitt mit Überschrift (»Schuljahr 2025/26«) und
  Anzahl, gefaltet oder offen, beim ersten Öffnen gefüllt oder nachgeladen.
- `pv_list.blocks`: lange Listen in Blöcken von 50, weitere beim Scrollen,
  »Ältere … laden« als Rückfall.
- `pv_list.school_year`: das Schuljahr eines Datums (1. August bis
  31. Juli), `school_year_label` die Beschriftung.

## 7. Knöpfe

- **Eine Hauptaktion pro Ansicht** in vollem Akzent (dunkel mit heller
  Schrift): »Senden«, »Neue Umfrage«, »Speichern«.
- **Weitere Aktionen** neutral grau. In Listen, die sich wiederholen, leise
  Textknöpfe ohne Rahmen und Fläche, die erst beim Hover eine Fläche
  bekommen.
- **Löschen** ist ruhig: rote Schrift oder ein Papierkorb-Symbol mit
  `aria-label`. Erst die Bestätigung zeigt volles Rot (`danger: true`) mit
  einer klaren Beschriftung (»Löschen«, »Verwerfen«).
- **Nie über die ganze Breite** gezogen, außer der Hauptaktion in der
  Fußzeile eines Sheets am Handy.
- **Beschriftungen** sind Verben oder klare Ziele (»Ergebnisse«,
  »Bearbeiten«), kurz genug für eine Zeile am Handy. Abläufe für Admins
  lesen sich als Schritte (»1. Prüfen«, »2. Zurücksetzen«).
- **Gruppen** (Eingabe mit Knöpfen) wirken als eine Einheit.
- Reihenfolge in Fußzeilen: Löschen am Anfang, die Hauptaktion am Ende.
- **Kopieren:** Was man oft kopiert (eine Verteileradresse), ist selbst ein
  leiser Knopf mit Kopier-Symbol; ein Klick kopiert, an Stelle des Symbols
  erscheint kurz ein grüner Haken (Tabler, springt kurz auf, gleich groß, damit
  nichts verrutscht; Screenreader hören »kopiert«). Kein Dialog, kein
  eigenes Eingabefeld. Adressen stehen dafür als einzeiliges graues Feld
  mit dem Kopier-Feld am Ende da; lange Adressen enden in »…«, der Tooltip
  zeigt sie ganz (`pv_copy` in `preview.js`, `.pv-copy` in `preview.css`;
  Beispiele: Verteiler, Klassenliste, Passwörter).
- **Passwörter** stehen im selben Kopier-Feld, aber als Punkte, bis man
  daneben auf das leise »Anzeigen« tippt (dann »Verbergen«). Kopieren geht
  auch verdeckt; Tooltip und Screenreader nennen nie das Passwort selbst,
  nur »Passwort kopieren« (Beispiel: Passwörter).

## 8. Dialoge, Sheets und Menüs

- **Keine nativen Dialoge** (`alert`, `confirm`, `prompt`), sondern
  `dashboardAlert` und `dashboardConfirm` aus `_template.html`. Der Fokus
  liegt zuerst auf »Abbrechen«.
- **Am Handy** sind Dialoge und Menüs Sheets von unten (`.pv-sheet` auf dem
  Modal): sie gleiten hoch, lassen sich nach unten ziehen oder über den
  Schleier schließen und liegen über der Tab-Leiste.
- **Jedes Sheet, das man herunterziehen kann, hat oben den Griff** (ein
  kurzer grauer Balken). Der Schleier folgt dem Sheet: beim Ziehen ist er
  so kräftig, wie noch vom Sheet zu sehen ist, schnellt das Sheet zurück,
  kommt er mit, und beim Schließen blendet er mit dem Gleiten aus, statt
  bis zum Ende stehen zu bleiben (`preview.js`, `pv_veil_away`).
- **Hinter einem offenen Sheet steht die Seite still:** sie scrollt nicht
  mit, auch nicht beim Wischen auf dem Schleier, und steht nach dem
  Schließen wieder genau dort, wo sie war (`preview.js`; eigene Sheets
  setzen dafür `body.pv-sheet-open`). Scrollt ein Sheet selbst, endet das
  an seinem Rand.
- Ungespeicherte Änderungen werden vor dem Schließen nachgefragt.
- **Zurück schließt, was wie ein eigener Bildschirm aufgeht.** Die
  Zurück-Geste (Wischen vom Rand, Zurück-Taste des Handys oder Browsers)
  schließt das oberste Sheet, den obersten Dialog, »Mehr« oder eine
  geöffnete Nachricht und verlässt die Seite nicht. Bootstrap-Dialoge und
  »Mehr« machen das von selbst (`preview.js`); eigene Ebenen melden sich mit
  `pv_back.opened(id, schließen)` beim Öffnen und `pv_back.closed(id)` beim
  Schließen an. Ansichten, die man teilen oder neu laden können soll (eine
  geöffnete Nachricht), stehen zusätzlich in der Adresse (Hash), damit
  Neuladen sie wieder öffnet.
- **Wischgesten** der Seite (Tag für Tag, Karten) beginnen nicht in den
  äußersten 24 px am Rand: dort liegt die Zurück-Geste des Systems.
- Auf dem Desktop öffnen sich Menüs der Seitenleiste als Feld daneben (siehe
  3); Menüs im Fuß öffnen sich nach oben.

### Aufbau eines Dialogs

Jeder Dialog hat denselben Aufbau, egal auf welcher Seite. Was für alle gilt,
steht in `preview.css` (»One layout for every dialog«) und `preview.js`; eine
Seite ergänzt nur, was ihr Inhalt braucht.

- **Drei Arten, drei Breiten** (Desktop):
  - *Frage oder Hinweis* (`dashboardConfirm`, `dashboardAlert`): schmal
    (480 px), ein bis zwei Sätze, am Handy in der Mitte des Bildschirms.
  - *Details und kurze Formulare* (ein Eintrag ansehen, ein paar Felder):
    460 bis 640 px.
  - *Editoren* (Nachricht, Termin, Umfrage, News): bis 960 px, am Handy als
    Sheet über den ganzen Bildschirm.
  Kein Dialog ist breiter, als sein Inhalt braucht.
- **Am Handy** ist jeder Dialog ein Sheet mit Griff, außer Frage und Hinweis
  (`preview.js` setzt `.pv-sheet` beim Öffnen).
- **Kopf:** der Titel (Anzeigeschrift), darunter in einer leisen Zeile, was
  man zum Einordnen braucht (Klasse, Datum in Worten: »5a, Montag,
  23. November«). Gehört der Dialog zu einem Fach, trägt der Kopf oben ein
  Band in der Fachfarbe (Stunde, Klassenarbeit). Ein »×« im Kopf gibt es
  nicht: am Desktop »Schließen« in der Fußzeile, am Handy Griff, Schleier und
  Zurück. Ausnahme: das Kursbuch am Tablet (Feld von rechts) behält sein »×«.
- **Inhalt:** eine Fläche (siehe 6). Felder mit Beschriftung darüber,
  Abschnitte mit Überschrift oder Haarlinie. Fakten in ruhigen Zeilen mit
  Tabler-Symbol vorn (gleich breit, damit der Text bündig steht): erst was
  die Person geschrieben hat (in der Textfarbe), dann wer und für wen
  (gedämpft). Hinweise sind leise graue Absätze, keine farbigen Kästen.
- **Fußzeile**, immer in dieser Reihenfolge:
  1. am Anfang, was entfernt: »Löschen«, »Verwerfen« (ruhig rot, als Text);
     »Verwerfen« nur, wenn es Ungespeichertes gibt;
  2. am Ende der Ausweg: »Schließen« (nur ohne Ungespeichertes) oder
     »Abbrechen«, ruhig grau;
  3. ganz am Ende die eine Hauptaktion im Akzent: »Speichern«, »Senden«,
     »Buchen«, »Bearbeiten«. In einer Bestätigung ist das die Aktion selbst
     (»Löschen« in vollem Rot).
  Seiten dürfen ihre Knöpfe in beliebiger Reihenfolge schreiben; die
  Reihenfolge ergibt sich aus den Namen (`bu_delete_…`, `bu_discard_…`,
  `bu_save_…`, `bu_send_…`, `bu_perform_…`) und Klassen (`btn-success`,
  `btn-primary` für die Hauptaktion). Neue Dialoge halten sich an diese
  Namen.
- **Ein- und Ausschalter** in Formularen sind Schalter oder Kästchen mit
  dem Text daneben, nicht die alten Knöpfe mit »×« und »✓«.

## 9. Ausrichtung und Listen

- **Oben ausrichten:** Symbole, Fach-Chips, Profilbilder und Pfeile neben
  Text, der umbrechen kann, stehen auf Höhe der ersten Zeile, nicht mittig.
  Ausnahme: einzeilige Tabellenzellen werden in ihrer Zeile mittig
  ausgerichtet. Das gilt überall, auch für Marken und Chips in Listenzeilen
  (»Entfall« bei den Änderungen der Woche, Fach-Chips in der Wochenliste):
  In einer Flex- oder Grid-Zeile mit Text, der zwei Zeilen hat oder umbrechen
  kann, `align-items: flex-start` (bzw. `start`) statt `center`, und das
  Kleinteil mit `margin-top` auf die Mitte der ersten Zeile setzen.
- Tabellenzellen vertikal mittig (außer im Kursbuch), Zahlen rechtsbündig
  oder in fester Breite.
- Daten kurz und lesbar: »Mo, 9.11., 8:00 Uhr«, Zeitspannen mit »bis«.
  Überschriften für Tage: »Heute«, »Gestern«, »Montag, 16.11.«.

## 10. Sprache

- Die Oberfläche ist deutsch. Das Dashboard spricht alle mit »du« an,
  Schülerinnen und Schüler, Eltern und Lehrkräfte. Alte Texte mit »Sie«
  werden angepasst, wenn eine Seite ins neue Design kommt. Ausnahme: der
  Jitsi-Raum (`/jitsi/…`) bleibt bei »Sie«, weil dort auch Eltern und
  Externe eingeladen werden.
- **Feste Begriffe:** Gruppen von Schülerinnen und Schülern (Klassen und
  Kurse) heißen als Bereich »Lerngruppen«, die einzelne Gruppe bleibt
  »Klasse 6a« oder »Informatik LK (11, 12)«. Der eigene Unterricht (die
  Kursbücher) heißt »Unterricht«, nicht »Kurse«.
- **Kein Mittelpunkt »·« als Trenner**, nirgends in sichtbarem Text. Statt
  dessen Kommas, kurze Wörter (»um«, »statt«, »bis«) oder Abstand.
- Kurz, sachlich, freundlich. Keine Ausrufezeichen-Kaskaden, keine
  Füllwörter, keine Fachsprache, wo ein Alltagswort reicht.

## 11. Bilder und Symbole

- **Profilbilder** sind immer Kreise (feste Größe, `aspect-ratio: 1`). Sie
  kommen aus der Nextcloud, die ohne eigenes Bild selbst ein Standardbild
  liefert. Keine erfundenen Bilder oder Initialen.
- **Symbole:** Tabler Icons (selbst gehostet, `include/tabler`), die einzige
  Symbolschrift: `<i class="ti ti-…">` steht direkt in der Seite. Die Schrift
  enthält nur die verwendeten Symbole; ein neues Symbol kommt in die
  Teilmenge (ein Unit-Test prüft, dass jedes `ti-…` darin ist). Ein Symbol
  neben Text ist leiser als der Text.
- **Nur Tabler, keine eigenen Zeichen:** Pfeile, Haken, Kreuze und Menüpunkte
  sind immer Tabler-Symbole (`ti-chevron-right`, `ti-chevron-down`,
  `ti-check`, `ti-x`, `ti-dots`). Nie mit CSS gezeichnet (gedrehte Rahmen,
  eigene SVG-Pfade) und nie Schriftzeichen als Symbol (»›«, »×«, »✓«,
  »•••«, »▾«): sie sehen in jeder Schrift anders aus. Im CSS (`::after`)
  geht ein Tabler-Symbol mit seinem Zeichencode und
  `font-family: "tabler-icons"`. Aufgeklappt dreht sich der Pfeil.

## 12. Stundenplan

- Handy: der Tag als Agenda mit Kopf auf dem Hintergrund und Tagesleiste
  Mo bis Fr; größere Bildschirme: nur die Woche, auf breiten Bildschirmen
  mit einer Spalte daneben.
- Eine Doppelstunde ist doppelt so hoch wie eine Einzelstunde, mit kleinen
  Kerben links und rechts und einer schwachen Naht in der Mitte.
- Der Zeitraster der Woche zeigt den Schultag (frühester bis spätester
  Unterricht).
- **Tasten in jedem Kalender** (Stundenplan, Klassenarbeiten,
  Terminfinder): N oder J vor, P oder K zurück, T heute – wie in Google
  Kalender, nicht beim Tippen und nicht bei offenem Dialog. Ein neuer
  Kalender markiert seine Knöpfe mit `data-pv-key="next|prev|today"`
  (`preview.js`); der Stundenplan hat seinen eigenen Handler, dazu C.
- **Termin aus dem Stundenplan** (Woche auf größeren Bildschirmen, wer
  Termine anlegen darf): ein Klick auf eine freie Stelle markiert eine
  Stunde, Ziehen über freie Zeit genau diese Zeit, ein Rechtsklick wie ein
  Klick; die Taste C nimmt die nächste volle Stunde. Neben der Markierung
  ein kleines Popover mit der Zeit und »Termin erstellen…«, das weiter zu
  `/events` führt, Datum und Zeit eingetragen. Ohne diese Gesten ist nichts
  zu sehen; Esc oder ein Klick daneben schließt es.
- **Termine der Schule im Stundenplan** (wer News verwaltet): ein Klick
  auf einen Termin der Schule in der Ganztagszeile öffnet ihn zum Ändern
  (Titel, von, bis, Löschen mit Rückfrage), ein Klick auf eine freie Stelle
  dort oder Ziehen über Tage legt einen an – im selben Popover wie neue
  Termine. Notizen des Tages aus Untis bleiben, wie sie sind.
- **Blöcke im Stundenplan:** der Titel in der Grundgröße, alles darunter
  (Thema, Hausaufgaben, Kalenderzeile und Beschreibung eines Termins) in
  einer Detailgröße, `--pv-ev-detail` (`preview.css`); Zeit und Marker
  (HA …) haben ihre eigene. Gilt für Stunden, Termine und externe Kalender
  gleich (Test »Details in allen Blöcken gleich groß« in
  `design-preview.spec.ts`).
- **Ruhige Blöcke auf der Kartenfläche:** Termine, Aufsichten, Geburtstage
  und alles ohne Fachfarbe stehen hell mit Haarlinie im Raster, nicht grau
  gefüllt – grau auf der getönten Spalte von heute wirkt trüb.
- **Keine Zeile nur für Marker:** Die Marker (HA, NC, LR …) stehen rechts in
  der ersten Zeile unter dem Titel, der Text läuft daneben und darunter – in
  Einzelstunden neben dem Thema, in Doppelstunden neben der ersten
  Detailzeile.
- **Hausaufgaben vor dem Thema:** In Doppelstunden steht die Hausaufgabe
  ohne eigene Überschrift, mit »HA:« vorn. Passt nicht alles, wird zuerst
  das Thema gekürzt (bis ganz weg), damit mindestens die erste Zeile der
  Hausaufgabe zu sehen ist – ein »HA« ohne lesbare Hausaufgabe sieht aus
  wie keine Hausaufgabe.
- **Achtung FullCalendar:** im Zeitraster selbst (`.fc-timegrid-body`,
  Spalten, Slots) keine Polster oder Verschiebungen. FullCalendar misst
  dort und rendert sonst endlos neu, die Seite friert ein. Abstand gehört in
  die Trennzeile (`.fc-timegrid-divider`) oder außerhalb des Kalenders.

## 12a. Monitore im Flur

- **Eigener Schalter pro Bildschirm.** Die Monitore laufen den ganzen Tag im
  Schulhaus und folgen nie der Vorschau eines Kontos. Das neue Design
  bekommt nur ein Monitor, dessen Adresse `?design=neu` (hell) oder
  `?design=neu-dunkel` (dunkel) trägt – im Flur, im Sekretariat, im
  Lehrerzimmer und im Silentium (dort auch der Buchungsmonitor). Ohne den
  Parameter liefert jeder Monitor dieselben Bytes wie vorher
  (`include/monitor_neu.rb`, `preview/monitor/`).
- **Lehrerzimmer und Silentium:** heute und morgen nebeneinander, die Karten
  der Lehrkräfte laufen ohne Ende durch wie bisher. Über jedem Tag alle
  Kürzel; nur die mit Einträgen nehmen ein Antippen an: es springt zur
  nächsten Karte, hebt sie 5 Sekunden hervor, die Spalte steht 5 Sekunden
  still (auch nach Wischen). **Sekretariat:** links die Klassen, rechts die
  Lehrkräfte. Wetter- und Festeffekte nur im Flur, wie bisher.
- **Feste Kacheln.** Jede Klasse hat immer ihre Kachel an derselben Stelle,
  auch ohne Änderungen (dann steht nur der Name darin, leise). Wo eine
  Klasse steht, hängt nie davon ab, welche Klassen heute Änderungen haben:
  man findet seine Klasse jeden Tag am selben Platz. Die Verteilung ist
  die des bisherigen Monitors, mit Absicht: die Klassen in der Reihenfolge
  von `KLASSEN_ORDER` von oben nach unten in Spalten zu je sieben, vier
  Spalten nebeneinander, 11 und 12 höher (wie bisher 9,8 zu 6,2). Leere
  Plätze für Klassen, die es nicht gibt, kommen nicht vor.
- **Ruhig, was nichts zu sagen hat.** Kacheln ohne Änderungen sind kein
  weißer Kasten, nur der Name auf leiser Fläche; Kacheln mit Änderungen
  sind weiß und heben sich ab. Unter dem Kopf liegt das Bild des
  Farbschemas hinter einem ruhigen Schleier.
- **Blättern statt Scrollen.** Was nicht in eine Kachel passt, blättert in
  der Kachel (»1/2« unter dem Namen zeigt die Seite; Punkte lasen sich wie
  ein Status); alle Kacheln blättern im selben
  Takt, jede Seite steht 15 Sekunden, ein Balken im Fuß zeigt die
  Standzeit. Nichts wird abgeschnitten.
- **Aufteilung:** Kopf mit Titel, Datum und Stand, großer Uhr und der
  laufenden Stunde auf dem Hintergrund des Farbschemas, darunter die
  Kacheln; im Fuß Nachrichten und das Farbschema.
- **Zustände als Marke** (Entfall, Raum, Klausur, Verlegt, Aufgaben)
  statt Durchgestrichenem; »Se statt Pe« in Worten. Eine Vertretung hat
  keine Marke: »Hb statt Se« sagt es, und die Marke nahm ein Drittel der
  Zeile (Einträge brachen um, Kacheln blätterten). Entfall ist
  die dunkle, volle Marke (danach suchen alle), der Text wiederholt es
  nicht (»verlegt auf 4. Std.« statt »entfällt; verlegt …«).
- **Das Neue zuerst.** Stunde dunkel und fett, das Fach fett, was jetzt
  gilt in voller Schrift, »statt …« leise dahinter.
- **Maße in `vw`**, damit dieselbe Seite auf Full HD und in den kleinen
  Vorschauen auf »Monitore verwalten« gleich aussieht. Einträge 1,22 vw
  (23 px auf Full HD; größer hieße mehr Blättern), Marken 0,95 vw,
  Klassen 1,85 vw.

## 12b. Aufgaben und dringende Anfragen

- **Ein Ort für das, was zu tun ist.** Offene Umfragen, Bücher, die die
  Bibliothek zurückbraucht, Fristen und Hinweise zur Anmeldung stehen als
  »Zu erledigen« beim Stundenplan, nie als eigene Spalte daneben: der
  Stundenplan behält immer seine Breite.
  - Desktop: oben in der Spalte neben der Woche, über »Geändert diese Woche«.
  - Handy: oben im ersten Tag der Agenda (»Heute«), über der ersten Stunde.
  - Tablet und dazwischen: über der Woche.
- **Eine Zeile pro Aufgabe**, alle nach einem Muster: Profilbild (Umfragen,
  das Bild der Person, die sie gestellt hat) oder Symbol, der Titel, eine
  leise Faktenzeile mit der Frist (»bis Fr 14:00«, kurz vor Schluss als
  Countdown »noch 45 min« im Akzent) und ein ruhiger Knopf (»Teilnehmen«).
- **Mehr als zwei Zeilen** falten sich am Handy und Tablet zu einer Zeile
  (»Zu erledigen (3)«, Pfeil nach unten; nicht »Aufgaben«, so heißen die
  Hausaufgaben der Schülerinnen und Schüler), die sie aufklappt.
- **Erledigtes und Ausgeblendetes:** Beantwortete Umfragen bleiben bis zum
  Ende stehen (»beantwortet«, Knopf »Ändern«), zählen aber nicht mehr.
  Jede Umfrage lässt sich in ihrer Zeile ausblenden (leiser Knopf mit
  Auge, beantwortet oder nicht); ausgeblendete stehen hinter einer leisen
  Zeile »1 ausgeblendete Umfrage anzeigen«.
- **Kein Zähler** an »Stundenplan« (Seitenleiste) oder »Heute«
  (Tab-Leiste): die Liste steht auf der Seite selbst.
- **Dringende Anfragen** (jemand wartet jetzt, etwa am Telefon auf eine
  Freigabe) stehen als Leiste oben auf jeder Seite, nur für die, die sie
  bearbeiten können: wer wartet, seit wann, und ein Knopf, der den Dialog
  öffnet. Am Handy ist die Leiste eine schmale Karte unter der Statusleiste,
  die die Seite nicht verdeckt. Sie verschwindet, sobald die Anfrage
  erledigt oder abgelaufen ist. Der Dialog selbst bleibt, wo er ist; von
  anderen Seiten führt der Knopf dorthin und öffnet ihn.

## 13. Bewegung

- Sheets und Menüs gleiten kurz (0,2 bis 0,3 s); nichts blinkt oder hüpft.
- Bei `prefers-reduced-motion` keine Animationen.

## 14. Prüfen vor dem Übergeben

- Screenshots am Desktop (1280 × 900), Tablet und Handy (390 × 844), hell
  und dunkel, mit mindestens zwei Farbschemata.
- Mit realistisch vollen Daten: lange Namen, viele Einträge, Vertretungen,
  leere Zustände.
- Die Seite mit ausgeschalteter Vorschau: unverändert.
- E2E-Tests für das neue Design liegen in `test/e2e/tests/design-preview*.spec.ts`
  (Vorschau im Test einschalten, im `finally` wieder aus).

## Entscheidungen nachtragen

Neue Entscheidungen zum Design kommen in den passenden Abschnitt, kurz und
mit der Regel, nicht mit der Geschichte dahinter. Was nur eine Seite
betrifft, steht im Kommentar am Anfang ihres Stylesheets in
`src/static/preview/`.
