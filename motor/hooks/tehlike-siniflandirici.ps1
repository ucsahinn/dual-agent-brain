# tehlike-siniflandirici.ps1 - Ortak tehlikeli komut siniflandirici (ECC G4 + G15).
#
# TEK kaynak: kill guard (pre-tool-use.ps1) reddi ve denetim kaydi (makbuz notu) AYNI sabit kural
# kimligini kullanir. Kimlikler kararlidir; yeniden adlandirma testleri bozar.
#   SIR-OKUMA-001    kabukta gizli yol okuma (~/.ssh, ~/.aws, ~/.azure, .env*, id_rsa, *.pem)
#   DIN-YURUTME-001  dinamik calistirma (iex / Invoke-Expression / pwsh -c $x) tehlikeli sozlukle birlikte
#   KILL-AD-001      ajan surecleri AD ile toptan olduruluyor
#   ALT-AJAN-001     kabuktan alt ajan oturumu (claude -p / codex exec)
#   KORUNAN-AYAR-001 kill guard / Beyin ayar ve kesif dosyalari
#   KORUNAN-ONAY-001 insan onayi kayitlari / korunan PID listesi
#   KORUNAN-PID-001  korunan PID hedefleniyor
# FAIL-CLOSED: cozulemeyen ama hassas gorunen yol hassas sayilir.

$script:TehlikeKurallari = [ordered]@{
    'SIR-OKUMA-001'    = 'gizli yol (~/.ssh, ~/.aws, ~/.azure, .env, id_rsa, *.pem) kabuk komutuyla okunamaz/kopyalanamaz'
    'DIN-YURUTME-001'  = 'dinamik calistirma (iex, Invoke-Expression, pwsh -c $degisken) hedefi dogrulanamaz; tehlikeli sozlukle birlikte reddedilir'
    'KILL-AD-001'      = 'ajan surecleri ad ile toptan olduruluyor'
    'ALT-AJAN-001'     = 'ajan kabugundan alt ajan oturumu acilamaz'
    'KORUNAN-AYAR-001' = 'kill guard ve Beyin ayar/kesif dosyalari degistirilemez'
    'KORUNAN-ONAY-001' = 'insan onayi kayitlari ve korunan PID listesi'
    'KORUNAN-PID-001'  = 'korunan surec PID hedefleniyor'
}

$script:TehOpt = [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'
$script:TehZaman = [TimeSpan]::FromSeconds(2)
function script:Teh-Esles([string]$M, [string]$D) {
    try { return [regex]::IsMatch($M, $D, $script:TehOpt, $script:TehZaman) } catch { return $true }   # zaman asimi: fail-closed
}

# Hassas ornek yollar (glob eslestirme icin; ev dizinine goreli).
$script:TehOrnekler = @('.ssh/id_rsa', '.ssh/id_ed25519', '.ssh/config', '.aws/credentials', '.aws/config', '.azure/accessTokens.json', '.env', '.env.local', '.env.production', 'anahtar.pem', 'id_rsa', 'id_ed25519')
$script:TehHassasDesen = '(?:^|/)\.(?:ssh|aws|azure)(?:/|$)|(?:^|/)\.env(?:\.(?!example$|sample$|template$)[^/]*)?$|(?:^|/)id_(?:rsa|dsa|ecdsa|ed25519)$|\.pem$'
# Cozulemeyen (degisken/joker) jetonlarda gevsek ipucu: oncelikle .env.example/sample/template haric tutulur.
$script:TehGevsekIpucu = '\.ssh|\.aws|\.azure|(?<![\w])\.env(?!\.(?:example|sample|template)(?:$|[^\w]))|id_(?:rsa|dsa|ecdsa|ed25519)(?!\.pub)|\.pem'
$script:TehOkuFiili = '(?<![\w.-])(?:cat|type|gc|get-content|copy|cp|copy-item|cpi|xcopy|robocopy|more|less|head|tail|grep|egrep|fgrep|rg|findstr|select-string|sls|strings|base64|certutil|scp|rsync|tar|zip|compress-archive|od|xxd|bat|nl|tac|source|import-clixml|curl|wget|invoke-restmethod|irm|invoke-webrequest|iwr)(?:\.exe)?(?![\w.-])|\[(?:system\.)?io\.file\]::|readall|\bget-item\s+[^|;&]*\|\s*get-content'

# SSH anahtarini BAGLANMAK icin kullanmak okuma degildir: ssh/scp/sftp'nin ilk islenenden ONCEKI '-i <yol>' degeri
# ve rsync'in -e "ssh -i <yol>" degeri okuma taramasindan cikar. Secenekler programin KENDI listesine gore cozulur:
# degersiz bir bayraktan sonra gelen sozcuk islenendir ('scp -O a -i anahtar h:' anahtari KOPYALAR), degerli bir
# secenegin degeri '-' ile baslayamaz ('scp -F -i anahtar h:' da kopyalar). Kabuklar ayni metni farkli boler
# (PowerShell '-P22.a' yazimini ikiye ayirir, bash '$X' degerini yok edebilir); bu yuzden yalniz duz ASCII degerler
# ve bosluk/sekme taninir. Taninmayan her bicim engelli kalir: burayi genisletmeden once kabuk bolmesini dusun.
$script:TehSshYalin = '[A-Za-z0-9_~/.][A-Za-z0-9_~/.:=@+\\-]*(?<!\\)'
$script:TehSshBitisik = '[A-Za-z0-9=]+'
$script:TehSshTirnakli = '"[A-Za-z0-9_~/.:=@+ -]+"|''[A-Za-z0-9_~/.:=@+ -]+'''
$script:TehSshYol = '(?:(?:\$env:USERPROFILE\\)?' + $script:TehSshYalin + '|"(?:\$HOME|\$\{HOME\}|\$env:USERPROFILE)?[A-Za-z0-9_~/.:=@+\\ -]+(?<!\\)"|''[A-Za-z0-9_~/.:=@+\\ -]+(?<!\\)'')(?=[ \t])'
$script:TehSshSecenekler = @{
    ssh  = @('46AaCfGgKkMNnqsTtVvXxYy', 'BbcDEeFIJLlmOoPpQRSWw')
    scp  = @('346ABCOpqRrsTv', 'cDFJloPSX')
    sftp = @('46AaCfNpqrv', 'BbcDFJloPRSsX')
}
function script:Teh-SshSecenek([string]$Program, [string]$Deger) {
    $s = $script:TehSshSecenekler[$Program]
    return '(?-i:(?>[ \t]+-(?:[' + $s[0] + ']+(?=[ \t])|[' + $s[1] + '](?:[ \t]+(?:' + $Deger + ')|' + $script:TehSshBitisik + ')(?=[ \t])))*[ \t]+-i[ \t]+)'
}
$script:TehSshOnek = '^([ \t]*(?:(?:do|then|sudo)[ \t]+)?(?:\$[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*|[A-Za-z_][A-Za-z0-9_]*=\$\([ \t]*|\$\([ \t]*)?(?:[A-Za-z_][A-Za-z0-9_]*=[A-Za-z0-9_]*[ \t]+)?(?:timeout[ \t]+[0-9]+[ \t]+)?'
$script:TehSshDesenler = @(
    foreach ($p in 'ssh', 'scp', 'sftp') { $script:TehSshOnek + $p + '(?:\.exe)?' + (Teh-SshSecenek $p ($script:TehSshTirnakli + '|' + $script:TehSshYalin)) + ')' + $script:TehSshYol }
    '^([ \t]*rsync(?:\.exe)?[ \t](?:[^"''`()<>]*[ \t])?(?:-[A-Za-z]*e|--rsh)[ \t=]*["'']ssh' + (Teh-SshSecenek 'ssh' $script:TehSshYalin) + ')' + $script:TehSshYalin + '(?=[ \t"''])'
)
function script:Teh-SshAnahtarsiz([string]$Parca) {
    # Desen hata verirse ya da sure asarsa parca AYNEN doner: gizli yol taramasi atlanmaz.
    $x = $Parca
    foreach ($d in $script:TehSshDesenler) {
        try { $x = [regex]::Replace($x, $d, '$1', $script:TehOpt, [TimeSpan]::FromMilliseconds(250)) } catch { return $Parca }
    }
    return $x
}

function Get-TehlikeKurallari { return $script:TehlikeKurallari }

# Bir jetonu cozer. Donus: @{ Yol; Cozulmedi }
function Resolve-TehlikeJeton([string]$Jeton) {
    $x = $Jeton.Trim().Trim([char]34, [char]39)
    $x = $x.TrimStart('<', '>', '@').Trim([char]34, [char]39)
    $home1 = $(if ($env:USERPROFILE) { $env:USERPROFILE } else { [Environment]::GetFolderPath('UserProfile') })
    $x = [regex]::Replace($x, '^~(?=[\\/]|$)', $home1.Replace('$', '$$'))
    $x = [regex]::Replace($x, '(?i)\$\{?env:(?:USERPROFILE|HOME)\}?|%USERPROFILE%|%HOME%|\$\{HOME\}|\$HOME', $home1.Replace('$', '$$'))
    $x = $x -replace '\\', '/'
    $cozulmedi = [bool]($x -match '[\$%`*?\[]')
    if (-not $cozulmedi) {
        try { $x = ([IO.Path]::GetFullPath($x)) -replace '\\', '/' } catch { $cozulmedi = $true }
    }
    return @{ Yol = $x; Cozulmedi = $cozulmedi; Ev = ($home1 -replace '\\', '/') }
}

# Siradan joker (*.json, **/*.json): sabit klasor adi yok VE dosya adi jokerle baslar (uzanti suzgeci).
# Adin basi yaziliysa (acc*.json) belirli bir dosya araniyordur; onceki komutta klasore girilmis olabilir, muaf degil. Yalniz kendi ADI hassas olan orneklere bakilir;
# yoksa her *.json, .azure/accessTokens.json yuzunden gizli yol sanilirdi (yanlis alarm).
function Test-TehlikeSiradanJoker([string]$Yol) {
    $parcalar = @($Yol -split '/')
    for ($i = 0; $i -lt $parcalar.Count - 1; $i++) { if ($parcalar[$i] -notin @('', '*', '**', '.')) { return $false } }
    return $parcalar[-1].StartsWith('*', [StringComparison]::Ordinal)
}

function Test-TehlikeHassasYol([string]$Jeton, [bool]$SiradanMuaf = $false) {
    if (-not $Jeton) { return $false }
    $r = Resolve-TehlikeJeton $Jeton
    $y = $r.Yol
    if (-not $r.Cozulmedi) { return (Script:Teh-Esles $y $script:TehHassasDesen) }
    # Cozulemeyen: joker varsa hassas orneklere karsi dene (en az 3 sabit karakter), yoksa gevsek ipucu.
    if ($y -match '[*?]') {
        $sabit = ($y -replace '[*?\[\]\$%`/]', '')
        if ($sabit.Length -ge 3) {
            $rx = '(?:^|/)' + (([regex]::Escape($y) -replace '\\\*', '[^/]*') -replace '\\\?', '[^/]') + '$'
            $siradan = $SiradanMuaf -and (Test-TehlikeSiradanJoker $y)
            foreach ($o in $script:TehOrnekler) {
                if ($siradan -and -not (Script:Teh-Esles (($o -split '/')[-1]) $script:TehHassasDesen)) { continue }
                foreach ($tam in @("$($r.Ev)/$o", $o)) { if (Script:Teh-Esles $tam $rx) { return $true } }
            }
        }
    }
    return (Script:Teh-Esles ($y -replace '(?i)\.env\.(?:example|sample|template)', '.ENV_OK') $script:TehGevsekIpucu)
}

# Komutu ; | & ve satir sonlarindan boler; okuma fiili + hassas yol ayni parcada ise SIR-OKUMA-001.
function Get-TehlikeSirOkuma([string]$Komut) {
    $bulgu = New-Object System.Collections.Generic.List[string]
    if (-not $Komut) { return $bulgu }
    # Komutta hassas klasor geciyorsa (ornek: once o klasore cd, sonra *.json) muafiyet yok.
    $muaf = -not (Script:Teh-Esles $Komut '\.ssh|\.aws|\.azure')
    # Kacisli ayrac ('\;', satir devami) parcalamayi yaniltir; o komutta SSH istisnasi yok.
    $sshIstisna = $Komut -notmatch '[\\`][;|&\r\n]'
    foreach ($parca in [regex]::Split($Komut, '[;|&\r\n]+')) {
        if ($sshIstisna) { $parca = Script:Teh-SshAnahtarsiz $parca }
        $okuma = (Script:Teh-Esles $parca $script:TehOkuFiili) -or ($parca -match '<\s*\S')
        if (-not $okuma) { continue }
        foreach ($m in [regex]::Matches($parca, '[^\s;|&()]+')) {
            $j = $m.Value
            $adaylar = @($j)
            if ($j -match '=') { $adaylar += ($j -split '=', 2)[1] }
            foreach ($a in $adaylar) {
                if (Test-TehlikeHassasYol $a $muaf) { $bulgu.Add($j); break }
            }
        }
    }
    return $bulgu
}

function Test-TehlikeDinamikYurutme([string]$Komut) {
    if (-not $Komut) { return $false }
    return ((Script:Teh-Esles $Komut '(?<![\w-])(?:iex|invoke-expression)(?![\w-])') -or
            (Script:Teh-Esles $Komut '\b(?:pwsh|powershell)(?:\.exe)?\b[^;|&\r\n]*?\s-c(?:ommand)?\s+["'']?[\$(]'))
}

# Ana giris: kural kimliklerini dizi olarak dondurur. -TehlikeSozlugu: komutta baska tehlike sozlugu (kill/alt ajan/ayar) var mi.
function Get-BeyinTehlikeSinif([string]$Komut, [bool]$TehlikeSozlugu = $false) {
    $idler = New-Object System.Collections.Generic.List[string]
    $sir = @(Get-TehlikeSirOkuma $Komut)
    if ($sir.Count -gt 0) { $idler.Add('SIR-OKUMA-001') }
    if ((Test-TehlikeDinamikYurutme $Komut) -and ($TehlikeSozlugu -or $idler.Count -gt 0 -or (Script:Teh-Esles $Komut $script:TehGevsekIpucu))) { $idler.Add('DIN-YURUTME-001') }
    return $idler.ToArray()
}
