import test from 'node:test';import assert from 'node:assert/strict';import fs from 'node:fs';import os from 'node:os';import path from 'node:path';import {fileURLToPath} from 'node:url';
import {ChannelHost} from './host-service.mjs';
const fixture=fileURLToPath(new URL('./fixtures/app-server.mjs',import.meta.url));
test('chief cached usage permits a second turn with the recorded effective-token formula',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-cached-')),id='CK-'+'f'.repeat(32);
 fs.writeFileSync(path.join(root,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'owner',Project:root,Turn:1,BudgetBlocked:true,Usage:{inputTokens:199310,cachedInputTokens:153216,outputTokens:827}}));
 const host=new ChannelHost({state:root,id,owner:'owner',command:process.execPath,args:[fixture]});
 try{await host.start();const result=await host.dispatch({owner:'owner',method:'sor',text:'second'});assert.equal(result.Status,'completed');assert.equal(result.Turn,2);assert.equal(result.Budget.blocked,false);assert.equal(result.Budget.limit,2000000);assert.match(result.Budget.formula,/cached\*0\.1/);assert.ok(result.Budget.effectiveTokens<63000);assert.equal(result.SetupLock.ReleaseReason,'first-command-or-agent');}finally{await host.close();fs.rmSync(root,{recursive:true,force:true});}
});
test('mailbox runs two turns on one process and exposes pending approvals',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-host-')),id='CK-'+'a'.repeat(32);
 fs.writeFileSync(path.join(root,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'owner',Project:root,Turn:0,SessionId:'',Status:'queued'}));
 const host=new ChannelHost({state:root,id,command:process.execPath,args:[fixture],owner:'owner',timeout:2000});
 try{
  await host.start();
  const first=await host.dispatch({owner:'owner',method:'sor',text:'first'});assert.equal(first.Status,'completed');assert.equal(first.Turn,1);
  const session=first.SessionId;
  const second=await host.dispatch({owner:'owner',method:'sor',text:'second'});assert.equal(second.Turn,2);assert.equal(second.SessionId,session);
  await assert.rejects(host.dispatch({owner:'stranger',method:'sor',text:'no'}),/owner/);
  const turn=host.dispatch({owner:'owner',method:'sor',text:'approval'});
  for(let i=0;i<100&&!host.approvals.size;i++)await new Promise(r=>setTimeout(r,10));
  assert.equal(host.approvals.size,1);
  await host.dispatch({owner:'owner',method:'onay',requestId:'9001',decision:'decline'});await turn;
  host.cfg.sleep=async ms=>assert.ok(ms>=10000&&ms<=40000);
  const failed=await host.dispatch({owner:'owner',method:'sor',text:'tool-error'});
  assert.equal(failed.Status,'failed');assert.equal(failed.Attempts,3);assert.equal(failed.RetryCount,2);
  const ordinary=await host.dispatch({owner:'owner',method:'sor',text:'answer-error-text'});assert.equal(ordinary.Attempts,1);
  const effects=await host.dispatch({owner:'owner',method:'sor',text:'tool-error-with-success'});assert.equal(effects.Attempts,1);
 }finally{await host.close();fs.rmSync(root,{recursive:true,force:true});}
});
test('known limits preserve undelivered briefs and resume from persisted queue without a scheduler',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-limit-host-')),id='CK-'+'f'.repeat(32),cfg={state:root,id,owner:'owner',command:process.execPath,args:[fixture,'--limit']};
 fs.writeFileSync(path.join(root,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'owner',Project:root,Turn:0,Status:'queued'}));let host=new ChannelHost(cfg);
 try{await host.start();const limit=await host.dispatch({owner:'owner',method:'sor',text:'undelivered task'});assert.equal(limit.Status,'limit-waiting');assert.equal(limit.Turn,0);assert.equal(host.limitQueue.value.pendingPrompt,'undelivered task');await host.close();host=new ChannelHost({...cfg,args:[fixture]});await host.start();host.limitQueue.value.dueAt=Date.now()-1;await host.dispatch({owner:'owner',method:'tetikle'});assert.equal(host.record.Status,'completed');assert.equal(host.record.Turn,1);assert.equal(host.limitQueue.value.status,'verified');assert.equal(host.limitQueue.value.pendingPrompt,undefined);}finally{await host.close();fs.rmSync(root,{recursive:true,force:true});}
});
test('Claude host reconnects its crashed fake child with the same owned session',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-claude-host-')),id='CK-'+'e'.repeat(32);
 fs.writeFileSync(path.join(root,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'owner',Project:root,Turn:0,Status:'queued'}));
 const host=new ChannelHost({state:root,id,owner:'owner',engine:'claude',command:process.execPath,args:[fileURLToPath(new URL('../claude-kanal/fixtures/claude.mjs',import.meta.url)),'--fixture-state',path.join(root,'context')],turnTimeout:3000});
 try{await host.start();const first=await host.dispatch({owner:'owner',method:'sor',text:'remember'});assert.equal(first.Status,'completed');await assert.rejects(host.dispatch({owner:'owner',method:'sor',text:'crash'}),/exited/);assert.equal(host.record.Status,'disconnected');const recall=await host.dispatch({owner:'owner',method:'sor',text:'recall'});assert.equal(recall.SessionId,first.SessionId);assert.match(recall.Answer,/synthetic-memory/);assert.equal(recall.Status,'completed');
  assert.equal(host.record.RoleModel,'claude-sonnet-fixture');const permission=host.dispatch({owner:'owner',method:'sor',text:'approval'});for(let i=0;i<100&&!host.approvals.size;i++)await new Promise(r=>setTimeout(r,10));assert.equal(host.record.PendingApprovals[0].command,'fixture never executed');await host.dispatch({owner:'owner',method:'onay',requestId:'fixture-permission',decision:'decline'});assert.match((await permission).Answer,/permission deny/);
 }finally{await host.close();fs.rmSync(root,{recursive:true,force:true});}
});
test('silence nudge, stalled termination and pending-limit idle exemption run through the host',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-supervised-')),id='CK-'+'d'.repeat(32);
 fs.writeFileSync(path.join(root,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'owner',Project:root,Turn:0,Status:'queued'}));
 const host=new ChannelHost({state:root,id,owner:'owner',command:process.execPath,args:[fixture],supervisor:{nudgeMs:100,stallMs:200},idleMs:100});
 try{await host.start();host.limitQueue.plan(host.record.SessionId,0,Date.now()+3600000);await host.supervise(host.idleSince+101);assert.equal(host.stopping,false);host.limitQueue.value=null;
  const pending=host.dispatch({owner:'owner',method:'sor',text:'wait'});for(let i=0;i<100&&!host.active?.id;i++)await new Promise(r=>setTimeout(r,10));assert.ok(host.active?.id);
  await host.supervise(host.lastEvent+101);assert.equal(host.ledger.events.filter(e=>e.state==='nudged').length,1);await host.supervise(host.lastEvent+102);assert.equal(host.ledger.events.filter(e=>e.state==='nudged').length,1);await host.supervise(host.lastEvent+201);assert.equal((await pending).Status,'stalled');assert.equal(host.record.Status,'stalled');
 }finally{await host.close();fs.rmSync(root,{recursive:true,force:true});}
});
test('host enforces scoped automatic approvals and the token budget brake',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-budget-')),id='CK-'+'c'.repeat(32);fs.mkdirSync(path.join(root,'src'));
 fs.writeFileSync(path.join(root,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'owner',Project:root,Turn:0,Status:'queued',WriteScopes:['src/'],ExplicitWriteScopes:true}));
 const host=new ChannelHost({state:root,id,owner:'owner',command:process.execPath,args:[fixture],tokenBudget:12});
 try{await host.start();let timer;try{await Promise.race([host.dispatch({owner:'owner',method:'sor',text:'file-approval'}),new Promise((_,reject)=>{timer=setTimeout(()=>reject(new Error('Scoped approval was not automatic')),3000);})]);}finally{clearTimeout(timer);}assert.equal(host.approvals.size,0);assert.equal(host.record.ApprovalDecisions[0].decision,'accept');await host.dispatch({owner:'owner',method:'sor',text:'count'});await assert.rejects(host.dispatch({owner:'owner',method:'sor',text:'over-budget'}),/budget/);}finally{await host.close();fs.rmSync(root,{recursive:true,force:true});}
});
// Shared setup for the tests below: one owned record in a temporary state folder.
async function withHost(cfg,body){
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-fix-')),id='CK-'+'9'.repeat(32);
 fs.writeFileSync(path.join(root,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'owner',Project:root,Turn:0,Status:'queued'}));
 const host=new ChannelHost({state:root,id,owner:'owner',command:process.execPath,args:[fixture],...cfg});
 try{await host.start();await body(host,root,id);}finally{await host.close();fs.rmSync(root,{recursive:true,force:true});}
}
const send=(host,text)=>host.dispatch({owner:'owner',method:'sor',text});
const fireLimit=async host=>{host.limitQueue.value.dueAt=Date.now()-1;await host.dispatch({owner:'owner',method:'tetikle'});};
const activeTurn=async host=>{for(let i=0;i<200&&!host.active?.id;i++)await new Promise(r=>setTimeout(r,10));assert.ok(host.active?.id);};
test('a usage limit refused mid turn keeps the task and resumes the same thread',()=>withHost({},async host=>{
 const limited=await send(host,'usage-limit-once task A');assert.equal(limited.Status,'limit-waiting');assert.equal(host.limitQueue.value.status,'planned');assert.match(host.limitQueue.value.pendingPrompt,/usage-limit-once task A/);
 await fireLimit(host);assert.equal(host.record.Status,'completed');assert.equal(host.record.Turn,2);assert.equal(host.record.SessionId,limited.SessionId);assert.equal(host.record.Continuation.Decision,'resume');assert.equal(host.limitQueue.value.status,'verified');
}));
test('a limit that stays exhausted backs off and is abandoned instead of retrying forever',()=>withHost({},async host=>{
 await send(host,'usage-limit-always task B');const prompt=host.limitQueue.value.pendingPrompt;
 await fireLimit(host);assert.equal(host.record.Status,'limit-waiting');assert.equal(host.limitQueue.value.attempts,1);assert.equal(host.limitQueue.value.pendingPrompt,prompt);
 for(let i=0;i<3;i++)await fireLimit(host);
 assert.equal(host.limitQueue.value.status,'abandoned');assert.equal(host.record.Status,'failed');assert.equal(host.record.Turn,5);
}));
test('a second message during a limit wait is queued behind the first one',()=>withHost({args:[fixture,'--limit']},async host=>{
 await send(host,'first waiting task');await send(host,'second waiting task');await send(host,'second waiting task');
 const prompt=host.limitQueue.value.pendingPrompt;assert.match(prompt,/^first waiting task/);assert.equal(prompt.split('second waiting task').length,2);assert.equal(host.record.Turn,0);
}));
test('a queued task whose text is part of the first one is kept, and a known reset spends no retry',()=>withHost({args:[fixture,'--limit']},async host=>{
 await send(host,'inspect the file and report');await send(host,'report');
 assert.match(host.limitQueue.value.pendingPrompt,/Also queued during the usage limit\nreport$/);
 for(let i=0;i<5;i++)await fireLimit(host);
 assert.equal(host.limitQueue.value.status,'planned');assert.equal(host.limitQueue.value.attempts,0);assert.equal(host.limitQueue.value.dueAt,1900000000000);
}));
test('a resumed turn with an invalid handoff is not rerun',()=>withHost({},async host=>{
 host.limitQueue.plan(host.record.SessionId,0,Date.now());host.limitQueue.value.pendingPrompt='no-handoff task';
 await fireLimit(host);assert.equal(host.record.Status,'invalid-handoff');assert.equal(host.record.Turn,1);
 await fireLimit(host);assert.equal(host.record.Turn,1);assert.equal(host.limitQueue.value.status,'superseded');
}));
test('a refused progress nudge does not fail the worker',()=>withHost({supervisor:{nudgeMs:100,stallMs:600000}},async host=>{
 const pending=send(host,'wait-steer-error');pending.catch(()=>{});await activeTurn(host);
 await assert.doesNotReject(host.supervise(host.lastEvent+101));assert.equal(host.stopping,false);assert.match((host.record.Warnings||[]).join('\n'),/nudge/i);
 await host.dispatch({owner:'owner',method:'interrupt'});assert.equal((await pending).Status,'interrupted');
}));
test('the idle clock restarts when a turn ends without turn/completed',()=>withHost({idleMs:60000},async host=>{
 host.idleSince=Date.now()-3600000;await send(host,'crash').catch(()=>{});await host.supervise();assert.equal(host.stopping,false);
}));
test('a command that arrives while the worker is closing is answered, not dropped',()=>withHost({idleMs:100},async(host,root,id)=>{
 const name='11111111-2222-4333-8444-555555555555.json',command=path.join(root,id,'commands',name),response=path.join(root,id,'responses',name);
 fs.writeFileSync(command,JSON.stringify({owner:'owner',method:'sor',text:'late task'}));
 await host.supervise(host.idleSince+101);assert.equal(host.stopping,false,'idle close must not race a pending command');
 await host.close();assert.equal(JSON.parse(fs.readFileSync(response,'utf8')).ok,false);assert.equal(fs.existsSync(command),false);assert.equal(host.record.Turn,0);
}));
