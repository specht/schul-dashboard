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
// Mallory); Torstensonin (Ta) leads class 11 (Alice and the test students,
// more than five).

const DASHBOARD = 'http://localhost:8125';
const STUFE_1 = 'http://beispiel-stufe-1.apps.localhost:8125';
const STUFE_2 = 'http://beispiel-stufe-2.apps.localhost:8125';
const LOKAL_2 = 'http://lokal-stufe-2.apps.localhost:8125';
const APP = 'beispiel-stufe-2';
const FR = 'fachraum@beispielschule.de';
const TA = 'torstensonin@beispielschule.de';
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
    const resultRow = results.locator('tbody tr', { hasText: name });
    await expect(resultRow.locator('td')).toHaveText([`${name} (5a)`, 'begonnen', '2']);
    // the sum for the course, no mean (it shouldn't read like a grade)
    await expect(results.locator('tfoot tr')).toHaveCount(1);
    await expect(results.locator('tfoot tr').first()).toContainText('Summe');
    await expect(modal).not.toContainText('Mittelwert');
    // this week: the numbers and the grid, per student and for the course
    const weeks = modal.getByTestId('la_feedback_weeks');
    await expect(weeks.locator('#ti_lernapp_feedback_week option').first()).toHaveText(/^Diese Woche ab /);
    const weekRow = weeks.getByTestId('la_feedback_week_table').locator('tbody tr', { hasText: name });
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
    await expect(modal.getByTestId('la_feedback_results').locator('tbody tr', { hasText: name }).locator('td'))
      .toHaveText([`${name} (5a)`, 'erledigt', '10']);

    // the student sees her own line, the same way
    await page.goto('/lernapps');
    await page.locator(`#lernapps_assigned .pv-la-row[data-app="${APP}"] [data-testid="la_feedback"]`).click();
    const mine = page.locator('#lernappFeedbackModal');
    await expect(mine).toBeVisible();
    await expect(mine.locator('#lernapp_feedback_sub')).toContainText('deine Zeile');
    await expect(mine.getByTestId('la_feedback_results').locator('tbody tr')).toHaveCount(1);
    await expect(mine.getByTestId('la_feedback_results').locator('tbody tr td')).toHaveText(['Du', 'erledigt', '10']);
    await expect(mine.getByTestId('la_feedback_results')).not.toContainText('nicht begonnen');
    await expect(mine.getByTestId('la_feedback_week_table').locator('tbody tr')).toHaveCount(1);
    await expect(mine.getByTestId('la_feedback_week_table').locator('tbody tr td').nth(1)).toHaveText('10');
    await page.keyboard.press('Escape');
    await expect(mine).toBeHidden();
  } finally {
    await unassign(fr, id);
  }
});

test('Lern-Apps Rückmeldung: nur deklarierte Zahlen, nur von Schüler:innen der Freischaltung, Summen ab fünf', async ({ page, newUserPage, request, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  const ta = await teacherContext(baseURL, TA);
  const fr = await teacherContext(baseURL, FR);
  const forClass = await assign(ta, { kind: 'class', klasse: '11' });
  const forCourse = await assign(fr, { kind: 'course', lesson_key: COURSE });
  try {
    // Alice in class 11: sums for the common goal (more than five in the class)
    await login(page, ACCOUNTS.schueler_oberstufe, { fresh: true });
    const info = await openApp(page, `${STUFE_2}/?freischaltung=${forClass}`);
    expect(info.assignment).toEqual({ id: forClass, start: null, class_totals: { geloest: 0 } });
    const token = await tokenOf(page, APP);
    const headers = { Authorization: `Bearer ${token}`, Origin: STUFE_2 };
    const put = (path: string, data: object) => request.put(`${DASHBOARD}/api/lernapp/v1/${path}`, { headers, data });

    // report(): declared numbers and grids only
    expect((await put('report', { werte: { name: 1 } })).status()).toBe(422);
    expect((await put('report', { werte: { richtig: 'viele' } })).status()).toBe(422);
    expect((await put('report', { werte: { reihen: { r11: 'sicher' } } })).status()).toBe(422);
    expect((await put('report', { werte: { reihen: { r2: 'super' } } })).status()).toBe(422);
    expect((await put('report', { werte: { richtig: 4, reihen: { r2: 'sicher', r3: 'neu' } } })).status()).toBe(200);

    // result(): only for an assignment that reaches her, with »erledigt«
    expect((await put('result', { freischaltung: 'gibtesnicht123', ergebnis: { erledigt: false } })).status()).toBe(403);
    expect((await put('result', { freischaltung: forCourse, ergebnis: { erledigt: false } })).status()).toBe(403);
    expect((await put('result', { freischaltung: forClass, ergebnis: { geloest: 3 } })).status()).toBe(422);
    expect((await put('result', { freischaltung: forClass, ergebnis: { erledigt: false, von: 3 } })).status()).toBe(422);
    expect((await put('result', { freischaltung: forClass, ergebnis: { erledigt: false, geloest: 7 } })).status()).toBe(200);
    // the sum, never single values
    await page.reload();
    expect((await ready(page)).assignment).toEqual({ id: forClass, start: null, class_totals: { geloest: 7 } });
    await expect(page.locator('#zusammen')).toHaveText('Zusammen habt ihr schon 7 Aufgaben gelöst.');
    // opened without (or with someone else's) assignment: none
    expect((await openApp(page, `${STUFE_2}/`)).assignment).toBeNull();
    expect((await openApp(page, `${STUFE_2}/?freischaltung=${forCourse}`)).assignment).toBeNull();

    // only her teacher sees it, and only students their own line
    const feedback = await ta.post('/api/lernapp_feedback', { data: { id: forClass } });
    expect(feedback.status()).toBe(200);
    const f = (await feedback.json()).feedback;
    const alice = f.students.findIndex((st: any) => st.name.startsWith('Alice'));
    expect(f.students[alice]).toMatchObject({ status: 'begonnen', ergebnis: { geloest: 7 } });
    expect(f.weeks[0].werte[alice]).toEqual({ richtig: 4, reihen: { r2: 'sicher', r3: 'neu' } });
    expect(JSON.stringify(f)).not.toContain('@');
    expect((await fr.post('/api/lernapp_feedback', { data: { id: forClass } })).status()).not.toBe(200);
    expect((await page.request.post(`${DASHBOARD}/api/lernapp_feedback_mine`, { data: { id: forCourse, app_id: APP } })).status()).not.toBe(200);
    const own = await page.request.post(`${DASHBOARD}/api/lernapp_feedback_mine`, { data: { id: forClass, app_id: APP } });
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
    await unassign(ta, forClass);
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
