import { execFileSync } from 'child_process';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

// Git repositories of Lern-Apps for the tests (lernapps-veroeffentlichen,
// lernapps-testmodus): a copy of an example app (test/lernapps, mounted at
// /lernapps) in a new repository, pushed to /remotes, where the test stack's
// dashboard fetches »https://codeberg.org/lehrkraft/<id>« from
// (LERNAPPS_GIT_REWRITE in src/ruby/test/credentials.rb).

export function git(dir: string, ...args: string[]) {
  return execFileSync('git', ['-c', 'user.name=Lehrkraft', '-c', 'user.email=lehrkraft@example.org',
    '-c', 'init.defaultBranch=main', '-C', dir, ...args], { encoding: 'utf-8' });
}

// the work tree of a new app repository, from an example (tier 0 unless named)
export function newRepo(id: string, example = 'beispiel-stufe-0') {
  const work = fs.mkdtempSync(path.join(os.tmpdir(), `${id}-`));
  fs.cpSync(`/lernapps/${example}`, work, { recursive: true });
  const manifest = JSON.parse(fs.readFileSync(path.join(work, 'lernapp.json'), 'utf-8'));
  manifest.id = id;
  // the name the dashboard shows (from lernapp.json)
  manifest.title = `Einmaleins ${id}`;
  fs.writeFileSync(path.join(work, 'lernapp.json'), JSON.stringify(manifest, null, 2));
  git(work, 'init', '-q');
  const bare = `/remotes/codeberg.org/lehrkraft/${id}`;
  fs.mkdirSync(path.dirname(bare), { recursive: true });
  execFileSync('git', ['init', '-q', '--bare', '-b', 'main', bare]);
  return { work, repo: `https://codeberg.org/lehrkraft/${id}`, bare };
}

export function commitAll(work: string, message: string) {
  git(work, 'add', '-A');
  git(work, 'commit', '-q', '-m', message);
}

export function edit(work: string, file: string, change: (s: string) => string) {
  const p = path.join(work, file);
  fs.writeFileSync(p, change(fs.readFileSync(p, 'utf-8')));
}

export function setVersion(work: string, version: string, extra: object = {}) {
  edit(work, 'lernapp.json', (s) => JSON.stringify({ ...JSON.parse(s), version, ...extra }, null, 2));
}

// commit, tag v<version> and push
export function release(r: { work: string; bare: string }, version: string, message: string) {
  commitAll(r.work, message);
  git(r.work, 'tag', `v${version}`);
  git(r.work, 'push', '-q', '--tags', r.bare, 'HEAD:main');
}
