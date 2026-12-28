# arka-betik-1612.Tests.ps1 - arka plan betiklerinde kayip/tekrar/sessiz hata duzeltmeleri.
# Sentetik kasa; model yerine sahte yanit. Gercek model CAGRILMAZ.
$here = $PSScriptRoot
$u = New-Object System.Text.UTF8Encoding($false)
$script:eskiKasa = $env:BEYIN_VAULT; $script:eskiEv = $env:USERPROFILE; $script:eskiCfg = $env:CLAUDE_CONFIG_DIR; $script:eskiCdx = $env:CODEX_HOME

function New-AbKasa {
    $v = Join-Path $TestDrive ([guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path (Join-Path $v '85-daylogs'), (Join-Path $v '86-compiled\concepts'), (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts\.state'), (Join-Path $v 'ev\AppData\Local') | Out-Null
    Copy-Item (Join-Path $here '..\hooks\*') (Join-Path $v 'motor\hooks') -Include '*.ps1', '*.json', '*.mjs'
    Copy-Item (Join-Path $here '*') (Join-Path $v 'motor\scripts') -Include '*.ps1', '*.json', '*.mjs'
    [IO.File]::AppendAllText((Join-Path $v 'motor\hooks\lib.ps1'), @'

function Invoke-BeyinModel {
    param($Prompt, $Paths, $Model, $TimeoutSeconds, [switch]$OlcJson)
    [IO.File]::AppendAllText((Join-Path $Paths.Vault 'cagri.txt'), "x`n")
    [IO.File]::WriteAllText((Join-Path $Paths.Vault 'istem.txt'), $Prompt)
    $h = Join-Path $Paths.Vault 'hata.txt'
    if (Test-Path -LiteralPath $h) { return @{ Ok = $false; Out = [IO.File]::ReadAllText($h); Err = ''; ExitCode = 1; Backend = 'claude'; Reason = 'cikis-kodu'; Usage = $null } }
    return @{ Ok = $true; Out = [IO.File]::ReadAllText((Join-Path $Paths.Vault 'yanit.txt'), [Text.Encoding]::UTF8); Err = ''; ExitCode = 0; Backend = 'claude'; Reason = ''; Usage = $null }
}
function Start-BeyinScript { return $false }
function Invoke-BeyinOllamaJson { return (ConvertFrom-Json ('{"models":[{"name":"' + $script:BeyinEmbedModel + '"}]}')) }
function Invoke-BeyinOllamaEmbed { return @{ Ok = $false } }
'@, $u)
    return $v
}
function Set-AbDosya([string]$V, [string]$Yol, [string]$Metin) {
    $f = Join-Path $V $Yol
    New-Item -ItemType Directory -Force -Path (Split-Path $f -Parent) | Out-Null
    [IO.File]::WriteAllText($f, $Metin, $u)
}
function Get-AbDosya([string]$V, [string]$Yol) { $f = Join-Path $V $Yol; if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllText($f) } else { '' } }
function Get-AbCagri([string]$V) { $f = Join-Path $V 'cagri.txt'; if (Test-Path -LiteralPath $f) { @([IO.File]::ReadAllLines($f)).Count } else { 0 } }
function Add-AbBlok([string]$V, [string]$Gun, [string]$Etiket, [string]$Meta = '') {
    $f = Join-Path $V "85-daylogs\$Gun.md"
    $bas = if (Test-Path -LiteralPath $f) { "`n" } else { "# Gunluk Log $Gun`n`n" }
    [IO.File]::AppendAllText($f, ($bas + "### Oturum 10:00 - demo [claude/session-end]`n`najan: **claude**$Meta`n" + ("$Etiket derleme sistemi ve yeniden deneme davranisi hakkinda bir satir. " * 8) + "`n"), $u)
}
function Start-AbBetik([string]$V, [string]$Ad, [string[]]$Ek = @()) {
    $env:BEYIN_VAULT = $V; $env:USERPROFILE = Join-Path $V 'ev'
    try {
        $c = @(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $V "motor\scripts\$Ad.ps1") -Vault $V @Ek 2>&1)
        return @{ Kod = $LASTEXITCODE; Metin = ($c | Out-String) }
    } finally { $env:BEYIN_VAULT = $script:eskiKasa; $env:USERPROFILE = $script:eskiEv }
}
function New-AbNot([string]$V, [string]$Slug, [string]$Govde) {
    Set-AbDosya $V "86-compiled\concepts\$Slug.md" "---`nbrain_schema: `"codex-chef.brain-note.v1`"`nid: `"brn_$Slug`"`ntype: `"knowledge`"`ntitle: `"$Slug`"`nstatus: `"active`"`nretention: `"review-90d`"`ncreated: `"2026-01-01T00:00:00Z`"`nupdated: `"2026-01-01T00:00:00Z`"`nsource_refs: [`"x`"]`ntags: []`n---`n`n$Govde`n"
}
function New-AbImport([string]$V, [string]$Etiket, [string]$Tarih, [int]$Adet = 1) {
    $liste = @(1..$Adet | ForEach-Object { @{ title = "$Etiket$_"; created_at = "$($Tarih)T12:00:00Z"; messages = @(@{ role = 'user'; content = ("$Etiket$_ kelime " * 40) }) } })
    Set-AbDosya $V 'disa.json' (ConvertTo-Json -InputObject $liste -Depth 6)
    return @('-Dosya', (Join-Path $V 'disa.json'), '-Kaynak', 'generic', '-Uygula')
}

Describe 'derleme: buyuyen gun, tavan ve birlesim' {
    It '1 - final gun buyuyunce yalniz eklenen bloklar gider' {
        $v = New-AbKasa; Add-AbBlok $v '2026-12-01' 'ILK-BLOK'
        Set-AbDosya $v 'yanit.txt' "<<<FILE: derleme-denemesi.md>>>`n# Derleme denemesi`nOZET: d`n`nDerleme sistemi basarisiz adimi iki kez yeniden dener.`n<<<END>>>`n"
        $null = Start-AbBetik $v 'compile'
        Add-AbBlok $v '2026-12-01' 'SONRADAN-EKLENEN'
        $null = Start-AbBetik $v 'compile'
        $istem = Get-AbDosya $v 'istem.txt'
        $istem | Should Match 'SONRADAN-EKLENEN'
        $istem | Should Match '===== 2026-12-01 ====='
        $istem | Should Not Match 'ILK-BLOK'
    }
    It '2 - tavana takilan blok gunu bekletir, yazilan ikinci kez yazilmaz' {
        $v = New-AbKasa; Add-AbBlok $v '2026-12-01' 'GUN'
        Set-AbDosya $v 'yanit.txt' ("<<<FILE: kuyruk-sirasi.md>>>`n# Kuyruk sirasi`nOZET: a`n`nKuyruk isleri gelis sirasina gore tuketilir ve eskiyen is dusurulur.`n<<<END>>>`n" +
            "<<<FILE: renk-paleti.md>>>`n# Renk paleti`nOZET: b`n`nArayuzde koyu zemin uzerinde yuksek karsitlik saglayan tonlar secilir.`n<<<END>>>`n")
        $null = Start-AbBetik $v 'compile' @('-MaxNewConcepts', '1')
        Get-AbDosya $v 'motor\scripts\.state\compiled_daylogs.txt' | Should Not Match '\|final'
        $null = Start-AbBetik $v 'compile' @('-MaxNewConcepts', '1')
        Get-AbDosya $v '86-compiled\concepts\renk-paleti.md' | Should Match 'yuksek karsitlik'
        Get-AbDosya $v '86-compiled\concepts\kuyruk-sirasi.md' | Should Not Match '## Guncelleme'
        Get-AbDosya $v 'motor\scripts\.state\compiled_daylogs.txt' | Should Match '2026-12-01\.md\|final'
    }
    It '2 - yeniden denemede bekleyen blok gelmezse gun kapanmaz (yineleme, COMPILE_BOS ya da baska not)' {
        $v = New-AbKasa; Add-AbBlok $v '2026-12-01' 'GUN'
        $a = "<<<FILE: kuyruk-sirasi.md>>>`n# Kuyruk sirasi`nOZET: a`n`nKuyruk isleri gelis sirasina gore tuketilir ve eskiyen is dusurulur.`n<<<END>>>`n"
        Set-AbDosya $v 'yanit.txt' ($a + "<<<FILE: renk-paleti.md>>>`n# Renk paleti`nOZET: b`n`nArayuzde koyu zemin uzerinde yuksek karsitlik saglayan tonlar secilir.`n<<<END>>>`n")
        $null = Start-AbBetik $v 'compile' @('-MaxNewConcepts', '1')
        $c = "<<<FILE: yazi-boyutu.md>>>`n# Yazi boyutu`nOZET: c`n`nGovde metni on alti punto, basliklar oransal buyur.`n<<<END>>>`n"
        foreach ($yanit in $a, "COMPILE_BOS`n", $c) {
            Set-AbDosya $v 'yanit.txt' $yanit
            $null = Start-AbBetik $v 'compile' @('-MaxNewConcepts', '1')
            Get-AbDosya $v 'motor\scripts\.state\compiled_daylogs.txt' | Should Not Match '\|final'
        }
    }
    It '3 - ayni nota birlesen iki blok 1500de kesilmez' {
        $v = New-AbKasa; Add-AbBlok $v '2026-12-01' 'GUN'
        New-AbNot $v 'yeniden-deneme' "# Yeniden deneme`n`nDerleme bir kez yeniden denenir."
        $a = (1..25 | ForEach-Object { "Birinci gozlem satiri $_ dagitim adimini anlatir ve ayrinti verir." }) -join "`n"
        $b = (1..18 | ForEach-Object { "Ikinci gozlem satiri $_ kuyruk davranisini anlatir ve ayrinti verir." }) -join "`n"
        Set-AbDosya $v 'yanit.txt' "<<<GUNCELLE: yeniden-deneme.md>>>`n$a`nBIRINCI-SON`n<<<END>>>`n<<<GUNCELLE: yeniden-deneme.md>>>`n$b`nIKINCI-SON`n<<<END>>>`n"
        $null = Start-AbBetik $v 'compile'
        $t = Get-AbDosya $v '86-compiled\concepts\yeniden-deneme.md'
        $t | Should Match 'IKINCI-SON'
    }
    It '9 - butce yuzunden kosmayan derleme iz birakir, cikis kodu 0 kalir' {
        $v = New-AbKasa; Add-AbBlok $v '2026-12-01' 'GUN'
        Set-AbDosya $v ('motor\scripts\.state\budget-' + (Get-Date).ToString('yyyy-MM-dd') + '.txt') '5000'
        $r = Start-AbBetik $v 'compile'
        $r.Metin | Should Match 'COMPILE_BUTCE'
        $r.Kod | Should Be 0
        Get-AbDosya $v 'motor\scripts\.state\derleme-atlandi.txt' | Should Match 'COMPILE_BUTCE'
    }
}

Describe 'telafi: kosmayan derleme basari sayilmaz' {
    It '9 - telafi_son bitti yazmaz, sonraki acilista yeniden dener' {
        $v = New-AbKasa; $ci = [Globalization.CultureInfo]::InvariantCulture
        Set-AbDosya $v 'durum.json' (@{ lastRunTime = (Get-Date).AddHours(-40).ToString('o', $ci); lastTaskResult = 0; nextRunTime = (Get-Date).AddHours(15).ToString('o', $ci); geceKosuyor = $false } | ConvertTo-Json)
        Set-AbDosya $v 'zincir.ps1' "param([string]`$Vault, [string]`$Komut, [string[]]`$Arg)`r`nif (`$Komut -eq 'derle') { Set-Content -LiteralPath (Join-Path `$Vault 'motor\scripts\.state\derleme-atlandi.txt') -Value 'COMPILE_BUTCE' }`r`nexit 0`r`n"
        $r = Start-AbBetik $v 'telafi' @('-Uygula', '-ZincirBetik', (Join-Path $v 'zincir.ps1'), '-DurumDosya', (Join-Path $v 'durum.json'))
        $r.Kod | Should Be 0
        $r.Metin | Should Match 'TELAFI_ERTELENDI'
        $j = Get-AbDosya $v 'motor\scripts\.state\telafi-son.json' | ConvertFrom-Json
        [string]$j.bitti | Should Be ''
        [string]$j.basarisiz | Should Be ''
        # Bir saat icinde yeniden acilan oturum zinciri bastan kosturmaz; sonra yeniden denenir.
        $a = @('-DurumDosya', (Join-Path $v 'durum.json'))
        (Start-AbBetik $v 'telafi' $a).Metin | Should Match 'gerekmiyor.*ertelendi'
        (Get-Item -LiteralPath (Join-Path $v 'motor\scripts\.state\telafi-son.json')).LastWriteTime = (Get-Date).AddMinutes(-61)
        (Start-AbBetik $v 'telafi' $a).Metin | Should Match 'GEREKLI'
    }
    It '9 - 0 ile biten ama kosmayan gece gorevi taze sayilmaz' {
        $v = New-AbKasa; $ci = [Globalization.CultureInfo]::InvariantCulture
        Set-AbDosya $v 'durum.json' (@{ lastRunTime = (Get-Date).AddMinutes(-10).ToString('o', $ci); lastTaskResult = 0; nextRunTime = (Get-Date).AddHours(15).ToString('o', $ci); geceKosuyor = $false } | ConvertTo-Json)
        Set-AbDosya $v 'motor\scripts\.state\derleme-atlandi.txt' 'COMPILE_BUTCE'
        $r = Start-AbBetik $v 'telafi' @('-DurumDosya', (Join-Path $v 'durum.json'))
        $r.Metin | Should Match 'GEREKLI'
    }
}

Describe 'gecmis toparlama ve ice aktarma kapilari' {
    AfterEach { $env:CLAUDE_CONFIG_DIR = $script:eskiCfg; $env:CODEX_HOME = $script:eskiCdx }

    function script:New-AbToparla([string]$Kod) {
        $v = New-AbKasa
        Set-AbDosya $v 'motor\scripts\flush.ps1' "param(`$TranscriptPath, `$Vault, `$Reason, `$Agent, `$ProjectPath)`r`nAdd-Content -LiteralPath (Join-Path `$Vault 'cagri.txt') -Value 'x'`r`n'$Kod'`r`n"
        foreach ($i in 1..2) {
            $satir = '{"type":"user","cwd":"C:\\proj\\demo","timestamp":"' + (Get-Date).AddHours(-3).ToUniversalTime().ToString('o') + '","message":{"role":"user","content":"' + ('soru ' * 40) + '"}}'
            $f = "cfg\projects\p1\0000000$i-aaaa-bbbb-cccc-000000000000.jsonl"
            Set-AbDosya $v $f (($satir + "`n") * 40)
            (Get-Item -LiteralPath (Join-Path $v $f)).LastWriteTime = (Get-Date).AddHours(-3)
        }
        # Gecici klasordeki dokum elenir; sahte kasada eleme kapatilir.
        [IO.File]::AppendAllText((Join-Path $v 'motor\hooks\lib.ps1'), "`r`nfunction Get-BeyinProjectFromTranscript { param(`$Path, `$Vault) return [pscustomobject]@{ Excluded = `$false; ExcludeReason = ''; ProjectLeaf = 'demo'; Cwd = 'C:\proj\demo' } }`r`n", $u)
        $env:CLAUDE_CONFIG_DIR = Join-Path $v 'cfg'; $env:CODEX_HOME = Join-Path $v 'cdx'
        return $v
    }
    It '4 - FLUSH_ERTELENDI hata sayilmaz ve dongu durur' {
        $v = New-AbToparla 'FLUSH_ERTELENDI'
        $r = Start-AbBetik $v 'gecmis-toparla' @('-Uygula')
        Get-AbCagri $v | Should Be 1
        $r.Kod | Should Be 0
    }
    It '4 - gercek hata sifirdan farkli cikar' {
        $v = New-AbToparla 'FLUSH_HATA_istisna'
        $r = Start-AbBetik $v 'gecmis-toparla' @('-Uygula')
        Get-AbCagri $v | Should Be 2
        $r.Kod | Should Be 3
    }
    It '5 - kota hatasinda ice aktarma durur ve ertelemeyi yazar' {
        $v = New-AbKasa; $arg = New-AbImport $v 'konu' '2026-01-02' 3
        Set-AbDosya $v 'hata.txt' "You've hit your weekly limit"
        $r = Start-AbBetik $v 'gecmis-import' $arg
        Get-AbCagri $v | Should Be 1
        $r.Kod | Should Be 3
        $null = Start-AbBetik $v 'gecmis-import' $arg
        Get-AbCagri $v | Should Be 1
    }
    It '5 - butce doluyken model cagrilmaz' {
        $v = New-AbKasa; $arg = New-AbImport $v 'konu' '2026-01-02' 2
        Set-AbDosya $v 'yanit.txt' '**Ne konusuldu:** ozet'
        Set-AbDosya $v ('motor\scripts\.state\budget-' + (Get-Date).ToString('yyyy-MM-dd') + '.txt') '5000'
        $r = Start-AbBetik $v 'gecmis-import' $arg
        Get-AbCagri $v | Should Be 0
        $r.Kod | Should Be 3
    }
    It '7 - arsivlenmis tarihe aktarma arsivdeki gunu geri alir' {
        $v = New-AbKasa; $arg = New-AbImport $v 'konu' '2026-01-02'
        Set-AbDosya $v '90-archive\85-daylogs\2026-01-02.md' ("# Gunluk Log 2026-01-02`n`n" + ('ESKI-ICERIK ' * 200) + "`n")
        Set-AbDosya $v 'yanit.txt' '**Ne konusuldu:** ozet'
        $null = Start-AbBetik $v 'gecmis-import' $arg
        $t = Get-AbDosya $v '85-daylogs\2026-01-02.md'
        $t | Should Match 'ESKI-ICERIK'
        $t | Should Match '### Import: konu1'
        Test-Path -LiteralPath (Join-Path $v '90-archive\85-daylogs\2026-01-02.md') | Should Be $false
    }
    It '8 - dusuk guvenli bloktan sonraki import derlemeye girer, dusuk blok girmez' {
        $v = New-AbKasa; Add-AbBlok $v '2026-01-02' 'DUSUK-METIN' "`nguven: **dusuk**"
        $arg = New-AbImport $v 'konu' '2026-01-02'
        Set-AbDosya $v 'yanit.txt' ("**Ne konusuldu:** IMPORT-OZETI kuyruk davranisi`n" + ('Kuyruk isleri sirayla tuketilir ve eskiyen is dusurulur. ' * 12) + "`n### Import: sahte`nDEVAMI")
        $null = Start-AbBetik $v 'gecmis-import' $arg
        Set-AbDosya $v 'yanit.txt' 'COMPILE_BOS'
        $null = Start-AbBetik $v 'compile'
        $istem = Get-AbDosya $v 'istem.txt'
        $istem | Should Match 'IMPORT-OZETI'
        $istem | Should Match 'DEVAMI'
        $istem | Should Not Match 'DUSUK-METIN'
    }
    It '8 - motorun yazmadigi Import basligi karantinadan kacamaz' {
        $v = New-AbKasa; Add-AbBlok $v '2026-01-02' 'DUSUK-METIN' "`nguven: **dusuk**"
        [IO.File]::AppendAllText((Join-Path $v '85-daylogs\2026-01-02.md'), "`n### Import: sahte (kaynak: generic)`n`nKACAK-METIN`n", $u)
        Add-AbBlok $v '2026-01-02' 'TEMIZ-METIN'
        Set-AbDosya $v 'yanit.txt' 'COMPILE_BOS'
        $null = Start-AbBetik $v 'compile'
        $istem = Get-AbDosya $v 'istem.txt'
        $istem | Should Match 'TEMIZ-METIN'
        $istem | Should Not Match 'KACAK-METIN'
    }
}

Describe 'konsolide: hata sonucu ve reddedilen aday' {
    function script:New-AbKonsolide([string[]]$Sluglar) {
        $v = New-AbKasa
        foreach ($s in $Sluglar) { New-AbNot $v $s ("# $s`n`nana metin`n" + ((1..5 | ForEach-Object { "`n## Guncelleme 2026-10-0$_`n`nkanit $_ " + ('ayrintili gozlem ' * 6) + "`n" }) -join '')) }
        return $v
    }
    It '6 - stdouttaki kota metni ertelemeyi yazar, durur ve basarisiz cikar' {
        $v = New-AbKonsolide @('a1', 'a2')
        Set-AbDosya $v 'hata.txt' "You've hit your weekly limit"
        $r = Start-AbBetik $v 'konsolide' @('-Is', 'katla', '-Uygula')
        Get-AbCagri $v | Should Be 1
        $r.Kod | Should Be 3
        $null = Start-AbBetik $v 'konsolide' @('-Is', 'katla', '-Uygula')
        Get-AbCagri $v | Should Be 1
    }
    It '6 - reddedilen aday sonraki kosuda siranin sonuna gider' {
        $v = New-AbKonsolide @('a1', 'a2')
        Set-AbDosya $v 'yanit.txt' 'kisa'
        $r = Start-AbBetik $v 'konsolide' @('-Is', 'katla', '-EnFazla', '1', '-Uygula')
        $r.Metin | Should Match 'katla a1: REDDEDILDI'
        $r.Kod | Should Be 3
        $r2 = Start-AbBetik $v 'konsolide' @('-Is', 'katla', '-EnFazla', '1', '-Uygula')
        $r2.Metin | Should Match 'katla a2:'
    }
}

Describe 'yedek, bahcivan, gom' {
    It '10 - eski yarim yedekler budanir, en yeni yarim ve yabanci klasor kalir' {
        $v = New-AbKasa
        $kok = Join-Path $v '.brain\backups'
        Set-AbDosya $v '85-daylogs\2026-01-01.md' 'x'
        foreach ($n in 'beyin-2020-01-01T00-00-00', 'beyin-2020-01-02T00-00-00', 'beyin-elle-saklanan', 'beyin-2020-01-03T00-00-00') { $d = New-Item -ItemType Directory -Force -Path (Join-Path $kok $n); if ($n -ne 'beyin-2020-01-03T00-00-00') { $d.CreationTime = (Get-Date).AddDays(-9) } }
        $null = Start-AbBetik $v 'yedek'
        Test-Path -LiteralPath (Join-Path $kok 'beyin-2020-01-01T00-00-00') | Should Be $false
        Test-Path -LiteralPath (Join-Path $kok 'beyin-2020-01-02T00-00-00') | Should Be $true
        # Son 24 saatte olusan isaretsiz klasor baska bir kosunun canli kopyasi olabilir.
        Test-Path -LiteralPath (Join-Path $kok 'beyin-2020-01-03T00-00-00') | Should Be $true
        Test-Path -LiteralPath (Join-Path $kok 'beyin-elle-saklanan') | Should Be $true
    }
    It '11 - arsivde ayni ad varsa zaman damgali adla tasinir, eskisi ezilmez' {
        $v = New-AbKasa
        New-AbNot $v 'olu-not' "# olu-not`n`nyeni govde"
        Set-AbDosya $v '86-compiled\index.md' "# indeks`n- [[concepts/olu-not]] - x`n"
        Set-AbDosya $v '90-archive\86-compiled\concepts\olu-not.md' 'ESKI-ARSIV'
        Set-AbDosya $v ('motor\scripts\.state\makbuz\' + (Get-Date).AddDays(-100).ToString('yyyy-MM-dd') + '.jsonl') ''
        $null = Start-AbBetik $v 'bahcivan' @('-Bolum', 'kavram', '-Uygula')
        Test-Path -LiteralPath (Join-Path $v '86-compiled\concepts\olu-not.md') | Should Be $false
        Get-AbDosya $v '90-archive\86-compiled\concepts\olu-not.md' | Should Be 'ESKI-ARSIV'
        @(Get-ChildItem (Join-Path $v '90-archive\86-compiled\concepts') -Filter 'olu-not.*.md').Count | Should Be 1
    }
    It '12 - kilit tutulurken ikinci gom yayinlamaz, birakilinca surer' {
        $v = New-AbKasa
        $kilit = [IO.File]::Open((Join-Path $v 'motor\scripts\.state\gom.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
        $sure = $null
        try {
            $sure = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $v 'motor\scripts\gom.ps1')`"", '-Vault', "`"$v`"")
            $erken = $sure.WaitForExit(8000)
        } finally { $kilit.Dispose() }
        $erken | Should Be $false
        $sure.WaitForExit(60000) | Should Be $true
    }
}
