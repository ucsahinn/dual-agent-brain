# telafi.ps1 - Kacirilan gece zincirini (derle, gom, bagla, topla, copcu, maliyet) BIR KEZ kosar.
#
# NEDEN (1.10.8, olculdu 2026-12-09): Windows Update makineyi 02:50-02:58 arasinda yeniden
# baslatti; oturum 09:05'e kadar acilmadi. Gorevler LogonType=Interactive oldugu icin oturum
# yokken kosamaz; StartWhenAvailable da bu durumda kacirilan kosuyu yapmadi -> 12-09 gecesinin
# tum gunluk isleri atlandi. WakeToRun bunu cozmez (makine uyumuyordu, oturum kapaliydi).
# Bu betik 'beyin-telafi' gorevince oturum acilisinda ve kilit acilisinda cagrilir: derleme
# -EsikSaat (26) saatten eskiyse zinciri sirayla kosar. Kilit dosyasi cakismayi onler; kilit
# alindiktan sonra karar yeniden verilir. Yalniz BASARILI derleme taze sayilir: derle duserse
# TELAFI_HATA (exit 1) ve 'basarisiz' isareti yazilir, sonraki acilista yeniden denenir. Adimlar
# arasinda gece gorevi baslarsa ya da gece zinciri yaklasirsa kalan adimlar birakilir.
#
# Varsayilan KURU: plani yazar, hicbir sey kosmaz. -Uygula ile kosar.
#   powershell -File motor\scripts\telafi.ps1            plan
#   powershell -File motor\scripts\telafi.ps1 -Uygula    gerekiyorsa zinciri kos

[CmdletBinding()]
param(
    [string]$Vault = '',
    [switch]$Uygula,
    [ValidateRange(1, 168)][int]$EsikSaat = 26,
    # Gece zinciri bu kadar saat icinde zaten kosacaksa telafi yapilmaz.
    [ValidateRange(0, 24)][int]$YakinSaat = 2,
    # Gorevin sahiplik izi: kurulu dagitici yolu (zamanla/kaldir bunu eylemde arar).
    [string]$Dagitici = '',
    [switch]$Json,
    # Test kancalari: zincir betigi (varsayilan zamanli-kos.ps1) ve gorev durumu JSON'u (gercek Gorev Zamanlayici yerine).
    [string]$ZincirBetik = '',
    [string]$DurumDosya = ''
)
if (-not $Vault) { $Vault = if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent } }
$vaultOk = $false
try { $vaultOk = [bool]($Vault -and (Test-Path -LiteralPath $Vault -PathType Container) -and (Test-Path -LiteralPath (Join-Path $Vault 'motor\hooks\lib.ps1') -PathType Leaf)) } catch { }
if (-not $vaultOk) { Write-Output "HATA: vault degil (motor\hooks\lib.ps1 yok): '$Vault'"; exit 2 }

$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path $Vault 'motor\hooks\lib.ps1')
$p = Get-BeyinPaths -Vault $Vault
$inv = [Globalization.CultureInfo]::InvariantCulture
$simdi = Get-Date
$ZINCIR = @(
    @{ Komut = 'derle' },
    @{ Komut = 'gom' },            # zamanli-kos gom'den sonra gece-olc.ps1'i kosar
    @{ Komut = 'bagla-uygula' },
    @{ Komut = 'topla-uygula'; Arg = @('3') },
    @{ Komut = 'copcu' },
    @{ Komut = 'maliyet-tara' }
)
$kilitF = Join-Path $p.ScrState 'telafi.lock'
$sonF = Join-Path $p.ScrState 'telafi-son.json'

function Get-TelafiSonDerle {
    # En yeni kanit: beyin-derle gorevinin son BASARILI kosusu, derleme-basari.txt, son BASARILI telafi.
    # Basarisiz derle (LastTaskResult != 0, ya da telafi-son.json'da 'basarisiz') taze SAYILMAZ.
    param([hashtable]$Paths, $GorevBilgi)
    $son = [datetime]::MinValue
    try {
        if ($GorevBilgi -and $GorevBilgi.LastRunTime -gt $son) {
            $lr = $GorevBilgi.LastTaskResult
            # Gorev 0 ile biter ama derleme butce/slot/limit yuzunden hic kosmamis olabilir (derleme-atlandi.txt).
            $atlandiF = Join-Path $Paths.ScrState 'derleme-atlandi.txt'
            $atlandi = $false
            if (Test-Path -LiteralPath $atlandiF) {
                $at = (Get-Item -LiteralPath $atlandiF).LastWriteTime
                $atlandi = ($at -ge [datetime]$GorevBilgi.LastRunTime -and $at -le ([datetime]$GorevBilgi.LastRunTime).AddHours(1))
            }
            if ($null -ne $lr -and [long]$lr -eq 0 -and -not $atlandi) { $son = [datetime]$GorevBilgi.LastRunTime }
        }
    } catch { }
    try { $cf = Get-BeyinDerlemeBasariDosyasi -Paths $Paths; if (Test-Path -LiteralPath $cf) { $t = (Get-Item -LiteralPath $cf).LastWriteTime; if ($t -gt $son) { $son = $t } } } catch { }
    try {
        $tf = Join-Path $Paths.ScrState 'telafi-son.json'
        if (Test-Path -LiteralPath $tf) {
            $j = Get-Content -LiteralPath $tf -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($j.bitti) { $t = [datetime]::Parse([string]$j.bitti, [Globalization.CultureInfo]::InvariantCulture); if ($t -gt $son) { $son = $t } }
        }
    } catch { }
    return $son
}

function Get-TelafiKarar {
    # Saf karar. Donus: @{ Gerekli; Neden }
    param([datetime]$Simdi, [datetime]$SonDerle, [int]$EsikSaat, $SonrakiDerle, [int]$YakinSaat, [bool]$GeceKosuyor, [bool]$KilitDolu)
    if ($KilitDolu) { return @{ Gerekli = $false; Neden = 'baska bir telafi kosuyor (kilit)' } }
    if ($GeceKosuyor) { return @{ Gerekli = $false; Neden = 'bir gece gorevi su an kosuyor' } }
    $yas = if ($SonDerle -gt [datetime]'2000-01-01') { ($Simdi - $SonDerle).TotalHours } else { [double]::MaxValue }
    if ($yas -le $EsikSaat) { return @{ Gerekli = $false; Neden = ("son derleme {0:N1} saat once (esik {1})" -f $yas, $EsikSaat) } }
    if (Test-TelafiGeceYakin -Simdi $Simdi -SonrakiDerle $SonrakiDerle -YakinSaat $YakinSaat) {
        return @{ Gerekli = $false; Neden = "gece zinciri yakinda kosacak ($(([datetime]$SonrakiDerle).ToString('HH:mm')))" }
    }
    $yasMetin = if ($yas -eq [double]::MaxValue) { 'hic' } else { ('{0:N1} saat once' -f $yas) }
    return @{ Gerekli = $true; Neden = "son derleme $yasMetin (esik $EsikSaat saat)" }
}

function Test-TelafiGeceYakin {
    param([datetime]$Simdi, $SonrakiDerle, [int]$YakinSaat)
    return [bool]($null -ne $SonrakiDerle -and [datetime]$SonrakiDerle -gt $Simdi -and ([datetime]$SonrakiDerle - $Simdi).TotalHours -lt $YakinSaat)
}

function Test-TelafiDevam {
    # Zincir adimlari ARASINDA: gece gorevi kosmaya basladiysa ya da gece zinciri yakinsa kalan adimlar
    # kosulmaz (gece zinciri onlari zaten yapacak; ayni isi iki kez kosmayiz). Donus: '' (devam) ya da neden.
    param([datetime]$Simdi, [bool]$GeceKosuyor, $SonrakiDerle, [int]$YakinSaat)
    if ($GeceKosuyor) { return 'bir gece gorevi kosmaya basladi' }
    if (Test-TelafiGeceYakin -Simdi $Simdi -SonrakiDerle $SonrakiDerle -YakinSaat $YakinSaat) { return "gece zinciri yakinda kosacak ($(([datetime]$SonrakiDerle).ToString('HH:mm')))" }
    return ''
}

function Get-TelafiGorevDurum {
    # @{ Bilgi (beyin-derle ScheduledTaskInfo ya da $null); GeceKosuyor; Sonraki }
    # -DurumDosya (test kancasi): gercek Gorev Zamanlayici yerine JSON okunur
    #   { "lastRunTime": "...", "lastTaskResult": 0, "nextRunTime": "...", "geceKosuyor": false }
    param([string]$DurumDosya = '')
    $d = @{ Bilgi = $null; GeceKosuyor = $false; Sonraki = $null }
    if ($DurumDosya) {
        try {
            $j = Get-Content -LiteralPath $DurumDosya -Raw -Encoding UTF8 | ConvertFrom-Json
            $ci = [Globalization.CultureInfo]::InvariantCulture
            if ($j.lastRunTime) { $d.Bilgi = [pscustomobject]@{ LastRunTime = [datetime]::Parse([string]$j.lastRunTime, $ci); LastTaskResult = [long]$j.lastTaskResult } }
            $d.GeceKosuyor = [bool]$j.geceKosuyor
            if ($j.nextRunTime) { $d.Sonraki = [datetime]::Parse([string]$j.nextRunTime, $ci) }
        } catch { }
        return $d
    }
    try {
        $d.Bilgi = Get-ScheduledTaskInfo -TaskName 'beyin-derle' -TaskPath '\Beyin\' -ErrorAction Stop
        $gece = @('beyin-derle', 'beyin-gom', 'beyin-bagla', 'beyin-topla-uygula', 'beyin-copcu', 'beyin-maliyet')
        foreach ($t in @(Get-ScheduledTask -TaskPath '\Beyin\' -ErrorAction SilentlyContinue)) {
            if ($gece -contains [string]$t.TaskName -and [string]$t.State -eq 'Running') { $d.GeceKosuyor = $true }
        }
        if ($d.Bilgi -and $d.Bilgi.NextRunTime -gt [datetime]'2000-01-01') { $d.Sonraki = $d.Bilgi.NextRunTime }
    } catch { }
    return $d
}

function Read-TelafiKilit {
    # Donus: @{ Durum = 'yok' | 'canli' | 'bayat'; Icerik }
    # OKUNAMAYAN kilit BAYAT DEGILDIR (sahibi yaziyor olabilir) -> 'canli'.
    param([string]$Yol)
    if (-not (Test-Path -LiteralPath $Yol)) { return @{ Durum = 'yok'; Icerik = '' } }
    $ic = $null
    try { $ic = [IO.File]::ReadAllText($Yol) } catch { return @{ Durum = 'canli'; Icerik = '' } }
    $parca = ([string]$ic).Trim() -split ' '
    $kpid = 0
    if (-not [int]::TryParse([string]$parca[0], [ref]$kpid) -or $kpid -le 0) {
        # Bos/bozuk icerik: sahibi CreateNew ile acip henuz yazmamis olabilir; yalniz yasliysa bayat.
        $yasli = $false; try { $yasli = ((Get-Date) - (Get-Item -LiteralPath $Yol).LastWriteTime).TotalHours -gt 4 } catch { }
        return @{ Durum = $(if ($yasli) { 'bayat' } else { 'canli' }); Icerik = [string]$ic }
    }
    $yasli = $false; try { $yasli = ((Get-Date) - (Get-Item -LiteralPath $Yol).LastWriteTime).TotalHours -gt 4 } catch { }
    if ($yasli -or -not (Get-Process -Id $kpid -ErrorAction SilentlyContinue)) { return @{ Durum = 'bayat'; Icerik = [string]$ic } }
    return @{ Durum = 'canli'; Icerik = [string]$ic }
}

function Enter-TelafiKilit {
    # CreateNew: atomik. Bayat kilit (PID yasamiyor ya da 4 saatten eski) devralinir; silmeden hemen once
    # icerik YENIDEN okunur - degistiyse (baska bir telafi devraldiysa) silinmez.
    param([string]$Yol)
    for ($deneme = 0; $deneme -lt 2; $deneme++) {
        try {
            $fs = [IO.File]::Open($Yol, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
            $b = [Text.Encoding]::ASCII.GetBytes("$PID $((Get-Date).ToString('o', [Globalization.CultureInfo]::InvariantCulture))")
            $fs.Write($b, 0, $b.Length); $fs.Dispose()
            return $true
        } catch {
            $k = Read-TelafiKilit -Yol $Yol
            if ($k.Durum -eq 'yok') { continue }
            if ($k.Durum -ne 'bayat') { return $false }
            $tekrar = $null
            try { $tekrar = [IO.File]::ReadAllText($Yol) } catch { return $false }
            if ([string]$tekrar -cne [string]$k.Icerik) { return $false }
            try { [IO.File]::Delete($Yol) } catch { return $false }
        }
    }
    return $false
}

function Limit-TelafiErteleme($Karar) {
    # Ertelenen telafi (butce/slot/limit) her oturum acilisinda butun zinciri yeniden kosturmasin: bir saat beklenir.
    if (-not $Karar.Gerekli) { return $Karar }
    try {
        $sonK = Get-Content -LiteralPath $sonF -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
        if ($sonK.PSObject.Properties['ertelendi'] -and ((Get-Date) - (Get-Item -LiteralPath $sonF).LastWriteTime).TotalMinutes -lt 60) {
            return @{ Gerekli = $false; Neden = 'derleme son bir saat icinde ertelendi (butce/slot/limit)' }
        }
    } catch { }
    return $Karar
}

# --- Durum toplama (salt okur) ------------------------------------------------
$gd = Get-TelafiGorevDurum -DurumDosya $DurumDosya
$sonDerle = Get-TelafiSonDerle -Paths $p -GorevBilgi $gd.Bilgi
$kilitDolu = ((Read-TelafiKilit -Yol $kilitF).Durum -eq 'canli')
$karar = Get-TelafiKarar -Simdi $simdi -SonDerle $sonDerle -EsikSaat $EsikSaat -SonrakiDerle $gd.Sonraki -YakinSaat $YakinSaat -GeceKosuyor $gd.GeceKosuyor -KilitDolu $kilitDolu
$karar = Limit-TelafiErteleme $karar
$planMetin = @($ZINCIR | ForEach-Object { ($_.Komut + $(if ($_.Arg) { ' ' + ($_.Arg -join ' ') } else { '' })) })

if ($Dagitici -and -not (Test-Path -LiteralPath $Dagitici -PathType Leaf)) {
    Write-BeyinLog -Vault $Vault -Message "[telafi] ATLANDI: dagitici yok ($Dagitici)"
    Write-Output "TELAFI_ATLANDI dagitici yok: $Dagitici"; exit 0
}

if (-not $Uygula -or -not $karar.Gerekli) {
    if ($Json) { [ordered]@{ gerekli = $karar.Gerekli; neden = $karar.Neden; sonDerle = $(if ($sonDerle -gt [datetime]'2000-01-01') { $sonDerle.ToString('o', $inv) } else { $null }); zincir = $planMetin; uygula = [bool]$Uygula } | ConvertTo-Json; exit 0 }
    "TELAFI $(if ($Uygula) { '' } else { '[KURU] ' })- $(if ($karar.Gerekli) { 'GEREKLI' } else { 'gerekmiyor' }): $($karar.Neden)"
    if ($karar.Gerekli) { "  Zincir (sirayla, her adim zamanli-kos uzerinden; derle duserse telafi BASARISIZ sayilir):"; foreach ($z in $planMetin) { "    $z" }; '  gom sonrasi: gece-olc.ps1 (geri getirme gerileme kontrolu)'; '  Adimlar arasinda gece gorevi baslarsa ya da gece zinciri yaklasirsa kalan adimlar birakilir.'; '  Kosmak icin: -Uygula' }
    if ($Uygula) { Write-BeyinLog -Vault $Vault -Message "[telafi] gerekmedi: $($karar.Neden)" }
    exit 0
}

# --- Uygula -------------------------------------------------------------------
if (-not (Enter-TelafiKilit -Yol $kilitF)) { Write-BeyinLog -Vault $Vault -Message '[telafi] ATLANDI: kilit dolu'; 'TELAFI_ATLANDI kilit dolu'; exit 0 }
# Kilidi aldiktan SONRA karar yeniden: baska bir telafi bu arada zinciri bitirmis olabilir.
$gd = Get-TelafiGorevDurum -DurumDosya $DurumDosya
$sonDerle = Get-TelafiSonDerle -Paths $p -GorevBilgi $gd.Bilgi
$karar = Get-TelafiKarar -Simdi (Get-Date) -SonDerle $sonDerle -EsikSaat $EsikSaat -SonrakiDerle $gd.Sonraki -YakinSaat $YakinSaat -GeceKosuyor $gd.GeceKosuyor -KilitDolu $false
$karar = Limit-TelafiErteleme $karar
if (-not $karar.Gerekli) {
    Remove-Item -LiteralPath $kilitF -Force -ErrorAction SilentlyContinue
    Write-BeyinLog -Vault $Vault -Message "[telafi] kilitten sonra gerekmedi: $($karar.Neden)"
    "TELAFI - gerekmiyor (kilitten sonra): $($karar.Neden)"; exit 0
}
$sw = [Diagnostics.Stopwatch]::StartNew()
$sonuclar = New-Object System.Collections.Generic.List[string]
$derleKod = $null; $kesildi = ''; $derleAtlandi = $false
try {
    Write-BeyinLog -Vault $Vault -Message "[telafi] basladi: $($karar.Neden)"
    $zk = if ($ZincirBetik) { $ZincirBetik } else { Join-Path $PSScriptRoot 'zamanli-kos.ps1' }
    $ilk = $true
    foreach ($z in $ZINCIR) {
        if (-not $ilk) {
            $gd2 = Get-TelafiGorevDurum -DurumDosya $DurumDosya
            $kesildi = Test-TelafiDevam -Simdi (Get-Date) -GeceKosuyor $gd2.GeceKosuyor -SonrakiDerle $gd2.Sonraki -YakinSaat $YakinSaat
            if ($kesildi) { $sonuclar.Add("kesildi@$($z.Komut)"); break }
        }
        $ilk = $false
        $za = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $zk, '-Vault', $Vault, '-Komut', $z.Komut)
        if ($z.Arg) { $za += @('-Arg') + @($z.Arg) }
        $kod = 1
        $adimBas = Get-Date
        try { $null = (& powershell.exe @za 2>$null | Out-String); $kod = [int]$LASTEXITCODE } catch { $kod = 1 }
        if ($z.Komut -eq 'derle') {
            $derleKod = $kod
            $atlandiF = Join-Path $p.ScrState 'derleme-atlandi.txt'
            $derleAtlandi = [bool]($kod -eq 0 -and (Test-Path -LiteralPath $atlandiF) -and (Get-Item -LiteralPath $atlandiF).LastWriteTime -ge $adimBas.AddSeconds(-2))
        }
        $sonuclar.Add("$($z.Komut)=$kod")
    }
} finally {
    # 'bitti' YALNIZ derle 0 ile bittiyse yazilir: Get-TelafiSonDerle yalniz 'bitti'yi taze sayar,
    # boylece dusen bir derleme sonraki oturum acilisinda yeniden denenir.
    $kayit = [ordered]@{ neden = $karar.Neden; sonuc = @($sonuclar); kesildi = $kesildi }
    $zaman = (Get-Date).ToString('o', $inv)
    if ($derleAtlandi) { $kayit.Insert(0, 'ertelendi', $zaman) } elseif ($derleKod -eq 0) { $kayit.Insert(0, 'bitti', $zaman) } else { $kayit.Insert(0, 'basarisiz', $zaman) }
    try { Write-BeyinText -Path $sonF -Text ($kayit | ConvertTo-Json) } catch { }
    Remove-Item -LiteralPath $kilitF -Force -ErrorAction SilentlyContinue
}
$ozet = ($sonuclar -join ' ') + $(if ($kesildi) { " (kalan adimlar birakildi: $kesildi)" } else { '' })
$sure = [math]::Round($sw.Elapsed.TotalSeconds, 1)
if ($derleAtlandi) {
    Write-BeyinLog -Vault $Vault -Message "[telafi] derleme kosmadi (butce/slot/limit, $sure sn): $ozet - sonraki oturum acilisinda yeniden denenecek"
    Write-BeyinMakbuz -Paths $p -Script 'telafi' -Outcome 'TELAFI_ERTELENDI' -DurationMs $sw.ElapsedMilliseconds -Note "$($karar.Neden); $ozet"
    "TELAFI_ERTELENDI $ozet"
    exit 0
}
if ($derleKod -eq 0) {
    Write-BeyinLog -Vault $Vault -Message "[telafi] bitti ($sure sn): $ozet"
    Write-BeyinMakbuz -Paths $p -Script 'telafi' -Outcome 'TELAFI_OK' -DurationMs $sw.ElapsedMilliseconds -Note "$($karar.Neden); $ozet"
    "TELAFI_OK $ozet"
    exit 0
}
Write-BeyinLog -Vault $Vault -Message "[telafi] UYARI derle basarisiz (kod=$derleKod, $sure sn): $ozet - sonraki oturum acilisinda yeniden denenecek"
Write-BeyinMakbuz -Paths $p -Script 'telafi' -Outcome 'TELAFI_HATA' -DurationMs $sw.ElapsedMilliseconds -Note "derle kod=${derleKod}; $ozet"
"TELAFI_HATA derle kod=$derleKod $ozet"
exit 1
