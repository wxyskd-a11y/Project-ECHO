'use strict';
const assert = require('node:assert/strict');
require(process.argv.includes('--web') ? '../site/live2d/claude-original.js' : '../src/Echo.Desktop/live2d/claude-original.js');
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
function richStage(fps, folded, persona) {
  let time = 0, state = {}, native = false;
  const events = {}, values = {}, overrides = {};
  const expected = {...limits, AngleZ:15, BodyAngleY:10, BodyAngleZ:10, EchoBow:1, EchoSkirt:1,
    MouthForm:.85, MouthOpenY:.9, EyeLSmile:1, EyeRSmile:1, Cheek:1,
    BrowLY:1, BrowRY:1, BrowLAngle:1, BrowRAngle:1};
  const joints = folded ? ['JoinX','JoinY','Grip','FoldR','FoldL'] :
    ['Rest','Clavicle','UpperArm','Elbow','Reach','Wrist','Sleeve','Hand'].flatMap(k => [k+'R',k+'L']).concat('HandOpenR');
  if (persona === 'kurisu' && !folded) joints.push('ContactR', 'ContactL', 'ChestR', 'DrapeR');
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
  const driver = bind({internalModel}, {persona, folded, arms:!folded, rich:true}, () => state, () => time);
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
    if (emo === 'angry') assert.ok(v.EyeLOpen <= .88 && v.EyeROpen <= .88);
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
    assert.ok(waveFrames.every(x => x.EchoUpperArmR < .60 && x.EchoReachR < .20), 'compact wave');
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

// Both hosts use the same stance-specific face despite their different idle labels.
for (const fps of [24, 60, 120]) {
  for (const emotion of ['', 'smile']) {
    const pose = richStage(fps, true, 'kurisu');
    pose.set({emotion});
    pose.advance(.45);
    const v = pose.values;
    assert.ok(v.EyeBallX > .45 && v.EyeROpen < v.EyeLOpen && v.MouthForm < -.15);
    pose.driver.setPointer(-.7, 0);
    pose.advance(.42);
    assert.ok(v.EyeBallX < -.3, 'pointer overrides folded glance');
    pose.set({emotion:'happy'});
    pose.advance(.36);
    assert.ok(v.MouthForm > .65 && v.EyeLSmile > .7);
  }
  const {driver, values:v, advance, set} = richStage(fps, false, 'kurisu');
  assert.ok(v.MouthForm > .5 && v.MouthOpenY === 0);
  driver.play('wave');
  advance(.4);
  assert.ok(v.EchoElbowR > v.EchoUpperArmR + .14, 'elbow bends before the palm swings out');
  advance(.53);
  const frames = [];
  advance(.75, p => frames.push({...p}));
  const span = key => Math.max(...frames.map(x=>x[key])) - Math.min(...frames.map(x=>x[key]));
  assert.ok(span('EchoWristR') > .7 && span('EchoUpperArmR') < .012);
  assert.ok(span('EchoElbowR') > .14 && span('EchoReachR') < .02, 'rotate forearm without stretching');
  advance(1.62);
  hanging(v);
  driver.play('offerL');
  advance(1);
  assert.ok(v.EchoElbowL > .57 && v.EchoElbowL < .68 && v.EchoUpperArmL < .3);
  set({reducedMotion:true});
  advance(.1);
  hanging(v);
}
console.log('Kurisu stance faces, wrist-led wave and low offer OK');

// Expression beats should resolve into a stable, repeatable hold even if
// the host resends the same emotion or hands off to the other stance.
for (const fps of [24, 60, 120]) for (const folded of [false, true]) {
  const stage = richStage(fps, folded, 'kurisu');
  const { values: v, set, advance } = stage;
  set({ emotion: 'happy', emotionPinned: true });
  advance(.64);
  assert.ok(v.EyeLOpen < .08 && v.EyeROpen < .08 && v.MouthOpenY < .03, 'closed-eye smile');
  set({ emotion: 'happy', emotionPinned: true });
  advance(.69);
  assert.ok(v.EyeLOpen > .5 && v.MouthForm > .65, 'smile settles without replaying');
  set({ emotion: 'shy' });
  advance(.27);
  assert.ok(v.EyeBallX < -.6 && v.MouthOpenY > .07, 'shy intake of breath');
  advance(.52);
  assert.ok(v.MouthOpenY < .03 && v.MouthForm < 0 && v.Cheek > .54, 'shy lip press');
  set({ emotion: 'surprised' });
  advance(.24);
  const peak = v.MouthOpenY;
  advance(.65);
  assert.ok(peak > v.MouthOpenY + .06 && v.MouthForm < -.74, 'rounded surprise relaxes');
  set({ emotion: 'happy', speaking: true });
  let high = 0, low = 1;
  advance(2.86, p => { high = Math.max(high, p.MouthOpenY); low = Math.min(low, p.MouthOpenY); });
  assert.ok(high > .65 && low < .03, 'speech opens and closes over a held smile');
}
console.log('Kurisu expression timing and speech OK');

// The caption follows the evaluated action even if the host requests a
// different action in the same frame, or reduced motion interrupts playback.
for (const fps of [24, 60, 120]) {
  const { driver, values, advance, set } = richStage(fps, false, 'kurisu');
  const rig = globalThis.EchoOriginal.solveChest();
  assert.equal(driver.actionLabel, '自然垂手');
  driver.play('heart');
  assert.equal(driver.actionLabel, '自然垂手');
  let curl = values.EchoHandR, aperture = values.EchoHandOpenR;
  let openingFrames = 0, closingFrames = 0;
  const checkFingers = v => {
    const step = v.EchoHandOpenR - aperture;
    assert.ok(Math.abs(step) * fps < 3, 'finger opening jumped');
    assert.ok(Math.abs(curl - v.EchoHandR) * fps < 5, 'finger curl jumped');
    if (aperture > .1 && aperture < .9) {
      if (step > 0) openingFrames++;
      if (step < 0) closingFrames++;
    }
    aperture = v.EchoHandOpenR;
    curl = v.EchoHandR;
  };
  advance(1, v => {
    checkFingers(v);
    assert.equal(driver.action, 'heart');
    assert.equal(driver.actionLabel, '扶胸');
    assert.equal(v.EchoContactR, 0);
    if (v.EchoHandOpenR > .05) assert.ok(v.EchoElbowR < 0);
    assert.ok(180 + v.EchoElbowR * (rig.bend + rig.reachBend * Math.max(0, v.EchoReachR)) >= 60 - 1e-6);
  });
  // At chest contact the shoulder must actually drive the upper sleeve.
  // A barely nonzero channel used to leave the arm hanging vertically.
  advance(.33, v => {
    checkFingers(v);
    assert.ok(v.EchoHandR > 0, 'release the fingers at the sternum');
    const turn = v.EchoUpperArmR * rig.shoulderSweep;
    const angle = 180 + v.EchoElbowR * (rig.bend + rig.reachBend * v.EchoReachR);
    assert.ok(turn > 15 && turn < 32, 'outward shoulder rotation in degrees: ' + turn);
    assert.ok(angle >= 60 - 1e-6 && angle < 85, 'chest elbow angle in degrees: ' + angle);
    assert.ok(v.EchoChestR > .98 && v.EchoHandOpenR > .98);
  });
  advance(2, checkFingers);
  assert.ok(Math.min(openingFrames, closingFrames) >= fps * .3, 'fingers should open and close gradually');
  assert.ok(aperture < .001, 'relax the fingers on return');
  assert.ok(values.EchoChestR < .001);
  assert.equal(driver.actionLabel, '自然垂手');
  driver.play('heart');
  advance(.8);
  driver.play('wave');
  advance(1 / fps);
  assert.equal(driver.actionLabel, '挥手');
  advance(.9);
  const raised = values.EchoElbowR;
  driver.play('heart');
  advance(1 / fps);
  assert.ok(raised > .8 && values.EchoElbowR > .6, 'no elbow snap from wave to heart');
  set({reducedMotion: true});
  driver.play('heart');
  advance(1 / fps);
  assert.equal(driver.actionLabel, '自然垂手');
  const folded = richStage(fps, true, 'kurisu');
  folded.driver.play('heart');
  folded.advance(.2);
  assert.equal(folded.driver.actionLabel, '抱臂侧目');
}
{
  const { solveChest } = globalThis.EchoOriginal;
  const arm = solveChest();
  const wider = solveChest({ target: [arm.target[0] - 30, arm.target[1]] });
  const longer = solveChest({ wristPivot: [arm.wristPivot[0], arm.wristPivot[1] + 40] });
  assert.ok(wider.upper > arm.upper && longer.upper > arm.upper, 'IK follows the wrist goal and link lengths');
}
console.log('Kurisu heart elbow angle, shoulder rotation and action label OK');

// Allow Cubism Core to initialize before sampling the shipped model.
const checkSleeve = require('./KurisuSleeve.js');
setImmediate(() => checkSleeve(richStage(60, false, 'kurisu')));

// A swap is driven by model time. In particular the first frame of the
// released arms is already bent, and the two elbows do not move as a mirror.
async function checkKurisuSwap(fps) {
  const relaxed = richStage(fps, false, 'kurisu');
  const folded = richStage(fps, true, 'kurisu');
  folded.set({emotion:'smile', emotionPinned:true});
  folded.advance(.5);
  assert.ok(folded.values.MouthForm > .6, 'explicit smile overrides the idle side glance');
  folded.set({emotion:'shy'});
  folded.advance(.6);
  assert.ok(folded.values.Cheek > .55 && folded.values.EyeBallX < -.5 && folded.values.EyeBallY < -.2);
  folded.set({emotion:'angry'});
  folded.advance(.6);
  assert.ok(folded.values.BrowLY > folded.values.BrowRY && folded.values.MouthForm < -.42);
  const release = folded.driver.prepareSwap(true);
  folded.advance(.3);
  assert.ok(!folded.driver.preparing && Math.abs(folded.values.EchoJoinY + folded.values.Breath * 6 / 92) < .001);
  await release;
  relaxed.driver.hydrate(folded.driver.snapshot());
  relaxed.set({emotion:'angry'});
  relaxed.driver.beginTransition('unfold-in', {prepose:true, duration:.64});
  relaxed.advance(1/fps);
  assert.ok(relaxed.values.EchoElbowL < -.75 && relaxed.values.EchoElbowR < -.55);
  assert.equal(relaxed.values.EchoContactL, 1);
  assert.equal(relaxed.values.EchoContactR, 1);
  assert.ok(Math.abs(relaxed.values.MouthForm - folded.values.MouthForm) < .01);
  relaxed.advance(1.15);
  hanging(relaxed.values);
  const gather = relaxed.driver.prepareSwap(false);
  relaxed.advance(.32);
  assert.ok(relaxed.driver.preparing);
  assert.ok(relaxed.values.EchoElbowL < relaxed.values.EchoElbowR - .07);
  const crossing = [];
  relaxed.advance(.52, v => crossing.push([v.EchoContactL,v.EchoContactR]));
  assert.ok(crossing.some(([l,r]) => l > r && l < 1), 'far wrist turns first');
  assert.deepEqual(crossing.at(-1), [1,1]);
  for (const side of [0, 1]) {
    const path = crossing.map(pair => pair[side]);
    assert.ok(path.filter(q => q > 0 && q < 1).length >= Math.floor(fps * .15));
    assert.ok(path.every((q,i) => !i || q >= path[i-1]), 'no recoil before contact');
  }
  const seated = richStage(fps, true, 'kurisu');
  seated.driver.hydrate(relaxed.driver.snapshot());
  seated.driver.beginTransition('fold-in', {prepose:true, duration:.32});
  seated.advance(1/fps);
  for (const key of ['EchoJoinX','EchoJoinY','EchoFoldL','EchoFoldR','EchoGrip']) {
    assert.ok(Math.abs(seated.values[key] + (key === 'EchoJoinY' ? seated.values.Breath * 6 / 92 : 0)) < .02, 'seated at handoff: ' + key);
  }
  assert.ok(!relaxed.driver.preparing && relaxed.values.EchoElbowL < -.74);
  assert.ok(relaxed.values.EchoReachR < .62 && relaxed.values.EchoReachL < .53);
  assert.ok(Math.abs(relaxed.values.EchoWristR) < .26 && Math.abs(relaxed.values.EchoWristL) < .26);
  await gather;
  for (const reduced of [false,true]) {
    const pending = relaxed.driver.prepareSwap(false);
    relaxed.advance(.19);
    if (reduced) relaxed.set({reducedMotion:true});
    else relaxed.driver.cancelSwap();
    relaxed.advance(.95);
    assert.ok(!relaxed.driver.preparing);
    hanging(relaxed.values);
    assert.equal(relaxed.values.EchoContactL + relaxed.values.EchoContactR, 0);
    await pending;
  }
  relaxed.set({reducedMotion:true, emotion:'shy', emotionPinned:true});
  relaxed.advance(1/fps);
  const still = {...relaxed.values};
  assert.ok(still.Cheek > .55 && still.EyeBallX < -.5);
  relaxed.advance(.5);
  assert.deepEqual(relaxed.values, still);
}
Promise.all([24,30,60,120].map(checkKurisuSwap)).then(() =>
  console.log('Kurisu expressions, contact poses and interrupted swaps OK'));

const { kurisuReaction } = globalThis.EchoOriginal;
for (const [user, reply, expected] of [
  ['助手、手伝って。', '', 'angry'],
  ['紅莉栖、かわいいね。', '', 'shy'],
  ['今日は疲れた。', '', 'sad'],
  ['実験、成功したよ！', '', 'happy'],
  ['実験が成功しなかった', '', 'focus'],
  ['うん', '無理しないで。', 'sad'],
  ['助手，帮个忙？', '先说说看。', 'angry'],
  ['你好', '别叫我助手。', 'smile'],
  ['红莉栖，你真可爱。', '', 'shy'],
  ['今天心情不好', '你已经完成很多了', 'sad'],
  ['实验还没成功', '加油，恭喜！', 'focus'],
  ['我没完成', '恭喜', 'focus'],
  ['帮我分析代码', '', 'focus'],
  ['实验成功了！', '', 'happy'],
  ['之前失败了，不过这次成功了！', '', 'happy'],
  ['以为成功了，但还是报错', '', 'focus'],
  ['嗯', '没想到……', 'surprised'],
  ['`成功了`', '', ''],
  ['嗯', '', '']
]) assert.equal(kurisuReaction(user, reply).emotion, expected, user);

for (const folded of [true, false]) {
  const rig = richStage(60, folded, 'kurisu');
  const turn = { id: 1, user: '今天好累', done: false };
  rig.set({chatTurn:turn, thinking:true});
  rig.advance(.35);
  assert.equal(rig.driver.action, 'think');
  const chatTurn = {...turn, done:true, reply:'先歇一会儿吧。'};
  rig.set({chatTurn, speechPending:true});
  rig.advance(6);
  assert.equal(rig.driver.action, 'rest');
  rig.set({chatTurn, speaking:true});
  rig.advance(6);
  assert.equal(rig.driver.action, 'speak');
  rig.set({chatTurn});
  rig.advance(.6);
  assert.equal(rig.driver.action, folded ? 'nod' : 'heart');
  assert.equal(rig.driver.snapshot().expressionKey, 'sad');
  rig.advance(2.5);
  rig.set({chatTurn:{...chatTurn}});
  rig.advance(.3);
  assert.equal(rig.driver.action, 'rest');
  const next = richStage(60, !folded, 'kurisu');
  next.driver.hydrate(rig.driver.snapshot());
  next.set({chatTurn});
  next.advance(.3);
  assert.equal(next.driver.action, 'rest');
  rig.advance(2);
  assert.equal(rig.driver.snapshot().expressionKey, '');
  rig.set({chatTurn:{id:2, user:'你真可爱', done:true}});
  rig.advance(.65);
  assert.equal(rig.driver.action, 'shy');
  assert.ok(rig.values.Cheek > .5);
  rig.set({chatTurn:{id:3, user:'红莉栖真可爱', done:true}});
  rig.advance(.35);
  assert.equal(rig.driver.action, 'rest');
  assert.equal(rig.driver.snapshot().expressionKey, 'shy');
  rig.set({chatTurn:null});
  rig.advance(.25);
  assert.equal(rig.driver.action, 'rest');
  for (const guard of [{emotionPinned:true,emotion:'happy'}, {mode:'silent'}, {reducedMotion:true}, {mood:'focus'}]) {
    rig.set({chatTurn, ...guard});
    rig.advance(.2);
    assert.equal(rig.driver.action, guard.mood || 'rest');
    if (guard.emotionPinned) assert.equal(rig.driver.snapshot().expressionKey, 'happy');
    rig.set({chatTurn});
    rig.advance(.1);
    assert.equal(rig.driver.action, 'rest');
    rig.set({});
    rig.advance(.1);
  }
}
console.log('Kurisu chat, speech, manual overrides and stance continuity OK');

for (const folded of [true,false]) {
  const rig = richStage(60, folded, 'claude');
  rig.set({emotion:'smile'});
  rig.advance(.5);
  assert.ok(rig.values.MouthOpenY < .01 && rig.values.MouthForm > .3);
  const levels = Array.from({length:40}, (_,i) => i < 10 || i >= 24 ? 0 : 3600);
  rig.set({speaking:true, emotion:'smile', mouthTrack:{levels}});
  rig.advance(.21);
  assert.ok(rig.values.MouthOpenY < .01, 'silent lead');
  rig.advance(.22);
  assert.ok(rig.values.MouthOpenY > .5 && rig.values.MouthOpenY < .7, 'voiced');
  rig.advance(.42);
  assert.ok(rig.values.MouthOpenY < .01, 'pause within a spoken line');
  rig.advance(.65);
  assert.ok(rig.values.MouthOpenY < .01, 'no loop after the last sample');
}

// Japanese per-phoneme lip-sync: kanji readings, 5 vowels, bilabials, sokuon, WAV island alignment, SAPI cues, and Web Speech anchors.
{
  const { japanesePhonemes, buildMouthTimeline } = globalThis.EchoOriginal;
  const ph = japanesePhonemes('お疲れさま。少し休もうね。');
  const vs = ph.map(p => p.v);
  assert.ok(vs.includes('a') && vs.includes('i') && vs.includes('u') && vs.includes('e') && vs.includes('o'), 'all 5 Japanese vowels');
  assert.ok(vs.filter(v => v === 'mbp').length >= 2, 'bilabial closures in さま and 休もう');
  assert.ok(vs.includes('p2'), 'sentence pause preserved');
  const phSokuon = japanesePhonemes('助手じゃないってば！');
  assert.ok(phSokuon.some(p => p.v === 'q') && phSokuon.some(p => p.v === 'mbp'), 'sokuon and bilabial in 助手じゃないってば');

  for (const persona of ['claude', 'kurisu']) {
    const rig = richStage(60, false, persona);
    // Timed phoneme cues (SAPI / explicit viseme timeline) test distinct a/i/u/e/o + crisp mbp closure even under smile.
    const cues = [
      { t: 0.00, d: 0.14, v: 'sil' },
      { t: 0.14, d: 0.24, v: 'a' },
      { t: 0.38, d: 0.10, v: 'mbp' },
      { t: 0.48, d: 0.24, v: 'i' },
      { t: 0.72, d: 0.26, v: 'u' },
      { t: 0.98, d: 0.24, v: 'e' },
      { t: 1.22, d: 0.26, v: 'o' },
      { t: 1.48, d: 0.20, v: 'sil' }
    ];
    const samples = {};
    rig.set({ speaking: true, emotion: 'smile', mouthTrack: { cues } });
    const sampleAt = (targetT, key) => {
      rig.advance(targetT);
      samples[key] = { open: rig.values.MouthOpenY, form: rig.values.MouthForm };
    };
    sampleAt(0.10, 'lead');
    sampleAt(0.18, 'a');
    sampleAt(0.18, 'mbp');
    sampleAt(0.16, 'i');
    sampleAt(0.24, 'u');
    sampleAt(0.26, 'e');
    sampleAt(0.24, 'o');
    sampleAt(0.26, 'end');
    assert.ok(samples.lead.open < .02, persona + ' silent lead closed');
    assert.ok(samples.a.open > .55, persona + ' /a/ opens wide: ' + samples.a.open);
    assert.ok(samples.mbp.open < .06, persona + ' bilabial /mbp/ closes crisply: ' + samples.mbp.open);
    assert.ok(samples.i.form > .55 && samples.i.open < samples.a.open, persona + ' /i/ spreads wide and compact');
    assert.ok(samples.u.form < -.45 && samples.u.open < samples.a.open, persona + ' /u/ purses rounded even under smile: ' + samples.u.form);
    assert.ok(samples.e.form > .3 && samples.e.open > samples.i.open, persona + ' /e/ medium spread');
    assert.ok(samples.o.form < -.3 && samples.o.open > samples.u.open, persona + ' /o/ tall rounded: ' + samples.o.form);
    assert.ok(samples.end.open < .02, persona + ' sentence end closes cleanly');

    // Real WAV energy-island alignment: two voiced islands separated by silence map two Japanese clauses cleanly.
    const levels = Array.from({ length: 80 }, (_, idx) => {
      if (idx >= 6 && idx < 28) return 5200;
      if (idx >= 42 && idx < 68) return 5400;
      return 0;
    });
    const alignedTrack = { text: 'お疲れさま。少し休もうね。', levels };
    const tl = buildMouthTimeline(alignedTrack);
    assert.equal(tl.mode, 'aligned');
    assert.ok(tl.segments.every(seg => seg.t1 <= 0.72 || seg.t0 >= 1.04), persona + ' no phoneme scheduled in silence gap');
    const rig2 = richStage(60, true, persona);
    rig2.set({ speaking: true, emotion: 'smile', mouthTrack: alignedTrack });
    rig2.advance(0.10);
    assert.ok(rig2.values.MouthOpenY < .02, persona + ' aligned lead silence');
    rig2.advance(0.25);
    assert.ok(rig2.values.MouthOpenY > .12, persona + ' aligned clause 1 voiced');
    rig2.advance(0.55); // t = 0.90s, inside silence gap (0.70s..1.05s)
    assert.ok(rig2.values.MouthOpenY < .02, persona + ' aligned mid-sentence pause closes mouth');
    rig2.advance(0.40); // t = 1.30s, inside clause 2
    assert.ok(rig2.values.MouthOpenY > .1, persona + ' aligned clause 2 voiced');
  }

  // Web Speech boundary anchor locks phoneme timeline without drift.
  const anchored = richStage(60, false, 'kurisu');
  anchored.set({ speaking: true, emotion: 'focus', mouthTrack: { text: '助手じゃないってば！', anchor: { charIndex: 6, elapsedMs: 100 } } });
  anchored.advance(0.12);
  assert.ok(anchored.values.MouthOpenY < .2, 'anchor jumped cleanly to sokuon/bilabial region');

  // Kurisu secondary arm gestures (cheer, giggle, pray, welcome, peek) stay proportional without elbow pinch or wide T-pose.
  {
    const gRig = richStage(60, false, 'kurisu');
    gRig.driver.play('cheer');
    gRig.advance(1.0);
    assert.ok(gRig.values.EchoUpperArmR < .48 && gRig.values.EchoUpperArmL < .48, 'Kurisu cheer stays compact');
    assert.ok(gRig.values.EchoElbowR > .75 && gRig.values.EchoElbowL > .75, 'Kurisu cheer raises both forearms cleanly');
    gRig.advance(2.0);
    gRig.driver.play('giggle');
    gRig.advance(0.95);
    assert.ok(gRig.values.EchoChestR > .85 && gRig.values.EchoUpperArmR > .15, 'Kurisu giggle uses calibrated chest sleeve');
    gRig.advance(2.0);
    gRig.driver.play('pray');
    gRig.advance(1.0);
    assert.ok(gRig.values.EchoChestR > .85 && gRig.values.EchoUpperArmR > .15 && gRig.values.EchoUpperArmL > .1, 'Kurisu pray keeps both elbows open');
    gRig.advance(2.0);
    gRig.driver.play('welcome');
    gRig.advance(0.9);
    assert.ok(gRig.values.EchoUpperArmR < .32 && gRig.values.EchoElbowR > .5, 'Kurisu welcome bends naturally instead of T-pose');
    gRig.advance(2.0);
    gRig.driver.play('peek');
    gRig.advance(0.95);
    assert.ok(gRig.values.EchoUpperArmR < .12 && gRig.values.EchoElbowR < .16, 'Kurisu peek keeps right arm poised');
  }
  console.log('Japanese per-phoneme lip-sync (Claude & Kurisu, SAPI cues, WAV islands, Web boundary) OK');
}

// Claude 13-channel expressions, expressive gaze/lids, onset micro-beats, rounded vowels under smile, and chat reactions.
{
  const { claudeReaction } = globalThis.EchoOriginal;
  for (const [user, reply, expected] of [
    ['Claude，你真可爱', '', 'shy'],
    ['今天好累，想休息', '', 'sad'],
    ['成功了！', '', 'happy'],
    ['代码报错了', '', 'focus'],
    ['你好', '', 'smile'],
    ['助手，帮个忙', '', ''],
    ['真的吗？！', '', 'surprised']
  ]) assert.equal(claudeReaction(user, reply).emotion, expected, 'claudeReaction: ' + user);

  const cr = richStage(60, true, 'claude');
  cr.set({ emotion: 'happy', emotionPinned: true });
  cr.advance(.52);
  assert.ok(cr.values.EyeLOpen < .12 && cr.values.EyeROpen < .12, 'Claude happy onset closed-eye crescent beat');
  cr.advance(.65);
  assert.ok(cr.values.EyeLOpen > .55 && cr.values.EyeLOpen < .82 && cr.values.MouthOpenY > .42 && cr.values.MouthForm > .7, 'Claude happy hold opens cleanly');
  cr.set({ emotion: 'shy', emotionPinned: true });
  cr.advance(.65);
  assert.ok(cr.values.Cheek > .75 && cr.values.EyeBallX < -.38 && cr.values.EyeBallY < -.15 && cr.values.MouthOpenY < .01, 'Claude shy gaze, blush and clean closed smile');
  cr.set({ emotion: 'sad', emotionPinned: true });
  cr.advance(.65);
  assert.ok(cr.values.EyeBallY < -.25 && cr.values.MouthForm < -.6 && cr.values.MouthOpenY < .01, 'Claude sad downcast gaze and clean closed frown');
  cr.set({ emotion: 'angry', emotionPinned: true });
  cr.advance(.65);
  assert.ok(cr.values.EyeBallX > .25 && cr.values.MouthForm < -.6 && cr.values.MouthOpenY < .01, 'Claude angry sidelong pout');
  cr.set({ emotion: 'surprised', emotionPinned: true });
  cr.advance(.65);
  assert.ok(cr.values.MouthForm < -.7 && cr.values.MouthOpenY > .55, 'Claude surprised clean round o');
  cr.set({ speaking: true, emotion: 'happy', mouthTrack: { cues: [{ t: 0, d: 2, v: 'o' }] } });
  cr.advance(.4);
  assert.ok(cr.values.MouthForm < -.65 && cr.values.MouthOpenY > .5, 'Claude rounded /o/ stays rounded even under happy');
  cr.set({ chatTurn: { id: 1, user: 'Claude，你真可爱', reply: 'ありがとう。そう言ってもらえると、ちょっと照れるね。', done: true } });
  cr.advance(.65);
  assert.equal(cr.driver.action, 'shy');
  assert.ok(cr.values.Cheek > .7, 'Claude chatTurn triggers shy blush and gesture');
  console.log('Claude upgraded lips, 13-channel expressions and chat reactions OK');
}
if (process.argv.includes('--web')) {
  const markup = require('node:fs').readFileSync(require('node:path').join(__dirname, '../site/index.html'), 'utf8');
  const buttons = [...markup.matchAll(/data-action="([^"]+)"/g)].map(m => m[1]);
  assert.ok(buttons.length >= 12);
  for (const who of ['claude', 'kurisu']) {
    const {driver, advance, set} = richStage(60, false, who);
    for (const name of buttons) {
      driver.play(name, true);
      advance(.1);
      set({speaking: true});
      let peak = 0;
      advance(.65, v => { peak = Math.max(peak, v.MouthOpenY); });
      assert.equal(driver.action, name, who + ' ' + name);
      assert.ok(peak > .02, who + ' mouth ' + name);
    }
    advance(4);
    assert.equal(driver.action, 'speak');
    set({thinking:true});
    driver.play('wave', true);
    driver.play('wink', true);
    advance(.2);
    assert.equal(driver.action, 'wink');
    set({reducedMotion:true});
    driver.play('wave', true);
    advance(.2);
    assert.equal(driver.action, 'rest');
  }
  console.log('Manual actions during speech, rapid clicks and reduced motion OK');
}
