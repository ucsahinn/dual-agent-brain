# durum-bilinmiyor.Tests.ps1 - R15 (Beyin): eksik sinyal "-" / yesil degil "bilinmiyor" gosterilir.
$kaynak = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'doktor.ps1'))
Describe 'doktor -Ozet eksik sinyal (R15)' {
    It "satir bulunamadiginda 'bilinmiyor' doner (eski '-' degil)" {
        $kaynak | Should Match "return 'bilinmiyor' \}"
        $kaynak | Should Not Match "tam tarama\)'\ \}; return '-' \}"
    }
    It 'olculemeyen kontrol satirlari OLCULEMEDI durumunu kullanir (SORUN/OK degil)' {
        ([regex]::Matches($kaynak, "Add-Row 'bayat arac cagrilari'[^\r\n]*OLCULEMEDI")).Count | Should BeGreaterThan 0
    }
}
