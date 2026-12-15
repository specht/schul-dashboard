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

// A long update (all pages) goes on at the website after the dashboard has
// answered: the arrow keeps turning while the page asks, then the check
// mark (reported: »didn't work« although the update had worked). The
// website isn't there in the test stack: its answers are played here.
test('Website-News: ein langes Update dreht weiter, bis es fertig ist', async ({ page }) => {
  await login(page, ROLE_ACCOUNTS.technikteam);
  await page.goto('/manage_news');
  let asked = 0;
  await page.route('**/api/refresh_news_on_website', route =>
    route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify({ website_job: '1797357678-1' }) }));
  await page.route('**/api/website_refresh_state', route => {
    asked += 1;
    expect(route.request().postDataJSON()).toEqual({ job: '1797357678-1' });
    route.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify(asked < 2 ? { website_job: '1797357678-1' } : { website_ok: true }) });
  });
  const button = page.locator('.bu-refresh-staging');
  const icon = button.locator('.ti');
  await button.click();
  await expect(icon).toHaveClass(/ti-spin/);
  await expect(button).toBeDisabled();
  await expect.poll(() => asked, { timeout: 10000 }).toBe(2);
  await expect(icon).toHaveClass(/ti-check/);
  await expect(icon).not.toHaveClass(/ti-spin/);
  await expect(button).toBeEnabled();
  await expect(dashboardDialog(page)).toBeHidden();
});
