$repo=Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
. (Join-Path $repo 'motor/hooks/lib.ps1');. (Join-Path $PSScriptRoot 'core.ps1')
function New-KanalTestShim([string]$Dir,[string]$Body) {
 # Fake codex: --version probe, then JS body. Never a real Codex run.
 $src="const fs=require('fs'),args=process.argv.slice(2),sid='11111111-1111-4111-8111-111111111111';`n"+
  "if(args.includes('--version')){console.log('codex-cli 0.162.1');process.exit(0);}`nfs.readFileSync(0,'utf8');`n"+
  "const answer='Outcome: ok\nEvidence: fixture\nChanged scope: none\nRisks: none\nOpen questions: none\nNext verification: none';`n"+
  "const done=()=>{console.log(JSON.stringify({type:'item.completed',item:{type:'agent_message',text:answer}}));console.log(JSON.stringify({type:'turn.completed'}));};`n"+
  "console.log(JSON.stringify({type:'thread.started',thread_id:sid}));`n"+$Body
 [IO.File]::WriteAllText((Join-Path $Dir 'fake.js'),$src,(New-Object Text.UTF8Encoding $false))
 $shim=Join-Path $Dir 'codex.cmd';[IO.File]::WriteAllText($shim,"@echo off`r`nnode.exe `"%~dp0fake.js`" %*`r`n");return $shim
}
function New-KanalTestContext([string]$Dir,[string]$Shim) {
 $ctx=New-KanalContext $repo;$ctx.Codex=$Shim;$ctx.VersionTimeoutMs=15000;$ctx.State=Join-Path $Dir 'state'
 $ctx.ConfigPath=Join-Path $Dir 'config.toml';'[mcp_servers.node_repl]'|Set-Content $ctx.ConfigPath;return $ctx
}
Describe 'G11 progress-based turn timeout' {
 BeforeEach { Mock Get-KanalCapacity { @{onerilen=8} };Mock Get-KanalTeamCount {0};Mock Get-KanalDelivery { @{Status='yutuldu'} } }
 It 'does not cut a long job that keeps emitting events' {
  $work=Join-Path $TestDrive 'w1';New-Item -ItemType Directory $work|Out-Null
  $shim=New-KanalTestShim $work "let n=0;const t=setInterval(()=>{console.log(JSON.stringify({type:'item.started',item:{type:'reasoning'}}));if(++n>=6){clearInterval(t);done();}},1000);"
  $ctx=New-KanalTestContext $work $shim;$ctx.Timeout=3;$ctx.MaxTimeout=60
  $r=Submit-KanalTurn $ctx -Proje $work -Metin 'steady';$r.Status|Should Be 'completed'
  $r.DurationSeconds -gt 5|Should Be $true
 }
 It 'does not cut a job that is silent but keeps changing worktree files' {
  $work=Join-Path $TestDrive 'w2';New-Item -ItemType Directory $work|Out-Null;& git -C $work init -q 2>$null
  $shim=New-KanalTestShim $work "let n=0;const t=setInterval(()=>{fs.writeFileSync(process.cwd()+'/out'+n+'.txt','x');if(++n>=6){clearInterval(t);done();}},1000);"
  $ctx=New-KanalTestContext $work $shim;$ctx.Timeout=3;$ctx.MaxTimeout=60;$ctx.ProgressProbeSeconds=1
  $r=Submit-KanalTurn $ctx -Proje $work -Metin 'files';$r.Status|Should Be 'completed'
 }
 It 'times out an idle job and reports the worktree state' {
  $work=Join-Path $TestDrive 'w3';New-Item -ItemType Directory $work|Out-Null;& git -C $work init -q 2>$null
  Set-Content (Join-Path $work 'partial.txt') 'half done'
  $shim=New-KanalTestShim $work "setInterval(()=>{},1000);"
  $ctx=New-KanalTestContext $work $shim;$ctx.Timeout=3;$ctx.MaxTimeout=60;$ctx.ProgressProbeSeconds=1
  $r=Submit-KanalTurn $ctx -Proje $work -Metin 'idle';$r.Status|Should Be 'failed'
  $r.ErrorKind|Should Be 'timeout';$r.TimeoutKind|Should Be 'idle'
  $r.WorktreeState.Captured|Should Be $true;$r.WorktreeState.Status|Should Match 'partial.txt'
 }
 It 'enforces the hard ceiling even with steady progress' {
  $work=Join-Path $TestDrive 'w4';New-Item -ItemType Directory $work|Out-Null
  $shim=New-KanalTestShim $work "setInterval(()=>console.log(JSON.stringify({type:'item.started',item:{type:'reasoning'}})),500);"
  $ctx=New-KanalTestContext $work $shim;$ctx.Timeout=5;$ctx.MaxTimeout=3
  $r=Submit-KanalTurn $ctx -Proje $work -Metin 'ceiling';$r.Status|Should Be 'failed';$r.TimeoutKind|Should Be 'ceiling'
 }
}
Describe 'G16 classified errors, stale locks, recovery reason' {
 It 'classifies stderr/exception text into short kinds' {
  Get-KanalErrorClass 'You have hit your usage limit' | Should Be 'usage-limit'
  Get-KanalErrorClass 'Sandbox setup refresh had errors' | Should Be 'sandbox'
  Get-KanalErrorClass 'Channel busy: concurrent admission' | Should Be 'lock'
  Get-KanalErrorClass 'Codex turn timed out' | Should Be 'timeout'
  Get-KanalErrorClass 'Codex failed or returned an incomplete turn (exit 1)' | Should Be 'crash'
  Get-KanalErrorClass 'something odd' | Should Be 'unknown'
  Get-KanalErrorClass 'anything' 'preflight' | Should Be 'preflight'
 }
 It 'puts a short reason in Error and the trimmed stderr in ErrorDetail' {
  Mock Get-KanalCapacity { @{onerilen=8} };Mock Get-KanalTeamCount {0};Mock Get-KanalDelivery { @{Status='yutuldu'} }
  $work=Join-Path $TestDrive 'e1';New-Item -ItemType Directory $work|Out-Null
  $shim=New-KanalTestShim $work "console.error('You have hit your usage limit. '+'x'.repeat(6000)+' end-marker');process.exit(1);"
  $ctx=New-KanalTestContext $work $shim
  $r=Submit-KanalTurn $ctx -Proje $work -Metin 'limit'
  $r.Status|Should Be 'failed';$r.ErrorKind|Should Be 'usage-limit'
  $r.Error.Length -le 140|Should Be $true;$r.Error|Should Match '^usage-limit'
  $r.ErrorDetail|Should Match 'end-marker';$r.ErrorDetail.Length -le 4096|Should Be $true
 }
 It 'removes only zero-byte, old, unheld lock files' {
  $ctx=New-KanalContext $repo;$ctx.State=Join-Path $TestDrive 'locks';New-Item -ItemType Directory $ctx.State|Out-Null
  $old=Join-Path $ctx.State 'claim-old.lock';$held=Join-Path $ctx.State 'CK-held.lock';$young=Join-Path $ctx.State 'claim-young.lock';$data=Join-Path $ctx.State 'claim-data.lock'
  foreach($f in @($old,$held,$young,$data)){[IO.File]::WriteAllBytes($f,[byte[]]@())}
  [IO.File]::WriteAllText($data,'pid')
  foreach($f in @($old,$held,$data)){(Get-Item $f).LastWriteTimeUtc=[datetime]::UtcNow.AddHours(-3)}
  $h=[IO.File]::Open($held,'Open','ReadWrite','None')
  try{$removed=@(Remove-KanalStaleLocks $ctx 60)}finally{$h.Dispose()}
  $removed|Should Be 'claim-old.lock'
  Test-Path $old|Should Be $false;Test-Path $held|Should Be $true;Test-Path $young|Should Be $true;Test-Path $data|Should Be $true
 }
 It 'reports why status recovery is unavailable' {
  $ctx=New-KanalContext $TestDrive;$ctx.State=Join-Path $TestDrive 'rec';$ctx.RolloutRoot=Join-Path $TestDrive 'no-such-root'
  $sid='11111111-1111-4111-8111-111111111111'
  $r=[pscustomobject]@{Id=('CK-'+'8'*32);Owner='beyin-codex-kanal-v1';OwnerSession='x';SessionId=$sid;Project=[string]$TestDrive;Engine='codex';Status='failed';Answer='';Error='boom';ActiveTurn='22222222-2222-4222-8222-222222222222'}
  $x=Get-KanalRecoveredRecord $ctx $r;$x.Recovery.Status|Should Be 'unavailable';$x.Recovery.Reason|Should Match '^rollout-unreadable'
  $r2=[pscustomobject]@{Id=('CK-'+'9'*32);Owner='beyin-codex-kanal-v1';OwnerSession='x';SessionId=$sid;Project=[string]$TestDrive;Engine='codex';Status='failed';Answer='';Error='boom';ActiveTurn=''}
  (Get-KanalRecoveredRecord $ctx $r2).Recovery.Reason|Should Be 'no-persisted-turn-id'
 }
}
Describe 'G12 Windows consistency and preflight' {
 It 'strips CLIXML from stderr and normalizes CRLF' {
  $raw="#< CLIXML`r`n"+'<Objs Version="1.1.0.1" xmlns="http://schemas.microsoft.com/powershell/2004/04"><S S="Error">usage limit reached_x000D__x000A_</S><S S="Error">second &lt;line&gt;_x000D__x000A_</S></Objs>'
  $c=Clear-KanalStderr $raw
  $c|Should Not Match 'CLIXML';$c|Should Not Match '<Objs';$c|Should Match 'usage limit reached';$c|Should Match 'second <line>';$c|Should Not Match "`r"
  Get-KanalErrorClass $raw|Should Be 'usage-limit'
  (ConvertTo-KanalLf "a`r`nb`rc")|Should Be "a`nb`nc"
 }
 It 'fails preflight for an unavailable codex, a bad sandbox and a missing worktree' {
  $ctx=New-KanalContext $repo;$launch=@{command='x';args=@()}
  $ok=[pscustomobject]@{CodexLaunch=$launch;Sandbox='workspace-write';WindowsSandbox='elevated';Project=[string]$TestDrive}
  (Test-KanalPreflight $ctx $ok).Ok|Should Be $true
  $bad=[pscustomobject]@{CodexLaunch=$launch;Sandbox='';WindowsSandbox='elevated';Project=[string]$TestDrive}
  (Test-KanalPreflight $ctx $bad).Reason|Should Be 'sandbox-unreadable'
  $gone=[pscustomobject]@{CodexLaunch=$launch;Sandbox='workspace-write';WindowsSandbox='elevated';Project=(Join-Path $TestDrive 'absent')}
  (Test-KanalPreflight $ctx $gone).Reason|Should Be 'worktree-not-writable'
  Mock Resolve-KanalCodex { throw 'No version-validated Codex installation found' }
  $none=[pscustomobject]@{Sandbox='workspace-write';WindowsSandbox='elevated';Project=[string]$TestDrive}
  (Test-KanalPreflight $ctx $none).Reason|Should Be 'codex-unavailable'
 }
 It 'starts no worker when preflight fails and returns the reason' {
  Mock Invoke-KanalProcess { throw 'worker must not start' }
  Mock Resolve-KanalCodex { throw 'No version-validated Codex installation found' }
  $ctx=New-KanalContext $repo;$ctx.State=Join-Path $TestDrive 'pre';New-Item -ItemType Directory $ctx.State|Out-Null
  $r=[pscustomobject]@{Owner='beyin-codex-kanal-v1';Id=('CK-'+[guid]::NewGuid().ToString('N'));Project=[string]$TestDrive;Sandbox='workspace-write';Prompt='p';Answer='';Error='';Status='queued';Turn=1;Pid=0;ProcessStart='';Started='';Finished='';DurationSeconds=0;Background=$false}
  $out=Complete-KanalTurn $ctx $r
  Assert-MockCalled Invoke-KanalProcess -Times 0 -Exactly
  $out.Status|Should Be 'failed';$out.ErrorKind|Should Be 'preflight';$out.Error|Should Match '^preflight: Preflight failed: codex-unavailable'
  $out.Preflight.Ok|Should Be $false;$out.Preflight.Reason|Should Be 'codex-unavailable'
 }
}
Describe 'Review fixes: classification, git probes, preflight probe' {
 It 'classifies on the final message and stderr tail, usage-limit before timeout' {
  Get-KanalErrorClass "You have hit your usage limit`nMCP timeout" | Should Be 'usage-limit'
  Get-KanalErrorClass 'Cargo.lock updated; yarn.lock changed' | Should Be 'unknown'
  Get-KanalErrorClass 'fatal: Unable to create .git/index.lock: File exists' | Should Be 'lock'
  Get-KanalErrorClass 'HTTP 429 from upstream' | Should Be 'usage-limit'
  Get-KanalErrorClass 'processed 4290 items' | Should Be 'unknown'
 }
 It 'ignores earlier accumulated warnings when the final failure is a usage limit' {
  Mock Get-KanalCapacity { @{onerilen=8} };Mock Get-KanalTeamCount {0};Mock Get-KanalDelivery { @{Status='yutuldu'} }
  $work=Join-Path $TestDrive 'c1';New-Item -ItemType Directory $work|Out-Null
  $shim=New-KanalTestShim $work "console.log(JSON.stringify({type:'warning',message:'MCP server timed out starting'}));console.error('You have hit your usage limit');process.exit(1);"
  $r=Submit-KanalTurn (New-KanalTestContext $work $shim) -Proje $work -Metin 'x'
  $r.ErrorKind|Should Be 'usage-limit'
 }
 It 'signature sees non-ASCII names and files inside new directories' {
  $work=Join-Path $TestDrive 'sig';New-Item -ItemType Directory $work|Out-Null;& git -C $work init -q 2>$null
  $s0=Get-KanalWorktreeSignature $work
  $name=([string][char]0x00E7)+'al'+[char]0x0131+[char]0x015F+'ma.txt'
  [IO.File]::WriteAllText((Join-Path $work $name),'a')
  $s1=Get-KanalWorktreeSignature $work;$s1|Should Not Be $s0;$s1.Contains($name)|Should Be $true
  New-Item -ItemType Directory (Join-Path $work 'yeni')|Out-Null
  [IO.File]::WriteAllText((Join-Path $work 'yeni\ic.txt'),'a')
  (Get-KanalWorktreeSignature $work).Contains('yeni/ic.txt')|Should Be $true
 }
 It 'git probes do not take optional locks (index not rewritten)' {
  $work=Join-Path $TestDrive 'nl';New-Item -ItemType Directory $work|Out-Null;& git -C $work init -q 2>$null
  [IO.File]::WriteAllText((Join-Path $work 'a.txt'),'a');& git -C $work add a.txt 2>$null
  (Get-Item (Join-Path $work '.git\index')).LastWriteTimeUtc=[datetime]::UtcNow.AddDays(-1)
  (Get-Item (Join-Path $work 'a.txt')).LastWriteTimeUtc=[datetime]::UtcNow.AddMinutes(-5)
  $before=(Get-Item (Join-Path $work '.git\index')).LastWriteTimeUtc
  $null=Get-KanalWorktreeSignature $work;$null=Get-KanalWorktreeState $work
  (Get-Item (Join-Path $work '.git\index')).LastWriteTimeUtc|Should Be $before
 }
 It 'places the preflight probe in the git dir and leaves nothing behind' {
  $work=Join-Path $TestDrive 'pf';New-Item -ItemType Directory $work|Out-Null;& git -C $work init -q 2>$null
  Get-KanalProbeDirectory $work|Should Be (Join-Path $work '.git')
  $plain=Join-Path $TestDrive 'pf2';New-Item -ItemType Directory $plain|Out-Null
  Get-KanalProbeDirectory $plain|Should Not Be $plain
  $ctx=New-KanalContext $repo
  $rec=[pscustomobject]@{CodexLaunch=@{command='x';args=@()};Sandbox='workspace-write';WindowsSandbox='elevated';Project=$work}
  (Test-KanalPreflight $ctx $rec).Ok|Should Be $true
  @(Get-ChildItem $work -Force -Filter '.beyin-preflight-*').Count|Should Be 0
  @(Get-ChildItem (Join-Path $work '.git') -Force -Filter '.beyin-preflight-*').Count|Should Be 0
 }
 It 'stops the worker before taking the timeout snapshot' {
  $src=[IO.File]::ReadAllText((Join-Path $PSScriptRoot 'core.ps1'))
  $src.IndexOf('ChannelJob.Dispose()') | Should BeLessThan $src.IndexOf('(Get-KanalWorktreeState $Record.Project)')
 }
}
