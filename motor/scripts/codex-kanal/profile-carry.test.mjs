// 1.10.7: profil degisiminde tasinan onceki cevap kisa ve sinirli. node --test motor/scripts/codex-kanal/profile-carry.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { profileCarryText } from './host-service.mjs';

test('Summary is preferred over the full Answer', () => {
  assert.equal(profileCarryText({ Summary: 'kisa ozet', Answer: 'x'.repeat(50000) }), 'kisa ozet');
});
test('long handoff is capped at 2 KB with a visible truncation note', () => {
  const out = profileCarryText({ Answer: 'y'.repeat(50000) });
  assert.ok(out.length <= 2048);
  assert.match(out, /kirpildi/);
});
test('empty record keeps the old placeholder', () => {
  assert.equal(profileCarryText({}), 'No completed handoff yet.');
});
test('ProfileCarry call site uses the capped helper, not the raw Answer', () => {
  const src = fs.readFileSync(new URL('./host-service.mjs', import.meta.url), 'utf8');
  assert.match(src, /Previous home checkpoint handoff\\n'\+profileCarryText\(this\.record\)/);
  assert.doesNotMatch(src, /checkpoint handoff\\n'\+\(this\.record\.Answer/);
});
