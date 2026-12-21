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
// A short target must still leave room for the inside of the elbow.
for (const [upper, lower, minAngle] of [[238, 205, 60], [182, 215, 68]]) {
  const m = new Motion({heart: {upper, lower, x: 10, y: 25, minAngle}});
  m.play('heart');
  for (let i = 0; i < 120; i++) {
    m.update(1/60, {}, 0);
    const arm = m.arms[1];
    assert.ok(arm.a < 0 && arm.a > -Math.PI / 2 && arm.b > arm.a);
    assert.ok(180 - (arm.b - arm.a) * 180 / Math.PI >= minAngle - .01);
  }
  assert.ok(Math.abs(m.arms[1].upper - upper) < .01 && Math.abs(m.arms[1].lower - lower) < .01);
}
console.log('Echo Motion OK');

require('../src/Echo.Desktop/live2d/claude-cubism.js');
const { bind, poses } = globalThis.EchoCubism;
for (const fps of [30, 60, 120]) {
  let time = 0, tick, state = {};
  const values = {};
  const internalModel = {
    coreModel: { setParameterValueById(id, v) {
      assert.ok(Number.isFinite(v), id);
      values[id] = v;
    }},
    on(event, cb) { assert.equal(event, 'afterMotionUpdate'); tick = cb; }
  };
  const rig = bind({internalModel}, {}, () => state, () => time);
  const advance = seconds => {
    for (let i=0; i<Math.round(fps*seconds); i++) {
      time += 1000/fps;
      tick();
    }
  };
  rig.setPointer(1, -0.5);
  advance(0.1);
  assert.ok(values.ParamEyeBallX/0.65 > values.ParamAngleX/22);
  advance(0.8);
  assert.ok(values.ParamAngleX > 18 && values.ParamBodyAngleX > 4);
  // Living idle contrapposto & shoulder/blush channels should stay active outside reducedMotion.
  assert.ok(Math.abs(values.ParamBodyAngleY) > 0.05 && Math.abs(values.ParamBodyAngleZ) > 0.05);
  assert.ok(Math.abs(values.ParamBodyLean) > 0.01 && values.ParamCheek > 0.05);
  assert.ok(Math.abs(values.ParamEchoShoulderUpR) > 0.05);
  const handExpect = {
    rest: [0, 0], bloom: [1, 1], wave: [1, 0], fold: [0, 0],
    think: [-1, 0], heart: [0, 1], tuck: [0, -1], stretch: [0, 0]
  };
  for (const name of Object.keys(poses)) {
    rig.play(name);
    advance(1.5);
    assert.equal(rig.action, name);
    const [expectR, expectL] = handExpect[name];
    assert.ok(Math.abs(values.ParamEchoHandR - expectR) < 0.08, `${name} HandR=${values.ParamEchoHandR}`);
    assert.ok(Math.abs(values.ParamEchoHandL - expectL) < 0.08, `${name} HandL=${values.ParamEchoHandL}`);
    assert.ok(Math.abs(values.ParamEchoElbowR-poses[name][1]) < 20);
    assert.equal(rig.bloomTime > 0, name==='bloom');
    if (name === 'stretch') assert.ok(values.ParamEchoShoulderUpR > 4 && values.ParamEchoShoulderUpL > 4);
    if (name === 'tuck') assert.ok(values.ParamCheek > 0.4);
  }
  state = {thinking:true};
  advance(1);
  assert.equal(rig.action,'think');
  state = {speaking:true};
  advance(0.4);
  assert.equal(rig.action,'heart');
  assert.ok(values.ParamMouthOpenY>0);
  assert.ok((values.ParamA + values.ParamE + values.ParamI + values.ParamO + values.ParamU) > 0);
  state = {mood:'focus'};
  advance(1);
  assert.equal(rig.action,'fold');
  state = {reducedMotion:true};
  advance(0.1);
  rig.play('bloom');
  const frozen = {...values};
  advance(1);
  assert.deepEqual(values,frozen);
  assert.equal(rig.action,'rest');
  assert.equal(values.ParamAngleX,0);
  assert.equal(values.ParamEchoElbowR,0);
  assert.equal(values.ParamEchoShoulderUpR,0);
  assert.equal(values.ParamCheek,0);
}
console.log('Echo Cubism OK');

require('./Portrait.js');
require('./Original.js');
