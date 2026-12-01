# Lern-Apps im Dashboard

> **Entwurf.** Diese Plattform ist noch nicht in Betrieb. Schnittstelle und
> Ablauf können sich bis zum Start noch ändern.

Lehrkräfte bauen kleine Übungs-Apps, oft mit Hilfe einer KI: Noten lesen,
Intervalle hören, Vokabeln, Kopfrechnen. Das Dashboard bietet dafür einen
festen Rahmen: Die Apps laufen auf einer eigenen Adresse, die Anmeldung
kommt vom Dashboard, und die Plattform legt fest, was gespeichert wird und
wer es sieht. Darum braucht nicht jede App eine eigene Datenschutzprüfung,
und Schüler:innen müssen sich nirgends neu anmelden.

Diese Seite hat zwei Teile:

- **Für Lehrkräfte:** was möglich ist und wie eine App ins Dashboard kommt.
- **Für die KI:** die genauen Vorgaben zum Bauen und Veröffentlichen. Gib
  deiner KI den Link zu dieser Seite. Die Fassung mit den Adressen deiner
  Schule findest du im Dashboard unter „Lern-Apps“.

In den Beispielen steht `<dashboard>` für die Adresse des Dashboards und
`<app-domain>` für die Adresse, unter der die Apps liegen (jede App unter
ihrer eigenen Subdomain, zum Beispiel `kopfrechnen.app.example.de`).

---

## Für Lehrkräfte

### Drei Stufen

| Stufe | Was gespeichert wird | Wer es sieht |
|---|---|---|
| **0: ohne Speichern** | nichts, höchstens auf dem Gerät | niemand |
| **1: eigener Fortschritt** | der Stand der App, je Schüler:in | nur die Schüler:in selbst |
| **2: Überblick für Lehrkräfte** | wie Stufe 1, dazu wenige Zahlen je Woche | die Schüler:in und die bei der Freigabe genannten Lehrkräfte |

**Stufe 0 ist der Normalfall.** Die meisten Übungs-Apps brauchen nicht
mehr. Stufe 1 lohnt sich, wenn die App sich merken soll, wo jemand steht,
auch auf einem anderen Gerät. Stufe 2 ist für Förderung gedacht, etwa wenn
du sehen musst, ob jemand regelmäßig übt. Sie wird einzeln freigegeben.

Daten aus Lern-Apps dienen dem Üben. Sie werden **nicht zur
Leistungsbewertung** verwendet. In Stufe 2 sieht die Schüler:in genau
dieselbe Übersicht wie du, mit dem Hinweis „Das sieht deine Lehrkraft“.
Zu Beginn jedes Schuljahres wird alles gelöscht. Schüler:innen können ihre
Daten jederzeit selbst ansehen und löschen.

### Was nicht geht

- Inhalte von anderen Servern laden: keine CDNs, keine Google Fonts, keine
  Bilder oder Videos von anderen Seiten (Links zu anderen Seiten sind in
  Ordnung).
- Daten irgendwohin schicken, Statistik- oder Werbedienste einbinden.
- KI-Dienste aus der App heraus aufrufen.
- Eigene Anmeldung, Namen, E-Mail-Adressen oder Klassen abfragen.
- Tests oder Noten: Dafür gibt es keine Lern-Apps.
- Geheimes in der App: Alle Dateien einer App sind für jeden lesbar, der
  die Adresse kennt. Also keine Lösungen von Klassenarbeiten, keine
  personenbezogenen Daten.

Braucht deine Idee etwas davon, sprich mit der Dashboard-Administration.
Manches lässt sich direkt ins Dashboard einbauen.

### Was du brauchst

- Ein Konto bei einem Git-Dienst: [Codeberg](https://codeberg.org)
  (gemeinnützig, in der EU) oder GitHub. Dort liegt der Code deiner App in
  einem öffentlichen Repository.
- Eine KI, die mit Git umgehen kann (zum Beispiel ein Programmier-Assistent
  auf deinem Rechner). Sie übernimmt das Bauen und Veröffentlichen.

### Ablauf

1. **Idee klären:** Was sollen die Schüler:innen üben? Welche Stufe reicht?
2. **Bauen lassen:** Gib deiner KI den Link zu dieser Seite und beschreibe
   die App. Sie legt das Repository an und baut die App nach den Vorgaben.
3. **Ausprobieren:** Auf deinem Rechner, am Handy und am Tablet.
4. **Einmal anmelden:** Unter „Lern-Apps“ im Dashboard trägst du die App
   ein: Name (`id`), Adresse des Repositorys und bei Stufe 0, ob sie auch
   ohne Anmeldung offen sein darf. Dabei bestätigst du, dass du alle Inhalte
   (Noten, Bilder, Texte, Klänge) verwenden darfst.
5. **Version einreichen:** Deine KI setzt ein Versions-Tag und lädt es
   hoch. Das Dashboard prüft die Version sofort. Meldet die Prüfung Fehler,
   liest deine KI sie selbst (oder du gibst ihr die Meldungen) und
   verbessert die App.
6. **Freigabe:** Jemand aus der Administration probiert die Version in der
   Vorschau aus und gibt sie frei oder schreibt dir, was noch fehlt.
7. **Fertig:** Die App ist unter `https://<id>.<app-domain>/` erreichbar.
   Neue Versionen gehen denselben Weg, bis zur Freigabe bleibt die bisherige
   in Betrieb.

### So finden Schüler:innen die App

Freigegebene Apps gehören der Schule: Jede Lehrkraft kann jede freigegebene
App nutzen, nicht nur die, die sie gebaut hat.

- **Im Kurs:** Ordne die App einem deiner Kurse zu. Die Schüler:innen sehen
  sie dann bei jeder Stunde des Kurses unter „Lern-Apps“.
- **In einer Stunde:** Wähle die App in der Stundeninfo eines Tages aus,
  neben Stundenthema und Hausaufgaben, zum Beispiel als Übung zu Hause.
  Bietet die App Einstiege an (etwa „Nur Terzen“), kannst du einen davon
  wählen.
- **Unter „Lern-Apps“** im Dashboard: erst die Apps der eigenen Kurse, dann
  alle nach Fach.
- **Als Link:** Die Adresse der App funktioniert auch so, zum Beispiel im
  Chat, in der Nextcloud oder als QR-Code an der Tafel. Wo eine Anmeldung
  nötig ist, führt der Link über das Dashboard und zurück.

Bei Stufe 2 siehst du die Zahlen der Schüler:innen der Kurse, denen du die
App zugeordnet hast, und nur dort.

---

## Für die KI: Vorgaben

Du baust und veröffentlichst eine Lern-App für das Schul-Dashboard einer
Schule. Halte dich genau an diese Vorgaben. Die automatische Prüfung lehnt
Versionen ab, die dagegen verstoßen. Frag die Lehrkraft, wenn eine Vorgabe
der gewünschten App im Weg steht, statt sie zu umgehen.

### Repository

Ein öffentliches Git-Repository auf Codeberg, GitHub oder GitLab, zum
Beispiel:

```
lernapp.json          Beschreibung der App (Pflicht)
index.html            Einstieg (oder wie unter "entry" angegeben)
…                     alle weiteren Dateien der App
_lernapp/lernapp-1.js Kopie der Schnittstelle, nur zum lokalen Testen
LICENSES.txt          Lizenzen mitgelieferter Bibliotheken und Inhalte
AGENTS.md             Hinweise für KI-Agenten (Vorlage unten)
README.md             optional
```

- Ausgeliefert wird der Ordner aus `"dir"` in `lernapp.json` (Standard: das
  ganze Repository). Dateien und Ordner, die mit `.` beginnen, sowie
  `README.md` und `AGENTS.md` werden nicht ausgeliefert.
- Erlaubte Dateitypen im ausgelieferten Ordner: `html css js mjs json svg
  png jpg jpeg webp gif ico mp3 ogg wav m4a mid woff2 txt md`. Keine
  symbolischen Links. Höchstens 20 MB.
- Kein Build-Schritt auf dem Server: Was im Repository liegt, wird so
  ausgeliefert. Wenn du ein Framework oder einen Bundler verwendest, lege
  das fertige Ergebnis in einen Ordner (zum Beispiel `dist/`), committe ihn
  und trage ihn unter `"dir"` ein.
- Nur relative Pfade innerhalb der App, außer `/_lernapp/lernapp-1.js`.
- Bibliotheken (zum Beispiel für Notensatz oder Klang) gehören als Datei
  ins Repository, nie per CDN.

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
  "dir": ".",
  "purpose": "Die App merkt sich, welche Intervalle du schon sicher erkennst, damit sie die anderen öfter übt.",
  "starts": [
    { "id": "terzen", "label": "Nur Terzen" },
    { "id": "quinten", "label": "Quinten und Quarten" }
  ],
  "permissions": [],
  "teacher_view": []
}
```

| Feld | Bedeutung |
|---|---|
| `id` | Kleinbuchstaben, Ziffern, Bindestriche; 3–40 Zeichen; dieselbe wie bei der Anmeldung im Dashboard, bleibt über alle Versionen gleich |
| `title`, `description` | kurz, auf Deutsch, Schüler:innen werden geduzt |
| `subject` | Fach, ausgeschrieben |
| `version` | `MAJOR.MINOR.PATCH`, bei jeder neuen Version höher |
| `level` | `0`, `1` oder `2` (siehe oben) |
| `entry` | die HTML-Datei, mit der die App startet, relativ zu `dir` |
| `dir` | der Ordner, der ausgeliefert wird (Standard `"."`) |
| `purpose` | ab Stufe 1 Pflicht: ein Satz für Schüler:innen, wozu gespeichert wird |
| `starts` | optional: Einstiege, die Lehrkräfte beim Verlinken wählen können; `id` wie bei `id` oben, `label` kurz und auf Deutsch |
| `permissions` | leer, oder `"microphone"` / `"midi"`, wenn die App das wirklich braucht; muss bei der Freigabe genehmigt werden |
| `teacher_view` | nur Stufe 2: die Zahlen, die Lehrkräfte sehen (siehe unten) |

Wo die App erscheint (Kurse, einzelne Stunden), legen Lehrkräfte im
Dashboard fest, nicht in dieser Datei. Die App muss daher immer auch für
sich allein funktionieren, wenn jemand nur ihre Adresse öffnet.

### Technische Rahmenbedingungen

Die App läuft auf ihrer eigenen Adresse `https://<id>.<app-domain>/`. Der
Browser setzt diese Regeln durch (Content Security Policy):

- Alles wird von der eigenen Adresse geladen. Anfragen an andere Server
  scheitern, auch `fetch`, WebSockets, Schriften und Bilder. Nur
  `lernapp-1.js` spricht mit dem Dashboard.
- `fetch` auf eigene Dateien (zum Beispiel `aufgaben.json`) funktioniert.
- Inline-`<script>` und `<style>` sind erlaubt.
- Die App kann nicht in andere Seiten eingebettet werden.
- Formulare werden nicht abgeschickt; behandle Eingaben in JavaScript.
- Keine nativen Dialoge (`alert`, `confirm`, `prompt`). Baue Rückmeldungen
  in die Seite ein.
- Mikrofon und MIDI nur mit Eintrag unter `permissions`. Audio verlässt das
  Gerät nicht.

### Gestaltung

- Sprache Deutsch, Schüler:innen werden geduzt.
- Muss am Handy (ab 360 px Breite), am Tablet und am Rechner funktionieren,
  mit Touch und mit Maus und Tastatur.
- Hell und dunkel: Richte dich nach `LernApp.ready()` (`theme`). Das Skript
  setzt außerdem `data-theme` auf `<html>`.
- Ruhig: wenige Farben, große Schaltflächen, keine Animationen, die vom Üben
  ablenken. Schrift aus dem System (`system-ui`) oder als `woff2` im
  Repository.
- Ausreichender Kontrast und Bedienbarkeit per Tastatur.
- Ein Link „Zum Dashboard“ (`https://<dashboard>/`) an gut sichtbarer
  Stelle.

### Die Schnittstelle

Binde in jede HTML-Seite der App dieses Skript ein, vor deinem eigenen Code:

```html
<script src="/_lernapp/lernapp-1.js"></script>
```

Auf dem Server liefert die Plattform immer ihre aktuelle Fassung aus. Für
lokale Tests lade die Datei einmal von
`https://<app-domain>/_lernapp/lernapp-1.js` herunter und lege sie unter
`_lernapp/` in den ausgelieferten Ordner.

Das Skript stellt das Objekt `LernApp` bereit. Alle Methoden geben Promises
zurück.

#### `LernApp.ready()` (alle Stufen)

```js
const info = await LernApp.ready();
// info = { level: 1, role: 'student', theme: 'dark', online: true, start: 'terzen' }
```

- Ab Stufe 1 meldet das Skript die Person beim ersten Aufruf über das
  Dashboard an (eine kurze Weiterleitung, meist unsichtbar) und kehrt
  zurück. Rufe `ready()` vor allem anderen auf.
- `role`: `'student'`, `'teacher'` oder `'guest'` (Stufe 0 ohne Anmeldung).
- `theme`: `'light'` oder `'dark'`, wie im Dashboard eingestellt.
- `online`: `false` beim lokalen Testen (siehe unten).
- `start`: die `id` eines Einstiegs aus `starts`, wenn die App über einen
  solchen Link geöffnet wurde (`https://<id>.<app-domain>/?start=terzen`),
  sonst `null`. Unbekannte Werte kommen als `null` an. Die Anmeldung über
  das Dashboard behält den Einstieg bei. Ohne Einstieg zeigt die App ihren
  normalen Anfang; mit Einstieg geht sie direkt zu dieser Übung, lässt aber
  den Wechsel zu anderen Übungen zu.
- Die App erfährt **keine** Namen, E-Mail-Adressen, Klassen oder Kennungen.
  Frage auch nicht danach.

#### `LernApp.load()` und `LernApp.save(stand)` (ab Stufe 1)

```js
let stand = (await LernApp.load()) || { version: 1, intervalle: {} };
// … nach jeder Aufgabe:
stand.intervalle['quinte'] = { richtig: 12, falsch: 3 };
LernApp.save(stand);
```

- Ein JSON-Objekt je App und Schüler:in, höchstens 100 KB.
- `save()` darf oft aufgerufen werden. Das Skript fasst Aufrufe zusammen und
  speichert spätestens, wenn die Seite verlassen wird.
- Speichere den Lernstand, keine Freitexte der Schüler:innen und keine
  Zeitstempel einzelner Übungen.
- Lege eine `version` im Objekt an, damit spätere App-Versionen alte Stände
  umwandeln können.
- `LernApp.reset()` löscht den Stand (zum Beispiel für „Von vorn
  beginnen“).
- Lehrkräfte haben beim Ausprobieren einen eigenen Stand, wie
  Schüler:innen.

#### `LernApp.report(werte)` (nur Stufe 2)

Lehrkräfte sehen je Schüler:in und Woche nur die Zahlen, die in
`lernapp.json` unter `teacher_view` stehen:

```json
"teacher_view": [
  { "key": "minuten", "label": "Übungszeit (Minuten)" },
  { "key": "stufe", "label": "Erreichte Stufe" }
]
```

```js
LernApp.report({ minuten: 23, stufe: 4 });
```

- Nur Zahlen, nur deklarierte Schlüssel; alles andere wird abgelehnt.
- Es gilt der zuletzt gemeldete Wert der laufenden Woche. Melde also
  Wochensummen oder den aktuellen Stand, keine einzelnen Ereignisse.
- Höchstens 5 Werte. Wähle Werte, die beim Fördern helfen (Übungszeit,
  Stufe), keine, die wie eine Note wirken (Fehlerquote einer einzelnen
  Übung).

### Lokal testen

Starte im ausgelieferten Ordner einen Webserver, zum Beispiel:

```
python3 -m http.server 8000
```

und öffne `http://localhost:8000/`. Lokal meldet das Skript niemanden an,
speichert im `localStorage` des Browsers und gibt `report()` in der Konsole
aus. Mit `?lernapp-debug` an der Adresse erscheint eine kleine Leiste:
Rolle und Hell/Dunkel umschalten, gespeicherten Stand ansehen und löschen,
gemeldete Werte sehen. Die App muss sich lokal genauso verhalten wie auf
dem Server.

### Veröffentlichen

Voraussetzung: Die Lehrkraft hat die App mit derselben `id` und der Adresse
des Repositorys im Dashboard angemeldet.

1. **Prüfen lassen, ohne einzureichen:** Committe und pushe auf den
   Hauptzweig. Das Dashboard prüft jeden neuen Commit, spätestens nach zehn
   Minuten. Sofort geht es mit:

   ```
   curl -X POST https://<dashboard>/api/lernapp/<id>/fetch
   ```

   (höchstens einmal pro Minute; holt nur das angemeldete Repository).

2. **Ergebnis lesen:**

   ```
   curl https://<dashboard>/lernapps/<id>/status.json
   ```

   ```json
   {
     "id": "intervalle-hoeren",
     "latest": { "commit": "3f2a…", "check": "ok", "messages": [] },
     "tags": [
       { "tag": "v1.1.0", "commit": "3f2a…", "check": "ok", "status": "eingereicht",
         "preview": "https://intervalle-hoeren.<app-domain>/_vorschau/…/" },
       { "tag": "v1.0.0", "commit": "9c41…", "check": "ok", "status": "freigegeben" }
     ],
     "live": "v1.0.0"
   }
   ```

   `check` ist `"ok"`, `"fehler"` oder `"läuft"`. Unter `messages` steht
   bei Fehlern je Problem eine Meldung mit Datei und, wo möglich, Zeile.
   Behebe alle und prüfe erneut.

3. **Einreichen:** Erhöhe `version` in `lernapp.json`, committe, setze ein
   Tag mit genau dieser Version und pushe es:

   ```
   git tag v1.1.0
   git push origin v1.1.0
   ```

   Ein Tag, das die Prüfung besteht, ist eingereicht. Ein Tag, das sie
   nicht besteht, wird ignoriert: Behebe den Fehler und setze ein neues Tag
   mit höherer Version (Tags nicht verschieben).

4. **Freigabe abwarten:** Status `freigegeben` (live unter
   `https://<id>.<app-domain>/`) oder `zurückgegeben` mit einer Notiz
   unter `note`. Freigegeben wird genau der Commit des Tags. Spätere Pushes
   gehen nie von selbst live.

Sag der Lehrkraft nach dem Einreichen, dass die Version auf die Freigabe
wartet, und nenne ihr die Vorschau-Adresse zum Ausprobieren.

### Vorlage: AGENTS.md für das Repository

```markdown
# Lern-App für das Schul-Dashboard

Diese App folgt den Vorgaben unter https://<dashboard>/lernapps/anleitung.md.
Lies sie vor jeder Änderung. Kurz:

- Nur statische Dateien, nichts von anderen Servern, keine Daten nach außen.
- /_lernapp/lernapp-1.js einbinden, LernApp.ready() zuerst abwarten.
- Speichern nur über LernApp.save(), keine Namen, Freitexte, Zeitstempel.
- Deutsch, du-Form, Handy bis Rechner, hell und dunkel.
- Version in lernapp.json erhöhen, Tag v<version> pushen, dann
  https://<dashboard>/lernapps/<id>/status.json lesen.
```

### Prüfliste vor dem Einreichen

- [ ] `lernapp.json` vollständig, `id` wie im Dashboard, `version` erhöht,
      Tag `v<version>`
- [ ] keine Adressen anderer Server in HTML, CSS oder JavaScript (außer
      in Links `<a href>`)
- [ ] `lernapp-1.js` eingebunden, `LernApp.ready()` wird abgewartet
- [ ] ab Stufe 1: Stand mit `version`, keine Freitexte, keine Zeitstempel
- [ ] Stufe 2: nur deklarierte Zahlen
- [ ] funktioniert lokal, am Handy, hell und dunkel, direkt aufgerufen
      und mit jedem Einstieg aus `starts` (`?start=…`)
- [ ] keine `alert`/`confirm`/`prompt`
- [ ] Link „Zum Dashboard“ vorhanden
- [ ] Lizenzen in `LICENSES.txt`
- [ ] `status.json` meldet für den letzten Commit `"check": "ok"`

### Beispiel: kleinste App (Stufe 0)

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
  <script src="/_lernapp/lernapp-1.js"></script>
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
