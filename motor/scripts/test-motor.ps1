# Local verification only. Does not install, publish, or change user settings.
[CmdletBinding()]
param(
    [ValidateSet('Pester','Node','All')][string]$Suite = 'All',
    [ValidateSet('Combined','PerFile')][string]$PesterMode = 'PerFile',
    [string[]]$PesterPath = @(),
    [string]$ResultsDirectory = '',
    [string]$ChildTestPath = '',
    [string]$ChildResultPath = '',
    [switch]$Degisen,
    [switch]$AtlaKanitliysa
)
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$gitForBom = (Get-Command git.exe -ErrorAction Stop).Source
$untrackedPs1 = @(& $gitForBom -C $root ls-files --others --exclude-standard -- motor kurulum | Where-Object { $_ -match '\.ps1$' -and $_ -notmatch '[\\/]\.state[\\/]' })
if ($LASTEXITCODE -ne 0) { throw 'Could not check new PowerShell files for UTF-8 BOM' }
$missingBomPs1 = New-Object System.Collections.Generic.List[string]
foreach ($relativePs1 in $untrackedPs1) {
    $newPs1 = Join-Path $root $relativePs1
    if (-not (Test-Path -LiteralPath $newPs1 -PathType Leaf)) { continue }
    $newBytes = [IO.File]::ReadAllBytes($newPs1)
    if ($newBytes.Length -lt 3 -or $newBytes[0] -ne 0xEF -or $newBytes[1] -ne 0xBB -or $newBytes[2] -ne 0xBF) { $missingBomPs1.Add($relativePs1) }
}
if ($missingBomPs1.Count) { throw ('New PowerShell files require UTF-8 BOM: ' + ($missingBomPs1 -join ', ')) }
if ($ChildTestPath) {
    try {
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [Console]::InputEncoding = $utf8; [Console]::OutputEncoding = $utf8
        $OutputEncoding = $utf8
        $ErrorActionPreference = 'Continue'
        Import-Module Pester -MaximumVersion 3.99 -ErrorAction Stop
        $r = Invoke-Pester -Script $ChildTestPath -PassThru -Quiet -Strict
        $payload = [ordered]@{ TotalCount=$r.TotalCount; PassedCount=$r.PassedCount; FailedCount=$r.FailedCount; SkippedCount=$r.SkippedCount; PendingCount=$r.PendingCount; Seconds=$r.Time.TotalSeconds; TestResult=@($r.TestResult | ForEach-Object { [ordered]@{Describe=$_.Describe;Name=$_.Name;Result=$_.Result;FailureMessage=[string]$_.FailureMessage;StackTrace=[string]$_.StackTrace} }) }
        [IO.File]::WriteAllText($ChildResultPath, ($payload | ConvertTo-Json -Depth 8), $utf8)
        if ($r.FailedCount -or $r.SkippedCount -or $r.PendingCount -or @($r.TestResult | Where-Object {$_.Result -eq 'Inconclusive'}).Count) { exit 1 }
        exit 0
    } catch {
        [IO.File]::WriteAllText($ChildResultPath, ([ordered]@{Error=$_.Exception.Message;TotalCount=0;PassedCount=0;FailedCount=1;SkippedCount=0;PendingCount=0;Seconds=0;TestResult=@()} | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
        exit 1
    }
}
$results = $(if ($ResultsDirectory) { [IO.Path]::GetFullPath($ResultsDirectory) } else { Join-Path $PSScriptRoot '.state/dalga34-tests' })
New-Item -ItemType Directory -Force -Path $results | Out-Null
$failed = 0
$nodeSelected = @()
$skipPesterForNodeOnly = $false
$nodeFallbackReason = ''
$kanitPath = Join-Path $PSScriptRoot '.state/test-kanit.json'
if($Degisen) {
    $git=(Get-Command git.exe -ErrorAction Stop).Source
    $delta=@(& $git -C $root diff --name-only HEAD -- motor kurulum; & $git -C $root ls-files --others --exclude-standard -- motor kurulum) | Where-Object {$_}
    $badPs=@($delta|Where-Object {$_ -match '\.ps1$' -and $_ -notmatch '\.Tests\.ps1$' -and -not (Test-Path (Join-Path $root ($_ -replace '\.ps1$','.Tests.ps1')))})
    $critical=@($delta|Where-Object {$_ -in @('motor/hooks/lib.ps1','motor/scripts/test-motor.ps1','kurulum/beyin.ps1','kurulum/kur.ps1')})
    if(-not $delta.Count){$nodeFallbackReason='full fallback: no changed-file test mapping'}
    elseif($critical.Count){$nodeFallbackReason='full fallback: '+($critical -join ', ')}
    elseif($badPs.Count){$nodeFallbackReason='full fallback: no matching test for '+($badPs -join ', ')}
    if($Suite -eq 'All' -and $delta.Count -gt 0 -and @($delta | Where-Object {$_ -notmatch '\.mjs$'}).Count -eq 0){$skipPesterForNodeOnly=$true}
    $ns=New-Object System.Collections.Generic.List[string]
    foreach($rel in $delta){if($rel -match '\.test\.mjs$'){$f=Join-Path $root $rel;if(Test-Path $f){$ns.Add((Get-Item $f).FullName)}}elseif($rel -match '\.mjs$'){$f=Join-Path $root ($rel -replace '\.mjs$','.test.mjs');if(Test-Path $f){$ns.Add((Get-Item $f).FullName)}}}
    $nodeSelected=@($ns|Sort-Object -Unique)
    if($nodeFallbackReason){$nodeSelected=@(Get-ChildItem -LiteralPath (Join-Path $root 'motor') -Filter '*.test.mjs' -File -Recurse|Where-Object {$_.FullName -notmatch '[\\/]\.state[\\/]'}|Sort-Object FullName|ForEach-Object {$_.FullName})}
    Write-Output "Degisen Node: $(if($nodeFallbackReason){$nodeFallbackReason}else{'changed-file mapping'})"
    Write-Output ('Selected Node: '+($nodeSelected -join '; '))
}
function Measure-TestTreeBytes([int]$RootId, $Rows) {
    # ParentProcessId may refer to an earlier owner of a recycled PID.
    # Use creation times and working sets from the same process snapshot.
    $parents = @{}
    foreach ($row in $Rows) {
        if ([int]$row.ProcessId -eq $RootId) {
            $parents[$RootId] = $row.CreationDate
            $bytes = [long]$row.WorkingSetSize
            break
        }
    }
    if (-not $parents.Count) { return 0L }
    do {
        $before = $parents.Count
        foreach ($row in $Rows) {
            $parent = [int]$row.ParentProcessId
            $id = [int]$row.ProcessId
            if ($parents.ContainsKey($parent) -and -not $parents.ContainsKey($id) -and $row.CreationDate -ge $parents[$parent]) {
                $parents[$id] = $row.CreationDate
                $bytes += [long]$row.WorkingSetSize
            }
        }
    } while ($before -ne $parents.Count)
    return $bytes
}
function Get-TestTreeHash {
    $git = (Get-Command git.exe -ErrorAction Stop).Source
    $files = @(& $git -C $root ls-files --cached --others --exclude-standard -- motor kurulum 2>$null | Sort-Object -Unique)
    if ($LASTEXITCODE -ne 0 -or -not $files.Count) { throw 'Could not enumerate test inputs' }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        foreach ($rel in $files) {
            $full = Join-Path $root $rel
            if (Test-Path -LiteralPath $full -PathType Leaf) {
                $name = [Text.Encoding]::UTF8.GetBytes($rel.Replace('\\','/') + "`n")
                $bytes = [IO.File]::ReadAllBytes($full)
                $sha.TransformBlock($name,0,$name.Length,$name,0) | Out-Null
                $sha.TransformBlock($bytes,0,$bytes.Length,$bytes,0) | Out-Null
            }
        }
        $sha.TransformFinalBlock((New-Object byte[] 0),0,0) | Out-Null
        return ([BitConverter]::ToString($sha.Hash)).Replace('-','').ToLowerInvariant()
    } finally { $sha.Dispose() }
}
$proofEligible = -not $Degisen -and -not $PesterPath.Count -and $Suite -in @('All','Pester')
if ($proofEligible) { $initialTree = Get-TestTreeHash }
if ($AtlaKanitliysa -and $proofEligible -and (Test-Path -LiteralPath $kanitPath)) {
    try { $kanit = Get-Content -LiteralPath $kanitPath -Raw | ConvertFrom-Json; $pv=[string](Get-Module Pester -ListAvailable | Sort-Object Version -Descending | Select-Object -First 1 -ExpandProperty Version); if (($Suite -eq 'Pester' -or @($kanit.suites) -contains 'All') -and $kanit.version -eq 2 -and $kanit.tree -eq $initialTree -and $kanit.ps -eq [string]$PSVersionTable.PSVersion -and $kanit.pester -eq $pv) { Write-Output "dogrulanmis: $($kanit.at)"; exit 0 } } catch { }
}
if ($Suite -in @('All','Pester') -and -not $skipPesterForNodeOnly) {
    $motorHostContext=@{explicitAgent=$(if ($env:BEYIN_AGENT -in @('claude','codex')) { $env:BEYIN_AGENT } else { '' }); claudeContext=($env:CLAUDECODE -eq '1'); codexContext=[bool]($env:CODEX_THREAD_ID -or $env:CODEX_SESSION_ID -or $env:CODEX_SANDBOX)}
    Import-Module Pester -MaximumVersion 3.99 -ErrorAction Stop
    $sourceTests = @()
    $motorBatches = New-Object System.Collections.Generic.List[object]
    $motorRunnerErrors = New-Object System.Collections.Generic.List[string]
    Write-Output "Pester $((Get-Module Pester).Version), PowerShell $($PSVersionTable.PSVersion): $PesterMode run started"
    $motorPreviousPreference = $ErrorActionPreference
    $motorOncekiModelsiz = $env:BEYIN_TEST_MODELSIZ
    try {
        $env:BEYIN_TEST_MODELSIZ = '1'   # testler arka planda model cagrisi baslatmaz (Start-BeyinScript); finally geri alir
        if ($PesterPath.Count) { $sourceTests = @($PesterPath | ForEach-Object { (Get-Item -LiteralPath $_ -ErrorAction Stop).FullName }) }
        elseif ($Degisen) {
            $git = (Get-Command git.exe -ErrorAction Stop).Source
            $changed = @(& $git -C $root diff --name-only HEAD -- motor kurulum; & $git -C $root ls-files --others --exclude-standard -- motor kurulum) | Where-Object { $_ }
            $all = @(Get-ChildItem -LiteralPath @((Join-Path $root 'motor/hooks'), (Join-Path $root 'motor/scripts'), (Join-Path $root 'kurulum')) -Filter '*.Tests.ps1' -File -Recurse | Where-Object { $_.FullName -notmatch '[\\/]\.state[\\/]' } | ForEach-Object { $_.FullName })
            $fullRun = $false; $selected = New-Object System.Collections.Generic.List[string]; $nodeSelected = New-Object System.Collections.Generic.List[string]; $reasons = New-Object System.Collections.Generic.List[string]
            foreach ($rel in $changed) {
                $r=[string]$rel; if ($r -in @('motor/hooks/lib.ps1','motor/scripts/test-motor.ps1','kurulum/beyin.ps1','kurulum/kur.ps1')) { $fullRun=$true; $reasons.Add("full fallback: $r"); continue }
                if ($r.StartsWith('motor/scripts/codex-kanal/')) { foreach ($f in $all | Where-Object { $_ -match '[\\/]codex-kanal[\\/].*\.Tests\.ps1$' }) { $selected.Add($f) }; foreach($f in Get-ChildItem (Join-Path $root 'motor/scripts/codex-kanal') -Filter '*.test.mjs' -File){$nodeSelected.Add($f.FullName)}; continue }
                if ($r -match '\.Tests\.ps1$') { $f=Join-Path $root $r; if (Test-Path $f) { $selected.Add((Get-Item $f).FullName) }; continue }
                if ($r -match '\.ps1$') { $test=$r -replace '\.ps1$','.Tests.ps1'; $f=Join-Path $root $test; if (Test-Path $f) { $selected.Add((Get-Item $f).FullName) } else { $fullRun=$true; $reasons.Add("full fallback: no matching test for $r") } }
                elseif ($r -match '\.mjs$') { $test=$r -replace '\.mjs$','.test.mjs'; $f=Join-Path $root $test; if (Test-Path $f) { $nodeSelected.Add((Get-Item $f).FullName) } }
            }
            if ($fullRun -or ($selected.Count -eq 0 -and $nodeSelected.Count -eq 0)) { $sourceTests=$all; $nodeSelected=@(); $reason=if($fullRun){$reasons -join '; '}else{'full fallback: no changed-file test mapping'} } else { $sourceTests=@($selected | Sort-Object -Unique); $nodeSelected=@($nodeSelected | Sort-Object -Unique); $reason='changed-file mapping' }
            Write-Output "Degisen: $reason"; Write-Output ('Selected Pester: '+($sourceTests -join '; ')); Write-Output ('Selected Node: '+($nodeSelected -join '; '))
        }
        else {
            $sourceTests = @(Get-ChildItem -LiteralPath @((Join-Path $root 'motor/hooks'), (Join-Path $root 'motor/scripts'), (Join-Path $root 'kurulum')) -Filter '*.Tests.ps1' -File -Recurse |
                Where-Object { $_.FullName -notmatch '[\\/]\.state[\\/]' } | ForEach-Object { $_.FullName })
        }
        if (-not $sourceTests.Count) { throw 'No source tests discovered' }
        foreach ($motorFile in $sourceTests) {
            $motorTokens=$null;$motorParseErrors=$null
            $motorAst=[Management.Automation.Language.Parser]::ParseFile($motorFile,[ref]$motorTokens,[ref]$motorParseErrors)
            if ($motorParseErrors.Count) { throw "Test source has parse errors: $motorFile" }
            $motorCases=@($motorAst.FindAll({param($node) $node -is [Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'It'},$true))
            if (-not $motorCases.Count) { throw "Test source contains no It cases: $motorFile" }
        }
        Write-Output "Pester: $($sourceTests.Count) source test files (runtime .state excluded), mode=$PesterMode"
        # PerFile uses an isolated PowerShell child so its state and memory are reclaimed.
        $motorGroups=@()
        if ($PesterMode -eq 'Combined') { $motorGroups=@(@{paths=$sourceTests}) }
        else { $motorGroups=@(foreach ($motorFile in $sourceTests) { @{paths=@($motorFile)} }) }
        $ErrorActionPreference = 'Continue'
        foreach ($motorGroup in $motorGroups) {
            if ($PesterMode -eq 'PerFile') { Write-Output ("Pester file: " + $motorGroup.paths[0]) }
            if ($PesterMode -eq 'PerFile') {
                $resultFile = Join-Path $results ('pester-child-' + [guid]::NewGuid().ToString('N') + '.json')
                $powershell = (Get-Command powershell.exe -ErrorAction Stop).Source
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $powershell
                $quote = { param($s) '"' + ([string]$s).Replace('"','\"') + '"' }
                $psi.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' + (& $quote $PSCommandPath) + ' -ChildTestPath ' + (& $quote $motorGroup.paths[0]) + ' -ChildResultPath ' + (& $quote $resultFile)
                $psi.WorkingDirectory = $root; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
                $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
                $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false); $psi.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)
                $child = [Diagnostics.Process]::Start($psi)
                $child.StandardInput.Close()
                $stdoutTask = $child.StandardOutput.ReadToEndAsync(); $stderrTask = $child.StandardError.ReadToEndAsync()
                $limitGb = 2.0
                if ($env:BEYIN_TEST_BELLEK_GB) { try { $limitGb = [double]::Parse($env:BEYIN_TEST_BELLEK_GB, [Globalization.CultureInfo]::InvariantCulture) } catch { } }
                $capped = $false; $treeQueryAvailable = $true
                while (-not $child.HasExited) {
                    try {
                        $child.Refresh()
                        $treeBytes = [long]$child.WorkingSet64
                        if ($treeQueryAvailable) { try {
                            $allProc = @(Get-CimInstance -Query 'SELECT ProcessId,ParentProcessId,WorkingSetSize,CreationDate FROM Win32_Process' -ErrorAction Stop)
                            $treeBytes = [Math]::Max($treeBytes, (Measure-TestTreeBytes $child.Id $allProc))
                        } catch { $treeQueryAvailable = $false } }
                        if ($treeBytes -gt ($limitGb * 1GB) -and -not $child.HasExited) {
                            Write-Warning "Test process tree exceeded memory limit: $treeBytes bytes"
                            $capped = $true
                            & (Get-Command taskkill.exe -ErrorAction Stop).Source /PID $child.Id /T /F 2>$null | Out-Null
                            break
                        }
                    } catch { }
                    Start-Sleep -Milliseconds 200
                }
                if ($capped) {
                    $motorBatches.Add([pscustomobject]@{TotalCount=1;PassedCount=0;FailedCount=1;SkippedCount=0;PendingCount=0;Time=[timespan]::Zero;TestResult=@([pscustomobject]@{Describe=$motorGroup.paths[0];Name='bellek tavani';Result='Failed';FailureMessage="bellek tavani: working set exceeded $limitGb GB";StackTrace=''})})
                    try { $child.WaitForExit(5000) | Out-Null } catch { }; try { $child.Dispose() } catch { }
                    Remove-Item -LiteralPath $resultFile -Force -ErrorAction SilentlyContinue
                    continue
                }
                $child.WaitForExit(); $null=$stdoutTask.Result; $null=$stderrTask.Result
                if (-not (Test-Path -LiteralPath $resultFile)) { throw "Pester child exited $($child.ExitCode) without a result file: $($motorGroup.paths[0])" }
                $j = [IO.File]::ReadAllText($resultFile,(New-Object System.Text.UTF8Encoding($false))) | ConvertFrom-Json
                Remove-Item -LiteralPath $resultFile -Force -ErrorAction SilentlyContinue
                if ($j.Error) { throw $j.Error }
                $motorOutput = @([pscustomobject]@{TotalCount=[int]$j.TotalCount;PassedCount=[int]$j.PassedCount;FailedCount=[int]$j.FailedCount;SkippedCount=[int]$j.SkippedCount;PendingCount=[int]$j.PendingCount;Time=[timespan]::FromSeconds([double]$j.Seconds);TestResult=@($j.TestResult)})
                $child.Dispose()
            } else { $motorOutput=@(Invoke-Pester -Script $motorGroup.paths -PassThru -Quiet -Strict) }
            $motorResult=@($motorOutput | Where-Object { $_ -and $_.PSObject.Properties['TestResult'] -and $_.PSObject.Properties['TotalCount'] })
            if ($motorResult.Count -ne 1) { throw 'Pester did not return exactly one result object' }
            $motorResult=$motorResult[0]
            $motorRecords=@($motorResult.TestResult)
            if ($motorResult.TotalCount -le 0 -or $motorRecords.Count -ne $motorResult.TotalCount) { throw 'Pester returned incomplete or empty test coverage' }
            if (@($motorRecords | Where-Object { $_.Result -eq 'Failed' }).Count -ne $motorResult.FailedCount) { throw 'Pester failure count disagrees with individual test results' }
            $motorBatches.Add($motorResult)
        }
    } catch { $motorRunnerErrors.Add([string]$_.Exception.Message) }
    finally { $ErrorActionPreference = $motorPreviousPreference; $env:BEYIN_TEST_MODELSIZ = $motorOncekiModelsiz }
    $summary = [ordered]@{
        ts=(Get-Date).ToString('o'); mode=$PesterMode; powershell=[string]$PSVersionTable.PSVersion; pester=[string](Get-Module Pester).Version
        host=$motorHostContext
        sourceFiles=@($sourceTests); completedBatches=$motorBatches.Count; runnerErrors=@($motorRunnerErrors.ToArray())
        total=0;passed=0;failed=$motorRunnerErrors.Count;skipped=0;pending=0;inconclusive=0;seconds=0.0;failures=@()
    }
    foreach ($motorBatch in $motorBatches) {
        $summary.total+=$motorBatch.TotalCount;$summary.passed+=$motorBatch.PassedCount;$summary.failed+=$motorBatch.FailedCount
        $summary.skipped+=$motorBatch.SkippedCount;$summary.pending+=$motorBatch.PendingCount;$summary.inconclusive+=@($motorBatch.TestResult|Where-Object {$_.Result -eq 'Inconclusive'}).Count;$summary.seconds+=$motorBatch.Time.TotalSeconds
        $summary.failures+=@($motorBatch.TestResult | Where-Object { $_.Result -ne 'Passed' -and $_.Result -ne 'Skipped' } | Select-Object Describe,Name,Result,FailureMessage,StackTrace)
    }
    $json = $summary | ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText((Join-Path $results 'pester.json'), $json)
    [IO.File]::WriteAllText((Join-Path $results ('pester-'+$PesterMode.ToLowerInvariant()+'.json')), $json)
    Write-Output $json
    $failed += $summary.failed
    if ($summary.pending -gt 0 -or $summary.skipped -gt 0 -or $summary.inconclusive -gt 0) { $failed++ }
}
if ($Suite -in @('All','Node')) {
    if($Degisen -and -not $nodeSelected.Count){Write-Output 'Node: no changed test mapping; skipped'}
    else {
        $files = @(Get-ChildItem -LiteralPath (Join-Path $root 'motor') -Filter '*.test.mjs' -File -Recurse | Where-Object { $_.FullName -notmatch '[\\/]\.state[\\/]' } | Sort-Object FullName | ForEach-Object { $_.FullName })
        if($Degisen){$files=$nodeSelected}
        $node = (Get-Command node.exe -ErrorAction Stop).Source
        Write-Output "Node: $($files.Count) test files, concurrency 1"
        $motorOncekiModelsiz = $env:BEYIN_TEST_MODELSIZ
        try { $env:BEYIN_TEST_MODELSIZ = '1'; & $node --test --test-concurrency=1 @files 2>&1 | Tee-Object -FilePath (Join-Path $results 'node.tap') }
        finally { $env:BEYIN_TEST_MODELSIZ = $motorOncekiModelsiz }
        if ($LASTEXITCODE -ne 0) { $failed++ }
    }
}
if (-not $failed -and $proofEligible) {
    if ((Get-TestTreeHash) -ne $initialTree) {
        Write-Warning 'Test input tree changed during the run. No reusable proof written.'
        exit 0
    }
    $proof = [ordered]@{ version=2; tree=$initialTree; pester=[string](Get-Module Pester).Version; ps=[string]$PSVersionTable.PSVersion; at=(Get-Date).ToString('o'); suites=@($Suite); passed=$(if($summary){$summary.passed}else{0}) }
    New-Item -ItemType Directory -Force -Path (Split-Path $kanitPath) | Out-Null
    [IO.File]::WriteAllText($kanitPath,($proof | ConvertTo-Json -Depth 5),(New-Object Text.UTF8Encoding $false))
}
if ($failed) { exit 1 }
exit 0
