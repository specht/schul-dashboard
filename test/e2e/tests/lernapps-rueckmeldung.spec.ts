import { test, expect, login, apiLogin, listAction, ACCOUNTS, ROLE_ACCOUNTS } from './fixtures';
import { request as playwrightRequest, APIRequestContext, Page } from '@playwright/test';

// Lern-Apps, level 2 (doc/Lern-Apps.md, »Was die Lehrkraft sieht«): the
// example app test/lernapps/beispiel-stufe-2 reports each week (report())
// and, opened through an assignment, its result (result()); the teacher of
// the assignment sees both on /lernapps, the student sees her own line. The
// seed (seed.cypher) registers the app as active; each test gives it anew
// and takes it back at the end.
//
// Example data: Fachraum (Fr) teaches Naturwissenschaften in 5a (Max, Elli,
// Mallory); Clarke (Cl) teaches 5a too and Latein in 11/12 (Alice, Bob), five
// students together.

const DASHBOARD = 'http://localhost:8125';
const STUFE_1 = 'http://beispiel-stufe-1.apps.localhost:8125';
const STUFE_2 = 'http://beispiel-stufe-2.apps.localhost:8125';
const LOKAL_2 = 'http://lokal-stufe-2.apps.localhost:8125';
const APP = 'beispiel-stufe-2';
const FR = 'fachraum@beispielschule.de';
const CL = ACCOUNTS.admin;
const COURSE = 'Nawi_5a';

async function ready(page: Page) {
  return page.evaluate(() => (window as any).LernApp.ready());
}

// opens an app that logs in over the dashboard (see lernapps-schnittstelle.spec.ts)
async function openApp(page: Page, url: string) {
  await page.goto(url);
  let info: any = null;
  await expect.poll(async () => {
    try {
      info = await ready(page);
    } catch (e) {
      info = null;
    }
    return info !== null && new URL(page.url()).origin === new URL(url).origin;
  }, { timeout: 15000 }).toBe(true);
  return info;
}

async function answerRight(page: Page) {
  await expect(page.locator('#aufgabe')).toHaveText(/×/);
  const task = (await page.locator('#aufgabe').textContent()) as string;
  const [a, b] = task.split('×').map((x) => Number(x.trim()));
  await page.locator('#antwort').fill(String(a * b));
  await page.locator('#pruefen').click();
  await expect(page.locator('#rueckmeldung')).toHaveText('Richtig!');
}

// waits until the app has sent this result (the script waits two seconds,
// and sends a waiting one first when the next comes)
function resultSent(page: Page, geloest: number) {
  return page.waitForResponse((r) => r.url().endsWith('/api/lernapp/v1/result') && r.request().method() === 'PUT' &&
    r.request().postDataJSON().ergebnis.geloest === geloest);
}

async function tokenOf(page: Page, id: string) {
  return page.evaluate((key: string) => sessionStorage.getItem(key), `lernapp:${id}:token`);
}

async function teacherContext(baseURL: string | undefined, email: string) {
  const context = await playwrightRequest.newContext({ baseURL });
  await apiLogin(context, email);
  return context;
}

// gives the app to a group, answers the assignment's id
async function assign(teacher: APIRequestContext, data: object) {
  const r = await teacher.post('/api/lernapp_assign', { data: { app_id: APP, due: '', note: '', ...data } });
  expect(r.status()).toBe(200);
  const assignments = (await r.json()).assignments as any[];
  return assignments.find((x) => x.app_id === APP).id as string;
}

async function unassign(teacher: APIRequestContext, id: string) {
  expect((await teacher.post('/api/lernapp_assignment_delete', { data: { id } })).status()).toBe(200);
  await teacher.dispose();
}

test('Lern-Apps Rückmeldung: über die Freischaltung geöffnet meldet die App, die Lehrkraft sieht es, die Schüler:in ihre eigene Zeile', async ({ page, newUserPage, baseURL }, testInfo) => {
  const student = testInfo.project.name === 'mobile' ? ROLE_ACCOUNTS.sv : ACCOUNTS.schueler;
  const name = testInfo.project.name === 'mobile' ? 'Elli Mustermann' : 'Max Mustermann';
  const fr = await teacherContext(baseURL, FR);
  const id = await assign(fr, { kind: 'course', lesson_key: COURSE });
  try {
    // the student opens it from »Lern-Apps«: through the assignment
    await login(page, student);
    await page.goto('/lernapps');
    const row = page.locator(`#lernapps_assigned .pv-la-row[data-app="${APP}"]`);
    const open = row.locator('[data-testid="la_open"]');
    await expect(open).toHaveAttribute('href', `${STUFE_2}/?freischaltung=${id}`);
    const info = await openApp(page, `${STUFE_2}/?freischaltung=${id}`);
    // fewer than five in the course: no sums for a common goal
    expect(info).toMatchObject({ level: 2, role: 'student', assignment: { id, start: null, class_totals: null } });
    await page.evaluate(() => (window as any).LernApp.reset());
    await page.reload();
    await expect(page.locator('#aufgabe_lk')).toBeVisible();
    await expect(page.locator('#fortschritt')).toHaveText('0 von 10 geschafft.');
    await answerRight(page);
    await Promise.all([resultSent(page, 2), answerRight(page)]);
    await expect(page.locator('#fortschritt')).toHaveText('2 von 10 geschafft.');

    // the info button names the level and what the teacher sees
    await page.getByTestId('lernapp_info').click();
    const panel = page.getByRole('dialog');
    await expect(panel.getByTestId('lernapp_stufe')).toHaveText('Stufe 2: Lernstand und Zahlen für die Lehrkraft');
    await expect(panel).toContainText('Richtige Antworten in der Woche');
    await page.keyboard.press('Escape');

    // the teacher: »Freigeschaltet« → »Rückmeldungen«
    const teacher = await newUserPage();
    await login(teacher, FR);
    await teacher.goto('/lernapps#freigeschaltet');
    await listAction(teacher, teacher.locator(`#lernapps_assignments .pv-la-row[data-id="${id}"]`), 'Rückmeldungen');
    const modal = teacher.locator('#lernappFeedbackModal');
    await expect(modal).toBeVisible();
    await expect(modal.locator('#lernapp_feedback_title')).toHaveText('Einmaleins (Beispiel Stufe 2)');
    const results = modal.getByTestId('la_feedback_results');
    await expect(results).toContainText(/0 erledigt, 1 begonnen, \d+ nicht begonnen/);
    const resultRow = results.locator('tbody', { hasText: name });
    await expect(resultRow.locator('td')).toHaveText([`${name} (5a)`, 'begonnen', '2', 'Extra-Aufgaben']);
    // the sum for the course, no mean (it shouldn't read like a grade)
    await expect(results.locator('tfoot tr')).toHaveCount(1);
    await expect(results.locator('tfoot tr').first()).toContainText('Summe');
    await expect(modal).not.toContainText('Mittelwert');
    // this week: the numbers and the grid, per student and for the course
    const weeks = modal.getByTestId('la_feedback_weeks');
    await expect(weeks.locator('#ti_lernapp_feedback_week option').first()).toHaveText(/^Diese Woche ab /);
    const weekRow = weeks.getByTestId('la_feedback_week_table').locator('tbody', { hasText: name });
    await expect(weekRow.locator('td').nth(1)).toHaveText('2');
    await expect(weekRow.locator('.pv-la-chip')).toHaveCount(10);
    await expect(weekRow.locator('.pv-la-chip[data-level="mid"]')).not.toHaveCount(0);
    await expect(weeks.getByTestId('la_grid_counts')).toContainText('noch nicht geübt');
    await teacher.keyboard.press('Escape');
    await expect(modal).toBeHidden();

    // done after ten
    for (let i = 0; i < 7; i++) await answerRight(page);
    await Promise.all([resultSent(page, 10), answerRight(page)]);
    await expect(page.locator('#fortschritt')).toHaveText('Erledigt! Du kannst trotzdem weiter üben.');
    await teacher.reload();
    await listAction(teacher, teacher.locator(`#lernapps_assignments .pv-la-row[data-id="${id}"]`), 'Rückmeldungen');
    await expect(modal.getByTestId('la_feedback_results').locator('tbody', { hasText: name }).locator('td'))
      .toHaveText([`${name} (5a)`, 'erledigt', '10', 'Extra-Aufgaben']);

    // the student sees her own line, the same way
    await page.goto('/lernapps');
    await page.locator(`#lernapps_assigned .pv-la-row[data-app="${APP}"] [data-testid="la_feedback"]`).click();
    const mine = page.locator('#lernappFeedbackModal');
    await expect(mine).toBeVisible();
    await expect(mine.locator('#lernapp_feedback_sub')).toContainText('deine Zeile');
    await expect(mine.getByTestId('la_feedback_results').locator('tbody tr')).toHaveCount(1);
    await expect(mine.getByTestId('la_feedback_results').locator('tbody tr td')).toHaveText(['Du', 'erledigt', '10']);
    await expect(mine.getByTestId('la_feedback_results')).not.toContainText('nicht begonnen');
    await expect(mine.getByTestId('la_feedback_week_table').locator('tbody')).toHaveCount(1);
    await expect(mine.getByTestId('la_feedback_week_table').locator('tbody tr td').nth(1)).toHaveText('10');
    await page.keyboard.press('Escape');
    await expect(mine).toBeHidden();
  } finally {
    await unassign(fr, id);
  }
});

test('Lern-Apps Rückmeldung: nur deklarierte Zahlen, nur von Schüler:innen der Freischaltung, Summen ab fünf', async ({ page, newUserPage, request, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  const cl = await teacherContext(baseURL, CL);
  const fr = await teacherContext(baseURL, FR);
  const forFive = await assign(cl, {
    kind: 'students',
    emails: [ACCOUNTS.schueler_oberstufe, ACCOUNTS.schueler, ROLE_ACCOUNTS.sv, 'bob.mustermann@mail.beispielschule.de', 'anonymous.2342@mail.beispielschule.de'],
  });
  const forCourse = await assign(fr, { kind: 'course', lesson_key: COURSE });
  try {
    // Alice, one of five: sums for the common goal
    await login(page, ACCOUNTS.schueler_oberstufe, { fresh: true });
    const info = await openApp(page, `${STUFE_2}/?freischaltung=${forFive}`);
    expect(info.assignment).toEqual({ id: forFive, start: null, class_totals: { geloest: 0 } });
    const token = await tokenOf(page, APP);
    const headers = { Authorization: `Bearer ${token}`, Origin: STUFE_2 };
    const put = (path: string, data: object) => request.put(`${DASHBOARD}/api/lernapp/v1/${path}`, { headers, data });

    // report(): declared values only; what isn't is left out and named, the
    // rest counts
    const mixed = await put('report', { werte: { name: 1, richtig: 4, reihen: { r2: 'sicher', r3: 'neu', r4: 'super', r11: 'sicher' } } });
    expect(mixed.status()).toBe(200);
    expect(await mixed.json()).toMatchObject({ weggelassen: { n: 3, was: ['»name«', '»reihen«, Zeile »r4«', '»reihen«, Zeile »r11«'] } });
    expect((await put('report', { werte: [1] })).status()).not.toBe(200);

    // result(): only for an assignment that reaches her, with »erledigt«
    expect((await put('result', { freischaltung: 'gibtesnicht123', ergebnis: { erledigt: false } })).status()).toBe(403);
    expect((await put('result', { freischaltung: forCourse, ergebnis: { erledigt: false } })).status()).toBe(403);
    expect((await put('result', { freischaltung: forFive, ergebnis: { geloest: 3 } })).status()).toBe(422);
    const sent = await put('result', { freischaltung: forFive, ergebnis: { erledigt: false, geloest: 7 } });
    expect(sent.status()).toBe(200);
    expect((await sent.json()).weggelassen).toBeUndefined();
    // the sum, never single values
    await page.reload();
    expect((await ready(page)).assignment).toEqual({ id: forFive, start: null, class_totals: { geloest: 7 } });
    await expect(page.locator('#zusammen')).toHaveText('Zusammen habt ihr schon 7 Aufgaben gelöst.');
    // opened without (or with someone else's) assignment: none
    expect((await openApp(page, `${STUFE_2}/`)).assignment).toBeNull();
    expect((await openApp(page, `${STUFE_2}/?freischaltung=${forCourse}`)).assignment).toBeNull();

    // only her teacher sees it, and only students their own line
    const feedback = await cl.post('/api/lernapp_feedback', { data: { id: forFive } });
    expect(feedback.status()).toBe(200);
    const f = (await feedback.json()).feedback;
    const alice = f.students.findIndex((st: any) => st.name.startsWith('Alice'));
    expect(f.students[alice]).toMatchObject({ status: 'begonnen', ergebnis: { geloest: 7 } });
    expect(f.weeks[0].werte[alice]).toEqual({ richtig: 4, reihen: { r2: 'sicher', r3: 'neu' } });
    // (each student's address once, for »Extra-Aufgaben«)
    expect(f.students[alice].email).toBe(ACCOUNTS.schueler_oberstufe);
    expect(JSON.stringify({ ...f, students: f.students.map(({ email, ...rest }: any) => rest) })).not.toContain('@');
    expect((await fr.post('/api/lernapp_feedback', { data: { id: forFive } })).status()).not.toBe(200);
    expect((await page.request.post(`${DASHBOARD}/api/lernapp_feedback_mine`, { data: { id: forCourse, app_id: APP } })).status()).not.toBe(200);
    const own = await page.request.post(`${DASHBOARD}/api/lernapp_feedback_mine`, { data: { id: forFive, app_id: APP } });
    expect(own.status()).toBe(200);
    expect((await own.json()).feedback.students).toEqual([{ name: 'Du', klasse: '11', status: 'begonnen', ergebnis: { geloest: 7 } }]);

    // teachers don't report; level 1 apps don't either
    const teacher = await newUserPage();
    await login(teacher, FR);
    await openApp(teacher, `${STUFE_2}/`);
    const teacherToken = await tokenOf(teacher, APP);
    expect((await request.put(`${DASHBOARD}/api/lernapp/v1/report`, {
      headers: { Authorization: `Bearer ${teacherToken}`, Origin: STUFE_2 }, data: { werte: { richtig: 1 } } })).status()).toBe(403);
    await openApp(page, `${STUFE_1}/`);
    const levelOne = await tokenOf(page, 'beispiel-stufe-1');
    expect((await request.put(`${DASHBOARD}/api/lernapp/v1/report`, {
      headers: { Authorization: `Bearer ${levelOne}`, Origin: STUFE_1 }, data: { werte: { richtig: 1 } } })).status()).toBe(403);
  } finally {
    await unassign(fr, forCourse);
    // taking it back takes the results along
    await unassign(cl, forFive);
  }
});

test('Lern-Apps Rückmeldung: ohne Plattform zeigt die App, was sie melden würde', async ({ page }) => {
  const logged: string[] = [];
  page.on('console', (m) => { if (m.type() === 'info') logged.push(m.text()); });
  await page.goto(`${LOKAL_2}/?lernapp-debug`);
  expect(await ready(page)).toMatchObject({ level: 2, online: false, assignment: null });
  await expect(page.locator('#aufgabe_lk')).toBeHidden();
  await answerRight(page);
  await expect.poll(() => logged.some((t) => t.startsWith('LernApp.report'))).toBe(true);

  // the test bar opens it as through an assignment
  await page.evaluate(() => sessionStorage.setItem('lernapp-debug:assignment', '1'));
  await page.reload();
  expect((await ready(page)).assignment).toEqual({ id: 'lokal', start: null, class_totals: null });
  await expect(page.locator('#aufgabe_lk')).toBeVisible();
  await answerRight(page);
  await expect(page.locator('#fortschritt')).toHaveText('1 von 10 geschafft.');
  await expect.poll(() => logged.some((t) => t.startsWith('LernApp.result'))).toBe(true);
});

// »Schüleransicht« of an assignment (include/lernapp_ansicht.rb): a tab of
// its own, opened with the button on /lernapps
async function openView(page: Page, id: string) {
  await page.goto('/lernapps#freigeschaltet');
  const opened = page.context().waitForEvent('page');
  await listAction(page, page.locator(`#lernapps_assignments .pv-la-row[data-id="${id}"]`), 'Schüleransicht');
  const view = await opened;
  await expect(view.getByTestId('lernapp_ansicht')).toBeVisible();
  return view;
}

test('Lern-Apps Schüleransicht: die Lehrkraft sieht die App wie ihre Schüler:innen, nichts davon wird gezählt oder gespeichert', async ({ page, baseURL }) => {
  const fr = await teacherContext(baseURL, FR);
  const id = await assign(fr, { kind: 'course', lesson_key: COURSE });
  try {
    // her own state in the app
    await login(page, FR);
    const own = await openApp(page, `${STUFE_2}/`);
    expect(own).toMatchObject({ role: 'teacher', assignment: null });
    expect(own.first_name).toBeTruthy();
    const saved = page.waitForResponse((r) => r.url().endsWith('/api/lernapp/v1/state') && r.request().method() === 'PUT' && r.status() === 200);
    await page.evaluate(async () => {
      const a = (window as any).LernApp;
      await a.load();
      await a.save({ version: 1, beste: 7 });
    });
    await saved;

    const view = await openView(page, id);
    const sent: string[] = [];
    view.on('request', (r) => {
      if (r.url().includes('/api/lernapp/v1/') && !['GET', 'OPTIONS'].includes(r.method())) sent.push(`${r.method()} ${r.url()}`);
    });
    // a student without a name, with the assignment, at the very beginning
    expect(await ready(view)).toMatchObject({
      level: 2, role: 'student', first_name: null, online: true, assignment: { id, start: null, class_totals: null },
    });
    expect(await view.evaluate(() => (window as any).LernApp.load())).toBeNull();
    await expect(view.locator('#aufgabe_lk')).toBeVisible();
    await expect(view.locator('#fortschritt')).toHaveText('0 von 10 geschafft.');
    await expect(view.locator('#gruss')).not.toContainText('Hallo');
    // the bar is above the app, not over it, and the page doesn't scroll sideways
    const bar = (await view.getByTestId('lernapp_ansicht').boundingBox())!;
    const main = (await view.locator('main').boundingBox())!;
    expect(bar.y + bar.height).toBeLessThanOrEqual(main.y + 0.5);
    expect(await view.evaluate(() => document.documentElement.scrollWidth - window.innerWidth)).toBeLessThanOrEqual(0);
    await expect(view.getByTestId('lernapp_ansicht')).toHaveText('SchüleransichtBeenden');
    // the dashboard's token isn't in the address
    expect(view.url()).toBe(`${STUFE_2}/`);

    // trying it: it goes on after a reload, in this tab only
    await answerRight(view);
    await answerRight(view);
    await expect(view.locator('#fortschritt')).toHaveText('2 von 10 geschafft.');
    await view.evaluate(() => (window as any).LernApp.opened('quadrate'));
    // (longer than lernapp-1.js waits before it saves and reports)
    await view.waitForTimeout(2500);
    await view.reload();
    await expect(view.getByTestId('lernapp_ansicht')).toBeVisible();
    await expect(view.locator('#fortschritt')).toHaveText('2 von 10 geschafft.');
    await view.getByTestId('lernapp_info').click();
    await expect(view.getByTestId('lernapp_ansicht_hinweis')).toContainText('wird nicht gezählt');
    await view.keyboard.press('Escape');
    expect(sent).toEqual([]);

    // the server takes nothing from it either, whatever a page sends
    const token = await tokenOf(view, APP);
    const headers = { Authorization: `Bearer ${token}`, Origin: STUFE_2 };
    const v1 = `${DASHBOARD}/api/lernapp/v1`;
    expect((await fr.get(`${v1}/session`, { headers })).status()).toBe(200);
    expect((await fr.get(`${v1}/state`, { headers })).status()).toBe(403);
    expect((await fr.put(`${v1}/state`, { headers, data: { stand: { version: 1 }, revs: [''] } })).status()).toBe(403);
    expect((await fr.delete(`${v1}/state`, { headers })).status()).toBe(403);
    expect((await fr.put(`${v1}/report`, { headers, data: { werte: { richtig: 1 } } })).status()).toBe(403);
    expect((await fr.put(`${v1}/result`, { headers, data: { freischaltung: id, ergebnis: { erledigt: true } } })).status()).toBe(403);
    expect((await fr.put(`${v1}/start`, { headers, data: { start: 'quadrate' } })).status()).toBe(403);
    const f = (await (await fr.post('/api/lernapp_feedback', { data: { id } })).json()).feedback;
    expect(f.students.length).toBeGreaterThan(0);
    expect(JSON.stringify(f)).not.toContain('Fachraum');

    // the end: what was tried is gone, her own state is as it was
    await view.getByTestId('lernapp_ansicht_beenden').click();
    await expect(view).toHaveURL(/\/lernapps#freigeschaltet$/);
    expect((await openApp(view, `${STUFE_2}/`)).role).toBe('teacher');
    await expect(view.getByTestId('lernapp_ansicht')).toHaveCount(0);
    expect(await view.evaluate(() => (window as any).LernApp.load())).toMatchObject({ beste: 7 });
    // and a new view starts from the beginning
    await view.close();
    const again = await openView(page, id);
    await expect(again.locator('#fortschritt')).toHaveText('0 von 10 geschafft.');

    // the assignment is taken back: the view ends with a word, not with the app
    expect((await fr.post('/api/lernapp_assignment_delete', { data: { id } })).status()).toBe(200);
    await again.reload();
    await expect(again.locator('body')).toContainText('Diese Zuweisung gibt es nicht (mehr).');
    await again.close();
  } finally {
    await openApp(page, `${STUFE_2}/`);
    await page.evaluate(() => (window as any).LernApp.reset());
    await fr.post('/api/lernapp_assignment_delete', { data: { id } });
    await fr.dispose();
  }
});

test('Lern-Apps Schüleransicht: nur für die Lehrkraft der Zuweisung, nicht für Schüler:innen', async ({ baseURL, request }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  const fr = await teacherContext(baseURL, FR);
  const other = await teacherContext(baseURL, CL);
  const max = await teacherContext(baseURL, ACCOUNTS.schueler);
  const id = await assign(fr, { kind: 'course', lesson_key: COURSE });
  const url = (app: string, ansicht: string) => `/lernapp/login?app=${app}&ansicht=${ansicht}`;
  const status = async (who: APIRequestContext, path: string) => (await who.get(path, { maxRedirects: 0 })).status();
  try {
    expect(await status(fr, url(APP, id))).toBe(303);
    // without the login: there first, then back here
    const before = await request.get(url(APP, id), { maxRedirects: 0 });
    expect(before.status()).toBe(303);
    expect(decodeURIComponent(before.headers()['location'])).toContain(`ansicht=${id}`);
    expect(await status(other, url(APP, id))).toBe(404);
    expect(await status(max, url(APP, id))).toBe(403);
    expect(await status(fr, url('beispiel-stufe-1', id))).toBe(404);
    expect(await status(fr, url(APP, 'gibtesnicht123'))).toBe(404);
    expect(await status(fr, url(APP, "x'--"))).toBe(404);
  } finally {
    await unassign(fr, id);
    await other.dispose();
    await max.dispose();
  }
});
