# beyin al: derleyici slotu model cagrisindan once alinir; ayni baslikli BASKA kaynak nota islenir.
# Gercek betik, sahte model, gecici vault.
$here = $PSScriptRoot
$enc = New-Object System.Text.UTF8Encoding($false)

Describe 'al: slot ve kaynak tekrari (2026-12-28)' {
    $v = Join-Path $TestDrive 'alv'; $kav = Join-Path $v '86-compiled\concepts'
    $slots = Join-Path $v 'motor\scripts\.state\slots'
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks'), $slots, $kav, (Join-Path $TestDrive 'in\bir'), (Join-Path $TestDrive 'in\iki'), (Join-Path $TestDrive 'in\uc') | Out-Null
    Copy-Item (Join-Path $here '..\hooks\*.ps1'), (Join-Path $here '..\hooks\*.json') (Join-Path $v 'motor\hooks')
    Copy-Item (Join-Path $here '*.ps1') (Join-Path $v 'motor\scripts')
    $cikti = Join-Path $TestDrive 'model.txt'
    $sayac = Join-Path $TestDrive 'cagri.txt'
    [IO.File]::AppendAllText((Join-Path $v 'motor\hooks\lib.ps1'), "`nfunction Get-BeyinModelBackend { return 'claude' }`nfunction Invoke-BeyinModel { param(`$Prompt, `$Paths, `$Model, `$TimeoutSeconds) [IO.File]::AppendAllText('$sayac', 'x'); return @{ Ok = `$true; Backend = 'sahte'; ExitCode = 0; Err = ''; Reason = ''; Out = [IO.File]::ReadAllText('$cikti') } }`n", $enc)
    $not = Join-Path $kav 'ortak-not.md'
    [IO.File]::WriteAllText($not, "---`nbrain_schema: `"codex-chef.brain-note.v1`"`nid: `"n1`"`ntype: `"knowledge`"`ntitle: `"Ortak Not`"`ncreated: `"2026-12-01`"`nupdated: `"2026-12-01`"`nsource_refs: [`"engine:test`"]`ntags: [`"a`"]`n---`n`n# Ortak Not`n`nIlk govde.`n", $enc)

    function Al([string]$Dosya, [string]$Ek) {
        $f = Join-Path $TestDrive "in\$Dosya"
        [IO.File]::WriteAllText($f, "# Ayni Baslik`n`n" + ("kaynak metni $Ek ornek cumle. " * 20), $enc)
        [IO.File]::WriteAllText($cikti, "<<<OZET>>>`nBASLIK: Ayni Baslik`n---`n## Kaynak nedir`n`n$Ek degerlendirmesi.`n<<<END>>>`n<<<GUNCELLE: ortak-not.md>>>`n" + ("$Ek kaniti burada anlatilir ve yeterince uzundur. " * 4) + "`n<<<END>>>", $enc)
        $eski = $env:BEYIN_VAULT; $env:BEYIN_VAULT = $v
        try { (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $v 'motor\scripts\al.ps1') -Vault $v -Kaynak $f | Out-String) } finally { $env:BEYIN_VAULT = $eski }
    }

    It 'slot doluyken model cagrilmaz' {
        $tut = [IO.File]::Open((Join-Path $slots 'compile-slot1.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
        try { $c = Al 'bir\a.md' 'SLOTTEST' } finally { $tut.Dispose() }
        $c | Should Match 'derleyici'
        (Test-Path -LiteralPath $sayac) | Should Be $false
    }
    It 'ayni baslikli baska dosya nota islenir, ayni dosya tekrar islenmez' {
        (Al 'bir\a.md' 'BIRINCI') | Should Match 'AL_OK'
        (Al 'iki\b.md' 'IKINCI') | Should Match 'AL_OK'
        (Al 'iki\b.md' 'UCUNCU') | Should Match 'AL_OK'
        $t = [IO.File]::ReadAllText($not)
        $t | Should Match 'BIRINCI kaniti'
        $t | Should Match 'IKINCI kaniti'
        $t | Should Not Match 'UCUNCU kaniti'
    }
}
