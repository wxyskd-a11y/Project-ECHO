'use strict';
const assert = require('node:assert/strict');
require('../src/Echo.Desktop/live2d/claude-portrait.js');

const { bind, names, poses } = globalThis.EchoPortrait;
const hands = {
  rest: [0, 0], wave: [3, 0], think: [2, 0], heart: [0, 1],
  tuck: [0, 2], fold: [1, 0], stretch: [0, 0], bloom: [3, 1]
};
for (const fps of [30, 60, 120]) {
  let clock = 0, state = {}, update;
  const values = {};
  const internalModel = {
    on(event, callback) {
      assert.equal(event, 'afterMotionUpdate');
      update = callback;
    },
    coreModel: {
      setParameterValueById(id, value) {
        assert.ok(Number.isFinite(value), id);
        values[id] = value;
      }
    }
  };
  const driver = bind({internalModel}, {}, () => state, () => clock);
  const advance = seconds => {
    for (let i = 0; i < Math.round(fps * seconds); i++) {
      clock += 1000 / fps;
      update();
    }
  };
  driver.setPointer(1, 0.3);
  driver.setPointer(NaN, Infinity);
  advance(0.1);
  assert.ok(values.ParamEyeBallX / 0.65 > values.ParamAngleX / 22);
  advance(0.8);
  assert.ok(values.ParamAngleX > 18 && values.ParamBodyAngleX > 4);
  for (const [pose, target] of Object.entries(poses)) {
    driver.play(pose);
    const before = values.ParamEchoElbowR;
    advance(1 / fps);
    assert.ok(Math.abs(values.ParamEchoElbowR - before) < 5, pose + ' snapped');
    advance(1.55);
    assert.equal(driver.action, pose);
    assert.equal(driver.bloomTime > 0, pose === 'bloom');
    assert.deepEqual([values.ParamEchoHandR, values.ParamEchoHandL], hands[pose], pose);
    names.forEach((joint, index) => {
      const tolerance = pose === 'wave' && joint === 'WristR' ? 20 : 6;
      assert.ok(Math.abs(values['ParamEcho' + joint] - target[index]) < tolerance, pose + ' ' + joint);
    });
    if (pose === 'wave') {
      const wrist = values.ParamEchoWristR;
      advance(0.4);
      assert.ok(Math.abs(values.ParamEchoWristR - wrist) > 5);
    }
  }
  // A raised hand must travel directly to the chin, without dropping to rest.
  state = {thinking: true};
  for (let i = 0; i < fps; i++) {
    advance(1 / fps);
    assert.ok(values.ParamEchoElbowR < -150);
  }
  assert.equal(driver.action, 'think');
  state = {speaking: true};
  advance(0.55);
  assert.equal(driver.action, 'heart');
  assert.ok(values.ParamMouthOpenY > 0 && [...'AIUEO'].some(key => values['Param' + key] > 0));
  state = {mood: 'focus'};
  driver.play('wave');
  advance(1.4);
  assert.equal(driver.action, 'fold');
  state = {reducedMotion: true};
  advance(0.1);
  const rest = {...values};
  driver.play('bloom');
  advance(1);
  assert.deepEqual(values, rest);
  assert.equal(driver.action, 'rest');
  assert.equal(values.ParamAngleX, 0);
  assert.equal(values.ParamEyeLOpen, 1);
  assert.equal(values.ParamEchoRibbon, 0);
  assert.equal(values.ParamEchoElbowR, 0);
}
console.log('Echo Portrait OK');
