(() => {
  'use strict';

  const prefersReducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* -------------------------------------------------------------
     1. Authentic Persona Lines & Mood Profiles (from personas.json)
     ------------------------------------------------------------- */
  const PERSONA = {
    welcome: '今天想先完成哪件小事？选好时间，剩下的交给我。',
    greeting: '你好，我是 Claude。要不要一起把今天最难的事拆成几个小步骤？',
    rest: '先把手里的事情放一放，喝口水，看看窗外吧。',
    study: '拿一组小数据，先猜第三轮循环后 i 和 sum 各是多少，再逐行验证。',
    focus: (m) => `接下来的 ${m} 分钟只做这一件事。时间到了我会提醒你。`,
    finish: '这段专注结束了。记下一件刚刚做完的事，再起身活动一下吧。'
  };

  const MOODS = {
    silent: {
      glow: 0.52,
      dustSpeed: 0.25,
      breatheDuration: '7.4s',
      breatheLift: '-2px',
      whispers: [
        '我会保持安静，需要时叫我就好。',
        '灯还亮着，你先忙手头的事。',
        '免打扰模式下只会在倒计时到点时提醒你。'
      ]
    },
    gentle: {
      glow: 0.95,
      dustSpeed: 0.65,
      breatheDuration: '5.2s',
      breatheLift: '-4px',
      whispers: [
        '今天想先完成哪件小事？',
        '慢慢来，一次只推进一小步就很好。',
        '记得偶尔抬头看看窗外、喝口温水。'
      ]
    },
    active: {
      glow: 1.25,
      dustSpeed: 1.2,
      breatheDuration: '3.6s',
      breatheLift: '-6px',
      whispers: [
        '状态不错！要不要现在开一轮 25 分钟专注？',
        '我在呢，有新想法随时丢进暮色电台。',
        '把最卡壳的那一步挑出来，我们一起拆掉它。'
      ]
    }
  };

  let activeMood = 'gentle';
  let whisperTimer = null;

  /* -------------------------------------------------------------
     2. Frequency Dial Tick Marks Around the Signature Arch
     ------------------------------------------------------------- */
  function renderArchDial() {
    const svg = document.getElementById('arch-dial');
    if (!svg) return;
    const ns = 'http://www.w3.org/2000/svg';
    const cx = 180;
    const cy = 180;
    const rInner = 164;
    const total = 72;

    for (let i = 0; i <= total; i++) {
      const ratio = i / total;
      const angle = Math.PI + ratio * Math.PI; // 180deg -> 360deg top semicircle
      const isMajor = i % 6 === 0;
      const isMid = i % 3 === 0;
      const len = isMajor ? 12 : isMid ? 7.5 : 4.5;

      const x1 = cx + Math.cos(angle) * rInner;
      const y1 = cy + Math.sin(angle) * rInner;
      const x2 = cx + Math.cos(angle) * (rInner + len);
      const y2 = cy + Math.sin(angle) * (rInner + len);

      const line = document.createElementNS(ns, 'line');
      line.setAttribute('x1', x1.toFixed(1));
      line.setAttribute('y1', y1.toFixed(1));
      line.setAttribute('x2', x2.toFixed(1));
      line.setAttribute('y2', y2.toFixed(1));
      line.setAttribute('stroke', isMajor ? '#E9A466' : '#A9845E');
      line.setAttribute('stroke-opacity', isMajor ? '0.68' : isMid ? '0.42' : '0.26');
      line.setAttribute('stroke-width', isMajor ? '1.3' : '0.95');
      svg.appendChild(line);
    }
  }

  /* -------------------------------------------------------------
     3. Warm Gold Ambient Dust Canvas (暖金浮尘)
     ------------------------------------------------------------- */
  function initDustCanvas() {
    const canvas = document.getElementById('dust-canvas');
    if (!canvas || prefersReducedMotion) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    let width = 0;
    let height = 0;
    const particles = [];
    const COUNT = 54;

    function resize() {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      width = window.innerWidth;
      height = window.innerHeight;
      canvas.width = Math.floor(width * dpr);
      canvas.height = Math.floor(height * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    }

    function spawn(randomY) {
      return {
        x: Math.random() * width,
        y: randomY ? Math.random() * height : height + 10,
        r: 0.7 + Math.random() * 2.1,
        vx: (Math.random() - 0.5) * 0.22,
        vy: -(0.12 + Math.random() * 0.34),
        phase: Math.random() * Math.PI * 2,
        alpha: 0.16 + Math.random() * 0.48
      };
    }

    resize();
    for (let i = 0; i < COUNT; i++) particles.push(spawn(true));
    window.addEventListener('resize', resize);

    let t = 0;
    function frame() {
      t += 0.016;
      ctx.clearRect(0, 0, width, height);
      const speed = MOODS[activeMood].dustSpeed;
      const glowFactor = MOODS[activeMood].glow;

      for (const p of particles) {
        p.x += (p.vx + Math.sin(t + p.phase) * 0.14) * speed;
        p.y += p.vy * speed;

        if (p.y < -12 || p.x < -20 || p.x > width + 20) {
          Object.assign(p, spawn(false));
        }

        const twinkle = 0.55 + 0.45 * Math.sin(t * 1.4 + p.phase);
        const a = Math.min(0.85, p.alpha * twinkle * glowFactor);

        const grad = ctx.createRadialGradient(p.x, p.y, 0, p.x, p.y, p.r * 3.4);
        grad.addColorStop(0, `rgba(255, 214, 152, ${a.toFixed(3)})`);
        grad.addColorStop(0.5, `rgba(233, 164, 102, ${(a * 0.45).toFixed(3)})`);
        grad.addColorStop(1, 'rgba(233, 164, 102, 0)');

        ctx.fillStyle = grad;
        ctx.beginPath();
        ctx.arc(p.x, p.y, p.r * 3.4, 0, Math.PI * 2);
        ctx.fill();
      }
      requestAnimationFrame(frame);
    }

    requestAnimationFrame(frame);
  }

  /* -------------------------------------------------------------
     4. Mood Switcher, Live2D Web Stage & Hero Interaction
     ------------------------------------------------------------- */
  const live2dBridge = {
    frame: null,
    ready: false,
    mood: 'ready',
    emotion: 'smile',
    speakTimer: null,
    post(msg) {
      if (!this.ready || !this.frame || !this.frame.contentWindow) return;
      this.frame.contentWindow.postMessage(Object.assign({ source: 'echo-host' }, msg), '*');
    },
    syncState(extra) {
      const next = Object.assign(
        {
          mode: activeMood,
          mood: this.mood,
          emotion: this.mood === 'focus' ? 'focus' : this.emotion,
          reducedMotion: prefersReducedMotion
        },
        extra || {}
      );
      this.post({ type: 'setState', state: next });
    },
    reactReply(text) {
      if (!this.ready) return;
      let emo = 'smile';
      if (/害羞|不好意思|摸头|夸|喜欢|谢谢/.test(text)) emo = 'shy';
      else if (/辛苦|累|休息|喝口水/.test(text)) emo = 'sad';
      else if (/开心|太棒|完成|已记住|已加入/.test(text)) emo = 'happy';
      else if (this.mood === 'focus') emo = 'focus';
      this.emotion = emo;
      this.syncState({ speaking: true, emotion: emo });
      clearTimeout(this.speakTimer);
      const duration = Math.min(2800, Math.max(950, text.length * 48));
      this.speakTimer = setTimeout(() => this.syncState({ speaking: false }), duration);
    },
    setFocus(active) {
      this.mood = active ? 'focus' : 'ready';
      this.emotion = active ? 'focus' : 'smile';
      this.syncState();
    }
  };

  function showWhisper(text) {
    const el = document.getElementById('arch-whisper');
    if (!el) return;
    clearTimeout(whisperTimer);
    el.classList.remove('is-visible');
    whisperTimer = setTimeout(() => {
      el.textContent = text;
      el.classList.add('is-visible');
    }, 90);
  }

  function applyMood(moodKey, notify) {
    const profile = MOODS[moodKey];
    if (!profile) return;
    activeMood = moodKey;
    document.documentElement.style.setProperty('--arch-glow', String(profile.glow));
    document.documentElement.style.setProperty('--breathe-duration', profile.breatheDuration);
    document.documentElement.style.setProperty('--breathe-lift', profile.breatheLift);

    document.querySelectorAll('.mood-pill').forEach((btn) => {
      btn.classList.toggle('is-active', btn.dataset.mood === moodKey);
    });

    live2dBridge.syncState();
    if (notify) {
      showWhisper(profile.whispers[0]);
      if (live2dBridge.ready && moodKey === 'active') {
        live2dBridge.post({ type: 'play', action: 'joy' });
      }
    }
  }

  function initHeroInteraction() {
    const archFrame = document.getElementById('arch-frame');
    const iframe = document.getElementById('live2d-frame');
    const controls = document.getElementById('stage-controls');
    live2dBridge.frame = iframe;
    let whisperIdx = 0;

    const TAP_WHISPERS = {
      pet: ['被轻轻摸头了呢，安心继续手头的事吧。', '诶，这样摸头我会有点不好意思的……', '今天也很认真呀，我一直都在。'],
      wave: ['你好呀，欢迎来到暮色电台。'],
      heart: ['收到你的信号了，慢慢来就好。'],
      wink: ['眨眼——要不要来一轮 25 分钟轻专注？'],
      joy: ['状态很棒，今天一定能顺利收尾！'],
      shy: ['突然靠这么近，稍微有点害羞呢……']
    };

    function triggerBoop() {
      if (!archFrame || live2dBridge.ready) return;
      archFrame.classList.remove('is-boop');
      void archFrame.offsetWidth;
      archFrame.classList.add('is-boop');
      const list = MOODS[activeMood].whispers;
      whisperIdx = (whisperIdx + 1) % list.length;
      showWhisper(list[whisperIdx]);
    }

    if (archFrame) {
      archFrame.addEventListener('click', triggerBoop);
      archFrame.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          if (live2dBridge.ready) live2dBridge.post({ type: 'play', action: 'pet' });
          else triggerBoop();
        }
      });
    }

    document.querySelectorAll('.mood-pill').forEach((btn) => {
      btn.addEventListener('click', () => applyMood(btn.dataset.mood, true));
    });

    // Live2D iframe lifecycle & cross-frame controls
    if (iframe && window.location.protocol !== 'file:') {
      archFrame?.classList.add('is-live2d-loading');
      iframe.src = 'live2d/stage.html';

      window.addEventListener('message', (event) => {
        const msg = event.data;
        if (!msg || msg.source !== 'echo-live2d') return;
        if (msg.type === 'ready') {
          live2dBridge.ready = true;
          archFrame?.classList.remove('is-live2d-loading');
          archFrame?.classList.add('is-live2d-ready');
          if (controls) controls.hidden = false;
          live2dBridge.syncState();
        } else if (msg.type === 'stance' && msg.stance) {
          document.querySelectorAll('[data-stance]').forEach((b) => {
            b.classList.toggle('is-active', b.dataset.stance === msg.stance);
          });
        } else if (msg.type === 'tap') {
          const pool = TAP_WHISPERS[msg.action] || MOODS[activeMood].whispers;
          const idx = msg.action === 'pet'
            ? Math.min(pool.length - 1, Math.max(0, (msg.affection || 1) - 1))
            : (whisperIdx++ % pool.length);
          showWhisper(pool[idx]);
          if (msg.action === 'pet' || msg.action === 'shy') {
            live2dBridge.emotion = msg.action === 'shy' ? 'shy' : 'happy';
            live2dBridge.syncState();
          }
        } else if (msg.type === 'error') {
          archFrame?.classList.remove('is-live2d-loading');
        }
      });

      // Forward full-page cursor position to Live2D stage (rAF-throttled)
      let pointerRaf = 0;
      let latestPointer = null;
      window.addEventListener('pointermove', (e) => {
        if (!live2dBridge.ready || !archFrame || prefersReducedMotion) return;
        latestPointer = e;
        if (pointerRaf) return;
        pointerRaf = requestAnimationFrame(() => {
          pointerRaf = 0;
          if (!latestPointer) return;
          const rect = archFrame.getBoundingClientRect();
          const cx = rect.left + rect.width * 0.5;
          const cy = rect.top + rect.height * 0.24;
          const nx = Math.max(-1.2, Math.min(1.2, (latestPointer.clientX - cx) / Math.max(180, rect.width)));
          const ny = Math.max(-1.2, Math.min(1.2, (latestPointer.clientY - cy) / Math.max(180, rect.height * 0.85)));
          live2dBridge.post({ type: 'setPointer', x: nx, y: ny });
        });
      }, { passive: true });
    }

    document.querySelectorAll('[data-framing]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const key = btn.dataset.framing;
        document.querySelectorAll('[data-framing]').forEach((b) => b.classList.toggle('is-active', b === btn));
        live2dBridge.post({
          type: 'setFraming',
          full: key === 'full',
          medium: key === 'medium'
        });
      });
    });

    document.querySelectorAll('[data-stance]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const stance = btn.dataset.stance;
        document.querySelectorAll('[data-stance]').forEach((b) => b.classList.toggle('is-active', b === btn));
        live2dBridge.post({ type: 'setStance', stance });
      });
    });

    document.querySelectorAll('[data-action]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const action = btn.dataset.action;
        live2dBridge.post({ type: 'play', action });
        const pool = TAP_WHISPERS[action];
        if (pool && pool.length) showWhisper(pool[0]);
      });
    });

    applyMood('gentle', false);
  }

  /* -------------------------------------------------------------
     5. Twilight Radio Live Sandbox (Local Rules + Focus Timer)
     ------------------------------------------------------------- */
  function initRadioSandbox() {
    const now = new Date();
    const hour = now.getHours();
    const greetingEl = document.getElementById('time-greeting');
    const dateEl = document.getElementById('live-date');
    const weekdays = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];

    if (greetingEl) {
      if (hour < 6) greetingEl.textContent = '夜深了。';
      else if (hour < 11) greetingEl.textContent = '早上好。';
      else if (hour < 14) greetingEl.textContent = '中午好。';
      else if (hour < 18) greetingEl.textContent = '下午好。';
      else greetingEl.textContent = '晚上好。';
    }
    if (dateEl) {
      dateEl.textContent = `${now.getMonth() + 1} 月 ${now.getDate()} 日 · ${weekdays[now.getDay()]}`;
    }

    // View tabs (Sandbox vs Real Screenshot)
    document.querySelectorAll('.view-tab').forEach((tab) => {
      tab.addEventListener('click', () => {
        const target = tab.dataset.tab;
        document.querySelectorAll('.view-tab').forEach((t) => {
          const active = t === tab;
          t.classList.toggle('is-active', active);
          t.setAttribute('aria-selected', String(active));
        });
        document.getElementById('panel-sandbox')?.classList.toggle('is-active', target === 'sandbox');
        document.getElementById('panel-screenshot')?.classList.toggle('is-active', target === 'screenshot');
      });
    });

    // Focus timer state
    const displayEl = document.getElementById('timer-display');
    const badgeEl = document.getElementById('timer-badge');
    const progressEl = document.getElementById('timer-progress');
    const toggleBtn = document.getElementById('timer-toggle');
    const resetBtn = document.getElementById('timer-reset');
    const lessBtn = document.getElementById('timer-less');
    const moreBtn = document.getElementById('timer-more');
    const taskLabelEl = document.getElementById('focus-task-label');

    let durationMin = 25;
    let totalSec = durationMin * 60;
    let remainSec = totalSec;
    let timerState = 'idle'; // idle | running | paused
    let intervalId = null;
    let activePlanEl = null;

    function formatClock(sec) {
      const m = Math.floor(sec / 60);
      const s = sec % 60;
      return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
    }

    function syncTimerUI() {
      if (displayEl) displayEl.textContent = formatClock(remainSec);
      const pct = totalSec > 0 ? ((totalSec - remainSec) / totalSec) * 100 : 0;
      if (progressEl) progressEl.style.width = `${Math.max(0, Math.min(100, pct))}%`;

      if (badgeEl) {
        badgeEl.classList.remove('is-running', 'is-paused');
        if (timerState === 'running') {
          badgeEl.textContent = '专注中';
          badgeEl.classList.add('is-running');
        } else if (timerState === 'paused') {
          badgeEl.textContent = '已暂停';
          badgeEl.classList.add('is-paused');
        } else {
          badgeEl.textContent = '待机';
        }
      }

      if (toggleBtn) {
        toggleBtn.textContent =
          timerState === 'running' ? '暂停' : timerState === 'paused' ? '继续专注' : '开始专注';
      }
    }

    function stopInterval() {
      if (intervalId !== null) {
        clearInterval(intervalId);
        intervalId = null;
      }
    }

    function finishTimer() {
      stopInterval();
      timerState = 'idle';
      remainSec = durationMin * 60;
      totalSec = remainSec;
      if (activePlanEl) {
        activePlanEl.classList.add('is-done');
        activePlanEl = null;
      }
      if (taskLabelEl) taskLabelEl.textContent = '专注计时';
      live2dBridge.setFocus(false);
      syncTimerUI();
      appendMessage('claude', PERSONA.finish);
    }

    function startTimer(minutes, label, planItemEl) {
      stopInterval();
      if (typeof minutes === 'number' && minutes >= 1 && minutes <= 180) {
        durationMin = minutes;
        totalSec = durationMin * 60;
        remainSec = totalSec;
      } else if (timerState === 'idle') {
        totalSec = durationMin * 60;
        remainSec = totalSec;
      }

      activePlanEl = planItemEl || activePlanEl;
      if (taskLabelEl) {
        taskLabelEl.textContent = label ? `专注 · ${label}` : '专注计时';
      }

      timerState = 'running';
      live2dBridge.setFocus(true);
      syncTimerUI();
      intervalId = setInterval(() => {
        remainSec -= 1;
        if (remainSec <= 0) {
          remainSec = 0;
          syncTimerUI();
          finishTimer();
          return;
        }
        syncTimerUI();
      }, 1000);
    }

    function cancelTimer(silent) {
      stopInterval();
      timerState = 'idle';
      totalSec = durationMin * 60;
      remainSec = totalSec;
      activePlanEl = null;
      if (taskLabelEl) taskLabelEl.textContent = '专注计时';
      live2dBridge.setFocus(false);
      syncTimerUI();
      if (!silent) {
        appendMessage('claude', '已结束这次专注计时。随时调整好时长再重新开始。');
      }
    }

    toggleBtn?.addEventListener('click', () => {
      if (timerState === 'running') {
        stopInterval();
        timerState = 'paused';
        syncTimerUI();
      } else if (timerState === 'paused') {
        startTimer();
      } else {
        startTimer(durationMin);
        appendMessage('claude', PERSONA.focus(durationMin));
      }
    });

    resetBtn?.addEventListener('click', () => cancelTimer(timerState === 'idle'));

    lessBtn?.addEventListener('click', () => {
      if (timerState !== 'idle') return;
      durationMin = Math.max(5, durationMin - 5);
      totalSec = durationMin * 60;
      remainSec = totalSec;
      syncTimerUI();
    });

    moreBtn?.addEventListener('click', () => {
      if (timerState !== 'idle') return;
      durationMin = Math.min(90, durationMin + 5);
      totalSec = durationMin * 60;
      remainSec = totalSec;
      syncTimerUI();
    });

    // Plan items binding
    const planList = document.getElementById('plan-list');
    function bindPlanPlayButton(li) {
      const btn = li.querySelector('.plan-play');
      if (!btn) return;
      btn.addEventListener('click', () => {
        const mins = Number(li.dataset.minutes) || 25;
        const title = li.dataset.title || '计划任务';
        li.classList.remove('is-done');
        startTimer(mins, title, li);
        appendMessage('claude', `已为你开启「${title}」专注（${mins} 分钟）。${PERSONA.focus(mins)}`);
      });
    }
    planList?.querySelectorAll('.plan-item').forEach(bindPlanPlayButton);

    // Chat log & local workflow rules (including M3 Memory preview)
    const chatLog = document.getElementById('chat-log');
    const chatForm = document.getElementById('chat-form');
    const chatInput = document.getElementById('chat-input');
    const demoMemories = [
      { tag: '学习', content: '正在循序渐进练习 C 语言循环与指针' }
    ];

    function appendMessage(role, text) {
      if (!chatLog) return;
      const box = document.createElement('div');
      box.className = `chat-msg ${role === 'user' ? 'is-user' : 'is-claude'}`;
      const label = document.createElement('small');
      label.textContent = role === 'user' ? '你' : 'Claude';
      const body = document.createElement('span');
      body.textContent = text;
      box.appendChild(label);
      box.appendChild(body);
      chatLog.appendChild(box);
      chatLog.scrollTop = chatLog.scrollHeight;
      if (role !== 'user') {
        live2dBridge.reactReply(text);
      }
    }

    function addPlanRow(timeStr, title, minutes) {
      if (!planList) return;
      const li = document.createElement('li');
      li.className = 'plan-item';
      li.dataset.minutes = String(minutes);
      li.dataset.title = title;

      const info = document.createElement('span');
      const em = document.createElement('em');
      em.className = 'plan-time';
      em.textContent = timeStr;
      info.appendChild(em);
      info.appendChild(document.createTextNode(`${title} · ${minutes}m`));

      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'plan-play';
      btn.textContent = `▶ ${minutes}m`;
      btn.setAttribute('aria-label', `开始「${title}」专注`);

      li.appendChild(info);
      li.appendChild(btn);
      planList.prepend(li);
      bindPlanPlayButton(li);
    }

    function handleUserInput(raw) {
      const text = raw.trim();
      if (!text) return;
      appendMessage('user', text);

      // 1. Cancel timer
      if (/^(取消|停止|结束)$/.test(text)) {
        cancelTimer(false);
        return;
      }

      // 2. Focus command: 专注 5 / 专注25分钟
      const focusMatch = text.match(/专注\s*(\d{1,3})/);
      if (focusMatch) {
        const mins = Math.max(1, Math.min(180, Number(focusMatch[1])));
        startTimer(mins, `自定义专注`);
        appendMessage('claude', PERSONA.focus(mins));
        return;
      }

      // 3. Plan command: 安排 20:30 复习循环 30分钟
      const planMatch = text.match(/安排\s*(\d{1,2}[:：]\d{2})\s+(.+?)(?:\s+(\d{1,3})\s*(?:分钟|min|m))?$/i);
      if (planMatch) {
        const timeStr = planMatch[1].replace('：', ':');
        const title = planMatch[2].trim();
        const mins = planMatch[3] ? Math.max(5, Math.min(180, Number(planMatch[3]))) : 25;
        addPlanRow(timeStr, title, mins);
        appendMessage('claude', `已加入今日计划：${timeStr} ${title}（${mins} 分钟）。点击右侧 ▶ 可以立刻进入专注。`);
        return;
      }

      // 3b. M3 Memory commands: 查看记忆 / 记住 / 删除记忆
      if (/^(?:查看|我的)?(?:长期)?记忆(?:列表)?[？?]?$/.test(text)) {
        if (!demoMemories.length) {
          appendMessage('claude', 'Claude 还没有保存长期记忆，试试输入「记住 #偏好 喜欢晚上 9 点后专注」。');
        } else {
          const lines = demoMemories.map((m, i) => `${i + 1}. ${m.tag ? `[${m.tag}] ` : ''}${m.content}`);
          appendMessage('claude', `Claude 的长期记忆（共 ${demoMemories.length} 条，按角色隔离）：\n${lines.join('\n')}`);
        }
        return;
      }

      const memDel = text.match(/^(?:删除|忘掉)记忆\s*(?:第)?\s*(\d{1,2})\s*(?:条|项)?$/);
      if (memDel) {
        const idx = Number(memDel[1]) - 1;
        if (idx >= 0 && idx < demoMemories.length) {
          const [removed] = demoMemories.splice(idx, 1);
          appendMessage('claude', `已从 Claude 的长期记忆中删除：「${removed.content}」。`);
        } else {
          appendMessage('claude', '没有找到对应序号的记忆，输入「查看记忆」可核对序号。');
        }
        return;
      }

      const memAdd = text.match(/^(?:请|帮我)?(?:记住|记一下|保存记忆)\s*[:：]?\s*(.+)$/);
      if (memAdd) {
        let body = memAdd[1].trim();
        let tag = '';
        const tagMatch = body.match(/^#([^\s#]{1,24})\s+(.+)$/);
        if (tagMatch) {
          tag = tagMatch[1];
          body = tagMatch[2].trim();
        }
        if (body) {
          demoMemories.unshift({ tag, content: body });
          appendMessage('claude', `已记住${tag ? ` [${tag}]` : ''}：「${body}」（网页预览仅留在本次页面，桌面端按角色隔离保存于本机）。`);
          return;
        }
      }

      // 4. Local persona replies
      if (/你好|嗨|hi|hello|在吗/i.test(text)) {
        appendMessage('claude', PERSONA.greeting);
        return;
      }
      if (/学|循环|代码|编程|复习|c语言/i.test(text)) {
        appendMessage('claude', PERSONA.study);
        return;
      }
      if (/休息|累|歇|困/i.test(text)) {
        appendMessage('claude', PERSONA.rest);
        return;
      }

      appendMessage(
        'claude',
        '这是网页端本地规则预览；下载 Windows 桌面版后，除全部离线指令外，还可在「模型设置」中接入任意 OpenAI 兼容接口开启 SSE 流式对话。'
      );
    }

    chatForm?.addEventListener('submit', (e) => {
      e.preventDefault();
      if (!chatInput) return;
      handleUserInput(chatInput.value);
      chatInput.value = '';
    });

    document.querySelectorAll('.prompt-chip').forEach((chip) => {
      chip.addEventListener('click', () => handleUserInput(chip.dataset.prompt || ''));
    });

    syncTimerUI();
  }

  /* -------------------------------------------------------------
     6. Copy Command Button & Active Nav Highlight
     ------------------------------------------------------------- */
  function initUtilities() {
    document.querySelectorAll('.copy-btn').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const text = btn.dataset.copy || '';
        try {
          await navigator.clipboard.writeText(text);
          const prev = btn.textContent;
          btn.textContent = '已复制';
          setTimeout(() => { btn.textContent = prev; }, 1800);
        } catch {
          btn.textContent = '请手动复制';
        }
      });
    });

    const navLinks = Array.from(document.querySelectorAll('.nav-links a'));
    const sections = navLinks
      .map((a) => document.querySelector(a.getAttribute('href')))
      .filter(Boolean);

    if ('IntersectionObserver' in window && sections.length) {
      const obs = new IntersectionObserver(
        (entries) => {
          for (const entry of entries) {
            if (!entry.isIntersecting) continue;
            navLinks.forEach((a) => {
              a.classList.toggle('is-active', a.getAttribute('href') === `#${entry.target.id}`);
            });
          }
        },
        { rootMargin: '-35% 0px -55% 0px' }
      );
      sections.forEach((s) => obs.observe(s));
    }
  }

  renderArchDial();
  initDustCanvas();
  initHeroInteraction();
  initRadioSandbox();
  initUtilities();
})();
