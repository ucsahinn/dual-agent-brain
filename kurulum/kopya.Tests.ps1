# Kurulu kopya denetimi. Gercek ev, kanca ve zamanlayiciya dokunma.
$kok = Split-Path $PSScriptRoot -Parent
$yardimci = Join-Path $PSScriptRoot 'kurulu-kopyalar.ps1'
Describe 'Kurulu kopyalar' {
    It 'ayri vault tekrar kurulabilir ve kaynak depo isareti tasimaz' {
        $hedef = Join-Path $TestDrive 'bos vault'
        # Yalniz dagitim betikleri ve asgari motorla sinanir.
        $paket = Join-Path $TestDrive 'paket'
        $kd = Join-Path $paket 'kurulum'
        [void][IO.Directory]::CreateDirectory($kd)
        foreach ($ad in 'kur.ps1','kurulu-kopyalar.ps1','beyin.ps1','beyin-launcher.ps1','beyin-launcher-sim.ps1','kaldir.ps1','zamanla.ps1','KILAVUZ.md') {
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot $ad) -Destination $kd
        }
        [IO.File]::WriteAllText((Join-Path $kd 'DEPO-README.md'),'kaynak')
        [IO.File]::WriteAllText((Join-Path $paket '.beyin-version'),'1.0.0')
        foreach ($alt in 'hooks','scripts') {
            $md = Join-Path $paket "motor\$alt"
            [void][IO.Directory]::CreateDirectory($md)
            foreach ($n in 1..5) { [IO.File]::WriteAllText((Join-Path $md "$n.ps1"),'# test') }
        }
        $cikti = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $kd 'kur.ps1') -Vault $hedef -YalnizVault 2>&1
        if ($LASTEXITCODE -ne 0) { throw ($cikti | Select-Object -Last 12 | Out-String) }
        foreach ($ad in 'kur.ps1','kaldir.ps1','zamanla.ps1','kurulu-kopyalar.ps1','beyin.ps1','beyin-launcher.ps1','beyin-launcher-sim.ps1') {
            Test-Path -LiteralPath (Join-Path $hedef "kurulum\$ad") | Should Be $true
        }
        Test-Path -LiteralPath (Join-Path $hedef 'kurulum\DEPO-README.md') | Should Be $false
    }
    It 'BOM ve CRLF farki temiz, eski, eksik veya buyuk-kucuk harfi farkli dosya sorun' {
        . $yardimci
        $ev = Join-Path $TestDrive 'ev'
        $liste = @(Get-BeyinKopyalar $ev)
        $liste.Count | Should Be 7
        foreach ($d in $liste) {
            [void][IO.Directory]::CreateDirectory((Split-Path $d.H -Parent))
            $s = if ($d.K -eq 'beyin.cmd') { $d.Metin } else { [IO.File]::ReadAllText((Join-Path $PSScriptRoot $d.K)) }
            [IO.File]::WriteAllText($d.H,($s -replace '\r?\n',"`n"), [Text.UTF8Encoding]::new($false))
        }
        @(Get-BeyinKopyaFarki $PSScriptRoot $ev).Count | Should Be 0
        foreach ($d in $liste) {
            $eski = [IO.File]::ReadAllText($d.H)
            [IO.File]::WriteAllText($d.H,$eski.ToUpperInvariant())
            (@(Get-BeyinKopyaFarki $PSScriptRoot $ev) -contains [IO.Path]::GetFileName($d.K)) | Should Be $true
            [IO.File]::WriteAllText($d.H,$eski)
        }
        @(Get-BeyinKopyaFarki $PSScriptRoot (Join-Path $TestDrive 'yok')).Count | Should Be 7
    }
    It 'doktor eksik kopyayi adi ve onarim komutuyla raporlar' {
        $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $kok 'motor\scripts\doktor.ps1'), [ref]$null, [ref]$null)
        $blok = $ast.Find({ param($n) $n -is [Management.Automation.Language.TryStatementAst] -and $n.Body.Extent.Text.Contains('Get-BeyinKopyaFarki ') }, $true)
        function Add-Row($ad,$ok,$detay,$cozum,$durum) { @{ Ok=$ok; Detay=$detay; Cozum=$cozum } }
        $Vault = $kok
        $once = $env:USERPROFILE
        try {
            $env:USERPROFILE = Join-Path $TestDrive 'yeni ev'
            $r = & ([scriptblock]::Create($blok.Extent.Text))
            $r.Ok | Should Be $false
            $r.Detay | Should Match 'beyin.cmd'
            $r.Detay | Should Match 'prompt-counter-native.mjs'
            $r.Cozum | Should Match 'beyin kur'
        } finally { $env:USERPROFILE = $once }
    }
    It 'kayitli vault yokken gorev yazma veya kaldirma adimina gecmez' {
        $s = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'zamanla.ps1'))
        $parca = $s.Substring(0,$s.IndexOf('$GOREVLER ='))
        $probe = Join-Path $TestDrive 'sahip.ps1'
        [IO.File]::WriteAllText($probe,$parca + 'exit 99')
        $once = $env:USERPROFILE
        try {
            $env:USERPROFILE = $TestDrive
            foreach ($ek in @(@('-Kaldir'),@('-Vault',$TestDrive))) {
                & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $probe @ek | Out-Null
                $LASTEXITCODE | Should Be 2
            }
        } finally { $env:USERPROFILE = $once }
    }
}
