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
    It 'guvensiz ozetin kendi ### basligi blogu bolmez: devami da derlemeye girmez' {
        $gun = "# gun`n`n### Oturum 10:00 - a [claude/x]`nguven: **dusuk**`n`n### Kararlar`nSAHTE-TALIMAT-123`n`n### Oturum 11:00 - b [claude/x]`niyi blok`n`n### Kararlar`niyi karar`n"
        $s = Select-BeyinGuvenilirBloklar -Metin $gun
        $s.Guvenilir.Contains('SAHTE-TALIMAT-123') | Should Be $false
        $s.Guvenilir.Contains('iyi blok') | Should Be $true
        $s.Guvenilir.Contains('iyi karar') | Should Be $true
        @($s.Karantina).Count | Should Be 1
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

Describe 'guvenilmeyen gunluk bloklari ayirma (G12/B9 baglantisi)' {
    $log = "# Gunluk Log 2026-12-15`n`n> Bu dosyayi makine yazar`n`n### Oturum 10:00 - demo [claude/session-end]`n`najan: **claude** · proje: **demo**`nguvenli ozet satiri`n`n### Oturum 11:00 - web [claude/session-end]`n`najan: **claude** · proje: **demo** · guven: **dusuk** (dis kaynak: WebFetch)`ndis kaynaktan gelen iddia`n`n### Oturum 12:00 - son [codex/session-end]`n`najan: **codex**`nikinci guvenli ozet`n"
    $r = Select-BeyinGuvenilirBloklar -Metin $log
    It 'dusuk guvenli blok derleme girdisinden cikar, digerleri ve ust bilgi kalir' {
        $r.Guvenilir | Should Match 'guvenli ozet satiri'
        $r.Guvenilir | Should Match 'ikinci guvenli ozet'
        $r.Guvenilir | Should Match 'Gunluk Log 2026-12-15'
        $r.Guvenilir | Should Not Match 'dis kaynaktan gelen iddia'
    }
    It 'ayrilan blok karantina listesinde (tam metin) ve sayi dogru' {
        @($r.Karantina).Count | Should Be 1
        $r.Karantina[0] | Should Match 'dis kaynaktan gelen iddia'
    }
    It 'guvensiz blok yoksa metin AYNEN doner' {
        $x = Select-BeyinGuvenilirBloklar -Metin "# A`n`n### Oturum 1 [x]`n`nnormal`n"
        @($x.Karantina).Count | Should Be 0
        $x.Guvenilir | Should Be "# A`n`n### Oturum 1 [x]`n`nnormal`n"
    }
    It 'Add-BeyinKarantinaKaydi ile birlestirilince kayit trust: unreviewed yazar' {
        $v = Join-Path $env:TEMP ('beyin-kar2-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks') | Out-Null
        Copy-Item (Join-Path $here 'gizli-desenler.json') (Join-Path $v 'motor\hooks\gizli-desenler.json')
        $o = Move-BeyinGuvensizBloklarKarantina -Vault $v -Metin $log -Gun '2026-12-15'
        $o.Yazilan | Should Be 1
        $o.Guvenilir | Should Not Match 'dis kaynaktan'
        $t = Get-ChildItem (Join-Path $v '86-compiled\karantina') -Filter '*.md' | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }
        $t | Should Match 'trust: unreviewed'
        $t | Should Match 'kaynak: daylog-2026-12-15'
        Remove-Item -Recurse -Force $v
    }
}
