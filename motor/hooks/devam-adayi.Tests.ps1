# devam-adayi.Tests.ps1 - B4: bos/yer tutucu/tek gorevli devam adaylari elenir; 7 gunden eski uyari alir.
. (Join-Path $PSScriptRoot 'lib.ps1')
Describe 'Get-BeyinDevamAdayi (B4)' {
    It 'bos, yer tutucu ve cok kisa yarim kalan metinleri gecersiz sayar' {
        foreach ($m in @('', '-', 'yok', 'Yok.', 'n/a', 'TBD', 'todo', '...', '(bos)', 'test', 'devam', 'none')) {
            (Get-BeyinDevamAdayi -YarimKalan $m -Anahtar '2026-12-14 10:00' -Simdi ([datetime]'2026-12-15')).Gecerli | Should Be $false
        }
    }
    It 'gercek yarim kalan gecerli; uyari yok' {
        $r = Get-BeyinDevamAdayi -YarimKalan 'BB4 skill-aday testlerini yaz, sonra kanca baglantisi' -Anahtar '2026-12-14 10:00' -Simdi ([datetime]'2026-12-15')
        $r.Gecerli | Should Be $true
        $r.Uyari | Should Be ''
    }
    It '7 gunden eski aday gecerli kalir ama uyari tasir' {
        $r = Get-BeyinDevamAdayi -YarimKalan 'BB4 skill-aday testlerini yaz' -Anahtar '2026-12-01 09:00' -Simdi ([datetime]'2026-12-15')
        $r.Gecerli | Should Be $true
        $r.Uyari | Should Match '14 gun'
    }
    It 'tam 7 gun uyari vermez, 8 gun verir' {
        (Get-BeyinDevamAdayi -YarimKalan 'uzun bir gercek gorev metni' -Anahtar '2026-12-08 00:00' -Simdi ([datetime]'2026-12-15 00:00')).Uyari | Should Be ''
        (Get-BeyinDevamAdayi -YarimKalan 'uzun bir gercek gorev metni' -Anahtar '2026-12-07 00:00' -Simdi ([datetime]'2026-12-15 00:00')).Uyari | Should Match '8 gun'
    }
}
