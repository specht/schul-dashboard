import { test, expect, login, dashboardDialog, ROLE_ACCOUNTS } from './fixtures';

// The website's refresh buttons (»Vorschau-Seite aktualisieren«, »Live-Seite
// aktualisieren«): the arrow turned forever when the request failed (an
// update took minutes, the proxy gave up after one). Now it stops in any
// case, and when the website doesn't answer, a dialog says so. In the test
// stack there is no website, so it never answers.

test('Website-News: Aktualisieren hört auf, sich zu drehen, auch wenn die Website nicht antwortet', async ({ page }) => {
  await login(page, ROLE_ACCOUNTS.technikteam);
  await page.goto('/manage_news');
  for (const live of [false, true]) {
    const button = page.locator(live ? '.bu-refresh-live' : '.bu-refresh-staging');
    const icon = button.locator('.ti');
    await button.click();
    if (live) await dashboardDialog(page).getByRole('button', { name: 'Website aktualisieren' }).click();
    await expect(dashboardDialog(page)).toContainText('Die Website hat nicht geantwortet');
    await expect(icon).not.toHaveClass(/ti-spin/);
    await expect(button).toBeEnabled();
    await dashboardDialog(page).getByRole('button').first().click();
    await expect(dashboardDialog(page)).toBeHidden();
  }
});
