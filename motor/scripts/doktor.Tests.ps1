# doktor.Tests.ps1 - doktor.ps1'in yetim/sure/tek-kopya kapilari (2026-10-03).
#
# Olculen sorun: bes ebeveynsiz 'doktor -Ozet' ayni anda, her biri ~200 MB ve
# altinda 972 ayri 'git show' cocugu. Bu testler uc kapiyi ve git grep
# tekillestirmesini kilitler. Gercek vault'a karsi SALT-OKUNUR kosarlar
# (doktor hicbir sey yazmaz); her -Ozet kosusu ~30 sn surer.

$doktor = Join-Path $PSScriptRoot 'doktor.ps1'
$vault = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$powershell = (Get-Command powershell.exe -ErrorAction Stop).Source

function Invoke-Doktor {
    # '$Args' adi KULLANILAMAZ: PowerShell'in otomatik degiskeniyle cakisir ve
    # splat bos gider (ilk surumde -Ozet hic gecmedi, test tam tabloyu okudu).
    param([string[]]$Argumanlar)
    $out = & $powershell -NoProfile -ExecutionPolicy Bypass -File $doktor -Vault $vault @Argumanlar 2>&1 | Out-String
    return @{ Exit = $LASTEXITCODE; Out = $out }
}

# Baska bir doktor zaten calisiyorsa (orkestrator olcumu, zamanlayici, kullanici) mutex
# dogru calisarak bu testlerin kendi kopyalarini 3 ile dusurur ve testler YANLIS kirmizi
# olur (olculdu: 2/4). Bu durumda sure/mutex/ebeveyn testleri atlanir, sebebi yazilir.
# test-motor.ps1 runs Pester with -Strict and counts any Skipped as a failure (and Pester 3.4 -Strict then throws
# ConvertTo-FailureLines on the null ErrorRecord), so a skip is never "green": WAIT (up to 240 s) for the other
# doktor to finish instead, and only skip if it is still running.
function Test-BaskaDoktor { @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^(powershell|pwsh)' -and $_.CommandLine -like '*doktor.ps1*' -and $_.ProcessId -ne $PID }).Count -gt 0 }
$bekleBitis = (Get-Date).AddSeconds(240)
while ((Test-BaskaDoktor) -and (Get-Date) -lt $bekleBitis) { Start-Sleep -Seconds 5 }
$baskaDoktor = Test-BaskaDoktor
if ($baskaDoktor) { Write-Host "doktor.Tests: baska bir doktor sureci calisiyor; mutex/sure/ebeveyn testleri ATLANDI (tekrar: beklet ve yeniden kos)" -ForegroundColor Yellow }

Describe 'doktor.ps1 yetim ve sure kapilari' {
    It 'git helper Start-Job icinde 10 saniyede tamamlanir' {
        $lib = Join-Path $vault 'motor/hooks/lib.ps1'
        $job = Start-Job -ArgumentList @($lib,$vault) -ScriptBlock {
            param($libPath,$repoPath)
            . $libPath
            Invoke-BeyinGit -Vault $repoPath -ArgumentList @('status','--porcelain','--','85-daylogs','86-compiled') -TimeoutSeconds 8
        }
        try {
            (Wait-Job -Job $job -Timeout 10) | Should Not BeNullOrEmpty
            $result = Receive-Job -Job $job
            $result | Should Not BeNullOrEmpty
            $result.TimedOut | Should Be $false
        } finally { Remove-Job -Job $job -Force -ErrorAction SilentlyContinue }
    }

    It 'sozdizimi temiz ve git gecmisi tek git grep cagrisi kullaniyor (dosya basina git show yok)' {
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($doktor, [ref]$null, [ref]$errors)
        @($errors).Count | Should Be 0
        $src = Get-Content -LiteralPath $doktor -Raw -Encoding UTF8
        $src | Should Match 'Invoke-BeyinGit -Vault \$Vault -ArgumentList \$gitArgs'
        $src | Should Match "\$gitArgs = @\('grep','-I','-l','-P'"
        $src | Should Not Match 'git -C \$Vault show \("HEAD:"'
        $src | Should Not Match 'git checkout --'
        $src | Should Match 'UTF-8 BOM \+ CRLF'
    }

    It '-SureSiniri 1 ile agir kontroller ATLANDI olarak raporlanir ve kosu yine 0 ile biter' -Skip:$baskaDoktor {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $r = Invoke-Doktor @('-Ozet', '-SureSiniri', '1')
        $sw.Stop()
        $r.Exit | Should Be 0
        $r.Out | Should Match 'ATLANDI'
        $r.Out | Should Match 'yetim adaylari \(7 gun\)'
        $r.Out | Should Match 'AgentChef surum uyumu'
        $sw.Elapsed.TotalSeconds | Should BeLessThan 90
    }

    It 'ikinci doktor belirtilen mutex bekleme suresi dolunca 3 ile cikar' {
        $fixture = Join-Path $TestDrive ('mutex-timeout-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force (Join-Path $fixture 'motor/hooks') | Out-Null
        Copy-Item (Join-Path $vault 'motor/hooks/lib.ps1') (Join-Path $fixture 'motor/hooks/lib.ps1')
        Copy-Item (Join-Path $vault 'motor/hooks/lib-hizli.ps1') (Join-Path $fixture 'motor/hooks/lib-hizli.ps1')
        Copy-Item (Join-Path $vault 'motor/hooks/gizli-desenler.json') (Join-Path $fixture 'motor/hooks/gizli-desenler.json')
        $name = 'Global\BeyinDoktor-' + (([BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($fixture.ToLowerInvariant()))) -replace '-', '').Substring(0, 12))
        $mutex = New-Object Threading.Mutex($false, $name)
        $held = $mutex.WaitOne(0)
        try {
            $held | Should Be $true
            $sw = [Diagnostics.Stopwatch]::StartNew()
            $output = & $powershell -NoProfile -ExecutionPolicy Bypass -File $doktor -Vault $fixture -Ozet -SureSiniri 1 -BeklemeSiniri 1 2>&1 | Out-String
            $exitCode = $LASTEXITCODE
            $sw.Stop()
            $exitCode | Should Be 3
            $output | Should Match 'ZATEN CALISIYOR.*1 sn bekleme doldu'
            $sw.Elapsed.TotalSeconds | Should BeGreaterThan 0.9
            $sw.Elapsed.TotalSeconds | Should BeLessThan 30
        } finally {
            if ($held) { $mutex.ReleaseMutex() }
            $mutex.Dispose()
        }
    }

    It 'bekleyen doktor mutex birakilinca raporunu tamamlar' {
        $fixture = Join-Path $TestDrive ('mutex-release-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force (Join-Path $fixture 'motor/hooks') | Out-Null
        Copy-Item (Join-Path $vault 'motor/hooks/lib.ps1') (Join-Path $fixture 'motor/hooks/lib.ps1')
        Copy-Item (Join-Path $vault 'motor/hooks/lib-hizli.ps1') (Join-Path $fixture 'motor/hooks/lib-hizli.ps1')
        Copy-Item (Join-Path $vault 'motor/hooks/gizli-desenler.json') (Join-Path $fixture 'motor/hooks/gizli-desenler.json')
        $name = 'Global\BeyinDoktor-' + (([BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($fixture.ToLowerInvariant()))) -replace '-', '').Substring(0, 12))
        $mutex = New-Object Threading.Mutex($false, $name)
        $held = $mutex.WaitOne(0)
        $child = $null
        try {
            $held | Should Be $true
            $outFile = Join-Path $fixture 'out.txt'; $errFile = Join-Path $fixture 'err.txt'
            $child = Start-Process $powershell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$doktor`" -Vault `"$fixture`" -Ozet -SureSiniri 1 -BeklemeSiniri 10" -PassThru -WindowStyle Hidden -RedirectStandardOutput $outFile -RedirectStandardError $errFile
            # Retain the process handle before it exits; PS 5.1 Start-Process
            # can otherwise return null ExitCode after the process is reaped.
            $null = $child.Handle
            $child.WaitForExit(2000) | Should Be $false
            $mutex.ReleaseMutex(); $held = $false
            $child.WaitForExit(60000) | Should Be $true
            $child.ExitCode | Should Be 0
            $output = [IO.File]::ReadAllText($outFile)
            $output | Should Not Match 'ZATEN CALISIYOR'
            $output | Should Match 'Beyin'
        } finally {
            if ($held) { $mutex.ReleaseMutex() }
            $mutex.Dispose()
            if ($child) { if (-not $child.HasExited) { Stop-Process -Id $child.Id -Force }; $child.Dispose() }
        }
    }

    It 'ebeveyn surec olunce doktor kendini kapatir (cikis 4) ve engine.log''a yazar' -Skip:$baskaDoktor {
        try { $null = Get-CimInstance Win32_Process -Filter "ProcessId = $PID" -ErrorAction Stop }
        catch { Set-TestInconclusive "Win32_Process query denied; parent-process lifecycle probe unavailable in this sandbox: $($_.Exception.Message)"; return }
        $outer = Start-Process $powershell -ArgumentList "-NoProfile -Command `"& '$powershell' -NoProfile -ExecutionPolicy Bypass -File '$doktor' -Vault '$vault' -Ozet -SureSiniri 0 | Out-Null`"" -PassThru -WindowStyle Hidden
        # Yuk altinda ic surec 4 sn'de dogmayabiliyor (olculdu); 20 sn'ye kadar yokla.
        $inner = @(); $bekle = 0
        while ($inner.Count -eq 0 -and $bekle -lt 20) {
            Start-Sleep -Seconds 1; $bekle++
            $inner = @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $($outer.Id)" | Where-Object { $_.CommandLine -like '*doktor.ps1*' })
        }
        if ($inner.Count -ne 1) { Stop-Process -Id $outer.Id -Force -ErrorAction SilentlyContinue }
        $inner.Count | Should Be 1
        Stop-Process -Id $outer.Id -Force
        $t = 0
        while ((Get-Process -Id $inner[0].ProcessId -ErrorAction SilentlyContinue) -and $t -lt 30) { Start-Sleep -Seconds 1; $t++ }
        [bool](Get-Process -Id $inner[0].ProcessId -ErrorAction SilentlyContinue) | Should Be $false
        $log = Get-Content -LiteralPath (Join-Path $vault 'motor\scripts\.state\engine.log') -Tail 20 -Encoding UTF8
        @($log | Where-Object { $_ -match 'doktor: ebeveyn surec \(' + $outer.Id + '\) oldu' }).Count | Should BeGreaterThan 0
    }
}

Describe 'doktor.ps1 ucuncu durum (OLCULEMEDI) ve yeni problar' {
    It 'olculemeyen kontrol SORUN sayilmaz, ozette OLCULEMEDI sayimi ve ? on ekiyle gorunur, cikis 0' -Skip:$baskaDoktor {
        # auto-memory kokunu bir DOSYAYA yonlendir: prob olcum yapamaz -> OLCULEMEDI.
        $sahte = Join-Path $env:TEMP ("beyin-am-" + [guid]::NewGuid().ToString('N') + '.txt')
        [IO.File]::WriteAllText($sahte, 'klasor degil')
        $eski = $env:BEYIN_CLAUDE_PROJECTS
        $env:BEYIN_CLAUDE_PROJECTS = $sahte
        try { $r = Invoke-Doktor @('-Ozet', '-SureSiniri', '1') }
        finally { $env:BEYIN_CLAUDE_PROJECTS = $eski; Remove-Item -LiteralPath $sahte -Force -ErrorAction SilentlyContinue }
        $r.Exit | Should Be 0
        $r.Out | Should Match 'OLCULEMEDI \d+: [^\r\n]*auto-memory'
        $r.Out | Should Not Match '- auto-memory:'
    }

    It 'auto-memory: MEMORY.md''de listelenmeyen not SORUN olarak raporlanir' -Skip:$baskaDoktor {
        $kok = Join-Path $env:TEMP ("beyin-amk-" + [guid]::NewGuid().ToString('N'))
        $md = Join-Path $kok 'C--ornek-proje\memory'
        New-Item -ItemType Directory -Force -Path $md | Out-Null
        [IO.File]::WriteAllText((Join-Path $md 'MEMORY.md'), "- [Bir](bir.md) - listeli`n")
        [IO.File]::WriteAllText((Join-Path $md 'bir.md'), 'not')
        [IO.File]::WriteAllText((Join-Path $md 'iki.md'), 'listelenmemis not')
        $eski = $env:BEYIN_CLAUDE_PROJECTS
        $env:BEYIN_CLAUDE_PROJECTS = $kok
        try { $r = Invoke-Doktor @('-Ozet', '-SureSiniri', '1') }
        finally { $env:BEYIN_CLAUDE_PROJECTS = $eski; Remove-Item -LiteralPath $kok -Recurse -Force -ErrorAction SilentlyContinue }
        $r.Exit | Should Be 0
        $r.Out | Should Match '] auto-memory: [^\r\n]*1 listelenmemis \(iki\.md\)'
    }
}

# Iki git satiri (2026-12-16) gecici bir depoda, doktor.ps1'deki KODUN KENDISIYLE kosulur:
# kopya bir surum degil, kaynaktan kesilen blok calisir.
Describe 'doktor.ps1 not surumu' {
    $agac = [System.Management.Automation.Language.Parser]::ParseFile($doktor, [ref]$null, [ref]$null)
    $fn = $agac.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-DoktorNotSurumu' }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
    It 'yukaridaki tarihce satirini degil guncel surum satirini okur' {
        Get-DoktorNotSurumu "**tur sonucu.** Motor v1.10.5: is`r`n- Beyin motoru: v1.16.0 (tarih). Onceki: v1.10.0`r`n" | Should Be '1.16.0'
    }
    It 'bayat guncel surum satirini hala yakalar' {
        Get-DoktorNotSurumu "- Motor v1.16.0: is`n- Beyin motoru: v1.9.0" | Should Be '1.9.0'
    }
    It 'guncel surum satiri yoksa eski bicimi okur, surum yoksa bos doner' {
        Get-DoktorNotSurumu 'Motor **v1.8.2' | Should Be '1.8.2'
        Get-DoktorNotSurumu 'surum yazmiyor' | Should Be ''
    }
}

Describe 'doktor.ps1 git satirlari: satir sonu ve bekleyen stash' {
    . (Join-Path $vault 'motor/hooks/lib.ps1')
    $kaynak = [IO.File]::ReadAllText($doktor, [Text.Encoding]::UTF8)
    $bas = $kaynak.IndexOf('$gitResult = Invoke-BeyinGit -Vault $Vault -ArgumentList @(''status'',''--porcelain'',''--'',''motor'',''kurulum'')')
    $son = $kaynak.IndexOf('} catch { }', [Math]::Max($bas, 0))
    $blok = if ($bas -ge 0 -and $son -gt $bas) { [scriptblock]::Create($kaynak.Substring($bas, $son - $bas)) } else { $null }

    function Get-GitSatirlari([string]$Vault) {
        $satirlar = @{}
        function Add-Row($Ad, $Tamam, $Ayrinti, $Cozum) { $satirlar[$Ad] = @{ Tamam = [bool]$Tamam; Ayrinti = [string]$Ayrinti } }
        . $blok
        return $satirlar
    }
    function Invoke-DepoGit { & git -C $depo -c user.name=test -c user.email=test -c commit.gpgsign=false @args 2>&1 | Out-Null }

    $depo = Join-Path $env:TEMP ('beyin-dgit-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path (Join-Path $depo 'motor') | Out-Null
    $a = Join-Path $depo 'motor/a.ps1'
    $b = Join-Path $depo 'motor/b.ps1'
    & git init -q $depo 2>&1 | Out-Null
    Invoke-DepoGit config core.autocrlf false
    [IO.File]::WriteAllText($a, "bir`niki`n")
    [IO.File]::WriteAllText($b, "bir`niki`n")
    Invoke-DepoGit add -A
    Invoke-DepoGit commit -q -m ilk

    try {
        It 'blok kaynakta bulunur' { $blok | Should Not BeNullOrEmpty }

        It 'yalniz satir sonu degisen dosya commit edilmemis sayilmaz' {
            [IO.File]::WriteAllText($a, "bir`r`niki`r`n")
            $s = Get-GitSatirlari $depo
            $s['motor kodu commit edildi mi'].Tamam | Should Be $true
            $s['bekleyen stash'].Tamam | Should Be $true
        }

        It 'icerigi degisen ve yeni dosya sayilir, satir sonu farki olan sayilmaz' {
            [IO.File]::WriteAllText($b, "bir`nuc`n")
            [IO.File]::WriteAllText((Join-Path $depo 'motor/yeni.ps1'), "yeni`n")
            $s = Get-GitSatirlari $depo
            $s['motor kodu commit edildi mi'].Tamam | Should Be $false
            $s['motor kodu commit edildi mi'].Ayrinti | Should Match '^2 motor/kurulum dosyasi'
            $s['motor kodu commit edildi mi'].Ayrinti | Should Not Match 'a\.ps1'
        }

        It 'bekleyen stash SORUN olarak sayisiyla gorunur' {
            Invoke-DepoGit stash push -q -m deneme
            $s = Get-GitSatirlari $depo
            $s['bekleyen stash'].Tamam | Should Be $false
            $s['bekleyen stash'].Ayrinti | Should Match '^1 kayit: .*deneme'
        }
    } finally { Remove-Item -LiteralPath $depo -Recurse -Force -ErrorAction SilentlyContinue }
}
