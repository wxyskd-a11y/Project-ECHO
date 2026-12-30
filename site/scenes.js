// Home graphics are decorative. Only the wall clock tracks local time.
(() => {
  'use strict';
  const root = document.documentElement;
  const q = s => document.querySelector(s);
  const digits = [...document.querySelectorAll('.nixie i')];
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');
  const copy = {
    claude: {
      kicker: 'PROJECT ECHO  /  暮色电台',
      line: '在桌面一角，', accent: '为你留一盏灯。',
      lead: '打开电台，跟 Claude 聊聊今天。要开始工作了，就让她陪你专注 25 分钟。',
      tip: '轻点头发，看看 Claude 的反应。多摸几次头，她会慢慢放松。'
    },
    kurisu: {
      kicker: 'PROJECT ECHO  /  夜间实验室',
      line: '今天的实验，', accent: '从哪一步开始？',
      lead: '卡住的代码、没想通的推论，都带来实验室吧。红莉栖会和你一起找答案。',
      tip: '轻点红莉栖的头发或白大褂，也可以让她放下手臂，试试挥手。'
    },
    gpt: {
      kicker: 'PROJECT ECHO  /  月下拾光',
      line: '月下云海亮起时，', accent: '来找我吧。',
      lead: '和龙娘一起守望月下云海。摸摸她的龙角，或是逗逗小蓝云，看看谁先理你。',
      tip: '轻触龙角、脸颊或小蓝云。切到全身镜头试试尾巴，按住头顶可以摸头。'
    }
  };
  let timer, pulseEnd;
  function tick() {
    clearTimeout(timer);
    if (root.dataset.theme !== 'crimson' || document.hidden || document.body.dataset.view !== 'overview') return;
    const now = new Date();
    const stamp = [now.getHours(), now.getMinutes(), now.getSeconds()].map(n => String(n).padStart(2, '0'));
    q('.lab-clock').setAttribute('aria-label', '本地时间 ' + stamp.join(':'));
    const value = stamp.join('');
    digits.forEach((el, i) => {
      if (el.dataset.value === value[i]) return;
      el.dataset.value = value[i];
      if (!reduced.matches && !root.classList.contains('sky-still')) {
        el.animate?.([{ filter: 'brightness(1.75)' }, { filter: 'brightness(1)' }], { duration: 280 });
      }
    });
    timer = setTimeout(tick, 1010 - now.getMilliseconds());
  }
  const set = (theme, persona) => {
    const data = copy[persona];
    if (!data) return;
    const accent = document.createElement('span');
    accent.textContent = data.accent;
    q('.cover-kicker').textContent = data.kicker;
    q('.cover-title').replaceChildren(data.line, document.createElement('br'), accent);
    q('.cover-lead').textContent = data.lead;
    q('#pose-tip').textContent = data.tip;
    q('.cover').dataset.scene = theme;
    tick();
  };
  function pulse() {
    if (reduced.matches || root.classList.contains('sky-still')) return;
    root.classList.add('scene-pulse');
    clearTimeout(pulseEnd);
    pulseEnd = setTimeout(() => root.classList.remove('scene-pulse'), 720);
  }
  document.addEventListener('visibilitychange', tick);
  new MutationObserver(tick).observe(document.body, { attributes: true, attributeFilter: ['data-view'] });
  const fx = q('#scene-transition-fx');
  const titles = {
    claude: ['01 · TWILIGHT RADIO', 'Claude'],
    kurisu: ['02 · FUTURE GADGET LAB', '牧濑红莉栖'],
    gpt: ['03 · MOONLIT CLOUD SEA', 'GPT 龙娘']
  };
  const still = () => reduced.matches || root.classList.contains('sky-still');
  // Chart coordinates leave the central inscription clear.
  const chain = [[-223,187],[-275,94],[-257,5],[-309,-49],[-238,-134],[-181,-119],
    [-154,-207],[-46,-264],[37,-236],[119,-258],[183,-184],[254,-150],
    [286,-48],[232,19],[271,115],[201,183],[119,222],[31,193],
    [-45,245],[-113,197],[-74,152],[31,193]];
  const marks = new Map([[1,'ε'],[6,'δ'],[10,'γ'],[14,'β'],[18,'α']]);
  q('.meridians').innerHTML = Array.from({length:6},(_,i) =>
    '<ellipse rx="124" ry="324" transform="rotate('+i*30+')"/>').join('');
  q('.coordinates').innerHTML = [[0,-372],[378,5],[0,384],[-378,5]].map(([x,y],i) =>
    '<text x="'+x+'" y="'+y+'">'+i*90+'°</text>').join('');
  q('.draco').innerHTML = '<polyline class="trace" pathLength="1" points="'+chain.join(' ')+'"/><polyline class="orbit-tail" pathLength="1" points="'+chain.join(' ')+'"/>'+
    chain.slice(0,-1).map(([x,y],i) => {
      const label = marks.get(i);
      const size = label ? 1.35 : .42+i%3*.17;
      return '<g transform="translate('+x+' '+y+')"><circle fill="url(#ice-halo)" stroke="none" r="'+size*25+'"/>'+
        '<use href="#polar-star" transform="scale('+size+')"/><circle r="2" fill="white"/>'+
        (label ? '<text stroke="none" fill="#fff" x="12" y="-20">'+label+' DRA</text>' : '')+'</g>';
    }).join('');
  const duration = 1320;
  const tracks = new Set();
  const outgoing = [];
  let main = null, revealAt = 0;
  const tubeLine = q('.divergence');
  // Keep the fixed digits legible throughout the exposure, light each
  // cathode in sequence. No text timers to race a cancelled transition.
  for (const digit of '1.048596') {
    const cell = document.createElement(digit === '.' ? 'b' : 'i');
    cell.textContent = digit;
    tubeLine.append(cell);
  }
  function reset() {
    main = null;
    revealAt = 0;
    tracks.forEach(a => a.cancel());
    tracks.clear();
    outgoing.splice(0).forEach(layer => layer.remove());
    fx.hidden = true;
    q('.sparks').replaceChildren();
  }
  function play(el, frames, duration, delay = 0, easing = 'ease-out') {
    const a = el.animate(frames, {duration, delay, easing, fill:'both'});
    tracks.add(a);
    return a;
  }
  function transition(id, farewell) {
    reset();
    if (!titles[id] || root.dataset.persona === id || !fx.animate) return 0;
    if (still()) return 0;
    const delay = farewell ? 395 : 0;
    revealAt = delay + 510;
    fx.dataset.target = id;
    const [label, name] = titles[id];
    q('.crest small').textContent = label;
    q('.crest strong').textContent = name;
    fx.hidden = false;
    // Linear wall time keeps the full 607.2 ms plateau intact. Only the
    // individual entrances and exits use local easing.
    const clock = main = play(fx, [
      {opacity:0,easing:'cubic-bezier(.24,.54,.37,1)'},
      {opacity:1,offset:.16},{opacity:1,offset:.62},
      {opacity:.65,offset:.89},{opacity:0}
    ], duration, delay, 'linear');
    // A recording may seek or pause this very animation. Do not dismantle
    // the outgoing scene on a wall-clock timeout while it is paused.
    clock.finished.then(() => { if (main === clock) reset(); }, () => {});
    play(q('.silk'), [{transform:'translateX(-44%)'},{transform:'translateX(0)',offset:.39},{transform:'translateX(48%)'}],
      duration,delay,'cubic-bezier(.28,.08,.33,1)');
    play(q('.crest'), [
      {opacity:.4,transform:'translateY(12px) scale(.94)'},
      {opacity:1,transform:'none',offset:.15},{opacity:1,transform:'none',offset:.79},
      {opacity:.7,transform:'scale(1.045)'}
    ],duration,delay,'linear');
    if (id === 'gpt') {
      play(q('.winter-map'), [{transform:'scale(.90) rotate(-5deg)'},{transform:'scale(1.02) rotate(2deg)'}],duration,delay);
      play(q('.trace'), [{strokeDashoffset:1},{strokeDashoffset:0}],360,delay);
      play(q('.orbit-tail'), [{strokeDashoffset:1.15},{strokeDashoffset:0}],duration,delay,'linear');
    } else if (id === 'claude') {
      play(q('.solar-disc'), [{transform:'rotate(-10deg)'},{transform:'rotate(9deg)'}],duration,delay,'linear');
      play(q('.corona'), [{transform:'scale(.87) rotate(7deg)'},{transform:'scale(1.03) rotate(-8deg)'}],duration,delay);
    } else {
      play(q('.raster'),[{transform:'translateY(-48vh)'},{transform:'translateY(55vh)'}],duration,delay,'linear');
      tubeLine.querySelectorAll('i').forEach((el,i) => play(el,
        [{opacity:.47,transform:'translateY(-5px)'},{opacity:1,transform:'none'}],145,delay+i*18));
    }
    const lab = id === 'kurisu';
    const sparks = q('.sparks');
    for (let i=0; i<42; i++) {
      const dot = document.createElement('i');
      const angle = i*2.39996;
      const x = lab ? (i%2 ? 1:-1)*(26+i%24) : Math.cos(angle)*(34+i%6*6);
      const y = Math.sin(angle)*(32+i%4*10);
      const at = n => lab ? 'translate('+x+'vw,'+(y+n*18-12)+'vh)' :
        'translate('+x*n+'vw,'+y*n+'vh) rotate('+(angle+1.57)+'rad)';
      if (lab && i%3===0) dot.textContent = ['0.571024','1.130205','0.409431'][i/3%3];
      sparks.append(dot);
      play(dot,[{opacity:0,transform:at(.57)},{opacity:.84,offset:.3},{opacity:.52,offset:.72},{opacity:0,transform:at(1.04)}],
        990,delay+i%7*31,'linear');
    }
    document.querySelectorAll('.scene-plate,.studio-backdrop').forEach(el => {
      if (!el.getClientRects().length) return;
      const layer = el.cloneNode(false);
      layer.removeAttribute('id');
      layer.setAttribute('aria-hidden','true');
      const css = getComputedStyle(el);
      layer.style.backgroundImage = css.backgroundImage;
      layer.style.backgroundPosition = css.backgroundPosition;
      el.after(layer);
      outgoing.push(layer);
      play(layer,[{opacity:1},{opacity:0}],420,delay+215);
      play(el,[{transform:'scale(1.04)'},{transform:'none'}],760,delay+410);
    });
    document.querySelectorAll('.cover-kicker,.cover-title,.cover-lead,.scene-detail').forEach((el,i) =>
      play(el,[{opacity:0,transform:'translateY(10px)'},{opacity:1,transform:'none'}],410,delay+440+i*62));
    return delay;
  }
  function reveal() {
    const frame = q('#live2d-frame');
    if (!frame?.animate) return;
    if (still()) {
      frame.animate([{opacity:.78},{opacity:1}],{duration:140});
    } else if (main) {
      play(frame,[{opacity:0,transform:'scale(.98)'},{opacity:1,transform:'none'}],
        580,Math.max(0,revealAt-(main.currentTime || 0)));
    }
  }
  const stopIfStill = () => { if (still() && main) reset(); };
  reduced.addEventListener('change',stopIfStill);
  new MutationObserver(stopIfStill).observe(root,{attributes:true,attributeFilter:['class']});
  window.EchoScene = { set, pulse, transition, reveal };

})();
