$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path (Split-Path -Parent $here) 'hooks\lib.ps1')

# compile.ps1 ve al.ps1 dogrudan yuklenemez (kosuyu baslatirlar): yalniz
# fonksiyon tanimlari alinir.
foreach ($betik in @('compile.ps1', 'al.ps1')) {
    $jeton = $null; $hata = $null
    $agac = [Management.Automation.Language.Parser]::ParseFile((Join-Path $here $betik), [ref]$jeton, [ref]$hata)
    foreach ($f in $agac.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
        if ($f.Name -cmatch 'Compile(Norm|ZatenVar|Aralik|Link|FileBlok|Kavram|Token|Yakin|Cikti)|^Repair-AlLinkler$') {
            . ([scriptblock]::Create($f.Extent.Text))
        }
    }
}
if (-not $script:BeyinRxZamanAsimi) { $script:BeyinRxZamanAsimi = [TimeSpan]::FromSeconds(5) }

Describe 'ConvertTo-BeyinKavramAdi' {
    It 'Turkce harfi sadelestirir, gecerli ada dokunmaz' {
        ConvertTo-BeyinKavramAdi 'hata-turu-baştan-tanımlanır.md' | Should BeExactly 'hata-turu-bastan-tanimlanir.md'
        ConvertTo-BeyinKavramAdi 'ÇĞİÖŞÜ çğıöşü é.md' | Should BeExactly 'CGIOSU-cgiosu-e.md'
        ConvertTo-BeyinKavramAdi 'Npm_cmd-1.2.md' | Should BeExactly 'Npm_cmd-1.2.md'
    }
    It 'yol ayraci ve yasak karakteri gecerli hale getirmez' {
        foreach ($kotu in @('..\x.md', 'a/b.md', 'c:x.md', 'a*.md', 'a?.md')) {
            (ConvertTo-BeyinKavramAdi $kotu) -cmatch '^[a-zA-Z0-9._-]{1,80}\.md$' | Should Be $false
        }
    }
}

Describe 'Turkce harfli not adi derlemede kaybolmaz' {
    $vault = Join-Path $TestDrive 'kavram'
    $yol = Get-BeyinPaths -Vault $vault
    $dizin = Join-Path $yol.Compiled 'concepts'
    New-Item -ItemType Directory -Force -Path $dizin | Out-Null
    $cikti = @'
<<<FILE: tarama-bitişi-baştan-yazılır.md>>>
BASLIK: Tarama bitişi baştan yazılır
OZET: Bitiş ölçütü işe başlamadan yazılır.
---
Tarama turu başlamadan önce bitiş ölçütü yazılır, yoksa tur hiç bitmez ve her gün yeni bulgu aranır.
<<<END>>>
<<<FILE: kuyruk-sirasi.md>>>
BASLIK: Kuyruk sırası
OZET: Kuyruk tarihe göre işlenir.
---
Kuyruktaki kayıtlar eskiden yeniye işlenir. Bkz. [[tarama-bitişi-baştan-yazılır]] ve [[olmayan-şey]].
<<<END>>>
<<<FILE: ../kaçak:ad.md>>>
BASLIK: Kaçak
OZET: yok
---
Bu blok yazılmamalı, adı geçersiz.
<<<END>>>
'@
    $r = Invoke-CompileCiktiUygula -Out $cikti -Paths $yol -Vault $vault -ConceptDir $dizin -DaylogNames @('2026-01-02.md') -Today '2026-01-02'

    It 'not sade adla yazilir, basligi Turkce kalir' {
        $dosya = Join-Path $dizin 'tarama-bitisi-bastan-yazilir.md'
        Test-Path -LiteralPath $dosya | Should Be $true
        [IO.File]::ReadAllText($dosya).Contains('Tarama bitişi baştan yazılır') | Should Be $true
        @($r.Written).Count | Should Be 2
    }
    It 'ayni cevaptaki baglanti sade ada gider, olmayan nota link kalmaz' {
        $metin = [IO.File]::ReadAllText((Join-Path $dizin 'kuyruk-sirasi.md'))
        $metin.Contains('[[tarama-bitisi-bastan-yazilir|tarama-bitişi-baştan-yazılır]]') | Should Be $true
        $metin.Contains('[[olmayan') | Should Be $false
    }
    It 'gecersiz ad hala reddedilir' {
        @($r.Rejected).Count | Should Be 1
        @(Get-ChildItem -LiteralPath $dizin -File).Count | Should Be 2
    }
    It 'Turkce harfli GUNCELLE blogu mevcut notu bulur' {
        $g = "<<<GUNCELLE: tarama-bitişi-baştan-yazılır.md>>>`nÖlçüt sayıyla yazılınca denetçi turu kendisi kapatabiliyor; sözle yazılan ölçüt her turda yeniden tartışılıyor ve süre uzuyor.`n<<<END>>>"
        $u = Invoke-CompileCiktiUygula -Out $g -Paths $yol -Vault $vault -ConceptDir $dizin -ExistingNames @('tarama-bitisi-bastan-yazilir.md') -DaylogNames @('2026-01-03.md') -Today '2026-01-03'
        @($u.Updated).Count | Should Be 1
    }
    It 'al.ps1 baglanti onarimi ayni kurali uygular' {
        Repair-AlLinkler -Text 'x [[baştan]] y' -MevcutAd @('bastan.md') | Should BeExactly 'x [[bastan|baştan]] y'
    }
}
