import { test, expect, login, ACCOUNTS } from './fixtures';
import type { Page } from '@playwright/test';

// The search in the navigation bar: teachers find students (with their
// class), teachers, classes, courses and the pages of their own menu.
// Example data: Max, Elli and Mallory Mustermann are in 5a (class teacher
// Clarke, Cl), Alice in 11; Torstenson (Ts) teaches but leads no class.

// The search button: in the sidebar on larger screens; phones have no top
// bar, the search sits at the top of »Mehr«.
async function openSearch(page: Page) {
  if (await page.locator('#bu_quick_search').isVisible()) await page.locator('#bu_quick_search').click();
  else {
    await page.locator('#bu_pv_more').click();
    await page.locator('.pv-more-search').click();
  }
  await expect(page.locator('#ti_quick_search')).toBeVisible();
}

test('Lehrkraft findet eine Schülerin, ihre Seite und ihre Zeile in der Klassenliste', async ({ page }) => {
  await login(page, ACCOUNTS.teacher);
  await openSearch(page);
  const input = page.locator('#ti_quick_search');
  await expect(input).toBeFocused();
  await input.fill('mallo');
  const result = page.locator('.quick-search-row', { hasText: 'Mallory Mustermann' });
  await expect(result).toContainText('Klasse 5a');
  // nobody else matches
  await expect(page.locator('.quick-search-row')).toHaveCount(1);
  // the name leads to the student's page, »Klassenliste« to her row
  await expect(result.locator('.quick-search-main')).toHaveAttribute('href', /^\/schueler\//);
  await result.locator('.quick-search-action', { hasText: 'Klassenliste' }).click();
  await page.waitForURL(/\/directory\/5a#quick=/);
  const row = page.locator('tr.pv-dir-row.quick-search-highlight');
  await expect(row).toHaveCount(1);
  await expect(row).toContainText('Mallory');
  await expect(row).toBeInViewport();
});

test('Suche mit der Tastatur: Klassen, Kürzel und Namensanfänge', async ({ page, isMobile }) => {
  test.skip(isMobile, 'keyboard shortcut');
  await login(page, ACCOUNTS.teacher);
  await page.keyboard.press('/');
  const input = page.locator('#ti_quick_search');
  await expect(input).toBeFocused();
  const rows = page.locator('.quick-search-row');
  // the panel tells about the key
  await expect(page.locator('.quick-search-tip kbd')).toHaveText(['/', 'Strg', 'K']);
  await expect(page.locator('.quick-search-keys kbd', { hasText: '/' })).toBeVisible();

  // a class comes before its students
  await input.fill('5a');
  await expect(rows.first()).toContainText('Klasse 5a');
  await expect(rows.first()).toContainText('Klassenleitung Cl');

  // an exact Kürzel comes first; teachers link to their timetable
  await input.fill('cl');
  await expect(rows.first()).toContainText('Clarke');
  await expect(rows.first().locator('.quick-search-main')).toHaveAttribute('href', /^\/timetable\//);

  // the beginnings of several words, case and umlauts don't matter
  await input.fill('MUS ALÍ');
  await expect(rows).toHaveCount(1);
  await expect(rows.first()).toContainText('Alice Mustermann');
  await expect(rows.first()).toContainText('Klasse 11');

  // arrow keys choose, Enter opens, Escape closes
  await input.fill('muster');
  await expect(rows.first()).toHaveClass(/active/);
  await input.press('ArrowDown');
  await expect(rows.nth(1)).toHaveClass(/active/);
  await input.press('Escape');
  await expect(page.locator('#quick_search_panel')).toBeHidden();
  await page.keyboard.press('/');
  await input.fill('alice');
  await input.press('Enter');
  await page.waitForURL(/\/schueler\//);
  await expect(page.locator('.sp-head h2')).toHaveText('Alice Mustermann');

});

test('Die Suche findet auch die Seiten aus dem eigenen Menü', async ({ page, newUserPage }) => {
  await login(page, ACCOUNTS.admin);
  await openSearch(page);
  await page.locator('#ti_quick_search').fill('live anm');
  const result = page.locator('.quick-search-row', { hasText: 'Live-Anmeldungen' });
  await expect(result).toContainText('Administration');
  await result.locator('.quick-search-main').click();
  await page.waitForURL(/\/show_all_login_codes/);

  // a teacher without the admin menu doesn't get the admin pages
  const teacher = await newUserPage();
  await login(teacher, ACCOUNTS.teacher);
  await openSearch(teacher);
  await teacher.locator('#ti_quick_search').fill('live anm');
  await expect(teacher.locator('.quick-search-empty')).toBeVisible();
  await expect(teacher.locator('.quick-search-row')).toHaveCount(0);
});

// Pages beyond the menu (library, profile sections, the admin page's own
// pages) and keywords: "Bücher" finds the library, "Klausur" the exams.
// Ctrl+K opens the search like "/", also from a text field.
test('Die Suche findet Seiten auch über Stichworte, Strg+K öffnet sie', async ({ page, newUserPage }) => {
  await login(page, ACCOUNTS.teacher);
  const input = page.locator('#ti_quick_search');
  const rows = page.locator('.quick-search-row');
  await page.keyboard.press('Control+k');
  await expect(input).toBeFocused();
  await input.fill('bücher');
  await expect(rows.filter({ hasText: 'Bibliothek' }).first()).toBeVisible();
  await expect(rows.filter({ hasText: 'Katalog' })).toContainText('Bibliothek');
  await input.fill('klausur');
  await expect(rows.filter({ hasText: 'Klassenarbeiten' })).toHaveCount(1);
  await input.fill('zwei-faktor');
  const twofa = rows.filter({ hasText: 'Anmeldung und Zwei-Faktor' });
  await expect(twofa).toContainText('Profil');
  await input.press('Enter');
  await page.waitForURL(/\/profil#anmeldung$/);
  // external services open in a new tab
  await page.keyboard.press('Control+k');
  await input.fill('nextcloud');
  await expect(rows.filter({ hasText: 'Nextcloud' }).first().locator('.quick-search-main[target="_blank"]')).toHaveCount(1);
  await input.press('Escape');
  // the admin page's own pages: for admins only
  await input.evaluate(() => null);
  const admin = await newUserPage();
  await login(admin, ACCOUNTS.admin);
  await admin.keyboard.press('Control+k');
  await admin.locator('#ti_quick_search').fill('dienste');
  await expect(admin.locator('.quick-search-row', { hasText: 'Dienste' })).toContainText('Administration');
  await page.keyboard.press('Control+k');
  await input.fill('dienste');
  await expect(rows.filter({ hasText: 'Administration' })).toHaveCount(0);
});

test('Schüler:innen haben keine Personensuche', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  await expect(page.locator('#navbarDropdownProfile')).toBeAttached();
  await expect(page.locator('#bu_quick_search')).toHaveCount(0);
  // nor in »Mehr« on phones
  await expect(page.locator('.pv-more-search')).toHaveCount(0);
  expect((await page.request.get('/api/quick_search_index')).status()).not.toBe(200);
});

// With a wide font (Riffic, one of the fonts users can choose) the old top
// bar wrapped on phones. Riffic isn't in the repository (commercial), so
// longer school names stand in for the wider text. Phones have no top bar
// any more: the tab bar is the navigation, the search sits at the top of
// »Mehr«; nothing of it may wrap or leave the screen.
test('Auf dem Handy bleibt die Tab-Leiste in einer Zeile, die Suche in »Mehr«', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'phones');
  await login(page, ACCOUNTS.teacher);
  const brand = page.locator('.brand-brand');
  const tabs = page.locator('.pv-tabbar .pv-tab');
  for (const [width, name] of [[412, 'Beispielschule'], [412, 'Gymnasium am Stadtpark'], [320, 'Sehr lange Beispielschule am Stadtpark']] as const) {
    await page.setViewportSize({ width, height: 800 });
    await brand.evaluate((el, n) => { el.innerHTML = '&nbsp;&nbsp;' + n; window.dispatchEvent(new Event('resize')); }, name);
    // no top bar: neither the school's name nor a search icon up there
    await expect(brand).toBeHidden();
    await expect(page.locator('.nav-quick-search-nav .nav-quick-search')).toBeHidden();
    // all tabs, »Mehr« included, side by side and on screen
    await expect(tabs).toHaveCount(5);
    const boxes = await tabs.evaluateAll((els) => els.map((el) => { const r = el.getBoundingClientRect(); return { x: r.x, y: r.y, w: r.width, h: r.height }; }));
    for (const b of boxes) {
      expect(b.x, name).toBeGreaterThanOrEqual(0);
      expect(b.x + b.w, name).toBeLessThanOrEqual(width + 0.5);
      expect(Math.abs(b.y - boxes[0].y), name).toBeLessThan(boxes[0].h / 2);
    }
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true);
    // the search is still one tap away
    await openSearch(page);
    await page.locator('#ti_quick_search').press('Escape');
    await expect(page.locator('#quick_search_panel')).toBeHidden();
  }
});

// Larger screens: the search in the sidebar with its label; on tablets the
// sidebar is an icon rail, the search an icon with a tooltip.
test('Die Suche in der Seitenleiste: mit Beschriftung, als Symbol auf Tablets', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'mobile', 'sidebar');
  await login(page, ACCOUNTS.teacher);
  const search = page.locator('#bu_quick_search');
  const label = page.locator('.nav-quick-search-label');
  await page.setViewportSize({ width: 820, height: 1180 });
  await page.evaluate(() => window.dispatchEvent(new Event('resize')));
  await expect(search).toBeVisible();
  await expect(label).toBeHidden();
  await expect(search).toHaveAttribute('title', /.+/);
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.evaluate(() => window.dispatchEvent(new Event('resize')));
  await expect(label).toBeVisible();
  // inside the sidebar, which doesn't scroll sideways
  const nav = (await page.locator('nav.navbar').boundingBox())!;
  const s = (await search.boundingBox())!;
  expect(s.x).toBeGreaterThanOrEqual(nav.x);
  expect(s.x + s.width).toBeLessThanOrEqual(nav.x + nav.width + 0.5);
  await openSearch(page);
  await expect(page.locator('#ti_quick_search')).toBeFocused();
});

// Rooms: the number alone finds the room, first, and opens its timetable.
test('Die Suche findet Räume über ihre Nummer', async ({ page }) => {
  await login(page, ACCOUNTS.teacher);
  await openSearch(page);
  await page.locator('#ti_quick_search').fill('108');
  const first = page.locator('.quick-search-row').first();
  await expect(first).toContainText('Raum 108');
  await expect(first).toContainText('Raumplan');
  await page.locator('#ti_quick_search').press('Enter');
  await page.waitForURL(/\/timetable\/[0-9a-z]+$/);
});
