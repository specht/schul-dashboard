import { test, expect, login, ACCOUNTS } from './fixtures';

// Problem melden (include/problem_report.rb): from every page, a note and a
// screenshot of the page (or a picture of one's own), by mail to the
// maintainer with the reporter as Reply-To; nothing stored.
const MAILPIT = process.env.MAILPIT_URL || 'http://localhost:8126';
// the maintainer of the example configuration (credentials.template.rb)
const MAINTAINER = 'mueller@beispielschule.de';
const QUERY = encodeURIComponent(`to:"${MAINTAINER}" subject:"Problem gemeldet"`);
// a real PNG, one pixel
const PNG = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==', 'base64');

// the accounts as they were (the suite shares the test stack): back to the old design
test.afterEach(async ({ page }) => {
  await page.request.post('/api/set_ui_preview', { data: { mode: 'off' } }).catch(() => {});
});

async function reportMails(count: number) {
  const deadline = Date.now() + 15_000;
  while (Date.now() < deadline) {
    const { messages } = await (await fetch(`${MAILPIT}/api/v1/search?query=${QUERY}`)).json();
    if ((messages || []).length >= count) {
      return Promise.all(messages.map(async (m: { ID: string }) => (await fetch(`${MAILPIT}/api/v1/message/${m.ID}`)).json()));
    }
    await new Promise((resolve) => setTimeout(resolve, 250));
  }
  throw new Error(`fewer than ${count} report mails`);
}

test('Problem melden: Hinweis im neuen Design, Notiz und Bildschirmfoto an die Betreuung, Antwort an die meldende Person', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'one mailbox for everybody');
  await fetch(`${MAILPIT}/api/v1/search?query=${QUERY}`, { method: 'DELETE' });
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  await page.goto('/');
  // from the day of the switch: once a bubble that points at the entry (the
  // page starts it on its own from that day; here by hand)
  const hint = page.locator('#pr_hint');
  await expect(hint).toBeHidden();
  await page.evaluate(() => (window as any).pv_problem_hint_auto());
  await expect(hint).toBeVisible();
  await expect(hint).toContainText('Hier unter »Problem melden« schreibst du direkt Herrn Müller.');
  const entry = (await page.locator('#bu_report_problem').boundingBox())!;
  const bubble = (await hint.boundingBox())!;
  expect(bubble.x).toBeGreaterThanOrEqual(entry.x + entry.width);
  expect(Math.abs(bubble.y - entry.y)).toBeLessThan(120);
  await page.locator('#bu_pr_hint_ok').click();
  await expect(hint).toBeHidden();
  await page.reload();
  await page.evaluate(() => (window as any).pv_problem_hint_auto());
  await expect(hint).toBeHidden();

  // the entry at the bottom of the sidebar, above the search
  await expect(page.locator('.pv-nav-foot #bu_report_problem')).toBeVisible();
  await page.locator('#bu_report_problem').click();
  const modal = page.locator('#problemReportModal');
  await expect(modal).toBeVisible();
  await expect(modal).toContainText('Deine Meldung geht an Herrn Müller, die Antwort kommt per E-Mail.');
  await expect(modal.locator('.pr-from')).toContainText(ACCOUNTS.admin);
  // a screenshot of the page, to be sent unless taken out
  await expect(modal.locator('#pr_shot_preview img')).toHaveAttribute('src', /^data:image\/jpeg;base64,/, { timeout: 20_000 });
  await expect(modal.locator('#ti_problem_shot')).toBeChecked();
  // while it was taken a turning icon showed; with the picture it is gone
  await expect(modal.locator('#pr_shot_preview .pr-spin')).toHaveCount(0);
  await expect(modal.locator('#pr_shot_preview')).toHaveAttribute('aria-busy', 'false');
  // nothing without a note
  await modal.locator('#bu_send_problem').click();
  await expect(modal.locator('#ti_problem_text')).toBeFocused();
  await modal.locator('#ti_problem_text').fill('Der Stundenplan zeigt die falsche Woche.');
  const sent = page.waitForResponse('**/api/report_problem');
  await modal.locator('#bu_send_problem').click();
  expect((await sent).status()).toBe(200);
  await expect(modal.locator('#pr_thanks')).toBeVisible();
  await expect(modal.locator('#pr_thanks')).toContainText(ACCOUNTS.admin);
  await expect(modal.locator('#bu_send_problem')).toBeHidden();

  // the mail: to the maintainer, an answer goes to the reporter, the screenshot attached
  const [mail] = await reportMails(1);
  expect(mail.ReplyTo.map((a: { Address: string }) => a.Address)).toEqual([ACCOUNTS.admin]);
  expect(mail.Text).toContain('Der Stundenplan zeigt die falsche Woche.');
  expect(mail.Text).toContain('Design: neu');
  expect(mail.Attachments.map((a: { ContentType: string }) => a.ContentType)).toEqual(['image/jpeg']);

  // only real pictures
  const fake = await page.request.post('/api/report_problem', { data: { text: 'x', page: '/', image: 'data:image/png;base64,AAAA' } });
  expect(fake.status()).not.toBe(200);
});

test('Problem melden: als Schüler, ein eigenes Bild, oder ganz ohne Bild', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'one mailbox for everybody');
  await fetch(`${MAILPIT}/api/v1/search?query=${QUERY}`, { method: 'DELETE' });
  await login(page, ACCOUNTS.schueler);
  await page.goto('/');
  await page.locator('#bu_report_problem').click();
  const modal = page.locator('#problemReportModal');
  await expect(modal).toBeVisible();
  // a picture of one's own instead of the screenshot
  await modal.locator('#ti_problem_file').setInputFiles({ name: 'foto.png', mimeType: 'image/png', buffer: PNG });
  await expect(modal.locator('#pr_shot_preview img')).toHaveAttribute('src', /^data:image\/jpeg;base64,/);
  await modal.locator('#ti_problem_text').fill('Mit eigenem Bild.');
  await modal.locator('#bu_send_problem').click();
  await expect(modal.locator('#pr_thanks')).toBeVisible();
  await reportMails(1);
  // again, the picture taken out
  await modal.locator('#bu_problem_close').click();
  await expect(modal).toBeHidden();
  await page.locator('#bu_report_problem').click();
  await expect(modal.locator('#ti_problem_text')).toHaveValue('');
  await expect(modal.locator('#ti_problem_shot')).toBeEnabled({ timeout: 20_000 });
  await modal.locator('#ti_problem_shot').uncheck();
  await modal.locator('#ti_problem_text').fill('Ohne Bild.');
  await modal.locator('#bu_send_problem').click();
  await expect(modal.locator('#pr_thanks')).toBeVisible();
  const mails = await reportMails(2);
  const by_text = (t: string) => mails.find((m: { Text: string }) => m.Text.includes(t));
  expect(by_text('Mit eigenem Bild.').Attachments).toHaveLength(1);
  expect(by_text('Ohne Bild.').Attachments).toHaveLength(0);
  expect(by_text('Ohne Bild.').ReplyTo[0].Address).toBe(ACCOUNTS.schueler);
});

test('Problem melden am Handy: der Hinweis zeigt auf »Mehr«, dort der Eintrag', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'the phone layout');
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  try {
    await page.goto('/');
    await page.evaluate(() => (window as any).pv_show_problem_hint());
    const hint = page.locator('#pr_hint');
    await expect(hint).toBeVisible();
    await expect(hint).toContainText('Unter »Mehr« findest du »Problem melden«');
    // above the tab bar's "Mehr", inside the screen
    const more = (await page.locator('#bu_pv_more').boundingBox())!;
    const bubble = (await hint.boundingBox())!;
    expect(bubble.y + bubble.height).toBeLessThanOrEqual(more.y + 1);
    expect(bubble.x).toBeGreaterThanOrEqual(0);
    expect(bubble.x + bubble.width).toBeLessThanOrEqual(page.viewportSize()!.width);
    // the bubble only points at the entry (it doesn't come back once closed)
    await expect(page.locator('#bu_pr_hint_report')).toHaveCount(0);
    await page.locator('#bu_pr_hint_ok').click();
    await expect(hint).toBeHidden();
    // and at the top of "Mehr" (a button, not a tile)
    await page.locator('#bu_pv_more').click();
    await expect(page.locator('.pv-more-report')).toBeVisible();
    await expect(page.locator('#bu_report_problem')).toBeHidden();
    await page.locator('.pv-more-report').click();
    await expect(page.locator('#problemReportModal')).toBeVisible();
  } finally {
    await page.request.post('/api/set_ui_preview', { data: { mode: 'off' } });
  }
});
