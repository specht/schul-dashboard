import { test, expect, apiLogin, login, dashboardDialog, ACCOUNTS } from './fixtures';
import { request as playwrightRequest, APIRequestContext, Page, TestInfo } from '@playwright/test';
import { git, newRepo, edit, setVersion, release, commitAll } from './lernapps-repos';

// Lern-Apps, publishing (doc/Lern-Apps.md, »Veröffentlichen«;
// include/lernapp_publish.rb, lernapp_versions.rb): the dashboard fetches a
// registered app's repository, checks every branch and tag, shows each
// checked version in a preview, the teacher hands in the first one (and every
// one that changes what was approved) for the review, publishes what she
// chooses – also an earlier version again – and the app's address serves
// exactly that commit.
//
// The repositories: the tests copy the tier-0 example (test/lernapps, mounted
// at /lernapps) into a new git repository and push it to /remotes, where the
// test stack's dashboard fetches »https://codeberg.org/lehrkraft/<id>« from
// (LERNAPPS_GIT_REWRITE in src/ruby/test/credentials.rb).

const DASHBOARD = 'http://localhost:8125';
// LERNAPPS_FETCH_SECONDS in the test stack (60 in production)
const LIMIT = 5500;
const pause = () => new Promise((resolve) => setTimeout(resolve, LIMIT));
const appUrl = (id: string) => `http://${id}.apps.localhost:8125/`;

function appId(testInfo: TestInfo, tag: string) {
  return `v${Date.now().toString(36)}-${testInfo.project.name === 'mobile' ? 'm' : 'd'}-${tag}`;
}

async function register(baseURL: string | undefined, id: string, repo: string, o: { private?: boolean } = {}) {
  const teacher = await playwrightRequest.newContext({ baseURL });
  await apiLogin(teacher, ACCOUNTS.teacher);
  const r = await teacher.post('/api/lernapp_register', {
    data: {
      id, title: `Einmaleins ${id}`, subject: 'Mathematik', repo, repo_private: !!o.private,
      level: 0, capabilities: [], rights_confirmed: true,
    },
  });
  expect((await r.json()).ok).toBe(true);
  const admin = await playwrightRequest.newContext({ baseURL });
  await apiLogin(admin, ACCOUNTS.admin);
  return { teacher, admin };
}

async function enable(admin: APIRequestContext, id: string) {
  expect((await admin.post('/api/lernapp_enable', { data: { id } })).status()).toBe(200);
}

async function remove(c: { teacher: APIRequestContext; admin: APIRequestContext }, id: string) {
  expect((await c.admin.post('/api/lernapp_delete', { data: { id } })).status()).toBe(200);
  await c.admin.dispose();
  await c.teacher.dispose();
}

// what the app's AI does: ask for a check (curl -X POST), then read status.json
async function fetchNow(request: APIRequestContext, id: string) {
  const r = await request.post(`${DASHBOARD}/api/lernapp/${id}/fetch`);
  expect([200, 429]).toContain(r.status());
}

async function status(request: APIRequestContext, id: string, query = '') {
  const r = await request.get(`${DASHBOARD}/lernapps/${id}/status.json${query}`);
  expect(r.status()).toBe(200);
  return r.json();
}

// waits until status.json has a version the branch or tag points to (checked)
async function tagStatus(request: APIRequestContext, id: string, tag: string) {
  let found: any = null;
  await expect.poll(async () => {
    const s = await status(request, id);
    found = s.running ? null : s.versions.find((t: any) => t.refs.includes(tag)) || null;
    return found !== null;
  }, { timeout: 20000 }).toBe(true);
  return found;
}

async function openOwnApp(page: Page, id: string) {
  await page.goto('/lernapps#meine');
  await page.reload(); // (the same address with #… doesn't load it again)
  await page.locator(`#lernapps_list .pv-la-row[data-id="${id}"] .pv-lrow-title`).click();
  const modal = page.locator('#lernappInfoModal');
  await expect(modal).toBeVisible();
  return modal;
}

test('Lern-Apps veröffentlichen: geprüft, in der Vorschau, freigegeben, von der Lehrkraft veröffentlicht – die Adresse zeigt genau diese Version', async ({ page, newUserPage, request, baseURL }, testInfo) => {
  test.setTimeout(120000);
  const id = appId(testInfo, 'pub');
  const r = newRepo(id);
  release(r, '1.0.0', 'v1.0.0');
  const c = await register(baseURL, id, r.repo);
  try {
    // the AI asks for a check and reads the result: the first version needs
    // the review; tag and branch on one commit are one version, by the tag
    await fetchNow(request, id);
    const v1 = await tagStatus(request, id, 'v1.0.0');
    expect(v1).toMatchObject({ tag: 'v1.0.0', kind: 'tag', refs: ['v1.0.0', 'main'], check: 'ok', status: 'neu', needs_approval: true, approval_reasons: ['Erste Version der App.'] });
    expect(v1.preview).toBe(`http://vorschau.apps.localhost:8125/${id}/${v1.commit}/`);
    const s = await status(request, id);
    expect(s.versions).toHaveLength(1);
    expect(s).toMatchObject({ default_branch: 'main', live: null });

    // the preview: the app in a subfolder, running on its own (no dashboard),
    // only with the login (the app's teacher and the review)
    const nobody = await playwrightRequest.newContext();
    expect((await nobody.get(v1.preview)).status()).toBe(401);
    await nobody.dispose();
    const preview = await newUserPage();
    await login(preview, ACCOUNTS.teacher);
    await preview.goto(v1.preview);
    await preview.waitForURL(v1.preview);
    expect(await preview.evaluate(() => (window as any).LernApp.ready())).toMatchObject({ online: false, level: 0 });
    await expect(preview.locator('#aufgabe')).toHaveText(/×/);
    // only checked versions, nothing beside them
    expect((await preview.request.get(`http://vorschau.apps.localhost:8125/${id}/${v1.commit}/README.md`)).status()).toBe(404);
    expect((await preview.request.get(`http://vorschau.apps.localhost:8125/${id}/`)).status()).toBe(404);

    // the teacher tries it and hands it in
    await login(page, ACCOUNTS.teacher);
    let modal = await openOwnApp(page, id);
    const versions = modal.getByTestId('la_versions');
    const first = versions.locator('[data-tag="v1.0.0"]');
    await expect(first.getByTestId('la_version_state')).toHaveText('Braucht die Freigabe');
    await expect(first.getByTestId('la_version_origin')).toContainText(`Tag, auch main, ${v1.commit.slice(0, 7)}`);
    await expect(first.getByTestId('la_version_reasons')).toContainText('Erste Version der App.');
    await expect(first.getByTestId('la_publish')).toHaveCount(0);
    await first.getByTestId('la_version_submit').click();
    await dashboardDialog(page).getByRole('button', { name: 'Zur Freigabe geben' }).click();
    await expect(first.getByTestId('la_version_state')).toHaveText('Wartet auf Freigabe');
    await expect(first.getByTestId('la_version_submit')).toHaveCount(0);
    await expect(modal.getByTestId('la_next')).toHaveAttribute('data-stage', 'wartet_freigabe');

    // the review: registration and first version in one step (»Freigeben«)
    const admin = await newUserPage();
    await login(admin, ACCOUNTS.admin);
    await admin.goto('/lernapps_admin');
    await admin.locator(`.pv-la-row[data-id="${id}"] .pv-lrow-title`).click();
    const review = admin.locator('#lernappReviewModal');
    const row = review.locator('[data-testid="la_version"][data-tag="v1.0.0"]');
    await expect(row.getByTestId('la_version_state')).toHaveText('Wartet auf Freigabe');
    await expect(row.getByTestId('la_version_reasons')).toContainText('Erste Version der App.');
    await expect(row.getByTestId('la_preview')).toHaveAttribute('href', v1.preview);
    await expect(row).toContainText('Wird mit »Freigeben« unten zusammen mit der Anmeldung freigegeben');
    await expect(row.getByTestId('la_version_approve')).toHaveCount(0);
    await review.locator('#bu_perform_enable_lernapp').click();
    await dashboardDialog(admin).getByRole('button', { name: 'Freigeben' }).click();
    await expect(review).toBeHidden();
    expect((await tagStatus(request, id, 'v1.0.0')).status).toBe('bereit');

    // the teacher publishes
    modal = await openOwnApp(page, id);
    await expect(versions.getByTestId('la_versions_live')).toHaveText('Noch keine Version veröffentlicht.');
    await versions.locator('[data-tag="v1.0.0"]').getByTestId('la_publish').click();
    const confirm = dashboardDialog(page);
    await expect(confirm).toContainText('v1.0.0');
    await confirm.getByRole('button', { name: 'Veröffentlichen' }).click();
    await expect(versions.getByTestId('la_versions_live')).toHaveText('Live: v1.0.0');
    expect((await status(request, id)).live).toBe('v1.0.0');
    // its address serves it, as an app of the platform (with the login)
    const app = await newUserPage();
    await login(app, ACCOUNTS.teacher);
    await app.goto(appUrl(id));
    let info: any = null;
    await expect.poll(async () => {
      try {
        info = await app.evaluate(() => (window as any).LernApp.ready());
      } catch (e) {
        info = null;
      }
      return info !== null && app.url().startsWith(appUrl(id));
    }, { timeout: 15000 }).toBe(true);
    expect(info).toMatchObject({ online: true, level: 0, role: 'teacher' });
    await expect(app.locator('h1')).toHaveText('Einmaleins');

    // a new version: checked on »Jetzt prüfen«, nothing changed that the
    // review approved – the teacher publishes it herself
    edit(r.work, 'index.html', (s) => s.replace('<h1>Einmaleins</h1>', '<h1>Einmaleins 2</h1>'));
    setVersion(r.work, '1.1.0');
    release(r, '1.1.0', 'v1.1.0');
    await page.waitForTimeout(LIMIT); // one check on request at a time per app
    await versions.getByTestId('la_fetch_now').click();
    const row2 = versions.locator('[data-tag="v1.1.0"]');
    await expect(row2.getByTestId('la_version_state')).toHaveText('Bereit zum Veröffentlichen', { timeout: 20000 });
    await row2.getByTestId('la_publish').click();
    await dashboardDialog(page).getByRole('button', { name: 'Veröffentlichen' }).click();
    await expect(versions.getByTestId('la_versions_live')).toHaveText('Live: v1.1.0');
    await app.reload();
    await expect(app.locator('h1')).toHaveText('Einmaleins 2');

    // without a tag: the newest commit of the branch, published when she
    // chooses – the app keeps running v1.1.0 until then
    edit(r.work, 'index.html', (s) => s.replace('<h1>Einmaleins 2</h1>', '<h1>Einmaleins 3</h1>'));
    commitAll(r.work, 'nur auf main');
    git(r.work, 'push', '-q', r.bare, 'HEAD:main');
    await page.waitForTimeout(LIMIT);
    await versions.getByTestId('la_fetch_now').click();
    const tip = versions.locator('[data-tag="main"]');
    await expect(tip.getByTestId('la_version_state')).toHaveText('Bereit zum Veröffentlichen', { timeout: 20000 });
    await expect(tip.getByTestId('la_version_origin')).toContainText('Branch, ');
    await app.reload();
    await expect(app.locator('h1')).toHaveText('Einmaleins 2');
    await tip.getByTestId('la_publish').click();
    await dashboardDialog(page).getByRole('button', { name: 'Veröffentlichen' }).click();
    await expect(versions.getByTestId('la_versions_live')).toHaveText('Live: main');
    await app.reload();
    await expect(app.locator('h1')).toHaveText('Einmaleins 3');

    // an earlier version back
    const old = versions.locator('[data-tag="v1.0.0"]');
    await expect(old.getByTestId('la_version_state')).toHaveText('War live');
    await old.getByTestId('la_publish').click();
    await dashboardDialog(page).getByRole('button', { name: 'Wieder veröffentlichen' }).click();
    await expect(versions.getByTestId('la_versions_live')).toHaveText('Live: v1.0.0');
    await app.reload();
    await expect(app.locator('h1')).toHaveText('Einmaleins');
  } finally {
    await remove(c, id);
  }
  // gone with the registration
  expect((await request.get(`${DASHBOARD}/lernapps/${id}/status.json`)).status()).toBe(404);
});

test('Lern-Apps veröffentlichen: was die Prüfung ablehnt und was wieder zur Freigabe muss', async ({ request, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  test.setTimeout(120000);
  const id = appId(testInfo, 'regeln');
  const r = newRepo(id);
  release(r, '1.0.0', 'v1.0.0');
  const c = await register(baseURL, id, r.repo);
  const check = async (tag: string) => {
    await fetchNow(request, id);
    return tagStatus(request, id, tag);
  };
  try {
    const v1 = await check('v1.0.0');
    // only once a minute
    const again = await request.post(`${DASHBOARD}/api/lernapp/${id}/fetch`);
    expect(again.status()).toBe(429);
    expect((await again.json()).message).toContain('Versuche es gleich noch einmal');
    expect((await request.post(`${DASHBOARD}/api/lernapp/gibt-es-nicht/fetch`)).status()).toBe(404);
    // the teacher can't publish what needs the review; she hands it in (once)
    expect(v1.status).toBe('neu');
    expect((await c.teacher.post('/api/lernapp_publish', { data: { id, commit: v1.commit } })).status()).not.toBe(200);
    expect((await c.teacher.post('/api/lernapp_version_submit', { data: { id, commit: v1.commit } })).status()).toBe(200);
    expect((await tagStatus(request, id, 'v1.0.0')).status).toBe('wartet auf Freigabe');
    expect((await c.teacher.post('/api/lernapp_version_submit', { data: { id, commit: v1.commit } })).status()).not.toBe(200);
    expect((await c.teacher.post('/api/lernapp_publish', { data: { id, commit: v1.commit } })).status()).not.toBe(200);
    // »Freigeben« gives the registration together with the version handed in
    await enable(c.admin, id);
    expect((await tagStatus(request, id, 'v1.0.0')).status).toBe('bereit');
    expect((await c.teacher.post('/api/lernapp_publish', { data: { id, commit: v1.commit } })).status()).toBe(200);

    // a server elsewhere: fails the check (a tag needn't fit »version« in
    // lernapp.json, which still says 1.0.0)
    edit(r.work, 'index.html', (s) => s.replace('</head>', '  <script src="https://cdn.example.org/x.js"></script>\n</head>'));
    release(r, '2.0.0', 'anderer Server');
    await pause();
    const bad = await check('v2.0.0');
    expect(bad.check).toBe('fehler');
    expect(bad.status).toBeNull();
    const texts = bad.messages.map((m: any) => `${m.datei}:${m.zeile || ''} ${m.text}`).join('\n');
    expect(texts).toMatch(/index\.html:\d+ lädt von einem anderen Server/);
    expect(texts).not.toContain('»version«');
    expect(bad.preview).toBeUndefined();
    expect((await c.teacher.post('/api/lernapp_publish', { data: { id, commit: bad.commit } })).status()).not.toBe(200);

    // fixed, but now with a level and a purpose: back to the review
    edit(r.work, 'index.html', (s) => s.replace(/\s*<script src="https:\/\/cdn\.example\.org\/x\.js"><\/script>/, ''));
    setVersion(r.work, '2.0.1', { level: 1, purpose: 'Die App merkt sich deine beste Serie.' });
    release(r, '2.0.1', 'Stufe 1');
    await pause();
    const changed = await check('v2.0.1');
    expect(changed).toMatchObject({ check: 'ok', status: 'neu', needs_approval: true });
    expect(changed.approval_reasons).toEqual(['Die Stufe ändert sich (0 → 1).', 'Der Zweck (»purpose«) ändert sich.']);
    expect((await c.teacher.post('/api/lernapp_publish', { data: { id, commit: changed.commit } })).status()).not.toBe(200);
    // handed in, returned with a note
    expect((await c.admin.post('/api/lernapp_version_return', { data: { id, commit: changed.commit, note: 'x' } })).status()).not.toBe(200);
    expect((await c.teacher.post('/api/lernapp_version_submit', { data: { id, commit: changed.commit } })).status()).toBe(200);
    expect((await (await c.admin.post('/api/lernapp_version_return', { data: { id, commit: changed.commit, note: '' } })).json()).ok).toBe(false);
    expect((await c.admin.post('/api/lernapp_version_return', { data: { id, commit: changed.commit, note: 'Bitte erst mit der Fachschaft klären.' } })).status()).toBe(200);
    const returned = (await status(request, id)).versions.find((t: any) => t.commit === changed.commit);
    expect(returned).toMatchObject({ status: 'zurückgegeben', note: 'Bitte erst mit der Fachschaft klären.' });

    // a moved tag: the live version stays, as an earlier one (no name
    // points to it any more); the tag's new commit is a version of its own
    git(r.work, 'tag', '-f', 'v1.0.0');
    git(r.work, 'push', '-q', '-f', '--tags', r.bare, 'HEAD:main');
    // any branch name, too
    git(r.work, 'push', '-q', r.bare, 'HEAD:idee/neu');
    await pause();
    const before = (await status(request, id)).fetched_at;
    await fetchNow(request, id);
    await expect.poll(async () => { const s = await status(request, id); return !s.running && s.fetched_at !== before; }, { timeout: 20000 }).toBe(true);
    const after = await status(request, id);
    expect(after.versions.find((t: any) => t.commit === v1.commit)).toMatchObject({ tag: 'v1.0.0', refs: [], live: true });
    expect(after.versions.find((t: any) => t.commit === changed.commit).refs.sort()).toEqual(['idee/neu', 'main', 'v1.0.0', 'v2.0.1']);
    expect(after.live).toBe('v1.0.0');

    // the review can make every version wait
    expect((await c.admin.post('/api/lernapp_review_every_version', { data: { id, on: true } })).status()).toBe(200);
    setVersion(r.work, '2.1.0', { level: 0, purpose: undefined });
    release(r, '2.1.0', 'zurück auf Stufe 0');
    await pause();
    const every = await check('v2.1.0');
    expect(every.status).toBe('neu');
    expect(every.approval_reasons).toEqual(['Die Administration gibt jede Version dieser App selbst frei.']);
    expect((await c.teacher.post('/api/lernapp_publish', { data: { id, commit: every.commit } })).status()).not.toBe(200);
    // what was approved or published before may still go live: back to v1
    // after another version
    expect((await c.admin.post('/api/lernapp_version_approve', { data: { id, commit: every.commit } })).status()).toBe(200);
    expect((await c.teacher.post('/api/lernapp_publish', { data: { id, commit: every.commit } })).status()).toBe(200);
    expect((await c.teacher.post('/api/lernapp_publish', { data: { id, commit: v1.commit } })).status()).toBe(200);
    expect((await status(request, id)).live).toBe('v1.0.0');
  } finally {
    await remove(c, id);
  }
});

test('Lern-Apps veröffentlichen: bei einem privaten Repository nur mit Statusschlüssel', async ({ request, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'request checks, once');
  const id = appId(testInfo, 'privat');
  const c = await register(baseURL, id, `https://codeberg.org/lehrkraft/${id}`, { private: true });
  try {
    expect((await request.get(`${DASHBOARD}/lernapps/${id}/status.json`)).status()).toBe(403);
    // the teacher sees the key with her app's versions
    const versions = (await (await c.teacher.post('/api/lernapp_versions', { data: { id } })).json()).versions;
    expect(versions.status_key).toMatch(/^[0-9a-z]{24}$/);
    expect((await request.get(`${DASHBOARD}/lernapps/${id}/status.json?schluessel=falsch`)).status()).toBe(403);
    const s = await status(request, id, `?schluessel=${versions.status_key}`);
    expect(s).toMatchObject({ id, versions: [], live: null });
    // another teacher's app: not hers to see
    const other = await playwrightRequest.newContext({ baseURL });
    await apiLogin(other, 'fachraum@beispielschule.de');
    expect((await other.post('/api/lernapp_versions', { data: { id } })).status()).not.toBe(200);
    await other.dispose();
  } finally {
    await remove(c, id);
  }
});
