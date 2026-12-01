import { test, expect, login, ACCOUNTS } from './fixtures';

// Phones (new design): every dialog is a sheet. iPhones keep the page's
// height when the keyboard comes up and only the visible part shrinks
// (visualViewport): the sheet then fits the visible part and the field one
// types in stays in view (reported for »Problem melden«). Chromium here has
// no such keyboard: the visible part is set as an iPhone reports it.

test.afterEach(async ({ page }) => {
  await page.request.post('/api/set_ui_preview', { data: { mode: 'off' } }).catch(() => {});
});

test('Sheet am Handy: mit Tastatur bleibt das Eingabefeld sichtbar', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'nur am Handy');
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  await page.goto('/');
  await page.locator('#bu_pv_more').click();
  await page.locator('.pv-more-report').click();
  const modal = page.locator('#problemReportModal');
  await expect(modal).toBeVisible({ timeout: 20_000 });
  await expect(modal).toHaveClass(/pv-sheet/);
  await page.locator('#ti_problem_text').focus();
  // the keyboard up: the visible part 360 px high, 120 px down the page
  const seen = await page.evaluate(() => {
    const w = window as any;
    const fake = { height: 360, offsetTop: 120, width: window.innerWidth, addEventListener() {} };
    Object.defineProperty(window, 'visualViewport', { value: fake, configurable: true });
    w.pv_fit_sheet_to_keyboard();
    const m = document.getElementById('problemReportModal')!.getBoundingClientRect();
    const f = document.getElementById('ti_problem_text')!.getBoundingClientRect();
    return { top: m.top, height: m.height, field_top: f.top, field_bottom: f.bottom, cls: document.getElementById('problemReportModal')!.className };
  });
  expect(seen.cls).toContain('pv-keyboard');
  expect(seen.top).toBe(120);
  expect(seen.height).toBe(360);
  // the field in the visible part
  expect(seen.field_top).toBeGreaterThanOrEqual(120);
  expect(seen.field_bottom).toBeLessThanOrEqual(480);
  // the keyboard down again: the sheet as before
  const back = await page.evaluate(() => {
    const fake = { height: window.innerHeight, offsetTop: 0, width: window.innerWidth, addEventListener() {} };
    Object.defineProperty(window, 'visualViewport', { value: fake, configurable: true });
    (window as any).pv_fit_sheet_to_keyboard();
    const el = document.getElementById('problemReportModal')!;
    return { cls: el.className, top: el.style.top, height: el.style.height };
  });
  expect(back.cls).not.toContain('pv-keyboard');
  expect(back.top).toBe('');
  expect(back.height).toBe('');
});
