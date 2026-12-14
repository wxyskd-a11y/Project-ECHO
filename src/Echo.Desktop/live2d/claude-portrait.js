// Portrait rig. Distances are normalized to the stage, angles are Cubism degrees.
// The three cascaded filters retain position, velocity and acceleration across retargets.
(function (root) {
  'use strict';
  const poses = {
    rest: [0, 0, 0, 0, 0, 0],
    wave: [8, -225, 32, -2, 4, -2],
    think: [-24, -165, 12, 7, 116, 4],
    heart: [-1, -6, 2, -1, 146, 23],
    tuck: [2, -4, 2, 7, 192, -53],
    fold: [-7, -91, -16, 0, 91, -15],
    stretch: [14, -6, 1, -13, 6, 1],
    bloom: [3, -232, 42, -2, 145, 20]
  };
  // Eye lead X/Y, roll, smile, brow lift and body turn.
  const reactions = {
    rest: [0, 0, 0, 0.18, 0, 0],
    wave: [-0.46, 0.2, 7, 0.82, 0.31, -3],
    think: [-0.18, 0.25, 3, 0.05, 0.08, -1],
    heart: [0.12, -0.27, -4, 0.53, 0.14, 1],
    tuck: [0.35, -0.09, -5, 0.49, 0.2, 3],
    fold: [0, -0.21, 1, 0.2, -0.06, 0],
    stretch: [0.09, 0.5, 3, 0.54, 0.2, 0],
    bloom: [-0.76, -0.1, 5, 0.75, 0.28, -3]
  };
  const names = ['ShoulderR', 'ElbowR', 'WristR', 'ShoulderL', 'ElbowL', 'WristL'];
  const limit = (v, min = -1, max = 1) => Math.max(min, Math.min(max, v));
  const ease = (t) => {
    t = limit(t, 0, 1);
    return t * t * (3 - 2 * t);
  };
  const pulse = (a, b, c, d, t) => ease((t - a) / (b - a)) * (1 - ease((t - c) / (d - c)));
  function bind(model, cfg, getState, clock = () => performance.now()) {
    const rig = model.internalModel;
    const set = (id, value) => rig.coreModel.setParameterValueById('Param' + id, value);
    const gain = (k) => (Number.isFinite(cfg[k]) ? limit(cfg[k], 0, 1.5) : 1);
    const turn = gain('turn'),
      sway = gain('sway'),
      speed = Math.max(0.5, gain('follow'));
    let previous = clock(),
      time = 0,
      x = 0,
      y = 0,
      moved = -10,
      idle = 0;
    let current = 'rest',
      manual = '',
      manualAt = 0,
      changed = 0,
      talkingAt = 0,
      talking = false;
    let lastYaw = 0,
      ribbon = 0,
      ribbonSpeed = 0,
      nextBlink = 3.47,
      blinkIndex = 0;
    let dt = 0,
      frozen = false;
    const channels = Object.create(null);
    function track(id, target, rate, stages = 1) {
      const v = channels[id] || (channels[id] = new Float64Array(stages));
      if (frozen) {
        v.fill(0);
        return 0;
      }
      const k = 1 - Math.exp(-dt * rate);
      for (let j = 0; j < v.length; j++) {
        v[j] += (target - v[j]) * k;
        target = v[j];
      }
      return target;
    }
    function play(name) {
      const s = getState();
      if (
        !Object.prototype.hasOwnProperty.call(poses, name) ||
        s.reducedMotion ||
        s.thinking ||
        s.speaking ||
        s.mood === 'focus'
      )
        return;
      if (name === manual && time - manualAt < 0.7) return;
      manual = name;
      manualAt = idle = time;
    }
    function setPointer(nx, ny) {
      if (!Number.isFinite(nx + ny)) return;
      x = limit(nx);
      y = limit(-ny);
      moved = idle = time;
    }
    // Write animation inputs immediately before the native Cubism physics pass.
    // The stock blink and breath generators must not add a second set of curves.
    rig.eyeBlink = null;
    rig.breath = null;
    rig.on('afterMotionUpdate', () => {
      const now = clock();
      dt = limit((now - previous) / 1000, 0, 0.05);
      previous = now;
      const s = getState(),
        focus = s.mood === 'focus',
        quiet = s.mode === 'silent';
      frozen = !!s.reducedMotion;
      if (!frozen) time += dt;
      if (s.speaking && !talking) talkingAt = time;
      talking = !!s.speaking;
      if (time - manualAt > (manual === 'wave' ? 2.72 : 3.35) || focus || s.thinking || talking || frozen)
        manual = '';
      if (time - idle > 74 && !quiet && !focus && !talking && !s.thinking) play('stretch');
      const action = frozen
        ? 'rest'
        : focus
          ? 'fold'
          : s.thinking
            ? 'think'
            : talking && time - talkingAt < 3.7
              ? 'heart'
              : manual || 'rest';
      if (action !== current) {
        current = action;
        changed = time;
      }
      const age = time - changed;
      const [gx, gy, roll, smile, brow, lean] = reactions[action];
      const wave = action === 'wave',
        bloom = action === 'bloom',
        tuck = action === 'tuck';
      const close = action === 'think' || tuck;
      const energy = frozen ? 0 : (focus || quiet ? 0.23 : s.mode === 'active' ? 1.1 : 1) * sway;
      const accent = pulse(0, 0.56, 1.96, 2.92, age);
      const lead =
        action === 'rest' ? 0 : bloom ? 1 - ease((age - 1.9) / 0.7) : 1 - ease((age - 0.45) / 0.75);
      const attention =
        (1 - ease((time - moved - 2.6) / 1.6)) * (focus || quiet ? 0.12 : 1) * (close ? 0.13 : 1);
      const feel = track('energy', energy * (close ? 0.35 : 1), 8, 2);
      const lookX = track('eyesX', gx * lead + x * attention * (1 - lead), 24 * speed);
      const lookY = track(
        'eyesY',
        (gy + (bloom ? 0.39 * ease((age - 0.8) / 0.93) : 0)) * lead + y * attention * (1 - lead),
        21 * speed
      );
      const yaw = track('yaw', lookX, 12 * speed, 2);
      const pitch = track('pitch', lookY, 11 * speed, 2);
      const torso = track('torso', yaw, 7 * speed, 2);
      const tilt = track('tilt', roll * (close ? 0.85 : accent), 9, 2);
      const breath = 0.5 - 0.5 * Math.cos(time * 1.41 + 0.17 * Math.sin(0.61 * time));
      const angle = yaw * 22 * turn + feel * (2.4 * Math.sin(0.71 * time) + 0.89 * Math.sin(1.39 * time));
      const nod = track('nod', talking ? Math.sin(3.3 * time) * 1.6 : 0, 7, 2);
      set('EyeBallX', lookX * 0.65);
      set('EyeBallY', lookY * 0.48);
      set('AngleX', angle);
      set('AngleY', pitch * 14 * turn + nod + feel * (breath * 3 - 1.2));
      set('AngleZ', tilt - yaw * 2.4 + feel * 2.1 * Math.sin(0.69 * time + 0.31));
      set('BodyAngleX', torso * 6 * turn + track('lean', lean * accent, 5, 2));
      set('BodyAngleY', feel * 1.67 * (breath - 0.5));
      set('BodyAngleZ', tilt * 0.21 + feel * 0.84 * Math.sin(0.57 * time));
      set('Breath', frozen ? 0 : breath * 0.68);
      // The ribbon is anchored under the flower. Its free end catches up after the head settles.
      ribbonSpeed +=
        limit((lastYaw - angle) * 0.31, -1.2, 1.2) + dt * (-86 * ribbon - 10 * ribbonSpeed - tilt * 1.35);
      lastYaw = angle;
      ribbon = limit(ribbon + dt * ribbonSpeed);
      if (frozen) ribbon = ribbonSpeed = 0;
      set('EchoRibbon', ribbon);
      if (time > nextBlink + 0.2) nextBlink += [4.17, 5.29, 3.52, 0.38, 4.21][blinkIndex++ % 5];
      const blink = 1 - pulse(-0.09, 0, 0.024, 0.168, time - nextBlink);
      const smileEyes =
        wave || action === 'stretch'
          ? pulse(0.85, 1, 1.19, 1.45, age)
          : bloom
            ? pulse(2, 2.15, 2.32, 2.52, age)
            : 0;
      const lid = track('lid', smileEyes, 26);
      const open = frozen ? 1 : Math.min(1 - lid, blink) * (0.939 + feel * 0.024 * Math.sin(time * 1.51));
      set('EyeLOpen', open);
      set('EyeROpen', open);
      set('EyeLSmile', lid);
      set('EyeRSmile', lid);
      const joy = track('smile', s.mood === 'happy' ? 0.8 : smile, 10, 2);
      const lift = track('brow', brow + lid * 0.09, 9, 2);
      const ask = track(
        'ask',
        action === 'think' ? 0.17 : talking ? 0.07 * Math.sin(3.45 * time) : 0,
        10,
        2
      );
      set('BrowLY', lift + ask);
      set('BrowRY', lift - ask * 0.63);
      set('BrowLAngle', ask);
      set('BrowRAngle', -ask);
      set('EyeLSquint', joy * 0.08);
      set('EyeRSquint', joy * 0.08);
      set('EyeBallForm', joy * 0.15);
      set('Cheek', joy * 0.47);
      set('MouthForm', joy);
      const syllable = Math.sin(time * 9.3 + 0.44 * Math.sin(4.61 * time));
      const vowel = talking
        ? syllable * syllable * (0.64 + 0.23 * Math.cos(time * 11.2))
        : wave
          ? 0.48 * pulse(0.63, 0.96, 1.34, 1.72, age)
          : 0;
      // Streaming supplies speaking state only. Blend a changing vowel
      // shape with the aperture, leaving small gaps between phrases.
      const phrase = 1 - 0.92 * pulse(2.26, 2.4, 2.51, 2.63, (time - talkingAt) % 2.89);
      const aperture = track('mouth', talking ? vowel * phrase : vowel, 24);
      set('MouthOpenY', aperture);
      const vowelIndex = 2 + 2 * Math.sin(time * 3.88 + 0.5 * Math.sin(time * 2.1));
      for (let i = 0; i < 5; i++) {
        const weight = 1 - ease(Math.abs(i - vowelIndex));
        set('AIUEO'[i], track('voice' + i, talking ? weight * aperture * 0.36 : 0, 16));
      }
      const beat = wave ? Math.sin((age - 0.62) * 7.25) * pulse(0.48, 0.88, 1.99, 2.56, age) : 0;
      for (const side of [0, 3]) {
        const sign = side === 0 ? 1 : -1;
        const arm = poses[action];
        const i = side + 1;
        // No reset on interruption. Slow down a reversal across the entire arm span.
        const prior = channels[names[i]]?.[2] ?? 0;
        const range = ease((Math.abs(prior - arm[i]) - 68) / 140);
        const elbow = track(names[i], arm[i] + (side === 0 ? beat * 3 : 0), 8.4 - range * 3, 3);
        const outward = sign * elbow;
        const arc = pulse(0, 22, 60, 108, outward);
        const shoulderTarget = arm[side] - sign * 15.5 * arc + (side === 0 ? beat : 0);
        const shoulder = track(names[side], shoulderTarget, 11, 3);
        const wristTarget =
          arm[i + 1] +
          (side === 0 && action !== 'fold' ? -13 * pulse(40, 93, 130, 165, -elbow) : 0) +
          (side === 0 ? beat * 18 : tuck ? Math.sin(age * 3) * 5 * accent : 0);
        const wrist = track(names[i + 1], wristTarget, 10, 3);
        set('Echo' + names[side], shoulder + feel * (0.58 * Math.sin(time * 1.39 + side) + torso * 1.3));
        set('Echo' + names[i], elbow + feel * 0.52 * Math.sin(time * 1.37 + side - 0.14));
        set('Echo' + names[i + 1], wrist + feel * 0.96 * Math.sin(time * 1.3 + side - 0.29));
        const hand =
          side === 0
            ? ease((-elbow - 48) / 14) + ease((-elbow - 134) / 11) + ease((-elbow - 191) / 8)
            : ease((elbow - 118) / 18) + ease((elbow - 163) / 15);
        set('EchoHand' + (side === 0 ? 'R' : 'L'), hand);
      }
    });
    return {
      play,
      setPointer,
      get action() {
        return current;
      },
      get bloomTime() {
        return current === 'bloom' ? time - changed : 0;
      }
    };
  }
  // Project the actual palm mesh into stage coordinates at either zoom level.
  function sunflower(g, model, age, palm, screen) {
    if (g.visible) {
      g.clear();
      g.visible = false;
    }
    if (!model || age <= 0.81 || age >= 2.94 || !palm) return;
    const rig = model.internalModel,
      id = rig.getDrawableIndex(palm);
    if (id < 0) return;
    const xy = rig.getDrawableVertices(id);
    let left = Infinity,
      right = -Infinity,
      top = Infinity;
    for (let i = 0; i < xy.length; i += 2) {
      left = Math.min(left, xy[i]);
      right = Math.max(right, xy[i]);
      top = Math.min(top, xy[i + 1]);
    }
    const origin = rig.localTransform.apply({ x: (left + right) / 2, y: top });
    const tip = model.toGlobal(origin);
    const lift = ease((age - 0.81) / 0.94),
      fade = ease((age - 2.04) / 0.9);
    const size = Math.min(14, screen.width * 0.046);
    const radius = screen.width / 2;
    const x = tip.x + size * lift * 1.35;
    const y = tip.y - size * (0.26 + 1.6 * lift + 0.9 * fade);
    // Reserve a petal radius inside the portal's curved top edge.
    const inner = Math.max(0, radius - size * 1.5);
    const ceiling = radius - Math.sqrt(Math.max(0, inner * inner - (x - radius) ** 2));
    g.visible = true;
    g.position.set(x, Math.max(y, ceiling));
    g.rotation = age * 0.4;
    g.scale.set(size * (0.05 + lift));
    g.alpha = (1 - fade) * ease((age - 0.81) / 0.32);
    for (let i = 6; i > 0; i--) {
      g.beginFill(0xff9f33, 0.045)
        .drawCircle(0, 0, i * 0.32)
        .endFill();
    }
    for (let i = 0; i < 12; i++) {
      const a = (i * Math.PI) / 6,
        x = Math.cos(a),
        y = Math.sin(a);
      const r = 0.96 + 0.18 * Math.sin(i + age * 5) + fade * 0.8;
      g.beginFill(i % 2 ? 0xffb347 : 0xffdf86, 0.94)
        .drawPolygon([
          0.24 * x,
          0.24 * y,
          0.63 * x - 0.11 * y,
          0.63 * y + 0.11 * x,
          r * x,
          r * y,
          0.63 * x + 0.11 * y,
          0.63 * y - 0.11 * x
        ])
        .endFill();
      g.beginFill(0xffedab)
        .drawCircle(x * r * 1.6, y * r * 1.6, 0.05)
        .endFill();
    }
    g.beginFill(0xfff0be).drawCircle(0, 0, 0.21).endFill();
  }
  root.EchoPortrait = { bind, poses, names, sunflower };
})(globalThis);
