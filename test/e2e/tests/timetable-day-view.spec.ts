import { test, expect, login, ACCOUNTS } from './fixtures';

// Larger screens: »Tag« / »Woche« above the timetable – the day as the
// agenda the phone shows (reported from a narrow window on a computer: the
// phone's »Heute« was missed). The choice is remembered in the browser.
// the week as a grid: five day columns of a usable width, lessons in them
async function expectWeekGrid(page: import('@playwright/test').Page) {
  const heads = page.locator('#calendar .fc-col-header-cell');
  await expect(heads).toHaveCount(5);
  for (const box of await heads.evaluateAll((els) => els.map((e) => e.getBoundingClientRect().width))) expect(box).toBeGreaterThan(80);
  await expect(page.locator('#calendar .fc-timegrid-event').first()).toBeVisible();
}

test('Stundenplan am Computer: Tag oder Woche, gemerkt', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'am Handy ist der Tag ohnehin da');
  await page.setViewportSize({ width: 980, height: 900 });
  await login(page, ACCOUNTS.schueler);
  await page.goto('/');
  const views = page.locator('#pv_week_head .pv-wh-views');
  const tag = views.getByRole('button', { name: 'Tag' });
  const woche = views.getByRole('button', { name: 'Woche' });
  await expect(woche).toHaveAttribute('aria-pressed', 'true');
  await tag.click();
  await expect(page.locator('#pv_agenda')).toBeVisible();
  await expect(tag).toHaveAttribute('aria-pressed', 'true');
  await expect(page.locator('#pv_week_head h2')).toHaveText(/^(Montag|Dienstag|Mittwoch|Donnerstag|Freitag|Samstag|Sonntag), \d+\. /);
  // remembered
  await page.reload();
  await expect(page.locator('#pv_agenda')).toBeVisible();
  await expect(page.locator('#pv_week_head .pv-wh-views').getByRole('button', { name: 'Tag' })).toHaveAttribute('aria-pressed', 'true');
  // back to the week: the grid laid out in full, the lessons in it (reported:
  // one squeezed column, no lessons – laid out while still hidden)
  await page.locator('#pv_week_head .pv-wh-views').getByRole('button', { name: 'Woche' }).click();
  await expect(page.locator('#pv_agenda')).toBeHidden();
  await expect(page.locator('#pv_week_head h2')).toHaveText(/\d+\.(–\d+\. | \S+ – \d+\. )/);
  await expectWeekGrid(page);
  await page.reload();
  await expect(page.locator('#pv_agenda')).toBeHidden();
});
