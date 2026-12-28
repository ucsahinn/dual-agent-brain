# yazma-guvenligi.Tests.ps1 - sema-goc ve yol-temizle: kilit, kati UTF-8, derleyici slotu (2026-12-28).
. (Join-Path $PSScriptRoot '..\hooks\lib.ps1')

function New-YazmaKasa([string]$Ad) {
    $v = Join-Path $TestDrive $Ad
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts') | Out-Null
    foreach ($f in @('lib.ps1', 'lib-hizli.ps1', 'gizli-desenler.json', 'zincir-gunluk.ps1')) { Copy-Item (Join-Path $PSScriptRoot "..\hooks\$f") (Join-Path $v "motor\hooks\$f") }
    foreach ($f in @('sema-goc.ps1', 'yol-temizle.ps1')) { Copy-Item (Join-Path $PSScriptRoot $f) (Join-Path $v "motor\scripts\$f") }
    $tp = Get-BeyinPaths -Vault $v
    New-Item -ItemType Directory -Force -Path $tp.Daylogs, (Join-Path $tp.Compiled 'concepts'), $tp.ScrState | Out-Null
    return $v
}
function Invoke-Yazma([string]$Vault, [string]$Betik, [string[]]$Ek = @()) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Vault "motor\scripts\$Betik") -Vault $Vault -Uygula @Ek | Out-String
}
# Kullanici klasoru yolu calisma aninda kurulur (dosyada yol bicimli sabit durmaz).
$kisiYolu = 'C:' + '\Users\' + 'ornek' + '\proje'

Describe 'yol-temizle yazma guvenligi' {
    It 'gecersiz UTF-8 iceren dosyayi yazmaz, atlandigini soyler' {
        $v = New-YazmaKasa 'utf'; $tp = Get-BeyinPaths -Vault $v
        $f = Join-Path $tp.Daylogs '2026-01-01.md'
        $bayt = [byte[]]([Text.Encoding]::ASCII.GetBytes("yol $kisiYolu`n") + [byte]0xFE + [byte]0x0A)
        [IO.File]::WriteAllBytes($f, $bayt)
        $o = Invoke-Yazma $v 'yol-temizle.ps1'
        ([IO.File]::ReadAllBytes($f) -join ',') | Should Be ($bayt -join ',')
        $o | Should Match 'OKUNAMADI'
    }
    It 'derleyici slotu doluyken kavram notunu yazmaz, gunlugu yazar' {
        $v = New-YazmaKasa 'slot'; $tp = Get-BeyinPaths -Vault $v
        $not = Join-Path $tp.Compiled 'concepts\a.md'; $gun = Join-Path $tp.Daylogs '2026-01-01.md'
        [IO.File]::WriteAllText($not, "yol $kisiYolu`n"); [IO.File]::WriteAllText($gun, "yol $kisiYolu`n")
        $slot = Enter-BeyinSlot -Paths $tp -MaxSlots 1 -Prefix 'compile-slot'
        try { $o = Invoke-Yazma $v 'yol-temizle.ps1' @('-SlotBekleme', '1') } finally { Exit-BeyinSlot -Handle $slot }
        [IO.File]::ReadAllText($not) | Should Be "yol $kisiYolu`n"
        [IO.File]::ReadAllText($gun) | Should Be "yol ~\proje`n"
        $o | Should Match 'slotu dolu'
    }
}

Describe 'sema-goc yazma guvenligi' {
    It 'daylog.lock tutulurken yazmaz; arada eklenen blok korunur' {
        $v = New-YazmaKasa 'kilit'; $tp = Get-BeyinPaths -Vault $v
        $f = Join-Path $tp.Daylogs '2026-01-01.md'
        $ilk = "---`ntitle: `"gun`"`n---`nilk blok`n"
        [IO.File]::WriteAllText($f, $ilk)
        $kilit = New-Object IO.FileStream((Join-Path $tp.ScrState 'daylog.lock'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        try {
            $betik = Join-Path $v 'motor\scripts\sema-goc.ps1'
            $pr = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$betik`" -Vault `"$v`" -Uygula" -PassThru -WindowStyle Hidden
            Start-Sleep -Seconds 12
            $arada = [IO.File]::ReadAllText($f)
            [IO.File]::AppendAllText($f, "arada eklenen blok`n")
        } finally { $kilit.Dispose() }
        $pr.WaitForExit(60000) | Should Be $true
        $arada | Should Be $ilk
        $son = [IO.File]::ReadAllText($f)
        $son | Should Match 'arada eklenen blok'
        $son | Should Match 'brain_schema'
    }
}
