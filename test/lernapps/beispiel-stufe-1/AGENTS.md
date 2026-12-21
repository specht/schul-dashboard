# Lern-App für das Schul-Dashboard

Diese App folgt den Vorgaben unter https://github.com/specht/schul-dashboard/blob/master/doc/Lern-Apps.md.
Die Anleitung wird weiterentwickelt: Lies sie zu Beginn jeder Arbeit neu von
dieser Adresse, nicht aus dem Gedächtnis. Unter »Änderungen an diesen
Vorgaben« steht, was neu ist; übernimm alles nach dem Stand unten, lade
_lernapp/lernapp-1.js neu herunter und trag dann das neue Datum ein.

Stand der Anleitung: 2026-12-21

Kurz:

- Nur statische Dateien, nichts von anderen Servern, keine Daten nach außen.
- Alles mitliefern, jede Datei mit Lizenz nach REUSE; `reuse lint` muss passen.
- Nur relative Pfade; läuft auch in einem Unterordner.
- _lernapp/lernapp-1.js relativ im <head> einbinden, LernApp.ready() zuerst
  abwarten.
- Start ohne Flackern: erste Ansicht sofort in ihrer endgültigen Größe,
  kein Ladehinweis, der wieder verschwindet; Großes erst bei Bedarf laden.
- Keine Cookies, keine Service Worker.
- Speichern nur über LernApp.save(), keine Namen, keine Versuche mit Zeitpunkten.
- Nie nach Namen fragen; den Vornamen aus LernApp.ready() nur anzeigen.
- Fehler melden nur über LernApp.feedback() (eigenes Formular oder das der
  Plattform), nie per Mail, Formulardienst oder eigenem Server.
- Programmfehler meldet die Plattform selbst (ohne Namen): nie Namen,
  Antworten oder Eingaben in Fehlermeldungen schreiben.
- Muss auch ohne Dashboard laufen (anderer Server, ohne Anmeldung).
- Deutsch, du-Form, hell und dunkel; Pflicht: Handy, Tablet und Rechner.
- Gestaltung frei, aber nie mit dem Dashboard zu verwechseln: passend zum
  Dashboard gestaltet, dann Navigation in der eigenen Fläche; mit Leiste
  links oder unten, dann eigene Farben und Name der App in der Leiste.
  Nie nach Zugangsdaten fragen.
- Alte Stände immer laden und umwandeln; je Stand-version ein Beispiel
  unter lernapp-tests/staende/, nie löschen.
- Pushen (Branch oder Tag, wie die Lehrkraft es will; das Dashboard prüft
  jeden), dann https://dashboard.gymnasiumsteglitz.de/lernapps/<id>/status.json
  lesen (<id> ist die Adresse der App im Dashboard) und gemeldete Fehler
  beheben. Veröffentlichen tut die Lehrkraft im Dashboard, nicht die KI.
