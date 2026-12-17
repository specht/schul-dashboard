# Einmaleins (Beispiel Stufe 0)

Eine kleine Lern-App nach den Vorgaben in
[doc/Lern-Apps.md](../../../doc/Lern-Apps.md), als Beispiel für die
Stufe 0: Sie speichert nichts im Dashboard, ihre beste Serie bleibt im
Browser (`localStorage`).

Daran zu sehen:

- `lernapp.json` mit Einstiegen (`starts`) und einer Einstellung (`settings`),
- `LernApp.ready()` zuerst, dann `info.start` und `info.settings`,
- ein Stand mit `version` und ein Beispielstand unter
  `lernapp-tests/staende/`,
- hell und dunkel über `data-theme`, Handy bis Rechner,
- Lizenzangaben nach REUSE.

Lokal ausprobieren: in diesem Ordner `python3 -m http.server 8000`, dann
<http://localhost:8000/?lernapp-debug> öffnen.

Die Beispiele der Stufen 1 und 2 sind dieselbe App, jeweils mit dem, was
die Stufe dazu bringt.
