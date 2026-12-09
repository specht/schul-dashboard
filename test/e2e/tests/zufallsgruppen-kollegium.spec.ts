import type { Page } from '@playwright/test';
import { test, expect, login, ACCOUNTS } from './fixtures';

// Gruppenbildung for the staff (/zufallsgruppen/kollegium): admins may always
// use it, other teachers only once an admin has added them to the list on
// that page. The list carries over between runs, so every test starts by
// emptying it.

const PAGE = '/zufallsgruppen/kollegium';
const MENU_LABEL = 'Gruppenbildung Kollegium';

async function openAccessList(page: Page) {
  await page.goto(PAGE);
  const access = page.locator('#zg_access');
  await expect(access).toBeVisible();
  if (!(await access.evaluate((el) => (el as HTMLDetailsElement).open))) {
    await access.locator('summary').click();
  }
  return access;
}

async function clearAccessList(page: Page) {
  const access = await openAccessList(page);
  const remove = access.locator('#zg_access_list .zg-person button');
  while (await remove.count() > 0) {
    const before = await remove.count();
    await remove.first().click();
    await expect(remove).toHaveCount(before - 1);
  }
  await expect(page.locator('#zg_access_count')).toHaveText('(nur Admins)');
}

// The entry sits in the menu's section »Schule« (group »Gruppen & Verteiler«):
// in the sidebar a panel that opens from the section's heading (desktop),
// on phones under »Mehr«, where every section is open.
async function openSchoolMenu(page: Page) {
  const section = page.locator('nav.navbar .pv-nav-section[data-section="schule"]');
  if (test.info().project.name === 'mobile') {
    await page.locator('#bu_pv_more').click();
    await expect(page.locator('#navbarTogglerDemo02')).toHaveClass(/\bshow\b/);
  } else {
    await section.locator('button.pv-nav-heading').click();
  }
  await expect(section.locator('.pv-nav-body')).toBeVisible();
  return section.locator('a.pv-nav-entry', { hasText: MENU_LABEL });
}

async function expectMenuEntry(page: Page, visible: boolean) {
  await page.goto('/');
  const entry = await openSchoolMenu(page);
  if (visible) await expect(entry).toBeVisible();
  else await expect(entry).toHaveCount(0);
  // nowhere else in the menu either (once, in one place)
  await expect(page.locator('nav.navbar a.pv-nav-entry', { hasText: MENU_LABEL })).toHaveCount(visible ? 1 : 0);
  return entry;
}

test('Gruppenbildung Kollegium: Admin mischt das Kollegium und gibt eine Lehrkraft frei', async ({ page, newUserPage }) => {
  await login(page, ACCOUNTS.admin);
  await clearAccessList(page);

  // admin: menu entry under Schule, groups from the whole staff
  await (await expectMenuEntry(page, true)).click();
  await expect(page).toHaveURL(new RegExp(`${PAGE}$`));
  await expect(page.locator('h1')).toHaveText('Gruppenbildung Kollegium');
  // no rules besides size and remainder for the staff
  await expect(page.locator('#zg_gender_row')).toHaveCount(0);
  await expect(page.locator('#zg_distribution_row')).toBeHidden();
  // whole names here (Kürzel: next test)
  await page.locator('input[name=zg_labels][value=name]').check();
  await expect(page.locator('#zg_presence .zg-chip', { hasText: 'Torstenson' }).first()).toBeVisible();
  await page.locator('#zg_bu_mix').click();
  await expect(page.locator('#zg_groups')).toContainText('Gruppe 1');
  await expect(page.locator('#zg_groups')).toContainText('Clarke');

  // a teacher who is not on the list gets neither the entry nor the page
  const teacher = await newUserPage();
  await login(teacher, ACCOUNTS.teacher);
  await expectMenuEntry(teacher, false);
  await teacher.goto(PAGE);
  await expect(teacher).not.toHaveURL(new RegExp(PAGE));

  // the admin adds the teacher from the staff list
  const access = await openAccessList(page);
  await page.locator('#zg_access_add').selectOption(ACCOUNTS.teacher);
  await expect(access.locator('#zg_access_list .zg-person')).toHaveCount(1);
  await expect(access.locator('#zg_access_list')).toContainText('Torstenson');

  // now the teacher can mix, but does not see or change the list
  await expectMenuEntry(teacher, true);
  await teacher.goto(PAGE);
  await expect(teacher.locator('h1')).toHaveText('Gruppenbildung Kollegium');
  await expect(teacher.locator('#zg_access')).toBeHidden();
  await teacher.locator('#zg_bu_mix').click();
  await expect(teacher.locator('#zg_groups')).toContainText('Gruppe 1');

  // removing the entry takes the access away again
  await clearAccessList(page);
  await teacher.goto(PAGE);
  await expect(teacher).not.toHaveURL(new RegExp(PAGE));
});

// With many teachers, whole names get too small on the projector: the staff
// version shows Kürzel by default (names on request), and the projector view
// fills the screen – Kürzel side by side in each group.
test('Gruppenbildung Kollegium: Kürzel statt Namen, Beamer nutzt den ganzen Bildschirm', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto(PAGE);
  const chip = (text: string) => page.locator('#zg_presence .zg-chip').filter({ hasText: new RegExp(`^${text}$`) });

  await page.locator('input[name=zg_labels][value=shorthand]').check();
  await expect(chip('Ts')).toHaveAttribute('title', /Torstenson/);
  // the Nextcloud picture next to the Kürzel, for recognizing people
  await expect(chip('Ts').locator('.zg-avatar')).toHaveAttribute('style', /\/index\.php\/avatar\/[^/]+\/\d+/);
  await page.locator('#zg_size').fill('2');
  await page.locator('#zg_bu_mix').click();
  await expect(page.locator('#zg_groups .zg-name').filter({ hasText: /^Cl$/ })).toHaveCount(1);

  // names instead, kept for the next visit
  const saved = page.waitForResponse('**/api/zg_save_last');
  await page.locator('input[name=zg_labels][value=name]').check();
  await expect(chip('Ts')).toHaveCount(0);
  await expect(page.locator('#zg_presence .zg-avatar')).toHaveCount(0);
  await expect(page.locator('#zg_presence')).toContainText('Torstenson');
  await expect(page.locator('#zg_groups')).toContainText('Clarke');
  await saved;
  await page.reload();
  await expect(page.locator('input[name=zg_labels][value=name]')).toBeChecked();
  await expect(page.locator('#zg_groups')).toContainText('Clarke');
  await page.locator('input[name=zg_labels][value=shorthand]').check();
  await expect(page.locator('#zg_groups .zg-name').filter({ hasText: /^Cl$/ })).toHaveCount(1);

  // projector: every group fully on the screen, nothing cut off
  await page.locator('#zg_bu_beamer').click();
  const cards = page.locator('#zg_beamer .zg-group');
  await expect(cards.first()).toBeVisible();
  await expect(cards.first().locator('.zg-avatar').first()).toBeVisible();
  const viewport = page.viewportSize()!;
  for (const card of await cards.all()) {
    const box = (await card.boundingBox())!;
    expect(box.x + box.width).toBeLessThanOrEqual(viewport.width + 1);
    expect(box.y + box.height).toBeLessThanOrEqual(viewport.height + 1);
    expect(await card.evaluate((el) => el.scrollHeight <= el.clientHeight + 1 && el.scrollWidth <= el.clientWidth + 1)).toBe(true);
  }
  // pictures fetched in about the size they are shown (scaled down a lot, they look jagged)
  const avatars = await page.locator('#zg_beamer .zg-avatar').evaluateAll((els) => els.map((el) => ({
    px: el.getBoundingClientRect().width * window.devicePixelRatio,
    size: Number(/\/avatar\/[^/]+\/(\d+)/.exec((el as HTMLElement).style.backgroundImage)?.[1] ?? 0),
  })));
  expect(avatars.length).toBeGreaterThan(0);
  for (const a of avatars) {
    expect(a.size).toBeGreaterThanOrEqual(Math.min(512, a.px));
    expect(a.size).toBeLessThanOrEqual(Math.max(64, a.px * 2));
  }
  // Kürzel as chips with the picture, all of the same width
  const chipWidths = await page.locator('#zg_beamer .zg-name').evaluateAll((els) => els.map((el) => el.getBoundingClientRect().width));
  expect(chipWidths.length).toBeGreaterThan(1);
  expect(Math.max(...chipWidths) - Math.min(...chipWidths)).toBeLessThanOrEqual(1);
  expect(await page.locator('#zg_beamer .zg-name').first().evaluate((el) => getComputedStyle(el).borderRadius)).not.toBe('0px');
  // the group number as a badge in the corner instead of a heading line
  const badge = cards.first().locator('h5');
  await expect(badge).toHaveText(/^\s*(Gruppe )?1\s*$/);
  await expect(badge.locator('.zg-gword')).toBeHidden();
  expect(await badge.evaluate((el) => getComputedStyle(el).position)).toBe('absolute');
  // cards hug their Kürzel: the fullest card has no wide empty band (cards in a
  // row are equally tall, so one with fewer people keeps a free line)
  const slack = await cards.evaluateAll((els) => {
    const full = els.reduce((a, b) => (b.querySelectorAll('.zg-name').length > a.querySelectorAll('.zg-name').length ? b : a));
    const c = full.getBoundingClientRect();
    const bottom = Math.max(...[...full.querySelectorAll('.zg-name')].map((n) => n.getBoundingClientRect().bottom));
    return (c.bottom - bottom) / c.height;
  });
  expect(slack).toBeLessThan(0.2);
  await page.locator('#zg_bu_beamer_close').click();

  // a school-sized staff: 17 groups of six on a 1920×1080 projector
  const layout = await page.evaluate(() => {
    const w = window as unknown as { beamer_layout: (...a: number[]) => { font: number; mcols: number } };
    return {
      shorthand: w.beamer_layout(1890, 1050, 17, 6, 1.5, 4.5),
      names: w.beamer_layout(1890, 1050, 17, 6, 9, 4.5),
    };
  });
  // Kürzel side by side and much larger than whole names
  expect(layout.shorthand.mcols).toBeGreaterThan(1);
  // 18 groups of four or five: a full grid (6 × 3), not 8 columns with a half empty last row
  const grid = await page.evaluate(() => {
    const w = window as unknown as { beamer_layout: (...a: unknown[]) => { cols: number } };
    const empty = (n: number, l: { cols: number }) => Math.ceil(n / l.cols) * l.cols - n;
    return {
      eighteen: empty(18, w.beamer_layout(1890, 1050, 18, 5, 4.0, 4.6, false, [4, 5])),
      // groups of six (one of seven), the usual case: 12 groups, 4 × 3
      twelve: empty(12, w.beamer_layout(1890, 1050, 12, 7, 4.0, 4.6, false, [6, 7])),
    };
  });
  expect(grid.eighteen).toBe(0);
  expect(grid.twelve).toBe(0);
  expect(layout.shorthand.font).toBeGreaterThan(40);
  expect(layout.shorthand.font).toBeGreaterThan(layout.names.font * 1.5);
});

// Extended staff (Kürzel with a leading underscore) has a block of its own and
// is only put into groups once tapped there.
test('Gruppenbildung Kollegium: erweitertes Personal nur auf Antippen dabei', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto(PAGE);
  await page.locator('input[name=zg_labels][value=name]').check();
  const extended = page.locator('#zg_extended');
  const chip = extended.locator('.zg-chip', { hasText: 'Sozial' });
  // not in the main list, not added yet (also after a mix from an earlier run)
  await expect(page.locator('#zg_presence')).not.toContainText('Sozial');
  await extended.locator('#zg_extended_none').click();
  await expect(chip).toHaveClass(/absent/);
  await page.locator('#zg_bu_mix').click();
  await expect(page.locator('#zg_groups')).toContainText('Gruppe 1');
  await expect(page.locator('#zg_groups')).not.toContainText('Sozial');
  // "Alle da" leaves the extended staff alone
  await page.locator('#zg_all_present').click();
  await expect(chip).toHaveClass(/absent/);

  // tapped: in the next mix, and still added after reloading
  await chip.click();
  await expect(chip).not.toHaveClass(/absent/);
  await page.locator('#zg_bu_mix').click();
  await expect(page.locator('#zg_groups')).toContainText('Sozial');
  await page.reload();
  await expect(page.locator('#zg_extended .zg-chip', { hasText: 'Sozial' })).not.toHaveClass(/absent/);
  // the Kürzel is shown without the underscore
  await page.locator('input[name=zg_labels][value=shorthand]').check();
  await expect(page.locator('#zg_extended .zg-chip').filter({ hasText: /^Ss$/ })).toHaveCount(1);
  await page.locator('#zg_extended_none').click();
});
