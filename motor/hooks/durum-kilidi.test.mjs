// R15 (Beyin): kilit yalniz sahibi OLMUSSE geri alinir (sure dolumu tek basina calmaz); Windows EPERM/EBUSY'de yeniden deneme.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { removeStaleLock, unlinkRetry } from './prompt-counter-native.mjs';

const tmp = () => fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-kilit-'));
const eskit = (f, sn) => { const t = new Date(Date.now() - sn * 1000); fs.utimesSync(f, t, t); };

test('sahibi YASAYAN kilit sure dolsa bile calinmaz', () => {
  const f = path.join(tmp(), 'x.node-lock');
  fs.writeFileSync(f, String(process.pid)); eskit(f, 3600);
  removeStaleLock(f, 30000);
  assert.ok(fs.existsSync(f));
});
test('sahibi OLMUS kilit geri alinir (taze olsa bile)', () => {
  const olu = spawnSync(process.execPath, ['-e', 'process.stdout.write(String(process.pid))'], { encoding: 'utf8' }).stdout;
  const f = path.join(tmp(), 'x.node-lock');
  fs.writeFileSync(f, olu);
  removeStaleLock(f, 30000);
  assert.equal(fs.existsSync(f), false);
});
test('sahibi bilinmeyen (bos/bozuk) kilit yalniz sure dolunca geri alinir', () => {
  const f = path.join(tmp(), 'x.node-lock');
  fs.writeFileSync(f, 'bozuk');
  removeStaleLock(f, 30000);
  assert.ok(fs.existsSync(f), 'taze: kalir');
  eskit(f, 120);
  removeStaleLock(f, 30000);
  assert.equal(fs.existsSync(f), false, 'eski + sahibi bilinmiyor: alinir');
});
test('unlinkRetry EPERM/EBUSY da yeniden dener, baska hatada hemen birakir', () => {
  let n = 0;
  const gecici = () => { n++; if (n < 3) { const e = new Error('x'); e.code = 'EPERM'; throw e; } };
  assert.equal(unlinkRetry('x', { unlink: gecici, bekleMs: 1 }), true);
  assert.equal(n, 3);
  let m = 0;
  const kalici = () => { m++; const e = new Error('y'); e.code = 'ENOENT'; throw e; };
  assert.equal(unlinkRetry('x', { unlink: kalici, bekleMs: 1 }), false);
  assert.equal(m, 1);
  let k = 0;
  const hep = () => { k++; const e = new Error('z'); e.code = 'EPERM'; throw e; };
  assert.equal(unlinkRetry('x', { unlink: hep, tries: 4, bekleMs: 1 }), false);
  assert.equal(k, 4);
});
