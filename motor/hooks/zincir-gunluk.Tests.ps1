# zincir-gunluk.Tests.ps1 - B8: hash zincirli gunluk (pano/aktar/takim) + yan etki siniflari SE0-SE4.
. (Join-Path $PSScriptRoot 'zincir-gunluk.ps1')
function Yeni-Vault([string]$On) {
    $d = Join-Path $env:TEMP ($On + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force (Join-Path $d 'motor\hooks') | Out-Null
    Copy-Item (Join-Path $PSScriptRoot 'gizli-desenler.json') (Join-Path $d 'motor\hooks\gizli-desenler.json')
    return $d
}
$v = Yeni-Vault 'zg-'

Describe 'hash zinciri (B8)' {
    It 'kayitlar oncekinin hash ini tasir; butun zincir dogrulanir' {
        $a = Add-BeyinZincirKaydi -Vault $v -Tur 'aktar' -Olay 'olustu' -Se 'SE2' -Veri @{ id = 'A1' }
        $b = Add-BeyinZincirKaydi -Vault $v -Tur 'aktar' -Olay 'kapandi' -Se 'SE2' -Veri @{ id = 'A1' }
        $b.onceki | Should Be $a.hash
        $a.onceki | Should Be ('0' * 64)
        $t = Test-BeyinZincir -Vault $v -Tur 'aktar'
        $t.Durum | Should Be 'TAMAM'
        $t.Sayi | Should Be 2
    }
    It 'bir kaydin icerigi degisirse BOZUK ve ilk bozuk sira bildirilir' {
        Add-BeyinZincirKaydi -Vault $v -Tur 'pano' -Olay 'a' -Se 'SE1' -Veri @{ n = 1 } | Out-Null
        Add-BeyinZincirKaydi -Vault $v -Tur 'pano' -Olay 'b' -Se 'SE1' -Veri @{ n = 2 } | Out-Null
        Add-BeyinZincirKaydi -Vault $v -Tur 'pano' -Olay 'c' -Se 'SE1' -Veri @{ n = 3 } | Out-Null
        $f = Join-Path $v 'motor\scripts\.state\zincir\pano.jsonl'
        $ham = [IO.File]::ReadAllText($f).Replace('"olay":"b"', '"olay":"x"')
        [IO.File]::WriteAllText($f, $ham)
        $t = Test-BeyinZincir -Vault $v -Tur 'pano'
        $t.Durum | Should Be 'BOZUK'
        $t.IlkBozuk | Should Be 2
    }
    It 'silinen (ortadan cikarilan) kayit zinciri bozar' {
        foreach ($i in 1..4) { Add-BeyinZincirKaydi -Vault $v -Tur 'takim' -Olay "o$i" -Se 'SE0' -Veri @{ i = $i } | Out-Null }
        $f = Join-Path $v 'motor\scripts\.state\zincir\takim.jsonl'
        $s = [IO.File]::ReadAllLines($f)
        [IO.File]::WriteAllLines($f, @($s[0], $s[2], $s[3]))
        (Test-BeyinZincir -Vault $v -Tur 'takim').Durum | Should Be 'BOZUK'
    }
    It 'zincir yok: YOK (bozuk degil); bos/okunamaz: yalniz gercek bozulma BOZUK' {
        (Test-BeyinZincir -Vault $v -Tur 'yokturu').Durum | Should Be 'YOK'
    }
    It 'gecersiz yan etki sinifi reddedilir' {
        { Add-BeyinZincirKaydi -Vault $v -Tur 'aktar' -Olay 'x' -Se 'SE9' -Veri @{} } | Should Throw
    }
    It 'sir deseni iceren veri alani zincire yazilmaz (redakte edilir)' {
        $sent = 'ghp_' + ('A1b2C3d4E5' * 4).Substring(0, 36)
        Add-BeyinZincirKaydi -Vault $v -Tur 'aktar' -Olay 'sentinel' -Se 'SE0' -Veri @{ metin = "token $sent" } | Out-Null
        $ham = [IO.File]::ReadAllText((Join-Path $v 'motor\scripts\.state\zincir\aktar.jsonl'))
        $ham.Contains($sent) | Should Be $false
        $ham | Should Match 'REDAKTE'
        (Test-BeyinZincir -Vault $v -Tur 'aktar').Durum | Should Be 'TAMAM'
    }
}
Describe 'yeniden oynatma (B8 SE0-SE4)' {
    It 'SE3 ve ustu reddedilir; SE0-SE2 oynatilir; tamamlanmis yan etki tekrar oynatilmaz' {
        $v2 = Yeni-Vault 'zg2-'
        $r1 = Add-BeyinZincirKaydi -Vault $v2 -Tur 'takim' -Olay 'oku' -Se 'SE0' -Veri @{}
        $r2 = Add-BeyinZincirKaydi -Vault $v2 -Tur 'takim' -Olay 'dosya-yaz' -Se 'SE2' -Veri @{}
        $r3 = Add-BeyinZincirKaydi -Vault $v2 -Tur 'takim' -Olay 'dis-yazma' -Se 'SE3' -Veri @{}
        $r4 = Add-BeyinZincirKaydi -Vault $v2 -Tur 'takim' -Olay 'geri-alinamaz' -Se 'SE4' -Veri @{}
        Add-BeyinZincirKaydi -Vault $v2 -Tur 'takim' -Olay 'tamamlandi' -Se 'SE0' -Veri @{ ref = $r2.seq } | Out-Null
        $oynatilan = New-Object System.Collections.Generic.List[string]
        $s = Invoke-BeyinZincirYenidenOynat -Vault $v2 -Tur 'takim' -Isle { param($k) $oynatilan.Add($k.olay) }
        ($oynatilan -contains 'oku') | Should Be $true
        ($oynatilan -contains 'dosya-yaz') | Should Be $false     # tamamlanmis
        ($oynatilan -contains 'dis-yazma') | Should Be $false
        ($oynatilan -contains 'geri-alinamaz') | Should Be $false
        @($s.Reddedilen).Count | Should Be 2
        @($s.Atlanan).Count | Should Be 1
    }
    It 'bozuk zincir oynatilmaz' {
        $v3 = Yeni-Vault 'zg3-'
        Add-BeyinZincirKaydi -Vault $v3 -Tur 'takim' -Olay 'a' -Se 'SE0' -Veri @{} | Out-Null
        Add-BeyinZincirKaydi -Vault $v3 -Tur 'takim' -Olay 'b' -Se 'SE0' -Veri @{} | Out-Null
        $f = Join-Path $v3 'motor\scripts\.state\zincir\takim.jsonl'
        [IO.File]::WriteAllText($f, ([IO.File]::ReadAllText($f).Replace('"olay":"a"', '"olay":"z"')))
        $s = Invoke-BeyinZincirYenidenOynat -Vault $v3 -Tur 'takim' -Isle { param($k) throw 'oynatilmamali' }
        $s.Durum | Should Be 'BOZUK'
    }
}
Describe 'aktar kaydi zincire baglanir (B8)' {
    It 'Set-BeyinHandoff aktar zincirine kimlik/durum yazar, metin yazmaz; zincir dogrulanir' {
        . (Join-Path $PSScriptRoot 'lib.ps1')
        $vk = Yeni-Vault 'zg4-'
        $p = Get-BeyinPaths -Vault $vk
        $kayit = [pscustomobject]@{ id = '20261215T101500-ab12'; status = 'acik'; to = 'codex'; question = 'GIZLI-METIN-SENTINEL' }
        (Set-BeyinHandoff -Paths $p -Kayit $kayit).Ok | Should Be $true
        $ham = [IO.File]::ReadAllText((Join-Path $vk 'motor\scripts\.state\zincir\aktar.jsonl'))
        $ham | Should Match '20261215T101500-ab12'
        $ham.Contains('GIZLI-METIN-SENTINEL') | Should Be $false
        (Test-BeyinZincir -Vault $vk -Tur 'aktar').Durum | Should Be 'TAMAM'
    }
}
