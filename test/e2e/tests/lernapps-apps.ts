import { expect, apiLogin, ACCOUNTS } from './fixtures';
import { request as playwrightRequest, APIRequestContext, TestInfo } from '@playwright/test';
import { newRepo, release, setVersion } from './lernapps-repos';
import * as fs from 'fs';
import * as path from 'path';

// A published Lern-App for a test (lernapps-freischalten, lernapps-hausaufgaben),
// registered by Torstenson and enabled by the review through the API; removed
// with its assignments at the end.
const DOMAIN = 'apps.localhost'; // src/ruby/test/credentials.rb
const appUrl = (id: string) => `http://${id}.${DOMAIN}:8125/`; // scheme and port of WEB_ROOT

function appId(testInfo: TestInfo, tag: string) {
  return `t${Date.now().toString(36)}-${testInfo.project.name === 'mobile' ? 'm' : 'd'}-${tag}`;
}

// an active app as teachers find it under »Alle Apps«: a repository with
// v1.0.0 (tier 0, microphone), registered, checked, the version handed in, the
// app enabled (with the version) and the version published – all through the API (only
// registered with enable: false)
export async function activeApp(baseURL: string | undefined, testInfo: TestInfo, tag: string,
  o: { enable?: boolean; publish?: boolean; manifest?: object; files?: Record<string, Buffer> } = {}) {
  const id = appId(testInfo, tag);
  const title = `Terzen ${id}`;
  const r = newRepo(id);
  setVersion(r.work, '1.0.0', { capabilities: ['microphone'], title, ...(o.manifest || {}) });
  // more files, with their licence
  for (const [name, content] of Object.entries(o.files || {})) {
    fs.mkdirSync(path.dirname(path.join(r.work, name)), { recursive: true });
    fs.writeFileSync(path.join(r.work, name), content);
    fs.appendFileSync(path.join(r.work, 'REUSE.toml'),
      `\n[[annotations]]\npath = "${name}"\nSPDX-FileCopyrightText = "2026 Test"\nSPDX-License-Identifier = "MIT"\n`);
  }
  release(r, '1.0.0', 'v1.0.0');
  const teacher = await playwrightRequest.newContext({ baseURL });
  await apiLogin(teacher, ACCOUNTS.teacher);
  const res = await teacher.post('/api/lernapp_register', {
    data: {
      id, title, subject: 'Musik', repo: r.repo, repo_private: false,
      level: 0, capabilities: ['microphone'], rights_confirmed: true,
    },
  });
  expect((await res.json()).ok).toBe(true);
  const admin = await playwrightRequest.newContext({ baseURL });
  await apiLogin(admin, ACCOUNTS.admin);
  if (o.enable !== false) {
    // registering starts the first check
    let v1: any = null;
    await expect.poll(async () => {
      const s = await (await teacher.get(`/lernapps/${id}/status.json`)).json();
      v1 = s.running ? null : (s.versions || []).find((t: any) => t.refs.includes('v1.0.0') && t.check === 'ok') || null;
      return v1 !== null;
    }, { timeout: 20000 }).toBe(true);
    // handed in by the teacher, given with the registration
    expect((await teacher.post('/api/lernapp_version_submit', { data: { id, commit: v1.commit } })).status()).toBe(200);
    expect((await admin.post('/api/lernapp_enable', { data: { id } })).status()).toBe(200);
    if (o.publish !== false) expect((await teacher.post('/api/lernapp_publish', { data: { id, commit: v1.commit } })).status()).toBe(200);
    // shown to other teachers (new apps are for their teacher only)
    expect((await teacher.post('/api/lernapp_catalog_hidden', { data: { id, hidden: false } })).status()).toBe(200);
  }
  await teacher.dispose();
  return { id, title, url: appUrl(id), admin };
}

export async function removeApp(app: { id: string; admin: APIRequestContext }) {
  expect((await app.admin.post('/api/lernapp_delete', { data: { id: app.id } })).status()).toBe(200);
  await app.admin.dispose();
}
