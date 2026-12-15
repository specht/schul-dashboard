import { test, expect, login, ACCOUNTS } from './fixtures';
import { createHmac } from 'crypto';

// Setting up a school mailbox without typing (reported: mailboxes with
// simple self-chosen passwords were locked by the provider). The QR code
// next to each mailbox in the E-Mail-Brief leads to /postfach/<token>,
// without a login: address and password to copy, and for Apple devices a
// profile with both filled in. The token comes from the address and the
// server secret – in the test stack the placeholder of
// credentials.template.rb (MailProfile.token).

const SECRET = 'bitte_jeden_salt_nur_einmal_verwenden';
const token = (address: string) =>
  createHmac('sha256', 'mail-setup\0' + SECRET).update(address.trim().toLowerCase()).digest('hex').slice(0, 32);

const STUDENT = ACCOUNTS.schueler;
const PARENTS = 'eltern.' + ACCOUNTS.schueler;

test('Postfach einrichten: die Seite aus dem QR-Code, ohne Anmeldung', async ({ page }) => {
  const response = await page.goto(`/postfach/${token(STUDENT)}`);
  expect(response!.status()).toBe(200);
  // shows a password: never cached, never passed on, not for search engines
  const headers = response!.headers();
  expect(headers['cache-control']).toContain('no-store');
  expect(headers['referrer-policy']).toBe('no-referrer');
  expect(headers['x-robots-tag']).toContain('noindex');

  await expect(page.locator('#mail_setup_address')).toHaveText(STUDENT);
  await expect(page.locator('#bu_mail_setup_copy_address')).toHaveAttribute('data-copy', STUDENT);
  // the password as dots until »Anzeigen«
  const field = page.locator('#bu_mail_setup_copy_password');
  const password = (await field.getAttribute('data-copy'))!;
  expect(password).toMatch(/^[A-Za-z0-9]{8}-[A-Za-z0-9]{4}$/);
  await expect(field).not.toContainText(password);
  await page.locator('#bu_mail_setup_show_password').click();
  await expect(field).toContainText(password);
  await page.locator('#bu_mail_setup_show_password').click();
  await expect(field).not.toContainText(password);

  // the profile for Apple devices: everything filled in, the same password
  const profile = await page.request.get(`/postfach/${token(STUDENT)}/Schul-Postfach.mobileconfig`);
  expect(profile.status()).toBe(200);
  expect(profile.headers()['content-type']).toContain('application/x-apple-aspen-config');
  expect(profile.headers()['cache-control']).toContain('no-store');
  const xml = await profile.text();
  expect(xml).toContain(`<key>EmailAddress</key>\n            <string>${STUDENT}</string>`);
  expect(xml).toContain(`<string>${password}</string>`);
  await expect(page.locator('#bu_mail_setup_profile')).toHaveAttribute('href', `/postfach/${token(STUDENT)}/Schul-Postfach.mobileconfig`);
});

test('Postfach einrichten: Eltern-Postfach mit eigenem Profil, das das der Schülerin nicht ersetzt', async ({ page }) => {
  await page.goto(`/postfach/${token(PARENTS)}`);
  await expect(page.locator('#mail_setup_address')).toHaveText(PARENTS);
  await expect(page.locator('.pv-setup-lead')).toContainText('Eltern-Postfach');
  const id = async (address: string) => {
    const xml = await (await page.request.get(`/postfach/${token(address)}/Schul-Postfach.mobileconfig`)).text();
    return xml.match(/<key>PayloadIdentifier<\/key>\s*<string>([^<]+)<\/string>/)![1];
  };
  // installing the parents' profile must not replace the student's account
  expect(await id(PARENTS)).not.toBe(await id(STUDENT));
});

test('Postfach einrichten: unbekannte Codes führen nirgendwohin', async ({ page }) => {
  // (429 once this address has tried too many, see below)
  for (const t of ['0'.repeat(32), token('niemand@mail.beispielschule.de')]) {
    expect([404, 429], t).toContain((await page.request.get(`/postfach/${t}`)).status());
    expect([404, 429], t).toContain((await page.request.get(`/postfach/${t}/Schul-Postfach.mobileconfig`)).status());
  }
  // a teacher's address is no mailbox of an E-Mail-Brief
  expect([404, 429]).toContain((await page.request.get(`/postfach/${token(ACCOUNTS.teacher)}`)).status());
});

// Many share one address (the school's network): someone trying codes must
// not lock out the others – a valid code always works (it didn't: after 20
// unknown codes the address was refused altogether).
test('Postfach einrichten: viele falsche Versuche sperren niemanden aus', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'counts per address, once is enough');
  for (let i = 0; i < 25; i++) await page.request.get(`/postfach/${i.toString(16).padStart(32, 'f')}`);
  expect((await page.request.get(`/postfach/${'e'.repeat(32)}`)).status()).toBe(429);
  const response = await page.goto(`/postfach/${token(STUDENT)}`);
  expect(response!.status()).toBe(200);
  await expect(page.locator('#mail_setup_address')).toHaveText(STUDENT);
  expect((await page.request.get(`/postfach/${token(PARENTS)}/Schul-Postfach.mobileconfig`)).status()).toBe(200);
});

test('Hilfe: öffentlich, mit dem Weg über den QR-Code im E-Mail-Brief', async ({ page }) => {
  const response = await page.goto('/hilfe');
  expect(response!.status()).toBe(200);
  await expect(page.locator('#schul-postfach')).toBeVisible();
  await expect(page.locator('#passwort')).toBeVisible();
  await expect(page.locator('.hilfe-mail')).toContainText('Bitte wähle kein einfaches Passwort');
  // the one profile for everybody is gone (it would have replaced the first account)
  await expect(page.locator('a[href$=".mobileconfig"]')).toHaveCount(0);
});

// Logged in on a computer, without the letter at hand: the own setup page
// as a QR code on /passwoerter (on phones only the link).
test('Passwörter (Schüler): das eigene Postfach per QR-Code vom Bildschirm einrichten', async ({ page }, testInfo) => {
  await login(page, ACCOUNTS.schueler);
  await page.goto('/passwoerter');
  const setup = page.locator('#pv_pw_mail_setup');
  await expect(setup).toContainText('Auf dem Handy einrichten');
  await expect(setup.locator('#bu_pv_mail_setup')).toHaveAttribute('href', new RegExp(`/postfach/${token(STUDENT)}$`));
  const qr = setup.locator('.pv-pw-setup-qr svg');
  if (testInfo.project.name === 'mobile') await expect(qr).toBeHidden(); else await expect(qr).toBeVisible();
});
