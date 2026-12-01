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
- **Content and licenses:** everything an app uses is bundled in its
  repository, every file with its license; only licenses that allow
  publishing (see »Content and licenses«).
- **The external content rule is ours to enforce and test:** not left to
  the teacher or their AI – checked statically, in a browser without
  network before approval, by the CSP in operation, and covered by the
  dashboard's own tests (see »Enforcement«).

## Levels

| Level | Stores | Who sees it | Login |
|---|---|---|---|
| 0 – static | nothing, or only on the device (`localStorage`) | nobody | none |
| 1 – private progress | one JSON object per app and student, ≤ 100 KB | the student only | dashboard |
| 2 – teacher summary | level 1, plus up to 5 declared numbers per week | the student and the teachers of the courses the app is attached to | dashboard |

Anything else (assignments set by teachers, several students together,
tests) is not self-service: it is built into the dashboard by maintainers,
as the Tipptrainer was.

Level 0 is the preferred case and the default. Level 2 is rare and approved
case by case.

### Tier definitions (the same words everywhere)

One definition, used verbatim in the spec, the dashboard, the app's info
panel, the public register and the parents' text:

| | Stufe 0: »Bleibt auf dem Gerät« | Stufe 1: »Privat gespeichert« | Stufe 2: »Mit Überblick für die Lehrkraft« |
|---|---|---|---|
| icon (Tabler) | `ti-device-laptop` | `ti-lock` | `ti-eye` |
| stored | nothing, or on the device | the app's progress, in the dashboard | as 1, plus up to 5 numbers per week |
| who sees it | nobody | only the student | the student and the teachers of the courses the app is attached to |
| login | no (unless restricted) | yes | yes |
| how long | as long as the device keeps it | until the end of the school year | until the end of the school year |
| deleting | in the browser | the student, any time, per app | the student (progress); the numbers with the school year |
| approval | standard | standard, with purpose sentence | case by case, purpose and numbers checked |

Never, at any tier: names or other personal data in the app, content
loaded from or sent to other servers, use for grading.

Changing the tier: a new version at a higher tier needs a new approval;
students see a one-time notice when they next open the app, and level 2
numbers count only from the week of that approval. A lower tier deletes what
the higher one stored.

### Communication

- **Students:**
  - the tier's icon and name on every app card and in the lesson sheet row;
  - an info button rendered by `lernapp-1.js` in every app (not by the app,
    so it looks the same everywhere and cannot be left out; an app may place
    it with `<div data-lernapp-info>`, the reviewer checks it is visible):
    tier, purpose sentence, at level 2 the numbers and who sees them (as a role – no names inside an app; names only in the dashboard), a link
    to »Meine Lern-App-Daten«, download and load of one's own progress;
  - level 2: a one-time notice on first opening, »Deine Lehrkraft sieht: …«,
    confirmed with »Verstanden« (stored with the account, as the problem
    report hint);
  - profile: »Meine Lern-App-Daten«, per app the tier, the stored JSON, the
    reported numbers, »Löschen«.
- **Parents** (no dashboard account): a public page
  `https://<dashboard>/lernapps/info` with the tiers in plain words, and a
  public **register of all approved apps** (title, subject, tier, purpose,
  level 2 numbers, source repository, license, approved since). A text block
  for the Elternbrief and the school website points there.
- **Teachers:** the spec page; the registration form shows the tier table;
  attaching a level 2 app to a course says »Du siehst ab dieser Woche … für
  die Schüler:innen dieses Kurses. Sie sehen dasselbe.«
- **Data protection officer:** the register is also the list of processing
  per app; the platform's entry in the records refers to it.

## Continuity: a foundation, not a lock-in

An app must outlive the dashboard, its author's time at the school and the
platform itself. The design keeps every piece portable:

- **Code:** in the author's public repository, never only on our server.
  The author's own work is under an open license (MIT or EUPL for code,
  CC BY or CC BY-SA for material), so the school may keep the approved
  version running after the author leaves and anyone may continue it.
  Everything else in the app is bundled with its license (see »Content and
  licenses«), so a copy of the repository is complete on its own.
- **Standard web only:** static files, no build step on our side, no
  dashboard-specific formats. The app's stored state is the app's own JSON.
- **The interface is small and open:** `lernapp-1.js` and the spec are
  published under MIT and CC BY (the dashboard itself is GPL-3.0; apps that
  include the script must not be bound by that). Another school running the
  dashboard, or any other system, can provide the same four functions.
- **Without the dashboard the app still works:** the repository carries a
  copy of `lernapp-1.js`; served anywhere else (Codeberg Pages, GitHub Pages,
  any web server, a USB stick) it runs in local mode – progress in the
  browser, no login, no teacher view. The check rejects apps that do not
  work without the dashboard (they must not depend on `load()` returning a
  stored state).
- **Data goes with the student:** the info panel offers »Stand
  herunterladen« (the JSON) and »Stand laden« in every mode, so progress can
  move from the dashboard to a self-hosted copy and back.
- **If an app is withdrawn or the platform ends:** an announcement at least
  until the end of the school year; students download their progress; the
  register is published as a last list (app, repository, approved commit);
  app addresses redirect to a new home where one exists; then everything
  stored is deleted.
- **If the author leaves:** the app stays as approved. Someone else may take
  it over (fork, registered by the approver under the same id).

The spec page states this for teachers in plain words (»Was bleibt, wenn
…«), so nobody builds on the platform without knowing the way out.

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
- **Checks:** static, licenses, and a run in a browser (see »Content and
  licenses« and »Enforcement« below). Messages in plain German, each with
  file and line where possible, written so a teacher can paste them to
  their AI. A commit passes only if all three pass.
- **Status for agents:** `https://<dashboard>/lernapps/<id>/status.json`
  (public: id, latest commit, its check result, tags with status, live
  version, preview URL of the latest checked tag – nothing personal).
- **Submission** is the tag: a tag that passes the check is »eingereicht«.
  The approver approves exactly that commit; later pushes never go live by
  themselves. Rollback: the approver switches back to an earlier approved
  commit.
- A new role `can_approve_lernapps`. Checklist for the reviewer: the check
  report, a try-out in the preview, the purpose text for level 1/2 (shown to
  students), requested permissions, audience, spot checks of the license
  information (does a library file carry the license stated; is a sheet
  music edition, not only the composition, free), the screenshots of the
  browser run.

### Content and licenses

Everything an app uses lies in its repository – libraries, fonts, pictures,
sounds, sheet music, texts, exercises – and every file says under which
license it is. App files are reachable by anyone who knows the address, so
everything in an app is effectively published.

- **Format: REUSE** (FSFE, <https://reuse.software>), an existing standard
  that AI tools know: license texts in `LICENSES/<SPDX-ID>.txt`, and per file
  `SPDX-License-Identifier` and `SPDX-FileCopyrightText` – as a header in
  text files or in `REUSE.toml` for whole folders and binary files. No format
  of our own.
- **Allowed licenses** (SPDX identifiers, list kept in the dashboard):
  - code: OSI-approved licenses (MIT, BSD, Apache-2.0, MPL-2.0, EUPL-1.2,
    LGPL/GPL, …);
  - fonts: OFL-1.1 and the above;
  - material: CC0-1.0, CC-BY-4.0, CC-BY-SA-4.0 (and their 3.0 versions);
    public domain as `LicenseRef-PublicDomain` with a source;
  - the author's own work: one of the above, chosen at registration.
  - Not allowed: anything without a license, »all rights reserved«,
    licenses that forbid publishing. NC/ND variants: open question.
- **Not allowed regardless of a license note:** material from textbooks and
  workbooks, scans, pictures found online without a license, recordings
  from streaming services. Classroom use does not cover publishing on the
  web.
- **Sources:** for third-party material `SPDX-FileCopyrightText` names the
  author, and a comment or `REUSE.toml` entry the source URL (text only,
  never loaded).
- **Checked automatically:** `reuse lint` passes; every identifier is on the
  allowed list; `LICENSE` names the author's own license; known libraries
  (by their header comment) carry the license they state. The reviewer
  spot-checks the rest.
- **Shown:** the public register lists each app's licenses; the info
  button links to a generated page of credits (from the REUSE data), so
  attribution required by CC BY is visible in the app itself.

### Enforcement of the external content rule

The rule »everything from the app's own address, nothing to other
servers« is enforced by the platform in three layers, plus tests that keep
them working. None of them relies on the teacher or their AI.

1. **Static check** of the commit: `lernapp.json` valid, `entry` exists, tag
   equals `v` + `version`; only allowed file types (html, css, js, mjs, json,
   svg, png, jpg, webp, gif, ico, mp3, ogg, wav, m4a, mid, woff2, txt, md),
   ≤ 20 MB; no symlinks; no references to other hosts in `src`, stylesheet
   `href`, `url()`, `@import`, `import`, `fetch`/`XMLHttpRequest`/
   `WebSocket`/`EventSource`, `<meta http-equiv>`, `<base>`, `srcset`,
   SVG `href` (links in `<a href>` are allowed and listed for the reviewer);
   `lernapp-1.js` included when level ≥ 1; level 2 keys declared.
2. **Run in a browser without network** before a commit can be submitted:
   headless Chromium (Playwright, as in the test stack) in a container
   started with `--network none`, the app served inside the same container
   by a static server with exactly the production headers (CSP,
   Permissions-Policy). It opens the entry and every start point, on a
   phone and a desktop viewport, light and dark, waits until idle, and
   records:
   - every request to another origin (attempted – nothing can leave),
   - CSP violations (`securitypolicyviolation` events),
   - uncaught JavaScript errors, native dialogs, a missing info button.
   Any of them fails the check. Screenshots (four) go to the reviewer and
   the preview page. Static analysis cannot see addresses put together at
   runtime; this run can.
3. **CSP in operation**, the hard boundary: even an app that passed both
   checks cannot load from or send to another server. Violations are
   reported (`report-to`) to `https://<dashboard>/api/lernapp/csp-report`,
   stored per app as counts with the blocked origin – no IP address, no
   user. The approver sees them on the app's page; repeated violations mark
   the app for review.
4. **The dashboard's own tests** (AGENTS.md, test stack only), so the
   enforcement cannot break unnoticed:
   - unit tests for the static check, one case per kind of reference above,
     plus symlinks, file types and REUSE/license cases;
   - E2E with a fixture app that tries every way out – script, stylesheet,
     font, image, media, `fetch`, `XMLHttpRequest`, WebSocket, `sendBeacon`,
     form post, `<iframe>`, a prefetch link – and asserts each is blocked,
     reported, and fails the browser run; plus a navigation to another site
     without a click (`location = …`, `window.open` with data in the URL),
     which CSP cannot block and the browser run must catch;
   - E2E that every response of the app host carries the headers (including
     404, `/_lernapp/`, the preview), and that a teacher-supplied
     `_lernapp/lernapp-1.js` is never served instead of the platform's.
5. **After changes to the platform** (CSP, `lernapp-1.js`, the checker), the
   browser run is repeated for every live app; failures are listed for the
   approver before the change is deployed.

Navigations to other sites (`<a href>`, `window.open`, `location`) cannot
be prevented by CSP. They are allowed for links the student clicks; a
navigation without a click fails the browser run; the static check lists
every outside address for the reviewer, and the info button says which
outside sites the app links to. What an app could leak this way is little
by design: its own state, never a name; the level ≥ 1 token is valid only
for that app and 12 hours.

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
   output byte-identical without it), registration, git fetch with the
   static, license and browser checks (a checker container without
   network), CSP reports, `status.json`, preview, approval, attaching to courses and lessons with
   start points, the Lern-Apps page, `lernapp-1.js` (local mode with info
   panel, download and load), `anleitung.md`, the public info page and
   register, the parents' text. Pilot: the music trainer.
2. **Level 1** – login flow, token, API, profile page »Meine
   Lern-App-Daten«, deletion at the start of the school year.
3. **Level 2** – reports, teacher view, the one-time notice, the
   Altgriechisch decision.

Tests per phase (AGENTS.md): the enforcement tests above; unit tests for
the manifest; E2E for registration, check,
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
8. Licenses with NC (non-commercial) or ND (no derivatives) for material:
   allowed? NC fits school use but blocks some reuse; ND is fine for
   unchanged sheet music or recordings but nobody may adapt them.
9. `lernapp-1.js` and the spec under MIT and CC BY, separate from the
   dashboard's GPL-3.0 – your decision as the author.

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
- The browser run needs a Playwright container on the production server
  (CPU, memory, an image to keep current). It runs only on new commits of
  registered apps, one at a time, with a time limit.
- License information can be wrong in good faith (an AI guessing a
  library's license). The checks catch missing information, not false
  information; the reviewer spot-checks, and a wrong entry found later
  withdraws that version until fixed.
