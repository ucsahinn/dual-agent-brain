# boru-hatti-1107.Tests.ps1 - 1.10.7 boru hatti: kapasite canli isci, takim/worktree raporu, bakim uyarisi,
# kanca derleme yedek kapisi, kavram sogumasi, ozet bayragi, bagla degismedi, compile top-K/aralik, flush BOS.
#   powershell -NoProfile -Command "Import-Module Pester -MaximumVersion 3.99; Invoke-Pester -Script 'motor/scripts/boru-hatti-1107.Tests.ps1'"
$here = $PSScriptRoot
$hooks = Join-Path (Split-Path $here -Parent) 'hooks'
. (Join-Path $hooks 'lib.ps1')

function New-BhVault {
    $v = Join-Path $env:TEMP ('beyin-bh7-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\scripts\.state\team-runs'), (Join-Path $v 'motor\scripts\.state\codex-kanal'), (Join-Path $v '.brain\backups') | Out-Null
    return $v
}
function Import-ScriptFunction([string]$Path, [string[]]$Names) {
    $ast = [Management.Automation.Language.Parser]::ParseFile($Path, [ref]$null, [ref]$null)
    foreach ($n in $Names) {
        $fd = $ast.Find({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $n }, $true)
        if (-not $fd) { throw "fonksiyon yok: $n" }
        . ([scriptblock]::Create($fd.Extent.Text.Replace("function $n", "function global:$n")))
    }
}

Describe 'kapasite: canli isciler dusulur' {
    It 'yasayan kanal iscisi ve kosan takim iscisi sayilir; kapali/olu/bitmis sayilmaz' {
        $v = New-BhVault
        try {
            $kp = Get-BeyinPaths -Vault $v
            @{ Status = 'running'; RootPid = $PID } | ConvertTo-Json | Set-Content (Join-Path $v 'motor\scripts\.state\codex-kanal\CK-1.json')
            @{ Status = 'closed'; RootPid = $PID } | ConvertTo-Json | Set-Content (Join-Path $v 'motor\scripts\.state\codex-kanal\CK-2.json')
            @{ Status = 'running'; RootPid = 999991 } | ConvertTo-Json | Set-Content (Join-Path $v 'motor\scripts\.state\codex-kanal\CK-3.json')
            @{ status = 'running'; maxWorkers = 3; workers = @(@{ status = 'running' }, @{ status = 'running' }, @{ status = 'done' }) } | ConvertTo-Json -Depth 3 | Set-Content (Join-Path $v 'motor\scripts\.state\team-runs\R1.json')
            @{ status = 'aborted'; maxWorkers = 4 } | ConvertTo-Json | Set-Content (Join-Path $v 'motor\scripts\.state\team-runs\R2.json')
            $c = Get-BeyinCanliIsci -Paths $kp
            $c.Kanal | Should Be 1
            $c.Takim | Should Be 2
            $c.Toplam | Should Be 3
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'takim/worktree raporu ve bakim uyarisi (yalniz okur)' {
    It 'durdurulmus kosu ve eski worktree sayilir, hicbir sey silinmez' {
        $v = New-BhVault
        $wt = Join-Path $v 'wt-eski'
        New-Item -ItemType Directory -Force -Path (Join-Path $wt 'TASK-1') | Out-Null
        Set-Content (Join-Path $wt 'TASK-1\.git') 'gitdir: x'
        (Get-Item $wt).LastWriteTime = (Get-Date).AddDays(-10)
        try {
            $kp = Get-BeyinPaths -Vault $v
            @{ status = 'aborted'; worktreeRoot = $wt } | ConvertTo-Json | Set-Content (Join-Path $v 'motor\scripts\.state\team-runs\R3.json')
            @{ status = 'failed' } | ConvertTo-Json | Set-Content (Join-Path $v 'motor\scripts\.state\team-runs\R4.json')
            $r = Get-BeyinTakimWorktreeRaporu -Paths $kp
            $r.Iptal | Should Be 1; $r.Basarisiz | Should Be 1; $r.EskiWorktree | Should Be 1
            (Test-Path $wt) | Should Be $true
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'yalniz gorev raporu kalan kok worktree sayilmaz' {
        $v = New-BhVault
        $wt = Join-Path $v 'wt-rapor'; New-Item -ItemType Directory -Force -Path $wt | Out-Null
        Set-Content (Join-Path $wt '.TASK-1.final.json') '{}'; (Get-Item $wt).LastWriteTime = (Get-Date).AddDays(-10)
        try {
            @{ status = 'completed'; worktreeRoot = $wt } | ConvertTo-Json | Set-Content (Join-Path $v 'motor\scripts\.state\team-runs\R5.json')
            $r = Get-BeyinTakimWorktreeRaporu -Paths (Get-BeyinPaths -Vault $v)
            $r.KalanWorktree | Should Be 0; $r.EskiWorktree | Should Be 0
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'basarisiz deneme derlemeyi taze gostermez: kanit derleme-basari.txt' {
        $v = New-BhVault
        try {
            $kp = Get-BeyinPaths -Vault $v
            $bf = Join-Path $kp.ScrState 'derleme-basari.txt'; Set-Content $bf 'x'; (Get-Item $bf).LastWriteTime = (Get-Date).AddHours(-30)
            Set-Content (Join-Path $kp.ScrState 'compiled_daylogs.txt') 'yeni deneme'
            (Get-BeyinDerlemeBasariDosyasi -Paths $kp) | Should Be $bf
            (Get-BeyinBakimUyarisi -Paths $kp) | Should Match 'derleme 30 saattir'
            Remove-Item -LiteralPath $bf
            (Get-BeyinDerlemeBasariDosyasi -Paths $kp) | Should Match 'compiled_daylogs'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'yedek > 7 gun ve derleme > 26 saat uyari verir; tazeyse bos' {
        $v = New-BhVault
        try {
            $kp = Get-BeyinPaths -Vault $v
            $y = Join-Path $v '.brain\backups\beyin-20990101'; New-Item -ItemType Directory -Force $y | Out-Null; Set-Content (Join-Path $y 'TAMAM.txt') 'x'
            (Get-Item $y).LastWriteTime = (Get-Date).AddDays(-9)
            $cf = Join-Path $v 'motor\scripts\.state\compiled_daylogs.txt'; Set-Content $cf 'x'; (Get-Item $cf).LastWriteTime = (Get-Date).AddHours(-30)
            $u = Get-BeyinBakimUyarisi -Paths $kp
            $u | Should Match 'son tam yedek 9 gun'
            $u | Should Match 'derleme 30 saattir'
            (Get-Item $y).LastWriteTime = Get-Date; (Get-Item $cf).LastWriteTime = Get-Date
            Get-BeyinBakimUyarisi -Paths $kp | Should Be ''
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'kanca derlemesi yalniz yedek yol: son 24 saatte derleme varsa tetiklenmez' {
        $v = New-BhVault
        try {
            $kp = Get-BeyinPaths -Vault $v
            Test-BeyinDerlemeYedekGerekli -Paths $kp | Should Be $true
            $cf = Join-Path $v 'motor\scripts\.state\compiled_daylogs.txt'; Set-Content $cf 'x'
            Test-BeyinDerlemeYedekGerekli -Paths $kp | Should Be $false
            (Get-Item $cf).LastWriteTime = (Get-Date).AddHours(-25)
            Test-BeyinDerlemeYedekGerekli -Paths $kp | Should Be $true
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'kavram sogumasi ve ozet bayragi' {
    It 'baska oturuma 6 saat icinde basilan not sogumada; ayni oturum ve suresi gecen degil; dosya ordinal sirali' {
        $v = New-BhVault
        try {
            $kp = Get-BeyinPaths -Vault $v
            $simdi = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            Add-BeyinKavramSoguma -Paths $kp -Dosyalar @('b-not.md', 'a-not.md') -SessionKey 'S1' -Simdi $simdi
            $h = Get-BeyinKavramSoguma -Paths $kp
            Test-BeyinKavramSogumada -Harita $h -Dosya 'a-not.md' -SessionKey 'S2' -Saat 6 -Simdi ($simdi + 60) | Should Be $true
            Test-BeyinKavramSogumada -Harita $h -Dosya 'a-not.md' -SessionKey 'S1' -Saat 6 -Simdi ($simdi + 60) | Should Be $false
            Test-BeyinKavramSogumada -Harita $h -Dosya 'a-not.md' -SessionKey 'S2' -Saat 6 -Simdi ($simdi + 7 * 3600) | Should Be $false
            Test-BeyinKavramSogumada -Harita $h -Dosya 'a-not.md' -SessionKey 'S2' -Saat 0 | Should Be $false
            (Get-Content (Join-Path $v 'motor\scripts\.state\kavram-soguma.tsv'))[0] | Should Match '^a-not\.md\t'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'BEYIN_OZET_AYAR_KAYNAK yalniz gecerli degerle --setting-sources ekler (bos: otomatik)' {
        $eski = $env:BEYIN_OZET_AYAR_KAYNAK
        try {
            $env:BEYIN_OZET_AYAR_KAYNAK = $null
            $eskiKok = $env:CLAUDE_CONFIG_DIR; $env:CLAUDE_CONFIG_DIR = Join-Path $TestDrive 'claude-kok'
            try {
                New-Item -ItemType Directory -Force -Path $env:CLAUDE_CONFIG_DIR | Out-Null
                (Get-BeyinClaudeArgs -Model haiku) | Should Match '--setting-sources local --disable-slash-commands$'
                # Giris ya da saglayici ayari settings.json'dan geliyorsa kullanici kaynagi dusurulmez.
                foreach ($j in '{"apiKeyHelper":"x"}', '{"env":{"ANTHROPIC_BASE_URL":"x"}}', '{"env":{"CLAUDE_CODE_USE_BEDROCK":"1"}}',
                    '{"cleanupPeriodDays":99999}', '{"modelOverrides":{}}', '{"env":{"DISABLE_TELEMETRY":"1"}}', '{"env":{"NO_PROXY":"x"}}', '{"env":{"CLOUD_ML_REGION":"x"}}', '{"proxyAuthHelper":"x"}') {
                    [IO.File]::WriteAllText((Join-Path $env:CLAUDE_CONFIG_DIR 'settings.json'), $j)
                    (Get-BeyinClaudeArgs -Model haiku) | Should Not Match 'setting-sources'
                }
                [IO.File]::WriteAllText((Join-Path $env:CLAUDE_CONFIG_DIR 'settings.json'), '{"model":"opus"}')
                (Get-BeyinClaudeArgs -Model haiku) | Should Match 'setting-sources local'
            } finally { $env:CLAUDE_CONFIG_DIR = $eskiKok }
            $env:BEYIN_OZET_AYAR_KAYNAK = 'local'
            (Get-BeyinClaudeArgs -Model haiku) | Should Match '--setting-sources local --disable-slash-commands$'
            $env:BEYIN_OZET_AYAR_KAYNAK = 'local; rm'
            (Get-BeyinClaudeArgs -Model haiku) | Should Not Match 'setting-sources'
        } finally { $env:BEYIN_OZET_AYAR_KAYNAK = $eski }
    }
}

Describe 'bagla, compile, flush' {
    $bagla = Join-Path $here 'bagla.ps1'
    $ast = [Management.Automation.Language.Parser]::ParseFile($bagla, [ref]$null, [ref]$null)
    foreach ($ad in 'BOLUM_BASLIK', 'BOLUM_NOT') {
        $as = $ast.Find({ param($a) $a -is [Management.Automation.Language.AssignmentStatementAst] -and $a.Left.Extent.Text -eq "`$$ad" }, $true)
        if ($as) { . ([scriptblock]::Create($as.Extent.Text.Replace("`$$ad", "`$global:$ad"))) }
    }
    Import-ScriptFunction $bagla @('Get-BaglaBolum', 'Get-BaglaElYazisi', 'Get-BaglaMaskeliGovde', 'New-BaglaGovde')
    Import-ScriptFunction (Join-Path $here 'compile.ps1') @('Select-CompileSlugListesi')

    It 'bagla: yalniz skor/sira metni degisti (ayni slug kumesi) -> degismedi, govde aynen kalir' {
        $ilk = New-BaglaGovde -Govde "# Not`n`ngovde metni" -Maddeler @('- [[b-not]] (0.81)', '- [[a-not]] (0.77)')
        $ilk.Durum | Should Be 'eklendi'
        $iki = New-BaglaGovde -Govde $ilk.Govde -Maddeler @('- [[a-not]] (0.79)', '- [[b-not]] (0.80)')
        $iki.Durum | Should Be 'degismedi'
        $iki.Govde | Should Be $ilk.Govde
        (New-BaglaGovde -Govde $ilk.Govde -Maddeler @('- [[c-not]] (0.9)')).Durum | Should Be 'tazelendi'
    }
    It 'compile: not sayisi K altindaysa hepsi; ustundeyse kelime yedegiyle korpusa yakin olanlar once' {
        $global:p = Get-BeyinPaths -Vault (New-BhVault); $global:Vault = $global:p.Vault
        try {
            @(Select-CompileSlugListesi -Names @('a.md', 'b.md') -Corpus 'x' -K 5).Count | Should Be 2
            $adlar = @(1..20 | ForEach-Object { "alakasiz-konu-$_.md" }) + @('kapasite-harness-onay.md')
            $s = @(Select-CompileSlugListesi -Names $adlar -Corpus 'bugun kapasite harness onay kapisini duzelttik' -K 3)
            $s.Count | Should Be 3
            $s[0] | Should Be 'kapasite-harness-onay.md'
        } finally { Remove-Item -LiteralPath $global:Vault -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'compile: tavani asan gun araliklarla islenir, son araliga kadar isaretlenmez (kaynak kontrolu)' {
        $src = [IO.File]::ReadAllText((Join-Path $here 'compile.ps1'))
        $src | Should Match 'CompileAralikIlerle\[\$l\.Name\]'
        $src | Should Not Match 'Add-BeyinSeenDaylogs -Paths \$p -Names @\(\$logs'
        $src | Should Not Match 'tek basina korpus tavanini asti, kirpildi'
    }
    It 'flush: FLUSH_BOS (Turkce S harfiyle de) da bos sayilir; ozet icindeki kelime sayilmaz' {
        $src = [IO.File]::ReadAllText((Join-Path $here 'flush.ps1'))
        $m = [regex]::Match($src, "if \(\`$summary -match '(?<rx>[^']+)' -and \`$summary -cmatch '(?<rx2>[^']+)'\)")
        $m.Success | Should Be $true
        $rx = $m.Groups['rx'].Value; $rx2 = $m.Groups['rx2'].Value
        foreach ($x in @('FLUSH_BOS', (' FLUSH_BO' + [char]0x015E + ' '))) { ($x -match $rx -and $x -cmatch $rx2) | Should Be $true }
        ('ozet: FLUSH_BOS dedi' -match $rx) | Should Be $false
    }
}
