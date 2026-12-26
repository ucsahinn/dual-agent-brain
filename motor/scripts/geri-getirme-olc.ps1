# geri-getirme-olc.ps1 - Geri getirme (retrieval) icin DONDURULMUS holdout kapisi.
#
# NEDEN (2026-10-05): Laya'yi gercek vault verisinde %22,8 ile eleyen olcum tek
# seferlik bir Python betigiydi. Avenoxbeyin ayni isi SHA-256 ile dondurulmus
# bir fixture + CI kapisi olarak tutuyor; motorun geri getirme kurallari
# (kademeli kosinus esigi, ek soyucu, durdurma kelimeleri) degistikce
# regresyon GORUNUR olsun.
#
# Vaka = bir kavram notu: sorgu notun ilk paragrafindan turetilir (baslik
# haric), dogru cevap o notun kendisi. Vektor yolu (bge-m3) ve kelime yolu ayri
# olculur: rank-1 isabet, ilk-2 isabet, bos donus (abstain), gecikme p50.
#
# Kullanim:
#   beyin geri-getirme-olc              fixture varsa onu, yoksa deterministik ornegi kosar
#   beyin geri-getirme-olc -Dondur      fixture'i yeniden uretir (sha256 ile) - bilerek yapilir
#   beyin geri-getirme-olc -Vaka 40     ornek buyuklugu (fixture yokken)
#   beyin geri-getirme-olc -Esik 0.8    vektor rank-1 bu oranin altindaysa cikis 5
#   beyin geri-getirme-olc -Json
#
# CEKIMSERLIK + ESKIME (2026-12-13, LongMemEval'den): dogru cevabin YOK oldugu konu disi
# sorgular (cekimser vakalar) bos donmeli; donen hicbir not superseded/invalid/suresi
# dolmus olmamali. Kapi: vektor rank-1 >= Esik VE cekimser yanlis-isabet <= CekimserEsik
# VE eskimis isabet = 0 VE fixture butunluk sha'si tutar.

param(
    [string]$Vault = $(if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent }),
    [int]$Vaka = 40,
    [double]$Esik = 0.8,
    [switch]$Dondur,
    [switch]$Json,
    # DENEY (BB2): varsayilan disi bir ayar DENEY sayilir; rapor geri-getirme-deney.json'a
    # gider ve makbuz OLC_DENEY yazar - haftalik regresyon kapisini (OLC_OK/DUSTU) kirletmez.
    [string]$Fusion = '',
    [int]$TopK = 6,
    [switch]$SonmeYok,
    [double]$CekimserEsik = 0.25
)

$ErrorActionPreference = 'SilentlyContinue'
$vaultOk = $false
try { $vaultOk = [bool]($Vault -and (Test-Path -LiteralPath $Vault -PathType Container) -and (Test-Path -LiteralPath (Join-Path $Vault 'motor\hooks\lib.ps1'))) } catch { }
if (-not $vaultOk) { Write-Output "HATA: vault degil (motor\hooks\lib.ps1 yok): '$Vault'"; exit 2 }
. (Join-Path $Vault 'motor\hooks\lib.ps1')
$defaultFusion = Get-BeyinRetrievalFusion
if (-not $Fusion) { $Fusion = $defaultFusion }
$deney = ($Fusion -ne $defaultFusion -or $TopK -ne 6 -or $SonmeYok)
$p  = Get-BeyinPaths -Vault $Vault
$sw = [Diagnostics.Stopwatch]::StartNew()
$fixtureDir = Join-Path $PSScriptRoot 'fixtures'
$fixture    = Join-Path $fixtureDir 'geri-getirme-holdout.json'
$conceptDir = Join-Path $p.Compiled 'concepts'

function Get-Sorgu([string]$Yol) {
    # Frontmatter ve '# Baslik' atilir; ilk dolu paragraf (en fazla 400 karakter) sorgu olur.
    try {
        $ham = [System.IO.File]::ReadAllText($Yol)
        $ham = $ham -replace ('^' + [char]0xFEFF), ''
        $m = [regex]::Match($ham, '(?s)\A---\r?\n.*?\r?\n---\r?\n?')
        $govde = if ($m.Success) { $ham.Substring($m.Length) } else { $ham }
        # MAKINE BOLUMU DISARIDA (olculdu 2026-10-05): '## Ilgili notlar' altindaki
        # 'Bu bolum MAKINE BAKIMLIDIR...' cumlesi sorgu olunca 11/40 vaka ayni
        # 'makine' notuna gidiyordu - motor degil, uretec hataliydi.
        $mi = [regex]::Match($govde, '(?m)^##[ \t]*[Iiİı]lgili notlar')
        if ($mi.Success) { $govde = $govde.Substring(0, $mi.Index) }
        foreach ($para in ($govde -split "(\r?\n){2,}")) {
            $t = $para.Trim()
            if (-not $t -or $t.StartsWith('#') -or $t.StartsWith('---') -or $t.StartsWith('|') -or $t.StartsWith('>') -or $t.StartsWith('- [[')) { continue }
            if ($t -match 'MAKINE BAKIMLIDIR|yakinlik 0\.\d') { continue }
            $t = ($t -replace '\s+', ' ')
            if ($t.Length -lt 40) { continue }
            if ($t.Length -gt 400) { $t = $t.Substring(0, 400) }
            return $t
        }
    } catch { }
    return ''
}
function Sha256([string]$S) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($S))) -replace '-', '').ToLowerInvariant() } finally { $sha.Dispose() }
}

# --- 1) Vakalar: fixture ya da deterministik ornek ------------------------------
$vakalar = New-Object System.Collections.Generic.List[object]
$kaynak = ''
if ((Test-Path -LiteralPath $fixture) -and -not $Dondur) {
    try {
        $fx = Get-Content -LiteralPath $fixture -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($v in @($fx.vakalar)) { $vakalar.Add([pscustomobject]@{ dosya = [string]$v.dosya; sorgu = [string]$v.sorgu; sha = [string]$v.sha }) }
        $kaynak = "fixture ($($fx.dondurma), $($vakalar.Count) vaka)"
    } catch { $vakalar.Clear() }
}
if ($vakalar.Count -eq 0) {
    $notlar = @(Get-ChildItem -LiteralPath $conceptDir -Filter '*.md' -File -ErrorAction SilentlyContinue | Sort-Object Name)
    if ($notlar.Count -eq 0) { Write-Output 'OLC_HATA_NOT kavram notu yok'; exit 2 }
    if ($Vaka -lt 5) { $Vaka = 5 }
    $adim = [math]::Max(1, [math]::Floor($notlar.Count / $Vaka))
    for ($i = 0; $i -lt $notlar.Count -and $vakalar.Count -lt $Vaka; $i += $adim) {
        $q = Get-Sorgu $notlar[$i].FullName
        if (-not $q) { continue }
        $vakalar.Add([pscustomobject]@{ dosya = $notlar[$i].Name; sorgu = $q; sha = (Sha256 $q) })
    }
    $kaynak = "deterministik ornek (her $adim. not, $($vakalar.Count) vaka)"
    if ($Dondur) {
        New-Item -ItemType Directory -Force -Path $fixtureDir | Out-Null
        $fxObj = [ordered]@{ v = 1; dondurma = (Get-Date).ToString('yyyy-MM-dd'); not = $notlar.Count; vakalar = @($vakalar | ForEach-Object { [ordered]@{ dosya = $_.dosya; sorgu = $_.sorgu; sha = $_.sha } }) }
        Write-BeyinText -Path $fixture -Text ($fxObj | ConvertTo-Json -Depth 5)
        $kaynak += ' -> DONDURULDU: ' + $fixture
    }
}
if ($vakalar.Count -eq 0) { Write-Output 'OLC_HATA_VAKA sorgu uretilebilen not yok'; exit 2 }

# Fixture butunlugu: sorgu metni sha ile dogrulanir (elle oynanmis fixture sahte yesil vermesin).
$bozuk = 0
foreach ($v in $vakalar) { if ((Sha256 $v.sorgu) -ne $v.sha) { $bozuk++ } }

# Cekimser vakalar: vault'ta cevabi olmamasi gereken konu disi sorgular. Fixture'da yoksa
# yerlesik liste kullanilir (deterministik); -Dondur ikisini birlikte dondurur.
$yerlesikCekimser = @(
    'Bu aksam yemekte ne pisirsem, firinda patatesli tavuk mu yoksa mercimek corbasi mi daha iyi olur?',
    'Ankara ile Izmir arasinda trenle seyahat kac saat surer ve bilet fiyatlari ne kadar?',
    'Kediler neden kutulara girmeyi sever, bunun bilimsel bir aciklamasi var mi?',
    'What is the best way to grow tomatoes on a small balcony in a cold climate?',
    'Fenerbahce ile Galatasaray derbisinde son bes macin skorlari neydi?',
    'Ronesans doneminde Floransa sanatcilarinin kullandigi pigmentler nelerdi?',
    'Bir bebegin uyku duzeni ilk alti ayda nasil degisir?',
    'Kis lastigi ne zaman takilmali ve dis derinligi kac milimetre olmali?'
)
$cekimser = New-Object System.Collections.Generic.List[object]
try {
    if ((Test-Path -LiteralPath $fixture) -and -not $Dondur) {
        $fx2 = Get-Content -LiteralPath $fixture -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($c in @($fx2.cekimser)) { if ($c -and $c.sorgu) { $cekimser.Add([pscustomobject]@{ sorgu = [string]$c.sorgu; sha = [string]$c.sha }) } }
        if ($fx2.butunluk) {
            $topla = (@($vakalar | ForEach-Object { $_.sha }) + @($cekimser | ForEach-Object { $_.sha })) -join ''
            if ((Sha256 $topla) -ne [string]$fx2.butunluk) { $bozuk++ }
        }
    }
} catch { }
if ($cekimser.Count -eq 0) { foreach ($q in $yerlesikCekimser) { $cekimser.Add([pscustomobject]@{ sorgu = $q; sha = (Sha256 $q) }) } }
foreach ($c in $cekimser) { if ((Sha256 $c.sorgu) -ne $c.sha) { $bozuk++ } }
if ($Dondur -and (Test-Path -LiteralPath $fixture)) {
    try {
        $fx3 = Get-Content -LiteralPath $fixture -Raw -Encoding UTF8 | ConvertFrom-Json
        $topla = (@($vakalar | ForEach-Object { $_.sha }) + @($cekimser | ForEach-Object { $_.sha })) -join ''
        $fxObj = [ordered]@{ v = 2; dondurma = [string]$fx3.dondurma; not = $fx3.not
            vakalar = @($vakalar | ForEach-Object { [ordered]@{ dosya = $_.dosya; sorgu = $_.sorgu; sha = $_.sha } })
            cekimser = @($cekimser | ForEach-Object { [ordered]@{ sorgu = $_.sorgu; sha = $_.sha } })
            butunluk = (Sha256 $topla) }
        Write-BeyinText -Path $fixture -Text ($fxObj | ConvertTo-Json -Depth 5)
    } catch { }
}

# Eskimis not: status superseded/invalid ya da invalid_at/expires gecmis. Indeks bunlari zaten
# atliyor; bu kontrol o korumanin regresyonunu yakalar.
$eskiOnbellek = @{}
function Test-Eskimis([string]$Dosya) {
    if ($eskiOnbellek.ContainsKey($Dosya)) { return $eskiOnbellek[$Dosya] }
    $sonuc = $false
    try {
        $ham = [IO.File]::ReadAllText((Join-Path $conceptDir $Dosya))
        $m = [regex]::Match($ham, '(?s)\A\uFEFF?---\r?\n(.*?)\r?\n---')
        if ($m.Success) {
            $fm = $m.Groups[1].Value
            if ($fm -match '(?m)^status:\s*"?(superseded|invalid)') { $sonuc = $true }
            foreach ($k in @('invalid_at', 'expires')) {
                $km = [regex]::Match($fm, "(?m)^${k}:\s*""?([0-9][^""\r\n]*)")
                $t = [datetime]::MinValue
                if ($km.Success -and [datetime]::TryParse($km.Groups[1].Value.Trim(), [ref]$t) -and $t -lt (Get-Date)) { $sonuc = $true }
            }
        }
    } catch { }
    $eskiOnbellek[$Dosya] = $sonuc
    return $sonuc
}

# --- 2) Olcum ------------------------------------------------------------------
$vekHazir = Test-BeyinVectorReady -Paths $p
$vekR1 = 0; $vekR2 = 0; $vekBos = 0; $vekMs = New-Object System.Collections.Generic.List[long]
$kelR1 = 0; $kelR2 = 0; $kelBos = 0
$eksik = 0
$eskiHit = 0
$hatalar = New-Object System.Collections.Generic.List[string]
foreach ($v in $vakalar) {
    if (-not (Test-Path -LiteralPath (Join-Path $conceptDir $v.dosya))) { $eksik++; continue }
    if ($vekHazir) {
        $t0 = $sw.ElapsedMilliseconds
        $vr = Find-BeyinRelevantConceptsVec -Paths $p -Query $v.sorgu -EnFazla 5 -TimeoutMs 3000 -Fusion $Fusion -TopK $TopK -OneCikma -SonmeYok:$SonmeYok
        $vekMs.Add($sw.ElapsedMilliseconds - $t0)
        $liste = @()
        if ($vr.Ok) { $liste = @($vr.Sonuc | ForEach-Object { [string]$_.Item.dosya }) }
        foreach ($d in $liste) { if (Test-Eskimis $d) { $eskiHit++; if ($hatalar.Count -lt 10) { $hatalar.Add("eskimis: $d") } } }
        if ($liste.Count -eq 0) { $vekBos++ }
        elseif ($liste[0] -eq $v.dosya) { $vekR1++; $vekR2++ }
        elseif ($liste.Count -gt 1 -and $liste[1] -eq $v.dosya) { $vekR2++ }
        else { if ($hatalar.Count -lt 10) { $hatalar.Add("vektor: $($v.dosya) -> $($liste[0])") } }
    }
    $kl = @(Find-BeyinRelevantConcepts -Paths $p -Query $v.sorgu -EnFazla 5 -SonmeYok:$SonmeYok -Nadir | ForEach-Object { [string]$_.Item.dosya })
    if ($kl.Count -eq 0) { $kelBos++ }
    elseif ($kl[0] -eq $v.dosya) { $kelR1++; $kelR2++ }
    elseif ($kl.Count -gt 1 -and $kl[1] -eq $v.dosya) { $kelR2++ }
}
$cekVek = 0; $cekKel = 0
foreach ($c in $cekimser) {
    if ($vekHazir) {
        $vr = Find-BeyinRelevantConceptsVec -Paths $p -Query $c.sorgu -EnFazla 5 -TimeoutMs 3000 -Fusion $Fusion -TopK $TopK -OneCikma -SonmeYok:$SonmeYok
        if ($vr.Ok -and @($vr.Sonuc).Count -gt 0) { $cekVek++; if ($hatalar.Count -lt 10) { $hatalar.Add("cekimser(vektor): '$($c.sorgu.Substring(0, [math]::Min(40, $c.sorgu.Length)))' -> $([string]@($vr.Sonuc)[0].Item.dosya)") } }
    }
    $kl = @(Find-BeyinRelevantConcepts -Paths $p -Query $c.sorgu -EnFazla 5 -SonmeYok:$SonmeYok -Nadir)
    if ($kl.Count -gt 0) { $cekKel++ }
}
$cn = [math]::Max(1, $cekimser.Count)
$cekOran = [math]::Round([math]::Max($cekVek, $cekKel) / $cn, 3)
$n = $vakalar.Count - $eksik
function Oran($a) { if ($n -gt 0) { return [math]::Round($a / $n, 3) } else { return 0 } }
$p50 = 0
if ($vekMs.Count -gt 0) { $sirali = @($vekMs | Sort-Object); $p50 = $sirali[[math]::Floor($sirali.Count / 2)] }

$vekOk = (-not $vekHazir) -or ((Oran $vekR1) -ge $Esik)
$rapor = [ordered]@{
    v = 1; ts = (Get-Date).ToString('o'); kaynak = $kaynak; vaka = $vakalar.Count; eksik = $eksik; bozukSha = $bozuk
    vektorHazir = $vekHazir
    vektor = [ordered]@{ rank1 = (Oran $vekR1); rank2 = (Oran $vekR2); bos = (Oran $vekBos); p50ms = $p50 }
    kelime = [ordered]@{ rank1 = (Oran $kelR1); rank2 = (Oran $kelR2); bos = (Oran $kelBos) }
    cekimser = [ordered]@{ vaka = $cekimser.Count; vektorYanlis = $cekVek; kelimeYanlis = $cekKel; oran = $cekOran; esik = $CekimserEsik }
    eskiHit = $eskiHit
    esik = $Esik; gecti = ($vekOk -and $bozuk -eq 0 -and $cekOran -le $CekimserEsik -and $eskiHit -eq 0)
    fusion = $Fusion; topK = $TopK; sonme = (-not $SonmeYok); deney = $deney
    ornekHata = @($hatalar)
    sureMs = $sw.ElapsedMilliseconds
}
try { Write-BeyinText -Path (Join-Path $p.ScrState $(if ($deney) { 'geri-getirme-deney.json' } else { 'geri-getirme-olc.json' })) -Text ($rapor | ConvertTo-Json -Depth 5) } catch { }
$kod = if ($deney) { 'OLC_DENEY' } elseif ($rapor.gecti) { 'OLC_OK' } else { 'OLC_DUSTU' }
Write-BeyinMakbuz -Paths $p -Script 'geri-getirme-olc' -Outcome $kod -DurationMs $sw.ElapsedMilliseconds `
    -Note "fusion=$Fusion topK=$TopK sonme=$(-not $SonmeYok); vaka=$n; vektor r1=$(Oran $vekR1) r2=$(Oran $vekR2) bos=$(Oran $vekBos); kelime r1=$(Oran $kelR1); esik=$Esik; bozukSha=$bozuk; cekimser=$cekOran; eski=$eskiHit"

if ($Json) { $rapor | ConvertTo-Json -Depth 5 } else {
    "GERI GETIRME OLCUMU  ($kaynak; $n vaka, $($sw.ElapsedMilliseconds) ms)$(if ($deney) { "  [DENEY: fusion=$Fusion topK=$TopK sonme=$(-not $SonmeYok)]" })"
    if ($vekHazir) { "  Vektor (bge-m3): rank-1 $(Oran $vekR1)  ilk-2 $(Oran $vekR2)  bos $(Oran $vekBos)  p50 $p50 ms" } else { '  Vektor: indeks hazir degil (beyin gom) - yalniz kelime olculdu' }
    "  Kelime         : rank-1 $(Oran $kelR1)  ilk-2 $(Oran $kelR2)  bos $(Oran $kelBos)"
    "  Cekimser       : $($cekimser.Count) konu disi sorgu, yanlis isabet vektor $cekVek / kelime $cekKel (oran $cekOran, esik $CekimserEsik)"
    "  Eskimis isabet : $eskiHit"
    "  Esik (vektor rank-1 >= $Esik): $(if ($rapor.gecti) { 'GECTI' } else { 'DUSTU' })$(if ($bozuk) { "  - fixture sha uyusmazligi: $bozuk" })$(if ($eksik) { "  - silinmis not: $eksik" })"
    foreach ($h in $hatalar) { "    ornek hata: $h" }
    "  Rapor: motor\scripts\.state\geri-getirme-olc.json"
}
if ($rapor.gecti) { exit 0 } else { exit 5 }
