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
    Yaz-Dosya (Join-Path $Kok 'AGENTS.md') "agents $ic`r`n"
    Yaz-Dosya (Join-Path $Kok 'CLAUDE.md') "claude $ic`r`n"
    Yaz-Dosya (Join-Path $Kok 'brain.config.json') "{`"v`":`"$ic`"}`r`n"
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

    Context 'korumali dosyalar: degismemis manifest tabani guncellenebilir' {
        $v = New-Kurulu 'korumali-temiz'
        $k2 = New-Paket 'korumali-temiz-p2' '2.0.0'
        $k3 = New-Paket 'korumali-temiz-p3' '3.0.0'
        $null = Invoke-Guncelle -Vault $v -Kaynak $k2 -Ek @('-Zorla')
        $r = Invoke-Guncelle -Vault $v -Kaynak $k3

        It 'korumali AGENTS, CLAUDE, ayar ve sablon manifest tabanina uyuyorsa guncellenir' {
            $r.Kod | Should Be 0
            $r.Json.sonuc | Should Be 'GUNCELLE_OK'
            foreach ($rel in @('AGENTS.md', 'CLAUDE.md', 'brain.config.json', 'templates\sablon.md')) {
                (Get-Metin (Join-Path $v $rel)) | Should Be (Get-Metin (Join-Path $k3 $rel))
                (@($r.Json.atlanan) -contains $rel) | Should Be $false
            }
            $m = (Get-Metin (Get-Manifest $v)) | ConvertFrom-Json
            foreach ($rel in @('AGENTS.md', 'CLAUDE.md', 'brain.config.json', 'templates\sablon.md')) {
                $m.dosyalar.PSObject.Properties[$rel].Value | Should Be (Get-FileHash -LiteralPath (Join-Path $k3 $rel) -Algorithm SHA256).Hash
            }
        }
    }

    Context 'korumali dosya yerel degismis veya taban cizgisi yoksa korunur' {
        $v = New-Kurulu 'korumali-duzen'
        $k2 = New-Paket 'korumali-duzen-p2' '2.0.0'
        $k3 = New-Paket 'korumali-duzen-p3' '3.0.0'
        $null = Invoke-Guncelle -Vault $v -Kaynak $k2 -Ek @('-Zorla')
        $duzen = "agents benim duzenlemem`r`n"
        Yaz-Dosya (Join-Path $v 'AGENTS.md') $duzen
        $r = Invoke-Guncelle -Vault $v -Kaynak $k3

        It 'yerel degisikligi atlar ve manifest tabanini korur' {
            $r.Kod | Should Be 0
            (@($r.Json.atlanan) -contains 'AGENTS.md') | Should Be $true
            (Get-Metin (Join-Path $v 'AGENTS.md')) | Should Be $duzen
            $m = (Get-Metin (Get-Manifest $v)) | ConvertFrom-Json
            $m.dosyalar.'AGENTS.md' | Should Be (Get-FileHash -LiteralPath (Join-Path $k2 'AGENTS.md') -Algorithm SHA256).Hash
        }
    }

    Context 'korumali dosya manifesti eksik veya hedefi silinmis' {
        $v = New-Kurulu 'korumali-eksik-taban'
        $k2 = New-Paket 'korumali-eksik-taban-p2' '2.0.0'
        $k3 = New-Paket 'korumali-eksik-taban-p3' '3.0.0'
        $null = Invoke-Guncelle -Vault $v -Kaynak $k2 -Ek @('-Zorla')
        $mYol = Get-Manifest $v
        $m = (Get-Metin $mYol) | ConvertFrom-Json
        $m.dosyalar.PSObject.Properties.Remove('CLAUDE.md')
        Yaz-Dosya $mYol (ConvertTo-Json -InputObject $m -Depth 5)
        Remove-Item -LiteralPath (Join-Path $v 'AGENTS.md') -Force
        $r = Invoke-Guncelle -Vault $v -Kaynak $k3

        It 'eksik taban girdili dosyayi ve manifestte olup yerelde silineni korur' {
            $r.Kod | Should Be 0
            (@($r.Json.atlanan) -contains 'CLAUDE.md') | Should Be $true
            (@($r.Json.atlanan) -contains 'AGENTS.md') | Should Be $true
            (Get-Metin (Join-Path $v 'CLAUDE.md')) | Should Be (Get-Metin (Join-Path $k2 'CLAUDE.md'))
            Test-Path -LiteralPath (Join-Path $v 'AGENTS.md') | Should Be $false
        }
    }

    Context 'korumali yeni dosya icin taban yok' {
        $v = New-Kurulu 'korumali-yeni-dosya'
        $k = New-Paket 'korumali-yeni-dosya-paket' '2.0.0'
        Remove-Item -LiteralPath (Join-Path $v 'CLAUDE.md') -Force
        $r = Invoke-Guncelle -Vault $v -Kaynak $k

        It 'manifestte ilk kez gorunen korumali dosyayi yeni dosya olarak ekler' {
            $r.Kod | Should Be 0
            Test-Path -LiteralPath (Join-Path $v 'CLAUDE.md') | Should Be $true
            (Get-Metin (Join-Path $v 'CLAUDE.md')) | Should Be (Get-Metin (Join-Path $k 'CLAUDE.md'))
        }
    }

    Context 'korumali dosya bozuk manifest tabaninda korunur' {
        $v = New-Kurulu 'korumali-bozuk-taban'
        $k = New-Paket 'korumali-bozuk-taban-paket' '2.0.0'
        Yaz-Dosya (Join-Path $v 'motor\scripts\.state\kurulum-manifest.json') '{bozuk'
        $r = Invoke-Guncelle -Vault $v -Kaynak $k

        It 'bozuk manifesti taban saymaz ve yerel korumali icerigi atlar' {
            $r.Kod | Should Be 0
            (@($r.Json.atlanan) -contains 'AGENTS.md') | Should Be $true
            (@($r.Json.atlanan) -contains 'templates\sablon.md') | Should Be $true
            (Get-Metin (Join-Path $v 'AGENTS.md')) | Should Be "agents v1`r`n"
            (Get-Metin (Join-Path $v 'templates\sablon.md')) | Should Be "sablon v1`r`n"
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

Describe 'guncelle -GeriAl: kuru calisma ve sonradan yapilan yerel is' {
    function New-GeriAlSenaryo {
        param([string]$Ad)
        $v = New-Kurulu $Ad
        $null = Invoke-Guncelle -Vault $v -Kaynak (New-Paket "$Ad-paket" '2.0.0')
        Yaz-Dosya (Join-Path $v 'motor\scripts\zzz.ps1') "# sonradan yerel is`r`n"
        Yaz-Dosya (Join-Path $v 'motor\scripts\benim.ps1') "# yalniz bende`r`n"
        return $v
    }

    Context '-GeriAl -KuruCalisma' {
        $v = New-GeriAlSenaryo 'gerial-kuru'
        $once = Get-AgacOzet $v
        $r = Invoke-Guncelle -Vault $v -Ek @('-GeriAl', '-KuruCalisma')

        It '-GeriAl -KuruCalisma hicbir sey yazmaz, yalniz listeler' {
            (Get-AgacOzet $v) | Should Be $once
            $r.Kod | Should Be 0
            $r.Json.sonuc | Should Be 'GUNCELLE_KURU'
            (@($r.Json.yazilacak) -contains 'motor\scripts\zzz.ps1') | Should Be $true
            (@($r.Json.silinecek) -contains 'motor\scripts\benim.ps1') | Should Be $true
        }
    }

    Context 'gercek geri alma' {
        $v = New-GeriAlSenaryo 'gerial-kopya'
        $r = Invoke-Guncelle -Vault $v -Ek @('-GeriAl')

        It '-GeriAl ezecegi ve silecegi dosyalari once ayri klasore kopyalar' {
            $r.Kod | Should Be 0
            $d = [string]$r.Json.oncekiKopya
            $d | Should Not BeNullOrEmpty
            $d | Should Not Match 'guncelleme-yedek'
            (Get-Metin (Join-Path $d 'motor\scripts\zzz.ps1')) | Should Be "# sonradan yerel is`r`n"
            (Get-Metin (Join-Path $d 'motor\scripts\benim.ps1')) | Should Be "# yalniz bende`r`n"
            Test-Path -LiteralPath (Join-Path $v 'motor\scripts\benim.ps1') | Should Be $false
        }
    }

    It 'Restore-Yedek: plandan sonra degisen ya da olusan dosyaya dokunmaz, digerlerini geri alir' {
        $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'guncelle.ps1'), [ref]$null, [ref]$null)
        foreach ($ad in 'Restore-Yedek', 'New-Set', 'Get-DosyaHash', 'Copy-Dosya') {
            $f = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $ad }, $true)
            . ([scriptblock]::Create($f.Extent.Text))
        }
        function Get-GoreliDosyalar { param([string]$Kok) $l = New-Object 'System.Collections.Generic.List[string]'; foreach ($x in @(Get-ChildItem -LiteralPath $Kok -Filter '*.ps1' -File)) { $l.Add($x.Name) }; return ,$l }
        function Test-Silinebilir { $true }
        function Test-VaultAlti { $true }
        function Get-ManifestYolu { Join-Path $script:RyKok 'yok\manifest.json' }
        $script:RyKok = Join-Path $script:TestKok 'ry'; $MANIFEST_YEDEK = 'manifest.json'
        $Vault = Join-Path $script:RyKok 'v'; $y = Join-Path $script:RyKok 'y'; $k = Join-Path $script:RyKok 'k'
        New-Item -ItemType Directory -Force -Path $Vault, $y, $k | Out-Null
        foreach ($n in 'a', 'b', 'c') { [IO.File]::WriteAllText("$y\$n.ps1", "eski-$n") }
        [IO.File]::WriteAllText("$Vault\a.ps1", 'yeni-a'); [IO.File]::WriteAllText("$k\a.ps1", 'yeni-a')
        [IO.File]::WriteAllText("$Vault\b.ps1", 'plandan sonra degisti')                 # plan aninda yedekle ayniydi: kopyasi yok
        [IO.File]::WriteAllText("$Vault\s1.ps1", 'sil'); [IO.File]::WriteAllText("$k\s1.ps1", 'sil')
        [IO.File]::WriteAllText("$Vault\s2.ps1", 'sonradan degisti'); [IO.File]::WriteAllText("$k\s2.ps1", 'sil')
        [IO.File]::WriteAllText("$Vault\yeni.ps1", 'plandan sonra olustu')
        [IO.File]::WriteAllText("$y\d.ps1", 'eski-d'); New-Item -ItemType Directory -Path "$Vault\d.ps1" | Out-Null   # dosya yerine klasor
        [IO.File]::WriteAllText("$Vault\d.ps1\d.ps1", 'klasordeki is')
        [IO.File]::WriteAllText("$y\e.ps1", 'eski-e')                                   # plan aninda ayniydi, sonra silindi
        New-Item -ItemType Directory -Force -Path (Split-Path (Get-ManifestYolu)) | Out-Null
        [IO.File]::WriteAllText((Get-ManifestYolu), 'sonradan yazildi'); [IO.File]::WriteAllText("$k\manifest.json", 'plan ani'); [IO.File]::WriteAllText("$y\manifest.json", 'yedek')
        $r = Restore-Yedek -YedekKok $y -Plan @{ yazilacak = @('a.ps1', 'c.ps1', 'd.ps1'); ezilecek = @('a.ps1'); silinecek = @('s1.ps1', 's2.ps1') } -Kopya $k
        (Get-DosyaHash "$k\b.ps1") | Should BeExactly ''
        [IO.File]::ReadAllText("$Vault\a.ps1") | Should Be 'eski-a'
        [IO.File]::ReadAllText("$Vault\b.ps1") | Should Be 'plandan sonra degisti'
        [IO.File]::ReadAllText("$Vault\c.ps1") | Should Be 'eski-c'
        Test-Path "$Vault\s1.ps1" | Should Be $false
        Test-Path "$Vault\s2.ps1" | Should Be $true
        Test-Path "$Vault\yeni.ps1" | Should Be $true
        [IO.File]::ReadAllText("$Vault\d.ps1\d.ps1") | Should Be 'klasordeki is'
        Test-Path "$Vault\e.ps1" | Should Be $false
        [IO.File]::ReadAllText((Get-ManifestYolu)) | Should Be 'sonradan yazildi'
        @($r.basarisiz).Count | Should Be 5
        [IO.File]::WriteAllText((Get-ManifestYolu), 'plan ani')
        $null = Restore-Yedek -YedekKok $y -Plan @{ yazilacak = @(); ezilecek = @(); silinecek = @() } -Kopya $k
        [IO.File]::ReadAllText((Get-ManifestYolu)) | Should Be 'yedek'
    }

    Context 'silinecek dosya baska programda acikken' {
        $v = New-GeriAlSenaryo 'gerial-kilit'
        # Okuma ve kopya serbest, silme yasak.
        $fs = [IO.File]::Open((Join-Path $v 'motor\scripts\benim.ps1'), 'Open', 'Read', 'ReadWrite')
        try { $r = Invoke-Guncelle -Vault $v -Ek @('-GeriAl') } finally { $fs.Dispose() }

        It '-GeriAl silinemeyen dosyayi silindi saymaz, basarisiz listesinde yazar' {
            Test-Path -LiteralPath (Join-Path $v 'motor\scripts\benim.ps1') | Should Be $true
            (@($r.Json.basarisiz) -join ' ') | Should Match 'sil: .*benim\.ps1'
        }
    }

    Context 'kopya alinamazsa' {
        $v = New-GeriAlSenaryo 'gerial-engel'
        Yaz-Dosya (Join-Path $v 'motor\scripts\.state\geri-alma-oncesi') 'engel'
        $once = Get-AgacOzet $v
        $r = Invoke-Guncelle -Vault $v -Ek @('-GeriAl')

        It '-GeriAl hicbir seyi degistirmeden durur' {
            $r.Kod | Should Be 1
            (Get-AgacOzet $v) | Should Be $once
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
