import { test, expect, login, ACCOUNTS } from './fixtures';
import type { Page } from '@playwright/test';

// New design, phones: swiping the day strip goes a week ahead or back, the
// same weekday chosen; a tap on a day still chooses that day.

test.afterEach(async ({ page }) => {
  await page.request.post('/api/set_ui_preview', { data: { mode: 'off' } }).catch(() => {});
});

async function swipe(page: Page, selector: string, dx: number) {
  const box = (await page.locator(selector).boundingBox())!;
  const x = box.x + box.width / 2, y = box.y + box.height / 2;
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] });
  for (let i = 1; i <= 8; i++) {
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: x + (dx * i) / 8, y }] });
    await page.waitForTimeout(30);
  }
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
}

const activeDay = (page: Page) => page.locator('#pv_day_strip .pv-strip-active').getAttribute('aria-label');

test('Tagesleiste am Handy: wischen blättert wochenweise', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'nur am Handy');
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  await page.goto('/');
  await expect(page.locator('#pv_day_strip .pv-strip-day')).toHaveCount(5);
  // choose Wednesday by a tap, so the weekday is known
  await page.locator('#pv_day_strip .pv-strip-day').nth(2).click();
  const before = (await activeDay(page))!;
  const shown = () => page.evaluate(() => (window as any).calendar.getDate().getTime());
  const t0 = await shown();
  const name = (label: string) => label.slice(0, 2);
  // to the left: the next week, still Wednesday
  await swipe(page, '#pv_day_strip', -220);
  await expect.poll(async () => (await activeDay(page)) !== before).toBe(true);
  const next = (await activeDay(page))!;
  expect(name(next)).toBe('Mi');
  expect(Math.round((await shown() - t0) / 86400000)).toBe(7);
  await expect(page.locator('#pv_band h1, #pv_day_band h1')).toContainText('Mittwoch');
  // to the right: back again
  await swipe(page, '#pv_day_strip', 220);
  await expect.poll(() => activeDay(page)).toBe(before);
  // a short move is no swipe, and a tap chooses a day
  await swipe(page, '#pv_day_strip', -30);
  await expect.poll(() => activeDay(page)).toBe(before);
  await page.locator('#pv_day_strip .pv-strip-day').nth(4).click();
  await expect.poll(async () => name((await activeDay(page))!)).toBe('Fr');
});
