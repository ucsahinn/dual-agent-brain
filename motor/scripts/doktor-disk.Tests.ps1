# Run only the disk probe. Get-PSDrive can return a drive without capacity in a sandbox.
$tokens = $null
$errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'doktor.ps1'), [ref]$tokens, [ref]$errors)
$probe = $ast.Find({ param($n)
    $n -is [Management.Automation.Language.TryStatementAst] -and $n.Body.Extent.Text -match "Add-Row 'disk' "
}, $true)
$diskProbe = [scriptblock]::Create($probe.Extent.Text)

Describe 'Doktor disk olcumu' {
    It 'PSDrive kapasitesizken gercek hacmi okur, 0/0 alarmi vermez' {
        function Get-PSDrive { [pscustomobject]@{ Free = $null; Used = $null } }
        function Add-Row { param($Kontrol,$Ok,$Detay,$Duzeltme,$Durum) $Detay }
        $p = @{ ScrState = $TestDrive }
        $actual = & $diskProbe
        $total = [math]::Round([IO.DriveInfo]::new($env:SystemDrive).TotalSize / 1GB, 0)
        $actual | Should Match "/ $total GB bos"
    }
    It 'olculemeyen surucuyu ne dolu ne saglikli sayar' {
        function Get-PSDrive { [pscustomobject]@{ Free = 0; Used = 0 } }
        function Add-Row { param($Kontrol,$Ok,$Detay,$Duzeltme,$Durum) $Durum }
        $p = @{ ScrState = $TestDrive }
        $old = $env:SystemDrive
        try {
            $env:SystemDrive = 'invalid-drive'
            (& $diskProbe) | Should Be 'OLCULEMEDI'
        } finally { $env:SystemDrive = $old }
    }
}
