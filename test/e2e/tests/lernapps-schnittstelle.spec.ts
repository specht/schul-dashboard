import { test, expect } from './fixtures';
import * as fs from 'fs';

// The interface of the Lern-Apps (src/static/lernapps/lernapp-1.js,
// doc/Lern-Apps.md »Die Schnittstelle«), with the example apps of
// lernapps/beispiele: test.sh copies them to the app hosts' folder, the seed
// (seed.cypher) registers them as active. On the platform the script learns
// about the app from /_lernapp/app.json; the copy under an id nobody
// registered (lokal-…) runs as on another server or locally.

const DASHBOARD = 'http://localhost:8125';
const STUFE_0 = 'http://beispiel-stufe-0.apps.localhost:8125';
const LOKAL_0 = 'http://lokal-stufe-0.apps.localhost:8125';

async function ready(page: any) {
  return page.evaluate(() => (window as any).LernApp.ready());
}

// answers the shown task correctly
async function answerRight(page: any) {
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
    id: 'beispiel-stufe-0', title: 'Einmaleins (Beispiel Stufe 0)', level: 0, open_without_login: true,
    purpose: null, capabilities: [], dashboard: DASHBOARD,
  });
  expect(app.manifest.starts.map((s: any) => s.id)).toEqual(['kleines', 'quadrate']);
  expect(app.manifest.settings).toEqual([
    { key: 'bis', label: 'Größter Faktor', type: 'number', min: 5, max: 20, default: 10 },
  ]);
  // nothing about apps nobody registered or enabled, nothing but reading
  expect((await request.get(`${LOKAL_0}/_lernapp/app.json`)).status()).toBe(404);
  expect((await request.get('http://demo-app.apps.localhost:8125/_lernapp/app.json')).status()).toBe(404);
  expect((await request.post(`${STUFE_0}/_lernapp/app.json`)).status()).toBe(403);
});

test('Lern-Apps Schnittstelle: Stufe 0 auf der Plattform – offen ohne Anmeldung, mit Info-Knopf', async ({ page }) => {
  await page.goto(`${STUFE_0}/`);
  const info = await ready(page);
  expect(info).toEqual({
    level: 0, role: 'guest', first_name: null, theme: 'light', online: true, start: null, assignment: null,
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
  await expect(panel.getByTestId('lernapp_stufe')).toHaveText('Stufe 0: Bleibt auf dem Gerät');
  await expect(panel).toContainText('Die App speichert nichts im Dashboard.');
  await expect(panel.getByTestId('lernapp_einstellungen')).toHaveText('Größter Faktor: 10');
  await expect(panel).not.toContainText('Lokaler Test');
  await page.keyboard.press('Escape');
  await expect(panel).toBeHidden();
  await expect(button).toBeFocused();
});

test('Lern-Apps Schnittstelle: Einstiege über ?start=, hell und dunkel', async ({ page }) => {
  await page.goto(`${STUFE_0}/?start=quadrate`);
  expect((await ready(page)).start).toBe('quadrate');
  await expect(page.locator('#bu_quadrate')).toHaveAttribute('aria-pressed', 'true');
  const [a, b] = ((await page.locator('#aufgabe').textContent()) as string).split('×').map((x) => x.trim());
  expect(a).toBe(b);

  // unknown starts come as null
  await page.goto(`${STUFE_0}/?start=gibt-es-nicht`);
  expect((await ready(page)).start).toBeNull();
  await expect(page.locator('#bu_kleines')).toHaveAttribute('aria-pressed', 'true');

  await page.emulateMedia({ colorScheme: 'dark' });
  await page.goto(`${STUFE_0}/`);
  expect((await ready(page)).theme).toBe('dark');
  await expect(page.locator('html')).toHaveAttribute('data-theme', 'dark');
});

test('Lern-Apps Schnittstelle: Stand herunterladen und einen alten Stand laden', async ({ page }) => {
  await page.goto(`${STUFE_0}/`);
  await ready(page);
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
