// Project ECHO — Little Blue Cloud (小蓝云) Independent Life System
// Implements all 11 autonomous & reactive states (0..10), Hug-Cloud snuggle mode,
// seeded deterministic replay, 2nd-order spring physics, and Minkowski face keep-out avoidance.
(function (root) {
  'use strict';

  const clamp = (x, lo, hi) => Math.min(hi, Math.max(lo, x));
  const lerp = (a, b, t) => a + (b - a) * t;
  const smooth = (x) => {
    const t = clamp(x, 0, 1);
    return t * t * (3 - 2 * t);
  };

  // Seeded Mulberry32 PRNG for reproducible 10-minute headless tests
  function makeRng(seed) {
    let a = (seed >>> 0) || 0x5EEDBEEF;
    return function next() {
      a |= 0;
      a = (a + 0x6D2B79F5) | 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  // Exact spec Section 5.2 Cloud State Enum (0..10)
  const STATES = {
    FLOAT: 0,
    ORBIT_HORN: 1,
    BLINK: 2,
    LOOK_POINTER: 3,
    DODGE: 4,
    HEAD_PERCH: 5,
    THINKING_ORBIT: 6,
    STORM: 7,
    SHY_SHIELD: 8,
    PILLOW: 9,
    HAPPY_HOP: 10
  };

  function dist2(ax, ay, bx, by) {
    const dx = ax - bx, dy = ay - by;
    return dx * dx + dy * dy;
  }

  // Elliptical keep-out test & tangent projection (zero face occlusion guarantee!)
  function isInsideEllipse(px, py, cx, cy, rx, ry) {
    const nx = (px - cx) / Math.max(rx, 1e-4);
    const ny = (py - cy) / Math.max(ry, 1e-4);
    return (nx * nx + ny * ny) < 1.0;
  }

  function projectOutsideEllipse(px, py, cx, cy, rx, ry, preferSide = 1) {
    const dx = px - cx;
    const dy = py - cy;
    const nx = dx / Math.max(rx, 1e-4);
    const ny = dy / Math.max(ry, 1e-4);
    const d = Math.hypot(nx, ny);
    if (d >= 1.0) return { x: px, y: py, pushed: false };
    if (d < 1e-4) {
      return { x: cx + preferSide * rx * 1.04, y: cy - ry * 0.15, pushed: true };
    }
    const scale = 1.02 / d;
    return { x: cx + dx * scale, y: cy + dy * scale, pushed: true };
  }

  // Segment vs Ellipse intersection test (swept path safety!)
  function segmentHitsEllipse(ax, ay, bx, by, cx, cy, rx, ry) {
    const sx = (ax - cx) / Math.max(rx, 1e-4), sy = (ay - cy) / Math.max(ry, 1e-4);
    const ex = (bx - cx) / Math.max(rx, 1e-4), ey = (by - cy) / Math.max(ry, 1e-4);
    const dx = ex - sx, dy = ey - sy;
    const len2 = dx * dx + dy * dy;
    let t = len2 > 1e-6 ? clamp(-(sx * dx + sy * dy) / len2, 0, 1) : 0;
    const px = sx + dx * t, py = sy + dy * t;
    return (px * px + py * py) < 0.995;
  }

  function createCloudEntity(opts) {
    const options = opts || {};
    const rng = makeRng(options.seed || 20261229);

    // Position & velocity in normalized viewport/stage coordinates (Y down, aspect-aware scaling via stageW/stageH)
    let px = 0.86, py = 0.22;
    let vx = 0, vy = 0;
    let tTotal = 0;

    // Primary behavior state & phase timer
    let mainState = STATES.FLOAT;
    let stateTime = 0;
    let stateData = {};

    // Parallel blink & gaze subsystems (states 2 & 3)
    let blinkTimer = 2.4 + rng() * 2.8;
    let blinkPhase = -1; // >= 0 while blinking
    let doubleBlinkQueued = false;
    let eyeOpen = 1.0;
    let lookX = 0, lookY = 0;
    let lookingAtPointer = false;
    let lastPointerMoveAt = -10;

    // Morph / visual channels
    let squash = 0;
    let storm = 0;
    let bolt = 0;
    let boltTimer = 0;
    let pillow = 0;
    let cover = 0;
    let blush = 0;
    let scale = 1.0;
    let zLayer = 'front'; // 'front' | 'behindHorn' | 'hugMid'
    let visible = true;

    // Sustained triggers & cooldowns (monotonic seconds)
    let thinkingHold = 0;
    let angryHold = 0;
    let sleepyHold = 0;
    let nextOrbitAt = 22 + rng() * 20;
    let nextPerchAt = 48 + rng() * 35;

    const cooldowns = {
      orbit: 0,
      dodge: 0,
      perch: 0,
      storm: 0,
      shy: 0,
      pillow: 0,
      hop: 0
    };

    let hugging = false;
    let swatDispatched = false;
    let swatCompleted = false;

    function reset(anchorX = 0.86, anchorY = 0.22) {
      px = anchorX; py = anchorY;
      vx = 0; vy = 0;
      mainState = STATES.FLOAT;
      stateTime = 0;
      stateData = {};
      squash = storm = bolt = pillow = cover = blush = 0;
      scale = 1.0;
      zLayer = 'front';
      visible = true;
      hugging = false;
      swatDispatched = false;
      swatCompleted = false;
      thinkingHold = angryHold = sleepyHold = 0;
      for (const k in cooldowns) cooldowns[k] = 0;
    }

    function enterState(next, data) {
      mainState = next;
      stateTime = 0;
      stateData = data || {};
      if (next !== STATES.HEAD_PERCH) {
        swatDispatched = false;
        swatCompleted = false;
      }
    }

    function triggerDodge(pointerStageX, pointerStageY, radius) {
      if (hugging || tTotal < cooldowns.dodge) return false;
      const dx = px - pointerStageX;
      const dy = py - pointerStageY;
      const len = Math.hypot(dx, dy);
      let dirX = len > 1e-4 ? dx / len : 0.85;
      let dirY = len > 1e-4 ? dy / len : -0.5;
      // Bias slightly away from center face & upward
      if (Math.abs(dirX) < 0.25) dirX = px >= 0.5 ? 0.7 : -0.7;
      dirY = clamp(dirY - 0.25, -0.85, 0.55);
      const n = Math.hypot(dirX, dirY) || 1;
      cooldowns.dodge = tTotal + 2.0;
      enterState(STATES.DODGE, {
        dirX: dirX / n,
        dirY: dirY / n,
        originX: px,
        originY: py,
        dist: 2.2 * radius
      });
      return true;
    }

    function triggerHornOrbit(side) {
      if (hugging || tTotal < cooldowns.orbit) return false;
      cooldowns.orbit = tTotal + 18.0;
      enterState(STATES.ORBIT_HORN, { side: side === 'R' ? 'R' : 'L', startAngle: 0 });
      return true;
    }

    function triggerHeadPerch(manual = false) {
      if (!manual && (hugging || tTotal < cooldowns.perch)) return false;
      cooldowns.perch = tTotal + 60.0;
      swatDispatched = false;
      swatCompleted = false;
      enterState(STATES.HEAD_PERCH, { phase: 'approach' });
      return true;
    }

    function triggerHappyHop() {
      if (hugging || tTotal < cooldowns.hop) return false;
      cooldowns.hop = tTotal + 6.0;
      enterState(STATES.HAPPY_HOP, { hops: 2 });
      return true;
    }

    function triggerShyShield() {
      if (hugging || tTotal < cooldowns.shy) return false;
      cooldowns.shy = tTotal + 16.0;
      enterState(STATES.SHY_SHIELD, { phase: 'enter' });
      return true;
    }

    function notifySwatHit() {
      if (mainState === STATES.HEAD_PERCH && !swatCompleted) {
        swatCompleted = true;
        stateData.phase = 'swatted';
        stateData.swatAt = stateTime;
        stateData.swatOriginX = px;
        stateData.swatOriginY = py;
      }
    }

    function step(dtSec, anchors, intent) {
      const dt = clamp(dtSec, 0, 0.05);
      tTotal += dt;
      stateTime += dt;

      const a = anchors || {};
      const st = intent || {};
      const W = Math.max(120, Number(a.stageW) || 720);
      const H = Math.max(120, Number(a.stageH) || 810);
      const faceW = Math.max(40, Number(a.faceW) || W * 0.19);
      const faceH = Math.max(40, Number(a.faceH) || faceW * 1.15);

      // Cloud radius r in stage pixels, clamped per Spec 5.1: 0.045..0.11 of viewport short side
      const shortSide = Math.min(W, H);
      const rPx = clamp(faceW * 0.24, shortSide * 0.045, shortSide * 0.11);
      const rNormX = rPx / W;
      const rNormY = rPx / H;

      // Key anchor points in normalized [0..1] viewport coordinates
      const faceX = clamp(Number(a.faceX) || 0.5, 0.15, 0.85);
      const faceY = clamp(Number(a.faceY) || 0.24, 0.08, 0.75);
      const faceVelX = Number(a.faceVelX) || 0;
      const faceVelY = Number(a.faceVelY) || 0;
      const crownX = Number(a.crownX) || faceX;
      const crownY = Number(a.crownY) || (faceY - faceH * 0.72 / H);
      const hornLX = Number(a.hornLX) || (faceX + faceW * 0.52 / W);
      const hornLY = Number(a.hornLY) || (faceY - faceH * 0.65 / H);
      const hornRX = Number(a.hornRX) || (faceX - faceW * 0.58 / W);
      const hornRY = Number(a.hornRY) || (faceY - faceH * 0.58 / H);
      const chestX = Number(a.chestX) || faceX;
      const chestY = Number(a.chestY) || clamp(faceY + faceH * 1.15 / H, 0.25, 0.82);

      // Default home anchor: above right palm (or outer shoulder fallback on narrow viewport)
      let homeX = typeof a.palmX === 'number' ? a.palmX : (faceX + faceW * 1.55 / W);
      let homeY = typeof a.palmY === 'number' ? (a.palmY - 1.55 * rNormY) : (faceY - 0.12 * rNormY);
      const marginX = (rPx + 8) / W;
      const marginY = (rPx + 8) / H;
      if (homeX > 1 - marginX - 0.02 || homeY > 1 - marginY) {
        homeX = clamp(faceX + (faceW * 0.92 + rPx * 1.4) / W, marginX, 1 - marginX);
        homeY = clamp(faceY - faceH * 0.12 / H, marginY, 1 - marginY);
      } else {
        homeX = clamp(homeX, marginX, 1 - marginX);
        homeY = clamp(homeY, marginY, 1 - marginY);
      }

      // Minkowski-inflated face keep-out ellipse (with 100ms head velocity prediction + 8% face margin)
      const pillMult = 1 + 0.14 * pillow;
      const keepCx = faceX + faceVelX * 0.10;
      const keepCy = faceY + faceVelY * 0.10;
      const keepRx = (faceW * 0.52 + rPx * pillMult + faceW * 0.08) / W;
      const keepRy = (faceH * 0.48 + rPx + faceW * 0.08) / H;

      // Update hugging override (Priority 1: Hug-Cloud during Switch-to-Claude)
      hugging = !!st.hugging;
      const reduced = !!st.reducedMotion;
      const speaking = !!st.speaking;
      const thinking = !!st.thinking;
      const emotion = String(st.emotion || 'daily');
      const focusMode = st.mood === 'focus' || st.mode === 'silent';

      // Sustained intent accumulators
      thinkingHold = thinking ? (thinkingHold + dt) : 0;
      angryHold = emotion === 'angry' ? (angryHold + dt) : 0;
      sleepyHold = emotion === 'sleepy' ? (sleepyHold + dt) : 0;

      // --- State Machine Transitions (Priority: Hug > Dodge > Explicit Emotion > Linked > Autonomous) ---
      let events = [];

      if (hugging) {
        mainState = STATES.FLOAT;
        stateTime = 0;
      } else {
        // Explicit emotion / thinking triggers (do not preempt active dodge)
        if (mainState !== STATES.DODGE) {
          if (angryHold >= 0.25 && mainState !== STATES.STORM && tTotal >= cooldowns.storm) {
            cooldowns.storm = tTotal + 10.0;
            enterState(STATES.STORM, { duration: 1.9 });
          } else if (emotion === 'shy' && !speaking && mainState === STATES.FLOAT && tTotal >= cooldowns.shy && !reduced) {
            triggerShyShield();
          } else if (sleepyHold >= 2.0 && mainState === STATES.FLOAT && tTotal >= cooldowns.pillow && !reduced) {
            cooldowns.pillow = tTotal + 25.0;
            enterState(STATES.PILLOW, { maxDur: 8.0 });
          } else if (thinkingHold >= 0.35 && mainState === STATES.FLOAT && !reduced) {
            enterState(STATES.THINKING_ORBIT, { rev: 0 });
          }
        }

        // Autonomous ambient life when idle & floating (disabled in focus/silent/reducedMotion)
        if (mainState === STATES.FLOAT && !focusMode && !reduced && !speaking) {
          if (tTotal >= nextOrbitAt && tTotal >= cooldowns.orbit) {
            nextOrbitAt = tTotal + 24 + rng() * 22;
            triggerHornOrbit(rng() < 0.72 ? 'L' : 'R');
          } else if (tTotal >= nextPerchAt && tTotal >= cooldowns.perch) {
            nextPerchAt = tTotal + 62 + rng() * 32;
            triggerHeadPerch();
          }
        }
      }

      // --- Compute Target Position, Spring Tuning, Morphs & Z-Layer per Active State ---
      let targetX = homeX + (reduced ? 0 : 0.42 * rNormX * Math.sin(1.3 * tTotal));
      let targetY = homeY + (reduced ? 0 : 0.27 * rNormY * Math.sin(2.1 * tTotal + 0.7));
      let freq = 1.25, zeta = 0.80, maxV = 5.0 * rPx, maxAcc = 24.0 * rPx;
      let targetStorm = 0, targetPillow = 0, targetCover = 0, targetBlush = 0, targetSquash = 0;
      let exemptFaceKeepOut = false;
      let nextZLayer = 'front';
      let forceEyeClosed = false;

      if (hugging) {
        targetX = chestX;
        targetY = chestY;
        freq = 3.4; zeta = 0.96; maxV = 16.0 * rPx; maxAcc = 120.0 * rPx;
        nextZLayer = 'hugMid';
        targetBlush = 0.42;
        targetSquash = -0.08;
      } else if (mainState === STATES.DODGE) {
        freq = 3.4; zeta = 0.72; maxV = 12.0 * rPx; maxAcc = 90.0 * rPx;
        const d = stateData;
        if (stateTime < 0.25) {
          // Rapid retreat with cute squash-stretch burst
          const u = smooth(stateTime / 0.25);
          targetX = d.originX + d.dirX * (d.dist / W) * u;
          targetY = d.originY + d.dirY * (d.dist / H) * u;
          targetSquash = stateTime < 0.08 ? -0.22 : 0.16;
        } else if (stateTime < 0.80) {
          // Peek cautiously from safe distance
          targetX = d.originX + d.dirX * (d.dist / W);
          targetY = d.originY + d.dirY * (d.dist / H) + 0.12 * rNormY * Math.sin(stateTime * 6);
          targetSquash = 0;
        } else if (stateTime < 1.70) {
          // Drift carefully back to home anchor
          const u = smooth((stateTime - 0.80) / 0.90);
          targetX = lerp(d.originX + d.dirX * (d.dist / W), homeX, u);
          targetY = lerp(d.originY + d.dirY * (d.dist / H), homeY, u);
        } else {
          enterState(STATES.FLOAT);
        }
      } else if (mainState === STATES.ORBIT_HORN) {
        // 2.6s graceful ellipse around dragon horn (behind horn on back arc!)
        const u = stateTime / 2.6;
        if (u >= 1.0) {
          enterState(STATES.FLOAT);
        } else {
          const hx = stateData.side === 'R' ? hornRX : hornLX;
          const hy = stateData.side === 'R' ? hornRY : hornLY;
          const ang = u * Math.PI * 2;
          const rxO = 1.45 * rNormX;
          const ryO = 0.72 * rNormY;
          targetX = hx + Math.cos(ang) * rxO;
          targetY = hy - 0.35 * rNormY + Math.sin(ang) * ryO;
          nextZLayer = Math.sin(ang) < 0 ? 'behindHorn' : 'front';
          freq = 2.2; zeta = 0.85;
        }
      } else if (mainState === STATES.HEAD_PERCH) {
        // 0.8s perch on crown -> 0.5s squish + swat request -> 0.65s parabolic arc -> 0.35s hover -> 1.1s return
        if (stateData.phase === 'approach') {
          targetX = crownX;
          targetY = crownY - 0.55 * rNormY;
          freq = 2.0; zeta = 0.85;
          if (stateTime >= 0.80) {
            stateData.phase = 'perched';
            stateData.perchedAt = stateTime;
          }
        } else if (stateData.phase === 'perched') {
          targetX = crownX;
          targetY = crownY - 0.32 * rNormY;
          targetSquash = -0.18;
          if (!swatDispatched && (stateTime - stateData.perchedAt) >= 0.35) {
            swatDispatched = true;
            events.push({ type: 'cloudPerchSwatRequest' });
          }
          // Auto-retreat if host doesn't swat within 1.1s (e.g. narrow framing / arm unreachable)
          if ((stateTime - stateData.perchedAt) >= 1.15) {
            notifySwatHit();
          }
        } else if (stateData.phase === 'swatted') {
          const dtSwat = stateTime - (stateData.swatAt || 0);
          freq = 3.2; zeta = 0.74; maxV = 11.0 * rPx; maxAcc = 78.0 * rPx;
          if (dtSwat < 0.65) {
            const u = dtSwat / 0.65;
            const farX = clamp(homeX + 1.4 * rNormX, marginX, 1 - marginX);
            const farY = clamp(homeY - 0.7 * rNormY, marginY, 1 - marginY);
            targetX = lerp(stateData.swatOriginX || crownX, farX, smooth(u));
            targetY = lerp(stateData.swatOriginY || crownY, farY, u) - Math.sin(u * Math.PI) * 1.4 * rNormY;
            targetSquash = Math.sin(u * Math.PI) * 0.22;
          } else if (dtSwat < 1.00) {
            targetX = clamp(homeX + 1.4 * rNormX, marginX, 1 - marginX);
            targetY = clamp(homeY - 0.5 * rNormY, marginY, 1 - marginY);
            targetBlush = 0.25;
          } else if (dtSwat < 2.10) {
            const u = smooth((dtSwat - 1.00) / 1.10);
            targetX = lerp(clamp(homeX + 1.4 * rNormX, marginX, 1 - marginX), homeX, u);
            targetY = lerp(clamp(homeY - 0.5 * rNormY, marginY, 1 - marginY), homeY, u);
          } else {
            enterState(STATES.FLOAT);
          }
        }
      } else if (mainState === STATES.THINKING_ORBIT) {
        if (!thinking || stateTime > 4.8) {
          enterState(STATES.FLOAT);
        } else {
          const ang = (stateTime / 1.6) * Math.PI * 2;
          targetX = homeX + 0.75 * rNormX * Math.cos(ang);
          targetY = homeY + 0.55 * rNormY * Math.sin(ang);
          freq = 2.4; zeta = 0.80;
        }
      } else if (mainState === STATES.STORM) {
        // Dark thundercloud + crisp local lightning flashes (zero full-screen flash)
        const dur = stateData.duration || 1.9;
        targetStorm = stateTime < dur - 0.35 ? 1.0 : smooth((dur - stateTime) / 0.35);
        targetX = homeX + (reduced ? 0 : 0.14 * rNormX * Math.sin(tTotal * 14));
        targetY = homeY - 0.35 * rNormY;
        if (!reduced && stateTime > 0.16 && stateTime < dur - 0.25) {
          boltTimer += dt;
          // Crisp double-flicker local lightning pulse every 0.45s
          const pulsePhase = boltTimer % 0.45;
          bolt = pulsePhase < 0.14 ? (1 - 0.35 * (pulsePhase / 0.14))
            : (pulsePhase >= 0.17 && pulsePhase < 0.24 ? (1 - (pulsePhase - 0.17) / 0.07) * 0.85 : 0);
        } else {
          bolt = 0;
        }
        if (stateTime >= dur && emotion !== 'angry') {
          bolt = 0;
          enterState(STATES.FLOAT);
        }
      } else if (mainState === STATES.SHY_SHIELD) {
        // Only state exempt from face keep-out! Immediately retreats if dragon girl starts speaking!
        if ((speaking || stateTime > 1.75) && stateData.phase !== 'exit') {
          stateData.phase = 'exit';
          stateData.exitAt = stateTime;
        }
        if (stateData.phase === 'enter') {
          exemptFaceKeepOut = true;
          const u = smooth(stateTime / 0.32);
          const shieldX = faceX;
          const shieldY = faceY + faceH * 0.18 / H; // Lower face & cheeks, leaving shy peeking eyes visible!
          targetX = lerp(homeX, shieldX, u);
          targetY = lerp(homeY, shieldY, u);
          targetCover = u;
          targetBlush = 0.85 * u;
          freq = 3.6; zeta = 0.88; maxV = 16.0 * rPx; maxAcc = 110.0 * rPx;
          if (stateTime >= 1.30) {
            stateData.phase = 'exit';
            stateData.exitAt = stateTime;
          }
        } else {
          const dtEx = stateTime - (stateData.exitAt || stateTime);
          const u = smooth(dtEx / 0.45);
          exemptFaceKeepOut = u < 0.65;
          targetX = lerp(faceX, homeX, u);
          targetY = lerp(faceY + faceH * 0.18 / H, homeY, u);
          targetCover = 1 - u;
          targetBlush = 0.85 * (1 - u);
          freq = 3.2; zeta = 0.88; maxV = 14.0 * rPx; maxAcc = 96.0 * rPx;
          if (u >= 1.0) {
            enterState(STATES.FLOAT);
          }
        }
      } else if (mainState === STATES.PILLOW) {
        // Wide soft cushion tucked beside outer cheek/shoulder with peaceful closed eyes
        if (speaking || (emotion !== 'sleepy' && stateTime > 1.2) || stateTime > (stateData.maxDur || 8.0)) {
          enterState(STATES.FLOAT);
        } else {
          targetPillow = 1.0;
          forceEyeClosed = true;
          targetX = clamp(faceX + keepRx * 1.03, marginX, 1 - marginX);
          targetY = clamp(faceY + faceH * 0.22 / H, marginY, 1 - marginY);
          freq = 2.4; zeta = 0.90; maxV = 10.5 * rPx; maxAcc = 70.0 * rPx;
        }
      } else if (mainState === STATES.HAPPY_HOP) {
        // Two joyful half-sine hops (0.9r and 0.55r, 0.46s each) + cute squash landing!
        if (stateTime < 0.46) {
          const u = stateTime / 0.46;
          targetY = homeY - Math.sin(u * Math.PI) * 0.90 * rNormY;
          targetSquash = u > 0.86 ? -0.14 : (u < 0.14 ? 0.14 : 0.06);
          targetBlush = 0.45;
        } else if (stateTime < 0.58) {
          targetY = homeY;
          targetSquash = -0.14;
          targetBlush = 0.45;
        } else if (stateTime < 1.04) {
          const u = (stateTime - 0.58) / 0.46;
          targetY = homeY - Math.sin(u * Math.PI) * 0.55 * rNormY;
          targetSquash = u > 0.86 ? -0.10 : 0.06;
          targetBlush = 0.35;
        } else if (stateTime < 1.34) {
          targetY = homeY;
          targetSquash = 0;
        } else {
          enterState(STATES.FLOAT);
        }
        freq = 3.2; zeta = 0.72;
      }

      // Clamp target inside hard viewport margin (r + 8px)
      targetX = clamp(targetX, marginX, 1 - marginX);
      targetY = clamp(targetY, marginY, 1 - marginY);

      // --- Swept-Segment & Endpoint Minkowski Keep-Out Routing (for ALL states except Shy Shield) ---
      let steerX = targetX, steerY = targetY;
      if (!exemptFaceKeepOut && !hugging) {
        const safeEnd = projectOutsideEllipse(targetX, targetY, keepCx, keepCy, keepRx, keepRy, px >= keepCx ? 1 : -1);
        targetX = clamp(safeEnd.x, marginX, 1 - marginX);
        targetY = clamp(safeEnd.y, marginY, 1 - marginY);
        steerX = targetX;
        steerY = targetY;

        // If straight segment from current pos to target cuts through face keep-out, route cleanly via outer/upper tangent!
        if (segmentHitsEllipse(px, py, targetX, targetY, keepCx, keepCy, keepRx, keepRy)) {
          const candidates = [
            { x: clamp(keepCx + keepRx * 1.12, marginX, 1 - marginX), y: clamp(keepCy - keepRy * 0.25, marginY, 1 - marginY) },
            { x: clamp(keepCx - keepRx * 1.12, marginX, 1 - marginX), y: clamp(keepCy - keepRy * 0.25, marginY, 1 - marginY) },
            { x: clamp(keepCx, marginX, 1 - marginX), y: clamp(keepCy - keepRy * 1.15, marginY, 1 - marginY) }
          ];
          let best = candidates[0], bestCost = Infinity;
          for (const c of candidates) {
            if (isInsideEllipse(c.x, c.y, keepCx, keepCy, keepRx * 0.99, keepRy * 0.99)) continue;
            const cost = Math.hypot((c.x - px) * W, (c.y - py) * H) + Math.hypot((targetX - c.x) * W, (targetY - c.y) * H);
            if (cost < bestCost) { bestCost = cost; best = c; }
          }
          steerX = best.x;
          steerY = best.y;
        }
      }

      // --- 2nd-Order Spring-Damper Physics Integration (Fixed-step compatible!) ---
      const omega = Math.PI * 2 * freq;
      let axPx = omega * omega * ((steerX - px) * W) - 2 * zeta * omega * (vx * W);
      let ayPx = omega * omega * ((steerY - py) * H) - 2 * zeta * omega * (vy * H);
      const aMag = Math.hypot(axPx, ayPx);
      if (aMag > maxAcc && aMag > 1e-5) {
        axPx = (axPx / aMag) * maxAcc;
        ayPx = (ayPx / aMag) * maxAcc;
      }
      let nvxPx = vx * W + axPx * dt;
      let nvyPx = vy * H + ayPx * dt;
      const vMag = Math.hypot(nvxPx, nvyPx);
      if (vMag > maxV && vMag > 1e-5) {
        nvxPx = (nvxPx / vMag) * maxV;
        nvyPx = (nvyPx / vMag) * maxV;
      }
      vx = nvxPx / W;
      vy = nvyPx / H;
      px = clamp(px + vx * dt, marginX, 1 - marginX);
      py = clamp(py + vy * dt, marginY, 1 - marginY);

      // Post-step hard projection guarantee: NEVER intersect face keep-out outside Shy Shield!
      if (!exemptFaceKeepOut && !hugging) {
        const proj = projectOutsideEllipse(px, py, keepCx, keepCy, keepRx, keepRy, px >= keepCx ? 1 : -1);
        if (proj.pushed) {
          px = clamp(proj.x, marginX, 1 - marginX);
          py = clamp(proj.y, marginY, 1 - marginY);
          // Strip inward velocity component so cloud slides smoothly around boundary
          const outX = px - keepCx, outY = py - keepCy;
          const olen = Math.hypot(outX, outY) || 1;
          const vn = (vx * outX + vy * outY) / olen;
          if (vn < 0) {
            vx -= (vn * outX) / olen;
            vy -= (vn * outY) / olen;
          }
        }
      }

      // --- Parallel Eye Blinking (State 2) & Pointer Watching (State 3) ---
      if (forceEyeClosed) {
        eyeOpen = lerp(eyeOpen, 0.0, Math.min(1, dt * 10));
      } else {
        if (blinkPhase >= 0) {
          blinkPhase += dt;
          if (blinkPhase < 0.07) {
            eyeOpen = 1 - smooth(blinkPhase / 0.07);
          } else if (blinkPhase < 0.11) {
            eyeOpen = 0;
          } else if (blinkPhase < 0.22) {
            eyeOpen = smooth((blinkPhase - 0.11) / 0.11);
          } else {
            eyeOpen = 1;
            blinkPhase = -1;
            if (doubleBlinkQueued) {
              doubleBlinkQueued = false;
              blinkTimer = 0.22;
            } else {
              blinkTimer = 2.4 + rng() * 3.2;
            }
          }
        } else {
          eyeOpen = lerp(eyeOpen, 1.0, Math.min(1, dt * 16));
          blinkTimer -= dt;
          if (blinkTimer <= 0 && !reduced) {
            blinkPhase = 0;
            doubleBlinkQueued = rng() < 0.10;
          }
        }
      }

      // Pointer watching within 7r (110ms smoothing, returns after 0.8s idle)
      let tLookX = 0, tLookY = 0;
      lookingAtPointer = false;
      if (typeof st.pointerStageX === 'number' && typeof st.pointerStageY === 'number' && !forceEyeClosed) {
        if (st.pointerMoved) lastPointerMoveAt = tTotal;
        const dPx = Math.hypot((st.pointerStageX - px) * W, (st.pointerStageY - py) * H);
        if (dPx <= 7.0 * rPx && (tTotal - lastPointerMoveAt) < 1.8) {
          lookingAtPointer = true;
          tLookX = clamp(((st.pointerStageX - px) * W) / (2.4 * rPx), -1, 1);
          tLookY = clamp(((st.pointerStageY - py) * H) / (2.4 * rPx), -1, 1);
        }
      }
      const lookAlpha = 1 - Math.exp(-dt / 0.11);
      lookX += (tLookX - lookX) * lookAlpha;
      lookY += (tLookY - lookY) * lookAlpha;

      // Smooth morph envelopes
      const mAlpha = 1 - Math.exp(-dt / 0.16);
      storm += (targetStorm - storm) * mAlpha;
      pillow += (targetPillow - pillow) * mAlpha;
      cover += (targetCover - cover) * mAlpha;
      blush += (targetBlush - blush) * mAlpha;
      squash += (targetSquash - squash) * (1 - Math.exp(-dt / 0.08));
      zLayer = nextZLayer;

      // Reported ParamCloudState enum (0..10): when main is FLOAT, surface parallel BLINK (2) or LOOK_POINTER (3)
      let reportedState = mainState;
      if (mainState === STATES.FLOAT) {
        if (blinkPhase >= 0) reportedState = STATES.BLINK;
        else if (lookingAtPointer) reportedState = STATES.LOOK_POINTER;
      }

      return {
        x: px,
        y: py,
        vx,
        vy,
        radiusPx: rPx,
        scale,
        zLayer,
        visible,
        events,
        keepOut: { cx: keepCx, cy: keepCy, rx: keepRx, ry: keepRy, exempt: exemptFaceKeepOut },
        params: {
          ParamCloudState: reportedState,
          ParamCloudX: px,
          ParamCloudY: py,
          ParamCloudEyeLOpen: eyeOpen,
          ParamCloudEyeROpen: eyeOpen,
          ParamCloudLookX: lookX,
          ParamCloudLookY: lookY,
          ParamCloudSquash: squash,
          ParamCloudStorm: storm,
          ParamCloudBolt: bolt,
          ParamCloudPillow: pillow,
          ParamCloudCover: cover,
          ParamCloudBlush: blush
        }
      };
    }

    function hitTest(stageNormX, stageNormY, stageW, stageH, radiusPx) {
      if (!visible || hugging) return false;
      const dx = (stageNormX - px) * stageW;
      const dy = (stageNormY - py) * stageH;
      const r = (radiusPx || 44) * 1.15;
      return (dx * dx + dy * dy) <= r * r;
    }

    function snapshot() {
      return { px, py, vx, vy, mainState, stateTime, storm, pillow, cover, blush, zLayer, hugging };
    }

    return {
      STATES,
      step,
      reset,
      hitTest,
      triggerDodge,
      triggerHornOrbit,
      triggerHeadPerch,
      triggerHappyHop,
      triggerShyShield,
      notifySwatHit,
      snapshot
    };
  }

  const api = { create: createCloudEntity, STATES, isInsideEllipse, segmentHitsEllipse };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  if (root) root.EchoGptCloud = api;
})(typeof window !== 'undefined' ? window : globalThis);
