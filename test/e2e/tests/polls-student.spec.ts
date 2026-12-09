import { test, expect, login, ACCOUNTS, listAction } from './fixtures';

// Polls for a student who isn't in the SV: the role CAN_CREATE_POLLS alone
// opens /polls, and the search for participants has its list (the timetable
// service writes it for poll creators too, not only for who may write
// messages). Example data: Mallory Mustermann (5a) has the role, Max not.
const MALLORY = 'anonymous.2342@mail.beispielschule.de';

test('Schülerin mit der Rolle für Umfragen: eigene Umfrage, Teilnehmer finden', async ({ page }) => {
  const title = `Klassenfahrt ${Date.now().toString(36)}`;
  await login(page, MALLORY);
  await page.goto('/polls');
  await expect(page).toHaveURL(/\/polls$/);

  const modal = page.locator('#composeModal');
  await page.locator('.bu-new-poll').click();
  await expect(modal).toBeVisible();
  await page.locator('#ti_title').fill(title);
  await modal.getByRole('button', { name: 'Eintrag hinzufügen' }).click();
  await page.locator('.bu-poll-add-radio').click();
  const question = modal.locator('input[placeholder="Bitte gib eine Frage ein"]').last();
  await question.fill('Wohin soll es gehen?');
  await question.press('Tab');
  await modal.getByRole('button', { name: 'Antwortmöglichkeit hinzufügen' }).click();
  const answers = modal.locator('input[placeholder="Bitte gib eine Antwortmöglichkeit ein"]');
  await answers.last().fill('Ostsee;Harz');
  await answers.last().press('Tab');
  const saved = page.waitForResponse('**/api/save_poll');
  await page.locator('#bu_save_poll').click();
  expect((await saved).status()).toBe(200);
  // (on phones the editor is a sheet, usually pulled down: closed from script)
  await page.locator('#bu_close_poll_modal').evaluate((b: HTMLElement) => b.click());
  await expect(modal).toBeHidden();

  // a run: the participants come from her list – her class is there
  await listAction(page, page.locator('.pv-poll', { hasText: title }).locator('.pv-poll-row'), 'Neue Durchführung');
  const runModal = page.locator('#pollRunModal');
  await expect(runModal).toBeVisible();
  await runModal.locator('#ti_recipients').pressSequentially('Klasse 5a');
  await expect(runModal.locator('.recipient-input-dropdown').getByText(/^Klasse 5a \(\d+\)$/)).toBeVisible();
});

test('Schüler ohne die Rolle: keine Umfragen', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  await page.goto('/polls');
  await expect(page).not.toHaveURL(/\/polls$/);
  const r = await page.request.post('/api/save_poll', { data: {} });
  expect(r.status()).not.toBe(200);
});
