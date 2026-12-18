import { test, expect } from './fixtures';

// Lern-Apps are served at <id>.apps.localhost in the test stack (env.test.rb),
// each app from its own folder (test.sh copies test/lernapps/demo-app). The
// app hosts are static only and send a Content Security Policy that lets
// nothing be loaded from or sent to another server except the dashboard.

const APP = 'http://demo-app.apps.localhost:8125';

test('Lern-App-Host: liefert die App mit festen Regeln aus', async ({ page }) => {
  const response = await page.goto(`${APP}/`);
  expect(response?.status()).toBe(200);
  const headers = response!.headers();
  const csp = headers['content-security-policy'];
  expect(csp).toContain("default-src 'self'");
  expect(csp).toContain("connect-src 'self' http://localhost:8125");
  expect(csp).toContain("frame-ancestors 'none'");
  expect(csp).toContain("form-action 'none'");
  expect(headers['permissions-policy']).toContain('microphone=()');
  expect(headers['permissions-policy']).toContain('camera=()');
  expect(headers['x-content-type-options']).toBe('nosniff');

  // the app's own files work, also from a sub folder
  await expect(page.locator('#titel')).toHaveText('Demo-App');
  await expect(page.locator('#stand')).toHaveText('bereit');
});

test('Lern-App-Host: nichts von anderen Servern', async ({ page }) => {
  await page.goto(`${APP}/`);
  await expect.poll(() => page.evaluate(() => Object.keys((window as any).versuche).length)).toBe(3);
  const versuche = await page.evaluate(() => (window as any).versuche);
  expect(versuche).toEqual({ fetch: 'blockiert', bild: 'blockiert', skript: 'blockiert' });
  const verstoesse: string[] = await page.evaluate(() => (window as any).verstoesse);
  for (const directive of ['connect-src', 'img-src', 'script-src']) {
    expect(verstoesse.some((v) => v.startsWith(directive) && v.includes('example.org')), directive).toBe(true);
  }
});

test('Lern-App-Host: nur lesen, keine versteckten Dateien, keine fremde Schnittstelle', async ({ page }) => {
  await page.goto(`${APP}/`);
  const status = (path: string, method = 'GET') =>
    page.evaluate(async ([p, m]) => (await fetch(p, { method: m })).status, [path, method]);
  expect(await status('/unterordner/aufgaben.json')).toBe(200);
  expect(await status('/', 'POST')).toBe(405);
  expect(await status('/.versteckt/geheim.txt')).toBe(404);
  expect(await status('/_lernapp/andere.js')).toBe(404);
  expect(await status('/gibt-es-nicht.html')).toBe(404);
});

test('Lern-App-Host: eine unbekannte App gibt es nicht (mit einer freundlichen Seite), das Dashboard bleibt, wo es ist', async ({ page }) => {
  const response = await page.goto('http://keine-app.apps.localhost:8125/');
  expect(response?.status()).toBe(404);
  // a friendly page, not nginx's: no app (yet) at this address, the way
  // back to the dashboard
  await expect(page.getByTestId('lernapp_fehlt')).toContainText('Hier ist gerade keine Lern-App');
  await expect(page.getByTestId('lernapp_fehlt_dashboard')).toHaveAttribute('href', 'http://localhost:8125/');
  expect(response!.headers()['content-security-policy']).toContain("default-src 'self'");
  // also for a page an app doesn't have, and at the test address
  const missing = await page.goto(`${APP}/gibt-es-nicht.html`);
  expect(missing?.status()).toBe(404);
  await expect(page.getByTestId('lernapp_fehlt')).toBeVisible();
  const test = await page.goto('http://test-keine-app.apps.localhost:8125/');
  expect(test?.status()).toBe(404);
  await expect(page.getByTestId('lernapp_fehlt')).toBeVisible();
  // the page itself isn't a file of the apps
  expect((await page.goto(`${APP}/_lernapp/fehlt.html`))?.status()).toBe(404);
  // the dashboard's own host is unaffected
  const ping = await page.goto('/api/ping');
  expect(ping?.status()).toBe(200);
});
