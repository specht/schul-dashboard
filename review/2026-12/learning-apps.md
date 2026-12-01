# Learning apps by teachers: a fixed frame instead of free hosting

Status: proposal, nothing built (2026-12-01). Draft of the public spec page
for teachers and their AIs: [doc/Lern-Apps.md](../../doc/Lern-Apps.md).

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

A place where teachers' apps run under fixed rules. The platform, not each
app, defines what can be stored and who sees it. One description of the
platform for the data protection records then covers every app, and
teachers (and their AIs) build and deploy to a published spec.

Non-goals: a general hosting service, apps with their own server logic,
apps calling AI services or other outside services, grading.

## Decisions (maintainer, 2026-12-01)

- **Apps are linked, not embedded.** They run on their own domain, full
  screen, with their own address; login comes from the dashboard through a
  token scoped to one app (see »Login«). No iframe: microphone, MIDI,
  fullscreen and audio work as on any page.
- **Delivery through git.** A teacher registers a repository once; a version
  is a git tag. No zip upload.
- **Deployment is documented** in the spec page so that a teacher's AI agent
  can build, check and publish an app on its own, up to the approval.

## Decisions (maintainer, 2026-12-02)

- **Domain:** `<id>.app.gymnasiumsteglitz.de` (wildcard), if the hardening
  below is done first; otherwise a separate registrable domain.
- **Finding apps:** teachers attach approved apps to their courses or to a
  single lesson, so students find them where they look anyway. The app's
  own link works as well, on its own.

## Levels

| Level | Stores | Who sees it | Login |
|---|---|---|---|
| 0 – static | nothing, or only on the device (`localStorage`) | nobody | none |
| 1 – private progress | one JSON object per app and student, ≤ 100 KB | the student only | dashboard |
| 2 – teacher summary | level 1, plus up to 5 declared numbers per week | the student and the teachers named at approval | dashboard |

Anything else (assignments set by teachers, several students together,
tests) is not self-service: it is built into the dashboard by maintainers,
as the Tipptrainer was.

Level 0 is the preferred case and the default. Level 2 is rare and approved
case by case.

## Architecture

### Hosting

- Apps are served by nginx, one subdomain per app: `<id>.<app domain>`,
  never under the dashboard's host name. Each app is its own origin, so
  apps cannot read each other's storage or the dashboard's.
- `<app domain>` is `app.gymnasiumsteglitz.de`. **Before the start** the app
  hosts and the dashboard keep their cookies apart (details kept locally);
  if that is not possible, a separate registrable domain instead.
- A wildcard certificate for `*.app.gymnasiumsteglitz.de` (Let's Encrypt,
  DNS-01 through the DNS provider's API – not the provider's control panel).
- Files: `internal/lernapps/<id>/<sha>/` (not in the repository, not in
  `data/`). nginx serves the approved commit only; earlier approved commits
  stay for a rollback. A preview of a checked, not yet approved commit at
  `https://<id>.<app domain>/_vorschau/<random>/`.
- All files of an app are readable by anyone who knows the address – the
  login only guards the stored data. The spec says so (no solutions, no
  personal data in the code).
- Every response carries a fixed CSP:

  ```
  default-src 'self'; script-src 'self' 'unsafe-inline' 'unsafe-eval';
  style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:;
  media-src 'self' data: blob:; font-src 'self' data:;
  connect-src 'self' https://<dashboard host>; form-action 'none';
  frame-ancestors 'none'; base-uri 'none'
  ```

  `'unsafe-inline'`/`'unsafe-eval'` because AI-written code uses them and the
  origin is separate; what matters is that nothing can be loaded from or
  sent to another host. The app's own origin is static only (nginx answers
  GET/HEAD); the dashboard host only answers the learning-app endpoints for
  that app (see below).
- `Permissions-Policy`: microphone and MIDI only if the manifest asks and
  the approval grants it (music apps: pitch from singing, a keyboard over
  Web MIDI). Audio never leaves the device because of the CSP.
- `/_lernapp/lernapp-1.js` is served by nginx on every app host from the
  dashboard repository (the platform's copy wins over one in the app).

### Login (levels 1 and 2)

1. `lernapp-1.js` has no token: it sends the browser to
   `https://<dashboard>/lernapp/login?app=<id>`.
2. The dashboard requires a login (as any page), checks the app is approved
   and at level ≥ 1, and redirects to the app's registered origin only (no
   open redirect) with `#lernapp_token=…&theme=dark&role=student`. The
   script keeps the address the person came with (path and `?start=…`) and
   returns there.
3. The script removes the fragment (`history.replaceState`), keeps the token
   in `sessionStorage` and uses it as `Authorization: Bearer` for the API.
   On 401 it starts again at 1.

The token is random (`RandomTag`), stored with user, app and expiry (12 h),
valid only for that app's endpoints, and carries no name or email. Logging
out of the dashboard deletes the user's tokens.

### API

- `GET|PUT|DELETE https://<dashboard>/api/lernapp/v1/state`,
  `PUT …/v1/report` (level 2).
- Authentication by the bearer token only; these routes never read cookies,
  so cross-site requests are safe. CORS: `Access-Control-Allow-Origin` is
  exactly the token's app origin, no credentials. The `before '*'` origin
  check gets an exception for these routes (bearer, not cookie).
- `PUT state`: a JSON object ≤ 100 KB. `PUT report`: numbers for the keys
  declared in the manifest, nothing else.
- Neo4j: `(:LernAppState {app, json, updated})-[:OF]->(:User)`;
  `(:LernAppReport {app, week, values})-[:OF]->(:User)`, one per ISO week,
  last value wins – no per-session timestamps by design.
- Retention: everything is deleted at the start of a new school year
  (`first_school_day`) and when a user is removed. Students can view (as
  JSON) and delete their data per app in their profile.
- Level 2 view: a teacher sees the declared numbers per week for the
  students of the courses they attached the app to – nothing for anyone
  else, and only for apps approved at level 2. The student sees exactly the
  same table with »Das sieht deine Lehrkraft« and the teacher's name.

### Delivery through git

- A teacher registers an app once in the dashboard (`/lernapps`): id,
  repository URL (https, public, on an allowed host: Codeberg, GitHub,
  GitLab), and for level 0 whether it may be opened without a login.
  Private repositories: open question.
- **Check:** for every new commit on the default branch and every new tag
  `v*`. The dashboard polls registered repositories (every 10 minutes), and
  `POST /api/lernapp/<id>/fetch` (no login, rate-limited to once a minute,
  fetches only the registered repository) lets an agent trigger it right
  after a push.
- **Fetching** (server side, untrusted content): `git init --bare` in a
  temporary directory, `git fetch --depth 1 <url> <ref>` with
  `system('git', …)` arguments, no submodules, no LFS, size limit; then
  `git archive <sha>` and extract. Reject symlinks, hard links and files
  outside the allowed types – nginx would otherwise serve whatever a
  symlink points to.
- **Checks** (plain German messages, written so a teacher can paste them to
  their AI):
  - `lernapp.json` valid; `entry` exists; tag equals `v` + `version`
  - only allowed file types (html, css, js, mjs, json, svg, png, jpg, webp,
    gif, ico, mp3, ogg, wav, m4a, mid, woff2, txt, md), total ≤ 20 MB
  - no references to other hosts in `src`, stylesheet `href`, `url()`,
    `import`, `fetch`/`XMLHttpRequest`/`WebSocket`, except the dashboard API
    through `lernapp-1.js` (links in `<a href>` are allowed and listed for
    the reviewer)
  - `lernapp-1.js` included when level ≥ 1
  - level 2: `teacher_view` keys declared with labels
- **Status for agents:** `https://<dashboard>/lernapps/<id>/status.json`
  (public: id, latest commit, its check result, tags with status, live
  version, preview URL of the latest checked tag – nothing personal).
- **Submission** is the tag: a tag that passes the check is »eingereicht«.
  The approver approves exactly that commit; later pushes never go live by
  themselves. Rollback: the approver switches back to an earlier approved
  commit.
- A new role `can_approve_lernapps`. Checklist for the reviewer: the check
  report, a try-out in the preview, the purpose text for level 1/2 (shown to
  students), requested permissions, audience, licenses of included
  libraries and material.

### The link for teachers

`https://<dashboard>/lernapps/anleitung.md` serves `doc/Lern-Apps.md` with
the school's real addresses filled in (dashboard host, app domain). That is
the one link a teacher gives their AI. A short `AGENTS.md` for app
repositories (template in the spec) points agents there.

### Finding apps

Approved apps belong to the school, not to their author: every teacher can
use every approved app (the music trainer for all music courses).

- **Direct link:** `https://<id>.app.gymnasiumsteglitz.de/` always works –
  bookmarks, chat messages, Nextcloud, a QR code on the board. Level 0
  without a login (unless restricted), level ≥ 1 through the login
  redirect and back.
- **Attached to a course:** a teacher attaches an app to one of their
  courses (`lesson_key`). Students of the course see it in the lesson sheet
  (a row »Lern-Apps« below the lesson's information) and on the course's
  page; teachers of the course see who attached it.
- **Attached to a lesson:** in the lesson information of a date (next to
  Stundenthema and Hausaufgaben), a teacher picks an app, optionally with a
  start point. It shows in that lesson's sheet and with the homework.
- **Start points:** an app may declare named starting points in its
  manifest (`"starts": [{ "id": "terzen", "label": "Nur Terzen" }]`); the
  link is `…/?start=terzen`, `LernApp.ready()` returns `start`. Teachers pick
  from the labels, so a lesson can link »Intervalle hören: nur Terzen«.
- **Lern-Apps page** in the dashboard: the apps of one's own courses first,
  then all approved apps by subject.
- Attaching is only for finding: whether someone may open the app does not
  depend on it (except the level 2 teacher view, see API).

## Organisation (not code)

- A decision of the school (e.g. Gesamtkonferenz) that data from learning
  apps is not used for grading. Level 2 exists for support, and students
  and parents are told what the teacher sees.
- The school's data protection officer: one entry in the records of
  processing for the platform (levels and data categories as above), plus a
  short information text for students and parents.
- Teachers need an account at a git host. Codeberg (EU, non-profit) as the
  recommendation, GitHub allowed.
- When an author leaves: the app stays as it is; the approving person may
  withdraw it when it breaks.

## Existing apps

- **Tipptrainer**: stays built in. Later perhaps the student's view gets the
  same »Das sieht deine Lehrkraft« box.
- **Altgriechisch-App**: talk to its author first. Either reduce the
  teacher view to coarse weekly numbers (no »last activity«) and tell
  students, or move the app onto the platform as level 2 if its logic can
  run in the browser.

## Phases

0. **Before anything else** – keeping the cookies apart (kept locally), with
   its own tests and a deploy.
1. **Level 0** – app domain and nginx with CSP (`config.rb` optional setting,
   output byte-identical without it), registration, git fetch with checks,
   `status.json`, preview, approval, attaching to courses and lessons with
   start points, the Lern-Apps page, `lernapp-1.js` (local mode only),
   `anleitung.md`. Pilot: the music trainer.
2. **Level 1** – login flow, token, API, profile page »Meine
   Lern-App-Daten«, deletion at the start of the school year.
3. **Level 2** – reports, teacher view, the Altgriechisch decision.

Tests per phase (AGENTS.md): unit tests for the manifest and the package
check (symlinks, file types, outside hosts); E2E for registration, check,
approval, attaching to a course and a lesson (the student sees it in the
lesson sheet, with the start point), the Lern-Apps page, the login redirect
(back to the address with `?start=`) (only to the registered origin), the
API with and without a token, CORS, the CSP headers, and that nothing of
level 1 is visible to teachers. An example app as a local bare repository in
the test stack, so the tests never fetch from the internet.

## Open questions

1. The wildcard certificate: does the DNS provider's API work for DNS-01
   (and who sets it up)?
2. Who approves – only the maintainer, or a small group with the new role?
3. Private repositories (with a read-only token stored in the dashboard), or
   public only?
4. Does an app get the student's first name (greeting), or nothing at all?
5. Level 0 apps public without login – by default, or only on request?
6. Level 2: is »teachers of the courses that attached the app« right, or
   also Klassenleitung, or one named teacher for support cases?
7. Microphone and MIDI: allowed at all, per app on request?

## Risks

- Support load: teachers asking for help with their AI's code. The spec,
  the check messages and `status.json` have to carry most of it.
- Abandoned apps that break in a new browser: withdraw, don't fix.
- Copyright of material in apps (sheet music, pictures): the teacher
  confirms the rights at registration; public repositories make it visible.
- Fetching untrusted repositories on the server: done as described above,
  covered by unit tests.
- `'unsafe-inline'`: contained by the separate domain and the CSP; an app
  can only harm itself.
