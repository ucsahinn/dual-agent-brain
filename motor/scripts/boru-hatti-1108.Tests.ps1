# boru-hatti-1108.Tests.ps1 - 1.10.8: telafi (kacirilan gece zinciri), konsolide (kuru plan, cikti kapisi,
# arsiv garantisi), gece geri getirme gerileme karari, ara arsiv taramasi, zamanla telafi gorevi.
#   powershell -NoProfile -Command "Import-Module Pester -MaximumVersion 3.99; Invoke-Pester -Script 'motor/scripts/boru-hatti-1108.Tests.ps1'"
$here = $PSScriptRoot
$hooks = Join-Path (Split-Path $here -Parent) 'hooks'
. (Join-Path $hooks 'lib.ps1')

function Import-ScriptFunction([string]$Path, [string[]]$Names) {
    $ast = [Management.Automation.Language.Parser]::ParseFile($Path, [ref]$null, [ref]$null)
    foreach ($n in $Names) {
        $fd = $ast.Find({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $n }, $true)
        if (-not $fd) { throw "fonksiyon yok: $n" }
        . ([scriptblock]::Create($fd.Extent.Text.Replace("function $n", "function global:$n")))
    }
}
function New-K8Vault {
    $v = Join-Path $env:TEMP ('beyin-bh8-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\scripts\.state'), (Join-Path $v '86-compiled\concepts'), (Join-Path $v 'motor\hooks') | Out-Null
    Copy-Item (Join-Path $hooks '*.ps1') (Join-Path $v 'motor\hooks')
    Copy-Item (Join-Path $hooks 'gizli-desenler.json') (Join-Path $v 'motor\hooks')
    return $v
}
function New-K8Not([string]$V, [string]$Slug, [string]$Govde) {
    $t = "---`nbrain_schema: `"codex-chef.brain-note.v1`"`nid: `"brn_$Slug`"`ntype: `"knowledge`"`ntitle: `"$Slug`"`nstatus: `"active`"`nretention: `"review-90d`"`ncreated: `"2026-01-01T00:00:00Z`"`nupdated: `"2026-01-01T00:00:00Z`"`nsource_refs: [`"engine:compile.ps1`"]`ntags: [`"derlenmis`"]`n---`n`n$Govde`n"
    [IO.File]::WriteAllText((Join-Path $V "86-compiled\concepts\$Slug.md"), $t, (New-Object Text.UTF8Encoding($false)))
}

Describe 'telafi karari' {
    Import-ScriptFunction (Join-Path $here 'telafi.ps1') @('Get-TelafiKarar', 'Test-TelafiGeceYakin', 'Read-TelafiKilit', 'Enter-TelafiKilit')
    $simdi = [datetime]'2026-12-09T10:00:00'
    It 'derleme 26 saatten eskiyse gerekli' {
        (Get-TelafiKarar -Simdi $simdi -SonDerle $simdi.AddHours(-31) -EsikSaat 26 -SonrakiDerle $simdi.AddHours(17) -YakinSaat 2 -GeceKosuyor $false -KilitDolu $false).Gerekli | Should Be $true
    }
    It 'tazeyse, gece yakinsa, gorev kosuyorsa ya da kilit doluysa gerekmez' {
        (Get-TelafiKarar -Simdi $simdi -SonDerle $simdi.AddHours(-5) -EsikSaat 26 -SonrakiDerle $null -YakinSaat 2 -GeceKosuyor $false -KilitDolu $false).Gerekli | Should Be $false
        (Get-TelafiKarar -Simdi $simdi -SonDerle $simdi.AddHours(-40) -EsikSaat 26 -SonrakiDerle $simdi.AddMinutes(30) -YakinSaat 2 -GeceKosuyor $false -KilitDolu $false).Gerekli | Should Be $false
        (Get-TelafiKarar -Simdi $simdi -SonDerle $simdi.AddHours(-40) -EsikSaat 26 -SonrakiDerle $null -YakinSaat 2 -GeceKosuyor $true -KilitDolu $false).Gerekli | Should Be $false
        (Get-TelafiKarar -Simdi $simdi -SonDerle $simdi.AddHours(-40) -EsikSaat 26 -SonrakiDerle $null -YakinSaat 2 -GeceKosuyor $false -KilitDolu $true).Gerekli | Should Be $false
    }
    It 'hic derlenmemisse gerekli' {
        (Get-TelafiKarar -Simdi $simdi -SonDerle ([datetime]::MinValue) -EsikSaat 26 -SonrakiDerle $null -YakinSaat 2 -GeceKosuyor $false -KilitDolu $false).Gerekli | Should Be $true
    }
    It 'kilit atomik: canli PID kilidi ikinci kez alinamaz, olu PID kilidi devralinir' {
        $k = Join-Path $env:TEMP ('telafi-' + [guid]::NewGuid().ToString('N') + '.lock')
        try {
            Enter-TelafiKilit -Yol $k | Should Be $true
            Enter-TelafiKilit -Yol $k | Should Be $false
            [IO.File]::WriteAllText($k, '999991 2026-12-09T00:00:00')
            Enter-TelafiKilit -Yol $k | Should Be $true
        } finally { Remove-Item -LiteralPath $k -Force -ErrorAction SilentlyContinue }
    }
    It 'kuru kosu hicbir sey kosmaz ve plani yazar' {
        $v = New-K8Vault
        try {
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'telafi.ps1') -Vault $v | Out-String)
            $o | Should Match 'TELAFI \[KURU\]'
            (Test-Path (Join-Path $v 'motor\scripts\.state\telafi-son.json')) | Should Be $false
            (Test-Path (Join-Path $v 'motor\scripts\.state\telafi.lock')) | Should Be $false
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'gece geri getirme gerileme karari' {
    Import-ScriptFunction (Join-Path $here 'gece-olc.ps1') @('Test-GoGerileme')
    $o = [pscustomobject]@{ ts = 'a'; kaynak = 'fixture'; vektorHazir = $true; vektor = [pscustomobject]@{ rank1 = 0.9 } }
    It 'rank-1 toleranstan fazla duserse gerileme' {
        $y = [pscustomobject]@{ ts = 'b'; kaynak = 'fixture'; vektorHazir = $true; gecti = $true; esik = 0.8; vektor = [pscustomobject]@{ rank1 = 0.82 } }
        (Test-GoGerileme -Onceki $o -Yeni $y -Kod 0 -Tol 0.05).Gerileme | Should Be $true
    }
    It 'tolerans icinde gerileme yok; DUSTU (exit 5) her zaman gerileme' {
        $y = [pscustomobject]@{ ts = 'b'; kaynak = 'fixture'; vektorHazir = $true; gecti = $true; esik = 0.8; vektor = [pscustomobject]@{ rank1 = 0.88 } }
        (Test-GoGerileme -Onceki $o -Yeni $y -Kod 0 -Tol 0.05).Gerileme | Should Be $false
        $d = [pscustomobject]@{ ts = 'b'; kaynak = 'fixture'; vektorHazir = $true; gecti = $false; esik = 0.8; bozukSha = 0; vektor = [pscustomobject]@{ rank1 = 0.7 } }
        (Test-GoGerileme -Onceki $null -Yeni $d -Kod 5 -Tol 0.05).Gerileme | Should Be $true
    }
    It 'vektor hazir degilse ya da kaynak farkliysa gerileme sayilmaz' {
        $y = [pscustomobject]@{ ts = 'b'; kaynak = 'ornek'; vektorHazir = $true; gecti = $true; esik = 0.8; vektor = [pscustomobject]@{ rank1 = 0.81 } }
        (Test-GoGerileme -Onceki $o -Yeni $y -Kod 0 -Tol 0.05).Gerileme | Should Be $false
        $h = [pscustomobject]@{ ts = 'b'; kaynak = 'fixture'; vektorHazir = $false; gecti = $true }
        (Test-GoGerileme -Onceki $o -Yeni $h -Kod 0 -Tol 0.05).Gerileme | Should Be $false
    }
    It 'sahte olcumle gerileme dosyasi ve log yazar, exit 0 (diger isleri engellemez)' {
        $v = New-K8Vault
        try {
            $st = Join-Path $v 'motor\scripts\.state'
            @{ ts = 'eski'; kaynak = 'fixture'; vektorHazir = $true; gecti = $true; esik = 0.8; vektor = @{ rank1 = 0.95 }; kelime = @{ rank1 = 0.5 } } | ConvertTo-Json -Depth 3 | Set-Content -Encoding UTF8 (Join-Path $st 'geri-getirme-olc.json')
            $sahte = Join-Path $v 'sahte-olc.ps1'
            "param([string]`$Vault); @{ ts = 'yeni'; kaynak = 'fixture'; vektorHazir = `$true; gecti = `$true; esik = 0.8; vektor = @{ rank1 = 0.81 }; kelime = @{ rank1 = 0.5 } } | ConvertTo-Json -Depth 3 | Set-Content -Encoding UTF8 (Join-Path `$Vault 'motor\scripts\.state\geri-getirme-olc.json'); exit 0" | Set-Content -Encoding UTF8 $sahte
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'gece-olc.ps1') -Vault $v -OlcBetik $sahte | Out-Null
            $LASTEXITCODE | Should Be 0
            $g = Get-Content (Join-Path $st 'geri-getirme-gerileme.json') -Raw | ConvertFrom-Json
            $g.gerileme | Should Be $true
            (Get-Content (Join-Path $st 'engine.log') -Raw) | Should Match 'geri getirme gerilemesi'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'konsolide' {
    Import-ScriptFunction (Join-Path $here 'konsolide.ps1') @('Split-KonsolideIlgili', 'Get-KonsolideLinkler', 'Test-KonsolideCikti', 'Get-KonsolideCiftler')
    $script:rxGunc = [regex]::new('^##[ \t]*G(u|' + [char]0x00FC + ')ncelleme\b', [Text.RegularExpressions.RegexOptions]'IgnoreCase,CultureInvariant,Multiline')
    $global:rxGunc = $script:rxGunc
    $global:BeyinIlgiliBaslikRx = $script:BeyinIlgiliBaslikRx; $global:BeyinIlgiliBolumRx = $script:BeyinIlgiliBolumRx
    It 'Ilgili notlar makine bolumu ayrilir, govde korunur' {
        $r = Split-KonsolideIlgili "# A`n`nmetin [[x]]`n`n## Ilgili notlar`n`n- [[y]] - yakinlik 0.7`n`n## Guncelleme 2026-01-01`n`nek"
        $r.Ilgili | Should Match 'yakinlik 0.7'
        $r.Govde | Should Match 'Guncelleme 2026-01-01'
        $r.Govde | Should Not Match 'Ilgili notlar'
    }
    It 'cikti kapisi: kayip baglanti, kalan Guncelleme, kisalma ve frontmatter reddedilir' {
        $g = "# A`n`n" + ('uzun metin ' * 20) + "[[x]] [[y]]`n`n## Guncelleme 2026-01-01`n`nek"
        (Test-KonsolideCikti -Cikti ("# A`n`n" + ('uzun metin ' * 20) + '[[x]] [[y]] ek') -Girdi $g) | Should Be ''
        (Test-KonsolideCikti -Cikti ("# A`n`n" + ('uzun metin ' * 20) + '[[x]] ek') -Girdi $g) | Should Match 'baglanti'
        (Test-KonsolideCikti -Cikti ("# A`n`n" + ('uzun metin ' * 20) + "[[x]] [[y]]`n## Guncelleme 2026") -Girdi $g) | Should Match 'Guncelleme'
        (Test-KonsolideCikti -Cikti '# A [[x]] [[y]]' -Girdi $g) | Should Match 'kisa'
        (Test-KonsolideCikti -Cikti "---`nid: x`n---" -Girdi $g) | Should Match 'frontmatter'
    }
    It 'denetim raporundan yakin ciftler okunur' {
        $c = @(Get-KonsolideCiftler "x`n- [[concepts/a-b]] <-> [[concepts/c-d]] - cos 0.838 [vektor]`n- [[concepts/e]] <-> [[concepts/f]] - cos 0.80 [kelime]")
        $c.Count | Should Be 2
        $c[0].b | Should Be 'c-d'
    }
    It 'kuru kosu plani basar ve hicbir notu degistirmez' {
        $v = New-K8Vault
        try {
            $govde = "# kalabalik`n`nana metin`n" + ((1..5 | ForEach-Object { "`n## Guncelleme 2026-10-0$_`n`nkanit $_`n" }) -join '')
            New-K8Not $v 'kalabalik' $govde
            New-K8Not $v 'a1' "# a1`n`nbir"
            New-K8Not $v 'b1' "# b1`n`niki"
            New-K8Not $v 'linkleyen' "# l`n`nbkz [[b1]]"
            [IO.File]::WriteAllText((Join-Path $v '86-compiled\denetim-2026-12-06.md'), "- [[concepts/a1]] <-> [[concepts/b1]] - cos 0.83 [vektor]`n")
            $once = @(Get-ChildItem (Join-Path $v '86-compiled\concepts') | ForEach-Object { "$($_.Name):$($_.Length):$($_.LastWriteTimeUtc.Ticks)" }) -join '|'
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'konsolide.ps1') -Vault $v -Is hepsi | Out-String)
            $o | Should Match 'KURU'
            $o | Should Match '5 guncelleme  kalabalik'
            $o | Should Match "b1'ye 1 insan baglantisi"
            $sonra = @(Get-ChildItem (Join-Path $v '86-compiled\concepts') | ForEach-Object { "$($_.Name):$($_.Length):$($_.LastWriteTimeUtc.Ticks)" }) -join '|'
            $sonra | Should Be $once
            (Test-Path (Join-Path $v '90-archive')) | Should Be $false
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'ara arsivi tarar' {
    It 'arsivdeki kavram -Id ve sorguyla bulunur' {
        $v = New-K8Vault
        try {
            $ad = Join-Path $v '90-archive\86-compiled\concepts'
            New-Item -ItemType Directory -Force $ad | Out-Null
            [IO.File]::WriteAllText((Join-Path $ad 'emekli-not.md'), "---`ntitle: `"Emekli Not`"`n---`n`n# Emekli Not`n`nzebercet anahtari burada`n")
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'ara.ps1') -Vault $v -Id 'emekli-not' | Out-String)
            $o | Should Match 'zebercet'
            $j = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'ara.ps1') -Vault $v -Sorgu 'zebercet' -Bolum kavram -Json | Out-String) | ConvertFrom-Json
            @($j.arsiv).Count | Should Be 1
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'zamanla telafi gorevi ve zamanli-kos gece olcumu (metin sozlesmesi)' {
    $z = Get-Content (Join-Path (Split-Path (Split-Path $here -Parent) -Parent) 'kurulum\zamanla.ps1') -Raw
    It 'telafi gorevi oturum + kilit acilisinda, dagitici izini tasir, WakeToRun yok' {
        $z | Should Match "Gorev-Adi 'telafi'"
        $z | Should Match 'AtLogOn'
        $z | Should Match 'StateChange = 8'
        $z | Should Match '-Dagitici'
        $z | Should Not Match '-WakeToRun'
    }
    It 'telafi $GOREVLER disinda (doktor beklenen kumesi degismez)' {
        $blok = [regex]::Match($z, '(?s)\$GOREVLER\s*=\s*@\((.*?)\n\)').Groups[1].Value
        $blok | Should Not Match "Ad = 'telafi'"
    }
    It 'zamanli-kos gom basarisindan sonra gece-olc kosar' {
        (Get-Content (Join-Path $here 'zamanli-kos.ps1') -Raw) | Should Match "eq 'gom' -and \`$kod -eq 0"
    }
}

# --- 1.10.8 denetim duzeltmeleri ---------------------------------------------------------------
function New-K8Durum([string]$V, [bool]$Kosuyor = $false) {
    $ci = [Globalization.CultureInfo]::InvariantCulture
    $f = Join-Path $V 'durum.json'
    [IO.File]::WriteAllText($f, (@{ lastRunTime = (Get-Date).AddHours(-40).ToString('o', $ci); lastTaskResult = 0; nextRunTime = (Get-Date).AddHours(15).ToString('o', $ci); geceKosuyor = $Kosuyor } | ConvertTo-Json))
    return $f
}
function New-K8Zincir([string]$V, [int]$DerleKod, [switch]$GeceBaslat) {
    $f = Join-Path $V 'sahte-zincir.ps1'
    $ek = if ($GeceBaslat) { "if (`$Komut -eq 'derle') { `$d = Get-Content (Join-Path `$Vault 'durum.json') -Raw | ConvertFrom-Json; `$d.geceKosuyor = `$true; [IO.File]::WriteAllText((Join-Path `$Vault 'durum.json'), (`$d | ConvertTo-Json)) }" } else { '' }
    $t = "param([string]`$Vault, [string]`$Komut, [string[]]`$Arg)`r`nAdd-Content -LiteralPath (Join-Path `$Vault 'cagri.txt') -Value `$Komut`r`n$ek`r`nif (`$Komut -eq 'derle') { exit $DerleKod }`r`nexit 0`r`n"
    [IO.File]::WriteAllText($f, $t)
    return $f
}

Describe 'telafi denetim duzeltmeleri' {
    Import-ScriptFunction (Join-Path $here 'telafi.ps1') @('Get-TelafiSonDerle', 'Read-TelafiKilit', 'Enter-TelafiKilit', 'Test-TelafiDevam', 'Test-TelafiGeceYakin')
    It 'basarisiz derle gorevinin LastRunTime''i ve basarisiz telafi isareti taze sayilmaz' {
        $st = Join-Path $env:TEMP ('telafi-st-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force $st | Out-Null
        try {
            $paths = @{ ScrState = $st }
            $yakin = (Get-Date).AddHours(-1)
            (Get-TelafiSonDerle -Paths $paths -GorevBilgi ([pscustomobject]@{ LastRunTime = $yakin; LastTaskResult = 1 })) | Should Be ([datetime]::MinValue)
            (Get-TelafiSonDerle -Paths $paths -GorevBilgi ([pscustomobject]@{ LastRunTime = $yakin; LastTaskResult = 267009 })) | Should Be ([datetime]::MinValue)
            (Get-TelafiSonDerle -Paths $paths -GorevBilgi ([pscustomobject]@{ LastRunTime = $yakin; LastTaskResult = 0 })) | Should Be $yakin
            [IO.File]::WriteAllText((Join-Path $st 'telafi-son.json'), (@{ basarisiz = (Get-Date).ToString('o', [Globalization.CultureInfo]::InvariantCulture) } | ConvertTo-Json))
            (Get-TelafiSonDerle -Paths $paths -GorevBilgi $null) | Should Be ([datetime]::MinValue)
        } finally { Remove-Item -LiteralPath $st -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'derle duserse TELAFI_HATA, exit 1, bitti YAZILMAZ ve kilit birakilir' {
        $v = New-K8Vault
        try {
            $d = New-K8Durum $v; $z = New-K8Zincir $v 1
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'telafi.ps1') -Vault $v -Uygula -ZincirBetik $z -DurumDosya $d | Out-String)
            $LASTEXITCODE | Should Be 1
            $o | Should Match 'TELAFI_HATA derle kod=1'
            $o | Should Not Match 'TELAFI_OK'
            $j = Get-Content (Join-Path $v 'motor\scripts\.state\telafi-son.json') -Raw | ConvertFrom-Json
            [string]$j.bitti | Should Be ''
            [string]$j.basarisiz | Should Not Be ''
            (Test-Path (Join-Path $v 'motor\scripts\.state\telafi.lock')) | Should Be $false
            (Get-Content (Join-Path $v 'motor\scripts\.state\engine.log') -Raw) | Should Match 'derle basarisiz'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'derle basarili: tum zincir sirayla kosar, TELAFI_OK ve bitti yazilir' {
        $v = New-K8Vault
        try {
            $d = New-K8Durum $v; $z = New-K8Zincir $v 0
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'telafi.ps1') -Vault $v -Uygula -ZincirBetik $z -DurumDosya $d | Out-String)
            $LASTEXITCODE | Should Be 0
            $o | Should Match 'TELAFI_OK'
            (@(Get-Content (Join-Path $v 'cagri.txt')) -join ',') | Should Be 'derle,gom,bagla-uygula,topla-uygula,copcu,maliyet-tara'
            [string](Get-Content (Join-Path $v 'motor\scripts\.state\telafi-son.json') -Raw | ConvertFrom-Json).bitti | Should Not Be ''
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'adimlar arasinda gece gorevi baslarsa kalan adimlar birakilir' {
        $v = New-K8Vault
        try {
            $d = New-K8Durum $v; $z = New-K8Zincir $v 0 -GeceBaslat
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'telafi.ps1') -Vault $v -Uygula -ZincirBetik $z -DurumDosya $d | Out-String)
            (@(Get-Content (Join-Path $v 'cagri.txt')) -join ',') | Should Be 'derle'
            $o | Should Match 'kesildi@gom'
            $o | Should Match 'kalan adimlar birakildi'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'adim arasi kontrol: gece yakinsa ya da kosuyorsa durur, degilse devam' {
        $s = [datetime]'2026-12-09T10:00:00'
        (Test-TelafiDevam -Simdi $s -GeceKosuyor $false -SonrakiDerle $s.AddHours(10) -YakinSaat 2) | Should Be ''
        (Test-TelafiDevam -Simdi $s -GeceKosuyor $true -SonrakiDerle $null -YakinSaat 2) | Should Match 'kosmaya basladi'
        (Test-TelafiDevam -Simdi $s -GeceKosuyor $false -SonrakiDerle $s.AddMinutes(30) -YakinSaat 2) | Should Match 'yakinda'
    }
    It 'okunamayan ya da bos+taze kilit bayat sayilmaz ve silinmez' {
        $k = Join-Path $env:TEMP ('telafi-' + [guid]::NewGuid().ToString('N') + '.lock')
        try {
            [IO.File]::WriteAllText($k, '999991 2026-12-09T00:00:00')
            $tut = [IO.File]::Open($k, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
            try {
                (Read-TelafiKilit -Yol $k).Durum | Should Be 'canli'
                Enter-TelafiKilit -Yol $k | Should Be $false
            } finally { $tut.Dispose() }
            (Test-Path $k) | Should Be $true
            [IO.File]::WriteAllText($k, '')
            (Read-TelafiKilit -Yol $k).Durum | Should Be 'canli'
            Enter-TelafiKilit -Yol $k | Should Be $false
            (Test-Path $k) | Should Be $true
            [IO.File]::WriteAllText($k, '999991 2026-12-09T00:00:00')
            (Read-TelafiKilit -Yol $k).Durum | Should Be 'bayat'
        } finally { Remove-Item -LiteralPath $k -Force -ErrorAction SilentlyContinue }
    }
    It 'kilit alindiktan sonra karar yeniden verilir (metin sozlesmesi)' {
        $t = Get-Content (Join-Path $here 'telafi.ps1') -Raw
        $i1 = $t.IndexOf('if (-not (Enter-TelafiKilit -Yol $kilitF))')
        $i2 = $t.IndexOf('-KilitDolu $false', $i1)
        $i3 = $t.IndexOf('foreach ($z in $ZINCIR)', $i1)
        ($i1 -gt 0 -and $i2 -gt $i1 -and $i3 -gt $i2) | Should Be $true
    }
}

Describe 'gece-olc denetim duzeltmeleri' {
    Import-ScriptFunction (Join-Path $here 'gece-olc.ps1') @('Test-GoGerileme')
    It 'konu disi isabetleri basarili rank-1 degerine yuklemez' {
        $y = [pscustomobject]@{ vektorHazir=$true; vektor=@{ rank1=0.969 }; esik=0.8; gecti=$false
            cekimser=@{ oran=0.375; esik=0.25; vektorYanlis=0; kelimeYanlis=3; vaka=8 } }
        $r = Test-GoGerileme -Yeni $y -Kod 5
        $r.Gerileme | Should Be $true
        $r.Neden | Should Match 'cekimser.*0[.,]375.*0[.,]25'
        $r.Neden | Should Match 'kelime 3'
        $r.Neden | Should Not Match 'rank-1'
    }
    It 'birden fazla gercek hata nedenini birlikte bildirir' {
        $y = [pscustomobject]@{ vektorHazir=$true; vektor=@{ rank1=0.65 }; esik=0.8; gecti=$false; bozukSha=2; eskiHit=1 }
        $r = Test-GoGerileme -Yeni $y -Kod 5
        $r.Neden | Should Match 'rank-1.*<'
        $r.Neden | Should Match 'sha uyusmazligi 2'
        $r.Neden | Should Match 'eski.*1'
    }
    It 'vektor yoksa bile kelime raporundaki hatayi yenilenmedi sanmaz' {
        $y = [pscustomobject]@{ vektorHazir=$false; gecti=$false; bozukSha=1 }
        $r = Test-GoGerileme -Yeni $y -Kod 5
        $r.Neden | Should Match 'sha uyusmazligi 1'
        $r.Neden | Should Not Match 'yenilenmedi'
    }
    It 'olculemeyen gece onceki gerileme bayragini korur, kok neden buyumez' {
        $k = [pscustomobject]@{ gerileme = $true; neden = 'x; onceki gerileme SURUYOR (kok)'; kokNeden = 'kok' }
        $r = Test-GoGerileme -Onceki $null -Yeni $null -Kod 1 -Tol 0.05 -OncekiKayit $k
        $r.Gerileme | Should Be $true
        $r.Olculdu | Should Be $false
        $r.KokNeden | Should Be 'kok'
        (Test-GoGerileme -Onceki $null -Yeni $null -Kod 1 -Tol 0.05 -OncekiKayit ([pscustomobject]@{ gerileme = $false })).Gerileme | Should Be $false
        (Test-GoGerileme -Onceki $null -Yeni $null -Kod 124 -Tol 0.05 -OncekiKayit $k).Neden | Should Match 'zaman asimi'
    }
    It 'exit 5 rapor yenilenmese de gerilemedir' {
        $r = Test-GoGerileme -Onceki $null -Yeni $null -Kod 5 -Tol 0.05
        $r.Gerileme | Should Be $true
        $r.Neden | Should Match 'exit 5'
    }
    It 'asili olcum zaman asimiyla sonlandirilir, exit 0, onceki gerileme korunur' {
        $v = New-K8Vault
        try {
            $st = Join-Path $v 'motor\scripts\.state'
            [IO.File]::WriteAllText((Join-Path $st 'geri-getirme-gerileme.json'), (@{ gerileme = $true; neden = 'vektor rank-1 0.95 -> 0.81'; kokNeden = 'vektor rank-1 0.95 -> 0.81' } | ConvertTo-Json))
            $sahte = Join-Path $v 'asili-olc.ps1'
            [IO.File]::WriteAllText($sahte, "param([string]`$Vault)`r`nStart-Sleep -Seconds 60`r`nexit 0`r`n")
            $sw = [Diagnostics.Stopwatch]::StartNew()
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'gece-olc.ps1') -Vault $v -OlcBetik $sahte -ZamanAsimiSn 10 | Out-Null
            $LASTEXITCODE | Should Be 0
            ($sw.Elapsed.TotalSeconds -lt 40) | Should Be $true
            $g = Get-Content (Join-Path $st 'geri-getirme-gerileme.json') -Raw | ConvertFrom-Json
            $g.kod | Should Be 124
            $g.gerileme | Should Be $true
            $g.kokNeden | Should Be 'vektor rank-1 0.95 -> 0.81'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'zamanli-kos gom makbuzunu olcumden ONCE yazar' {
        $t = Get-Content (Join-Path $here 'zamanli-kos.ps1') -Raw
        $t.IndexOf("-Script 'zamanli' -Outcome `$(if (`$kod -eq 0)") | Should BeLessThan $t.IndexOf('gece-olc.ps1')
    }
}

Describe 'konsolide denetim duzeltmeleri' {
    Import-ScriptFunction (Join-Path $here 'konsolide.ps1') @('Remove-KonsolideBaglanti', 'Remove-KonsolideIlgiliSatir', 'Remove-KonsolideIndexSatir')
    $sahteModel = {
        param([string]$V, [string]$EkYaz = '')
        $f = Join-Path $V 'sahte-model.ps1'
        $ek = if ($EkYaz) { "Add-Content -LiteralPath (Join-Path `$Vault '86-compiled\concepts\$EkYaz.md') -Value 'araya giren derleme'" } else { '' }
        [IO.File]::WriteAllText($f, ("param([string]`$Prompt, [string]`$Vault)`r`n$ek`r`n" +
                '$m = [regex]::Match($Prompt, ''(?s)<not>\r?\n(.*)\r?\n</not>'')' + "`r`n" +
                '[regex]::Replace($m.Groups[1].Value, ''(?m)^##[ \t]*Guncelleme.*$'', '''')' + "`r`n"))
        return $f
    }
    It 'baglanti duz metne doner; Ilgili ve index satirlari yalniz hedef slug icin atilir' {
        (Remove-KonsolideBaglanti -Metin 'x [[b2]] y [[concepts/b2|takma]] z [[b20]] [[a2#bas]]' -Slug @('a2', 'b2')) | Should Be 'x b2 y takma z [[b20]] a2'
        $il = Remove-KonsolideIlgiliSatir -Ilgili "## Ilgili notlar`n`n- [[b2]] - yakinlik 0.8`n- [[b20]] - yakinlik 0.7" -Slug @('b2')
        $il | Should Not Match '\[\[b2\]\]'
        $il | Should Match '\[\[b20\]\]'
        $idx = Join-Path $env:TEMP ('idx-' + [guid]::NewGuid().ToString('N') + '.md')
        try {
            [IO.File]::WriteAllText($idx, "# Index`n- [[concepts/a2]] a`n- [[concepts/b2|B]] b`n- [[concepts/b20]] c`n")
            (Remove-KonsolideIndexSatir -IdxF $idx -Slug @('b2')) | Should Be 1
            [IO.File]::ReadAllText($idx) | Should Be "# Index`n- [[concepts/a2]] a`n- [[concepts/b20]] c`n"
        } finally { Remove-Item -LiteralPath $idx -Force -ErrorAction SilentlyContinue }
    }
    It 'yol nitelikli insan baglantisi sayilir (cift atlanir)' {
        $v = New-K8Vault
        try {
            New-K8Not $v 'a1' "# a1`n`nbir"
            New-K8Not $v 'b1' "# b1`n`niki"
            New-Item -ItemType Directory -Force (Join-Path $v '40-knowledge') | Out-Null
            [IO.File]::WriteAllText((Join-Path $v '40-knowledge\k.md'), "bkz [[86-compiled/concepts/b1.md|B]]")
            [IO.File]::WriteAllText((Join-Path $v '86-compiled\denetim-2026-12-06.md'), "- [[concepts/a1]] <-> [[concepts/b1]] - cos 0.83 [vektor]`n")
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'konsolide.ps1') -Vault $v -Is birlestir | Out-String)
            $o | Should Match "b1'ye 1 insan baglantisi"
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'birlestir uygula: B arsive tasinir, index.md ve A''daki B baglantilari temizlenir, hicbir dosya silinmez' {
        $v = New-K8Vault
        try {
            $uzun = 'ortak bilgi ' * 15
            New-K8Not $v 'a2' "# a2`n`n$uzun [[b2]] ve [[c]]`n`n## Ilgili notlar`n`n- [[b2]] - yakinlik 0.8`n- [[c]] - yakinlik 0.7"
            New-K8Not $v 'b2' "# b2`n`n$uzun [[a2]] ve [[d]]"
            New-K8Not $v 'b20' "# b20`n`nbaska"
            [IO.File]::WriteAllText((Join-Path $v '86-compiled\index.md'), "# Index`n- [[concepts/a2]] a`n- [[concepts/b2]] b`n- [[concepts/b20]] c`n")
            [IO.File]::WriteAllText((Join-Path $v '86-compiled\denetim-2026-12-06.md'), "- [[concepts/a2]] <-> [[concepts/b2]] - cos 0.86 [vektor]`n")
            $m = & $sahteModel $v
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'konsolide.ps1') -Vault $v -Is birlestir -Uygula -ModelBetik $m | Out-String)
            $o | Should Match 'birlestir a2 <- b2: TAMAM'
            $a = [IO.File]::ReadAllText((Join-Path $v '86-compiled\concepts\a2.md'))
            $a | Should Not Match '\[\[b2'
            $a | Should Not Match '\[\[a2'
            $a | Should Match '\[\[c\]\] - yakinlik 0.7'
            $a | Should Match '\[\[d\]\]'
            (Test-Path (Join-Path $v '86-compiled\concepts\b2.md')) | Should Be $false
            (Test-Path (Join-Path $v '90-archive\86-compiled\concepts\b2.md')) | Should Be $true
            [IO.File]::ReadAllText((Join-Path $v '86-compiled\index.md')) | Should Be "# Index`n- [[concepts/a2]] a`n- [[concepts/b20]] c`n"
            @(Get-ChildItem (Join-Path $v '90-archive\86-compiled\konsolide') -Recurse -File).Count | Should Be 2
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'model cagrisi sirasinda degisen not atlanir ve ezilmez' {
        $v = New-K8Vault
        try {
            $govde = "# a3`n`nana metin`n" + ((1..5 | ForEach-Object { "`n## Guncelleme 2026-10-0$_`n`nkanit $_ " + ('ayrintili gozlem ' * 6) + "`n" }) -join '')
            New-K8Not $v 'a3' $govde
            $m = & $sahteModel $v 'a3'
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'konsolide.ps1') -Vault $v -Is katla -Uygula -ModelBetik $m | Out-String)
            $o | Should Match 'not degisti - ATLANDI'
            $a = [IO.File]::ReadAllText((Join-Path $v '86-compiled\concepts\a3.md'))
            $a | Should Match 'araya giren derleme'
            $a | Should Match '## Guncelleme 2026-10-05'
            (Test-Path (Join-Path $v '90-archive')) | Should Be $false
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'katla uygula (sahte model): Guncelleme bolumleri katlanir, orijinal arsivde' {
        $v = New-K8Vault
        try {
            $govde = "# a4`n`nana metin [[x]]`n" + ((1..5 | ForEach-Object { "`n## Guncelleme 2026-10-0$_`n`nkanit $_ " + ('ayrintili gozlem ' * 6) + "`n" }) -join '')
            New-K8Not $v 'a4' $govde
            $m = & $sahteModel $v
            $o = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'konsolide.ps1') -Vault $v -Is katla -Uygula -ModelBetik $m | Out-String)
            $o | Should Match 'katla a4: TAMAM'
            [IO.File]::ReadAllText((Join-Path $v '86-compiled\concepts\a4.md')) | Should Not Match '## Guncelleme'
            @(Get-ChildItem (Join-Path $v '90-archive\86-compiled\konsolide') -Recurse -File).Count | Should Be 1
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'emekli plan asamasinda HER ZAMAN kuru; yazma yalniz uygulama blogunda' {
        $t = Get-Content (Join-Path $here 'konsolide.ps1') -Raw
        $t | Should Match "\{ \`$plan\.emekli = Invoke-KonsolideEmekli \`$false \}"
        $iUy = $t.IndexOf('if ($Uygula) {')
        $iYaz = $t.IndexOf('Invoke-KonsolideEmekli $true')
        ($iUy -gt 0 -and $iYaz -gt $iUy) | Should Be $true
        $t | Should Not Match "if \(\`$Uygula\) \{ \`$bArg \+= '-Uygula' \}"
    }
}

Describe 'ara arsiv on-goruntuleri' {
    It 'on-goruntu ve canli karsiligi olan slug listelenmez; slug bir kez; baslik satir sonu tasimaz' {
        $v = New-K8Vault
        try {
            $ad = Join-Path $v '90-archive\86-compiled\concepts'
            New-Item -ItemType Directory -Force $ad | Out-Null
            New-K8Not $v 'canli' "# canli`n`nzebercet canli"
            [IO.File]::WriteAllText((Join-Path $ad 'canli.20261201-031500.md'), "---`r`ntitle: `"Canli eski`"`r`nstatus: `"superseded`"`r`n---`r`n`r`nzebercet eski`r`n")
            [IO.File]::WriteAllText((Join-Path $ad 'emekli.md'), "---`r`ntitle: `"Emekli Not`"`r`nstatus: `"active`"`r`n---`r`n`r`nzebercet emekli`r`n")
            [IO.File]::WriteAllText((Join-Path $ad 'emekli.20261101-031500.md'), "---`r`ntitle: `"Emekli eski`"`r`nstatus: `"superseded`"`r`n---`r`n`r`nzebercet emekli eski`r`n")
            [IO.File]::WriteAllText((Join-Path $ad 'birlesmis.20261205-101010.md'), "---`r`ntitle: `"Birlesmis`"`r`nstatus: `"active`"`r`n---`r`n`r`nzebercet birlesmis`r`n")
            $j = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'ara.ps1') -Vault $v -Sorgu 'zebercet' -Bolum kavram -Json | Out-String) | ConvertFrom-Json
            $ids = @($j.arsiv | ForEach-Object { $_.id } | Sort-Object)
            ($ids -join ',') | Should Be 'birlesmis,emekli'
            (@($j.arsiv | Where-Object { $_.id -eq 'emekli' })[0].baslik) | Should Be 'Emekli Not'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
