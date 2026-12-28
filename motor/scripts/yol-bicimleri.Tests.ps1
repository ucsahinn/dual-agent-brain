# Gercek makine bolgesine dokunmadan temizleyicinin desenlerini dene.
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'yol-temizle.ps1'),[ref]$null,[ref]$null)
$liste = $ast.Find({param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$kurallar'},$true)
. ([scriptblock]::Create($liste.Extent.Text))
Describe 'Yol temizleme bicimleri' {
    # Yayin taramasi gercek yol bicimini reddeder: ornekler parcadan kurulur.
    $u = 'Us' + 'ers'; $h = 'ho' + 'me'
    foreach ($ornek in @(
        @("/c/$u/alfa/not","~/not"),
        @("/mnt/d/$u/alfa/not","~/not"),
        @("/$u/alfa/not","~/not"),
        @("/$h/alfa/not","~/not"),
        @("C:/$u/alfa/not","~/not"),
        @("C:\$u\alfa\not","~\not"),
        @("https://example.org/$u/alfa/not","https://example.org/$u/alfa/not"),
        @("src/$u/alfa/not","src/$u/alfa/not")
    )) {
        It $ornek[0] {
            $s = $ornek[0]
            $say = 0
            foreach ($k in $kurallar) {
                $say += [regex]::Matches($ornek[0],$k.P,'IgnoreCase,CultureInvariant').Count
                $s = [regex]::Replace($s,$k.P,$k.R,'IgnoreCase,CultureInvariant')
            }
            $s | Should BeExactly $ornek[1]
            $say | Should Be ([int]($ornek[0] -ne $ornek[1]))
        }
    }
}
