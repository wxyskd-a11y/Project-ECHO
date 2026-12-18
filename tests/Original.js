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

// Rich rigs own all non-physics parameters. The second event fires after the
// native solver, so record its writes separately from the animation pass.
const richPhysics = ['HairFront','HairSideL','HairSideR','HairBackL','HairBackR','HairY',
  'Ribbon','Sash','Skirt','SleeveR','SleeveL','EyeBounceL','EyeBounceR'].map(k => 'Phys' + k);
function richStage(fps, folded) {
  let time = 0, state = {}, native = false;
  const events = {}, values = {}, overrides = {};
  const expected = {...limits, AngleZ:15, BodyAngleY:10, BodyAngleZ:10, EchoBow:1, EchoSkirt:1,
    MouthForm:.85, MouthOpenY:.9, EyeLSmile:1, EyeRSmile:1, Cheek:1,
    BrowLY:1, BrowRY:1, BrowLAngle:1, BrowRAngle:1};
  const joints = folded ? ['JoinX','JoinY','Grip','FoldR','FoldL'] :
    ['Rest','Clavicle','UpperArm','Elbow','Reach','Wrist','Sleeve','Hand'].flatMap(k => [k+'R',k+'L']).concat('HandOpenR');
  for (const joint of joints) expected['Echo' + joint] = 1;
  const internalModel = {
    on(event, fn) { events[event] = fn; },
    coreModel: {setParameterValueById(id, value) {
      const key = id.slice(5);
      if (native) {
        assert.ok(state.reducedMotion && richPhysics.includes(key), key);
        assert.equal(value, 0);
        overrides[key] = value;
        return;
      }
      const min = /Open|Smile|Cheek|Breath|Bow|Skirt/.test(key) ? 0 : -expected[key];
      assert.ok(value >= min && value <= expected[key], key + '=' + value);
      values[key] = value;
    }}
  };
  const driver = bind({internalModel}, {folded, arms:!folded, rich:true}, () => state, () => time);
  function advance(seconds, test) {
    for (let i = 0; i < Math.round(seconds * fps); i++) {
      time += 1000 / fps;
      events.afterMotionUpdate();
      native = true;
      events.beforeModelUpdate();
      native = false;
      if (test) test(values);
    }
  }
  advance(1);
  assert.deepEqual(Object.keys(values).sort(), Object.keys(expected).sort());
  return {driver, values, advance, overrides, set: next => { state = next; }};
}

for (const folded of [false, true]) for (const fps of [24, 30, 60, 120]) {
  const {driver, values:v, advance, overrides, set} = richStage(fps, folded);
  const rest = folded ? () => {} : hanging;
  const idle = [];
  advance(4, x => { rest(x); idle.push({...x}); });
  for (const key of ['BodyAngleX','BodyAngleY','BodyAngleZ','Breath','EchoBow','EyeBallX','EyeBallY']) {
    const series = idle.map(x => x[key]);
    assert.ok(Math.max(...series) - Math.min(...series) > .01, key);
  }
  driver.setPointer(1, -1);
  advance(.09, rest);
  assert.ok(v.EyeBallX > .6 && v.AngleX < 14 && v.BodyAngleX < 3);
  advance(.83, rest);
  assert.ok(v.AngleX > 20 && v.BodyAngleX > 3 && v.AngleY > 13);
  set({speaking:true});
  const speech = [];
  advance(3, x => { rest(x); speech.push({...x}); });
  assert.ok(speech.some(x => x.MouthOpenY > .68 && x.MouthForm > .4 && x.BrowLY > .1));
  assert.ok(speech.some(x => x.MouthOpenY > .49 && x.MouthForm < -.55));
  assert.ok(speech.slice(Math.ceil(2.55 * fps), Math.floor(2.8 * fps)).every(x => x.MouthOpenY < .01));
  assert.ok(v.Cheek > .1 && v.EyeLSmile > .15);
  set({thinking:true});
  advance(1, rest);
  assert.ok(v.EyeBallX < -.3 && v.EyeBallY > .2 && v.MouthForm < -.2 && v.BrowRAngle > .2);
  set({mood:'focus', speaking:true});
  advance(1, rest);
  assert.equal(driver.action, 'focus');
  assert.ok(v.MouthOpenY < .01 && v.BrowLY < 0);
  set({mode:'silent'});
  advance(1.5, rest);
  assert.ok(Math.abs(v.BodyAngleZ) < .8);
  set({mode:'active'});
  advance(1, rest);
  assert.ok(v.MouthForm > .22);
  set({});
  for (const name of [...actions, ...(folded ? ['settle','curtsy'] : armActions)]) {
    driver.play(name);
    advance(name === 'wink' ? .56 : name === 'nod' ? .42 : 1.12);
    assert.equal(driver.action, name);
    if (actions.includes(name)) rest(v);
    if (name === 'wink') {
      assert.ok(v.EyeLOpen < .05 && v.EyeROpen > .95 && v.Cheek > .5 && v.BrowLY > v.BrowRY);
    }
    if (name === 'tilt') assert.ok(v.AngleZ > 6 && v.BrowRY > .35);
    if (name === 'nod') assert.ok(v.AngleY < -5 && v.MouthForm > .28);
    if (name === 'shake') assert.ok(v.BrowLAngle > .2 && v.MouthForm < 0);
    if (name === 'listen') assert.ok(v.EyeBallX < -.3 && v.EyeBallY > .2 && v.MouthForm < 0);
    if (name === 'stretch') assert.ok(v.EyeROpen < .05 && v.EyeLSmile > .5);
    if (name === 'welcome') {
      for (const side of ['L','R']) {
        assert.ok(v['EchoUpperArm'+side] > .78 && v['EchoElbow'+side] > .43 && v['EchoRest'+side] < .17);
      }
      assert.ok(v.MouthOpenY > .55 && v.Cheek > .39);
    }
    if (name.startsWith('offer')) {
      const side = name.slice(-1);
      assert.ok(v['EchoElbow'+side] > .72 && v['EchoWrist'+side] > .77 && v['EchoReach'+side] > .88);
      assert.ok(v['EchoRest'+(side === 'L' ? 'R' : 'L')] > .99);
      assert.ok(v.EyeBallX * (side === 'L' ? 1 : -1) > .38 && v.MouthForm > .5);
    }
    if (name === 'settle') assert.ok(v.EchoGrip > .75 && v.EchoJoinY > .55 && v.Cheek > .3);
    if (name === 'curtsy') assert.ok(v.EchoBow > .9 && v.EchoSkirt > (folded ? .3 : .75) && v.EyeLOpen < .08 && v.EyeROpen < .08 && v.MouthForm > .4);
    advance(3.2);
    if (name === 'curtsy') assert.ok(v.EchoSkirt < .02);
    rest(v);
  }
  assert.deepEqual(overrides, {});
  driver.play(folded ? 'settle' : 'welcome');
  advance(.94);
  set({reducedMotion:true});
  advance(1 / fps);
  assert.deepEqual(Object.keys(overrides).sort(), [...richPhysics].sort());
  const frozen = {...v};
  rest(v);
  driver.play('shake');
  advance(2);
  assert.deepEqual(v, frozen);
  set({speaking:true});
  advance(1, rest);
  assert.ok(v.MouthOpenY > 0);
}
console.log('Echo rich Relaxed and Folded channels, speech, gestures and physics ownership OK');

// Phase 2B living companion tests: wave, heart, pet affection streak, joy, shy, 7 emotions, snapshot/hydrate.
const { richActions, richArmActions, emotions } = globalThis.EchoOriginal;
assert.ok(richActions.includes('pet') && richActions.includes('joy') && richActions.includes('shy') &&
  richActions.includes('pray') && richActions.includes('cheer') && richActions.includes('giggle') &&
  richActions.includes('peek') && richActions.includes('sigh'));
assert.ok(richArmActions.includes('wave') && richArmActions.includes('waveBoth') && richArmActions.includes('heart'));
assert.deepEqual([...emotions].sort(), ['angry','focus','happy','sad','shy','smile','surprised']);

for (const folded of [false, true]) for (const fps of [24, 30, 60, 120]) {
  const {driver, values:v, advance, set} = richStage(fps, folded);
  const rest = folded ? () => {} : hanging;

  // All 7 emotion overlays (idle + speaking overlay)
  for (const emo of emotions) {
    set({emotion: emo});
    advance(0.8, rest);
    if (emo === 'happy') assert.ok(v.EyeLSmile > 0.5 && v.MouthForm > 0.5 && v.Cheek > 0.35);
    if (emo === 'shy') assert.ok(v.Cheek > 0.6 && v.BrowLAngle > 0.25);
    if (emo === 'surprised') assert.ok(v.BrowLY > 0.5 && v.MouthOpenY > 0.35 && v.MouthForm < -0.3);
    if (emo === 'sad') assert.ok(v.BrowLAngle > 0.45 && v.MouthForm < -0.25);
    if (emo === 'angry') assert.ok(v.BrowLAngle < -0.4 && v.BrowLY < -0.2);
    if (emo === 'focus') assert.ok(v.BrowLY < 0 && v.MouthOpenY < 0.05);
  }
  set({emotion: 'happy', speaking: true});
  advance(0.6, rest);
  assert.ok(v.MouthOpenY > 0 && v.EyeLSmile > 0.4 && v.Cheek > 0.35);

  // Consecutive head-petting affection streak (1 -> 2 -> 3)
  set({});
  driver.play('pet');
  advance(0.95, rest);
  assert.equal(driver.action, 'pet');
  assert.equal(driver.affection, 1);
  const cheek1 = v.Cheek;
  assert.ok(v.EyeLOpen < 0.08 && v.EyeROpen < 0.08 && v.EyeLSmile > 0.6);
  driver.play('pet');
  advance(0.95, rest);
  assert.equal(driver.affection, 2);
  assert.ok(v.Cheek >= cheek1 - 0.02 && v.Cheek > 0.65);
  driver.play('pet');
  advance(0.95, rest);
  assert.equal(driver.affection, 3);
  assert.ok(v.Cheek > 0.78);
  advance(3.2, rest);

  // Joy & Shy gestures
  driver.play('joy');
  advance(0.9, rest);
  assert.equal(driver.action, 'joy');
  assert.ok(v.EyeLSmile > 0.5 && v.MouthForm > 0.4);
  advance(3.2, rest);

  driver.play('shy');
  advance(0.9, rest);
  assert.equal(driver.action, 'shy');
  assert.ok(v.Cheek > 0.65 && v.AngleY < -2);
  advance(3.2, rest);

  // Relaxed-only wave & heart gestures + hierarchical arcs, palm/wrist follow-through, and smooth return to rest
  if (!folded) {
    driver.play('wave');
    advance(0.25);
    assert.ok(v.EchoClavicleR > v.EchoElbowR && v.EchoWristR < -0.08, 'wave onset lag & wrist drag');
    const waveFrames = [];
    advance(0.70, x => waveFrames.push({...x})); // t = 0.95s
    assert.equal(driver.action, 'wave');
    assert.ok(v.EchoUpperArmR > 0.45 && v.EchoElbowR > 0.75 && v.EchoRestR < 0.15 && v.EchoRestL > 0.99 && v.EchoHandOpenR === 0);
    advance(0.95, x => waveFrames.push({...x})); // t = 1.90s
    const wavePlateau = waveFrames.slice(Math.round(0.45 * fps));
    const span = key => Math.max(...wavePlateau.map(x => x[key])) - Math.min(...wavePlateau.map(x => x[key]));
    assert.ok(span('EchoElbowR') > 0.08, 'wave forearm sway');
    assert.ok(span('EchoWristR') > 0.70, 'wave wrist sweep');
    assert.ok(Math.max(...wavePlateau.map(x => x.EchoHandR)) > 0.75 && span('EchoHandR') > 0.12, 'wave open hand pulse');
    assert.ok(Math.max(...wavePlateau.map(x => x.EchoSleeveR)) > 0.08 && Math.min(...wavePlateau.map(x => x.EchoSleeveR)) < -0.08, 'wave sleeve trail');
    advance(1.65); // t = 3.55s
    hanging(v);

    driver.play('waveBoth');
    advance(0.95);
    assert.equal(driver.action, 'waveBoth');
    assert.ok(v.EchoUpperArmR > 0.45 && v.EchoElbowR > 0.75 && v.EchoRestR < 0.15, 'waveBoth right arm');
    assert.ok(v.EchoUpperArmL > 0.40 && v.EchoElbowL > 0.65 && v.EchoRestL < 0.25, 'waveBoth left arm');
    advance(2.65);
    hanging(v);

    const clavBeforeHeart = v.EchoClavicleR;
    driver.play('heart');
    advance(0.25);
    assert.ok(v.EchoClavicleR > clavBeforeHeart + 0.08 && v.EchoReachR > 0.05 && v.EchoWristR > 0.08 && v.EchoHandR > 0.06, 'heart curved entry arc');
    advance(0.70); // t = 0.95s
    assert.equal(driver.action, 'heart');
    assert.ok(v.EchoUpperArmR < -0.7 && v.EchoElbowR < -0.7 && v.EchoReachR > 0.75 && v.EchoRestL > 0.99);
    const heartHold = [];
    advance(0.55, x => heartHold.push({...x})); // t = 1.50s
    assert.ok(Math.min(...heartHold.map(x => x.EchoHandOpenR)) > 0.95, 'heart five-finger open hand engaged');
    assert.ok(Math.max(...heartHold.map(x => x.EchoHandR)) > 0.22 && Math.min(...heartHold.map(x => x.EchoWristR)) < -0.18, 'heart open palm settle');
    assert.ok(Math.max(...heartHold.map(x => x.EchoClavicleR)) - Math.min(...heartHold.map(x => x.EchoClavicleR)) > 0.008, 'heart breathing micro-motion');
    advance(2.05); // t = 3.55s
    assert.ok(v.EchoHandOpenR < 0.01, 'heart hand returns to relaxed');
    hanging(v);
  }

  // Universal new rich actions across both Folded and Relaxed stances: pray, cheer, giggle, peek, sigh
  driver.play('pray');
  advance(0.95);
  assert.equal(driver.action, 'pray');
  assert.ok(v.EyeLOpen < 0.15 && v.EyeROpen < 0.15 && v.EyeLSmile > 0.55);
  if (folded) assert.ok(v.EchoJoinY > 0.6 && v.EchoGrip > 0.55);
  else assert.ok(v.EchoUpperArmR < -0.65 && v.EchoUpperArmL < -0.60 && v.EchoHandOpenR > 0.9);
  advance(2.65);
  rest(v);

  driver.play('cheer');
  advance(0.95);
  assert.equal(driver.action, 'cheer');
  assert.ok(v.EyeLSmile > 0.6 && v.MouthOpenY > 0.45);
  if (folded) assert.ok(v.EchoJoinY > 0.4 && v.EchoGrip > 0.45);
  else assert.ok(v.EchoUpperArmR > 0.55 && v.EchoUpperArmL > 0.50 && v.EchoHandR > 0.65 && v.EchoHandL > 0.60);
  advance(2.65);
  rest(v);

  driver.play('giggle');
  advance(0.95);
  assert.equal(driver.action, 'giggle');
  assert.ok(v.EyeLOpen < 0.25 && v.EyeLSmile > 0.7 && v.Cheek > 0.6);
  if (!folded) assert.ok(v.EchoUpperArmR < -0.65 && v.EchoHandOpenR > 0.9);
  advance(2.65);
  rest(v);

  driver.play('peek');
  advance(0.95);
  assert.equal(driver.action, 'peek');
  assert.ok(v.AngleZ > 7 && v.EchoBow > 0.15 && v.BrowLY > 0.35);
  advance(2.65);
  rest(v);

  driver.play('sigh');
  advance(0.72);
  assert.equal(driver.action, 'sigh');
  assert.ok(v.Breath > 0.65);
  advance(0.78);
  assert.ok(v.AngleY < -2 && v.EchoBow > 0.12);
  advance(2.15);
  rest(v);

  // Snapshot / Hydrate preserves pose & affection across stance crossfade
  set({emotion: 'shy'});
  driver.setPointer(0.6, -0.3);
  advance(0.5, rest);
  const snap = driver.snapshot();
  const other = richStage(fps, !folded);
  other.set({emotion: 'shy'});
  other.driver.hydrate(snap);
  other.advance(1 / fps);
  assert.ok(Math.abs(other.values.AngleX - v.AngleX) < 3.5);
  assert.ok(Math.abs(other.values.EyeBallX - v.EyeBallX) < 0.15);
}

// 3-stage physical stance transitions: Folded <-> Relaxed anticipation, pre-posed hand-off, and smooth settle.
for (const fps of [30, 60]) {
  // 1) Folded -> Relaxed (unfold-out -> unfold-in)
  const fOut = richStage(fps, true);
  fOut.advance(0.4);
  fOut.driver.beginTransition('unfold-out', { duration: 0.30 });
  fOut.advance(0.20);
  assert.ok(fOut.values.EchoJoinY < -0.22 && fOut.values.EchoGrip < -0.22 && fOut.values.EchoFoldR < -0.2);

  const rIn = richStage(fps, false);
  rIn.driver.hydrate(fOut.driver.snapshot());
  rIn.driver.beginTransition('unfold-in', { duration: 0.50, prepose: true });
  rIn.advance(1 / fps);
  assert.ok(rIn.values.EchoUpperArmR < -0.35 && rIn.values.EchoUpperArmL < -0.35 &&
    rIn.values.EchoElbowR < -0.45 && rIn.values.EchoReachR > 0.25 && rIn.values.EchoRestR < 0.6);
  rIn.advance(0.95);
  hanging(rIn.values);

  // 2) Relaxed -> Folded (fold-out -> fold-in)
  const rOut = richStage(fps, false);
  rOut.advance(0.4, hanging);
  rOut.driver.beginTransition('fold-out', { duration: 0.30 });
  rOut.advance(0.22);
  assert.ok(rOut.values.EchoUpperArmR < -0.25 && rOut.values.EchoUpperArmL < -0.25 &&
    rOut.values.EchoElbowR < -0.35 && rOut.values.EchoReachR > 0.2);

  const fIn = richStage(fps, true);
  fIn.driver.hydrate(rOut.driver.snapshot());
  fIn.driver.beginTransition('fold-in', { duration: 0.56, prepose: true });
  fIn.advance(1 / fps);
  assert.ok(fIn.values.EchoJoinY < -0.3 && fIn.values.EchoGrip < -0.3);
  fIn.advance(1.0);
  assert.ok(Math.abs(fIn.values.EchoJoinY) < 0.2 && Math.abs(fIn.values.EchoGrip) < 0.2);

  // 3) Reduced motion ignores transitions safely
  const rm = richStage(fps, false);
  rm.set({ reducedMotion: true });
  rm.driver.beginTransition('fold-out');
  rm.advance(0.3);
  hanging(rm.values);
}
console.log('Echo Phase 2B emotions, petting affection, wave/heart/joy/shy, crossfade hydrate and stance transitions OK');
