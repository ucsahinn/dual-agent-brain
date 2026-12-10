# kota.ps1 - G06 (2026-12-10) kota kapisi: yonlendirmeden once Claude ve Codex kotasini okur.
# Yalniz OKUR: Claude .state\kota.json (merkez kota karti yazar) + en yeni Codex rollout'undaki
# rate_limits. Ag cagrisi yok, jeton okunmaz. Codex haftalik >= Esik -> isi Claude uzmanina oner (ADR-013).
# Kullanim: beyin kota [-Esik 80] [-Json]
param([string]$Vault = '', [int]$Esik = 80, [switch]$Json)
$ErrorActionPreference = 'Stop'
if (-not $Vault) { $Vault = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path }
$simdi = [DateTimeOffset]::UtcNow
function Get-Zaman($v) {
    if ($null -eq $v -or "$v" -eq '') { return $null }
    if ("$v" -match '^\d{9,11}$') { return [DateTimeOffset]::FromUnixTimeSeconds([long]$v) }
    try { return [DateTimeOffset]::Parse("$v", [Globalization.CultureInfo]::InvariantCulture) } catch { return $null }
}
# --- Claude ---
$claude = [ordered]@{ kaynak = 'yok'; bes_saat = $null; yedi_gun = $null; olcum = $null }
$kf = Join-Path $Vault 'motor\scripts\.state\kota.json'
if (Test-Path -LiteralPath $kf) {
    try {
        $k = Get-Content -LiteralPath $kf -Raw -Encoding UTF8 | ConvertFrom-Json
        $claude.kaynak = 'kota.json'; $claude.olcum = [string]$k.ts
        $ts = Get-Zaman $k.ts
        if ($ts -and ($simdi - $ts).TotalHours -gt 6) { $claude.kaynak = 'kota.json (ESKI OLCUM, merkez kapaliydi)' }
        foreach ($p in @(@('five_hour', 'bes_saat'), @('seven_day', 'yedi_gun'))) {
            $w = $k.($p[0]); if (-not $w) { continue }
            $r = Get-Zaman $w.resets_at
            $claude[$p[1]] = if ($r -and $r -lt $simdi) { 0 } else { [double]$w.utilization }
        }
    } catch { $claude.kaynak = 'okunamadi' }
}
# --- Codex: en yeni 20 rollout icinde son dolu rate_limits ---
$codex = [ordered]@{ kaynak = 'yok'; birincil = $null; birincil_pencere_dk = $null; sifirlanma = $null; ikincil = $null }
$ck = Join-Path $env:USERPROFILE '.codex\sessions'
if (Test-Path -LiteralPath $ck) {
    $dosyalar = @(Get-ChildItem -LiteralPath $ck -Recurse -Filter 'rollout-*.jsonl' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 20)
    foreach ($f in $dosyalar) {
        $son = $null
        try {
            # Canli Codex oturumu dosyayi yazmak icin acik tutar: FileShare.ReadWrite ile oku (review #1)
            $fs = [IO.FileStream]::new($f.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
            $sr = [IO.StreamReader]::new($fs)
            try { while ($null -ne ($ln = $sr.ReadLine())) { if ($ln.Contains('"used_percent"')) { $son = $ln } } } finally { $sr.Dispose() }
        } catch { continue }
        if (-not $son) { continue }
        $m = [regex]::Match($son, '"primary":\{"used_percent":([\d.]+),"window_minutes":(\d+),"resets_at":(\d+)')
        if (-not $m.Success) { continue }
        $r = Get-Zaman $m.Groups[3].Value
        $codex.kaynak = $f.Name
        $codex.birincil = if ($r -and $r -lt $simdi) { 0 } else { [double]$m.Groups[1].Value }
        $codex.birincil_pencere_dk = [int]$m.Groups[2].Value
        $codex.sifirlanma = if ($r) { $r.ToLocalTime().ToString('yyyy-MM-dd HH:mm') } else { $null }
        $m2 = [regex]::Match($son, '"secondary":\{"used_percent":([\d.]+)(?:,"window_minutes":\d+)?(?:,"resets_at":(\d+))?')
        if ($m2.Success) {
            $r2 = if ($m2.Groups[2].Success) { Get-Zaman $m2.Groups[2].Value } else { $null }
            $codex.ikincil = if ($r2 -and $r2 -lt $simdi) { 0 } else { [double]$m2.Groups[1].Value }
        }
        break
    }
}
# --- Karar ---
$cx = @($codex.birincil, $codex.ikincil) | Where-Object { $null -ne $_ } | Measure-Object -Maximum
$cl = @($claude.bes_saat, $claude.yedi_gun) | Where-Object { $null -ne $_ } | Measure-Object -Maximum
$oneri = 'codex'
$neden = "Codex kotasi esik altinda (%$Esik)"
if ($cx.Count -eq 0) { $oneri = 'bilinmiyor'; $neden = 'Codex kota olcumu yok' }
elseif ($cx.Maximum -ge $Esik) {
    $oneri = 'claude'; $neden = "Codex %$($cx.Maximum) >= %$Esik; is Claude alan uzmanina (ADR-013)"
    if ($cl.Count -and $cl.Maximum -ge 90) { $oneri = 'bekle'; $neden += "; Claude da %$($cl.Maximum): sifirlanmayi bekle" }
}
$sonuc = [ordered]@{ claude = $claude; codex = $codex; esik = $Esik; oneri = $oneri; neden = $neden }
if ($Json) { $sonuc | ConvertTo-Json -Depth 4; exit 0 }
"KOTA KAPISI (esik %$Esik)"
"  Claude : 5 saat %$($claude.bes_saat)  7 gun %$($claude.yedi_gun)  (kaynak $($claude.kaynak), olcum $($claude.olcum))"
"  Codex  : birincil %$($codex.birincil) / $($codex.birincil_pencere_dk) dk, sifirlanma $($codex.sifirlanma)  ikincil %$($codex.ikincil)"
"  Oneri  : $oneri - $neden"
