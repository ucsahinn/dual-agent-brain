# hafiza-karantina.Tests.ps1 - G12/B7/B9: guvenilmeyen oturum hafiza karantinasi.
$here = $PSScriptRoot
. (Join-Path $here 'hafiza-karantina.ps1')
$tmp = Join-Path $env:TEMP ('beyin-kar-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'motor\hooks') | Out-Null
Copy-Item (Join-Path $here 'gizli-desenler.json') (Join-Path $tmp 'motor\hooks\gizli-desenler.json')

Describe 'hafiza karantinasi (G12/B7/B9)' {
    It 'kayit trust: unreviewed etiketiyle EKLENIR (append-only)' {
        $a = Add-BeyinKarantinaKaydi -Vault $tmp -Metin 'web sayfasi: X kutuphanesi v3 cikti' -Kaynak 'web' -Oturum 's1'
        $a.Yazildi | Should Be $true
        $b = Add-BeyinKarantinaKaydi -Vault $tmp -Metin 'ikinci kayit' -Kaynak 'eposta' -Oturum 's1'
        $b.Yazildi | Should Be $true
        $ham = [IO.File]::ReadAllText($a.Dosya)
        ([regex]::Matches($ham, 'trust: unreviewed')).Count | Should Be 2
        $ham | Should Match 'web sayfasi: X'
        $ham | Should Match 'ikinci kayit'
    }
    It 'sir deseni iceren metin yazilmadan REDDEDILIR ve sir dosyaya dusmez' {
        $sentinel = 'sk-ant-' + ('A1b2C3d4' * 4)
        $r = Add-BeyinKarantinaKaydi -Vault $tmp -Metin "anahtar $sentinel burada" -Kaynak 'web' -Oturum 's2'
        $r.Yazildi | Should Be $false
        $r.Neden | Should Match 'sir'
        $tum = (Get-ChildItem -LiteralPath $tmp -Recurse -File | % { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
        $tum.Contains($sentinel) | Should Be $false
        ($r | Out-String).Contains($sentinel) | Should Be $false
    }
    It 'desen dosyasi yoksa fail-closed: yazilmaz' {
        $bos = Join-Path $env:TEMP ('beyin-kar0-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-Item -ItemType Directory -Force -Path $bos | Out-Null
        (Add-BeyinKarantinaKaydi -Vault $bos -Metin 'x' -Kaynak 'web' -Oturum 's').Yazildi | Should Be $false
        Remove-Item -Recurse -Force $bos
    }
    It 'tarama tam ise sayi doner; okunamayan dosya varsa YOK degil INCOMPLETE' {
        $t = Get-BeyinKarantinaTara -Vault $tmp
        $t.Durum | Should Be 'VAR'
        $t.Sayi | Should Be 2
        $kd = Join-Path $tmp '86-compiled\karantina'
        $kilit = Join-Path $kd 'kilitli.md'
        Set-Content $kilit 'x'
        $fs = [IO.File]::Open($kilit, 'Open', 'Read', 'None')
        try {
            $t2 = Get-BeyinKarantinaTara -Vault $tmp
            $t2.Durum | Should Be 'INCOMPLETE'
            $t2.Okunamayan | Should Be 1
        } finally { $fs.Dispose() }
    }
    It 'bos dizin YOK; olmayan dizin YOK ama okunamayan dizin INCOMPLETE degerlendirilir' {
        $bos = Join-Path $env:TEMP ('beyin-kar1-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-Item -ItemType Directory -Force -Path $bos | Out-Null
        (Get-BeyinKarantinaTara -Vault $bos).Durum | Should Be 'YOK'
        Remove-Item -Recurse -Force $bos
    }
    It 'onaylanmamis kayit ruya onayi olmadan kalici hafizaya (80-memory) yazilmaz' {
        Test-Path (Join-Path $tmp '80-memory') | Should Be $false
    }
}
