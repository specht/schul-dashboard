import { test, expect, apiLogin, login, ACCOUNTS, ROLE_ACCOUNTS } from './fixtures';
import { request as playwrightRequest, APIRequestContext, Page, TestInfo } from '@playwright/test';
import { newRepo, release } from './lernapps-repos';

// Lern-Apps, test mode (doc/Lern-Apps.md, »Testen«; include/lernapp_test.rb):
// the teacher who registered an app tries a checked version of level 1 or 2
// with the dashboard's login at test-<id>.<app domain>/<commit>/ – before
// the app is enabled or a version handed in. She plays the student or the
// teacher; everything goes to test data only, which she sees in »Rückmeldungen
// (Test)« and deletes. Nobody else gets a test login.

const DASHBOARD = 'http://localhost:8125';
const testOrigin = (id: string) => `http://test-${id}.apps.localhost:8125`;

function appId(testInfo: TestInfo, tag: string) {
  return `p${Date.now().toString(36)}-${testInfo.project.name === 'mobile' ? 'm' : 'd'}-${tag}`;
}

// registered (level 2, not enabled), its v1.0.0 checked: [teacher, admin, v1]
async function registeredApp(baseURL: string | undefined, request: APIRequestContext, id: string) {
  const r = newRepo(id, 'beispiel-stufe-2');
  release(r, '1.0.0', 'v1.0.0');
  const teacher = await playwrightRequest.newContext({ baseURL });
  await apiLogin(teacher, ACCOUNTS.teacher);
  const reg = await teacher.post('/api/lernapp_register', {
    data: {
      id, title: `Einmaleins ${id}`, subject: 'Mathematik', repo: r.repo, repo_private: false, level: 2,
      purpose: 'Die App merkt sich, welche Reihen du schon kannst.', capabilities: [], rights_confirmed: true,
    },
  });
  expect((await reg.json()).ok).toBe(true);
  const admin = await playwrightRequest.newContext({ baseURL });
  await apiLogin(admin, ACCOUNTS.admin);
  expect([200, 429]).toContain((await request.post(`${DASHBOARD}/api/lernapp/${id}/fetch`)).status());
  let v1: any = null;
  await expect.poll(async () => {
    const s = await (await request.get(`${DASHBOARD}/lernapps/${id}/status.json`)).json();
    v1 = s.running ? null : s.versions.find((t: any) => t.refs.includes('v1.0.0')) || null;
    return v1 !== null;
  }, { timeout: 20000 }).toBe(true);
  expect(v1.check).toBe('ok');
  return { teacher, admin, v1 };
}

async function remove(c: { teacher: APIRequestContext; admin: APIRequestContext }, id: string) {
  expect((await c.admin.post('/api/lernapp_delete', { data: { id } })).status()).toBe(200);
  await c.admin.dispose();
  await c.teacher.dispose();
}

async function ready(page: Page) {
  return page.evaluate(() => (window as any).LernApp.ready());
}

// opens the version; the login runs over the dashboard and comes back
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

function resultSent(page: Page, geloest: number) {
  return page.waitForResponse((r) => r.url().endsWith('/api/lernapp/v1/result') && r.request().method() === 'PUT' &&
    r.request().postDataJSON().ergebnis.geloest === geloest && r.status() === 200);
}

test('Lern-Apps Testmodus: die Lehrkraft probiert eine Version vor dem Freischalten mit Anmeldung aus, als Schüler:in und als Lehrkraft, nur mit Testdaten', async ({ page, request, baseURL }, testInfo) => {
  test.setTimeout(120000);
  const id = appId(testInfo, 'test');
  const c = await registeredApp(baseURL, request, id);
  const url = `${testOrigin(id)}/${c.v1.commit}/`;
  try {
    // »Meine Apps«: »Testen« beside »Vorschau«, before the app is enabled
    expect(c.v1.test).toBe(url);
    await login(page, ACCOUNTS.teacher);
    await page.goto('/lernapps#meine');
    await page.locator(`#lernapps_list .pv-la-row[data-id="${id}"] .pv-lrow-title`).click();
    const modal = page.locator('#lernappInfoModal');
    const row = modal.locator('[data-testid="la_version"][data-tag="v1.0.0"]');
    await expect(row.getByTestId('la_test')).toHaveAttribute('href', url);
    await expect(modal.getByTestId('la_test_data')).toContainText('nur in deinen Testdaten');
    await page.keyboard.press('Escape');

    // the version with the login: as a student, with the test assignment
    const info = await openApp(page, url);
    expect(info).toMatchObject({ level: 2, role: 'student', online: true, assignment: { id: `test-${id}`, start: null } });
    const bar = page.getByTestId('lernapp_test');
    await expect(bar).toContainText('Testmodus v1.0.0');
    await expect(bar).toContainText('nur in deinen Testdaten');
    await page.evaluate(() => (window as any).LernApp.reset());
    await page.reload();
    await expect(page.locator('#fortschritt')).toHaveText('0 von 10 geschafft.');
    await answerRight(page);
    await Promise.all([resultSent(page, 2), answerRight(page)]);
    await expect(page.locator('#fortschritt')).toHaveText('2 von 10 geschafft.');
    await page.reload();
    expect(await ready(page)).toMatchObject({ assignment: { class_totals: { geloest: 2 } } });
    expect(await page.evaluate(() => (window as any).LernApp.load())).not.toBeNull();

    // the dashboard: the own test line, as the teacher of an assignment
    // sees it – straight from the test bar (»Rückmeldungen ansehen«)
    const link = page.getByTestId('lernapp_test_rueckmeldungen');
    await expect(link).toHaveAttribute('target', '_blank');
    const href = await link.getAttribute('href');
    expect(href).toMatch(new RegExp(`/lernapps\\?test_rueckmeldungen=${id}$`));
    await page.goto(href!);
    const feedback = page.locator('#lernappFeedbackModal');
    await expect(feedback.locator('#lernapp_feedback_title')).toHaveText(`Einmaleins ${id} (Test)`);
    const line = feedback.getByTestId('la_feedback_results').locator('tbody', { hasText: 'Du' });
    await expect(line.locator('td')).toHaveText(['Du', 'begonnen', '2']);
    const week = feedback.getByTestId('la_feedback_weeks').getByTestId('la_feedback_week_table').locator('tbody', { hasText: 'Du' });
    await expect(week.locator('td').nth(1)).toHaveText('2');
    await page.keyboard.press('Escape');
    await expect(page).toHaveURL(/\/lernapps#meine$/);
    // the same from her app's dialog
    await page.locator(`#lernapps_list .pv-la-row[data-id="${id}"] .pv-lrow-title`).click();
    await modal.getByTestId('la_test_feedback').click();
    await expect(feedback.locator('#lernapp_feedback_title')).toHaveText(`Einmaleins ${id} (Test)`);
    await page.keyboard.press('Escape');
    // nothing of it in her real data
    await expect(page.locator('#lernapps_states')).not.toContainText(`Einmaleins ${id}`);

    // playing the teacher
    await openApp(page, url);
    await page.getByTestId('lernapp_test_rolle').selectOption('lehrkraft');
    await expect.poll(async () => (await ready(page).catch(() => null))?.role, { timeout: 15000 }).toBe('teacher');
    expect(await ready(page)).toMatchObject({ role: 'teacher', assignment: null });
    await expect(page.getByTestId('lernapp_test_rolle')).toHaveValue('lehrkraft');
    await expect(bar).toContainText('Was die Schüler:innen gemeldet haben, steht im Dashboard');

    // »Testdaten löschen«, with a second click
    await page.getByTestId('lernapp_test_loeschen').click();
    await expect(page.getByTestId('lernapp_test_loeschen')).toHaveText('Wirklich löschen?');
    await page.getByTestId('lernapp_test_loeschen').click();
    await expect.poll(async () => {
      try {
        await ready(page);
        return await page.evaluate(() => (window as any).LernApp.load());
      } catch (e) {
        return 'loading';
      }
    }, { timeout: 15000 }).toBeNull();

    // the bar can be made small
    await page.getByTestId('lernapp_test_toggle').click();
    await expect(page.getByTestId('lernapp_test_rolle')).toBeHidden();
  } finally {
    await remove(c, id);
  }
});

test('Lern-Apps Testmodus: nur die Lehrkraft der App und die Administration, nur an der Testadresse, nur geprüfte Versionen', async ({ request, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  test.setTimeout(90000);
  const id = appId(testInfo, 'regeln');
  const c = await registeredApp(baseURL, request, id);
  const commit = c.v1.commit;
  const loginPath = `/lernapp/login?app=${id}&test=${commit}&path=${encodeURIComponent(`/${commit}/`)}`;
  const contexts: APIRequestContext[] = [];
  const as = async (email: string) => {
    const ctx = await playwrightRequest.newContext({ baseURL });
    contexts.push(ctx);
    await apiLogin(ctx, email);
    return ctx;
  };
  try {
    // nginx: without the login nothing but the platform's interface
    expect((await request.get(`${testOrigin(id)}/${commit}/`)).status()).toBe(401);
    expect((await request.get(`${testOrigin(id)}/${commit}/_lernapp/app.json`)).status()).toBe(200);

    // students and other teachers get no test login; the review does
    for (const email of [ACCOUNTS.schueler, ROLE_ACCOUNTS.zeugnis_admin]) {
      const r = await (await as(email)).get(loginPath, { maxRedirects: 0 });
      expect(r.status(), email).toBe(403);
    }
    const byAdmin = await c.admin.get(loginPath, { maxRedirects: 0 });
    expect(byAdmin.status()).toBe(303);
    // back over the test address, which sets its cookie (a code for one use)
    expect(byAdmin.headers()['location']).toMatch(new RegExp(`^${testOrigin(id)}/_lernapp/zugang\\?code=[0-9a-zA-Z]{32}&path=`));
    const adminBack = await request.get(byAdmin.headers()['location'], { maxRedirects: 0 });
    expect(adminBack.status()).toBe(303);
    expect(adminBack.headers()['location']).toMatch(new RegExp(`^${testOrigin(id)}/${commit}/#lernapp_token=`));

    // with the cookie the version's files, the platform's interface, nothing else
    expect((await request.get(`${testOrigin(id)}/${commit}/`)).status()).toBe(200);
    const appJson = await (await request.get(`${testOrigin(id)}/${commit}/_lernapp/app.json`)).json();
    expect(appJson).toMatchObject({ id, level: 2, test: { commit, tag: 'v1.0.0' } });
    expect(appJson.manifest.results.map((r: any) => r.key)).toEqual(['geloest']);
    expect((await request.get(`${testOrigin(id)}/${commit}/README.md`)).status()).toBe(404);
    expect((await request.get(`${testOrigin(id)}/`)).status()).toBe(404);
    expect((await request.get(`${testOrigin(id)}/${'0'.repeat(40)}/_lernapp/app.json`)).status()).toBe(404);

    // an unchecked commit: none
    expect((await c.teacher.get(loginPath.replaceAll(commit, 'f'.repeat(40)), { maxRedirects: 0 })).status()).toBe(404);

    // the teacher's token: only from the test address
    const byTeacher = await c.teacher.get(loginPath, { maxRedirects: 0 });
    expect(byTeacher.status()).toBe(303);
    const teacherBack = await request.get(byTeacher.headers()['location'], { maxRedirects: 0 });
    const token = teacherBack.headers()['location'].split('#lernapp_token=')[1];
    const api = (method: 'get' | 'put', path: string, origin: string, data?: object) =>
      request[method](`${DASHBOARD}/api/lernapp/v1/${path}`, { headers: { Authorization: `Bearer ${token}`, Origin: origin }, data });
    const session = await api('get', 'session', testOrigin(id));
    expect(session.status()).toBe(200);
    expect(await session.json()).toMatchObject({ role: 'student', test: { rolle: 'schueler' }, assignment: { id: `test-${id}` } });
    expect((await api('get', 'session', `http://${id}.apps.localhost:8125`)).status()).toBe(403);

    // as a student only declared values, and the test assignment only
    expect((await api('put', 'report', testOrigin(id), { werte: { richtig: 3 } })).status()).toBe(200);
    const unknown = await api('put', 'report', testOrigin(id), { werte: { richtig: 3, geheim: 1 } });
    expect(unknown.status()).toBe(200);
    expect((await unknown.json()).weggelassen).toEqual({ n: 1, was: ['»geheim«'] });
    expect((await api('put', 'result', testOrigin(id), { freischaltung: 'abcdefgh1234', ergebnis: { erledigt: false, geloest: 1 } })).status()).toBe(403);
    // the role: schueler or lehrkraft; as the teacher no reports
    expect((await api('put', 'test/role', testOrigin(id), { rolle: 'chefin' })).status()).toBe(422);
    expect((await api('put', 'test/role', testOrigin(id), { rolle: 'lehrkraft' })).status()).toBe(200);
    expect(await (await api('get', 'session', testOrigin(id))).json()).toMatchObject({ role: 'teacher', assignment: null });
    expect((await api('put', 'report', testOrigin(id), { werte: { richtig: 4 } })).status()).toBe(403);

    // »test-« is no app's id
    const taken = await c.teacher.post('/api/lernapp_check_id', { data: { id: `test-${id}` } });
    expect(await taken.json()).toMatchObject({ free: false, message: expect.stringContaining('Testmodus') });

    // the app gone: its test logins with it
    expect((await c.admin.post('/api/lernapp_delete', { data: { id } })).status()).toBe(200);
    expect((await api('get', 'session', testOrigin(id))).status()).toBe(401);
  } finally {
    for (const ctx of contexts) await ctx.dispose();
    await c.admin.post('/api/lernapp_delete', { data: { id } });
    await c.admin.dispose();
    await c.teacher.dispose();
  }
});
