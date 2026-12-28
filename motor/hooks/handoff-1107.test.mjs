import { fileURLToPath } from 'node:url';
// 1.10.7: Node aktarim yardimcilari (prompt-counter-native.mjs). node --test motor/hooks/handoff-1107.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { handoffContext, inVaultPath, isGeneral, isStale, projectLeaf, releaseClaims } from './prompt-counter-native.mjs';

function tempVault() {
  const v = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-h7-'));
  fs.mkdirSync(path.join(v, 'motor', 'scripts', '.state', 'handoff'), { recursive: true });
  fs.mkdirSync(path.join(v, '80-memory'), { recursive: true });
  // F6: handoff blogu desen dosyasi olmadan fail-closed; gercek kurulumdaki gibi kopyalanir.
  fs.mkdirSync(path.join(v, 'motor', 'hooks'), { recursive: true });
  fs.copyFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), 'gizli-desenler.json'), path.join(v, 'motor', 'hooks', 'gizli-desenler.json'));
  return v;
}
function add(v, id, question, extra = {}) {
  const rec = { v: 2, id, ts: new Date().toISOString(), from: { agent: 'codex', project: 'x' }, to: 'claude', kind: 'soru', question, status: 'acik', ...extra };
  fs.writeFileSync(path.join(v, 'motor', 'scripts', '.state', 'handoff', `${id}.json`), JSON.stringify(rec));
}

test('separator-safe vault check: Beyin-yedek is not inside Beyin', () => {
  assert.equal(inVaultPath('C:\\x\\Beyin\\motor', 'C:\\x\\Beyin'), true);
  assert.equal(inVaultPath('C:\\x\\Beyin', 'C:\\x\\Beyin'), true);
  assert.equal(inVaultPath('C:\\x\\Beyin-yedek', 'C:\\x\\Beyin'), false);
  assert.equal(inVaultPath('', 'C:\\x\\Beyin'), false);
});

test('canonical project name mirrors Get-BeyinProjectLeaf (alias, worktree, generic, truncation)', () => {
  const v = tempVault();
  try {
    fs.writeFileSync(path.join(v, '80-memory', 'proje-adlari.md'), '# Proje adlari\n```\nornek = BelgeOrnegi\n```\nkod-klasor = KanonikAd\n');
    assert.equal(projectLeaf('D:\\src\\kod-klasor', v), 'KanonikAd');
    assert.equal(projectLeaf('D:\\src\\ornek', v), 'ornek');            // code-block example is not config
    assert.equal(projectLeaf('D:\\proje\\app\\.claude\\worktrees\\task-1', v), 'app');
    assert.equal(projectLeaf('D:\\Documents', v), 'genel');
    assert.equal(projectLeaf('C:\\', v), 'genel');
    assert.equal(projectLeaf('D:\\x\\ornek-io-panelini-incele-ve-benim-uzun-ad', v), 'ornek-io-panelini');
  } finally { fs.rmSync(v, { recursive: true, force: true }); }
});

test('TTL: 7 days, devir 3 days, unreadable ts is stale (F7 fail-closed)', () => {
  const now = Date.now(), day = 86400000;
  assert.equal(isStale({ kind: 'soru', ts: new Date(now - 8 * day).toISOString() }, 7, now), true);
  assert.equal(isStale({ kind: 'soru', ts: new Date(now - 6 * day).toISOString() }, 7, now), false);
  assert.equal(isStale({ kind: 'devir', ts: new Date(now - 4 * day).toISOString() }, 7, now), true);
  assert.equal(isStale({ kind: 'soru', ts: 'bozuk' }, 7, now), true);
  assert.equal(isGeneral({ toProject: '*' }), true);
  assert.equal(isGeneral({ toProject: '', toSession: 's' }), false);
  assert.equal(isGeneral({ toProject: '', replySession: 's' }, 's'), false);
  assert.equal(isGeneral({ toProject: '', replySession: 's' }, 'b'), true);
});

test('handoffContext: canonical project from state, genel count line outside vault, claims releasable', () => {
  const v = tempVault();
  try {
    add(v, '20991231T000001-aaaa', 'GENEL-METIN');
    add(v, '20991231T000002-bbbb', 'HEDEF-KANONIK', { toProject: 'KanonikAd' });
    add(v, '20991231T000003-cccc', 'HEDEF-HAM', { toProject: 'klasor' });
    add(v, '20991231T000004-dddd', 'BAYAT', { toProject: 'KanonikAd', ts: new Date(Date.now() - 9 * 86400000).toISOString() });
    fs.writeFileSync(path.join(v, 'motor', 'scripts', '.state', 'handoff', 'bozuk.json'), '{yarim');
    const state = { proje: 'KanonikAd', seenHandoff: [], handoffDamga: '', agent: 'claude' };
    const r = handoffContext(v, { session_id: 'h7', cwd: 'D:\\x\\klasor' }, state, false);
    assert.match(r.context, /genel \| yeni 1 hedefsiz/);
    assert.match(r.context, /HEDEF-KANONIK/);
    assert.doesNotMatch(r.context, /GENEL-METIN|HEDEF-HAM|BAYAT/);
    assert.deepEqual(r.claimed, ['20991231T000002-bbbb']);
    assert.deepEqual(r.genel, ['20991231T000001-aaaa']);
    assert.match(fs.readFileSync(path.join(v, 'motor', 'scripts', '.state', 'engine.log'), 'utf8'), /bozuk kayit atlandi \(bozuk\.json\)/);
    // rollback: released markers allow re-delivery
    releaseClaims(r.delivered, [...r.claimed, ...r.genel]);
    const r2 = handoffContext(v, { session_id: 'h7', cwd: 'D:\\x\\klasor' }, state, false);
    assert.deepEqual(r2.claimed, ['20991231T000002-bbbb']);
    // inside the vault the generic handoff is shown in full
    const r3 = handoffContext(v, { session_id: 'h7-ic', cwd: path.join(v, 'motor') }, { ...state, proje: 'Beyin' }, false);
    assert.match(r3.context, /GENEL-METIN/);
  } finally { fs.rmSync(v, { recursive: true, force: true }); }
});

test('proje adindaki ozel karakter teslimi durdurmaz (R&D kayitta RD olur)', () => {
  const v = tempVault();
  try {
    add(v, '20991231T000001-aaaa', 'HEDEF-OZEL', { toProject: 'RD' });
    add(v, '20991231T000002-bbbb', 'HEDEF-BASKA', { toProject: 'XRD' });
    const r = handoffContext(v, { session_id: 'h8', cwd: 'D:\\x\\R&D' }, { proje: 'R&D', seenHandoff: [], handoffDamga: '', agent: 'claude' }, false);
    assert.deepEqual(r.claimed, ['20991231T000001-aaaa']);
  } finally { fs.rmSync(v, { recursive: true, force: true }); }
});

test('tam yol: ayni adli diger proje, alt dizin ve worktree', () => {
  const v = tempVault();
  try {
    add(v, '20991231T000001-aaaa', 'TAM', { toProject: 'demo', toProjectPath: 'D:/A/demo/' });
    for (const [i, cwd] of ['D:/B/demo','D:/A/demo2','D:/A/demo/../x','', 'd:/a/DEMO','D:/A/demo/src','D:/A/demo/.claude/worktrees/fix'].entries()) {
      const r = handoffContext(v, {session_id:'path'+i, cwd}, {proje:'demo',agent:'claude'}, false);
      assert.equal(r.claimed.length,i<4?0:1,cwd);
    }
  } finally { fs.rmSync(v, {recursive:true,force:true}); }
});
