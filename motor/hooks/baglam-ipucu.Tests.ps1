# baglam-ipucu.Tests.ps1 - B1 PowerShell yedek yolu: Node ile ayni esikler/iletiler/isaret dosyasi.
. (Join-Path $PSScriptRoot 'lib-hizli.ps1')
function Yeni-Tr([long]$Token) {
    $f = Join-Path $TestDrive ('ctx-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.jsonl')
    $satir = '{"type":"assistant","message":{"usage":{"input_tokens":' + $Token + ',"cache_read_input_tokens":0,"cache_creation_input_tokens":0,"output_tokens":5}}}'
    [IO.File]::WriteAllText($f, $satir + "`n", (New-Object Text.UTF8Encoding $false)); return $f
}
function Yeni-P { $v = Join-Path $TestDrive ('ctxp-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); return @{ Sessions = (Join-Path $v 'sessions') } }
Describe 'Get-BeyinBaglamIpucu (B1 PS yedek)' {
    BeforeEach { $script:oncekiBaglamAjan = $env:BEYIN_AGENT; $env:BEYIN_AGENT = 'claude' }
    AfterEach { $env:BEYIN_AGENT = $script:oncekiBaglamAjan }
    It 'Codex yuzde 90 ustunde Windows baslaticisini onerir' {
        $env:BEYIN_AGENT = 'codex'
        Get-BeyinBaglamIpucu -Paths (Yeni-P) -TranscriptPath (Yeni-Tr 185000) -SessionId 'codex' -Pencere 200000 | Should Match 'beyin\.cmd aktar'
    }
    It '%75 alti sessiz; %75-90 kararlari kaydet; %90+ beyin aktar' {
        $p = Yeni-P
        Get-BeyinBaglamIpucu -Paths $p -TranscriptPath (Yeni-Tr 100000) -SessionId 'a' -Pencere 200000 | Should Be ''
        Get-BeyinBaglamIpucu -Paths $p -TranscriptPath (Yeni-Tr 155000) -SessionId 'b' -Pencere 200000 | Should Match 'kararlari kaydet'
        Get-BeyinBaglamIpucu -Paths $p -TranscriptPath (Yeni-Tr 185000) -SessionId 'c' -Pencere 200000 | Should Match 'beyin aktar'
    }
    It 'ayni seviye bir kez; seviye yukselince yeniden; Node ile ayni .ctx isaret dosyasi' {
        $p = Yeni-P
        (Get-BeyinBaglamIpucu -Paths $p -TranscriptPath (Yeni-Tr 155000) -SessionId 's' -Pencere 200000) | Should Not Be ''
        (Get-BeyinBaglamIpucu -Paths $p -TranscriptPath (Yeni-Tr 155000) -SessionId 's' -Pencere 200000) | Should Be ''
        [IO.File]::ReadAllText((Join-Path $p.Sessions 's.ctx')) | Should Be '1|200000'
        (Get-BeyinBaglamIpucu -Paths $p -TranscriptPath (Yeni-Tr 185000) -SessionId 's' -Pencere 200000) | Should Match 'beyin aktar'
    }
    It 'yok/okunamayan transkript: bos ipucu' {
        $p = Yeni-P
        Get-BeyinBaglamIpucu -Paths $p -TranscriptPath 'Z:\yok\t.jsonl' -SessionId 'q' -Pencere 200000 | Should Be ''
        Get-BeyinBaglamIpucu -Paths $p -TranscriptPath '' -SessionId 'q' -Pencere 200000 | Should Be ''
    }
    It 'son 64 KB disindaki usage gorulmez (bilinmiyor -> bos)' {
        $f = Join-Path $TestDrive ('ctx-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.jsonl')
        $usage = '{"type":"assistant","message":{"usage":{"input_tokens":190000}}}'
        $dolgu = '{"type":"user","message":{"content":"' + ('x' * 2000) + '"}}'
        [IO.File]::WriteAllText($f, $usage + "`n" + ((1..100 | ForEach-Object { $dolgu }) -join "`n") + "`n", (New-Object Text.UTF8Encoding $false))
        Get-BeyinBaglamIpucu -Paths (Yeni-P) -TranscriptPath $f -SessionId 'z' -Pencere 200000 | Should Be ''
    }
    It 'prompt-counter.ps1 yedek yolda ipucunu cagirir' {
        [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'prompt-counter.ps1')) | Should Match 'Get-BeyinBaglamIpucu'
    }
}

Describe 'Get-BeyinBaglamIpucu: pencere kaynagi (Node ile ayni)' {
    BeforeEach { $script:bpEski = @($env:BEYIN_CONTEXT_PENCERE, $env:CLAUDE_CONFIG_DIR); $env:BEYIN_CONTEXT_PENCERE = ''; $env:CLAUDE_CONFIG_DIR = Join-Path $TestDrive ([guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Force -Path $env:CLAUDE_CONFIG_DIR | Out-Null }
    AfterEach { $env:BEYIN_CONTEXT_PENCERE = $script:bpEski[0]; $env:CLAUDE_CONFIG_DIR = $script:bpEski[1] }
    It 'Codex token_count satirindan girdi ve pencere okunur' {
        $f = Join-Path $TestDrive 'codex.jsonl'
        [IO.File]::WriteAllText($f, '{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":200000,"cached_input_tokens":199000},"model_context_window":258400}}}' + "`n")
        Get-BeyinBaglamIpucu -Paths (Yeni-P) -TranscriptPath $f -SessionId 'c' | Should Match '~%77'
    }
    It 'Claude autoCompactWindow ayari pencereyi belirler' {
        Get-BeyinBaglamIpucu -Paths (Yeni-P) -TranscriptPath (Yeni-Tr 160000) -SessionId 'a' | Should Match '~%80'
        [IO.File]::WriteAllText((Join-Path $env:CLAUDE_CONFIG_DIR 'settings.json'), '{ "autoCompactWindow": 400000 }')
        Get-BeyinBaglamIpucu -Paths (Yeni-P) -TranscriptPath (Yeni-Tr 160000) -SessionId 'a' | Should Be ''
    }
    It 'eski isaret 1M pencerede gercek uyariyi bastirmaz' {
        $p = Yeni-P
        Get-BeyinBaglamIpucu -Paths $p -TranscriptPath (Yeni-Tr 185000) -SessionId 'm' -Pencere 200000 | Should Match '~%9'
        Get-BeyinBaglamIpucu -Paths $p -TranscriptPath (Yeni-Tr 920000) -SessionId 'm' -Pencere 200000 | Should Match '~%92'
    }
}
