# Kurulum ve doktor ayni listeyi ve uretilen cmd metnini kullanir.
function Get-BeyinKopyalar([string]$Ev) {
    $beyinKok = Join-Path $Ev '.beyin'
    $cmdIcerik = @'
@echo off
REM beyin - ikinci beyin dagiticisi. Kaynak: <vault>\kurulum\beyin.ps1
REM Bu sarmalayici kur.ps1 tarafindan uretilir; elle duzenleme.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0beyin.ps1" %*
'@
    @(
        @{ K = 'beyin.ps1'; H = (Join-Path $beyinKok 'beyin.ps1') },
        @{ K = 'beyin-launcher.ps1';     H = (Join-Path $beyinKok 'beyin-launcher.ps1') },
        @{ K = 'beyin-launcher-sim.ps1'; H = (Join-Path $Ev '.claude\hooks\beyin-launcher.ps1') },
        # Kill guard node on filtresi (BB5): hooks.json/settings.json bu sabit yola bakar.
        @{ K = '..\motor\hooks\kill-guard-on.mjs'; H = (Join-Path $beyinKok 'kill-guard-on.mjs') },
        # 1.10.7: kill guard'in anlik aktarim yardimcisi ve ortak maske desenleri yaninda durur
        # (vault kopyasi yalniz son care yedektir).
        @{ K = '..\motor\hooks\prompt-counter-native.mjs'; H = (Join-Path $beyinKok 'prompt-counter-native.mjs') },
        @{ K = '..\motor\hooks\gizli-desenler.json'; H = (Join-Path $beyinKok 'gizli-desenler.json') }
        @{ K = 'beyin.cmd'; H = (Join-Path $beyinKok 'beyin.cmd'); Metin = $cmdIcerik + "`n" }
    )
}

function Get-BeyinKopyaFarki([string]$Kurulum, [string]$Ev) {
    foreach ($d in Get-BeyinKopyalar $Ev) {
        try {
            $beklenen = if ($d.K -eq 'beyin.cmd') { $d.Metin } else { [IO.File]::ReadAllText((Join-Path $Kurulum $d.K)) }
            $mevcut = [IO.File]::ReadAllText($d.H)
            # ReadAllText BOM'u ayiklar. Satir sonu bicimi disinda birebir karsilastir.
            if ([string]::Equals(($mevcut -replace '\r\n?', "`n"), ($beklenen -replace '\r\n?', "`n"), [StringComparison]::Ordinal)) { continue }
        } catch { } # Eksik veya okunamayan kopya da farktir.
        [IO.Path]::GetFileName($d.K)
    }
}
