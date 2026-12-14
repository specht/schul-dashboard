import { test, expect, login, ACCOUNTS } from './fixtures';
import type { BrowserContext, Page } from '@playwright/test';

// »Drucken« above the week (students, their own timetable): the timetable as
// a PDF in a new tab. Reported from Safari: nothing happened. If no new tab
// may open (pop-ups blocked), the PDF opens in the same tab. The PDF does
// not fail when the colour scheme's background picture is not made yet
// (none in the test stack: the image bot makes them).

async function printButton(page: Page) {
  await login(page, ACCOUNTS.schueler_oberstufe);
  await page.goto('/');
  const button = page.locator('.pv-wh-tools button[aria-label="Drucken"]');
  await expect(button).toBeVisible({ timeout: 20_000 });
  return button;
}

// the PDF as any tab of the browser gets it (headless Chromium downloads it)
function pdfResponse(context: BrowserContext) {
  return context.waitForEvent('response', (r) => r.url().includes('/api/get_single_timetable_pdf'));
}

test('Stundenplan drucken: PDF in einem neuen Tab', async ({ page, context }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Kopfzeile der Woche nur am Computer');
  const button = await printButton(page);
  const popup = context.waitForEvent('page');
  const response = pdfResponse(context);
  await button.click();
  await popup;
  const r = await response;
  expect(r.status()).toBe(200);
  expect(r.headers()['content-type']).toContain('application/pdf');
});

test('Stundenplan drucken: auch wenn der Kalender seine Knöpfe neu zeichnet', async ({ page, context }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Kopfzeile der Woche nur am Computer');
  const button = await printButton(page);
  // the hidden calendar button replaced (FullCalendar redraws its toolbar)
  await page.evaluate(() => {
    const old = document.querySelector('.fc-print-button')!;
    old.replaceWith(old.cloneNode(true));
  });
  const response = pdfResponse(context);
  await button.click();
  expect((await response).status()).toBe(200);
});

test('Stundenplan drucken: Pop-ups gesperrt, PDF im selben Tab', async ({ page, context }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Kopfzeile der Woche nur am Computer');
  const button = await printButton(page);
  await page.evaluate(() => { (window as any).open = () => null; });
  const response = pdfResponse(context);
  await button.click();
  const r = await response;
  expect(r.status()).toBe(200);
  expect(r.frame().page()).toBe(page);
});
