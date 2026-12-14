import { test, expect, login, ACCOUNTS, showDayInTimetable, timetableEntries } from './fixtures';

// Dashboard-Amt (a student enters the homework for the class): on phones the
// lesson sheet's text field was squeezed into a narrow column beside the
// buttons (reported from an iPhone: »man sieht nicht, was man geschrieben
// hat«). The hint and the field take the full width there.

// the next Tuesday: 5a has Mathematik then (example data)
function nextTuesday() {
  const d = new Date();
  d.setDate(d.getDate() + ((2 - d.getDay() + 7) % 7 || 7));
  return d;
}

test('Dashboard-Amt am Handy: das Hausaufgaben-Feld ist breit genug', async ({ page, newUserPage }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'nur am Handy');
  await login(page, ACCOUNTS.admin);
  const grant = (flag: string) => page.request.post('/api/set_sus_dashboard_amt', { data: { email: ACCOUNTS.schueler, flag } });
  await grant('false'); // left over from an earlier run: fine either way
  expect((await grant('true')).status()).toBe(200);
  try {
    const student = await newUserPage();
    await login(student, ACCOUNTS.schueler);
    const day = nextTuesday();
    await showDayInTimetable(student, day);
    await timetableEntries(student, day).filter({ hasText: 'Mathematik' }).first().click();
    const modal = student.locator('#lessonModal');
    await modal.locator('.bu-enter-ha-amt-text').click();
    const field = modal.locator('#ta_ha_amt_text');
    await expect(field).toBeVisible();
    await expect(field).toBeFocused();
    const sheet = (await modal.locator('.modal-content').boundingBox())!;
    const box = (await field.boundingBox())!;
    expect(box.width).toBeGreaterThan(sheet.width * 0.8);
    expect(box.height).toBeGreaterThan(60);
    const hint = (await modal.locator('.modal-footer > .small.show-ha-amt-only').boundingBox())!;
    expect(hint.width).toBeGreaterThan(sheet.width * 0.8);
    // what one types can be seen
    await field.pressSequentially('S. 12 Nr. 3');
    await expect(field).toHaveValue('S. 12 Nr. 3');
    await expect(modal.locator('.bu-save-ha-amt-text-changes')).toBeVisible();
  } finally {
    await grant('false');
  }
});
