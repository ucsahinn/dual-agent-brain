# aktarim-1107.Tests.ps1 - 1.10.7: TTL, teslim isareti geri alma, PS istem yolu genel sayi makbuzu
# ve maske dususunde isaret iadesi. Pester 3.x:
#   powershell -NoProfile -Command "Import-Module Pester -MaximumVersion 3.99; Invoke-Pester -Script 'motor/hooks/aktarim-1107.Tests.ps1'"
$here = $PSScriptRoot
. (Join-Path $here 'lib.ps1')

function New-AkVault([switch]$DesenYok) {
    $v = Join-Path $env:TEMP ('beyin-ak7-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts\.state\handoff'), (Join-Path $v '80-memory') | Out-Null
    foreach ($f in 'lib.ps1', 'lib-hizli.ps1', 'prompt-counter.ps1') { Copy-Item (Join-Path $here $f) (Join-Path $v "motor\hooks\$f") }
    if (-not $DesenYok) { Copy-Item (Join-Path $here 'gizli-desenler.json') (Join-Path $v 'motor\hooks\gizli-desenler.json') }
    Set-Content -Path (Join-Path $v '.beyin-version') -Value '1.10.7'
    return $v
}
function Add-AkKayit($Vault, $Id, $Soru, $Proje = '', $Ts = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ'), $Tur = 'soru') {
    $k = @{ v = 2; id = $Id; ts = $Ts; from = @{ agent = 'codex'; project = 'x' }; to = 'claude'; toProject = $Proje; kind = $Tur; question = $Soru; status = 'acik' }
    [IO.File]::WriteAllText((Join-Path $Vault "motor\scripts\.state\handoff\$Id.json"), ($k | ConvertTo-Json -Compress -Depth 4))
}
function Invoke-AkPrompt($Vault, $Oturum, $Cwd) {
    $in = Join-Path $env:TEMP ('ak7-' + [guid]::NewGuid().ToString('N') + '.json')
    [IO.File]::WriteAllText($in, (@{ session_id = $Oturum; cwd = $Cwd; prompt = 'kisa' } | ConvertTo-Json -Compress), (New-Object Text.UTF8Encoding $false))
    $eski = $env:BEYIN_AGENT; $env:BEYIN_AGENT = 'claude'
    try { return [string](cmd /c "powershell -NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Vault 'motor\hooks\prompt-counter.ps1')`" < `"$in`"") }
    finally { $env:BEYIN_AGENT = $eski; Remove-Item -LiteralPath $in -Force -ErrorAction SilentlyContinue }
}

Describe 'aktarim 1.10.7 yardimcilari' {
    It 'Test-BeyinHandoffBayat: 7 gun (devir 3), okunamayan ts bayat sayilir (F7 fail-closed)' {
        $simdi = [datetime]::UtcNow
        Test-BeyinHandoffBayat -Kayit ([pscustomobject]@{ kind = 'soru'; ts = $simdi.AddDays(-8).ToString('o') }) -TtlGun 7 | Should Be $true
        Test-BeyinHandoffBayat -Kayit ([pscustomobject]@{ kind = 'soru'; ts = $simdi.AddDays(-6).ToString('o') }) -TtlGun 7 | Should Be $false
        Test-BeyinHandoffBayat -Kayit ([pscustomobject]@{ kind = 'devir'; ts = $simdi.AddDays(-4).ToString('o') }) -TtlGun 7 | Should Be $true
        Test-BeyinHandoffBayat -Kayit ([pscustomobject]@{ kind = 'soru'; ts = 'bozuk' }) -TtlGun 7 | Should Be $true
    }
    It 'Request/Undo-BeyinTeslimHakki: geri alinan isaret yeniden alinabilir' {
        $v = New-AkVault
        try {
            $kp = Get-BeyinPaths -Vault $v
            Request-BeyinTeslimHakki -Paths $kp -SessionKey 'ak7' -Id '20991231T000001-a1a1' | Should Be $true
            Request-BeyinTeslimHakki -Paths $kp -SessionKey 'ak7' -Id '20991231T000001-a1a1' | Should Be $false
            Undo-BeyinTeslimHakki -Paths $kp -SessionKey 'ak7' -Id @('20991231T000001-a1a1')
            Request-BeyinTeslimHakki -Paths $kp -SessionKey 'ak7' -Id '20991231T000001-a1a1' | Should Be $true
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'Test-BeyinInVault ayirici-guvenli: vault-yedek vault sayilmaz' {
        $v = New-AkVault
        $y = $v + '-yedek'
        New-Item -ItemType Directory -Force -Path $y | Out-Null
        try {
            Test-BeyinInVault -Vault $v -Cwd (Join-Path $v 'motor') | Should Be $true
            Test-BeyinInVault -Vault $v -Cwd $y | Should Be $false
        } finally { Remove-Item -LiteralPath $v, $y -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'oturum durumu kanonik proje alanini korur (Set/Get gidis-donus)' {
        $v = New-AkVault
        try {
            $kp = Get-BeyinPaths -Vault $v
            $st = Get-BeyinSessionState -Paths $kp -SessionId 'ak7-proje'
            $st.proje = 'KanonikAd'
            Set-BeyinSessionState -Paths $kp -State $st
            (Get-BeyinSessionState -Paths $kp -SessionId 'ak7-proje').proje | Should Be 'KanonikAd'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'PS istem yolu 1.10.7' {
    It 'vault disinda genel aktarim tek satir sayi + SAYI makbuzu; hedefli tam metin; bayat gelmez' {
        $v = New-AkVault
        try {
            Add-AkKayit $v '20991231T000011-b1b1' 'GENEL-METIN'
            Add-AkKayit $v '20991231T000012-b2b2' 'HEDEFLI-METIN' 'codex-chef'
            Add-AkKayit $v '20991231T000013-b3b3' 'BAYAT-METIN' 'codex-chef' ([datetime]::UtcNow.AddDays(-9).ToString('yyyy-MM-ddTHH:mm:ss.fffZ'))
            $o = Invoke-AkPrompt $v 'ak7-ps' 'D:\proje\codex-chef'
            $o | Should Match 'genel \| yeni 1 hedefsiz'
            $o | Should Not Match 'GENEL-METIN'
            $o | Should Match 'HEDEFLI-METIN'
            $o | Should Not Match 'BAYAT-METIN'
            $mk = Get-ChildItem -LiteralPath (Join-Path $v 'motor\scripts\.state\makbuz') -Filter '*.jsonl' | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }
            ($mk -join "`n") | Should Match '"outcome":"SAYI"'
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'maske dusurdugunde (desen dosyasi yok) teslim isareti geri birakilir' {
        $v = New-AkVault -DesenYok
        try {
            Add-AkKayit $v '20991231T000021-c1c1' 'MASKE-METIN' 'codex-chef'
            $o = Invoke-AkPrompt $v 'ak7-rb' 'D:\proje\codex-chef'
            $o | Should Not Match 'MASKE-METIN'
            (Test-Path (Join-Path $v 'motor\scripts\.state\handoff-teslim\ak7-rb\20991231T000021-c1c1')) | Should Be $false
            $kp = Get-BeyinPaths -Vault $v
            @((Get-BeyinSessionState -Paths $kp -SessionId 'ak7-rb').seenHandoff) -contains '20991231T000021-c1c1' | Should Be $false
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'devir ve kendi mesaji' {
    It 'devir genel aktarim sayilmaz' {
        Test-BeyinHandoffGenel -Kayit ([pscustomobject]@{ kind = 'devir'; toProject = '' }) | Should Be $false
        Test-BeyinHandoffGenel -Kayit ([pscustomobject]@{ kind = 'soru'; toProject = '' }) | Should Be $true
        $yn = [pscustomobject]@{ kind = 'yanit'; toProject = ''; replySession = 's1' }
        Test-BeyinHandoffGenel -Kayit $yn -OturumKey 's1' | Should Be $false
        Test-BeyinHandoffGenel -Kayit $yn -OturumKey 's2' | Should Be $true
    }
    It 'oturumun kendi yazdigi mesaj kendisine donmez; liste hepsini gosterir' {
        $v = New-AkVault
        try {
            $kp = Get-BeyinPaths -Vault $v
            $k = Add-BeyinHandoff -Paths $kp -Metin 'kendi mesajim' -Kime 'claude' -Proje 'x' -FromAgent 'claude' -FromSession 'ben' -GorunumYok
            $k.Ok | Should Be $true
            @(Get-BeyinHandoffAcik -Paths $kp -Kime 'claude' -OturumKey 'ben').Count | Should Be 0
            @(Get-BeyinHandoffAcik -Paths $kp -Kime 'claude' -OturumKey 'baska').Count | Should Be 1
            @(Get-BeyinHandoffAcik -Paths $kp -Kime 'claude').Count | Should Be 1
        } finally { Remove-Item -LiteralPath $v -Recurse -Force -ErrorAction SilentlyContinue }
    }
    It 'buyuk noktali I terimi bozmaz' {
        $a = @(Get-BeyinKelimeler ([string][char]0x130 + 'ndeksleme hatasi')) -join ','
        $a | Should Be (@(Get-BeyinKelimeler 'indeksleme hatasi') -join ',')
    }
}

Describe 'baglanti dizesi maskesi' {
    foreach ($kul in '', 'kullanici') {
        It "parola maskelenir (kullanici adi: '$kul')" {
            $gizli = 'Zx9Kq7' + 'Wv3Tn5Rb8'
            $r = [string](Protect-BeyinSecrets -Text ("redis://${kul}:" + $gizli + '@sunucu.ornek.com:6379/0')).Text
            $r | Should Not Match $gizli
            $r | Should Match 'sunucu\.ornek\.com'
        }
    }
}
