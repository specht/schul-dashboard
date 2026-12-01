# Lern-Apps im Dashboard

> **Entwurf.** Diese Plattform ist noch nicht in Betrieb. Die Schnittstelle
> kann sich bis zum Start noch ändern.

Lehrkräfte bauen kleine Übungs-Apps, oft mit Hilfe einer KI: Noten lesen,
Intervalle hören, Vokabeln, Kopfrechnen. Im Dashboard laufen solche Apps in
einem festen Rahmen. Der Rahmen legt fest, was gespeichert wird und wer es
sieht. Darum braucht nicht jede App eine eigene Datenschutzprüfung, und die
Schülerinnen und Schüler müssen sich nirgends neu anmelden.

Diese Seite hat zwei Teile:

- **Für Lehrkräfte:** was möglich ist und wie eine App ins Dashboard kommt.
- **Für die KI:** die genauen Vorgaben. Gib deiner KI den Link zu dieser
  Seite und sag ihr, sie soll die App „nach den Vorgaben für Lern-Apps im
  Dashboard“ bauen.

---

## Für Lehrkräfte

### Drei Stufen

| Stufe | Was gespeichert wird | Wer es sieht |
|---|---|---|
| **0 – ohne Speichern** | nichts, höchstens auf dem Gerät | niemand |
| **1 – eigener Fortschritt** | der Stand der App, je Schüler:in | nur die Schüler:in selbst |
| **2 – Überblick für Lehrkräfte** | wie Stufe 1, dazu wenige Zahlen je Woche | die Schüler:in und die bei der Freigabe genannten Lehrkräfte |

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

Braucht deine Idee etwas davon, sprich mit der Dashboard-Administration.
Manches lässt sich direkt ins Dashboard einbauen.

### Ablauf

1. **Idee klären:** Was sollen die Schüler:innen üben? Welche Stufe reicht?
2. **Bauen lassen:** Gib deiner KI den Link zu dieser Seite und beschreibe
   die App.
3. **Ausprobieren:** Mit dem Testrahmen (siehe unten) auf deinem Rechner,
   am besten auch auf dem Handy und dem Tablet.
4. **Hochladen:** Unter „Lern-Apps“ im Dashboard als ZIP-Datei. Eine
   Prüfung läuft sofort. Meldet sie Fehler, gib die Meldungen deiner KI.
5. **Freigabe:** Jemand aus der Administration probiert die App aus und
   gibt sie frei oder schreibt dir, was noch fehlt.
6. **Fertig:** Die App erscheint im Dashboard für die Klassen oder Kurse,
   die du angegeben hast. Neue Versionen gehen denselben Weg. Bis zur
   Freigabe bleibt die bisherige Version in Betrieb.

Mit dem Hochladen bestätigst du, dass du alle Inhalte (Noten, Bilder,
Texte, Klänge) verwenden darfst. Mitgelieferte Bibliotheken müssen eine
freie Lizenz haben.

---

## Für die KI: Vorgaben

Du baust eine Lern-App für das Schul-Dashboard einer Schule. Halte dich
genau an diese Vorgaben. Bei Verstößen lehnt die Prüfung beim Hochladen das
Paket ab.

### Paket

Eine ZIP-Datei, im obersten Verzeichnis:

```
lernapp.json      Beschreibung der App (Pflicht)
index.html        Einstieg (oder wie unter "entry" angegeben)
…                 alle weiteren Dateien der App
LICENSES.txt      Lizenzen mitgelieferter Bibliotheken und Inhalte (falls vorhanden)
```

- Erlaubte Dateitypen: `html css js mjs json svg png jpg jpeg webp gif ico
  mp3 ogg wav m4a mid woff2 txt md`.
- Höchstens 20 MB insgesamt.
- Nur relative Pfade innerhalb des Pakets. Kein Build-Schritt auf dem
  Server: Was im Paket liegt, wird so ausgeliefert. Wenn du ein Framework
  oder einen Bundler verwendest, lade das fertige Ergebnis hoch.
- Bibliotheken (zum Beispiel für Notensatz oder Klang) gehören als Datei
  ins Paket, nie per CDN.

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
  "audience": ["klassenstufe:7", "klassenstufe:8"],
  "purpose": "Die App merkt sich, welche Intervalle du schon sicher erkennst, damit sie die anderen öfter übt.",
  "permissions": [],
  "teacher_view": []
}
```

| Feld | Bedeutung |
|---|---|
| `id` | Kleinbuchstaben, Ziffern, Bindestriche; 3–40 Zeichen; bleibt über alle Versionen gleich |
| `title`, `description` | kurz, auf Deutsch, Schüler:innen werden geduzt |
| `subject` | Fach, ausgeschrieben |
| `version` | `MAJOR.MINOR.PATCH`, bei jedem Hochladen höher |
| `level` | `0`, `1` oder `2` (siehe oben) |
| `entry` | die HTML-Datei, mit der die App startet |
| `audience` | `"public"` (nur Stufe 0, ohne Anmeldung), `"school"`, oder eine Liste aus `klassenstufe:7`, `klasse:7a`, `kurs:<Kursname>` |
| `purpose` | ab Stufe 1 Pflicht: ein Satz für Schüler:innen, wozu gespeichert wird |
| `permissions` | leer, oder `"microphone"` / `"midi"`, wenn die App das wirklich braucht; muss bei der Freigabe genehmigt werden |
| `teacher_view` | nur Stufe 2: die Zahlen, die Lehrkräfte sehen (siehe unten) |

### Technische Rahmenbedingungen

Die App läuft in einem eigenen Frame auf einer eigenen Adresse. Der Browser
setzt diese Regeln durch (Content Security Policy):

- Alles wird vom eigenen Paket geladen. Anfragen an andere Server
  scheitern, auch `fetch`, WebSockets, Schriften und Bilder.
- `fetch` auf eigene Dateien im Paket (zum Beispiel `aufgaben.json`)
  funktioniert.
- Inline-`<script>` und `<style>` sind erlaubt.
- Formulare werden nicht abgeschickt; behandle Eingaben in JavaScript.
- Keine nativen Dialoge (`alert`, `confirm`, `prompt`): Sie funktionieren im
  Frame nicht zuverlässig. Baue Rückmeldungen in die Seite ein.
- Mikrofon und MIDI nur mit Eintrag unter `permissions`. Audio verlässt das
  Gerät nicht.

### Gestaltung

- Sprache Deutsch, Schüler:innen werden geduzt.
- Muss am Handy (ab 360 px Breite), am Tablet und am Rechner funktionieren,
  mit Touch und mit Maus und Tastatur.
- Hell und dunkel: Richte dich nach `LernApp.ready()` (`theme`), außerhalb
  des Dashboards nach `prefers-color-scheme`.
- Ruhig: wenige Farben, große Schaltflächen, keine Animationen, die vom Üben
  ablenken. Schrift aus dem System (`system-ui`) oder als `woff2` im Paket.
- Ausreichender Kontrast und Bedienbarkeit per Tastatur.

### Die Schnittstelle zum Dashboard

Binde in jede HTML-Seite der App dieses Skript ein, vor deinem eigenen Code:

```html
<script src="/_lernapp/lernapp-1.js"></script>
```

Es stellt das Objekt `LernApp` bereit. Alle Methoden geben Promises zurück.

#### `LernApp.ready()` (alle Stufen)

```js
const info = await LernApp.ready();
// info = { level: 1, role: 'student', theme: 'dark', inDashboard: true }
```

- `role`: `'student'`, `'teacher'` oder `'guest'` (öffentliche App ohne
  Anmeldung).
- `theme`: `'light'` oder `'dark'`. Das Skript setzt außerdem
  `data-theme` auf `<html>`.
- `inDashboard`: `false`, wenn die App direkt oder lokal geöffnet wurde.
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

#### Außerhalb des Dashboards

Wird die App direkt oder lokal geöffnet, speichert `lernapp-1.js` im
`localStorage` des Browsers und `report()` gibt die Werte in der Konsole
aus. Die App muss sich dabei genauso verhalten wie im Dashboard.

### Testrahmen

Zum Ausprobieren gibt es eine einzelne Datei, `lernapp-test.html`, die das
Dashboard nachahmt: Rolle und Hell/Dunkel umschalten, gespeicherten Stand
ansehen und löschen, gemeldete Werte sehen. Lege sie neben den Ordner der
App und starte einen lokalen Webserver, zum Beispiel:

```
python3 -m http.server 8000
```

Dann `http://localhost:8000/lernapp-test.html?app=<ordner>` öffnen.

### Prüfliste vor dem Hochladen

- [ ] `lernapp.json` vollständig, `id` und `version` richtig
- [ ] keine Adressen anderer Server in HTML, CSS oder JavaScript (außer
      in Links `<a href>`)
- [ ] `lernapp-1.js` eingebunden, `LernApp.ready()` wird abgewartet
- [ ] ab Stufe 1: Stand mit `version`, keine Freitexte, keine Zeitstempel
- [ ] Stufe 2: nur deklarierte Zahlen
- [ ] funktioniert am Handy, hell und dunkel, im Testrahmen
- [ ] keine `alert`/`confirm`/`prompt`
- [ ] Lizenzen in `LICENSES.txt`

### Beispiel: kleinste App (Stufe 0)

```html
<!doctype html>
<html lang="de">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Kopfrechnen</title>
  <script src="/_lernapp/lernapp-1.js"></script>
  <style>
    :root { color-scheme: light dark; font-family: system-ui, sans-serif; }
    body { margin: 0; padding: 16px; }
    button { font-size: 1.2rem; padding: 12px 20px; }
  </style>
</head>
<body>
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
