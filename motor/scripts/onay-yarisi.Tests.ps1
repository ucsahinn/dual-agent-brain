# onay-yarisi.Tests.ps1 - tek kullanimlik onay es zamanli iki komutta bir kez kullanilir; panel biten isi yetim saymaz.
Describe 'tek kullanimlik onay es zamanli kullanimda bir kez gecer' {
    It 'sekiz es zamanli cagridan yalniz biri onayi alir' {
        $kok = Join-Path $TestDrive 'kasa'
        $lib = Join-Path $PSScriptRoot '..\hooks\lib.ps1'
        . $lib
        $p = Get-BeyinPaths -Vault $kok
        New-Item -ItemType Directory -Force -Path (Join-Path $p.ScrState 'approvals') | Out-Null
        $havuz = [runspacefactory]::CreateRunspacePool(8, 8); $havuz.Open()
        $kod = { param($lib, $kok, $kapi, $id)
            . $lib
            $p = Get-BeyinPaths -Vault $kok; $p.Vault = $null
            [void]$kapi.SignalAndWait(60000)
            [bool](Use-BeyinOnay -Paths $p -TaskId $id -Kullanan 'yaris')
        }
        try {
            foreach ($tur in 1..5) {
                $id = "TASK-$tur"
                Write-BeyinText -Path (Get-BeyinOnayYolu -Paths $p -Id $id -Tur '') -Text (@{ taskId = $id; approvedAt = (Get-Date).ToString('o'); kanal = 'test'; kullanildi = ''; kullanan = '' } | ConvertTo-Json -Compress)
                $kapi = New-Object Threading.Barrier 8
                $isler = foreach ($n in 1..8) { $ps = [powershell]::Create(); $ps.RunspacePool = $havuz; [void]$ps.AddScript($kod).AddArgument($lib).AddArgument($kok).AddArgument($kapi).AddArgument($id); @{ Ps = $ps; As = $ps.BeginInvoke() } }
                $alan = @($isler | ForEach-Object { $_.Ps.EndInvoke($_.As); $_.Ps.Dispose() } | Where-Object { $_ -eq $true }).Count
                $alan | Should Be 1
            }
        } finally { $havuz.Close() }
    }
}

Describe 'merkez: biten ya da yavas acilan is yetim sayilmaz' {
    $agac = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'merkez-gelen.ps1'), [ref]$null, [ref]$null)
    $fn = $agac.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'KuyrukIlerlet' }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
    function Read-MerkezIs { param($Paths, $Id) $r = $script:okumalar[[math]::Min($script:sira, $script:okumalar.Count - 1)]; $script:sira++; return $r }
    function Test-MerkezIsCanli($Is) { return $false }
    function IsSonucu($Is, $J, $Yetim) { $script:sonuc = @{ Yetim = [bool]$Yetim; J = $J } }
    function KuyrukIptal($Neden) { $script:iptal = $true }
    foreach ($x in @(
        @{ Ad = 'okuma ile PID denetimi arasinda biten is'; Sn = 30; O = @(@{ durum = 'calisiyor'; pid = 1 }, @{ durum = 'tamam'; pid = 1 }); Sonuc = $true; Yetim = $false }
        @{ Ad = 'sureci olen is'; Sn = 30; O = @(, @{ durum = 'calisiyor'; pid = 1 }); Sonuc = $true; Yetim = $true }
        @{ Ad = 'kaydi 30 saniyedir yazilmamis is'; Sn = 30; O = @(, $null); Sonuc = $false; Yetim = $false }
        @{ Ad = 'kaydi 70 saniyedir yazilmamis is'; Sn = 70; O = @(, $null); Sonuc = $true; Yetim = $true }
    )) {
        It $x.Ad {
            $script:okumalar = $x.O; $script:sira = 0; $script:sonuc = $null; $script:iptal = $false; $script:kuyruk = @()
            $script:aktifIs = @{ Id = 'a'; Basladi = (Get-Date).AddSeconds(-$x.Sn) }
            try { KuyrukIlerlet } catch { }
            [bool]$script:sonuc | Should Be $x.Sonuc
            if ($x.Sonuc) { $script:sonuc.Yetim | Should Be $x.Yetim; $script:iptal | Should Be $x.Yetim }
        }
    }
}

Describe 'merkez: kosan is basarisiz ya da yetim kalinca onayi geri alinir (2026-12-28)' {
    $agac = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'merkez-gelen.ps1'), [ref]$null, [ref]$null)
    $fn = $agac.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'KuyrukIlerlet' }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
    function Read-MerkezIs { param($Paths, $Id) return $script:kayit }
    function Test-MerkezIsCanli($Is) { return $false }
    function IsSonucu($Is, $J, $Yetim) { }
    function KuyrukIptal($Neden) { }
    function Mesaj($m, $r) { }
    function Start-MerkezKomut { param($Paths, $Argv, [switch]$Gorunur) return @{ Ok = $true; Id = 'is-1'; Neden = '' } }
    function Revoke-MerkezOnay { param($Paths, $Idler, $Neden) $script:geri += @($Idler); return 1 }
    foreach ($x in @(
        @{ Ad = 'basarisiz biten is'; Durum = 'hata'; Beklenen = 'baslat R-1' }
        @{ Ad = 'yetim kalan is'; Durum = 'calisiyor'; Beklenen = 'baslat R-1' }
        @{ Ad = 'basarili is'; Durum = 'tamam'; Beklenen = '' }
    )) {
        It $x.Ad {
            $script:geri = @(); $script:aktifIs = $null; $script:kayit = @{ durum = $x.Durum; pid = 1 }
            $script:kuyruk = New-Object System.Collections.Generic.List[object]
            $script:kuyruk.Add(@{ Argv = @('takim', 'start'); Gorunur = $false; Oto = $false; OnayId = 'baslat R-1' })
            KuyrukIlerlet
            $script:aktifIs.Basladi = (Get-Date).AddSeconds(-90)
            KuyrukIlerlet
            ($script:geri -join ',') | Should Be $x.Beklenen
        }
    }
}
