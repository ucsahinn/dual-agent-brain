// B1: baglam %75-80 "kararlari kaydet", %90 "beyin aktar" ipucu; transkriptin yalniz son ~64 KB'i okunur.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { contextHint, komutAdi, lastUsageTokens, TAIL_BYTES } from './prompt-counter-native.mjs';

function transcript(lines) {
  const d = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-ctx-'));
  const f = path.join(d, 't.jsonl');
  fs.writeFileSync(f, lines.map((l) => JSON.stringify(l)).join('\n') + '\n');
  return { d, f };
}
const asistan = (n) => ({ type: 'assistant', message: { model: 'claude-x', usage: { input_tokens: 10, cache_read_input_tokens: n - 10, cache_creation_input_tokens: 0, output_tokens: 5 } } });

test('usage toplamini son asistan satirindan alir', () => {
  const { f } = transcript([asistan(1000), { type: 'user' }, asistan(150000)]);
  assert.equal(lastUsageTokens(f), 150000);
});
test('%75 altinda ipucu yok; %75-90 kararlari kaydet; %90+ beyin aktar', () => {
  const sd = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-ctxs-'));
  const a = transcript([asistan(100000)]);
  assert.equal(contextHint({ transcript_path: a.f }, sd, 'x1', 200000), '');
  const b = transcript([asistan(155000)]);
  assert.match(contextHint({ transcript_path: b.f }, sd, 'x2', 200000), /kararlari kaydet/i);
  const c = transcript([asistan(185000)]);
  assert.match(contextHint({ transcript_path: c.f }, sd, 'x3', 200000), /beyin aktar/);
});
test('ayni seviye ayni oturumda bir kez; seviye yukselince yeniden', () => {
  const sd = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-ctxs-'));
  const b = transcript([asistan(155000)]);
  assert.notEqual(contextHint({ transcript_path: b.f }, sd, 's', 200000), '');
  assert.equal(contextHint({ transcript_path: b.f }, sd, 's', 200000), '');
  const c = transcript([asistan(185000)]);
  assert.match(contextHint({ transcript_path: c.f }, sd, 's', 200000), /beyin aktar/);
});
test('buyuk transkriptte yalniz son 64 KB okunur (basa gomulu usage gorulmez, sona yakin gorulur)', () => {
  const dolgu = { type: 'user', message: { content: 'x'.repeat(2000) } };
  const satirlar = [asistan(190000)];
  for (let i = 0; i < 100; i++) satirlar.push(dolgu);       // ~200 KB dolgu
  satirlar.push(asistan(40000));
  const { f } = transcript(satirlar);
  assert.equal(TAIL_BYTES, 65536);
  assert.equal(lastUsageTokens(f), 40000);
  const { f: g } = transcript([asistan(190000), ...Array(100).fill(dolgu)]);
  assert.equal(lastUsageTokens(g), null, 'usage son 64 KB disinda: bilinmiyor (null)');
});
test('okunamayan/yok transkript: bos ipucu, hata firlatmaz', () => {
  const sd = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-ctxs-'));
  assert.equal(contextHint({ transcript_path: 'Z:\\yok\\t.jsonl' }, sd, 'q', 200000), '');
  assert.equal(contextHint({}, sd, 'q', 200000), '');
});

test('Codex icin komut adi beyin.cmd; Claude icin beyin (PowerShell ve Node ayni)', () => {
  const eski = process.env.BEYIN_AGENT;
  try {
    for (const [ajan, ad] of [['codex', 'beyin.cmd'], ['claude', 'beyin']]) {
      process.env.BEYIN_AGENT = ajan;
      assert.equal(komutAdi(), ad);
      const lib = fileURLToPath(new URL('./lib-hizli.ps1', import.meta.url)).replace(/'/g, "''");
      const r = spawnSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', `. '${lib}'; Get-BeyinKomutAdi`], { encoding: 'utf8', env: process.env });
      assert.equal(r.stdout.trim(), ad, r.stderr);
    }
  } finally { if (eski === undefined) delete process.env.BEYIN_AGENT; else process.env.BEYIN_AGENT = eski; }
});
