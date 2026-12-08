$here = Split-Path -Parent $MyInvocation.MyCommand.Path

Describe 'prompt-counter fast library call graph' {
    It 'defines every called helper in lib-hizli.ps1 or the hook itself' {
        $hookTokens = $null; $hookErrors = $null
        $hookAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $here 'prompt-counter.ps1'), [ref]$hookTokens, [ref]$hookErrors)
        $libTokens = $null; $libErrors = $null
        $libAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $here 'lib-hizli.ps1'), [ref]$libTokens, [ref]$libErrors)
        @($hookErrors + $libErrors).Count | Should Be 0

        $defined = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($ast in @($hookAst, $libAst)) {
            foreach ($function in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
                [void]$defined.Add($function.Name)
            }
        }
        $missing = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($command in $hookAst.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true)) {
            $name = $command.GetCommandName()
            if (-not $name -or $defined.Contains($name)) { continue }
            $native = @(Get-Command -Name $name -ErrorAction SilentlyContinue | Where-Object { $_.CommandType -ne 'Function' })
            if (-not $native.Count) { [void]$missing.Add($name) }
        }
        ($missing.Count -eq 0) | Should Be $true
        if ($missing.Count) { throw ('Missing fast helpers: ' + (($missing | Sort-Object) -join ', ')) }
    }

    It 'has exactly one definition for every helper moved from lib.ps1' {
        $fastTokens = $null; $fastErrors = $null
        $fast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $here 'lib-hizli.ps1'), [ref]$fastTokens, [ref]$fastErrors)
        $fullTokens = $null; $fullErrors = $null
        $full = [Management.Automation.Language.Parser]::ParseFile((Join-Path $here 'lib.ps1'), [ref]$fullTokens, [ref]$fullErrors)
        @($fastErrors + $fullErrors).Count | Should Be 0
        $names = @($fast.EndBlock.Statements | Where-Object { $_ -is [Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object Name)  # yalniz ust duzey; ic ice yerel yardimcilar (Kisa/Zaman) ayri kapsamdir
        foreach ($name in $names) {
            @($names | Where-Object { $_ -eq $name }).Count | Should Be 1
            @($full.EndBlock.Statements | Where-Object { $_ -is [Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -eq $name }).Count | Should Be 0
        }
    }

    It 'Node port counts long prompts and preserves the fifteenth-prompt reminder' {
        $tv = Join-Path $TestDrive 'node-counter'; $hooks = Join-Path $tv 'motor\hooks'
        New-Item -ItemType Directory -Force -Path $hooks | Out-Null
        foreach ($f in 'prompt-counter.mjs','prompt-counter-native.mjs','gizli-desenler.json') { Copy-Item (Join-Path $here $f) (Join-Path $hooks $f) }
        $node = (Get-Command node.exe -ErrorAction Stop).Source
        $stateDir = Join-Path $hooks '.state\sessions'; New-Item -ItemType Directory -Force -Path $stateDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $stateDir 'native-test.json'), '{"prompts":14,"start":1700000000,"agent":"claude"}')
        $payload = @{ session_id='native-test'; cwd=$tv; prompt=('long prompt retrieval state parity ' * 4) } | ConvertTo-Json -Compress
        $out = $payload | & $node (Join-Path $hooks 'prompt-counter.mjs') | Out-String
        $state = Get-Content (Join-Path $stateDir 'native-test.json') -Raw | ConvertFrom-Json
        [int]$state.prompts | Should Be 15
        ([string](ConvertFrom-Json $out).hookSpecificOutput.additionalContext).StartsWith('[Hafiza] 15. mesaj.') | Should Be $true
    }

    It 'Node port redacts retrieved secrets and skips child sessions' {
        $tv = Join-Path $TestDrive 'node-redaction'; $hooks = Join-Path $tv 'motor\hooks'; $concepts = Join-Path $tv '86-compiled\concepts'
        New-Item -ItemType Directory -Force -Path $hooks,$concepts | Out-Null
        foreach ($f in 'prompt-counter.mjs','prompt-counter-native.mjs','gizli-desenler.json') { Copy-Item (Join-Path $here $f) (Join-Path $hooks $f) }
        $sahte = 'sk-' + 'ant-abcdefgh1234567890'   # parcali: yayin taramasi fixture'i sir saymasin
        $note = "---`ntitle: Secret Redaction Cache`nupdated: 2026-12-08`n---`n`nsecret redaction cache fixture api_key=$sahte`n"
        [IO.File]::WriteAllText((Join-Path $concepts 'secret-redaction.md'),$note,(New-Object Text.UTF8Encoding($false)))
        $node = (Get-Command node.exe -ErrorAction Stop).Source
        $payload = @{ session_id='redact-test'; cwd=$tv; prompt='secret redaction cache fixture query' } | ConvertTo-Json -Compress
        $out = $payload | & $node (Join-Path $hooks 'prompt-counter.mjs') | Out-String
        $out | Should Not Match ([regex]::Escape($sahte))
        $child = @{ session_id='child-test'; prompt='child' } | ConvertTo-Json -Compress
        $env:BEYIN_CHILD='1'
        try { $childOut = $child | & $node (Join-Path $hooks 'prompt-counter.mjs') | Out-String } finally { Remove-Item Env:BEYIN_CHILD -ErrorAction SilentlyContinue }
        $childOut | Should Be ''
        (Test-Path (Join-Path $hooks '.state\sessions\child-test.json')) | Should Be $false
    }
}
