import { test as base, expect, Page, APIRequestContext, Locator, BrowserContext, TestInfo } from '@playwright/test';
import type { Cookie } from '@playwright/test';
import crypto from 'crypto';
import path from 'path';

// The test stack runs in production mode: login codes are random and sent by
// mail to the Mailpit container, teachers need a second factor. See
// doc/Tests.md and test/e2e/seed.cypher.

const MAILPIT_URL = process.env.MAILPIT_URL || 'http://localhost:8126';

// must match test/e2e/seed.cypher
export const TEST_OTP_SECRET = 'JBSWY3DPEHPK3PXP';

// Accounts from src/example-data. Parents have no accounts of their own
// (they only appear as mailing list recipients).
export const ACCOUNTS = {
  // teacher, admin and class teacher of 5a; logs in with the OTP app
  admin: 'clarke@beispielschule.de',
  // teacher with forced two-factor login (email code, then OTP)
  teacher: 'torstenson@beispielschule.de',
  // students: 5a (lower school) and 11 (upper school), email code
  schueler: 'max.mustermann@mail.beispielschule.de',
  schueler_oberstufe: 'alice.mustermann@mail.beispielschule.de',
};

// Further role accounts, only in the test stack's copy of the example data
// (test/prepare_example_data.rb). All log in with an e-mail code.
export const ROLE_ACCOUNTS: Record<string, string> = {
  zeugnis_admin: 'zeugnis.admin@beispielschule.de', // teacher: report cards, OKO, Kurslisten, Projekttage, Lab8/9, Antikenfahrt, timetable data
  technikteam: 'technik@beispielschule.de', // teacher: technology team, aula, news, monitors
  sekretariat: 'sekretariat@beispielschule.de', // staff: Sekretariat, lunch, photos
  bibliothek: 'bibliothek@beispielschule.de', // staff: library management
  gev: 'gev@beispielschule.de', // parent council
  externe_ag: 'externe.ag@beispielschule.de', // external club leader
  sv: 'elli.mustermann@mail.beispielschule.de', // student with student council roles
  otium: 'otium.aufsicht@beispielschule.de', // teacher on Otium duty (role OTIUM)
};

type Factor = 'email' | 'otp';
const LOGIN_FACTORS: Record<string, { first: Factor; second?: Factor }> = {
  [ACCOUNTS.admin]: { first: 'otp' },
  [ACCOUNTS.teacher]: { first: 'email', second: 'otp' },
  [ACCOUNTS.schueler]: { first: 'email' },
  [ACCOUNTS.schueler_oberstufe]: { first: 'email' },
};

// Collects server errors (5xx), uncaught JavaScript errors and console
// errors of a page.
export function watchPage(page: Page) {
  const watched = {
    serverErrors: [] as string[], pageErrors: [] as string[], consoleErrors: [] as string[],
    nativeDialogs: [] as string[],
  };
  // Native alert()/confirm()/prompt() are not allowed (AGENTS.md) – use
  // dashboardAlert()/dashboardConfirm() from _template.html.
  page.on('dialog', async (dialog) => {
    watched.nativeDialogs.push(`${dialog.type()}: ${dialog.message().slice(0, 80)}`);
    await dialog.dismiss();
  });
  page.on('response', (response) => {
    if (response.status() >= 500) watched.serverErrors.push(`${response.status()} ${response.url()}`);
  });
  page.on('pageerror', (error) => {
    // message plus the first stack frames, so the report shows where it happened
    const frames = (error.stack || '').split('\n').filter((l) => l.trim().startsWith('at ')).slice(0, 3);
    watched.pageErrors.push([error.message, ...frames.map((l) => l.trim())].join(' | '));
  });
  page.on('console', (msg) => {
    if (msg.type() === 'error') watched.consoleErrors.push(msg.text());
  });
  return watched;
}

// Every test fails if the server answers with a 5xx or the page throws an
// uncaught JavaScript error – for the default `page` and for every page
// opened with `newUserPage`. Console errors are attached to the report.
// Tests that expect a 5xx (see TODO.md) remove it from `serverErrors`.
// The bubble that points at »Problem melden« (problem_report.rb) comes up on
// its own once per account, 600 ms after a page loaded, and covers whatever
// lies beside the entry – in the test stack, where most accounts never
// confirmed it, on nearly every page. Tests keep it from starting by itself;
// problem-report.spec.ts checks it (and starts it by hand there).
async function quietProblemHint(context: BrowserContext, testInfo: TestInfo) {
  if (path.basename(testInfo.file) === 'problem-report.spec.ts') return;
  await context.addInitScript(() => {
    Object.defineProperty(window, 'PR_HINT_AUTO', { configurable: true, get: () => false, set: () => {} });
  });
}

export const test = base.extend<{
  serverErrors: string[];
  newUserPage: () => Promise<Page>;
}>({
  serverErrors: [async ({ page }, use, testInfo) => {
    await quietProblemHint(page.context(), testInfo);
    const watched = watchPage(page);
    await use(watched.serverErrors);
    await checkWatched(watched, testInfo, 'page');
  }, { auto: true }],

  // A page in a separate browser context, e.g. for a second user.
  newUserPage: async ({ browser }, use, testInfo) => {
    const opened: { watched: ReturnType<typeof watchPage>; close: () => Promise<void> }[] = [];
    await use(async () => {
      const context = await browser.newContext();
      await quietProblemHint(context, testInfo);
      const page = await context.newPage();
      opened.push({ watched: watchPage(page), close: () => context.close() });
      return page;
    });
    for (const [i, { watched, close }] of opened.entries()) {
      await close();
      await checkWatched(watched, testInfo, `user page ${i + 1}`);
    }
  },
});

async function checkWatched(watched: ReturnType<typeof watchPage>, testInfo: any, label: string) {
  if (watched.consoleErrors.length > 0) {
    await testInfo.attach(`console-errors (${label})`, { body: watched.consoleErrors.join('\n'), contentType: 'text/plain' });
  }
  expect(watched.serverErrors, `server errors (HTTP 5xx) – ${label}`).toEqual([]);
  expect(watched.pageErrors, `uncaught JavaScript errors – ${label}`).toEqual([]);
  expect(watched.nativeDialogs, `native browser dialogs – ${label}`).toEqual([]);
}

// The dialog of dashboardAlert()/dashboardConfirm() (#__template_modal).
export function dashboardDialog(page: Page) {
  return page.locator('#__template_modal');
}

// Neues Design, lists with actions (pv_list in preview.js): an action of a
// row – in the row on larger screens, otherwise in its "•••" menu (on phones
// the sheet with all actions).
export async function listAction(page: Page, row: Locator, name: string) {
  const inRow = row.locator(':scope > .pv-lrow-actions > .pv-lact', { hasText: name });
  if (await inRow.count() > 0 && await inRow.first().isVisible()) {
    await inRow.first().click();
    return;
  }
  await row.locator(':scope > .pv-lrow-actions > .pv-lmore').click();
  await page.locator('.pv-amenu').getByRole('menuitem', { name, exact: true }).click();
}

// The week the timetable shows first: the current one, or the next one on
// weekends (same rule as the timetable page).
export function displayedSchoolWeek(now = new Date()) {
  const monday = new Date(now);
  const day = (now.getDay() + 6) % 7; // 0 = Monday
  monday.setDate(now.getDate() - day + (day >= 5 ? 7 : 0));
  return [0, 1, 2, 3, 4].map((i) => {
    const d = new Date(monday);
    d.setDate(monday.getDate() + i);
    return d;
  });
}

// The timetable shows the week as a grid from 768 px on (arrows in the header
// above it) and a single day as an agenda on phones (the day strip above it:
// swiped a week ahead or back, a tap chooses the day) – timetable.html.
const timetableAsAgenda = (page: Page) => (page.viewportSize()?.width ?? 1280) < 768;

// A swipe with one finger, as real touch events (phones only).
export async function swipeOn(page: Page, selector: string, dx: number) {
  const box = (await page.locator(selector).boundingBox())!;
  const x = box.x + box.width / 2, y = box.y + box.height / 2;
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
  for (let i = 1; i <= 8; i++) {
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: x + (dx * i) / 8, y }] });
    await page.waitForTimeout(30);
  }
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await cdp.detach();
}

// Navigates the timetable until `day` is shown: the week with its column on
// larger screens, the day itself in the agenda on phones (school days only).
export async function showDayInTimetable(page: Page, day: Date) {
  const target = isoDate(day);
  if (timetableAsAgenda(page)) {
    const weekday = day.getDay();
    if (weekday === 0 || weekday === 6) throw new Error(`${target} is no school day`);
    const strip = page.locator('#pv_day_strip');
    const chips = strip.locator('.pv-strip-day');
    await expect(page.locator('body.pv-agenda-on #pv_agenda')).toBeVisible();
    await expect(chips).toHaveCount(5);
    // the Monday of the shown week
    const shownMonday = () => page.evaluate(() => {
      const d = new Date((window as unknown as { calendar: { view: { currentStart: Date } } }).calendar.view.currentStart);
      d.setDate(d.getDate() - ((d.getDay() + 6) % 7));
      return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
    });
    const monday = new Date(day);
    monday.setDate(day.getDate() - (weekday - 1));
    const targetMonday = isoDate(monday);
    // the weekday first: a tap on its chip (taps right after a swipe don't
    // count, and that is measured with Date.now(), which tests may stop) …
    const chip = chips.nth(weekday - 1);
    await chip.click();
    await expect(chip).toHaveClass(/pv-strip-active/);
    // … then the week: swiping keeps the weekday
    for (let i = 0; i < 40; i++) {
      const shown = await shownMonday();
      if (shown === targetMonday) break;
      // a week ahead: to the left
      await swipeOn(page, '#pv_day_strip', targetMonday > shown ? -220 : 220);
      await expect.poll(shownMonday).not.toBe(shown);
    }
    expect(await shownMonday()).toBe(targetMonday);
    await expect(chip).toHaveClass(/pv-strip-active/);
    await expect(chip).toHaveAttribute('aria-label', new RegExp(`^\\S+ ${day.getDate()}\\.,`));
    return;
  }
  const column = page.locator(`td.fc-timegrid-col[data-date="${target}"]`);
  const shown = page.locator('td.fc-timegrid-col[data-date]');
  await expect(shown.first()).toBeVisible();
  const head = page.locator('#pv_week_head');
  for (let i = 0; i < 40 && (await column.count()) === 0; i++) {
    const first = await shown.first().getAttribute('data-date');
    await head.getByRole('button', { name: target < first! ? 'Zurück' : 'Weiter', exact: true }).click();
  }
  await expect(column).toBeVisible();
}

// The timetable as it is shown: the week's grid, on phones the day's agenda
// (the grid is hidden there).
export function shownTimetable(page: Page) {
  return page.locator('body:not(.pv-agenda-on) #calendar .fc-timegrid, body.pv-agenda-on #pv_agenda');
}

// The entries of `day` once showDayInTimetable showed it: its lessons,
// appointments and duties – blocks in its column of the week grid, cards in
// the agenda on phones. Clicking one opens the lesson dialog either way.
export function timetableEntries(page: Page, day: Date) {
  return page.locator([
    `body:not(.pv-agenda-on) td.fc-timegrid-col[data-date="${isoDate(day)}"] .fc-event`,
    'body.pv-agenda-on #pv_agenda .pv-ag-card',
    'body.pv-agenda-on #pv_agenda .pv-ag-duty',
  ].join(', '));
}

// The Kursbuch's first lesson of the week the timetable shows first, and its
// day. Rows show the date as »Mo 7.12.«; opened by the date (the row's middle
// may hold a link from an earlier test, which would open a new tab).
export async function kursbuchLessonOfDisplayedWeek(page: Page) {
  const week = displayedSchoolWeek();
  const short = (d: Date) => `${d.getDate()}\\.${d.getMonth() + 1}\\.`;
  const row = page.locator('tr.lesson').filter({
    has: page.locator('.pv-kb-day', { hasText: new RegExp(`(?:^|\\D)(?:${week.map(short).join('|')})$`) }),
  }).first();
  await expect(row).toBeVisible();
  const dayText = (await row.locator('.pv-kb-day').innerText()).trim();
  const day = week.find((d) => new RegExp(`(?:^|\\D)${short(d)}$`).test(dayText))!;
  return { row, day };
}

// The next Monday after today, and the Friday before it: two school days in
// different weeks that students can both see (they only see appointments up
// to TIMETABLE_ENTRIES_VISIBLE_AHEAD_DAYS = 7 days ahead).
export function fridayAndFollowingMonday(now = new Date()) {
  const monday = new Date(now);
  monday.setHours(12, 0, 0, 0);
  monday.setDate(monday.getDate() + (((8 - monday.getDay()) % 7) || 7));
  const friday = new Date(monday);
  friday.setDate(monday.getDate() - 3);
  return { friday, monday };
}

export const isoDate = (d: Date) =>
  `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
export const germanDate = (d: Date) =>
  `${String(d.getDate()).padStart(2, '0')}.${String(d.getMonth() + 1).padStart(2, '0')}.${d.getFullYear()}`;

export { expect };

// ---- codes ------------------------------------------------------------

function base32Decode(input: string): Buffer {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  let bits = '';
  for (const c of input.replace(/=+$/, '').toUpperCase()) {
    const value = alphabet.indexOf(c);
    if (value < 0) throw new Error(`invalid base32 character ${c}`);
    bits += value.toString(2).padStart(5, '0');
  }
  const bytes: number[] = [];
  for (let i = 0; i + 8 <= bits.length; i += 8) bytes.push(parseInt(bits.slice(i, i + 8), 2));
  return Buffer.from(bytes);
}

// RFC 6238 TOTP as used by ROTP in the app: SHA1, 6 digits, 30 s steps
export function totp(secret = TEST_OTP_SECRET, now = Date.now()): string {
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(now / 1000 / 30)));
  const hmac = crypto.createHmac('sha1', base32Decode(secret)).update(counter).digest();
  const offset = hmac[hmac.length - 1] & 0xf;
  const code = (hmac.readUInt32BE(offset) & 0x7fffffff) % 1_000_000;
  return code.toString().padStart(6, '0');
}

function mailQuery(email: string) {
  return encodeURIComponent(`to:"${email}" subject:"Anmeldecode"`);
}

// »2026-12-17« as date fields show it (German writing, preview/datum-zeit.js)
export function deDate(iso: string) {
  const [y, m, d] = iso.split('-');
  return `${d}.${m}.${y}`;
}

export async function clearLoginMails(email: string) {
  if (process.env.LOGIN_CODE) return; // fixed code, no test mailbox involved
  await fetch(`${MAILPIT_URL}/api/v1/search?query=${mailQuery(email)}`, { method: 'DELETE' });
}

// Waits for a "Dein Anmeldecode lautet …" mail and returns the code.
export async function waitForMailedCode(email: string, timeoutMs = 15_000): Promise<string> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const response = await fetch(`${MAILPIT_URL}/api/v1/search?query=${mailQuery(email)}`);
    const { messages } = await response.json();
    const code = messages?.[0]?.Subject?.match(/(\d{6})/)?.[1];
    if (code) return code;
    await new Promise((resolve) => setTimeout(resolve, 250));
  }
  throw new Error(`no login code mail for ${email} within ${timeoutMs} ms`);
}

// Exploratory runs against a development instance (fixed login code there,
// see doc/Tests.md): LOGIN_CODE=123456
const FIXED_LOGIN_CODE = process.env.LOGIN_CODE;

async function codeFor(factor: Factor, email: string) {
  if (FIXED_LOGIN_CODE) return FIXED_LOGIN_CODE;
  if (factor === 'otp') return totp();
  const code = await waitForMailedCode(email);
  await clearLoginMails(email);
  return code;
}

// ---- login --------------------------------------------------------------

// The login page enables its button on keyup/change only, so type like a
// person instead of using fill() (which only fires `input`).
export async function typeEmail(page: Page, email: string) {
  await page.locator('#email').pressSequentially(email);
}

// Sessions of real logins, reused by later tests in this worker: a UI login
// costs about a second (the login page, typing, the code mail, the start
// page), and the suite logs in several hundred times. A reused session is
// checked on the way: the start page shows the login form when it has ended
// (logged out, purged), then login() logs in for real. Only cookies with a
// single session are kept – after switching accounts in one context the sid
// cookie lists several. Specs that test logging in, sessions or the second
// factor always log in for real, and E2E_FRESH_LOGINS=1 turns reuse off.
const SESSIONS = new Map<string, Cookie[]>();
const FRESH_LOGIN_SPECS = new Set(['login.spec.ts', 'session.spec.ts', 'otp-nudge.spec.ts', 'design-preview-login.spec.ts']);

function reusesSessions(fresh?: boolean) {
  if (fresh || process.env.E2E_FRESH_LOGINS === '1' || process.env.LOGIN_CODE) return false;
  try {
    return !FRESH_LOGIN_SPECS.has(path.basename(test.info().file));
  } catch {
    return false; // outside a test
  }
}

// The dashboard's own cookies carry the __Host- prefix outside development
// (Main.host_cookie_name); the test stack runs in production mode.
export const hostCookie = (name: string) => `__Host-${name}`;
export const SESSION_COOKIE = hostCookie('sid');

// A __Host- cookie can only be added with a secure URL (no Domain); the
// browser still sends it to http://localhost, a secure context.
export function hostCookieFor(baseURL: string, name: string, value: string) {
  return { name: hostCookie(name), value, url: `https://${new URL(baseURL).hostname}/`, secure: true };
}

function restorable(cookies: Cookie[]) {
  return cookies.map((c) => c.name.startsWith('__Host-')
    ? { name: c.name, value: c.value, url: `https://${c.domain.replace(/^\./, '')}/`, secure: true,
        httpOnly: c.httpOnly, sameSite: c.sameSite, expires: c.expires }
    : c);
}

export async function login(page: Page, email: string, options: { fresh?: boolean } = {}) {
  const reuse = reusesSessions(options.fresh);
  const saved = reuse ? SESSIONS.get(email) : undefined;
  if (saved) {
    await page.context().addCookies(restorable(saved));
    // where a real login ends, too
    await page.goto('/');
    if ((await page.locator('#email').count()) === 0) return;
    SESSIONS.delete(email);
    await page.context().clearCookies();
  }
  await loginWithCode(page, email);
  if (reuse) {
    const cookies = await page.context().cookies();
    const sid = cookies.find((c) => c.name === SESSION_COOKIE);
    if (sid && !sid.value.includes(',') && !decodeURIComponent(sid.value).includes(',')) SESSIONS.set(email, cookies);
  }
}

async function loginWithCode(page: Page, email: string) {
  await page.goto('/');
  await loginOnThisPage(page, email);
}

// Logs in on the login form the page shows now (e.g. after a redirect to
// /login?return_to=…) and waits until the code page is left.
export async function loginOnThisPage(page: Page, email: string) {
  const factors = LOGIN_FACTORS[email] || { first: 'email' };
  await clearLoginMails(email);
  await typeEmail(page, email);
  await page.locator('#submit').click();
  await page.waitForURL(/\/c\//);
  await page.locator('#code').fill(await codeFor(factors.first, email));
  await page.locator('#submit').click();
  if (factors.second) {
    await expect(page.locator('#div_forced_2fa')).toBeVisible();
    await page.locator('#code2').fill(await codeFor(factors.second, email));
    await page.locator('#submit2').click();
  }
  await page.waitForURL((url) => !url.pathname.startsWith('/c/'));
}

// Opens the profile menu: from the profile at the bottom of the sidebar on
// larger screens; on phones »Mehr« in the tab bar opens a sheet with the whole
// menu, the profile's entries always open at its top.
export async function openProfileMenu(page: Page) {
  const menu = page.locator('[aria-labelledby="navbarDropdownProfile"]');
  const more = page.locator('#bu_pv_more');
  if (await more.isVisible()) {
    const sheet = page.locator('#navbarTogglerDemo02');
    if (!(await sheet.evaluate((el) => el.classList.contains('show')))) await more.click();
    await expect(sheet).toHaveClass(/\bshow\b/);
    await expect(menu).toBeVisible();
    return;
  }
  await expect(async () => {
    if (!(await menu.isVisible())) await page.locator('#navbarDropdownProfile').click();
    await expect(menu).toBeVisible({ timeout: 2000 });
  }).toPass({ timeout: 10_000 });
}

// Enters email and code on the login pages, without visiting / first –
// for the "Zusätzliche Anmeldung…" flow that starts on /login.
export async function loginOnCurrentPage(page: Page, email: string) {
  const factors = LOGIN_FACTORS[email] || { first: 'email' };
  await clearLoginMails(email);
  await typeEmail(page, email);
  await page.locator('#submit').click();
  await page.waitForURL(/\/c\//);
  await page.locator('#code').fill(await codeFor(factors.first, email));
  await page.locator('#submit').click();
  await page.waitForURL((url) => !url.pathname.startsWith('/c/'));
}

// Logs an API request context in via the JSON API (no browser needed).
export async function apiLogin(request: APIRequestContext, email: string) {
  const factors = LOGIN_FACTORS[email] || { first: 'email' };
  await clearLoginMails(email);
  const loginResponse = await request.post('/api/login', { data: { email } });
  expect(loginResponse.status(), `login for ${email}`).toBe(200);
  const { tag } = await loginResponse.json();
  const confirm = await request.post('/api/confirm_login', {
    data: { tag, code: await codeFor(factors.first, email) },
  });
  expect(confirm.status(), `confirm_login for ${email}`).toBe(200);
  const confirmed = await confirm.json();
  if (confirmed.force_2fa) {
    expect(factors.second, `unexpected second factor for ${email}`).toBeDefined();
    const second = await request.post('/api/confirm_forced_2fa_login', {
      data: { tag, code: '', code2: await codeFor(factors.second!, email) },
    });
    expect(second.status(), `confirm_forced_2fa_login for ${email}`).toBe(200);
  }
}
