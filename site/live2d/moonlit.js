// Moonlit — both stances are native Cubism models. All times in seconds.
(() => {
  'use strict';
  // Reserve before the first model creates typed views. Growing Core's heap
  // during a two-stance load can leave the earlier model on a stale buffer.
  window.Live2DCubismCore?.Memory?.initializeAmountOfMemory(96 * 1024 * 1024);
  const clamp = (x, a = -1, b = 1) => Math.min(b, Math.max(a, x));
  const ramp = x => (x = clamp(x, 0), x*x*(3-2*x));
  const mix = (a,b,k) => a+(b-a)*k;
  // lids, gaze, brow heights and inclinations, lips, blush, yaw, pitch, roll, puff, eyeSmile, mouthSkew
  const faces = {
    daily:      [1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0],
    disdain:    [.68,.61,.26,-.18,.75,-.32,-.45,-.32,-.85,0,4,4,3,0,0,-.35],
    tsundere:   [.87,.79,-.94,.14,.22,.28,-.78,-.58,-.68,.58,-9,4,-3,.38,0,-.45],
    gentle:     [.90,.92,.05,-.10,.28,.32,.45,.45,.74,.30,1,-3,4,0,.55,0],
    shy:        [.66,.73,.64,-.85,.36,.42,.88,.82,-.42,.96,6,-8,5,.20,0,0],
    angry:      [.82,.85,0,.09,-.65,-.68,-1,-1,-.96,.42,0,-3,-2,.22,0,0],
    sleepy:     [.35,.40,-.10,-.52,-.24,-.24,.38,.42,.04,.08,-2,-6,6,0,0,0],
    surprised:  [1.26,1.25,.05,.22,.96,.92,.18,.28,-.20,.20,-2,6,-5,0,0,0],
    speechless: [.52,.50,-.46,.04,.04,.38,-.08,.12,-.38,0,-3,1,5,0,0,0],
    smirk:      [.74,.85,.42,.16,.48,-.18,-.35,-.18,.92,.16,4,5,-4,0,.48,1],
    smile:      [.84,.84,-.08,.12,.42,.42,.40,.40,1,.50,-1,-1,3,0,.82,.15],
    proud:      [.84,.82,-.33,-.26,.34,.42,-.42,-.22,.72,.18,5,7,1,0,.40,.58],
    puff:       [.78,.73,.63,.18,-.28,-.38,-.76,-.54,-1,.74,5,0,3,1,0,0],
    hurt:       [.74,.78,-.37,-.54,.38,.32,1,.98,-.76,.38,-4,-5,-4,.18,0,0],
    serious:    [.86,.88,0,.05,-.38,-.35,-.62,-.58,-.42,0,0,-2,1,0,0,0],
    jealous:    [.69,.77,.89,-.32,-.32,.28,-.82,-.64,-.82,.44,-5,1,-5,.68,0,-.38]
  };
  const keys = 'EyeLOpen EyeROpen EyeBallX EyeBallY BrowLY BrowRY BrowLAngle BrowRAngle MouthForm Cheek AngleX AngleY AngleZ Puff EyeSmile MouthSkew'.split(' ');
  const labels = {patHead:'摸头',touchTail:'碰尾巴',pokeCheek:'戳脸',touchHorn:'碰龙角',wave:'挥手',hugCloud:'抱小云',swatCloud:'拨开小云',leaveToClaude:'告别',idle:'待机',praise:'夸奖',idleWing:'舒展龙翼',idleHair:'拂发',idleCloud:'拍云',idleYawn:'打哈欠'};
  const expressions = {pokeCheek:'puff',touchHorn:'surprised',touchTail:'angry',wave:'gentle',praise:'shy',userReturn:'smile',idleYawn:'sleepy',idleCloud:'smirk',hugCloud:'gentle',swatCloud:'disdain',leaveToClaude:'tsundere',settle:'gentle'};
  // Opening, rounding, width, upper lip, lower lip and corners. Timed
  // vowels (if supplied) override the kana approximation. RMS gates silence.
  const vowels = {
    a:[1,.09,.27,.48,.65,.08], i:[.44,.02,.91,.24,-.41,.54],
    u:[.47,.98,-.55,-.22,.05,-.14], e:[.69,.06,.76,.45,.11,.33],
    o:[.89,.73,-.18,.15,.29,-.07], n:[.29,.14,0,-.4,-.45,0],
    other:[.8,.23,.12,0,.12,0]
  };
  const readings = new Map([
    ['雪、降ってるよ。……で、今日は何から片づける？','ゆき、ふってるよ。……で、きょうはなにからかたづける？'],
    ['私？ GPTよ。角より先に、名前を覚えてくれる？','わたし？じーぴーてぃーよ。つのよりさきに、なまえをおぼえてくれる？']
  ]);
  function speech(s,t) {
    if (!s.speaking || s.speechPending) return [0,0];
    const a=s.mouthTrack;
    if (!a?.levels?.length) return [.24+.13*Math.sin(26*t)+.06*Math.sin(15*t),.32,.22*Math.sin(11*t)];
    const ms=a.elapsedMs ?? ((Date.now()-a.startedMs)*(a.rate||1));
    const index=ms*(a.hz||40)/1000, i=Math.floor(index);
    if (!(i>=0 && i<a.levels.length)) return [0,0];
    const level=mix(a.levels[i],a.levels[i+1]??a.levels[i],index-i);
    const text=a.reading||readings.get(a.text)||a.text||'';
    const c=(a.vowels?.find(v=>ms>=v.startMs && ms<v.endMs)?.vowel ||
      text[Math.floor(index*text.length/a.levels.length)] || '')
      .toLowerCase().replace(/[ァ-ヶ]/g,ch=>String.fromCharCode(ch.charCodeAt(0)-96));
    const key=/[aあかがさざただなはばぱまやらわゃぁ]/.test(c)?'a':
      /[iいきぎしじちぢにひびぴみりぃ]/.test(c)?'i':
      /[uうくぐすずつづぬふぶぷむゆるゅぅ]/.test(c)?'u':
      /[eえけげせぜてでねへべぺめれぇ]/.test(c)?'e':
      /[oおこごそぞとどのほぼぽもよろをょぉ]/.test(c)?'o':
      /[んっ、。,. ]/.test(c)?'n':'other';
    const [open,...shape]=vowels[key];
    return [open*Math.sqrt(clamp((level-80)/10200,0)),...shape];
  }
  function createMotion() {
    const keys = [
      "Hair", "Drift", "HairL", "HairR", "Fringe", "Tassel",
      "SleeveR", "SleeveL", "RippleR", "RippleL", "Wind", "Skirt",
      "Wing", "WingL", "WingR", "Tail", "Curl", "Tip"
    ];
    const zero = () => Object.fromEntries(keys.map(k => [k, 0]));
    const clamp = (v, a = -1, b = 1) => Math.max(a, Math.min(b, v));
    const N = 17;
    const pos = new Float64Array(N);
    const vel = new Float64Array(N);
    let prevYaw = 0, prevBody = 0, prevRoll = 0, prevPitch = 0;

    function reset() {
      pos.fill(0);
      vel.fill(0);
      prevYaw = prevBody = prevRoll = prevPitch = 0;
    }

    function spring(i, target, k, d, h) {
      const a = (target - pos[i]) * k - vel[i] * d;
      vel[i] += a * h;
      pos[i] += vel[i] * h;
    }

    function update(dt, c = {}) {
      if (c.still) { reset(); return zero(); }
      const dts = clamp(dt || 0, 0, 0.1);
      const steps = Math.max(1, Math.ceil(dts * 120));
      const h = dts / steps;
      const t = c.time || 0;
      const act = c.action || "";
      const pulse = clamp(c.pulse || 0, 0, 1);
      const pat = clamp(c.pat || 0, 0, 1);
      const side = c.side === -1 ? -1 : 1;
      const breath = clamp(c.breath || 0);
      const yaw = (c.yaw || 0) / 30;
      const pitch = (c.pitch || 0) / 30;
      const roll = (c.roll || 0) / 30;
      const body = (c.body || 0) / 30;

      const dYaw = (yaw - prevYaw) / Math.max(dts, 1e-4);
      const dBody = (body - prevBody) / Math.max(dts, 1e-4);
      const dRoll = (roll - prevRoll) / Math.max(dts, 1e-4);
      const dPitch = (pitch - prevPitch) / Math.max(dts, 1e-4);
      prevYaw = yaw; prevBody = body; prevRoll = roll; prevPitch = pitch;

      const turn = clamp((dYaw * 0.45 + dBody * 0.55) * 0.18);
      const nod = clamp(dPitch * 0.12);
      const tilt = clamp(roll * 0.5 + dRoll * 0.1);
      // One gust drives the whole silhouette. Root, outer strand and hem
      // have different response times so they never reverse simultaneously.
      const {sin,cos,exp} = Math;
      const a = c.age || 0;
      const gust = .78+.22*sin(t*.57+sin(t*.28));
      const breeze = gust*(.32*sin(t*1.1)+.15*sin(t*2.3+.9)+.065*cos(t*3.7));
      const idleHair = act==='idleHair' ? .48*sin(a*2.32)*pulse : 0;
      const stretch = ramp((a-.14)/.87)*ramp((3.15-a)/1.11);
      const idleWing = act==='idleWing' ? .89*stretch-.14*sin(8*a)*ramp((.45-a)/.24) : 0;
      const touchTail = act==='touchTail' ? side*(1.23*sin(a*7.3)*exp(-a*1.35)+.31*pulse) : 0;
      const waveL = act==='wave' ? pulse*(.41*sin(5.5*a-.6)-.11)
        : act==='swatCloud'||act==='idleCloud' ? -.56*sin(7*a)*exp(-a*1.8) : 0;
      const fold = c.folded ? -.09 : 0;
      const alert = c.emotion==='surprised'||act==='touchHorn' ? .19 : 0;
      const settle = pat*.19+(c.emotion==='sleepy' ? .13 : 0);
      const twitch = (act==='pokeCheek'||act==='touchHorn') ? .34*sin(a*6)*exp(-a*1.35) : 0;

      for (let s = 0; s < steps; s++) {
        spring(0, breeze * 0.7 - turn * 0.9 + tilt * 0.4 + idleHair, 48, 7.5, h);
        spring(1, pos[0] * 0.85 + breeze * 0.5 - turn * 0.4 + nod * 0.3, 34, 6.2, h);
        spring(2, pos[0] * 0.9 + tilt * 0.5 + breeze * 0.3 + pat * 0.25, 52, 7.8, h);
        spring(3, pos[1] * 0.74 - tilt * 0.5 + breeze * 0.24 - pat * 0.17, 39, 7.2, h);
        spring(4, nod * 0.6 + breeze * 0.35 + pat * 0.3 - turn * 0.25, 65, 9.0, h);
        spring(5, pos[1] * 0.8 - turn * 0.6 + breeze * 0.4 + breath * 0.12, 30, 5.5, h);
        spring(6, -turn * 0.55 + breeze * 0.86 + breath * 0.09 - idleWing*.14, 37, 7.2, h);
        spring(7, -turn * 0.55 + breeze * 0.72 - breath * 0.06 + waveL * 0.72 + idleWing*.18, 46, 8.1, h);
        spring(8, pos[6] * 0.85 + breeze * 0.45, 28, 5.2, h);
        spring(9, pos[7] * 0.82 + breeze * 0.28 + waveL * 0.13, 23, 6.1, h);
        spring(10, breeze * 0.8 - turn * 0.5 + breath * 0.15, 26, 4.8, h);
        spring(11, fold + idleWing + alert - settle + breath * 0.14 + breeze * .16 + (c.speaking ? 0.08 : 0), 22, 5.8, h);
        spring(12, pos[11] + tilt * 0.25 + breeze * 0.15, 28, 6.2, h);
        spring(13, pos[11] - tilt * 0.25 - breeze * 0.18, 21, 6.4, h);
        spring(14, 0.35 * sin(t * .91 + .5*sin(.4*t)) - turn * 0.6 + touchTail + twitch - settle, 45, 7.6, h);
        spring(15, pos[14] * 0.81 + 0.19 * sin(t * 1.9 - 0.6) + touchTail * 0.36, 28, 6.2, h);
        spring(16, pos[15] * .85 + .17*sin(t*2.1-.65) + .32*twitch, 23, 5.2, h);
      }

      return {
        Hair: clamp(pos[0]),
        Drift: clamp(pos[1]),
        HairL: clamp(pos[2]),
        HairR: clamp(pos[3]),
        Fringe: clamp(pos[4]),
        Tassel: clamp(pos[5]),
        SleeveR: clamp(pos[6]),
        SleeveL: clamp(pos[7]),
        RippleR: clamp(pos[8]),
        RippleL: clamp(pos[9]),
        Wind: clamp(breeze + pos[10] * 0.5),
        Skirt: clamp(pos[10]),
        Wing: clamp(pos[11]),
        WingL: clamp(pos[12]),
        WingR: clamp(pos[13]),
        Tail: clamp(pos[14]),
        Curl: clamp(pos[15]),
        Tip: clamp(pos[16])
      };
    }

    return { update, reset };
  }

  async function create(opts = {}) {
    const base = new URL(opts.manifestUrl || 'model/Moonlit/Moonlit.model3.json',document.baseURI);
    // Desktop installations may still identify the persona with its former manifest path.
    const primary = /\/GptDragon\/GptDragon\.rig\.json$/i.test(base.pathname)
      ? new URL('../Moonlit/Moonlit.model3.json',base) : base;
    const sources = opts.models || [primary.href,new URL('Folded/Moonlit.model3.json',primary).href];
    const container = new PIXI.Container();
    const loaded = await Promise.allSettled(sources.map(url =>
      PIXI.live2d.Live2DModel.from(url,{autoInteract:false,autoUpdate:false})));
    const error = loaded.find(x=>x.status==='rejected');
    if (error) {
      loaded.forEach(x=>x.value?.destroy());
      throw error.reason;
    }
    const models = loaded.map(x=>x.value);
    const motion=createMotion();
    let glanceAt=1.3, glanceEnd=0, glanceX=0, glanceY=0, blinkLength=1;
    let lastExpr='daily', since=0, nextYawn=3.4;
    let p = {}, time=0, stance='relaxed', expr='daily', event=null, pat=null;
    let lookX=0,lookY=0,lastLook=-9,blinkAt=2.6,blink=0,dodgeAt=-8,direction=1,still=false;
    const lag = new Set('Hair Drift SleeveR SleeveL Tail Wind Tassel Fringe'.split(' ').map(n=>'Param'+n));
    models.forEach((m,i)=>{
      m.visible=!i;
      container.addChild(m);
      const im=m.internalModel, core=im.coreModel;
      const ids=Array.from(core._model.parameters.ids);
      im.on('beforeModelUpdate',()=>{
        ids.forEach((id,j)=>{
          if (!Number.isFinite(p[id])) return;
          const v = !still && lag.has(id) ? mix(p[id],core.getParameterValueByIndex(j),.12) : p[id];
          core.setParameterValueByIndex(j,v);
        });
      });
    });
    function cancel(){ event=pat=null; }
    function begin(x=.5,auto=false){
      cancel();
      pat={start:time,x,auto,release:null,tilt:Math.sin(1.75*time)};
      return true;
    }
    function end(){ if (pat && pat.release===null) pat.release=time; }
    function play(name,meta={}){
      if (/^patHead/.test(name)) { begin(.5,true); pat.duration=name==='patHeadShort'?1.25:3.6; return true; }
      cancel();
      if (name && name!=='idle') event={name,start:time,side:meta.side==='L'?-1:1,duration:({leaveToClaude:1.45,idleWing:3.35,idleYawn:3.55,touchHorn:1.88,touchTail:2.12,idleCloud:2.1})[name]||2.65};
      return true;
    }
    function setStance(s){ stance=s==='folded'?'folded':'relaxed'; }
    function step(dt,s={}){
      dt=clamp(dt,0,.1);time+=dt;
      if (s.stance) setStance(s.stance);
      still=!!s.reducedMotion;
      const t=time, sin=Math.sin, drift=still?0:1;
      if (event && t-event.start>=event.duration) event=null;
      const action=event?.name, age=event?t-event.start:0, side=event?.side||1;
      const pulse=event?ramp(age/.32)*ramp((event.duration-age)/.62):0;
      expr=Object.hasOwn(faces,s.emotion)?s.emotion:'daily';
      if(expr!==lastExpr){lastExpr=expr;since=t;nextYawn=t+2.5;}
      const moodAge=t-since;
      const f=faces[expr].slice();
      const blend=(pose,k)=>pose.forEach((v,i)=>f[i]=mix(f[i],v,k));
      const stroke=(start,peak,end,x=age)=>ramp((x-start)/(peak-start))*ramp((end-x)/(end-peak));
      const surprise=action==='touchHorn'?stroke(0,.21,1.05):0;
      const startled=action==='touchTail'?stroke(0,.17,.56):0;
      const shy=action==='praise'?stroke(.1,.71,2.5):0;
      const push=action==='swatCloud'||action==='idleCloud';
      const reach=action==='idleWing'?stroke(.18,1.24,3.02):0;
      if(event) blend(faces[expressions[action]||action]||faces.gentle,action==='touchHorn'?surprise:pulse);
      if(startled) blend(faces.surprised,startled);
      if (action==='touchHorn') blend(faces.disdain,.76*stroke(.45,.98,1.88));
      // A glance has a destination, a dwell and a return. Keep pinned poses legible.
      const alert=!s.reducedMotion && s.mood!=='focus' && s.mode!=='silent';
      const gaze=alert?ramp((lastLook+4-t)/1.3)*(s.emotionPinned?.12:1):0;
      if(t>=glanceAt){
        glanceX=.31*sin(t*2.71+.38);
        glanceY=.14*sin(t*4.39);
        glanceEnd=t+.39+.25*(1+sin(t*3.53));
        glanceAt=t+2.8+1.08*sin(t*1.27+.15);
      }
      const peek=alert&&!pat&&!event&&!s.emotionPinned?(1-.89*gaze)*ramp((glanceEnd-t)/.24):0;
      f[2]+=lookX*gaze*.84+peek*glanceX;
      f[3]+=peek*glanceY-lookY*gaze*.75;
      f[10]+=lookX*gaze*8; f[11]-=lookY*gaze*6;
      f[12]+=drift*(.91*sin(t*1.37)+.54*sin(.75*t));
      f[12]+=side*(-5*surprise+2*startled)+2.35*shy-1.88*reach;
      f[11]+=reach*4.6-2.1*shy;
      if(action==='pokeCheek'){
        const recoil=stroke(0,.26,1.23);
        f[10]+=side*(2*pulse+3*recoil);
        f[side<0?1:0]*=1-.58*recoil;
        f[2]=mix(f[2],side*.72,pulse);
      }
      if(action==='touchHorn'||action==='touchTail'){
        f[2]=mix(f[2],side*.87,pulse);
        f[3]=mix(f[3],action==='touchHorn'?.69:-.57,pulse);
        f[10]+=side*(action==='touchTail'?5*pulse:-2*surprise);
      }
      if (action==='leaveToClaude') f[10]-=pulse*4;
      if (push||action==='hugCloud'||action==='happyCloud'){
        f[2]=mix(f[2],.89,pulse);
        f[3]=mix(f[3],action==='hugCloud'?-.56:.07,pulse);
        f[10]+=pulse*3;
      }
      if(!still && !pat){
        // Let the eyes move first. Brow tension then fades while the gaze holds.
        const lift=stroke(0,.22,.95,moodAge);
        if(expr==='surprised') blend(faces.daily,.49*ramp((moodAge-.29)/1.09));
        if(expr==='shy'||expr==='tsundere'){
          f[9]*=.4+.6*ramp(moodAge/.84);
          f[8]-=.23*lift;
          f[2]*=1-.38*ramp((moodAge-1.42)/.75);
        }
        if(expr==='smirk'||expr==='disdain') f[4]+=.19*lift;
        if(expr==='angry') f[11]-=1.9*lift;
        if(expr==='gentle'||expr==='smile') f[8]*=.58+.42*ramp(moodAge/.59);
        if(s.speaking&&!s.speechPending) f[11]+=.82*sin(t*3.91+.51*sin(1.3*t));
      }
      if (pat) {
        if(pat.auto && t-pat.start>=(pat.duration||3.6)) end();
        const a=(pat.release??t)-pat.start, r=pat.release===null?0:t-pat.release;
        const n=ramp(a/.38), avoid=ramp((a-.36)/.78), soften=ramp((a-1.12)/1.13);
        const close=ramp((a-2.13)/(.96+.09*pat.tilt));
        const towards=clamp((pat.x-.5)*5+.24*pat.tilt);
        const cheek=.64*soften*ramp((2.3-r)/1.42);
        const relax=ramp(r/1.05);
        blend([1.06,1.04,towards,.95,-.2,-.15,-.48,-.5,-.22,0,0,3,0,0,0,0],n*(1-relax));
        blend(faces.disdain,avoid*(1-relax));
        blend([.68,.71,towards,.37,.18,.2,.48,.39,.18,cheek,0,1,2,0,.18,0],soften*(1-relax));
        f[10]+=towards*(10*soften-5*avoid)*(1-relax);
        f[12]+=(3+pat.tilt)*towards*(avoid-2*soften)*(1-relax);
        f[0]*=1-close*(1-relax); f[1]*=1-ramp((a-2.17)/(.98+.09*pat.tilt))*(1-relax);
        f[8]=mix(f[8],.36,close*(1-relax));
        f[14]=Math.max(f[14],.28*close*(1-relax));
        f[15]=mix(f[15],.12,close*(1-relax));
        f[9]=Math.max(f[9],cheek);
        f[2]=mix(f[2],towards>0?-.84:.84,ramp(r/.66)*ramp((1.86-r)/.93));
        if (r>2.35) { pat=null; blinkAt=Math.max(blinkAt,t+.85); }
      }
      const sleepy=expr==='sleepy'||action==='idleYawn';
      if(expr==='sleepy' && t>nextYawn+3.5) nextYawn=t+9.2+.96*sin(t);
      const yawn=still||s.speaking||pat?0:action==='idleYawn'?stroke(.32,1.58,3.12):
        expr==='sleepy'?stroke(0,1.4,3.12,t-nextYawn):0;
      f[0]*=1-.93*yawn; f[1]*=1-.89*yawn;
      f[11]+=yawn*9;
      if(t>blinkAt && !pat && !yawn && !surprise && !startled){
        blink=t;
        blinkLength=(sleepy?1.94:1)*(.99+.15*sin(t*3.19));
        blinkAt=t+3.68+1.12*sin(2.2*t)+.71*sin(t*.81);
      }
      if (blink && !still && !pat) for(let i=0;i<2;i++) {
        const b=(t-blink-i*.009)/blinkLength;
        f[i]*=1-ramp(b/.089)*ramp((.279-b)/.156);
      }
      const target={};
      keys.forEach((key,i)=>target[key]=f[i]);
      const [lip,round,width=0,upper=0,lower=0,corner=0]=speech(s,t);
      const joy=action==='hugCloud'?pulse:0, wave=action==='wave'?pulse:0;
      const flick=push?stroke(.14,.49,1.9):0;
      const d=t-dodgeAt, dodge=ramp(d/.26)*ramp((1.8-d)/1.25);
      const breath=sin(t*1.62+.28*sin(.6*t));
      const cloudMoodX=drift*(expr==='shy'?-.11:expr==='angry'||expr==='jealous'?.04*sin(t*11):0);
      const cloudMoodY=drift*(expr==='sleepy'?.10:expr==='angry'||expr==='jealous'?-.07:expr==='smile'||expr==='gentle'?-.035*Math.abs(sin(t*2.9)):0);
      const cloudMoodR=drift*(expr==='angry'||expr==='jealous'?.36*sin(t*13):expr==='smile'||expr==='proud'?.14*sin(t*3.2):0);
      Object.assign(target,{
        EyeBallX:clamp(f[2])*(.62+.38*clamp((f[0]+f[1])*.5,0)),
        EyeBallY:clamp(f[3]-.46*ramp(1-(f[0]+f[1])*.5)),
        MouthOpenY:Math.max(lip,expr==='surprised'?.29*(still?1:1-.78*ramp((moodAge-.34)/.85)):0,.27*surprise,.15*startled,.56*yawn),
        MouthRound:lip?round:.63, MouthWidth:width, UpperLip:upper, LowerLip:lower,
        LipCorner:clamp(corner+f[8]*.52),
        BodyAngleX:f[10]*.32+drift*1.25*sin(t*.93),BodyAngleZ:.22*f[12]+drift*.62*sin(t*.78+.9),
        Breath:.5+.43*breath*drift,
        Palm:-.47*wave+.08*breath*drift,Wave:wave*sin(11*age)-.74*flick,Hug:joy,
        Ears:clamp(f[4]*.53+.33*surprise-.34*shy+.14*drift*sin(t*2.1)),
        CloudX:drift*.055*sin(1.63*t)-joy*.89+.13*dodge*direction+.11*flick+cloudMoodX,
        CloudY:drift*.068*sin(t*2.26+.35)+joy*.81-.36*dodge-.27*flick+cloudMoodY,
        CloudRoll:drift*.21*sin(t*2.59)+.79*dodge*direction-.69*flick+cloudMoodR,
        CloudJoy:Math.max(joy,dodge,flick,f[9]*.67,expr==='smile'||expr==='gentle'?.32*drift:0,action==='happyCloud'?pulse:0)
      });
      for (const [key,val] of Object.entries(target)) {
        const id='Param'+key;
        const closing=key.endsWith('Open') && (pat||blink && t-blink<.4*blinkLength);
        const tau=key.startsWith('EyeBall')?.049:key.endsWith('Open')?(closing?.024:.095):
          key==='MouthOpenY'?.044:key==='UpperLip'?.056:key==='LowerLip'?.074:
          key==='MouthRound'||key==='MouthWidth'||key==='LipCorner'?.064:key==='Cheek'?.32:key.startsWith('Body')?.32:key==='Wave'?.04:.145;
        p[id]=mix(p[id]??val,val,1-Math.exp(-dt/tau));
      }
      const folded=stance==='folded' && !wave && !flick;
      const response=motion.update(dt,{time:t,action,age,pulse,side,folded,still,
        yaw:p.ParamAngleX,pitch:p.ParamAngleY,roll:p.ParamAngleZ,body:p.ParamBodyAngleX,
        breath,pat:pat?p.ParamCheek:0,emotion:expr,speaking:s.speaking&&!s.speechPending});
      for(const [name,value] of Object.entries(response)) p['Param'+name]=value;
      models.forEach((m,i)=>{
        m.visible=Boolean(i)===folded;
        if(!m.visible) return;
        m.update(dt*1000);
        m.internalModel.update(m.deltaTime,m.elapsedTime);
        m.deltaTime=0;
      });
    }
    function hitTest(x,y,w,h){
      const a=(x-container.x)/container.scale.x, b=(y-container.y)/container.scale.y;
      const X=(a-667)/1.16+470.5,Y=(b-1000)/1.16+836;
      const near=(u,v,rx,ry)=>((X-u)/rx)**2+((Y-v)/ry)**2<=1;
      const area=near(811+320*(p.ParamCloudX||0),290+300*(p.ParamCloudY||0),51,49)?'cloud':
        near(348,112,34,77)?'hornL':near(545,88,34,78)?'hornR':
        near(422,291,26,16)||near(501,270,24,15)?(X<459?'cheekL':'cheekR'):
        near(455,220,126,124)?'head':near(769+27*(p.ParamTail||0),1102,92,248)||near(103,1320,66,89)?'tail':
        near(462,904,255,733)?'body':'';
      return {area,side:X<459?'L':'R',stageNx:x/w,stageNy:y/h};
    }
    const behavior={cancelInteractions:cancel,snapshot:()=>({leaveToClaudeActive:event?.name==='leaveToClaude',currentExprKey:expr,headPatActive:!!pat})};
    return {
      container,baseWidth:1334,baseHeight:2000,renderer:'cubism',behavior,step,play,setStance,hitTest,
      get stance(){return stance;},get params(){return p;},
      get action(){return pat?'patHead':event?.name||'idle';},get actionLabel(){return labels[this.action]||this.action;},
      beginHeadPat:begin,moveHeadPat(x){if(pat)pat.x=x;},endHeadPat:end,
      triggerCloudDodge(x){dodgeAt=time;direction=x>.65?-1:1;},
      setPointer(x,y){lookX=clamp(x);lookY=clamp(y);lastLook=time;},
      forceExpressionImmediate(key){cancel();expr=Object.hasOwn(faces,key)?key:'daily';keys.forEach((k,i)=>p['Param'+k]=faces[expr][i]);},
      leaveToClaude(){play('leaveToClaude');},resetPhysics(){p={};motion.reset();},
      snapshot(){return {renderer:'cubism',behavior:behavior.snapshot(),action:this.action,stance,params:{...p},cloud:{x:p.ParamCloudX,y:p.ParamCloudY},meshCount:models[0].internalModel.coreModel._model.drawables.count};},
      dispose(){cancel();container.parent?.removeChild(container);container.destroy({children:true,texture:false,baseTexture:false});}
    };
  }
  window.EchoGptRig={create};
})();
