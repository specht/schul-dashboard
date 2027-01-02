# Lern-Apps im Dashboard

Lehrkräfte bauen kleine Übungs-Apps, oft mit Hilfe einer KI: Noten lesen,
Intervalle hören, Vokabeln, Kopfrechnen. Das Dashboard bietet dafür einen
festen Rahmen: Jede App läuft unter ihrer eigenen Adresse, die Anmeldung
kommt vom Dashboard, und die Plattform legt fest, was gespeichert wird und
wer es sieht. Darum braucht nicht jede App eine eigene Datenschutzprüfung,
und Schüler:innen müssen sich nirgends neu anmelden.

Diese Seite hat zwei Teile:

- **Für Lehrkräfte:** was möglich ist und wie eine App ins Dashboard kommt.
- **Für die KI:** die genauen Vorgaben zum Bauen und Veröffentlichen. Gib
  deiner KI den Link zu dieser Seite. Im Dashboard steht unter „Lern-Apps“
  → „Meine Apps“ ein Text für deine KI zum Kopieren, mit dem Link und den
  Adressen deiner Schule.

In den Beispielen steht `<dashboard>` für die Adresse des Dashboards und
`<app-domain>` für die Adresse, unter der die Apps liegen. Jede App hat
dort ihre eigene Subdomain, zum Beispiel `https://kopfrechnen.apps.example.de/`.

---

## Für Lehrkräfte

### Die drei Stufen

Jede App gehört zu genau einer Stufe. Die Stufe steht mit ihrem Namen an
jeder App im Dashboard und in der App selbst (Info-Knopf), damit
Schüler:innen und Lehrkräfte dasselbe lesen.

| | **Stufe 0: Nur auf dem Gerät** | **Stufe 1: Lernstand im Dashboard** | **Stufe 2: Lernstand und Zahlen für die Lehrkraft** |
|---|---|---|---|
| Was gespeichert wird | nichts, oder nur im Browser des Geräts | der Lernstand der App, im Dashboard | wie Stufe 1, dazu, was die App je Woche oder je zugewiesener Aufgabe zusammenzählt (zum Beispiel Übungszeit, gelöste Aufgaben, welche Themen klappen, welche Fehler oft vorkommen), keine einzelnen Antworten |
| Wer es sieht | niemand | nur die Schüler:in selbst | die Schüler:in und die Lehrkräfte, die ihr die App zugewiesen haben |
| Anmeldung | über das Dashboard | über das Dashboard | über das Dashboard |
| Wie lange | solange der Browser es behält | bis zum Ende des Schuljahres | bis zum Ende des Schuljahres |
| Löschen | im Browser | jederzeit selbst, je App | den Lernstand jederzeit selbst, die Zahlen mit dem Schuljahr |
| Freigabe | normal | normal, mit einem Satz, wozu gespeichert wird | einzeln, Zweck und Zahlen werden geprüft |

**Was ist der Lernstand?** Das, was sich die App über eine Schüler:in
merkt, um beim nächsten Mal dort weiterzumachen: welche Aufgaben schon
sitzen, auf welchem Level sie übt, ihre Einstellungen. Was dazugehört,
legt die App selbst fest. Auf Stufe 0 bleibt so etwas im Browser des
Geräts und fehlt auf einem anderen Gerät oder nach dem Löschen der
Browserdaten. Auf Stufe 1 liegt es im Dashboard, gehört zur Anmeldung der
Schüler:in und ist auf jedem Gerät da; die App selbst sieht nur den Stand
der Person, die gerade angemeldet ist. Ist eine App auf zwei Geräten
gleichzeitig offen, überschreibt das ältere nicht den neueren Stand: Die
App sagt es und lädt auf Wunsch neu.

**In keiner Stufe:** persönliche Daten in der App (einzige Ausnahme: Ab
Stufe 1 darf die App den Vornamen der angemeldeten Person anzeigen, sie
speichert ihn nicht), Inhalte von anderen Servern, Daten an andere Server,
Verwendung für Noten.

**Anmeldung im Unterricht:** Jede App braucht die Anmeldung über das
Dashboard, auch auf Stufe 0; öffentlich ist keine. Das gilt für jede Datei
der App, nicht nur für ihre Startseite, und ebenso für Vorschau und
Testmodus. Die Schüler:innen melden sich an wie im Dashboard, sind sie
dort schon angemeldet, geht es ohne weiteren Schritt. Auf Stufe 0 erfährt die App dabei trotzdem nicht,
wer sie benutzt. Wer sein Postfach gerade nicht zur Hand hat, muss nicht warten:
Auf der Seite der Klasse zeigst du unter „Live-Anmeldungen der Klasse“ die
Anmeldecodes am Beamer.

Braucht eine App Mikrofon, Kamera oder MIDI, steht das als Symbol neben
der Stufe.

**Stufe 0 ist der Normalfall.** Die meisten Übungs-Apps brauchen nicht
mehr. Stufe 1 lohnt sich, wenn die App sich merken soll, wo jemand steht,
auch auf einem anderen Gerät. Stufe 2 ist für Förderung und Aufgaben
gedacht, etwa wenn du sehen musst, ob jemand regelmäßig übt, oder wenn du
eine Übung aufgibst und sehen willst, wer sie erledigt hat.

Daten aus Lern-Apps dienen dem Üben. Sie werden **nicht zur
Leistungsbewertung** verwendet. In Stufe 2 sieht die Schüler:in ihre
eigene Zeile genau so wie du, bei der zugewiesenen App unter „Was deine
Lehrkraft sieht“; welche Werte es sind, steht auch im Info-Knopf der App.
Wechselt eine App mit einer neuen Version in eine andere Stufe, wird sie
neu freigegeben.

### Was deine App alles kann

Deine KI baut nur ein, was du dir wünschst. Die Tabelle zeigt, was es
gibt, ab welcher Stufe und wie du danach fragen kannst. Wie es gebaut
wird, steht im Teil „Für die KI“.

| Was es bringt | Ab Stufe | Sag deiner KI zum Beispiel |
|---|---|---|
| **Einstiege:** ein Link führt direkt zu einer bestimmten Übung, etwa als QR-Code an der Tafel | 0 | „Mach aus jeder Übung einen Einstieg, damit ich sie einzeln verlinken kann.“ |
| **Mikrofon, Kamera, MIDI:** singen, klatschen, fotografieren, ein Keyboard anschließen; nichts davon verlässt das Gerät | 0 | „Die Schüler:innen sollen die Töne auf einem MIDI-Keyboard spielen.“ |
| **Einstellungen beim Zuweisen:** Anzahl, Schwierigkeit, eigene Wörter oder Themen, für jede Zuweisung anders, auf Wunsch mit Beispielbildern | 0 | „Beim Zuweisen möchte ich die Zahl der Aufgaben und eine eigene Wortliste eintragen.“ |
| **Deine Einstellungen:** was du immer gleich machst, wählst du nur einmal; andere Lehrkräfte wählen für sich | 0 | „Jede Lehrkraft soll einmal wählen, wie schriftlich subtrahiert wird.“ |
| **Hausaufgaben aus der App:** im Kursbuch wählst du Themen und Aufgaben aus, für alle im Kurs oder extra für einzelne; die Zeit steht dabei | 0 | „Ich möchte einzelne Aufgaben als Hausaufgabe aufgeben können.“ |
| **Aufgaben in der App auswählen:** statt einer Liste im Dashboard eine eigene Seite deiner App, auf der du jede Aufgabe ansehen kannst | 0 | „Beim Auswählen möchte ich die Aufgaben so sehen, wie die Schüler:innen sie bekommen.“ |
| **Passend zur Klassenstufe:** die App weiß, in welcher Klassenstufe jemand ist und ob im LK oder GK, und zeigt zuerst, was dazu gehört | 1 | „Zeig zuerst die Themen der eigenen Klassenstufe.“ |
| **Fehler melden:** Schüler:innen und Lehrkräfte schicken dir Fehler und Ideen aus der App | 0 | „Bau einen Knopf »Fehler melden« ein.“ |
| **Weitermachen auf jedem Gerät:** der Lernstand liegt im Dashboard, schwierige Aufgaben kommen öfter dran | 1 | „Die App soll sich merken, was schon sitzt, auch auf einem anderen Gerät.“ |
| **Anrede mit Vornamen** | 1 | „Begrüß die Schüler:innen mit ihrem Vornamen.“ |
| **Zahlen je Woche:** zum Beispiel Übungszeit oder gelöste Aufgaben, je Schüler:in | 2 | „Ich möchte sehen, wie lange jede:r in der Woche geübt hat.“ |
| **Ergebnis je Aufgabe:** nicht begonnen, begonnen oder erledigt, dazu Zahlen | 2 | „Ich möchte bei jeder Zuweisung sehen, wer fertig ist und wie viele Aufgaben gelöst sind.“ |
| **Raster:** wer kann was, farbig je Schüler:in, zum Beispiel jedes Intervall „neu“, „unsicher“ oder „sicher“ | 2 | „Zeig mir als Raster, welche Intervalle jede:r schon sicher erkennt.“ |
| **Was noch schwerfällt:** ein Wert im Raster, etwa „noch schwierig“, wird hervorgehoben; du siehst zuerst, bei welchen Themen er in der Klasse oft vorkommt und bei wem | 2 | „Heb im Raster hervor, was noch schwierig ist, damit ich es in der nächsten Stunde aufgreifen kann.“ |
| **Tabelle:** wie oft etwas vorkommt, zum Beispiel welche Fehler bei welchem Thema; für die Klasse steht oben, was die meisten betrifft | 2 | „Zeig mir, welche typischen Fehler bei welchem Thema noch vorkommen und wie viele Schüler:innen das betrifft.“ |
| **Raster aus deiner Auswahl:** du wählst beim Zuweisen Themen oder Aufgaben, das Raster zeigt genau diese; beim Zuweisen siehst du sie als Liste mit Zahl der Aufgaben und geschätzter Zeit | 2 | „Das Raster soll die Themen zeigen, die ich zuweise, und beim Zuweisen möchte ich sehen, wie lange das ungefähr dauert.“ |
| **Gemeinsames Ziel der Klasse:** alle sehen nur die Summe, ohne Namen und erst ab fünf Schüler:innen | 2 | „Zeig der Klasse, wie viele Aufgaben sie zusammen gelöst hat.“ |

Wie viele Zahlen, Raster und Tabellen eine App der Stufe 2 zeigt, ist nicht
begrenzt. Nimm das, was dir hilft, die nächste Stunde zu planen; zu viel
davon liest niemand.

**Ohne dass du danach fragst**, hat jede App den Info-Knopf (Stufe, Zweck,
Einstellungen, Stand herunterladen, laden und zurücksetzen), Hell und
Dunkel wie im Dashboard oder im Info-Knopf für dieses Gerät gewählt, die Anmeldung, die „Nutzung“ (wie viele
Schüler:innen sie je Woche öffnen, auch je Einstieg) und die Meldung von
Programmfehlern an dich.

**Noch nicht möglich, aber geplant** sind Abgaben an dich, Live-Abfragen im
Unterricht, KI in der App, Üben ohne Verbindung und die Farben, die jemand
im Dashboard eingestellt hat (siehe „Geplante Funktionen der Plattform“).
Brauchst du etwas davon, sag es der Dashboard-Administration: Gebaut wird
es, wenn eine App es braucht.

### Für Schüler:innen und Eltern

- Im Dashboard unter „Lern-Apps“, „Deine gespeicherten Daten“: je App, was
  sie für dich gespeichert hat („Ansehen“), und „Löschen“. Was die Lehrkraft
  sieht (Stufe 2), steht dort bei der zugewiesenen App unter „Was deine
  Lehrkraft sieht“.
- Der Info-Knopf in jeder App zeigt Stufe und Zweck und bietet „Stand
  herunterladen“, „Stand laden“ und „Stand zurücksetzen“ an. Zurücksetzen
  löscht nach einer Rückfrage den eigenen Stand dieser App, sie fängt dann
  von vorn an. Was die Lehrkraft schon bekommen hat (Stufe 2), bleibt.
- Die Lehrkraft, die die App gemacht hat, sieht, wie viele Schüler:innen
  sie je Woche geöffnet haben (erst ab fünf, ohne Namen), und
  Programmfehler, die beim Benutzen auftreten (ohne Namen).
- Öffnen können die Apps Schüler:innen und Lehrkräfte. Eltern haben dafür
  keinen eigenen Zugang, sie sehen sie sich im Dashboard mit ihrem Kind an;
  was die Stufen bedeuten, steht auf dieser Seite.

### Was nicht geht

- Ein eigener Server: kein Backend, keine eigene Datenbank, keine
  Programme, die auf einem Server laufen (PHP, Node.js, Python), und auch
  keine fertigen Dienste dafür (Firebase, Supabase und ähnliche). Eine App
  besteht nur aus Dateien, die der Browser lädt; gespeichert wird im
  Browser oder über das Dashboard (ab Stufe 1).
- Eine eigene Benutzerverwaltung: keine Konten, Passwörter, Rollen oder
  Gruppen in der App. Ob jemand Schüler:in oder Lehrkraft ist, sagt das
  Dashboard, ab Stufe 1 auch den Vornamen und die Klassenstufe; wer eine
  App bekommt, legst du im Dashboard beim Zuweisen fest.
- Mehrere Geräte zusammen: kein Spielen gegeneinander, kein gemeinsames
  Arbeiten in Echtzeit, keine Nachrichten zwischen Schüler:innen, keine
  Daten, die sich Apps untereinander teilen.
- Mails, Push-Nachrichten oder Erinnerungen verschicken. Auf die
  Startseite der Schüler:innen bringt eine App die Lehrkraft beim Zuweisen.
- Inhalte von anderen Servern laden: keine CDNs, keine Google Fonts, keine
  Bilder oder Videos von anderen Seiten (Links zu anderen Seiten sind in
  Ordnung).
- Daten irgendwohin schicken, Statistik- oder Werbedienste einbinden.
- KI-Dienste aus der App heraus aufrufen.
- Nach Namen, E-Mail-Adressen oder Klassen fragen, auch nicht für eine
  Bestenliste auf dem Gerät. Ab Stufe 1 gibt das Dashboard der App den
  Vornamen und die Klassenstufe.
- Tests oder Noten: Dafür gibt es keine Lern-Apps.
- Bestenlisten und alles, worin Schüler:innen Inhalte oder Ergebnisse
  anderer sehen (gemeinsame Tafeln, gegenseitiges Bewerten). Erlaubt ist
  ein gemeinsames Ziel ohne Namen, etwa „Eure Klasse hat diese Woche 500
  Aufgaben gelöst“ (siehe „Was deine App alles kann“).
- Abgaben an dich (Texte, Bilder, Aufnahmen), Live-Abfragen im Unterricht
  und KI-Dienste baut die App nicht selbst. Dafür sind Funktionen der
  Plattform geplant (siehe „Geplante Funktionen der Plattform“).
- Geheimes in der App: Alle Dateien einer App sind für jeden lesbar, der
  die Adresse kennt. Also keine Lösungen von Klassenarbeiten, keine
  personenbezogenen Daten.
- Inhalte ohne passende Lizenz: kein Material aus Schulbüchern oder
  Arbeitsheften, keine Scans, keine Bilder oder Aufnahmen aus dem Netz ohne
  freie Lizenz. Was im Unterricht gezeigt werden darf, darf deshalb noch
  nicht in eine App, denn eine App ist öffentlich erreichbar.

Braucht deine Idee etwas davon, sprich mit der Dashboard-Administration.
Manches lässt sich direkt ins Dashboard einbauen.

### Inhalte und Lizenzen

Alles, was die App braucht, liegt in ihrem Repository: Bibliotheken,
Schriften, Bilder, Klänge, Noten, Texte, Aufgaben. Zu jeder Datei steht
dabei, wer sie gemacht hat und unter welcher Lizenz sie steht.

- **Was du selbst gemacht hast** (auch mit Hilfe einer KI), stellst du
  unter eine offene Lizenz: für Code MIT oder EUPL, für Inhalte CC BY oder
  CC BY-SA.
- **Was von anderen kommt**, muss eine freie Lizenz haben, die das
  Veröffentlichen erlaubt: für Code eine Open-Source-Lizenz, für Schriften
  die SIL Open Font License, für Inhalte CC0, CC BY oder CC BY-SA. Dazu
  gehören Name und Quelle.
- **Gemeinfreies** (zum Beispiel sehr alte Noten) geht mit Quellenangabe.
  Achtung bei Noten: Auch wenn die Komposition gemeinfrei ist, kann die
  Ausgabe (der Notensatz) geschützt sein.
- Die KI legt die Lizenzangaben in einem festen Format an (siehe „Für die
  KI“). Die Plattform prüft, dass zu jeder Datei eine erlaubte Lizenz
  angegeben ist. Verlangt eine Lizenz, dass Name und Quelle genannt werden
  (etwa CC BY), nennt die App sie selbst.

### Wie die Plattform prüft

Ob eine App wirklich nichts von anderen Servern lädt und nichts nach außen
schickt, prüft die Plattform selbst, nicht du und nicht deine KI:

1. Die Dateien werden durchsucht, bevor eine Version veröffentlicht werden
   kann.
2. Die App wird automatisch in einem Browser ohne Internetverbindung
   geöffnet, am Handy und am Rechner, hell und dunkel, mit jedem Einstieg.
   Jeder Versuch, einen anderen Server zu erreichen, wird festgestellt.
   Die Bildschirmfotos sieht, wer freigibt oder veröffentlicht.
   (Noch im Aufbau.)
3. Jede neue Version wird mit gespeicherten Ständen früherer Versionen
   geöffnet: Ein Update darf keinen Lernstand verlieren. (Noch im Aufbau.)
4. Weicht eine Version von dem ab, was freigegeben wurde (Stufe,
   Berechtigungen, Zahlen für Lehrkräfte, Zweck), braucht sie wieder eine
   Freigabe.
5. Im Betrieb verhindert der Browser jeden Zugriff auf andere Server
   ohnehin.
6. Die Plattform selbst hat Tests, die ihre Regeln bei jeder Änderung
   überprüfen.

Bis die Schritte 2 und 3 laufen, probiert die Administration das bei der
Freigabe von Hand aus. Neue Versionen ohne Freigabe probierst du selbst in
der Vorschau aus, bevor du sie veröffentlichst.

### Was du brauchst

- Ein Konto bei einem Git-Dienst: [Codeberg](https://codeberg.org)
  (gemeinnützig, in der EU), GitHub oder GitLab. Dort liegt der Code deiner
  App in einem Repository, öffentlich oder privat (siehe „Repository“ bei
  den Vorgaben für die KI).
- Eine KI, die mit Git umgehen kann (zum Beispiel ein Programmier-Assistent
  auf deinem Rechner). Sie übernimmt das Bauen und Veröffentlichen.

### Ablauf

1. **Idee klären:** Was sollen die Schüler:innen üben? Welche Stufe reicht?
2. **Bauen lassen:** Gib deiner KI den Link zu dieser Seite (oder den
   Text unter „Lern-Apps“ → „Meine Apps“ → „So baust du eine Lern-App“, der
   auch die Adressen deiner Schule nennt) und beschreibe die App. Sie legt das Repository an und baut die App nach den Vorgaben.
3. **Ausprobieren:** Auf deinem Rechner, am Handy und am Tablet (siehe
   „Lokal testen“; mit `?lernapp-debug` an der Adresse spielst du auch
   Schüler:in und Lehrkraft durch).
4. **Früh anmelden:** Sobald das Repository mit `lernapp.json` angelegt
   ist, trägst du die App unter „Lern-Apps“ im Dashboard ein – am besten
   lange vor der ersten fertigen Version. Ab dann prüft das Dashboard jeden
   Stand, den deine KI hochlädt, und zeigt dir unter „Meine Apps“ das
   Ergebnis und eine Vorschau. Bei jeder App steht dort, was als Nächstes
   zu tun ist und wer dran ist (du, deine KI oder die Administration),
   dazu ein „Text für deine KI“ mit allem, was sie zu deiner App wissen
   muss (`id`, Repository, Stufe, die Adressen für die Prüfung). Live geht
   dabei nichts: Was veröffentlicht wird, entscheidest du (Schritt 8). Beim
   Anmelden gibst du nur das Repository an (bei einem privaten zeigt dir
   das Dashboard danach den Schlüssel, den du dort einträgst), die
   Adresse `<id>.<app-domain>` (die `id` aus `lernapp.json`; das Dashboard
   schlägt sie aus dem Namen des Repositorys vor). Name, Fach, Stufe, Zweck und
   Berechtigungen liest das Dashboard aus `lernapp.json`. Dabei bestätigst
   du, dass du alle Inhalte
   (Noten, Bilder, Texte, Klänge) verwenden darfst. Die Administration
   bekommt eine Nachricht, prüft die App und gibt sie frei oder gibt sie
   dir mit einer Anmerkung zurück. Du bekommst jeweils eine Mail; nach
   der Freigabe ist die Adresse in wenigen Minuten eingerichtet.
5. **Im Dashboard ausprobieren:** Jeder geprüfte Stand hat eine Vorschau,
   so wie ihn die Schüler:innen sehen, aber ohne Dashboard (nur du und
   die Administration öffnen sie, mit der Anmeldung). Speichert die
   App etwas (Stufe 1 und 2), öffnet „Testen“ daneben genau diesen Stand
   unter `https://test-<id>.<app-domain>/` mit deiner Anmeldung im
   Dashboard. Eine Leiste in der App zeigt den Testmodus; dort spielst du
   Schüler:in oder Lehrkraft und löschst deine Testdaten. Gespeichert wird
   nur in diesen Testdaten, nach sieben Tagen werden sie gelöscht; die
   Zahlen für Lehrkräfte (Stufe 2) siehst du bei deiner App unter
   „Rückmeldungen (Test)“. Das geht vom Anmelden an, auch bevor die App
   freigegeben ist, und nur für dich und die Administration.
6. **Versionen:** Das Dashboard prüft jeden Branch und jedes Tag im
   Repository (die neuesten 20): sofort, wenn deine KI die Prüfung
   anstößt, sonst innerhalb von zehn Minuten (oder mit „Jetzt prüfen“ bei
   deiner App unter „Meine Apps“). Dort siehst du jede Version mit Namen,
   Datum und Ergebnis. Wie du arbeitest, entscheidest du: Du kannst immer
   den neuesten Stand des Hauptzweigs (`main`) nehmen oder fertige
   Versionen mit einem Tag markieren (zum Beispiel `v1.2`); eine Regel für
   Namen oder Nummern gibt es nicht. Meldet die Prüfung Fehler, liest deine
   KI sie selbst (oder du gibst ihr die Meldungen) und verbessert die App.
7. **Erste Freigabe:** Ist eine Version fertig, klickst du bei ihr auf
   „Zur Freigabe geben“. Jemand aus der Administration probiert sie in der
   Vorschau aus und gibt die App mit dieser Version frei oder schreibt dir,
   was noch fehlt.
8. **Veröffentlichen:** Du klickst bei der freigegebenen Version auf
   „Veröffentlichen“. Dann ist die App unter `https://<id>.<app-domain>/`
   erreichbar.
9. **Neue Versionen veröffentlichst du selbst, wann du willst:** Deine KI
   lädt sie hoch wie in Schritt 6. Besteht eine Version die Prüfung,
   probierst du sie in der Vorschau aus und klickst im Dashboard unter
   „Lern-Apps“ auf „Veröffentlichen“. Nichts geht von selbst live: Bis
   dahin bleibt die bisherige Version in Betrieb. Zu einer früheren
   Version kannst du jederzeit zurück („Wieder veröffentlichen“); die
   letzten fünf veröffentlichten bleiben dafür erhalten, auch wenn kein
   Branch oder Tag mehr auf sie zeigt.
   - Ändert eine Version, was freigegeben wurde (Stufe, Berechtigungen,
     Zweck oder was Lehrkräfte sehen), gibst du sie vorher wieder zur
     Freigabe. Das Dashboard sagt es dir mit dem Grund. Neue Übungen,
     Einstiege oder Einstellungen brauchen keine; die ganze Liste steht
     unter „Wann eine Version eine neue Freigabe braucht“.
   - Die Administration sieht jede veröffentlichte Version, schaut sie
     sich stichprobenartig an und kann eine App auf eine frühere Version
     zurückstellen oder wieder jede Version selbst freigeben.

### Apps zuweisen

Ob andere Lehrkräfte deine App unter „Alle Apps“ sehen und ihren Kursen
zuweisen können, entscheidest nur du, bei deiner App unter „Meine Apps“ („Für
andere Lehrkräfte in »Alle Apps« zeigen“). Zuerst ist sie nur für dich; du
kannst das jederzeit ändern.

- **Für einen Kurs einschalten:** Unter „Lern-Apps“ → „Alle Apps“ wählst du
  mit „Für Kurse einschalten“, welche deiner Kurse eine App benutzen. Die
  Schüler:innen finden sie dann unter „Lern-Apps“ und können frei üben, und
  im Kursbuch dieser Kurse steht bei den Hausaufgaben ein Knopf für die
  App.
- **Hausaufgaben stellen:** Wähl im Kursbuch die Stunde aus, zu der etwas
  fertig sein soll, und tippe bei den Hausaufgaben auf den Knopf der App,
  gleich unter „Nextcloud“. Dort wählst du Aufgaben aus und für wen sie
  sind: für alle im Kurs oder für einzelne. Das geht mehrmals, zum Beispiel
  drei Aufgaben für alle und zwei mehr für die, die noch üben müssen.
  Verschiebst du die Stunde, wandert die Hausaufgabe mit.
- **Extra-Aufgaben für einzelne:** Bei Apps der Stufe 2 steht in den
  Rückmeldungen neben jeder Schüler:in „Extra-Aufgaben“. Der Knopf öffnet
  dasselbe Fenster, mit dem vorgewählt, was ihr noch schwerfällt, wenn die
  App das meldet. Andere sehen nicht, wer etwas extra bekommt.
- **Ohne Kursbuch:** Auch unter „Alle Apps“ stellst du mit „Zuweisen“
  Aufgaben, für einen Kurs oder für einzelne. Mit einem Datum ist es eine
  Hausaufgabe für diesen Tag; die nächsten Stunden des Kurses stehen als
  Knöpfe da. Ohne Datum bleibt die App zugewiesen, bis du sie entfernst.
- **Überblick:** Unter „Lern-Apps“ → „Meine Kurse“ steht je Kurs, was
  eingeschaltet ist und welche Hausaufgaben du gestellt hast. Dort änderst
  und entfernst du sie und siehst die Rückmeldungen.
- **Nur an Kurse:** An eine ganze Klasse lässt sich eine App nicht mehr
  zuweisen, nur an deine Kurse und an einzelne Schüler:innen daraus.
  Frühere Zuweisungen an eine Klasse gelten weiter, bis du sie änderst
  oder entfernst.
- **Einstellungen:** Bietet die App Einstellungen an, füllst du sie beim
  Zuweisen aus, zum Beispiel ein Tagesziel, eine Stufe, eine eigene
  Wortliste oder wie im Unterricht gerechnet wird (etwa schriftlich
  subtrahieren mit Übertrag oder mit Entbündeln). Jede Wahl ist erklärt,
  oft mit einem Bild, das zeigt, wie es in der App aussieht; vorgewählt ist
  der Standard der App. Weist du die App einzelnen Schüler:innen zu, gelten
  die Einstellungen nur für sie. Öffnen die Schüler:innen die App direkt,
  gilt die neueste Zuweisung, die sie erreicht. Was du einträgst, sehen die
  Schüler:innen; trage nichts Persönliches ein.
- **Deine Einstellungen:** Manches wählst du nur einmal für die App, zum
  Beispiel, wie du schriftlich subtrahieren lässt. Das stellst du unter
  „Alle Apps“ bei der App mit „Deine Einstellungen“ ein, oder beim
  Zuweisen mit „Ändern“. Es gilt für alle deine Zuweisungen dieser App,
  auch für die bestehenden, und wenn du die App selbst öffnest. Andere
  Lehrkräfte wählen für ihre Zuweisungen selbst.
- **Aufgaben auswählen:** Manche Apps haben dafür eine eigene Seite. Dann
  steht im Fenster „In … auswählen“: Die App öffnet sich in einem neuen Tab,
  du siehst dir die Aufgaben an und wählst aus. Unten steht die ganze Zeit
  eine Leiste: für wen du auswählst, wie viel schon dabei ist,
  „Übernehmen“ und „Abbrechen“. Mit „Übernehmen“ schließt sich der Tab, und
  die Auswahl steht im Fenster im Dashboard. Bei kleinen Apps hakst du die
  Übungen gleich im Fenster ab, zuerst steht da, was zur Klassenstufe des
  Kurses passt. Gibt die App Zeiten an, siehst du, wie lange jede:r etwa
  braucht. Die Zeit schätzt die App.
- **Nichts aus Versehen doppelt:** Was du diesem Kurs schon aufgegeben hast,
  ist beim Auswählen mit dem Datum markiert, und über der Auswahl steht,
  was davon noch einmal dabei ist. Auswählen kannst du es trotzdem. Bei
  einzelnen Schüler:innen zählt auch, was ihr Kurs schon hatte.
- **Für die Schüler:innen** stehen Aufgaben mit Datum bei ihren
  Hausaufgaben neben dem Stundenplan, in der Stunde an diesem Tag und mit
  „Öffnen“ zum direkten Loslegen. Wie bei anderen Hausaufgaben haken sie
  selbst ab, was erledigt ist; meldet die App ihr Ergebnis (Stufe 2),
  geschieht das von allein. Ihren eigenen Haken siehst du nicht. Apps ohne
  Datum stehen unter „Lern-Apps“ und, wenn du „Auf der Startseite zeigen“
  wählst, auf ihrer Startseite unter „Zu erledigen“.
  Erreichen mehrere Zuweisungen derselben App eine Schüler:in, steht die
  App unter „Lern-Apps“ nur einmal da, mit der Zuweisung, deren Datum am
  nächsten liegt; ohne Datum mit der neuesten. Bei den Hausaufgaben steht
  jede für sich.
- **Unter „Lern-Apps“** im Dashboard: erst die zugewiesenen Apps, dann
  alle nach Fach. Schüler:innen sehen den Eintrag „Lern-Apps“ erst, wenn
  ihnen eine App zugewiesen ist oder eine App Daten für sie speichert.
- **Als Link:** Die Adresse der App funktioniert auch so, zum Beispiel im
  Chat, in der Nextcloud oder als QR-Code an der Tafel. Ist jemand noch
  nicht angemeldet, führt der Link über das Dashboard und zurück. Mit
  `?start=` und dem Namen eines Einstiegs führt er direkt dorthin. Ob eine
  Aufgabe erledigt ist (Stufe 2), erfährst du nur, wenn die Schüler:innen
  die App im Dashboard über die Zuweisung öffnen, nicht über so einen Link.

Öffnen kann jede:r eine veröffentlichte App, auch ohne Zuweisung. Die
Zuweisung sorgt dafür, dass die Schüler:innen sie finden, und legt
fest, was du siehst: Bei Stufe 2 siehst du die Rückmeldungen nur der
Schüler:innen, denen du die App zugewiesen hast, und erst ab der
Zuweisung; Werte je Woche für die letzten acht Wochen. Jede Schüler:in
sieht ihre eigene Zeile genau so, mit deinem Namen.

### Meldungen aus der App

Soll deine App Fehler und Ideen sammeln, bitte deine KI um einen Knopf
„Fehler melden“ (mit `LernApp.feedback()`, siehe „Für die KI“). Ob die
App dafür ein eigenes Formular hat oder das der Plattform nimmt,
entscheidest du. Die Meldungen findest du bei deiner App unter „Meine
Apps“, jede mit Version und auf Wunsch technischen Angaben. „Für deine
KI kopieren“ gibt deiner KI alle offenen auf einmal, ohne Namen; was
behoben ist, markierst du als erledigt. Zur ersten neuen Meldung bekommst
du eine Mail, zu weiteren erst wieder, wenn du alle erledigt hast.

Weil jede App die Anmeldung braucht, siehst du bei jeder Meldung, wer sie
geschickt hat, und kannst nachfragen; das Formular sagt es vor dem Senden.
Das gilt auch auf Stufe 0: Die App selbst erfährt den Namen nicht, nur du
im Dashboard. Möchtest du Meldungen lieber ohne Namen, etwa für ehrliche
Rückmeldungen zur App, stellt deine KI in `lernapp.json`
`"feedback": "anonym"` ein. Meldungen werden mit dem Schuljahr gelöscht.

Dazu meldet jede App Programmfehler von selbst, die beim Benutzen
auftreten, ohne Namen: Du siehst sie unter den Meldungen als „Fehler, die
die App selbst gemeldet hat“, jede Art einmal mit ihrer Anzahl und
Version. Dazu gehört auch, wenn die App etwas von einem anderen Server
laden will und der Browser das blockiert. So merkst du, wenn eine neue
Version etwas kaputt macht, bevor es jemand meldet. „Für deine KI
kopieren“ nimmt sie mit.

### Nutzung

Bei jeder freigegebenen App steht unter „Nutzung“, wie viele Schüler:innen
sie in den letzten zehn Wochen je Woche geöffnet haben, ohne Namen und
erst ab fünf (darunter „unter 5“). Darunter steht dasselbe nach Klasse
und nach Einstieg (über einen Link mit Einstieg geöffnet oder in der App
dorthin gewechselt), die zehn Wochen zusammengezählt. Jede Woche zählt
jede Schüler:in dabei einmal. Du selbst, andere Lehrkräfte und der
Testmodus zählen nicht mit.

Hast du eine App zugewiesen, zeigt „Nutzung“ bei der Zuweisung (unter
„Zugewiesen“), wie viele Schüler:innen dieser Zuweisung die App je Woche
geöffnet haben, seit du sie zugewiesen hast, und daneben die ganze Schule;
auch hier ohne Namen und erst ab fünf. Die Administration sieht unter
„Lern-Apps prüfen“ die Nutzung aller Apps auf einen Blick.

Wer die App geöffnet hat, merkt sich das Dashboard nur für die laufende
Woche, damit niemand doppelt zählt; danach bleiben nur die Zahlen.

### Schüleransicht

„Schüleransicht“ bei einer Zuweisung (unter „Zugewiesen“) öffnet die App
so, wie deine Schüler:innen sie mit dieser Zuweisung bekommen: mit deinen
Einstellungen und Aufgaben, am Anfang ohne Lernstand. So siehst du, was
sie erwartet, und kannst es der Klasse am Beamer zeigen. Namen und
Ergebnisse von Schüler:innen kommen darin nicht vor, auch dein Name nicht.

Du kannst alles ausprobieren: Nichts davon landet in deinem eigenen Stand,
in den Rückmeldungen oder in der „Nutzung“. Über der App steht
„Schüleransicht“ mit „Beenden“; danach ist weg, was du ausprobiert hast.
Nur „Fehler melden“ geht wirklich an die Lehrkraft der App.

### Was bleibt, wenn …

Das Dashboard bietet einen sicheren Ort für Lern-Apps, aber es soll sie
nicht festhalten. Eine App muss auch ohne das Dashboard weiterleben können.

- **… du die Schule verlässt:** Die App bleibt in der freigegebenen Version
  in Betrieb; das Dashboard bewahrt jede freigegebene Version auf. Weil der
  Code unter einer offenen Lizenz steht, darf die Schule ihn weiter
  anbieten, und eine andere Lehrkraft kann die App übernehmen und
  weiterentwickeln: Bei deiner App unter „Meine Apps“ übergibst du sie
  („App übergeben“), mit allen Zuweisungen; ab dann steht sie unter ihren
  Apps. Bist du schon weg, übergibt die Administration sie. Ist dein
  Repository privat, übertrage es vorher an die Lehrkraft, die übernimmt,
  oder mach es öffentlich.
- **… du die App woanders anbieten möchtest:** Die App besteht aus
  gewöhnlichen Webseiten-Dateien. Du kannst sie jederzeit auch auf einem
  anderen Webserver veröffentlichen (zum Beispiel Codeberg Pages oder
  GitHub Pages). Dort läuft sie ohne Anmeldung, der Lernstand bleibt im
  Browser. Damit ist sie für alle offen: Prüfe vorher, dass wirklich jede
  Datei frei lizenziert ist.
- **… es das Dashboard nicht mehr gibt:** Das wird rechtzeitig angekündigt,
  mindestens bis zum Ende des Schuljahres. Schüler:innen laden ihren Stand
  herunter und können ihn in einer anderswo laufenden Kopie der App wieder
  laden. Die Schule veröffentlicht zum Schluss die Liste aller Apps mit
  Repository (bei öffentlichen) und freigegebener Version. Danach wird alles Gespeicherte
  gelöscht.
- **… eine andere Schule die App nutzen möchte:** Das Dashboard ist freie
  Software, und die Schnittstelle der Apps steht unter einer freien Lizenz.
  Eine andere Schule kann dieselbe Plattform betreiben oder die
  Schnittstelle in ihrem eigenen System nachbauen.

Darum sind offene Lizenzen Pflicht (siehe „Inhalte und Lizenzen“): für den
Code MIT oder EUPL, für Inhalte (Texte, Bilder, Aufgaben) CC BY oder
CC BY-SA. Weil alles mit seiner Lizenz im Repository liegt, ist jede Kopie
des Repositorys vollständig.

---

## Für die KI: Vorgaben

Du baust und veröffentlichst eine Lern-App für das Schul-Dashboard einer
Schule. Halte dich genau an diese Vorgaben. Die automatische Prüfung lehnt
Versionen ab, die dagegen verstoßen. Frag die Lehrkraft, wenn eine Vorgabe
der gewünschten App im Weg steht, statt sie zu umgehen.

**Diese Vorgaben werden weiterentwickelt.** Lies sie zu Beginn jeder
Arbeit an der App neu, von ihrer Adresse und nicht aus dem Gedächtnis oder
einer alten Kopie. Was sich geändert hat, steht unten unter „Änderungen an
diesen Vorgaben“, mit Datum. In der `AGENTS.md` der App steht, nach
welchem Stand sie zuletzt gebaut wurde (Vorlage unten); passe die App an
alles an, was seitdem dazugekommen ist, sag der Lehrkraft in einem Satz,
was du deshalb geändert hast, und trag dann das neue Datum ein. Lade dabei
auch `_lernapp/lernapp-1.js` neu herunter (siehe „Die Schnittstelle“).

### Repository

Ein Git-Repository auf Codeberg, GitHub oder GitLab, öffentlich oder
privat.

- **Privat:** Bei der Anmeldung zeigt das Dashboard einen Schlüssel
  (Deploy-Schlüssel). Die Lehrkraft trägt ihn im Repository ein, nur zum
  Lesen (GitHub: Settings → Deploy keys, ohne „Allow write access“;
  Codeberg: Einstellungen → Deploy-Schlüssel; GitLab: Settings →
  Repository → Deploy keys). Damit holt allein das Dashboard die App.
  Lege nirgends sonst Zugangsdaten an und mach das Repository nicht über
  andere Wege zugänglich.
- Auch ein privates Repository braucht `LICENSE` und die Lizenzangaben: Sie
  regeln, was die Schule mit der App tun darf, auch wenn die Lehrkraft die
  Schule verlässt.

Zum Beispiel:

```
lernapp.json          Beschreibung der App (Pflicht)
app/                  der ausgelieferte Ordner ("dir": "app")
  index.html          Einstieg (oder wie unter "entry" angegeben)
  js/, style.css      Code und Stile in eigenen Dateien
  klaenge/, fonts/    Klänge, Schriften und Bilder als eigene Dateien
  _lernapp/lernapp-1.js Kopie der Schnittstelle (lokal und auf anderen Servern)
tests/, package.json  automatische Tests (empfohlen, siehe unten), werden nicht ausgeliefert
LICENSE               die eigene Lizenz der App (Pflicht, die Lehrkraft wählt sie)
LICENSES/             Lizenztexte aller verwendeten Lizenzen, z. B. LICENSES/MIT.txt
REUSE.toml            Lizenzangaben für Ordner und Dateien ohne Kopfzeile
AGENTS.md             Hinweise für KI-Agenten (Vorlage unten)
lernapp-tests/staende/ Beispielstände früherer Versionen (siehe „Alte Stände“)
README.md             optional
```

- Ausgeliefert wird der Ordner aus `"dir"` in `lernapp.json` (Standard: das
  ganze Repository). Dateien und Ordner, die mit `.` beginnen, sowie
  `README.md`, `AGENTS.md`, `LICENSE`, `LICENSES/`, `REUSE.toml`,
  `*.license` und `lernapp-tests/` werden nicht ausgeliefert.
- Erlaubte Dateitypen im ausgelieferten Ordner: `html css js mjs json svg
  png jpg jpeg webp gif ico mp3 ogg wav m4a mid woff2 txt md webmanifest`. Keine
  symbolischen Links. Höchstens 200 MB, das Repository höchstens 500 MB.
- Kein Build-Schritt auf dem Server: Was im Repository liegt, wird so
  ausgeliefert. Wenn du ein Framework oder einen Bundler verwendest, lege
  das fertige Ergebnis in einen Ordner (zum Beispiel `dist/`), committe ihn
  und trage ihn unter `"dir"` ein.
- Nur relative Pfade, auch für die Schnittstelle (`_lernapp/lernapp-1.js`),
  nie `/…` und kein `<base>`. Im Betrieb liegt die App an der Wurzel ihrer
  Adresse, die Vorschau vor der Freigabe aber in einem Unterordner, ebenso
  auf GitHub Pages: Sie muss unter jedem Pfad laufen.
- **Eigene Dateien statt einer großen HTML-Datei.** Code, Stile,
  Klänge, Schriften und Bilder liegen jeweils in eigenen Dateien
  (`index.html`, `app.js`, `style.css`, `klaenge/…`, `fonts/…`), nicht
  als Base64 oder `data:`-Adresse eingebettet. So hat jede Datei ihre
  eigene Lizenzangabe, die Prüfung sieht alles, Änderungen bleiben im
  Repository lesbar, und der Browser lädt bei einem Update nur, was sich
  geändert hat. Klänge lädst du mit `fetch('klaenge/…')`, am besten erst,
  wenn sie gebraucht werden. Eine Textdatei (HTML, CSS, JavaScript, JSON)
  ist höchstens 5 MB groß, sonst lehnt die Prüfung sie ab; kleine Symbole
  als SVG oder `data:` sind in Ordnung. Die App muss sich nicht durch
  Doppelklick als Datei öffnen lassen: Getestet wird über einen Webserver
  (siehe „Lokal testen“).
  - **Liegt eine App schon als eine einzige Datei vor:** Teile sie zuerst
    auf, in einem eigenen Commit und ohne sonst etwas zu ändern. Prüfe
    danach, dass alle Klänge und Bilder genau wie vorher sind und jede
    Übung läuft, und erst dann passe sie an diese Vorgaben an.
- Bibliotheken (zum Beispiel für Notensatz oder Klang), Schriften, Bilder,
  Klänge und Noten gehören als Datei ins Repository, nie per CDN oder als
  Verweis auf eine andere Seite, jeweils mit Lizenzangabe (siehe unten).

### Lizenzangaben (REUSE)

Das Repository folgt dem Standard [REUSE](https://reuse.software): Zu
jeder Datei ist maschinenlesbar angegeben, wer sie gemacht hat und unter
welcher Lizenz sie steht.

- Die Texte aller verwendeten Lizenzen liegen unter `LICENSES/`, benannt
  nach ihrer SPDX-Kennung (`LICENSES/MIT.txt`, `LICENSES/CC-BY-4.0.txt`).
- In Textdateien als Kopfkommentar:

  ```js
  // SPDX-FileCopyrightText: 2026 Name der Lehrkraft
  // SPDX-License-Identifier: MIT
  ```

- Für Ordner, Bilder, Klänge und mitgelieferte Bibliotheken in
  `REUSE.toml`:

  ```toml
  version = 1

  [[annotations]]
  path = "noten/**"
  SPDX-FileCopyrightText = "2026 Name der Lehrkraft"
  SPDX-License-Identifier = "CC-BY-SA-4.0"

  [[annotations]]
  path = "lib/vexflow.js"
  SPDX-FileCopyrightText = "VexFlow-Autoren"
  SPDX-License-Identifier = "MIT"

  [[annotations]]
  path = "klaenge/klavier-c4.mp3"
  SPDX-FileCopyrightText = "Name der Urheberin, Quelle: https://…"
  SPDX-License-Identifier = "CC-BY-4.0"
  ```

- Übernimm die Lizenz einer Bibliothek aus ihrem eigenen Kopfkommentar oder
  ihrer Lizenzdatei, rate sie nie. Ist eine Lizenz unklar, nimm die Datei
  nicht auf und frag die Lehrkraft.
- Erlaubte Kennungen: für Code von der OSI anerkannte Lizenzen (zum
  Beispiel `MIT`, `BSD-3-Clause`, `Apache-2.0`, `MPL-2.0`, `EUPL-1.2`,
  `LGPL-3.0-or-later`, `GPL-3.0-or-later`), für Schriften `OFL-1.1`, für
  Inhalte `CC0-1.0`, `CC-BY-4.0`, `CC-BY-SA-4.0` (auch 3.0), für
  Gemeinfreies `LicenseRef-PublicDomain` mit Quelle, für das Logo der
  Schule `LicenseRef-Schullogo` (siehe unten). Alles andere lehnt die
  Prüfung ab.
- **Das Logo der Schule** darf jede App zeigen. Die Datei bekommt als
  Urheber den Namen der Schule und die Kennung `LicenseRef-Schullogo`;
  dazu gehört `LICENSES/LicenseRef-Schullogo.txt` mit einem Satz, zum
  Beispiel „Logo der Schule, für Lern-Apps der Schule freigegeben.“ Die
  Kennung gilt nur für Bilddateien.
- Prüfen kannst du lokal mit dem Werkzeug `reuse lint`. Die Plattform
  prüft dieselben Angaben (Kopfzeilen, `.license`-Dateien, `REUSE.toml`)
  und dazu, dass nur erlaubte Kennungen vorkommen.
- Der Info-Knopf zeigt diese Angaben nicht. Verlangt eine Lizenz,
  dass Name und Quelle genannt werden (etwa CC BY oder CC BY-SA), nenne sie
  in der App, zum Beispiel auf einer Seite „Quellen“.

### lernapp.json

```json
{
  "id": "intervalle-hoeren",
  "title": "Intervalle hören",
  "description": "Ein Intervall erklingt, du wählst den Namen.",
  "subject": "Musik",
  "version": "1.0.0",
  "level": 1,
  "entry": "index.html",
  "dir": "app",
  "purpose": "Die App merkt sich, welche Intervalle du schon sicher erkennst, damit sie die anderen öfter übt.",
  "starts": [
    { "id": "terzen", "label": "Nur Terzen" },
    { "id": "quinten", "label": "Quinten und Quarten" }
  ],
  "capabilities": [],
  "settings": [],
  "teacher_view": []
}
```

| Feld | Bedeutung |
|---|---|
| `id` | Kleinbuchstaben, Ziffern, Bindestriche; 3–40 Zeichen; dieselbe wie bei der Anmeldung im Dashboard, bleibt über alle Versionen gleich; zugleich der Name ihrer Adresse (`https://<id>.<app-domain>/`) |
| `title`, `description` | kurz, auf Deutsch, Schüler:innen werden geduzt; das Dashboard zeigt vom Titel höchstens 60 Zeichen |
| `subject` | freiwillig: Fach, ausgeschrieben; ohne steht die App unter „Ohne Fach“ |
| `version` | freiwillig, frei wählbar (höchstens 40 Zeichen), zum Beispiel `1.2.0`; das Dashboard zeigt sie bei der Version an |
| `level` | `0`, `1` oder `2` (siehe oben) |
| `entry` | die HTML-Datei, mit der die App startet, relativ zu `dir` |
| `dir` | der Ordner, der ausgeliefert wird (Standard `"."`) |
| `purpose` | ab Stufe 1 Pflicht: ein Satz für Schüler:innen, wozu gespeichert wird, höchstens 300 Zeichen |
| `starts` | optional: Einstiege, auf die ein Link direkt führt (`?start=<id>`); `id` aus Kleinbuchstaben, Ziffern und Bindestrichen, höchstens 40 Zeichen, `label` kurz und auf Deutsch (siehe „`LernApp.ready()`“ und „`LernApp.opened()`“) |
| `capabilities` | was die App über das Übliche hinaus braucht: `"microphone"`, `"camera"`, `"midi"`; nur, wenn die App es wirklich braucht; wird bei der Freigabe genehmigt und erscheint mit der Stufe als Symbol an der App (siehe unten) |
| `settings` | optional, alle Stufen: Einstellungen, die Lehrkräfte beim Zuweisen ausfüllen, oder mit `"scope": "teacher"` einmal für alle ihre Zuweisungen (siehe „Einstellungen der Lehrkraft“) |
| `teacher_view` | nur Stufe 2: die Zahlen, Raster und Tabellen je Woche, die Lehrkräfte sehen; mit `"class_total": true` bekommt die App die Summe der Klasse (siehe „Was die Lehrkraft sieht“ und „Gemeinsames Ziel ohne Namen“) |
| `results` | nur Stufe 2: dasselbe je Zuweisung; Raster und Tabellen können ihre Zeilen beim Zuweisen bekommen, mit `rows_from` (Datei mit allen Zeilen), `rows_setting` (Einstellung mit der Auswahl) und `count_setting` (Aufgaben je Schüler:in) (siehe „Zeilen je Zuweisung“) |
| `feedback` | optional, alle Stufen: `"mit_namen"` (Standard) oder `"anonym"`; ob die Lehrkraft bei Meldungen aus der App (`LernApp.feedback()`, siehe unten) sieht, wer sie geschickt hat; entscheidet die Lehrkraft |

Jeder `key` (in `settings`, `teacher_view`, `results` und den Zeilen,
Werten und Spalten von Rastern und Tabellen) besteht aus Kleinbuchstaben a–z, Ziffern und `_`,
beginnt mit einem Buchstaben und hat höchstens 40 Zeichen; nur die
Schlüssel in der Datei aus `rows_from` dürfen mehr. Ein `label` ist eine
Zeile mit höchstens 100 Zeichen. Passt ein Eintrag in `starts`,
`settings`, `teacher_view` oder `results` nicht dazu, meldet die Prüfung
einen Fehler und sagt, welcher es ist.

Für wen die App erscheint (Kurse, einzelne Schüler:innen), legen
Lehrkräfte im Dashboard fest, nicht in dieser Datei. Die App muss daher
immer auch für sich allein funktionieren, wenn jemand nur ihre Adresse
öffnet.

### Ohne Dashboard lauffähig

Die App muss auch ohne das Dashboard vollständig funktionieren, zum
Beispiel auf einem anderen Webserver oder lokal. `lernapp-1.js` erkennt
das und speichert dann im Browser (siehe „Lokal testen“). Daraus folgt:

- Kein Teil der App darf voraussetzen, dass jemand angemeldet ist oder dass
  `load()` einen gespeicherten Stand liefert.
- Der Lernstand ist das eigene JSON der App, ohne Bezug auf das Dashboard.
  So kann eine Schüler:in ihn herunterladen, in einer anderen Kopie der
  App wieder laden oder löschen (das übernimmt der Info-Knopf).
- Die App muss jederzeit ohne Stand neu anfangen können: Nach „Stand
  zurücksetzen“ liefert `load()` `null` (Stufe 0: Der `localStorage` der
  App ist leer).
- Keine Abhängigkeit von Diensten oder Formaten, die es nur hier gibt.
- Die Kopie unter `_lernapp/lernapp-1.js` bleibt im Repository, damit die
  App überall ohne Änderung läuft.

### Technische Rahmenbedingungen

Die App besteht nur aus statischen Dateien, die der Browser lädt. Es gibt
keinen eigenen Server, keine eigene Datenbank und keine eigene
Benutzerverwaltung, auch nicht über fertige Dienste (Firebase, Supabase
und ähnliche): Speichern, Anmeldung und Rollen kommen allein über
`lernapp-1.js` vom Dashboard. Wünscht sich die Lehrkraft etwas, das das
braucht (Spielen gegeneinander, gemeinsames Arbeiten, Konten), sag ihr,
dass es mit Lern-Apps nicht geht, statt es nachzubauen.

Die App läuft unter ihrer eigenen Adresse `https://<id>.<app-domain>/`,
getrennt vom Dashboard und von anderen Apps: Ihr Speicher im Browser
(`localStorage`, IndexedDB) gehört nur ihr. Daraus folgt:

- Alle Pfade relativ (siehe „Repository“).
- Keine Cookies, keine Service Worker. `history.pushState` nur mit
  relativen Pfaden (siehe „Zurück-Geste und Zurück-Taste“).

Der Browser setzt außerdem diese Regeln durch (Content Security Policy):

- Alles wird von der eigenen Adresse geladen. Anfragen an andere Server
  scheitern, auch `fetch`, WebSockets, Schriften und Bilder. Nur
  `lernapp-1.js` spricht mit dem Dashboard.
- `fetch` auf eigene Dateien (zum Beispiel `aufgaben.json`) funktioniert.
  `fetch` auf `blob:`- und `data:`-Adressen scheitert, auch wenn die App sie
  selbst erzeugt hat. Nimm gleich das `Blob`-Objekt (`blob.text()`,
  `blob.arrayBuffer()`) oder die Daten, aus denen es entstand. In `<img>`,
  `<audio>` und `<video>` gehen beide, in `<script>`, `<iframe>` und für
  Worker keine; Schriften nur als `data:`.
- Inline-`<script>` und `<style>` sind erlaubt.
- Die App kann nicht in andere Seiten eingebettet werden.
- Formulare werden nicht abgeschickt; behandle Eingaben in JavaScript.
- Keine nativen Dialoge (`alert`, `confirm`, `prompt`). Baue Rückmeldungen
  in die Seite ein.
- Mikrofon, Kamera und MIDI nur mit Eintrag unter `capabilities`. Audio verlässt das
  Gerät nicht.

Ein lokaler Webserver kennt diese Regeln nicht: Was sie verletzt, geht
lokal und scheitert erst im Dashboard. Darum gehören sie in die Tests (siehe
„Automatische Tests“). Das sind die Kopfzeilen im Betrieb:

```
Content-Security-Policy: default-src 'self'; script-src 'self' 'unsafe-inline' 'unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; media-src 'self' data: blob:; font-src 'self' data:; connect-src 'self' https://<dashboard>; form-action 'none'; frame-ancestors 'none'; base-uri 'none'
Permissions-Policy: camera=(), microphone=(), midi=(), geolocation=(), usb=(), serial=(), hid=(), payment=()
X-Content-Type-Options: nosniff
Referrer-Policy: no-referrer
Cross-Origin-Opener-Policy: same-origin
```

Freigegebene `capabilities` stehen in `Permissions-Policy` mit `(self)`.

### So prüft die Plattform

Das Dashboard prüft den neuesten Commit jedes Branches und jedes Tags. Das
Ergebnis steht in `status.json` (siehe „Veröffentlichen“).

1. **Dateien:** `lernapp.json`, Dateitypen, Größe, keine symbolischen
   Links, Lizenzangaben (wie bei `reuse lint`, nur erlaubte Kennungen) und keine
   Adressen anderer Server in `src`, `href` von Stylesheets, `srcset`,
   `url()`, `@import`, `import`, `fetch`, `XMLHttpRequest`, `WebSocket`,
   `EventSource`, `<base>`, `<meta http-equiv>` und SVG-Verweisen.
2. **Browser ohne Netz:** Die App wird mit genau den Regeln des Betriebs in
   einem Browser ohne Internetverbindung geöffnet, unter einem Unterordner:
   Einstieg und jeder Einstieg aus `starts`, in Handy-, Tablet- und
   Rechnergröße, hell und dunkel. Die Prüfung scheitert bei jedem Versuch,
   einen anderen Server zu erreichen (auch über zur Laufzeit
   zusammengesetzte Adressen), bei Verstößen gegen die Content Security
   Policy, bei JavaScript-Fehlern, nativen Dialogen, einem Seitenwechsel
   zu einer anderen Seite ohne Klick, einem fehlenden Info-Knopf, seitlich
   scrollenden Seiten und Cookies. Die
   Bildschirmfotos aller Größen sieht, wer freigibt oder veröffentlicht.
   Einen **Hinweis** (keinen Fehler) gibt es bei einer Leiste über die
   volle Höhe am linken Rand und, in Handygröße, bei einer festen Leiste
   mit mehreren Knöpfen am unteren Rand. Solche Leisten sind erlaubt; der
   Hinweis erinnert daran, die Regel unter „Gestaltung“ zu prüfen (die App
   darf nicht mit dem Dashboard zu verwechseln sein). Hinweise stehen unter
   `messages` mit `"art": "hinweis"`; lies sie und prüfe sie, statt sie zu
   übergehen.
3. **Alte Stände:** Die App wird mit jedem Beispielstand aus
   `lernapp-tests/staende/` geöffnet und mit dem Stand, den die zuletzt
   veröffentlichte Version bei ihrer Prüfung gespeichert hat. Die Prüfung
   scheitert bei JavaScript-Fehlern, bei `reset()` ohne Klick und wenn die
   App den Stand durch einen ohne `version` oder mit kleinerer `version`
   ersetzt. Fehlt ein Beispielstand für eine `version`, die eine frühere
   Version gespeichert hat, scheitert sie ebenfalls.
4. **Vergleich mit der Freigabe:** Was die Administration freigegeben hat,
   wird mit der neuen Version verglichen (siehe „Wann eine Version eine
   neue Freigabe braucht“).
5. **Im Betrieb** blockiert der Browser jeden Zugriff auf andere Server
   (siehe „Technische Rahmenbedingungen“). Versucht es die App trotzdem,
   erfährt es ihre Lehrkraft wie einen Programmfehler.

Die Schritte 2 und 3 (Browser ohne Netz, alte Stände) sind noch im
Aufbau. Bis sie laufen, probiert die Administration das beim Freigeben
selbst aus; halte dich trotzdem schon jetzt an alle Regeln.

Umgehe keine dieser Prüfungen. Lässt sich etwas ohne andere Server nicht
bauen, sag es der Lehrkraft.

### Wann eine Version eine neue Freigabe braucht

Verglichen wird mit der Version, die die Administration zuletzt
freigegeben hat.

| Neue Freigabe nötig | Keine neue Freigabe |
|---|---|
| `level` | `settings`, auch `"scope"`, Beispielbilder und Standardwerte |
| `capabilities` (die Reihenfolge ist egal) | `starts` |
| `purpose` (ab Stufe 1), jede Änderung am Wortlaut | `feedback` |
| `teacher_view` und `results`: jede Änderung an den Einträgen, auch an `label`, Reihenfolge, Zeilen, Werten und Spalten von Rastern und Tabellen, `mark`, `class_total`, `rows_from`, `rows_setting` und `count_setting` | `title`, `description`, `subject`, `version`, `entry`, `dir` |
| die Datei aus `rows_from`: eine Zeile mehr oder weniger, eine andere Reihenfolge, ein anderes `label`, `group`, `tasks`, `minutes` oder `in` | alles andere in der App: Code, Aufgaben, Gestaltung, Bilder, Klänge |

- Die erste Version einer App braucht immer eine Freigabe.
- Die Administration kann für eine App einstellen, dass sie jede Version
  selbst freigibt.
- Ob es nötig ist und warum, steht in `status.json` unter `needs_approval`
  und `approval_reasons` (siehe „Veröffentlichen“). Sag es der Lehrkraft
  gleich mit, und sammle solche Änderungen lieber in einer Version, als
  mehrmals hintereinander eine Freigabe zu brauchen.

### Gestaltung

- **Eigene Gestaltung, aber nicht mit dem Dashboard zu verwechseln.** Wie
  die App aussieht, entscheidest du. Sie darf ganz eigen gestaltet sein
  oder so, als gehöre sie zum Dashboard: Farben eines Farbschemas, Muster
  und Hintergründe, Flächen und Karten, Symbole (etwa Tabler Icons, MIT)
  und das Logo der Schule (Lizenzangabe unter „Lizenzangaben (REUSE)“) sind erlaubt. Wer die App sieht, darf aber nie
  glauben, im Dashboard zu sein und dessen Menü vor sich zu haben.
  - **So navigiert das Dashboard:** Am Rechner und am Tablet hat es links
    eine helle Leiste über die volle Höhe, oben das Logo und der Name der
    Schule, darunter Einträge aus Symbol und Name, manche mit einem Pfeil
    nach rechts, der aktuelle in der Akzentfarbe hinterlegt; daneben liegt
    der Inhalt auf einer Fläche über einem Hintergrundbild oder Muster. Am
    Handy hat es unten eine Tab-Leiste mit Symbolen und Namen (etwa
    „Heute“, „Woche“, „Nachrichten“, „Mehr“).
  - **Daraus folgt eines von beidem:** Ist die App passend zum Dashboard
    gestaltet (sein Farbschema, seine Muster oder Hintergründe), liegt ihre
    Navigation in ihrer eigenen Fläche: Reiter oder ein Umschalter oben in
    der Fläche, eine Übersicht auf der Startseite, ein Zurück-Knopf. Hat
    die App eine Leiste am linken oder unteren Rand, sieht die App als
    Ganzes eigen aus (eigene Farben, keine Hintergründe oder Muster des
    Dashboards), und eine seitliche Leiste trägt oben Namen und Symbol der
    App.
  - kein Name oder Schriftzug des Dashboards; der Name der App steht gut
    sichtbar auf ihrer Startseite.
  - keine Anmeldeseiten und keine Felder für Codes oder Passwörter: Die App
    fragt nie nach Zugangsdaten, angemeldet wird allein im Dashboard.

  Die Grundsätze teilt sie: ruhig, gut lesbar, du-Form, hell und dunkel
  (siehe unten).
- Sprache Deutsch, Schüler:innen werden geduzt.
- **Pflicht:** Die App funktioniert am Handy (ab 360 px Breite), am Tablet
  und am Rechner, mit Touch und mit Maus und Tastatur. Die Seite scrollt
  nie seitlich; breite Inhalte (Notenzeilen, Tabellen) scrollen in ihrem
  eigenen Bereich. Bedienelemente sind mit dem Finger gut zu treffen
  (mindestens 44 px). Nichts setzt Hover voraus.
- Hell und dunkel: Richte dich nach `LernApp.ready()` (`theme`). Das Skript
  setzt außerdem `data-theme` auf `<html>` und ändert es, während die App
  offen ist: wenn jemand im Info-Knopf hell oder dunkel wählt oder das
  Gerät umschaltet (manche tun das abends von selbst). Baue dafür keinen
  eigenen Schalter. Gestalte deshalb mit `:root[data-theme="dark"]` in CSS. Zeichnet
  die App selbst, etwa auf ein `canvas`, zeichnet sie dann neu:

  ```js
  new MutationObserver(neuZeichnen).observe(document.documentElement, { attributeFilter: ['data-theme'] });
  ```
- Ruhig: wenige Farben, große Schaltflächen, keine Animationen, die vom Üben
  ablenken. Schrift aus dem System (`system-ui`) oder als `woff2` im
  Repository.
- Ausreichender Kontrast und Bedienbarkeit per Tastatur.
- Soll die App vom Home-Bildschirm im Vollbild starten (Tablet), lege eine
  `manifest.webmanifest` mit relativer `start_url` und `scope` an und
  verlinke sie relativ, mit `crossorigin="use-credentials"` (jede Datei
  der App gibt es nur mit der Anmeldung):
  `<link rel="manifest" href="manifest.webmanifest" crossorigin="use-credentials">`.
  Service Worker sind dafür nicht nötig.
- Ein Link „Zum Dashboard“ (`https://<dashboard>/`) an gut sichtbarer
  Stelle.
- **Start ohne Flackern:** Die erste Ansicht steht sofort in ihrer
  endgültigen Größe da; nichts verschiebt sich, wenn die App fertig
  geladen hat. Kein Ladehinweis im Fluss der Seite, der danach
  verschwindet. `lernapp-1.js` im `<head>` hält den Inhalt verborgen, bis
  `LernApp.ready()` da ist, und zeigt bei einem langsamen Start oben einen
  schmalen Ladebalken über der Seite (nach spätestens acht Sekunden
  erscheint die Seite trotzdem); was die App direkt danach aufbaut,
  erscheint in einem Zug. Einen eigenen Ladehinweis für den Start braucht
  die App deshalb nicht. Große Dateien (Klänge, Bilder für spätere
  Übungen) lädt sie im Hintergrund oder erst, wenn sie gebraucht werden,
  nicht vor der ersten Ansicht. Wartet ein Teil auf seine Dateien, zeigt
  er das an seiner Stelle (etwa ein Knopf „Klänge laden …“, der erst
  danach bedienbar ist), mit dem Platz, den er danach braucht.

### Zurück-Geste und Zurück-Taste

Am Handy geht man mit einer Geste oder Taste zurück, am Rechner mit dem
Knopf des Browsers. Eine App aus einer einzigen Seite verschwindet dabei
ganz, wenn sie nichts dafür tut: Wer aus einer Übung nur zur Übersicht
wollte, landet wieder im Dashboard. **Pflicht**, sobald die App mehr als
eine Ansicht hat:

- **Eine Ebene je Schritt.** Zurück tut dasselbe wie der Zurück-Knopf der
  App: Aufgabe → Einheit → Übersicht. Was über der Ansicht liegt (Dialog,
  Menü, Vollbild, eigene Tastatur), ist auch eine Ebene und schließt sich
  zuerst.
- **Aus der ersten Ansicht geht es hinaus.** Halte niemanden fest: keine
  Einträge, die Zurück wirkungslos machen, keine Rückfrage beim Verlassen
  (`beforeunload`). Öffnet ein Link gleich eine Übung (`?start=…`), ist
  diese die erste Ansicht; der Zurück-Knopf der App führt dort zur
  Übersicht.
- **Nichts geht verloren.** Speichere laufend, nicht erst am Ende einer
  Übung. Wer zurückgeht und die Übung wieder öffnet, macht dort weiter, wo
  es sinnvoll ist.
- **Nur was eine Ebene ist, kommt in den Verlauf.** Die nächste Aufgabe
  derselben Übung, ein Reiter oder ein Filter ersetzt den Eintrag
  (`replaceState`) oder lässt ihn, wie er ist. Sonst braucht es nach
  zwanzig Aufgaben zwanzigmal Zurück.
- **Einen Eintrag erst anlegen, wenn jemand getippt oder geklickt hat.**
  Einträge, die eine Seite von selbst anlegt, überspringt Chrome beim
  Zurückgehen.
- **Der Rand gehört dem Gerät.** Die Geste beginnt am linken oder rechten
  Rand. Lass dort auf etwa 24 px nichts beginnen, was man zieht oder wischt
  (Regler, Zeichenfläche, Karten). Bereiche, die seitlich scrollen,
  bekommen `overscroll-behavior-x: contain`, damit Wischen am Ende des
  Bereichs nicht zurückführt.
- **Ein eigener Zurück-Knopf bleibt nötig.** Vom Home-Bildschirm im
  Vollbild gestartet, hat die App keinen Knopf des Browsers.

So geht es mit wenig Code. Jede Ansicht ist ein einfaches Objekt, und nur
`zeige()` zeichnet:

```js
const UEBERSICHT = { name: 'uebersicht' };

// eine Ebene tiefer: Einheit, Aufgabe, Dialog
function oeffne(ansicht) {
  history.pushState({ ansicht, tiefe: (history.state?.tiefe ?? 0) + 1 }, '');
  zeige(ansicht);
}

// dieselbe Ebene, anderer Inhalt: die nächste Aufgabe
function ersetze(ansicht) {
  history.replaceState({ ansicht, tiefe: history.state?.tiefe ?? 0 }, '');
  zeige(ansicht);
}

// der Zurück-Knopf der App, auch „Schließen“ in einem Dialog
function zurueck() {
  if (history.state?.tiefe > 0) history.back();
  else ersetze(UEBERSICHT);
}

// Geste, Taste oder Knopf des Browsers (und history.back() von oben)
window.addEventListener('popstate', (e) => zeige(e.state?.ansicht ?? UEBERSICHT));

LernApp.ready().then((info) => {
  // nach dem Neuladen wieder dieselbe Ansicht
  ersetze(history.state?.ansicht ?? (info.start ? { name: info.start } : UEBERSICHT));
});
```

`zeige()` zeichnet die Ansicht ganz neu und schließt, was nicht dazugehört,
etwa einen offenen Dialog. Die Adresse bleibt dabei gleich. Soll sie sich
ändern, nimm nur relative Pfade. Übernimmt ein Framework den Verlauf
(Router), gelten dieselben Regeln.

Die Fenster der Plattform (Info-Knopf und „Fehler melden“) schließt Zurück
von selbst, deine App merkt davon nichts. Solange eines offen ist, liegt
dafür ein eigener Eintrag im Verlauf, mit einer Kopie deines
`history.state` und dem Feld `lernapp_fenster`. Voraussetzung: `state` ist
ein einfaches Objekt (oder `null`), und `lernapp-1.js` steht vor deinem
eigenen Code.

### Die Schnittstelle

Binde in jede HTML-Seite der App dieses Skript im `<head>` ein, vor deinem
eigenen Code:

```html
<script src="_lernapp/lernapp-1.js"></script>
```

Der Pfad ist relativ zur HTML-Seite; liegt eine Seite in einem
Unterordner der App, entsprechend `../_lernapp/lernapp-1.js`. Auf dem
Server liefert die Plattform an dieser Stelle immer ihre aktuelle Fassung
aus. Für lokale Tests lade die Datei einmal von
`https://<dashboard>/lernapps/lernapp-1.js` herunter und lege sie unter
`_lernapp/` in den ausgelieferten Ordner.

`lernapp-1.js` und diese Vorgaben stehen unter freien Lizenzen (MIT und
CC BY). Die Datei darf in Apps unter jeder Lizenz mitgeliefert werden.

Das Skript stellt das Objekt `LernApp` bereit:

| Aufruf | Wozu | Stufe |
|---|---|---|
| `ready()` | anmelden und erfahren, wer da ist: Rolle, Vorname, Klassenstufe, Farben, Einstieg, Einstellungen, Zuweisung; immer zuerst | alle |
| `opened(start)` | die App ist selbst zu einem Einstieg gewechselt (für „Nutzung“) | alle |
| `choose({ tasks, count, text, details })` | sagen, welche Aufgaben eine Lehrkraft gerade ausgewählt hat; die Plattform zeigt die Leiste, mit der sie sie als Hausaufgabe übernimmt | alle |
| `feedback({ text, view, details })` | Fehler oder Idee an die Lehrkraft der App schicken; ohne `text` öffnet sich das Formular der Plattform | alle |
| `load()` | den Lernstand holen, `null`, wenn es keinen gibt | ab 1 |
| `save(stand)` | den Lernstand speichern | ab 1 |
| `reset()` | den Lernstand löschen | ab 1 |
| `merge(funktion)` | freiwillig: zwei Stände zusammenführen, wenn auf zwei Geräten geübt wurde | ab 1 |
| `report(werte)` | die Werte aus `teacher_view` für diese Woche melden | 2 |
| `result(ergebnis)` | das Ergebnis der Zuweisung melden (`erledigt` und die Werte aus `results`) | 2 |

- Alle Aufrufe geben Promises zurück und warten selbst auf `ready()`. Auf
  einer zu niedrigen Stufe, mit falschen Werten oder nicht deklarierten
  Schlüsseln werden sie mit einem `Error` abgelehnt, der sagt, was nicht
  stimmt.
- `LernApp.version` ist kein Aufruf, sondern die Version der Schnittstelle
  (die 1 in `lernapp-1.js`), nicht die der App. Die App braucht sie nicht.
- Anderes gibt es nicht. Namen und Adressen, die das Skript intern
  verwendet (etwa `/api/lernapp/v1/…` oder Einträge mit `lernapp:` im
  Speicher des Browsers), können sich jederzeit ändern: Nutze sie in der
  App nicht.

#### Wenn eine Datei nicht ankommt

Ist die Verbindung beim Laden kurz weg, fehlt leicht eine Skriptdatei, und
die Seite bliebe leer. Darum kümmert sich `lernapp-1.js`:

- Kommt ein `<script>` der Seite nicht an (auch ein Modul oder etwas, das es
  importiert), lädt die Seite einmal von selbst neu, sobald die Datei
  wieder erreichbar ist. Hilft das nicht, erscheint „Die App ist nicht ganz
  geladen“ mit einem Knopf „Neu laden“.
- Gibt es die Datei nicht (404), geht das als Programmfehler an die
  Lehrkraft, der Rest der App läuft weiter.
- Das gilt, bis die Seite fertig geladen ist. Lädt die App später etwas nach
  (`fetch`, `import()`, ein eingefügtes `<script>`), fängt sie Fehler selbst
  ab und bietet an, es noch einmal zu versuchen.

Fehlt `lernapp-1.js` selbst, kann es nicht helfen. Dafür genügt diese Fassung
der Zeile, mit deinem Text:

```html
<script src="_lernapp/lernapp-1.js" onerror="document.addEventListener('DOMContentLoaded', function () {
  document.body.innerHTML = '<p>Die App ist nicht ganz geladen, wahrscheinlich war die Verbindung kurz weg.</p>' +
    '<button onclick=&quot;location.reload()&quot;>Neu laden</button>'; })"></script>
```

#### Info-Knopf

Das Skript zeigt in jeder App einen kleinen Info-Knopf an: Stufe, Zweck,
die Version (den Namen des veröffentlichten Tags oder Branches), die
Einstellungen der Lehrkraft,
bei Stufe 2 die Zahlen und wer sie sieht, dass die App den Vornamen kennt
(wenn jemand angemeldet ist), „Stand herunterladen“, „Stand laden“ und
„Stand zurücksetzen“ (löscht nach einer Rückfrage dasselbe, was der
Download enthält, und lädt die Seite neu). Am Handy lässt sich das Fenster
auch nach unten wegwischen. Standardmäßig steht der Knopf unten rechts. Soll
er an einer anderen Stelle stehen, lege dort ein leeres Element an:

```html
<div data-lernapp-info></div>
```

Steht das Element in einer Kopfzeile mit eigener Ebene (`z-index`,
`isolation`, `transform`, `filter` oder `position: sticky`), kann der Inhalt
darunter über das offene Fenster ragen. Gib der Kopfzeile dann einen
höheren `z-index` als allem anderen auf der Seite, und prüfe es mit offenem
Fenster. `transform` und `filter` vermeide dort ganz: Das Fenster stünde
sonst nur in der Kopfzeile statt auf der ganzen Seite.

Der Knopf muss sichtbar bleiben. Verdecke oder verstecke ihn nicht.

#### `LernApp.ready()` (alle Stufen)

```js
const info = await LernApp.ready();
// info = { level: 2, role: 'student', first_name: 'Anna', grade: 7, course: null, theme: 'dark',
//          online: true, start: 'terzen', choose: null,
//          settings: { ziel: 15, woerter: [] },
//          assignment: { id: 'k3x9…', start: null, class_totals: null } }
```

- Auf der Plattform meldet das Skript die Person beim ersten Aufruf über
  das Dashboard an (alle Stufen; eine kurze Weiterleitung, meist
  unsichtbar) und kehrt zurück. Rufe `ready()` vor allem anderen auf.
- `level`: die Stufe der App.
- `role`: `'student'` oder `'teacher'`, auf jeder Stufe. `'guest'` ohne
  Dashboard (lokal, anderer Server) und wenn das Dashboard beim Start
  nicht erreichbar ist; die App läuft dann mit den `default`-Werten.
- `theme`: `'light'` oder `'dark'`: wie im Info-Knopf der App gewählt, sonst
  wie im Dashboard eingestellt, sonst wie im Gerät. Ändert es sich, während
  die App offen ist, ändert sich `data-theme` auf `<html>` (siehe
  „Gestaltung“).
- `online`: `false` beim lokalen Testen (siehe unten).
- `start`: die `id` eines Einstiegs aus `starts`, wenn die App über einen
  solchen Link geöffnet wurde (`https://<id>.<app-domain>/?start=terzen`),
  sonst `null`. Unbekannte Werte kommen als `null` an. Die Anmeldung über
  das Dashboard behält den Einstieg bei. Ohne Einstieg zeigt die App ihren
  normalen Anfang; mit Einstieg geht sie direkt zu dieser Übung, lässt aber
  den Wechsel zu anderen Übungen zu.
- `assignment`: nur Stufe 2 und nur für Schüler:innen, wenn die App im
  Dashboard über eine Zuweisung geöffnet wurde:
  `{ id: 'k3x9…', start: null, class_totals: null }`, sonst `null`. `id`
  kennzeichnet die Zuweisung; damit merkt sich die App im Stand, wie weit
  die Schüler:in mit dieser Aufgabe ist (lokal mit `?lernapp-debug` ist
  sie `'lokal'`). `start` ist für den Einstieg der Zuweisung vorgesehen
  und zurzeit immer `null`. `class_totals` sind die Summen der Klasse
  (siehe „Gemeinsames Ziel ohne Namen“). Die App meldet dann ihr Ergebnis
  mit `LernApp.result()`.
- `settings`: die Einstellungen der Lehrkraft aus `settings` in
  `lernapp.json`, sonst deren `default`-Werte (siehe unten).
- `first_name`: ab Stufe 1 der Vorname der angemeldeten Person, sonst
  `null` (Stufe 0, lokal). Nur zum Anzeigen, etwa zur Begrüßung oder in den
  eigenen Bestleistungen. Speichere ihn nicht, weder mit `save()` noch im
  Speicher des Browsers: Er kommt bei jedem Start neu. Ohne Vornamen
  sprich die Person mit „du“ an.
- `grade`: ab Stufe 1 und nur für Schüler:innen die Klassenstufe als Zahl
  (5 bis 13), sonst `null` (Lehrkräfte, Stufe 0, lokal, Testmodus). Öffne
  die App bei den Themen dieser Klassenstufe und lass die anderen
  zugeklappt, aber erreichbar. Mit `null` zeigt die App alles wie ohne.
- `course`: nur in 11 und 12: `'LK'` oder `'GK'`, je nachdem, wie jemand das
  Fach der App (`subject`) belegt, sonst `null`. Klapp für `'GK'` weg, was nur
  der LK braucht. Ist `subject` kein Schulfach, kommt `null`.
- `choose`: nur für Lehrkräfte, die aus dem Zuweisen kommen, um Aufgaben
  auszuwählen, sonst `null` (siehe „Hausaufgaben: Aufgaben auswählen“).
- Mehr erfährt die App nicht: keine Nachnamen, E-Mail-Adressen, Klassen
  (nur die Klassenstufe) oder Kennungen. Frage auch nicht danach, und lass keine Namen eingeben.

#### `LernApp.load()`, `LernApp.save(stand)`, `LernApp.reset()` und `LernApp.merge(funktion)` (ab Stufe 1)

```js
let stand = (await LernApp.load()) || { version: 1, intervalle: {} };
// … nach jeder Aufgabe:
stand.intervalle['quinte'] = { richtig: 12, falsch: 3 };
LernApp.save(stand);
```

- Ein JSON-Objekt je App und Schüler:in, höchstens 100 KB.
- `save()` darf oft aufgerufen werden. Das Skript fasst Aufrufe zusammen und
  speichert spätestens, wenn die Seite verlassen wird. Das Promise sagt,
  dass der Stand angenommen ist, nicht, dass er schon im Dashboard liegt.
- **`load()` kann scheitern**, wenn das Dashboard gerade nicht erreichbar
  ist: Dann wird das Promise abgelehnt. Das ist etwas anderes als `null`
  (es gibt noch keinen Stand). Fang den Fehler ab, sag es der Schüler:in,
  versuch es noch einmal und fang erst an, wenn `load()` gelungen ist.
- **Kein Stand überschreibt einen neueren.** `save()` schickt immer den
  ganzen Stand. Das Dashboard nimmt ihn nur an, wenn der gespeicherte noch
  der ist, den diese Seite geladen oder selbst gespeichert hat. Wurde
  inzwischen auf einem anderen Gerät oder in einem anderen Fenster geübt,
  oder hat die App den Stand nie geladen, bleibt der gespeicherte erhalten:
  Das Skript speichert und meldet auf dieser Seite nichts mehr, sagt es der
  Schüler:in und bietet „Neu laden“ an (und „Stand von hier
  herunterladen“). Dafür muss die App nichts tun. `save()` wird dabei nicht
  abgelehnt. Ohne Dashboard gibt es diese Prüfung nicht.
- **`merge()` (freiwillig):** Kann die App zwei Stände sinnvoll
  zusammenführen, etwa weil sie je Aufgabe ein Ergebnis führt, gib ihr
  dafür eine Funktion. Dann geht es ohne Neuladen weiter:

  ```js
  LernApp.merge((meiner, gespeicherter) => {
    stand = zusammen(meiner, gespeicherter); // die App macht selbst damit weiter
    return stand;                            // das Dashboard speichert ihn
  });
  ```

  Ruf es einmal beim Start auf. Die Funktion gibt den gemeinsamen Stand
  sofort zurück (kein Promise), und die App arbeitet mit ihm weiter, sonst
  fehlt beim nächsten `save()` wieder etwas. Zähle nichts doppelt: Beide
  Stände haben einen gemeinsamen Anfang, nimm also je Aufgabe den
  neueren oder größeren Wert, statt zu addieren. Ist der gespeicherte Stand
  gelöscht oder hat er eine höhere `version`, ruft das Skript sie nicht
  auf, dann lädt die Schüler:in neu.
- **So probierst du es aus:** Die Lehrkraft öffnet die App mit „Testen“ in
  zwei Fenstern (siehe „Im Dashboard testen“), übt im ersten und dann im
  zweiten. Im zweiten erscheint „Es gibt einen neueren Stand“, oder
  `merge()` führt beide zusammen. Lokal geht das nicht; die Funktion für
  `merge()` selbst prüfst du mit `node --test`.
- Speichere den Lernstand und kein Protokoll einzelner Versuche mit
  Zeitpunkten. Freitexte der Schüler:in (Entwürfe, Notizen) dürfen in den
  Stand, denn ihn sieht nur sie selbst; in `report()` und `result()` nie. Erlaubt sind Tage, die die
  App zum Planen braucht, etwa wann eine Vokabel wieder dran ist
  (Wiederholung in Abständen), als Datum ohne Uhrzeit.
- **Pflicht: alte Stände.** Lege eine `version` im Objekt an. Jede neue
  Version der App lädt die Stände aller früheren Versionen und wandelt sie
  um; ein Update darf keinen Lernstand verlieren, denn neue Versionen gehen
  ohne Durchsicht der Administration live. Lege für jede `version` des
  Stands einen Beispielstand unter `lernapp-tests/staende/` ab (`v1.json`,
  `v2.json`, …) und lösche alte nie:

  ```json
  { "stand": { "version": 1, "intervalle": { "quinte": { "richtig": 12, "falsch": 3 } } } }
  ```

  Dasselbe gilt auf Stufe 0 für alles, was die App im Browser speichert:
  `{ "localStorage": { "<schlüssel>": "<wert>" } }` (beides darf in einer
  Datei stehen).
- `LernApp.reset()` löscht den Stand (zum Beispiel für „Von vorn
  beginnen“).
- Lehrkräfte haben beim Ausprobieren einen eigenen Stand, wie
  Schüler:innen.

#### Einstellungen der Lehrkraft (`settings`, alle Stufen)

Soll eine Lehrkraft die App beim Zuweisen anpassen können (Tagesziel,
Stufe, eigene Wörter oder Aufgaben), beschreibe die Einstellungen in
`lernapp.json`. Das Dashboard zeigt daraus das Formular, prüft die
Eingaben und gibt sie über `ready()` an die App:

```json
"settings": [
  { "key": "ziel", "label": "Minuten am Tag", "type": "number", "min": 5, "max": 60, "default": 15 },
  { "key": "subtraktion", "label": "Schriftliche Subtraktion", "type": "choice", "default": "uebertrag",
    "description": "So subtrahieren deine Schüler:innen schriftlich.",
    "options": [
      { "value": "uebertrag", "label": "Mit Übertrag",
        "description": "Der Übertrag steht klein in der nächsten Spalte.",
        "example": "einstellungen/subtraktion-uebertrag.png" },
      { "value": "entbuendeln", "label": "Mit Entbündeln",
        "description": "Ziffern werden gestrichen, die neuen Werte stehen klein darüber.",
        "example": "einstellungen/subtraktion-entbuendeln.png" } ] },
  { "key": "woerter", "label": "Eigene Wörter (eins je Zeile)", "type": "lines", "max_items": 200, "max_length": 60 }
]
```

- Typen:
  - `number`: eine Zahl, auf Wunsch mit `min` und `max`. Auch Kommazahlen
    sind möglich; braucht die App ganze Zahlen, rundet sie selbst.
  - `choice`: eine von mehreren Möglichkeiten (`options`, höchstens 20).
  - `text`: eine Zeile, `max_length` (ohne Angabe 200).
  - `lines`: eine Liste, `max_items` (ohne Angabe 200) und `max_length` je
    Eintrag (ohne Angabe 200).
  - `tasks`: Aufgaben oder Themen der App, die die Lehrkraft auswählt (siehe
    „Hausaufgaben: Aufgaben auswählen“).
- Höchstens 20 Einstellungen; was eine Lehrkraft einträgt, zusammen
  höchstens 20 KB.
- Ein leeres Feld bedeutet den `default`-Wert. Fehlt `default`, ist es bei
  `number` `null`, bei `text` ein leerer Text, bei `lines` und `tasks` eine leere Liste
  und bei `choice` die erste Möglichkeit.
- `description` (freiwillig, bei jeder Einstellung und bei jeder Wahl von
  `choice`): ein, zwei Sätze, höchstens 300 Zeichen, eine Zeile. Sag
  genau, was sich in der App ändert, in den Wörtern des Fachs.
- `example` (freiwillig, bei jeder Wahl von `choice`): ein Bild, das zeigt,
  wie die App es mit dieser Wahl macht, am besten dieselbe Aufgabe für
  jede Wahl, gleich groß. PNG, JPG, WebP oder SVG im ausgelieferten
  Ordner, der Pfad relativ zu ihm, höchstens 200 KB. Das Dashboard zeigt
  es neben der Wahl, höchstens 320 Pixel breit; nimm doppelte Auflösung
  und einen hellen Hintergrund (es steht auch im dunklen Modus so da).
  Erzeuge die Bilder mit einem Skript aus der App selbst, damit sie zu ihr
  passen.
- Die Prüfung einer Version meldet Einstellungen, die das Dashboard nicht
  versteht, und fehlende oder zu große Bilder als Fehler.
- Die App muss mit den `default`-Werten allein funktionieren (ohne
  Zuweisung, ohne Dashboard). Prüfe jede Einstellung trotzdem selbst.
- `"scope": "teacher"` (freiwillig, bei jeder Einstellung): Die
  Lehrkraft wählt sie einmal für alle ihre Zuweisungen der App, nicht je
  Zuweisung (unter „Alle Apps“ → „Deine Einstellungen“). Nimm das für
  das, was eine Lehrkraft immer gleich macht, etwa ein Rechenverfahren
  oder eine Schreibweise; was zu einer Aufgabe gehört (Anzahl, Themen,
  Tipps), bleibt je Zuweisung. Andere Werte als `"teacher"` meldet die
  Prüfung als Fehler. Eine Einstellung für `rows_setting` muss je
  Zuweisung gelten.
- Wird eine App der Stufe 2 über eine Zuweisung geöffnet, gelten deren
  Einstellungen. Wird sie direkt geöffnet, und immer auf Stufe 0 und 1,
  gelten die der neuesten Zuweisung für diese Schüler:in, sonst die
  `default`-Werte. Einstellungen
  mit `"scope": "teacher"` kommen von der Lehrkraft dieser Zuweisung
  (hat sie nichts gewählt: was die Zuweisung noch enthält, sonst der
  `default`-Wert). Lehrkräfte bekommen die `default`-Werte, bei
  `"scope": "teacher"` ihre eigene Wahl; der Testmodus bekommt die
  `default`-Werte.
- Ändert eine neue Version die Einstellungen, bekommt die App für jede
  Einstellung den gespeicherten Wert, wenn er noch passt, sonst den
  `default`-Wert; Schlüssel, die es nicht mehr gibt, fallen weg.
- Einstellungen sind Material, keine Schülerdaten. Die Schüler:innen sehen
  sie im Info-Knopf.
- **Schüleransicht:** Lehrkräfte öffnen die App aus einer Zuweisung auch so,
  wie ihre Schüler:innen sie bekommen: `role` ist `'student'`, `settings`
  und `assignment` sind die der Zuweisung, `first_name` und `class_totals`
  sind `null`. `load()` liefert am Anfang `null`; `save()` behält den Stand
  nur in diesem Tab, `report()`, `result()` und `opened()` senden nichts.
  Auch `localStorage` ist dort leer und gilt nur für diesen Tab, `IndexedDB`
  nicht. Das alles macht `lernapp-1.js`, an der App ändert sich nichts.
  Begrüßt sie mit Vornamen, muss es auch ohne gehen.
- **Zuweisen mit anderen Einstellungen aus der App:** Für Aufgaben nimm
  `LernApp.choose()` (nächster Abschnitt). Soll die App andere Einstellungen
  mitgeben, öffne
  `https://<dashboard>/lernapps?zuweisen=<id>&einstellungen=<JSON>`, das
  JSON-Objekt URL-kodiert (`encodeURIComponent`). Das Dashboard trägt die
  Einstellungen ein, wen, das Datum und die Notiz wählt die Lehrkraft dort
  wie immer, gespeichert wird erst mit ihrem Klick. Schlüssel, die deine
  App nicht unter `settings` angibt oder die `"scope": "teacher"` haben,
  fallen weg, Werte prüft der Server wie sonst. Öffne den Link auf einen
  Klick hin, mit `target="_top"` oder in einem neuen Tab (nicht im Rahmen
  der App), halte ihn unter 6 KB, und zeige den Knopf nur Lehrkräften
  (`role` aus `ready()` ist `'teacher'`).

#### Hausaufgaben: Aufgaben auswählen (`tasks` und `LernApp.choose()`, alle Stufen)

Lehrkräfte stellen mit jeder App auf dieselbe Weise Hausaufgaben: im
Kursbuch, für den ganzen Kurs oder für einzelne, die mehr üben sollen. Das
Datum, für wen, die Notiz, „erledigt“ und der Platz im Stundenplan sind
Sache des Dashboards; an der App ändert sich dafür nichts. Jede App kann
schon ohne weiteres Zutun als Hausaufgabe gestellt werden, mit einer Notiz
(„Übe die Terzen“). Damit Lehrkräfte einzelne Aufgaben auswählen können,
braucht die App zwei Dinge:

1. eine Liste ihrer Aufgaben, als Einstellung vom Typ `tasks`,
2. sie zeigt den Schüler:innen, was in `info.settings` steht.

```json
"settings": [
  { "key": "anzahl", "label": "So viele Aufgaben lösen", "type": "number", "min": 1, "max": 50, "default": 5 },
  { "key": "aufgaben", "label": "Übungen", "type": "tasks", "from": "aufgaben.json", "count_setting": "anzahl" }
]
```

`aufgaben.json` im ausgelieferten Ordner:

```json
[ { "key": "terzen", "label": "Terzen hören", "group": "Intervalle", "tasks": 10, "minutes": 5, "grades": [5, 6] },
  { "key": "terzen/gross", "label": "Große Terz", "group": "Intervalle", "tasks": 5, "minutes": 3, "in": ["terzen"] },
  { "key": "modulation", "label": "Modulationen", "group": "Harmonielehre", "minutes": 15, "grades": [11, 12], "course": "LK" } ]
```

```js
const info = await LernApp.ready();
const aufgaben = info.settings.aufgaben || [];   // ['terzen/gross']
if (aufgaben.length) zeigeHausaufgabe(aufgaben, info.settings.anzahl); else zeigeStart();
```

- Je Zeile sind nur `key` und `label` Pflicht. `group`, `tasks`, `minutes`
  und `in` bedeuten dasselbe wie unter „Zeilen je Zuweisung“, auch die
  Grenzen sind dieselben. `grades` (freiwillig): für welche Klassenstufen,
  eine Liste ganzer Zahlen von 5 bis 13. `course` (freiwillig): `"LK"`
  oder `"GK"`, wenn es nur für diesen Kurs gedacht ist.
- Kleine Apps schreiben die Liste statt in eine Datei direkt in die
  Einstellung: `"list": [ … ]` statt `"from"`.
- `count_setting` (freiwillig): der `key` einer Einstellung vom Typ `number`,
  die sagt, wie viele der ausgewählten Aufgaben jede:r löst. Das Zuweisen
  zeigt dann die Zeit dafür.
- Das Dashboard zeigt daraus eine einfache Liste zum Abhaken, zuerst das,
  was zur Klassenstufe des Kurses passt. Sie ist für kleine Apps gedacht, bis
  etwa 30 Übungen; suchen und ansehen lässt sich dort nichts. Hat die App
  mehr, baut sie eine eigene Seite zum Auswählen (siehe unten). Höchstens
  100 Einträge je Zuweisung (`max_items`).
- Ausgewählt werden die Schlüssel. Ändere einen `key` nie, sonst zeigen
  gestellte Hausaufgaben ins Leere. Kennt die App einen Schlüssel nicht
  (mehr), lässt sie ihn weg.
- Zeig beim Öffnen gleich die Hausaufgabe, und lass daneben freies Üben zu.
  Eine leere Liste heißt: nichts ausgewählt, die App zeigt ihren normalen
  Anfang.
- Stufe 2: Ist die Hausaufgabe fertig, melde `result({ erledigt: true, … })`.
  Sie gilt dann bei der Schüler:in als erledigt, ohne dass sie etwas
  abhakt. Ein Raster mit `"rows_setting": "aufgaben"` zeigt der Lehrkraft,
  wer was geschafft hat; `"rows_from"` darf dieselbe Datei sein. Hebt das
  Raster mit `"mark": "attention"` hervor, was schwerfällt, sind diese
  Zeilen bei „Extra-Aufgaben“ schon ausgewählt.

**Eigene Seite zum Auswählen.** Hat die App mehr als etwa 30 Aufgaben oder
sollen Lehrkräfte sie beim Auswählen ansehen und suchen können, baut die App
dafür eine Seite und schreibt
`"choose": true` in die Einstellung. Das Dashboard zeigt dann statt seiner
Liste „In … auswählen“ und öffnet die App in einem neuen Tab:

```js
const info = await LernApp.ready();
if (info.choose) {
    // { tasks: ['terzen'], count: 5, grades: [6], course: null,
    //   given: [ { key: 'terzen/klein', date: '2027-01-14' } ] }
    zeigeAuswahl(info.choose);
}
// jedes Mal, wenn sich die Auswahl ändert
LernApp.choose({ tasks: ['terzen/gross', 'terzen/klein'], count: 5 });
```

- `info.choose.tasks` ist, was schon ausgewählt ist, `count` der Wert aus
  `count_setting` (oder `null`), `grades` und `course` beschreiben den Kurs.
  Geh damit sofort auf die Seite zum Auswählen, mit diesen Aufgaben
  angekreuzt und bei dieser Klassenstufe.
- `info.choose.given` ist, was der Kurs (oder die einzelnen Schüler:innen)
  schon aufbekommen hat, mit dem letzten Datum. Markiere es an der Aufgabe,
  etwa „schon aufgegeben zum 14.1.“, und an Themen, von denen Teile dabei
  waren; auswählen lässt es sich trotzdem. Die Liste kann leer sein.
- **Der Weg zurück ist Sache der Plattform:** Kommt die Lehrkraft aus dem
  Dashboard, steht unten in der App von Anfang an eine Leiste, auf jeder
  Ansicht: für wen sie auswählt, wie viel ausgewählt ist, „Übernehmen“ und
  „Abbrechen“. Sie sieht in jeder App gleich aus. Baue keinen eigenen Knopf
  dafür und blende einen vorhandenen aus.
- Ruf `LernApp.choose({ tasks, count, text, details })` bei jeder Änderung
  der Auswahl auf, auch wenn sie leer wird. Es verlässt die Seite nicht.
  `count` ist freiwillig, `text` und `details` auch: eine Zeile statt
  „3 ausgewählt“, etwa „12 Aufgaben“, und darunter klein, was hilft, etwa
  „aus 2 Einheiten, zusammen etwa 40 Minuten“.
- Lehrkräfte dürfen die Seite auch ohne `info.choose` öffnen. Sobald etwas
  ausgewählt ist, steht in der Leiste „Als Hausaufgabe stellen“. Ruf
  `LernApp.choose(null)` auf, wenn sie die Seite verlassen, dann
  verschwindet sie. Zeig den Weg zu der Seite nur, wenn `role` `'teacher'`
  ist.
- Kommt die Lehrkraft aus dem Dashboard, bleibt die Leiste auf jeder Ansicht.
  Zeigst du eine einzelne Aufgabe, ruf auch hier `LernApp.choose(null)` auf:
  Die Leiste wird zu einer Zeile, die Auswahl bleibt. Beim nächsten
  `LernApp.choose({ … })` ist sie wieder ganz da.
- Die Leiste liegt fest am unteren Rand; am Ende der Seite lässt das Skript
  Platz dafür. Klebt in deiner App selbst etwas unten, setz es mit
  `bottom: var(--lernapp-leiste, 0px)` darüber. Füllt die App das ganze
  Fenster, zieh die Höhe ab: `calc(100dvh - var(--lernapp-leiste, 0px))`.
- `from` oder `list` braucht es trotzdem: Daraus kommen die Namen, die Zeit und
  die Prüfung.
- Lokal probierst du die Seite, indem du die App mit `#lernapp_auswahl` am
  Ende der Adresse öffnest; „Übernehmen“ schreibt dann in die Konsole.

**Eine vorhandene App nachrüsten:** `_lernapp/lernapp-1.js` neu
herunterladen, `aufgaben.json` mit allen Übungen anlegen (am besten mit
einem Skript aus den Daten der App), die Einstellung in `lernapp.json`
eintragen, beim Start `info.settings` auswerten, einen Test dafür
schreiben. Die Stufe der App ändert sich dadurch nicht. Gibt es schon eine
Einstellung vom Typ `lines` mit Schlüsseln, ändere nur ihren Typ und lass
`key` gleich: Bisherige Zuweisungen gelten weiter.

#### Was die Lehrkraft sieht (Stufe 2)

Die App fasst zusammen, das Dashboard zeigt an:

1. Die App rechnet im Browser der Schüler:in aus deren eigenem Stand die
   deklarierten Werte aus und meldet sie: `report()` je Woche, `result()`
   je Zuweisung.
2. Das Dashboard baut daraus die Übersicht für die Lehrkraft, mit Namen,
   und rechnet Summen für den Kurs aus (keine Mittelwerte: Die Übersicht
   ist zum Üben da, nicht für Noten).
3. Die Schüler:in sieht ihre eigene Zeile genauso.

Die App bekommt dafür nie die Daten anderer Schüler:innen und nie Namen.
Eine eigene Lehrkräfte-Ansicht in der App mit den Daten aller gibt es
nicht; was die Lehrkraft sieht, steht vollständig in `lernapp.json`.

Ein Wert ist eine **Zahl** (ohne `type`), ein **Raster** oder eine
**Tabelle**. Oben in der Übersicht steht, was die ganze Klasse betrifft,
darunter jede Schüler:in mit ihren Werten.

**Raster** (`"type": "grid"`): je Zeile einer von mehreren Werten, etwa wie
sicher jemand welche Intervalle kann. Das Dashboard zeigt es je Schüler:in
farbig und zählt für die Klasse, wie viele Schüler:innen je Zeile welchen
Wert haben:

```json
{ "key": "intervalle", "label": "Intervalle", "type": "grid",
  "rows": [ { "key": "terz", "label": "Terzen" }, { "key": "quinte", "label": "Quinten" } ],
  "values": [ { "key": "neu", "label": "neu" },
              { "key": "schwierig", "label": "noch schwierig", "mark": "attention" },
              { "key": "unsicher", "label": "unsicher" }, { "key": "sicher", "label": "sicher" } ] }
```

```js
LernApp.report({ minuten: 23, intervalle: { terz: 'sicher', quinte: 'schwierig' } });
```

- Nenne die Werte vom niedrigsten zum höchsten: Der erste erscheint nur
  umrandet, der letzte kräftig gefüllt, die dazwischen hell gefüllt.
- `"mark": "attention"` (freiwillig, an einem Wert) hebt ihn mit einem
  Symbol hervor: für das, was die Lehrkraft aufgreifen soll. Bei mehr als
  10 Zeilen stehen in der Klasse die Zeilen oben, in denen er am häufigsten
  vorkommt, und ein Klick auf die Anzahl zeigt, bei wem.
- Zeilen, die die App nicht meldet, erscheinen als „keine Angabe“.
- Bei mehr als 12 Zeilen ist das Raster je Schüler:in eingeklappt: die
  hervorgehobenen Zeilen und je Wert, wie viele Zeilen ihn haben, alle
  Zeilen auf einen Klick.

**Tabelle** (`"type": "table"`): je Zeile und Spalte eine Anzahl, etwa wie
oft welcher Fehler bei welchem Thema vorkam:

```json
{ "key": "fehler", "label": "Daran üben wir noch", "type": "table",
  "rows": [ { "key": "gleichungen", "label": "Gleichungen lösen" }, { "key": "terme", "label": "Terme umformen" } ],
  "columns": [ { "key": "vorzeichen", "label": "Vorzeichen" }, { "key": "klammern", "label": "Klammern" } ] }
```

```js
LernApp.report({ fehler: { gleichungen: { vorzeichen: 3, klammern: 1 } } });
```

- In den Feldern stehen ganze Zahlen ab 0. Was 0 ist oder fehlt, zeigt das
  Dashboard nicht; lass es einfach weg.
- Für die Klasse zählt das Dashboard nicht die Fehler, sondern die
  Schüler:innen: „9 von 24“ heißt, dass es bei 9 von 24 Schüler:innen, die
  etwas gemeldet haben, vorkam. Das Häufigste steht oben, ein Klick zeigt,
  bei wem.
- Je Schüler:in stehen Zeile, Spalte und Anzahl, zum Beispiel
  „Gleichungen lösen: Vorzeichen 3, Klammern 1“.
- Zähle, was beim Üben hilft, und fasse zusammen (Art des Fehlers, nicht
  die Antwort). Zähle nur, was noch nicht klappt: Hat jemand etwas
  inzwischen verstanden, nimm es wieder heraus.

**Zeilen aus einer Datei:** Hat ein Raster oder eine Tabelle viele Zeilen,
nenne statt `rows` eine Datei im ausgelieferten Ordner: `"rows_from":
"themen.json"`, eine Liste von `{ key, label }` (Regeln siehe „Zeilen je
Zuweisung“). Ohne `rows_setting` zählt jede Zeile der Datei; das Dashboard
zeigt die Zeilen, zu denen jemand etwas gemeldet hat. Das geht in
`teacher_view` und in `results`.

**Wie viel?** Wie viele Werte, Zeilen und Spalten es sind, ist nicht
begrenzt; eine Meldung darf 100 KB groß sein. Die Freigabe prüft, ob alles
zum Fördern gebraucht wird.

#### `LernApp.report(werte)` (nur Stufe 2)

Lehrkräfte, die einer Schüler:in die App zugewiesen haben, sehen je
Woche nur die Werte, die in `lernapp.json` unter `teacher_view` stehen:

```json
"teacher_view": [
  { "key": "minuten", "label": "Übungszeit (Minuten)" },
  { "key": "stufe", "label": "Erreichte Stufe" }
]
```

```js
LernApp.report({ minuten: 23, stufe: 4 });
```

- Nur Zahlen, Raster und Tabellen (siehe oben), nur deklarierte Schlüssel.
  Passt etwas nicht zu `lernapp.json`, lehnt `lernapp-1.js` den Aufruf
  ab, damit es beim Entwickeln auffällt.
- Es gilt der zuletzt gemeldete Wert der laufenden Woche. Melde also
  Wochensummen oder den aktuellen Stand, keine einzelnen Ereignisse.
- Wähle Werte, die beim Fördern helfen (Übungszeit, was klappt, was noch
  schwierig ist), keine, die wie eine Note wirken (Fehlerquote, Punktzahl).
- `report()` geht auch ohne Zuweisung; eine Lehrkraft sieht die Werte erst,
  wenn sie der Schüler:in die App zugewiesen hat, ab dieser Woche.
- Gesendet wird nur für Schüler:innen, nicht, wenn eine Lehrkraft die App
  ausprobiert. Jede Meldung ersetzt die vorige ganz: Melde immer alle
  Werte, nicht nur die geänderten (zusammen höchstens 100 KB).
- Gesendet wird zwei Sekunden nach dem Aufruf, mehrere Meldungen in dieser
  Zeit nur einmal (die letzte). Ist das Netz weg, versucht es das Skript
  wieder, solange die App offen ist.
- Das Dashboard prüft jede Meldung noch einmal. Was es nicht kennt, etwa
  eine Zeile, die nicht zur Zuweisung gehört, lässt es weg, der Rest
  zählt; du bekommst dazu eine Meldung wie bei einem Programmfehler.
- Das Promise sagt nur, dass die Werte zu `lernapp.json` passen, nicht, ob
  sie im Dashboard angekommen sind. Das alles gilt auch für `result()`.

#### `LernApp.result(ergebnis)` (nur Stufe 2)

Wurde die App über eine Zuweisung geöffnet (`assignment` aus
`ready()`), meldet sie dazu ein Ergebnis. Die Lehrkraft dieser
Zuweisung sieht je Schüler:in: nicht begonnen, begonnen oder erledigt,
und die Werte, die in `lernapp.json` unter `results` stehen:

```json
"results": [
  { "key": "geloest", "label": "Gelöste Aufgaben" },
  { "key": "von", "label": "Aufgaben insgesamt" }
]
```

```js
LernApp.result({ erledigt: false, geloest: 3, von: 10 });
// … später
LernApp.result({ erledigt: true, geloest: 10, von: 10 });
```

- `erledigt` (`true`/`false`) und nur deklarierte Zahlen, Raster oder
  Tabellen.
- Nur, wenn `assignment` aus `ready()` nicht `null` ist; sonst wird der
  Aufruf abgelehnt.
- Es gilt die letzte Meldung, sie ersetzt die vorige ganz: Melde immer
  alle Werte. Ohne Meldung steht dort „nicht begonnen“, nach der ersten
  „begonnen“.
- Die App legt selbst fest, wann eine Aufgabe erledigt ist, und sagt es
  der Schüler:in in der App.
- Keine Zeitpunkte, keine einzelnen Antworten.

#### Zeilen je Zuweisung (nur in `results`)

Soll ein Raster oder eine Tabelle genau das zeigen, was die Lehrkraft
zuweist (etwa bestimmte Aufgaben oder Themen), wählt sie die Zeilen beim
Zuweisen aus: in einer Einstellung vom Typ `tasks` (oder `lines`). Das Raster nennt statt
`rows` diese Einstellung und eine Datei mit allen Zeilen:

```json
"settings": [ { "key": "aufgaben", "label": "Nur diese Aufgaben", "type": "tasks", "from": "raster.json" } ],
"results": [
  { "key": "aufgaben", "label": "Aufgaben", "type": "grid",
    "rows_from": "raster.json", "rows_setting": "aufgaben",
    "values": [ { "key": "offen", "label": "noch offen" }, { "key": "geloest", "label": "gelöst" } ] }
]
```

```json
[ { "key": "10-01-trigonometrie/TR-03", "label": "TR-03: Sinus im rechtwinkligen Dreieck" },
  { "key": "10-01-trigonometrie/TR-05", "label": "TR-05: Kosinus" } ]
```

```js
LernApp.result({ erledigt: false, aufgaben: { '10-01-trigonometrie/TR-03': 'geloest' } });
```

- Die Zeilen einer Zuweisung sind die Einträge der Einstellung, die es in
  der Datei gibt, in der Reihenfolge der Einstellung. Hat die Lehrkraft
  nichts eingetragen, hat das Raster keine Zeilen: Das Dashboard zeigt es
  nicht.
- Die App meldet nur die Schlüssel; die Namen der Zeilen kommen allein
  aus der Datei. Das Dashboard prüft jede Meldung gegen die Zeilen der
  Zuweisung.
- Melde nur Zeilen dieser Zuweisung, also nur Einträge der Einstellung,
  die auch in der Datei stehen. Andere lässt das Dashboard weg, der Rest
  der Meldung zählt.
- Die Datei liegt im ausgelieferten Ordner (`rows_from`, relativ zu ihm),
  ist eine Liste von `{ key, label }`, höchstens 10 000 Zeilen und 2 MB.
  Ein `key` hat bis zu 100 Zeichen aus A–Z, a–z, 0–9 und `_ . / : -`,
  ein `label` ist eine Zeile, höchstens 100 Zeichen. Erzeuge sie mit
  einem Skript aus denselben Daten wie die App.
- **Auswahl mit Zeit beim Zuweisen** (freiwillig): Jede Zeile der Datei
  kann zusätzlich `group` (eine Überschrift, etwa die Einheit, eine
  Zeile, höchstens 100 Zeichen), `tasks` (wie viele Aufgaben die Zeile
  umfasst, ganze Zahl ab 1, ohne Angabe 1) und `minutes` (geschätzte
  Minuten für diese Aufgaben zusammen, Zahl ab 0 oder `null`) haben.
  Das Zuweisen zeigt dann, wie viele Aufgaben je Gruppe ausgewählt sind
  und wie lange alle zusammen etwa dauern. Zeilen ohne `minutes` zählen mit dem
  Schnitt je Aufgabe der anderen; ohne jede Angabe zeigt es keine Zeit. Gerundet wird grob (ab 10 Minuten auf 5, ab zwei
  Stunden auf halbe Stunden).
- `in` (freiwillig): die Liste der Zeilen, in denen diese Zeile steckt,
  etwa bei einer Aufgabe ihre Einheit und ihre Themen (höchstens 50,
  jede muss es in der Datei geben, nicht die Zeile selbst). Ist eine
  davon mitgewählt, zählt die Zeile in der Auswahl nicht noch einmal; im
  Raster bleibt sie eine eigene Zeile. Nenne alle umfassenden Zeilen
  direkt, das Dashboard folgt `in` nicht weiter. Teilen sich Themen
  Aufgaben, gib jeder Aufgabe eine eigene Zeile, mit allen ihren Themen in
  `in`: Hat ein Thema so viele Aufgabenzeilen, wie seine `tasks` sagen,
  zählt das Dashboard diese, jede nur einmal. Sonst zählt es gemeinsame
  Aufgaben doppelt.
- `count_setting` (freiwillig, am Raster oder an der Tabelle): der `key` einer Einstellung
  vom Typ `number`, je Zuweisung, die sagt, wie viele Aufgaben jede
  Schüler:in löst. Dann steht beim Zuweisen unter diesem Feld statt der Zeit
  für alle Aufgaben die je Schüler:in, etwa „Jede:r löst 3 von 11
  Aufgaben, das dauert etwa 35 Minuten.“: Minuten je Aufgabe mal diese Zahl (höchstens alle
  Aufgaben der Auswahl).

```json
[ { "key": "10-01-trigonometrie", "label": "Trigonometrie: alles", "group": "Trigonometrie", "tasks": 24, "minutes": 95.5 },
  { "key": "10-01-trigonometrie/TR-03", "label": "TR-03: Sinus", "group": "Trigonometrie", "tasks": 3, "minutes": 10,
    "in": [ "10-01-trigonometrie" ] } ]
```

- Jede Änderung an dieser Datei braucht eine neue Freigabe, wie jede
  Änderung an `teacher_view` und `results` (siehe „Wann eine Version eine neue Freigabe
  braucht“).
- Im Testmodus zählt jede Zeile der Datei; gezeigt werden die, zu denen
  es Testdaten gibt.

#### Gemeinsames Ziel ohne Namen (nur Stufe 2)

Ein Wert aus `teacher_view` oder `results`, der mit `"class_total": true`
deklariert ist, zählt das Dashboard über alle Schüler:innen der
Zuweisung zusammen. Die App bekommt nur die Summe, nie einzelne Werte
oder Namen:

```json
"results": [ { "key": "geloest", "label": "Gelöste Aufgaben", "class_total": true } ]
```

```js
const info = await LernApp.ready();
// info.assignment = { id: 'k3x9…', start: null, class_totals: { geloest: 512 } }
```

- `class_totals` gibt es nur, wenn die App über eine Zuweisung
  geöffnet wurde, und erst ab fünf Schüler:innen in der Zuweisung
  (sonst `null`), damit niemand auf einzelne schließen kann.
- `class_total` gibt es nur für Zahlen. Ein Wert aus
  `teacher_view` ist die Summe der laufenden Woche, einer aus `results` die
  der ganzen Zuweisung. Nimm verschiedene `key`, wenn du beides brauchst.
- Die Summe stammt vom Start der App und ändert sich danach nicht von
  selbst. Im Testmodus zählen nur die eigenen Testdaten, ohne die Grenze
  von fünf; lokal ist `class_totals` `null`.
- Zeige die Summe als gemeinsames Ziel, nie als Vergleich zwischen
  Schüler:innen.

#### `LernApp.opened(start)`: in der App zu einem Einstieg gewechselt (alle Stufen)

Wie oft jeder Einstieg aus `starts` genutzt wird, sieht die Lehrkraft
unter „Nutzung“. Ein Link mit `?start=…` zählt von selbst. Wechselt die
Schüler:in in der App selbst zu einer Übung, die ein Einstieg ist (über ein
Menü oder „Weiter“), sag es dem Dashboard:

```js
LernApp.opened('terzen');
```

Nur `id`s aus `starts`; andere lehnt der Aufruf ab. Jeder Einstieg zählt
je Seitenaufruf einmal, und lokal oder für Lehrkräfte schickt der Aufruf
nichts. Ohne `opened()` zählen nur Links mit Einstieg.

#### `LernApp.feedback()`: Fehler und Ideen melden (alle Stufen)

Über die Plattform schicken Schüler:innen und Lehrkräfte der Lehrkraft,
die die App angemeldet hat, einen Fehler oder eine Idee. Die Meldungen
sammelt das Dashboard bei der App unter „Lern-Apps“ → „Meine Apps“. Die
App braucht dafür keinen eigenen Server und schickt nichts anderswohin.

Ein eigenes Formular, etwa ein Knopf „Fehler melden“ mit einem Dialog in
der Gestaltung der App, schickt den Text selbst:

```js
await LernApp.feedback({ text: 'Bei Terzen kommt kein Ton.', view: 'Intervalle hören, Runde 3', details: true });
```

- `text`: was passiert ist, höchstens 2000 Zeichen. Das Formular zeigt
  vor dem Senden, was gesendet wird.
- `view`: freiwillig, wo in der App die Person gerade ist (höchstens 200
  Zeichen), ohne Namen und ohne Antworten.
- `details: true`: Die Plattform hängt technische Angaben an: Version,
  Seite, Browser, Fenstergröße und die letzten Fehlermeldungen der Seite.
  Das Formular nennt sie, am besten mit einem Kästchen, das die Person
  abwählen kann.
- Das Promise ist erfüllt, sobald die Meldung angekommen ist (mit `true`;
  mit `false`, wenn die Person das Formular der Plattform ohne Senden
  schließt). Sonst wird
  es mit einem `Error` abgelehnt, dessen Text die App der Person zeigen
  kann (etwa nach zehn Meldungen am Tag zu einer App).
- Ohne `text` zeigt die Plattform ihr eigenes Formular, mit genau dem,
  was gesendet wird. Das ist der einfachste Weg: ein Knopf in der App,
  der `LernApp.feedback()` aufruft, auf Wunsch mit `{ view: … }`.
- Ist die Anmeldung abgelaufen, meldet sich die Person zum Senden kurz
  wieder an. Danach zeigt die Plattform ihr Formular mit der Meldung noch
  einmal, die App lädt dabei neu.
- Ohne Dashboard (lokal) wird nichts gesendet; die Meldung steht in der
  Konsole.
- Wer eine Meldung geschickt hat, sieht die Lehrkraft (die App selbst
  nie), außer bei `"feedback": "anonym"` in `lernapp.json`. Das eigene
  Formular sagt es vor dem Senden: „Deine Lehrkraft sieht deinen Namen“,
  bei `"anonym"` stattdessen „Ohne deinen Namen“ und die Bitte, keine Namen
  in den Text zu schreiben. Das Formular der Plattform tut beides selbst.
- Ruft die App `LernApp.feedback()` nirgends auf, bekommt sie keine
  Meldungen.
- **Programmfehler meldet die Plattform von selbst:** Fehler, die die
  Seite nicht abfängt (`error`, `unhandledrejection`), gehen ohne Namen an
  die Lehrkraft, jede Art einmal je Aufruf der Seite, mit Datei und Zeile.
  Ebenso, was der Browser blockiert, etwa ein Bild von einem anderen Server:
  gemeldet wird nur der Name des Servers, nicht die ganze Adresse. Für
  beides muss die App nichts tun. Schreib nie Namen, Antworten oder andere
  Eingaben in Fehlermeldungen (`throw new Error(…)`), nur, was technisch
  passiert ist.

### Geplante Funktionen der Plattform

Diese Funktionen gibt es noch nicht. Sie kommen, wenn eine App sie
braucht, als Teil von `lernapp-1.js`. Baue sie nicht selbst nach, auch
nicht über einen eigenen Server oder einen anderen Dienst; sag der
Lehrkraft, dass die App darauf wartet.

| Funktion | Wozu | Wie es aussehen soll |
|---|---|---|
| Abgabe an die Lehrkraft | Texte, Bilder, Aufnahmen (etwa gesungene Intervalle) | `LernApp.submit(…)` je Zuweisung; nur die Lehrkraft dieser Zuweisung sieht die Abgabe und kann antworten; mit Größengrenze, gelöscht mit dem Schuljahr; eine eigene Stufe „Abgabe an die Lehrkraft“ |
| Live im Unterricht | Abfragen mit dem Bildschirm der Lehrkraft und den Geräten der Klasse | ein Raum mit Code, Vornamen aus der Anmeldung, Antworten zusammengefasst, nichts gespeichert |
| KI | Rückmeldung zu Texten, Erklärungen, Hilfen | über das Dashboard bei einem Anbieter mit Vertrag der Schule, ohne Namen, mit Grenzen, je App freigegeben; erst nach einer Entscheidung der Schule |
| Offline | Üben ohne Verbindung, etwa Vokabeln am Handy | ein Service Worker der Plattform, der die freigegebene Fassung zwischenspeichert |
| Einstieg je Zuweisung | Die Lehrkraft weist nur eine Übung zu, etwa „Nur Terzen“ | Auswahl aus `starts` beim Zuweisen; `assignment.start` nennt den Einstieg |
| Farbschema und Muster | Apps, die es wollen, übernehmen, was jemand im Dashboard eingestellt hat, statt fest eingebauter Farben | `LernApp.ready()` liefert die Farben des gewählten Schemas und das gewählte Muster als CSS-Variablen; die App entscheidet selbst, ob und wie weit sie sie nutzt; ohne Dashboard gelten ihre eigenen Farben |

An der Plattform selbst fehlt noch, ohne dass eine App darauf warten muss:
die Prüfung im Browser ohne Netz und mit alten Ständen (siehe „So prüft die
Plattform“).

### Lokal testen

Starte im ausgelieferten Ordner einen Webserver, zum Beispiel:

```
python3 -m http.server 8000
```

und öffne `http://localhost:8000/`. Starte den Server auch einmal eine
Ebene höher und öffne die App in ihrem Unterordner (zum Beispiel
`http://localhost:8000/dist/`), denn im Betrieb liegt sie ebenfalls in
einem Unterordner. Liefert die App nur einen Ordner aus (`"dir"`), starte
den Server im Repository und öffne diesen Ordner: Das Skript findet
`lernapp.json` dann darüber, wenn ihr `"dir"` genau dieser Ordner ist. Lokal meldet das Skript niemanden an,
speichert im `localStorage` des Browsers und gibt `report()` und
`result()` in der Konsole aus. Mit `?lernapp-debug` an der Adresse
erscheint eine kleine Leiste: Rolle, Klassenstufe und Hell/Dunkel umschalten, auf Stufe 2
die App wie über eine Zuweisung öffnen (sonst ist `assignment` `null` und
`result()` wird abgelehnt), gespeicherten Stand ansehen und löschen,
gemeldete Werte sehen. Die App muss sich lokal genauso verhalten wie auf
dem Server.

Lokal und im Testmodus gelten die `default`-Werte der Einstellungen. Andere
probierst du, indem du sie zum Testen in `lernapp.json` änderst; mit
automatischen Tests geht das für jede Einstellung.

### Automatische Tests (empfohlen)

Die Plattform prüft Regeln, nicht ob die App richtig bewertet oder ob
jede Übung noch funktioniert. Das sichern Tests im Repository, die du vor
jeder neuen Version laufen lässt. Sie sind keine Pflicht, aber dringend
empfohlen: Bei einer kleinen Änderung geht leicht etwas anderes kaputt,
und die Lehrkraft merkt es sonst erst im Unterricht.

- **Wo:** außerhalb des ausgelieferten Ordners. Die App liegt unter
  `app/` (`"dir": "app"`), die Tests unter `tests/`, `package.json` im
  obersten Ordner. `node_modules/` nie committen (`.gitignore`). Die
  Plattform führt die Tests nicht aus.
- **Logik ohne Browser:** Aufgaben erzeugen, Antworten bewerten, den
  Lernstand fortschreiben. Lege das in eigene Module (zum Beispiel
  `app/js/aufgaben.js`), die die App mit `<script type="module">` lädt und
  die Tests mit `node --test` prüfen, ohne weitere Pakete. Teste Regeln
  statt einzelner Beispiele (etwa: 1000 erzeugte Aufgaben haben jede genau
  eine richtige Antwort und liegen im eingestellten Bereich) und jeden
  Fehler, der schon einmal aufgetreten ist.
- **Bedienung im Browser:** mit [Playwright](https://playwright.dev) gegen
  einen lokalen Webserver (`python3 -m http.server` oder Playwrights
  `webServer`). Jede Übung und jeder Einstieg aus `starts` öffnet sich
  ohne JavaScript-Fehler, in Handy- und Rechnergröße, hell und dunkel,
  ohne seitliches Scrollen; je eine Aufgabe richtig und falsch
  beantworten. Geh aus jeder Ansicht und jedem Dialog mit `page.goBack()`
  eine Ebene zurück. Lass jede Anfrage an einen anderen Server den Test
  scheitern, so wie die Prüfung der Plattform.
- **Mit den Regeln des Betriebs:** Der lokale Webserver schickt sie nicht
  mit. Setz sie in Playwright selbst und lass jeden Verstoß den Test
  scheitern, auch beim Bedienen der Werkzeuge, nicht nur beim Öffnen:

  ```js
  const CSP = "default-src 'self'; …"; // die Zeile aus „Technische Rahmenbedingungen“
  const verstoesse = [];
  page.on('console', (m) => { if (/Content Security Policy/.test(m.text())) verstoesse.push(m.text()); });
  await page.route('**/*', async (route) => {
    if (route.request().resourceType() !== 'document') return route.continue();
    const antwort = await route.fetch();
    await route.fulfill({ response: antwort, headers: { ...antwort.headers(), 'content-security-policy': CSP } });
  });
  // … die App öffnen und bedienen …
  expect(verstoesse).toEqual([]);
  ```
- **Alte Stände (ab Stufe 1):** Starte die App mit jedem Beispielstand aus
  `lernapp-tests/staende/`. Lokal liegt der Stand im `localStorage` unter
  `lernapp:<id>:stand`; schreib ihn dort hinein, bevor die Seite lädt,
  und prüfe, dass die App ihn übernimmt.
- **Wann:** vor jedem Push. Schlägt ein Test fehl, lädst du den Stand
  nicht hoch (oder nur auf einen eigenen Branch). Wer mag, lässt die Tests bei jedem Push automatisch laufen (GitHub
  Actions, Codeberg Actions, GitLab CI).
- Jeder behobene Fehler bekommt einen Test, der ihn gezeigt hätte.

### Im Dashboard testen

Ab Stufe 1 kann die Lehrkraft jeden geprüften Stand mit ihrer Anmeldung im
Dashboard ausprobieren, bevor sie ihn zur Freigabe gibt oder veröffentlicht: unter
`https://test-<id>.<app-domain>/<commit>/` (im Dashboard „Testen“ neben der
Vorschau). Die App läuft dort wie im Betrieb, mit `ready()`, `load()`,
`save()`, `report()` und `result()`. Das Skript zeigt eine Leiste
„Testmodus“, mit der die Lehrkraft Schüler:in oder Lehrkraft spielt und
ihre Testdaten löscht; gespeichert wird nur in diesen Testdaten. Für die
App ändert sich nichts: Baue nichts Eigenes für den Testmodus, und
verwende keine `id`, die mit `test-` beginnt.

### Veröffentlichen

Voraussetzung: Die Lehrkraft hat die App mit derselben `id` und der Adresse
des Repositorys im Dashboard angemeldet.

1. **Hochladen und prüfen lassen:** Committe und pushe. Das Dashboard
   prüft den neuesten Commit jedes Branches und jedes Tags (die neuesten
   20), spätestens nach zehn Minuten. Sofort geht es mit:

   ```
   curl -X POST https://<dashboard>/api/lernapp/<id>/fetch
   ```

   (höchstens einmal pro Minute; holt nur das angemeldete Repository).
   Ob die Lehrkraft den Hauptzweig nimmt oder fertige Versionen mit einem
   Tag markiert, entscheidet sie; frag sie. Für Tags und `version` in
   `lernapp.json` gibt es keine Regel für Namen oder Nummern.

2. **Ergebnis lesen:**

   ```
   curl https://<dashboard>/lernapps/<id>/status.json
   ```

   Bei einem privaten Repository ist der Status nicht öffentlich: Hänge
   `?schluessel=<Statusschlüssel>` an. Den Statusschlüssel zeigt das
   Dashboard der Lehrkraft bei ihrer App; sie gibt ihn dir. Schreib ihn
   nicht ins Repository.

   ```json
   {
     "id": "intervalle-hoeren",
     "versions": [
       { "tag": "main", "kind": "branch", "refs": ["main"], "commit": "3f2a…",
         "committed_at": 1765960000, "version": "1.1.0", "check": "ok",
         "messages": [], "status": "bereit", "needs_approval": false,
         "approval_reasons": [], "live": false,
         "preview": "https://vorschau.<app-domain>/<id>/3f2a…/" },
       { "tag": "v1.0", "kind": "tag", "refs": ["v1.0"], "commit": "9c41…",
         "committed_at": 1765700000, "check": "ok", "messages": [],
         "status": "bereit", "live": true,
         "preview": "https://vorschau.<app-domain>/<id>/9c41…/" }
     ],
     "default_branch": "main",
     "live": "v1.0",
     "running": false,
     "fetch_error": null
   }
   ```

   `versions` sind die geprüften Commits, der neueste zuerst: `tag` ist
   der Name des Branches oder Tags (`kind`), `refs` alle Namen, die gerade
   auf den Commit zeigen (leer bei einer früheren, aufgehobenen Version).
   `check` ist `"ok"` oder `"fehler"`. Unter `messages` steht je Problem
   eine Meldung mit Datei und, wo möglich, Zeile; `"art": "fehler"` muss
   weg, `"art": "hinweis"` prüfst du. Behebe alle Fehler und prüfe
   erneut. Solange `running` `true` ist, läuft die Prüfung noch: Lies
   einige Sekunden später erneut. Konnte das Dashboard das Repository
   nicht holen, steht der Grund unter `fetch_error` (bei einem privaten
   Repository meist: Schlüssel nicht eingetragen).

   Nur Versionen, die die Prüfung bestehen, haben eine Vorschau unter
   `preview`: genau dieser Commit, in einem Unterordner, ohne Dashboard
   (wie lokal). Ab Stufe 1 steht unter `test` die Adresse zum „Testen“ mit
   Anmeldung (siehe „Im Dashboard testen“). Öffnen können beide nur die
   Lehrkraft und die Administration, mit ihrer Anmeldung; du selbst
   testest lokal.

   `status` einer Version (`null`, solange sie die Prüfung nicht besteht):

   | Status | Bedeutung |
   |---|---|
   | `bereit` | die Lehrkraft kann die Version veröffentlichen |
   | `neu` | braucht die Freigabe (erste Version der App oder `needs_approval`, Gründe unter `approval_reasons`); die Lehrkraft gibt sie zur Freigabe |
   | `wartet auf Freigabe` | liegt bei der Administration |
   | `zurückgegeben` | von der Administration nicht freigegeben, Notiz unter `note` |

3. **Veröffentlichen lassen:** Du veröffentlichst nicht selbst, und
   nichts geht von selbst live.
   - Status `bereit`: Sag der Lehrkraft, dass sie die Version in der
     Vorschau ausprobieren und im Dashboard unter „Lern-Apps“ auf
     „Veröffentlichen“ klicken kann.
   - Status `neu`: Die Lehrkraft gibt die Version im Dashboard zur
     Freigabe; nenne ihr die Gründe aus `approval_reasons`.

   Live geht genau dieser Commit. Spätere Pushes ändern daran nichts,
   bis die Lehrkraft eine andere Version veröffentlicht.

Nenne der Lehrkraft nach dem Hochladen immer die Vorschau-Adresse zum
Ausprobieren.

### Vorlage: AGENTS.md für das Repository

```markdown
# Lern-App für das Schul-Dashboard

Diese App folgt der Anleitung für Lern-Apps: <Link, den die Lehrkraft dir
gegeben hat>. Die Anleitung wird weiterentwickelt: Lies sie zu Beginn
jeder Arbeit neu von dieser Adresse, nicht aus dem Gedächtnis. Unter
»Änderungen an diesen Vorgaben« steht, was neu ist; übernimm alles nach
dem Stand unten, lade _lernapp/lernapp-1.js neu herunter und trag dann
das neue Datum ein.

Stand der Anleitung: <Datum des neuesten Eintrags unter »Änderungen«>

Kurz:

- Nur statische Dateien, nichts von anderen Servern, keine Daten nach außen.
- Kein eigener Server, keine eigene Datenbank, keine eigene Anmeldung oder
  Benutzerverwaltung (auch nicht über Firebase, Supabase o. Ä.).
- Alles mitliefern, jede Datei mit Lizenz nach REUSE; `reuse lint` muss passen.
- Code, Stile, Klänge, Schriften und Bilder in eigenen Dateien, nichts als
  Base64 eingebettet; Textdateien höchstens 5 MB.
- Nur relative Pfade; läuft auch in einem Unterordner.
- _lernapp/lernapp-1.js relativ im <head> einbinden, LernApp.ready() zuerst
  abwarten.
- Start ohne Flackern: erste Ansicht sofort in ihrer endgültigen Größe,
  kein Ladehinweis, der wieder verschwindet; Großes erst bei Bedarf laden.
- Keine Cookies, keine Service Worker.
- Speichern nur über LernApp.save(), keine Namen, keine Versuche mit Zeitpunkten.
- Nie nach Namen oder Klasse fragen; den Vornamen aus LernApp.ready() nur
  anzeigen, die Klassenstufe (grade) nur nutzen, um Passendes zuerst zu zeigen.
- Hausaufgaben: die Aufgaben in einer Einstellung vom Typ tasks nennen und
  beim Start zeigen, was in info.settings steht; Schlüssel nie ändern.
- Fehler melden nur über LernApp.feedback() (eigenes Formular oder das der
  Plattform), nie per Mail, Formulardienst oder eigenem Server.
- Programmfehler meldet die Plattform selbst (ohne Namen): nie Namen,
  Antworten oder Eingaben in Fehlermeldungen schreiben.
- Muss auch ohne Dashboard laufen (anderer Server, ohne Anmeldung).
- Tests unter tests/ (node --test, Playwright) vor jedem Push laufen lassen;
  jeder behobene Fehler bekommt einen Test.
- Deutsch, du-Form, hell und dunkel; Pflicht: Handy, Tablet und Rechner.
- Zurück (Geste, Taste, Browser) geht eine Ebene zurück wie der Knopf der
  App, schließt zuerst Dialoge und führt aus der ersten Ansicht hinaus.
- Gestaltung frei, aber nie mit dem Dashboard zu verwechseln: passend zum
  Dashboard gestaltet, dann Navigation in der eigenen Fläche; mit Leiste
  links oder unten, dann eigene Farben und Name der App in der Leiste.
  Nie nach Zugangsdaten fragen.
- Scheitert LernApp.load(), nicht mit leerem Stand anfangen (null heißt:
  noch kein Stand; abgelehnt heißt: gerade nicht erreichbar).
- Alte Stände immer laden und umwandeln; je Stand-version ein Beispiel
  unter lernapp-tests/staende/, nie löschen.
- Pushen, dann https://<dashboard>/lernapps/<id>/status.json lesen.
  Das Dashboard prüft jeden Branch und jedes Tag; was live geht,
  entscheidet die Lehrkraft im Dashboard, nicht die KI.
```

### Prüfliste vor der Freigabe

- [ ] `lernapp.json` vollständig, `id` wie im Dashboard
- [ ] keine Adressen anderer Server in HTML, CSS oder JavaScript (außer
      in Links `<a href>`)
- [ ] nur relative Pfade; läuft in einem Unterordner
- [ ] Code, Stile, Klänge, Schriften und Bilder in eigenen Dateien, keine
      Textdatei über 5 MB
- [ ] keine Cookies, keine Service Worker
- [ ] `lernapp-1.js` im `<head>` eingebunden, `LernApp.ready()` wird
      abgewartet
- [ ] fehlt `lernapp-1.js`, zeigt die Seite eine Meldung statt leer zu
      bleiben (`onerror`)
- [ ] Start ohne Flackern: kein Ladehinweis, der danach verschwindet,
      nichts verschiebt sich nach dem Laden
- [ ] ab Stufe 1: Stand mit `version`, kein Protokoll von Versuchen mit
      Zeitpunkten; Freitexte nur im Stand, nie in `report()`/`result()`
- [ ] alte Stände (auch im Browser gespeicherte) werden geladen und
      umgewandelt; für jede `version` ein Beispielstand unter
      `lernapp-tests/staende/`, keiner gelöscht
- [ ] scheitert `load()`, sagt die App es und fängt nicht mit leerem Stand
      an
- [ ] Stufe 2: nur deklarierte Werte, immer alle; `result()` nur bei
      `assignment`; Raster je Zuweisung: nur Zeilen dieser Zuweisung
- [ ] Einstellung vom Typ `tasks`: Die App zeigt beim Start genau die
      ausgewählten Aufgaben, auch eine einzelne; unbekannte Schlüssel
      stören nicht; mit `"choose": true` öffnet `info.choose` die Seite
      zum Auswählen, die Leiste zeigt jede Änderung, nichts liegt unter ihr
- [ ] mit `grade`, mit `course` und ohne beides (`null`) geprüft
- [ ] Namen und Quellen stehen in der App, wo die Lizenz es verlangt
- [ ] funktioniert am Handy, am Tablet und am Rechner (Touch, Maus,
      Tastatur), hell und dunkel, ohne seitliches Scrollen der Seite,
      direkt aufgerufen und mit jedem Einstieg aus `starts` (`?start=…`)
- [ ] Zurück-Geste am Handy und Zurück im Browser: eine Ebene je Schritt,
      Dialoge zuerst, aus der ersten Ansicht hinaus; nichts geht verloren
- [ ] funktioniert ohne Dashboard (anderer Server, ohne Anmeldung, ohne
      gespeicherten Stand)
- [ ] keine `alert`/`confirm`/`prompt`
- [ ] keine Eingabe von Namen; `first_name` nur angezeigt, nie gespeichert
- [ ] Link „Zum Dashboard“ vorhanden, Info-Knopf sichtbar
- [ ] nicht mit dem Dashboard zu verwechseln: passend zum Dashboard
      gestaltet und Navigation in der eigenen Fläche, oder Leiste links
      bzw. unten und eigene Farben; Name der App auf der Startseite; keine
      Felder für Zugangsdaten
- [ ] `LICENSE` mit der eigenen offenen Lizenz; jede Datei mit Lizenz nach
      REUSE, nur erlaubte Kennungen, `reuse lint` ohne Fehler
- [ ] kein Material aus Schulbüchern, keine Bilder oder Klänge ohne freie
      Lizenz
- [ ] die Tests laufen durch; jeder behobene Fehler hat einen Test
- [ ] `status.json` meldet für den letzten Commit `"check": "ok"`

### Änderungen an diesen Vorgaben

Das Neueste zuerst. Übernimm alles, was nach dem „Stand der Anleitung“ in
der `AGENTS.md` der App kam.

- **2027-01-02**
  - Hausaufgaben mit jeder App: Lehrkräfte schalten eine App für ihre Kurse
    ein und stellen im Kursbuch Aufgaben, für alle oder für einzelne. Neu
    dafür ist die Einstellung vom Typ `tasks` mit der Liste der Aufgaben,
    auf Wunsch mit einer eigenen Seite zum Auswählen (`"choose": true`,
    `LernApp.choose()`), siehe „Hausaufgaben: Aufgaben auswählen“. Dort steht
    auch, wie du eine vorhandene App nachrüstest. Übernimm die aktuelle
    `_lernapp/lernapp-1.js`.
  - `ready()` nennt ab Stufe 1 die Klassenstufe (`grade`) und in 11 und 12, ob
    jemand das Fach im LK oder GK hat (`course`). Zeig Passendes zuerst und
    klapp den Rest zu.
  - Zugewiesen wird nur noch an Kurse und einzelne Schüler:innen, nicht mehr
    an Klassen. An der App ändert sich nichts.
  - Das Fenster des Info-Knopfs schließt sich am Handy mit einem Wisch nach
    unten. Übernimm die aktuelle `_lernapp/lernapp-1.js`. Steht dein
    Info-Knopf in einer Kopfzeile, sieh unter „Info-Knopf“ nach, was dort zu
    beachten ist.
  - Beim Zuweisen zählt eine Aufgabe, die zu zwei gewählten Themen gehört,
    nur noch einmal, wenn jede Aufgabe eine eigene Zeile hat (siehe `in`
    unter „Zeilen je Zuweisung“). Statt mehrerer Zeiten steht dort nur
    noch eine.
  - Neue Pflicht: Die Zurück-Geste am Handy und Zurück im Browser führen in
    der App eine Ebene zurück, statt sie zu verlassen (siehe „Zurück-Geste
    und Zurück-Taste“, mit Beispielcode). Prüfe jede Ansicht und jeden
    Dialog deiner App.
  - Zurück schließt auch den Info-Knopf und „Fehler melden“, ohne dass die
    App etwas dafür tut; ein Tipp daneben schließt sie ebenfalls. Übernimm
    die aktuelle `_lernapp/lernapp-1.js`.
  - Schüleransicht: Lehrkräfte öffnen die App aus einer Zuweisung so, wie
    ihre Schüler:innen sie sehen (siehe „Einstellungen der Lehrkraft“). An
    der App ändert sich nichts; prüfe, dass sie als Schüler:in auch ohne
    Vornamen (`first_name` ist `null`) gut aussieht.
  - Hell oder dunkel lässt sich im Info-Knopf wählen, für diese App auf
    diesem Gerät. Folgt deine App `data-theme`, ist nichts zu tun; einen
    eigenen Schalter nimm heraus.
- **2027-01-01**
  - Mehr Rückmeldung für die Lehrkraft in Stufe 2: **Tabellen** (`"type":
    "table"`, etwa welche Fehler bei welchem Thema) und hervorgehobene
    Werte im Raster (`"mark": "attention"`); oben in der Übersicht steht,
    was die Klasse betrifft (siehe „Was die Lehrkraft sieht“). Übernimm die
    aktuelle `_lernapp/lernapp-1.js`, wenn du das nutzt.
  - Die Grenzen fallen weg: beliebig viele Werte, Zeilen und Spalten, eine
    Meldung bis 100 KB. `rows_from` geht auch in `teacher_view` und ohne
    `rows_setting`.
  - Was das Dashboard in einer Meldung nicht kennt, lässt es weg, statt die
    ganze Meldung abzulehnen, und meldet es der Lehrkraft der App.
  - Die Prüfung meldet unbrauchbare Einträge in `starts`, `teacher_view`
    und `results` jetzt als Fehler. Bisher fielen sie still weg.
  - Hell und dunkel: Schaltet das Gerät um, während die App offen ist, folgt
    `data-theme` jetzt von selbst, außer jemand hat es im Dashboard fest
    eingestellt. Hat deine App dafür schon etwas Eigenes, nimm es heraus.
    Zeichnet sie selbst (`canvas`), sieh unter „Gestaltung“ nach. Übernimm
    die aktuelle `_lernapp/lernapp-1.js`.
  - Kommt beim Laden eine Skriptdatei der App nicht an, lädt
    `lernapp-1.js` die Seite einmal neu und zeigt sonst eine Meldung mit
    „Neu laden“ (siehe „Wenn eine Datei nicht ankommt“). Übernimm die
    aktuelle `_lernapp/lernapp-1.js` und die Zeile mit `onerror`. Hat deine
    App dafür schon etwas Eigenes, das die Seite neu lädt, nimm es heraus.
  - Ein älterer Stand überschreibt keinen neueren mehr, etwa wenn jemand
    auf zwei Geräten übt: Das Skript sagt es und bietet „Neu laden“ an. An
    der App ändert sich dafür nichts. Neu und freiwillig:
    `LernApp.merge()`, damit die App zwei Stände selbst zusammenführt
    (siehe „`LernApp.load()`“). Übernimm die aktuelle
    `_lernapp/lernapp-1.js`.
  - Die Anleitung ist mit der Plattform abgeglichen. Neu beschrieben: alle Aufrufe auf einen Blick („Die
    Schnittstelle“), wann eine Version eine neue Freigabe braucht, die
    Grenzen bei `settings` und die Regeln für `key` und `label`.
  - Sieh bei deiner App zwei Dinge nach, die vorher nicht hier standen:
    Scheitert `load()`, fängt die App nicht mit leerem Stand an. Und `report()` und `result()` ersetzen die vorige
    Meldung ganz.
  - Was der Browser blockiert, etwa ein Bild von einem anderen Server,
    meldet `lernapp-1.js` der Lehrkraft wie einen Programmfehler. An der App
    ändert sich nichts. Übernimm die aktuelle `_lernapp/lernapp-1.js`.
  - Neu beschrieben: die genauen Regeln des Browsers im Betrieb („Technische
    Rahmenbedingungen“) und wie du sie in deine Tests nimmst („Automatische
    Tests“). Sieh nach, ob deine App `fetch` auf eine `blob:`- oder
    `data:`-Adresse aufruft: Das geht lokal, scheitert aber im Dashboard.
  - Berichtigt: Der Info-Knopf zeigt die Quellen nicht; wo die Lizenz
    es verlangt (etwa CC BY), nennt die App Name und Quelle selbst.
    `assignment.start` ist zurzeit immer `null`.
- **2026-12-31**
  - Zeilen je Zuweisung: höchstens 100 statt 40; ab 13 Zeilen zeigt die
    Übersicht das Raster eingeklappt.
  - Liste mit Zeit beim Zuweisen: `group`, `tasks`, `minutes` und `in` in der
    Datei von `rows_from`, `count_setting` am Raster (siehe „Zeilen je
    Zuweisung“).
  - Einstellungen je Lehrkraft: `"scope": "teacher"` bei einer Einstellung
    in `settings` (siehe „Einstellungen der Lehrkraft“). Die Lehrkraft
    wählt sie einmal für alle ihre Zuweisungen der App, `ready()` liefert
    ihre Wahl wie sonst in `settings`. An der App ändert sich nichts.
- **2026-12-30**
  - Zuweisen aus der App: `/lernapps?zuweisen=<id>&einstellungen=<JSON>`
    öffnet das Zuweisen mit diesen Einstellungen (siehe „Einstellungen der
    Lehrkraft“).
  - Die Übersicht der Lehrkraft zeigt bei Zahlen nur noch die Summe des
    Kurses, keinen Mittelwert.
  - Raster mit Zeilen je Zuweisung (`rows_from`, `rows_setting`, siehe
    „Zeilen je Zuweisung“): Die Lehrkraft wählt die Zeilen beim Zuweisen,
    die Namen kommen aus einer Datei der App. Übernimm die aktuelle
    `_lernapp/lernapp-1.js`, wenn du das nutzt.
- **2026-12-22**
  - `LernApp.opened(start)`: Wechselt die App selbst zu einem Einstieg aus
    `starts`, ruft sie das auf; die Lehrkraft sieht unter „Nutzung“, wie
    oft jeder Einstieg genutzt wird. Übernimm die aktuelle
    `_lernapp/lernapp-1.js`.
  - Der ausgelieferte Ordner darf bis 200 MB groß sein, eine Textdatei bis
    5 MB, das Repository bis 500 MB.
- **2026-12-21**
  - Einstellungen (`settings`) kommen jetzt bei der App an: Die Lehrkraft
    wählt sie beim Zuweisen, `ready()` liefert sie in `settings`.
  - Neu bei `settings`: `description` für jede Einstellung und jede Wahl,
    `example` (ein Bild) für jede Wahl von `choice`. Hat deine App eine
    Wahl, die man sich zeigen lassen kann (etwa wie gerechnet wird), lege
    Beispielbilder an (siehe „Einstellungen der Lehrkraft“).
  - Die Prüfung meldet Einstellungen, die das Dashboard nicht versteht,
    als Fehler.
  - Der Info-Knopf bietet auch „Stand zurücksetzen“ an. Übernimm die
    aktuelle `_lernapp/lernapp-1.js`. Die App muss danach ohne Stand
    starten können (siehe „Ohne Dashboard lauffähig“); einen eigenen
    Knopf zum Löschen braucht sie nicht.
- **2026-12-18**
  - Jede App braucht die Anmeldung über das Dashboard, auch auf Stufe 0;
    keine ist mehr ohne Anmeldung offen. `role` ist auf der Plattform
    `'student'` oder `'teacher'`, `'guest'` gibt es nur noch lokal.
  - Meldungen (`LernApp.feedback()`) kommen standardmäßig mit dem Namen
    bei der Lehrkraft an; `"feedback": "anonym"` in `lernapp.json`
    schaltet das ab. Ein eigenes Formular sagt vor dem Senden, was gilt.
  - Start ohne Flackern (siehe „Gestaltung“): `lernapp-1.js` im
    `<head>` (es zeigt beim Start selbst einen Ladebalken), kein eigener
    Ladehinweis, der wieder verschwindet; Großes im Hintergrund laden.
  - Diese Liste und der „Stand der Anleitung“ in `AGENTS.md`.
  - Jede Datei der App (auch Vorschau und Testmodus) gibt es nur mit der
    Anmeldung. Ein Web-App-Manifest wird mit
    `crossorigin="use-credentials"` verlinkt.
  - Programmfehler meldet die Plattform von selbst an die Lehrkraft, ohne
    Namen. Keine Namen oder Eingaben in Fehlermeldungen.
- **2026-12-17**
  - `LernApp.feedback()`: Fehler und Ideen an die Lehrkraft melden,
    nie per Mail, Formulardienst oder eigenem Server.
  - Der Info-Knopf zeigt die Version.
  - Versionen sind Branches und Tags; nach dem Pushen
    `https://<dashboard>/lernapps/<id>/status.json` lesen. Was live geht,
    entscheidet die Lehrkraft.

### Beispiel: kleinste App (Stufe 0)

Vollständige Beispiele mit Lizenzangaben, Beispielständen und
`AGENTS.md`, je ein Repository: dieselbe kleine App für jede Stufe, damit
zu sehen ist, was eine Stufe dazubringt. Sie eignen sich auch als Vorlage.

- [Stufe 0](https://github.com/specht/lernapp-beispiel-stufe-0): speichert nur im Browser
- [Stufe 1](https://github.com/specht/lernapp-beispiel-stufe-1): Lernstand im Dashboard
- [Stufe 2](https://github.com/specht/lernapp-beispiel-stufe-2): mit Rückmeldung an die Lehrkraft

Die kleinste App sieht so aus:

`lernapp.json`:

```json
{
  "id": "kopfrechnen",
  "title": "Kopfrechnen",
  "description": "Das kleine Einmaleins üben.",
  "subject": "Mathematik",
  "version": "1.0.0",
  "level": 0,
  "entry": "index.html"
}
```

`index.html`:

```html
<!doctype html>
<html lang="de">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Kopfrechnen</title>
  <script src="_lernapp/lernapp-1.js"></script>
  <style>
    :root { color-scheme: light; font-family: system-ui, sans-serif; }
    :root[data-theme="dark"] { color-scheme: dark; }
    body { margin: 0; padding: 16px; }
    button { font-size: 1.2rem; padding: 12px 20px; }
  </style>
</head>
<body>
  <p><a href="https://<dashboard>/">Zum Dashboard</a></p>
  <h1 id="aufgabe"></h1>
  <input id="antwort" inputmode="numeric" aria-label="Deine Antwort">
  <button id="pruefen">Prüfen</button>
  <p id="rueckmeldung" aria-live="polite"></p>
  <script>
    LernApp.ready().then(() => {
      let a, b;
      const neu = () => {
        a = 2 + Math.floor(Math.random() * 8);
        b = 2 + Math.floor(Math.random() * 8);
        document.getElementById('aufgabe').textContent = `${a} × ${b} = ?`;
        document.getElementById('antwort').value = '';
      };
      document.getElementById('pruefen').addEventListener('click', () => {
        const ok = Number(document.getElementById('antwort').value) === a * b;
        document.getElementById('rueckmeldung').textContent = ok ? 'Richtig!' : `Leider nicht: ${a * b}`;
        if (ok) neu();
      });
      neu();
    });
  </script>
</body>
</html>
```
