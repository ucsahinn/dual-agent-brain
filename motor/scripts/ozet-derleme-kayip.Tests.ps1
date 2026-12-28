# Ozetleme ve derleme uctan uca (sentetik kasa, model yerine sabit yanit). Inceleme 2026-12-27.
$here = $PSScriptRoot
$u = New-Object System.Text.UTF8Encoding($false)
# Sahte ev yollari parcalardan kurulur: yayin taramasi bu dosyayi sizinti sanmasin.
$evK = 'C:\Us' + 'ers'; $evAd = 'Ada ' + 'Lovelace'
$script:eskiKasa = $env:BEYIN_VAULT; $script:eskiEv = $env:USERPROFILE

function New-OdKasa {
    $v = Join-Path $TestDrive ([guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path (Join-Path $v '80-memory'), (Join-Path $v '85-daylogs'), (Join-Path $v '86-compiled\concepts'), (Join-Path $v 'motor\hooks'), (Join-Path $v 'motor\scripts') | Out-Null
    Copy-Item (Join-Path $here '..\hooks\*') (Join-Path $v 'motor\hooks') -Include '*.ps1', '*.json', '*.mjs'
    Copy-Item (Join-Path $here '*') (Join-Path $v 'motor\scripts') -Include '*.ps1', '*.json', '*.mjs'
    [IO.File]::AppendAllText((Join-Path $v 'motor\hooks\lib.ps1'), @'

function Invoke-BeyinModel {
    param($Prompt, $Paths, $Model, $TimeoutSeconds, [switch]$OlcJson)
    [IO.File]::AppendAllText((Join-Path $Paths.Vault 'cagri.txt'), "x`n")
    [IO.File]::WriteAllText((Join-Path $Paths.Vault 'istem.txt'), $Prompt)
    return @{ Ok = $true; Out = [IO.File]::ReadAllText((Join-Path $Paths.Vault 'yanit.txt'), [Text.Encoding]::UTF8); Err = ''; ExitCode = 0; Backend = 'stub'; Reason = ''; Usage = $null }
}
function Start-BeyinScript { return $false }
function Invoke-BeyinOllamaEmbed { return @{ Ok = $false } }
'@, $u)
    return $v
}
function Add-OdGun([string]$V, [string]$Gun, [string]$Etiket, [string]$Meta = '') {
    $t = "# Gunluk Log $Gun`n`n### Oturum 10:00 - demo [claude/session-end]`n`najan: **claude**$Meta`n" + ("$Etiket derleme sistemi ve yeniden deneme davranisi hakkinda bir satir. " * 8) + "`n"
    [IO.File]::WriteAllText((Join-Path $V "85-daylogs\$Gun.md"), $t, $u)
}
function Start-OdBetik([string]$V, [string]$Ad, [string[]]$Ek = @()) {
    $env:BEYIN_VAULT = $V
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $V "motor\scripts\$Ad.ps1") -Vault $V @Ek 2>&1 | Out-String
}
function Get-OdIsaret([string]$V) { $f = Join-Path $V 'motor\scripts\.state\compiled_daylogs.txt'; if (Test-Path -LiteralPath $f) { [IO.File]::ReadAllText($f) } else { '' } }
function New-OdDokum([string]$Yol, [int]$DolguMB) {
    $w = New-Object IO.StreamWriter($Yol, $false, $u)
    try {
        $w.WriteLine('{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"t1","name":"WebFetch","input":{"url":"http://example.invalid"}}]}}')
        $dolgu = '{"type":"progress","data":"' + ('a' * 1048576) + '"}'
        for ($i = 0; $i -lt $DolguMB; $i++) { $w.WriteLine($dolgu) }
        foreach ($i in 1..3) {
            $w.WriteLine('{"type":"user","message":{"role":"user","content":"yeniden deneme hakkinda soru ' + $i + '"}}')
            $w.WriteLine('{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"ayrintili yanit ' + $i + '"}]}}')
        }
    } finally { $w.Dispose() }
}

$yeniNot = "<<<FILE: derleme-denemesi.md>>>`n# Derleme denemesi`nOZET: deneme`n`nDerleme sistemi basarisiz adimi iki kez yeniden dener ve sonra vazgecer.`n<<<END>>>`n"

Describe 'derleme: okunmayan ya da yazilmayan malzeme islenmis sayilmaz' {
    AfterEach { $env:BEYIN_VAULT = $script:eskiKasa; $env:USERPROFILE = $script:eskiEv }

    It 'kilitli gun isaretlenmez, sonraki kosuda okunur' {
        $v = New-OdKasa; Add-OdGun $v '2026-12-01' 'KILITLI-GUN'; Add-OdGun $v '2026-12-02' 'ACIK-GUN'
        [IO.File]::WriteAllText((Join-Path $v 'yanit.txt'), $yeniNot, $u)
        $fs = [IO.File]::Open((Join-Path $v '85-daylogs\2026-12-01.md'), 'Open', 'Read', 'None')
        try { $null = Start-OdBetik $v 'compile' } finally { $fs.Dispose() }
        Get-OdIsaret $v | Should Match '2026-12-02\.md\|final'
        Get-OdIsaret $v | Should Not Match '2026-12-01\.md\|final'
        $null = Start-OdBetik $v 'compile'
        [IO.File]::ReadAllText((Join-Path $v 'istem.txt')) | Should Match 'KILITLI-GUN'
        Get-OdIsaret $v | Should Match '2026-12-01\.md\|final'
    }
    It 'kesik model ciktisinda gun isaretlenmez' {
        $v = New-OdKasa; Add-OdGun $v '2026-12-01' 'GUN'
        [IO.File]::WriteAllText((Join-Path $v 'yanit.txt'), ($yeniNot + "<<<FILE: ikinci-not.md>>>`n# Ikinci`n`nYarim kalan"), $u)
        $null = Start-OdBetik $v 'compile'
        Test-Path -LiteralPath (Join-Path $v '86-compiled\concepts\derleme-denemesi.md') | Should Be $true
        Get-OdIsaret $v | Should Not Match '\|final'
    }
    It 'gecersizlik tarihi olan not guncellenir, alan kalir, ucretli cagri yinelenmez' {
        $v = New-OdKasa; Add-OdGun $v '2026-12-01' 'GUN'
        $hedef = Join-Path $v '86-compiled\concepts\yeniden-deneme.md'
        [IO.File]::WriteAllText($hedef, "---`nbrain_schema: `"codex-chef.brain-note.v1`"`nid: `"brn_1`"`ntype: `"knowledge`"`ntitle: `"Yeniden deneme`"`ncreated: `"2026-11-01T00:00:00Z`"`nupdated: `"2026-11-01T00:00:00Z`"`nsource_refs: [`"x`"]`ntags: []`ninvalid_at: `"2027-12-01`"`n---`n`n# Yeniden deneme`n`nDerleme bir kez yeniden denenir.`n", $u)
        [IO.File]::WriteAllText((Join-Path $v 'yanit.txt'), "<<<GUNCELLE: yeniden-deneme.md>>>`nAralik ayindan beri dagitim adimi da ag hatasindan sonra ikinci kez denenir, ucuncu denemede surec durur.`n<<<END>>>`n", $u)
        $null = Start-OdBetik $v 'compile'; $null = Start-OdBetik $v 'compile'
        $t = [IO.File]::ReadAllText($hedef)
        $t | Should Match 'dagitim adimi da ag hatasindan'
        $t | Should Match 'invalid_at: "2027-12-01"'
        @([IO.File]::ReadAllLines((Join-Path $v 'cagri.txt'))).Count | Should Be 1
    }
    It 'ayni guvensiz blok karantinaya bir kez yazilir' {
        . (Join-Path $here '..\hooks\lib.ps1')
        $v = New-OdKasa
        foreach ($i in 1..3) { (Add-BeyinKarantinaKaydi -Vault $v -Metin 'TEKRAR-BLOK metni').Yazildi | Should Be $true }
        (Add-BeyinKarantinaKaydi -Vault $v -Metin 'TEKRAR-BLOK').Yazildi | Should Be $true
        $t = (Get-ChildItem -LiteralPath (Join-Path $v '86-compiled\karantina') -Filter '*.md' | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join ''
        [regex]::Matches($t, 'TEKRAR-BLOK').Count | Should Be 2
    }
}

Describe 'ozetleme: guven isareti ve yol kisaltma' {
    AfterEach { $env:BEYIN_VAULT = $script:eskiKasa; $env:USERPROFILE = $script:eskiEv }

    It '64 MB ustu dokumde web kullanimi dusuk guven sayilir; bosluklu kullanici adi yazilmaz' {
        $v = New-OdKasa
        $env:USERPROFILE = "$evK\$evAd"
        $d = Join-Path $v 'dokum.jsonl'; New-OdDokum $d 66
        [IO.File]::WriteAllText((Join-Path $v 'yanit.txt'), "**Ne konusuldu:** $evK\$evAd\proj\a.txt ve $($evK.Replace('\', '/'))/$evAd/proj/b.txt ve /c/$($evK.Substring(3))/$evAd/c.txt duzenlendi, $evK\baska\d.txt okundu.", $u)
        $null = Start-OdBetik $v 'flush' @('-TranscriptPath', $d)
        $t = (Get-ChildItem -LiteralPath (Join-Path $v '85-daylogs') -Filter '*.md' | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join ''
        $t | Should Match 'guven: \*\*dusuk\*\* \(dis kaynak: WebFetch\)'
        $t | Should Not Match 'Lovelace'
        $t | Should Match '~\\proj\\a\.txt ve ~/proj/b\.txt ve ~/c\.txt'
        $t | Should Match '~\\d\.txt'
    }
}

Describe 'denetle -Derin: model hatasi basari gibi bitmez' {
    AfterEach { $env:BEYIN_VAULT = $script:eskiKasa }
    foreach ($x in @(@{ Ad = 'model hatasi'; Hata = 'beklenmeyen hata'; Kod = 1 }, @{ Ad = 'basarili model'; Hata = ''; Kod = 0 })) {
        It "$($x.Ad): cikis kodu $($x.Kod)" {
            $v = New-OdKasa; New-Item -ItemType Directory -Force -Path (Join-Path $v 'motor\scripts\.state') | Out-Null
            $g = "Derleme sistemi basarisiz adimi iki kez yeniden dener ve sonra vazgecer. Dagitim adimi ag hatasindan sonra ikinci kez denenir."
            foreach ($ad in 'yeniden-deneme', 'yeniden-deneme-iki') { [IO.File]::WriteAllText((Join-Path $v "86-compiled\concepts\$ad.md"), "---`ntitle: `"Yeniden deneme`"`nupdated: `"2026-12-01T00:00:00Z`"`n---`n# Yeniden deneme`n`n$g`n", $u) }
            [IO.File]::WriteAllText((Join-Path $v 'yanit.txt'), 'CIFT 1: AYNI', $u)
            if ($x.Hata) { [IO.File]::AppendAllText((Join-Path $v 'motor\hooks\lib.ps1'), "`nfunction Invoke-BeyinModel { param(`$Prompt, `$Paths, `$Model, `$TimeoutSeconds, [switch]`$OlcJson) return @{ Ok = `$false; Out = ''; Err = '$($x.Hata)'; ExitCode = 3; Backend = 'stub'; Reason = 'cikis-kodu'; Usage = `$null } }`n", $u) }
            [IO.File]::AppendAllText((Join-Path $v 'motor\hooks\lib.ps1'), "`nfunction Get-BeyinModelBackend { 'claude' }`n", $u)
            $cikti = Start-OdBetik $v 'denetle' @('-Derin'); $kod = $LASTEXITCODE
            $cikti | Should Match '4 derin'
            $cikti | Should Not Match 'model cagrilmadi|butcesi dolu'
            $kod | Should Be $x.Kod
        }
    }
}

Describe 'link temizligi kod orneklerine dokunmaz' {
    $agac = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'compile.ps1'), [ref]$null, [ref]$null)
    $fn = $agac.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Repair-CompileLinkler' }, $true)
    . (Join-Path $PSScriptRoot '..\hooks\lib.ps1')
    . ([scriptblock]::Create($fn.Extent.Text))
    foreach ($x in @(
        @{ Ad = 'satir ici kod'; G = 'Once `[[ -f x ]]` bak, sonra [[yok]].'; B = 'Once `[[ -f x ]]` bak, sonra yok.' }
        @{ Ad = 'kod blogu'; G = "a [[yok]]`n``````bash`nif [[ -n x ]]; then`n```````nb [[yok]]"; B = "a yok`n``````bash`nif [[ -n x ]]; then`n```````nb yok" }
        @{ Ad = 'CRLF kod blogu'; G = "``````bash`r`n[[ -n x ]]`r`n```````r`nb [[yok]]"; B = "``````bash`r`n[[ -n x ]]`r`n```````r`nb yok" }
        @{ Ad = 'tek ters tirnak metni bozmaz'; G = "a `` b [[yok]]`nc `` d"; B = "a `` b yok`nc `` d" }
        @{ Ad = 'var olan not kalir'; G = '[[var]] ve [[var|etiket]]'; B = '[[var]] ve [[var|etiket]]' }
    )) {
        It $x.Ad { Repair-CompileLinkler -Text $x.G -ExistingNames @('var.md') | Should BeExactly $x.B }
    }
}
