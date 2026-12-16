Describe 'Claude hook timeout refresh' {
    It 'updates an existing Claude prompt-counter entry without changing Codex entries' {
        $source = Join-Path $PSScriptRoot 'kur.ps1'
        $tokens = $null; $errors = $null
        $ast = [Management.Automation.Language.Parser]::ParseFile($source, [ref]$tokens, [ref]$errors)
        $functionAst = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Birlestir-Kanca' }, $true)
        $functionAst.Extent.Text | Invoke-Expression
        $script:KANCALAR = @(@{ Olay='UserPromptSubmit'; Hook='prompt-counter'; Timeout=15 })
        $script:KuruCalisma = $false
        function Komut-Metni([string]$Hook,[string]$Ajan) { "powershell -File beyin-launcher.ps1 -Hook $Hook" }
        function Kanca-Timeout($K,[string]$Ajan) { [int]$K.Timeout }
        function Adim { }
        function Uyar { }
        function Yedekle { }
        function Yaz-Dosya([string]$Path,[string]$Text) { [IO.File]::WriteAllText($Path,$Text) }
        $file = Join-Path $TestDrive 'settings.json'
        $settings = @{ hooks = @{ UserPromptSubmit = @(@{ matcher='*'; hooks=@(@{type='command';command='powershell -File beyin-launcher.ps1 -Hook prompt-counter';timeout=5}) }) } }
        $settings | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $file -Encoding UTF8
        $result = Birlestir-Kanca $file 'claude' $true
        $saved = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        [int]$saved.hooks.UserPromptSubmit[0].hooks[0].timeout | Should Be 15
        $result.Yenilenen | Should Be 1
        $codexFile = Join-Path $TestDrive 'hooks.json'
        $settings | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $codexFile -Encoding UTF8
        $null = Birlestir-Kanca $codexFile 'codex' $true
        $codexSaved = Get-Content -LiteralPath $codexFile -Raw | ConvertFrom-Json
        [int]$codexSaved.hooks.UserPromptSubmit[0].hooks[0].timeout | Should Be 5
    }
}

Describe 'Claude prompt-counter runtime registration' {
    It 'uses Node when available and falls back to PowerShell when unavailable' {
        $source = Join-Path $PSScriptRoot 'kur.ps1'
        $tokens = $null; $errors = $null
        $ast = [Management.Automation.Language.Parser]::ParseFile($source, [ref]$tokens, [ref]$errors)
        $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Komut-Metni' }, $true)
        $fn.Extent.Text | Invoke-Expression
        $script:Vault = Join-Path $TestDrive 'vault'
        $script:NodeAvailable = $true
        function Get-Command { param($Name,$ErrorAction) if ($script:NodeAvailable -and $Name -eq 'node.exe') { [pscustomobject]@{Name='node.exe'} } }
        (Komut-Metni 'prompt-counter' 'claude') | Should Be "node `"$(Join-Path $script:Vault 'motor\hooks\prompt-counter.mjs')`""
        (Komut-Metni 'prompt-counter' 'codex') | Should BeLike '*powershell*'
        $script:NodeAvailable = $false
        (Komut-Metni 'prompt-counter' 'claude') | Should BeLike '*powershell*'
    }
}

Describe 'Claude Node prompt-counter entry is recognized (2026-12-09)' {
    It 'does not add a second prompt-counter entry when the Node command is installed' {
        $source = Join-Path $PSScriptRoot 'kur.ps1'
        $tokens = $null; $errors = $null
        $ast = [Management.Automation.Language.Parser]::ParseFile($source, [ref]$tokens, [ref]$errors)
        $functionAst = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Birlestir-Kanca' }, $true)
        $functionAst.Extent.Text | Invoke-Expression
        $script:KANCALAR = @(@{ Olay='UserPromptSubmit'; Hook='prompt-counter'; Timeout=15 })
        $script:KuruCalisma = $false
        $nodeCmd = 'node "C:\Vault\motor\hooks\prompt-counter.mjs"'
        function Komut-Metni([string]$Hook,[string]$Ajan) { $nodeCmd }
        function Kanca-Timeout($K,[string]$Ajan) { [int]$K.Timeout }
        function Adim { }
        function Uyar { }
        function Yedekle { }
        function Yaz-Dosya([string]$Path,[string]$Text) { [IO.File]::WriteAllText($Path,$Text) }
        $file = Join-Path $TestDrive 'settings-node.json'
        $settings = @{ hooks = @{ UserPromptSubmit = @(@{ hooks=@(@{type='command';command=$nodeCmd;timeout=15}) }) } }
        $settings | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $file -Encoding UTF8
        $result = Birlestir-Kanca $file 'claude' $true
        $saved = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        @($saved.hooks.UserPromptSubmit | ForEach-Object { @($_.hooks) }).Count | Should Be 1
        $result.Yeni | Should Be 0
    }
}

Describe 'motor dosyasi yedekleri budanir' {
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'kur.ps1'), [ref]$null, [ref]$null)
    $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Buda-Yedek' }, $true)
    $parca = Join-Path $TestDrive 'buda-yedek.ps1'
    [IO.File]::WriteAllText($parca, $fn.Extent.Text)
    . $parca
    $motor = Join-Path $TestDrive 'motor.ps1'
    function Hazirla {
        foreach ($ad in 'motor.ps1', 'motor.ps1.yedek-elle', 'motorXps1.yedek-20260101-000000', 'baska.ps1.yedek-20260101-000000') {
            [IO.File]::WriteAllText((Join-Path $TestDrive $ad), 'x')
        }
        foreach ($g in 1..5) { [IO.File]::WriteAllText("$motor.yedek-2026010$g-120000", 'x') }
    }
    It 'en yeni uc yedek kalir, baska adli dosyalara dokunulmaz' {
        Hazirla
        $KuruCalisma = $false
        Buda-Yedek $motor
        $kalan = @(Get-ChildItem -LiteralPath $TestDrive -File | Where-Object { $_.Name -match '^motor\.ps1\.yedek-\d' } | Sort-Object Name | ForEach-Object { $_.Name })
        ($kalan -join ',') | Should Be 'motor.ps1.yedek-20260103-120000,motor.ps1.yedek-20260104-120000,motor.ps1.yedek-20260105-120000'
        foreach ($ad in 'motor.ps1', 'motor.ps1.yedek-elle', 'motorXps1.yedek-20260101-000000', 'baska.ps1.yedek-20260101-000000') {
            Test-Path -LiteralPath (Join-Path $TestDrive $ad) | Should Be $true
        }
    }
    It 'kuru calismada hicbir yedek silinmez' {
        Hazirla
        $KuruCalisma = $true
        Buda-Yedek $motor
        @(Get-ChildItem -LiteralPath $TestDrive -File | Where-Object { $_.Name -match '^motor\.ps1\.yedek-\d' }).Count | Should Be 5
    }
}

Describe 'kill guard yardimcilari kurulur (1.10.7)' {
    It 'kur.ps1 prompt-counter-native.mjs ve gizli-desenler.json dosyalarini kill-guard-on.mjs yanina kopyalar' {
        $src = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'kur.ps1'))
        $src.Contains("K = '..\motor\hooks\prompt-counter-native.mjs'; H = (Join-Path `$beyinKok 'prompt-counter-native.mjs')") | Should Be $true
        $src.Contains("K = '..\motor\hooks\gizli-desenler.json'; H = (Join-Path `$beyinKok 'gizli-desenler.json')") | Should Be $true
    }
    It 'kill-guard-on.mjs once yanindaki yardimciyi, vault kopyasini son care olarak yukler' {
        $kg = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\motor\hooks\kill-guard-on.mjs'))
        $kg.IndexOf('new URL("./prompt-counter-native.mjs"') | Should BeLessThan $kg.IndexOf('"motor", "hooks", "prompt-counter-native.mjs"')
        $kg.IndexOf('new URL("./gizli-desenler.json"') | Should BeLessThan $kg.IndexOf('"motor", "hooks", "gizli-desenler.json"')
    }
}
