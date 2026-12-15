// The original illustration is one ArtMesh. All actions share its native parameters.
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

  // Each joint holds its own velocity. A new request retargets the current pose,
  // including a hand still catching up with a change of direction at the elbow.
  function armChain(put, side) {
    const sign = side === 'R' ? 1 : -1;
    const joints = new Map();

    function joint(name, target, rate, damping, dt, still, neutral = 0) {
      if (!joints.has(name)) joints.set(name, { x: neutral, v: 0 });
      const z = joints.get(name);
      if (still) {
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

    return function update(dt, still, action, t, time, breath, body, roll, level) {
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
      const weight = clamp(sign * (body * 0.039 - roll * 0.014), -0.26, 0.26);
      const drift = 0.025 * Math.sin(phase) + 0.016 * Math.sin(0.61 * time - sign);
      const lift = 0.54 * open + 0.44 * offer + 0.14 * bow;
      const shoulder = joint('Clavicle', lift + level * (0.12 * (breath - 0.5) + weight * 0.34 + drift),
        13.5, 0.90, dt, still);
      const extension = 0.48 * open + 0.32 * offer + 0.33 * bow;
      const upper = joint('UpperArm', extension + 0.14 * shoulder.x + level * (drift - weight * 0.1),
        11.2, 0.93, dt, still);
      const flex = 0.41 * open + 0.61 * offer - 0.22 * returning - 0.15 * bow;
      const elbow = joint('Elbow', flex + level * (0.11 * weight -
        0.039 * Math.cos(phase - 0.24)) - 0.044 * upper.v, 9.8, 0.85, dt, still);
      const depth = joint('Reach', 0.47 * open + 0.69 * offer + 0.21 * bow, 10.8, 0.91, dt, still);
      const wrist = joint('Wrist', -0.24 * upper.x - 0.38 * elbow.x - 0.086 * elbow.v +
        0.36 * offer - 0.23 * returning + 0.09 * bow + level * 0.072 * Math.sin(phase - 0.52),
        10.5, 0.72, dt, still);
      // Relax into the weight-bearing pose as the elbow unfolds. At startup
      // and in reduced motion this pose is already fully engaged.
      joint('Rest', 1 - 0.92 * open - 0.86 * offer - 0.39 * bow, 10.1, 1, dt, still, 1);
      // Loose fabric can settle after the hand stops. Drive it by joint speed
      // so holding a pose never leaves the cuff pulled to one side.
      joint('Sleeve', -0.28 * elbow.v - 0.16 * depth.v - 0.08 * wrist.v, 14, 0.51, dt, still);
      joint('Hand', 0.23 * open - 0.24 * offer + 0.1 * bow + 0.11 * wrist.v +
        level * 0.095 * Math.sin(phase - 0.84), 8.4, 0.74, dt, still);
      for (const [name, jointState] of joints) put('Echo' + name + side, clamp(jointState.x));
    };
  }

  function bind(model, settings, state, clock = () => performance.now()) {
    const rig = model.internalModel;
    const put = (key, value) => rig.coreModel.setParameterValueById('Param' + key, value);
    const gain = key => Number.isFinite(settings[key]) ? clamp(settings[key], 0, 1.4) : 1;
    const folded = !!settings.folded;
    const arms = settings.arms && !folded ? ['R', 'L'].map(side => armChain(put, side)) : [];
    const available = actions.concat(folded ? foldedActions : arms.length ? armActions : []);
    const speed = Math.max(0.5, gain('follow'));
    const channels = new Map();
    let now = clock(), elapsed = 0, dt = 0;
    let px = 0, py = 0, lastMove = -10, nextBlink = 2.43, blink = 0;
    let current = 'rest', requested = '', since = 0, quiet = false;
    let lastYaw = 0, hair = 0, velocity = 0;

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
      if (name === requested && elapsed - since < 0.7) return;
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
    rig.on('afterMotionUpdate', () => {
      const stamp = clock();
      dt = clamp((stamp - now) / 1000, 0, 0.05);
      now = stamp;
      const s = state();
      quiet = !!s.reducedMotion;
      if (!quiet) elapsed += dt;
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
      const level = follow('level', focus || s.mode === 'silent' ? 0.2 : 1, 7);
      const sway = gain('sway') * level;
      const attention = (1 - smooth((elapsed - lastMove - 2.2) / 1.5)) * level;
      const pulse = envelope(t, 0, 0.52, 1.45, 2.35);
      const bow = action === 'curtsy' ? envelope(t, 0.22, 0.89, 1.17, 2.04) : 0;
      const welcome = action === 'welcome' ? envelope(t, 0, 0.46, 1.1, 2.18) : 0;
      const offer = (action === 'offerR' ? -1 : action === 'offerL' ? 1 : 0) *
        envelope(t, 0, 0.4, 1.05, 2.24);
      const tilt = action === 'tilt' ? 6.8 * pulse : redirect ? -4.4 : action === 'wink' ? -4 * pulse : 0;
      const nod = action === 'nod' ? -12 * envelope(t, 0, 0.25, 0.36, 0.78)
        + 3 * envelope(t, 0.58, 0.91, 1, 1.44) : 0;
      const shake = action === 'shake' ? Math.sin(5.4 * t) * pulse : 0;
      const reach = action === 'stretch' ? pulse : 0;
      const breathe = 0.5 - 0.5 * Math.cos(elapsed * 1.54 + 0.19 * Math.sin(elapsed * 0.94));
      const gazeX = follow('gazeX', redirect ? -0.48 : px * attention * (1 - Math.abs(offer)) + offer * 0.59, 25 * speed, 1);
      const gazeY = follow('gazeY', redirect ? 0.42 : focus ? -0.3 : clamp(py * attention - bow * 0.53 - Math.abs(offer) * 0.32), 23 * speed, 1);
      const yaw = follow('yaw', 19 * gazeX * gain('turn') + shake * 16, 13 * speed)
        + 2.5 * sway * Math.sin(0.61 * elapsed);
      const pitch = follow('pitch', gazeY * 12 * gain('turn') + nod + reach * 7 + welcome * 3.5 - bow * 8
        + (speak ? Math.sin(3.1 * elapsed) * 2.3 : 0), 14 * speed);
      const roll = follow('roll', tilt - gazeX * 2.4 + welcome * 3.6 - bow * 2.2, 11)
        + 1.5 * sway * Math.sin(0.77 * elapsed);
      const body = follow('body', yaw * 0.23 - roll * 0.14 + offer * 1.67, 6);
      put('AngleX', clamp(yaw, -30, 30));
      put('AngleY', clamp(pitch + 1.7 * sway * breathe, -20, 20));
      put('AngleZ', clamp(roll, -10, 10));
      put('BodyAngleX', body);
      put('Breath', follow('breath', clamp(breathe * 0.75 + reach * 0.55, 0, 1), 10));

      if (arms.length || folded) put('EchoBow', follow('bow', bow, 13));
      if (folded) {
        // The two palms share one contact point. Each elbow independently
        // absorbs shoulder movement while the hands stay together.
        const settle = action === 'settle' ? envelope(t, 0.06, 0.77, 1, 2.32) : 0;
        const shift = Math.sin(0.71 * elapsed + 0.3) * 0.085 * sway;
        const carry = follow('carry', 0.048 * body + shift - 0.36 * settle, 6);
        const ease = (breathe - 0.45) * 0.32 * sway + 0.44 * bow + 0.68 * settle;
        put('EchoJoinX', clamp(carry));
        put('EchoJoinY', clamp(follow('join', ease, 9)));
        for (const sign of [-1, 1]) {
          const elbow = sign < 0 ? 'EchoFoldR' : 'EchoFoldL';
          const sleeve = 0.09 * Math.sin(elapsed * 1.19 + sign) * sway;
          put(elbow, clamp(follow(elbow, sleeve + ease * 0.55 + sign * carry * 0.56, 11 + sign)));
        }
        put('EchoGrip', follow('grip', 0.64 * settle + 0.28 * bow + 0.18 * breathe * sway, 7));
      }
      for (const update of arms) update(dt, quiet, action, t, elapsed, breathe, body, roll, sway);

      // Inertial follow through on the outer locks, then the heavier hem.
      velocity += (lastYaw - yaw) * 0.25 + dt * (-64 * hair - 9 * velocity);
      lastYaw = yaw;
      hair += velocity * dt;
      if (quiet) hair = velocity = 0;
      put('EchoHair', clamp(hair + 0.27 * sway * Math.sin(1.32 * elapsed)));
      put('EchoHem', follow('hem', body * -0.09 + 0.29 * sway * Math.sin(elapsed), 4));

      if (elapsed > nextBlink + 0.2) nextBlink += [4.25, 3.54, 0.39, 5.11, 3.75][blink++ % 5];
      const closing = envelope(elapsed - nextBlink, -0.095, 0, 0.025, 0.156);
      const wink = follow('wink', action === 'wink' ? envelope(t, 0.24, 0.38, 0.72, 0.9) : 0, 32, 1);
      const resting = follow('resting', Math.max(reach, bow * bow), 13);
      const open = quiet ? 1 : 1 - Math.max(resting, closing);
      put('EyeLOpen', Math.min(open, 1 - wink));
      put('EyeROpen', open);
      put('EyeBallX', gazeX * 0.81);
      put('EyeBallY', gazeY * 0.68);

      // A closed-mouth drawing supports small lip motion, without a separate mouth texture.
      const beat = Math.sin(elapsed * 10.5 + 0.7 * Math.sin(elapsed * 4.8));
      const pause = envelope(t % 2.6, 2.07, 2.23, 2.39, 2.6);
      put('MouthOpenY', follow('mouth', speak ? beat * beat * (1 - pause) : 0, 22, 1));
    });
    return { play, setPointer, get action() { return current; } };
  }
  root.EchoOriginal = { actions, armActions, foldedActions, bind };
})(globalThis);
