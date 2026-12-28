# Yalniz 'Codex kanca guveni' blogunu sahte node ciktisiyla kosar.
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'doktor.ps1'), [ref]$null, [ref]$null)
$blok = [scriptblock]::Create($ast.Find({ param($n) $n -is [Management.Automation.Language.TryStatementAst] -and $n.Body.Extent.Text -match "DoktorOzetDisi\.Add\('Codex kanca guveni'\)" }, $true).Extent.Text.Replace('$PSScriptRoot', '$betikKlasoru'))
$betikKlasoru = $PSScriptRoot

Describe 'Doktor: Codex kanca guveni' {
    function Add-Row { param($Kontrol, $Ok, $Detay, $Duzeltme, $Durum) [pscustomobject]@{ Ok = $Ok; Detay = $Detay; Durum = $Durum } }
    function Butce-Var { $true }
    function codex { }
    $Ozet = $false
    foreach ($d in @(
            @{ Ad = 'bizim kanca onay bekliyorsa SORUN'; Json = '{"ok":true,"bizim":["sessionEnd (modified)"],"diger":[],"toplam":6}'; Ok = $false; Durum = ''; Metin = 'CALISMIYOR: sessionEnd' }
            @{ Ad = 'yabanci kanca UYARI'; Json = '{"ok":true,"bizim":[],"diger":["x@y stop (modified)"],"toplam":9}'; Ok = $true; Durum = 'UYARI'; Metin = 'x@y stop' }
            @{ Ad = 'hepsi guvenli OK'; Json = '{"ok":true,"bizim":[],"diger":[],"toplam":9}'; Ok = $true; Durum = ''; Metin = '^9 kanca guvenli' }
            @{ Ad = 'olculemeyen yesil sayilmaz'; Json = '{"ok":false,"neden":"yanit vermedi"}'; Ok = $true; Durum = 'OLCULEMEDI'; Metin = 'yanit vermedi' }
            @{ Ad = 'bos cikti yesil sayilmaz'; Json = ''; Ok = $true; Durum = 'OLCULEMEDI'; Metin = 'okunamadi' })) {
        It $d.Ad {
            function node { $d.Json }
            $r = & $blok
            $r.Ok | Should Be $d.Ok
            [string]$r.Durum | Should Be $d.Durum
            $r.Detay | Should Match $d.Metin
        }
    }
}
