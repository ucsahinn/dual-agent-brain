# yayinla-paket.Tests.ps1 - yayinla.ps1 paket/etiket korumasi (2026-12-10).
# Gercek yayin klasorune ve uzaga DOKUNMAZ: gecici -Hedef, -Gonder yok.
$ErrorActionPreference = 'Stop'
$script:Betik = Join-Path $PSScriptRoot 'yayinla.ps1'
$script:Kaynak = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent

function Invoke-Yayin([string]$Hedef) {
    # git uyarilari stderr'e yazar; Stop altinda 2>&1 onlari istisnaya cevirir.
    $ErrorActionPreference = 'Continue'
    $cikti = & powershell -NoProfile -ExecutionPolicy Bypass -File $script:Betik -Vault $script:Vault -Hedef $Hedef -Uygula 2>&1 | Out-String
    return [pscustomobject]@{ Kod = $LASTEXITCODE; Metin = $cikti }
}

Describe 'yayinla paket ve etiket korumasi' {
    $kok = Join-Path $env:TEMP ("yayinla-paket-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $hedef = Join-Path $kok 'beyin-motor'
    New-Item -ItemType Directory -Path $kok | Out-Null
    try {
        # Yayinla logs to its source vault. Keep both source and target inside the fixture.
        $script:Vault = Join-Path $kok 'kaynak'
        $dosyalar = @(& git -C $script:Kaynak ls-files --cached --others --exclude-standard -- AGENTS.md CLAUDE.md brain.config.json .beyin-version .gitattributes LICENSE CHANGELOG.md motor/hooks motor/scripts motor/skills kurulum templates)
        if ($LASTEXITCODE -ne 0) { throw 'Test kaynak listesi alinamadi' }
        foreach ($rel in $dosyalar) {
            if ($rel -match '(^|/)(\.state|node_modules|\.git|\.brain|fixtures)(/|$)') { continue }
            $src = Join-Path $script:Kaynak $rel
            if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { continue }
            $dst = Join-Path $script:Vault $rel
            [IO.Directory]::CreateDirectory((Split-Path $dst -Parent)) | Out-Null
            Copy-Item -LiteralPath $src -Destination $dst
        }
        $surum = (Get-Content -LiteralPath (Join-Path $script:Vault '.beyin-version') -Raw).Trim()
        $zip = Join-Path "$hedef-paket" "beyin-motor-$surum.zip"
        It 'ilk yayin paket, sha256 ve etiket uretir' {
            $r = Invoke-Yayin $hedef
            $r.Kod | Should Be 0
            $r.Metin | Should Match 'temiz klasor dumani: gecti'
            $makbuz = Get-ChildItem -LiteralPath (Join-Path $kok 'kaynak\motor\scripts\.state\makbuz') -Filter '*.jsonl' | Get-Content
            @($makbuz | Where-Object { ($_ | ConvertFrom-Json).outcome -eq 'YAYIN_OK' }).Count | Should Be 1
            (Test-Path -LiteralPath $zip) | Should Be $true
            $satir = (Get-Content -LiteralPath "$zip.sha256" -Raw).Trim()
            $beklenen = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
            $satir | Should Be "$beklenen  beyin-motor-$surum.zip"
            (& git -C $hedef tag -l "v$surum") | Should Be "v$surum"
        }

        It 'ayni icerikle tekrar yayin paketi degistirmez' {
            $once = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
            $r = Invoke-Yayin $hedef
            $r.Kod | Should Be 0
            $r.Metin | Should Match 'paket degismedi'
            (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash | Should Be $once
        }

        It 'ayni surumun farkli icerikli paketini ezmez' {
            Add-Content -LiteralPath $zip -Value 'bozuk'
            $bozuk = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
            $r = Invoke-Yayin $hedef
            $r.Kod | Should Be 3
            $r.Metin | Should Match 'Ezilmedi'
            (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash | Should Be $bozuk
        }

        It 'etiket baska commiti gosteriyorsa durur ve etiketi tasimaz' {
            Remove-Item -LiteralPath $zip -Force
            & git -C $hedef tag -d "v$surum" | Out-Null
            & git -C $hedef -c user.name=t -c user.email=t@t commit -q --allow-empty -m baska
            & git -C $hedef tag "v$surum" HEAD
            $baska = (& git -C $hedef rev-parse HEAD).Trim()
            & git -C $hedef reset -q --hard HEAD~1
            $r = Invoke-Yayin $hedef
            $r.Kod | Should Be 3
            $r.Metin | Should Match 'baska bir commit'
            (& git -C $hedef rev-parse "v$surum^{commit}").Trim() | Should Be $baska
        }
    } finally {
        Remove-Item -LiteralPath $kok -Recurse -Force -ErrorAction SilentlyContinue
    }
}
