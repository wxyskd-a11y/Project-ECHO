'use strict';
const assert = require('node:assert/strict');
require('../src/Echo.Desktop/live2d/claude-original.js');
const { bind, actions } = globalThis.EchoOriginal;

// Parameters of the single ArtMesh model. No replacement hand or face layers.
const limits = {
  AngleX: 30, AngleY: 20, AngleZ: 10, BodyAngleX: 10,
  EyeBallX: 1, EyeBallY: 1, EchoHair: 1, EchoHem: 1,
  EyeLOpen: 1, EyeROpen: 1, MouthOpenY: 1, Breath: 1
};
for (const fps of [30, 60, 120]) {
  let time = 0, tick, state = {};
  const values = {};
  const internalModel = {
    coreModel: {setParameterValueById(id, value) {
      const name = id.slice(5);
      const min = /Open|Breath/.test(name) ? 0 : -limits[name];
      assert.ok(value >= min && value <= limits[name], id + ' out of range');
      values[name] = value;
    }},
    on(event, fn) {assert.equal(event, 'afterMotionUpdate'); tick = fn;}
  };
  const driver = bind({internalModel}, {}, () => state, () => time);
  function advance(seconds) {
    for (let i = 0; i < Math.round(seconds * fps); ++i) {
      time += 1000 / fps;
      tick();
    }
  }
  // Let the initial idle pose settle before moving the cursor.
  advance(1);
  driver.setPointer(1, -0.5);
  driver.setPointer(Infinity, NaN);
  advance(0.1);
  assert.ok(values.EyeBallX > 0.5 && values.AngleX < 10);
  advance(0.7);
  assert.ok(values.AngleX > 16 && values.BodyAngleX > 2);
  assert.deepEqual(Object.keys(values).sort(), Object.keys(limits).sort());
  driver.play('wave');
  advance(0.1);
  assert.equal(driver.action, 'rest');
  for (const name of actions) {
    driver.play(name);
    const roll = values.AngleZ;
    advance(1 / fps);
    assert.ok(Math.abs(roll - values.AngleZ) < 1.5);
    advance(0.56);
    assert.equal(driver.action, name);
    if (name === 'wink') assert.ok(values.EyeLOpen < 0.05 && values.EyeROpen > 0.95);
    if (name === 'tilt') assert.ok(values.AngleZ > 4);
  }
  state = {thinking: true};
  advance(0.7);
  assert.equal(driver.action, 'think');
  state = {speaking: true};
  advance(0.62);
  assert.equal(driver.action, 'speak');
  assert.ok(values.MouthOpenY > 0);
  state = {mood: 'focus'};
  driver.play('wink');
  advance(0.62);
  assert.equal(driver.action, 'focus');
  state = {reducedMotion: true};
  advance(0.1);
  const rest = {...values};
  driver.play('tilt');
  advance(1);
  assert.deepEqual(values, rest);
  for (const [key, value] of Object.entries(values)) {
    assert.equal(value, /Eye[LR]Open/.test(key) ? 1 : 0);
  }
}
console.log('Echo single ArtMesh OK');
