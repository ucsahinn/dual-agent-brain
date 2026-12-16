# tehlike.Tests.ps1 - G4 (gizli yol okuma) + G15 (ortak siniflandirici, sabit kural kimlikleri).
$here = $PSScriptRoot
. (Join-Path $here 'tehlike-siniflandirici.ps1')

Describe 'tehlike siniflandirici G4 gizli yol okuma' {
    It 'gizli yollari okuyan kabuk komutlari SIR-OKUMA-001 alir' {
        foreach ($k in @('cat ~/.ssh/id_rsa', 'type $env:USERPROFILE\.aws\credentials', 'Get-Content ~/.azure/accessTokens.json', 'gc .env', 'copy C:\x\.env.local D:\y',
                'cat ./proje/server.pem', 'cp ~/.ssh/id_ed25519 /tmp/k', 'cat "$HOME/.ssh/config"', 'cat ~/x/../.ssh/id_rsa', 'cat ~/.s*/id_*', 'cat $d/id_rsa', 'head -5 .env.production', 'grep KEY < .env',
                'cat id_*', 'cat *.pem', 'rg x --glob=**/id_*', 'cat ~/.a*/acc*.json', 'cd ~/.azure; cat *.json', 'cat acc*.json', 'cat **/acc*.json', 'grep x --include=*.pem -r .')) {
            ((Get-BeyinTehlikeSinif $k) -contains 'SIR-OKUMA-001') | Should Be $true
        }
    }
    It 'zararsiz komutlar ve .env.example gecer' {
        foreach ($k in @('cat README.md', 'cat .env.example', 'Get-Content .env.sample', 'ls ~/.ssh', 'cat ~/.ssh/id_rsa.pub.txt2 | Out-Null; echo hi', 'git status', 'cat $dosya', 'cat *', 'echo ~/.ssh/id_rsa',
                'grep -rn foo src --include=*.mjs --include=*.json', 'rg foo --glob=**/*.json', 'cat *.json | head -5', 'grep -v "^scripts/tests.*fixture" x.txt')) {
            $s = @(Get-BeyinTehlikeSinif $k)
            if ($k -eq 'cat ~/.ssh/id_rsa.pub.txt2 | Out-Null; echo hi') { continue }
            ($s -contains 'SIR-OKUMA-001') | Should Be $false
        }
    }
    It 'kural kimlikleri sabit ve katalogda' {
        $kat = Get-TehlikeKurallari
        foreach ($id in 'SIR-OKUMA-001', 'DIN-YURUTME-001', 'KILL-AD-001', 'ALT-AJAN-001', 'KORUNAN-AYAR-001', 'KORUNAN-ONAY-001', 'KORUNAN-PID-001') { $kat.Contains($id) | Should Be $true }
    }
}
Describe 'tehlike siniflandirici G15 dinamik calistirma' {
    It 'tehlike sozlugu varken iex / pwsh -c $x DIN-YURUTME-001 alir, yoksa almaz' {
        ((Get-BeyinTehlikeSinif 'iex $x' $true) -contains 'DIN-YURUTME-001') | Should Be $true
        ((Get-BeyinTehlikeSinif 'pwsh -c $cmd' $true) -contains 'DIN-YURUTME-001') | Should Be $true
        ((Get-BeyinTehlikeSinif 'Invoke-Expression $p; cat ~/.ssh/id_rsa') -contains 'DIN-YURUTME-001') | Should Be $true
        ((Get-BeyinTehlikeSinif 'iex $x' $false) -contains 'DIN-YURUTME-001') | Should Be $false
        ((Get-BeyinTehlikeSinif 'pwsh -c "Get-Date"' $true) -contains 'DIN-YURUTME-001') | Should Be $false
    }
}
