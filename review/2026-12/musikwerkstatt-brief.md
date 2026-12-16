# Musikwerkstatt: Hinweise zur Anbindung an das Dashboard

> **Entwurf** (2026-12-16), noch nicht abgestimmt. Wird erst zusammen mit
> `lernapp-1.js` weitergegeben.

Für die KI, die an der Musikwerkstatt arbeitet. Maßgeblich sind die
allgemeinen Vorgaben für Lern-Apps:
<https://github.com/specht/schul-dashboard/blob/master/doc/Lern-Apps.md>,
Abschnitt „Für die KI“. Lies sie vollständig. Hier steht nur, was davon für
diese App besonders gilt.

Die App wird unter `https://app.gymnasiumsteglitz.de/musikwerkstatt/`
laufen, öffentlich, auf Stufe 1 („Privat gespeichert“): Wer angemeldet ist,
führt den Lernweg auf jedem Gerät weiter.

## Was schon passt

Nichts von anderen Servern, keine nativen Dialoge, kein Build-Schritt,
nur relative Pfade (sie läuft schon jetzt in einem Unterordner). So bleibt
es.

## Lizenzen

Die eingebetteten Daten in der HTML-Datei werden als REUSE-Snippets
ausgewiesen (`SPDX-SnippetBegin` … `SPDX-SnippetEnd` als Kommentar um den
Block), damit die App eine einzelne Datei bleiben kann:

- E-Piano-Samples aus FluidR3 GM (Frank Wen), über die MIDI.js-Soundfonts:
  `CC-BY-3.0`
- Leland, Atkinson Hyperlegible Next, Bricolage Grotesque: `OFL-1.1`
- das Gebäudezeichen der Schule: siehe „Zu klären“

## `lernapp.json`

```json
{
  "id": "musikwerkstatt",
  "title": "Musikwerkstatt",
  "description": "Noten, Rhythmus, Intervalle, Tonleitern und Harmonie üben.",
  "subject": "Musik",
  "version": "1.0.0",
  "level": 1,
  "entry": "index.html",
  "dir": "dist",
  "purpose": "Die App merkt sich deinen Lernweg in jedem Spiel, damit du auf jedem Gerät dort weitermachst, wo du aufgehört hast.",
  "starts": [
    { "id": "notennamen", "label": "Notennamen" },
    { "id": "rhythmus", "label": "Rhythmus" },
    { "id": "intervalle", "label": "Intervalle" },
    { "id": "tonleitern", "label": "Tonleitern" },
    { "id": "harmonie", "label": "Harmonie" },
    { "id": "quintenzirkel", "label": "Quintenzirkel füllen" }
  ],
  "permissions": []
}
```

Je Kategorie ein Einstieg, dazu die Spiele, die Lehrkräfte gezielt
freischalten wollen. Liste mit der Lehrkraft abstimmen.

## Speicher

Alle Schlüssel im `localStorage` beginnen künftig mit `musikwerkstatt.`
(statt `notenstudio.` und `notenstart-`). Findet die App beim Start noch
Schlüssel unter den alten Namen, übernimmt sie sie einmal und löscht die
alten.

**Über `LernApp.save()`**, ein Objekt (höchstens 100 KB, mit einem
durchgespielten Profil prüfen):

| Teil | bisher |
|---|---|
| `training` | `notenstudio.training.v1` |
| `learning` | `notenstudio.v2.learning` |
| `settings` | `…interval.settings`, `…v2.course.settings`, `…memory.options`, `…interval.determination`, `…scale.construction` |
| `seen` | `…scale.introduced.v4`, `…v1.interval.lessons` |

dazu `"version": 1`.

**Nur auf dem Gerät**, nie über die Schnittstelle:

- der Verlauf einzelner Versuche (bisher `notenstudio.v1.events`): enthält
  Zeitstempel und Antwortzeiten;
- die Runden mit eingegebenem Namen (bisher `notenstart-scores-v1`,
  `notenstudio.v1.interval.scores`);
- die zuletzt geöffnete Ansicht, Tonschalter, Farbmodus.

**Erste Anmeldung** auf einem Gerät, das schon Fortschritt hat, bei leerem
gespeichertem Stand: in der Seite anbieten, den Fortschritt dieses Geräts
zu übernehmen. Ist schon ein Stand gespeichert, gilt dieser.

„Spiel von vorne beginnen“ setzt nur den Lernweg dieses Spiels im Stand
zurück.

## Rolle und Einstieg

- `theme` aus `LernApp.ready()` als Startwert des Farbmodus.
- `start`: den Bereich oder das Spiel öffnen; ohne `start` wie bisher die
  zuletzt geöffnete Ansicht.
- Die Testleiste (Level überspringen, „Zum gespeicherten Stand“) nur bei
  `role: 'teacher'` und beim lokalen Testen, wenn die Lehrkraft zustimmt.

## Geräte

Die Abnahme auf iPhone, iPad und am Rechner aus der eigenen Roadmap ist
jetzt Pflicht, einschließlich Ton beim ersten Antippen und der breiten
Notenzeilen und Klaviaturen am Handy.

## Zu klären mit der Lehrkraft

- Welche Fassung geht in Betrieb: `dist/` oder die neue Gestaltung? Gehört
  `dynamik.html` dazu?
- Stufe 2: Sollen Lehrkräfte, die die App freischalten, den Fortschritt je
  Kategorie sehen (fünf Prozentwerte je Woche) oder je Freischaltung, ob
  ein Lernweg erledigt ist?
- Testleiste nur für Lehrkräfte?
- Das Gebäudezeichen der Schule: mit welcher Lizenzangabe darf es in der
  App bleiben?
