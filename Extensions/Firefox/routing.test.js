const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
(async () => {
  let callback, sends=0;
  const storage = new Map();
  const location = {href:'https://github.com/example/project/pull/1?prviewer_browser=1#discussion_r1'};
  const context={URL,console,location,document:{},sessionStorage:{getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v),removeItem:k=>storage.delete(k)},history:{state:null,replaceState:(_state,_title,url)=>{location.href=url}},addEventListener:()=>{},MutationObserver:class{constructor(fn){callback=fn}observe(){}},browser:{runtime:{async sendMessage(){sends++;return {opened:true}}}}};
  context.window={top:null};context.window.top=context.window;
  vm.createContext(context);vm.runInContext(read('policy.js'),context);vm.runInContext(read('content.js'),context);
  assert.equal(sends,0); assert.equal(location.href,'https://github.com/example/project/pull/1#discussion_r1');
  location.href='https://github.com/example/project/pull/1';await callback();assert.equal(sends,0);
  location.href='https://github.com/example/project/pull/1?prviewer_open=1';await callback();assert.equal(sends,1);
  console.log('PASS: browser bypass persists in the tab; explicit Slack action overrides it');
})().catch(error=>{console.error(error);process.exitCode=1});
