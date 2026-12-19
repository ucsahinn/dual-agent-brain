# Motor logu basarisizlik kurali: karantina ozeti yalniz reddedilen > 0 iken hata sayilir (2026-12-17 sahte alarm).
. (Join-Path $PSScriptRoot '..\hooks\lib.ps1')
$kaynaklar = @(
    @{ Ad = 'doktor'; Yol = (Join-Path $PSScriptRoot 'doktor.ps1'); Rx = "-Pattern '([^']*butce-dolu\|butce doldu[^']+)'" },
    @{ Ad = 'session-start'; Yol = (Join-Path $PSScriptRoot '..\hooks\session-start.ps1'); Rx = "-Pattern '([^']*KOTA/LIMIT\|KIMLIK[^']+)'" }
)
Describe 'motor logu karantina ozeti' {
    foreach ($k in $kaynaklar) {
        $m = [regex]::Match([IO.File]::ReadAllText($k.Yol), $k.Rx)
        $d = $m.Groups[1].Value
        It "$($k.Ad): istisna deseni bulunur" { $m.Success | Should Be $true }
        It "$($k.Ad): sifir red hata sayilmaz" {
            Test-BeyinMatch -Text 'compile: 2026-12-16 guvensiz blok karantinada=36 reddedilen(sir/yazilamadi)=0' -Pattern $d | Should Be $true
        }
        foreach ($n in 1, 10) {
            It "$($k.Ad): $n red hata sayilir" {
                Test-BeyinMatch -Text "compile: 2026-12-16 guvensiz blok karantinada=3 reddedilen(sir/yazilamadi)=$n" -Pattern $d | Should Be $false
            }
        }
    }
}

Describe 'hesap ve kota yanlis alarmlari (2026-12-18)' {
    It 'abonelik/odeme mesaji KIMLIK sinifinda' {
        Get-BeyinFailDetail -Result @{ Err = ''; Out = "Claude Code can't use your Claude subscription because payment is past due" } | Should Match '\[KIMLIK\]'
    }
    It 'siradan hata KIMLIK sayilmaz' {
        Get-BeyinFailDetail -Result @{ Err = 'boom'; Out = '' } | Should Not Match 'KIMLIK'
    }
    $zk = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'zamanli-kos.ps1'))
    It 'zamanlayici kosu icindeki limiti LIMIT_ERTELE yazar' {
        $zk | Should Match "elseif \(\`$limitKosuda\) \{ 'LIMIT_ERTELE' \}"
        $zk | Should Match '\[KOTA/LIMIT\] ertelendi'
    }
    It 'doktor sonradan basarili derlemeyi telafi sayar' {
        [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'doktor.ps1')) | Should Match "\`$zgDerleOk -gt \`$zgMkZaman"
    }
}
