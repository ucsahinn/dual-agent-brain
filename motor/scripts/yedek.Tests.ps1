# yedek.Tests.ps1 - beyin yedek dagiticisi (2026-11-10): brain-cli basarisizsa motorun kendi yedegine duser.
Describe 'beyin yedek: brain-cli basarisizliginda yerli yedege dusus (2026-11-10)' {
    BeforeAll {
        $script:kaynak = [IO.File]::ReadAllText((Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'kurulum\beyin.ps1'))
        $i = $script:kaynak.IndexOf("& node `$cli backup --target `$vault --apply")
        $script:parca = $(if ($i -ge 0) { $script:kaynak.Substring($i, [Math]::Min(900, $script:kaynak.Length - $i)) } else { '' })
    }
    It 'brain-cli cagrisi var ve cikis kodu saklaniyor' {
        $script:parca | Should Not BeNullOrEmpty
        $script:parca | Should Match '\$cliKod = \$LASTEXITCODE'
    }
    It 'sifir olmayan kodda yedek.ps1 cagriliyor' {
        $script:parca | Should Match 'if \(\$cliKod -ne 0\)'
        $script:parca | Should Match "Cagir 'yedek\.ps1'"
    }
    It 'yerli yedek .state klasorlerini haric tutar' {
        [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'yedek.ps1')) | Should Match "\`$HARIC_AD\s+=\s+@\('\.state'\)"
    }
}

Describe 'beyin yedek: brain-cli backup-* budamasi (2026-11-10)' {
    BeforeAll {
        $kaynak = [IO.File]::ReadAllText((Join-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) 'kurulum\beyin.ps1'))
        $bas = $kaynak.IndexOf('        $tut = 5')
        $son = $kaynak.IndexOf('exit $cliKod', $bas)
        $script:blok = $(if ($bas -ge 0 -and $son -gt $bas) { $kaynak.Substring($bas, $son - $bas) } else { '' })
        function script:Yeni-Kok([string[]]$Tam, [string[]]$Yarim) {
            $k = Join-Path ([IO.Path]::GetTempPath()) ('beyin-buda-' + [guid]::NewGuid().ToString('N'))
            foreach ($n in $Tam) { $d = Join-Path $k ".brain\backups\$n"; New-Item -ItemType Directory -Force -Path $d | Out-Null; Set-Content (Join-Path $d 'manifest.json') '{}' }
            foreach ($n in $Yarim) { New-Item -ItemType Directory -Force -Path (Join-Path $k ".brain\backups\$n") | Out-Null }
            New-Item -ItemType Directory -Force -Path (Join-Path $k '.brain\backups\beyin-2026-01-01T00-00-00') | Out-Null
            return $k
        }
        function script:Kos([string]$Kok, [object[]]$Gecen) {
            $vault = $Kok; $a = [pscustomobject]@{ Gecen = $Gecen }
            & ([scriptblock]::Create($script:blok)) | Out-Null
            @(Get-ChildItem (Join-Path $Kok '.brain\backups') -Directory | ForEach-Object Name | Sort-Object)
        }
    }
    It 'budama blogu bulunuyor' { $script:blok | Should Match 'manifest\.json' }
    It 'en yeni N tam yedegi tutar, yarim ve beyin-* klasorlerine dokunmaz' {
        $k = Yeni-Kok -Tam @('backup-2026-01-01', 'backup-2026-01-02', 'backup-2026-01-03', 'backup-2026-01-04') -Yarim @('backup-2026-01-05')
        try {
            $kalan = Kos $k @('-tut', '2')
            ($kalan -join ',') | Should Be 'backup-2026-01-03,backup-2026-01-04,backup-2026-01-05,beyin-2026-01-01T00-00-00'
        } finally { Remove-Item $k -Recurse -Force }
    }
    It '-Tut 0 budamayi kapatir' {
        $k = Yeni-Kok -Tam @('backup-2026-01-01', 'backup-2026-01-02', 'backup-2026-01-03') -Yarim @()
        try { (Kos $k @('-tut', '0')).Count | Should Be 4 } finally { Remove-Item $k -Recurse -Force }
    }
    It 'varsayilan 5 tutar' {
        $k = Yeni-Kok -Tam @(1..7 | ForEach-Object { "backup-2026-01-0$_" }) -Yarim @()
        try { (Kos $k @()).Count | Should Be 6 } finally { Remove-Item $k -Recurse -Force }
    }
}

Describe 'beyin yedek: uzun yol ve okunamayan klasor' {
    BeforeAll {
        $script:kokler = @()
        function script:Uzun([string]$Yol) { '\\?\' + $Yol }
        function script:Yeni-Vault {
            $v = Join-Path ([IO.Path]::GetTempPath()) ('yd-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
            New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks') | Out-Null
            $lib = Join-Path $PSScriptRoot '..\hooks\lib.ps1'
            [IO.File]::WriteAllText((Join-Path $v 'motor\hooks\lib.ps1'), ". '$lib'", (New-Object Text.UTF8Encoding($true)))
            [IO.File]::WriteAllText((Join-Path $v 'not.md'), 'kisa')
            $script:kokler += $v
            return $v
        }
        function script:Kos-Yedek([string]$V, [string[]]$Ek = @()) {
            $c = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'yedek.ps1') -Vault $V @Ek)
            $kod = $LASTEXITCODE
            $d = @(Get-ChildItem -LiteralPath (Join-Path $V '.brain\backups') -Directory | Sort-Object Name)
            @{ Kod = $kod; Metin = ($c -join "`n"); Klasorler = $d }
        }
    }
    AfterAll {
        foreach ($k in $script:kokler) { try { [IO.Directory]::Delete((Uzun $k), $true) } catch { } }
    }
    It '260 karakteri asan dosyayi da yedekler; uzun yollu eski yedek budanabilir' {
        $v = Yeni-Vault
        $rel = ((1..6 | ForEach-Object { 'a' * 45 }) -join '\') + '\uzun.md'
        [IO.Directory]::CreateDirectory((Uzun (Split-Path "$v\$rel" -Parent))) | Out-Null
        [IO.File]::WriteAllText((Uzun "$v\$rel"), 'uzun icerik')
        $r = Kos-Yedek $v
        $r.Kod | Should Be 0
        $h = $r.Klasorler[-1].FullName
        [IO.File]::Exists((Uzun "$h\$rel")) | Should Be $true
        Test-Path -LiteralPath (Join-Path $h 'TAMAM.txt') | Should Be $true
        Start-Sleep -Milliseconds 1100
        $r2 = Kos-Yedek $v @('-Tut', '1')
        $r2.Kod | Should Be 0
        $r2.Klasorler.Count | Should Be 1
    }
    It 'listelenemeyen klasor varsa TAMAM.txt yazmaz' {
        $v = Yeni-Vault
        $kapali = Join-Path $v 'kapali'
        New-Item -ItemType Directory -Force -Path $kapali | Out-Null
        [IO.File]::WriteAllText((Join-Path $kapali 'gizli.md'), 'x')
        $kim = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        & icacls $kapali /deny "*${kim}:(RD)" | Out-Null
        try {
            $r = Kos-Yedek $v
            $r.Kod | Should Be 3
            Test-Path -LiteralPath (Join-Path $r.Klasorler[-1].FullName 'TAMAM.txt') | Should Be $false
        } finally { & icacls $kapali /remove:d "*$kim" | Out-Null }
    }
}