# kullanim.ps1 - Enjekte edilen kavram notu GERCEKTEN kullanildi mi?
#
# NEDEN (2026-10-05, avenoxbeyin evaluate_v3_usage fikri): makbuz ve bahcivan
# "enjekte edildi"yi sayar, "ise yaradi"yi degil. Bu betik retrieval
# makbuzlarindaki kavramlari ayni oturumun Claude transkriptiyle eslestirir:
# model o notu sonradan Read/Grep/Glob ile ACTI mi, ya da cevabinda dosya
# adini ANDI mi? Ucu de ayri sayilir; "bağlama geldi != kullandı != yazıldı"
# (hafiza-os gorunurluk uclusu).
#
# SINIR: yalniz Claude Code transkriptleri (~/.claude/projects/*/<session>.jsonl).
# Codex rollout dosyalarinda ayni sema yok; Codex oturumlari 'transkript yok'
# sayilir ve ayri raporlanir. Transkript guvenilmez veridir: yalniz dosya adi
# eslesmesi aranir, icerik yorumlanmaz, hicbir sey yazilmaz (makbuz haric).
#
# Kullanim:
#   beyin kullanim            son 7 gun
#   beyin kullanim 30         son 30 gun
#   beyin kullanim -Json

param(
    [string]$Vault = $(if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent }),
    [int]$Gun = 7,
    [switch]$Json
)

$ErrorActionPreference = 'SilentlyContinue'
$vaultOk = $false
try { $vaultOk = [bool]($Vault -and (Test-Path -LiteralPath $Vault -PathType Container) -and (Test-Path -LiteralPath (Join-Path $Vault 'motor\hooks\lib.ps1'))) } catch { }
if (-not $vaultOk) { Write-Output "HATA: vault degil (motor\hooks\lib.ps1 yok): '$Vault'  - gun icin -Gun kullan"; exit 2 }
. (Join-Path $Vault 'motor\hooks\lib.ps1')
$p  = Get-BeyinPaths -Vault $Vault
$sw = [Diagnostics.Stopwatch]::StartNew()
if ($Gun -lt 1) { $Gun = 1 }
if ($Gun -gt 90) { $Gun = 90 }

# --- 1) Retrieval makbuzlari: oturum -> enjekte edilen kavramlar -------------
$oturumlar = @{}
$izSon = @{}
foreach ($m in @(Read-BeyinMakbuz -Paths $p -Gun $Gun)) {
    if ([string]$m.script -ne 'retrieval') { continue }
    if ([string]$m.outcome -ne 'ENJEKSIYON') { continue }
    $k = [string]$m.key
    if (-not $k) { continue }
    if (-not $oturumlar.ContainsKey($k)) { $oturumlar[$k] = @{ Ajan = [string]$m.agent; Kavramlar = @{} } }
    foreach ($c in @($m.concepts)) {
        if (-not $c) { continue }
        $oturumlar[$k].Kavramlar[[string]$c] = $true
        $ts = [string]$m.ts
        if (-not $izSon.ContainsKey([string]$c) -or [string]::CompareOrdinal($ts, $izSon[[string]$c]) -gt 0) { $izSon[[string]$c] = $ts }
    }
}

# --- 2) Claude transkript dizini ----------------------------------------------
$projKok = Join-Path $env:USERPROFILE '.claude\projects'
$transkriptler = @{}
if (Test-Path -LiteralPath $projKok) {
    foreach ($f in @(Get-ChildItem -LiteralPath $projKok -Recurse -Filter '*.jsonl' -File -Depth 1 -ErrorAction SilentlyContinue)) {
        # Motorun kendi ozetleyici dokumleri (beyin-engine-cwd) oturum degildir.
        if ($f.DirectoryName -like '*beyin-engine-cwd*') { continue }
        $transkriptler[$f.BaseName] = @{ Yol = $f.FullName; Bicim = 'claude' }
    }
}
# 1.10.7: Codex rollout'lari da eslesir (rollout-<zaman>-<thread-uuid>.jsonl; anahtar thread kimligi).
$codexKok = $(if ($env:CODEX_HOME) { Join-Path $env:CODEX_HOME 'sessions' } else { Join-Path $env:USERPROFILE '.codex\sessions' })
if (Test-Path -LiteralPath $codexKok) {
    foreach ($f in @(Get-ChildItem -LiteralPath $codexKok -Recurse -Filter 'rollout-*.jsonl' -File -ErrorAction SilentlyContinue)) {
        $mx = [regex]::Match($f.BaseName, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})$')
        if ($mx.Success -and -not $transkriptler.ContainsKey($mx.Groups[1].Value)) { $transkriptler[$mx.Groups[1].Value] = @{ Yol = $f.FullName; Bicim = 'codex' } }
    }
}

# --- 3) Eslestirme --------------------------------------------------------------
$sonuc = New-Object System.Collections.Generic.List[object]
$kavramToplam = @{}
$transkriptYok = 0
# SENTETIK OTURUM (1.10.7, olculdu: 186 anahtarin 175'i test/olcum kosusu - kanca-test-*, olcum-*,
# r8*): gercek ajan oturum kimligi UUID'dir. Digerleri olcumden cikarilir, ayri sayilir.
$sentetik = 0
foreach ($k in @($oturumlar.Keys)) {
    if ($k -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') { $sentetik++; $oturumlar.Remove($k) }
}
foreach ($k in $oturumlar.Keys) {
    $o = $oturumlar[$k]
    $tp = $null; $tpBicim = 'claude'
    if ($transkriptler.ContainsKey($k)) { $tp = $transkriptler[$k].Yol; $tpBicim = $transkriptler[$k].Bicim }
    if (-not $tp) {
        $transkriptYok++
        foreach ($c in $o.Kavramlar.Keys) {
            if (-not $kavramToplam.ContainsKey($c)) { $kavramToplam[$c] = @{ enj = 0; acildi = 0; anildi = 0; yok = 0 } }
            $kavramToplam[$c].enj++; $kavramToplam[$c].yok++
        }
        continue
    }
    # Transkript buyuk olabilir; yalniz tool_use ve assistant metni ilgilendirir.
    # Satir satir, bellek dostu; en fazla 64 MB okunur.
    $acilan = @{}; $anilan = @{}; $okundu = $false
    try {
        $fi = Get-Item -LiteralPath $tp
        if ($fi.Length -le 64MB) {
            $okuyucu = New-Object System.IO.StreamReader($tp, [System.Text.Encoding]::UTF8)
            try {
                while (-not $okuyucu.EndOfStream) {
                    $ln = $okuyucu.ReadLine()
                    if (-not $ln) { continue }
                    # Cevapta yalniz dosya adi anilabilir: '86-compiled' ya da enjekte edilen adlardan biri yeter.
                    $ilgili = ($ln.IndexOf('86-compiled', [System.StringComparison]::Ordinal) -ge 0)
                    if (-not $ilgili) { foreach ($c in $o.Kavramlar.Keys) { if ($ln.IndexOf($c, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { $ilgili = $true; break } } }
                    if (-not $ilgili) { continue }
                    # ACILDI (1.10.7): ajanin KENDI arac cagrisi (Read/read_file/shell) kavram dosyasini hedefliyorsa.
                    if ($ln -match '"type"\s*:\s*"(tool_use|function_call)"') {
                        foreach ($c in $o.Kavramlar.Keys) {
                            if ($ln -match ('concepts(\\\\|/)' + [regex]::Escape($c))) { $acilan[$c] = $true }
                        }
                    }
                    # Never search raw JSON: tool results and injected system content
                    # can mention a note without the agent ever using it (R9).
                    $turn = Convert-BeyinLinesToTurns -Lines @($ln) -Format $tpBicim -MaxTurnChars 1048576
                    $plain = @($turn.Turns) -join "`n"
                    foreach ($c in $o.Kavramlar.Keys) {
                        if ($plain.IndexOf($c, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { $anilan[$c] = $true }
                    }
                }
                $okundu = $true
            } finally { $okuyucu.Dispose() }
        }
    } catch { }
    if (-not $okundu) { $transkriptYok++ }   # buyuk ya da okunamayan dokum 'olculdu, kullanilmadi' DEGILDIR
    foreach ($c in $o.Kavramlar.Keys) {
        if (-not $kavramToplam.ContainsKey($c)) { $kavramToplam[$c] = @{ enj = 0; acildi = 0; anildi = 0; yok = 0 } }
        $kavramToplam[$c].enj++
        if (-not $okundu) { $kavramToplam[$c].yok++; continue }
        if ($acilan.ContainsKey($c)) { $kavramToplam[$c].acildi++ }
        elseif ($anilan.ContainsKey($c)) { $kavramToplam[$c].anildi++ }
        $sonuc.Add([pscustomobject]@{ oturum = $k; ajan = $o.Ajan; kavram = $c; acildi = $acilan.ContainsKey($c); anildi = $anilan.ContainsKey($c) })
    }
}

$enjToplam = 0; $acildiToplam = 0; $anildiToplam = 0; $yokToplam = 0
foreach ($c in $kavramToplam.Keys) { $t = $kavramToplam[$c]; $enjToplam += $t.enj; $acildiToplam += $t.acildi; $anildiToplam += $t.anildi; $yokToplam += $t.yok }
$olculen = $enjToplam - $yokToplam
$oran = if ($olculen -gt 0) { [math]::Round(100.0 * ($acildiToplam + $anildiToplam) / $olculen, 1) } else { 0 }

# --- 4) Kullanim sonmesi (BB2): yalniz >=14 gun penceresinde yazilir ---------
$sondu = -1
if ($Gun -ge 14) {
    $sondu = 0
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $sonmeSat = New-Object System.Collections.Generic.List[string]
    $sonmeSat.Add("# kullanim sonmesi (BB2) $((Get-Date).ToString('o', $inv)) pencere=$Gun gun; 5+ olculen enjeksiyonda 0 kullanim -> 0.6; 14 gunden taze not muaf")
    $conceptDir = Join-Path $p.Compiled 'concepts'
    foreach ($c in $kavramToplam.Keys) {
        $t = $kavramToplam[$c]; $olc = $t.enj - $t.yok
        if ($olc -lt 5 -or ($t.acildi + $t.anildi) -gt 0) { continue }
        $nf = Join-Path $conceptDir $c
        if (-not (Test-Path -LiteralPath $nf)) { continue }
        $taze = $false
        try {
            $bas = [IO.File]::ReadAllText($nf); if ($bas.Length -gt 2000) { $bas = $bas.Substring(0, 2000) }
            $mcr = [regex]::Match($bas, '(?m)^created:\s*"?(\d{4}-\d{2}-\d{2})')
            if ($mcr.Success -and ((Get-Date) - [datetime]::ParseExact($mcr.Groups[1].Value, 'yyyy-MM-dd', $inv)).TotalDays -lt 14) { $taze = $true }
        } catch { }
        if ($taze) { continue }
        $sonmeSat.Add("$($c.ToLowerInvariant())$([char]9)0.6$([char]9)$olc$([char]9)0"); $sondu++
    }
    try { Write-BeyinText -Path (Join-Path $p.ScrState 'kullanim-sonme.dat') -Text ($sonmeSat -join "`n") } catch { }
}

$rapor = [ordered]@{
    v = 1; ts = (Get-Date).ToString('o'); gun = $Gun; sonme = $sondu
    oturum = $oturumlar.Count; transkriptYok = $transkriptYok; sentetik = $sentetik
    enjeksiyon = $enjToplam; olculen = $olculen; acildi = $acildiToplam; anildi = $anildiToplam
    kullanimYuzde = $oran
    kavramlar = @($kavramToplam.Keys | Sort-Object { -$kavramToplam[$_].enj } | ForEach-Object {
        $t = $kavramToplam[$_]; [ordered]@{ kavram = $_; enj = $t.enj; acildi = $t.acildi; anildi = $t.anildi; transkriptYok = $t.yok } })
}
# --- 5) Kalici not izi (2026-12-13, Claude memory tool last_accessed fikri) ----
# not-iz.json: dosya -> { son = en son enjeksiyon ts, enj = toplam, kul = acildi+anildi }.
# Pencereden bagimsiz birikir; ayni makbuz iki kez sayilmasin diye 'sonKosu' ts'inden
# eski enjeksiyonlar yalniz 'son' alanini gunceller, sayaca eklenmez. doktor 'hic getirilmemis'
# kontrolu bu dosyayi okur.
try {
    $izYol = Join-Path $p.ScrState 'not-iz.json'
    $iz = @{}; $sonKosu = ''
    if (Test-Path -LiteralPath $izYol) {
        $ij = Get-Content -LiteralPath $izYol -Raw -Encoding UTF8 | ConvertFrom-Json
        $sonKosu = [string]$ij.sonKosu
        foreach ($pr in @($ij.notlar.PSObject.Properties)) { $iz[$pr.Name] = @{ son = [string]$pr.Value.son; enj = [int]$pr.Value.enj; kul = [int]$pr.Value.kul } }
    }
    foreach ($c in $kavramToplam.Keys) {
        if (-not $iz.ContainsKey($c)) { $iz[$c] = @{ son = ''; enj = 0; kul = 0 } }
        $yeni = $izSon[$c]
        if ($yeni -and [string]::CompareOrdinal($yeni, $iz[$c].son) -gt 0) {
            if (-not $sonKosu -or [string]::CompareOrdinal($yeni, $sonKosu) -gt 0) {
                $iz[$c].enj += $kavramToplam[$c].enj
                $iz[$c].kul += ($kavramToplam[$c].acildi + $kavramToplam[$c].anildi)
            }
            $iz[$c].son = $yeni
        }
    }
    $izObj = [ordered]@{ v = 1; sonKosu = (Get-Date).ToString('o'); notlar = [ordered]@{} }
    foreach ($c in @($iz.Keys | Sort-Object)) { $izObj.notlar[$c] = [ordered]@{ son = $iz[$c].son; enj = $iz[$c].enj; kul = $iz[$c].kul } }
    Write-BeyinText -Path $izYol -Text ($izObj | ConvertTo-Json -Depth 5)
} catch { }

try { Write-BeyinText -Path (Join-Path $p.ScrState 'kullanim-son.json') -Text ($rapor | ConvertTo-Json -Depth 5) } catch { }
Write-BeyinMakbuz -Paths $p -Script 'kullanim' -Outcome 'KULLANIM_OK' -DurationMs $sw.ElapsedMilliseconds `
    -Note "gun=$Gun; oturum=$($oturumlar.Count); enj=$enjToplam; acildi=$acildiToplam; anildi=$anildiToplam; yuzde=$oran"

if ($Json) { $rapor | ConvertTo-Json -Depth 5; exit 0 }

"KAVRAM KULLANIMI  (son $Gun gun, $($sw.ElapsedMilliseconds) ms)"
"  Oturum (retrieval makbuzlu) : $($oturumlar.Count)  (transkripti bulunamayan: $transkriptYok; sentetik/test oturumu disarida: $sentetik)"
"  Enjeksiyon                  : $enjToplam kavram-oturum ciftı, olculebilen $olculen"
"  Sonradan ACILDI (Read/Grep) : $acildiToplam"
"  Yalniz cevapta ANILDI       : $anildiToplam"
"  Kullanim orani              : %$oran  (acildi+anildi / olculen)"
if ($olculen -eq 0) { "  (olculebilir oturum yok: retrieval makbuzu ile Claude transkripti eslesmedi)" }
""
"  Kavram                                              enj  acildi  anildi  yok"
foreach ($c in @($kavramToplam.Keys | Sort-Object { -$kavramToplam[$_].enj } | Select-Object -First 25)) {
    $t = $kavramToplam[$c]
    "  {0,-50} {1,4} {2,7} {3,7} {4,4}" -f $(if ($c.Length -gt 50) { $c.Substring(0, 47) + '...' } else { $c }), $t.enj, $t.acildi, $t.anildi, $t.yok
}
if ($sondu -ge 0) { "  Kullanim sonmesi: $sondu not x0.6 (motor\scripts\.state\kullanim-sonme.dat; ayar BEYIN_SONME)" } else { "  Kullanim sonmesi: yazilmadi (en az 14 gunluk pencere gerekir: beyin kullanim 14)" }
"  Rapor: motor\scripts\.state\kullanim-son.json"
exit 0
