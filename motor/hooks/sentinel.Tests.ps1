# sentinel.Tests.ps1 - R24 (Beyin): sahte bir sir verilir; hicbir log/cikti/durum dosyasinda gorunmemeli (yalniz parmak izi/maske).
$here = $PSScriptRoot
$kok = Split-Path (Split-Path $here -Parent) -Parent
. (Join-Path $here 'lib.ps1')
$ps = Join-Path $PSHOME 'powershell.exe'
$sentinelGh = 'ghp_' + ('Z9y8X7w6V5' * 4).Substring(0, 36)
$sentinelAws = 'AKIA' + 'QWERTYUIOPASDFGH'
$sentinelVar = 'BEYIN_SENTINEL_PAROLA_12345xyz'

function Yeni-SVault {
    $v = Join-Path $env:TEMP ('sn-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts\.state\sessions'), (Join-Path $v '10-command-center') | Out-Null
    foreach ($f in 'lib.ps1', 'lib-hizli.ps1', 'gizli-desenler.json', 'pre-tool-use.ps1', 'tehlike-siniflandirici.ps1', 'zincir-gunluk.ps1', 'hafiza-karantina.ps1', 'dis-yazma.ps1', 'guvenli-calistir.ps1') { if (Test-Path (Join-Path $here $f)) { Copy-Item (Join-Path $here $f) (Join-Path $v "motor\hooks\$f") } }
    Copy-Item (Join-Path $kok 'motor\scripts\aktar.ps1') (Join-Path $v 'motor\scripts\aktar.ps1')
    Set-Content (Join-Path $v '.beyin-version') '1.0.0'
    return $v
}
function Tum-Metin([string]$Dizin) {
    $s = New-Object Text.StringBuilder
    foreach ($f in Get-ChildItem -LiteralPath $Dizin -Recurse -File -ErrorAction SilentlyContinue) { try { [void]$s.AppendLine([IO.File]::ReadAllText($f.FullName)) } catch { } }
    return $s.ToString()
}
function Hic-Yok([string]$Metin) { return (-not $Metin.Contains($sentinelGh)) -and (-not $Metin.Contains($sentinelAws)) -and (-not $Metin.Contains($sentinelVar)) }

Describe 'sentinel: aktar (R24)' {
    It 'sahte sirlar handoff/gorunum/makbuz/log/stdout icinde gorunmez' {
        $v = Yeni-SVault
        $env:BEYIN_AGENT = 'codex'; $env:BEYIN_VAULT = $v
        try {
            $metin = "devir: token $sentinelGh ve anahtar $sentinelAws ve PASSWORD=$sentinelVar bitti"
            $out = & $ps -NoProfile -ExecutionPolicy Bypass -File (Join-Path $v 'motor\scripts\aktar.ps1') -Vault $v -Kime claude -Kanit "kanit $sentinelGh" $metin 2>&1 | Out-String
        } finally { Remove-Item Env:BEYIN_AGENT, Env:BEYIN_VAULT -ErrorAction SilentlyContinue }
        $out | Should Match 'Aktarim kaydedildi'
        Hic-Yok $out | Should Be $true
        Hic-Yok (Tum-Metin $v) | Should Be $true
    }
}
Describe 'sentinel: kill guard (R24)' {
    It 'engellenen komuttaki sahte sir makbuza/stderr e dusmez' {
        $v = Yeni-SVault
        $in = Join-Path $env:TEMP ('sn-in-' + [guid]::NewGuid().ToString('N') + '.json')
        $err = Join-Path $env:TEMP ('sn-err-' + [guid]::NewGuid().ToString('N') + '.txt')
        $yuk = @{ session_id = 'sn'; hook_event_name = 'PreToolUse'; tool_name = 'Bash'; tool_input = @{ command = "taskkill /IM node.exe /F # $sentinelGh $sentinelAws PASSWORD=$sentinelVar" }; cwd = $v } | ConvertTo-Json -Compress -Depth 4
        [IO.File]::WriteAllText($in, $yuk, (New-Object Text.UTF8Encoding $false))
        $eski = $env:BEYIN_VAULT; $env:BEYIN_VAULT = $v
        try { cmd /c "`"$ps`" -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $v 'motor\hooks\pre-tool-use.ps1')`" < `"$in`" 2> `"$err`"" | Out-Null; $kod = $LASTEXITCODE } finally { $env:BEYIN_VAULT = $eski }
        $kod | Should Be 2
        $e = [IO.File]::ReadAllText($err)
        Hic-Yok $e | Should Be $true
        Hic-Yok (Tum-Metin $v) | Should Be $true
        Remove-Item $in, $err -Force -ErrorAction SilentlyContinue
    }
}
Describe 'sentinel: zincir, karantina, dis yazma, CLI (R24)' {
    It 'zincir ve karantina sahte sirri yazmaz; dis yazma hata metnini maskeler; CLI ciktisi maskelenir' {
        $v = Yeni-SVault
        . (Join-Path $here 'zincir-gunluk.ps1'); . (Join-Path $here 'hafiza-karantina.ps1'); . (Join-Path $here 'dis-yazma.ps1'); . (Join-Path $here 'guvenli-calistir.ps1')
        $null = Add-BeyinZincirKaydi -Vault $v -Tur 'aktar' -Olay 'x' -Se 'SE0' -Veri @{ a = $sentinelGh; b = "PASSWORD=$sentinelVar"; c = $sentinelAws }
        $kr = Add-BeyinKarantinaKaydi -Vault $v -Metin "x $sentinelGh" -Kaynak 'web' -Oturum 's'
        $kr.Yazildi | Should Be $false
        $null = Invoke-BeyinDisYazma -Vault $v -Ad 'x' -Anahtar 'sn-0001' -Isle { throw "401 $using:sentinelGh" }
        $cli = Invoke-BeyinCli -Ad 'node' -Arguments @('-e', "console.log('$sentinelGh $sentinelAws')") -Vault $v
        Hic-Yok ($cli.Out + $cli.Err) | Should Be $true
        Hic-Yok (Tum-Metin $v) | Should Be $true
    }
}
