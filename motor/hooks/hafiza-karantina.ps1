# hafiza-karantina.ps1 - Guvenilmeyen oturum hafiza karantinasi (ECC G12 + B7 + B9).
#
# NEDEN (the-security-guide "Memory"): web, e-posta ya da dis repo ile calisan bir oturumun yazdiklari
# kalici hafizaya (80-memory, 40-knowledge) dogrudan giremez. Bu modul onlari makine bolgesine
# (86-compiled\karantina) EKLER:
#   - append-only: dosya yalniz FileMode.Append ile acilir, mevcut icerik yeniden yazilmaz;
#   - her kayit 'trust: unreviewed' etiketi tasir; ruya onayi olmadan 80-memory'ye tasinmaz (bu modul 80-memory'ye YAZMAZ);
#   - yazmadan once ortak sir desenleri (gizli-desenler.json) taranir; eslesen kayit REDDEDILIR ve metin hicbir yere yazilmaz;
#   - desenler yuklenemezse FAIL-CLOSED (yazilmaz);
#   - tarama kismi ise ("okunamayan dosya", dizin okunamadi) sonuc YOK degil INCOMPLETE'tir.

function Get-KarantinaDizin([string]$Vault) { return (Join-Path $Vault '86-compiled\karantina') }

function Get-KarantinaDesenler([string]$Vault) {
    $yol = Join-Path $Vault 'motor\hooks\gizli-desenler.json'
    try {
        $ham = [IO.File]::ReadAllText($yol).TrimStart([char]0xFEFF)
        $liste = ConvertFrom-Json -InputObject $ham   # PS 5.1: dizi tek nesne doner; @() ile sarmalama
        if ($null -eq $liste -or $liste.Count -eq 0) { return $null }
        $out = @()
        foreach ($d in $liste) { $out += , @{ Ad = [string]$d.name; Re = New-Object Text.RegularExpressions.Regex([string]$d.pattern, 'IgnoreCase, CultureInvariant', [TimeSpan]::FromSeconds(2)) } }
        return $out
    } catch { return $null }
}

# Donus: $null = desen yuklenemedi (fail-closed), aksi halde eslesen desen adlari (bos dizi = temiz). Metin ASLA dondurulmez.
function Test-BeyinHafizaSir([string]$Metin, [string]$Vault) {
    $des = Get-KarantinaDesenler $Vault
    if ($null -eq $des) { return $null }
    $ad = New-Object System.Collections.Generic.List[string]
    foreach ($d in $des) {
        try { if ($d.Re.IsMatch($Metin)) { $ad.Add($d.Ad) } } catch { $ad.Add($d.Ad + '(zaman-asimi)') }
    }
    return , $ad.ToArray()
}

function Add-BeyinKarantinaKaydi {
    param([Parameter(Mandatory)][string]$Vault, [Parameter(Mandatory)][string]$Metin, [string]$Kaynak = 'bilinmiyor', [string]$Oturum = '')
    $sir = Test-BeyinHafizaSir $Metin $Vault
    if ($null -eq $sir) { return @{ Yazildi = $false; Neden = 'sir deseni yuklenemedi (fail-closed)'; Dosya = '' } }
    if (@($sir).Count -gt 0) { return @{ Yazildi = $false; Neden = ('sir deseni eslesti: ' + (@($sir) -join ',')); Dosya = '' } }
    $dizin = Get-KarantinaDizin $Vault
    try {
        New-Item -ItemType Directory -Force -Path $dizin | Out-Null
        $dosya = Join-Path $dizin ((Get-Date).ToString('yyyy-MM') + '.md')
        # Basarisiz derlemenin tekrari ayni blogu yeniden eklemez.
        if ((Test-Path -LiteralPath $dosya) -and [IO.File]::ReadAllText($dosya).Contains("`n---`n$Metin`n")) { return @{ Yazildi = $true; Neden = 'zaten kayitli'; Dosya = $dosya } }
        $guvenliOturum = ($Oturum -replace '[^\w-]', '').PadRight(0).Substring(0, [Math]::Min(40, ($Oturum -replace '[^\w-]', '').Length))
        $guvenliKaynak = ($Kaynak -replace '[^\w.-]', '')
        $blok = "`n---`ntrust: unreviewed`nts: $((Get-Date).ToUniversalTime().ToString('o'))`nkaynak: $guvenliKaynak`noturum: $guvenliOturum`n---`n$Metin`n"
        $bayt = (New-Object Text.UTF8Encoding $false).GetBytes($blok)
        $fs = New-Object IO.FileStream($dosya, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        try { $fs.Write($bayt, 0, $bayt.Length) } finally { $fs.Dispose() }
        return @{ Yazildi = $true; Neden = ''; Dosya = $dosya }
    } catch { return @{ Yazildi = $false; Neden = 'yazilamadi: ' + $_.Exception.GetType().Name; Dosya = '' } }
}

# YOK / VAR / INCOMPLETE. Okunamayan dosya ya da dizin hatasi -> INCOMPLETE ("yok" demek yanlis guvence olur).
function Get-BeyinKarantinaTara {
    param([Parameter(Mandatory)][string]$Vault)
    $dizin = Get-KarantinaDizin $Vault
    if (-not (Test-Path -LiteralPath $dizin)) { return @{ Durum = 'YOK'; Sayi = 0; Okunamayan = 0 } }
    $sayi = 0; $okunamayan = 0
    try { $dosyalar = @(Get-ChildItem -LiteralPath $dizin -File -ErrorAction Stop) } catch { return @{ Durum = 'INCOMPLETE'; Sayi = 0; Okunamayan = 1 } }
    foreach ($f in $dosyalar) {
        try { $ham = [IO.File]::ReadAllText($f.FullName); $sayi += ([regex]::Matches($ham, '(?m)^trust: unreviewed\s*$')).Count }
        catch { $okunamayan++ }
    }
    $durum = $(if ($okunamayan -gt 0) { 'INCOMPLETE' } elseif ($sayi -gt 0) { 'VAR' } else { 'YOK' })
    return @{ Durum = $durum; Sayi = $sayi; Okunamayan = $okunamayan }
}

# Gunluk log metnini BLOK blok boler ("### Oturum" basliklari). Meta satirinda 'guven: **dusuk**' olan bloklar
# (flush.ps1: oturumda web/MCP araci kullanildi ya da BEYIN_GUVENSIZ_OTURUM=1) derleme girdisinden CIKARILIR.
# Donus: @{ Guvenilir = <metin>; Karantina = <string[]> }. Guvensiz blok yoksa metin AYNEN doner.
function Select-BeyinGuvenilirBloklar {
    param([AllowEmptyString()][string]$Metin)
    $bos = @{ Guvenilir = $Metin; Karantina = @() }
    if (-not $Metin -or $Metin.IndexOf('guven: **dusuk**', [StringComparison]::Ordinal) -lt 0) { return $bos }
    # Yalniz '### Oturum' boler: ozetin kendi '### Kararlar' satiri blogu bolup kalanini guvenilir sayiyordu (flush.ps1 yalniz '### Oturum'u kacislar).
    $parcalar = [regex]::Split($Metin, '(?m)(?=^### Oturum\s)')
    $iyi = New-Object System.Collections.Generic.List[string]
    $kar = New-Object System.Collections.Generic.List[string]
    foreach ($p in $parcalar) {
        if ($p.StartsWith('### Oturum') -and $p.IndexOf('guven: **dusuk**', [StringComparison]::Ordinal) -ge 0) { $kar.Add($p.TrimEnd()) } else { $iyi.Add($p) }
    }
    return @{ Guvenilir = (-join $iyi); Karantina = $kar.ToArray() }
}

# Guvensiz bloklari karantinaya yazar (trust: unreviewed, sir reddi) ve derleme icin guvenilir metni dondurur.
# Karantina yazimi basarisiz olsa BILE blok derleme girdisinden cikarilir (fail-closed: belirsizse kalici hafizaya girmez).
function Move-BeyinGuvensizBloklarKarantina {
    param([Parameter(Mandatory)][string]$Vault, [AllowEmptyString()][string]$Metin, [Parameter(Mandatory)][string]$Gun)
    $s = Select-BeyinGuvenilirBloklar -Metin $Metin
    $yazilan = 0; $reddedilen = 0
    foreach ($b in @($s.Karantina)) {
        $r = Add-BeyinKarantinaKaydi -Vault $Vault -Metin $b -Kaynak ("daylog-$Gun") -Oturum $Gun
        if ($r.Yazildi) { $yazilan++ } else { $reddedilen++ }
    }
    return @{ Guvenilir = $s.Guvenilir; Yazilan = $yazilan; Reddedilen = $reddedilen }
}
