import { test, expect, login, ACCOUNTS } from './fixtures';

// Neues Design: getting to a plan quickly. On desktop the plan menu in the
// week head finds Kürzel, classes, rooms and teachers by name; on phones the
// search on top of the timetable shows one's own plans before anything is
// typed. ä/ö/ü/ß count as a/o/u/ss both ways ("Sur" finds "Sür").

test.afterEach(async ({ page }) => {
  await page.request.post('/api/set_ui_preview', { data: { mode: 'off' } }).catch(() => {});
});

test('Plan-Menü: Namen und Umlaute', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'mobile', 'am Handy ohne Suchfeld im Menü (eigener Test)');
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  await page.goto('/');
  await page.locator('#pv_week_head .pv-plan-button').click();
  const menu = page.locator('.pv-plan-menu');
  const input = menu.locator('input');
  // a teacher by name, typed with an umlaut the name doesn't have
  await input.fill('Törsten');
  await expect(menu.locator('.pv-plan-chip', { hasText: /^Ts$/ })).toBeVisible();
  await expect(menu.locator('.pv-plan-chip', { hasText: /^5a$/ })).toHaveCount(0);
  await expect(menu.locator('.pv-plan-chip', { hasText: /^Ts$/ })).toHaveAttribute('title', /Torsten/);
  // the other way round: a label with an umlaut, typed without
  const both = await page.evaluate(() => {
    const w = window as any;
    return {
      plan: w.preview_plan_matches({ label: 'Sür', name: '' }, w.preview_plan_norm('Sur')),
      name: w.preview_plan_matches({ label: 'Xy', name: 'Frau Dr. Süßmann' }, w.preview_plan_norm('Sussm')),
      search: w.quick_search_normalize('Sür') === w.quick_search_normalize('Sur'),
    };
  });
  expect(both).toEqual({ plan: true, name: true, search: true });
  await input.fill('5a');
  await menu.locator('.pv-plan-chip', { hasText: /^5a$/ }).click();
  await expect(page.locator('#pv_week_head')).toContainText('Plan 5a');
});

test('Suche über dem Stundenplan: eigene Pläne zum Antippen', async ({ page }, testInfo) => {
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  await page.goto('/');
  const mobile = testInfo.project.name === 'mobile';
  await page.locator(mobile ? '#pv_day_band .pv-band-search' : '#bu_quick_search').click();
  const panel = page.locator('#quick_search_panel');
  await expect(panel).toBeVisible();
  const plans = panel.locator('.quick-search-plans');
  await expect(plans).toContainText('Deine Pläne');
  // one's own: the Kürzel and the own classes, not every class
  await expect(plans.locator('.pv-plan-chip', { hasText: /^Cl$/ })).toBeVisible();
  const own = await plans.locator('.pv-plan-chip').count();
  const all = await page.locator('.timetable_chooser .ttc[data-id]').count();
  expect(own).toBeGreaterThan(1);
  expect(own).toBeLessThan(all);
  // typing gives the usual results; a Kürzel also by its start
  await page.locator('#ti_quick_search').fill('Torst');
  await expect(plans).toHaveCount(0);
  await expect(panel.locator('.quick-search-row').first()).toBeVisible();
  await page.locator('#ti_quick_search').fill('');
  await plans.locator('.pv-plan-chip', { hasText: /^5a$/ }).click();
  await expect(panel).toBeHidden();
  await expect(page.locator(mobile ? '#pv_day_band .pv-band-plan' : '#pv_week_head')).toContainText('Plan 5a');
});
