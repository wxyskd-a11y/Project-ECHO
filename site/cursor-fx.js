/* ==========================================================================
   Project ECHO — Luxury Theme-Adaptive Cursor FX Controller
   - Fine-pointer desktop only (no touch interference)
   - Same-origin Live2D iframe coordinate bridge (zero click/drag blocking)
   - Clamped magnetic focal controls (<= 0.24 pull, max 7px, crisp release)
   - Card/panel radial spotlight + 24-particle GPU object pool
   - Automatic RAF idle sleep after 1200ms of inactivity (0% idle CPU)
   - Respects prefers-reduced-motion, html.sky-still, and text input focus
   ========================================================================== */
(() => {
  'use strict';

  const root = document.documentElement;
  const finePointer = window.matchMedia('(hover: hover) and (pointer: fine)');
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

  const MAGNETIC_SELECTOR = '.cover-actions .btn-primary, .spotlight-enter, .spotlight-tab';
  const SPOTLIGHT_SELECTOR = '.companion-card, .disclosure-item, .stage-rail, .focus-card';
  const INTERACTIVE_SELECTOR = 'a, button, summary, [role="button"], .companion-card, .stage-pill, .mood-pill, .rail-tab, .spotlight-tab, .prompt-chip';
  const TEXT_SELECTOR = 'input, textarea, select, [contenteditable="true"]';

  const MAX_SPARKS = 24;
  const MAX_RIPPLES = 4;
  const IDLE_SLEEP_MS = 1200;

  // Build isolated fixed overlay container
  const layer = document.createElement('div');
  layer.id = 'echo-cursor-fx';
  layer.setAttribute('aria-hidden', 'true');
  layer.dataset.state = 'idle';

  const auraEl = document.createElement('div');
  auraEl.className = 'cfx-aura';
  const ringEl = document.createElement('div');
  ringEl.className = 'cfx-ring';
  const coreEl = document.createElement('div');
  coreEl.className = 'cfx-core';
  const particleHost = document.createElement('div');
  particleHost.className = 'cfx-particles';

  layer.append(auraEl, ringEl, coreEl, particleHost);
  document.body.appendChild(layer);

  // Pre-allocated GPU particle & ripple pools (zero GC churn)
  const sparkPool = Array.from({ length: MAX_SPARKS }, (_, idx) => {
    const el = document.createElement('i');
    el.className = idx % 2 === 0 ? 'cfx-spark' : 'cfx-spark is-alt';
    particleHost.appendChild(el);
    return { el, active: false, x: 0, y: 0, vx: 0, vy: 0, age: 0, life: 0.45, scale: 1, rot: 0, vrot: 0 };
  });

  const ripplePool = Array.from({ length: MAX_RIPPLES }, () => {
    const el = document.createElement('span');
    el.className = 'cfx-ripple';
    particleHost.appendChild(el);
    return { el, active: false, x: 0, y: 0, age: 0, life: 0.52 };
  });

  let sparkCursor = 0;
  let rippleCursor = 0;

  // Pointer physics state
  let touchDisabled = false;
  let pointerVisible = false;
  let targetX = -200, targetY = -200;
  let ringX = -200, ringY = -200;
  let auraX = -200, auraY = -200;
  let lastTrailX = -200, lastTrailY = -200;
  let ringScale = 1, targetRingScale = 1;
  let ringSpin = 0;
  let pressed = false;
  let lastActivityAt = 0;
  let rafId = 0;
  let lastFrameAt = 0;

  let activeMagnetic = null;
  let activeSpot = null;
  const boundIframeEls = new WeakSet();
  const boundIframeDocs = new WeakSet();

  function currentTheme() {
    const t = root.dataset.theme;
    return (t === 'crimson' || t === 'snowbound') ? t : 'warm';
  }

  function isActive() {
    return finePointer.matches &&
      !touchDisabled &&
      !reducedMotion.matches &&
      !root.classList.contains('sky-still');
  }

  function isTextFocused() {
    const ae = document.activeElement;
    return !!(ae && ae.matches && ae.matches(TEXT_SELECTOR));
  }

  function setCursorState(nextState) {
    if (layer.dataset.state !== nextState) {
      layer.dataset.state = nextState;
    }
    if (nextState === 'interactive') targetRingScale = pressed ? 0.92 : 1.32;
    else if (nextState === 'stage') targetRingScale = pressed ? 0.88 : 1.12;
    else if (nextState === 'text') targetRingScale = 0.65;
    else targetRingScale = pressed ? 0.84 : 1.0;
  }

  function releaseMagnetic() {
    if (!activeMagnetic) return;
    activeMagnetic.classList.remove('is-pulling');
    activeMagnetic.style.transform = '';
    activeMagnetic = null;
  }

  function releaseSpot() {
    if (!activeSpot) return;
    activeSpot.classList.remove('is-spot-hot');
    activeSpot = null;
  }

  function clearPools() {
    for (const s of sparkPool) {
      s.active = false;
      s.el.style.opacity = '0';
    }
    for (const r of ripplePool) {
      r.active = false;
      r.el.style.opacity = '0';
    }
  }

  function sleepLoop() {
    if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
    }
  }

  function shutdownFx() {
    sleepLoop();
    pointerVisible = false;
    pressed = false;
    layer.classList.remove('is-enabled', 'is-visible');
    releaseMagnetic();
    releaseSpot();
    clearPools();
  }

  function syncAvailability() {
    if (!isActive()) {
      shutdownFx();
      return false;
    }
    layer.classList.add('is-enabled');
    return true;
  }

  function wakeLoop() {
    if (!syncAvailability()) return;
    lastActivityAt = performance.now();
    if (!rafId) {
      lastFrameAt = lastActivityAt;
      rafId = requestAnimationFrame(tick);
    }
  }

  function spawnSpark(x, y, vx, vy, life, scale) {
    const p = sparkPool[sparkCursor++ % MAX_SPARKS];
    p.active = true;
    p.x = x;
    p.y = y;
    p.vx = vx;
    p.vy = vy;
    p.age = 0;
    p.life = life;
    p.scale = scale;
    p.rot = Math.random() * 180;
    p.vrot = (Math.random() - 0.5) * 180;
  }

  function spawnBurst(x, y, count = 6) {
    if (!syncAvailability()) return;
    const theme = currentTheme();
    const rip = ripplePool[rippleCursor++ % MAX_RIPPLES];
    rip.active = true;
    rip.x = x;
    rip.y = y;
    rip.age = 0;
    rip.life = theme === 'crimson' ? 0.42 : 0.54;

    const n = Math.min(count, 8);
    for (let i = 0; i < n; ++i) {
      const a = (Math.PI * 2 * i) / n + (Math.random() - 0.5) * 0.45;
      const spd = (theme === 'snowbound' ? 58 : 48) + Math.random() * 44;
      spawnSpark(
        x + Math.cos(a) * 4,
        y + Math.sin(a) * 4,
        Math.cos(a) * spd,
        Math.sin(a) * spd - (theme === 'snowbound' ? 12 : 6),
        0.42 + Math.random() * 0.24,
        0.78 + Math.random() * 0.52
      );
    }
    wakeLoop();
  }

  function updateMagnetic(el, clientX, clientY) {
    if (activeMagnetic && activeMagnetic !== el) releaseMagnetic();
    if (!el) return;
    const r = el.getBoundingClientRect();
    if (!r.width || !r.height) return;
    // Clamp pull <= 0.24 and max 7px so control never drifts out of its hit box (ui-ux-pro-max)
    const rawDx = (clientX - (r.left + r.width * 0.5)) * 0.22;
    const rawDy = (clientY - (r.top + r.height * 0.5)) * 0.22;
    const dx = Math.max(-7, Math.min(7, rawDx));
    const dy = Math.max(-5, Math.min(5, rawDy));
    activeMagnetic = el;
    el.classList.add('cfx-magnetic', 'is-pulling');
    el.style.transform = `translate3d(${dx.toFixed(2)}px, ${dy.toFixed(2)}px, 0)`;
  }

  function updateSpotSurface(el, clientX, clientY) {
    if (activeSpot && activeSpot !== el) releaseSpot();
    if (!el) return;
    const r = el.getBoundingClientRect();
    el.classList.add('cfx-spot-surface', 'is-spot-hot');
    el.style.setProperty('--cfx-x', `${(clientX - r.left).toFixed(1)}px`);
    el.style.setProperty('--cfx-y', `${(clientY - r.top).toFixed(1)}px`);
    activeSpot = el;
  }

  function handlePointerPosition(clientX, clientY, targetEl, fromStage = false) {
    if (!syncAvailability()) return;
    if (!pointerVisible) {
      ringX = auraX = lastTrailX = clientX;
      ringY = auraY = lastTrailY = clientY;
      pointerVisible = true;
      layer.classList.add('is-visible');
    }
    targetX = clientX;
    targetY = clientY;

    // Subtle trail sparks when moving briskly
    const dist = Math.hypot(clientX - lastTrailX, clientY - lastTrailY);
    if (dist > 34) {
      const theme = currentTheme();
      const angle = Math.atan2(clientY - lastTrailY, clientX - lastTrailX) + Math.PI;
      const spread = (Math.random() - 0.5) * 0.9;
      spawnSpark(
        clientX,
        clientY,
        Math.cos(angle + spread) * (16 + Math.random() * 14),
        Math.sin(angle + spread) * (16 + Math.random() * 14) + (theme === 'snowbound' ? 10 : -8),
        0.38 + Math.random() * 0.18,
        theme === 'snowbound' ? 0.72 : 0.62
      );
      lastTrailX = clientX;
      lastTrailY = clientY;
    }

    if (fromStage) {
      releaseMagnetic();
      releaseSpot();
      setCursorState('stage');
    } else if (isTextFocused() || (targetEl && targetEl.closest && targetEl.closest(TEXT_SELECTOR))) {
      releaseMagnetic();
      releaseSpot();
      setCursorState('text');
    } else {
      const magEl = targetEl && targetEl.closest ? targetEl.closest(MAGNETIC_SELECTOR) : null;
      const spotEl = targetEl && targetEl.closest ? targetEl.closest(SPOTLIGHT_SELECTOR) : null;
      const hitInteractive = !!(magEl || (targetEl && targetEl.closest && targetEl.closest(INTERACTIVE_SELECTOR)));
      updateMagnetic(magEl, clientX, clientY);
      updateSpotSurface(spotEl, clientX, clientY);
      setCursorState(hitInteractive ? 'interactive' : 'idle');
    }
    wakeLoop();
  }

  function tick(now) {
    rafId = 0;
    if (!isActive()) {
      shutdownFx();
      return;
    }
    const dt = Math.min(0.05, Math.max(0.004, (now - lastFrameAt) / 1000));
    lastFrameAt = now;

    // Frame-rate independent spring-like smoothing
    const kRing = 1 - Math.exp(-18 * dt);
    const kAura = 1 - Math.exp(-8.5 * dt);
    const kScale = 1 - Math.exp(-14 * dt);

    ringX += (targetX - ringX) * kRing;
    ringY += (targetY - ringY) * kRing;
    auraX += (targetX - auraX) * kAura;
    auraY += (targetY - auraY) * kAura;
    ringScale += (targetRingScale - ringScale) * kScale;

    const theme = currentTheme();
    if (theme === 'snowbound') {
      ringSpin = (ringSpin + dt * 24) % 360;
    } else if (theme === 'warm') {
      ringSpin = (ringSpin + dt * 14) % 360;
    } else {
      ringSpin = 0;
    }

    const baseRot = theme === 'snowbound' ? 45 + Math.sin(ringSpin * Math.PI / 180) * 10
      : (theme === 'warm' ? ringSpin : (layer.dataset.state === 'interactive' ? 45 : 0));

    coreEl.style.transform = `translate3d(${targetX.toFixed(1)}px, ${targetY.toFixed(1)}px, 0) scale(${pressed ? 0.72 : 1})`;
    ringEl.style.transform = `translate3d(${ringX.toFixed(1)}px, ${ringY.toFixed(1)}px, 0) rotate(${baseRot.toFixed(1)}deg) scale(${ringScale.toFixed(3)})`;
    auraEl.style.transform = `translate3d(${auraX.toFixed(1)}px, ${auraY.toFixed(1)}px, 0) scale(${(ringScale * 0.96).toFixed(3)})`;

    let anyParticles = false;
    for (const p of sparkPool) {
      if (!p.active) continue;
      p.age += dt;
      if (p.age >= p.life) {
        p.active = false;
        p.el.style.opacity = '0';
        continue;
      }
      anyParticles = true;
      const u = p.age / p.life;
      const drag = Math.exp(-2.8 * dt);
      p.vx *= drag;
      p.vy *= drag;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.rot += p.vrot * dt;
      const alpha = Math.sin(Math.PI * Math.min(1, u)) * (1 - u * 0.35);
      const sc = p.scale * (1 - u * 0.45);
      p.el.style.opacity = alpha.toFixed(3);
      p.el.style.transform = `translate3d(${p.x.toFixed(1)}px, ${p.y.toFixed(1)}px, 0) rotate(${p.rot.toFixed(1)}deg) scale(${sc.toFixed(3)})`;
    }

    for (const r of ripplePool) {
      if (!r.active) continue;
      r.age += dt;
      if (r.age >= r.life) {
        r.active = false;
        r.el.style.opacity = '0';
        continue;
      }
      anyParticles = true;
      const u = r.age / r.life;
      const easeOut = 1 - Math.pow(1 - u, 3);
      const sc = 0.25 + easeOut * 1.45;
      const alpha = (1 - u) * 0.85;
      const rot = theme === 'snowbound' ? 45 : 0;
      r.el.style.opacity = alpha.toFixed(3);
      r.el.style.transform = `translate3d(${r.x.toFixed(1)}px, ${r.y.toFixed(1)}px, 0) rotate(${rot}deg) scale(${sc.toFixed(3)})`;
    }

    const settled = Math.hypot(targetX - ringX, targetY - ringY) < 0.25 &&
      Math.hypot(targetX - auraX, targetY - auraY) < 0.35 &&
      Math.abs(targetRingScale - ringScale) < 0.005;

    // Sleep RAF automatically after IDLE_SLEEP_MS with zero active particles (0% idle CPU!)
    if (!anyParticles && settled && (now - lastActivityAt) >= IDLE_SLEEP_MS) {
      return;
    }
    rafId = requestAnimationFrame(tick);
  }

  // Same-origin Live2D iframe coordinate bridge (keyed by contentDocument so iframe reloads always re-bind!)
  function attachIframeBridge(iframe) {
    if (!iframe) return;
    const bindDoc = () => {
      try {
        const doc = iframe.contentDocument;
        if (!doc || boundIframeDocs.has(doc)) return;
        boundIframeDocs.add(doc);
        doc.addEventListener('pointermove', (e) => {
          if (e.pointerType === 'touch') {
            touchDisabled = true;
            shutdownFx();
            return;
          }
          const rect = iframe.getBoundingClientRect();
          handlePointerPosition(rect.left + e.clientX, rect.top + e.clientY, null, true);
        }, { passive: true });
        doc.addEventListener('pointerdown', (e) => {
          if (e.pointerType === 'touch') return;
          pressed = true;
          const rect = iframe.getBoundingClientRect();
          const gx = rect.left + e.clientX;
          const gy = rect.top + e.clientY;
          handlePointerPosition(gx, gy, null, true);
          spawnBurst(gx, gy, 6);
        }, { passive: true });
        doc.addEventListener('pointerup', () => {
          pressed = false;
          setCursorState(layer.dataset.state);
          wakeLoop();
        }, { passive: true });
      } catch (_) {
        // Ignore cross-origin iframes safely
      }
    };
    if (!boundIframeEls.has(iframe)) {
      boundIframeEls.add(iframe);
      iframe.addEventListener('load', bindDoc);
    }
    bindDoc();
  }

  // Main document listeners (passive, zero blocking)
  window.addEventListener('pointermove', (e) => {
    if (e.pointerType === 'touch') {
      touchDisabled = true;
      shutdownFx();
      return;
    }
    handlePointerPosition(e.clientX, e.clientY, e.target, false);
  }, { passive: true });

  window.addEventListener('pointerdown', (e) => {
    if (e.pointerType === 'touch') {
      touchDisabled = true;
      shutdownFx();
      return;
    }
    pressed = true;
    handlePointerPosition(e.clientX, e.clientY, e.target, false);
    if (layer.dataset.state !== 'text') {
      spawnBurst(e.clientX, e.clientY, 6);
    }
  }, { passive: true });

  window.addEventListener('pointerup', () => {
    pressed = false;
    setCursorState(layer.dataset.state);
    wakeLoop();
  }, { passive: true });

  window.addEventListener('touchstart', () => {
    touchDisabled = true;
    shutdownFx();
  }, { passive: true });

  document.addEventListener('pointerleave', () => {
    pointerVisible = false;
    pressed = false;
    layer.classList.remove('is-visible');
    releaseMagnetic();
    releaseSpot();
  });

  window.addEventListener('blur', () => {
    pointerVisible = false;
    pressed = false;
    layer.classList.remove('is-visible');
    releaseMagnetic();
    releaseSpot();
    sleepLoop();
  });

  document.addEventListener('focusin', (e) => {
    if (e.target && e.target.matches && e.target.matches(TEXT_SELECTOR)) {
      releaseMagnetic();
      setCursorState('text');
      wakeLoop();
    }
  });

  document.addEventListener('focusout', () => {
    if (layer.dataset.state === 'text') {
      setCursorState('idle');
      wakeLoop();
    }
  });

  // React instantly to theme switches, sky-still toggle, and OS reduced-motion
  new MutationObserver(() => {
    if (!syncAvailability()) return;
    if (pointerVisible) wakeLoop();
  }).observe(root, { attributes: true, attributeFilter: ['class', 'data-theme'] });

  if (reducedMotion.addEventListener) {
    reducedMotion.addEventListener('change', syncAvailability);
  }
  if (finePointer.addEventListener) {
    finePointer.addEventListener('change', syncAvailability);
  }

  // Pre-tag spotlight surfaces and attach to Live2D iframe (and watch if re-inserted)
  document.querySelectorAll(SPOTLIGHT_SELECTOR).forEach((el) => el.classList.add('cfx-spot-surface'));
  document.querySelectorAll(MAGNETIC_SELECTOR).forEach((el) => el.classList.add('cfx-magnetic'));

  const live2dFrame = document.getElementById('live2d-frame');
  if (live2dFrame) attachIframeBridge(live2dFrame);
  new MutationObserver(() => {
    const f = document.getElementById('live2d-frame');
    if (f) attachIframeBridge(f);
  }).observe(document.body, { childList: true, subtree: true });

  syncAvailability();

  // Deterministic inspection / showcase API
  window.EchoCursorFx = {
    setVirtualPointer(x, y, opts = {}) {
      if (opts.forceDesktop) touchDisabled = false;
      const el = opts.fromStage ? null : document.elementFromPoint(x, y);
      handlePointerPosition(x, y, el, !!opts.fromStage);
      if (opts.snap) {
        ringX = auraX = x;
        ringY = auraY = y;
        ringScale = targetRingScale;
        tick(performance.now() + 16);
      }
      if (opts.click) spawnBurst(x, y, opts.sparks || 6);
    },
    burst(x, y, count = 6) {
      spawnBurst(x, y, count);
    },
    step(ms = 16.67) {
      if (!isActive()) return;
      sleepLoop();
      const base = lastFrameAt || performance.now();
      const next = base + ms;
      lastActivityAt = next;
      tick(next);
    },
    getState() {
      return {
        enabled: isActive(),
        visible: pointerVisible,
        theme: currentTheme(),
        state: layer.dataset.state,
        rafActive: rafId !== 0,
        activeSparks: sparkPool.filter((p) => p.active).length,
        activeRipples: ripplePool.filter((r) => r.active).length,
        magneticActive: !!activeMagnetic,
        spotlightActive: !!activeSpot
      };
    }
  };
})();
