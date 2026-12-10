# G06: kota kapisi karari (sahte vault + sahte Codex oturumu).
Describe 'kota.ps1' {
    It 'Codex esik ustunde -> claude onerir; esik yukselince codex' {
        $kok = Join-Path $env:TEMP ('kota-' + [guid]::NewGuid()); $v = Join-Path $kok 'v'; $h = Join-Path $kok 'h'
        $sd = Join-Path $h '.codex\sessions\2026\12\10'
        New-Item -ItemType Directory -Force (Join-Path $v 'motor\scripts\.state'), $sd | Out-Null
        $gelecek = [DateTimeOffset]::UtcNow.AddDays(2)
        '{"five_hour":{"resets_at":"' + $gelecek.ToString('o') + '","utilization":20},"seven_day":{"resets_at":"' + $gelecek.ToString('o') + '","utilization":30},"ts":"' + [DateTimeOffset]::UtcNow.ToString('o') + '"}' | Set-Content (Join-Path $v 'motor\scripts\.state\kota.json')
        $rs = $gelecek.ToUnixTimeSeconds()
        '{"rate_limits":{"primary":{"used_percent":91.0,"window_minutes":10080,"resets_at":' + $rs + '}}}' | Set-Content (Join-Path $sd 'rollout-x.jsonl')
        $eski = $env:USERPROFILE
        try {
            $env:USERPROFILE = $h
            $j = & (Join-Path $PSScriptRoot 'kota.ps1') -Vault $v -Json | Out-String | ConvertFrom-Json
            $j2 = & (Join-Path $PSScriptRoot 'kota.ps1') -Vault $v -Esik 95 -Json | Out-String | ConvertFrom-Json
        } finally { $env:USERPROFILE = $eski }
        $j.oneri | Should Be 'claude'
        $j.codex.birincil | Should Be 91
        $j.claude.yedi_gun | Should Be 30
        $j2.oneri | Should Be 'codex'
        Remove-Item -Recurse -Force -LiteralPath $kok
    }
}
