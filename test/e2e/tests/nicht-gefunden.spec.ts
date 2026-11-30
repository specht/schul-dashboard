import { test, expect, login, ACCOUNTS } from './fixtures';

// An address that doesn't exist: a page that says so (status 404), with the
// way back – and, logged in, the navigation and »Problem melden«.
test('Adresse gibt es nicht: Seite mit Weg zurück, ohne und mit Anmeldung', async ({ page }) => {
  const response = await page.goto('/gibt-es-nicht');
  expect(response!.status()).toBe(404);
  const box = page.locator('[data-testid="nicht-gefunden"]');
  await expect(box.locator('h2')).toHaveText('Diese Seite gibt es nicht');
  await expect(box.locator('.nf-path')).toHaveText('/gibt-es-nicht');
  await expect(page.locator('#bu_nf_report')).toHaveCount(0);
  await expect(page.locator('#bu_nf_home')).toHaveAttribute('href', '/');

  await login(page, ACCOUNTS.schueler);
  // the address as text, never as markup
  const again = await page.goto('/gibt-es-nicht%3Cb%3Ex%3C%2Fb%3E');
  expect(again!.status()).toBe(404);
  await expect(box.locator('.nf-path b')).toHaveCount(0);
  await page.locator('#bu_nf_report').click();
  await expect(page.locator('#problemReportModal')).toBeVisible();
  await expect(page.locator('#problemReportModal')).toContainText('Die Antwort kommt per E-Mail');
});
