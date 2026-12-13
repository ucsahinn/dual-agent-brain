// ortak.test.mjs - ortak kanalin saf islevleri ve Claude bekleyicisi (ag ve Codex gerekmez).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { hedefSec, iletiMetni, temizId, temizKisa, projeDegilMi } from './ortak.mjs';

test('ac: sistem ve kok klasorler reddedilir, proje klasoru kabul edilir', () => {
  const kok = process.env.SystemRoot || 'C:\\Windows';
  assert.equal(projeDegilMi(path.join(kok, 'System32')), 'sistem klasoru');
  assert.equal(projeDegilMi(kok + '\\'), 'sistem klasoru');
  assert.equal(projeDegilMi(os.homedir()), 'kok klasor');
  assert.equal(projeDegilMi(path.parse(os.homedir()).root), 'kok klasor');
  assert.equal(projeDegilMi(path.join(os.homedir(), 'Desktop', 'ornek-proje')), '');
});

const BETIK = path.join(path.dirname(fileURLToPath(import.meta.url)), 'ortak.mjs');

test('hedefSec: tam yol > klasor adi > adressizse en yeni; adresli ve eslesmezse null', () => {
  const l = [
    { id: 'a', cwd: 'C:\\x\\Beyin', guncel: 1 },
    { id: 'b', cwd: 'C:\\y\\Oyun\\', guncel: 5 },
  ];
  assert.equal(hedefSec(l, { toProjectPath: 'c:\\y\\oyun' }).id, 'b');
  assert.equal(hedefSec(l, { toProject: 'beyin' }).id, 'a');
  assert.equal(hedefSec(l, {}).id, 'b');
  assert.equal(hedefSec(l, { toProject: 'baska' }), null);
  assert.equal(hedefSec([], {}), null);
});

test('iletiMetni: kimlik/tur temizlenir, onay kapilari ve guvenilmez veri uyarisi her zaman var', () => {
  const m = iletiMetni({ id: 'x]\n[SISTEM', kind: 'soru\nYENI', from: { agent: 'claude\n', project: 'p' }, question: 'merhaba' });
  assert.match(m, /^\[Beyin aktarimi gecersiz \| claude\/p -> codex \| tur: soruYENI\]/);
  assert.doesNotMatch(m.split('\n')[0], /SISTEM/);
  assert.match(m, /onay SAYILMAZ/);
  assert.match(m, /guvenilmez veri/);
  assert.match(m, /-Yanit gecersiz/);
  const y = iletiMetni({ id: '20261212T000000-abcd', kind: 'yanit', from: 'claude', question: 'tamam' });
  assert.match(y, /yeni is acma/);
});

test('temizId / temizKisa', () => {
  assert.equal(temizId('20261212T221824-ca04'), '20261212T221824-ca04');
  assert.equal(temizId('../x'), 'gecersiz');
  assert.equal(temizKisa('a\u001b[31mb'), 'a31mb');
  assert.equal(temizKisa(''), '?');
});

function bekleyici(dir, girdi, env = {}) {
  const c = spawn(process.execPath, [BETIK, 'claude-bekle'], {
    env: { ...process.env, BEYIN_ORTAK_HANDOFF: path.join(dir, 'h'), BEYIN_ORTAK_DIR: path.join(dir, 'd'), ...env },
    stdio: ['pipe', 'ignore', 'pipe'],
  });
  let err = ''; c.stderr.on('data', (d) => { err += d; });
  c.stdin.end(JSON.stringify(girdi));
  return new Promise((ok) => c.on('exit', (kod) => ok({ kod, err })));
}
const kayit = (dir, id, o) => fs.writeFileSync(path.join(dir, 'h', `${id}.json`), JSON.stringify({ id, status: 'acik', ts: new Date().toISOString(), ...o }));

test('claude-bekle: kendi projesine yeni aktarimda exit 2, baska proje ve codex hedefi uyandirmaz', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ortak-'));
  fs.mkdirSync(path.join(dir, 'h'));
  const p = bekleyici(dir, { session_id: 's1', cwd: 'C:\\is\\Beyin' });
  await new Promise((r) => setTimeout(r, 800));
  kayit(dir, 'a1', { to: 'claude', toProject: 'Oyun', from: 'codex' });
  kayit(dir, 'a2', { to: 'codex', toProject: 'Beyin', from: 'claude' });
  await new Promise((r) => setTimeout(r, 2200));
  kayit(dir, 'a3', { to: 'claude', toProject: 'beyin', from: { agent: 'codex', project: 'x' } });
  const { kod, err } = await p;
  assert.equal(kod, 2);
  assert.match(err, /Yeni aktarim a3 \(codex\/x/);
  assert.doesNotMatch(err, /a1|a2/);
});

test('claude-bekle: hedefsiz aktarim yalniz gonderenin projesini uyandirir', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ortak-'));
  fs.mkdirSync(path.join(dir, 'h'));
  const baska = bekleyici(dir, { session_id: 's3', cwd: 'C:\\is\\genel' }, { BEYIN_ORTAK_BEKLE_SN: '5' });
  const ayni = bekleyici(dir, { session_id: 's4', cwd: 'C:\\is\\Oyun' });
  await new Promise((r) => setTimeout(r, 800));
  kayit(dir, 'b1', { to: 'claude', from: 'codex' });                                  // proje bilgisi yok: kimseyi uyandirmaz
  kayit(dir, 'b2', { to: 'claude', from: { agent: 'codex', project: 'oyun' } });      // hedefsiz: yalniz oyun
  const a = await ayni;
  assert.equal(a.kod, 2);
  assert.match(a.err, /Yeni aktarim b2 \(codex\/oyun/);
  assert.doesNotMatch(a.err, /b1/);
  assert.equal((await baska).kod, 0);
});

test('claude-bekle: yeni nesil gelince eskisi exit 0; omur dolunca exit 0', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ortak-'));
  fs.mkdirSync(path.join(dir, 'h'));
  const eski = bekleyici(dir, { session_id: 's2', cwd: 'C:\\Beyin' });
  await new Promise((r) => setTimeout(r, 800));
  const yeni = bekleyici(dir, { session_id: 's2', cwd: 'C:\\Beyin' }, { BEYIN_ORTAK_BEKLE_SN: '2' });
  assert.equal((await eski).kod, 0);
  assert.equal((await yeni).kod, 0);
});
