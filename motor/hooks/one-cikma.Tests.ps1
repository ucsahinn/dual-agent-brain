# Kendiliginden eklenen ipucu suzulur, elle arama suzulmez.
. (Join-Path $PSScriptRoot 'lib.ps1')

Describe 'one cikma kapisi' {
    # 60 not, hepsi soruya ayni derecede benzer (kosinus 0.70-0.72): hicbiri one cikmiyor.
    $all = New-Object System.Collections.Generic.List[float]
    $ogeler = @(); $indeks = @()
    foreach ($i in 0..59) {
        $c = 0.70 + ($i % 3) * 0.01
        $all.Add([float]$c); $all.Add([float][math]::Sqrt(1 - $c * $c))
        $ogeler += [pscustomobject]@{ slug = "not-$i" }
        $indeks += [pscustomobject]@{ dosya = "not-$i.md"; baslik = "Not $i"; ozet = ''; bterim = @(); gterim = @() }
    }
    $vi = @{ All = $all.ToArray(); Dim = 2; N = 60; Meta = [pscustomobject]@{ items = $ogeler } }
    Mock Get-BeyinVectorIndex { $vi }
    Mock Get-BeyinConceptIndex { $indeks }
    Mock Invoke-BeyinOllamaEmbed { @{ Ok = $true; Vectors = @(, [float[]]@(1, 0)) } }
    $p = Get-BeyinPaths -Vault $TestDrive

    It 'elle arama benzer notlari gosterir' {
        $r = Find-BeyinRelevantConceptsVec -Paths $p -Query 'genel konu' -EnFazla 5 -Fusion 'hibrit' -SonmeYok
        $r.Ok | Should Be $true
        @($r.Sonuc).Count | Should Be 5
    }
    It 'ipucu yolu one cikmayan notu vermez' {
        $r = Find-BeyinRelevantConceptsVec -Paths $p -Query 'genel konu' -EnFazla 5 -Fusion 'hibrit' -SonmeYok -OneCikma
        $r.Ok | Should Be $true
        @($r.Sonuc).Count | Should Be 0
    }
}
