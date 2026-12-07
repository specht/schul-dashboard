import { test, expect, login, ACCOUNTS } from './fixtures';

// Wetter- und Festeffekte auf den Monitoren (src/static/monitor_effekte.js).
// The test stack never asks the Deutscher Wetterdienst (MONITOR_DWD_WARNCELL
// is nil in test/credentials.rb), so every effect is checked through the
// preview parameter ?effekt=… – the same one "Monitore verwalten" uses.

const EFFEKTE = ['schnee', 'regen', 'gewitter', 'hitze', 'sturm', 'glatteis', 'frost',
  'weihnachten', 'nikolaus', 'ostern', 'valentinstag', 'fasching', 'sommerferien', 'schulanfang',
  'adventskonzert', 'forschertag', 'roehre', 'kiesel', 'rohrbruch', 'gondel', 'spinne', 'schief', 'taube', 'maus', 'raupe', 'ballon', 'blasen', 'heissluft', 'ufo', 'abflug', 'brand', 'kran', 'bienen', 'diebstahl', 'brom', 'ballspiel', 'strom', 'schatz', 'umzug', 'graffiti', 'nixe', 'handys', 'flieger', 'foto', 'elster', 'tausch', 'kaugummi', 'flurrennen', 'horde', 'schwaenzen', 'naschen', 'sechssieben', 'klotzchen', 'kreide', 'bahnhof', 'flughafen', 'rundgang'];

for (const effekt of EFFEKTE) {
  test(`Monitor-Effekt ${effekt}: läuft hinter den Kästen, die Einträge bleiben lesbar`, async ({ page }) => {
    await login(page, ACCOUNTS.admin);
    await page.setViewportSize({ width: 1280, height: 720 });
    await page.goto(`/monitor?effekt=${effekt}`);
    const card = page.locator('.main .klasse').first();
    await expect(card).toBeVisible();
    // both layers exist; the front one never takes clicks
    await expect(page.locator('canvas.fx-hinten-ebene')).toHaveCount(1);
    await expect(page.locator('canvas.fx-vorne-ebene')).toHaveCount(1);
    for (const sel of ['canvas.fx-vorne-ebene', 'div.fx-vorne-ebene']) {
      expect(await page.locator(sel).evaluate((e) => getComputedStyle(e).pointerEvents)).toBe('none');
    }
    // in the middle of a card there is the card, not an effect
    const b = (await card.boundingBox())!;
    const hit = await page.evaluate(([x, y]) => {
      const e = document.elementFromPoint(x, y);
      return e ? !!e.closest('.klasse') : false;
    }, [b.x + b.width / 2, b.y + b.height / 2]);
    expect(hit, 'Kasten verdeckt').toBe(true);
    // the class name pebble stays on top of snow caps, drips and boots
    const pebble = (await card.locator('h3').boundingBox())!;
    const onPebble = await page.evaluate(([x, y]) => document.elementFromPoint(x, y)?.closest('h3') !== null,
      [pebble.x + pebble.width / 2, pebble.y + pebble.height * 0.7]);
    expect(onPebble, 'Kiesel verdeckt').toBe(true);
    // the ticker band at the bottom always stays above every effect
    const z = await page.locator('.ticker').evaluate((e) => parseInt(getComputedStyle(e).zIndex || '0', 10));
    expect(z).toBeGreaterThan(60);
    // no extra hint text on the monitor
    await expect(page.locator('.fx-hinweis')).toHaveCount(0);
    // let the effect run a little (runs into the error check of the fixtures)
    await page.waitForTimeout(1500);
  });
}

test('Monitor-Effekte: Weihnachtsmann fliegt, Osterhase versteckt Eier', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto('/monitor?effekt=weihnachten');
  await expect(page.locator('.fx-schlitten-flug')).toHaveCount(1, { timeout: 10000 });
  await page.goto('/monitor?effekt=ostern');
  await expect(page.locator('.fx-hase')).toHaveCount(1, { timeout: 10000 });
  await expect(page.locator('.fx-ei').first()).toBeAttached({ timeout: 20000 });
});

test('Monitor-Effekte: Stand abfragen und auf „Monitore verwalten“ ab- und einschalten', async ({ page }) => {
  // viele Schritte (Effekte, Storys, Pausen, Test im Schulhaus) – am Handy dauert das länger als 30 s
  test.slow();
  await login(page, ACCOUNTS.admin);
  const stand = await (await page.request.get('/api/monitor_effekte')).json();
  expect(stand.an).toBe(true);
  expect(stand.wetter).toBeNull();
  expect(stand.bereit).toBe(true);

  await page.goto('/manage_monitor');
  const schalter = page.locator('.ti_monitor_effekte');
  await expect(schalter).toBeEnabled();
  await expect(schalter).toBeChecked();
  await page.locator('label[for="ti_monitor_effekte"]').click();
  await expect(page.getByTestId('monitor-effekte-status')).toContainText('ausgeschaltet');
  await expect(schalter).not.toBeChecked();
  expect((await (await page.request.get('/api/monitor_effekte')).json()).an).toBe(false);
  // switched off, the monitor shows no effect (a preview with ?effekt= still would)
  await page.goto('/monitor');
  await expect(page.locator('.main .klasse').first()).toBeVisible();
  await page.waitForTimeout(1000);
  await expect(page.locator('.fx-deko')).toHaveCount(0);
  await page.goto('/manage_monitor');
  await expect(schalter).toBeEnabled();
  await page.locator('label[for="ti_monitor_effekte"]').click();
  await expect(schalter).toBeChecked();
  await expect(page.getByTestId('monitor-effekte-status')).not.toContainText('ausgeschaltet');
  // the stories have a switch of their own
  const storys = page.locator('.ti_monitor_storys');
  await expect(storys).toBeEnabled();
  await expect(storys).toBeChecked();
  await page.locator('label[for="ti_monitor_storys"]').click();
  await expect(page.getByTestId('monitor-storys-status')).toContainText('ausgeschaltet');
  expect((await (await page.request.get('/api/monitor_effekte')).json()).storys).toBe(false);
  await page.goto('/manage_monitor');
  await expect(storys).toBeEnabled();
  await expect(storys).not.toBeChecked();
  await page.locator('label[for="ti_monitor_storys"]').click();
  await expect(storys).toBeChecked();
  await expect(page.getByTestId('monitor-storys-status')).toHaveText('');
  expect((await (await page.request.get('/api/monitor_effekte')).json()).storys).toBe(true);
  // the breaks for the stories can be edited; 'Standardzeiten' restores Jonas' defaults
  const pausen = page.getByTestId('monitor-story-pausen').locator('tbody tr');
  await expect(pausen).toHaveCount(9);
  await pausen.first().locator('.fx-p-n').fill('2');
  await page.locator('.bu_fx_pausen_speichern').click();
  await expect(page.getByTestId('monitor-story-pausen-status')).toContainText('Gespeichert');
  expect((await (await page.request.get('/api/monitor_effekte')).json()).story_pausen[0]).toEqual(['07:46', '08:00', 2]);
  await page.locator('.bu_fx_pausen_standard').click();
  await expect(page.getByTestId('monitor-story-pausen-status')).toContainText('Standardzeiten');
  expect((await (await page.request.get('/api/monitor_effekte')).json()).story_pausen[0]).toEqual(['07:46', '08:00', 3]);
  // single stories can be switched off: they no longer appear in the day plan
  const brom = page.locator('#ti_fx_story_brom');
  await expect(brom).toBeEnabled();
  await expect(brom).toBeChecked();
  await page.locator('label[for="ti_fx_story_brom"]').click();
  await expect(page.getByTestId('monitor-story-auswahl-status')).toContainText('kommt nicht mehr');
  const ohneBrom = await (await page.request.get('/api/monitor_effekte')).json();
  expect(ohneBrom.storys_aus).toEqual(['brom']);
  expect(ohneBrom.storyplan.some((e: { story: string }) => e.story === 'brom')).toBe(false);
  await page.goto('/manage_monitor');
  await expect(brom).toBeEnabled();
  await expect(brom).not.toBeChecked();
  await page.locator('label[for="ti_fx_story_brom"]').click();
  await expect(page.getByTestId('monitor-story-auswahl-status')).toContainText('kommt wieder');
  expect((await (await page.request.get('/api/monitor_effekte')).json()).storys_aus).toEqual([]);

  // the hallway monitor at the top always shows the live picture
  await expect(page.locator('.if_monitor_flur')).toHaveAttribute('src', '/monitor');
  // preview buttons open a second window below, the live one stays untouched
  const vorschau = page.getByTestId('monitor-effekt-vorschau');
  await expect(vorschau).toBeHidden();
  await page.locator('.bu_monitor_effekt_vorschau[data-effekt="gewitter"]').click();
  await expect(vorschau).toBeVisible();
  await expect(page.locator('.if_monitor_vorschau')).toHaveAttribute('src', '/monitor?effekt=gewitter');
  await expect(page.locator('.if_monitor_flur')).toHaveAttribute('src', '/monitor');
  // from the preview, the effect can be shown on the real monitors for a few minutes
  await page.locator('.bu_fx_test_starten').click();
  await expect(page.getByTestId('monitor-effekt-test')).toContainText('Gewitter');
  const mitTest = await (await page.request.get('/api/monitor_effekte')).json();
  expect(mitTest.test.effekt).toBe('gewitter');
  expect(mitTest.wetter.effekt).toBe('gewitter');
  // a test is a single run, not five minutes
  expect(mitTest.test.rest_ms).toBeGreaterThan(30 * 1000);
  expect(mitTest.test.rest_ms).toBeLessThan(60 * 1000);
  // the test can be stopped right where it was started (and from the hint at the top)
  const beenden = page.getByTestId('monitor-effekt-test-beenden');
  await expect(beenden).toBeVisible();
  await expect(page.locator('.bu_fx_test_starten')).toBeHidden();
  await expect(page.getByTestId('monitor-effekt-test').locator('.bu_fx_test_beenden')).toBeVisible();
  await beenden.click();
  await expect(page.getByTestId('monitor-effekt-test')).toBeHidden();
  await expect(beenden).toBeHidden();
  await expect(page.locator('.bu_fx_test_starten')).toBeVisible();
  const ohneTest = await (await page.request.get('/api/monitor_effekte')).json();
  expect(ohneTest.test).toBeUndefined();
  expect(ohneTest.wetter).toBeNull();
  // in die Bildmitte scrollen: am oberen Rand läge der Knopf unter der festen Menüleiste
  const schliessen = page.locator('.bu_monitor_effekt_vorschau[data-effekt=""]');
  await schliessen.evaluate((e) => e.scrollIntoView({block: 'center'}));
  await schliessen.click();
  await expect(vorschau).toBeHidden();
});

test('Monitor-Effekte: Schultermin eintragen, Forschertag mit drei Tagen, wieder löschen', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto('/manage_monitor');
  const form = page.getByTestId('monitor-schultermin-form');
  await expect(form).toBeVisible();
  await form.locator('.ti_fx_termin_motiv').selectOption('forschertag');
  await form.locator('.ti_fx_termin_datum').fill('2099-06-15');
  // a research day lasts three days: the end date is filled in
  await expect(form.locator('.ti_fx_termin_bis')).toHaveValue('2099-06-17');
  await form.locator('.ti_fx_termin_titel').fill('E2E-Forschertage');
  await form.locator('.bu_fx_termin_eintragen').click();
  const liste = page.getByTestId('monitor-schultermine');
  await expect(liste).toContainText('15.06.2099 – 17.06.2099');
  await expect(liste).toContainText('E2E-Forschertage');
  const stand = await (await page.request.get('/api/monitor_effekte')).json();
  expect(stand.schultermine.some((t: { titel: string, bis: string }) => t.titel === 'E2E-Forschertage' && t.bis === '2099-06-17')).toBe(true);
  await liste.locator('li', { hasText: 'E2E-Forschertage' }).locator('.bu_fx_termin_loeschen').click();
  await expect(liste).not.toContainText('E2E-Forschertage');
});

// A feast of today (e.g. Nikolaus) takes precedence over a day design – for the design tests switch it off
// for the test and back to automatic afterwards, so that they do not depend on the date they run on
const festeAus: string[] = [];
async function ohneFestHeute(page: import('@playwright/test').Page) {
  const stand = await (await page.request.get('/api/monitor_effekte')).json();
  const fest = stand.fest ? stand.fest.fest : null;
  if (fest && (await page.request.post('/api/set_monitor_fest', { data: { fest, modus: 'aus' } })).ok()) festeAus.push(fest);
}
test.afterEach(async ({ page }) => {
  while (festeAus.length) await page.request.post('/api/set_monitor_fest', { data: { fest: festeAus.pop(), modus: 'auto' } });
});

test('Monitor-Effekte: Tages-Design eintragen, gilt heute, Vorschau zeigt den Look, wieder löschen', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await ohneFestHeute(page);
  await page.goto('/manage_monitor');
  const iso = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  const heute = new Date();
  const gestern = new Date(heute.getTime() - 86400000), morgen = new Date(heute.getTime() + 86400000);
  const form = page.getByTestId('monitor-look-form');
  await expect(form).toBeVisible();
  await expect(form.locator('.ti_fx_look_design')).toHaveValue('klotzchen');
  await form.locator('.ti_fx_look_datum').fill(iso(gestern));
  await form.locator('.ti_fx_look_bis').fill(iso(morgen));
  await form.locator('.bu_fx_look_eintragen').click();
  const liste = page.getByTestId('monitor-look-termine');
  await expect(liste).toContainText('Klötzchen-Tag');
  const stand = await (await page.request.get('/api/monitor_effekte')).json();
  expect(stand.look).toBe('klotzchen');
  expect(stand.look_termine.length).toBe(1);
  // the preview window shows the look, the real monitors stay as they are
  await page.locator('.bu_fx_look_vorschau[data-look="klotzchen"]').click();
  await expect(page.locator('.if_monitor_vorschau')).toHaveAttribute('src', '/monitor?effekt=klotzchen');
  // on the monitor itself the look is switched on for the day (no preview parameter needed)
  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto('/monitor');
  await expect(page.locator('body')).toHaveClass(/look-klotzchen/, { timeout: 15000 });
  // entering and deleting a day while a monitor is running: it switches in place, without reloading the page
  await page.evaluate(() => { (window as any).__nichtNeuGeladen = true; });
  await page.request.post('/api/delete_monitor_look_termin', { data: { id: stand.look_termine[0].id } });
  await expect(page.locator('body')).not.toHaveClass(/look-klotzchen/, { timeout: 20000 });
  await expect(page.locator('.fx-look-deko')).toHaveCount(0);
  await page.request.post('/api/add_monitor_look_termin', { data: { look: 'klotzchen', datum: iso(heute), bis: '' } });
  await expect(page.locator('body')).toHaveClass(/look-klotzchen/, { timeout: 20000 });
  expect(await page.evaluate(() => (window as any).__nichtNeuGeladen)).toBe(true);
  // the entry of today stays: look it up again for the clean-up below
  stand.look_termine = (await (await page.request.get('/api/monitor_effekte')).json()).look_termine;
  await expect(page.locator('.fx-look-deko')).toHaveCount(1);
  await expect(page.locator('.klasse.look-stein').first()).toBeVisible();
  // the writing stays the monitor's normal one
  const schrift = await page.locator('.main .klasse').first().evaluate((e) => getComputedStyle(e).fontFamily);
  expect(schrift).not.toMatch(/monospace/i);
  // date range is checked
  await page.goto('/manage_monitor');
  await form.locator('.ti_fx_look_datum').fill(iso(morgen));
  await form.locator('.ti_fx_look_bis').fill(iso(gestern));
  await form.locator('.bu_fx_look_eintragen').click();
  await expect(page.locator('.fx-look-fehler')).toBeVisible();
  // delete again
  await liste.locator('li', { hasText: 'Klötzchen-Tag' }).locator('.bu_fx_look_loeschen').click();
  await expect(liste).not.toContainText('Klötzchen-Tag');
  expect((await (await page.request.get('/api/monitor_effekte')).json()).look).toBeNull();
  await page.goto('/monitor');
  await expect(page.locator('.klasse').first()).toBeVisible();
  await expect(page.locator('body')).not.toHaveClass(/look-klotzchen/);
});

test('Monitor-Effekte: nur für Monitore und Monitor-Verwaltung', async ({ page }) => {
  await login(page, ACCOUNTS.schueler);
  expect((await page.request.get('/api/monitor_effekte')).status()).not.toBe(200);
  expect((await page.request.post('/api/set_monitor_effekte', { data: { an: 'nein' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/set_monitor_storys', { data: { an: 'nein' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/set_monitor_story_pausen', { data: { pausen: '' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/set_monitor_story_an', { data: { story: 'brom', an: 'nein' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/add_monitor_look_termin', { data: { look: 'klotzchen', datum: '2099-01-01' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/delete_monitor_look_termin', { data: { id: 'x' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/add_monitor_schultermin', { data: { datum: '2099-01-01', motiv: 'adventskonzert' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/delete_monitor_schultermin', { data: { id: 'x' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/monitor_effekte_test', { data: { effekt: 'sturm' } })).status()).not.toBe(200);
  expect((await page.request.post('/api/set_monitor_storys_ausserhalb', { data: { anzahl: 3 } })).status()).not.toBe(200);
  expect((await page.request.post('/api/set_monitor_fest', { data: { fest: 'nikolaus', modus: 'aus' } })).status()).not.toBe(200);
});

test('Monitor-Effekte: Storys und Effekte laufen auch im Tages-Design', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await ohneFestHeute(page);
  await page.setViewportSize({ width: 1280, height: 720 });
  // in the preview, design and story together
  await page.goto('/monitor?effekt=ufo,klotzchen');
  await expect(page.locator('body')).toHaveClass(/look-klotzchen/, { timeout: 15000 });
  await expect(page.locator('[data-fx-story]')).toHaveCount(1, { timeout: 25000 });
  // on the monitor: the day's design is on, a test of a story in the school shows the story and keeps the design
  const iso = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  await page.request.post('/api/add_monitor_look_termin', { data: { look: 'klotzchen', datum: iso(new Date()), bis: '' } });
  try {
    await page.request.post('/api/monitor_effekte_test', { data: { effekt: 'ufo' } });
    const stand = await (await page.request.get('/api/monitor_effekte')).json();
    expect(stand.story).toBe('ufo');
    expect(stand.look).toBe('klotzchen');
    // on design days there are no stories in the day plan (only the design); a weather test takes precedence over the design
    expect(stand.storys_ruhen).toBe(true);
    expect(stand.storyplan).toEqual([]);
    await page.request.post('/api/monitor_effekte_test', { data: { effekt: 'gewitter' } });
    const wetter = await (await page.request.get('/api/monitor_effekte')).json();
    expect(wetter.wetter.effekt).toBe('gewitter');
    expect(wetter.look ?? null).toBeNull();
    // a special day (feast, school event) also takes precedence over the design
    await page.request.post('/api/monitor_effekte_test', { data: { effekt: 'nikolaus' } });
    const fest = await (await page.request.get('/api/monitor_effekte')).json();
    expect(fest.fest.fest).toBe('nikolaus');
    expect(fest.look ?? null).toBeNull();
    await page.request.post('/api/monitor_effekte_test', { data: { effekt: 'ufo' } });
    await page.goto('/monitor');
    await expect(page.locator('body')).toHaveClass(/look-klotzchen/, { timeout: 15000 });
    await expect(page.locator('[data-fx-story]')).toHaveCount(1, { timeout: 25000 });
  } finally {
    await page.request.post('/api/monitor_effekte_test', { data: { effekt: '' } });
    const t = (await (await page.request.get('/api/monitor_effekte')).json()).look_termine || [];
    for (const x of t) await page.request.post('/api/delete_monitor_look_termin', { data: { id: x.id } });
  }
});

test('Monitor-Effekte: Storys außerhalb der Pausen einstellen', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto('/manage_monitor');
  const feld = page.locator('.ti_fx_ausserhalb');
  await expect(feld).toBeVisible();
  try {
    await feld.fill('5');
    await page.locator('.bu_fx_ausserhalb_speichern').click();
    await expect(page.locator('.fx-ausserhalb-status')).toHaveText('Gespeichert.');
    const stand = await (await page.request.get('/api/monitor_effekte')).json();
    expect(stand.storys_ausserhalb).toBe(5);
    expect((await page.request.post('/api/set_monitor_storys_ausserhalb', { data: { anzahl: 99 } })).status()).not.toBe(200);
  } finally {
    await page.request.post('/api/set_monitor_storys_ausserhalb', { data: { anzahl: 0 } });
  }
});

test('Monitor-Effekte: Feste und besondere Tage – Übersicht und eigener Termin', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.goto('/manage_monitor');
  const zeile = page.getByTestId('monitor-fest-nikolaus');
  await expect(zeile).toBeVisible();
  await expect(page.getByTestId('monitor-feste').locator('tbody tr')).toHaveCount(7);
  try {
    await zeile.locator('.ti_fx_fest_modus').selectOption('eigen');
    const tag = new Date(Date.now() + 10 * 86400000).toISOString().slice(0, 10);
    const [j, m, t] = tag.split('-');
    await zeile.locator('.ti_fx_fest_von').fill(tag);
    await zeile.locator('.bu_fx_fest_speichern').click();
    await expect(page.getByTestId('monitor-fest-nikolaus').locator('.fx-fest-wann')).toContainText(`${t}.${m}.${j}`);
    await page.getByTestId('monitor-fest-nikolaus').locator('.ti_fx_fest_modus').selectOption('aus');
    await page.getByTestId('monitor-fest-nikolaus').locator('.bu_fx_fest_speichern').click();
    await expect(page.getByTestId('monitor-fest-nikolaus').locator('.fx-fest-wann')).toContainText('ausgeschaltet');
    expect((await page.request.post('/api/set_monitor_fest', { data: { fest: 'nikolaus', modus: 'eigen', von: '2099-12-01', bis: '2099-03-01' } })).status()).not.toBe(200);
    expect((await page.request.post('/api/set_monitor_fest', { data: { fest: 'gibtsnicht', modus: 'aus' } })).status()).not.toBe(200);
  } finally {
    await page.request.post('/api/set_monitor_fest', { data: { fest: 'nikolaus', modus: 'auto' } });
  }
});

test('Monitor-Effekte: Bahnhofs-Tag – das Laufband sagt nur, was in der Kachel steht', async ({ page }) => {
  await login(page, ACCOUNTS.admin);
  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto('/monitor?look=bahnhof');
  await expect(page.locator('body.look-bahnhof')).toHaveCount(1);
  await expect(page.locator('.klasse .fx-bh-band, .klasse .fx-bh-ruhe').first()).toBeAttached({ timeout: 10000 });
  // Einträge wie im Vertretungsplan (alt durchgestrichen, neu fett) in zwei Kacheln legen
  const namen = await page.evaluate(() => {
    const L = (a: string | null, n: string | null) => (a ? `<s>${a}</s>` : '') + (n ? `<b>${n}</b>` : '');
    const zeile = (st: string, f: (string | null)[], l: (string | null)[], r: (string | null)[], text = '') =>
      `<tr><td><b>${st}</b></td><td></td><td>${L(f[0], f[1])}</td><td>${L(l[0], l[1])}</td><td>${L(r[0], r[1])}</td></tr>` +
      (text ? `<tr><td></td><td class="vertretungs_text" colspan="4"><span>${text}</span></td></tr>` : '');
    const k = Array.from(document.querySelectorAll('.main .klasse')).slice(0, 2);
    const inhalt = [
      zeile('5.', ['Ge', null], ['Kr', null], ['204', null], 'Entfall'),
      zeile('2.', ['Ma', 'Ma'], ['Cl', 'Ha'], ['112', '112'], 'Aufgaben im Lernraum') + zeile('3.', [null, 'Bio'], [null, 'Wn'], ['301', '118']),
    ];
    k.forEach((el, i) => {
      let c = el.querySelector('.content');
      if (!c) { c = document.createElement('div'); c.className = 'content'; el.appendChild(c); }
      c.innerHTML = `<table>${inhalt[i]}</table>`;
    });
    return k.map((el) => el.querySelector('h3')!.textContent!.trim());
  });
  const band = (name: string) => page.locator('.main .klasse', { has: page.locator('h3', { hasText: name }) }).locator('.fx-bh-band');
  // kommt der Plan an, verschwindet der Werbetext sofort (nicht erst nach Sekunden über den Zeilen)
  const kachel0 = page.locator('.main .klasse', { has: page.locator('h3', { hasText: namen[0] }) });
  await expect(kachel0.locator('.fx-bh-ruhe')).toHaveCount(0, { timeout: 1500 });
  await expect(band(namen[0])).toHaveAttribute('data-text', /^Fällt aus: Ge in der 5\. Stunde\. Grund: [^.]+\.$/, { timeout: 10000 });
  await expect(band(namen[1])).toHaveAttribute('data-text',
    'Ersatzverkehr in der 2. Stunde: Ma mit Ha statt Cl. Hinweis: Aufgaben im Lernraum.   +++   Gleiswechsel! Bio in der 3. Stunde heute in Raum 118 statt 301.');
  // nie eine erfundene Verspätung
  const alle = await page.locator('.main .klasse .fx-bh-band').evaluateAll((els) => els.map((e) => (e as HTMLElement).dataset.text || ''));
  for (const t of alle) expect(t).not.toMatch(/Verspätung|Minuten/);
  // Kacheln ohne Änderung: kein Laufband, ein fester Hinweis
  const ohne = page.locator('.main .klasse:not(:has(table)) ');
  if (await ohne.count()) {
    await expect(ohne.first().locator('.fx-bh-band')).toHaveCount(0);
    await expect(ohne.first().locator('.fx-bh-ruhe')).toHaveText(/Planmäßiger Betrieb|Verspätung|Fahrplan|Bahnsteigkante|Hausaufgaben/);
    await expect(ohne.first().locator('.fx-bh-ruhe')).not.toHaveText(/Mensa|Cafeteria/);
  }
  // die Züge haben eine eigene Leinwand unter den Kacheln
  await expect(page.locator('.fx-look-deko.fx-bh canvas')).toHaveCount(1);
});

// Seit dem 1.12. zeigen alle Flur-Monitore das neue Design – die Tages-Designs müssen dort laufen (die Testumgebung stellt
// erst später um, darum hier mit ?design=neu)
for (const look of ['bahnhof', 'flughafen', 'kreide', 'klotzchen', 'adventskonzert']) {
  test(`Monitor-Effekte: Tages-Design ${look} im neuen Monitor`, async ({ page }) => {
    await login(page, ACCOUNTS.admin);
    await page.setViewportSize({ width: 1280, height: 720 });
    await page.goto(`/monitor?design=neu&look=${look}`);
    await expect(page.getByTestId('monitor-neu')).toBeVisible();
    await expect(page.locator('body')).toHaveClass(new RegExp(`look-${look}`), { timeout: 15000 });
    await expect(page.locator('body')).toHaveClass(/fx-neu/);
    if (look === 'bahnhof' || look === 'flughafen' || look === 'adventskonzert') {
      // leere Kacheln: ein stehender Satz, keine Werbung für Mensa oder Cafeteria
      const leer = page.locator('.mn-kachel:not(:has(.mn-zeile)) > .fx-bh-ruhe').first();
      await expect(leer).toBeVisible({ timeout: 10000 });
      await expect(leer).not.toHaveText(/Mensa|Cafeteria/);
      // die Szene steht in der Kopfzeile, über den Kacheln
      const szene = page.locator('.fx-look-deko.fx-bh canvas');
      await expect(szene).toBeVisible({ timeout: 10000 });
      const s = (await szene.boundingBox())!, raster = (await page.locator('.mn-raster').boundingBox())!;
      expect(s.y + s.height).toBeLessThanOrEqual(raster.y + 1);
    }
    // der Hinweis auf das Farbschema fehlt an Design-Tagen
    await expect(page.locator('.mn-schema')).toBeHidden();
    // Klassennamen bleiben sichtbar
    await expect(page.locator('.mn-kachel h2').first()).toBeVisible();
    await page.waitForTimeout(1500);
  });
}
