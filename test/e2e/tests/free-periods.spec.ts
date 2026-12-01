import { test, expect, login, ACCOUNTS } from './fixtures';

// New design, the phone's day: free periods show as empty blocks as tall as
// that many lessons, so a gap of two periods looks like one. Counted in the
// period grid of the entry after the gap (the school has several), only whole
// periods; overlaps and events not bound to periods count as busy; before the
// first entry of a late day too; between events by the clock.

test.afterEach(async ({ page }) => {
  await page.request.post('/api/set_ui_preview', { data: { mode: 'off' } }).catch(() => {});
});

test('Tag am Handy: Freistunden als leere Blöcke', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'mobile', 'die Tagesansicht am Handy');
  await login(page, ACCOUNTS.admin);
  await page.request.post('/api/set_ui_preview', { data: { mode: 'on' } });
  await page.goto('/');
  await expect(page.locator('#pv_agenda')).toBeVisible();
  const result = await page.evaluate(() => {
    const w = window as any;
    const grids: [string, string][][] = w.PV_PERIOD_GRIDS;
    const day = new Date(2026, 11, 2);
    const at = (hm: string) => { const [h, m] = hm.split(':').map(Number); const d = new Date(day); d.setHours(h, m, 0, 0); return d; };
    const lesson = (p: [string, string], q: [string, string] = p, label = 'Ma') =>
      ({ start: at(p[0]), end: at(q[1]), allDay: false, title: label, extendedProps: { lesson: true, label_short: label, label_lang: label, count: 1 } });
    const event = (a: string, b: string) =>
      ({ start: at(a), end: at(b), allDay: false, title: 'Termin', extendedProps: { is_event: true, event_title: 'Termin', label_short: 'Termin', label_lang: 'Termin' } });
    const render = (entries: any[]) => {
      const box = w.$('<div class="pv-agenda">').appendTo('#pv_agenda');
      w.preview_agenda_fill_day(box, day, entries, new Date(2000, 0, 1), () => () => {});
      const blocks = box.find('.pv-ag-free').toArray().map((b: HTMLElement) => ({
        label: b.querySelector('.pv-ag-free-label')!.textContent, n: parseInt(getComputedStyle(b).getPropertyValue('--n'), 10), h: b.offsetHeight }));
      const lines = box.find('.pv-ag-gap').toArray().map((g: HTMLElement) => g.textContent);
      box.remove();
      return { blocks, lines };
    };
    const g = grids[0];
    const other = grids.find((x) => JSON.stringify(x[2]) !== JSON.stringify(g[2]));
    return {
      grids: grids.length,
      // a grid's place is the period's number; the 0th is not used
      // 1st, then 4th: the 2nd and 3rd free, one block of two
      gap: render([lesson(g[1]), lesson(g[4])]),
      // a late day: from the 3rd period on (the 0th never counts)
      late: render([lesson(g[3])]),
      // overlapping entries make no gap; an event in the middle of free
      // periods leaves only the whole periods around it free
      overlap: render([lesson(g[1], g[2]), lesson(g[2]), lesson(g[3])]),
      event: render([lesson(g[1]), event(w.preview_mm(w.preview_hm(g[2][0]) + 10), w.preview_mm(w.preview_hm(g[2][1]) - 10)), lesson(g[5])]),
      // only events: by the clock (no period starts there)
      events: (() => {
        // off every period's edge (7 minutes past a period's start)
        const t = (p: [string, string], d: number) => w.preview_mm(w.preview_hm(p[0]) + d);
        const r = render([event(t(g[1], 7), t(g[1], 30)), event(t(g[4], 7), t(g[4], 30))]);
        return { ...r, expected: t(g[1], 30) + '–' + t(g[4], 7) + ' frei', n: Math.floor((w.preview_hm(g[4][0]) - w.preview_hm(g[1][0]) - 23) / 45) };
      })(),
      // another grid: the gap in the rhythm of the lesson after it
      mixed: other ? render([lesson(g[1]), lesson(other[5])]) : null,
      // a lesson in the 1st period: nothing free before it (not the 0th)
      early: render([lesson(g[1]), lesson(g[2])]),
      other: other ? other.map((p) => p[0]) : null,
    };
  });
  expect(result.grids).toBeGreaterThan(0);
  expect(result.gap.blocks).toHaveLength(1);
  expect(result.gap.blocks[0].label).toBe('2.–3. Stunde frei');
  expect(result.gap.blocks[0].n).toBe(2);
  expect(result.late.blocks.map((b) => b.label)).toEqual(['1.–2. Stunde frei']);
  // two periods twice as tall as one
  expect(result.late.blocks[0].h).toBeGreaterThan(100);
  expect(result.overlap.blocks).toHaveLength(0);
  expect(result.event.blocks.map((b) => b.label)).toEqual(['3.–4. Stunde frei']);
  expect(result.events.blocks).toHaveLength(1);
  expect(result.events.blocks[0].label).toBe(result.events.expected);
  expect(result.events.blocks[0].n).toBe(result.events.n);
  if (result.mixed) expect(result.mixed.blocks[0].label).toMatch(/^2\.–4\. Stunde frei$/);
  expect(result.early.blocks).toHaveLength(0);
});
