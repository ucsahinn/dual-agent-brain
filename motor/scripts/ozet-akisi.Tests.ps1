$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Describe 'Ozet ve derleme cikis kodlari (yerel model taklidi)' {
    $vault = Join-Path $TestDrive 'fixture'
    $hooks = Join-Path $vault 'motor\hooks'
    $logs = Join-Path $vault '85-daylogs'
    New-Item -ItemType Directory -Force -Path $hooks,$logs | Out-Null
    foreach ($file in 'lib-hizli.ps1','gizli-desenler.json') {
        Copy-Item (Join-Path $here "..\hooks\$file") $hooks -ErrorAction Stop
    }
    $lib = [IO.File]::ReadAllText((Join-Path $here '..\hooks\lib.ps1'))
    $lib = $lib.Replace('function Invoke-BeyinModel {','function UnusedModel {')
    # Kuyruk pencere sinirlarini TestDrive icinde kucult.
    $lib = $lib.Replace('$script:BeyinMaxTranscriptMB = 100','$script:BeyinMaxTranscriptMB = 0')
    $lib = $lib.Replace('$MaxBytes = 8388608','$MaxBytes = 8192').Replace('$MaxSkipBytes = 67108864','$MaxSkipBytes = 16384')
    $lib += @'
function Test-BeyinDevirsizKonum { return $false }
function Add-BeyinDevir {
    param($Paths,$Ozet,$Agent,$Proje,$SessionKey)
    Set-Content (Join-Path $Paths.ScrState "devir-$SessionKey") '1'
    return @{Ok=$false}
}

function Invoke-BeyinModel {
    param($Prompt,$Paths,$Model,$TimeoutSeconds,[switch]$OlcJson)
    if ($Model -eq 'sonnet' -and (Test-Path (Join-Path $Paths.ScrState 'sonnet-ok'))) {
        return @{Ok=$true; Backend='fixture'; Out='**Ne konusuldu:** Son deneme ozeti kurtardi. ' * 8}
    }
    if ($Model -eq 'haiku' -or (Test-Path (Join-Path $Paths.ScrState 'invalid'))) {
        if (Test-Path (Join-Path $Paths.ScrState 'empty')) {
            return @{Ok=$true; Backend='fixture'; Out='FLUSH_BOS'}
        }
        if (Test-Path (Join-Path $Paths.ScrState 'invalid')) { return @{Ok=$true; Backend='fixture'; Out='FLUSH_OK'} }
        $mode = Join-Path $Paths.ScrState 'timeout'
        if (Test-Path $mode) {
            return @{Ok=$false; Backend='fixture'; Reason='zaman-asimi 240sn'; ExitCode=-2; Err=''; Out=''; PartialChars=[int](Get-Content $mode)}
        }
        return @{Ok=$true; Backend='fixture'; Out='**Ne konusuldu:** Ozet yazma zinciri denetlendi. ' * 8}
    }
    if (Test-Path (Join-Path $Paths.ScrState 'exception')) { throw 'fixture' }
    return @{Ok=$false; Backend='fixture'; Reason='zaman-asimi 420sn'; ExitCode=-2; Err=''; Out=''}
}
'@
    [IO.File]::WriteAllText((Join-Path $hooks 'lib.ps1'),$lib,(New-Object Text.UTF8Encoding($true)))
    $compile = Join-Path $here 'compile.ps1'
    It 'kuyruk kaydi her baslatmada alinsa bile uc hatadan sonra durur' {
        $state = Join-Path $vault 'motor\scripts\.state'
        $tr = Join-Path $vault 'retry.jsonl'
        New-Item -ItemType Directory -Path $state -Force | Out-Null
        1..10 | ForEach-Object {
            $role = if ($_ % 2) {'user'} else {'assistant'}
            @{type=$role;message=@{role=$role;content=("Retry fixture step $_. " * 12)}} | ConvertTo-Json -Compress
        } | Set-Content $tr -Encoding UTF8
        foreach ($n in 1..3) {
            Set-Content (Join-Path $state 'timeout') ([int]($n -eq 2) * 4500)
            $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude
            "$out" | Should Match 'FLUSH_HATA_zaman-asimi'
            $queue = @(Get-ChildItem (Join-Path $state 'queue') -Filter '*.json')
            if ($n -lt 3) {
                $queue.Count | Should Be 1
                Move-Item -LiteralPath $queue[0].FullName -Destination (Join-Path $TestDrive "dequeued-$n.json")
            } else { $queue.Count | Should Be 0 }
        }
        (Get-Content (Join-Path $state 'budget-*.txt')) | Should Be 1
        $mark = Get-Content (Join-Path $state 'watermarks\*.json') -Raw | ConvertFrom-Json
        $mark.skips | Should Be 3
        $mark.lines | Should Be 0
        $mark.reason | Should Be 'model-hatasi'
        Get-Content $tr -First 1 | ForEach-Object { $line = $_ }
        Add-Content $tr $line -Encoding UTF8
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude
        "$out" | Should Match 'FLUSH_HATA_zaman-asimi'
        (Get-Content (Join-Path $state 'watermarks\*.json') -Raw | ConvertFrom-Json).skips | Should Be 1
    }
    It 'model bos dediginde bitmis isi kuyrukta birakmaz' {
        $state = Join-Path $vault 'motor\scripts\.state'
        $tr = Join-Path $vault 'empty.jsonl'
        1..10 | ForEach-Object {
            $role = if ($_ % 2) {'user'} else {'assistant'}
            @{type=$role;message=@{role=$role;content=("Empty fixture step $_. " * 12)}} | ConvertTo-Json -Compress
        } | Set-Content $tr -Encoding UTF8
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $null = Add-BeyinQueue -Paths $paths -TranscriptPath $tr -Cwd $vault -Reason 'fixture' -Agent claude
        $job = Join-Path $paths.Queue ((Get-BeyinKey -Text $tr) + '.json')
        (Test-Path $job) | Should Be $true
        $empty = Join-Path $state 'empty'
        try {
            Set-Content $empty '1'
            $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude -FromQueue
            "$out" | Should Match 'FLUSH_BOS'
            (Get-BeyinMark -Paths $paths -TranscriptPath $tr).LastSize | Should Be (Get-Item $tr).Length
            (Test-Path $job) | Should Be $false
        } finally { if (Test-Path $empty) { Move-Item $empty (Join-Path $TestDrive 'empty-ended') } }
    }
    It 'acik kuyruk toparlamasi buyuk birikimde son pencereye atlamaz' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $tr = Join-Path $vault 'window.jsonl'
        $line = @{type='user';message=@{role='user';content=('Window fixture. ' * 20)}} | ConvertTo-Json -Compress
        [IO.File]::WriteAllText($tr, (($line + [Environment]::NewLine) * 3000), [Text.Encoding]::ASCII)
        $start = $line.Length + [Environment]::NewLine.Length
        Set-BeyinByteMark -Paths $paths -TranscriptPath $tr -Offset $start -Size $start
        $empty = Join-Path $paths.ScrState 'empty'
        try {
            Set-Content $empty '1'
            $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude -FromQueue
            "$out" | Should Match 'FLUSH_BOS'
            $pos = (Get-BeyinMark -Paths $paths -TranscriptPath $tr).ByteOffset
            $pos | Should BeGreaterThan $start
            $pos | Should BeLessThan ($start + 8193)
            # SessionStart yalniz Reason gonderir, FromQueue anahtarini gondermez.
            $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude -Reason kuyruk-pre-compact
            "$out" | Should Match 'FLUSH_BOS'
            $next = (Get-BeyinMark -Paths $paths -TranscriptPath $tr).ByteOffset
            $next | Should BeGreaterThan $pos
            $next | Should BeLessThan ($pos + 8193)
            (Test-Path (Join-Path $paths.Queue ((Get-BeyinKey -Text $tr) + '.json'))) | Should Be $true
        } finally { if (Test-Path $empty) { Move-Item $empty (Join-Path $TestDrive 'window-ended') } }
    }
    It 'bayt yolunda son yarim satiri islenmis saymaz ve kuyrugu tutar' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $tr = Join-Path $vault 'incomplete.jsonl'
        $line = (@{type='user';message=@{role='user';content=('Final fixture. ' * 20)}} | ConvertTo-Json -Compress) + [Environment]::NewLine
        [IO.File]::WriteAllText($tr, (($line * 3000) + '{"type":'), [Text.Encoding]::ASCII)
        $start = $line.Length * 2990
        Set-BeyinByteMark -Paths $paths -TranscriptPath $tr -Offset $start -Size $start
        $null = Add-BeyinQueue -Paths $paths -TranscriptPath $tr -Cwd $vault -Reason 'fixture' -Agent claude
        $empty = Join-Path $paths.ScrState 'empty'
        try {
            Set-Content $empty '1'
            $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude -FromQueue
            "$out" | Should Match 'FLUSH_BOS'
            $m = Get-BeyinMark -Paths $paths -TranscriptPath $tr
            $m.ByteOffset | Should Be ($line.Length * 3000)
            $m.LastSize | Should Be $m.ByteOffset
            (Test-Path (Join-Path $paths.Queue ((Get-BeyinKey -Text $tr) + '.json'))) | Should Be $true
        } finally { if (Test-Path $empty) { Move-Item $empty (Join-Path $TestDrive 'incomplete-ended') } }
    }
    It 'kisa kuyruk isini buyuyene kadar bekletir ve isareti ilerletmez' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $tr = Join-Path $vault 'short.jsonl'
        $line = @{type='user';message=@{role='user';content=('Short fixture. ' * 10)}} | ConvertTo-Json -Compress
        $line | Set-Content $tr -Encoding UTF8
        $null = Add-BeyinQueue -Paths $paths -TranscriptPath $tr -Cwd $vault -Reason 'fixture' -Agent claude
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude -FromQueue
        "$out" | Should Match 'FLUSH_BOS'
        (Get-BeyinMark -Paths $paths -TranscriptPath $tr).Lines | Should Be 0
        (Test-BeyinShouldRetry -Paths $paths -TranscriptPath $tr -CurrentSize (Get-Item $tr).Length).Retry | Should Be $false
        $line | Add-Content $tr -Encoding UTF8
        (Test-BeyinShouldRetry -Paths $paths -TranscriptPath $tr -CurrentSize (Get-Item $tr).Length).Retry | Should Be $true
        (Test-Path (Join-Path $paths.Queue ((Get-BeyinKey -Text $tr) + '.json'))) | Should Be $false
    }
    It 'bos derlemede basarili cikar' {
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $compile -Vault $vault
        $LASTEXITCODE | Should Be 0
        "$out" | Should Match 'COMPILE_BOS'
    }
    It 'zaman asimini zamanlayiciya hata olarak dondurur' {
        Set-Content (Join-Path $logs '2020-01-02.md') ('Synthetic test data for compile. ' * 25)
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $compile -Vault $vault
        "$out" | Should Match 'COMPILE_HATA_zaman-asimi'
        $LASTEXITCODE | Should Be 1
    }
    It 'istisnayi zamanlayiciya hata olarak dondurur' {
        Set-Content (Join-Path $logs '2020-01-03.md') ('Synthetic test data for compile. ' * 25)
        Set-Content (Join-Path $vault 'motor\scripts\.state\exception') 'fixture'
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $compile -Vault $vault
        "$out" | Should Match 'COMPILE_HATA_ISTISNA'
        $LASTEXITCODE | Should Be 1
    }
    It 'ozeti gunluge yazar ve FLUSH_OK makbuzu olusturur' {
        $tr = Join-Path $vault 'fixture.jsonl'
        $flag = Join-Path $vault 'motor\scripts\.state\timeout'
        if (Test-Path $flag) { Move-Item -LiteralPath $flag -Destination (Join-Path $TestDrive 'timeout-ended') }
        1..10 | ForEach-Object {
            $role = if ($_ % 2) {'user'} else {'assistant'}
            @{type=$role;message=@{role=$role;content=("Synthetic test conversation step $_. " * 8)}} | ConvertTo-Json -Compress
        } | Set-Content $tr -Encoding UTF8
        $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude
        "$out" | Should Match 'FLUSH_OK'
        (Get-Content (Join-Path $logs ((Get-Date -Format yyyy-MM-dd) + '.md')) -Raw) | Should Match 'Ozet yazma zinciri'
        (Get-Content (Join-Path $vault 'motor\scripts\.state\makbuz\*.jsonl') | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object outcome -eq FLUSH_OK | Measure-Object).Count | Should Be 1
    }
    It 'kucuk model iki kez reddederse son denemeyi guclu model yapar' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $tr = Join-Path $vault 'son-deneme.jsonl'
        New-Item -ItemType Directory -Path $paths.ScrState -Force | Out-Null
        $flags = 'invalid','sonnet-ok' | ForEach-Object { Join-Path $paths.ScrState $_ }
        1..10 | ForEach-Object {
            $role = if ($_ % 2) {'user'} else {'assistant'}
            @{type=$role;message=@{role=$role;content=("Son deneme fixture adim $_. " * 10)}} | ConvertTo-Json -Compress
        } | Set-Content $tr -Encoding UTF8
        try {
            foreach ($f in $flags) { Set-Content $f '1' }
            foreach ($n in 1..3) {
                $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude
                "$out" | Should Match $(if ($n -lt 3) { 'FLUSH_RET' } else { 'FLUSH_OK' })
            }
            @(Get-BeyinVazgecilen -Paths $paths | Where-Object { $_.Yol -eq $tr }).Count | Should Be 0
        } finally { Remove-Item -LiteralPath $flags -Force -ErrorAction SilentlyContinue }
    }
    It 'bicim reddi ucuncu denemede durur ve yeni veriyle sifirlanir' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $tr = Join-Path $vault 'invalid.jsonl'
        $flag = Join-Path $paths.ScrState 'invalid'
        New-Item -ItemType Directory -Force -Path $paths.ScrState | Out-Null
        Set-Content $flag 1
        $job = Join-Path $paths.Queue ((Get-BeyinKey -Text $tr) + '.json')
        try {
            1..10 | ForEach-Object {
                $role = if ($_ % 2) {'user'} else {'assistant'}
                @{type=$role;message=@{role=$role;content=("Retry fixture step $_. " * 12)}} | ConvertTo-Json -Compress
            } | Set-Content $tr -Encoding UTF8
            foreach ($n in 1..4) {
                if ($n -eq 4) { Add-Content $tr (Get-Content $tr -Tail 1) -Encoding UTF8 }
                $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude -Reason kuyruk-pre-compact
                "$out" | Should Match 'FLUSH_RET'
                $m = Get-BeyinMark -Paths $paths -TranscriptPath $tr
                $m.Lines | Should Be 0
                $m.Skips | Should Be (((($n - 1) % 3) + 1))
                (Test-Path $job) | Should Be ($n -ne 3)
            }
        } finally { Move-Item $flag (Join-Path $TestDrive 'invalid-ended') }
    }
    It 'ayni veri icin degisen hata turleri tek sayaci paylasir' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $tr = Join-Path $vault 'mixed.jsonl'
        Set-Content $tr 'fixture'
        $job = Join-Path $paths.Queue ((Get-BeyinKey -Text $tr) + '.json')
        foreach ($failure in 'ozet-bicimi','model-hatasi','istisna') {
            $queued = Add-BeyinQueue -Paths $paths -TranscriptPath $tr -Cwd $vault -Reason 'session-end' -MaxDeneme 3 -HataNedeni $failure
            $queued | Should Be ($failure -ne 'istisna')
        }
        (Test-Path $job) | Should Be $false
        (Get-BeyinMark -Paths $paths -TranscriptPath $tr).Skips | Should Be 3
    }
    It 'deneme kaydi yazilamazsa eski sayacla yeniden kuyruga almaz' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $tr = Join-Path $vault 'unwritable.jsonl'
        Set-Content $tr 'fixture'
        $name = (Get-BeyinKey -Text $tr) + '.json'
        New-Item -ItemType Directory -Force -Path (Join-Path $paths.Marks $name) | Out-Null
        (Add-BeyinQueue -Paths $paths -TranscriptPath $tr -Cwd $vault -Reason 'session-end' -MaxDeneme 3) | Should Be $false
        (Test-Path (Join-Path $paths.Queue $name)) | Should Be $false
    }
    It 'kuyruk hedefi dizinse basari bildirmez, hata makbuzu birakir' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        $tr = Join-Path $vault 'queue-error.jsonl'
        Set-Content $tr 'fixture'
        $key = Get-BeyinKey -Text $tr
        $job = Join-Path $paths.Queue ($key + '.json')
        New-Item -ItemType Directory -Path $job -Force | Out-Null
        (Add-BeyinQueue -Paths $paths -TranscriptPath $tr -Cwd $vault -Reason 'session-end' -Agent codex) | Should Be $false
        @(Get-ChildItem $job).Count | Should Be 0
        $events = Get-Content (Join-Path $paths.ScrState 'makbuz\*.jsonl') | ForEach-Object { $_ | ConvertFrom-Json }
        @($events | Where-Object { $_.outcome -eq 'KUYRUK_HATA' -and $_.key -eq $key }).Count | Should Be 1
    }
    It 'canli oturum devir uretir, otomatik kuyruk bayat devir uretmez' {
        . (Join-Path $hooks 'lib.ps1')
        $paths = Get-BeyinPaths -Vault $vault
        foreach ($reason in 'session-end','kuyruk-session-end','kuyruk-pre-compact') {
            $tr = Join-Path $vault "$reason.jsonl"
            1..8 | ForEach-Object {
                $role = if ($_ % 2) {'user'} else {'assistant'}
                @{type=$role;message=@{role=$role;content=("Handoff fixture step $_. " * 10)}} | ConvertTo-Json -Compress
            } | Set-Content $tr -Encoding UTF8
            $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'flush.ps1') -Vault $vault -TranscriptPath $tr -ProjectPath $vault -Agent claude -Reason $reason
            "$out" | Should Match 'FLUSH_OK'
            (Test-Path (Join-Path $paths.ScrState ('devir-' + (Get-BeyinKey -Text $tr)))) | Should Be ($reason -eq 'session-end')
        }
    }
}
