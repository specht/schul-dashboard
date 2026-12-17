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
  can build, check and submit an app on its own; the first version is
  approved, later ones the teacher publishes (see »Delivery through git«).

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

| | Stufe 0: »Bleibt auf dem Gerät« | Stufe 1: »Privat gespeichert« | Stufe 2: »Mit Rückmeldung an die Lehrkraft« |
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
  level 2 numbers, source repository if public, license, approved since). A text block
  for the Elternbrief and the school website points there.
- **Teachers:** the spec page; the registration form shows the tier table;
  attaching a level 2 app to a course says »Du siehst ab dieser Woche … für
  die Schüler:innen dieses Kurses. Sie sehen dasselbe.«
- **Data protection officer:** the register is also the list of processing
  per app; the platform's entry in the records refers to it.

## Continuity: a foundation, not a lock-in

An app must outlive the dashboard, its author's time at the school and the
platform itself. The design keeps every piece portable:

- **Code:** in the author's repository (public or private), never only on
  our server; the dashboard keeps every approved version.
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
- `<app domain>` is `apps.gymnasiumsteglitz.de`, each app at the root of
  `<id>.apps.gymnasiumsteglitz.de` (decided 2026-12-17). The app hosts and
  the dashboard keep their cookies apart: the dashboard's session cookies
  are host-only (`__Host-` prefix, cookie change of 2026-12-17).
- One certificate per app (Let's Encrypt, HTTP-01), a wildcard DNS record,
  no wildcard certificate (decided 2026-12-17). On the production host a
  web server outside Docker terminates TLS and already answers ACME
  challenges for its sites; the apps fit into that instead of a second
  TLS front:
  - **Once:** the wildcard DNS record `*.apps.…`; one port-80 site for
    `*.apps.…` that answers ACME challenges and redirects to https.
  - **Per app, automatic:** a small script on the host (in the repository,
    installed by the maintainer, run by a timer) reads the list of enabled
    app ids that the dashboard writes into `internal/lernapps/`, checks
    each id against the id pattern again, and for a new one issues the
    certificate over HTTP-01, writes the TLS site from a fixed template
    (proxy to the dashboard's nginx, host header kept), tests the
    configuration and reloads. Ids that disappear: their site is switched
    off. It reports back per id, so the review page can show »Adresse
    eingerichtet«. Ids never reach a shell string.
  - The container never controls the host's web server or ACME client: at
    most the dashboard can cause »a certificate and a site for a valid
    name under apps.«.
  - Inside Docker one generic nginx server block for all `<id>.apps.…`
    (optional `config.rb` setting, output byte-identical without it).
  - So »Freischalten« is the maintainer's only manual step per app.
  - Alternative not taken: a wildcard certificate over DNS-01 (one
    certificate, one site, no per-app step) would need a DNS API key on
    the server.
  - Host specifics (paths, tools) are kept locally, not here.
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
- **Private repositories (decided 2026-12-17):** allowed, besides public
  ones – for teachers who don't want their history, drafts and unreleased
  work public (the served files of an approved version are reachable by
  address either way). At registration the dashboard generates an
  ed25519 key pair per app; the private key stays in `internal/` (mode
  0600, never in Neo4j), the teacher adds the public one as a **read-only
  deploy key** (GitHub, Codeberg/Forgejo and GitLab all have them). Fetch
  over SSH with `GIT_SSH_COMMAND` = that key only (`IdentitiesOnly`), host
  keys of the three services pinned in a known_hosts file of our own
  (`StrictHostKeyChecking=yes`), no agent. `LICENSE` and REUSE stay
  required – they are what lets the school keep and hand on the app.
  `status.json` of a private app needs the app's status key
  (`?schluessel=…`, shown to the teacher). The public register lists the
  repository only for public ones. Phase 1 (manual): the form stores
  public/private and shows the key; the maintainer fetches with it by
  hand.
- **Checks:** static, licenses, and a run in a browser (see »Content and
  licenses« and »Enforcement« below). Messages in plain German, each with
  file and line where possible, written so a teacher can paste them to
  their AI. A commit passes only if all three pass.
- **Status for agents:** `https://<dashboard>/lernapps/<id>/status.json`
  (public for public repositories, with the status key for private ones:
  id, latest commit, its check result, tags with status, live version,
  preview URL of the latest checked tag – nothing personal).
- **Submission** is the tag: a tag that passes the check is »eingereicht«.
  Later pushes never go live by themselves; what goes live is exactly the
  commit of a tag.
- **Who publishes (decided 2026-12-17):** the approver approves an app's
  **first** version. After that, the app's teachers publish their own
  versions: tag → automatic check → try the preview → »Veröffentlichen« in
  the dashboard. Not the tag alone: the repository is not ours, and anyone
  with push access (co-authors, students, a leaked token) could otherwise
  put a version live; the click comes from a logged-in teacher with a
  second factor and is logged.
  - **Back to the approver** automatically when a version differs from the
    last approved one in `level`, `capabilities`, `purpose`,
    `teacher_view`/`results` (incl. `class_total`), or when the app is to
    be open without login. `status.json` says so (`needs_approval`,
    `approval_reasons`).
  - **Oversight:** the approver sees every self-published version (check
    report, screenshots, changed files), spot-checks when they like, rolls
    an app back to an earlier version in one click (earlier commits stay),
    and can switch an app back to »every version needs approval«. CSP
    reports from operation flag an app for them.
  - Why this is safe enough: the hard limits don't depend on the version –
    the CSP comes from nginx, each app has its own origin, `lernapp-1.js`
    is ours, `report()`/`result()` accept only declared values. A careless
    update can hurt content and quality, not data protection; content is
    the teacher's responsibility (confirmed at registration).
- **New checks because updates go out unreviewed:** old states (sample
  states in `lernapp-tests/staende/`, one per state `version`, never
  deleted, plus the state the live version saved during its own check –
  fail on JS errors, `reset()` without a click, or a state replaced by one
  without/with a lower `version`); the manifest comparison above; a
  warning (not a failure) for a full-height bar at the left edge or a fixed
  bottom bar with several buttons at phone size – the dashboard's own
  navigation places. Such bars are allowed (decided 2026-12-17); the app
  just must not be mistaken for the dashboard. The spec describes the
  dashboard's frame in words (an app's AI can't know it otherwise) and asks
  for one of two: a dashboard-like look with navigation inside the app's
  surface, or a bar with the app's own colours and its name in the bar.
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

## Pilot: Musikwerkstatt (2026-12-16)

A colleague's music theory trainer is the first real app. The document any
AI building an app is pointed to is the public spec
[doc/Lern-Apps.md](../../doc/Lern-Apps.md) (»Für die KI«) – for every app,
not this one. The decisions below are written into it. For the pilot there
is no separate brief (maintainer, 2026-12-17): the colleague's AI gets the
link to the spec, together with `lernapp-1.js`; whatever it would have to
guess belongs in the spec. The open questions below go to the colleague
directly.

### What the app is

- One HTML file of 4.6 MB (samples, fonts and notation glyphs embedded),
  plus a newer design in a folder with its own CSS, script and `woff2`
  fonts. No build step, no automated tests.
- 18 games in five areas (Notennamen, Rhythmus, Intervalle, Tonleitern,
  Harmonie), each with a stored learning path, plus free practice.
- Loads nothing from other hosts and sends nothing anywhere – only links
  (sources, licences). No native dialogs. It already meets the external
  content rule.
- Material: FluidR3 samples (CC BY 3.0, credited in the app), Leland,
  Atkinson Hyperlegible Next, Bricolage Grotesque (OFL), the school's
  building logo.
- Repository: private on GitHub, no `LICENSE`.

### What it stores (all in `localStorage`)

| Key(s) | Content | At level 1 |
|---|---|---|
| `notenstudio.training.v1`, `notenstudio.v2.learning` | learning path per game: level, pass, streak, items covered; no timestamps | synced – the app's state |
| `…interval.settings`, `…v2.course.settings`, `…memory.options`, `…interval.determination`, `…scale.construction` | settings | synced |
| `…scale.introduced.v4`, `…v1.interval.lessons` | introductions already seen | synced |
| `notenstudio.v1.events` | up to 2,000 attempts with item, right/wrong, milliseconds and a timestamp | **stays on the device** (per-attempt timestamps) |
| `notenstart-scores-v1`, `…v1.interval.scores` | 60-second rounds with a typed-in name (≤ 24 characters) and date | **stays on the device** (names) |
| `notenstudio.lastView.v1` | last view | stays on the device |

### Fit with the levels

- **Level 0** fits today. Weak point: on shared school iPads and in
  computer rooms the next student inherits progress and name lists.
- **Level 1** is the natural target: the app's own roadmap lists storage
  across devices. The state above is a few KB, well under 100 KB.
- **Level 2** would fit cleanly with five numbers, the progress per area in
  percent, which the app already computes. Only if the music teachers want
  it.
- No new level is needed. A leaderboard shared by a course is the only
  candidate the app suggests; not offered (competition between students,
  data about students that classmates see).

### Working assumptions (open until the maintainer confirms)

1. **Everything bundled** (decided 2026-12-02, restated 2026-12-16).
2. **Public by default:** app files are open to anyone with the link; from
   level 1 the login is only needed to save. »Nur mit Anmeldung« per app
   as an exception (needs its own session on the app domain, checked by
   nginx on every file – built only when an app needs it). The
   Musikwerkstatt is public.
3. **Lean phase 1:** the contract is built as specified (`lernapp.json`,
   `lernapp-1.js`, own subdomain with the fixed CSP, login token, state
   API), but registration, checks and deployment are manual: the colleague
   pushes a tag, the maintainer reviews and approves, a script fetches the
   tagged commit, runs the static check and puts it live. Self-service
   (polling, `status.json`, the browser run without network) comes when
   there are more apps. Nothing in the contract changes then.
4. **Level 1 for the Musikwerkstatt from the start**, local mode as now
   without the dashboard.
5. **Open licence; public or private repository** (maintainer,
   2026-12-17; was: public only). Note: a private repository only keeps
   material out of public view if the app's files are behind the login
   too – otherwise anyone with the address reads the served files. Login
   for every app was proposed and **declined** (maintainer, 2026-12-17):
   level 0 apps may stay open without login, for simplicity in class.
   Where a login is needed, teachers are pointed to »Live-Anmeldungen der
   Klasse« (login codes on the projector). So a private repository hides
   history and unreleased work, not the served files; the rule against
   material without a free licence carries the copyright risk.
6. **One subdomain per app, the app at its root** (maintainer,
   2026-12-17; briefly one host with a path per app on 2026-12-16, dropped):
   `https://<id>.apps.gymnasiumsteglitz.de/`. One origin per app keeps
   storage, login tokens, browser permissions (microphone) and the damage
   of a bug or XSS within one app – with one shared origin any app could
   act as any other, and »clear site data« would wipe all of them. No
   wildcard certificate: a wildcard DNS record for
   `*.apps.gymnasiumsteglitz.de` and one certificate per app (HTTP-01, as
   for the other hosts), requested by the deploy script on the first
   approval; one generated nginx server block per app. Relative paths stay
   required (the preview and GitHub Pages serve the app from a subfolder);
   the `<id>.` storage prefix is no longer needed. The dashboard's cookies
   got the `__Host-` prefix (branch `host-cookies`), which this needs.
7. **Teachers activate apps** (maintainer, 2026-12-16): every approved app
   is usable by every teacher. A teacher activates an app – optionally with
   a start point, a due date and a short note – for one of their courses, a
   class they teach or lead, or individual students they teach (support
   cases). Only their own students: the dashboard knows who teaches whom.
   - For students: the app appears on their start page and the Lern-Apps
     page (and in the lesson sheet when tied to a lesson), with the
     teacher's name and the note.
   - Opening an app never depends on an activation (apps are public); the
     activation is for finding the app and decides what that teacher may
     see.
   - Aim: apps good enough to replace bought platforms (bettermarks was the
     example), which means assignments and results – see 8.
8. **Level 2 covers results**: »Rückmeldung an die Lehrkraft«, two
   forms, both declared in the manifest and approved case by case:
   - weekly numbers (as before);
   - results of an activation: not started / started / done, plus up to 5
     declared numbers (e.g. tasks solved, out of). The app reports with
     `LernApp.result({…})` when opened through the activation (`ready()`
     returns `assignment`).
   The teacher sees this only for the students and activations they
   created, from the moment of activation, never a »last activity« time.
   Students see exactly the same, with the teacher's name. Results never
   count for grades (maintainer, 2026-12-16), also when an app replaces a
   bought platform for homework.
9. **Desktop, tablet and phone are required** (maintainer, 2026-12-16),
   with touch and with mouse and keyboard. The browser run opens every
   start point at phone (360 × 740, touch), tablet (820 × 1180, touch) and
   desktop (1440 × 900) size, light and dark; it fails on horizontal
   scrolling of the page (scroll areas inside the page are fine) and on
   errors, and the screenshots of all three go to the reviewer, who also
   tries the app on a real phone.

### Questions for the colleague

- Which version goes live: `dist/` or the new design? (One folder, `dir`.)
- Is `dynamik.html` part of the app?
- Level 2 wanted (progress per area, seen by the teachers of the courses
  the app is attached to)?
- The test bar (skip levels, »Zum gespeicherten Stand«): for teachers only
  (`role` from `LernApp.ready()`)?
- The school's logo: allowed as `LicenseRef-` with the school as rights
  holder, or replaced?

### Platform work for the pilot (in order)

0. Cookie hardening: done on branch `host-cookies` (2026-12-17), to be
   deployed before any app host exists.
1. `lernapp-1.js` with local mode and the info button, so the colleague's
   AI can build against it. The brief goes out with this file.
2. App hosting: optional `config.rb` setting for the app domain (output
   byte-identical without it), one generated nginx server block and
   certificate per app serving `internal/lernapps/<id>/<sha>/` with CSP and
   Permissions-Policy, `/_lernapp/lernapp-1.js` from the dashboard; the
   deploy script with the static check.
3. Level 1: login token, state API, CORS, »Meine Lern-App-Daten« in the
   profile, deletion at the start of the school year; the public info page
   and register (needed before level 1 data is stored).
4. Activating: »Lern-Apps« in the menu and a Lern-Apps page; teachers
   activate apps for courses, classes and single students, with start
   point, due date and note; shown on the students' start page.
   Done on branch `lernapps-anmeldung` (2026-12-17), without start points,
   settings and lesson attachment: teachers' `/lernapps` with »Alle Apps«
   (by subject, »Ausprobieren«, »Freischalten«), »Freigeschaltet« (change,
   remove) and »Meine Apps« (registrations); `:LernAppAssignment` for a
   course, class or students, permissions checked on the server
   (`LernAppTargets`), resolved when read; students get »Lern-Apps« in the
   menu (»Für dich freigeschaltet«, then all apps) and the current ones on
   the start page. The dashboard writes `hosts.txt` on every change of the
   active apps and shows `hosts-status.json` on the review page.
5. Level 2 (weekly numbers, results of activations) when the first app
   needs it.

## Reviews (2026-12-17)

Two independent agent runs on the spec: a dry run as the Musikwerkstatt
author's AI (spec and app only, read-only), and a review of the design for
the next 5–10 years. Proposals, not decided:

### Spec gaps an AI would have to guess (dry run)

- **Publish the exact CSP.** The app plays sound on iPhone/iPad through
  `blob:` audio – blocked under `media-src 'self'`. The planned header
  allows `data: blob:` for media and images; the spec must print it.
- **Names** (decided 2026-12-17): the app gets the first name from the
  login (`ready().first_name`), shows it, never stores it; no name fields,
  also not on the device. The Musikwerkstatt drops its first-name and
  high-score name fields.
- **Level 1 without login:** does a level 1 app open for guests (parents,
  other schools)? Proposal: yes, in local mode; `ready()` offers the login
  instead of forcing it.
- **Interface semantics:** errors, offline, quota, expired login, two tabs,
  »Stand laden« replacing the state while the app runs (an event), what
  `online` means on GitHub Pages, theme changes, the info button above
  modal `<dialog>`s, whether device-only storage is allowed next to level 1
  state (it is, for what must not be synced).
- **REUSE details:** snippets inside a file, `reuse lint` on the whole
  repository vs. `dir`, `LICENSE`/`REUSE.toml` outside the served folder,
  where `_lernapp/` lies.
- **A local check for the AI:** the exact headers, the static scanner and
  the browser run as one script or container it can run before tagging.
- **`start` semantics** when a game exists in learning path and free
  practice; whether a 404 (favicon) counts as an error.
- Moving old local progress: impossible across origins (file:// or
  localhost to the app domain) – »Stand herunterladen/laden« is the way;
  drop the »take over« idea from the notes.

### Design review

- **Tiers:** keep them as one »who sees my data« ladder for students and
  parents. Add a separate `capabilities` list (microphone, camera, midi,
  `teacher_content`, later `live`, `ai`), shown as icons. Reserve two
  rungs for maintainer-built features, not self-service: »Abgabe an die
  Lehrkraft« (hand-ins with free text, drawings, audio) and »Mit der
  Klasse« (classmates see it).
- **Biggest gap: teacher-authored content** (word lists, task sets): today
  every change is a new app version. Proposal: `teacher_content` – a JSON
  checked against a schema in the manifest, stored with the activation,
  delivered by `ready().assignment.content`; no personal data.
- **Live sessions, shared boards, peer review, leaderboards, AI services:**
  rightly out of self-service now; AI later perhaps through the dashboard
  with a contracted provider.
- **Browser drift:** Safari deletes script-written storage after about 7
  days without use – level 0 »on the device« must say so, and level 1 is
  the answer for progress over weeks. Run the browser check in WebKit too
  (iPads); Web MIDI doesn't exist on iOS. WebRTC can't be blocked by CSP:
  flag `RTCPeerConnection`. Save on `visibilitychange`, not on leaving.
- **Versioning:** manifest format version and JSON schema; `state_version`
  and app version stored with the state, no overwrite of a newer state
  after a rollback; frozen `start`/report keys once used; `lernapp-1.js`
  only grows within 1, `lernapp-2.js` beside it; the info button in a
  closed shadow DOM; nginx refuses service worker scripts.
- **Data protection:** legal basis is the school's task (Art. 6(1)(e)
  GDPR), not consent; a DPIA for the platform (level 2 = monitoring of
  minors). Retention: level 1 while the student is at the school (deleted
  12 months after last use or on leaving), not every summer; level 2 per
  school year; »download everything« before deletion.
- **Continuity and scale:** mirror every approved commit into a
  school-owned organisation; an owner field and adoption of orphaned apps;
  monthly re-check of live apps; review by a second role for versions that
  change no level, permission or key; axe-core in the browser run.
- **Standards:** implement none now. Borrow LTI's progress vocabulary for
  results (initialized … completed); keep `lernapp.js` backends swappable
  (dashboard, local, later Moodle/LTI); no xAPI (per-event timestamps);
  publish the register as schema.org/LRMI metadata.

### The built-in apps against the spec (2026-12-17)

What the Tipptrainer (`include/typing.rb`) and the Altgriechisch-App
(`/agr_app`, own server) need, and where the spec now stands:

| Need | Tipptrainer | Altgriechisch | Spec |
|---|---|---|---|
| teacher sets values per student | level, daily goal | – | `settings`, filled in when activating, also for single students |
| teacher or app content | – | vocabulary by lesson | `settings` (`lines`), or bundled |
| detail per student | – | progress per lesson | `grid` values |
| values per day | minutes per day, 14 days, against the goal | today / 7 / 28 days | **open**: weekly only so far |
| spaced repetition | – | when a word is due | allowed: dates without time in the level 1 state, no attempt log |
| home screen, full screen | web manifest (iPad) | phone app | `manifest.webmanifest` allowed, no service worker |
| offline | – | likely (phone) | later: a platform service worker as capability `offline` |
| »last activity« | – | yes | stays forbidden |
| server-side logic | summary computed on the server | own server | the app computes in the browser |

Decided 2026-12-17 (maintainer): the teacher summary is built by the
dashboard from declared values the app computes in each student's browser
– never a teacher view inside the app with all students' data; `grid`
values; `capabilities` (microphone, camera, midi) shown as icons next to
the tier; teacher settings at activation.

### What apps can't do (decided 2026-12-17)

- **Allowed now:** free text (drafts, notes) in the level 1 state – only
  the student sees it; never in reports or results. A class goal without
  names: values declared `class_total` are summed by the dashboard over
  the activation and given to the app as a total only, from five students.
- **Planned platform functions**, listed in the spec so apps wait for them
  instead of building workarounds: hand-ins to the teacher
  (`LernApp.submit`, a new rung »Abgabe an die Lehrkraft«), live sessions
  (room code, first names, nothing stored), AI through the dashboard
  (only after a school decision on provider and contract), offline through
  a platform service worker.
- **Stays no:** leaderboards and anything where students see each other's
  content or results; outside content apart from links; tests and grades;
  own server logic.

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
4. ~~Does an app get the student's first name?~~ Decided 2026-12-17: yes,
   from level 1 when logged in (`ready().first_name`), to show, never to
   store; asking for names stays forbidden, also on the device.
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
  confirms the rights at registration; served files are public for open
  apps whatever the repository, so the review and the licence check carry
  this risk.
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
