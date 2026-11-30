import type { Page } from '@playwright/test';
import { test, expect, login, ACCOUNTS, ROLE_ACCOUNTS } from './fixtures';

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
  const top = (await page.locator('#ty_text').boundingBox())!.y;
  for (let i = 0; i < text.length; i++) {
    if (i === wrong) {
      const bad = text[i] === 'f' ? 'j' : 'f';
      await page.keyboard.press(bad);
      await expect(page.locator('#ty_text .ty-now')).toHaveClass(/ty-wrong/);
      // the errors a good round allows, while typing
      if (await page.locator('#ty_budget').isVisible()) await expect(page.locator('#ty_budget')).toHaveText(/^Fehler: 1 von \d+ erlaubten$/);
    }
    await page.keyboard.press(text[i] === ' ' ? 'Space' : text[i]);
    // without a mistake: the streak from 5 on
    if (wrong < 0 && i === 9) {
      await expect(page.locator('#ty_combo')).toHaveText('10 richtig in Folge');
      // the streak appearing moves nothing
      expect((await page.locator('#ty_text').boundingBox())!.y).toBe(top);
    }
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
  // on the iPad's home screen: an app of its own that opens the trainer
  await expect(page.locator('link[rel="manifest"]').first()).toHaveAttribute('href', '/typing.webmanifest');
  const manifest = await (await page.request.get('/typing.webmanifest')).json();
  expect([manifest.start_url, manifest.display]).toEqual(['/typing', 'standalone']);
  // only f, j and the space in the first round, the keys she types highlighted
  const first = (await page.locator('#ty_text').textContent())!.replace(/\u00a0/g, ' ');
  expect(first).toMatch(/^[fj ]+$/);
  await expect(page.locator('.ty-key.ty-next')).toHaveCount(1);
  // no veil: before the first key, where the fingers rest and what comes first
  await expect(page.locator('#ty_start')).toHaveCount(0);
  await expect(page.locator('#ty_hint')).toContainText('Leg die Finger auf');
  // the home keys, the two with bumps and the next one as keycaps
  await expect(page.locator('#ty_hint .ty-mini-key')).toHaveCount(11);
  await expect(page.locator('#ty_hint .ty-mini-key').first()).toHaveText('A');
  await expect(page.locator('.ty-key.ty-rest')).toHaveCount(8);
  // the daily goal (30 minutes unless the teacher set another)
  await expect(page.locator('#ty_goal')).toContainText(/\d+\/\d+ Min\.heute geübt|Tagesziel geschafft/);

  // a round with one mistake: marked in red, 79 of 80 at the first try
  const saved = page.waitForResponse('**/api/typing/round');
  const text = await typeRound(page, 5);
  await expect(page.locator('.ty-key.ty-rest')).toHaveCount(0);
  const body = (await saved).request().postDataJSON();
  // numbers only, never the text
  expect(Object.keys(body).sort()).toEqual(['active_ms', 'chars', 'errors', 'first_ok', 'level', 'mode', 'ms', 'times']);
  // the time at the trainer: at least the typing time
  expect(body.active_ms).toBeGreaterThanOrEqual(0);
  expect(body.chars).toBe(text.length);
  expect(body.first_ok).toBe(text.length - 1);
  expect(Object.values(body.errors as Record<string, number>).reduce((a, b) => a + b, 0)).toBe(1);
  await expect(page.locator('#ty_acc')).toHaveText(`${Math.round((text.length - 1) / text.length * 100)} %`);
  await expect(page.locator('#ty_dots .ty-dot-on')).toHaveCount(1);
  // why it counted: both conditions ticked, what comes next
  await expect(page.locator('#ty_check .ty-check-ok')).toHaveCount(2);
  await expect(page.locator('#ty_check')).toContainText('Gute Runde! Noch 2 gute Runden hintereinander, heute noch, dann kommen d und k.');

  // the round's result stays until »Nächste Runde« is tapped – space is
  // part of the exercise and must not skip it
  await page.keyboard.press('Space');
  await page.keyboard.press('Enter');
  await expect(page.locator('#ty_result')).toBeVisible();
  // two more good rounds: d and k open
  await page.locator('#bu_ty_next').click();
  await typeRound(page);
  await page.locator('#bu_ty_next').click();
  await typeRound(page);
  await expect(page.locator('#ty_levelup')).toHaveText('Neue Tasten: d und k!');
  await expect(page.locator('#ty_keys_label')).toHaveText(/^4 von \d+ Tasten$/);
  // the way: every step, the first one done, here at the second
  await page.locator('#bu_ty_way').click();
  const way = page.locator('#ty_way');
  await expect(way).toBeVisible();
  // 22 steps in 6 stages, then 4 milestones of speed
  await expect(way.locator('.ty-step[data-level]')).toHaveCount(22);
  await expect(way.locator('.ty-step[data-milestone]')).toHaveCount(4);
  await expect(way.locator('h4')).toHaveCount(7);
  await expect(way.locator('.ty-step[data-level="1"]')).toHaveClass(/ty-step-done/);
  await expect(way.locator('.ty-step[data-level="1"] .ty-step-text')).toContainText(/\d+ Runden?, beste \d+ Anschläge\/Min\., \d+ % gleich richtig/);
  await expect(way.locator('.ty-step-now')).toHaveAttribute('data-level', '2');
  await expect(way.locator('.ty-step-now .ty-step-text')).toContainText('Hier bist du: heute 0 von 3 guten Runden');
  await expect(way.locator('.ty-step[data-level="22"]')).toHaveClass(/ty-step-later/);
  await expect(way.locator('.ty-step[data-milestone="80"]')).toHaveClass(/ty-step-later/);
  // keys don't count while it is open; Escape closes it
  await page.keyboard.press('Escape');
  await expect(way).toBeHidden();
  await page.locator('#bu_ty_next').click();
  await expect(page.locator('.ty-key.ty-new')).toHaveCount(2);

  // the teacher: the rounds on her page, then a higher level
  await teacher.goto(href!);
  const section = teacher.locator('.sp-typing');
  await expect(section).toContainText('Runden in diesem Schuljahr');
  // the overview: the numbers, the way, two charts of the last 14 days
  await expect(section.locator('.sp-ty-fig')).not.toHaveCount(0);
  await expect(section.locator('.sp-ty-seg-now')).toHaveCount(1);
  await expect(section.locator('svg.sp-ch')).toHaveCount(2);
  await expect(section.locator('svg.sp-ch .sp-ch-bar')).not.toHaveCount(0);
  await expect(section).toContainText('eine gute Runde: höchstens 7 % Fehler');
  await expect(section.locator('.sp-typing-days tbody tr').first()).toContainText(/\d+ %/);
  await expect(section.locator('#ti_sp_typing_level')).toHaveValue('2');
  // the way on her page: step 1 done, step 2 now
  await expect(section.locator('.sp-typing-way tr.sp-typing-done').first()).toContainText('geschafft');
  await expect(section.locator('.sp-typing-way tr.sp-typing-now')).toContainText('jetzt: heute 0 von 3 guten Runden');
  await section.locator('#ti_sp_typing_level').selectOption('5');
  await section.locator('#ti_sp_typing_goal').selectOption('45');
  await section.locator('#bu_sp_typing_level').click();
  await expect(teacher.locator('.sp-typing #ti_sp_typing_level')).toHaveValue('5');
  await expect(teacher.locator('.sp-typing #ti_sp_typing_goal')).toHaveValue('45');
  await page.goto('/typing');
  await expect(page.locator('#ty_keys_label')).toHaveText(/^10 von \d+ Tasten$/);
  await expect(page.locator('#ty_goal')).toContainText(/\/45 Min\./);
  // the subjects: with few keys, Latin has to wait (mixed words meanwhile)
  await page.locator('.ty-subject[data-subject="la"]').click();
  await expect(page.locator('.ty-subject[data-subject="la"]')).toHaveAttribute('aria-checked', 'true');
  await expect(page.locator('#ty_subject_note')).toContainText('Für Latein fehlen noch Tasten');
  await page.locator('.ty-subject[data-subject="mixed"]').click();
  await expect(page.locator('#ty_subject_note')).toHaveText('');
  // all keys open: Latin words and sentences there
  await teacher.request.post('/api/typing/set_level', { data: { email: MALLORY, level: 18 } });
  await page.reload();
  await page.locator('.ty-subject[data-subject="la"]').click();
  await expect(page.locator('#ty_subject_note')).toHaveText('');
  // the last step: the next goal is speed
  await teacher.request.post('/api/typing/set_level', { data: { email: MALLORY, level: 22 } });
  await page.reload();
  await expect(page.locator('#ty_target_label')).toContainText('Alle Tasten frei! Nächstes Ziel: 80 Anschläge/Min.');
  await page.locator('#bu_ty_way').click();
  await expect(page.locator('#ty_way .ty-step[data-milestone="80"]')).toHaveClass(/ty-step-now/);
  await page.keyboard.press('Escape');
  // the subject changes the text at once, also once typing has begun (a
  // round on this step before, slow: no milestone)
  await page.request.post('/api/typing/round', { data: { level: 22, mode: 'intro', chars: 80, ms: 600000, first_ok: 80, errors: {}, times: {} } });
  await page.reload();
  await expect(page.locator('#ty_kind')).toHaveText(/^Text/);
  await page.locator('.ty-subject[data-subject="en"]').click();
  await expect(page.locator('#ty_kind')).toHaveText('Text: Englisch');
  const english = (await page.locator('#ty_text').textContent())!;
  await page.keyboard.press(english[0]);
  await expect(page.locator('#ty_text .ty-done')).toHaveCount(1);
  await page.locator('.ty-subject[data-subject="de"]').click();
  await expect(page.locator('#ty_kind')).toHaveText('Text: Deutsch');
  await expect(page.locator('#ty_text .ty-done')).toHaveCount(0);
  expect(await page.locator('#ty_text').textContent()).not.toBe(english);
  await page.locator('.ty-subject[data-subject="mixed"]').click();
  // back to 30 for the next run
  await teacher.request.post('/api/typing/set_level', { data: { email: MALLORY, level: 5, goal: 30 } });
  await teacherContext.close();
});

test('Tipptrainer: Einstellungen, Spiele, Test, Diktat', async ({ page, browser }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'a physical keyboard; one account for everybody');
  test.setTimeout(180_000);
  const teacherContext = await browser.newContext();
  const teacher = await teacherContext.newPage();
  await login(teacher, ACCOUNTS.admin);
  const setLevel = async (level: number) =>
    expect((await teacher.request.post('/api/typing/set_level', { data: { email: MALLORY, level, goal: 30 } })).status()).toBe(200);
  await setLevel(5);
  // what is read aloud (dictation)
  await page.addInitScript(() => {
    (window as any).__said = [];
    if (window.speechSynthesis) window.speechSynthesis.speak = (u: SpeechSynthesisUtterance) => { (window as any).__said.push(u.text); };
  });
  await login(page, MALLORY);
  await page.clock.install();
  await page.goto('/typing');
  // umlauts and ß aren't on Playwright's (US) keyboard: their key event directly
  const press = (ch: string) => ch === ' ' ? page.keyboard.press('Space')
    : /^[\x21-\x7e]$/.test(ch) ? page.keyboard.press(ch)
    : page.evaluate((c: string) => { document.dispatchEvent(new KeyboardEvent('keydown', { key: c, bubbles: true, cancelable: true })); }, ch);

  // corrections: a wrong key stays until deleted with the backspace
  await page.locator('#bu_ty_settings').click();
  await expect(page.locator('#ty_settings')).toBeVisible();
  await page.locator('label:has(#ti_ty_backspace)').click();
  await page.keyboard.press('Escape');
  await expect(page.locator('#ty_settings')).toBeHidden();
  const text = (await page.locator('#ty_text').textContent())!;
  // nothing moves on the first key (the start hint is the longest)
  const top = (await page.locator('#ty_text').boundingBox())!.y;
  const bad = text[0] === 'f' ? 'j' : 'f';
  await press(bad);
  await expect(page.locator('#ty_text .ty-wrongs')).toHaveText(bad);
  await press(text[0]);
  await expect(page.locator('#ty_text .ty-wrongs')).toHaveText(bad + text[0]);
  await expect(page.locator('#ty_hint')).toContainText('Erst den Fehler löschen');
  await expect(page.locator('.ty-key.ty-next')).toHaveCount(1);
  await page.keyboard.press('Backspace');
  await page.keyboard.press('Backspace');
  await expect(page.locator('#ty_text .ty-wrongs')).toHaveCount(0);
  await press(text[0]);
  await expect(page.locator('#ty_text .ty-done')).toHaveCount(1);
  expect((await page.locator('#ty_text').boundingBox())!.y).toBe(top);
  // the hands: the finger for the next key lights up
  await expect(page.locator('.ty-hand')).toHaveCount(2);
  await expect(page.locator('.ty-hf.ty-hf-on')).not.toHaveCount(0);
  // without the keyboard (kept on this device)
  await page.locator('#bu_ty_settings').click();
  await page.locator('label:has(#ti_ty_keyboard)').click();
  await page.locator('label:has(#ti_ty_backspace)').click();
  await page.keyboard.press('Escape');
  await expect(page.locator('.ty-kb .ty-row').first()).toBeHidden();
  await page.reload();
  await expect(page.locator('.ty-kb .ty-row').first()).toBeHidden();
  await expect(page.locator('.ty-hand').first()).toBeVisible();
  // hands off too: the rest stays in the middle (as much room above as below)
  await page.locator('#bu_ty_settings').click();
  await page.locator('label:has(#ti_ty_hands)').click();
  await page.keyboard.press('Escape');
  await expect(page.locator('.ty-kb')).toBeHidden();
  const gaps = await page.evaluate(() => {
    const stage = document.querySelector('.ty-stage')!.getBoundingClientRect();
    const shown = Array.from(document.querySelectorAll('.ty-stage > *')).map((e) => e.getBoundingClientRect()).filter((r) => r.height > 0);
    return [shown[0].top - stage.top, stage.bottom - shown[shown.length - 1].bottom];
  });
  expect(Math.abs(gaps[0] - gaps[1])).toBeLessThan(40);
  await page.locator('#bu_ty_settings').click();
  await page.locator('label:has(#ti_ty_hands)').click();
  await page.keyboard.press('Escape');
  await page.locator('#bu_ty_settings').click();
  await page.locator('label:has(#ti_ty_keyboard)').click();
  await page.keyboard.press('Escape');
  await expect(page.locator('.ty-kb .ty-row').first()).toBeVisible();

  // Tastenjagd: the key that lights up, 60 seconds from the first key
  await page.locator('#bu_ty_mode_games').click();
  await expect(page.locator('.ty-game')).toHaveCount(3);
  await page.locator('#bu_ty_game_keys').click();
  await expect(page.locator('#ty_subjects')).toBeHidden();
  for (let i = 0; i < 5; i++) {
    await press((await page.locator('#ty_target_key').getAttribute('data-char'))!);
    await expect(page.locator('#ty_play_score')).toHaveText(String(i + 1));
  }
  let saved = page.waitForResponse('**/api/typing/round');
  await page.clock.fastForward(61_000);
  let body = (await saved).request().postDataJSON();
  expect([body.mode, body.chars, body.ms, body.first_ok]).toEqual(['g_keys', 5, 60000, 5]);
  await expect(page.locator('#ty_result')).toBeVisible();
  await expect(page.locator('#ty_apm_label')).toHaveText('Tasten in 60 Sekunden');
  // keys don't skip the result
  await page.keyboard.press('Space');
  await expect(page.locator('#ty_result')).toBeVisible();
  await page.locator('#bu_ty_other').click();
  await expect(page.locator('#ty_best_g_keys')).toContainText('Rekord: ');

  // Wörterregen: a word typed away; then they land, three lives
  await page.locator('#bu_ty_game_rain').click();
  const drop = page.locator('.ty-drop').first();
  await expect(drop).toBeVisible();
  const word = (await drop.textContent())!;
  for (const c of word) await press(c);
  await expect(page.locator('#ty_play_score')).toHaveText('1');
  saved = page.waitForResponse('**/api/typing/round');
  await page.clock.runFor(60_000);
  body = (await saved).request().postDataJSON();
  expect([body.mode, body.chars]).toEqual(['g_rain', word.length]);
  await expect(page.locator('#ty_apm_label')).toHaveText('Wort gefangen');
  await page.locator('#bu_ty_other').click();

  // the race: a rival picked, at her own speed (the snail slower, the rocket faster)
  await page.locator('#bu_ty_game_race').click();
  await expect(page.locator('.ty-rival')).toHaveCount(4);
  const speed = async (id: string) => parseInt((await page.locator(`#${id} .ty-rival-speed`).textContent())!);
  expect(await speed('bu_ty_rival_snail')).toBeLessThan(await speed('bu_ty_rival_rocket'));
  await page.locator('#bu_ty_rival_cat').click();
  await expect(page.locator('#ty_race')).toBeVisible();
  await expect(page.locator('#ty_rival_name')).toHaveText('Katze');
  await expect(page.locator('#ty_runner_rival svg')).toHaveCount(1);
  await typeRound(page);
  await expect(page.locator('#ty_acc_label')).toHaveText(/^(vor|hinter) der Katze$/);
  // and says something afterwards
  await expect(page.locator('#ty_result_face .ty-face-say')).not.toBeEmpty();
  await expect(page.locator('#bu_ty_other')).toHaveText('Anderer Gegner');

  // the test: three minutes from the first key
  await page.locator('#bu_ty_mode_test').click();
  await expect(page.locator('#ty_panel_title')).toHaveText('Tipptest: 3 Minuten');
  await page.locator('#bu_ty_start').click();
  await expect(page.locator('#ty_clock')).toHaveText('3:00');
  await expect(page.locator('#ty_subjects')).toBeHidden();
  const t = (await page.locator('#ty_text').textContent())!;
  for (let i = 0; i < 12; i++) await press(t[i]);
  saved = page.waitForResponse('**/api/typing/round');
  await page.clock.fastForward(181_000);
  body = (await saved).request().postDataJSON();
  expect([body.mode, body.chars, body.ms]).toEqual(['test', 12, 180000]);
  await expect(page.locator('#ty_result_title')).toHaveText('Test geschafft!');
  await page.locator('#bu_ty_next').click();
  await expect(page.locator('#ty_card')).toBeVisible();
  await page.locator('#bu_ty_mode_test').click();
  await expect(page.locator('#ty_panel_facts')).toContainText('Dein letzter Test am');

  // dictation: read aloud, the letters hidden until typed
  await setLevel(22);
  await page.reload();
  await page.locator('#bu_ty_mode_dictation').click();
  await page.locator('.ty-subject[data-subject="de"]').click();
  await page.locator('#bu_ty_start').click();
  await expect(page.locator('#ty_text .ty-hidden').first()).toBeAttached();
  expect((await page.evaluate(() => (window as any).__said)).length).toBeGreaterThan(0);
  const d = (await page.locator('#ty_text').textContent())!;
  // two wrong tries: the letter shows
  const wrong = d[0] === 'x' ? 'y' : 'x';
  await press(wrong);
  await press(wrong);
  await expect(page.locator('#ty_text .ty-reveal')).toHaveCount(1);
  // Enter reads the piece again, it types nothing
  const before = (await page.evaluate(() => (window as any).__said)).length;
  await page.keyboard.press('Enter');
  expect((await page.evaluate(() => (window as any).__said)).length).toBe(before + 1);
  saved = page.waitForResponse('**/api/typing/round');
  for (const c of d) await press(c);
  body = (await saved).request().postDataJSON();
  expect([body.mode, body.chars]).toEqual(['dictation', d.length]);
  await expect(page.locator('#ty_apm_label')).toHaveText('gleich richtig');

  // the teacher: the tests, the games and dictations besides
  await teacher.goto('/');
  await teacher.locator('#bu_quick_search').click();
  await teacher.locator('#ti_quick_search').fill('mallo');
  await teacher.locator('.quick-search-row', { hasText: 'Mallory' }).locator('.quick-search-main').click();
  const section = teacher.locator('.sp-typing');
  await expect(section.locator('.sp-typing-tests tbody tr').first()).toContainText('%');
  await expect(section).toContainText(/Außerdem: \d+ Spiele, \d+ Diktate?/);
  await setLevel(5);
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

test('Tipptrainer: eine Runde, die nicht zählt, bekommt keine drei Sterne', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'a physical keyboard');
  // a teacher without rounds so far (no speed of late to compare with)
  await login(page, ROLE_ACCOUNTS.zeugnis_admin);
  await page.clock.install();
  await page.goto('/typing');
  const text = (await page.locator('#ty_text').textContent())!;
  // without a mistake, but slower than the step's target
  for (const ch of text) {
    await page.keyboard.press(ch === ' ' ? 'Space' : ch);
    await page.clock.runFor(2700);
  }
  await expect(page.locator('#ty_result')).toBeVisible();
  await expect(page.locator('#ty_check')).toContainText('Diese Runde zählt noch nicht');
  await expect(page.locator('#ty_stars .ty-star-on')).toHaveCount(2);
});
