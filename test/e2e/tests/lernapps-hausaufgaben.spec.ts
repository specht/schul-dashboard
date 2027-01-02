import { test, expect, login, apiLogin, showDayInTimetable, timetableEntries, dashboardDialog, ACCOUNTS, ROLE_ACCOUNTS } from './fixtures';
import { request as playwrightRequest, APIRequestContext, Page } from '@playwright/test';
import { activeApp, removeApp } from './lernapps-apps';

// Lern-Apps as homework (doc/Lern-Apps.md, »Hausaufgaben«;
// include/lernapp_hausaufgaben.rb): switched on for a course, an app has its
// button in the Kursbuch beside »Nextcloud«; homework for the course or for
// single students stands among all other homework. Exercises are chosen in the
// app itself and come back (LernApp.choose()), a small app has a short list.
//
// Example data: Fachraum (Fr) teaches Naturwissenschaften in 5a (Max, Elli,
// Mallory); Clarke teaches Latein LK in 11/12, Alice (11) is in it.
const FR = 'fachraum@beispielschule.de';
const ELLI = ROLE_ACCOUNTS.sv;
const COURSE = 'Nawi_5a';
const COURSE_NAME = 'Naturwissenschaften (5a)';

const TASKS = [
  { key: 'brueche', label: 'Brüche', group: 'Brüche', tasks: 3, minutes: 24, grades: [5, 6] },
  { key: 'brueche/a', label: 'Anteile ablesen', group: 'Brüche', tasks: 1, minutes: 6, in: ['brueche'] },
  { key: 'brueche/b', label: 'Erweitern und kürzen', group: 'Brüche', tasks: 1, minutes: 8, in: ['brueche'] },
  { key: 'brueche/c', label: 'Brüche addieren', group: 'Brüche', tasks: 1, minutes: 10, in: ['brueche'] },
  { key: 'zahlen', label: 'Große Zahlen', group: 'Zahlen', tasks: 2, minutes: 9, grades: [5] },
  { key: 'ableitung', label: 'Ableitungsregeln', group: 'Analysis', tasks: 8, minutes: 60, grades: [11], course: 'LK' },
];
const SETTINGS = (choose: boolean) => [
  { key: 'anzahl', label: 'So viele Aufgaben lösen', type: 'number', min: 1, max: 50, default: 2 },
  { key: 'aufgaben', label: 'Themen und Aufgaben', type: 'tasks', from: 'aufgaben.json', count_setting: 'anzahl', ...(choose ? { choose: true } : {}) },
];
const FILES = { 'aufgaben.json': Buffer.from(JSON.stringify(TASKS)) };
// an app with its own page for choosing: it ticks two exercises on a click
const CHOOSER = {
  ...FILES,
  'index.html': Buffer.from(`<!doctype html><html lang="de"><head><meta charset="utf-8"><title>Auswahl</title><meta name="viewport" content="width=device-width">
<script src="_lernapp/lernapp-1.js"></script><script src="app.js" defer></script></head>
<body><h1>Aufgaben</h1><button id="zwei">Zwei Aufgaben ankreuzen</button> <button id="keine">Keine</button> <button id="weg">Andere Seite</button></body></html>`),
  'app.js': Buffer.from(`LernApp.ready().then(() => {
    const on = (id, f) => { document.getElementById(id).onclick = f; };
    on('zwei', () => LernApp.choose({ tasks: ['brueche/a', 'zahlen'], count: 3, text: '3 Aufgaben', details: 'aus 2 Themen' }));
    on('keine', () => LernApp.choose({ tasks: [] }));
    on('weg', () => LernApp.choose(null));
  });`),
};

async function as(baseURL: string | undefined, email: string) {
  const c = await playwrightRequest.newContext({ baseURL });
  await apiLogin(c, email);
  return c;
}

// the next lesson of the course from tomorrow on: {offset, datum}
async function nextLesson(page: Page) {
  await page.goto(`/lessons/${COURSE}`);
  return page.evaluate(() => {
    const t = new Date(Date.now() + 86400000);
    const from = `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')}`;
    const spans = (window as any).time_span_for_lesson_offset;
    const offset = Object.keys(spans).map(Number).filter((o) => spans[o].datum >= from).sort((a, b) => a - b)[0];
    return { offset, datum: spans[offset].datum as string };
  });
}

// »5.1.«
const short = (iso: string) => iso.split('-').map(Number).slice(1).reverse().join('.') + '.';

async function openLesson(page: Page, offset: number) {
  // (a new address, not only another fragment: the page loads again)
  await page.goto('about:blank');
  await page.goto(`/lessons/${COURSE}#${offset}`);
  await expect(page.locator('#kb_lernapps')).toBeVisible();
}

async function homework(c: APIRequestContext, app: string) {
  const r = await c.post('/api/refresh_start_page', { data: {} });
  expect(r.status()).toBe(200);
  const todo = (await r.json()).todo;
  return { homework: (todo.lernapps as any[]).filter((x) => x.app_id === app), start: (todo.items as any[]).filter((x) => x.kind === 'lernapp') };
}

async function appReady(page: Page, url: string) {
  let info: any = null;
  await expect.poll(async () => {
    try {
      info = await page.evaluate(() => (window as any).LernApp.ready());
    } catch (e) {
      info = null;
    }
    return info !== null && new URL(page.url()).origin === new URL(url).origin;
  }, { timeout: 20000 }).toBe(true);
  return info;
}

test('Lern-Apps Hausaufgaben: für den Kurs einschalten, im Kursbuch stellen, für alle und für einzelne; bei den Schüler:innen unter »Hausaufgaben«', async ({ page, newUserPage, baseURL }, testInfo) => {
  test.setTimeout(120_000);
  const app = await activeApp(baseURL, testInfo, 'ha', { manifest: { settings: SETTINGS(false) }, files: FILES });
  try {
    // switched on for the course
    await login(page, FR);
    await page.goto('/lernapps#alle');
    const row = page.locator(`#lernapps_catalog .pv-la-row[data-id="${app.id}"]`);
    await row.locator('.bu_lernapp_switch').click();
    const sw = page.locator('#lernappSwitchModal');
    await expect(sw).toBeVisible();
    await expect(sw.getByLabel(COURSE_NAME)).not.toBeChecked();
    await sw.getByLabel(COURSE_NAME).check();
    await sw.locator('#bu_save_lernapp_switch').click();
    await expect(sw).toBeHidden();
    await expect(row.locator('.pv-la-switched')).toHaveText(`Eingeschaltet für ${COURSE_NAME}`);
    // the students may practise, there is nothing to do yet
    const max = await newUserPage();
    await login(max, ACCOUNTS.schueler);
    await max.goto('/lernapps');
    await expect(max.locator(`#lernapps_assigned .pv-la-row[data-app="${app.id}"]`)).toBeVisible();
    expect((await homework(max.request, app.id)).homework).toEqual([]);

    // the Kursbuch: its button, for the lesson
    const { offset, datum } = await nextLesson(page);
    await openLesson(page, offset);
    const box = page.locator(`.pv-kb-app[data-app="${app.id}"]`);
    const button = box.getByTestId('kb_lernapp');
    await expect(button.getByText(app.title)).toBeVisible();
    await button.click();
    const m = page.locator('#lernappAssignModal');
    await expect(m).toBeVisible();
    await expect(m.locator('#lernapp_assign_title')).toContainText('Hausaufgabe zur Stunde am');
    await expect(m.locator('#lernapp_assign_title')).toContainText(short(datum));
    await expect(m.locator('#ti_lernapp_kind_course')).toBeChecked();
    // (course and date are the lesson's)
    await expect(m.locator('#ti_lernapp_course')).toBeHidden();
    await expect(m.locator('#ti_lernapp_due')).toBeHidden();
    // what is for other years comes last
    const list = m.getByTestId('lernapp_tasks');
    await expect(list.locator('.pv-la-tasks-others')).toHaveText('Für andere Klassenstufen');
    await expect(list.locator('.pv-la-task').last()).toContainText('Ableitungsregeln');
    await expect(m.getByTestId('lernapp_rows_list')).toContainText('Noch nichts ausgewählt.');
    await expect(m.getByTestId('lernapp_task_given')).toHaveCount(0);
    await list.getByLabel('Erweitern und kürzen').check();
    await list.getByLabel('Brüche addieren').check();
    await expect(m.locator('.pv-la-rows-group')).toHaveText(['Brüche: 2 Aufgaben']);
    await expect(m.getByTestId('lernapp_rows_time')).toHaveText('Jede:r löst beide Aufgaben, das dauert etwa 20 Minuten.');
    await m.locator('#ti_lernapp_assign_note').fill('Denk an den Hauptnenner.');
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    const lines = page.locator(`#kb_lernapps .pv-kb-app[data-app="${app.id}"] ~ .pv-kb-app-line`);
    await expect(lines).toHaveCount(1);
    await expect(lines.first()).toContainText('2 Aufgaben, etwa 20 Minuten (Denk an den Hauptnenner.)');

    // one student needs more: the same dialog; what the course had is marked
    await button.click();
    await expect(m).toBeVisible();
    await m.locator('#ti_lernapp_kind_students').check();
    await m.locator('#lernapp_students').getByLabel(/^Max/).check();
    await expect(list.locator('.pv-la-task[data-key="brueche/b"]').getByTestId('lernapp_task_given')).toHaveText(`schon aufgegeben zum ${short(datum)}`);
    await expect(list.locator('.pv-la-task[data-key="brueche"]').getByTestId('lernapp_task_given')).toHaveText(`2 davon schon aufgegeben zum ${short(datum)}`);
    await expect(list.locator('.pv-la-task[data-key="zahlen"]').getByTestId('lernapp_task_given')).toHaveCount(0);
    await list.getByLabel('Erweitern und kürzen').check();
    await expect(m.getByTestId('lernapp_rows_again')).toContainText(`Erweitern und kürzen: schon aufgegeben zum ${short(datum)}`);
    // (a topic brings its parts along)
    await list.getByLabel(/^Brüche3 Aufgaben/).check();
    await expect(list.getByLabel('Anteile ablesen')).toBeChecked();
    await expect(list.getByLabel('Anteile ablesen')).toBeDisabled();
    await list.getByLabel(/^Brüche3 Aufgaben/).uncheck();
    await list.getByLabel('Große Zahlen').check();
    await expect(m.getByTestId('lernapp_rows_again')).toHaveCount(0);
    await m.locator('#bu_save_lernapp_assign').click();
    await expect(m).toBeHidden();
    await expect(lines).toHaveCount(2);
    await expect(lines.nth(1)).toContainText('für eine Person');

    // »Deine Kurse«: by course, the app and its homework
    await page.goto('/lernapps#freigeschaltet');
    const given = page.locator('#lernapps_assignments .pv-la-course', { has: page.locator(`[data-app="${app.id}"]`) });
    await expect(given).toHaveCount(1);
    await expect(given.locator(`[data-app="${app.id}"] .pv-lrow-facts`).first()).toHaveText('eingeschaltet');
    await expect(given.locator(`[data-app="${app.id}"]`)).toHaveCount(3);

    // Max: both among all homework, his own one marked; nothing twice under »Zu erledigen«
    const data = await homework(max.request, app.id);
    expect(data.homework.map((x) => [x.due, x.lesson_key, x.personal, x.tasks, x.done])).toEqual([[datum, COURSE, false, 2, false], [datum, COURSE, true, 2, false]]);
    expect(data.start.filter((x) => x.title === app.title)).toEqual([]);
    await max.goto('/');
    const entries = max.locator('[data-testid="lernapp_hw"]:visible').filter({ hasText: app.title });
    await expect(entries).toHaveCount(2);
    await expect(entries.nth(0)).toContainText(`Naturwissenschaften: ${app.title}, 2 Aufgaben`);
    await expect(entries.nth(0)).toContainText('Denk an den Hauptnenner.');
    await expect(entries.nth(0)).toContainText('Geplanter Zeitaufwand: etwa');
    await expect(entries.nth(1)).toContainText('extra für dich');
    await expect(entries.nth(0).getByTestId('lernapp_hw_open')).toHaveAttribute('href', new RegExp(`^${app.url.replace(/\./g, '\\.')}\\?freischaltung=`));
    // ticked off by himself; it stays
    await expect(entries.nth(0).getByTestId('lernapp_hw_done')).toContainText('noch nicht erledigt');
    await entries.nth(0).getByTestId('lernapp_hw_done').click();
    await entries.nth(0).getByRole('button', { name: 'erledigt', exact: true }).click();
    await expect(entries.nth(0).getByTestId('lernapp_hw_done')).not.toContainText('noch nicht');
    await max.reload();
    await expect(entries.nth(0).getByTestId('lernapp_hw_done')).not.toContainText('noch nicht');
    await expect(entries.nth(1).getByTestId('lernapp_hw_done')).toContainText('noch nicht erledigt');
    // in the lesson of that day, with a button to the app
    await showDayInTimetable(max, new Date(`${datum}T12:00:00`));
    await timetableEntries(max, new Date(`${datum}T12:00:00`)).filter({ hasText: /N(awi|aturwissenschaften)/ }).first().click();
    const lesson = max.locator('.modal.show');
    await expect(lesson).toContainText('Denk an den Hauptnenner.');
    await expect(lesson.getByTestId('lernapp_hw_open')).toHaveCount(2);

    // Elli: only what all do
    const elli = await as(baseURL, ELLI);
    expect((await homework(elli, app.id)).homework.map((x) => x.personal)).toEqual([false]);
    // the app's rules for »erledigt«: only students, only their own homework
    const own = data.homework.find((x) => x.personal).id;
    expect((await elli.post('/api/lernapp_homework_done', { data: { id: own, done: true } })).status()).not.toBe(200);
    expect((await page.request.post('/api/lernapp_homework_done', { data: { id: own, done: true } })).status()).not.toBe(200);
    await elli.dispose();

    // removed in the Kursbuch, after a confirmation
    await openLesson(page, offset);
    await expect(lines).toHaveCount(2);
    await lines.nth(0).getByRole('button', { name: 'Entfernen' }).click();
    await dashboardDialog(page).getByRole('button', { name: 'Entfernen' }).click();
    await expect(lines).toHaveCount(1);
    expect((await homework(max.request, app.id)).homework.map((x) => x.personal)).toEqual([true]);

    // switched off, after a confirmation: the homework stays
    await page.goto('/lernapps#alle');
    await row.locator('.bu_lernapp_switch').click();
    await expect(sw.getByLabel(COURSE_NAME)).toBeChecked();
    await sw.getByLabel(COURSE_NAME).uncheck();
    await sw.locator('#bu_save_lernapp_switch').click();
    await dashboardDialog(page).getByRole('button', { name: 'Ausschalten' }).click();
    await expect(sw).toBeHidden();
    await expect(row.locator('.pv-la-switched')).toHaveCount(0);
    expect((await homework(max.request, app.id)).homework).toHaveLength(1);
  } finally {
    await removeApp(app);
  }
});

// a button that closes its own tab: the tab may be gone before the click
// has returned
async function clickToClose(p: Page, testId: string) {
  const closed = p.waitForEvent('close');
  await p.getByTestId(testId).click({ noWaitAfter: true }).catch((e) => { if (!p.isClosed()) throw e; });
  await closed;
}

test('Lern-Apps Hausaufgaben: Aufgaben in der App auswählen, unten »Übernehmen«, zurück im Dashboard', async ({ page, baseURL }, testInfo) => {
  test.setTimeout(120_000);
  const app = await activeApp(baseURL, testInfo, 'wahl', { manifest: { settings: SETTINGS(true) }, files: CHOOSER });
  const fr = await as(baseURL, FR);
  const context = page.context();
  try {
    // given before: the app hears of it
    const due = new Date(Date.now() + 3 * 86400000).toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
    const before = await fr.post('/api/lernapp_assign', { data: { app_id: app.id, kind: 'course', lesson_key: COURSE, due, note: '', settings: { anzahl: 1, aufgaben: ['brueche/b'] } } });
    expect((await before.json()).ok).toBe(true);

    await login(page, FR);
    await page.goto('/lernapps#alle');
    const assign = page.locator(`#lernapps_catalog .pv-la-row[data-id="${app.id}"] .bu_lernapp_assign`);
    await assign.click();
    const m = page.locator('#lernappAssignModal');
    await expect(m).toBeVisible();
    await m.locator('#ti_lernapp_course').selectOption(COURSE);
    await m.locator('#ti_lernapp_assign_note').fill('Bitte bis Montag.');
    // the app's own page, not a list here
    await expect(m.getByTestId('lernapp_tasks')).toHaveCount(0);
    const chooser = async () => {
      const popup = context.waitForEvent('page');
      await m.getByTestId('lernapp_choose').click();
      const p = await popup;
      const errors: string[] = [];
      p.on('pageerror', (e) => errors.push(e.message));
      const info = await appReady(p, app.url);
      expect(errors).toEqual([]);
      return { p, info };
    };

    // over the login page, with what the dialog knows
    let { p, info } = await chooser();
    expect(info.choose).toEqual({ tasks: [], count: 2, grades: [5], course: null, given: [{ key: 'brueche/b', date: due }] });
    const bar = p.getByTestId('lernapp_auswahl');
    await expect(bar).toContainText('Noch nichts ausgewählt');
    await expect(bar.getByTestId('lernapp_auswahl_fuer')).toHaveText(`Für ${COURSE_NAME}`);
    await expect(bar.getByTestId('lernapp_auswahl_uebernehmen')).toBeDisabled();
    await p.locator('#zwei').click();
    await expect(bar.getByTestId('lernapp_auswahl_zahl')).toHaveText('3 Aufgaben');
    await expect(bar.getByTestId('lernapp_auswahl_details')).toHaveText('aus 2 Themen');
    // at the lower edge, whole, and the info button isn't under it
    // (once it has slid in)
    await bar.evaluate((b) => Promise.all(b.getAnimations().map((x) => x.finished)));
    const size = p.viewportSize()!;
    const place = (await bar.boundingBox())!;
    expect(place.y).toBeGreaterThan(size.height / 2);
    expect(place.y + place.height).toBeLessThanOrEqual(size.height);
    expect(place.x).toBeGreaterThanOrEqual(0);
    expect(place.x + place.width).toBeLessThanOrEqual(size.width);
    await p.getByTestId('lernapp_info').click({ trial: true });
    // while she looks at a single task: one line, the selection stays
    await p.locator('#weg').click();
    await expect(bar.getByTestId('lernapp_auswahl_details')).toBeHidden();
    await expect(bar.getByTestId('lernapp_auswahl_abbrechen')).toBeHidden();
    await expect(bar.getByTestId('lernapp_auswahl_zahl')).toHaveText('3 Aufgaben');
    expect((await bar.boundingBox())!.height).toBeLessThan(70);
    await p.locator('#zwei').click();
    await expect(bar.getByTestId('lernapp_auswahl_details')).toBeVisible();
    // it survives a reload
    await p.reload();
    expect((await appReady(p, app.url)).choose).not.toBeNull();
    await p.locator('#zwei').click();
    // taken over by the waiting dialog, the tab closes
    await clickToClose(p, 'lernapp_auswahl_uebernehmen');
    await expect(m.getByTestId('lernapp_choose_hint')).toHaveText('Auswahl übernommen.');
    await expect(m.locator('.pv-la-rows-group')).toHaveText(['Brüche: 1 Aufgabe', 'Zahlen: 2 Aufgaben']);
    await expect(m.locator('#ti_lernapp_setting_anzahl')).toHaveValue('3');
    await expect(m.locator('#ti_lernapp_assign_note')).toHaveValue('Bitte bis Montag.');

    // again, and »Abbrechen«: the dialog stays as it is
    ({ p, info } = await chooser());
    expect(info.choose).toMatchObject({ tasks: ['brueche/a', 'zahlen'], count: 3 });
    await p.locator('#keine').click();
    await clickToClose(p, 'lernapp_auswahl_abbrechen');
    await expect(m.locator('.pv-la-rows-group')).toHaveText(['Brüche: 1 Aufgabe', 'Zahlen: 2 Aufgaben']);

    // the dashboard's tab was closed meanwhile: the dialog opens over there, as it was
    ({ p } = await chooser());
    await p.locator('#zwei').click();
    const login_page = await context.newPage();
    await page.close();
    await p.getByTestId('lernapp_auswahl_uebernehmen').click();
    const there = p.locator('#lernappAssignModal');
    await expect(there).toBeVisible({ timeout: 15000 });
    await expect(there.locator('#ti_lernapp_course')).toHaveValue(COURSE);
    await expect(there.locator('#ti_lernapp_assign_note')).toHaveValue('Bitte bis Montag.');
    await expect(there.locator('.pv-la-rows-group')).toHaveText(['Brüche: 1 Aufgabe', 'Zahlen: 2 Aufgaben']);
    await there.locator('#bu_save_lernapp_assign').click();
    await expect(there).toBeHidden();
    const row = p.locator(`#lernapps_assignments .pv-la-row[data-app="${app.id}"]`, { hasText: 'Bitte bis Montag.' });
    await expect(row.locator('.pv-lrow-facts')).toContainText('3 Aufgaben, etwa 15 Minuten');

    // started in the app itself: the bar comes with the first exercise
    await login_page.goto(app.url);
    expect((await appReady(login_page, app.url)).choose).toBeNull();
    const own = login_page.getByTestId('lernapp_auswahl');
    await expect(own).toBeHidden();
    await login_page.locator('#zwei').click();
    await expect(own.getByTestId('lernapp_auswahl_uebernehmen')).toHaveText('Als Hausaufgabe stellen');
    await expect(own.getByTestId('lernapp_auswahl_abbrechen')).toHaveCount(0);
    await login_page.locator('#weg').click();
    await expect(own).toBeHidden();
    await login_page.locator('#zwei').click();
    await own.getByTestId('lernapp_auswahl_uebernehmen').click();
    const fresh = login_page.locator('#lernappAssignModal');
    await expect(fresh).toBeVisible({ timeout: 15000 });
    await expect(fresh.locator('#ti_lernapp_assign_note')).toHaveValue('');
    await expect(fresh.locator('.pv-la-rows-group')).toHaveText(['Brüche: 1 Aufgabe', 'Zahlen: 2 Aufgaben']);
  } finally {
    await fr.dispose();
    await removeApp(app);
  }
});

test('Lern-Apps Hausaufgaben: nur eigene Kurse; verschobene Stunden nehmen sie mit; die App kennt Klassenstufe und LK', async ({ page, newUserPage, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  test.setTimeout(120_000);
  const app = await activeApp(baseURL, testInfo, 'ha-regeln', {
    // (from level 1 on an app hears who opens it)
    manifest: { level: 1, purpose: 'Die App merkt sich, was du geübt hast.', capabilities: [], subject: 'Latein', settings: SETTINGS(false) },
    files: FILES,
  });
  const fr = await as(baseURL, FR);
  const max = await as(baseURL, ACCOUNTS.schueler);
  try {
    // switching on: teachers, their own courses
    const sw = (c: APIRequestContext, courses: string[]) => c.post('/api/lernapp_switch', { data: { app_id: app.id, courses } });
    expect((await sw(fr, ['Ma_5a'])).status()).not.toBe(200);
    expect((await sw(max, [COURSE])).status()).not.toBe(200);
    expect((await sw(fr, [COURSE])).status()).toBe(200);
    // twice: still one
    expect(((await (await sw(fr, [COURSE])).json()).assignments as any[]).filter((x) => x.app_id === app.id)).toHaveLength(1);
    // the exercises: for teachers
    const tasks = { app_id: app.id, key: 'aufgaben', given: ['brueche/b'] };
    expect((await max.post('/api/lernapp_tasks', { data: tasks })).status()).not.toBe(200);
    const rows = (await (await fr.post('/api/lernapp_tasks', { data: tasks })).json()).rows as any[];
    expect(rows.map((r) => r.key)).toEqual(TASKS.map((t) => t.key));
    expect(rows.filter((r) => r.given).map((r) => [r.key, r.given.tasks, r.given.all])).toEqual([['brueche', 1, false], ['brueche/b', 1, true]]);

    // homework of a lesson: a lesson put in before it moves it, and back
    await login(page, FR);
    const { offset, datum } = await nextLesson(page);
    const r = await fr.post('/api/lernapp_assign', { data: { app_id: app.id, kind: 'course', lesson_key: COURSE, lesson_offset: offset, due: datum, note: '', settings: { aufgaben: ['zahlen'] } } });
    expect((await r.json()).ok).toBe(true);
    const due = async () => (await homework(max, app.id)).homework.map((x) => x.due);
    expect(await due()).toEqual([datum]);
    const later = await page.evaluate(([o, d]) => {
      const spans = (window as any).time_span_for_lesson_offset;
      let n = Number(o);
      while (spans[n] && spans[n].datum === d) n += 1;
      return { shift: n - Number(o), datum: spans[n].datum as string };
    }, [offset, datum] as const);
    expect((await fr.post('/api/insert_lesson', { data: { lesson_key: COURSE, offset, shift: later.shift } })).status()).toBe(200);
    try {
      await expect.poll(due, { timeout: 30000 }).toEqual([later.datum]);
    } finally {
      const offsets = Array.from({ length: later.shift }, (_, i) => offset + i);
      expect((await fr.post('/api/delete_lessons', { data: { lesson_key: COURSE, offsets } })).status()).toBe(200);
    }
    await expect.poll(due, { timeout: 30000 }).toEqual([datum]);

    // ready(): the year, and LK or GK of the app's subject
    const alice = await newUserPage();
    await login(alice, ACCOUNTS.schueler_oberstufe);
    await alice.goto(app.url);
    expect(await appReady(alice, app.url)).toMatchObject({ role: 'student', grade: 11, course: 'LK', choose: null });
  } finally {
    await fr.dispose();
    await max.dispose();
    await removeApp(app);
  }
});
