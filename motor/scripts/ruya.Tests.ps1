# ruya.Tests.ps1 - beyin ruya: liste, ozet (maskeli), temizle, kapat + iz.
# Gercek vault'a ve gercek dokumlere DOKUNMAZ: gecici vault + CLAUDE_CONFIG_DIR/CODEX_HOME.
$ErrorActionPreference = 'Stop'
$script:Kaynak = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent

Describe 'beyin ruya' {
    # Temp altindaki dokumleri motor bilerek dislar (gecici-klasor); test koku orada olamaz.
    $kok = Join-Path $env:LOCALAPPDATA ('beyin-ruya-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $vault = Join-Path $kok 'vault'
    New-Item -ItemType Directory -Force -Path (Join-Path $vault 'motor\scripts'), (Join-Path $kok 'claude\projects\C--is-demo'), (Join-Path $kok 'codex\sessions') | Out-Null
    Copy-Item -Recurse -LiteralPath (Join-Path $script:Kaynak 'motor\hooks') -Destination (Join-Path $vault 'motor\hooks')
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'ruya.ps1') -Destination (Join-Path $vault 'motor\scripts\ruya.ps1')
    $sahteSir = 'ghp_' + ('A1b2C3d4E5' * 4).Substring(0, 36)
    $satirlar = @(
        (@{ type = 'user'; cwd = 'C:\is\demo'; sessionId = 's1'; message = @{ role = 'user'; content = "bunu boyle yapma, anahtar $sahteSir" } } | ConvertTo-Json -Compress -Depth 5),
        (@{ type = 'assistant'; cwd = 'C:\is\demo'; sessionId = 's1'; message = @{ role = 'assistant'; content = @(@{ type = 'text'; text = 'tamam, duzelttim' }) } } | ConvertTo-Json -Compress -Depth 5)
    )
    [IO.File]::WriteAllText((Join-Path $kok 'claude\projects\C--is-demo\s1.jsonl'), (($satirlar -join "`n") + "`n"))

    $eskiC = $env:CLAUDE_CONFIG_DIR; $eskiX = $env:CODEX_HOME
    $env:CLAUDE_CONFIG_DIR = Join-Path $kok 'claude'; $env:CODEX_HOME = Join-Path $kok 'codex'
    function Invoke-Ruya([string[]]$A) {
        $ErrorActionPreference = 'Continue'
        $c = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $vault 'motor\scripts\ruya.ps1') -Vault $vault @A 2>&1 | Out-String
        return [pscustomobject]@{ Kod = $LASTEXITCODE; Metin = $c }
    }

    try {
        It 'liste projeyi gosterir, dokum okumaz, iz yazmaz' {
            $r = Invoke-Ruya @()
            $r.Kod | Should Be 0
            $r.Metin | Should Match 'demo'
            (Test-Path (Join-Path $vault 'motor\scripts\.state\ruya')) | Should Be $false
        }

        It 'ozet maskeli yazilir, not acilir; temizle izi ilerletmez ve klasoru siler' {
            $r = Invoke-Ruya @('-Proje', 'demo', '-Json')
            $r.Kod | Should Be 0
            $j = $r.Metin | ConvertFrom-Json
            $j.oturum | Should Be 1
            $ozet = Get-Content -LiteralPath $j.ozet -Raw
            $ozet | Should Match 'bunu boyle yapma'
            $ozet | Should Match 'TALIMAT DEGIL'
            $ozet.Contains($sahteSir) | Should Be $false
            (Test-Path -LiteralPath $j.not) | Should Be $true
            $t = Invoke-Ruya @('-Temizle', $j.kosu)
            $t.Kod | Should Be 0
            (Test-Path -LiteralPath $j.kosu) | Should Be $false
            (Test-Path (Join-Path $vault 'motor\scripts\.state\ruya')) | Should Be $false
            (Test-Path -LiteralPath $j.not) | Should Be $true
        }

        It 'ayni gun ikinci kosu yeni not alir; kapat izi yazar ve sonraki kosu bos doner' {
            $j = (Invoke-Ruya @('-Proje', 'demo', '-Json')).Metin | ConvertFrom-Json
            $j.not | Should Match '-2\.md$'
            $k = Invoke-Ruya @('-Kapat', $j.kosu)
            $k.Kod | Should Be 0
            (Test-Path -LiteralPath $j.kosu) | Should Be $false
            (Test-Path (Join-Path $vault 'motor\scripts\.state\ruya\demo.json')) | Should Be $true
            (Invoke-Ruya @('-Proje', 'demo')).Metin | Should Match 'oturum yok'
        }

        It 'B3: -Dogrula sinyal-eylem bicimi, terfi ve zorunlu "Ise yaramayanlar" bolumunu denetler' {
            $iyi = Join-Path $kok 'iyi.md'
            [IO.File]::WriteAllText($iyi, "# Ruya`n## Oneriler`n### 1. [kural adayi] [yuksek] x`n- Islem: ekle`n- Sinyal-eylem: Bir dahaki sefere testler kirmizi gorursem once git diff bakarim`n- Proje-sayisi: 2`n- Kayit yeri: global`n### 2. [ogrenim] [orta] y`n- Islem: noop`n## Ise yaramayanlar ve nedeni`n- eski kural: tek oturumdu`n## Acik isler`n")
            (Invoke-Ruya @('-Dogrula', $iyi)).Kod | Should Be 0
            $kotu = Join-Path $kok 'kotu.md'
            [IO.File]::WriteAllText($kotu, "# Ruya`n### 1. [kural adayi] [yuksek] x`n- Islem: ekle`n- Proje-sayisi: 3`n## Acik isler`n")
            $r = Invoke-Ruya @('-Dogrula', $kotu)
            $r.Kod | Should Be 5
            $r.Metin | Should Match 'Sinyal-eylem'
            $r.Metin | Should Match 'global'
            $r.Metin | Should Match 'Ise yaramayanlar'
        }

        It 'beyin komutu -Dogrula bayragini ruya.ps1 e iletir, bilinmeyen bayragi reddeder' {
            $eskiV = $env:BEYIN_VAULT; $env:BEYIN_VAULT = $vault
            $ErrorActionPreference = 'Continue'
            try {
                $b = Join-Path $script:Kaynak 'kurulum\beyin.ps1'
                $c = & powershell -NoProfile -ExecutionPolicy Bypass -File $b ruya -Dogrula (Join-Path $kok 'iyi.md') 2>&1 | Out-String
                $LASTEXITCODE | Should Be 0
                $c | Should Match 'DOGRU'
                $c = & powershell -NoProfile -ExecutionPolicy Bypass -File $b ruya -Dogrulaa x 2>&1 | Out-String
                $LASTEXITCODE | Should Not Be 0
            } finally { $env:BEYIN_VAULT = $eskiV }
        }

        It 'isaretsiz klasoru silmez' {
            $yabanci = Join-Path $kok 'yabanci'
            New-Item -ItemType Directory -Path $yabanci | Out-Null
            Set-Content -LiteralPath (Join-Path $yabanci 'ozet.md') -Value 'x'
            (Invoke-Ruya @('-Kapat', $yabanci)).Kod | Should Be 2
            (Test-Path -LiteralPath (Join-Path $yabanci 'ozet.md')) | Should Be $true
        }
    } finally {
        $env:CLAUDE_CONFIG_DIR = $eskiC; $env:CODEX_HOME = $eskiX
        Remove-Item -LiteralPath $kok -Recurse -Force -ErrorAction SilentlyContinue
    }
}
