# bayat-bash.Tests.ps1 - B5: tool_result'i gelmemis bayat Bash/PowerShell cagrilari (doktor/bekci).
. (Join-Path $PSScriptRoot 'lib.ps1')
function Yaz-Transkript($Satirlar) {
    $f = Join-Path $env:TEMP ('bb-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.jsonl')
    [IO.File]::WriteAllText($f, (($Satirlar | % { $_ | ConvertTo-Json -Compress -Depth 8 }) -join "`n") + "`n")
    return $f
}
function Kullan($id, $ad, $ts) { @{ type = 'assistant'; timestamp = $ts; message = @{ role = 'assistant'; content = @(@{ type = 'tool_use'; id = $id; name = $ad; input = @{ command = 'x' } }) } } }
function Sonuc($id, $ts) { @{ type = 'user'; timestamp = $ts; message = @{ role = 'user'; content = @(@{ type = 'tool_result'; tool_use_id = $id; content = 'ok' }) } } }
$simdi = [datetime]::Parse('2026-12-15T12:00:00Z').ToUniversalTime()
Describe 'Get-BeyinBayatBashCagrilari (B5)' {
    It 'sonucu gelmemis eski Bash cagrisini bayat bulur; sonuclu ve yeni olani bulmaz' {
        $f = Yaz-Transkript @(
            (Kullan 't1' 'Bash' '2026-12-15T10:00:00Z'), (Sonuc 't1' '2026-12-15T10:00:05Z'),
            (Kullan 't2' 'Bash' '2026-12-15T10:30:00Z'),
            (Kullan 't3' 'PowerShell' '2026-12-15T11:58:00Z'),
            (Kullan 't4' 'Read' '2026-12-15T10:31:00Z'))
        $r = @((Get-BeyinBayatBashCagrilari -Yol $f -Simdi $simdi -EsikDk 10).Bayat)
        $r.Count | Should Be 1
        $r[0].Id | Should Be 't2'
        $r[0].DkOnce | Should Be 90
    }
    It 'transkript yok/okunamaz: Olculdu=false (olculemedi), "bayat yok" degil' {
        (Get-BeyinBayatBashCagrilari -Yol 'Z:\yok.jsonl' -Simdi $simdi).Olculdu | Should Be $false
    }
    It 'temiz transkript bos dizi doner (olculdu, bayat yok)' {
        $f = Yaz-Transkript @((Kullan 'a' 'Bash' '2026-12-15T10:00:00Z'), (Sonuc 'a' '2026-12-15T10:00:01Z'))
        $r = Get-BeyinBayatBashCagrilari -Yol $f -Simdi $simdi
        $r.Olculdu | Should Be $true
        @($r.Bayat).Count | Should Be 0
    }
}
