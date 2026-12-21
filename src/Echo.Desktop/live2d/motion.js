// Echo Motion. Coordinates refer to the 887 x 1774 body and 1774 x 887 arm atlas.
// The same two-link chain drives both arms. Local +x is toward the sternum.
(function (root) {
  'use strict';
  const clamp = (x, lo, hi) => Math.max(lo, Math.min(hi, x));
  const mix = (x, y, a) => x + (y - x) * a;
  function ease(x) {
    x = clamp(x, 0, 1);
    return x * x * (3 - 2 * x);
  }

  // Default lengths and contact point for the supplied arm atlas (body units).
  const atlasArm = { upper: 251, lower: 211, x: 84, y: 156, minAngle: 56, palmAngle: 2.65 };

  // Angles measured from the downward vertical. Clamp unreachable targets before acos.
  function solve(x, y, bend, upper = atlasArm.upper, lower = atlasArm.lower) {
    const radius = clamp(Math.hypot(x, y), Math.abs(upper - lower) + 1, upper + lower - 0.5);
    const alpha = Math.atan2(x, y);
    const offset = (len, other) => Math.acos(clamp(
      (radius*radius + len*len - other*other) / (2 * radius * len), -1, 1));
    return { a: alpha - bend * offset(upper, lower), b: alpha + bend * offset(lower, upper), upper, lower };
  }

  const durations = { wave: 2.7, tuck: 2.5, heart: 2.3, stretch: 3.6, fold: 3, think: 3 };
  function pose(name, side, t, heart = atlasArm) {
    // Viewer left is the greeting arm. Mirror the other arm about the body axis.
    // Stagger the wrists below the belt so the near hand rests on the other.
    const left = side === 1;
    const rest = solve(left ? 71 : 66, left ? 392 : 366, 1);
    rest.wrist = (left ? 1.22 : 1.015) - rest.b;
    rest.open = 0;
    rest.resting = true;
    let p;
    if (name === 'wave' && side === 1) {
      p = solve(-224 + Math.sin(t * 7) * 18, -15 + 6 * Math.cos(t * 7), -1);
      p.wrist = -Math.PI - p.b + 0.28 * Math.sin(t * 7 - 0.5);
      p.open = 1;
    } else if (name === 'tuck' && side === -1) {
      p = solve(-108, -8 + 25 * Math.cos(t * 3), -1, 222, 237);
      p.wrist = -Math.PI - 0.82 - p.b;
    } else if (name === 'fold') {
      p = solve(92, side === 1 ? 301 : 332, 1);
      p.wrist = 1.42 - p.b;
    } else if (name === 'think' && side === 1) {
      p = solve(83, 28, 1, 223, 230);
      p.wrist = 2.94 - p.b;
    } else if (name === 'heart' && side === -1) {
      // Positive bend keeps the elbow outside the wrist on the downward
      // branch. Push close targets along the same ray to open the inner angle.
      const { upper, lower, x, y, minAngle, palmAngle } = heart;
      const radius = Math.hypot(x, y);
      const minRadius = Math.hypot(upper - lower,
        2 * Math.sqrt(upper * lower) * Math.sin(minAngle * Math.PI / 360));
      const scale = radius ? Math.max(1, minRadius / radius) : 1;
      p = solve(x * scale, radius ? y * scale : minRadius, 1, upper, lower);
      p.wrist = palmAngle - p.b;
    } else if (name === 'stretch') {
      // Open the chest and extend the arms within the portrait viewport.
      p = solve(-232, 346, -1);
      p.wrist = 0.15;
    } else return rest;
    p.open = p.open || 0;
    return p;
  }

  class Motion {
    constructor(config = {}) {
      const gain = k => Number.isFinite(config[k]) ? clamp(config[k], 0, 1.5) : 1;
      this.heart = { ...atlasArm };
      for (const k of Object.keys(atlasArm)) {
        const v = config.heart?.[k];
        if (Number.isFinite(v) && (k === 'upper' || k === 'lower' ? v > 1 :
          k === 'minAngle' ? v > 0 && v < 180 : true)) this.heart[k] = v;
      }
      this.turn = gain('turn');
      this.sway = gain('sway');
      this.follow = clamp(gain('follow'), 0.5, 1.5);
      this.time = this.idle = this.body = this.tilt = this.shift = 0;
      this.arms = [1,-1].map(side => ({ side, ...pose('rest', side, 0) }));
      this.play('wave');
      this.greeting = true;
    }
    play(name) {
      if (!Object.hasOwn(durations, name)) return;
      this.greeting = false;
      this.action = name;
      this.age = 0;
      this.idle = 0;
    }
    update(dt, state, yaw) {
      const reduced = state.reducedMotion;
      const quiet = state.mode === 'silent';
      const focus = state.mood === 'focus';
      this.time += dt;
      this.age += dt;
      this.idle += dt;
      if (this.age >= durations[this.action] || reduced || focus || state.thinking || (quiet && this.greeting)) this.action = '';
      if (!quiet && !focus && !reduced && !state.thinking && !state.speaking && this.idle > 55) this.play('stretch');
      const name = reduced ? 'rest' : focus ? 'fold' : state.thinking ? 'think' :
        this.action || (state.speaking ? 'heart' : 'rest');
      this.current = name;
      const t = this.time;
      const energy = reduced ? 0 : (quiet || focus ? 0.22 : state.mode === 'active' ? 1.2 : 0.8) * this.sway;
      this.body = reduced ? 0 : mix(this.body, yaw, 1 - Math.exp(-dt * 4 * this.follow));
      this.shift = reduced ? 0 : energy * (9 * Math.sin(0.64*t) + 4 * Math.sin(0.31*t));
      const tilt = name === 'tuck' ? 0.14 : name === 'think' ? -0.095 : name === 'wave' ? -0.055 :
        name === 'rest' ? (-0.046 + 0.023 * Math.sin(t * 0.73)) * energy : 0;
      this.tilt = reduced ? 0 : mix(this.tilt, tilt, 1 - Math.exp(-dt * 5));
      for (const arm of this.arms) {
        const target = pose(name, arm.side, this.age, this.heart);
        if (target.resting) {
          // Counter-rotate both elbows with one breathing cycle to keep hands in contact.
          const breath = energy * 0.013 * Math.sin(t * 1.32);
          target.a += breath;
          target.b -= breath * 1.55;
          target.wrist += breath;
        }
        // Damped joints with a small delay down the chain. No accumulated angle drift.
        for (const k of ['a','b','wrist','upper','lower','open']) {
          const rate = k === 'a' ? 10 : k === 'b' ? 8.5 : k === 'wrist' ? 12 : 11;
          const v = k + 'Velocity';
          const delta = arm[k] - target[k];
          const c = ((arm[v] || 0) + rate * delta) * dt;
          const decay = Math.exp(-rate * dt);
          arm[k] = reduced ? target[k] : target[k] + (delta + c) * decay;
          arm[v] = reduced ? 0 : ((arm[v] || 0) - rate * c) * decay;
        }
      }
    }
  }

  function attach(parent, atlas, motion, frontHair) {
    const P = root.PIXI;
    // Use the same minification filter as the body for embroidery and fingertips.
    const canvas = document.createElement('canvas');
    canvas.width = 1024;
    canvas.height = 512;
    const ctx = canvas.getContext('2d');
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(atlas.baseTexture.resource.source, 0, 0, canvas.width, canvas.height);
    const sheet = P.BaseTexture.from(canvas, {
      resolution: canvas.width / atlas.width, mipmap: P.MIPMAP_MODES.POW2
    });
    function sprite(group, x, y, w, h, px, py) {
      const piece = new P.Sprite(new P.Texture(sheet, new P.Rectangle(x,y,w,h)));
      piece.pivot.set(px-x, py-y);
      group.addChild(piece);
      return piece;
    }
    const upperLayer = new P.Container();
    parent.addChild(upperLayer, frontHair);
    const renderers = motion.arms.map(arm => {
      const group = new P.Container();
      group.scale.x = arm.side;
      parent.addChild(group);
      const shoulder = new P.Container();
      shoulder.scale.x = arm.side;
      upperLayer.addChild(shoulder);
      const upper = sprite(shoulder, 24, 45, 418, 772, 247, 165);
      const relaxed = sprite(group, 939, 190, 283, 555, 1090, 231);
      const palm = sprite(group, 1340, 130, 404, 585, 1510, 642);
      const sleeve = sprite(group, 480, 92, 385, 720, 669, 167);
      relaxed.scale.set(0.295, 0.263);
      palm.scale.set(0.29, 0.29);
      return (x, y) => {
        group.position.set(x + arm.side * 16, y - 5 + arm.side * 4);
        shoulder.position.copyFrom(group.position);
        upper.scale.set(0.47, arm.upper / 592);
        upper.rotation = -arm.a;
        const ex = arm.upper * Math.sin(arm.a), ey = arm.upper * Math.cos(arm.a);
        sleeve.position.set(ex, ey);
        sleeve.rotation = -arm.b;
        sleeve.scale.set(0.464, arm.lower / 571);
        const wx = ex + arm.lower * Math.sin(arm.b), wy = ey + arm.lower * Math.cos(arm.b);
        relaxed.position.set(wx, wy);
        palm.position.set(wx, wy);
        relaxed.rotation = -arm.b - arm.wrist;
        palm.rotation = relaxed.rotation - Math.PI;
        palm.alpha = ease((arm.open - 0.55) / 0.35);
        relaxed.alpha = 1 - palm.alpha;
      };
    });
    return (left, right) => { renderers[0](left.x,left.y); renderers[1](right.x,right.y); };
  }
  root.EchoMotion = { Motion, attach, solve, pose };
})(globalThis);
