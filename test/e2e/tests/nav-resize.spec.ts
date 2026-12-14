import { test, expect, login, ACCOUNTS } from './fixtures';

// The navigation follows the width also after loading: a phone turned from
// landscape (sidebar) to portrait (tab bar and »Mehr«), or a window made
// narrow. Reported: in »Mehr« the footer line (© … Impressum) squeezed into a
// narrow tile, the menu in the sidebar's order.
test('Navigation: von breit nach schmal und zurück', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Breite wird im Test umgestellt');
  await page.setViewportSize({ width: 1280, height: 800 });
  await login(page, ACCOUNTS.schueler_oberstufe);
  await page.goto('/');
  const foot = page.locator('.pv-nav-foot');
  await expect(foot).toHaveCount(1);
  await expect(foot.locator('.pv-legal')).toHaveCount(1);
  await expect(foot.locator('#navbarDropdownProfile')).toHaveCount(1);

  // narrow: as if loaded on a phone
  await page.setViewportSize({ width: 412, height: 800 });
  await expect(foot).toHaveCount(0);
  await page.locator('#bu_pv_more').click();
  const legal = page.locator('.navbar-collapse > .navbar-nav > .pv-legal');
  await expect(legal).toHaveCount(1);
  await legal.scrollIntoViewIfNeeded();
  expect((await legal.boundingBox())!.width).toBeGreaterThan(300);
  // oneself before the tiles, as on a phone from the start
  const order = await page.evaluate(() => {
    const top = document.querySelector('.navbar-collapse > .navbar-nav')!;
    const profile = document.getElementById('navbarDropdownProfile')!.closest('.nav-item')!;
    return { inTop: top.contains(profile) };
  });
  expect(order.inTop).toBe(true);
  await page.keyboard.press('Escape');

  // wide again: the sidebar's footer is back
  await page.setViewportSize({ width: 1280, height: 800 });
  await expect(foot).toHaveCount(1);
  await expect(foot.locator('.pv-legal')).toHaveCount(1);
  await expect(foot.locator('#navbarDropdownProfile')).toHaveCount(1);
});
