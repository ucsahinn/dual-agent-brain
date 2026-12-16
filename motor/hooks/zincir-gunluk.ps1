# zincir-gunluk.ps1 - Hash zincirli olay gunlugu (ECC B8) + yan etki siniflari SE0-SE4.
#
# Pano olaylari, aktarimlar ve takim kosusu kararlari .state\zincir\<tur>.jsonl dosyasina EKLENIR (append-only).
# Her kayit oncekinin hash'ini tasir: hash = SHA256(onceki | seq | ts | tur | olay | se | veri). Bir kaydi degistirmek,
# silmek ya da araya eklemek zinciri bozar; `beyin doktor` (Test-BeyinZincir) bunu bildirir.
#
# Yan etki siniflari:
#   SE0 salt okuma  SE1 gecici/yerel durum  SE2 vault/dosya yazimi (yerel)  SE3 dis yan etki (ag, dis servis, gonderim)
#   SE4 geri alinamaz/yikici/parali.
# Yeniden oynatma (Invoke-BeyinZincirYenidenOynat): SE3+ REDDEDILIR; 'tamamlandi' kaydiyla (veri.ref = seq) kapatilmis
# yan etki yeniden oynatilmaz; bozuk zincir hic oynatilmaz.

$script:ZincirSe = @('SE0', 'SE1', 'SE2', 'SE3', 'SE4')
$script:ZincirSifir = ('0' * 64)

function Get-ZincirYol([string]$Vault, [string]$Tur) {
    if ($Tur -cnotmatch '^[A-Za-z0-9-]{1,32}$') { throw "gecersiz zincir turu: $Tur" }
    return (Join-Path $Vault "motor\scripts\.state\zincir\$Tur.jsonl")
}
function Get-ZincirHash([string]$Onceki, [int]$Seq, [string]$Ts, [string]$Tur, [string]$Olay, [string]$Se, [string]$VeriJson) {
    $girdi = "$Onceki|$Seq|$Ts|$Tur|$Olay|$Se|$VeriJson"
    $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($girdi))
    return (-join ($h | ForEach-Object { $_.ToString('x2') }))
}
# Veri alanindaki sir benzeri degerleri maskeler (gizli-desenler.json; yoksa degerler hic yazilmaz: fail-closed).
function Protect-ZincirVeri([string]$Vault, [string]$Json) {
    $yol = Join-Path $Vault 'motor\hooks\gizli-desenler.json'
    $liste = $null
    try { $liste = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($yol).TrimStart([char]0xFEFF)) } catch { }
    if ($null -eq $liste -or $liste.Count -eq 0) { return '{"maskeleme":"desen-yok"}' }
    foreach ($d in $liste) {
        try { $Json = [regex]::Replace($Json, [string]$d.pattern, '[REDAKTE]', 'IgnoreCase, CultureInvariant', [TimeSpan]::FromSeconds(2)) } catch { return '{"maskeleme":"zaman-asimi"}' }
    }
    return $Json
}
function Add-BeyinZincirKaydi {
    param([Parameter(Mandatory)][string]$Vault, [Parameter(Mandatory)][string]$Tur, [Parameter(Mandatory)][string]$Olay,
          [Parameter(Mandatory)][string]$Se, [hashtable]$Veri = @{})
    if ($script:ZincirSe -notcontains $Se) { throw "gecersiz yan etki sinifi: $Se (SE0-SE4)" }
    $yol = Get-ZincirYol $Vault $Tur
    New-Item -ItemType Directory -Force -Path (Split-Path $yol -Parent) | Out-Null
    $mutex = New-Object Threading.Mutex($false, ('Global\beyin-zincir-' + (($Vault + $Tur).GetHashCode().ToString('x'))))
    $kilit = $false
    try {
        try { $kilit = $mutex.WaitOne(5000) } catch [Threading.AbandonedMutexException] { $kilit = $true }
        if (-not $kilit) { throw 'zincir kilidi alinamadi' }
        $onceki = $script:ZincirSifir; $seq = 1
        if (Test-Path -LiteralPath $yol) {
            $son = [IO.File]::ReadAllLines($yol) | Where-Object { $_ } | Select-Object -Last 1
            if ($son) { $o = $son | ConvertFrom-Json; $onceki = [string]$o.hash; $seq = [int]$o.seq + 1 }
        }
        $ts = [DateTime]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
        $veriJson = Protect-ZincirVeri $Vault (ConvertTo-Json -InputObject $Veri -Compress -Depth 6)
        $hash = Get-ZincirHash $onceki $seq $ts $Tur $Olay $Se $veriJson
        # veri satira ham JSON olarak girer (hash ayni dizeyle hesaplandi): yeniden serilestirme farki dogrulamayi bozmasin.
        $satir = '{"seq":' + $seq + ',"ts":"' + $ts + '","tur":"' + $Tur + '","olay":' + (ConvertTo-Json -InputObject $Olay -Compress) + ',"se":"' + $Se + '","veri":' + $veriJson + ',"onceki":"' + $onceki + '","hash":"' + $hash + '"}'
        $bayt = (New-Object Text.UTF8Encoding $false).GetBytes($satir + "`n")
        $fs = New-Object IO.FileStream($yol, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        try { $fs.Write($bayt, 0, $bayt.Length) } finally { $fs.Dispose() }
        return [pscustomobject]@{ seq = $seq; hash = $hash; onceki = $onceki; olay = $Olay; se = $Se }
    } finally { if ($kilit) { $mutex.ReleaseMutex() }; $mutex.Dispose() }
}
function Read-ZincirKayitlari([string]$Yol) {
    $liste = New-Object System.Collections.Generic.List[object]
    foreach ($s in [IO.File]::ReadAllLines($Yol)) {
        if (-not $s.Trim()) { continue }
        $m = [regex]::Match($s, '"veri":(.*),"onceki":"([0-9a-f]{64})","hash":"([0-9a-f]{64})"\}\s*$')
        $o = $null
        try { $o = $s | ConvertFrom-Json } catch { }
        $liste.Add(@{ Satir = $s; Nesne = $o; VeriJson = $(if ($m.Success) { $m.Groups[1].Value } else { $null }) })
    }
    return $liste
}
function Test-BeyinZincir {
    param([Parameter(Mandatory)][string]$Vault, [Parameter(Mandatory)][string]$Tur)
    $yol = Get-ZincirYol $Vault $Tur
    if (-not (Test-Path -LiteralPath $yol)) { return @{ Durum = 'YOK'; Sayi = 0; IlkBozuk = 0 } }
    try { $kayit = Read-ZincirKayitlari $yol } catch { return @{ Durum = 'OLCULEMEDI'; Sayi = 0; IlkBozuk = 0 } }
    $onceki = $script:ZincirSifir; $i = 0
    foreach ($k in $kayit) {
        $i++
        $o = $k.Nesne
        if ($null -eq $o -or $null -eq $k.VeriJson -or [int]$o.seq -ne $i -or [string]$o.onceki -ne $onceki) { return @{ Durum = 'BOZUK'; Sayi = $kayit.Count; IlkBozuk = $i } }
        $beklenen = Get-ZincirHash $onceki $i ([string]$o.ts) ([string]$o.tur) ([string]$o.olay) ([string]$o.se) $k.VeriJson
        if ($beklenen -ne [string]$o.hash) { return @{ Durum = 'BOZUK'; Sayi = $kayit.Count; IlkBozuk = $i } }
        $onceki = [string]$o.hash
    }
    return @{ Durum = 'TAMAM'; Sayi = $kayit.Count; IlkBozuk = 0 }
}
function Invoke-BeyinZincirYenidenOynat {
    param([Parameter(Mandatory)][string]$Vault, [Parameter(Mandatory)][string]$Tur, [Parameter(Mandatory)][scriptblock]$Isle)
    $t = Test-BeyinZincir -Vault $Vault -Tur $Tur
    if ($t.Durum -ne 'TAMAM' -and $t.Durum -ne 'YOK') { return @{ Durum = $t.Durum; Oynatilan = @(); Reddedilen = @(); Atlanan = @() } }
    if ($t.Durum -eq 'YOK') { return @{ Durum = 'YOK'; Oynatilan = @(); Reddedilen = @(); Atlanan = @() } }
    $kayit = @(Read-ZincirKayitlari (Get-ZincirYol $Vault $Tur) | ForEach-Object { $_.Nesne })
    $tamam = @{}
    foreach ($k in $kayit) { if ([string]$k.olay -eq 'tamamlandi' -and $k.veri.ref) { $tamam[[int]$k.veri.ref] = $true } }
    $oyn = @(); $red = @(); $atl = @()
    foreach ($k in $kayit) {
        $n = [int]([string]$k.se).Substring(2)
        if ([string]$k.olay -eq 'tamamlandi') { continue }
        if ($n -ge 3) { $red += $k.seq; continue }
        if ($tamam.ContainsKey([int]$k.seq)) { $atl += $k.seq; continue }
        & $Isle $k
        $oyn += $k.seq
    }
    return @{ Durum = 'TAMAM'; Oynatilan = $oyn; Reddedilen = $red; Atlanan = $atl }
}
