# Einmaleins (Beispiel Stufe 0)

Eine kleine Lern-App nach den
[Vorgaben für Lern-Apps](https://github.com/specht/schul-dashboard/blob/master/doc/Lern-Apps.md)
des Schul-Dashboards, als Beispiel für die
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

Die Beispiele der [Stufe 1](https://github.com/specht/lernapp-beispiel-stufe-1)
und der [Stufe 2](https://github.com/specht/lernapp-beispiel-stufe-2) sind
dieselbe App, jeweils mit dem, was die Stufe dazubringt.
