# beyin al: kaynak listesi birikir, 'Index' baslikli kaynak listeyi ezmez. Gercek betik, sahte model.
$here = $PSScriptRoot
$enc = New-Object System.Text.UTF8Encoding($false)

Describe 'al: kaynak listesi' {
    $v = Join-Path $TestDrive 'alv'; $src = Join-Path $v '86-compiled\sources'
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts\.state'), (Join-Path $TestDrive 'in') | Out-Null
    Copy-Item (Join-Path $here '..\hooks\*.ps1'), (Join-Path $here '..\hooks\*.json') (Join-Path $v 'motor\hooks')
    Copy-Item (Join-Path $here '*.ps1') (Join-Path $v 'motor\scripts')
    $cikti = Join-Path $TestDrive 'model.txt'
    [IO.File]::AppendAllText((Join-Path $v 'motor\hooks\lib.ps1'), "`nfunction Get-BeyinModelBackend { return 'claude' }`nfunction Invoke-BeyinModel { param(`$Prompt, `$Paths, `$Model, `$TimeoutSeconds) return @{ Ok = `$true; Backend = 'sahte'; ExitCode = 0; Err = ''; Reason = ''; Out = [IO.File]::ReadAllText('$cikti') } }`n", $enc)
    function Al([string]$Dosya, [string]$Baslik) {
        $f = Join-Path $TestDrive "in\$Dosya"
        [IO.File]::WriteAllText($f, "# $Baslik`n`n" + ("kaynak metni $Baslik ornek cumle. " * 20), $enc)
        [IO.File]::WriteAllText($cikti, "<<<OZET>>>`nBASLIK: $Baslik`n---`n## Kaynak nedir`n`n$Baslik degerlendirmesi.`n<<<END>>>", $enc)
        $eski = $env:BEYIN_VAULT; $env:BEYIN_VAULT = $v
        try { (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $v 'motor\scripts\al.ps1') -Vault $v -Kaynak $f | Out-String) } finally { $env:BEYIN_VAULT = $eski }
    }
    It 'ikinci kaynak birincinin satirini silmez, ayni kaynak satiri cogaltmaz' {
        (Al 'a.md' 'Birinci') | Should Match 'AL_OK'
        (Al 'b.md' 'Ikinci') | Should Match 'AL_OK'
        $null = Al 'b.md' 'Ikinci'
        $t = [IO.File]::ReadAllText((Join-Path $src 'index.md'))
        ([regex]::Matches($t, '(?m)^- \[\[birinci\|')).Count | Should Be 1
        ([regex]::Matches($t, '(?m)^- \[\[ikinci\|')).Count | Should Be 1
    }
    It "'Index' baslikli kaynagin sayfasi listeyi ezmez" {
        (Al 'c.md' 'Index') | Should Match 'AL_OK'
        [IO.File]::ReadAllText((Join-Path $src 'index-kaynak.md')) | Should Match 'Index degerlendirmesi'
        [IO.File]::ReadAllText((Join-Path $src 'index.md')) | Should Match '\[\[birinci\|'
    }
}
