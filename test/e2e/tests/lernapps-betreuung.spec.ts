import { test, expect, apiLogin, login, dashboardDialog, listAction, ACCOUNTS, ROLE_ACCOUNTS } from './fixtures';
import { request as playwrightRequest, APIRequestContext, Page } from '@playwright/test';

// Lern-Apps, looking after an app (doc/Lern-Apps.md, »Meldungen aus der
// App«, »Nutzung«, »Was bleibt, wenn …«): errors the app reports itself
// (lernapp-1.js, include/lernapp_feedback.rb), how many students open it
// per week (include/lernapp_nutzung.rb), and handing it to another teacher
// (include/lernapps.rb). The example apps belong to the admin account
// (seed.cypher).

const DASHBOARD = 'http://localhost:8125';
const MAILPIT = process.env.MAILPIT_URL || 'http://localhost:8126';
const STUFE_0 = 'http://beispiel-stufe-0.apps.localhost:8125';
const LOKAL_0 = 'http://lokal-stufe-0.apps.localhost:8125';

async function ready(page: Page) {
  return page.evaluate(() => (window as any).LernApp.ready());
}

// opens an app over the dashboard's login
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

async function as(baseURL: string | undefined, email: string) {
  const c = await playwrightRequest.newContext({ baseURL });
  await apiLogin(c, email);
  return c;
}

async function errors(c: APIRequestContext, id: string): Promise<any[]> {
  const r = await c.post('/api/lernapp_inbox', { data: { id } });
  expect(r.status()).toBe(200);
  return (await r.json()).fehler;
}

// an error the page didn't catch, as the browser reports it (without
// throwing: the tests fail on uncaught errors)
function pageError(page: Page, message: string) {
  return page.evaluate((m) => {
    window.dispatchEvent(new ErrorEvent('error', { message: m, filename: location.origin + '/index.html', lineno: 42, colno: 7 }));
  }, message);
}

function errorSent(page: Page) {
  return page.waitForResponse((r) => r.url().endsWith('/api/lernapp/v1/fehler') && r.request().method() === 'PUT');
}

test('Lern-Apps: was der Browser blockiert, geht an die Lehrkraft, nur mit dem Namen des Servers', async ({ page, baseURL }) => {
  const id = 'beispiel-stufe-0';
  const owner = await as(baseURL, ACCOUNTS.admin);
  const clear = async () => {
    for (const f of await errors(owner, id)) await owner.post('/api/lernapp_inbox_done', { data: { id, fehler_key: f.key } });
  };
  await clear();
  try {
    await login(page, ACCOUNTS.schueler);
    await openApp(page, `${STUFE_0}/`);
    // a browser extension's own: not the app's
    await page.evaluate(() => {
      for (const init of [
        { blockedURI: 'https://erweiterung.example', effectiveDirective: 'img-src', sourceFile: 'chrome-extension://abc/inhalt.js' },
        { blockedURI: 'chrome-extension://abc/schrift.woff2', effectiveDirective: 'font-src' },
      ]) document.dispatchEvent(new SecurityPolicyViolationEvent('securitypolicyviolation', { ...init, bubbles: true, documentURI: location.href, violatedDirective: init.effectiveDirective, originalPolicy: '', disposition: 'enforce', statusCode: 200 } as any));
    });
    const sent = errorSent(page);
    await page.evaluate(() => {
      for (const n of [1, 2]) {
        const img = document.createElement('img');
        img.src = `https://bilder.example.org/bild.png?eingabe=geheim${n}`;
        document.body.appendChild(img);
      }
    });
    expect((await sent).status()).toBe(200);
    await expect.poll(async () => (await errors(owner, id)).map((f: any) => f.text))
      .toEqual(['Zugriff auf einen anderen Server blockiert: https://bilder.example.org (img-src)']);
    const list = await errors(owner, id);
    expect(list[0].count, 'once per page view').toBe(1);
    expect(JSON.stringify(list)).not.toContain('geheim');
    // the app's own blob: address: fine for a picture, not for fetch()
    const blob = errorSent(page);
    await page.evaluate(async () => {
      const address = URL.createObjectURL(new Blob(['<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>'], { type: 'image/svg+xml' }));
      const img = document.createElement('img');
      img.src = address;
      await img.decode();
      await fetch(address).catch(() => null);
    });
    expect((await blob).status()).toBe(200);
    expect((await errors(owner, id)).map((f: any) => f.text).sort()).toEqual([
      'Vom Browser blockiert: blob (connect-src)', 'Zugriff auf einen anderen Server blockiert: https://bilder.example.org (img-src)']);
  } finally {
    await clear();
    await owner.dispose();
  }
});

test('Lern-Apps: Programmfehler meldet die App von selbst, ohne Namen, je Art einmal mit Anzahl; die Lehrkraft sieht sie und gibt sie der KI', async ({ page, newUserPage, baseURL }) => {
  test.setTimeout(120000);
  const id = 'beispiel-stufe-0';
  const owner = await as(baseURL, ACCOUNTS.admin);
  for (const f of await errors(owner, id)) {
    expect((await owner.post('/api/lernapp_inbox_done', { data: { id, fehler_key: f.key } })).status()).toBe(200);
  }
  try {
    await login(page, ACCOUNTS.schueler);
    await openApp(page, `${STUFE_0}/`);
    const first = errorSent(page);
    await pageError(page, 'Testfehler: Klang fehlt');
    expect((await first).status()).toBe(200);
    // the same on this page once more: not sent again; on the next page view
    // it counts once more
    await pageError(page, 'Testfehler: Klang fehlt');
    await page.reload();
    await expect.poll(() => new URL(page.url()).origin).toBe(STUFE_0);
    await ready(page);
    const second = errorSent(page);
    await pageError(page, 'Testfehler: Klang fehlt');
    await second;
    let list: any[] = [];
    await expect.poll(async () => { list = await errors(owner, id); return list.length && list[0].count; }).toBe(2);
    expect(list).toHaveLength(1);
    expect(list[0]).toMatchObject({ text: 'Testfehler: Klang fehlt', quelle: '/index.html:42:7', test: false });
    expect(JSON.stringify(list[0])).not.toContain('Mustermann');
    // the info button says so
    await page.getByTestId('lernapp_info').click();
    await expect(page.getByTestId('lernapp_nutzung_hinweis')).toContainText('Programmfehler');

    // on its own (locally): nothing sent
    await page.goto(`${LOKAL_0}/`);
    await ready(page);
    let sentLocally = false;
    page.on('request', (r) => { if (r.url().includes('/api/lernapp/v1/fehler')) sentLocally = true; });
    await pageError(page, 'Lokal');
    await page.waitForTimeout(500);
    expect(sentLocally).toBe(false);

    // the teacher, in »Meine Apps«: with the reports, »Erledigt«, for the AI
    const teacher = await newUserPage();
    await login(teacher, ACCOUNTS.admin);
    await teacher.goto('/lernapps#meine');
    const row = teacher.locator(`#lernapps_list .pv-la-row[data-id="${id}"]`);
    await expect(row).toContainText('1 Fehler');
    await row.locator('.pv-lrow-title').click();
    const part = teacher.locator('#lernappInfoModal').getByTestId('la_fehler');
    await expect(part.getByTestId('la_fehler_item')).toHaveCount(1);
    await expect(part.getByTestId('la_fehler_item')).toContainText('2-mal');
    await expect(part.getByTestId('la_fehler_item')).toContainText('Testfehler: Klang fehlt');
    await teacher.evaluate(() => { (window as any).pv_copy.run = (_b: any, text: string) => { (window as any).copied = text; }; });
    await teacher.locator('#lernappInfoModal').getByTestId('la_feedback_copy').click();
    const copied: string = await teacher.evaluate(() => (window as any).copied);
    expect(copied).toContain('Programmfehler 1, von der App selbst gemeldet, 2-mal');
    expect(copied).toContain('Stelle: /index.html:42:7');
    await part.getByTestId('la_fehler_done').click();
    await expect(part.getByTestId('la_fehler_item')).toHaveCount(0);
    expect(await errors(owner, id)).toEqual([]);

    // only the app's teacher; the interface only with a token
    const other = await as(baseURL, ACCOUNTS.teacher);
    expect((await other.post('/api/lernapp_inbox', { data: { id } })).status()).not.toBe(200);
    await other.dispose();
    expect((await owner.put(`${DASHBOARD}/api/lernapp/v1/fehler`, { data: { text: 'x' } })).status()).toBe(401);
  } finally {
    for (const f of await errors(owner, id)) {
      await owner.post('/api/lernapp_inbox_done', { data: { id, fehler_key: f.key } });
    }
    await owner.dispose();
  }
});

test('Lern-Apps: die Lehrkraft der App sieht, wie viele Schüler:innen sie je Woche öffnen, ohne Namen und erst ab fünf', async ({ page, newUserPage, baseURL }) => {
  const id = 'beispiel-stufe-0';
  const owner = await as(baseURL, ACCOUNTS.admin);
  const weeks = async () => {
    const r = await owner.post('/api/lernapp_nutzung', { data: { id } });
    expect(r.status()).toBe(200);
    return (await r.json()).wochen;
  };
  try {
    // a student opens it: this week counts her (below five: »unter 5«)
    await login(page, ACCOUNTS.schueler);
    await openApp(page, `${STUFE_0}/`);
    let w = await weeks();
    expect(w).toHaveLength(10);
    expect(w[0].wenige || w[0].n >= 5).toBe(true);
    expect(JSON.stringify(w)).not.toContain('mustermann');
    // a teacher trying it doesn't count
    const before = JSON.stringify(w[0]);
    const teacher = await newUserPage();
    await login(teacher, ACCOUNTS.teacher);
    await openApp(teacher, `${STUFE_0}/`);
    expect(JSON.stringify((await weeks())[0])).toBe(before);

    // in the app's dialog
    const t = await newUserPage();
    await login(t, ACCOUNTS.admin);
    await t.goto('/lernapps#meine');
    await t.locator(`#lernapps_list .pv-la-row[data-id="${id}"] .pv-lrow-title`).click();
    const usage = t.locator('#lernappInfoModal').getByTestId('la_usage');
    await usage.locator('summary').click();
    await expect(usage.getByTestId('la_usage_week')).toHaveCount(10);
    await expect(usage.getByTestId('la_usage_week').first()).toContainText('Diese Woche');
    await expect(usage.getByTestId('la_usage_week').first()).toContainText(/unter 5|\d+ Schüler:innen/);

    // only her and the review
    const other = await as(baseURL, ACCOUNTS.teacher);
    expect((await other.post('/api/lernapp_nutzung', { data: { id } })).status()).not.toBe(200);
    await other.dispose();
  } finally {
    await owner.dispose();
  }
});

test('Lern-Apps: Nutzung nach Klasse und Einstieg, je Zuweisung für ihre Lehrkraft, alle Apps für die Prüfung; ohne Namen und erst ab fünf', async ({ page, newUserPage, baseURL }) => {
  // Fachraum (Fr) teaches Nawi in 5a, Max is in it (seed); the example app
  // declares the starts »kleines« and »quadrate«
  const id = 'beispiel-stufe-0';
  const shown = (x: any) => x.wenige === true || x.n >= 5;
  const owner = await as(baseURL, ACCOUNTS.admin);
  const fr = await as(baseURL, 'fachraum@beispielschule.de');
  const r = await fr.post('/api/lernapp_assign', { data: { app_id: id, due: '', note: '', kind: 'course', lesson_key: 'Nawi_5a' } });
  expect(r.status()).toBe(200);
  const x = ((await r.json()).assignments as any[]).find((a) => a.app_id === id).id as string;
  try {
    // Max opens it over a link with a start, then the app goes to the other
    // start by itself; a start the app doesn't declare is refused
    await login(page, ACCOUNTS.schueler);
    await openApp(page, `${STUFE_0}/?start=kleines`);
    const sent = page.waitForResponse((res) => res.url().endsWith('/api/lernapp/v1/start') && res.request().method() === 'PUT');
    await page.evaluate(() => (window as any).LernApp.opened('quadrate'));
    expect((await sent).status()).toBe(200);
    const unknown = await page.evaluate(() => (window as any).LernApp.opened('gibtsnicht').then(() => 'ok', (e: Error) => e.message));
    expect(unknown).toContain('steht nicht unter starts');

    // the app's teacher: per grade and per start, below five »unter 5«
    const data = await (await owner.post('/api/lernapp_nutzung', { data: { id } })).json();
    expect(data.starts.map((s: any) => s.id)).toEqual(['kleines', 'quadrate']);
    expect(data.starts.every(shown)).toBe(true);
    expect(shown(data.klassen.find((k: any) => k.klasse === '5'))).toBe(true);
    expect(JSON.stringify(data)).not.toContain('mustermann');

    // the teacher of the assignment: its students per week, the school beside it
    const u = await (await fr.post('/api/lernapp_nutzung_zuweisung', { data: { id: x } })).json();
    expect(u.wochen.length).toBeGreaterThanOrEqual(1);
    expect(shown(u.wochen[0])).toBe(true);
    expect(shown(u.wochen[0].schule)).toBe(true);
    expect(JSON.stringify(u)).not.toContain('mustermann');
    const other = await as(baseURL, ACCOUNTS.teacher);
    expect((await other.post('/api/lernapp_nutzung_zuweisung', { data: { id: x } })).status()).not.toBe(200);
    // all apps: only the review
    expect((await other.post('/api/lernapp_nutzung_alle', { data: {} })).status()).not.toBe(200);
    await other.dispose();

    // on the pages: the assignment's »Nutzung«
    const t = await newUserPage();
    await login(t, 'fachraum@beispielschule.de');
    await t.goto('/lernapps#freigeschaltet');
    await listAction(t, t.locator(`#lernapps_assignments .pv-la-row[data-id="${x}"]`), 'Nutzung');
    const part = t.getByTestId('la_assignment_usage');
    await expect(part.getByTestId('la_assignment_usage_week').first()).toContainText('Diese Woche');
    await expect(part.getByTestId('la_assignment_usage_week').first()).toContainText(/unter 5|\d+/);

    // the review: every app at once, and per grade and start at the app
    const a = await newUserPage();
    await login(a, ACCOUNTS.admin);
    await a.goto('/lernapps_admin');
    await a.getByTestId('la_usage_all').locator('summary').click();
    const line = a.locator(`[data-testid="la_usage_all_app"][data-id="${id}"]`);
    await expect(line).toContainText(/unter 5|\d+/);
    await line.locator('button').click();
    const usage = a.locator('#lernappReviewModal').getByTestId('la_usage');
    await usage.locator('summary').click();
    await expect(usage.getByTestId('la_usage_start')).toHaveCount(2);
    await expect(usage.getByTestId('la_usage_start').first()).toContainText('Kleines Einmaleins');
    await expect(usage.getByTestId('la_usage_klasse').filter({ hasText: 'Klasse 5' })).toContainText(/unter 5|\d+-mal/);
  } finally {
    expect((await fr.post('/api/lernapp_assignment_delete', { data: { id: x } })).status()).toBe(200);
    await fr.dispose();
    await owner.dispose();
  }
});

async function mails(to: string, subject: string) {
  const q = encodeURIComponent(`to:"${to}" subject:"${subject}"`);
  const r = await fetch(`${MAILPIT}/api/v1/search?query=${q}`);
  return (await r.json()).messages || [];
}

test('Lern-Apps: die Lehrkraft übergibt ihre App einer anderen, die Administration auch; beide bekommen eine Mail', async ({ page, newUserPage, baseURL }, testInfo) => {
  test.setTimeout(120000);
  const id = `u${Date.now().toString(36)}-${testInfo.project.name === 'mobile' ? 'm' : 'd'}`;
  const teacher = await as(baseURL, ACCOUNTS.teacher);
  const admin = await as(baseURL, ACCOUNTS.admin);
  const other = ROLE_ACCOUNTS.zeugnis_admin;
  try {
    const reg = await teacher.post('/api/lernapp_register', {
      data: { id, repo: `https://github.com/lehrkraft/${id}`, repo_private: false, rights_confirmed: true },
    });
    expect((await reg.json()).ok).toBe(true);

    // not to a student, not by another teacher
    expect((await teacher.post('/api/lernapp_handover', { data: { id, email: ACCOUNTS.schueler } })).status()).not.toBe(200);
    const third = await as(baseURL, other);
    expect((await third.post('/api/lernapp_handover', { data: { id, email: other } })).status()).not.toBe(200);

    // the teacher, in her app's dialog
    await login(page, ACCOUNTS.teacher);
    await page.goto('/lernapps#meine');
    await page.locator(`#lernapps_list .pv-la-row[data-id="${id}"] .pv-lrow-title`).click();
    const dialog = page.locator('#lernappInfoModal');
    const section = dialog.getByTestId('la_handover');
    await section.locator('summary').click();
    const select = section.locator('#ti_lernapp_handover');
    await expect(select.locator(`option[value="${other}"]`)).toHaveCount(1);
    // not to herself
    await expect(select.locator(`option[value="${ACCOUNTS.teacher}"]`)).toHaveCount(0);
    await select.selectOption(other);
    await section.locator('#bu_lernapp_handover').click();
    const confirm = dashboardDialog(page);
    await expect(confirm).toContainText('übergeben?');
    await confirm.getByRole('button', { name: 'Übergeben' }).click();
    await expect(dialog).toBeHidden();
    await expect(page.locator(`#lernapps_list .pv-la-row[data-id="${id}"]`)).toHaveCount(0);
    // hers now (only the app's teacher sees its numbers), no longer the old one's
    expect((await third.post('/api/lernapp_nutzung', { data: { id } })).status()).toBe(200);
    expect((await teacher.post('/api/lernapp_nutzung', { data: { id } })).status()).not.toBe(200);
    await expect.poll(async () => (await mails(other, `Lern-App übernommen`)).length, { timeout: 10000 }).toBeGreaterThan(0);

    // the review hands it on (e.g. when she has left): the old teacher hears
    expect((await admin.post('/api/lernapp_handover', { data: { id, email: ACCOUNTS.teacher } })).status()).toBe(200);
    await expect.poll(async () => (await mails(other, 'Lern-App übergeben')).length, { timeout: 10000 }).toBeGreaterThan(0);
    await page.reload();
    await expect(page.locator(`#lernapps_list .pv-la-row[data-id="${id}"]`)).toHaveCount(1);
    await third.dispose();
  } finally {
    await admin.post('/api/lernapp_delete', { data: { id } });
    await admin.dispose();
    await teacher.dispose();
  }
});
