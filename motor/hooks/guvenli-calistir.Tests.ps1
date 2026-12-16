# guvenli-calistir.Tests.ps1 - G19: kimlik bilgisi tasiyan CLI'lar mutlak yol + dar env izin listesi ile.
. (Join-Path $PSScriptRoot 'guvenli-calistir.ps1')
Describe 'Resolve-BeyinCli (G19)' {
    It 'bilinen bir uygulamayi mutlak yola cozer (alias/function degil)' {
        $y = Resolve-BeyinCli -Ad 'node'
        [IO.Path]::IsPathRooted($y) | Should Be $true
        Test-Path -LiteralPath $y -PathType Leaf | Should Be $true
    }
    It 'bulunamayan ad $null doner; gecersiz ad (yol ayiricisi/bosluk) reddedilir' {
        Resolve-BeyinCli -Ad 'beyin-yok-boyle-bir-arac' | Should Be $null
        Resolve-BeyinCli -Ad '..\evil' | Should Be $null
        Resolve-BeyinCli -Ad 'a b' | Should Be $null
    }
    It 'gecici dizin / calisma dizini altindaki (ekilmis olabilecek) ikili reddedilir' {
        $d = Join-Path $env:TEMP ('gc-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-Item -ItemType Directory $d | Out-Null
        Set-Content (Join-Path $d 'sahte-arac.cmd') '@echo evil'
        $eski = $env:PATH; $env:PATH = "$d;$eski"
        try { Resolve-BeyinCli -Ad 'sahte-arac' | Should Be $null } finally { $env:PATH = $eski }
    }
}
Describe 'Invoke-BeyinCli env izin listesi (G19/R24)' {
    It 'izin listesi disindaki degiskenler (sir sentinel) alt surece GECMEZ' {
        $env:BEYIN_SENTINEL_SECRET = ('SENTINEL-' + 'SIR-' + 'DEGERI-42')   # parcali: yayin sizinti taramasi ornegi sir sanmasin
        try {
            $r = Invoke-BeyinCli -Ad 'node' -Arguments @('-e', 'console.log(process.env.BEYIN_SENTINEL_SECRET || "yok")') -Test
            $r.Kod | Should Be 0
            $r.Out.Trim() | Should Be 'yok'
            $r.Out.Contains('SENTINEL-SIR') | Should Be $false
        } finally { Remove-Item Env:BEYIN_SENTINEL_SECRET -ErrorAction SilentlyContinue }
    }
    It 'PATH ve SystemRoot gecer, arac calisir; zaman asimi sureci oldurur' {
        $r = Invoke-BeyinCli -Ad 'node' -Arguments @('-e', 'console.log(!!process.env.SystemRoot && !!process.env.PATH)') -Test
        $r.Out.Trim() | Should Be 'true'
        $t = Invoke-BeyinCli -Ad 'node' -Arguments @('-e', 'setTimeout(()=>{}, 20000)') -TimeoutMs 800 -Test
        $t.ZamanAsimi | Should Be $true
    }
    It 'cikti ve hata metni sentinel sir icerirse maskelenir (gizli-desenler)' {
        $sent = 'ghp_' + ('A1b2C3d4E5' * 4).Substring(0, 36)
        $r = Invoke-BeyinCli -Ad 'node' -Arguments @('-e', "console.log('token $sent')") -Test
        $r.Out.Contains($sent) | Should Be $false
    }
}
Describe 'Get-BeyinClaudeExe G19 baglantisi' {
    It 'lib.ps1 yuklenince Resolve-BeyinCli kullanilabilir ve claude sonucu mutlak yol ya da $null' {
        . (Join-Path $PSScriptRoot 'lib.ps1')
        (Get-Command Resolve-BeyinCli -ErrorAction SilentlyContinue) | Should Not BeNullOrEmpty
        $c = Get-BeyinClaudeExe
        if ($c) { [IO.Path]::IsPathRooted($c) | Should Be $true }
    }
}
