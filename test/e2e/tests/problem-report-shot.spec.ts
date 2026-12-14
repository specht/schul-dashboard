import { test, expect, login, ACCOUNTS } from './fixtures';

// »Problem melden«, »Bildschirmfoto anhängen«: the card »Einen Moment …«
// lies on top of the open dialog (reported: it appeared behind it and could
// not be read).
test('Problem melden: der Hinweis zum Bildschirmfoto liegt über dem Dialog', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'einmal reicht');
  await login(page, ACCOUNTS.schueler);
  await page.goto('/');
  await page.locator('.nav-report-item a, .nav-report-item button').first().click();
  const modal = page.locator('#problemReportModal');
  await expect(modal).toBeVisible();
  const z = await page.evaluate(() => {
    const card = document.getElementById('pr_taking')!;
    card.hidden = false;
    const r = card.querySelector('.pr-taking-card')!.getBoundingClientRect();
    const top = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
    const res = { on_top: !!top && card.contains(top) };
    card.hidden = true;
    return res;
  });
  expect(z.on_top).toBe(true);
});
