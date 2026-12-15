# kurulum-listesi.Tests.ps1 - lib.ps1/pre-tool-use.ps1'in yukledigi her dosya paketin zorunlu listesinde (guncelle $zorunlu) olmali,
# aksi halde eksik paket 'beyin guncelle' dogrulamasinda yakalanmaz. kur.ps1 motor klasorlerini topluca kopyalar (dosya basina liste yok).
$kok = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$guncelle = [IO.File]::ReadAllText((Join-Path $kok 'motor\scripts\guncelle.ps1'))
$kur = [IO.File]::ReadAllText((Join-Path $kok 'kurulum\kur.ps1'))
function Yuklenenler {
    $s = New-Object System.Collections.Generic.List[string]
    foreach ($f in 'motor\hooks\lib.ps1', 'motor\hooks\lib-hizli.ps1', 'motor\hooks\pre-tool-use.ps1', 'motor\hooks\session-start.ps1') {
        $t = [IO.File]::ReadAllText((Join-Path $kok $f))
        foreach ($m in [regex]::Matches($t, "Join-Path \`$PSScriptRoot '([A-Za-z0-9_.-]+\.ps1)'")) { if (-not $s.Contains($m.Groups[1].Value)) { $s.Add($m.Groups[1].Value) } }
    }
    return , $s.ToArray()
}
Describe 'paket zorunlu listesi' {
    $liste = Yuklenenler
    It 'yuklenen dosyalar bulunur (regex calisiyor)' { $liste.Count | Should BeGreaterThan 4 }
    It 'yuklenen her kutuphane hem depoda var hem guncelle onerilen/zorunlu listesinde' {
        foreach ($d in $liste) {
            Test-Path (Join-Path $kok "motor\hooks\$d") | Should Be $true
            ($guncelle -match [regex]::Escape("motor\hooks\$d")) | Should Be $true
        }
    }
    It 'yeni motor betikleri zorunlu listede' {
        foreach ($d in 'motor\hooks\tehlike-siniflandirici.ps1', 'motor\hooks\zincir-gunluk.ps1', 'motor\hooks\hafiza-karantina.ps1', 'motor\hooks\guvenli-calistir.ps1', 'motor\hooks\dis-yazma.ps1', 'motor\hooks\gozlem-kisitli.ps1') {
            ($guncelle -match [regex]::Escape($d)) | Should Be $true
        }
    }
    It 'kur.ps1 motor\hooks ve motor\scripts klasorlerini topluca kopyalar' {
        $kur | Should Match "'motor\\hooks', 'motor\\scripts'"
    }
}
