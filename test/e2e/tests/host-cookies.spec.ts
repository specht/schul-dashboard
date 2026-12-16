import { test, expect, login, hostCookie, SESSION_COOKIE, ACCOUNTS } from './fixtures';
import type { BrowserContext, Page } from '@playwright/test';

// The dashboard's own cookies (session, device, look) carry the __Host-
// prefix (Main.host_cookie_name): host-only and Secure. Cookies from before
// the prefix are read once more and replaced, so nobody has to log in again
// (until HOST_COOKIE_TRANSITION_UNTIL).

const cookie = async (context: BrowserContext, name: string) =>
  (await context.cookies()).find((c) => c.name === name);

// who the dashboard sees: only the admin gets the bot's state
const seenAsAdmin = async (page: Page) => {
  const response = await page.request.post('/api/mail_password_reset_status', { data: {} });
  return response.ok() && 'bot_active' in (await response.json());
};

test.beforeEach(async ({}, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'cookies, not layout: once is enough');
});

test('Cookies: die Sitzung nur unter __Host-sid, nur für diesen Host', async ({ page, baseURL }) => {
  await login(page, ACCOUNTS.admin, { fresh: true });
  const sid = (await cookie(page.context(), SESSION_COOKIE))!;
  expect(sid).toBeTruthy();
  expect(sid.secure).toBe(true);
  expect(sid.httpOnly).toBe(true);
  expect(sid.path).toBe('/');
  expect(sid.domain).toBe(new URL(baseURL!).hostname);
  expect(await cookie(page.context(), 'sid')).toBeUndefined();
  expect(await cookie(page.context(), hostCookie('ui_preview'))).toBeTruthy();
  expect(await cookie(page.context(), 'ui_preview')).toBeUndefined();
  expect(await seenAsAdmin(page)).toBe(true);

  // the prefixed cookie wins over one of the old name, even one with
  // someone else's valid session
  const other = await page.context().browser()!.newContext();
  const otherPage = await other.newPage();
  await login(otherPage, ACCOUNTS.schueler, { fresh: true });
  const studentSid = (await cookie(other, SESSION_COOKIE))!.value;
  await other.close();
  await page.context().addCookies([{ name: 'sid', value: studentSid, url: baseURL! }]);
  expect(await seenAsAdmin(page)).toBe(true);

  // logging out removes the session cookie
  await page.request.post('/api/logout');
  expect(await cookie(page.context(), SESSION_COOKIE)).toBeUndefined();
});

test('Cookies: eine Sitzung von vor dem Präfix gilt weiter und wird ersetzt', async ({ page, baseURL }) => {
  await login(page, ACCOUNTS.admin, { fresh: true });
  const value = (await cookie(page.context(), SESSION_COOKIE))!.value;
  await page.context().clearCookies();
  await page.context().addCookies([{ name: 'sid', value, url: baseURL! }]);

  await page.goto('/');
  await expect(page.locator('#email')).toHaveCount(0);
  expect(await seenAsAdmin(page)).toBe(true);
  expect((await cookie(page.context(), SESSION_COOKIE))?.value).toBe(value);
  expect(await cookie(page.context(), 'sid')).toBeUndefined();
});
