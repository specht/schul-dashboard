import { test, expect, login, ACCOUNTS, dashboardDialog, clearLoginMails, waitForMailedCode } from './fixtures';
import { request as playwrightRequest } from '@playwright/test';

// Someone cannot log in: the admin page shows their recent login attempts
// (»Anmeldeversuche« in their row, include/login.rb, login_log.rb) – whether
// the code went out, wrong codes, whether they got in. Never the code.

const EMAIL = 'anmeldeversuche@beispielschule.de'; // only this test (test/prepare_example_data.rb)

async function attempts(page: import('@playwright/test').Page) {
  await page.goto('/admin');
  await page.locator(`.btn-login-attempts[data-email="${EMAIL}"]`).click();
  const dialog = dashboardDialog(page);
  await expect(dialog).toBeVisible();
  await expect(dialog.locator('.modal-title')).toContainText('Anmeldeversuche: Viktor Versuch');
  const text = (await dialog.locator('.modal-body').innerText()).trim();
  await dialog.getByRole('button', { name: 'OK' }).click();
  await expect(dialog).toBeHidden();
  return text.split(/\n+/);
}

test('Admin: Anmeldeversuche einer Person', async ({ page, baseURL }) => {
  await login(page, ACCOUNTS.admin);
  const request = await playwrightRequest.newContext({ baseURL });
  try {
    await clearLoginMails(EMAIL);
    const { tag } = await (await request.post('/api/login', { data: { email: EMAIL } })).json();
    const code = await waitForMailedCode(EMAIL);

    // asked for, not yet entered
    let lines = await attempts(page);
    expect(lines[0]).toMatch(/^\d\d\.\d\d\., \d\d:\d\d: Code per E-Mail verschickt\. Noch offen, der Code gilt bis \d\d:\d\d\.$/);

    // a wrong code, then the right one
    const wrong = `${(Number(code[0]) + 1) % 10}${code.slice(1)}`;
    expect((await request.post('/api/confirm_login', { data: { tag, code: wrong } })).status()).not.toBe(200);
    expect((await request.post('/api/confirm_login', { data: { tag, code } })).status()).toBe(200);

    lines = await attempts(page);
    expect(lines[0]).toMatch(/Code per E-Mail verschickt\. 1 falscher Code\. Angemeldet um \d\d:\d\d\.$/);
    for (const line of lines) expect(line).not.toContain(code);
  } finally {
    await clearLoginMails(EMAIL);
    await request.dispose();
  }

  // admins only
  const student = await playwrightRequest.newContext({ baseURL });
  expect((await student.post('/api/admin_login_attempts', { data: { email: EMAIL } })).status()).not.toBe(200);
  await student.dispose();
});
