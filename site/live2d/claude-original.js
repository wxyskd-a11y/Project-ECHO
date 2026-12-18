// Original illustration rigs. Only rich bundles expose the separate face and physics channels.
(function (root) {
  'use strict';

  const actions = ['nod', 'tilt', 'wink', 'shake', 'listen', 'stretch'];
  const clamp = (x, lo = -1, hi = 1) => Math.min(hi, Math.max(lo, x));
  function smooth(x) {
    const t = clamp(x, 0, 1);
    return t * t * (3 - 2 * t);
  }
  function envelope(t, a, b, c, d) {
    return smooth((t - a) / (b - a)) * (1 - smooth((t - c) / (d - c)));
  }

  const armActions = ['welcome', 'offerR', 'offerL', 'curtsy'];

  const foldedActions = ['settle', 'curtsy'];

  const richActions = [...actions, 'pet', 'joy', 'shy', 'pray', 'cheer', 'giggle', 'peek', 'sigh'];
  const richArmActions = [...armActions, 'wave', 'waveBoth', 'heart'];

  // Face channels in expression order, followed by pitch and roll in degrees.
  const feelings = {
    smile: [.07, .62, .36, .28, .18, .12, 0, 1, 1.5],
    happy: [.46, .85, .87, .55, .44, .16, .03, 3, -2],
    shy: [.04, .39, .48, .8, .13, .45, -.05, -4, -3],
    surprised: [.67, -.66, 0, .2, .84, .09, .03, 4, 1],
    sad: [.09, -.54, .03, .1, -.16, .69, .05, -3, 3],
    angry: [.06, -.39, 0, .26, -.42, -.66, -.04, -2, -1],
    focus: [0, .05, .03, 0, -.12, -.18, 0, -2, 0]
  };
  const emotions = Object.keys(feelings);

  const physics = ['HairFront', 'HairSideL', 'HairSideR', 'HairBackL', 'HairBackR', 'HairY',
    'Ribbon', 'Sash', 'Skirt', 'SleeveL', 'SleeveR', 'EyeBounceL', 'EyeBounceR'];

  // Syllable boundaries in seconds, jaw opening, lip spread. The gaps let the lips meet.
  const phrase = [
    [0, .27, .9, .68], [.27, .44, .36, .83], [.44, .76, .73, -.81],
    [.76, .98, .58, .65], [.98, 1.19, .41, -.69], [1.34, 1.53, .34, .78],
    [1.53, 1.86, .86, .52], [1.86, 2.12, .55, -.76], [2.12, 2.39, .6, .72]
  ];
  function articulation(t) {
    const phase = t % 2.86;
    for (const [start, end, jaw, lips] of phrase) {
      if (phase < start || phase >= end) continue;
      const u = (phase - start) / (end - start);
      return [jaw * envelope(u, 0, .36, .56, 1), lips];
    }
    return [0, .18];
  }

  // Jaw, lip spread, smiling eyes, cheek, brow height, brow angle, asymmetry.
  const expressions = {
    wave: [.32, .85, .55, .45, .42, .13, .05],
    waveBoth: [.44, .85, .76, .55, .48, .12, .02],
    heart: [.04, .73, .49, .58, .18, .27, 0],
    pray: [.03, .68, .78, .5, .2, .3, 0],
    cheer: [.66, .85, .88, .62, .52, .1, .03],
    giggle: [.28, .82, .96, .8, .26, .22, -.05],
    peek: [.18, .24, .22, .24, .58, .22, -.16],
    sigh: [.2, -.24, .46, .18, .08, .36, 0],
    joy: [.57, .85, .95, .63, .39, .14, .04],
    shy: [.04, .38, .44, .88, .14, .55, -.06],
    welcome: [.72, .85, .64, .52, .52, .12, .05],
    offer: [.39, .74, .44, .32, .36, .14, .15],
    curtsy: [.04, .57, .82, .3, .12, .22, 0],
    settle: [.08, .62, .46, .39, .16, .18, -.06],
    wink: [.36, .84, .72, .84, .27, .16, .39],
    tilt: [.13, .45, .3, .2, .47, .24, -.18],
    think: [.055, -.33, .03, .04, .19, .39, .16],
    nod: [.12, .52, .36, .17, .24, .08, .04],
    shake: [.07, -.22, .08, .09, .12, .33, -.1],
    stretch: [.31, .49, .68, .19, .36, .12, 0],
    focus: [0, .05, .03, 0, -.12, -.18, 0]
  };

  // Each joint holds its own velocity. A new request retargets the current pose,
  // including a hand still catching up with a change of direction at the elbow.
  function armChain(put, side, rich) {
    const sign = side === 'R' ? 1 : -1;
    const joints = new Map();

    function joint(name, target, rate, damping, dt, still, neutral = 0, snap = false) {
      if (!joints.has(name)) joints.set(name, { x: snap ? target : neutral, v: 0 });
      const z = joints.get(name);
      if (snap) {
        z.x = target;
        z.v = 0;
      } else if (still) {
        z.x = neutral;
        z.v = 0;
      } else {
        // Integrate in small steps so a slow render frame cannot throw the wrist.
        const n = Math.max(1, Math.ceil(dt * 120));
        const h = dt / n;
        for (let i = 0; i < n; i++) {
          z.v += h * (rate * rate * (target - z.x) - 2 * damping * rate * z.v);
          z.x += h * z.v;
        }
      }
      return z;
    }

    return function update(dt, still, action, t, time, breath, body, roll, level, gather = 0, prepose = false) {
      const lead = action === 'offer' + side;
      const lag = side === 'R' ? 0 : 0.115;
      const phase = 1.27 * time + sign * 0.68;
      const gesture = (a, b, c, d) => envelope(t - lag, a, b, c, d);
      // Only explicit arm gestures lift a hand. Keep the elbows down when
      // following the cursor, talking or thinking, including the first frame.
      const open = action === 'welcome' ? gesture(0.08, 0.76, 1.06, 2.12) : 0;
      const bow = action === 'curtsy' ? gesture(0.04, 0.64, 1.08, 2.08) : 0;
      const offer = lead ? envelope(t, 0.05, 0.7, 1, 2.05) : 0;
      const returning = lead ? envelope(t, 0.92, 1.28, 1.37, 1.87) : 0;
      // RefineRig's upper-arm key at 1 is reserved for the high wave.
      // Right-arm wave/heart and dual-arm waveBoth/pray/cheer/giggle/peek/sigh use
      // staggered shoulder -> upper -> elbow -> wrist -> hand envelopes and follow-through.
      const isWave = rich && (action === 'waveBoth' || (side === 'R' && action === 'wave'));
      const tW = action === 'waveBoth' && side === 'L' ? t - .11 : t;
      const isHeart = rich && side === 'R' && action === 'heart';
      const isPray = rich && action === 'pray';
      const tP = isPray && side === 'L' ? t - .07 : t;
      const isCheer = rich && action === 'cheer';
      const tC = isCheer && side === 'L' ? t - .08 : t;
      const isGiggle = rich && side === 'R' && action === 'giggle';
      const isPeek = rich && side === 'R' && action === 'peek';
      const isSigh = rich && action === 'sigh';

      const waveSh = isWave ? envelope(tW, 0, .46, 1.82, 2.44) : 0;
      const waveUp = isWave ? envelope(tW, .04, .52, 1.78, 2.42) : 0;
      const waveEl = isWave ? envelope(tW, .1, .58, 1.78, 2.44) : 0;
      const waveWr = isWave ? envelope(tW, .16, .64, 1.8, 2.48) : 0;
      const waveHd = isWave ? envelope(tW, .14, .58, 1.78, 2.44) : 0;
      const waveSwing = isWave ? envelope(tW, .46, .78, 1.62, 1.98) : 0;
      const waveLift = isWave ? envelope(tW, .04, .22, .34, .56) : 0;
      const waveDrop = isWave ? envelope(tW, 1.82, 2.06, 2.18, 2.52) : 0;
      const waveOsc = 9.2 * (tW - .58) + (action === 'waveBoth' && side === 'L' ? .45 : 0);
      const wave = Math.max(waveSh, waveUp, waveEl);

      const heartSh = isHeart ? envelope(t, 0, .56, 1.56, 2.38) : 0;
      const heartRe = isHeart ? envelope(t, .02, .58, 1.54, 2.38) : 0;
      const heartUp = isHeart ? envelope(t, .06, .64, 1.5, 2.34) : 0;
      const heartEl = isHeart ? envelope(t, .1, .68, 1.46, 2.28) : 0;
      const heartWr = isHeart ? envelope(t, .16, .74, 1.42, 2.2) : 0;
      const heartHd = isHeart ? envelope(t, .18, .72, 1.42, 2.2) : 0;
      const heartOpen = isHeart ? envelope(t, .2, .54, 1.62, 2.02) : 0;
      const heartHold = isHeart ? envelope(t, .62, .84, 1.38, 1.62) : 0;
      const heartPress = isHeart ? envelope(t, .7, .96, 1.18, 1.46) : 0;
      const heartArcIn = isHeart ? envelope(t, 0, .16, .24, .46) : 0;
      const heartArcOut = isHeart ? envelope(t, 1.66, 1.92, 2.04, 2.4) : 0;
      const heart = Math.max(heartSh, heartUp, heartEl);

      const praySh = isPray ? envelope(tP, 0, .58, 1.6, 2.42) : 0;
      const prayRe = isPray ? envelope(tP, .02, .6, 1.58, 2.42) : 0;
      const prayUp = isPray ? envelope(tP, .07, .66, 1.52, 2.36) : 0;
      const prayEl = isPray ? envelope(tP, .11, .7, 1.48, 2.3) : 0;
      const prayWr = isPray ? envelope(tP, .16, .74, 1.44, 2.22) : 0;
      const prayOpen = isPray && side === 'R' ? envelope(tP, .22, .56, 1.64, 2.06) : 0;
      const prayHold = isPray ? envelope(tP, .64, .88, 1.42, 1.66) : 0;
      const prayArcIn = isPray ? envelope(tP, 0, .16, .24, .46) : 0;
      const prayArcOut = isPray ? envelope(tP, 1.68, 1.94, 2.06, 2.42) : 0;
      const pray = Math.max(praySh, prayUp, prayEl);

      const cheerSh = isCheer ? envelope(tC, 0, .42, 1.66, 2.32) : 0;
      const cheerUp = isCheer ? envelope(tC, .04, .48, 1.62, 2.3) : 0;
      const cheerEl = isCheer ? envelope(tC, .08, .52, 1.6, 2.32) : 0;
      const cheerPump = isCheer ? envelope(tC, .34, .58, 1.5, 1.88) * (.5 - .5 * Math.cos(10.8 * (tC - .42))) : 0;
      const cheer = Math.max(cheerSh, cheerUp, cheerEl);

      const giggleEl = isGiggle ? envelope(t, .06, .54, 1.5, 2.28) : 0;
      const giggleRe = isGiggle ? envelope(t, .02, .5, 1.54, 2.34) : 0;
      const giggleOpen = isGiggle ? envelope(t, .16, .46, 1.56, 1.98) : 0;
      const giggleBob = isGiggle ? envelope(t, .42, .62, 1.44, 1.82) * Math.sin(14.5 * (t - .42)) : 0;

      const peekArm = isPeek ? envelope(t, .08, .6, 1.46, 2.24) : 0;
      const sighIn = isSigh ? envelope(t, 0, .62, .72, 1.15) : 0;
      const sighOut = isSigh ? envelope(t, .82, 1.32, 1.72, 2.42) : 0;

      const chestEl = Math.max(heartEl, prayEl, giggleEl);
      const breathePulse = breath - .5;
      const g = rich ? clamp(gather, 0, 1) : 0;
      const idle = Math.max(0, 1 - wave - heart - pray - cheer - giggleEl - .6 * peekArm - .65 * g);
      const tuck = action === 'shy' ? envelope(t, 0, .55, 1.4, 2.35) : 0;
      const weight = clamp(sign * (body * 0.039 - roll * 0.014), -0.26, 0.26);
      const drift = 0.025 * Math.sin(phase) + 0.016 * Math.sin(0.61 * time - sign);
      const lift = (rich ? .5 * open + .38 * offer + .1 * bow
        + .7 * waveSh + .05 * waveSwing * Math.sin(waveOsc)
        + .92 * heartSh + .035 * heartPress + .08 * heartHold * breathePulse
        + .88 * praySh + .07 * prayHold * breathePulse
        + .76 * cheerSh + .14 * cheerPump
        + .9 * giggleEl + .08 * giggleBob
        + .3 * peekArm + .26 * sighIn - .24 * sighOut - .12 * tuck :
        0.54 * open + 0.44 * offer + 0.14 * bow) + .24 * g;
      const shoulder = joint('Clavicle', lift + idle * level * (0.12 * (breath - 0.5) + weight * 0.34 + drift),
        13.5, 0.90, dt, still, 0, prepose);
      const extension = (rich ? .76 * open + .48 * offer + .17 * bow
        + .62 * waveUp + .055 * waveSwing * Math.sin(waveOsc + .35)
        - .98 * heartUp + .16 * heartArcIn + .14 * heartArcOut + .035 * heartHold * breathePulse
        - .94 * prayUp + .15 * prayArcIn + .13 * prayArcOut + .03 * prayHold * breathePulse
        + .72 * cheerUp + .12 * cheerPump
        - .95 * giggleEl + .04 * giggleBob
        + .26 * peekArm - .055 * tuck :
        0.48 * open + 0.32 * offer + 0.33 * bow) - .56 * g;
      const upper = joint('UpperArm', extension + idle * (0.14 * shoulder.x + level * (drift - weight * 0.1)),
        rich ? 15 : 11.2, 0.93, dt, still, 0, prepose);
      const flex = (rich ? .53 * open + .9 * offer - .1 * returning + .08 * bow
        + .91 * waveEl + .085 * waveSwing * Math.sin(waveOsc)
        - .98 * heartEl + .1 * heartArcIn + .035 * heartHold * breathePulse
        - .94 * prayEl + .1 * prayArcIn + .03 * prayHold * breathePulse
        + .84 * cheerEl + .14 * cheerPump
        - .96 * giggleEl + .04 * giggleBob
        + .44 * peekArm :
        0.41 * open + 0.61 * offer - 0.22 * returning - 0.15 * bow) - .74 * g;
      const elbow = joint('Elbow', flex + idle * (level * (0.11 * weight -
        0.039 * Math.cos(phase - 0.24)) - 0.044 * upper.v), rich ? 14 : 9.8, 0.85, dt, still, 0, prepose);
      const depth = joint('Reach', (rich ? .09 * open + .96 * offer + .14 * bow
        + .24 * waveUp + .14 * waveLift + .12 * waveDrop + .04 * waveSwing * Math.cos(waveOsc)
        + .94 * heartRe + .035 * heartPress + .055 * heartHold * breathePulse
        + .95 * prayRe + .05 * prayHold * breathePulse
        + .34 * cheerUp + .08 * cheerPump
        + .96 * giggleRe + .56 * peekArm :
        0.47 * open + 0.69 * offer + 0.21 * bow) + .48 * g, rich ? 14 : 10.8, 0.91, dt, still, 0, prepose);
      const softWrist = isHeart || isPray || isGiggle;
      const wrist = joint('Wrist', (rich ? .84 * open + .92 * offer - .22 * bow - .16 * returning
        + idle * (.035 * level * Math.sin(phase) - .065 * elbow.v)
        + .42 * waveWr + .54 * waveSwing * Math.sin(waveOsc - .85) - .28 * waveLift + .2 * waveDrop
        - .2 * heartWr - .04 * heartPress + .22 * heartArcIn - .16 * heartArcOut - .045 * heartHold * breathePulse
        - .22 * prayWr + .2 * prayArcIn - .15 * prayArcOut - .04 * prayHold * breathePulse
        + .58 * cheerEl + .24 * cheerPump
        - .14 * giggleEl + .08 * giggleBob + .42 * peekArm :
        -0.24 * upper.x - 0.38 * elbow.x - 0.086 * elbow.v +
        0.36 * offer - 0.23 * returning + 0.09 * bow + level * 0.072 * Math.sin(phase - 0.52)) - .22 * g,
        softWrist ? 18 : (rich ? 25 : 10.5), softWrist ? 0.82 : 0.72, dt, still, 0, prepose);
      // Relax into the weight-bearing pose as the elbow unfolds. At startup
      // and in reduced motion this pose is already fully engaged.
      // Chest contact uses the probe's default Rest=1 at full flexion.
      const restTarget = rich ? 1 - open - offer - .9 * bow - wave - cheer - .65 * peekArm
        - 4 * chestEl * (1 - chestEl) - .68 * g :
        1 - 0.92 * open - 0.86 * offer - 0.39 * bow;
      joint('Rest', clamp(restTarget, 0, 1), 10.1, 1, dt, still, 1, prepose);
      // Loose fabric can settle after the hand stops. Drive it by joint speed
      // so holding a pose never leaves the cuff pulled to one side.
      const sleeveGain = rich ? .22 + .12 * Math.max(waveEl, chestEl, cheerEl) : 1;
      joint('Sleeve', sleeveGain * (-0.28 * elbow.v - 0.16 * depth.v - 0.08 * wrist.v), 14, 0.51, dt, still, 0, prepose);
      joint('Hand', (rich ? .82 * open + .84 * offer + .24 * bow + .05 * wrist.v
        + .74 * waveHd + .12 * waveSwing * Math.sin(waveOsc - .95) - .14 * waveLift
        + .2 * heartHd + .1 * heartPress + .22 * heartArcIn + .14 * heartArcOut + .08 * heartHold * breathePulse
        + .24 * prayWr + .2 * prayArcIn + .06 * prayHold * breathePulse
        + .84 * cheerEl + .1 * cheerPump
        + .26 * giggleEl + .58 * peekArm :
        0.23 * open - 0.24 * offer + 0.1 * bow + 0.11 * wrist.v +
        level * 0.095 * Math.sin(phase - 0.84)) - .18 * g, 8.4, 0.74, dt, still, 0, prepose);
      if (rich && side === 'R') joint('HandOpen', Math.max(heartOpen, prayOpen, giggleOpen), 18, 0.92, dt, still, 0, prepose);
      for (const [name, jointState] of joints) {
        put('Echo' + name + side, clamp(jointState.x, name === 'Rest' || name === 'HandOpen' ? 0 : -1, 1));
      }
    };
  }

  function bind(model, settings, state, clock = () => performance.now()) {
    const rig = model.internalModel;
    const put = (key, value) => rig.coreModel.setParameterValueById('Param' + key, value);
    const gain = key => Number.isFinite(settings[key]) ? clamp(settings[key], 0, 1.4) : 1;
    const folded = !!settings.folded;
    const rich = !!settings.rich;
    const arms = settings.arms && !folded ? ['R', 'L'].map(side => armChain(put, side, rich)) : [];
    const available = (rich ? richActions : actions).concat(
      folded ? foldedActions : arms.length ? (rich ? richArmActions : armActions) : []);
    const speed = Math.max(0.5, gain('follow'));
    const channels = new Map();
    let now = clock(), elapsed = 0, dt = 0;
    let px = 0, py = 0, lastMove = -10, nextBlink = 2.43, blink = 0;
    let current = 'rest', requested = '', since = 0, quiet = false;
    let affection = 0, lastPet = -10;
    let lastYaw = 0, hair = 0, velocity = 0;
    let transition = null;

    function smootherstep(x) {
      const u = clamp(x, 0, 1);
      return u * u * u * (u * (6 * u - 15) + 10);
    }

    function beginTransition(kind, opts = {}) {
      const defaults = { 'unfold-out': 0.30, 'unfold-in': 0.52, 'fold-out': 0.30, 'fold-in': 0.56 };
      if (!defaults[kind] || state().reducedMotion) {
        transition = null;
        return;
      }
      transition = {
        kind,
        start: elapsed,
        duration: Number.isFinite(opts.duration) && opts.duration > 0.05 ? opts.duration : defaults[kind],
        prepose: !!opts.prepose
      };
    }

    // Cascaded responses retain velocity while a gesture or cursor target changes.
    function follow(key, target, rate, stages = 2) {
      if (!channels.has(key)) channels.set(key, new Float64Array(stages));
      const data = channels.get(key);
      if (quiet) {
        data.fill(0);
        return 0;
      }
      const mix = 1 - Math.exp(-rate * dt);
      for (let i = 0; i < data.length; ++i) {
        data[i] += (target - data[i]) * mix;
        target = data[i];
      }
      return target;
    }

    function automatic(s) {
      if (s.reducedMotion) return 'rest';
      if (s.mood === 'focus') return 'focus';
      if (s.speaking) return 'speak';
      if (s.thinking) return 'think';
      return '';
    }

    function play(name) {
      if (automatic(state()) || !available.includes(name)) return;
      if (name === 'pet') {
        affection = elapsed - lastPet <= 6.5 ? Math.min(3, affection + 1) : 1;
        lastPet = elapsed;
      } else if (name === requested && elapsed - since < 0.7) return;
      requested = name;
      since = elapsed;
    }

    function setPointer(x, y) {
      if (!Number.isFinite(x) || !Number.isFinite(y) || state().reducedMotion) return;
      px = clamp(x);
      py = clamp(-y);
      lastMove = elapsed;
    }

    rig.eyeBlink = null;
    rig.breath = null;
    if (rich && typeof rig.on === 'function') {
      // Pixi evaluates physics between afterMotionUpdate and beforeModelUpdate.
      rig.on('beforeModelUpdate', () => {
        if (quiet) for (const name of physics) put('Phys' + name, 0);
      });
    }
    rig.on('afterMotionUpdate', () => {
      const stamp = clock();
      dt = clamp((stamp - now) / 1000, 0, 0.05);
      now = stamp;
      const s = state();
      const quietNow = !!s.reducedMotion;
      quiet = quietNow;
      if (!quiet) elapsed += dt;
      else transition = null;
      if (elapsed - lastPet >= 10) affection = 0;
      else if (elapsed - lastPet >= 9) affection = Math.min(1, affection);
      else if (elapsed - lastPet >= 8) affection = Math.min(2, affection);
      const active = automatic(s);
      if (active || elapsed - since > (actions.includes(requested) ? 2.7 : 3.48)) requested = '';
      const action = active || requested || 'rest';
      if (action !== current) {
        current = action;
        since = elapsed;
      }
      const t = elapsed - since;
      const focus = action === 'focus';
      const speak = action === 'speak';
      const redirect = action === 'think' || action === 'listen';
      const lively = rich && s.mode === 'active' && !focus;
      const level = follow('level', focus || s.mode === 'silent' ? 0.2 : lively ? 1.14 : 1, 7);
      const sway = gain('sway') * level;
      const attention = (1 - smooth((elapsed - lastMove - 2.2) / 1.5)) * level;
      const pulse = envelope(t, 0, 0.52, 1.45, 2.35);
      const pet = action === 'pet' ? envelope(t, 0, .38, 1.23, 2.05) : 0;
      const shy = action === 'shy' ? pulse : 0;
      const joy = action === 'joy' ? pulse : 0;
      const wave = action === 'wave' ? envelope(t, 0, .5, 1.75, 2.48) : 0;
      const waveBoth = rich && action === 'waveBoth' ? envelope(t, 0, .5, 1.82, 2.52) : 0;
      const waveLilt = rich && (action === 'wave' || action === 'waveBoth')
        ? envelope(t, .46, .78, 1.62, 1.98) * Math.sin(9.2 * (t - .58) - .35) : 0;
      const heart = action === 'heart' ? pulse : 0;
      const pray = rich && action === 'pray' ? envelope(t, 0, .56, 1.56, 2.4) : 0;
      const cheer = rich && action === 'cheer' ? envelope(t, 0, .44, 1.6, 2.34) : 0;
      const cheerBounce = cheer ? envelope(t, .34, .58, 1.5, 1.88) * (.5 - .5 * Math.cos(10.8 * (t - .42))) : 0;
      const giggle = rich && action === 'giggle' ? envelope(t, 0, .48, 1.52, 2.3) : 0;
      const giggleBob = giggle ? envelope(t, .42, .62, 1.44, 1.82) * Math.sin(14.5 * (t - .42)) : 0;
      const peek = rich && action === 'peek' ? envelope(t, 0, .52, 1.46, 2.26) : 0;
      const peekScan = peek ? Math.sin(5.2 * (t - .42)) * envelope(t, .35, .62, 1.38, 1.82) : 0;
      const sigh = rich && action === 'sigh' ? envelope(t, 0, .58, 1.62, 2.42) : 0;
      const sighIn = rich && action === 'sigh' ? envelope(t, 0, .62, .72, 1.15) : 0;
      const sighOut = rich && action === 'sigh' ? envelope(t, .82, 1.32, 1.72, 2.42) : 0;
      const rock = joy * Math.sin(6.1 * t) + .45 * waveBoth * Math.sin(6.4 * t) + .35 * cheer * Math.sin(7.6 * t);
      const hop = joy * (.5 - .5 * Math.cos(12.2 * t)) + .72 * cheerBounce + .25 * waveBoth * (.5 - .5 * Math.cos(9.2 * t));
      const nuzzle = pet * Math.sin(7.2 * t);
      const feeling = rich && emotions.includes(s.emotion) ? feelings[s.emotion] : null;
      const bow = action === 'curtsy' ? envelope(t, 0.22, 0.89, 1.17, 2.04) : 0;
      const welcome = action === 'welcome' ? envelope(t, 0, 0.46, 1.1, 2.18) : 0;
      const offer = (action === 'offerR' ? -1 : action === 'offerL' ? 1 : 0) *
        envelope(t, 0, 0.4, 1.05, 2.24);
      const looking = rich && action === 'listen' ? pulse : Number(redirect);
      const tilt = action === 'tilt' ? (rich ? 10 : 6.8) * pulse : redirect ? -4.4 * looking : action === 'wink' ? -4 * pulse : 0;
      const nod = action === 'nod' ? -12 * envelope(t, 0, 0.25, 0.36, 0.78)
        + 3 * envelope(t, 0.58, 0.91, 1, 1.44) : 0;
      const shake = action === 'shake' ? Math.sin(5.4 * t) * pulse : 0;
      const reach = action === 'stretch' ? pulse : 0;
      const cycle = 0.5 - 0.5 * Math.cos(elapsed * 1.54 + 0.19 * Math.sin(elapsed * 0.94));
      const breathe = rich ? clamp(.37 + level * (.78 * (cycle - .42) + .07 * Math.sin(2.7 * elapsed) + .044 * Math.sin(3.23 * elapsed + .5)), 0, 1) : cycle;
      const glances = rich && action === 'rest' ? level * smooth(elapsed - lastMove - 1) : 0;
      const glance = envelope(elapsed % 6.7, .51, .6, 1.08, 1.21)
        - .48 * envelope(elapsed % 6.7, 3.18, 3.26, 3.55, 3.64);
      const gazeX = follow('gazeX', redirect ? -0.48 * looking : peek ? .58 * peekScan : (px * attention * (1 - Math.abs(offer))
        + offer * .59) * (1 - shy) + .55 * shy, 25 * speed, 1);
      const gazeY = follow('gazeY', redirect ? 0.42 * looking : focus ? -0.3 : peek ? .22 * peek :
        clamp(py * attention - bow * .53 - Math.abs(offer) * .32) * (1 - shy) + .81 * shy, 23 * speed, 1);
      const cadence = rich && speak ? Math.sin(t * 4.4) + .4 * Math.sin(t * 7.1) : 0;
      const yaw = follow('yaw', (rich ? 27 : 19) * gazeX * gain('turn') + shake * 16 + cadence + 7 * peek * peekScan, 13 * speed)
        + 2.5 * sway * Math.sin(0.61 * elapsed);
      const posture = 1 - Math.max(pet, shy, joy, wave, waveBoth, heart, pray, cheer, giggle, peek, sigh);
      let tGather = 0, tFoldDrop = 0, tFoldOpen = 0, tFoldGrip = 0;
      let tBow = 0, tPitch = 0, tRise = 0, tBlink = 0, tSmile = 0, preposeArms = false, preposeFold = false;
      if (transition && !quiet) {
        const td = Math.max(0, elapsed - transition.start);
        const p = clamp(td / transition.duration, 0, 1);
        const sEase = smootherstep(p);
        const outEase = 1 - Math.pow(1 - p, 2.4);
        if (transition.kind === 'unfold-out') {
          const bell = envelope(p, 0.02, 0.32, 0.66, 1.0);
          tFoldDrop = 0.78 * outEase;
          tFoldOpen = 0.72 * outEase;
          tFoldGrip = -0.88 * outEase;
          tPitch = -2.4 * bell;
          tRise = -1.7 * bell;
          tBlink = 0.76 * envelope(p, 0.10, 0.38, 0.58, 0.92);
        } else if (transition.kind === 'unfold-in') {
          tGather = 1 - sEase;
          preposeArms = transition.prepose;
          transition.prepose = false;
          tPitch = -1.8 * tGather;
          tRise = -1.3 * tGather;
          tBlink = 0.42 * envelope(p, 0.0, 0.08, 0.18, 0.44);
          if (p >= 1) transition = null;
        } else if (transition.kind === 'fold-out') {
          const bell = envelope(p, 0.04, 0.34, 0.68, 1.0);
          tGather = outEase;
          tBow = 0.07 * outEase;
          tPitch = -2.6 * bell;
          tRise = -1.8 * bell;
          tBlink = 0.76 * envelope(p, 0.12, 0.40, 0.60, 0.92);
        } else if (transition.kind === 'fold-in') {
          const easeOut = 1 - sEase;
          const settleWave = envelope(p, 0.34, 0.60, 0.72, 1.0);
          tFoldDrop = 0.58 * easeOut - 0.16 * settleWave;
          tFoldOpen = 0.52 * easeOut - 0.12 * settleWave;
          tFoldGrip = -0.60 * easeOut + 0.36 * settleWave;
          tBow = 0.055 * easeOut;
          tPitch = -2.0 * easeOut - 0.9 * settleWave;
          tRise = -1.4 * easeOut + 0.5 * settleWave;
          tSmile = 0.16 * settleWave;
          preposeFold = transition.prepose;
          transition.prepose = false;
          if (p >= 1) transition = null;
        }
      }
      const pitch = follow('pitch', (feeling ? feeling[7] * posture : 0) - 10.8 * shy
        - (6 + affection) * pet + 2 * nuzzle + 2 * hop + gazeY * (1 - shy) * (rich ? 17 : 12) * gain('turn') + nod + reach * 7 + welcome * 3.5 - bow * (rich ? 16 : 8) + cadence
        + (rich ? 1.2 * wave + 2.2 * waveBoth - 1.6 * heart - 5.5 * pray + 3.4 * cheer - 3.2 * giggle + 2.2 * giggleBob - 4.5 * peek + 2.5 * sighIn - 5.8 * sighOut : 0)
        + (speak ? Math.sin(3.1 * elapsed) * 2.3 : 0) + tPitch, 14 * speed);
      const roll = follow('roll', (feeling ? feeling[8] * posture : 0)
        + (7 + affection) * pet + 2.7 * nuzzle - 6 * shy + 9 * rock - 6 * wave - 1.3 * waveLilt + 5 * heart + 4.5 * pray + 4.5 * giggle + 1.4 * giggleBob + 12.2 * peek - 3.5 * sighOut
        + tilt - gazeX * 2.4 + welcome * 3.6 - bow * (rich ? 4.2 : 2.2) + (rich ? 7 * offer + cadence : 0), 11)
        + 1.5 * sway * Math.sin(0.77 * elapsed);
      const shift = rich ? sway * (1.16 * Math.sin(.83 * elapsed) + .58 * Math.sin(1.42 * elapsed)) : 0;
      const body = follow('body', yaw * 0.23 - roll * 0.14 + offer * 1.67 + 4.6 * peek + (rich ? 2.4 * bow : 0) + shift, 6);
      put('AngleX', clamp(yaw, -30, 30));
      put('AngleY', clamp(pitch + 1.7 * sway * breathe, -20, 20));
      put('AngleZ', rich ? clamp(roll, -15, 15) : clamp(roll, -10, 10));
      put('BodyAngleX', rich ? clamp(body, -10, 10) : body);
      put('Breath', follow('breath', clamp(breathe * (rich ? 1 : .75) + reach * 0.55 + .35 * hop + .45 * pray + (1 - breathe) * .9 * sighIn - .3 * sighOut, 0, 1), 10));
      if (rich) {
        const rise = 5 * hop - 1.4 * shy + 2.3 * (breathe - .4) + .16 * pitch - 5.2 * bow + 2 * reach + .7 * wave + 1.4 * waveBoth + .5 * heart + 1.2 * pray + 1.6 * cheer + 1.4 * giggleBob - 1.5 * peek + 2.6 * sighIn - 2.4 * sighOut + tRise;
        put('BodyAngleY', follow('rise', clamp(rise, -10, 10), 6));
        put('BodyAngleZ', follow('lean', clamp(7 * rock - 1.15 * shift + .18 * roll + 3.6 * offer - 2.8 * bow - .9 * wave - .55 * waveLilt + .8 * heart + .9 * pray + 3.8 * peek - 1.2 * sighOut - .1 * body, -10, 10), 5));
      }

      if (arms.length || folded || rich) {
        const dip = rich ? .022 * breathe + .04 * Math.max(0, -nod / 12) + .26 * peek + .22 * sighOut + .08 * pray : 0;
        put('EchoBow', follow('bow', clamp(bow + tBow + dip * (1 - bow), 0, 1), 13));
      }
      if (rich) {
        const skirtLift = action === 'curtsy'
          ? (folded ? .42 * bow : envelope(t, .14, .8, 1.24, 2.08))
          : .14 * hop;
        put('EchoSkirt', follow('skirt', clamp(skirtLift, 0, 1), 11));
      }
      if (folded) {
        // The two palms share one contact point. Each elbow independently
        // absorbs shoulder movement while the hands stay together.
        const settle = action === 'settle' ? envelope(t, 0.06, 0.77, 1, 2.32) : 0;
        const shift = Math.sin(0.71 * elapsed + 0.3) * 0.085 * sway;
        const carry = follow('carry', .85 * rock - .35 * shy + .26 * giggleBob + .55 * peek + 0.048 * body + shift + (rich ? .4 : -.36) * settle, 6);
        const easeTarget = .67 * hop + .72 * shy + .88 * pray + .52 * cheer + .56 * giggle + .16 * giggleBob + .32 * peek + .26 * sighIn - .34 * sighOut
          + (breathe - 0.45) * 0.32 * sway + (rich ? -.28 : 0.44) * bow + (rich ? .81 : .68) * settle - tFoldDrop;
        if (preposeFold) {
          channels.set('join', new Float64Array([easeTarget, easeTarget]));
          channels.set('grip', new Float64Array([tFoldGrip, tFoldGrip]));
          channels.set('EchoFoldR', new Float64Array([-tFoldOpen, -tFoldOpen]));
          channels.set('EchoFoldL', new Float64Array([-tFoldOpen, -tFoldOpen]));
        }
        const joinRate = transition ? 16 : 11;
        const gripRate = transition ? 15 : 9;
        const joinVal = follow('join', easeTarget, joinRate);
        put('EchoJoinX', clamp(carry));
        put('EchoJoinY', clamp(joinVal));
        for (const sign of [-1, 1]) {
          const elbow = sign < 0 ? 'EchoFoldR' : 'EchoFoldL';
          const sleeve = 0.09 * Math.sin(elapsed * 1.19 + sign) * sway;
          put(elbow, clamp(follow(elbow, sleeve + easeTarget * 0.55 + sign * carry * 0.56 - tFoldOpen, (transition ? 16 : 12) + sign)));
        }
        const grip = follow('grip', .48 * shy + .86 * pray + .72 * cheer + .52 * giggle + .22 * peek - .25 * sighOut + (rich ? .89 : .64) * settle + 0.28 * bow + 0.18 * breathe * sway + tFoldGrip, gripRate);
        put('EchoGrip', rich ? clamp(grip) : grip);
      }
      for (const update of arms) update(dt, quiet, action, t, elapsed, breathe, body, roll, sway, tGather, preposeArms);

      // Inertial follow through on the outer locks, then the heavier hem.
      velocity += (lastYaw - yaw) * 0.25 + dt * (-64 * hair - 9 * velocity);
      lastYaw = yaw;
      hair += velocity * dt;
      if (quiet) hair = velocity = 0;
      const breeze = rich ? .22 : 1;
      put('EchoHair', breeze * clamp(hair + 0.27 * sway * Math.sin(1.32 * elapsed)));
      put('EchoHem', breeze * follow('hem', body * -0.09 + 0.29 * sway * Math.sin(elapsed), 4));

      if (elapsed > nextBlink + .2) {
        const intervals = rich ? [4.25, 3.54, .34, 5.11, 3.75, 2.9, 4.68, .37, 3.38] : [4.25, 3.54, .39, 5.11, 3.75];
        nextBlink += intervals[blink++ % intervals.length];
      }
      const closing = envelope(elapsed - nextBlink, -0.095, 0, 0.025, 0.156);
      const wink = follow('wink', action === 'wink' ? envelope(t, 0.24, 0.38, 0.72, 0.9) : 0, 32, 1);
      const resting = follow('resting', Math.max(reach, bow * bow, pet, joy * .92, pray, giggle * .92, sigh * .92), 13);
      const open = quiet ? 1 : 1 - Math.max(resting, tBlink, rich && action === 'wink' ? 0 : closing);
      put('EyeLOpen', Math.min(open, 1 - wink));
      put('EyeROpen', open);
      put('EyeBallX', clamp(gazeX * 0.81 + glances * (-.21 * glance + .016 * Math.sin(4.3 * elapsed))));
      put('EyeBallY', clamp(gazeY * 0.68 - glances * (.065 * glance + .011 * Math.cos(3.1 * elapsed))));

      if (rich) {
        const expression = redirect ? 'think' : action.startsWith('offer') ? 'offer' : action;
        let weight = pulse;
        if (speak || focus) weight = 1;
        else if (redirect) weight = looking;
        else if (action === 'pet') weight = pet;
        else if (action === 'wave') weight = wave;
        else if (action === 'waveBoth') weight = waveBoth;
        else if (action === 'pray') weight = pray;
        else if (action === 'cheer') weight = cheer;
        else if (action === 'giggle') weight = giggle;
        else if (action === 'peek') weight = peek;
        else if (action === 'sigh') weight = sigh;
        else if (action === 'curtsy') weight = bow;
        else if (action === 'settle') weight = envelope(t, .04, .57, 1.22, 2.34);
        else if (action === 'welcome') weight = welcome;
        else if (expression === 'offer') weight = Math.abs(offer);
        const [jaw, lips] = speak ? articulation(t) : [0, 0];
        const face = action === 'pet' ? [.08, .64 + .07 * affection, 1, .58 + .12 * affection, .21, .25, 0]
          : action === 'giggle' ? [clamp(.26 + .12 * giggleBob, 0, .9), .82, .96, .8, .26, .22, -.05]
          : speak ? [jaw, lips, .23, .17, .15 + .32 * jaw, .1, .07 * cadence] : expressions[expression];
        // Filter the composite targets below. Preserve closures and rounded
        // vowels even under strong smiles, and let explicit gestures peak.
        function blend(index, idle = 0) {
          const base = feeling ? feeling[index] : idle;
          if (!face) return base;
          if (speak && feeling) {
            if (index === 0) return jaw;
            if (index === 1) return .74 * lips + .26 * base;
            return .82 * base + .18 * face[index];
          }
          const intensity = feeling && (focus || redirect) ? .2 * weight : weight;
          return base + intensity * (face[index] - base);
        }
        put('MouthOpenY', follow('jaw', blend(0), 39, 1));
        put('MouthForm', follow('lips', blend(1, lively ? .28 : .12), 25, 1));
        put('Cheek', follow('flush', blend(3, .045 * level), 8));
        for (const side of ['L', 'R']) {
          const offset = (side === 'L' ? 1 : -1) * blend(6);
          const smile = blend(2, lively ? .16 : .05) + tSmile;
          put('Eye' + side + 'Smile', follow('smile' + side, clamp(smile + .2 * wink * (side === 'L' ? 1 : -1), 0, 1), 17));
          put('Brow' + side + 'Y', follow('lift' + side, blend(4) + offset, 15));
          put('Brow' + side + 'Angle', follow('angle' + side, blend(5) - .5 * offset, 14));
        }
        return;
      }

      // A closed-mouth drawing supports small lip motion, without a separate mouth texture.
      const beat = Math.sin(elapsed * 10.5 + 0.7 * Math.sin(elapsed * 4.8));
      const pause = envelope(t % 2.6, 2.07, 2.23, 2.39, 2.6);
      put('MouthOpenY', follow('mouth', speak ? beat * beat * (1 - pause) : 0, 22, 1));
    });
    function snapshot() {
      const filtered = Object.fromEntries(Array.from(channels, ([k, data]) => [k, Array.from(data)]));
      const pose = {};
      for (const k of ['yaw','pitch','roll','body','gazeX','gazeY']) {
        const values = filtered[k];
        pose[k] = values ? values[values.length - 1] : 0;
      }
      return { ...pose, px, py, lastMove, elapsed, nextBlink, blink, affection, lastPet,
        current, requested, since, lastYaw, hair, velocity, channels: filtered };
    }
    function hydrate(snap) {
      if (!snap) return;
      ({ px, py, lastMove, elapsed, nextBlink, blink, affection, lastPet,
        current, requested, since, lastYaw, hair, velocity } = snap);
      channels.clear();
      for (const [k, values] of Object.entries(snap.channels)) channels.set(k, Float64Array.from(values));
      now = clock();
    }
    return { play, setPointer, beginTransition, snapshot, hydrate, get affection() { return affection; },
      get action() { return current; } };
  }
  root.EchoOriginal = { actions, armActions, foldedActions, richActions, richArmActions, emotions, bind };
})(globalThis);
