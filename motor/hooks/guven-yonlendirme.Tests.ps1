# guven-yonlendirme.Tests.ps1 - G12: guvenilmeyen oturum -> karantina yonlendirmesi (flush isareti + compile filtresi baglantisi).
$here = $PSScriptRoot
$kok = Split-Path (Split-Path $here -Parent) -Parent
. (Join-Path $here 'lib.ps1')
function Yeni-Transkript([string]$Arac) {
    $f = Join-Path $env:TEMP ('gv-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.jsonl')
    $satir = '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"' + $Arac + '","input":{}}]}}'
    [IO.File]::WriteAllText($f, $satir + "`n", (New-Object Text.UTF8Encoding $false))
    return $f
}
Describe 'Get-BeyinOturumGuveni (G12)' {
    It 'WebFetch kullanan oturum dusuk guvenli' {
        $f = Yeni-Transkript 'WebFetch'; (Get-BeyinOturumGuveni -TranscriptPath $f).Guven | Should Be 'dusuk'; Remove-Item $f
    }
    It 'e-posta/MCP araci kullanan oturum dusuk guvenli' {
        $f = Yeni-Transkript 'mcp__gmail__read_thread'; (Get-BeyinOturumGuveni -TranscriptPath $f).Guven | Should Be 'dusuk'; Remove-Item $f
    }
    It 'sade oturum normal; BEYIN_GUVENSIZ_OTURUM=1 acik isaretiyle dusuk (dis repo gibi tespit edilemeyenler icin)' {
        $f = Yeni-Transkript 'Read'
        (Get-BeyinOturumGuveni -TranscriptPath $f).Guven | Should Be 'normal'
        $env:BEYIN_GUVENSIZ_OTURUM = '1'
        try { $g = Get-BeyinOturumGuveni -TranscriptPath $f } finally { Remove-Item Env:BEYIN_GUVENSIZ_OTURUM -ErrorAction SilentlyContinue }
        $g.Guven | Should Be 'dusuk'
        (@($g.Araclar) -join ',') | Should Match 'isaret'
        Remove-Item $f
    }
}
Describe 'compile baglantisi (G12)' {
    It 'compile.ps1 gunluk metnini korpusa girmeden Move-BeyinGuvensizBloklarKarantina ile suzer' {
        $t = [IO.File]::ReadAllText((Join-Path $kok 'motor\scripts\compile.ps1'))
        $t | Should Match 'Move-BeyinGuvensizBloklarKarantina'
        $t | Should Match '\$parca = "`n`n===== \$\(\$l\.BaseName\) =====`n" \+ \$gunMetni'
    }
}
