import crypto from 'crypto';
import { test, expect, login, ACCOUNTS, ROLE_ACCOUNTS, listAction } from './fixtures';
import type { Page } from '@playwright/test';

// The poll's row in the list on /polls (runs are sub-rows of its card).
const pollCard = (page: Page, title: string) => page.locator('.pv-poll', { hasText: title });
const pollRow = (page: Page, title: string) => pollCard(page, title).locator('.pv-poll-row');

// Closes the editor after saving (on phones a sheet: closed from script, as
// it is usually pulled down there).
async function closeEditor(page: Page) {
  await page.locator('#bu_close_poll_modal').evaluate((b: HTMLElement) => b.click());
  await expect(page.locator('#composeModal')).toBeHidden();
}

// A participant opens the poll from »Zu erledigen« on the start page (on
// phones the list may be folded); once answered, the button says »Ändern«.
async function launchFromStartPage(page: Page, title: string, button = 'Teilnehmen') {
  const fold = page.locator('#pv_todo .pv-todo-fold');
  await expect(page.locator('#pv_todo')).toBeVisible();
  if (await fold.count() > 0 && (await fold.getAttribute('aria-expanded')) === 'false') await fold.click();
  await page.locator('#pv_todo .pv-todo-row', { hasText: title }).getByRole('button', { name: button }).click();
}

test('Lehrkraft erstellt eine Umfrage für 5a, Schüler:in beantwortet sie', async ({ page, newUserPage }) => {
  const title = `Feedback ${Date.now().toString(36)}`;
  const modal = page.locator('#composeModal');

  // teacher creates a poll with one single-choice question
  await login(page, ACCOUNTS.teacher);
  await page.goto('/polls');
  await page.locator('.bu-new-poll').click();
  await expect(modal).toBeVisible();
  await page.locator('#ti_title').fill(title);
  await modal.getByRole('button', { name: 'Eintrag hinzufügen' }).click();
  await page.locator('.bu-poll-add-radio').click();
  const question = modal.locator('input[placeholder="Bitte gib eine Frage ein"]').last();
  await question.fill('Wie war die Stunde?');
  await question.press('Tab');
  // several answers at once, separated by semicolons (as the hint says)
  await modal.getByRole('button', { name: 'Antwortmöglichkeit hinzufügen' }).click();
  const answers = modal.locator('input[placeholder="Bitte gib eine Antwortmöglichkeit ein"]');
  await answers.last().fill('Gut;Mittel;Schlecht');
  await answers.last().press('Tab');
  await expect(answers).toHaveCount(3);

  const saved = page.waitForResponse('**/api/save_poll');
  await page.locator('#bu_save_poll').click();
  expect((await saved).status()).toBe(200);
  await closeEditor(page);

  // start a run for class 5a, open for the next hour
  await listAction(page, pollRow(page, title), 'Neue Durchführung');
  const runModal = page.locator('#pollRunModal');
  await expect(runModal).toBeVisible();
  // required choice, cannot be changed later
  await page.locator('#bu_poll_run_anonymous').click();
  // "Klasse 5a" matches several groups (parents, teachers) – pick it from the list
  await runModal.locator('#ti_recipients').pressSequentially('Klasse 5a');
  await runModal.locator('.recipient-input-dropdown').getByText(/^Klasse 5a \(\d+\)$/).click();
  await expect(runModal.locator('.recipients_list')).toContainText('Klasse 5a');
  await runModal.locator('.bu-poll-run-spontaneous-dropdown').click();
  await runModal.locator('.bu-poll-run-spontaneous[data-minutes="60"]').click();
  const runSaved = page.waitForResponse('**/api/save_poll_run');
  await page.locator('#bu_save_poll_run').click();
  expect((await runSaved).status()).toBe(200);

  // student sees it in »Zu erledigen« on the start page and answers
  const student = await newUserPage();
  await login(student, ACCOUNTS.schueler);
  await launchFromStartPage(student, title);
  const responseModal = student.locator('#pollResponseModal');
  await expect(responseModal).toBeVisible();
  await expect(responseModal.locator('.poll-title')).toHaveText(title);
  await responseModal.locator('.poll-items').getByText('Mittel', { exact: true }).click();
  await expect(student.locator('#bu_submit_poll_results')).toBeEnabled();
  const submitted = student.waitForResponse('**/api/submit_poll_run');
  await student.locator('#bu_submit_poll_results').click();
  expect((await submitted).status()).toBe(200);
  await expect(responseModal.locator('.poll_submit_success')).toBeVisible();

  // teacher: one of three students in 5a has answered
  await page.goto('/polls');
  const run = pollCard(page, title).locator('.pv-run');
  await expect(run.locator('.pv-run-count')).toHaveText('1 von 3 beantwortet (33 %)');
});

test('Begrenzte Plätze: volle Antworten sind gesperrt, die Auswertung zeigt die Reihenfolge', async ({ page, newUserPage }) => {
  const title = `Studientag ${Date.now().toString(36)}`;
  const modal = page.locator('#composeModal');

  // teacher creates a poll with one single-choice question
  await login(page, ACCOUNTS.teacher);
  await page.goto('/polls');
  await page.locator('.bu-new-poll').click();
  await expect(modal).toBeVisible();
  await page.locator('#ti_title').fill(title);
  await modal.getByRole('button', { name: 'Eintrag hinzufügen' }).click();
  await page.locator('.bu-poll-add-radio').click();
  const question = modal.locator('input[placeholder="Bitte gib eine Frage ein"]').last();
  await question.fill('Welcher Workshop?');
  await question.press('Tab');
  await modal.getByRole('button', { name: 'Antwortmöglichkeit hinzufügen' }).click();
  const answers = modal.locator('input[placeholder="Bitte gib eine Antwortmöglichkeit ein"]');
  await answers.last().fill('Töpfern;Theater');
  await answers.last().press('Tab');
  await expect(answers).toHaveCount(2);
  const saved = page.waitForResponse('**/api/save_poll');
  await page.locator('#bu_save_poll').click();
  expect((await saved).status()).toBe(200);
  await closeEditor(page);

  // run for 5a: the option only exists for runs with names
  await listAction(page, pollRow(page, title), 'Neue Durchführung');
  const runModal = page.locator('#pollRunModal');
  await expect(runModal).toBeVisible();
  await expect(page.locator('#bu_poll_run_limited_places')).toBeHidden();
  await page.locator('#bu_poll_run_anonymous').click();
  await expect(page.locator('#bu_poll_run_limited_places')).toBeHidden();
  await page.locator('#bu_poll_run_non_anonymous').click();
  await page.locator('#bu_poll_run_limited_places').click();
  // one place for "Töpfern", "Theater" stays unlimited
  const limit = runModal.locator('.ti_place_limit[data-item-index="0"][data-answer-index="0"]');
  await expect(limit).toBeVisible();
  await expect(runModal.locator('.limited_places_hint')).toBeVisible();
  await limit.fill('1');
  await limit.press('Tab');
  await expect(runModal.locator('.limited_places_hint')).toBeHidden();
  await runModal.locator('#ti_recipients').pressSequentially('Klasse 5a');
  await runModal.locator('.recipient-input-dropdown').getByText(/^Klasse 5a \(\d+\)$/).click();
  await runModal.locator('.bu-poll-run-spontaneous-dropdown').click();
  await runModal.locator('.bu-poll-run-spontaneous[data-minutes="60"]').click();
  const runSaved = page.waitForResponse('**/api/save_poll_run');
  await page.locator('#bu_save_poll_run').click();
  const runResponse = await runSaved;
  expect(runResponse.status()).toBe(200);
  const prid = (await runResponse.json()).poll_run.prid;
  // whether places are limited can't be changed afterwards
  await expect(page.locator('#bu_poll_run_limited_places')).toBeDisabled();

  async function openPoll(email: string) {
    const student = await newUserPage();
    await login(student, email);
    await launchFromStartPage(student, title);
    const responseModal = student.locator('#pollResponseModal');
    await expect(responseModal.locator('.poll-title')).toHaveText(title);
    await expect(responseModal.locator('.poll-run-limited-places')).toBeVisible();
    return { student, responseModal };
  }

  // Elli opens the poll while the place is still free and picks it ...
  const elli = await openPoll(ROLE_ACCOUNTS.sv);
  const elliPottery = elli.responseModal.locator('.poll-items p', { hasText: 'Töpfern' });
  await expect(elliPottery).toContainText('noch 1 von 1 Platz frei');
  await elliPottery.click();
  await expect(elliPottery).toHaveClass(/selected/);

  // ... but Max sends first and gets it
  const max = await openPoll(ACCOUNTS.schueler);
  await max.responseModal.locator('.poll-items p', { hasText: 'Töpfern' }).click();
  const maxSubmitted = max.student.waitForResponse('**/api/submit_poll_run');
  await max.student.locator('#bu_submit_poll_results').click();
  expect((await maxSubmitted).status()).toBe(200);
  await expect(max.responseModal.locator('.poll_submit_success')).toBeVisible();
  await expect(max.responseModal.locator('.poll-items p', { hasText: 'Töpfern' })).toContainText('gebucht');

  // Elli's answer is refused, the place now shows as full and can't be picked
  await elli.student.locator('#bu_submit_poll_results').click();
  await expect(elli.responseModal.locator('.poll_submit_error')).toContainText('„Töpfern“ ist inzwischen ausgebucht');
  await expect(elliPottery).toContainText('ausgebucht');
  await expect(elliPottery).not.toHaveClass(/selected/);
  await elliPottery.click();
  await expect(elliPottery).not.toHaveClass(/selected/);
  await elli.responseModal.locator('.poll-items p', { hasText: 'Theater' }).click();
  const elliSubmitted = elli.student.waitForResponse('**/api/submit_poll_run');
  await elli.student.locator('#bu_submit_poll_results').click();
  expect((await elliSubmitted).status()).toBe(200);
  await expect(elli.responseModal.locator('.poll_submit_success')).toBeVisible();

  // participants only see how many places are left – never who booked
  await max.student.reload();
  const pollData = max.student.waitForResponse('**/api/get_poll_run');
  await launchFromStartPage(max.student, title, 'Ändern');
  const pollJson = JSON.stringify(await (await pollData).json());
  expect(pollJson).toContain('taken_by_others');
  expect(pollJson.toLowerCase()).not.toContain('elli');
  expect(pollJson).not.toContain('Elisabeth');
  expect(pollJson).not.toContain('booked_at');
  await expect(max.responseModal.locator('.poll-items p', { hasText: 'Töpfern' })).toContainText('gebucht, noch 0 von 1 Platz frei');
  await expect(max.responseModal).not.toContainText(/Elli|Elisabeth/);

  // teacher: places and booking order in the results
  await page.goto('/polls');
  const run = pollCard(page, title).locator('.pv-run');
  await expect(run.locator('.pv-lrow-facts')).toContainText('begrenzte Plätze');
  await listAction(page, run, 'Ergebnisse');
  const results = page.locator('#pollRunResultsModal');
  await expect(results).toBeVisible();
  await expect(results).toContainText('Reihenfolge der Buchung');
  await expect(results.locator('td', { hasText: /1\s\/\s1\sPlätze/ })).toContainText('ausgebucht');
  const orders = results.locator('ol.poll-booking-order');
  await expect(orders).toHaveCount(2);
  await expect(orders.nth(0).locator('li')).toHaveCount(1);
  await expect(orders.nth(0)).toContainText('Max');
  await expect(orders.nth(1)).toContainText(/Elli|Elisabeth/);

  // the results as a spreadsheet (runs with names only; the run's id is in the URL path)
  const xlsx = await page.request.get(`/api/poll_run_results_xlsx/${prid}`);
  expect(xlsx.status()).toBe(200);
  expect(xlsx.headers()['content-type']).toContain('spreadsheet');
});

test('Antwortmöglichkeit hinzufügen: auch ein Klick auf das Symbol im Knopf', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto('/polls');
  const modal = page.locator('#composeModal');
  await page.locator('.bu-new-poll').click();
  await expect(modal).toBeVisible();
  await modal.getByRole('button', { name: 'Eintrag hinzufügen' }).click();
  await page.locator('.bu-poll-add-radio').click();
  const add = modal.getByRole('button', { name: 'Antwortmöglichkeit hinzufügen' });
  const answers = modal.locator('input[placeholder="Bitte gib eine Antwortmöglichkeit ein"]');
  await add.locator('i').click();
  await expect(answers).toHaveCount(1);
  await add.locator('i').click();
  await expect(answers).toHaveCount(2);
  await page.locator('#bu_discard_poll').click();
  await expect(modal).toBeHidden();
});

// The invitation for external participants (poll.html, no login): the
// poll's title is shown as it was typed, special characters included.
test('Einladung für externe Teilnehmer: Titel mit Sonderzeichen', async ({ page, newUserPage }) => {
  const title = `Grillen & Chillen <i>Klasse ${Date.now().toString(36)}</i>`;
  const email = 'erika.extern@example.com';
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/add_external_users', { data: { text: `Erika Extern <${email}>` } });
  const items = [{ type: 'radio', title: 'Kommst du?', answers: ['Ja', 'Nein'] }];
  const pid = (await (await page.request.post('/api/save_poll', { data: { title, items: JSON.stringify(items) } })).json()).poll.pid;
  try {
    // open from a minute ago for an hour (times as the server sees them)
    const fmt = (d: Date) => [d.toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' }),
      d.toLocaleTimeString('de-DE', { timeZone: 'Europe/Berlin', hour: '2-digit', minute: '2-digit' })];
    const [startDate, startTime] = fmt(new Date(Date.now() - 60_000));
    const [endDate, endTime] = fmt(new Date(Date.now() + 3600_000));
    const run = await page.request.post('/api/save_poll_run', { data: {
      pid, anonymous: 'true', start_date: startDate, start_time: startTime, end_date: endDate, end_time: endTime,
      visible: 'yes', recipients: [email] } });
    const prid = (await run.json()).poll_run.prid;
    // the code from the invitation mail (EXTERNAL_USER_EVENT_SCRAMBLER of the test stack)
    const hex = crypto.createHash('sha256').update(`bitte_jeden_salt_nur_einmal_verwenden${prid}${email}`).digest('hex');
    const code = BigInt(`0x${hex}`).toString(36).slice(0, 8);
    const guest = await newUserPage();
    await guest.goto(`/poll/${prid}/${code}`);
    await expect(guest.getByText('Einladung zur Umfrage')).toBeVisible();
    await expect(guest.locator('strong', { hasText: 'Grillen' })).toHaveText(title);
    await expect(guest.getByText('(Erika Extern)')).toBeVisible();
    await guest.locator('.bu-launch-poll').click();
    await expect(guest.locator('#pollResponseModal .poll-title')).toHaveText(title);
  } finally {
    await page.request.post('/api/delete_poll', { data: { pid } });
  }
});
