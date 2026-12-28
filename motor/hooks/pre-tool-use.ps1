# pre-tool-use.ps1 - Surec oldurme korumasi (kill guard), Claude Code + Codex PreToolUse (BB5, 2026-10-06).
#
# NEDEN (AgentSpace kill guard dersi): paralel calisan ajanlardan biri "takilan
# node'u kapatayim" diye 'taskkill /IM node.exe /F' kostugunda diger ajanlarin
# hepsini (ve kendini) oldurur. Kural (onay istemi) tek basina yetmez: onay
# yorgunlugunda gecer. Bu kanca, ajanlari ad ile toptan olduren komutlari ve
# KORUNAN bir PID'i hedefleyen komutlari mekanik olarak reddeder; ayrica insan
# onayi kayitlarina (.state\approvals) ve korunan PID listesine dokunan komutlari.
#
# KORUNAN PID: bu kancanin ata zinciri (onu cagiran ajan + terminali), canli
# oturum durumlarindaki ajan PID'leri (session-start yazar) ve
# .state\korunan-pid.json ({"pids":[...]}) - kullanicinin elle ekledikleri.
#
# CIKTI: engelde gerekce STDERR'e, cikis kodu 2 (Claude Code ve Codex ikisi de
# PreToolUse'ta exit 2'yi "engelle, gerekceyi modele goster" diye yorumlar).
# FAIL-OPEN: herhangi bir hata -> exit 0 (koruma, ajanin calismasini durdurmamali).
# Hizli yol: desen yoksa lib YUKLENMEZ, ConvertFrom-Json yok (~ms).
# Kapatmak: ayar BEYIN_KILL_GUARD kapali (ya da ortam degiskeni).

$ErrorActionPreference = 'Stop'
# tr-TR TUZAGI: -match + (?i) bu kulturde 'I'/'i' eslestirmez ('/IM', '/PID' kaciyordu, testle
# olculdu). Butun eslesmeler IgnoreCase + CultureInvariant ile.
$KgSecenek = [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'
$KgZaman = [TimeSpan]::FromSeconds(2)
$KgSecenekM = [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant, Multiline'
# F7: regex zaman asimi (katastrofik geri izleme) FAIL-CLOSED: -ZamanDogru varsayilan $true = eslesti sayilir (engel / muafiyet yok).
function M([string]$Metin, [string]$Desen, [bool]$ZamanDogru = $true) {
    try { return [regex]::IsMatch($Metin, $Desen, $KgSecenek, $KgZaman) }
    catch [System.Text.RegularExpressions.RegexMatchTimeoutException] { return $ZamanDogru }
}
# Buyuk/kucuk harf DUYARLI (grep -o ile git grep -O ayri).
function MC([string]$Metin, [string]$Desen) {
    try { return [regex]::IsMatch($Metin, $Desen, [Text.RegularExpressions.RegexOptions]::None, $KgZaman) }
    catch [System.Text.RegularExpressions.RegexMatchTimeoutException] { return $true }
}
function MM([string]$Metin, [string]$Desen) {
    try { return [regex]::IsMatch($Metin, $Desen, $KgSecenekM, $KgZaman) }
    catch [System.Text.RegularExpressions.RegexMatchTimeoutException] { return $true }
}
# E09 (1.10.9): 'claude -p' ARAYAN bir grep ('rg "a|claude -p"') cagri konumu desenine takiliyordu. Muafiyet YALNIZ claude -p /
# codex exec denetimine uygulanir (Get-KgYurutulen -> $cmdA); ad ile oldurme desenleri HER ZAMAN ham + normallestirilmis komutta calisir.
# Komut, tirnak disindaki ; | ve satir sonlarindan bolunur; ARAMA/yazdirma komutuyla baslayan parcalarin metni denetimden
# cikarilir. FAIL-CLOSED: asagidakilerden biri komutun HERHANGI bir yerinde varsa hicbir parca cikarilmaz (eski davranis):
# yorumlayici/yurutucu/sarmalayici (iex, sh, bash, cmd, powershell, env, command, nohup, npx, xargs, start-process, node...), -enc, '&' '>' '#' '<#',
# parantez/{ , geri tirnak, $( <( >(, --pre / --pager / -O, '.\', \r U+0085 U+2028/9, ASCII disi tirnak, kacisli tirnak, dengesiz tirnak.
$KgAramaKomut = '^\s*(?:[\w:.\\/-]*[\\/])?(?:grep|egrep|fgrep|rg|ag|ack|findstr|select-string|sls|echo|write-output|write-host|printf|git\s+grep)(?:\.exe)?(?=\s|$)'
$KgSupheli = '(?i)\b(?:iex|invoke-expression|sh|bash|zsh|cmd|powershell|pwsh|xargs|start-process|start|node|python\d*|eval|exec|invoke-command|icm|call|env|command|nohup|npx|sudo|time|nice)\b|-enc\w*|[&>(){}#`]|\$\(|<\(|--pre\b|--pager\b|--hostname-bin\b|--open-files-in-pager\b|\.\\|[\r\u0085\u2028\u2029]|[\u00AB\u00BB\u2018-\u201F]|\\["'']'
function Get-KgYurutulen([string]$Metin) {
    if ((M $Metin $KgSupheli) -or (MC $Metin '(?<![\w-])-O')) { return $Metin }
    $sb = New-Object Text.StringBuilder
    $seg = New-Object Text.StringBuilder
    $q = [char]0
    $n = $Metin.Length
    for ($i = 0; $i -lt $n; $i++) {
        $c = $Metin[$i]
        if ($q -ne [char]0) {
            if ($c -eq $q) { $q = [char]0 }
            [void]$seg.Append($c); continue
        }
        if ($c -eq [char]34 -or $c -eq [char]39) { $q = $c; [void]$seg.Append($c); continue }
        if ($c -eq [char]59 -or $c -eq [char]124 -or $c -eq [char]10) {
            $s = $seg.ToString()
            if (-not (M $s $KgAramaKomut $false)) { [void]$sb.Append($s) }
            [void]$sb.Append($c); [void]$seg.Clear(); continue
        }
        [void]$seg.Append($c)
    }
    if ($q -ne [char]0) { return $Metin }
    $s = $seg.ToString()
    if (-not (M $s $KgAramaKomut $false)) { [void]$sb.Append($s) }
    return $sb.ToString()
}
# F3: bolunmus tirnak/geri tirnak/sapka ('cla""ude', "cl'au'de") kelime ici silinir; satir ayiricilari \n olur.
function Get-KgNorm([string]$Metin) {
    # 1.10.9-b: dize birlestirme ("cl"+"aude", 'no' + 'de') tek dizeye indirilir.
    $x = [regex]::Replace($Metin, '["'']\s*\+\s*["'']', '')
    $x = [regex]::Replace($x, '(?<=\w)["''`^]+(?=\w)', '')
    return [regex]::Replace($x, '[\r\u0085\u2028\u2029]', "`n")
}
# F1: pwsh -EncodedCommand <base64 UTF-16LE> cozulup taranir.
function Get-KgKodcozulmus([string]$Metin) {
    $s = New-Object Text.StringBuilder
    try {
        foreach ($m in [regex]::Matches($Metin, '(?<![\w-])-e(?:nc(?:odedcommand)?)?\s+["'']?([A-Za-z0-9+/=]{12,})', $KgSecenek, $KgZaman)) {
            try { [void]$s.Append("`n").Append([Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($m.Groups[1].Value))) } catch { }
        }
    } catch { }
    return $s.ToString()
}
# Ayar/kesif dosyasini yalniz OKUYAN komut (cat, Get-Content, grep ...) engellenmez. FAIL-CLOSED: yonlendirme, alt ifade, blok,
# arka plan ya da listede olmayan tek bir komut varsa salt okuma sayilmaz.
$KgOkurlar = '^\s*(?:cat|head|tail|type|get-content|gc|ls|dir|get-childitem|gci|test-path|get-item|stat|wc|grep|rg|select-string|sls|findstr|sha256sum|get-filehash|convertfrom-json|select-object|format-list|out-string|cd)(?=\s|$)'
function Test-KgSaltOkuma([string]$Metin) {
    $x = [regex]::Replace($Metin, '2>(?:/dev/null|\$null|nul|&1)(?![\w/.\\:-])', ' ', $KgSecenek)
    $x = $x.Replace('&&', ';').Replace('||', ';')
    if (M $x '[<>&(){}`\u0085\u2028\u2029]|--pre\b|--pager\b|--hostname-bin\b') { return $false }
    $var = $false
    foreach ($seg in ($x -split '[;|\r\n]')) {
        if ([string]::IsNullOrWhiteSpace($seg)) { continue }
        if (-not (M $seg $KgOkurlar $false)) { return $false }
        $var = $true
    }
    return $var
}
# JSON kacislarini (\uXXXX -> karakter, \" , \\ , \r \n \t) acar: ConvertTo-Json kesme isaretini \u0027 yazar; on filtre bunu gormeli.
function Get-KgJsonCoz([string]$Metin) {
    $x = [regex]::Replace($Metin, '\\u([0-9a-fA-F]{4})', [Text.RegularExpressions.MatchEvaluator]{ param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
    $x = $x.Replace('\"', '"').Replace('\r', "`r").Replace('\n', "`n").Replace('\t', ' ').Replace('\\', '\')
    return $x
}
# Komutsuz araclarda (Grep, Task, MCP...) ve komut alani nesne/dizi ise ham dize alanlarini toplar; $Haric adli alanlar atlanir.
function Get-KgDizeler($Nesne, $Haric, [int]$Derinlik = 0) {
    $liste = New-Object System.Collections.Generic.List[string]
    if ($null -eq $Nesne -or $Derinlik -gt 8) { return $liste }
    if ($Nesne -is [string]) { $liste.Add($Nesne); return $liste }
    if ($Nesne -is [System.Collections.IEnumerable]) { foreach ($e in $Nesne) { foreach ($x in (Get-KgDizeler $e $Haric ($Derinlik + 1))) { $liste.Add($x) } }; return $liste }
    if ($Nesne -is [psobject]) {
        foreach ($pr in $Nesne.PSObject.Properties) {
            if (@($Haric) -contains $pr.Name.ToLowerInvariant()) { continue }
            foreach ($x in (Get-KgDizeler $pr.Value $Haric ($Derinlik + 1))) { $liste.Add($x) }
        }
    }
    return $liste
}
try {
    if ($env:BEYIN_CHILD -eq '1') { exit 0 }
    if ($env:BEYIN_KILL_GUARD -eq 'kapali') { exit 0 }
    $ham = [Console]::In.ReadToEnd()
    if (-not $ham) { exit 0 }
    # --- hizli on filtre (yalniz PowerShell'in devam edip etmeyecegi; karar asagida) ---
    $hamP = Get-KgNorm (Get-KgJsonCoz $ham)
    $KgOnKill = '(?i)taskkill|tskill|pkill|killall|stop-process|spps|wmic|\bkill(?![\w-])|\.kill\s*\(|getprocessesbyname|terminate|(?<!&)&\s*(?:\(|\$|["'']\$|\$\{)|invoke-cimmethod|win32_process|remove-ciminstance|remove-wmiobject|approvals|korunan-pid|ayar\.json|agentchef-kok|kill-guard|vault\.txt|beyin-launcher|BEYIN_KILL_GUARD'
    $KgOnAlt = '(?i)start-process[^;|&]*claude|\b(?:@anthropic-ai/)?claude(?:-code)?(?:\.exe|\.cmd|\.ps1)?\b[^\r\n;|&]{0,200}?(?<![\w-])(?:-p|--print|-[a-zA-Z]*p[a-zA-Z]*)(?![\w-])|\bcodex(?:\.exe|\.cmd)?\b[^\r\n;|&]{0,200}?\b(?:exec|e)\b|(?<![\w-])-e(?:nc\w*)?\s+["'']?[A-Za-z0-9+/=]{12,}'
    # G4: gizli yol ipuclari (~/.ssh, ~/.aws, ~/.azure, .env, id_*, *.pem) PowerShell'i acar; karar tehlike-siniflandirici.ps1'de.
    $KgOnSir = '(?i)\.ssh|\.aws|\.azure|\.env\b|id_(?:rsa|dsa|ecdsa|ed25519)|\.pem\b|\.[a-z]{0,3}[*?]|id_[a-z0-9]*[*?]|[*?]\.?pem'
    $kgSozluk = ((M $ham $KgOnKill) -or (M $hamP $KgOnKill) -or (M $ham $KgOnAlt) -or (M $hamP $KgOnAlt))
    if (-not ($kgSozluk -or (M $ham $KgOnSir) -or (M $hamP $KgOnSir))) { exit 0 }

    $cmd = ''; $dosya = ''; $ti = $null
    try {
        $o = $ham | ConvertFrom-Json
        $ti = $o.tool_input
        if ($ti) {
            # F6: komut dize degilse (nesne / nesne dizisi) tum dize alanlari taranir ([object Object] degil).
            $c = $ti.command
            if ($c -is [string]) { $cmd = $c } elseif ($null -ne $c) { $cmd = (@(Get-KgDizeler $c @()) -join ' ') }
            # 2026-10-14 guvenlik denetimi: Write/Edit/MultiEdit/NotebookEdit kill guard'in DISINDAYDI; onay kaydi bu
            # araclarla dogrudan yazilabiliyordu. Dosya araclarinda HEDEF YOL denetlenir; yazilan icerik calistirilmaz (asagida haric).
            foreach ($alan in @('file_path', 'notebook_path', 'path')) { if (-not $dosya -and $ti.$alan) { $dosya = [string]$ti.$alan } }
        }
    } catch { }
    # Komutsuz arac (Grep, Task, MCP, dosya araclari): ham dize alanlari taranir (kill + alt ajan); haric: arama-deseni alanlari
    # (pattern, query, glob) ve dosya aracinda yazilan icerik alanlari. Onay/ayar dosyasi korumasi ($cmdKorunan) tum ham girdiye bakar.
    $komutsuz = $false
    if (-not $cmd) {
        $komutsuz = $true
        if ($ti) {
            $haric = @('pattern', 'query', 'glob')
            if ($dosya) { $haric += @('content', 'old_string', 'new_string', 'new_source', 'edits', 'old_str', 'new_str', 'file_text', 'insert_text') }
            $cmd = (@(Get-KgDizeler $ti $haric) -join "`n")
        } else { $cmd = $ham }
    }
    if ($dosya -and $komutsuz) {
        if ((M $dosya '(?i)[\\/]\.state[\\/]+approvals([\\/]|$)|korunan-pid\.json|[\\/]\.beyin[\\/]+(?:ayar\.json|agentchef-kok\.txt|vault\.txt|kill-guard-on\.mjs|beyin-launcher\.ps1)$')) {
            [Console]::Error.WriteLine('[Beyin kill guard] ENGELLENDI: insan onayi kayitlari, korunan PID listesi ve Beyin ayar/kesif dosyalari ajan araciyla yazilamaz. Ayar degisikligi kullanicinin isidir (beyin ayar ...).')
            exit 2
        }
    }
    # Dosya aracinda (Write/Edit...) yazilan icerik metni onay yolu degildir: hedef yol yukarida denetlendi; metin $cmd'de (icerik haric).
    $cmdKorunan = $(if ($komutsuz -and -not $dosya) { $ham } else { $cmd })
    # Muafiyet YALNIZ claude -p / codex exec denetiminde ($cmdA); kill-by-name her zaman ham + normallestirilmis + cozulmus metinde ($cmdK).
    $kod = Get-KgKodcozulmus $cmd
    $cmdK = $cmd + "`n" + (Get-KgNorm $cmd) + $kod
    $cmdA = (Get-KgNorm (Get-KgYurutulen $cmd)) + "`n" + (Get-KgNorm $kod)

    $ad = '(?:node|claude|codex|powershell|pwsh|cmd|conhost|windowsterminal|wt|bash|code)(?:\.exe)?'
    $adW = '(?:' + $ad + '|[\w.-]*[*?][\w.*?-]*)'      # F5: joker karakterli adlar (nod*, *, n?de)
    $adWmic = '(?:' + $ad + '|[\w.%*?-]*[%*?][\w.%*?-]*)'    # wmic: SQL jokeri (nod%)
    $red = ''; $redId = ''
    # Cagri konumu: satir basi, ; | &, cmd /c, start, Start-Process, -Command ve F1 sarmalayicilar (sh -c, bash -lc, powershell -c, iex "..",
    # env / command / nohup / xargs / npx / sudo ...). Metin icinde gecmesi engellenmez.
    $onEk = '(?:^|[;|&]\s*|\bcmd(?:\.exe)?\s+/[ck]\s+["'']?|\bstart\s+(?:/\w+\s+)*|\bstart-process\s+(?:-filepath\s+)?|-command\s+["'']?|\b(?:sh|bash|zsh|dash|ksh)\s+(?:-[\w-]+\s+)*-\w*c\s+["'']?|\b(?:powershell|pwsh)(?:\.exe)?\s+(?:-\w+\s+)*-c(?:ommand)?\s+["'']?|\b(?:iex|invoke-expression)\s*\(?\s*["'']?|\b(?:env(?:\s+\w+=\S*)*|command|nohup|xargs(?:\s+-\S+)*|npx(?:\s+(?:-y|--yes))?|sudo|time|exec|call|nice)\s+)(?:&\s*)?["'']?(?:[\w:.\\/-]*[\\/])?'
    $tok = '(?>"[^"]*"|''[^'']*''|[^\s;|&"'']+)'
    # claude: F2 -p oncesinde bayraklar (--model x -p, -c -p, -pc, "-p"); F3 npx @anthropic-ai/claude-code.
    $altClaude = $onEk + '(?:@anthropic-ai/)?claude(?:-code)?(?:\.exe|\.cmd|\.ps1)?(?:\\?["''])?(?:\s+' + $tok + '){0,8}?\s+["'']?(?:-p|--print|-[a-zA-Z]*p[a-zA-Z]*)["'']?(?=\s|$|[;|&)])'
    # codex exec: F4 exec oncesinde bayraklar; yalniz onay sozcugu tasiyorsa (Codex'e devir akislari calisir; 2026-10-14 peer incelemesi).
    $altCodex = $onEk + 'codex(?:\.exe|\.cmd)?(?:\\?["''])?(?:\s+' + $tok + '){0,8}?\s+(?:exec|e)\b(?=[\s\S]*\b(?:baslat|birlestir|onayla)\b)'
    $altStart = '\bstart-process\b[^;|&\r\n]*\bclaude(?:\.exe|\.cmd)?\b[^;|&\r\n]*-argumentlist\b[^;|&\r\n]*["''](?:-[a-zA-Z]*p[a-zA-Z]*|--print)["'']'
    # 1.10.9-b: metni once uretip sonra calistirma (echo "claude -p x" | iex, $s="..."; iex $s): yurutucuye boru/degisken varsa
    # tirnaklar yok sayilip claude -p metnin HERHANGI bir yerinde aranir.
    $altMetin = '(?:@anthropic-ai/)?claude(?:-code)?(?:\.exe|\.cmd|\.ps1)?\b[^\r\n;|&]{0,200}?(?<![\w-])["'']?(?:-p|--print|-[a-zA-Z]*p[a-zA-Z]*)(?![\w-])'
    $metinYurut = (MM $cmdA '(?:\|\s*|\b)(?:iex|invoke-expression)\b|\|\s*(?:sh|bash|zsh|cmd|powershell|pwsh)\b') -and (MM ($cmdA -replace '["'']', ' ') $altMetin)
    if ($metinYurut -or (MM $cmdA $altClaude) -or (MM $cmdA $altCodex) -or (MM $cmdA $altStart)) {
        # 2026-10-14 guvenlik denetimi: ajanin actigi alt ajan oturumu (claude -p / codex exec) Beyin kancalarini
        # tetikler ve kendi "kullanici" satiriyla onay (baslat/birlestir/onayla) uretebilirdi. Takim iscileri motorun
        # kendisiyle acilir (beyin takim start), ajanin kabugundan degil.
        $redId = 'ALT-AJAN-001'
        $red = 'ajan kabugundan alt ajan oturumu (claude -p / codex exec) acilamaz: bu yol insan onayini taklit edebilir. Takim isi icin beyin takim kullan; elle gerekiyorsa kullanici kendisi calistirsin.'
    } elseif ((M $cmdKorunan 'BEYIN_KILL_GUARD') -or
              ((M $cmdKorunan '[\\/]\.beyin[\\/]+(?:ayar\.json|agentchef-kok\.txt|vault\.txt|kill-guard-on\.mjs|beyin-launcher\.ps1)') -and ($komutsuz -or -not (Test-KgSaltOkuma $cmd)))) {
        $redId = 'KORUNAN-AYAR-001'
        $red = 'kill guard ve Beyin kesif/ayar dosyalari ajan komutuyla degistirilemez. Kapatmak ya da ayar degistirmek kullanicinin kararidir (kendi terminalinde: beyin ayar ...).'
    } elseif ((M $cmdKorunan '(?i)\.state[\\/]+approvals|korunan-pid\.json')) {
        $redId = 'KORUNAN-ONAY-001'
        $red = 'insan onayi kayitlari (.state\approvals) ve korunan PID listesi ajan komutuyla okunamaz/degistirilemez. Onay yalniz kullanicinin kendi mesajindan (onayla TASK-x) gelir.'
    } elseif ((MM $cmdK ('\btaskkill(?:\.exe)?\b[^|;&]*?/(?:im|fi)\s+["'']?(?:imagename\s+eq\s+)?["'']?' + $adW + '(?=["''\s;|&),]|$)')) -or
              (MM $cmdK ('\b(?:stop-process|spps|kill(?![\w-]))[^|;&]*?-(?:name|processname)\s+\(?\s*["'']?' + $adW + '(?=["''\s;|&),]|$)')) -or
              ((MM $cmdK '\b(?:stop-process|spps)\b[^|;&]*?-(?:name|processname)\s+\$') -and (MM $cmdK ('\$\w+\s*=\s*\(?\s*["'']?' + $adW + '["'']?'))) -or
              (MM $cmdK ('\b(?:get-process|gps|ps)\b[^;&]*\b(?:name|processname)\b\s*-(?:eq|like|match|ieq|ilike)\s+["'']?' + $adW + '(?![\w.*?-])[^;&]*\|\s*(?:(?:%|foreach-object)\s*\{?[^};&|]*\bkill(?![\w-])|stop-process\b|spps\b)')) -or
              (MM $cmdK ('\b(?:pkill|killall|tskill)\b(?:\s+-\S+)*\s+["'']?' + $adW + '(?=["''\s;|&),]|$)')) -or
              (MM $cmdK ('\b(?:get-process|gps|ps)\s+(?:-name\s+)?["'']?' + $adW + '(?![\w.*?-])[^;&]*\|\s*(?:stop-process|spps|kill(?![\w-]))')) -or
              (MM $cmdK ('\b(?:stop-process|spps|kill(?![\w-]))[^|;&]*\(\s*(?:get-process|gps|ps)\s+(?:-name\s+)?["'']?' + $adW + '(?![\w.*?-])')) -or
              (MM $cmdK ('\b(?:get-process|gps|ps)\s+(?:-name\s+)?["'']?' + $adW + '(?![\w.*?-])[^;&]*\bkill(?![\w-])')) -or
              (MM $cmdK ('getprocessesbyname\s*\(\s*["'']?' + $adW + '(?![\w.*?-])')) -or
              (MM $cmdK ('\bkill(?![\w-])[^;&|]*(?:\$\(|`)\s*(?:pgrep|pidof)\s+(?:-\S+\s+)*["'']?' + $adW)) -or
              (MM $cmdK ('\b(?:pgrep|pidof)\s+(?:-\S+\s+)*["'']?' + $adW + '(?![\w.*?-])[^;&]*\|\s*xargs\s+(?:-\S+\s+)*(?:sudo\s+)?kill\b')) -or
              ((MM $cmdK ('\b(?:get-process|gps|ps)\s+(?:-name\s+)?["'']?' + $adW + '(?![\w.*?-])')) -and (MM $cmdK '\b(?:stop-process|spps)\b|\.kill\s*\(')) -or
              ((MM $cmdK '(?<!&)&\s*(?:\(|\$|["'']\$|\$\{)') -and (MM $cmdK '\b(?:node|claude|codex|powershell|pwsh)(?:\.exe)?\b')) -or
              ((MM $cmdK '\bwin32_process\b') -and (MM $cmdK '\b(?:terminate|remove-ciminstance|remove-wmiobject)\b') -and (MM $cmdK ('(?:name|commandline)\s*(?:=|-eq|-like|-match|like)\s*["''%]*' + $adW))) -or
              (MM $cmdK ('\bwmic\b[^|;&]*\bprocess\b[^|;&]*(?:name|commandline|caption)\s*(?:=|like)\s*["''\\%]*' + $adWmic + '[^|;&]*\b(?:delete|call\s+terminate)\b'))) {
        $redId = 'KILL-AD-001'
        $red = 'ajan surecleri (node/claude/codex/powershell/terminal) AD ile toptan olduruluyor: bu komut paralel calisan diger ajanlari ve bu oturumu da oldurur. Belirli bir PID hedefle (once Get-Process ile hangi surec oldugunu dogrula).'
    }

    # G4 + G15: ortak siniflandirici (sabit kural kimlikleri). Dosya yoksa yalniz bu iki kural atlanir (eski davranis).
    if (-not $red -and -not $komutsuz) {
        try {
            $sinifYol = Join-Path $PSScriptRoot 'tehlike-siniflandirici.ps1'
            if (Test-Path -LiteralPath $sinifYol) {
                . $sinifYol
                $sozluk = [bool]((M $cmdK $KgOnKill) -or (M $cmdK $KgOnAlt))
                $idler = @(Get-BeyinTehlikeSinif $cmdK $sozluk)
                if ($idler.Count -gt 0) {
                    $redId = [string]$idler[0]
                    $red = (Get-TehlikeKurallari)[$redId] + '. Gerekiyorsa kullanici kendisi calistirsin.'
                }
            }
        } catch { }
    }

    $vault = $(if ($env:BEYIN_VAULT) { $env:BEYIN_VAULT } else { Split-Path (Split-Path $PSScriptRoot -Parent) -Parent })
    . (Join-Path $vault 'motor\hooks\lib.ps1')
    $p = Get-BeyinPaths -Vault $vault
    try { if ([string](Get-BeyinAyar 'BEYIN_KILL_GUARD' (Get-BeyinAyarVars 'BEYIN_KILL_GUARD')) -eq 'kapali') { exit 0 } } catch { }

    $hedef = @()
    $oldurFiili = ((M $cmd '(?i)\btaskkill\b|\btskill\b|\bstop-process\b|\bspps\b|\bkill(?=\s)|\bwmic\b[^|;&]*\b(?:delete|call\s+terminate)\b'))
    if (-not $red -and $oldurFiili) {
        foreach ($rx in @('(?i)/pid\s+(\d+)', '(?i)-id\s+(\d+(?:\s*,\s*\d+)*)', '(?i)\bkill\s+(?:-\S+\s+)*(\d+(?:[\s,]+\d+)*)', '(?i)processid\s*=\s*(\d+)', '(?i)\btskill\s+(\d+)', '(?i)stop-process\s+(\d+(?:\s*,\s*\d+)*)')) {
            foreach ($m in [regex]::Matches($cmd, $rx, $KgSecenek)) { foreach ($n in ($m.Groups[1].Value -split '[\s,]+')) { if ((M $n '^\d+$')) { $hedef += [int]$n } } }
        }
        $hedef = @($hedef | Sort-Object -Unique)
        if ($hedef.Count -gt 0) {
            $korunan = Get-BeyinKorunanPid -Paths $p
            foreach ($h in $hedef) {
                # A registered worker is stopped only through its owner-checked job command.
                # Raw PID kills remain denied, including when the worker is not an ancestor.
                $kanalState = Join-Path $vault 'motor/scripts/.state/codex-kanal'
                if (Test-Path -LiteralPath $kanalState) {
                    foreach ($kf in Get-ChildItem -LiteralPath $kanalState -Filter 'CK-*.json' -File) {
                        try {
                            $kr = [IO.File]::ReadAllText($kf.FullName) | ConvertFrom-Json
                            if ($kr.Owner -ne 'beyin-codex-kanal-v1' -or $kr.Id -cnotmatch '^CK-[a-f0-9]{32}$') { continue }
                            $kp = Get-Process -Id $h -ErrorAction SilentlyContinue
                            if ($kp -and $kr.RootPid -eq $h -and $kr.RootStart -and [math]::Abs(($kp.StartTime.ToUniversalTime()-[datetime]::Parse($kr.RootStart).ToUniversalTime()).TotalSeconds) -lt 1) {
                                $redId = 'KORUNAN-PID-001'
                                $red = "kayitli isci PID $h korunuyor; yalniz sahip oturum beyin codex kapat $($kr.Id) kullanabilir."
                                break
                            }
                        } catch { }
                    }
                }
                if ($red) { break }
                if ($korunan.ContainsKey($h)) { $redId = 'KORUNAN-PID-001'; $red = "korunan surec PID $h ($($korunan[$h])) hedefleniyor: bu bir ajan oturumu ya da onun ata surecidir. Oldurmek gerekiyorsa kullanici kendisi yapmali."; break }
            }
        }
    }

    $not = $cmd; if ($not.Length -gt 160) { $not = $not.Substring(0, 160) }
    try { $pr = Protect-BeyinSecrets -Text $not -Vault $vault; $not = $(if ([int]$pr.Failed -gt 0) { '(maske uygulanamadi)' } else { [string]$pr.Text }) } catch { $not = '(maske hatasi)' }
    if ($red) {
        Write-BeyinMakbuz -Paths $p -Script 'kill-guard' -Outcome 'RED' -Agent (Get-BeyinAgent) -Note ("[$redId] " + $not)
        [Console]::Error.WriteLine("[Beyin kill guard] ENGELLENDI [kural: $redId]: $red")
        exit 2
    }
    if ($oldurFiili -or (M $cmd '(?i)\bpkill\b|\bkillall\b')) {
        Write-BeyinMakbuz -Paths $p -Script 'kill-guard' -Outcome 'GECTI' -Agent (Get-BeyinAgent) -Note $not
    }
    exit 0
} catch {
    # Tani: BEYIN_KG_HATA=1 iken fail-open nedeni stderr'e yazilir (normalde sessiz).
    if ($env:BEYIN_KG_HATA -eq '1') { [Console]::Error.WriteLine("[kill guard] fail-open: " + $_.Exception.Message + " @ " + $_.InvocationInfo.ScriptLineNumber) }
    exit 0
}
