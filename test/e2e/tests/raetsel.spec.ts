import { test, expect, login, ACCOUNTS } from './fixtures';

// The puzzles »Dashboard Hackers« (/h4ck) and »Dashboard Code Crackers«
// (/cyph3r) keep their own look: no sidebar, tab bar or surface, always
// dark on the page's own ground, whatever the account has chosen
// (design_preview.rb, STANDALONE_PAGES; preview/standalone.css).

async function layout(page: any) {
  return page.evaluate(() => {
    const body = document.body;
    const visible = (sel: string) => {
      const el = document.querySelector(sel) as HTMLElement | null;
      return !!el && el.offsetParent !== null && getComputedStyle(el).display !== 'none';
    };
    const container = document.querySelector('#main_container > .container') as HTMLElement;
    const h1 = document.querySelector('#main_container h1') as HTMLElement;
    return {
      dark: body.classList.contains('dark'),
      standalone: body.classList.contains('pv-standalone'),
      navbar: visible('.navbar'),
      tabbar: visible('.pv-tabbar'),
      foot: visible('.foot'),
      ground: getComputedStyle(body).backgroundColor,
      backdrop: getComputedStyle(body).backgroundImage,
      surface: getComputedStyle(container).backgroundColor,
      heading: getComputedStyle(h1).fontFamily,
      wide: document.documentElement.scrollWidth > document.documentElement.clientWidth + 1,
    };
  });
}

for (const [path, ground, title] of [
  ['/h4ck', 'rgb(0, 8, 0)', 'Dashboard Hackers'],
  ['/cyph3r', 'rgb(2, 19, 21)', 'Dashboard Code Crackers'],
] as const) {
  test(`${title} (${path}): eigene Gestaltung ohne Rahmen, auch bei hellem Design`, async ({ page }) => {
    await login(page, ACCOUNTS.schueler);
    expect((await page.request.post('/api/set_dark_css', { data: { mode: 'light' } })).status()).toBe(200);
    try {
      await page.goto(path);
      await expect(page.locator('#main_container h1')).toBeVisible();
      // (the ground fades in for 0.3 s)
      await expect.poll(() => layout(page)).toEqual({
        dark: true, standalone: true, navbar: false, tabbar: false, foot: false,
        ground, backdrop: 'none', surface: 'rgba(0, 0, 0, 0)', heading: expect.stringContaining('PT Mono'), wide: false,
      });
      // the way back is part of the page
      await expect(page.getByRole('link', { name: 'klicke hier' })).toHaveAttribute('href', '/');
    } finally {
      await page.request.post('/api/set_dark_css', { data: { mode: 'light' } });
    }
  });
}

test('Dashboard Hackers: das erste Level lässt sich lösen, das Passwort bleibt versteckt', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  expect((await page.request.post('/api/hack_reset', { data: {} })).status()).toBe(200);
  try {
    await page.goto('/h4ck');
    // the password: text in the colour of the ground
    const hidden = page.locator('#main_container p', { hasText: 'Das Passwort lautet' });
    // (the ground fades in, styles.css: transition on body)
    const colour = await hidden.evaluate((p: HTMLElement) => getComputedStyle(p).color);
    await expect(page.locator('body')).toHaveCSS('background-color', colour);
    const password = ((await hidden.textContent()) as string).match(/»(.+)«/)![1];
    const input = page.locator('#ti_hack');
    await expect(input).toBeVisible();
    expect(await input.evaluate((el: HTMLElement) => getComputedStyle(el).borderTopWidth)).toBe('3px');
    await input.fill(password);
    await input.press('Enter');
    await page.waitForURL(/\/h4ck$/);
    await expect(page.locator('#main_container h1')).toContainText('2', { timeout: 10000 });
  } finally {
    await page.request.post('/api/hack_reset', { data: {} });
  }
});
