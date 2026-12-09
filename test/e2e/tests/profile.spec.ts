import { test, expect, login, ACCOUNTS } from './fixtures';

// Hell / Dunkel in the profile switches in place and stays for the next page
// (the font choice is the new design's pairs: design-preview.spec.ts)
test('Dunkelmodus lässt sich im Profil ein- und ausschalten', async ({ page }) => {
  await login(page, ACCOUNTS.schueler_oberstufe);
  const choose = async (mode: string) => {
    await page.goto('/profil');
    const saved = page.waitForResponse('**/api/set_dark_css');
    await page.locator(`.pv-mode-field button[data-mode="${mode}"]`).click();
    expect((await saved).status()).toBe(200);
    await page.goto('/');
  };
  try {
    await choose('dark');
    await expect(page.locator('body')).toHaveClass(/\bdark\b/);
    await choose('light');
    await expect(page.locator('body')).not.toHaveClass(/\bdark\b/);
  } finally {
    await page.request.post('/api/set_dark_css', { data: { mode: 'light' } });
  }
});

test('Farbschema lässt sich im Profil wählen', async ({ page }) => {
  await login(page, ACCOUNTS.schueler_oberstufe);
  await page.goto('/profil');
  const before = await page.evaluate(() => (window as any).color_scheme as string);

  // wait for the answer, not only the request – otherwise the next page may
  // load before the scheme is saved
  const response = page.waitForResponse('**/api/set_color_scheme');
  await page.locator('.swatches .swatch:not(.active)').first().click();
  const chosen = (await response).request().postDataJSON().scheme as string;
  expect(chosen).not.toBe(before);

  await page.goto('/');
  expect(await page.evaluate(() => (window as any).color_scheme as string)).toBe(chosen);
});
