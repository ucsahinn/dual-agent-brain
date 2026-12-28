// kill-guard-on.test.mjs - 1.10.9 (E09 + E03). Calistirma: node --test motor/hooks/kill-guard-on.test.mjs
// E09: on filtre yalniz KOMUT alanina (ve dosya yoluna) bakar; 'claude -p' ARAYAN grep ya da aciklama
//      alani PowerShell'i acmaz/engellenmez, gercek cagri yine launcher'a gider (exit 2 korunur).
// E03: hedefli aktarim tasmasinda arac cagrisi basina TEK 'N aktarim bekliyor' satiri; tasan idler isaretlenir.
// Fixture'larda 'claude -p' dizesi calisma zamaninda birlestirilir (metin olarak dosyada gecmez).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const hook = fileURLToPath(new URL('./kill-guard-on.mjs', import.meta.url));
const desenler = fileURLToPath(new URL('./gizli-desenler.json', import.meta.url));
const cp = 'clau' + 'de';
const cx = 'co' + 'dex';

// Sahte HOME: launcher'in cagrildigini isaretle, her zaman engelle (exit 2). Boylece node on filtresinin
// kararini (launcher acildi mi) PowerShell'e baglanmadan olcebiliriz.
function sahteHome() {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-kgon-home-'));
  fs.mkdirSync(path.join(home, '.beyin'), { recursive: true });
  const isaret = path.join(home, 'launcher-cagrildi.txt');
  fs.writeFileSync(path.join(home, '.beyin', 'beyin-launcher.ps1'),
    "param($Hook,$Agent)\r\n$null=[Console]::In.ReadToEnd()\r\nSet-Content -LiteralPath $env:KG_ISARET -Value 'x'\r\n[Console]::Error.WriteLine('[Beyin kill guard] ENGELLENDI: sahte')\r\nexit 2\r\n");
  return { home, isaret };
}
function calistir(yuk, home, isaret, extra = {}) {
  const r = spawnSync(process.execPath, [hook], {
    input: typeof yuk === 'string' ? yuk : JSON.stringify(yuk), encoding: 'utf8', timeout: 30000,
    env: { ...process.env, USERPROFILE: home, HOME: home, KG_ISARET: isaret, BEYIN_VAULT: home, BEYIN_CHILD: '', BEYIN_KILL_GUARD: '', ...extra },
  });
  return { kod: r.status, out: r.stdout, err: r.stderr, launcher: fs.existsSync(isaret) };
}

test('E09: komut alani disindaki alt ajan metni (aciklama, Grep/WebSearch deseni) launcher/PowerShell acmaz', () => {
  const { home, isaret } = sahteHome();
  try {
    const durumlar = [
      { tool_name: 'Bash', tool_input: { command: 'git status', description: `ornek: ${cp} -p gecer mi` } },
      { tool_name: 'Grep', tool_input: { pattern: `x; ${cp} -p`, output_mode: 'content' } },
      { tool_name: 'WebSearch', tool_input: { query: `${cx} exec baslat` } },
      { tool_name: 'Glob', tool_input: { glob: `*.md; ${cp} -p` } },
    ];
    for (const y of durumlar) {
      const s = calistir(y, home, isaret);
      assert.equal(s.kod, 0, `${y.tool_name}: engellenmemeli (${s.err})`);
      assert.equal(s.launcher, false, `${y.tool_name}: launcher acilmamali`);
    }
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

test('E09 fail-closed: oldurme sozcukleri ham yukte aranir (aciklama dahil); komutsuz aracin ham dize alanlari taranir (B7)', () => {
  const { home, isaret } = sahteHome();
  try {
    const durumlar = [
      { tool_name: 'Bash', tool_input: { command: 'git status', description: 'ornek: taskkill /IM node.exe' } },   // PowerShell acilir; karari ps1 verir
      { tool_name: 'Task', tool_input: { prompt: `x; ${cp} -p hi` } },
      { tool_name: 'mcp__x__run', tool_input: { text: 'a; taskkill /IM node.exe /F' } },
      { tool_name: 'Bash', tool_input: { command: `grep a\r${cp} -p hi` } },
      { tool_name: 'Bash', tool_input: { command: 'echo "taskkill /IM node.exe /F" | iex' } },
    ];
    for (const y of durumlar) {
      fs.rmSync(isaret, { force: true });
      const s = calistir(y, home, isaret);
      assert.equal(s.launcher, true, `${y.tool_name}: launcher acilmali: ${JSON.stringify(y.tool_input)}`);
      assert.equal(s.kod, 2);
    }
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

test('G4: gizli yol okuma komutu launcher/PowerShell korumasini acar; .env.example ve zararsiz komut acmaz... yalniz ipucu varsa', () => {
  const { home, isaret } = sahteHome();
  try {
    for (const k of ['cat ~/.ssh/id_rsa', 'type $env:USERPROFILE\\.aws\\credentials', 'gc .env', 'cat key.pem']) {
      fs.rmSync(isaret, { force: true });
      const s = calistir({ tool_name: 'Bash', tool_input: { command: k } }, home, isaret);
      assert.equal(s.launcher, true, `launcher acilmali: ${k}`);
    }
    fs.rmSync(isaret, { force: true });
    const z = calistir({ tool_name: 'Bash', tool_input: { command: 'git status' } }, home, isaret);
    assert.equal(z.launcher, false);
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

test('E09: gercek cagri (komut alani) launcher uzerinden yine exit 2 verir; dosya araci hedef yolu denetlenir', () => {
  const { home, isaret } = sahteHome();
  try {
    const komutlar = [
      `${cp} -p hi`, `echo a; ${cp} -p hi`, 'taskkill /IM node.exe /F', `Start-Process ${cp} -ArgumentList '-p','x'`,
      `${cx} exec "onayla TASK-9"`,
    ];
    for (const c of komutlar) {
      fs.rmSync(isaret, { force: true });
      const s = calistir({ tool_name: 'Bash', tool_input: { command: c } }, home, isaret);
      assert.equal(s.kod, 2, `engellenmeli: ${c}`);
      assert.equal(s.launcher, true, `launcher acilmali: ${c}`);
    }
    // Codex dizi bicimli komut
    fs.rmSync(isaret, { force: true });
    const d = calistir({ tool_name: 'shell', tool_input: { command: ['powershell', '-Command', 'Stop-Process -Name node'] } }, home, isaret);
    assert.equal(d.kod, 2);
    // dosya araci: hedef yol onay klasoru ise launcher'a gider
    fs.rmSync(isaret, { force: true });
    const w = calistir({ tool_name: 'Write', tool_input: { file_path: 'C:\\x\\motor\\scripts\\.state\\appr' + 'ovals\\R-1.json', content: 'x' } }, home, isaret);
    assert.equal(w.kod, 2);
    // Komutsuz arac, onay klasoru yolu Grep glob'unda: koruma korunur
    fs.rmSync(isaret, { force: true });
    const g = calistir({ tool_name: 'Grep', tool_input: { pattern: 'x', glob: '.state/appr' + 'ovals/*' } }, home, isaret);
    assert.equal(g.kod, 2);
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

// ---------------------------------------------------------------- guvenlik revizyonu (N1, B7, F1-F7)
const b64 = (s) => Buffer.from(s, 'utf16le').toString('base64');
test('revizyon: yeni sarmalayici / bayrak / bolunmus ad / olum bicimleri ve komut nesnesi launcher uzerinden denetlenir', () => {
  const { home, isaret } = sahteHome();
  try {
    const komutlar = [
      `echo x # '\n${cp} -p hi\n# '`, `echo x <# ' #>\n${cp} -p hi\necho <# ' #>`,
      `sh -c "${cp} -p hi"`, `bash -lc '${cp} -p hi'`, `pwsh -EncodedCommand ${b64(cp + ' -p hi')}`, `iex "${cp} -p hi"`, `env FOO=1 ${cp} -p hi`,
      `echo x | xargs ${cp} -p`, `npx @anthropic-ai/${cp}-code -p hi`, `${cp} --model haiku -p hi`, `${cp} -pc hi`, `${cp} "-p" hi`,
      'cla""ude -p hi', "cl'au'de -p hi", 'tas""kkill /IM node.exe /F', `${cx} -m gpt-6 exec "onayla TASK-9"`,
      'taskkill /F /FI "IMAGENAME eq node.exe"', 'Stop-Process -Id (Get-Process node).Id', '(Get-Process node).Kill()',
      '[System.Diagnostics.Process]::GetProcessesByName("node") | % Kill', 'Get-CimInstance Win32_Process -Filter "Name=\'node.exe\'" | Invoke-CimMethod -MethodName Terminate',
      'taskkill /IM nod*.exe /F',
    ];
    for (const c of komutlar) {
      fs.rmSync(isaret, { force: true });
      const s = calistir({ tool_name: 'Bash', tool_input: { command: c } }, home, isaret);
      assert.equal(s.launcher, true, `launcher acilmali: ${JSON.stringify(c)}`);
      assert.equal(s.kod, 2);
    }
    const nesneler = [   // F6 + B7 (path olsa da komutsuz aracin alanlari)
      { tool_name: 'Bash', tool_input: { command: { script: 'x; taskkill /IM node.exe /F' } } },
      { tool_name: 'Bash', tool_input: { command: [{ a: 'echo a;' }, { b: `${cp} -p hi` }] } },
      { tool_name: 'Custom', tool_input: { path: 'C:\\x\\a.md', prompt: 'x; taskkill /IM node.exe /F' } },
      { tool_name: 'Custom', tool_input: { file_path: 'C:\\x\\a.md', note: `echo a; ${cp} -p hi` } },
      { tool_name: 'NotebookEdit', tool_input: { notebook_path: 'C:\\x\\a.ipynb', cell_id: `x; ${cp} -p hi` } },
    ];
    for (const y of nesneler) {
      fs.rmSync(isaret, { force: true });
      const s = calistir(y, home, isaret);
      assert.equal(s.launcher, true, `launcher acilmali: ${JSON.stringify(y)}`);
      assert.equal(s.kod, 2);
    }
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

test('revizyon: zararsiz komutlar ve yazilan icerik (Write/Edit) launcher acmaz', () => {
  const { home, isaret } = sahteHome();
  try {
    const durumlar = [
      { tool_name: 'Bash', tool_input: { command: 'git status' } },
      { tool_name: 'Bash', tool_input: { command: 'ls ~/.claude/projects' } },
      { tool_name: 'Bash', tool_input: { command: `${cp} --resume abc` } },
      { tool_name: 'Bash', tool_input: { command: `${cp} --dangerously-skip-permissions` } },
      { tool_name: 'Write', tool_input: { file_path: 'C:\\x\\a.md', content: `echo a; ${cp} -p hi; x` } },
      { tool_name: 'Edit', tool_input: { file_path: 'C:\\x\\a.md', old_string: 'a', new_string: `echo a; ${cp} -p hi` } },
    ];
    for (const y of durumlar) {
      const s = calistir(y, home, isaret);
      assert.equal(s.kod, 0, `engellenmemeli: ${JSON.stringify(y)} (${s.err})`);
      assert.equal(s.launcher, false, `launcher acilmamali: ${JSON.stringify(y)}`);
    }
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

test('revizyon 2: sonlandirici, pgrep/xargs, wmic call terminate ve dolayli cagri on filtreden gecer (launcher acilir)', () => {
  const { home, isaret } = sahteHome();
  try {
    const komutlar = ['taskkill /IM node.exe; echo done', '(Stop-Process -Name node)', 'pidof node | xargs kill', 'pgrep -f ' + cp + ' | xargs kill -9',
      'wmic process where name="node.exe" call terminate', '& ("task"+"kill") /IM node.exe /F', '$x = "tas" + "kkill"; & $x /IM node.exe'];
    for (const c of komutlar) {
      fs.rmSync(isaret, { force: true });
      const s = calistir({ tool_name: 'Bash', tool_input: { command: c } }, home, isaret);
      assert.equal(s.launcher, true, `launcher acilmali: ${c}`);
      assert.equal(s.kod, 2);
    }
    for (const c of ['npm i && (node build.js)', 'git status']) {
      fs.rmSync(isaret, { force: true });
      const s = calistir({ tool_name: 'Bash', tool_input: { command: c } }, home, isaret);
      assert.equal(s.kod, 0, c);
      assert.equal(s.launcher, false, c);
    }
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

// F7: PowerShell guard zaman asimina ugrarsa ve yuk bir oldurme/alt ajan on filtre desenine uyduysa FAIL-CLOSED (exit 2).
test('F7: guard zaman asimi + desen eslesti -> exit 2; desen yoksa PowerShell hic acilmaz (exit 0)', () => {
  const { home, isaret } = sahteHome();
  try {
    fs.writeFileSync(path.join(home, '.beyin', 'beyin-' + 'launcher.ps1'), "param($Hook,$Agent)\r\n$null=[Console]::In.ReadToEnd()\r\nSet-Content -LiteralPath $env:KG_ISARET -Value 'x'\r\nStart-Sleep -Seconds 8\r\nexit 0\r\n");
    const ek = { ['BEYIN_KILL_' + 'GUARD_ZAMAN_ASIMI_MS']: '700' };
    const k = calistir({ tool_name: 'Bash', tool_input: { command: 'taskkill /IM node.exe /F' } }, home, isaret, ek);
    assert.equal(k.kod, 2, 'zaman asimi + kill deseni: fail-closed');
    assert.match(k.err, /zaman asimi/i);
    fs.rmSync(isaret, { force: true });
    const a = calistir({ tool_name: 'Bash', tool_input: { command: `${cp} -p hi` } }, home, isaret, ek);
    assert.equal(a.kod, 2, 'zaman asimi + alt ajan deseni: fail-closed');
    fs.rmSync(isaret, { force: true });
    const z = calistir({ tool_name: 'Bash', tool_input: { command: 'git status' } }, home, isaret, ek);
    assert.equal(z.kod, 0);
    assert.equal(z.launcher, false);
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

// ---------------------------------------------------------------- E03
function aktarimVault(adet, soruUzunluk) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-tasma-'));
  fs.mkdirSync(path.join(root, 'motor', 'hooks'), { recursive: true });
  fs.copyFileSync(desenler, path.join(root, 'motor', 'hooks', 'gizli-desenler.json'));
  const hd = path.join(root, 'motor', 'scripts', '.state', 'handoff');
  fs.mkdirSync(hd, { recursive: true });
  const ids = [];
  for (let i = 0; i < adet; i++) {
    const id = `20991231T0000${String(10 + i)}-a0${String(i).padStart(2, '0')}`;
    ids.push(id);
    const k = { v: 2, id, ts: new Date().toISOString(), from: { agent: 'codex', project: 'Beyin' }, to: 'claude', toProject: 'projex', kind: 'soru', question: `TASMA-${i} ` + 'u'.repeat(soruUzunluk), status: 'acik' };
    fs.writeFileSync(path.join(hd, `${id}.json`), JSON.stringify(k));
  }
  return { root, ids };
}
function arac(root, oturum, cwd = 'D:\\proje\\projex') {
  const r = spawnSync(process.execPath, [hook], {
    input: JSON.stringify({ session_id: oturum, tool_name: 'Bash', tool_input: { command: 'git status' }, cwd }),
    encoding: 'utf8', timeout: 30000, env: { ...process.env, BEYIN_VAULT: root, BEYIN_CHILD: '', BEYIN_KILL_GUARD: '', BEYIN_AKTAR_ANLIK: '' },
  });
  return { kod: r.status, out: r.stdout };
}
const ctx = (out) => (out ? JSON.parse(out).hookSpecificOutput.additionalContext : '');

test('G1: 1 MB ustu yukte oldurme deseni dolgunun ARKASINA saklanirsa fail-closed (exit 2); desensiz buyuk yuk serbest', () => {
  const { home, isaret } = sahteHome();
  try {
    const dolgu = 'a'.repeat(1100 * 1024);
    const sakli = calistir({ tool_name: 'Bash', tool_input: { command: `echo ${dolgu}; taskkill /IM node.exe /F` } }, home, isaret);
    assert.equal(sakli.kod, 2, `dolgu arkasindaki taskkill engellenmeli (kod=${sakli.kod})`);
    assert.match(sakli.err, /kill guard/i);
    const temiz = calistir({ tool_name: 'Write', tool_input: { file_path: path.join(home, 'x.txt'), content: dolgu } }, home, isaret);
    assert.equal(temiz.kod, 0, `desensiz buyuk yuk engellenmemeli (${temiz.err})`);
    assert.equal(temiz.launcher, false);
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

test('E03: 10 hedefli aktarim tasinca arac cagrisi basina tek "N aktarim bekliyor" satiri, tasan idler isaretlenir, tekrar yok', () => {
  const { root, ids } = aktarimVault(10, 250);
  try {
    const bir = arac(root, 'tasma-1');
    assert.equal(bir.kod, 0);
    const m = ctx(bir.out);
    assert.match(m, /10 aktarim bekliyor/);
    assert.equal((m.match(/\[Hafiza: Aktarim/g) || []).length, 1, 'tek satir');
    assert.equal(m.includes('\n'), false);
    assert.equal(/TASMA-\d/.test(m), false, 'tasmada tam metin dokulmez');
    for (const id of ids) assert.equal(fs.existsSync(path.join(root, 'motor/scripts/.state/handoff-teslim/tasma-1', id)), true, `isaretli: ${id}`);
    assert.equal(arac(root, 'tasma-1').out, '', 'ikinci cagrida tekrar yok');
    assert.equal(arac(root, 'tasma-1').out, '', 'ucuncu cagrida tekrar yok');
    const mk = fs.readdirSync(path.join(root, 'motor/scripts/.state/makbuz')).filter((n) => n.endsWith('.jsonl'))
      .flatMap((n) => fs.readFileSync(path.join(root, 'motor/scripts/.state/makbuz', n), 'utf8').trim().split(/\r?\n/).map((s) => JSON.parse(s)));
    const t = mk.filter((r) => r.outcome === 'SAYI' && /tasan ids=/.test(r.note));
    assert.equal(t.length, 1);
    for (const id of ids) assert.ok(t[0].note.includes(id) || t[0].note.length >= 290, `makbuz notu id icerir: ${id}`);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});

test('E03: tasmayan kucuk aktarim kumesi eskisi gibi tam metinle gelir (kontrol)', () => {
  const { root } = aktarimVault(2, 60);
  try {
    const m = ctx(arac(root, 'tasma-kucuk').out);
    assert.match(m, /TASMA-0/);
    assert.match(m, /TASMA-1/);
    assert.equal(/aktarim bekliyor/.test(m), false);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});

test('anlik teslim: klasor adindaki ozel karakter hedefi bozmaz (R&D kayitta RD)', () => {
  const { root, ids } = aktarimVault(1, 5);
  try {
    const f = path.join(root, 'motor', 'scripts', '.state', 'handoff', `${ids[0]}.json`);
    fs.writeFileSync(f, JSON.stringify({ ...JSON.parse(fs.readFileSync(f, 'utf8')), toProject: 'RD' }));
    assert.doesNotMatch(ctx(arac(root, 'ozel-0', 'D:\\proje\\baska').out), /TASMA-0/);
    assert.match(ctx(arac(root, 'ozel-1', 'D:\\proje\\R&D').out), /TASMA-0/);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});

test('anlik teslim: tam hedef yolu ayni adli baska projeye gitmez', () => {
  const { root, ids } = aktarimVault(1, 5);
  try {
    const f = path.join(root, 'motor', 'scripts', '.state', 'handoff', `${ids[0]}.json`);
    fs.writeFileSync(f, JSON.stringify({ ...JSON.parse(fs.readFileSync(f, 'utf8')), toProject: 'RD', toProjectPath: 'D:/proje/R&D' }));
    assert.doesNotMatch(ctx(arac(root, 'ozel-0', 'D:\\diger\\R&D').out), /TASMA-0/);
    assert.match(ctx(arac(root, 'ozel-1', 'D:\\proje\\R&D').out), /TASMA-0/);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});

test('anlik teslim: kendi yazdigi mesaj oturuma donmez, baska oturuma gider', () => {
  const { root, ids } = aktarimVault(1, 5);
  try {
    const f = path.join(root, 'motor', 'scripts', '.state', 'handoff', `${ids[0]}.json`);
    const h = JSON.parse(fs.readFileSync(f, 'utf8'));
    fs.writeFileSync(f, JSON.stringify({ ...h, from: { ...h.from, session: 'yazan-oturum' } }));
    assert.doesNotMatch(ctx(arac(root, 'yazan-oturum').out), /TASMA-0/);
    assert.match(ctx(arac(root, 'baska-oturum').out), /TASMA-0/);
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});

test('anlik teslim: gosterilen yanit kapanir, soru acik kalir', () => {
  const { root, ids } = aktarimVault(2, 5);
  try {
    const yol = (i) => path.join(root, 'motor', 'scripts', '.state', 'handoff', `${ids[i]}.json`);
    fs.writeFileSync(yol(0), JSON.stringify({ ...JSON.parse(fs.readFileSync(yol(0), 'utf8')), kind: 'yanit' }));
    assert.match(ctx(arac(root, 'yanit-1').out), /TASMA-0/);
    assert.equal(JSON.parse(fs.readFileSync(yol(0), 'utf8')).status, 'tamam');
    assert.equal(JSON.parse(fs.readFileSync(yol(1), 'utf8')).status, 'acik');
  } finally { fs.rmSync(root, { recursive: true, force: true }); }
});
