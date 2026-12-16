# gozlem-kisitli.ps1 - Guvenilmeyen gozlemleri isleyen alt surec icin kisitlar (ECC B10, hook-observer-reliability dersi).
#
#  - Get-BeyinGozlemClaudeArgs: yalniz Read ve Write; MCP SIKI (--strict-mcp-config, --mcp-config verilmez); ayar kaynaklari BOS
#    (--setting-sources ""); slash komutlari kapali; oturum kaydi yok. Bash/Edit/WebFetch/WebSearch yok: gozlem metni ne icerirse icersin
#    alt surec kabuk acamaz ya da ag erisemez.
#  - Bitis kaydi: islem bitince Set-BeyinGozlemBitti <dosya>.bitti dosyasini (sha256 + sonuc) yazar; Move-BeyinGozlemArsiv bitis
#    kaydi, eslesen hash ve basarili sonuc yoksa arsivlemez (yari islenmis gozlem kaybolmasin).
# DOGRULAMA (claude 2.1.347, salt-okunur: oturum acilmadi): `claude --setting-sources "" --version` hata VERMEZ (gecersiz deger,
#      orn. 'bogus', "Invalid setting source" ile reddedilir) -> bos deger sozdizimi olarak KABUL EDILIR; ancak bos listenin "hicbir kaynak"
#      anlamina geldigi oturum acmadan KANITLANAMAZ. Bu yuzden `--restricted` da eklenir (belgeli: Bash/PowerShell/WebFetch kalkar, kullanici/proje/
#      yerel ayar dosyalari yok sayilir, dosya araclari calisma dizinine kilitlenir). Eski CLI `--restricted` bilmiyorsa komut HATA verir (kapali basarisizlik).
# Bu islev yalniz arguman dizesini uretir, claude calistirmaz.

function Get-BeyinGozlemClaudeArgs {
    param([string]$Model = 'haiku')
    if ($Model -cnotmatch '^[A-Za-z0-9._:-]{1,64}$') { throw "gecersiz model adi: $Model" }
    return ('-p --model ' + $Model + ' --restricted --strict-mcp-config --tools "Read,Write" --setting-sources "" --disable-slash-commands --no-session-persistence')
}

function Get-GozlemHash([string]$Yol) {
    return (-join ([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($Yol)) | ForEach-Object { $_.ToString('x2') }))
}

function Set-BeyinGozlemBitti {
    param([Parameter(Mandatory)][string]$Yol, [ValidateSet('tamam', 'hata')][string]$Sonuc = 'tamam')
    $kayit = [ordered]@{ ts = [DateTime]::UtcNow.ToString('o'); sonuc = $Sonuc; sha256 = (Get-GozlemHash $Yol) }
    [IO.File]::WriteAllText($Yol + '.bitti', ($kayit | ConvertTo-Json -Compress), (New-Object Text.UTF8Encoding $false))
}

function Move-BeyinGozlemArsiv {
    param([Parameter(Mandatory)][string]$Yol, [Parameter(Mandatory)][string]$ArsivDizin)
    $bk = $Yol + '.bitti'
    if (-not (Test-Path -LiteralPath $bk)) { return @{ Kod = 'BITIS_YOK' } }
    try { $k = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($bk)) } catch { return @{ Kod = 'BITIS_YOK' } }
    if ([string]$k.sonuc -ne 'tamam') { return @{ Kod = 'BASARISIZ_SONUC' } }
    if ([string]$k.sha256 -ne (Get-GozlemHash $Yol)) { return @{ Kod = 'HASH_UYUSMAZ' } }
    New-Item -ItemType Directory -Force -Path $ArsivDizin | Out-Null
    Move-Item -LiteralPath $Yol -Destination (Join-Path $ArsivDizin (Split-Path $Yol -Leaf)) -Force
    Move-Item -LiteralPath $bk -Destination (Join-Path $ArsivDizin (Split-Path $bk -Leaf)) -Force
    return @{ Kod = 'ARSIVLENDI' }
}
