import { test, expect, login, dashboardDialog, showDayInTimetable, ACCOUNTS, ROLE_ACCOUNTS } from './fixtures';
import type { Page } from '@playwright/test';

// /unterrichtsmails: admins change the texts teachers send to parents from a
// lesson (timetable → Mail), with placeholders and a preview that renders
// exactly like the mail bot (src/ruby/lesson_mail_templates.rb). Teachers
// see the mail before sending it. The mail bot itself is not part of the
// test stack; its texts are checked in
// src/ruby/test/unit/lesson_mail_templates_test.rb.
// Example data: Clarke teaches Mathematik in 5a (Ma_5a), Max Mustermann is in 5a.

test.describe.configure({ mode: 'serial' });

const NEW_BODY = 'Liebe Eltern,\n\n{Name} aus der Klasse {Klasse} hat {seine|ihre} Sachen vergessen{Notiz}.\n\nViele Grüße\n{Lehrkraft}';

// desktop and mobile run at the same time on the same database: each
// changes a text of its own
const CASES = {
  desktop: {
    reason: 'homework', label: 'Hausaufgaben fehlen', note: 'S. 23, Nr. 4',
    subject: 'Fehlende Hausaufgaben im Fach Mathematik', defaultSubject: 'Fehlende Hausaufgaben im Fach {Fach}',
    sentence: 'Ihr Sohn Max hat heute im Fach Mathematik die Hausaufgaben nicht oder nicht vollständig vorlegen können (S. 23, Nr. 4).',
  },
  mobile: {
    reason: 'material', label: 'Material fehlt', note: 'Zirkel fehlt',
    subject: 'Fehlendes Arbeitsmaterial im Fach Mathematik', defaultSubject: 'Fehlendes Arbeitsmaterial im Fach {Fach}',
    sentence: 'Ihr Sohn Max hat heute im Fach Mathematik das Arbeitsmaterial nicht oder nicht vollständig dabei gehabt (Zirkel fehlt).',
  },
};

test('Mails aus dem Unterricht: Admin ändert einen Text mit Vorschau', async ({ page }, testInfo) => {
  const c = CASES[testInfo.project.name as keyof typeof CASES] ?? CASES.desktop;
  await login(page, ACCOUNTS.admin);
  // a clean start, also after an earlier run on the same stack
  expect((await page.request.post('/api/reset_lesson_mail_template', { data: { reason: c.reason } })).status()).toBe(200);
  await page.goto('/unterrichtsmails');

  const reason = page.locator('#ti_lesson_mail_reason');
  const subject = page.locator('#ti_lesson_mail_subject');
  const body = page.locator('#ti_lesson_mail_body');
  const status = page.locator('#lesson_mail_status');
  const previewSubject = page.locator('#lesson_mail_preview_subject');
  const previewBody = page.locator('#lesson_mail_preview_body');
  const save = page.locator('#bu_save_lesson_mail');

  await reason.selectOption(c.reason);
  await expect(status).toHaveText('Standardtext');
  await expect(previewSubject).toHaveText(c.subject);
  // the mock student, the example note and the admin as teacher
  await expect(previewBody).toContainText(c.sentence);
  await expect(previewBody.locator('p').last()).toContainText('Clarke');
  await expect(save).toBeDisabled();

  await page.locator('#ti_lesson_mail_preview_student').selectOption('w');
  await expect(previewBody).toContainText('Ihre Tochter Erika hat heute');

  await body.fill(NEW_BODY);
  await expect(previewBody).toContainText(`Erika Mustermann aus der Klasse 5a hat ihre Sachen vergessen (${c.note}).`);
  await expect(previewBody.locator('p')).toHaveCount(3);
  await page.locator('#ti_lesson_mail_preview_note').fill('');
  await expect(previewBody).toContainText('hat ihre Sachen vergessen.');
  await expect(status).toContainText('nicht gespeichert');

  // unknown placeholder: shown, nothing can be saved
  await subject.fill('Nachricht für {Vornam}');
  await expect(page.locator('#lesson_mail_errors')).toContainText('Den Platzhalter {Vornam} gibt es nicht.');
  await expect(save).toBeDisabled();
  // the placeholder buttons insert at the cursor
  await subject.fill('Nachricht – ');
  await subject.press('End');
  await page.locator('.bu-insert-placeholder[data-placeholder="{Vorname}"]').click();
  await expect(subject).toHaveValue('Nachricht – {Vorname}');
  await expect(page.locator('#lesson_mail_errors')).toBeHidden();
  await expect(previewSubject).toHaveText('Nachricht – Erika');

  // switching to another text with unsaved changes asks first
  await reason.selectOption('praise');
  await expect(dashboardDialog(page)).toContainText('noch nicht gespeichert');
  await dashboardDialog(page).getByRole('button', { name: 'Abbrechen' }).click();
  await expect(reason).toHaveValue(c.reason);
  await expect(body).toHaveValue(NEW_BODY);

  await save.click();
  await expect(status).toContainText('Angepasst am');
  await expect(status).not.toContainText('nicht gespeichert');

  await page.reload();
  await reason.selectOption(c.reason);
  await page.locator('#ti_lesson_mail_preview_student').selectOption('m');
  await expect(subject).toHaveValue('Nachricht – {Vorname}');
  await expect(body).toHaveValue(NEW_BODY);
  await expect(previewBody).toContainText(`Max Mustermann aus der Klasse 5a hat seine Sachen vergessen (${c.note}).`);

  // back to the default text
  await page.locator('#bu_reset_lesson_mail').click();
  await expect(dashboardDialog(page)).toContainText(c.label);
  await dashboardDialog(page).getByRole('button', { name: 'Wiederherstellen' }).click();
  await expect(status).toHaveText('Standardtext');
  await expect(subject).toHaveValue(c.defaultSubject);
  await expect(previewBody).toContainText(c.sentence);
  await expect(page.locator('#bu_reset_lesson_mail')).toBeDisabled();
});

test('Mails aus dem Unterricht: Texte ändern nur Admins', async ({ page }) => {
  await login(page, ACCOUNTS.teacher);
  const data = { reason: 'praise', subject: 'Lob', body: 'Hallo' };
  expect((await page.request.post('/api/save_lesson_mail_template', { data })).status()).not.toBe(200);
  expect((await page.request.post('/api/preview_lesson_mail_template', { data })).status()).not.toBe(200);
  expect((await page.request.post('/api/reset_lesson_mail_template', { data: { reason: 'praise' } })).status()).not.toBe(200);
});

// The Otium sends the mail for a lesson it did not teach: signed by the
// sender, the text names the lesson's teacher.
test('Mails aus dem Unterricht: Vorschau einer Otium-Mail nennt Absender und Lehrkraft der Stunde', async ({ page }) => {
  await login(page, ACCOUNTS.teacher);
  const response = await page.request.post('/api/preview_lesson_mail', {
    data: { email: ACCOUNTS.schueler, reason: 'disturbance_otium', details: 'Lärm', lesson_key: 'Ma_5a' },
  });
  expect(response.status()).toBe(200);
  const { subject, html } = await response.json();
  expect(subject).toBe('Störverhalten (Otium)');
  expect(html).toContain('Ihr Sohn Max zeigte heute im Fach Mathematik ein derart ausgeprägtes Störverhalten (Lärm), dass Herr Clarke ihn');
  const signature = html.split('Mit freundlichen Grüßen')[1];
  expect(signature).toContain('Torstenson');
  expect(signature).not.toContain('Clarke');
  // only for students
  expect((await page.request.post('/api/preview_lesson_mail', {
    data: { email: ACCOUNTS.teacher, reason: 'praise', details: '', lesson_key: 'Ma_5a' },
  })).status()).not.toBe(200);
});

// Opens the mail dialog of one of Clarke's lessons today (mails can only be
// sent for today's own lessons); skips the test on days without one.
async function openMailDialog(page: Page) {
  await page.goto('/');
  // the server's today (the browser here runs on UTC)
  const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
  await showDayInTimetable(page, new Date(`${today}T12:00:00`)).catch(() => {});
  const lessons = page.locator(`td.fc-timegrid-col[data-date="${today}"] .fc-event`);
  let found = false;
  for (let i = 0; i < (await lessons.count()) && !found; i++) {
    await lessons.nth(i).click();
    await expect(page.locator('#lessonModal')).toBeVisible();
    await page.waitForTimeout(500);
    found = await page.locator('#lessonModal .bu-mail').isVisible();
    if (!found) {
      await page.locator('#lessonModal').getByRole('button', { name: 'Schließen' }).click();
      await expect(page.locator('#lessonModal')).toBeHidden();
    }
  }
  test.skip(!found, 'Clarke has no lesson today (weekend or holiday)');
  await page.locator('#lessonModal .bu-mail').click();
  const modal = page.locator('#mailModal');
  await expect(modal).toBeVisible();
  return modal;
}

test('Mails aus dem Unterricht: Lehrkraft sieht die Mail vor dem Senden', async ({ page }, testInfo) => {
  await login(page, ACCOUNTS.admin);
  const modal = await openMailDialog(page);
  // the reasons as a list with a dot in each one's colour; the button then
  // shows the reason with its dot
  const reasonButton = modal.locator('#bu_mail_reason');
  await expect(reasonButton).toContainText('Grund auswählen');
  await reasonButton.click();
  const homework = modal.locator('.mail-reason-item[data-reason="homework"]');
  await expect(homework).toBeVisible();
  expect(await homework.locator('.mail-reason-dot').evaluate((e) => getComputedStyle(e).backgroundColor)).toBe('rgb(250, 170, 33)');
  await homework.click();
  await expect(reasonButton).toContainText('Hausaufgaben fehlen');
  await expect(modal.locator('#ti_mail_reason')).toHaveValue('homework');
  expect(await reasonButton.locator('.mail-reason-dot').evaluate((e) => getComputedStyle(e).backgroundColor)).toBe('rgb(250, 170, 33)');
  const preview = modal.getByTestId('mail-preview');
  // folded on phones (one line, the send buttons stay close), open on
  // larger screens; the choice is remembered
  const section = modal.locator('#mail_preview_section');
  const phone = testInfo.project.name === 'mobile';
  await expect(section).toBeVisible();
  if (phone) {
    await expect(preview).toBeHidden();
    await section.locator('summary').click();
  }
  await expect(preview).toBeVisible();
  await expect(modal.locator('#mail_preview_subject')).toContainText('Fehlende Hausaufgaben im Fach');
  await modal.locator('#ti_mail_details').fill('S. 12');
  await expect(preview).toContainText('(S. 12).');
  await expect(modal.locator('#mail_preview_body p').last()).toContainText('Scott Clarke');
  // another student of the lesson
  const students = modal.locator('#ti_mail_preview_sus option');
  if ((await students.count()) > 1) {
    const second = await students.nth(1).textContent();
    await modal.locator('#ti_mail_preview_sus').selectOption({ index: 1 });
    await expect(preview).toContainText(second!.split(' ')[0]);
  }
  await modal.locator('#ti_mail_reason').selectOption('');
  await expect(section).toBeHidden();
  if (phone) {
    // opened once, it stays open
    await page.reload();
    expect(await page.evaluate(() => localStorage.getItem('mail_preview_open'))).toBe('true');
  }
});

// Several students at once: the teacher picks them and sends with one
// button – either with one note for all (the default, as before) or with a
// comment for each student, never both. Sending queues the mails (the mail
// bot sends them 10 minutes later, it is not part of the test stack); until
// then the teacher can cancel each.
test('Mails aus dem Unterricht: Lehrkraft schickt mehreren Eltern je einen eigenen Kommentar', async ({ page, newUserPage }, testInfo) => {
  // desktop and mobile run at the same time: each with a reason of its own
  const [reason, label] = testInfo.project.name === 'mobile' ? ['late', 'Verspätung'] : ['praise', 'Besonderes Lob'];
  await login(page, ACCOUNTS.admin);
  const modal = await openMailDialog(page);
  const table = modal.locator('#div_email_sus_table');
  const picks = table.locator('.ti-mail-pick');
  test.skip((await picks.count()) < 2, 'lesson with fewer than two students');
  const send = modal.locator('#bu_send_lesson_mails');
  // without a reason nothing can be picked or sent
  await expect(send).toBeDisabled();
  await expect(picks.first()).toBeDisabled();
  await modal.locator('#ti_mail_reason').selectOption(reason);
  await expect(send).toBeDisabled();

  const rows = table.locator('tr', { has: page.locator('.ti-mail-pick') });
  const firstName = (row: number) => rows.nth(row).locator('.mail-sus-pick span').textContent().then((t) => t!.split(', ')[1]);
  const first = await firstName(0);
  const second = await firstName(1);
  const preview = modal.getByTestId('mail-preview');
  const section = modal.locator('#mail_preview_section');
  if (!(await section.evaluate((d) => (d as HTMLDetailsElement).open))) await section.locator('summary').click();

  // one note for all: no comment fields
  await expect(modal.locator('#ti_mail_note_mode_common')).toBeChecked();
  await modal.locator('#ti_mail_details').fill('Sitzplan');
  await picks.nth(0).check();
  await picks.nth(1).check();
  await expect(send).toHaveText('An 2 Eltern senden');
  await expect(rows.nth(0).locator('.ti-mail-comment')).toBeHidden();
  await modal.locator('#ti_mail_preview_sus').selectOption({ index: 0 });
  await expect(preview).toContainText('(Sitzplan)');

  // a comment for each: the note goes away, the picked students get a field
  await modal.locator('#ti_mail_note_mode_individual').check();
  await expect(modal.locator('#ti_mail_details')).toBeHidden();
  await expect(rows.nth(0).locator('.ti-mail-comment')).toBeVisible();
  await expect(rows.nth(2).locator('.ti-mail-comment')).toBeHidden();
  await rows.nth(0).locator('.ti-mail-comment').fill('hat sich umgesetzt');
  await expect(preview).toContainText('(hat sich umgesetzt)');
  // the mail for this student, right below the field, when asked for
  const studentMail = rows.nth(0).getByTestId('student-mail-preview');
  await expect(studentMail).toBeHidden();
  await rows.nth(0).locator('.mail-sus-preview summary').click();
  const firstText = rows.nth(0).locator('.ti-mail-text');
  await expect(firstText).toHaveValue(new RegExp(`${first} `));
  await expect(firstText).toHaveValue(/\(hat sich umgesetzt\)/);
  // folded, the comment stays and shows next to the name; open again
  const toggle = rows.nth(0).locator('.bu-mail-comment-toggle');
  await toggle.click();
  await expect(rows.nth(0).locator('.ti-mail-comment')).toBeHidden();
  await expect(rows.nth(0).locator('.mail-sus-comment-short')).toHaveText('hat sich umgesetzt');
  await expect(rows.nth(1).locator('.ti-mail-comment')).toBeVisible();
  await toggle.click();
  await expect(rows.nth(0).locator('.ti-mail-comment')).toHaveValue('hat sich umgesetzt');
  await expect(rows.nth(0).locator('.mail-sus-comment-short')).toBeHidden();
  await expect(preview).not.toContainText('Sitzplan');
  // the text of one student's mail, changed right there
  await rows.nth(1).locator('.mail-sus-preview summary').click();
  const secondText = rows.nth(1).locator('.ti-mail-text');
  await expect(secondText).toHaveValue(new RegExp(second));
  await secondText.fill(`${await secondText.inputValue()}\n\nEin Satz nur für ${second}.`);
  await expect(rows.nth(1).locator('.mail-text-edited')).toBeVisible();
  // a comment no longer goes into a changed text
  await rows.nth(1).locator('.ti-mail-comment').fill('egal');
  await page.waitForTimeout(600);
  await expect(secondText).not.toHaveValue(/egal/);

  await send.click();
  const pendingFirst = table.locator('tr', { hasText: `»${label}« (${first})` });
  const pendingSecond = table.locator('tr', { hasText: `»${label}« (${second})` });
  await expect(pendingFirst).toContainText('wird um');
  // the summary: the reason's colour before it
  await expect(pendingFirst.locator('.mail-reason-dot')).toHaveCount(1);
  expect(await pendingFirst.locator('.mail-reason-dot').evaluate((e) => getComputedStyle(e).backgroundColor)).not.toBe('rgba(0, 0, 0, 0)');
  await expect(pendingFirst).toContainText('hat sich umgesetzt');
  await expect(pendingSecond).toContainText('wird um');
  await expect(pendingSecond).not.toContainText('umgesetzt');
  // the whole mail, only when asked for
  const queued = pendingFirst.getByTestId('queued-mail');
  await expect(queued).toBeHidden();
  await pendingFirst.getByText('Mail ansehen').click();
  await expect(queued).toContainText('(hat sich umgesetzt)');
  await expect(queued).toContainText(first);
  await pendingSecond.getByText('Mail ansehen').click();
  await expect(pendingSecond.getByTestId('queued-mail')).toContainText(`Ein Satz nur für ${second}.`);
  // only for the person who sent it
  const tag = await page.evaluate((name) => Object.values((window as any).pending_mail_data).flat()
    .find((x: any) => x.comment === name)!.tag, 'hat sich umgesetzt');
  const other = await newUserPage();
  await login(other, ACCOUNTS.teacher);
  expect((await other.request.post('/api/preview_queued_email', { data: { tag } })).status()).not.toBe(200);
  // sent: unpicked, and one mail per reason and student
  await expect(send).toBeDisabled();
  await expect(picks.nth(0)).not.toBeChecked();
  await expect(picks.nth(0)).toBeDisabled();
  await pendingFirst.getByRole('button', { name: 'Abbrechen' }).click();
  await pendingSecond.getByRole('button', { name: 'Abbrechen' }).click();
  await expect(pendingFirst).toHaveCount(0);
  await expect(pendingSecond).toHaveCount(0);
  await expect(picks.nth(0)).toBeEnabled();
});

// Own templates: an admin adds a reason. It starts as a test (only admins see
// it, the mail goes to the sender alone), then is switched on for everyone
// and finally hidden again.
test('Mails aus dem Unterricht: eigene Vorlage anlegen, testen, freischalten, ausblenden', async ({ page, newUserPage }, testInfo) => {
  // unique per project and run: desktop and mobile share the database
  const name = `Sportzeug fehlt ${testInfo.project.name} ${Date.now()}`;
  await login(page, ACCOUNTS.admin);
  await page.goto('/unterrichtsmails');
  await page.locator('#bu_new_lesson_mail').click();
  await expect(page.locator('#lesson_mail_status')).toHaveText('Neue Vorlage – noch nicht gespeichert');
  await expect(page.locator('#ti_lesson_mail_status')).toBeDisabled();
  await expect(page.locator('#bu_reset_lesson_mail')).toBeHidden();
  // a name is needed
  await page.locator('#ti_lesson_mail_subject').fill('Sportzeug fehlt im Fach {Fach}');
  await expect(page.locator('#lesson_mail_errors')).toContainText('Der Name ist leer.');
  await expect(page.locator('#bu_save_lesson_mail')).toBeDisabled();
  await page.locator('#ti_lesson_mail_label').fill(name);
  await page.locator('#ti_lesson_mail_note_hint').fill('Turnbeutel');
  await page.locator('#ti_lesson_mail_cc_klassenleitung').check();
  // the colour from the Cling palette, behind a button: a new one starts
  // with »Golf«, the menu offers the swatches, a pick closes it
  const colour = page.locator('#bu_lesson_mail_color');
  await expect(colour).toContainText('Golf');
  await expect(page.locator('.lesson-mail-swatches')).toBeHidden();
  await colour.click();
  await expect(page.locator('.lesson-mail-swatch[aria-label="Golf"]')).toHaveAttribute('aria-checked', 'true');
  await page.locator('.lesson-mail-swatch[aria-label="Gras"]').click();
  await expect(page.locator('.lesson-mail-swatches')).toBeHidden();
  await expect(colour).toContainText('Gras');
  await expect(page.locator('.lesson-mail-swatch[aria-label="Gras"]')).toHaveAttribute('aria-checked', 'true');
  // the button shows the colour, not its name (that only for screen readers)
  expect(await colour.locator('.lesson-mail-color-current').evaluate((e) => getComputedStyle(e).backgroundColor)).toBe('rgb(74, 160, 63)');
  await expect(colour.locator('.lesson-mail-color-name')).toHaveClass(/sr-only/);
  await expect(page.locator('.lesson-mail-swatch[aria-label="Golf"]')).toHaveAttribute('aria-checked', 'false');
  await page.locator('#ti_lesson_mail_body').fill('Liebe Eltern,\n\n{Vorname} hatte heute kein Sportzeug dabei{Notiz}.\n\nViele Grüße\n{Lehrkraft}');
  await expect(page.locator('#lesson_mail_preview_body')).toContainText('Max hatte heute kein Sportzeug dabei');
  await page.locator('#bu_save_lesson_mail').click();
  await expect(page.locator('#lesson_mail_status')).toContainText('Eigene Vorlage, Test');
  const option = page.locator('#ti_lesson_mail_reason option', { hasText: name });
  await expect(option).toHaveText(`${name} (Test)`);
  const reason = (await option.getAttribute('value'))!;
  expect(reason).toMatch(/^eigen_/);
  // saved with its colour
  await page.reload();
  await page.locator('#ti_lesson_mail_reason').selectOption(reason);
  await expect(page.locator('#bu_lesson_mail_color')).toContainText('Gras');
  // the reason's colour as a dot in front of it, in the button and in the
  // list before every reason; choosing from the list shows that reason
  const reasonButton = page.locator('#bu_lesson_mail_reason');
  await expect(reasonButton).toContainText(name);
  expect(await reasonButton.locator('.lesson-mail-dot').evaluate((e) => getComputedStyle(e).backgroundColor)).toBe('rgb(74, 160, 63)');
  await reasonButton.click();
  const material = page.locator('.lesson-mail-reason-item[data-reason="material"]');
  await expect(material).toBeVisible();
  expect(await material.locator('.lesson-mail-dot').evaluate((e) => getComputedStyle(e).backgroundColor)).toBe('rgb(250, 211, 28)');
  await material.click();
  await expect(reasonButton).toContainText('Material fehlt');
  await expect(page.locator('#ti_lesson_mail_label')).toHaveValue('Material fehlt');
  await page.locator('#ti_lesson_mail_reason').selectOption(reason);
  await expect(page.locator('.lesson-mail-swatch[aria-label="Gras"]')).toHaveAttribute('aria-checked', 'true');

  // names are unique
  const twice = await page.request.post('/api/create_lesson_mail_template', {
    data: { label: name, color: '#143b86', sender: 'teachers', cc_klassenleitung: false, note_hint: '', subject: 'x', body: 'y' },
  });
  expect((await twice.json()).errors).toContain(`Eine Vorlage »${name}« gibt es schon.`);

  const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
  const mail = { email: ACCOUNTS.schueler, reason, details: '', lesson_key: 'Ma_5a', lesson_offset: 0, datum: today };
  const send = async (p: Page) => p.request.post('/api/send_email', { data: mail });
  const cancel = async (p: Page, tag: string) =>
    expect((await p.request.post('/api/cancel_email', { data: { tag } })).status()).toBe(200);

  // in the test state: an admin's mail is marked as a test …
  let response = await send(page);
  expect(response.status()).toBe(200);
  let entry = (await response.json()).entry;
  expect(entry.test).toBe(true);
  await cancel(page, entry.tag);
  // … other teachers neither see nor send it
  const teacher = await newUserPage();
  await login(teacher, ACCOUNTS.teacher);
  expect((await send(teacher)).status()).not.toBe(200);
  expect((await teacher.request.post('/api/preview_lesson_mail', {
    data: { email: ACCOUNTS.schueler, reason, details: '', lesson_key: 'Ma_5a' },
  })).status()).not.toBe(200);
  await teacher.goto('/');
  await expect(teacher.locator(`#ti_mail_reason option[value="${reason}"]`)).toHaveCount(0);

  // switched on: for everyone, real mails
  await page.locator('#ti_lesson_mail_status').selectOption('active');
  await page.locator('#bu_save_lesson_mail').click();
  await expect(dashboardDialog(page)).toContainText('Ab jetzt sehen alle Lehrkräfte');
  await dashboardDialog(page).getByRole('button', { name: 'Freischalten' }).click();
  await expect(page.locator('#lesson_mail_status')).toContainText('Eigene Vorlage, Aktiv');
  await expect(option).toHaveText(name);
  response = await send(page);
  entry = (await response.json()).entry;
  expect(entry.test).toBe(false);
  await cancel(page, entry.tag);
  response = await send(teacher);
  expect(response.status()).toBe(200);
  await cancel(teacher, (await response.json()).entry.tag);
  await teacher.goto('/');
  await expect(teacher.locator(`#ti_mail_reason option[value="${reason}"]`)).toHaveText(name);
  await expect(teacher.locator(`#ti_mail_reason option[value="${reason}"]`)).toHaveAttribute('data-note-hint', 'Turnbeutel');

  // the rules are in the database: sent by the Otium, teachers see it greyed out
  await page.locator('#ti_lesson_mail_sender').selectOption('otium');
  await page.locator('#bu_save_lesson_mail').click();
  await expect(page.locator('#bu_save_lesson_mail')).toBeDisabled();
  await expect(page.locator('#lesson_mail_status')).not.toContainText('nicht gespeichert');
  expect((await send(teacher)).status()).not.toBe(200);
  await teacher.goto('/');
  await expect(teacher.locator(`#ti_mail_reason option[value="${reason}"]`)).toBeDisabled();
  await expect(teacher.locator(`#ti_mail_reason option[value="${reason}"]`)).toHaveText(`${name} – schickt jetzt das Otium`);
  await page.reload();
  await page.locator('#ti_lesson_mail_reason').selectOption(reason);
  await expect(page.locator('#ti_lesson_mail_sender')).toHaveValue('otium');
  await expect(page.locator('#ti_lesson_mail_cc_klassenleitung')).toBeChecked();

  // hidden: nobody sends it any more
  await page.locator('#ti_lesson_mail_status').selectOption('hidden');
  await page.locator('#bu_save_lesson_mail').click();
  await expect(option).toHaveText(`${name} (Ausgeblendet)`);
  expect((await send(page)).status()).not.toBe(200);
  expect((await send(teacher)).status()).not.toBe(200);
});

// The mail dialog in the timetable: an admin sends a test mail, marked as such.
test('Mails aus dem Unterricht: Testvorlage im Mail-Dialog', async ({ page }, testInfo) => {
  const name = `Probe ${testInfo.project.name} ${Date.now()}`;
  await login(page, ACCOUNTS.admin);
  const created = await page.request.post('/api/create_lesson_mail_template', {
    data: { label: name, color: '#143b86', sender: 'teachers', cc_klassenleitung: false, note_hint: '', subject: 'Probe im Fach {Fach}', body: 'Liebe Eltern,\n\n{Vorname} war heute da.\n\n{Lehrkraft}' },
  });
  const reason = (await created.json()).reason;
  expect(reason).toMatch(/^eigen_/);
  const modal = await openMailDialog(page);
  const notice = modal.getByTestId('mail-test-notice');
  await expect(notice).toBeHidden();
  await modal.locator('#ti_mail_reason').selectOption(reason);
  await expect(notice).toBeVisible();
  await expect(modal.locator('#mail_preview_subject')).toContainText('Probe im Fach');
  await modal.locator('#div_email_sus_table .ti-mail-pick').first().check();
  await modal.locator('#bu_send_lesson_mails').click();
  const pending = modal.locator('#div_email_sus_table tr', { hasText: `»${name}«` });
  await expect(pending).toContainText(`Test, nur an ${ACCOUNTS.admin}`);
  // test mails go out right away (the mail bot is not part of the test stack)
  await expect(notice).toContainText(ACCOUNTS.admin);
  const rules = { label: name, color: '#143b86', sender: 'teachers', cc_klassenleitung: false, note_hint: '', subject: 'Probe', body: 'Probe' };

  // switched on, the same student can get the real mail: a test mail does
  // not count as the one mail per reason and student
  expect((await page.request.post('/api/save_lesson_mail_template', { data: { reason, status: 'active', ...rules } })).status()).toBe(200);
  const modal2 = await openMailDialog(page);
  await modal2.locator('#ti_mail_reason').selectOption(reason);
  const firstPick = modal2.locator('#div_email_sus_table .ti-mail-pick').first();
  await expect(firstPick).toBeEnabled();
  await firstPick.check();
  await modal2.locator('#bu_send_lesson_mails').click();
  const rows = modal2.locator('#div_email_sus_table tr', { hasText: `»${name}«` });
  await expect(rows).toHaveCount(2);
  await expect(rows.filter({ hasNotText: 'Test, nur an' })).toContainText('wird um');
  // the real one does count
  await expect(firstPick).toBeDisabled();
  // one after the other: each row has to be gone before the next click
  for (let left = 2; left > 0; left--) {
    await rows.first().getByRole('button', { name: 'Abbrechen' }).click();
    await expect(rows).toHaveCount(left - 1);
  }
  await expect(rows).toHaveCount(0);
  await modal2.locator('#ti_mail_reason').selectOption('praise');
  await expect(notice).toBeHidden();
  // tidy up: out of the timetable
  const save = await page.request.post('/api/save_lesson_mail_template', { data: { reason, status: 'hidden', ...rules } });
  expect(save.status()).toBe(200);
});

test('Mails aus dem Unterricht: eigene Vorlagen legen nur Admins an', async ({ page }) => {
  await login(page, ACCOUNTS.teacher);
  expect((await page.request.post('/api/create_lesson_mail_template', {
    data: { label: 'Darf nicht', color: '#143b86', sender: 'teachers', cc_klassenleitung: false, note_hint: '', subject: 'x', body: 'y' },
  })).status()).not.toBe(200);
  // unknown reasons are refused when sending
  const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
  expect((await page.request.post('/api/send_email', {
    data: { email: ACCOUNTS.schueler, reason: 'gibt_es_nicht', details: '', lesson_key: 'Ma_5a', lesson_offset: 0, datum: today },
  })).status()).not.toBe(200);
});

// Class teachers write to the parents of their class without a lesson, from
// the class page (Lerngruppen → Klasse): same dialog, {Fach} is
// »Klassenleitung«. Clarke leads 5a, Torstenson does not.
test('Mails aus dem Unterricht: Klassenleitung schreibt ohne Stunde', async ({ page, newUserPage }, testInfo) => {
  // desktop and mobile run at the same time: each with a reason of its own
  const [reason, label] = testInfo.project.name === 'mobile' ? ['material', 'Material fehlt'] : ['homework', 'Hausaufgaben fehlen'];
  await login(page, ACCOUNTS.admin);
  await page.goto('/directory/5a');
  await page.getByRole('link', { name: 'Mail an Eltern schicken' }).first().click();
  await expect(page).toHaveURL(/\/klassenmail\/5a$/);
  const modal = page.locator('#mailModal');
  await expect(modal).toBeVisible();
  await modal.locator('#ti_mail_reason').selectOption(reason);
  // the first student without such a mail today (an aborted run may have
  // left one: one mail per reason and student)
  const free = modal.locator('.mail-sus-pick', { has: page.locator('.ti-mail-pick:not([disabled])') }).first();
  const pick = free.locator('.ti-mail-pick');
  const name = (await free.locator('span').textContent())!.split(', ')[1];
  await pick.check();
  await modal.locator('#bu_send_lesson_mails').click();
  const pending = modal.locator('#div_email_sus_table tr', { hasText: `»${label}« (${name})` });
  await expect(pending).toContainText('wird um');
  await pending.getByText('Mail ansehen').click();
  await expect(pending.getByTestId('queued-mail')).toContainText('im Fach Klassenleitung');
  // the overview of the class's mails: each mail with the day it goes out
  // (the next day when sent just before midnight)
  const day = (offset: number) => {
    const [, mm, dd] = new Date(Date.now() + offset).toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' }).split('-');
    return `KL ${dd}.${mm}.`;
  };
  const overview = await page.context().newPage();
  await overview.goto('/email_overview/5a');
  const row = overview.locator('tr', { hasText: name });
  await expect(row.locator('.badge', { hasText: /^KL \d\d\.\d\d\.$/ }).first()).toBeVisible();
  expect([day(0), day(24 * 3600 * 1000)]).toContain((await row.locator('.badge', { hasText: /^KL / }).last().textContent())!.trim());
  await overview.close();
  // reopened, the mail of today is still listed
  await page.reload();
  await expect(modal.locator('#div_email_sus_table tr', { hasText: `»${label}« (${name})` })).toContainText('wird um');
  await modal.locator('#div_email_sus_table tr', { hasText: `»${label}« (${name})` }).getByRole('button', { name: 'Abbrechen' }).click();
  await expect(modal.locator('#div_email_sus_table tr', { hasText: `»${label}« (${name})` })).toHaveCount(0);

  // not the class teacher: no page, no mail
  const other = await newUserPage();
  await login(other, ACCOUNTS.teacher);
  await other.goto('/klassenmail/5a');
  await expect(other).not.toHaveURL(/klassenmail/);
  const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
  expect((await other.request.post('/api/send_email', {
    data: { email: ACCOUNTS.schueler, reason: 'praise', details: '', lesson_key: '_klassenleitung_5a', lesson_offset: 0, datum: today },
  })).status()).not.toBe(200);
  expect((await other.request.post('/api/preview_lesson_mail', {
    data: { email: ACCOUNTS.schueler, reason: 'praise', details: '', lesson_key: '_klassenleitung_5a' },
  })).status()).not.toBe(200);
});

// Mails also days after the lesson (not before it): {Datum} says »heute« on
// the lesson's day and »am Montag, 23.11.« later; the class's overview of
// sent mails shows each mail with its day.
test('Mails aus dem Unterricht: auch Tage nach der Stunde, mit Datum', async ({ page }, testInfo) => {
  await login(page, ACCOUNTS.admin);
  const berlin = (d: Date) => d.toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
  const today = berlin(new Date());
  const lastWeek = berlin(new Date(Date.now() - 7 * 24 * 3600 * 1000));
  const nextWeek = berlin(new Date(Date.now() + 7 * 24 * 3600 * 1000));
  const name = `Datum ${testInfo.project.name} ${Date.now()}`;
  const created = await page.request.post('/api/create_lesson_mail_template', {
    data: { label: name, color: '#143b86', sender: 'teachers', cc_klassenleitung: false, note_hint: '', subject: 'Probe', body: '{Vorname} hat {Datum} gefehlt.' },
  });
  const reason = (await created.json()).reason;
  const preview = async (datum: string) => (await (await page.request.post('/api/preview_lesson_mail', {
    data: { email: ACCOUNTS.schueler, reason, details: '', lesson_key: 'Ma_5a', datum },
  })).json()).text;
  expect(await preview(today)).toBe('Max hat heute gefehlt.');
  const [, m, d] = lastWeek.split('-');
  const later = await preview(lastWeek);
  expect(later.startsWith('Max hat am ')).toBe(true);
  expect(later.endsWith(`, ${d}.${m}. gefehlt.`)).toBe(true);

  // the lesson of last week still takes a mail, one next week not
  const send = (datum: string) => page.request.post('/api/send_email', {
    data: { email: ACCOUNTS.schueler, reason, details: '', lesson_key: 'Ma_5a', lesson_offset: 0, datum },
  });
  const sent = await send(lastWeek);
  expect(sent.status()).toBe(200);
  const tag = (await sent.json()).entry.tag;
  const queued = await (await page.request.post('/api/preview_queued_email', { data: { tag } })).json();
  expect(queued.html).toContain(`am `);
  expect(queued.html).toContain(`${d}.${m}.`);
  expect((await send(nextWeek)).status()).not.toBe(200);
  expect((await page.request.post('/api/cancel_email', { data: { tag } })).status()).toBe(200);

  // in the timetable: the mail button on a lesson of last week
  await page.goto('/');
  await showDayInTimetable(page, new Date(`${lastWeek}T12:00:00`)).catch(() => {});
  const lessons = page.locator(`td.fc-timegrid-col[data-date="${lastWeek}"] .fc-event`);
  let found = false;
  for (let i = 0; i < (await lessons.count()) && !found; i++) {
    await lessons.nth(i).click();
    await expect(page.locator('#lessonModal')).toBeVisible();
    await page.waitForTimeout(500);
    found = await page.locator('#lessonModal .bu-mail').isVisible();
    if (!found) {
      await page.locator('#lessonModal').getByRole('button', { name: 'Schließen' }).click();
      await expect(page.locator('#lessonModal')).toBeHidden();
    }
  }
  test.skip(!found, 'Clarke had no lesson a week ago');
  expect(found).toBe(true);

  // tidy up
  await page.request.post('/api/save_lesson_mail_template', {
    data: { reason, label: name, color: '#143b86', status: 'hidden', sender: 'teachers', cc_klassenleitung: false, note_hint: '', subject: 'Probe', body: 'Probe' },
  });
});

// The class's overview of sent mails outlines what came in since one last
// looked (reloads within half an hour are the same visit); one's own mails
// are not new to oneself.
test('Mails aus dem Unterricht: Übersicht zeigt neue Mails seit dem letzten Besuch', async ({ page, newUserPage }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto('/email_overview/5a');
  const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
  const colleague = await newUserPage();
  await login(colleague, ACCOUNTS.teacher);
  const sent = await colleague.request.post('/api/send_email', {
    data: { email: ACCOUNTS.schueler, reason: 'praise', details: 'Vortrag', comment: 'sehr gut vorbereitet', text: 'Liebe Eltern,\n\nder Vortrag war klasse.', lesson_key: 'Ma_5a', lesson_offset: 0, datum: today },
  });
  expect(sent.status()).toBe(200);
  const tag = (await sent.json()).entry.tag;
  try {
    await page.reload();
    await expect(page.getByTestId('mail-overview-new')).toContainText('seit deinem letzten Besuch');
    const row = page.locator('tr', { hasText: 'Max Mustermann' });
    await expect(row.locator('.badge[data-new="1"]').first()).toBeVisible();
    await expect(row.locator('.badge[data-new="1"]').first()).toHaveAttribute('title', /Besonderes Lob.*\(neu\)/);
    // what the teacher wrote, in the same hint
    await expect(row.locator('.badge[data-new="1"]').first()).toHaveAttribute('title', /Notiz: Vortrag\nKommentar: sehr gut vorbereitet\nEigener Text: Liebe Eltern, der Vortrag war klasse\./);
    // the last weeks in columns of their own, the newest on the right: a
    // mail of today is in the last one
    const weekHeads = page.locator('.mail-overview-table th.mail-overview-week');
    expect(await weekHeads.count()).toBeGreaterThan(0);
    await expect(weekHeads.last()).toHaveText(/^\d\d\.(\d\d\.)?–\d\d\.\d\d\.$/);
    await expect(row.locator('td').last().locator('.badge[data-new="1"]')).toHaveCount(1);
    // all mails in sight: the badges wrap in their month, nothing to scroll
    // sideways or cut off
    const table = page.locator('.mail-overview-table');
    expect(await table.evaluate((t) => t.parentElement!.scrollWidth <= t.parentElement!.clientWidth + 1)).toBe(true);
    expect(await row.locator('td').nth(1).evaluate((td) => getComputedStyle(td).whiteSpace)).not.toBe('nowrap');
  } finally {
    expect((await colleague.request.post('/api/cancel_email', { data: { tag } })).status()).toBe(200);
  }
});

// The Otium sends for any lesson, also a Vertretung the dashboard can't put
// into a course: such a lesson has a place of its own per class, day and
// lesson ('_vertretung_<klasse>'), only for the Otium and only for students
// of that class; {Fach} is »Vertretung« unless the Vertretungsplan says more.
test('Mails aus dem Unterricht: Otium schickt auch bei Vertretungsstunden', async ({ page, newUserPage }) => {
  await login(page, ROLE_ACCOUNTS.otium);
  const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
  const [y, m, d] = today.split('-').map((x) => parseInt(x, 10));
  const offset = Math.round((Date.UTC(y, m - 1, d) - Date.UTC(2000, 0, 1)) / 86400000) * 100 + 3;
  const mail = { email: ACCOUNTS.schueler, reason: 'disturbance_otium', details: 'Lärm', lesson_key: '_vertretung_5a', lesson_offset: 0, datum: today, stunde: 3 };

  const preview = await page.request.post('/api/preview_lesson_mail', { data: mail });
  expect(preview.status()).toBe(200);
  expect((await preview.json()).text).toContain('im Fach Vertretung ein derart ausgeprägtes Störverhalten (Lärm)');

  const sent = await page.request.post('/api/send_email', { data: mail });
  expect(sent.status()).toBe(200);
  const entry = (await sent.json()).entry;
  // the server sets the place: day and lesson
  expect(entry.lesson_offset).toBe(offset);
  const pending = await (await page.request.post('/api/get_pending_mails', { data: { lesson_key: '_vertretung_5a', lesson_offset: offset } })).json();
  expect(pending.results[ACCOUNTS.schueler].map((x: any) => x.tag)).toContain(entry.tag);
  expect((await page.request.post('/api/cancel_email', { data: { tag: entry.tag } })).status()).toBe(200);

  // only students of that class
  expect((await page.request.post('/api/send_email', { data: { ...mail, email: ACCOUNTS.schueler_oberstufe } })).status()).not.toBe(200);
  // only the Otium
  const teacher = await newUserPage();
  await login(teacher, ACCOUNTS.teacher);
  expect((await teacher.request.post('/api/send_email', { data: { ...mail, reason: 'praise' } })).status()).not.toBe(200);
  // a lesson with a course as before
  const regular = await page.request.post('/api/send_email', { data: { ...mail, lesson_key: 'Ma_5a', lesson_offset: 0 } });
  expect(regular.status()).toBe(200);
  expect((await page.request.post('/api/cancel_email', { data: { tag: (await regular.json()).entry.tag } })).status()).toBe(200);
});

// »Kopie an mich«: a class teacher decides for their own class whether they
// get a copy when others write to the parents (all reasons or some). The
// sender is told who gets one and can say »Diesmal nicht«. Clarke leads 5a,
// Torstenson does not. desktop and mobile share the setting: serial.
test.describe('Kopie an mich', () => {
  test.describe.configure({ mode: 'serial' });
  test('Mails aus dem Unterricht: Klassenleitung wählt Kopien, die Lehrkraft sieht es', async ({ page, newUserPage }, testInfo) => {
    test.skip(testInfo.project.name === 'mobile', 'one setting for both projects');
    await login(page, ACCOUNTS.admin);
    // a clean start, also after an earlier run on the same stack
    expect((await page.request.post('/api/save_class_mail_copy', { data: { klasse: '5a', mode: 'none', reasons: [] } })).status()).toBe(200);
    await page.goto('/directory/5a');
    // one quiet line on the class page, the boxes only after »ändern«
    const copy = page.getByTestId('class-copy');
    await expect(copy).toContainText('Kopie an mich: keine');
    await expect(copy.locator('.class-copy-picks')).toBeHidden();
    await copy.getByRole('button', { name: 'ändern' }).click();
    await expect(copy.getByRole('button', { name: 'fertig' })).toHaveAttribute('aria-expanded', 'true');
    // a reason every class teacher gets anyway: ticked, not to change
    await expect(copy.locator(".ti-class-copy-reason[value='disturbance_otium']")).toBeChecked();
    await expect(copy.locator(".ti-class-copy-reason[value='disturbance_otium']")).toBeDisabled();
    await copy.locator(".ti-class-copy-reason[value='homework']").check();
    await expect(copy.locator('.class-copy-saved')).toHaveText('gespeichert');
    await copy.getByRole('button', { name: 'fertig' }).click();
    await expect(copy).toContainText('Kopie an mich: Hausaufgaben fehlen');
    await expect(copy.locator('.class-copy-picks')).toBeHidden();
    await page.reload();
    await expect(copy).toContainText('Kopie an mich: Hausaufgaben fehlen');

    const teacher = await newUserPage();
    await login(teacher, ACCOUNTS.teacher);
    // the hint in the dialog: who gets a copy for which reason
    const copies = async (reason: string) => (await (await teacher.request.post('/api/lesson_mail_copies', {
      data: { emails: [ACCOUNTS.schueler], reason },
    })).json()).copies;
    expect((await copies('homework')).map((x: any) => x.name).join()).toContain('Clarke');
    expect(await copies('praise')).toEqual([]);
    // sent: Clarke in copy – unless »Diesmal nicht«
    const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
    const mail = { email: ACCOUNTS.schueler, reason: 'homework', details: '', lesson_key: 'Ma_5a', lesson_offset: 0, datum: today };
    const sent = await (await teacher.request.post('/api/send_email', { data: mail })).json();
    expect(sent.entry.class_copies.join()).toContain('Clarke');
    const not = await (await teacher.request.post('/api/send_email', { data: { ...mail, no_class_copy: true } })).json();
    expect(not.entry.class_copies).toEqual([]);
    for (const tag of [sent.entry.tag, not.entry.tag]) {
      expect((await teacher.request.post('/api/cancel_email', { data: { tag } })).status()).toBe(200);
    }
    // the sender is not sent a copy of their own: Clarke writes himself
    expect((await (await page.request.post('/api/lesson_mail_copies', { data: { emails: [ACCOUNTS.schueler], reason: 'homework' } })).json()).copies).toEqual([]);
    // only the class teacher sets it
    expect((await teacher.request.post('/api/save_class_mail_copy', { data: { klasse: '5a', mode: 'all', reasons: [] } })).status()).not.toBe(200);
    await teacher.goto('/directory/5a');
    await expect(teacher.getByTestId('class-copy')).toHaveCount(0);

    // back to none
    await copy.getByRole('button', { name: 'ändern' }).click();
    await copy.locator(".ti-class-copy-reason[value='homework']").uncheck();
    await expect(copy.locator('.class-copy-saved')).toHaveText('gespeichert');
    await copy.getByRole('button', { name: 'fertig' }).click();
    await expect(copy).toContainText('Kopie an mich: keine');
    expect(await copies('homework')).toEqual([]);
  });
});

// »Nur Kommentar je Kind« (e.g. »Lernverhalten«): the dialog offers no note
// for all, Send waits until every picked student has a comment, and the
// server refuses a note for all and a mail without comment.
test('Mails aus dem Unterricht: Anlass nur mit Kommentar je Kind', async ({ page }, testInfo) => {
  const name = `Lernverhalten ${testInfo.project.name} ${Date.now()}`;
  await login(page, ACCOUNTS.admin);
  const rules = { label: name, color: '#143b86', sender: 'teachers', cc_klassenleitung: false, note_hint: '', note_mode: 'individual', subject: 'Lernverhalten', body: '{Vorname}: {Notiz}' };
  const created = await page.request.post('/api/create_lesson_mail_template', { data: rules });
  expect(created.status()).toBe(200);
  const reason = (await created.json()).reason;
  // shown in the editor
  await page.goto('/unterrichtsmails');
  await page.locator('#ti_lesson_mail_reason').selectOption(reason);
  await expect(page.locator('#ti_lesson_mail_note_mode')).toHaveValue('individual');
  await page.locator('#ti_lesson_mail_reason').selectOption('material');
  await expect(page.locator('#ti_lesson_mail_note_mode')).toHaveValue('choice');

  // the dialog (from the class page: works on any day)
  await page.goto('/klassenmail/5a');
  const modal = page.locator('#mailModal');
  await expect(modal).toBeVisible();
  await modal.locator('#ti_mail_reason').selectOption(reason);
  await expect(modal.locator('#mail_note_mode')).toBeHidden();
  await expect(modal.getByTestId('mail-individual-only')).toBeVisible();
  await expect(modal.locator('#mail_common_note_box')).toBeHidden();
  const send = modal.locator('#bu_send_lesson_mails');
  const picks = modal.locator('.mail-sus-pick', { has: page.locator('.ti-mail-pick:not([disabled])') });
  await picks.nth(0).locator('.ti-mail-pick').check();
  await picks.nth(1).locator('.ti-mail-pick').check();
  await expect(send).toBeDisabled();
  await expect(modal.getByTestId('mail-comment-missing')).toHaveText('Bei 2 Kindern fehlt noch der Kommentar.');
  const comments = modal.locator('.ti-mail-comment:visible');
  await comments.nth(0).fill('Arbeitet gut mit.');
  await expect(modal.getByTestId('mail-comment-missing')).toHaveText('Bei 1 Kind fehlt noch der Kommentar.');
  await expect(send).toBeDisabled();
  await comments.nth(1).fill('Stört oft.');
  await expect(modal.getByTestId('mail-comment-missing')).toBeHidden();
  await expect(send).toBeEnabled();
  // another reason: the choice is back, one note for all
  await modal.locator('#ti_mail_reason').selectOption('material');
  await expect(modal.locator('#mail_note_mode')).toBeVisible();
  await expect(modal.getByTestId('mail-individual-only')).toBeHidden();
  await expect(modal.locator('#ti_mail_note_mode_common')).toBeChecked();
  // where the teacher chooses, »Kommentar je Kind« needs no comment
  await modal.locator('#ti_mail_note_mode_individual').check();
  await expect(modal.locator('.ti-mail-pick:checked').first()).toBeVisible();
  await expect(modal.locator('.ti-mail-comment:visible').first()).toHaveValue('');
  await expect(modal.getByTestId('mail-comment-missing')).toBeHidden();
  await expect(send).toBeEnabled();

  // the server checks too
  const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Berlin' });
  const post = (extra: object) => page.request.post('/api/send_email', {
    data: { email: ACCOUNTS.schueler, reason, details: '', comment: '', lesson_key: '_klassenleitung_5a', lesson_offset: 0, datum: today, ...extra },
  });
  expect((await post({})).status()).not.toBe(200);
  expect((await post({ details: 'für alle', comment: 'Arbeitet gut mit.' })).status()).not.toBe(200);
  expect((await post({ comment: 'Arbeitet gut mit.' })).status()).toBe(200);

  // tidy up: out of the dialogs
  expect((await page.request.post('/api/save_lesson_mail_template', { data: { reason, status: 'hidden', ...rules } })).status()).toBe(200);
});
