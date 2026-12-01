const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
(async () => {
  for (const scenario of [
    {opened:true, url:'https://github.com/example/project/pull/1', closed:true},
    {opened:false, url:'https://github.com/example/project/pull/1', closed:false},
    {opened:true, url:'https://github.com/example/project/pull/2', closed:false},
    {opened:true, url:'https://github.com/example/project/pull/1?prviewer_browser=1', closed:false},
    {opened:true, url:'https://example.com', closed:false},
    {opened:true, paused:true, url:'https://github.com/example/project/pull/1', closed:false},
    {opened:true, paused:true, explicit:true, url:'https://github.com/example/project/pull/1', closed:true},
  ]) {
    let listener, closed=false;
    const context={URL,console,browser:{runtime:{onMessage:{addListener:fn=>listener=fn},sendNativeMessage:async()=>({opened:scenario.opened})},storage:{local:{get:async()=>({autoOpen:!scenario.paused})}},tabs:{get:async()=>({url:scenario.url}),remove:async id=>{assert.equal(id,42);closed=true}}}};
    vm.createContext(context);
    for (const file of ['policy.js','background.js']) vm.runInContext(fs.readFileSync(path.join(__dirname,file),'utf8'),context);
    await listener({type:'openPR',url:'https://github.com/example/project/pull/1',explicit:scenario.explicit},{url:'https://github.com/example/project/pull/1',tab:{id:42}});
    assert.equal(closed,scenario.closed,JSON.stringify(scenario));
  }
  console.log('PASS: successful handoff closes only the matching tab; failed, paused, bypassed and changed tabs stay open');
})().catch(error=>{console.error(error);process.exitCode=1});
