import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const source = path.dirname(fileURLToPath(import.meta.url));
const node = process.execPath;
const ps = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
const fakeKey = 'sk-' + 'ant-abcdefgh1234567890'; // assembled: the release leak scan must not see a literal secret
const fakeAssign = 'API_' + 'KEY=abc12345678901234567890'; // gitleaks:allow (sahte redaksiyon fixture)
const cases = [
  ['first prompt', 'hi'], ['short prompt', 'devam'], ['prompt 15 reminder', 'devam', 14],
  ['prompt 30 reminder', 'devam', 29], ['empty prompt', ''],
  ['retrieval hit', 'Kavram indeksinde semantic retrieval oturum state parity ariyorum'],
  ['long retrieval hit', 'semantic retrieval state parity concept note retrieval output test please'],
  ['long retrieval miss', 'This long prompt should have no matching notes because it discusses unrelated random terms.'],
  ['retrieval duplicate', 'Kavram indeksinde semantic retrieval oturum state parity ariyorum', 0],
  ['open handoff to claude', 'Bu oturumda yeni aktarimlari kontrol et lutfen'],
  ['approval line', 'onayla TASK-012'],
  ['approval quoted', '"onayla TASK-012, TASK-013"'],
  ['approval team form', 'takim baslat R-20261227-000000-abcd'],
  ['approval inside multi-line prompt', 'tamam bakiyorum\nonayla TASK-012\ntesekkurler'],
  ['closed handoff', 'Kapali aktarim kaydini gosterme davranisini kontrol et lutfen'],
  ['secret in prompt', `Bu anahtar ve istem icin test yap: ${fakeKey}`],
  ['secret assignment', `Test icin ${fakeAssign} kullan`],
  ['private tags', 'Lutfen bunu <private>gizli deger</private> olarak ele al'],
  ['private tag secret', `<private>${fakeKey}</private> bu girisi redakte et`],
  ['secret path', `Bu yolu kontrol et ${path.join(os.homedir(), 'Documents', 'Beyin')} ve gizle`],
  ['synthetic task message', '<task-notification>Bir ajan gorevi tamamlandi</task-notification>'],
  ['cross session skip', 'Another Claude session sent a message: long content'],
  ['Codex session marker', 'Uzun ama siradan bir mesaj, Node fallback ile PowerShell esit olmali'],
  ['team worker mode', 'Kisa brief', 0, { AGENTCHEF_TEAM_TASK: 'TASK-1', AGENTCHEF_TEAM_RUN: 'RUN-1' }],
  ['child session', 'hi', 0, { BEYIN_CHILD: '1' }],
  ['large keyword index', 'zip teslim arsivi acilarak kok ve manifest dogrulama hakkinda ne biliyoruz ozetle lutfen'],
  ['real retrieval zip archive', 'zip teslim arsivi acilarak kok ve manifest dogrulama hakkinda ne biliyoruz ozetle lutfen', 0, {}, true],
  ['real retrieval worker ownership', 'zamanli is sahiplik belirteci eski isci yayin engeli hakkinda ne biliyoruz lutfen', 0, {}, true],
  ['real retrieval restart slice', 'zamanlayici yeniden baslatmada ilk dilimi atlama hakkinda ne biliyoruz lutfen', 0, {}, true],
  ['UTF-8 BOM stdin', 'devam', 0, {}, false, true],
];

function copyTree(from, to) {
  fs.mkdirSync(to, { recursive: true });
  for (const ent of fs.readdirSync(from, { withFileTypes: true })) {
    const a = path.join(from, ent.name), b = path.join(to, ent.name);
    if (ent.isDirectory()) copyTree(a, b); else {
      fs.copyFileSync(a, b);
      const stat = fs.statSync(a); fs.utimesSync(b, stat.atime, stat.mtime);
    }
  }
}

const targets = ['zip-teslim-arsivi-acilarak-kok-ve-manifest-dogrulama','zamanli-is-sahiplik-belirteci-eski-isci-yayin-engeli','zamanlayici-yeniden-baslatmada-ilk-dilimi-atlama'];

// Exercise the actual index reader and standout filter on a clean checkout.
// Three orthogonal matches and 50 distractors keep the corpus deterministic.
function seedVectorVault(root, withVectors = true) {
  const notes = path.join(root, '86-compiled', 'concepts');
  const state = path.join(root, 'motor', 'scripts', '.state');
  fs.mkdirSync(notes, { recursive: true });
  fs.mkdirSync(state, { recursive: true });
  const slugs = [...targets, ...Array.from({ length: 50 }, (_, i) => 'unrelated-' + i)];
  const dim = 4, bin = Buffer.alloc(slugs.length * dim * 4);
  const items = slugs.map((slug, i) => {
    bin.writeFloatLE(1, (i * dim + Math.min(i, 3)) * 4);
    const title = slug.replaceAll('-', ' '), file = path.join(notes, slug + '.md');
    fs.writeFileSync(file, `---\ntitle: ${title}\n---\n\nFixture ${i}\n`);
    fs.utimesSync(file, 1700000000, 1700000000);
    return { dosya: slug + '.md', baslik: title, guncel: '', ozet: 'Fixture ' + i, bterim: title.split(' '), gterim: ['fixture'], parcalar: [] };
  });
  if (!withVectors) return;
  fs.writeFileSync(path.join(state, 'kavram-indeks.dat'), JSON.stringify({ items }));
  fs.writeFileSync(path.join(state, 'kavram-vektor.dat'), JSON.stringify({ v: 1, model: 'parity', dim, items: slugs.map(slug => ({ slug })) }));
  fs.writeFileSync(path.join(state, 'kavram-vektor.bin'), bin);
}

async function startEmbeddingServer(fixtureDir) {
  const realVault = process.env.BEYIN_REAL_VAULT_SMOKE === '1' ? path.resolve(source, '..', '..') : fixtureDir;
  if (realVault === fixtureDir) seedVectorVault(fixtureDir);
  const meta = JSON.parse(fs.readFileSync(path.join(realVault, 'motor', 'scripts', '.state', 'kavram-vektor.dat'), 'utf8'));
  const dim = Number(meta.dim), bin = fs.readFileSync(path.join(realVault, 'motor', 'scripts', '.state', 'kavram-vektor.bin'));
  const vectors = Object.fromEntries(targets.map(slug => {
    const i=meta.items.findIndex(x=>String(x.slug).toLowerCase()===slug); if(i<0) throw new Error(`missing vector fixture ${slug}`);
    return [slug,Array.from({length:dim},(_,j)=>bin.readFloatLE((i*dim+j)*4))];
  }));
  const fixtureFile = path.join(fixtureDir, 'vectors.json');
  fs.writeFileSync(fixtureFile,JSON.stringify(vectors),'utf8');
  const script = `const http=require('node:http'),fs=require('node:fs');const v=JSON.parse(fs.readFileSync(process.argv[1],'utf8'));const server=http.createServer((q,s)=>{let b='';q.on('data',x=>b+=x);q.on('end',()=>{const p=JSON.parse(b).input[0].toLowerCase();const key=p.includes('zip teslim')?${JSON.stringify(targets[0])}:p.includes('sahiplik')?${JSON.stringify(targets[1])}:${JSON.stringify(targets[2])};s.writeHead(200,{'content-type':'application/json'});s.end(JSON.stringify({model:${JSON.stringify(meta.model)},embeddings:[v[key]]}))})}).listen(0,'127.0.0.1',()=>console.log(server.address().port));`;
  const child = spawn(process.execPath, ['-e', script, fixtureFile], { stdio: ['ignore','pipe','ignore'], windowsHide: true });
  const port = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => { child.kill(); reject(new Error('local embedding fixture did not start')); }, 5000);
    child.once('error', e => { clearTimeout(timer); reject(e); });
    child.stdout.once('data', data => { clearTimeout(timer); resolve(Number(data.toString().trim())); });
  });
  return { child, url: `http://127.0.0.1:${port}`, realVault, model: meta.model };
}

function snapshot(root) {
  const files = [];
  function walk(dir) {
    if (!fs.existsSync(dir)) return;
    for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
      const p = path.join(dir, ent.name);
      if (ent.isDirectory()) walk(p);
      else {
        // Sole file exclusion: the PowerShell-owned derived concept cache.
        // Node reads this schema but does not serialize it; retrieval results
        // and every other written file remain byte-compared.
        if (p.endsWith(path.join('motor','scripts','.state','kavram-indeks.dat'))) continue;
        let body = fs.readFileSync(p, 'utf8');
        if (p.endsWith(path.join('sessions', 'parity-1.json'))) {
          const state = JSON.parse(body);
          if (state.handoffDamga) state.handoffDamga = '<handoff-stamp>';
          body = JSON.stringify(Object.fromEntries(Object.entries(state).sort(([a], [b]) => a.localeCompare(b))));
        }
        // 1.10.7 cross-session cooldown: unix seconds differ between the two runs; rows stay compared.
        if (p.endsWith('kavram-soguma.tsv')) body = body.replace(/\t\d{9,11}\t/g, '\t<unix>\t');
        if (p.includes(`${path.sep}makbuz${path.sep}`)) body = body.replace(/"ms":\d+/g, '"ms":<elapsed>');
        body = body.replace(/"nonce":"[0-9a-f]+","approvedAt":"[^"]+"/g, '"nonce":"<n>","approvedAt":"<t>"').replace(/"(hash|onceki|prev|ozet)":"[0-9a-f]{16,}"/g, '"$1":"<hash>"');
        body = body.replace(/"ts":"[^"]+"/g, '"ts":"<timestamp>"').replace(/\d{4}-\d\d-\d\d \d\d:\d\d:\d\d/g, '<timestamp>');
        body = body.replace(/\b\d{18}\b/g, '<ticks>');
        files.push([path.relative(root, p).replaceAll('\\', '/'), body]);
      }
    }
  }
  walk(root);
  return files.sort((a, b) => a[0].localeCompare(b[0]));
}

test(`${cases.length} prompt-counter cases match PowerShell output and written state`, async t => {
  let fallbackCount = 0;
  const fixtureDir = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-embed-fixture-'));
  t.after(() => fs.rmSync(fixtureDir, { recursive: true, force: true }));
  const embedding = await startEmbeddingServer(fixtureDir);
  try { for (const [label, prompt, priorCount = 0, extraEnv = {}, seedReal = false, withBom = false] of cases) {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'beyin-pc-parity-'));
    try {
      const roots = ['node-vault', 'ps-vault'].map((n) => path.join(tmp, n));
      const outputs = [];
      for (const root of roots) {
        const hooks = path.join(root, 'motor', 'hooks');
        fs.mkdirSync(hooks, { recursive: true });
        fs.copyFileSync(path.join(source, 'prompt-counter.mjs'), path.join(hooks, 'prompt-counter.mjs'));
        fs.copyFileSync(path.join(source, 'prompt-counter-native.mjs'), path.join(hooks, 'prompt-counter-native.mjs'));
        fs.copyFileSync(path.join(source, 'gizli-desenler.json'), path.join(hooks, 'gizli-desenler.json'));
        fs.copyFileSync(path.join(source, 'prompt-counter.ps1'), path.join(hooks, 'prompt-counter.ps1'));
        fs.copyFileSync(path.join(source, 'lib-hizli.ps1'), path.join(hooks, 'lib-hizli.ps1'));
        if (label === 'open handoff to claude' || label === 'closed handoff') {
          fs.mkdirSync(path.join(root, 'motor', 'scripts', '.state', 'handoff'), { recursive: true });
          const closed = label === 'closed handoff';
          const record = { v:3, id:'20261208T100000-ab12', ts:'2026-12-08T10:00:00.000Z', from:{agent:'codex',project:'parity'}, to:'claude', kind:'soru', question:'Parity handoff fixture question', evidence:'', status:closed?'tamam':'acik', a2aStatus:'submitted', occurrences:1, next:'review the result' };
          fs.writeFileSync(path.join(root, 'motor', 'scripts', '.state', 'handoff', `${record.id}.json`), JSON.stringify(record));
          // Tam saniyeli mtime (kopyalanan/zip'ten cikan kayit): Node damgasi yeni mesaji 'goruldu' saymamali.
          const tam = new Date('2026-12-08T10:00:00.000Z'); fs.utimesSync(path.join(root, 'motor', 'scripts', '.state', 'handoff', `${record.id}.json`), tam, tam);
        }
        if (label.startsWith('retrieval ') || label === 'long retrieval hit' || label === 'retrieval hit') {
          fs.mkdirSync(path.join(root, '86-compiled', 'concepts'), { recursive: true });
          const concept = path.join(root, '86-compiled', 'concepts', 'semantic-retrieval.md');
          fs.writeFileSync(concept, '---\ntitle: Semantic Retrieval\nupdated: 2026-12-08\n---\n\nsemantic retrieval state parity concepts');
          const fixed = new Date('2026-12-08T00:00:00.000Z'); fs.utimesSync(concept, fixed, fixed);
        }
        if (label === 'large keyword index') seedVectorVault(root, false);
        if (seedReal) {
          const realVault = embedding.realVault;
          copyTree(path.join(realVault, '86-compiled', 'concepts'), path.join(root, '86-compiled', 'concepts'));
          const state = path.join(root, 'motor', 'scripts', '.state'); fs.mkdirSync(state, { recursive: true });
          for (const name of ['kavram-indeks.dat', 'kavram-vektor.dat', 'kavram-vektor.bin']) {
            fs.copyFileSync(path.join(realVault, 'motor', 'scripts', '.state', name), path.join(state, name));
            const stat=fs.statSync(path.join(realVault, 'motor', 'scripts', '.state', name)); fs.utimesSync(path.join(state,name),stat.atime,stat.mtime);
          }
          const conceptDir=path.join(root,'86-compiled','concepts'); let newest=0n;
          for(const name of fs.readdirSync(conceptDir).filter(x=>x.endsWith('.md'))){const st=fs.statSync(path.join(conceptDir,name),{bigint:true});const ticks=621355968000000000n+st.mtimeNs/100n;if(ticks>newest)newest=ticks;}
          const indexFile=path.join(state,'kavram-indeks.dat'), cached=JSON.parse(fs.readFileSync(indexFile,'utf8'));
          cached.parmak=`v5-gecerlilik-${(d=>`${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`)(new Date())}-${fs.readdirSync(conceptDir).filter(x=>x.endsWith('.md')).length}-${newest}`;
          fs.writeFileSync(indexFile,JSON.stringify(cached),'utf8');
        }
        const statePath = path.join(hooks, '.state', 'sessions', 'parity-1.json');
        fs.mkdirSync(path.dirname(statePath), { recursive: true });
        fs.writeFileSync(statePath, JSON.stringify({ start: 1700000000, prompts: priorCount, cwd: 'C:\\parity\\workspace', kavram: [], agent: 'claude', pcSayi: 0, pcGun: '', herdrPane: '', seenHandoff: [], handoffDamga: '', pid: 0, takimRun: '', takimKart: '' }));
        const payload = `${withBom ? '\uFEFF' : ''}${JSON.stringify({ session_id: 'parity-1', cwd: 'C:\\parity\\workspace', prompt })}`;
        const program = root === roots[0] ? node : ps;
        const args = root === roots[0] ? [path.join(hooks, 'prompt-counter.mjs')] : ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', path.join(hooks, 'prompt-counter.ps1')];
        const timingFile = path.join(tmp, `${label.replace(/\W+/g,'-')}.timing.jsonl`);
        // PowerShell's ConvertFrom-Json does not accept the BOM from this piped
        // stdin on this host; feed its reference the same JSON without the BOM.
        const referenceInput = withBom && root !== roots[0] ? payload.slice(1) : payload;
        const result = spawnSync(program, args, { cwd: root, input: referenceInput, encoding: 'utf8', timeout: seedReal && root !== roots[0] ? 120000 : 15000, windowsHide: true, env: { ...process.env, ...extraEnv, ...(seedReal ? {BEYIN_OLLAMA_URL:embedding.url,BEYIN_EMBED_MODEL:embedding.model} : {}), ...(root === roots[0] ? {BEYIN_PROMPT_COUNTER_TIMING_FILE:timingFile} : {}), BEYIN_VAULT: root, BEYIN_AGENT: 'claude' } });
        assert.equal(result.error, undefined, `${label}: ${result.error}`);
        assert.equal(result.status, 0, `${label}: ${result.stderr}`);
        if (seedReal) {
          assert.match(result.stdout, /UserPromptSubmit/, `${label}: isolated hook process must emit retrieval output`);
          const expected = targets[prompt.includes('zip teslim') ? 0 : prompt.includes('sahiplik') ? 1 : 2];
          assert.ok(result.stdout.includes(expected + '.md'), `${label}: missing expected concept`);
        }
        if (root === roots[0]) {
          const saved=JSON.parse(fs.readFileSync(path.join(hooks,'.state','sessions','parity-1.json'),'utf8'));
          assert.equal(saved.prompts,priorCount+(extraEnv.BEYIN_CHILD==='1'?0:1),`${label}: state must be keyed to parity-1`);
        }
        if (root === roots[0] && fs.existsSync(timingFile)) {
          const timing = fs.readFileSync(timingFile,'utf8').trim().split(/\r?\n/).filter(Boolean).map(JSON.parse);
          fallbackCount += timing.filter(x => x.fallback === true).length;
        }
        const files = snapshot(root);
        if (label === 'large keyword index') {
          assert.ok(result.stdout.includes(targets[0] + '.md'), 'keyword search must find the rare terms');
          assert.ok(files.some(([name, data]) => name.includes('makbuz') && data.includes('yol=kelime')), 'must exercise keyword retrieval');
        }
        outputs.push({ stdout: result.stdout, files });
      }
      assert.deepEqual(outputs[0], outputs[1], label);
    } finally { fs.rmSync(tmp, { recursive: true, force: true }); }
  }
  } finally { embedding.child.kill(); }
  assert.equal(fallbackCount, 5, 'only the team-run case and the four approval prompts use PowerShell fallback');
  console.log(`Parity corpus fallback count: ${fallbackCount}/${cases.length}`);
});

test('real-vault prompt-counter smoke stays fast and emits retrieval context', { skip: process.env.BEYIN_REAL_VAULT_SMOKE !== '1' }, () => {
  const realVault = path.resolve(source, '..', '..');
  const prompts = [
    'zip teslim arsivi acilarak kok ve manifest dogrulama hakkinda ne biliyoruz ozetle lutfen',
    'zamanli is sahiplik belirteci eski isci yayin engeli hakkinda ne biliyoruz ozetle lutfen',
    'zamanlayici yeniden baslatmada ilk dilimi atlama hakkinda ne biliyoruz ozetle lutfen',
  ];
  const samples = [];
  for (let i=0;i<prompts.length;i++) for(let run=0;run<3;run++) {
    const sid=`real-smoke-${i}-${run}-${Date.now()}-${Math.random().toString(16).slice(2)}`;
    const input=JSON.stringify({session_id:sid,hook_event_name:'UserPromptSubmit',prompt:prompts[i],cwd:realVault});
    const start=performance.now();
    // Repeated latency samples must neither consume nor suppress the user's concept cooldown.
    const result=spawnSync(node,[path.join(realVault,'motor','hooks','prompt-counter.mjs')],{cwd:realVault,input,encoding:'utf8',timeout:10000,windowsHide:true,env:{...process.env,BEYIN_CHILD:'',BEYIN_AGENT:'claude',BEYIN_KAVRAM_SOGUMA_SAAT:'0'}});
    samples.push(performance.now()-start);
    assert.equal(result.error,undefined,`real prompt ${i+1}: ${result.error}`);
    assert.equal(result.status,0,`real prompt ${i+1}: ${result.stderr}`);
    assert.match(result.stdout,/\[Hafiza: Ilgili Kavram/,`real prompt ${i+1} must emit a concept block`);
    // PowerShell can fall back to keyword ranking when its 800 ms embed call times out;
    // that runtime-dependent ranking is checked separately from this Node latency smoke.
  }
  samples.sort((a,b)=>a-b);
  const p50=(samples[4]+samples[5])/2;
  console.log(`Real-vault prompt-counter p50: ${p50.toFixed(1)} ms (${samples.length} runs)`);
  assert.ok(p50<700,`real-vault warm p50 ${p50.toFixed(1)} ms must be under 700 ms`);
});

test('BEYIN_VAULT kill switch silences the Node entry point and writes no state', () => {
  const sid = `killswitch-${Date.now()}-${Math.random().toString(16).slice(2)}`;
  const sessions = path.join(source, '.state', 'sessions');
  const input = JSON.stringify({ session_id: sid, hook_event_name: 'UserPromptSubmit', prompt: 'zip teslim arsivi acilarak kok ve manifest dogrulama hakkinda ne biliyoruz', cwd: source });
  const result = spawnSync(node, [path.join(source, 'prompt-counter.mjs')], { input, encoding: 'utf8', timeout: 10000, windowsHide: true,
    env: { ...process.env, BEYIN_CHILD: '', BEYIN_VAULT: path.join(os.tmpdir(), 'beyin-yok-' + sid) } });
  assert.equal(result.status, 0);
  assert.equal(result.stdout, '');
  assert.equal(fs.existsSync(path.join(sessions, `${sid}.json`)), false);
});

test('Codex: uzun kavram basliginda tavan uygulanir ve kirpilan aktarim tekrar sunulur', () => {
  for (const [raw, limit] of [['4000',4000],['7000',7000],['3999',6500],['7001',6500],['',6500]]) {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'cap-parity-'));
    try {
      const hooks = path.join(root,'motor','hooks');
      const dir = path.join(root,'motor','scripts','.state','handoff');
      fs.mkdirSync(hooks,{recursive:true});
      fs.mkdirSync(dir,{recursive:true});
      for (const f of ['prompt-counter.mjs','prompt-counter-native.mjs','gizli-desenler.json']) fs.copyFileSync(path.join(source,f),path.join(hooks,f));
      seedVectorVault(root,false);
      const prompt = targets[0].replaceAll('-',' ');
      fs.writeFileSync(path.join(root,'86-compiled','concepts',targets[0]+'.md'),'# '+prompt+' '+ 'z'.repeat(8000)+'\n\nFixture');
      const id='20261228T000001-aaaa';
      fs.writeFileSync(path.join(dir,id+'.json'), JSON.stringify({id,ts:new Date().toISOString(),status:'acik',to:'codex',kind:'soru',question:'TAVAN-AKTARIM',from:{agent:'claude'}}));
      const run = text => {
        const r = spawnSync(node,[path.join(hooks,'prompt-counter.mjs')],{cwd:root,encoding:'utf8',timeout:10000,
          env:{...process.env,BEYIN_AGENT:'codex',BEYIN_CODEX_TAVAN:raw,BEYIN_CHILD:'',BEYIN_VAULT:root,AGENTCHEF_TEAM_TASK:'',AGENTCHEF_TEAM_RUN:'',BEYIN_VEKTOR:'0'},
          input:JSON.stringify({session_id:'cap-test',cwd:root,prompt:text})});
        assert.equal(r.status,0,r.stderr);
        return r.stdout ? JSON.parse(r.stdout).hookSpecificOutput.additionalContext : '';
      };
      const out = run(prompt);
      assert.equal(out.length,limit);
      assert.match(out,/Codex baglam tavani/);
      assert.doesNotMatch(out,/TAVAN-AKTARIM/);
      assert.match(run('devam'),/TAVAN-AKTARIM/);
      assert.doesNotMatch(run('devam'),/TAVAN-AKTARIM/);
      if (raw === '4000') {
        // Normal aktarim kisa. Uretici gelecekte daha uzun blok donerse teslim davranisini da sinayalim.
        const native = path.join(hooks,'prompt-counter-native.mjs');
        fs.renameSync(native, path.join(hooks,'real-native.mjs'));
        fs.writeFileSync(native, `
          export * from './real-native.mjs';
          import { handoffContext as real } from './real-native.mjs';
          export function handoffContext(...args) {
            const result = real(...args);
            if (result.context.includes('UZUN-YANIT')) result.context += ' x'.repeat(2500);
            return result;
          }`);
        const extra = '20261228T000002-bbbb', file = path.join(dir,extra+'.json');
        const rec = {id:extra,ts:new Date().toISOString(),status:'acik',to:'codex',kind:'yanit',
          question:'UZUN-YANIT',from:{agent:'claude'},occurrences:1};
        fs.writeFileSync(file, JSON.stringify(rec));
        const notice = run('devam');
        assert.match(notice,/1 aktarim.*beyin\.cmd aktar/);
        assert.doesNotMatch(notice,/UZUN-YANIT/);
        assert.equal(run('devam'),'');
        assert.equal(JSON.parse(fs.readFileSync(file,'utf8')).status,'acik');
        assert.equal(fs.existsSync(path.join(dir,'..','handoff-teslim','cap-test',extra)),false);
        fs.writeFileSync(file, JSON.stringify({...rec,question:'KISA-YANIT'}));
        fs.utimesSync(file,new Date(),new Date(Date.now()+2000));
        assert.match(run('devam'),/KISA-YANIT/);
      }
    } finally {fs.rmSync(root,{recursive:true,force:true});}
  }
});
