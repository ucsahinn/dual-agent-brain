function Initialize-BeyinFastState {
$script:BeyinAyarCache = $null
$script:BeyinAyarKayitlari = $null
$script:BeyinUtf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:BeyinRxCI = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase,CultureInvariant'
$script:BeyinRxCIM = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase,CultureInvariant,Multiline'
$script:BeyinRxCIMS = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase,CultureInvariant,Multiline,Singleline'
$script:BeyinRxZamanAsimi = [TimeSpan]::FromSeconds(5)
$script:BeyinIlgiliBaslikRx = '^##[ \t]*[Iiİı]lgili notlar[ \t\r]*$'
$script:BeyinIlgiliBolumRx  = $script:BeyinIlgiliBaslikRx + '.*?(?=^#{1,6}[ \t]+\S|\z)'
$script:BeyinJenerikYaprak = @(
    'desktop', 'documents', 'downloads', 'belgeler', 'masaustu',
    'src', 'source', 'sources', 'repo', 'repos', 'projects', 'proje', 'projeler',
    'work', 'workspace', 'tmp', 'temp', 'new', 'test', 'tests', 'bin', 'dist',
    'build', 'out', 'node_modules', 'home', 'users', 'user', 'appdata', 'local'
)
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
$script:BeyinSonmeOnbellek = $null
$script:BeyinSonmeDamga = 0
$script:BeyinOnayKartRx = 'TASK-[A-Za-z0-9](?:[A-Za-z0-9-]{0,46}[A-Za-z0-9])?'
$script:BeyinMaskeSayac = 0
$script:BeyinMaskeDusen = 0
$script:BeyinEmbedModel = Get-BeyinAyar 'BEYIN_EMBED_MODEL' (Get-BeyinAyarVars 'BEYIN_EMBED_MODEL')
$script:BeyinOllamaUrl  = (Get-BeyinAyar 'BEYIN_OLLAMA_URL' (Get-BeyinAyarVars 'BEYIN_OLLAMA_URL')).TrimEnd('/')
$script:BeyinVecCache   = $null
}

function Add-BeyinOnay {
    param([hashtable]$Paths, [string]$TaskId, [string]$Kanal = 'sohbet', [string]$Ajan = '', [string]$Session = '', [string]$Tur = '')
    $r = @{ Ok = $false; Hata = ''; Yol = '' }
    try {
        if ($Tur -and $Tur -ne 'baslat' -and $Tur -ne 'birlestir') { $r.Hata = "gecersiz onay turu: $Tur"; return $r }
        if (-not (Test-BeyinOnayKimligi -Id $TaskId -Tur $Tur)) { $r.Hata = $(if ($Tur) { "gecersiz kosu kimligi: $TaskId" } else { "gecersiz kart kimligi: $TaskId" }); return $r }
        $dir = Join-Path $Paths.ScrState 'approvals'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $inv = [Globalization.CultureInfo]::InvariantCulture
        if ($Tur) {
            $o = [ordered]@{ v = 2; taskId = $TaskId; runId = $TaskId; tur = $Tur; nonce = [guid]::NewGuid().ToString('N').Substring(0, 12); approvedAt = (Get-Date).ToString('o', $inv)
                             kanal = $Kanal; ajan = $Ajan; session = $Session; kullanildi = ''; kullanan = '' }
        } else {
            $o = [ordered]@{ v = 1; taskId = $TaskId; nonce = [guid]::NewGuid().ToString('N').Substring(0, 12); approvedAt = (Get-Date).ToString('o', $inv)
                             kanal = $Kanal; ajan = $Ajan; session = $Session; kullanildi = ''; kullanan = '' }
        }
        $f = Get-BeyinOnayYolu -Paths $Paths -Id $TaskId -Tur $Tur
        Write-BeyinText -Path $f -Text (ConvertTo-Json -InputObject $o -Compress)
        $r.Ok = [bool](Test-Path -LiteralPath $f); $r.Yol = $f
        # B8: onay karari hash zincirine (pano karti: 'pano', takim kosusu: 'takim'). Yalniz kimlik/kanal/tur; nonce ve metin girmez. Best-effort.
        try { if ($r.Ok -and $Paths.Vault -and (Get-Command Add-BeyinZincirKaydi -ErrorAction SilentlyContinue)) { [void](Add-BeyinZincirKaydi -Vault $Paths.Vault -Tur $(if ($Tur) { 'takim' } else { 'pano' }) -Olay 'onay-verildi' -Se 'SE2' -Veri @{ id = $TaskId; tur = [string]$Tur; kanal = [string]$Kanal }) } } catch { }
    } catch { $r.Hata = $_.Exception.Message }
    return $r
}

function Add-BeyinText {
    param([string]$Path, [string]$Text)
    # FileShare.ReadWrite lets independent handles seek to the same EOF and
    # overwrite successful appends. Hold the file's exclusive writer lease
    # through flush/disposal; readers remain allowed. Retry only acquisition,
    # never a partially completed write (which could duplicate a record).
    $bytes = $script:BeyinUtf8NoBom.GetBytes($Text)
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    $fs = $null
    while ($null -eq $fs) {
        try {
            $fs = [IO.File]::Open($Path, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        } catch [IO.IOException] {
            $native = $_.Exception.HResult -band 0xffff
            if ($native -notin @(32, 33) -or $deadline.Elapsed.TotalSeconds -ge 30) { throw }
            Start-Sleep -Milliseconds 20
        }
    }
    try { $fs.Write($bytes, 0, $bytes.Length); $fs.Flush($true) } finally { $fs.Dispose() }
}

function Close-BeyinHandoff {
    # Acik aktarimi kapatir (status=tamam). Zaten kapaliysa $false.
    param([hashtable]$Paths, [string]$Id, [string]$DoneBy = '', [string]$Agent = '')
    try {
        $h = Get-BeyinHandoff -Paths $Paths -Id $Id
        if (-not $h -or [string]$h.status -ne 'acik') { return $false }
        if (-not $Agent) {
            # A single-shot self-devir is consumed by the memory engine on
            # behalf of its stored owner, including cross-agent summarizers.
            # Ordinary messages and explicit callers retain recipient checks.
            if ($h.kind -eq 'devir' -and $h.to -in @('claude','codex') -and $h.from.agent -eq $h.to) { $Agent = [string]$h.to }
            else { $Agent = Get-BeyinAgent }
        }
        if (-not (Set-BeyinHandoffState -Paths $Paths -Id $Id -State completed -Agent $Agent -DoneBy $DoneBy)) { return $false }
        # Any successful status change must refresh the derived view. session-start
        # closes one-shot handoffs here, outside the CLI's explicit refresh path.
        $null = Update-BeyinAktarimlarMd -Paths $Paths
        return $true
    } catch { return $false }
}

function ConvertTo-BeyinDuzYol {
    # Windows 'verbatim' oneklerini soyar: '\\?\C:\x' -> 'C:\x', '\\?\UNC\srv\p' -> '\\srv\p'.
    # Ileri egik cizgiyi ters cevirir, sondaki ayraci atar. Ayni dosya = ayni anahtar.
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $Path }
    $t = $Path
    if ($t.StartsWith('\\?\UNC\', [StringComparison]::OrdinalIgnoreCase)) { $t = '\\' + $t.Substring(8) }
    elseif ($t.StartsWith('\\?\')) { $t = $t.Substring(4) }
    return ($t.Replace('/', '\').TrimEnd('\'))
}

function ConvertTo-BeyinUnitVector {
    param([float[]]$V)
    $n = 0.0
    for ($i = 0; $i -lt $V.Length; $i++) { $n += [double]$V[$i] * [double]$V[$i] }
    $n = [math]::Sqrt($n)
    $u = New-Object float[] $V.Length
    if ($n -le 0) { return $u }
    for ($i = 0; $i -lt $V.Length; $i++) { $u[$i] = [float]($V[$i] / $n) }
    return $u
}

function Find-BeyinRelevantConcepts {
    # Sorgu metnine en yakin kavramlari doner. Eslesme yoksa BOS dizi.
    param(
        [hashtable]$Paths,
        [string]$Query,
        [int]$EnFazla = 2,
        [int]$Esik = 2,         # kac AYRI terim tutmali (baslik terimi 2 sayar)
        [switch]$SonmeYok,
        # Yalniz kendiliginden eklenen ipucu icin; 'beyin ara' suzulmez (rankConcepts {rare} ile ayni).
        [switch]$Nadir
    )
    $qt = @(Get-BeyinKelimeler -Text $Query)
    if ($qt.Count -lt 2) { return @() }   # tek kelimelik prompt: sinyal yok

    $idx = @(Get-BeyinConceptIndex -Paths $Paths)
    if ($idx.Count -eq 0) { return @() }

    $skorlu = New-Object System.Collections.Generic.List[object]
    $df = @{}
    foreach ($it in $idx) {
        $skor = 0; $tutan = @(); $gecen = @{}
        # Score one heading-bounded chunk at a time; unrelated sections cannot
        # jointly satisfy the two-term relevance gate. Old caches remain readable.
        $chunks = @([pscustomobject]@{terim=@($it.gterim)}) + @($it.parcalar | Where-Object { $_ })
        foreach ($chunk in $chunks) {
            $chunkScore = 0; $matched = @()
            foreach ($t in $qt) {
                if ($it.bterim -contains $t) { $chunkScore += 2; $matched += $t }
                elseif ($chunk.terim -contains $t) { $chunkScore++; $matched += $t }
            }
            foreach ($t in $matched) { $gecen[$t] = 1 }
            if ($chunkScore -gt $skor) { $skor=$chunkScore; $tutan=$matched }
        }
        foreach ($t in $gecen.Keys) { $df[$t] = 1 + [int]$df[$t] }
        # IKI KOSUL BIRDEN: hem agirlikli skor esigi hem EN AZ IKI AYRI TERIM.
        #
        # Tek basina skor esigi yetmiyor, cunku baslikta gecen bir terim 2 puan
        # ediyor - yani TEK bir yaygin kelime esigi geciyordu. Olculdu: "bana
        # bir kek tarifi ver" sorgusu, sirf 'tarifi' kelimesi yuzunden
        # "MiniMax Music 3 Caption Tarifi" notunu getiriyordu.
        #
        # Iki ayri terim sarti bunu keser: gercek bir konu ortusmesinde birden
        # fazla terim tutar, rastlantisal kelime eslesmesinde tutmaz.
        if ($skor -ge $Esik -and $tutan.Count -ge 2) {
            $skorlu.Add([pscustomobject]@{ Item = $it; Skor = $skor; Tutan = @($tutan) })
        }
    }
    # NADIR KELIME (1.16.7): tutan terimlerden en az ikisi notlarin %5'inden azinda gecmeli; 'zaman' + 'gerekir' gibi
    # iki siradan kelime konu ortusmesi degildir. Olculdu (832 not): 24 konu disi soruda yanlis 9 -> 1, rank-1 ayni.
    if ($Nadir -and $idx.Count -ge 50) {
        $enCok = [math]::Max([double]3, [double]($idx.Count * 0.05))   # int ilk arguman yuvarlatir, Node'dan ayrisir
        $kalan = New-Object System.Collections.Generic.List[object]
        foreach ($x in $skorlu) { if (@($x.Tutan | Where-Object { $df[$_] -le $enCok }).Count -ge 2) { $kalan.Add($x) } }
        $skorlu = $kalan
    }
    if ($skorlu.Count -eq 0) { return @() }
    if (-not $SonmeYok) {
        $sn = Get-BeyinKullanimSonme -Paths $Paths
        if ($sn.Count -gt 0) {
            foreach ($x in $skorlu) { $sk = ([string]$x.Item.dosya).ToLowerInvariant(); if ($sn.ContainsKey($sk)) { $x.Skor = [math]::Round($x.Skor * $sn[$sk], 2) } }
        }
    }
    return @($skorlu.ToArray() | Sort-Object Skor -Descending | Select-Object -First $EnFazla)
}

function Find-BeyinRelevantConceptsVec {
    # Vektor + anahtar kelime hibrit geri getirme. Donus: @{ Ok; Sonuc=@(...) }.
    # Ok=$false -> vektor yolu kullanilamadi, cagiran kelime yoluna duser.
    # Sonuc ogeleri Find-BeyinRelevantConcepts ile AYNI sekil: Item, Skor, Tutan (+ Cos).
    param(
        [hashtable]$Paths,
        [string]$Query,
        [int]$EnFazla = 2,
        [int]$TopK = 6,
        [double]$MinBenzerlik = 0.42,   # olculdu: dogru not 0.45-0.67, medyan 0.33-0.40 (bge-m3)
        [int]$TimeoutMs = 800,
        # F2: RRF uses the union of independent vector and keyword rankings.
        # Frozen holdout 2026-10-28: hybrid and rrf60 rank-1 both 0.969 (32 cases).
        [string]$Fusion = '',
        [switch]$SonmeYok,
        # Yalniz kendiliginden eklenen ipuclari icin; elle arama ('beyin ara') suzulmez.
        [switch]$OneCikma
    )
    $r = @{ Ok = $false; Sonuc = @() }
    if (-not $Fusion) { $Fusion = Get-BeyinRetrievalFusion }
    try {
        $vi = Get-BeyinVectorIndex -Paths $Paths
        if (-not $vi) { return $r }
        # Ham prompt HTTP'ye gider (BEYIN_OLLAMA_URL uzak olabilir): once sir maskele (2026-09-16).
        $q = [string]$Query
        if ($q.Length -gt 1000) { $q = $q.Substring(0, 1000) }
        # Redaksiyon duserse sorgu MASKELENMEMIS olur; bu metin kavram
        # eslestirmede kullanilip makbuz notuna dusebilir. Dusen desende
        # sorguyu kullanma - geri getirme bir kolayliktir, sir sizdirmaya
        # degmez. (2026-09-18 sozlesme tutarliligi turu.)
        try {
            $pr = Protect-BeyinSecrets -Text $q
            if ($pr.Failed -gt 0) { $q = '' } else { $q = $pr.Text }
        } catch { $q = '' }
        $emb = Invoke-BeyinOllamaEmbed -Texts @($q) -TimeoutMs $TimeoutMs
        if (-not $emb.Ok) { return $r }
        $qv = ConvertTo-BeyinUnitVector ([float[]]$emb.Vectors[0])
        if ($qv.Length -ne $vi.Dim) { return $r }
        $r.Ok = $true

        # Kosinus = birim vektorlerin ic carpimi (saf PowerShell; 114x1024 ~ 0.2 sn)
        $all = $vi.All; $dim = $vi.Dim; $n = $vi.N
        $skor = New-Object double[] $n
        for ($i = 0; $i -lt $n; $i++) {
            $acc = 0.0; $b = $i * $dim
            for ($j = 0; $j -lt $dim; $j++) { $acc += $all[$b + $j] * $qv[$j] }
            $skor[$i] = $acc
        }
        # ONE CIKMA KAPISI (prompt-counter-native.mjs standoutFloor ile ayni): ortalama + 3 standart sapma, en az 50 not.
        $taban = [double]::NegativeInfinity
        if ($OneCikma -and $n -ge 50) {
            $top = 0.0; foreach ($s in $skor) { $top += $s }; $ort = $top / $n
            $kare = 0.0; foreach ($s in $skor) { $kare += ($s - $ort) * ($s - $ort) }
            $taban = $ort + 3 * [math]::Sqrt($kare / $n)
        }
        $sira = @(0..($n - 1) | Sort-Object { -$skor[$_] } | Select-Object -First $TopK)

        # Hibrit: kelime tutusu
        $qt = @(Get-BeyinKelimeler -Text $Query)
        $idx = @(Get-BeyinConceptIndex -Paths $Paths)
        $idxMap = @{}
        foreach ($it in $idx) { $idxMap[[IO.Path]::GetFileNameWithoutExtension($it.dosya).ToLowerInvariant()] = $it }
        $secilen = New-Object System.Collections.Generic.List[object]
        foreach ($i in $sira) {
            $cos = [double]$skor[$i]
            if ($cos -lt $MinBenzerlik -or $cos -lt $taban) { continue }
            $slug = ([string]$vi.Meta.items[$i].slug).ToLowerInvariant()
            if (-not $idxMap.ContainsKey($slug)) { continue }   # not silinmis; gom yenilenince duser
            $it = $idxMap[$slug]
            $bt = 0; $gt = 0; $tutan = New-Object System.Collections.Generic.List[string]
            foreach ($t in $qt) {
                if ($it.bterim -contains $t) { $bt++; $tutan.Add($t) }
                elseif ($it.gterim -contains $t) { $gt++; $tutan.Add($t) }
            }
            # KADEMELI ESIK (2026-09-18, kosarak olculdu).
            # Eski kural: "hic kelime tutmuyorsa 0.60, tutuyorsa 0.42". Yani
            # TEK bir genel kelime (ornek: 'eski', 'test') 0.18'lik bir cos
            # indirimi satin aliyordu ve alakasiz notlar 0.52'de geciyordu.
            # Olculdu: uc gercek istemde gelen alti notun besi boyle gecmisti.
            #
            # Simdi indirim KANITIN GUCUYLE oransal:
            #   iki+ BASLIK terimi  -> 0.42  (baslik terimleri kuratorlu, guclu)
            #   bir  BASLIK terimi  -> 0.50
            #   iki+ GOVDE terimi   -> 0.55
            #   digeri (0 ya da 1)  -> 0.60  (yalniz yuksek benzerlik gecer)
            $esik = if ($bt -ge 2) { $MinBenzerlik }
                    elseif ($bt -eq 1) { [math]::Max($MinBenzerlik, 0.55) }
                    elseif ($gt -ge 2) { [math]::Max($MinBenzerlik, 0.55) }
                    else { 0.60 }
            if ($cos -lt $esik) { continue }
            $hibrit = [math]::Round($cos * 10 + $bt * 2 + $gt, 2)
            $secilen.Add([pscustomobject]@{ Item = $it; Skor = $hibrit; Tutan = @($tutan.ToArray()); Cos = [math]::Round($cos, 3); Kel = ($bt * 2 + $gt) })
        }
        $liste = @($secilen.ToArray())
        if ($Fusion -match '^rrf(\d+)$') {
            $rrfK = [int]$Matches[1]
            $keywords = @(Find-BeyinRelevantConcepts -Paths $Paths -Query $Query -EnFazla $TopK -SonmeYok)
            $liste = @(Merge-BeyinRanks -Vector @($liste | Sort-Object Cos -Descending) -Keyword $keywords -K $rrfK)
        }
        if (-not $SonmeYok) {
            $sn = Get-BeyinKullanimSonme -Paths $Paths
            if ($sn.Count -gt 0) {
                foreach ($x in $liste) { $sk = ([string]$x.Item.dosya).ToLowerInvariant(); if ($sn.ContainsKey($sk)) { $x.Skor = [math]::Round($x.Skor * $sn[$sk], 3) } }
            }
        }
        $r.Sonuc = @($liste | Sort-Object Skor -Descending | Select-Object -First $EnFazla)
    } catch { }
    return $r
}

function Get-BeyinKomutAdi {
    # Ajana gosterilen komut adi. Codex'in korumali alani baska kullanici altinda calisir; orada PowerShell
    # beyin.ps1'i "running scripts is disabled" diye reddeder (olculdu 2026-12-17). beyin.cmd ilkeye takilmaz.
    param([string]$Agent = (Get-BeyinAgent))
    if ($Agent -eq 'codex') { return 'beyin.cmd' }
    return 'beyin'
}

function Get-BeyinAgent {
    # Hangi ajan bu kancayi calistirdi. Launcher BEYIN_AGENT'i ayarlar.
    # Vault TEK BEYIN: Claude Code ve Codex ayni motoru cagiriyor, gunluk log
    # blogu hangisinin urettigini gosteriyor.
    #
    # AJANIN KENDI KABUGU (2026-10-07): kanca disinda, ajan 'beyin aktar' gibi bir komutu
    # kendi kabugundan calistirdiginda BEYIN_AGENT yoktur. Eskiden bu durumda HER ZAMAN
    # 'claude' donuyordu: Codex'in yazdigi aktarimlar 'claude' etiketiyle gidiyordu (canli
    # olculdu: baska bir projenin oturumlari). Sira: BEYIN_AGENT > Claude Code isareti (CLAUDECODE) >
    # Codex isaretleri (CODEX_SESSION_ID, CODEX_THREAD_ID, CODEX_MANAGED_BY_*, CODEX_SANDBOX) > claude.
    if ($env:BEYIN_AGENT -eq 'codex') { return 'codex' }
    if ($env:BEYIN_AGENT -eq 'claude') { return 'claude' }
    if ($env:CLAUDECODE -eq '1') { return 'claude' }
    if ($env:CODEX_SESSION_ID -or $env:CODEX_THREAD_ID -or $env:CODEX_MANAGED_BY_NPM -or $env:CODEX_MANAGED_BY_BUN -or
        $env:CODEX_MANAGED_BY_PNPM -or $env:CODEX_MANAGED_PACKAGE_ROOT -or $env:CODEX_SANDBOX) { return 'codex' }
    return 'claude'
}

function Get-BeyinAyar([string]$Ad, [string]$Varsayilan) {
    try {
        $o = [Environment]::GetEnvironmentVariable($Ad, 'Process')
        if ($o) { return [string]$o }
        $t = Get-BeyinAyarTablo
        if ($t -and $t.ContainsKey($Ad)) {
            $d = [string]$t[$Ad]
            if ($d) { return $d }
        }
    } catch { }
    return [string]$Varsayilan
}

function Get-BeyinAyarDosyasi {
    return (Join-Path $env:USERPROFILE '.beyin\ayar.json')
}

function Get-BeyinAyarKayit {
    # Tek bir envanter satiri, yoksa $null.
    param([string]$Ad)
    foreach ($kyt in (Get-BeyinAyarKayitlari)) { if ($kyt.Ad -eq $Ad) { return $kyt } }
    return $null
}

function Get-BeyinAyarKayitlari {
    # @( @{ Ad; Varsayilan; Secenekler; Aciklama } ) - kullanici ayarlanabilir
    # ayarlarin TEK listesi. Yeni ayar eklerken: buraya bir satir + ilgili
    # yerde Get-BeyinAyar cagrisi. Kopyasini baska bir betige YAZMA.
    if ($null -ne $script:BeyinAyarKayitlari) { return $script:BeyinAyarKayitlari }
    $script:BeyinAyarKayitlari = @(
        @{ Ad = 'BEYIN_GETIRME_RRF'; Varsayilan = '0'; Secenekler = @('0','1'); Aciklama = 'RRF retrieval fusion opt-in (0: hybrid, 1: rrf60)' },
        @{ Ad = 'BEYIN_OZETLEYICI';  Varsayilan = 'auto';                   Secenekler = @('auto', 'claude', 'codex'); Aciklama = 'Ozetleyici arka uc' },
        @{ Ad = 'BEYIN_CODEX_MODEL'; Varsayilan = '';                       Secenekler = @();                          Aciklama = 'Codex arka ucu model adi (bos = codex varsayilani)' },
        @{ Ad = 'BEYIN_EMBED_MODEL'; Varsayilan = 'bge-m3';                 Secenekler = @();                          Aciklama = 'Ollama gomme modeli' },
        @{ Ad = 'BEYIN_OLLAMA_URL';  Varsayilan = 'http://127.0.0.1:11434'; Secenekler = @();                          Aciklama = 'Ollama adresi (localhost yazma: +2 sn IPv6 denemesi)' },
        @{ Ad = 'BEYIN_FLUSH_BUTCE'; Varsayilan = '200';                    Secenekler = @();                          Aciklama = 'Gunluk model cagrisi tavani (1-1000)' },
        @{ Ad = 'BEYIN_BEKCI_COMMIT';   Varsayilan = '95';                   Secenekler = @();                          Aciklama = 'Kaynak bekcisi: commit yuzdesi esigi (95); asilinca oturum acilisinda tek uyari satiri' },
        @{ Ad = 'BEYIN_BEKCI_BOSTA_DK'; Varsayilan = '120';                  Secenekler = @();                          Aciklama = 'Kaynak bekcisi: bosta oturum esigi, dakika (10-1440)' },
        @{ Ad = 'BEYIN_KANAL_TIMEOUT'; Varsayilan = '900'; Secenekler = @(); Aciklama = 'Codex kanal zaman asimi, saniye (60-3600)' },
        @{ Ad = 'BEYIN_KAPASITE_MIN_RAM_GB'; Varsayilan = '4'; Secenekler = @(); Aciklama = 'Ajan kapasitesi icin gereken en az bos RAM (GB)' },
        @{ Ad = 'BEYIN_CLAUDE_TAVAN';   Varsayilan = '9500';                 Secenekler = @();                          Aciklama = 'Claude Code acilis baglami toplam tavani, karakter (4000-9800). Claude Code 10.000 karakteri asan kanca ciktisini dosyaya atip modele ~2 KB onizleme verir (2026-10-05 transkriptten olculdu)' },
        @{ Ad = 'BEYIN_BRIFING_KIME';   Varsayilan = 'claude';               Secenekler = @('claude', 'codex');         Aciklama = 'Sahipsiz pano kartinin brifingi kime gider (koordinator ajan). Sahipli kartta karsi ajan secilir.' },
        @{ Ad = 'BEYIN_PANO_ONAY';      Varsayilan = 'zorunlu';              Secenekler = @('zorunlu', 'kapali');        Aciklama = 'Pano karti done icin insan onayi (sohbete onayla TASK-x ya da beyin pano onayla). kapali = eski davranis.' },
        @{ Ad = 'BEYIN_KILL_GUARD';     Varsayilan = 'acik';                 Secenekler = @('acik', 'kapali');           Aciklama = 'Surec oldurme korumasi (PreToolUse kancasi, kayitliysa): ajanlari ad ile toptan olduren ve korunan PID hedefleyen komutlari reddeder. Kayit: kur.ps1 -KillGuard' },
        @{ Ad = 'BEYIN_SONME';          Varsayilan = 'acik';                 Secenekler = @('acik', 'kapali');           Aciklama = 'Kullanim sonmesi: 14 gunde 5+ olculebilir enjeksiyonda hic acilmayan/anilmayan kavram notunun geri getirme skoru x0.6 (beyin kullanim 14 hesaplar; 14 gunden taze not muaf)' },
        @{ Ad = 'BEYIN_AGENTCHEF_KOK';  Varsayilan = '';                       Secenekler = @(); Aciklama = 'AgentChef checkout yolu; bos ise otomatik bulunur (ev, Belgeler, Masaustu, source\repos, src, dev, code ...). Pano, takim ve bekci kullanir.' },
        @{ Ad = 'BEYIN_PANO_KOORDINATOR'; Varsayilan = 'leadership_coordinator'; Secenekler = @('backend_coordinator', 'devops_coordinator', 'leadership_coordinator', 'product_coordinator', 'qa_coordinator', 'ui_coordinator', 'marketing_coordinator'); Aciklama = 'beyin pano create icin varsayilan --owner-coordinator (AgentChef katalog koordinatoru); -Koordinator ile ezilir' },
        @{ Ad = 'BEYIN_BILDIRIM';       Varsayilan = 'acik';                 Secenekler = @('acik', 'kapali');           Aciklama = 'Kosu paneli Windows bildirimi: onay bekliyor, isci bitti, kota siniri, dogrulama/kontrol dustu, gozetmen durdu. Yalniz kosu genel gorunumu acikken.' },
        @{ Ad = 'BEYIN_MERKEZ_SES';     Varsayilan = 'kapali';               Secenekler = @('kapali', 'ton', 'toast');   Aciklama = 'beyin merkez sesli bildirim (ISTEGE BAGLI): ton = hata/onay/kosu bitti icin uc ayri kisa ton, toast = Windows bildirimi sesiyle, kapali = sessiz. Ayni olay icin bir kez.' },
        @{ Ad = 'BEYIN_MERKEZ_ONAY';    Varsayilan = 'tus';                  Secenekler = @('tus', 'kod', 'kapali');     Aciklama = 'beyin merkez eylem onayi (5 Isler): tus = onay penceresinde Y, kod = ekrandaki 4 haneli kod, kapali = merkezden insan onayi verilmez (yalniz sohbet satiri). ADR-014.' },
        @{ Ad = 'BEYIN_MERKEZ_OTO';     Varsayilan = 'kapali';               Secenekler = @('kapali', 'acik');           Aciklama = 'beyin merkez oto-duzeltme baslangic durumu: acik = guvenli adimlar (maliyet taramasi, isci sonuclarini toplama) kendiliginden; onay ve durdurma ASLA oto degil. Panelde z ile degisir.' },
        @{ Ad = 'BEYIN_MERKEZ_FARE';    Varsayilan = 'acik';                 Secenekler = @('acik', 'kapali');           Aciklama = 'beyin merkez fare: acik = sekme/satir/alt cubuk tiklanir, teker kaydirir (metin secmek icin Shift+surukle); kapali = yalniz klavye. Onay penceresi fareyle ONAYLANMAZ.' },
        @{ Ad = 'BEYIN_MERKEZ_KOTA';    Varsayilan = 'acik';                 Secenekler = @('acik', 'kapali');           Aciklama = 'beyin merkez Claude abonelik kotasi karti (5 saat / 7 gun): acik = Claude Code girisiyle 2 dk arayla okunur (belgelenmemis uc; jeton hicbir yere yazilmaz), kapali = kart yok, ag cagrisi yok.' },
        @{ Ad = 'BEYIN_MERKEZ_BELLEK_MB'; Varsayilan = '1536';               Secenekler = @();                           Aciklama = 'beyin merkez bellek emniyet supabi (MB): 10 dk''lik toplamadan sonra ozel bellek bunu asarsa panel, kosan is yokken, sekmesini koruyarak kendini yeniden yukler; 0 = kapali.' },
        @{ Ad = 'BEYIN_MERKEZ_SESSIZ';  Varsayilan = 'yok';                  Secenekler = @();                           Aciklama = 'beyin merkez sessiz saatleri SS-SS (or. 23-08: gece 23 ile sabah 08 arasi ses yok); yok = her zaman.' },
        @{ Ad = 'BEYIN_MERKEZ_ZEMIN';   Varsayilan = 'osc';                  Secenekler = @('osc', 'boya', 'kapali');    Aciklama = 'beyin merkez zemini: osc = Windows Terminal sekme zeminini Aurora laciverti yapar (cikista geri alir), boya = her satiri zeminle boyar (diger terminaller), kapali = terminal zemini.' },
        @{ Ad = 'BEYIN_BRAIN_CLI';   Varsayilan = '';                       Secenekler = @();                          Aciklama = 'brain-cli.mjs yolu (istege bagli, beyin yedek)' },
        @{ Ad = 'BEYIN_DEPO';        Varsayilan = 'https://github.com/ucsahinn/dual-agent-brain'; Secenekler = @();    Aciklama = 'Motor guncelleme deposu (fork ettiysen kendi adresini yaz)' },
        # Dosyaya = $false: 'beyin ayar' listesinde GORUNUR (etkin vault ve kaynagi
        # oradan okunuyor) ama ~\.beyin\ayar.json'a YAZILAMAZ - kaydi vault.txt.
        # Eskiden bu kural uc yerde ayri ayri elle kodluydu (ayar.ps1'de iki, burada bir).
        @{ Ad = 'BEYIN_VAULT';       Varsayilan = (Join-Path $env:USERPROFILE 'Documents\Beyin'); Secenekler = @();     Aciklama = 'Vault yolu (kaydi ~\.beyin\vault.txt)'; Dosyaya = $false }
    )
    return $script:BeyinAyarKayitlari
}

function Get-BeyinAyarTablo {
    # Dosya surec basina BIR KEZ okunur; sonrasi onbellekten.
    if ($null -ne $script:BeyinAyarCache) { return $script:BeyinAyarCache }
    $t = @{}
    try {
        $f = Get-BeyinAyarDosyasi
        if ([System.IO.File]::Exists($f)) {
            $ham = [System.IO.File]::ReadAllText($f, [System.Text.Encoding]::UTF8)
            if ($ham) {
                foreach ($m in [regex]::Matches($ham, '"(?<k>BEYIN_[A-Z_]+)"\s*:\s*"(?<v>[^"]*)"')) {
                    $dv = $m.Groups['v'].Value
                    # JSON kacislari: yollardaki '\\' -> '\', '\"' -> '"'.
                    if ($dv.IndexOf('\') -ge 0) { $dv = $dv -replace '\\(.)', '$1' }
                    $t[$m.Groups['k'].Value] = $dv
                }
            }
        }
    } catch { $t = @{} }
    $script:BeyinAyarCache = $t
    return $t
}

function Get-BeyinAyarVars {
    # Bir ayarin ENVANTERDEKI varsayilani. Calisma zamani varsayilanlari da
    # buradan gelir, boylece kopya kalmaz.
    #
    # NEDEN (2026-09-18 denetiminde olculdu): varsayilan iki yerde durunca
    # kacinilmaz olan oldu ve kactilar. Envanter BEYIN_FLUSH_BUTCE icin '80'
    # diyordu, calisma zamani '200' kullaniyordu. Hicbir ayar yazilmamis bir
    # makinede 'beyin ayar BEYIN_FLUSH_BUTCE' "etkin deger: 80" basarken
    # 'beyin durum' ayni anda "33 / 200 flush tavani" basiyordu: ikisi de
    # kendi kopyasina gore dogruydu, biri kullaniciya yalan soyluyordu.
    param([string]$Ad)
    $kyt = Get-BeyinAyarKayit -Ad $Ad
    if ($null -eq $kyt) { return '' }
    return [string]$kyt.Varsayilan
}

function Get-BeyinConceptIndex {
    # Kavram notlarinin hafif indeksi. ONBELLEKLI.
    #
    # NEDEN ONBELLEK: bu fonksiyon UserPromptSubmit'ten cagriliyor, yani HER
    # prompt'ta. 84 dosyayi her seferinde acmak 5 sn tavanini zorlar ve
    # kullanicinin her mesajina gecikme ekler. Parmak izi = not sayisi + en
    # yeni degisiklik zamani; degismediyse tek bir JSON okunur.
    param([hashtable]$Paths)
    $conceptDir = Join-Path $Paths.Compiled 'concepts'
    if (-not (Test-Path -LiteralPath $conceptDir)) { return @() }

    $dosyalar = @(Get-ChildItem -LiteralPath $conceptDir -Filter '*.md' -File -ErrorAction SilentlyContinue)
    if ($dosyalar.Count -eq 0) { return @() }

    $enYeni = ($dosyalar | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).LastWriteTimeUtc.Ticks
    # 'v2-' (2026-10-05): terimler artik ek soyucudan geciyor ve 'guncel' alani
    # eklendi; eski onbellek ayni parmak iziyle bayat kalirdi.
    # Tarih damgasi: invalid_at gun donunce onbellek gecersizlesir (review #4)
    $parmak = "v5-gecerlilik-$((Get-Date).ToString('yyyy-MM-dd'))-$($dosyalar.Count)-$enYeni"
    # UZANTI '.dat', '.json' DEGIL (2026-09-11).
    #
    # brain-cli vault'taki .json dosyalarini sema denetiminden geciriyor ve
    # onbellekte tutulan kavram ozetlerinden biri GERCEK JSX kodu iceriyordu:
    # 'style={{...}}'. Yer tutucu dedektoru bunu cozulmemis bir sablon sandi
    # ve denetimi kirmiziya dusurdu - yanlis pozitif.
    #
    # Bu dosya MAKINE DURUMUDUR, denetlenecek bir not degil; icerigi de
    # tamamen turetilmis (silinirse kendini yeniden kurar). Taranmayan bir
    # uzantiya tasimak, tarayiciyi yaniltmadan onu kapsam disinda tutuyor.
    $onbellek = Join-Path $Paths.ScrState 'kavram-indeks.dat'

    if (Test-Path -LiteralPath $onbellek) {
        try {
            $o = Get-Content -LiteralPath $onbellek -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($o.parmak -eq $parmak -and $o.items) { return @($o.items) }
        } catch { }
    }

    $items = New-Object System.Collections.Generic.List[object]
    foreach ($f in $dosyalar) {
        try {
            # Yalniz BAS KISIM okunur: frontmatter + baslik + ilk paragraf.
            # Tam govde eslesme icin gerekli degil ve maliyeti buyutur.
            $ilk = @(Get-Content -LiteralPath $f.FullName -TotalCount 40 -Encoding UTF8 -ErrorAction SilentlyContinue)
            if (-not $ilk) { continue }
            $metin = $ilk -join "`n"

            $baslik = ''
            $m = [regex]::Match($metin, '(?m)^title:\s*"?([^"\r\n]+)"?\s*$')
            if ($m.Success) { $baslik = $m.Groups[1].Value.Trim() }
            if (-not $baslik) {
                $m2 = [regex]::Match($metin, '(?m)^#\s+(.+)$')
                if ($m2.Success) { $baslik = $m2.Groups[1].Value.Trim() }
            }
            if (-not $baslik) { $baslik = [IO.Path]::GetFileNameWithoutExtension($f.Name) }

            # Govde: frontmatter'dan ve '# Baslik' satirindan SONRAKI ilk paragraf
            $govde = ''
            $fmSon = $metin.IndexOf("`n---", 4)
            $kalan = if ($fmSon -gt 0) { $metin.Substring($fmSon + 4) } else { $metin }
            foreach ($ln in ($kalan -split "`n")) {
                $t = $ln.Trim()
                if (-not $t -or $t.StartsWith('#') -or $t.StartsWith('---')) { continue }
                $govde = $t
                break
            }

            # TAZELIK (2026-10-05, hafiza-os kaynak-bagi fikrinin ucuz hali): notun
            # 'updated' gunu enjeksiyon satirina yazilir; model eski bilgiyi
            # guncel karardan ayirabilsin.
            # E34 (2026-12-10): GECERLILIK. status superseded/invalid ya da gecmis invalid_at
            # tasiyan not geri getirmeye girmez; govdedeki 'Gecersiz (YYYY-MM-DD):' satirlari parcalara girmez.
            if ($metin -match '(?m)^status:\s*"?(superseded|invalid)') { continue }
            $mia = [regex]::Match($metin, '(?m)^invalid_at:\s*"?(\d{4}-\d{2}-\d{2})')
            if ($mia.Success -and $mia.Groups[1].Value -le (Get-Date).ToString('yyyy-MM-dd')) { continue }
            # 2026-12-13 (Graphiti/Mem0 gecerlilik): 'expires' gecmis ya da 'superseded_by' dolu not
            # diskte kalir, geri getirmeye girmez.
            $mex = [regex]::Match($metin, '(?m)^expires:\s*"?(\d{4}-\d{2}-\d{2})')
            if ($mex.Success -and $mex.Groups[1].Value -le (Get-Date).ToString('yyyy-MM-dd')) { continue }
            if ($metin -match '(?m)^superseded_by:\s*"?[^"\s]') { continue }
            $guncel = ''
            $mu = [regex]::Match($metin, '(?m)^updated:\s*"?(\d{4}-\d{2}-\d{2})')
            if ($mu.Success) { $guncel = $mu.Groups[1].Value }
            $chunkTerms = @()
            if ($f.Length -le 1MB) {
                $body = [IO.File]::ReadAllText($f.FullName) -replace '(?s)\A\uFEFF?---\r?\n.*?\r?\n---\r?\n', ''
                $body = [regex]::Replace($body, $script:BeyinIlgiliBolumRx, '', $script:BeyinRxCIMS)
                $body = [regex]::Replace($body, '(?m)^\s*Gecersiz \(\d{4}-\d{2}-\d{2}\):.*$', '')
                $chunkTerms = @(Split-BeyinHeadingChunks -Text $body | ForEach-Object { [pscustomobject]@{ terim=@(Get-BeyinKelimeler -Text $_) } })
            }
            $items.Add([pscustomobject]@{
                dosya   = $f.Name
                baslik  = $baslik
                guncel  = $guncel
                ozet    = $(if ($govde.Length -gt 240) { $govde.Substring(0, 240) } else { $govde })
                # Baslik terimleri AYRI tutulur: baslikta gecen bir terim,
                # govdede gecenden cok daha guclu bir alaka sinyalidir.
                bterim  = @(Get-BeyinKelimeler -Text ($baslik + ' ' + [IO.Path]::GetFileNameWithoutExtension($f.Name)))
                gterim  = @(Get-BeyinKelimeler -Text $govde)
                parcalar = $chunkTerms
            })
        } catch { }
    }

    try {
        Write-BeyinText -Path $onbellek -Text (@{ v = 1; parmak = $parmak; items = $items.ToArray() } | ConvertTo-Json -Depth 5 -Compress)
    } catch { }
    return @($items.ToArray())
}

function Get-BeyinHandoff {
    param([hashtable]$Paths, [string]$Id)
    if (-not (Test-BeyinHandoffId -Id $Id)) { return $null }
    foreach ($dir in @($Paths.Handoff, (Join-Path $Paths.Handoff 'arsiv'))) {
        $f = Join-Path $dir "$Id.json"
        if (Test-Path -LiteralPath $f) {
            try { return (Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
        }
    }
    return $null
}

function ConvertTo-BeyinKisaAd {
    # Aktarim kaydinin kisa alanlari (proje, oturum, ref): yalniz guvenli karakterler, sinirli uzunluk. Yazan da
    # karsilastiran da bunu kullanir; yoksa 'R&D' kayitta 'RD' olur ve o projeye hic teslim edilmez.
    param([string]$T, [int]$Max = 64)
    $t = ([string]$T -replace '[^\p{L}\p{Nd} ._@*:()-]', '').Trim()
    if ($t.Length -gt $Max) { $t = $t.Substring(0, $Max) }
    return $t
}
function Get-BeyinHandoffAcik {
    # Hedef ajana (ve istenirse projeye) gore acik aktarimlar.
    # -KonumProje: oturumun BULUNDUGU projenin adi (vault icinde de verilir). -Hedef'li bir mesaj
    # yalniz o projede gosterilir; eskiden vault icinde ($Proje bos) bu suzgec hic uygulanmiyor,
    # baska projeye yazilmis mesaj Beyin oturumuna dusuyordu (canli olculdu 2026-10-08).
    # -Isci / -OturumKey (2026-10-12, takim modu, sema v3): isci oturumu (AGENTCHEF_TEAM_TASK)
    # YALNIZ kendi kartina (toWorker) ya da kendi oturumuna (toSession) adresli mesaji alir;
    # genel '-Kime codex' mesaji 4 isciye birden dusmesin. Isci olmayan oturum toWorker'li
    # mesaji ALMAZ, toSession'li mesaji yalniz kendi anahtariysa alir. v2 kayitlar degismez.
    # -TtlGun (1.10.7): >0 ise enjeksiyon yollari icin bayat kayit elenir (devir: en fazla 3 gun).
    # Kayit silinmez; `beyin aktar` listesi TtlGun vermez, hepsini gorur.
    param([hashtable]$Paths, [string]$Kime = '', [string]$Proje = '', [string]$KonumProje = '', [string]$Isci = '', [string]$OturumKey = '', [int]$TtlGun = 0, [string]$KonumYol = '')
    $acik = @(Get-BeyinHandoffListe -Paths $Paths)
    if ($TtlGun -gt 0) { $acik = @($acik | Where-Object { -not (Test-BeyinHandoffBayat -Kayit $_ -TtlGun $TtlGun) }) }
    if ($Kime)  { $acik = @($acik | Where-Object { [string]$_.to -eq $Kime }) }
    # Claude -> Claude mesaji yazan oturuma geri donmesin (kanca yollari OturumKey verir; `beyin aktar` listesi vermez).
    if ($OturumKey) { $acik = @($acik | Where-Object { -not $_.from -or [string]$_.from.session -cne $OturumKey }) }
    $acik = @($acik | Where-Object {
        $tw = $(if ($_.PSObject.Properties['toWorker'])  { [string]$_.toWorker }  else { '' })
        $ts = $(if ($_.PSObject.Properties['toSession']) { [string]$_.toSession } else { '' })
        if ($Isci) { ($tw -and $tw -eq $Isci) -or ($ts -and $OturumKey -and $ts -eq $OturumKey) }
        else { (-not $tw) -and ((-not $ts) -or ($OturumKey -and $ts -eq $OturumKey)) }
    })
    # Listeleme icin KonumYol verilmez. Kancada tam hedef varsa klasor adi tek basina yetmez.
    if ($PSBoundParameters.ContainsKey('KonumYol')) {
        $acik = @($acik | Where-Object {
            if (-not $_.PSObject.Properties['toProjectPath'] -or -not $_.toProjectPath) { return $true }
            $hedef = [string]$_.toProjectPath
            $tam = '^(?:[A-Za-z]:[\\/]|[\\/]{2}[^\\/]+[\\/][^\\/]+)'
            if ($hedef -notmatch $tam -or $KonumYol -notmatch $tam) { return $false }
            try {
                $kok = [IO.Path]::GetFullPath($hedef).TrimEnd('\') + '\'
                $konumTam = [IO.Path]::GetFullPath($KonumYol).TrimEnd('\') + '\'
                $konumTam.StartsWith($kok, [StringComparison]::OrdinalIgnoreCase)
            } catch { $false }
        })
    }
    $Proje = ConvertTo-BeyinKisaAd $Proje; $KonumProje = ConvertTo-BeyinKisaAd $KonumProje
    $konum = $(if ($KonumProje) { $KonumProje } else { $Proje })
    if ($konum) {
        $acik = @($acik | Where-Object {
            $hp = $(if ($_.PSObject.Properties['toProject']) { [string]$_.toProject } else { '' })
            (-not $hp) -or $hp -eq '*' -or [string]::Equals($hp, $konum, [StringComparison]::OrdinalIgnoreCase)
        })
    }
    # TESLIM SUZGECI (2026-10-07): eskiden vault disinda yalniz from.project == bu proje
    # gosteriliyordu; bir ajana ACIKCA yazilmis mesaj, gonderenin klasoru farkliysa HIC
    # ulasmiyordu (olculdu: Claude'un Beyin/agentchef etiketli iki aktarimini codex-chef
    # klasorundeki Codex hic gormedi). Simdi: devir yalniz kendi projesinde; diger turler
    # toProject verilmisse yalniz o projede, verilmemisse ('' ya da '*') her yerde.
    if ($Proje) {
        $acik = @($acik | Where-Object {
            $hp = $(if ($_.PSObject.Properties['toProject']) { [string]$_.toProject } else { '' })
            if ([string]$_.kind -eq 'devir') { [string]$_.from.project -eq $Proje }
            elseif ($hp -and $hp -ne '*') { $hp -eq $Proje }
            else { $true }
        })
    }
    return $acik
}

function Get-BeyinHandoffListe {
    # Acik kayitlar (ts'ye gore eski->yeni); -Hepsi ile arsiv dahil kapalilar da.
    param([hashtable]$Paths, [switch]$Hepsi)
    $liste = New-Object System.Collections.Generic.List[object]
    $dirs = @($Paths.Handoff)
    if ($Hepsi) { $dirs += (Join-Path $Paths.Handoff 'arsiv') }
    foreach ($dir in $dirs) {
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
            try {
                $ham = [System.IO.File]::ReadAllText($f.FullName)
                # Kapali kayit ayristirilmadan gecilir: 637 dosyanin 610'u kapaliydi ve her kanca
                # hepsini ayristiriyordu. Metin icindeki tirnak JSON'da kacisli oldugundan karismaz;
                # ic ice ikinci bir status alani varsa kestirme kullanilmaz, kayit ayristirilir.
                if (-not $Hepsi -and $ham -cmatch '"status"\s*:\s*"tamam"' -and
                    $ham.IndexOf('"status"', [StringComparison]::Ordinal) -eq $ham.LastIndexOf('"status"', [StringComparison]::Ordinal)) { continue }
                $o = ConvertFrom-Json -InputObject $ham
                if (-not $o -or -not $o.id -or -not $o.question) { continue }
                if (-not $Hepsi -and $o.status -eq 'tamam') { continue }
                $liste.Add($o)
            } catch {
                # 1.10.7: bozuk kayit sessizce atlanmaz, engine.log'a yazilir.
                if ($Paths.Vault) { Write-BeyinLog -Vault $Paths.Vault -Message "handoff: bozuk kayit atlandi ($($f.Name)): $($_.Exception.Message)" }
            }
        }
    }
    return @($liste | Sort-Object -Property ts)
}

function Test-BeyinHandoffBayat {
    # Acik aktarim TtlGun'den (devir: min(TtlGun,3)) eskiyse $true. F7: ts okunamazsa BAYAT sayilir (fail-closed).
    param($Kayit, [int]$TtlGun = 7, [datetime]$Simdi = [datetime]::UtcNow)
    if ($TtlGun -le 0) { return $false }
    $gun = $(if ([string]$Kayit.kind -eq 'devir') { [math]::Min($TtlGun, 3) } else { $TtlGun })
    try {
        $z = [datetimeoffset]::Parse([string]$Kayit.ts, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime
        return (($Simdi - $z).TotalDays -gt $gun)
    } catch { return $true }
}

function Get-BeyinKavramSogumaSaat {
    # 1.10.7: ayni kavram notu BASKA bir oturuma bu kadar saat icinde yeniden enjekte edilmez (0 = kapali).
    $s = 6
    try { $v = [string](Get-BeyinAyar 'BEYIN_KAVRAM_SOGUMA_SAAT' '6'); if ($v -match '^\d{1,3}$') { $s = [int]$v } } catch { }
    return $s
}

function Get-BeyinKavramSoguma {
    # Dosya: ScrState\kavram-soguma.tsv, satir: dosya<TAB>unix-saniye<TAB>oturum. Node yolu ayni bicimi yazar.
    param([hashtable]$Paths)
    $m = @{}
    try {
        $f = Join-Path $Paths.ScrState 'kavram-soguma.tsv'
        if (-not [IO.File]::Exists($f)) { return $m }
        foreach ($ln in [IO.File]::ReadAllLines($f)) {
            $x = $ln.Split([char]9)
            if ($x.Count -ge 3 -and $x[0]) { $m[$x[0].ToLowerInvariant()] = @{ Ts = [long]$x[1]; Key = $x[2] } }
        }
    } catch { }
    return $m
}

function Test-BeyinKavramSogumada {
    param([hashtable]$Harita, [string]$Dosya, [string]$SessionKey, [int]$Saat, [long]$Simdi = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
    if ($Saat -le 0 -or -not $Harita) { return $false }
    $k = $Harita[$Dosya.ToLowerInvariant()]
    if (-not $k -or $k.Key -eq $SessionKey) { return $false }
    return (($Simdi - [long]$k.Ts) -lt ($Saat * 3600))
}

function Add-BeyinKavramSoguma {
    # Enjekte edilen kavramlari kaydeder (48 saatten eski satirlar budanir). Kilit: kavram-soguma.lock.
    param([hashtable]$Paths, [string[]]$Dosyalar, [string]$SessionKey, [long]$Simdi = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
    try {
        # Ilk enjeksiyonda .state henuz yoksa kilit acilamaz ve kayit sessizce kaybolurdu (Node mkdir eder).
        [IO.Directory]::CreateDirectory($Paths.ScrState) | Out-Null
        Invoke-BeyinWithLock -LockPath (Join-Path $Paths.ScrState 'kavram-soguma.lock') -TimeoutSeconds 1 -Action {
            $m = Get-BeyinKavramSoguma -Paths $Paths
            foreach ($d in @($Dosyalar)) { if ($d) { $m[$d.ToLowerInvariant()] = @{ Ts = $Simdi; Key = $SessionKey } } }
            [string[]]$anahtar = @($m.Keys | Where-Object { ($Simdi - [long]$m[$_].Ts) -lt 172800 })
            [Array]::Sort($anahtar, [StringComparer]::Ordinal)   # Node ile ayni (ordinal) sira
            $satir = @($anahtar | ForEach-Object { "$_$([char]9)$($m[$_].Ts)$([char]9)$($m[$_].Key)" })
            [IO.File]::WriteAllText((Join-Path $Paths.ScrState 'kavram-soguma.tsv'), (($satir -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false))
        } | Out-Null
    } catch { }
}

function Test-BeyinHandoffGenel {
    # Hedefsiz (genel) aktarim: toProject bos ya da '*', toSession ve toWorker yok.
    # Devir genel DEGILDIR: toProject tasimaz ama yalniz kendi projesinin acilisina gider. Genel sayilinca vault disinda metni
    # hic gosterilmeden 'N hedefsiz aktarim' satirina donup teslim edilmis isaretleniyordu.
    # Soruyu bu oturum sorduysa yaniti da genel degildir (replySession): metni gosterilir.
    param($Kayit, [string]$OturumKey = '')
    if ($OturumKey -and $Kayit.PSObject.Properties['replySession'] -and [string]$Kayit.replySession -ceq $OturumKey) { return $false }
    if ([string]$Kayit.kind -eq 'devir') { return $false }
    $hp = $(if ($Kayit.PSObject.Properties['toProject']) { [string]$Kayit.toProject } else { '' })
    $ts = $(if ($Kayit.PSObject.Properties['toSession']) { [string]$Kayit.toSession } else { '' })
    $tw = $(if ($Kayit.PSObject.Properties['toWorker']) { [string]$Kayit.toWorker } else { '' })
    return [bool](((-not $hp) -or $hp -eq '*') -and -not $ts -and -not $tw)
}

function Add-BeyinGenelSayiSatiri {
    # Vault disi genel aktarimlar icin TEK depo (handoff-teslim isaretleri) + tek satir + makbuz.
    # Yalniz bu cagrida isareti alinan (yeni) id'ler sayilir; hic yoksa '' doner.
    param([hashtable]$Paths, [string]$SessionKey, [object[]]$Kayitlar, [string]$Agent = '', [string]$Reason = '')
    $yeni = New-Object System.Collections.Generic.List[string]
    foreach ($k in @($Kayitlar)) { if (Request-BeyinTeslimHakki -Paths $Paths -SessionKey $SessionKey -Id ([string]$k.id)) { $yeni.Add([string]$k.id) } }
    if ($yeni.Count -eq 0) { return '' }
    Write-BeyinMakbuz -Paths $Paths -Script 'aktar' -Outcome 'SAYI' -Agent $Agent -Key $SessionKey -Reason $Reason -Note "genel ids=$($yeni -join ',')"
    return "[Hafiza: Aktarim | genel | yeni $($yeni.Count) hedefsiz aktarim - tam metin: $(Get-BeyinKomutAdi) aktar]"
}

function Undo-BeyinTeslimHakki {
    # Request-BeyinTeslimHakki'nin geri alinmasi: blok uretilemediyse (maske dustu, cikti bos)
    # isaret silinir; aktarim sonraki yolda yeniden gosterilir (sessiz kayip yok).
    param([hashtable]$Paths, [string]$SessionKey, [string[]]$Id)
    foreach ($i in @($Id)) {
        try {
            if (-not (Test-BeyinHandoffId -Id $i) -or -not $SessionKey) { continue }
            $yol = Join-Path (Get-BeyinTeslimDizini -Paths $Paths -SessionKey $SessionKey) $i
            if ([IO.File]::Exists($yol)) { [IO.File]::Delete($yol) }
        } catch { }
    }
}

function Get-BeyinHandoffState {
    param($Kayit)
    if ($Kayit.PSObject.Properties['a2aStatus'] -and $Kayit.a2aStatus) { return [string]$Kayit.a2aStatus }
    if ($Kayit.status -eq 'tamam') { return 'completed' }
    return 'submitted'
}

function Get-BeyinIsoNow {
    # Vault semasi tam ISO-8601 + Z bekliyor: "2026-08-27T10:31:05.123Z"
    return (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
}

function Get-BeyinKelimeler {
    # Metni eslesmeye uygun terimlere ayirir.
    #
    # ToLowerInvariant KULLANILIR ve bu BILINCLI: tr-TR'de 'I'.ToLower() = 'ı'
    # olur; sorgu ile indeks AYNI donusumden gecmedikce eslesme sessizce
    # bozulur. Dilbilimsel dogruluk degil, IKI TARAFTA AYNI davranis onemli.
    param([string]$Text, [int]$MinUzunluk = 4)
    if ([string]::IsNullOrWhiteSpace($Text)) { return @() }
    # Buyuk noktali I kucultulmuyor (.NET) ya da ikiye bolunuyor (JS): once elle cevrilir, iki yol ayni terimi uretir.
    $temiz = [regex]::Replace($Text.Replace([string][char]0x130, 'i').ToLowerInvariant(), '[^\p{L}\p{Nd}]+', ' ')
    $set = @{}
    foreach ($w in ($temiz -split '\s+')) {
        if ($w.Length -lt $MinUzunluk) { continue }
        if ($script:BeyinDurdurmaKelimeleri -contains $w) { continue }
        $w = Get-BeyinKokle -W $w
        if ($w.Length -lt $MinUzunluk) { continue }
        $set[$w] = $true
    }
    return @($set.psbase.Keys)
}

function Get-BeyinKokle {
    param([string]$W)
    if (-not $W -or $W.Length -lt 6) { return $W }
    foreach ($ek in $script:BeyinTurkceEkler) {
        if (-not $W.EndsWith($ek) -or ($W.Length - $ek.Length) -lt 4) { continue }
        # 'in/im' ailesi (2 harf) yalniz 7+ harfli kelimede: 'plugin', 'domain' gibi
        # Ingilizce terimler 'plug'/'doma' olmasin; 'motorun' (7) yine 'motor'.
        if ($ek.Length -eq 2 -and $ek -match '^[iıuü][nm]$' -and $W.Length -lt 7) { continue }
        # 's'/'y' ile baslayan ekler (si, su, yi, yla...) yalniz UNLUDEN sonra gelir:
        # 'indeksi' -> 'indeks' (i), 'arabasi' -> 'araba' (si). Olculdu: aksi halde
        # 'indeksi' -> 'indek' oluyor ve 'indeks' ile eslesmiyordu.
        $onceki = $W[$W.Length - $ek.Length - 1]
        if (($ek[0] -eq 's' -or $ek[0] -eq 'y') -and ('aeiouAEIOUıöü' -notcontains $onceki) -and ([string]'aeıioöuü').IndexOf($onceki) -lt 0) { continue }
        return $W.Substring(0, $W.Length - $ek.Length)
    }
    return $W
}

function Get-BeyinKullanimSonme {
    param([hashtable]$Paths)
    $bos = @{}
    try {
        $ayar = 'acik'
        try { $ayar = [string](Get-BeyinAyar 'BEYIN_SONME' (Get-BeyinAyarVars 'BEYIN_SONME')) } catch { }
        if ($ayar -eq 'kapali') { return $bos }
        $f = Join-Path $Paths.ScrState 'kullanim-sonme.dat'
        # GERI BILDIRIM (2026-12-13): beyin geribildirim yanlis/eskimis carpani ayni haritaya
        # girer (kucuk olan kazanir). Satir yalniz not hala ayni mtime'daysa etkindir.
        $gf = Join-Path $Paths.ScrState 'not-geribildirim.dat'
        $fVar = Test-Path -LiteralPath $f; $gVar = Test-Path -LiteralPath $gf
        if (-not $fVar -and -not $gVar) { return $bos }
        $d = '' + $(if ($fVar) { (Get-Item -LiteralPath $f).LastWriteTimeUtc.Ticks }) + '|' + $(if ($gVar) { (Get-Item -LiteralPath $gf).LastWriteTimeUtc.Ticks })
        if ($script:BeyinSonmeOnbellek -and $script:BeyinSonmeDamga -eq $d) { return $script:BeyinSonmeOnbellek }
        $h = @{}
        if ($gVar) {
            foreach ($s in [IO.File]::ReadAllLines($gf)) {
                $par = $s.Split([char]9)
                if ($par.Count -lt 3 -or $s.StartsWith('#')) { continue }
                $c = 0.0
                if (-not [double]::TryParse($par[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$c) -or $c -le 0 -or $c -ge 1) { continue }
                $nf = Join-Path (Join-Path $Paths.Compiled 'concepts') $par[0]
                if (-not (Test-Path -LiteralPath $nf)) { continue }
                if ((Get-Item -LiteralPath $nf).LastWriteTimeUtc.Ticks.ToString() -ne $par[2].Trim()) { continue }
                $h[$par[0].Trim([char]0xFEFF).ToLowerInvariant()] = $c
            }
        }
        foreach ($s in $(if ($fVar) { [IO.File]::ReadAllLines($f) } else { @() })) {
            $par = $s.Split([char]9)
            if ($par.Count -lt 2) { continue }
            $c = 0.0
            if ([double]::TryParse($par[1], [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$c) -and $c -gt 0 -and $c -lt 1) {
                $k = $par[0].Trim([char]0xFEFF).ToLowerInvariant()
                if (-not $h.ContainsKey($k) -or $c -lt $h[$k]) { $h[$k] = $c }
            }
        }
        $script:BeyinSonmeOnbellek = $h; $script:BeyinSonmeDamga = $d
        return $h
    } catch { return $bos }
}

function Get-BeyinOnayKomutlari([string]$Metin) {
    $L = New-Object System.Collections.Generic.List[object]
    if (-not $Metin) { return ,$L }
    $q1 = '["''\u201C\u2018]?'; $q2 = '["''\u201D\u2019]?'
    $kart = $script:BeyinOnayKartRx
    # KULTUR (2026-11-30, olculdu): IgnoreCase tr-TR kulturunde 'I' -> 'ı' katlar ve [A-Za-z] ile eslesmez;
    # kimliginde buyuk I gecen her onay (TASK-SW-CI-STORE, ...-SERVICES) SESSIZCE dusuyordu (22 satirdan 6'si kaydedildi).
    $sec = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase, Multiline, CultureInvariant'
    $rxOnay = "^[ \t]*$q1[ \t]*onayla[ \t]+($kart(?:[ \t]*,?[ \t]*$kart)*)[ \t]*[.!]?[ \t]*$q2[ \t]*[.!]?[ \t]*\r?$"
    foreach ($m in [regex]::Matches($Metin, $rxOnay, $sec)) {
        foreach ($t in [regex]::Matches($m.Groups[1].Value, $kart, $sec)) { $L.Add(@{ Tur = 'onayla'; Id = $t.Value.ToUpperInvariant() }) }
    }
    $rxTakim = "^[ \t]*$q1[ \t]*(?:takim[ \t]+)?(baslat|birlestir)[ \t]+([A-Za-z0-9](?:[A-Za-z0-9._-]{1,62}[A-Za-z0-9])?)[ \t]*[.!]?[ \t]*$q2[ \t]*[.!]?[ \t]*\r?$"
    foreach ($m in [regex]::Matches($Metin, $rxTakim, $sec)) { $L.Add(@{ Tur = $m.Groups[1].Value.ToLowerInvariant(); Id = $m.Groups[2].Value }) }
    return ,$L
}

function Get-BeyinOnayYolu {
    param([hashtable]$Paths, [string]$Id, [string]$Tur = '')
    $dir = Join-Path $Paths.ScrState 'approvals'
    if ($Tur) { return (Join-Path $dir "$Id.$Tur.json") }
    return (Join-Path $dir "$Id.json")
}

function Get-BeyinPaths {
    param([string]$Vault)
    return @{
        Vault    = $Vault
        Memory   = Join-Path $Vault '80-memory'      # kuratorlu, motor icin salt-okunur
        Daylogs  = Join-Path $Vault '85-daylogs'     # makine yazar
        Compiled = Join-Path $Vault '86-compiled'    # makine yazar
        State    = Join-Path $Vault 'motor\hooks\.state'
        Sessions = Join-Path $Vault 'motor\hooks\.state\sessions'
        Reflect  = Join-Path $Vault 'motor\hooks\.state\reflect'
        ScrState = Join-Path $Vault 'motor\scripts\.state'
        Scripts  = Join-Path $Vault 'motor\scripts'
        Marks    = Join-Path $Vault 'motor\scripts\.state\watermarks'
        Queue    = Join-Path $Vault 'motor\scripts\.state\queue'
        Slots    = Join-Path $Vault 'motor\scripts\.state\slots'
        Claims   = Join-Path $Vault 'motor\scripts\.state\claims'
        Makbuz   = Join-Path $Vault 'motor\scripts\.state\makbuz'   # kosu makbuzlari (JSONL)
        Handoff  = Join-Path $Vault 'motor\scripts\.state\handoff'  # ajanlar arasi aktarimlar (beyin aktar)
        Board    = Join-Path $Vault 'motor\scripts\.state\board.json' # ortak gorev panosu (beyin pano / AgentChef coordination-board)
        TeamRuns = Join-Path $Vault 'motor\scripts\.state\team-runs'   # takim kosulari (AgentChef team-run.mjs yazar; beyin takim yalniz okur)
        TakimOturum = Join-Path $Vault 'motor\scripts\.state\takim-oturum' # isci oturumu -> kart eslemesi (isci session-start yazar; maliyet okur)
        Archive  = Join-Path $Vault '90-archive'
    }
}

function Get-BeyinProjectAliases {
    # 80-memory/proje-adlari.md icindeki 'klasor = Kanonik Ad' haritasi.
    #
    # KURATORLU dosya: motor buraya YAZMAZ, yalniz okur. Kullanici bir klasorun
    # hangi projeye ait oldugunu biliyorsa burada soyler; motor tahmin etmez.
    # Dosya yoksa bos harita doner ve her sey eskisi gibi calisir.
    param([hashtable]$Paths)
    if ($null -ne $script:BeyinAliasCache) { return $script:BeyinAliasCache }
    $map = @{}
    try {
        $f = Join-Path $Paths.Memory 'proje-adlari.md'
        if (Test-Path -LiteralPath $f) {
            # KOD BLOKLARI ATLANIR. Dosya bir BELGEDIR ve icinde 'nasil yazilir'
            # ornekleri var. Ilk surumde ayristirici o ornekleri GERCEK
            # yapilandirma sandi: belgedeki 'ornek-source = ornek' satiri
            # canli bir takma ad haline geldi ve test bunu yakaladi.
            # Belgenin kendisi yapilandirmayi degistirememeli.
            $kodBloku = $false
            foreach ($ln in @(Get-Content -LiteralPath $f -Encoding UTF8 -ErrorAction SilentlyContinue)) {
                $t = $ln.Trim()
                if ($t.StartsWith('```')) { $kodBloku = -not $kodBloku; continue }
                if ($kodBloku) { continue }
                if (-not $t -or $t.StartsWith('#') -or $t.StartsWith('>') -or $t.StartsWith('|')) { continue }
                $m = [regex]::Match($t, '^\s*(?<k>[^=]+?)\s*=\s*(?<v>.+?)\s*$')
                if (-not $m.Success) { continue }
                $k = $m.Groups['k'].Value.Trim().ToLowerInvariant()
                $v = $m.Groups['v'].Value.Trim()
                if ($k -and $v) { $map[$k] = $v }
            }
        }
    } catch { }
    $script:BeyinAliasCache = $map
    return $map
}

function Get-BeyinProjectLeaf {
    # Proje yolundan gunluk log basliginda kullanilacak kisa adi turetir.
    # TEK KAYNAK: hem tarayici (Get-BeyinProjectFromTranscript) hem flush.ps1
    # bunu cagirir; onceden flush ham Split-Path kullaniyordu.
    #
    # -Paths ISTEGE BAGLI: verilirse kullanici takma adlari (80-memory/
    # proje-adlari.md) uygulanir. Verilmezse yalniz jenerik elemesi ve uzun ad
    # kisaltmasi calisir - yani eski cagirilar bozulmadan calismaya devam eder.
    param([string]$Path, [hashtable]$Paths)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    # SURUCU KOKU - Split-Path'e HIC verme.
    #   'C:\' -> Split-Path -Leaf onu oldugu gibi dondurur (baslikta cirkin)
    #   'C:'   -> Split-Path onu GECERLI DIZINE gore cozer ve alakasiz bir
    #            klasor adi dondurur (olculdu: '.claude'). Gunluk loga yanlis
    #            proje etiketi yazdiran sessiz hata budur.
    if ($Path -cmatch '^[A-Za-z]:[\\/]?$') {
        # Surucu koku bir proje DEGILDIR. Eskiden 'kok-C' diye bir etiket
        # uretiliyordu ve son-durum tablosunda sahte bir proje satiri aciyordu
        # (olculdu: 33 blok). Artik 'genel' kovasina dusuyor.
        return 'genel'
    }
    # KULLANICI EV DIZINI de proje degildir (2026-09-16): aksi halde Windows hesap
    # adi proje etiketi olarak gunluk loga ve son-durum tablosuna yaziliyordu.
    try {
        $norm0 = ($Path -replace '/', '\').TrimEnd('\')
        foreach ($ev in @($env:USERPROFILE, $HOME)) {
            if ($ev -and [string]::Equals($norm0, (([string]$ev) -replace '/', '\').TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)) { return 'genel' }
        }
    } catch { }
    # WORKTREE NORMALIZASYONU (2026-09-10): Claude Code worktree oturumlarinda
    # cwd '<proje>\.claude\worktrees\<task-id>' oluyor ve yaprak 'task-MTN98...'
    # cikiyordu. Gunluk logda boyle bir proje etiketi yok; enjeksiyon o projenin
    # gecmisini bulamiyor, flush blogu sahte bir proje adiyla yaziyordu.
    # Yaprak, worktree kokunun UZERINDEKI gercek proje adina cozulur.
    $norm = $Path -replace '/', '\'
    $m = [regex]::Match($norm, '^(?<kok>.*?)\\\.claude[\\-]worktrees\\', $script:BeyinRxCI)
    if (-not $m.Success) { $m = [regex]::Match($norm, '^(?<kok>.*?)\\worktrees\\', $script:BeyinRxCI) }
    if ($m.Success -and $m.Groups['kok'].Value) {
        $kokLeaf = Split-Path -Leaf $m.Groups['kok'].Value
        if ($kokLeaf) { return (Resolve-BeyinProjectName -Leaf $kokLeaf -Paths $Paths) }
    }
    $leaf = Split-Path -Leaf $Path
    if (-not $leaf) { $leaf = ($Path -replace '[:\\/]', '') }
    # KIMLIK KATMANI: ham yaprak dogrudan etiket olmuyor.
    return (Resolve-BeyinProjectName -Leaf $leaf -Paths $Paths)
}

function Get-BeyinRetrievalFusion {
    if ((Get-BeyinAyar 'BEYIN_GETIRME_RRF' '0') -eq '1') { return 'rrf60' }
    return 'hibrit'
}

function Get-BeyinSessionKey {
    param([string]$SessionId)
    if ([string]::IsNullOrWhiteSpace($SessionId)) { return 'default' }
    # dosya adi guvenligi: yalniz alfanumerik, tire, alt tire
    $k = ($SessionId -creplace '[^A-Za-z0-9_-]', '')
    if ([string]::IsNullOrWhiteSpace($k)) { return 'default' }
    if ($k.Length -gt 64) { $k = $k.Substring(0, 64) }
    return $k
}

function Get-BeyinSessionState {
    param([hashtable]$Paths, [string]$SessionId)
    $key = Get-BeyinSessionKey -SessionId $SessionId
    $f = Join-Path $Paths.Sessions "$key.json"
    if (Test-Path -LiteralPath $f) {
        try {
            $o = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
            # 'kavram': bu oturumda ZATEN hatirlatilmis kavram notlarinin
            # dosya adlari. Icerik-tabanli geri getirme ayni notu tekrar
            # basmasin diye tutulur - her mesajda tekrarlanan ayni blok kisa
            # surede gorulmez hale gelir ve baglam butcesini bosa harcar.
            # (Eski durum dosyalarinda bu alan yok; bos dizi ile aciliyor.)
            $kavram = @()
            if ($o.PSObject.Properties['kavram'] -and $o.kavram) { $kavram = @($o.kavram) }
            # 'agent' (Faz 2G): oturumu hangi ajan acti - canli gorunum bunu okur.
            $agent = ''
            if ($o.PSObject.Properties['agent'] -and $o.agent) { $agent = [string]$o.agent }
            # 'pcSayi' / 'pcGun' (2026-09-17): bu oturumun BUGUN pre-compact
            # yoluyla harcadigi model cagrisi sayisi. Gunluk butceyi tek bir
            # uzun oturumun yiyip digerlerini ac birakmasini onleyen pay
            # sayaci. Tarih degisince sifirlanir.
            $pcSayi = 0
            if ($o.PSObject.Properties['pcSayi']) { $pcSayi = [int]$o.pcSayi }
            $pcGun = ''
            if ($o.PSObject.Properties['pcGun'] -and $o.pcGun) { $pcGun = [string]$o.pcGun }
            # 'herdrPane' (2026-10-04, plan #8): oturumu acan Herdr pane kimligi
            # (HERDR_PANE_ID). Kaynak bekcisi bosta oturumu 'herdr pane close'
            # satiriyla gosterebilsin diye. Herdr yoksa bos.
            $herdrPane = ''
            if ($o.PSObject.Properties['herdrPane'] -and $o.herdrPane) { $herdrPane = [string]$o.herdrPane }
            # 'seenHandoff' (plan #11): bu oturumda zaten gosterilmis aktarim
            # kimlikleri - ayni oturumda ikinci acilis (resume/compact) tekrar
            # basmasin.
            $seenHandoff = @()
            if ($o.PSObject.Properties['seenHandoff'] -and $o.seenHandoff) { $seenHandoff = @($o.seenHandoff) }
            # 'handoffDamga' (2026-10-06): prompt-counter aktarim klasoru damgasi (dosya
            # sayisi + en yeni yazim); degismediyse JSON okunmaz. 'pid': oturumun ajan
            # sureci (kill guard korunan PID kumesi). Set- tarafiyla BIRLIKTE eklendi.
            $handoffDamga = ''
            if ($o.PSObject.Properties['handoffDamga'] -and $o.handoffDamga) { $handoffDamga = [string]$o.handoffDamga }
            $oturumPid = 0
            if ($o.PSObject.Properties['pid'] -and $o.pid) { $oturumPid = [int]$o.pid }
            # 'takimRun' / 'takimKart' (2026-10-12, takim modu): bu oturum bir takim iscisiyse
            # (AGENTCHEF_TEAM_RUN/TASK ortami) kosu ve kart kimligi. Aktarim suzgeci, bekci ve
            # session-end bunlari okur. Set- tarafiyla BIRLIKTE eklendi.
            $takimRun = ''
            if ($o.PSObject.Properties['takimRun'] -and $o.takimRun) { $takimRun = [string]$o.takimRun }
            $takimKart = ''
            if ($o.PSObject.Properties['takimKart'] -and $o.takimKart) { $takimKart = [string]$o.takimKart }
            # 'proje' (1.10.7): acilista bir kez hesaplanan kanonik proje adi (Get-BeyinProjectLeaf);
            # istem yollari (Node/PS) ve kill-guard aktarim suzgecinde AYNI adi kullanir.
            $proje = ''
            if ($o.PSObject.Properties['proje'] -and $o.proje) { $proje = [string]$o.proje }
            $projeKimlik = ''
            if ($o.PSObject.Properties['projeKimlik'] -and $o.projeKimlik) { $projeKimlik = [string]$o.projeKimlik }
            $sonuc = @{
                proje       = $proje
                start       = [int64]$o.start
                prompts     = [int]$o.prompts
                cwd         = [string]$o.cwd
                kavram      = $kavram
                agent       = $agent
                pcSayi      = $pcSayi
                pcGun       = $pcGun
                herdrPane   = $herdrPane
                seenHandoff = $seenHandoff
                handoffDamga = $handoffDamga
                pid         = $oturumPid
                takimRun    = $takimRun
                takimKart   = $takimKart
                key         = $key
            }
            # B2: yalniz doluysa eklenir (bos durumlarda eski JSON/parite birebir ayni kalir).
            if ($projeKimlik) { $sonuc['projeKimlik'] = $projeKimlik }
            return $sonuc
        } catch { }
    }
    return @{ proje = ''; start = 0; prompts = 0; cwd = ''; kavram = @(); agent = ''; pcSayi = 0; pcGun = ''; herdrPane = ''; seenHandoff = @(); handoffDamga = ''; pid = 0; takimRun = ''; takimKart = ''; key = $key }
}

function Get-BeyinTeslimDizini {
    param([hashtable]$Paths, [string]$SessionKey)
    return (Join-Path (Join-Path $Paths.ScrState 'handoff-teslim') $SessionKey)
}

function Get-BeyinTeslimEdilen {
    # Bu oturumda gosterilmis aktarim kimlikleri (isaret dosyalari).
    param([hashtable]$Paths, [string]$SessionKey)
    try {
        $d = Get-BeyinTeslimDizini -Paths $Paths -SessionKey $SessionKey
        if (-not (Test-Path -LiteralPath $d)) { return @() }
        return @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike '*.damga' } | ForEach-Object { $_.Name })
    } catch { return @() }
}

function Get-BeyinVault {
    # hooks/ veya scripts/ altindan cagrildiginda vault kokunu bulur
    param([string]$ScriptPath)
    $dir = Split-Path -Parent $ScriptPath          # .../motor/hooks
    $motor = Split-Path -Parent $dir               # .../motor
    return (Split-Path -Parent $motor)             # vault koku
}

function Get-BeyinVectorIndex {
    # .dat + .bin -> @{ Meta; All=float[] (n*dim, birim); N; Dim }. Yoksa/bozuksa $null. Surec ici onbellek.
    param([hashtable]$Paths)
    if ($script:BeyinVecCache) { return $script:BeyinVecCache }
    try {
        $dat = Join-Path $Paths.ScrState 'kavram-vektor.dat'
        $bin = Join-Path $Paths.ScrState 'kavram-vektor.bin'
        if (-not (Test-Path -LiteralPath $dat) -or -not (Test-Path -LiteralPath $bin)) { return $null }
        $meta = Get-Content -LiteralPath $dat -Raw -Encoding UTF8 | ConvertFrom-Json
        $n = @($meta.items).Count; $dim = [int]$meta.dim
        if ($n -le 0 -or $dim -le 0) { return $null }
        $bytes = [System.IO.File]::ReadAllBytes($bin)
        if ($bytes.Length -ne ($n * $dim * 4)) { return $null }
        $all = New-Object float[] ($n * $dim)
        [System.Buffer]::BlockCopy($bytes, 0, $all, 0, $bytes.Length)
        $script:BeyinVecCache = @{ Meta = $meta; All = $all; N = $n; Dim = $dim }
        return $script:BeyinVecCache
    } catch { return $null }
}

function Invoke-BeyinOllamaEmbed {
    # Metinleri gomer. Donus: @{ Ok; Vectors = @(float[] ...) } - hata/zaman asiminda Ok=$false.
    param([string[]]$Texts, [int]$TimeoutMs = 800)
    $sonuc = @{ Ok = $false; Vectors = @() }
    try {
        $body = ConvertTo-Json -InputObject @{ model = $script:BeyinEmbedModel; input = @($Texts); keep_alive = '30m' } -Compress -Depth 3
        $o = Invoke-BeyinOllamaJson -Yol '/api/embed' -Method 'POST' -Body $body -TimeoutMs $TimeoutMs
        if (-not $o -or -not $o.embeddings) { return $sonuc }
        $vs = New-Object System.Collections.Generic.List[object]
        foreach ($e in $o.embeddings) { $vs.Add([float[]]$e) }
        if ($vs.Count -ne $Texts.Count) { return $sonuc }
        $sonuc.Ok = $true; $sonuc.Vectors = @($vs.ToArray())
    } catch { }
    return $sonuc
}

function Invoke-BeyinOllamaJson {
    # Ollama HTTP: GET/POST, JSON doner; hata/zaman asiminda $null. Invoke-RestMethod
    # yerine HttpWebRequest: milisaniye zaman asimi kanca yolunda sart.
    param([string]$Yol, [string]$Method = 'GET', [string]$Body = '', [int]$TimeoutMs = 800)
    try {
        $req = [System.Net.HttpWebRequest]::Create($script:BeyinOllamaUrl + $Yol)
        $req.Method = $Method; $req.Timeout = $TimeoutMs; $req.ReadWriteTimeout = [math]::Max($TimeoutMs, 2000)
        $req.Proxy = $null
        if ($Method -eq 'POST') {
            $req.ContentType = 'application/json'
            $b = [System.Text.Encoding]::UTF8.GetBytes($Body)
            $req.ContentLength = $b.Length
            $rs = $req.GetRequestStream(); $rs.Write($b, 0, $b.Length); $rs.Close()
        }
        $resp = $req.GetResponse()
        $sr = New-Object System.IO.StreamReader($resp.GetResponseStream(), [System.Text.Encoding]::UTF8)
        $txt = $sr.ReadToEnd(); $sr.Close(); $resp.Close()
        return ($txt | ConvertFrom-Json)
    } catch { return $null }
}

function Invoke-BeyinWithLock {
    param(
        [string]$LockPath,
        [scriptblock]$Action,
        [int]$TimeoutSeconds = 30,
        # Kullanicinin proje klasorundeki kilit: tutamac kapaninca isletim sistemi siler, bekleyen yeniden olusturur.
        [switch]$KapanincaSil
    )
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $secenek = $(if ($KapanincaSil) { [System.IO.FileOptions]::DeleteOnClose } else { [System.IO.FileOptions]::None })
    $fs = $null
    while ($null -eq $fs) {
        try {
            $fs = New-Object System.IO.FileStream($LockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None, 4096, $secenek)
        } catch {
            if ((Get-Date) -ge $deadline) { throw "kilit alinamadi: $LockPath" }
            Start-Sleep -Milliseconds 200
        }
    }
    try { & $Action } finally { $fs.Close(); $fs.Dispose() }
}



function Merge-BeyinRanks {
    param([object[]]$Vector, [object[]]$Keyword, [ValidateRange(1,10000)][int]$K = 60)
    $scores = @{}; $items = @{}
    foreach ($ranking in @(@{ Rows=$Vector }, @{ Rows=$Keyword })) {
        $seen = @{}; $rank = 0
        foreach ($row in @($ranking.Rows)) {
            if (-not $row -or -not $row.Item.dosya) { continue }
            $key = [string]$row.Item.dosya
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true; $rank++
            $scores[$key] = [double]$scores[$key] + 1.0 / ($K + $rank)
            if (-not $items.ContainsKey($key)) { $items[$key] = $row }
        }
    }
    $rows = foreach ($key in $scores.Keys) {
        [pscustomobject]@{ Item=$items[$key].Item; Skor=$scores[$key]; Tutan=@($items[$key].Tutan); Cos=$items[$key].Cos }
    }
    return @($rows | Sort-Object -Property @{Expression={$_.Skor};Descending=$true}, @{Expression={$_.Item.dosya}})
}

function Protect-BeyinBlok {
    param([string]$Text, [string]$Vault = '', [string]$Ad = 'blok')
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    $pr = Protect-BeyinSecrets -Text $Text -Vault $Vault
    if ([int]$pr.Failed -gt 0) {
        $script:BeyinMaskeDusen++
        if ($Vault) { try { Write-BeyinLog -Vault $Vault -Message "maske: '$Ad' blogu dusuruldu (uygulanamayan desen: $($pr.FailedPatterns))" } catch { } }
        return $null
    }
    $script:BeyinMaskeSayac += [int]$pr.Redactions
    return [string]$pr.Text
}

function Protect-BeyinSecrets {
    # -Vault istege bagli: verilirse maskeleme HATALARI engine.log'a yazilir.
    # Geriye uyumlu - eski cagirilar (yalniz -Text) calismaya devam eder, ama
    # o cagirilarda hata sessiz kalir, bu yuzden yeni cagirilar Vault gecmeli.
    param([string]$Text, [string]$Vault = '')

    if ([string]::IsNullOrEmpty($Text)) {
        return @{ Text = ''; Redactions = 0; Failed = 0; FailedPatterns = '' }
    }

    # TUM desenler kultur-bagimsiz calisir (tr-TR 'I' tuzagi icin bkz. yukarisi).
    # Sira onemli: dar/spesifik desenler once, genis atama desenleri sonra.
    $patternFile = Join-Path $PSScriptRoot 'gizli-desenler.json'
    try {
        if (-not (Test-Path -LiteralPath $patternFile -PathType Leaf)) { throw 'shared redaction pattern file missing' }
        $patterns = @((Get-Content -LiteralPath $patternFile -Raw -Encoding UTF8 | ConvertFrom-Json) | ForEach-Object {
            $row = @{ N = [string]$_.name; P = [string]$_.pattern }
            if ($_.replacement) { $row.R = [string]$_.replacement }
            $row
        })
        if (-not $patterns.Count) { throw 'shared redaction pattern file is empty' }
    } catch {
        if ($Vault) { try { Write-BeyinLog -Vault $Vault -Message 'Protect-BeyinSecrets: shared pattern file missing or invalid; text blocked' } catch { } }
        return @{ Text = ''; Redactions = 0; Failed = 1; FailedPatterns = 'pattern-file-missing-or-invalid' }
    }

    $out = $Text
    $failed = New-Object System.Collections.Generic.List[string]

    foreach ($pat in $patterns) {
        $repl = if ($pat.ContainsKey('R')) { $pat.R } else { "[REDAKTE:$($pat.N)]" }
        $opt  = if ($pat.ContainsKey('M') -and $pat.M) { $script:BeyinRxCIM } else { $script:BeyinRxCI }
        try {
            # ZAMAN ASIMI: asilma -> RegexMatchTimeoutException -> asagidaki
            # fail-closed catch. Zaman asimi olmadan katastrofik geri izleme
            # bu satirda ASILIR ve catch hic atesLENMEZ (bkz. $script:BeyinRxZamanAsimi).
            $out = [regex]::Replace($out, $pat.P, $repl, $opt, $script:BeyinRxZamanAsimi)
        } catch {
            # BU, MOTORUN EN TEHLIKELI SESSIZ YOLUYDU.
            #
            # Eskiden bu catch bostu. Bir desen icin [regex]::Replace firlatirsa
            # (zaman asimi, geri izleme patlamasi, bicimsiz girdi) O SIR SINIFI
            # MASKELENMEDEN gecerdi - ve bu fonksiyonun ciktisi dogrudan
            # 85-daylogs'a yazilip git'e commit ediliyor.
            #
            # Yani tek bir sessiz regex hatasi, vault'un en sert kuralini
            # ("sir benzeri hicbir degeri hicbir nota yazma") sessizce
            # kaldiriyordu. Tek kanit, gunluk logda duran sirrin kendisi olurdu.
            #
            # Fonksiyon artik HANGI desenin dustugunu sayiyor ve donuyor;
            # cagiran fail-closed karar verebilir.
            $failed.Add([string]$pat.N)
            if ($Vault) {
                try {
                    $m = 'bilinmiyor'
                    if ($_ -and $_.Exception) { $m = $_.Exception.Message }
                    Write-BeyinLog -Vault $Vault -Message ("Protect-BeyinSecrets: '$($pat.N)' deseni UYGULANAMADI -> " +
                        "bu sir sinifi MASKELENMEDI | $m")
                } catch { }
            }
        }
    }

    $count = ([regex]::Matches($out, '\[REDAKTE:[a-z\-]+\]', $script:BeyinRxCI, $script:BeyinRxZamanAsimi)).Count
    return @{
        Text          = $out
        Redactions    = $count
        Failed        = $failed.Count
        FailedPatterns = ($failed -join ', ')
    }
}

function Read-BeyinHookPayload {
    # Claude Code hook payload'ini stdin'den UTF-8 olarak okur.
    #
    # ENCODING SORUNU: [Console]::In.ReadToEnd() girdiyi [Console]::InputEncoding
    # ile cozer. Konsol mirasi olmayan bir spawn'da bu deger IBM437 olabiliyor ve
    # UTF-8 payload sessizce bozuluyor -- JSON yapisi ASCII oldugu icin
    # ConvertFrom-Json BASARILI olur, yalniz cwd/transcript_path gibi degerlerdeki
    # Turkce karakterler bozulur (vault algilanmaz, transkript bulunamaz).
    #
    # NEDEN OpenStandardInput DEGIL: PS 5.1'de -File ile calisan bir betikte
    # [Console]::OpenStandardInput() 0 BAYT dondurur (PowerShell handle'i kendisi
    # sarmalar). Olculdu. O yuzden [Console]::In kullanip encoding'i kurtariyoruz.
    #
    # KURTARMA: tek baytlik kod sayfalari (IBM437, 1254 ...) her bayti bir
    # karaktere birebir esler, yani mis-decode ROUND-TRIP edilebilir: yanlis
    # encoding ile bayta cevir, UTF-8 olarak yeniden coz.
    # 'source' (SessionStart: startup|resume|clear|compact) ve 'reason'
    # (SessionEnd) 2026-09-10'da eklendi: resume/compact yeniden atesledinde
    # prompt sayacinin sifirlanmasi uzun Codex thread'lerini dusuruyordu.
    $obj = @{ session_id = ''; transcript_path = ''; cwd = ''; hook_event_name = ''; trigger = ''; source = ''; reason = '' }

    # DIKKAT: [Console]::InputEncoding'e ATAMA YAPMA. Atama mevcut Console.In
    # TextReader'ini gecersiz kilip yeniden kuruyor; stdin bir PIPE oldugunda
    # tamponlanmis veri dusuyor ve payload BOS geliyor (olculdu). Encoding'i
    # degistirmek yerine okuduktan sonra round-trip ile kurtariyoruz.
    try {
        $raw = [Console]::In.ReadToEnd()
        if ([string]::IsNullOrWhiteSpace($raw)) { return $obj }

        $enc = $null
        try { $enc = [Console]::InputEncoding } catch { }
        # IsSingleByte (2026-10-05): round-trip kurtarma yalniz tek baytli kod sayfalarinda
        # kayipsizdir; UTF-16 (1200) ya da 932/949 gibi cok baytli girdide payload bozulurdu.
        if ($enc -and $enc.CodePage -ne 65001 -and $enc.IsSingleByte) {
            try {
                $bytes = $enc.GetBytes($raw)
                $raw = [System.Text.Encoding]::UTF8.GetString($bytes)
            } catch { }
        }

        $p = $raw | ConvertFrom-Json
        # 'source' ve 'reason' (2026-09-10, bagimsiz denetim): bu iki alan
        # LISTEDE YOKTU, yani hicbir zaman kopyalanmiyordu. Sonuc olu koddu:
        #
        #   session-start.ps1:34  $devam = ($hook.source -eq 'resume' -or ...)
        #
        # $hook.source her zaman bos oldugu icin $devam HER ZAMAN $false idi ve
        # prompt sayaci resume/compact sonrasinda da sifirlaniyordu. Sonucu:
        # devam eden bir oturum "2 prompt'tan kisa" gorunup ozetlenmeden
        # kapaniyordu. Koruma yazilmisti ama hic calismiyordu.
        #
        # 'reason' ayni sinif: SessionEnd'in neden atesledigini (exit / clear /
        # logout) tasir; tani icin gerekli.
        # 'prompt' / 'user_prompt': UserPromptSubmit'te kullanicinin yazdigi
        # metin. Icerik-tabanli geri getirme bunu SORGU olarak kullanir.
        # Bu alan yalniz bellekte skorlama icin okunur; hicbir yere YAZILMAZ
        # (gunluk log, motor logu ve isaret dosyalari dahil).
        foreach ($k in @('session_id','transcript_path','cwd','hook_event_name','trigger','source','reason','prompt','user_prompt')) {
            $v = $p.PSObject.Properties[$k]
            if ($v -and $null -ne $v.Value) { $obj[$k] = [string]$v.Value }
        }
        # VERBATIM ONEK (2026-09-16, denetim): Codex resume edilmis thread'lerde
        # transcript_path '\\?\C:\...' bicimiyle geliyor. Olculdu: 6 rollout icin biri
        # onekli biri duz iki ayri isaret/kuyruk kimligi olustu, ayni bayt araligi iki
        # kez ozetlendi. Onek burada soyulur; Get-BeyinKey de ayni normalizasyonu yapar.
        foreach ($k2 in @('transcript_path', 'cwd')) { $obj[$k2] = ConvertTo-BeyinDuzYol -Path ([string]$obj[$k2]) }
    } catch { }
    return $obj
}

function Request-BeyinTeslimHakki {
    # $true: isaret bu cagriyla olusturuldu, goster. $false: baskasi zaten gosterdi ya da hata.
    param([hashtable]$Paths, [string]$SessionKey, [string]$Id)
    try {
        if (-not (Test-BeyinHandoffId -Id $Id) -or -not $SessionKey) { return $false }
        $d = Get-BeyinTeslimDizini -Paths $Paths -SessionKey $SessionKey
        New-Item -ItemType Directory -Force -Path $d -ErrorAction Stop | Out-Null
        $fs = [IO.File]::Open((Join-Path $d $Id), [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $fs.Dispose()
        return $true
    } catch { return $false }
}

function Resolve-BeyinProjectName {
    # Ham yapragi kanonik proje adina cevirir.
    # Sira: kullanici takma adi > jenerik elemesi > uzun ad kisaltma.
    param([string]$Leaf, [hashtable]$Paths)
    if ([string]::IsNullOrWhiteSpace($Leaf)) { return '' }
    $ad = $Leaf.Trim()

    # 1) Kullanici takma adi - her seyi gecer
    if ($Paths) {
        $map = Get-BeyinProjectAliases -Paths $Paths
        $k = $ad.ToLowerInvariant()
        if ($map.ContainsKey($k)) { return $map[$k] }
    }

    # 2) Jenerik yaprak / surucu koku -> proje degil
    if ($script:BeyinJenerikYaprak -contains $ad.ToLowerInvariant()) { return 'genel' }
    if ($ad -cmatch '^(?i:kok)-[A-Za-z]$') { return 'genel' }

    # 3) Ajanin urettigi uzun klasor adi bir proje adi degil, bir istegin
    #    ozetidir ('ornek-io-panelini-incele-ve-benim'). Ilk uc parcaya
    #    kisaltilir; boylece hem okunur kalir hem ayni istekten dogan
    #    klasorler ayni etikette toplanir.
    if ($ad.Length -gt 28) {
        $parca = @($ad -split '[-_ ]+' | Where-Object { $_ })
        if ($parca.Count -gt 3) {
            $ad = ($parca | Select-Object -First 3) -join '-'
        } elseif ($ad.Length -gt 32) {
            $ad = $ad.Substring(0, 32)
        }
    }
    return $ad
}

function Set-BeyinHandoff {
    # Yazar ve @{ Ok; Hata } doner. Asla firlatmaz.
    param([hashtable]$Paths, $Kayit)
    try {
        if (-not (Test-BeyinHandoffId -Id ([string]$Kayit.id))) { return @{ Ok = $false; Hata = "gecersiz kimlik: $($Kayit.id)" } }
        New-Item -ItemType Directory -Force -Path $Paths.Handoff -ErrorAction Stop | Out-Null
        $f = Join-Path $Paths.Handoff "$($Kayit.id).json"
        $archived = Join-Path (Join-Path $Paths.Handoff 'arsiv') "$($Kayit.id).json"
        if (-not (Test-Path -LiteralPath $f) -and (Test-Path -LiteralPath $archived)) { $f = $archived }
        Write-BeyinText -Path $f -Text (ConvertTo-Json -InputObject $Kayit -Depth 4 -Compress)
        if (-not (Test-Path -LiteralPath $f)) { return @{ Ok = $false; Hata = 'dosya olusmadi' } }
        # B8: aktarim olayi hash zincirine (best-effort; zincir yazilamazsa aktarim etkilenmez). Metin zincire GIRMEZ, yalniz kimlik/durum.
        try { if ($Paths.Vault -and (Get-Command Add-BeyinZincirKaydi -ErrorAction SilentlyContinue)) { [void](Add-BeyinZincirKaydi -Vault $Paths.Vault -Tur 'aktar' -Olay ('kayit-' + [string]$Kayit.status) -Se 'SE2' -Veri @{ id = [string]$Kayit.id; durum = [string]$Kayit.status; kime = [string]$Kayit.to }) } } catch { }
        return @{ Ok = $true; Hata = '' }
    } catch { return @{ Ok = $false; Hata = $_.Exception.Message } }
}

function Set-BeyinHandoffState {
    param([hashtable]$Paths, [string]$Id,
          [ValidateSet('submitted','working','input-required','completed','failed','canceled')][string]$State,
          [string]$Agent = '', [string]$DoneBy = '')
    if (-not (Test-Path -LiteralPath $Paths.Handoff)) { return $false }
    if (-not $Agent) { $Agent = Get-BeyinAgent }
    Invoke-BeyinWithLock -LockPath (Join-Path $Paths.Handoff 'events.lock') -Action {
        $h = Get-BeyinHandoff -Paths $Paths -Id $Id
        if (-not $h -or $h.to -ne $Agent) { return $false }
        $current = Get-BeyinHandoffState $h
        if ($current -eq $State) { return $true }
        if ($current -in @('completed','failed','canceled') -or $State -eq 'submitted') { return $false }
        $h | Add-Member -NotePropertyName a2aStatus -NotePropertyValue $State -Force
        if ($State -in @('completed','failed','canceled')) {
            $h.status = 'tamam'
            # Older channel notices omit completion metadata on the JSON object.
            $h | Add-Member -NotePropertyName doneBy -NotePropertyValue $(if ($DoneBy) { $DoneBy } else { $Agent }) -Force
            $h | Add-Member -NotePropertyName doneTs -NotePropertyValue (Get-BeyinIsoNow) -Force
        } else { $h.status = 'acik' }
        $ok = [bool](Set-BeyinHandoff -Paths $Paths -Kayit $h).Ok
        if ($ok) { Write-BeyinMakbuz -Paths $Paths -Script 'aktar' -Outcome $(if ($h.status -eq 'tamam') { 'KAPANDI' } else { 'DURUM' }) -Agent $Agent -Note "$Id $State" }
        return $ok
    }
}

function Set-BeyinSessionState {
    param([hashtable]$Paths, [hashtable]$State)
    New-Item -ItemType Directory -Force -Path $Paths.Sessions | Out-Null
    $f = Join-Path $Paths.Sessions "$($State.key).json"
    # 'kavram' ALANI DA YAZILIR. Eskiden bu fonksiyon yalniz uc sabit alani
    # serilestiriyordu; cagiran tarafin ekledigi her alan SESSIZCE dusuyordu.
    # Sonucu: geri getirme katmani "bu kavrami zaten gosterdim" bilgisini
    # kaydediyor saniyordu ama kayit hicbir zaman diske gitmiyordu ve ayni
    # not her mesajda tekrar basiliyordu.
    $kavram = @()
    if ($State.ContainsKey('kavram') -and $State['kavram']) { $kavram = @($State['kavram']) }
    $agent = ''
    if ($State.ContainsKey('agent') -and $State['agent']) { $agent = [string]$State['agent'] }
    $pcSayi = 0
    if ($State.ContainsKey('pcSayi')) { $pcSayi = [int]$State['pcSayi'] }
    $pcGun = ''
    if ($State.ContainsKey('pcGun') -and $State['pcGun']) { $pcGun = [string]$State['pcGun'] }
    # herdrPane + seenHandoff: Get- tarafiyla BIRLIKTE eklendi (bu fonksiyonun
    # tarihindeki "eklenen alan sessizce dusuyordu" tuzagi).
    $herdrPane = ''
    if ($State.ContainsKey('herdrPane') -and $State['herdrPane']) { $herdrPane = [string]$State['herdrPane'] }
    $seenHandoff = @()
    if ($State.ContainsKey('seenHandoff') -and $State['seenHandoff']) { $seenHandoff = @($State['seenHandoff']) }
    $handoffDamga = ''
    if ($State.ContainsKey('handoffDamga') -and $State['handoffDamga']) { $handoffDamga = [string]$State['handoffDamga'] }
    $oturumPid = 0
    if ($State.ContainsKey('pid') -and $State['pid']) { $oturumPid = [int]$State['pid'] }
    $takimRun = ''
    if ($State.ContainsKey('takimRun') -and $State['takimRun']) { $takimRun = [string]$State['takimRun'] }
    $takimKart = ''
    if ($State.ContainsKey('takimKart') -and $State['takimKart']) { $takimKart = [string]$State['takimKart'] }
    $proje = ''
    if ($State.ContainsKey('proje') -and $State['proje']) { $proje = [string]$State['proje'] }
    $json = @{ proje = $proje; start = $State.start; prompts = $State.prompts; cwd = $State.cwd; kavram = $kavram; agent = $agent; pcSayi = $pcSayi; pcGun = $pcGun; herdrPane = $herdrPane; seenHandoff = $seenHandoff; handoffDamga = $handoffDamga; pid = $oturumPid; takimRun = $takimRun; takimKart = $takimKart }
    if ($State.ContainsKey('projeKimlik') -and $State['projeKimlik']) { $json['projeKimlik'] = [string]$State['projeKimlik'] }
    $json = $json | ConvertTo-Json -Compress
    if ([IO.File]::Exists($f)) {
        try {
            if ([string]::Equals([IO.File]::ReadAllText($f, [Text.Encoding]::UTF8), $json, [StringComparison]::Ordinal)) { return }
        } catch { }
    }
    Write-BeyinText -Path $f -Text $json
}

function Split-BeyinHeadingChunks {
    param([string]$Text, [ValidateRange(32,65536)][int]$MaxChars = 2000)
    $section = New-Object Text.StringBuilder
    $fenced = $false
    foreach ($line in ($Text -split '\r?\n')) {
        $heading = (-not $fenced -and $line -match '^#{1,6}\s+')
        if ($heading -and $section.Length) {
            $body = $section.ToString().Trim()
            for ($offset=0; $offset -lt $body.Length; $offset += $MaxChars) { $body.Substring($offset, [math]::Min($MaxChars, $body.Length - $offset)) }
            [void]$section.Clear()
        }
        if ($line -match '^\s*(```|~~~)') { $fenced = -not $fenced }
        [void]$section.AppendLine($line)
    }
    $body = $section.ToString().Trim()
    for ($offset=0; $offset -lt $body.Length; $offset += $MaxChars) { $body.Substring($offset, [math]::Min($MaxChars, $body.Length - $offset)) }
}

function Start-BeyinEmbedWarmup {
    # ISITMA (2026-09-15; DUZELTME 2026-09-16, denetim): Ollama modeli bosta kalinca
    # bellekten atiyor; ilk sorgu gomme 3-10 sn suruyor, kanca 800 ms'de kelime
    # yoluna dusuyor. Ilk surum BeginGetResponse + surec cikisi kullaniyordu:
    # baglanti kopunca Ollama istegi ATIYOR, model yuklenmiyordu (olculdu: 60
    # isitma, /api/ps hep bos, gun boyu 'yol=kelime(vektor-dusme)').
    # Simdi: govde dosyaya yazilir, cevabi BEKLEYEN ayri bir curl.exe sureci
    # baslatilir (kanca omrunden bagimsiz, ~200 ms). 120 sn damgasi firtinayi
    # onler. Vektor indeksi yoksa hic ugrasilmaz.
    param([hashtable]$Paths)
    try {
        if (-not (Test-BeyinVectorReady -Paths $Paths)) { return }
        $damga = Join-Path $Paths.ScrState 'embed-warm.txt'
        if ((Test-Path -LiteralPath $damga) -and ((Get-Item -LiteralPath $damga).LastWriteTime -gt (Get-Date).AddSeconds(-120))) { return }
        try { [System.IO.File]::WriteAllText($damga, (Get-Date).ToString('o')) } catch { }
        $govde = Join-Path $Paths.ScrState 'embed-warm.json'
        [System.IO.File]::WriteAllText($govde, (ConvertTo-Json -InputObject @{ model = $script:BeyinEmbedModel; input = @('isitma'); keep_alive = '30m' } -Compress -Depth 3), $script:BeyinUtf8NoBom)
        # OLCULDU (2026-09-16): 'powershell -WindowStyle Hidden -ExecutionPolicy
        # Bypass -Command "... New-Object System.Net.WebClient ... UploadString"'
        # birlesimini bazi guvenlik urunleri kotucul bir kalip sayip ENGELLIYOR
        # (hedef localhost olsa bile). Bu yuzden inline PowerShell YOK: yalniz
        # Windows'un kendi curl.exe'si. curl yoksa isitma yapilmaz (kelime yolu
        # zaten calisir).
        $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
        if (-not (Test-Path -LiteralPath $curl)) { return }
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $curl
        $psi.Arguments = '-s -m 180 -o NUL -H "Content-Type: application/json" -d "@' + $govde + '" "' + $script:BeyinOllamaUrl + '/api/embed"'
        # UseShellExecute = $true ZORUNLU: false iken curl kancanin stdout borusunu miras alir ve
        # Claude Code model yuklenene kadar (3-10 sn) kancayi bitmis saymaz (2026-12-25).
        $psi.UseShellExecute = $true; $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
        [void][System.Diagnostics.Process]::Start($psi)
    } catch { }
}



function Test-BeyinChild {
    # 'claude -p' ile spawn edilen alt surecte hook'lar TEKRAR calismasin.
    # Bu koruma olmadan flush -> claude -p -> SessionEnd -> flush ... sonsuz dongu olur.
    return ($env:BEYIN_CHILD -eq '1')
}

function Test-BeyinHandoffId {
    param([string]$Id)
    return [bool]($Id -and $Id -match '^\d{8}T\d{6}-[a-f0-9]{4}$')
}

function Test-BeyinInVault {
    param([string]$Vault, [string]$Cwd)
    if ([string]::IsNullOrWhiteSpace($Cwd)) { return $false }
    try {
        $v = (Resolve-Path -LiteralPath $Vault -ErrorAction Stop).Path.TrimEnd('\')
        $c = (Resolve-Path -LiteralPath $Cwd -ErrorAction Stop).Path.TrimEnd('\')
        return ($c -eq $v) -or $c.StartsWith($v + '\', [StringComparison]::OrdinalIgnoreCase)
    } catch { return $false }
}

function Test-BeyinOnayKimligi {
    param([string]$Id, [string]$Tur = '')
    if (-not $Tur) { return [bool]($Id -cmatch ('^' + ($script:BeyinOnayKartRx -creplace 'a-z', '') + '$')) }   # buyuk harfli kart kimligi (TASK-12, TASK-VP-TR2)
    if ($Tur -ne 'baslat' -and $Tur -ne 'birlestir') { return $false }
    return [bool]($Id -cmatch '^[A-Za-z0-9][A-Za-z0-9._-]{2,63}$')
}

function Test-BeyinVectorReady {
    param([hashtable]$Paths)
    $vi = Get-BeyinVectorIndex -Paths $Paths
    return [bool]($vi -and $vi.N -gt 0 -and ([string]$vi.Meta.model -eq $script:BeyinEmbedModel))
}

function Update-BeyinAktarimlarMd {
    # Turetilmis gorunum + arsivleme. Kuratorlu alana yazmaz (10-command-center turetilmis dosya).
    param([hashtable]$Paths)
    $r = @{ Ok = $false; Yol = ''; Acik = 0; Kapali = 0 }
    try {
        # 7 gunden eski kapali kayitlari arsive tasi
        $arsiv = Join-Path $Paths.Handoff 'arsiv'
        if (Test-Path -LiteralPath $Paths.Handoff) {
            foreach ($f in @(Get-ChildItem -LiteralPath $Paths.Handoff -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
                try {
                    $o = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($o.status -ne 'tamam' -or -not $o.doneTs) { continue }
                    $dts = [datetime]::Parse([string]$o.doneTs, [Globalization.CultureInfo]::InvariantCulture)
                    if (((Get-Date) - $dts).TotalDays -gt 7) {
                        New-Item -ItemType Directory -Force -Path $arsiv | Out-Null
                        Move-Item -LiteralPath $f.FullName -Destination (Join-Path $arsiv $f.Name) -Force
                    }
                } catch { }
            }
        }
        $hepsi = @(Get-BeyinHandoffListe -Paths $Paths -Hepsi)
        $acik = @($hepsi | Where-Object { $_.status -ne 'tamam' })
        $kapali = @($hepsi | Where-Object { $_.status -eq 'tamam' } | Sort-Object -Property doneTs -Descending | Select-Object -First 30)
        $r.Acik = $acik.Count; $r.Kapali = $kapali.Count
        $inv = [Globalization.CultureInfo]::InvariantCulture
        # Guvenilmez metin vault notuna yaziliyor: tablo ayiricisi, satir sonu, wikilink ve
        # HTML acilisi notrlestirilir (Obsidian'da baglanti/etiket uretmesin).
        function Kisa([string]$T, [int]$N) { $t = [string]$T; if ($t.Length -gt $N) { $t = $t.Substring(0, $N - 3) + '...' }; return ((($t -replace '\|', '/') -replace '\r?\n', ' ') -replace '\[\[', '[ [' -replace '\]\]', '] ]' -replace '<', '&lt;') }
        function Zaman([string]$T) { try { return ([datetime]::Parse($T, $inv)).ToString('yyyy-MM-dd HH:mm', $inv) } catch { return '' } }
        # v3 (takim): isciden gelen 'codex/TASK-012', isciye giden 'codex@TASK-012'.
        function Taraf($H) {
            $f = [string]$H.from.agent; if ($H.from.PSObject.Properties['worker'] -and $H.from.worker) { $f += '/' + [string]$H.from.worker }
            $t = [string]$H.to; if ($H.PSObject.Properties['toWorker'] -and $H.toWorker) { $t += '@' + [string]$H.toWorker }
            return "$f -> $t"
        }
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.AppendLine('---')
        [void]$sb.AppendLine('type: "derived"')
        [void]$sb.AppendLine('title: "Ajanlar arasi aktarimlar"')
        [void]$sb.AppendLine("updated: `"$((Get-Date).ToString('o', $inv))`"")
        [void]$sb.AppendLine('---')
        [void]$sb.AppendLine('# Ajanlar arasi aktarimlar')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine('> **Turetilmis dosya** - `beyin aktar` her kayit/kapatmada yeniden yazar; elle duzenleme. Kaynak: `motor/scripts/.state/handoff/`.')
        [void]$sb.AppendLine('> Kaydet: `beyin aktar "soru" -Kime claude|codex` - kapat: `beyin aktar -Tamam <id>`')
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine("## Acik ($($acik.Count))")
        [void]$sb.AppendLine('')
        if ($acik.Count -eq 0) { [void]$sb.AppendLine('(acik aktarim yok)') }
        else {
            [void]$sb.AppendLine('| Kimlik | Kimden -> Kime | Proje | Zaman | Soru / handoff | Kanit | Sonraki |')
            [void]$sb.AppendLine('| --- | --- | --- | --- | --- | --- | --- |')
            foreach ($h in $acik) { [void]$sb.AppendLine("| ``$($h.id)`` | $(Taraf $h) |$(Kisa $h.from.project 24) | $(Zaman $h.ts) | $(Kisa $h.question 220) | $(Kisa $h.evidence 120) | $(Kisa $h.next 120) |") }
        }
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine("## Kapali (son $($kapali.Count))")
        [void]$sb.AppendLine('')
        if ($kapali.Count -eq 0) { [void]$sb.AppendLine('(henuz kapanan yok)') }
        else {
            [void]$sb.AppendLine('| Kimlik | Kimden -> Kime | Proje | Kapatan | Kapanis | Soru / handoff |')
            [void]$sb.AppendLine('| --- | --- | --- | --- | --- | --- |')
            foreach ($h in $kapali) { [void]$sb.AppendLine("| ``$($h.id)`` | $(Taraf $h) |$(Kisa $h.from.project 24) | $($h.doneBy) | $(Zaman $h.doneTs) | $(Kisa $h.question 160) |") }
        }
        $yol = Join-Path (Join-Path $Paths.Vault '10-command-center') 'aktarimlar.md'
        Write-BeyinText -Path $yol -Text $sb.ToString()
        $r.Yol = $yol; $r.Ok = (Test-Path -LiteralPath $yol)
    } catch { }
    return $r
}

function Update-BeyinSessionState {
    # OKU-DEGISTIR-YAZ, oturum basina KILIT ALTINDA.
    #
    # NEDEN (kanca denetimi 2026-09-17, kosarak olculdu): prompt sayaci
    # Get-BeyinSessionState + elle artis + Set-BeyinSessionState yapiyordu,
    # arada kilit YOKTU. Ayni session_id ile 5 paralel UserPromptSubmit
    # kosuldugunda sonuc prompts=1 cikti (beklenen 5). Durum dosyasi
    # bozulmuyor (Write-BeyinText atomik), yalniz artislar kayboluyor.
    # Etki: SessionEnd'in `prompts >= 2` kapisi - kaybeden bir oturum
    # "cok kisa" sayilip hic ozetlenmeyebilir. Ayni dosyadaki Test-BeyinBudget
    # ve Add-BeyinCounter zaten Invoke-BeyinWithLock kullaniyordu; oturum
    # durumu bu korumadan atlanmisti.
    #
    # Kilit oturum basina: iki farkli oturum birbirini beklemez.
    # Kilit alinamazsa (2 sn) SESSIZCE kilitsiz yola duser - kanca yolundayiz,
    # sayac kaybi bir oturumu ozetlenmemis birakabilir ama kanca tavanini
    # asmak TUM oturumu kaybettirir. Kotu olan iki seyden az kotusu.
    param(
        [hashtable]$Paths,
        [string]$SessionId,
        [scriptblock]$Degistir,
        [int]$TimeoutSeconds = 2
    )
    # ALT KAPSAM TUZAGI (2026-09-18, kosarak olculdu - ayni ders bu dosyada
    # Test-BeyinBudget'te zaten yaziliydi, burada atlanmisti):
    # `& $Action` scriptblock'u ALT KAPSAMDA calisir. Icerideki `$sonuc = $st`
    # atamasi disariya YANSIMAZ; fonksiyon $null donuyordu. Diske yazim
    # DOGRUYDU, kaybolan yalniz donus degeriydi - bu yuzden hicbir hata
    # gorunmedi ve hata 2026-09-17'den 2026-09-18'e kadar sessizce yasadi.
    #
    # OLCULEN ETKI (prompt-counter.ps1, $st = $null ile):
    #   - satir 56 `$st.ContainsKey('kavram')` null uzerinde method cagrisi
    #     firlatti; satir 44'teki try/catch onu yuttu -> ICERIK-TABANLI GERI
    #     GETIRMENIN TAMAMI hic calismadi. Makbuz kaniti: 'retrieval' satiri
    #     15 Eyl=24, 16 Eyl=19, 17 Eyl=23, 18 Eyl=0.
    #   - `$null % 15 -eq 0` HER ZAMAN dogru -> protokol hatirlatmasi 15
    #     mesajda bir degil HER mesajda enjekte edildi (sayi da bos basildi:
    #     "[Hafiza] . mesaj.").
    #   - `Set-BeyinSessionState -State $null` -> anahtarsiz '.json' adli cop
    #     dosya her promptta yeniden yazildi.
    #
    # COZUM: karar scriptblock'un DONUS DEGERI ile disari tasiniyor. Disaridan
    # OKUMA calisir, sorun yalniz ATAMADA.
    $key = Get-BeyinSessionKey -SessionId $SessionId
    New-Item -ItemType Directory -Force -Path $Paths.Sessions | Out-Null
    $kilit = Join-Path $Paths.Sessions "$key.lock"
    $sonuc = $null
    try {
        $sonuc = Invoke-BeyinWithLock -LockPath $kilit -TimeoutSeconds $TimeoutSeconds -Action {
            $st = Get-BeyinSessionState -Paths $Paths -SessionId $SessionId
            $st = & $Degistir $st
            if ($st) { Set-BeyinSessionState -Paths $Paths -State $st | Out-Null }
            $st
        }
    } catch {
        if ([string]$_.Exception.Message -like 'kilit alinamadi*') {
            # Kilit alinamadi: korumasiz yoldan devam et.
            $st = Get-BeyinSessionState -Paths $Paths -SessionId $SessionId
            $st = & $Degistir $st
            if ($st) { Set-BeyinSessionState -Paths $Paths -State $st | Out-Null }
            $sonuc = $st
        } else {
            # BASKA HATA (2026-10-05, kod incelemesi): yazim ya da $Degistir
            # firlattiysa degisikligi IKINCI kez uygulama - eskiden her istisna
            # 'kilit alinamadi' sayilip blok yeniden kosuyor, prompts +2 artiyordu.
            try { Write-BeyinLog -Vault $Paths.Vault -Message "session-state: $($_.Exception.Message)" } catch { }
            $sonuc = Get-BeyinSessionState -Paths $Paths -SessionId $SessionId
        }
    }
    # Scriptblock beklenmedik bir sey de yazdiysa son nesneyi al; hashtable
    # degilse sozlesmeyi bozmaktansa diskten TAZE oku. Bu fonksiyonun $null
    # donmesi cagiran tarafta sessiz ozellik olumu demek - bir daha olmasin.
    if ($sonuc -is [object[]]) { $sonuc = @($sonuc | Where-Object { $_ -is [hashtable] })[-1] }
    if ($sonuc -isnot [hashtable]) {
        $sonuc = Get-BeyinSessionState -Paths $Paths -SessionId $SessionId
    }
    return $sonuc
}

function Write-BeyinHookContext {
    # Claude Code hook sozlesmesi: stdout'a tek satir JSON.
    #
    # HAM BAYT yaziyoruz: [Console]::Out.Write, [Console]::OutputEncoding'i
    # kullanir ve konsolsuz spawn'da o deger IBM437 oluyor -> Turkce hafiza
    # gecersiz UTF-8 olarak cikiyor. Ayrica PS 5.1'in ConvertTo-Json'i
    # non-ASCII'yi \uXXXX'e KACISLAMAZ, yani JSON'da ham Turkce karakter durur.
    # Ikisi birlesince kanca ciktisi bozulur. Bayt yolu encoding'i devre disi
    # birakir.
    param([string]$EventName, [string]$Context)
    if ([string]::IsNullOrWhiteSpace($Context)) { return }
    $payload = @{
        hookSpecificOutput = @{
            hookEventName     = $EventName
            additionalContext = $Context
        }
    }
    $json = $payload | ConvertTo-Json -Depth 5 -Compress
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
        $out = [Console]::OpenStandardOutput()
        $out.Write($bytes, 0, $bytes.Length)
        $out.Flush()
        $out.Close()
    } catch {
        [Console]::Out.Write($json)   # son care
    }
}

function Limit-BeyinCodexHookContext {
    # Codex SessionStart/UserPromptSubmit icin ortak ek-baglam butcesi.
    param([string]$Context, [ValidateRange(1000,7000)][int]$Limit = 6500)
    if ($Context.Length -le $Limit) { return $Context }
    $notice = "`n`n[Hafiza] Codex baglam tavani ($Limit karakter) nedeniyle kanca baglami kirpildi; gerekirse vault'tan oku."
    return $Context.Substring(0, [Math]::Max(0, $Limit - $notice.Length)) + $notice
}

function Write-BeyinLog {
    # motorun kendi tanilama logu (kullanici notu degil)
    param([string]$Vault, [string]$Message)
    try {
        $dir = Join-Path $Vault 'motor\scripts\.state'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $p = Join-Path $dir 'engine.log'
        # LOG DONDURME (2026-09-10). Onceki surum 500 KB'de dosyayi SON 200
        # SATIRA indiriyordu; doktor'un 7 gunluk sayimlari (buyuk transkript,
        # Codex SessionEnd, injection uyarisi) o an sifirlanip YESIL raporluyordu
        # - yani kirpma, tani katmanini sessizce korlestiriyordu. Artik dosya
        # engine.1.log'a donuyor: tarihce bir tur daha yasiyor, doktor iki
        # dosyayi birlikte okuyabiliyor.
        if ((Test-Path -LiteralPath $p) -and ((Get-Item -LiteralPath $p).Length -gt 1MB)) {
            try {
                $eski = Join-Path $dir 'engine.1.log'
                Move-Item -LiteralPath $p -Destination $eski -Force -ErrorAction Stop
            } catch {
                # Dondurulemedi (dosya kilitli): son care olarak kirp.
                try {
                    $tail = @(Get-Content -LiteralPath $p -Tail 500 -Encoding UTF8)
                    Write-BeyinText -Path $p -Text (($tail -join "`n") + "`n")
                } catch { }
            }
        }
        Add-BeyinText -Path $p -Text ("{0}  {1}`n" -f ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)), $Message)
    } catch { }
}

function Write-BeyinMakbuz {
    # Tek satir makbuz. Asla firlatmaz. Dosya: makbuz\YYYY-MM-DD.jsonl (yerel gun).
    param(
        $Paths,
        [string]$Script,
        [string]$Outcome,
        [string]$Agent = '',
        [string]$Model = '',
        [string]$Key = '',
        [string]$Reason = '',
        [string]$Src = '',
        [object[]]$Files = @(),
        [int]$Budget = 0,
        [string[]]$Concepts = @(),
        [long]$DurationMs = 0,
        [string]$Note = ''
    )
    try {
        if (-not $Paths -or -not $Paths.Makbuz) { return }
        if (-not $Agent) { $Agent = Get-BeyinAgent }
        if (-not $Src) {
            $Src = if ($env:BEYIN_KAYNAK) { [string]$env:BEYIN_KAYNAK }
                   elseif ($env:BEYIN_AGENT) { 'hook' }
                   else { 'cli' }
        }
        $mkFiles = New-Object System.Collections.Generic.List[object]
        foreach ($f in @($Files)) {
            if ($null -eq $f) { continue }
            $mkFiles.Add([ordered]@{ p = [string]$f.p; b = [long]$f.b; a = [long]$f.a })
        }
        $mkNote = [string]$Note
        if ($mkNote.Length -gt 300) { $mkNote = $mkNote.Substring(0, 300) }
        $satir = [ordered]@{
            v        = 1
            ts       = (Get-Date).ToString('o', [Globalization.CultureInfo]::InvariantCulture)
            script   = [string]$Script
            src      = [string]$Src
            agent    = [string]$Agent
            model    = [string]$Model
            key      = [string]$Key
            reason   = [string]$Reason
            outcome  = [string]$Outcome
            ms       = [long]$DurationMs
            budget   = [int]$Budget
            files    = @($mkFiles.ToArray())
            concepts = @($Concepts | Where-Object { $_ } | ForEach-Object { [string]$_ })
            note     = $mkNote
        }
        $mkSatir = (ConvertTo-Json -InputObject $satir -Compress -Depth 5) -replace '\r?\n', ' '
        $mkDir = $Paths.Makbuz
        if (-not (Test-Path -LiteralPath $mkDir)) { New-Item -ItemType Directory -Force -Path $mkDir | Out-Null }
        $mkDosya = Join-Path $mkDir ((Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + '.jsonl')
        $mkEnc = New-Object System.Text.UTF8Encoding($false)
        Invoke-BeyinWithLock -LockPath (Join-Path $mkDir 'makbuz.lock') -TimeoutSeconds 2 -Action {
            [System.IO.File]::AppendAllText($mkDosya, $mkSatir + "`n", $mkEnc)
        }
    } catch { }
}

function Write-BeyinText {
    # ATOMIK YAZIM (2026-09-10). Onceki surum dogrudan
    # [IO.File]::WriteAllText cagiriyordu; o cagri dosyayi ACILIS aninda
    # TRUNCATE eder, yani icerik yazilmadan once hedef 0 BAYT olur.
    #
    # Bu pencerede surec olurse (Codex 3 sn kanca tavani TUM SUREC AGACINI
    # oldurur; kullanici pane oldurme / Ctrl+C kullaniyor) dosya SIFIR BAYT
    # kalir. flush.ps1 gunluk log icin buna karsi ozel bir koruma yazmisti
    # ("Kayip GERI ALINAMAZ" yorumu), ama ayni risk 86-compiled/index.md
    # (79 kavramin katalogu) ve son-durum.md icin acikta duruyordu.
    #
    # Cozum: gecici dosyaya yaz, sonra YERINE KOY. Yer degistirme isletim
    # sistemi duzeyinde tek adimdir: ya eski dosya ya yeni dosya gorunur,
    # arada bos dosya olmaz.
    param([string]$Path, [string]$Text)
    $tmp = $Path + '.tmp-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    try {
        [System.IO.File]::WriteAllText($tmp, $Text, $script:BeyinUtf8NoBom)
        if (Test-Path -LiteralPath $Path) {
            try {
                # Replace: hedefin ozniteliklerini korur, tek adimdir.
                [System.IO.File]::Replace($tmp, $Path, $null)
            } catch {
                # Ayni birimde degilse / hedef kilitliyse: Move -Force.
                Move-Item -LiteralPath $tmp -Destination $Path -Force -ErrorAction Stop
            }
        } else {
            Move-Item -LiteralPath $tmp -Destination $Path -Force -ErrorAction Stop
        }
    } catch {
        # Son care: dogrudan yaz (eski davranis). Atomik degil ama hic
        # yazmamaktan iyidir; iz birakiyoruz.
        try { [System.IO.File]::WriteAllText($Path, $Text, $script:BeyinUtf8NoBom) } catch { throw }
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
}

function Get-BeyinProjeKimlik {
    # B2 (ECC continuous-learning-v2 Project Detection): proje kimligi git remote'undan. Klasor adi yalniz GOSTERIM ve
    # yedektir (remote yoksa Kimlik bos). git SURECI ACILMAZ: .git\config dogrudan okunur (worktree: gitdir + commondir).
    # Oturum basinda BIR KEZ hesaplanir (session-start oturum durumuna 'projeKimlik' yazar). Kimlik bilgisi (kullanici:token@)
    # normalizasyonda atilir; hash'e ve ciktiya girmez.
    param([string]$Path, [hashtable]$Paths)
    $ad = ''
    try { $ad = [string](Get-BeyinProjectLeaf -Path $Path -Paths $Paths) } catch { }
    $bos = @{ Kimlik = ''; Ad = $ad }
    if ([string]::IsNullOrWhiteSpace($Path)) { return $bos }
    try {
        $dizin = $Path
        $gitYol = ''
        for ($i = 0; $i -lt 40 -and $dizin; $i++) {
            $aday = Join-Path $dizin '.git'
            if (Test-Path -LiteralPath $aday) { $gitYol = $aday; break }
            $ust = Split-Path -Parent $dizin
            if (-not $ust -or $ust -eq $dizin) { break }
            $dizin = $ust
        }
        if (-not $gitYol) { return $bos }
        $gitDizin = $gitYol
        if (Test-Path -LiteralPath $gitYol -PathType Leaf) {
            $ic = [IO.File]::ReadAllText($gitYol)
            $m = [regex]::Match($ic, '(?m)^gitdir:\s*(.+?)\s*$')
            if (-not $m.Success) { return $bos }
            $gitDizin = $m.Groups[1].Value
            if (-not [IO.Path]::IsPathRooted($gitDizin)) { $gitDizin = Join-Path $dizin $gitDizin }
            $cd = Join-Path $gitDizin 'commondir'
            if (Test-Path -LiteralPath $cd) { $gitDizin = [IO.Path]::GetFullPath((Join-Path $gitDizin ([IO.File]::ReadAllText($cd).Trim()))) }
        }
        $cfg = Join-Path $gitDizin 'config'
        if (-not (Test-Path -LiteralPath $cfg)) { return $bos }
        $ham = [IO.File]::ReadAllText($cfg)
        $m = [regex]::Match($ham, '(?ms)^\[remote\s+"origin"\][^\[]*?^\s*url\s*=\s*(\S+)')
        if (-not $m.Success) { return $bos }
        $url = $m.Groups[1].Value.Trim()
        # normalize: kimlik bilgisi at, sema at, scp bicimi (git@host:yol) -> host/yol, .git son eki at, kucuk harf
        $url = $url -creplace '^[A-Za-z][A-Za-z0-9+.-]*://', ''
        $url = $url -replace '^[^@/]*@', ''
        $url = $url -replace '^([^/:]+):(?!//)', '$1/'
        $url = ($url -replace '\.git/?$', '').TrimEnd('/').ToLowerInvariant()
        if (-not $url) { return $bos }
        $h = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($url))
        $hex = -join ($h[0..5] | ForEach-Object { $_.ToString('x2') })
        return @{ Kimlik = "g-$hex"; Ad = $ad }
    } catch { return $bos }
}

function Get-BeyinBaglamPenceresi {
    # Doluluk neye gore? 1) BEYIN_CONTEXT_PENCERE 2) Claude'un kendi sikistirma esigi (settings.json autoCompactWindow)
    # 3) 200.000. Sikistirma 400K'da olan kullaniciya 150K'da '%75 dolu' demek yanlisti. Node: baglamPenceresi.
    if ($env:BEYIN_CONTEXT_PENCERE -match '^\d+$' -and [long]$env:BEYIN_CONTEXT_PENCERE -gt 0) { return [long]$env:BEYIN_CONTEXT_PENCERE }
    try {
        $kok = $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' })
        $m = [regex]::Match([IO.File]::ReadAllText((Join-Path $kok 'settings.json')), '"autoCompactWindow"\s*:\s*(\d{5,8})')
        if ($m.Success) { return [long]$m.Groups[1].Value }
    } catch { }
    return 200000
}
# B1 (PowerShell yedek yolu; Node yolunun birebir esi: prompt-counter-native.mjs contextHint). Transkriptin YALNIZ son 64 KB'i okunur.
# %75-90: kararlari kaydet; %90+: beyin aktar. Seviye basina oturumda bir kez (sessions\<sid>.ctx - Node ile AYNI isaret dosyasi).
function Get-BeyinBaglamIpucu {
    param([hashtable]$Paths, [string]$TranscriptPath, [string]$SessionId, [long]$Pencere = 0)
    try {
        if (-not $TranscriptPath -or -not (Test-Path -LiteralPath $TranscriptPath -PathType Leaf)) { return '' }
        $elle = $Pencere -gt 0
        if (-not $elle) { $Pencere = Get-BeyinBaglamPenceresi; $elle = $env:BEYIN_CONTEXT_PENCERE -match '^\d+$' }
        $fs = [IO.File]::Open($TranscriptPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        try {
            $boyut = $fs.Length; $bas = [Math]::Max(0, $boyut - 65536)
            [void]$fs.Seek($bas, [IO.SeekOrigin]::Begin)
            $buf = New-Object byte[] ($boyut - $bas)
            $oku = 0; while ($oku -lt $buf.Length) { $n = $fs.Read($buf, $oku, $buf.Length - $oku); if ($n -le 0) { break }; $oku += $n }
        } finally { $fs.Dispose() }
        $satirlar = [Text.Encoding]::UTF8.GetString($buf, 0, $oku) -split "\r?\n"
        if ($bas -gt 0 -and $satirlar.Count -gt 0) { $satirlar = $satirlar[1..($satirlar.Count - 1)] }   # kesilen ilk satir yarim
        $toplam = $null
        for ($i = $satirlar.Count - 1; $i -ge 0; $i--) {
            $l = $satirlar[$i]
            if (-not $l) { continue }
            if ($l.IndexOf('"last_token_usage"', [StringComparison]::Ordinal) -ge 0) {
                # Codex rollout: son istegin girdisi onbellegi de icerir; pencereyi kayit kendisi soyler.
                $o = $null; try { $o = ConvertFrom-Json -InputObject $l } catch { continue }
                $t = [long]$o.payload.info.last_token_usage.input_tokens
                if ($t -gt 0) { $toplam = $t; if (-not $elle -and [long]$o.payload.info.model_context_window -gt 0) { $Pencere = [long]$o.payload.info.model_context_window }; break }
                continue
            }
            if ($l.IndexOf('"usage"', [StringComparison]::Ordinal) -lt 0) { continue }
            $o = $null; try { $o = ConvertFrom-Json -InputObject $l } catch { continue }
            $u = $null
            if ($o.message -and $o.message.usage) { $u = $o.message.usage } elseif ($o.usage) { $u = $o.usage }
            if (-not $u) { continue }
            $t = [long]$u.input_tokens + [long]$u.cache_read_input_tokens + [long]$u.cache_creation_input_tokens
            if ($t -gt 0) { $toplam = $t; break }
        }
        if ($null -eq $toplam) { return '' }
        if ($toplam -gt $Pencere) { $Pencere = 1000000 }
        $oran = [double]$toplam / [double]$Pencere
        $seviye = $(if ($oran -ge 0.9) { 2 } elseif ($oran -ge 0.75) { 1 } else { 0 })
        if ($seviye -eq 0) { return '' }
        $sid = ([string]$SessionId) -creplace '[^A-Za-z0-9_-]', ''
        $isaret = Join-Path $Paths.Sessions ($sid + '.ctx')
        # Isaret 'seviye|pencere': pencere sonradan buyuk cikarsa (1M) eski %90 isareti gercek uyariyi bastirmaz.
        $eski = 0; try { $ip = [IO.File]::ReadAllText($isaret).Trim().Split('|'); if ($ip.Count -lt 2 -or [long]$ip[1] -eq $Pencere) { $eski = [int]$ip[0] } } catch { }
        if ($seviye -le $eski) { return '' }
        try { New-Item -ItemType Directory -Force -Path $Paths.Sessions | Out-Null; [IO.File]::WriteAllText($isaret, "$seviye|$Pencere") } catch { }
        $yuzde = [int][Math]::Round($oran * 100, [MidpointRounding]::AwayFromZero)
        if ($seviye -eq 2) { return "[Hafiza: baglam ~%$yuzde dolu. Is yarida kalacaksa simdi $(Get-BeyinKomutAdi) aktar ile devir yaz (yeni oturum kaldigi yerden alir).]" }
        return "[Hafiza: baglam ~%$yuzde dolu. Onemli kararlari kaydetmeyi dusun (beyin niyet / not); sikistirma yaklasiyor.]"
    } catch { return '' }
}
