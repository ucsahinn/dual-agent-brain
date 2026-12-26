# 2026-12-25 denetimi: ilerleme isareti, islenmemis icerigin onune gecmesin.
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here '..\hooks\lib.ps1')
$enc = New-Object Text.UTF8Encoding($false)
$vkAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $here 'compile.ps1'), [ref]$null, [ref]$null)
foreach ($vkF in $vkAst.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] }, $false)) { . ([scriptblock]::Create($vkF.Extent.Text)) }

Describe 'veri kaybi: gunluk isareti ve tur kesimi' {
    It 'model calisirken buyuyen gun, okunan boyutla kapanir ve yeniden secilir' {
        $v = Join-Path $TestDrive 'boy'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.Daylogs, $tp.ScrState | Out-Null
        $f = Join-Path $tp.Daylogs '2026-01-01.md'
        [IO.File]::WriteAllText($f, ('ilk blok ' * 60), $enc)
        $okunan = (Get-Item -LiteralPath $f).Length
        [IO.File]::AppendAllText($f, ('gec gelen blok ' * 60), $enc)
        Add-BeyinSeenDaylogs -Paths $tp -Names @('2026-01-01.md') -Boylar @{ '2026-01-01.md' = $okunan }
        @(Get-BeyinPendingDaylogs -Paths $tp | ForEach-Object { $_.Name }) -contains '2026-01-01.md' | Should Be $true
    }
    It 'final olduktan sonra buyuyen gun en fazla uc kez denenir; basari sayaci sifirlar' {
        $v = Join-Path $TestDrive 'buyuyen'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.Daylogs, $tp.ScrState | Out-Null
        $n = '2026-01-04.md'; $f = Join-Path $tp.Daylogs $n
        [IO.File]::WriteAllText($f, ('blok ' * 100), $enc)
        function Bekliyor { @(Get-BeyinPendingDaylogs -Paths $tp | ForEach-Object { $_.Name }) -contains $n }
        foreach ($i in 1..2) { Add-BeyinCompileAttempt -Paths $tp -Names @($n) }
        Add-BeyinSeenDaylogs -Paths $tp -Names @($n) -Boylar @{ $n = 100 }
        foreach ($i in 1..3) { Bekliyor | Should Be $true; Add-BeyinCompileAttempt -Paths $tp -Names @($n) }
        Bekliyor | Should Be $false
        Add-BeyinSeenDaylogs -Paths $tp -Names @($n) -Boylar @{ $n = 200 }
        Bekliyor | Should Be $true
    }
    It 'buyuyen final gunun dort araligi da islenir; hep basarisiz olan ucte durur' {
        $v = Join-Path $TestDrive 'aralik'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.Daylogs, $tp.ScrState | Out-Null
        $n = '2026-01-05.md'; $kayit = Join-Path $tp.ScrState 'compiled_daylogs.txt'
        [IO.File]::WriteAllText((Join-Path $tp.Daylogs $n), ('blok ' * 100), $enc)
        $mAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $here 'merkez-veri.ps1'), [ref]$null, [ref]$null)
        $mF = $mAst.Find({ param($x) $x -is [Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Get-MerkezDerlemeTavani' }, $true)
        . ([scriptblock]::Create($mF.Extent.Text))
        Add-BeyinSeenDaylogs -Paths $tp -Names @($n) -Boylar @{ $n = 100 }
        foreach ($i in 1..4) {
            @(Get-BeyinPendingDaylogs -Paths $tp).Count | Should Be 1
            Add-BeyinCompileAttempt -Paths $tp -Names @($n); Reset-BeyinCompileAttempt -Paths $tp -Names @($n)
        }
        @(Get-MerkezDerlemeTavani -Dosya $kayit).Count | Should Be 0
        foreach ($i in 1..3) { Add-BeyinCompileAttempt -Paths $tp -Names @($n) }
        @(Get-BeyinPendingDaylogs -Paths $tp).Count | Should Be 0
        @(Get-MerkezDerlemeTavani -Dosya $kayit).Count | Should Be 1
        # Doktorun onerdigi -Force bu gunu geri alir; tam derlenmis gunu almaz.
        $det = (Get-BeyinSeenDetail -Paths $tp)[$n]
        Test-BeyinGunTakili -Detay $det -Uzunluk 500 | Should Be $true
        Test-BeyinGunTakili -Detay $det -Uzunluk 100 | Should Be $false
        Test-BeyinGunTakili -Detay $null -Uzunluk 500 | Should Be $false
    }
    It 'kisa turdaki private bolum kullanici metnine girmez; sonraki turlar gereksiz atilmaz' {
        function Oku($Metinler) {
            $tr = Join-Path $TestDrive 'ozel.jsonl'
            $s = $Metinler | ForEach-Object { @{ type = 'user'; message = @{ role = 'user'; content = $_ } } | ConvertTo-Json -Compress }
            [IO.File]::WriteAllText($tr, (($s -join "`n") + "`n"), $enc)
            Read-BeyinTranscript -Path $tr -FromLine 0
        }
        $r = Oku @('bundan sonra <private>GIZLISOZ</private> boyle yap', 'ikinci tur')
        $r.UserText | Should Not Match 'GIZLISOZ'; $r.UserText | Should Match 'ikinci tur'
        ($r.Turns -join ' ') | Should Not Match 'GIZLISOZ'
        # Bolum bir turda acilir, uzun turun atilan ortasinda kapanir.
        # Etiket bosluklu yazilabilir, bas ya da kuyruk kesimine denk gelebilir.
        $ikinciler = @(
            ('GIZLISOZ ' * 200 + '</private>' + ' acik kelime' * 200),
            ('GIZLISOZ ' * 200 + '</private >' + ' acik kelime' * 200),
            (('GIZLISOZ ' * 200).Substring(0, 995) + '</private>' + ' acik kelime' * 200),
            ('GIZLISOZ ' * 200 + '</private >' + 'k' * 90 + ' acik kelime' * 34))
        foreach ($k in $ikinciler) {
            $r = Oku @('ac <private>GIZLISOZ', $k, 'son tur')
            $son = [string](Remove-BeyinPrivate -Text ($r.Turns -join "`n`n")).Text
            $son | Should Not Match 'GIZLISOZ'; $son | Should Match 'son tur'
        }
        $r.UserText | Should Not Match 'GIZLISOZ'; $r.UserText | Should Match 'son tur'
    }
    It 'proje ozeti yeni gunden okunur: tekrar blok sayilmaz, eski gun gerekirse alinir, sira kronolojik' {
        $v = Join-Path $TestDrive 'blok'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.Daylogs | Out-Null
        function Gun($Ad, $Metin) { [IO.File]::WriteAllText((Join-Path $tp.Daylogs $Ad), $Metin, $enc) }
        Gun '2026-01-01.md' "### Oturum 09:00 - alfa [claude/x]`nCOKESKI`n"
        Gun '2026-01-02.md' "### Oturum 10:00 - alfa [claude/x]`nESKIBLOK`n"
        Gun '2026-01-03.md' "### Oturum 11:00 - alfa [claude/x]`nYENI kisa`n`n### Oturum 11:00 - alfa [claude/x]`nYENI daha uzun blok`n`n### Oturum 12:00 - beta [claude/x]`nBETA`n"
        $r = Read-BeyinDaylogForProject -Paths $tp -ProjectLeaf 'alfa' -Blok 2 -GunSayisi 10
        $r.Kaynak | Should Be 'proje'; $r.BlokSayisi | Should Be 2; $r.Gun | Should Be '2026-01-03'
        $r.Text | Should Match '(?s)ESKIBLOK.*YENI daha uzun'; $r.Text | Should Not Match 'COKESKI|YENI kisa|BETA'
        $g = Read-BeyinDaylogForProject -Paths $tp -ProjectLeaf 'yok' -Blok 3 -GunSayisi 10
        $g.Kaynak | Should Be 'genel'; $g.Text | Should Match '(?s)ESKIBLOK.*YENI daha uzun.*BETA'
        # Ayni dakikada yazilan farkli ajan bloklari dosya sirasini korur.
        $ajanlar = @(1..8 | ForEach-Object { "### Oturum 13:00 - gama [ajan$_/x]`nSIRA$_`n" })
        Gun '2026-01-02.md' ("### Oturum 10:00 - alfa [claude/x]`nESKIBLOK`n`n" + ($ajanlar -join "`n"))
        $s = Read-BeyinDaylogForProject -Paths $tp -ProjectLeaf 'gama' -Blok 8 -GunSayisi 10
        (@([regex]::Matches($s.Text, 'SIRA(\d)') | ForEach-Object { $_.Groups[1].Value }) -join '') | Should Be '12345678'
    }
    It 'basarisiz derleme denemesi yedek derlemeyi susturmaz' {
        $v = Join-Path $TestDrive 'yedek'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.ScrState, $tp.Daylogs | Out-Null
        Add-BeyinSeenDaylogs -Paths $tp -Names @('2026-01-01.md') -Boylar @{ '2026-01-01.md' = 100 }
        Test-BeyinDerlemeYedekGerekli -Paths $tp | Should Be $false
        Get-ChildItem $tp.ScrState -Filter '*.txt' | ForEach-Object { $_.LastWriteTime = (Get-Date).AddHours(-30) }
        Test-BeyinDerlemeYedekGerekli -Paths $tp | Should Be $true
        Add-BeyinCompileAttempt -Paths $tp -Names @('2026-01-02.md')
        Test-BeyinDerlemeYedekGerekli -Paths $tp | Should Be $true
        Reset-BeyinCompileAttempt -Paths $tp -Names @('2026-01-02.md')
        Test-BeyinDerlemeYedekGerekli -Paths $tp | Should Be $false
    }
    It 'test kosusu arka planda ozet ya da derleme baslatmaz' {
        $k = Join-Path $TestDrive 'modelsiz'; New-Item -ItemType Directory -Force -Path $k | Out-Null
        foreach ($ad in 'flush.ps1', 'compile.ps1') { [IO.File]::WriteAllText((Join-Path $k $ad), "'x' | Set-Content (Join-Path `$PSScriptRoot 'kostu.txt')") }
        $onceki = $env:BEYIN_TEST_MODELSIZ
        try {
            $env:BEYIN_TEST_MODELSIZ = '1'
            foreach ($ad in 'flush.ps1', 'compile.ps1') { Start-BeyinScript -ScriptPath (Join-Path $k $ad) -Vault $k | Should Be $false }
        } finally { $env:BEYIN_TEST_MODELSIZ = $onceki }
        Test-Path -LiteralPath (Join-Path $k 'kostu.txt') | Should Be $false
    }
    It 'kuyruk ogesi baslatinca silinmez, baslatma sayisi tasinir' {
        $v = Join-Path $TestDrive 'kuyruk'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.ScrState | Out-Null
        $tr = Join-Path $v 'x.jsonl'; [IO.File]::WriteAllText($tr, 'x', $enc)
        $null = Add-BeyinQueue -Paths $tp -TranscriptPath $tr -Cwd $v -Reason 'session-end' -Agent claude
        $j = @(Get-BeyinQueue -Paths $tp)[0]; $j.Baslatma | Should Be 0
        Set-BeyinQueueBaslatma -File $j.File -Sayi 1 | Should Be $true
        $j2 = @(Get-BeyinQueue -Paths $tp)[0]; $j2.Baslatma | Should Be 1; $j2.Agent | Should Be 'claude'; $j2.Transcript | Should Be $tr
        $ss = [IO.File]::ReadAllText((Join-Path $here '..\hooks\session-start.ps1'))
        $ss | Should Not Match "Start-BeyinScript -ScriptPath \(Join-Path \`$p\.Scripts 'flush\.ps1'\) -Vault \`$vault -Params \`$qParams\) \{\s+Remove-BeyinQueueItem"
    }
    It 'yeni kuyruk istegi eski gorunumle ezilmez, sayac kayda dokunmaz' {
        $v = Join-Path $TestDrive 'kuyruk-yaris'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.ScrState | Out-Null
        $tr = Join-Path $v 'x.jsonl'; [IO.File]::WriteAllText($tr, 'x', $enc)
        $null = Add-BeyinQueue -Paths $tp -TranscriptPath $tr -Cwd $v -Reason 'pre-compact' -Agent claude
        $eski = @(Get-BeyinQueue -Paths $tp)[0]
        Start-Sleep -Milliseconds 20
        $null = Add-BeyinQueue -Paths $tp -TranscriptPath $tr -Cwd $v -Reason 'session-end' -Agent codex
        Set-BeyinQueueBaslatma -File $eski.File -Sayi 1 -Ts $eski.Ts | Should Be $false
        $yeni = @(Get-BeyinQueue -Paths $tp)[0]
        $yeni.Reason | Should Be 'session-end'; $yeni.Agent | Should Be 'codex'; $yeni.Baslatma | Should Be 0
        # Sayac yazimi ile ayni anda gelen istek: sayac kaydin kendisine dokunmaz.
        $once = [IO.File]::ReadAllText($yeni.File)
        Set-BeyinQueueBaslatma -File $yeni.File -Sayi 2 -Ts $yeni.Ts | Should Be $true
        [IO.File]::ReadAllText($yeni.File) | Should Be $once
        @(Get-BeyinQueue -Paths $tp)[0].Baslatma | Should Be 2
        Start-Sleep -Milliseconds 20
        $null = Add-BeyinQueue -Paths $tp -TranscriptPath $tr -Cwd $v -Reason 'daha-yeni' -Agent claude
        @(Get-BeyinQueue -Paths $tp)[0].Baslatma | Should Be 0
        Remove-BeyinQueueItem -File $yeni.File
        @(Get-ChildItem $tp.Queue -File).Count | Should Be 0
    }
    It 'okunamayan kuyruk kaydi silinmez, siradaki isi tikamaz' {
        $v = Join-Path $TestDrive 'kuyruk-bozuk'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.ScrState, $tp.Queue | Out-Null
        $kilitli = Join-Path $tp.Queue 'a-kilitli.json'; $bozuk = Join-Path $tp.Queue 'b-bozuk.json'; $eksik = Join-Path $tp.Queue 'c-eksik.json'
        [IO.File]::WriteAllText($kilitli, '{"transcript":"k"}', $enc); [IO.File]::WriteAllText($bozuk, '{yarim', $enc); [IO.File]::WriteAllText($eksik, '{}', $enc)
        foreach ($f in $kilitli, $bozuk, $eksik) { (Get-Item $f).LastWriteTime = (Get-Date).AddHours(-1) }
        $tr = Join-Path $v 'x.jsonl'; [IO.File]::WriteAllText($tr, 'x', $enc)
        $null = Add-BeyinQueue -Paths $tp -TranscriptPath $tr -Cwd $v -Reason 'session-end' -Agent claude
        $fs = [IO.File]::Open($kilitli, 'Open', 'ReadWrite', 'None')
        try { $j = @(Get-BeyinQueue -Paths $tp -Max 1); $null = Get-BeyinQueue -Paths $tp } finally { $fs.Dispose() }
        $j.Count | Should Be 1; $j[0].Transcript | Should Be $tr
        Test-Path -LiteralPath $kilitli | Should Be $true
        @(Get-ChildItem $tp.Queue -Filter 'b-bozuk.json.*.bozuk').Count | Should Be 1
        @(Get-ChildItem $tp.Queue -Filter 'c-eksik.json.*.bozuk').Count | Should Be 1
        @(Read-BeyinMakbuz -Paths $tp -Gun 1 | Where-Object { $_.outcome -eq 'KUYRUK_HATA' }).Count | Should Be 3
        [IO.File]::WriteAllText($bozuk, '{ikinci', $enc); $null = Get-BeyinQueue -Paths $tp
        @(Get-ChildItem $tp.Queue -Filter 'b-bozuk.json.*.bozuk').Count | Should Be 2
    }
    It 'uc denemede ozetlenemeyen oturum gorunur, onceki parcasi ozetlenmis olsa da' {
        $v = Join-Path $TestDrive 'vazgec'; $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.ScrState | Out-Null
        $tr = Join-Path $v 'x.jsonl'; [IO.File]::WriteAllText($tr, "a`nb`nc`n", $enc)
        Set-BeyinWatermark -Paths $tp -TranscriptPath $tr -Lines 1
        [IO.File]::AppendAllText($tr, "d`n", $enc)
        foreach ($i in 1..2) { Set-BeyinAttempt -Paths $tp -TranscriptPath $tr -Reason 'ozet-bicimi' }
        @(Get-BeyinVazgecilen -Paths $tp).Count | Should Be 0
        Set-BeyinAttempt -Paths $tp -TranscriptPath $tr -Reason 'ozet-bicimi'
        $l = @(Get-BeyinVazgecilen -Paths $tp); $l.Count | Should Be 1; $l[0].Yol | Should Be $tr; $l[0].Diskte | Should Be $true
        Move-Item -LiteralPath $tr -Destination "$tr.yok"; @(Get-BeyinVazgecilen -Paths $tp)[0].Diskte | Should Be $false
        Move-Item -LiteralPath "$tr.yok" -Destination $tr
        Set-BeyinWatermark -Paths $tp -TranscriptPath $tr -Lines 4
        @(Get-BeyinVazgecilen -Paths $tp).Count | Should Be 0
    }
    It 'rapor kilidi projede kalmaz, paralel yazanlar rapor kaybetmez' {
        $pr = Join-Path $TestDrive 'rapor-proje'; New-Item -ItemType Directory -Force -Path $pr | Out-Null
        $lib = Join-Path $here '..\hooks\lib.ps1'
        $isler = @(foreach ($i in 1..3) { Start-Job -ArgumentList $lib, $pr, $i -ScriptBlock { param($l, $k, $n) . $l; foreach ($j in 1..5) { $null = Write-BeyinProjectReport -Project $k -Task "is-$n-$j" -Text "Outcome: tamam $n $j" } } })
        $null = $isler | Wait-Job -Timeout 90; $hata = @($isler | ForEach-Object { $_.ChildJobs[0].Error }); $isler | Remove-Job -Force
        $hata.Count | Should Be 0
        $kok = Get-BeyinReportRoot -Project $pr
        @(Get-BeyinProjectReports -Project $pr).Count | Should Be 15
        @(Get-Content (Join-Path $kok 'index.md') | Where-Object { $_ -match '^- \[' }).Count | Should Be 15
        Test-Path -LiteralPath (Join-Path $kok 'reports.lock') | Should Be $false
    }
    It 'uzun turun hem basi hem sonu ozetleyiciye gider, tavan asilmaz' {
        $m = 'BASISARETI ' + ('dolgu kelime ' * 400) + ' SONISARETI'
        $s = Limit-BeyinTurnText -Text $m -Max 1500
        $s | Should Match 'BASISARETI'; $s | Should Match 'SONISARETI'
        ($s.Length -le 1540) | Should Be $true
        Limit-BeyinTurnText -Text 'kisa' -Max 1500 | Should Be 'kisa'
        $tr = Join-Path $TestDrive 'uzun.jsonl'
        [IO.File]::WriteAllText($tr, ((@{ type = 'user'; message = @{ role = 'user'; content = $m } } | ConvertTo-Json -Compress) + "`n"), $enc)
        ((Read-BeyinTranscript -Path $tr -FromLine 0).Turns -join "`n") | Should Match 'SONISARETI'
    }
    It 'private bolum kesimi assa da modele gitmez' {
        $d = 'acik kelime ' * 120; $g = 'GIZLISOZ ' * 200
        $ac = '<private>'; $kap = '</private>'
        foreach ($m in @(
            ($d + $ac + $g + $kap + ' acik son'),            # ortada acilir, sonda kapanir
            ($ac + $g + $kap + $d + $d),                     # basta acilir, ortada kapanir
            ($d + $ac + $g + $kap + $d + $d),                # tamami ortada
            ($d + $ac + $g))) {                              # hic kapanmaz
            $s = Limit-BeyinTurnText -Text $m -Max 1500
            (Remove-BeyinPrivate -Text $s).Text | Should Not Match 'GIZLISOZ'
        }
        # Kapanmamis etiket sonraki turu da kapsamaya devam eder.
        $birlesik = (Limit-BeyinTurnText -Text ($d + $d + $ac + $g) -Max 1500) + "`n`nUSER: SONRAKITUR"
        (Remove-BeyinPrivate -Text $birlesik).Text | Should Not Match 'SONRAKITUR'
    }
    It 'kesim noktasindaki anahtarin kuyrugu ozete sizmaz' {
        $gizli = 'sk-' + 'ant-api03-' + ('Ab3dE9xY' * 12)
        # Anahtar, kesilen orta bolumden son parcaya tasar.
        $m = ('dolgu kelime ' * 300) + $gizli + ' ' + ('x y ' * 110)
        $s = Limit-BeyinTurnText -Text $m -Max 1500
        $s | Should Not Match 'Ab3dE9xYAb3dE9xY'
        $pem = ('dolgu kelime ' * 200) + '-----BEGIN ' + "PRIVATE KEY-----`n" + (('QWxhZGRpbjpvcGVu' * 4 + "`n") * 30) + '-----END ' + 'PRIVATE KEY-----'
        Limit-BeyinTurnText -Text $pem -Max 1500 | Should Not Match 'QWxhZGRpbjpvcGVuQWxhZGRpbjpvcGVu'
        $sonsuz = ('dolgu kelime ' * 200) + '-----BEGIN ' + "PRIVATE KEY-----`n" + (('QWxhZGRpbjpvcGVu' * 4 + "`n") * 30)
        Limit-BeyinTurnText -Text $sonsuz -Max 1500 | Should Not Match 'QWxhZGRpbjpvcGVuQWxhZGRpbjpvcGVu'
        # Yalniz baslik sozu gecen mesaj kesilmez.
        $soz = ('dolgu kelime ' * 200) + '-----BEGIN ' + 'PRIVATE KEY----- basligi ne demek? ' + ('dolgu kelime ' * 100) + 'SONISTEK'
        Limit-BeyinTurnText -Text $soz -Max 1500 | Should Match 'SONISTEK'
        # Kuyruk bosluksuzsa yalniz bas kalir; o da maskeli metinden gelir.
        $bag = 'postgres://kullanici:' + 'Zx9Kq7' + 'Wv3Tn5Rb8' + '@sunucu.ornek.com:5432/vt'
        $m = ('dolgu ' * 245) + $bag + ' ' + ('orta ' * 100) + ('Q' * 600)
        Protect-BeyinSecrets -Text $m | ForEach-Object { $_.Text } | Should Not Match 'Zx9Kq7'
        ($m.IndexOf($bag) -lt 1500 -and ($m.IndexOf($bag) + $bag.Length) -gt 1500) | Should Be $true
        Limit-BeyinTurnText -Text $m -Max 1500 | Should Not Match 'Zx9'
        # Blok ilk parcada aciliyorsa da govdesi gitmez.
        $erken = 'giris ' + $sonsuz.Substring($sonsuz.IndexOf('-----BEGIN'))
        Limit-BeyinTurnText -Text $erken -Max 1500 | Should Not Match 'QWxhZGRpbjpvcGVuQWxhZGRpbjpvcGVu'
    }
}

Describe 'veri kaybi: kavram notu guncelleme' {
    $v = Join-Path $TestDrive 'kavram'; $kp = Get-BeyinPaths -Vault $v
    $dizin = Join-Path $kp.Compiled 'concepts'
    New-Item -ItemType Directory -Force -Path $dizin, $kp.ScrState, $kp.Daylogs | Out-Null
    $Vault = $v
    $null = Write-BeyinKavramNotu -Paths $kp -Name 'ornek-not.md' -Title 'Ornek' -Body ('Mevcut govde yeterince uzun bir aciklama tasir. ' * 5) -SourceRefs @('engine:compile.ps1')
    $ortak = @{ Paths = $kp; ConceptDir = $dizin; Name = 'ornek-not.md'; Today = '2026-01-03'; DaylogDays = @('2026-01-02') }
    It 'ayni gunun ikinci araligi yeni bilgi getirirse atilmaz; ayni aralik iki kez islenmez' {
        $a = 'Postgres baglanti havuzu tukenince istekler otuz saniye bekleyip zaman asimina ugradi; havuz siniri yirmiye cikarildi ve sorun kapandi.'
        $b = 'Godot sahnesinde kamera golgesi titriyordu; golge haritasi cozunurlugu artirilip yanlilik degeri dusurulunce goruntu duzeldi.'
        (Update-CompileKavramNotu @ortak -Material $a -KaynakIz 'aaaa1111').Kod | Should Be 'OK'
        (Update-CompileKavramNotu @ortak -Material $b -KaynakIz 'bbbb2222').Kod | Should Be 'OK'
        (Update-CompileKavramNotu @ortak -Material 'Ayni kanitin baska kelimelerle anlatilmis hali: tamamen farkli sozcukler secilerek yeniden kuruldu ve uzatildi.' -KaynakIz 'bbbb2222').Kod | Should Be 'IDEMPOTENT'
        [IO.File]::ReadAllText((Join-Path $dizin 'ornek-not.md')) | Should Match 'Godot sahnesinde kamera'
    }
    It 'yazilamayan not ayri sayilir ve gun kapisi buna bakar' {
        $cikti = "<<<GUNCELLE: ornek-not.md>>>`nKilitli dosyaya yazilamayan ama gercekten yeni olan uzunca bir malzeme burada yer alir ve kaybolmamalidir.`n<<<END>>>"
        $yol = Join-Path $dizin 'ornek-not.md'
        $h = [IO.File]::Open($yol, 'Open', 'Read', 'Read')
        try { $u = Invoke-CompileCiktiUygula -Out $cikti -Paths $kp -Vault $v -ConceptDir $dizin -ExistingNames @('ornek-not.md') -DaylogNames @('2026-01-09') -Today '2026-01-10' } finally { $h.Dispose() }
        $u.YazimHatasi | Should Be 1
        [IO.File]::ReadAllText((Join-Path $here 'compile.ps1')) | Should Match 'if \(\[int\]\$uygula\.YazimHatasi -gt 0\)'
    }
}

Describe 'veri kaybi: ozetleyici' {
    $v = Join-Path $TestDrive 'flush'; $fh = Join-Path $v 'motor\hooks'
    New-Item -ItemType Directory -Force -Path $fh, (Join-Path $v '85-daylogs'), (Join-Path $v 'motor\scripts\.state') | Out-Null
    foreach ($x in 'lib-hizli.ps1', 'gizli-desenler.json') { Copy-Item (Join-Path $here "..\hooks\$x") $fh }
    $l = [IO.File]::ReadAllText((Join-Path $here '..\hooks\lib.ps1')).Replace('function Invoke-BeyinModel {', 'function UnusedModel {')
    $l += @'

function Test-BeyinDevirsizKonum { return $false }
function Add-BeyinDevir { return @{ Ok = $false } }
function Invoke-BeyinModel {
    param($Prompt,$Paths,$Model,$TimeoutSeconds,[switch]$OlcJson)
    [IO.File]::WriteAllText((Join-Path $Paths.ScrState 'istem.txt'), [string]$Prompt)
    if (Test-Path (Join-Path $Paths.ScrState 'ag')) { return @{ Ok = $false; Backend = 'fixture'; Reason = 'cikis-kodu'; ExitCode = 1; Err = 'getaddrinfo ENOTFOUND api.example.invalid'; Out = '' } }
    return @{ Ok = $true; Backend = 'fixture'; Out = ('**Ne konusuldu:** Ozet yazma zinciri denetlendi. ' * 8) }
}
'@
    [IO.File]::WriteAllText((Join-Path $fh 'lib.ps1'), $l, (New-Object Text.UTF8Encoding($true)))
    $st = Join-Path $v 'motor\scripts\.state'
    function Yaz($yol, $onek, $n, $tekrar) {
        $s = 1..$n | ForEach-Object { @{ type = $(if ($_ % 2) { 'user' } else { 'assistant' }); message = @{ role = $(if ($_ % 2) { 'user' } else { 'assistant' }); content = ("$onek$_ " + ('olcum satiri ' * $tekrar)) } } | ConvertTo-Json -Compress }
        [IO.File]::WriteAllText($yol, (($s -join "`n") + "`n"), $enc)
    }
    function Kos($tr) { "$(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $v -TranscriptPath $tr -ProjectPath $v -Agent claude)" }
    It 'ag kesintisi deneme tavanina sayilmaz, is kuyrukta kalir' {
        $tr = Join-Path $v 'ag.jsonl'; Yaz $tr 'AG' 10 12
        Set-Content (Join-Path $st 'ag') '1'
        try { foreach ($n in 1..4) { Kos $tr | Should Match 'FLUSH_HATA' } } finally { Remove-Item (Join-Path $st 'ag') }
        @(Get-ChildItem (Join-Path $st 'queue') -Filter '*.json').Count | Should Be 1
        # Hizmet alinmayan cagri gunluk butceyi tuketmez.
        [int](Get-Content (Join-Path $st 'budget-*.txt') | Select-Object -First 1) | Should Be 0
    }
    It 'kuculen transkript ilk satirindan okunur' {
        $tr = Join-Path $v 'kucul.jsonl'; Yaz $tr 'ESKI' 10 60
        Kos $tr | Should Match 'FLUSH_OK'
        Yaz $tr 'YENI' 16 6
        Kos $tr | Should Match 'FLUSH_OK'
        [IO.File]::ReadAllText((Join-Path $st 'istem.txt')) | Should Match 'YENI1 '
    }
}

Describe 'veri kaybi: gecmis importu ve arsiv' {
    BeforeAll {
        # Sahte vault: gercek lib yuklenir, model cagrisi taklit edilir (canli CLI cagrilmaz).
        function script:Yeni-SahteVault([string]$Ad) {
            $v = Join-Path $TestDrive $Ad
            New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks') | Out-Null
            $govde = @(
                ". '$(Join-Path $PSScriptRoot '..\hooks\lib.ps1')'",
                "function Get-BeyinModelBackend { 'claude' }",
                "function Invoke-BeyinModel { param(`$Prompt, `$Paths, `$Model, `$TimeoutSeconds) @{ Ok = `$true; Out = '**Ne konusuldu:** deneme' } }") -join "`r`n"
            [IO.File]::WriteAllText((Join-Path $v 'motor\hooks\lib.ps1'), $govde, (New-Object Text.UTF8Encoding($true)))
            return $v
        }
        function script:Kos-Betik([string]$V, [string]$Betik, [string[]]$Ek) {
            $eski = $env:USERPROFILE, $env:BEYIN_VAULT
            try {
                $env:USERPROFILE = Join-Path $V 'ev'; $env:BEYIN_VAULT = $V
                # Profil altinda AppData yoksa PowerShell modul onbellegini calisma dizinine yazar.
                New-Item -ItemType Directory -Force -Path (Join-Path $env:USERPROFILE 'AppData\Local') | Out-Null
                $c = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $Betik) -Vault $V @Ek)
                @{ Kod = $LASTEXITCODE; Metin = ($c -join "`n") }
            } finally { $env:USERPROFILE = $eski[0]; $env:BEYIN_VAULT = $eski[1] }
        }
    }
    It 'sinirda kalani bildirir; tekrar -Uygula kaldigi yerden surer' {
        $v = Yeni-SahteVault 'import'
        $liste = @(1..3 | ForEach-Object { @{ title = "konu$_"; created_at = '2026-01-02T10:00:00Z'; messages = @(@{ role = 'user'; content = ("kelime$_ " * 60) }) } })
        $dosya = Join-Path $v 'disa.json'
        [IO.File]::WriteAllText($dosya, (ConvertTo-Json -InputObject $liste -Depth 6))
        $arg = @('-Dosya', $dosya, '-Kaynak', 'generic', '-EnFazla', '2', '-Uygula')
        $r1 = Kos-Betik $v 'gecmis-import.ps1' $arg
        $r1.Metin | Should Match 'Kalan\s*: 1 konusma'
        $null = Kos-Betik $v 'gecmis-import.ps1' $arg
        $null = Kos-Betik $v 'gecmis-import.ps1' $arg
        $log = Get-ChildItem -LiteralPath $v -Recurse -Filter '2026-01-02.md' | Select-Object -First 1
        $basliklar = @([regex]::Matches([IO.File]::ReadAllText($log.FullName), '### Import: (konu\d)') | ForEach-Object { $_.Groups[1].Value })
        (($basliklar | Sort-Object) -join ',') | Should Be 'konu1,konu2,konu3'
    }
    It 'arsive tasima duserse arsivle sifirdan farkli cikar' {
        $v = Yeni-SahteVault 'arsiv'
        $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $tp.Daylogs, $tp.ScrState | Out-Null
        $f = Join-Path $tp.Daylogs '2020-01-01.md'
        [IO.File]::WriteAllText($f, ('blok ' * 100))
        Add-BeyinSeenDaylogs -Paths $tp -Names @('2020-01-01.md') -Boylar @{ '2020-01-01.md' = (Get-Item -LiteralPath $f).Length }
        $kilit = [IO.File]::Open($f, 'Open', 'Read', 'Read')
        try { $r = Kos-Betik $v 'arsivle.ps1' @('-Uygula') } finally { $kilit.Close() }
        $r.Metin | Should Match 'HATA: 2020-01-01\.md'
        $r.Kod | Should Not Be 0
    }
}

Describe 'acilis kancasi isitma istegini beklemez' {
    It 'cevap vermeyen isitma sunucusu kanca ciktisini acik tutmaz' {
        # .NET Process.Start (UseShellExecute=false) kancanin stdout borusunu curl'e miras birakiyordu;
        # Claude Code boru kapanana kadar bekliyor (2026-12-25 olcumu: surec 1,1 sn, boru 9,7 sn).
        $din = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0); $din.Start()
        $isV = Join-Path $TestDrive 'isitma'
        $ps1 = Join-Path $TestDrive 'isit.ps1'
        $metin = @"
. '$(Join-Path $here '..\hooks\lib.ps1')'
function Test-BeyinVectorReady { return `$true }
`$script:BeyinOllamaUrl = 'http://127.0.0.1:$($din.LocalEndpoint.Port)'
`$ip = Get-BeyinPaths -Vault '$isV'
New-Item -ItemType Directory -Force -Path `$ip.ScrState | Out-Null
Start-BeyinEmbedWarmup -Paths `$ip
'bitti'
"@
        [IO.File]::WriteAllText($ps1, $metin, (New-Object Text.UTF8Encoding($true)))
        $psi = New-Object Diagnostics.ProcessStartInfo
        $psi.FileName = 'powershell.exe'; $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $ps1 + '"'
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true
        try {
            $pr = [Diagnostics.Process]::Start($psi)
            $oku = $pr.StandardOutput.ReadToEndAsync()
            $pr.WaitForExit(60000) | Should Be $true
            $oku.Wait(3000) | Should Be $true
            $oku.Result | Should Match 'bitti'
            # Istek gercekten gonderildi (isitma sessizce kapanmadi).
            $son = (Get-Date).AddSeconds(5); while (-not $din.Pending() -and (Get-Date) -lt $son) { Start-Sleep -Milliseconds 100 }
            $din.Pending() | Should Be $true
        } finally { if ($din.Pending()) { $din.AcceptTcpClient().Close() }; $din.Stop() }
    }
}

Describe 'veri kaybi: kilitli dosyada sessiz basari yok' {
    function New-KilitVault([string]$Ad) {
        $v = Join-Path $TestDrive $Ad
        New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts\.state\handoff'), (Join-Path $v '80-memory\arsiv'), (Join-Path $v '85-daylogs') | Out-Null
        Copy-Item (Join-Path $here '..\hooks\*.ps1'), (Join-Path $here '..\hooks\*.json') (Join-Path $v 'motor\hooks')
        return $v
    }
    It 'kirp: arsiv yazilamiyorsa kaynak bayt olarak ayni kalir ve hata doner' {
        $v = New-KilitVault 'kirp'
        $cc = Join-Path $v '80-memory\current-context.md'; $ar = Join-Path $v '80-memory\arsiv\current-context-arsiv.md'
        [IO.File]::WriteAllText($cc, "# Durum`n`n## 2020-01-02 eski bolum`n`nKAYBOLMASIN-1`n`n## $((Get-Date).ToString('yyyy-MM-dd')) yeni bolum`n`nguncel`n", $enc)
        [IO.File]::WriteAllText($ar, "# arsiv`n", $enc)
        $once = [IO.File]::ReadAllText($cc)
        $fs = [IO.File]::Open($ar, 'Open', 'ReadWrite', 'None')
        try { $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'kirp.ps1') -Vault $v -Uygula | Out-String); $kod = $LASTEXITCODE } finally { $fs.Dispose() }
        [IO.File]::ReadAllText($cc) | Should Be $once
        $kod | Should Be 1
        $o | Should Not Match 'UYGULANDI'
        $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'kirp.ps1') -Vault $v -Uygula
        $LASTEXITCODE | Should Be 0
        [IO.File]::ReadAllText($ar) | Should Match 'KAYBOLMASIN-1'
        [IO.File]::ReadAllText($cc) | Should Not Match 'KAYBOLMASIN-1'
    }
    It 'yol-temizle: yazilamayan dosya temizlendi sayilmaz; kilit kalkinca temizlenir' {
        $v = New-KilitVault 'yol'
        $f = Join-Path $v '85-daylogs\2020-01-02.md'
        [IO.File]::WriteAllText($f, ("# gun`n`n" + (Join-Path $env:USERPROFILE 'Desktop\proje\a.txt') + "`n"), $enc)
        $once = [IO.File]::ReadAllText($f)
        $fs = [IO.File]::Open($f, 'Open', 'Read', 'Read')
        try { $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'yol-temizle.ps1') -Vault $v -Uygula | Out-String) } finally { $fs.Dispose() }
        $o | Should Match 'yazilamadi'
        $o | Should Match 'Sonuc: 0 dosyada'
        [IO.File]::ReadAllText($f) | Should Be $once
        $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'yol-temizle.ps1') -Vault $v -Uygula | Out-String)
        $o | Should Match 'Sonuc: 1 dosyada'
        [IO.File]::ReadAllText($f) | Should Not Be $once
    }
    It 'aktar dinle: art arda gelen bes aktarimin besi de bildirilir' {
        $v = New-KilitVault 'dinle'; $h = Join-Path $v 'motor\scripts\.state\handoff'; $cikti = Join-Path $v 'o.txt'
        $pr = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $here 'aktar-dinle.ps1')`"", '-Vault', "`"$v`"", '-Kime', 'claude', '-Sure', '9') -RedirectStandardOutput $cikti -WindowStyle Hidden -PassThru
        try {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            while ($sw.Elapsed.TotalSeconds -lt 20 -and -not ((Test-Path $cikti) -and (Get-Content $cikti -Raw) -match 'dinleniyor')) { Start-Sleep -Milliseconds 100 }
            foreach ($i in 1..5) { [IO.File]::WriteAllText((Join-Path $h "k$i.json"), (@{ id = "k$i"; to = 'claude'; status = 'acik'; kind = 'soru'; question = "s$i"; from = @{ agent = 'codex' } } | ConvertTo-Json -Compress), $enc) }
            $null = $pr.WaitForExit(30000)
        } finally { if (-not $pr.HasExited) { $pr.Kill() } }
        @(Get-Content $cikti | Where-Object { $_ -match '^AKTAR k\d' }).Count | Should Be 5
    }
}

Describe 'veri kaybi: not guncellenirken ustveri korunur' {
    $v = Join-Path $TestDrive 'ustveri'; $tp = Get-BeyinPaths -Vault $v
    $cd = Join-Path $tp.Compiled 'concepts'; New-Item -ItemType Directory -Force -Path $cd, $tp.ScrState | Out-Null
    $fm = "---`nbrain_schema: `"codex-chef.brain-note.v1`"`nid: `"11111111-1111-4111-8111-111111111111`"`ntype: `"knowledge`"`ntitle: `"T`"`nproject_id: `"ozel-proje`"`nstatus: `"superseded`"`nprivacy: `"private`"`nconfidence: `"confirmed`"`nretention: `"permanent`"`ncreated: `"2026-01-01T00:00:00Z`"`nupdated: `"2026-01-01T00:00:00Z`"`nsource_refs: [`"vault:x`"]`ntags: [`"a`"]`ngenerated_by: `"elle`"`ninvalid_at: `"2026-02-02`"`nekler:`n  - bir`n  - iki`n---`n`n"
    $govde = 'Eski govde metni burada duruyor ve yeterince uzun.'
    It 'status, privacy, retention, proje ve sablon disi alanlar kalir; ikinci yazim alan cogaltmaz' {
        [IO.File]::WriteAllText((Join-Path $cd 'n.md'), ($fm + $govde + "`n"), $enc)
        foreach ($i in 1..2) { (Write-BeyinKavramNotu -Paths $tp -Name 'n.md' -Title 'T' -Body ($govde + " ek $i") -Guncelle -GuvenKoru).Ok | Should Be $true }
        $s = [IO.File]::ReadAllText((Join-Path $cd 'n.md'))
        foreach ($x in 'project_id: "ozel-proje"', 'status: "superseded"', 'privacy: "private"', 'confidence: "confirmed"', 'retention: "permanent"', 'generated_by: "elle"', 'invalid_at: "2026-02-02"', "ekler:`n  - bir`n  - iki") {
            ([regex]::Matches($s, [regex]::Escape($x))).Count | Should Be 1
        }
        $s | Should Match 'ek 2'
        $s | Should Not Match 'updated: "2026-01-01'
    }
    It 'model metni ekleyen guncelleme guveni sifirlar, digerlerini korur' {
        [IO.File]::WriteAllText((Join-Path $cd 'm.md'), ($fm + $govde + "`n"), $enc)
        $null = Write-BeyinKavramNotu -Paths $tp -Name 'm.md' -Title 'T' -Body ($govde + ' model') -Guncelle
        $s = [IO.File]::ReadAllText((Join-Path $cd 'm.md'))
        $s | Should Match 'confidence: "unverified"'
        $s | Should Match 'privacy: "private"'
    }
    It "'---' ile baslayan elle yazilmis not ezilmez" {
        $el = "---`nelle yazdigim onemli giris`n---`n`n" + $govde + "`n"
        [IO.File]::WriteAllText((Join-Path $cd 'e.md'), $el, $enc)
        (Write-BeyinKavramNotu -Paths $tp -Name 'e.md' -Title 'E' -Body ($govde + ' ek') -Guncelle).Ok | Should Be $false
        [IO.File]::ReadAllText((Join-Path $cd 'e.md')) | Should Be $el
    }
    It 'cok satirli source_refs ya da tags tasiyan not ezilmez' {
        foreach ($ln in 'source_refs: ["vault:x"]', 'tags: ["a"]') {
            $blok = $fm.Replace($ln, (($ln -split ':')[0] + ":`n  - `"bir`"`n  - `"iki`"")) + $govde + "`n"
            [IO.File]::WriteAllText((Join-Path $cd 'b.md'), $blok, $enc)
            (Write-BeyinKavramNotu -Paths $tp -Name 'b.md' -Title 'B' -Body ($govde + ' ek') -Guncelle).Ok | Should Be $false
            [IO.File]::ReadAllText((Join-Path $cd 'b.md')) | Should Be $blok
        }
    }
    It 'sema-goc: yazilamayan dosya guncellendi sayilmaz' {
        $v2 = Join-Path $TestDrive 'sema'; New-Item -ItemType Directory -Force -Path (Join-Path $v2 'motor\hooks'), (Join-Path $v2 'motor\scripts\.state'), (Join-Path $v2 '85-daylogs') | Out-Null
        Copy-Item (Join-Path $here '..\hooks\*.ps1'), (Join-Path $here '..\hooks\*.json') (Join-Path $v2 'motor\hooks')
        $f = Join-Path $v2 '85-daylogs\2020-01-02.md'
        [IO.File]::WriteAllText($f, "---`ntitle: `"Gunluk`"`ntype: `"daylog`"`n---`n`n# gun`n`nmetin`n", $enc); $once = [IO.File]::ReadAllText($f)
        $fs = [IO.File]::Open($f, 'Open', 'Read', 'Read')
        try { $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'sema-goc.ps1') -Vault $v2 -Uygula | Out-String) } finally { $fs.Dispose() }
        [IO.File]::ReadAllText($f) | Should Be $once
        $o | Should Match 'YAZILAMADI'
        $o | Should Match '(?m)^0 dosya guncellendi'
    }
}
