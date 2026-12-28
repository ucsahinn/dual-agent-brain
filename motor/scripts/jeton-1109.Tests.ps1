# jeton-1109.Tests.ps1 - 1.10.9 / E19: flush cagrisi basina GERCEK girdi/cikti jetonu (claude -p --output-format json usage).
# Ek model cagrisi YOK: ayni cagrinin JSON ciktisindaki usage alani okunur. Bu testler model cagirmaz.
# Calistirma (tek dosya, Pester 3):
#   powershell -NoProfile -ExecutionPolicy Bypass -Command "Import-Module Pester -MaximumVersion 3.99; Invoke-Pester -Script 'motor/scripts/jeton-1109.Tests.ps1'"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$hooks = Join-Path (Split-Path -Parent $here) 'hooks'
. (Join-Path $hooks 'lib.ps1')

Describe 'ConvertFrom-BeyinClaudeJson: usage ayristirma (E19)' {
    It 'tek sonuc nesnesi: result metni ve usage alanlari okunur' {
        $j = '{"type":"result","subtype":"success","is_error":false,"result":"**Ne konusuldu:** x","total_cost_usd":0.0123,"usage":{"input_tokens":1200,"output_tokens":340,"cache_creation_input_tokens":50,"cache_read_input_tokens":7000}}'
        $r = ConvertFrom-BeyinClaudeJson -Text $j
        $r.Ok | Should Be $true
        $r.Result | Should Be '**Ne konusuldu:** x'
        [int64]$r.Usage.In | Should Be 1200
        [int64]$r.Usage.Out | Should Be 340
        [int64]$r.Usage.Cw | Should Be 50
        [int64]$r.Usage.Cr | Should Be 7000
    }
    It 'olay dizisi bicimi: type=result elemani alinir' {
        $j = '[{"type":"system","subtype":"init"},{"type":"result","result":"tamam","usage":{"input_tokens":5,"output_tokens":6}}]'
        $r = ConvertFrom-BeyinClaudeJson -Text $j
        $r.Ok | Should Be $true
        $r.Result | Should Be 'tamam'
        [int64]$r.Usage.In | Should Be 5
        [int64]$r.Usage.Cr | Should Be 0
    }
    It 'JSON olmayan ya da usage tasimayan cikti: Ok=false (cagiran ham metni korur), firlatmaz' {
        (ConvertFrom-BeyinClaudeJson -Text 'duz metin ozet').Ok | Should Be $false
        (ConvertFrom-BeyinClaudeJson -Text '').Ok | Should Be $false
        (ConvertFrom-BeyinClaudeJson -Text '{"type":"result","result":"x"}').Ok | Should Be $false
    }
    foreach ($x in @(@{ Hata = $true; Ok = $false }, @{ Hata = $false; Ok = $true })) {
        It "cikis kodu 0, is_error=$($x.Hata): Invoke-BeyinClaude Ok=$($x.Ok) (hata iletisi ozet sayilmaz)" {
            $json = '{"type":"result","subtype":"success","is_error":' + ([string]$x.Hata).ToLower() + ',"result":"API metni","usage":{"input_tokens":1,"output_tokens":1}}'
            [IO.File]::WriteAllText((Join-Path $TestDrive 'yanit.json'), $json)
            $sahte = Join-Path $TestDrive 'model.cmd'
            [IO.File]::WriteAllText($sahte, "@more >nul`r`n@type `"%~dp0yanit.json`"`r`n@exit /b 0`r`n")
            function Get-BeyinClaudeExe { return $sahte }
            $r = Invoke-BeyinClaude -Prompt 'x' -Paths @{ Vault = (Join-Path $TestDrive 'kasa') } -TimeoutSeconds 30 -OlcJson
            $r.Ok | Should Be $x.Ok
            $r.Out | Should Be 'API metni'
        }
    }
    It 'Format-BeyinJetonNotu: makbuz/log icin tek satir' {
        $u = @{ In = 1200; Out = 340; Cw = 50; Cr = 7000 }
        (Format-BeyinJetonNotu -Usage $u) | Should Be 'jeton: girdi=1200 cikti=340 onb-oku=7000 onb-yaz=50'
        (Format-BeyinJetonNotu -Usage $null) | Should Be ''
    }
}

Describe 'Get-BeyinClaudeArgs -Json ve flush baglantisi (E19)' {
    It '-Json yalniz istenince --output-format json ekler; varsayilan degismez' {
        (Get-BeyinClaudeArgs -Model 'haiku') | Should Not Match 'output-format'
        (Get-BeyinClaudeArgs -Model 'haiku' -Json) | Should Match '--output-format json'
    }
    It 'Invoke-BeyinModel/Invoke-BeyinClaude -OlcJson parametresi var (varsayilan kapali)' {
        (Get-Command Invoke-BeyinModel).Parameters.ContainsKey('OlcJson') | Should Be $true
        (Get-Command Invoke-BeyinClaude).Parameters.ContainsKey('OlcJson') | Should Be $true
    }
    It 'flush.ps1 olcumu acar ve makbuz/log notuna yazar; ek model cagrisi eklenmez' {
        $src = [IO.File]::ReadAllText((Join-Path $here 'flush.ps1'))
        $src | Should Match 'Invoke-BeyinModel -Prompt \$prompt -Paths \$p -Model \$ozModel -TimeoutSeconds 240 -OlcJson'
        $src | Should Match 'Format-BeyinJetonNotu'
        $src | Should Match 'mkJeton'
        ([regex]::Matches($src, 'Invoke-BeyinModel')).Count | Should Be 1
    }
}
