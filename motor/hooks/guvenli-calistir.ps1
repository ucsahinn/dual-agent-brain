# guvenli-calistir.ps1 - Kimlik bilgisi tasiyan CLI'lari (gh, codex, claude) guvenli cagirma (ECC G19).
#
# Sorun: `& gh api ...` ve `Get-Command claude` PATH aramasina guvenir; PATH'in basina ekilmis bir ikili (ya da
# gecici dizine dusmus sahte arac) kimlik bilgisini alir. Burada:
#   - ad MUTLAK yola cozulur (yalniz Application; alias/function degil); yol ayiricili ya da bosluklu ad reddedilir;
#   - gecici dizin ve calisma dizini altindan cozulen ikili REDDEDILIR (ekilmis olabilir);
#   - alt sureç DAR env izin listesiyle baslar (genel sirlar gecmez); arac basina yalniz kendi kimlik degiskenleri;
#   - zaman asiminda yalniz bu surec agaci sonlandirilir; cikti Protect ile maskelenir.
# -Test: kendi test aracini (node) izin listesi disi yolda calistirabilmek icin gecici-dizin kontrolunu gevsetmez;
#        yalniz 'node' gibi gercek kurulu araclar kullanilir (kontrol yine uygulanir).

$script:CliEnvTemel = @('PATH', 'SystemRoot', 'windir', 'ComSpec', 'PATHEXT', 'USERPROFILE', 'HOME', 'HOMEDRIVE', 'HOMEPATH', 'APPDATA', 'LOCALAPPDATA', 'ProgramData', 'ProgramFiles', 'ProgramFiles(x86)', 'TEMP', 'TMP', 'USERNAME', 'OS', 'PROCESSOR_ARCHITECTURE', 'NUMBER_OF_PROCESSORS', 'LANG', 'LC_ALL', 'TERM')
$script:CliEnvArac = @{
    gh     = @('GH_TOKEN', 'GITHUB_TOKEN', 'GH_HOST', 'GH_CONFIG_DIR', 'GH_ENTERPRISE_TOKEN', 'HTTPS_PROXY', 'HTTP_PROXY', 'NO_PROXY')
    codex  = @('CODEX_HOME', 'OPENAI_API_KEY', 'OPENAI_BASE_URL', 'HTTPS_PROXY', 'HTTP_PROXY', 'NO_PROXY', 'BEYIN_CHILD', 'BEYIN_VAULT', 'BEYIN_AGENT')
    claude = @('CLAUDE_CONFIG_DIR', 'ANTHROPIC_API_KEY', 'ANTHROPIC_BASE_URL', 'HTTPS_PROXY', 'HTTP_PROXY', 'NO_PROXY', 'BEYIN_CHILD', 'BEYIN_VAULT', 'BEYIN_AGENT')
    node   = @()
}

function Resolve-BeyinCli {
    param([Parameter(Mandatory)][string]$Ad)
    if ($Ad -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$') { return $null }
    $c = Get-Command $Ad -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $c) { return $null }
    $y = [string]$c.Source
    if (-not $y -or -not [IO.Path]::IsPathRooted($y) -or -not (Test-Path -LiteralPath $y -PathType Leaf)) { return $null }
    $tam = [IO.Path]::GetFullPath($y)
    $yasak = @([IO.Path]::GetTempPath(), $env:TEMP, $env:TMP, (Get-Location).Path) | Where-Object { $_ } | ForEach-Object { ([IO.Path]::GetFullPath($_)).TrimEnd('\') + '\' }
    foreach ($ydir in $yasak) { if ($tam.StartsWith($ydir, [StringComparison]::OrdinalIgnoreCase)) { return $null } }
    return $tam
}

function Get-BeyinDarEnv {
    param([string]$Ad = '')
    $izin = New-Object System.Collections.Generic.HashSet[string]([StringComparer]::OrdinalIgnoreCase)
    foreach ($k in $script:CliEnvTemel) { [void]$izin.Add($k) }
    if ($script:CliEnvArac.ContainsKey($Ad)) { foreach ($k in $script:CliEnvArac[$Ad]) { [void]$izin.Add($k) } }
    $sonuc = @{}
    foreach ($k in $izin) { $d = [Environment]::GetEnvironmentVariable($k); if ($null -ne $d) { $sonuc[$k] = $d } }
    return $sonuc
}

function Invoke-BeyinCli {
    param([Parameter(Mandatory)][string]$Ad, [string[]]$Arguments = @(), [int]$TimeoutMs = 20000, [string]$Girdi = $null, [string]$Vault = '', [switch]$Test)
    $yol = Resolve-BeyinCli -Ad $Ad
    if (-not $yol) { return @{ Kod = -1; Out = ''; Err = "arac cozulemedi ya da guvenilmeyen konumda: $Ad"; ZamanAsimi = $false; Bulundu = $false } }
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $yol
    $q = { param($s) if ($s -match '[\s"]' -or $s -eq '') { '"' + ($s -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' } else { $s } }
    $psi.Arguments = (($Arguments | ForEach-Object { & $q ([string]$_) }) -join ' ')
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.RedirectStandardInput = ($null -ne $Girdi)
    $psi.EnvironmentVariables.Clear()
    $dar = Get-BeyinDarEnv -Ad ([IO.Path]::GetFileNameWithoutExtension($yol).ToLowerInvariant())
    foreach ($k in $dar.Keys) { $psi.EnvironmentVariables[$k] = [string]$dar[$k] }
    $pr = [Diagnostics.Process]::Start($psi)
    try {
        if ($null -ne $Girdi) { $b = (New-Object Text.UTF8Encoding $false).GetBytes($Girdi); $pr.StandardInput.BaseStream.Write($b, 0, $b.Length); $pr.StandardInput.Close() }
        $oT = $pr.StandardOutput.ReadToEndAsync(); $eT = $pr.StandardError.ReadToEndAsync()
        $zaman = $false
        if (-not $pr.WaitForExit($TimeoutMs)) { $zaman = $true; try { $pr.Kill() } catch { } }
        else { $pr.WaitForExit() }
        $o = ''; $e = ''
        try { if ($oT.Wait(2000)) { $o = $oT.Result } } catch { }
        try { if ($eT.Wait(2000)) { $e = $eT.Result } } catch { }
        # Cikti maskelenir (gizli-desenler.json bulunabiliyorsa); bulunamazsa ham donmez: fail-closed.
        $desenYol = $(if ($Vault) { Join-Path $Vault 'motor\hooks\gizli-desenler.json' } else { Join-Path $PSScriptRoot 'gizli-desenler.json' })
        $liste = $null
        try { $liste = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($desenYol).TrimStart([char]0xFEFF)) } catch { }
        if ($null -eq $liste -or $liste.Count -eq 0) { $o = '[cikti maskelenemedi]'; $e = '[cikti maskelenemedi]' }
        else {
            foreach ($d in $liste) {
                try { $o = [regex]::Replace($o, [string]$d.pattern, '[REDAKTE]', 'IgnoreCase, CultureInvariant', [TimeSpan]::FromSeconds(2)); $e = [regex]::Replace($e, [string]$d.pattern, '[REDAKTE]', 'IgnoreCase, CultureInvariant', [TimeSpan]::FromSeconds(2)) } catch { $o = '[maskeleme zaman asimi]'; $e = '' }
            }
        }
        return @{ Kod = $(if ($zaman) { -2 } else { $pr.ExitCode }); Out = $o; Err = $e; ZamanAsimi = $zaman; Bulundu = $true }
    } finally { $pr.Dispose() }
}
