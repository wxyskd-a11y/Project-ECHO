'use strict';

const assert = require('assert');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const Cloud = require(path.join(ROOT, 'src', 'Echo.Desktop', 'live2d', 'gpt-dragon-cloud.js'));
const S = Cloud.STATES;

const BASE_ANCHORS = {
  stageW: 720, stageH: 810,
  faceX: 0.50, faceY: 0.23, faceW: 150, faceH: 175,
  crownX: 0.50, crownY: 0.08,
  hornLX: 0.61, hornLY: 0.11,
  hornRX: 0.38, hornRY: 0.12,
  chestX: 0.50, chestY: 0.42,
  palmX: 0.80, palmY: 0.34
};

// 1. Verify ALL 11 States (0..10) + Hug-Cloud snuggle!
{
  const c = Cloud.create({ seed: 1001 });
  // State 0: Float
  let out = c.step(1 / 60, BASE_ANCHORS, { emotion: 'daily' });
  assert.strictEqual(out.params.ParamCloudState, S.FLOAT);

  // State 1: Horn Orbit + behindHorn Z-depth on back arc!
  assert.ok(c.triggerHornOrbit('L'));
  let sawBehindHorn = false;
  for (let i = 0; i < 160; ++i) {
    out = c.step(1 / 60, BASE_ANCHORS, { emotion: 'daily' });
    if (out.zLayer === 'behindHorn') sawBehindHorn = true;
  }
  assert.ok(sawBehindHorn, 'Horn orbit must pass behind dragon horn on back arc');

  // State 2: Random Blink
  const cBlink = Cloud.create({ seed: 1002 });
  let sawBlink = false;
  for (let i = 0; i < 600; ++i) {
    out = cBlink.step(1 / 60, BASE_ANCHORS, { emotion: 'daily' });
    if (out.params.ParamCloudState === S.BLINK && out.params.ParamCloudEyeLOpen < 0.2) sawBlink = true;
  }
  assert.ok(sawBlink, 'Cloud must blink autonomously');

  // State 3: Look at Pointer
  const cLook = Cloud.create({ seed: 1003 });
  for (let i = 0; i < 30; ++i) {
    out = cLook.step(1 / 60, BASE_ANCHORS, {
      emotion: 'daily', pointerStageX: out.x - 0.08, pointerStageY: out.y + 0.05, pointerMoved: true
    });
  }
  assert.ok(out.params.ParamCloudLookX < -0.25, `Cloud should track nearby cursor: ${out.params.ParamCloudLookX}`);

  // State 4: Click Dodge
  const cDodge = Cloud.create({ seed: 1004 });
  const pre = cDodge.step(1 / 60, BASE_ANCHORS, { emotion: 'daily' });
  assert.ok(cDodge.triggerDodge(pre.x, pre.y, pre.radiusPx));
  let maxShift = 0;
  for (let i = 0; i < 40; ++i) {
    out = cDodge.step(1 / 60, BASE_ANCHORS, { emotion: 'daily' });
    maxShift = Math.max(maxShift, Math.hypot((out.x - pre.x) * 720, (out.y - pre.y) * 810));
  }
  assert.ok(maxShift > pre.radiusPx * 0.85, `Click dodge must dart away rapidly: ${maxShift}`);

  // State 5: Head Perch -> Swat Request -> Swatted -> Return!
  const cPerch = Cloud.create({ seed: 1005 });
  assert.ok(cPerch.triggerHeadPerch());
  let sawSwatReq = false;
  for (let i = 0; i < 240; ++i) {
    out = cPerch.step(1 / 60, BASE_ANCHORS, { emotion: 'daily' });
    if (out.events.some(e => e.type === 'cloudPerchSwatRequest')) {
      sawSwatReq = true;
      cPerch.notifySwatHit();
    }
  }
  assert.ok(sawSwatReq, 'Head perch must request dragon-girl swat');

  // State 6: Thinking Orbit (>350ms thinking)
  const cThink = Cloud.create({ seed: 1006 });
  let sawThinkOrbit = false;
  for (let i = 0; i < 120; ++i) {
    out = cThink.step(1 / 60, BASE_ANCHORS, { emotion: 'serious', thinking: true });
    if (out.params.ParamCloudState === S.THINKING_ORBIT) sawThinkOrbit = true;
  }
  assert.ok(sawThinkOrbit, 'Cloud must orbit during sustained thinking');

  // State 7: Angry Storm Cloud + Mini Lightning!
  const cStorm = Cloud.create({ seed: 1007 });
  let maxStorm = 0, maxBolt = 0;
  for (let i = 0; i < 120; ++i) {
    out = cStorm.step(1 / 60, BASE_ANCHORS, { emotion: 'angry' });
    maxStorm = Math.max(maxStorm, out.params.ParamCloudStorm);
    maxBolt = Math.max(maxBolt, out.params.ParamCloudBolt);
  }
  assert.ok(maxStorm > 0.75, `Angry state must turn cloud into storm cloud: ${maxStorm}`);
  assert.ok(maxBolt > 0.5, `Storm cloud must spark mini lightning: ${maxBolt}`);

  // State 8: Shy Face-Shield (and yields immediately when speaking!)
  const cShy = Cloud.create({ seed: 1008 });
  let maxCover = 0;
  for (let i = 0; i < 45; ++i) {
    out = cShy.step(1 / 60, BASE_ANCHORS, { emotion: 'shy', speaking: false });
    maxCover = Math.max(maxCover, out.params.ParamCloudCover);
  }
  assert.ok(maxCover > 0.5, `Shy state must shield face: ${maxCover}`);
  // Now start speaking -> must retreat out of face!
  for (let i = 0; i < 45; ++i) {
    out = cShy.step(1 / 60, BASE_ANCHORS, { emotion: 'shy', speaking: true });
  }
  assert.ok(out.params.ParamCloudCover < 0.15, `Shy shield must yield when speaking: ${out.params.ParamCloudCover}`);

  // State 9: Sleepy Pillow (>2s sleepy)
  const cPil = Cloud.create({ seed: 1009 });
  let maxPillow = 0;
  for (let i = 0; i < 200; ++i) {
    out = cPil.step(1 / 60, BASE_ANCHORS, { emotion: 'sleepy' });
    maxPillow = Math.max(maxPillow, out.params.ParamCloudPillow);
  }
  assert.ok(maxPillow > 0.75, `Sleepy state must morph cloud into pillow: ${maxPillow}`);
  assert.ok(out.params.ParamCloudEyeLOpen < 0.15, 'Pillow cloud must close its eyes peacefully');

  // State 10: Happy Double-Hop
  const cHop = Cloud.create({ seed: 1010 });
  assert.ok(cHop.triggerHappyHop());
  let sawHop = false;
  for (let i = 0; i < 90; ++i) {
    out = cHop.step(1 / 60, BASE_ANCHORS, { emotion: 'proud' });
    if (out.params.ParamCloudState === S.HAPPY_HOP) sawHop = true;
  }
  assert.ok(sawHop, 'Happy double-hop must activate');

  // Hug-Cloud Mode (Switch-to-Claude): flies to chest & switches zLayer to hugMid!
  const cHug = Cloud.create({ seed: 1011 });
  for (let i = 0; i < 45; ++i) {
    out = cHug.step(1 / 60, BASE_ANCHORS, { emotion: 'jealous', hugging: true });
  }
  assert.strictEqual(out.zLayer, 'hugMid', 'Hugging cloud must render behind hug fingers and in front of torso');
  assert.ok(Math.hypot(out.x - BASE_ANCHORS.chestX, out.y - BASE_ANCHORS.chestY) < 0.06, 'Hugging cloud must converge to chest');
}

// 2. 10-Minute (18,000-step @ 30Hz) Seeded Stress Replay Across Desktop & Narrow Mobile Framing:
// STRICT INVARIANT: ZERO Minkowski face keep-out violations outside Shy Shield (State 8)!
for (const [label, anchorSpec] of [
  ['desktop-720x810', BASE_ANCHORS],
  ['narrow-360x720', { ...BASE_ANCHORS, stageW: 360, stageH: 720, faceW: 110, faceH: 130, palmX: 0.96 }]
]) {
  const c = Cloud.create({ seed: 20261229 });
  let violations = 0;
  const dt = 1 / 30;
  for (let i = 0; i < 18000; ++i) {
    const t = i * dt;
    const emo = (i % 1800 < 90) ? 'angry' : ((i % 2400 < 180) ? 'sleepy' : 'daily');
    const out = c.step(dt, {
      ...anchorSpec,
      faceX: anchorSpec.faceX + 0.02 * Math.sin(t * 0.7),
      faceY: anchorSpec.faceY + 0.015 * Math.cos(t * 0.5)
    }, { emotion: emo, thinking: i % 1500 < 80 });

    assert.ok(Number.isFinite(out.x) && Number.isFinite(out.y), `Non-finite cloud pos at ${label} step ${i}`);
    if (!out.keepOut.exempt) {
      // Allow tiny floating point epsilon 0.985 on boundary tangent slide
      const inside = Cloud.isInsideEllipse(out.x, out.y, out.keepOut.cx, out.keepOut.cy, out.keepOut.rx * 0.985, out.keepOut.ry * 0.985);
      if (inside) ++violations;
    }
  }
  assert.strictEqual(violations, 0, `${label}: Cloud violated face keep-out ${violations} times in 10-minute replay!`);
}

console.log('GptCloud OK: all 11 states + hug-cloud + 10-minute zero-occlusion replay passed!');
