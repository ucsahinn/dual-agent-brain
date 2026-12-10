# E42: goreli tarih dedektoru.
. (Join-Path $PSScriptRoot 'lib.ps1')
Describe 'Get-BeyinGoreliTarih' {
    It 'dun/bugun/gecen hafta yakalanir' {
        $r = @(Get-BeyinGoreliTarih -Text 'Dün test gecti, bugün yayin; geçen hafta da denendi.')
        $r.Count | Should Be 3
    }
    It 'mutlak tarih ve kelime ici eslesme temiz' {
        @(Get-BeyinGoreliTarih -Text '2026-12-10 tarihinde dunya haritasi ve bugunku degil; dünkü').Count | Should Be 0
    }
}
