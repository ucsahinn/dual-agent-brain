# E22: Clear-BeyinOturumDurumu 7 gunden eski teslim isaretlerini ve oturum dosyalarini siler.
. (Join-Path $PSScriptRoot 'lib.ps1')
Describe 'Clear-BeyinOturumDurumu' {
    It '7 gunden eskiyi siler, yeniyi korur' {
        $v = Join-Path $env:TEMP ('od-' + [guid]::NewGuid())
        $scr = Join-Path $v 'motor\scripts\.state'
        $eskiT = New-Item -ItemType Directory -Force (Join-Path $scr 'handoff-teslim\eski')
        $yeniT = New-Item -ItemType Directory -Force (Join-Path $scr 'handoff-teslim\yeni')
        New-Item -ItemType Directory -Force (Join-Path $scr 'handoff-anlik') | Out-Null
        $sd = New-Item -ItemType Directory -Force (Join-Path $v 'motor\hooks\.state\sessions')
        $eskiS = Join-Path $sd 'a.json'; $yeniS = Join-Path $sd 'b.json'
        Set-Content $eskiS '{}'; Set-Content $yeniS '{}'
        $eski = (Get-Date).AddDays(-8)
        $eskiT.LastWriteTime = $eski; (Get-Item $eskiS).LastWriteTime = (Get-Date).AddDays(-15)
        Clear-BeyinOturumDurumu -Paths @{ ScrState = $scr } -Vault $v -Gun 7
        (Test-Path $eskiT.FullName) | Should Be $false
        (Test-Path $yeniT.FullName) | Should Be $true
        (Test-Path (Join-Path $scr 'handoff-anlik')) | Should Be $false
        (Test-Path $eskiS) | Should Be $false
        (Test-Path $yeniS) | Should Be $true
        Remove-Item -Recurse -Force $v
    }
}
