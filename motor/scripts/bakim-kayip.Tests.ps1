# Bakim betikleri: temizlikci is tasiyan depoyu silmez, bahcivan canli notu indeksten dusurmez, kullanim olcemedigini saymaz.
# Gercek betikler, sahte kasa ve sahte kullanici klasoru.
$here = $PSScriptRoot
$u = New-Object System.Text.UTF8Encoding($false)

Describe 'bakim: kayip' {
    $ortam = @{}; foreach ($n in 'USERPROFILE', 'LOCALAPPDATA', 'BEYIN_VAULT', 'CODEX_HOME', 'CLAUDE_CONFIG_DIR') { $ortam[$n] = [Environment]::GetEnvironmentVariable($n) }
    $kok = (Get-Item -LiteralPath $TestDrive).FullName
    $v = Join-Path $kok 'kasa'; $ev = Join-Path $kok 'ev'
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts\.state'), (Join-Path $v '86-compiled\concepts'), (Join-Path $v '40-knowledge'), (Join-Path $ev 'local'), (Join-Path $ev '.claude\projects\p1') | Out-Null
    Copy-Item (Join-Path $here '..\hooks\*.ps1'), (Join-Path $here '..\hooks\*.json') (Join-Path $v 'motor\hooks')
    Copy-Item (Join-Path $here '*.ps1') (Join-Path $v 'motor\scripts')
    BeforeEach { $env:USERPROFILE = $ev; $env:LOCALAPPDATA = Join-Path $ev 'local'; $env:BEYIN_VAULT = $v; $env:CODEX_HOME = Join-Path $ev '.codex'; $env:CLAUDE_CONFIG_DIR = '' }
    AfterEach { foreach ($n in $ortam.Keys) { [Environment]::SetEnvironmentVariable($n, $ortam[$n]) } }
    function Kos([string]$Betik, [string[]]$Ek) { (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $v "motor\scripts\$Betik") -Vault $v @Ek 2>&1 | Out-String) }
    function G([string]$Yer, [string[]]$A) { $eap = $ErrorActionPreference; $ErrorActionPreference = 'SilentlyContinue'; & git -C $Yer -c user.name=a -c user.email=a -c core.hooksPath= @A 2>$null | Out-Null; $ErrorActionPreference = $eap }
    function Yeni-Depo([string]$Yer) { New-Item -ItemType Directory -Force -Path $Yer | Out-Null; G $Yer @('init', '-q'); [IO.File]::WriteAllText((Join-Path $Yer 'a.txt'), 'x', $u); G $Yer @('add', '-A'); G $Yer @('commit', '-qm', 'ilk') }
    function Eskit([string]$Yer) { $o = (Get-Date).AddDays(-30); Get-ChildItem -LiteralPath $Yer -Recurse -Force | ForEach-Object { if (-not $_.PSIsContainer) { $_.Attributes = 'Normal' }; $_.LastWriteTime = $o }; (Get-Item -LiteralPath $Yer -Force).LastWriteTime = $o }

    It 'copcu: icinde depo olan klasoru silmez, bos cikti klasorunu siler' {
        $r = Join-Path $kok 'is1\repo'; Yeni-Depo $r
        [IO.File]::WriteAllText((Join-Path $r '.gitignore'), "output/`ntmp/`ntemp/`n", $u); G $r @('add', '-A'); G $r @('commit', '-qm', 'yok say')
        Yeni-Depo (Join-Path $r 'tmp\derin\klon')
        New-Item -ItemType Directory -Force -Path (Join-Path $r 'output'), (Join-Path $r 'temp\c.git') | Out-Null; [IO.File]::WriteAllText((Join-Path $r 'output\f.txt'), 'f', $u)
        G (Join-Path $r 'temp\c.git') @('init', '-q', '--bare')
        # 260 karakteri asan yol 'okunamadi' sayilip silinebilir klasoru tutmamali
        $uzun = '\\?\' + (Join-Path $r 'output') + ('\' + ('u' * 60)) * 4; [void][IO.Directory]::CreateDirectory($uzun)
        Eskit (Join-Path $r 'tmp'); Eskit (Join-Path $r 'temp'); (Get-Item (Join-Path $r 'output\f.txt')).LastWriteTime = (Get-Date).AddDays(-30)
        $c = Kos 'copcu.ps1' @('-Kok', (Join-Path $kok 'is1'), '-MinMB', '0', '-Uygula')
        Test-Path -LiteralPath (Join-Path $r 'tmp\derin\klon\a.txt') | Should Be $true
        Test-Path -LiteralPath (Join-Path $r 'temp\c.git\HEAD') | Should Be $true
        Test-Path -LiteralPath (Join-Path $r 'output') | Should Be $false
        $c | Should Match 'ic-repo'
    }
    It 'copcu: dalsiz commit ya da yok sayilan yerel dosya tasiyan worktree kalir, bos olan kalkar' {
        $r = Join-Path $kok 'is2\repo'; Yeni-Depo $r
        [IO.File]::WriteAllText((Join-Path $r '.gitignore'), ".claude/`nyerel.db`n", $u); G $r @('add', '-A'); G $r @('commit', '-qm', 'yok say')
        $w = Join-Path $r '.claude\worktrees'
        G $r @('worktree', 'add', '-q', '--detach', (Join-Path $w 'dalsiz')); [IO.File]::WriteAllText((Join-Path $w 'dalsiz\is.txt'), 'is', $u); G (Join-Path $w 'dalsiz') @('add', '-A'); G (Join-Path $w 'dalsiz') @('commit', '-qm', 'dalsiz is')
        G $r @('worktree', 'add', '-q', '-b', 'd1', (Join-Path $w 'yerel')); [IO.File]::WriteAllText((Join-Path $w 'yerel\yerel.db'), 'veri', $u)
        G $r @('worktree', 'add', '-q', '-b', 'd2', (Join-Path $w 'bos'))
        foreach ($x in 'dalsiz', 'yerel', 'bos') { Eskit (Join-Path $w $x) }
        $null = Kos 'copcu.ps1' @('-Kok', (Join-Path $kok 'is2'), '-MinMB', '0', '-Uygula')
        Test-Path -LiteralPath (Join-Path $w 'dalsiz\is.txt') | Should Be $true
        Test-Path -LiteralPath (Join-Path $w 'yerel\yerel.db') | Should Be $true
        Test-Path -LiteralPath (Join-Path $w 'bos') | Should Be $false
    }
    It 'bahcivan: onek adli canli notun satiri kalir, tablodan bagli not olu sayilmaz' {
        $cd = Join-Path $v '86-compiled\concepts'
        foreach ($n in 'api', 'api-design', 'tablo-bagli') { [IO.File]::WriteAllText((Join-Path $cd "$n.md"), "---`ncreated: `"2025-01-01`"`n---`n# $n`nmetin`n", $u) }
        [IO.File]::WriteAllText((Join-Path $v '40-knowledge\k.md'), "[[concepts/api-design]]`n`n| a | b |`n|---|---|`n| [[concepts/tablo-bagli\|Tablo]] | x |`n", $u)
        [IO.File]::WriteAllText((Join-Path $v '86-compiled\index.md'), "# indeks`n- [[concepts/api|Api]] - olu`n- [[concepts/api-design|Tasarim]] - bkz [[concepts/api|Api]]`n- [[concepts/tablo-bagli|Tablo]] - canli`n", $u)
        . (Join-Path $v 'motor\hooks\lib.ps1'); $p = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $p.Makbuz | Out-Null
        [IO.File]::WriteAllText((Join-Path $p.Makbuz ((Get-Date).AddDays(-100).ToString('yyyy-MM-dd') + '.jsonl')), '', $u)
        $null = Kos 'bahcivan.ps1' @('-Bolum', 'kavram', '-Uygula')
        $i = [IO.File]::ReadAllText((Join-Path $v '86-compiled\index.md'))
        Test-Path (Join-Path $cd 'api.md') | Should Be $false
        Test-Path (Join-Path $cd 'tablo-bagli.md') | Should Be $true
        $i | Should Not Match '(?m)^- \[\[concepts/api\|'
        $i | Should Match '(?m)^- \[\[concepts/api-design\|'
        $i | Should Match 'tablo-bagli'
    }
    It 'kullanim: yalniz adi anilan not sayilir, okunamayacak kadar buyuk dokum olculdu sayilmaz' {
        . (Join-Path $v 'motor\hooks\lib.ps1'); $p = Get-BeyinPaths -Vault $v
        New-Item -ItemType Directory -Force -Path $p.Makbuz | Out-Null
        $a = '11111111-2222-3333-4444-555555555555'; $b = '21111111-2222-3333-4444-555555555555'
        $mk = foreach ($s in $a, $b) { @{ v = 1; ts = (Get-Date).AddHours(-2).ToString('o'); script = 'retrieval'; agent = 'claude'; key = $s; outcome = 'ENJEKSIYON'; concepts = @('api-design.md') } | ConvertTo-Json -Compress }
        [IO.File]::WriteAllText((Join-Path $p.Makbuz ((Get-Date).ToString('yyyy-MM-dd') + '.jsonl')), (($mk -join "`n") + "`n"), $u)
        $pj = Join-Path $ev '.claude\projects\p1'
        [IO.File]::WriteAllText((Join-Path $pj "$a.jsonl"), '{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"api-design.md notuna gore"}]}}' + "`n", $u)
        $fs = [IO.File]::Create((Join-Path $pj "$b.jsonl")); try { $fs.SetLength(65MB) } finally { $fs.Dispose() }
        $o = Kos 'kullanim.ps1' @('-Json'); Remove-Item (Join-Path $pj "$b.jsonl")
        $j = $o.Substring($o.IndexOf('{')) | ConvertFrom-Json
        $j.anildi | Should Be 1
        $j.olculen | Should Be 1
        $j.transkriptYok | Should Be 1
    }
    It 'sema-goc: UTF-8 olmayan notu bozmaz, atlar' {
        New-Item -ItemType Directory -Force -Path (Join-Path $v '85-daylogs') | Out-Null
        $f = Join-Path $v '85-daylogs\2020-01-03.md'
        $bayt = [Text.Encoding]::GetEncoding(1254).GetBytes("---`ntitle: `"G" + [char]0xFC + "nl" + [char]0xFC + "k`"`ntype: `"daylog`"`n---`n`n" + [char]0x15F + [char]0x131 + "k`n")
        [IO.File]::WriteAllBytes($f, $bayt)
        $c = Kos 'sema-goc.ps1' @('-Uygula')
        [Convert]::ToBase64String([IO.File]::ReadAllBytes($f)) | Should Be ([Convert]::ToBase64String($bayt))
        $c | Should Match 'ATLANDI'
    }
    It 'koseli parantezli kasa yolunda alt surec baslar; 429 yalniz tek basina kota sayilir' {
        . (Join-Path $v 'motor\hooks\lib.ps1')
        $k = Join-Path $kok 'kasa[1]'; [void][IO.Directory]::CreateDirectory($k)
        $isaret = Join-Path $kok 'basladi.txt'; $b = Join-Path $kok 'isaret.ps1'
        [IO.File]::WriteAllText($b, "[IO.File]::WriteAllText('$isaret', (Get-Location).ProviderPath)", $u)
        Start-BeyinScript -ScriptPath $b -Vault $k | Should Be $true
        for ($i = 0; $i -lt 100 -and -not (Test-Path -LiteralPath $isaret); $i++) { Start-Sleep -Milliseconds 100 }
        Test-Path -LiteralPath $isaret | Should Be $true
        (Get-BeyinFailDetail -Result @{ Ok = $false; ExitCode = 1; Err = 'connect 127.0.0.1:54290 refused'; Out = '{"duration_ms":4291}' }) | Should Not Match 'KOTA'
        (Get-BeyinFailDetail -Result @{ Ok = $false; ExitCode = 1; Err = 'API Error: 429 too fast'; Out = '' }) | Should Match 'KOTA'
    }
}
