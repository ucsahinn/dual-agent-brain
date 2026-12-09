# kaynak-1109.Tests.ps1 - 1.10.9 / E48: session-start makbuzu acilis kaynagini (source) tasir.
# Resume orani daha once olculemiyordu: makbuzun 'reason' alani yalniz isci/tam/hafif tutuyordu.
# Calistirma (tek dosya, Pester 3):
#   powershell -NoProfile -ExecutionPolicy Bypass -Command "Import-Module Pester -MaximumVersion 3.99; Invoke-Pester -Script 'motor/hooks/kaynak-1109.Tests.ps1'"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here 'lib.ps1')

function New-KaynakVault {
    $tv = Join-Path $env:TEMP ('beyin-kaynak-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path (Join-Path $tv 'motor\hooks'), (Join-Path $tv 'motor\scripts\.state\sessions') | Out-Null
    foreach ($f in @('lib.ps1', 'lib-hizli.ps1', 'gizli-desenler.json', 'session-start.ps1')) { Copy-Item (Join-Path $here $f) (Join-Path $tv "motor\hooks\$f") }
    Set-Content -Path (Join-Path $tv '.beyin-version') -Value '1.0.0'
    return $tv
}
function Invoke-KaynakStart([string]$Vault, [hashtable]$Payload) {
    $in = Join-Path $env:TEMP ('kaynak-in-' + [guid]::NewGuid().ToString('N') + '.json')
    $out = Join-Path $env:TEMP ('kaynak-out-' + [guid]::NewGuid().ToString('N') + '.json')
    [IO.File]::WriteAllText($in, ($Payload | ConvertTo-Json -Compress), (New-Object Text.UTF8Encoding $false))
    $eskiV = $env:BEYIN_VAULT; $env:BEYIN_VAULT = $Vault
    try { cmd /c "powershell -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Vault 'motor\hooks\session-start.ps1')`" < `"$in`" > `"$out`" 2>&1" | Out-Null }
    finally { $env:BEYIN_VAULT = $eskiV; Remove-Item -LiteralPath $in, $out -Force -ErrorAction SilentlyContinue }
}

Describe 'session-start makbuzu: source=startup|resume|clear|compact (E48)' {
    $tv = New-KaynakVault
    $tp = Get-BeyinPaths -Vault $tv
    try {
        foreach ($s in @('startup', 'resume', 'clear', 'compact')) {
            Invoke-KaynakStart $tv @{ session_id = "kaynak-$s"; cwd = $tv; hook_event_name = 'SessionStart'; source = $s }
        }
        Invoke-KaynakStart $tv @{ session_id = 'kaynak-yok'; cwd = $tv; hook_event_name = 'SessionStart' }
        Invoke-KaynakStart $tv @{ session_id = 'kaynak-garip'; cwd = $tv; hook_event_name = 'SessionStart'; source = 'x;y=z secret-ish' }
        $mk = @(Read-BeyinMakbuz -Paths $tp -Gun 1 | Where-Object { $_.script -eq 'session-start' })
    } finally { }
    foreach ($s in @('startup', 'resume', 'clear', 'compact')) {
        It "source=$s makbuz notuna yazilir" {
            $m = @($mk | Where-Object { $_.key -like "*kaynak-$s*" -or $_.key -eq (Get-BeyinSessionKey -SessionId "kaynak-$s") })
            $m.Count | Should Be 1
            ([string]$m[0].note) | Should Match "^source=$s;"
        }
    }
    It 'source yoksa source=yok; taninmayan deger kisitlanir (serbest metin makbuza girmez)' {
        $m1 = @($mk | Where-Object { $_.key -eq (Get-BeyinSessionKey -SessionId 'kaynak-yok') })
        ([string]$m1[0].note) | Should Match '^source=yok;'
        $m2 = @($mk | Where-Object { $_.key -eq (Get-BeyinSessionKey -SessionId 'kaynak-garip') })
        ([string]$m2[0].note) | Should Match '^source=bilinmiyor;'
        ([string]$m2[0].note) | Should Not Match 'secret-ish'
    }
    It 'mevcut not alanlari korunur (uzunluk/tavan/maske)' {
        ([string]$mk[0].note) | Should Match 'uzunluk=\d+; tavan=\d+; dusen='
    }
    Remove-Item -LiteralPath $tv -Recurse -Force -ErrorAction SilentlyContinue
}
