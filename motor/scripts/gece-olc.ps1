# gece-olc.ps1 - Gece geri getirme olcumu (gom'den sonra) + rank-1 gerileme uyarisi.
#
# NEDEN (1.10.8): geri-getirme-olc yalniz Pazar 05:20'de kosuyordu; gom her gece indeksi
# degistirir. Bir gerileme bir hafta gorunmeden kalabiliyordu. zamanli-kos.ps1 'gom'
# basariyla bitince bu betigi cagirir. Diger gece islerini ENGELLEMEZ: her durumda exit 0.
#
# Gerileme = olcum DUSTU (exit 5) ya da vektor rank-1 bir onceki olcumden -Tolerans kadar
# dustu (ayni kaynak/fixture). Sonuc .state/geri-getirme-gerileme.json'a yazilir; doktor okur.
# engine.log'a tek satir. Model CAGIRMAZ. Olculemeyen gece onceki gerileme bayragini korur;
# olcum -ZamanAsimiSn (600) icinde bitmezse sureci PID ile sonlandirilir.
#
# Kullanim (elle):  powershell -File motor\scripts\gece-olc.ps1 [-Vault <yol>]

param(
    [string]$Vault = '',
    [ValidateRange(0.0, 1.0)][double]$Tolerans = 0.05,
    # Test kancasi: olcum betigi (varsayilan geri-getirme-olc.ps1).
    [string]$OlcBetik = '',
    # Olcum betigi bu kadar saniyede bitmezse PID ile sonlandirilir (gece zinciri asili kalmasin).
    [ValidateRange(10, 7200)][int]$ZamanAsimiSn = 600
)
if (-not $Vault) { $Vault = if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent } }
$vaultOk = $false
try { $vaultOk = [bool]($Vault -and (Test-Path -LiteralPath $Vault -PathType Container) -and (Test-Path -LiteralPath (Join-Path $Vault 'motor\hooks\lib.ps1') -PathType Leaf)) } catch { }
if (-not $vaultOk) { Write-Output "HATA: vault degil (motor\hooks\lib.ps1 yok): '$Vault'"; exit 2 }

$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path $Vault 'motor\hooks\lib.ps1')
$p = Get-BeyinPaths -Vault $Vault
if (-not $OlcBetik) { $OlcBetik = Join-Path $PSScriptRoot 'geri-getirme-olc.ps1' }
$raporF = Join-Path $p.ScrState 'geri-getirme-olc.json'
$gerilemeF = Join-Path $p.ScrState 'geri-getirme-gerileme.json'
$inv = [Globalization.CultureInfo]::InvariantCulture

function Read-GoRapor([string]$Yol) {
    try { if (Test-Path -LiteralPath $Yol -PathType Leaf) { return (Get-Content -LiteralPath $Yol -Raw -Encoding UTF8 | ConvertFrom-Json) } } catch { }
    return $null
}

function Test-GoGerileme {
    # Saf karar: onceki/yeni rapor + cikis kodu (+ onceki gerileme kaydi) -> @{ Gerileme; Neden; Olculdu }
    # Olcum YOKSA (rapor yazilmadi, zaman asimi, vektor hazir degil) karar verilemez: onceki gerileme
    # bayragi KORUNUR (bir gece olculemedi diye kirmizi uyari sessizce sonmesin).
    # exit 5 = olcum DUSTU: rapor bu kosuda yenilenmemis olsa bile gerilemedir.
    param($Onceki, $Yeni, [int]$Kod, [double]$Tol = 0.05, $OncekiKayit = $null)
    if ($Kod -eq 5 -and $null -eq $Yeni) {
        return @{ Gerileme = $true; Olculdu = $true; Neden = 'olcum DUSTU (exit 5; rapor bu kosuda yenilenmedi)' }
    }
    # geri-getirme-olc dort ayri olcut kullanir. Vektor hazir olmasa bile
    # kelime, fixture ve eski not denetimleri gercek bir hata bildirebilir.
    if ($null -ne $Yeni -and ($Kod -eq 5 -or $Yeni.gecti -eq $false)) {
        $nedenler = @()
        if ($Yeni.vektorHazir -and [double]$Yeni.vektor.rank1 -lt [double]$Yeni.esik) {
            $nedenler += "vektor rank-1 $($Yeni.vektor.rank1) < esik $($Yeni.esik)"
        }
        if ([int]$Yeni.bozukSha) { $nedenler += "fixture sha uyusmazligi $($Yeni.bozukSha)" }
        $cek = $Yeni.cekimser
        if ($cek -and [double]$cek.oran -gt [double]$cek.esik) {
            $nedenler += "cekimser yanlis isabet $($cek.oran) > esik $($cek.esik) (kelime $($cek.kelimeYanlis), vektor $($cek.vektorYanlis), vaka $($cek.vaka))"
        }
        if ([int]$Yeni.eskiHit) { $nedenler += "eski not isabeti $($Yeni.eskiHit)" }
        if (-not $nedenler.Count) { $nedenler += "rapor basarisiz, ayrinti yok (kod=$Kod)" }
        return @{ Gerileme = $true; Olculdu = $true; Neden = "olcum DUSTU: $($nedenler -join ', ')" }
    }
    $olculemedi = ''
    if ($null -eq $Yeni) { $olculemedi = $(if ($Kod -eq 124) { 'olcum zaman asimina ugradi' } else { "olcum raporu yok (olculemedi, kod=$Kod)" }) }
    elseif (-not [bool]$Yeni.vektorHazir) { $olculemedi = 'vektor indeksi hazir degil (yalniz kelime olculdu)' }
    if ($olculemedi) {
        if ($null -ne $OncekiKayit -and [bool]$OncekiKayit.gerileme) {
            $kok = if ($OncekiKayit.kokNeden) { [string]$OncekiKayit.kokNeden } else { [string]$OncekiKayit.neden }
            return @{ Gerileme = $true; Olculdu = $false; Neden = "$olculemedi; onceki gerileme SURUYOR ($kok)"; KokNeden = $kok }
        }
        return @{ Gerileme = $false; Olculdu = $false; Neden = $olculemedi }
    }
    $r1 = [double]$Yeni.vektor.rank1
    if ($null -ne $Onceki -and [bool]$Onceki.vektorHazir -and ([string]$Onceki.kaynak -eq [string]$Yeni.kaynak)) {
        $o1 = [double]$Onceki.vektor.rank1
        if ($r1 -lt ($o1 - $Tol)) { return @{ Gerileme = $true; Olculdu = $true; Neden = "vektor rank-1 $o1 -> $r1 (tolerans $Tol)" } }
    }
    return @{ Gerileme = $false; Olculdu = $true; Neden = "vektor rank-1 $r1" }
}

function Invoke-GoOlcum {
    # Olcum betigini zaman asimiyla kosar. Asilirsa sureci PID ile sonlandirir; kod 124.
    param([string]$Betik, [string]$Vault, [int]$ZamanAsimiSn)
    $tmpO = [IO.Path]::GetTempFileName(); $tmpE = [IO.Path]::GetTempFileName()
    try {
        $pr = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $Betik + '"'), '-Vault', ('"' + $Vault + '"')) `
            -WindowStyle Hidden -PassThru -RedirectStandardOutput $tmpO -RedirectStandardError $tmpE -ErrorAction Stop
        if (-not $pr.WaitForExit($ZamanAsimiSn * 1000)) {
            try { Stop-Process -Id $pr.Id -Force -ErrorAction Stop } catch { }
            return 124
        }
        $pr.WaitForExit()
        return [int]$pr.ExitCode
    } catch { return 1 }
    finally { Remove-Item -LiteralPath $tmpO, $tmpE -Force -ErrorAction SilentlyContinue }
}

$onceki = Read-GoRapor $raporF
$oncekiKayit = Read-GoRapor $gerilemeF
$kod = Invoke-GoOlcum -Betik $OlcBetik -Vault $Vault -ZamanAsimiSn $ZamanAsimiSn
$yeni = Read-GoRapor $raporF
# Rapor bu kosuda yazilmadiysa (eski dosya) olculemedi say.
if ($null -ne $yeni -and $null -ne $onceki -and [string]$yeni.ts -eq [string]$onceki.ts) { $yeni = $null }
$karar = Test-GoGerileme -Onceki $onceki -Yeni $yeni -Kod $kod -Tol $Tolerans -OncekiKayit $oncekiKayit

$kayit = [ordered]@{
    v = 1; ts = (Get-Date).ToString('o', $inv); gerileme = [bool]$karar.Gerileme; olculdu = [bool]$karar.Olculdu; neden = [string]$karar.Neden
    kokNeden = $(if ($karar.KokNeden) { [string]$karar.KokNeden } else { [string]$karar.Neden }); kod = $kod
    onceki = $(if ($onceki) { [ordered]@{ ts = [string]$onceki.ts; rank1 = $onceki.vektor.rank1 } } else { $null })
    yeni = $(if ($yeni) { [ordered]@{ ts = [string]$yeni.ts; rank1 = $yeni.vektor.rank1; kelimeRank1 = $yeni.kelime.rank1 } } else { $null })
}
try { Write-BeyinText -Path $gerilemeF -Text ($kayit | ConvertTo-Json -Depth 4) } catch { }
if ($karar.Gerileme) {
    Write-BeyinLog -Vault $Vault -Message "[zamanlayici] UYARI geri getirme gerilemesi: $($karar.Neden) - beyin geri-getirme-olc ile bak (diger gece isleri devam etti)"
} else {
    Write-BeyinLog -Vault $Vault -Message "[zamanlayici] gece geri getirme olcumu: $($karar.Neden) (kod=$kod)"
}
Write-Output ("GECE_OLC_" + $(if ($karar.Gerileme) { 'GERILEME' } else { 'OK' }) + " $($karar.Neden)")
exit 0
