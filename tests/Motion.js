'use strict';
const assert = require('node:assert/strict');
require('../src/Echo.Desktop/live2d/motion.js');
const { Motion, solve } = globalThis.EchoMotion;

// Reconstruct wrist position for both elbow directions, including unreachable inputs.
for (const bend of [-1, 1]) {
  for (const [x,y] of [[83,28],[-224,-15],[92,301],[0,0],[900,900]]) {
    const {a,b,upper,lower} = solve(x,y,bend);
    const rx = upper * Math.sin(a) + lower * Math.sin(b);
    const ry = upper * Math.cos(a) + lower * Math.cos(b);
    assert.ok(Number.isFinite(rx + ry));
    if (Math.hypot(x,y) > 40 && Math.hypot(x,y) < 462) {
      assert.ok(Math.hypot(rx-x, ry-y) < 1e-6);
    }
  }
}

for (const fps of [20, 60, 120]) {
  const m = new Motion();
  const tick = state => m.update(1/fps, state, 1);
  tick({});
  assert.equal(m.current, 'wave');
  assert.ok(m.body > 0 && m.body < 1);
  for (const name of ['wave','tuck','fold','think','heart','stretch']) {
    m.play(name);
    for (let i = 0; i < fps; ++i) {
      tick({});
      assert.equal(m.current, name);
      for (const arm of m.arms) {
        assert.ok(Number.isFinite(arm.a+arm.b+arm.wrist));
        assert.ok(arm.upper >= 221 && arm.upper <= 252 && arm.lower >= 210 && arm.lower <= 238);
      }
    }
  }
  tick({thinking:true});
  assert.equal(m.current, 'think');
  tick({speaking:true});
  assert.equal(m.current, 'heart');
  tick({speaking:true,mood:'focus'});
  assert.equal(m.current, 'fold');
  tick({reducedMotion:true});
  assert.equal(m.current, 'rest');
  assert.equal(m.shift, 0);
  const frozen = JSON.stringify(m.arms);
  for (let i = 0; i < fps; ++i) tick({reducedMotion:true});
  assert.equal(JSON.stringify(m.arms), frozen);
}
console.log('Echo Motion OK');
