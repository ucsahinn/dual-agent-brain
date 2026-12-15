# dis-yazma.Tests.ps1 - R23 (Beyin): dis yan etkiden ONCE makbuz (outbox); belirsiz hatadan sonra kor yeniden deneme yok.
. (Join-Path $PSScriptRoot 'zincir-gunluk.ps1')
. (Join-Path $PSScriptRoot 'dis-yazma.ps1')
function Yeni-V { $d = Join-Path $env:TEMP ('dy-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); New-Item -ItemType Directory -Force (Join-Path $d 'motor\hooks') | Out-Null; Copy-Item (Join-Path $PSScriptRoot 'gizli-desenler.json') (Join-Path $d 'motor\hooks\gizli-desenler.json'); return $d }

Describe 'Invoke-BeyinDisYazma (R23)' {
    It 'makbuz yan etkiden ONCE yazilir; basarida tamamlandi kaydi ve zincir tam' {
        $v = Yeni-V
        $script:sayac = 0; $script:vp = $v
        $r = Invoke-BeyinDisYazma -Vault $v -Ad 'issue-ac' -Anahtar 'k-0001' -Isle {
            # yan etki aninda makbuz zaten diskte olmali
            $f = Join-Path $script:vp 'motor\scripts\.state\zincir\dis.jsonl'
            $script:onceVardi = (Test-Path $f) -and ([IO.File]::ReadAllText($f) -match '"olay":"baslandi"')
            $script:sayac++
        }
        $r.Kod | Should Be 'TAMAM'
        $script:onceVardi | Should Be $true
        (Test-BeyinZincir -Vault $v -Tur 'dis').Durum | Should Be 'TAMAM'
    }
    It 'tamamlanmis anahtar tekrar calistirilmaz (idempotent)' {
        $v = Yeni-V; $script:n = 0
        $null = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0002' -Isle { $script:n++ }
        $r2 = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0002' -Isle { $script:n++ }
        $r2.Kod | Should Be 'ZATEN_TAMAM'
        $script:n | Should Be 1
    }
    It 'belirsiz hata (zaman asimi gibi): kor yeniden deneme YOK; uzlastirma yoksa UZLASTIR_GEREKLI' {
        $v = Yeni-V; $script:m = 0
        $r1 = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0003' -Isle { $script:m++; throw 'baglanti zaman asimi' }
        $r1.Kod | Should Be 'BELIRSIZ'
        $r2 = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0003' -Isle { $script:m++ }
        $r2.Kod | Should Be 'UZLASTIR_GEREKLI'
        $script:m | Should Be 1
    }
    It 'uzlastirma yan etkinin oldugunu soylerse tamamlandi sayilir, olmadigini soylerse yeniden denenir' {
        $v = Yeni-V; $script:k = 0
        $null = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0004' -Isle { throw 'belirsiz' }
        $a = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0004' -Isle { $script:k++ } -Uzlastir { $true }
        $a.Kod | Should Be 'ZATEN_TAMAM'; $script:k | Should Be 0
        $v2 = Yeni-V
        $null = Invoke-BeyinDisYazma -Vault $v2 -Ad 'x' -Anahtar 'k-0005' -Isle { throw 'belirsiz' }
        $b = Invoke-BeyinDisYazma -Vault $v2 -Ad 'x' -Anahtar 'k-0005' -Isle { $script:k++ } -Uzlastir { $false }
        $b.Kod | Should Be 'TAMAM'; $script:k | Should Be 1
    }
    It 'kesin hata (gonderilmedi) yeniden denemeye izin verir' {
        $v = Yeni-V; $script:z = 0
        $r1 = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0006' -Isle { $script:z++; $e = New-Object Exception 'dogrulama reddi'; $e.Data['kesin'] = $true; throw $e }
        $r1.Kod | Should Be 'BASARISIZ'
        $r2 = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0006' -Isle { $script:z++ }
        $r2.Kod | Should Be 'TAMAM'
        $script:z | Should Be 2
    }
    It 'makbuz yazilamazsa yan etki CALISMAZ (fail-closed)' {
        $v = Yeni-V; Remove-Item (Join-Path $v 'motor\hooks\gizli-desenler.json')   # veri maskelenemez -> veri bos ama yazim denenir
        $script:q = 0
        # zincir klasoru yerine dosya koy: yazim imkansiz
        New-Item -ItemType Directory -Force (Join-Path $v 'motor\scripts\.state') | Out-Null
        Set-Content (Join-Path $v 'motor\scripts\.state\zincir') 'dosya'
        $r = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0007' -Isle { $script:q++ }
        $r.Kod | Should Be 'MAKBUZ_YAZILAMADI'
        $script:q | Should Be 0
    }
    It 'sir sentinel hata mesajindan zincire/donuse sizmaz' {
        $v = Yeni-V
        $sent = 'ghp_' + ('A1b2C3d4E5' * 4).Substring(0, 36)
        $r = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'k-0008' -Isle { throw "401 token $sent" }
        ($r | Out-String).Contains($sent) | Should Be $false
        ([IO.File]::ReadAllText((Join-Path $v 'motor\scripts\.state\zincir\dis.jsonl'))).Contains($sent) | Should Be $false
    }
}
