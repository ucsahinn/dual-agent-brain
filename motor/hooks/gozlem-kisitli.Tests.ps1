# gozlem-kisitli.Tests.ps1 - B10: guvenilmeyen gozlemleri isleyen alt surec kisitli; bitis kaydi olmadan arsivlenmez.
. (Join-Path $PSScriptRoot 'gozlem-kisitli.ps1')
Describe 'Get-BeyinGozlemClaudeArgs (B10)' {
    $a = Get-BeyinGozlemClaudeArgs -Model 'haiku'
    It 'yalniz Read ve Write araclari; MCP sikidir; ayar kaynaklari bos; oturum kaydi yok' {
        $a | Should Match '--tools "Read,Write"'
        $a | Should Match '--restricted'
        $a | Should Match '--strict-mcp-config'
        $a | Should Match '--setting-sources ""'
        $a | Should Match '--no-session-persistence'
        $a | Should Match '--disable-slash-commands'
        $a | Should Not Match 'Bash|Edit|WebFetch|WebSearch|--mcp-config|--dangerously'
    }
}
Describe 'gozlem arsivleme bitis kaydi (B10)' {
    function Yeni-Gozlem {
        $d = Join-Path $env:TEMP ('gz-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); New-Item -ItemType Directory $d | Out-Null
        $f = Join-Path $d 'gozlem-1.md'; Set-Content $f 'gozlem icerigi'
        return @{ Dir = $d; Dosya = $f; Arsiv = (Join-Path $d 'arsiv') }
    }
    It 'bitis kaydi yoksa arsivlenmez' {
        $g = Yeni-Gozlem
        (Move-BeyinGozlemArsiv -Yol $g.Dosya -ArsivDizin $g.Arsiv).Kod | Should Be 'BITIS_YOK'
        Test-Path $g.Dosya | Should Be $true
    }
    It 'bitis kaydi + eslesen hash ile arsivlenir' {
        $g = Yeni-Gozlem
        Set-BeyinGozlemBitti -Yol $g.Dosya -Sonuc 'tamam'
        (Move-BeyinGozlemArsiv -Yol $g.Dosya -ArsivDizin $g.Arsiv).Kod | Should Be 'ARSIVLENDI'
        Test-Path $g.Dosya | Should Be $false
        Test-Path (Join-Path $g.Arsiv 'gozlem-1.md') | Should Be $true
    }
    It 'bitis kaydindan sonra dosya degisirse (hash uyusmaz) arsivlenmez' {
        $g = Yeni-Gozlem
        Set-BeyinGozlemBitti -Yol $g.Dosya -Sonuc 'tamam'
        Add-Content $g.Dosya 'sonradan eklendi'
        (Move-BeyinGozlemArsiv -Yol $g.Dosya -ArsivDizin $g.Arsiv).Kod | Should Be 'HASH_UYUSMAZ'
        Test-Path $g.Dosya | Should Be $true
    }
    It "'hata' sonuclu bitis kaydi arsivlemeye izin vermez" {
        $g = Yeni-Gozlem
        Set-BeyinGozlemBitti -Yol $g.Dosya -Sonuc 'hata'
        (Move-BeyinGozlemArsiv -Yol $g.Dosya -ArsivDizin $g.Arsiv).Kod | Should Be 'BASARISIZ_SONUC'
    }
}
