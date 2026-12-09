import {
  test, expect, login, ACCOUNTS, isoDate, kursbuchLessonOfDisplayedWeek, showDayInTimetable, timetableEntries,
} from './fixtures';

// Lesson topics (from the course planning) are shown as text in the timetable.
test('Stundenthema erscheint im Stundenplan als Text', async ({ page, newUserPage }) => {
  const stamp = Date.now().toString(36);
  // with a web address: a link to a new tab, the full stop stays text
  const url = `https://example.org/ab?n=${stamp}`;
  const topic = `<b>Bruchrechnung</b> ${stamp} ${url}.`;
  await login(page, ACCOUNTS.admin);
  await page.goto('/lessons/Ma_5a');
  const { row, day } = await kursbuchLessonOfDisplayedWeek(page);
  await row.locator('.pv-kb-day').click();
  // the page enables saving on key presses (fill() sends none)
  await page.locator('#ti_stundenthema_text').pressSequentially(topic);
  const saved = page.waitForResponse('**/api/save_lesson_data');
  await page.locator('.pv-kb-pane-foot .bu-save-changes').click();
  expect((await saved).status()).toBe(200);
  // the Kursbuch's row shows it as text, too
  await expect(row.locator('.pv-kb-topic')).toContainText(`<b>Bruchrechnung</b> ${stamp}`);
  await expect(row.locator('.pv-kb-topic b')).toHaveCount(0);

  const student = await newUserPage();
  await student.route('**/gen/**', (route) => route.continue()); // no 60 s cache
  await login(student, ACCOUNTS.schueler);
  const lesson = timetableEntries(student, day).filter({ hasText: 'Mathematik' }).first();
  const modal = student.locator('#lessonModal');
  await expect(async () => {
    await student.reload();
    await showDayInTimetable(student, day);
    await lesson.click();
    await expect(modal).toContainText(topic, { timeout: 2_000 });
  }).toPass({ timeout: 30_000 });
  await expect(modal.locator('b', { hasText: 'Bruchrechnung' })).toHaveCount(0);
  const link = modal.locator(`a[href="${url}"]`);
  await expect(link).toHaveText(url);
  await expect(link).toHaveAttribute('target', '_blank');
  await expect(link).toHaveAttribute('rel', /noopener/);
});

// Problem reports from the technology duty are shown as text to the admins.
test('Technik-Problemmeldung erscheint als Text', async ({ page }) => {
  const stamp = Date.now().toString(36);
  const problem = `<i>Beamer flackert</i> ${stamp}`;
  await login(page, ACCOUNTS.admin);
  const reported = await page.request.post('/api/report_tech_problem', {
    data: { problem, device: 'Beamer 108', date: isoDate(new Date()) },
  });
  expect(reported.status()).toBe(200);
  await page.goto('/techpostadmin');
  await page.locator('tr', { hasText: stamp }).first().click();
  const modal = page.locator('#__template_modal');
  await expect(modal.locator('.modal-title')).toHaveText(problem);
  await expect(modal.locator('.modal-body')).toContainText(problem);
  await expect(modal.locator('i', { hasText: 'Beamer flackert' })).toHaveCount(0);
});
