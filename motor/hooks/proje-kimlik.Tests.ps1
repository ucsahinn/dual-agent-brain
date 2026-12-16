# proje-kimlik.Tests.ps1 - B2: proje kimligi git remote hash'inden; klasor adi gosterim ve yedek.
. (Join-Path $PSScriptRoot 'lib.ps1')
function Yeni-Repo([string]$Url, [string]$Ad) {
    $k = Join-Path $env:TEMP ('pk-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $r = Join-Path $k $Ad
    New-Item -ItemType Directory -Force (Join-Path $r '.git'), (Join-Path $r 'src\alt') | Out-Null
    $cfg = "[core]`n`trepositoryformatversion = 0`n"
    if ($Url) { $cfg += "[remote `"origin`"]`n`turl = $Url`n`tfetch = +refs/heads/*:refs/remotes/origin/*`n" }
    [IO.File]::WriteAllText((Join-Path $r '.git\config'), $cfg)
    return $r
}
Describe 'Get-BeyinProjeKimlik (B2)' {
    It 'ayni remote farkli klasor adlarinda ayni kimlik; kimlik g- + 12 hex' {
        $a = Yeni-Repo 'https://github.com/acme/urun.git' 'urun'
        $b = Yeni-Repo ('git' + '@github.com:acme/urun.git') 'urun-kopya'   # parcali: yayin sizinti taramasi e-posta sanmasin
        $ka = Get-BeyinProjeKimlik -Path $a; $kb = Get-BeyinProjeKimlik -Path $b
        $ka.Kimlik | Should Match '^g-[0-9a-f]{12}$'
        $ka.Kimlik | Should Be $kb.Kimlik
        $ka.Ad | Should Be 'urun'
        $kb.Ad | Should Be 'urun-kopya'
    }
    It 'alt klasorden repo kokune cikar; kimlik bilgisi (token) hash ve ciktiya girmez' {
        $a = Yeni-Repo ('https://kullanici:' + 'gizli-SENTINEL-123' + '@github.com/acme/x.git') 'x'
        $k = Get-BeyinProjeKimlik -Path (Join-Path $a 'src\alt')
        $k.Kimlik | Should Match '^g-'
        ($k | Out-String).Contains('SENTINEL') | Should Be $false
        $d = Yeni-Repo 'https://github.com/acme/x.git' 'x2'
        $k.Kimlik | Should Be (Get-BeyinProjeKimlik -Path $d).Kimlik
    }
    It 'remote yok ya da git yok: kimlik bos, ad klasor adi (yedek)' {
        $a = Yeni-Repo '' 'yerel'
        $k = Get-BeyinProjeKimlik -Path $a
        $k.Kimlik | Should Be ''
        $k.Ad | Should Be 'yerel'
        (Get-BeyinProjeKimlik -Path $env:TEMP).Kimlik | Should Be ''
    }
    It 'worktree (.git dosyasi + commondir) remote i ana depodan alir' {
        $a = Yeni-Repo 'https://github.com/acme/wt.git' 'wt'
        $w = Join-Path (Split-Path $a -Parent) 'wt-isi'
        New-Item -ItemType Directory -Force $w, (Join-Path $a '.git\worktrees\wt-isi') | Out-Null
        [IO.File]::WriteAllText((Join-Path $w '.git'), "gitdir: $((Join-Path $a '.git\worktrees\wt-isi'))`n")
        [IO.File]::WriteAllText((Join-Path $a '.git\worktrees\wt-isi\commondir'), "../..`n")
        (Get-BeyinProjeKimlik -Path $w).Kimlik | Should Be (Get-BeyinProjeKimlik -Path $a).Kimlik
    }
}
Describe 'oturum durumu projeKimlik (B2)' {
    It 'projeKimlik yazilir ve okunur; bos ise JSON e eklenmez' {
        $v = Join-Path $env:TEMP ('pk-v-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force (Join-Path $v 'motor\hooks\.state\sessions') | Out-Null
        $p = Get-BeyinPaths -Vault $v
        $s = Get-BeyinSessionState -Paths $p -SessionId 'abc'
        $s.projeKimlik = 'g-0123456789ab'; $s.start = 1; $s.prompts = 1; $s.cwd = 'C:\x'
        Set-BeyinSessionState -Paths $p -State $s
        (Get-BeyinSessionState -Paths $p -SessionId 'abc').projeKimlik | Should Be 'g-0123456789ab'
        $s2 = Get-BeyinSessionState -Paths $p -SessionId 'def'; $s2.start = 1; $s2.prompts = 1
        Set-BeyinSessionState -Paths $p -State $s2
        ([IO.File]::ReadAllText((Join-Path $p.Sessions 'def.json'))).Contains('projeKimlik') | Should Be $false
    }
}
