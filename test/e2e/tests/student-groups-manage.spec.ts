import { test, expect, login, apiLogin, dashboardDialog, ROLE_ACCOUNTS } from './fixtures';
import { request as playwrightRequest } from '@playwright/test';

// The managers of a module (here: Projekttage) change a student's group on the
// student's page, in every phase – students can only do it themselves while
// the phase is open (reported: a student was to leave a project and form a
// group with another one, nobody could). Test students: »Umzugtest« in
// class 11 (test/prepare_example_data.rb).

const email = (first: string) => `${first.toLowerCase()}.umzugtest@mail.beispielschule.de`;

test('Projekttage: Verantwortliche ändern die Gruppe einer Schülerin oder eines Schülers', async ({ page, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Daten, einmal reicht');
  await login(page, ROLE_ACCOUNTS.zeugnis_admin);
  const move = async (who: string, target: string) => {
    const r = await page.request.post('/api/move_projekttage_member', { data: { sus_email: email(who), target_name: target } });
    expect(r.status(), `${who} → ${target || 'eigene Gruppe'}`).toBe(200);
  };
  // a known state: Lea, Max and Ole in one group
  await move('Lea', '');
  await move('Max', 'Lea Umzugtest');
  await move('Ole', 'Lea Umzugtest');
  const box = page.getByTestId('group_manage');
  await page.goto(`/projekttage/${email('Lea')}`);
  await expect(box).toContainText('Lea Umzugtest ist zurzeit in einer Gruppe mit Max Umzugtest und Ole Umzugtest.');

  // Ole out of the group, on the page
  await page.goto(`/projekttage/${email('Ole')}`);
  await box.locator('#bu_group_leave').click();
  await expect(dashboardDialog(page)).toContainText('Ole Umzugtest verlässt die Gruppe');
  let reloaded = page.waitForEvent('load');
  await dashboardDialog(page).getByRole('button', { name: 'Ändern' }).click();
  await reloaded;
  await expect(box).toContainText('Ole Umzugtest ist zurzeit allein.');
  await page.goto(`/projekttage/${email('Lea')}`);
  await expect(box).toContainText('in einer Gruppe mit Max Umzugtest.');
  await expect(page.locator('body')).toContainText('Ole Umzugtest aus der Gruppe genommen durch');

  // and into Max's group again, by name
  await page.goto(`/projekttage/${email('Ole')}`);
  await box.locator('#ti_group_move_target').fill('Max Umzugtest');
  await box.locator('#bu_group_move').click();
  reloaded = page.waitForEvent('load');
  await dashboardDialog(page).getByRole('button', { name: 'Ändern' }).click();
  await reloaded;
  await expect(box).toContainText('in einer Gruppe mit Lea Umzugtest und Max Umzugtest.');

  // a third one brought in from the page of a group's member – a group of
  // three, not a swap (reported: from Lea's page, naming Ole only sent Lea
  // to Ole and left Max behind)
  await move('Ole', '');
  await page.goto(`/projekttage/${email('Lea')}`);
  await expect(box).toContainText('in einer Gruppe mit Max Umzugtest.');
  await box.locator('#ti_group_move_target').fill('Ole Umzugtest');
  await box.locator('#bu_group_bring').click();
  await expect(dashboardDialog(page)).toContainText('Danach sind in der Gruppe: Lea Umzugtest, Max Umzugtest und Ole Umzugtest.');
  reloaded = page.waitForEvent('load');
  await dashboardDialog(page).getByRole('button', { name: 'Ändern' }).click();
  await reloaded;
  await expect(box).toContainText('Lea Umzugtest ist zurzeit in einer Gruppe mit Max Umzugtest und Ole Umzugtest.');
  // sending Lea away says whom she leaves – and is cancelled here
  await box.locator('#ti_group_move_target').fill('Ole Umzugtest');
  await box.locator('#bu_group_move').click();
  await expect(dashboardDialog(page)).toContainText('schon in dieser Gruppe');

  // students can't do this
  const student = await playwrightRequest.newContext({ baseURL });
  await apiLogin(student, email('Lea'));
  const r = await student.post('/api/move_projekttage_member', { data: { sus_email: email('Lea'), target_name: '' } });
  expect(r.status()).not.toBe(200);
  await student.dispose();
});
