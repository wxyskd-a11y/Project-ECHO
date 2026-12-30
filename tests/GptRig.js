'use strict';

const assert = require('assert');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const USE_WEB = process.argv.includes('--web');
const JS_DIR = USE_WEB ? path.join(ROOT, 'site', 'live2d') : path.join(ROOT, 'src', 'Echo.Desktop', 'live2d');
const MODEL_DIR = USE_WEB
  ? path.join(ROOT, 'site', 'live2d', 'model', 'GptDragon')
  : path.join(ROOT, 'runtime', 'live2d', 'model', 'GptDragon');

const Speech = require(path.join(JS_DIR, 'gpt-dragon-speech.js'));
const Cloud = require(path.join(JS_DIR, 'gpt-dragon-cloud.js'));
const Behavior = require(path.join(JS_DIR, 'gpt-dragon-behavior.js'));
const Rig = require(path.join(JS_DIR, 'gpt-dragon-rig.js'));

// 1. Parity & Manifest / Mesh Integrity Check
const sha256 = (p) => crypto.createHash('sha256').update(fs.readFileSync(p)).digest('hex');
for (const fname of ['gpt-dragon-speech.js', 'gpt-dragon-cloud.js', 'gpt-dragon-behavior.js', 'gpt-dragon-rig.js']) {
  const hDesk = sha256(path.join(ROOT, 'src', 'Echo.Desktop', 'live2d', fname));
  const hWeb = sha256(path.join(ROOT, 'site', 'live2d', fname));
  assert.strictEqual(hDesk, hWeb, `Desktop/Web JS hash mismatch: ${fname}`);
}

const manifest = JSON.parse(fs.readFileSync(path.join(MODEL_DIR, 'GptDragon.rig.json'), 'utf8'));
assert.strictEqual(manifest.persona, 'gpt');
assert.strictEqual(manifest.renderer, 'mesh');
assert.ok(manifest.layers.length >= 50, `Expected >=50 character layers, got ${manifest.layers.length}`);
assert.ok(manifest.atlases.length >= 1, 'Expected at least 1 atlas page');
for (const rel of manifest.atlases) {
  assert.ok(fs.existsSync(path.join(MODEL_DIR, rel)), `Missing atlas: ${rel}`);
}
let totalVerts = 0, totalTris = 0;
for (const layer of manifest.layers) {
  const md = Rig.buildSubdividedMeshData(layer.rect, layer.atlas, layer.grid);
  totalVerts += md.vCount;
  totalTris += md.indices.length / 3;
  for (let i = 0; i < md.indices.length; ++i) {
    assert.ok(md.indices[i] < md.vCount, `Index OOB in ${layer.id}`);
  }
  for (let i = 0; i < md.uvs.length; ++i) {
    assert.ok(Number.isFinite(md.uvs[i]) && md.uvs[i] >= 0 && md.uvs[i] <= 1, `Invalid UV in ${layer.id}`);
  }
}
assert.ok(totalVerts <= 25000, `Vertex budget exceeded: ${totalVerts}`);
assert.ok(totalTris <= 45000, `Triangle budget exceeded: ${totalTris}`);

// 2. All 16 Expressions Exact Parameter Verification + Legacy Aliasing (NO default customer-service smile!)
const expectedKeys = [
  'daily', 'smile', 'proud', 'smirk', 'disdain', 'speechless', 'tsundere', 'angry',
  'puff', 'shy', 'hurt', 'sleepy', 'serious', 'surprised', 'gentle', 'jealous'
];
assert.deepStrictEqual(Behavior.EXPRESSION_KEYS, expectedKeys, 'Must define exact 16 expressions');
assert.strictEqual(Behavior.resolveExpressionKey('happy'), 'proud');
assert.strictEqual(Behavior.resolveExpressionKey('sad'), 'hurt');
assert.strictEqual(Behavior.resolveExpressionKey('focus'), 'serious');
assert.strictEqual(Behavior.resolveExpressionKey('comfort'), 'gentle');
assert.strictEqual(Behavior.resolveExpressionKey('unknown_tag'), 'daily');
assert.strictEqual(Behavior.gptReaction('今天外面下雪了，风有点大', '').emotion, 'daily'); // Not forced smile!
assert.strictEqual(Behavior.gptReaction('你好', '').emotion, 'smile');

for (const key of expectedKeys) {
  const b = Behavior.create({ seed: 42 });
  b.forceExpressionImmediate(key);
  const out = b.step(1 / 60, { emotion: key, emotionPinned: true, reducedMotion: true }, { stageW: 720, stageH: 810 });
  const target = Behavior.EXPRESSIONS[key];
  assert.ok(Math.abs(out.params.ParamEyeLOpen - target.ParamEyeLOpen) < 0.02, `EyeL mismatch for ${key}`);
  assert.ok(Math.abs(out.params.ParamBrowLAngle - target.ParamBrowLAngle) < 0.02, `BrowL mismatch for ${key}`);
  assert.ok(Math.abs(out.params.ParamMouthForm - target.ParamMouthForm) < 0.02, `MouthForm mismatch for ${key}`);
  assert.ok(Math.abs(out.params.ParamCheek - target.ParamCheek) < 0.02, `Cheek mismatch for ${key}`);
  assert.ok(Math.abs(out.params.ParamCheekPuffL - target.ParamCheekPuffL) < 0.02, `PuffL mismatch for ${key}`);
}

// 3. 30 Hz / 60 Hz / 120 Hz Fixed-Step Determinism (normalized parameter error <= 0.02!)
function runSim(fps, totalSec) {
  const b = Behavior.create({ seed: 999 });
  b.setPointer(0.65, -0.35, 0.72, 0.25);
  b.triggerAction('touchHorn', { side: 'L', force: true });
  const dt = 1 / fps;
  const steps = Math.round(totalSec * fps);
  let last = null;
  for (let i = 0; i < steps; ++i) {
    last = b.step(dt, { emotion: 'daily', mood: 'ready', mode: 'gentle' }, { stageW: 720, stageH: 810 });
  }
  return last.params;
}
const p30 = runSim(30, 1.5);
const p60 = runSim(60, 1.5);
const p120 = runSim(120, 1.5);
for (const k of ['ParamAngleX', 'ParamAngleY', 'ParamBodyAngleX', 'ParamHairFront', 'ParamAhogeX', 'ParamTail05X', 'ParamWingLOpen']) {
  const scale = k.includes('Angle') ? 30 : 1;
  const err30 = Math.abs(p30[k] - p120[k]) / scale;
  const err60 = Math.abs(p60[k] - p120[k]) / scale;
  assert.ok(err30 <= 0.02, `30Hz vs 120Hz drift too high for ${k}: ${err30}`);
  assert.ok(err60 <= 0.02, `60Hz vs 120Hz drift too high for ${k}: ${err60}`);
}

// 4. Verify All 8 Dedicated Interactions!
// 4.1 Sustained Head Pat: disdain initially -> squinted enjoyment + ahoge wag at 2.1s!
{
  const b = Behavior.create({ seed: 101 });
  b.beginHeadPat(0.5);
  let early = null, late = null;
  for (let i = 0; i < 140; ++i) {
    if (i % 8 === 0) b.moveHeadPat(0.5 + (i % 16 === 0 ? 0.03 : -0.03));
    const out = b.step(1 / 60, {}, { stageW: 720, stageH: 810 });
    if (i === 18) early = out;
    if (i === 130) late = out;
  }
  assert.ok(early.headPatProgress < 0.15, 'Early head pat should still be reluctant');
  assert.ok(late.headPatProgress > 0.85, `Sustained head pat should reach enjoyment: ${late.headPatProgress}`);
  assert.ok(late.params.ParamEyeLSmile > 0.35, 'Sustained head pat should produce squinted eye-smile');
  assert.ok(late.params.ParamEyeLOpen < 0.48, 'Sustained head pat eyes should squint comfortably');
  b.endHeadPat();
}

// 4.2 Cheek Poke Combo: 1st poke presses cheek -> 2nd poke triggers puffed cheeks!
{
  const b = Behavior.create({ seed: 102 });
  b.triggerAction('pokeCheek', { side: 'L', force: true });
  let maxPress = 0;
  for (let i = 0; i < 12; ++i) {
    const out = b.step(1 / 60, {}, { stageW: 720, stageH: 810 });
    maxPress = Math.max(maxPress, out.params.ParamCheekPressL);
  }
  assert.ok(maxPress > 0.4, `Cheek poke must indent cheek: ${maxPress}`);
  b.triggerAction('pokeCheek', { side: 'L', force: true });
  let maxPuff = 0;
  for (let i = 0; i < 36; ++i) {
    const out = b.step(1 / 60, {}, { stageW: 720, stageH: 810 });
    maxPuff = Math.max(maxPuff, out.params.ParamCheekPuffL);
  }
  assert.ok(maxPuff > 0.55, `2nd cheek poke must trigger puffed cheeks: ${maxPuff}`);
}

// 4.3 Horn Touch: startled eyes + ear twitch + wing flare!
{
  const b = Behavior.create({ seed: 103 });
  b.triggerAction('touchHorn', { side: 'L', force: true });
  let maxOpen = 0, maxEar = 0, maxWing = 0;
  for (let i = 0; i < 30; ++i) {
    const out = b.step(1 / 60, {}, { stageW: 720, stageH: 810 });
    maxOpen = Math.max(maxOpen, out.params.ParamEyeLOpen);
    maxEar = Math.max(maxEar, Math.abs(out.params.ParamEarL));
    maxWing = Math.max(maxWing, out.params.ParamWingLOpen);
  }
  assert.ok(maxOpen > 0.92, `Horn touch must alert/widen eyes: ${maxOpen}`);
  assert.ok(maxEar > 0.25, `Horn touch must twitch elf ear: ${maxEar}`);
  assert.ok(maxWing > 0.52, `Horn touch must flare wings: ${maxWing}`);
}

// 4.4 Tail Touch: rapid 5-segment tail wave & head turn glare!
{
  const b = Behavior.create({ seed: 104 });
  b.triggerAction('touchTail', { force: true });
  let maxTailTip = 0, maxHeadTurn = 0;
  for (let i = 0; i < 40; ++i) {
    const out = b.step(1 / 60, {}, { stageW: 720, stageH: 810 });
    maxTailTip = Math.max(maxTailTip, Math.abs(out.params.ParamTail05X));
    maxHeadTurn = Math.max(maxHeadTurn, Math.abs(out.params.ParamAngleX));
  }
  assert.ok(maxTailTip > 0.45, `Tail touch must trigger strong tail wave: ${maxTailTip}`);
  assert.ok(maxHeadTurn > 5.0, `Tail touch must turn head to glare: ${maxHeadTurn}`);
}

// 4.5 User Praise: proud composure -> averted gaze + shy blush!
{
  const b = Behavior.create({ seed: 105 });
  const rx = Behavior.gptReaction('你好聪明又可爱！', '');
  assert.strictEqual(rx.praise, true);
  assert.strictEqual(Behavior.gptReaction('你才不可爱呢', '').praise, false);
  b.triggerAction('praise', { force: true });
  let maxBlush = 0;
  for (let i = 0; i < 90; ++i) {
    const out = b.step(1 / 60, {}, { stageW: 720, stageH: 810 });
    maxBlush = Math.max(maxBlush, out.params.ParamCheek);
  }
  assert.ok(maxBlush > 0.55, `Praise must produce subtle shy blush: ${maxBlush}`);
}

// 4.6 Long Idle (90s) & 4.7 User Return (180s+)
{
  const b = Behavior.create({ seed: 106 });
  let sawIdleRoutine = false;
  for (let i = 0; i < 95 * 30; ++i) {
    const out = b.step(1 / 30, {}, { stageW: 720, stageH: 810 });
    if (out.action && out.action.startsWith('idle')) sawIdleRoutine = true;
  }
  assert.ok(sawIdleRoutine, 'Expected ambient long-idle routine after 90s');
  // Continue past 180s then move pointer -> triggers userReturn!
  for (let i = 0; i < 95 * 30; ++i) b.step(1 / 30, {}, { stageW: 720, stageH: 810 });
  b.setPointer(0.1, 0.0, 0.55, 0.4);
  const retOut = b.step(1 / 60, {}, { stageW: 720, stageH: 810 });
  assert.strictEqual(retOut.action, 'userReturn', 'Expected userReturn after >180s idle return');
}

// 4.8 Switch to Claude: hugs Little Blue Cloud + jealous expression!
{
  const b = Behavior.create({ seed: 107 });
  b.triggerAction('leaveToClaude', { force: true });
  let maxHug = 0, maxPuff = 0;
  for (let i = 0; i < 36; ++i) {
    const out = b.step(1 / 60, {}, { stageW: 720, stageH: 810 });
    maxHug = Math.max(maxHug, out.params.ParamHugCloud);
    maxPuff = Math.max(maxPuff, out.params.ParamCheekPuffL);
  }
  assert.ok(maxHug > 0.65, `Switch-to-Claude must hug Little Blue Cloud: ${maxHug}`);
  assert.ok(maxPuff > 0.20, `Switch-to-Claude must show jealous expression: ${maxPuff}`);
}

// 5. Japanese Lip-Sync & Oral Viseme Closure Verification
{
  const sp = Speech.create();
  const tl = Speech.buildTimeline('雪、降ってるよ。まあ、別に嫌じゃないけど。', 1.0);
  assert.ok(tl.cues.length >= 12, 'Expected Japanese mora cues');
  assert.ok(tl.cues.some(c => c.bilabial), 'Expected bilabial closure cues for ま/べ');

  // speechPending must stay closed!
  const pend = sp.step(0.05, { speechPending: true, speaking: false }, 100);
  assert.ok(pend.ParamMouthOpenY < 0.04 && pend.ParamOralDepth === 0 && pend.ParamTeethUpper === 0, 'Closed mouth required when speechPending');

  // Speaking A/O/I visemes must open mouth cleanly & drive teeth/tongue/round
  let maxA = 0, maxRound = 0, maxTeeth = 0;
  for (let t = 0; t < 1800; t += 20) {
    const out = sp.step(0.02, { speaking: true, mouthTrack: { text: 'おはよう、あいおえう', startedMs: 0, elapsedMs: t } }, t);
    maxA = Math.max(maxA, out.ParamMouthOpenY);
    maxRound = Math.max(maxRound, out.ParamMouthRound);
    maxTeeth = Math.max(maxTeeth, out.ParamTeethUpper);
  }
  assert.ok(maxA > 0.55, `Speech A opening too small: ${maxA}`);
  assert.ok(maxRound > 0.55, `Speech O/U rounding too small: ${maxRound}`);
  assert.ok(maxTeeth > 0.35, `Speech upper teeth too small: ${maxTeeth}`);
}

// 6. Zero NaN / Infinity Check Across Stress Step
{
  const b = Behavior.create({ seed: 777 });
  for (let i = 0; i < 600; ++i) {
    b.setPointer(Math.sin(i * 0.15), Math.cos(i * 0.11), 0.5 + 0.4 * Math.sin(i * 0.08), 0.4 + 0.3 * Math.cos(i * 0.07));
    const out = b.step(1 / 60, { speaking: i % 120 < 60, mouthTrack: { text: '集中して', elapsedMs: (i % 60) * 16 } }, { stageW: 720, stageH: 810 });
    for (const [k, v] of Object.entries(out.params)) {
      assert.ok(Number.isFinite(v), `Non-finite parameter ${k}=${v} at frame ${i}`);
    }
  }
}

console.log(`GptRig (${USE_WEB ? 'web' : 'desktop'}) OK: ${manifest.layers.length} layers, ${totalVerts} verts, ${totalTris} tris, 16 exprs, 8 interactions, 30/60/120Hz deterministic!`);
