import type { Page } from '@playwright/test';
import { test, expect, login, ACCOUNTS } from './fixtures';

// The typing trainer (/typing, include/typing.rb, typing_trainer.js): keys
// read without a text field, a wrong key marked and the right one needed,
// three good rounds open the next keys; the teacher sees the rounds on the
// student's page and sets the level. Mallory (5a) has the role, Max not.
const MALLORY = 'anonymous.2342@mail.beispielschule.de';

// types the round's text; at `wrong` first a wrong key
async function typeRound(page: Page, wrong = -1) {
  await expect(page.locator('#ty_card')).toBeVisible();
  const text = (await page.locator('#ty_text').textContent())!.replace(/\u00a0/g, ' ');
  expect(text.length).toBeGreaterThan(40);
  for (let i = 0; i < text.length; i++) {
    if (i === wrong) {
      const bad = text[i] === 'f' ? 'j' : 'f';
      await page.keyboard.press(bad);
      await expect(page.locator('#ty_text .ty-now')).toHaveClass(/ty-wrong/);
    }
    await page.keyboard.press(text[i] === ' ' ? 'Space' : text[i]);
  }
  await expect(page.locator('#ty_result')).toBeVisible();
  return text;
}

test('Tipptrainer: Runden, Fehler, neue Tasten, die Lehrkraft sieht und setzt die Stufe', async ({ page, browser }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'a physical keyboard; one account for everybody');
  test.setTimeout(120_000);
  await login(page, MALLORY);
  // start fresh: level 1 (a teacher sets it, the rounds of earlier runs stay)
  const teacherContext = await browser.newContext();
  const teacher = await teacherContext.newPage();
  await login(teacher, ACCOUNTS.admin);
  await teacher.goto('/');
  await teacher.locator('#bu_quick_search').click();
  await teacher.locator('#ti_quick_search').fill('mallo');
  const href = await teacher.locator('.quick-search-row', { hasText: 'Mallory' }).locator('.quick-search-main').getAttribute('href');
  expect((await teacher.request.post('/api/typing/set_level', { data: { email: MALLORY, level: 1 } })).status()).toBe(200);

  // her menu has the trainer
  await page.goto('/');
  await expect(page.locator('a[href="/typing"]').first()).toBeAttached();
  await page.goto('/typing');
  await expect(page.locator('#ty_keys_label')).toHaveText(/^2 von \d+ Tasten$/);
  // only f, j and the space in the first round, the keys she types highlighted
  const first = (await page.locator('#ty_text').textContent())!.replace(/\u00a0/g, ' ');
  expect(first).toMatch(/^[fj ]+$/);
  await expect(page.locator('.ty-key.ty-next')).toHaveCount(1);
  await expect(page.locator('#ty_hint')).toHaveText(/^[fj] mit dem (linken|rechten) Zeigefinger$|^Leertaste mit dem Daumen$/);

  // a round with one mistake: marked in red, 79 of 80 at the first try
  const saved = page.waitForResponse('**/api/typing/round');
  const text = await typeRound(page, 5);
  const body = (await saved).request().postDataJSON();
  // numbers only, never the text
  expect(Object.keys(body).sort()).toEqual(['chars', 'errors', 'first_ok', 'level', 'mode', 'ms', 'times']);
  expect(body.chars).toBe(text.length);
  expect(body.first_ok).toBe(text.length - 1);
  expect(Object.values(body.errors as Record<string, number>).reduce((a, b) => a + b, 0)).toBe(1);
  await expect(page.locator('#ty_acc')).toHaveText(`${Math.round((text.length - 1) / text.length * 100)} %`);
  await expect(page.locator('#ty_dots .ty-dot-on')).toHaveCount(1);

  // two more good rounds: d and k open
  await page.keyboard.press('Space');
  await typeRound(page);
  await page.keyboard.press('Space');
  await typeRound(page);
  await expect(page.locator('#ty_levelup')).toHaveText('Neue Tasten: d und k!');
  await expect(page.locator('#ty_keys_label')).toHaveText(/^4 von \d+ Tasten$/);
  await page.keyboard.press('Space');
  await expect(page.locator('.ty-key.ty-new')).toHaveCount(2);

  // the teacher: the rounds on her page, then a higher level
  await teacher.goto(href!);
  const section = teacher.locator('.sp-typing');
  await expect(section).toContainText('Runden in diesem Schuljahr');
  await expect(section.locator('.sp-typing-days tbody tr').first()).toContainText(/\d+ %/);
  await expect(section.locator('#ti_sp_typing_level')).toHaveValue('2');
  await section.locator('#ti_sp_typing_level').selectOption('5');
  await section.locator('#bu_sp_typing_level').click();
  await expect(teacher.locator('.sp-typing #ti_sp_typing_level')).toHaveValue('5');
  await page.goto('/typing');
  await expect(page.locator('#ty_keys_label')).toHaveText(/^10 von \d+ Tasten$/);
  await teacherContext.close();
});

test('Tipptrainer: nur mit der Rolle (oder als Lehrkraft), der Tastatur-Test für alle', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  await page.goto('/');
  await expect(page.locator('a[href="/typing"]')).toHaveCount(0);
  await page.goto('/typing');
  await expect(page).not.toHaveURL(/\/typing$/);
  const r = await page.request.post('/api/typing/round', { data: { level: 1, mode: 'drill', chars: 10, ms: 5000, first_ok: 10, errors: {}, times: {} } });
  expect(r.status()).not.toBe(200);
  const s = await page.request.post('/api/typing/set_level', { data: { email: ACCOUNTS.schueler, level: 5 } });
  expect(s.status()).not.toBe(200);
  await page.goto('/typing_test');
  await expect(page.locator('.ty-page h2')).toHaveText('Tastatur-Test');
});
