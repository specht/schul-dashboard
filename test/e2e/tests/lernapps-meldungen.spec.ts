import { test, expect, apiLogin, login, ACCOUNTS } from './fixtures';
import { request as playwrightRequest, APIRequestContext, Page } from '@playwright/test';
import { newRepo, release, setVersion } from './lernapps-repos';

// Lern-Apps, reports (doc/Lern-Apps.md, »LernApp.feedback()«;
// include/lernapp_feedback.rb): from the app's own form or the platform's,
// at every level, to the teacher who registered the app. She finds them in
// »Meine Apps«, with the sender's name unless lernapp.json says "anonym"
// (every app needs the login), gives them to her AI (without names) and
// marks them done; a mail only for the first open one. The example apps
// belong to the admin account (seed.cypher).

const DASHBOARD = 'http://localhost:8125';
const MAILPIT = process.env.MAILPIT_URL || 'http://localhost:8126';
const STUFE_0 = 'http://beispiel-stufe-0.apps.localhost:8125';
const LOKAL_0 = 'http://lokal-stufe-0.apps.localhost:8125';
const STUFE_1 = 'http://beispiel-stufe-1.apps.localhost:8125';

async function ready(page: Page) {
  return page.evaluate(() => (window as any).LernApp.ready());
}

// opens an app that may log in over the dashboard first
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

async function owner(baseURL: string | undefined) {
  const c = await playwrightRequest.newContext({ baseURL });
  await apiLogin(c, ACCOUNTS.admin);
  return c;
}

async function reports(c: APIRequestContext, id: string): Promise<any[]> {
  const r = await c.post('/api/lernapp_inbox', { data: { id } });
  expect(r.status()).toBe(200);
  return (await r.json()).feedback;
}

// a clean start: no open reports (and so no limit reached)
async function clearReports(c: APIRequestContext, id: string) {
  for (const f of await reports(c, id)) {
    expect((await c.post('/api/lernapp_inbox_done', { data: { id, feedback_id: f.id } })).status()).toBe(200);
  }
}

const MAIL_QUERY = encodeURIComponent(`to:"${ACCOUNTS.admin}" subject:"Neue Meldung zu deiner Lern-App"`);

async function mails() {
  const r = await fetch(`${MAILPIT}/api/v1/search?query=${MAIL_QUERY}`);
  return ((await r.json()).messages || []).length;
}

async function clearMails() {
  await fetch(`${MAILPIT}/api/v1/search?query=${MAIL_QUERY}`, { method: 'DELETE' });
}

test('Lern-Apps Meldungen: aus der App an die Lehrkraft, mit dem Formular der Plattform oder einem eigenen', async ({ page, newUserPage, baseURL }) => {
  test.setTimeout(120000);
  const id = 'beispiel-stufe-1';
  const title = 'Einmaleins (Beispiel Stufe 1)';
  const c = await owner(baseURL);
  await clearReports(c, id);
  await clearMails();
  try {
    // a student, in the app: »Fehler melden« (the example's button) opens
    // the platform's form, with exactly what is sent
    await login(page, ACCOUNTS.schueler);
    await openApp(page, `${STUFE_1}/`);
    // the example binds its buttons once its state is loaded
    await expect(page.locator('#aufgabe')).toHaveText(/×/);
    await page.locator('#bu_melden').click();
    const form = page.getByTestId('lernapp_melden');
    await expect(form).toBeVisible();
    // with the name (the default), and the form says so
    await expect(form.getByTestId('lernapp_melden_wer')).toContainText('mit deinem Namen');
    await expect(form).not.toContainText('Bitte ohne Namen');
    const send = form.getByTestId('lernapp_melden_senden');
    await expect(send).toBeDisabled();
    const details = form.getByTestId('lernapp_melden_details');
    await expect(details).toContainText('Ansicht: Kleines Einmaleins');
    await expect(details).toContainText('Browser: ');
    // without the technical details only what the app gave goes along
    await form.getByTestId('lernapp_melden_angaben').uncheck();
    await expect(details).toHaveText('Ansicht: Kleines Einmaleins');
    await form.getByTestId('lernapp_melden_angaben').check();
    await form.getByTestId('lernapp_melden_text').fill('Bei 7 × 8 kommt keine Rückmeldung.');
    await send.click();
    await expect(form.getByTestId('lernapp_melden_danke')).toHaveText('Deine Meldung ist angekommen.');
    await form.getByRole('button', { name: 'Schließen' }).click();
    await expect(form).toBeHidden();

    // the app's own form sends the text itself, no second form
    const sent = await page.evaluate(() => (window as any).LernApp.feedback({ text: 'Eigenes Formular: die Quadratzahlen fehlen.', view: 'Quadratzahlen' }));
    expect(sent).toBe(true);
    await expect(form).toBeHidden();
    // closed without sending: false
    const closed = page.evaluate(() => (window as any).LernApp.feedback());
    await expect(form).toBeVisible();
    await page.keyboard.press('Escape');
    expect(await closed).toBe(false);

    // one mail to the teacher, for the first open report only
    await expect.poll(() => mails(), { timeout: 10000 }).toBe(1);

    // the teacher, in »Meine Apps«: both, newest first, with the name
    const teacher = await newUserPage();
    await login(teacher, ACCOUNTS.admin);
    await teacher.goto('/lernapps#meine');
    const row = teacher.locator(`#lernapps_list .pv-la-row[data-id="${id}"]`);
    await expect(row).toContainText('2 Meldungen');
    await row.locator('.pv-lrow-title').click();
    const section = teacher.locator('#lernappInfoModal').getByTestId('la_feedback');
    const items = section.getByTestId('la_feedback_item');
    await expect(items).toHaveCount(2);
    await expect(items.nth(0)).toContainText('Eigenes Formular: die Quadratzahlen fehlen.');
    // with the name instead of »Schüler:in«
    await expect(items.nth(0)).toContainText('Max Mustermann');
    await expect(items.nth(1)).toContainText('Bei 7 × 8 kommt keine Rückmeldung.');
    await items.nth(1).locator('summary').click();
    await expect(items.nth(1).locator('pre')).toContainText('Browser: ');
    // all of them for the AI, in one text, without names
    await teacher.evaluate(() => { (window as any).pv_copy.run = (_b: any, text: string) => { (window as any).copied = text; }; });
    await section.getByTestId('la_feedback_copy').click();
    const copied: string = await teacher.evaluate(() => (window as any).copied);
    expect(copied).toContain(`Meldungen aus der Lern-App »${title}«`);
    expect(copied).toContain('Eigenes Formular: die Quadratzahlen fehlen.');
    expect(copied).toContain('von einer Schüler:in');
    expect(copied).not.toContain('Mustermann');
    // done: gone
    await items.nth(0).getByTestId('la_feedback_done').click();
    await expect(items).toHaveCount(1);
    await expect(row).toContainText('1 Meldung');

    // only she sees and closes them; the interface only with a token
    const other = await playwrightRequest.newContext({ baseURL });
    await apiLogin(other, ACCOUNTS.teacher);
    expect((await other.post('/api/lernapp_inbox', { data: { id } })).status()).not.toBe(200);
    const left = (await reports(c, id))[0];
    expect((await other.post('/api/lernapp_inbox_done', { data: { id, feedback_id: left.id } })).status()).not.toBe(200);
    await other.dispose();
    expect((await c.put(`${DASHBOARD}/api/lernapp/v1/feedback`, { data: { text: 'x' } })).status()).toBe(401);
  } finally {
    await clearReports(c, id);
    await c.dispose();
  }
});

test('Lern-Apps Meldungen: Stufe 0 mit Anmeldung wie jede App, die App kennt keinen Namen, die Meldung schon; nach abgelaufener Anmeldung kommt das Formular wieder; höchstens zehn am Tag; lokal wird nichts gesendet', async ({ page, baseURL }) => {
  test.setTimeout(120000);
  const id = 'beispiel-stufe-0';
  const c = await owner(baseURL);
  await clearReports(c, id);
  try {
    await login(page, ACCOUNTS.schueler);
    // logged in like any app, but the app doesn't learn who it is
    expect(await openApp(page, `${STUFE_0}/`)).toMatchObject({ role: 'student', first_name: null, online: true });
    await expect(page.locator('#aufgabe')).toHaveText(/×/);
    await page.locator('#bu_melden').click();
    const form = page.getByTestId('lernapp_melden');
    await expect(form.getByTestId('lernapp_melden_wer')).toContainText('mit deinem Namen');
    await form.getByTestId('lernapp_melden_text').fill('Die Quadratzahlen sind zu leicht.');
    // the login ran out meanwhile: over the dashboard's login and back, the
    // form again, as it was
    let expired = false;
    await page.route('**/api/lernapp/v1/feedback', (route) => {
      if (expired || route.request().method() !== 'PUT') return route.continue();
      expired = true;
      return route.fulfill({ status: 401, body: '', headers: { 'Access-Control-Allow-Origin': STUFE_0 } });
    });
    await form.getByTestId('lernapp_melden_senden').click();
    await expect(form).toContainText('Du bist wieder angemeldet.', { timeout: 15000 });
    expect(new URL(page.url()).origin).toBe(STUFE_0);
    await expect(form.getByTestId('lernapp_melden_text')).toHaveValue('Die Quadratzahlen sind zu leicht.');
    await form.getByTestId('lernapp_melden_senden').click();
    await expect(form.getByTestId('lernapp_melden_danke')).toBeVisible();
    const got = await reports(c, id);
    expect(got.map((f) => [f.text, f.role])).toEqual([['Die Quadratzahlen sind zu leicht.', 'student']]);
    expect(got[0].name).toBeTruthy();

    // ten a day per person and app; the app shows the reason
    for (let i = 2; i <= 10; i++) {
      expect(await page.evaluate((n) => (window as any).LernApp.feedback({ text: `Meldung ${n}` }), i)).toBe(true);
    }
    const refused = await page.evaluate(() => (window as any).LernApp.feedback({ text: 'Noch eine' }).then(() => null, (e: Error) => e.message));
    expect(refused).toContain('schon viele Meldungen');
    expect(await reports(c, id)).toHaveLength(10);

    // on its own (another server, locally): nothing sent, the form says so
    await page.goto(`${LOKAL_0}/`);
    await ready(page);
    await expect(page.locator('#aufgabe')).toHaveText(/×/);
    expect(await page.evaluate(() => (window as any).LernApp.feedback({ text: 'Lokal' }))).toBe(true);
    await page.locator('#bu_melden').click();
    await expect(form).toContainText('Lokaler Test: Gesendet wird nichts');
  } finally {
    await clearReports(c, id);
    await c.dispose();
  }
});

// "anonym" in lernapp.json: the teacher's choice, no review; the form says
// so, the teacher doesn't see who; in the test mode marked »Test«, with the
// version
test('Lern-Apps Meldungen: ohne Namen, wenn lernapp.json es sagt', async ({ page, request, baseURL }, testInfo) => {
  test.setTimeout(120000);
  const id = `p${Date.now().toString(36)}-${testInfo.project.name === 'mobile' ? 'm' : 'd'}-named`;
  const r = newRepo(id, 'beispiel-stufe-1');
  setVersion(r.work, '1.0.0', { feedback: 'anonym' });
  release(r, '1.0.0', 'v1.0.0');
  const teacher = await playwrightRequest.newContext({ baseURL });
  await apiLogin(teacher, ACCOUNTS.teacher);
  const admin = await owner(baseURL);
  try {
    const reg = await teacher.post('/api/lernapp_register', {
      data: { id, title: `Einmaleins ${id}`, subject: 'Mathematik', repo: r.repo, repo_private: false, level: 1,
              purpose: 'Die App merkt sich, welche Reihen du schon kannst.', capabilities: [], rights_confirmed: true },
    });
    expect((await reg.json()).ok).toBe(true);
    let v1: any = null;
    await expect.poll(async () => {
      const s = await (await request.get(`${DASHBOARD}/lernapps/${id}/status.json`)).json();
      v1 = s.running ? null : (s.versions || []).find((t: any) => t.refs.includes('v1.0.0') && t.check === 'ok') || null;
      return v1 !== null;
    }, { timeout: 20000 }).toBe(true);
    expect(v1.approval_reasons).toEqual(['Erste Version der App.']);

    await login(page, ACCOUNTS.teacher);
    await openApp(page, v1.test);
    const answer = page.evaluate(() => (window as any).LernApp.feedback());
    const form = page.getByTestId('lernapp_melden');
    await expect(form.getByTestId('lernapp_melden_wer')).toContainText('Wer sie geschickt hat, sieht sie nicht.');
    await expect(form).toContainText('Bitte ohne Namen');
    await form.getByTestId('lernapp_melden_text').fill('Im Test gefunden.');
    await form.getByTestId('lernapp_melden_senden').click();
    await expect(form.getByTestId('lernapp_melden_danke')).toBeVisible();
    await form.getByRole('button', { name: 'Schließen' }).click();
    expect(await answer).toBe(true);
    const list = (await (await teacher.post('/api/lernapp_inbox', { data: { id } })).json()).feedback;
    expect(list).toHaveLength(1);
    expect(list[0]).toMatchObject({ text: 'Im Test gefunden.', role: 'student', test: true, tag: 'v1.0.0', commit: v1.commit });
    expect(list[0].name).toBeNull();
    // only the teacher who registered it, not the review either
    expect((await admin.post('/api/lernapp_inbox', { data: { id } })).status()).not.toBe(200);
  } finally {
    expect((await admin.post('/api/lernapp_delete', { data: { id } })).status()).toBe(200);
    await admin.dispose();
    await teacher.dispose();
  }
});
