# geribildirim.ps1 - Kavram notuna kullanici geri bildirimi: dogru / yanlis / eskimis.
#
# NEDEN (2026-12-13, avenoxbeyin RUNTIME feedback + LongMemEval guncelleme vakalari):
# yanlis ya da eskimis oldugu soylenen not, duzeltilene kadar ayni haliyle yeniden
# sunulmamali. Not dosyasina DOKUNULMAZ (86-compiled makine bolgesi): karar
# .state\not-geribildirim.dat'a yazilir ve retrieval carpanina eklenir:
#   yanlis  -> skor x0.3     eskimis -> skor x0.05     dogru -> kayit silinir
# Not sonradan degisirse (derleyici guncellediyse) kayit kendiliginden gecersiz olur:
# satirda notun o anki degisim zamani tutulur, okuyucu farkli zamanda kaydi yok sayar.
#
# Kullanim:
#   beyin geribildirim <not.md> yanlis|eskimis|dogru
#   beyin geribildirim -Liste

param(
    [string]$Vault = $(if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent }),
    [string]$Not = '',
    [string]$Tur = '',
    [switch]$Liste
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath (Join-Path $Vault 'motor\hooks\lib.ps1'))) { Write-Output "HATA: vault degil: '$Vault'"; exit 2 }
. (Join-Path $Vault 'motor\hooks\lib.ps1')
$p = Get-BeyinPaths -Vault $Vault
$dat = Join-Path $p.ScrState 'not-geribildirim.dat'
$conceptDir = Join-Path $p.Compiled 'concepts'
$carpan = @{ yanlis = '0.3'; eskimis = '0.05' }

$satirlar = New-Object System.Collections.Generic.List[string]
if (Test-Path -LiteralPath $dat) { foreach ($s in [IO.File]::ReadAllLines($dat)) { if ($s -and -not $s.StartsWith('#')) { $satirlar.Add($s) } } }

if ($Liste -or (-not $Not -and -not $Tur)) {
    if ($satirlar.Count -eq 0) { 'Geri bildirim kaydi yok.'; exit 0 }
    'GERI BILDIRIM (not / carpan / tur / tarih / durum)'
    foreach ($s in $satirlar) {
        $par = $s.Split([char]9)
        $nf = Join-Path $conceptDir $par[0]
        $durum = if (-not (Test-Path -LiteralPath $nf)) { 'not silinmis' } elseif ((Get-Item -LiteralPath $nf).LastWriteTimeUtc.Ticks.ToString() -ne $par[2]) { 'not degisti - kayit pasif' } else { 'etkin' }
        "  {0}  x{1}  {2}  {3}  {4}" -f $par[0], $par[1], $par[3], $par[4], $durum
    }
    exit 0
}

$Tur = $Tur.ToLowerInvariant()
if ($Tur -notin @('dogru', 'yanlis', 'eskimis')) { 'Kullanim: beyin geribildirim <not.md> yanlis|eskimis|dogru  |  beyin geribildirim -Liste'; exit 2 }
$ad = [IO.Path]::GetFileName($Not.Trim())
if (-not $ad.EndsWith('.md')) { $ad += '.md' }
if ($ad -cnotmatch '^[A-Za-z0-9._-]+\.md$') { "HATA: gecersiz not adi: $ad"; exit 2 }
$nf = Join-Path $conceptDir $ad
if (-not (Test-Path -LiteralPath $nf)) { "HATA: kavram notu yok: 86-compiled/concepts/$ad"; exit 3 }

# Oku-yaz bagla.ps1 damga yenilemesiyle ayni kilit altinda (araya giren yazim kaybolmasin).
Invoke-BeyinWithLock -LockPath (Join-Path $p.ScrState 'geribildirim.lock') -TimeoutSeconds 10 -Action {
    $kalan = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $dat) { foreach ($s in [IO.File]::ReadAllLines($dat)) { if ($s -and -not $s.StartsWith('#') -and $s.Split([char]9)[0] -ne $ad.ToLowerInvariant()) { $kalan.Add($s) } } }
    if ($Tur -ne 'dogru') {
        $ticks = (Get-Item -LiteralPath $nf).LastWriteTimeUtc.Ticks
        $kalan.Add(($ad.ToLowerInvariant(), $carpan[$Tur], $ticks, $Tur, (Get-Date).ToString('yyyy-MM-dd')) -join [char]9)
    }
    $baslik = "# not-geribildirim: ad<TAB>carpan<TAB>notMtimeTicks<TAB>tur<TAB>tarih (beyin geribildirim)"
    Write-BeyinText -Path $dat -Text ((@($baslik) + @($kalan.ToArray())) -join "`n")
}
Write-BeyinMakbuz -Paths $p -Script 'geribildirim' -Outcome ('GB_' + $Tur.ToUpperInvariant()) -DurationMs 0 -Concepts @($ad) -Note "tur=$Tur"
if ($Tur -eq 'dogru') { "Tamam: $ad icin geri bildirim kaldirildi." } else { "Tamam: $ad '$Tur' isaretlendi (retrieval x$($carpan[$Tur])); not degisince kayit kendiliginden pasiflesir." }
exit 0
