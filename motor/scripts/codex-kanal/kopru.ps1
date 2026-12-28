. (Join-Path $PSScriptRoot 'sema.ps1')
function Get-KanalActiveCount($Context){
    $count=Get-KanalTeamCount $Context
    $states=@($Context.State,(Join-Path $Context.Vault 'motor/scripts/.state/codex-kanal'),(Join-Path $Context.Vault 'motor/scripts/.state/claude-kanal'))|Select-Object -Unique
    foreach($state in $states){$other=$Context.Clone();$other.State=$state;foreach($r in Get-KanalRecords $other){if(($r.Status -in @('queued','running') -or ($r.Backend -in @('app-server','claude-stream') -and $r.Status -in @('ready','completed','invalid-handoff','limit-waiting'))) -and (Test-KanalProcessIdentity $r.Pid $r.ProcessStart)){$count++}}}
    return $count
}
function Resolve-KanalLaunch($Context,[string]$Engine='codex') {
    if(-not (Resolve-KanalEngine $Engine)){throw 'Unknown engine; launch refused'}
    if($Engine -eq 'codex'){return Resolve-KanalCodex $Context}
    $node=Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $native=Get-Command ($Engine+'.exe') -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if($native){return @{command=$native.Source;args=@()}}
    $shim=Get-Command ($Engine+'.cmd') -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $relative=$(if($Engine -eq 'codex'){'node_modules/@openai/codex/bin/codex.js'}else{'node_modules/@anthropic-ai/claude-code/cli.js'})
    $cli=Join-Path (Split-Path $shim.Source -Parent) $relative
    if(-not (Test-Path -LiteralPath $cli -PathType Leaf)){throw 'Unsupported CLI shim layout; install/repair is an operator action'}
    return @{command=$node.Source;args=@($cli)}
}
function Open-KanalBridge($Context,[string]$Project,[string]$Role='', [switch]$Share) {
    if(-not (Test-Path -LiteralPath $Project -PathType Container)){throw 'Project directory does not exist'}
    New-Item -ItemType Directory -Force $Context.State | Out-Null
    $gate=Open-KanalLock (Join-Path $Context.State 'admission.lock')
    try{
        $cap=Get-KanalCapacity $Context
        $count=Get-KanalActiveCount $Context
        if($cap.onerilen -le $count){throw "capacity rejected: active=$count recommended=$($cap.onerilen)"}
        $roleInfo=Resolve-KanalRole $Context $Role
        $engine=$(if($Context.Engine){$Context.Engine}else{'codex'})
        $id='CK-'+[guid]::NewGuid().ToString('N');$directory=Join-Path $Context.State $id
        New-Item -ItemType Directory -Force $directory | Out-Null
        if(-not (Resolve-KanalEngine $engine)){throw 'Unknown engine; launch refused'}
        $record=[pscustomobject]@{Owner='beyin-codex-kanal-v1';Engine=$engine;Id=$id;OwnerSession=(Get-KanalOwnerSession);Backend='app-server';Project=(Resolve-Path -LiteralPath $Project).ProviderPath;Role=$roleInfo.Name;RoleModel=$roleInfo.Model;Sandbox=$roleInfo.Sandbox;RoleText=(Protect-KanalText $Context $roleInfo.Text);Status='queued';SessionId='';Turn=0;Created=[datetime]::UtcNow.ToString('o');Started='';Finished='';Pid=0;ProcessStart='';Prompt='';Answer='';Summary='';Error='';DurationSeconds=0;Background=$true;HandoffValid=$false;HandoffCheck='';Notification=''}
        if($Context.CardId){$record|Add-Member -NotePropertyName CardId -NotePropertyValue $Context.CardId -Force}
        Save-KanalRecord $Context $record
        $record|Add-Member -NotePropertyName WindowsSandbox -NotePropertyValue $(if($Context.WindowsSandbox){$Context.WindowsSandbox}else{'elevated'}) -Force
        if($engine -eq 'codex'){
            $models=Get-KanalModelProfile $Context
            $record|Add-Member -NotePropertyName CatalogModel -NotePropertyValue $roleInfo.Model -Force
            $record|Add-Member -NotePropertyName ReviewModel -NotePropertyValue $models.ReviewModel -Force
            if(-not $record.RoleModel){$record.RoleModel=$models.Model}
        }
        if($engine -eq 'claude'){$record.Backend='claude-stream';$record.RoleModel='';$record|Add-Member -NotePropertyName McpDiet -NotePropertyValue @{Enabled=@();Policy='strict-empty-config'} -Force}
        $record|Add-Member -NotePropertyName WriteScopes -NotePropertyValue @($Context.WriteScopes) -Force
        $record|Add-Member -NotePropertyName ExplicitWriteScopes -NotePropertyValue ([bool]@($Context.WriteScopes|Where-Object {$_}).Count) -Force
        Save-KanalRecord $Context $record
        $launch=$(if($Context.BridgeLaunch){$Context.BridgeLaunch}else{Resolve-KanalLaunch $Context $engine})
        if(-not $Context.BridgeLaunch -and $engine -eq 'codex'){Set-KanalCodexRecord $Context $record $launch;Save-KanalRecord $Context $record}
        if(-not $Context.BridgeLaunch -and $engine -eq 'codex'){$record|Add-Member -NotePropertyName Schema -NotePropertyValue (Get-KanalSchemaStatus $Context) -Force;if($record.Schema.Changed -or -not $record.Schema.Generated){$record|Add-Member -NotePropertyName Warnings -NotePropertyValue @($record.Schema.Notice) -Force};Save-KanalRecord $Context $record}
        $arguments=@($launch.args)
        $dietFile=''
        if(-not $Context.BridgeLaunch -and $engine -eq 'codex'){$profile=New-KanalMcpProfile $Context $record.Role $directory;$dietFile=$profile.Path;$record|Add-Member -NotePropertyName McpDiet -NotePropertyValue @{Enabled=$profile.Enabled;Disabled=$profile.Disabled} -Force;$arguments+=@('-c','approval_policy="on-request"','-c','approvals_reviewer="auto_review"');$arguments+=@($profile.Arguments);$arguments+=@('app-server','--listen','stdio://');Save-KanalRecord $Context $record}
        $paths=Get-BeyinPaths -Vault $Context.Vault
        $handoffDirectory=$(if($Context.BridgeLaunch){Join-Path $Context.State 'fixture-notifications'}else{$paths.Handoff})
        $checker='';$chef=Get-KanalChefRoot;if($chef -and (Test-Path (Join-Path $chef 'scripts/coordination-board.mjs'))){$checker=Join-Path $chef 'scripts/coordination-board.mjs'}
        $config=@{vault=$Context.Vault;state=$Context.State;id=$id;owner=$record.OwnerSession;command=$launch.command;args=$arguments;timeout=15000;share=[bool]$Share;handoffDirectory=$handoffDirectory;engine=$engine;readOnly=($record.Sandbox -eq 'read-only');tokenBudget=
            $(if($Context.TokenBudget){$Context.TokenBudget}else{[long](Get-BeyinAyar 'BEYIN_CODEX_JETON_BUTCE' '2000000')});pricesFile=(Join-Path $Context.Vault 'motor/scripts/fiyat.json');checker=$checker;dietFile=$dietFile}
        if($engine -eq 'codex'){
            $config.profiles=@(Get-KanalProfiles $Context);$config.autoProfileSwitch=[bool]$Context.AutoProfileSwitch
            if($Share -and $config.profiles.Count){throw 'Profile selection currently requires a private stdio channel'}
            foreach($selected in $config.profiles){
                $profileContext=$Context.Clone()
                if($selected.home){$profileContext.ConfigPath=Join-Path $selected.home 'config.toml'}
                $profileDirectory=Join-Path $directory ('profile-'+$selected.name)
                $profileDiet=New-KanalMcpProfile $profileContext $record.Role $profileDirectory
                $selected.arguments=@($profileDiet.Arguments)
            }
        }
        if($Context.SetupLockOptions){$config.setupLockOptions=$Context.SetupLockOptions}
        [IO.File]::WriteAllText((Join-Path $directory 'launch.json'),($config|ConvertTo-Json -Depth 12),(New-Object Text.UTF8Encoding $false))
        $code='& '+(Quote-KanalLiteral $Context.Entry)+' -Komut sunucu -Id '+(Quote-KanalLiteral $id)+' -Vault '+(Quote-KanalLiteral $Context.Vault)+' -EtatRacine '+(Quote-KanalLiteral $Context.State)
        $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
        $child=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -WindowStyle Hidden -WorkingDirectory $Context.Vault -ArgumentList @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-EncodedCommand',$encoded) -PassThru
        $record.Pid=$child.Id;$record.ProcessStart=$child.StartTime.ToUniversalTime().ToString('o');Save-KanalRecord $Context $record;$child.Dispose()
    }finally{$gate.Dispose()}
    $until=[datetime]::UtcNow.AddSeconds(95) # setup admission (60s) + RPC initialization
    do{[Threading.Thread]::Sleep(50);$record=Read-KanalRecord $Context $id;if($record.Status -in @('failed','closed')){throw ('Channel host failed during startup: '+$record.Error)}}while($record.Status -eq 'queued' -and [datetime]::UtcNow -lt $until)
    if($record.Status -eq 'queued'){try{Close-KanalWorker $Context $id|Out-Null}catch{};throw "Channel startup timeout; inspect owned worker $id"}
    return $record
}
function Resume-KanalBridge($Context,[string]$Id){
    $gate=Open-KanalLock (Join-Path $Context.State 'admission.lock')
    try{
        $r=Read-KanalRecord $Context $Id
        if($r.OwnerSession -cne (Get-KanalOwnerSession)){throw 'Channel owner session mismatch'}
        if($r.Status -eq 'closed'){
            if($r.CloseReason -ne 'idle'){throw 'Explicitly closed workers cannot auto-resume'}
            # The old host may still be shutting down; a closed record must never pass as a live worker.
            $until=[datetime]::UtcNow.AddSeconds(15)
            while(Test-KanalProcessIdentity $r.Pid $r.ProcessStart){if([datetime]::UtcNow -gt $until){throw 'Channel host is still closing; retry shortly'};[Threading.Thread]::Sleep(50)}
        }elseif(Test-KanalProcessIdentity $r.Pid $r.ProcessStart){return $r}
        if(-not $r.SessionId -or -not (Resolve-KanalBackend $r.Backend)){throw 'No owned resumable checkpoint'}
        $directory=Join-Path $Context.State $Id;$launch=Join-Path $directory 'launch.json'
        $config=[IO.File]::ReadAllText($launch)|ConvertFrom-Json
        if($config.owner -cne $r.OwnerSession -or $config.id -cne $Id -or $config.state -cne $Context.State){throw 'Checkpoint launch ownership mismatch'}
        $engine=Resolve-KanalEngine $r.Engine $config.engine
        if(-not $engine -or $engine -cne $config.engine){throw 'Unknown or mismatched checkpoint engine'}
        $cap=Get-KanalCapacity $Context;if($cap.onerilen -le (Get-KanalActiveCount $Context)){throw 'capacity rejected for checkpoint resume'}
        $r.Status='queued';$r.Error='';$r|Add-Member -NotePropertyName ResumeCheckpoint -NotePropertyValue $true -Force;Save-KanalRecord $Context $r
        $code='& '+(Quote-KanalLiteral $Context.Entry)+' -Komut sunucu -Id '+(Quote-KanalLiteral $Id)+' -Vault '+(Quote-KanalLiteral $Context.Vault)+' -EtatRacine '+(Quote-KanalLiteral $Context.State)
        $encoded=[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
        $child=Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -WindowStyle Hidden -WorkingDirectory $Context.Vault -ArgumentList @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-EncodedCommand',$encoded) -PassThru
        try{$r.Pid=$child.Id;$r.ProcessStart=$child.StartTime.ToUniversalTime().ToString('o');Save-KanalRecord $Context $r}finally{$child.Dispose()}
    }finally{$gate.Dispose()}
    $until=[datetime]::UtcNow.AddSeconds(95)
    do{[Threading.Thread]::Sleep(50);$r=Read-KanalRecord $Context $Id}while($r.Status -eq 'queued' -and [datetime]::UtcNow -lt $until)
    if($r.Status -ne 'ready'){throw ('Checkpoint resume failed: '+$r.Status+' '+$r.Error)}
    return $r
}
function Run-KanalBridgeHost($Context,[string]$Id) {
    $until=[datetime]::UtcNow.AddSeconds(15);$gate=$null
    while(-not $gate){try{$gate=Open-KanalLock (Join-Path $Context.State 'admission.lock')}catch{if([datetime]::UtcNow -gt $until){throw};[Threading.Thread]::Sleep(50)}}
    try{$r=Read-KanalRecord $Context $Id;if($r.Pid -ne $PID){throw 'Host PID mismatch'}}finally{$gate.Dispose()}
    $node=(Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $launch=Join-Path (Join-Path $Context.State $Id) 'launch.json'
    $code='$null=[Console]::In.ReadLine(); & '+(Quote-KanalLiteral $node)+' '+(Quote-KanalLiteral (Join-Path $PSScriptRoot 'host-service.mjs'))+' '+(Quote-KanalLiteral $launch)+'; exit $LASTEXITCODE'
    $process=Start-KanalPowerShell $code $r.Project -JobName ('Local\Beyin-'+$Id)
    try{
        Register-KanalProcess $Context $r $process
        $output=$process.StandardOutput.ReadToEndAsync();$errors=$process.StandardError.ReadToEndAsync();$process.StandardInput.Close()
        $process.WaitForExit() # This is the persistent host; each client probe has its own deadline.
    }finally{Close-KanalPowerShell $process}
}
function Get-KanalClaimScope($Record,[string]$Text) {
    $scope=[regex]::Match($Text,'(?ms)^Write scope:\s*(.*?)^Boundaries:').Groups[1].Value.Trim()
    $generic="Only changes explicitly requested in the user's words within the project. If no file changes are requested, read-only."
    if ($scope -eq $generic) { $scope='' }
    if ($Record.ExplicitWriteScopes) { $scope=@($Record.WriteScopes) -join "`n" }
    return $scope
}
function Get-KanalClaimKey($Record,[string]$Text) {
    $scope=Get-KanalClaimScope $Record $Text
    $project=([string]$Record.Project).Replace('\','/').TrimEnd('/').ToLowerInvariant()
    if ($scope) {
        $normalized=(@($scope -split '\r?\n' | ForEach-Object { $_.Trim().Replace('\','/').TrimEnd('/').ToLowerInvariant() } | Where-Object {$_} | Sort-Object -Unique)) -join "`n"
        return Get-KanalHash ($project+'|scope|'+$normalized)
    }
    return Get-KanalHash ($project+'|message|'+$Text.Replace("`r`n","`n").Trim())
}
function Send-KanalBridge($Context,[string]$Id,[string]$Method,[string]$Text='', [string]$RequestId='',[string]$Decision='', [switch]$Background) {
    $r=Read-KanalRecord $Context $Id
    if($r.OwnerSession -cne (Get-KanalOwnerSession)){throw 'Channel owner session mismatch'}
    if($r.Backend -notin @('app-server','claude-stream')){throw 'Worker does not use a persistent backend'}
    if(-not (Test-KanalProcessIdentity $r.Pid $r.ProcessStart)){throw 'Channel host disconnected'}
    $request=[guid]::NewGuid().ToString();$directory=Join-Path $Context.State $Id
    $file=Join-Path (Join-Path $directory 'commands') ($request+'.json')
    $message=@{owner=$r.OwnerSession;method=$Method;text=(Protect-KanalText $Context $Text);requestId=$RequestId;decision=$Decision}
    if($Method -eq 'sor'){
        $gate=Open-KanalLock (Join-Path $Context.State 'admission.lock')
        try{
            $key=Get-KanalClaimKey $r $Text
            if(@(Get-KanalRecords $Context|Where-Object {$_.Id -ne $Id -and $_.ClaimKey -eq $key -and $_.Status -in @('queued','running')}).Count){throw 'Task already claimed by another worker'}
            $claims=Join-Path $Context.State 'task-claims';New-Item -ItemType Directory -Force $claims|Out-Null
            $claimPath=Join-Path $claims ($key+'.json')
            if(Test-Path -LiteralPath $claimPath){$previous=[IO.File]::ReadAllText($claimPath)|ConvertFrom-Json;if($previous.Id -ne $Id){$claimOwner=Read-KanalRecord $Context $previous.Id;$done=Join-Path (Join-Path $Context.State $previous.Id) ('claim-done-'+$previous.Request);if(-not (Test-Path -LiteralPath $done) -and $claimOwner.Status -notin @('closed','failed','stalled','disconnected') -and (Test-KanalProcessIdentity $claimOwner.Pid $claimOwner.ProcessStart)){throw 'Task already claimed by another worker'}}}
            [IO.File]::WriteAllText($claimPath,(@{Id=$Id;Request=$request}|ConvertTo-Json -Compress),(New-Object Text.UTF8Encoding $false))
            # Claim identity is per request; unscoped follow-ups may continue the
            # same conversation without reusing its task key for admission.
            $message.claimKey=$key
            $message.taskKey=$(if (-not (Get-KanalClaimScope $r $Text) -and $r.TaskKey) { $r.TaskKey } else { $key })
            $message.claimRequest=$request
            $message.notifySession=(Get-KanalNotifySession)
        }finally{$gate.Dispose()}
    }
    $temp=$file+'.tmp';[IO.File]::WriteAllText($temp,($message|ConvertTo-Json -Depth 8),(New-Object Text.UTF8Encoding $false));[IO.File]::Move($temp,$file)
    if($Background){return Read-KanalRecord $Context $Id}
    $response=Join-Path (Join-Path $directory 'responses') ($request+'.json');$until=[datetime]::UtcNow.AddSeconds($Context.Timeout)
    $probe=[datetime]::UtcNow
    while(-not (Test-Path -LiteralPath $response)){
        if([datetime]::UtcNow -gt $until){throw "Channel response timeout; worker may still be running. Check: beyin codex durum $Id"}
        if([datetime]::UtcNow -ge $probe){
            # A dead host never answers; do not sit out the whole wait. Recheck the file after the probe.
            $probe=[datetime]::UtcNow.AddSeconds(1)
            if(-not (Test-KanalProcessIdentity $r.Pid $r.ProcessStart) -and -not (Test-Path -LiteralPath $response)){throw "Channel host exited before answering. Check: beyin codex durum $Id"}
        }
        [Threading.Thread]::Sleep(50)
    }
    $result=[IO.File]::ReadAllText($response)|ConvertFrom-Json
    [IO.File]::Delete($response)
    if(-not $result.ok){throw $result.error}
    return $result.result
}
