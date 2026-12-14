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

  function bind(model, settings, state, clock = () => performance.now()) {
    const rig = model.internalModel;
    const put = (key, value) => rig.coreModel.setParameterValueById('Param' + key, value);
    const gain = key => Number.isFinite(settings[key]) ? clamp(settings[key], 0, 1.4) : 1;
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
      if (automatic(state()) || !actions.includes(name)) return;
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
      if (active || elapsed - since > 2.7) requested = '';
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
      const tilt = action === 'tilt' ? 6.8 * pulse : redirect ? -4.4 : action === 'wink' ? -4 * pulse : 0;
      const nod = action === 'nod' ? -12 * envelope(t, 0, 0.25, 0.36, 0.78)
        + 3 * envelope(t, 0.58, 0.91, 1, 1.44) : 0;
      const shake = action === 'shake' ? Math.sin(5.4 * t) * pulse : 0;
      const reach = action === 'stretch' ? pulse : 0;
      const breathe = 0.5 - 0.5 * Math.cos(elapsed * 1.54 + 0.19 * Math.sin(elapsed * 0.94));
      const gazeX = follow('gazeX', redirect ? -0.48 : px * attention, 25 * speed, 1);
      const gazeY = follow('gazeY', redirect ? 0.42 : focus ? -0.3 : py * attention, 23 * speed, 1);
      const yaw = follow('yaw', 19 * gazeX * gain('turn') + shake * 16, 13 * speed)
        + 2.5 * sway * Math.sin(0.61 * elapsed);
      const pitch = follow('pitch', gazeY * 12 * gain('turn') + nod + reach * 7
        + (speak ? Math.sin(3.1 * elapsed) * 2.3 : 0), 14 * speed);
      const roll = follow('roll', tilt - gazeX * 2.4, 11)
        + 1.5 * sway * Math.sin(0.77 * elapsed);
      const body = follow('body', yaw * 0.23 - roll * 0.14, 6);
      put('AngleX', clamp(yaw, -30, 30));
      put('AngleY', clamp(pitch + 1.7 * sway * breathe, -20, 20));
      put('AngleZ', clamp(roll, -10, 10));
      put('BodyAngleX', body);
      put('Breath', follow('breath', clamp(breathe * 0.75 + reach * 0.55, 0, 1), 10));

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
      const resting = follow('resting', reach, 13);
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
  root.EchoOriginal = { actions, bind };
})(globalThis);
