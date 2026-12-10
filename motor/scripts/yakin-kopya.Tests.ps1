# E36: compile.ps1 TF-IDF yakin-kopya kapisi (fonksiyonlar dosyadan AST ile alinir, betik calismaz).
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'compile.ps1'), [ref]$null, [ref]$null)
foreach ($f in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in @('Get-CompileTokenler', 'Find-CompileYakinKopya') }, $true)) { Invoke-Expression $f.Extent.Text }
Describe 'Find-CompileYakinKopya' {
    $k = @(
        [pscustomobject]@{ Name = 'a.md'; Tok = (Get-CompileTokenler 'powershell kilit dosyasi handle acik kalinca kanal mesgul hatasi verir yeniden dene') },
        [pscustomobject]@{ Name = 'b.md'; Tok = (Get-CompileTokenler 'godot sahnesi headless modda render uretmez dummy renderer') }
    )
    It 'neredeyse ayni metni mevcut nota esler' {
        Find-CompileYakinKopya -Icerik 'powershell kilit dosyasi handle acik kalinca kanal mesgul hatasi verir yeniden dene lutfen' -Korpus $k | Should Be 'a.md'
    }
    It 'farkli metin icin bos doner' {
        Find-CompileYakinKopya -Icerik 'godot fizik motoru zipla yercekimi' -Korpus $k | Should Be ''
    }
    It 'nadir token vetosu: korpusta olmayan 3+ token varsa kopya sayilmaz' {
        Find-CompileYakinKopya -Icerik 'powershell kilit dosyasi handle acik kalinca kanal mesgul hatasi verir yeniden dene zxqone zxqtwo zxqthree' -Korpus $k | Should Be ''
    }
}
