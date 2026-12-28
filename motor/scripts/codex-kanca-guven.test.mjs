import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { guvenOku, guvenOzeti } from './codex-kanca-guven.mjs';

const H = (o) => ({ enabled: true, source: 'user', eventName: 'stop', trustStatus: 'trusted', command: 'x', ...o });

test('guvenOzeti: bizim ve yabanci kancalari ayirir; kapali, guvenli ve yinelenen sayilmaz; komut sizmaz', () => {
  const kancalar = [
    H({ command: 'powershell -File "C:\\e\\.claude\\hooks\\beyin-launcher.ps1" -Hook session-end', eventName: 'sessionEnd', trustStatus: 'modified' }),
    H({ command: 'node gizli-parametre', source: 'plugin', pluginId: 'baska@x', eventName: 'preToolUse', trustStatus: 'untrusted' }),
    H({ trustStatus: 'managed' }), H({ command: 'kapali', enabled: false, trustStatus: 'modified' }),
  ];
  const r = guvenOzeti({ data: [{ hooks: kancalar }, { hooks: kancalar }] });
  assert.deepEqual(r, { ok: true, bizim: ['sessionEnd (modified)'], diger: ['baska@x preToolUse (untrusted)'], toplam: 3 });
  assert.doesNotMatch(JSON.stringify(r), /gizli-parametre/);
});

test('guvenOku: yanit okunur; desteklemeyen, cikan ve susan codex olculemedi doner', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'cxguven-'));
  try {
    const sahte = (ad, ikinci) => {
      const f = join(dir, `${ad}.mjs`);
      writeFileSync(f, `import rl from 'node:readline';
rl.createInterface({ input: process.stdin }).on('line', (l) => { const m = JSON.parse(l);
  if (m.id === 1) console.log(JSON.stringify({ id: 1, result: {} }));
  if (m.id === 2) { ${ikinci} } });`);
      return `"${process.execPath}" "${f}"`;
    };
    const iyi = await guvenOku({ komut: sahte('iyi', `console.log(JSON.stringify({ id: 2, result: { data: [{ hooks: [{ enabled: true, eventName: 'stop', source: 'user', trustStatus: 'modified', command: 'kill-guard-on.mjs' }] }] } }))`) });
    assert.deepEqual(iyi.bizim, ['stop (modified)']);
    const eski = await guvenOku({ komut: sahte('eski', `console.log(JSON.stringify({ id: 2, error: { code: -32601 } }))`) });
    assert.equal(eski.ok, false); assert.match(eski.neden, /desteklemiyor/);
    const cikan = await guvenOku({ komut: sahte('cikan', 'process.exit(3)') });
    assert.equal(cikan.ok, false); assert.match(cikan.neden, /cikti/);
    const t0 = Date.now();
    const susan = await guvenOku({ komut: sahte('susan', ''), sureMs: 1500 });
    assert.equal(susan.ok, false); assert.match(susan.neden, /yanit vermedi/);
    assert.ok(Date.now() - t0 < 9000);
  } finally { rmSync(dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 }); }
});
