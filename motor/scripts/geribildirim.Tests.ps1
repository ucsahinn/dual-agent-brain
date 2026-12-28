# geribildirim.Tests.ps1 - yanlis/eskimis isareti bagla'nin ilgili-notlar yazimindan sonra da etkin kalir (2026-12-28).
. (Join-Path $PSScriptRoot '..\hooks\lib.ps1')

Describe 'geri bildirim isareti ve bagla' {
    It 'bagla yalniz bolum yazinca isaret etkin kalir; gercek icerik guncellemesi isareti pasiflestirir' {
        $v = Join-Path $TestDrive 'kasa'
        New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts') | Out-Null
        foreach ($f in @('lib.ps1', 'lib-hizli.ps1', 'gizli-desenler.json', 'zincir-gunluk.ps1')) { Copy-Item (Join-Path $PSScriptRoot "..\hooks\$f") (Join-Path $v "motor\hooks\$f") }
        foreach ($f in @('bagla.ps1', 'geribildirim.ps1')) { Copy-Item (Join-Path $PSScriptRoot $f) (Join-Path $v "motor\scripts\$f") }
        $tp = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path (Join-Path $tp.Compiled 'concepts'), $tp.ScrState | Out-Null
        foreach ($s in @('nota', 'notb')) {
            $w = Write-BeyinKavramNotu -Paths $tp -Name "$s.md" -Title $s -Body "Deneme notu $s. Baglanti havuzu siniri yirmi olarak ayarlandi ve sorun kapandi." -SourceRefs @('engine:test')
            $w.Ok | Should Be $true
        }
        [IO.File]::WriteAllText((Join-Path $tp.ScrState 'kavram-vektor.dat'), (@{ v = 1; model = $script:BeyinEmbedModel; dim = 2; ts = '2026-01-01'; items = @(@{ slug = 'nota'; hash = 'h' }, @{ slug = 'notb'; hash = 'h' }) } | ConvertTo-Json -Depth 4 -Compress))
        $vb = New-Object byte[] 16
        [Buffer]::BlockCopy([float[]]@(1, 0, 1, 0), 0, $vb, 0, 16)
        [IO.File]::WriteAllBytes((Join-Path $tp.ScrState 'kavram-vektor.bin'), $vb)
        $gb = Join-Path $v 'motor\scripts\geribildirim.ps1'
        $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $gb -Vault $v -Not 'nota' -Tur 'yanlis'
        $nota = Join-Path $tp.Compiled 'concepts\nota.md'
        $once = (Get-Item -LiteralPath $nota).LastWriteTimeUtc.Ticks
        Start-Sleep -Milliseconds 50
        $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $v 'motor\scripts\bagla.ps1') -Vault $v -Uygula | Out-String
        ((Get-Item -LiteralPath $nota).LastWriteTimeUtc.Ticks -ne $once) | Should Be $true
        (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $gb -Vault $v -Liste | Out-String) | Should Match 'nota\.md\s+x0\.3\s+yanlis\s+\S+\s+etkin'
        Start-Sleep -Milliseconds 50
        $w2 = Write-BeyinKavramNotu -Paths $tp -Name 'nota.md' -Title 'nota' -Body 'Duzeltilmis not: havuz siniri elli olarak ayarlandi, eski bilgi gecersiz kaldi ve sorun tamamen cozuldu.' -SourceRefs @('engine:test') -Guncelle -EnAzOran 0.1
        $w2.Ok | Should Be $true
        (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $gb -Vault $v -Liste | Out-String) | Should Match 'kayit pasif'
    }
}
