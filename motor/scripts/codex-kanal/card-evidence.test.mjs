import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { appendCardEvidence } from './card-evidence.mjs';

test('card evidence calls add-evidence with worker status and masked first 600 characters', () => {
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'beyin-card-'));
  try {
    const seen=path.join(dir,'args.json');
    const board=path.join(dir,'stub.mjs');
    fs.writeFileSync(board,`import fs from 'node:fs'; fs.writeFileSync(${JSON.stringify(seen)}, JSON.stringify(process.argv.slice(2)));`);
    const result=appendCardEvidence({board,state:path.join(dir,'board.json'),task:'TASK-77',worker:'CK-abc',status:'completed',answer:'token=topsecret '+('x'.repeat(700))});
    assert.equal(result.ok,true);
    const args=JSON.parse(fs.readFileSync(seen,'utf8'));
    assert.equal(args[0],'add-evidence');
    assert.equal(args[args.indexOf('--task')+1],'TASK-77');
    const evidence=args[args.indexOf('--evidence')+1];
    assert.match(evidence,/CK-abc; status completed;/);
    assert.doesNotMatch(evidence,/topsecret/);
    assert.ok(evidence.length < 650);
  } finally { fs.rmSync(dir,{recursive:true,force:true}); }
});
