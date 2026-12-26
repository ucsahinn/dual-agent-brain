$runner=Join-Path $PSScriptRoot 'test-motor.ps1'
function Write-TestMotorScript([string]$Path,[string]$Text) { [IO.File]::WriteAllText($Path,$Text,(New-Object System.Text.UTF8Encoding($true))) }
Describe 'Motor test harness: coverage, invocation mode and honest exit status' {
    It 'counts descendants once and excludes processes older than their alleged parent' {
        $tokens=$null; $errors=$null
        $ast=[Management.Automation.Language.Parser]::ParseFile($runner,[ref]$tokens,[ref]$errors)
        $fn=$ast.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Measure-TestTreeBytes'},$true)
        . ([scriptblock]::Create($fn.Extent.Text))
        $rows=@(
            @{ProcessId=3; ParentProcessId=2; CreationDate=12; WorkingSetSize=30},
            @{ProcessId=2; ParentProcessId=1; CreationDate=11; WorkingSetSize=20},
            @{ProcessId=1; ParentProcessId=0; CreationDate=10; WorkingSetSize=10},
            @{ProcessId=4; ParentProcessId=1; CreationDate=9; WorkingSetSize=3GB},
            @{ProcessId=5; ParentProcessId=4; CreationDate=13; WorkingSetSize=1GB}
        )
        (Measure-TestTreeBytes 1 $rows) | Should Be 60
        (Measure-TestTreeBytes 4 $rows) | Should Be (4GB)
        (Measure-TestTreeBytes 6 $rows) | Should Be 0
    }
    It 'records a passing fixture and mode in both combined and per-file runs' {
        $file=Join-Path $TestDrive 'pass.Tests.ps1'
        Set-Content -LiteralPath $file -Value "Describe 'fixture' { It 'passes' { 1 | Should Be 1 } }"
        foreach ($mode in @('Combined','PerFile')) {
            $out=Join-Path $TestDrive $mode
            $null=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $runner -Suite Pester -PesterMode $mode -PesterPath $file -ResultsDirectory $out
            $LASTEXITCODE | Should Be 0
            $r=Get-Content -LiteralPath (Join-Path $out 'pester.json') -Raw | ConvertFrom-Json
            $r.mode | Should Be $mode
            $r.total | Should Be 1
            $r.passed | Should Be 1
            @($r.sourceFiles).Count | Should Be 1
        }
    }
    It 'keeps failed assertions red and returns a nonzero process exit code' {
        $file=Join-Path $TestDrive 'fail.Tests.ps1';$out=Join-Path $TestDrive 'failed-result'
        Set-Content -LiteralPath $file -Value "Describe 'fixture' { It 'fails' { 1 | Should Be 2 } }"
        $null=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $runner -Suite Pester -PesterPath $file -ResultsDirectory $out
        $LASTEXITCODE | Should Be 1
        $r=Get-Content -LiteralPath (Join-Path $out 'pester.json') -Raw | ConvertFrom-Json
        $r.failed | Should Be 1
        @($r.failures).Count | Should Be 1
    }
    It 'rejects empty test files rather than counting no executed tests as success' {
        $file=Join-Path $TestDrive 'empty.Tests.ps1';$out=Join-Path $TestDrive 'empty-result'
        Set-Content -LiteralPath $file -Value '# no test definitions'
        $null=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $runner -Suite Pester -PesterPath $file -ResultsDirectory $out 2>&1
        $LASTEXITCODE | Should Be 1
    }
    It 'includes a test-script load error in the failed result and exit code' {
        $file=Join-Path $TestDrive 'load-error.Tests.ps1';$out=Join-Path $TestDrive 'load-error-result'
        Set-Content -LiteralPath $file -Value "Describe 'fixture' { It 'passes' { 1 | Should Be 1 } }; throw 'fixture load failure'"
        $null=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $runner -Suite Pester -PesterPath $file -ResultsDirectory $out
        $LASTEXITCODE | Should Be 1
        $r=Get-Content -LiteralPath (Join-Path $out 'pester.json') -Raw | ConvertFrom-Json
        $r.passed | Should Be 1
        $r.failed | Should Be 1
        $r.failures[0].FailureMessage | Should Match 'fixture load failure'
    }
    It 'rejects an unknown switch before discovering or executing source tests' {
        $out=Join-Path $TestDrive 'unknown-result'
        $null=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $runner -Suite Pester -UnknownMotorSwitch -ResultsDirectory $out 2>&1
        $LASTEXITCODE | Should Be 1
        (Test-Path -LiteralPath (Join-Path $out 'pester.json')) | Should Be $false
    }
}

function New-TestMotorFixture {
    # The runner only needs a local baseline and a few files for changed-file
    # selection. Do not copy the user's notes or depend on the parent checkout.
    $dir=Join-Path $TestDrive ('gitfixture-'+[guid]::NewGuid().ToString('N'))
    $git=(Get-Command git.exe -ErrorAction Stop).Source
    & $git init --quiet $dir
    if($LASTEXITCODE -ne 0){throw 'Could not create local Git fixture'}
    & $git -C $dir config core.autocrlf false
    $scriptDir=Join-Path $dir 'motor/scripts'; $hookDir=Join-Path $dir 'motor/hooks'; $setupDir=Join-Path $dir 'kurulum'
    New-Item -ItemType Directory -Force -Path (Join-Path $scriptDir 'codex-kanal'),$hookDir,$setupDir | Out-Null
    Set-Content -LiteralPath (Join-Path $dir '.gitignore') -Encoding ASCII -Value '.state/'
    Copy-Item $runner (Join-Path $scriptDir 'doktor.ps1')
    Write-TestMotorScript (Join-Path $hookDir 'lib.ps1') '# fixture'
    Write-TestMotorScript (Join-Path $hookDir 'kanca.ps1') '# fixture'
    Write-TestMotorScript (Join-Path $scriptDir 'doktor.Tests.ps1') "Describe 'runner fixture' { It 'passes' { 1 | Should Be 1 } }"
    Write-TestMotorScript (Join-Path $dir 'motor/hooks/kanca.Tests.ps1') "Describe 'fixture' { It 'passes' { 1 | Should Be 1 } }"
    & $git -C $dir add -- .gitignore motor/hooks/lib.ps1 motor/hooks/kanca.ps1 motor/hooks/kanca.Tests.ps1 motor/scripts/doktor.ps1 motor/scripts/doktor.Tests.ps1
    if ($LASTEXITCODE) { throw 'Could not stage fixture' }
    & $git -C $dir -c user.name=fixture -c user.email=t@t commit --quiet -m fixture
    if ($LASTEXITCODE) { throw 'Could not create fixture baseline' }
    return $dir
}
Describe 'Motor nested worktree discovery' {
    It 'runs the Node suite when a changed module has no same-name test' {
        $dir = New-TestMotorFixture
        $scripts = Join-Path $dir 'motor/scripts'
        Set-Content -LiteralPath (Join-Path $scripts 'related.test.mjs') -Encoding ASCII -Value "import test from 'node:test'; test('indirect module coverage', () => {});"
        & git.exe -C $dir add -- motor/scripts/related.test.mjs
        & git.exe -C $dir -c user.name=fixture -c user.email=t@t commit --quiet -m test
        $LASTEXITCODE | Should Be 0
        Set-Content -LiteralPath (Join-Path $scripts 'helper.mjs') -Encoding ASCII -Value 'export const sample = 1;'
        $log = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scripts 'doktor.ps1') -Suite All -Degisen 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0
        $log | Should Match 'indirect module coverage'
    }
    It 'runs both suites under an outer .state and never discovers runtime copies inside the repo' {
        $dir = Join-Path $TestDrive '.state\worktrees\sample'
        $scripts = Join-Path $dir 'motor\scripts'
        $discard = Join-Path $scripts '.state\worktrees\other'
        New-Item -ItemType Directory -Force -Path $discard,(Join-Path $dir 'motor\hooks'),(Join-Path $dir 'kurulum') | Out-Null
        & git.exe init --quiet $dir
        $LASTEXITCODE | Should Be 0
        Set-Content -LiteralPath (Join-Path $dir '.gitignore') -Encoding ASCII -Value '.state/'
        $r = Join-Path $scripts 'test-motor.ps1'
        Copy-Item $runner $r
        Write-TestMotorScript (Join-Path $scripts 'a.Tests.ps1') "Describe 'real' { It 'runs' { 1 | Should Be 1 } }"
        Write-TestMotorScript (Join-Path $discard 'shadow.Tests.ps1') "throw 'runtime copy executed'"
        Set-Content -LiteralPath (Join-Path $scripts 'b.test.mjs') -Encoding ASCII -Value "import test from 'node:test'; test('node discovery fixture', () => {});"
        Set-Content -LiteralPath (Join-Path $discard 'shadow.test.mjs') -Encoding ASCII -Value "throw Error('runtime copy executed');"
        foreach ($flags in @('full','changed')) {
            $extra = @()
            if ($flags -eq 'changed') {
                & git.exe -C $dir add -- motor/scripts/test-motor.ps1
                & git.exe -C $dir -c user.name=fixture -c user.email=t@t commit --quiet -m fixture
                $LASTEXITCODE | Should Be 0
                Add-Content -LiteralPath $r -Encoding UTF8 -Value '# trigger full fallback'
                $extra = @('-Degisen')
            }
            # Empty Node file lists used to trigger automatic discovery in the caller's cwd.
            Push-Location -LiteralPath $dir
            try { $log = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $r -Suite All -PesterMode Combined @extra 2>&1 | Out-String }
            finally { Pop-Location }
            $LASTEXITCODE | Should Be 0
            $log | Should Match 'Pester: 1 source test files'
            $log | Should Match 'Node: 1 test files'
            $log | Should Match 'node discovery fixture'
        }
    }
}

Describe 'Motor test harness BOM guard' {
    It 'fails fast when an untracked PowerShell script has no UTF-8 BOM' {
        $dir=New-TestMotorFixture
        $script=Join-Path $dir 'motor/hooks/new-script.ps1'
        Set-Content -LiteralPath $script -Value "Write-Output 'fixture'"
        $out=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dir 'motor/scripts/doktor.ps1') -Suite Pester 2>&1 | Out-String
        $LASTEXITCODE | Should Be 1
        $out | Should Match 'New PowerShell files require UTF-8 BOM: motor/hooks/new-script\.ps1'
    }
}
Describe 'Motor changed selection and evidence cache' {
    It 'maps a changed script and falls back to full tests when lib.ps1 changes' {
        $dir=New-TestMotorFixture; $r=Join-Path $dir 'motor/scripts/doktor.ps1'
        Write-TestMotorScript (Join-Path $dir 'motor/hooks/kanca.ps1') '# changed'
        $mapped=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $r -Suite Pester -Degisen 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0; $mapped | Should Match 'changed-file mapping'; $mapped | Should Match 'kanca.Tests.ps1'
        Set-Content -LiteralPath (Join-Path $dir 'motor/scripts/codex-kanal/supervisor.test.mjs') -Value "import test from 'node:test'; import assert from 'node:assert/strict'; test('selected mapping fixture',()=>assert.equal(1,1));"
        Add-Content (Join-Path $dir 'motor/scripts/codex-kanal/supervisor.mjs') "`n// fixture edit"
        $nodeMapped=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $r -Suite Node -Degisen 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0; $nodeMapped | Should Match 'changed-file mapping'; $nodeMapped | Should Match 'supervisor.test.mjs'
        Set-Content (Join-Path $dir 'motor/hooks/lib.ps1') '# full gate trigger'
        $full=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $r -Suite Pester -Degisen 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0; $full | Should Match 'full fallback: motor/hooks/lib\.ps1'; $full | Should Match 'doktor.Tests.ps1'
    }
    It 'includes setup tests in the full gate and withholds proof when a test changes the tree' {
        $dir=New-TestMotorFixture; $r=Join-Path $dir 'motor/scripts/doktor.ps1'
        Write-TestMotorScript (Join-Path $dir 'kurulum/kur.Tests.ps1') 'Describe "setup" { It "changes tree" { Set-Content -LiteralPath (Join-Path $PSScriptRoot "changed.txt") -Value "change"; 1 | Should Be 1 } }'
        $out=Join-Path $dir 'motor/scripts/.state/fixture'
        $log=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $r -Suite Pester -ResultsDirectory $out 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0
        (Get-Content (Join-Path $out 'pester.json') -Raw | ConvertFrom-Json).passed | Should Be 3
        $log | Should Match 'tree changed'
        (Test-Path (Join-Path $dir 'motor/scripts/.state/test-kanit.json')) | Should Be $false
    }
    It 'writes proof and skips only matching trees, then runs after content changes' {
        $dir=New-TestMotorFixture; $r=Join-Path $dir 'motor/scripts/doktor.ps1'
        $null=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $r -Suite Pester 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0
        $proof=Get-Content (Join-Path $dir 'motor/scripts/.state/test-kanit.json') -Raw | ConvertFrom-Json
        $proof.tree | Should Not BeNullOrEmpty; $proof.pester | Should Be '3.4.0'; $proof.ps | Should Not BeNullOrEmpty; (@($proof.suites) -contains 'Pester') | Should Be $true; $proof.passed | Should Be 2
        $skip=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $r -Suite Pester -AtlaKanitliysa 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0; $skip | Should Match 'dogrulanmis:'
        Write-TestMotorScript (Join-Path $dir 'motor/scripts/ara.ps1') '# tree changed'
        $rerun=& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $r -Suite Pester -AtlaKanitliysa 2>&1 | Out-String
        $LASTEXITCODE | Should Be 0; $rerun | Should Not Match 'dogrulanmis:'; $rerun | Should Match 'run started'
    }
}
