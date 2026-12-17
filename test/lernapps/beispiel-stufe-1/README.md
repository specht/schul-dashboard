# Einmaleins (Beispiel Stufe 1)

Dieselbe App wie das [Beispiel der Stufe 0](https://github.com/specht/lernapp-beispiel-stufe-0),
als Lern-App der Stufe 1 nach den
[Vorgaben für Lern-Apps](https://github.com/specht/schul-dashboard/blob/master/doc/Lern-Apps.md):
Sie speichert den Lernstand im Dashboard, nur die Schüler:in sieht ihn.

Was die Stufe dazubringt:

- `"level": 1` und `"purpose"` in `lernapp.json`,
- `LernApp.load()` beim Start und `LernApp.save(stand)` nach jeder Aufgabe
  (oft speichern ist in Ordnung, das Skript fasst zusammen),
- ein Stand mit `version`, den `lies()` Feld für Feld prüft, und ein
  Beispielstand unter `lernapp-tests/staende/`,
- `LernApp.reset()` hinter „Von vorn beginnen“, erst nach einer Rückfrage,
- der Vorname aus `LernApp.ready()` nur zur Begrüßung, nie gespeichert.

Auf der Plattform meldet `lernapp-1.js` die Person beim ersten Aufruf über
das Dashboard an. Lokal (`python3 -m http.server 8000` in diesem Ordner,
dann <http://localhost:8000/?lernapp-debug>) speichert es im Browser.
