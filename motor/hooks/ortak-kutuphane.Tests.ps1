# Ortak kutuphane: yazanin bicimi ile okuyanin bicimi ayrismaz (inceleme 2026-12-26).
$here = $PSScriptRoot
$u = New-Object System.Text.UTF8Encoding($false)

Describe 'ortak kutuphane: yaz/oku turu' {
    . (Join-Path $here 'lib.ps1')
    $v = Join-Path $TestDrive 'kasa'; $p = Get-BeyinPaths -Vault $v
    foreach ($k in 'Memory', 'Daylogs', 'ScrState', 'Handoff', 'State') { New-Item -ItemType Directory -Force -Path $p[$k] | Out-Null }
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks') | Out-Null
    Copy-Item (Join-Path $here '*.json') (Join-Path $v 'motor\hooks')

    foreach ($ad in 'duz-proje', 'R&D', 'notlar+', 'web [v2]', "ali'nin app") {
        It "devir ve hedefli mesaj '$ad' projesine ulasir, baska projeye ulasmaz" {
            $d = Add-BeyinDevir -Paths $p -Ozet "**Devir:** $ad isi yarim; siradaki adim testleri kos." -Agent 'claude' -Proje $ad -SessionKey ('s' + [guid]::NewGuid().ToString('N').Substring(0, 8))
            $d.Ok | Should Be $true
            $m = Add-BeyinHandoff -Paths $p -Metin "soru $ad" -Kime 'claude' -Proje 'baska' -HedefProje $ad -Kind 'soru' -FromAgent 'codex'
            foreach ($id in $d.Id, $m.Id) {
                @(Get-BeyinHandoffAcik -Paths $p -Kime 'claude' -Proje $ad -KonumProje $ad -OturumKey 'z' -TtlGun 7 | Where-Object { $_.id -eq $id }).Count | Should Be 1
                @(Get-BeyinHandoffAcik -Paths $p -Kime 'claude' -Proje 'ilgisiz' -KonumProje 'ilgisiz' -OturumKey 'z' -TtlGun 7 | Where-Object { $_.id -eq $id }).Count | Should Be 0
            }
        }
    }
    It 'gunluk basligindaki proje adi aynen okunur, eski bicim bozulmaz' {
        $f = Join-Path $p.Daylogs '2026-12-20.md'
        $bas = '### Oturum 09:00 - web [v2] [claude/session-end]', '### Oturum 10:00 - panel (yeni) [codex/yetim]', '### Oturum 11:00 - eski (session-end)', '### Oturum 12:00 - alfa [claude]', '### Oturum 13:00 [codex/pre-compact]', '### Oturum 14:00'
        [IO.File]::WriteAllText($f, (($bas | ForEach-Object { "$_`n`nmetin`n" }) -join "`n"), $u)
        $b = @(Split-BeyinDaylogBlocks -Path $f)
        ($b | ForEach-Object { $_.Proje }) -join '|' | Should Be 'web [v2]|panel (yeni)|eski|alfa||'
        ($b | ForEach-Object { $_.Ajan }) -join '|' | Should Be 'claude|codex||claude|codex|'
    }
    It 'Codex exec icindeki web ve MCP cagrisi dusuk guven, yerel komut normal' {
        $f = Join-Path $TestDrive 'r.jsonl'
        $sablon = '{"type":"response_item","payload":{"type":"custom_tool_call","status":"completed","call_id":"c1","name":"exec","input":"GIRDI"}}'
        foreach ($x in @(@('const r = await tools.web__run({q:1});', 'dusuk'), @('await tools.mcp__sunucu__oku({})', 'dusuk'), @('await tools.exec_command({cmd:\"ls web mcp__\"})', 'normal'))) {
            [IO.File]::WriteAllText($f, $sablon.Replace('GIRDI', $x[0]) + "`n", $u)
            (Get-BeyinOturumGuveni -TranscriptPath $f).Guven | Should Be $x[1]
        }
    }
    It 'pano brifingi yazilamazsa sonraki kosu yeniden dener' {
        if (-not $p.Board) { throw 'pano yolu yok' }
        New-Item -ItemType Directory -Force -Path (Split-Path $p.Board) | Out-Null
        [IO.File]::WriteAllText($p.Board, '{"tasks":[{"id":"TASK-1","status":"blocked","title":"deneme","updatedAt":"2026-12-26T10:00:00Z","history":[],"reports":[],"handoffs":[],"evidence":[]}]}', $u)
        $damga = Join-Path $p.ScrState 'pano-brifing-son.dat'
        function Add-BeyinHandoff { @{ Ok = $false; Id = ''; Kod = 'YAZILAMADI'; Hata = 'kilit' } }
        $null = Sync-BeyinPanoBrifing -Paths $p -Tetik 'test'
        Test-Path -LiteralPath $damga | Should Be $false
        . (Join-Path $here 'lib.ps1')
        (Sync-BeyinPanoBrifing -Paths $p -Tetik 'test').Yeni | Should Be 1
        Test-Path -LiteralPath $damga | Should Be $true
    }
    It 'tavanda harf ortasindan kesilen UTF-8 kaynak bozulmaz, gercek ANSI yine taninir' {
        $eski = $script:BeyinKaynakBaytTavan; $script:BeyinKaynakBaytTavan = 1000
        try {
            $f = Join-Path $TestDrive 'k.md'; [IO.File]::WriteAllText($f, 'a' + ([string][char]0x15F) * 900, $u)
            $r = ConvertFrom-BeyinKaynak -Path $f
            $r.Kodlama | Should Be 'utf-8'
            [int]$r.Text.Trim()[1] | Should Be 0x15F
            [IO.File]::WriteAllBytes($f, [Text.Encoding]::GetEncoding(1254).GetBytes(('a' + [char]0x15F + ' ') * 50))
            (ConvertFrom-BeyinKaynak -Path $f).Kodlama | Should Match '1254'
        } finally { $script:BeyinKaynakBaytTavan = $eski }
    }
    It 'ondalik virgullu RAM esigi ayni okunur' {
        $eski = $env:BEYIN_KAPASITE_MIN_RAM_GB
        try { foreach ($x in '3,5', '3.5') { $env:BEYIN_KAPASITE_MIN_RAM_GB = $x; (Get-BeyinKapasiteOneri -CommitYuzde 40 -BosRamGB 20).Onerilen | Should Not Be 0 } } finally { $env:BEYIN_KAPASITE_MIN_RAM_GB = $eski }
    }
}
