import { test, expect, login, typeEmail, totp, hostCookie, hostCookieFor, ACCOUNTS } from './fixtures';
import type { Page } from '@playwright/test';

// The login pages in the new design. Logged out there is no account to ask
// for light or dark, so the browser keeps a cosmetic cookie ("light" or
// "dark", nothing else) that follows the account while someone is logged in
// (include/design_preview.rb, UI_PREVIEW_COOKIE).

const lookCookie = async (page: Page) =>
  (await page.context().cookies()).find((c) => c.name === hostCookie('ui_preview'));

test('Neues Design: die Anmeldeseiten, hell oder dunkel wie zuletzt', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto('/');
  // the cookie follows the account
  const cookie = await lookCookie(page);
  expect(['light', 'dark']).toContain(cookie?.value);
  expect(cookie?.httpOnly).toBe(true);
  expect(cookie?.sameSite).toBe('Lax');
  // long-lived, like the session
  expect(cookie!.expires * 1000 - Date.now()).toBeGreaterThan(300 * 24 * 3600 * 1000);
  // logged out: the login page in the new design, without navigation
  await page.request.post('/api/logout');
  await page.goto('/');
  await expect(page.locator('body')).toHaveClass(/ui-preview/);
  await expect(page.locator('body')).toHaveClass(/pv-public/);
  await expect(page.locator('#design_tokens')).toHaveCount(1);
  await expect(page.locator('.navbar')).toBeHidden();
  await expect(page.locator('.pv-login-brand')).toBeVisible();
  // Impressum stays reachable
  await expect(page.locator('.foot a[href="/impressum"]')).toBeVisible();
  // the explanation of code apps, too
  await page.goto('/otp');
  await expect(page.locator('body')).toHaveClass(/pv-public/);

  // one clear main action, calm until there is an address
  await page.goto('/');
  await expect(page.locator('#submit')).toBeDisabled();
  await typeEmail(page, ACCOUNTS.admin);
  await expect(page.locator('#submit')).toBeEnabled();
  const field = await page.locator('#email').boundingBox();
  const button = await page.locator('#submit').boundingBox();
  expect(button!.y).toBeGreaterThan(field!.y + field!.height - 1);
  expect(button!.height).toBeGreaterThanOrEqual(44);

  // the code page: one field with the numeric keyboard
  await page.locator('#submit').click();
  await page.waitForURL(/\/c\//);
  await expect(page.locator('body')).toHaveClass(/pv-public/);
  const code = page.locator('#code');
  await expect(code).toHaveAttribute('type', 'text');
  await expect(code).toHaveAttribute('inputmode', 'numeric');
  await expect(code).toHaveAttribute('autocomplete', 'one-time-code');

  // logging in through these pages works as always
  await code.fill(totp());
  await page.locator('#submit').click();
  await page.waitForURL((url) => !url.pathname.startsWith('/c/'));
  await expect(page.locator('body')).toHaveClass(/ui-preview/);
  await expect(page.locator('body')).not.toHaveClass(/pv-public/);
});

test('Neues Design: das Cookie ist nur ein Aussehen', async ({ page, baseURL }) => {
  // without it: the login page light
  await page.goto('/');
  await expect(page.locator('body')).toHaveClass(/ui-preview/);
  await expect(page.locator('body')).not.toHaveClass(/\bdark\b/);

  // only "light" or "dark" count
  const look = (value: string) => hostCookieFor(baseURL!, 'ui_preview', value);
  await page.context().addCookies([look('<b>')]);
  await page.goto('/');
  await expect(page.locator('body')).not.toHaveClass(/\bdark\b/);

  // set by hand: the login pages look dark – nothing more
  await page.context().addCookies([look('dark')]);
  await page.goto('/');
  await expect(page.locator('body')).toHaveClass(/\bdark\b/);
  expect((await page.request.post('/api/set_subject_colour', { data: { subject: 'en', colour: '#5f3577' } })).status()).not.toBe(200);

  // logging in: the look follows the account again
  await login(page, ACCOUNTS.schueler);
  await expect(page.locator('body')).not.toHaveClass(/pv-public/);
  expect(['light', 'dark']).toContain((await lookCookie(page))?.value);
});
