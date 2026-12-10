import { test, expect, login, ACCOUNTS, dashboardDialog, listAction } from './fixtures';

// Neues Design (Vorschau): the news administration as a list with actions
// (manage_news.html, pv_list in preview.js). This year's entries first,
// earlier years folded and loaded when opened (/api/get_news with a year).
// Earlier years come from test/e2e/seed.cypher (2019: three, 2018: one).

async function newsEntry(page: import('@playwright/test').Page, title: string) {
  const year = new Date().getFullYear();
  const r = await page.request.post('/api/get_news', { data: { year } });
  expect(r.status()).toBe(200);
  return ((await r.json()).news as any[]).find((n) => n.title === title);
}

test('Neues Design: News nach Jahren, ältere nachgeladen, Aktionen im Menü', async ({ page }, testInfo) => {
  const title = `Sportfest ${testInfo.project.name} ${Date.now().toString(36)}`;
  await login(page, ACCOUNTS.admin);
  expect((await page.request.post('/api/store_news_entry', { data: { title, content: 'Am Freitag.' } })).status()).toBe(200);
  const entry = await newsEntry(page, title);
  expect(entry).toBeTruthy();
  try {
    const first = page.waitForResponse((r) => r.url().endsWith('/api/get_news'));
    await page.goto('/manage_news');
    expect((await first).request().postDataJSON()).toEqual({ year: new Date().getFullYear() });
    await expect(page.locator('#news_here').locator('xpath=ancestor::table/..')).toBeHidden();
    const current = page.locator(`.pv-news-year[data-year="${new Date().getFullYear()}"]`);
    await expect(current.locator('.pv-lgroup-toggle')).toHaveAttribute('aria-expanded', 'true');
    const row = current.locator('.pv-news-entry', { hasText: title });
    await expect(row).toBeVisible();
    await expect(row.locator('.pv-lrow-facts')).toContainText('nicht veröffentlicht');

    // earlier years: folded, loaded when opened
    const y2019 = page.locator('.pv-news-year[data-year="2019"]');
    await expect(y2019.locator('.pv-lgroup-toggle')).toContainText('3 Beiträge');
    await expect(y2019.locator('.pv-lgroup-toggle')).toHaveAttribute('aria-expanded', 'false');
    await expect(page.locator('.pv-news-year[data-year="2018"] .pv-lgroup-toggle')).toContainText('1 Beitrag');
    const loaded = page.waitForResponse((r) => r.url().endsWith('/api/get_news'));
    await y2019.locator('.pv-lgroup-toggle').click();
    expect((await loaded).request().postDataJSON()).toEqual({ year: 2019 });
    await expect(y2019.locator('.pv-news-entry')).toHaveCount(3);
    await expect(y2019.locator('.pv-news-entry').first()).toContainText('Archiv-Beitrag 2019 Nr. 3');

    // publishing: in the row on larger screens, in the sheet on phones
    const published = page.waitForResponse('**/api/set_news_published');
    await listAction(page, row, 'Veröffentlichen');
    expect((await published).status()).toBe(200);
    await expect(row.locator('.pv-lrow-facts')).toContainText(/, veröffentlicht/);
    // the opened year stays open when the list is drawn again
    await expect(y2019.locator('.pv-news-entry')).toHaveCount(3);

    // pinning lives in the menu
    await listAction(page, row, 'Anheften');
    await expect(row.locator('.pv-lrow-facts')).toContainText('angeheftet');

    // deleting: in the menu, confirmed in red
    await listAction(page, row, 'Löschen');
    const dialog = dashboardDialog(page);
    await expect(dialog).toBeVisible();
    await expect(dialog).toContainText(title);
    await expect(dialog.getByRole('button', { name: 'Löschen' })).toHaveClass(/btn-danger/);
    const deleted = page.waitForResponse('**/api/delete_news_entry');
    await dialog.getByRole('button', { name: 'Löschen' }).click();
    expect((await deleted).status()).toBe(200);
    await expect(page.locator('.pv-news-entry', { hasText: title })).toHaveCount(0);
    expect(await newsEntry(page, title)).toBeUndefined();
  } finally {
    if (await newsEntry(page, title))
      await page.request.post('/api/delete_news_entry', { data: { timestamp: entry.timestamp } });
  }
});

// Published entries: their address on the website, beitrag-<timestamp in
// base 36> below SCHOOL_WEBSITE_URL (test stack: src/ruby/test/credentials.rb).
test('Neues Design: Link eines veröffentlichten Beitrags kopieren und öffnen', async ({ page }, testInfo) => {
  const title = `Link ${testInfo.project.name} ${Date.now().toString(36)}`;
  await login(page, ACCOUNTS.admin);
  expect((await page.request.post('/api/store_news_entry', { data: { title, content: 'Am Freitag.' } })).status()).toBe(200);
  const entry = await newsEntry(page, title);
  const url = `https://website.test.invalid/beitrag-${entry.timestamp.toString(36)}`;
  try {
    await page.goto('/manage_news');
    // copying and opening are caught, nothing leaves the browser
    await page.evaluate(() => {
      (window as any).__copied = [];
      (window as any).__opened = [];
      navigator.clipboard.writeText = async (t: string) => { (window as any).__copied.push(t); };
      window.open = ((u: string) => { (window as any).__opened.push(u); return null; }) as any;
    });
    const row = page.locator('.pv-news-entry', { hasText: title });
    await expect(row).toBeVisible();

    // not published: no link yet
    await row.locator('.pv-lmore').click();
    await expect(page.locator('.pv-amenu').getByRole('menuitem', { name: 'Löschen' })).toBeVisible();
    await expect(page.locator('.pv-amenu').getByRole('menuitem', { name: 'Link kopieren' })).toHaveCount(0);
    await page.keyboard.press('Escape');
    await expect(page.locator('.pv-amenu')).toHaveCount(0);
    let loaded = page.waitForResponse('**/api/get_news_entry');
    await listAction(page, row, 'Bearbeiten');
    await loaded;
    await expect(page.locator('.pv-nb-link')).toHaveText(`Nach dem Veröffentlichen unter ${url}`);
    await page.locator('#editModal').evaluate((m) => (window as any).$(m).modal('hide'));
    await expect(page.locator('#editModal')).toBeHidden();

    // published: copy (the check takes the place of »•••«) and open
    await listAction(page, row, 'Veröffentlichen');
    await expect(row.locator('.pv-lrow-facts')).toContainText(/, veröffentlicht/);
    await listAction(page, row, 'Link kopieren');
    await expect.poll(() => page.evaluate(() => (window as any).__copied)).toEqual([url]);
    await expect(row.locator('.pv-lmore')).toHaveClass(/pv-copied/);
    await listAction(page, row, 'Beitrag öffnen');
    await expect.poll(() => page.evaluate(() => (window as any).__opened)).toEqual([url]);
    loaded = page.waitForResponse('**/api/get_news_entry');
    await listAction(page, row, 'Bearbeiten');
    await loaded;
    await expect(page.locator('.pv-nb-link .pv-copy')).toContainText(url);
  } finally {
    await page.request.post('/api/delete_news_entry', { data: { timestamp: entry.timestamp } });
  }
});

// Besides pinning, entries move up or down: on the website (»Aktuelles« and
// »Wichtige Meldungen« in the feed's order) and in this list, within a year;
// the date and the address stay (website.rb, /api/move_news_entry).
test('News: nach oben und unten verschieben, auch auf der Website', async ({ page, browser }, testInfo) => {
  const stamp = `${testInfo.project.name} ${Date.now().toString(36)}`;
  const titles = ['Erster', 'Zweiter', 'Dritter'].map((t) => `${t} Beitrag ${stamp}`);
  await login(page, ACCOUNTS.admin);
  const entries: any[] = [];
  for (const title of titles) {
    expect((await page.request.post('/api/store_news_entry', { data: { title, content: 'Text.' } })).status()).toBe(200);
    const entry = await newsEntry(page, title);
    entries.push(entry);
    expect((await page.request.post('/api/set_news_published', { data: { timestamp: entry.timestamp, published: 'yes' } })).status()).toBe(200);
    // a timestamp is an entry's key: one second apart
    await page.waitForTimeout(1100);
  }
  const shown = async () => {
    const all = await page.locator(`.pv-news-year[data-year="${new Date().getFullYear()}"] .pv-news-entry .pv-lrow-title`).allTextContents();
    return all.map((t) => t.trim()).filter((t) => titles.includes(t));
  };
  const feed = async () => {
    const all = (await (await page.request.get('/api/get_frontpage_news_entries/test-website-read-secret?limit=100')).json()).entries as any[];
    return all.map((e) => e.title).filter((t: string) => titles.includes(t));
  };
  try {
    await page.goto('/manage_news');
    // newest first
    await expect.poll(shown).toEqual([titles[2], titles[1], titles[0]]);
    // the oldest of the three one place up: past the second
    const row = (t: string) => page.locator('.pv-news-entry', { hasText: t });
    await listAction(page, row(titles[0]), 'Nach oben');
    await expect.poll(shown).toEqual([titles[2], titles[0], titles[1]]);
    expect(await feed()).toEqual([titles[2], titles[0], titles[1]]);
    // and kept: after a reload too; the date stays its own
    await page.reload();
    await expect.poll(shown).toEqual([titles[2], titles[0], titles[1]]);
    const moved = await newsEntry(page, titles[0]);
    expect(moved.date).toBe(entries[0].date);
    expect(moved.timestamp).toBe(entries[0].timestamp);
    // down again
    await listAction(page, row(titles[0]), 'Nach unten');
    await expect.poll(shown).toEqual([titles[2], titles[1], titles[0]]);
    expect(await feed()).toEqual([titles[2], titles[1], titles[0]]);
    // the year's first entry has no »Nach oben«
    const first = page.locator(`.pv-news-year[data-year="${new Date().getFullYear()}"] .pv-news-entry`).first();
    await first.locator(':scope > .pv-lrow-actions > .pv-lmore').click();
    await expect(page.locator('.pv-amenu').getByRole('menuitem', { name: 'Nach unten', exact: true })).toBeVisible();
    await expect(page.locator('.pv-amenu').getByRole('menuitem', { name: 'Nach oben', exact: true })).toHaveCount(0);
    await page.keyboard.press('Escape');
    // only for those who manage the news
    const context = await browser.newContext();
    const student = await context.newPage();
    await login(student, ACCOUNTS.schueler);
    expect((await student.request.post('/api/move_news_entry', { data: { timestamp: entries[0].timestamp, direction: 'up' } })).status()).not.toBe(200);
    await context.close();
  } finally {
    for (const e of entries) await page.request.post('/api/delete_news_entry', { data: { timestamp: e.timestamp } });
  }
});
