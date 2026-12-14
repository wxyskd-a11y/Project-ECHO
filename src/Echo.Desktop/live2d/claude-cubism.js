// Drive native Cubism parameters between the motion and physics passes.
// Choreographed for zero-seam continuous-arm Claude with Mao-grade fluidity:
// living idle contrapposto weight shift, anticipation dips, vertical shoulder lift,
// under-damped spring follow-through, blush/brow micro-expressions, authentic closed smiling eyes,
// organic double-blinks, multi-vowel anime lip-sync, and layered golden sunflower bloom VFX.
(function (root) {
  // Graceful, zero-seam natural arm poses tuned for unbroken continuous sleeve/forearm meshes:
  // [ShoulderR, ElbowR, WristR, ShoulderL, ElbowL, WristL]
  // (+R swings Right arm outward/upward; -L swings Left arm outward/upward)
  const poses = {
    rest:    [  0,   0,   0,   0,   0,   0],
    bloom:   [ 22,  44,  16,  -8, -20, -10],
    wave:    [ 26,  46,  18,  -6, -12,  -6],
    fold:    [-14, -34,  12,  14,  34, -12],
    think:   [-12, -36,  14,  10,  30, -10],
    heart:   [  6,  10,   6, -14,  34,  14],
    tuck:    [  4,   8,   5, -22, -44, -18],
    stretch: [ 28, -20,  16, -28,  20, -16]
  };
  const handCues = {
    rest: [0, 0], bloom: [1, 1], wave: [1, 0], fold: [0, 0],
    think: [-1, 0], heart: [0, 1], tuck: [0, -1], stretch: [0, 0]
  };
  const restSoft = [1.4, -3.2, 2.5, -1.4, 3.2, -2.5];
  const names = ['ShoulderR','ElbowR','WristR','ShoulderL','ElbowL','WristL'];
  const clamp = (x, lo = -1, hi = 1) => Math.max(lo, Math.min(hi, x));
  const smooth = x => {
    x = clamp(x, 0, 1);
    return x * x * (3 - 2 * x);
  };
  // Anticipation dip -> rise -> hold -> soft exhale envelope
  const env = (age, riseIn, holdEnd, fadeOut) =>
    smooth(age / riseIn) * (1 - smooth((age - holdEnd) / fadeOut));

  // [lookX, lookY, headRoll, smile, cheek, browY, browAngle, bodyX, bodyY, bodyZ, lean, shUpR, shUpL]
  const cues = {
    bloom:   [-0.76,-0.12,  11, 0.90, 0.78,  0.42,  0.22, -3.8,  6.8, -5.8,  0.36,  7.2,  3.5],
    wave:    [-0.42, 0.22,  14, 0.94, 0.62,  0.38,  0.20, -4.6,  5.6,  7.2,  0.34,  7.0, -1.6],
    think:   [-0.32, 0.26,  11, 0.14, 0.14,  0.18, -0.24, -4.4, -1.8,  5.0,  0.14,  4.4,  1.2],
    tuck:    [ 0.40,-0.16, -13, 0.58, 0.80,  0.14,  0.34,  3.6,  1.4, -5.6,  0.20, -1.2,  6.2],
    heart:   [ 0.10,-0.18,  -6, 0.66, 0.38,  0.24,  0.20,  2.2,  2.4, -3.4,  0.42, -0.8,  4.2],
    stretch: [ 0.08, 0.64,   8, 0.86, 0.38,  0.38,  0.14,  0.0,  8.8,  5.6, -0.46,  9.2,  9.2],
    fold:    [ 0.00,-0.18,   2, 0.22, 0.08, -0.04, -0.10,  0.0,  1.0,  0.0,  0.10,  0.5,  0.5],
    rest:    [ 0.00, 0.00,   0, 0.28, 0.14,  0.05,  0.05,  0.0,  0.0,  0.0,  0.00,  0.0,  0.0]
  };

  function bind(model, cfg, getState, clock = () => performance.now()) {
    const rig = model.internalModel, core = rig.coreModel;
    let time = 0, previous = clock(), lastMove = -10, pointerX = 0, pointerY = 0;
    let gazeX = 0, gazeY = 0, yaw = 0, pitch = 0, torsoX = 0, torsoY = 0, torsoZ = 0, lean = 0;
    let tilt = 0, smile = 0.28, cheek = 0.14, browY = 0, browA = 0, squint = 0;
    let opening = 0, vA = 0, vI = 0, vU = 0, vE = 0, vO = 0, mouthX = 0, lid = 1;
    let shUpR = 0, shUpL = 0, handR = 0, handL = 0;
    let current = 'rest', since = 0, gesture = '', started = 0, lastIdle = 0;
    let idleChoice = 0;
    // Organic irregular blinking + occasional cute double-blink
    let blinkCycle = 0, nextBlink = 2.2, blinkPhase = -1, doublePending = false;

    const joints = [...poses.rest], from = [...poses.rest], velocity = [0,0,0,0,0,0];
    const gain = key => Number.isFinite(cfg[key]) ? Math.max(0, Math.min(1.5, cfg[key])) : 1;
    const turn = gain('turn'), sway = gain('sway'), speed = Math.max(0.5, gain('follow'));
    const set = (id, v) => { if (Number.isFinite(v)) core.setParameterValueById('Param' + id, v); };

    function play(name) {
      const state = getState();
      if (!Object.hasOwn(poses, name) || state.reducedMotion || state.thinking ||
          state.speaking || state.mood === 'focus') return;
      gesture = name; since = started = lastIdle = time;
    }

    function setPointer(x, y) {
      pointerX = clamp(x); pointerY = clamp(-y);
      lastMove = lastIdle = time;
    }

    // This model owns its blink and breathing. Keep the native hair/cloth/headwear physics solver.
    rig.eyeBlink = null;
    rig.breath = null;

    rig.on('afterMotionUpdate', () => {
      const now = clock();
      const dt = Math.min(0.05, Math.max(0, (now - previous) / 1000));
      time += dt;
      previous = now;

      const s = getState() || {};
      const focus = s.mood === 'focus', happy = s.mood === 'happy';
      const quiet = s.mode === 'silent', active = s.mode === 'active';
      const freeze = !!s.reducedMotion;

      const gestureDur = gesture === 'stretch' || gesture === 'bloom' ? 3.6 : 3.3;
      if (time - started > gestureDur || s.thinking || s.speaking || focus || freeze) gesture = '';

      // Spontaneous idle life so she feels warmly alive during companion sessions
      const idleInterval = active ? 14 : 22;
      if (time - lastIdle > idleInterval && !quiet && !focus && !s.thinking && !s.speaking && !freeze) {
        const picks = active ? ['tuck', 'stretch', 'wave', 'bloom'] : ['tuck', 'stretch', 'heart'];
        play(picks[idleChoice++ % picks.length]);
      }

      const name = freeze ? 'rest' : focus ? 'fold' : s.thinking ? 'think' : gesture || (s.speaking ? 'heart' : 'rest');
      if (current !== name) {
        current = name;
        since = time;
        from.splice(0, 6, ...joints);
      }

      const age = time - since;
      const [lookX, lookY, roll, baseSmile, baseCheek, baseBrowY, baseBrowA,
             cueBodyX, cueBodyY, cueBodyZ, cueLean, cueShR, cueShL] = cues[name];

      const isRest = name === 'rest';
      const wave = name === 'wave', bloom = name === 'bloom', think = name === 'think';
      const tuck = name === 'tuck', heart = name === 'heart', stretch = name === 'stretch';

      // Multi-beat animation curves (anticipation dip -> elastic peak -> living hold -> exhale settle)
      const holdLen = (bloom || stretch) ? 2.15 : (wave ? 2.0 : 1.85);
      const accent = isRest ? 0 : (think || heart || name === 'fold') ? smooth(age / 0.45) : env(age, 0.36, holdLen, 0.92);
      const antic = isRest || focus || freeze ? 0 : Math.sin(clamp(age / 0.28, 0, 1) * Math.PI);
      const exhale = (isRest || think || heart || name === 'fold' || freeze) ? 0
        : Math.sin(clamp((age - holdLen) / 0.92, 0, 1) * Math.PI);
      const rise = smooth((age - 0.62) / 0.80);
      const glance = bloom ? 1 - smooth((age - 2.15) / 0.65) : isRest ? 0 : 1 - smooth((age - 0.55) / 0.85);

      // Rhythmic multi-beat gesture accents
      const waveBeat = wave ? Math.sin((age - 0.46) * 8.4) * smooth((age - 0.44) / 0.26) * accent : 0;
      const tuckBeat = tuck ? Math.sin((age - 0.52) * 4.8) * smooth((age - 0.48) / 0.28) * accent : 0;
      const stretchSway = stretch ? Math.sin((age - 0.52) * 2.8) * smooth((age - 0.46) / 0.34) * accent : 0;
      const thinkPulse = think ? Math.sin(age * 3.1) * smooth(age / 0.6) : 0;
      const talkNod = (s.speaking && !freeze) ? Math.sin(time * 4.3) * 0.58 + Math.sin(time * 2.15 + 0.7) * 0.42 : 0;

      // Mode energy multiplier (Mao-grade lively baseline!)
      const modeGain = quiet ? 0.36 : focus ? 0.30 : active ? 1.30 : 1.02;
      const energy = freeze ? 0 : modeGain * sway;
      const follow = (v, target, rate) => freeze ? 0 : v + (target - v) * (1 - Math.exp(-dt * rate * speed));

      // Natural organic breathing
      const breathFreq = quiet ? 1.18 : focus ? 1.26 : active ? 1.72 : 1.50;
      const bWave = 0.5 - 0.5 * Math.cos(time * breathFreq);
      const breath = freeze ? 0 : bWave + 0.09 * Math.sin(time * breathFreq * 2 - 0.5);

      // Continuous Mao-style contrapposto standing weight shift (incommensurate harmonics -> organic life)
      const idleW = isRest ? 1 : (focus ? 0.36 : 0.44);
      const wp1 = time * (active ? 0.68 : 0.51);
      const wp2 = time * (active ? 1.07 : 0.83) + 0.75;
      const idleBodyX = energy * idleW * (5.0 * Math.sin(wp1) + 1.8 * Math.sin(wp2));
      const idleBodyZ = energy * idleW * (3.8 * Math.sin(wp1 - 0.58) + 1.2 * Math.cos(time * 0.91));
      const idleBodyY = energy * idleW * (-2.3 * Math.sin(time * breathFreq - 0.35) + 0.9 * Math.cos(wp1 * 2));
      const idleLean  = energy * idleW * (0.24 * Math.sin(time * 0.71 - 0.3) + (active ? 0.14 : 0.04));
      const idleHeadX = energy * idleW * (5.2 * Math.sin(time * 0.61 + 0.4) + 2.2 * Math.sin(time * 1.29));
      const idleHeadY = energy * idleW * (3.8 * Math.sin(time * 0.94 - 0.5) - 0.6);
      const idleHeadZ = energy * idleW * (5.8 * Math.sin(wp1 + 0.32) + 2.0 * Math.cos(time * 1.17));

      // Organic micro-saccade glances when pointer rests
      const pointerFresh = Math.max(0, Math.min(1, (4.4 - (time - lastMove)) / 1.4)) * (focus || quiet ? 0.32 : 1);
      const wanderActive = (1 - pointerFresh) * (isRest && !quiet && !focus && !freeze ? 1 : 0);
      const glanceStep = Math.floor(time / 3.4);
      const wanderX = wanderActive * (Math.sin(glanceStep * 2.39996) * 0.46);
      const wanderY = wanderActive * (Math.cos(glanceStep * 1.61803) * 0.26 + 0.05);

      const thinkLookX = think ? Math.sin(age * 1.15) * 0.36 : 0;
      const thinkLookY = think ? 0.24 + Math.cos(age * 0.85) * 0.13 : 0;

      // Eye leads head -> head leads torso
      const targetGazeX = (lookX + thinkLookX) * glance + pointerX * pointerFresh * (1 - glance * 0.85) + wanderX;
      const targetGazeY = (lookY + thinkLookY + (bloom ? rise * 0.52 : 0)) * glance + pointerY * pointerFresh * (1 - glance * 0.85) + wanderY;
      gazeX = follow(gazeX, clamp(targetGazeX), 21);
      gazeY = follow(gazeY, clamp(targetGazeY), 21);
      yaw   = follow(yaw, gazeX, 7.4);
      pitch = follow(pitch, gazeY, 6.4);

      // Torso X / Y / Z / Lean with anticipation dip, gesture bounce, and exhale settle
      const targetBodyX = yaw * 8.6 * turn + idleBodyX + cueBodyX * accent + waveBeat * 2.6 + stretchSway * 4.0;
      const targetBodyY = idleBodyY + cueBodyY * accent - antic * 4.6 - exhale * 3.2 + Math.abs(waveBeat) * 1.6 + talkNod * 1.4;
      const targetBodyZ = idleBodyZ + cueBodyZ * accent + waveBeat * 4.0 + stretchSway * 5.2 - yaw * 2.3;
      const targetLean  = idleLean + cueLean * accent + (s.speaking ? 0.24 : 0) - antic * 0.20;

      torsoX = follow(torsoX, targetBodyX, 4.6);
      torsoY = follow(torsoY, targetBodyY, 5.4);
      torsoZ = follow(torsoZ, targetBodyZ, 4.8);
      lean   = follow(lean, clamp(targetLean, -0.8, 0.8), 4.6);

      const targetTilt = roll * (think ? 0.92 : accent) + waveBeat * 5.6 + stretchSway * 8.2 + tuckBeat * -3.8;
      tilt = follow(tilt, targetTilt, 6.4);

      const headPitchExtra = (stretch ? 15 * accent : 0) + (bloom ? (rise * 12 - 4) * accent : 0)
        - antic * 6.5 - exhale * 3.5 + talkNod * 4.8 + (quiet ? -3.5 : 0);
      set('AngleX', clamp(yaw * 27 * turn + idleHeadX + waveBeat * 4.4, -30, 30));
      set('AngleY', clamp(pitch * 21 * turn + idleHeadY + headPitchExtra, -30, 30));
      set('AngleZ', clamp(tilt - yaw * 3.8 + idleHeadZ, -26, 26));
      set('BodyAngleX', clamp(torsoX, -10, 10));
      set('BodyAngleY', clamp(torsoY, -10, 10));
      set('BodyAngleZ', clamp(torsoZ, -10, 10));
      set('BodyLean', lean);
      set('EyeBallX', clamp(gazeX * 0.80));
      set('EyeBallY', clamp(gazeY * 0.70));
      set('Breath', freeze ? 0 : clamp(breath * (stretch ? 0.96 : 0.78), 0, 1));

      // Vertical shoulder lift/drop (Mao LeftShoulderUp / RightShoulderUp)
      const breathSh = energy * (2.0 * breath);
      const idleShSw = energy * idleW * 1.9 * Math.sin(wp1);
      const talkSh = (s.speaking && !freeze) ? 1.5 * Math.max(0, talkNod) : 0;
      const wantShR = freeze ? 0 : (cueShR * accent + breathSh - idleShSw + talkSh - antic * 2.8 - exhale * 3.2 + waveBeat * 1.8);
      const wantShL = freeze ? 0 : (cueShL * accent + breathSh + idleShSw + talkSh * 0.7 - antic * 2.8 - exhale * 3.2 - waveBeat * 0.8);
      shUpR = follow(shUpR, clamp(wantShR, -10, 10), 8.8);
      shUpL = follow(shUpL, clamp(wantShL, -10, 10), 8.8);
      set('EchoShoulderUpR', shUpR);
      set('EchoShoulderUpL', shUpL);

      // Organic blinking + double-blink + authentic ^ ^ happy closed smiling eyes
      let blinkVal = 1;
      if (!freeze) {
        if (blinkPhase >= 0) {
          blinkPhase += dt;
          const bDur = 0.165;
          if (blinkPhase >= bDur) {
            blinkPhase = -1;
            if (doublePending) {
              doublePending = false;
              nextBlink = time + 0.14;
            } else {
              blinkCycle++;
              const jitter = 2.4 + ((blinkCycle * 1.61803) % 1) * 2.5;
              nextBlink = time + (quiet ? jitter * 1.3 : jitter);
              if (blinkCycle % 4 === 0 && !quiet && !focus) doublePending = true;
            }
          } else {
            const p = blinkPhase / bDur;
            blinkVal = p < 0.42 ? 1 - smooth(p / 0.42) : smooth((p - 0.42) / 0.58);
          }
        } else if (time >= nextBlink) {
          blinkPhase = 0;
        }
      }

      const happyEyes = !freeze && (
        (bloom && age > 1.70 && age < 2.65) ||
        (wave && age > 0.60 && age < 1.55) ||
        (stretch && age > 0.70 && age < 2.05) ||
        (heart && age > 0.55 && age < 1.05 && !s.speaking)
      );
      const baseLid = freeze ? 1 : (quiet ? 0.78 : active ? 1.06 : 1.0);
      lid = freeze ? 1 : follow(lid, happyEyes ? 0 : baseLid, 22);
      const eyesOpen = freeze ? 1 : Math.min(lid, blinkVal * baseLid);
      const eyeSmile = freeze ? 0 : (happyEyes ? clamp(1 - lid, 0, 1) : (happy ? 0.46 : active ? 0.24 : 0));
      const wantSquint = freeze ? 0 : (quiet ? 0.20 : tuck ? 0.28 * accent : active ? 0.10 : 0);
      squint = follow(squint, wantSquint, 8);

      set('EyeLOpen', eyesOpen);
      set('EyeROpen', eyesOpen);
      set('EyeLSmile', eyeSmile);
      set('EyeRSmile', eyeSmile);
      set('EyeLSquint', squint);
      set('EyeRSquint', squint);
      set('EyeLForm', active ? 0.20 : quiet ? -0.14 : 0);
      set('EyeRForm', active ? 0.20 : quiet ? -0.14 : 0);

      // Rich facial expressions: smile, warm cheek blush, and expressive brows
      const modeSmile = happy ? 0.88 : active ? 0.58 : quiet ? 0.18 : 0.28;
      const modeCheek = happy ? 0.66 : active ? 0.36 : quiet ? 0.08 : 0.16;
      const modeBrowY = active ? 0.22 : quiet ? -0.14 : 0.05;
      const modeBrowA = quiet ? 0.18 : focus ? -0.14 : active ? 0.12 : 0.04;

      const wantSmile = isRest ? modeSmile : (baseSmile * accent + modeSmile * (1 - accent));
      const wantCheek = isRest ? modeCheek : Math.max(modeCheek, baseCheek * accent);
      const wantBrowY = (isRest ? modeBrowY : baseBrowY * accent + modeBrowY * (1 - accent)) + talkNod * 0.16;
      const wantBrowA = isRest ? modeBrowA : (baseBrowA * accent + modeBrowA * (1 - accent));

      smile = follow(smile, clamp(wantSmile, -1, 1), 7.8);
      cheek = follow(cheek, clamp(wantCheek, 0, 1), 5.6);
      browY = follow(browY, clamp(wantBrowY, -1, 1), 8.6);
      browA = follow(browA, clamp(wantBrowA, -1, 1), 8.6);

      set('MouthForm', smile);
      set('Cheek', freeze ? 0 : cheek);
      set('BrowLY', browY + (think ? 0.20 * accent : 0));
      set('BrowRY', browY - (think ? 0.08 * accent : 0));
      set('BrowLAngle', browA);
      set('BrowRAngle', browA + (think ? 0.28 * accent : 0));
      set('BrowLForm', smile * 0.32);
      set('BrowRForm', smile * 0.32);

      // Multi-vowel anime lip-sync (A / I / U / E / O + jaw resonance)
      let tOpen = 0, tA = 0, tI = 0, tU = 0, tE = 0, tO = 0, tMX = 0;
      if (s.speaking && !freeze) {
        const pauseGate = smooth((Math.sin(time * 1.65) + 0.82) / 0.28);
        const syl = Math.abs(Math.sin(time * 9.8)) * (0.64 + 0.36 * Math.sin(time * 3.9 + 0.6));
        tOpen = (0.14 + syl * 0.78) * pauseGate;
        const ph = (time * 4.6) % 5;
        tA = Math.max(0, 1 - Math.abs(ph - 0.5)) * tOpen;
        tE = Math.max(0, 1 - Math.abs(ph - 1.5)) * tOpen * 0.88;
        tI = Math.max(0, 1 - Math.abs(ph - 2.5)) * tOpen * 0.78;
        tO = Math.max(0, 1 - Math.abs(ph - 3.5)) * tOpen * 0.92;
        tU = Math.max(0, 1 - Math.abs(ph - 4.5)) * tOpen * 0.72;
        tMX = Math.sin(time * 3.1) * 0.16 * tOpen;
      } else if (wave && !freeze) {
        const hi = 0.56 * smooth((age - 0.52) / 0.24) * (1 - smooth((age - 1.52) / 0.36));
        tOpen = hi; tA = hi * 0.78; tE = hi * 0.38;
      } else if (bloom && !freeze) {
        const ah = 0.42 * smooth((age - 1.50) / 0.28) * (1 - smooth((age - 2.50) / 0.40));
        tOpen = ah; tO = ah * 0.65; tA = ah * 0.38;
      } else if (stretch && !freeze) {
        const sigh = 0.38 * smooth((age - 0.76) / 0.32) * (1 - smooth((age - 2.00) / 0.44));
        tOpen = sigh; tO = sigh * 0.75; tA = sigh * 0.30;
      }
      opening = follow(opening, tOpen, 24);
      vA = follow(vA, tA, 22); vI = follow(vI, tI, 22); vU = follow(vU, tU, 22);
      vE = follow(vE, tE, 22); vO = follow(vO, tO, 22);
      mouthX = follow(mouthX, tMX, 16);
      set('MouthOpenY', opening);
      set('JawOpen', opening * 0.75);
      set('MouthX', mouthX);
      set('A', vA); set('I', vI); set('U', vU); set('E', vE); set('O', vO);

      // Smooth continuous under-damped spring arm kinematics (ZERO joint tearing!)
      const limits = [[-28, 36], [-50, 72], [-28, 28], [-28, 36], [-50, 72], [-28, 28]];
      for (let i = 0; i < 6; i++) {
        const joint = i % 3;
        const isLeft = i >= 3;
        const sideSign = isLeft ? -1 : 1;
        const lift = smooth((age - 0.03 - joint * 0.055) / 0.50);
        let target = poses[name][i];

        if (antic > 0.01 && (wave || bloom || tuck || stretch)) {
          if (joint === 0) target -= sideSign * 3.2 * antic;
          if (joint === 1) target -= sideSign * 4.5 * antic;
        }
        if (bloom && i < 3) target += [4, 10, 6][i] * rise;
        if (bloom && i >= 3) target += [-1.5, 4, 3][joint] * Math.sin(age * 2.5) * accent;
        if (wave && i < 3) target += [2.8, 8.5, 14][i] * waveBeat;
        if (wave && i >= 3) target += [1.6, 3.8, 5.0][joint] * (-waveBeat * 0.48);
        if (tuck && i >= 3) target += [1.4, 4.2, 8.5][joint] * tuckBeat;
        if (think && i < 3) target += [0.8, 2.0, 3.8][joint] * thinkPulse;
        if (heart && i < 3) {
          const speakGain = s.speaking ? 1.65 : 0.9;
          target += [3.2, 7.5, 8.5][joint] * Math.sin(time * 2.3 + joint * 0.9) * energy * speakGain;
        }
        if (stretch) target += [sideSign * 4.5, sideSign * -5.2, sideSign * 7.2][joint] * stretchSway;

        if (isRest && !freeze) {
          const pLag = wp1 - joint * 0.44;
          const amp = [3.0, 5.2, 6.4][joint];
          target += restSoft[i] * Math.min(1, energy + 0.35);
          target += energy * (amp * Math.sin(pLag + (isLeft ? 0.5 : 0)) + sideSign * torsoX * [0.34, 0.42, 0.30][joint]);
        }

        target = target * lift + from[i] * (1 - lift);
        const [lo, hi] = limits[i];
        target = clamp(target, lo, hi);

        const omega = [13.2, 13.8, 16.0][joint];
        const zeta = isRest ? 0.88 : 0.74;
        const acc = omega * omega * (target - joints[i]) - 2 * zeta * omega * velocity[i];
        velocity[i] = freeze ? 0 : velocity[i] + acc * dt;
        joints[i] = freeze ? 0 : clamp(joints[i] + velocity[i] * dt, lo, hi);
        set('Echo' + names[i], joints[i]);
      }

      const [wantHandR, wantHandL] = freeze ? [0, 0] : handCues[name];
      handR = follow(handR, wantHandR, 12);
      handL = follow(handL, wantHandL, 12);
      set('EchoHandR', handR);
      set('EchoHandL', handL);
    });

    return {
      play,
      setPointer,
      get action() { return current; },
      get bloomTime() { return current === 'bloom' ? time - since : 0; }
    };
  }

  // Project the actual right hand fingertips into stage coordinates and bloom a crisp layered golden sunflower + starlight sparks.
  function sunflower(g, model, age, palm, screen, palmTip = -1) {
    if (g.visible) { g.clear(); g.visible = false; }
    if (!model || age <= 0.76 || age >= 3.35 || !palm) return;
    const rig = model.internalModel, id = rig.getDrawableIndex(palm);
    if (id < 0) return;
    const xy = rig.getDrawableVertices(id);
    let px = 0, py = 0;
    if (Number.isInteger(palmTip) && palmTip >= 0 && palmTip * 2 + 1 < xy.length) {
      px = xy[palmTip * 2];
      py = xy[palmTip * 2 + 1];
    } else {
      let left = Infinity, right = -Infinity, top = Infinity;
      for (let i = 0; i < xy.length; i += 2) {
        left = Math.min(left, xy[i]); right = Math.max(right, xy[i]); top = Math.min(top, xy[i + 1]);
      }
      px = (left + right) / 2;
      py = top;
    }
    const origin = rig.localTransform.apply({ x: px, y: py });
    const tip = model.toGlobal(origin);
    const lift = smooth((age - 0.76) / 0.96), fade = smooth((age - 2.35) / 1.0);
    const size = Math.min(16.5, screen.width * 0.052);
    const radius = screen.width / 2;
    const padX = size * 2.5;
    const x = clamp(tip.x + size * 0.35, padX, screen.width - padX);
    const y = clamp(tip.y - size * (1.2 + 2.1 * lift + 0.9 * fade), size * 2.4, screen.height * 0.62);
    const inner = Math.max(0, radius - size * 1.6);
    const ceiling = radius - Math.sqrt(Math.max(0, inner * inner - (x - radius) ** 2));

    g.visible = true;
    g.position.set(x, Math.max(y, ceiling));
    g.rotation = age * 0.42;
    g.scale.set(size * (0.08 + lift * 1.06));
    g.alpha = (1 - fade) * smooth((age - 0.76) / 0.28);

    for (let i = 4; i > 0; i--) {
      g.beginFill(i > 2 ? 0xffa63d : 0xffe4a0, 0.022).drawCircle(0, 0, i * 0.46).endFill();
    }
    const ringR = 0.85 + lift * 0.65 + fade * 0.55;
    g.lineStyle(0.045, 0xffe9a6, (1 - fade) * 0.55);
    g.drawCircle(0, 0, ringR);
    g.lineStyle(0);

    for (let i = 0; i < 12; i++) {
      const a = i * Math.PI / 6, cx = Math.cos(a), cy = Math.sin(a);
      const r = 1.06 + 0.16 * Math.sin(i * 1.3 + age * 5.2) + fade * 0.55;
      g.beginFill(i % 2 ? 0xffbe55 : 0xffeaa2, 0.96)
        .drawPolygon([
          0.26 * cx, 0.26 * cy,
          0.66 * cx - 0.13 * cy, 0.66 * cy + 0.13 * cx,
          r * cx, r * cy,
          0.66 * cx + 0.13 * cy, 0.66 * cy - 0.13 * cx
        ]).endFill();
    }
    for (let i = 0; i < 12; i++) {
      const a = (i + 0.5) * Math.PI / 6, cx = Math.cos(a), cy = Math.sin(a);
      const r = 0.72 + 0.10 * Math.cos(i + age * 4.4) + fade * 0.35;
      g.beginFill(0xf08a34, 0.90)
        .drawPolygon([
          0.20 * cx, 0.20 * cy,
          0.46 * cx - 0.10 * cy, 0.46 * cy + 0.10 * cx,
          r * cx, r * cy,
          0.46 * cx + 0.10 * cy, 0.46 * cy - 0.10 * cx
        ]).endFill();
    }
    g.beginFill(0x7c3e1b, 0.94).drawCircle(0, 0, 0.28).endFill();
    g.beginFill(0xffd073, 0.95).drawCircle(0, 0, 0.18).endFill();
    g.beginFill(0xfff9de, 0.98).drawCircle(0, 0, 0.09).endFill();

    for (let i = 0; i < 8; i++) {
      const a = i * Math.PI / 4 - age * 0.7;
      const pulse = (age * 0.65 + i * 0.23) % 1;
      const dist = 1.25 + pulse * 0.75;
      const sx = Math.cos(a) * dist, sy = Math.sin(a) * dist;
      const star = (0.14 - pulse * 0.08) * (1 - fade * 0.4);
      const alpha = Math.sin(pulse * Math.PI) * 0.92;
      if (i % 2 === 0) {
        g.beginFill(0xfff5cb, alpha).drawPolygon([
          sx, sy - star * 1.4,
          sx + star * 0.38, sy - star * 0.38,
          sx + star * 1.4, sy,
          sx + star * 0.38, sy + star * 0.38,
          sx, sy + star * 1.4,
          sx - star * 0.38, sy + star * 0.38,
          sx - star * 1.4, sy,
          sx - star * 0.38, sy - star * 0.38
        ]).endFill();
      } else {
        g.beginFill(0xffdc88, alpha).drawCircle(sx, sy, star * 0.55).endFill();
      }
    }
  }

  root.EchoCubism = { bind, poses, names, sunflower };
})(globalThis);
