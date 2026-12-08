# Pester 3: private etiketlerinin cikti sozlesmesi.
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here 'lib.ps1')

Describe 'Remove-BeyinPrivate' {
    It 'removes a single private span and preserves surrounding text' {
        $r = Remove-BeyinPrivate -Text 'once <private>gizli</private> sonra' -Vault ''
        $r.Text | Should Be 'once [ozel icerik cikarildi] sonra'
        $r.Removed | Should Be 1
    }

    It 'matches tag names without case sensitivity across lines' {
        $r = Remove-BeyinPrivate -Text "A <PrIvAtE>`nparola`n</pRiVaTe> B" -Vault ''
        $r.Text | Should Be 'A [ozel icerik cikarildi] B'
    }

    It 'handles nested private spans as one omitted region' {
        $r = Remove-BeyinPrivate -Text 'a<private>x<PRIVATE>y</private>z</private>b' -Vault ''
        $r.Text | Should Be 'a[ozel icerik cikarildi]b'
        $r.Removed | Should Be 1
    }

    It 'fails closed through end of input when the close tag is missing' {
        $r = Remove-BeyinPrivate -Text 'safe <private>secret' -Vault ''
        $r.Text | Should Be 'safe [ozel icerik cikarildi]'
    }

    It 'removes tags even inside code fences' {
        $r = Remove-BeyinPrivate -Text "```text`n<private>secret</private>`n```" -Vault ''
        $r.Text | Should Be "```text`n[ozel icerik cikarildi]`n```"
    }

    It 'leaves unmatched closing tags and ordinary text alone' {
        $r = Remove-BeyinPrivate -Text 'x</private> y' -Vault ''
        $r.Text | Should Be 'x</private> y'
        $r.Removed | Should Be 0
    }

    It 'removes repeated independent spans and counts them' {
        $r = Remove-BeyinPrivate -Text '<private>a</private> x <private>b</private>' -Vault ''
        $r.Text | Should Be '[ozel icerik cikarildi] x [ozel icerik cikarildi]'
        $r.Removed | Should Be 2
    }

    It 'returns empty text safely' {
        $r = Remove-BeyinPrivate -Text '' -Vault ''
        $r.Text | Should Be ''
        $r.Removed | Should Be 0
    }
}
