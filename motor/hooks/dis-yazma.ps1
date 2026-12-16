# dis-yazma.ps1 - Dis yan etkiden ONCE makbuz (outbox) ve belirsiz hatadan sonra kor yeniden deneme yasagi (ECC R23, Beyin kismi).
#
# Akis (hash zincirli 'dis' gunlugu, SE3):
#   1. 'baslandi' kaydi YAZILIR; yazilamazsa yan etki CALISTIRILMAZ (MAKBUZ_YAZILAMADI).
#   2. -Isle calisir. Basari -> 'tamamlandi'. Kesin hata (exception.Data['kesin']=$true: gonderilmedigi bilinir) -> 'basarisiz-kesin'.
#      Diger her hata (zaman asimi, baglanti kopmasi...) AMBIGUOUS -> 'belirsiz'.
#   3. Ayni anahtarla tekrar cagri: tamamlanmissa ZATEN_TAMAM; 'belirsiz' ise -Uzlastir (anahtarla dis durumu sorgular, $true = yan etki
#      olmus) verilmedikce UZLASTIR_GEREKLI (kor yeniden deneme yok); uzlastirma $false derse yeniden denenir.
# Hata mesajlari zincire girmeden maskelenir (zincir Protect-ZincirVeri); donen nesnede ham hata metni yoktur.

function Get-DisYazmaDurum([string]$Vault, [string]$Anahtar) {
    $yol = Join-Path $Vault 'motor\scripts\.state\zincir\dis.jsonl'
    $durum = ''
    if (Test-Path -LiteralPath $yol) {
        foreach ($k in (Read-ZincirKayitlari $yol)) {
            $o = $k.Nesne
            if ($null -eq $o -or [string]$o.veri.anahtar -ne $Anahtar) { continue }
            $durum = [string]$o.olay
        }
    }
    return $durum
}

function Invoke-BeyinDisYazma {
    param([Parameter(Mandatory)][string]$Vault, [Parameter(Mandatory)][string]$Ad, [Parameter(Mandatory)][string]$Anahtar,
          [Parameter(Mandatory)][scriptblock]$Isle, [scriptblock]$Uzlastir = $null)
    if ($Anahtar -cnotmatch '^[A-Za-z0-9._-]{4,80}$') { return @{ Kod = 'ANAHTAR_GECERSIZ' } }
    $durum = Get-DisYazmaDurum $Vault $Anahtar
    if ($durum -eq 'tamamlandi') { return @{ Kod = 'ZATEN_TAMAM' } }
    if ($durum -eq 'belirsiz' -or $durum -eq 'baslandi') {
        # 'baslandi' ve sonuc yok = surec yan etki sirasinda oldu: ayni sekilde belirsiz.
        if (-not $Uzlastir) { return @{ Kod = 'UZLASTIR_GEREKLI' } }
        $oldu = $false
        try { $oldu = [bool](& $Uzlastir) } catch { return @{ Kod = 'UZLASTIR_GEREKLI' } }
        if ($oldu) {
            try { [void](Add-BeyinZincirKaydi -Vault $Vault -Tur 'dis' -Olay 'tamamlandi' -Se 'SE3' -Veri @{ anahtar = $Anahtar; ad = $Ad; not = 'uzlastirildi' }) } catch { }
            return @{ Kod = 'ZATEN_TAMAM' }
        }
    }
    try { [void](Add-BeyinZincirKaydi -Vault $Vault -Tur 'dis' -Olay 'baslandi' -Se 'SE3' -Veri @{ anahtar = $Anahtar; ad = $Ad }) }
    catch { return @{ Kod = 'MAKBUZ_YAZILAMADI' } }
    $kesin = $false
    try { & $Isle | Out-Null }
    catch {
        $kesin = [bool]($_.Exception.Data['kesin'])
        $olay = $(if ($kesin) { 'basarisiz-kesin' } else { 'belirsiz' })
        try { [void](Add-BeyinZincirKaydi -Vault $Vault -Tur 'dis' -Olay $olay -Se 'SE3' -Veri @{ anahtar = $Anahtar; ad = $Ad; hata = [string]$_.Exception.Message }) } catch { }
        return @{ Kod = $(if ($kesin) { 'BASARISIZ' } else { 'BELIRSIZ' }) }
    }
    try { [void](Add-BeyinZincirKaydi -Vault $Vault -Tur 'dis' -Olay 'tamamlandi' -Se 'SE3' -Veri @{ anahtar = $Anahtar; ad = $Ad }) } catch { return @{ Kod = 'TAMAM_MAKBUZSUZ' } }
    return @{ Kod = 'TAMAM' }
}
