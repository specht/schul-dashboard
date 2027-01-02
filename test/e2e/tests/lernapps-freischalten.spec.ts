import { test, expect, login, apiLogin, listAction, deDate, ACCOUNTS, ROLE_ACCOUNTS, dashboardDialog, isoDate, showDayInTimetable } from './fixtures';
import { request as playwrightRequest, APIRequestContext, Page, TestInfo } from '@playwright/test';
import { newRepo, release, setVersion } from './lernapps-repos';
import * as fs from 'fs';
import * as path from 'path';

// Lern-Apps, »Apps freischalten« (doc/Lern-Apps.md; include/lernapps.rb):
// teachers find every active app under »Alle Apps«, try it and give it to a
// course, a class or single students they teach (checked on the server);
// students see what they were given on /lernapps and, until its date, on
// the start page. The apps come from the API (registered by Torstenson,
// enabled by the review) and are deleted at the end, with their assignments.
//
// Example data: Fachraum (Fr) teaches Naturwissenschaften in 5a (Max, Elli,
// Mallory); Alice is in 11 and in none of her courses.
const DOMAIN = 'apps.localhost'; // src/ruby/test/credentials.rb
const appUrl = (id: string) => `http://${id}.${DOMAIN}:8125/`; // scheme and port of WEB_ROOT
const FR = 'fachraum@beispielschule.de';
const ELLI = ROLE_ACCOUNTS.sv;
const COURSE = 'Nawi_5a';

function appId(testInfo: TestInfo, tag: string) {
  return `t${Date.now().toString(36)}-${testInfo.project.name === 'mobile' ? 'm' : 'd'}-${tag}`;
}

// an active app as teachers find it under »Alle Apps«: a repository with
// v1.0.0 (tier 0, microphone), registered, checked, the version handed in, the
// app enabled (with the version) and the version published – all through the API (only
// registered with enable: false)
async function activeApp(baseURL: string | undefined, testInfo: TestInfo, tag: string,
  o: { enable?: boolean; publish?: boolean; manifest?: object; files?: Record<string, Buffer> } = {}) {
  const id = appId(testInfo, tag);
  const title = `Terzen ${id}`;
  const r = newRepo(id);
  setVersion(r.work, '1.0.0', { capabilities: ['microphone'], title, ...(o.manifest || {}) });
  // more files, with their licence
  for (const [name, content] of Object.entries(o.files || {})) {
    fs.mkdirSync(path.dirname(path.join(r.work, name)), { recursive: true });
    fs.writeFileSync(path.join(r.work, name), content);
    fs.appendFileSync(path.join(r.work, 'REUSE.toml'),
      `\n[[annotations]]\npath = "${name}"\nSPDX-FileCopyrightText = "2026 Test"\nSPDX-License-Identifier = "MIT"\n`);
  }
  release(r, '1.0.0', 'v1.0.0');
  const teacher = await playwrightRequest.newContext({ baseURL });
  await apiLogin(teacher, ACCOUNTS.teacher);
  const res = await teacher.post('/api/lernapp_register', {
    data: {
      id, title, subject: 'Musik', repo: r.repo, repo_private: false,
      level: 0, capabilities: ['microphone'], rights_confirmed: true,
    },
  });
  expect((await res.json()).ok).toBe(true);
  const admin = await playwrightRequest.newContext({ baseURL });
  await apiLogin(admin, ACCOUNTS.admin);
  if (o.enable !== false) {
    // registering starts the first check
    let v1: any = null;
    await expect.poll(async () => {
      const s = await (await teacher.get(`/lernapps/${id}/status.json`)).json();
      v1 = s.running ? null : (s.versions || []).find((t: any) => t.refs.includes('v1.0.0') && t.check === 'ok') || null;
      return v1 !== null;
    }, { timeout: 20000 }).toBe(true);
    // handed in by the teacher, given with the registration
    expect((await teacher.post('/api/lernapp_version_submit', { data: { id, commit: v1.commit } })).status()).toBe(200);
    expect((await admin.post('/api/lernapp_enable', { data: { id } })).status()).toBe(200);
    if (o.publish !== false) expect((await teacher.post('/api/lernapp_publish', { data: { id, commit: v1.commit } })).status()).toBe(200);
    // shown to other teachers (new apps are for their teacher only)
    expect((await teacher.post('/api/lernapp_catalog_hidden', { data: { id, hidden: false } })).status()).toBe(200);
  }
  await teacher.dispose();
  return { id, title, url: appUrl(id), admin };
}

async function removeApp(app: { id: string; admin: APIRequestContext }) {
  expect((await app.admin.post('/api/lernapp_delete', { data: { id: app.id } })).status()).toBe(200);
  await app.admin.dispose();
}

// what the start page lists for the logged-in user (kind lernapp)
async function startItems(request: APIRequestContext) {
  const r = await request.post('/api/refresh_start_page', { data: {} });
  expect(r.status()).toBe(200);
  return ((await r.json()).todo.items as any[]).filter((x) => x.kind === 'lernapp');
}

// YYYY-MM-DD, days from today (the school's time zone)
function isoIn(days: number) {
  const d = new Date(Date.now() + days * 86400000);
  return d.toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
}

// »bis 24.12.2026«, as the pages write it
function until(iso: string) {
  const [y, m, d] = iso.split('-');
  return `bis ${+d}.${+m}.${y}`;
}

// on phones the start page's list may be folded (more than two rows)
async function unfold(page: Page) {
  const fold = page.locator('#pv_todo .pv-todo-fold');
  if (await fold.count() > 0 && (await fold.getAttribute('aria-expanded')) === 'false') await fold.click();
}

async function assignDialog(page: Page, id: string) {
  await page.locator(`#lernapps_catalog .pv-la-row[data-id="${id}"] .bu_lernapp_assign`).click();
  const m = page.locator('#lernappAssignModal');
  await expect(m).toBeVisible();
  return m;
}

test('Lern-Apps freischalten: für einen Kurs – die Schüler:innen des Kurses sehen sie auf der Startseite und unter »Lern-Apps«, andere nicht', async ({ page, newUserPage, baseURL }, testInfo) => {
  const app = await activeApp(baseURL, testInfo, 'kurs');
  try {
    // the teacher: all apps by subject, with tier, maker and what they use
    await login(page, FR);
    await page.goto('/lernapps');
    await expect(page.locator('#bu_lernapps_tab_alle')).toHaveAttribute('aria-current', 'page');
    const row = page.locator(`#lernapps_catalog .pv-la-row[data-id="${app.id}"]`);
    await expect(row).toBeVisible();
    const group = page.locator('#lernapps_catalog .pv-la-subject', { has: page.locator(`.pv-la-row[data-id="${app.id}"]`) });
    await expect(group.locator('.pv-lgroup-head')).toHaveText('Mathematik'); // »subject« in lernapp.json
    await expect(row).toContainText(app.title);
    await expect(row.locator('.pv-lrow-facts')).toContainText('Nur auf dem Gerät');
    await expect(row.locator('.pv-lrow-facts')).toHaveText('Nur auf dem Gerät, Herr Torsten');
    await expect(row.locator('.pv-la-cap[data-cap="microphone"]')).toContainText('Mikrofon');
    await expect(row.locator('.pv-la-cap[data-cap="microphone"] i.ti-microphone')).toHaveCount(1);
    // »Ausprobieren« opens the app's address in a new tab
    const tryIt = row.locator('[data-testid="la_try"]');
    await expect(tryIt).toHaveText('Ausprobieren');
    await expect(tryIt).toHaveAttribute('href', app.url);
    await expect(tryIt).toHaveAttribute('target', '_blank');

    // »Zuweisen« for the course, with a date, a note and on the start page
    const due = isoIn(7);
    const note = `Übe die Terzen, bis du 8 von 10 schaffst (${app.id})`;
    const m = await assignDialog(page, app.id);
    await expect(m.locator('#lernapp_assign_app')).toHaveText(app.title);
    await expect(m.locator('#ti_lernapp_kind_course')).toBeChecked();
    await m.locator('#ti_lernapp_course').selectOption(COURSE);
    await m.locator('#ti_lernapp_due').fill(deDate(due));
    await m.locator('#ti_lernapp_assign_note').fill(note);
    await expect(m.locator('#ti_lernapp_start_page')).toBeChecked();
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    await expect(page.locator('#bu_lernapps_tab_freigeschaltet')).toHaveAttribute('aria-current', 'page');
    const given = page.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`);
    await expect(given).toHaveCount(1);
    await expect(given.locator('.pv-lrow-facts')).toHaveText(`Naturwissenschaften (5a), ${until(due)}, auf der Startseite`);
    await expect(given).toContainText(note);

    // a student of the course: on the start page, with teacher, note and date
    const max = await newUserPage();
    await login(max, ACCOUNTS.schueler);
    await max.goto('/');
    const todo = max.locator(`#pv_todo .pv-todo-row[data-kind="lernapp"]`, { hasText: app.title });
    await expect(max.locator('#pv_todo')).toBeVisible();
    await unfold(max);
    await expect(todo).toBeVisible();
    await expect(todo.locator('.pv-todo-facts')).toHaveText(new RegExp(`Fachraum, ${until(due)}$`));
    await expect(todo.locator('.pv-todo-note')).toHaveText(note);
    await expect(todo.getByRole('link', { name: 'Öffnen' })).toHaveAttribute('href', app.url);
    // … in the timetable on the day it is due (on a weekend the Friday
    // before); a click opens the app
    const dueDay = new Date(`${due}T12:00:00`);
    const shownDay = new Date(dueDay);
    while (shownDay.getDay() === 0 || shownDay.getDay() === 6) shownDay.setDate(shownDay.getDate() - 1);
    await showDayInTimetable(max, shownDay);
    const entry = max.locator([
      `body:not(.pv-agenda-on) td.fc-daygrid-day[data-date="${isoDate(shownDay)}"] .fc-event`,
      'body.pv-agenda-on #pv_agenda .pv-ag-allday',
    ].join(', '), { hasText: app.title });
    await expect(entry).toHaveCount(1);
    await expect(entry).toHaveText(`Bis ${['So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa'][dueDay.getDay()]}: ${app.title}`);
    await max.evaluate(() => { window.open = ((url: string) => { (window as any).opened = url; return null; }) as typeof window.open; });
    await entry.click();
    await expect.poll(() => max.evaluate(() => (window as any).opened)).toBe(app.url);
    // … and on her Lern-Apps page, first »Dir zugewiesen«, then all apps
    await max.goto('/lernapps');
    const mine = max.locator(`#lernapps_assigned .pv-la-row[data-app="${app.id}"]`);
    await expect(mine).toBeVisible();
    await expect(mine.locator('.pv-lrow-facts')).toHaveText(new RegExp(`Fachraum, ${until(due)}$`));
    await expect(mine).toContainText(note);
    await expect(mine.locator('[data-testid="la_open"]')).toHaveAttribute('href', app.url);
    const listed = max.locator(`#lernapps_catalog .pv-la-row[data-id="${app.id}"]`);
    await expect(listed.locator('[data-testid="la_try"]')).toHaveText('Öffnen');
    await expect(listed.locator('.bu_lernapp_assign')).toHaveCount(0);
    await expect(max.locator('#lernapps_nav')).toBeHidden();

    // the menu has »Lern-Apps« once a student was given an app
    await max.goto('/');
    await expect(max.locator('a[href="/lernapps"]').first()).toBeAttached();

    // a student outside the course: neither here nor there – with nothing
    // given to her (and nothing saved by an app), not even »Lern-Apps«
    const alice = await newUserPage();
    await login(alice, ACCOUNTS.schueler_oberstufe);
    expect((await startItems(alice.request)).map((x) => x.title)).not.toContain(app.title);
    // (other tests let apps save data for her)
    for (const id of ['beispiel-stufe-1', 'beispiel-stufe-2']) {
      expect((await alice.request.post('/api/lernapp_state_delete', { data: { app_id: id } })).status()).toBe(200);
    }
    await alice.goto('/');
    await expect(alice.locator('a[href="/lernapps"]')).toHaveCount(0);
    await alice.goto('/lernapps');
    await expect(alice).toHaveURL(/\/$/);

    // changed: another note, no date – the student sees the change under
    // »Lern-Apps«; on the start page it stays, now without a date
    await given.locator('.pv-lrow-title').click();
    await expect(m).toBeVisible();
    await expect(m.locator('#lernapp_assign_title')).toHaveText('Zuweisung ändern');
    await expect(m.locator('#ti_lernapp_course')).toHaveValue(COURSE);
    await expect(m.locator('#ti_lernapp_due')).toHaveValue(deDate(due));
    await expect(m.locator('#ti_lernapp_assign_note')).toHaveValue(note);
    await expect(m.locator('#ti_lernapp_start_page')).toBeChecked();
    await m.locator('#ti_lernapp_due').fill('');
    await m.locator('#ti_lernapp_assign_note').fill(`Jetzt die Quinten (${app.id})`);
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    await expect(given.locator('.pv-lrow-facts')).toHaveText('Naturwissenschaften (5a), auf der Startseite');
    let items = (await startItems(max.request)).filter((x) => x.title === app.title);
    expect(items.map((x) => x.end)).toEqual([undefined]);
    // no date: no longer in the timetable
    const entries = (await (await max.request.post('/api/refresh_start_page', { data: {} })).json()).todo.lernapps as any[];
    expect(entries.filter((x) => x.title.includes(app.title))).toEqual([]);
    // taken off the start page: only under »Lern-Apps«
    await given.locator('.pv-lrow-title').click();
    await expect(m).toBeVisible();
    await m.locator('#ti_lernapp_start_page').uncheck();
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    await expect(given.locator('.pv-lrow-facts')).toHaveText('Naturwissenschaften (5a)');
    items = (await startItems(max.request)).filter((x) => x.title === app.title);
    expect(items).toEqual([]);
    await max.goto('/lernapps');
    await expect(mine.locator('.pv-lrow-facts')).toHaveText(/Fachraum$/);
    await expect(mine).toContainText(`Jetzt die Quinten (${app.id})`);

    // removed, after a confirmation
    await listAction(page, given, 'Entfernen');
    const confirm = dashboardDialog(page);
    await expect(confirm).toBeVisible();
    await confirm.getByRole('button', { name: 'Entfernen' }).click();
    await expect(given).toHaveCount(0);
    await max.goto('/lernapps');
    await expect(mine).toHaveCount(0);
  } finally {
    await removeApp(app);
  }
});

test('Lern-Apps freischalten: für einzelne Schüler:innen und für eine Klasse', async ({ page, newUserPage, baseURL }, testInfo) => {
  const app = await activeApp(baseURL, testInfo, 'klasse');
  try {
    await login(page, FR);
    await page.goto('/lernapps#alle');
    const elli = await newUserPage();
    await login(elli, ELLI);
    const max = await newUserPage();
    await login(max, ACCOUNTS.schueler);

    // only Elli
    let m = await assignDialog(page, app.id);
    await m.locator('#ti_lernapp_kind_students').check();
    await m.locator('#ti_lernapp_student_filter').fill('elli');
    await expect(m.locator(`#lernapp_students input[data-email="${ACCOUNTS.schueler}"]`)).toBeHidden();
    await m.locator(`#lernapp_students input[data-email="${ELLI}"]`).check();
    await expect(m.locator('#lernapp_students_count')).toHaveText('1 ausgewählt');
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    const single = page.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`);
    await expect(single.locator('.pv-lrow-facts')).toHaveText('Elli Mustermann');
    await max.goto('/lernapps');
    await expect(max.locator(`#lernapps_assigned .pv-la-row[data-app="${app.id}"]`)).toHaveCount(0);
    await elli.goto('/lernapps');
    await expect(elli.locator(`#lernapps_assigned .pv-la-row[data-app="${app.id}"]`)).toBeVisible();

    // the class 5a: Max too
    await page.locator('#bu_lernapps_tab_alle').click();
    m = await assignDialog(page, app.id);
    await m.locator('#ti_lernapp_kind_class').check();
    await m.locator('#ti_lernapp_klasse').selectOption('5a');
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    await expect(page.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`)).toHaveCount(2);
    await expect(page.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`, { hasText: 'Klasse 5a' })).toHaveCount(1);
    await max.goto('/lernapps');
    await expect(max.locator(`#lernapps_assigned .pv-la-row[data-app="${app.id}"]`)).toBeVisible();
    // Elli has it twice now (alone and with her class): one entry for her
    await elli.goto('/lernapps');
    await expect(elli.locator(`#lernapps_assigned .pv-la-row[data-app="${app.id}"]`)).toHaveCount(1);
    // not put on the start page: on nobody's
    expect((await startItems(elli.request)).map((x) => x.title)).not.toContain(app.title);
  } finally {
    await removeApp(app);
  }
});

test('Lern-Apps freischalten: der Server prüft, wem eine Lehrkraft eine App freischalten darf', async ({ baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  const app = await activeApp(baseURL, testInfo, 'regeln');
  const waiting = await activeApp(baseURL, testInfo, 'wartet', { enable: false });
  // enabled, nothing published yet: its address shows nothing, so nobody gets it
  const unpublished = await activeApp(baseURL, testInfo, 'unveroeff', { publish: false });
  const fr = await playwrightRequest.newContext({ baseURL });
  await apiLogin(fr, FR);
  const base = { app_id: app.id, due: '', note: '' };
  let removed = false;
  try {
    // groups Fachraum doesn't teach: refused outright
    for (const data of [
      { ...base, kind: 'course', lesson_key: 'LA-L108_11~12' },
      { ...base, kind: 'course', lesson_key: 'Ma_5a' },
      { ...base, kind: 'class', klasse: '11' },
      { ...base, kind: 'class', klasse: '6b' },
      { ...base, kind: 'students', emails: [ACCOUNTS.schueler_oberstufe] },
      { ...base, kind: 'students', emails: [ACCOUNTS.schueler, ACCOUNTS.schueler_oberstufe] },
      { ...base, kind: 'everyone' },
      { ...base, kind: 'course', lesson_key: COURSE, start_page: 'ja' },
      { ...base, app_id: waiting.id, kind: 'course', lesson_key: COURSE },
      { ...base, app_id: unpublished.id, kind: 'course', lesson_key: COURSE },
    ]) {
      expect((await fr.post('/api/lernapp_assign', { data })).status(), JSON.stringify(data)).not.toBe(200);
    }
    // a teacher without courses: nothing
    const ts = await playwrightRequest.newContext({ baseURL });
    await apiLogin(ts, ACCOUNTS.teacher);
    expect((await ts.post('/api/lernapp_assign', { data: { ...base, kind: 'course', lesson_key: COURSE } })).status()).not.toBe(200);
    expect((await ts.post('/api/lernapp_assign', { data: { ...base, kind: 'class', klasse: '5a' } })).status()).not.toBe(200);

    // the form's rules: a date in the past, a long or two-line note, nobody
    const answer = async (data: object) => (await (await fr.post('/api/lernapp_assign', { data })).json());
    expect(await answer({ ...base, kind: 'course', lesson_key: COURSE, due: isoIn(-1) })).toMatchObject({ ok: false, field: 'due' });
    expect(await answer({ ...base, kind: 'course', lesson_key: COURSE, due: '2026-02-30' })).toMatchObject({ ok: false, field: 'due' });
    expect(await answer({ ...base, kind: 'course', lesson_key: COURSE, note: 'x'.repeat(201) })).toMatchObject({ ok: false, field: 'note' });
    expect(await answer({ ...base, kind: 'course', lesson_key: COURSE, note: 'zwei\nZeilen' })).toMatchObject({ ok: false, field: 'note' });
    expect(await answer({ ...base, kind: 'students', emails: [] })).toMatchObject({ ok: false, field: 'emails' });

    // allowed: the course, the class, her students
    const ok = await answer({ ...base, kind: 'course', lesson_key: COURSE, due: isoIn(0), note: 'x'.repeat(200) });
    expect(ok.ok).toBe(true);
    const x = ok.assignments.find((a: any) => a.app_id === app.id);
    // (without »start_page«, as before the choice: a date puts it there)
    expect(x).toMatchObject({ kind: 'course', lesson_key: COURSE, target: 'Naturwissenschaften (5a)', due: isoIn(0), start_page: true });
    expect((await answer({ ...base, kind: 'class', klasse: '5a' })).ok).toBe(true);
    expect((await answer({ ...base, kind: 'students', emails: [ELLI, ELLI] })).assignments.find((a: any) => a.kind === 'students' && a.app_id === app.id).emails).toEqual([ELLI]);
    // changing it to a group she doesn't teach: refused as well
    expect((await fr.post('/api/lernapp_assignment_update', { data: { id: x.id, due: '', note: '', kind: 'class', klasse: '11' } })).status()).not.toBe(200);

    // another teacher can neither change nor remove it
    const other = await playwrightRequest.newContext({ baseURL });
    await apiLogin(other, ACCOUNTS.admin);
    expect((await other.post('/api/lernapp_assignment_update', { data: { id: x.id, due: '', note: 'fremd', kind: 'course', lesson_key: COURSE } })).status()).not.toBe(200);
    expect((await other.post('/api/lernapp_assignment_delete', { data: { id: x.id } })).status()).not.toBe(200);
    await other.dispose();

    // students can't give apps
    const max = await playwrightRequest.newContext({ baseURL });
    await apiLogin(max, ACCOUNTS.schueler);
    expect((await max.post('/api/lernapp_assign', { data: { ...base, kind: 'course', lesson_key: COURSE } })).status()).not.toBe(200);
    expect((await max.post('/api/lernapp_assignment_update', { data: { id: x.id, due: '', note: '', kind: 'course', lesson_key: COURSE } })).status()).not.toBe(200);
    expect((await max.post('/api/lernapp_assignment_delete', { data: { id: x.id } })).status()).not.toBe(200);
    // … but see it: course (due today) and class (no date) are one entry,
    // the one with the date
    const seen = (await startItems(max)).filter((i) => i.title === app.title);
    expect(seen.map((i) => i.due)).toEqual([isoIn(0)]);

    // deleting the app takes its assignments along
    await removeApp(app);
    removed = true;
    expect((await startItems(max)).filter((i) => i.title === app.title)).toEqual([]);
    expect((await fr.post('/api/lernapp_assignment_delete', { data: { id: x.id } })).status()).not.toBe(200);
    await max.dispose();
    await ts.dispose();
  } finally {
    if (!removed) await removeApp(app);
    await removeApp(waiting);
    await removeApp(unpublished);
    await fr.dispose();
  }
});

// »Für andere Lehrkräfte«: the teacher who registered the app decides whether
// it is in »Alle Apps« of other teachers (new apps: no); hidden, others can't
// see or give it; only she changes it, the review just sees it
test('Lern-Apps: die Lehrkraft entscheidet, ob andere Lehrkräfte ihre App in »Alle Apps« sehen', async ({ page, newUserPage, baseURL }, testInfo) => {
  const app = await activeApp(baseURL, testInfo, 'nurtest');
  const fr = await playwrightRequest.newContext({ baseURL });
  await apiLogin(fr, FR);
  const give = { app_id: app.id, due: '', note: '', kind: 'course', lesson_key: COURSE };
  try {
    // the teacher takes it back to herself, in her app's dialog
    await login(page, ACCOUNTS.teacher);
    await page.goto('/lernapps#meine');
    await page.locator(`#lernapps_list .pv-la-row[data-id="${app.id}"] .pv-lrow-title`).click();
    const box = page.locator('#lernappInfoModal #ti_lernapp_shared');
    await expect(box).toBeChecked();
    const saved = page.waitForResponse((r) => r.url().endsWith('/api/lernapp_catalog_hidden'));
    await box.uncheck();
    expect((await saved).status()).toBe(200);
    await expect(page.locator(`#lernapps_list .pv-la-row[data-id="${app.id}"]`)).toContainText('nur für dich');
    // she still has it in »Alle Apps«
    await page.reload();
    await page.goto('/lernapps#alle');
    await expect(page.locator(`#lernapps_catalog .pv-la-row[data-id="${app.id}"]`)).toBeVisible();

    // another teacher: not listed, and the server refuses to give it
    const other = await newUserPage();
    await login(other, FR);
    await other.goto('/lernapps#alle');
    await expect(other.locator('#lernapps_catalog')).toBeVisible();
    await expect(other.locator(`#lernapps_catalog .pv-la-row[data-id="${app.id}"]`)).toHaveCount(0);
    expect((await fr.post('/api/lernapp_assign', { data: give })).status()).not.toBe(200);

    // the review sees it, marked
    const admin = await newUserPage();
    await login(admin, ACCOUNTS.admin);
    await admin.goto(`/lernapps_admin#${app.id}`);
    await expect(admin.locator('#lernappReviewModal [data-testid="la_fact_shared"]')).toContainText('nein, nur für die Lehrkraft');
    await expect(admin.locator('#lernappReviewModal #ti_lernapp_catalog_hidden')).toHaveCount(0);
    await expect(admin.locator(`#lernapps_review_list .pv-la-row[data-id="${app.id}"]`)).toContainText('nur für die Lehrkraft');

    // nobody else may change it, not the review either
    expect((await fr.post('/api/lernapp_catalog_hidden', { data: { id: app.id, hidden: false } })).status()).not.toBe(200);
    expect((await app.admin.post('/api/lernapp_catalog_hidden', { data: { id: app.id, hidden: false } })).status()).not.toBe(200);

    // she shares it again: listed for everyone, and can be given again
    const teacher = await playwrightRequest.newContext({ baseURL });
    await apiLogin(teacher, ACCOUNTS.teacher);
    expect((await teacher.post('/api/lernapp_catalog_hidden', { data: { id: app.id, hidden: 'nein' } })).status()).not.toBe(200);
    expect((await teacher.post('/api/lernapp_catalog_hidden', { data: { id: app.id, hidden: false } })).status()).toBe(200);
    await teacher.dispose();
    await other.reload();
    await expect(other.locator(`#lernapps_catalog .pv-la-row[data-id="${app.id}"]`)).toBeVisible();
    expect((await (await fr.post('/api/lernapp_assign', { data: give })).json()).ok).toBe(true);
  } finally {
    await removeApp(app);
    await fr.dispose();
  }
});

// »settings« in lernapp.json: the teacher chooses when giving the app, each
// choice explained, with the app's picture of what it means; the app gets
// the choice in ready() – opened directly too (the newest assignment)
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', 'base64');
const SUBTRAKTION = {
  key: 'subtraktion', label: 'Schriftliche Subtraktion', type: 'choice', default: 'uebertrag',
  description: 'Wie die App schriftlich subtrahiert.',
  options: [
    { value: 'uebertrag', label: 'Mit Übertrag', description: 'Der Übertrag steht klein in der nächsten Spalte.', example: 'einstellungen/uebertrag.png' },
    { value: 'entbuendeln', label: 'Mit Entbündeln', description: 'Eine Ziffer wird gestrichen, darüber steht, was bleibt.', example: 'einstellungen/entbuendeln.png' },
  ],
};

test('Lern-Apps freischalten: Einstellungen der App, mit Beispielbild, kommen bei der App an', async ({ page, newUserPage, baseURL }, testInfo) => {
  const app = await activeApp(baseURL, testInfo, 'einst', {
    manifest: { settings: [SUBTRAKTION, { key: 'bis', label: 'Größter Faktor', type: 'number', min: 5, max: 20, default: 10 }] },
    files: { 'einstellungen/uebertrag.png': PNG, 'einstellungen/entbuendeln.png': PNG },
  });
  try {
    // a student opens the app before anything was given: the defaults
    const max = await newUserPage();
    await login(max, ACCOUNTS.schueler);
    const settingsInApp = async () => {
      await max.goto(app.url);
      let info: any = null;
      await expect.poll(async () => {
        try {
          info = await max.evaluate(() => (window as any).LernApp.ready());
        } catch (e) {
          info = null;
        }
        return info !== null && new URL(max.url()).hostname.startsWith(app.id);
      }, { timeout: 20000 }).toBe(true);
      return info.settings;
    };
    expect(await settingsInApp()).toEqual({ subtraktion: 'uebertrag', bis: 10 });

    await login(page, FR);
    await page.goto('/lernapps');
    const m = await assignDialog(page, app.id);
    const settings = m.getByTestId('lernapp_assign_settings');
    await expect(settings).toBeVisible();
    await expect(settings.locator('h6')).toHaveText('Einstellungen der App');
    const group = settings.locator('fieldset[data-key="subtraktion"]');
    await expect(group.locator('legend')).toHaveText('Schriftliche Subtraktion');
    await expect(group).toContainText('Wie die App schriftlich subtrahiert.');
    const cards = group.locator('.pv-la-choice');
    await expect(cards).toHaveCount(2);
    await expect(cards.nth(0)).toContainText('Mit Übertrag (Standard)');
    await expect(cards.nth(0)).toContainText('Der Übertrag steht klein in der nächsten Spalte.');
    await expect(group.getByLabel(/Mit Übertrag/)).toBeChecked();
    // the pictures come from the dashboard (the app's address has its own login)
    const picture = cards.nth(1).locator('img');
    await expect(picture).toHaveAttribute('alt', 'Beispiel: Mit Entbündeln');
    await expect(picture).toHaveAttribute('src', new RegExp(`^/api/lernapp_beispielbild/${app.id}/subtraktion/1\\?v=`));
    const res = await page.request.get((await picture.getAttribute('src'))!);
    expect(res.status(), await res.text()).toBe(200);
    expect(res.headers()['content-type']).toBe('image/png');
    expect(res.headers()['content-security-policy']).toContain('sandbox');
    expect(Buffer.compare(await res.body(), PNG)).toBe(0);
    await picture.scrollIntoViewIfNeeded();
    await expect.poll(() => picture.evaluate((img: HTMLImageElement) => img.complete && img.naturalWidth)).toBe(1);
    // a number out of range: said in the dialog
    await m.locator('#ti_lernapp_course').selectOption(COURSE);
    await settings.locator('#ti_lernapp_setting_bis').fill('30');
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m.locator('#lernapp_assign_error')).toHaveText('»Größter Faktor«: eine Zahl von 5 bis 20.');
    await settings.locator('#ti_lernapp_setting_bis').fill('12');
    await cards.nth(1).click();
    await expect(group.getByLabel(/Mit Entbündeln/)).toBeChecked();
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    // the list says what differs from the default
    const given = page.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`);
    await expect(given.locator('.pv-la-setting-summary')).toHaveText(['Schriftliche Subtraktion: Mit Entbündeln', 'Größter Faktor: 12']);
    // changing it shows the choice
    await given.locator('.pv-lrow-title').click();
    await expect(m).toBeVisible();
    await expect(group.getByLabel(/Mit Entbündeln/)).toBeChecked();
    await expect(settings.locator('#ti_lernapp_setting_bis')).toHaveValue('12');
    // (on phones a sheet without »Abbrechen«)
    await page.keyboard.press('Escape');
    await expect(m).toBeHidden();

    // the student's app: the teacher's choice, opened directly
    expect(await settingsInApp()).toEqual({ subtraktion: 'entbuendeln', bis: 12 });

    // the pictures are for teachers
    expect((await max.request.get(`/api/lernapp_beispielbild/${app.id}/subtraktion/0`)).status()).toBe(403);
    expect((await page.request.get(`/api/lernapp_beispielbild/${app.id}/subtraktion/5`)).status()).toBe(404);
    expect((await page.request.get(`/api/lernapp_beispielbild/${app.id}/bis/0`)).status()).toBe(404);
  } finally {
    await removeApp(app);
  }
});

// »scope": "teacher«: a setting each teacher chooses once for all her
// assignments of the app (»Deine Einstellungen«), not per assignment; the
// student gets the choice of the teacher who gave the app, a teacher
// opening the app her own
test('Lern-Apps Schüleransicht: Stufe 0 mit den Einstellungen der Zuweisung, was die App im Browser speichert, bleibt getrennt', async ({ page, baseURL }, testInfo) => {
  const app = await activeApp(baseURL, testInfo, 'ansicht', {
    manifest: { settings: [{ key: 'bis', label: 'Größter Faktor', type: 'number', min: 5, max: 20, default: 10 }] },
  });
  const fr = await playwrightRequest.newContext({ baseURL });
  await apiLogin(fr, FR);
  const origin = new URL(app.url).origin;
  const ready = async (p: Page) => {
    let info: any = null;
    await expect.poll(async () => {
      try {
        info = await p.evaluate(() => (window as any).LernApp.ready());
      } catch (e) {
        info = null;
      }
      return info !== null && new URL(p.url()).origin === origin;
    }, { timeout: 20000 }).toBe(true);
    return info;
  };
  const give = async (bis: number) => {
    const r = await fr.post('/api/lernapp_assign', { data: { app_id: app.id, kind: 'course', lesson_key: COURSE, due: '', note: '', settings: { bis } } });
    expect(r.status()).toBe(200);
    return ((await r.json()).assignments as any[]).find((x) => x.app_id === app.id && x.settings.bis === bis);
  };
  try {
    const twelve = await give(12);
    const seven = await give(7);
    // what the teacher's browser keeps for the app
    await login(page, FR);
    await page.goto(app.url);
    expect(await ready(page)).toMatchObject({ role: 'teacher', settings: { bis: 10 } });
    await page.evaluate(() => localStorage.setItem('meins', 'bleibt'));
    await page.getByTestId('lernapp_info').click();
    await page.getByTestId('lernapp_farben').getByRole('button', { name: 'dunkel' }).click();

    const view = await page.context().newPage();
    await view.goto(twelve.ansicht_url);
    expect(await ready(view)).toMatchObject({ level: 0, role: 'student', first_name: null, assignment: null, settings: { bis: 12 } });
    await expect(view.getByTestId('lernapp_ansicht')).toBeVisible();
    expect(await view.evaluate(() => localStorage.getItem('meins'))).toBeNull();
    // (the colours she chose for this device count there too)
    await expect(view.locator('html')).toHaveAttribute('data-theme', 'dark');
    await view.evaluate(() => localStorage.setItem('meins', 'ausprobiert'));
    await view.reload();
    await ready(view);
    expect(await view.evaluate(() => localStorage.getItem('meins'))).toBe('ausprobiert');
    // starting over, by the app itself or in the info panel, stays in the view
    await view.evaluate(() => localStorage.clear());
    await view.reload();
    expect(await ready(view)).toMatchObject({ role: 'student', settings: { bis: 12 } });
    expect(await view.evaluate(() => localStorage.getItem('meins'))).toBeNull();
    await view.evaluate(() => localStorage.setItem('meins', 'noch einmal'));
    await view.getByTestId('lernapp_info').click();
    await view.getByTestId('lernapp_zuruecksetzen').click();
    await Promise.all([view.waitForEvent('load'), view.getByTestId('lernapp_zuruecksetzen_ok').click()]);
    expect(await ready(view)).toMatchObject({ role: 'student', settings: { bis: 12 } });
    await expect(view.getByTestId('lernapp_ansicht')).toBeVisible();
    expect(await view.evaluate(() => localStorage.getItem('meins'))).toBeNull();
    // the login ran out: back in the same view
    await view.evaluate(() => Object.keys(sessionStorage).filter((k) => k.endsWith(':token')).forEach((k) => sessionStorage.removeItem(k)));
    await view.context().clearCookies({ name: 'lernapp_zugang' });
    await view.reload();
    expect(await ready(view)).toMatchObject({ role: 'student', settings: { bis: 12 } });
    await expect(view.getByTestId('lernapp_ansicht')).toBeVisible();
    // another assignment in the same tab: its settings, from the beginning
    await view.goto(seven.ansicht_url);
    expect((await ready(view)).settings).toEqual({ bis: 7 });
    expect(await view.evaluate(() => localStorage.getItem('meins'))).toBeNull();
    // an app that fills the window without scrolling: a small bar in the corner
    await view.addInitScript(() => document.addEventListener('DOMContentLoaded', () => { document.body.style.overflow = 'hidden'; }));
    await view.reload();
    await ready(view);
    await expect(view.getByTestId('lernapp_ansicht')).toHaveClass(/ecke/);
    await expect(view.getByTestId('lernapp_ansicht')).toBeInViewport();

    await page.reload();
    await ready(page);
    expect(await page.evaluate(() => localStorage.getItem('meins'))).toBe('bleibt');
  } finally {
    await fr.dispose();
    await removeApp(app);
  }
});

test('Lern-Apps: Einstellungen je Lehrkraft gelten für alle ihre Zuweisungen der App', async ({ page, newUserPage, baseURL }, testInfo) => {
  const app = await activeApp(baseURL, testInfo, 'jelk', {
    manifest: { settings: [{ ...SUBTRAKTION, scope: 'teacher' }, { key: 'bis', label: 'Größter Faktor', type: 'number', min: 5, max: 20, default: 10 }] },
    files: { 'einstellungen/uebertrag.png': PNG, 'einstellungen/entbuendeln.png': PNG },
  });
  const other = await playwrightRequest.newContext({ baseURL });
  try {
    const settingsInApp = async (p: Page) => {
      await p.goto(app.url);
      let info: any = null;
      await expect.poll(async () => {
        try {
          info = await p.evaluate(() => (window as any).LernApp.ready());
        } catch (e) {
          info = null;
        }
        return info !== null && new URL(p.url()).hostname.startsWith(app.id);
      }, { timeout: 20000 }).toBe(true);
      return info.settings;
    };
    const max = await newUserPage();
    await login(max, ACCOUNTS.schueler);
    expect(await settingsInApp(max)).toEqual({ subtraktion: 'uebertrag', bis: 10 });
    // another teacher's choice doesn't count for Fachraum's assignments
    await apiLogin(other, ACCOUNTS.teacher);
    const r = await other.post('/api/lernapp_teacher_settings', { data: { app_id: app.id, settings: { subtraktion: 'entbuendeln' } } });
    expect((await r.json()).ok).toBe(true);

    await login(page, FR);
    await page.goto('/lernapps');
    const m = await assignDialog(page, app.id);
    const settings = m.getByTestId('lernapp_assign_settings');
    const mine = settings.getByTestId('lernapp_assign_my_settings');
    // not a field of the assignment: a line with »Ändern«
    await expect(mine).toContainText('Schriftliche Subtraktion: Mit Übertrag');
    await expect(mine).toContainText('Sie gelten für alle deine Zuweisungen dieser App.');
    await expect(settings.locator('fieldset[data-key="subtraktion"]')).toHaveCount(0);
    await m.locator('#ti_lernapp_course').selectOption(COURSE);
    await settings.locator('#ti_lernapp_setting_bis').fill('12');
    await mine.locator('#bu_lernapp_assign_my_settings').click();
    const d = page.locator('#lernappMySettingsModal');
    await expect(d).toBeVisible();
    await expect(m).toBeHidden();
    await expect(d.locator('#lernapp_my_settings_app')).toHaveText(app.title);
    const group = d.locator('fieldset[data-key="subtraktion"]');
    await expect(group.getByLabel(/Mit Übertrag/)).toBeChecked();
    await group.locator('.pv-la-choice').nth(1).click();
    await d.locator('#bu_save_lernapp_my_settings').click();
    await expect(d).toBeHidden();
    // back in the dialog, with what was filled in
    await expect(m).toBeVisible();
    await expect(mine).toContainText('Schriftliche Subtraktion: Mit Entbündeln');
    await expect(m.locator('#ti_lernapp_course')).toHaveValue(COURSE);
    await expect(settings.locator('#ti_lernapp_setting_bis')).toHaveValue('12');
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    // the assignment's list names what belongs to the assignment only
    const given = page.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`);
    await expect(given.locator('.pv-la-setting-summary')).toHaveText(['Größter Faktor: 12']);

    expect(await settingsInApp(max)).toEqual({ subtraktion: 'entbuendeln', bis: 12 });

    // changed under »Alle Apps«: counts for the assignment already given
    await page.locator('#bu_lernapps_tab_alle').click();
    await page.locator(`#lernapps_catalog .pv-la-row[data-id="${app.id}"] .bu_lernapp_my_settings`).click();
    await expect(d).toBeVisible();
    await expect(group.getByLabel(/Mit Entbündeln/)).toBeChecked();
    await group.locator('.pv-la-choice').nth(0).click();
    await d.locator('#bu_save_lernapp_my_settings').click();
    await expect(d).toBeHidden();
    await expect(page.locator('#lernappAssignModal')).toBeHidden();
    expect(await settingsInApp(max)).toEqual({ subtraktion: 'uebertrag', bis: 12 });

    // a teacher opening the app: her own choice, the rest the defaults
    const torstenson = await newUserPage();
    await login(torstenson, ACCOUNTS.teacher);
    expect(await settingsInApp(torstenson)).toEqual({ subtraktion: 'entbuendeln', bis: 10 });

    // checked on the server; for teachers only
    const bad = await page.request.post('/api/lernapp_teacher_settings', { data: { app_id: app.id, settings: { subtraktion: 'borgen' } } });
    expect(await bad.json()).toMatchObject({ ok: false, message: '»Schriftliche Subtraktion«: Bitte wähle eine der Möglichkeiten.' });
    expect((await max.request.post('/api/lernapp_teacher_settings', { data: { app_id: app.id, settings: {} } })).status()).not.toBe(200);
  } finally {
    await other.dispose();
    await removeApp(app);
  }
});

// from an app: a teacher chose topics or tasks there; the link opens the
// assign dialog with these settings filled in, the rest as always
test('Lern-Apps zuweisen über einen Link der App: die Einstellungen sind eingetragen, der Rest wie immer', async ({ page, baseURL }, testInfo) => {
  const AUFGABEN = { key: 'aufgaben', label: 'Nur diese Aufgaben', type: 'lines', max_items: 50, max_length: 60, default: [] };
  const app = await activeApp(baseURL, testInfo, 'link', {
    manifest: { settings: [SUBTRAKTION, { key: 'bis', label: 'Größter Faktor', type: 'number', min: 5, max: 20, default: 10 }, AUFGABEN] },
    files: { 'einstellungen/uebertrag.png': PNG, 'einstellungen/entbuendeln.png': PNG },
  });
  try {
    await login(page, FR);
    const einstellungen = { subtraktion: 'entbuendeln', bis: 12, aufgaben: ['10-01-trigonometrie/TR-03', '10-01-trigonometrie/TR-05'], unbekannt: 'x' };
    await page.goto(`/lernapps?zuweisen=${app.id}&einstellungen=${encodeURIComponent(JSON.stringify(einstellungen))}`);
    const m = page.locator('#lernappAssignModal');
    await expect(m).toBeVisible();
    await expect(m.locator('#lernapp_assign_title')).toHaveText('App zuweisen');
    await expect(m.locator('#lernapp_assign_app')).toHaveText(app.title);
    const settings = m.getByTestId('lernapp_assign_settings');
    await expect(settings.locator('fieldset[data-key="subtraktion"]').getByLabel(/Mit Entbündeln/)).toBeChecked();
    await expect(settings.locator('#ti_lernapp_setting_bis')).toHaveValue('12');
    await expect(settings.locator('#ti_lernapp_setting_aufgaben')).toHaveValue('10-01-trigonometrie/TR-03\n10-01-trigonometrie/TR-05');
    await expect(m.locator('#lernapp_assign_error')).toBeHidden();
    // the address no longer carries it: reloading doesn't open it again
    expect(new URL(page.url()).search).toBe('');
    // who, as always
    await m.locator('#ti_lernapp_course').selectOption(COURSE);
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    const given = page.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`);
    const summary = given.locator('.pv-la-setting-summary');
    await expect(summary).toHaveCount(3);
    await expect(summary.nth(0)).toHaveText('Schriftliche Subtraktion: Mit Entbündeln');
    await expect(summary.nth(1)).toHaveText('Größter Faktor: 12');
    await expect(summary.nth(2)).toContainText('Nur diese Aufgaben');
    await page.reload();
    await expect(m).toBeHidden();

    // settings that can't be read: the defaults, and the dialog says so
    await page.goto(`/lernapps?zuweisen=${app.id}&einstellungen=%7Bkaputt`);
    await expect(m).toBeVisible();
    await expect(m.locator('#lernapp_assign_error')).toHaveText('Die Einstellungen aus dem Link ließen sich nicht lesen. Eingetragen sind die Standardwerte der App.');
    await expect(settings.locator('#ti_lernapp_setting_bis')).toHaveValue('10');
    await page.keyboard.press('Escape');
    await expect(m).toBeHidden();

    // an app that isn't under »Alle Apps«
    await page.goto('/lernapps?zuweisen=gibt-es-nicht');
    await expect(dashboardDialog(page)).toContainText('Die App »gibt-es-nicht« steht nicht unter »Alle Apps«.');
    await expect(m).toBeHidden();
  } finally {
    await removeApp(app);
  }
});

// what a »lines« setting names, summed up in »Zuweisen«: the number of tasks
// (each once, also when two topics share it) and the estimated time, with
// the app's »count_setting« the one each student needs; from the app's file
// (group, tasks, minutes, in)
test('Lern-Apps zuweisen: die Auswahl mit der Zahl der Aufgaben und geschätzter Zeit', async ({ page, baseURL }, testInfo) => {
  const AUFGABEN = { key: 'aufgaben', label: 'Nur diese Aufgaben', type: 'lines', max_items: 100, max_length: 60, default: [] };
  const ANZAHL = { key: 'anzahl', label: 'Anzahl der Aufgaben', type: 'number', min: 1, max: 50, default: 10 };
  const RASTER = [
    { key: 'tr', label: 'Trigonometrie: alles', group: 'Trigonometrie', tasks: 10, minutes: 30 },
    { key: 'tr/TR-03', label: 'TR-03: Sinus', group: 'Trigonometrie', tasks: 2, minutes: 5, in: ['tr'] },
    { key: 'br/BR-01', label: 'Brüche erweitern', group: 'Brüche', tasks: 4, minutes: null },
    { key: 'pz', label: 'Prozent', tasks: 1, minutes: 3 },
    // two topics that share two of their tasks: 4 together, not 6
    { key: 'ge/A', label: 'Winkel', group: 'Geometrie', tasks: 3, minutes: 30 },
    { key: 'ge/B', label: 'Dreiecke', group: 'Geometrie', tasks: 3, minutes: 30 },
    ...[['ge/A'], ['ge/A', 'ge/B'], ['ge/A', 'ge/B'], ['ge/B']].map((topics, i) => (
      { key: `ge/${i}`, label: `Aufgabe ${i}`, group: 'Geometrie', tasks: 1, minutes: 10, in: topics })),
  ];
  const app = await activeApp(baseURL, testInfo, 'zeit', {
    manifest: {
      level: 2, purpose: 'Deine Lehrkraft sieht, welche Aufgaben du gelöst hast.', capabilities: [], settings: [ANZAHL, AUFGABEN],
      results: [{ key: 'themen', label: 'Themen', type: 'grid', rows_from: 'raster.json', rows_setting: 'aufgaben', count_setting: 'anzahl',
        values: [{ key: 'offen', label: 'noch offen' }, { key: 'geloest', label: 'gelöst' }] }],
    },
    files: { 'raster.json': Buffer.from(JSON.stringify(RASTER)) },
  });
  const student = await playwrightRequest.newContext({ baseURL });
  try {
    await login(page, FR);
    const einstellungen = { aufgaben: ['tr/TR-03', 'br/BR-01', 'fehlt'], anzahl: 4 };
    await page.goto(`/lernapps?zuweisen=${app.id}&einstellungen=${encodeURIComponent(JSON.stringify(einstellungen))}`);
    const m = page.locator('#lernappAssignModal');
    await expect(m).toBeVisible();
    const field = m.locator('.pv-la-setting[data-key="aufgaben"]');
    const list = field.getByTestId('lernapp_rows_list');
    const time = m.locator('.pv-la-setting[data-key="anzahl"]').getByTestId('lernapp_rows_time');
    // one time only, at the number of tasks; a row without minutes counts as the others per task (2.5)
    await expect(list.locator('.pv-la-rows-group')).toHaveText(['Trigonometrie: 2 Aufgaben', 'Brüche: 4 Aufgaben']);
    await expect(time).toHaveText('Jede:r löst 4 von 6 Aufgaben, das dauert etwa 10 Minuten.');
    await expect(list).toContainText('1 Eintrag kennt die App nicht, er zählt nicht.');
    // the number per student changes the time at once
    await m.locator('#ti_lernapp_setting_anzahl').fill('2');
    await expect(time).toHaveText('Jede:r löst 2 von 6 Aufgaben, das dauert etwa 5 Minuten.');
    // the text stays editable; the list follows it
    const text = field.locator('#ti_lernapp_setting_aufgaben');
    await expect(text).toBeHidden();
    await field.getByRole('button', { name: 'Als Text bearbeiten' }).click();
    await expect(text).toBeVisible();
    await expect(text).toHaveValue('tr/TR-03\nbr/BR-01\nfehlt');
    // a row part of another chosen one (»in«) counts there only
    await text.fill('tr\ntr/TR-03\npz');
    await expect(list.locator('.pv-la-rows-group')).toHaveText(['Trigonometrie: 10 Aufgaben', 'Prozent: 1 Aufgabe']);
    await expect(time).toHaveText('Jede:r löst 2 von 11 Aufgaben, das dauert etwa 6 Minuten.');
    await expect(list).not.toContainText('kennt die App nicht');
    await text.fill('');
    await expect(list).toHaveText('Noch nichts ausgewählt.');
    await expect(time).toBeHidden();
    // a task two chosen topics share counts once
    await text.fill('ge/A\nge/B');
    await expect(list.locator('.pv-la-rows-group')).toHaveText(['Geometrie: 4 Aufgaben']);
    await expect(time).toHaveText('Jede:r löst 2 von 4 Aufgaben, das dauert etwa 20 Minuten.');
    await m.locator('#ti_lernapp_setting_anzahl').fill('10');
    await expect(time).toHaveText('Jede:r löst alle 4 Aufgaben, das dauert etwa 40 Minuten.');
    await m.locator('#ti_lernapp_setting_anzahl').fill('1');
    await expect(time).toHaveText('Jede:r löst 1 von 4 Aufgaben, das dauert etwa 10 Minuten.');
    await m.locator('#ti_lernapp_setting_anzahl').fill('2');
    await text.fill('pz');
    await expect(list.locator('.pv-la-rows-group')).toHaveText(['Prozent: 1 Aufgabe']);
    await expect(time).toHaveText('Jede:r löst 1 Aufgabe, das dauert etwa 3 Minuten.');
    // saved as always
    await m.locator('#ti_lernapp_course').selectOption(COURSE);
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    const given = page.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`);
    await expect(given.locator('.pv-la-setting-summary')).toHaveText(['Anzahl der Aufgaben: 2', 'Nur diese Aufgaben: 1 Eintrag']);

    // for teachers only
    await apiLogin(student, ACCOUNTS.schueler);
    expect((await student.post('/api/lernapp_rows_list', { data: { app_id: app.id, key: 'aufgaben', items: ['tr'] } })).status()).not.toBe(200);
  } finally {
    await student.dispose();
    await removeApp(app);
  }
});

// level 2, a grid with rows per assignment (doc/Lern-Apps.md, »Zeilen je
// Zuweisung«): the rows are the tasks the teacher chose in the assignment's
// settings, the labels come from the app's file; the app reports keys only
test('Lern-Apps Raster je Zuweisung: Zeilen aus den Einstellungen, Namen aus der Datei der App', async ({ page, newUserPage, request, baseURL }, testInfo) => {
  const student = testInfo.project.name === 'mobile' ? ELLI : ACCOUNTS.schueler;
  const name = testInfo.project.name === 'mobile' ? 'Elli Mustermann' : 'Max Mustermann';
  const AUFGABEN = { key: 'aufgaben', label: 'Nur diese Aufgaben', type: 'lines', max_items: 50, max_length: 60, default: [] };
  const RASTER = [
    { key: '10-01-trigonometrie/TR-03', label: 'TR-03: Sinus' },
    { key: '10-01-trigonometrie/TR-05', label: 'TR-05: Kosinus' },
    { key: 'TR-07', label: 'TR-07: Tangens' },
  ];
  const app = await activeApp(baseURL, testInfo, 'raster', {
    manifest: {
      level: 2, purpose: 'Deine Lehrkraft sieht, welche Aufgaben du gelöst hast.', capabilities: [], settings: [AUFGABEN],
      results: [{ key: 'aufgaben', label: 'Aufgaben', type: 'grid', rows_from: 'raster.json', rows_setting: 'aufgaben',
        values: [{ key: 'offen', label: 'noch offen' }, { key: 'geloest', label: 'gelöst' }] }],
    },
    files: { 'raster.json': Buffer.from(JSON.stringify(RASTER)) },
  });
  const fr = await playwrightRequest.newContext({ baseURL });
  await apiLogin(fr, FR);
  const assign = async (aufgaben: string[]) => {
    const r = await fr.post('/api/lernapp_assign', { data: { app_id: app.id, kind: 'course', lesson_key: COURSE, due: '', note: '', settings: { aufgaben } } });
    expect(r.status()).toBe(200);
    return ((await r.json()).assignments as any[]).filter((x) => x.app_id === app.id).map((x) => x.id as string);
  };
  try {
    const [chosen] = await assign(['TR-07', 'gibt-es-nicht', '10-01-trigonometrie/TR-03']);
    const none = (await assign([])).find((x) => x !== chosen) as string;

    // the student, through the assignment: only its rows
    await login(page, student);
    const origin = new URL(app.url).origin;
    await page.goto(`${app.url}?freischaltung=${chosen}`);
    await expect.poll(async () => {
      try {
        return new URL(page.url()).origin === origin && (await page.evaluate(() => (window as any).LernApp.ready())) !== null;
      } catch (e) {
        return false;
      }
    }, { timeout: 20000 }).toBe(true);
    const token = await page.evaluate((key: string) => sessionStorage.getItem(key), `lernapp:${app.id}:token`);
    const put = (freischaltung: string, aufgaben: object) => request.put('/api/lernapp/v1/result', {
      headers: { Authorization: `Bearer ${token}`, Origin: origin },
      data: { freischaltung, ergebnis: { erledigt: false, aufgaben } },
    });
    const left = async (freischaltung: string, aufgaben: object) => {
      const r = await put(freischaltung, aufgaben);
      expect(r.status()).toBe(200);
      return (await r.json()).weggelassen?.was;
    };
    // nothing chosen: no rows to report
    expect(await left(none, { 'TR-07': 'geloest' })).toEqual(['»aufgaben«, Zeile »TR-07«']);
    expect((await fr.post('/api/lernapp_feedback', { data: { id: none } })).status()).toBe(200);
    // chosen, but no such value; in the file, but not chosen: left out
    expect(await left(chosen, { 'TR-07': 'super' })).toEqual(['»aufgaben«, Zeile »TR-07«']);
    expect(await left(chosen, { 'TR-07': 'geloest', '10-01-trigonometrie/TR-03': 'offen', '10-01-trigonometrie/TR-05': 'offen' }))
      .toEqual(['»aufgaben«, Zeile »10-01-trigonometrie/TR-05«']);

    // the teacher: one chip per chosen task, in the order chosen, named from the file
    const teacher = await newUserPage();
    await login(teacher, FR);
    await teacher.goto('/lernapps#freigeschaltet');
    await listAction(teacher, teacher.locator(`#lernapps_assignments .pv-la-row[data-id="${chosen}"]`), 'Rückmeldungen');
    const modal = teacher.locator('#lernappFeedbackModal');
    await expect(modal).toBeVisible();
    const chips = modal.getByTestId('la_feedback_results').locator('tbody', { hasText: name }).locator('.pv-la-chip');
    await expect(chips).toHaveText(['TR-07: Tangens', 'TR-03: Sinus']);
    await expect(chips.nth(0)).toHaveAttribute('data-level', 'high');
    await expect(chips.nth(1)).toHaveAttribute('data-level', 'low');
    await expect(modal).not.toContainText('TR-05');
    await expect(modal.locator('.pv-la-feedback-legend')).toContainText('Aufgaben:');
    await teacher.keyboard.press('Escape');
    await expect(modal).toBeHidden();
    // the assignment without chosen tasks: no grid
    await listAction(teacher, teacher.locator(`#lernapps_assignments .pv-la-row[data-id="${none}"]`), 'Rückmeldungen');
    await expect(modal).toBeVisible();
    await expect(modal.getByTestId('la_feedback_results').locator('thead th')).toHaveText(['Name', 'Stand']);
    await expect(modal.locator('.pv-la-feedback-legend')).toHaveCount(0);
    await teacher.keyboard.press('Escape');

    // the student sees her own line the same way (one assignment per app
    // in her list: the other one goes)
    expect((await fr.post('/api/lernapp_assignment_delete', { data: { id: none } })).status()).toBe(200);
    await page.goto('/lernapps');
    await page.locator(`#lernapps_assigned .pv-la-row[data-app="${app.id}"] [data-testid="la_feedback"]`).click();
    const mine = page.locator('#lernappFeedbackModal');
    await expect(mine).toBeVisible();
    await expect(mine.getByTestId('la_feedback_results').locator('tbody tr .pv-la-chip')).toHaveText(['TR-07: Tangens', 'TR-03: Sinus']);
    await page.keyboard.press('Escape');
    const feedback = await page.request.post('/api/lernapp_feedback_mine', { data: { id: chosen, app_id: app.id } });
    expect(feedback.status()).toBe(200);
    const f = (await feedback.json()).feedback;
    expect(f.results[0].rows).toEqual([RASTER[2], RASTER[0]]);
    expect(f.students).toEqual([{ name: 'Du', klasse: '5a', status: 'begonnen', ergebnis: { aufgaben: { 'TR-07': 'geloest', '10-01-trigonometrie/TR-03': 'offen' } } }]);
  } finally {
    await fr.dispose();
    await removeApp(app);
  }
});

// as many rows as the teacher chose: the overview folds a long grid (per
// value how many rows have it, every chip on request)
test('Lern-Apps Raster je Zuweisung: viele Zeilen, in der Übersicht eingeklappt', async ({ page, newUserPage, request, baseURL }, testInfo) => {
  const student = testInfo.project.name === 'mobile' ? ELLI : ACCOUNTS.schueler;
  const name = testInfo.project.name === 'mobile' ? 'Elli Mustermann' : 'Max Mustermann';
  const RASTER = Array.from({ length: 150 }, (_, i) => ({ key: `e/T-${String(i + 1).padStart(3, '0')}`, label: `T-${String(i + 1).padStart(3, '0')}: Brüche` }));
  const app = await activeApp(baseURL, testInfo, 'r100', {
    manifest: {
      level: 2, purpose: 'Deine Lehrkraft sieht, welche Aufgaben du gelöst hast.', capabilities: [],
      settings: [{ key: 'aufgaben', label: 'Nur diese Aufgaben', type: 'lines', max_items: 200, max_length: 60, default: [] }],
      results: [{ key: 'themen', label: 'Themen', type: 'grid', rows_from: 'raster.json', rows_setting: 'aufgaben',
        values: [{ key: 'neu', label: 'neu' }, { key: 'arbeit', label: 'in Arbeit' }, { key: 'klappt', label: 'klappt' }] }],
    },
    files: { 'raster.json': Buffer.from(JSON.stringify(RASTER)) },
  });
  const fr = await playwrightRequest.newContext({ baseURL });
  await apiLogin(fr, FR);
  try {
    const r = await fr.post('/api/lernapp_assign', { data: { app_id: app.id, kind: 'course', lesson_key: COURSE, due: '', note: '', settings: { aufgaben: RASTER.map((x) => x.key) } } });
    const chosen = ((await r.json()).assignments as any[]).find((x) => x.app_id === app.id).id as string;
    await login(page, student);
    const origin = new URL(app.url).origin;
    await page.goto(`${app.url}?freischaltung=${chosen}`);
    await expect.poll(async () => {
      try {
        return new URL(page.url()).origin === origin && (await page.evaluate(() => (window as any).LernApp.ready())) !== null;
      } catch (e) {
        return false;
      }
    }, { timeout: 20000 }).toBe(true);
    const token = await page.evaluate((key: string) => sessionStorage.getItem(key), `lernapp:${app.id}:token`);
    const put = (themen: object) => request.put('/api/lernapp/v1/result', {
      headers: { Authorization: `Bearer ${token}`, Origin: origin },
      data: { freischaltung: chosen, ergebnis: { erledigt: false, themen } },
    });
    const values: Record<string, string> = {};
    RASTER.slice(0, 141).forEach((x, i) => { values[x.key] = ['neu', 'arbeit', 'klappt'][i % 3]; });
    expect((await put(values)).status()).toBe(200);

    const teacher = await newUserPage();
    await login(teacher, FR);
    await teacher.goto('/lernapps#freigeschaltet');
    await listAction(teacher, teacher.locator(`#lernapps_assignments .pv-la-row[data-id="${chosen}"]`), 'Rückmeldungen');
    const modal = teacher.locator('#lernappFeedbackModal');
    await expect(modal).toBeVisible();
    const line = modal.getByTestId('la_feedback_results').locator('tbody', { hasText: name });
    await expect(line.getByTestId('la_grid_counts').locator('.pv-la-chip')).toHaveText(['neu: 47', 'in Arbeit: 47', 'klappt: 47', 'keine Angabe: 9']);
    const chips = line.locator('.pv-la-grid:not([data-testid]) .pv-la-chip');
    await expect(chips.first()).toBeHidden();
    await line.getByRole('button', { name: 'Alle 150 zeigen' }).click();
    await expect(chips).toHaveCount(150);
    await expect(chips.nth(0)).toHaveText('T-001: Brüche');
    await expect(chips.nth(149)).toHaveAttribute('data-level', 'none');
    await line.getByRole('button', { name: 'Weniger zeigen' }).click();
    await expect(chips.first()).toBeHidden();
  } finally {
    await fr.dispose();
    await removeApp(app);
  }
});

// what helps a teacher (doc/Lern-Apps.md, »Was die Lehrkraft sieht«): a
// table counts per topic what went wrong, a grid's value may ask for
// attention; for the class the most frequent first, and who
test('Lern-Apps Auswertung: Tabelle und hervorgehobene Werte, für die Klasse und je Schüler:in', async ({ page, newUserPage, baseURL }) => {
  const TOPICS = ['Terme aufstellen', 'Terme umformen', 'Gleichungen lösen', 'Gleichungen aufstellen', 'Brüche kürzen', 'Brüche addieren', 'Prozente',
    'Zinsen', 'Dreiecke', 'Vierecke', 'Kreise', 'Körper', 'Daten', 'Zufall'];
  const RASTER = TOPICS.map((label, i) => ({ key: `t/T-${i + 1}`, label }));
  const T = (i: number) => `t/T-${i}`;
  const SPALTEN = [{ key: 'vorzeichen', label: 'Vorzeichen' }, { key: 'klammer', label: 'Klammern' }, { key: 'einheit', label: 'Einheit' }];
  const FEHLER = { key: 'fehler', label: 'Daran üben wir noch', type: 'table', rows_from: 'raster.json', columns: SPALTEN };
  const app = await activeApp(baseURL, test.info(), 'tabelle', {
    manifest: {
      level: 2, purpose: 'Deine Lehrkraft sieht, was schon klappt.', capabilities: [],
      settings: [{ key: 'themen', label: 'Themen', type: 'lines', max_items: 200, max_length: 60, default: [] }],
      teacher_view: [{ key: 'geloest', label: 'Gelöste Aufgaben' }, FEHLER],
      results: [
        { key: 'geloest', label: 'Gelöste Aufgaben' }, { key: 'von', label: 'Verlangte Aufgaben' },
        { key: 'themen', label: 'Themen', type: 'grid', rows_from: 'raster.json', rows_setting: 'themen',
          values: [{ key: 'neu', label: 'noch nicht geübt' }, { key: 'hakt', label: 'noch schwierig', mark: 'attention' }, { key: 'arbeit', label: 'in Arbeit' }, { key: 'klappt', label: 'klappt' }] },
        { ...FEHLER, rows_setting: 'themen' },
      ],
    },
    files: { 'raster.json': Buffer.from(JSON.stringify(RASTER)) },
  });
  const fr = await playwrightRequest.newContext({ baseURL });
  await apiLogin(fr, FR);
  const origin = new URL(app.url).origin;
  // a student opens the app through the assignment; it reports as apps do
  const reports = async (p: Page, id: string, ergebnis: object, werte: object) => {
    await p.goto(`${app.url}?freischaltung=${id}`);
    await expect.poll(async () => {
      try {
        return new URL(p.url()).origin === origin && (await p.evaluate(() => (window as any).LernApp.ready())).assignment.id;
      } catch (e) {
        return false;
      }
    }, { timeout: 20000 }).toBe(id);
    const answered = ['result', 'report'].map((kind) => p.waitForResponse((r) => r.url().endsWith(`/api/lernapp/v1/${kind}`) && r.request().method() === 'PUT'));
    await p.evaluate(async ([e, w]) => {
      const L = (window as any).LernApp;
      // (the newest counts, both go out)
      await L.result({ erledigt: false, geloest: 0, von: 10 });
      await L.report({ geloest: 0 });
      await L.result(e);
      await L.report(w);
    }, [ergebnis, werte]);
    for (const r of await Promise.all(answered)) expect(r.status()).toBe(200);
  };
  try {
    const r = await fr.post('/api/lernapp_assign', { data: { app_id: app.id, kind: 'course', lesson_key: COURSE, due: '', note: '', settings: { themen: RASTER.slice(0, 13).map((x) => x.key) } } });
    expect(r.status()).toBe(200);
    const id = ((await r.json()).assignments as any[]).find((x) => x.app_id === app.id).id as string;
    await login(page, ACCOUNTS.schueler);
    const reported = page.waitForRequest((q) => q.url().endsWith('/api/lernapp/v1/fehler') && q.method() === 'PUT');
    await reports(page, id,
      // topic 14 isn't part of the assignment: left out, the rest counts
      { erledigt: false, geloest: 6, von: 10, themen: { [T(1)]: 'klappt', [T(2)]: 'hakt', [T(3)]: 'hakt', [T(4)]: 'arbeit' },
        fehler: { [T(3)]: { vorzeichen: 3, klammer: 1 }, [T(2)]: { klammer: 2, einheit: 0 }, [T(14)]: { einheit: 1 } } },
      { geloest: 8, fehler: { [T(3)]: { vorzeichen: 3 }, [T(14)]: { einheit: 1 } } });
    // … and the app's teacher hears of it
    expect((await reported).postDataJSON().text).toBe('result(): nicht gezählt, weil lernapp.json oder die Zuweisung es nicht kennt: »fehler«, Zeile »t/T-14«');
    // what the app gets wrong itself is refused in the page
    const refused = await page.evaluate(async (ergebnisse: object[]) => {
      const out: string[] = [];
      for (const e of ergebnisse) await (window as any).LernApp.result({ erledigt: false, ...e }).then(() => out.push('ok'), (x: Error) => out.push(x.message));
      return out;
    }, [{ fehler: { [T(1)]: { tippfehler: 1 } } }, { fehler: { [T(1)]: { klammer: 1.5 } } }, { fehler: 3 }]);
    expect(refused[0]).toContain('unbekannte Spalte »tippfehler«');
    expect(refused[1]).toContain('keine ganze Zahl ab 0');
    expect(refused[2]).toContain('»fehler« ist ein Objekt mit den Zeilen');
    // the info button: what the teacher sees, with the table's columns
    await page.getByTestId('lernapp_info').click();
    await expect(page.getByTestId('lernapp_werte')).toContainText('Daran üben wir noch (Vorzeichen, Klammern, Einheit)');

    const elli = await newUserPage();
    await login(elli, ELLI);
    await reports(elli, id,
      { erledigt: true, geloest: 10, von: 10, themen: { [T(1)]: 'klappt', [T(2)]: 'klappt', [T(3)]: 'hakt' }, fehler: { [T(3)]: { vorzeichen: 1 } } },
      { geloest: 10, fehler: { [T(3)]: { vorzeichen: 1 } } });

    const teacher = await newUserPage();
    await login(teacher, FR);
    await teacher.goto('/lernapps#freigeschaltet');
    await listAction(teacher, teacher.locator(`#lernapps_assignments .pv-la-row[data-id="${id}"]`), 'Rückmeldungen');
    const modal = teacher.locator('#lernappFeedbackModal');
    await expect(modal).toBeVisible();
    const part = modal.getByTestId('la_feedback_results');
    // the class: of those who practised, the most frequent first; who
    const common = part.getByTestId('la_table_counts');
    await expect(common.locator('tbody tr').nth(0).locator('td')).toHaveText(['Gleichungen lösen', 'Vorzeichen', '2 von 2']);
    await expect(common.locator('tbody tr').nth(1).locator('td')).toHaveText(['Terme umformen', 'Klammern', '1 von 2']);
    await expect(common.locator('tbody tr')).toHaveCount(3);
    await common.getByRole('button', { name: '1 von 2' }).first().click();
    await expect(common.locator('.pv-la-names')).toHaveText('Max Mustermann');
    await common.getByRole('button', { name: '1 von 2' }).first().click();
    await expect(common.locator('.pv-la-names')).toHaveCount(0);
    // the grid of the assignment for the class: first where it's still hard
    const grid = part.locator('.pv-la-class-part').getByTestId('la_grid_counts');
    await expect(grid.locator('tbody tr').nth(0).locator('td')).toHaveText(['Gleichungen lösen', '–', '2', '–', '–']);
    await expect(grid.locator('tbody tr').nth(1).locator('td')).toHaveText(['Terme umformen', '–', '1', '–', '1']);
    await expect(grid.locator('thead .ti-alert-circle')).toHaveCount(1);
    // topics nobody practised: on request
    await expect(grid.locator('tbody tr:visible')).toHaveCount(4);
    await grid.getByRole('button', { name: 'Alle 13 zeigen' }).click();
    await expect(grid.locator('tbody tr:visible')).toHaveCount(13);
    // each student: what is still hard by name, the mistakes as text
    const max = part.getByTestId('la_feedback_results_table').locator('tbody', { hasText: 'Max Mustermann' });
    await expect(max.getByTestId('la_grid_notice').locator('.pv-la-chip')).toHaveText(['Terme umformen', 'Gleichungen lösen']);
    await expect(max.getByTestId('la_grid_counts').locator('.pv-la-chip')).toHaveText(['in Arbeit: 1', 'klappt: 1', 'keine Angabe: 9']);
    await expect(max.locator('.pv-la-line')).toHaveText(['Gleichungen lösen: Vorzeichen 3, Klammern 1', 'Terme umformen: Klammern 2']);
    // the week: every topic counts, shown are those with something
    const week = modal.getByTestId('la_feedback_weeks');
    await expect(week).toContainText(/2 von \d+ haben geübt/);
    await expect(week.getByTestId('la_table_counts').locator('tbody tr')).toHaveCount(2);
    await expect(week.getByTestId('la_table_counts').locator('tbody tr').nth(1).locator('td')).toHaveText(['Zufall', 'Einheit', '1 von 2']);
    await teacher.keyboard.press('Escape');

    // the student: the same line, nothing about the class
    await page.goto('/lernapps');
    await page.locator(`#lernapps_assigned .pv-la-row[data-app="${app.id}"] [data-testid="la_feedback"]`).click();
    const mine = page.locator('#lernappFeedbackModal');
    await expect(mine).toBeVisible();
    await expect(mine.getByTestId('la_feedback_results').locator('.pv-la-line')).toHaveText(['Gleichungen lösen: Vorzeichen 3, Klammern 1', 'Terme umformen: Klammern 2']);
    await expect(mine.locator('.pv-la-class-part')).toHaveCount(0);
    await expect(mine).not.toContainText('Elli');
  } finally {
    await fr.dispose();
    await removeApp(app);
  }
});
