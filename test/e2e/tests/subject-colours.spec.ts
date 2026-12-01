import { test, expect, login, ACCOUNTS } from './fixtures';
import type { Page } from '@playwright/test';

// New design, profile »Farben der Fächer«: one's own subjects as chips in
// their colours; a tap folds out the Cling palette for that subject, a colour
// applies at once and everywhere (only for oneself), »Wie im Farbschema« takes
// it back, »Alle zurücksetzen« all of them. The lesson dialog stays as it is.

const VIOLETT = '#5f3577';

test.afterEach(async ({ page }) => {
  await page.request.post('/api/reset_subject_colours', { data: {} }).catch(() => {});
  await page.request.post('/api/set_ui_preview', { data: { mode: 'off' } }).catch(() => {});
});

const rootColour = (page: Page, key: string) =>
  page.evaluate((k) => getComputedStyle(document.documentElement).getPropertyValue('--subj-' + k).trim(), key);

test('Farben der Fächer: im Profil wählen, im Stundenplan sehen, zurücksetzen', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/reset_subject_colours', { data: {} });
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  await page.goto('/profil');
  const chips = page.locator('.pv-subject-chip');
  expect(await chips.count()).toBeGreaterThan(0);
  const chip = chips.first();
  const key = (await chip.getAttribute('data-key'))!;
  const before = await rootColour(page, key);
  const palette = page.locator('#pv_subject_palette');
  await expect(palette).toBeHidden();
  await expect(page.locator('#bu_reset_subject_colours')).toBeHidden();
  await chip.click();
  await expect(chip).toHaveAttribute('aria-pressed', 'true');
  await expect(palette).toBeVisible();
  await expect(palette.locator('.pv-subj-name')).toHaveText((await chip.getAttribute('data-name'))!);
  await expect(palette.locator('.pv-subj-swatch')).toHaveCount(42);
  await expect(page.locator('#bu_pv_subject_colour_reset')).toBeDisabled();
  await palette.locator(`.pv-subj-swatch[data-hex="${VIOLETT}"]`).click();
  // at once: the subject's colour (the chip shows it), the swatch marked;
  // the own scheme above stays as it was
  await expect.poll(() => rootColour(page, key)).toBe(VIOLETT);
  await expect(chip).toHaveCSS('background-color', 'rgb(95, 53, 119)');
  await expect(palette.locator(`.pv-subj-swatch[data-hex="${VIOLETT}"]`)).toHaveAttribute('aria-pressed', 'true');
  await expect(page.locator('.pv-scheme-own .pv-cling-colour.active[data-hex="' + VIOLETT + '"]')).toHaveCount(0);
  await expect(page.locator('#bu_reset_subject_colours')).toBeVisible();
  // a tap on the chip again folds the palette away
  await chip.click();
  await expect(palette).toBeHidden();
  // kept: in the timetable, after loading again
  await page.goto('/');
  expect(await rootColour(page, key)).toBe(VIOLETT);
  // the lesson dialog has no colour controls
  await expect(page.locator('#lessonModal .pv-subj-swatch')).toHaveCount(0);
  // back: »Wie im Farbschema«, then »Alle zurücksetzen«
  await page.goto('/profil');
  await chip.click();
  await page.locator('#bu_pv_subject_colour_reset').click();
  await expect.poll(() => rootColour(page, key)).toBe(before);
  await palette.locator(`.pv-subj-swatch[data-hex="${VIOLETT}"]`).click();
  await expect.poll(() => rootColour(page, key)).toBe(VIOLETT);
  await page.locator('#bu_reset_subject_colours').click();
  await expect(page.locator('#bu_reset_subject_colours')).toBeHidden();
  await expect.poll(() => rootColour(page, key)).toBe(before);
});

test('Farben der Fächer: eigene Farbe im Dialog, lesbar gemacht', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  await page.goto('/profil');
  const chip = page.locator('.pv-subject-chip').first();
  const key = (await chip.getAttribute('data-key'))!;
  await chip.click();
  await page.locator('#bu_pv_subject_custom').click();
  const modal = page.locator('#subjectColourModal');
  await expect(modal).toBeVisible();
  await expect(modal.locator('.pv-subj-name')).toHaveText((await chip.getAttribute('data-name'))!);
  // starts with the subject's colour now
  await expect(modal.locator('#ti_subject_colour_hex')).toHaveValue(/^#[0-9a-f]{6}$/);
  const hex = modal.locator('#ti_subject_colour_hex');
  await hex.fill('zz');
  await expect(page.locator('#bu_subject_colour_apply')).toBeDisabled();
  // too light for white text, too dark for dark text: nudged, and said so
  await hex.fill('#ea2830');
  await expect(modal.locator('#pv_subject_custom_note')).toContainText('damit die Schrift lesbar bleibt');
  await hex.fill('1a7f3c');
  await expect(modal.locator('#pv_subject_custom_note')).toHaveText('So sieht das Fach aus.');
  await expect(modal.locator('.pv-subj-custom-sample')).toHaveCSS('background-color', 'rgb(26, 127, 60)');
  await page.locator('#bu_subject_colour_apply').click();
  await expect(modal).toBeHidden();
  await expect.poll(() => rootColour(page, key)).toBe('#1a7f3c');
  await expect(chip).toHaveCSS('background-color', 'rgb(26, 127, 60)');
});

test('Farben der Fächer: nur Farbcodes, nur bekannte Fächer', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  const post = (data: object) => page.request.post('/api/set_subject_colour', { data });
  expect((await post({ subject: 'en', colour: '#12345g' })).status()).not.toBe(200);
  expect((await post({ subject: 'en', colour: 'red' })).status()).not.toBe(200);
  expect((await post({ subject: 'Zaubertränke', colour: VIOLETT })).status()).not.toBe(200);
  expect((await post({ subject: 'en', colour: 'red;}body{display:none' })).status()).not.toBe(200);
  const ok = await post({ subject: 'EN', colour: VIOLETT.toUpperCase() });
  expect(ok.status()).toBe(200);
  expect((await ok.json()).key).toBe('en');
});
