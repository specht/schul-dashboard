import { test, expect, login, ACCOUNTS } from './fixtures';

// Lern-Apps, the login check of the app hosts (include/lernapp_zugang.rb,
// config.rb): no file of an app without the dashboard's login. nginx asks
// the dashboard for every file, with a cookie only the app's address sees;
// without one, /_lernapp/anmelden.html sends the browser to the login, which
// comes back over /_lernapp/zugang (a code for one use, then the cookie).
// The unregistered copies (lokal-…, LERNAPPS_OHNE_ANMELDUNG in the test
// credentials) run as on another server.

const DASHBOARD = 'http://localhost:8125';
const STUFE_0 = 'http://beispiel-stufe-0.apps.localhost:8125';
const STUFE_1 = 'http://beispiel-stufe-1.apps.localhost:8125';
const LOKAL_0 = 'http://lokal-stufe-0.apps.localhost:8125';
const VORSCHAU = 'http://vorschau.apps.localhost:8125';
const esc = (s: string) => s.replace(/[.?]/g, '\\$&');

test('Lern-Apps Anmeldung: keine Datei einer App ohne Anmeldung, das Cookie nur über einen Code für einmal und nur für diese App', async ({ page, request }) => {
  // without a login: no file, but the page that sends to the login
  for (const path of ['/', '/index.html', '/lernapp.json', '/gibt-es-nicht.html']) {
    const r = await request.get(`${STUFE_0}${path}`, { maxRedirects: 0 });
    expect(r.status(), path).toBe(401);
    const html = await r.text();
    expect(html, path).toContain('data-testid="lernapp_anmelden"');
    expect(html, path).toContain(`href="${DASHBOARD}/"`);
    expect(html, path).not.toContain('Einmaleins');
  }
  // what the script needs before the login stays open
  expect((await request.get(`${STUFE_0}/_lernapp/lernapp-1.js`)).status()).toBe(200);
  expect((await request.get(`${STUFE_0}/_lernapp/app.json`)).status()).toBe(200);
  // nothing but reading
  expect((await request.post(`${STUFE_0}/index.html`)).status()).toBe(405);
  // a copy nobody registered runs as on another server (test stack only)
  expect((await request.get(`${LOKAL_0}/`)).status()).toBe(200);

  // logged in: the dashboard sends the browser over the app's address
  await login(page, ACCOUNTS.schueler);
  const dash = await page.request.get(`${DASHBOARD}/lernapp/login?app=beispiel-stufe-0&path=%2Findex.html%3Fstart%3Dquadrate`, { maxRedirects: 0 });
  expect(dash.status()).toBe(303);
  const zugang = dash.headers()['location'];
  expect(zugang).toMatch(new RegExp(`^${esc(STUFE_0)}/_lernapp/zugang\\?code=[0-9a-zA-Z]{32}&path=%2Findex\\.html%3Fstart%3Dquadrate$`));
  // a code for another app's address opens nothing
  expect((await page.request.get(zugang.replace(STUFE_0, STUFE_1), { maxRedirects: 0 })).status()).toBe(404);
  // …and is used up then
  expect((await page.request.get(zugang, { maxRedirects: 0 })).status()).toBe(404);

  const again = (await page.request.get(`${DASHBOARD}/lernapp/login?app=beispiel-stufe-0&path=%2Findex.html`, { maxRedirects: 0 })).headers()['location'];
  const back = await page.request.get(again, { maxRedirects: 0 });
  expect(back.status()).toBe(303);
  expect(back.headers()['location']).toMatch(new RegExp(`^${esc(STUFE_0)}/index\\.html#lernapp_token=[0-9a-zA-Z]{32}$`));
  const cookie = (back.headers()['set-cookie'] || '').toLowerCase();
  expect(cookie).toContain('lernapp_zugang=');
  expect(cookie).toContain('httponly');
  expect(cookie).toContain('samesite=lax');
  expect(cookie).toContain('path=/');
  // the code works once
  expect((await page.request.get(again, { maxRedirects: 0 })).status()).toBe(404);

  // with the cookie: the files (page.request shares the browser's cookies)
  expect((await page.request.get(`${STUFE_0}/index.html`)).status()).toBe(200);
  expect(await (await page.request.get(`${STUFE_0}/`)).text()).toContain('Einmaleins');
  // a page the app doesn't have: the friendly page
  const missing = await page.request.get(`${STUFE_0}/gibt-es-nicht.html`);
  expect(missing.status()).toBe(404);
  expect(await missing.text()).toContain('Hier ist gerade keine Lern-App');
  // only for this app
  expect((await page.request.get(`${STUFE_1}/index.html`, { maxRedirects: 0 })).status()).toBe(401);
  // the app's own scripts never see the cookie
  // (a new tab fetches its token once more over the login, then stays)
  await page.goto(`${STUFE_0}/`);
  await expect.poll(async () => {
    try {
      return new URL(page.url()).origin === STUFE_0 && (await page.evaluate(() => (window as any).LernApp.ready())) !== null;
    } catch (e) {
      return false;
    }
  }, { timeout: 15000 }).toBe(true);
  expect(await page.evaluate(() => document.cookie)).not.toContain('lernapp_zugang');
});

test('Lern-Apps Anmeldung: die Vorschau nur für die Lehrkraft der App und die Administration', async ({ page, request }) => {
  const path = `/beispiel-stufe-0/${'a'.repeat(40)}/`;
  // without a login: the page that sends to the login
  const r = await request.get(`${VORSCHAU}${path}`, { maxRedirects: 0 });
  expect(r.status()).toBe(401);
  expect(await r.text()).toContain('data-testid="lernapp_anmelden"');
  // students: no
  await login(page, ACCOUNTS.schueler);
  const login0 = `${DASHBOARD}/lernapp/login?vorschau=1&app=beispiel-stufe-0&path=${encodeURIComponent(path)}`;
  expect((await page.request.get(login0, { maxRedirects: 0 })).status()).toBe(403);
});

test('Lern-Apps Anmeldung: die Vorschau-Anmeldung der Administration gilt nur für den Ordner der App und öffnet keine Schnittstelle', async ({ page, request }) => {
  const path = `/beispiel-stufe-0/${'a'.repeat(40)}/`;
  await login(page, ACCOUNTS.admin);
  const dash = await page.request.get(`${DASHBOARD}/lernapp/login?vorschau=1&app=beispiel-stufe-0&path=${encodeURIComponent(path)}`, { maxRedirects: 0 });
  expect(dash.status()).toBe(303);
  const zugang = dash.headers()['location'];
  expect(zugang).toMatch(new RegExp(`^${esc(VORSCHAU)}/_lernapp/zugang\\?code=`));
  const back = await page.request.get(zugang, { maxRedirects: 0 });
  expect(back.status()).toBe(303);
  // the preview runs without the dashboard: no token in the address
  expect(back.headers()['location']).toBe(`${VORSCHAU}${path}`);
  const cookie = back.headers()['set-cookie'] || '';
  expect(cookie.toLowerCase()).toContain('path=/beispiel-stufe-0/');
  const token = /lernapp_zugang=([0-9A-Za-z]+)/.exec(cookie)![1];
  // as a bearer token for the interface: no
  expect((await request.get(`${DASHBOARD}/api/lernapp/v1/session`, { headers: { Authorization: `Bearer ${token}`, Origin: STUFE_0 } })).status()).toBe(401);
  // another app's folder in the preview: not with this cookie
  expect((await page.request.get(`${VORSCHAU}/beispiel-stufe-1/${'a'.repeat(40)}/`, { maxRedirects: 0 })).status()).toBe(401);
});
