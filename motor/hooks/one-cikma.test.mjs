import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { standoutFloor, rankConcepts, terms, STANDOUT, STANDOUT_MIN_NOTES } from './prompt-counter-native.mjs';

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
test('PowerShell ikizi ayni katsayi ve not sayisini kullanir', () => {
  const ps = fs.readFileSync(new URL('./lib-hizli.ps1', import.meta.url), 'utf8');
  assert.match(ps, new RegExp(`\\$ort \\+ ${STANDOUT} \\* \\[math\\]::Sqrt`));
  assert.match(ps, new RegExp(`if \\(\\$OneCikma -and \\$n -ge ${STANDOUT_MIN_NOTES}\\)`));
});
