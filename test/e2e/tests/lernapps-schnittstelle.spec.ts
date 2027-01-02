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
    settings: { bis: 10 }, grade: null, course: null, choose: null,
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
  // the device switches while the app is open: the dashboard's choice stays …
  const html = page.locator('html');
  const switchTo = async (colorScheme: 'light' | 'dark') => {
    await page.emulateMedia({ colorScheme });
    // (the page has heard of it)
    await page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
  };
  await switchTo('light');
  await switchTo('dark');
  await expect(html).toHaveAttribute('data-theme', 'light');
  // … without one the app follows, the info button too
  await page.goto(`${LOKAL_0}/`);
  expect((await ready(page)).theme).toBe('dark');
  await expect(html).toHaveAttribute('data-theme', 'dark');
  const host = page.locator('lernapp-info').first();
  await expect(host).toHaveClass(/dark/);
  await switchTo('light');
  await expect(html).toHaveAttribute('data-theme', 'light');
  await expect(host).not.toHaveClass(/dark/);
  expect((await ready(page)).theme).toBe('light');
  await switchTo('dark');
  await expect(html).toHaveAttribute('data-theme', 'dark');
  await expect(host).toHaveClass(/dark/);
});

// The back gesture or button closes the platform's panels first; the app's
// own history never notices.
test('Lern-Apps Schnittstelle: Zurück schließt zuerst den Info-Knopf und die Meldung, die App bleibt, wo sie ist', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  await openApp(page, STUFE_0);
  // a view of the app's own, one level deep
  await page.evaluate(() => {
    const w = window as any;
    w.pops = [];
    window.addEventListener('popstate', (e) => w.pops.push(e.state));
    history.replaceState({ ansicht: 'uebersicht' }, '');
  });
  const pops = () => page.evaluate(() => (window as any).pops);
  const state = () => page.evaluate(() => history.state);
  const info = page.getByTestId('lernapp_info');
  const panel = page.getByRole('dialog');
  await info.click();
  await expect(panel).toBeVisible();
  await page.goBack();
  await expect(panel).toBeHidden();
  expect(await pops()).toEqual([]);
  expect(await state()).toEqual({ ansicht: 'uebersicht' });
  await page.evaluate(() => history.pushState({ ansicht: 'uebung' }, ''));

  // closed another way: no entry is left over
  for (const close of [
    () => panel.getByRole('button', { name: 'Schließen' }).click(),
    () => page.keyboard.press('Escape'),
    // a tap beside it: nothing in the app behind is used
    () => page.getByTestId('lernapp_dahinter').click({ position: { x: 5, y: 5 } }),
  ]) {
    await info.click();
    await expect(panel).toBeVisible();
    await close();
    await expect(panel).toBeHidden();
    await expect.poll(state).toEqual({ ansicht: 'uebung' });
  }

  // reloaded with the panel open: nothing left over either
  await info.click();
  await expect(panel).toBeVisible();
  await page.reload();
  await ready(page);
  await expect.poll(state).toEqual({ ansicht: 'uebung' });
  await page.evaluate(() => {
    const w = window as any;
    w.pops = [];
    window.addEventListener('popstate', (e) => w.pops.push(e.state));
  });

  // a report half written comes back the next time
  const text = page.getByTestId('lernapp_melden_text');
  const report = () => page.evaluate(() => { (window as any).LernApp.feedback(); });
  await report();
  await text.fill('Die Aufgabe');
  await page.goBack();
  await expect(text).toBeHidden();
  await report();
  await expect(text).toHaveValue('Die Aufgabe');
  await panel.getByRole('button', { name: 'Abbrechen' }).click();
  await expect(text).toBeHidden();
  await expect.poll(state).toEqual({ ansicht: 'uebung' });
  expect(await pops()).toEqual([]);

  // the app itself goes back while the panel is open: its own steps count
  await page.evaluate(() => history.pushState({ ansicht: 'aufgabe' }, ''));
  await info.click();
  await expect(panel).toBeVisible();
  await page.evaluate(() => history.go(-1));
  await expect.poll(pops).toEqual([{ ansicht: 'uebung' }]);
  await expect(panel).toBeHidden();

  // now it is the app's turn
  await page.goBack();
  await expect.poll(pops).toEqual([{ ansicht: 'uebung' }, { ansicht: 'uebersicht' }]);
});

// On phones the info panel is a sheet: pulled down it closes, a short pull or
// one below the top of its content doesn't.
test('Lern-Apps Schnittstelle: am Handy schließt ein Wisch nach unten den Info-Knopf', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'the sheet of phones');
  await login(page, ACCOUNTS.schueler);
  await openApp(page, STUFE_0);
  const info = page.getByTestId('lernapp_info');
  const panel = page.getByRole('dialog');
  const cdp = await page.context().newCDPSession(page);
  const touch = (type: string, points: { x: number; y: number }[]) => cdp.send('Input.dispatchTouchEvent', { type: type as 'touchStart', touchPoints: points });
  const top = async () => (await panel.boundingBox())!.y;
  // slowly, so that only the way counts
  const pull = async (from: number, way: number, letGo = true) => {
    const x = 120;
    await touch('touchStart', [{ x, y: from }]);
    for (let i = 1; i <= 8; i++) {
      await touch('touchMove', [{ x, y: from + (way * i) / 8 }]);
      await page.waitForTimeout(40);
    }
    if (letGo) await touch('touchEnd', []);
  };

  await info.click();
  await expect(panel).toBeVisible();
  const rest = await top();
  // it follows the finger, and goes back after a short pull
  await pull(rest + 60, 60, false);
  expect(await top()).toBeGreaterThan(rest + 30);
  await touch('touchEnd', []);
  await expect.poll(top).toBeCloseTo(rest, 0);
  await expect(panel).toBeVisible();
  // far enough: closed, like with its button (no entry left in the history)
  const entry = await page.evaluate(() => JSON.stringify(history.state));
  expect(entry).toContain('lernapp_fenster');
  await pull(rest + 60, 160);
  await expect(panel).toBeHidden();
  await expect.poll(() => page.evaluate(() => JSON.stringify(history.state))).not.toContain('lernapp_fenster');
  // open again at its place
  await info.click();
  await expect(panel).toBeVisible();
  expect(await top()).toBeCloseTo(rest, 0);

  // scrolled down: pulling scrolls its content, the sheet stays
  await panel.evaluate((p) => { p.style.maxHeight = '200px'; p.scrollTop = 150; });
  const low = await top();
  await pull(low + 40, 120);
  await expect(panel).toBeVisible();
  expect(await top()).toBeCloseTo(low, 0);
  await expect.poll(() => panel.evaluate((p) => p.scrollTop)).toBeLessThan(150);
});

test('Lern-Apps Schnittstelle: hell oder dunkel im Info-Knopf gewählt, für diese App auf diesem Gerät', async ({ page }) => {
  const html = page.locator('html');
  const choice = page.getByTestId('lernapp_farben');
  const pick = (name: string) => choice.getByRole('button', { name, exact: true });
  const twoFrames = () => page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
  // on the platform: over the dashboard's choice (this account: light)
  await login(page, ACCOUNTS.schueler);
  await openApp(page, `${STUFE_0}/`);
  await page.getByTestId('lernapp_info').click();
  await expect(pick('wie im Dashboard')).toHaveAttribute('aria-pressed', 'true');
  await pick('dunkel').click();
  await expect(html).toHaveAttribute('data-theme', 'dark');
  await expect(page.locator('lernapp-info').first()).toHaveClass(/dark/);
  await expect(pick('dunkel')).toHaveAttribute('aria-pressed', 'true');
  await expect(pick('wie im Dashboard')).toHaveAttribute('aria-pressed', 'false');
  expect((await ready(page)).theme).toBe('dark');
  // kept, and from the first moment on
  await page.reload();
  expect((await ready(page)).theme).toBe('dark');
  await page.getByTestId('lernapp_info').click();
  await expect(pick('dunkel')).toHaveAttribute('aria-pressed', 'true');
  // it isn't part of the app's state
  const [download] = await Promise.all([page.waitForEvent('download'), page.getByTestId('lernapp_herunterladen').click()]);
  expect(fs.readFileSync((await download.path()) as string, 'utf-8')).not.toContain('farben');
  await pick('wie im Dashboard').click();
  await expect(html).toHaveAttribute('data-theme', 'light');
  expect((await ready(page)).theme).toBe('light');

  // light on a device set to dark, also when it switches meanwhile
  await page.emulateMedia({ colorScheme: 'dark' });
  await page.goto(`${LOKAL_0}/`);
  await expect(html).toHaveAttribute('data-theme', 'dark');
  await page.getByTestId('lernapp_info').click();
  await expect(pick('wie das Gerät')).toHaveAttribute('aria-pressed', 'true');
  await pick('hell').click();
  await expect(html).toHaveAttribute('data-theme', 'light');
  await expect(page.locator('lernapp-info').first()).not.toHaveClass(/dark/);
  await page.emulateMedia({ colorScheme: 'light' });
  await page.emulateMedia({ colorScheme: 'dark' });
  await twoFrames();
  await expect(html).toHaveAttribute('data-theme', 'light');
  await page.reload();
  expect((await ready(page)).theme).toBe('light');
  await page.getByTestId('lernapp_info').click();
  await pick('wie das Gerät').click();
  await expect(html).toHaveAttribute('data-theme', 'dark');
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
  // chosen there, it stays whatever the device does
  await page.emulateMedia({ colorScheme: 'dark' });
  await page.emulateMedia({ colorScheme: 'light' });
  await page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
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
  expect(info).toMatchObject({ level: 1, role: 'student', first_name: 'Max', grade: 5, course: null, online: true, start: 'quadrate' });
  expect(page.url()).not.toContain('lernapp_token');
  await expect(page.locator('#gruss')).toContainText('Hallo Max!');

  await page.getByTestId('lernapp_info').click();
  const panel = page.getByRole('dialog');
  await expect(panel.getByTestId('lernapp_stufe')).toHaveText('Stufe 1: Lernstand im Dashboard');
  await expect(panel.getByTestId('lernapp_zweck')).toHaveText(
    'Wozu: Die App merkt sich, welche Reihen du schon sicher kannst, damit sie die anderen öfter übt.');
  await expect(panel).toContainText('Die App kennt deinen Vornamen');
  await expect(panel.getByTestId('lernapp_klassenstufe')).toHaveText('Sie kennt auch deine Klassenstufe, damit sie dir passende Aufgaben zeigt.');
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
  // (the route stays: taking it away while the page reloads can hang)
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

// saves and waits for the dashboard's answer: its status
async function saveState(page: any, stand: any) {
  const [answer] = await Promise.all([stateSaved(page), page.evaluate((s: any) => (window as any).LernApp.save(s), stand)]);
  return answer.status();
}

// the state as the dashboard has it, seen by a fresh page
async function savedState(page: any) {
  const token = await tokenOf(page, 'beispiel-stufe-1');
  const answer = await page.request.get(`${DASHBOARD}/api/lernapp/v1/state`, { headers: { Authorization: `Bearer ${token}` } });
  return (await answer.json()).stand;
}

const stateOf = (beste: number) => ({ version: 1, beste, reihen: {} });

test('Lern-Apps Schnittstelle: Stufe 1 – ein älterer Stand auf einem anderen Gerät ersetzt den neueren nicht', async ({ page, newUserPage }, testInfo) => {
  const student = testInfo.project.name === 'mobile' ? ROLE_ACCOUNTS.sv : ACCOUNTS.schueler;
  await login(page, student);
  await openApp(page, `${STUFE_1}/`);
  await page.evaluate(() => (window as any).LernApp.reset());
  expect(await saveState(page, stateOf(1))).toBe(200);
  const other = await newUserPage();
  await login(other, student);
  await openApp(other, `${STUFE_1}/`);
  await expect(other.locator('#beste')).toHaveText('1');

  // the first device goes on, more than once; then the other one saves
  expect(await saveState(page, stateOf(20))).toBe(200);
  expect(await saveState(page, stateOf(21))).toBe(200);
  // looking at the download doesn't make the old copy the newer one
  await other.getByTestId('lernapp_info').click();
  await Promise.all([other.waitForEvent('download'), other.getByTestId('lernapp_herunterladen').click()]);
  await other.keyboard.press('Escape');
  expect(await saveState(other, stateOf(2))).toBe(409);
  const stop = other.getByTestId('lernapp_neuer_stand');
  await expect(stop).toBeVisible();
  await expect(stop).toContainText('Es gibt einen neueren Stand');
  await expect(stop.getByRole('button', { name: 'Neu laden' })).toBeFocused();
  // Escape doesn't send anyone back into a page that no longer saves
  await other.keyboard.press('Escape');
  await expect(stop).toBeVisible();
  expect(await savedState(page)).toEqual(stateOf(21));
  // what is only here can be kept
  const [file] = await Promise.all([other.waitForEvent('download'), stop.getByTestId('lernapp_neuer_stand_herunterladen').click()]);
  const text = await (await file.createReadStream()).toArray();
  expect(JSON.parse(Buffer.concat(text).toString())).toEqual({ stand: stateOf(2) });
  // it saves nothing more, and doesn't fail
  const puts: string[] = [];
  other.on('request', (r: any) => { if (r.method() === 'PUT') puts.push(r.url()); });
  expect(await other.evaluate(() => (window as any).LernApp.save({ version: 1, beste: 3 }).then(() => 'ok'))).toBe('ok');
  await other.waitForTimeout(1500);
  expect(puts).toEqual([]);
  // »Neu laden«: on with the newer one, and it saves again
  await stop.getByRole('button', { name: 'Neu laden' }).click();
  await expect(other.locator('#beste')).toHaveText('21');
  await expect(stop).toHaveCount(0);
  expect(await saveState(other, stateOf(22))).toBe(200);

  // deleted on one device: the other one doesn't bring it back
  await other.evaluate(() => (window as any).LernApp.reset());
  expect(await saveState(page, stateOf(23))).toBe(409);
  await expect(page.getByTestId('lernapp_neuer_stand')).toBeVisible();
  expect(await savedState(other)).toBeNull();
});

test('Lern-Apps Schnittstelle: Stufe 1 – LernApp.merge() führt zwei Stände zusammen', async ({ page, newUserPage }, testInfo) => {
  const student = testInfo.project.name === 'mobile' ? ROLE_ACCOUNTS.sv : ACCOUNTS.schueler;
  await login(page, student);
  await openApp(page, `${STUFE_1}/`);
  await page.evaluate(() => (window as any).LernApp.reset());
  expect(await saveState(page, { version: 1, beste: 1, reihen: {} })).toBe(200);
  const other = await newUserPage();
  await login(other, student);
  await openApp(other, `${STUFE_1}/`);
  expect(await other.evaluate(() => (window as any).LernApp.merge('keine').catch((e: Error) => e.message))).toContain('erwartet eine Funktion');
  await other.evaluate(() => (window as any).LernApp.merge((mine: any, saved: any) => {
    (window as any).merged = { mine, saved };
    return { version: 1, beste: Math.max(mine.beste, saved.beste), reihen: { ...saved.reihen, ...mine.reihen } };
  }));
  expect(await saveState(page, { version: 1, beste: 9, reihen: { 7: { richtig: 1, falsch: 0 } } })).toBe(200);
  expect(await saveState(other, { version: 1, beste: 4, reihen: { 3: { richtig: 2, falsch: 0 } } })).toBe(409);
  const both = { version: 1, beste: 9, reihen: { 3: { richtig: 2, falsch: 0 }, 7: { richtig: 1, falsch: 0 } } };
  await expect.poll(() => savedState(page)).toEqual(both);
  expect(await other.evaluate(() => (window as any).merged.saved.beste)).toBe(9);
  await expect(other.getByTestId('lernapp_neuer_stand')).toHaveCount(0);
  // the other device goes on; the first one (no merge()) is the older one now
  expect(await saveState(other, { ...both, beste: 10 })).toBe(200);
  // saved by a newer version of the app: this page can't read it, no merge()
  await page.reload();
  await expect(page.locator('#beste')).toHaveText('10');
  expect(await saveState(page, { version: 2, neu: true })).toBe(200);
  expect(await saveState(other, { ...both, beste: 11 })).toBe(409);
  await expect(other.getByTestId('lernapp_neuer_stand')).toBeVisible();
  expect(await savedState(page)).toEqual({ version: 2, neu: true });
  await page.evaluate(() => (window as any).LernApp.reset());
});

test('Lern-Apps Schnittstelle: Stufe 1 – konnte die App den Stand nicht laden, überschreibt sie ihn nicht', async ({ page }, testInfo) => {
  const student = testInfo.project.name === 'mobile' ? ROLE_ACCOUNTS.sv : ACCOUNTS.schueler;
  const url = '**/api/lernapp/v1/state';
  await login(page, student);
  await openApp(page, `${STUFE_1}/`);
  await page.evaluate(() => (window as any).LernApp.reset());
  expect(await saveState(page, stateOf(12))).toBe(200);

  // an answer that gets lost: the page still knows its own state
  await page.route(url, async (route: any) => {
    if (route.request().method() !== 'PUT') return route.continue();
    await route.fetch();
    await route.abort();
  });
  const lost = page.waitForEvent('requestfailed', (r: any) => r.method() === 'PUT');
  await page.evaluate((s: any) => (window as any).LernApp.save(s), stateOf(13));
  await lost;
  await page.unroute(url);
  expect(await savedState(page)).toEqual(stateOf(13));
  expect(await saveState(page, stateOf(14))).toBe(200);
  await expect(page.getByTestId('lernapp_neuer_stand')).toHaveCount(0);

  // the dashboard doesn't answer at the start, the app begins anew and saves
  await page.route(url, (route: any) => (route.request().method() === 'GET' ? route.abort() : route.continue()));
  // (an app that takes the error for »no state yet«)
  await page.route(`${STUFE_1}/`, async (route: any) => {
    const answer = await route.fetch();
    const body = await answer.text();
    expect(body).toContain('LernApp.load()]');
    await route.fulfill({ response: answer, body: body.replace('LernApp.load()]', 'LernApp.load().catch(function () { return null; })]') });
  });
  await page.goto(`${STUFE_1}/`);
  await expect(page.locator('#beste')).toHaveText('0');
  expect((await ready(page)).online).toBe(true);
  expect(await saveState(page, stateOf(1))).toBe(409);
  const stop = page.getByTestId('lernapp_neuer_stand');
  await expect(stop).toContainText('Dein Stand ist nicht geladen');
  await page.unroute(url);
  await page.unroute(`${STUFE_1}/`);
  await stop.getByRole('button', { name: 'Neu laden' }).click();
  await expect(page.locator('#beste')).toHaveText('14');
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
  const now = await (await request.get(url, { headers: bearer })).json();
  expect(now.stand).toEqual({ version: 1, beste: 3 });

  // it is replaced only by who knows it (its revision)
  const put = (data: any) => request.put(url, { headers: { ...bearer, Origin: STUFE_1 }, data });
  expect((await put({ stand: { version: 1, beste: 0 }, rev: 'aaaaaaaa1', revs: [''] })).status(), 'there is one').toBe(409);
  expect((await put({ stand: { version: 1, beste: 0 }, rev: 'aaaaaaaa1', revs: ['andere00'] })).status(), 'another one').toBe(409);
  expect((await put({ stand: { version: 1, beste: 4 }, rev: 'aaaaaaaa2', revs: ['andere00', now.rev] })).status()).toBe(200);
  expect(await (await request.get(url, { headers: bearer })).json()).toEqual({ stand: { version: 1, beste: 4 }, rev: 'aaaaaaaa2' });
  for (const bad of [{ rev: 'aaaaaaaa3' }, { revs: [''] }, { rev: 'kurz', revs: [''] }, { rev: 'aaaaaaaa3', revs: [] }, { rev: 'aaaaaaaa3', revs: [7] }]) {
    expect((await put({ stand: { version: 1 }, ...bad })).status(), JSON.stringify(bad)).toBe(422);
  }
  // deleted: a page that still knows the old one doesn't bring it back
  expect((await request.delete(url, { headers: { ...bearer, Origin: STUFE_1 } })).status()).toBe(200);
  expect((await put({ stand: { version: 1, beste: 4 }, rev: 'aaaaaaaa4', revs: ['aaaaaaaa2'] })).status()).toBe(409);
  // of several first saves at the same moment one counts
  const first = await Promise.all([1, 2, 3, 4, 5].map((n) => put({ stand: { version: 1, beste: n }, rev: `bbbbbbbb${n}`, revs: [''] })));
  expect(first.map((r) => r.status()).sort()).toEqual([200, 409, 409, 409, 409]);
  // and of several on the same revision as well
  const { rev } = await (await request.get(url, { headers: bearer })).json();
  const next = await Promise.all([1, 2, 3, 4, 5].map((n) => put({ stand: { version: 1, beste: n }, rev: `cccccccc${n}`, revs: [rev] })));
  expect(next.map((r) => r.status()).sort()).toEqual([200, 409, 409, 409, 409]);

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

// the level 0 app with a script file of its own (a module): what the server
// answers for it is up to the test
async function withPart(page: any, part: (route: any) => Promise<unknown>) {
  const loads: string[] = [];
  page.on('request', (r: any) => { if (r.isNavigationRequest() && r.url() === `${STUFE_0}/`) loads.push(r.url()); });
  await page.route(`${STUFE_0}/`, async (route: any) => {
    const answer = await route.fetch({ maxRedirects: 0 });
    const body = await answer.text();
    await route.fulfill({ response: answer, body: body.replace('</head>', '<script type="module" src="teil.js"></script></head>') });
  });
  await page.route(`${STUFE_0}/teil.js`, part);
  return loads;
}
const PART = { contentType: 'text/javascript', body: 'window.teilDa = true;' };
const partThere = (page: any) => page.evaluate(() => (window as any).teilDa === true);

test('Lern-Apps Schnittstelle: kommt eine Skriptdatei nicht an, lädt die Seite einmal von selbst neu', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  await openApp(page, `${STUFE_0}/`);
  let asked = 0;
  const loads = await withPart(page, (route) => (++asked === 1 ? route.abort() : route.fulfill(PART)));
  await page.goto(`${STUFE_0}/`);
  await expect.poll(() => loads.length).toBe(2);
  await page.waitForLoadState('load');
  await expect.poll(() => partThere(page)).toBe(true);
  await expect(page.getByTestId('lernapp_unvollstaendig')).toHaveCount(0);
  // the next time it may do so again
  expect(await page.evaluate(() => sessionStorage.getItem('lernapp:/:neu_geladen'))).toBeNull();
});

test('Lern-Apps Schnittstelle: bleibt die Skriptdatei weg, sagt es die Seite und lädt nicht endlos neu', async ({ page, context }) => {
  await login(page, ACCOUNTS.schueler);
  await openApp(page, `${STUFE_0}/`);
  let there = 'weg';
  const loads = await withPart(page, (route) => {
    if (there === 'weg') return route.abort();
    // reachable for the check, but never for the page itself
    if (there === 'wackelt' && route.request().resourceType() === 'script') return route.abort();
    return route.fulfill(PART);
  });
  await page.goto(`${STUFE_0}/`);
  const box = page.getByTestId('lernapp_unvollstaendig');
  await expect(box).toBeVisible();
  await expect(box).toContainText('Die App ist nicht ganz geladen');
  await expect(box.getByRole('button', { name: 'Neu laden' })).toBeFocused();
  expect(loads.length, 'not reachable: no reload').toBe(1);

  // without a connection the button says so, and the page stays
  await context.setOffline(true);
  await page.unroute(`${STUFE_0}/`);
  await box.getByRole('button', { name: 'Neu laden' }).click();
  await expect(box.getByTestId('lernapp_unvollstaendig_status')).toContainText('keine Verbindung');
  expect(loads.length).toBe(1);
  await context.setOffline(false);

  // one reload by itself, then the message
  await page.unroute(`${STUFE_0}/teil.js`);
  there = 'wackelt';
  const more = await withPart(page, (route) => (there === 'wackelt' && route.request().resourceType() === 'script' ? route.abort() : route.fulfill(PART)));
  await box.getByRole('button', { name: 'Neu laden' }).click();
  await expect.poll(() => more.length).toBe(2);
  await expect(box).toBeVisible();
  await page.waitForTimeout(2500);
  expect(more.length, 'no second reload by itself').toBe(2);
  there = 'da';
  await box.getByRole('button', { name: 'Neu laden' }).click();
  await expect.poll(() => more.length).toBe(3);
  await expect.poll(() => partThere(page).catch(() => false)).toBe(true);
  await expect(box).toHaveCount(0);
});

test('Lern-Apps Schnittstelle: eine Skriptdatei, die es nicht gibt, hält die App nicht auf und geht an die Lehrkraft', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  await openApp(page, `${STUFE_0}/`);
  // (not really sent: the list of errors belongs to other tests)
  const errors: any[] = [];
  await page.route('**/api/lernapp/v1/fehler', async (route: any) => {
    if (route.request().method() !== 'PUT') return route.continue();
    errors.push(route.request().postDataJSON());
    await route.fulfill({ status: 200, contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': STUFE_0 }, body: '{"ok":true}' });
  });
  const loads = await withPart(page, (route) => route.fulfill({ status: 404, body: 'nicht da' }));
  await page.goto(`${STUFE_0}/`);
  await expect.poll(() => errors).toEqual([{ text: 'Skriptdatei fehlt', quelle: '/teil.js' }]);
  expect(loads.length, 'once: a new version may have replaced it').toBe(2);
  await expect(page.getByTestId('lernapp_unvollstaendig')).toHaveCount(0);
  await answerRight(page);
  await expect(page.locator('#beste')).not.toHaveText('0');
});

test('Lern-Apps Schnittstelle: fehlt lernapp-1.js selbst, hilft die Zeile aus der Anleitung', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  await openApp(page, `${STUFE_0}/`);
  // (the app's own code fails without LernApp: that is the point)
  const line = `<script src="_lernapp/lernapp-1.js" onerror="document.addEventListener('DOMContentLoaded', function () {
  document.body.innerHTML = '<p>Die App ist nicht ganz geladen, wahrscheinlich war die Verbindung kurz weg.</p>' +
    '<button onclick=&quot;location.reload()&quot;>Neu laden</button>'; })"></script>`;
  await page.route(`${STUFE_0}/`, async (route: any) => {
    const answer = await route.fetch({ maxRedirects: 0 });
    await route.fulfill({ response: answer, body: `<!doctype html><html lang="de"><head><meta charset="utf-8">${line}</head><body><p id="inhalt">App</p></body></html>` });
  });
  await page.route(`${STUFE_0}/_lernapp/lernapp-1.js`, (route: any) => route.abort());
  await page.goto(`${STUFE_0}/`);
  await expect(page.locator('body')).toContainText('Die App ist nicht ganz geladen');
  await page.unroute(`${STUFE_0}/_lernapp/lernapp-1.js`);
  await page.getByRole('button', { name: 'Neu laden' }).click();
  await expect(page.locator('#inhalt')).toBeVisible();
  await expect(page.getByTestId('lernapp_info')).toBeVisible();
});
