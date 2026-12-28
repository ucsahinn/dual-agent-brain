import fs from 'node:fs';import path from 'node:path';import {fileURLToPath} from 'node:url';import {randomUUID,createHash} from 'node:crypto';
import {AppServerRpc} from './protocol.mjs';
import {startShared,launchTui} from './sharing.mjs';
import {Supervisor,Ledger} from './supervisor.mjs';
import {ClaudeRpc} from '../claude-kanal/stream.mjs';
import {approvalPolicy,briefWriteScopes,channelBudget,channelEngine,channelBackend,workerExit,detectLimit,LimitQueue,handoffSchema,toHandoff} from './policy.mjs';
import {spawnSync} from 'node:child_process';
import {acquireSetupLock} from './setup-lock.mjs';
import {persistChannelEvidence} from '../channel-evidence.mjs';
import {appendCardEvidence} from './card-evidence.mjs';

// 1.10.7: profil degisiminde onceki cevabin TAMAMI yeni thread'e tasinmaz; kisa Summary ya da
// 2 KB'ye kirpilmis handoff tasinir (tasma tam metni modele tekrar okutuyordu).
export function profileCarryText(record,limit=2048){
  const kaynak=String((record&&(record.Summary||record.Answer))||'').trim();
  if(!kaynak)return 'No completed handoff yet.';
  if(kaynak.length<=limit)return kaynak;
  const not='\n[... kirpildi: tam cevap kanal kaydinda]';
  return kaynak.slice(0,limit-not.length)+not;
}
export function redact(value,secrets=[]){
 if(typeof value!=='string')return JSON.stringify(sanitize(value,secrets));
 let text=value;
 for(const secret of secrets)if(secret)text=text.split(secret).join('[REDACTED]');
 return text.replace(/sk-ant-[A-Za-z0-9_-]{16,}|sk-[A-Za-z0-9_-]{24,}|gh[pousr]_[A-Za-z0-9]{24,}|github_pat_[A-Za-z0-9_]{24,}|xox[baprs]-[A-Za-z0-9-]{10,}|eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g,'[REDACTED]')
 .replace(/-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----/g,'[REDACTED]')
 .replace(/((?:authorization|cookie)\s*:\s*)[^\r\n]+/gi,'$1[REDACTED]')
 .replace(/((?:password|passwd|secret|token|api[_-]?key)\s*[:=]\s*)(["'])(.*?)\2/gi,'$1$2[REDACTED]$2')
 .replace(/((?:password|passwd|secret|token|api[_-]?key|authorization|CLAUDE_CODE_MESSAGING_TOKEN)\s*["']?\s*[:=]\s*["']?)([^\s,"'{}]+)/gi,'$1[REDACTED]');
}
export function sanitize(value,secrets=[]){
 if(typeof value==='string')return redact(value,secrets);
 if(Array.isArray(value))return value.map(v=>sanitize(v,secrets));
 if(value&&typeof value==='object')return Object.fromEntries(Object.entries(value).map(([key,v])=>[key,/^(?:token|secret|password|passwd|authorization|cookie|api_key|apiKey|privateKey|connectionString|CLAUDE_CODE_MESSAGING_TOKEN)$/i.test(key)?'[REDACTED]':sanitize(v,secrets)]));
 return value;
}
export function atomicJson(file,value,secrets=[],io=fs){
 const tmp=file+'.'+randomUUID()+'.tmp';io.writeFileSync(tmp,JSON.stringify(sanitize(value,secrets)),{encoding:'utf8',mode:0o600});
 try{for(let attempt=0;;attempt++){
  try{io.renameSync(tmp,file);return;}catch(e){if(!['EPERM','EACCES','EBUSY'].includes(e.code)||attempt>=19)throw e;Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,25);}
 }}catch(e){try{io.unlinkSync(tmp);}catch{}throw e;}
}
const labels=['Outcome','Evidence','Changed scope','Risks','Open questions','Next verification'];
const modelNotFound=value=>/model_not_found|modelnotfound|model is not supported when using Codex with a ChatGPT account/i.test(typeof value==='string'?value:JSON.stringify(value));
export function validHandoff(text){
 text=text.replace(/\r\n/g,'\n');
 const matches=[...text.matchAll(new RegExp('^[ \\t]*(?:#{1,6}[ \\t]+)?(?:\\*\\*)?('+labels.join('|')+')(?:\\*\\*)?[ \\t]*:[ \\t]*(?:\\*\\*)?(.*)$','gm'))];
 if(matches.length!==labels.length)return false;
 for(let i=0;i<labels.length;i++){if(matches[i][1]!==labels[i])return false;const end=i+1<labels.length?matches[i+1].index:text.length;const body=matches[i][2]+text.slice(matches[i].index+matches[i][0].length,end);if(!body.trim())return false;}
 return true;
}
export class ChannelHost {
 constructor(config){
  if(!/^CK-[a-f0-9]{32}$/.test(config.id))throw new Error('Invalid channel id');
  this.cfg=config;this.file=path.join(config.state,config.id+'.json');this.directory=path.join(config.state,config.id);
  this.record=JSON.parse(fs.readFileSync(this.file,'utf8').replace(/^\uFEFF/,''));
  if(this.record.Owner!=='beyin-codex-kanal-v1'||this.record.OwnerSession!==config.owner)throw new Error('Channel owner mismatch');
  this.record.Engine=this.record.EngineStatus==='unknown'?null:channelEngine(this.record.Engine,config.engine??'codex');
  if(config.engine&&this.record.Engine!==config.engine)this.record.Engine=null;
  this.record.Backend=this.record.BackendStatus==='unknown'?null:channelBackend(Object.hasOwn(this.record,'Backend')?this.record.Backend:(this.record.Engine==='claude'?'claude-stream':'app-server'));
  if(!this.record.Engine)this.record.EngineStatus='unknown';if(!this.record.Backend)this.record.BackendStatus='unknown';
  fs.mkdirSync(path.join(this.directory,'commands'),{recursive:true});fs.mkdirSync(path.join(this.directory,'responses'),{recursive:true});
  this.approvals=new Map();this.active=null;this.stopping=false;this.lastEvent=Date.now();
  this.secretValues=[];
  this.supervisor=new Supervisor(config.supervisor);this.ledger=new Ledger(path.join(this.directory,'ledger.json'));this.idleSince=Date.now();
  this.limitQueue=new LimitQueue(this.record.LimitQueue);this.turnQueue=Promise.resolve();this.autoResuming=false;
  this.prices={};if(config.pricesFile){try{this.prices=JSON.parse(fs.readFileSync(config.pricesFile,'utf8').replace(/^\uFEFF/,''));}catch{}}
 }
 warning(message){this.record.Warnings=[...(this.record.Warnings||[]),redact(message,this.secretValues).slice(-8192)].slice(-100);}
 detachTurn(error,status){
  const active=this.active;this.active=null;this.record.ActiveTurn='';
  if(!active)return;
  clearTimeout(active.timer);
  if(active.id&&this.record.Engine==='codex'){this.lateTurn=active;this.record.PendingTurn={Id:active.id,Turn:this.record.Turn,Attempt:this.record.Attempts};}
  if(status)active.resolve({...this.record,Status:status,setupFailure:false});else active.reject(error);
 }
 budget(){return channelBudget(this.record.Usage,this.cfg.tokenBudget||2000000,this.record.RoleModel||'',this.prices,this.record.BillingMode||'unknown',this.record.RateLimits);}
 checkpoint(text){
  if(text!==undefined)fs.writeFileSync(path.join(this.directory,'plan.md'),redact(text,this.secretValues),{mode:0o600});
  fs.writeFileSync(path.join(this.directory,'notes.md'),redact(this.record.Answer||this.record.Summary||'No completed handoff yet.',this.secretValues),{mode:0o600});
  atomicJson(path.join(this.directory,'checkpoint.json'),{threadId:this.record.SessionId,turn:this.record.Turn,status:this.record.Status,engine:this.record.Engine,backend:this.record.Backend,at:new Date().toISOString()},this.secretValues);
 }
 async discover(){
  if(this.record.Engine!=='codex'){this.record.BillingMode='unknown';return;}
  const models=[];let cursor=null;const seen=new Set();
  try{do{
   const page=await this.rpc.call('model/list',{...(cursor?{cursor}:{}),limit:100});
   for(const m of page.data||[])if(typeof m.model==='string'&&/^[A-Za-z0-9._:-]+$/.test(m.model))models.push({model:m.model,isDefault:m.isDefault===true});
   cursor=page.nextCursor;if(cursor&&seen.has(cursor))throw new Error('Repeated model cursor');if(cursor)seen.add(cursor);
   if(seen.size>20)throw new Error('Model list exceeded page limit');
  }while(cursor);
   this.record.ModelList=models;this.record.ModelListStatus='available';
  }catch{this.record.ModelList=[];this.record.ModelListStatus='unavailable';this.warning('model/list unavailable; using configured catalog then review_model');}
  const requested=this.record.RequestedModel??this.record.RoleModel;this.record.RequestedModel=requested||'';
  const available=this.record.ModelList.map(m=>m.model);
  const selected=[requested,this.record.CatalogModel,this.record.ReviewModel].find(m=>m&&available.includes(m))||this.record.ModelList.find(m=>m.isDefault)?.model||available[0];
  this.record.RoleModel=selected||this.record.CatalogModel||this.record.ReviewModel||requested||'';
  this.record.ModelSelection={requested:requested||'',selected:this.record.RoleModel,source:selected?'model/list':'configured-fallback'};
  try{const result=await this.rpc.call('account/read',{});this.record.BillingMode=result.account?.type==='chatgpt'?'subscription':result.account?.type==='apiKey'?'api':'unknown';}catch{this.record.BillingMode='unknown';}
 }
 async rotateProfile(){
  if(!this.cfg.autoProfileSwitch||this.record.Engine!=='codex'||this.cfg.share)return false;
  const index=(this.record.ProfileIndex||0)+1,profile=this.cfg.profiles?.[index];if(!profile)return false;
  const previous=this.cfg.profiles?.[this.record.ProfileIndex||0];
  const oldHome=path.resolve(previous?.home||process.env.CODEX_HOME||path.join(process.env.USERPROFILE||process.env.HOME||'.','.codex'));
  const newHome=path.resolve(profile.home||process.env.CODEX_HOME||path.join(process.env.USERPROFILE||process.env.HOME||'.','.codex'));
  const changedHome=process.platform==='win32'?oldHome.toLowerCase()!==newHome.toLowerCase():oldHome!==newHome;
  this.restarting=true;
  try{
   await this.rpc.close();this.record.ProfileIndex=index;this.record.ProfileName=profile.name;
   this.record.ProfileSwitch={name:profile.name,sessionPolicy:changedHome?'fresh-home':'resume',previousThread:this.record.SessionId};
   if(changedHome){this.record.PreviousSessions=[...(this.record.PreviousSessions||[]),this.record.SessionId];this.record.SessionId='';this.record.ProfileCarry=true;}
   await this.start();this.event('profile-switched',{name:profile.name});return true;
  }
  finally{this.restarting=false;}
 }
 rememberSecret(value){if(value&&!this.secretValues.includes(value))this.secretValues.push(value);}
 async enterSetup(){
  if(this.cfg.engine==='claude')return;
  if(this.setupLease)return;
  this.setupLease=await (this.cfg.acquireSetup||acquireSetupLock)(this.cfg.setupLockOptions);
  this.record.SetupLock={Name:'Local\\Beyin-codex-setup',AcquiredAt:new Date().toISOString(),MaxHoldSeconds:60};this.save();
  this.setupTimer=setTimeout(()=>this.leaveSetup('deadline'),60000);this.setupTimer.unref();
 }
 leaveSetup(reason){
  if(!this.setupLease)return;this.setupLease.release();this.setupLease=null;clearTimeout(this.setupTimer);
  this.record.SetupLock.ReleasedAt=new Date().toISOString();this.record.SetupLock.ReleaseReason=reason;this.save();
 }
 save(){
  if(['failed','closed','stalled','disconnected','interrupted'].includes(this.record.Status)&&this.record.ActiveTurn){
   this.record.PendingTurn??={Id:this.record.ActiveTurn,Turn:this.record.Turn,Attempt:this.record.Attempts};this.record.ActiveTurn='';
  }
  this.record.LastEvent=new Date(this.lastEvent).toISOString();atomicJson(this.file,this.record,this.secretValues);
  // Old launch plans predate vault; infer it only from the canonical state layout.
  const vault=this.cfg.vault||(/[/\\]motor[/\\]scripts[/\\]\.state[/\\](codex|claude)-kanal$/i.test(this.cfg.state)?path.resolve(this.cfg.state,'../../../..'):null);
  const key=JSON.stringify([this.record.SessionId,this.record.Turn,this.record.Status]);
  if(vault&&this.record.SessionId&&this.evidenceKey!==key){
   try{persistChannelEvidence({vault,engine:this.record.Engine,id:this.record.Id});this.evidenceKey=key;delete this.record.EvidenceError;}
   catch{this.record.EvidenceError='Common history/report persistence failed; retry on the next transition';atomicJson(this.file,this.record,this.secretValues);}
  }
 }
 event(type,detail={}){
  this.lastEvent=Date.now();fs.appendFileSync(path.join(this.directory,'events.jsonl'),redact({at:new Date().toISOString(),type,...detail},this.secretValues)+'\n',{mode:0o600});this.save();
 }
 async start(){
  if(!this.record.Engine||!this.record.Backend){this.record.Status='unknown';this.record.Error='Unknown engine/backend; launch refused';this.save();throw new Error(this.record.Error);}
  delete this.record.WorkerExit;
  await this.enterSetup();
  try{
  if(this.cfg.engine!=='claude'){
   this.record.WindowsSandbox??=this.cfg.windowsSandbox||'elevated';
   if(!['elevated','unelevated'].includes(this.record.WindowsSandbox))throw new Error('Invalid Windows sandbox profile');
   // Override is scoped to this owned backend; sandbox/approvals stay intact.
   const args=[...this.cfg.args];for(let i=args.length-2;i>=0;i--)if(args[i]==='-c'&&/^windows\.sandbox=/.test(args[i+1]))args.splice(i,2);
   const index=args.indexOf('app-server');args.splice(index<0?args.length:index,0,'-c','windows.sandbox="'+this.record.WindowsSandbox+'"');this.cfg.args=args;
  }
  if(this.cfg.share){this.shared=await startShared({...this.cfg,cwd:this.record.Project});this.rememberSecret(this.shared.token);this.rpc=this.shared.rpc;this.record.RemoteEndpoint=this.shared.url;}
  else if(this.cfg.engine==='claude')this.rpc=new ClaudeRpc({...this.cfg,cwd:this.record.Project,sessionId:this.record.SessionId});
  else {
   const profile=this.cfg.profiles?.[this.record.ProfileIndex||0];
   const args=[...this.cfg.args];
   if(profile?.arguments){for(let i=args.length-2;i>=0;i--)if(args[i]==='-c'&&/^mcp_servers\./.test(args[i+1]))args.splice(i,2);}
   const at=args.indexOf('app-server');args.splice(at<0?args.length:at,0,...(profile?.profile?['--profile',profile.profile]:[]),...(profile?.arguments||[]));
   const childEnv={...process.env,...(profile?.home?{CODEX_HOME:profile.home}:{})};
   this.rpc=new AppServerRpc({command:this.cfg.command,args,cwd:this.record.Project,env:childEnv,timeout:this.cfg.timeout||15000});
   if(profile)this.record.ProfileName=profile.name;
  }
  this.rpc.on('notification',m=>this.notification(m));
  this.rpc.on('protocolWarning',message=>{this.warning(message);this.event('protocol-warning',{message});});
  this.rpc.on('request',m=>this.approval(m));
  this.rpc.on('closed',detail=>{
   if(this.restarting)return;
   const resolved=!this.active&&!this.record.PendingTurn&&['completed','invalid-handoff'].includes(this.record.Status);
   this.record.WorkerExit=workerExit(detail?.code,detail?.signal,this.record.Engine);
   this.record.ConnectionClosure={Source:detail?.source||'backend-close',Code:detail?.code??null,Signal:detail?.signal??null,Pid:this.rpc.process?.pid??null};
   this.detachTurn(new Error('App-server exited'));
   if(!this.stopping){
    if(!resolved)this.record.Status=this.record.WorkerExit.kind==='signal'?'interrupted':'disconnected';
    this.checkpoint();this.event(resolved?'backend-closed':'disconnected',this.record.ConnectionClosure);
   }
  });
  await this.rpc.initialize();
  await this.discover();
  if(this.cfg.engine==='claude'&&this.rpc.model)this.record.RoleModel=this.rpc.model;
  const result=await this.rpc.call(this.record.SessionId?'thread/resume':'thread/start',{
   ...(this.record.SessionId?{threadId:this.record.SessionId}:{}),cwd:this.record.Project,sandbox:this.record.Sandbox||'workspace-write',approvalPolicy:'on-request',
   ...(this.record.RoleModel?{model:this.record.RoleModel}:{})
  });
  if(!result.thread?.id)throw new Error('App-server omitted thread id');
  this.record.SessionId=result.thread.id;this.record.Status='ready';this.checkpoint();this.ledger.add('ready','ready',this.record.Turn);this.event('ready');return this.record;
  }catch(error){this.leaveSetup('startup-failed');throw error;}
 }
 approval(message){
  const policy=this.record.Sandbox==='read-only'?{decision:'pending',reason:'read-only-role'}:approvalPolicy(message,this.record.WriteScopes||[],this.record.Project);
  if(policy.decision==='accept'){this.rpc.respond(message.id,{decision:'accept'});this.record.ApprovalDecisions=[...(this.record.ApprovalDecisions||[]),{id:message.id,decision:'accept',reason:policy.reason,at:new Date().toISOString()}].slice(-500);this.event('approval-decision',{requestId:message.id,decision:'accept',source:policy.reason});return;}
  this.approvals.set(message.id,message);this.record.PendingApprovals=[...this.approvals.values()].map(a=>({id:a.id,method:a.method,command:redact(a.params?.command||'',this.secretValues),cwd:a.params?.cwd||''}));this.event('approval-pending',{requestId:message.id,method:message.method});
  try{this.notify('approval-pending','-'+String(message.id).replace(/[^\w-]/g,'').slice(0,64));}catch{this.warning('Approval notice could not be written');}
 }
 notification(message){
  const p=message.params||{};
  if(p.threadId&&p.threadId!==this.record.SessionId)return;
  const turnId=p.turnId||p.turn?.id;
  // Reconcile only the same attempt. Never let an old turn overwrite a newer one.
  const late=!this.active&&this.lateTurn&&this.record.PendingTurn?.Turn===this.record.Turn&&this.record.PendingTurn?.Attempt===this.record.Attempts&&turnId===this.lateTurn.id;
  if(late)this.active=this.lateTurn;
  if(this.active?.id&&turnId&&turnId!==this.active.id)return;
  if(['item/started','item/completed','item.started','item.completed'].includes(message.method)&&['commandExecution','command_execution','agentMessage','agent_message'].includes(p.item?.type))this.leaveSetup('first-command-or-agent');
  const isItem=['item/completed','item.completed'].includes(message.method),exitCode=p.item?.exitCode??p.item?.exit_code;
  const toolFailed=isItem&&(p.item?.status==='failed'||(exitCode!=null&&exitCode!==0));
  const diagnostic=/error|warn/i.test(message.method)||toolFailed?redact(JSON.stringify(p),this.secretValues).slice(-8192):'';
  if(message.method!=='turn/completed'||!this.active)this.event(message.method,{turnId:p.turnId||p.turn?.id||'',...(diagnostic?{message:diagnostic}:{})});
  if(diagnostic){this.warning(diagnostic);if(this.active&&/setup refresh had errors/i.test(diagnostic)){this.active.setupFailure=true;this.attemptSetupFailure=true;}this.save();}
  if(/error|warn/i.test(message.method)&&modelNotFound(p))this.attemptModelMissing=true;
  this.supervisor.reset();
  if(message.method==='thread/modelUpdated'&&typeof p.model==='string'){this.record.RoleModel=p.model;this.save();}
  if(message.method==='turn/started'&&this.active){this.active.id=p.turn.id;this.record.ActiveTurn=p.turn.id;this.save();}
  if(isItem&&['agentMessage','agent_message'].includes(p.item?.type)&&this.active)this.active.answer=p.item.text||'';
  if(isItem&&this.active){
   const item=p.item||{};
   if(['commandExecution','command_execution'].includes(item.type)&&toolFailed&&/setup refresh had errors/i.test(item.aggregatedOutput??item.aggregated_output??'')){this.active.setupFailure=true;this.active.setupToolFailure=true;}
   if(item.type==='mcpToolCall'&&item.status==='failed'&&/setup refresh had errors/.test(JSON.stringify(item.error||{})))this.active.setupFailure=true;
   if((['commandExecution','command_execution'].includes(item.type)&&exitCode===0)||['fileChange','file_change'].includes(item.type)){this.active.successfulItems++;this.attemptEffects=this.active.successfulItems;}
  }
  if(message.method==='thread/tokenUsage/updated'){
   const totals=p.tokenUsage?.total||{};this.record.UsageByThread??={};const previous=this.record.UsageByThread[this.record.SessionId]||{};this.record.Usage??={};
   for(const key of ['inputTokens','outputTokens','cachedInputTokens']){const value=Math.max(0,Number(totals[key])||0);this.record.Usage[key]=(this.record.Usage[key]||0)+Math.max(0,value-(previous[key]||0));}
   this.record.UsageByThread[this.record.SessionId]=totals;this.record.FixedLoad??=Number(totals.inputTokens||0);
   this.record.Budget=this.budget();this.record.BudgetBlocked=this.record.Budget.blocked;this.save();
  }
  if(message.method==='turn/completed'&&this.active){
   if(this.active.id&&p.turn?.id!==this.active.id){if(late)this.active=null;return;}
   clearTimeout(this.active.timer);
   const active=this.active;this.active=null;this.lateTurn=null;delete this.record.PendingTurn;this.record.ActiveTurn='';
   try{
    this.record.Answer=redact(active.answer||'',this.secretValues);
    this.event(message.method,{turnId:turnId||''});
    try{if(this.record.Answer.trim().startsWith('{'))this.record.Answer=toHandoff(JSON.parse(this.record.Answer));}catch{this.warning('Invalid handoff JSON; original answer preserved');}
    this.record.HandoffValid=validHandoff(this.record.Answer);this.record.HandoffCheck='local-six-fields';
    if(this.record.HandoffValid&&this.cfg.checker){
     const handoffFile=path.join(this.directory,'handoff.md');fs.writeFileSync(handoffFile,this.record.Answer,{mode:0o600});
     const check=spawnSync(process.execPath,[this.cfg.checker,'handoff-check','--handoff-file',handoffFile,'--json'],{encoding:'utf8',timeout:15000,maxBuffer:1048576,windowsHide:true,shell:false});
     let ok=false;try{ok=check.status===0&&JSON.parse(check.stdout).ok===true;}catch{}this.record.HandoffValid=ok;this.record.HandoffCheck=ok?'AgentChef handoff-check':'AgentChef handoff-check failed';
    }
    this.record.Status=p.turn.status==='completed'?(this.record.HandoffValid?'completed':'invalid-handoff'):p.turn.status;
    if(p.turn.error){if(modelNotFound(p.turn.error))this.attemptModelMissing=true;const message=redact(JSON.stringify(p.turn.error),this.secretValues).slice(-8192);this.record.Error=(this.record.Error+'\n'+message).trim().slice(-16384);if(/setup refresh had errors/i.test(message))active.setupFailure=true;this.event('turn-error',{message});}
    if(this.record.Status!=='completed'){
     const tail=redact(this.rpc.stderrTail||'',this.secretValues).slice(-8192);this.record.StderrTail=tail;
     if(/setup refresh had errors/i.test(tail))active.setupFailure=true;
     this.record.Error=(this.record.Error+'\n'+(this.record.Warnings||[]).join('\n')+'\n'+tail).trim().slice(-16384)||'Turn failed without an agent handoff';
    }
    if(this.record.Status==='completed'){if(this.record.Error)this.warning(this.record.Error);this.record.Error='';}
    const limit=detectLimit(p.turn.error);
    if(limit){
     // The refused turn left the task unfinished: keep it, and keep counting retries of a resume.
     if(this.autoResuming&&this.limitQueue.value){this.limitQueue.failed(Date.now());this.limitQueue.value.lastTurn=this.record.Turn;}
     else{
      this.limitQueue.plan(this.record.SessionId,this.record.Turn,limit.dueAt);
      this.limitQueue.value.pendingPrompt=redact('The usage limit reset. Continue this task from where it stopped, do not repeat completed steps, and return the six-field handoff.\n\n'+(this.turnText||''),this.secretValues);
      this.limitQueue.value.taskKey=this.record.TaskKey;
     }
     this.record.LimitQueue=this.limitQueue.value;
     if(this.limitQueue.value.status==='planned'){this.record.Status='limit-waiting';this.record.ResumeCheckpoint=true;}
    }
    this.record.Delivery={Status:active.answer?'islendi':'alindi-cevapsiz',PromptHash:this.record.PromptHash};
    this.record.Summary=this.record.Answer.replace(/\s+/g,' ').slice(0,240);this.record.Finished=new Date().toISOString();this.idleSince=Date.now();
    const eventKey='turn-'+this.record.Turn+'-attempt-'+this.record.Attempts+'-'+this.record.Status;
    this.ledger.add(eventKey,this.record.Status,this.record.Turn);
    this.checkpoint();this.save();
    if(this.record.CardId&& !['queued','running'].includes(this.record.Status)){
     if(typeof this.cfg.vault!=='string'||!this.cfg.vault.trim())this.warning('Worker card evidence skipped: missing vault');
     else {
      const result=appendCardEvidence({board:this.cfg.checker,state:path.join(this.cfg.vault,'motor/scripts/.state/board.json'),task:this.record.CardId,worker:this.record.Id,status:this.record.Status,answer:this.record.Answer});
      if(!result.ok)this.warning(`Worker card evidence failed: ${result.error}`);
     }
    }
   }catch{
    this.record.Status='failed';
    this.record.Error='Turn completion could not be recorded';
    try{this.save();}catch{}
   }finally{
    active.resolve({...this.record,setupFailure:active.setupFailure,successfulItems:active.successfulItems});
   }
   if(late)this.notify(this.record.Status);
  }
  if(late&&this.active)this.active=null;
 }
 async runTurn(text,taskKey,claimKey){
  if(this.turnBusy||this.stopping)throw new Error('Worker unavailable for another turn');this.turnBusy=true;
  if(claimKey)this.record.ClaimKey=claimKey;
  try{const result=await this.performTurn(text,taskKey);this.notify(result.Status);return result;}
  catch(error){if(!['closed','stalled','interrupted','disconnected','budget-blocked'].includes(this.record.Status)){this.record.Status='failed';this.record.Error=redact(error.message,this.secretValues);this.record.ActiveTurn='';this.checkpoint();this.save();this.notify('failed');}throw error;}
  finally{delete this.record.ClaimKey;this.save();this.leaveSetup('turn-ended');this.turnBusy=false;this.idleSince=Date.now();}
 }
 async performTurn(text,taskKey){
  if(this.active)throw new Error('Worker has an active turn');
  if(this.record.PendingTurn&&!this.rpc.closed)throw new Error('Previous turn outcome pending; inspect status before sending another turn');
  if(!text?.trim())throw new Error('Prompt is empty');
  if(!this.record.ExplicitWriteScopes)this.record.WriteScopes=briefWriteScopes(text);
  if(this.rpc.closed&&this.record.Engine==='codex'){this.record.ResumeCheckpoint=true;this.restarting=true;try{await this.start();}finally{this.restarting=false;}}
  this.record.Budget=this.budget();
  this.record.BudgetBlocked=this.record.Budget.blocked;
  if(this.cfg.engine!=='claude'){
   let limits;try{limits=await this.rpc.call('account/rateLimits/read',{});}catch{this.record.RateLimits=null;this.record.RateLimitStatus='unavailable';}
   if(limits){
    this.record.RateLimits=sanitize(limits.rateLimits||null);this.record.RateLimitStatus=this.record.RateLimits?'available':'unavailable';
    const exhausted=[limits.rateLimits?.primary,limits.rateLimits?.secondary].filter(w=>w?.usedPercent>=100);
    this.record.Budget=this.budget();this.record.BudgetBlocked=this.record.Budget.blocked;
    if(exhausted.length){
     if(await this.rotateProfile())return this.performTurn(text,taskKey);
     const due=Math.max(...exhausted.map(w=>detectLimit({code:'usage_limit_reached',resetsAt:w.resetsAt}).dueAt));const waiting=this.limitQueue.value;
     // Nothing ran: a known future reset is waited for without spending a retry.
     if(this.autoResuming&&waiting){if(due>Date.now()+60000)waiting.dueAt=due;else this.limitQueue.failed(Date.now());}
     else if(waiting?.status==='planned'&&waiting.pendingPrompt&&waiting.lastTurn>=this.record.Turn){
      // The first task has not run yet: queue the new one behind it instead of replacing it.
      const next=redact(text,this.secretValues),key=taskKey||'';waiting.parts??=[{key:waiting.taskKey||'',text:waiting.pendingPrompt}];
      if(!waiting.parts.some(p=>p.key===key&&p.text===next)){waiting.parts.push({key,text:next});waiting.pendingPrompt+='\n\n### Also queued during the usage limit\n'+next;}
      waiting.dueAt=due;
     }else{this.limitQueue.plan(this.record.SessionId,this.record.Turn,due);this.limitQueue.value.pendingPrompt=redact(text,this.secretValues);this.limitQueue.value.taskKey=taskKey;}
     this.record.LimitQueue=this.limitQueue.value;this.record.Status='limit-waiting';this.checkpoint(this.limitQueue.value.pendingPrompt||text);this.save();this.notify('limit-waiting');return {...this.record};}
   }
  }
  this.record.Budget=this.budget();this.record.BudgetBlocked=this.record.Budget.blocked;
  if(this.record.Budget.blocked){this.record.Status='budget-blocked';this.record.Error='Worker budget exhausted';this.save();this.notify('budget-blocked');throw new Error('Worker budget exhausted');}
  this.turnText=text;
  if(this.record.ProfileCarry){text='### Previous home checkpoint handoff\n'+profileCarryText(this.record)+'\n\n'+text;delete this.record.ProfileCarry;}
  const age=this.record.Finished?(Date.now()-Date.parse(this.record.Finished))/60000:0;
  const reason=this.record.ResumeCheckpoint?'checkpoint':taskKey&&this.record.TaskKey&&taskKey!==this.record.TaskKey?'task-changed':age>=60?'age':this.record.Usage?.inputTokens>200000?'context':this.record.Turn>300?'requests':'same-task-recent';
  delete this.record.ResumeCheckpoint;
  this.record.Continuation={Decision:['same-task-recent','checkpoint'].includes(reason)?'resume':'fresh',Reason:reason};
  if(this.record.Continuation.Decision==='fresh'){
   text='### Previous owned session handoff\n'+(this.record.Summary||'none')+'\n\n'+text;
   const previous=this.record.SessionId;
   const response=await this.rpc.call('thread/start',{cwd:this.record.Project,sandbox:this.record.Sandbox||'workspace-write',approvalPolicy:'on-request',...(this.record.RoleModel?{model:this.record.RoleModel}:{})});
   this.record.SessionId=response.thread.id;this.record.PreviousSessions=[...(this.record.PreviousSessions||[]),previous];
  }
  if(taskKey)this.record.TaskKey=taskKey;
  this.closeNotices('kanal: yeni tur');this.record.Turn=(this.record.Turn||0)+1;this.record.RetryCount=0;this.record.Attempts=0;
  this.lateTurn=null;delete this.record.PendingTurn;this.record.ActiveTurn='';
  this.supervisor.reset();this.ledger.add('turn-'+this.record.Turn+'-start','running',this.record.Turn);
  this.record.PromptHash=createHash('sha256').update(text.replace(/\r\n/g,'\n').trimEnd()).digest('hex');
  let modelRetried=false,setupRetries=0;
  for(let attempt=0;attempt<4;attempt++){
   await this.enterSetup();
   this.record.Attempts++;this.attemptEffects=0;this.attemptSetupFailure=false;this.attemptModelMissing=false;this.record.Status='running';this.record.Answer='';this.record.Error='';this.record.StderrTail='';this.rpc.stderrTail='';this.record.Started=new Date().toISOString();this.record.Delivery={Status:'alindi-cevapsiz',PromptHash:this.record.PromptHash};this.checkpoint(text);this.save();
   const finished=new Promise((resolve,reject)=>{this.active={resolve,reject,answer:'',id:null,setupFailure:false,successfulItems:0};this.active.timer=setTimeout(()=>{this.record.Error='Worker turn timeout';this.detachTurn(new Error('Worker turn timeout'));this.save();void this.close('failed');},this.cfg.turnTimeout||45*60000);});
   finished.catch(()=>{});
   try{const response=await this.rpc.call('turn/start',{threadId:this.record.SessionId,input:[{type:'text',text}],outputSchema:handoffSchema,...(this.record.RoleModel?{model:this.record.RoleModel}:{})});if(this.active&&!this.active.id&&response.turn?.id){this.active.id=response.turn.id;this.record.ActiveTurn=response.turn.id;this.save();}}catch(e){this.detachTurn(e);}
   let result;try{result=await finished;}catch(e){
    if(this.record.Status==='completed'&&!this.record.PendingTurn)return {...this.record};
    if(this.cfg.engine==='claude')throw e;
    const tail=redact(this.rpc.stderrTail||'',this.secretValues).slice(-8192);if(!this.stopping)this.record.Status='failed';this.record.ActiveTurn='';this.record.StderrTail=tail;this.record.Error=(this.record.Error+'\n'+redact(e.message,this.secretValues)+'\n'+tail).trim().slice(-16384);this.save();
    if(this.record.WorkerExit?.kind==='signal')this.record.Status='interrupted';
    result={...this.record,setupFailure:this.attemptSetupFailure||/setup refresh had errors/i.test(this.record.Error),successfulItems:this.attemptEffects||0};
   }
   this.leaveSetup('attempt-ended');
   if(result.Status!=='completed'){
    await new Promise(resolve=>setTimeout(resolve,20));
    if(this.record.Status==='completed')return {...this.record};
    const tail=redact(this.rpc.stderrTail||'',this.secretValues).slice(-8192);this.record.StderrTail=tail;
    if(tail){this.record.Error=(this.record.Error+'\n'+tail).trim().slice(-16384);result.Error=this.record.Error;result.StderrTail=tail;}
    if(/setup refresh had errors/i.test(tail))result.setupFailure=true;this.save();
   }
   if(this.record.Status==='completed')return {...this.record};
   // Only diagnostics from error/tool events enter Error, never agent prose.
   if(result.Status==='completed'||result.Status==='limit-waiting'||result.Status==='interrupted'||result.successfulItems||this.record.PendingTurn||this.stopping||this.cfg.engine==='claude')return result;
   const modelMissing=this.attemptModelMissing;
   if(modelMissing&&!modelRetried){
    const from=this.record.RoleModel||'unknown';
    const to=[this.record.CatalogModel,this.record.ReviewModel].find(m=>typeof m==='string'&&/^[A-Za-z0-9._:-]+$/.test(m)&&m!==from);
    if(!to){this.record.Error+='\nmodel_not_found: no distinct catalog model or review_model is configured';this.save();return {...result,Error:this.record.Error};}
    modelRetried=true;this.record.ModelFallback={from,to,reason:'model_not_found'};this.record.RoleModel=to;
    this.record.RetryCount++;this.record.RetryEvents=[...(this.record.RetryEvents||[]),{Turn:this.record.Turn,Reason:'model_not_found',DelaySeconds:0}];this.event('model-fallback',this.record.ModelFallback);continue;
   }
   if(!result.setupFailure||setupRetries>=2)return result;
   setupRetries++;const delay=10+Math.floor((this.cfg.random||Math.random)()*31);
   this.record.RetryCount++;this.record.RetryEvents=[...(this.record.RetryEvents||[]),{Turn:this.record.Turn,At:new Date().toISOString(),Reason:'sandbox-tool-failure',DelaySeconds:delay,Sandbox:this.record.WindowsSandbox,Attempt:this.record.Attempts+1}];this.event('retry-scheduled');
   await (this.cfg.sleep|| (ms=>new Promise(r=>setTimeout(r,ms))))(delay*1000);
   if(setupRetries===2&&this.record.WindowsSandbox!=='unelevated'){
    this.record.SandboxFallback={From:this.record.WindowsSandbox,To:'unelevated',Attempt:this.record.Attempts+1,Reason:'failed-setup-refresh',Turn:this.record.Turn,At:new Date().toISOString(),Error:this.record.Error,StderrTail:this.record.StderrTail};
    this.record.WindowsSandbox='unelevated';this.event('sandbox-fallback',this.record.SandboxFallback);
   }
   this.restarting=true;try{if(this.shared){await this.shared.close();this.shared=null;}else await this.rpc.close();await this.start();}finally{this.restarting=false;}
  }
 }
 async dispatch(request){
  if(request.owner!==this.cfg.owner)throw new Error('Channel owner mismatch');
  switch(request.method){
   case 'durum':return {...this.record};
   case 'sor':{const result=this.turnQueue.then(()=>{this.record.NotifySession=/^[A-Za-z0-9_-]{1,64}$/.test(request.notifySession||'')?request.notifySession:'';return this.runTurn(request.text,request.taskKey,request.claimKey);});this.turnQueue=result.catch(()=>{});return result;}
   case 'steer':if(!this.active?.id)throw new Error('No active turn');return this.rpc.call('turn/steer',{threadId:this.record.SessionId,expectedTurnId:this.active.id,input:[{type:'text',text:request.text}]});
   case 'interrupt':if(!this.active?.id)throw new Error('No active turn');return this.rpc.call('turn/interrupt',{threadId:this.record.SessionId,turnId:this.active.id});
   case 'onay':{
    const approvalId=[...this.approvals.keys()].find(id=>String(id)===String(request.requestId));
    if(!['accept','decline','cancel'].includes(request.decision)||approvalId===undefined)throw new Error('Invalid approval decision');
    this.rpc.respond(approvalId,{decision:request.decision});this.approvals.delete(approvalId);this.record.PendingApprovals=this.record.PendingApprovals.filter(a=>a.id!==approvalId);
    this.record.ApprovalDecisions=[...(this.record.ApprovalDecisions||[]),{id:request.requestId,decision:request.decision,reason:'owner',at:new Date().toISOString()}].slice(-500);
    if(!this.approvals.size)this.closeNotices('kanal: onay verildi');
    this.event('approval-decision',{requestId:request.requestId,decision:request.decision,source:'owner'});return {decided:true};
   }
   case 'limitler':return this.rpc.call('account/rateLimits/read',{});
   case 'tetikle':await this.resumeDue();return {...this.record};
   case 'tui':if(!this.shared)throw new Error('Open a shared channel first');return launchTui(this.cfg,this.shared,this.record.SessionId);
   case 'kapat':await this.close();return {closed:true};
   default:throw new Error('Unknown channel operation');
  }
 }
 async pump(){
  const directory=path.join(this.directory,'commands');
  for(const name of fs.readdirSync(directory).filter(n=>/^[a-f0-9-]{36}\.json$/.test(n))){
   const file=path.join(directory,name),working=file+'.working';try{fs.renameSync(file,working);}catch{continue;}
   let request;try{if(fs.statSync(working).size>1048576)throw new Error('Request too large');request=JSON.parse(fs.readFileSync(working,'utf8'));}catch{fs.unlinkSync(working);continue;}
   const response=path.join(this.directory,'responses',name);
   this.dispatch(request).then(result=>atomicJson(response,{ok:true,result},this.secretValues)).catch(()=>atomicJson(response,{ok:false,error:'Channel request failed; read worker status'},this.secretValues)).finally(()=>{
    // Unique completion marker avoids compare/unlink races with the next owner.
    if(/^[a-f0-9]{64}$/.test(request.claimKey||request.taskKey||'')&&/^[a-f0-9-]{36}$/.test(request.claimRequest||'')){fs.writeFileSync(path.join(this.directory,'claim-done-'+request.claimRequest),'done',{mode:0o600});}
    try{fs.unlinkSync(working);}catch{}
   });
  }
 }
 pendingCommands(){try{return fs.readdirSync(path.join(this.directory,'commands')).filter(n=>/^[a-f0-9-]{36}\.json$/.test(n));}catch{return [];}}
 // A command that nobody will read gets an explicit refusal; a lost task also gets a notice.
 refusePending(){
  let lost=false;
  for(const name of this.pendingCommands()){
   const file=path.join(this.directory,'commands',name),working=file+'.working';
   try{
    fs.renameSync(file,working);
    try{lost=JSON.parse(fs.readFileSync(working,'utf8')).method==='sor'||lost;}catch{}
    atomicJson(path.join(this.directory,'responses',name),{ok:false,error:'Channel closed before this request was read; nothing ran'},this.secretValues);
    fs.unlinkSync(working);this.warning('Unread request refused: channel closed');
   }catch{}
  }
  if(lost)try{this.notify('request-dropped');}catch{this.warning('Dropped request notice could not be written');}
 }
 // One open notice per channel: a newer turn makes the older notice useless.
 closeNotices(reason){this.updateNotices(()=>({status:'tamam',a2aStatus:'completed',doneBy:reason,doneTs:new Date().toISOString()}));}
 // /clear or exit retires the addressed session: an undelivered notice then goes to everyone.
 releaseNotices(){
  this.updateNotices((notice,file)=>notice.toSession&&!fs.existsSync(path.join(path.dirname(file),'../handoff-teslim',String(notice.toSession).replace(/[^A-Za-z0-9_-]/g,''),notice.id))?{toSession:''}:null);
 }
 updateNotices(change){
  let names;try{names=fs.readdirSync(this.directory).filter(n=>n.startsWith('notified-'));}catch{return;}
  for(const name of names){
   try{
    const file=fs.readFileSync(path.join(this.directory,name),'utf8');if(!path.isAbsolute(file)||!/^\d{8}T\d{6}-[a-f0-9]{4}\.json$/.test(path.basename(file)))continue;
    const notice=JSON.parse(fs.readFileSync(file,'utf8'));
    if(notice.status==='acik'&&String(notice.question).startsWith('Kanal '+this.record.Id+' ')){const fields=change(notice,file);if(fields)atomicJson(file,{...notice,...fields});}
   }catch{}
  }
 }
 notify(status,mark=''){
  if(!this.cfg.handoffDirectory)return;
  // The record's canonical state owns notifications, even for stale launch plans.
  // Standalone fixtures may use a destination inside their own state directory.
  const state=path.resolve(this.cfg.state);
  const vault=/[/\\]motor[/\\]scripts[/\\]\.state[/\\](codex|claude)-kanal$/i.test(state)?path.resolve(state,'../../../..'):null;
  const handoffDirectory=vault?path.join(vault,'motor/scripts/.state/handoff'):path.resolve(this.cfg.handoffDirectory);
  const relative=path.relative(state,handoffDirectory);
  if(!vault&&(relative==='..'||relative.startsWith('..'+path.sep)||path.isAbsolute(relative))){this.warning('Notification destination outside channel state; delivery refused');return;}
  // Same local handoff JSON format; never touch the curated/derived Markdown views.
  const key=this.record.Id+'-'+this.record.Turn+'-'+status+mark,marker=path.join(this.directory,'notified-'+key);
  try{const fd=fs.openSync(marker,'wx');fs.closeSync(fd);}catch{return;}
  this.closeNotices('kanal: yeni bildirim');
  fs.mkdirSync(handoffDirectory,{recursive:true});const now=new Date();
  const id=now.toISOString().replace(/[-:]/g,'').slice(0,15)+'-'+randomUUID().replaceAll('-','').slice(0,4);
  const file=path.join(handoffDirectory,id+'.json');
  atomicJson(file,{v:2,id,ts:now.toISOString(),from:{agent:'codex',project:path.basename(this.record.Project)},to:'claude',toSession:this.record.NotifySession||'',kind:'bilgi',status:'acik',a2aStatus:'submitted',doneBy:'',doneTs:'',question:'Kanal '+this.record.Id+' '+status+'; beyin codex durum '+this.record.Id});
  try{fs.writeFileSync(marker,file);}catch{}
 }
 async supervise(now=Date.now()){
  const action=this.supervisor.tick(this.lastEvent,now,Boolean(this.active),Boolean(this.record.BudgetBlocked));
  if(action==='nudge'&&this.active?.id){this.ledger.add('turn-'+this.record.Turn+'-nudge','nudged',this.record.Turn);this.notify('nudged');
   // A refused nudge must not end the worker; the stall limit still applies.
   try{await this.rpc.call('turn/steer',{threadId:this.record.SessionId,expectedTurnId:this.active.id,input:[{type:'text',text:'Report current progress or the exact blocker; preserve the original scope.'}]});}catch(error){this.warning('Progress nudge failed: '+error.message);this.save();}
  }
  if(action==='stall'){
   this.ledger.add('turn-'+this.record.Turn+'-stalled','stalled',this.record.Turn);this.notify('stalled');
   this.detachTurn(new Error('Worker stalled'),'stalled');await this.close('stalled');
  }
  if(!this.active&&!this.turnBusy&&this.limitQueue.value?.status!=='planned'&&now-this.idleSince>=(this.cfg.idleMs||30*60000)&&!this.pendingCommands().length){this.releaseNotices();await this.close('closed','idle');}
 }
 async resumeDue(){
  if(this.autoResuming||this.active||this.turnBusy||(this.record.BudgetBlocked&&this.record.BillingMode==='api'))return;
  const action=this.limitQueue.due(Date.now(),this.record.Turn);if(action==='superseded'){this.record.LimitQueue=this.limitQueue.value;this.save();return;}if(action!=='resume')return;
  this.autoResuming=true;try{const r=await this.runTurn(this.limitQueue.value.pendingPrompt||'The usage limit reset. Continue the same task within its original scope and return the six-field handoff.',this.limitQueue.value.taskKey||this.record.TaskKey);if(r.Status==='completed'){this.limitQueue.value.status='verified';delete this.limitQueue.value.pendingPrompt;}else if(r.Status!=='limit-waiting')this.limitQueue.failed(Date.now());}catch{this.limitQueue.failed(Date.now());}finally{this.autoResuming=false;this.record.LimitQueue=this.limitQueue.value;this.save();}
 }
 async run(){await this.start();while(!this.stopping){await this.pump();await this.supervise();if(!this.stopping)await this.resumeDue();await new Promise(resolve=>setTimeout(resolve,50));}}
 close(status='closed',reason='owner'){
  // Timeout and owner cleanup must wait for the same terminal write.
  return this.closePromise ??= this.finishClose(status,reason);
 }
 async finishClose(status,reason){this.stopping=true;this.record.Status=status;this.detachTurn(new Error('Channel closed'));this.leaveSetup('closed');if(this.shared)await this.shared.close();else await this.rpc?.close();this.refusePending();this.record.ActiveTurn='';if(!['completed','invalid-handoff'].includes(this.record.Status))this.record.Status=status;this.record.CloseReason=reason;this.ledger.add('terminal-'+status,status,this.record.Turn);this.event(status,{outcome:this.record.Status});if(this.cfg.dietFile&&path.dirname(path.resolve(this.cfg.dietFile))===path.resolve(this.directory)){try{fs.unlinkSync(this.cfg.dietFile);}catch{}}}
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)){
 const config=JSON.parse(fs.readFileSync(process.argv[2],'utf8').replace(/^\uFEFF/,''));
 const host=new ChannelHost(config);
 const shutdown=()=>host.close().finally(()=>process.exit(0));process.on('SIGTERM',shutdown);process.on('SIGINT',shutdown);
 host.run().catch(async error=>{host.record.Status='failed';host.record.StderrTail=redact(host.rpc?.stderrTail||'',host.secretValues).slice(-8192);host.record.Error=redact((host.record.Error||'')+'\n'+error.message+'\n'+host.record.StderrTail,host.secretValues).trim().slice(-16384);host.save();await host.close('failed');process.exitCode=1;});
}
