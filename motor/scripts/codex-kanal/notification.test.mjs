import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {ChannelHost} from './host-service.mjs';

test('notifications follow the channel state vault despite stale launch and ambient destinations',()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-notification-'));
 const realVault=fileURLToPath(new URL('../../..',import.meta.url));
 const realHandoff=path.join(realVault,'motor/scripts/.state/handoff');
 const inventory=dir=>fs.existsSync(dir)?fs.readdirSync(dir).filter(n=>n.endsWith('.json')).sort():[];
 const before=inventory(realHandoff),ambient=process.env.BEYIN_VAULT;
 try{
  const vault=path.join(root,'channel-vault'),foreign=path.join(root,'foreign-vault');
  const handoff=path.join(vault,'motor/scripts/.state/handoff');
  const foreignHandoff=path.join(foreign,'motor/scripts/.state/handoff');
  fs.mkdirSync(foreignHandoff,{recursive:true});
  fs.writeFileSync(path.join(foreignHandoff,'sentinel.json'),'{}');
  process.env.BEYIN_VAULT=foreign;
  for(const engine of ['codex','claude']){
   const state=path.join(vault,'motor/scripts/.state',engine+'-kanal');
   const id='CK-'+(engine==='codex'?'a':'b').repeat(32);
   fs.mkdirSync(state,{recursive:true});
   fs.writeFileSync(path.join(state,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'fixture',Project:vault,Turn:1,Engine:engine}));
   // A stale launch destination is a canary, never the user's actual inbox.
   const host=new ChannelHost({state,id,owner:'fixture',vault:foreign,handoffDirectory:foreignHandoff});
   host.notify('completed');host.notify('completed');
  }
  assert.deepEqual(inventory(foreignHandoff),['sentinel.json']);
  assert.equal(inventory(handoff).length,2);
  for(const name of inventory(handoff))assert.match(JSON.parse(fs.readFileSync(path.join(handoff,name),'utf8')).question,/completed/);
  assert.deepEqual(inventory(realHandoff),before,'real vault inbox must remain unchanged');
 }finally{
  if(ambient===undefined)delete process.env.BEYIN_VAULT;else process.env.BEYIN_VAULT=ambient;
  fs.rmSync(root,{recursive:true,force:true});
 }
});

test('a channel keeps one open notice, addressed to the session that uses it',()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-notification-single-'));
 try{
  const state=path.join(root,'state'),id='CK-'+'d'.repeat(32),notices=path.join(state,'notices');
  fs.mkdirSync(state);
  fs.writeFileSync(path.join(state,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'fixture',Project:root,Turn:1}));
  const host=new ChannelHost({state,id,owner:'fixture',handoffDirectory:notices});
  const read=()=>fs.readdirSync(notices).filter(n=>n.endsWith('.json')).map(n=>JSON.parse(fs.readFileSync(path.join(notices,n),'utf8')));
  host.record.NotifySession='oturum-1';
  for(const turn of [1,2,3]){host.record.Turn=turn;host.notify('completed');}
  assert.equal(read().length,3);
  const open=read().filter(n=>n.status==='acik');
  assert.equal(open.length,1);assert.equal(open[0].toSession,'oturum-1');
  assert.ok(read().filter(n=>n.status==='tamam').every(n=>n.doneBy&&n.doneTs&&n.a2aStatus==='completed'));
  // Delivered: the address stays. Undelivered (session cleared or gone): everyone may see it.
  const mark=path.join(state,'handoff-teslim','oturum-1');fs.mkdirSync(mark,{recursive:true});fs.writeFileSync(path.join(mark,open[0].id),'');
  host.releaseNotices();assert.equal(read().find(n=>n.status==='acik').toSession,'oturum-1');
  fs.rmSync(path.join(mark,open[0].id));
  host.releaseNotices();assert.equal(read().find(n=>n.status==='acik').toSession,'');
  host.closeNotices('kanal: yeni tur');
  assert.equal(read().filter(n=>n.status==='acik').length,0);
 }finally{fs.rmSync(root,{recursive:true,force:true});}
});

test('a request refused before its turn starts keeps the open notice',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-notification-refused-'));
 try{
  const state=path.join(root,'state'),id='CK-'+'e'.repeat(32),notices=path.join(state,'notices');
  fs.mkdirSync(state);
  fs.writeFileSync(path.join(state,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'fixture',Project:root,Turn:1}));
  const host=new ChannelHost({state,id,owner:'fixture',handoffDirectory:notices});
  host.notify('limit-waiting');host.runTurn=async()=>({Status:'limit-waiting'});
  await host.dispatch({owner:'fixture',method:'sor',text:'again',notifySession:'oturum-2'});
  const open=fs.readdirSync(notices).map(n=>JSON.parse(fs.readFileSync(path.join(notices,n),'utf8'))).filter(n=>n.status==='acik');
  assert.equal(open.length,1);assert.equal(host.record.NotifySession,'oturum-2');
 }finally{fs.rmSync(root,{recursive:true,force:true});}
});

test('a queued request does not take over the running turn notice',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-notification-queue-'));
 try{
  const state=path.join(root,'state'),id='CK-'+'f'.repeat(32),notices=path.join(state,'notices');
  fs.mkdirSync(state);
  fs.writeFileSync(path.join(state,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'fixture',Project:root,Turn:0}));
  const host=new ChannelHost({state,id,owner:'fixture',handoffDirectory:notices});
  let finishFirst;const gate=new Promise(resolve=>{finishFirst=resolve;});
  host.runTurn=async text=>{host.record.Turn++;if(text==='a')await gate;host.notify('completed');return {Status:'completed'};};
  const a=host.dispatch({owner:'fixture',method:'sor',text:'a',notifySession:'oturum-a'});
  const b=host.dispatch({owner:'fixture',method:'sor',text:'b',notifySession:'oturum-b'});
  await new Promise(resolve=>setImmediate(resolve));finishFirst();await Promise.all([a,b]);
  const all=fs.readdirSync(notices).map(n=>JSON.parse(fs.readFileSync(path.join(notices,n),'utf8')));
  assert.deepEqual(all.map(n=>n.toSession).sort(),['oturum-a','oturum-b']);
  assert.equal(all.find(n=>n.status==='acik').toSession,'oturum-b');
 }finally{fs.rmSync(root,{recursive:true,force:true});}
});

test('standalone state refuses a notification path outside its owned directory',()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-notification-boundary-'));
 try{
  const state=path.join(root,'state'),outside=path.join(root,'outside');
  const id='CK-'+'c'.repeat(32);
  fs.mkdirSync(state);
  fs.writeFileSync(path.join(state,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'fixture',Project:root,Turn:1}));
  const host=new ChannelHost({state,id,owner:'fixture',handoffDirectory:outside});
  host.notify('completed');
  assert.equal(fs.existsSync(outside),false);
  assert.match(host.record.Warnings[0],/delivery refused/);
  // Refusing the foreign path must not consume the delivery marker.
  host.cfg.handoffDirectory=path.join(state,'notices');
  host.notify('completed');
  assert.equal(fs.readdirSync(host.cfg.handoffDirectory).length,1);
 }finally{fs.rmSync(root,{recursive:true,force:true});}
});

test('a pending approval and a request dropped at close each leave one notice',async()=>{
 const root=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-approval-notice-')),id='CK-'+'7'.repeat(32),handoff=path.join(root,'handoff');
 fs.writeFileSync(path.join(root,id+'.json'),JSON.stringify({Owner:'beyin-codex-kanal-v1',Id:id,OwnerSession:'owner',Project:root,Turn:0,Status:'queued'}));
 const host=new ChannelHost({state:root,id,owner:'owner',command:process.execPath,args:[fileURLToPath(new URL('./fixtures/app-server.mjs',import.meta.url))],handoffDirectory:handoff});
 const notices=()=>fs.existsSync(handoff)?fs.readdirSync(handoff).filter(n=>n.endsWith('.json')).map(n=>JSON.parse(fs.readFileSync(path.join(handoff,n),'utf8'))):[];
 const open=word=>notices().filter(n=>n.status==='acik'&&n.question.includes(' '+word+';')).length;
 try{
  await host.start();const turn=host.dispatch({owner:'owner',method:'sor',text:'approval'});
  for(let i=0;i<200&&!host.approvals.size;i++)await new Promise(r=>setTimeout(r,10));
  assert.equal(open('approval-pending'),1);
  await host.dispatch({owner:'owner',method:'onay',requestId:'9001',decision:'decline'});await turn;assert.equal(open('approval-pending'),0);
  fs.writeFileSync(path.join(root,id,'commands','11111111-2222-4333-8444-555555555555.json'),JSON.stringify({owner:'owner',method:'sor',text:'late task'}));
  await host.close();assert.equal(open('request-dropped'),1);
 }finally{await host.close();fs.rmSync(root,{recursive:true,force:true});}
});
