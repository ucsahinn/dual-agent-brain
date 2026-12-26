. (Join-Path $PSScriptRoot 'lib.ps1')

Describe 'Read-BeyinMakbuz dilimli okuma' {
    $tp = Get-BeyinPaths -Vault (Join-Path $TestDrive 'makbuz')
    New-Item -ItemType Directory -Force $tp.Makbuz | Out-Null
    $simdi = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
    $satir = @(1..450 | ForEach-Object { '{"ts":"' + $simdi + '","script":"deneme","key":"k' + $_ + '"}' })
    $satir[10] = '{"ts":"' + $simdi + '","script":"yarim'   # ilk dilimde yarim kalmis satir
    $satir[420] = ''                                          # son dilimde bos satir
    $satir[300] = '{"script":"deneme","key":"zamansiz"}'      # ts yok: kayit sayilmaz
    $satir[301] = '{"ts":"2001-01-01 00:00:00","script":"deneme","key":"eski"}'
    $ad = (Get-Date).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + '.jsonl'
    [IO.File]::WriteAllLines((Join-Path $tp.Makbuz $ad), [string[]]$satir)
    $m = @(Read-BeyinMakbuz -Paths $tp -Gun 1 | Where-Object { $_.script -eq 'deneme' })

    It 'bozuk satir yalniz kendini dusurur, ayni dilimdeki digerleri kalir' {
        $m.Count | Should Be 446
        @($m | Where-Object { $_.key -eq 'k10' }).Count | Should Be 1
        @($m | Where-Object { $_.key -eq 'k12' }).Count | Should Be 1
    }
    It 'sira korunur; eski ve zamansiz kayit gelmez' {
        $m[0].key | Should Be 'k1'
        $m[$m.Count - 1].key | Should Be 'k450'
        @($m | Where-Object { $_.key -in @('eski', 'zamansiz') }).Count | Should Be 0
    }
}

Describe 'Get-BeyinHandoffListe kapali kaydi ayristirmadan gecer' {
    $hp = Get-BeyinPaths -Vault (Join-Path $TestDrive 'aktarim')
    $acik = Add-BeyinHandoff -Paths $hp -Metin 'metinde "status":"tamam" yaziyor' -Kime codex -FromAgent claude -GorunumYok
    $kapali = Add-BeyinHandoff -Paths $hp -Metin 'kapanacak' -Kime claude -FromAgent codex -GorunumYok
    $null = Close-BeyinHandoff -Paths $hp -Id $kapali.Id -DoneBy 'claude' -Agent claude
    [IO.File]::WriteAllText((Join-Path $hp.Handoff 'ic-ice.json'),
        '{"id":"ic-ice","ts":"2026-01-01T00:00:00Z","question":"s","status":"acik","gecmis":[{"status":"tamam"}]}')
    $idler = @(Get-BeyinHandoffListe -Paths $hp | ForEach-Object { $_.id })

    It 'metninde ya da ic alaninda kapali yazan ACIK kayit listede kalir' {
        ($idler -contains $acik.Id) | Should Be $true
        ($idler -contains 'ic-ice') | Should Be $true
    }
    It 'kapali kayit yalniz -Hepsi ile gelir' {
        ($idler -contains $kapali.Id) | Should Be $false
        (@(Get-BeyinHandoffListe -Paths $hp -Hepsi | ForEach-Object { $_.id }) -contains $kapali.Id) | Should Be $true
    }
}
