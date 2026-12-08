import { spawnSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.dirname(fileURLToPath(import.meta.url));
const mask = (value) => String(value || '')
  .replace(/sk-ant-[A-Za-z0-9_-]{16,}|sk-[A-Za-z0-9_-]{24,}|gh[pousr]_[A-Za-z0-9]{24,}|github_pat_[A-Za-z0-9_]{24,}|xox[baprs]-[A-Za-z0-9-]{10,}/g, '[REDACTED]')
  .replace(/((?:password|passwd|secret|token|api[_-]?key)\s*[:=]\s*)(["']?)[^\s,"'}]+\2/gi, '$1[REDACTED]');

export function appendCardEvidence({ board, state, task, worker, status, answer = '' }) {
  if (!task) return { ok: true, skipped: true };
  if (!board || !state || !/^TASK-[A-Za-z0-9-]+$/.test(task)) return { ok: false, error: 'invalid board evidence parameters' };
  const text = `Worker ${worker}; status ${status}; ${mask(answer).slice(0, 600)}`;
  const child = spawnSync(process.execPath, [board, 'add-evidence', '--state', state, '--task', task, '--evidence', text, '--json'], { encoding: 'utf8', timeout: 15000, maxBuffer: 1024 * 1024, windowsHide: true, shell: false });
  if (child.error || child.status !== 0) return { ok: false, error: child.error?.message || (child.stderr || child.stdout || `exit ${child.status}`).trim() };
  return { ok: true, evidence: text };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2); const get = (key) => { const i = args.indexOf(key); return i >= 0 ? args[i + 1] : ''; };
  const result = appendCardEvidence({ board: get('--board'), state: get('--state'), task: get('--task'), worker: get('--worker'), status: get('--status'), answer: get('--answer') });
  process.stdout.write(JSON.stringify(result) + '\n');
  if (!result.ok) process.exitCode = 1;
}
