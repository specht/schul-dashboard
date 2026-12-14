import { test, expect, login, ACCOUNTS } from './fixtures';

// Date and time fields in German writing on every page, whatever the
// browser's language (preview/datum-zeit.js). Reported from a Firefox set to
// English: the time field had AM/PM and »0800« was saved as 8 PM.
test.use({ locale: 'en-US' });

test('Datum und Uhrzeit: deutsche Schreibweise, auch im englischen Browser', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto('/events');
  await page.locator('.bu-new-event').first().click();
  await expect(page.locator('#composeModal')).toBeVisible();
  const start = page.locator('#ti_start_time');
  const date = page.locator('#ti_date');
  // text fields showing German writing, the page's values unchanged
  await expect(start).toHaveAttribute('type', 'text');
  const shown = (sel: string) => page.locator(sel).evaluate((el: HTMLInputElement) =>
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value')!.get!.call(el));
  expect(await shown('#ti_start_time')).toMatch(/^\d\d:\d\d$/);
  expect(await shown('#ti_date')).toMatch(/^\d\d\.\d\d\.\d{4}$/);

  // »0800« is eight in the morning, »2000« eight in the evening
  await start.fill('');
  await start.pressSequentially('0800');
  await start.blur();
  expect(await shown('#ti_start_time')).toBe('08:00');
  expect(await page.evaluate(() => (window as any).$('#ti_start_time').val())).toBe('08:00');
  await page.locator('#ti_end_time').fill('2000');
  await page.locator('#ti_end_time').blur();
  expect(await shown('#ti_end_time')).toBe('20:00');

  // a date as one writes it in German
  await date.fill('');
  await date.pressSequentially('17.12.2026');
  await date.blur();
  expect(await page.evaluate(() => (window as any).$('#ti_date').val())).toBe('2026-12-17');
  expect(await shown('#ti_date')).toBe('17.12.2026');
  // the page sets a value: shown in German
  await page.evaluate(() => (window as any).$('#ti_date').val('2027-01-05'));
  expect(await shown('#ti_date')).toBe('05.01.2027');

  // nonsense: marked, and no value for the page
  await start.fill('25:99');
  await start.blur();
  await expect(start).toHaveClass(/is-invalid/);
  expect(await page.evaluate(() => (window as any).$('#ti_start_time').val())).toBe('');
  await page.locator('#bu_discard_event').click();
});

test('Datum und Uhrzeit: was man so tippt', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Regeln, einmal reicht');
  await login(page, ACCOUNTS.admin);
  await page.goto('/events');
  const r = await page.evaluate(() => {
    const d = (window as any).pv_datum;
    const t = ['8', '800', '0800', '8:00', '8.00', '20:00', '2000', '20 15', '8:00 PM', '12:30 AM', '08:00:00', '24:00', '8:5', 'abc', ''];
    const dates = ['17.12.2026', '17.12.26', '1.2.2027', '17122026', '2026-12-17', '31.02.2026', '17.13.2026', ''];
    return { t: t.map((x) => d.parse_time(x)), d: dates.map((x) => d.parse_date(x)) };
  });
  expect(r.t).toEqual(['08:00', '08:00', '08:00', '08:00', '08:00', '20:00', '20:00', '20:15', '20:00', '00:30', '08:00', null, null, null, '']);
  expect(r.d).toEqual(['2026-12-17', '2026-12-17', '2027-02-01', '2026-12-17', '2026-12-17', null, null, '']);
});
