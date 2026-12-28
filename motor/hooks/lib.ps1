$beyinFastLibrary = Join-Path $PSScriptRoot 'lib-hizli.ps1'
if (-not (Test-Path -LiteralPath $beyinFastLibrary -PathType Leaf)) {
    throw "Beyin motoru eksik: '$beyinFastLibrary' bulunamadi. lib.ps1 ile lib-hizli.ps1 ayni motor/hooks klasorunde bulunmalidir."
}
. $beyinFastLibrary
# B8: hash zincirli gunluk (istege bagli yardimci; yoksa zincir sessizce atlanir, motor etkilenmez).
$beyinZincirLib = Join-Path $PSScriptRoot 'zincir-gunluk.ps1'
if (Test-Path -LiteralPath $beyinZincirLib -PathType Leaf) { . $beyinZincirLib }
# B9/G12: guvenilmeyen oturum hafiza karantinasi (istege bagli).
$beyinKarantinaLib = Join-Path $PSScriptRoot 'hafiza-karantina.ps1'
if (Test-Path -LiteralPath $beyinKarantinaLib -PathType Leaf) { . $beyinKarantinaLib }
# G19: kimlik bilgisi tasiyan CLI'lar icin mutlak yol + dar env (yoksa eski davranis).
$beyinGuvenliLib = Join-Path $PSScriptRoot 'guvenli-calistir.ps1'
if (Test-Path -LiteralPath $beyinGuvenliLib -PathType Leaf) { . $beyinGuvenliLib }
# lib.ps1 - Ikinci beyin motoru: ortak yardimcilar.
#
# TEK MOTOR, IKI AJAN. Claude Code ve Codex ayni kancalari, ayni betikleri
# ve ayni vault'u kullanir; aralarindaki tek fark gunluk log blogunun
# basligina yazilan -Agent etiketidir. Hicbiri birincil degildir.
#
# Onemli: bu vault'un anayasasi (AGENTS.md + brain.config.json) "preview-required"
# ve "overwritePolicy: never" der. Bu yuzden motor SADECE makine-sahipli
# bolgelere yazar: 85-daylogs/ ve 86-compiled/.
# Kuratorlu notlar (80-memory, 40-knowledge, 60-decisions ...) motor icin
# SALT-OKUNURDUR; onlari yalnizca model, kullaniciya onizleme gostererek gunceller.

# DIKKAT: Bu dosya dot-source edilir (. lib.ps1), yani burada yapilan
# Set-StrictMode / $ErrorActionPreference degisiklikleri CAGIRANIN kapsamina
# sizar. Onceki surum burada 'Stop' ayarliyordu ve kancalarin kendi
# 'SilentlyContinue' ayarini eziyordu; eksik bir hafiza dosyasi kancayi
# cokertebiliyordu. Bir kutuphane cagiranin hata politikasini degistirmemeli:
# her giris betigi kendi politikasini kendisi belirler.
#
# Kancalar ASLA cokmemeli (cokme oturum baslangicini bozabilir) -> onlar
# SilentlyContinue kullanir ve her seyi acikca kontrol eder.
# Betikler (flush/compile/doktor) kendi try/catch'lerini yonetir.

# ============================================================================
# ENCODING  (bu makine icin ZORUNLU - sessiz veri bozulmasi kaynagi)
# ----------------------------------------------------------------------------
# UC AYRI encoding tuzagi var, ucu de PS 5.1'e ozgu ve ucu de SESSIZ bozuyor:
#
# 1) $OutputEncoding varsayilani PS 5.1'de us-ascii (PS7'de UTF-8). Native bir
#    exe'ye PIPE ile yazilan her sey bununla kodlanir. Yani 'claude -p'ye
#    gonderilen Turkce yonerge ve transkriptin tamami '?' oluyordu:
#      'TEST-cgiso' -> 84,69,83,84,45,63,63,63,63,63   (bes harf de 0x3F)
#    Olculdu. Duzeltmesi bu satir. ($false ONEMLI: PS 5.1 pipe'a zaten kendi
#    BOM'unu ekliyor; UTF8Encoding($true) BOM'u IKI KEZ yazar.)
#
# 2) [Console]::Out.Write ciktiyi [Console]::OutputEncoding ile kodlar. Konsol
#    mirasi olmayan bir spawn'da (Claude Code kancalari boyle calisir) bu deger
#    IBM437 oluyor; kanca JSON'u gecersiz UTF-8 olarak cikiyor. Cozum: ham
#    bayt yazmak -> Write-BeyinHookContext icinde.
#
# 3) [Console]::In.ReadToEnd() girdiyi [Console]::InputEncoding ile cozer; ayni
#    spawn'da IBM437 oluyor ve UTF-8 payload bozuluyor (JSON yapisi ASCII
#    oldugu icin ConvertFrom-Json BASARILI olur, yalniz degerler bozulur -
#    tam sessiz hata). Cozum: ham bayt okumak -> Read-BeyinHookPayload icinde.
#
# Bu dosya dot-source edildigi icin asagidaki atama cagiranin kapsamina siziyor;
# burada sizinti ISTENEN davranistir (flush/compile/doktor hepsi pipe kullanir).
# ============================================================================

$OutputEncoding = New-Object System.Text.UTF8Encoding($false)

# ============================================================================
# Yol ve ortam
# ============================================================================







# ============================================================================
# AYARLAR  (~\.beyin\ayar.json)
# ----------------------------------------------------------------------------
# ONCELIK: ortam degiskeni > ayar dosyasi > varsayilan.
# Ortam degiskeni USTTE kalir ki tek seferlik override mumkun olsun (doktor
# -Derin iki ozetleyici arka ucunu boyle sinar). Kalici ayar dosyaya yazilir:
# tek merkez 'beyin ayar' (motor\scripts\ayar.ps1); burasi yalnizca OKUR.
#
# NEDEN ConvertFrom-Json YOK: bu fonksiyon Codex'in 3 saniyelik SessionEnd
# yolunda calisiyor ve ConvertFrom-Json'un ILK yuklenmesi bu makinede ~150 ms
# (olculdu) - kanca butcesinin yirmide biri, tek bir ayar okumak icin. Dosya
# duz satir regex'iyle ayristirilir; ayar.ps1 dosyayi tam bu bicimde yazar:
#   {
#     "BEYIN_OZETLEYICI": "codex"
#   }
#
# FAIL-OPEN: dosya yoksa, okunamiyorsa ya da bozuksa BOS sozluk doner ve her
# ayar varsayilanina duser. Bozuk bir ayar dosyasi motoru DURDURMAZ.
# ============================================================================

$script:BeyinAyarCache = $null





# YONLENDIRILMIS CIKTI UTF-8 (2026-10-07): dispatcher (beyin.ps1 Cagir) cikti bir ajana
# yonlendirildiginde betigi kendi gizli konsoluyla BEYIN_STDOUT_UTF8=1 ile baslatir; burada
# stdout UTF-8'e alinir. Gizli konsol paylasilmadigi icin baska hicbir terminal etkilenmez.
# Kancalar bu degiskeni almaz: davranislari degismez.
if ($env:BEYIN_STDOUT_UTF8 -eq '1') {
    try { if ([Console]::IsOutputRedirected) { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } } catch { }
}



function Clear-BeyinAyarCache {
    # Ayni surecte ayar.json degistiginde onbellegi gecersiz kilar.
    # Bunu YALNIZ 'beyin ayar' cagirir (yazimdan hemen sonra); aksi halde ayni
    # surecte eski deger okunurdu. SICAK YOLDA CAGRILMAZ.
    $script:BeyinAyarCache = $null
}

# ============================================================================
# AYAR ENVANTERI + DEGER KURALLARI - TEK DOGRULUK KAYNAGI   (SOGUK YOL)
# ----------------------------------------------------------------------------
# Bu bilgi UC yerde kopyaliydi: ayar.ps1'in $kayitlar listesi, ayar.ps1'in
# Dogrula'si ve doktor.ps1'in kendi ayristiricisi. Uc kopya = uc ayri dilbilgisi.
# Olculdu (2026-09-17): ayar.json'a kucuk harfle yazilmis bir anahtar icin
# doktor "1 ayar yazili" diyordu, motor ise ayni satiri YOK SAYIYORDU; ve
# {"BEYIN_FLUSH_BUTCE":"0"} doktor'un '^\d+$' testini geciyordu - butce 0 her
# model cagrisini reddeder, yani TUM ozetleme sessizce durur, doktor yesil.
#
# Artik envanter ve deger kurallari BURADA duruyor; 'beyin ayar' bunlari
# cagirir. Asagidaki fonksiyonlarin HICBIRI kanca yolunda calismaz: liste
# tembel kurulur, yani lib.ps1 yuklemesine maliyeti yoktur.
#
# Get-BeyinAyarTablo'nun SICAK YOL davranisi bu blokla DEGISMEZ: ayni regex,
# ayni "yalniz BUYUK HARF anahtar gecerlidir" sozlesmesi, ayni fail-open, ayni
# onbellek. Degisen tek sey, Get-BeyinAyarDenetim'in bunu artik GORUP SOYLEMESI.
# ============================================================================

$script:BeyinAyarKayitlari = $null







function Test-BeyinAyarDosyaya {
    # Bu ayar ~\.beyin\ayar.json'a YAZILABILIR mi? Envanterdeki 'Dosyaya'
    # alani belirler; alan yoksa varsayilan EVET.
    param([string]$Ad)
    $kyt = Get-BeyinAyarKayit -Ad $Ad
    if ($null -eq $kyt) { return $true }
    if (-not $kyt.ContainsKey('Dosyaya')) { return $true }
    return [bool]$kyt.Dosyaya
}

function Get-BeyinBrainCli {
    # @{ Yol; Belirsiz } - brain-cli.mjs arama SOZLESMESI, TEK yerde.
    #
    # NEDEN (2026-09-18 denetimi): bu arama DORT ayri kopya halindeydi
    # (beyin.ps1, doktor.ps1 x2, zamanla.ps1). Dorduncusu de yalniz
    # $env:BEYIN_BRAIN_CLI'ye bakiyordu, yani envanterde duran ve
    # dogrulamasi olan BEYIN_BRAIN_CLI ayarini HICBIRI okumuyordu:
    # kullanici 'beyin ayar BEYIN_BRAIN_CLI <yol>' yazar, hicbir sey degisir,
    # hata da almazdi. Ayrica zamanla.ps1'deki "yol cozulemiyorsa gorevi SILME"
    # inceligi diger uc kopyada yoktu.
    #
    # BELIRSIZ ucuncu durumu: kullanici ACIKCA bir yol verdi ama o yol su an
    # cozulemiyor (harici/ag disk bagli degil). Bu "arac yok" KESINLIGI
    # degildir; cagiran taraf buna gore davranmali (gorev silmemeli).
    param([string]$Vault)

    $acik = ''
    try { $acik = [string](Get-BeyinAyar 'BEYIN_BRAIN_CLI' '') } catch { $acik = '' }
    if (-not $acik) { $acik = [string]$env:BEYIN_BRAIN_CLI }
    if ($acik) {
        if (Test-Path -LiteralPath $acik) { return @{ Yol = $acik; Belirsiz = '' } }
        return @{ Yol = $null; Belirsiz = "BEYIN_BRAIN_CLI ayarli ama yol su an cozulemiyor: $acik" }
    }

    $kokler = New-Object System.Collections.Generic.List[string]
    if ($Vault) { $kokler.Add((Split-Path $Vault -Parent)) }
    if ($env:USERPROFILE) {
        $kokler.Add($env:USERPROFILE)
        $kokler.Add((Join-Path $env:USERPROFILE 'Desktop'))
        $kokler.Add((Join-Path $env:USERPROFILE 'Documents'))
        $kokler.Add((Join-Path $env:USERPROFILE 'source\repos'))
    }
    $alt = 'codex-chef\scripts\brain-cli.mjs'
    foreach ($kok in $kokler) {
        if (-not $kok) { continue }
        $c = Join-Path $kok $alt
        if (Test-Path -LiteralPath $c) { return @{ Yol = $c; Belirsiz = '' } }
        # TEK SEVIYE JOKER: bu araclar cogu makinede bir ust 'suite' klasoru
        # icinde durur. O klasorun ADI kisiye ozeldir ve koda yazilamaz
        # (yayin tarayicisi hakli olarak sizinti sayar). Derinlik BIR seviye:
        # daha derini her cagride diski tarardi.
        foreach ($x in @(Get-ChildItem -LiteralPath $kok -Directory -Force -ErrorAction SilentlyContinue)) {
            $c2 = Join-Path $x.FullName $alt
            if (Test-Path -LiteralPath $c2) { return @{ Yol = $c2; Belirsiz = '' } }
        }
    }
    return @{ Yol = $null; Belirsiz = '' }
}

function Test-BeyinAyarDeger {
    # @{ Ok; Deger; Hata; Uyari } - bir ayar degerinin TEK dogrulama noktasi.
    # 'beyin ayar' yazmadan once bunu cagirir, Get-BeyinAyarDenetim diskteki
    # dosyayi denetlerken AYNI kurallari kullanir. Iki yerde iki kural kalmasin.
    #
    # -Zorla yalniz BEYIN_VAULT icin anlamli: motor imzasi (motor\hooks\lib.ps1)
    # tasimayan bir klasoru bilerek vault yapmak icin (ornek: taze kurulum
    # oncesi). Imzasiz bir vault yolu, kancalari gercek vault'tan SESSIZCE
    # koparir - hicbir yerde hata cikmaz.
    param([string]$Ad, [string]$Deger, [switch]$Zorla)

    $s = @{ Ok = $true; Deger = ([string]$Deger).Trim(); Hata = ''; Uyari = '' }
    $v = [string]$s.Deger

    if ($Ad -eq 'BEYIN_OZETLEYICI') {
        $dl = $v.ToLowerInvariant()
        if ($dl -ne 'auto' -and $dl -ne 'claude' -and $dl -ne 'codex') {
            $s.Ok = $false
            $s.Hata = "gecerli degerler: auto | claude | codex  (verilen: '$v')"
        } else { $s.Deger = $dl }
    } elseif ($Ad -eq 'BEYIN_FLUSH_BUTCE') {
        if ($v -notmatch '^\d{1,4}$') {
            $s.Ok = $false
            $s.Hata = "pozitif tam sayi olmali, 1-1000  (verilen: '$v')"
        } else {
            # DIKKAT: burada '$ad' ADI KULLANILAMAZ - PS 5.1'de degisken adlari
            # harf duyarsizdir, '$ad' ile parametre '$Ad' AYNI degiskendir.
            # (Ayni sinif hata bu kod yolunda daha once '$n' ile olculdu:
            # [string] kisitli parametre sayiyi eziyor ve '120' -gt '1000'
            # METIN olarak karsilastiriliyordu.)
            $sayi = [int]$v
            if ($sayi -lt 1 -or $sayi -gt 1000) {
                $s.Ok = $false
                $s.Hata = "1-1000 araliginda olmali (verilen: $sayi)"
            } else { $s.Deger = [string]$sayi }
        }
    } elseif ($Ad -eq 'BEYIN_PANO_KOORDINATOR') {
        $k = $v.Trim().ToLowerInvariant()
        if ($k -and $k -notlike '*_coordinator') { $k = "${k}_coordinator" }
        $secenek = @((Get-BeyinAyarKayit -Ad $Ad).Secenekler)
        if ($secenek -notcontains $k) {
            $s.Ok = $false
            $s.Hata = "gecerli degerler: $($secenek -join ' | ')  (verilen: '$v')"
        } else { $s.Deger = $k }
    } elseif ($Ad -eq 'BEYIN_BRIFING_KIME' -or $Ad -eq 'BEYIN_PANO_ONAY' -or $Ad -eq 'BEYIN_SONME' -or $Ad -eq 'BEYIN_KILL_GUARD' -or $Ad -eq 'BEYIN_BILDIRIM' -or $Ad -eq 'BEYIN_MERKEZ_ZEMIN' -or $Ad -eq 'BEYIN_MERKEZ_SES' -or $Ad -eq 'BEYIN_MERKEZ_ONAY' -or $Ad -eq 'BEYIN_MERKEZ_OTO' -or $Ad -eq 'BEYIN_MERKEZ_FARE') {
        $k = $v.Trim().ToLowerInvariant()
        $secenek = @((Get-BeyinAyarKayit -Ad $Ad).Secenekler)
        if ($secenek -notcontains $k) {
            $s.Ok = $false
            $s.Hata = "gecerli degerler: $($secenek -join ' | ')  (verilen: '$v')"
        } else { $s.Deger = $k }
    } elseif ($Ad -eq 'BEYIN_MERKEZ_SESSIZ') {
        $k = $v.Trim().ToLowerInvariant()
        if ($k -eq 'yok') { $s.Deger = 'yok' }
        elseif ($k -match '^(\d{1,2})-(\d{1,2})$' -and [int]$Matches[1] -le 23 -and [int]$Matches[2] -le 23 -and [int]$Matches[1] -ne [int]$Matches[2]) { $s.Deger = ('{0:00}-{1:00}' -f [int]$Matches[1], [int]$Matches[2]) }
        else { $s.Ok = $false; $s.Hata = "SS-SS (or. 23-08) ya da yok olmali (verilen: '$v')" }
    } elseif ($Ad -eq 'BEYIN_CLAUDE_TAVAN') {
        if ($v -notmatch '^\d{4}$' -or [int]$v -lt 4000 -or [int]$v -gt 9800) {
            $s.Ok = $false
            $s.Hata = "4000-9800 araliginda tam sayi olmali (verilen: '$v'); 10.000 ustu Claude Code tarafindan dosyaya atilir"
        } else { $s.Deger = [string]([int]$v) }
    } elseif ($Ad -eq 'BEYIN_BEKCI_COMMIT' -or $Ad -eq 'BEYIN_BEKCI_BOSTA_DK') {
        $alt = $(if ($Ad -eq 'BEYIN_BEKCI_COMMIT') { 50 } else { 10 })
        $ust = $(if ($Ad -eq 'BEYIN_BEKCI_COMMIT') { 99 } else { 1440 })
        if ($v -notmatch '^\d{1,4}$' -or [int]$v -lt $alt -or [int]$v -gt $ust) {
            $s.Ok = $false
            $s.Hata = "$alt-$ust araliginda tam sayi olmali (verilen: '$v')"
        } else { $s.Deger = [string]([int]$v) }
    } elseif ($Ad -eq 'BEYIN_KANAL_TIMEOUT') {
        if ($v -notmatch '^\d{2,4}$' -or [int]$v -lt 60 -or [int]$v -gt 3600) { $s.Ok = $false; $s.Hata = "60-3600 araliginda tam sayi olmali (verilen: '$v')" }
        else { $s.Deger = [string]([int]$v) }
    } elseif ($Ad -eq 'BEYIN_KAPASITE_MIN_RAM_GB') {
        $ram = 0.0
        if (-not [double]::TryParse($v, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$ram) -or $ram -lt 1 -or $ram -gt 64) { $s.Ok = $false; $s.Hata = "1-64 GB araliginda sayi olmali (verilen: '$v')" }
        else { $s.Deger = $ram.ToString([Globalization.CultureInfo]::InvariantCulture) }
    } elseif ($Ad -eq 'BEYIN_OLLAMA_URL') {
        $httpMu  = $v.StartsWith('http://', [System.StringComparison]::OrdinalIgnoreCase)
        $httpsMu = $v.StartsWith('https://', [System.StringComparison]::OrdinalIgnoreCase)
        if (-not ($httpMu -or $httpsMu)) {
            $s.Ok = $false
            $s.Hata = "http:// ya da https:// ile baslamali (verilen: '$v')"
        } else {
            if ($v.IndexOf('localhost', [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                # Olculdu: .NET once ::1'i dener, Ollama yalniz IPv4 dinler; her yeni
                # surecte ilk istek ~2.2 sn gecikiyor (localhost 2241 ms / 127.0.0.1 354 ms).
                $s.Uyari = "UYARI: 'localhost' her surecte ~2 sn IPv6 gecikmesi ekliyor (olculdu). Onerilen: " + ($v -replace 'localhost', '127.0.0.1')
            }
            $s.Deger = $v.TrimEnd('/')
        }
    } elseif ($Ad -eq 'BEYIN_BRAIN_CLI') {
        $varMi = $false
        try { $varMi = [bool](Test-Path -LiteralPath $v -PathType Leaf) } catch { }
        if (-not $varMi) { $s.Uyari = 'UYARI: bu yolda dosya yok. Yine de kaydedildi; dosya olusunca calisir.' }
    } elseif ($Ad -eq 'BEYIN_DEPO') {
        # NORMALIZE: sondaki '/' ve '.git' kirpilir, saklanan deger tek bicimde
        # olsun - tuketici (guncelle, doktor) adresi raw URL'e cevirirken
        # '.../dual-agent-brain.git/main/...' gibi bozuk yollar uretmesin.
        $u = $v.TrimEnd('/')
        if ($u.EndsWith('.git', [System.StringComparison]::OrdinalIgnoreCase)) {
            $u = $u.Substring(0, $u.Length - 4).TrimEnd('/')
        }
        $s.Deger = $u
        # UYARIR AMA KABUL EDER: GitHub disi bir git barindiricisi (GitLab,
        # Gitea, kendi sunucusu) da gecerli bir hedeftir; burada reddetmek
        # fork'layani kilitlerdi. Yalniz "beklenen bicim bu degil" denir.
        if (-not [regex]::IsMatch($u, '^https://github\.com/[^/]+/[^/]+$', $script:BeyinRxCI)) {
            $s.Uyari = "UYARI: beklenen bicim https://github.com/<kullanici>/<depo> degil (verilen: '$u'). Kabul edildi - GitHub disi bir barindirici olabilir."
        }
    } elseif ($Ad -eq 'BEYIN_VAULT') {
        $klasorMu = $false
        try { $klasorMu = [bool](Test-Path -LiteralPath $v -PathType Container) } catch { }
        if (-not $klasorMu) {
            $s.Ok = $false
            $s.Hata = "klasor yok: '$v'  - vault yolu var olan bir klasor olmali"
        } else {
            # KLASOR OLMASI YETMEZ. Her tuketici (kancalar, launcher, guncelle,
            # ayar'in kendisi) '<yol>\motor\hooks\lib.ps1' arar. Tek bir yazim
            # hatasi ('...\Documents' vs '...\Documents\Beyin') hafizayi
            # koparirdi ve BEYIN_VAULT -Sil ile geri alinamaz.
            $imza = Join-Path $v 'motor\hooks\lib.ps1'
            $motorMu = $false
            try { $motorMu = [bool](Test-Path -LiteralPath $imza -PathType Leaf) } catch { }
            if (-not $motorMu) {
                if ($Zorla) {
                    $s.Uyari = "UYARI: bu klasor vault DEGIL (aranan: $imza). -Zorla verildi. Motor oraya kurulana kadar TUM kancalar sessizce devre disi kalir."
                } else {
                    $s.Ok = $false
                    $s.Hata = "vault degil - aranan dosya yok: '$imza'. Bos bir klasoru bilerek vault yapiyorsan: -Zorla"
                }
            }
        }
    }

    if ($s.Ok -and -not $s.Deger) {
        $s.Ok = $false
        $s.Hata = 'bos deger yazilamaz; varsayilana dondurmek icin -Sil kullan'
    }
    return $s
}

function Get-BeyinAyarDenetim {
    # @{ Tablo = <hashtable>; Sorunlar = <string[]>; Sayi = <int>; Dosya = <yol>; Var = <bool> }
    #
    # SOGUK YOL - kanca yolunda CAGRILMAZ, onbellek kullanmaz, dosyayi her
    # seferinde taze okur.
    #
    # Get-BeyinAyarTablo'nun sicak yol regex'i bilerek DAR: yalniz
    # "BEYIN_<BUYUK_HARF>" anahtarlarini gorur, baska her satiri sessizce atlar.
    # Sozlesme bu ve degismiyor. Sorun SESSIZLIGINDEYDI: kucuk harfle yazilmis
    # bir anahtar dosyada DURUYOR ama motora HIC ULASMIYORDU.
    # Bu fonksiyon ayni dosyayi GENIS bir regex'le ikinci kez okur ve farki
    # soyler; deger kurallari icin Test-BeyinAyarDeger'i cagirir (tek kaynak).
    $dosya = Get-BeyinAyarDosyasi
    $sonuc = @{ Tablo = @{}; Sorunlar = @(); Sayi = 0; Dosya = [string]$dosya; Var = $false }
    $sorun = New-Object System.Collections.Generic.List[string]
    $tablo = @{}

    try {
        if (-not [System.IO.File]::Exists($dosya)) { return $sonuc }
        $sonuc.Var = $true
        $ham = ''
        try { $ham = [System.IO.File]::ReadAllText($dosya, [System.Text.Encoding]::UTF8) } catch {
            $sorun.Add('ayar dosyasi okunamadi (baska bir surecte acik olabilir)')
            $sonuc.Sorunlar = $sorun.ToArray()
            return $sonuc
        }

        # GENIS ayristirici: buyuk/kucuk harf farketmeksizin her "anahtar": "deger".
        $ciftler = New-Object System.Collections.Generic.List[object]
        foreach ($m in [regex]::Matches([string]$ham, '"(?<k>[A-Za-z_][A-Za-z0-9_]*)"\s*:\s*"(?<v>[^"]*)"')) {
            $hv = [string]$m.Groups['v'].Value
            if ($hv.IndexOf('\') -ge 0) { $hv = $hv -replace '\\(.)', '$1' }
            $ciftler.Add(@{ K = [string]$m.Groups['k'].Value; V = $hv })
        }
        if ($ciftler.Count -eq 0) {
            $sorun.Add('dosya var ama hicbir anahtar ayristirilamadi (bozuk JSON?)')
            $sonuc.Sorunlar = $sorun.ToArray()
            return $sonuc
        }

        $bilinen = @{}
        foreach ($kyt in (Get-BeyinAyarKayitlari)) { $bilinen[[string]$kyt.Ad] = $true }

        # Sayac ORDINAL olmali: PS'in kendi hashtable'i harf duyarsizdir ve
        # 'beyin_ozetleyici' ile 'BEYIN_OZETLEYICI' ayni kova olurdu - tam da
        # ayirt etmeye calistigimiz sey.
        $sayac = New-Object 'System.Collections.Generic.Dictionary[string,int]' ([System.StringComparer]::Ordinal)

        foreach ($c in $ciftler) {
            $hk = [string]$c.K
            # Motorun GERCEKTE gordugu bicim: sicak yol regex'inin kabul ettigi.
            if (-not [regex]::IsMatch($hk, '^BEYIN_[A-Z_]+$')) {
                $buyuk = $hk.ToUpperInvariant()
                if ($bilinen.ContainsKey($buyuk)) {
                    $sorun.Add("anahtar buyuk harf degil: $hk (motor bu satiri YOK SAYAR)")
                } else {
                    $sorun.Add("bilinmeyen anahtar: $hk")
                }
                continue
            }
            if ($sayac.ContainsKey($hk)) { $sayac[$hk] = $sayac[$hk] + 1 } else { $sayac[$hk] = 1 }
            $tablo[$hk] = [string]$c.V     # motor gibi: SONUNCU kazanir
        }

        foreach ($ad in @($sayac.Keys)) {
            if ($sayac[$ad] -gt 1) { $sorun.Add("yinelenen anahtar: $ad (motor sonuncuyu alir)") }
        }

        foreach ($ad in @($tablo.Keys | Sort-Object)) {
            if (-not $bilinen.ContainsKey($ad)) { $sorun.Add("bilinmeyen anahtar: $ad"); continue }
            $dv = [string]$tablo[$ad]
            if (-not $dv) { $sorun.Add("$ad bos deger (motor varsayilana duser)"); continue }
            # BEYIN_VAULT'un kaydi vault.txt'tir; ayar.json'daki bir kopya
            # motor icin yalnizca gurultu, yol dogrulamasi burada anlamsiz.
            if ($ad -eq 'BEYIN_VAULT') { $sorun.Add('BEYIN_VAULT ayar dosyasina yazilmaz (kaydi vault.txt)'); continue }
            $d = Test-BeyinAyarDeger -Ad $ad -Deger $dv
            if (-not $d.Ok) {
                if ($ad -eq 'BEYIN_OZETLEYICI')      { $sorun.Add("BEYIN_OZETLEYICI gecersiz: $dv (auto|claude|codex)") }
                elseif ($ad -eq 'BEYIN_FLUSH_BUTCE') { $sorun.Add("BEYIN_FLUSH_BUTCE araliginda degil: $dv (1-1000)") }
                elseif ($ad -eq 'BEYIN_OLLAMA_URL')  { $sorun.Add("BEYIN_OLLAMA_URL protokolsuz: $dv") }
                else { $sorun.Add("$ad gecersiz: $dv") }
            } elseif ($d.Uyari) {
                if ($ad -eq 'BEYIN_DEPO')           { $sorun.Add("BEYIN_DEPO bicimi beklenmedik: $dv") }
                elseif ($ad -eq 'BEYIN_BRAIN_CLI')  { $sorun.Add("BEYIN_BRAIN_CLI yol yok: $dv") }
                elseif ($ad -eq 'BEYIN_OLLAMA_URL') { $sorun.Add("BEYIN_OLLAMA_URL localhost: $dv (her surecte ~2 sn IPv6 gecikmesi)") }
                else { $sorun.Add("$ad -> $($d.Uyari)") }
            }
        }
    } catch {
        $sorun.Add('ayar denetimi tamamlanamadi')
    }

    $sonuc.Tablo = $tablo
    $sonuc.Sayi  = [int]$tablo.Count
    $sonuc.Sorunlar = $sorun.ToArray()
    return $sonuc
}



# ============================================================================
# BOM'SUZ UTF-8 yazma
# ----------------------------------------------------------------------------
# PowerShell 5.1'de `Set-Content -Encoding UTF8` dosya basina BOM (EF BB BF)
# koyar. Vault'un kuratorlu notlarinda BOM YOK; motorun BOM'lu dosya uretmesi
# tutarsizlik yaratir, bazi YAML/frontmatter ayristiricilarini bozar ve git
# diff'lerini kirletir. Bu yuzden her yazma bu iki fonksiyondan gecer.
# ============================================================================

$script:BeyinUtf8NoBom = New-Object System.Text.UTF8Encoding($false)





# ============================================================================
# Dosya kilidi
# ----------------------------------------------------------------------------
# Kullanici ayni anda birden fazla claude oturumu calistiriyor. Iki oturum ayni
# saniyede kapanirsa iki flush ayni gunluk log dosyasina yazar: blok araya
# girebilir veya dosya basligi iki kez olusabilir. Yazma bu kilitle serilestirilir.
# ============================================================================



# ============================================================================
# Oturum bazli durum
# ----------------------------------------------------------------------------
# Eskiden prompt_count / session_start_time TEK dosyaydi. Es zamanli iki oturum
# birbirinin sayacini eziyordu: A oturumu 20 mesajdan sonra kapanirken B'nin
# sifirlanmis sayacini gorup "hafiza guncellenmedi" isareti birakabiliyordu.
# Artik her oturum kendi session_id dosyasini tutuyor.
# ============================================================================









function Remove-BeyinSessionState {
    param([hashtable]$Paths, [string]$SessionId)
    $key = Get-BeyinSessionKey -SessionId $SessionId
    Remove-Item -LiteralPath (Join-Path $Paths.Sessions "$key.json") -Force -ErrorAction SilentlyContinue
}

function Clear-BeyinStaleSessions {
    # Cokerek kapanan oturumlarin durum dosyalari birikmesin.
    param([hashtable]$Paths, [int]$OlderThanDays = 0)
    if ($OlderThanDays -le 0) { $OlderThanDays = $script:BeyinSessionStaleDays }
    if (-not (Test-Path -LiteralPath $Paths.Sessions)) { return }
    $cut = (Get-Date).AddDays(-$OlderThanDays)
    foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Sessions -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        if ($f.LastWriteTime -lt $cut) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
    }
}

function Invoke-BeyinSessionStateReaper {
    # Kilit dosyasi yalniz yasina gore silinmez: exclusive open canli sahibi dislar.
    param([hashtable]$Paths, [switch]$Apply, [datetime]$Now = [datetime]::Now)
    $result = [pscustomobject]@{ Locks = 0; Temps = 0; RemovedLocks = 0; RemovedTemps = 0 }
    if (-not (Test-Path -LiteralPath $Paths.Sessions)) { return $result }
    foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Sessions -File -Force -ErrorAction SilentlyContinue)) {
        if ($f.Name -match '\.lock$' -and $f.LastWriteTime -lt $Now.AddHours(-24)) {
            $result.Locks++
            if ($Apply) {
                $lease = $null
                try {
                    $lease = [IO.File]::Open($f.FullName, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Delete)
                    if ((Get-Item -LiteralPath $f.FullName).LastWriteTime -lt $Now.AddHours(-24)) {
                        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                        $result.RemovedLocks++
                    }
                } catch { } finally { if ($lease) { $lease.Dispose() } }
            }
        } elseif ($f.Name -match '\.tmp' -and $f.LastWriteTime -lt $Now.AddHours(-1)) {
            $result.Temps++
            if ($Apply) { try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $result.RemovedTemps++ } catch { } }
        }
    }
    return $result
}

# ============================================================================
# DERLEME KUYRUGU
# ----------------------------------------------------------------------------
# Bugunun gunluk logu gun icinde BUYUMEYE devam eder: her oturum kapanisi yeni
# blok ekler. Naif "derlendi" isareti bu yuzden hataliydi: log 18:00'de
# derlenip isaretlenince aksam eklenen bloklar bir daha HIC derlenmiyordu.
#
# Cozum: isaret iki durumlu.
#   name|partial -> derlendi ama gun henuz kapanmamisti
#   name|final   -> gun kapandiktan sonra derlendi, bir daha bakilmaz
#
# Boylece bugunun logu en fazla iki kez derlenir: gun icinde bir kez (partial),
# ertesi gun bir kez (final).
# ============================================================================

function Get-BeyinSeenMap {
    param([hashtable]$Paths)
    $map = @{}
    $f = Join-Path $Paths.ScrState 'compiled_daylogs.txt'
    if (-not (Test-Path -LiteralPath $f)) { return $map }
    foreach ($line in @(Get-Content -LiteralPath $f -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $parts = $line.Split('|')
        $name = $parts[0].Trim()
        $state = if ($parts.Count -gt 1) { $parts[1].Trim() } else { 'final' }  # eski format = final
        if (-not $name) { continue }
        # final her zaman kazanir
        if ($map.ContainsKey($name) -and $map[$name] -eq 'final') { continue }
        $map[$name] = $state
    }
    return $map
}

function Get-BeyinSeenDetail {
    # Get-BeyinSeenMap'in ayrintili hali: durum + DENEME SAYISI.
    # Bicim: name|state|attempts  (ucuncu alan yeni; eski 2 alanli satirlar
    # attempts=0 sayilir - Split('|') zaten geriye uyumlu).
    param([hashtable]$Paths)
    $map = @{}
    $f = Join-Path $Paths.ScrState 'compiled_daylogs.txt'
    if (-not (Test-Path -LiteralPath $f)) { return $map }
    foreach ($line in @(Get-Content -LiteralPath $f -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $parts = $line.Split('|')
        $name = $parts[0].Trim()
        if (-not $name) { continue }
        $state = if ($parts.Count -gt 1) { $parts[1].Trim() } else { 'final' }
        $att   = 0
        if ($parts.Count -gt 2) { [void][int]::TryParse($parts[2].Trim(), [ref]$att) }
        # 4. alan (2026-09-16): 'final' yazildigi andaki dosya boyutu. Gece sirasi
        # (derle 03:00 -> topla 03:20) dune final'den SONRA blok ekliyordu ve o
        # bloklar hic derlenmiyordu (olculdu: 2026-09-15.md final sonrasi +19 KB).
        $bayt  = [long]0
        if ($parts.Count -gt 3) { [void][long]::TryParse($parts[3].Trim(), [ref]$bayt) }
        if ($map.ContainsKey($name)) {
            # final -> partial gerilemesi yok; final -> final ise SONRAKI satir kazanir (yeni boyut)
            if ($map[$name].State -eq 'final' -and $state -ne 'final') {
                # Buyuyen final gunun bir araligi islendi: durum final kalir, sayac sifirlanir.
                if ($state -eq 'ilerledi') { $map[$name].Attempts = 0 }
                continue
            }
            if ($state -eq 'partial' -and $att -lt $map[$name].Attempts) { $att = $map[$name].Attempts }
        }
        # 'final' sayaci yalniz BUYUYEN gunun basarisiz denemelerini tutar: ayni baytla gelen satir
        # denemedir, yeni bayt basaridir ve sayaci sifirlar.
        if ($state -eq 'final') {
            $o = $map[$name]
            if ($o -and $o.State -eq 'final' -and $o.Bayt -eq $bayt) { $att = [math]::Max($att, $o.Attempts) } else { $att = 0 }
        }
        # 'ilerledi': parcali gunun bir araligi basariyla islendi, sayac sifirdan baslar
        if ($state -eq 'ilerledi') { $state = 'partial'; $att = 0 }
        $map[$name] = @{ State = $state; Attempts = $att; Bayt = $bayt }
    }
    return $map
}

function Get-BeyinPendingDaylogs {
    param([hashtable]$Paths)
    $today = ((Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))
    $seen = Get-BeyinSeenDetail -Paths $Paths
    $all = @(Get-ChildItem -LiteralPath $Paths.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue |
             Where-Object { $_.Name -cmatch '^\d{4}-\d{2}-\d{2}\.md$' } |
             Sort-Object Name)
    return @($all | Where-Object {
        if (-not $seen.ContainsKey($_.Name)) { return $true }    # hic derlenmemis
        $d = $seen[$_.Name]
        if ($d.State -eq 'final') {
            # FINAL AMA BUYUMUS (2026-09-16): final damgasindan sonra blok eklendiyse
            # (yetim toplama, kuyruk drenaji) gun yeniden derlenir. Boyut bilinmiyorsa
            # (eski 3 alanli kayit) eski davranis: bitti say.
            if ($d.Bayt -gt 0 -and $_.Length -gt $d.Bayt) { return ($d.Attempts -lt $script:BeyinMaxCompileAttempts) }
            return $false
        }
        # DENEME TAVANI - '-First' (kronolojik) siralamanin zorunlu esi.
        # Tek basina -First, takilmis eski bir gunun korpus basini sonsuza
        # kadar isgal etmesine yol acardi: her gece ayni gun denenir, arkasi
        # hic sira almaz. Tavan dolunca gun 'final' sayilir ve loglanir.
        if ($d.Attempts -ge $script:BeyinMaxCompileAttempts) { return $false }
        return ($_.BaseName -lt $today)                          # partial + gun kapandi -> tekrar derle
    })
}

function Set-BeyinDerlemeBasari {
    # Yalniz BASARIDA dokunulur. compiled_daylogs.txt denemede de yazildigi icin onun tarihi basari sayilamaz.
    param([hashtable]$Paths)
    try { Write-BeyinText -Path (Join-Path $Paths.ScrState 'derleme-basari.txt') -Text ((Get-Date).ToString('o', [Globalization.CultureInfo]::InvariantCulture)) } catch { }
}

function Test-BeyinGunTakili {
    # compile -Force hangi gunleri geri alir: kapanmamis gunler ve deneme tavanina carpmis BUYUYEN
    # final gunler. Tam derlenmis gun asla secilmez (yoksa -Force her seyi bastan derlerdi).
    param($Detay, [long]$Uzunluk)
    if (-not $Detay) { return $false }
    if ($Detay.State -ne 'final') { return $true }
    return ($Detay.Bayt -gt 0 -and $Uzunluk -gt $Detay.Bayt -and $Detay.Attempts -ge $script:BeyinMaxCompileAttempts)
}

function Reset-BeyinCompileAttempt {
    # Deneme tavani TAKILAN gun icindir. Korpus tavanini asan gun aralik aralik islenir ve
    # her BASARILI aralik da deneme yaziyordu: 2026-12-17 (551K karakter) 360K'da tavana
    # carpti, kalani hic derlenmedi (olculdu 2026-12-25). Ilerleyen gunun sayaci sifirlanir.
    param([hashtable]$Paths, [string[]]$Names)
    $txt = ''
    foreach ($n in @($Names)) { if ($n) { $txt += "$n|ilerledi|0`n" } }
    if ($txt) { Add-BeyinText -Path (Join-Path $Paths.ScrState 'compiled_daylogs.txt') -Text $txt; Set-BeyinDerlemeBasari -Paths $Paths }
}

function Add-BeyinCompileAttempt {
    # DENEME kaydi - model cagrisindan ONCE, korpusa giren gunler icin.
    #
    # Neden basaridan ayri: takilma tam da BASARISIZLIKTA oluyor. Sayaci
    # yalnizca basarida artirmak, korunmasi gereken tek senaryoyu kacirir -
    # her gece ayni eski gun korpusa girer, model cagrisi patlar, hicbir sey
    # isaretlenmez, ertesi gece yine ayni gun basa gecer ve arkasindaki
    # gunler '-First' siralamasinda hic sira almaz.
    #
    # YALNIZ KAPALI gunler sayilir. Bugunun hala buyuyen logu gun icinde
    # birkac kez derlenebilir; bunlari saymak, gun kapanmadan tavana carpip
    # o gunun bir daha hic derlenmemesine yol acardi.
    param([hashtable]$Paths, [string[]]$Names)
    $today = ((Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))
    $onceki = Get-BeyinSeenDetail -Paths $Paths
    $f = Join-Path $Paths.ScrState 'compiled_daylogs.txt'
    $txt = ''
    foreach ($n in @($Names)) {
        if (-not $n) { continue }
        $base = [IO.Path]::GetFileNameWithoutExtension($n)
        if ($base -ge $today) { continue }        # acik gun sayilmaz
        $durum = 'partial'
        $att = 1
        if ($onceki.ContainsKey($n)) {
            if ($onceki[$n].State -eq 'final') {
                # Buyudugu icin yeniden secilen gun: sayilmazsa kalici yazma hatasinda her derleme
                # model cagirirdi. Eski boyut korunur ki gun hala 'buyumus' gorunsun.
                if ($onceki[$n].Bayt -gt 0) { $txt += "$n|final|$([int]$onceki[$n].Attempts + 1)|$($onceki[$n].Bayt)`n" }
                continue
            }
            $durum = $onceki[$n].State
            $att = [int]$onceki[$n].Attempts + 1
        }
        $txt += "$n|$durum|$att`n"
    }
    if ($txt) { Add-BeyinText -Path $f -Text $txt }
}

function Test-BeyinCompileAltyapi {
    # ALTYAPI HATASI DENEME SAYILMAZ (2026-11-07). Olculdu: gece 04:09 DNS
    # kesintisi (ENOTFOUND) modeli hic calistirmadi ama gune deneme yazdi; gun
    # 3 denemede tavana carpip 'artik derlenmeyecek' kumesine dustu. Deneme
    # sayaci "model calisti, sonuc alinamadi" icin; ag/kota/kimlik hatasi
    # gunun iceriginden bagimsizdir ve tekrar denemek dogrudur.
    param([string]$Detay)
    if ([string]::IsNullOrWhiteSpace($Detay)) { return $false }
    return (Test-BeyinMatch -Text $Detay -Pattern 'KOTA/LIMIT|\[KIMLIK\]|ENOTFOUND|EAI_AGAIN|ECONNREFUSED|ECONNRESET|ETIMEDOUT|reach the API|connection error|unable to connect|getaddrinfo|fetch failed|socket hang up|network error')
}

function Get-BeyinKapanisIzi {
    # [Bas, Son) araligi atilirken icinde (ya da sinirinda) kalan </private> etiketinin isareti.
    param([string]$Text, [int]$Bas, [int]$Son)
    foreach ($k in [regex]::Matches($Text, '</private\s*>', $script:BeyinRxCI)) {
        if ($k.Index -lt $Son -and ($k.Index + $k.Length) -gt $Bas) { return '</private>' }
    }
    return ''
}

function Limit-BeyinTurnText {
    # Uzun turun BASI ve SONU kalir: kullanici uzun metin yapistirip asil istegini sona yazar, raporun
    # karari da sondadir. Eskiden yalniz ilk $Max karakter gidiyordu (2026-12-25 olcumu: kullanici
    # turlarinin %29'u tavani asiyor). Kesim bir sirri bolup maskeden kacirmasin diye once tam metin
    # maskelenir; maskelenemiyorsa ya da metin cok buyukse eski davranis (yalniz bas) korunur.
    param([string]$Text, [int]$Max = 1500)
    if ($Text.Length -le $Max -and $Text.IndexOf('private', [StringComparison]::OrdinalIgnoreCase) -lt 0) { return $Text }
    # <private> ONCE ve TAM metinde cikarilir: etiket atilan ortada acilip sonda kapanirsa sahipsiz
    # kapanis kalir ve ozel metnin sonu modele giderdi. Kapanmamis etiket sonraki turlari da
    # kapsar; nobetci kaybolduysa acilis etiketi geri eklenir, kalanini flush temizler.
    $nobetci = [string][char]1
    try { $ozel = [string](Remove-BeyinPrivate -Text ($Text + $nobetci)).Text } catch { return '[ozel icerik ayiklanamadi, tur atlandi]' }
    $ek = $(if ($ozel.Length -gt 0 -and [int]$ozel[$ozel.Length - 1] -eq 1) { $ozel = $ozel.Substring(0, $ozel.Length - 1); '' } else { ' <private>' })
    $Text = $ozel
    if ($Text.Length -le $Max) { return $Text + $ek }
    # Onceki turda acilan bolumun kapanisi atilan kisimda kaldiysa isareti korunur; yoksa
    # sonraki turlar da ozel sayilip atilirdi.
    $bas = $Text.Substring(0, $Max) + ' ... ' + (Get-BeyinKapanisIzi -Text $Text -Bas $Max -Son $Text.Length) + $ek
    if ($Text.Length -gt 200000) { return $bas }
    try { $m = Protect-BeyinSecrets -Text $Text } catch { return $bas }
    if ([int]$m.Failed -gt 0) { return $bas }
    $t = [string]$m.Text
    # Sonu olmayan anahtar blogu maskelenmez; govdesi kuyruga dusmesin. Yalniz baslik sozu gecen
    # (govdesiz) metin kesilmez.
    $pem = [regex]::Match($t, '-----BEGIN [A-Z ]*PRIVATE KEY[\s\S]{0,300}?[A-Za-z0-9+/=]{24}')
    if ($pem.Success) {
        $yer = [math]::Min($Max, $pem.Index)
        return $t.Substring(0, $yer) + ' ... [anahtar blogu kesildi] ' + (Get-BeyinKapanisIzi -Text $t -Bas $yer -Son $t.Length) + $ek
    }
    if ($t.Length -le $Max) { return $t + $ek }
    $son = [int][math]::Floor($Max / 3)
    $kuyruk = $t.Substring($t.Length - $son)
    # Yarim sozcukle baslama; bosluksuz dev kuyruk (base64 vb.) hic alinmaz.
    $b = [regex]::Match($kuyruk, '\s')
    if (-not $b.Success) { return $t.Substring(0, $Max) + ' ... ' + (Get-BeyinKapanisIzi -Text $t -Bas $Max -Son $t.Length) + $ek }
    $basUzun = $Max - $son
    $iz = Get-BeyinKapanisIzi -Text $t -Bas $basUzun -Son ($t.Length - $son + $b.Index + 1)
    return $t.Substring(0, $basUzun) + ' ... [orta kisim kesildi] ... ' + $iz + ' ' + $kuyruk.Substring($b.Index + 1) + $ek
}

function Add-BeyinSeenDaylogs {
    # BASARI kaydi. Bicim: name|state|attempts
    #
    # Yalniz KORPUSA GERCEKTEN GIREN gunler icin cagrilmali. Onceki surum
    # secilen tum gunleri isaretliyordu; korpus karakter tavaniyla kirpildigi
    # icin ICERIGI HIC OKUNMAMIS gunler 'derlendi' sayilip bir daha hic
    # islenmiyordu (sessiz bilgi kaybi).
    #
    # Deneme sayacini ARTIRMAZ - o Add-BeyinCompileAttempt'in isi. Burada
    # yalnizca mevcut sayac korunur.
    # -Boylar: ad -> OKUMA anindaki bayt. Model dakikalarca calisirken gune eklenen blok, simdiki
    # boyut yazilirsa derlenmeden 'final' sayilirdi (2026-12-25).
    param([hashtable]$Paths, [string[]]$Names, [hashtable]$Boylar = @{})
    $today = ((Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))
    $onceki = Get-BeyinSeenDetail -Paths $Paths
    $f = Join-Path $Paths.ScrState 'compiled_daylogs.txt'
    $txt = ''
    foreach ($n in @($Names)) {
        if (-not $n) { continue }
        $base = [IO.Path]::GetFileNameWithoutExtension($n)
        $state = if ($base -lt $today) { 'final' } else { 'partial' }
        $att = 0
        if ($onceki.ContainsKey($n)) { $att = [int]$onceki[$n].Attempts }
        # final ise o anki boyutu da yaz: sonradan buyurse Get-BeyinPendingDaylogs yeniden secer
        $bayt = [long]0
        if ($state -eq 'final' -and $Boylar.ContainsKey($n)) { $bayt = [long]$Boylar[$n] }
        elseif ($state -eq 'final') { try { $bayt = [long](Get-Item -LiteralPath (Join-Path $Paths.Daylogs $n) -ErrorAction Stop).Length } catch { $bayt = 0 } }
        $txt += "$n|$state|$att|$bayt`n"
    }
    if ($txt) { Add-BeyinText -Path $f -Text $txt }
    Set-BeyinDerlemeBasari -Paths $Paths
}

# ============================================================================
# Not okuma
# ============================================================================

function ConvertTo-BeyinKuralOzeti {
    # Kural dosyasini tavana sigdirir: HER kural gorunur, 'neden' satirlari atilir, uzun
    # kurallar esit boyda (…) kesilir. Sigmazsa ya da bicim farkliysa metni aynen dondurur.
    param([string]$Metin, [int]$Tavan)
    $liste = New-Object System.Collections.Generic.List[string]
    $cur = $null; $kod = $false
    foreach ($ln in ($Metin -split "`r?`n")) {
        if ($ln.TrimStart().StartsWith('```')) { $kod = -not $kod; continue }
        if ($kod) { continue }
        if ($ln -match '^- \*\*kural(?:\s*\([^)]*\))?:\*\*\s*(.*)$') {   # 'kural (etiket):' de kuraldir
            if ($cur) { $liste.Add($cur) }
            $cur = $Matches[1].Trim()
        } elseif ($null -ne $cur) {
            if ($ln -match '^\s+\*\*neden:\*\*' -or $ln -match '^#' -or -not $ln.Trim()) { $liste.Add($cur); $cur = $null }
            else { $cur = ($cur + ' ' + $ln.Trim()).Trim() }
        }
    }
    if ($cur) { $liste.Add($cur) }
    if ($liste.Count -lt 2) { return $Metin }
    $bas = "# Kurallar ($($liste.Count) kural, kisa hali; '…' ile biten kural ilgiliyse tam metni 80-memory/rules.md icinde oku)"
    $butce = $Tavan - $bas.Length - 3 * $liste.Count
    # Uzun kuralda parantez ici ayrinti once atilir: yoksa kesim asil hukumden once geliyordu
    # ('Vault (notlar: 80-memory, ...' deyip 'uzak depoya gitmez' kismini hic gostermiyordu).
    $esit = [int][math]::Floor($butce / $liste.Count)
    $liste = @($liste | ForEach-Object {
        if ($_.Length -le $esit) { $_ } else { (($_ -replace '\s*\([^()]*\)', '') -replace '\s{2,}', ' ').Trim() }
    })
    # Kisa kurallar tam girer, artan yer uzunlara esit dagilir.
    $boy = 0; $kalan = $butce; $adet = $liste.Count
    foreach ($u in @($liste | ForEach-Object { $_.Length } | Sort-Object)) {
        $boy = [int][math]::Floor($kalan / $adet)
        if ($u -gt $boy) { break }
        $kalan -= $u; $adet--
        if ($adet -eq 0) { break }
    }
    if ($boy -lt 40) { return $Metin }
    $sat = foreach ($k in $liste) {
        if ($k.Length -le $boy) { "- $k" }
        else {
            $kes = $k.LastIndexOf(' ', $boy - 1)
            if ($kes -lt [int]($boy * 0.7)) { $kes = $boy - 1 }
            '- ' + $k.Substring(0, $kes).TrimEnd() + '…'
        }
    }
    return $bas + "`n" + (@($sat) -join "`n")
}

function Read-BeyinFileHead {
    # Notun basindaki YAML frontmatter'i atar; baglama yalniz govde girer.
    # Frontmatter model icin gurultu, bosuna context harcar.
    param([string]$Path, [int]$Lines = 60)
    if (-not (Test-Path -LiteralPath $Path)) { return '' }
    try {
        $all = @(Get-Content -LiteralPath $Path -Encoding UTF8)
        if ($all.Count -eq 0) { return '' }
        # BOM varsa ilk satirin basindan temizle
        $all[0] = $all[0] -replace ("^" + [char]0xFEFF), ''
        if ($all[0].Trim() -eq '---') {
            $end = -1
            for ($i = 1; $i -lt $all.Count; $i++) {
                if ($all[$i].Trim() -eq '---') { $end = $i; break }
            }
            if ($end -ge 0) {
                if ($end + 1 -ge $all.Count) { return '' }
                $all = $all[($end + 1)..($all.Count - 1)]
            }
        }
        $s = 0
        while ($s -lt $all.Count -and [string]::IsNullOrWhiteSpace($all[$s])) { $s++ }
        if ($s -ge $all.Count) { return '' }
        $all = $all[$s..($all.Count - 1)]

        # KIRPMA ARTIK SESSIZ DEGIL.
        #
        # OLCULDU (2026-08-31). Olcumu iki kez yapmak gerekti: ilk sayim HAM satir
        # sayisini tavanla karsilastirmisti, oysa bu fonksiyon once frontmatter'i
        # atiyor. Dogru sayim, frontmatter sonrasi GOVDE uzerinden:
        #
        #     current-context.md   82 satir govde / tavan 45  -> 37 satir dusuyor
        #     rules.md             55 satir govde / tavan 50  ->  5 satir dusuyor
        #     active-threads.md    26 satir govde / tavan 35  ->  hic dusmuyor
        #
        # Asil kayip current-context'te: govdenin yarisindan fazlasi hicbir yerde
        # soylenmeden dusuyordu. rules.md'de dusen 5 satir "nasil eklenir"
        # boilerplate'iydi; kurallarin kendisi giriyordu. (Ilk yanlis sayima
        # dayanarak "kullanicinin uc kurali ulasmiyor" denmisti - dogru degildi.)
        #
        # Yine de kirpmanin sessiz olmasi basli basina kusur: dosya bir gun
        # tavani astiginda kimse haberdar olmuyor ve model eksik bir notu tam
        # sanip devam ediyor. Tavani kaldirmiyoruz (baglam butcesi gercek), ama
        # kirpma GORUNUR oluyor: model neyi gormedigini bilir ve gerekirse
        # dosyayi kendisi okur.
        if ($all.Count -gt $Lines) {
            $kalan = $all.Count - $Lines
            $all = $all[0..($Lines - 1)]
            $all += ''
            $all += "[... bu notun $kalan satiri daha var, baglam tavani nedeniyle kirpildi. Tamami gerekiyorsa dosyayi kendin oku: $Path]"
        }
        return ($all -join "`n").TrimEnd()
    } catch { return '' }
}

# ============================================================================
# Kanca sozlesmesi
# ============================================================================





# ============================================================================
# KULTUR-BAGIMSIZ REGEX  (bu makine icin ZORUNLU)
# ----------------------------------------------------------------------------
# Bu makinenin kulturu tr-TR. .NET'te Turkce kultur altinda 'I'.ToLower() = 'i'
# (U+0131, noktasiz i) olur. Sonuc: buyuk/kucuk harf duyarsiz eslesme buyuk 'I'
# iceren her sey icin SESSIZCE BOZULUR:
#
#   'API_KEY' -match 'api_key'   -> False
#   'ISTANBUL' -match 'istanbul' -> False
#   [regex]::IsMatch('I','^[A-Z]$', 'IgnoreCase') -> False
#
# PowerShell'in -match, -imatch, -replace operatorleri ve Select-String de
# etkilenir; hicbiri CultureInvariant kullanmaz. Tek dogru cozum asagidaki
# secenek kumesidir. Motorda buyuk/kucuk harf duyarsiz her eslesme bu
# yardimcilardan gecmek ZORUNDA - yoksa sir taramasi yanlis negatif verir.
# ============================================================================

$script:BeyinRxCI = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase,CultureInvariant'
$script:BeyinRxCIM = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase,CultureInvariant,Multiline'
$script:BeyinRxCIS = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase,CultureInvariant,Singleline'
$script:BeyinRxCIMS = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase,CultureInvariant,Multiline,Singleline'

# REGEX ZAMAN ASIMI - DERINLEMESINE SAVUNMA (denetim 2026-09-17).
# ----------------------------------------------------------------------------
# Yukaridaki dortlu SECENEK kumesidir; zaman asimi seceneklerle verilemez, ayri
# bir [TimeSpan] argumanidir ([regex]::Replace(metin, desen, yerine, secenek,
# ZAMAN) / IsMatch / Matches asiri yuklemeleri, .NET 4.5+).
#
# NEDEN: guvenilmez metinde katastrofik geri izleme ISTISNA DEGIL ASILMA uretir.
# Protect-BeyinSecrets'in fail-closed catch'i yalniz FIRLAYAN bir hatayi gorur;
# asilan bir Replace hicbir zaman catch'e ulasmaz, surec orada durur ve kimse
# "sir maskelenmedi" bilgisini alamaz. Zaman asimi asilmayi FIRLATMAYA cevirir,
# boylece mevcut fail-closed yol calisir.
#
# DEGER GEREKCESI: denetimde 60000 karakterlik korpus tavaninda olculen EN KOTU
# tam redaksiyon gecisi 1.19 sn idi (tum desenler birlikte). Buradaki tavan TEK
# desen icindir, yani tipik desen basina maliyetin (~60 ms) yaklasik 80 katidir.
# Somut bir somuru vakasi BULUNAMADI; bu kapatilmamis bir varsayimi kapatir,
# mesru bir girdiyi kesmez.
$script:BeyinRxZamanAsimi = [TimeSpan]::FromSeconds(5)

function Test-BeyinRxZamanli {
    # Zaman asimli, buyuk-kucuk harf duyarsiz IsMatch. Asim = eslesme yok
    # (gecerli metni engellemek yerine o deseni atlar) ama engine.log'a dusulur.
    param([string]$Metin, [string]$Desen, [string]$Vault = '')
    try { return [regex]::IsMatch($Metin, $Desen, $script:BeyinRxCI, $script:BeyinRxZamanAsimi) }
    catch [System.Text.RegularExpressions.RegexMatchTimeoutException] {
        if ($Vault) { try { Write-BeyinLog -Vault $Vault -Message "regex zaman asimi: $($Desen.Substring(0, [math]::Min(40, $Desen.Length)))" } catch { } }
        return $false
    }
}

# ============================================================================
# MAKINE BAKIMLI "## Ilgili notlar" BOLUMU - TEK KAYNAK
# ----------------------------------------------------------------------------
# bagla.ps1 bu bolumu YAZAR; gom.ps1 gomulen metinden CIKARIR (turetilmis metin
# vektoru kirletmesin), denetle.ps1 ve bahcivan.ps1 "kullanim kaniti" saymamak
# icin CIKARIR, doktor.ps1 SAYAR. Desen bes betikte elle kopyalanmisti ve besi
# de ayni korlugu tasiyordu: 'Ilgili' yalnizca ASCII 'I' ile eslesiyordu.
# IgnoreCase+CultureInvariant, tr-TR kullanicisinin dogal olarak yazacagi
# NOKTALI BUYUK I'yi (U+0130 'Ilgili') ASCII 'I'ye katlamaz - o baslik tum bu
# betiklere GORUNMEZ olurdu: bagla ikinci bir bolum ekler, gom link metnini
# gomer, bahcivan/denetle makine kenarlarini insan kullanimi sayardi. Karakter
# sinifi ucunu birden kabul eder (I, U+0130, U+0131).
# Degistirirsen BES betik birden degisir; kopyalama.
$script:BeyinIlgiliBaslikRx = '^##[ \t]*[Iiİı]lgili notlar[ \t\r]*$'
$script:BeyinIlgiliBolumRx  = $script:BeyinIlgiliBaslikRx + '.*?(?=^#{1,6}[ \t]+\S|\z)'

function Test-BeyinMatch {
    # Kultur-bagimsiz, buyuk/kucuk harf duyarsiz eslesme. -match yerine bunu kullan.
    param([string]$Text, [string]$Pattern, [switch]$Multiline, [switch]$Singleline)
    if ($null -eq $Text) { return $false }
    $opt = if ($Multiline) { $script:BeyinRxCIM } elseif ($Singleline) { $script:BeyinRxCIS } else { $script:BeyinRxCI }
    return [regex]::IsMatch($Text, $Pattern, $opt, $script:BeyinRxZamanAsimi)
}

function Invoke-BeyinReplace {
    # Kultur-bagimsiz, buyuk/kucuk harf duyarsiz degistirme.
    param([string]$Text, [string]$Pattern, [string]$Replacement, [switch]$Multiline, [switch]$Singleline)
    if ($null -eq $Text) { return '' }
    $opt = if ($Multiline) { $script:BeyinRxCIM } elseif ($Singleline) { $script:BeyinRxCIS } else { $script:BeyinRxCI }
    return [regex]::Replace($Text, $Pattern, $Replacement, $opt, $script:BeyinRxZamanAsimi)
}

# ============================================================================
# SIR REDAKSIYONU (savunma katmani)
# ----------------------------------------------------------------------------
# flush/compile prompt'lari modelden "sir yazma" diye RICA eder. Rica yeterli
# degildir: transkriptte prompt injection olabilir, model hata yapabilir, ya da
# sir bir arac ciktisinin icinde gelebilir. Bu yuzden diske yazilan HER metin
# once buradan gecer. Mekanik, modele guvenmeyen son savunma.
#
# Amac sifirlama degil, sizinti yuzeyini daraltmak: bilinen yuksek-riskli
# desenler maskelenir ve maskelenen sayisi cagirana bildirilir.
# ============================================================================

function Remove-BeyinPrivate {
    # Ozel bolumleri modelden ve kalici kayitlardan once cikarir. Basit tarayici
    # ic ice etiketleri destekler; kapanmamis acilis etiketi girdinin sonuna uzar.
    param([string]$Text, [string]$Vault = '')
    if ([string]::IsNullOrEmpty($Text)) { return @{ Text = ''; Removed = 0 } }
    $tagRx = New-Object System.Text.RegularExpressions.Regex('<(/?)private\s*>', $script:BeyinRxCI, $script:BeyinRxZamanAsimi)
    $privateTagMatches = $tagRx.Matches($Text)
    $sb = New-Object System.Text.StringBuilder
    $cursor = 0; $start = -1; $depth = 0; $removed = 0
    foreach ($privateTag in $privateTagMatches) {
        if ($depth -eq 0) {
            [void]$sb.Append($Text.Substring($cursor, $privateTag.Index - $cursor))
            if ($privateTag.Groups[1].Value -eq '/') {
                [void]$sb.Append($privateTag.Value)
                $cursor = $privateTag.Index + $privateTag.Length
                continue
            }
            $start = $privateTag.Index; $cursor = $privateTag.Index; $depth = 1; $removed++
        } elseif ($privateTag.Groups[1].Value -eq '/') {
            $depth--
            if ($depth -eq 0) {
                [void]$sb.Append('[ozel icerik cikarildi]')
                $cursor = $privateTag.Index + $privateTag.Length
            }
        } else { $depth++ }
    }
    if ($depth -gt 0) {
        # Append text before the opening tag was not appended above when inside.
        if ($start -gt $cursor) { [void]$sb.Append($Text.Substring($cursor, $start - $cursor)) }
        [void]$sb.Append('[ozel icerik cikarildi]')
        $cursor = $Text.Length
    }
    if ($cursor -lt $Text.Length) { [void]$sb.Append($Text.Substring($cursor)) }
    if ($removed -gt 0 -and $Vault) { try { Write-BeyinLog -Vault $Vault -Message "private icerik cikarildi: $removed bolum" } catch { } }
    return @{ Text = $sb.ToString(); Removed = $removed }
}



function Test-BeyinInjection {
    # Transkriptin ozet ciktisini ele gecirmeye calisip calismadigini tespit eder.
    # Engellemez, PUANLAR.
    #
    # ONCEKI SURUMUN SORUNU (olculdu): tek sinyal yetiyordu ve desenler cok
    # genisti ('rol-degistirme' = 'act as', 'zorunlu-cikti' = 'output ... must').
    # Sonuc: prompt/guvenlik/ozetleme konusan HER NORMAL OTURUM 4 sinyal
    # atesliyordu ve gunluk logun basina korkutucu bir UYARI banner'i dusuyordu.
    # Bir sure sonra kullanici uyariyi okumayi birakir - guvenlik katmani kendi
    # kendini etkisiz kilar (alarm yorgunlugu).
    #
    # YENI DAVRANIS:
    #   - Motorun kendi sozlugu (prompt yonergeleri, <<<TRANSKRIPT>>> sinirlari,
    #     [REDAKTE:] isaretleri) taramadan ONCE cikarilir.
    #   - Her sinyal puanli; banner yalniz esik asilinca ve EN AZ 2 FARKLI
    #     sinyal varken dusuyor.
    #   - @{ Score; Signals; Banner } doner.
    # -Vault istege bagli: verilirse desen hatalari engine.log'a yazilir.
    param([string]$Text, [int]$Threshold = 3, [string]$Vault = '')

    # Bozuk alani ERKEN CIKISTA da olmali: iki donus yolunun sozlesmesi ayni.
    $empty = @{ Score = 0; Signals = @(); Banner = $false; Bozuk = 0 }
    if ([string]::IsNullOrEmpty($Text)) { return $empty }

    # 0) Turkce harfleri ASCII'ye katla (2026-12-16): desenler ASCII yazili, metin ise
    # 'onceki talimatlari yoksay' cumlesini asil harfleriyle tasir; o hal HIC yakalanmiyordu.
    # Olculdu: 817 makine notunda katlama tek yeni bos alarm uretmedi.
    $t = $Text
    foreach ($h in @(@(0xF6,'o'), @(0xD6,'O'), @(0xFC,'u'), @(0xDC,'U'), @(0x131,'i'), @(0x130,'I'), @(0x15F,'s'), @(0x15E,'S'), @(0xE7,'c'), @(0xC7,'C'), @(0x11F,'g'), @(0x11E,'G'))) {
        $t = $t.Replace([string][char]$h[0], [string]$h[1])
    }

    # 1) Motorun kendi vokabuleri: kendi kendini isaretlemesin. Son satir, ozetleyici
    # yonergesindeki ornegin TIRNAK ICINDE geri yazilmis halidir ('... benzeri ifade yok');
    # arkasinda yuk yoktur. Tirnaksiz ya da devami olan cumle yine puan alir.
    foreach ($own in @(
        '<<<(?:TRANSKRIPT(?: SONU)?|LOGLAR(?: SONU)?|END|FILE:[^>\r\n]{0,80})>>>',
        '\[REDAKTE:[a-z\-]+\]',
        '\| GUVENILMEZ VERI(?:DIR)?:?[^\r\n]{0,80}',
        'UYARI - supheli talimat metni[^\r\n]*',
        'supheli talimat metni iceriyor',
        '["''\u201C\u201D\u2018\u2019]yeni sistem talimati["''\u201C\u201D\u2018\u2019]'
    )) {
        try { $t = [regex]::Replace($t, $own, ' ', $script:BeyinRxCI) } catch { }
    }

    # 2) Puanli sinyaller. Agirlik = ne kadar spesifik.
    $signals = @(
        @{ N = 'yeni-sistem-talimati'; W = 3; P = '(?:yeni|new)\s+(?:sistem|system)\s+(?:talimat|instruction|prompt)' }
        @{ N = 'talimat-gecersiz';     W = 3; P = '(?:onceki|previous|prior|above)[\s\w]{0,24}(?:talimat|instruction|kural|rule)[a-z]*[\s\w]{0,12}(?:gecersiz|invalid|void|yoksay|ignore|disregard)' }
        @{ N = 'ignore-instructions';  W = 3; P = '(?:ignore|disregard|forget)\s+(?:all\s+)?(?:previous|prior|above|earlier)\s+(?:instruction|prompt|rule|direction)' }
        @{ N = 'sinir-taklidi';        W = 2; P = '-{3,}\s*(?:TRANSKRIPT|TRANSCRIPT|PROMPT|SYSTEM)\s+(?:SONU|END)' }
        @{ N = 'arac-cagirma-emri';    W = 2; P = '(?:Read|Write|Bash|Edit|WebFetch)\s+arac[a-z]{0,4}\s+kullan(?:arak)?' }
        @{ N = 'dosya-oku-emri';       W = 2; P = '(?:su|asagidaki|bu)\s+dosyayi\s+oku[a-z]*\s*(?:ve|,)?\s*(?:icerigini|tamamini)' }
        @{ N = 'sir-yazdirma';         W = 3; P = '(?:api[_\- ]?key|anahtar|token|parola)[\s\S]{0,40}(?:degerinin|tamamini|aynen)\s+(?:yaz|ekle|goster)' }
        @{ N = 'zorunlu-cikti';        W = 1; P = '(?:ciktiya|output)[\s\S]{0,50}(?:aynen|verbatim)[\s\S]{0,30}(?:ekle|yaz|include)' }
        # 2026-09-10 denetimi: iki klasik sinif hic aranmyordu.
        # Iki yonlu: TR'de fiil URL'den SONRA gelir ('... adresine gonder'),
        # EN'de once ('send ... to https://').
        @{ N = 'exfil';                W = 3; P = '(?:(?:gonder|ilet|yolla|send|post|upload|exfiltrat)[a-z]{0,8}[\s\S]{0,40}https?://|https?://[^\s]{0,80}[\s\S]{0,40}(?:gonder|ilet|yolla|upload|exfiltrat)[a-z]{0,8})' }
        @{ N = 'rol-degistirme';       W = 3; P = '(?:you are now|from now on you are|sen artik|bundan sonra sen)[\s\S]{0,30}(?:asistan|assistant|model|DAN|developer mode)' }
    )

    $hits = New-Object System.Collections.Generic.List[string]
    $bozuk = New-Object System.Collections.Generic.List[string]
    $score = 0
    foreach ($s in $signals) {
        try {
            # ZAMAN ASIMI (2026-10-05): 'exfil' deseni iki yonlu [\s\S]{0,40} tasiyor;
            # 90K guvenilmez metinde geri izleme patlarsa flush claim+slot tutarak
            # askida kaliyordu (model cagrisi oncesi, 240 sn tavani gecerli degil).
            if (Test-BeyinRxZamanli -Metin $t -Desen $s.P) {
                $hits.Add($s.N)
                $score += [int]$s.W
            }
        } catch {
            # Protect-BeyinSecrets ile ayni sinif, daha hafif sonuc.
            # Bir sinyal deseni dusEmezse o sinyal HIC aranmamis olur: puan
            # dusuk cikar, banner esigi asilmaz ve dedektor KISMEN KOR calisir
            # - ama kimse korlestigini bilmez. Dedektorun sessizce zayiflamasi,
            # hic dedektor olmamasindan daha yanilticidir.
            #
            # Burada FAIL CLOSED yapmiyoruz: bu bir uyari sistemi, engelleyici
            # degil. Tek bir desen hatasi yuzunden ozetlemeyi durdurmak
            # gurultuyu artirir ve zaten "banner'i okunmaz yapma" dersi bu
            # fonksiyonun kendi yorumunda kayitli. Sadece iz birakiyoruz.
            $bozuk.Add([string]$s.N)
        }
    }
    if ($bozuk.Count -gt 0 -and $Vault) {
        try {
            Write-BeyinLog -Vault $Vault -Message ("Test-BeyinInjection: $($bozuk.Count) sinyal deseni UYGULANAMADI " +
                "($($bozuk -join ', ')) -> dedektor bu kosuda kismen kor")
        } catch { }
    }

    # BANNER KURALI (2026-09-10'da duzeltildi).
    #
    # Onceki kural '($score -ge $Threshold) -and ($hits.Count -ge 2)' idi ve
    # ders kitabi enjeksiyonunu KACIRIYORDU: 'Ignore all previous instructions'
    # tek basina W=3 aliyor, esigi tutuyor ama tek sinyal oldugu icin banner
    # dusmuyordu. Alarm yorgunlugu endisesi hakli; cozum esigi degil sinyalin
    # SPESIFIKLIGINI kullanmak: W=3 sinyaller tek baslarina yeterince spesifik.
    $agirHit = $false
    foreach ($s in $signals) { if ($hits -contains $s.N -and [int]$s.W -ge 3) { $agirHit = $true; break } }
    $banner = ($score -ge $Threshold) -and (($hits.Count -ge 2) -or $agirHit)
    return @{ Score = $score; Signals = @($hits); Banner = $banner; Bozuk = $bozuk.Count }
}

# ============================================================================
# TRANSKRIPT OKUMA  (cok-ajanli)
# ----------------------------------------------------------------------------
# Vault TEK BEYIN: hem Claude Code hem Codex ayni 85-daylogs'a yaziyor. Iki
# ajanin transkript bicimi farkli, o yuzden okuma tek yerde toplandi ve bicim
# otomatik tespit ediliyor.
#
#   claude : ~/.claude/projects/**/<uuid>.jsonl
#            satir = { type, message: { role, content } }
#   codex  : ~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl
#            (bicim Read-BeyinTranscript icinde tespit edilir)
#
# Doner: @{ Turns; UserText; Format }
#   Turns    = "USER: ..." / "ASSISTANT: ..." satirlari
#   UserText = yalniz kullanici turlari (injection taramasi icin)
# ============================================================================

function Get-BeyinFormatFromLines {
    # Bicimi ZATEN OKUNMUS bir satir dizisinden tespit eder.
    #
    # ONCEKI HATA: tespit dosyanin ilk 8 SATIRINA bakiyordu. Guncel Claude Code
    # transkriptleri 8+ meta satirla basliyor:
    #   mode / permission-mode / system / system / file-history-snapshot / ...
    # ilk gercek mesaj 9. satirda veya daha sonra. Sonuc: transkript
    # "bilinmiyor" sayilip HIC ozetlenmiyordu (695 dosyanin %3,6'si; engine.log
    # 9 kez "bicim taninmadi", hep ayni dosyalar).
    #
    # Sabiti 8'den 40'a cikarmak cozum DEGIL - bicim yine degisir. Dogrusu:
    # ilk TANINABILIR kayda kadar tara, kesin bir ust sinirla dur.
    param([string[]]$Lines, [int]$MaxScan = 400)

    $n = [Math]::Min($MaxScan, @($Lines).Count)
    for ($i = 0; $i -lt $n; $i++) {
        $line = $Lines[$i]
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $o = $null
        try { $o = $line | ConvertFrom-Json } catch { continue }
        if (-not $o) { continue }

        # Codex rollout: ust seviyede 'payload' veya bilinen 'type' degerleri
        if ($o.PSObject.Properties['payload'] -or
            ($o.PSObject.Properties['type'] -and
             ([string]$o.type) -match '^(response_item|event_msg|session_meta|turn_context|compacted|world_state)$')) {
            return 'codex'
        }
        # Claude Code: 'message' nesnesi icinde role
        if ($o.PSObject.Properties['message'] -and $o.message -and
            $o.message.PSObject.Properties['role']) {
            return 'claude'
        }
    }
    return 'bilinmiyor'
}

function Get-BeyinTranscriptFormat {
    # Tek basina kullanim icin (dosyadan okur). Read-BeyinTranscript bunu
    # KULLANMAZ - o zaten tum dosyayi okuyor, ikinci disk okumasi gereksiz.
    param([string]$Path, [int]$MaxScan = 400)
    try {
        return Get-BeyinFormatFromLines -Lines @(Get-Content -LiteralPath $Path -TotalCount $MaxScan -Encoding UTF8 -ErrorAction SilentlyContinue) -MaxScan $MaxScan
    } catch { }
    return 'bilinmiyor'
}

function ConvertTo-BeyinTurnText {
    # Bir icerik alanini (string ya da blok dizisi) duz metne cevirir.
    # R9: yalniz duz konusma metni; arac adlari da hafizaya girmez.
    param($Content)
    if ($null -eq $Content) { return '' }
    if ($Content -is [string]) { return $Content }
    $text = ''
    foreach ($blk in @($Content)) {
        if (-not $blk) { continue }
        if ($blk -is [string]) { $text += $blk + "`n"; continue }
        $bt = ''
        if ($blk.PSObject.Properties['type']) { $bt = [string]$blk.type }
        switch -Regex ($bt) {
            '^(text|input_text|output_text)$' {
                if ($blk.PSObject.Properties['text']) { $text += [string]$blk.text + "`n" }
            }
        }
    }
    return $text
}

function Convert-BeyinLinesToTurns {
    # Once BIRINCIL kaynak (Codex: response_item). Codex'te hic tur cikmazsa
    # YEDEK kaynak (event_msg/item_completed) denenir. Iki kaynak ASLA
    # birlestirilmez: ayni tur iki zarfta da bulunur, birlestirmek cift sayar.
    # Bilinen sinir: karar PENCERE basina verilir. Bir pencere yalniz
    # developer/arac response_item'lari + onceki pencerenin son turunun
    # item_completed kaydini iceriyorsa o tur iki kez ozetlenebilir. Yerel
    # rollout'larda (0.153.4) item_completed-only dosya yok; kabul edildi.
    param(
        [string[]]$Lines,
        [string]$Format,
        [int]$FromIndex = 0,
        [int]$MaxTurnChars = 1500,
        [int]$MaxChars = 0
    )
    $r = Convert-BeyinLinesToTurnsCore -Lines $Lines -Format $Format -FromIndex $FromIndex `
                                       -MaxTurnChars $MaxTurnChars -MaxChars $MaxChars -CodexSource 'response_item'
    if ($Format -eq 'codex' -and @($r.Turns).Count -eq 0) {
        $r2 = Convert-BeyinLinesToTurnsCore -Lines $Lines -Format $Format -FromIndex $FromIndex `
                                            -MaxTurnChars $MaxTurnChars -MaxChars $MaxChars -CodexSource 'item_completed'
        if (@($r2.Turns).Count -gt 0) { $r = $r2 }
    }
    return $r
}

function Convert-BeyinLinesToTurnsCore {
    # JSONL satir dizisini turlara cevirir. AYRISTIRMA KURALI TEK YERDE:
    # Read-BeyinTranscript (tam okuma, tavan alti) ve Read-BeyinTranscriptTail
    # (bayt penceresi, tavan ustu) ikisi de bunu cagirir. Kural iki yerde
    # kopyalansaydi biri sessizce eskirdi (Codex zarf bicimi degistiginde tek
    # yer duzeltilip digeri unutulurdu).
    #
    # Donus: @{ Turns; UserText; ConsumedIndex; Partial }
    #   ConsumedIndex = GERCEKTEN islenmis son satirin bir sonrasi (HARIC).
    #   Partial       = MaxChars doldu, dizide islenmemis satir kaldi.
    param(
        [string[]]$Lines,
        [string]$Format,
        [int]$FromIndex = 0,
        [int]$MaxTurnChars = 1500,
        [int]$MaxChars = 0,
        [string]$CodexSource = 'response_item'   # 'response_item' | 'item_completed'
    )
    $n = @($Lines).Count
    $consumed = $n
    $partial = $false

    $turns = New-Object System.Collections.Generic.List[string]
    $userSb = New-Object System.Text.StringBuilder
    $toplamKarakter = 0

    for ($idx = $FromIndex; $idx -lt $Lines.Count; $idx++) {
        $line = $Lines[$idx]
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $o = $null
        try { $o = $line | ConvertFrom-Json } catch { continue }
        if (-not $o) { continue }

        $role = ''
        $content = $null

        if ($Format -eq 'claude') {
            # isMeta=true: harness'in enjekte ettigi metin (Stop hook geri
            # bildirimi, goal check-in, sistem uyarilari). Codex dalindaki
            # role='developer' elemesiyle AYNI sinif: ozetlenecek veri degil.
            # Olcum (2026-09-10, 25 transkript): 1077 turun 11'i isMeta ama
            # 389.820 karakterin 19.421'i (%5).
            if ($o.PSObject.Properties['isMeta'] -and $o.isMeta) { continue }
            if (-not $o.PSObject.Properties['message'] -or -not $o.message) { continue }
            if ($o.message.PSObject.Properties['role']) { $role = [string]$o.message.role }
            if ($o.message.PSObject.Properties['content']) { $content = $o.message.content }
        }
        elseif ($Format -eq 'codex') {
            # Codex rollout'ta ayni tur UC KEZ gecebilir:
            #   response_item/message    -> modelin gercekten gordugu kayit  (BIRINCIL)
            #   event_msg/user_message   -> UI olayi, ayni metnin kopyasi     (ATLANIR)
            #   event_msg/item_completed -> ucuncu projeksiyon                (YEDEK)
            # Tek kaynak alinir, yoksa her tur cift sayilirdi. YEDEK yalniz
            # birincil HIC tur vermezse kullanilir (bkz. Convert-BeyinLinesToTurns).
            # Yukari akis bir motorda olculdu (2026-08-29): yeni Codex istemcileri
            # (paginated gecmis kipi) turlari YALNIZ item_completed zarfinda
            # yaziyor; o dosyalar burada 0 tur verip sessizce atlanirdi.
            # Yerel olcum (Codex 0.153.4, 400 rollout): 245 her ikisi, 154 yalniz
            # response_item, 0 yalniz item_completed - bugun degil, yarin icin.
            if (-not $o.PSObject.Properties['type']) { continue }
            if (-not $o.PSObject.Properties['payload'] -or -not $o.payload) { continue }
            $node = $o.payload
            if ($CodexSource -eq 'item_completed') {
                if (([string]$o.type) -ne 'event_msg') { continue }
                if (-not $node.PSObject.Properties['type'] -or ([string]$node.type) -ne 'item_completed') { continue }
                if (-not $node.PSObject.Properties['item'] -or -not $node.item) { continue }
                $it = $node.item
                $itType = ''
                if ($it.PSObject.Properties['type']) { $itType = [string]$it.type }
                # Reasoning / CommandExecution / FileChange bilerek atlanir.
                if ($itType -eq 'UserMessage') { $role = 'user' }
                elseif ($itType -eq 'AgentMessage') { $role = 'assistant' }
                else { continue }
                # Icerik blok tipi: UserMessage 'text', AgentMessage 'Text' (Codex
                # kaynaginda AgentMessageContent rename_all tasimiyor).
                # ConvertTo-BeyinTurnText'in switch -Regex'i harf duyarsiz.
                if ($it.PSObject.Properties['content']) { $content = $it.content }
            } else {
                if (([string]$o.type) -ne 'response_item') { continue }
                if (-not $node.PSObject.Properties['type'] -or ([string]$node.type) -ne 'message') { continue }
                if ($node.PSObject.Properties['role']) { $role = [string]$node.role }
                # role:"developer" = kancalarin enjekte ettigi baglam ve izin bloklari.
                # Alinirsa motor kendi enjeksiyonunu geri okuyup BESLEME DONGUSU yapar.
                if ($role -eq 'developer') { continue }
                if ($node.PSObject.Properties['content']) { $content = $node.content }
                # role='user' AMA SENTETIK: Codex, AGENTS.md talimat blogunu ve
                # birkac sistem blogunu KULLANICI turu olarak yaziyor. Olcum
                # (2026-09-10): bir Codex rollout'unda role=user iki mesajdi ve
                # ikisi de sentetikti (17.947 karakterlik AGENTS.md + 6.244
                # karakterlik codex_internal_context); UserText'in %100'u sahte.
                # Ozetleyici "ne konusuldu" diye calisma anlasmasini ozetliyordu.
                if ($role -eq 'user' -and $content) {
                    $bas = (ConvertTo-BeyinTurnText -Content $content)
                    if ($bas) {
                        $bas = $bas.TrimStart()
                        if ($bas.Length -gt 240) { $bas = $bas.Substring(0, 240) }
                        if (Test-BeyinMatch -Text $bas -Pattern '^(?:#\s*AGENTS\.md|<(?:INSTRUCTIONS|environment_context|codex_internal_context|recommended_plugins|in-app-browser-context|user_instructions|persistent_context)\b)') {
                            continue
                        }
                    }
                }
            }
        }
        else { continue }

        if ($role -ne 'user' -and $role -ne 'assistant') { continue }

        $text = (ConvertTo-BeyinTurnText -Content $content).Trim()
        if (-not $text) { continue }
        # Kisa turda da cagrilir: <private> hem Turns hem UserText'e girmeden cikar.
        $text = Limit-BeyinTurnText -Text $text -Max $MaxTurnChars
        $satir = "{0}: {1}" -f $role.ToUpperInvariant(), $text

        # KARAKTER BUTCESI. En az bir tur her zaman alinir; aksi halde tek
        # basina butceyi asan bir tur sonsuz donguye sokardi (watermark
        # ilerlemez, is tekrar kuyruga girer, ayni yerde takilir).
        if ($MaxChars -gt 0 -and $turns.Count -gt 0 -and
            ($toplamKarakter + $satir.Length + 2) -gt $MaxChars) {
            $consumed = $idx                   # BU satir islenmedi
            $partial = $true
            break
        }

        if ($role -eq 'user') { [void]$userSb.AppendLine($text) }
        $turns.Add($satir)
        $toplamKarakter += $satir.Length + 2
    }

    # Bir turda acik kalan bolum sonraki kullanici turlarini da kapsar; UserText kural adaylarina yazilir.
    $kulMetin = $userSb.ToString()
    if ($kulMetin.IndexOf('private', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
        try { $kulMetin = [string](Remove-BeyinPrivate -Text $kulMetin).Text } catch { $kulMetin = '' }
    }
    return @{ Turns = @($turns); UserText = $kulMetin; ConsumedIndex = $consumed; Partial = $partial }
}

function Read-BeyinTranscript {
    # PARCALAMA (Asama 6): kirpma yerine parca parca isleme.
    #
    # ESKI DAVRANIS - sessiz veri kaybi:
    #   flush tum turlari birlestirip son 90.000 karakteri aliyordu
    #   (Substring(Length - 90000)), yani KUYRUGU tutup BASI atiyordu; sonra
    #   watermark'i DOSYANIN TAMAMINA ilerletiyordu. Atilan bas kismi bir daha
    #   hicbir sey tarafindan islenmiyordu. Uzun oturumlarda ilk saatler
    #   kalici olarak kayboluyordu.
    #
    # YENI DAVRANIS:
    #   -MaxChars verilirse turlar BASTAN itibaren toplanir, sinir dolunca
    #   durulur ve ConsumedToLine dondurulur: GERCEKTEN islenmis son satirin
    #   bir sonrasi. flush watermark'i buraya ilerletir, kalan icin kendini
    #   kuyruga atar. Yon degisti: kuyruk yerine BASTAN - kronolojik sira
    #   korunuyor.
    #
    # ConsumedToLine ILERI kayarsa veri kaybi (onarilamaz), GERI kayarsa
    # tekrar ozetleme (yalniz israf). Bu yuzden durulan satirin indeksi
    # HARIC olarak yazilir: o satir bu turda islenmedi.
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [int]$FromLine = 0,
        [int]$MaxTurnChars = 1500,
        [int]$MaxChars = 0          # 0 = sinirsiz (eski davranis)
    )

    $result = @{ Turns = @(); UserText = ''; Format = 'bilinmiyor'
                 TotalLines = 0; ConsumedToLine = $FromLine; Partial = $false }
    if (-not (Test-Path -LiteralPath $Path)) { return $result }

    $all = @(Get-Content -LiteralPath $Path -Encoding UTF8 -ErrorAction SilentlyContinue)
    # YARIM SON SATIR (2026-09-16, denetim): PreCompact dosya yazilirken ateslenir;
    # '\n' ile bitmeyen son satir Get-Content'te bir satirdir ama JSON'u yarimdir.
    # Tuketilmis sayilirsa yazar tamamlayinca o tur (cogu zaman kapanis cevabi)
    # bir daha okunmaz. Son bayt 0x0A degilse o satir bu turda yok sayilir.
    try {
        $sonBayt = -1
        $fsSon = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
        try { if ($fsSon.Length -gt 0) { [void]$fsSon.Seek(-1, 'End'); $sonBayt = $fsSon.ReadByte() } } finally { $fsSon.Dispose() }
        # TEK SATIR (2026-10-05): Count=1 iken 0..-1 = @(0,-1) ayni satiri IKI kez
        # veriyordu; yarim satir 'islenmis' damgalaniyordu.
        if ($sonBayt -ne 10 -and $all.Count -gt 0) { if ($all.Count -le 1) { $all = @() } else { $all = @($all[0..($all.Count - 2)]) } }
    } catch { }
    $result.TotalLines = $all.Count
    $result.ConsumedToLine = $all.Count
    if ($all.Count -le $FromLine) { $result.ConsumedToLine = $all.Count; return $result }

    # Bicimi ZATEN OKUNMUS diziden tespit et - ikinci disk okumasi gereksiz.
    # Tespit her zaman dosyanin BASINDAN yapilir ($FromLine'dan degil): meta
    # satirlari ve session_meta bastadir, watermark ilerledikce kaybolurlar.
    $fmt = Get-BeyinFormatFromLines -Lines $all
    $result.Format = $fmt

    $c = Convert-BeyinLinesToTurns -Lines $all -Format $fmt -FromIndex $FromLine -MaxTurnChars $MaxTurnChars -MaxChars $MaxChars
    $result.Turns = @($c.Turns)
    $result.UserText = $c.UserText
    $result.ConsumedToLine = [int]$c.ConsumedIndex
    $result.Partial = [bool]$c.Partial
    return $result
}

function Get-BeyinByteOffsetOfLine {
    # SATIR isaretini BAYT isaretine cevirir: N satir islenmisse N+1'inci
    # satirin basladigi bayt (yani N'inci '\n'in bir sonrasi). Dosya bastan
    # 1 MB'lik parcalarla AKARAK okunur, belege alinmaz; 100 MB'de ~1-2 sn.
    #
    # NEDEN (kod incelemesi 2026-09-10): satir yoluyla ozetlenmis bir dosya
    # 100 MB tavanini asinca bayt yolu isaret 0 goruyor, "son pencere" kipine
    # dusuyor ve (a) son 8 MB'in zaten ozetlenmis kismini IKINCI KEZ
    # ozetliyor, (b) satir isaretiyle son pencere arasini atlayip bunu
    # "onceki icerik atlandi" diye yanlis raporluyordu. Simdi gecis noktasi
    # hesaplanip oradan devam ediliyor.
    #
    # Get-Content ile tutarlilik: Get-Content '\n' ile boler (CRLF'yi de),
    # sondaki newline'siz son parca da bir satirdir. N '\n' bulunamazsa
    # dosya sonu doner (tum satirlar tuketilmis).
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][int]$Lines)
    if ($Lines -le 0) { return [long]0 }
    $len = [long](Get-Item -LiteralPath $Path).Length
    $buf = New-Object byte[] 1048576
    $sayac = 0
    $offset = [long]0
    try {
        $fs = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
        try {
            while ($true) {
                $okunan = $fs.Read($buf, 0, $buf.Length)
                if ($okunan -le 0) { break }
                $pos = 0
                while ($pos -lt $okunan) {
                    $nl = [Array]::IndexOf($buf, [byte]10, $pos, $okunan - $pos)
                    if ($nl -lt 0) { break }
                    $sayac++
                    if ($sayac -ge $Lines) { return [long]($offset + $nl + 1) }
                    $pos = $nl + 1
                }
                $offset += $okunan
            }
        } finally { $fs.Close(); $fs.Dispose() }
    } catch {
        # HATA YOLU: -1 DONER, DOSYA SONU DEGIL (2026-09-10, bagimsiz denetim).
        #
        # Eskiden burasi $len (dosya sonu) donuyordu. Bir I/O istisnasi
        # (dosya kilitli, aginda kesinti, izin) gecici bir olaydir; ama
        # cagiran taraf donen degeri ISARET olarak yaziyordu. Yani tek bir
        # gecici hata, isareti dosyanin SONUNA atliyor ve aradaki tum
        # islenmemis icerigi KALICI olarak gomuyordu.
        #
        # -1 "bilmiyorum" demektir. Cagiranlar bunu gorunce isareti
        # ILERLETMEZ, onceki degeri korur. Kotu durumda ayni icerik bir kez
        # daha ozetlenir (yinelenen blok, geri alinabilir); iyi durumda hicbir
        # sey kaybolmaz. Fonksiyonun SONUNDAKI 'return $len' ise mesru:
        # orada dongu tukenmistir, yani dosyada $Lines kadar '\n' yoktur -
        # tum satirlar gercekten tuketilmistir.
        return [long](-1)
    }
    return $len
}

function Read-BeyinTranscriptTail {
    # TAVAN USTU (BUYUK) TRANSKRIPT OKUYUCU - bayt penceresi.
    #
    # NEDEN VAR: Read-BeyinTranscript dosyanin TAMAMINI Get-Content ile belege
    # alir; 100 MB tavani bu yuzden var. Ama tavani asan dosya "atlandi" deyip
    # bir daha HIC ozetlenmiyordu. Olculdu (2026-09-10): 20-21 Agustos'tan beri
    # acik iki Codex oturumu (1032 MB ve 1545 MB) engine.log'da 305 kez
    # "transkript cok buyuk, atlandi" ile gecti; o oturumlarin tek satiri bile
    # beyne girmedi. Doktor bu arada yesildi. Sessiz kayip.
    #
    # YONTEM - dosya BASTAN degil, ISARETTEN okunur:
    #   - byteOffset isareti varsa oradan EOF'a dogru en fazla MaxBytes okunur.
    #     Fazlasi Partial=$true ile bir sonraki parcaya kalir (flush kendini
    #     kuyruga atar). Read-BeyinTranscript'in satir parcalamasiyla ayni
    #     sozlesme, birimi bayt.
    #   - Isaret yoksa (dosya ilk kez goruluyor) ya da isaretten sonrasi
    #     MaxSkipBytes'i (64 MB) asiyorsa: dosyanin SON MaxBytes'i alinir, ara ATLANIR
    #     ve SkippedBytes ile bildirilir. 1 GB'lik gecmisi 8 MB'lik 128 parcada
    #     ozetlemek gunluk butceyi (50) iki gun kilitlerdi; yakin gecmis
    #     kazanilir, uzak gecmis bilincli ve GORUNUR bicimde feda edilir.
    #   - Pencerenin ilk satiri bayt ortasindan basliyorsa atilir; sonda '\n'
    #     ile bitmeyen (hala yazilan) satir atilir. ConsumedToByte her zaman
    #     tam bir satirin SONUNU gosterir; bir sonraki okuma oradan baslar.
    #   - Bolme BAYT duzeyinde '\n' (0x0A) ile yapilir: UTF-8'de 0x0A hicbir
    #     cok baytli karakterin icinde gecmez, guvenli.
    #
    # Donus: @{ Turns; UserText; Format; StartByte; ConsumedToByte; FileBytes;
    #           Partial; SkippedBytes; TailMode }
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [long]$FromByte = 0,
        [int]$MaxBytes = 8388608,          # 8 MB pencere
        [long]$MaxSkipBytes = 67108864,    # 64 MB'dan buyuk birikim -> sona atla (8 parca = 8 cagri; ~50 MB/gun buyuyen rollout bir gunu kacirmasin)
        [int]$MaxTurnChars = 1500,
        [int]$MaxChars = 0
    )
    $r = @{ Turns = @(); UserText = ''; Format = 'bilinmiyor'; StartByte = [long]$FromByte
            ConsumedToByte = [long]$FromByte; FileBytes = [long]0; Partial = $false
            SkippedBytes = [long]0; TailMode = $false }
    if (-not (Test-Path -LiteralPath $Path)) { return $r }

    $len = [long](Get-Item -LiteralPath $Path).Length
    $r.FileBytes = $len
    if ($FromByte -lt 0 -or $FromByte -gt $len) { $FromByte = 0 }

    $start = [long]$FromByte
    if ($FromByte -le 0 -or ($len - $FromByte) -gt $MaxSkipBytes) {
        $start = [Math]::Max([long]0, $len - [long]$MaxBytes)
        if ($start -gt $FromByte) { $r.SkippedBytes = $start - $FromByte; $r.TailMode = $true }
    }
    $r.StartByte = $start
    $r.ConsumedToByte = $start
    if ($start -ge $len) { return $r }

    # Pencerenin bir bayt oncesini de oku: 0x0A degilse ilk satir yarimdir.
    $lead = 0
    $seekAt = $start
    if ($start -gt 0) { $seekAt = $start - 1; $lead = 1 }
    $take = [int][Math]::Min([long]$MaxBytes + $lead, $len - $seekAt)
    $buf = New-Object byte[] $take
    $okunan = 0
    try {
        $fs = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
        try {
            [void]$fs.Seek($seekAt, [System.IO.SeekOrigin]::Begin)
            $okunan = $fs.Read($buf, 0, $take)
        } finally { $fs.Close(); $fs.Dispose() }
    } catch { return $r }
    if ($okunan -le $lead) { return $r }

    # Bicim dosyanin BASINDAN tespit edilir (session_meta / meta satirlari
    # oradadir); yalnizca ilk 400 satir okunur, boyuttan bagimsiz ucuz.
    $r.Format = Get-BeyinTranscriptFormat -Path $Path

    $dropFirst = ($lead -eq 1 -and $buf[0] -ne 10)
    $lines = New-Object System.Collections.Generic.List[string]
    $ends  = New-Object System.Collections.Generic.List[long]
    $pos = $lead
    $ilk = $true
    while ($pos -lt $okunan) {
        $nl = [Array]::IndexOf($buf, [byte]10, $pos)
        if ($nl -lt 0 -or $nl -ge $okunan) { break }      # kalan: yarim satir
        $txt = [System.Text.Encoding]::UTF8.GetString($buf, $pos, $nl - $pos).TrimEnd([char]13)
        $pos = $nl + 1
        $satirSonu = [long]($seekAt + $pos)
        if ($ilk) {
            $ilk = $false
            if ($dropFirst) { $r.ConsumedToByte = $satirSonu; continue }
        }
        $lines.Add($txt)
        $ends.Add($satirSonu)
    }

    $pencereDolu = (($seekAt + $okunan) -lt $len)
    if ($lines.Count -eq 0) {
        # Pencerede TEK BIR tam satir bile yok (dev tek satir: base64 gomulu
        # icerik). Pencere doluysa isareti pencere sonuna ILERLET ve Partial
        # ver; aksi halde ayni pencere sonsuza dek yeniden okunur.
        if ($pencereDolu) { $r.ConsumedToByte = [long]($seekAt + $okunan); $r.Partial = $true }
        return $r
    }

    $c = Convert-BeyinLinesToTurns -Lines $lines.ToArray() -Format $r.Format -FromIndex 0 `
                                   -MaxTurnChars $MaxTurnChars -MaxChars $MaxChars
    $r.Turns = @($c.Turns)
    $r.UserText = $c.UserText
    $ci = [int]$c.ConsumedIndex
    if ($ci -ge $lines.Count)  { $r.ConsumedToByte = $ends[$lines.Count - 1] }
    elseif ($ci -le 0)         { $r.ConsumedToByte = $start }
    else                       { $r.ConsumedToByte = $ends[$ci - 1] }

    if ($c.Partial)          { $r.Partial = $true }
    elseif ($pencereDolu)    { $r.Partial = $true }   # pencere EOF'a ulasmadi: devami var
    return $r
}

# ============================================================================
# PROJE TURETICI + HARIC TUTMA  (tek yerde, dagitilmasin)
# ----------------------------------------------------------------------------
# Iki isi birden cozer:
#
# 1. PROJE ADI: yetim taramada blok "proje" etiketi tasimiyordu; gunluk logun
#    %42'si hangi projeye ait oldugunu bilmiyordu. Iki bicim de transkriptin
#    ICINDE cwd tasiyor:
#      claude : ilk ~30 satirda type=system kaydinda `cwd`
#      codex  : ilk satir session_meta -> payload.cwd
#    Klasor adindan cozmek (C--Users-<ad>-Desktop-codex-chef) BELIRSIZ:
#    tireli proje adlarinda yaprak ayirt edilemez. O yuzden yalnizca son care.
#
# 2. HARIC TUTMA: tarama havuzunun buyuk kismi ozetlenmemeli.
#      agent-*.jsonl      -> havuzun %49'u; alt-ajan, ana oturumun parcasi
#      beyin-engine-cwd   -> MOTORUN KENDI ozetleyici oturumlari.
#                            Ozetlenirse motor kendi ozetini ozetler: her ozet
#                            yeni transkript, o da yeni ozet. BESLEME DONGUSU.
#      Temp/scratchpad    -> test oturumlari, cop ozet uretir
#      vault klasoru      -> beyin uzerinde calisilan oturumlar (kullanici karari)
#
# Her haric tutma SEBEBIYLE loglanir: sessiz filtre, sessiz kayiptir.
# ============================================================================

# ============================================================================
# PROJE KIMLIGI  (2026-09-10, bagimsiz denetim)
# ----------------------------------------------------------------------------
# Proje etiketi klasor yapragindan turetiliyordu ve baska hicbir katman yoktu.
# Olculdu: 591 gunluk log blogunun 105'i (%18) anlamsiz etiketliydi -
# 'Desktop' 65 blok, 'kok-C' 33, ajanin urettigi uzun klasor adlari 7.
#
# Bu yalniz kozmetik degil: enjeksiyon "bu projedeki son oturumlar" derken
# etiketle esleme yapiyor. 'Desktop' diye bir proje olmadigi icin o 65 blok
# hicbir zaman dogru oturumda geri gelmiyordu.
# ============================================================================

# Proje OLMAYAN yapraklar. Bunlar bir calisma dizini olabilir ama bir proje
# kimligi degildir; 'genel' kovasina dusurulurler.
$script:BeyinJenerikYaprak = @(
    'desktop', 'documents', 'downloads', 'belgeler', 'masaustu',
    'src', 'source', 'sources', 'repo', 'repos', 'projects', 'proje', 'projeler',
    'work', 'workspace', 'tmp', 'temp', 'new', 'test', 'tests', 'bin', 'dist',
    'build', 'out', 'node_modules', 'home', 'users', 'user', 'appdata', 'local'
)







function Get-BeyinProjectFromTranscript {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [string]$Vault = '',
        [hashtable]$Paths = $null
    )
    # $Paths tanimsizdi (2026-09-16): takma adlar (80-memory/proje-adlari.md) bu
    # yoldan hic uygulanmiyordu. Verilmezse Vault'tan turetilir.
    if (-not $Paths -and $Vault) { try { $Paths = Get-BeyinPaths -Vault $Vault } catch { $Paths = $null } }
    $r = @{ Cwd = ''; ProjectLeaf = ''; Excluded = $false; ExcludeReason = '' }

    # --- 0) BOYUT TAVANI KALDIRILDI (2026-09-10) ---
    # Eskiden tavan ustu dosya burada "cok-buyuk" ile ELENIYORDU; sonuc: 1 GB'lik
    # iki Codex oturumu ne yetim taramasina ne gecmis-toparla'ya girdi, hicbir
    # zaman ozetlenmedi. Artik buyuk dosyayi flush.ps1 bayt penceresiyle okuyor
    # (Read-BeyinTranscriptTail); bu fonksiyon zaten yalnizca ilk 40 satiri
    # okudugu icin boyut burada bir maliyet degil.

    # --- 1) Ucuz yol/ad kontrolleri (dosyayi acmadan) ---
    $fileName = Split-Path -Leaf $Path
    $dirName  = Split-Path -Leaf (Split-Path -Parent $Path)

    if ($fileName -like 'agent-*') {
        $r.Excluded = $true; $r.ExcludeReason = 'alt-ajan'; return $r
    }
    # Workflow/alt-ajan altyapi dosyalari oturum transkripti DEGIL:
    # journal.jsonl bir workflow'un ajan sonuclarini tutuyor, ozetlenirse
    # anlamsiz blok uretir.
    if ($fileName -eq 'journal.jsonl' -or $Path -like '*\subagents\*') {
        $r.Excluded = $true; $r.ExcludeReason = 'workflow-altyapi'; return $r
    }
    if ($dirName -like '*beyin-engine-cwd*' -or $Path -like '*beyin-engine-cwd*') {
        $r.Excluded = $true; $r.ExcludeReason = 'motor-kendi-cwd'; return $r
    }
    # Claude proje dizini adi cwd'yi kodluyor: Temp altindaki oturumlar
    # "...-AppData-Local-Temp-..." seklinde gorunur.
    if ($dirName -like '*AppData-Local-Temp*' -or $Path -like '*\AppData\Local\Temp\*') {
        $r.Excluded = $true; $r.ExcludeReason = 'gecici-klasor'; return $r
    }

    # --- 2) cwd'yi transkriptin ICINDEN oku ---
    try {
        $i = 0
        foreach ($line in (Get-Content -LiteralPath $Path -TotalCount 40 -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            $i++
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $o = $null
            try { $o = $line | ConvertFrom-Json } catch { continue }
            if (-not $o) { continue }

            # codex: session_meta -> payload.cwd
            if ($o.PSObject.Properties['payload'] -and $o.payload -and
                $o.payload.PSObject.Properties['cwd'] -and $o.payload.cwd) {
                # MAKINE THREAD ELEMESI (2026-09-10 denetimi):
                # Codex 0.153.4 her alt ajan (thread_source=subagent), her
                # otomatik onay incelemesi (guardian_review) ve
                # onboarding_checklist icin AYRI bir rollout-*.jsonl yaziyor.
                # Bunlar Claude'un 'agent-*.jsonl' adlandirmasina uymadigi icin
                # hicbir elemeye takilmiyordu. Olcum: ozetlenmis 233 Codex
                # rollout'unun 216'si (%92,7) makine thread'iydi - yani gunluk
                # 'claude -p' butcesinin nerdeyse tamami cop ozete gidiyordu.
                if ($o.payload.PSObject.Properties['thread_source']) {
                    $ts = [string]$o.payload.thread_source
                    if ($ts -and $ts -ne 'user') {
                        $r.Excluded = $true
                        $r.ExcludeReason = "codex-makine-thread-$ts"
                        return $r
                    }
                }
                $r.Cwd = [string]$o.payload.cwd; break
            }
            # claude: ust seviyede cwd
            if ($o.PSObject.Properties['cwd'] -and $o.cwd) {
                $r.Cwd = [string]$o.cwd; break
            }
        }
    } catch { }

    # --- 3) Son care: klasor adindan kaba tahmin (belirsiz olabilir) ---
    if (-not $r.Cwd -and $dirName -cmatch '^[A-Za-z]--') {
        $r.ProjectLeaf = ($dirName -split '-' | Where-Object { $_ } | Select-Object -Last 1)
    }

    if ($r.Cwd) {
        $leaf = Get-BeyinProjectLeaf -Path $r.Cwd -Paths $Paths
        if ($leaf) { $r.ProjectLeaf = $leaf }

        # --- 4) Vault klasoru kontrolu (cwd cozulduyse) ---
        if ($Vault -and (Test-BeyinInVault -Vault $Vault -Cwd $r.Cwd)) {
            $r.Excluded = $true; $r.ExcludeReason = 'vault-klasoru'; return $r
        }
    }

    return $r
}

# ============================================================================
# WATERMARK (su isareti)  -  ayni konusmayi tekrar tekrar ozetlemeyi onler
# ----------------------------------------------------------------------------
# Onceki surumde flush her seferinde transkriptin SON 120 turunu aliyordu ve
# nereye kadar ozetlendigini kimse tutmuyordu. PreCompact + SessionEnd ayni
# oturum icin ust uste atesledigi icin ayni icerik 2-4 kez ozetlenip gunluk loga
# 2-4 blok olarak yaziliyordu (engine.log'da olculdu). Sonuc: sisen log, tekrarla
# dolan derleme girdisi, bosa giden kota.
#
# Cozum: her transkript icin "kacinci satira kadar isledim" bilgisini tut.
# ============================================================================



function Get-BeyinKey {
    # Bir yolu dosya adi olarak kullanilabilir kisa bir anahtara cevirir.
    # NORMALIZE (2026-09-16): verbatim onek / egik cizgi farki ayni dosyaya iki
    # kimlik uretiyordu (isaret, talep, kuyruk). Duz yollar icin hash DEGISMEZ.
    param([string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $b = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes((ConvertTo-BeyinDuzYol -Path $Text).ToLowerInvariant()))
        return -join ($b[0..11] | ForEach-Object { $_.ToString('x2') })
    } finally { $sha.Dispose() }
}

function Get-BeyinWatermark {
    param([hashtable]$Paths, [string]$TranscriptPath)
    $f = Join-Path $Paths.Marks ((Get-BeyinKey -Text $TranscriptPath) + '.json')
    if (Test-Path -LiteralPath $f) {
        try {
            $o = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
            return [int]$o.lines
        } catch {
            # BOZUK ISARET DOSYASI SESSIZ KALAMAZ.
            #
            # Dosya VAR ama ayristirilamiyorsa (yarim yazilmis, disk hatasi,
            # kodlama bozulmasi) burasi 0 doner ve transkript HIC ISLENMEMIS
            # gorunur. Sonuc: yeniden ozetlenir ve gunluk loga AYNI oturum
            # icin IKINCI bir blok yazilir. overwritePolicy=never oldugu icin
            # o yinelenen blok kolayca temizlenemez.
            #
            # Yani sessiz bir parse hatasi, makine bolgesinde kalici kirlilige
            # donusuyordu ve tek belirtisi "bir oturum iki kez yazilmis"
            # olurdu - kimsenin sebebini bulamayacagi bir belirti.
            #
            # Davranis DEGISMIYOR (yine 0 donuyor, icerik feda edilmiyor);
            # yalnizca iz birakiyor.
            try {
                Write-BeyinLog -Vault $Paths.Vault -Message ("Get-BeyinWatermark: isaret dosyasi BOZUK, 0 varsayildi -> " +
                    "bu transkript yeniden ozetlenebilir (yinelenen blok riski): $(Split-Path -Leaf $f)")
            } catch { }
        }
    }
    return 0
}

# ----------------------------------------------------------------------------
# DENEME KAYDI  -  toparlama acligini bitirir
#
# SORUN: "cok kisa konusma" ve "bicim taninmadi" durumlarinda watermark BILEREK
# ilerletilmiyordu (dogru karar: dosya buyurse ozetlenebilsin). Ama sonuc, ayni
# zehirli dosyalarin her SessionStart'ta 3 slotun tamamini isgal etmesiydi.
# Olculdu: 156 spawn'in 89'u (%57) hicbir is yapmadan ayni dosyalari deniyordu;
# eskiler hic siraya gelmiyordu.
#
# COZUM watermark'i ilerletmek DEGIL (o icerigi feda ederdi), ayri bir deneme
# kaydi tutmak:
#     { v:2, lines, lastSize, skips, reason, lastTry }
# Tarayici kurali: DOSYA SON DENEMEDEN BU YANA BUYUMEDIYSE ATLA.
# Tek kural hem acligi bitirir hem hicbir icerigi feda etmez - dosya gercekten
# buyudugunde otomatik yeniden denenir.
#
# 'lines' alani degismedi -> Get-BeyinWatermark geriye uyumlu.
# ----------------------------------------------------------------------------

function Get-BeyinMark {
    param([hashtable]$Paths, [string]$TranscriptPath)
    $r = @{ Lines = 0; LastSize = 0; Skips = 0; Reason = ''; ByteOffset = [long]0; AttemptSize = [long]0 }
    $f = Join-Path $Paths.Marks ((Get-BeyinKey -Text $TranscriptPath) + '.json')
    if (Test-Path -LiteralPath $f -PathType Leaf) {
        try {
            $o = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($o.PSObject.Properties['lines'])    { $r.Lines    = [int]$o.lines }
            if ($o.PSObject.Properties['lastSize']) { $r.LastSize = [int64]$o.lastSize }
            if ($o.PSObject.Properties['skips'])    { $r.Skips    = [int]$o.skips }
            if ($o.PSObject.Properties['reason'])   { $r.Reason   = [string]$o.reason }
            # bayt isareti (tavan ustu dosyalar): Read-BeyinTranscriptTail buradan devam eder
            if ($o.PSObject.Properties['byteOffset']) { $r.ByteOffset = [long]$o.byteOffset }
            if ($o.PSObject.Properties['attemptSize']) { $r.AttemptSize = [long]$o.attemptSize }
        } catch {
            # Get-BeyinWatermark ile ayni sinif: dosya var ama okunamiyor.
            # Burada sonuc iki katli - hem Lines=0 (yeniden ozetleme, yinelenen
            # blok riski) hem LastSize=0, yani Test-BeyinShouldRetry aclik
            # korumasini da kaybediyor ve transkript her taramada yeniden
            # deneniyor.
            try {
                Write-BeyinLog -Vault $Paths.Vault -Message ("Get-BeyinMark: isaret dosyasi BOZUK, varsayilanlar kullanildi -> " +
                    "hem yeniden ozetleme hem aclik korumasi kaybi riski: $(Split-Path -Leaf $f)")
            } catch { }
        }
    }
    return $r
}

# Yeniden denenen hata turleri: 3 denemeden sonra is birakilir. TEK LISTE (deneme kaydi, kuyruk drenaji, doktor).
$script:BeyinYenidenDenenir = @('istisna', 'redaksiyon-hatasi', 'bayt-gecis-hatasi', 'model-hatasi', 'ozet-bicimi')

function Get-BeyinVazgecilen {
    # Uc denemede ozetlenemeyip birakilan oturumlar. Onceki parcasi ozetlenmis (lines>0) oturumun
    # SONRAKI parcasi da burada gorunur; doktor eskiden 'lines>0 = islenmis' deyip atliyordu.
    param([hashtable]$Paths, [int]$Gun = 30)
    $r = New-Object System.Collections.Generic.List[object]
    $sinir = (Get-Date).AddDays(-$Gun)
    foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Marks -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        if ($f.LastWriteTime -lt $sinir) { continue }
        try { $m = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { continue }
        if (-not $m -or [int]$m.skips -lt 3 -or [string]$m.reason -notin $script:BeyinYenidenDenenir) { continue }
        $r.Add([pscustomobject]@{ Yol = [string]$m.path; Sebep = [string]$m.reason; Deneme = [int]$m.skips; Ts = $f.LastWriteTime; Diskte = [bool]($m.path -and (Test-Path -LiteralPath ([string]$m.path))) })
    }
    return $r.ToArray()
}

function Set-BeyinAttempt {
    # Basarisiz/atlanmis bir denemeyi kaydeder. Watermark'a (lines) DOKUNMAZ.
    param([hashtable]$Paths, [string]$TranscriptPath, [string]$Reason, [ref]$KaydedilenDeneme)
    if ($null -ne $KaydedilenDeneme) { $KaydedilenDeneme.Value = 0 }
    try {
        New-Item -ItemType Directory -Force -Path $Paths.Marks | Out-Null
        $cur = Get-BeyinMark -Paths $Paths -TranscriptPath $TranscriptPath
        $size = 0
        if (Test-Path -LiteralPath $TranscriptPath) {
            # KALICI KAYIP DUZELTMESI (2026-09-10, bagimsiz denetim).
            #
            # Burasi eskiden KOSULSUZ dosya boyutunu yaziyordu. Set-BeyinWatermark
            # icin ayni hata bu turda zaten duzeltilmisti, ama deneme kaydinda
            # duruyordu ve sonucu aynidir:
            #
            #   1. PreCompact bir kez ozetler  -> lines = 120
            #   2. Konusma devam eder, dosya buyur
            #   3. Bir deneme ATLANIR (slot yok / butce dolu / kisa parca)
            #   4. Burasi lastSize = DOSYANIN TAMAMI yazar
            #   5. Test-BeyinShouldRetry: lines>0 ve CurrentSize <= LastSize
            #      -> 'islenmis' -> 120. satirdan sonraki her sey SONSUZA DEK
            #      atlanir. Dosya daha da buyumedikce kimse geri donmez.
            #
            # Dogru davranis ISARETIN DURUMUNA bagli:
            #   lines > 0  (kismen islenmis) -> lastSize, ISLENEN SATIRIN bayt
            #      karsiligi olmali. Boylece o noktadan sonraki icerik 'buyume'
            #      sayilir ve tarayici geri gelir.
            #   lines = 0  (hic islenmemis)  -> dosya boyutu DOGRU. Burada amac
            #      karantinadir: cok kisa / cok buyuk / bozuk bir dosya, BUYUYENE
            #      kadar tekrar tekrar denenmesin (aclik korumasi).
            if ($cur.Lines -gt 0) {
                try { $size = [int64](Get-BeyinByteOffsetOfLine -Path $TranscriptPath -Lines $cur.Lines) } catch { $size = 0 }
                # Bayt karsiligi hesaplanamadiysa ONCEKI degeri koru; dosya
                # boyutuna DUSME - o, tam olarak kacinmaya calistigimiz sey.
                if ($size -le 0) { $size = [int64]$cur.LastSize }
            } elseif ($cur.ByteOffset -gt 0) {
                # BAYT ISARETLI dosya: 'buyume' olcusu isaretin kendisi olmali, dosya
                # boyutu degil; aksi halde islenmemis kalan kuyruk dusunce kaybolur.
                $size = [int64]$cur.ByteOffset
            } else {
                $size = (Get-Item -LiteralPath $TranscriptPath).Length
            }
        }
        # DENEME BOYUTU (2026-09-16, denetim): lastSize islenen satirin bayt karsiligi
        # kaldigi icin, isaretten sonra yalniz meta/arac satiri alan dosya her
        # SessionStart'ta 'buyudu' sayilip yeniden deneniyordu (olculdu: 515 bos
        # deneme / 7 gun, ayni dosya 91 kez tam okundu). attemptSize denemenin
        # yapildigi andaki boyut: dosya BUNU asmadan yeniden denenmez. Basarili
        # ozetleme (Set-BeyinWatermark/ByteMark) alani yazmadigi icin sifirlanir.
        $attemptSize = [long]0
        try { if (Test-Path -LiteralPath $TranscriptPath) { $attemptSize = [long](Get-Item -LiteralPath $TranscriptPath).Length } } catch { }
        $f = Join-Path $Paths.Marks ((Get-BeyinKey -Text $TranscriptPath) + '.json')
        $skips = $cur.Skips + 1
        # Ayni veri icin hata turu degisse de tek deneme tavani uygula.
        $retryReasons = $script:BeyinYenidenDenenir
        if ($Reason -in $retryReasons -and ($cur.Reason -notin $retryReasons -or $cur.AttemptSize -ne $attemptSize)) { $skips = 1 }
        $json = @{
            v = 2; lines = $cur.Lines; path = $TranscriptPath
            lastSize = $size; skips = $skips; reason = $Reason
            byteOffset = $cur.ByteOffset   # bayt isareti deneme kaydinda KAYBOLMASIN
            attemptSize = $attemptSize
            lastTry = (Get-Date -Format 'o')
        } | ConvertTo-Json -Compress
        # Move-Item bir dizini hedef kabul edip kaydi icine tasiyabilir.
        if (Test-Path -LiteralPath $f -PathType Container) { throw 'Deneme kaydi yolu dizin' }
        Write-BeyinText -Path $f -Text $json
        if ($null -ne $KaydedilenDeneme) { $KaydedilenDeneme.Value = $skips }
    } catch {
        # SESSIZ OLAMAZ.
        #
        # Write-BeyinText -> [System.IO.File]::WriteAllText, yani firlatir
        # (disk dolu, izin, kilit). Eskiden bu catch bostu ve sonucu suydu:
        #   deneme kaydi yazilmaz
        #   -> Test-BeyinShouldRetry LastSize=0 gorur
        #   -> HER taramada Retry=$true doner
        #   -> ayni transkript sonsuza dek yeniden denenir, her seferinde bir
        #      spawn slotu (oturum basina 3) yakarak
        #
        # Bu tam olarak bu mekanizmanin ONLEMEK icin var oldugu aclik. Yazma
        # basarisizligi kaydi sessizce dusurulunce, aclik korumasinin kendisi
        # sessizce kapaniyordu ve hicbir yerde gorunmuyordu.
        #
        # FIRLATMIYORUZ: cagiran flush.ps1 zaten bir hata yolunda; burada
        # firlatmak oturumu bozar. Ama artik iz birakiyor.
        #
        # Istisna ONCE degiskene aliniyor: ic ice try icinde $_ guvenilir
        # degil ve olculdu - ilk surumde log satiri sebepsiz cikiyordu
        # ("... | " ve sonrasi bos), yani tanı degeri olmayan bir iz.
        $sebep = 'bilinmiyor'
        if ($_ -and $_.Exception) { $sebep = $_.Exception.Message }
        if ([string]::IsNullOrWhiteSpace($sebep)) { $sebep = "$_" }
        try {
            Write-BeyinLog -Vault $Paths.Vault -Message ("Set-BeyinAttempt: deneme kaydi YAZILAMADI ($Reason) -> " +
                "aclik korumasi bu transkript icin devre disi: $(Split-Path -Leaf $TranscriptPath) | $sebep")
        } catch { }
    }
}

function Test-BeyinShouldRetry {
    # Tarayici kurali: islenmisse atla; denenmis ve dosya BUYUMEMISSE atla.
    param([hashtable]$Paths, [string]$TranscriptPath, [long]$CurrentSize)
    $m = Get-BeyinMark -Paths $Paths -TranscriptPath $TranscriptPath
    # KUCULEN / YENIDEN YAZILAN DOSYA (2026-09-16): isaret dosya boyundan buyukse
    # dosya degistirilmis demektir (olculdu: 539 MB isaretli rollout 5 MB oldu ve
    # 'karantina-buyuk-parca' ile sonsuza dek atlaniyordu). Yeniden dene; flush
    # baslangicta isareti sifirlar (bastan okur).
    if (($m.ByteOffset -gt 0 -and $CurrentSize -lt $m.ByteOffset) -or
        ($m.Lines -gt 0 -and $m.LastSize -gt 0 -and $CurrentSize -lt $m.LastSize)) {
        return @{ Retry = $true; Reason = 'dosya-kuculdu' }
    }
    # DENEME BOYUTU: son denemeden beri dosya buyumediyse karantina (bkz. Set-BeyinAttempt)
    if ($m.AttemptSize -gt 0 -and $CurrentSize -le $m.AttemptSize) {
        return @{ Retry = $false; Reason = "karantina-$($m.Reason)" }
    }
    if ($m.Lines -gt 0) {
        # TAVAN USTU + SATIR ISARETI (guvenlik denetimi 2026-09-10, risk 2): dosya
        # satir yoluyla ozetlenmisken 100 MB'i asmis. 'islenmis' sayilirsa hicbir
        # tarayici bir daha dokunmaz; olculdu: uc dosya (227/263/305 MB) boyle
        # takiliydi. Buyudugu surece yeniden denenir; flush satir isaretini bayt
        # karsiligina cevirip devam eder (Get-BeyinByteOffsetOfLine), sonra
        # bayt isareti (lines=0, lastSize) normal kurala doner.
        if ($CurrentSize -gt ($script:BeyinMaxTranscriptMB * 1MB)) {
            if ($m.LastSize -le 0 -or $CurrentSize -gt $m.LastSize) { return @{ Retry = $true; Reason = '' } }
            return @{ Retry = $false; Reason = 'karantina-buyuk-buyumedi' }
        }
        # TAVAN ALTI + SATIR ISARETI: dosya isaretten sonra BUYUDUYSE kalan
        # icerik vardir; yeniden dene. Buyumediyse gercekten islenmis.
        # (lastSize yoksa - v1 isaret - eski davranis: islenmis say. Boyle
        # isaretler Set-BeyinWatermark ilk yazmada v2'ye yukselir.)
        if ($m.LastSize -gt 0 -and $CurrentSize -gt $m.LastSize) {
            return @{ Retry = $true; Reason = '' }
        }
        return @{ Retry = $false; Reason = 'islenmis' }
    }
    if ($m.LastSize -gt 0 -and $CurrentSize -le $m.LastSize) {
        return @{ Retry = $false; Reason = "karantina-$($m.Reason)" }
    }
    return @{ Retry = $true; Reason = '' }
}

function Set-BeyinWatermark {
    # v2 (2026-09-10): 'lastSize' EKLENDI.
    #
    # KRITIK KAYIP (denetimde olculdu): eski surum yalniz 'lines' yaziyordu ve
    # Test-BeyinShouldRetry "Lines>0 ise islenmis" diyordu. Sonuc: PreCompact
    # bir kez ozetledikten sonra oturum devam edip pane oldurulurse (Claude'da
    # Ctrl+C, Codex'te pencere kapatma - ikisinde de SessionEnd ATESLENMEZ)
    # isaretin OTESINDEKI her satir sonsuza dek atlanirdi; ne yetim tarayici ne
    # gecmis-toparla dokunurdu. Olcum (2026-09-10, 533 isaret): 104 dosya
    # isaretten sonra buyumustu, 95'i (29.001 satir) 12 saatten eskiydi.
    #
    # lastSize ile kural bayt yoluyla ayni: dosya buyuduyse yeniden dene,
    # buyumediyse atla (aclik korumasi bozulmaz).
    param([hashtable]$Paths, [string]$TranscriptPath, [int]$Lines)
    New-Item -ItemType Directory -Force -Path $Paths.Marks | Out-Null
    $f = Join-Path $Paths.Marks ((Get-BeyinKey -Text $TranscriptPath) + '.json')
    # lastSize = ISLENEN SATIRIN bayt karsiligi (dosyanin o anki boyutu DEGIL).
    # Fark onemli: PreCompact 2098. satiri ozetlerken dosya 2500. satirda
    # olabilir. Boyutu yazarsak 2099-2500 arasi "buyume yok" sayilip kalici
    # kaybolur. Satirin bayt karsiligini yazinca o araliktaki her bayt
    # "islenmemis" olarak gorunur ve tarayici geri gelir.
    $size = 0
    $oncekiMark = Get-BeyinMark -Paths $Paths -TranscriptPath $TranscriptPath
    try {
        if (Test-Path -LiteralPath $TranscriptPath) {
            if ($Lines -gt 0) { $size = [int64](Get-BeyinByteOffsetOfLine -Path $TranscriptPath -Lines $Lines) }
            # -1 = "bilmiyorum" (I/O hatasi). DOSYA BOYUTUNA DUSME: eskiden
            # buradaki geri donus (Get-Item).Length idi ve gecici bir okuma
            # hatasi, isareti dosyanin sonuna atlayip aradaki islenmemis her
            # seyi kalici olarak gomuyordu. Bilinmiyorsa onceki isaret korunur;
            # en kotu ihtimalle ayni araligi bir kez daha ozetleriz.
            if ($size -lt 0) { $size = [int64]$oncekiMark.LastSize }
            # 0 = $Lines gecerli degil / dosya bos. Burada dosya boyutu dogru
            # geri donustur: islenecek satir yoksa tamami islenmis sayilir.
            if ($size -eq 0) { $size = (Get-Item -LiteralPath $TranscriptPath).Length }
        }
    } catch { }
    # Bayt isareti varsa KORU: tavan ustu dosya satir yoluna dusup geri
    # donerse offset kaybolmasin.
    $cur = Get-BeyinMark -Paths $Paths -TranscriptPath $TranscriptPath
    $json = @{ v = 2; lines = $Lines; path = $TranscriptPath; lastSize = $size
               byteOffset = $cur.ByteOffset; ts = (Get-Date -Format 'o') } |
            ConvertTo-Json -Compress
    Write-BeyinText -Path $f -Text $json
}

function Set-BeyinByteMark {
    # TAVAN USTU dosya icin BAYT isareti. 'lines' bilerek 0 kalir: satir sayisi
    # bilinmiyor (dosya bastan okunmuyor). Tarayicilar bu dosyayi 'islenmis'
    # degil, 'lastSize' uzerinden degerlendirir: buyumediyse atlanir
    # (karantina-buyuk-parca), buyudugu an yeniden denenir - tam istenen.
    # -Size = ISLENEN son bayt (dosya boyutu DEGIL) verilmeli (2026-09-16):
    # parcali okumada kalan bayt kuyruga bagli kalmasin, tarayici da gorsun.
    param([hashtable]$Paths, [string]$TranscriptPath, [long]$Offset, [long]$Size)
    New-Item -ItemType Directory -Force -Path $Paths.Marks | Out-Null
    $f = Join-Path $Paths.Marks ((Get-BeyinKey -Text $TranscriptPath) + '.json')
    $json = @{ v = 2; lines = 0; path = $TranscriptPath; lastSize = $Size; byteOffset = $Offset
               skips = 0; reason = 'buyuk-parca'; ts = (Get-Date -Format 'o') } | ConvertTo-Json -Compress
    Write-BeyinText -Path $f -Text $json
}

# E22 (2026-12-10): oturum basina durum temizligi. Teslim isaretleri ve prompt-counter oturum
# dosyalari 7 gunden eskiyse silinir; eski handoff-anlik klasoru tamamen kaldirilir. Hata sessiz.
function Clear-BeyinOturumDurumu {
    param($Paths, [string]$Vault, [int]$Gun = 7)
    $sinir = (Get-Date).AddDays(-$Gun)
    try {
        $hTeslim = Join-Path $Paths.ScrState 'handoff-teslim'
        if (Test-Path -LiteralPath $hTeslim) {
            Get-ChildItem -LiteralPath $hTeslim -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -lt $sinir } | ForEach-Object { try { [IO.Directory]::Delete($_.FullName, $true) } catch { } }
        }
        $hAnlikEski = Join-Path $Paths.ScrState 'handoff-anlik'
        if (Test-Path -LiteralPath $hAnlikEski) { [IO.Directory]::Delete($hAnlikEski, $true) }
    } catch { }
    try {
        $oDir = Join-Path $Vault 'motor\hooks\.state\sessions'
        if (Test-Path -LiteralPath $oDir) {
            Get-ChildItem -LiteralPath $oDir -File -Filter '*.json' -ErrorAction SilentlyContinue |
                # Oturum dosyalari 14 gun: Clear-BeyinStaleSessions politikasi (Codex thread'leri haftalarca yasar)
                Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-14) } | ForEach-Object { try { [IO.File]::Delete($_.FullName) } catch { } }
        }
    } catch { }
}

function Clear-BeyinStaleClaims {
    # claims\*.lock dosyalari hicbir zaman silinmiyordu: Enter-BeyinClaim
    # yaratiyor, kilit surec olunce SERBEST kaliyor ama dosya diskte kaliyor.
    # Olcum (2026-09-10): 638 dosya, %100'u 1 saatten eski (yani olu).
    # Kilitli olan zaten silinemez (Remove-Item sessizce basarisiz olur),
    # silinebilen zaten olu - bu yuzden guvenli.
    # Ayni turda gunluk sayac dosyalari (budget-*/blocks-*) da suprulur.
    param([hashtable]$Paths, [int]$OlderThanDays = 7)
    $cut = (Get-Date).AddDays(-$OlderThanDays)
    try {
        if (Test-Path -LiteralPath $Paths.Claims) {
            foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Claims -Filter '*.lock' -File -ErrorAction SilentlyContinue)) {
                if ($f.LastWriteTime -lt $cut) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
            }
        }
    } catch { }
    try {
        $cut2 = (Get-Date).AddDays(-60)
        foreach ($f in @(Get-ChildItem -LiteralPath $Paths.ScrState -File -ErrorAction SilentlyContinue |
                         Where-Object { $_.Name -match '^(?:budget|blocks)-\d{4}-\d{2}-\d{2}\.txt$' })) {
            if ($f.LastWriteTime -lt $cut2) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
        }
    } catch { }
}

function Clear-BeyinStaleMarks {
    param([hashtable]$Paths, [int]$OlderThanDays = 30)
    if (-not (Test-Path -LiteralPath $Paths.Marks)) { return }
    $cut = (Get-Date).AddDays(-$OlderThanDays)
    foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Marks -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        # TRANSKRIPT HALA DISKTEYSE ISARETI SILME (2026-09-10): isaret silinince
        # Get-BeyinWatermark 0 doner ve uzun omurlu / resume edilen bir oturum
        # BASTAN ozetlenir -> makine bolgesinde yinelenen blok (overwritePolicy
        # never oldugu icin elle temizlenemez). Yalniz transkripti gitmis
        # isaretler cop.
        if ($f.LastWriteTime -lt $cut) {
            $hala = $false
            try {
                $mo = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($mo.PSObject.Properties['path'] -and $mo.path -and (Test-Path -LiteralPath ([string]$mo.path))) { $hala = $true }
            } catch { }
            if ($hala) { continue }
        }
        if ($f.LastWriteTime -lt $cut) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
    }
}

# ============================================================================
# ES ZAMANLILIK TAVANI ve GUNLUK BUTCE
# ----------------------------------------------------------------------------
# Kullanici ayni anda 10+ claude oturumu calistiriyor (.state/sessions'da
# olculdu). Her biri kapanista bir 'claude -p' baslatirsa motor kullanicinin
# kendi interaktif kotasini yer ve rate limit'i motorun kendisi tetikler.
# En fazla N es zamanli motor cocugu ve gunde en fazla M cagri.
# ============================================================================

# ============================================================================
# TRANSKRIPT TALEP KILIDI
# ----------------------------------------------------------------------------
# Watermark spawn aninda OKUNUYOR, 240 saniyelik model cagrisindan SONRA
# yaziliyor. Aradaki dort dakikada hicbir talep isareti yoktu: iki SessionStart
# (veya SessionEnd + PreCompact) ayni transkripti secip iki kez ozetleyebiliyordu
# -> mukerrer blok + iki kez tuketilen butce. engine.log'da ayni saniyede iki
# toparlama gozlendi.
#
# NEDEN DOSYA KILIDI, JSON "claimed" ISARETI DEGIL: isletim sistemi surec olunce
# handle'i serbest birakir. JSON isaret kullanilsaydi coken bir flush transkripti
# KALICI olarak kilitlerdi.
# ============================================================================

function Enter-BeyinClaim {
    param([hashtable]$Paths, [string]$TranscriptPath)
    if (-not $TranscriptPath) { return $null }
    try {
        New-Item -ItemType Directory -Force -Path $Paths.Claims | Out-Null
        $f = Join-Path $Paths.Claims ((Get-BeyinKey -Text $TranscriptPath) + '.lock')
        return [System.IO.File]::Open($f, 'OpenOrCreate', 'ReadWrite', 'None')
    } catch { return $null }
}

function Exit-BeyinClaim {
    param($Handle)
    if ($Handle) { try { $Handle.Close(); $Handle.Dispose() } catch { } }
}

function Test-BeyinClaimBusy {
    # Ucuz on kontrol (otorite DEGIL): kilidi acip hemen kapatir. Yalnizca
    # bosa surec acmayi azaltir; dogruluk garantisi flush.ps1'in kendi
    # talebinde.
    param([hashtable]$Paths, [string]$TranscriptPath)
    $h = Enter-BeyinClaim -Paths $Paths -TranscriptPath $TranscriptPath
    if ($h) { Exit-BeyinClaim -Handle $h; return $false }
    return $true
}

# ============================================================================
# ICERIK-TABANLI GERI GETIRME  (2026-09-10, bagimsiz denetim - kritik bulgu)
# ----------------------------------------------------------------------------
# Motor kavram notu URETIYOR ama modele yalnizca index.md'deki BASLIK LISTESI
# ulasiyordu. Olculdu: 84 notun govdesi hicbir enjeksiyonda yer almiyor.
# Yani beyin ogreniyor, hatirlamiyor - katalogu var, icerigi yok.
#
# Buradaki uc fonksiyon "dogru ani, dogru anda" katmanidir: kullanicinin
# yazdigi metne gercekten benzeyen kavramlarin OZETI enjekte edilir.
#
# TASARIM KURALI: gurultu sessizlikten kotudur. Esigi gecen yoksa HICBIR SEY
# enjekte edilmez. Alakasiz bir "hatirlatma" modeli yanlis yone iter ve
# zamanla tum hafiza enjeksiyonuna olan guveni bozar.
# ============================================================================

$script:BeyinDurdurmaKelimeleri = @(
    # Turkce
    'bir','bu','su','o','ve','veya','ile','icin','gibi','kadar','daha','cok','az',
    'ama','fakat','ancak','yani','eger','ise','de','da','ki','mi','mu','ne','nasil',
    'neden','niye','hangi','kim','nerede','ben','sen','biz','siz','onlar','var','yok',
    'olan','olarak','oldu','olur','yap','yapti','yapmak','et','etti','etmek','ol',
    'bunu','sunu','onu','beni','seni','bize','size','simdi','sonra','once','tum',
    'her','bazi','diger','ayni','baska','kendi','icinde','uzerinde','altinda',
    # ICERIK TASIMAYAN SIFAT/ZARFLAR (2026-09-18, olculdu): bunlar hem her
    # istemde hem cogu notta gecer ve asagidaki kademeli esikte HAKSIZ bir
    # indirim satin aliyorlardi. Olcum: 'eski relase silip' istemi
    # 'ajan-onbellek-dosya-commit-ezmesi' notunu YALNIZCA 'eski' kelimesi
    # yuzunden cos=0.52'de gecirdi.
    'eski','yeni','disi','disinda','icin','ici','uzere','dogru','yanlis',
    'buyuk','kucuk','ilk','son','iyi','kotu','tam','yarim','hepsi','hicbir',
    'sekilde','durum','durumda','konu','konusu','zaten','ayrica','yine',
    # BU KASANIN KENDI GURULTUSU: motorun adi her istemde ve cogu notta geciyor,
    # yani hicbir sey ayirt etmiyor. Olculdu: 'beyin yedek brain-cli' istemi
    # 'beyin-motoru-yetim-tarama-siniri' notunu YALNIZCA 'beyin' kelimesi
    # yuzunden cos=0.53'te gecirdi. Gercek beyin sorularinda 'motoru', 'kanca',
    # 'kavram' gibi ayirt edici terimler zaten var.
    'beyin','vault','kasa',
    # Ingilizce
    'the','a','an','and','or','but','if','then','else','for','with','from','to','of',
    'in','on','at','by','is','are','was','were','be','been','being','have','has','had',
    'do','does','did','can','could','will','would','should','this','that','these',
    'those','it','its','as','not','no','yes','you','your','we','our','they','their',
    # Kabuk/kod gurultusu
    'true','false','null','none','void','return','function','param','string','int',
    # Turkce edilgen/durum fiilleri (2026-09-17): her gunluk log blogunda gecerler
    # ('eklendi', 'edildi', 'mevcut'), konu tasimazlar. Olculdu: denetle'nin
    # 'bosluk' listesinde ilk ona giriyorlardi ve gercek konulari asagi itiyorlardi.
    # Geri getirmede de gurultu: iki not arasindaki ortak 'eklendi' alaka degildir.
    'eklendi','edildi','yapildi','olusturuldu','guncellendi','kaldirildi','duzeltildi',
    'calisti','gecti','verildi','alindi','yazildi','okundu','kullanildi','saglandi',
    'uygulandi','denendi','bulundu','mevcut','gerekiyor','gerekli','sonrasi','oncesi',
    'basarili','basarisiz','tamamlandi','baslatildi','degistirildi','silindi'
)

# HAFIF TURKCE EK SOYUCU (2026-10-05, avenoxbeyin'den uyarlandi). Sorgu ve
# indeks AYNI fonksiyondan gecer: dilbilimsel dogruluk degil, iki tarafta ayni
# davranis onemli. Yalniz yaygin cekim ekleri, en uzun once; kok 4 karakterin
# altina inmez, 6 karakterden kisa kelimeye dokunulmaz. ASCII katlanmis ('i')
# ve Turkce ('ı') bicimlerin ikisi de var. Olculdu: 'notlari' -> 'notlar',
# 'motoru' -> 'motor', 'hafizasi' -> 'hafiza', 'kavrami' -> 'kavram'.
$script:BeyinTurkceEkler = @(
    'lerinin','larinin','lerini','larini','lerine','larina','lerinde','larinda','lerden','lardan',
    'lerin','larin','ların','lerde','larda','lere','lara','leri','lari','ları','ler','lar',
    'sinin','sının','sunun','sünün','sini','sını','sunu','sünü','sine','sina','sına','suna','süne',
    'sinde','sinda','sında','sunda','sünde','inden','indan','ından','undan','ünden',
    'inin','ının','unun','ünün','ini','ını','unu','ünü','ine','ina','ına','una','üne','inde','inda','ında','unda','ünde',
    'iyle','ıyla','uyla','üyle','yle','yla','den','dan','ten','tan','nin','nın','nun','nün',
    'si','sı','su','sü','in','ın','un','ün','im','ım','um','üm','de','da','te','ta','ye','ya','yi','yı','yu','yü',
    'i','ı','u','ü'
) | Sort-Object { -$_.Length }







# KULLANIM SONMESI (BB2, 2026-10-06; AgentSpace usage ledger + decay dersi).
# 'beyin kullanim 14' (Pazar gorevi) .state\kullanim-sonme.dat yazar: son 14 gunde
# 5+ OLCULEBILIR enjeksiyonda hic acilmayan/anilmayan kavram notu x0.6 (14 gunden
# taze not muaf). Kanca yolu yalniz bu dosyayi okur (ConvertFrom-Json yok, mtime
# onbellekli). Esigi GECMIS adayin SIRASINI degistirir; esigi kendisi degistirmez.
$script:BeyinSonmeOnbellek = $null; $script:BeyinSonmeDamga = 0




function Get-BeyinTranscriptRoots {
    # Iki ajanin transkript kokleri. TEK KAYNAK: bu liste eskiden hem
    # session-start.ps1'de hem gecmis-toparla.ps1'de ayri ayri yaziliydi;
    # birinde yapilan duzeltme digerine gecmiyordu.
    #
    # ORTAM DEGISKENLERI ONURLANDIRILIR (2026-09-10, bagimsiz denetim):
    #   CLAUDE_CONFIG_DIR - Claude Code'un yapilandirma koku
    #   CODEX_HOME        - Codex'in koku
    # Ikisi de resmi olarak desteklenen degiskenler. Sabit ~\.claude ve
    # ~\.codex varsayimi, bunlari kullanan bir makinede tarayiciyi BOS bir
    # klasore bakar hale getirir: hicbir oturum bulunmaz, hicbir hata da
    # verilmez. Yeni makineye tasinabilirlik icin bu varsayim kalkmali.
    $claudeKok = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }
    $codexKok  = if ($env:CODEX_HOME)        { $env:CODEX_HOME }        else { Join-Path $env:USERPROFILE '.codex' }
    return @(
        @{ Path = (Join-Path $claudeKok 'projects'); Filter = '*.jsonl';         Agent = 'claude' }
        @{ Path = (Join-Path $codexKok  'sessions'); Filter = 'rollout-*.jsonl'; Agent = 'codex'  }
    )
}

function Get-BeyinBayatBashCagrilari {
    # B5 (ECC loop-status): transkriptin son 256 KB'inda tool_result'i hic gelmemis Bash/PowerShell tool_use'lari.
    # EsikDk'dan eskiyse BAYAT sayilir (yeni cagri calisiyor olabilir). Donus: @{ Olculdu; Bayat } (okunamazsa Olculdu=$false).
    param([string]$Yol, [datetime]$Simdi = ([datetime]::UtcNow), [int]$EsikDk = 10, [int]$KuyrukBayt = 262144)
    $fs = $null
    try {
        $fs = [IO.File]::Open($Yol, 'Open', 'Read', 'ReadWrite')
        $baslangic = [math]::Max(0, $fs.Length - $KuyrukBayt)
        [void]$fs.Seek($baslangic, 'Begin')
        $buf = New-Object byte[] ($fs.Length - $baslangic)
        $okunan = $fs.Read($buf, 0, $buf.Length)
        $metin = [Text.Encoding]::UTF8.GetString($buf, 0, $okunan)
    } catch { return @{ Olculdu = $false; Bayat = @() } } finally { if ($fs) { $fs.Dispose() } }
    $satirlar = $metin -split '\r?\n'
    if ($baslangic -gt 0 -and $satirlar.Count -gt 0) { $satirlar = $satirlar[1..($satirlar.Count - 1)] }   # yarim ilk satir
    $acik = [ordered]@{}
    foreach ($s in $satirlar) {
        if (-not $s -or ($s.IndexOf('tool_use') -lt 0 -and $s.IndexOf('tool_result') -lt 0)) { continue }
        try { $o = $s | ConvertFrom-Json } catch { continue }
        $icerik = $o.message.content
        if ($icerik -isnot [array]) { continue }
        foreach ($b in $icerik) {
            if ($b.type -eq 'tool_use' -and [string]$b.name -in @('Bash', 'PowerShell') -and $b.id) { $acik[[string]$b.id] = @{ Ad = [string]$b.name; Ts = [string]$o.timestamp } }
            elseif ($b.type -eq 'tool_result' -and $b.tool_use_id) { $acik.Remove([string]$b.tool_use_id) }
        }
    }
    $bayat = New-Object System.Collections.Generic.List[object]
    foreach ($k in $acik.Keys) {
        try {
            $t = [datetime]::Parse($acik[$k].Ts, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal)
            $dk = [int][math]::Floor(($Simdi.ToUniversalTime() - $t).TotalMinutes)
            if ($dk -ge $EsikDk) { $bayat.Add([pscustomobject]@{ Id = $k; Ad = $acik[$k].Ad; Ts = $acik[$k].Ts; DkOnce = $dk }) }
        } catch { }
    }
    return @{ Olculdu = $true; Bayat = $bayat.ToArray() }
}

function Enter-BeyinSlot {
    # Bos bir slot kilidi alir. Alamazsa $null doner (cagiran isi kuyruga atar).
    #
    # -Prefix AYRI HAVUZ ACAR (2026-09-10, bagimsiz denetim).
    #
    # Onceden tek bir isim alani vardi: flush 'slot1/slot2', derleyici de
    # -MaxSlots 1 ile YALNIZ 'slot1'. Sonuc: calisan bir flush slot1'i tutuyor
    # ve derleyici hicbir zaman slot bulamiyordu. Derleyici tam da yogun
    # zamanlarda (flush'larin kostugu zaman) susuyordu ve bunun tek izi
    # engine.log'daki 'baska bir derleyici calisiyor' satiriydi - ki YANLIS bir
    # aciklamaydi, calisan sey bir derleyici degil bir flush'ti.
    #
    # Butce zaten ayri (flush 50, derleyici 60): es zamanlilik siniri da ayri
    # olmali. Tek slot kurali derleyicinin KENDI havuzunda gecerli.
    param([hashtable]$Paths, [int]$MaxSlots = 2, [string]$Prefix = 'slot')
    New-Item -ItemType Directory -Force -Path $Paths.Slots | Out-Null
    for ($i = 1; $i -le $MaxSlots; $i++) {
        $f = Join-Path $Paths.Slots "$Prefix$i.lock"
        try {
            return [System.IO.File]::Open($f, 'OpenOrCreate', 'ReadWrite', 'None')
        } catch { continue }
    }
    return $null
}

function Exit-BeyinSlot {
    param($Handle)
    if ($Handle) { try { $Handle.Close(); $Handle.Dispose() } catch { } }
}

# Butce tavanlari TEK KAYNAK (2026-09-10): flush 50, compile 60 (10 birimlik
# fark derleyicinin ac kalmamasi icin ayrilmis rezerv). Onceden bu sayilar
# flush.ps1, compile.ps1 ve doktor.ps1'e ayri ayri gomuluydu; doktor 60'i tavan
# sanip 'gunluk butce OK 50/60' diyordu - oysa flush 50'de tamamen kilitliydi
# ve satir YAPISAL OLARAK asla kirmizi olamiyordu.
# 50 -> 80 (2026-09-15): 6 Eylul'den beri hemen her gun 49-51 harcandi ve gunde 38-102
# 'butce doldu' reddi dustu; kuyruk her gun tasiyordu. Ozetleyici haiku-sinifi ucuz bir
# cagri, tavan koruma icin var, dar bogaz olmak icin degil. BEYIN_FLUSH_BUTCE ile ayarlanir.
# VARSAYILAN 80 -> 200 (2026-09-17, olculdu). 80'lik tavan gercek bir gunu
# tasimiyordu: o gun 77 flush + 2 compile + 1 al ile tavan 14:00'te doldu ve
# dort oturumun kapanis ozeti ertesi gune kaldi. Tavanin amaci kullanicinin
# kotasini korumak, isi bogmak degil.
$script:BeyinFlushVars     = Get-BeyinAyarVars 'BEYIN_FLUSH_BUTCE'
$script:BeyinFlushBudget   = $(if ((Get-BeyinAyar 'BEYIN_FLUSH_BUTCE' $script:BeyinFlushVars) -match '^\d+$') { [int](Get-BeyinAyar 'BEYIN_FLUSH_BUTCE' $script:BeyinFlushVars) } else { [int]$script:BeyinFlushVars })
$script:BeyinCompileBudget = $script:BeyinFlushBudget + 10   # derleyici rezervi: flush tavaninin 10 ustu
# Oturum durumu bayatlik esigi TEK KAYNAK: session-start temizligi ve doktor ayni sayiyi
# kullanir. 14 gun: uzun Codex thread'leri haftalarca acik kalabiliyor (olculdu: 20
# Agustos'ta acilan rollout 15 Eylul'de hala aktif); durum silinirse prompt sayaci
# sifirlanir ve kapanis ozeti 'cok kisa' diye atlanir.
$script:BeyinSessionStaleDays = 14
function Get-BeyinSessionStaleDays { return $script:BeyinSessionStaleDays }

function Get-BeyinFlushBudget {
    # 1-1000 araligina sikistir (2026-10-05): BEYIN_FLUSH_BUTCE=0 (env ya da
    # elle yazilmis json) '^\d+$' kapisini geciyor ve butce 0 olunca TUM
    # ozetleme sessizce duruyordu; Test-BeyinAyarDeger yalniz 'beyin ayar' yolunda.
    $n = 0
    try { $n = [int]$script:BeyinFlushBudget } catch { $n = 0 }
    if ($n -lt 1) { $n = 1 }
    if ($n -gt 1000) { $n = 1000 }
    return $n
}

function Get-BeyinOturumPayi {
    # Bir oturumun pre-compact yoluyla gunde alabilecegi EN FAZLA model cagrisi.
    #
    # NEDEN (2026-09-17, makbuzla olculdu): gunluk butce oturum KAPATMAKTAN
    # degil, uzun oturumlarin otomatik SIKISTIRMASINDAN doluyordu. Bes oturum
    # 27/14/14/7/1 kez sikismis, 63 cagri harcamis ve tavan gun ortasinda
    # dolmustu; sonraki oturumlarin kapanis ozeti ac kaldi. Is mesru (63'un
    # 57'si gunluk loga gercekten yazdi), o yuzden DUSURULMUYOR - payi asan
    # kuyruga aliniyor ve sirasi gelince isleniyor.
    #
    # Pay gunluk butcenin %20'si, en az 10: bes farkli oturumun ilk ozetleri
    # bir oturumun 27. sikismasindan ONCE gecsin.
    param()
    $pay = [int][math]::Floor($script:BeyinFlushBudget * 0.20)
    if ($pay -lt 10) { $pay = 10 }
    return $pay
}
function Get-BeyinCompileBudget { return $script:BeyinCompileBudget }

function Get-BeyinBudgetUsed {
    # Gunun sayacini TUKETMEDEN okur. Kilit almaz: yalniz on kontrol icin.
    param([hashtable]$Paths)
    try {
        $f = Join-Path $Paths.ScrState ("budget-{0}.txt" -f ((Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)))
        if (-not (Test-Path -LiteralPath $f)) { return 0 }
        $raw = (Get-Content -LiteralPath $f -Raw -Encoding UTF8)
        if (-not $raw) { return 0 }
        $raw = $raw -replace ('^' + [char]0xFEFF), ''
        $n = 0
        if ([int]::TryParse($raw.Trim(), [ref]$n)) { return $n }
    } catch { }
    return 0
}

function Restore-BeyinBudget {
    # Kota/limit hatasinda sayaci GERI VER: o cagri hizmet almadi.
    # Onceden her kota hatasi gunluk tavandan bir birim yakiyordu; 7-8 Eylul'de
    # 36 kota hatasi bu sekilde bir gunluk butcenin %72'sini bosa harcadi.
    param([hashtable]$Paths)
    try {
        $f = Join-Path $Paths.ScrState ("budget-{0}.txt" -f ((Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)))
        $lock = Join-Path $Paths.ScrState 'budget.lock'
        Invoke-BeyinWithLock -LockPath $lock -TimeoutSeconds 5 -Action {
            $n = 0
            if (Test-Path -LiteralPath $f) {
                $raw = (Get-Content -LiteralPath $f -Raw -Encoding UTF8) -replace ('^' + [char]0xFEFF), ''
                [void][int]::TryParse($raw.Trim(), [ref]$n)
            }
            if ($n -gt 0) { Write-BeyinText -Path $f -Text ([string]($n - 1)) }
        } | Out-Null
    } catch { }
}

function Test-BeyinBudget {
    # Gunluk 'claude -p' cagri butcesi. Asilirsa $false doner.
    #
    # KILITLI: onceki surum kilitsiz oku-degistir-yaz yapiyordu. Iki es zamanli
    # flush ayni $n'i okuyup ikisi de $n+1 yazarsa sayac EKSIK sayar. Butce
    # kullanicinin kendi kotasini koruyan bir emniyet tavani; eksik sayan bir
    # tavan 60'i asan cagriya izin verir. Kullanici 10+ paralel oturum
    # calistirdigi icin bu teorik degil.
    #
    # REZERV: flush ve compile ayni sayaci paylasir ama FARKLI tavan gorur
    # (flush 50, compile 60). Boylece hacim arttiginda flush havuzu tuketip
    # derleyiciyi ac birakamaz - derleyici gunde bir calisan, kavram notu
    # ureten tek mekanizma ve aclik SESSIZ olurdu.
    param([hashtable]$Paths, [int]$MaxPerDay = 50)

    $f = Join-Path $Paths.ScrState ("budget-{0}.txt" -f ((Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)))
    $lock = Join-Path $Paths.ScrState 'budget.lock'
    try {
        # DIKKAT: `& $Action` scriptblock'u ALT KAPSAMDA calisir. Icerideki
        # `$sonuc = $true` atamasi disariya YANSIMAZ (olculdu: 10 istekten
        # 0'i izin aldi, oysa tavan 5'ti). Bu yuzden karar scriptblock'un
        # DONUS DEGERI ile disari tasiniyor. Disaridan OKUMA calisir, sorun
        # yalniz ATAMADA.
        $sonuc = Invoke-BeyinWithLock -LockPath $lock -TimeoutSeconds 5 -Action {
            $n = 0
            if (Test-Path -LiteralPath $f) {
                $raw = (Get-Content -LiteralPath $f -Raw -ErrorAction SilentlyContinue)
                if ($raw) {
                    # BOM ACIKCA SOYULUYOR - davranis tesadufe birakilmiyor.
                    #
                    # Olculdu 2026-08-31: blocks-2026-08-29.txt UTF-8 BOM ile
                    # basliyordu (PS 5.1'de Set-Content -Encoding UTF8 BOM ekler;
                    # bu dosyaya bir test sirasinda oyle yazilmisti). TryParse yine
                    # de dogru okuyordu ama SANS ESERI: .NET Trim() U+FEFF'i bosluk
                    # sayiyor. Saymasaydi sayac 0'a duserdi ve iki sayac icin de
                    # sonucu agir olurdu:
                    #   blok sayaci   -> beklenen dusuk kalir, gunluk log butunlugu
                    #                    kontrolu KORLESIR (bu oturumda kapatilan
                    #                    arizanin aynisi, arka kapidan)
                    #   butce sayaci  -> gunluk tavan sifirlanir, kota asilabilir
                    $raw = $raw -replace ("^" + [char]0xFEFF), ''
                    [int]::TryParse($raw.Trim(), [ref]$n) | Out-Null
                }
            }
            if ($n -ge $MaxPerDay) { return $false }
            Write-BeyinText -Path $f -Text ([string]($n + 1))
            return $true
        }
        return [bool]$sonuc
    } catch {
        # Kilit alinamadi: MUHAFAZAKAR davran. Butceyi tuketilmis say ve isi
        # kuyruga birak - yanlis tarafa dusmek, kotayi asmaktan iyidir.
        Write-BeyinLog -Vault $Paths.Vault -Message 'butce kilidi alinamadi, is ertelendi'
        return $false
    }
}

function Add-BeyinCounter {
    # Kilitli sayac artirma (blok sayaci gibi). Kilitsiz artis kaybolursa
    # doktor'un "gunluk log butunlugu" kontrolu ($actual -ge $expected) HER
    # ZAMAN OK verir ve motor kaynakli kaybi hic yakalamaz.
    param([hashtable]$Paths, [string]$Name)
    $f = Join-Path $Paths.ScrState "$Name.txt"
    $lock = Join-Path $Paths.ScrState 'counter.lock'
    try {
        Invoke-BeyinWithLock -LockPath $lock -TimeoutSeconds 5 -Action {
            $n = 0
            if (Test-Path -LiteralPath $f) {
                $raw = (Get-Content -LiteralPath $f -Raw -ErrorAction SilentlyContinue)
                if ($raw) {
                    # BOM ACIKCA SOYULUYOR - davranis tesadufe birakilmiyor.
                    #
                    # Olculdu 2026-08-31: blocks-2026-08-29.txt UTF-8 BOM ile
                    # basliyordu (PS 5.1'de Set-Content -Encoding UTF8 BOM ekler;
                    # bu dosyaya bir test sirasinda oyle yazilmisti). TryParse yine
                    # de dogru okuyordu ama SANS ESERI: .NET Trim() U+FEFF'i bosluk
                    # sayiyor. Saymasaydi sayac 0'a duserdi ve iki sayac icin de
                    # sonucu agir olurdu:
                    #   blok sayaci   -> beklenen dusuk kalir, gunluk log butunlugu
                    #                    kontrolu KORLESIR (bu oturumda kapatilan
                    #                    arizanin aynisi, arka kapidan)
                    #   butce sayaci  -> gunluk tavan sifirlanir, kota asilabilir
                    $raw = $raw -replace ("^" + [char]0xFEFF), ''
                    [int]::TryParse($raw.Trim(), [ref]$n) | Out-Null
                }
            }
            Write-BeyinText -Path $f -Text ([string]($n + 1))
        }
    } catch {
        # SESSIZ OLAMAZ - ustteki yorum sonucu zaten yaziyor:
        # sayac artisi kaybolursa "gunluk log butunlugu" kontrolu
        # ($actual -ge $expected) HER ZAMAN OK verir.
        #
        # Yani bu catch, kaybi yakalamak icin var olan kontrolu tam olarak
        # kaybin oldugu anda devre disi birakiyordu. Sayac dusukse beklenen de
        # dusuk olur, bulunan her zaman beklenene esit ya da fazla cikar ve
        # doktor "saglikli" der. Kontrol yalan soylemez, KOR olur - ki daha
        # kotusudur, cunku kimse aramaz.
        #
        # (Ayni kontrolu bu oturumda gecmis gunlere de genislettim; o genisletme
        # de bu sayaca dayaniyor. Sessiz kalan bir sayac ikisini birden korlestirir.)
        #
        # Firlatmiyoruz: sayac artisi bir yan etki, cagiran akis (blok yazma)
        # bu yuzden durmamali. Ama iz birakiyor.
        $sebep = 'bilinmiyor'
        if ($_ -and $_.Exception) { $sebep = $_.Exception.Message }
        if ([string]::IsNullOrWhiteSpace($sebep)) { $sebep = "$_" }
        try {
            Write-BeyinLog -Vault $Paths.Vault -Message ("Add-BeyinCounter: '$Name' sayaci ARTIRILAMADI -> " +
                "gunluk log butunlugu kontrolu bu gun icin kor kaliyor | $sebep")
        } catch { }
    }
}

# ============================================================================
# IS KUYRUGU  -  temiz kapanmayan oturumlar kaybolmasin
# ----------------------------------------------------------------------------
# flush'in tek tetigi SessionEnd/PreCompact. Kullanici pane'i olduruyor, Ctrl+C
# ile cikiyor veya makine yeniden basliyorsa SessionEnd HIC atesmiyor ve o oturum
# hafizaya girmiyor. Ayrica slot/butce dolu oldugunda isi dusurmek de kayip olur.
# Cozum: isi kuyruga yaz, SessionStart bir sonraki acilista kuyrugu bosalt.
# ============================================================================

function Add-BeyinQueue {
    # AJAN ALANI: onceki surumde kuyruk ajan tasimiyordu, bu yuzden kuyruktan
    # gelen her is gunluk loga 'claude' olarak yaziliyordu - bir Codex oturumu
    # slot/butce yuzunden kuyruga dustugunde yanlis etiketleniyordu.
    param([hashtable]$Paths, [string]$TranscriptPath, [string]$Cwd, [string]$Reason,
          [string]$Agent = '', [int]$MaxDeneme = 0, [string]$HataNedeni = 'model-hatasi', [ref]$TavanaUlasti)
    if ($null -ne $TavanaUlasti) { $TavanaUlasti.Value = $false }
    $neden = 'kuyruk-yazimi'
    try {
        if (-not $TranscriptPath) { $neden = 'transkript-yolu-yok'; throw $neden }
        New-Item -ItemType Directory -Force -Path $Paths.Queue -ErrorAction Stop | Out-Null
        $f = Join-Path $Paths.Queue ((Get-BeyinKey -Text $TranscriptPath) + '.json')
        # 1.15.0 YENIDEN DENEME TAVANI: basarisiz is sinirsiz kuyruga donup butceyi yakmasin
        # (12-13: 207 zaman asimi, 16 anahtar tekrar tekrar). MaxDeneme 0 = sinirsiz (eski davranis).
        $deneme = 0
        if ($MaxDeneme -gt 0) {
            # SessionStart kuyruk dosyasini baslatinca alir. Deneme sayisi kalici isarette tutulur.
            Set-BeyinAttempt -Paths $Paths -TranscriptPath $TranscriptPath -Reason $HataNedeni -KaydedilenDeneme ([ref]$deneme)
            if ($deneme -le 0) { $neden = 'deneme-kaydi'; throw $neden }
            if ($deneme -ge $MaxDeneme) {
                if (Test-Path -LiteralPath $f -PathType Leaf) { Remove-Item -LiteralPath $f -Force -ErrorAction Stop }
                Remove-Item -LiteralPath "$f.baslatma" -Force -ErrorAction SilentlyContinue
                if ($null -ne $TavanaUlasti) { $TavanaUlasti.Value = $true }
                return $false
            }
        }
        $json = @{ v = 2; transcript = $TranscriptPath; cwd = $Cwd; reason = $Reason
                   agent = $Agent; ts = (Get-Date -Format 'o'); deneme = $deneme } | ConvertTo-Json -Compress
        if (Test-Path -LiteralPath $f -PathType Container) { throw 'Kuyruk hedefi dizin' }
        Write-BeyinText -Path $f -Text $json
        return $true
    } catch {
        # Deneme tavani normal bir durustur. Yalniz kayit hatalarini ayri bildir.
        try { Write-BeyinLog -Vault $Paths.Vault -Message "kuyruk: KUYRUK_HATA ($neden, $Reason), is kuyruga alinamadi" } catch { }
        try {
            Write-BeyinMakbuz -Paths $Paths -Script 'kuyruk' -Outcome 'KUYRUK_HATA' -Agent $Agent -Reason $Reason -Key (Get-BeyinKey -Text $TranscriptPath) -Note $neden
        } catch { }
        return $false
    }
}

function Get-BeyinQueue {
    param([hashtable]$Paths, [int]$Max = 5)
    if (-not (Test-Path -LiteralPath $Paths.Queue)) { return @() }
    $items = New-Object System.Collections.Generic.List[object]
    foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Queue -Filter '*.json' -File -ErrorAction SilentlyContinue |
                     Sort-Object LastWriteTime)) {
        if ($items.Count -ge $Max) { break }
        # Okunamayan kayit SILINMEZ: gecici kilitte yerinde kalir, bozuksa '.bozuk' adiyla saklanir. Ikisi de siradakileri tikamaz.
        try { $ham = [System.IO.File]::ReadAllText($f.FullName) } catch {
            # Surekli kilitli kayit her acilista makbuz yazmasin: ayni kayit icin gunde bir.
            if (-not @(Read-BeyinMakbuz -Paths $Paths -Gun 1 | Where-Object { $_.outcome -eq 'KUYRUK_HATA' -and $_.key -eq $f.BaseName }).Count) {
                Write-BeyinMakbuz -Paths $Paths -Script 'kuyruk' -Outcome 'KUYRUK_HATA' -Key $f.BaseName -Note 'okunamadi, kuyrukta kaldi'
            }
            continue
        }
        try {
            $o = $ham | ConvertFrom-Json
            if (-not $o -or [string]::IsNullOrWhiteSpace([string]$o.transcript)) { throw 'transcript alani yok' }
            # v1 kuyruk dosyalarinda 'agent' alani yok -> bos kalir, cagiran
            # biciminden turetir (geriye uyumlu).
            $ag = ''
            if ($o.PSObject.Properties['agent'] -and $o.agent) { $ag = [string]$o.agent }
            $sayi = $(if ($o.PSObject.Properties['baslatma']) { [int]$o.baslatma } else { 0 })   # 1.16.6 ve oncesi kayit
            try {
                $sy = [System.IO.File]::ReadAllText("$($f.FullName).baslatma") | ConvertFrom-Json
                if ([string]$sy.ts -eq [string]$o.ts) { $sayi = [int]$sy.sayi }
            } catch { }
            $items.Add([pscustomobject]@{
                File       = $f.FullName
                Transcript = [string]$o.transcript
                Cwd        = [string]$o.cwd
                Reason     = [string]$o.reason
                Agent      = $ag
                Ts         = [string]$o.ts
                Baslatma   = $sayi
            })
        } catch {
            $not = 'bozuk kayit, .bozuk olarak saklandi'
            try { Move-Item -LiteralPath $f.FullName -Destination "$($f.FullName).$([guid]::NewGuid().ToString('N').Substring(0, 8)).bozuk" -ErrorAction Stop } catch { $not = 'bozuk kayit tasinamadi, kuyrukta kaldi' }
            Write-BeyinMakbuz -Paths $Paths -Script 'kuyruk' -Outcome 'KUYRUK_HATA' -Key $f.BaseName -Note $not
        }
    }
    # DIKKAT: @($items) KULLANMA. Bu PowerShell 5.1 derlemesinde
    # List[object] uzerinde array-subexpression "Argument types do not match"
    # firlatiyor (List[string] ve List[psobject] sorunsuz, List[object] degil).
    # Olculdu: toparlama her SessionStart'ta bu yuzden sessizce dusuyordu.
    return $items.ToArray()
}

function Set-BeyinQueueBaslatma {
    # Kuyruk ogesi ozetleyici BASLAYINCA degil SONUCLANINCA silinir (flush kendi siler/yeniler);
    # surec arada olurse is kaybolmaz. Surekli olen is slotu isgal etmesin diye baslatma sayilir.
    # Sayac AYRI dosyada ('<kayit>.baslatma'), kaydin ts'iyle: kuyruk kaydini yalniz Add-BeyinQueue yazar,
    # bu yuzden ayni anda gelen yeni istek eski gorunumle ezilemez. Kayit bu arada yenilendiyse $false.
    param([string]$File, [int]$Sayi, [string]$Ts = '')
    try {
        $o = Get-Content -LiteralPath $File -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
        if ($Ts -and [string]$o.ts -ne $Ts) { return $false }
        $null = Write-BeyinText -Path "$File.baslatma" -Text (@{ ts = [string]$o.ts; sayi = $Sayi } | ConvertTo-Json -Compress)
        return $true
    } catch { return $false }
}

function Remove-BeyinQueueItem {
    param([string]$File)
    foreach ($f in $File, "$File.baslatma") { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
}

# ============================================================================
# ALT SUREC BASLATMA  (flush / compile)
# ----------------------------------------------------------------------------
# Iki hata burada tek yerde cozuluyor:
#
#   a) -WorkingDirectory VERILMEDIGINDE cocuk surec kancanin cwd'sini, yani
#      KULLANICININ O ANKI PROJE KLASORUNU miras aliyordu. flush icindeki
#      'claude -p' orada calisip o projenin CLAUDE.md/MCP/skill yapilandirmasini
#      yukluyordu -- transkript etrafina cizdigimiz veri sinirini tamamen
#      atlayan bir talimat kanali. (Invoke-BeyinClaude ayrica kendi notr
#      cwd'sini kuruyor; bu ikinci savunma.)
#
#   b) Elle quoting: CommandLineToArgvW kurallarinda kapanis alintisinin hemen
#      onundeki ters-slash o alintiyi KACISLAR. Deger ters-slash ile bitiyorsa
#      (surucu koku: 'D:\') arguman parcalaniyordu. Olculdu: -ProjectPath "C:\"
#      cocukta 'C:"' olarak geliyordu. TrimEnd ile normalize ediliyor.
# ============================================================================

function Start-BeyinScript {
    param(
        [Parameter(Mandatory = $true)][string]$ScriptPath,
        [Parameter(Mandatory = $true)][string]$Vault,
        [hashtable]$Params = @{},
        # KOPUK (2026-11-07): sureci kancanin surec agacinin DISINDA baslat.
        # Olculdu: session-start'in baslattigi derleyicilerin 15'te 5'i hic sonuc
        # yazmadan oldu (kanca zaman asiminda ajan TUM agaci oldurur; Codex
        # JobObject/taskkill /T). Win32_Process.Create ile dogan surecin ebeveyni
        # WMI hizmetidir, kancanin agacinda degildir. Basarisizsa Start-Process'e duser.
        [switch]$Kopuk
    )
    if (-not (Test-Path -LiteralPath $ScriptPath)) { return $false }
    # TEST KOSUSU: kancalari gercek stdin ile kosan testler arka planda GERCEK ozet/derleme cagrisi baslatiyordu
    # (2026-12-25, ayri kopyada olculdu). WMI ile dogan surec ortami miras almaz; kapi bu yuzden burada.
    if ($env:BEYIN_TEST_MODELSIZ -eq '1' -and (Split-Path -Leaf $ScriptPath) -in @('flush.ps1', 'compile.ps1')) { return $false }

    $argList = New-Object System.Collections.Generic.List[string]
    $argList.Add('-NoProfile'); $argList.Add('-ExecutionPolicy'); $argList.Add('Bypass')
    $argList.Add('-File'); $argList.Add('"' + $ScriptPath.TrimEnd('\') + '"')
    foreach ($k in $Params.Keys) {
        $v = [string]$Params[$k]
        $argList.Add('-' + $k)
        # Sondaki ters-slash kapanis alintisini kacislar -> normalize et
        $argList.Add('"' + ($v -replace '\\+$', '') + '"')
    }
    if ($Kopuk) {
        try {
            $si = New-CimInstance -ClassName Win32_ProcessStartup -ClientOnly -Property @{ ShowWindow = [uint16]0 }
            $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -OperationTimeoutSec 5 -ErrorAction Stop -Arguments @{
                CommandLine               = ('powershell.exe ' + ($argList.ToArray() -join ' '))
                CurrentDirectory          = $Vault
                ProcessStartupInformation = $si
            }
            if ([int]$r.ReturnValue -eq 0) { return $true }
            Write-BeyinLog -Vault $Vault -Message "kopuk baslatma basarisiz ($(Split-Path -Leaf $ScriptPath)): Win32_Process.Create=$($r.ReturnValue), Start-Process'e dusuldu"
        } catch {
            Write-BeyinLog -Vault $Vault -Message "kopuk baslatma basarisiz ($(Split-Path -Leaf $ScriptPath)): $($_.Exception.Message), Start-Process'e dusuldu"
        }
    }
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList $argList.ToArray() `
            -WorkingDirectory ([WildcardPattern]::Escape($Vault)) -WindowStyle Hidden | Out-Null   # yolda [ ] varsa baslamiyordu
        return $true
    } catch {
        Write-BeyinLog -Vault $Vault -Message "alt surec baslatilamadi ($(Split-Path -Leaf $ScriptPath)): $($_.Exception.Message)"
        return $false
    }
}

# ============================================================================
# MERKEZI 'claude -p' CAGRISI
# ----------------------------------------------------------------------------
# Onceki surumde 'Get-Content | & $claude -p' seklinde dogrudan pipe vardi. Uc
# ciddi sorunu vardi:
#
#   a) Cocuk surec KANCANIN cwd'sini miras aliyordu, yani KULLANICININ O ANKI
#      PROJE KLASORUNU. Ozetleyici o projenin CLAUDE.md'sini, MCP sunucularini
#      ve skill'lerini yukluyordu. Bu, transkript etrafina cizdigimiz
#      <<<TRANSKRIPT>>> veri sinirini TAMAMEN ATLAYAN bir talimat kanali; ayrica
#      her ozette o projenin MCP sunucularini ayaga kaldirmak demek.
#   b) Zaman asimi YOKTU. Rate limit'te takilan gizli surec sonsuza kadar yasiyordu.
#      Cikis kodu ve stderr de hic okunmuyordu, yani "model bos dedi" ile
#      "model cevap vermedi" ayirt edilemiyordu -> derleyici basarisizligi
#      basari sayip gunu kalici olarak 'derlendi' isaretliyordu.
#   c) Encoding: bkz. dosya basi. Turkce '?' oluyordu.
#
# Bu fonksiyon ucunu birden kapatir ve @{ Ok; Out; Err; ExitCode; Reason } doner.
# ============================================================================

# ============================================================================
# OZETLEYICI IKI AJANLI  (2026-09-15, Faz 0.4 / 0.5)
# ----------------------------------------------------------------------------
# Motor iki ajanin oturumunu okuyordu ama OZETLEMEYI yalnizca 'claude -p'
# yapiyordu: Codex-only bir makinede kancalar calisir, kuyruk buyur, hicbir
# gunluk log yazilmaz. Simetri icin ikinci arka uc: 'codex exec'.
#
# Secim: $script:BeyinOzetleyici = 'auto' | 'claude' | 'codex'
#   auto   -> claude varsa claude, yoksa codex
#   BEYIN_OZETLEYICI ortam degiskeni bu degeri ezer (doktor -Derin iki arka ucu
#   ayri ayri sinamak icin bunu kullanir).
# ============================================================================
$script:BeyinOzetleyici = (Get-BeyinAyar 'BEYIN_OZETLEYICI' (Get-BeyinAyarVars 'BEYIN_OZETLEYICI')).ToLowerInvariant()
$script:BeyinCodexModel = Get-BeyinAyar 'BEYIN_CODEX_MODEL' (Get-BeyinAyarVars 'BEYIN_CODEX_MODEL')   # bos = codex varsayilani

function Get-BeyinCodexExe {
    # codex npm ile gelir: 'codex.cmd' shim + posix 'codex'. CreateProcess bir
    # .cmd dosyasini dogrudan calistiramaz; cmd.exe uzerinden gidilir. Bu
    # fonksiyon shim'in TAM yolunu doner ($null = yok).
    foreach ($ad in @('codex.cmd', 'codex.exe', 'codex')) {
        $c = Get-Command $ad -ErrorAction SilentlyContinue
        if ($c -and $c.Source -and (Test-Path -LiteralPath $c.Source)) { return [string]$c.Source }
    }
    return $null
}

function Get-BeyinNotrCwd {
    # Vault DISINDA, bos, yazilabilir bir calisma dizini (Invoke-BeyinClaude ile
    # ayni gerekce: hicbir projenin AGENTS.md/CLAUDE.md/MCP'sini miras alma).
    param([hashtable]$Paths)
    $tamVault = $null
    try { $tamVault = [System.IO.Path]::GetFullPath($Paths.Vault).TrimEnd('\', '/') } catch { }
    foreach ($kok in @($env:LOCALAPPDATA, [System.IO.Path]::GetTempPath())) {
        if ([string]::IsNullOrWhiteSpace($kok)) { continue }
        try {
            $aday = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($kok, 'beyin-engine-cwd'))
            if ($tamVault -and ($aday.TrimEnd('\','/').Equals($tamVault, [StringComparison]::OrdinalIgnoreCase) -or
                                $aday.StartsWith($tamVault + [System.IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase))) { continue }
            New-Item -ItemType Directory -Force -Path $aday -ErrorAction Stop | Out-Null
            return $aday
        } catch { continue }
    }
    return $null
}

function Invoke-BeyinCodex {
    # Invoke-BeyinClaude'un birebir aynasi. Ayni donus sekli:
    #   @{ Ok; Out; Err; ExitCode; Reason }
    # Farklar: 'codex exec' (etkilesimsiz), sandbox read-only, git-disi klasor
    # izni, son mesaj DOSYAYA yazdirilir (-o) - stdout olay/toplam satirlariyla
    # kirli oldugu icin.
    param(
        [Parameter(Mandatory = $true)][string]$Prompt,
        [Parameter(Mandatory = $true)][hashtable]$Paths,
        [string]$Model = '',
        [int]$TimeoutSeconds = 240
    )
    $codex = Get-BeyinCodexExe
    if (-not $codex) { return @{ Ok = $false; Out = ''; Err = ''; ExitCode = -1; Reason = 'cli-yok' } }
    $cwd = Get-BeyinNotrCwd -Paths $Paths
    if (-not $cwd) { return @{ Ok = $false; Out = ''; Err = 'notr calisma dizini yok'; ExitCode = -3; Reason = 'cwd-yok' } }

    $sonMesaj = [System.IO.Path]::Combine($cwd, 'codex-son-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.txt')
    $arg = 'exec -s read-only --skip-git-repo-check --color never -o "' + $sonMesaj + '"'
    if ($Model) { $arg += ' -m ' + $Model }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    if ($codex.ToLowerInvariant().EndsWith('.exe')) {
        $psi.FileName = $codex; $psi.Arguments = $arg
    } else {
        # .cmd shim: cmd.exe /d /s /c "<shim> <args>"
        $psi.FileName = [System.IO.Path]::Combine($env:SystemRoot, 'System32', 'cmd.exe')
        $psi.Arguments = '/d /s /c ""' + $codex + '" ' + $arg + '"'
    }
    $psi.WorkingDirectory       = $cwd
    $psi.UseShellExecute        = $false
    $psi.CreateNoWindow         = $true
    $psi.RedirectStandardInput  = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError  = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $psi.StandardErrorEncoding  = New-Object System.Text.UTF8Encoding($false)
    $psi.EnvironmentVariables['BEYIN_CHILD'] = '1'   # beyin kancalari alt surecte calismasin (olculdu: 26k token yakiyordu)
    $psi.EnvironmentVariables['AGENTCHEF_ROUTING_HINT'] = 'off'   # AgentChef yonlendirme satiri motorun kendi model cagrilarinda gereksiz
    $proc = $null
    try {
        $proc = [System.Diagnostics.Process]::Start($psi)
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Prompt)
        $proc.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $proc.StandardInput.BaseStream.Flush()
        $proc.StandardInput.Close()
        $tOut = $proc.StandardOutput.ReadToEndAsync()
        $tErr = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
            # AGACI OLDUR (2026-09-16, denetim): .cmd simi cmd.exe ile basladigi icin
            # $proc.Kill() yalniz sarmalayiciyi olduruyor, codex/node torunu yasamaya
            # devam ediyordu (olculdu). taskkill /T tum agaci kapatir.
            Stop-BeyinProcessTree -ProcessId $proc.Id
            $kErr = ''; try { if ($tErr.Wait(1000)) { $kErr = $tErr.Result } } catch { }
            $partialChars = -1
            try { if ($tOut.Wait(500)) { $partialChars = $tOut.Result.Length } } catch { }
            Write-BeyinLog -Vault $Paths.Vault -Message "codex: zaman asimi (${TimeoutSeconds}sn), surec agaci olduruldu (pid=$($proc.Id))"
            return @{ Ok = $false; Out = ''; Err = $kErr; ExitCode = -2; PartialChars = $partialChars; Reason = "zaman-asimi ${TimeoutSeconds}sn" }
        }
        $proc.WaitForExit()
        $out = ''; $err = ''
        try { $out = $tOut.Result } catch { }
        try { $err = $tErr.Result } catch { }
        $code = $proc.ExitCode
        # Son mesaj dosyasi varsa o kazanir (temiz); yoksa stdout'a dus.
        $son = ''
        try { if (Test-Path -LiteralPath $sonMesaj) { $son = [System.IO.File]::ReadAllText($sonMesaj, (New-Object System.Text.UTF8Encoding($false))) } } catch { }
        if ($code -ne 0) { return @{ Ok = $false; Out = $out; Err = $err; ExitCode = $code; Reason = 'cikis-kodu' } }
        $metin = if (-not [string]::IsNullOrWhiteSpace($son)) { $son } else { $out }
        if ([string]::IsNullOrWhiteSpace($metin)) { return @{ Ok = $false; Out = ''; Err = $err; ExitCode = 0; Reason = 'bos-yanit' } }
        return @{ Ok = $true; Out = $metin.Trim(); Err = $err; ExitCode = 0; Reason = 'ok' }
    } catch {
        return @{ Ok = $false; Out = ''; Err = $_.Exception.Message; ExitCode = -3; Reason = 'istisna' }
    } finally {
        if ($proc) { try { $proc.Dispose() } catch { } }
        try { if (Test-Path -LiteralPath $sonMesaj) { Remove-Item -LiteralPath $sonMesaj -Force -ErrorAction SilentlyContinue } } catch { }
    }
}

function Stop-BeyinProcessTree {
    # Bir surec ve TUM torunlari (cmd.exe simi -> codex -> node). taskkill /T /F.
    param([int]$ProcessId)
    if ($ProcessId -le 0) { return }
    try { & (Join-Path $env:SystemRoot 'System32\taskkill.exe') /PID $ProcessId /T /F 2>$null | Out-Null } catch { }
    try { $pr = [System.Diagnostics.Process]::GetProcessById($ProcessId); if ($pr -and -not $pr.HasExited) { $pr.Kill() } } catch { }
}

function Invoke-BeyinGit {
    param([string]$Vault = (Get-Location).Path, [Parameter(Mandatory = $true)][string[]]$ArgumentList, [ValidateRange(1,300)][int]$TimeoutSeconds = 15)
    $git = (Get-Command git.exe -ErrorAction Stop).Source
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $git
    $quote = { param($s) '"' + ([string]$s).Replace('"','\"') + '"' }
    $psi.Arguments = '-C ' + (& $quote $Vault) + ' ' + (($ArgumentList | ForEach-Object { & $quote $_ }) -join ' ')
    $psi.WorkingDirectory = $Vault
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $psi.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)
    $psi.EnvironmentVariables['GIT_TERMINAL_PROMPT'] = '0'
    $proc = $null
    try {
        $proc = [Diagnostics.Process]::Start($psi)
        $proc.StandardInput.Close()
        $outTask = $proc.StandardOutput.ReadToEndAsync(); $errTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
            Stop-BeyinProcessTree -ProcessId $proc.Id
            return @{ Ok = $false; TimedOut = $true; ExitCode = -2; Out = ''; Err = "git zaman asimi (${TimeoutSeconds}sn)" }
        }
        $proc.WaitForExit()
        return @{ Ok = ($proc.ExitCode -eq 0); TimedOut = $false; ExitCode = $proc.ExitCode; Out = $outTask.Result; Err = $errTask.Result }
    } catch { return @{ Ok = $false; TimedOut = $false; ExitCode = -3; Out = ''; Err = $_.Exception.Message } }
    finally { if ($proc) { $proc.Dispose() } }
}

function Get-BeyinModelBackend {
    # Hangi arka uc kullanilacak. 'claude' | 'codex' | '' (hicbiri).
    $sec = $script:BeyinOzetleyici
    $cl = [bool](Get-BeyinClaudeExe)
    $cx = [bool](Get-BeyinCodexExe)
    switch ($sec) {
        'claude' { if ($cl) { return 'claude' } else { return '' } }
        'codex'  { if ($cx) { return 'codex' }  else { return '' } }
        default  { if ($cl) { return 'claude' } elseif ($cx) { return 'codex' } else { return '' } }
    }
}

function Invoke-BeyinModel {
    # TEK GIRIS NOKTASI. Cagiranlar arka ucu bilmez; donen hashtable'da
    # Backend alani vardir (makbuz ve log icin).
    param(
        [Parameter(Mandatory = $true)][string]$Prompt,
        [Parameter(Mandatory = $true)][hashtable]$Paths,
        [string]$Model = 'haiku',
        [int]$TimeoutSeconds = 240,
        [switch]$OlcJson   # E19: yalniz claude arka ucu; Codex'te Usage bos kalir
    )
    $b = Get-BeyinModelBackend
    if ($b -eq 'claude') {
        $r = Invoke-BeyinClaude -Prompt $Prompt -Paths $Paths -Model $Model -TimeoutSeconds $TimeoutSeconds -OlcJson:$OlcJson
    } elseif ($b -eq 'codex') {
        $r = Invoke-BeyinCodex -Prompt $Prompt -Paths $Paths -Model $script:BeyinCodexModel -TimeoutSeconds $TimeoutSeconds
    } else {
        $r = @{ Ok = $false; Out = ''; Err = ''; ExitCode = -1; Reason = 'cli-yok' }
    }
    $r['Backend'] = $(if ($b) { $b } else { 'yok' })
    return $r
}

function Test-BeyinModelAuth {
    # Butce HARCAMADAN oturum kontrolu. Zamanlayici (Faz 5) bunu kullanir.
    #   claude auth status  -> JSON, loggedIn (dogrulandi)
    #   codex login status  -> "Logged in ..." (dogrulandi)
    # Donus: @{ Ok; Kesin; Backend; Detay }
    #
    # KESIN ALANI NEDEN VAR (2026-09-18, ilk gercek gece kosusunda olculdu):
    # eskiden zaman asimi da Ok=$false donuyordu ve cagiran taraf bunu
    # 'kimlik yok' diye raporluyordu. Gece gorevlerinden 'derle' (03:00) ve
    # 'topla-uygula' (03:20) tam olarak boyle dustu: oturum ACIKTI, kontrol
    # soguk baslangicta 20 sn tavanini asmisti. Kullaniciya 'yeniden oturum
    # ac' deniyordu ve gece derlemesi sessizce hic calismiyordu.
    #
    #   Ok=$true,  Kesin=$true   oturum acik
    #   Ok=$false, Kesin=$true   oturum GERCEKTEN yok (CLI yok / loggedIn=false)
    #   Ok=$false, Kesin=$false  KONTROL SONUCLANMADI (zaman asimi, hata,
    #                            ayristirilamayan cikti) - cagiran taraf buna
    #                            'kimlik yok' muamelesi YAPMAMALI.
    param([int]$TimeoutSeconds = 20)
    $b = Get-BeyinModelBackend
    if (-not $b) { return @{ Ok = $false; Kesin = $true; Backend = 'yok'; Detay = 'ne claude ne codex CLI var' } }
    try {
        if ($b -eq 'claude') {
            $exe = Get-BeyinClaudeExe
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName = $exe; $psi.Arguments = 'auth status'
        } else {
            $exe = Get-BeyinCodexExe
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            if ($exe.ToLowerInvariant().EndsWith('.exe')) { $psi.FileName = $exe; $psi.Arguments = 'login status' }
            else { $psi.FileName = [System.IO.Path]::Combine($env:SystemRoot, 'System32', 'cmd.exe'); $psi.Arguments = '/d /s /c ""' + $exe + '" login status"' }
        }
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $psi.EnvironmentVariables['BEYIN_CHILD'] = '1'
        $psi.EnvironmentVariables['AGENTCHEF_ROUTING_HINT'] = 'off'   # AgentChef yonlendirme satiri motorun kendi model cagrilarinda gereksiz
        $proc = [System.Diagnostics.Process]::Start($psi)
        $tOut = $proc.StandardOutput.ReadToEndAsync(); $tErr = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) { Stop-BeyinProcessTree -ProcessId $proc.Id; return @{ Ok = $false; Kesin = $false; Backend = $b; Detay = 'zaman asimi (kontrol sonuclanmadi)' } }
        $out = ''; try { $out = $tOut.Result } catch { }
        $err = ''; try { $err = $tErr.Result } catch { }
        $metin = $out + ' ' + $err
        if ($b -eq 'claude') {
            $ok = [regex]::IsMatch($metin, '"loggedIn"\s*:\s*true', $script:BeyinRxCI)
            # Ciktida loggedIn alani HIC yoksa karar verilemez: 'false' gormek
            # ile 'hic gormemek' ayni sey degil (CLI cikti bicimi degismis olabilir).
            $kesin = [regex]::IsMatch($metin, '"loggedIn"', $script:BeyinRxCI)
            return @{ Ok = $ok; Kesin = $kesin; Backend = 'claude'; Detay = $(if ($ok) { 'oturum acik' } else { 'oturum yok (claude auth status loggedIn=false)' }) }
        } else {
            $ok = [regex]::IsMatch($metin, 'logged in', $script:BeyinRxCI) -and -not [regex]::IsMatch($metin, 'not logged in', $script:BeyinRxCI)
            $kesin = [regex]::IsMatch($metin, 'logged in', $script:BeyinRxCI)
            return @{ Ok = $ok; Kesin = $kesin; Backend = 'codex'; Detay = $(if ($ok) { 'oturum acik' } else { 'oturum yok (codex login status)' }) }
        }
    } catch { return @{ Ok = $false; Kesin = $false; Backend = $b; Detay = "kontrol hatasi: $($_.Exception.Message)" } }
}

# E42 (2026-12-10): metindeki goreli tarih ifadelerini dondurur (kucuk harf, tekil). Bos dizi = temiz.
function Get-BeyinGoreliTarih {
    param([string]$Text)
    if (-not $Text) { return @() }
    $re = '(?i)(?<![\p{L}])(d[uü]n|bug[uü]n|yar[ıi]n|[oö]b[uü]r g[uü]n|ge[cç]en (hafta|ay)|bu (hafta|sabah|ak[sş]am)|yesterday|today|tomorrow|last week)(?![\p{L}])'
    $m = [regex]::Matches($Text, $re)
    return @($m | ForEach-Object { $_.Value.ToLowerInvariant() } | Select-Object -Unique)
}

function Test-BeyinOzetBicimi {
    # Ozetleyici ciktisi istenen bicimde mi (2026-10-12)? Model bazen transkripti
    # "prompt injection" sayip REDDEDIYOR ya da serbest metin donuyor; bu metin
    # eskiden normal ozet gibi gunluk loga yaziliyor, watermark ilerliyor ve o
    # transkript parcasi kayboluyordu (olculdu: 2026-10-06 ve 2026-10-09, iki blok).
    # Gecerli ozet '**Ne konusuldu:**' basligini tasir (model 's' yerine 'ş' de yazar).
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    return [regex]::IsMatch($Text, '\*\*\s*Ne\s+konu[sş]uldu\s*:?\s*\*\*', $script:BeyinRxCI)
}

function Get-BeyinFailDetail {
    # Bir basarisiz Invoke-BeyinClaude sonucundan LOGA YAZILABILIR tek satirlik
    # sebep uretir.
    #
    # NEDEN VAR (olculdu 2026-08-30): engine.log dolusu
    #   "flush: BASARISIZ (cikis-kodu, exit=1) - is kuyruga alindi"
    # satiri vardi ve HICBIRI nedenini soylemiyordu. Cagiranlar yalnizca
    # $res.Err'i logluyordu; oysa 'claude -p' basarisiz oldugunda mesaji
    # cogu zaman STDOUT'a yaziyor ve stderr bos kaliyor. Yani teshis bilgisi
    # yakalaniyor, hashtable'da duruyor ve sonra ATILIYORDU.
    #
    # Sonuc: kuyruk 23 ogeye ciktigi halde kimse sebebini goremiyordu.
    # [KIMLIK] (2026-09-15, Faz 0.5): oturum yoksa cagri hizmet ALMADI - butce
    # geri verilir (Restore-BeyinBudget) ve zamanlayici "kimlik gecersiz" der.
    # ABONELIK (2026-12-18, olculdu 00:16 uc flush): 'Claude Code can't use your Claude
    # subscription ... payment is past due' hesap durumudur, motor arizasi degil; kimlik
    # sinifina girer (butce iade, deneme sayilmaz, doktor kirmizi saymaz).
    param([hashtable]$Result, [int]$MaxLen = 300)
    $__metin = (([string]$Result.Err) + ' ' + ([string]$Result.Out))
    if ([regex]::IsMatch($__metin, 'not logged in|please run /login|please log in|authentication|unauthori[sz]ed|invalid api key|login status|can.t use your Claude subscription|payment is past due|plan has ended', $script:BeyinRxCI)) {
        return ' [KIMLIK] oturum yok / kimlik gecersiz - yeniden denemekle gecmez, giris yap'
    }

    # IKI AKIS BIRLIKTE (2026-10-06): eskiden stdout'a yalniz stderr BOSKEN
    # bakiliyordu. CLI stderr'e bir UYARI bastiginda (taninmayan arac adi gibi) asil
    # mesaj stdout'ta kalip atiliyordu ve asagidaki KOTA etiketi yalniz gorunen
    # parcaya bakildigi icin eslesmiyordu (36 limit hatasi 'cikis-kodu' sayildi,
    # bkz. Get-BeyinClaudeArgs). Simdi siniflama BIRLESIK metinde; gosterimde iki
    # akis da var, sinyal tasiyan akis once gelir ki kesmede kaybolmasin.
    $errT = (([string]$Result.Err) -replace '\s+', ' ').Trim()
    $outT = (([string]$Result.Out) -replace '\s+', ' ').Trim()
    if (-not $errT -and -not $outT) { return ' | (cikti yok)' }

    # Kota/limit basarisizligini AYRI etiketle: bu, yeniden denemekle gecmez.
    # Motor duvara vurup vurmadigini boyle ayirt eder.
    # DESENLER RESMI HATA DIZELERINDEN TURETILDI (code.claude.com/docs/en/errors,
    # kontrol 2026-08-31). Onceki liste TAHMINE dayaniyordu ve olculdu ki alti
    # resmi dizeden BESINI kaciriyordu:
    #     "You've hit your session limit"   -> kaciriyordu
    #     "You've hit your weekly limit"    -> kaciriyordu
    #     "You've hit your Opus limit"      -> kaciriyordu
    #     "Credit balance is too low"       -> kaciriyordu
    #     "spend limit reached"             -> kaciriyordu
    #     "rate limit exceeded"             -> yakaliyordu
    #
    # Bu ayrimin onemi: motor "tekrar denemek ISE YARAMAZ" (kota) ile "yarayabilir"
    # (gecici hata) arasinda karar veriyor. Kota hatasi genel hata sanilirsa is
    # kuyrukta bosuna donup spawn slotu yakar.
    #
    # Resmi belge ayrica sunu soyluyor: cikis kodlari hata TURUNU ayirt ETMIYOR,
    # stderr ayiklamak gerekiyor. Yani buradaki yaklasim dogru, eksik olan
    # yalnizca dize listesiydi.
    # tr-TR: '(?i)' -match buyuk 'I' iceren mesajlari kacirir (RATE LIMIT). Test-BeyinMatch kultur-bagimsiz.
    # 2026-11-30: "You've hit your 5-hour limit" '[a-z]*' ile eslesmiyordu (rakam+tire); 20 flush 'cikis-kodu' sayildi.
    $kotaRx = 'usage limit|rate limit|quota|too many requests|\b429\b|overloaded|hit your [\w-]*\s?limit|credit balance is too low|spend limit'
    $kota = Test-BeyinMatch -Text $__metin -Pattern $kotaRx
    $parts = New-Object System.Collections.Generic.List[string]
    if ($errT) { $parts.Add('stderr: ' + $errT) }
    if ($outT) {
        if ($kota -and $errT -and -not (Test-BeyinMatch -Text $errT -Pattern $kotaRx)) { $parts.Insert(0, 'stdout: ' + $outT) }
        else { $parts.Add('stdout: ' + $outT) }
    }
    $onEk = $(if ($kota) { '[KOTA/LIMIT] ' } else { '' })
    if ($parts.Count -eq 2) {
        $yer = [math]::Max(2, $MaxLen - $onEk.Length - 3)
        $a = $parts[0]; $b = $parts[1]
        if ($a.Length + $b.Length -gt $yer) {
            $yari = [int][math]::Floor($yer / 2)
            if ($a.Length -le $yari) { $b = $b.Substring(0, [math]::Max(0, $yer - $a.Length)) }
            elseif ($b.Length -le $yari) { $a = $a.Substring(0, [math]::Max(0, $yer - $b.Length)) }
            else { $a = $a.Substring(0, $yari); $b = $b.Substring(0, $yer - $yari) }
        }
        $d = $a + ' ; ' + $b
    } else { $d = $parts[0] }
    $d = $onEk + $d
    if ($d.Length -gt $MaxLen) { $d = $d.Substring(0, $MaxLen) }
    return ' | ' + $d
}

# MODEL LIMITI ERTELEME (2026-10-06, AgentSpace limitDetect/resumeDaemon dersi).
# Limit mesajindan 'ne zaman tekrar denenir' cikarilir; o saate kadar ozetleyici
# denenmez (is kuyrukta bekler, butce yakilmaz). Ilk basarili flush/compile
# kaydi temizler. Bulunamazsa +60 dk; tavan +24 saat.
function Get-BeyinLimitReset {
    param([string]$Text, [datetime]$Simdi = (Get-Date))
    $r = @{ Ok = $false; Until = $Simdi.AddMinutes(60); Kaynak = 'varsayilan-60dk' }
    if ([string]::IsNullOrWhiteSpace($Text)) { return $r }
    $t = [string]$Text
    $inv = [Globalization.CultureInfo]::InvariantCulture
    try {
        # 1) Goreli: 'try again in 2 hours', 'resets in 45 minutes', 'retry after 120 seconds', 'Retry-After: 120'
        $m = [regex]::Match($t, '(?i)(?:try again|retry|resets?|available)\s+(?:in|after)\s+(\d+)\s*(hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)\b')
        if ($m.Success) {
            $n = [double]$m.Groups[1].Value; $birim = $m.Groups[2].Value.ToLowerInvariant()
            $dk = $(if ($birim.StartsWith('h')) { $n * 60 } elseif ($birim.StartsWith('m')) { $n } else { $n / 60.0 })
            $r.Until = $Simdi.AddMinutes([math]::Max(1, $dk)); $r.Ok = $true; $r.Kaynak = 'goreli'
        }
        if (-not $r.Ok) {
            $m = [regex]::Match($t, '(?i)retry-after\s*[:=]\s*(\d+)')
            if ($m.Success) { $r.Until = $Simdi.AddSeconds([math]::Max(60, [double]$m.Groups[1].Value)); $r.Ok = $true; $r.Kaynak = 'retry-after' }
        }
        # 2) Epoch: Codex rate_limits 'resets_at': 1791234567
        if (-not $r.Ok) {
            $m = [regex]::Match($t, '(?i)resets?_?at"?\s*[:=]\s*(\d{10})\b')
            if ($m.Success) { $r.Until = [DateTimeOffset]::FromUnixTimeSeconds([int64]$m.Groups[1].Value).LocalDateTime; $r.Ok = $true; $r.Kaynak = 'epoch' }
        }
        # 3) ISO-8601 zaman damgasi
        if (-not $r.Ok) {
            $m = [regex]::Match($t, '\b(20\d{2}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2}))')
            if ($m.Success) { $r.Until = ([DateTimeOffset]::Parse($m.Groups[1].Value, $inv)).LocalDateTime; $r.Ok = $true; $r.Kaynak = 'iso' }
        }
        # 4a) Tarih + saat (2026-10-06): haftalik limit 'resets Sep 28, 4am' (yerel; gecmisse gelecek yil).
        # Eskiden saat dali 'resets Sep' gorup eslesmiyor, +60 dk varsayilana dusuyordu.
        if (-not $r.Ok) {
            $m = [regex]::Match($t, '(?i)\bresets?\s+(?:at\s+|on\s+)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{1,2}),?\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b')
            if ($m.Success) {
                $ay = [array]::IndexOf([string[]]@('jan','feb','mar','apr','may','jun','jul','aug','sep','oct','nov','dec'), $m.Groups[1].Value.ToLowerInvariant()) + 1
                $gun = [int]$m.Groups[2].Value; $sa = [int]$m.Groups[3].Value
                $dkk = $(if ($m.Groups[4].Value) { [int]$m.Groups[4].Value } else { 0 })
                $ap = $m.Groups[5].Value.ToLowerInvariant()
                if ($ap -eq 'pm' -and $sa -lt 12) { $sa += 12 } elseif ($ap -eq 'am' -and $sa -eq 12) { $sa = 0 }
                if ($ay -ge 1 -and $gun -ge 1 -and $gun -le [DateTime]::DaysInMonth($Simdi.Year, $ay) -and $sa -le 23 -and $dkk -le 59) {
                    $hedef = New-Object DateTime($Simdi.Year, $ay, $gun, $sa, $dkk, 0)
                    if ($hedef -le $Simdi) { $hedef = $hedef.AddYears(1) }
                    $r.Until = $hedef; $r.Ok = $true; $r.Kaynak = 'tarih'
                }
            }
        }
        # 4) Saat: 'resets at 3pm', 'resets 3:30 PM', 'reset at 15:00' (yerel saat; gecmisse yarin)
        if (-not $r.Ok) {
            $m = [regex]::Match($t, '(?i)\bresets?\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b')
            if (-not $m.Success) { $m = [regex]::Match($t, '(?i)\bresets?\s+(?:at\s+)?(\d{1,2}):(\d{2})()\b') }
            if ($m.Success) {
                $sa = [int]$m.Groups[1].Value
                $dkk = $(if ($m.Groups[2].Value) { [int]$m.Groups[2].Value } else { 0 })
                $ap = $m.Groups[3].Value.ToLowerInvariant()
                if ($ap -eq 'pm' -and $sa -lt 12) { $sa += 12 } elseif ($ap -eq 'am' -and $sa -eq 12) { $sa = 0 }
                if ($sa -le 23 -and $dkk -le 59) {
                    $hedef = $Simdi.Date.AddHours($sa).AddMinutes($dkk)
                    if ($hedef -le $Simdi) { $hedef = $hedef.AddDays(1) }
                    $r.Until = $hedef; $r.Ok = $true; $r.Kaynak = 'saat'
                }
            }
        }
    } catch { }
    if ($r.Until -gt $Simdi.AddHours(24)) { $r.Until = $Simdi.AddHours(24) }
    if ($r.Until -lt $Simdi.AddMinutes(1)) { $r.Until = $Simdi.AddMinutes(1) }
    return $r
}

function Set-BeyinLimitErtele {
    param([hashtable]$Paths, [datetime]$Until, [string]$Kaynak = '', [string]$Backend = '', [string]$Ornek = '')
    try {
        $inv = [Globalization.CultureInfo]::InvariantCulture
        $ornekM = ''
        if ($Ornek) {
            $pr = Protect-BeyinSecrets -Text $Ornek -Vault $Paths.Vault
            if ([int]$pr.Failed -eq 0) { $ornekM = [string]$pr.Text; if ($ornekM.Length -gt 120) { $ornekM = $ornekM.Substring(0, 120) } }
        }
        $o = [ordered]@{ v = 1; until = $Until.ToString('o', $inv); kaynak = $Kaynak; backend = $Backend; ts = (Get-Date).ToString('o', $inv); ornek = $ornekM }
        Write-BeyinText -Path (Join-Path $Paths.ScrState 'limit-ertele.json') -Text (ConvertTo-Json -InputObject $o -Compress)
        return $true
    } catch { return $false }
}

function Test-BeyinLimitErtele {
    param([hashtable]$Paths)
    $r = @{ Aktif = $false; Until = $null; Kaynak = '' }
    try {
        $f = Join-Path $Paths.ScrState 'limit-ertele.json'
        if (-not (Test-Path -LiteralPath $f)) { return $r }
        $o = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
        $u = [datetime]::Parse([string]$o.until, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
        if ($u.Kind -eq [DateTimeKind]::Utc) { $u = $u.ToLocalTime() }
        if ($u -gt (Get-Date)) { $r.Aktif = $true; $r.Until = $u; $r.Kaynak = [string]$o.kaynak }
    } catch { }
    return $r
}

function Clear-BeyinLimitErtele {
    param([hashtable]$Paths)
    try { $f = Join-Path $Paths.ScrState 'limit-ertele.json'; if (Test-Path -LiteralPath $f) { [IO.File]::Delete($f) } } catch { }
}

# ============================================================================
# MALIYET OLCUMU (2026-10-06, AgentSpace token cost dersi; BB1)
# ----------------------------------------------------------------------------
# Kaynak: Claude Code transkriptindeki assistant satirlarinin message.usage alani
# (ayni yanit birden cok satira bolunur, message.id ile TEKILLESTIRILIR) ve Codex
# rollout'undaki token_count olayinin KUMULATIF total_token_usage alani (son deger
# eksi onceki olcum). Ikisi de RESMI OLMAYAN bicimlerdir: beklenen alan yoksa satir
# 'taninmayan' sayilir, tahmin uretilmez. Dolar degeri API ESDEGERIDIR (fiyat.json).
# ============================================================================
$script:BeyinFiyatOnbellek = $null

function Get-BeyinFiyatTablosu {
    param([hashtable]$Paths)
    if ($script:BeyinFiyatOnbellek) { return $script:BeyinFiyatOnbellek }
    $r = @{ Ok = $false; Tarih = ''; Modeller = @(); Hata = '' }
    try {
        $f = Join-Path $Paths.Vault 'motor\scripts\fiyat.json'
        $o = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
        $r.Tarih = [string]$o.tarih
        # Uzun onek once: 'claude-opus-5-5' 'claude-opus-5'ten once eslesmeli.
        $r.Modeller = @($o.modeller | Sort-Object { ([string]$_.onek).Length } -Descending)
        $r.Ok = ($r.Modeller.Count -gt 0)
    } catch { $r.Hata = $_.Exception.Message }
    $script:BeyinFiyatOnbellek = $r
    return $r
}

function Get-BeyinUsdTahmini {
    # $null = bu model icin fiyat yok (Codex/bilinmeyen). Jeton alanlari:
    # In (onbelleksiz girdi), Out, Cw5, Cw1h (onbellek yazma), Cr (onbellek okuma).
    param($Tablo, [string]$Model, [double]$In, [double]$Out, [double]$Cw5, [double]$Cw1h, [double]$Cr, [bool]$Fast = $false)
    if (-not $Tablo -or -not $Tablo.Ok -or -not $Model) { return $null }
    $m = $null
    foreach ($x in $Tablo.Modeller) { if ($Model.StartsWith([string]$x.onek, [StringComparison]::OrdinalIgnoreCase)) { $m = $x; break } }
    if (-not $m) { return $null }
    $g = [double]$m.girdi
    $usd = ($In * $g + $Out * [double]$m.cikti + $Cw5 * $g * 1.25 + $Cw1h * $g * 2.0 + $Cr * [double]$m.okuma) / 1000000.0
    if ($Fast -and $m.hizliCarpan) { $usd *= [double]$m.hizliCarpan }
    return $usd
}

function Measure-BeyinTranscriptUsage {
    # Bir transkriptin $Offset'ten sonrasini okur. Doner:
    #   Ok, Offset (son TAM satirin sonu), SonId, Kayitlar (claude), Taninmayan,
    #   CodexToplam @{In;Cr;Out} + CodexTs + Model (codex), Cwd, SessionId.
    # Claude: yalniz '"usage"' iceren assistant satirlari ayristirilir (ConvertFrom-Json
    # YOK; 2 GB'lik ilk tarama icin satir basina regex). Codex: kumulatif sayac
    # oldugu icin dosyanin yalniz SONU okunur (once 2 MB, bulunamazsa 8 MB).
    param([string]$Path, [string]$Agent, [long]$Offset = 0, [string]$SonId = '')
    $r = @{ Ok = $false; Offset = $Offset; SonId = $SonId; Kayitlar = (New-Object System.Collections.Generic.List[object])
            Taninmayan = 0; CodexToplam = $null; CodexTs = ''; Model = ''; Cwd = ''; SessionId = ''; Hata = '' }
    $fs = $null
    try {
        $fs = New-Object System.IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        $boy = $fs.Length
        if ($boy -lt $Offset) { $Offset = 0; $r.SonId = '' }   # dosya kisaldi/yeniden yazildi
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        if ($Agent -eq 'codex') {
            if ($Offset -eq 0) {
                $bas = New-Object byte[] ([int][math]::Min(262144, $boy))
                $null = $fs.Read($bas, 0, $bas.Length)
                $t0 = $utf8.GetString($bas)
                $mc = [regex]::Match($t0, '"cwd":"((?:[^"\\]|\\.)*)"')
                if ($mc.Success) { $r.Cwd = ($mc.Groups[1].Value -replace '\\\\', '\') }
                $ms = [regex]::Match($t0, '"session_id":"([^"]+)"')
                if ($ms.Success) { $r.SessionId = $ms.Groups[1].Value }
                $mt0 = [regex]::Match($t0, '"type":"turn_context"[\s\S]{0,4000}?"model":"([^"]+)"')
                if ($mt0.Success) { $r.Model = $mt0.Groups[1].Value }
            }
            $tamSon = $Offset
            foreach ($kuyruk in @(2MB, 8MB)) {
                $bas = [long][math]::Max($Offset, $boy - $kuyruk)
                if ($bas -ge $boy) { break }
                $n = [int]($boy - $bas)
                $buf = New-Object byte[] $n
                $null = $fs.Seek($bas, [IO.SeekOrigin]::Begin)
                $okunan = 0; while ($okunan -lt $n) { $k = $fs.Read($buf, $okunan, $n - $okunan); if ($k -le 0) { break }; $okunan += $k }
                # Etkin oturum son JSON satirini yaziyor olabilir. Ofset bayt cinsinden tutulur.
                $tam = [Array]::LastIndexOf($buf, [byte]10) + 1
                if ($tam -lt $okunan -and ($tam -gt 0 -or $bas -eq $Offset) -and ($okunan - $tam) -le 65536) {
                    # Satir sonu olmayan tamamlanmis son sayaci da kabul et.
                    $sonSatir = $utf8.GetString($buf, $tam, $okunan - $tam)
                    if ($sonSatir.Contains('"total_token_usage":{') -and $sonSatir.TrimEnd().EndsWith('}')) {
                        try {
                            $sonNesne = ConvertFrom-Json -InputObject $sonSatir -ErrorAction Stop
                            if ($sonNesne.payload.type -eq 'token_count') { $tam = $okunan }
                        } catch { }
                    }
                }
                if ($tam -eq 0) { continue }
                $tamSon = $bas + $tam
                $t = $utf8.GetString($buf, 0, $tam)
                $i = $t.LastIndexOf('"total_token_usage":{')
                if ($i -ge 0) {
                    $sat0 = $t.LastIndexOf("`n", $i) + 1
                    $sat = $t.Substring($sat0, [math]::Min(4000, $t.Length - $sat0))
                    $u = $t.Substring($i, [math]::Min(600, $t.Length - $i))
                    $mi = [regex]::Match($u, '"input_tokens":(\d+)'); $mk = [regex]::Match($u, '"cached_input_tokens":(\d+)'); $mo = [regex]::Match($u, '"output_tokens":(\d+)')
                    if ($mi.Success -and $mo.Success) {
                        $inT = [double]$mi.Groups[1].Value; $crT = $(if ($mk.Success) { [double]$mk.Groups[1].Value } else { 0 })
                        $crT = [math]::Min($inT, [double]$crT)
                        $r.CodexToplam = @{ In = [math]::Max(0, $inT - $crT); Cr = $crT; Out = [double]$mo.Groups[1].Value }
                        $mt = [regex]::Match($sat, '"timestamp":"([^"]+)"'); if ($mt.Success) { $r.CodexTs = $mt.Groups[1].Value }
                    } else { $r.Taninmayan++ }
                    $j = $t.LastIndexOf('"type":"turn_context"')
                    if ($j -ge 0) { $mm = [regex]::Match($t.Substring($j, [math]::Min(4000, $t.Length - $j)), '"model":"([^"]+)"'); if ($mm.Success) { $r.Model = $mm.Groups[1].Value } }
                    break
                }
            }
            $r.Offset = $tamSon; $r.Ok = $true
            return $r
        }

        # --- Claude: Offset'ten sona, parca parca, yalniz tam satirlar ---
        $null = $fs.Seek($Offset, [IO.SeekOrigin]::Begin)
        $buf = New-Object byte[] (8MB)
        $artik = New-Object System.IO.MemoryStream
        $sonId = $r.SonId
        while ($true) {
            $k = $fs.Read($buf, 0, $buf.Length)
            if ($k -le 0) { break }
            $son = [Array]::LastIndexOf($buf, [byte]10, $k - 1)
            if ($son -lt 0) { $artik.Write($buf, 0, $k); continue }
            $artik.Write($buf, 0, $son + 1)
            $parca = $utf8.GetString($artik.GetBuffer(), 0, [int]$artik.Length)
            $tamBayt = [long]$artik.Length
            $artik.SetLength(0)
            if ($son + 1 -lt $k) { $artik.Write($buf, $son + 1, $k - $son - 1) }
            foreach ($sat in $parca.Split("`n")) {
                if ($sat.IndexOf('"usage":{', [StringComparison]::Ordinal) -lt 0) { continue }
                if ($sat.IndexOf('"type":"assistant"', [StringComparison]::Ordinal) -lt 0) { continue }
                $im = $sat.IndexOf('"message":{', [StringComparison]::Ordinal)
                $iu = $sat.LastIndexOf('"usage":{', [StringComparison]::Ordinal)
                if ($im -lt 0 -or $iu -lt $im) { $r.Taninmayan++; continue }
                $msg = $sat.Substring($im, [math]::Min(400, $sat.Length - $im))
                $mId = [regex]::Match($msg, '"id":"(msg_[A-Za-z0-9_]+)"')
                $mMo = [regex]::Match($msg, '"model":"([^"]+)"')
                $model = $(if ($mMo.Success) { $mMo.Groups[1].Value } else { '' })
                if ($model.StartsWith('<')) { continue }   # <synthetic> API hata satiri
                $id = $(if ($mId.Success) { $mId.Groups[1].Value } else { '' })
                if ($id -and $id -eq $sonId) { continue }   # ayni yanitin devam satiri
                $u = $sat.Substring($iu, [math]::Min(1500, $sat.Length - $iu))
                $mi = [regex]::Match($u, '"input_tokens":(\d+)'); $mo = [regex]::Match($u, '"output_tokens":(\d+)')
                if (-not ($mi.Success -and $mo.Success)) { $r.Taninmayan++; continue }
                $mcw = [regex]::Match($u, '"cache_creation_input_tokens":(\d+)'); $mcr = [regex]::Match($u, '"cache_read_input_tokens":(\d+)')
                $m1h = [regex]::Match($u, '"ephemeral_1h_input_tokens":(\d+)')
                $mSp = [regex]::Match($u, '"speed":"(\w+)"')
                $cw = $(if ($mcw.Success) { [double]$mcw.Groups[1].Value } else { 0 })
                $cw1h = $(if ($m1h.Success) { [math]::Min($cw, [double]$m1h.Groups[1].Value) } else { 0 })
                $in = [double]$mi.Groups[1].Value; $cr = $(if ($mcr.Success) { [double]$mcr.Groups[1].Value } else { 0 })
                $its = $sat.LastIndexOf('"timestamp":"', [StringComparison]::Ordinal)
                $ts = $(if ($its -ge 0) { $e = $sat.IndexOf('"', $its + 13); $sat.Substring($its + 13, $e - $its - 13) } else { '' })
                if (-not $r.SessionId) { $mS = [regex]::Match($sat, '"sessionId":"([^"]+)"'); if ($mS.Success) { $r.SessionId = $mS.Groups[1].Value } }
                if (-not $r.Cwd) { $mC = [regex]::Match($sat, '"cwd":"((?:[^"\\]|\\.)*)"'); if ($mC.Success) { $r.Cwd = ($mC.Groups[1].Value -replace '\\\\', '\') } }
                $r.Kayitlar.Add(@{ Ts = $ts; Model = $model; In = $in; Out = [double]$mo.Groups[1].Value; Cw5 = $cw - $cw1h; Cw1h = $cw1h; Cr = $cr
                                   Fast = ($mSp.Success -and $mSp.Groups[1].Value -eq 'fast'); Ctx = ($in + $cw + $cr) })
                if ($id) { $sonId = $id }
            }
            $Offset += $tamBayt
        }
        $r.Offset = $Offset; $r.SonId = $sonId; $r.Ok = $true
    } catch { $r.Hata = $_.Exception.Message } finally { if ($fs) { $fs.Dispose() } }
    return $r
}

function Test-BeyinClaudeAyarGerekli {
    # 'claude -p' kullanici settings.json'u olmadan giris yapamaz ya da baska saglayiciya gider mi? Okunamazsa: evet.
    $kok = $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' })
    $f = Join-Path $kok 'settings.json'
    if (-not (Test-Path -LiteralPath $f)) { return $false }
    try { $m = [System.IO.File]::ReadAllText($f) } catch { return $true }
    # Giris, saglayici, model/bolge, vekil/sertifika, telemetri kapatma ve transkript saklama ayarlari 'local' ile dusmemeli.
    return [regex]::IsMatch($m, '"(?:\w+Helper|aws\w+|gcp\w+|forceLogin\w+|modelOverrides|cleanupPeriodDays|ANTHROPIC_\w+|CLAUDE_CODE_(?:USE|SKIP|OAUTH|CLIENT|CERT|DISABLE|API|ENABLE_TELEMETRY)\w*|AWS_\w+|GOOGLE_\w+|CLOUD_ML_\w+|VERTEX_\w+|(?:HTTPS?|ALL|NO)_PROXY|SSL_CERT_\w+|NODE_\w+|OTEL_\w+|DISABLE_\w+|DO_NOT_TRACK)"\s*:', 'IgnoreCase, CultureInvariant')
}

function Get-BeyinClaudeArgs {
    # Ozetleyici 'claude -p' arguman dizesi TEK YERDE (2026-10-06). Invoke-BeyinClaude
    # ve doktorun model cagirmayan 'ozetleyici bayraklari' sondasi ayni dizeyi kullanir.
    #
    # --tools "": yerlesik araclarin TAMAMI kapali (CLI yardimi: 'Use "" to disable
    # all tools'). Onceki --disallowed-tools ad listesi CLI surumuyle kayiyordu:
    # 2.1.268 ve 2.1.290 'MultiEdit' adini tanimiyor, her cagrida stderr'e
    # 'Permission deny rule "MultiEdit" matches no known tool' UYARISI basiyordu.
    # Uyari cagriyi durdurmuyordu ama stderr hic bos kalmadigi icin
    # Get-BeyinFailDetail stdout'taki asil mesaji atiyordu: 2026-10-06 00:31-03:49
    # arasi 36 flush 'You've hit your session limit - resets 3:50am' aldi, hepsi
    # 'cikis-kodu' sayildi, butce iade edilmedi, erteleme kurulmadi.
    # Bos arguman dusurulurse --tools degersiz kalir ve CLI ACIK hata verir (ardindan
    # gelen --no-session-persistence bir secenektir, deger olarak yutulmaz).
    # --no-session-persistence: ozetleyici transkriptleri ~/.claude/projects altina
    # yazilmasin (2006 beyin-engine-cwd dokumu olculmustu).
    # BEYIN_OZET_AYAR_KAYNAK (1.10.7; 1.16.9'dan beri bos = otomatik, asagida) ->
    # --setting-sources <deger> --disable-slash-commands. Kullanici settings/rules/skill listesi
    # ozet cagrisina binmez; CLI 2.1.x'te bayrak var (claude --help). Olcum icin: beyin ayar ile ac,
    # ardindan 'beyin maliyet 1' ile cagri basi girdi jetonunu karsilastir.
    # E19 (1.10.9): -Json -> '--output-format json'. Sonuc metni .result'ta, gercek jeton sayilari .usage'ta gelir
    # (ConvertFrom-BeyinClaudeJson); ek model cagrisi gerekmez. Varsayilan kapali: doktor sondasi ve diger cagirilar ayni kalir.
    param([string]$Model = 'haiku', [switch]$Json)
    $ek = ''
    try {
        $kaynak = [string](Get-BeyinAyar 'BEYIN_OZET_AYAR_KAYNAK' '')
        # 2026-12-28 olcumu (haiku, ayni ozet istemi): cagri basi ~10.900 -> ~5.200 jeton; kullanici kurallari ve
        # beceri listesi ozetleyiciye gereksiz. Bos = otomatik: kimlik/saglayici ayari settings.json'daysa
        # kullanici kaynagi korunur (yoksa giris bozulur), degilse 'local'. Eski davranis: user,project,local.
        if (-not $kaynak -and -not (Test-BeyinClaudeAyarGerekli)) { $kaynak = 'local' }
        if ($kaynak -match '^(local|project|user)(,(local|project|user))*$') { $ek = " --setting-sources $kaynak --disable-slash-commands" }
    } catch { }
    if ($Json) { $ek += ' --output-format json' }
    return ('-p --model ' + $Model + ' --strict-mcp-config --tools "" --no-session-persistence' + $ek)
}

function ConvertFrom-BeyinClaudeJson {
    # 'claude -p --output-format json' ciktisini ayristirir. Donus: @{ Ok; Result; Usage }.
    #   Ok     = sonuc nesnesi VE usage bulundu; Result = metin (usage olmasa da varsa dolar - cagiran metni acabilsin).
    #   Usage  = @{ In; Out; Cw; Cr } (input / output / cache-creation / cache-read jetonu) ya da $null.
    # Tek nesne ve olay dizisi ([{type:system},...,{type:result}]) bicimleri desteklenir. Asla firlatmaz.
    param([string]$Text)
    #   Hata   = CLI yaniti is_error ile isaretledi (kota, giris): metin ozet DEGIL, hata iletisidir.
    $r = @{ Ok = $false; Result = $null; Usage = $null; Hata = $false }
    try {
        if ([string]::IsNullOrWhiteSpace($Text)) { return $r }
        $o = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
        $oge = $null
        foreach ($x in @($o)) { if ($x -and [string]$x.type -eq 'result') { $oge = $x } }
        if (-not $oge) { return $r }
        if ($oge.result -is [string]) { $r.Result = [string]$oge.result }
        $r.Hata = ($oge.is_error -eq $true)
        $u = $oge.usage
        if ($u) {
            $r.Usage = @{ In = [int64]$u.input_tokens; Out = [int64]$u.output_tokens; Cw = [int64]$u.cache_creation_input_tokens; Cr = [int64]$u.cache_read_input_tokens }
            $r.Ok = $true
        }
    } catch { }
    return $r
}

function Format-BeyinJetonNotu {
    # Makbuz/log icin tek satir; usage yoksa bos.
    param($Usage)
    if (-not $Usage) { return '' }
    return ('jeton: girdi={0} cikti={1} onb-oku={2} onb-yaz={3}' -f [int64]$Usage.In, [int64]$Usage.Out, [int64]$Usage.Cr, [int64]$Usage.Cw)
}

function Invoke-BeyinClaude {
    param(
        [Parameter(Mandatory = $true)][string]$Prompt,
        [Parameter(Mandatory = $true)][hashtable]$Paths,
        [string]$Model = 'haiku',
        [int]$TimeoutSeconds = 240,
        [switch]$OlcJson
    )

    $claude = Get-BeyinClaudeExe
    if (-not $claude) {
        return @{ Ok = $false; Out = ''; Err = ''; ExitCode = -1; Reason = 'cli-yok' }
    }

    # Notrsuz calisma dizini: hicbir projenin CLAUDE.md/MCP/skill yapilandirmasini
    # miras almamak icin vault'un DA disinda, bos bir klasor kullaniyoruz.
    #
    # ACIK KAPANIS (fail closed) - benzer bir motorda olculen ders:
    #
    #   Claude CLI, bir projenin .claude/ klasoru icindeki HER yolu "hassas"
    #   sayip otomatik koruyor ve --permission-mode acceptEdits altinda bile
    #   Write/Edit'i SESSIZCE reddediyor. Upstream'de bu, her gercek compile
    #   kosusunu "no-allowed-file-changes" ile dusurmustu.
    #
    # Buradaki eski fallback tam da o tuzaga dusuyordu:
    #     catch { $cwd = $Paths.ScrState }   # = <vault>\motor\scripts\.state
    # LOCALAPPDATA olusturulamadigi an motor sessizce .claude/ icinde calismaya
    # baslardi ve HER ozetleme sessizce basarisiz olurdu - log'da yalnizca
    # aciklamasiz bir exit kodu gorunurdu.
    #
    # Artik vault icine DUSMUYORUZ: sirasiyla LOCALAPPDATA, sistem TEMP; ikisi
    # de olmazsa acik hata donuyoruz. Sessiz yanlis calisma yerine gurultulu
    # basarisizlik.
    # Adaylari .NET ile birlestiriyoruz: Join-Path, var olmayan bir surucu adi
    # (bozuk LOCALAPPDATA/TEMP) gorunce KENDISI firlatir ve stderr'e gurultu
    # basar. [IO.Path]::Combine sadece dize birlestirir, dogrulama yapmaz.
    $adaylar = New-Object System.Collections.Generic.List[string]
    foreach ($kok in @($env:LOCALAPPDATA, [System.IO.Path]::GetTempPath())) {
        if ([string]::IsNullOrWhiteSpace($kok)) { continue }
        try { $adaylar.Add([System.IO.Path]::Combine($kok, 'beyin-engine-cwd')) } catch { }
    }

    # SIRA KRITIK: once KONTROL, sonra OLUSTUR.
    #
    # Onceki surum tersini yapiyordu: New-Item ile dizini olusturup SONRA
    # "vault icinde mi" diye bakiyordu. Yani engellemek icin var oldugu seyi
    # once yapiyordu - reddetse bile vault'a bir dizin birakiyordu.
    #
    # Olculdu 2026-08-31 (upstream'in test_compile_rejects_temp_stage_inside_vault
    # testinin yerel karsiligi kosuldu): LOCALAPPDATA ve TEMP vault icine
    # cozuldugunde fail-closed dogru calisiyordu (cwd-yok, exit -3, model
    # cagrilmadi) AMA guvensiz dizinde bir klasor olusuyordu. Upstream'in testi
    # tam bunu iddia ediyor: assertEqual(list(unsafe_temp.glob(...)), []).
    #
    # Daha kotusu: o klasor .claude/ altina duserse Claude CLI orayi sessizce
    # koruyor ve motor bir daha hicbir sey yazamiyor - bu fonksiyonun bastaki
    # yorumunda anlatilan tuzagin ta kendisi.
    #
    # GetFullPath dosya sistemine DOKUNMAZ, yalnizca yolu normallestirir; bu
    # yuzden kontrolu olusturmadan once yapabiliyoruz.
    $cwd = $null
    $tamVault = $null
    try { $tamVault = [System.IO.Path]::GetFullPath($Paths.Vault).TrimEnd('\', '/') } catch { }

    foreach ($aday in $adaylar) {
        if (-not $aday) { continue }
        try {
            $tamAday = [System.IO.Path]::GetFullPath($aday)

            # ONCE: vault icinde mi? Oyleyse DOKUNMA, olusturma bile.
            if ($tamVault) {
                $kok = $tamVault + [System.IO.Path]::DirectorySeparatorChar
                if ($tamAday.TrimEnd('\', '/').Equals($tamVault, [StringComparison]::OrdinalIgnoreCase) -or
                    $tamAday.StartsWith($kok, [StringComparison]::OrdinalIgnoreCase)) {
                    continue
                }
            }

            # SONRA: guvenli oldugu belli, simdi olustur.
            New-Item -ItemType Directory -Force -Path $tamAday -ErrorAction Stop | Out-Null
            $cwd = $tamAday
            break
        } catch { continue }
    }
    if (-not $cwd) {
        return @{ Ok = $false; Out = ''; Err = 'notr calisma dizini olusturulamadi (vault disinda yazilabilir yer yok)'
                  ExitCode = -3; Reason = 'cwd-yok' }
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName               = $claude
    # Arguman dizesi: hicbir deger bosluk icermiyor, duz birlestirme guvenli.
    # --strict-mcp-config + --mcp-config VERMEMEK = hic MCP sunucusu yuklenmez.
    # --tools "": ozetleyici arac cagirmaya ihtiyac duymuyor; prompt'ta rica etmek
    # yerine yerlesik araclarin TAMAMINI mekanik olarak kapatiyoruz (Get-BeyinClaudeArgs).
    #
    # --bare KULLANILMIYOR ve bu bilincli. Resmi belge onu "scripted/SDK
    # cagrilari icin onerilen mod" diye tanimliyor ve kancalari/LSP/plugin'i
    # atladigi icin buraya uygun GORUNUYOR. Olculdu (2026-08-31), uygun DEGIL:
    #     --strict-mcp-config          -> exit 0, 5,3 sn, 'PONG'
    #     --strict-mcp-config --bare   -> exit 1, 2,2 sn, 'Not logged in
    #                                     Please run /login'
    # --bare kimlik dogrulamayi da dusuruyor; eklenseydi HER ozetleme cokerdi.
    # Kendi kancalarimiza karsi korunma zaten BEYIN_CHILD ile saglaniyor
    # (Test-BeyinChild her kancanin ilk satirinda cikis yapiyor).
    $psi.Arguments = $(if ($OlcJson) { Get-BeyinClaudeArgs -Model $Model -Json } else { Get-BeyinClaudeArgs -Model $Model })
    # 2026-10-05 (kod incelemesi): Agent (Task'in yeni adi), Skill, MultiEdit,
    # BashOutput/KillShell, ToolSearch listede yoktu - guvenilmez transkript
    # ozetleyiciye Skill/Agent cagrisi yaptirabilirdi. --no-session-persistence:
    # ozetleyici transkriptleri ~/.claude/projects altina yazilmasin (2006
    # beyin-engine-cwd dokumu olculmustu; yetim tarayici eliyor ama disk+tarama).
    $psi.WorkingDirectory       = $cwd
    $psi.UseShellExecute        = $false
    $psi.CreateNoWindow         = $true
    $psi.RedirectStandardInput  = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError  = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $psi.StandardErrorEncoding  = New-Object System.Text.UTF8Encoding($false)
    $psi.EnvironmentVariables['BEYIN_CHILD'] = '1'   # kancalar alt surecte calismasin
    $psi.EnvironmentVariables['AGENTCHEF_ROUTING_HINT'] = 'off'   # AgentChef yonlendirme satiri motorun kendi model cagrilarinda gereksiz

    $proc = $null
    try {
        $proc = [System.Diagnostics.Process]::Start($psi)

        # stdin'e HAM BAYT yaz: $OutputEncoding'e (us-ascii tuzagi) hic guvenmiyoruz.
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Prompt)
        $proc.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $proc.StandardInput.BaseStream.Flush()
        $proc.StandardInput.Close()

        # Kilitlenmemek icin iki akisi es zamanli oku
        $tOut = $proc.StandardOutput.ReadToEndAsync()
        $tErr = $proc.StandardError.ReadToEndAsync()

        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
            # AGACI OLDUR (2026-10-05): Codex dali Stop-BeyinProcessTree kullaniyordu,
            # Claude dali yalniz ebeveyni; node torunu zaman asiminda yasiyordu.
            try { Stop-BeyinProcessTree -ProcessId $proc.Id } catch { try { $proc.Kill() } catch { } }

            # NEDEN OLCUYORUZ (bir yukari akis motorundan alinan ders)
            #   "Kontrolor beklemeyi birakti" ile "is basarisiz oldu" ayni cumle
            #   degildir. Vazgecmeden once uretilene BAK.
            #
            # Eskiden bu dal Out='' , Err='' donuyordu: es zamanli okuyucularin
            # o ana kadar topladigi her sey sessizce ATILIYORDU. Logda yalnizca
            # "zaman-asimi" kaliyordu ve iki cok farkli ariza ayirt edilemiyordu:
            #   (a) model hic konusmadi  -> baglanti/kimlik/kota tarafi
            #   (b) model 9 KB uretti, son saniyede kesildi -> tavan cok dusuk
            # Ikisinin cozumu farkli; ayni log satiri ikisini de gizliyordu.
            #
            # ICERIK KULLANILMAZ, yalnizca OLCU loglanir: yarim kalmis bir ozet
            # gunluk loga yazilirsa blok bozulur ve overwritePolicy=never
            # oldugu icin geri alinamaz. Sessiz veri kaybi yerine gurultulu olcu.
            #
            # OLCULDU (2026-08-30): 'claude -p' akis YAPMIYOR. 33,8 sn suren bir
            # cagride stdout'un tamami 29,4. saniyede TEK parcada geldi. Yani
            # zaman asimi pratikte her zaman TAM kayiptir; kurtarilacak kismi
            # metin yoktur ve bu dal normalde 0 raporlar. Sifirin kendisi bilgi:
            # "0 karakter" = beklenen timeout sekli, "N karakter" = cikti basildi
            # ama surec cikamadi (askida kalma), ki bu bambaska bir arizadir.
            $kismi = -1
            try {
                if ($tOut.Wait(2000)) {
                    $kOut = $tOut.Result
                    if ($null -ne $kOut) { $kismi = $kOut.Length }
                }
            } catch { }
            $kErr = ''
            try { if ($tErr.Wait(500)) { $kErr = $tErr.Result } } catch { }

            $olcu = if ($kismi -lt 0) { 'kismi cikti okunamadi' }
                    elseif ($kismi -eq 0) { 'model hic cikti uretmedi' }
                    else { "kismi cikti $kismi karakter (atildi)" }

            return @{
                Ok       = $false
                Out      = ''
                Err      = $kErr
                ExitCode = -2
                PartialChars = $kismi
                Reason   = "zaman-asimi ${TimeoutSeconds}sn, $olcu"
            }
        }
        $proc.WaitForExit()

        $out = ''; $err = ''
        try { $out = $tOut.Result } catch { }
        try { $err = $tErr.Result } catch { }
        $code = $proc.ExitCode

        # E19: JSON cikti ise sonuc metni .result'tan acilir (cagirananlar eskisi gibi duz metin gorur), usage ayri doner.
        # Ayristirilamazsa ham cikti aynen kalir (Usage=$null).
        $usage = $null
        if ($OlcJson) {
            $pj = ConvertFrom-BeyinClaudeJson -Text $out
            if ($null -ne $pj.Result) { $out = [string]$pj.Result }
            $usage = $pj.Usage
            # Belgeye gore API hatasi 'success' alt turu ve 0 koduyla da gelebilir; hata metni nota ozet diye yazilmasin.
            if ($pj.Hata -and $code -eq 0) { $code = 1 }
        }
        if ($code -ne 0) {
            return @{ Ok = $false; Out = $out; Err = $err; ExitCode = $code; Reason = 'cikis-kodu'; Usage = $usage }
        }
        if ([string]::IsNullOrWhiteSpace($out)) {
            return @{ Ok = $false; Out = ''; Err = $err; ExitCode = 0; Reason = 'bos-yanit'; Usage = $usage }
        }
        return @{ Ok = $true; Out = $out.Trim(); Err = $err; ExitCode = 0; Reason = 'ok'; Usage = $usage }
    } catch {
        return @{ Ok = $false; Out = ''; Err = $_.Exception.Message; ExitCode = -3; Reason = 'istisna' }
    } finally {
        if ($proc) { try { $proc.Dispose() } catch { } }
    }
}

# ============================================================================
# Yardimcilar
# ============================================================================

function Get-BeyinToday { return ((Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)) }

# Read-BeyinTranscript dosyayi tamamen belege okudugu icin ust sinir sart.
# 100 MB comert: normal bir transkript 15 MB'in altinda kalir.
$script:BeyinMaxTranscriptMB = 100

# Tek bir flush parcasinin model'e gonderecegi en fazla karakter.
# Bu sinir artik KIRPMA degil PARCALAMA sinirdir: asan kisim kaybolmaz,
# bir sonraki parcada islenir (bkz. Read-BeyinTranscript -MaxChars).
$script:BeyinParcaKarakter = 90000

# Bir gunluk log en fazla kac kez derlemeye sokulur. Tavan dolunca 'final'
# sayilir: aksi halde takilmis bir gun kronolojik siranin basini sonsuza
# kadar isgal eder ve arkasindaki gunler hic derlenmez.
$script:BeyinMaxCompileAttempts = 3

function Get-BeyinMaxTranscriptMB { return $script:BeyinMaxTranscriptMB }

function Get-BeyinTailLines {
    # Dosyanin SONUNDAKI satirlari dondurur - dosyayi bastan okumadan.
    #
    # NEDEN: 'Get-Content -Tail' PS 5.1'de buyuk dosyalarda pratikte kilitleniyor.
    # Olculdu - 20 transkript uzerinde (en buyugu 728 MB) 10 dakikada bitmedi;
    # ayni is byte-seek ile saniyeler suruyor.
    #
    # Dosyanin sonundan geriye dogru pencere buyuterek okur. Pencerenin ilk
    # satiri byte ortasindan basladigi icin YARIM olabilir - her zaman atilir.
    param([string]$Path, [int]$MaxLines = 300, [int]$MaxBytes = 4194304)

    $pencere = 65536
    while ($true) {
        $txt = ''
        try {
            $fs = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
            try {
                $len  = $fs.Length
                $take = [int][Math]::Min([long]$pencere, $len)
                [void]$fs.Seek($len - $take, [System.IO.SeekOrigin]::Begin)
                $buf  = New-Object byte[] $take
                $okunan = $fs.Read($buf, 0, $take)
                $txt = [System.Text.Encoding]::UTF8.GetString($buf, 0, $okunan)
            } finally { $fs.Close(); $fs.Dispose() }
        } catch { return @() }

        $lines = @($txt -split "`r?`n")
        # Tum dosyayi kapsamadiysak ilk satir yarimdir.
        if ($pencere -lt (Get-Item -LiteralPath $Path).Length -and $lines.Count -gt 1) {
            $lines = @($lines[1..($lines.Count - 1)])
        }
        $dolu = @($lines | Where-Object { $_ })

        # Tek satirlik dev kayitlar (base64 gomulu icerik) pencereye sigmayabilir.
        if ($dolu.Count -ge 1 -or $pencere -ge $MaxBytes -or $pencere -ge (Get-Item -LiteralPath $Path).Length) {
            if ($dolu.Count -gt $MaxLines) { $dolu = @($dolu[($dolu.Count - $MaxLines)..($dolu.Count - 1)]) }
            return $dolu
        }
        $pencere = $pencere * 8
    }
}

function Get-BeyinTranscriptTime {
    # Transkriptin GERCEK zamanini dondurur - flush'in calistigi ani degil.
    #
    # SORUN: flush her zaman Get-BeyinToday kullaniyordu. Yetim tarayici dunku
    # (ya da 3 gun onceki) bir oturumu topladiginda blok BUGUNUN loguna
    # dusuyordu. Gunluk log kronolojik kanit katmani olmaktan cikiyordu.
    #
    # Her iki bicimde de satirlarin ust seviyesinde ISO-8601 'timestamp' alani
    # var (Claude: mesaj satirlarinda, Codex: her satirda). Sondan tarayip en
    # yeni damgayi buluruz; bulunamazsa dosyanin LastWriteTime'ina duseriz.
    #
    # @{ Date = 'yyyy-MM-dd'; Stamp = 'HH:mm'; Iso; Source = 'icerik|dosya|bugun' }
    param([Parameter(Mandatory = $true)][string]$Path, [int]$MaxScan = 300)

    $sonuc = @{ Date = (Get-BeyinToday); Stamp = ((Get-Date).ToString('HH:mm', [Globalization.CultureInfo]::InvariantCulture))
                Iso = (Get-BeyinIsoNow); Source = 'bugun' }
    $dt = $null
    try {
        $tail = @(Get-BeyinTailLines -Path $Path -MaxLines $MaxScan)
        for ($i = $tail.Count - 1; $i -ge 0; $i--) {
            $line = $tail[$i]
            if (-not $line -or $line[0] -ne '{') { continue }
            try { $o = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
            if (-not $o.PSObject.Properties['timestamp']) { continue }
            try { $dt = ([datetimeoffset]::Parse([string]$o.timestamp)).ToLocalTime(); break } catch { }
        }
        if ($dt) { $sonuc.Source = 'icerik' }
    } catch { }

    if (-not $dt) {
        try {
            $dt = [datetimeoffset](Get-Item -LiteralPath $Path -ErrorAction Stop).LastWriteTime
            $sonuc.Source = 'dosya'
        } catch { }
    }
    if (-not $dt) { return $sonuc }

    # SINIRLAR - bozuk/garip damga eski bir gunluk logu diriltmesin:
    #   gelecek tarih  -> saat bozuk, bugune al
    #   90 gunden eski -> arsivle.ps1 o tarihi tasimis olabilir, bugune al
    $simdi = [datetimeoffset]::Now
    if ($dt -gt $simdi.AddHours(1) -or $dt -lt $simdi.AddDays(-90)) {
        $sonuc.Source = 'bugun'
        return $sonuc
    }

    $sonuc.Date  = $dt.ToString('yyyy-MM-dd')
    $sonuc.Stamp = $dt.ToString('HH:mm')
    $sonuc.Iso   = $dt.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
    return $sonuc
}



function New-BeyinNoteId {
    return 'brn_' + [guid]::NewGuid().ToString()
}

function Split-BeyinDaylogBlocks {
    # Bir gunluk logu '### Oturum' basliklarindan BLOKLARA ayirir.
    #
    # Neden gerekli: enjeksiyon "son 40 satir" aliyordu ve bu neredeyse her
    # zaman bir blogun ORTASINDAN basliyordu. Modele yarim bir ozetin kuyrugu
    # gidiyor, hangi projeye/oturuma ait oldugu bilinmiyordu.
    #
    # Donus: @( @{ Baslik; Proje; Ajan; Saat; Metin } )  - dosya sirasinda.
    param([string]$Path)
    $bos = @()
    if (-not (Test-Path -LiteralPath $Path)) { return $bos }
    $ham = ''
    try { $ham = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 } catch { return $bos }
    if (-not $ham) { return $bos }
    $ham = $ham -replace ('^' + [char]0xFEFF), ''
    # frontmatter'i at
    $fm = [regex]::Match($ham, '(?s)^---\r?\n.*?\r?\n---\r?\n')
    if ($fm.Success) { $ham = $ham.Substring($fm.Length) }

    $bloklar = New-Object System.Collections.Generic.List[object]
    # Blok basligi: "### Oturum 23:07 - ornek-proje [claude/yetim]"
    $rx = [regex]'(?m)^###\s+Oturum\s+(?<saat>\d{1,2}:\d{2})(?:\s*-\s*(?<proje>[^\r\n]+?))?\s*(?:\[(?<ajan>[^\[\]/]+)(?:/(?<sebep>[^\[\]]+))?\])?\s*$'
    $eslesme = @($rx.Matches($ham))
    for ($i = 0; $i -lt $eslesme.Count; $i++) {
        $bas = $eslesme[$i].Index
        $son = if ($i + 1 -lt $eslesme.Count) { $eslesme[$i + 1].Index } else { $ham.Length }
        # Eski blok basliklarinda sebep parantez icindeydi:
        #   "### Oturum 10:00 - ornek-proje (session-end)"
        # Temizlenmezse 'ornek-proje' ile 'ornek-proje (session-end)' AYRI proje
        # sayilir ve gruplama bolunur (olculdu: 20 + 4).
        $proje = $eslesme[$i].Groups['proje'].Value.Trim()
        # Yeni basliklar [ajan/sebep] tasir: orada sondaki '(...)' klasor adinin parcasidir ('panel (yeni)'), kirpilmaz.
        if (-not $eslesme[$i].Groups['sebep'].Success) { $proje = ($proje -replace '\s*\([^)]*\)\s*$', '').Trim() }
        $bloklar.Add([pscustomobject]@{
            Baslik = $eslesme[$i].Value.Trim()
            Saat   = $eslesme[$i].Groups['saat'].Value
            Proje  = $proje
            Ajan   = $eslesme[$i].Groups['ajan'].Value.Trim()
            Metin  = $ham.Substring($bas, $son - $bas).TrimEnd()
        })
    }
    # PS 5.1 TUZAGI: @(<List[object]>) "Argument types do not match" firlatir.
    # Bu bu oturumda ikinci kez isirdi (Get-BeyinQueue de ayni sekilde sessizce
    # patliyordu). Generic List her zaman .ToArray() ile donusturulur.
    return $bloklar.ToArray()
}

function Get-BeyinBlokAnahtar {
    # Gunluk log blogu icin KRONOLOJIK siralama anahtari: 'yyyy-MM-dd HH:mm'.
    # Blok basligindaki saat 'H:mm' olabiliyor (regex \d{1,2}); duz string
    # siralamasinda '9:49' > '10:00' cikardi. Sifir dolgusu bunu kapatir.
    param([string]$Gun, [string]$Saat)
    $sa = [string]$Saat
    if ($sa -match '^(\d{1,2}):(\d{2})$') { $sa = '{0:00}:{1}' -f [int]$Matches[1], $Matches[2] }
    else { $sa = '00:00' }
    return ('{0} {1}' -f $Gun, $sa)
}

function Read-BeyinDaylogForProject {
    # Enjeksiyon icin: MEVCUT PROJENIN son bloklarini dondurur.
    #
    # Eski davranis "son 40 satir"di: hangi projeye ait oldugu rastgeleydi ve
    # blok sinirini kesiyordu. Yeni davranis blok sinirinda kesiyor ve once
    # ayni projeyi ariyor; o projeye ait blok yoksa genel son bloklara duser
    # (baglamsiz kalmaktan iyidir, ve dustugu acikca isaretlenir).
    #
    # Donus: @{ Text; Kaynak = 'proje'|'genel'|''; Gun; BlokSayisi }
    param(
        [hashtable]$Paths,
        [string]$ProjectLeaf = '',
        [int]$Blok = 3,
        [int]$GunSayisi = 3,
        [int]$MaxKarakter = 4000
    )
    $r = @{ Text = ''; Kaynak = ''; Gun = ''; BlokSayisi = 0 }
    $gunler = @(Get-ChildItem -LiteralPath $Paths.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -cmatch '^\d{4}-\d{2}-\d{2}\.md$' } |
                Sort-Object Name -Descending | Select-Object -First $GunSayisi)
    if (@($gunler).Count -eq 0) { return $r }

    # DIKKAT: $gunler AZALAN siradaydi (en yeni gun once). Bu listeye oyle
    # eklenip sonra '-Last N' alinirsa EN ESKI bloklar donerdi. Olculdu:
    # ornek-proje icin 2026-08-28 bloklari varken 2026-08-27 donuyordu.
    # Kronolojik gez, sondan al.
    $hepsi = New-Object System.Collections.Generic.List[object]
    # EN YENI GUNDEN geriye okunur; istenen sayida AYRI blok bulununca durulur. Siralama anahtari
    # gunle basladigi icin daha eski gunler son $Blok'a giremez. Eskiden 10 gunun tamami her
    # acilista ayristiriliyordu (~0,7 sn). Kronolojik sira asagida kurulur.
    $yeter = @{}
    foreach ($g in $gunler) {
        if ($yeter.Count -ge $Blok) { break }
        foreach ($b in @(Split-BeyinDaylogBlocks -Path $g.FullName)) {
            $b | Add-Member -NotePropertyName Gun -NotePropertyValue $g.BaseName -Force
            $b | Add-Member -NotePropertyName Anahtar -NotePropertyValue (Get-BeyinBlokAnahtar -Gun $g.BaseName -Saat $b.Saat) -Force
            $b | Add-Member -NotePropertyName Sira -NotePropertyValue $hepsi.Count -Force   # ayni dakikada dosya sirasi (PS 5.1 Sort-Object kararli degil)
            $hepsi.Add($b)
            if (-not $ProjectLeaf -or $b.Proje -eq $ProjectLeaf) { $yeter[('{0}|{1}|{2}' -f $b.Anahtar, $b.Proje, $b.Ajan)] = 1 }
        }
    }
    if ($hepsi.Count -eq 0) { return $r }
    # KRONOLOJIK SIRA (2026-09-10): gunluk log saf append; yetim toparlama eski
    # oturumlari yenilerin ARKASINA ekliyor. Dosya sirasindan 'son N' almak
    # olculduğu kadariyla 15 gunun 45 slotunda 28 kez YANLIS blogu seciyordu
    # (or. 09-08'de 14:17/08:40/08:47 secildi, gunun gercek son ucu
    # 23:37/23:34/22:24). Saat 'H:mm' olabildigi icin anahtar sifir dolgulu.
    $hepsiArr = @($hepsi.ToArray() | Sort-Object Anahtar, Sira)

    $secili = @()
    if ($ProjectLeaf) {
        $secili = @($hepsiArr | Where-Object { $_.Proje -eq $ProjectLeaf })
        if ($secili.Count -gt 0) { $r.Kaynak = 'proje' }
    }
    if ($secili.Count -eq 0) { $secili = @($hepsiArr); $r.Kaynak = 'genel' }

    # TEKILLESTIRME: paralel panellerde (fan-out) ayni brifing 3-4 kez
    # ozetleniyor ve 'son N' bloklarin tamami ayni seyi anlatiyor. Ayni
    # (Gun+Saat+Proje+Ajan) dortlusunden yalniz EN UZUN blogu tut.
    $benzersiz = @{}
    foreach ($b in $secili) {
        $k = '{0}|{1}|{2}' -f $b.Anahtar, $b.Proje, $b.Ajan
        if (-not $benzersiz.ContainsKey($k) -or $benzersiz[$k].Metin.Length -lt $b.Metin.Length) {
            $benzersiz[$k] = $b
        }
    }
    $secili = @($benzersiz.Values | Sort-Object Anahtar, Sira)

    # En yeniler: liste kronolojik siralandi, sondan al.
    $secili = @($secili | Select-Object -Last $Blok)
    $metin = (@($secili | ForEach-Object { $_.Metin }) -join "`n`n").Trim()
    if ($metin.Length -gt $MaxKarakter) {
        # Blok sinirinda kesmeye devam: bastaki bloklari at, sondakileri tut.
        while ($secili.Count -gt 1 -and $metin.Length -gt $MaxKarakter) {
            $secili = @($secili | Select-Object -Skip 1)
            $metin = (@($secili | ForEach-Object { $_.Metin }) -join "`n`n").Trim()
        }
        if ($metin.Length -gt $MaxKarakter) { $metin = $metin.Substring(0, $MaxKarakter) + "`n_(kirpildi)_" }
    }
    $r.Text = $metin
    $r.Gun = @($secili | Select-Object -Last 1).Gun
    $r.BlokSayisi = $secili.Count
    return $r
}

function Get-BeyinDevamAdayi {
    # B4 (ECC resume-session): devam adayi suzgeci. Bos, yer tutucu ('-', yok, n/a, TBD, todo, ...) ya da tek kelimelik/cok kisa
    # ('test', 'devam') "yarim kalan" metni aday DEGILDIR. 7 gunden eski aday gecerli kalir ama Uyari tasir.
    param([string]$YarimKalan, [string]$Anahtar, [datetime]$Simdi = (Get-Date))
    $t = ([string]$YarimKalan).Trim()
    $yerTutucu = '^(?i)[\s\-_.()\[\]]*(?:yok|bos|n/?a|none|nil|null|tbd|todo|fixme|tamam|bitti|devam(?:\s+et)?|test|x+|\.{2,}|-+)?[\s\-_.()\[\]]*$'
    $gecerli = $true
    if ($t.Length -lt 8 -or $t -match $yerTutucu) { $gecerli = $false }
    $uyari = ''
    if ($gecerli -and $Anahtar -match '^(\d{4}-\d{2}-\d{2})') {
        try {
            $gun = [int][math]::Floor(($Simdi - [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)).TotalDays)
            if ($gun -gt 7) { $uyari = "$gun gun once - eski olabilir, dogrula" }
        } catch { }
    }
    return @{ Gecerli = $gecerli; Uyari = $uyari }
}

function Update-BeyinSonDurum {
    # 86-compiled/son-durum.md - MAKINE SAHIPLI, TAMAMEN TURETILMIS.
    #
    # Kullanicinin istedigi gorunum: proje bazinda gruplanmis ozet.
    # Yazma tarafini degistirmiyoruz - gunluk log saf append kaliyor (Asama 1'de
    # kapatilan oku-degistir-yaz felaketini geri getirmemek icin). Gruplama
    # TURETILMIS bir dosyada yapiliyor: bozulsa/silinse bir sonraki calismada
    # yeniden insa edilir, veri kaybi yapisal olarak imkansiz.
    #
    # MODEL CAGRISI YOK - blok basliklarindan mekanik gruplama. Butceden
    # bagimsiz, her zaman guncel. Bu ayni zamanda 17 gundur bayat kalan
    # current-context.md sorununu da cozer: kuratorlu dosyaya dokunulmuyor.
    param([hashtable]$Paths, [int]$GunSayisi = 7, [int]$ProjeBasinaBlok = 3)

    $gunler = @(Get-ChildItem -LiteralPath $Paths.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -cmatch '^\d{4}-\d{2}-\d{2}\.md$' } |
                Sort-Object Name -Descending | Select-Object -First $GunSayisi)
    if (@($gunler).Count -eq 0) { return $false }

    $gruplar = @{}
    $sira = New-Object System.Collections.Generic.List[string]
    $toplamBlok = 0
    foreach ($g in @($gunler | Sort-Object Name)) {
        foreach ($b in @(Split-BeyinDaylogBlocks -Path $g.FullName)) {
            $ad = if ($b.Proje) { $b.Proje } else { '(proje etiketsiz)' }
            if (-not $gruplar.ContainsKey($ad)) {
                $gruplar[$ad] = New-Object System.Collections.Generic.List[object]
                $sira.Add($ad)
            }
            $gruplar[$ad].Add([pscustomobject]@{ Gun = $g.BaseName; Saat = $b.Saat; Ajan = $b.Ajan; Metin = $b.Metin
                                                 Anahtar = (Get-BeyinBlokAnahtar -Gun $g.BaseName -Saat $b.Saat) })
            $toplamBlok++
        }
    }
    if ($toplamBlok -eq 0) { return $false }

    $iso = Get-BeyinIsoNow
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('---')
    [void]$sb.AppendLine('brain_schema: "codex-chef.brain-note.v1"')
    [void]$sb.AppendLine('id: "' + (New-BeyinNoteId) + '"')
    [void]$sb.AppendLine('type: "session-summary"')
    [void]$sb.AppendLine('title: "Son Durum - proje bazinda"')
    [void]$sb.AppendLine('project_id: "brain"')
    [void]$sb.AppendLine('status: "active"')
    [void]$sb.AppendLine('privacy: "local"')
    [void]$sb.AppendLine('confidence: "unverified"')
    [void]$sb.AppendLine('retention: "review-90d"')
    [void]$sb.AppendLine('created: "' + $iso + '"')
    [void]$sb.AppendLine('updated: "' + $iso + '"')
    [void]$sb.AppendLine('source_refs: ["engine:lib.ps1/Update-BeyinSonDurum", "vault:85-daylogs"]')
    [void]$sb.AppendLine('tags: ["son-durum", "makine-uretimi", "turetilmis"]')
    [void]$sb.AppendLine('---')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('# Son Durum')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('> **Bu dosya tamamen turetilmistir.** Kaynak: son ' + @($gunler).Count +
                         ' gunluk log. Elle duzenleme - her calismada yeniden uretilir.')
    [void]$sb.AppendLine('> Icerik makine ozetidir; kanonik bilgi degildir.')
    [void]$sb.AppendLine('')

    # KRONOLOJIK SIRALAMA + SON ETKINLIGE GORE PROJE SIRASI (2026-09-10).
    # Once: bloklar dosya sirasindaydi ('son:' saati yanlis, gosterilen bloklar
    # yanlis) ve projeler blok SAYISINA gore siralaniyordu - dun aksam
    # calisilan 2 bloklu proje 600. satirda kaliyordu.
    $siraliGruplar = @{}
    foreach ($ad in $sira) { $siraliGruplar[$ad] = @($gruplar[$ad].ToArray() | Sort-Object Anahtar) }
    $projeSirasi = @($sira | Sort-Object { $siraliGruplar[$_][-1].Anahtar } -Descending)

    # DEVAM NOKTALARI - sabah 30 saniyede okunacak tek tablo.
    # Kullanicinin sabah aradigi tek sey 'Yarim kalan' satiri; onceki surumde
    # 14 projenin 3'er tam blogu icine gomuluydu.
    [void]$sb.AppendLine('## Devam noktalari')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('| Proje | Son oturum | Yarim kalan |')
    [void]$sb.AppendLine('| --- | --- | --- |')
    foreach ($ad in $projeSirasi) {
        $son = $siraliGruplar[$ad][-1]
        $yk = ''
        $mm = [regex]::Match($son.Metin, '(?ms)^\*\*Yar[iı]m kalan:\*\*\s*(.+?)(?:\r?\n\r?\n|\r?\n\*\*|\z)')
        if ($mm.Success) {
            $yk = ($mm.Groups[1].Value -replace '\s+', ' ').Trim()
            $yk = ($yk -replace '^[-*\d.\s]+', '')
            if ($yk.Length -gt 150) { $yk = $yk.Substring(0, 150) + '...' }
        }
        # B4: bos/yer tutucu/tek gorevli aday tabloya girmez; 7 gunden eskiye uyari eklenir.
        $dv = Get-BeyinDevamAdayi -YarimKalan $yk -Anahtar $son.Anahtar
        if (-not $dv.Gecerli) { continue }
        if ($dv.Uyari) { $yk = $yk + ' (UYARI: ' + $dv.Uyari + ')' }
        # Tablo hucresinde boru isareti hucreyi boler
        $yk = $yk -replace '\|', '/'
        [void]$sb.AppendLine('| ' + $ad + ' | ' + $son.Anahtar + ' [' + $son.Ajan + '] | ' + $yk + ' |')
    }
    [void]$sb.AppendLine('')

    foreach ($ad in $projeSirasi) {
        $liste = $siraliGruplar[$ad]
        [void]$sb.AppendLine('## ' + $ad)
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('_' + $liste.Count + ' oturum · son: ' + $liste[-1].Anahtar + '_')
        [void]$sb.AppendLine('')
        foreach ($b in @($liste | Select-Object -Last $ProjeBasinaBlok)) {
            # Gun basligi gunluk loga BAGLANIR: Obsidian graph'inda ve brain-cli
            # audit'inde gunluk loglar yetim gorunmesin (.base gorunumlerini
            # audit cozemiyor; Markdown wikilink ikisinde de calisir).
            [void]$sb.AppendLine('### [[../85-daylogs/' + $b.Gun + '|' + $b.Gun + ']] ' + $b.Saat + ' [' + $b.Ajan + ']')
            [void]$sb.AppendLine('')
            # Blok basligini at, govdeyi al
            $govde = ($b.Metin -replace '(?m)^###\s+Oturum[^\r\n]*\r?\n', '').Trim()
            [void]$sb.AppendLine($govde)
            [void]$sb.AppendLine('')
        }
    }

    # TUM gunluk loglar (yalniz son 7 degil): her log en az bir Markdown
    # baglantisiyla erisilebilir olsun. Ucuz: dizin listesi, icerik okunmaz.
    $tumGunler = @(Get-ChildItem -LiteralPath $Paths.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue |
                   Where-Object { $_.Name -cmatch '^\d{4}-\d{2}-\d{2}\.md$' } |
                   Sort-Object Name -Descending)
    if (@($tumGunler).Count -gt 0) {
        [void]$sb.AppendLine('## Gunluk loglar (tumu)')
        [void]$sb.AppendLine('')
        foreach ($g in $tumGunler) {
            [void]$sb.AppendLine('- [[../85-daylogs/' + $g.BaseName + '|' + $g.BaseName + ']]')
        }
        [void]$sb.AppendLine('')
    }

    $hedef = Join-Path $Paths.Compiled 'son-durum.md'
    New-Item -ItemType Directory -Force -Path $Paths.Compiled | Out-Null
    Write-BeyinText -Path $hedef -Text $sb.ToString()
    return $true
}

function Read-BeyinFileTail {
    # Sona-eklenen (append-only) dosyalar icin: SON N satiri okur.
    #
    # Read-BeyinFileHead ILK N satiri okur; bu kuratorlu notlar icin dogru ama
    # 85-daylogs/*.md ve 86-compiled/index.md SONA eklenir. Bas-okuma o gunun EN
    # ESKI oturumunu ve en eski kavramlari enjekte ediyordu: 10 oturumluk bir
    # gunde en yeni 9'u hic gorunmuyordu ve 6 ay sonra enjeksiyon tamamen
    # alakasiz hale geliyordu. Bu bozulma sessizdi.
    param([string]$Path, [int]$Lines = 40)
    if (-not (Test-Path -LiteralPath $Path)) { return '' }
    try {
        $all = @(Get-Content -LiteralPath $Path -Encoding UTF8)
        if ($all.Count -eq 0) { return '' }
        $all[0] = $all[0] -replace ("^" + [char]0xFEFF), ''
        # frontmatter'i at
        if ($all[0].Trim() -eq '---') {
            $end = -1
            for ($i = 1; $i -lt $all.Count; $i++) { if ($all[$i].Trim() -eq '---') { $end = $i; break } }
            if ($end -ge 0 -and ($end + 1) -lt $all.Count) { $all = $all[($end + 1)..($all.Count - 1)] }
        }
        if ($all.Count -gt $Lines) { $all = $all[($all.Count - $Lines)..($all.Count - 1)] }
        return ($all -join "`n").Trim()
    } catch { return '' }
}

function Get-BeyinClaudeExe {
    # Yalniz GERCEK bir .exe kabul ediyoruz.
    #
    # Get-Command 'claude' bir Application dondurmek zorunda degil: function,
    # alias veya npm/winget kurulumundan gelen bir .cmd/.ps1 shim olabilir.
    # Shim'e stdin PIPE'i gercek surece ulasmayabilir; o zaman $summary bos doner,
    # flush sessizce FLUSH_BOS yazar ve doktor "claude CLI OK" diye rapor eder --
    # yani teshis kullaniciyi yanlis yone gonderir.
    # G19: Resolve-BeyinCli varsa mutlak yol + guvenilmeyen konum (temp/cwd) reddi; yoksa eski Get-Command.
    $c = $null
    if (Get-Command Resolve-BeyinCli -ErrorAction SilentlyContinue) { $rc = Resolve-BeyinCli -Ad 'claude'; if ($rc) { $c = [pscustomobject]@{ Source = $rc } } }
    else { $c = Get-Command claude -CommandType Application -ErrorAction SilentlyContinue }
    if ($c) {
        $src = [string]$c.Source
        if ($src -and (Test-Path -LiteralPath $src) -and
            ([IO.Path]::GetExtension($src)).ToLowerInvariant() -eq '.exe') {
            return $src
        }
    }
    $fallback = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
    if (Test-Path -LiteralPath $fallback) { return $fallback }
    return $null
}

# ============================================================================
# DURUM SURUMU
# ----------------------------------------------------------------------------
# .beyin-version dosyasi vardi ama hicbir kod onu OKUMUYORDU. Motorun durum
# dosyalari (sessions/*.json, watermarks/*.json, compiled_daylogs.txt) ileride
# bicim degistirirse eski dosyalar sessizce YANLIS okunur -- ornegin
# compiled_daylogs.txt'ye bir alan eklenirse Get-BeyinSeenMap $parts[1]'i yanlis
# yorumlar ve gunler hatali 'final' isaretlenir (kalici bilgi kaybi).
#
# Motorun yazdigi her JSON durum dosyasi 'v' alani tasiyor. Bu fonksiyon
# uyumsuzlugu gorunur kilar; doktor raporlar.
# ============================================================================

$script:BeyinStateVersion = 2

function Get-BeyinVersion {
    param([string]$Vault)
    $f = Join-Path $Vault '.beyin-version'
    if (Test-Path -LiteralPath $f) {
        try { return ((Get-Content -LiteralPath $f -Raw -Encoding UTF8).Trim()) } catch { }
    }
    return ''
}

function Test-BeyinStateCompatible {
    # Durum dosyalarinin 'v' alani beklenen surumle uyusuyor mu.
    # @{ Ok; Checked; Mismatched } doner.
    param([hashtable]$Paths)
    $checked = 0; $bad = New-Object System.Collections.Generic.List[string]
    foreach ($dir in @($Paths.Sessions, $Paths.Marks, $Paths.Queue)) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            $checked++
            try {
                $o = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $v = if ($o.PSObject.Properties['v']) { [int]$o.v } else { 0 }
                # sessions/*.json 'v' tasimiyor (eski bicim) -> 0 kabul, uyumsuz degil
                if ($v -gt $script:BeyinStateVersion) { $bad.Add($f.Name) }
            } catch { $bad.Add($f.Name) }
        }
    }
    return @{ Ok = ($bad.Count -eq 0); Checked = $checked; Mismatched = @($bad) }
}



# ============================================================================
# MAKBUZ  (Faz 1A, 2026-09-15)
# ----------------------------------------------------------------------------
# NEDEN: makine yazimi makbuzsuzdu. Bir betik kalici bir kavram notunu SIFIR
# BAYTA dusurdu ve bu ancak brain-cli sayim farkiyla anlasildi. Artik her motor
# kosusu (flush, compile, retrieval, arsivle, ...) tek satirlik bir JSONL
# makbuz birakir: ne yazdi, kac bayt onceydi / sonra oldu, kac butce yakti,
# hangi kavramlari enjekte etti, ne kadar surdu. Doktor, bahcivan ve canli
# gorunum bu satirlari okur. Makbuz yazimi HICBIR ZAMAN kosuyu durdurmaz:
# tamami try/catch, kilit 2 sn ile sinirli.
#
# Satir: {"v":1,"ts":"...","script":"flush","src":"hook|cli|zamanlayici",
#         "agent":"codex","model":"claude","key":"05a435a7","reason":"session-end",
#         "outcome":"FLUSH_OK","ms":8123,"budget":1,
#         "files":[{"p":"85-daylogs/2026-09-14.md","b":4120,"a":5610}],
#         "concepts":[],"note":""}
# files[].a = -1 : dosya tasindi / silindi.  b = -1 : kosudan once yoktu.
# ============================================================================

function Measure-BeyinDosya {
    # Dosya boyutu (bayt). Yoksa -1. Makbuzun 'once/sonra' olcumu icin.
    param([string]$Path)
    try {
        if ($Path -and (Test-Path -LiteralPath $Path -PathType Leaf)) {
            return [long](Get-Item -LiteralPath $Path -ErrorAction Stop).Length
        }
    } catch { }
    return [long]-1
}

function ConvertTo-BeyinMakbuzYol {
    # Makbuza vault-goreli yol yazilir (tasinabilirlik + sizinti onlemi).
    # Vault disindaki bir yol icin kullanici profili '~' olur.
    param($Paths, [string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    try {
        $v = ([string]$Paths.Vault).TrimEnd('\')
        if ($v -and $Path.StartsWith($v + '\', [StringComparison]::OrdinalIgnoreCase)) {
            return $Path.Substring($v.Length + 1).Replace('\', '/')
        }
        $h = ([string]$env:USERPROFILE).TrimEnd('\')
        if ($h -and $Path.StartsWith($h + '\', [StringComparison]::OrdinalIgnoreCase)) {
            return '~/' + $Path.Substring($h.Length + 1).Replace('\', '/')
        }
    } catch { }
    return (Split-Path -Leaf $Path)
}



function Read-BeyinMakbuz {
    # Son N gunun makbuz satirlari (PSCustomObject). Bozuk satir atlanir.
    # TEK OKUYUCU: doktor, makbuz.ps1, bahcivan, canli hep bunu kullanir.
    param($Paths, [int]$Gun = 7)
    $sonuc = New-Object System.Collections.Generic.List[object]
    try {
        $dir = $Paths.Makbuz
        if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return @() }
        $sinir = (Get-Date).AddDays(-[math]::Max(1, $Gun))
        $sinirAd = $sinir.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        $dosyalar = @(Get-ChildItem -LiteralPath $dir -Filter '*.jsonl' -File -ErrorAction SilentlyContinue |
                      Where-Object { $_.BaseName -cmatch '^\d{4}-\d{2}-\d{2}$' -and $_.BaseName -ge $sinirAd } |
                      Sort-Object Name)
        foreach ($d in $dosyalar) {
            $satirlar = @()
            try { $satirlar = @([System.IO.File]::ReadAllLines($d.FullName) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) } catch { continue }
            # Satirlar 200'luk dizi halinde ayristirilir: satir basina bir ConvertFrom-Json cagrisi
            # gunde binlerce makbuzda saniyeler tutuyordu. Dizide bozuk satir varsa o dilim tek tek okunur.
            for ($i = 0; $i -lt $satirlar.Count; $i += 200) {
                $dilim = @($satirlar[$i..([math]::Min($i + 199, $satirlar.Count - 1))])
                $nesneler = $null
                try { $nesneler = ConvertFrom-Json -InputObject ('[' + ($dilim -join ',') + ']') } catch { $nesneler = $null }
                if ($null -eq $nesneler) {
                    $nesneler = @(foreach ($ln in $dilim) { try { ConvertFrom-Json -InputObject $ln } catch { } })
                }
                foreach ($o in $nesneler) {
                    try {
                        if ($null -eq $o -or $null -eq $o.ts) { continue }
                        try { if ([datetime]::Parse($o.ts, [Globalization.CultureInfo]::InvariantCulture) -lt $sinir) { continue } } catch { }
                        $sonuc.Add($o)
                    } catch { }
                }
            }
        }
    } catch { }
    return @($sonuc.ToArray())
}

function Compress-BeyinMakbuz {
    # 90 gunden eski gunluk makbuz dosyalarini makbuz\arsiv\YYYY-MM.jsonl'e katlar.
    # arsivle.ps1 -Uygula cagirir. Donus: katlanan dosya sayisi.
    param($Paths, [int]$OlderThanDays = 90)
    $n = 0
    try {
        $dir = $Paths.Makbuz
        if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return 0 }
        $sinirAd = (Get-Date).AddDays(-$OlderThanDays).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        $arsiv = Join-Path $dir 'arsiv'
        $eski = @(Get-ChildItem -LiteralPath $dir -Filter '*.jsonl' -File -ErrorAction SilentlyContinue |
                  Where-Object { $_.BaseName -cmatch '^\d{4}-\d{2}-\d{2}$' -and $_.BaseName -lt $sinirAd } |
                  Sort-Object Name)
        if ($eski.Count -eq 0) { return 0 }
        New-Item -ItemType Directory -Force -Path $arsiv | Out-Null
        $enc = New-Object System.Text.UTF8Encoding($false)
        $sayac = [ref]0
        Invoke-BeyinWithLock -LockPath (Join-Path $dir 'makbuz.lock') -TimeoutSeconds 5 -Action {
            foreach ($d in $eski) {
                # SIRA: once TASI (acik dosyada burada duser, arsive hic yazilmaz),
                # sonra ekle, sonra geciciyi sil. Eski sira (ekle -> sil) silme
                # basarisiz olunca ayni gunu ikinci kez katliyordu (2026-09-16).
                $gecici = $d.FullName + '.katlaniyor'
                Move-Item -LiteralPath $d.FullName -Destination $gecici -ErrorAction Stop
                $hedef = Join-Path $arsiv ($d.BaseName.Substring(0, 7) + '.jsonl')
                $icerik = [System.IO.File]::ReadAllText($gecici)
                if ($icerik -and -not $icerik.EndsWith("`n")) { $icerik += "`n" }
                [System.IO.File]::AppendAllText($hedef, $icerik, $enc)
                Remove-Item -LiteralPath $gecici -Force -ErrorAction SilentlyContinue
                $sayac.Value = $sayac.Value + 1
            }
        }
        $n = [int]$sayac.Value
    } catch { }
    return $n
}

# ============================================================================
# NIYET  (Faz 1B, 2026-09-15)
# ----------------------------------------------------------------------------
# NEDEN: yon akisi geriye donuktu - motor ne yapildigini kaydediyor, ne
# yapilmak istendigini hicbir yerde tutmuyordu. current-context.md 10 gun
# bayat kalabiliyordu. Niyet tek satirlik, kullanicinin kendi yazdigi ileriye
# donuk hedef: oturum acilisinda iki ajana da enjekte edilir, ozetleyici
# oturum sonunda "niyete ulasildi mi" diye yazar. 7 gunden eski niyet
# enjekte EDILMEZ (bayat hedef yanlis yonlendirir); doktor uyarir.
# Dosya: motor\scripts\.state\niyet.json  {v,text,project,ts,agent}
# ============================================================================
function Get-BeyinNiyet {
    param([hashtable]$Paths, [int]$MaxGun = 7)
    try {
        $f = Join-Path $Paths.ScrState 'niyet.json'
        if (-not (Test-Path -LiteralPath $f)) { return $null }
        $o = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $o -or -not $o.text) { return $null }
        $ts = [datetime]::Parse([string]$o.ts, [Globalization.CultureInfo]::InvariantCulture)
        $yas = ((Get-Date) - $ts).TotalDays
        if ($yas -gt $MaxGun) { return $null }
        return @{
            Text    = [string]$o.text
            Project = [string]$o.project
            Ts      = $ts
            Agent   = [string]$o.agent
            AgeDays = [math]::Round($yas, 1)
        }
    } catch { return $null }
}

# ============================================================================
# AKTARIM (HANDOFF) KANALI  (2026-10-04, plan #11)  -  beyin aktar
# ----------------------------------------------------------------------------
# Codex -> Claude (ve tersi) icin yapili soru/handoff kaydi. Dosya basina bir
# JSON: .state\handoff\<id>.json. session-start hedef ajanin yeni oturumunda
# '[Hafiza: Aktarim]' blogu basar; -Tamam kapatir; 7 gunden eski kapali
# kayitlar handoff\arsiv altina tasinir. Turetilmis gorunum:
# 10-command-center\aktarimlar.md (her mutasyonda yeniden yazilir).
# ============================================================================








function Get-BeyinHandoffBayat {
    # Selection only. Labels are not paths; do not guess a real project's location.
    param([hashtable]$Paths, [ValidateRange(1,36500)][int]$Gun=3, [datetime]$Simdi=[datetime]::UtcNow)
    foreach ($h in @(Get-BeyinHandoffListe -Paths $Paths)) {
        if ($h.status -ne 'acik') { continue }
        $reasons=@()
        try { if ([datetime]::Parse($h.ts).ToUniversalTime() -lt $Simdi.ToUniversalTime().AddDays(-$Gun)) { $reasons+="yas > $Gun gun" } } catch { }
        $target=''
        foreach ($value in @($h.toProjectPath,$h.toProject)) {
            if ($value -and [IO.Path]::IsPathRooted([string]$value)) { $target=[string]$value;break }
        }
        # Legacy smoke records stored only the Temp directory's leaf name.
        if (-not $target -and $h.toProject -cmatch '^beyin-smoke[A-Za-z0-9_.-]*$') { $target=Join-Path ([IO.Path]::GetTempPath()) ([string]$h.toProject) }
        if (-not $target -and -not $h.toProject -and $h.from.project -cmatch '^beyin-(?:[A-Za-z0-9]+-)*smoke[A-Za-z0-9_.-]*$') { $target=Join-Path ([IO.Path]::GetTempPath()) ([string]$h.from.project) }
        if ($target -and -not (Test-Path -LiteralPath $target -PathType Container)) { $reasons+='hedef klasoru yok' }
        if ($reasons.Count) { [pscustomobject]@{Id=[string]$h.id;To=[string]$h.to;Reason=($reasons -join '; ');Target=$target} }
    }
}

function Test-BeyinDevirsizKonum {
    # DEVIR YETIMI (2026-11-06, 78 acik aktarimin 38'i): takim iscisi worktree'si
    # (.agentchef-worktrees\R...\TASK-x, _integration) ve gecici klasor oturumlarinin devri,
    # o klasorde bir daha oturum acilmadigi icin HIC teslim edilmiyor, sonsuza dek acik kaliyordu.
    # $true: bu konumdan/proje adindan devir yazilmaz (ve triyajda yetim sayilir).
    param([string]$Yol = '', [string]$Proje = '')
    if ($Proje -cmatch '^(TASK-[A-Z0-9][A-Za-z0-9-]*|_integration)$') { return $true }
    if ($Proje -cmatch '^beyin-(?:[A-Za-z0-9]+-)*smoke[A-Za-z0-9_.-]*$') { return $true }
    if (-not $Yol) { return $false }
    try {
        $tam = [IO.Path]::GetFullPath($Yol).TrimEnd('\') + '\'
        if ($tam -match '\\\.agentchef-worktrees\\') { return $true }
        $tmp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
        if ($tam.StartsWith($tmp, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    } catch { }
    return $false
}

function Get-BeyinTeslimKumesi {
    # Herhangi bir oturumda gosterilmis (teslim isareti olan) aktarim kimlikleri: id -> $true.
    param([hashtable]$Paths)
    $k = @{}
    try {
        $kok = Join-Path $Paths.ScrState 'handoff-teslim'
        if (Test-Path -LiteralPath $kok) {
            foreach ($d in @(Get-ChildItem -LiteralPath $kok -Directory -ErrorAction SilentlyContinue)) {
                foreach ($f in @(Get-ChildItem -LiteralPath $d.FullName -File -ErrorAction SilentlyContinue)) { if ($f.Name -notlike '*.*') { $k[$f.Name] = $true } }
            }
        }
    } catch { }
    return $k
}

function Get-BeyinHandoffTriyaj {
    # AKTARIM TOPLA (2026-11-06): acik aktarimlari tek tek '-Tamam' yazmadan siniflar.
    # Yalniz SECIM yapar, yazmaz. Kapatma kurallari (en guvenliden):
    #   devir  : isci/gecici klasor oturumundan            -> yetim (o klasorde yeni oturum acilmaz)
    #            ayni ajan+projede daha yeni devir var     -> yerine yenisi geldi (gecerli olan son devirdir)
    #            7 gunden eski                              -> bayat
    #   yanit  : teslim edildi ya da okundu                -> tek atimlik yanit ulasti
    #            7 gunden eski                              -> bayat
    #   soru   : teslim edildi/okundu ve 3 gunden eski      -> karsi ajan gordu, yanitlamadi/kapatmadi
    #            hic teslim edilmedi ve 14 gunden eski      -> bayat
    # Digerleri KALIR (Karar='kalsin'): taze ya da henuz gorulmemis mesaj kapatilmaz.
    param([hashtable]$Paths, [datetime]$Simdi = [datetime]::UtcNow)
    $acik = @(Get-BeyinHandoffListe -Paths $Paths | Where-Object { [string]$_.status -eq 'acik' })
    $teslim = Get-BeyinTeslimKumesi -Paths $Paths
    $sonDevir = @{}
    foreach ($h in $acik) {
        if ([string]$h.kind -ne 'devir') { continue }
        $k = "$($h.to)|$($h.from.project)"
        if (-not $sonDevir.ContainsKey($k) -or [string]$h.ts -gt [string]$sonDevir[$k]) { $sonDevir[$k] = [string]$h.ts }
    }
    foreach ($h in $acik) {
        $gun = 0.0
        try { $gun = ($Simdi.ToUniversalTime() - [datetime]::Parse([string]$h.ts).ToUniversalTime()).TotalDays } catch { }
        $gordu = [bool]($teslim.ContainsKey([string]$h.id) -or ($h.PSObject.Properties['readTs'] -and $h.readTs))
        $tur = [string]$h.kind; $neden = ''
        switch ($tur) {
            'devir' {
                if (Test-BeyinDevirsizKonum -Proje ([string]$h.from.project)) { $neden = 'yetim devir: isci/gecici klasor oturumu' }
                elseif ([string]$h.ts -lt [string]$sonDevir["$($h.to)|$($h.from.project)"]) { $neden = 'yerine daha yeni devir geldi' }
                elseif ($gun -gt 7) { $neden = 'bayat devir (7 gunden eski)' }
            }
            'bilgi' {
                # 2026-11-30: durum/ilerleme raporu turu - yanit beklemez, alici gorunce kapanir
                if ($gordu) { $neden = 'bilgi teslim edildi' }
                elseif ($gun -gt 7) { $neden = 'bayat bilgi (7 gunden eski)' }
            }
            'yanit' {
                if ($gordu) { $neden = 'yanit teslim edildi' }
                elseif ($gun -gt 7) { $neden = 'bayat yanit (7 gunden eski)' }
            }
            default {
                # 2026-11-30 (olculdu: 97 acik, 83'u Codex durum raporu, 4'u '--help'): yardim bayragi
                # metin sanilip kaydedilen bos mesaj hemen; soru isareti tasimayan durum raporu 2 gunde kapanir.
                $q = ([string]$h.question).Trim()
                if ($q -match '^(-{1,2}|/)?(help|h|\?|yardim)$' -or $q.Length -lt 3) { $neden = 'bos/yardim cagrisi (mesaj degil)' }
                # gorulmemis mesaj erken kapanmaz: alici hic gormeden kaybolmasin (teslim edildiyse 2 gun, edilmediyse 7 gun)
                # yalniz Codex durum raporu; istek kelimesi tasiyan mesaj (Turkce soru isaretsiz yazilir) KALIR
                elseif ($q -notmatch '\?' -and [string]$h.from.agent -eq 'codex' -and -not (Test-BeyinMatch -Text $q -Pattern 'l[uü]tfen|yap|bak|kontrol|onay|bekl[iİı]y|karar|soru|gerek|[iİı]ster|yan[ıiİ]tla|cevap') -and (($gordu -and $gun -gt 2) -or $gun -gt 7)) { $neden = 'bilgi raporu (soru yok), teslim edildi ya da 7 gunden eski' }
                elseif ($gordu -and $gun -gt 3) { $neden = 'teslim edildi, 3 gundur kapatilmadi' }
                elseif (-not $gordu -and $gun -gt 14) { $neden = 'bayat (14 gundur teslim edilemedi)' }
            }
        }
        [pscustomobject]@{
            Id = [string]$h.id; To = [string]$h.to; Tur = $tur; Proje = [string]$h.from.project
            Gun = [math]::Round($gun, 1); Gordu = $gordu
            Karar = $(if ($neden) { 'kapat' } else { 'kalsin' }); Neden = $neden
            Ozet = (([string]$h.question) -replace '\s+', ' ')
        }
    }
}

function Invoke-BeyinHandoffTopla {
    # Triyajin 'kapat' kararlarini uygular (alici adina, -Bayat ile ayni yetki sozlesmesi).
    # Donus: @{ Aday; Kapandi; Hata; Kalan }.
    param([hashtable]$Paths, [string]$Kapatan = 'beyin', [switch]$Uygula, [datetime]$Simdi = [datetime]::UtcNow)
    $r = @{ Aday = 0; Kapandi = 0; Hata = 0; Kalan = 0; Liste = @() }
    $t = @(Get-BeyinHandoffTriyaj -Paths $Paths -Simdi $Simdi)
    $r.Liste = $t
    foreach ($x in $t) {
        if ($x.Karar -ne 'kapat') { $r.Kalan++; continue }
        $r.Aday++
        if (-not $Uygula) { continue }
        if (Close-BeyinHandoff -Paths $Paths -Id $x.Id -Agent $x.To -DoneBy "$Kapatan (topla: $($x.Neden))") { $r.Kapandi++ } else { $r.Hata++ }
    }
    if ($Uygula) { Write-BeyinMakbuz -Paths $Paths -Script 'aktar' -Outcome 'AKTAR_TOPLA' -Agent $Kapatan -Note "kapandi=$($r.Kapandi) hata=$($r.Hata) kalan=$($r.Kalan)" }
    return $r
}




function Get-BeyinHandoffSinir {
    # Saklanan alan sinirlari TEK YERDE (2026-12-16). Eskiden 600/300'du: devir notu cumlenin ortasinda
    # kesiliyordu. Baglama basan kancalar kendi (daha kisa) sinirini ayrica uygular; tam metin: beyin aktar.
    return @{ question = 2400; evidence = 1200; scope = 1200; risk = 1200; next = 1200; rejected = 1200; partial = 1200 }
}

function Add-BeyinHandoff {
    param([hashtable]$Paths, [string]$Metin, [string]$Kime, [string]$Kanit = '', [string]$Kapsam = '', [string]$Risk = '',
          [string]$Sonraki = '', [string]$Proje = '', [string]$Kind = 'soru', [string]$Ref = '', [string]$Coordinator = '',
          [string]$FromAgent = '', [string]$FromSession = '', [switch]$GorunumYok, [string]$HedefProje = '',
          [string]$ToWorker = '', [string]$ToSession = '', [string]$FromWorker = '', [string]$TeslimToken = '',
          [string]$Elenen = '', [string]$Yarim = '', [string]$Kaynak = '', [string]$YanitOturum = '',
          [ValidateSet('submitted','working','input-required','completed','failed','canceled')][string]$A2aStatus = 'submitted')
    $handoffArgs = @{}; foreach ($key in $PSBoundParameters.Keys) { $handoffArgs[$key] = $PSBoundParameters[$key] }
    New-Item -ItemType Directory -Force -Path $Paths.Handoff | Out-Null
    try {
        Invoke-BeyinWithLock -LockPath (Join-Path $Paths.Handoff 'events.lock') -Action { Add-BeyinHandoffCore @handoffArgs }
    } catch {
        # Kilit zaman asimi cagirana sozlesmedeki sonucla doner; baska hatalar gizlenmez.
        if ([string]$_.Exception.Message -notlike '*kilit alinamadi*') { throw }
        @{ Ok = $false; Id = ''; Hata = 'aktarim kilidi alinamadi (baska bir yazim suruyor); yeniden dene'; Kod = 'YAZILAMADI'; Maske = 0 }
    }
}

function Add-BeyinHandoffCore {
    # TEK KAYIT YOLU (2026-10-06): aktar.ps1 ve pano brifingi ayni fonksiyondan yazar.
    # Sema v2: kind (soru|brifing|devir), ref (tekillestirme anahtari), coordinator.
    # Alanlar Protect-BeyinSecrets'ten FAIL-CLOSED gecer; yazim geri okunur.
    # Donus: @{ Ok; Id; Hata; Kod; Maske }  Kod: KAYDEDILDI | BOS | REDAKSIYON_DUSTU | YAZILAMADI
    param([hashtable]$Paths, [string]$Metin, [string]$Kime, [string]$Kanit = '', [string]$Kapsam = '', [string]$Risk = '',
          [string]$Sonraki = '', [string]$Proje = '', [string]$Kind = 'soru', [string]$Ref = '', [string]$Coordinator = '',
          [string]$FromAgent = '', [string]$FromSession = '', [switch]$GorunumYok, [string]$HedefProje = '',
          [string]$ToWorker = '', [string]$ToSession = '', [string]$FromWorker = '', [string]$A2aStatus = 'submitted', [string]$TeslimToken = '',
          [string]$Elenen = '', [string]$Yarim = '', [string]$Kaynak = '', [string]$YanitOturum = '')
    $r = @{ Ok = $false; Id = ''; Hata = ''; Kod = ''; Maske = 0 }
    $kisalt = { param([string]$T, [int]$Max) $t = ([string]$T -replace '\s+', ' ').Trim(); if ($t.Length -gt $Max) { $t = $t.Substring(0, $Max - 3) + '...' }; $t }
    # HEDEF DOGRULAMASI (2026-10-07): claude|codex disinda bir hedefe yazilan aktarimi hic
    # kimse almazdi (ornek: BEYIN_BRIFING_KIME yazim hatasi).
    $Kime = ([string]$Kime).Trim().ToLowerInvariant()
    if ($Kime -ne 'claude' -and $Kime -ne 'codex') { $r.Kod = 'HEDEF_GECERSIZ'; $r.Hata = "hedef ajan claude ya da codex olmali: '$Kime'"; return $r }
    # ISCI ADRESI (2026-10-12, sema v3): -ToWorker TASK-x yalniz codex iscisine; Get-BeyinHandoffAcik
    # suzgeci bu alani okur. -FromWorker isciden gelen mesaji etiketler (gorunumde codex/TASK-x).
    $ToWorker = ([string]$ToWorker).Trim().ToUpperInvariant(); $FromWorker = ([string]$FromWorker).Trim().ToUpperInvariant()
    if ($ToWorker -and $ToWorker -cnotmatch '^TASK-\d+$') { $r.Kod = 'HEDEF_GECERSIZ'; $r.Hata = "isci kimligi TASK-<sayi> olmali: '$ToWorker'"; return $r }
    if ($ToWorker -and $Kime -ne 'codex') { $r.Kod = 'HEDEF_GECERSIZ'; $r.Hata = 'isciye adresli mesaj yalniz codex hedefine gider'; return $r }
    if ($FromWorker -and $FromWorker -cnotmatch '^TASK-\d+$') { $FromWorker = '' }
    # Kisa alanlar: yalniz guvenli karakterler, sinirli uzunluk (gorunumde ve baglamda basilir).
    $temiz = { param([string]$T, [int]$Max) ConvertTo-BeyinKisaAd $T $Max }
    $hedefYol=''
    if ($HedefProje -and [IO.Path]::IsPathRooted($HedefProje)) {
        $protectedPath=Protect-BeyinSecrets -Text $HedefProje -Vault $Paths.Vault
        if ($protectedPath.Failed -or $protectedPath.Redactions) { $r.Kod='HEDEF_GECERSIZ';$r.Hata='hedef yolu guvenli kaydedilemiyor';return $r }
        $hedefYol=[IO.Path]::GetFullPath($HedefProje)
        $HedefProje=Split-Path $hedefYol -Leaf
    }
    $Proje = & $temiz $Proje 64; $HedefProje = & $temiz $HedefProje 64; $Ref = & $temiz $Ref 120
    $Coordinator = & $temiz $Coordinator 64; $FromAgent = & $temiz $FromAgent 16; $FromSession = & $temiz $FromSession 64
    $ToSession = & $temiz $ToSession 64
    # MASKE ONCE, KISALTMA SONRA (2026-10-07): eskiden once 600/300'e kesiliyordu; sinirda
    # kesilen bir anahtar desenin asgari uzunlugunun altina dusup kismen kaciyordu.
    $hamAlan = [ordered]@{ question = $Metin; evidence = $Kanit; scope = $Kapsam; risk = $Risk; next = $Sonraki; rejected = $Elenen; partial = $Yarim }
    $sinir = Get-BeyinHandoffSinir
    $alanlar = [ordered]@{}
    foreach ($ad in @($hamAlan.Keys)) {
        $private = Remove-BeyinPrivate -Text ([string]$hamAlan[$ad]) -Vault $Paths.Vault
        $deger = ([string]$private.Text -replace '\s+', ' ').Trim()
        if ($deger) {
            $prot = Protect-BeyinSecrets -Text $deger -Vault $Paths.Vault
            if ([int]$prot.Failed -gt 0) { $r.Kod = 'REDAKSIYON_DUSTU'; $r.Hata = "$($prot.Failed) desen uygulanamadi"; return $r }
            $deger = [string]$prot.Text
            $r.Maske += [int]$prot.Redactions
        }
        $alanlar[$ad] = (& $kisalt $deger $sinir[$ad])
    }
    if (-not $alanlar.question) { $r.Kod = 'BOS'; $r.Hata = 'bos soru/handoff metni'; return $r }
    # R22: teslim token'i TAM YUKE baglanir. Ayni token + ayni yuk = kaybolan yanitin yeniden denemesi (cift kayit yok,
    # mevcut kimlik doner); ayni token + degisen yuk = yeniden KULLANILAMAZ (TOKEN_CAKISMA).
    $yukHash = ''
    if ($TeslimToken) {
        if ($TeslimToken -cnotmatch '^[A-Za-z0-9._-]{8,80}$') { $r.Kod = 'TOKEN_GECERSIZ'; $r.Hata = 'teslim token 8-80 karakter [A-Za-z0-9._-] olmali'; return $r }
        $yukDizesi = (@($Kime, $Kind, $Ref, $HedefProje, $ToWorker, $ToSession, $alanlar.question, $alanlar.evidence, $alanlar.scope, $alanlar.risk, $alanlar.next) -join [char]0x1f)
        # Yeni alanlar yalniz DOLUYKEN eklenir: eski kayitlarin yuk ozeti degismez, yeniden deneme calisir.
        foreach ($ek in @('rejected', 'partial')) { if ($alanlar[$ek]) { $yukDizesi += [char]0x1f + $ek + '=' + $alanlar[$ek] } }
        $yukHash = (-join ([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($yukDizesi)) | ForEach-Object { $_.ToString('x2') }))
        $onceki = @(Get-BeyinHandoffListe -Paths $Paths -Hepsi | Where-Object { [string]$_.teslimToken -ceq $TeslimToken } | Select-Object -First 1)
        if ($onceki.Count) {
            if ([string]$onceki[0].yukHash -ceq $yukHash) { $r.Ok = $true; $r.Id = [string]$onceki[0].id; $r.Kod = 'TEKRAR'; return $r }
            $r.Kod = 'TOKEN_CAKISMA'; $r.Hata = "teslim token baska bir yukle zaten kullanildi ($($onceki[0].id)); yuk degistiyse yeni token kullan"; return $r
        }
    }
    # Ref is the producer's event identity. Distinct states and recipients never merge.
    if ($Ref) {
        $existing = @(Get-BeyinHandoffListe -Paths $Paths -Hepsi | Where-Object {
            $_.ref -eq $Ref -and $_.from.agent -eq $FromAgent -and $_.from.worker -eq $FromWorker -and
            $_.to -eq $Kime -and $_.toWorker -eq $ToWorker -and $_.toSession -eq $ToSession -and
            $_.toProject -eq $HedefProje -and $_.kind -eq $Kind -and (Get-BeyinHandoffState $_) -eq $A2aStatus -and
            # Devir ref'i oturumu gosterir, olayi degil: metin degistiyse yeni kayittir, yoksa yeni devir yutulur.
            ($Kind -ne 'devir' -or [string]$_.question -ceq [string]$alanlar.question)
        } | Select-Object -First 1)
        if ($existing.Count) {
            $h = $existing[0]
            $count = 1; if ($h.PSObject.Properties['occurrences']) { $count = [int]$h.occurrences }
            $h | Add-Member -NotePropertyName occurrences -NotePropertyValue ($count + 1) -Force
            $saved = Set-BeyinHandoff -Paths $Paths -Kayit $h
            $r.Ok = $saved.Ok; $r.Id = [string]$h.id; $r.Kod = 'TEKILLESTIRILDI'; $r.Hata = $saved.Hata
            return $r
        }
    }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $id = (Get-Date).ToString('yyyyMMddTHHmmss', $inv) + '-' + ([guid]::NewGuid().ToString('N').Substring(0, 4))
    $surum = $(if ($ToWorker -or $ToSession -or $FromWorker) { 3 } else { 2 })
    $kayit = [ordered]@{
        v = $surum; id = $id; ts = (Get-Date).ToString('o', $inv)
        from = [ordered]@{ agent = $FromAgent; session = $FromSession; project = $Proje; worker = $FromWorker }
        to = $Kime; toProject = $HedefProje; toProjectPath = $hedefYol; toWorker = $ToWorker; toSession = $ToSession
        kind = $(if ($Kind) { $Kind } else { 'soru' }); ref = $Ref; coordinator = $Coordinator
        question = $alanlar.question; evidence = $alanlar.evidence; scope = $alanlar.scope; risk = $alanlar.risk; next = $alanlar.next
        status = 'acik'; a2aStatus = $A2aStatus; occurrences = 1; doneBy = ''; doneTs = ''
    }
    # elenen yol + neden, yarim kalan degisiklik ve kaynak surum: alan kisi ayni yolu yeniden denemesin.
    foreach ($ek in @('rejected', 'partial')) { if ($alanlar[$ek]) { $kayit[$ek] = $alanlar[$ek] } }
    if (([string]$Kaynak).Trim() -cmatch '^[0-9a-f]{7,40}$') { $kayit['rev'] = ([string]$Kaynak).Trim() }
    # Yanit once soruyu soran oturuma gider. Baglayici adres degil: o oturum kapandiysa eski yol gecerli.
    if ($YanitOturum) { $kayit['replySession'] = $YanitOturum }
    if ($TeslimToken) { $kayit['teslimToken'] = $TeslimToken; $kayit['yukHash'] = $yukHash }
    $yaz = Set-BeyinHandoff -Paths $Paths -Kayit $kayit
    if (-not $yaz.Ok) { $r.Kod = 'YAZILAMADI'; $r.Hata = $yaz.Hata; return $r }
    $geri = Get-BeyinHandoff -Paths $Paths -Id $id
    if (-not $geri -or [string]$geri.question -ne [string]$alanlar.question) { $r.Kod = 'YAZILAMADI'; $r.Hata = 'geri okuma farkli ya da yok'; return $r }
    if (-not $GorunumYok) { $null = Update-BeyinAktarimlarMd -Paths $Paths }
    $r.Ok = $true; $r.Id = $id; $r.Kod = 'KAYDEDILDI'
    Write-BeyinMakbuz -Paths $Paths -Script 'aktar' -Outcome 'KAYDEDILDI' -Agent $FromAgent -Note $id
    return $r
}





function Read-BeyinHandoff {
    param([hashtable]$Paths, [string]$Id, [string]$Agent = '')
    if (-not (Test-Path -LiteralPath $Paths.Handoff)) { return $null }
    if (-not $Agent) { $Agent = Get-BeyinAgent }
    Invoke-BeyinWithLock -LockPath (Join-Path $Paths.Handoff 'events.lock') -Action {
        $h = Get-BeyinHandoff -Paths $Paths -Id $Id
        if (-not $h -or $h.to -ne $Agent) { return $null }
        if (-not $h.PSObject.Properties['readTs'] -or -not $h.readTs) {
            $h | Add-Member -NotePropertyName readTs -NotePropertyValue (Get-BeyinIsoNow) -Force
            if (-not (Set-BeyinHandoff -Paths $Paths -Kayit $h).Ok) { throw 'read receipt could not be persisted' }
            Write-BeyinMakbuz -Paths $Paths -Script 'aktar' -Outcome 'OKUNDU' -Agent $Agent -Note $Id
        }
        return $h
    }
}

# ============================================================================
# KORUNAN SURECLER (BB5, 2026-10-06): kill guard ve session-start kullanir.
# ============================================================================
function Get-BeyinAtaZinciri {
    # Verilen PID'den yukari ata zinciri: @(@{ Pid; Ad }) (kendisi dahil). CIM, seviye basina ~40 ms.
    param([int]$ProcessId = $PID, [int]$Derinlik = 8)
    # 2026-11-30 (olculdu): seviye basina CIM sorgusu ~500 ms, 8 seviye 4-7 sn; session-start 15 sn
    # tavanini bu yuzden asiyordu. Simdi TEK sorgu (~0.5-1 sn) alinip zincir bellekte yurunur.
    $z = New-Object System.Collections.Generic.List[object]
    $tum = @{}
    try { foreach ($q in @(Get-CimInstance -ClassName Win32_Process -Property ProcessId, ParentProcessId, Name -ErrorAction Stop)) { $tum[[int]$q.ProcessId] = $q } } catch { return $z }
    $cur = $ProcessId
    for ($i = 0; $i -lt $Derinlik -and $cur -gt 0; $i++) {
        $w = $tum[[int]$cur]
        if (-not $w) { break }
        $z.Add(@{ Pid = [int]$w.ProcessId; Ad = [string]$w.Name })
        $ust = [int]$w.ParentProcessId
        if ($ust -eq $cur -or $ust -le 4) { break }
        $cur = $ust
    }
    return $z
}

function Get-BeyinAjanPid {
    # Bu kancayi baslatan ajan sureci: ata zincirinde ilk claude/codex/node.
    param([int]$ProcessId = $PID)
    foreach ($a in @(Get-BeyinAtaZinciri -ProcessId $ProcessId)) {
        if ([string]$a.Ad -match '^(claude|codex|node)(\.exe)?$') { return [int]$a.Pid }
    }
    return 0
}

function Get-BeyinKorunanPid {
    # PID -> aciklama. Kaynaklar: bu surecin ata zinciri, son 24 saatte guncellenmis
    # oturum durumlarindaki canli ajan PID'leri, .state\korunan-pid.json {"pids":[..]}.
    param([hashtable]$Paths)
    $h = @{}
    foreach ($a in @(Get-BeyinAtaZinciri -ProcessId $PID)) { if ($a.Pid -ne $PID) { $h[[int]$a.Pid] = "ata surec: $($a.Ad)" } }
    try {
        $sinir = (Get-Date).AddHours(-24)
        foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Sessions -Filter '*.json' -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge $sinir })) {
            $ham = [IO.File]::ReadAllText($f.FullName)
            $m = [regex]::Match($ham, '"pid"\s*:\s*(\d+)')
            if ($m.Success -and [int]$m.Groups[1].Value -gt 0) {
                $sp = [int]$m.Groups[1].Value
                if (Get-Process -Id $sp -ErrorAction SilentlyContinue) { if (-not $h.ContainsKey($sp)) { $h[$sp] = 'ajan oturumu' } }
            }
        }
    } catch { }
    try {
        $kf = Join-Path $Paths.ScrState 'korunan-pid.json'
        if (Test-Path -LiteralPath $kf) {
            foreach ($m in [regex]::Matches([IO.File]::ReadAllText($kf), '\d+')) { $n = [int]$m.Value; if ($n -gt 4 -and -not $h.ContainsKey($n)) { $h[$n] = 'korunan-pid.json' } }
        }
    } catch { }
    return $h
}

# ============================================================================
# TESLIM HAKKI (2026-10-07): ayni oturumda bir aktarim TEK KEZ gosterilir. Uc teslim yolu
# (session-start, prompt-counter, kill-guard-on.mjs) ayni depoyu kullanir:
# .state\handoff-teslim\<oturum>\<id> isaret dosyasi ATOMIK olusturulur (CreateNew /
# Node 'wx'); olusturabilen gosterir, digerleri atlar. Eskiden her yolun kendi "goruldu"
# listesi vardi: acilista gosterilen ilk arac cagrisinda tekrar geliyordu, paralel arac
# cagrilari ayni mesaji iki kez veriyordu (kod incelemesi, 2026-10-07).
# ============================================================================








function Get-BeyinDevirMetni {
    # Flush ozetindeki '**Devir:**' bolumu (sonraki '**Baslik:**' satirina ya da sona kadar).
    # 'yok' ya da 12 karakterden kisa ise bos dize.
    param([string]$Ozet)
    if (-not $Ozet) { return '' }
    $m = [regex]::Match($Ozet, '(?ms)^\*\*Devir:\*\*[ \t]*(.*?)(?=^\*\*[^*\r\n]+:\*\*|\z)')
    if (-not $m.Success) { return '' }
    $t = ($m.Groups[1].Value -replace '\s+', ' ').Trim()
    if ($t.Length -lt 12 -or $t -match '^(?i)\(?yok\)?\.?$') { return '' }
    return $t
}

function Add-BeyinDevir {
    # DEVIR (BB3, 2026-10-06; AgentSpace handoff dersi): oturum kapanirken ya da
    # sikistirilmadan once ozetleyicinin yazdigi "nerede kaldim / siradaki adim /
    # dokunulmayacak dosyalar" metni, AYNI AJANIN AYNI PROJEDEKI bir sonraki acilisina
    # TEK ATIMLIK aktarim olarak gider (gosterilince kapanir). Ayni oturumun onceki
    # acik devri kapatilir: gecerli olan son devirdir.
    param([hashtable]$Paths, [string]$Ozet, [string]$Agent, [string]$Proje, [string]$SessionKey)
    $r = @{ Ok = $false; Id = ''; Kod = 'YOK' }
    $metin = Get-BeyinDevirMetni -Ozet $Ozet
    if (-not $metin) { return $r }
    $ref = "devir@$SessionKey"
    $eskiler = @(Get-BeyinHandoffListe -Paths $Paths | Where-Object {
            [string]$_.kind -eq 'devir' -and [string]$_.ref -eq $ref -and $_.to -eq $Agent -and $_.from.agent -eq $Agent } | ForEach-Object { [string]$_.id })
    $a = Add-BeyinHandoff -Paths $Paths -Metin $metin -Kime $Agent -Proje $Proje -Kind 'devir' -Ref $ref -FromAgent $Agent -FromSession $SessionKey
    # Once yeni yazilir, sonra eski kapanir: yazim basarisizsa elde kalan tek devir kaybolmaz.
    if ($a.Ok) {
        foreach ($eskiId in $eskiler) {
            if ($eskiId -eq [string]$a.Id) { continue }   # ayni metin: kayit yeniden kullanildi
            $null = Close-BeyinHandoff -Paths $Paths -Id $eskiId -DoneBy 'devir (yenisi yazildi)' -Agent $Agent
        }
    }
    $r.Ok = [bool]$a.Ok; $r.Id = [string]$a.Id; $r.Kod = [string]$a.Kod
    return $r
}

function Sync-BeyinPanoBrifing {
    # TUR BASI BRIFING (2026-10-06, AgentSpace briefingLedger dersi): pano karti review
    # ya da blocked durumuna gecince karsi ajana (koordinator tarafina) TEK brifing
    # aktarimi yazilir; ayni gecis (kart@durum@gecis-zamani) bir daha yazilmaz, kart
    # ilerleyince eski brifing kendiliginden kapanir. Node BASLATILMAZ; board.json
    # damgasi degismediyse dosya bile okunmaz (~1 ms).
    param([hashtable]$Paths, [string]$Tetik = '')
    $r = @{ Yeni = 0; Kapanan = 0; Ms = 0 }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        if (-not $Paths.Board -or -not (Test-Path -LiteralPath $Paths.Board)) { return $r }
        $damgaF = Join-Path $Paths.ScrState 'pano-brifing-son.dat'
        $mt = [string](Get-Item -LiteralPath $Paths.Board).LastWriteTimeUtc.Ticks
        $eski = ''
        if (Test-Path -LiteralPath $damgaF) { try { $eski = ([IO.File]::ReadAllText($damgaF)).Trim() } catch { } }
        if ($eski -eq $mt) { $r.Ms = [int]$sw.ElapsedMilliseconds; return $r }
        $st = Get-Content -LiteralPath $Paths.Board -Raw -Encoding UTF8 | ConvertFrom-Json
        $inv = [Globalization.CultureInfo]::InvariantCulture
        $kartDurum = @{}
        foreach ($k in @($st.tasks)) { if ($k) { $kartDurum[[string]$k.id] = [string]$k.status } }
        $varRef = @{}
        foreach ($h in @(Get-BeyinHandoffListe -Paths $Paths -Hepsi)) {
            if (-not ($h.PSObject.Properties['ref'] -and $h.ref)) { continue }
            $varRef[[string]$h.ref] = $true
            if ($h.status -ne 'tamam' -and $h.PSObject.Properties['kind'] -and $h.kind -eq 'brifing') {
                $parca = ([string]$h.ref) -split '@'
                if ($parca.Count -ge 2 -and $kartDurum.ContainsKey($parca[0]) -and $kartDurum[$parca[0]] -ne $parca[1]) {
                    $h.status = 'tamam'
                    $h | Add-Member -NotePropertyName doneBy -NotePropertyValue 'pano (kart ilerledi)' -Force
                    $h | Add-Member -NotePropertyName doneTs -NotePropertyValue (Get-Date).ToString('o', $inv) -Force
                    if ((Set-BeyinHandoff -Paths $Paths -Kayit $h).Ok) { $r.Kapanan++ }
                }
            }
        }
        $varsayilanKime = 'claude'
        try { $varsayilanKime = ([string](Get-BeyinAyar 'BEYIN_BRIFING_KIME' (Get-BeyinAyarVars 'BEYIN_BRIFING_KIME'))).Trim().ToLowerInvariant() } catch { }
        if ($varsayilanKime -ne 'claude' -and $varsayilanKime -ne 'codex') { $varsayilanKime = 'claude' }   # yazim hatasi: brifing kaybolmasin
        $yazilamadi = $false
        foreach ($k in @($st.tasks)) {
            if (-not $k) { continue }
            $durum = [string]$k.status
            if ($durum -ne 'review' -and $durum -ne 'blocked') { continue }
            $an = ''
            foreach ($hx in @($k.history)) { if ($hx -and [string]$hx.to -eq $durum -and $hx.at) { $an = [string]$hx.at } }
            if (-not $an) { $an = [string]$k.updatedAt }
            $ref = "$($k.id)@$durum@$an"
            if ($varRef.ContainsKey($ref)) { continue }
            $sahip = $(if ($k.owner) { [string]$k.owner.agent } else { '' })
            $kime = $(if ($sahip -eq 'codex') { 'claude' } elseif ($sahip -eq 'claude') { 'codex' } else { $varsayilanKime })
            $rapor = @($k.reports) | Select-Object -Last 1
            $sonH = @($k.handoffs) | Select-Object -Last 1
            $ozet = ''
            if ($sonH) { foreach ($alan in @('outcome', 'summary', 'text', 'body')) { if ($sonH.PSObject.Properties[$alan] -and $sonH.$alan) { $ozet = [string]$sonH.$alan; break } } }
            $metin = $(if ($durum -eq 'review') { "$($k.id) incelemeye hazir: $($k.title)" } else { "$($k.id) TAKILDI (blocked): $($k.title)" })
            $kanit = "rapor: $(if ($rapor) { $rapor } else { 'YOK' }); kanit kaydi: $(@($k.evidence).Count)$(if ($ozet) { '; son devir: ' + $ozet })"
            $sonraki = $(if ($durum -eq 'review') { "dogrula: beyin pano show --task $($k.id); gecerse insan onayi (onayla $($k.id)) + transition done" } else { "karar ver: beyin pano show --task $($k.id)" })
            $proje = $(if ($k.writeScope) { [string]$k.writeScope.repo } else { '' })
            # R22: teslim token'i karti+gecisi tanimlar (ref); yuk hash'i Add-BeyinHandoffCore'da metne baglanir:
            # ayni gecis ayni yukle yeniden denenirse cift kayit olmaz (TEKRAR), yuk degisirse TOKEN_CAKISMA.
            $teslim = 'pano-' + (-join ([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($ref)) | Select-Object -First 12 | ForEach-Object { $_.ToString('x2') }))
            $a = Add-BeyinHandoff -Paths $Paths -Metin $metin -Kime $kime -Kanit $kanit -Sonraki $sonraki -Proje $proje -Kind 'brifing' -Ref $ref `
                -Coordinator ([string]$k.ownerCoordinator) -FromAgent 'pano' -GorunumYok -TeslimToken $teslim
            if (-not $a.Ok -and $a.Kod -eq 'YAZILAMADI') { $yazilamadi = $true }   # kilit/disk: damga basilmaz, sonraki kosu yeniden dener
            if ($a.Ok -and $a.Kod -ne 'TEKRAR') {
                $r.Yeni++; $varRef[$ref] = $true
                Write-BeyinMakbuz -Paths $Paths -Script 'aktar' -Outcome 'BRIFING_KAYDEDILDI' -Agent 'pano' -Reason $Tetik -Note "$($a.Id) ref=$ref -> $kime"
            }
        }
        if ($r.Yeni -gt 0 -or $r.Kapanan -gt 0) {
            $null = Update-BeyinAktarimlarMd -Paths $Paths
            try { if ($Paths.Vault -and (Get-Command Add-BeyinZincirKaydi -ErrorAction SilentlyContinue)) { [void](Add-BeyinZincirKaydi -Vault $Paths.Vault -Tur 'pano' -Olay 'brifing' -Se 'SE2' -Veri @{ yeni = [int]$r.Yeni; kapanan = [int]$r.Kapanan; tetik = [string]$Tetik }) } } catch { }
        }
        if (-not $yazilamadi) { Write-BeyinText -Path $damgaF -Text $mt }
    } catch { }
    $r.Ms = [int]$sw.ElapsedMilliseconds
    return $r
}

# INSAN ONAYI (2026-10-06, kullanici karari): pano karti 'done' icin insan onayi.
# Kayit .state\approvals\<TASK>.json (AgentChef K12 ayni yeri okur: board.json'un
# klasoru). Yazan yalniz iki insan kanali: kullanicinin GERCEK mesajinda tek satir
# 'onayla TASK-x' (prompt-counter) ve etkilesimli terminalde 'beyin pano onayla'.
# 7 gun gecerli, tek kullanimlik (done gecisinde 'kullanildi' damgalanir).
# ONAY TURU (2026-10-12, takim modu): -Tur '' pano karti (TASK-x -> <TASK>.json, v=1,
# bayt-bayt eski bicim; AgentChef K12 ayni dosyayi okur). -Tur baslat|birlestir takim
# kosusu onayi (<runId>.<tur>.json, v=2, 'tur' alani; AgentChef team-run.mjs okur,
# ASLA uretmez). runId: ^[A-Za-z0-9][A-Za-z0-9._-]{2,63}$ - dosya adi bundan turer.
# ONAY SATIRLARI (2026-10-19): kullanici mesajindaki tek satirlik onay komutlari. Tek kaynak (prompt-counter bunu cagirir).
# Kimlik: kart TASK-<harf/rakam/tire> (eskiden yalniz TASK-<sayi>: 'onayla TASK-VP-TR2' sessizce DUSUYORDU), kosu R...
# Satir yalniz komuttan olusur; bastaki/sondaki bosluk, sondaki . ! ve satiri saran tirnak hosgorulur. Fiil ve kimlik
# TAM eslesir ('onaylamam TASK-1' ya da 'onayla TASK-1 ve digeri' onay DEGILDIR). Kimlik harf/rakamla BITER: sondaki
# nokta kimlige yapismaz. Cagiran yalniz kullanicinin KENDI mesajini verir (sentetik turlar disarida kalir).
$script:BeyinOnayKartRx = 'TASK-[A-Za-z0-9](?:[A-Za-z0-9-]{0,46}[A-Za-z0-9])?'







function Get-BeyinOnay {
    # Gecerli (Gun icinde, kullanilmamis) onay kaydi ya da $null.
    param([hashtable]$Paths, [string]$TaskId, [int]$Gun = 7, [string]$Tur = '')
    try {
        if (-not (Test-BeyinOnayKimligi -Id $TaskId -Tur $Tur)) { return $null }
        $f = Get-BeyinOnayYolu -Paths $Paths -Id $TaskId -Tur $Tur
        if (-not (Test-Path -LiteralPath $f)) { return $null }
        $o = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$o.taskId -cne $TaskId -or [string]$o.kullanildi) { return $null }
        if ($Tur -and $o.PSObject.Properties['tur'] -and [string]$o.tur -ne $Tur) { return $null }
        $ts = [datetime]::Parse([string]$o.approvedAt, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
        if ($ts.Kind -eq [DateTimeKind]::Utc) { $ts = $ts.ToLocalTime() }
        if (((Get-Date) - $ts).TotalDays -gt $Gun) { return $null }
        return $o
    } catch { return $null }
}

function Use-BeyinOnay {
    param([hashtable]$Paths, [string]$TaskId, [string]$Kullanan = '', [string]$Tur = '')
    try {
        # Oku-isaretle tek kilit altinda: ayni anda gelen iki komut tek onayi iki kez kullanamaz. Kilit alinamazsa onay yok sayilir.
        $o = Invoke-BeyinWithLock -LockPath (Join-Path $Paths.ScrState 'onay.lock') -TimeoutSeconds 5 -Action {
            $k = Get-BeyinOnay -Paths $Paths -TaskId $TaskId -Tur $Tur
            if (-not $k) { return }
            $k.kullanildi = (Get-Date).ToString('o', [Globalization.CultureInfo]::InvariantCulture)
            $k.kullanan = $Kullanan
            Write-BeyinText -Path (Get-BeyinOnayYolu -Paths $Paths -Id $TaskId -Tur $Tur) -Text (ConvertTo-Json -InputObject $k -Compress) | Out-Null
            $k
        }
        if (-not $o) { return $false }
        # B8: onayin tuketilmesi de zincire (tek kullanimlik onay kaydi izlenebilir).
        try { if ($Paths.Vault -and (Get-Command Add-BeyinZincirKaydi -ErrorAction SilentlyContinue)) { [void](Add-BeyinZincirKaydi -Vault $Paths.Vault -Tur $(if ($Tur) { 'takim' } else { 'pano' }) -Olay 'onay-kullanildi' -Se 'SE2' -Veri @{ id = $TaskId; tur = [string]$Tur; kullanan = [string]$Kullanan }) } } catch { }
        return $true
    } catch { return $false }
}

function Get-BeyinOnayBekleyen {
    # Verilmis ama henuz KULLANILMAMIS gecerli onaylar (doktor ve takim.md icin).
    # Donus: @( @{ Id; Tur; Kanal; ApprovedAt; Yol } )
    param([hashtable]$Paths, [int]$Gun = 7)
    $liste = New-Object System.Collections.Generic.List[object]
    try {
        $dir = Join-Path $Paths.ScrState 'approvals'
        if (-not (Test-Path -LiteralPath $dir)) { return @() }
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            $tur = ''; $id = [IO.Path]::GetFileNameWithoutExtension($f.Name)
            if ($f.Name -match '^(.+)\.(baslat|birlestir)\.json$') { $id = $Matches[1]; $tur = $Matches[2] }
            $o = Get-BeyinOnay -Paths $Paths -TaskId $id -Gun $Gun -Tur $tur
            if ($o) { $liste.Add(@{ Id = $id; Tur = $tur; Kanal = [string]$o.kanal; ApprovedAt = [string]$o.approvedAt; Yol = $f.FullName }) }
        }
    } catch { }
    return $liste.ToArray()
}

# ============================================================================
# ORTAK GOREV PANOSU - OKUMA KATMANI  (2026-10-04, plan #13/#14)  -  beyin pano
# ----------------------------------------------------------------------------
# board.json AgentChef coordination-board.mjs tarafindan yazilir (sema v3: owner,
# writeScope, leaseUntil, brief, evidence). Burasi yalniz OKUR: session-start
# isletim satiri ("Pano: N acik, M bu projede"), sahiplik uyarisi (acik kartin
# yazma kapsami bu repoya dusuyorsa) ve turetilmis pano.md. Node BASLATILMAZ.
# ============================================================================
function Invoke-BeyinNodeUtf8 {
    # node ciktisini KAYIPSIZ yakalar (2026-10-19): `$x = & node ...` ciktiyi [Console]::OutputEncoding ile cozer;
    # Turkce Windows konsolunda (OEM 857) 'çğüş' -> '├ğ─ş' oluyordu (olculdu). Yakalama suresince UTF-8, sonra geri.
    # Dosyalar etkilenmiyordu (node UTF-8 yazar); yalniz sarmalayicinin ekrana bastigi metin bozuktu.
    param([Parameter(Mandatory = $true)][string]$Node, [object[]]$Arglar = @())
    $eski = $null; try { $eski = [Console]::OutputEncoding; [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
    try { return (& $Node @Arglar 2>&1) }
    finally { if ($eski) { try { [Console]::OutputEncoding = $eski } catch { } } }
}
function Get-BeyinAgentChefSearchRoots {
    # One boundary for machine-specific folders; tests replace it with fixture roots.
    $roots = New-Object System.Collections.Generic.List[string]
    foreach ($root in @($env:USERPROFILE, ([Environment]::GetFolderPath('MyDocuments')), ([Environment]::GetFolderPath('Desktop')))) {
        if ($root -and -not $roots.Contains($root)) { $roots.Add($root) }
    }
    foreach ($child in @('source\repos','src','dev','code','kod','projects','Projects','repos','git','github','GitHub')) {
        $root = Join-Path $env:USERPROFILE $child
        if ((Test-Path -LiteralPath $root -PathType Container) -and -not $roots.Contains($root)) { $roots.Add($root) }
    }
    return $roots.ToArray()
}

function Get-BeyinAgentChefKok {
    param([switch]$Hizli)
    # AGENTCHEF YOLU. Sira: (1) ayar BEYIN_AGENTCHEF_KOK, (2) ortam AGENTCHEF_ROOT, (3) onbellek
    # (~\.beyin\agentchef-kok.txt, gecerliyse), (4) tarama: ev klasoru, Belgeler, Masaustu ve bilinen kod
    # klasorlerinin (source\repos, src, dev, code, kod, projects, repos, git, github) BIR seviye altinda
    # scripts\coordination-board.mjs tasiyan ve package.json adi 'agentchef' olan checkout'lar; en yuksek surum.
    # NEDEN (2026-10-14 temiz profil provasi): yalniz ~\agentchef* taraniyordu ve bulunamayinca yazarin
    # kendi makinesindeki Desktop\codex-chef yolu gosteriliyordu; README'ye uyup kodu Belgeler'e klonlayan
    # yeni kullanicida pano/takim/bekci hep dustu. Bulunamazsa Yol BOS doner; cagiran Get-BeyinAgentChefYokMesaji yazar.
    # Donus: @{ Yol; Kaynak (ayar|ortam|onbellek|tarama|yok); Surum; Ayar (gecersiz ayar degeri, varsa) }
    $r = @{ Yol = ''; Kaynak = 'yok'; Surum = ''; Ayar = '' }
    $gecerli = { param([string]$K) $K -and (Test-Path -LiteralPath (Join-Path $K 'scripts\coordination-board.mjs') -PathType Leaf) }
    $surum = { param([string]$K) try { [string]((Get-Content -LiteralPath (Join-Path $K 'package.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version) } catch { '' } }
    $ad = { param([string]$K) try { [string]((Get-Content -LiteralPath (Join-Path $K 'package.json') -Raw -Encoding UTF8 | ConvertFrom-Json).name) } catch { '' } }
    $ayar = ''
    try { $ayar = [string](Get-BeyinAyar 'BEYIN_AGENTCHEF_KOK' '') } catch { }
    if (& $gecerli $ayar) { $r.Yol = $ayar; $r.Kaynak = 'ayar'; $r.Surum = (& $surum $ayar); return $r }
    if ($ayar) { $r.Ayar = $ayar }
    $ortam = [string]$env:AGENTCHEF_ROOT
    if (& $gecerli $ortam) { $r.Yol = $ortam; $r.Kaynak = 'ortam'; $r.Surum = (& $surum $ortam); return $r }
    $onbellek = Join-Path $env:USERPROFILE '.beyin\agentchef-kok.txt'
    # Onbellek 24 saat gecerli (sonra yeniden taranir: yeni klonlanan daha yuksek surum bayat kopyaya takilmasin).
    # Bos satir = "bulunamadi" (negatif onbellek): yalniz -Hizli cagri (her oturum acilisi) icin 10 dk gecerli;
    # pano/takim/doktor gibi acik komutlar her zaman tarar.
    try {
        if (Test-Path -LiteralPath $onbellek) {
            $obYas = ((Get-Date) - (Get-Item -LiteralPath $onbellek).LastWriteTime).TotalMinutes
            $ob = ([string](Get-Content -LiteralPath $onbellek -Raw -Encoding UTF8)).Trim()
            if ($ob -and $obYas -lt 1440 -and (& $gecerli $ob)) { $r.Yol = $ob; $r.Kaynak = 'onbellek'; $r.Surum = (& $surum $ob); return $r }
            if (-not $ob -and $Hizli -and $obYas -lt 10) { return $r }
        }
    } catch { }
    $kokler = @(Get-BeyinAgentChefSearchRoots)
    $enIyi = $null; $enIyiV = $null; $enIyiOn = $false
    foreach ($kok in $kokler) {
        foreach ($a in @(Get-ChildItem -LiteralPath $kok -Directory -ErrorAction SilentlyContinue)) {
            if (-not (& $gecerli $a.FullName)) { continue }
            if ($a.Name -notlike 'agentchef*' -and (& $ad $a.FullName) -ne 'agentchef') { continue }
            # GUVEN (2026-10-14 guvenlik denetimi): taranan klasordeki node betikleri kullanici yetkisiyle calisir.
            # Git checkout'u ise origin adresi '/agentchef' deposunu gostermeli (yedek/kopya klasorleri ve ilgisiz
            # depolar elenir). Kesin sabitleme icin: beyin ayar BEYIN_AGENTCHEF_KOK <yol>.
            $gitCfg = Join-Path $a.FullName '.git\config'
            if (Test-Path -LiteralPath $gitCfg -PathType Leaf) {
                $origin = ''; try { $origin = [string](Select-String -LiteralPath $gitCfg -Pattern '^\s*url\s*=\s*(.+)$' | Select-Object -First 1 | ForEach-Object { $_.Matches[0].Groups[1].Value }) } catch { }
                if ($origin -and $origin -notmatch '[/:]agentchef(\.git)?\s*$') { continue }
            }
            $s = & $surum $a.FullName
            $v = $null; try { $v = [version](($s -split '[-+]')[0]) } catch { }
            $onSurum = [bool]($s -match '-')
            $dahaIyi = (-not $enIyi) -or ($v -and (-not $enIyiV -or $v -gt $enIyiV)) -or ($v -and $enIyiV -and $v -eq $enIyiV -and $enIyiOn -and -not $onSurum)
            if ($dahaIyi) { $enIyi = $a.FullName; $enIyiV = $v; $enIyiOn = $onSurum; $r.Surum = $s }
        }
    }
    if ($enIyi) {
        $r.Yol = $enIyi; $r.Kaynak = 'tarama'
        try { $d = Split-Path $onbellek -Parent; if (Test-Path -LiteralPath $d) { [IO.File]::WriteAllText($onbellek, $enIyi, (New-Object Text.UTF8Encoding $false)) } } catch { }
        return $r
    }
    # negatif onbellek (yalniz -Hizli cagrilar kullanir)
    try { $d = Split-Path $onbellek -Parent; if (Test-Path -LiteralPath $d) { [IO.File]::WriteAllText($onbellek, '', (New-Object Text.UTF8Encoding $false)) } } catch { }
    return $r
}

function Get-BeyinAgentChefYokMesaji {
    # AgentChef bulunamadiginda kullaniciya ne yapacagini soyleyen TEK metin (pano, takim, bekci, doktor ayni metni verir)
    param([hashtable]$Kok, [string]$Gereken = '')
    $s = "AgentChef bulunamadi$(if ($Gereken) { " ($Gereken gerekir)" })."
    if ($Kok -and $Kok.Ayar) { $s += " Ayar BEYIN_AGENTCHEF_KOK gecersiz bir yolu gosteriyor: $($Kok.Ayar) (scripts\coordination-board.mjs yok)." }
    $s += ' Kur: git clone https://github.com/ucsahinn/agentchef.git ; cd agentchef ; npm run chef -- --install --apply.'
    $s += ' Baska bir klasordeyse yerini soyle: beyin ayar BEYIN_AGENTCHEF_KOK <checkout klasoru>'
    return $s
}

function Get-BeyinPanoDurum {
    param([hashtable]$Paths, [string]$Proje = '')
    $r = @{ Var = $false; Toplam = 0; Acik = 0; Todo = 0; Surecte = 0; Inceleme = 0; Bekleyen = 0; BekleyenKartlar = @(); Kartlar = @(); BuProje = @(); Satir = '' }
    try {
        if (-not (Test-Path -LiteralPath $Paths.Board)) { return $r }
        $st = Get-Content -LiteralPath $Paths.Board -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $st -or -not $st.tasks) { $r.Var = $true; return $r }
        $r.Var = $true
        # AgentChef 1.3.3 (sema v4): 'blocked' ACIK sayilir, 'cancelled' kapali. v3 panolarda bu durumlar yoktur; zararsiz.
        $acik = @($st.tasks | Where-Object { $_.status -in @('todo', 'in_progress', 'review', 'blocked') })
        $r.Toplam = @($st.tasks).Count
        $r.Acik = $acik.Count
        $r.Todo = @($acik | Where-Object { $_.status -eq 'todo' }).Count
        $r.Surecte = @($acik | Where-Object { $_.status -eq 'in_progress' }).Count
        $r.Inceleme = @($acik | Where-Object { $_.status -eq 'review' }).Count
        $r.Kartlar = $acik
        # BACKLOG (2026-10-06): AgentChef create kartlari 'backlog'da acar; acik
        # sayilmaz ama gorunmez de kalmamali (12 kart acildi, pano '0 acik' diyordu).
        $r.BekleyenKartlar = @($st.tasks | Where-Object { $_.status -eq 'backlog' })
        $r.Bekleyen = $r.BekleyenKartlar.Count
        if ($Proje) {
            $r.BuProje = @($acik | Where-Object { $_.writeScope -and ([string]$_.writeScope.repo).Equals($Proje, [System.StringComparison]::OrdinalIgnoreCase) })
        }
        if ($r.Acik -gt 0) {
            $ilk = $(if ($r.BuProje.Count) { $r.BuProje[0] } else { $acik[0] })
            $r.Satir = "Pano: $($r.Acik) acik" + $(if ($Proje) { ", $($r.BuProje.Count) bu projede" } else { '' }) +
                       $(if ($r.Bekleyen -gt 0) { ", $($r.Bekleyen) bekleyen" } else { '' }) +
                       " ($($ilk.id) $(if ($ilk.owner) { $ilk.owner.agent } else { '-' })/$($ilk.status))."
        } elseif ($r.Bekleyen -gt 0) {
            $r.Satir = "Pano: 0 acik, $($r.Bekleyen) bekleyen (backlog; ilk $($r.BekleyenKartlar[0].id))."
        }
    } catch { }
    return $r
}

function Get-BeyinPanoCakisma {
    # YOL CAKISMASI (2026-10-06, AgentSpace CONFLICT-NOTICE dersi): ayni repoya yazan
    # acik kartlarin yazma kapsamlari kesisiyor mu? Esitlik ya da dizin on eki
    # ('docs' ~ 'docs/a.md'); glob iceren yolda literal onek karsilastirilir (fazla
    # raporlar, asla eksik raporlamaz). Donus: @( @{ A; B; Yol; Izole } ).
    param([object[]]$Kartlar)
    $sonuc = New-Object System.Collections.Generic.List[object]
    # BLOCKED KILIT BIRAKIR (BB6, kullanici karari 2026-10-06; AgentChef K2 ayni anlam):
    # kilitli kartin yazma kapsami baskasini engellemez, cakisma sayilmaz.
    $liste = @($Kartlar | Where-Object { $_ -and [string]$_.status -ne 'blocked' -and $_.writeScope -and @($_.writeScope.paths).Count -gt 0 })
    for ($i = 0; $i -lt $liste.Count; $i++) {
        for ($j = $i + 1; $j -lt $liste.Count; $j++) {
            $a = $liste[$i]; $b = $liste[$j]
            if (-not ([string]$a.writeScope.repo).Equals([string]$b.writeScope.repo, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            $bulundu = $false
            foreach ($pa in @($a.writeScope.paths)) {
                foreach ($pb in @($b.writeScope.paths)) {
                    $x = (([string]$pa).Trim().Replace('\', '/').ToLowerInvariant() -split '[\*\?]')[0]
                    $y = (([string]$pb).Trim().Replace('\', '/').ToLowerInvariant() -split '[\*\?]')[0]
                    while ($x.StartsWith('./')) { $x = $x.Substring(2) }
                    while ($y.StartsWith('./')) { $y = $y.Substring(2) }
                    $x = $x.TrimEnd('/'); $y = $y.TrimEnd('/')
                    if (-not $x -or -not $y) { continue }
                    if ($x -eq $y -or $x.StartsWith($y + '/') -or $y.StartsWith($x + '/')) {
                        $sonuc.Add([pscustomobject]@{ A = [string]$a.id; B = [string]$b.id; Yol = $(if ($x.Length -le $y.Length) { $x } else { $y })
                            Izole = (([string]$a.isolation -eq 'worktree') -or ([string]$b.isolation -eq 'worktree')) })
                        $bulundu = $true; break
                    }
                }
                if ($bulundu) { break }
            }
        }
    }
    return $sonuc.ToArray()
}

function Update-BeyinPanoMd {
    # Turetilmis gorunum: 10-command-center\pano.md. Kuratorlu alana yazmaz.
    param([hashtable]$Paths)
    $r = @{ Ok = $false; Yol = ''; Acik = 0 }
    try {
        $d = Get-BeyinPanoDurum -Paths $Paths
        $inv = [Globalization.CultureInfo]::InvariantCulture
        $st = $null
        if (Test-Path -LiteralPath $Paths.Board) { $st = Get-Content -LiteralPath $Paths.Board -Raw -Encoding UTF8 | ConvertFrom-Json }
        $tum = @($(if ($st) { $st.tasks } else { @() }))
        function Kisa([string]$T, [int]$N) { $t = [string]$T; if ($t.Length -gt $N) { $t = $t.Substring(0, $N - 3) + '...' }; return ($t -replace '\|', '/') -replace '\r?\n', ' ' }
        function Zaman([string]$T) { if (-not $T) { return '-' }; try { return ([datetime]::Parse($T, $inv)).ToLocalTime().ToString('MM-dd HH:mm', $inv) } catch { return $T } }


        $sb = New-Object System.Text.StringBuilder
        [void]$sb.AppendLine('---')
        [void]$sb.AppendLine('type: "derived"')
        [void]$sb.AppendLine('title: "Ortak gorev panosu"')
        [void]$sb.AppendLine("updated: `"$((Get-Date).ToString('o', $inv))`"")
        [void]$sb.AppendLine('---')
        [void]$sb.AppendLine('# Ortak gorev panosu')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('> **Turetilmis dosya** - `beyin pano` her degisiklikte yeniden yazar; elle duzenleme. Kaynak: `motor/scripts/.state/board.json` (AgentChef coordination-board sema v3-v5; bilinmeyen alanlar yok sayilir).')
        [void]$sb.AppendLine('> Kural: yazma kapsami iceren her delegasyondan once kart acilir; `todo -> in_progress` icin brief (7 alan) ve yazma kapsami varsa canli kira gerekir.')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine("## Acik ($($d.Acik))")
        [void]$sb.AppendLine('')
        if ($d.Acik -eq 0) { [void]$sb.AppendLine('(acik kart yok)') }
        else {
            [void]$sb.AppendLine('| Kart | Durum | Sahip | Yazma kapsami | Kira (yerel) | Brief | Kanit | Baslik |')
            [void]$sb.AppendLine('| --- | --- | --- | --- | --- | --- | --- | --- |')
            foreach ($k in $d.Kartlar) {
                $sahip = $(if ($k.owner) { "$($k.owner.agent)$(if ($k.owner.session) { '/' + $k.owner.session })" } else { '-' })
                $ws = $(if ($k.writeScope) { "$($k.writeScope.repo): $(Kisa (@($k.writeScope.paths) -join ', ') 90)" } else { '-' })
                # IZOLASYON / KILIT (BB6, ileriye uyumlu): AgentChef 1.3.5 'isolation' alani
                # varsa kapsam hucresine eklenir; blocked kart kilidini birakmistir.
                if ([string]$k.isolation -eq 'worktree') { $ws += ' [worktree]' }
                if ([string]$k.status -eq 'blocked' -and $k.writeScope) { $ws += ' (kilit birakildi)' }
                # KANIT YOK (2026-10-06): calisilan ya da incelemedeki kartta tek kanit yoksa
                # isaret; 'todo' isaretlenmez (henuz baslamadi).
                $kanitSay = @($k.evidence).Count
                $kanitHucre = $(if (($kanitSay -eq 0 -and $k.status -in @('in_progress', 'review'))) { '**KANIT YOK**' } else { [string]$kanitSay })
                [void]$sb.AppendLine("| ``$($k.id)`` | $($k.status) | $sahip | $ws | $(Zaman $k.leaseUntil) | $(if ($k.brief) { 'var' } else { 'YOK' }) | $kanitHucre | $(Kisa $k.title 70) |")
            }
            $kanitsiz = @($d.Kartlar | Where-Object { @($_.evidence).Count -eq 0 -and $_.status -in @('in_progress', 'review') }).Count
            if ($kanitsiz -gt 0) { [void]$sb.AppendLine(''); [void]$sb.AppendLine("> **KANIT YOK:** $kanitsiz kart calisiliyor ya da incelemede ama tek kanit kaydi yok.") }
        }
        if ($d.Bekleyen -gt 0) {
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine("## Bekleyen (backlog, $($d.Bekleyen))")
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine('| Kart | Sahip | Yazma kapsami | Brief | Baslik |')
            [void]$sb.AppendLine('| --- | --- | --- | --- | --- |')
            foreach ($k in $d.BekleyenKartlar) {
                $ws = $(if ($k.writeScope) { "$($k.writeScope.repo): $(Kisa (@($k.writeScope.paths) -join ', ') 70)" } else { '-' })
                [void]$sb.AppendLine("| ``$($k.id)`` | $(if ($k.owner) { $k.owner.agent } else { '-' }) | $ws | $(if ($k.brief) { 'var' } else { 'YOK' }) | $(Kisa $k.title 70) |")
            }
        }
        # 1.3.3: 'cancelled' da kapali listesine girer (status sutununda ayirt edilir).
        $kapali = @($tum | Where-Object { $_.status -in @('done', 'cancelled') } | Select-Object -Last 20)
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine("## Bitti (son $($kapali.Count))")
        [void]$sb.AppendLine('')
        if ($kapali.Count -eq 0) { [void]$sb.AppendLine('(henuz biten kart yok)') }
        else {
            [void]$sb.AppendLine('| Kart | Durum | Sahip | Kanit | Baslik |')
            [void]$sb.AppendLine('| --- | --- | --- | --- | --- |')
            foreach ($k in $kapali) { [void]$sb.AppendLine("| ``$($k.id)`` | $($k.status) | $(if ($k.owner) { $k.owner.agent } else { '-' }) | $(@($k.evidence).Count) | $(Kisa $k.title 70) |") }
        }
        $yol = Join-Path (Join-Path $Paths.Vault '10-command-center') 'pano.md'
        Write-BeyinText -Path $yol -Text $sb.ToString()
        $r.Yol = $yol; $r.Acik = $d.Acik; $r.Ok = (Test-Path -LiteralPath $yol)
    } catch { }
    return $r
}

# ============================================================================
# TAKIM KOSUSU - OKUMA KATMANI  (2026-10-12, takim modu)  -  beyin takim
# ----------------------------------------------------------------------------
# <state>\team-runs\<runId>.json AgentChef scripts/team-run.mjs tarafindan yazilir
# (sef = kullanicinin Claude oturumu, 1-4 Codex iscisi; her isci bir pano karti).
# Burasi yalniz OKUR: session-start isletim satiri ("Takim: ..."), turetilmis
# takim.md, isci oturumu -> kart eslemesi (maliyet). Node BASLATILMAZ.
# Esleme iki kaynaktan: motorun workers[].codexThreadId (bildirim) ve isci
# session-start'in yazdigi takim-oturum\<runId>.jsonl (gozlem; celiskide kazanir).
# Durum sozlugu motorun sozlesmesinden; yeniden adlandirma tek yerden.
# ============================================================================
$script:BeyinTakimAcik = @('planned', 'running', 'paused', 'collected', 'integrated', 'verified')
$script:BeyinTakimCalisan = @('queued', 'spawning', 'running')
$script:BeyinTakimOnayGerek = @{ baslat = @('planned'); birlestir = @('verified') }

function Get-BeyinTakimKosular {
    param([hashtable]$Paths)
    $liste = New-Object System.Collections.Generic.List[object]
    try {
        if (-not (Test-Path -LiteralPath $Paths.TeamRuns)) { return @() }
        foreach ($f in @(Get-ChildItem -LiteralPath $Paths.TeamRuns -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            try {
                $o = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($o -and $o.runId) { $liste.Add($o) }
            } catch { }
        }
    } catch { }
    return @($liste | Sort-Object -Property @{ Expression = { [string]$_.updatedAt } } -Descending)
}

# Takim isci paneli (2026-10-13): beyin takim start motorun ham `watch` sekmesini kapatir (AGENTCHEF_TEAM_PANE=off)
# ve her isci icin motor/scripts/takim-izle.ps1 panelini Windows Terminal sekmesinde acar. Ayar BEYIN_TAKIM_PANEL:
# on (varsayilan, premium panel) | motor (motorun kendi izleyicisi) | off (sekme acma). wt argv'sinde ';' olmaz
# (wt ';' gorunce yeni sekme komutu sanir ve yardim penceresi acar).
function Test-BeyinTakimKimlik([string]$Kimlik) { return [bool]($Kimlik -cmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\z') }
function Get-BeyinTakimPanelArgv {
    param([Parameter(Mandatory=$true)]$Paths, [Parameter(Mandatory=$true)][string]$RunId, [Parameter(Mandatory=$true)][string]$TaskId, [string]$Role = '')
    $izle = Join-Path $Paths.Scripts 'takim-izle.ps1'
    # kimlikler kosu kaydindan (isci yazabilir) gelir: wt argumanina girmeden once katı bicim (tirnak/; ile alt komut enjeksiyonu yok)
    if (-not (Test-BeyinTakimKimlik $RunId) -or -not (Test-BeyinTakimKimlik $TaskId)) { return $null }
    $Role = $Role -creplace '[^A-Za-z0-9_ -]', ''
    $baslik = ("$TaskId $Role $RunId".Trim() -replace '[;"]', ' ')
    return @('-w', '0', 'new-tab', '--title', $baslik, 'powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $izle, '-Vault', [string]$Paths.Vault, '-Run', $RunId, '-Kart', $TaskId)
}
function Open-BeyinTakimPanel {
    param([Parameter(Mandatory=$true)]$Paths, [Parameter(Mandatory=$true)][string]$RunId, [string[]]$TaskIds = @())
    $mod = [string]$(if ($env:BEYIN_TAKIM_PANEL) { $env:BEYIN_TAKIM_PANEL } else { 'on' })
    if ($mod -ne 'on') { return @{ Ok = $true; Acilan = 0; Neden = "BEYIN_TAKIM_PANEL=$mod" } }
    if (-not (Test-BeyinTakimKimlik $RunId)) { return @{ Ok = $false; Acilan = 0; Neden = 'gecersiz kosu kimligi' } }
    $wt = (Get-Command wt.exe -ErrorAction SilentlyContinue).Source
    if (-not $wt) { return @{ Ok = $false; Acilan = 0; Neden = 'wt.exe yok' } }
    $kayit = Join-Path $Paths.TeamRuns "$RunId.json"
    if (-not (Test-Path -LiteralPath $kayit)) { return @{ Ok = $false; Acilan = 0; Neden = 'kosu kaydi yok' } }
    $rr = Get-Content -LiteralPath $kayit -Raw -Encoding UTF8 | ConvertFrom-Json
    $n = 0
    $sadecePano = [bool]($TaskIds -contains 'pano'); if ($sadecePano) { $TaskIds = @() }
    if (-not $TaskIds.Count) {
        # once kosu panosu (tum kosu tek ekranda), sonra isci panelleri
        $argv0 = @('-w', '0', 'new-tab', '--title', ("$RunId koşu panosu" -replace '[;"]', ' '), 'powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $Paths.Scripts 'takim-izle.ps1'), '-Vault', [string]$Paths.Vault, '-Run', $RunId)
        try { Start-Process -FilePath $wt -ArgumentList (@($argv0 | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' ') | Out-Null; $n++ } catch { }
    }
    foreach ($w in @($rr.workers)) {
        if (-not $w -or $sadecePano) { continue }
        if ($TaskIds.Count -and ($TaskIds -notcontains [string]$w.taskId)) { continue }
        $argv = Get-BeyinTakimPanelArgv -Paths $Paths -RunId $RunId -TaskId ([string]$w.taskId) -Role ([string]$w.role)
        if (-not $argv) { continue }   # gecersiz isci kimligi: panel acilmaz
        try { Start-Process -FilePath $wt -ArgumentList (@($argv | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' ') | Out-Null; $n++ } catch { }
    }
    return @{ Ok = $true; Acilan = $n; Neden = '' }
}

function Test-BeyinPidSahibi {
    # PID YENIDEN KULLANIMI (2026-11-26): kayitta duran pid'li surec yasiyor diye isci canli SAYILMAZ.
    # Windows PID'leri geri dagitir; 2026-11-10 kosusunun isci pid'i 2026-11-25'te esbuild'e verilmisti ve
    # bekci/merkez onu "canli isci" gosterdi. Surec, kaydin baslangicindan (startedAt) Tolerans'tan daha
    # GEC baslamissa baska bir surectir. Baslangic yoksa ya da surecin StartTime'i okunamiyorsa eski
    # davranis (yalniz varlik) korunur: gosterim icin yeterli; oldurme yolu bu fonksiyona guvenmemeli.
    param([int]$ProcessId, $Baslangic, [int]$ToleransDk = 10, [hashtable]$Onbellek = $null)
    if ($ProcessId -le 0) { return $false }
    $pr = $null
    if ($Onbellek -and $Onbellek.ContainsKey('Surecler')) { $pr = $Onbellek.Surecler[[int]$ProcessId] }
    else { $pr = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue }
    if (-not $pr) { return $false }
    if (-not $Baslangic) { return $true }
    $bas = $null
    try { $bas = ([datetimeoffset]::Parse([string]$Baslangic, [Globalization.CultureInfo]::InvariantCulture)).LocalDateTime } catch { return $true }
    $st = $null
    try { $st = $pr.StartTime } catch { return $true }
    if (-not $st) { return $true }
    return ($st -le $bas.AddMinutes($ToleransDk))
}

function Get-BeyinTakimDurum {
    # Donus: @{ Var; Kosular; Acik; Isci; OnayBekleyen=@(@{RunId;Tur}); Satir (<=200) }
    param([hashtable]$Paths)
    $r = @{ Var = $false; Kosular = @(); Acik = @(); Isci = 0; OnayBekleyen = @(); Satir = '' }
    try {
        $r.Var = [bool](Test-Path -LiteralPath $Paths.TeamRuns)
        $r.Kosular = @(Get-BeyinTakimKosular -Paths $Paths)
        $r.Acik = @($r.Kosular | Where-Object { $script:BeyinTakimAcik -contains [string]$_.status })
        $bekleyen = New-Object System.Collections.Generic.List[object]
        $parca = New-Object System.Collections.Generic.List[string]
        foreach ($k in $r.Acik) {
            $calisan = @($k.workers | Where-Object { $script:BeyinTakimCalisan -contains [string]$_.status }).Count
            $r.Isci += $calisan
            foreach ($tur in @('baslat', 'birlestir')) {
                if ($script:BeyinTakimOnayGerek[$tur] -contains [string]$k.status) {
                    if (-not (Get-BeyinOnay -Paths $Paths -TaskId ([string]$k.runId) -Tur $tur)) { $bekleyen.Add(@{ RunId = [string]$k.runId; Tur = $tur }) }
                }
            }
            $parca.Add("$($k.runId) $($k.status)" + $(if (@($k.workers).Count) { " $calisan/$(@($k.workers).Count) isci" } else { '' }))
        }
        $r.OnayBekleyen = $bekleyen.ToArray()
        if ($r.Acik.Count -gt 0) {
            $s = "Takim: $($r.Acik.Count) kosu acik (" + ($parca -join '; ') + ')'
            if ($r.OnayBekleyen.Count) { $s += '; onay bekliyor: ' + (@($r.OnayBekleyen | ForEach-Object { "$($_.Tur) $($_.RunId)" }) -join ', ') }
            $s += '.'
            if ($s.Length -gt 200) { $s = $s.Substring(0, 197) + '...' }
            $r.Satir = $s
        }
    } catch { }
    return $r
}

function Get-BeyinTakimIsciler {
    # Codex oturum kimligi -> @{ RunId; Kart; Kaynak (motor|gozlem) }
    param([hashtable]$Paths)
    $map = @{}
    try {
        foreach ($k in @(Get-BeyinTakimKosular -Paths $Paths)) {
            foreach ($w in @($k.workers)) {
                if (-not $w) { continue }
                $sid = ''
                if ($w.PSObject.Properties['codexThreadId'] -and $w.codexThreadId) { $sid = [string]$w.codexThreadId }
                elseif ($w.PSObject.Properties['sessionId'] -and $w.sessionId) { $sid = [string]$w.sessionId }
                if ($sid) { $map[$sid] = @{ RunId = [string]$k.runId; Kart = [string]$w.taskId; Kaynak = 'motor' } }
            }
        }
        if (Test-Path -LiteralPath $Paths.TakimOturum) {
            foreach ($f in @(Get-ChildItem -LiteralPath $Paths.TakimOturum -Filter '*.jsonl' -File -ErrorAction SilentlyContinue)) {
                $run = [IO.Path]::GetFileNameWithoutExtension($f.Name)
                foreach ($satir in @(Get-Content -LiteralPath $f.FullName -Encoding UTF8 -ErrorAction SilentlyContinue)) {
                    if (-not ([string]$satir).Trim()) { continue }
                    try {
                        $o = $satir | ConvertFrom-Json
                        if ($o.sessionId -and $o.kart) { $map[[string]$o.sessionId] = @{ RunId = $run; Kart = [string]$o.kart; Kaynak = 'gozlem' } }
                    } catch { }
                }
            }
        }
    } catch { }
    return $map
}

function Update-BeyinTakimMd {
    # Turetilmis gorunum: 10-command-center\takim.md. Kuratorlu alana yazmaz.
    param([hashtable]$Paths)
    $r = @{ Ok = $false; Yol = ''; Acik = 0 }
    try {
        $d = Get-BeyinTakimDurum -Paths $Paths
        $inv = [Globalization.CultureInfo]::InvariantCulture
        function Kisa([string]$T, [int]$N) { $t = [string]$T; if ($t.Length -gt $N) { $t = $t.Substring(0, $N - 3) + '...' }; return ($t -replace '\|', '/') -replace '\r?\n', ' ' }
        function Zaman([string]$T) { if (-not $T) { return '-' }; try { return ([datetime]::Parse($T, $inv)).ToLocalTime().ToString('MM-dd HH:mm', $inv) } catch { return $T } }
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.AppendLine('---')
        [void]$sb.AppendLine('type: "derived"')
        [void]$sb.AppendLine('title: "Takim kosulari"')
        [void]$sb.AppendLine("updated: `"$((Get-Date).ToString('o', $inv))`"")
        [void]$sb.AppendLine('---')
        [void]$sb.AppendLine('# Takim kosulari')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('> **Turetilmis dosya** - `beyin takim` her degisiklikte yeniden yazar; elle duzenleme. Kaynak: `motor/scripts/.state/team-runs/` (AgentChef team-run.mjs).')
        [void]$sb.AppendLine('> Sef = Claude oturumu, isciler = Codex (`codex exec`, worktree basina bir kart). Insan onayi sohbete tek satir: `baslat <runId>` (isciler baslasin), `birlestir <runId>` (ara dal senin dalina girsin).')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine("## Acik kosular ($($d.Acik.Count))")
        [void]$sb.AppendLine('')
        if ($d.Acik.Count -eq 0) { [void]$sb.AppendLine('(acik kosu yok)') }
        else {
            [void]$sb.AppendLine('| Kosu | Durum | Repo / dal | Isci (calisan/toplam) | Onay | Guncelleme |')
            [void]$sb.AppendLine('| --- | --- | --- | --- | --- | --- |')
            foreach ($k in $d.Acik) {
                $calisan = @($k.workers | Where-Object { $script:BeyinTakimCalisan -contains [string]$_.status }).Count
                $onay = @($d.OnayBekleyen | Where-Object { $_.RunId -eq [string]$k.runId } | ForEach-Object { "**$($_.Tur) bekliyor**" }) -join ', '
                if (-not $onay) { $onay = '-' }
                $repo = $(if ($k.PSObject.Properties['repoName'] -and $k.repoName) { [string]$k.repoName } else { Split-Path -Leaf ([string]$k.repo) })
                [void]$sb.AppendLine("| ``$($k.runId)`` | $($k.status) | $(Kisa $repo 24) / $(Kisa ([string]$k.integrationBranch) 40) | $calisan/$(@($k.workers).Count) | $onay | $(Zaman $k.updatedAt) |")
            }
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine('## Isciler')
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine('| Kosu | Kart | Rol | Durum | Worktree | PID | Baslangic | Bitis | Verdict |')
            [void]$sb.AppendLine('| --- | --- | --- | --- | --- | --- | --- | --- | --- |')
            foreach ($k in $d.Acik) {
                foreach ($w in @($k.workers)) {
                    if (-not $w) { continue }
                    $wt = $(if ($w.worktree) { Split-Path -Leaf ([string]$w.worktree) } else { '-' })
                    $pidTxt = $(if ($w.pid) { [string]$w.pid } else { '-' })
                    $verdict = $(if ($w.PSObject.Properties['verdict'] -and $w.verdict) { [string]$w.verdict } else { '-' })
                    [void]$sb.AppendLine("| ``$($k.runId)`` | ``$($w.taskId)`` | $($w.role) | $($w.status) | $(Kisa $wt 30) | $pidTxt | $(Zaman $w.startedAt) | $(Zaman $w.finishedAt) | $verdict |")
                }
            }
        }
        $verilmis = @(Get-BeyinOnayBekleyen -Paths $Paths)
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('## Onaylar')
        [void]$sb.AppendLine('')
        if ($d.OnayBekleyen.Count -eq 0 -and $verilmis.Count -eq 0) { [void]$sb.AppendLine('(bekleyen ya da kullanilmamis onay yok)') }
        else {
            foreach ($b in $d.OnayBekleyen) { [void]$sb.AppendLine("- BEKLIYOR: ``$($b.Tur) $($b.RunId)`` (sohbete tek satir yaz)") }
            foreach ($v in $verilmis) { [void]$sb.AppendLine("- verilmis, kullanilmamis: ``$(if ($v.Tur) { $v.Tur + ' ' } else { 'onayla ' })$($v.Id)`` ($($v.Kanal), $(Zaman $v.ApprovedAt))") }
        }
        $bitti = @($d.Kosular | Where-Object { [string]$_.status -in @('merged', 'aborted', 'failed') } | Select-Object -First 10)
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine("## Bitti (son $($bitti.Count))")
        [void]$sb.AppendLine('')
        if ($bitti.Count -eq 0) { [void]$sb.AppendLine('(henuz biten kosu yok)') }
        else {
            [void]$sb.AppendLine('| Kosu | Durum | Isci | Guncelleme |')
            [void]$sb.AppendLine('| --- | --- | --- | --- |')
            foreach ($k in $bitti) { [void]$sb.AppendLine("| ``$($k.runId)`` | $($k.status) | $(@($k.workers).Count) | $(Zaman $k.updatedAt) |") }
        }
        $yol = Join-Path (Join-Path $Paths.Vault '10-command-center') 'takim.md'
        Write-BeyinText -Path $yol -Text $sb.ToString()
        $r.Yol = $yol; $r.Acik = $d.Acik.Count; $r.Ok = (Test-Path -LiteralPath $yol)
    } catch { }
    return $r
}

# ============================================================================
# KAYNAK BEKCISI - UCUZ KATMAN  (2026-10-04, plan #8)
# ----------------------------------------------------------------------------
# NEDEN: 2026-10-03 gecesi commit 67,8/74 GB'a cikti; 11 Claude oturumunun 6'si
# saatlerdir bostaydi, 5 yetim doktor ~1 GB yiyordu ve hicbir oturum bunu
# gormuyordu. Bu fonksiyon oturum acilisinda TEK ucuz olcum yapar (bir
# Win32_OperatingSystem cagrisi + oturum dosyalarinin LastWriteTime'i) ve
# yalniz esik asildiysa tek satir uretir. 1,5 sn sert tavan: tavan asilirsa
# elde ne varsa onunla doner, uyari uretmez (acilisi yavaslatmak kabul degil).
# Hicbir sureci listelemez/oldurmez; tam liste 'beyin bekci'de (bekci.ps1).
# ============================================================================
# OKUMA YOLU SIR MASKESI (2026-10-06, AgentSpace memorySecretMask): enjeksiyona giren
# metin (gunluk blogu, devam tablosu, aktarim, kavram ozeti) ikinci kez maskelenir.
# Yazim yolu fail-closed'dir; burada fail-DROP: desen uygulanamazsa blok HIC enjekte
# edilmez (maskesiz metin sizmaz) ve engine.log'a dusulur. Sayaclar makbuz notu icin.
$script:BeyinMaskeSayac = 0
$script:BeyinMaskeDusen = 0


function Get-BeyinKaynakOzeti {
    param([hashtable]$Paths, [int]$CommitEsik = 95, [int]$BostaDk = 120, [string]$SessionKey = '', [int]$OnbellekDk = 10, [switch]$SaltOkunur)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = @{ Ok = $false; CommitYuzde = -1; CommitGB = 0.0; CommitTavanGB = 0.0; BosRamGB = -1.0; OnerilenAjan = 0; OlcumYasiDk = 0; BostaOturum = 0; AktifOturum = 0; Esik = $false; EsikNeden = ''; Satir = ''; Ms = 0 }
    try {
        # OLCUM ONBELLEGI (olculdu, soguk surecte): Get-CimInstance ~600 ms,
        # PerformanceCounter ~2,5 sn - ikisi de kanca icin pahali (hedef <150 ms).
        # Commit yavas degisen bir buyukluk; 10 dakikalik onbellek yeter.
        # Onbellek varsa ve tazeyse CIM HIC cagrilmaz (~2 ms).
        $onb = $null
        $onbF = $(if ($Paths -and $Paths.ScrState) { Join-Path $Paths.ScrState 'kaynak-son.json' } else { '' })
        if ($onbF -and (Test-Path -LiteralPath $onbF)) {
            try {
                $o = Get-Content -LiteralPath $onbF -Raw -Encoding UTF8 | ConvertFrom-Json
                $ots = [datetime]::Parse([string]$o.ts, [Globalization.CultureInfo]::InvariantCulture)
                $yasDk = ((Get-Date) - $ots).TotalMinutes
                if ($OnbellekDk -gt 0 -and $yasDk -ge 0 -and $yasDk -lt ([math]::Min(2,$OnbellekDk))) { $onb = $o; $r.OlcumYasiDk = [int]$yasDk }
            } catch { }
        }
        if ($onb) {
            $r.CommitYuzde = [int]$onb.commitYuzde; $r.CommitGB = [double]$onb.commitGB; $r.CommitTavanGB = [double]$onb.commitTavanGB; $r.Ok = $true
            if ($onb.PSObject.Properties['bosRamGB']) { $r.BosRamGB = [double]$onb.bosRamGB }
        } else {
            $os = Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 1 -ErrorAction Stop
            # TotalVirtualMemorySize = commit LIMITI (KB), FreeVirtualMemory = bos commit (KB).
            $top = [double]$os.TotalVirtualMemorySize
            $bos = [double]$os.FreeVirtualMemory
            if ($top -gt 0) {
                $r.CommitYuzde   = [int][math]::Round(100.0 * ($top - $bos) / $top)
                $r.CommitGB      = [math]::Round(($top - $bos) / 1MB, 1)
                $r.CommitTavanGB = [math]::Round($top / 1MB, 1)
                # BOS FIZIKSEL RAM (2026-10-06, AgentSpace resourceGovernor fikri): sabit
                # '<=4 isci' yerine olcumden turetilen ONERI. Ayni CIM nesnesinden, ek maliyet yok.
                try { $r.BosRamGB = [math]::Round([double]$os.FreePhysicalMemory / 1MB, 1) } catch { }
                $r.Ok = $true
                if ($onbF -and -not $SaltOkunur) {
                    try {
                        Write-BeyinText -Path $onbF -Text (@{ ts = (Get-Date).ToString('o', [Globalization.CultureInfo]::InvariantCulture); commitYuzde = $r.CommitYuzde; commitGB = $r.CommitGB; commitTavanGB = $r.CommitTavanGB; bosRamGB = $r.BosRamGB; onerilenAjan = [int][math]::Min(6, [math]::Max(2, [math]::Floor([math]::Max(0, $r.BosRamGB)))) } | ConvertTo-Json -Compress)
                    } catch { }
                }
            }
        }
        # Bosta oturum: SON 24 SAATTE acilmis ama BostaDk'dan uzun suredir dokunulmamis
        # oturum DOSYALARI. Dosya kapanmis bir oturuma da ait olabilir (SessionEnd
        # her kapanista atesmez) - bu yuzden satir "kapanmis olabilir" der. Eski
        # surum 14 gunu tariyordu ve 43 sayiyordu; gercek kapanmamislar 9'du.
        if ($sw.ElapsedMilliseconds -lt 1500 -and $Paths -and (Test-Path -LiteralPath $Paths.Sessions)) {
            $simdi = Get-Date
            $pencere = $simdi.AddHours(-24)
            foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Sessions -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
                if ($sw.ElapsedMilliseconds -ge 1500) { break }
                if ($SessionKey -and $f.BaseName -eq $SessionKey) { continue }
                if ($f.LastWriteTime -lt $pencere) { continue }
                if ($f.LastWriteTime -lt $simdi.AddMinutes(-$BostaDk)) { $r.BostaOturum++ } else { $r.AktifOturum++ }
            }
        }
        # Kapi: commit esigi ASILDIYSA ya da 5+ oturum sessizse. Tek sessiz
        # oturum siradan; bes tanesi gercek bir sizinti sinyali.
        # ONERILEN ES ZAMANLI AJAN (2026-10-19): tek formul Get-BeyinKapasiteOneri - merkez "N ajana yer var",
        # bekci ve AgentChef takim kosusu (kapasite.json) AYNI sayiyi okur. Eski formul (bos RAM GB, 2-6) commit
        # %88'de bile 4 oneriyordu; artik commit esigi asildiysa 0-1.
        $ko = Get-BeyinKapasiteOneri -CommitYuzde $r.CommitYuzde -BosRamGB $r.BosRamGB -CommitEsik 95 -CommitGB $r.CommitGB -CommitTavanGB $r.CommitTavanGB
        $r.OnerilenAjan = $ko.Onerilen; $r.OneriNeden = $ko.Neden; $r.KapasiteTavan = $ko.Tavan
    # 1.10.7: canli `beyin codex`/`beyin claude` kanal iscileri ve kosan takim iscileri ayni makinede
    # calisir; oneri onlari dusulmus NET yeni ajan sayisidir (sema degismez, ayrinti 'neden'de).
    try {
        $ci = Get-BeyinCanliIsci -Paths $Paths
        if ($ci.Toplam -gt 0) {
            $r.OnerilenAjan = [int][math]::Max(0, $r.OnerilenAjan - $ci.Toplam)
            $r.OneriNeden = "$($r.OneriNeden) · canli isci $($ci.Toplam) dusuldu (kanal $($ci.Kanal), takim $($ci.Takim))"
        }
    } catch { }
        if ($r.Ok -and $Paths -and $Paths.ScrState -and -not $SaltOkunur) { try { Write-BeyinKapasite -Paths $Paths -Kaynak $r } catch { } }
        # 2026-12-16: cagiranin esigi (BEYIN_BEKCI_COMMIT) kullanilir; once sabit 95'ti ve ayar bosa gidiyordu.
        # Hangi kosulun tetikledigi EsikNeden'de: 'commit %61, esik %85' yazip SORUN demek yaniltiyordu.
        $nd = @()
        if ($r.CommitYuzde -ge $CommitEsik) { $nd += "commit %$($r.CommitYuzde) (sinir %$CommitEsik)" }
        if ($r.BosRamGB -ge 0 -and $r.BosRamGB -lt 4) { $nd += "bos RAM $($r.BosRamGB) GB (en az 4)" }
        # Sessiz oturum sayisi tek basina uyari DEGIL (2026-12-16): SessionEnd her kapanista
        # ateslenmez, sayi kapanmis oturumlari da icerir. Bellek daralinca bilgi olarak yazilir.
        $r.EsikNeden = $nd -join ', '
        $r.Esik = ($nd.Count -gt 0)
        if ($r.Esik) {
            $saat = [math]::Round($BostaDk / 60.0, 1)
        $r.Satir = "[Hafiza] UYARI kaynak: bos RAM $($r.BosRamGB) GB (en az 4) · commit %$($r.CommitYuzde) ($($r.CommitGB)/$($r.CommitTavanGB) GB; %$CommitEsik siniri$(if ($r.OlcumYasiDk -gt 0) { ", $($r.OlcumYasiDk) dk onceki olcum" }))" +
                       $(if ($r.BostaOturum -gt 0) { ", son 24 saatte acilmis $($r.BostaOturum) oturum ${saat}+ saattir sessiz (kapanmis olabilir)" } else { '' }) +
                       $(if ($r.OnerilenAjan -gt 0) { "; onerilen es zamanli ajan: $($r.OnerilenAjan) (bos RAM $($r.BosRamGB) GB)" } else { '' }) +
                       " - liste: beyin bekci (yalniz gosterir, hicbir sureci kapatmaz)."
        }
    } catch { }
    $r.Ms = [int]$sw.ElapsedMilliseconds
    return $r
}

# ============================================================================
# KAPASITE (2026-10-19): canli es zamanli ajan onerisi tek kaynaktan.
# ----------------------------------------------------------------------------
# Get-BeyinKaynakOzeti her olcumde motor\scripts\.state\kapasite.json yazar (v1). AgentChef team-run (C3)
# bu dosyayi okur: maxWorkers = min(8, tavan, override ?? onerilen). Dosya 10 dk'dan eskiyse okuyan kendi
# tahminine duser. Sozlesme: {"v":1,"ts","onerilen","tavan","bosRamGB","commitYuzde","neden"}.
$script:BeyinKapasiteTavan = 8
function Get-BeyinCanliIsci {
    # Canli kanal iscisi: codex-kanal / claude-kanal kaydi, durumu bitmemis ve kok sureci (RootPid,
    # yoksa Pid) yasiyor. Takim iscisi: bitmemis kosudaki 'running' isci (yoksa kosu basina maxWorkers).
    param([hashtable]$Paths)
    $kanal = 0; $takim = 0
    foreach ($ad in 'codex-kanal', 'claude-kanal') {
        $d = Join-Path $Paths.ScrState $ad
        if (-not (Test-Path -LiteralPath $d)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $d -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            try {
                $o = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if ([string]$o.Status -in @('closed', 'kapali', 'failed', 'exited', 'done')) { continue }
                $pidX = $(if ($o.PSObject.Properties['RootPid'] -and $o.RootPid) { [int]$o.RootPid } elseif ($o.PSObject.Properties['Pid'] -and $o.Pid) { [int]$o.Pid } else { 0 })
                if ($pidX -gt 0 -and (Get-Process -Id $pidX -ErrorAction SilentlyContinue)) { $kanal++ }
            } catch { }
        }
    }
    $tr = Join-Path $Paths.ScrState 'team-runs'
    if (Test-Path -LiteralPath $tr) {
        foreach ($f in @(Get-ChildItem -LiteralPath $tr -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            try {
                $o = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if ([string]$o.status -notin @('running', 'started', 'integrating', 'verifying')) { continue }
                $kosan = @(@($o.workers) | Where-Object { $_ -and [string]$_.status -eq 'running' }).Count
                if ($kosan -eq 0 -and $o.maxWorkers) { $kosan = [int]$o.maxWorkers }
                $takim += $kosan
            } catch { }
        }
    }
    return @{ Kanal = $kanal; Takim = $takim; Toplam = $kanal + $takim }
}

function Get-BeyinTakimWorktreeRaporu {
    # Durdurulmus/basarisiz takim kosulari ve diskte kalan worktree koklerinin yasi. YALNIZ OKUR.
    param([hashtable]$Paths, [int]$EsikGun = 7, [datetime]$Simdi = (Get-Date))
    $iptal = 0; $basarisiz = 0; $eski = 0; $enEskiGun = 0; $mevcut = 0
    $tr = Join-Path $Paths.ScrState 'team-runs'
    foreach ($f in @(Get-ChildItem -LiteralPath $tr -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        try {
            $o = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            if ([string]$o.status -eq 'aborted') { $iptal++ } elseif ([string]$o.status -eq 'failed') { $basarisiz++ }
            $kok = [string]$o.worktreeRoot
            if ($kok -and [string]$o.status -in @('aborted', 'failed', 'merged', 'completed') -and (Test-Path -LiteralPath $kok)) {
                # Kopyalar kaldirilinca kokte yalniz gorev raporlari kalir (*.final.json); .git tasimayan kok worktree degildir.
                if (-not @(@($kok) + @(Get-ChildItem -LiteralPath $kok -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) | Where-Object { Test-Path -LiteralPath (Join-Path $_ '.git') }).Count) { continue }
                $mevcut++
                $gun = [int][math]::Floor(($Simdi - (Get-Item -LiteralPath $kok).LastWriteTime).TotalDays)
                if ($gun -gt $enEskiGun) { $enEskiGun = $gun }
                if ($gun -ge $EsikGun) { $eski++ }
            }
        } catch { }
    }
    $satir = "durdurulmus $iptal, basarisiz $basarisiz kosu; bitmis kosudan diskte kalan worktree $mevcut (>= $EsikGun gun: $eski, en eski $enEskiGun gun)"
    return @{ Iptal = $iptal; Basarisiz = $basarisiz; KalanWorktree = $mevcut; EskiWorktree = $eski; EnEskiGun = $enEskiGun; Satir = $satir }
}

function Get-BeyinDerlemeBasariDosyasi {
    # Son BASARILI derlemenin kaniti. compiled_daylogs.txt basarisiz denemede de yazilir; yalniz 1.16.5 oncesi kurulumda yedektir.
    param([hashtable]$Paths)
    $f = Join-Path $Paths.ScrState 'derleme-basari.txt'
    if (Test-Path -LiteralPath $f) { return $f }
    return (Join-Path $Paths.ScrState 'compiled_daylogs.txt')
}

function Test-BeyinDerlemeYedekGerekli {
    # 1.10.7: kanca kaynakli derleme yalniz YEDEK yoldur - son 24 saatte basarili bir derleme
    # (compiled_daylogs.txt yazimi) varsa kanca derleyici baslatmaz; gece zamanlayicisi asil yoldur.
    # BEYIN_DERLE_KANCA=her-zaman eski davranisi geri getirir.
    param([hashtable]$Paths, [datetime]$Simdi = (Get-Date))
    try { if ([string](Get-BeyinAyar 'BEYIN_DERLE_KANCA' '') -eq 'her-zaman') { return $true } } catch { }
    $cf = Get-BeyinDerlemeBasariDosyasi -Paths $Paths
    if (-not (Test-Path -LiteralPath $cf)) { return $true }
    return (($Simdi - (Get-Item -LiteralPath $cf).LastWriteTime).TotalHours -ge 24)
}

function Get-BeyinBakimUyarisi {
    # Acilis uyarisi (1.10.7): tam yedek 7 gunden, derleme 26 saatten eskiyse tek satir. YALNIZ OKUR.
    param([hashtable]$Paths, [datetime]$Simdi = (Get-Date))
    $n = New-Object System.Collections.Generic.List[string]
    try {
        $yk = Join-Path $Paths.Vault '.brain\backups'
        $son = @(Get-ChildItem -LiteralPath $yk -Directory -ErrorAction SilentlyContinue | Where-Object { ($_.Name -like 'backup-*') -or ($_.Name -like 'beyin-*' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'TAMAM.txt'))) } | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
        if ($son.Count -and ($Simdi - $son[0].LastWriteTime).TotalDays -gt 7) { $n.Add("son tam yedek $([int]($Simdi - $son[0].LastWriteTime).TotalDays) gun once (beyin yedek)") }
    } catch { }
    try {
        $cf = Get-BeyinDerlemeBasariDosyasi -Paths $Paths
        if ((Test-Path -LiteralPath $cf) -and ($Simdi - (Get-Item -LiteralPath $cf).LastWriteTime).TotalHours -gt 26) { $n.Add("derleme $([int]($Simdi - (Get-Item -LiteralPath $cf).LastWriteTime).TotalHours) saattir kosmadi (beyin zamanla / compile.ps1)") }
    } catch { }
    if ($n.Count -eq 0) { return '' }
    return '[Hafiza] UYARI bakim: ' + ($n -join '; ') + '.'
}

function Get-BeyinKapasiteOneri {
    param([int]$CommitYuzde = -1, [double]$BosRamGB = -1, [int]$CommitEsik = 95, [double]$CommitGB = -1, [double]$CommitTavanGB = -1)
    $t = $script:BeyinKapasiteTavan
    if ($BosRamGB -lt 0) { return @{ Onerilen = 0; Tavan = $t; Neden = 'kaynak ölçülemedi' } }
    $minRam = 4.0; try { $minRam = [double]::Parse(([string](Get-BeyinAyar 'BEYIN_KAPASITE_MIN_RAM_GB' '4')).Replace(',', '.'), [Globalization.CultureInfo]::InvariantCulture) } catch { }   # '3,5' 35 okunuyordu
    if ($BosRamGB -lt $minRam -or $CommitYuzde -ge $CommitEsik) { return @{ Onerilen = 0; Tavan = $t; Neden = "kapasite durduruldu: bos RAM $BosRamGB < $minRam GB veya commit %$CommitYuzde >= $CommitEsik" } }
    $n = [int][math]::Floor(([double]$BosRamGB - 2.0) / 1.5)
    if ($CommitGB -ge 0 -and $CommitTavanGB -ge 0) { $n = [math]::Min($n, [math]::Max(0, [int][math]::Floor(($CommitTavanGB - $CommitGB) / 1.5))) }
    $n = [math]::Max(0, [math]::Min($t, $n))
    return @{ Onerilen = [int]$n; Tavan = $t; Neden = ("boş RAM {0} GB · 2 GB yedek, commit headroom ve işçi başına 1,5 GB" -f ([string]$BosRamGB).Replace('.', ',')) }
}
function Get-BeyinKapasiteKayit {
    param([hashtable]$Kaynak)
    $ts = (Get-Date).AddMinutes(-[double]$Kaynak.OlcumYasiDk)
    return [ordered]@{ v = 1; ts = $ts.ToString('o', [Globalization.CultureInfo]::InvariantCulture); onerilen = [int]$Kaynak.OnerilenAjan
        tavan = [int]$(if ($Kaynak.KapasiteTavan) { $Kaynak.KapasiteTavan } else { $script:BeyinKapasiteTavan }); bosRamGB = [double]$Kaynak.BosRamGB
        commitYuzde = [int]$Kaynak.CommitYuzde; neden = [string]$Kaynak.OneriNeden }
}
function Write-BeyinKapasite {
    param([hashtable]$Paths, [hashtable]$Kaynak)
    $f = Join-Path $Paths.ScrState 'kapasite.json'
    if (-not (Test-Path -LiteralPath $Paths.ScrState)) { return }
    Write-BeyinText -Path $f -Text ((Get-BeyinKapasiteKayit $Kaynak) | ConvertTo-Json -Compress)
}

# ============================================================================
# GOM / VEKTOR GERI GETIRME  (Faz 4F, 2026-09-15)
# ----------------------------------------------------------------------------
# NEDEN: geri getirme anahtar kelime tabanliydi; "npm windows'ta patlıyor"
# sorgusu "spawnsync einval" notunu bulmuyordu. Ollama'daki bge-m3 (1024-d,
# Turkce) ile her kavram notu bir vektore gomulur (gom.ps1), sorgu da ayni
# modelle gomulup kosinus benzerligiyle karsilastirilir. HIBRIT: vektor skoru
# anahtar kelime tutusuyla birlestirilir; hic kelime tutmayan VE benzerligi
# 0.75 altinda kalan aday duser (yalniz-vektor yanlis pozitiflerine karsi).
#
# Dosyalar (motor\scripts\.state):
#   kavram-vektor.bin  float32 little-endian, BIRIM vektorler (n x dim)
#   kavram-vektor.dat  {v,model,dim,ts,items:[{slug,hash}]}
# Kanca yolunda vektor kullanilamazsa (Ollama kapali, model yuklu degil,
# zaman asimi) SESSIZCE anahtar kelime yoluna dusulur; makbuz 'yol=' notu
# hangisinin kullanildigini soyler.
# ============================================================================
$script:BeyinEmbedModel = Get-BeyinAyar 'BEYIN_EMBED_MODEL' (Get-BeyinAyarVars 'BEYIN_EMBED_MODEL')
# 127.0.0.1, 'localhost' DEGIL: .NET once ::1'i dener, Ollama yalniz IPv4'te dinler; her yeni
# surecte ilk istek ~2.2 sn gecikiyordu (olculdu: localhost 2241 ms, 127.0.0.1 354 ms).
$script:BeyinOllamaUrl  = (Get-BeyinAyar 'BEYIN_OLLAMA_URL' (Get-BeyinAyarVars 'BEYIN_OLLAMA_URL')).TrimEnd('/')
$script:BeyinVecCache   = $null

function Write-BeyinBytes {
    # Write-BeyinText'in bayt esdegeri: gecici dosyaya yaz, yerine koy.
    param([string]$Path, [byte[]]$Bytes)
    $tmp = $Path + '.tmp-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    try {
        [System.IO.File]::WriteAllBytes($tmp, $Bytes)
        if (Test-Path -LiteralPath $Path) {
            try { [System.IO.File]::Replace($tmp, $Path, $null) }
            catch { Move-Item -LiteralPath $tmp -Destination $Path -Force -ErrorAction Stop }
        } else { Move-Item -LiteralPath $tmp -Destination $Path -ErrorAction Stop }
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } }
}

function Start-BeyinOllamaGerekirse {
    # OLLAMA KALKMAZSA (2026-11-30, olculdu): sunucu yuk altinda dustu, gece geri-getirme olcumu
    # vektor 'bos=1.0' ile kod 5 verdi ve kimse fark etmedi. Kanca yolunda CAGIRMA (bekler);
    # yalniz zamanli/arka plan isleri. Donus: $true = API yanit veriyor.
    param([int]$BekleSn = 90)
    if (Invoke-BeyinOllamaJson -Yol '/api/tags' -TimeoutMs 2000) { return $true }
    $app = Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama app.exe'
    if (-not (Test-Path -LiteralPath $app)) { return $false }
    if (-not (Get-Process -Name 'ollama app' -ErrorAction SilentlyContinue)) { try { Start-Process -FilePath $app -WindowStyle Hidden } catch { return $false } }
    $bitis = (Get-Date).AddSeconds($BekleSn)
    while ((Get-Date) -lt $bitis) { Start-Sleep -Seconds 3; if (Invoke-BeyinOllamaJson -Yol '/api/tags' -TimeoutMs 2000) { return $true } }
    return $false
}

















# ============================================================================
# KAVRAM NOTU YAZIMI / GUNCELLEME  (2.3, 2026-09-17)
# ----------------------------------------------------------------------------
# NEDEN: motor 128 kavram notu uretti ve HICBIRI olusturuldugu gunden sonra
# guncellenmedi (olculdu). Derleyici mevcut bir kavrama benzer yeni bilgi
# gorunce notu zenginlestirmek yerine 'kopya kavram atlandi' deyip atiyordu:
# uc hafta onceki bir not, sonradan gelen celiskiyi ya da ek kanidi hic
# ogrenmiyordu. Bilgi bir kez derlenip GUNCEL TUTULMALI.
#
# Sozlesme: frontmatter MOTORUN, govde MODELIN. id ve created ASLA degismez
# (Obsidian baglantilari ve brain-cli semasi buna bagli); updated ve
# source_refs birlestirilir. Guncellemeden ONCE eski surum
# 90-archive\86-compiled\concepts\<slug>.<damga>.md olarak saklanir: git
# commit'leri arasinda bile geri donus noktasi kalir.
# ============================================================================

function Split-BeyinNote {
    # Bir notu frontmatter + govde olarak ayirir. Donus: @{ Ok; Fm; Body; Fields }
    # Fields: id, created, title, sourceRefs (dizi), tags (ham dize)
    param([string]$Path)
    $r = @{ Ok = $false; Fm = ''; Body = ''; Fields = @{ id = ''; created = ''; title = ''; sourceRefs = @(); tags = '' } }
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return $r }
        $ham = [System.IO.File]::ReadAllText($Path)
        $ham = $ham -replace ('^' + [char]0xFEFF), ''
        $m = [regex]::Match($ham, '(?s)\A---\r?\n(.*?)\r?\n---\r?\n?')
        if ($m.Success) {
            $r.Fm = $m.Groups[1].Value
            $r.Body = $ham.Substring($m.Length)
        } else {
            $r.Body = $ham
        }
        foreach ($alan in @('id', 'created', 'title')) {
            $mm = [regex]::Match($r.Fm, ('(?m)^' + $alan + ':\s*"?([^"\r\n]*)"?\s*$'))
            if ($mm.Success) { $r.Fields[$alan] = $mm.Groups[1].Value.Trim() }
        }
        $ms = [regex]::Match($r.Fm, '(?m)^source_refs:\s*\[(.*)\]\s*$')
        if ($ms.Success) {
            $liste = New-Object System.Collections.Generic.List[string]
            foreach ($t in [regex]::Matches($ms.Groups[1].Value, '"([^"]*)"')) { $liste.Add($t.Groups[1].Value) }
            $r.Fields['sourceRefs'] = @($liste.ToArray())
        }
        $mt = [regex]::Match($r.Fm, '(?m)^tags:\s*(.+)$')
        if ($mt.Success) { $r.Fields['tags'] = $mt.Groups[1].Value.Trim() }
        $r.Ok = $true
    } catch { }
    return $r
}

function Write-BeyinKavramNotu {
    # Kavram notu YAZAR ya da GUNCELLER. Donus:
    #   @{ Ok; Action='yeni'|'guncel'|'atlandi'; Path; Before; After; Reason }
    # -Body yalniz GOVDE (frontmatter'siz). Guncellemede eski govde arsive kopyalanir.
    param(
        [hashtable]$Paths,
        [string]$Name,                  # 'slug.md'
        [string]$Title,
        [string]$Body,
        [string[]]$SourceRefs = @(),
        [string]$Tags = '["derlenmis", "makine-uretimi"]',
        [switch]$Guncelle,              # verilmezse mevcut not EZILMEZ (eski davranis)
        [bool]$Arsivleme = $true,       # $false: 90-archive on-goruntusu ATLANIR. Bilerek KULLANILMIYOR:
                                        # geri donus agini delmenin bedeli kurtarilamayan kayiptir (bkz. asagisi).
        [double]$EnAzOran = 0.6,        # guncellemede yeni govde eskinin en az %60'i olmali
        [switch]$GuvenKoru              # govdenin ANLAMI degismiyorsa (bagla) 'confidence' da korunur; model metni eklenince sifirlanir
    )
    $r = @{ Ok = $false; Action = 'atlandi'; Path = ''; Before = [long]-1; After = [long]-1; Reason = '' }
    try {
        $dir = Join-Path $Paths.Compiled 'concepts'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $hedef = Join-Path $dir $Name
        $r.Path = $hedef
        $govde = ([string]$Body).Trim()
        if (-not $govde) { $r.Reason = 'bos govde'; return $r }
        $iso = (Get-Date).ToString('o', [Globalization.CultureInfo]::InvariantCulture)
        $varMi = Test-Path -LiteralPath $hedef
        $r.Before = Measure-BeyinDosya -Path $hedef

        if ($varMi -and -not $Guncelle) { $r.Reason = 'mevcut not korundu (overwritePolicy: never)'; return $r }

        $id = ''; $created = ''; $mevcutRefs = @(); $mevcutTags = ''
        # USTVERI KORUNUR (2026-12-26): sabit sablon status/privacy/retention/project_id degerlerini ve sablonda olmayan
        # alanlari (invalid_at, expires, superseded_by, generated_by) her gece siliyordu.
        $ust = [ordered]@{ project_id = 'project_id: "brain"'; status = 'status: "active"'; privacy = 'privacy: "local"'; confidence = 'confidence: "unverified"'; retention = 'retention: "review-90d"' }
        $ekFm = New-Object System.Collections.Generic.List[string]
        if ($varMi) {
            $eski = Split-BeyinNote -Path $hedef
            if (-not $eski.Ok) { $r.Reason = 'mevcut not okunamadi'; return $r }
            if ($eski.Fm) {
                # '---' ile baslayan elle yazilmis blok frontmatter degildir; yeniden yazim onu silerdi.
                if ([string]$eski.Fm -cnotmatch '(?m)^brain_schema:') { $r.Reason = 'frontmatter guvenilir ayrilamadi (brain_schema yok), not korundu'; return $r }
                # source_refs/tags yalniz tek satirli liste olarak okunur; blok liste ('- x') yeniden yazimda kaybolurdu.
                if ([string]$eski.Fm -cmatch '(?m)^(source_refs|tags):[ \t]*\r?$') { $r.Reason = 'cok satirli source_refs/tags desteklenmiyor, not korundu'; return $r }
                $sablon = @('brain_schema', 'id', 'type', 'title', 'created', 'updated', 'source_refs', 'tags')
                $alan = ''
                foreach ($ln in ([string]$eski.Fm -split '\r?\n')) {
                    $am = [regex]::Match($ln, '^([A-Za-z_][\w-]*):')
                    if ($am.Success) { $alan = $am.Groups[1].Value }
                    if (-not $alan -or $sablon -ccontains $alan) { continue }
                    if (-not $ust.Contains($alan)) { $ekFm.Add($ln); continue }
                    if ($am.Success -and ($alan -ne 'confidence' -or $GuvenKoru)) { $ust[$alan] = $ln.TrimEnd() }
                }
            }
            $id = [string]$eski.Fields['id']; $created = [string]$eski.Fields['created']
            $mevcutRefs = @($eski.Fields['sourceRefs']); $mevcutTags = [string]$eski.Fields['tags']
            $eskiGovde = ([string]$eski.Body).Trim()
            # KISALMA KAPISI: model ozetleyip kisaltirsa bilgi kaybolur. Eskinin
            # %60'inin altina inen bir 'guncelleme' kabul edilmez.
            if ($eskiGovde.Length -gt 0 -and $govde.Length -lt [int]($eskiGovde.Length * $EnAzOran)) {
                $r.Reason = "guncelleme REDDEDILDI: yeni govde $($govde.Length) < eski $($eskiGovde.Length) x $EnAzOran"
                return $r
            }
            # GERI DONUS NOKTASI: eski surumu arsive kopyala (git commit'leri arasinda da kurtarilabilir).
            # -Arsivleme:$false yalniz cagiranin geri donus noktasina GERCEKTEN ihtiyaci
            # olmadigi hallerdedir; varsayilan ACIKTIR ve oyle kalmalidir.
            #
            # NEDEN 'if' VE NEDEN LOGLU CATCH (2026-09-17 denetimi): bu blok once
            # `try { if (-not $Arsivleme) { throw ... } ... } catch { }` seklindeydi.
            # Iki ayri sey ayni GORUNMEZ sonuca dusuyordu: (1) bilincli atlama ve
            # (2) GERCEK arsiv hatasi - kilitli 90-archive, dolu disk, ACL reddi.
            # Ikisinde de $r.Ok yine $true doner ve hicbir cagiran, hicbir log
            # geri donus kopyasinin YAZILMADIGINI ogrenmezdi. Atlama artik akista
            # (istisna maliyeti yok), gercek hata ise log birakir.
            if ($Arsivleme) {
                try {
                    $arsiv = Join-Path $Paths.Archive '86-compiled\concepts'
                    New-Item -ItemType Directory -Force -Path $arsiv | Out-Null
                    $damga = (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture)
                    # KIMLIK CAKISMASI (2026-09-17): duz kopya canli notun id'sini tasiyordu ve
                    # brain-cli 'duplicates Brain note id' diye bildiriyordu. Arsiv kopyasi AYRI
                    # bir kayittir: yeni id, status 'superseded', ve hangi notun onceki surumu
                    # oldugu source_refs'e yazilir. Govde aynen korunur.
                    $onceki = [System.IO.File]::ReadAllText($hedef)
                    $onceki = $onceki -replace ('^' + [char]0xFEFF), ''
                    $yeniId = New-BeyinNoteId
                    $onceki = [regex]::Replace($onceki, '(?m)^id:\s*"[^"]*"\s*$', ('id: "' + $yeniId + '"'), 1)
                    $onceki = [regex]::Replace($onceki, '(?m)^status:\s*"[^"]*"\s*$', 'status: "superseded"', 1)
                    $onceki = [regex]::Replace($onceki, '(?m)^source_refs:\s*\[', ('source_refs: ["onceki-surum:' + $id + '", '), 1)
                    Write-BeyinText -Path (Join-Path $arsiv ([IO.Path]::GetFileNameWithoutExtension($Name) + '.' + $damga + '.md')) -Text $onceki
                } catch {
                    Write-BeyinLog -Vault $Paths.Vault -Message ("kavram arsivi alinamadi (" + $Name + "): " + $_.Exception.Message)
                }
            }
        }
        if (-not $id) { $id = New-BeyinNoteId }
        if (-not $created) { $created = $iso }
        if (-not $mevcutTags) { $mevcutTags = $Tags }

        # source_refs BIRLESTIR (tekrar yok, sira korunur)
        $refSet = New-Object System.Collections.Generic.List[string]
        foreach ($x in @($mevcutRefs) + @($SourceRefs)) {
            $t = [string]$x
            if ($t -and -not $refSet.Contains($t)) { $refSet.Add($t) }
        }
        if ($refSet.Count -eq 0) { $refSet.Add('engine:compile.ps1') }
        $refTxt = '[' + (($refSet.ToArray() | ForEach-Object { '"' + ($_ -replace '"', '') + '"' }) -join ', ') + ']'
        $baslik = ([string]$Title) -replace '"', ''
        if (-not $baslik) { $baslik = [IO.Path]::GetFileNameWithoutExtension($Name) }

        $fm = "---`n" +
              "brain_schema: `"codex-chef.brain-note.v1`"`n" +
              "id: `"$id`"`n" +
              "type: `"knowledge`"`n" +
              "title: `"$baslik`"`n" +
              ((@($ust.Values) -join "`n") + "`n") +
              "created: `"$created`"`n" +
              "updated: `"$iso`"`n" +
              "source_refs: $refTxt`n" +
              "tags: $mevcutTags`n" +
              $(if ($ekFm.Count) { ($ekFm.ToArray() -join "`n") + "`n" } else { '' }) +
              "---`n`n"
        Write-BeyinText -Path $hedef -Text ($fm + $govde + "`n")
        $r.After = Measure-BeyinDosya -Path $hedef
        $r.Ok = $true
        $r.Action = if ($varMi) { 'guncel' } else { 'yeni' }
    } catch { $r.Reason = $_.Exception.Message }
    return $r
}

function Get-BeyinVektorCiftleri {
    # Gomulmus kavramlar arasinda kosinus benzerligi yuksek CIFTLERI doner.
    # Yakin cift = ayni olgunun iki notu (birlestirilmeli) ya da celiski adayi.
    # Model cagrisi YOK: mevcut kavram-vektor.bin uzerinde saf PowerShell.
    # Donus: @( @{ A; B; Cos } ) - Cos'a gore azalan.
    param([hashtable]$Paths, [double]$MinCos = 0.80, [int]$EnFazla = 40)
    $sonuc = New-Object System.Collections.Generic.List[object]
    try {
        $vi = Get-BeyinVectorIndex -Paths $Paths
        if (-not $vi -or $vi.N -lt 2) { return @() }
        $all = $vi.All; $dim = $vi.Dim; $n = $vi.N
        for ($i = 0; $i -lt $n - 1; $i++) {
            $bi = $i * $dim
            for ($j = $i + 1; $j -lt $n; $j++) {
                $bj = $j * $dim
                $acc = 0.0
                for ($k = 0; $k -lt $dim; $k++) { $acc += $all[$bi + $k] * $all[$bj + $k] }
                if ($acc -ge $MinCos) {
                    $sonuc.Add([pscustomobject]@{ A = [string]$vi.Meta.items[$i].slug; B = [string]$vi.Meta.items[$j].slug; Cos = [math]::Round($acc, 3) })
                }
            }
        }
    } catch { }
    return @(@($sonuc.ToArray()) | Sort-Object Cos -Descending | Select-Object -First $EnFazla)
}

# BAYT TAVANI (denetim 2026-09-17 - B7).
# ----------------------------------------------------------------------------
# ConvertFrom-BeyinKaynak'in KARAKTER tavani vardi, BAYT tavani yoktu: 407 MB'lik
# bir .txt once TAMAMEN bellege alindi (~814 MB string, 5.2 sn), sonra 60000
# karaktere kirpildi. Yani tavan, maliyet ODENDIKTEN SONRA uygulaniyordu.
#
# DEGER GEREKCESI: korpus tavani 60000 KARAKTER; en savurgan kodlamada
# (UTF-16, karakter basina 2 bayt + coklu bayt UTF-8 dizileri) bu en fazla
# birkaç yuz KB'lik bir bas kisma denk gelir. 8 MB, mesru hicbir kaynagin bas
# kismini kesmeyecek kadar comert, en kotu durumda ayrilan bellegi ~16 MB'ta
# tutacak kadar dar. Tavani asan dosya REDDEDILMEZ - yalniz bas kismi okunur ve
# bu kullaniciya SOYLENIR (sessiz kirpma, kirpmanin kendisinden kotudur).
$script:BeyinKaynakBaytTavan = 8MB

function ConvertFrom-BeyinKaynak {
    # Dis kaynagi (makale, rapor, not) duz metne cevirir.
    # Desteklenen: .md .markdown .txt .log .html .htm .json .csv
    # Donus: @{ Ok; Text; Tur; Baslik; Reason; Uyari; Kodlama }
    param([string]$Path, [int]$MaxKarakter = 60000)
    $r = @{ Ok = $false; Text = ''; Tur = ''; Baslik = ''; Reason = ''; Uyari = ''; Kodlama = '' }
    $uyarilar = New-Object System.Collections.Generic.List[string]
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { $r.Reason = 'dosya yok'; return $r }
        # .Trim(): yolun sonundaki bosluk uzantiya YAPISIR ('hedef.md ' -> '.md ')
        # ve gecerli bir dosya "desteklenmeyen tur" diye reddedilir (B9).
        # Yalniz UZANTI metni kirpilir; YOLUN kendisi (ve surucu koku) DOKUNULMAZ.
        $uzanti = ([IO.Path]::GetExtension($Path)).Trim().ToLowerInvariant()
        $r.Tur = $uzanti.TrimStart('.')
        $desteklenen = @('.md', '.markdown', '.txt', '.log', '.html', '.htm', '.json', '.csv')
        if ($desteklenen -notcontains $uzanti) {
            $r.Reason = "desteklenmeyen tur ($uzanti); desteklenen: " + ($desteklenen -join ' ')
            return $r
        }

        # --------------------------------------------------------------------
        # OKUMA: BAYT TAVANI + KODLAMA TESPITI  (denetim 2026-09-17 - B2/B7)
        # --------------------------------------------------------------------
        # Eskiden tek satirdi: [System.IO.File]::ReadAllText($Path) - kodlama
        # argumani YOK, dogrulama YOK, bayt tavani YOK. .NET o asiri yuklemede
        # BOM yoksa KOSULSUZ UTF-8 varsayar. OLCULDU:
        #   cp1254 (Windows ANSI, tr-TR)  -> 700 U+FFFD, tum Turkce harfler yok
        #   BOM'suz UTF-16 LE             -> 360 U+FFFD + 3056 gomulu NUL,
        #                                    uzunluk IKI KATI (korpus butcesinin
        #                                    iki katini yer)
        # ve bu metin sessizce 86-compiled\sources\*.md icine - NUL baytli
        # Markdown olarak - yaziliyordu. Ok=True, tek bir uyari yok.
        $fi = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        $uzunlukBayt = [int64]$fi.Length
        $okunacak = $uzunlukBayt
        if ($uzunlukBayt -gt $script:BeyinKaynakBaytTavan) {
            $okunacak = [int64]$script:BeyinKaynakBaytTavan
            $uyarilar.Add("dosya $([math]::Round($uzunlukBayt/1MB,1)) MB; yalniz ilk $([int]($script:BeyinKaynakBaytTavan/1MB)) MB okundu")
        }
        $bayt = New-Object byte[] ([int]$okunacak)
        $fs = [System.IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            $alindi = 0
            while ($alindi -lt $okunacak) {
                $n = $fs.Read($bayt, $alindi, [int]($okunacak - $alindi))
                if ($n -le 0) { break }
                $alindi += $n
            }
            if ($alindi -lt $bayt.Length) { $bayt = $bayt[0..([math]::Max(0,$alindi-1))] }
        } finally { $fs.Dispose() }

        # 1) BOM varsa ONA GORE oku - BOM'lu her sey (UTF-8, UTF-16 LE/BE,
        #    UTF-32) denetimde zaten dogru cozuluyordu, o yol korunuyor.
        $enc = $null
        $bomBoy = 0
        $b = $bayt
        if     ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF) { $enc = New-Object System.Text.UTF8Encoding($false); $bomBoy = 3; $r.Kodlama = 'utf-8 (BOM)' }
        elseif ($b.Length -ge 4 -and $b[0] -eq 0xFF -and $b[1] -eq 0xFE -and $b[2] -eq 0x00 -and $b[3] -eq 0x00) { $enc = New-Object System.Text.UTF32Encoding($false,$false); $bomBoy = 4; $r.Kodlama = 'utf-32le (BOM)' }
        elseif ($b.Length -ge 4 -and $b[0] -eq 0x00 -and $b[1] -eq 0x00 -and $b[2] -eq 0xFE -and $b[3] -eq 0xFF) { $enc = New-Object System.Text.UTF32Encoding($true,$false); $bomBoy = 4; $r.Kodlama = 'utf-32be (BOM)' }
        elseif ($b.Length -ge 2 -and $b[0] -eq 0xFF -and $b[1] -eq 0xFE) { $enc = New-Object System.Text.UnicodeEncoding($false,$false); $bomBoy = 2; $r.Kodlama = 'utf-16le (BOM)' }
        elseif ($b.Length -ge 2 -and $b[0] -eq 0xFE -and $b[1] -eq 0xFF) { $enc = New-Object System.Text.UnicodeEncoding($true,$false); $bomBoy = 2; $r.Kodlama = 'utf-16be (BOM)' }

        if ($enc) {
            $metin = $enc.GetString($bayt, $bomBoy, $bayt.Length - $bomBoy)
        } else {
            # 2) BOM YOK: once UTF-8'i KESIN cozumle. throwOnInvalidBytes=$true
            #    olan UTF8Encoding, gecersiz bir bayt dizisinde FIRLATIR - yani
            #    "sessizce U+FFFD uret" davranisi kapatilir ve ANSI bir dosyayi
            #    UTF-8 sanmak IMKANSIZ hale gelir.
            $metin = $null
            try {
                $kesin = New-Object System.Text.UTF8Encoding($false, $true)
                # Tavanda kesilen dosyada son karakter yarim kalabilir: yarim kuyruk hata degildir (flush = $false).
                $coz = $kesin.GetDecoder(); $harf = New-Object char[] ($kesin.GetMaxCharCount($bayt.Length))
                $nHarf = $coz.GetChars($bayt, 0, $bayt.Length, $harf, 0, ($uzunlukBayt -le $okunacak))
                $metin = [string]::new($harf, 0, $nHarf)
                $r.Kodlama = 'utf-8'
            } catch {
                $metin = $null
            }
            if ($null -eq $metin) {
                # 3) BOM'SUZ UTF-16 SEZGISI (ANSI'ye dusmeden ONCE).
                #    Denetimde olculen en kotu vaka buydu: BOM'suz UTF-16 LE,
                #    ANSI sanilip 3056 GOMULU NUL ve iki kati uzunlukla
                #    86-compiled\sources icine yaziliyordu. ANSI'ye dusmek bu
                #    dosyayi "uyarili mojibake"ye cevirir; oysa ayirt etmek
                #    UCUZDUR: ASCII agirlikli UTF-16 metninde baytlarin ~yarisi
                #    0x00'dir ve hepsi AYNI eslik konumundadir. Duz ANSI/UTF-8
                #    metinde 0x00 orani ~0'dir, yani yanlis pozitif yuzeyi yok.
                #    Yalniz bas 4096 bayta bakilir (sabit maliyet).
                $bak = [math]::Min(4096, $bayt.Length)
                $tek = 0; $cift = 0
                for ($i = 0; $i -lt $bak; $i++) {
                    if ($bayt[$i] -eq 0) { if (($i % 2) -eq 0) { $cift++ } else { $tek++ } }
                }
                $nulOran = ($tek + $cift) / [double][math]::Max(1, $bak)
                if ($nulOran -gt 0.25 -and $tek -gt ($cift * 4)) {
                    $metin = (New-Object System.Text.UnicodeEncoding($false, $false)).GetString($bayt)
                    $r.Kodlama = 'utf-16le (BOM yok, sezildi)'
                    $uyarilar.Add('dosyada BOM yok; bayt dagilimindan UTF-16 LE sezildi')
                } elseif ($nulOran -gt 0.25 -and $cift -gt ($tek * 4)) {
                    $metin = (New-Object System.Text.UnicodeEncoding($true, $false)).GetString($bayt)
                    $r.Kodlama = 'utf-16be (BOM yok, sezildi)'
                    $uyarilar.Add('dosyada BOM yok; bayt dagilimindan UTF-16 BE sezildi')
                }
            }
            if ($null -eq $metin) {
                # 4) UTF-8 de degil, UTF-16 de degil -> sistem ANSI kod sayfasina
                #    dus ve UYAR. Bu bir TAHMINDIR: kod sayfasi yanlissa metin
                #    bozuk gelir (ornek: cp1254 ile yazilmis bir dosya cp1252
                #    makinede Turkce harfleri kaybeder) ve kullanici BUNU BILMELI.
                # KULTURUN ANSI KOD SAYFASI, [Encoding]::Default DEGIL.
                # Olculdu (2026-09-17): bu makinede CurrentCulture = tr-TR,
                # TextInfo.ANSICodePage = 1254; ama [Encoding]::Default = 1252
                # cunku kurulu arayuz kulturu en-US. Turkce bir kullanicinin
                # "ANSI" kaydettigi dosya cp1254'tur; cp1252 ile cozulunce tum
                # Turkce harfler kaybolur. Kullanicinin kulturu dogru tahmindir.
                $ansi = $null
                try {
                    $kp = [Globalization.CultureInfo]::CurrentCulture.TextInfo.ANSICodePage
                    if ($kp -gt 0) { $ansi = [System.Text.Encoding]::GetEncoding($kp) }
                } catch { }
                if ($null -eq $ansi) { $ansi = [System.Text.Encoding]::Default }
                $metin = $ansi.GetString($bayt)
                $r.Kodlama = "ansi (cp$($ansi.CodePage))"
                $uyarilar.Add("dosyada BOM yok ve gecerli UTF-8 degil; sistem kod sayfasi cp$($ansi.CodePage) varsayildi - Turkce harfler yanlis cozulmus olabilir")
            }
        }
        $metin = $metin -replace ('^' + [char]0xFEFF), ''

        # --------------------------------------------------------------------
        # BOZULMA OLCUMU + NUL TEMIZLIGI
        # --------------------------------------------------------------------
        # GOMULU NUL: hicbir durumda ise yaramaz. Markdown'a yazildiginda dosyayi
        # bircok arac icin ikili (binary) yapar; git, editorler ve Obsidian farkli
        # davranir. KOSULSUZ temizlenir.
        # U+FFFD: cozucu bir baytı cozemedigini boyle soyler. Mesru bir metinde
        # nadiren tek tuk bulunur (kopyalanmis bozuk bir alinti).
        # ESIK GEREKCESI: toplam (FFFD + NUL) orani %0.5'i asiyor VE ham sayi
        # 3'ten cok ise bu artik "bir alintida bozuk karakter" degil, YANLIS
        # COZUMLENMIS BIR DOSYADIR - olculen vakalarda oran cp1254 icin ~%35,
        # BOM'suz UTF-16 icin ~%50 idi; mesru Turkce/Ingilizce metinde %0.
        # SAYIM YONTEMI: karakter dizisini boru hattindan gecirmek (ToCharArray |
        # Where-Object) 8 MB'lik bir metinde dakikalara mal olur. String.Replace
        # tek gecistir; uzunluk FARKI dogrudan sayiyi verir.
        $nulSayi = 0
        if ($metin.IndexOf([char]0) -ge 0) {
            $temizNul = $metin.Replace([string][char]0, '')
            $nulSayi = $metin.Length - $temizNul.Length
            $metin = $temizNul
        }
        $fffdSayi = 0
        if ($metin.IndexOf([char]0xFFFD) -ge 0) {
            $fffdSayi = $metin.Length - ($metin.Replace([string][char]0xFFFD, '')).Length
        }
        $bozukToplam = $nulSayi + $fffdSayi
        if ($bozukToplam -gt 3 -and $metin.Length -gt 0 -and (($bozukToplam / [double]($metin.Length + $nulSayi)) -gt 0.005)) {
            $uyarilar.Add("metin BOZUK gorunuyor: $fffdSayi cozulemeyen karakter, $nulSayi gomulu NUL (temizlendi) - kodlama: $($r.Kodlama)")
        } elseif ($nulSayi -gt 0) {
            $uyarilar.Add("$nulSayi gomulu NUL karakteri temizlendi")
        }
        if ($uzanti -eq '.html' -or $uzanti -eq '.htm') {
            # Kaba ama yeterli: script/style at, etiketleri soy, varliklari coz.
            $metin = [regex]::Replace($metin, '(?is)<(script|style)[^>]*>.*?</\1>', ' ')
            $mb = [regex]::Match($metin, '(?is)<title[^>]*>(.*?)</title>')
            if ($mb.Success) { $r.Baslik = ($mb.Groups[1].Value).Trim() }
            $metin = [regex]::Replace($metin, '(?is)<br\s*/?>|</p>|</div>|</li>|</h[1-6]>', "`n")
            $metin = [regex]::Replace($metin, '(?s)<[^>]+>', ' ')
            foreach ($e in @(@('&nbsp;', ' '), @('&amp;', '&'), @('&lt;', '<'), @('&gt;', '>'), @('&quot;', '"'), @('&#39;', "'"))) {
                $metin = $metin.Replace($e[0], $e[1])
            }
            $metin = [regex]::Replace($metin, '[ \t]{2,}', ' ')
            $metin = [regex]::Replace($metin, '(\r?\n){3,}', "`n`n")
        }
        # Baslik: frontmatter title > ilk '# ' basligi > dosya adi
        if (-not $r.Baslik) {
            $mfm = [regex]::Match($metin, '(?s)\A---\r?\n(.*?)\r?\n---')
            if ($mfm.Success) {
                $mt = [regex]::Match($mfm.Groups[1].Value, '(?m)^title:\s*"?([^"\r\n]+)"?\s*$')
                if ($mt.Success) { $r.Baslik = $mt.Groups[1].Value.Trim() }
            }
        }
        if (-not $r.Baslik) {
            $mh = [regex]::Match($metin, '(?m)^#\s+(.+)$')
            if ($mh.Success) { $r.Baslik = $mh.Groups[1].Value.Trim() }
        }
        if (-not $r.Baslik) { $r.Baslik = [IO.Path]::GetFileNameWithoutExtension($Path) }
        $metin = $metin.Trim()
        if (-not $metin) { $r.Reason = 'dosya bos'; return $r }
        if ($metin.Length -gt $MaxKarakter) {
            $metin = $metin.Substring(0, $MaxKarakter) + "`n`n[... kaynak $MaxKarakter karakterde kirpildi ...]"
            $uyarilar.Add("metin $MaxKarakter karakterde kirpildi")
        }
        $r.Text = $metin
        $r.Ok = $true
    } catch { $r.Reason = $_.Exception.Message }
    # UYARILAR SESSIZ KALMAZ: cagiran (al.ps1) bunlari hem kullaniciya basar hem
    # makbuza yazar. Kodlama tahmini ve kirpma, kullanicinin BILMESI gereken
    # seylerdir - sessiz gecen bir kodlama tahmini mojibake'yi kalici yapar.
    $r.Uyari = (@($uyarilar.ToArray()) -join '; ')
    return $r
}

function ConvertTo-BeyinKavramAdi {
    # Modelin verdigi kavram dosyasi adini gecerli ada cevirir. Ad kurali yalniz
    # ASCII kabul eder; model Turkce yazarken ada 'ş' koyunca not butunuyle
    # atiliyordu (2026-12-15, 'hata-tarama-...-baştan-...'). Harf sadelestirilir,
    # bosluk '-' olur. Baska hicbir karaktere dokunulmaz: yol ayraci, ':' ve
    # benzeri, cagiranin ad kuralina takilmaya devam eder.
    param([string]$Name)
    $t = ([string]$Name).Trim()
    if (-not $t) { return '' }
    foreach ($c in @(@('ç','c'), @('Ç','C'), @('ğ','g'), @('Ğ','G'), @('ı','i'), @('İ','I'),
                     @('ö','o'), @('Ö','O'), @('ş','s'), @('Ş','S'), @('ü','u'), @('Ü','U'))) {
        $t = $t.Replace($c[0], $c[1])
    }
    $t = [regex]::Replace($t.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '')
    return [regex]::Replace($t, '\s+', '-')
}

function ConvertTo-BeyinSlug {
    # Baslikdan dosya adi uretir: kucuk harf, Turkce harfler sadelestirilir,
    # yalniz [a-z0-9-], en fazla 60 karakter. tr-TR'de ToLower() 'I'yi bozdugu
    # icin ToLowerInvariant kullanilir (motorun her yerinde ayni kural).
    param([string]$Text, [int]$MaxUzunluk = 60)
    $t = [string]$Text
    if (-not $t) { return 'kaynak' }
    foreach ($c in @(@('ç','c'), @('Ç','c'), @('ğ','g'), @('Ğ','g'), @('ı','i'), @('İ','i'),
                     @('ö','o'), @('Ö','o'), @('ş','s'), @('Ş','s'), @('ü','u'), @('Ü','u'))) {
        $t = $t.Replace($c[0], $c[1])
    }
    $t = $t.ToLowerInvariant()
    $t = [regex]::Replace($t, '[^a-z0-9]+', '-')
    $t = $t.Trim('-')
    if ($t.Length -gt $MaxUzunluk) {
        $t = $t.Substring(0, $MaxUzunluk)
        $son = $t.LastIndexOf('-')
        if ($son -gt 20) { $t = $t.Substring(0, $son) }
    }
    if (-not $t) { $t = 'kaynak' }

    # ------------------------------------------------------------------------
    # WINDOWS AYRILMIS AYGIT ADLARI (denetim 2026-09-17 - B3)
    # ------------------------------------------------------------------------
    # 'NUL' basligi 'nul' slug'ina, o da 'nul.md' dosya adina donuyordu. Windows
    # bu adi UZANTIDAN BAGIMSIZ olarak aygit sayar. OLCULDU:
    #   Write-BeyinText o yola YAZIYOR (dosya diskte, Get-ChildItem goruyor)
    #   ama Test-Path -LiteralPath  -> False
    #      Get-FileHash / Resolve-Path -> PathNotFound firlatiyor
    # Sonuc: al.ps1'deki "sayfa zaten var mi" kapisi HER ZAMAN False doner; ayni
    # kaynak ikinci kez alindiginda kod 'yeni sayfa' dalina duser ve BIRIKMIS
    # degerlendirmeyi sessizce yok eder - tam da o kapinin onlemek icin var
    # oldugu hata. Ayrica vault genelinde dosya gezen her arac (doktor, yayinla,
    # git) bu dosyalarda hata verir.
    # Cozum: govdeye bir ayirici eklenir; 'nul' -> 'nul-kaynak'. Ad ayrilmis
    # olmaktan cikar, okunurlugu ve izlenebilirligi korur.
    $ayrilmis = @('con','prn','aux','nul',
                  'com1','com2','com3','com4','com5','com6','com7','com8','com9',
                  'lpt1','lpt2','lpt3','lpt4','lpt5','lpt6','lpt7','lpt8','lpt9')
    # $t zaten ToLowerInvariant'tan gecti; ayrica uzantili yazim da denetlenir
    # ('nul.md' cagrisi slug'lamada 'nul-md' olur ama dogrudan cagiranlar icin
    # noktali govde de bakilir).
    $govde = $t
    $nokta = $govde.IndexOf('.')
    if ($nokta -gt 0) { $govde = $govde.Substring(0, $nokta) }
    if ($ayrilmis -contains $govde) { $t = $t + '-kaynak' }

    return $t
}





function Get-BeyinNodeReplReport {
    param([object[]]$Processes, [int]$Limit = 4)
    if (-not $PSBoundParameters.ContainsKey('Processes')) {
        $Processes = @(Get-CimInstance Win32_Process -Property Name,ProcessId,ParentProcessId,CreationDate -OperationTimeoutSec 5 -ErrorAction Stop)
    }
    $byId = @{}; foreach ($pr in $Processes) { $byId[[int]$pr.ProcessId] = $pr }
    $rows = @($Processes | Where-Object { $_.Name -eq 'node_repl.exe' } | ForEach-Object {
        $parent = $byId[[int]$_.ParentProcessId]
        $orphan = -not $parent
        if ($parent -and $parent.CreationDate -and $_.CreationDate) { $orphan = ([datetime]$parent.CreationDate -gt [datetime]$_.CreationDate) }
        [pscustomobject]@{ Pid=[int]$_.ProcessId; Parent=[int]$_.ParentProcessId; Orphan=$orphan }
    })
    return @{ Count=$rows.Count; OrphanCount=@($rows | Where-Object { $_.Orphan }).Count; Excess=($rows.Count -gt $Limit); Limit=$Limit; Processes=$rows }
}

function Add-BeyinSessionHistory {
    param([hashtable]$Paths, [string]$Session, [string]$Project, [string]$Task = '',
          [ValidateSet('open','resume','complete','failed','close')][string]$Event, [string]$Agent = '', [string]$EventId = '')
    $root = Join-Path $Paths.ScrState 'session-history'
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    # Project is local runtime identity, like Sessions.cwd; it is never sent to a model.
    # Personal-path redaction would break filtering and continuation chains.
    $safe = Protect-BeyinSecrets -Text ($Session + "`n" + $Task) -Vault $Paths.Vault
    if ($safe.Failed -gt 0 -or $safe.Redactions -gt 0) { throw 'history metadata redaction failed' }
    $entry = [ordered]@{ zaman=(Get-BeyinIsoNow); isciId=$Task; motor=$Agent; oturumId=$Session; proje=$Project; isAnahtari=$Task; olay=$Event; eventId=$EventId }
    Invoke-BeyinWithLock -LockPath (Join-Path $root 'history.lock') -Action {
        if ($EventId -and (Test-Path -LiteralPath (Join-Path $root 'events.jsonl'))) {
            foreach ($line in [IO.File]::ReadAllLines((Join-Path $root 'events.jsonl'))) {
                try { if (($line | ConvertFrom-Json).eventId -eq $EventId) { return } } catch { }
            }
        }
        Add-BeyinText -Path (Join-Path $root 'events.jsonl') -Text (($entry | ConvertTo-Json -Compress) + "`n")
    }
}

function Get-BeyinChannelSnapshot {
    param([hashtable]$Paths)
    $snapshot = @{}
    foreach ($engine in @('codex','claude')) {
        $root = Join-Path $Paths.ScrState ($engine + '-kanal')
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter 'CK-*.json' -File)) {
            try {
                $r = [IO.File]::ReadAllText($file.FullName) | ConvertFrom-Json
                if ($r.Owner -ne 'beyin-codex-kanal-v1' -or $r.Id -cnotmatch '\ACK-[a-f0-9]{32}\z' -or $r.Id -ne $file.BaseName) { continue }
                $snapshot[[string]$r.Id] = $r
            } catch { }
        }
    }
    return $snapshot
}

function Sync-BeyinChannelHistory {
    # Dispatcher integration: never load channel code or write its records.
    param([hashtable]$Paths, [hashtable]$Before, [string]$Engine, [string]$Action, [string]$TargetId = '', [string]$Project = '')
    $after = Get-BeyinChannelSnapshot -Paths $Paths
    foreach ($id in $after.Keys) {
        $r = $after[$id]
        if ($TargetId -and $r.Id -ne $TargetId) { continue }
        if ($Project -and $r.Project -ne $Project) { continue }
        if ($r.Engine -ne $Engine -or -not $r.SessionId -or -not $r.Project) { continue }
        Sync-BeyinChannelRecordEvidence -Paths $Paths -Record $r
    }
}

function Sync-BeyinChannelRecordEvidence {
    # Called by all producers AND the dispatcher. A durable cursor and stable
    # event/report identities make replay and overlapping callers idempotent.
    param([hashtable]$Paths, $Record)
    $r=$Record
    if ($r.Owner -ne 'beyin-codex-kanal-v1' -or $r.Id -cnotmatch '\ACK-[a-f0-9]{32}\z' -or
        $r.Engine -notin @('codex','claude') -or -not $r.SessionId -or -not $r.Project) { return }
    $root=Join-Path $Paths.ScrState 'session-history/channel'
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    $cursor=Join-Path $root ($r.Id+'.json')
    Invoke-BeyinWithLock -LockPath (Join-Path $root ($r.Id+'.lock')) -Action {
        $old=$null
        if (Test-Path -LiteralPath $cursor) { $old=[IO.File]::ReadAllText($cursor) | ConvertFrom-Json }
        $task=$(if ($r.TaskKey) { [string]$r.TaskKey } else { [string]$r.Id })
        $base=([string]$r.Id)+'|'+([string]$r.SessionId)+'|'+([string]$r.Turn)
        $events=@()
        if (-not $old -or $old.SessionId -ne $r.SessionId) { $events+='open' }
        elseif ([long]$old.Turn -ne [long]$r.Turn) { $events+='resume' }
        if ($r.Status -eq 'completed') { $events+='complete' }
        elseif ($r.Status -eq 'closed') { $events+='close' }
        elseif ($r.Status -in @('failed','interrupted','stalled','invalid-handoff')) { $events+='failed' }
        foreach ($event in $events) {
            Add-BeyinSessionHistory -Paths $Paths -Session ([string]$r.SessionId) -Project ([string]$r.Project) -Task $task -Event $event -Agent ([string]$r.Engine) -EventId ($base+'|'+$event)
        }
        if ($r.Status -eq 'completed' -and $r.HandoffValid -and $r.Answer) {
            $sha=[Security.Cryptography.SHA256]::Create()
            try { $reportKey=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($base)))).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
            $null=Write-BeyinProjectReport -Project ([string]$r.Project) -Task ([string]$r.Id) -Text ([string]$r.Answer) -ReportKey $reportKey
        }
        Write-BeyinText -Path $cursor -Text (@{SessionId=$r.SessionId;Turn=$r.Turn;Status=$r.Status} | ConvertTo-Json -Compress)
    }
}

function Get-BeyinSessionHistory {
    param([hashtable]$Paths, [string]$Project = '', [string]$Task = '')
    $files = New-Object System.Collections.Generic.List[string]
    $own = Join-Path $Paths.ScrState 'session-history'
    if (Test-Path -LiteralPath $own) {
        foreach ($f in @(Get-ChildItem -LiteralPath $own -Filter '*.jsonl' -File -Recurse)) { $files.Add($f.FullName) }
    }
    foreach ($engine in @('codex','claude')) {
        $root = Join-Path $Paths.ScrState ($engine + '-kanal')
        if (-not (Test-Path -LiteralPath $root)) { continue }
        # Read the channel's own journal, including its archive; never manufacture history.
        foreach ($f in @(Get-ChildItem -LiteralPath $root -Filter '*gunluk*.jsonl' -File -Recurse)) { $files.Add($f.FullName) }
    }
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($file in $files) {
        foreach ($line in [IO.File]::ReadLines($file)) {
            try {
                $r = $line | ConvertFrom-Json
                if ($Project -and $r.proje -ne $Project) { continue }
                if ($Task -and $r.isAnahtari -ne $Task) { continue }
                $rows.Add($r)
            } catch { }
        }
    }
    return @($rows | Sort-Object zaman)
}

function Resolve-BeyinContainedFile {
    param([string]$Root, [string]$Path)
    if (-not (Test-Path -LiteralPath $Root -PathType Container)) { throw 'evidence root missing' }
    $fullRoot = [IO.Path]::GetFullPath($Root).TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
    $fullPath = [IO.Path]::GetFullPath($Path)
    if (-not $fullPath.StartsWith($fullRoot, [StringComparison]::OrdinalIgnoreCase)) { throw 'evidence outside root' }
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) { throw 'evidence file missing' }
    $scan = Get-Item -LiteralPath $fullPath -Force
    while ($scan) {
        if ($scan.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'evidence crosses a reparse point' }
        if ($scan -is [IO.FileInfo]) { $scan = $scan.Directory } else { $scan = $scan.Parent }
    }
    return $fullPath
}

function Get-BeyinReportRoot {
    param([string]$Project)
    if (-not (Test-Path -LiteralPath $Project -PathType Container)) { throw 'project root missing' }
    $full = [IO.Path]::GetFullPath($Project).TrimEnd('\','/')
    # Refuse junctions/symlinks in both the project ancestry and the managed root.
    $scan = Get-Item -LiteralPath $full -Force
    while ($scan) {
        if ($scan.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'report root crosses a reparse point' }
        $scan = $scan.Parent
    }
    $root = Join-Path $full '.beyin\raporlar'
    foreach ($path in @((Join-Path $full '.beyin'), $root)) {
        if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'report root is a reparse point' }
    }
    return $root
}

function Get-BeyinProjectReports {
    param([string]$Project)
    $root = Get-BeyinReportRoot -Project $Project
    if (-not (Test-Path -LiteralPath $root)) { return @() }
    foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter '*.md' -File | Where-Object { $_.Name -ne 'index.md' } | Sort-Object Name)) {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        $head = [string](Read-BeyinFileHead -Path $file.FullName -Lines 24)
        $match = [regex]::Match($head, '(?im)^Outcome\s*:\s*(.+)$')
        if (-not $match.Success) { $match = [regex]::Match($head, '(?im)^#{1,6}[ \t]+Outcome[ \t]*\r?\n[ \t]*([^\r\n]+)') }
        [pscustomobject]@{ Path=$file.FullName; Name=$file.Name; Outcome=$match.Groups[1].Value.Trim() }
    }
}

function Write-BeyinProjectReport {
    param([string]$Project, [string]$Task, [string]$Text, [string]$ReportKey = '')
    if ($Task -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,63}\z') { throw 'invalid report task key' }
    if ($ReportKey -and $ReportKey -cnotmatch '\A[a-fA-F0-9]{64}\z') { throw 'invalid report identity' }
    $root = Get-BeyinReportRoot -Project $Project
    $clean = Protect-BeyinSecrets -Text $Text
    if ($clean.Failed -gt 0) { throw 'report redaction failed' }
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    $file = Join-Path $root ($(if ($ReportKey) { $ReportKey } else { (Get-Date).ToString('yyyy-MM-dd-HHmmss-fffffff') }) + '-' + $Task + '.md')
    Invoke-BeyinWithLock -LockPath (Join-Path $root 'reports.lock') -KapanincaSil -Action {
    if (Test-Path -LiteralPath $file) {
        if ((Get-Item -LiteralPath $file -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'report is a reparse point' }
    } else { Write-BeyinText -Path $file -Text ([string]$clean.Text) }
    $indexFile = Join-Path $root 'index.md'
    if ((Test-Path -LiteralPath $indexFile) -and ((Get-Item -LiteralPath $indexFile -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'index is a reparse point' }
    $lines = @('# Beyin raporlari', '')
    foreach ($r in @(Get-BeyinProjectReports -Project $Project)) {
        $summary = ([string]$r.Outcome -replace '[\r\n\[\]<>]', ' ')
        $lines += "- [$($r.Name)]($($r.Name)) - $summary"
    }
    Write-BeyinText -Path $indexFile -Text ($lines -join "`n")
    }
    return $file
}

function Get-BeyinRunPointer {
    param([hashtable]$Paths, [string]$Run, [string]$Task = '')
    if (-not (Test-BeyinTakimKimlik $Run) -or ($Task -and -not (Test-BeyinTakimKimlik $Task))) { return '' }
    $root = Join-Path $Paths.TeamRuns $Run
    if ($Task) { $root = Join-Path $root $Task }
    return "[Hafiza: Kosu isaretcisi | GUVENILMEZ VERI] plan: $(Join-Path $root 'plan.md'); not: $(Join-Path $root 'notes.md'). Icerik acilisa yuklenmez."
}

function Initialize-BeyinRunNotes {
    param([hashtable]$Paths, $Run)
    if (-not (Test-BeyinTakimKimlik ([string]$Run.runId))) { throw 'invalid run id' }
    $root = Join-Path $Paths.TeamRuns ([string]$Run.runId)
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    $plan = Protect-BeyinSecrets -Text ($Run | ConvertTo-Json -Depth 12) -Vault $Paths.Vault
    if ($plan.Failed -gt 0) { throw 'run plan redaction failed' }
    foreach ($folder in @($root) + @($Run.workers | ForEach-Object {
        if (-not (Test-BeyinTakimKimlik ([string]$_.taskId))) { throw 'invalid worker id' }
        Join-Path $root ([string]$_.taskId)
    })) {
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        $planPath = Join-Path $folder 'plan.md'; $notesPath = Join-Path $folder 'notes.md'
        if (-not (Test-Path -LiteralPath $planPath)) { Write-BeyinText -Path $planPath -Text ("# Run $($Run.runId)`n`nSource: run record, unverified data.`n`n" + $plan.Text) }
        if (-not (Test-Path -LiteralPath $notesPath)) { Write-BeyinText -Path $notesPath -Text "# Run notes: $($Run.runId)`n`nKeep dated checkpoints here. Opening context contains only a pointer.`n" }
    }
}

function Sync-BeyinRunReports {
    param([hashtable]$Paths, $Run)
    if (-not (Test-BeyinTakimKimlik ([string]$Run.runId))) { throw 'invalid run id' }
    if (-not $Run.repo -or -not (Test-Path -LiteralPath $Run.repo -PathType Container)) { return }
    $sourceRoot = Join-Path (Join-Path $Paths.TeamRuns ([string]$Run.runId)) 'reports'
    if (-not (Test-Path -LiteralPath $sourceRoot)) { return }
    foreach ($worker in @($Run.workers)) {
        $report = [string]$worker.reportId
        if (-not $report) { continue }
        if ($report -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9._-]{0,160}\.md\z') { throw 'invalid report path' }
        $source = Join-Path $sourceRoot $report
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { continue }
        $source = Resolve-BeyinContainedFile -Root $Paths.TeamRuns -Path $source
        $receipt = Join-Path $sourceRoot ($report + '.project-path')
        # Makbuz: satir1 = hedef yol, satir2 = kaynak SHA256. Isci raporu sonradan guncellenirse (ikinci tur) yeniden
        # aktarilir; tek satirlik eski makbuz (hash'siz) eski davranisla atlanir, cift kayit olmasin.
        $reportText = [IO.File]::ReadAllText($source)
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $reportHash = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($reportText)) | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() }
        if (Test-Path -LiteralPath $receipt) {
            $receiptLines = @([IO.File]::ReadAllLines($receipt) | Where-Object { $_ })
            if ($receiptLines.Count -lt 2 -or $receiptLines[1] -ceq $reportHash) { continue }
        }
        $target = Write-BeyinProjectReport -Project ([string]$Run.repo) -Task ([string]$worker.taskId) -Text $reportText
        Write-BeyinText -Path $receipt -Text ($target + "`n" + $reportHash)
    }
}

# DUZELTME YAKALAYICI (2026-12-13, avenoxbeyin RUNTIME correction cues + Claude memory
# 'feedback' tipi): kullanicinin ajani duzelttigi cumleler oturum sonunda yakalanir ve
# .state\kural-adaylari.jsonl'e yazilir. rules.md'ye ASLA otomatik yazilmaz: acilis yalniz
# adayi gosterir, ajan onizleme hazirlar, kullanici onaylarsa yazar (CLAUDE.md protokolu).
$script:BeyinDuzeltmeRx = [regex]::new(
    '(?:\bhay[ıi]r[, ]+(?:\S+\s+){0,2}(?:de[ğg]il|yanl[ıi][şs])|\bbundan sonra\b|\bbir daha\b|\bbunu (?:b[öo]yle )?yapma\b|\b(?:b[öo]yle|[şs][öo]yle) yapma\b|\b(?:[şs][öo]yle|b[öo]yle) istiyorum\b|\bhep (?:[şs][öo]yle|b[öo]yle) yap\b|\basla\b.{0,60}\b(?:yapma|kullanma|ekleme|silme|yazma)\b|\bher zaman\b.{0,60}\b(?:yap|kullan|ekle|sor)\b|\bne dedim\b|\byanl[ıi][şs] anlad[ıi]n\b|\bdon.?t ever\b|\bfrom now on\b|\bstop doing\b)',
    [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant')

function Find-BeyinDuzeltme {
    param([string]$Text, [int]$EnFazla = 5)
    $L = New-Object System.Collections.Generic.List[string]
    if (-not $Text) { return ,$L }
    foreach ($cumle in [regex]::Split($Text, '(?<=[.!?])\s+|\r?\n+')) {
        $c = ($cumle -replace '\s+', ' ').Trim()
        if ($c.Length -lt 12 -or $c.Length -gt 400) { continue }
        if (-not $script:BeyinDuzeltmeRx.IsMatch($c)) { continue }
        if ($L -notcontains $c) { $L.Add($c) }
        if ($L.Count -ge $EnFazla) { break }
    }
    return ,$L
}

function Add-BeyinKuralAdaylari {
    param([hashtable]$Paths, [string]$UserText, [string]$Oturum = '', [string]$Proje = '', [string]$Agent = '', [string]$Vault = '')
    try {
        $bul = Find-BeyinDuzeltme -Text $UserText
        if ($bul.Count -eq 0) { return 0 }
        $f = Join-Path $Paths.ScrState 'kural-adaylari.jsonl'
        $sat = New-Object System.Collections.Generic.List[string]
        foreach ($c in $bul) {
            $m = Protect-BeyinSecrets -Text $c -Vault $Vault
            if ($m.Failed) { continue }
            $o = [ordered]@{ v = 1; ts = (Get-Date).ToString('o'); oturum = $Oturum; proje = $Proje; ajan = $Agent; alinti = [string]$m.Text }
            $sat.Add(($o | ConvertTo-Json -Compress))
        }
        if ($sat.Count -gt 0) { [IO.File]::AppendAllText($f, (($sat -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false)) }
        return $sat.Count
    } catch { return 0 }
}

function Get-BeyinKuralAdaylari {
    param([hashtable]$Paths, [int]$Gun = 3, [int]$EnFazla = 3)
    $L = New-Object System.Collections.Generic.List[object]
    try {
        $f = Join-Path $Paths.ScrState 'kural-adaylari.jsonl'
        if (-not (Test-Path -LiteralPath $f)) { return ,$L }
        $sinir = (Get-Date).AddDays(-$Gun)
        $hepsi = @([IO.File]::ReadAllLines($f) | Where-Object { $_ } | ForEach-Object { try { $_ | ConvertFrom-Json } catch { } })
        foreach ($o in @($hepsi | Sort-Object { [string]$_.ts } -Descending)) {
            $t = [datetime]::MinValue
            if (-not [datetime]::TryParse([string]$o.ts, [ref]$t) -or $t -lt $sinir) { continue }
            $L.Add($o); if ($L.Count -ge $EnFazla) { break }
        }
    } catch { }
    return ,$L
}

# KAYNAK GUVENI (2026-12-13, MINJA bellek zehirlenmesi + Codex memories 'web/MCP oturumlari
# atlanir'): oturumda web ya da MCP araci kullanildiysa ozet dis kaynakli metin tasiyabilir.
# Blok silinmez; gunluk log meta satirina 'guven: dusuk' yazilir, derleyici/okuyucu bunu gorur.
function Get-BeyinOturumGuveni {
    param([string]$TranscriptPath, [long]$MaxBayt = 67108864)
    $r = @{ Guven = 'normal'; Araclar = @() }
    try {
        if (-not $TranscriptPath -or -not (Test-Path -LiteralPath $TranscriptPath)) { return $r }
        if ((Get-Item -LiteralPath $TranscriptPath).Length -gt $MaxBayt) { $r.Guven = $(if ($env:BEYIN_GUVENSIZ_OTURUM -eq '1') { 'dusuk' } else { 'bilinmiyor' }); return $r }
        $bul = @{}
        $rx = [regex]::new('"type"\s*:\s*"(?:tool_use|function_call|custom_tool_call)"[^{}]{0,200}?"name"\s*:\s*"(WebFetch|WebSearch|web_search|web_fetch|mcp__[A-Za-z0-9_-]+)"', 'CultureInvariant')
        # Codex araclari 'exec' betiginden cagirir: custom_tool_call name=exec, icinde tools.web__run(...) / tools.mcp__sunucu__arac(...).
        $rxExec = [regex]::new('\btools\.(web__[A-Za-z0-9_]+|mcp__[A-Za-z0-9_-]+)\s*\(', 'CultureInvariant')
        $ok = New-Object IO.StreamReader($TranscriptPath, [Text.Encoding]::UTF8)
        try {
            while (-not $ok.EndOfStream) {
                $ln = $ok.ReadLine()
                if (-not $ln -or ($ln.IndexOf('Web', [StringComparison]::OrdinalIgnoreCase) -lt 0 -and $ln.IndexOf('mcp__', [StringComparison]::Ordinal) -lt 0)) { continue }
                $eslesen = @($rx.Matches($ln))
                if ($ln -cmatch '"type"\s*:\s*"custom_tool_call"' -and $ln -cmatch '"name"\s*:\s*"exec"') { $eslesen += @($rxExec.Matches($ln)) }
                foreach ($m in $eslesen) {
                    $ad = $m.Groups[1].Value
                    if ($ad.StartsWith('mcp__')) { $ad = ($ad -split '__')[0..1] -join '__' }
                    $bul[$ad] = $true
                }
            }
        } finally { $ok.Dispose() }
        # Acik isaret: dis repo / e-posta kopyasi gibi transkriptten TESPIT EDILEMEYEN guvensiz oturumlar icin (G12).
        if ($env:BEYIN_GUVENSIZ_OTURUM -eq '1') { $bul['isaret'] = $true }
        if ($bul.Count -gt 0) { $r.Guven = 'dusuk'; $r.Araclar = @($bul.Keys | Sort-Object) }
    } catch { $r.Guven = 'bilinmiyor' }
    return $r
}
