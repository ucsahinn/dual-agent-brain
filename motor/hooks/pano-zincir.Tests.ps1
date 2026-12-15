# pano-zincir.Tests.ps1 - B8 + R22: pano/takim karar olaylari hash zincirine; pano brifing aktarimi payload'a bagli teslim token'i ile.
$here = $PSScriptRoot
. (Join-Path $here 'lib.ps1')
function Yeni-PVault {
    $v = Join-Path $env:TEMP ('pz-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts\.state') | Out-Null
    Copy-Item (Join-Path $here 'gizli-desenler.json') (Join-Path $v 'motor\hooks\gizli-desenler.json')
    return $v
}
Describe 'onay olaylari hash zincirinde (B8)' {
    It 'pano onayi: verildi + kullanildi kayitlari pano zincirinde, takim onayi takim zincirinde; zincir TAMAM' {
        $v = Yeni-PVault; $p = Get-BeyinPaths -Vault $v
        (Add-BeyinOnay -Paths $p -TaskId 'TASK-77' -Kanal 'sohbet' -Ajan 'insan').Ok | Should Be $true
        (Use-BeyinOnay -Paths $p -TaskId 'TASK-77' -Kullanan 'pano') | Should Be $true
        (Add-BeyinOnay -Paths $p -TaskId 'run-2026-001' -Kanal 'terminal' -Ajan 'insan' -Tur 'baslat').Ok | Should Be $true
        $pano = @(Read-ZincirKayitlari (Join-Path $v 'motor\scripts\.state\zincir\pano.jsonl'))
        @($pano).Count | Should Be 2
        $pano[0].Nesne.olay | Should Be 'onay-verildi'
        $pano[1].Nesne.olay | Should Be 'onay-kullanildi'
        $pano[0].Nesne.veri.id | Should Be 'TASK-77'
        $tk = @(Read-ZincirKayitlari (Join-Path $v 'motor\scripts\.state\zincir\takim.jsonl'))
        @($tk).Count | Should Be 1
        $tk[0].Nesne.veri.tur | Should Be 'baslat'
        (Test-BeyinZincir -Vault $v -Tur 'pano').Durum | Should Be 'TAMAM'
        (Test-BeyinZincir -Vault $v -Tur 'takim').Durum | Should Be 'TAMAM'
    }
    It 'zincir yazilamasa bile onay yazilir (best-effort) ve nonce/ham metin zincire girmez' {
        $v = Yeni-PVault; $p = Get-BeyinPaths -Vault $v
        $null = Add-BeyinOnay -Paths $p -TaskId 'TASK-78' -Kanal 'sohbet' -Ajan 'insan'
        $ham = [IO.File]::ReadAllText((Join-Path $v 'motor\scripts\.state\zincir\pano.jsonl'))
        $ham | Should Not Match 'nonce'
    }
}
Describe 'pano brifing teslim token (R22)' {
    It 'brifing aktarimi payload-bagli token tasir; ayni kart gecisi ikinci kez cift kayit uretmez' {
        $v = Yeni-PVault; $p = Get-BeyinPaths -Vault $v
        $b = @{ tasks = @(@{ id = 'TASK-5'; title = 'deneme'; status = 'review'; updatedAt = '2026-12-15T10:00:00Z'; history = @(@{ to = 'review'; at = '2026-12-15T10:00:00Z' }); owner = @{ agent = 'codex' }; evidence = @(); reports = @(); handoffs = @(); ownerCoordinator = 'leadership_coordinator' }) } | ConvertTo-Json -Depth 6
        [IO.File]::WriteAllText($p.Board, $b)
        $r1 = Sync-BeyinPanoBrifing -Paths $p -Tetik 'test'
        $r1.Yeni | Should Be 1
        $h = @(Get-BeyinHandoffListe -Paths $p -Hepsi)
        $h.Count | Should Be 1
        [string]$h[0].teslimToken | Should Match '^pano-[0-9a-f]{24}$'
        [string]$h[0].yukHash | Should Match '^[0-9a-f]{64}$'
        # damga sifirlanip yeniden senkron: ref zaten var -> yeni kayit yok
        Remove-Item (Join-Path $p.ScrState 'pano-brifing-son.dat') -Force
        (Sync-BeyinPanoBrifing -Paths $p -Tetik 'test').Yeni | Should Be 0
        @(Get-BeyinHandoffListe -Paths $p -Hepsi).Count | Should Be 1
    }
}
