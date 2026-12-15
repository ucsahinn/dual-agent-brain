# dis-yazma-kapsam.Tests.ps1 - R23: motor kodunda DIS YAZMA (uzak sisteme degisiklik) yollari Invoke-BeyinDisYazma'ya baglanmali.
# Bugun motorda gercek dis yazma yok (yalniz GET okumalari, yerel Ollama isitma POST'u, yerel toast, yazdirilan oneri komutlari).
# Bu test YENI bir dis yazma eklenirse (POST/PUT, git push, gh release/pr create, npm publish, e-posta) kirilir: ya Invoke-BeyinDisYazma
# ile sarilmali ya da burada gerekcesiyle izinli listeye alinmali.
$kok = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$desen = '(-Method\s+(Post|Put|Patch|Delete)\b)|(Send-MailMessage)|(\bgit\s+push\b)|(\bgit\s+tag\b)|(\bgh\s+(release|pr|issue|repo)\s+(create|edit|delete|merge|close)\b)|(\bnpm\s+publish\b)|(curl(\.exe)?\b[^\r\n]*\s(-X\s*(POST|PUT|PATCH|DELETE)|-d\s|--data|-F\s|-T\s))|(--method\s+(POST|PUT|PATCH|DELETE))|(gh\s+api\b[^\r\n]*\s(-f|-F|--field|--raw-field|--input)\s)'
function Tara {
    $bulgu = New-Object System.Collections.Generic.List[string]
    $dosyalar = @(Get-ChildItem -LiteralPath (Join-Path $kok 'motor') -Recurse -Include *.ps1 -File | Where-Object { $_.Name -notlike '*.Tests.ps1' -and $_.FullName -notmatch '\\\.state\\' })
    $dosyalar += @(Get-ChildItem -LiteralPath (Join-Path $kok 'kurulum') -Filter *.ps1 -File | Where-Object { $_.Name -notlike '*.Tests.ps1' })
    foreach ($f in $dosyalar) {
        $n = 0
        foreach ($s in [IO.File]::ReadAllLines($f.FullName)) {
            $n++
            if ($s.TrimStart().StartsWith('#')) { continue }
            if ([regex]::IsMatch($s, $desen, 'IgnoreCase,CultureInvariant')) { $bulgu.Add("$($f.Name):$n") }
        }
    }
    return , $bulgu.ToArray()
}
Describe 'dis yazma kapsami (R23)' {
    $b = Tara
    It 'bilinen izinli bulgular disinda dis yazma yok' {
        # izinli: lib-hizli.ps1 Ollama isitma (curl -d, YEREL BEYIN_OLLAMA_URL, cikti atilir, tekrar zararsiz);
        #         yayinla.ps1 yalniz kullaniciya YAZDIRILAN 'gh release create' onerisi (tirnakli metin, calistirilmaz)
        $izinli = @($b | Where-Object { $_ -like 'lib-hizli.ps1:*' -or $_ -like 'yayinla.ps1:*' })
        $yabanci = @($b | Where-Object { $_ -notlike 'lib-hizli.ps1:*' -and $_ -notlike 'yayinla.ps1:*' })
        ($yabanci -join ', ') | Should Be ''
        $izinli.Count | Should BeLessThan 4
    }
    It 'yayinla.ps1 gh release satiri yalniz yazdirilan oneridir (tirnakli dize)' {
        $t = [IO.File]::ReadAllLines((Join-Path $kok 'motor\scripts\yayinla.ps1')) | Where-Object { $_ -match 'gh release create' }
        @($t).Count | Should BeGreaterThan 0
        foreach ($s in $t) { $s.TrimStart() | Should Match '^(if \(\$paketYol\) \{ )?"' }
    }
    It 'doktor gh api cagrilari yalniz okuma (GET): yazma bayragi yok' {
        $d = [IO.File]::ReadAllText((Join-Path $kok 'motor\scripts\doktor.ps1'))
        $d | Should Not Match "Invoke-BeyinCli[^\r\n]*'(-f|-F|--field|--raw-field|--method|--input|-X)'"
    }
}
