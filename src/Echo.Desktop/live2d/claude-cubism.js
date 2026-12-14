// Drive native Cubism parameters between the motion and physics passes.
// Joint angles are relative to the neutral pose, in degrees.
(function (root) {
  const poses = {
    rest: [0,0,0, 0,0,0],
    bloom: [11,102,43, -7,143,31],
    wave: [12,125,42, 0,0,0],
    fold: [-2,-77,11, 2,62,-6],
    think: [-24,-162,5, -5,90,10],
    heart: [0,0,0, -9,145,32],
    tuck: [0,0,0, 5,-174,-45],
    stretch: [13,-6,4, -14,6,-3]
  };
  const names = ['ShoulderR','ElbowR','WristR','ShoulderL','ElbowL','WristL'];
  const clamp = x => Math.max(-1, Math.min(1, x));
  const smooth = x => {
    x = Math.max(0, clamp(x));
    return x*x*(3-2*x);
  };
  // Gaze anticipates the hand. The head follows, then the shoulders settle.
  const cues = {
    bloom:   [-0.91,-0.19,  4, 0.66],
    wave:    [-0.54, 0.18,  6, 0.86],
    think:   [-0.20, 0.16,  4, 0.03],
    tuck:    [ 0.38,-0.14, -5, 0.36],
    heart:   [ 0.08,-0.41, -3, 0.52],
    stretch: [ 0.12, 0.54,  2, 0.58],
    fold:    [ 0.00,-0.31,  1, 0.18],
    rest:    [ 0.00, 0.00,  0, 0.12]
  };
  function bind(model, cfg, getState, clock = () => performance.now()) {
    const rig = model.internalModel, core = rig.coreModel;
    let time = 0, previous = clock(), lastMove = -10, pointerX = 0, pointerY = 0;
    let gazeX = 0, gazeY = 0, yaw = 0, pitch = 0, torso = 0;
    let tilt = 0, smile = 0.12, opening = 0, lid = 1, current = 'rest', since = 0;
    let gesture = '', started = 0, lastIdle = 0;
    const joints = [...poses.rest], from = [...poses.rest], velocity = [0,0,0,0,0,0];
    const gain = key => Number.isFinite(cfg[key]) ? Math.max(0,Math.min(1.5,cfg[key])) : 1;
    const turn = gain('turn'), sway = gain('sway'), speed = Math.max(0.5,gain('follow'));
    const set = (id,v) => core.setParameterValueById('Param'+id,v);
    function play(name) {
      const state = getState();
      if (!Object.hasOwn(poses,name) || state.reducedMotion || state.thinking ||
          state.speaking || state.mood === 'focus') return;
      gesture = name; since = started = lastIdle = time;
    }
    function setPointer(x,y) {
      pointerX = clamp(x); pointerY = clamp(-y);
      lastMove = lastIdle = time;
    }
    // This model owns its blink and breathing. Keep the native hair/cloth solver.
    rig.eyeBlink = null;
    rig.breath = null;
    rig.on('afterMotionUpdate', () => {
      const now = clock();
      const dt = Math.min(0.05,(now-previous)/1000);
      time += dt;
      previous = now;
      const s = getState(), focus = s.mood === 'focus', quiet = s.mode === 'silent';
      const freeze = s.reducedMotion;
      if (time-started > 3.1 || s.thinking || s.speaking || focus || freeze) gesture = '';
      if (time-lastIdle > 65 && !quiet && !focus && !s.thinking && !s.speaking) play('stretch');
      const name = freeze ? 'rest' : focus ? 'fold' : s.thinking ? 'think' : gesture || (s.speaking ? 'heart' : 'rest');
      if (current !== name) {
        current = name;
        since = time;
        from.splice(0,6,...joints);
      }
      const age = time-since;
      const [lookX,lookY,roll,expression] = cues[name];
      const wave = name === 'wave', nod = name === 'heart';
      const accent = smooth(age/0.42)*(1-smooth((age-1.72)/0.95));
      const bloom = name === 'bloom';
      const rise = smooth((age-0.71)/0.78);
      const glance = bloom ? 1-smooth((age-1.95)/0.66) : name === 'rest' ? 0 : 1-smooth((age-0.42)/0.76);
      const beat = wave ? Math.sin((age-0.53)*7.7)*smooth((age-0.52)/0.3)*accent : 0;
      const energy = freeze ? 0 : (quiet || focus ? 0.25 : 1) * sway;
      const follow = (v, target, rate) => freeze ? 0 : v + (target-v)*(1-Math.exp(-dt*rate*speed));
      const attention = Math.max(0,Math.min(1,(4-time+lastMove)/1.5))*(focus || quiet ? 0.25 : 1);
      gazeX = follow(gazeX, lookX*glance + pointerX*attention*(1-glance), 18);
      gazeY = follow(gazeY, (lookY+(bloom ? rise*0.56 : 0))*glance + pointerY*attention*(1-glance), 18);
      yaw = follow(yaw, gazeX, 6);
      pitch = follow(pitch, gazeY, 5);
      torso = follow(torso, yaw, 3);
      tilt = follow(tilt, roll*(name==='think' ? 0.8 : accent), 5);
      const breath = 0.5 - 0.5*Math.cos(time*1.52);
      set('AngleX', yaw*22*turn + energy*3*Math.sin(time*0.73));
      set('AngleY', pitch*15*turn + energy*1.9*Math.sin(time*1.05));
      set('AngleZ', tilt-yaw*3 + energy*2.4*Math.sin(time*0.65));
      set('BodyAngleX', torso*7*turn);
      set('BodyAngleZ', tilt*0.28 + energy*0.85*Math.sin(time*0.56));
      set('EyeBallX', gazeX*0.65);
      set('EyeBallY', gazeY*0.55);
      set('Breath', freeze ? 0 : breath*0.65);
      const blink = smooth(Math.abs((time-0.46)%4.7-2.35)*10);
      const soft = (bloom && age > 2.21 && age < 2.42) || (wave || nod || name==='stretch') && age>0.8 && age<1.11;
      lid = freeze ? 1 : follow(lid, soft ? 0 : 1, 24);
      const eyes = freeze ? 1 : Math.min(lid,blink);
      set('EyeLOpen',eyes); set('EyeROpen',eyes);
      set('EyeLSmile',soft ? 1-lid : 0); set('EyeRSmile',soft ? 1-lid : 0);
      smile = follow(smile,s.mood==='happy' ? 0.84 : expression,6);
      const vowel = s.speaking ? 0.1 + Math.abs(Math.sin(time*9))*0.61 :
        wave ? 0.48*smooth((age-0.62)/0.28)*(1-smooth((age-1.43)/0.36)) : 0;
      opening = follow(opening,vowel,19);
      set('MouthOpenY',opening);
      set('MouthForm',smile);
      set('BrowLY',smile*0.28); set('BrowRY',smile*0.28);
      for (let i=0;i<6;i++) {
        const joint = i%3;
        // Delayed elbow and wrist, with a damped return to rest.
        const longArc = Math.abs(from[i]-poses[name][i]) > 184;
        const lift = smooth((age-0.035-joint*0.045)/(longArc ? 0.93 : 0.59));
        let target = poses[name][i];
        if (bloom && i<3) target += [3,15,5][i]*rise;
        if (wave && i<3) target += [1.4,4,17][i]*beat;
        if (name==='tuck' && i===5) target += Math.sin(age*3)*4*accent;
        if (name==='rest' && joint===0) target += energy*(1.1*Math.sin(time*1.3+i)+torso*2);
        target = target*lift + from[i]*(1-lift);
        const rate=[17,16,19][joint], diff=joints[i]-target;
        const c=(velocity[i]+rate*diff)*dt, decay=Math.exp(-rate*dt);
        joints[i]=freeze ? 0 : target+(diff+c)*decay;
        velocity[i]=freeze ? 0 : (velocity[i]-rate*c)*decay;
        set('Echo'+names[i],joints[i]);
      }
      // Each rigged wrist has its own set of authored hand drawings.
      const select = v => smooth((v-52)/22) - smooth((-v-115)/19);
      set('EchoHandR',select(joints[1]));
      set('EchoHandL',smooth((joints[4]-99)/18) - smooth((-joints[4]-74)/22));
    });
    return { play, setPointer, get action() { return current; },
      get bloomTime() { return current==='bloom' ? time-since : 0; } };
  }
  // Project the actual palm mesh into stage coordinates at either zoom level.
  function sunflower(g, model, age, palm, screen) {
    if (g.visible) { g.clear(); g.visible = false; }
    if (!model || age<=0.81 || age>=2.94 || !palm) return;
    const rig = model.internalModel, id = rig.getDrawableIndex(palm);
    if (id < 0) return;
    const xy = rig.getDrawableVertices(id);
    let left=Infinity, right=-Infinity, top=Infinity;
    for (let i=0; i<xy.length; i+=2) {
      left=Math.min(left,xy[i]); right=Math.max(right,xy[i]); top=Math.min(top,xy[i+1]);
    }
    const origin = rig.localTransform.apply({x:(left+right)/2,y:top});
    const tip = model.toGlobal(origin);
    const lift = smooth((age-0.81)/0.94), fade = smooth((age-2.04)/0.9);
    const size = Math.min(14,screen.width*0.046);
    const radius = screen.width/2;
    const x = tip.x+size*lift*1.35;
    const y = tip.y-size*(0.26+1.6*lift+0.9*fade);
    // Reserve a petal radius inside the portal's curved top edge.
    const inner = Math.max(0, radius-size*1.5);
    const ceiling = radius-Math.sqrt(Math.max(0,inner*inner-(x-radius)**2));
    g.visible = true;
    g.position.set(x,Math.max(y,ceiling));
    g.rotation = age*0.4;
    g.scale.set(size*(0.05+lift));
    g.alpha = (1-fade)*smooth((age-0.81)/0.32);
    for (let i=6; i>0; i--) {
      g.beginFill(0xff9f33,0.045).drawCircle(0,0,i*0.32).endFill();
    }
    for (let i=0; i<12; i++) {
      const a=i*Math.PI/6, x=Math.cos(a), y=Math.sin(a);
      const r=0.96+0.18*Math.sin(i+age*5)+fade*0.8;
      g.beginFill(i%2 ? 0xffb347 : 0xffdf86,0.94)
        .drawPolygon([0.24*x,0.24*y, 0.63*x-0.11*y,0.63*y+0.11*x, r*x,r*y,
          0.63*x+0.11*y,0.63*y-0.11*x]).endFill();
      g.beginFill(0xffedab).drawCircle(x*r*1.6,y*r*1.6,0.05).endFill();
    }
    g.beginFill(0xfff0be).drawCircle(0,0,0.21).endFill();
  }
  root.EchoCubism = {bind, poses, names, sunflower};
})(globalThis);
