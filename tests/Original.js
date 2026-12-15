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

// The optional articulated version is still a single drawable. Rest=1 places
// the hands by the dress. Only an explicit gesture may leave that posture.
const { armActions } = globalThis.EchoOriginal;
function armStage(fps, settings = {arms: true}) {
  const values = {};
  let clock = 0, state = {}, tick;
  const internalModel = {
    coreModel: {setParameterValueById(id, value) {
      assert.ok(Number.isFinite(value), id);
      if (id.startsWith('ParamEcho')) assert.ok(Math.abs(value) <= 1, id);
      values[id.slice(5)] = value;
    }},
    on(_, fn) { tick = fn; }
  };
  const driver = bind({internalModel}, settings, () => state, () => clock);
  function advance(seconds, check) {
    for (let i = 0; i < Math.round(seconds * fps); i++) {
      clock += 1000 / fps;
      tick();
      if (check) check(values);
    }
  }
  return {driver, values, advance, set: next => { state = next; }};
}

function hanging(values) {
  for (const side of ['R', 'L']) {
    assert.ok(values['EchoRest' + side] > 0.99);
    assert.ok(Math.abs(values['EchoUpperArm' + side]) < 0.14);
    assert.ok(Math.abs(values['EchoElbow' + side]) < 0.14);
    assert.ok(Math.abs(values['EchoReach' + side]) < 0.02);
  }
}

for (const fps of [24, 30, 60, 120]) {
  const {driver, values, advance, set} = armStage(fps);
  for (const state of [{}, {speaking: true}, {thinking: true}, {mood: 'focus'}, {mode: 'silent'}]) {
    set(state);
    driver.setPointer(1, -1);
    advance(6, hanging);
  }
  set({});
  for (const name of armActions) {
    driver.play(name);
    advance(1);
    assert.equal(driver.action, name);
    if (name === 'welcome') {
      assert.ok(values.EchoRestR < 0.25 && values.EchoRestL < 0.25);
    }
    if (name === 'offerR' || name === 'offerL') {
      const side = name.slice(-1);
      assert.ok(values['EchoElbow' + side] > 0.4);
      assert.ok(values['EchoRest' + (side === 'R' ? 'L' : 'R')] > 0.99);
    }
    if (name === 'curtsy') assert.ok(values.EchoBow > 0.6);
    advance(1.95);
    hanging(values);
    advance(0.7, hanging);
    assert.equal(driver.action, 'rest');
  }

  driver.play('welcome');
  advance(0.96);
  const start = values.EchoRestR;
  set({speaking: true});
  advance(1 / fps);
  assert.ok(Math.abs(values.EchoRestR - start) < 0.14, 'abrupt interruption');
  advance(0.95);
  advance(4, hanging);
  set({});
  driver.play('offerL');
  advance(0.95);
  set({reducedMotion: true});
  advance(1 / fps);
  hanging(values);
  const frozen = {...values};
  advance(1);
  assert.deepEqual(values, frozen);
}
console.log('Echo arm gestures and return to rest OK');

for (const fps of [24, 30, 60, 120]) {
  const {driver, values, advance, set} = armStage(fps, {folded: true});
  const contact = ['EchoJoinX', 'EchoJoinY', 'EchoFoldR', 'EchoFoldL', 'EchoGrip'];
  driver.play('welcome');
  advance(1);
  assert.equal(driver.action, 'rest');
  assert.deepEqual(Object.keys(values).sort(), [...Object.keys(limits), 'EchoBow', ...contact].sort());
  driver.play('settle');
  advance(0.95);
  assert.ok(values.EchoGrip > 0.42 && values.EchoJoinY > 0.4);
  const start = values.EchoJoinY;
  driver.play('curtsy');
  advance(1 / fps);
  assert.ok(Math.abs(values.EchoJoinY - start) < 0.12);
  advance(1);
  assert.ok(values.EchoBow > 0.7);
  set({speaking: true});
  driver.play('offerL');
  advance(1);
  assert.equal(driver.action, 'speak');
  assert.ok(values.EchoBow < 0.01);
  set({reducedMotion: true});
  advance(1 / fps);
  for (const key of contact) assert.equal(values[key], 0);
}
console.log('Echo folded hands OK');
