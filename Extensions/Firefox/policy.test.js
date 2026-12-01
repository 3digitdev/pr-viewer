const assert = require('node:assert/strict');
require('./policy.js');
const parse = PRViewerPolicy.parse;
assert.equal(parse('https://github.com/example/project/pull/123/files#diff-a').canonical, 'https://github.com/example/project/pull/123');
assert.equal(parse('https://github.com/example/project/pull/1?prviewer_open=1').explicit, true);
const bypass = parse('https://github.com/example/project/pull/1?x=y&prviewer_browser=1#discussion_r1');
assert.equal(bypass.bypass, true); assert.equal(bypass.clean, 'https://github.com/example/project/pull/1?x=y#discussion_r1');
for (const value of ['https://evil.test/example/project/pull/1','https://github.com.evil.test/example/project/pull/1','https://user@github.com/example/project/pull/1','https://github.com/example/project/issues/1','https://github.com/example/project/pull/0','https://github.com/example/project/pull/9007199254740992','file:///a/b/pull/1']) assert.equal(parse(value), null);
console.log('PASS: Firefox URL routing and browser-bypass policy');
