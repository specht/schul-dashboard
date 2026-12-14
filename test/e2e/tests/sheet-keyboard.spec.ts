import { test, expect, login, ACCOUNTS } from './fixtures';

// Phones (new design): every dialog is a sheet. iPhones keep the page's
// height when the keyboard comes up and only the visible part shrinks
// (visualViewport): the sheet then fits the visible part and the field one
// types in stays in view (reported for »Problem melden«). Chromium here has
// no such keyboard: the visible part is set as an iPhone reports it.


test('Sheet am Handy: mit Tastatur bleibt das Eingabefeld sichtbar', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'nur am Handy');
  await login(page, ACCOUNTS.admin);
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

// Reported from an iPhone after the fix above: the sheet was fitted before
// the phone had moved the page for the keyboard and stayed where it was (its
// lower half at the top of the screen, the text field out of sight). The
// sheet follows a later move (a page scroll, or just time passing), and a
// sheet taller than the visible part scrolls inside so the field is in view.
test('Sheet am Handy: folgt der Tastatur auch, wenn das iPhone die Seite später verschiebt', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'nur am Handy');
  await login(page, ACCOUNTS.admin);
  await page.goto('/');
  await page.locator('#bu_pv_more').click();
  await page.locator('.pv-more-report').click();
  const modal = page.locator('#problemReportModal');
  await expect(modal).toBeVisible({ timeout: 20_000 });
  // keyboard up, the page not moved yet: fitted at the top
  await page.evaluate(() => {
    const fake = { height: 300, offsetTop: 0, width: window.innerWidth, addEventListener() {} };
    Object.defineProperty(window, 'visualViewport', { value: fake, configurable: true });
  });
  await page.locator('#ti_problem_text').focus();
  await expect.poll(() => page.evaluate(() => document.getElementById('problemReportModal')!.style.top)).toBe('0px');
  // then the phone moves the page (no visualViewport event comes through)
  await page.evaluate(() => {
    (window.visualViewport as any).offsetTop = 250;
    window.dispatchEvent(new Event('scroll'));
  });
  await expect.poll(() => page.evaluate(() => document.getElementById('problemReportModal')!.style.top)).toBe('250px');
  // the visible part is 300 px high: the field and »Senden« both in it
  // (measured once the sheet has slid in: a running animation shifts it)
  await page.evaluate(() => Promise.all(document.getAnimations().map((a) => a.finished.catch(() => null))));
  const seen = await page.evaluate(() => {
    const r = (id: string) => document.getElementById(id)!.getBoundingClientRect();
    return { field: r('ti_problem_text'), send: r('bu_send_problem'), modal: r('problemReportModal') };
  });
  expect(seen.modal.top).toBe(250);
  expect(seen.modal.height).toBe(300);
  expect(seen.field.top).toBeGreaterThanOrEqual(250);
  expect(seen.field.bottom).toBeLessThanOrEqual(550);
  expect(seen.send.bottom).toBeLessThanOrEqual(550);
  // the inside scrolls: what is below the field can still be reached
  const body = await page.evaluate(() => {
    const b = document.querySelector('#problemReportModal .modal-body') as HTMLElement;
    return { scrollable: b.scrollHeight > b.clientHeight, overflow: getComputedStyle(b).overflowY };
  });
  expect(body.overflow).toBe('auto');
});
