import { test, expect, login, apiLogin, ACCOUNTS, ROLE_ACCOUNTS, dashboardDialog } from './fixtures';
import { request as playwrightRequest, Page, TestInfo } from '@playwright/test';

// Lern-Apps, phase 1 (include/lernapps.rb, doc/Lern-Apps.md »Ablauf«, step 4):
// a teacher registers an app once (/lernapps), the review (/lernapps_admin,
// role can_approve_lernapps – admins have it) returns it with a note or
// enables it, after which its address is set up by the host (hosts.txt);
// mails go to the maintainer and back to the teacher. A private repository
// gets a deploy key.
const MAILPIT = process.env.MAILPIT_URL || 'http://localhost:8126';
// the maintainer of the example configuration (credentials.template.rb)
const MAINTAINER = 'mueller@beispielschule.de';
// src/ruby/test/credentials.rb
const DOMAIN = 'apps.localhost'; // src/ruby/test/credentials.rb
const appUrl = (id: string) => `http://${id}.${DOMAIN}:8125/`; // scheme and port of WEB_ROOT

type MailpitMessage = { ID: string; Subject: string };

// a fresh id per test and project, so desktop and mobile never meet
function appId(testInfo: TestInfo, tag: string) {
  return `t${Date.now().toString(36)}-${testInfo.project.name === 'mobile' ? 'm' : 'd'}-${tag}`;
}

// the mails to `to` whose subject contains every part, once there are `count`
async function mails(to: string, parts: string[], count = 1) {
  const deadline = Date.now() + 15_000;
  while (Date.now() < deadline) {
    const { messages } = await (await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${to}"`)}`)).json();
    const found = ((messages || []) as MailpitMessage[]).filter((m) => parts.every((p) => m.Subject.includes(p)));
    if (found.length >= count) {
      return Promise.all(found.map(async (m) => (await fetch(`${MAILPIT}/api/v1/message/${m.ID}`)).json()));
    }
    await new Promise((resolve) => setTimeout(resolve, 250));
  }
  throw new Error(`fewer than ${count} mails to ${to} with ${parts.join(', ')}`);
}

type Form = {
  id?: string; title: string; repo: string; level: 0 | 1 | 2; private?: boolean;
  open?: boolean; purpose?: string; caps?: string[]; note?: string;
};

async function fillForm(page: Page, o: Form) {
  const m = page.locator('#lernappModal');
  await expect(m).toBeVisible();
  if (o.id !== undefined) await m.locator('#ti_lernapp_id').fill(o.id);
  await m.locator('#ti_lernapp_title').fill(o.title);
  await m.locator('#ti_lernapp_subject').selectOption('Musik');
  await m.locator('#ti_lernapp_repo').fill(o.repo);
  await m.locator(o.private ? '#ti_lernapp_repo_private' : '#ti_lernapp_repo_public').check();
  await m.locator(`#ti_lernapp_level_${o.level}`).check();
  if (o.level === 0) {
    if (o.open) await m.locator('#ti_lernapp_open').check(); else await m.locator('#ti_lernapp_open').uncheck();
  } else {
    await m.locator('#ti_lernapp_purpose').fill(o.purpose || 'Die App merkt sich, was du schon kannst.');
  }
  for (const c of ['microphone', 'camera', 'midi']) {
    const box = m.locator(`#ti_lernapp_cap_${c}`);
    if ((o.caps || []).includes(c)) await box.check(); else await box.uncheck();
  }
  await m.locator('#ti_lernapp_note').fill(o.note || '');
  await m.locator('#ti_lernapp_rights').check();
}

async function openForm(page: Page) {
  await page.locator('#bu_new_lernapp').click();
  await expect(page.locator('#lernappModal')).toBeVisible();
}

function ownRow(page: Page, id: string) {
  return page.locator(`#lernapps_list .pv-la-row[data-id="${id}"]`);
}

async function openOwn(page: Page, id: string) {
  await ownRow(page, id).locator('.pv-lrow-title').click();
  await expect(page.locator('#lernappInfoModal')).toBeVisible();
}

function reviewRow(page: Page, status: string, id: string) {
  return page.locator(`#lernapps_review_list section[data-status="${status}"] .pv-la-row[data-id="${id}"]`);
}

async function teacherPage(page: Page) {
  await login(page, ACCOUNTS.teacher);
  // »Meine Apps«: the registrations
  await page.goto('/lernapps#meine');
  await expect(page.locator('#bu_lernapps_tab_meine')).toHaveAttribute('aria-current', 'page');
}

test('Lern-App anmelden: Adresse und Repository werden geprüft, die Betreuung bekommt eine Mail, Zurückziehen', async ({ page }, testInfo) => {
  const id = appId(testInfo, 'intervalle');
  const title = `Intervalle ${id}`;
  await teacherPage(page);

  await openForm(page);
  const form = page.locator('#lernappModal');
  const status = form.locator('#lernapp_id_status');
  const idField = form.locator('#ti_lernapp_id');
  // the address while typing: lower case, checked by the server
  await idField.fill('ab');
  await expect(status).toContainText('mindestens 3 Zeichen');
  await idField.fill('www');
  await expect(status).toContainText('reserviert');
  await idField.fill('noten_lesen');
  await expect(status).toContainText('Kleinbuchstaben');
  await idField.fill('noten--lesen');
  await expect(status).toContainText('Zwei Bindestriche');
  await idField.fill('-noten');
  await expect(status).toContainText('beginnt und endet');
  await idField.fill(id.toUpperCase());
  await expect(idField).toHaveValue(id);
  await expect(status).toHaveText('Die Adresse ist frei.');
  await expect(form.locator('#lernapp_address')).toHaveText(`${id}.${DOMAIN}`);

  // a repository elsewhere, or without https: refused with a message
  await fillForm(page, { title, repo: 'https://example.com/lehrkraft/app', level: 1, caps: ['microphone'], note: 'Bitte bis Montag.' });
  await form.locator('#bu_save_lernapp').click();
  await expect(form.locator('#lernapp_form_error')).toContainText('Codeberg, GitHub oder GitLab');
  await form.locator('#ti_lernapp_repo').fill('http://codeberg.org/lehrkraft/app');
  await form.locator('#bu_save_lernapp').click();
  await expect(form.locator('#lernapp_form_error')).toContainText('https://');
  // a reserved address, also when sent
  await idField.fill('dashboard');
  await form.locator('#ti_lernapp_repo').fill(`https://codeberg.org/lehrkraft/${id}.git/`);
  await form.locator('#bu_save_lernapp').click();
  await expect(form.locator('#lernapp_form_error')).toContainText('reserviert');
  await expect(page.locator('#lernappModal')).toBeVisible();

  await idField.fill(id);
  await form.locator('#bu_save_lernapp').click();
  await expect(form).toBeHidden();
  const row = ownRow(page, id);
  await expect(row).toContainText(title);
  await expect(row).toHaveAttribute('data-status', 'angemeldet');
  // checked right away: this made-up repository can't be fetched
  await expect.poll(async () => {
    await page.reload();
    return row.getAttribute('data-stage');
  }, { timeout: 15000 }).toBe('holen_fehler');
  await expect(row.getByTestId('la_next_short')).toHaveText('Als Nächstes: Prüf das Repository, das Dashboard kann es nicht holen.');
  await expect(row).toContainText(`${id}.${DOMAIN}`);

  // the mail to the maintainer: every field, an answer goes to the teacher
  const [mail] = await mails(MAINTAINER, [`Lern-App angemeldet: ${title} (${id})`]);
  expect(mail.ReplyTo.map((a: { Address: string }) => a.Address)).toEqual([ACCOUNTS.teacher]);
  expect(mail.Text).toContain(`Adresse: ${appUrl(id)}`);
  expect(mail.Text).toContain(`Repository: https://codeberg.org/lehrkraft/${id} (öffentlich)`);
  expect(mail.Text).toContain('Fach: Musik');
  expect(mail.Text).toContain('Stufe 1: Lernstand im Dashboard');
  expect(mail.Text).toContain('Wozu gespeichert wird: Die App merkt sich, was du schon kannst.');
  expect(mail.Text).toContain('Berechtigungen: Mikrofon');
  expect(mail.Text).toContain('Notiz: Bitte bis Montag.');
  expect(mail.Text).toContain(`/lernapps_admin#${id}`);
  expect(mail.Text).not.toContain('Auch ohne Anmeldung offen');

  // the address is taken now: while typing and when sent
  await openForm(page);
  await idField.fill(id);
  await expect(status).toContainText('schon vergeben');
  await fillForm(page, { title: 'Noch einmal', repo: 'https://github.com/lehrkraft/app', level: 0 });
  await form.locator('#bu_save_lernapp').click();
  await expect(form.locator('#lernapp_form_error')).toContainText('schon vergeben');
  // closed: »Abbrechen« on larger screens, the sheet on phones (Escape for both)
  await page.keyboard.press('Escape');
  await expect(form).toBeHidden();

  // withdrawn: with a confirmation, then gone
  await openOwn(page, id);
  await page.locator('#bu_delete_lernapp').click();
  const dialog = dashboardDialog(page);
  await expect(dialog).toBeVisible();
  await expect(dialog).toContainText(title);
  await dialog.getByRole('button', { name: 'Zurückziehen' }).click();
  await expect(ownRow(page, id)).toHaveCount(0);
  await page.reload();
  await expect(ownRow(page, id)).toHaveCount(0);
});

test('Lern-App: zurückgegeben mit Anmerkung, geändert, wieder eingereicht und freigeschaltet', async ({ page, newUserPage }, testInfo) => {
  const id = appId(testInfo, 'kopfrechnen');
  const title = `Kopfrechnen ${id}`;
  await teacherPage(page);
  await openForm(page);
  await fillForm(page, { id, title, repo: `https://github.com/lehrkraft/${id}`, level: 0, open: true });
  await page.locator('#bu_save_lernapp').click();
  await expect(ownRow(page, id)).toHaveAttribute('data-status', 'angemeldet');
  const [registered] = await mails(MAINTAINER, [`Lern-App angemeldet: ${title} (${id})`]);
  expect(registered.Text).toContain('Auch ohne Anmeldung offen: ja');

  // the review: open ones first, everything in the dialog
  const admin = await newUserPage();
  await login(admin, ACCOUNTS.admin);
  await admin.goto('/lernapps_admin');
  const waiting = reviewRow(admin, 'angemeldet', id);
  await expect(waiting).toBeVisible();
  await waiting.locator('.pv-lrow-title').click();
  const review = admin.locator('#lernappReviewModal');
  await expect(review).toBeVisible();
  await expect(review.locator('[data-testid="la_fact_repo"]')).toContainText(`https://github.com/lehrkraft/${id}, öffentlich`);
  await expect(review.locator('[data-testid="la_fact_open"]')).toHaveText('ja');
  await expect(review.locator('[data-testid="la_fact_teacher"]')).toContainText(ACCOUNTS.teacher);
  // »Zurückgeben« needs a note
  await review.locator('#bu_return_lernapp').click();
  await expect(review.locator('#lernapp_review_error')).toBeVisible();
  await review.locator('#ti_lernapp_review_note').fill('Bitte die Lizenzangaben für die Klänge ergänzen.');
  await review.locator('#bu_return_lernapp').click();
  await expect(review).toBeHidden();
  await expect(reviewRow(admin, 'zurückgegeben', id)).toBeVisible();

  // the teacher: a mail with the note, the note on the page
  const [returned] = await mails(ACCOUNTS.teacher, [`Lern-App zurückgegeben: ${title} (${id})`]);
  expect(returned.Text).toContain('Bitte die Lizenzangaben für die Klänge ergänzen.');
  expect(returned.ReplyTo.map((a: { Address: string }) => a.Address)).toEqual([ACCOUNTS.admin]);
  await page.reload();
  await expect(ownRow(page, id)).toContainText('Zurückgegeben');
  await expect(ownRow(page, id)).toContainText('Bitte die Lizenzangaben für die Klänge ergänzen.');
  await openOwn(page, id);
  await expect(page.locator('[data-testid="la_review_note"]')).toContainText('Bitte die Lizenzangaben');

  // changed and sent again: waits again, the maintainer hears of it
  await page.locator('#bu_edit_lernapp').click();
  const form = page.locator('#lernappModal');
  await expect(form).toBeVisible();
  await expect(form.locator('#ti_lernapp_id')).toBeDisabled();
  await expect(form.locator('#ti_lernapp_title')).toHaveValue(title);
  await expect(form.locator('#ti_lernapp_open')).toBeChecked();
  const changed = `${title} neu`;
  await fillForm(page, { title: changed, repo: `https://github.com/lehrkraft/${id}`, level: 0, open: false, caps: ['midi'] });
  await expect(form.locator('#bu_save_lernapp')).toHaveText('Wieder einreichen');
  await form.locator('#bu_save_lernapp').click();
  await expect(form).toBeHidden();
  await expect(ownRow(page, id)).toHaveAttribute('data-status', 'angemeldet');
  await expect(ownRow(page, id)).toContainText(changed);
  const [resent] = await mails(MAINTAINER, [`Lern-App geändert: ${changed} (${id})`]);
  expect(resent.Text).toContain('Berechtigungen: MIDI');
  expect(resent.Text).toContain('Auch ohne Anmeldung offen: nein');

  // enabled, after a confirmation that names the address
  await admin.reload();
  await reviewRow(admin, 'angemeldet', id).locator('.pv-lrow-title').click();
  await expect(review).toBeVisible();
  await review.locator('#bu_perform_enable_lernapp').click();
  const confirm = dashboardDialog(admin);
  await expect(confirm).toBeVisible();
  await expect(confirm).toContainText(appUrl(id));
  // the address comes by itself; live goes a version the teacher publishes
  // (lernapps-veroeffentlichen.spec.ts)
  await expect(confirm).toContainText('in wenigen Minuten eingerichtet');
  await expect(confirm).toContainText('die Version, die die Lehrkraft zur Freigabe gegeben hat, wird dabei freigegeben');
  await expect(confirm).toContainText('sobald die Lehrkraft eine freigegebene Version veröffentlicht');
  await confirm.getByRole('button', { name: 'Freigeben' }).click();
  await expect(reviewRow(admin, 'aktiv', id)).toBeVisible();
  // no word from the host yet: being set up
  const host = reviewRow(admin, 'aktiv', id).locator('[data-testid="la_host_state"]');
  await expect(host).toHaveText('Adresse wird eingerichtet');
  await expect(host).toHaveAttribute('data-state', 'wartet');
  await expect(admin.locator('#lernapps_checklist')).toContainText('die Version ausprobieren, die die Lehrkraft zur Freigabe gegeben hat');
  const [enabled] = await mails(ACCOUNTS.teacher, [`Lern-App freigegeben: ${changed} (${id})`]);
  expect(enabled.Text).toContain(appUrl(id));
  // live only once the teacher publishes a version
  expect(enabled.Text).toContain('Sobald eine Version freigegeben ist, veröffentlichst du sie');

  // the teacher: enabled, read-only; no link to the address while nothing
  // is published there
  await page.reload();
  const row = ownRow(page, id);
  await expect(row).toHaveAttribute('data-status', 'aktiv');
  await expect(row).toContainText(`${id}.${DOMAIN}`);
  await expect(row.locator(`a[href="${appUrl(id)}"]`)).toHaveCount(0);
  await openOwn(page, id);
  await expect(page.locator('#bu_edit_lernapp')).toBeHidden();
  await expect(page.locator('#bu_delete_lernapp')).toBeHidden();
  // nor through the API
  const update = await page.request.post('/api/lernapp_withdraw', { data: { id } });
  expect(update.status()).not.toBe(200);

  // cleaned up by the review
  const removed = await admin.request.post('/api/lernapp_delete', { data: { id } });
  expect(removed.status()).toBe(200);
});

test('Lern-App mit privatem Repository: Schlüssel mit Anleitung, »eingetragen« auf der Prüfseite', async ({ page, newUserPage }, testInfo) => {
  const id = appId(testInfo, 'privat');
  const title = `Privat ${id}`;
  await teacherPage(page);
  await openForm(page);
  await fillForm(page, { id, title, repo: `https://github.com/lehrkraft/${id}`, level: 0, private: true });
  await page.locator('#bu_save_lernapp').click();
  await expect(page.locator('#lernappModal')).toBeHidden();
  // straight to the key: to copy, with where it goes on GitHub
  const info = page.locator('#lernappInfoModal');
  await expect(info).toBeVisible();
  const key = info.locator('#lernapp_deploy_key');
  await expect(key).toBeVisible();
  expect(await key.getAttribute('data-key')).toMatch(/^ssh-ed25519 AAAA[A-Za-z0-9+/=]+ lernapp-/);
  await expect(info.locator('.pv-la-key-steps')).toContainText('Deploy keys');
  await expect(info.locator('.pv-la-key-steps')).toContainText('Allow write access');
  await expect(info.locator('[data-testid="la_fact_key_added"]')).toHaveText('nein');
  const [mail] = await mails(MAINTAINER, [`Lern-App angemeldet: ${title} (${id})`]);
  expect(mail.Text).toContain(`Repository: https://github.com/lehrkraft/${id} (privat)`);
  expect(mail.Text).toContain('Deploy-Schlüssel eingetragen: nein');

  // the review sees whether it is entered
  const admin = await newUserPage();
  await login(admin, ACCOUNTS.admin);
  await admin.goto('/lernapps_admin');
  await expect(reviewRow(admin, 'angemeldet', id)).toContainText('privat, Schlüssel nicht eingetragen');

  const saved = page.waitForResponse('**/api/lernapp_deploy_key_added');
  await info.locator('#ti_lernapp_key_added').check();
  expect((await saved).status()).toBe(200);
  await admin.reload();
  const row = reviewRow(admin, 'angemeldet', id);
  await expect(row).toContainText('privat, Schlüssel eingetragen');
  await row.locator('.pv-lrow-title').click();
  await expect(admin.locator('#lernappReviewModal [data-testid="la_fact_key_added"]')).toHaveText('ja');
  await expect(admin.locator('#lernappReviewModal [data-testid="la_fact_repo"]')).toContainText('privat');

  // withdrawn by the teacher (the key goes with it)
  const withdrawn = await page.request.post('/api/lernapp_withdraw', { data: { id } });
  expect(withdrawn.status()).toBe(200);
  // her dialog may still look for its versions (while a check runs): no
  // server error, just no versions
  const gone = await page.request.post('/api/lernapp_versions', { data: { id } });
  expect(gone.status()).toBe(200);
  expect(await gone.json()).toMatchObject({ ok: false });
});

test('Lern-Apps: Schüler:innen können weder anmelden noch prüfen, fremde Anmeldungen bleiben fremd', async ({ page, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  const id = appId(testInfo, 'fremd');
  const teacher = await playwrightRequest.newContext({ baseURL });
  await apiLogin(teacher, ACCOUNTS.teacher);
  const form = {
    id, title: `Fremd ${id}`, subject: 'Musik', repo: `https://codeberg.org/lehrkraft/${id}`, repo_private: false,
    level: 0, capabilities: [], rights_confirmed: true,
  };
  // the name goes into mail subjects: one line only
  const twoLines = await teacher.post('/api/lernapp_register', { data: { ...form, title: 'Zwei\nZeilen' } });
  expect(await twoLines.json()).toMatchObject({ ok: false, field: 'title' });

  const created = await teacher.post('/api/lernapp_register', { data: form });
  expect(created.status()).toBe(200);
  expect((await created.json()).ok).toBe(true);

  // students: the review page leads back to the start; /lernapps shows them
  // their apps once one is activated for them (lernapps-freischalten.spec.ts,
  // whether Max has one depends on the tests before), never registering; the
  // API refuses
  await login(page, ACCOUNTS.schueler);
  await page.goto('/lernapps_admin');
  await expect(page).not.toHaveURL(/\/lernapps_admin$/);
  await page.goto('/lernapps');
  await expect(page.locator('#lernapps_review_list')).toHaveCount(0);
  await expect(page.locator('#bu_new_lernapp')).toHaveCount(0);
  await expect(page.locator('#lernapps_nav')).toBeHidden();
  for (const [path, data] of [
    ['/api/lernapp_check_id', { id: 'abcdef' }],
    ['/api/lernapp_register', { ...form, id: `${id}-s` }],
    ['/api/lernapp_withdraw', { id }],
    ['/api/lernapp_return', { id, review_note: 'x' }],
    ['/api/lernapp_enable', { id }],
  ] as [string, object][]) {
    expect((await page.request.post(path, { data })).status(), `${path} als Schüler`).not.toBe(200);
  }

  // another teacher: neither changes nor withdraws it, and can't review
  const other = await playwrightRequest.newContext({ baseURL });
  await apiLogin(other, ROLE_ACCOUNTS.zeugnis_admin);
  expect((await other.post('/api/lernapp_update', { data: { ...form, title: 'Übernommen' } })).status()).not.toBe(200);
  expect((await other.post('/api/lernapp_withdraw', { data: { id } })).status()).not.toBe(200);
  expect((await other.post('/api/lernapp_deploy_key_added', { data: { id, added: true } })).status()).not.toBe(200);
  expect((await other.post('/api/lernapp_enable', { data: { id } })).status()).not.toBe(200);
  expect((await other.post('/api/lernapp_return', { data: { id, review_note: 'x' } })).status()).not.toBe(200);
  // nor the teacher who registered it
  expect((await teacher.post('/api/lernapp_enable', { data: { id } })).status()).not.toBe(200);
  await other.dispose();

  // cleaned up
  expect((await teacher.post('/api/lernapp_withdraw', { data: { id } })).status()).toBe(200);
  await teacher.dispose();
});

// »So baust du eine Lern-App« on »Meine Apps«: open for a teacher without
// apps (Fachraum registers none in the tests), with what she can build, what
// she needs, the text for her AI (the guide and this school's addresses, to
// copy) and the way from the repository to her class
test('Lern-Apps: »So baust du eine Lern-App« für Lehrkräfte ohne App, mit dem Text für die KI zum Kopieren', async ({ page }) => {
  await page.context().grantPermissions(['clipboard-read', 'clipboard-write']);
  await login(page, 'fachraum@beispielschule.de');
  await page.goto('/lernapps#meine');
  const guide = page.locator('#lernapps_guide');
  await expect(guide).toBeVisible();
  await expect(guide).toHaveAttribute('open', '');
  await expect(page.locator('#lernapps_list .pv-lempty')).toContainText('noch keine Lern-App');
  const headings = guide.locator('.pv-la-guide-heading');
  await expect(headings).toHaveText(['Was du bauen kannst', 'Was du brauchst', 'Was du deiner KI sagst', 'Vom Repository zu deiner Klasse']);
  await expect(guide.locator('.pv-la-guide-levels li')).toHaveCount(3);
  await expect(guide.locator('.pv-la-guide-not')).toContainText('ein eigener Server, eine eigene Datenbank oder eine eigene Anmeldung');
  await expect(guide.locator('.pv-la-guide-steps li')).toHaveCount(6);
  await expect(guide.locator('.pv-la-guide-steps')).toContainText('Testen');
  await expect(guide.locator('.pv-la-guide-steps')).toContainText('Veröffentlichen');
  // the text for the AI: the guide and the addresses of this school
  const prompt = (await page.locator('#lernapps_prompt').textContent()) || '';
  expect(prompt).toContain('https://github.com/specht/schul-dashboard/blob/master/doc/Lern-Apps.md');
  expect(prompt).toContain(`<app-domain> ${DOMAIN}`);
  expect(prompt).toContain('<dashboard> localhost:8125');
  expect(prompt.trim().endsWith('Die App soll:')).toBe(true);
  const copy = page.locator('#bu_lernapps_copy_prompt');
  await copy.click();
  await expect(copy).toHaveClass(/pv-copied/);
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(prompt);
  // folded away and back
  await guide.locator('summary').click();
  await expect(page.locator('#lernapps_prompt')).toBeHidden();
});
