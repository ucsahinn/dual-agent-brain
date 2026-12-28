# gemini.ps1 - Gemini'yi (Antigravity CLI 'agy') gizlilik kapisi ve makbuzla kullanir (2026-12-10).
#
# NEDEN: agy video, ses, gorsel ve PDF okuyabilir; Claude ve Codex okuyamaz. Ama gonderilen
# dosya Google'a gider (Antigravity kosullari madde 5: insan incelemeci gorebilir). Bu betik
# kulak-goz skill'inin ONUNE bir kapi koyar, yeni motor yazmaz:
#   - kasa (vault), ajan ayar klasorleri ve sir benzeri dosyalar HIC gonderilmez (cikis 3);
#   - izinli klasor disindaki dosya icin acik -Onay gerekir (cikis 4);
#   - her kosu makbuza yazilir (script 'gemini').
# Kuyruk, yeniden deneme, arka plan yoktur: kosullar agy'nin "dis ajan dongusunde ham model
# vekili" ya da surekli calisan bir hizmetin arka ucu olmasini yasaklar. Her cagri tek seferlik.
#
# Kullanim:
#   beyin gemini kontrol | istekler
#   beyin gemini izle  <video> [--istek izle-taslak ...] [-Onay]
#   beyin gemini dinle <ses>   [--istek dinle-tekrar ...] [-Onay]
#   beyin gemini sor   <dosya> "soru" [-Onay]          (video/ses/gorsel/pdf)
#   beyin gemini md    <pdf|gorsel|ses> [-Cikti x.md] [-Onay]   -> sonra: beyin al x.md
#   beyin gemini kare  <video> <an> [...]              (yerel, gonderim yok)
#
# Ayar (ortam): BEYIN_GEMINI_IZINLI (';' ayrik ek klasorler), BEYIN_AGY_YOLU, BEYIN_KULAKGOZ,
#               KULAK_GOZ_MODEL. Varsayilan izinli: Desktop\yt.
# Cikis: 0 tamam, 1 kullanim, 2 model/kota/arac hatasi, 3 kapi reddi, 4 onay gerekli.

# Yalniz $Alt konumsal; geri kalan her sey (kulak-goz'un --istek gibi bayraklari dahil) $Kalan'a aynen duser.
param(
    [Parameter(Position = 0)][string]$Alt = '',
    [switch]$Onay,
    [Parameter()][string]$Cikti = '',
    [Parameter()][string]$Vault = '',
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Kalan = @()
)

$ErrorActionPreference = 'Stop'
# PS 5.1: param varsayilaninda $PSScriptRoot bos; vault burada cozulur.
if (-not $Vault) { $Vault = if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent } }
$Alt = $Alt.ToLowerInvariant()
$geri = @($Kalan | Where-Object { $null -ne $_ })

$p = $null
$lib = Join-Path $Vault 'motor\hooks\lib.ps1'
if (Test-Path -LiteralPath $lib) { . $lib; $p = Get-BeyinPaths -Vault $Vault }

$MEDYA = @('.mp4', '.mov', '.mkv', '.webm', '.wav', '.mp3', '.m4a', '.flac', '.ogg')
$GORSEL = @('.png', '.jpg', '.jpeg', '.webp', '.pdf')
$KULAK_SOR = @('.wav', '.mp3', '.m4a', '.mp4')
$SINIR = 95MB

function Write-GeminiMakbuz([string]$Sonuc, [string]$Not) {
    if ($p -and (Get-Command Write-BeyinMakbuz -ErrorAction SilentlyContinue)) {
        Write-BeyinMakbuz -Paths $p -Script 'gemini' -Outcome $Sonuc -Model (Get-GeminiModel) -Note $Not
    }
}
function Get-GeminiModel { if ($env:KULAK_GOZ_MODEL) { $env:KULAK_GOZ_MODEL } else { 'gemini-4-neon-high' } }
function Stop-Gemini([int]$Kod, [string]$Sonuc, [string]$Mesaj, [string]$Not = '') {
    if ($Mesaj) { Write-Host $Mesaj }
    Write-GeminiMakbuz $Sonuc $(if ($Not) { $Not } else { $Mesaj })
    exit $Kod
}

function Test-GeminiIcinde([string]$Yol, [string]$Kok) {
    if (-not $Kok) { return $false }
    $k = [IO.Path]::GetFullPath($Kok).TrimEnd('\') + '\'
    return ($Yol + '\').StartsWith($k, [StringComparison]::OrdinalIgnoreCase)
}
function Get-GeminiIzinli {
    $l = @((Join-Path $env:USERPROFILE 'Desktop\yt'))
    if ($env:BEYIN_GEMINI_IZINLI) { $l += @($env:BEYIN_GEMINI_IZINLI -split ';' | Where-Object { $_.Trim() }) }
    return $l
}

# Gizlilik kapisi. Doner: tam yol. Ret: cikis 3 (kesin) ya da 4 (onay gerekli).
function Assert-GeminiKapi([string]$Dosya) {
    if (-not $Dosya) { Stop-Gemini 1 'GEMINI_KULLANIM' "HATA: dosya verilmedi. Kullanim: beyin gemini $Alt <dosya>" }
    if (-not (Test-Path -LiteralPath $Dosya -PathType Leaf)) { Stop-Gemini 1 'GEMINI_KULLANIM' "HATA: dosya yok: $Dosya" }
    $f = Get-Item -LiteralPath $Dosya
    $tam = $f.FullName
    $ad = $f.Name
    if (($f.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Stop-Gemini 3 'GEMINI_RED' "RED: baglanti dosyasi gonderilmez: $ad" "baglanti: $ad" }
    $yasak = @($Vault, (Join-Path $env:USERPROFILE '.ssh'), (Join-Path $env:USERPROFILE '.claude'), (Join-Path $env:USERPROFILE '.codex'),
        (Join-Path $env:USERPROFILE '.agents'), (Join-Path $env:USERPROFILE '.beyin'), (Join-Path $env:USERPROFILE '.aws'), (Join-Path $env:USERPROFILE '.config'))
    foreach ($y in $yasak) { if (Test-GeminiIcinde $tam $y) { Stop-Gemini 3 'GEMINI_RED' "RED: bu klasorden Google'a dosya gonderilmez: $y" "yasak klasor: $ad" } }
    if ($ad -match '(?i)(^\.env|\.(pem|key|pfx|p12|kdbx|ppk)$|secret|credential|token|parola|sifre|password)') {
        Stop-Gemini 3 'GEMINI_RED' "RED: dosya adi sir icerebilir, gonderilmez: $ad" "sir adi: $ad"
    }
    $uz = $f.Extension.ToLowerInvariant()
    if ($uz -notin ($MEDYA + $GORSEL)) { Stop-Gemini 3 'GEMINI_RED' "RED: desteklenmeyen tur '$uz'. Video, ses, gorsel ya da PDF ver." "tur: $uz" }
    $izinli = $false
    foreach ($k in Get-GeminiIzinli) { if (Test-GeminiIcinde $tam $k) { $izinli = $true; break } }
    if (-not $izinli -and -not $Onay) {
        Stop-Gemini 4 'GEMINI_ONAY_GEREK' ("ONAY GEREK: '$ad' izinli klasorlerin disinda. Dosya Antigravity uzerinden Google'a gider; " +
            "kosullara gore insan incelemeci gorebilir. Is/musteri verisi icermiyorsa ayni komutu -Onay ile yinele.") "onay gerek: $ad"
    }
    return $tam
}

function Get-GeminiAgy {
    $aday = @()
    if ($env:BEYIN_AGY_YOLU) { $aday += $env:BEYIN_AGY_YOLU }
    $aday += @(Get-Command agy.exe -CommandType Application -ErrorAction SilentlyContinue | ForEach-Object Source)
    $aday += (Join-Path $env:LOCALAPPDATA 'agy\bin\agy.exe')
    foreach ($a in $aday) { if ($a -and (Test-Path -LiteralPath $a -PathType Leaf)) { return $a } }
    Stop-Gemini 2 'GEMINI_ARAC_YOK' 'HATA: agy bulunamadi. Antigravity CLI kur ya da BEYIN_AGY_YOLU ver.'
}
function Get-GeminiKulak {
    $aday = @($env:BEYIN_KULAKGOZ, (Join-Path $env:USERPROFILE '.claude\skills\kulak-goz\kulak_goz.py'),
        (Join-Path $env:USERPROFILE '.agents\skills\kulak-goz\kulak_goz.py'))
    foreach ($a in $aday) { if ($a -and (Test-Path -LiteralPath $a -PathType Leaf)) { return $a } }
    Stop-Gemini 2 'GEMINI_ARAC_YOK' 'HATA: kulak-goz skill bulunamadi (kulak_goz.py). BEYIN_KULAKGOZ ile yol ver.'
}

function Invoke-GeminiKulak([string[]]$KArgs) {
    $py = Get-GeminiKulak
    $ErrorActionPreference = 'Continue'
    # Cikti dogrudan konsola; donus degeri yalniz cikis kodu olsun.
    # Cikti UTF-8 cozulsun (etkilesimli konsolda OEM 857 Turkce'yi bozuyor); konsol yoksa sessiz gec, sonra geri al.
    $eskiKod = $null; try { $eskiKod = [Console]::OutputEncoding; [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
    try {
        & python -X utf8 $py @KArgs | Out-Host
        return [int]$LASTEXITCODE
    } finally { if ($eskiKod) { try { [Console]::OutputEncoding = $eskiKod } catch { } } }
}

# Gorsel/PDF/kisa medya: dosyayi tek basina gecici klasore koyup agy'ye dogrudan sorar.
function Invoke-GeminiDogrudan([string]$Tam, [string]$Soru) {
    $agy = Get-GeminiAgy
    if ((Get-Item -LiteralPath $Tam).Length -gt $SINIR) { Stop-Gemini 2 'GEMINI_HATA' "HATA: dosya 95 MB'tan buyuk; model okumaz. Video/ses icin 'izle' ya da 'dinle' kullan." }
    $gecici = Join-Path ([IO.Path]::GetTempPath()) ('beyin-gemini-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $gecici | Out-Null
    try {
        $ad = 'girdi' + [IO.Path]::GetExtension($Tam).ToLowerInvariant()
        Copy-Item -LiteralPath $Tam -Destination (Join-Path $gecici $ad)
        $istem = "Open the file $ad in the current folder with your file reading tool and read it directly. " +
            "Do not run shell commands or scripts and do not open any other file or folder. " +
            "Answer only from what is in the file; if you are not sure, say so. Do not invent dates, numbers or text you cannot read.`n`n" +
            "Task: $Soru`n`nAnswer in Turkish."
        # PS 5.1 native arguman aktarimi gomulu cift tirnagi bozar (agy kod 2 doner): tek tirnaga cevir.
        $istem = $istem -replace '"', "'"
        $agyArg = @('--model', (Get-GeminiModel), '--print-timeout', '280s', '-p', $istem)
        Write-Host "1 agy cagrisi (model $(Get-GeminiModel)). Dosya Antigravity uzerinden Google'a gonderilir."
        $ErrorActionPreference = 'Continue'
        Push-Location -LiteralPath $gecici
        $eskiKod = $null; try { $eskiKod = [Console]::OutputEncoding; [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
        try {
            if ([IO.Path]::GetExtension($agy) -ieq '.ps1') { $c = & powershell -NoProfile -ExecutionPolicy Bypass -File $agy @agyArg 2>$null }
            else { $c = & $agy @agyArg 2>$null }
            $kod = $LASTEXITCODE
        } finally { Pop-Location; if ($eskiKod) { try { [Console]::OutputEncoding = $eskiKod } catch { } } }
        return [pscustomobject]@{ Kod = $kod; Metin = (@($c) -join "`n").Trim() }
    } finally { Remove-Item -LiteralPath $gecici -Recurse -Force -ErrorAction SilentlyContinue }
}

$sure = [Diagnostics.Stopwatch]::StartNew()
switch ($Alt) {
    { $_ -in @('kontrol', 'istekler') } {
        $kod = Invoke-GeminiKulak (@($Alt) + $geri)
        Write-GeminiMakbuz $(if ($kod -eq 0) { 'GEMINI_OK' } else { 'GEMINI_HATA' }) $Alt
        exit $kod
    }
    'kare' {
        # Yerel ffmpeg; hicbir sey gonderilmez, kapi gerekmez.
        $kod = Invoke-GeminiKulak (@('kare') + $geri)
        exit $kod
    }
    { $_ -in @('izle', 'dinle') } {
        $tam = Assert-GeminiKapi $(if ($geri.Count) { $geri[0] } else { '' })
        $kod = Invoke-GeminiKulak (@($Alt, $tam) + @($geri | Select-Object -Skip 1))
        $sonuc = switch ($kod) { 0 { 'GEMINI_OK' } 2 { 'GEMINI_KOTA' } default { 'GEMINI_HATA' } }
        Write-GeminiMakbuz $sonuc "$Alt $(Split-Path $tam -Leaf) ($([int]$sure.Elapsed.TotalSeconds) sn)"
        if ($kod -eq 0) { Write-Output 'Not: her bulgu iddiadir; bildirmeden once kare ile dogrula (beyin gemini kare <video> --bulgular <bulgular.json>).' }
        exit $kod
    }
    'sor' {
        $tam = Assert-GeminiKapi $(if ($geri.Count) { $geri[0] } else { '' })
        $soru = (@($geri | Select-Object -Skip 1) -join ' ').Trim()
        if (-not $soru) { Stop-Gemini 1 'GEMINI_KULLANIM' 'HATA: soru yok. Kullanim: beyin gemini sor <dosya> "soru"' }
        $uz = [IO.Path]::GetExtension($tam).ToLowerInvariant()
        if ($uz -in $KULAK_SOR) { $kod = Invoke-GeminiKulak @('sor', $tam, $soru) }
        else { $r = Invoke-GeminiDogrudan $tam $soru; Write-Output $r.Metin; $kod = $(if ($r.Kod -eq 0 -and $r.Metin) { 0 } else { 2 }) }
        Write-GeminiMakbuz $(if ($kod -eq 0) { 'GEMINI_OK' } else { 'GEMINI_HATA' }) "sor $(Split-Path $tam -Leaf) ($([int]$sure.Elapsed.TotalSeconds) sn)"
        if ($kod -eq 0) { Write-Output "`nNot: model ciktisi iddiadir; harf, sayi ve tarihi kaynaktan kendin oku." }
        exit $kod
    }
    'md' {
        $tam = Assert-GeminiKapi $(if ($geri.Count) { $geri[0] } else { '' })
        $hedef = if ($Cikti) { [IO.Path]::GetFullPath($Cikti) } else { [IO.Path]::ChangeExtension($tam, '.gemini.md') }
        if (Test-GeminiIcinde $hedef $Vault) { Stop-Gemini 3 'GEMINI_RED' "RED: cikti kasaya yazilmaz; al komutu kasaya kendisi alir; kasa disi bir cikti yolu ver." }
        if (Test-Path -LiteralPath $hedef) { Stop-Gemini 1 'GEMINI_KULLANIM' "HATA: cikti zaten var, ezilmez: $hedef" }
        $gorev = 'Turn this file into a Markdown note. Sections: "## Ozet" (3-6 bullets), "## Kararlar", "## Yapilacaklar" (who, what, due date only if written), ' +
            '"## Sayilar" (amounts and figures exactly as written, with page number), "## Acik sorular". Leave a section empty with "-" if nothing applies. ' +
            'For audio, quote decisions in the original words.'
        $r = Invoke-GeminiDogrudan $tam $gorev
        if ($r.Kod -ne 0 -or -not $r.Metin) { Stop-Gemini 2 'GEMINI_HATA' "HATA: model cevap vermedi (kod $($r.Kod)). Kota icin: beyin gemini kontrol" }
        $m = $r.Metin -replace '(?s)^```(?:markdown|md)?\s*', '' -replace '(?s)\s*```\s*$', ''
        $mask = Protect-BeyinSecrets -Text $m -Vault $Vault
        if ($mask.Failed) { Stop-Gemini 3 'GEMINI_RED' 'RED: sir maskeleme calismadi; cikti yazilmadi (fail-closed).' }
        $bas = "# $(Split-Path $tam -Leaf) (Gemini ozeti)`n`n> Kaynak: $(Split-Path $tam -Leaf) | Model: $(Get-GeminiModel) | $(Get-Date -Format 'yyyy-MM-dd HH:mm')`n" +
            "> Model ciktisidir; sayi, tarih ve isimleri kaynaktan dogrula.`n`n"
        [IO.File]::WriteAllText($hedef, $bas + $mask.Text.Trim() + "`n", (New-Object Text.UTF8Encoding($false)))
        Write-GeminiMakbuz 'GEMINI_OK' "md $(Split-Path $tam -Leaf) -> $(Split-Path $hedef -Leaf), $($mask.Redactions) maske"
        Write-Output "Yazildi: $hedef"
        Write-Output "Sonraki adim (kasaya almak icin): beyin al `"$hedef`""
        exit 0
    }
    default {
        Write-Output 'Kullanim: beyin gemini kontrol|istekler|izle <video>|dinle <ses>|sor <dosya> "soru"|md <pdf|gorsel|ses> [-Cikti x.md]|kare <video> <an> [-Onay]'
        exit 1
    }
}
