import { test, expect, login, loginOnThisPage, dashboardDialog, ACCOUNTS, ROLE_ACCOUNTS } from './fixtures';
import * as fs from 'fs';

// The interface of the Lern-Apps (src/static/lernapps/lernapp-1.js,
// doc/Lern-Apps.md »Die Schnittstelle«), with the example apps of
// test/lernapps/beispiel-stufe-*: test.sh copies them to the app hosts' folder, the seed
// (seed.cypher) registers them as active. On the platform the script learns
// about the app from /_lernapp/app.json; the copy under an id nobody
// registered (lokal-…) runs as on another server or locally.

const DASHBOARD = 'http://localhost:8125';
const STUFE_0 = 'http://beispiel-stufe-0.apps.localhost:8125';
const LOKAL_0 = 'http://lokal-stufe-0.apps.localhost:8125';
const STUFE_1 = 'http://beispiel-stufe-1.apps.localhost:8125';
const LOKAL_1 = 'http://lokal-stufe-1.apps.localhost:8125';
const FR = 'fachraum@beispielschule.de';

async function ready(page: any) {
  return page.evaluate(() => (window as any).LernApp.ready());
}

// opens an app that logs in over the dashboard: the first visit goes there
// and comes back, so wait until ready() answers on the app's own page
async function openApp(page: any, url: string) {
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

// answers the shown task correctly
async function answerRight(page: any) {
  await expect(page.locator('#aufgabe')).toHaveText(/×/);
  const task = (await page.locator('#aufgabe').textContent()) as string;
  const [a, b] = task.split('×').map((x) => Number(x.trim()));
  await page.locator('#antwort').fill(String(a * b));
  await page.locator('#pruefen').click();
  await expect(page.locator('#rueckmeldung')).toHaveText('Richtig!');
}

test('Lern-Apps Schnittstelle: app.json sagt dem Skript, was es über die App wissen muss', async ({ request }) => {
  const r = await request.get(`${STUFE_0}/_lernapp/app.json`);
  expect(r.status()).toBe(200);
  expect(r.headers()['content-type']).toContain('application/json');
  const app = await r.json();
  expect(app).toMatchObject({
    id: 'beispiel-stufe-0', title: 'Einmaleins (Beispiel Stufe 0)', level: 0,
    purpose: null, capabilities: [], dashboard: DASHBOARD,
  });
  // every app needs the login: nothing says otherwise
  expect(app).not.toHaveProperty('open_without_login');
  // reports with the sender's name (»feedback« in lernapp.json, the default)
  expect(app.manifest.feedback).toBe('mit_namen');
  expect(app.manifest.starts.map((s: any) => s.id)).toEqual(['kleines', 'quadrate']);
  expect(app.manifest.settings).toEqual([
    { key: 'bis', label: 'Größter Faktor', type: 'number', min: 5, max: 20, default: 10 },
  ]);
  // nothing about apps nobody registered or enabled, nothing but reading
  expect((await request.get(`${LOKAL_0}/_lernapp/app.json`)).status()).toBe(404);
  expect((await request.get('http://demo-app.apps.localhost:8125/_lernapp/app.json')).status()).toBe(404);
  expect((await request.post(`${STUFE_0}/_lernapp/app.json`)).status()).toBe(403);
});

test('Lern-Apps Schnittstelle: Stufe 0 auf der Plattform – nur mit Anmeldung, ohne Namen, ohne Flackern, mit Info-Knopf', async ({ page }) => {
  // not logged in: to the dashboard's login first, as at every level
  await page.goto(`${STUFE_0}/?start=quadrate`);
  await page.waitForURL((url) => url.origin === DASHBOARD && url.pathname === '/login');
  expect(new URL(page.url()).searchParams.get('return_to')).toBe(
    `${DASHBOARD}/lernapp/login?app=beispiel-stufe-0&path=${encodeURIComponent('/?start=quadrate')}`);
  await loginOnThisPage(page, ACCOUNTS.schueler);
  await page.waitForURL(`${STUFE_0}/?start=quadrate`);
  expect(await ready(page)).toMatchObject({ level: 0, role: 'student', first_name: null, online: true, start: 'quadrate' });

  // no flicker: the content stays hidden until ready() is there; a slow
  // start shows a quiet bar at the top meanwhile, then the page at once
  let answer: () => void = () => {};
  const held = new Promise<void>((resolve) => { answer = resolve; });
  await page.route('**/_lernapp/app.json', async (route) => { await held; await route.continue(); });
  await page.goto(`${STUFE_0}/`, { waitUntil: 'domcontentloaded' });
  expect(await page.evaluate(() => getComputedStyle(document.body).visibility)).toBe('hidden');
  const bar = page.getByTestId('lernapp_startet');
  await expect(bar).toBeVisible();
  await expect(bar).toHaveAttribute('role', 'progressbar');
  await expect(page.locator('#aufgabe')).toBeHidden();
  answer();
  const info = await ready(page);
  expect(await page.evaluate(() => getComputedStyle(document.body).visibility)).toBe('visible');
  await expect(bar).toHaveCount(0);
  await page.unroute('**/_lernapp/app.json');
  expect(info).toEqual({
    level: 0, role: 'student', first_name: null, theme: 'light', online: true, start: null, assignment: null,
    settings: { bis: 10 },
  });
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'light');

  // it works: the best streak stays in the browser
  await answerRight(page);
  await expect(page.locator('#beste')).toHaveText('1');
  await page.reload();
  await expect(page.locator('#beste')).toHaveText('1');

  // the info button: tier, what is stored, the teacher's settings
  const button = page.getByTestId('lernapp_info');
  await expect(button).toBeVisible();
  await button.click();
  const panel = page.getByRole('dialog', { name: 'Einmaleins (Beispiel Stufe 0)' });
  await expect(panel).toBeVisible();
  await expect(panel.getByTestId('lernapp_stufe')).toHaveText('Stufe 0: Nur auf dem Gerät');
  await expect(panel).toContainText('Die App speichert nichts im Dashboard.');
  await expect(panel.getByTestId('lernapp_einstellungen')).toHaveText('Größter Faktor: 10');
  await expect(panel).not.toContainText('Lokaler Test');
  await expect(panel).not.toContainText('Vornamen');
  await page.keyboard.press('Escape');
  await expect(panel).toBeHidden();
  await expect(button).toBeFocused();
});

test('Lern-Apps Schnittstelle: Einstiege über ?start=, hell und dunkel', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  expect((await openApp(page, `${STUFE_0}/?start=quadrate`)).start).toBe('quadrate');
  await expect(page.locator('#bu_quadrate')).toHaveAttribute('aria-pressed', 'true');
  const [a, b] = ((await page.locator('#aufgabe').textContent()) as string).split('×').map((x) => x.trim());
  expect(a).toBe(b);

  // unknown starts come as null
  await page.goto(`${STUFE_0}/?start=gibt-es-nicht`);
  expect((await ready(page)).start).toBeNull();
  await expect(page.locator('#bu_kleines')).toHaveAttribute('aria-pressed', 'true');

  // the colours: as set in the dashboard (this account: light), without
  // the dashboard as the system's
  await page.emulateMedia({ colorScheme: 'dark' });
  await page.goto(`${STUFE_0}/`);
  expect((await ready(page)).theme).toBe('light');
  await page.goto(`${LOKAL_0}/`);
  expect((await ready(page)).theme).toBe('dark');
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'dark');
});

test('Lern-Apps Schnittstelle: Stand herunterladen und einen alten Stand laden', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  await openApp(page, `${STUFE_0}/`);
  await answerRight(page);
  await answerRight(page);
  await expect(page.locator('#beste')).toHaveText('2');

  await page.getByTestId('lernapp_info').click();
  const [download] = await Promise.all([
    page.waitForEvent('download'),
    page.getByTestId('lernapp_herunterladen').click(),
  ]);
  expect(download.suggestedFilename()).toBe('beispiel-stufe-0-stand.json');
  const saved = JSON.parse(fs.readFileSync((await download.path()) as string, 'utf-8'));
  expect(Object.keys(saved)).toEqual(['localStorage']);
  expect(JSON.parse(saved.localStorage.einmaleins)).toEqual({ version: 1, beste: 2 });

  // the sample of lernapp-tests/staende/v1.json: asked first, then loaded
  const [chooser] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.getByTestId('lernapp_laden').click(),
  ]);
  await chooser.setFiles({
    name: 'v1.json', mimeType: 'application/json',
    buffer: Buffer.from('{ "localStorage": { "einmaleins": "{\\"version\\":1,\\"beste\\":7}" } }'),
  });
  const ask = page.getByRole('alertdialog', { name: 'Stand laden' });
  await expect(ask).toContainText('Damit ersetzt du deinen jetzigen Stand.');
  await expect(ask.getByRole('button', { name: 'Abbrechen' })).toBeFocused();
  await ask.getByTestId('lernapp_laden_ok').click();
  await expect(page.locator('#beste')).toHaveText('7');

  // a file that isn't a state of this app changes nothing
  await page.getByTestId('lernapp_info').click();
  const [again] = await Promise.all([
    page.waitForEvent('filechooser'),
    page.getByTestId('lernapp_laden').click(),
  ]);
  await again.setFiles({ name: 'x.json', mimeType: 'application/json', buffer: Buffer.from('{"stand": {"version": 1}}') });
  await page.getByTestId('lernapp_laden_ok').click();
  await expect(page.getByTestId('lernapp_laden_fehler')).toHaveText('Die Datei enthält keinen Stand dieser App.');
  await page.reload();
  await expect(page.locator('#beste')).toHaveText('7');
});

test('Lern-Apps Schnittstelle: ohne Plattform läuft die App für sich, mit Testleiste', async ({ page }) => {
  await page.goto(`${LOKAL_0}/`);
  const info = await ready(page);
  expect(info).toMatchObject({ level: 0, role: 'guest', online: false, settings: { bis: 10 } });
  await answerRight(page);
  await expect(page.locator('#beste')).toHaveText('1');
  await page.getByTestId('lernapp_info').click();
  await expect(page.getByRole('dialog')).toContainText('Lokaler Test: Niemand ist angemeldet');
  await expect(page.getByTestId('lernapp_debug')).toHaveCount(0);

  // ?lernapp-debug: role and colours to switch, the state to look at
  await page.goto(`${LOKAL_0}/?lernapp-debug`);
  const bar = page.getByTestId('lernapp_debug');
  await expect(bar).toBeVisible();
  // each choice reloads the page
  await Promise.all([page.waitForEvent('load'), bar.getByLabel('Farben').selectOption('dark')]);
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'dark');
  await Promise.all([page.waitForEvent('load'), bar.getByLabel('Rolle').selectOption('student')]);
  expect((await ready(page)).role).toBe('student');
  await bar.getByRole('button', { name: 'Stand und Meldungen' }).click();
  await expect(bar.locator('pre')).toContainText('"beste\\":1');
});

test('Lern-Apps Schnittstelle: das Dashboard bietet die Schnittstelle zum Herunterladen an', async ({ request }) => {
  const r = await request.get(`${DASHBOARD}/lernapps/lernapp-1.js`);
  expect(r.status()).toBe(200);
  const own = await request.get(`${STUFE_0}/_lernapp/lernapp-1.js`);
  expect(await own.text()).toBe(await r.text());
});

// ---------- Stufe 1: login over the dashboard, the state in the dashboard ----------

async function tokenOf(page: any, id: string) {
  return page.evaluate((key: string) => sessionStorage.getItem(key), `lernapp:${id}:token`);
}

// waits until the app has written its state to the dashboard
function stateSaved(page: any) {
  return page.waitForResponse((r: any) => r.url().endsWith('/api/lernapp/v1/state') && r.request().method() === 'PUT');
}

test('Lern-Apps Schnittstelle: Stufe 1 – wer nicht angemeldet ist, meldet sich im Dashboard an und kommt zurück', async ({ page }) => {
  await page.goto(`${STUFE_1}/?start=quadrate`);
  await page.waitForURL((url) => url.origin === DASHBOARD && url.pathname === '/login');
  expect(new URL(page.url()).searchParams.get('return_to')).toBe(
    `${DASHBOARD}/lernapp/login?app=beispiel-stufe-1&path=${encodeURIComponent('/?start=quadrate')}`);
  await loginOnThisPage(page, ACCOUNTS.schueler);
  // back where it started, the token out of the address
  await page.waitForURL(`${STUFE_1}/?start=quadrate`);
  const info = await ready(page);
  expect(info).toMatchObject({ level: 1, role: 'student', first_name: 'Max', online: true, start: 'quadrate' });
  expect(page.url()).not.toContain('lernapp_token');
  await expect(page.locator('#gruss')).toContainText('Hallo Max!');

  await page.getByTestId('lernapp_info').click();
  const panel = page.getByRole('dialog');
  await expect(panel.getByTestId('lernapp_stufe')).toHaveText('Stufe 1: Lernstand im Dashboard');
  await expect(panel.getByTestId('lernapp_zweck')).toHaveText(
    'Wozu: Die App merkt sich, welche Reihen du schon sicher kannst, damit sie die anderen öfter übt.');
  await expect(panel).toContainText('Die App kennt deinen Vornamen');
});

test('Lern-Apps Schnittstelle: Stufe 1 – der Lernstand liegt im Dashboard, für jede Person ihr eigener', async ({ page, newUserPage }, testInfo) => {
  const student = testInfo.project.name === 'mobile' ? ROLE_ACCOUNTS.sv : ACCOUNTS.schueler;
  await login(page, student);
  expect((await openApp(page, `${STUFE_1}/`)).role).toBe('student');
  await page.evaluate(() => (window as any).LernApp.reset());
  await page.reload();
  await expect(page.locator('#beste')).toHaveText('0');
  await answerRight(page);
  await Promise.all([stateSaved(page), answerRight(page)]);
  await expect(page.locator('#beste')).toHaveText('2');
  await page.reload();
  await expect(page.locator('#beste')).toHaveText('2');

  // on another device, the same state
  const other = await newUserPage();
  await login(other, student);
  await openApp(other, `${STUFE_1}/`);
  await expect(other.locator('#beste')).toHaveText('2');

  // a teacher has her own (and is a teacher for the app)
  const teacher = await newUserPage();
  await login(teacher, FR);
  expect((await openApp(teacher, `${STUFE_1}/`)).role).toBe('teacher');
  await expect(teacher.locator('#beste')).toHaveText('0');

  // »Von vorn beginnen« deletes it, after asking
  await page.locator('#bu_vorn').click();
  await expect(page.locator('#bu_vorn_nein')).toBeFocused();
  await page.locator('#bu_vorn_ja').click();
  await expect(page.locator('#beste')).toHaveText('0');
  await other.reload();
  await expect(other.locator('#beste')).toHaveText('0');
});

test('Lern-Apps Schnittstelle: »Stand zurücksetzen« im Info-Knopf löscht den eigenen Stand, nach einer Rückfrage', async ({ page, newUserPage }, testInfo) => {
  const student = testInfo.project.name === 'mobile' ? ROLE_ACCOUNTS.sv : ACCOUNTS.schueler_oberstufe;
  await login(page, student);
  await openApp(page, `${STUFE_1}/`);
  await page.evaluate(() => (window as any).LernApp.reset());
  await page.reload();
  await expect(page.locator('#beste')).toHaveText('0');
  await answerRight(page);
  await Promise.all([stateSaved(page), answerRight(page)]);
  await expect(page.locator('#beste')).toHaveText('2');

  // »Abbrechen« (with the focus) changes nothing
  await page.getByTestId('lernapp_info').click();
  await page.getByTestId('lernapp_zuruecksetzen').click();
  const ask = page.getByRole('alertdialog', { name: 'Stand zurücksetzen' });
  await expect(ask).toContainText('Dein ganzer Lernstand in dieser App wird gelöscht');
  await expect(ask).toContainText('Lade dir vorher den Stand herunter');
  await expect(ask).not.toContainText('Lehrkraft');
  await expect(ask.getByRole('button', { name: 'Abbrechen' })).toBeFocused();
  await ask.getByRole('button', { name: 'Abbrechen' }).click();
  await expect(ask).toHaveCount(0);
  await page.reload();
  await expect(page.locator('#beste')).toHaveText('2');

  // »Zurücksetzen«: gone in the dashboard, the app starts as the first time –
  // also when the app saves while the deletion is still on its way
  await page.getByTestId('lernapp_info').click();
  await page.getByTestId('lernapp_zuruecksetzen').click();
  let saveWhileDeleting: Promise<unknown> | null = null;
  await page.route('**/api/lernapp/v1/state', async (route: any) => {
    if (route.request().method() === 'DELETE') {
      saveWhileDeleting = page.evaluate(() => (window as any).LernApp.save({ version: 1, beste: 7 })).catch(() => null);
      await new Promise((r) => setTimeout(r, 1500));
    }
    await route.continue();
  });
  const deleted = page.waitForResponse((r: any) => r.url().endsWith('/api/lernapp/v1/state') && r.request().method() === 'DELETE');
  const saved: string[] = [];
  page.on('request', (r: any) => { if (r.url().endsWith('/api/lernapp/v1/state') && r.method() === 'PUT') saved.push(r.url()); });
  await page.getByTestId('lernapp_zuruecksetzen_ok').click();
  expect((await deleted).status()).toBe(200);
  expect(saveWhileDeleting).not.toBeNull();
  await page.unroute('**/api/lernapp/v1/state');
  await expect(page.locator('#beste')).toHaveText('0');
  expect(await page.evaluate(() => (window as any).LernApp.load())).toBeNull();
  expect(saved, 'nothing saved after »Zurücksetzen«').toEqual([]);
  const other = await newUserPage();
  await login(other, student);
  await openApp(other, `${STUFE_1}/`);
  await expect(other.locator('#beste')).toHaveText('0');

  // level 0: what the app keeps in the browser
  await openApp(page, `${STUFE_0}/`);
  await answerRight(page);
  await expect(page.locator('#beste')).not.toHaveText('0');
  await page.getByTestId('lernapp_info').click();
  await page.getByTestId('lernapp_zuruecksetzen').click();
  await expect(page.getByRole('alertdialog', { name: 'Stand zurücksetzen' })).toContainText('in diesem Browser gemerkt hat');
  await page.getByTestId('lernapp_zuruecksetzen_ok').click();
  await expect(page.locator('#beste')).toHaveText('0');
  expect(await page.evaluate(() => localStorage.getItem('einmaleins'))).toBeNull();
});

test('Lern-Apps Schnittstelle: Stufe 1 – nur mit dem Token der App, von ihrer Adresse', async ({ page, request }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  const student = ACCOUNTS.schueler_oberstufe;
  await login(page, student, { fresh: true });
  await openApp(page, `${STUFE_1}/`);
  const token = await tokenOf(page, 'beispiel-stufe-1');
  expect(token).toMatch(/^[0-9a-z]{32}$/);
  const url = `${DASHBOARD}/api/lernapp/v1/state`;
  const bearer = { Authorization: `Bearer ${token}` };

  // the token, and nothing else
  expect((await request.get(url)).status()).toBe(401);
  expect((await request.get(url, { headers: { Authorization: 'Bearer falsch0000000000000000' } })).status()).toBe(401);
  expect((await page.request.get(url)).status()).toBe(401); // the session alone is not enough
  const own = await request.get(url, { headers: { ...bearer, Origin: STUFE_1 } });
  expect(own.status()).toBe(200);
  expect(own.headers()['access-control-allow-origin']).toBe(STUFE_1);
  expect((await request.get(url, { headers: { ...bearer, Origin: STUFE_0 } })).status()).toBe(403);
  expect((await request.get(url, { headers: { ...bearer, Origin: 'https://andere.example.org' } })).status()).toBe(403);

  // the browser asks first (CORS), for the app's address only
  const pre = await request.fetch(url, { method: 'OPTIONS', headers: {
    Origin: STUFE_1, 'Access-Control-Request-Method': 'PUT', 'Access-Control-Request-Headers': 'authorization, content-type' } });
  expect(pre.headers()['access-control-allow-origin']).toBe(STUFE_1);
  expect(pre.headers()['access-control-allow-methods']).toContain('PUT');
  const foreign = await request.fetch(url, { method: 'OPTIONS', headers: { Origin: 'https://andere.example.org' } });
  expect(foreign.headers()['access-control-allow-origin']).toBeUndefined();

  // at most 100 KB, an object
  const big = await request.put(url, { headers: { ...bearer, Origin: STUFE_1 }, data: { stand: { version: 1, x: 'x'.repeat(101 * 1024) } } });
  expect(big.status()).toBe(413);
  const saved = await request.put(url, { headers: { ...bearer, Origin: STUFE_1 }, data: { stand: { version: 1, beste: 3 } } });
  expect(saved.status()).toBe(200);
  expect(await (await request.get(url, { headers: bearer })).json()).toEqual({ stand: { version: 1, beste: 3 } });

  // the login sends back to the app's own address only, and only for apps that need it
  const back = await page.request.get(`${DASHBOARD}/lernapp/login?app=beispiel-stufe-1&path=${encodeURIComponent('//andere.example.org/')}`, { maxRedirects: 0 });
  expect(back.status()).toBe(303);
  const zugang = (origin: string) => new RegExp(`^${origin.replace(/\./g, '\\.')}/_lernapp/zugang\\?code=[0-9a-zA-Z]{32}&path=%2F$`);
  expect(back.headers()['location']).toMatch(zugang(STUFE_1));
  const backHere = await page.request.get(back.headers()['location'], { maxRedirects: 0 });
  expect(backHere.status()).toBe(303);
  expect(backHere.headers()['location']).toMatch(new RegExp(`^${STUFE_1.replace(/\./g, '\\.')}/#lernapp_token=[0-9a-z]{32}$`));
  // every app logs in, level 0 too (no app is open without a login)
  const zero = await page.request.get(`${DASHBOARD}/lernapp/login?app=beispiel-stufe-0`, { maxRedirects: 0 });
  expect(zero.status()).toBe(303);
  expect(zero.headers()['location']).toMatch(zugang(STUFE_0));
  expect((await page.request.get(`${DASHBOARD}/lernapp/login?app=gibt-es-nicht`, { maxRedirects: 0 })).status()).toBe(404);

  // logging out of the dashboard ends the apps' logins
  expect((await page.request.post(`${DASHBOARD}/api/logout`, { data: {} })).status()).toBe(200);
  expect((await request.get(url, { headers: bearer })).status()).toBe(401);
});

test('Lern-Apps Schnittstelle: Stufe 1 ohne Plattform speichert im Browser', async ({ page }) => {
  await page.goto(`${LOKAL_1}/`);
  expect(await ready(page)).toMatchObject({ level: 1, online: false, role: 'guest', first_name: null });
  await Promise.all([
    page.waitForFunction(() => Object.keys(localStorage).some((k) => k.endsWith(':stand'))),
    answerRight(page),
  ]);
  await page.reload();
  await expect(page.locator('#beste')).toHaveText('1');
  const keys = await page.evaluate(() => Object.keys(localStorage));
  expect(keys).toEqual(['lernapp:beispiel-stufe-1:stand']);
});

test('Lern-Apps Schnittstelle: ohne Plattform findet das Skript lernapp.json auch über dem ausgelieferten Ordner ("dir")', async ({ page }) => {
  // the repository's layout: lernapp.json above app/ (test.sh: lokal-ordner)
  const ORDNER = 'http://lokal-ordner.apps.localhost:8125';
  await page.addInitScript(() => sessionStorage.setItem('lernapp-debug:assignment', '1'));
  await page.goto(`${ORDNER}/app/?lernapp-debug`);
  expect(await ready(page)).toMatchObject({ level: 2, online: false, assignment: { id: 'lokal' } });
  // the declared values work as on the platform (before: rejected, no manifest)
  await page.evaluate(() => (window as any).LernApp.report({ richtig: 1 }));
  await page.evaluate(() => (window as any).LernApp.result({ erledigt: false, geloest: 1 }));
  await page.evaluate(() => (window as any).LernApp.save({ version: 1 }));
  await expect.poll(() => page.evaluate(() => Object.keys(localStorage))).toEqual(['lernapp:beispiel-stufe-2:stand']);

  // a lernapp.json above that names another folder is not this app's
  await page.route(`${ORDNER}/lernapp.json`, async (route) => {
    const m = await (await route.fetch()).json();
    await route.fulfill({ json: { ...m, dir: 'anders' } });
  });
  await page.reload();
  expect(await ready(page)).toMatchObject({ level: 0, online: false });
});

test('Lern-Apps Schnittstelle: Stufe 1 – unter »Lern-Apps« siehst du, was Apps für dich speichern, und kannst es löschen', async ({ page, newUserPage }) => {
  // with a state from a past school year (seed.cypher; the first run uses it up)
  const student = 'anna.wahlfach@mail.beispielschule.de';
  await login(page, student);
  // what was saved last school year doesn't count: nothing given to her,
  // nothing saved, so no »Lern-Apps« for her yet
  await page.goto('/lernapps');
  await expect(page).toHaveURL(/\/$/);
  await expect(page.locator('a[href="/lernapps"]')).toHaveCount(0);
  const app = await newUserPage();
  await login(app, student);
  await openApp(app, `${STUFE_1}/`);
  await expect(app.locator('#beste')).toHaveText('0');
  await Promise.all([stateSaved(app), answerRight(app)]);

  // an app keeps data for her: now she has »Lern-Apps«, to see and delete it
  await page.goto('/');
  await expect(page.locator('a[href="/lernapps"]').first()).toBeAttached();
  await page.goto('/lernapps');
  const section = page.locator('#lernapps_daten');
  await expect(section).toBeVisible();
  await expect(section).toContainText('Nur du siehst es.');
  const row = section.locator('.pv-la-state-row[data-app="beispiel-stufe-1"]');
  await expect(row).toContainText('Einmaleins (Beispiel Stufe 1)');
  const d = new Date();
  await expect(row).toContainText(`gespeichert am ${d.getDate()}.${d.getMonth() + 1}.${d.getFullYear()}`);

  await row.getByTestId('la_state_show').click();
  const modal = page.locator('#lernappStateModal');
  await expect(modal).toBeVisible();
  const shown = JSON.parse((await modal.locator('#lernapp_state_json').textContent()) as string);
  expect(shown).toMatchObject({ version: 1, beste: 1 });
  // (on phones a sheet without »Schließen«)
  await page.keyboard.press('Escape');
  await expect(modal).toBeHidden();

  await row.getByTestId('la_state_delete').click();
  const confirm = dashboardDialog(page);
  await expect(confirm).toContainText('Die App fängt dann von vorn an.');
  await confirm.getByRole('button', { name: 'Löschen' }).click();
  await expect(section).toBeHidden();
  await app.reload();
  await expect(app.locator('#beste')).toHaveText('0');
});
