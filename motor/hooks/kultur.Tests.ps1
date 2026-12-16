# kultur.Tests.ps1 - Turkce kultur tuzagi (PS 5.1, tr-TR): buyuk/kucuk harf duyarsiz eslesmede 'I' harfi 'ı' olur,
# yani 'TASK-I1' -match '[A-Za-z0-9-]+' BASARISIZ olur ve 'FIKIR' -replace '[^A-Za-z]' 'F_K_R' uretir.
# Kural: A-Z sinifli desende -cmatch/-cnotmatch/-creplace; .NET tarafinda 'IgnoreCase, CultureInvariant'.
$here = $PSScriptRoot
$kok = Split-Path (Split-Path $here -Parent) -Parent
. (Join-Path $here 'lib.ps1')

# Yalniz kucuk harfe cevrilmis metinde kullanilan zararsiz satirlar.
$zararsiz = 'ToLowerInvariant\(\)|\$(?:govde|temiz|kucuk)\b'

function Get-KulturIhlal([string]$Kok) {
    $bulgu = @()
    foreach ($d in 'motor\hooks', 'motor\scripts', 'kurulum') {
        foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Kok $d) -Filter '*.ps1' -File -Recurse) {
            if ($f.Name.EndsWith('.Tests.ps1') -or $f.FullName -cmatch '[\\/](\.state|node_modules)[\\/]') { continue }
            $hata = $null; $jeton = $null
            $agac = [Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$jeton, [ref]$hata)
            $ikili = $agac.FindAll({ param($n) $n -is [Management.Automation.Language.BinaryExpressionAst] -and "$($n.Operator)" -cmatch '^I(match|notmatch|replace|split)$' }, $true)
            foreach ($b in $ikili) {
                $sag = $b.Right
                if ($sag -is [Management.Automation.Language.ArrayLiteralAst]) { $sag = $sag.Elements[0] }
                if ($sag.Extent.Text -cnotmatch '\[[^\]]*(A-Z|a-z)[^\]]*\]') { continue }
                $satir = $b.Extent.Text
                if ($satir -cmatch $zararsiz) { continue }
                $bulgu += ('{0}:{1} {2}' -f $f.Name, $b.Extent.StartLineNumber, $satir.Substring(0, [Math]::Min(90, $satir.Length)))
            }
            $metinler = $agac.FindAll({ param($n) $n -is [Management.Automation.Language.StringConstantExpressionAst] -and $n.Value -cmatch '\bIgnoreCase\b' -and $n.Value -cnotmatch 'CultureInvariant' }, $true)
            foreach ($m in $metinler) {
                $ust = $m.Parent.Extent.Text
                if ($ust -cmatch 'StringComparison|StringComparer|Ordinal|CultureInvariant') { continue }
                $bulgu += ('{0}:{1} IgnoreCase (CultureInvariant yok)' -f $f.Name, $m.Extent.StartLineNumber)
            }
        }
    }
    return , $bulgu
}

Describe 'Turkce kultur: kimlikteki buyuk I harfi' {
    It 'hicbir motor betiginde kulture bagli A-Z deseni yok' {
        $ihlal = Get-KulturIhlal $kok
        ($ihlal -join [Environment]::NewLine) | Should BeNullOrEmpty
    }
    It 'tr-TR altinda I iceren kimlikler kabul edilir' {
        $eski = [Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            Test-BeyinTakimKimlik 'TASK-I1' | Should Be $true
            Test-BeyinTakimKimlik 'FIKIR-TIP' | Should Be $true
            Test-BeyinTakimKimlik '..\kacis' | Should Be $false
        } finally { [Threading.Thread]::CurrentThread.CurrentCulture = $eski }
    }
}

Describe 'Takim raporu ikinci turda yeniden aktarilir' {
    $t = Join-Path $env:TEMP ('kr-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $repo = Join-Path $t 'repo'; $kosu = Join-Path $t 'runs'
    $raporlar = Join-Path $kosu 'kosu-1\reports'
    New-Item -ItemType Directory -Force $repo, $raporlar | Out-Null
    $run = [pscustomobject]@{ runId = 'kosu-1'; repo = $repo; workers = @([pscustomobject]@{ taskId = 'IS-1'; reportId = 'IS-1.md' }) }
    $yollar = @{ TeamRuns = $kosu }
    $kaynak = Join-Path $raporlar 'IS-1.md'; $makbuz = $kaynak + '.project-path'
    function Rapor-Say { @(Get-ChildItem -LiteralPath (Get-BeyinReportRoot -Project $repo) -Filter '*-IS-1.md' -File).Count }

    It 'ilk aktarim bir rapor yazar, ayni icerik ikinci kez yazilmaz' {
        [IO.File]::WriteAllText($kaynak, '# Rapor bir')
        Sync-BeyinRunReports -Paths $yollar -Run $run
        Sync-BeyinRunReports -Paths $yollar -Run $run
        Rapor-Say | Should Be 1
        @([IO.File]::ReadAllLines($makbuz)).Count | Should Be 2
    }
    It 'isci raporu guncellenince yeni rapor yazilir' {
        [IO.File]::WriteAllText($kaynak, '# Rapor iki')
        Sync-BeyinRunReports -Paths $yollar -Run $run
        Rapor-Say | Should Be 2
    }
    It 'tek satirlik eski makbuz cift kayit uretmez' {
        [IO.File]::WriteAllText($makbuz, 'eski-yol.md')
        Sync-BeyinRunReports -Paths $yollar -Run $run
        Rapor-Say | Should Be 2
    }
    Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue
}
