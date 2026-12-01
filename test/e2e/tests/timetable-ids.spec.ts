import { test, expect, login, ACCOUNTS } from './fixtures';
import type { Page } from '@playwright/test';

// Personal events stay private: one's own timetable has a private id (its
// week files hold one's own events), everybody else only ever gets the
// public one – in the search, on the student page, wherever a link leads to
// another person's timetable.

// the id one's own timetable loads its weeks with
async function ownId(page: Page): Promise<string> {
  const request = page.waitForRequest((r) => /\/gen\/w\/[0-9a-z]+\/\d{4}-\d+\.json\.gz/.test(r.url()));
  await page.goto('/');
  return (await request).url().match(/\/gen\/w\/([0-9a-z]+)\//)![1];
}

test('Private Stundenplan-IDs gibt es nur für die Person selbst', async ({ page, newUserPage }) => {
  // the private ids of a teacher and a student, as they see them themselves
  const teacher = await newUserPage();
  await login(teacher, ACCOUNTS.teacher);
  const teacherId = await ownId(teacher);
  const student = await newUserPage();
  await login(student, ACCOUNTS.schueler);
  const studentId = await ownId(student);
  // another teacher: the search's index has neither
  await login(page, ACCOUNTS.admin);
  const index = await (await page.request.get('/api/quick_search_index')).text();
  expect(index).not.toContain(teacherId);
  expect(index).not.toContain(`/timetable/${studentId}`);
  // the search's links to timetables all work (public files exist)
  const items = (JSON.parse(index).items as { kind: string; label: string; href: string }[]);
  const lehrer = items.find((x) => x.kind === 'lehrer' && x.href.startsWith('/timetable/'))!;
  const id = lehrer.href.split('/').pop();
  await page.goto(lehrer.href);
  await expect(page.locator('#calendar .fc-timegrid')).toBeVisible();
  expect(id).not.toBe(teacherId);
  // the student page: its links to timetables are public ones
  const sp = items.find((x) => x.kind === 'schueler')!;
  await page.goto(sp.href);
  const hrefs = await page.locator('a[href^="/timetable/"]').evaluateAll((as) => as.map((a) => a.getAttribute('href')));
  expect(hrefs.length).toBeGreaterThan(0);
  for (const href of hrefs) {
    expect(href).not.toContain(teacherId);
    expect(href).not.toContain(studentId);
  }
});
