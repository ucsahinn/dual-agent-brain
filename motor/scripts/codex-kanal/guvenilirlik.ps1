# Reliability helpers for the exec channel: error classification, CLIXML/CRLF
# cleanup, worktree state capture, stale lock cleanup and preflight. ASCII only.
function ConvertTo-KanalLf([string]$Text) {
    if ($null -eq $Text) { return '' }
    return $Text.Replace("`r`n", "`n").Replace("`r", "`n")
}
function Clear-KanalStderr([string]$Text) {
    # PowerShell serializes error streams as "#< CLIXML" + <Objs> XML when a
    # child runs non-interactively; keep only the human readable error text.
    $Text = ConvertTo-KanalLf $Text
    $marker = '#< CLIXML'
    $idx = $Text.IndexOf($marker, [StringComparison]::OrdinalIgnoreCase)
    if ($idx -lt 0 -or ($idx + $marker.Length) -gt $Text.Length) { return $Text }
    $before = $Text.Substring(0, $idx)
    $rest = $Text.Substring($idx + $marker.Length)
    # Several <Objs> blocks may follow (errors, then progress records).
    $parts = New-Object Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($rest, '(?s)<S S="Error">(.*?)</S>')) {
        $v = $m.Groups[1].Value.Replace('_x000D__x000A_', "`n").Replace('_x000A_', "`n").Replace('_x000D_', '')
        $parts.Add([Net.WebUtility]::HtmlDecode($v))
    }
    $after = [regex]::Replace($rest, '(?s)<Objs[\s>].*?</Objs>', '')
    return (($before + ($parts -join '') + $after)).Trim()
}
function Get-KanalErrorClass([string]$Text, [string]$Hint = '') {
    # Hint wins (set by the code that knows, e.g. timeout/preflight/lock).
    if ($Hint) { return $Hint }
    $t = (Clear-KanalStderr $Text).ToLowerInvariant()
    if ($t -match 'usage limit|rate limit|quota|too many requests|insufficient_quota|(?:http|status|code|error)[ :=]*429\b|\b429 too many') { return 'usage-limit' }
    if ($t -match 'timed out|timeout') { return 'timeout' }
    if ($t -match 'channel busy|being used by another process|index\.lock|another (?:git )?(?:operation|process)[^\n]*(?:in progress|running)|lock contention') { return 'lock' }
    if ($t -match 'sandbox|setup refresh had errors|access is denied|permission denied') { return 'sandbox' }
    if ($t -match 'preflight') { return 'preflight' }
    if ($t -match 'incomplete turn|crash|exception|panic|fatal|exit \d+|interrupted|signal') { return 'crash' }
    return 'unknown'
}
function Format-KanalErrorSummary([string]$Kind, [string]$Message) {
    $m = (ConvertTo-KanalLf $Message).Split("`n")[0].Trim()
    if ($m.Length -gt 120) { $m = $m.Substring(0, 120) }
    if ($m) { return "${Kind}: $m" }
    return $Kind
}
function Invoke-KanalGit([string]$Directory, [string[]]$Arguments) {
    $git = Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $git) { return $null }
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $git.Source
    $info.EnvironmentVariables['GIT_OPTIONAL_LOCKS'] = '0'
    $info.Arguments = (@('--no-optional-locks', '-C', ('"' + $Directory + '"')) + $Arguments) -join ' '
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = New-Object Text.UTF8Encoding $false
    $p = New-Object Diagnostics.Process; $p.StartInfo = $info
    try {
        [void]$p.Start()
        $out = $p.StandardOutput.ReadToEndAsync(); $null = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit(10000)) { try { $p.Kill() } catch {}; return $null }
        if ($p.ExitCode -ne 0) { return $null }
        return (ConvertTo-KanalLf $out.Result)
    } catch { return $null } finally { $p.Dispose() }
}
function Get-KanalWorktreeState([string]$Directory) {
    # Never throws; a failed capture is reported, not hidden.
    $state = @{ Captured = $false; Directory = $Directory; Status = ''; DiffStat = ''; Reason = '' }
    try {
        if (-not (Test-Path -LiteralPath $Directory -PathType Container)) { $state.Reason = 'directory-missing'; return $state }
        $status = Invoke-KanalGit $Directory @('status', '--porcelain')
        if ($null -eq $status) { $state.Reason = 'git-unavailable-or-not-a-repository'; return $state }
        $stat = Invoke-KanalGit $Directory @('diff', '--stat', 'HEAD')
        $state.Status = $(if ($status.Length -gt 4096) { $status.Substring(0, 4096) } else { $status.TrimEnd() })
        $state.DiffStat = $(if ($null -eq $stat) { '' } elseif ($stat.Length -gt 4096) { $stat.Substring(0, 4096) } else { $stat.TrimEnd() })
        $state.Captured = $true
    } catch { $state.Reason = 'capture-failed' }
    return $state
}
function Get-KanalFileSystemSignature([string]$Directory) {
    # Fallback for non-git directories: bounded count + newest mtime + total size.
    try {
        $count = 0; $ticks = [long]0; $bytes = [long]0
        foreach ($f in (Get-ChildItem -LiteralPath $Directory -Recurse -File -Force -ErrorAction SilentlyContinue | Select-Object -First 5000)) {
            $count++; $bytes += $f.Length
            if ($f.LastWriteTimeUtc.Ticks -gt $ticks) { $ticks = $f.LastWriteTimeUtc.Ticks }
        }
        return "fs:$count;$ticks;$bytes"
    } catch { return '' }
}
function Get-KanalWorktreeSignature([string]$Directory) {
    # Cheap file-activity fingerprint: porcelain list + mtimes of changed files.
    $status = Invoke-KanalGit $Directory @('status', '--porcelain', '-z', '--untracked-files=all')
    if ($null -eq $status) { return (Get-KanalFileSystemSignature $Directory) }
    $sig = New-Object Text.StringBuilder
    [void]$sig.Append($status)
    $entries = $status.Split([char]0); $count = 0
    for ($i = 0; $i -lt $entries.Count -and $count -lt 200; $i++) {
        $e = $entries[$i]
        if ($e.Length -le 3) { continue }
        if ($e[0] -eq 'R' -or $e[0] -eq 'C' -or $e[1] -eq 'R' -or $e[1] -eq 'C') { $i++ }  # next entry is the origin path
        $count++
        $f = Join-Path $Directory $e.Substring(3)
        # A file can vanish between status and stat; skip it rather than fail the probe.
        try { if (Test-Path -LiteralPath $f -PathType Leaf) { [void]$sig.Append((Get-Item -LiteralPath $f -ErrorAction Stop).LastWriteTimeUtc.Ticks) } } catch { }
    }
    return $sig.ToString()
}
function Remove-KanalStaleLocks($Context, [int]$MinAgeMinutes = 60) {
    # A zero-byte *.lock is only a marker; liveness is the OS handle. Exclusive
    # open succeeds only when no owner holds it, so a live owner is never touched.
    $removed = @()
    if (-not (Test-Path -LiteralPath $Context.State -PathType Container)) { return $removed }
    foreach ($f in @(Get-ChildItem -LiteralPath $Context.State -Filter '*.lock' -File -ErrorAction SilentlyContinue)) {
        if ($f.Name -eq 'admission.lock' -or $f.Length -ne 0) { continue }
        if (([datetime]::UtcNow - $f.LastWriteTimeUtc).TotalMinutes -lt $MinAgeMinutes) { continue }
        $h = $null
        try {
            $h = [IO.File]::Open($f.FullName, 'Open', 'ReadWrite', 'None')
            $h.Dispose(); $h = $null
            [IO.File]::Delete($f.FullName); $removed += $f.Name
        } catch { } finally { if ($h) { $h.Dispose() } }
    }
    return $removed
}
function Get-KanalProbeDirectory([string]$Project) {
    # Keep write probes out of the worktree: use the git dir, else system temp on the same volume.
    $dot = Join-Path $Project '.git'
    if (Test-Path -LiteralPath $dot -PathType Container) { return $dot }
    if (Test-Path -LiteralPath $dot -PathType Leaf) {
        $m = [regex]::Match(([IO.File]::ReadAllText($dot)), '(?m)^gitdir:\s*(.+?)\s*$')
        if ($m.Success) {
            $g = $m.Groups[1].Value; if (-not [IO.Path]::IsPathRooted($g)) { $g = Join-Path $Project $g }
            if (Test-Path -LiteralPath $g -PathType Container) { return $g }
        }
    }
    $tmp = [IO.Path]::GetTempPath()
    if ([IO.Path]::GetPathRoot($tmp) -eq [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Project))) { return $tmp }
    return $Project
}
function Test-KanalPreflight($Context, $Record) {
    # No worker may start when this fails; Reason is a stable short code.
    $fail = { param($reason, $detail) return @{ Ok = $false; Reason = $reason; Detail = [string]$detail } }
    try {
        if ($Record.CodexLaunch) { $null = $Record.CodexLaunch } else { $null = Resolve-KanalCodex $Context }
    } catch { return (& $fail 'codex-unavailable' $_.Exception.Message) }
    $sandbox = [string]$Record.Sandbox
    if ($sandbox -cnotin @('read-only', 'workspace-write', 'danger-full-access')) { return (& $fail 'sandbox-unreadable' "sandbox mode '$sandbox' is not readable or unknown") }
    $win = $(if ($Record.WindowsSandbox) { [string]$Record.WindowsSandbox } else { 'elevated' })
    if ($win -cnotin @('elevated', 'unelevated')) { return (& $fail 'sandbox-unreadable' "windows sandbox profile '$win' is invalid") }
    $project = [string]$Record.Project
    if (-not $project -or -not (Test-Path -LiteralPath $project -PathType Container)) { return (& $fail 'worktree-not-writable' 'project directory is missing') }
    if ($sandbox -ne 'read-only') {
        $probe = $null
        try {
            # Probe the real worktree: the git dir or temp can be writable while the worktree is not.
            $probe = Join-Path $project ('.beyin-preflight-' + [guid]::NewGuid().ToString('N') + '.tmp')
            [IO.File]::WriteAllText($probe, 'x')
        }
        catch { return (& $fail 'worktree-not-writable' $_.Exception.Message) }
        finally { if ($probe -and (Test-Path -LiteralPath $probe)) { try { [IO.File]::Delete($probe) } catch {} } }
    }
    return @{ Ok = $true; Reason = ''; Detail = '' }
}
