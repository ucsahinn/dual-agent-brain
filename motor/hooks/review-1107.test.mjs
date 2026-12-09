// 1.10.7 bagimsiz inceleme bulgulari (F1, F4, F5, F6, F8). node --test motor/hooks/review-1107.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { handoffContext, redact, removeStaleLock, sidecarOf, withFileLock } from './prompt-counter-native.mjs';

const hooks = path.dirname(fileURLToPath(import.meta.url));
const patterns = JSON.parse(fs.readFileSync(path.join(hooks, 'gizli-desenler.json'), 'utf8').replace(/^\uFEFF/, ''));

function vaultCopy() {
  const v = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-r7-'));
  const h = path.join(v, 'motor', 'hooks'); fs.mkdirSync(path.join(h, '.state', 'sessions'), { recursive: true });
  for (const f of ['prompt-counter.mjs', 'prompt-counter-native.mjs', 'prompt-counter.ps1', 'lib.ps1', 'lib-hizli.ps1', 'gizli-desenler.json']) fs.copyFileSync(path.join(hooks, f), path.join(h, f));
  fs.mkdirSync(path.join(v, 'motor', 'scripts', '.state', 'handoff'), { recursive: true });
  fs.writeFileSync(path.join(v, '.beyin-version'), '1.10.7');
  return v;
}
function runPc(v, input) {
  return spawnSync(process.execPath, [path.join(v, 'motor', 'hooks', 'prompt-counter.mjs')], { input: JSON.stringify(input), encoding: 'utf8', windowsHide: true, timeout: 60000, env: { ...process.env, BEYIN_VAULT: '', BEYIN_AGENT: 'claude', BEYIN_CHILD: '0' } });
}
function handoff(v, id, extra = {}) {
  fs.writeFileSync(path.join(v, 'motor', 'scripts', '.state', 'handoff', `${id}.json`), JSON.stringify({ v: 2, id, ts: new Date().toISOString(), from: { agent: 'codex', project: 'x' }, to: 'claude', kind: 'soru', question: 'R7-METIN', status: 'acik', ...extra }));
}

test('F6: all shared patterns compile as JS giu regexes', () => {
  assert.equal(patterns.length, 29);
  for (const p of patterns) assert.doesNotThrow(() => new RegExp(p.pattern, 'giu'), p.name);
});

test('F6: secrets are redacted before truncation (a secret crossing the 300-char cut never leaks)', () => {
  const v = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-r7b-'));
  try {
    fs.mkdirSync(path.join(v, 'motor', 'hooks'), { recursive: true });
    fs.copyFileSync(path.join(hooks, 'gizli-desenler.json'), path.join(v, 'motor', 'hooks', 'gizli-desenler.json'));
    fs.mkdirSync(path.join(v, 'motor', 'scripts', '.state', 'handoff'), { recursive: true });
    const secret = 'sk-ant-' + 'A'.repeat(40);
    handoff(v, '20991231T000001-f6f6', { question: 'x'.repeat(285) + secret, next: 'n'.repeat(130) + secret, from: { agent: 'codex', worker: secret } });
    const r = handoffContext(v, { session_id: 'f6', cwd: path.join(v, 'motor') }, { seenHandoff: [], handoffDamga: '', agent: 'claude' }, false);
    assert.match(r.context, /R7-METIN|x{10}/);
    assert.doesNotMatch(r.context, /sk-ant-A/);
    assert.doesNotMatch(r.context, /AAAAAAAA/);
  } finally { fs.rmSync(v, { recursive: true, force: true }); }
});

test('F6: missing pattern file fails closed without claiming markers', () => {
  const v = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-r7c-'));
  try {
    fs.mkdirSync(path.join(v, 'motor', 'scripts', '.state', 'handoff'), { recursive: true });
    handoff(v, '20991231T000002-f6f6');
    const r = handoffContext(v, { session_id: 'f6c', cwd: v }, { seenHandoff: [], handoffDamga: '', agent: 'claude' }, false);
    assert.equal(r.context, '');
    assert.equal(fs.existsSync(path.join(v, 'motor', 'scripts', '.state', 'handoff-teslim', 'f6c')), false);
  } finally { fs.rmSync(v, { recursive: true, force: true }); }
});

test('F5: one sidecar name; dead-PID sidecar is removed, live one blocks', () => {
  const d = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-r7d-'));
  try {
    const lock = path.join(d, 'makbuz.lock');
    assert.equal(sidecarOf(lock), path.join(d, 'makbuz.node.lock'));
    fs.writeFileSync(sidecarOf(lock), String(process.pid));
    assert.equal(withFileLock(lock, () => {}, 100), false);          // live owner -> not acquired
    fs.writeFileSync(sidecarOf(lock), '999999');                       // dead PID
    removeStaleLock(sidecarOf(lock));
    assert.equal(fs.existsSync(sidecarOf(lock)), false);
    let ran = false; assert.equal(withFileLock(lock, () => { ran = true; }, 100), true); assert.equal(ran, true);
    assert.equal(fs.existsSync(lock), true);                           // PowerShell lock file parity
  } finally { fs.rmSync(d, { recursive: true, force: true }); }
});

test('F1: a held session lock hands the prompt to PowerShell instead of dropping the count', () => {
  const v = vaultCopy();
  try {
    const sessions = path.join(v, 'motor', 'hooks', '.state', 'sessions');
    fs.writeFileSync(path.join(sessions, 'f1.node-lock'), String(process.pid));   // live owner, not stale
    const r = runPc(v, { session_id: 'f1', cwd: v, prompt: 'kisa' });
    assert.equal(r.status, 0, r.stderr);
    const st = JSON.parse(fs.readFileSync(path.join(sessions, 'f1.json'), 'utf8').replace(/^\uFEFF/, ''));
    assert.equal(st.prompts, 1);
    assert.match(fs.readFileSync(path.join(v, 'motor', 'scripts', '.state', 'engine.log'), 'utf8'), /PowerShell yoluna devredildi/);
  } finally { fs.rmSync(v, { recursive: true, force: true }); }
});

test('F4: if the state write fails, handoff claims are released and no GOSTERILDI receipt is written', () => {
  const v = vaultCopy();
  try {
    handoff(v, '20991231T000004-f4f4');
    fs.mkdirSync(path.join(v, 'motor', 'hooks', '.state', 'sessions', 'f4.json'));   // rename onto a directory fails
    runPc(v, { session_id: 'f4', cwd: path.join(v, 'motor'), prompt: 'kisa' });
    assert.equal(fs.existsSync(path.join(v, 'motor', 'scripts', '.state', 'handoff-teslim', 'f4', '20991231T000004-f4f4')), false);
    const mk = path.join(v, 'motor', 'scripts', '.state', 'makbuz');
    const rows = fs.existsSync(mk) ? fs.readdirSync(mk).filter((n) => n.endsWith('.jsonl')).map((n) => fs.readFileSync(path.join(mk, n), 'utf8')).join('') : '';
    assert.doesNotMatch(rows, /"outcome":"GOSTERILDI"/);
  } finally { fs.rmSync(v, { recursive: true, force: true }); }
});

test('F8: canonical project is recomputed when the session moves to another folder', () => {
  const v = vaultCopy();
  try {
    const sessions = path.join(v, 'motor', 'hooks', '.state', 'sessions');
    fs.writeFileSync(path.join(sessions, 'f8.json'), JSON.stringify({ proje: 'EskiProje', cwd: 'D:\\eski\\EskiProje', prompts: 1, start: 1, agent: 'claude', seenHandoff: [], kavram: [] }));
    runPc(v, { session_id: 'f8', cwd: 'D:\\yeni\\YeniProje', prompt: 'kisa' });
    const st = JSON.parse(fs.readFileSync(path.join(sessions, 'f8.json'), 'utf8').replace(/^\uFEFF/, ''));
    assert.equal(st.proje, 'YeniProje');
  } finally { fs.rmSync(v, { recursive: true, force: true }); }
});
