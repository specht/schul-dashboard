import { test, expect, login, ACCOUNTS, ROLE_ACCOUNTS } from './fixtures';

// Group courses (include/course_groups.rb): the hand-kept list of
// kurswahl/wahlpflicht.yaml goes into the database at the first start, also
// for courses Untis now names differently – before, such a list was skipped
// silently and the course had everyone in its classes (reported: »WF Frz
// 9a/9b«, Pol, WF Biol, WF La). Test data: test/prepare_example_data.rb.

// teaches the WF courses of 9a/9b (test/prepare_example_data.rb)
const TEACHER = 'wahlfach@beispielschule.de';

async function names(page: import('@playwright/test').Page, lesson: string) {
  await page.goto(`/directory/${encodeURIComponent(lesson).replace(/%20/g, '+')}`);
  return page.locator('body').innerText();
}

test('Gruppenkurse: Listen aus der Datei, auch für umbenannte Kurse', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Daten, einmal reicht');
  await login(page, ACCOUNTS.admin);
  // »WF Frz_9a~9b~9c« in the file, »WF Frz_9a~9b« in the timetable
  const frz = await names(page, 'WF Frz_9a~9b');
  expect(frz).toContain('Anna');
  expect(frz).toContain('Cem');
  expect(frz).not.toContain('Ben Wahlfach');
  expect(frz).not.toContain('Dana');
  // »WF La« without classes in the file
  const la = await names(page, 'WF La_9a');
  expect(la).toContain('Ben');
  expect(la).not.toContain('Anna');
});

// The course's teacher sets who is in it, on the lesson page; it applies at
// once. Reported: »WF Frz 9a/9b« had no list, and the
// teacher had no way to make one.
test('Gruppenkurse: die Lehrkraft legt die Kursliste fest', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Daten, einmal reicht');
  await login(page, TEACHER);
  const key = 'WF Frz_9a~9b';
  // a known state to start from (the test may run again)
  const setTo = async (names: string[]) => {
    const r = await page.request.post('/api/course_group', { data: { lesson_key: key } });
    const students = (await r.json()).students as { email: string; name: string }[];
    const emails = students.filter((s) => names.some((n) => s.name.includes(n))).map((s) => s.email);
    expect((await page.request.post('/api/save_course_group', { data: { lesson_key: key, emails } })).status()).toBe(200);
  };
  await setTo(['Anna', 'Cem']);
  try {
    await page.goto(`/lessons/${encodeURIComponent(key).replace(/%20/g, '+')}`);
    await page.locator('#bu_kb_course_group').click();
    const modal = page.locator('#courseGroupModal');
    await expect(modal).toBeVisible();
    await expect(modal).toContainText('Festgelegt');
    const box = (name: string) => modal.locator('.form-check', { hasText: name }).locator('input');
    await expect(box('Anna')).toBeChecked();
    await expect(box('Cem')).toBeChecked();
    await expect(box('Ben')).not.toBeChecked();
    await box('Cem').uncheck();
    await box('Dana').check();
    await expect(modal.locator('.pv-kb-group-count')).toHaveText('2 Schülerinnen und Schüler ausgewählt');
    const reloaded = page.waitForEvent('load');
    await modal.locator('#bu_save_course_group').click();
    await reloaded;

    // what the course's list (Lerngruppen) shows
    const list = await names(page, key);
    expect(list).toContain('Anna');
    expect(list).toContain('Dana');
    expect(list).not.toContain('Cem');
  } finally {
    // as imported, for the other test
    await setTo(['Anna', 'Cem']);
  }
});

// Only the course's teachers and admins, only group courses
test('Gruppenkurse: andere Lehrkräfte können die Liste nicht ändern', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Rechte, einmal reicht');
  await login(page, ROLE_ACCOUNTS.technikteam);
  const r = await page.request.post('/api/save_course_group', { data: { lesson_key: 'WF Frz_9a~9b', emails: [] } });
  expect(r.status()).not.toBe(200);
  await page.context().clearCookies();
  await login(page, ACCOUNTS.admin);
  // an ordinary class lesson is no group course
  const m = await page.request.post('/api/course_group', { data: { lesson_key: 'Ma_5a' } });
  expect(m.status()).not.toBe(200);
});
