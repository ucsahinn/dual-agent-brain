import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { standoutFloor, STANDOUT, STANDOUT_MIN_NOTES } from './prompt-counter-native.mjs';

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
test('PowerShell ikizi ayni katsayi ve not sayisini kullanir', () => {
  const ps = fs.readFileSync(new URL('./lib-hizli.ps1', import.meta.url), 'utf8');
  assert.match(ps, new RegExp(`\\$ort \\+ ${STANDOUT} \\* \\[math\\]::Sqrt`));
  assert.match(ps, new RegExp(`if \\(\\$OneCikma -and \\$n -ge ${STANDOUT_MIN_NOTES}\\)`));
});
