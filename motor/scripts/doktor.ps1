# doktor.ps1 - Beynin saglik kontrolu. Salt-okunur tani; hicbir sey duzeltmez.
#
#   -Derin : canli 'claude -p' duman testi + brain-cli sema/denetim kontrolu
#
# Bu betik bir denetimde "her sey OK derken motor veri kaybediyor" diye
# elestirildi. Eklenen kontroller tam olarak o kor noktalari kapatiyor:
# butunluk (yazildi denen blok gercekten dosyada mi), encoding tuzaklari,
# derleme basarisizligi, kuyruk derinligi, sema uyumu.

param(
    # TASINABILIRLIK (2026-09-10): vault yolu artik GOMULU DEGIL.
    # Oncelik: -Vault parametresi > BEYIN_VAULT ortam degiskeni > betigin kendi
    # konumundan turetme (<vault>\motor\scripts\<bu betik>.ps1 oldugu icin
    # iki seviye yukarisi vault'tur). Boylece motor baska bir makinede, baska
    # bir kullanici adiyla ve baska bir vault konumunda TEK SATIR DEGISMEDEN
    # calisir. Gomulu yol ayni zamanda depoya kisisel veri sizdiriyordu.
    [string]$Vault = $(if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent }),
    [switch]$Derin,
    # -Ozet: "beynim ne durumda?" sorusunun tek komutluk cevabi. Ayni
    # kontrollerin hepsi kosar (maliyet ayni, model cagrisi yok) ama cikti
    # 51 satirlik tablo yerine 8-10 satirlik durum olur: tani, butce, kuyruk,
    # kuratorlu gecikme, son derleme ve proje basina devam noktalari.
    [switch]$Ozet,
    # -SureSiniri <sn>: agir kontroller icin ust sure. 0 = sinirsiz. Verilmezse
    # -Ozet 20 sn (BEYIN_DOKTOR_SURE ile degistirilebilir), tam tarama sinirsiz.
    # Butce dolunca kalan AGIR kontroller 'ATLANDI' olarak raporlanir; tam
    # tarama onlari her zaman kosar.
    [int]$SureSiniri = -1,
    # Ayni vault icin baska doktor calisiyorsa en fazla bu kadar bekle.
    # 0 eski aninda-cikis davranisidir; varsayilan acilis yarisi icin 30 sn.
    [ValidateRange(0, 300)][int]$BeklemeSiniri = 30
)

$ErrorActionPreference = 'SilentlyContinue'

# ----------------------------------------------------------------------------
# VAULT DOGRULAMASI - HER SEYDEN ONCE (2026-09-10, bagimsiz denetim)
#
# Asagidaki dot-source $ErrorActionPreference = 'SilentlyContinue' altinda
# calisiyor. Vault yolu yanlissa lib.ps1 yuklenmez, hicbir yardimci fonksiyon
# tanimli olmaz ve betik CALISMAYA DEVAM EDER: her Test-Path $false doner,
# her sayim 0 cikar ve doktor UYDURMA AMA INANDIRICI bir saglik raporu basar.
#
# Bu, hatanin en kotu turudur: sessiz degil, YANLIS GUVEN veren. Kullanici
# "beynim iyi" der, oysa doktor bos bir klasore bakmaktadir. Tasinabilirlik
# calismasi vault'u tasinabilir yaptigi icin yanlis yol ihtimali de artti.
#
# Bu yuzden burada SERT DURULUR.
# ----------------------------------------------------------------------------
# Join-Path DEGIL: var olmayan bir surucude (X:\...) Join-Path
# SilentlyContinue altinda BOS dizge dondurur ve hata mesaji "Motor var mi: ()"
# gibi anlamsiz cikar. Dizge birlestirme her zaman calisir.
$libYol = ($Vault.TrimEnd('\', '/')) + '\motor\hooks\lib.ps1'
if (-not (Test-Path -LiteralPath $Vault) -or -not (Test-Path -LiteralPath $libYol)) {
    Write-Host ''
    Write-Host 'DOKTOR CALISTIRILAMADI: vault bulunamadi.' -ForegroundColor Red
    Write-Host ''
    Write-Host "  Denenen yol : $Vault"
    Write-Host "  Vault var mi: $(Test-Path -LiteralPath $Vault)"
    Write-Host "  Motor var mi: $(Test-Path -LiteralPath $libYol)   ($libYol)"
    Write-Host ''
    Write-Host '  Yol su sirayla cozulur:' -ForegroundColor Yellow
    Write-Host "    1. -Vault parametresi"
    Write-Host "    2. BEYIN_VAULT ortam degiskeni   -> $(if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { '(ayarli degil)' })"
    Write-Host "    3. betigin konumu (<vault>\motor\scripts)"
    Write-Host ''
    Write-Host '  Kurulum tanisi icin:' -ForegroundColor Yellow
    Write-Host "    powershell -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $env:USERPROFILE '.beyin\beyin.ps1')`" nerede"
    Write-Host ''
    exit 2
}
. $libYol
if (-not (Get-Command Get-BeyinPaths -ErrorAction SilentlyContinue)) {
    Write-Host ''
    Write-Host 'DOKTOR CALISTIRILAMADI: motor kutuphanesi yuklenemedi.' -ForegroundColor Red
    Write-Host "  $libYol var ama Get-BeyinPaths tanimlanmadi - dosya bozuk olabilir."
    Write-Host '  Kontrol: powershell -NoProfile -Command "& { . ''' + $libYol + '''; }"'
    Write-Host ''
    exit 2
}
$p = Get-BeyinPaths -Vault $Vault

$rows = New-Object System.Collections.Generic.List[object]

# ----------------------------------------------------------------------------
# TEK KOPYA + SURE BUTCESI + EBEVEYN IZLEME (2026-10-03, olculdu)
#
# Bes ebeveynsiz 'doktor -Ozet' ayni anda calisiyordu: her biri ~200 MB,
# her birinin altinda 972 ayri 'git show' cocugu (arsivdeki her not icin bir
# tane; bkz. 'git gecmisi'). Baslatan ajanin arac zaman asimi ebeveyni
# oldurunce Windows alt PowerShell'i oldurmuyor -> yetim. Uc kapi:
#   1. ayni vault icin tek doktor sureci (named mutex; varsayilan 30 sn bekleme,
#      sure dolarsa cikis 3)
#   2. agir kontroller icin sure butcesi (-Ozet 20 sn; dolunca ATLANDI)
#   3. ebeveyn surec olduyse cik (her Add-Row'da ucuz kontrol; cikis 4)
# ----------------------------------------------------------------------------
$script:DoktorSaat = [Diagnostics.Stopwatch]::StartNew()
$script:DoktorSure = 0
if ($Ozet) { $script:DoktorSure = 20 }
if ($env:BEYIN_DOKTOR_SURE -match '^\d+$') { $script:DoktorSure = [int]$env:BEYIN_DOKTOR_SURE }
if ($SureSiniri -ge 0) { $script:DoktorSure = $SureSiniri }
$script:DoktorAtlanan = New-Object System.Collections.Generic.List[string]
$script:DoktorOzetDisi = New-Object System.Collections.Generic.List[string]   # -Ozet'te hic kosmayan kontroller (tam taramada kosar)
function Butce-Var {
    param([string]$Kontrol)
    if ($script:DoktorSure -le 0) { return $true }
    if ($script:DoktorSaat.Elapsed.TotalSeconds -lt $script:DoktorSure) { return $true }
    $script:DoktorAtlanan.Add($Kontrol)
    $rows.Add([pscustomobject]@{
        Kontrol  = $Kontrol
        Durum    = 'ATLANDI'
        Detay    = "sure butcesi ($($script:DoktorSure) sn) doldu; tam taramada (-Ozet olmadan) kosar"
        Duzeltme = ''
    })
    return $false
}

$mtxAd = 'Global\BeyinDoktor-' + (([BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($Vault.ToLowerInvariant()))) -replace '-', '').Substring(0, 12))
$script:DoktorMutex = New-Object System.Threading.Mutex($false, $mtxAd)
$mtxAlindi = $false
try { $mtxAlindi = $script:DoktorMutex.WaitOne([TimeSpan]::FromSeconds($BeklemeSiniri)) } catch [System.Threading.AbandonedMutexException] { $mtxAlindi = $true }
if (-not $mtxAlindi) {
    Write-Host ('DOKTOR ZATEN CALISIYOR: bu vault icin baska bir doktor sureci aktif. {0} sn bekleme doldu, cikiliyor (kod 3).' -f $BeklemeSiniri) -ForegroundColor Yellow
    Write-Host "  Yetim kaldigini dusunuyorsan: Get-Process powershell | Where-Object { `$_.CommandLine -like '*doktor.ps1*' }"
    exit 3
}

$script:DoktorEbeveyn = 0
try { $script:DoktorEbeveyn = [int](Get-CimInstance Win32_Process -Filter "ProcessId = $PID" -ErrorAction Stop).ParentProcessId } catch { }
function Test-Ebeveyn {
    if ($script:DoktorEbeveyn -le 0) { return }
    if (Get-Process -Id $script:DoktorEbeveyn -ErrorAction SilentlyContinue) { return }
    try { Write-BeyinLog -Vault $Vault -Message "doktor: ebeveyn surec ($($script:DoktorEbeveyn)) oldu, $([int]$script:DoktorSaat.Elapsed.TotalSeconds) sn sonra cikildi (yetim onlendi)" } catch { }
    exit 4
}

function Get-DoktorOncelik([string]$Kontrol) {
    # 0 guvenlik, 1 veri kaybi riski, 2 calismayan motor parcasi, 3 kaynak, 4 bakim/hijyen
    switch -Regex ($Kontrol) {
        '^sir taramasi|izin|kill guard' { return 0 }
        'yedek|kurtarma|commit edildi|makine bolgesi git|kayip|transkript' { return 1 }
        'motor logu|kanca|is kuyrugu|derleme|ozetleyici|zamanlanmis|embedding|ajan esligi' { return 2 }
        '^kaynak|disk' { return 3 }
        default { return 4 }
    }
}
function Add-Row {
    # UCUNCU DURUM (2026-10-06, AgentSpace firstRunDoctor dersi): 'olcemedim' ile
    # 'yok' ayni cevap degildir. -Durum 'OLCULEMEDI' verilen satir SORUN sayilmaz
    # (cikis kodu degismez) ama ozette '?' ile ve ayri sayimla gorunur; eskiden
    # olcum yapilamayan kontroller ya yesil ya kirmizi basiliyordu.
    param([string]$Kontrol, [bool]$Ok, [string]$Detay, [string]$Duzeltme = '', [string]$Durum = '')
    Test-Ebeveyn
    $rows.Add([pscustomobject]@{
        Kontrol  = $Kontrol
        Durum    = $(if ($Durum) { $Durum } elseif ($Ok) { 'OK' } else { 'SORUN' })
        Detay    = $Detay
        Duzeltme = $Duzeltme
    })
}

$script:doktorMakbuz = $null
# Once 'Beyin motoru: vX' satirina bakar: tarihce satirlari ('Motor v1.10.5: ...')
# notta daha yukarida durabiliyor ve guncel surum sanilip yanlis alarm veriyordu.
function Get-DoktorNotSurumu([string]$Metin) {
    $m = [regex]::Match($Metin, '(?im)^[ \t*-]*Beyin motoru\b[^\r\n]*?\bv(\d+\.\d+\.\d+)')
    if (-not $m.Success) { $m = [regex]::Match($Metin, '(?i)motoru?\s*\*{0,2}v(\d+\.\d+\.\d+)') }
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

function Read-DoktorMakbuz {
    # Makbuzlar sekiz ayri kontrolde okunuyor; her biri klasoru bastan ayristirinca
    # doktor sure butcesini burada harcayip sir taramasini ATLIYORDU (2026-12-16).
    # En genis pencere (90 gun) bir kez okunur, dar pencereler bellekten suzulur.
    param([int]$Gun = 7)
    $kultur = [Globalization.CultureInfo]::InvariantCulture
    if ($null -eq $script:doktorMakbuz) {
        $script:doktorMakbuz = New-Object System.Collections.Generic.List[object]
        foreach ($m in @(Read-BeyinMakbuz -Paths $p -Gun 90)) {
            $zaman = [datetime]::MinValue
            if (-not [datetime]::TryParse([string]$m.ts, $kultur, [Globalization.DateTimeStyles]::None, [ref]$zaman)) { $zaman = [datetime]::MaxValue }
            $script:doktorMakbuz.Add([pscustomobject]@{ Zaman = $zaman; Makbuz = $m })
        }
    }
    $sinir = (Get-Date).AddDays(-[math]::Max(1, $Gun))
    foreach ($k in $script:doktorMakbuz) { if ($k.Zaman -ge $sinir) { $k.Makbuz } }
}

# ============================================================================
# ONKOSULLAR
# ============================================================================
$claude = Get-BeyinClaudeExe
$claudeTip = ''
if ($claude) {
    $gc = Get-Command claude -ErrorAction SilentlyContinue
    if ($gc) { $claudeTip = " ($($gc.CommandType))" }
}
# OZETLEYICI TEK AJANA BAGLI (2026-09-10, bagimsiz denetim).
# Motor iki ajanin da oturumunu okur ama OZETLEMEYI yalnizca 'claude -p' yapar.
# Yalniz Codex kurulu bir makinede kancalar ateslenir, transkriptler bulunur,
# isler kuyruga girer - ve kuyruk SONSUZA KADAR buyur. Hicbir gunluk log
# yazilmaz. Eski satir bunu 'kurulumu kontrol et' diye geciyordu; sonucu
# soylemiyordu. Sonuc soylenmezse kullanici kuyrugun neden buyudugunu
# anlamaz.
$kuyrukSay = @(Get-ChildItem -LiteralPath $p.Queue -Filter '*.json' -File -ErrorAction SilentlyContinue).Count
$codexExe = Get-BeyinCodexExe
$arkaUc = Get-BeyinModelBackend
Add-Row 'ozetleyici (claude/codex)' ([bool]$arkaUc) `
    $(if ($arkaUc) { "aktif: $arkaUc" + $(if ($claude -and $codexExe) { ' (yedek: ' + $(if ($arkaUc -eq 'claude') { 'codex' } else { 'claude' }) + ')' } else { ' (YEDEK YOK)' }) + " · claude=$(if ($claude) { 'var' } else { 'yok' }) codex=$(if ($codexExe) { 'var' } else { 'yok' })" }
      else { "HICBIRI YOK - hicbir ozet uretilemez; su an $kuyrukSay is kuyrukta bekliyor" }) `
    'Motor iki ajanin oturumunu okur ve claude -p YA DA codex exec ile ozetler. Ikisi de yoksa kancalar calisir, kuyruk buyur, gunluk log YAZILMAZ. Cozum: Claude Code CLI ya da Codex CLI kur.'

# Git ile guncellenen kaynak vault'ta surum damgasi kurulu kopyalari kanitlamaz.
try {
    $kurDizin = Join-Path $Vault 'kurulum'
    . (Join-Path $kurDizin 'kurulu-kopyalar.ps1')
    $eskiKopyalar = @(Get-BeyinKopyaFarki $kurDizin $env:USERPROFILE)
    Add-Row 'kanca ve dagitici kopyalari' ($eskiKopyalar.Count -eq 0) `
        $(if ($eskiKopyalar.Count) { 'eksik veya farkli: ' + ($eskiKopyalar -join ', ') } else { 'kurulu dosyalar kaynakla ayni' }) `
        'Kurulu kopyalari yenile: beyin kur'
} catch {
    Add-Row 'kanca ve dagitici kopyalari' $false 'kurulum kaynagi okunamadi' 'Kurulum paketini kontrol et.' 'OLCULEMEDI'
}

# OZETLEYICI BAYRAK SONDASI (2026-10-06): model CAGIRMADAN, butce harcamadan.
# 'claude -p' Invoke-BeyinClaude'un AYNI bayraklariyla bos stdin'le calisir: CLI
# bayraklari dogrular, 'Input must be provided' der, API'ye gitmez. Beklenen tek
# satir budur; baska her satir (taninmayan arac adi uyarisi, bilinmeyen secenek,
# oturum yok) SORUN'dur. Neden: --disallowed-tools listesindeki 'MultiEdit'
# uyarisi stderr'i doldurup 36 limit hatasinin asil mesajini gizledi.
# -Ozet'te kosmaz (claude.exe acilisi 1-3 sn).
try {
    if ($Ozet) { $script:DoktorOzetDisi.Add('ozetleyici bayraklari') }
    elseif (-not $claude) { Add-Row 'ozetleyici bayraklari' $true 'claude CLI yok; sinanmadi' '' -Durum 'OLCULEMEDI' }
    elseif (Butce-Var 'ozetleyici bayraklari') {
        $bsPsi = New-Object System.Diagnostics.ProcessStartInfo
        $bsPsi.FileName = $claude
        $bsPsi.Arguments = Get-BeyinClaudeArgs -Model 'haiku'
        $bsPsi.WorkingDirectory = $env:TEMP
        $bsPsi.UseShellExecute = $false; $bsPsi.CreateNoWindow = $true
        $bsPsi.RedirectStandardInput = $true; $bsPsi.RedirectStandardOutput = $true; $bsPsi.RedirectStandardError = $true
        $bsPsi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
        $bsPsi.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)
        $bsPsi.EnvironmentVariables['BEYIN_CHILD'] = '1'
        $bsPsi.EnvironmentVariables['AGENTCHEF_ROUTING_HINT'] = 'off'   # AgentChef yonlendirme satiri motorun kendi model cagrilarinda gereksiz
        $bsProc = [System.Diagnostics.Process]::Start($bsPsi)
        $bsProc.StandardInput.Close()
        $bsOut = $bsProc.StandardOutput.ReadToEndAsync(); $bsErr = $bsProc.StandardError.ReadToEndAsync()
        if (-not $bsProc.WaitForExit(30000)) {
            try { Stop-BeyinProcessTree -ProcessId $bsProc.Id } catch { try { $bsProc.Kill() } catch { } }
            Add-Row 'ozetleyici bayraklari' $true 'claude 30 sn icinde cikmadi (olculemedi)' '' -Durum 'OLCULEMEDI'
        } else {
            $bsSatir = @((([string]$bsOut.Result) + "`n" + ([string]$bsErr.Result)) -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            $bsBek = @($bsSatir | Where-Object { $_ -cmatch 'Input must be provided|Input contained only whitespace' })
            $bsDiger = @($bsSatir | Where-Object { $_ -cnotmatch 'Input must be provided|Input contained only whitespace' })
            if ($bsBek.Count -gt 0 -and $bsDiger.Count -eq 0) {
                Add-Row 'ozetleyici bayraklari' $true 'CLI ozetleyici bayraklarini uyarisiz kabul etti (model cagrilmadi)'
            } elseif ($bsSatir.Count -eq 0) {
                Add-Row 'ozetleyici bayraklari' $true 'CLI cikti vermedi (olculemedi)' '' -Durum 'OLCULEMEDI'
            } else {
                $bsIlk = [string]($bsDiger | Select-Object -First 1)
                if ($bsIlk.Length -gt 160) { $bsIlk = $bsIlk.Substring(0, 160) }
                Add-Row 'ozetleyici bayraklari' $false "CLI uyardi/reddetti: $bsIlk" 'lib.ps1 Get-BeyinClaudeArgs icindeki bayragi bu CLI surumune gore duzelt. Uyari stderr''i doldurur ve asil hata mesajini (limit, kimlik) gizleyebilir.'
            }
        }
    }
} catch { Add-Row 'ozetleyici bayraklari' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI' }

# MALIYET (BB1, 2026-10-06): son 'beyin maliyet' ozetini okur, tarama YAPMAZ.
# Fiyat tablosu 90 gunden eskiyse SORUN: API esdegeri rakamlari yanlis olur.
try {
    $mlSon = Join-Path $p.ScrState 'maliyet\son.json'
    $mlFiyat = Join-Path $Vault 'motor\scripts\fiyat.json'
    $mlTarih = ''
    try { $mlTarih = [string]((Get-Content -LiteralPath $mlFiyat -Raw -Encoding UTF8 | ConvertFrom-Json).tarih) } catch { }
    $mlYas = -1
    if ($mlTarih) { try { $mlYas = [int]((Get-Date) - [datetime]::ParseExact($mlTarih, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)).TotalDays } catch { } }
    if ($mlYas -gt 90) {
        Add-Row 'maliyet (7 gun)' $false "fiyat tablosu $mlYas gunluk ($mlTarih)" 'motor\scripts\fiyat.json rakamlarini resmi fiyat sayfasindan guncelle ve tarih alanini degistir.'
    } elseif (-not (Test-Path -LiteralPath $mlSon)) {
        Add-Row 'maliyet (7 gun)' $true 'henuz olculmedi: beyin maliyet' '' -Durum 'OLCULEMEDI'
    } else {
        $ml = Get-Content -LiteralPath $mlSon -Raw -Encoding UTF8 | ConvertFrom-Json
        $mlGun = [int]((Get-Date) - [datetimeoffset]::Parse([string]$ml.ts).LocalDateTime).TotalDays
        $mlD = "son $($ml.gun) gun Claude API esdegeri `$$($ml.claudeUsd) · Codex $([math]::Round([double]$ml.codexJeton / 1e6, 1))M jeton · sabit yuk $([int]([double]$ml.sabitYukJeton / 1000))K · 200K ustu oturum $($ml.buyukBaglamOturum)"
        if ([int]$ml.taninmayan -gt 0) { $mlD += " · taninmayan $($ml.taninmayan) satir" }
        if ($mlGun -ge 2) { $mlD += " · olcum $mlGun gun once" }
        Add-Row 'maliyet (7 gun)' $true $mlD
    }
} catch { Add-Row 'maliyet (7 gun)' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI' }

# KILL GUARD (BB5, 2026-10-06): PreToolUse kancasi kayitli mi (iki ajan), son 7 gun
# kac komut reddedildi. Kayitsizlik SORUN degil (opt-in); bilgi olarak gorunur.
try {
    $kgClaude = $false; $kgCodex = $false
    try { $kgHam = [IO.File]::ReadAllText((Join-Path $env:USERPROFILE '.claude\settings.json')); $kgClaude = ($kgHam -like '*kill-guard-on*' -or $kgHam -like '*pre-tool-use*') } catch { }
    try { $kgHam = [IO.File]::ReadAllText((Join-Path $env:USERPROFILE '.codex\hooks.json')); $kgCodex = ($kgHam -like '*kill-guard-on*' -or $kgHam -like '*pre-tool-use*') } catch { }
    $kgRed = @(Read-DoktorMakbuz -Gun 7 | Where-Object { [string]$_.script -eq 'kill-guard' -and [string]$_.outcome -eq 'RED' }).Count
    $kgAyar = 'acik'; try { $kgAyar = [string](Get-BeyinAyar 'BEYIN_KILL_GUARD' (Get-BeyinAyarVars 'BEYIN_KILL_GUARD')) } catch { }
    $kgD = "claude=$(if ($kgClaude) { 'kayitli' } else { 'kayitsiz' }) codex=$(if ($kgCodex) { 'kayitli' } else { 'kayitsiz' }) ayar=$kgAyar · 7 gunde $kgRed komut reddedildi"
    if (-not $kgClaude -and -not $kgCodex) { $kgD += ' (istege bagli; onizle: kur.ps1 -KillGuard -KuruCalisma)' }
    Add-Row 'kill guard' $true $kgD
} catch { Add-Row 'kill guard' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI' }

# B8: hash zincirleri (aktar/pano/takim) butunluk kontrolu.
try {
    if (Get-Command Test-BeyinZincir -ErrorAction SilentlyContinue) {
        $zBozuk = @(); $zSay = 0
        foreach ($zt in 'aktar', 'pano', 'takim') { $zr = Test-BeyinZincir -Vault $Vault -Tur $zt; $zSay += $zr.Sayi; if ($zr.Durum -eq 'BOZUK') { $zBozuk += "$zt (kayit $($zr.IlkBozuk))" } elseif ($zr.Durum -eq 'OLCULEMEDI') { $zBozuk += "$zt (okunamadi)" } }
        if ($zBozuk.Count -gt 0) { Add-Row 'hash zinciri' $false ('bozuk: ' + ($zBozuk -join ', ')) 'Zincir dosyasi (motor\scripts\.state\zincir) elle degistirilmis ya da kismen yazilmis olabilir; ilk bozuk kayittan sonrasi guvenilmez.' }
        else { Add-Row 'hash zinciri' $true "$zSay kayit, zincir tam" }
    }
} catch { Add-Row 'hash zinciri' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI' }

# B5: bayat Bash/PowerShell cagrilari (tool_result'i gelmemis). Son 12 saatte yazilan en yeni 3 Claude transkripti taranir.
try {
    $byDosya = @()
    foreach ($kok in (Get-BeyinTranscriptRoots | Where-Object { $_.Agent -eq 'claude' })) {
        if (Test-Path -LiteralPath $kok.Path) {
            $byDosya += @(Get-ChildItem -LiteralPath $kok.Path -Directory -ErrorAction SilentlyContinue | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Filter '*.jsonl' -File -ErrorAction SilentlyContinue } |
                Where-Object { $_.LastWriteTime -gt (Get-Date).AddHours(-12) } | Sort-Object LastWriteTime -Descending | Select-Object -First 3)
        }
    }
    $byBayat = 0; $byOlculemeyen = 0
    foreach ($bf in $byDosya) { $br = Get-BeyinBayatBashCagrilari -Yol $bf.FullName; if (-not $br.Olculdu) { $byOlculemeyen++ } else { $byBayat += @($br.Bayat).Count } }
    if ($byOlculemeyen -gt 0 -and $byBayat -eq 0) { Add-Row 'bayat arac cagrilari' $true "$byOlculemeyen transkript okunamadi" '' -Durum 'OLCULEMEDI' }
    else { Add-Row 'bayat arac cagrilari' ($byBayat -eq 0) "$($byDosya.Count) transkriptte $byBayat bayat Bash/PowerShell cagrisi (tool_result yok, 10+ dk)" 'Takilan oturumu kontrol et (beyin bekci); cagri sonuc donmeden askida.' }
} catch { Add-Row 'bayat arac cagrilari' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI' }

Add-Row 'PowerShell' $true "surum $($PSVersionTable.PSVersion)"

# ============================================================================
# ENCODING TUZAKLARI  (bu makinede sessiz veri bozulmasi kaynagi)
# ============================================================================
# 1) tr-TR kultur tuzagi
$naive = ('API_KEY' -match 'api_key')
$safe  = (Test-BeyinMatch -Text 'API_KEY' -Pattern 'api_key')
Add-Row 'kultur-bagimsiz regex' $safe `
    "kultur=$([System.Globalization.CultureInfo]::CurrentCulture.Name), naif=-match:$naive, motor=$safe" `
    'lib.ps1 icindeki BeyinRxCI tanimini kontrol et; bozuksa sir taramasi yanlis negatif verir'

# 2) $OutputEncoding: temiz bir alt surecte olcuyoruz (kancalarin calistigi bicim)
$encOk = $false; $encDetay = 'olculemedi'; $encDurum = ''
try {
    $tmp = Join-Path $env:TEMP ("beyin-enc-{0}.ps1" -f ([guid]::NewGuid().ToString('N')))
    $probe = '. "' + (Join-Path $Vault 'motor\hooks\lib.ps1') + '"' + [Environment]::NewLine + '$OutputEncoding.WebName'
    [System.IO.File]::WriteAllText($tmp, $probe, (New-Object System.Text.UTF8Encoding($true)))
    $w = (& powershell -NoProfile -ExecutionPolicy Bypass -File $tmp 2>$null | Out-String).Trim()
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    if ($w) {
        $encOk = ($w -eq 'utf-8')
        $encDetay = "alt surecte OutputEncoding=$w (utf-8 olmali)"
    } else { $encDurum = 'OLCULEMEDI'; $encDetay = 'alt surec cikti vermedi (olculemedi)' }
} catch { $encDurum = 'OLCULEMEDI'; $encDetay = "olculemedi: $($_.Exception.Message)" }
Add-Row 'pipe encoding' $encOk $encDetay `
    'lib.ps1 basindaki $OutputEncoding atamasi eksik; Turkce karakterler claude -p''ye ? olarak gider' -Durum $encDurum

# 3) .ps1 dosyalari BOM'lu mu (PS 5.1 BOM'suz dosyayi ANSI okur)
$noBom = New-Object System.Collections.Generic.List[string]
# KAPSAM (2026-09-10): kurulum\ da dahil. O klasordeki betikler de Turkce metin
# tasiyor ve BOM'suz yazildiklarinda ayni sessiz bozulmayi yasiyorlar - ilk
# yazildiklarinda tam olarak bu oldu ve bu satir onlari GORMEDIGI icin doktor
# yesil kaldi. Kurulum betikleri motorun parcasidir, denetim disinda kalamaz.
$scriptFiles = @(Get-ChildItem -LiteralPath (Join-Path $Vault 'motor\hooks'),
                                            (Join-Path $Vault 'motor\scripts'),
                                            (Join-Path $Vault 'kurulum') `
                 -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
# SATIR SONU DA DENETLENIR (2026-09-17, olculdu). Projenin degismezi
# "tum .ps1 UTF-8 BOM + CRLF" ve .gitattributes 'eol=crlf' diyor, ama bu
# satir yalnizca BOM'a bakiyordu. Iki dosya (arsivle.ps1, beyin-launcher.ps1)
# BOM'lu ama LF satir sonluydu ve hicbir kontrol bunu gormedi: kural vardi,
# uygulanmiyordu. Sebep, calisma agaci kopyalarinin o kural konmadan once
# cikarilmasi; git mevcut dosyalari kendiliginden yenilemiyor.
$lfBetik = New-Object System.Collections.Generic.List[string]
foreach ($f in $scriptFiles) {
    try {
        $fs = [System.IO.File]::OpenRead($f.FullName)
        $buf = New-Object byte[] 3
        [void]$fs.Read($buf, 0, 3); $fs.Close()
        if (-not ($buf[0] -eq 0xEF -and $buf[1] -eq 0xBB -and $buf[2] -eq 0xBF)) { $noBom.Add($f.Name) }
    } catch { }
    try {
        # Bayt duzeyinde say: CR sayisi LF sayisina esit degilse dosya ya
        # tamamen LF ya da KARISIK satir sonu tasiyor. Ikisi de sozlesme disi.
        # Latin-1 her bayti tek karaktere cevirir; Split sayimi bayt dongusunun ayni sonucudur, cok daha hizli.
        $ham = [System.Text.Encoding]::GetEncoding(28591).GetString([System.IO.File]::ReadAllBytes($f.FullName))
        $cr = $ham.Split([char]13).Length - 1
        $lf = $ham.Split([char]10).Length - 1
        if ($lf -gt 0 -and $cr -ne $lf) { $lfBetik.Add("$($f.Name) (CR=$cr LF=$lf)") }
    } catch { }
}
$kodSorun = New-Object System.Collections.Generic.List[string]
if ($noBom.Count)   { $kodSorun.Add("$($noBom.Count) betikte BOM yok: $($noBom -join ', ')") }
if ($lfBetik.Count) { $kodSorun.Add("$($lfBetik.Count) betikte satir sonu CRLF degil: $($lfBetik -join ', ')") }
Add-Row 'betik kodlamasi' ($kodSorun.Count -eq 0) `
    $(if ($kodSorun.Count) { $kodSorun -join ' · ' } else { "$($scriptFiles.Count) betik, hepsi UTF-8 BOM + CRLF" }) `
    'PS 5.1 BOM''suz .ps1 dosyasini ANSI okur (ASCII-disi karakter parse hatasi verir); .gitattributes CRLF ister. Dosyayi UTF-8 BOM + CRLF biciminde yeniden kaydet; mevcut icerigi koru.'

# ============================================================================
# BETIKLER  (hepsi - onceki surum yalniz ucunu denetliyordu)
# ============================================================================
foreach ($f in ($scriptFiles | Sort-Object Name)) {
    $err = $null
    [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$err) | Out-Null
    $n = @($err).Count
    $grp = if ($f.DirectoryName -like '*hooks*') { 'hook' } else { 'script' }
    Add-Row "$grp/$($f.Name)" ($n -eq 0) `
        $(if ($n) { "sozdizimi hatasi: $n (ilk: satir $($err[0].Extent.StartLineNumber))" } else { 'sozdizimi temiz' }) `
        'dosyayi yeniden yaz'
}

# ============================================================================
# KANCA YAPILANDIRMASI
# ============================================================================
$sj = Join-Path $env:USERPROFILE '.claude\settings.json'
$sjOk = $false; $sjDetay = 'global settings.json yok'; $hookPathsOk = $true; $missing = @()
if (Test-Path -LiteralPath $sj) {
    try {
        $cfg = Get-Content -LiteralPath $sj -Raw -Encoding UTF8 | ConvertFrom-Json
        $wired = New-Object System.Collections.Generic.List[string]
        foreach ($evt in @('SessionStart','UserPromptSubmit','SessionEnd','PreCompact')) {
            foreach ($e in @($cfg.hooks.$evt)) {
                foreach ($h in @($e.hooks)) {
                    if ($h.command -and (Test-BeyinMatch -Text $h.command -Pattern 'beyin-launcher')) {
                        if ($wired -notcontains $evt) { $wired.Add($evt) }
                        # kanca yolunun gercekten var oldugunu dogrula
                        $mm = [regex]::Match($h.command, '-File\s+"([^"]+)"')
                        if ($mm.Success -and -not (Test-Path -LiteralPath $mm.Groups[1].Value)) {
                            $hookPathsOk = $false; $missing += (Split-Path -Leaf $mm.Groups[1].Value)
                        }
                    }
                }
            }
        }
        $sjOk = ($wired -contains 'SessionStart') -and ($wired -contains 'SessionEnd')
        $sjDetay = "bagli olay: $(if ($wired.Count) { $wired -join ', ' } else { 'hicbiri' })"
    } catch { $sjDetay = 'JSON bozuk' }
}
Add-Row 'global kanca ayari' $sjOk $sjDetay 'global settings.json icine beyin kancalarini ekle'
Add-Row 'kanca yollari' $hookPathsOk `
    $(if ($hookPathsOk) { 'ayardaki tum kanca dosyalari mevcut' } else { "eksik: $($missing -join ', ')" }) `
    'vault tasindiysa global settings.json icindeki yollari guncelle'

# KANCA YORUMLAYICISI (2026-10-06, AgentSpace firstRunDoctor 'foreignHooks' fikri).
# Kanca komutunun ilk belirteci (powershell, node, pwsh, cmd) kancanin KOSACAGI
# PATH'te yoksa kanca hata vermez, sessizce calismaz. Bu oturumun PATH'i yetmez:
# kancayi baska bir ebeveyn (Explorer'dan acilan uygulama, zamanlayici) baslatir
# ve o surec profilin ekledigi dizinleri gormez. Bu yuzden KAYITLI PATH (HKLM +
# HKCU Environment) esas alinir; yalniz surec PATH'inde bulunan yorumlayici SORUN.
try {
    $kyKomutlar = New-Object System.Collections.Generic.List[string]
    foreach ($kyDosya in @($sj, (Join-Path $env:USERPROFILE '.codex\hooks.json'))) {
        if (-not (Test-Path -LiteralPath $kyDosya)) { continue }
        $kyCfg = Get-Content -LiteralPath $kyDosya -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $kyCfg.hooks) { continue }
        foreach ($kyOlay in $kyCfg.hooks.PSObject.Properties) {
            foreach ($kyE in @($kyOlay.Value)) { foreach ($kyH in @($kyE.hooks)) { if ($kyH.command) { $kyKomutlar.Add([string]$kyH.command) } } }
        }
    }
    $kyKayitli = $null
    try {
        $kyM = [Environment]::GetEnvironmentVariable('Path', 'Machine')
        $kyU = [Environment]::GetEnvironmentVariable('Path', 'User')
        $kyKayitli = @((([string]$kyM) + ';' + ([string]$kyU)) -split ';' | Where-Object { $_ } | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_.Trim('"')) })
    } catch { $kyKayitli = $null }
    if ($kyKomutlar.Count -eq 0) {
        Add-Row 'kanca yorumlayicisi' $true 'kayitli kanca komutu yok' ''
    } elseif ($null -eq $kyKayitli) {
        Add-Row 'kanca yorumlayicisi' $true 'kayitli PATH okunamadi' '' -Durum 'OLCULEMEDI'
    } else {
        $kySay = @{}; $kySorun = New-Object System.Collections.Generic.List[string]
        foreach ($kyK in $kyKomutlar) {
            $kyTok = (($kyK.Trim()) -split '\s+')[0].Trim('"')
            if (-not $kyTok) { continue }
            $kyAd = Split-Path -Leaf $kyTok
            if (-not $kySay.ContainsKey($kyAd)) { $kySay[$kyAd] = 0 }
            $kySay[$kyAd]++
            if ($kySay[$kyAd] -gt 1) { continue }
            if ($kyTok -match '[\\/]') {
                if (-not (Test-Path -LiteralPath $kyTok)) { $kySorun.Add("$kyAd (yol yok)") }
                continue
            }
            $kyExe = $(if ([IO.Path]::GetExtension($kyTok)) { $kyTok } else { $kyTok + '.exe' })
            $kyBul = @($kyKayitli | Where-Object { try { Test-Path -LiteralPath (Join-Path $_ $kyExe) } catch { $false } } | Select-Object -First 1)
            if ($kyBul.Count -eq 0) {
                $kySurec = Get-Command $kyTok -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($kySurec) { $kySorun.Add("$kyAd (yalniz bu surecin PATH'inde; kayitli PATH'te yok)") } else { $kySorun.Add("$kyAd (bulunamadi)") }
            }
        }
        $kyOzet = (@($kySay.Keys | Sort-Object) | ForEach-Object { "$_ x$($kySay[$_])" }) -join ', '
        Add-Row 'kanca yorumlayicisi' ($kySorun.Count -eq 0) `
            $(if ($kySorun.Count -eq 0) { "$($kyKomutlar.Count) kanca, yorumlayicilar kayitli PATH'te: $kyOzet" } else { "sorun: $($kySorun -join '; ')" }) `
            'yorumlayicinin dizinini kayitli PATH''e ekle (Sistem > Ortam degiskenleri) ya da kanca komutunda tam yol kullan'
    }
} catch {
    Add-Row 'kanca yorumlayicisi' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI'
}

# AUTO-MEMORY INDEKSI (2026-10-06, AgentSpace engineMemoryScope olcumu: motor
# hafizasinda 402 kayit, MEMORY.md yalniz 143'unu listeliyordu). Claude Code
# proje hafizasinda acilista yalniz MEMORY.md yuklenir; orada listelenmeyen not
# diskte durur ama modele HIC ulasmaz. Kok BEYIN_CLAUDE_PROJECTS ile degistirilebilir
# (test). Claude'un kendi alanidir: doktor yalniz okur ve sayar.
try {
    $amKok = $(if ($env:BEYIN_CLAUDE_PROJECTS) { $env:BEYIN_CLAUDE_PROJECTS } else { Join-Path $env:USERPROFILE '.claude\projects' })
    if (-not (Test-Path -LiteralPath $amKok)) {
        Add-Row 'auto-memory' $true 'Claude proje hafizasi yok' ''
    } elseif (-not (Test-Path -LiteralPath $amKok -PathType Container)) {
        Add-Row 'auto-memory' $true "kok bir klasor degil: $amKok" '' -Durum 'OLCULEMEDI'
    } else {
        $amProje = 0; $amNot = 0; $amEksik = New-Object System.Collections.Generic.List[string]
        foreach ($amD in @(Get-ChildItem -LiteralPath $amKok -Directory -ErrorAction Stop)) {
            $amMd = Join-Path $amD.FullName 'memory'
            if (-not (Test-Path -LiteralPath $amMd -PathType Container)) { continue }
            $amNotlar = @(Get-ChildItem -LiteralPath $amMd -Filter '*.md' -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'MEMORY.md' })
            if ($amNotlar.Count -eq 0) { continue }
            $amProje++; $amNot += $amNotlar.Count
            $amIdx = Join-Path $amMd 'MEMORY.md'
            $amLink = @()
            if (Test-Path -LiteralPath $amIdx) { $amLink = @([regex]::Matches((Get-Content -LiteralPath $amIdx -Raw -Encoding UTF8), '\]\(([^)]+?\.md)\)') | ForEach-Object { [IO.Path]::GetFileName($_.Groups[1].Value) }) }
            $amUn = @($amNotlar | Where-Object { $amLink -notcontains $_.Name })
            if (-not (Test-Path -LiteralPath $amIdx)) { $amEksik.Add("$($amD.Name): MEMORY.md yok ($($amNotlar.Count) not)") }
            elseif ($amUn.Count -gt 0) { $amEksik.Add("$($amD.Name): $($amUn.Count) listelenmemis ($((@($amUn | Select-Object -First 3 | ForEach-Object { $_.Name })) -join ', '))") }
        }
        Add-Row 'auto-memory' ($amEksik.Count -eq 0) `
            $(if ($amEksik.Count -eq 0) { "$amProje proje, $amNot not, hepsi MEMORY.md'de listeli" } else { "$amProje proje, $amNot not; acilista gorunmeyen: $($amEksik -join ' | ')" }) `
            'Claude''un kendi alani: ilgili projenin memory\MEMORY.md dosyasina satir ekle ya da notu sil'
    }
} catch {
    Add-Row 'auto-memory' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI'
}

# NOT IZI (2026-12-13): 'beyin kullanim' not-iz.json'a her notun son getirilme zamanini ve
# sayisini biriktirir. 30 gunden eski olup HIC getirilmemis kavram notu, ya retrieval'in
# ulasamadigi (indeks/baslik sorunu) ya da artik gereksiz bir nottur. Yalniz okur.
try {
    $izYolD = Join-Path $p.ScrState 'not-iz.json'
    if (-not (Test-Path -LiteralPath $izYolD)) {
        Add-Row 'not izi' $true 'not-iz.json yok (beyin kullanim 14 calisinca olusur)' '' -Durum 'OLCULEMEDI'
    } else {
        $izD = Get-Content -LiteralPath $izYolD -Raw -Encoding UTF8 | ConvertFrom-Json
        $izAd = @{}; foreach ($pr in @($izD.notlar.PSObject.Properties)) { $izAd[$pr.Name.ToLowerInvariant()] = $true }
        $esik30 = (Get-Date).AddDays(-30)
        $hicT = 0; $yasli = 0; $ornekHic = New-Object System.Collections.Generic.List[string]
        foreach ($kn in @(Get-ChildItem -LiteralPath (Join-Path $p.Compiled 'concepts') -Filter '*.md' -File -ErrorAction SilentlyContinue)) {
            $knTar = $kn.LastWriteTime
            try {
                $knBas = [IO.File]::ReadAllText($kn.FullName); if ($knBas.Length -gt 1500) { $knBas = $knBas.Substring(0, 1500) }
                $knM = [regex]::Match($knBas, '(?m)^created:\s*"?(\d{4}-\d{2}-\d{2})')
                if ($knM.Success) { $knTar = [datetime]::ParseExact($knM.Groups[1].Value, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
            } catch { }
            if ($knTar -gt $esik30) { continue }
            $yasli++
            if (-not $izAd.ContainsKey($kn.Name.ToLowerInvariant())) { $hicT++; if ($ornekHic.Count -lt 3) { $ornekHic.Add($kn.Name) } }
        }
        $hicOran = if ($yasli -gt 0) { [math]::Round(100.0 * $hicT / $yasli) } else { 0 }
        Add-Row 'not izi' ($hicOran -lt 80) `
            "30+ gunluk $yasli kavram notunun $hicT'i (%$hicOran) hic getirilmedi$(if ($ornekHic.Count) { " (or: $($ornekHic -join ', '))" })" `
            'beyin kullanim 30 ile izi tazele; surekli getirilmeyen notlar icin beyin bahcivan / konsolide oner'
    }
} catch {
    Add-Row 'not izi' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI'
}

# ZEHIRLENME TARAMASI (2026-12-13, MINJA): makine bolgesi (son 14 gun daylog + kavram notlari)
# sonraki oturumlara enjekte edilir. Icinde talimat-benzeri metin (Test-BeyinInjection skoru
# >= 3) varsa o metin bir web/MCP ciktisindan sizmis olabilir. Yalniz sayar, dokunmaz.
if (-not $Ozet) {
    try {
        $zhBul = New-Object System.Collections.Generic.List[string]
        $zhDos = @()
        $zhDos += @(Get-ChildItem -LiteralPath $p.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt (Get-Date).AddDays(-14) })
        $zhDos += @(Get-ChildItem -LiteralPath (Join-Path $p.Compiled 'concepts') -Filter '*.md' -File -ErrorAction SilentlyContinue)
        foreach ($zf in $zhDos) {
            if (-not (Butce-Var)) { break }
            $zt = ''; try { $zt = [IO.File]::ReadAllText($zf.FullName) } catch { continue }
            # Ozetleyicinin zaten isaretledigi satirlar (supheli talimat metni iceriyor) islenmistir.
            $zt = [regex]::Replace($zt, '(?m)^.*\(supheli talimat metni iceriyor\).*$', '')
            $zr = Test-BeyinInjection -Text $zt -Threshold 3 -Vault $Vault
            if ($zr.Banner) { $zhBul.Add("$($zf.Directory.Name)/$($zf.Name) (skor $($zr.Score))") }
        }
        Add-Row 'zehirlenme taramasi' ($zhBul.Count -eq 0) `
            $(if ($zhBul.Count -eq 0) { "$($zhDos.Count) makine notunda talimat-benzeri metin yok" } else { "$($zhBul.Count) notta talimat-benzeri metin: $((@($zhBul | Select-Object -First 3)) -join ', ')" }) `
            'notu ac ve kaynagini kontrol et; dis kaynakli talimat ise beyin geribildirim <not> yanlis ile retrieval disina it'
    } catch {
        Add-Row 'zehirlenme taramasi' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI'
    }
} else { $script:DoktorOzetDisi.Add('zehirlenme taramasi') }

# AUTO-MEMORY CAKISMASI (2026-12-13, kullanici karari: auto-memory acik kalir + uyari).
# Claude Code proje hafizasindaki bir not ile vault kurallari/kavramlari ayni seyi
# soyluyorsa iki kaynak zamanla ayrisir; celiskide vault kazanir (CLAUDE.md). Doktor
# yalniz ayni-ad / ortak-baslik eslesmesini sayar, hicbir dosyaya dokunmaz.
try {
    $amKok2 = $(if ($env:BEYIN_CLAUDE_PROJECTS) { $env:BEYIN_CLAUDE_PROJECTS } else { Join-Path $env:USERPROFILE '.claude\projects' })
    if (Test-Path -LiteralPath $amKok2 -PathType Container) {
        $vaultAd = @{}
        foreach ($vf in @(Get-ChildItem -LiteralPath (Join-Path $p.Compiled 'concepts') -Filter '*.md' -File -ErrorAction SilentlyContinue)) { $vaultAd[$vf.BaseName.ToLowerInvariant()] = $true }
        $kuralMetin = ''
        $kf = Join-Path $Vault '80-memory\rules.md'
        if (Test-Path -LiteralPath $kf) { $kuralMetin = (Get-Content -LiteralPath $kf -Raw -Encoding UTF8).ToLowerInvariant() }
        $cak = New-Object System.Collections.Generic.List[string]
        foreach ($amD2 in @(Get-ChildItem -LiteralPath $amKok2 -Directory -ErrorAction SilentlyContinue)) {
            $amMd2 = Join-Path $amD2.FullName 'memory'
            if (-not (Test-Path -LiteralPath $amMd2 -PathType Container)) { continue }
            foreach ($an in @(Get-ChildItem -LiteralPath $amMd2 -Filter '*.md' -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'MEMORY.md' })) {
                $ad = $an.BaseName.ToLowerInvariant()
                $ayni = $vaultAd.ContainsKey($ad)
                if (-not $ayni -and $kuralMetin) {
                    $ham2 = ''; try { $ham2 = [IO.File]::ReadAllText($an.FullName) } catch { }
                    $dm = [regex]::Match($ham2, '(?m)^description:\s*(.+)$')
                    if ($dm.Success) {
                        $d = $dm.Groups[1].Value.Trim().Trim('"').ToLowerInvariant()
                        if ($d.Length -ge 20 -and $kuralMetin.Contains($d)) { $ayni = $true }
                    }
                }
                if ($ayni) { $cak.Add("$($amD2.Name)/$($an.Name)") }
            }
        }
        Add-Row 'auto-memory cakismasi' ($cak.Count -eq 0) `
            $(if ($cak.Count -eq 0) { 'auto-memory notlari vault kural/kavramlariyla cakismiyor' } else { "$($cak.Count) auto-memory notu vault'ta da var: $((@($cak | Select-Object -First 3)) -join ', ')" }) `
            'celiskide vault kazanir: auto-memory notunu sil ya da vault notuna isaret eden tek satira indir (Claude''un kendi alani, elle)'
    }
} catch {
    Add-Row 'auto-memory cakismasi' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI'
}

# YAZMA SONDASI (2026-10-06, AgentSpace agentMemory 'gercek yazma sondasi'):
# izin/ACL beyani degil, gercek yazim. Motorun her yazimi .state'e ve makine
# bolgesine gider; .state yazilamiyorsa makbuz, kuyruk ve kilitler sessizce duser.
try {
    $ysSw = [Diagnostics.Stopwatch]::StartNew()
    $ysF = Join-Path $p.ScrState ('doktor-sonda-' + [guid]::NewGuid().ToString('N') + '.tmp')
    Write-BeyinText -Path $ysF -Text 'sonda'
    $ysGeri = [IO.File]::ReadAllText($ysF)
    [IO.File]::Delete($ysF)
    $ysSw.Stop()
    Add-Row 'yazma sondasi' ($ysGeri -eq 'sonda') ".state yaz-oku-sil $([int]$ysSw.ElapsedMilliseconds) ms" 'motor\scripts\.state klasorunun izinlerini ve disk alanini kontrol et'
} catch {
    Add-Row 'yazma sondasi' $false ".state yazilamadi: $($_.Exception.Message)" 'motor\scripts\.state klasorunun izinlerini ve disk alanini kontrol et'
}

# LAUNCHER IZI - kancanin vault'a HIC ULASAMADIGI durumlar.
# Launcher, kayitli vault yolu erisilemezse ya da kanca betigi yoksa
# ~\.beyin\launcher-hata.log dosyasina tek satir dusuyor (vault'a yazamaz,
# cunku sorun tam olarak vault'a ulasamamasi). O dosyayi OKUYAN bir goz
# olmazsa iz birakmak hicbir sey degistirmez - bu satir o goz.
#
# Kill switch (BEYIN_VAULT var olmayan bir yola ayarli) iz BIRAKMAZ, yani
# motoru bilerek susturan kullanici burada kirmizi gormez.
$lncLog = Join-Path $env:USERPROFILE '.beyin\launcher-hata.log'
$lncSatir = @()
$lncSon = ''
if (Test-Path -LiteralPath $lncLog) {
    try {
        $lncHam = @(Get-Content -LiteralPath $lncLog -Encoding UTF8 -ErrorAction Stop | Where-Object { $_.Trim() })
        # Yalniz son 7 gun: eski bir ariza cozulduyse kalici kirmizi olmasin.
        $lncEsik = (Get-Date).AddDays(-7)
        foreach ($ln in $lncHam) {
            $m = [regex]::Match([string]$ln, '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})')
            if (-not $m.Success) { continue }
            $t = [datetime]::MinValue
            if ([datetime]::TryParseExact($m.Groups[1].Value, 'yyyy-MM-dd HH:mm:ss',
                    [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$t)) {
                if ($t -ge $lncEsik) { $lncSatir += $ln }
            }
        }
        if ($lncSatir.Count) { $lncSon = [string]$lncSatir[-1] }
    } catch {
        # Dosya okunamadi: "temiz" demek YANLIS olur, bunu soyle.
        $lncSon = "log okunamadi: $($_.Exception.Message)"
        $lncSatir = @($lncSon)
    }
}
Add-Row 'launcher izi' ($lncSatir.Count -eq 0) `
    $(if ($lncSatir.Count) { "$($lncSatir.Count) kayit (7 gun) · son: $lncSon" } else { 'kayit yok (kancalar vault''a ulasiyor)' }) `
    'Launcher kancayi calistiramadi: kayitli vault yolu erisilemiyor (harici/ag disk bagli degil, klasor tasindi) ya da kanca betigi eksik. O oturumlar HAFIZASIZ acildi. Yolu dogrula: beyin nerede  ·  vault tasindiysa: beyin kur  ·  duzelince dosyayi sil: %USERPROFILE%\.beyin\launcher-hata.log'

$vsj = Join-Path $Vault '.claude\settings.json'
Add-Row 'cift tetiklenme' (-not (Test-Path -LiteralPath $vsj)) `
    $(if (Test-Path -LiteralPath $vsj) { 'vault settings.json VAR: kancalar 2 kez calisir' } else { 'vault settings.json yok (dogru)' }) `
    'vault .claude/settings.json dosyasini sil'

# ============================================================================
# KURATORLU HAFIZA
# ============================================================================
foreach ($m in @('current-context.md','active-threads.md','rules.md','profile.md','decisions.md','session-index.md')) {
    $f = Join-Path $p.Memory $m
    $ok = Test-Path -LiteralPath $f
    $detay = 'yok'
    if ($ok) {
        $d = (Get-Item -LiteralPath $f).LastWriteTime
        $detay = "$($d.ToString('yyyy-MM-dd')) ($([int]((Get-Date) - $d).TotalDays) gun once)"
    }
    Add-Row "80-memory/$m" $ok $detay 'eksikse ONIZLEME ile olustur'
}

# ============================================================================
# MAKINE BOLGELERI
# ============================================================================
$dayFiles = @(Get-ChildItem -LiteralPath $p.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue |
              Where-Object { $_.Name -cmatch '^\d{4}-\d{2}-\d{2}\.md$' })
# Kavram SAYISI yalniz concepts altindan; TARAMA kapsami tum 86-compiled.
# index.md / log.md / son-durum.md model uretimi metin tasiyor ve son-durum
# gunluk log bloklarinin TAM GOVDESINI kopyaliyor - sir/mutlak yol taramasinin
# disinda kalmalari kor nokta idi.
$conFiles = @(Get-ChildItem -LiteralPath (Join-Path $p.Compiled 'concepts') -Filter '*.md' -File -ErrorAction SilentlyContinue)
$scanFiles = @(Get-ChildItem -LiteralPath $p.Compiled -Recurse -Filter '*.md' -File -ErrorAction SilentlyContinue) +
             @(Get-ChildItem -LiteralPath $p.Memory -Filter '*.md' -File -ErrorAction SilentlyContinue) +
             @(Get-ChildItem -LiteralPath (Join-Path $Vault '90-archive') -Recurse -Filter '*.md' -File -ErrorAction SilentlyContinue)
Add-Row '85-daylogs' $true "$($dayFiles.Count) gunluk log"
Add-Row '86-compiled' $true "$($conFiles.Count) kavram notu"

# En eski gunluk log yasi -> arsivleme onerisi
if ($dayFiles.Count -gt 0) {
    $oldest = ($dayFiles | Sort-Object Name | Select-Object -First 1)
    $age = 0
    try { $age = [int]((Get-Date).Date - [datetime]::ParseExact($oldest.BaseName, 'yyyy-MM-dd', $null)).TotalDays } catch { }
    $eskiler = @($dayFiles | Where-Object {
        try { ((Get-Date).Date - [datetime]::ParseExact($_.BaseName, 'yyyy-MM-dd', $null)).TotalDays -gt 90 } catch { $false }  # yalniz tarih: arsivle.ps1 ile ayni sinir
    })
    Add-Row 'daylog yasi' ($eskiler.Count -eq 0) `
        "en eski: $($oldest.BaseName) ($age gun), 90 gunu gecen: $($eskiler.Count)" `
        $(if ($eskiler.Count) { 'arsivle.ps1 (kuru calisma) ile gozden gecir' } else { '' })
}

$pending = @(Get-BeyinPendingDaylogs -Paths $p)
Add-Row 'derleme kuyrugu' ($pending.Count -le 7) `
    "$($pending.Count) bekleyen log$(if ($pending.Count) { ': ' + (($pending | Select-Object -ExpandProperty BaseName) -join ', ') })" `
    $(if ($pending.Count -gt 7) { 'compile.ps1 -Force ile elle derle' } else { '' })

# DENEME TAVANI - tavana carpip 'final' sayilan gunler SESSIZ kalmamali:
# o gunun icerigi bir daha derlemeye girmeyecek, kullanici bilmeli.
$sd = Get-BeyinSeenDetail -Paths $p
$tavanaCarpan = @($sd.GetEnumerator() | Where-Object { $_.Value.Attempts -ge $script:BeyinMaxCompileAttempts } |
                  ForEach-Object { "$($_.Key) ($($_.Value.Attempts)x)" })
Add-Row 'derleme deneme tavani' ($tavanaCarpan.Count -eq 0) `
    "$($tavanaCarpan.Count) gun tavana carpti$(if ($tavanaCarpan.Count) { ': ' + ($tavanaCarpan -join ', ') })" `
    $(if ($tavanaCarpan.Count) { 'bu gunler artik derlenmeyecek; compile.ps1 -Force ile elle dene' } else { '' })

# ============================================================================
# BUTUNLUK  ("yazildi" denen blok gercekten dosyada mi)
# ----------------------------------------------------------------------------
# Bu kontrol denetimde bulunan kor noktayi kapatir: engine.log 8 kez
# "flush: yazildi" derken dosyada 0 blok vardi ve doktor "saglikli" diyordu.
# ============================================================================
$today = Get-BeyinToday
$todayLog = Join-Path $p.Daylogs "$today.md"
$blockFile = Join-Path $p.ScrState "blocks-$today.txt"
$expected = 0
if (Test-Path -LiteralPath $blockFile) {
    $raw = (Get-Content -LiteralPath $blockFile -Raw); if ($raw) { [int]::TryParse($raw.Trim(), [ref]$expected) | Out-Null }
}
$actual = 0
if (Test-Path -LiteralPath $todayLog) {
    $actual = ([regex]::Matches((Get-Content -LiteralPath $todayLog -Raw -Encoding UTF8), '(?m)^### Oturum')).Count
}
Add-Row 'gunluk log butunlugu' ($actual -ge $expected) `
    "bugun yazildi denen: $expected, dosyada bulunan: $actual" `
    $(if ($actual -lt $expected) { 'blok kaybi var: dosya elle silinmis olabilir veya yazma basarisiz' } else { '' })

# Ayni butunluk kontrolu GECMIS gunler icin.
#
# NEDEN ("zamanlanmis is calisiyor ama bos donuyor" sinifindan bir ders):
#   Yukaridaki kontrol yalnizca BUGUNE bakiyordu. Blok kaybi dun olduysa bugun
#   expected=actual oldugu icin doktor "saglikli" diyordu ve kayip kalici olarak
#   fark edilmeden kaliyordu. Kaybin fark edilme suresi, kaybin oldugu gunun
#   bitmesiyle sonsuza gidiyordu.
#
# Bu kontrol yeni bir alarm SINIFI getirmez, mevcut degismezi geriye tasir:
# motor o gun hic calismadiysa iddia da bulunan da 0'dir ve satir yesil kalir.
# Yani vault'a birkac gun girilmemesi gurultu uretmez.
$gecmisKayip = @()
foreach ($bf in @(Get-ChildItem -LiteralPath $p.ScrState -Filter 'blocks-*.txt' -File -ErrorAction SilentlyContinue)) {
    $gun = $bf.BaseName -replace '^blocks-', ''
    if ($gun -eq $today) { continue }                      # bugun yukarida olculdu
    if ($gun -cnotmatch '^\d{4}-\d{2}-\d{2}$') { continue }

    $bek = 0
    try {
        $raw = (Get-Content -LiteralPath $bf.FullName -Raw)
        if ($raw) { [int]::TryParse($raw.Trim(), [ref]$bek) | Out-Null }
    } catch { }
    if ($bek -le 0) { continue }

    $gLog = Join-Path $p.Daylogs "$gun.md"
    if (-not (Test-Path -LiteralPath $gLog)) {
        # Arsivlenmis olabilir; yoklugu tek basina kayip sayilmaz.
        continue
    }
    $bul = 0
    try { $bul = ([regex]::Matches((Get-Content -LiteralPath $gLog -Raw -Encoding UTF8), '(?m)^### Oturum')).Count } catch { }
    if ($bul -lt $bek) { $gecmisKayip += "$gun ($bul/$bek)" }
}
Add-Row 'gunluk log butunlugu (gecmis)' ($gecmisKayip.Count -eq 0) `
    "$($gecmisKayip.Count) gunde blok kaybi$(if ($gecmisKayip.Count) { ': ' + ($gecmisKayip -join ', ') })" `
    $(if ($gecmisKayip.Count) { 'o gunun logu elle duzenlenmis/silinmis olabilir; gecmis-toparla.ps1 ile gozden gecir' } else { '' })

# ============================================================================
# IS KUYRUGU ve WATERMARK
# ============================================================================
$q = @(Get-ChildItem -LiteralPath $p.Queue -Filter '*.json' -File -ErrorAction SilentlyContinue)
Add-Row 'is kuyrugu' ($q.Count -le 5) "$($q.Count) bekleyen flush isi" `
    $(if ($q.Count -gt 5) { 'butce/slot tavani surekli doluyor olabilir; engine.log''a bak' } else { '' })

$w = @(Get-ChildItem -LiteralPath $p.Marks -Filter '*.json' -File -ErrorAction SilentlyContinue)
$islenmis = 0; $buyukParcaMark = 0; $karantina = @{}; $takili = New-Object System.Collections.Generic.List[string]
foreach ($mf in $w) {
    try { $mo = Get-Content -LiteralPath $mf.FullName -Raw -Encoding UTF8 | ConvertFrom-Json } catch { continue }
    $ln = if ($mo.PSObject.Properties['lines']) { [int]$mo.lines } else { 0 }
    if ($ln -gt 0) { $islenmis++; continue }
    $rn = if ($mo.PSObject.Properties['reason']) { [string]$mo.reason } else { 'bilinmiyor' }
    # Tavan ustu dosyanin BAYT isareti: 'lines' 0 ama islenmis. Ayri kova.
    if ($rn -eq 'buyuk-parca') { $buyukParcaMark++; continue }
    $sk = if ($mo.PSObject.Properties['skips']) { [int]$mo.skips } else { 0 }
    if ($sk -le 0) { continue }
    if (-not $karantina.ContainsKey($rn)) { $karantina[$rn] = 0 }
    $karantina[$rn]++
    # 5+ kez denenmis ve hala ozetlenememis: dosya buyuyor ama ozetlenemiyor.
    # Bu bir hata isaretidir, karantinanin normal isleyisi degil.
    #
    # ISTISNA: 'cok-kisa' bir ARIZA DEGIL, tasarlanmis sonuctur.
    #   flush.ps1 4 turdan kisa konusmayi ozetlemez ve Test-BeyinShouldRetry
    #   dosya BUYUMEDIKCE tekrar denemez. Kullanici bir oturumda uc kez kisa
    #   sey yazip biraktiysa dosya birkac kez buyur, her seferinde hala kisadir
    #   ve sayac artar. Bunu 'cikis-kodu'/'bos-yanit' gibi gercek motor
    #   arizalariyla ayni kefeye koymak doktoru kalici kirmiziya cakiyor -
    #   ve surekli kirmizi bir gosterge, okunmayan bir gostergedir.
    #
    # AMA korlemesine muaf tutmak gercek bir bugu gizlerdi: transkript
    # ayristiricisi bozulup buyuk bir dosyaya "0 tur" derse o da 'cok-kisa'
    # olarak kaydedilir. Ayirt edici olcut BOYUT DEGIL, HAM SATIR SAYISIDIR.
    #   olculdu 2026-08-30: 134,7 KB'lik bir dosya yalnizca 14 ham satir ve
    #   3 tur icieriyordu (birkac dev mesaj) -> 'cok-kisa' DOGRU siniflandirma.
    #   Ayni gun 1,8 MB / 724 satirlik dosyadan ayristirici 141 tur cikardi.
    # Yani cok satirli bir dosya hala "cok kisa" gorunuyorsa ayristirma
    # suphelidir ve BILDIRILIR. Karantinadaki 8 dosyanin en yuksegi 29 satir.
    if ($sk -ge 5) {
        $bildir = $true
        if ($rn -like 'buyuk-*') { $bildir = $false }   # tavan ustu: 'yeni bayt yok' ariza degil
        # Codex makine thread'leri (subagent, onboarding_checklist, guardian...) TASARIM GEREGI
        # ozetlenmez; her SessionEnd tetiginde tekrar denenip sayac artar. Takili degil, filtre.
        if ($rn -like 'codex-makine-thread-*') { $bildir = $false }
        if ($rn -eq 'cok-kisa') {
            $bildir = $false
            $tp = [string]$mo.path
            # TAVAN USTU dosyada satir sayma YOK: Get-Content 1 GB'lik rollout'u
            # dakikalarca kilitler (olculdu). Buyuk dosya bayt penceresiyle
            # okunur; 'cok-kisa' orada 'pencerede tur yok' demektir, ayristirma
            # suphesi degil.
            if ($tp -and (Test-Path -LiteralPath $tp) -and
                ((Get-Item -LiteralPath $tp).Length -le ((Get-BeyinMaxTranscriptMB) * 1MB))) {
                try {
                    $hamSatir = (Get-Content -LiteralPath $tp -ErrorAction Stop | Measure-Object -Line).Lines
                    if ($hamSatir -ge 40) {
                        $bildir = $true
                        $rn = "cok-kisa/AYRISTIRMA-SUPHELI-$hamSatir-satir"
                    }
                } catch { }
            }
        }
        if ($bildir) { $takili.Add("$(Split-Path -Leaf ([string]$mo.path)) (${sk}x $rn)") }
    }
}
Add-Row 'watermark' $true "$islenmis transkript ozetlenmis (tekrar ozetleme korumasi)$(if ($buyukParcaMark) { ", $buyukParcaMark tavan ustu bayt isaretli" })"

# KARANTINA - sessiz filtre sessiz kayiptir: sebebiyle birlikte gorunur olmali.
$kSay = ($karantina.Values | Measure-Object -Sum).Sum
if (-not $kSay) { $kSay = 0 }
Add-Row 'karantina' ($takili.Count -eq 0) `
    "$kSay transkript karantinada$(if ($karantina.Count) { ' -> ' + (($karantina.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ') })" `
    $(if ($takili.Count) { "5+ kez denenip hala ozetlenemeyen: $($takili -join '; ') - engine.log'a bak" } else { '' })

# OZETLENEMEDEN BIRAKILAN (1.16.7): 3 denemede tukenen is, 5 baslatmada bitmeyen is ve bozuk kuyruk kaydi sessiz kayip olmasin.
# Dokumu diskte olmayan kurtarilamaz: kirmizi yapmaz, yalniz sayisi yazilir.
$vazHepsi = @(Get-BeyinVazgecilen -Paths $p); $vaz = @($vazHepsi | Where-Object { $_.Diskte })
$bozukK = @(Get-ChildItem -LiteralPath $p.Queue -Filter '*.bozuk' -File -ErrorAction SilentlyContinue | Where-Object { $_.CreationTime -gt (Get-Date).AddDays(-7) -or $_.LastWriteTime -gt (Get-Date).AddDays(-7) }).Count
$birakK = @(Read-BeyinMakbuz -Paths $p -Gun 7 | Where-Object { $_.outcome -eq 'KUYRUK_BIRAKILDI' }).Count
Add-Row 'ozetlenemeden birakilan' (($vaz.Count + $bozukK + $birakK) -eq 0) `
    "$($vaz.Count) oturum (30 gun), $birakK bitmeyen is (7 gun), $bozukK bozuk kuyruk kaydi (7 gun)$(if ($vazHepsi.Count -gt $vaz.Count) { ", dokumu silinmis $($vazHepsi.Count - $vaz.Count)" })$(if ($vaz.Count) { ': ' + (@($vaz | Select-Object -First 5 | ForEach-Object { "$(Split-Path -Leaf $_.Yol) ($($_.Sebep))" }) -join ', ') })" `
    $(if ($vaz.Count + $bozukK + $birakK) { "dokum hala diskteyse: gecmis-toparla.ps1; ayrinti engine.log" } else { '' })

$sv = Test-BeyinStateCompatible -Paths $p
$claimSay = @(Get-ChildItem -LiteralPath $p.Claims -Filter '*.lock' -File -ErrorAction SilentlyContinue).Count
Add-Row 'durum surumu' $sv.Ok `
    "motor v$(Get-BeyinVersion -Vault $Vault), $($sv.Checked) durum dosyasi + $claimSay claim kilidi kontrol edildi$(if ($sv.Mismatched.Count) { ", uyumsuz: $($sv.Mismatched -join ', ')" })" `
    $(if (-not $sv.Ok) { 'daha yeni bir motor surumu bu durumu yazmis olabilir; .state icerigini gozden gecir' } else { '' })

# Makine bolgesindeki degisiklikler commit edilmemis mi (geri alinabilirlik)
try {
    $gitResult = Invoke-BeyinGit -Vault $Vault -ArgumentList @('status','--porcelain','--','85-daylogs','86-compiled') -TimeoutSeconds 15
    if ($gitResult.TimedOut) { Add-Row 'makine bolgesi git' $false 'git zaman asimi (15sn)' 'git islemi zaman asiminda sonlandi; yeniden dene veya depo durumunu incele.' }
    else {
        $dirty = @($gitResult.Out -split "`r?`n" | Where-Object { $_ })
        Add-Row 'makine bolgesi git' ($gitResult.Ok -and $dirty.Count -le 20) `
            "$(if ($gitResult.Ok) { $dirty.Count } else { 'git hatasi' }) commit edilmemis makine dosyasi" `
            $(if ($dirty.Count -gt 20) { 'motor yazmalari tek kopya; commit atmayi dusun (git ile geri alinabilir olur)' } elseif (-not $gitResult.Ok) { $gitResult.Err } else { '' })
    }
} catch { }

$budgetFile = Join-Path $p.ScrState ("budget-$today.txt")
$used = 0
if (Test-Path -LiteralPath $budgetFile) {
    $raw = (Get-Content -LiteralPath $budgetFile -Raw); if ($raw) { [int]::TryParse($raw.Trim(), [ref]$used) | Out-Null }
}
# TAVAN: flush 50 gorur, compile 60. Satir 60'i esik aliyordu ama sayac
# 50'de DONUYOR (Test-BeyinBudget tavanda artirmadan doner), yani satir
# YAPISAL OLARAK asla kirmizi olamiyordu - flush tamamen kilitliyken bile
# 'OK 50/60' yaziyordu. Belirleyici esik flush tavani.
$fb = Get-BeyinFlushBudget; $cb = Get-BeyinCompileBudget

# KIM YEDI (2026-09-17): kullanici "o kadar oturum kapatmadim, kotam niye
# doldu" diye sordugunda cevabi bulmak icin makbuzlari elle cozumlemek
# gerekti. Cevap satirin KENDISINDE olmali. Bugunun makbuzlarindan butce
# harcayan cagrilar sebebe gore gruplanir; ilk uc kalem basilir.
$butceKim = ''
try {
    $bkSebep = @{}
    foreach ($m in @(Read-DoktorMakbuz -Gun 1)) {
        $bb = 0
        try { $bb = [int]$m.budget } catch { }
        if ($bb -le 0) { continue }
        $r = [string]$m.reason
        if (-not $r) { $r = [string]$m.script }
        if (-not $r) { $r = '?' }
        if (-not $bkSebep.ContainsKey($r)) { $bkSebep[$r] = 0 }
        $bkSebep[$r] = [int]$bkSebep[$r] + $bb
    }
    $bkSira = @($bkSebep.GetEnumerator() | Sort-Object -Property Value -Descending | Select-Object -First 3)
    if ($bkSira.Count -gt 0) {
        $butceKim = ' - en cok: ' + (($bkSira | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ')
    }
} catch { }

$ertNot = ''
try { $ert = Test-BeyinLimitErtele -Paths $p; if ($ert.Aktif) { $ertNot = " · ERTELE: model limiti, $($ert.Until.ToString('HH:mm'))'e kadar ($($ert.Kaynak))" } } catch { }
Add-Row 'gunluk butce' ($used -lt $fb) "$used / $fb flush tavani (derleyici rezervi $cb)$butceKim$ertNot" `
    $(if ($used -ge $fb) { "flush tavani DOLU: yeni oturum ozeti uretilmiyor, isler KUYRUGA aliniyor (kayip yok). Gece yarisi sifirlanir. 'pre-compact' kalemi buyukse sebep uzun oturumlarin otomatik sikismasidir - oturum basina pay zaten sinirli; tavani yukseltmek icin: beyin ayar BEYIN_FLUSH_BUTCE <sayi>" } else { '' })

# ============================================================================
# ES ZAMANLILIK
# ============================================================================
$sessFiles = @(Get-ChildItem -LiteralPath $p.Sessions -Filter '*.json' -File -ErrorAction SilentlyContinue)

# ESIK MOTORDAN GENIS OLMALI.
#
# Motor (Clear-BeyinStaleSessions) 3 gunden eski dosyalari SessionStart'ta
# siler. Doktor da 3 gun kullaninca, son oturumdan sonra bayatlamis dosyalari
# "SORUN" diye bildiriyordu - oysa bir sonraki oturum onlari zaten silecekti.
#
# Olculdu 2026-08-30: 12 dosya "bayat" isaretlendi; hepsi motorun esigini yeni
# gecmisti ve silme mekanizmasi calisiyordu (elle dogrulandi).
#
# Bir izleyici NORMAL GECIKMEYE degil, BASARISIZLIGA alarm vermeli. 4 gun,
# motorun en az bir temizlik firsatini kacirdigini gosterir - asil bildirmek
# istedigimiz sey bu.
$engineDays = Get-BeyinSessionStaleDays   # motorla AYNI kaynak (14); doktor 3 sanip 25 dosyayi yanlis bildiriyordu
$stale = @($sessFiles | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-($engineDays + 1)) })
$bekleyen = @($sessFiles | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$engineDays) }).Count - $stale.Count
$detay = "$($sessFiles.Count) acik/yarim oturum, $($stale.Count) bayat"
if ($bekleyen -gt 0) { $detay += " ($bekleyen tanesi sonraki oturumda silinecek)" }
Add-Row 'oturum durumu' ($stale.Count -eq 0) $detay `
    'Bayat oturum durumu, motorun en az bir temizlik firsatini kacirdigini gosterir (esik: Get-BeyinSessionStaleDays + 1 gun). Kancalar calisiyor mu: beyin doktor -> ''ajan esligi''. Temizlik bir sonraki oturum acilisinda kendiliginden kosar; surerse dosyalari elle sil: <vault>\motor\hooks\.state\sessions'

$reflects = @(Get-ChildItem -LiteralPath $p.Reflect -Filter '*.txt' -File -ErrorAction SilentlyContinue)
Add-Row 'yansima kuyrugu' ($reflects.Count -le 10) "$($reflects.Count) bekleyen yansima isareti" `
    'Yansima isaretleri birikiyor: oturum sonunda hafiza guncellemesi onerildi ama hic yazilmadi. Kuratorlu bolge senin sorumlulugunda - 80-memory/current-context.md ve active-threads.md guncelle, sonra <vault>\motor\scripts\.state\reflect altindaki isaretleri sil.'

# ============================================================================
# GUVENLIK
# ============================================================================
$leakFiles = New-Object System.Collections.Generic.List[string]
$desenDusen = 0
$sirHedef = @($dayFiles + $scanFiles) | Where-Object { $_ }
# -Ozet'te yalniz SON 7 GUNUN GUNLUK LOGLARI + 80-memory (olculdu: 972 dosya
# 10,9 sn; "son 7 gunde degisen" suzgeci ise ise yaramadi - gece 'bagla' her
# kavram notunun '## Ilgili notlar' bolumunu yeniden yazdigi icin 86-compiled
# her gun 'yeni' gorunuyor, 6,3 sn). Sizinti motora gunluk logdan girer;
# kavram notlari o loglardan turetilir. Tam tarama ('beyin doktor') hepsini okur.
$sirNot = ''
if ($Ozet -and $sirHedef.Count -gt 0) {
    $sirEsik = (Get-Date).AddDays(-7)
    $sirHedef = @($dayFiles | Where-Object { $_.LastWriteTime -gt $sirEsik }) +
                @($scanFiles | Where-Object { $_.DirectoryName -eq $p.Memory })
    $sirNot = '; -Ozet: son 7 gunun loglari + 80-memory'
}
$yolHedef = $sirHedef
if (-not (Butce-Var 'sir taramasi')) { $sirHedef = @() }
foreach ($f in $sirHedef) {
    $c = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    if (-not $c) { continue }
    # -Vault GECILIYOR: desen dusmesi engine.log'a yazilsin (lib.ps1 bunu
    # acikca istiyor). $r.Failed de okunuyor: bir desen dusmusse tarama
    # EKSIK yapilmistir, 'temiz' demek FAIL-OPEN olurdu.
    $r = Protect-BeyinSecrets -Text $c -Vault $Vault
    $desenDusen += [int]$r.Failed
    # 2026-10-31: yalniz GERCEK sir kategorileri sayilir. 'kullanici' (C:\Users\<ad> yolundaki Windows kullanici adi) sir
    # degildir, rotasyon gerektirmez; 'mutlak yol' kontrolu onu ayrica bildirir. Eskiden "maskelenmemis sir -> ROTASYONA al"
    # diye yanlis alarm veriyordu.
    $katOnce = @{}; foreach ($m in [regex]::Matches($c, '\[REDAKTE:([a-z\-]+)\]', $script:BeyinRxCI)) { $katOnce[$m.Groups[1].Value] = 1 + [int]$katOnce[$m.Groups[1].Value] }
    $katSonra = @{}; foreach ($m in [regex]::Matches([string]$r.Text, '\[REDAKTE:([a-z\-]+)\]', $script:BeyinRxCI)) { $katSonra[$m.Groups[1].Value] = 1 + [int]$katSonra[$m.Groups[1].Value] }
    $yeniKat = @($katSonra.Keys | Where-Object { $_ -ne 'kullanici' -and [int]$katSonra[$_] -gt [int]$katOnce[$_] })
    if ($yeniKat.Count) { $leakFiles.Add("$($f.Name) ($($yeniKat -join ','))") }
}
if ($script:DoktorAtlanan -notcontains 'sir taramasi') {
Add-Row 'sir taramasi' (($leakFiles.Count -eq 0) -and ($desenDusen -eq 0)) `
    $(if ($leakFiles.Count) { "$($leakFiles.Count) dosyada maskelenmemis sir: $($leakFiles -join ', ')" }
      elseif ($desenDusen -gt 0) { "$($sirHedef.Count) dosya tarandi AMA $desenDusen desen uygulanamadi - tarama EKSIK" }
      else { "$($sirHedef.Count) dosya tarandi (gunluk log + 86-compiled + 80-memory + 90-archive$sirNot), temiz" }) `
    'sizan degeri ROTASYONA al; dosyayi temizlemek yetmez, git gecmisine girmis olabilir'
}

# Mutlak yol sizintisi
$pathLeak = @()
# Desen ILERI egik cizgiyi de kapsar: ajanlar Git Bash / Node baglaminda
# 'C:/Users/...' yaziyor ve eski desen bunu goremiyordu (85-daylogs'ta
# commit edilmis gercek ornek bulundu). /home/<kullanici>/ da eklendi.
$yolRx = '(?:[A-Za-z]:[\\/]Users[\\/][^\\/\s]+[\\/]|/(?:home|Users)/[^/\s]+/)'
# Ayni dosya kumesi sir taramasiyla paylasilir (-Ozet'te daraltilmis; olculdu 2,4 sn).
foreach ($f in @($yolHedef) | Where-Object { $_ }) {
    $c = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    if ($c -and [regex]::IsMatch($c, $yolRx)) { $pathLeak += $f.BaseName }
}
$pathLeak = @($pathLeak | Sort-Object -Unique)
Add-Row 'mutlak yol' ($pathLeak.Count -eq 0) `
    $(if ($pathLeak.Count) { "$($pathLeak.Count) dosyada tam kullanici yolu var: $(($pathLeak | Select-Object -First 6) -join ', ')" } else { 'makine bolgesi ve 80-memory temiz' }) `
    'motor artik yalniz yaprak ad yaziyor; eski kayitlar elle temizlenebilir'

$injFiles = @()
foreach ($f in $dayFiles) {
    $c = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    if ($c -and (Test-BeyinMatch -Text $c -Pattern 'UYARI - supheli talimat metni')) { $injFiles += $f.BaseName }
}
# Gozden gecirilmis gunler (2026-10-12): satir eskiden bir kez uyari dusen gun icin
# KALICI kirmizi kaliyordu (yanlis pozitif bile olsa kapatma yolu yoktu). Inceleyen
# gunu .state\injection-gozden-gecirildi.txt dosyasina bir satir (yyyy-MM-dd) yazar.
$injKabul = Join-Path $p.ScrState 'injection-gozden-gecirildi.txt'
$injGecilen = @()
if (Test-Path -LiteralPath $injKabul) {
    $injGecilen = @(Get-Content -LiteralPath $injKabul -Encoding UTF8 | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -match '^\d{4}-\d{2}-\d{2}' } | ForEach-Object { $_.Substring(0, 10) })
}
$injAcik = @($injFiles | Where-Object { $injGecilen -notcontains $_ })
$injGecildiSay = $injFiles.Count - $injAcik.Count
Add-Row 'injection uyarisi' ($injAcik.Count -eq 0) `
    $(if ($injAcik.Count) { "$($injAcik.Count) gozden gecirilmemis gunde uyari: $($injAcik -join ', ')" + $(if ($injGecildiSay) { " (+$injGecildiSay gozden gecirildi)" } else { '' }) }
      elseif ($injGecildiSay) { "uyari yok ($injGecildiSay gun gozden gecirildi)" } else { 'uyari yok' }) `
    "o gunlerin loglarini gozden gecir; yanlis pozitifse gunu $injKabul dosyasina ekle"

# ============================================================================
# MOTOR LOGU  (basarisizlik gorunur olsun)
# ============================================================================
$eng = Join-Path $p.ScrState 'engine.log'
# NEDEN (2026-09-16 denetim): engine.log burada BIR KEZ ve TAMAMEN yuklenir
# (dondurulmus engine.1.log ile birlikte); hem 'motor logu' satiri hem asagidaki
# kayip kapilari sayimlari ayni diziyi kullanir. Eskiden yukleme kayip kapilari
# bolumundeydi ve bu satir yalniz -Tail 60'a bakabiliyordu: motor dakikada 5-6
# satir yazdigi icin 60 satir ~10 dakikaydi (olculdu: 21:50 -> 22:00); 21:40'taki
# bir basarisizlik 21:55'te coktan pencere disindaydi.
# DONEN LOG: Write-BeyinLog 1 MB'de engine.log -> engine.1.log'a donduruyor.
# 7 gunluk sayimlar iki dosyayi birlikte okumali, yoksa dondurmenin hemen
# ardindaki ilk kosuda her sayim sifir gorunup YESIL raporlanir.
# BAYT TAVANI (2026-09-17, kosarak olculdu). Eskiden iki log dosyasi da
# TAMAMEN yukleniyordu, boyut kapisi yoktu. Olculen sureler (taban 10 sn):
#   1 MB NUL dolu   -> 116 sn
#   10 MB NUL dolu  -> 300 sn ustu (oldurulmus)
#   100 MB NUL dolu -> 421 sn ustu (oldurulmus)
#   50 MB normal satir -> 200 sn ustu (oldurulmus)
# Bekleme boyunca TEK SATIR cikti yoktu: kullanici donmus bir terminal
# goruyor, iptalden baska sinyali yok. 'beyin durum' en sik kullanilan komut;
# asilmasi motorun tanisini tamamen erisilemez kiliyor.
#
# Tum analizler 'son 24 saat' / 'son 7 gun' penceresinde calisiyor, yani eski
# satirlar hicbir hesaba girmiyor: son N bayti okumak yeterli. Kirpma
# OLDUGUNDA soylenir - sessiz kirpma, sessiz asilmadan daha az kotu degil.
#
# Write-BeyinLog 1 MB'de donduruyor ama (a) ancak BIR SONRAKI yazimda,
# (b) dosya kilitliyse kirpmaya dusuyor; cokmeyle NUL dolu kalmis bir log tam
# da en yavas haldir. Bu yuzden tavan burada, OKUMA tarafinda.
$LOG_TAVAN_BAYT = 4MB
$engKirpma = New-Object System.Collections.Generic.List[string]

function Read-DoktorLogKuyruk {
    # Dosyanin SON $LOG_TAVAN_BAYT baytini satir dizisi olarak dondurur.
    # Tavanin altindaysa tamami okunur (eski davranis aynen korunur).
    param([string]$Yol, [string]$Ad)
    if (-not (Test-Path -LiteralPath $Yol -PathType Leaf)) { return @() }
    try {
        $bilgi = Get-Item -LiteralPath $Yol -ErrorAction Stop
        if ($bilgi.Length -le $LOG_TAVAN_BAYT) {
            return @(Get-Content -LiteralPath $Yol -Encoding UTF8 -ErrorAction SilentlyContinue)
        }
        $atlanan = $bilgi.Length - $LOG_TAVAN_BAYT
        $script:engKirpma.Add("$Ad $([math]::Round($bilgi.Length / 1MB, 1)) MB (son $([math]::Round($LOG_TAVAN_BAYT / 1MB, 0)) MB okundu)")
        $metin = ''
        $fs = [System.IO.File]::Open($Yol, 'Open', 'Read', 'ReadWrite')
        try {
            [void]$fs.Seek($atlanan, [System.IO.SeekOrigin]::Begin)
            $buf = New-Object byte[] $LOG_TAVAN_BAYT
            $okunan = $fs.Read($buf, 0, $buf.Length)
            $metin = [System.Text.Encoding]::UTF8.GetString($buf, 0, $okunan)
        } finally { $fs.Close(); $fs.Dispose() }
        # Ilk satir yarim olabilir (bayt ortasindan basladik) - at.
        $satirlar = @($metin -split "`r?`n")
        if ($satirlar.Count -gt 1) { $satirlar = @($satirlar | Select-Object -Skip 1) }

        # SATIR UZUNLUGU TAVANI (2026-09-17, izole olcumle bulundu).
        # Bayt tavani TEK BASINA YETMEDI. Olculen:
        #   bu fonksiyonun kendisi      : 108 ms okuma + 275 ms split (hizli)
        #   doktor, log dosyasi YOK     : 6 sn
        #   doktor, 20 MB NUL log VAR   : 553 sn
        # Sebep: NUL dolu bir dosyada satir ayirici HIC yok; son 4 MB tek bir
        # 4.194.304 karakterlik "satir" olarak donuyor ve bu dev dizge $engAll
        # uzerinde calisan 11 ayri yerde tekrar tekrar regex'ten geciyor.
        # Gercek bir motor log satiri 200-400 karakter; bu tavani asan sey log
        # satiri DEGILDIR.
        $SATIR_TAVAN = 2000
        if (@($satirlar).Count -le 1 -and $metin.Length -gt $SATIR_TAVAN) {
            # Pencerede hic satir ayirici yok -> dosya bozuk (cokmeyle NUL
            # dolmus olabilir). Taramak anlamsiz; SOYLE ve bos don.
            $script:engKirpma.Add("$Ad satir ayirici icermiyor ($([math]::Round($metin.Length / 1MB, 1)) MB tek blok) - bozuk log, taranmadi")
            return @()
        }
        $uzunSay = 0
        $kirpik = New-Object System.Collections.Generic.List[string]
        foreach ($sl in $satirlar) {
            if ($null -eq $sl) { continue }
            if ($sl.Length -gt $SATIR_TAVAN) { $uzunSay++; $kirpik.Add($sl.Substring(0, $SATIR_TAVAN)) }
            else { $kirpik.Add($sl) }
        }
        if ($uzunSay -gt 0) { $script:engKirpma.Add("$Ad $uzunSay satir $SATIR_TAVAN karakterde kirpildi") }
        return @($kirpik.ToArray())
    } catch {
        $script:engKirpma.Add("$Ad okunamadi: $($_.Exception.Message)")
        return @()
    }
}

$engAll = @()
$engEski = Join-Path $p.ScrState 'engine.1.log'
$engAll += @(Read-DoktorLogKuyruk -Yol $engEski -Ad 'engine.1.log')
$engAll += @(Read-DoktorLogKuyruk -Yol $eng -Ad 'engine.log')

# LOG BOYUTU AYRI SATIR: kirpma olduysa kullanici BILMELI. Buyuyen bir log hem
# taniyi yavaslatir hem de dondurme mekanizmasinin calismadigini gosterir.
if ($engKirpma.Count -gt 0) {
    Add-Row 'motor log boyutu' $false ($engKirpma -join ' - ') `
        'Log tavani asti; doktor yalniz son bolumu okudu. Write-BeyinLog 1 MB''de dondurur; dondurme calismiyorsa dosya baska bir surec tarafindan tutuluyor olabilir. Kucultmek icin motoru bosta birak, .state icindeki engine.log dosyasini arsivle ya da sil (motor yeniden olusturur).'
}
function Get-DoktorLogSince {
    # engine.log satirlarini tarih damgasina gore suzer (satir basi 'yyyy-MM-dd HH:mm:ss').
    param([string[]]$Lines, [datetime]$Since, [string]$Pattern)
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($l in @($Lines)) {
        if (-not $l -or $l.Length -lt 19) { continue }
        $ts = $null
        try { $ts = [datetime]::ParseExact($l.Substring(0, 19), 'yyyy-MM-dd HH:mm:ss', [cultureinfo]::InvariantCulture) } catch { continue }
        if ($ts -lt $Since) { continue }
        if (Test-BeyinMatch -Text $l -Pattern $Pattern) { $out.Add($l) }
    }
    return $out.ToArray()
}
if (Test-Path -LiteralPath $eng) {
    # ASIL YAVASLIK BURADAYDI (2026-09-17, izole olcumle bulundu).
    # `Get-Content -Tail 60` satir sonu ARAYARAK geriye dogru okur. NUL ile
    # dolmus (cokme sonrasi) bir logda hic satir sonu yoktur, bu yuzden
    # dosyanin TAMAMINI geriye dogru tarar. Olculdu: doktor logsuz 6-7 sn,
    # 20 MB NUL logla 553 sn. Yukaridaki bayt tavani burayi KAPSAMIYORDU -
    # burasi BAGIMSIZ ikinci bir okumaydi ve tavan tek basina ise yaramadi.
    # $engAll zaten tavanli okundu; son 60 satiri oradan almak ayni sonucu
    # verir, ikinci bir tam dosya taramasi yapmaz.
    $tail = @($engAll | Select-Object -Last 60)
    # BUTCE/SLOT DOLMASI BASARISIZLIK DEGIL - tasarlanmis davranistir: is
    # dusurulmuyor, kuyruga aliniyor. Bunlari 'basarisizlik' saymak alarm
    # yorgunlugu yaratir ve kullaniciyi gercek hatalari gormemeye alistirir
    # (bu oturumda ayni desen uc kez cikti). Ayri sayilir, ayri raporlanir.
    # Desen, motorun 'sessiz olamaz' diye ozellikle ekledigi uyarilari da
    # kapsamali: eski uc kelime bunlarin HICBIRINI yakalamiyordu
    # (gunluk log sifir bayta inme nobetcisi, maskeleme dusmesi, isaret
    # yazilamamasi, bozuk isaret dosyasi).
    # NEDEN (2026-09-16 denetim): desen motorun KENDI hata satirlarini yakalamiyordu:
    # session-start/session-end 'toparlama hatasi:' / 'derleyici tetigi hatasi:',
    # flush 'updated tazelemesi hatasi:', zamanli-kos '[zamanlayici] HATA:',
    # '... ATLANDI: kimlik yok', 'bitti: X (kod=N'. engine.log'da 4 gercek
    # 'hatasi:' satiri ve bir 'derle ATLANDI: kimlik yok' satiri vardi; hicbiri
    # bu satiri kirmiziya cevirmemisti. Pencere: son 24 saat (gunde 350-420
    # satir) VE son 60 satir (motor iki gundur susmussa son hata yine gorunsun).
    # Butce/slot satirlari yine basarisizlik degildir (eski 'toparlama hatasi:
    # butce-dolu-atlandi' dahil) - ayri sayilir.
    # NEDEN (2026-09-16 inceleme): '(kod=' alt deseni '-?' ile negatif cocuk kodlarini da
    # yakalar: zamanlayici 3 saat sinirinda oldurdugunde ya da betik cokunce
    # zamanli-kos 'bitti: X (kod=-1073741510' (0xC000013A) yazar; '[1-9]' tek basina
    # eksi isaretinde takilip bu satiri yesil birakiyordu (kod=0 yine haric).
    # Harf siniri: kavram notu adindaki 'basarisizligi' gibi alt dizeler hata sayilmasin (2026-11-30, yanlis kirmizi olculdu).
    # \b DEGIL (2026-12-07): '_' kelime karakteri oldugu icin \b 'GUNCELLE_KUR_BASARISIZ' gibi sonuc kodlarini kaciriyordu.
    $failDesen = '(?<![A-Za-z])BASARISIZ(?![A-Za-z])|bulunamadi|istisna|UYGULANAMADI|YAZILAMADI|MASKELENMEDI|BOZUK|UYARI -|hatasi:|\] HATA:|ATLANDI: kimlik|\(kod=-?[1-9]'
    $fails24   = @(Get-DoktorLogSince -Lines $engAll -Since (Get-Date).AddHours(-24) -Pattern $failDesen)
    $failsSon  = @($tail | Where-Object { Test-BeyinMatch -Text $_ -Pattern $failDesen })
    # NEDEN (2026-09-16 inceleme): gecmis-import her kosuda 'N yazildi, N atlandi, 0 basarisiz, ...'
    # ozet satiri yazar; 'BASARISIZ' buyuk/kucuk harf duyarsiz eslesince sifir hatali bir
    # takeout aktarimi 24 saat pencerede bu satiri bir gun kirmizi tutuyordu (eski 60
    # satirlik kuyrukta ~10 dakikada kayboluyordu). '0 basarisiz' haric tutulur; N>0
    # olan ozet yine sayilir.
    # KOTA/LIMIT ve KIMLIK de haric (2026-09-17): saglayici tavani ya da kapali
    # oturum motor arizasi DEGIL - cagri hizmet almadi, butce iade edildi, is
    # kuyrukta. 'butce doldu' zaten haricti; ayni sinif. Olculdu: gece oturum
    # limiti 8 satir yazdi ve 'motor logu' satirini kirmiziya cevirdi.
    # session-start saglik uyarisi ayni istisnayi kullanir (tek kural, iki yer).
    $fails     = @(@($fails24 + $failsSon) | Where-Object { -not (Test-BeyinMatch -Text $_ -Pattern 'reddedilen\(sir/yazilamadi\)=0\b|butce-dolu|butce doldu|slot yok|\b0 basarisiz\b|KOTA/LIMIT|\[KIMLIK\]|session limit|usage limit|hit your [\w-]*\s?limit') } | Select-Object -Unique)
    $tavan  = @($tail | Where-Object { Test-BeyinMatch -Text $_ -Pattern 'butce doldu|slot yok' })
    $lastFlush = @($tail | Where-Object { Test-BeyinMatch -Text $_ -Pattern 'flush: yazildi' } | Select-Object -Last 1)
    $detay = $(if ($lastFlush.Count) { "son flush: $(($lastFlush[0] -split '  ')[0])" } else { 'son 60 satirda basarili flush yok' })
    if ($tavan.Count) { $detay += " · $($tavan.Count) kez tavan doldu (kuyruga alindi)" }
    $detay += " · log: $eng"
    Add-Row 'motor logu' ($fails.Count -eq 0) $detay `
        $(if ($fails.Count) { "son 24 saatte / son 60 satirda $($fails.Count) basarisizlik: $((($fails | Select-Object -Last 1) -replace '\s+',' '))" } else { '' })
} else {
    Add-Row 'motor logu' $true 'henuz kayit yok (motor hic calismadi)' 'vault icinde bir oturum ac/kapa'
}

# ============================================================================
# KAYIP KAPILARI (2026-09-10) - "doktor yesil" ile "hicbir sey kaybolmuyor"
# ayni sey degil. Dort kor nokta olculdu; her biri ayri satir oldu:
#   1. tavan ustu transkriptin atlanmasi   (305 kez sessizce atlanmisti)
#   2. yetim penceresinden dusen oturumlar  (15 oturum hic ozetlenmemisti)
#   3. Codex SessionEnd'in hic ateslenmemesi (15 gunde 0 blok)
#   4. kuratorlu katmanin makine katmaninin gerisinde kalmasi (10 gun)
# ============================================================================
$sonYedi = (Get-Date).AddDays(-7)
# $engAll (engine.log + dondurulmus engine.1.log) ve Get-DoktorLogSince artik
# yukarida, MOTOR LOGU bolumunde yuklenir/tanimlanir (2026-09-16): 'motor logu'
# satiri da ayni diziyi kullaniyor, log iki kez okunmasin.
# Pencere gercekten 7 gunu kapsiyor mu?
$logIlkTarih = $null
foreach ($l in $engAll) {
    if ($l -and $l.Length -ge 19) {
        try { $logIlkTarih = [datetime]::ParseExact($l.Substring(0,19), 'yyyy-MM-dd HH:mm:ss', [cultureinfo]::InvariantCulture); break } catch { }
    }
}
$pencereEksik = ($logIlkTarih -eq $null) -or ($logIlkTarih -gt (Get-Date).AddDays(-7))
$pencereNot = if ($pencereEksik) { ' [pencere eksik: log dondurulmus]' } else { '' }

# 1) Tavan ustu transkript: atlanan var mi (eski davranis), pencere ozeti kac kez (yeni davranis)
# Pencere: son 24 saat AMA motor (lib.ps1) son degistirildikten sonrasi; duzeltme oncesi
# satirlar bir gun boyunca kirmizi gostermesin (olculdu: yamadan sonra 31 eski satir).
$motorMt = (Get-Item -LiteralPath (Join-Path $Vault 'motor\hooks\lib.ps1')).LastWriteTime
$buyukSince = (Get-Date).AddHours(-24)
if ($motorMt -gt $buyukSince) { $buyukSince = $motorMt }
$buyukAtlanan = @(Get-DoktorLogSince -Lines $engAll -Since $buyukSince -Pattern 'transkript cok buyuk .* atlandi')
$buyukParca   = @(Get-DoktorLogSince -Lines $engAll -Since $sonYedi -Pattern 'flush: buyuk transkript')
Add-Row 'buyuk transkript' ($buyukAtlanan.Count -eq 0) `
    $(if ($buyukAtlanan.Count) { "motor son degistiginden beri $($buyukAtlanan.Count) kez tavan ustu transkript ATLANDI (icerik beyne girmedi)" }
      else { "atlanan yok; bayt-penceresi ozeti: $($buyukParca.Count) kez (7 gun)$pencereNot" }) `
    'flush.ps1 tavan ustu dosyayi Read-BeyinTranscriptTail ile okumali (motor 2.1); eski surum atliyordu'

# 2) Yetim penceresinden dusen, hic ozetlenmemis oturumlar (gecmis-toparla kuru calisma)
$topla = Join-Path $Vault 'motor\scripts\gecmis-toparla.ps1'
$adaySay = -1; $adayDetay = ''
if (Test-Path -LiteralPath $topla) {
    try {
        # NEDEN (2026-09-16 denetim): -EnFazla 10 ile gecmis-toparla on adaylari
        # EnFazla*3 = 30 EN YENI dosyaya kirpiyor ve 'Pencere disi' sayimi bu
        # kirpmadan SONRA yapiliyor; 72 saat disina dusenler tanim geregi en
        # eskiler oldugu icin ilk onlar atiliyordu. Olculdu: -EnFazla 10 ->
        # 'Toplam aday 8 / Pencere disi 0', -EnFazla 1000 -> '37 / 23'; satir
        # 23 oturum kaybolmusken YESIL basiyordu. Bu satir yalniz SAYAR (kuru
        # calisma, -Uygula yok), o yuzden tavan fiilen kaldirildi (+1.3 sn olculdu).
        # Sure butcesi dolduysa tarayici kosmaz; satir asagida ATLANDI olarak
        # zaten eklendi ve ikinci bir satir yazilmaz.
        $tOut = @()
        if (Butce-Var 'yetim adaylari (7 gun)') { $tOut = @(& $topla -Vault $Vault -Gun 7 -EnFazla 1000 2>$null | Out-String -Stream) }
        $toplamAday = -1
        foreach ($l in $tOut) {
            if ($l -match '^Toplam aday\s*:\s*(\d+)') { $toplamAday = [int]$Matches[1] }
            if ($l -match '^Pencere disi\s*:\s*(\d+)') { $adaySay = [int]$Matches[1] }
            if ($l -match '^Atlananlar\s*:\s*(.+)$') { $adayDetay = $Matches[1].Trim() }
        }
        # Yalniz 72 saatlik yetim penceresinin DISINA dusenler kayiptir; icindekileri
        # tarayici zaten toplar (kod incelemesi 2026-09-10, bulgu 4).
        if ($adaySay -lt 0 -and $toplamAday -ge 0) { $adaySay = 0 }
        if ($toplamAday -ge 0) { $adayDetay = "7 gunde toplam aday $toplamAday" + $(if ($adayDetay) { "; elenen: $adayDetay" } else { '' }) }
    } catch { }
}
# TAZE KURULUM ISTISNASI (2026-09-17, olculdu): bu kontrol MAKINEDEKI ajan
# transkriptlerini tarar, vault'un icini degil. Yayin kumesinden yeni kurulmus
# temiz bir vault'ta, kullanicinin aylardir suregelen Claude/Codex oturumlari
# aniden "37 oturum kayboldu" diye kirmizi basiyordu. O oturumlar beyin
# KURULMADAN onceye ait; hicbir zaman ozetlenmeyeceklerdi, yani kayip degil
# ON TARIH. Gunluk log yoksa beyin henuz tek bir sey kaydetmemis demektir.
# Kapi: gunluk log YOK **ve** kurulum yeni. Yalniz "log yok"a bakmak
# yetmiyordu - loglarini arsivlemis eski bir vault'ta gercek kayip
# maskelenebiliyordu (inceleme 2026-09-17, kosarak dogrulandi). Kurulum yasi
# icin .beyin-version'in olusturulma zamani kullanilir; klonlanmis ya da
# kopyalanmis bir vault'ta bu, vault'un BU MAKINEDE var oldugu andir - tam da
# aranan sey. Okunamazsa en eski makbuza bakilir; o da yoksa vault gercekten
# yenidir.
$kurulumGun = 0
try {
    $svDosya = Get-Item -LiteralPath (Join-Path $Vault '.beyin-version') -ErrorAction Stop
    $kurulumGun = [int]((Get-Date) - $svDosya.CreationTime).TotalDays
} catch {
    try {
        $mkEnEski = @(Get-ChildItem -LiteralPath $p.Makbuz -Filter '*.jsonl' -File -ErrorAction SilentlyContinue |
                      Sort-Object Name | Select-Object -First 1)
        if ($mkEnEski.Count -gt 0 -and $mkEnEski[0].BaseName -match '^(\d{4}-\d{2}-\d{2})$') {
            $kurulumGun = [int]((Get-Date) - [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)).TotalDays
        }
    } catch { }
}
$tazeVault = (($dayFiles.Count -eq 0) -and ($kurulumGun -le 7))
if ($script:DoktorAtlanan -notcontains 'yetim adaylari (7 gun)') {
Add-Row 'yetim adaylari (7 gun)' (($adaySay -le 0) -or $tazeVault) `
    $(if ($tazeVault -and $adaySay -gt 0) { "taze kurulum ($kurulumGun gun): gunluk log yok, makinedeki $adaySay eski oturum beyin kurulmadan onceye ait (on tarih, kayip degil)" }
      elseif ($adaySay -lt 0) { 'kontrol edilemedi (gecmis-toparla calismadi) - sorun degil' }
      elseif ($adaySay -eq 0) { "72 saatlik pencereden dusup ozetlenmemis oturum yok$(if ($adayDetay) { " ($adayDetay)" })" }
      else { "$adaySay oturum 72 saatlik yetim penceresinden dustu, hic ozetlenmedi ($adayDetay)" }) `
    $(if ($tazeVault) { 'Eski oturumlari yine de almak istersen: beyin ice-aktar (dis gecmis) ya da beyin topla-uygula 7' }
      else { 'motor\scripts\gecmis-toparla.ps1 -Gun 7 -Uygula' })
}

# 3) Codex SessionEnd: codex bloklari var ama session-end tetigi hic yoksa kanca olu demektir
$codexSe = @(Get-DoktorLogSince -Lines $engAll -Since $sonYedi -Pattern 'session-end: .*ajan=codex')
$codexBlok = 0
foreach ($f in @(Get-ChildItem -LiteralPath $p.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue |
                 Where-Object { $_.Name -cmatch '^\d{4}-\d{2}-\d{2}\.md$' -and $_.LastWriteTime -gt $sonYedi })) {
    try { $codexBlok += ([regex]::Matches((Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8), '\[codex/')).Count } catch { }
}
# engine.log 500 KB'de son 200 satira kirpilir; 7 gunluk sayim orada guvenilmez.
# Asil kanit session-end.ps1'in yazdigi damga dosyasidir (kod incelemesi, bulgu 5).
$seDamga = Join-Path $p.ScrState 'last-codex-session-end.txt'
$seDamgaOk = $false; $seDamgaNe = 'yok'
if (Test-Path -LiteralPath $seDamga) {
    $seDamgaZaman = (Get-Item -LiteralPath $seDamga).LastWriteTime
    $seDamgaNe = $seDamgaZaman.ToString('yyyy-MM-dd HH:mm')
    if ($seDamgaZaman -gt $sonYedi) { $seDamgaOk = $true }
}
# BEDAVA GECIS KAPATILDI (2026-09-10, bagimsiz denetim).
#
# Kosul eskiden '($codexBlok -eq 0) -or ...' ile basliyordu: yani 7 gunde HIC
# codex blogu yoksa satir OK veriyordu. Ama sifir blok, tam olarak KANCANIN
# OLU OLDUGUNUN belirtisidir. "Codex hic kullanilmiyor" ile "Codex kancasi
# calismiyor" ayni sey sayiliyordu ve ikincisi yesil raporlaniyordu.
#
# Bu ozellikle YENI MAKINEDE onemli: orada Codex'in guven hash'i yoktur, kanca
# /hooks ile onaylanana kadar sessizce atlanir, hicbir codex blogu yazilmaz -
# ve doktor "OK" derdi. Kurulum sonrasi prosedurun tamami uygulansa bile
# hicbir yerde kirmizi cikmazdi.
#
# Dogru ayrim DISKTEKI KANITA bakmak: Codex'in son 7 gunde gercek oturumu var
# mi? Varsa ve hicbiri hafizaya girmemisse SORUN. Hic oturum yoksa bu makinede
# Codex kullanilmiyor demektir - o zaman kontrol GECERSIZ, ve bunu acikca
# soyluyoruz ("kullanilmiyor"), sessizce yesil vermiyoruz.
$codexKok = @(Get-BeyinTranscriptRoots | Where-Object { $_.Agent -eq 'codex' })
$codexOturum = 0
if ($codexKok.Count -and (Test-Path -LiteralPath $codexKok[0].Path)) {
    $codexOturum = @(Get-ChildItem -LiteralPath $codexKok[0].Path -Recurse -Filter 'rollout-*.jsonl' -File -ErrorAction SilentlyContinue |
                     Where-Object { $_.LastWriteTime -gt $sonYedi -and $_.Length -gt 8192 }).Count
}
$codexKullaniliyor = ($codexOturum -gt 0)
# TAZE VAULT ISTISNASI: vault'ta hic gunluk log yoksa beyin daha yeni
# kurulmustur. Codex'in DISKTE oturumu olmasi normaldir (o makinede Codex
# kullaniliyor) ama bu yeni vault'un onlari kacirdigi anlamina GELMEZ -
# henuz hicbir sey kacirmadi. Karsilastirma ancak vault yasadikca anlamli.
$vaultBos = (@(Get-ChildItem -LiteralPath $p.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue).Count -eq 0)
$codexOk = if (-not $codexKullaniliyor -or $vaultBos) { $true }
           else { ($codexBlok -gt 0) -or ($codexSe.Count -gt 0) -or $seDamgaOk }

Add-Row 'Codex SessionEnd' $codexOk `
    $(if ($vaultBos) { 'vault yeni (henuz gunluk log yok) - kontrol GECERSIZ' }
      elseif (-not $codexKullaniliyor) { 'bu makinede Codex kullanilmiyor (7 gunde diskte gercek rollout yok) - kontrol GECERSIZ' }
      else { "7 gunde diskte $codexOturum codex oturumu, hafizada $codexBlok codex blogu, session-end tetigi: $($codexSe.Count), son kanit damgasi: $seDamgaNe" }) `
    'Codex oturumlari diskte var ama hicbiri hafizaya girmemis. Sirayla: (1) Codex TUI''de /hooks ac, beyin girdileri Trusted mi bak - Modified/Untrusted ise kanca SESSIZCE atlanir; (2) oturumlari /exit ile kapat, pencere kapatinca SessionEnd atesmez; (3) yine de olmazsa yetim tarayici 72 saat icinde toplar, daha eskisi icin: beyin topla-uygula 7'

# Codex kanca guveni (2026-12-26): tanimi degisen kanca 'modified' olur ve kullanici onaylayana kadar SESSIZCE atlanir.
# Bizimki guvensizse SORUN, baska eklentininki UYARI. Yalniz okur (codex-kanca-guven.mjs, en cok 10 sn).
try {
    if ($Ozet) { $script:DoktorOzetDisi.Add('Codex kanca guveni') }
    elseif (-not (Get-Command codex -ErrorAction SilentlyContinue)) { Add-Row 'Codex kanca guveni' $true 'codex CLI yok; bakilmadi' }
    elseif (-not (Get-Command node -ErrorAction SilentlyContinue)) { Add-Row 'Codex kanca guveni' $true 'node yok (olculemedi)' '' -Durum 'OLCULEMEDI' }
    elseif (Butce-Var 'Codex kanca guveni') {
        $kgHam = [string](& node (Join-Path $PSScriptRoot 'codex-kanca-guven.mjs') $env:USERPROFILE 2>$null | Select-Object -Last 1)
        $kg = $null; try { $kg = $kgHam | ConvertFrom-Json } catch { }
        $kgCare = 'Codex penceresinde /hooks yaz, Modified/Untrusted gorunen kancayi incele ve onayla. Guven kaydini elle degistirme.'
        if (-not $kg -or -not $kg.ok) { Add-Row 'Codex kanca guveni' $true "olculemedi: $(if ($kg) { $kg.neden } else { 'yanit okunamadi' })" '' -Durum 'OLCULEMEDI' }
        elseif (@($kg.bizim).Count) { Add-Row 'Codex kanca guveni' $false "Beyin kancasi onay bekliyor, CALISMIYOR: $(@($kg.bizim) -join ', ')" $kgCare }
        elseif (@($kg.diger).Count) { Add-Row 'Codex kanca guveni' $true "UYARI: Beyin kancalari guvenli; baska eklentinin $(@($kg.diger).Count) kancasi onay bekliyor: $(@($kg.diger) -join ', ')" $kgCare -Durum 'UYARI' }
        else { Add-Row 'Codex kanca guveni' $true "$($kg.toplam) kanca guvenli" }
    }
} catch { Add-Row 'Codex kanca guveni' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI' }

# 4) Kuratorlu katman gecikmesi: current-context guncellemesinden beri kac oturum blogu yazildi
$ctxFile = Join-Path $p.Memory 'current-context.md'
$geride = 0
if (Test-Path -LiteralPath $ctxFile) {
    $ctxMt = (Get-Item -LiteralPath $ctxFile).LastWriteTime
    # BLOK zamani sayilir (dosya adi tarihi + blok saati), dosya mtime degil: dosya
    # mtime'i bir blok eklenince tum gunu "sonra" gosteriyordu (olculdu: 65 vs 4).
    foreach ($f in @(Get-ChildItem -LiteralPath $p.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue |
                     Where-Object { $_.Name -cmatch '^\d{4}-\d{2}-\d{2}\.md$' -and $_.LastWriteTime -gt $ctxMt })) {
        try {
            foreach ($b in @(Split-BeyinDaylogBlocks -Path $f.FullName)) {
                $bt = $null
                try { $bt = [datetime]::ParseExact(($f.BaseName + ' ' + $b.Saat), 'yyyy-MM-dd H:mm', [cultureinfo]::InvariantCulture) } catch { }
                if ($bt -and $bt -gt $ctxMt) { $geride++ }
            }
        } catch { }
    }
}
Add-Row 'kuratorlu katman' ($geride -le 40) `
    "current-context.md guncellemesinden beri $geride oturum blogu yazildi" `
    '80-memory/current-context.md ve active-threads.md dosyasini guncelle; 86-compiled kavramlarindan kalici olanlari 40-knowledge altina tasi'

# Kuratorlu metindeki motor surumu ile gercek surum ayni mi? current-context
# her oturumda enjekte edildigi icin bayat surum modele guvenle yanlis cevap
# verdiriyordu.
try {
    $ctxF = Join-Path $p.Memory 'current-context.md'
    if (Test-Path -LiteralPath $ctxF) {
        $ctxC = Get-Content -LiteralPath $ctxF -Raw -Encoding UTF8
        $mv = Get-BeyinVersion -Vault $Vault
        $notSurum = Get-DoktorNotSurumu $ctxC
        if ($notSurum -and $mv) {
            Add-Row 'surum tutarliligi' ($notSurum -eq $mv) `
                "current-context: v$notSurum · .beyin-version: $mv" `
                'current-context.md icindeki surumu ONIZLEME ile guncelle'
        }
    }
} catch { }

# GIT GECMISI (2026-09-10): calisma agacini temizlemek yetmiyor. yol-temizle
# calistiktan sonra uc gunluk logda 8 mutlak yol HEAD'de duruyordu ve hicbir
# kontrol commit'lere bakmiyordu. Depo su an yerel (uzak yok), yani acil bir
# sizinti degil; ama paylasim/uzak ekleme kararindan ONCE bilinmeli.
# TEK GIT CAGRISI (2026-10-03, olculdu): onceki surum taranan HER dosya icin
# ayri bir 'git show HEAD:<yol>' baslatiyordu - 972 dosya, 219 sn, -Ozet'in
# toplam suresinin %82'si; yetim kalan doktorlarin altinda yuzlerce git
# cocugu birikiyordu. 'git grep' HEAD agacini tek surecte tarar (~1 sn).
# PCRE2 (-P) yoksa ERE'ye (-E) duser; ikisi de yoksa kontrol 'kontrol
# edilemedi' der, YESIL basmaz.
# -Ozet bu satiri hic gostermez (yalniz tam tabloda var); orada kosturmak
# butceyi bosa yer. Tam taramada her zaman kosar.
try {
    if ($Ozet) { $script:DoktorOzetDisi.Add('git gecmisi (mutlak yol)') }
    if ((-not $Ozet) -and (Get-Command git -ErrorAction SilentlyContinue) -and (Butce-Var 'git gecmisi (mutlak yol)')) {
        $gecmisKok = @(@($dayFiles + $scanFiles) | Where-Object { $_ } |
            ForEach-Object { ($_.DirectoryName.Substring($Vault.Length).TrimStart('\', '/') -replace '\\', '/') -split '/' | Select-Object -First 1 } |
            Where-Object { $_ } | Sort-Object -Unique)
        $gecmisYol = @(); $gecmisHata = ''
        if ($gecmisKok.Count -gt 0) {
            $gitArgs = @('grep','-I','-l','-P','-e',$yolRx,'HEAD','--') + @($gecmisKok)
            $gitResult = Invoke-BeyinGit -Vault $Vault -ArgumentList $gitArgs -TimeoutSeconds 30
            $gOut = @($gitResult.Out -split "`r?`n" | Where-Object { $_ }); $gExit = if ($gitResult.TimedOut) { 124 } else { $gitResult.ExitCode }
            if ($gitResult.TimedOut) { $gecmisHata = $gitResult.Err }
            if ($gExit -ge 2) {
                # -P desteklenmiyor olabilir: ERE icin (?: -> (
                $gitArgs = @('grep','-I','-l','-E','-e',($yolRx -replace '\(\?:', '('),'HEAD','--') + @($gecmisKok)
                $gitResult = Invoke-BeyinGit -Vault $Vault -ArgumentList $gitArgs -TimeoutSeconds 30
                $gOut = @($gitResult.Out -split "`r?`n" | Where-Object { $_ }); $gExit = if ($gitResult.TimedOut) { 124 } else { $gitResult.ExitCode }
                if ($gitResult.TimedOut) { $gecmisHata = $gitResult.Err }
            }
            if ($gExit -ge 2) { $gecmisHata = (($gOut | Select-Object -First 1) | Out-String).Trim() }
            else { $gecmisYol = @($gOut | Where-Object { "$_" -match '^HEAD:' } | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension(("$_" -replace '^HEAD:', '')) } | Sort-Object -Unique) }
        }
        Add-Row 'git gecmisi (mutlak yol)' (($gecmisYol.Count -eq 0) -and -not $gecmisHata) `
            $(if ($gecmisHata) { "kontrol edilemedi: git grep hatasi ($gecmisHata)" }
              elseif ($gecmisYol.Count) { "$($gecmisYol.Count) dosyada HEAD icinde tam kullanici yolu var: $(($gecmisYol | Select-Object -First 6) -join ', ')" }
              else { 'HEAD temiz' }) `
            'depo YEREL kaldigi surece kabul edilebilir; uzak depo/paylasim dusunuluyorsa once git-filter-repo ile gecmisi temizle veya bu kabulu ADR olarak yaz'
    }
} catch { }

# ============================================================================
# VAULT DOSYA IZINLERI (ACL)  -  2026-09-11
# ----------------------------------------------------------------------------
# Bu kontrol brain-cli'de vardi ama bu makinede 'Windows ACL inspection failed'
# donuyordu. O basarisizlik "denetim GECMEDI" demekti, "guvenli" demek degil -
# ama pratikte kimse ayrimi yapmiyordu. Yerelde Get-Acl sorunsuz calisiyor,
# yani sorun vault'ta degil aractaki cagirmada.
#
# Bir guvenlik kontrolunun dis bir araca bagli olup o arac bozuldugunda
# SESSIZCE kaybolmasi kabul edilemez. Doktor kendi bakar.
try {
    $acl = Get-Acl -LiteralPath $Vault -ErrorAction Stop
    $genisGruplar = @('Everyone', 'Authenticated Users', 'BUILTIN\Users', 'INTERACTIVE', 'Herkes')
    $mirasVar = @($acl.Access | Where-Object { $_.IsInherited }).Count -gt 0
    $riskli = New-Object System.Collections.Generic.List[string]
    $okuyan = New-Object System.Collections.Generic.List[string]

    foreach ($r in $acl.Access) {
        if ($r.AccessControlType -ne 'Allow') { continue }
        $kim = [string]$r.IdentityReference
        $genis = $false
        foreach ($g in $genisGruplar) { if ($kim -like "*$g*") { $genis = $true; break } }
        if (-not $genis) { continue }
        # Yazma iceren herhangi bir hak
        if ([string]$r.FileSystemRights -match 'Write|Modify|FullControl|Delete|ChangePermissions|TakeOwnership') {
            $riskli.Add("$kim ($($r.FileSystemRights))")
        } else {
            $okuyan.Add($kim)
        }
    }

    # MIRAS: kirilmamissa profil izinleri buraya akar. Kirilmis olmasi IYIDIR.
    $detay = "sahip: $($acl.Owner) · $($acl.Access.Count) kural · miras $(if ($mirasVar) { 'ACIK' } else { 'kirilmis (iyi)' })"
    if ($riskli.Count) { $detay += " · GENIS GRUBA YAZMA: $($riskli -join ', ')" }
    elseif ($okuyan.Count) { $detay += " · genis gruba salt-okuma: $(($okuyan | Sort-Object -Unique) -join ', ')" }

    Add-Row 'vault dosya izinleri' ($riskli.Count -eq 0) $detay `
        'Genis bir gruba (Everyone / Authenticated Users / Users) YAZMA hakki verilmis. Vault kisisel notlar, musteri adlari ve proje detaylari tasiyor. Bu genelde vault SURUCU KOKU altindayken (D:\Beyin gibi) mirasla gelir; kullanici profili altinda olmaz. Motorun desteklenen yolu: beyin kur -IzinleriSikilastir  ·  elle: icacls "<vault>" /inheritance:r /grant:r "%USERNAME%:(OI)(CI)F" "SYSTEM:(OI)(CI)F" "Administrators:(OI)(CI)F"'
} catch {
    Add-Row 'vault dosya izinleri' $false "ACL okunamadi: $($_.Exception.Message)" `
        'Get-Acl basarisiz. Yol erisilebilir mi, surucu NTFS mi kontrol et.'
}

# ============================================================================
# AJAN ESLIGI  (2026-09-15, Faz 0)
# ----------------------------------------------------------------------------
# Beyin iki ajanin ortak mali. Bu satir "tek tarafli bir sey kaldi mi" sorusunu
# her kosuda sorar: sozlesme dosyalari ayristi mi, kanca ayarlari ayni motoru
# mu bagliyor, ozetleyicinin yedegi var mi.
try {
    $eslikSorun = New-Object System.Collections.Generic.List[string]
    $eslikDetay = New-Object System.Collections.Generic.List[string]

    # (a) CLAUDE.md ile AGENTS.md ayni isletim protokolunu mu tasiyor
    #     AGENTS.md Ingilizce, CLAUDE.md Turkce -> metin hash'i degil, ORTAK
    #     KURAL BASLIKLARI karsilastirilir: her ikisinde de gecmesi gereken
    #     anahtar kavramlar.
    # 2.4 KOMUTLARI EKLENDI (2026-09-17, olculdu): liste yalniz yedi kavram
    # tasiyordu ve AGENTS.md'de 'ayar' ile 'guncelle' HIC gecmedigi halde satir
    # "sozlesme: esit" diyordu. Yani bir surumle eklenen her yeni komut tek
    # sozlesmeye yazilip digerine yazilmadiginda sessizce ayrisabiliyordu -
    # Codex tarafindaki kullanici o komuttan hic haberdar olmuyordu.
    # ELLE BAKIMLI LISTE YINE BAYATLADI (2026-09-18 denetimi): yukaridaki
    # "ADI BURAYA DA yazilmali" kurali yazilmasina ragmen dokuz komut kacmisti
    # (yedek, canli, makbuz, copcu, gom, zamanla, bahcivan, niyet, ice-aktar).
    # Yani denetleyicinin kendisi, denetledigi surukLenmenin aynisina ugramisti.
    #
    # COZUM: komut adlari DAGITICIDAN turetilir. Bakim yuku tersine doner -
    # yeni komut eklendiginde ya iki sozlesmeye de yazarsin ya MUAF sayarsin;
    # sessizce kacamaz.
    $sabitKavram = @('preview', '85-daylogs', '86-compiled', '80-memory', 'BEYIN_VAULT', '/exit', 'beyin.ps1', 'KILAVUZ.md')

    # MUAF: sozlesme dosyalarinda gecmesi GEREKMEYEN komutlar. Ya kullaniciya
    # degil motora ait (zamanli, kur, kaldir), ya tek seferlik gocler
    # (isaret-goc, sema-goc, yol-temizle), ya da tani/yardim (nerede, yardim).
    $sozlesmeMuaf = @('yardim', 'nerede', 'kur', 'kaldir', 'zamanli', 'isaret-goc', 'sema-goc',
                      'yol-temizle', 'durum', 'doktor', 'derin', 'derle', 'topla', 'arsivle', 'yayinla')

    $komutKavram = New-Object System.Collections.Generic.List[string]
    try {
        # Dagiticinin KURULU kopyasi esastir (gorevleri de o calistirir); yoksa
        # depodaki. Rota bicimleri: "{ $_ -in @('a', 'b') } {" ve "'ad' {".
        $dspY = Join-Path $env:USERPROFILE '.beyin\beyin.ps1'
        if (-not (Test-Path -LiteralPath $dspY)) { $dspY = Join-Path $Vault 'kurulum\beyin.ps1' }
        if (Test-Path -LiteralPath $dspY) {
            $dspHam = Get-Content -LiteralPath $dspY -Raw -Encoding UTF8
            $adlar = New-Object System.Collections.Generic.List[string]
            # YALNIZ KANONIK AD: cogul rotada ilk ad esastir. Takma adlar
            # ('status', 'backup', 'archive') sozlesmeye yazilmak zorunda degil;
            # hepsini aramak satiri gurultuye bogar ve kimse bakmaz.
            foreach ($m in [regex]::Matches($dspHam, '(?m)^\s*\{\s*\$_\s+-in\s+@\(([^)]*)\)\s*\}\s*\{')) {
                $ilk = [regex]::Match($m.Groups[1].Value, "'([^']+)'")
                if ($ilk.Success) { $adlar.Add($ilk.Groups[1].Value) }
            }
            foreach ($m in [regex]::Matches($dspHam, '(?m)^\s*''([a-z][a-z0-9-]*)''\s*\{')) { $adlar.Add($m.Groups[1].Value) }
            foreach ($a in (@($adlar) | Sort-Object -Unique)) {
                if ($sozlesmeMuaf -contains $a) { continue }
                # '-uygula' / '-zorla' varyantlari: temel komut zaten arandigi
                # icin ayrica yazilmalari gerekmez.
                if ($a -like '*-uygula' -or $a -like '*-zorla') { continue }
                $komutKavram.Add("beyin $a")
            }
        }
    } catch { }
    # Turetim hicbir sey vermediyse (dagitici okunamadi) ESKI listeye duseriz:
    # kontrolun kendisi sessizce bosalmasin.
    if ($komutKavram.Count -eq 0) {
        foreach ($a in @('ayar', 'guncelle', 'al', 'denetle', 'bagla')) { $komutKavram.Add("beyin $a") }
    }
    $ortakKavram = @($sabitKavram) + @($komutKavram.ToArray())
    $cl = if (Test-Path -LiteralPath (Join-Path $Vault 'CLAUDE.md')) { Get-Content -LiteralPath (Join-Path $Vault 'CLAUDE.md') -Raw -Encoding UTF8 } else { '' }
    $ag = if (Test-Path -LiteralPath (Join-Path $Vault 'AGENTS.md')) { Get-Content -LiteralPath (Join-Path $Vault 'AGENTS.md') -Raw -Encoding UTF8 } else { '' }
    # BELGELEME BICIMI SERBEST (2026-09-18, olculdu): sozlesmeler komutlari
    # cogunlukla backtick ile yaziyor (`canli`, `makbuz`) - 'beyin canli' tam
    # dizgesini aramak ALTI komutta yanlis pozitif uretti. Onemli olan komutun
    # BELGELENMIS olmasi, hangi bicimde yazildigi degil.
    function Test-KavramGecer([string]$Metin, [string]$Kavram) {
        if ($Metin -match [regex]::Escape($Kavram)) { return $true }
        if ($Kavram -like 'beyin *') {
            $ad = $Kavram.Substring(6)
            # Backtick'li ya da kod blogunda gecen ciplak komut adi da sayilir.
            if ($Metin -match ('`' + [regex]::Escape($ad) + '[` ]')) { return $true }
        }
        return $false
    }
    $eksikCl = @($ortakKavram | Where-Object { -not (Test-KavramGecer $cl $_) })
    $eksikAg = @($ortakKavram | Where-Object { -not (Test-KavramGecer $ag $_) })
    if ($eksikCl.Count) { $eslikSorun.Add("CLAUDE.md eksik: $($eksikCl -join ',')") }
    if ($eksikAg.Count) { $eslikSorun.Add("AGENTS.md eksik: $($eksikAg -join ',')") }
    $eslikDetay.Add("sozlesme: $(if ($eksikCl.Count + $eksikAg.Count -eq 0) { 'esit' } else { 'AYRISTI' }) ($(@($ortakKavram).Count) kavram, $($komutKavram.Count) komut turetildi)")

    # (b) kanca ayarlari: iki ajan da 4 olayi bagliyor mu, dogru launcher'a mi
    $gercekL = Join-Path $env:USERPROFILE '.beyin\beyin-launcher.ps1'
    $simL    = Join-Path $env:USERPROFILE '.claude\hooks\beyin-launcher.ps1'
    function Say-Kanca([string]$Yol) {
        $n = 0; $hedef = ''
        try {
            $d = Get-Content -LiteralPath $Yol -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($ev in @('SessionStart','UserPromptSubmit','SessionEnd','PreCompact')) {
                if (-not $d.hooks.PSObject.Properties[$ev]) { continue }
                foreach ($g in @($d.hooks.$ev)) { foreach ($h in @($g.hooks)) {
                    if ($h.command -like '*beyin-launcher*') { $n++; if (-not $hedef) { $hedef = $h.command } } elseif ($h.command -like '*motor\hooks\prompt-counter.mjs*') { $n++ } } }
            }
        } catch { }
        return @{ N = $n; Hedef = $hedef }
    }
    $clK = Say-Kanca (Join-Path $env:USERPROFILE '.claude\settings.json')
    $cxK = Say-Kanca (Join-Path $env:USERPROFILE '.codex\hooks.json')
    # KURULU OLMAYAN AJAN ICIN KANCA BEKLENMEZ (2026-09-18).
    # Eskiden yalniz-Claude bir makinede 'Codex 0/4 kanca' KALICI kirmizi
    # veriyordu. 'Codex SessionEnd' satirinda bu muafiyet zaten vardi
    # ('bu makinede Codex kullanilmiyor -> kontrol GECERSIZ'), 'ajan esligi'de
    # yoktu. 1-3 arasi YINE kirmizi: o gercek bir YARIM kurulumdur.
    $clVarE = [bool](Get-BeyinClaudeExe)
    $cxVarE = [bool](Get-Command codex -ErrorAction SilentlyContinue)
    if ($clK.N -ne 4 -and -not ($clK.N -eq 0 -and -not $clVarE)) { $eslikSorun.Add("Claude $($clK.N)/4 kanca") }
    if ($cxK.N -ne 4 -and -not ($cxK.N -eq 0 -and -not $cxVarE)) { $eslikSorun.Add("Codex $($cxK.N)/4 kanca") }
    $clYol = if ($clK.Hedef -like "*$([IO.Path]::GetFileName((Split-Path $gercekL -Parent)))\beyin-launcher*") { 'gercek' } elseif ($clK.Hedef) { 'sim' } else { '-' }
    $cxYol = if ($cxK.Hedef -like '*.claude\hooks\beyin-launcher*') { 'sim' } elseif ($cxK.Hedef) { 'gercek' } else { '-' }
    $eslikDetay.Add("claude: $($clK.N) kanca ($clYol) · codex: $($cxK.N) kanca ($cxYol, hash korunuyor)")
    if (-not (Test-Path -LiteralPath $gercekL)) { $eslikSorun.Add('gercek launcher yok (~\.beyin)') }
    if (-not (Test-Path -LiteralPath $simL))    { $eslikSorun.Add('Codex simi yok (~\.claude\hooks)') }

    # (c) ozetleyici: hangi arka uc, yedegi var mi
    $claudeVar = [bool](Get-BeyinClaudeExe)
    $codexVar  = [bool](Get-Command codex -ErrorAction SilentlyContinue)
    # NOT: '$ozet' KULLANILAMAZ - betigin [switch]$Ozet parametresiyle cakisir.
    $ozetDurum = if ($claudeVar -and $codexVar) { 'claude (yedek: codex)' } elseif ($claudeVar) { 'claude (YEDEK YOK)' } elseif ($codexVar) { 'codex (YEDEK YOK)' } else { 'HICBIRI' }
    if (-not $claudeVar -and -not $codexVar) { $eslikSorun.Add('ozetleyici yok') }
    $eslikDetay.Add("ozetleyici: $ozetDurum")

    Add-Row 'ajan esligi' ($eslikSorun.Count -eq 0) `
        (($eslikDetay -join ' · ') + $(if ($eslikSorun.Count) { " · SORUN: $($eslikSorun -join '; ')" } else { '' })) `
        'Iki ajan ayni motoru esit kullanmali. Sozlesme ayristiysa CLAUDE.md ve AGENTS.md isletim protokolunu esitle; kanca eksikse kur.ps1; launcher/sim yoksa kur.ps1.'
} catch { }

# ============================================================================
# CODEX KILL-SWITCH  (2026-09-10, bagimsiz denetim)
# ----------------------------------------------------------------------------
# Codex'in kanca motoru ~/.codex/config.toml icinde [features] altindaki
# 'hooks' bayragiyla acilip kapaniyor. Bu bayrak bu deponun KENDI belgelerinde
# kill-switch olarak geciyor (AGENTS.md, beyin-doktor skill'i).
#
# Varsayilani TRUE - olculdu: bos bir CODEX_HOME ile 'codex features list'
# ciktisinda hooks 'stable/true'. Yani kurulumun bu dosyaya YAZMASI gerekmez
# ve yazmamali: config.toml 26 KB'lik, beyinle ilgisiz onlarca blok iceren bir
# kullanici dosyasi; ona dokunmak gereksiz risk.
#
# Ama bayrak ACIKCA false yapilmissa Codex kancalari hic calismaz ve bunu
# hicbir kontrol gormuyordu. Kullanicinin kendi kapattigi bir anahtar,
# unutuldugunda sessiz bir arizaya donusur. Bu satirin isi YAZMAK degil,
# GORMEK.
try {
    $codexCfg = Join-Path $env:USERPROFILE '.codex\config.toml'
    if ($env:CODEX_HOME) { $codexCfg = Join-Path $env:CODEX_HOME 'config.toml' }
    if (Test-Path -LiteralPath $codexCfg) {
        $cfg = Get-Content -LiteralPath $codexCfg -Raw -Encoding UTF8
        # [features] blogunu ayikla (bir sonraki [baslik] veya dosya sonuna dek)
        $fm = [regex]::Match($cfg, '(?ms)^\[features\][^\S\r\n]*\r?\n(.*?)(?=^\[|\Z)')
        $hooksAcik = $true          # varsayilan
        $hooksYazili = $false
        $memAcik = $false
        if ($fm.Success) {
            $hm = [regex]::Match($fm.Groups[1].Value, '(?m)^\s*hooks\s*=\s*(true|false)')
            if ($hm.Success) { $hooksYazili = $true; $hooksAcik = ($hm.Groups[1].Value -eq 'true') }
            $mm = [regex]::Match($fm.Groups[1].Value, '(?m)^\s*memories\s*=\s*(true|false)')
            if ($mm.Success) { $memAcik = ($mm.Groups[1].Value -eq 'true') }
        }
        Add-Row 'Codex kanca anahtari' $hooksAcik `
            "[features] hooks = $(if ($hooksYazili) { $(if ($hooksAcik) { 'true' } else { 'FALSE' }) } else { '(yazili degil - varsayilan true)' })$(if ($memAcik) { ' · DIKKAT: memories = true, Codex kendi hafizasini da tutuyor' })" `
            'Codex kanca motoru KAPALI: ~/.codex/config.toml icinde [features] altina hooks = true yaz, sonra Codex TUI''de /hooks ile beyin girdilerini onayla. Bu dosyaya kurulum betigi DOKUNMAZ - senin yapilandirmandir.'
    }
} catch { }

# ============================================================================
# GERI GETIRME (okuma yolu)  -  2026-09-10, bagimsiz denetim
# ----------------------------------------------------------------------------
# Doktor bugune kadar YALNIZ YAZMA YOLUNU olcuyordu: kac oturum ozetlendi, kac
# kavram uretildi, kuyruk ne durumda. Ama bir hafiza sisteminin asil iddiasi
# okuma yolundadir - dogru sey, dogru anda geri geliyor mu?
#
# Bu olculmedigi surece sessiz bir bicimde bozulabilir: indeks bayatlar, esik
# yanlis ayarlanir, kavramlar ikizlenir. Hicbiri hata vermez; sadece hafiza
# ise yaramaz hale gelir.
# ============================================================================
try {
    $conceptDir = Join-Path $p.Compiled 'concepts'
    $kavramlar = @(Get-ChildItem -LiteralPath $conceptDir -Filter '*.md' -File -ErrorAction SilentlyContinue)

    # 1) Indeks tazeligi ve kurulabilirligi
    $idx = @(Get-BeyinConceptIndex -Paths $p)
    # NEDEN (2026-09-16 denetim): onbellek dosyasi lib.ps1 Get-BeyinConceptIndex'te
    # 'kavram-indeks.dat' (uzanti .json DEGIL); eski metin var olmayan bir .json'a
    # yonlendiriyordu, kullanici bayat .dat dururken 'onbellek zaten yok' sanirdi.
    Add-Row 'geri getirme indeksi' ($kavramlar.Count -eq 0 -or $idx.Count -eq $kavramlar.Count) `
        "$($idx.Count) kavram indekslendi / diskte $($kavramlar.Count)" `
        'Indeks eksik: 86-compiled/concepts altinda okunamayan not olabilir. Onbellek: motor\scripts\.state\kavram-indeks.dat (silinirse yeniden kurulur).'

    # 2) IKIZ KAVRAM. Ayni ders iki dosyada durursa geri getirme ikisini birden
    #    basar; baglam iki katina cikar, bilgi artmaz. Es zamanli derleyici
    #    hatasi 2026-09-10'da tam olarak bunu uretmisti (tek slot ile kapatildi).
    $slugGrup = @{}
    foreach ($f in $kavramlar) {
        $n = ([IO.Path]::GetFileNameWithoutExtension($f.Name)).ToLowerInvariant() -replace '[^a-z0-9]', ''
        if (-not $slugGrup.ContainsKey($n)) { $slugGrup[$n] = New-Object System.Collections.Generic.List[string] }
        $slugGrup[$n].Add($f.Name)
    }
    $ikiz = @($slugGrup.Keys | Where-Object { $slugGrup[$_].Count -gt 1 })
    Add-Row 'ikiz kavram' ($ikiz.Count -eq 0) `
        $(if ($ikiz.Count) { "$($ikiz.Count) grup: $((($ikiz | Select-Object -First 3) | ForEach-Object { $slugGrup[$_] -join ' ~ ' }) -join ' | ')" } else { "$($kavramlar.Count) kavram, tipografik ikiz yok" }) `
        'Ayni dersin iki kopyasi: icerigi zengin olani birak, digerini sil ve 86-compiled/index.md satirini da kaldir. Yeni ikizleri compile.ps1 slug tekillestirmesi engelliyor.'

    # Derleyici eski satirlari index-arsiv.md'ye tasir. Iki katalogda da
    # bulunmayan notlari bildir. Baslik veya benzer slug eslesmesi yetmez.
    $idxSlugs = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($idxName in @('index.md', 'index-arsiv.md')) {
        $idxDosya = Join-Path $p.Compiled $idxName
        if (-not (Test-Path -LiteralPath $idxDosya -PathType Leaf)) { continue }
        foreach ($idxLine in (Get-Content -LiteralPath $idxDosya -Encoding UTF8)) {
            if ($idxLine -cmatch '^\s*-\s*\[\[concepts/([a-zA-Z0-9._-]+)\|') {
                [void]$idxSlugs.Add($Matches[1])
            }
        }
    }
    $olu = @()
    foreach ($f in $kavramlar) {
        $slug = [IO.Path]::GetFileNameWithoutExtension($f.Name)
        if ($idxSlugs.Contains($slug)) { continue }
        $olu += $f.Name
    }
    Add-Row 'indekste olmayan kavram' ($olu.Count -eq 0) `
        $(if ($olu.Count) { "$($olu.Count) not iki katalogda da yok: $(($olu | Select-Object -First 4) -join ', ')" } else { 'tum kavramlar indekste' }) `
        '86-compiled/index.md ve index-arsiv.md dosyalarini kavram notlariyla karsilastir. Eksik satirlar icin derleme kayitlarini incele.'
} catch { }

# ============================================================================
# CAPRAZ BAGLANTI  (2.3, 2026-09-17; dedektor ayni gun denetimde DEGISTIRILDI)
# -Ozet DISI (2026-10-04, orkestrator karari): tam taramada kosar; -Ozet raporu sonunda 'Atlanan' satirinda anilir.
if (-not $Ozet) {
# ----------------------------------------------------------------------------
# OLCUM: 132 kavram notunun 91'i 86-compiled/index.md DISINDA hicbir yerden
# gelen baglanti almiyordu. Bir wiki'nin degeri notlarin sayisinda degil
# aralarindaki kenarlarda; kenarsiz notlar Obsidian grafinde dagilmis
# noktalardir ve gezinerek hicbiri bulunmaz. bagla.ps1 her nota gomme
# benzerligiyle secilmis "## Ilgili notlar" bolumu dokuyor.
#
# ILK DEDEKTOR YANLISTI ve iki yonden birden yanlisti:
#   - KIRMIZI OLAMIYORDU: "kapsam ucte birin altinda" olarak olcuyordu, ama
#     bagla bir bolumu yalniz komsu esigin altina duserse kaldirir. Gorevin
#     durmasi (03:15 hic kosmamasi) diskteki 132 bolumu OLDUGU GIBI birakir -
#     kapsam %100, satir sonsuza dek YESIL. Tam kacirmasi gereken sey buydu.
#   - BOSUNA KIRMIZI OLABILIYORDU: tek bir 'beyin bagla-uygula -MinCos 0.9'
#     kosusu bolumlerin cogunu MESRU sekilde kaldirir (olculdu: 132 not yazildi,
#     0 bolum kaldi) ve satiri gece varsayilan kosu geri getirene kadar kirmizi
#     tutardi.
# ARTIK TAZELIK OLCULUR, VARLIK DEGIL: en yeni basarili bagla makbuzu
# (BAGLA_OK) ile bagla'nin PESINDEN kosmasi gereken en yeni olay - kavram
# notlarinin ve vektor indeksinin en yeni yazma zamani - karsilastirilir.
# bagla o olaydan 2 GUNDEN fazla geride kaldiysa SORUN. Kapsam yuzdesi ayrinti
# metninde durur (tani icin degerli), tek basina karar vermez.
# Vektor indeksi yoksa ozellik zaten calisamaz -> YESIL (yoklugu hata degil).
# ============================================================================
try {
    $cbDir = Join-Path $p.Compiled 'concepts'
    $cbDosya = @(Get-ChildItem -LiteralPath $cbDir -Filter '*.md' -File -ErrorAction SilentlyContinue)
    if ($cbDosya.Count -eq 0) {
        Add-Row 'capraz baglanti' $true 'kavram notu yok' 'Once kavram uret: beyin derle'
    } else {
        $cbVar = 0
        $cbRef = $null
        foreach ($f in $cbDosya) {
            if ($null -eq $cbRef -or $f.LastWriteTime -gt $cbRef) { $cbRef = $f.LastWriteTime }
            $cbTxt = ''
            try { $cbTxt = [IO.File]::ReadAllText($f.FullName) } catch { continue }
            # Kultur-bagimsiz ve bes betikte ORTAK desen (lib.ps1): baslik bastaki
            # NOKTALI I ile yazilabilir, kultur-duyarli/ASCII-only bir eslesme onu
            # sessizce kacirir (bkz. Test-BeyinMatch).
            if (Test-BeyinMatch -Text $cbTxt -Pattern $script:BeyinIlgiliBaslikRx -Multiline) { $cbVar++ }
        }
        $cbYok = $cbDosya.Count - $cbVar
        $cbOran = $cbVar / [double]$cbDosya.Count
        $cbYuzde = [int][math]::Round($cbOran * 100)
        $cbVektor = Test-BeyinVectorReady -Paths $p
        # gom'un indeksi de referanstir: gece gom kosup bagla kosmuyorsa satir
        # notlar hic degismese bile bunu gorur.
        try {
            $cbDat = (Get-Item -LiteralPath (Join-Path $p.ScrState 'kavram-vektor.dat') -ErrorAction Stop).LastWriteTime
            if ($null -eq $cbRef -or $cbDat -gt $cbRef) { $cbRef = $cbDat }
        } catch { }
        $cbSon = $null
        foreach ($mk in @(Read-DoktorMakbuz -Gun 90 | Where-Object { $_.script -eq 'bagla' -and $_.outcome -eq 'BAGLA_OK' })) {
            try {
                $mkT = [datetime]::Parse([string]$mk.ts, [Globalization.CultureInfo]::InvariantCulture)
                if ($null -eq $cbSon -or $mkT -gt $cbSon) { $cbSon = $mkT }
            } catch { }
        }
        $cbKostu = ($null -ne $cbSon)
        # Makbuz penceresi 90 gun. Bolumler diskte ama pencerede TEK BIR basarili
        # kosu yoksa "en iyi ihtimalle 90 gun once kostu" kabul edilir - boylece
        # pencereden dusen bir olum satiri sessizce yesile cevirmez.
        $cbOlcum = $cbSon
        if (-not $cbKostu -and $cbVar -gt 0) { $cbOlcum = (Get-Date).AddDays(-90) }
        $cbGecikme = $null
        if ($cbOlcum -and $cbRef) { $cbGecikme = [math]::Round(($cbRef - $cbOlcum).TotalDays, 1) }
        $cbOk = $true
        if ($cbVektor -and $null -ne $cbGecikme -and $cbGecikme -gt 2.0) { $cbOk = $false }
        $cbDetay = "$cbVar/$($cbDosya.Count) not '## Ilgili notlar' tasiyor (%$cbYuzde)"
        if ($cbYok -gt 0) { $cbDetay += " · $cbYok not baglantisiz" }
        if (-not $cbVektor) { $cbDetay += ' · vektor indeksi yok, ozellik beklemede (beyin gom)' }
        elseif (-not $cbKostu -and $cbVar -eq 0) { $cbDetay += ' · bagla henuz hic yazmadi (yalniz kuru kosu)' }
        elseif (-not $cbKostu) { $cbDetay += ' · 90 gunluk makbuzda TEK bir basarili bagla kosusu yok' }
        else {
            $cbYas = [math]::Round(((Get-Date) - $cbSon).TotalDays, 1)
            $cbDetay += " · son yazim $cbYas gun once"
            if ($null -ne $cbGecikme -and $cbGecikme -gt 2.0) { $cbDetay += ", notlar/indeks ondan $cbGecikme gun daha YENI (gece gorevi kosmuyor)" }
        }
        Add-Row 'capraz baglanti' $cbOk $cbDetay `
            'bagla, kavram notlarinin gerisinde kaldi: elle bir kez kosturup (beyin bagla-uygula) gece gorevini kontrol et (kurulum\zamanla.ps1 -Liste; beyin-bagla 03:15). Gorev kirmizi donuyorsa engine.log [zamanlayici] satirlarina bak; vektor indeksi eskiyse once beyin gom. Kapsam dusukse esik dar olabilir: beyin bagla -MinCos 0.50'
    }
} catch { }
} else { $script:DoktorOzetDisi.Add('capraz baglanti') }

# ============================================================================
# NOT GUNCELLIGI  (2.3, 2026-09-17; dedektor ayni gun denetimde DEGISTIRILDI)
# ----------------------------------------------------------------------------
# OLCUM: 2.3'ten once yazilmis 128 kavram notunun HICBIRI olusturulduktan sonra
# guncellenmemisti. compile.ps1 var olan bir kavram hakkinda YENI bilgi gorunce
# onu "kopya kavram atlandi" deyip atiyordu; beyin ilk gun ne ogrendiyse orada
# kaliyordu ve bunu hicbir kontrol soylemiyordu.
#
# 2.3 guncelleme yolunu ekledi: model <<<GUNCELLE: slug.md>>> blogu verir, motor
# bunu mevcut govdeye tarihli "## Guncelleme <gun>" bolumu olarak EKLER (eski
# govde yeniden yazilmaz; kisalma kapisi ayrica korur).
#
# BU SATIRIN ILK SURUMU OLU BIR DEDEKTORDU (denetim 2026-09-17). Kanit olarak
# frontmatter'daki "created != updated" farkini sayiyordu. O fark 2.3 kaniti
# DEGIL, bir SEMA GOCU izidir: sema-goc.ps1 gecerli 'updated' alani olmayan nota
# o anin damgasini basar ve 2026-08-27'de tam 3 nota basmisti
# (beyin-motoru-bolge-ayrimi, comfyui-portable-kurulum,
# minimax-music-3-caption-tarifi). Sonuc: sayac her zaman 3, satir KALICI YESIL -
# hic guncelleme uretmeyen yuz derleme bile onu kirmiziya cevirmezdi, yani tam da
# yakalamak icin yazildigi arizaya kordu. Ustelik o uc not compile.ps1'in yapisal
# kapisinin (sablon disi 'generated_by' alani) REDDETTIGI notlar; sayi hicbir
# zaman dusemezdi de. Detay metni daha da kotuydu: okuyan "3 guncellenmis" gorup
# yolun calistigini saniyordu, oysa diskte 0 '## Guncelleme' bolumu vardi.
#
# ARTIK OLCULEN SEY DOGRUDAN SINYALDIR - compile.ps1'in uygulama katmaninin
# engine.log'a yazdigi satirlar:
#   uygulandi  : 'compile: kavram notu guncellendi:'          -> guncelleme INDI
#   reddedildi : hedef yok / gecersiz ad / cok kisa / tavan /
#                'guncelleme uygulanmadi, mevcut not korundu' -> kapida dondu
#   atlandi    : 'guncelleme atlandi, mevcut not korundu:'    -> IDEMPOTENT,
#                SAGLIKLI sonuc (malzeme zaten notta), ret SAYILMAZ
# SORUN yalnizca iki durumda cikar:
#   (a) DOGRUDAN: blok uretildi, en az biri REDDEDILDI ve hicbiri inmedi.
#   (b) SEZGISEL: 2.3'ten beri 10 modelli derleme kostu ve model bir tek blok
#       bile uretmedi (prompt tarafi olmus olabilir). Esik bilerek YUKSEK: ardi
#       ardina birkac gecenin yalnizca YENI kavram uretmesi mesru bir sonuctur,
#       bozuk bir yol degil. Bu kapi ACIKCA SEZGISELDIR, Duzeltme metninde yazar.
# "Kalici kirmizi olmaz": diskteki tek bir '## Guncelleme' bolumu ya da tek bir
# basarili 'kavram notu guncellendi' satiri satiri kalici yesile dondurur.
#
# 2.3 NE ZAMAN INDI: motor\scripts\.state\surum-inis.json (makine-sahipli, BIR
# KEZ yazilir). .beyin-version'un mtime'i bu is icin YANLISTI: kur.ps1 her yeni
# surumde, 'beyin yayinla', git checkout/stash ve duz klasor kopyasi hepsi o
# damgayi tazeliyor ve sayaci sifirliyordu. State dosyasi yoksa ve yazilamazsa
# mtime'a duser - yanlis alarm vermektense susar.
# ============================================================================
try {
    $ngInv = [Globalization.CultureInfo]::InvariantCulture

    # ---- Surum kapisi --------------------------------------------------------
    $ngSurum = [string](Get-BeyinVersion -Vault $Vault)
    $ngSurumOk = $false
    $ngSm = [regex]::Match($ngSurum, '^(\d+)\.(\d+)')
    if ($ngSm.Success) { $ngSurumOk = ((([int]$ngSm.Groups[1].Value) * 100) + ([int]$ngSm.Groups[2].Value)) -ge 203 }

    # ---- INIS ANI: makine-sahipli damga, TEK yazim ---------------------------
    $ngInis = $null
    $ngInisKaynak = ''
    $ngInisDosya = Join-Path $p.ScrState 'surum-inis.json'
    try {
        if (Test-Path -LiteralPath $ngInisDosya) {
            $ngJs = ConvertFrom-Json (Get-Content -LiteralPath $ngInisDosya -Raw -Encoding UTF8)
            if ($ngJs -and $ngJs.ts) { $ngInis = [datetime]::Parse([string]$ngJs.ts, $ngInv); $ngInisKaynak = 'damga' }
        }
    } catch { $ngInis = $null }
    if ($ngSurumOk -and -not $ngInis) {
        # 2.3'u goren ILK doktor kosusu ani BIR KEZ yazar. Doktorun tek yazma
        # islemi budur ve makine bolgesindedir (motor\scripts\.state); kuratorlu
        # alana dokunmaz, var olan damgayi da hicbir zaman ezmez.
        try {
            New-Item -ItemType Directory -Force -Path $p.ScrState -ErrorAction SilentlyContinue | Out-Null
            $ngIso = Get-BeyinIsoNow
            Write-BeyinText -Path $ngInisDosya -Text ('{"surum":"' + $ngSurum + '","ts":"' + $ngIso + '"}')
            $ngInis = [datetime]::Parse($ngIso, $ngInv); $ngInisKaynak = 'damga-yeni'
        } catch { }
        if (-not $ngInis) {
            try {
                $ngSurumDosya = Join-Path $Vault '.beyin-version'
                if (Test-Path -LiteralPath $ngSurumDosya) {
                    $ngInis = (Get-Item -LiteralPath $ngSurumDosya -ErrorAction SilentlyContinue).LastWriteTime
                    $ngInisKaynak = 'mtime'
                }
            } catch { }
        }
    }

    # ---- DISKTEKI KANIT: '## Guncelleme' bolumleri ---------------------------
    $ngNotlar = @(Get-ChildItem -LiteralPath (Join-Path $p.Compiled 'concepts') -Filter '*.md' -File -ErrorAction SilentlyContinue)
    $ngBolum     = 0   # toplam "## Guncelleme" bolumu - 2.3'e OZGU tek disk kaniti
    $ngEskiDamga = 0   # created != updated ama INIS'ten ONCE: sema gocu izi
    $ngYeniDamga = 0   # created != updated ve INIS'ten SONRA: gercek 2.3 guncellemesi
    foreach ($ngF in $ngNotlar) {
        $ngNot = Split-BeyinNote -Path $ngF.FullName
        if (-not $ngNot.Ok) { continue }
        $ngCreated = [string]$ngNot.Fields['created']
        $ngUpdated = ''
        $ngM = [regex]::Match([string]$ngNot.Fm, '(?m)^updated:\s*"?([^"\r\n]*)"?\s*$')
        if ($ngM.Success) { $ngUpdated = $ngM.Groups[1].Value.Trim() }
        if ($ngCreated -and $ngUpdated -and $ngUpdated -ne $ngCreated) {
            # Tarih ayristirmasi InvariantCulture: makine kulturu tr-TR.
            # INIS'ten ONCEKI damga sema gocudur; 2.3 kaniti SAYILMAZ.
            try {
                $ngTc = [datetime]::Parse($ngCreated, $ngInv)
                $ngTu = [datetime]::Parse($ngUpdated, $ngInv)
                if (($ngTu - $ngTc).TotalSeconds -gt 1) {
                    if ((-not $ngInis) -or ($ngTu -lt $ngInis)) { $ngEskiDamga++ } else { $ngYeniDamga++ }
                }
            } catch { $ngEskiDamga++ }
        }
        # Baslik sayimi BILEREK buyuk/kucuk harf DUYARLI: motor bolumu her zaman
        # "## Guncelleme <gun>" yazar ve duyarsiz eslesme tr-TR'de ayri bir tuzaktir
        # (bkz. 'kultur-bagimsiz regex' satiri).
        $ngBolum += @([regex]::Matches([string]$ngNot.Body, '(?m)^##[ \t]+Guncelleme\b')).Count
    }

    # ---- DOGRUDAN SINYAL: engine.log uygulama katmani ------------------------
    # $engAll yukarida BIR KEZ yuklendi (engine.log + dondurulmus engine.1.log),
    # yani pencere log donmesi kadardir; detay metni sayilari "2.3'ten beri" diye
    # verir, "her zaman" demez.
    # Desenler compile.ps1'in yazdigi satirlarin birebir basidir ve HARF DUYARLI
    # eslesir: tr-TR'de duyarsiz eslesme 'I' harfinde sessizce bozulur.
    # 'guncelleme malzemesi tavanda kirpildi' BASARILI bir guncellemenin satiridir
    # ve ret desenine GIRMEZ ('guncelleme tavani (' ondan farklidir).
    $ngUygulandi = 0
    $ngRet       = 0
    $ngAtlandi   = 0
    $ngUygRx = [regex]::new('compile: kavram notu guncellendi:')
    $ngRetRx = [regex]::new('compile: (?:GUNCELLE hedefi yok|gecersiz GUNCELLE adi|GUNCELLE blogu cok kisa|guncelleme tavani \(|guncelleme uygulanmadi, mevcut not korundu)')
    $ngAtlRx = [regex]::new('compile: guncelleme atlandi, mevcut not korundu:')
    if ($ngSurumOk -and $ngInis) {
        foreach ($ngL in @($engAll)) {
            if (-not $ngL -or $ngL.Length -lt 19) { continue }
            $ngTs = $null
            try { $ngTs = [datetime]::ParseExact($ngL.Substring(0, 19), 'yyyy-MM-dd HH:mm:ss', $ngInv) } catch { continue }
            if ($ngTs -lt $ngInis) { continue }
            if ($ngUygRx.IsMatch($ngL)) { $ngUygulandi++; continue }
            if ($ngRetRx.IsMatch($ngL)) { $ngRet++; continue }
            if ($ngAtlRx.IsMatch($ngL)) { $ngAtlandi++ }
        }
    }
    $ngUretilen = $ngUygulandi + $ngRet + $ngAtlandi

    # FIRSAT SAYIMI: yalniz MODELE GIDEN derleme (budget > 0) firsat sayilir.
    # COMPILE_BOS / COMPILE_BUTCE / COMPILE_SLOT_YOK kosulari modele hic sormadi,
    # dolayisiyla guncelleme blogu uretme sansi da hic olmadi.
    $ngDerleme = 0
    if ($ngSurumOk -and $ngInis) {
        foreach ($ngMk in @(Read-DoktorMakbuz -Gun 45)) {
            if ([string]$ngMk.script -ne 'compile') { continue }
            if ([int]$ngMk.budget -le 0) { continue }
            try { if ([datetime]::Parse([string]$ngMk.ts, $ngInv) -lt $ngInis) { continue } } catch { continue }
            $ngDerleme++
        }
    }

    # ---- KARAR ---------------------------------------------------------------
    $ngCalisiyor = ($ngBolum -gt 0) -or ($ngUygulandi -gt 0) -or ($ngYeniDamga -gt 0)
    $ngSezgiselEsik = 10
    $ngOlu    = ($ngRet -gt 0) -and (-not $ngCalisiyor)
    $ngSessiz = ($ngDerleme -ge $ngSezgiselEsik) -and ($ngUretilen -eq 0) -and (-not $ngCalisiyor)
    $ngOk = (-not $ngSurumOk) -or (-not ($ngOlu -or $ngSessiz))

    $ngDetay = "$($ngNotlar.Count) not · $ngBolum '## Guncelleme' bolumu · 2.3'ten beri $ngUygulandi guncelleme indi / $ngRet blok reddedildi / $ngAtlandi idempotent atlandi · $ngDerleme modelli derleme"
    if ($ngEskiDamga -gt 0) { $ngDetay += " · $ngEskiDamga eski sema damgasi (2.3 kaniti DEGIL)" }
    if ($ngInis) { $ngDetay += " · inis $($ngInis.ToString('yyyy-MM-dd', $ngInv))$(if ($ngInisKaynak -eq 'mtime') { ' (mtime)' })" }
    if (-not $ngSurumOk) { $ngDetay += " (surum $(if ($ngSurum) { $ngSurum } else { '?' }) - guncelleme yolu bu surumde yok)" }
    elseif ($ngOlu) { $ngDetay += ' (uretilen bloklarin hicbiri inmedi)' }
    elseif ($ngSessiz) { $ngDetay += " (SEZGISEL: $ngSezgiselEsik modelli derlemede model hic GUNCELLE blogu uretmedi)" }
    elseif (-not $ngCalisiyor) { $ngDetay += ' (henuz guncelleme uretilmedi - ariza degil)' }

    Add-Row 'not guncelligi' $ngOk $ngDetay `
        'Iki ayri durum var. (a) "N blok reddedildi / 0 indi": model GUNCELLE blogu URETIYOR ama hepsi kapida donuyor - sebep engine.log satirinda YAZILI (hedef yok / gecersiz ad / cok kisa / tavan / sablon disi frontmatter alani). Once o sebebi oku, sonra compile.ps1 Update-CompileKavramNotu kapilarina bak. (b) SEZGISEL uyari (esik 10 modelli derleme): model hic blok uretmiyor - prompt tarafina bak, compile.ps1 <<<GUNCELLE: slug.md>>> sozlesmesini modele anlatiyor mu, Write-BeyinKavramNotu -Guncelle ile mi cagriliyor. Kanit: motor\scripts\.state\engine.log ve beyin makbuz 7. DIKKAT: frontmatter "created != updated" farki 2.3 kaniti DEGILDIR - sema gocu de o damgayi basar, bu yuzden ayri sayilir.'
} catch { }

# ============================================================================
# KAYNAK ALIMI  (2.3, 2026-09-17)
# ----------------------------------------------------------------------------
# 2.3'e kadar beyin YALNIZ kendi ajan transkriptlerini yiyebiliyordu: elindeki
# bir makaleyi ya da raporu icine almanin yolu yoktu. 'beyin al <yol>' bunu acti;
# kaynak sayfasi 86-compiled\sources altina duser, ciktisi normal kavram notudur.
#
# Bu BILGI satiridir. Ozellik ISTEGE BAGLI oldugu icin klasor yoksa da, klasor
# bos da olsa YESIL - "kaynak alinmamis" bir ariza degildir. Kirmizi olabilecegi
# tek durum kontrolun KENDISININ patlamasidir (asagidaki catch).
# ============================================================================
try {
    $ksInv = [Globalization.CultureInfo]::InvariantCulture
    $ksDir = Join-Path $p.Compiled 'sources'
    if (-not (Test-Path -LiteralPath $ksDir)) {
        Add-Row 'kaynak alimi' $true 'klasor yok - hic dis kaynak alinmamis (ozellik istege bagli)' `
            'Elindeki makale/rapor/dokumani beyne vermek icin: beyin al <yol>  (-KuruCalisma yazmadan gosterir). Desteklenen: .md .markdown .txt .log .html .htm .json .csv'
    } else {
        $ksDosya = @(Get-ChildItem -LiteralPath $ksDir -Filter '*.md' -File -ErrorAction SilentlyContinue)
        $ksSon = 'henuz yok'
        if ($ksDosya.Count -gt 0) {
            $ksEn = @($ksDosya | Sort-Object LastWriteTime -Descending)[0]
            $ksYas = [int]((Get-Date) - $ksEn.LastWriteTime).TotalDays
            $ksSon = "$($ksEn.LastWriteTime.ToString('yyyy-MM-dd HH:mm', $ksInv)) ($ksYas gun once, $($ksEn.Name))"
        }
        Add-Row 'kaynak alimi' $true "$($ksDosya.Count) kaynak sayfasi · son: $ksSon" `
            'Yeni kaynak: beyin al <yol>. Kaynak sayfalari 86-compiled\sources altindadir; uretilen kavramlar normal kavram notudur ve var olan bir notu GUNCELLEYEBILIR.'
    }
} catch {
    # Klasorun YOK olmasi sorun degildir; OKUNAMAMASI sorundur - bu catch o yuzden
    # sessiz degil.
    if (-not @($rows | Where-Object { $_.Kontrol -eq 'kaynak alimi' }).Count) {
        Add-Row 'kaynak alimi' $false "kontrol hatasi: $($_.Exception.Message)" '86-compiled\sources okunamadi (izin ya da yol sorunu). Ozellik istege bagli oldugu icin klasorun hic OLMAMASI gecerlidir; okunamamasi degil.'
    }
}

# ============================================================================
# MAKBUZ  (Faz 1A, 2026-09-15)
# ----------------------------------------------------------------------------
# Motorun her kosusu bir makbuz birakiyor mu; bir dosya sifir bayta dustu mu;
# engine.log basari sayiyor ama makbuz yok mu (makbuzsuz kosu = yazici
# fonksiyon bir yerde atlanmis demek).
# ============================================================================
try {
    # Burada bellek kullanilmaz: makbuz engine.log'dan SONRA okunmali. Basta okunan makbuz,
    # doktor surerken biten bir flush'i gormez ve sahte 'makbuzsuz kosu' farki uretir.
    $mk7  = @(Read-BeyinMakbuz -Paths $p -Gun 7)
    $mk24Sinir = (Get-Date).AddDays(-1)
    $mk24 = @($mk7 | Where-Object { try { [datetime]::Parse([string]$_.ts, [Globalization.CultureInfo]::InvariantCulture) -ge $mk24Sinir } catch { $true } })
    $mkDizinVar = [bool]($p.Makbuz -and (Test-Path -LiteralPath $p.Makbuz))
    # engine.log'daki gercek basarilar (son 24 saat): makbuz da olmali
    # engine.log IKINCI KEZ ve TAVANSIZ okunuyordu (2026-10-05): yukaridaki 4 MB
    # bayt tavani burada deliniyordu; sismis logda 'beyin durum' yine donuyordu.
    # Zaten tavanli okunmus $engAll kullanilir.
    $engSatir = @($engAll)
    function MkBasariSay([datetime]$Baslangic) {
        $n = 0
        foreach ($ln in $engSatir) {
            if ($ln -notmatch '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\s+(flush: yazildi ->|compile: \d+ kavram notu yazildi)') { continue }
            try {
                $t = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
                if ($t -ge $Baslangic) { $n++ }
            } catch { }
        }
        return $n
    }
    $engOk24 = MkBasariSay ((Get-Date).AddDays(-1))
    if ($mk24.Count -eq 0) {
        $mkOk = ($engOk24 -eq 0)
        $mkDet = if (-not $mkDizinVar) { 'henuz kayit yok (dizin olusmadi)' }
                 elseif ($engOk24 -gt 0) { "24 saatte 0 makbuz ama engine.log $engOk24 basarili flush/compile sayiyor" }
                 else { 'henuz kayit yok (24 saatte motor kosusu olmadi)' }
        Add-Row 'makbuz (24 saat)' $mkOk $mkDet 'Motor kosuyor ama makbuz yazmiyor: Write-BeyinMakbuz cagrisi flush/compile icinde atlanmis. lib.ps1 Write-BeyinMakbuz ve flush.ps1 Stop-Flush kontrol et.'
    } else {
        $mkGrup = @($mk24 | Group-Object script | Sort-Object Count -Descending | ForEach-Object { "$($_.Name)=$($_.Count)" })
        $mkButce = ($mk24 | Measure-Object -Property budget -Sum).Sum
        Add-Row 'makbuz (24 saat)' $true "$($mk24.Count) kosu: $($mkGrup -join ' ') · butce=$mkButce" 'Ayrinti: beyin makbuz 1'
    }

    # sifir bayt: b>0 -> a=0 (dosya vardi, kosudan sonra bos). 7 gun.
    $mkSifir = New-Object System.Collections.Generic.List[string]
    foreach ($m in $mk7) {
        foreach ($f in @($m.files)) {
            if ($null -eq $f) { continue }
            if ([long]$f.b -gt 0 -and [long]$f.a -eq 0) { $mkSifir.Add("$($f.p) ($($m.script), $($f.b)->0)") }
        }
    }
    Add-Row 'sifir bayt yazimi' ($mkSifir.Count -eq 0) `
        $(if ($mkSifir.Count) { "$($mkSifir.Count) dosya SIFIR BAYTA dustu: $(($mkSifir | Select-Object -First 3) -join '; ')" } else { "7 gunde sifir bayt yazimi yok ($($mk7.Count) makbuz)" }) `
        'Dosya kosudan once doluydu, sonra bos: geri al -> git -C "<vault>" checkout -- <dosya>; sonra ilgili betigin yazma yolunu (Write-BeyinText) incele.'

    # makbuzsuz kosu: makbuz kaydinin basladigi andan itibaren engine.log basari > makbuz basari
    $mkIlk = $null
    foreach ($m in $mk7) { try { $t = [datetime]::Parse($m.ts, [Globalization.CultureInfo]::InvariantCulture); if ($null -eq $mkIlk -or $t -lt $mkIlk) { $mkIlk = $t } } catch { } }
    if ($null -eq $mkIlk) {
        Add-Row 'makbuzsuz kosu' $true 'henuz kayit yok' 'Makbuz kaydi basladiginda engine.log basarilariyla karsilastirilir.'
    } else {
        $engOkMk = MkBasariSay $mkIlk
        $mkOkSay = @($mk7 | Where-Object { $_.outcome -in @('FLUSH_OK', 'COMPILE_OK') }).Count
        $mkFark = $engOkMk - $mkOkSay
        Add-Row 'makbuzsuz kosu' ($mkFark -le 0) `
            $(if ($mkFark -gt 0) { "engine.log $engOkMk basari, makbuz $mkOkSay (fark $mkFark)" } else { "engine.log $engOkMk basari = makbuz $mkOkSay" }) `
            'Bir betik basari logluyor ama makbuz yazmiyor. flush.ps1 / compile.ps1 sonundaki Write-FlushMakbuz / Write-CompileMakbuz cagrisini kontrol et.'
    }
} catch { }

# ============================================================================
# NIYET  (Faz 1B, 2026-09-15)
# ============================================================================
try {
    $nyF = Join-Path $p.ScrState 'niyet.json'
    if (-not (Test-Path -LiteralPath $nyF)) {
        Add-Row 'niyet' $true 'kayitli niyet yok' 'Ileriye donuk hedef kaydetmek icin: beyin niyet "..."  (oturum acilisinda iki ajana da enjekte edilir).'
    } else {
        $nyHepsi = Get-BeyinNiyet -Paths $p -MaxGun 36500
        if (-not $nyHepsi) {
            Add-Row 'niyet' $false 'niyet.json okunamadi/bos' 'beyin niyet -Temizle ile sil, sonra yeniden yaz.'
        } else {
            $nyKisa = [string]$nyHepsi.Text
            if ($nyKisa.Length -gt 50) { $nyKisa = $nyKisa.Substring(0, 47) + '...' }
            $nyGun = [int][math]::Floor($nyHepsi.AgeDays)
            Add-Row 'niyet' ($nyHepsi.AgeDays -le 7) `
                "$nyGun gun$(if ($nyHepsi.Project) { ", proje: $($nyHepsi.Project)" }): $nyKisa$(if ($nyHepsi.AgeDays -gt 7) { ' (BAYAT - enjekte edilmiyor)' })" `
                'Niyet 7 gunden eski: ya yenile (beyin niyet "...") ya temizle (beyin niyet -Temizle). Bayat hedef enjekte edilmez.'
        }
    }
} catch { }

# ============================================================================
# KAYNAK + AKTARIM  (2026-10-04, plan #15)
# ============================================================================
# kaynak: bekcinin ucuz katmani (onbellekli, ~3 ms). Esik asildiysa SORUN degil
# UYARI niteliginde - makinenin durumu motorun hatasi degil; satir yine de
# kirmizi gosterilir ki 'beynim iyi' derken PC bogulmasin. Yetim doktor
# sayisi buraya alinmaz (bekci listeler); ebeveyn izleme bunu kaynaginda kesti.
try {
    $kyEsik = 95; $kyBosta = 120
    try { $kyEsik = [int](Get-BeyinAyar 'BEYIN_BEKCI_COMMIT' '95') } catch { }
    try { $kyBosta = [int](Get-BeyinAyar 'BEYIN_BEKCI_BOSTA_DK' '120') } catch { }
    $ky = Get-BeyinKaynakOzeti -Paths $p -CommitEsik $kyEsik -BostaDk $kyBosta
    if ($ky.Ok) {
        Add-Row 'kaynak' (-not $ky.Esik) `
            ($(if ($ky.EsikNeden) { "neden: $($ky.EsikNeden) · " } else { '' }) +
             "commit %$($ky.CommitYuzde) ($($ky.CommitGB)/$($ky.CommitTavanGB) GB, esik %$kyEsik)" +
             $(if ($ky.OlcumYasiDk -gt 0) { ", olcum $($ky.OlcumYasiDk) dk once" } else { '' }) +
             " · son 24 saatte acilmis oturum: $($ky.AktifOturum) aktif, $($ky.BostaOturum) sessiz ($kyBosta+ dk)") `
            'beyin bekci: bosta oturumlar, yetim doktor, Codex MCP birikimi ve kapatma komutlari (yalniz gosterir, panoya kopyalar). Esik: beyin ayar BEYIN_BEKCI_COMMIT <50-99>'
    } else {
        Add-Row 'kaynak' $true 'Win32_OperatingSystem yanit vermedi' '' -Durum 'OLCULEMEDI'
    }
} catch { }
# aktarim: diger ajana acik soru/handoff. 3 gunden eski acik aktarim SORUN:
# hedef ajan oturum acmiyor ya da blogu gormezden geliyor demektir.
try {
    $akListe = @(Get-BeyinHandoffListe -Paths $p)
    $akEski = @($akListe | Where-Object { try { ((Get-Date) - [datetime]::Parse([string]$_.ts, [Globalization.CultureInfo]::InvariantCulture)).TotalDays -gt 3 } catch { $false } })
    $akClaude = @($akListe | Where-Object { $_.to -eq 'claude' }).Count
    $akCodex  = @($akListe | Where-Object { $_.to -eq 'codex' }).Count
    $akBr = @(Read-DoktorMakbuz -Gun 7 | Where-Object { $_.script -eq 'aktar' -and $_.outcome -eq 'BRIFING_KAYDEDILDI' }).Count
    Add-Row 'aktarim' ($akEski.Count -eq 0) `
        $(if ($akListe.Count -eq 0) { "acik aktarim yok · pano brifingi (7 gun): $akBr" }
          else { "$($akListe.Count) acik (claude'a $akClaude, codex'e $akCodex)$(if ($akEski.Count) { " · $($akEski.Count) tanesi 3 gunden eski: $(($akEski | Select-Object -First 3 | ForEach-Object { $_.id }) -join ', ')" })" }) `
        'beyin aktar (liste) · kapat: beyin aktar -Tamam <id> · gorunum: 10-command-center/aktarimlar.md'
} catch { }
# takim (2026-10-12, takim modu): acik kosular, calisan isci, bekleyen insan onayi. SORUN: 24
# saattir ilerlemeyen acik kosu ya da 1 gunden eski bekleyen onay (kullanici cevap vermemis ya
# da sef unutmus). OLCULEMEDI: motor (team-run.mjs) var ama hic kosu yapilmamis.
try {
    $tkInv = [Globalization.CultureInfo]::InvariantCulture
    $tkD = Get-BeyinTakimDurum -Paths $p
    $tkMotor = $false
    try { $tkKok = Get-BeyinAgentChefKok; $tkMotor = [bool](Test-Path -LiteralPath (Join-Path ([string]$tkKok.Yol) 'scripts\team-run.mjs')) } catch { }
    $tkMinSurum = [version]'1.10.0'
    $tkSurum = $null
    if ($tkKok -and $tkKok.Surum) { try { $tkSurum = [version](([string]$tkKok.Surum -split '[-+]')[0]) } catch { } }
    $tkSurumOk = $null -ne $tkSurum -and $tkSurum -ge $tkMinSurum
    $tkSurumDurum = $(if ($tkSurumOk) { 'OK' } else { 'UYARI' })
    Add-Row 'AgentChef surum uyumu' $tkSurumOk `
        "$(if (-not $tkSurumOk) { 'UYARI: ' })kurulu $($(if ($tkSurum) { $tkSurum.ToString() } else { 'surum okunamadi' })); gereken en az $tkMinSurum" `
        'AgentChef checkout package.json version alanini 1.10.0 veya ustune guncelle.' -Durum $tkSurumDurum
    if (@($tkD.Kosular).Count -eq 0) {
        if ($tkMotor) { Add-Row 'takim' $true 'motor var (team-run.mjs) ama henuz hic kosu yok' 'beyin takim plan ... (bkz. KILAVUZ takim)' -Durum 'OLCULEMEDI' }
        else { Add-Row 'takim' $true 'takim modu kurulu degil (AgentChef 1.5.0+ team-run.mjs bulunamadi); kosu yok' (Get-BeyinAgentChefYokMesaji -Kok $tkKok -Gereken 'AgentChef 1.5.0+') }
    } else {
        $tkBayat = @($tkD.Acik | Where-Object { try { ((Get-Date) - [datetime]::Parse([string]$_.updatedAt, $tkInv)).TotalHours -gt 24 } catch { $false } })
        $tkEskiOnay = @(Get-BeyinOnayBekleyen -Paths $p | Where-Object { $_.Tur -and $(try { ((Get-Date) - [datetime]::Parse([string]$_.ApprovedAt, $tkInv)).TotalDays -gt 1 } catch { $false }) })
        $tkBekleyenOnay = @($tkD.OnayBekleyen | ForEach-Object { "$($_.Tur) $($_.RunId)" })
        Add-Row 'takim' ($tkBayat.Count -eq 0 -and $tkEskiOnay.Count -eq 0) `
            ("$(@($tkD.Acik).Count) kosu acik, $($tkD.Isci) isci calisiyor" +
             $(if ($tkBekleyenOnay.Count) { " · onay bekliyor: $($tkBekleyenOnay -join ', ')" } else { '' }) +
             $(if ($tkBayat.Count) { " · 24 saattir ilerlemeyen: $(($tkBayat | ForEach-Object { $_.runId }) -join ', ')" } else { '' }) +
             $(if ($tkEskiOnay.Count) { " · 1 gunden eski kullanilmamis onay: $(($tkEskiOnay | ForEach-Object { "$($_.Tur) $($_.Id)" }) -join ', ')" } else { '' })) `
            'beyin takim durum · onay: sohbete tek satir "baslat <runId>" / "birlestir <runId>" · takili kosu: beyin takim durdur <runId> · gorunum: 10-command-center/takim.md'
    }
} catch { Add-Row 'takim' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI' }

# ============================================================================
# OLU KAVRAM  (Faz 2C, 2026-09-15)  -  bahcivan.ps1'in kavram bolumu
# -Ozet DISI (2026-10-04, orkestrator karari): tam taramada kosar; -Ozet raporu sonunda 'Atlanan' satirinda anilir.
if (-not $Ozet) {
# ============================================================================
try {
    $bhOut = & (Join-Path $p.Scripts 'bahcivan.ps1') -Vault $Vault -Bolum kavram -Json 2>$null
    $bh = ($bhOut -join "`n") | ConvertFrom-Json
    if (-not $bh -or -not $bh.kavram) {
        Add-Row 'olu kavram' $true 'bahcivan calismadi (makbuz yok ya da kavram klasoru bos)' 'beyin bahcivan'
    } else {
        $bhAday = @($bh.kavram.oluAday).Count
        if (-not $bh.kapsamYeterli) {
            Add-Row 'olu kavram' $true "kapsam $($bh.kapsamGun)/$($bh.gun) gun - olu karari verilemez (canli $($bh.kavram.canli), uyuyor $($bh.kavram.uyuyor), toplam $($bh.kavram.toplam))" 'Makbuz penceresi dolunca (90 gun) bahcivan olu adaylari secebilir. Simdilik yalniz rapor: beyin bahcivan'
        } else {
            Add-Row 'olu kavram' ($bhAday -lt 10) "canli $($bh.kavram.canli), uyuyor $($bh.kavram.uyuyor), olu-aday $bhAday / $($bh.kavram.toplam)" 'Olu aday >=10: beyin bahcivan (liste) sonra beyin bahcivan-uygula (90-archive/86-compiled/concepts/ altina tasir).'
        }
    }
} catch { }
} else { $script:DoktorOzetDisi.Add('olu kavram') }

# ============================================================================
# DISK  (Faz 3E, 2026-09-15)  -  bos alan + copcu'nun son olcumu
# ============================================================================
try {
    # Get-PSDrive may expose null capacity under restricted accounts.
    $dsk = [IO.DriveInfo]::new($env:SystemDrive)
    $totalBytes = $dsk.TotalSize
    $freeBytes = $dsk.AvailableFreeSpace
    if ($totalBytes -le 0 -or $null -eq $freeBytes -or $freeBytes -lt 0) { throw 'disk kapasitesi okunamadi' }
    $bosGB = [math]::Round($freeBytes / 1GB, 1)
    $topGB = [math]::Round($totalBytes / 1GB, 0)
    $cpNot = ''
    $cpF = Join-Path $p.ScrState 'copcu-son.json'
    if (Test-Path -LiteralPath $cpF) {
        try {
            $cp = Get-Content -LiteralPath $cpF -Raw -Encoding UTF8 | ConvertFrom-Json
            $cpGun = [int]((Get-Date) - [datetime]::Parse([string]$cp.ts, [Globalization.CultureInfo]::InvariantCulture)).TotalDays
            $cpNot = " · geri kazanilabilir $([math]::Round([double]$cp.silinebilirMB / 1024, 1)) GB (copcu $cpGun gun once, $($cp.aday) aday)"
        } catch { }
    } else { $cpNot = ' · copcu henuz calismadi' }
    # KULLANICININ YAPABILECEGI BIR SEY YOKSA SATIR KIRMIZI OLMAMALI
    # (2026-09-18). Sabit 20 GB esigi kucuk diskli bir makinede KALICI kirmizi
    # uretiyordu ve onerilen care (beyin copcu) cogu zaman silinecek bir sey
    # bulmuyordu. Doktorun kendi felsefesi ('surekli kirmizi bir satir tum
    # sinyali korlestirir', bkz. 'yedek tazeligi') bu satira uygulanmamisti.
    #
    # Yeni yuklem: 5 GB altinda HER ZAMAN kirmizi (yazmalarin gercekten
    # dustugu taban). 5-20 GB arasi YALNIZCA copcu 2 GB'tan fazla geri
    # kazanilabilir diyorsa - yani gercekten YAPILACAK bir sey varsa.
    $cpGeriMB = -1
    if (Test-Path -LiteralPath $cpF) {
        try { $cpGeriMB = [double](Get-Content -LiteralPath $cpF -Raw -Encoding UTF8 | ConvertFrom-Json).silinebilirMB } catch { $cpGeriMB = -1 }
    }
    $diskOk = $true
    if ($bosGB -lt 5) { $diskOk = $false }
    elseif ($bosGB -lt 20 -and $cpGeriMB -gt 2048) { $diskOk = $false }
    Add-Row 'disk' $diskOk "$bosGB / $topGB GB bos$cpNot" `
        $(if (-not $diskOk) { 'beyin copcu (rapor) sonra beyin copcu-uygula (kalici) - yalniz git''in yok saydigi cikti klasorleri silinir. Copcunun bulacagi bir sey yoksa yer acmak motor disi bir istir.' } else { '' })
} catch { Add-Row 'disk' $true 'Sistem surucusu kapasitesi okunamadi' '' -Durum 'OLCULEMEDI' }

# ============================================================================
# EMBEDDING  (Faz 4F, 2026-09-15)  -  vektor geri getirme sagligi
# ============================================================================
try {
    $emDat = Join-Path $p.ScrState 'kavram-vektor.dat'
    $emTags = Invoke-BeyinOllamaJson -Yol '/api/tags' -TimeoutMs 1500
    if (-not $emTags) {
        Add-Row 'embedding' $true "Ollama yok/kapali: anahtar kelime yolu$(if (Test-Path -LiteralPath $emDat) { ' (vektor indeksi duruyor, Ollama acilinca kullanilir)' })" 'Istege bagli: Ollama kur + ollama pull bge-m3 + beyin gom. Kelime yolu her zaman calisir.'
    } else {
        $emModelVar = [bool](@($emTags.models | Where-Object { ([string]$_.name) -like ($script:BeyinEmbedModel + '*') }).Count)
        if (-not (Test-Path -LiteralPath $emDat)) {
            Add-Row 'embedding' $true "vektor indeksi yok (Ollama var$(if ($emModelVar) { ", $($script:BeyinEmbedModel) yuklu" } else { ", model yok" }))" "beyin gom  (model yoksa once: ollama pull $($script:BeyinEmbedModel))"
        } elseif (-not $emModelVar) {
            Add-Row 'embedding' $false "vektor indeksi var ama '$($script:BeyinEmbedModel)' Ollama'da yok - sorgu gomulemez, kelime yoluna dusuluyor" "ollama pull $($script:BeyinEmbedModel)"
        } else {
            $emMeta = Get-Content -LiteralPath $emDat -Raw -Encoding UTF8 | ConvertFrom-Json
            $emN = @($emMeta.items).Count
            $emDisk = @(Get-ChildItem -LiteralPath (Join-Path $p.Compiled 'concepts') -Filter '*.md' -File -ErrorAction SilentlyContinue).Count
            $emEksik = [math]::Max(0, $emDisk - $emN)
            $emYas = try { [int]((Get-Date) - [datetime]::Parse([string]$emMeta.ts, [Globalization.CultureInfo]::InvariantCulture)).TotalDays } catch { 999 }
            $emBayat = ($emDisk -gt 0 -and ($emEksik / [double]$emDisk) -gt 0.10 -and $emYas -gt 2)
            Add-Row 'embedding' (-not $emBayat) "$emN vektor / diskte $emDisk kavram ($($emMeta.model), $($emMeta.dim)-d, $emYas gun once)$(if ($emEksik) { " · $emEksik eksik" })" 'Eksik %10 ustu ve 2 gunden eski: beyin gom (zamanlayici gece 03:10 kosar).'
        }
    }
} catch { }

# ============================================================================
# GERI GETIRME OLCUMU (2026-10-05): 'beyin geri-getirme-olc' son sonucu. Olcum
# model cagirmaz ama 40 vaka x vektor aramasi ~20-30 sn surer; doktor onu
# KOSMAZ, yalniz .state/geri-getirme-olc.json'u okur. 14 gunden eski ya da
# dusmus sonuc kirmizi.
# ============================================================================
if (-not $Ozet) {
try {
    $ggF = Join-Path $p.ScrState 'geri-getirme-olc.json'
    if (-not (Test-Path -LiteralPath $ggF)) {
        Add-Row 'geri getirme olcumu' $true 'hic olculmedi' 'beyin geri-getirme-olc  (ilk kez -Dondur ile fixture uret; sonra her motor degisikliginde kos)'
    } else {
        $gg = Get-Content -LiteralPath $ggF -Raw -Encoding UTF8 | ConvertFrom-Json
        $ggYas = [int]((Get-Date) - [datetime]::Parse([string]$gg.ts, [Globalization.CultureInfo]::InvariantCulture)).TotalDays
        $ggOk = ([bool]$gg.gecti -and $ggYas -le 14)
        Add-Row 'geri getirme olcumu' $ggOk "vektor rank-1 $($gg.vektor.rank1) / ilk-2 $($gg.vektor.rank2) / bos $($gg.vektor.bos) - kelime rank-1 $($gg.kelime.rank1) ($($gg.vaka) vaka, $ggYas gun once)$(if (-not [bool]$gg.gecti) { ' - DUSTU' })" `
            $(if ($ggYas -gt 14) { 'bayat: beyin geri-getirme-olc' } else { 'beyin geri-getirme-olc  (esik: -Esik; vaka hatalari raporda)' })
    }
} catch { }
} else { $script:DoktorOzetDisi.Add('geri getirme olcumu') }
# GECE GERILEME (1.10.8): gece-olc.ps1 (gom'den sonra) yazar; doktor yalniz okur. 7 gunden eski kayit sayilmaz.
try {
    $grF = Join-Path $p.ScrState 'geri-getirme-gerileme.json'
    if (Test-Path -LiteralPath $grF -PathType Leaf) {
        $gr = Get-Content -LiteralPath $grF -Raw -Encoding UTF8 | ConvertFrom-Json
        $grYas = [int]((Get-Date) - [datetime]::Parse([string]$gr.ts, [Globalization.CultureInfo]::InvariantCulture)).TotalDays
        $grVar = ([bool]$gr.gerileme -and $grYas -le 7)
        Add-Row 'geri getirme gerilemesi' (-not $grVar) "gece olcumu $grYas gun once: $([string]$gr.neden)" `
            $(if ($grVar) { 'beyin geri-getirme-olc ile bak; son motor/indeks degisikligini incele (diger gece isleri engellenmedi)' } else { '' })
    }
} catch { }

# ============================================================================
# ZAMANLANMIS GOREVLER  (Faz 5D, 2026-09-15)
# -Ozet DISI (2026-10-04, orkestrator karari): tam taramada kosar; -Ozet raporu sonunda 'Atlanan' satirinda anilir.
if (-not $Ozet) {
# ============================================================================
try {
    $zg = @(Get-ScheduledTask -TaskPath '\Beyin\' -ErrorAction SilentlyContinue)
    if ($zg.Count -eq 0) {
        Add-Row 'zamanlanmis gorevler' $true 'kurulmamis (motor yalniz oturumlarda calisir)' 'Gece gorevleri icin: beyin zamanla  (derle 03:00, gom 03:10, bagla 03:15, topla 03:20, yedek Paz 03:40, copcu 04:00, bahcivan Paz 04:30, denetle Paz 05:00)'
    } else {
        $zgSorun = New-Object System.Collections.Generic.List[string]
        $zgSon = [datetime]::MinValue
        foreach ($t in $zg) {
            $i = Get-ScheduledTaskInfo -TaskName $t.TaskName -TaskPath '\Beyin\' -ErrorAction SilentlyContinue
            if (-not $i) { continue }
            # NEDEN (2026-09-16 denetim): LastTaskResult UInt32'dir ve zamanlayicinin
            # TUM hata kodlari 0x80000000 ustundedir (0x80070005 erisim yok, 0x8007052E
            # parola, 0x800710E0 operator reddetti, 0x8004131F zaten kosuyor). [int]
            # donusumu tam bu degerlerde firlatiyordu, bos catch yutuyordu ve satir
            # TAMAMEN KAYBOLUYORDU (-Ozet: 'Zamanlayici : -', TANI bir kontrol eksik).
            # Satirin var olma sebebi olan hata sinifi satiri siliyordu.
            $kod = [uint32]$i.LastTaskResult
            if ($kod -notin @(0, 267011, 267009)) { $zgSorun.Add("$($t.TaskName)=$('0x{0:X}' -f $kod)") }
            if ($i.LastRunTime -gt $zgSon) { $zgSon = $i.LastRunTime }
            if ($t.State -eq 'Disabled') { $zgSorun.Add("$($t.TaskName) devre disi") }
        }
        # NEDEN (2026-09-16 denetim): sarmalayici (zamanli-kos.ps1) ESKIDEN her durumda
        # exit 0 veriyordu (2026-09-16 itibariyle KIMLIK_YOK=3, cocuk kodu aynen doner);
        # makbuz yine de ikinci ve aciklayici kaynak: sonuc kodu yalniz sayidir, makbuz
        # notu nedeni tasir. Canli ornek: 2026-09-15 16:25 'derle KIMLIK_YOK (oturum yok,
        # loggedIn=false)' - o gun gorev sonucu 0, satir yesil, gece derleme gunlerce
        # sessizce atlanabilirdi. Ayni gece hem 'beyin-derle=0x3' hem 'derle son kosu
        # KIMLIK_YOK (...)' gorunebilir; bu bilincli: biri zamanlayicinin, digeri motorun
        # tanigi. Son 3 gunde her komutun SON makbuzu okunur; sonuncusu basarisizsa satir
        # kirmizi (toparlaninca kendiliginden yesile doner, eski bir basarisizlik
        # 3 gun kirmizi tutmaz - zamanlayicinin kendi 'son sonuc' anlamiyla ayni).
        # BEKLENEN KUME KARSILASTIRMASI (2026-09-17, olculdu)
        #
        # Bu satir eskiden yalniz KAYITLI gorevlere bakiyordu. Olculen sonuc:
        # zamanla.ps1 sekiz gorev tanimlarken makinede altisi kayitliydi
        # ('bagla' ve 'denetle' 2.3'te eklenmis, 'beyin zamanla' bir daha
        # kosulmamisti) ve satir "6 gorev - son kosu 0 gun once" deyip YESIL
        # basiyordu. Yani surumle gelen her yeni gece gorevi sessizce hic
        # kosmuyordu ve hicbir kontrol bunu soylemiyordu.
        #
        # Beklenen adlar zamanla.ps1'in KENDISINDEN okunur - tek dogruluk
        # kaynagi orasi. Betik CALISTIRILMAZ (yan etkisi var: gorev kaydeder);
        # $GOREVLER blogu metin olarak ayristirilir.
        $zgBeklenen = @()
        try {
            $zgYol = Join-Path $Vault 'kurulum\zamanla.ps1'
            if (Test-Path -LiteralPath $zgYol -PathType Leaf) {
                $zgHam = Get-Content -LiteralPath $zgYol -Raw -Encoding UTF8
                $zgBlok = [regex]::Match($zgHam, '(?s)\$GOREVLER\s*=\s*@\((.*?)\n\)')
                if ($zgBlok.Success) {
                    foreach ($mm in [regex]::Matches($zgBlok.Groups[1].Value, "@\{\s*Ad\s*=\s*'([^']+)'")) {
                        $zgBeklenen += ('beyin-' + $mm.Groups[1].Value)
                    }
                }
            }
        } catch { }
        if ($zgBeklenen.Count -gt 0) {
            $zgKayitli = @($zg | ForEach-Object { [string]$_.TaskName })
            $zgEksik = @($zgBeklenen | Where-Object { $zgKayitli -notcontains $_ })
            if ($zgEksik.Count -gt 0) {
                # 'beyin-yedek' brain-cli bulunamazsa BILEREK kaydedilmez;
                # onu eksik saymak kalici yanlis kirmizi uretirdi.
                #
                # DIKKAT (olculdu 2026-09-17): burada `$cli` OKUNAMAZ - o
                # degisken betigin brain-cli bolumunde, bu satirdan COK SONRA
                # tanimlaniyor. Ilk surum onu okudugu icin kosul HER ZAMAN
                # "mazur" cikiyordu ve gercekten eksik olan yedek gorevi hic
                # raporlanmiyordu; yani kontrolun yakalamasi gereken tek
                # ozel durum tam da gozden kaciyordu. Arama burada, yerinde
                # yapilir.
                $zgCli = $null
                # TEK KAYNAK (2026-09-18): arama lib.ps1'de, burada kopyasi yok.
                $zgCli = (Get-BeyinBrainCli -Vault $Vault).Yol
                $zgYedekMazur = ($zgEksik -contains 'beyin-yedek') -and (-not $zgCli)
                $zgGercekEksik = @($zgEksik | Where-Object { -not ($_ -eq 'beyin-yedek' -and $zgYedekMazur) })
                if ($zgGercekEksik.Count -gt 0) {
                    $zgSorun.Add("$($zgGercekEksik.Count) gorev EKSIK: $($zgGercekEksik -join ', ')")
                }
            }
        }

        $zgSonMk = @{}
        # TELAFI EDILDI (2026-12-18): gece 'derle' dustukten sonra gunduz derleme basariyla
        # bittiyse (COMPILE_OK/COMPILE_BOS) gece hatasi artik acik sorun degildir. Olculdu:
        # 03:00 limit, 05:41 COMPILE_OK; satir yine de 3 gun kirmizi kaliyordu.
        $zgDerleOk = [datetime]::MinValue
        foreach ($m in @(Read-DoktorMakbuz -Gun 3)) {
            if ($m.script -eq 'compile' -and ([string]$m.outcome) -in @('COMPILE_OK', 'COMPILE_BOS')) {
                try { $t0 = [datetime]$m.ts; if ($t0 -gt $zgDerleOk) { $zgDerleOk = $t0 } } catch { }
            }
            if ($m.script -ne 'zamanli' -or -not $m.reason) { continue }
            $zgSonMk[[string]$m.reason] = $m   # dosya+satir sirasi kronolojik: sonuncu kalir
        }
        foreach ($zgAd in @($zgSonMk.Keys | Sort-Object)) {
            $m = $zgSonMk[$zgAd]
            if ($zgAd -in @('derle', 'derle-zorla', 'compile') -and $m.outcome -eq 'ZAMANLI_HATA') {
                $zgMkZaman = [datetime]::MaxValue
                try { $zgMkZaman = [datetime]$m.ts } catch { }
                if ($zgDerleOk -gt $zgMkZaman) { continue }
            }
            if ($m.outcome -eq 'KIMLIK_YOK' -or $m.outcome -eq 'ZAMANLI_HATA') {
                $zgNot = [string]$m.note
                if ($zgNot.Length -gt 80) { $zgNot = $zgNot.Substring(0, 80) + '...' }
                $zgSorun.Add("$zgAd son kosu $($m.outcome)$(if ($zgNot) { " ($zgNot)" })")
            }
        }
        $zgYas = if ($zgSon -gt [datetime]'2000-01-01') { [int]((Get-Date) - $zgSon).TotalDays } else { -1 }
        # 3 gunden uzun hic kosmadi (ve en az bir gorev bir kez kosmus ya da kurulum 3 gunden eski)
        if ($zgYas -gt 3) { $zgSorun.Add("son kosu $zgYas gun once") }
        Add-Row 'zamanlanmis gorevler' ($zgSorun.Count -eq 0) `
            "$($zg.Count)$(if ($zgBeklenen.Count) { "/$($zgBeklenen.Count)" }) gorev · son kosu: $(if ($zgYas -ge 0) { "$zgYas gun once" } else { 'henuz yok' })$(if ($zgSorun.Count) { ' · SORUN: ' + ($zgSorun -join '; ') })" `
            'Gorev EKSIK ise: beyin zamanla  (fikirli, var olanlari bozmaz - surumle gelen yeni gece gorevleri ancak boyle kurulur). Basarisiz sonuc kodu, makbuzda KIMLIK_YOK/ZAMANLI_HATA ya da 3 gundur kosmayan gorev: beyin zamanla -Liste ile bak; beyin makbuz -Gun 3 (nota bak); engine.log [zamanlayici] satirlari; KIMLIK_YOK ise ajanda yeniden oturum ac (claude auth status / codex login status); PC uyuyorsa acilinca kosar (StartWhenAvailable).'
    }
} catch {
    # NEDEN (2026-09-16 denetim): kontrolun kendisi patlarsa satir yok olmasin;
    # '-' yerine kirmizi bir satirla hatanin kendisi gorunsun (eski bos catch
    # tam olarak bu yuzden sessiz kaliyordu).
    if (-not @($rows | Where-Object { $_.Kontrol -eq 'zamanlanmis gorevler' }).Count) {
        Add-Row 'zamanlanmis gorevler' $false "kontrol hatasi: $($_.Exception.Message)" 'Get-ScheduledTask / Get-ScheduledTaskInfo / Read-BeyinMakbuz basarisiz; beyin zamanla -Liste ile elle bak'
    }
}
} else { $script:DoktorOzetDisi.Add('zamanlanmis gorevler') }

# ============================================================================
# KURTARMA (2026-09-10)
# ============================================================================
# NEDEN: doktor 48 seyi denetliyordu ama beynin KENDI KURTARMA YOLUNU hic
# denetlemiyordu. Bu turda somut olarak yasandi: bir betik hatasi kalici bir
# kavram notunu SIFIR BAYTA dusurdu ve dosya yalnizca commit'ten geri alinabildi.
# Yani kurtarma yolu teorik degil, KULLANILAN bir yol - ama saglikli olup
# olmadigini kimse olcmuyordu.
#
# Ayrica bu turda 'yedek alindi' sanilan bir komut aslinda yalniz ONIZLEME
# plani uretmisti (brain-cli backup, --apply olmadan hicbir sey yazmaz).
# Onizlemeyi yedek sanmak, olmayan bir agin ustunde yurumektir.
try {
    $yedekKok = Join-Path $Vault '.brain\backups'
    # IKI YEDEK BICIMI (2026-10-05, kod incelemesi): brain-cli 'backup-<damga>',
    # yerli beyin yedek 'beyin-<damga>' + TAMAM.txt. Eskiden yalniz ilki
    # sayiliyordu; brain-cli olmayan her makinede satir kalici kirmiziydi.
    # TAMAM.txt'siz 'beyin-*' klasoru YARIM yedektir, sayilmaz.
    $yedekler = @(Get-ChildItem -LiteralPath $yedekKok -Directory -ErrorAction SilentlyContinue |
                  Where-Object { ($_.Name -like 'backup-*') -or
                                 ($_.Name -like 'beyin-*' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'TAMAM.txt'))) } |
                  Sort-Object LastWriteTime -Descending)
    if ($yedekler.Count -eq 0) {
        # TAZE KURULUM ISTISNASI (2026-09-17, olculdu): yeni kurulmus bir
        # vault'ta henuz tek bir gunluk log ya da kavram notu yokken "yedek
        # yok" KAYIP degil - kaybedilecek bir sey yok. Ilk icerik dustugu anda
        # satir normal davranisina doner.
        # Ayni kapi: icerik yoksa VE kurulum yeniyse kayip yok. Eski bir
        # vault icerigini arsivlemis olabilir - orada yedeksizlik gercek.
        $korunacakVar = (($dayFiles.Count -gt 0) -or ($conFiles.Count -gt 0) -or ($kurulumGun -gt 7))
        Add-Row 'yedek tazeligi' (-not $korunacakVar) `
            $(if ($korunacakVar -and (($dayFiles.Count -gt 0) -or ($conFiles.Count -gt 0))) { "hic yedek yok ($($dayFiles.Count) gunluk log + $($conFiles.Count) kavram notu korumasiz)" }
              elseif ($korunacakVar) { "hic yedek yok (kurulum $kurulumGun gun once; icerik arsivlenmis ya da tasinmis olabilir)" }
              else { "taze kurulum ($kurulumGun gun): henuz yedeklenecek icerik yok (0 gunluk log, 0 kavram notu)" }) `
            'yedek al: beyin yedek  (brain-cli varsa dagitici onu tercih eder; --apply YOKSA brain-cli yalniz onizleme uretir)'
    } else {
        $sonY  = $yedekler[0]
        $yas   = [int]((Get-Date) - $sonY.LastWriteTime).TotalDays
        # Toplam boyut 34 bin dosyayi gezer (olculdu: 4,9 sn); tazelik karari
        # icin gerekmez. -Ozet'te atlanir, tam tarama gosterir.
        $boyutNot = 'boyut: tam taramada'
        if (-not $Ozet) {
            try { $boyutNot = "toplam $([math]::Round((Get-ChildItem -LiteralPath $yedekKok -Recurse -File -ErrorAction SilentlyContinue |
                                      Measure-Object -Property Length -Sum).Sum / 1MB)) MB" } catch { }
        }
        Add-Row 'yedek tazeligi' ($yas -le 7) `
            "$($yedekler.Count) yedek · en yenisi $yas gun once ($($sonY.Name)) · $boyutNot" `
            'yedek al: beyin yedek'
    }

    # Tek nokta arizasi: yedekler vault'un ICINDE. Vault dizini giderse yedekler
    # de gider. Bunu kirmizi bir satir yapmiyoruz - duzeltmesi kullanicinin
    # karari (uzak depo / harici disk) ve surekli kirmizi bir satir, doktorun
    # tum sinyalini kortelestirir. Ama HER kosuda gorunur kalir.
    $gitResult = Invoke-BeyinGit -Vault $Vault -ArgumentList @('remote') -TimeoutSeconds 15
    $uzak = @($gitResult.Out -split "`r?`n" | Where-Object { $_ })
    $uzakDurum = if ($gitResult.TimedOut) { $gitResult.Err } elseif (-not $gitResult.Ok) { "git hatasi: $($gitResult.Err)" } elseif ($uzak.Count) { $uzak -join ', ' } else { 'YOK (notlar yalniz burada)' }
    $disYedek = $yedekKok -notlike ($Vault + '*')

    # YAYIN DEPOSU (2026-09-10): motor + kurulum ayri bir depoya gonderiliyor
    # ('beyin yayinla'). Bu depo NOT TASIMAZ - onun amaci "bu makineye bir sey
    # olursa ayni kurulumu geri kur" olmaktir, not yedegi degil.
    #
    # Bunu ayirt etmek onemli: yayin deposu varken satirin "uzak depo YOK"
    # demesi yaniltici olurdu (motor aslinda yedekli), "uzak depo var" demesi
    # de yaniltici olurdu (notlar yedekli DEGIL). Ikisi ayri ayri raporlanir.
    $yayinKok = Join-Path (Split-Path $Vault -Parent) ((Split-Path $Vault -Leaf) + '-motor')
    $yayinDurum = 'yok'
    $yayinYas = -1
    if (Test-Path -LiteralPath (Join-Path $yayinKok '.git')) {
        $gitResult = Invoke-BeyinGit -Vault $yayinKok -ArgumentList @('remote') -TimeoutSeconds 15
        $yUzak = @($gitResult.Out -split "`r?`n" | Where-Object { $_ })
        if ($gitResult.TimedOut -or -not $gitResult.Ok) { $yayinDurum = $gitResult.Err; $yUzak = @() }
        elseif ($yUzak.Count) {
            $yayinDurum = 'uzakta'
            try {
                $gitResult = Invoke-BeyinGit -Vault $yayinKok -ArgumentList @('log','-1','--format=%cI') -TimeoutSeconds 15
                $sonC = ([string]$gitResult.Out).Trim()
                if ($gitResult.Ok -and $sonC) { $yayinYas = [int]((Get-Date) - [datetime]::Parse($sonC)).TotalDays }
                elseif (-not $gitResult.Ok) { $yayinDurum = $gitResult.Err }
            } catch { }
        } else { $yayinDurum = 'yerel (uzak ayarlanmamis)' }
    }

    $yayinMetin = switch ($yayinDurum) {
        'yok'     { 'motor yayini YOK' }
        'uzakta'  { "motor yayini uzakta$(if ($yayinYas -ge 0) { " ($yayinYas gun once)" })" }
        default   { "motor yayini $yayinDurum" }
    }

    Add-Row 'kurtarma yedekliligi' $true `
        "$yayinMetin · vault uzak deposu: $uzakDurum · yedekler $(if ($disYedek) { 'vault DISINDA' } else { 'vault ICINDE (.brain\backups)' })" `
        $(if ($yayinDurum -eq 'yok') {
              'Motor ve kurulum hicbir yere gonderilmemis: bu makineye bir sey olursa kurulumu sifirdan yazmak gerekir. Cozum: beyin yayinla -Uygula -Gonder'
          } elseif ($yayinYas -gt 30) {
              "Motor yayini $yayinYas gundur guncellenmemis; diskteki motor ile yayindaki farkli olabilir. Cozum: beyin yayinla -Uygula -Gonder"
          } elseif (-not $uzak.Count -and -not $disYedek) {
              'BILGI: motor yedekli ama NOTLAR degil - notlarin tek kopyasi bu makinede. Bu bilincli bir tercihti (notlar disari cikmiyor). Ek guvence istersen .brain\backups klasorunu periyodik olarak baska bir diske kopyala.'
          } else { '' })

    # Calisan kod ile commit edilmis kod ayni mi. Bu turda motor 2.1.2 bir sure
    # tamamen commit edilmemis halde calisti; o pencerede bir dosya bozulsaydi
    # geri alinacak bir surum YOKTU.
    # NEDEN (2026-09-16 denetim): yalniz motor/ bakiliyordu; kurulum/ (kur.ps1, her
    # zamanli gorevin gectigi beyin.ps1 dagiticisi, zamanla.ps1, iskelet) de motor
    # kodudur (BOM/parse taramasi ve yayinla.ps1 oyle sayar) ama kapsam disiydi.
    # Olculdu: kurulum altinda degismis dosya varken satir 'calisan kod = commit
    # edilmis kod' diyordu; dagitici bozuk kalsa geri alinacak surum olmazdi.
    $gitResult = Invoke-BeyinGit -Vault $Vault -ArgumentList @('status','--porcelain','--','motor','kurulum') -TimeoutSeconds 15
    $kirli = @($gitResult.Out -split "`r?`n" | Where-Object { $_ })
    # Yalniz satir sonu farkli dosya kod degisikligi degildir (2026-12-16): 5 'commit
    # edilmemis' dosyanin 3'u boyleydi. Karsilastirma basarisizsa hepsi sayilir.
    $yalnizSon = 0
    if ($gitResult.Ok -and $kirli.Count) {
        $farkSonuc = Invoke-BeyinGit -Vault $Vault -ArgumentList @('diff','HEAD','--ignore-cr-at-eol','--numstat','--','motor','kurulum') -TimeoutSeconds 15
        if ($farkSonuc.Ok) {
            $farkli = @($farkSonuc.Out -split "`r?`n" | Where-Object { $_ } | ForEach-Object { ($_ -split "`t", 3)[-1] })
            $gercek = @($kirli | Where-Object { $_ -notmatch '^ M ' -or $farkli -contains $_.Substring(3) })
            $yalnizSon = $kirli.Count - $gercek.Count
            $kirli = $gercek
        }
    }
    Add-Row 'motor kodu commit edildi mi' ($gitResult.Ok -and $kirli.Count -eq 0) `
        $(if ($gitResult.TimedOut) { 'git zaman asimi (15sn)' } elseif (-not $gitResult.Ok) { "git hatasi: $($gitResult.Err)" } elseif ($kirli.Count) { "$($kirli.Count) motor/kurulum dosyasi commit edilmemis: $((($kirli | Select-Object -First 4) | ForEach-Object { ($_ -split '\s+', 3)[-1] }) -join ', ')" } else { "calisan kod = commit edilmis kod (motor + kurulum)$(if ($yalnizSon) { "; $yalnizSon dosyada yalniz satir sonu farki" })" }) `
        'git status komutu hata verdi veya zaman asimina ugradiysa yeniden dene; kod degisikliklerini gozden gecir.'

    # BEKLEYEN STASH (2026-12-16): 'git pull --autostash' geri uygulanamayinca degisiklikler
    # stash'te kalir ve hicbir sey bunu soylemez; 34 katalog satiri boyle gorunmez olmustu.
    $gitResult = Invoke-BeyinGit -Vault $Vault -ArgumentList @('stash','list','--format=%gd %gs') -TimeoutSeconds 15
    $bekleyen = @($gitResult.Out -split "`r?`n" | Where-Object { $_ })
    if ($gitResult.Ok) {
        Add-Row 'bekleyen stash' ($bekleyen.Count -eq 0) `
            $(if ($bekleyen.Count) { "$($bekleyen.Count) kayit: $((@($bekleyen | Select-Object -First 3)) -join ', ')" } else { 'yok' }) `
            'git stash show --stat ile bak; icindekiler dosyalarda varsa git stash drop, yoksa eksik dosyayi geri al.'
    }
} catch { }

# ============================================================================
# OBSIDIAN YUZEYI
# ============================================================================
$bases = @(Get-ChildItem -LiteralPath (Join-Path $Vault '10-command-center') -Filter '*.base' -File -ErrorAction SilentlyContinue)
# DAVRANISSAL KONTROL (2026-09-10): satir yalnizca DOSYA SAYIYORDU ve iki olu
# base'i haftalarca 'OK' diye rapor etti (gunluk-loglar 0 satir gosteriyordu,
# kavramlar 79 nottan 3'unu). Artik her base'in filtresi klasordeki notlarin
# frontmatter'ina karsi sinaniyor.
$baseSorun = New-Object System.Collections.Generic.List[string]
foreach ($b in $bases) {
    try {
        $bc = Get-Content -LiteralPath $b.FullName -Raw -Encoding UTF8
        $mk = [regex]::Match($bc, 'file\.inFolder\("([^"]+)"\)')
        if (-not $mk.Success) { continue }
        $klasor = Join-Path $Vault ($mk.Groups[1].Value -replace '/', '\')
        if (-not (Test-Path -LiteralPath $klasor)) {
            # TAZE VAULT ISTISNASI: hicbir gunluk log yoksa beyin daha yeni
            # kurulmus demektir; motorun henuz uretmedigi bir klasorun yoklugu
            # ARIZA DEGILDIR. Ilk kurulumda bu satir kirmizi yaniyordu ve yeni
            # kullaniciya "bir sey bozuk" izlenimi veriyordu.
            $hicLogVar = @(Get-ChildItem -LiteralPath $p.Daylogs -Filter '*.md' -File -ErrorAction SilentlyContinue).Count
            if ($hicLogVar -eq 0) { continue }
            $baseSorun.Add("$($b.Name): klasor yok"); continue
        }
        $notlar = @(Get-ChildItem -LiteralPath $klasor -Recurse -Filter '*.md' -File -ErrorAction SilentlyContinue)
        if ($notlar.Count -eq 0) { continue }
        foreach ($fm in [regex]::Matches($bc, '''\s*([A-Za-z_][A-Za-z0-9_.]*)\s*==\s*"([^"]+)"\s*''')) {
            $alan = $fm.Groups[1].Value; $deger = $fm.Groups[2].Value
            $es = 0
            foreach ($n in $notlar) {
                $nc = Get-Content -LiteralPath $n.FullName -TotalCount 25 -Encoding UTF8 -ErrorAction SilentlyContinue
                if ($nc -and ($nc -join "`n") -match ("(?m)^" + [regex]::Escape($alan) + ':\s*"?' + [regex]::Escape($deger) + '"?\s*$')) { $es++ }
            }
            if ($es -eq 0) { $baseSorun.Add("$($b.Name): '$alan == $deger' hicbir notla eslesmiyor ($($notlar.Count) not)") }
            elseif ($es -lt [math]::Ceiling($notlar.Count * 0.1)) { $baseSorun.Add("$($b.Name): '$alan == $deger' yalniz $es/$($notlar.Count) not") }
        }
    } catch { }
}
# ============================================================================
# MOTOR GUNCELLIGI  (2026-09-17)  -  yayinlanan surumle arasindaki fark
# ============================================================================
# NEDEN: 'surum tutarliligi' yalniz vault ICINDEKI iki damgayi karsilastirir
# (current-context ile .beyin-version). Baska bir makineye kurulmus bir motorun
# GERIDE kaldigini hicbir kontrol soylemiyordu; kullanici ancak bir hatayla
# karsilasinca fark ediyordu.
#
# ASLA KALICI KIRMIZI DEGIL: ag yoksa, depo erisilemezse ya da bu vault yayinin
# KAYNAGI ise yesil doner ve sebebini yazar.
#
# AG MALIYETI: tam doktorda gunde EN FAZLA bir kez, 2500 ms tavanla. '-Ozet'
# (yani 'beyin durum') hicbir zaman aga cikmaz, yalniz onbellegi okur - durum
# komutu en sik kullanilan komut ve gecikmemeli.
try {
    $guKaynak = Test-Path -LiteralPath (Join-Path $Vault 'kurulum\DEPO-README.md')
    $guYerel  = 'bilinmiyor'
    $guSv = Join-Path $Vault '.beyin-version'
    if (Test-Path -LiteralPath $guSv -PathType Leaf) {
        try { $guYerel = (Get-Content -LiteralPath $guSv -Raw -Encoding UTF8).Trim() } catch { }
    }

    if ($guKaynak) {
        Add-Row 'motor guncelligi' $true "bu vault yayinin KAYNAGI (surum $guYerel) - guncelleme ters yonde calisir" `
            'Kaynak vault guncellenmez, yayinlanir: beyin yayinla -Uygula -Gonder'
    } else {
        $guCache = Join-Path $p.ScrState 'uzak-surum.txt'
        $guUzak = ''; $guYas = 9999
        $guCurlKod = 0      # 0 = hic denenmedi
        $Dal = 'main'
        # Depo adresi AYARDAN gelir: motoru fork eden biri kendi deposunu
        # gosterebilmeli, yoksa hem 'beyin guncelle' hem bu satir sonsuza dek
        # bizim depomuza bakar (inceleme 2026-09-17).
        $guDepo = Get-BeyinAyar 'BEYIN_DEPO' (Get-BeyinAyarVars 'BEYIN_DEPO')
        $guDepo = ([string]$guDepo).TrimEnd('/')
        if ($guDepo.EndsWith('.git', [StringComparison]::OrdinalIgnoreCase)) { $guDepo = $guDepo.Substring(0, $guDepo.Length - 4) }
        if (Test-Path -LiteralPath $guCache -PathType Leaf) {
            try {
                $parca = ((Get-Content -LiteralPath $guCache -Raw -Encoding UTF8).Trim() -split "`t")
                if ($parca.Count -ge 2) {
                    $guYas = [int]((Get-Date) - [datetime]::Parse($parca[0], [Globalization.CultureInfo]::InvariantCulture)).TotalHours
                    $guUzak = $parca[1]
                }
            } catch { }
        }
        # Tazeleme yalnizca TAM doktorda ve onbellek 24 saatten eskiyse.
        if ((-not $Ozet) -and $guYas -ge 24) {
            try {
                # github.com/<kullanici>/<depo> -> raw.githubusercontent.com/<kullanici>/<depo>/<dal>
                $guUrl = ($guDepo -replace '^https?://github\.com/', 'https://raw.githubusercontent.com/') + "/$Dal/.beyin-version"
                $guTmp = Join-Path $env:TEMP ('beyin-uzak-surum-' + [guid]::NewGuid().ToString('N') + '.txt')
                # curl.exe: Windows 10+ ile gelir. Inline PowerShell + WebClient
                # KULLANILMAZ - o kombinasyonu bazi guvenlik urunleri
                # kotucul bir kalip sayip engelliyor (olculdu).
                # BAYAT $LASTEXITCODE (2026-10-05): curl.exe yoksa '&' CommandNotFound yutulur ve
                # onceki native cagrinin (git grep) kodu okunurdu. Once sifirla, curl yoksa 127.
                $global:LASTEXITCODE = 0
                if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
                    & curl.exe -fsSL --max-time 3 -o $guTmp $guUrl 2>$null | Out-Null
                    $guCurlKod = $LASTEXITCODE
                } else { $guCurlKod = 127 }
                if ($guCurlKod -eq 0 -and (Test-Path -LiteralPath $guTmp)) {
                    $t = (Get-Content -LiteralPath $guTmp -Raw -Encoding UTF8).Trim()
                    if ($t -match '^\d+\.\d+') {
                        $guUzak = $t; $guYas = 0
                        Write-BeyinText -Path $guCache -Text ("{0}`t{1}" -f (Get-Date).ToString('yyyy-MM-ddTHH:mm:ssK', [Globalization.CultureInfo]::InvariantCulture), $t)
                    } else {
                        $guCurlKod = -1   # indi ama surum gibi durmuyor
                    }
                }
                Remove-Item -LiteralPath $guTmp -Force -ErrorAction SilentlyContinue
            } catch { }
        }

        if ($guDepo -notmatch '^https?://github\.com/') {
            # raw.githubusercontent donusumu yalniz GitHub icin gecerli.
            Add-Row 'motor guncelligi' $true "yerel surum $guYerel - depo GitHub disi ($guDepo), surum karsilastirmasi yapilamadi" `
                'GitHub disi bir depoda guncelligi elle kontrol et; beyin guncelle yine de calisir.'
        } elseif (-not $guUzak) {
            # curl cikis kodu ayirimi: 22 = sunucu CEVAP VERDI ama HTTP 4xx/5xx
            # (depo yok, ozel ya da dal adi yanlis) -> bu bir SORUN, 'ag yok'
            # degil. 6/7/28/35 = DNS/baglanti/zaman asimi/TLS -> gercekten ag
            # yok, yesil. 0 = hic denenmedi (-Ozet ya da onbellek taze).
            $guHttp = ($guCurlKod -eq 22)
            Add-Row 'motor guncelligi' (-not $guHttp) `
                $(if ($guHttp) { "yerel surum $guYerel - UZAK DEPO OKUNAMIYOR (HTTP hatasi): depo yok, ozel ya da '$Dal' dali yanlis. 'beyin guncelle' bu haliyle calismaz." }
                  elseif ($guCurlKod -eq -1) { "yerel surum $guYerel - uzak dosya indi ama surum gibi durmuyor" }
                  else { "yerel surum $guYerel - uzak surum bilinmiyor (ag yok ya da kontrol edilmedi)" }) `
                $(if ($guHttp) { 'Depo adresini kontrol et; ozel depoda guncelleme calismaz (curl kimlik dogrulamiyor). Yerel yayin: beyin yayinla -Uygula -Gonder' }
                  else { 'Istege bagli: beyin guncelle -KuruCalisma  (ne degisecegini yazmadan gosterir)' })
        } elseif ($guUzak -eq $guYerel) {
            Add-Row 'motor guncelligi' $true "guncel: $guYerel (uzak kontrol $guYas saat once)" ''
        } else {
            Add-Row 'motor guncelligi' $false "yerel $guYerel - yayinda $guUzak (uzak kontrol $guYas saat once)" `
                'beyin guncelle   (once: beyin guncelle -KuruCalisma; notlara dokunmaz, yalniz motor/kurulum yazilir)'
        }
    }
} catch { }

# ============================================================================
# AYAR DOSYASI  (2026-09-17)  -  ~\.beyin\ayar.json saglikli mi
# ============================================================================
# NEDEN: ayar dosyasi FAIL-OPEN okunur (bozuksa motor durmaz, varsayilana
# duser). Bu dogru davranis, ama sessiz: kullanici bir ayar yazdigini sanip
# varsayilanla calisabilir. Bu satir o sessizligi bozar.
#
# NEDEN KENDI AYRISTIRICISI YOK (inceleme 2026-09-17, kosarak dogrulandi):
# bu satirin ilk surumu ayar dosyasini KENDI regex'iyle okuyordu ve o regex
# IgnoreCase idi; lib.ps1'inki degil. Olculen sonuc: {"beyin_ozetleyici":"codex"}
# yazildiginda doktor "1 ayar yazili - OK" derken motor o satiri YOK SAYIP
# 'auto' yukluyordu. Yani satir, kirmak icin eklendigi sessiz uyusmazligin
# tam ustune "gecerli" damgasi basiyordu. Ikinci ayrisma: doktor butceye
# yalniz `^\d+$` bakiyordu, 0 geciyordu - butce 0 her model cagrisini
# reddeder ve TUM ozetleme sessizce durur, doktor tamamen yesil kalirdi.
# Artik tek ayristirici ve tek kural kumesi lib.ps1'de; doktor onu CAGIRIR.
try {
    $ayD = Get-BeyinAyarDenetim
    if (-not $ayD.Var) {
        Add-Row 'ayar dosyasi' $true 'yok - tum ayarlar varsayilan (normal)' `
            'Ayarlari gormek/degistirmek icin: beyin ayar'
    } else {
        # Ortam degiskeni ayar dosyasini EZER: sessiz sasirtma kaynagi, soylenir.
        $ayEzen = New-Object System.Collections.Generic.List[string]
        foreach ($k in @($ayD.Tablo.Keys)) {
            $ev = [Environment]::GetEnvironmentVariable([string]$k)
            if ($ev -and $ev -ne [string]$ayD.Tablo[$k]) { $ayEzen.Add([string]$k) }
        }
        $aySorun = @($ayD.Sorunlar)
        $ayNot = "$($ayD.Sayi) ayar yazili"
        if ($ayEzen.Count -gt 0) { $ayNot += " · ortam degiskeni EZIYOR: $($ayEzen -join ', ')" }
        Add-Row 'ayar dosyasi' ($aySorun.Count -eq 0) "$ayNot$(if ($aySorun.Count) { ' · ' + ($aySorun -join ' · ') })" `
            'beyin ayar   (gecersiz degeri duzelt ya da: beyin ayar <ad> -Sil)'
    }
} catch {
    # Denetim fonksiyonu yoksa/patlarsa satir KIRMIZI olmaz: ayar dosyasi
    # zorunlu degil ve motor onsuz tam calisir.
    Add-Row 'ayar dosyasi' $true "kontrol edilemedi: $($_.Exception.Message)" 'beyin ayar'
}

Add-Row 'Obsidian Bases' (($bases.Count -ge 1) -and ($baseSorun.Count -eq 0)) `
    $(if ($baseSorun.Count) { $baseSorun -join ' | ' } elseif ($bases.Count) { "$($bases.Count) base, filtreler notlarla eslesiyor" } else { 'base gorunumu yok' }) `
    'base filtresini notlarin gercek frontmatter alanina cevir (or. type == "session-summary", tags.contains("derlenmis"))'

$dash = Join-Path $Vault '10-command-center\dashboard.md'
$dashOk = $false
if (Test-Path -LiteralPath $dash) {
    $dc = Get-Content -LiteralPath $dash -Raw -Encoding UTF8
    $dashOk = (Test-BeyinMatch -Text $dc -Pattern '85-daylogs') -and (Test-BeyinMatch -Text $dc -Pattern '86-compiled')
}
Add-Row 'dashboard baglantilari' $dashOk `
    $(if ($dashOk) { 'makine bolgeleri dashboard''da gorunuyor' } else { 'dashboard makine bolgelerini gostermiyor' }) `
    'dashboard.md icine makine bolgesi bolumu ekle'

# ============================================================================
# DERIN: canli testler
# ============================================================================
if ($Derin) {
    # ============================================================================
    # UPSTREAM TAKIBI
    # ----------------------------------------------------------------------------
    # Bu motoru bir yukari akis deposundan turettiysen, oradaki duzeltmeleri
    # FARK ETME mekanizmasi olmadan "takip edecegim" bir dilekten ibarettir.
    # Olculdu: takip edilmeyen bir yukari akista dort commit gozden kacti ve
    # biri yerel motorda gercek bir kusuru ortaya cikardi.
    #
    # ISTEGE BAGLIDIR: yalniz .state\upstream-takip.json dosyasini kendin
    # olusturursan calisir - {"repo":"<sahip>/<depo>","reviewedSha":"<sha>"}.
    # Dosya yoksa kontrol sessizce atlanir; varsayilan durum budur.
    #
    # AG CAGRISI OLDUGU ICIN yalnizca -Derin altinda. Cevrimdisi olmak ya da gh
    # bulunmamak SORUN degildir: "kontrol edilemedi" der, gecer. Bir tani aracinin
    # ag yok diye kirmizi yanmasi, kendisi gurultu olur.
    # ============================================================================
    $takipDosya = Join-Path $p.ScrState 'upstream-takip.json'
    if (Test-Path -LiteralPath $takipDosya) {
        $takip = $null
        try { $takip = Get-Content -LiteralPath $takipDosya -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
        if ($takip -and $takip.repo -and $takip.reviewedSha) {
            if ((Get-Command Resolve-BeyinCli -ErrorAction SilentlyContinue) -and (Resolve-BeyinCli -Ad 'gh')) {
                # SADE --jq KULLANILIYOR ve bu bir olcum karari.
                # Ilk surum tek cagrida hem sha hem baslik cekiyordu:
                #     --jq '.[] | "\(.sha[0:7]) \(.commit.message | split("\n")[0])"'
                # Olculdu: bu ifade PowerShell'in argüman aktarimindan sag
                # cikmiyor, gh exit 1 veriyor ve kontrol "kontrol edilemedi"
                # diye SESSIZCE devre disi kaliyordu - yani faydali gorunup is
                # yapmayan bir kontrol. Ayni cagri '.[].sha' ile exit 0 veriyor.
                # Basliklar gerekiyorsa ayri, basit cagrilarla aliniyor.
                $shalar = $null
                $prevEap = $ErrorActionPreference
                try {
                    $ErrorActionPreference = 'Continue'
                    # G19: gh mutlak yolla ve dar env ile (Invoke-BeyinCli).
                    $ghR = Invoke-BeyinCli -Ad 'gh' -Arguments @('api', ("repos/{0}/commits?per_page=20" -f $takip.repo), '--jq', '.[].sha') -TimeoutMs 20000 -Vault $Vault
                    $shalar = $(if ($ghR.Kod -eq 0) { @($ghR.Out -split '\r?\n' | Where-Object { $_ }) } else { $null })
                    $global:LASTEXITCODE = $ghR.Kod
                } finally { $ErrorActionPreference = $prevEap }

                if ($LASTEXITCODE -eq 0 -and $shalar) {
                    $liste = @($shalar | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
                    $idx = -1
                    for ($i = 0; $i -lt $liste.Count; $i++) {
                        if ($liste[$i].StartsWith($takip.reviewedSha)) { $idx = $i; break }
                    }
                    if ($idx -lt 0) {
                        Add-Row 'upstream takibi' $true `
                            "incelenen $($takip.reviewedSha) son $($liste.Count) commit icinde yok (cok geride olabilir)" `
                            'upstream-takip.json icindeki reviewedSha guncel mi kontrol et'
                    } elseif ($idx -eq 0) {
                        Add-Row 'upstream takibi' $true "guncel ($($takip.repo) @ $($takip.reviewedSha))"
                    } else {
                        # Yalniz ilk uc yeni commit'in basligini cek - her biri ayri, sade cagri.
                        $basliklar = New-Object System.Collections.Generic.List[string]
                        foreach ($sha in $liste[0..([Math]::Min(2, $idx - 1))]) {
                            $msg = $null
                            try {
                                $ErrorActionPreference = 'Continue'
                                $ghM = Invoke-BeyinCli -Ad 'gh' -Arguments @('api', ("repos/{0}/commits/{1}" -f $takip.repo, $sha), '--jq', '.commit.message') -TimeoutMs 20000 -Vault $Vault
                                $msg = $(if ($ghM.Kod -eq 0) { @($ghM.Out -split '\r?\n' | Where-Object { $_ }) } else { $null })
                            } catch { } finally { $ErrorActionPreference = $prevEap }
                            $ilkSatir = if ($msg) { (@($msg)[0]) } else { '(baslik alinamadi)' }
                            $basliklar.Add(('{0} {1}' -f $sha.Substring(0, 7), $ilkSatir))
                        }
                        Add-Row 'upstream takibi' $false `
                            "$idx yeni commit: $($basliklar -join ' | ')" `
                            'her birini yerel motora karsi SINA, sonra upstream-takip.json icindeki reviewedSha degerini guncelle'
                    }
                } else {
                    Add-Row 'upstream takibi' $true 'kontrol edilemedi (ag yok veya gh yetkisiz) - sorun degil'
                }
            } else {
                Add-Row 'upstream takibi' $true 'gh CLI yok, kontrol atlandi'
            }
        }
    }

    # ARKA UC BAGIMSIZ (2026-09-18 denetimi). Eskiden kapi 'if ($claude)' idi:
    # yalniz-Codex bir makinede duman testi HIC kosmuyor, satir tabloya HIC
    # eklenmiyor ve butceden hicbir sey harcanmiyordu. Oysa Invoke-BeyinModel
    # zaten codex'e dusuyor (lib.ps1 Get-BeyinModelBackend) - yani AGENTS.md ve
    # SKILL.md'nin "claude yoksa codex exec" vaadi DOGRUYDU, kodu tek satirlik
    # bu kapi yalanliyordu. Belgeye degil KODA dokunuldu.
    $arkaUc = ''
    try { $arkaUc = [string](Get-BeyinModelBackend) } catch { $arkaUc = '' }
    if ($arkaUc) {
        $r = Invoke-BeyinModel -Prompt 'Yalniz su kelimeyi yaz: PONG' -Paths $p -Model 'haiku' -TimeoutSeconds 120
        $rUc = if ($r.PSObject.Properties['Backend'] -and $r.Backend) { [string]$r.Backend } else { $arkaUc }
        Add-Row "model duman testi ($rUc)" ($r.Ok -and (Test-BeyinMatch -Text $r.Out -Pattern 'PONG')) `
            $(if ($r.Ok) { "yanit alindi: $(($r.Out -replace '\s+',' ').Trim())" } else { "basarisiz: $($r.Reason) (exit=$($r.ExitCode))" }) `
            'oturum limiti veya kimlik dogrulama sorunu olabilir'
    } else {
        # Arka uc YOKLUGU hata degil: motor ozetleme disinda tam calisir.
        Add-Row 'model duman testi' $true 'ne claude ne codex CLI var - duman testi atlandi (butce harcanmadi)' ''
    }

    # brain-cli sema + denetim
    #
    # TASINABILIRLIK (2026-09-10): eskiden IKI mutlak yol gomuluydu
    # (kullanicinin masaustundeki bir arac klasoru). Baska bir makinede ya da
    # codex-chef baska bir yere klonlandiginda bu satir sessizce dusuyor ve
    # 'vault sema' kontrolu hicbir sey denetlemeden gecmis gorunuyordu.
    #
    # brain-cli ZORUNLU DEGILDIR: motor onsuz tam calisir, bu yalnizca ek bir
    # dogrulama katmanidir. Bulunamazsa satir bunu ACIKCA soyler - sessizce
    # yesil gostermez.
    #
    # Kesif sirasi: BEYIN_BRAIN_CLI ortam degiskeni > vault yani sira >
    # bilinen depo duzenleri (kullanici profiline gore) > PATH uzerinde komut.
    # TEK KAYNAK (2026-09-18): arama lib.ps1 Get-BeyinBrainCli'de. Eskiden bu
    # blok dortuncu kopyaydi ve BEYIN_BRAIN_CLI AYARINI hic okumuyordu.
    $bc = Get-BeyinBrainCli -Vault $Vault
    $cli = $bc.Yol
    if (-not $cli) {
        $g = Get-Command 'brain-cli' -ErrorAction SilentlyContinue
        if ($g) { $cli = $g.Source }
    }
    if (-not $cli) {
        Add-Row 'vault sema (brain-cli)' $true "brain-cli bulunamadi - bu kontrol ATLANDI (motor onsuz tam calisir)$(if ($bc.Belirsiz) { ' · ' + $bc.Belirsiz })" `
            'brain-cli bu depoda gelmez; elinde varsa: beyin ayar BEYIN_BRAIN_CLI <brain-cli.mjs yolu>'
    }
    if ($cli -and (Get-Command node -ErrorAction SilentlyContinue)) {
        try {
            $t = $Vault.Replace('\', '/')
            $out = (& node $cli status --target $t --json 2>&1 | Out-String)
            $j = $out | ConvertFrom-Json
            Add-Row 'vault sema (brain-cli)' ([bool]$j.ok) "hata: $(@($j.errors).Count)" `
                $(if (-not $j.ok) { 'sema-goc.ps1 ile frontmatter''i tasi' } else { '' })

            $out2 = (& node $cli audit --target $t --json 2>&1 | Out-String)
            $j2 = $out2 | ConvertFrom-Json
            $bl = @($j2.relationships.brokenLinks).Count
            Add-Row 'kirik link (brain-cli)' ($bl -eq 0) "kirik link: $bl, orphan: $(@($j2.relationships.orphanNotes).Count)" `
                $(if ($bl) { 'motor kaynakli linkleri duzelt' } else { '' })
        } catch {
            # TANI ARACININ KENDI KOR NOKTASI (2026-09-18 denetimi):
            # eskiden burada $true basiliyordu - yani brain-cli PATLADIGINDA
            # satir YESIL ve Duzeltme metni BOS oluyordu. Ustelik ayni catch
            # 'kirik link' satirini da yutuyordu: o satir tabloya HIC
            # eklenmiyordu ve kimse yoklugunu fark etmiyordu.
            $bcHata = [string]$_.Exception.Message
            Add-Row 'vault sema (brain-cli)' $false "calistirilamadi: $bcHata" `
                "brain-cli cagrisi dustu. Elle dene: node --version  ·  node ""$cli"" status --target ""$($Vault.Replace('\','/'))"" --json   Surekli duserse: beyin ayar BEYIN_BRAIN_CLI -Sil (kontrol atlanir, motor onsuz tam calisir)"
            Add-Row 'kirik link (brain-cli)' $false "calistirilamadi: $bcHata" `
                'Ayni brain-cli cagrisina bagli; ustteki satirin caresi bunu da cozer.'
        }
    }
}

# ============================================================================
# TAKIM KOSULARI VE WORKTREE YASI (1.10.7): YALNIZ RAPOR, hicbir sey silinmez.
# Durdurulmus (aborted) kosularin worktree klasorleri diskte kalabilir; kullanici
# karar verir (beyin takim / git worktree remove).
# ============================================================================
try {
    $tw = Get-BeyinTakimWorktreeRaporu -Paths $p
    Add-Row 'takim kosulari (rapor)' ($tw.EskiWorktree -eq 0) $tw.Satir `
        $(if ($tw.EskiWorktree -gt 0) { 'Yalniz rapor: eski worktree''leri gozden gecir (git worktree list / beyin takim durum); motor silmez.' } else { '' })
} catch { Add-Row 'takim kosulari (rapor)' $true "olculemedi: $($_.Exception.Message)" '' -Durum 'OLCULEMEDI' }
# Acilis uyarisiyla AYNI kural (Get-BeyinBakimUyarisi): yedek > 7 gun, derleme > 26 saat.
try {
    $bkD = Get-BeyinBakimUyarisi -Paths $p
    Add-Row 'bakim zamanlamasi' (-not $bkD) $(if ($bkD) { $bkD -replace '^\[Hafiza\] UYARI bakim: ', '' } else { 'yedek <= 7 gun, derleme <= 26 saat' }) `
        $(if ($bkD) { 'beyin yedek / beyin zamanla (gorevler kosmuyorsa: makine gece yeniden basladi ya da oturum kapaliydi mi? telafi: motor\scripts\telafi.ps1 -Uygula; beyin-telafi gorevi oturum acilisinda/kilit acilisinda bunu kendisi yapar)' } else { '' })
} catch { }

# ============================================================================
# RAPOR
# ============================================================================
if ($Ozet) {
    # "Beynim ne durumda?" - tek komut, 8-12 satir, model cagrisi yok.
    $bad = @($rows | Where-Object { $_.Durum -eq 'SORUN' })
    $olc = @($rows | Where-Object { $_.Durum -eq 'OLCULEMEDI' })
    function Detay([string]$ad) { $x = @($rows | Where-Object { $_.Kontrol -eq $ad }); if ($x.Count) { if ($x[0].Durum -eq 'OLCULEMEDI') { return '? ' + $x[0].Detay }; return $x[0].Detay }; if ($script:DoktorOzetDisi -contains $ad) { return '-Ozet''te kosmaz (tam tarama)' }; return 'bilinmiyor' }
    "BEYIN DURUMU  ($((Get-Date).ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)))  ·  motor v$(Get-BeyinVersion -Vault $Vault)"
    $olcNot = $(if ($olc.Count) { " · OLCULEMEDI $($olc.Count): " + (($olc | ForEach-Object { $_.Kontrol }) -join ', ') } else { '' })
    $atlNot = $olcNot + $(if ($script:DoktorAtlanan.Count) { " · ATLANDI $($script:DoktorAtlanan.Count): $($script:DoktorAtlanan -join ', ') (sure butcesi $($script:DoktorSure) sn; tam tarama kosar)" } else { '' })
    if ($bad.Count) {
        # ONCE BUNLAR (2026-10-31): sorunlar oncelik sirasiyla en ustte; her biri ne + tek adim. Ayrintili satirlar asagida.
        ''
        "ONCE BUNLAR ($($bad.Count) sorun, oncelik sirasiyla):"
        foreach ($b in @($bad | Sort-Object { Get-DoktorOncelik $_.Kontrol }, Kontrol)) {
            $op = Get-DoktorOncelik $b.Kontrol
            $etk = @('GUVENLIK', 'VERI KAYBI', 'CALISMIYOR', 'KAYNAK', 'BAKIM')[[Math]::Min(4, $op)]
            "  [$etk] $($b.Kontrol): $($b.Detay)"
            if ($b.Duzeltme) { "         -> $($b.Duzeltme)" }
        }
        ''
    }
    if ($bad.Count -eq 0) { "  Saglik      : temiz ($($rows.Count) kontrol, $([int]$script:DoktorSaat.Elapsed.TotalSeconds) sn)$atlNot" }
    else { "  Saglik      : $($bad.Count) sorun / $($rows.Count) kontrol ($([int]$script:DoktorSaat.Elapsed.TotalSeconds) sn) -> " + (($bad | ForEach-Object { $_.Kontrol }) -join ', ') + $atlNot }
    "  Butce       : $(Detay 'gunluk butce')"
    "  Is kuyrugu  : $(Detay 'is kuyrugu') · derleme: $(Detay 'derleme kuyrugu')"
    "  Makine      : $(Detay '85-daylogs') · $(Detay '86-compiled')"
    "  Kuratorlu   : $(Detay 'kuratorlu katman')"
    "  Kayip kapisi: $(Detay 'buyuk transkript') · $(Detay 'yetim adaylari (7 gun)')"
    "  Kurtarma    : $(Detay 'yedek tazeligi') · $(Detay 'kurtarma yedekliligi')"
    "  Ajan esligi : $(Detay 'ajan esligi')"
    "  Makbuz      : $(Detay 'makbuz (24 saat)') · $(Detay 'sifir bayt yazimi')"
    "  Niyet       : $(Detay 'niyet')"
    "  Aktarim     : $(Detay 'aktarim')"
    "  Takim       : $(Detay 'takim')"
    "  AgentChef surum uyumu: $(Detay 'AgentChef surum uyumu')"
    "  Kaynak      : $(Detay 'kaynak')"
    "  Bahcivan    : $(Detay 'olu kavram')"
    "  Disk        : $(Detay 'disk')"
    "  Zamanlayici : $(Detay 'zamanlanmis gorevler')"
    "  Geri getirme: $(Detay 'geri getirme indeksi') · $(Detay 'ikiz kavram')"
    "  Capraz bag  : $(Detay 'capraz baglanti')"
    "  Not guncel  : $(Detay 'not guncelligi')"
    "  Kaynak alimi: $(Detay 'kaynak alimi')"
    "  Embedding   : $(Detay 'embedding')"
    "  Motor surumu: $(Detay 'motor guncelligi')"
    "  Ayarlar     : $(Detay 'ayar dosyasi')"
    ''
    'DEVAM NOKTALARI (86-compiled/son-durum.md, turetilmis)'
    try {
        $sdF = Join-Path $p.Compiled 'son-durum.md'
        if (Test-Path -LiteralPath $sdF) {
            $sdRaw = Get-Content -LiteralPath $sdF -Raw -Encoding UTF8
            $mSd = [regex]::Match($sdRaw, '(?ms)^## Devam noktalari\r?\n(.*?)(?=\r?\n## )')
            if ($mSd.Success) {
                foreach ($ln in @(($mSd.Groups[1].Value -split "`n") | Where-Object { $_.Trim() })) {
                    if ($ln -match '^\|\s*---') { continue }
                    "  $($ln.Trim())"
                }
            } else { '  (son-durum.md eski bicimde - bir sonraki oturum acilisinda yenilenir)' }
        } else { '  (son-durum.md yok)' }
    } catch { '  (son-durum.md okunamadi)' }
    ''
    if ($script:DoktorOzetDisi.Count) { "Atlanan (-Ozet'te kosmaz): $($script:DoktorOzetDisi -join ', ')  (tam tarama: -Ozet'siz, hepsini kosar)" }
    'Tam tablo icin: -Ozet olmadan calistir.'
    exit 0
}

$bad = @($rows | Where-Object { $_.Durum -eq 'SORUN' })
if ($bad.Count) {
    "ONCE BUNLAR ($($bad.Count) sorun, oncelik sirasiyla; tam tablo asagida):"
    foreach ($b in @($bad | Sort-Object { Get-DoktorOncelik $_.Kontrol }, Kontrol)) { "  [$(@('GUVENLIK', 'VERI KAYBI', 'CALISMIYOR', 'KAYNAK', 'BAKIM')[[Math]::Min(4, (Get-DoktorOncelik $b.Kontrol))])] $($b.Kontrol): $($b.Detay)$(if ($b.Duzeltme) { "  ->  $($b.Duzeltme)" })" }
    ''
}
$rows | Format-Table -AutoSize -Wrap
''
$olc = @($rows | Where-Object { $_.Durum -eq 'OLCULEMEDI' })
$olcEk = $(if ($olc.Count) { " - OLCULEMEDI $($olc.Count): " + (($olc | ForEach-Object { $_.Kontrol }) -join ', ') } else { '' })
if ($bad.Count -eq 0) {
    "TANI: saglikli ($($rows.Count) kontrol, $([int]$script:DoktorSaat.Elapsed.TotalSeconds) sn)$olcEk$(if ($script:DoktorAtlanan.Count) { " - $($script:DoktorAtlanan.Count) kontrol sure butcesinde ATLANDI" })"
} else {
    "TANI: $($bad.Count) sorun / $($rows.Count) kontrol ($([int]$script:DoktorSaat.Elapsed.TotalSeconds) sn)$olcEk$(if ($script:DoktorAtlanan.Count) { " - $($script:DoktorAtlanan.Count) kontrol sure butcesinde ATLANDI" })"
    ''
    'Sorunlu kontroller:'
    foreach ($b in $bad) { "  - $($b.Kontrol): $($b.Detay)$(if ($b.Duzeltme) { "  ->  $($b.Duzeltme)" })" }
}
