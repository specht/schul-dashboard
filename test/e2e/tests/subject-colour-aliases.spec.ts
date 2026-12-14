import { test, expect, login, ACCOUNTS } from './fixtures';

// Upper-school and course codes (»bi«, »pol«, sport courses) get their
// subject's colour (design_tokens.rb, SUBJECT_ALIASES) – the timetable looks
// it up by the lesson's code. Reported: Bio and Politics had no colour of
// their own and were missing in the profile's subject colours.
test('Fachfarben: Kurs-Kürzel haben die Farbe ihres Fachs', async ({ page }) => {
  await login(page, ACCOUNTS.schueler_oberstufe);
  await page.goto('/');
  const colours = await page.evaluate(() => {
    const s = getComputedStyle(document.documentElement);
    const v = (name: string) => s.getPropertyValue(name).trim();
    return { bi: v('--subj-bi'), bio: v('--subj-bio'), pol: v('--subj-pol'), pw: v('--subj-pw'), bd: v('--subj-bd'), sp: v('--subj-sp'), biInk: v('--subj-bi-ink'), bioInk: v('--subj-bio-ink') };
  });
  expect(colours.bio).toMatch(/^#[0-9a-f]{6}$/);
  expect(colours.bi).toBe(colours.bio);
  expect(colours.biInk).toBe(colours.bioInk);
  expect(colours.pol).toBe(colours.pw);
  expect(colours.bd).toBe(colours.sp);
});
