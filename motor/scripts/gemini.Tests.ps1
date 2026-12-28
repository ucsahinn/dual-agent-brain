# gemini.Tests.ps1 - beyin gemini: gizlilik kapisi, onay, md koprusu, kulak-goz gecisi, makbuz.
# Canli model YOK: sahte agy (.ps1) ve sahte kulak_goz.py kullanilir; gercek vault'a dokunmaz.
$ErrorActionPreference = 'Stop'
$script:Kaynak = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent

Describe 'beyin gemini' {
    $kok = Join-Path $env:LOCALAPPDATA ('beyin-gemini-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $vault = Join-Path $kok 'vault'
    $izinli = Join-Path $kok 'izinli'
    $disari = Join-Path $kok 'disari'
    New-Item -ItemType Directory -Force -Path (Join-Path $vault 'motor\scripts'), $izinli, $disari | Out-Null
    Copy-Item -Recurse -LiteralPath (Join-Path $script:Kaynak 'motor\hooks') -Destination (Join-Path $vault 'motor\hooks')
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'gemini.ps1') -Destination (Join-Path $vault 'motor\scripts\gemini.ps1')
    $sahteSir = 'ghp_' + ('A1b2C3d4E5' * 4).Substring(0, 36)
    $agyKayit = Join-Path $kok 'agy-args.txt'
    $sahteAgy = Join-Path $kok 'agy.ps1'
    [IO.File]::WriteAllText($sahteAgy, (
        "[IO.File]::WriteAllText('$agyKayit', ((`$args -join '|') + '|CWD=' + (Get-Location).Path))`n" +
        "Write-Output '``````markdown'`nWrite-Output '## Ozet'`nWrite-Output '- anahtar $sahteSir'`nWrite-Output '``````'`nexit 0`n"))
    $kulakKayit = Join-Path $kok 'kulak-args.txt'
    $sahteKulak = Join-Path $kok 'kulak_goz.py'
    [IO.File]::WriteAllText($sahteKulak, "import sys`nopen(r'$kulakKayit','w',encoding='utf-8').write('|'.join(sys.argv[1:]))`nprint('sahte kulak')`n")
    foreach ($f in @("$izinli\ui.png", "$izinli\not.pdf", "$izinli\kayit.mp4", "$izinli\token.png", "$izinli\liste.txt", "$disari\ui.png", "$vault\gizli.png")) {
        [IO.File]::WriteAllBytes($f, [byte[]](1, 2, 3))
    }

    $eski = @{ I = $env:BEYIN_GEMINI_IZINLI; A = $env:BEYIN_AGY_YOLU; K = $env:BEYIN_KULAKGOZ; V = $env:BEYIN_VAULT }
    $env:BEYIN_GEMINI_IZINLI = $izinli; $env:BEYIN_AGY_YOLU = $sahteAgy; $env:BEYIN_KULAKGOZ = $sahteKulak; $env:BEYIN_VAULT = $vault
    function Invoke-Gemini([string[]]$A) {
        $ErrorActionPreference = 'Continue'
        $c = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $vault 'motor\scripts\gemini.ps1') @A 2>&1 | Out-String
        return [pscustomobject]@{ Kod = $LASTEXITCODE; Metin = $c }
    }
    function Get-Makbuz { (Get-ChildItem -LiteralPath (Join-Path $vault '.') -Recurse -Filter '*.jsonl' -ErrorAction SilentlyContinue | Get-Content -Raw -ErrorAction SilentlyContinue) -join "`n" }

    try {
        It 'kasadaki dosyayi -Onay olsa bile reddeder (cikis 3), agy cagrilmaz' {
            $r = Invoke-Gemini @('sor', "$vault\gizli.png", 'ne var', '-Onay')
            $r.Kod | Should Be 3
            $r.Metin | Should Match 'RED'
            Test-Path $agyKayit | Should Be $false
            (Get-Makbuz) | Should Match 'GEMINI_RED'
        }
        It 'sir benzeri dosya adini ve desteklenmeyen turu reddeder' {
            (Invoke-Gemini @('sor', "$izinli\token.png", 'x')).Kod | Should Be 3
            (Invoke-Gemini @('sor', "$izinli\liste.txt", 'x')).Kod | Should Be 3
            Test-Path $agyKayit | Should Be $false
        }
        It 'izinli klasor disi dosya icin onay ister (4), -Onay ile gonderir' {
            $r = Invoke-Gemini @('sor', "$disari\ui.png", 'yazilari oku')
            $r.Kod | Should Be 4
            $r.Metin | Should Match 'ONAY GEREK'
            Test-Path $agyKayit | Should Be $false
            $r2 = Invoke-Gemini @('sor', "$disari\ui.png", 'yazilari oku', '-Onay')
            $r2.Kod | Should Be 0
            $k = Get-Content -Raw $agyKayit
            $k | Should Match 'girdi\.png'
            $k | Should Match '--model\|gemini-4-neon-high'
            $k | Should Not Match ([regex]::Escape($disari))
        }
        It 'md: PDF ozeti maskeli yazilir, kasaya yazmayi ve ezmeyi reddeder' {
            $r = Invoke-Gemini @('md', "$izinli\not.pdf")
            $r.Kod | Should Be 0
            $md = Get-Content -Raw -Encoding UTF8 "$izinli\not.gemini.md"
            $md | Should Match '## Ozet'
            $md | Should Not Match ([regex]::Escape($sahteSir))
            $md | Should Not Match '```'
            $r.Metin | Should Match 'beyin al'
            (Invoke-Gemini @('md', "$izinli\not.pdf")).Kod | Should Be 1
            (Invoke-Gemini @('md', "$izinli\ui.png", '-Cikti', "$vault\x.md")).Kod | Should Be 3
            Test-Path "$vault\x.md" | Should Be $false
        }
        It 'izle kulak-goz e tam yol ve bayraklarla gecer; kare kapisiz gecer' {
            $r = Invoke-Gemini @('izle', "$izinli\kayit.mp4", '--istek', 'izle-taslak')
            $r.Kod | Should Be 0
            (Get-Content -Raw $kulakKayit) | Should Be "izle|$izinli\kayit.mp4|--istek|izle-taslak"
            (Invoke-Gemini @('kare', "$disari\ui.png", '0:01')).Kod | Should Be 0
            (Get-Content -Raw $kulakKayit) | Should Be "kare|$disari\ui.png|0:01"
            (Get-Makbuz) | Should Match 'GEMINI_OK'
        }
        It 'BEYIN_VAULT yokken vault yolunu betik yerinden cozer (dagitici yolu)' {
            $env:BEYIN_VAULT = $null
            try {
                $r = Invoke-Gemini @('sor', "$vault\gizli.png", 'x', '-Onay')
                $r.Kod | Should Be 3
                $r.Metin | Should Not Match 'Split-Path'
            } finally { $env:BEYIN_VAULT = $vault }
        }
        It 'alt komut yoksa kullanim basar (1)' {
            $r = Invoke-Gemini @()
            $r.Kod | Should Be 1
            $r.Metin | Should Match 'Kullanim'
        }
    } finally {
        $env:BEYIN_GEMINI_IZINLI = $eski.I; $env:BEYIN_AGY_YOLU = $eski.A; $env:BEYIN_KULAKGOZ = $eski.K; $env:BEYIN_VAULT = $eski.V
        Remove-Item -LiteralPath $kok -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe 'gemini: agy ciktisi UTF-8 cozulur (2026-12-28)' {
    $agac = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'gemini.ps1'), [ref]$null, [ref]$null)
    $fn = $agac.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-GeminiDogrudan' }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
    function Get-GeminiAgy { return $script:agyYolu }
    function Get-GeminiModel { return 'sahte' }
    It 'konsol OEM 857 iken de Turkce harfler bozulmaz, kodlama geri alinir' {
        $SINIR = 1MB
        $beklenen = -join [char[]](0x00E7, 0x011F, 0x0131, 0x015F, 0x00F6, 0x00FC)
        $script:agyYolu = Join-Path $TestDrive 'agy.ps1'
        [IO.File]::WriteAllText($script:agyYolu, '$b = [byte[]](0xC3,0xA7,0xC4,0x9F,0xC4,0xB1,0xC5,0x9F,0xC3,0xB6,0xC3,0xBC); $o = [Console]::OpenStandardOutput(); $o.Write($b, 0, $b.Length); $o.Flush()')
        $girdi = Join-Path $TestDrive 'a.png'
        [IO.File]::WriteAllBytes($girdi, [byte[]](1))
        $eski = [Console]::OutputEncoding
        try {
            [Console]::OutputEncoding = [Text.Encoding]::GetEncoding(857)
            $r = Invoke-GeminiDogrudan $girdi 'x'
            [Console]::OutputEncoding.CodePage | Should Be 857
        } finally { [Console]::OutputEncoding = $eski }
        $r.Metin | Should BeExactly $beklenen
    }
}
