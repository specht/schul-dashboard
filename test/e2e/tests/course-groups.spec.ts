import { test, expect, login, ACCOUNTS } from './fixtures';

// Group courses (include/course_groups.rb): the hand-kept list of
// kurswahl/wahlpflicht.yaml goes into the database at the first start, also
// for courses Untis now names differently – before, such a list was skipped
// silently and the course had everyone in its classes (reported: »WF Frz
// 9a/9b«, Pol, WF Biol, WF La). Test data: test/prepare_example_data.rb.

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
