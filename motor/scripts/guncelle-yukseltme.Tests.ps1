# guncelle-yukseltme.Tests.ps1 - guncelle.ps1 yukseltme (eski kurulum -> yeni paket) regresyon testleri
#
# Pester 3.x. HICBIR test gercek kuruluma dokunmaz: her senaryo $env:TEMP altindaki
# tek kullanimlik bir klasorde "eski kurulum" (vault) ve "yeni paket" (-Kaynak)
# kurar. Ag kullanilmaz: guncelle.ps1 -Kaynak <klasor> ile yerel paketten okur.
# Yazim ortasi kesinti Mock ile (surec ici), geri kalani cocuk surecle kosulur.
#
# Ortam: GUNCELLE_TEST_BETIK ile baska bir guncelle.ps1 surumu denenebilir
# (kirmizi-eski kaniti icin).

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:Betik = Join-Path $here 'guncelle.ps1'
if ($env:GUNCELLE_TEST_BETIK) { $script:Betik = $env:GUNCELLE_TEST_BETIK }
$script:HooksGercek = [IO.Path]::GetFullPath((Join-Path $here '..\hooks'))
$script:TestKok = Join-Path $env:TEMP ('guncelle-yuk-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$script:Sayac = 0
New-Item -ItemType Directory -Force -Path $script:TestKok | Out-Null

function Yaz-Dosya {
    param([string]$Yol, [string]$Icerik)
    $d = Split-Path -Parent $Yol
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
    [IO.File]::WriteAllText($Yol, $Icerik, (New-Object System.Text.UTF8Encoding($false)))
}

function New-Klasor {
    param([string]$Ad)
    $script:Sayac++
    $y = Join-Path $script:TestKok ('{0:D3}-{1}' -f $script:Sayac, $Ad)
    New-Item -ItemType Directory -Force -Path $y | Out-Null
    return $y
}

# Sentetik motor surumu. 1.0.0 = eski, digerleri = yeni ('v2' icerigi).
function New-Surum {
    param([string]$Kok, [string]$Surum)
    $ic = if ($Surum -eq '1.0.0') { 'v1' } else { 'v' + $Surum }
    Yaz-Dosya (Join-Path $Kok '.beyin-version') $Surum
    Yaz-Dosya (Join-Path $Kok 'CHANGELOG.md') "# degisiklik $ic`r`n"
    Yaz-Dosya (Join-Path $Kok 'motor\hooks\ornek.ps1') "# ornek $ic`r`n"
    Yaz-Dosya (Join-Path $Kok 'motor\scripts\ayrik.ps1') "# ayrik $ic`r`n"
    Yaz-Dosya (Join-Path $Kok 'motor\scripts\zzz.ps1') "# zzz $ic`r`n"
    Yaz-Dosya (Join-Path $Kok 'motor\scripts\doktor.ps1') "param([string]`$Vault, [switch]`$Ozet, [int]`$SureSiniri)`r`n# $ic`r`nexit 0`r`n"
    Yaz-Dosya (Join-Path $Kok 'kurulum\kur.ps1') "param([string]`$Vault)`r`n# $ic`r`nexit 0`r`n"
    Yaz-Dosya (Join-Path $Kok 'templates\sablon.md') "sablon $ic`r`n"
    if ($Surum -eq '1.0.0') { Yaz-Dosya (Join-Path $Kok 'motor\scripts\kaldirilan.ps1') "# kaldirilan`r`n" }
    else { Yaz-Dosya (Join-Path $Kok 'motor\scripts\yeni.ps1') "# yeni $ic`r`n" }
    foreach ($f in @('lib.ps1', 'lib-hizli.ps1', 'gizli-desenler.json')) {
        $hd = Join-Path $Kok 'motor\hooks'
        New-Item -ItemType Directory -Force -Path $hd | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:HooksGercek $f) -Destination (Join-Path $hd $f) -Force
    }
}

# Eski kurulum: 1.0.0 + kullanici notlari (hedef kumenin DISINDA).
function New-Kurulu {
    param([string]$Ad)
    $v = New-Klasor $Ad
    New-Surum -Kok $v -Surum '1.0.0'
    Yaz-Dosya (Join-Path $v '80-memory\kullanici.md') "benim notum`r`n"
    Yaz-Dosya (Join-Path $v '85-daylogs\2026-01-01.md') "gunluk`r`n"
    return $v
}

function New-Paket {
    param([string]$Ad, [string]$Surum)
    $k = New-Klasor $Ad
    New-Surum -Kok $k -Surum $Surum
    return $k
}

# Agac ozeti: "goreli|sha256" satirlari. Varsayilan yalniz motor\scripts\.state\makbuz
# haric tutar (her kosu makbuz yazar); -DurumHaric TUM .state klasorlerini atlar.
function Get-AgacOzet {
    param([string]$Kok, [switch]$DurumHaric)
    $kokTam = [IO.Path]::GetFullPath($Kok).TrimEnd('\')
    $satir = @()
    foreach ($f in @(Get-ChildItem -LiteralPath $kokTam -Recurse -File -Force)) {
        $rel = $f.FullName.Substring($kokTam.Length).TrimStart('\')
        if ($DurumHaric) { if (($rel -split '\\') -contains '.state') { continue } }
        elseif ($rel -like 'motor\scripts\.state\makbuz\*') { continue }
        $satir += ($rel + '|' + (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash)
    }
    return (($satir | Sort-Object) -join "`n")
}

function Invoke-Guncelle {
    param([string]$Vault, [string]$Kaynak = '', [string[]]$Ek = @())
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script:Betik, '-Vault', $Vault)
    if ($Kaynak) { $a += @('-Kaynak', $Kaynak) }
    $a += '-Json'
    $a += $Ek
    $ham = @(& powershell.exe @a)
    $kod = $LASTEXITCODE
    $metin = (($ham | ForEach-Object { [string]$_ }) -join "`n")
    $j = $null
    try { $j = $metin | ConvertFrom-Json } catch { }
    return @{ Kod = $kod; Metin = $metin; Json = $j }
}

function Get-Metin { param([string]$Yol) return [IO.File]::ReadAllText($Yol) }
function Get-Manifest { param([string]$Vault) return (Join-Path $Vault 'motor\scripts\.state\kurulum-manifest.json') }

Describe 'guncelle yukseltme: eski kurulum -> yeni paket' {

    Context 'normal yukseltme' {
        $v = New-Kurulu 'normal'
        $k = New-Paket 'normal-paket' '2.0.0'
        $r = Invoke-Guncelle -Vault $v -Kaynak $k

        It 'basarili biter ve surumu yeni paketin surumune damgalar' {
            $r.Kod | Should Be 0
            $r.Json.sonuc | Should Be 'GUNCELLE_OK'
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '2.0.0'
        }
        It 'degisen dosyayi yazar, yeniyi ekler, kalkan .ps1 dosyasini siler' {
            (Get-Metin (Join-Path $v 'motor\hooks\ornek.ps1')) | Should Be (Get-Metin (Join-Path $k 'motor\hooks\ornek.ps1'))
            Test-Path -LiteralPath (Join-Path $v 'motor\scripts\yeni.ps1') | Should Be $true
            Test-Path -LiteralPath (Join-Path $v 'motor\scripts\kaldirilan.ps1') | Should Be $false
        }
        It 'hedef kumedeki her dosya pakettekiyle bayt bayt aynidir' {
            foreach ($rel in @('motor\hooks\ornek.ps1', 'motor\scripts\zzz.ps1', 'motor\scripts\doktor.ps1', 'kurulum\kur.ps1', 'CHANGELOG.md', '.beyin-version')) {
                (Get-FileHash -LiteralPath (Join-Path $v $rel)).Hash | Should Be (Get-FileHash -LiteralPath (Join-Path $k $rel)).Hash
            }
        }
        It 'yerel duzenlemeye acik templates\ mevcut korumayi surdurur (atlanir, raporlanir)' {
            (@($r.Json.atlanan) -contains 'templates\sablon.md') | Should Be $true
            (Get-Metin (Join-Path $v 'templates\sablon.md')) | Should Be "sablon v1`r`n"
        }
        It 'kullanici notlarina dokunmaz' {
            (Get-Metin (Join-Path $v '80-memory\kullanici.md')) | Should Be "benim notum`r`n"
            (Get-Metin (Join-Path $v '85-daylogs\2026-01-01.md')) | Should Be "gunluk`r`n"
        }
        It 'kurulum manifesti yazar ve -Json cakismalar dizisi tasir' {
            Test-Path -LiteralPath (Get-Manifest $v) | Should Be $true
            ($r.Json.PSObject.Properties.Name -contains 'cakismalar') | Should Be $true
            @($r.Json.cakismalar).Count | Should Be 0
        }
    }

    Context 'surum damgasi dosyalardan SONRA yazilir (kesinti simulasyonu, surec ici)' {
        $v = New-Kurulu 'kesinti'
        $k = New-Paket 'kesinti-paket' '2.0.0'
        $once = Get-AgacOzet $v -DurumHaric
        $global:GuncelleOlum = $false
        $global:GercekCopy = Get-Command -Name Copy-Item -CommandType Cmdlet

        # motor\scripts\zzz.ps1 yazilirken surec "olur": o an ve SONRAKI her yazim
        # (geri yukleme dahil) basarisiz olur - yani yarim agac oldugu gibi kalir.
        Mock Copy-Item {
            if ($global:GuncelleOlum -or ([string]$Destination -like '*\motor\scripts\zzz.ps1' -and [string]$Destination -notlike '*\.state\*')) {
                $global:GuncelleOlum = $true
                throw 'simule edilen kesinti'
            }
            & $global:GercekCopy -LiteralPath $LiteralPath -Destination $Destination -Force
        }
        $null = & $script:Betik -Vault $v -Kaynak $k -Json
        $kodKesinti = $LASTEXITCODE
        $global:GuncelleOlum = $false
        $sonra = Get-AgacOzet $v -DurumHaric

        It 'kesinti gercekten yarim agac birakti (test anlamli)' {
            $kodKesinti | Should Not Be 0
            $sonra | Should Not Be $once
            (Get-Metin (Join-Path $v 'motor\hooks\ornek.ps1')) | Should Be (Get-Metin (Join-Path $k 'motor\hooks\ornek.ps1'))
        }
        It 'yarim agac YENI surumle damgali DEGIL' {
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '1.0.0'
        }
        It 'sonraki guncelleme GUNCEL demez, tamamlar (kurtarilabilir)' {
            $r = Invoke-Guncelle -Vault $v -Kaynak $k
            $r.Kod | Should Be 0
            $r.Json.sonuc | Should Be 'GUNCELLE_OK'
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '2.0.0'
            (Get-FileHash -LiteralPath (Join-Path $v 'motor\scripts\zzz.ps1')).Hash | Should Be (Get-FileHash -LiteralPath (Join-Path $k 'motor\scripts\zzz.ps1')).Hash
        }
    }

    Context 'kilitli dosya: yazim hatasi eski agaci geri getirir' {
        $v = New-Kurulu 'kilit'
        $k = New-Paket 'kilit-paket' '2.0.0'
        $once = Get-AgacOzet $v -DurumHaric
        # Okumaya izin veren, yazmayi engelleyen kilit: yedek okuyabilir, ustune yazim basarisiz olur.
        $kilit = New-Object System.IO.FileStream((Join-Path $v 'motor\scripts\zzz.ps1'), [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
        $r = $null
        try { $r = Invoke-Guncelle -Vault $v -Kaynak $k } finally { $kilit.Dispose() }
        $sonra = Get-AgacOzet $v -DurumHaric

        It 'sifirdan farkli cikis kodu ve hata sonucu verir' {
            $r.Kod | Should Not Be 0
            $r.Json.sonuc | Should Be 'GUNCELLE_KUR_BASARISIZ'
        }
        It 'agac bayt bayt eski hale doner, surum eski kalir' {
            $sonra | Should Be $once
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '1.0.0'
        }
        It 'kilit kalkinca yeniden deneme basarili olur' {
            $r2 = Invoke-Guncelle -Vault $v -Kaynak $k
            $r2.Kod | Should Be 0
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '2.0.0'
        }
    }

    Context '-KuruCalisma hicbir sey yazmaz' {
        $v = New-Kurulu 'kuru'
        $k = New-Paket 'kuru-paket' '2.0.0'
        $once = Get-AgacOzet $v
        $r = Invoke-Guncelle -Vault $v -Kaynak $k -Ek @('-KuruCalisma')
        $sonra = Get-AgacOzet $v

        It 'ne degisecegini raporlar, cikis 0' {
            $r.Kod | Should Be 0
            $r.Json.sonuc | Should Be 'GUNCELLE_KURU'
            (@($r.Json.degisen) -contains 'motor\hooks\ornek.ps1') | Should Be $true
            (@($r.Json.eklenen) -contains 'motor\scripts\yeni.ps1') | Should Be $true
            (@($r.Json.silinen) -contains 'motor\scripts\kaldirilan.ps1') | Should Be $true
            @($r.Json.cakismalar).Count | Should Be 0
        }
        It 'hedef agacin ozeti (makbuz haric) ayni, yedek klasoru olusmaz' {
            $sonra | Should Be $once
            Test-Path -LiteralPath (Join-Path $v 'motor\scripts\.state\guncelleme-yedek') | Should Be $false
            Test-Path -LiteralPath (Get-Manifest $v) | Should Be $false
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '1.0.0'
        }
    }

    Context '-GeriAl onceki agaci bayt bayt geri yukler' {
        $v = New-Kurulu 'geri'
        $k = New-Paket 'geri-paket' '2.0.0'
        $once = Get-AgacOzet $v -DurumHaric
        $r1 = Invoke-Guncelle -Vault $v -Kaynak $k
        $arada = Get-AgacOzet $v -DurumHaric
        $r2 = Invoke-Guncelle -Vault $v -Ek @('-GeriAl')
        $sonra = Get-AgacOzet $v -DurumHaric

        It 'once guncelleme gercekten agaci degistirdi' {
            $r1.Kod | Should Be 0
            $arada | Should Not Be $once
        }
        It 'geri alma eski agaci birebir yukler, surum 1.0.0' {
            $r2.Kod | Should Be 0
            $r2.Json.sonuc | Should Be 'GUNCELLE_GERI_ALINDI'
            $sonra | Should Be $once
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '1.0.0'
        }
        It 'geri alma sonrasi manifest de eski haline (yok) doner' {
            Test-Path -LiteralPath (Get-Manifest $v) | Should Be $false
        }
    }

    Context 'ayni guncellemeyi tekrar kosmak no-op' {
        $v = New-Kurulu 'tekrar'
        $k = New-Paket 'tekrar-paket' '2.0.0'
        $r1 = Invoke-Guncelle -Vault $v -Kaynak $k
        $once = Get-AgacOzet $v
        $yedekler1 = @(Get-ChildItem -LiteralPath (Join-Path $v 'motor\scripts\.state\guncelleme-yedek') -Directory).Count
        $r2 = Invoke-Guncelle -Vault $v -Kaynak $k
        $sonra = Get-AgacOzet $v
        $yedekler2 = @(Get-ChildItem -LiteralPath (Join-Path $v 'motor\scripts\.state\guncelleme-yedek') -Directory).Count

        It 'ikinci kosu GUNCEL der, cikis 0' {
            $r1.Kod | Should Be 0
            $r2.Kod | Should Be 0
            $r2.Json.sonuc | Should Be 'GUNCELLE_GUNCEL'
            @($r2.Json.cakismalar).Count | Should Be 0
        }
        It 'agac (makbuz haric) ve yedek sayisi degismez' {
            $sonra | Should Be $once
            $yedekler2 | Should Be $yedekler1
        }
    }
}

Describe 'guncelle: kullanicinin duzenledigi yonetilen dosya (cakisma)' {

    Context 'taban cizgisi var, yerel dosya duzenlenmis' {
        $v = New-Kurulu 'cakisma'
        $k2 = New-Paket 'cakisma-p2' '2.0.0'
        $k3 = New-Paket 'cakisma-p3' '3.0.0'
        $ilk = Invoke-Guncelle -Vault $v -Kaynak $k2
        $duzen = "# ayrik - KULLANICI DUZENLEMESI`r`n"
        Yaz-Dosya (Join-Path $v 'motor\scripts\ayrik.ps1') $duzen
        $once = Get-AgacOzet $v
        $r = Invoke-Guncelle -Vault $v -Kaynak $k3
        $sonra = Get-AgacOzet $v

        It 'ilk guncelleme (taban cizgisi yok) eski davranisla basarili' {
            $ilk.Kod | Should Be 0
        }
        It 'sifirdan farkli cikis kodu, GUNCELLE_CAKISMA ve Turkce mesaj verir' {
            $r.Kod | Should Be 3
            $r.Json.sonuc | Should Be 'GUNCELLE_CAKISMA'
            (@($r.Json.cakismalar) -contains 'motor\scripts\ayrik.ps1') | Should Be $true
            $r.Json.not | Should Match 'cakisma'
        }
        It 'insan okur ciktisi cakisan dosyayi ve -Zorla yolunu soyler' {
            # Invoke-Guncelle hep -Json ekler; metin cikti icin dogrudan cagrilir
            $m = (@(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script:Betik -Vault $v -Kaynak $k3) | ForEach-Object { [string]$_ }) -join "`n"
            $m | Should Match 'CAKISMA'
            $m | Should Match 'motor\\scripts\\ayrik\.ps1'
            $m | Should Match '-Zorla'
        }
        It 'HICBIR sey yazilmaz: duzenleme, surum ve diger dosyalar oldugu gibi' {
            $sonra | Should Be $once
            (Get-Metin (Join-Path $v 'motor\scripts\ayrik.ps1')) | Should Be $duzen
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '2.0.0'
            (Get-Metin (Join-Path $v 'motor\hooks\ornek.ps1')) | Should Be (Get-Metin (Join-Path $k2 'motor\hooks\ornek.ps1'))
        }
        It '-KuruCalisma cakismayi listeler, cikis 0, yazmaz' {
            $d = Invoke-Guncelle -Vault $v -Kaynak $k3 -Ek @('-KuruCalisma')
            $d.Kod | Should Be 0
            $d.Json.sonuc | Should Be 'GUNCELLE_KURU'
            (@($d.Json.cakismalar) -contains 'motor\scripts\ayrik.ps1') | Should Be $true
            (Get-AgacOzet $v) | Should Be $once
        }
        It '-Zorla eski davranis: yedekler, ustune yazar, cakismayi raporlar' {
            $z = Invoke-Guncelle -Vault $v -Kaynak $k3 -Ek @('-Zorla')
            $z.Kod | Should Be 0
            $z.Json.sonuc | Should Be 'GUNCELLE_OK'
            (Get-Metin (Join-Path $v 'motor\scripts\ayrik.ps1')) | Should Be (Get-Metin (Join-Path $k3 'motor\scripts\ayrik.ps1'))
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '3.0.0'
            (@($z.Json.cakismalar) -contains 'motor\scripts\ayrik.ps1') | Should Be $true
            $yedek = $z.Json.yedek
            (Get-Metin (Join-Path $yedek 'motor\scripts\ayrik.ps1')) | Should Be $duzen
        }
    }

    Context 'taban cizgisi yok (ilk guncelleme): eski davranis, manifest yazilir' {
        $v = New-Kurulu 'tabansiz'
        $k = New-Paket 'tabansiz-paket' '2.0.0'
        $duzen = "# ornek - KULLANICI DUZENLEMESI`r`n"
        Yaz-Dosya (Join-Path $v 'motor\hooks\ornek.ps1') $duzen
        $r = Invoke-Guncelle -Vault $v -Kaynak $k

        It 'cakisma saymaz, yedekleyip ezer' {
            $r.Kod | Should Be 0
            $r.Json.sonuc | Should Be 'GUNCELLE_OK'
            @($r.Json.cakismalar).Count | Should Be 0
            (Get-Metin (Join-Path $v 'motor\hooks\ornek.ps1')) | Should Be (Get-Metin (Join-Path $k 'motor\hooks\ornek.ps1'))
            (Get-Metin (Join-Path $r.Json.yedek 'motor\hooks\ornek.ps1')) | Should Be $duzen
        }
        It 'sonraki guncellemeler icin manifest yazar' {
            Test-Path -LiteralPath (Get-Manifest $v) | Should Be $true
        }
    }

    Context 'geri alma sonrasi taban cizgisi tutarli (sahte cakisma yok)' {
        $v = New-Kurulu 'geri-taban'
        $k2 = New-Paket 'geri-taban-p2' '2.0.0'
        $k3 = New-Paket 'geri-taban-p3' '3.0.0'
        $a = Invoke-Guncelle -Vault $v -Kaynak $k2
        $b = Invoke-Guncelle -Vault $v -Kaynak $k3
        $g = Invoke-Guncelle -Vault $v -Ek @('-GeriAl')
        $c = Invoke-Guncelle -Vault $v -Kaynak $k3

        It '2.0.0 -> 3.0.0 -> geri al -> 3.0.0 cakismasiz tamamlanir' {
            $a.Kod | Should Be 0
            $b.Kod | Should Be 0
            $g.Kod | Should Be 0
            $c.Kod | Should Be 0
            @($c.Json.cakismalar).Count | Should Be 0
            (Get-Metin (Join-Path $v '.beyin-version')).Trim() | Should Be '3.0.0'
        }
    }

    Context '-Json ciktisi her yolda cakismalar dizisi tasir' {
        $v = New-Kurulu 'json'
        $k = New-Paket 'json-paket' '2.0.0'
        $guncel = $null
        $null = Invoke-Guncelle -Vault $v -Kaynak $k
        $guncel = Invoke-Guncelle -Vault $v -Kaynak $k
        $kuru = Invoke-Guncelle -Vault $v -Kaynak $k -Ek @('-KuruCalisma', '-Zorla')

        It 'GUNCEL ve KURU sonuclarinda var' {
            ($guncel.Json.PSObject.Properties.Name -contains 'cakismalar') | Should Be $true
            ($kuru.Json.PSObject.Properties.Name -contains 'cakismalar') | Should Be $true
        }
    }
}

Describe 'guncelle yukseltme: temizlik' {
    It 'gecici test klasorunu siler (yalniz kendi olusturdugunu)' {
        $script:TestKok | Should BeLike "$env:TEMP\guncelle-yuk-*"
        Remove-Item -LiteralPath $script:TestKok -Recurse -Force -ErrorAction SilentlyContinue
        Test-Path -LiteralPath $script:TestKok | Should Be $false
    }
}
