import { test, expect, login, dashboardDialog, ACCOUNTS } from './fixtures';

// Resetting the own Nextcloud password to the initial one on /passwoerter,
// without asking anybody. The test stack's Nextcloud is a stand-in that records password
// changes (src/ruby/test/fake_nextcloud.ru).

const NEXTCLOUD = process.env.NEXTCLOUD_FAKE_URL || 'http://localhost:8127';
const PAGE = '/passwoerter';

type Change = { login: string; key: string; value: string; admin: string | null };

async function changesFor(login: string): Promise<Change[]> {
  const all: Change[] = await (await fetch(`${NEXTCLOUD}/_requests`)).json();
  return all.filter((change) => change.login === login);
}

for (const [who, email] of [
  ['Schüler:in', ACCOUNTS.schueler_oberstufe],
  ['Lehrkraft', ACCOUNTS.teacher],
] as const) {
  test(`${who} setzt das eigene Nextcloud-Passwort zurück`, async ({ page }) => {
    await login(page, email);
    await page.goto(PAGE);
    // the copy fields carry the login and the initial password
    const ncLogin = (await page.locator('#bu_pv_nc_login').getAttribute('data-copy')) || '';
    const initialPassword = (await page.locator('#bu_pv_nc_password').getAttribute('data-copy')) || '';
    expect(ncLogin.length).toBeGreaterThan(0);
    expect(initialPassword.length).toBeGreaterThan(0);
    const before = (await changesFor(ncLogin)).length;

    await page.locator('#bu_pv_reset_nc_password').click();
    await dashboardDialog(page).getByRole('button', { name: 'Zurücksetzen' }).click();
    await expect(page.locator('#pv_nc_reset_result')).toHaveAttribute('data-result', 'ok');
    await expect(page.locator('#pv_nc_reset_result')).toBeVisible();

    const changes = await changesFor(ncLogin);
    expect(changes).toHaveLength(before + 1);
    expect(changes[changes.length - 1]).toMatchObject({ key: 'password', value: initialPassword });
  });
}

test('Nextcloud lehnt ab: die Seite meldet einen Fehler', async ({ page }) => {
  await login(page, ACCOUNTS.schueler_oberstufe);
  await page.goto(PAGE);
  const ncLogin = (await page.locator('#bu_pv_nc_login').getAttribute('data-copy')) || '';
  expect(ncLogin.length).toBeGreaterThan(0);
  await fetch(`${NEXTCLOUD}/_fail?login=${encodeURIComponent(ncLogin)}`, { method: 'POST' });
  await page.locator('#bu_pv_reset_nc_password').click();
  await dashboardDialog(page).getByRole('button', { name: 'Zurücksetzen' }).click();
  const result = page.locator('#pv_nc_reset_result');
  await expect(result).toHaveAttribute('data-result', 'error');
  await expect(result).toBeVisible();
  await expect(result).toContainText('ließ sich leider nicht zurücksetzen');
  await expect(result.locator('.ti-circle-check')).toHaveCount(0);
});
