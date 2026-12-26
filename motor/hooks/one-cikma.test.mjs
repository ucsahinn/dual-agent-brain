import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { closeShownReplies, redact, standoutFloor, rankConcepts, terms, STANDOUT, STANDOUT_MIN_NOTES } from './prompt-counter-native.mjs';

test('genel cumle: butun notlar benzer puandaysa en yuksek not bile gecmez', () => {
  const p = Array.from({ length: 100 }, (_, i) => 0.55 + (i % 10) * 0.01);
  assert.ok(Math.max(...p) < standoutFloor(p));
});
test('konuya ozel soru: tek basina one cikan not gecer, kalani gecmez', () => {
  const p = Array.from({ length: 100 }, (_, i) => 0.35 + (i % 10) * 0.01); p.push(0.62);
  const t = standoutFloor(p);
  assert.ok(0.62 >= t); assert.equal(p.filter(x => x >= t).length, 1);
});
test('az notta kapi kapali', () => { assert.equal(standoutFloor([0.5, 0.6]), -Infinity); });
test('kelime yolu: iki siradan kelime ipucu vermez, iki nadir kelime verir, elle arama degismez', () => {
  const items = Array.from({ length: 60 }, (_, i) => ({ dosya: `not-${i}.md`, bterim: [], gterim: terms('bahce masa' + (i ? '' : ' zeytin budama')) }));
  assert.equal(rankConcepts(items, 'bahce masa', 5, { rare: true }).length, 0);
  assert.equal(rankConcepts(items, 'bahce masa', 5).length, 5);
  assert.deepEqual(rankConcepts(items, 'zeytin budama', 5, { rare: true }).map(x => x.Item.dosya), ['not-0.md']);
  assert.equal(rankConcepts(items.slice(0, 10), 'bahce masa', 5, { rare: true }).length, 5);
});
test('esik yuvarlanmaz: 70 notta 4 kez gecen kelime nadir sayilmaz (PowerShell ile ayni)', () => {
  const items = Array.from({ length: 70 }, (_, i) => ({ dosya: `s-${i}.md`, bterim: [], gterim: terms(i < 4 ? 'zeytin budama' : 'bahce masa') }));
  assert.equal(rankConcepts(items, 'zeytin budama', 5, { rare: true }).length, 0);
});
test('kullanim sonmesi kelime yolunda ilk kesmeden once uygulanir (PowerShell ile ayni)', () => {
  const items = [{ dosya: 'Sonuk.md', bterim: terms('zeytin'), gterim: terms('budama') }, { dosya: 'canli.md', bterim: [], gterim: terms('zeytin budama') }];
  assert.deepEqual(rankConcepts(items, 'zeytin budama', 1).map(x => x.Item.dosya), ['Sonuk.md']);
  const r = rankConcepts(items, 'zeytin budama', 1, { decay: new Map([['sonuk.md', 0.6]]) });
  assert.deepEqual(r.map(x => [x.Item.dosya, x.Skor]), [['canli.md', 2]]);
});
function ipucuKos(hazirla) {
  const kok = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-ipucu-')), hooks = path.join(kok, 'motor', 'hooks'), kavram = path.join(kok, '86-compiled', 'concepts');
  const oturumlar = path.join(hooks, '.state', 'sessions'), durum = path.join(kok, 'motor', 'scripts', '.state');
  for (const d of [oturumlar, kavram, durum]) fs.mkdirSync(d, { recursive: true });
  for (const f of ['prompt-counter.mjs', 'prompt-counter-native.mjs', 'gizli-desenler.json']) fs.copyFileSync(new URL(`./${f}`, import.meta.url), path.join(hooks, f));
  for (const ad of ['bir', 'iki']) fs.writeFileSync(path.join(kavram, `${ad}.md`), `---\ntitle: "Zeytin budama ${ad} ${'uzun '.repeat(120)}"\nupdated: 2026-12-01\n---\n## Ozet\nZeytin budama notu ${ad}.\n`);
  const oturum = path.join(oturumlar, 'ipucu-1.json');
  fs.writeFileSync(oturum, JSON.stringify({ start: 1700000000, prompts: 1, cwd: kok, kavram: [], agent: 'claude', pcSayi: 0, pcGun: '', seenHandoff: [], handoffDamga: '' }));
  hazirla?.({ oturum });
  try {
    const r = spawnSync(process.execPath, [path.join(hooks, 'prompt-counter.mjs')], { cwd: kok, encoding: 'utf8', timeout: 20000, windowsHide: true,
      input: JSON.stringify({ session_id: 'ipucu-1', cwd: kok, prompt: 'zeytin budama ne zaman yapilir anlat' }),
      env: { ...process.env, USERPROFILE: kok, BEYIN_VAULT: kok, BEYIN_AGENT: 'claude', BEYIN_CHILD: '', BEYIN_OLLAMA_URL: 'http://127.0.0.1:9' } });
    const soguma = path.join(durum, 'kavram-soguma.tsv');
    const makbuz = fs.readdirSync(durum, { recursive: true }).filter(x => /makbuz/.test(String(x)) && fs.statSync(path.join(durum, String(x))).isFile()).map(x => fs.readFileSync(path.join(durum, String(x)), 'utf8')).join('');
    return { cikti: r.stdout, hata: r.stderr, soguma: fs.existsSync(soguma) ? fs.readFileSync(soguma, 'utf8') : '', makbuz };
  } finally { try { fs.chmodSync(oturum, 0o666); } catch {} fs.rmSync(kok, { recursive: true, force: true }); }
}
test('yer kalmadigi icin gosterilmeyen not sogumaz', () => {
  const r = ipucuKos();
  const gorunen = ['bir.md', 'iki.md'].filter(x => r.cikti.includes(x));
  assert.equal(gorunen.length, 1, r.cikti.slice(0, 300) + r.hata);
  assert.deepEqual(r.soguma.trim().split('\n').map(x => x.split('\t')[0]), gorunen);
  assert.match(r.makbuz, /ENJEKSIYON/);
});
test('oturum durumu yazilamazsa ne soguma ne ENJEKSIYON makbuzu yazilir', { skip: process.platform !== 'win32' }, () => {
  const r = ipucuKos(({ oturum }) => fs.chmodSync(oturum, 0o444));
  assert.ok(!r.cikti.includes('86-compiled/concepts/'), 'durum yazimi basarisiz olmaliydi');
  assert.equal(r.soguma, ''); assert.doesNotMatch(r.makbuz, /ENJEKSIYON/);
});
// Sahte degerler parca parca kurulur: kaynakta sir taramasina takilmasin.
const SAHTE = ['Ab12', 'cd34', 'Ef56', 'gh78'].join('');
const MASKE_ORNEK = [
  `{"refresh_token": "@@"}`, `{"NPM_TOKEN":"@@"}`, `{"accessToken" : "@@"}`, `{\\"refresh_token\\": \\"@@\\"}`, `NPM_TOKEN=@@`,
  `\u015E\u0130FRE: @@`, `\u015E\u0130FREN\u0130Z = @@`, `G\u0130ZL\u0130 ANAHTAR: @@`, `\u015Fifre: @@`, `parolas\u0131: @@`,
].map((o) => o.replace('@@', SAHTE));
test('sir maskesi: JSON anahtari ve buyuk I-noktali etiket iki motorda da maskelenir', { skip: process.platform !== 'win32' }, () => {
  const desen = JSON.parse(fs.readFileSync(new URL('./gizli-desenler.json', import.meta.url), 'utf8').replace(/^\uFEFF/, ''));
  for (const o of MASKE_ORNEK) assert.ok(!redact(o, desen).text.includes(SAHTE), 'Node: ' + o.replace(SAHTE, '...'));
  for (const o of ['token sayisi: 12', 'sifre degisti mi', '{"tokens": 120}', '{"usage":{"input_tokens":190000}}}', '{"cache_read_input_tokens": 123456789, "x": 1}']) assert.equal(redact(o, desen).text, o);
  const kok = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-maske-')), f = path.join(kok, 'o.json'), hooks = path.dirname(fileURLToPath(import.meta.url));
  try {
    fs.writeFileSync(f, '\uFEFF' + JSON.stringify(MASKE_ORNEK), 'utf8');
    const r = spawnSync('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command',
      `. '${path.join(hooks, 'lib.ps1')}'; $i = 0; foreach ($o in (Get-Content -LiteralPath '${f}' -Raw -Encoding UTF8 | ConvertFrom-Json)) { $x = Protect-BeyinSecrets -Text $o; if ($x.Failed -or $x.Text.Contains('${SAHTE}')) { "ACIK $i" }; $i++ }; "SAYI $i"`],
      { encoding: 'utf8', windowsHide: true, timeout: 60000 });
    assert.equal(r.stdout.trim(), `SAYI ${MASKE_ORNEK.length}`, r.stderr);
  } finally { fs.rmSync(kok, { recursive: true, force: true }); }
});
test('gosterilen yanit kapanir; soru ve baska ajanin kaydi acik kalir', () => {
  const kok = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-yanit-')), dir = path.join(kok, 'motor', 'scripts', '.state', 'handoff');
  fs.mkdirSync(dir, { recursive: true });
  const yaz = (id, x) => fs.writeFileSync(path.join(dir, `${id}.json`), JSON.stringify({ id, status: 'acik', to: 'claude', kind: 'yanit', question: 'x', ...x }));
  const oku = (id) => JSON.parse(fs.readFileSync(path.join(dir, `${id}.json`), 'utf8'));
  try {
    yaz('a', {}); yaz('b', { to: 'codex' }); yaz('c', { kind: 'soru' });
    assert.deepEqual(closeShownReplies(kok, ['a', 'b'], 'claude'), ['a']);
    assert.equal(oku('a').status, 'tamam'); assert.equal(oku('a').a2aStatus, 'completed'); assert.ok(oku('a').doneTs);
    assert.equal(oku('b').status, 'acik'); assert.equal(oku('c').status, 'acik');
  } finally { fs.rmSync(kok, { recursive: true, force: true }); }
});
test('PowerShell ikizi ayni katsayi ve not sayisini kullanir', () => {
  const ps = fs.readFileSync(new URL('./lib-hizli.ps1', import.meta.url), 'utf8');
  assert.match(ps, new RegExp(`\\$ort \\+ ${STANDOUT} \\* \\[math\\]::Sqrt`));
  assert.match(ps, new RegExp(`if \\(\\$OneCikma -and \\$n -ge ${STANDOUT_MIN_NOTES}\\)`));
});
