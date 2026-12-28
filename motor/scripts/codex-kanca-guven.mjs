// Codex kancalarinin guven durumu (doktor icin). Codex, tanimi degisen kancayi 'modified' sayar ve kullanici /hooks
// ekraninda onaylayana kadar SESSIZCE atlar. Durum Codex'in kendi arayuzunden (app-server hooks/list) okunur;
// guven kaydina dokunulmaz, model cagrilmaz. Cikti tek satir JSON: { ok, bizim, diger, toplam } ya da { ok:false, neden }.
import { spawn } from 'node:child_process';
import { pathToFileURL } from 'node:url';

const GUVENLI = new Set(['trusted', 'managed']);
const BIZIM = /beyin-launcher|kill-guard-on|[\\/]\.beyin[\\/]/i;

export function guvenOzeti(sonuc) {
  const r = { ok: true, bizim: [], diger: [], toplam: 0 };
  const gorulen = new Set();
  for (const girdi of sonuc?.data ?? []) {
    for (const h of girdi?.hooks ?? []) {
      if (h?.enabled === false) continue;
      const anahtar = h.key ?? JSON.stringify([h.eventName, h.source, h.pluginId, h.command]);
      if (gorulen.has(anahtar)) continue;
      gorulen.add(anahtar);
      r.toplam++;
      if (GUVENLI.has(h.trustStatus)) continue;
      const bizim = BIZIM.test(String(h.command ?? ''));
      // Komut metni yazilmaz: yol ve parametre tasiyabilir.
      (bizim ? r.bizim : r.diger).push(`${bizim ? '' : `${h.pluginId ?? h.source ?? '?'} `}${h.eventName} (${h.trustStatus})`);
    }
  }
  return r;
}

export function guvenOku({ komut = process.env.BEYIN_CODEX_KOMUT || 'codex app-server', cwd = process.cwd(), sureMs = 10000 } = {}) {
  return new Promise((coz) => {
    let bitti = false, tampon = '';
    const p = spawn(komut, { shell: true, windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'] });
    const son = (r) => {
      if (bitti) return;
      bitti = true;
      clearTimeout(zaman);
      // app-server giris kanali kapaninca kendisi cikar; surec beklenmez.
      try { p.stdin.end(); } catch { /* kapali */ }
      p.stdout.destroy();
      p.unref();
      coz(r);
    };
    const zaman = setTimeout(() => son({ ok: false, neden: `codex ${sureMs} ms icinde yanit vermedi` }), sureMs);
    const yaz = (o) => { try { p.stdin.write(JSON.stringify(o) + '\n'); } catch { /* cikis olayi bildirir */ } };
    p.stdin.on('error', () => {});
    p.on('error', (e) => son({ ok: false, neden: `codex baslatilamadi (${e.code ?? 'hata'})` }));
    p.on('exit', (k) => son({ ok: false, neden: `codex yanit vermeden cikti (kod ${k})` }));
    p.stdout.setEncoding('utf8');
    p.stdout.on('data', (d) => {
      tampon += d;
      for (let i; (i = tampon.indexOf('\n')) >= 0;) {
        const satir = tampon.slice(0, i); tampon = tampon.slice(i + 1);
        let m; try { m = JSON.parse(satir); } catch { continue; }
        if (m.id === 1 && m.result) { yaz({ method: 'initialized' }); yaz({ id: 2, method: 'hooks/list', params: { cwds: [cwd] } }); }
        else if (m.id === 2 && Array.isArray(m.result?.data)) son(guvenOzeti(m.result));
        else if (m.id === 1 || m.id === 2) son({ ok: false, neden: 'bu Codex surumu hooks/list desteklemiyor' });
      }
    });
    yaz({ id: 1, method: 'initialize', params: { clientInfo: { name: 'beyin-doktor', version: '1' } } });
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  console.log(JSON.stringify(await guvenOku({ cwd: process.argv[2] || process.cwd() })));
}
