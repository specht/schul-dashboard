# Learning apps by teachers: a frame instead of free hosting

Status: proposal, nothing built (2026-12-01). Draft of the public spec page:
[doc/Lern-Apps.md](../../doc/Lern-Apps.md).

## Problem

With AI tools, teachers build small learning apps themselves (e.g. a trainer
for reading notes and intervals). They have little experience with hosting
and data protection and put the apps wherever it is easy: free hosters,
private servers, with CDNs, web fonts and sometimes their own logins. The
school does not know where students' data goes, apps vanish when a teacher
leaves, and every app that stores something would need its own data
protection review – which nobody writes.

Two apps in the dashboard already show the two sides:

- **Tipptrainer** (`include/typing.rb`): built in, for students with a role;
  a teacher sees the progress because it is support for one student. It
  stores numbers only (time, characters, errors per key), never what was
  typed, for the current school year. This is the model for what a teacher
  may see.
- **Altgriechisch-App**: an external app with its own server. The dashboard
  page `/agr_app` (role `can_manage_agr_app`) gets a short-lived JWT and
  shows, per student, practice counts for 1/7/28 days, in total and the
  **last activity**. Students are not told what their teacher sees, and a
  timestamp of the last activity is the kind of signal that invites using
  the app for checking up on people. Where and how the external server keeps
  its data is outside this repository.

## Goal

A place in the dashboard where teachers' apps run inside a small, fixed
frame. The frame, not each app, defines what can be stored and who sees
it. One description of the frame for the data protection records then
covers every app, and teachers (and their AIs) build to a published spec.

Non-goals: a general hosting service, apps with their own server logic,
apps calling AI services or other outside services, grading.

## Levels

| Level | Stores | Who sees it | Login |
|---|---|---|---|
| 0 – static | nothing, or only on the device (`localStorage`) | nobody | none needed; may be public |
| 1 – private progress | one JSON object per app and student, ≤ 100 KB | the student only | dashboard |
| 2 – teacher summary | level 1, plus a few declared numbers per week | the student and the teachers named at approval | dashboard |

Anything else (assignments set by teachers, several students together,
tests) is not self-service: it is built into the dashboard by maintainers,
as the Tipptrainer was.

Level 0 is the preferred case and the default. Level 2 is rare and approved
case by case.

## Architecture

### Hosting

- Apps are served by nginx from a **separate origin**, never under the
  dashboard's host name. A hole in an app's code then cannot touch dashboard
  sessions or cookies.
- Preferred: one subdomain per app, `<app>.apps.<school domain>` (wildcard
  DNS and a wildcard certificate, i.e. Let's Encrypt with a DNS-01
  challenge). Apps then cannot read each other's `localStorage` either.
- Fallback for the start: one host `apps.<school domain>/<app>/`. Apps share
  an origin; acceptable for level 0, and level 1/2 data does not live in the
  app's origin anyway (see the bridge).
- Files live under `internal/lernapps/<app>/<version>/` (not in the
  repository, not in `data/`); nginx serves the approved version only. Old
  versions are kept for a rollback.
- Every response carries a fixed CSP:

  ```
  default-src 'self'; script-src 'self' 'unsafe-inline' 'unsafe-eval';
  style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:;
  media-src 'self' data: blob:; font-src 'self' data:; connect-src 'self';
  form-action 'none'; frame-ancestors <dashboard origin>; base-uri 'none'
  ```

  `'unsafe-inline'`/`'unsafe-eval'` because AI-written code uses them and the
  origin is separate; what matters is that nothing can be loaded from or
  sent to another host. The app's own origin is static only (nginx answers
  GET/HEAD), so `connect-src 'self'` lets an app read its own JSON files and
  nothing else.
- `Permissions-Policy` off by default; microphone and MIDI only if the
  manifest asks and the approval grants it (music apps: pitch from singing,
  a keyboard over Web MIDI). Audio never leaves the device because of the
  CSP.

### The frame and the bridge

- A dashboard page `/lernapp/<app>` (new design, full screen as the
  Tipptrainer) embeds the app in an iframe and is the only thing that knows
  who is logged in.
- The app includes `/_lernapp/lernapp-1.js` (served by nginx on every app
  origin). It talks to the frame with `postMessage`; the frame checks
  `event.source === iframe.contentWindow` and the app's exact origin, and
  takes the app id from its own URL, never from the message.
- API for apps (details in the spec):
  - `LernApp.ready()` → `{ level, role: 'student'|'teacher'|'guest', theme: 'light'|'dark' }`
  - `LernApp.load()` / `LernApp.save(object)` / `LernApp.reset()` (level ≥ 1)
  - `LernApp.report({ key: number, … })` (level 2, declared keys only)
- No names, emails, classes or ids reach the app. (Open question: a first
  name for a greeting.)
- Outside the frame (opened directly, or locally while building) the script
  falls back to `localStorage`, so the app behaves the same. A test frame
  (`lernapp-test.html`, one file) simulates the dashboard locally: role,
  dark mode, the stored JSON, the reported numbers.
- `save()` calls are coalesced by the script (at most every few seconds,
  and once when the page is hidden).

### Server

- `POST /api/lernapp/<app>/load|save|reset|report`: user required, app
  approved and at the right level, audience check, then `parse_request_data`
  with lengths. `save` takes a JSON object ≤ 100 KB.
- Neo4j: `(:LernAppState {app, json, updated})-[:OF]->(:User)`;
  `(:LernAppReport {app, week, values})-[:OF]->(:User)`, one per ISO week,
  last value wins – no per-session timestamps by design.
- Retention: everything is deleted at the start of a new school year
  (`first_school_day`) and when a user is removed. Students can view (as
  JSON) and delete their data per app in their profile.
- Level 2 view: a page per app for the teachers named at approval (e.g. the
  teachers of the student's course in that subject, or one teacher for a
  support case). It shows the declared numbers per week – and the student
  sees exactly the same table with »Das sieht deine Lehrkraft«.

### Upload and approval

- `/lernapps` (teachers): upload a zip. An automatic check runs at once and
  reports in plain German, written so that a teacher can paste the result
  to their AI:
  - `lernapp.json` present and valid; `entry` exists
  - only allowed file types (html, css, js, mjs, json, svg, png, jpg, webp,
    gif, ico, mp3, ogg, wav, m4a, mid, woff2, txt, md), total ≤ 20 MB
  - no references to other hosts in `src`, `href` of stylesheets, `url()`,
    `import`, `fetch`/`XMLHttpRequest`/`WebSocket` (links to other sites in
    `<a href>` are allowed and listed for the reviewer)
  - level 2: `teacher_view` keys declared with labels
- Status: eingereicht → freigegeben / zurückgegeben (with a note). A new
  version goes through the same steps; the approved one stays live until
  then.
- A new role `can_approve_lernapps` approves. Checklist for the reviewer:
  the check report, a try-out in the preview, the purpose text for
  level 1/2 (shown to students), requested permissions, audience,
  licenses of included libraries and material.
- App list in the dashboard for each audience (all, grades, classes,
  courses); level 0 apps marked public also work without a login.

## Organisation (not code)

- A decision of the school (e.g. Gesamtkonferenz) that data from learning
  apps is not used for grading. Level 2 exists for support, and students
  and parents are told what the teacher sees.
- The school's data protection officer: one entry in the records of
  processing for the platform (levels and data categories as above), plus a
  short information text for students and parents.
- Who maintains an app when its author leaves: it stays as it is, the
  approving person may withdraw it when it breaks.

## Existing apps

- **Tipptrainer**: stays built in. Later perhaps the student's view gets the
  same »Das sieht deine Lehrkraft« box.
- **Altgriechisch-App**: talk to its author first. Either reduce the
  teacher view to coarse weekly numbers (no »last activity«) and tell
  students, or move the app onto the frame as level 2 if its logic can run
  in the browser.

## Phases

1. **Level 0** – app host with CSP (nginx, config.rb optional setting, output
   byte-identical without it), upload with checks, approval, app list,
   `lernapp-1.js` (local storage only), test frame, spec page. Pilot: the
   music trainer.
2. **Level 1** – the bridge, the store, profile page »Meine Lern-App-Daten«,
   deletion at the start of the school year.
3. **Level 2** – reports, teacher view, the Altgriechisch decision.

Tests per phase (AGENTS.md): unit tests for the package check and the
manifest; E2E for upload, approval, app list, the bridge (an example app in
`test/e2e/fixtures/`), the CSP headers, and that nothing of level 1 is
visible to teachers.

## Open questions

1. Domain: a wildcard subdomain under the school's domain possible (DNS
   provider with API for DNS-01)? Otherwise start with one app host.
2. Who approves – only the maintainer, or a small group with the new role?
3. Zip upload only, or also a git repository?
4. Does an app get the student's first name (greeting), or nothing at all?
5. Level 0 apps public without login – by default, or only on request?
6. Level 2: who may be named as viewers (course teachers, Klassenleitung,
   one named teacher)?
7. Microphone and MIDI: allowed at all, per app on request?
8. Generic for other schools using the dashboard (host names in `env.rb`)
   – yes, as everything else.

## Risks

- Support load: teachers asking for help with their AI's code. The spec
  and the check messages have to carry most of it.
- Abandoned apps that break in a new browser: withdraw, don't fix.
- Copyright of material in apps (sheet music, pictures): the teacher
  confirms the rights at upload.
- `'unsafe-inline'`: contained by the separate origin and the CSP; an app
  can only harm itself.
