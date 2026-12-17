# Einmaleins (Beispiel Stufe 2)

Dieselbe App wie das [Beispiel der Stufe 1](https://github.com/specht/lernapp-beispiel-stufe-1),
als Lern-App der Stufe 2 nach den
[Vorgaben für Lern-Apps](https://github.com/specht/schul-dashboard/blob/master/doc/Lern-Apps.md):
Sie speichert den Lernstand im Dashboard, und die Lehrkräfte, die die App
freigeschaltet haben, sehen ein paar Zahlen dazu.

Was die Stufe dazubringt:

- `"level": 2` in `lernapp.json`, dazu `teacher_view` (was Lehrkräfte je
  Woche sehen: richtige Antworten und die Reihen als Raster) und `results`
  (was die Lehrkraft einer Freischaltung sieht: richtige Antworten, als
  gemeinsames Ziel mit `class_total`),
- `LernApp.report()` nach jeder Aufgabe mit den Werten der laufenden Woche,
  aus dem eigenen Stand ausgerechnet (oft melden ist in Ordnung, es gilt
  der letzte Wert der Woche),
- wird die App über eine Freischaltung geöffnet (`info.assignment`), zeigt
  sie die Aufgabe („Löse 10 Aufgaben richtig“) mit Fortschritt, merkt sich
  den Fortschritt im Stand unter `info.assignment.id` und meldet ihn mit
  `LernApp.result()`, erledigt ab 10,
- die Summe der Gruppe (`info.assignment.class_totals`) als gemeinsames
  Ziel, nie als Vergleich.

Was die Lehrkraft sieht, zeigt das Dashboard unter „Lern-Apps“ →
„Freigeschaltet“ → „Rückmeldungen“; die Schüler:in sieht dort ihre eigene
Zeile.

Lokal (`python3 -m http.server 8000` in diesem Ordner, dann
<http://localhost:8000/?lernapp-debug>) speichert die App im Browser und
schreibt, was sie melden würde, in die Konsole. In der Leiste oben stellst
du „über Freischaltung“ ein, um die Aufgabe zu sehen.
