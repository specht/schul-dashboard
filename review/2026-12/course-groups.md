# Plan: who is in which group (Religion, languages, Wahlfächer, mixed classes)

Status 2026-12-14: step 2 (data model, import) built; the rest a draft for
discussion.

## Why

Untis knows lessons and classes, not which students of a class go to which
group. The dashboard therefore puts every student of a class into every
lesson of that class, except where a list says otherwise. Reports:

- A 9c student sees Evangelische and Katholische Religion and Ethik, Latein
  and Französisch, Altgriechisch: every option running in parallel.
- A teacher of »WF Frz 9a/9b« finds no list of her course; it has the whole
  of 9a and 9b, and as an ordinary class lesson it is not under
  »Lerngruppen«.
- Upper-school students: Bio and Politics missing in their subject colours
  (fixed separately: subject codes), Politics possibly missing altogether
  (below).

The lists that exist are kept by hand in the data repository
(`kurswahl/wahlpflicht.yaml`, read at every data load). When a lesson's key
changes in Untis, its entry is skipped with a notice in the log and nobody
notices. In production (2026-12-14) three of six entries are skipped this
way: `Pol` (25 students), `WF Biol` (30), `WF La` (6); `WF Frz 9a/9b` has no
entry at all.

Klassenleitungen need the groups for the report cards (which Religion or
Ethik, which language), and students know best which lessons are theirs.

## Goal

- Group courses have a list of their students, kept in the database and
  changed in the dashboard. No file to edit, no restart to apply.
- The teachers of a group set and confirm its list; admins can do it for
  every group.
- Students say »meins« / »nicht meins« for group lessons in their timetable.
- Klassenleitungen see per student which groups they are in.
- A list never disappears silently when Untis renames a lesson.

## Which lessons are group courses

Found automatically, adjustable by admins:

- **In parallel:** lessons of the same class in the same slot (Religion,
  Ethik, second language, sport groups). Untis has them in the timetable
  anyway.
- **Across classes:** lessons with students from several classes (WF Frz
  9a/9b), outside 11/12.
- **Marked by hand:** admins can mark or unmark a lesson (for whatever the
  rules above get wrong).

11/12 stay with the Kurswahl from Untis (it has the students per course).

## Data (Neo4j)

- `(:CourseGroup {key, fach, klassen, lehrer, confirmed_at, confirmed_by})`,
  one per group course. `key` is the lesson key; `fach`, `klassen` and
  `lehrer` are kept so that a renamed lesson can be found again.
- `(:User)-[:IN_GROUP {by, at}]->(:CourseGroup)`: the members.
- `(:User)-[:GROUP_CLAIM {says: 'mine'|'not_mine', at}]->(:CourseGroup)`: a
  student's word, until the teacher has taken it over or declined it.
- **Renamed lessons:** at every data load, a group whose key is gone is
  matched to the new lesson with the same subject and teacher and
  overlapping classes. It moves over and is marked »bitte prüfen«; without a
  match it is listed for the admins as »Kurs nicht mehr im Stundenplan«.
  It is never dropped silently.

## Who sees what

Group membership in Religion and Ethik says something about a student's
religion, so it is treated as sensitive: visible to the student, the
group's teachers, the Klassenleitung and admins, **not to other students**
(check today's course lists and mailing lists for students). No
memberships in logs or mails beyond what is sent today.

## Pages

- **Teachers, the lesson page** (`/lessons/<key>`): »Wer ist in dieser
  Gruppe?«. Students of the classes as a checklist with search, what students
  said marked (»sagt: meins«), »Liste bestätigt«. Confirmed groups show up
  under »Lerngruppen« like the courses of 11/12.
- **Teachers, start page:** »Gruppen festlegen« under »Zu erledigen« for
  groups without a confirmed list, like the Schülerliste check.
- **Students, timetable:** a group lesson in the lesson dialog with »Das ist
  mein Kurs« / »Nicht mein Kurs«. A »nicht meins« hides the lesson from their
  own timetable at once (they are most likely right) and goes to the teacher
  as a proposal. A confirmed list wins over a student's word.
- **Klassenleitungen, the class page:** per student their groups (Religion
  / Ethik, languages, WF), per group whether the list is confirmed. Here for
  the report cards.
- **Admins:** all group courses with their state (offen, bestätigt,
  Widerspruch, bitte prüfen, Kurs nicht mehr im Stundenplan), editing every
  list, marking lessons as group courses.

## Before a list is set

Today's behaviour: all students of the classes, but the group marked as
»noch nicht festgelegt« for teachers. Pre-filled where the data knows more:

- **Languages:** the LUSD export has each student's languages (already read
  for the Bildungsgang): Latein, Französisch, Altgriechisch, Neugriechisch
  groups start with the students who have that language.
- **The current file:** `wahlpflicht.yaml` is read once into the database
  (the three stale keys matched by hand), then no longer read.

## Taking effect

At once in the web service (lesson pages, »Lerngruppen«, class pages). Then
in the background, debounced (about a minute after the last change):

- **Students' timetables:** the timetable bot reads the groups from the
  database and regenerates the affected students (`trigger_update`).
- **Mailing lists:** `mailing_lists.yaml` rewritten; the forwarder reads it
  again by itself.

No restart, nobody sees the restart page.

## Order

1. **Now, without code:** fix the three stale keys in `wahlpflicht.yaml` and
   decide about »WF Frz 9a/9b« (admin, data repository). Plus a small
   change: skipped entries shown on `/admin` instead of only a log notice.
2. Data model, reading the groups at data load (replacing the file), the
   import of the file, renamed lessons. Unit tests (matching renamed
   lessons, parallel-lesson detection) on example data.
3. Teachers' editing and confirming on the lesson page, »Lerngruppen«, admin
   overview. E2E: a teacher sets a group, a student of the class no longer
   has the lesson, another teacher cannot edit it.
4. Taking effect in the background (timetable bot, mailing lists).
5. Students' »meins« / »nicht meins«.
6. Klassenleitungen's view for the report cards, the to-do on the start
   page.

Example data: `src/example-data` needs parallel lessons (Religion/Ethik in
one class, a WF across two classes) for the tests; added in
`test/prepare_example_data.rb`, not in `src/example-data`.

## Open points

- Before a list is set: keep »everyone in the class« (today), or show the
  lesson to students as »Gruppe noch offen«?
- A student's »nicht meins«: hide at once (proposed), or only once the
  teacher agrees?
- Sensitivity of Religion: are today's course lists and mailing lists
  visible to students? If so, Religion groups need an exception.
- The report cards: do they read the groups (e.g. which Religion grade
  line), or is the view for Klassenleitungen enough?
- Rufname overrides were decided to live in the data repository
  (`student-data-review.md`, 2026-11-22). Move them to the database too,
  for one way of keeping such data?

## Progress

- 2026-12-14: groups in the database (`include/course_groups.rb`,
  `course_groups.rb`). The first start reads `wahlpflicht.yaml` and finds the
  current course for outdated names (same subject, a class in common, outside
  11/12; a split course gives each student to the part with their class);
  the web service writes it into the database once, afterwards the file is
  not read. A group whose course is renamed later goes to its successor at
  every data load (logged). Not yet: editing in the dashboard (step 3),
  parallel-lesson detection, the admins' overview.
