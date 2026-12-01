const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');
(async () => {
  let installed, startup;
  const calls = [];
  const context = {URL, console, importScripts() {}, chrome: {runtime: {
    onMessage: {addListener() {}},
    onInstalled: {addListener(fn) { installed = fn; }},
    onStartup: {addListener(fn) { startup = fn; }},
    async sendNativeMessage(host, message) { calls.push({host, message}); return {connected: true}; }
  }}};
  vm.createContext(context);
  vm.runInContext(fs.readFileSync(path.join(__dirname, 'background.js'), 'utf8'), context);
  installed(); startup();
  await Promise.resolve();
  assert.equal(calls.length, 2);
  for (const call of calls) { assert.equal(call.host, 'local.prviewer'); assert.equal(call.message.operation, 'ping'); }
  context.chrome.runtime.sendNativeMessage = async () => { throw new Error('missing bridge'); };
  installed(); await Promise.resolve(); await Promise.resolve();
  console.log('PASS: Chrome setup/startup verifies the bridge; unavailable bridge is handled');
})().catch(error => { console.error(error); process.exitCode = 1; });
