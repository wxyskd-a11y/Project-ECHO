// Project ECHO — indexed, layered Dragon rig for PixiJS 6.
// Rest coordinates use the manifest's original model space; UVs use packed atlas space.
(function (root) {
  'use strict';

  const clamp = (x, lo, hi) => Math.min(hi, Math.max(lo, x));
  const lerp = (a, b, t) => a + (b - a) * t;
  const ease = (v) => {
    const t = clamp(v, 0, 1);
    return t * t * (3 - 2 * t);
  };
  const DEG = Math.PI / 180;

  function buildSubdividedMeshData(rect, atlas, grid) {
    const [rx, ry, rw, rh] = rect;
    const nx = Math.max(2, (grid && grid[0]) || 4);
    const ny = Math.max(2, (grid && grid[1]) || 4);
    const cols = nx + 1;
    const rows = ny + 1;
    const vCount = cols * rows;

    const restXY = new Float32Array(vCount * 2);
    const workXY = new Float32Array(vCount * 2);
    const uvs = new Float32Array(vCount * 2);
    const uNorm = new Float32Array(vCount);
    const vNorm = new Float32Array(vCount);

    let vi = 0;
    for (let j = 0; j < rows; ++j) {
      const vt = j / ny;
      const y = ry + vt * rh;
      const tv = lerp(atlas.v0, atlas.v1, vt);
      for (let i = 0; i < cols; ++i) {
        const ut = i / nx;
        const x = rx + ut * rw;
        const tu = lerp(atlas.u0, atlas.u1, ut);
        restXY[vi * 2] = x;
        restXY[vi * 2 + 1] = y;
        workXY[vi * 2] = x;
        workXY[vi * 2 + 1] = y;
        uvs[vi * 2] = tu;
        uvs[vi * 2 + 1] = tv;
        uNorm[vi] = ut;
        vNorm[vi] = vt;
        ++vi;
      }
    }

    const indices = new Uint16Array(nx * ny * 6);
    let ii = 0;
    for (let j = 0; j < ny; ++j) {
      for (let i = 0; i < nx; ++i) {
        const a = j * cols + i;
        const b = a + 1;
        const c = a + cols;
        const d = c + 1;
        indices[ii++] = a; indices[ii++] = b; indices[ii++] = c;
        indices[ii++] = b; indices[ii++] = d; indices[ii++] = c;
      }
    }

    return { restXY, workXY, uvs, indices, uNorm, vNorm, vCount, cols, rows };
  }

  // Precompute normalized arc-length s in [0, 1] along 7-point tail spine for continuous 5-seg skinning
  function buildTailArcWeights(restXY, vCount, spinePts) {
    const segLens = [];
    let totalLen = 0;
    for (let k = 0; k < spinePts.length - 1; ++k) {
      const l = Math.hypot(spinePts[k + 1][0] - spinePts[k][0], spinePts[k + 1][1] - spinePts[k][1]);
      segLens.push(l);
      totalLen += l;
    }
    const cumS = [0];
    let acc = 0;
    for (let k = 0; k < segLens.length; ++k) {
      acc += segLens[k];
      cumS.push(acc / Math.max(totalLen, 1e-3));
    }

    const sVals = new Float32Array(vCount);
    const localNx = new Float32Array(vCount);
    const localNy = new Float32Array(vCount);
    for (let i = 0; i < vCount; ++i) {
      const vx = restXY[i * 2];
      const vy = restXY[i * 2 + 1];
      let bestDist2 = Infinity;
      let bestS = 0;
      let bestTx = 1, bestTy = 0;
      for (let k = 0; k < spinePts.length - 1; ++k) {
        const ax = spinePts[k][0], ay = spinePts[k][1];
        const bx = spinePts[k + 1][0], by = spinePts[k + 1][1];
        const dx = bx - ax, dy = by - ay;
        const len2 = dx * dx + dy * dy;
        const t = len2 > 1e-4 ? clamp(((vx - ax) * dx + (vy - ay) * dy) / len2, 0, 1) : 0;
        const px = ax + dx * t, py = ay + dy * t;
        const d2 = (vx - px) * (vx - px) + (vy - py) * (vy - py);
        if (d2 < bestDist2) {
          bestDist2 = d2;
          bestS = lerp(cumS[k], cumS[k + 1], t);
          const l = Math.sqrt(len2) || 1;
          bestTx = dx / l; bestTy = dy / l;
        }
      }
      sVals[i] = bestS;
      localNx[i] = -bestTy;
      localNy[i] = bestTx;
    }
    return { sVals, localNx, localNy };
  }

  function rot2D(x, y, px, py, rad) {
    const c = Math.cos(rad), s = Math.sin(rad);
    const dx = x - px, dy = y - py;
    return [px + dx * c - dy * s, py + dx * s + dy * c];
  }

  async function loadImageTexture(url) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      img.crossOrigin = 'anonymous';
      img.onload = () => {
        try {
          const base = root.PIXI.BaseTexture.from(img);
          resolve(new root.PIXI.Texture(base));
        } catch (err) {
          reject(err);
        }
      };
      img.onerror = () => reject(new Error('Failed to load GPT Dragon atlas: ' + url));
      img.src = url;
    });
  }

  // Head-space parts & their 2.5D parallax depth factors (+ front, - back)
  const HEAD_DEPTH = {
    Ear_R: -0.58, Ear_L: -0.58, Horn_R: -0.34, Horn_L: -0.34,
    Head_Base: 0.0, Cheek_Blush: 0.25, Cheek_Puff_R: 0.28, Cheek_Puff_L: 0.28,
    Nose: 0.62,
    Eye_Sclera_R: 0.36, Eye_Iris_R: 0.45, Eye_Highlight_R: 0.51, Eye_LidLower_R: 0.40, Eye_LidUpper_R: 0.44,
    Eye_Sclera_L: 0.36, Eye_Iris_L: 0.45, Eye_Highlight_L: 0.51, Eye_LidLower_L: 0.40, Eye_LidUpper_L: 0.44,
    Mouth_Interior: 0.42, Mouth_Teeth_Upper: 0.45, Mouth_Teeth_Lower: 0.44, Mouth_Tongue: 0.43,
    Mouth_Lip_Lower: 0.48, Mouth_Lip_Upper: 0.50,
    Brow_R: 0.46, Brow_L: 0.46,
    HairSide_R: 0.14, HairSide_L: 0.14,
    HairBangs_R: 0.52, HairBangs_L: 0.52, HairBangs_Center: 0.64,
    Hair_Ahoge: 0.16,
    Hair_Knot_Tassel: -0.18, Hair_Knot_OpenAI: -0.14, Hair_Knot: -0.14
  };

  function isHeadLayer(id) {
    return Object.prototype.hasOwnProperty.call(HEAD_DEPTH, id);
  }

  async function createGptDragonRig(options) {
    const opts = options || {};
    const manifestUrl = opts.manifestUrl || 'model/GptDragon/GptDragon.rig.json';
    const baseDir = manifestUrl.slice(0, manifestUrl.lastIndexOf('/') + 1);
    const PIXI = root.PIXI;
    if (!PIXI || !PIXI.SimpleMesh) throw new Error('PIXI 6 SimpleMesh runtime not available');

    const res = await fetch(manifestUrl, { cache: 'no-cache' });
    if (!res.ok) throw new Error('Failed to load GPT Dragon rig manifest: ' + res.status);
    const manifest = await res.json();

    // Load all 2048x2048 atlas pages concurrently
    const version = manifest.cutoutVersion ? '?v=' + manifest.cutoutVersion : '';
    const textures = await Promise.all(manifest.atlases.map((rel) => loadImageTexture(baseDir + rel + version)));

    const behaviorApi = root.EchoGptBehavior || (typeof require === 'function' ? require('./gpt-dragon-behavior.js') : null);
    if (!behaviorApi) throw new Error('EchoGptBehavior module not loaded');
    const behavior = behaviorApi.create({ seed: opts.seed || 20261229 });

    const W = manifest.canvas.width;   // 1334
    const H = manifest.canvas.height;  // 2000
    const L = manifest.landmarks;
    const headAngle = typeof L.headAngleRad === 'number' ? L.headAngleRad : 0.0;
    const EX = [Math.cos(headAngle), Math.sin(headAngle)];
    const EY = [-Math.sin(headAngle), Math.cos(headAngle)];

    // Root container positioned & scaled by stage.html fit() cleanly
    const container = new PIXI.Container();
    container.sortableChildren = false;
    // Character layer stack sub-containers supporting Claude/Kurisu dual-stance (Folded / Relaxed)
    // AND Little Blue Cloud slipping behind horns or cradled inside her clasped arms!
    const backStack = new PIXI.Container();      // Tail, Wings, HairBack, Legs, Skirt, Torso
    const armsRelaxStack = new PIXI.Container(); // Relaxed hanging arms & draped sleeves (垂手)
    const cloudHugSlot = new PIXI.Container();   // Cradled snugly against chest strictly behind Folded arms!
    const armsFoldStack = new PIXI.Container();  // Folded clasped arms & sleeves (交叠 — default idle!)
    const cloudBehindHornSlot = new PIXI.Container();
    const headStack = new PIXI.Container();      // Horns, Ears, Face, Eyes, Mouth, HairFront, Brows, HairKnot
    const cloudFrontSlot = new PIXI.Container(); // Default floating / shy shield / storm / pillow

    container.addChild(backStack, armsRelaxStack, cloudHugSlot, armsFoldStack, cloudBehindHornSlot, headStack, cloudFrontSlot);

    // Dynamic clipping masks for Eye R, Eye L, and Mouth cavity!
    const eyeMaskR = new PIXI.Graphics();
    const eyeMaskL = new PIXI.Graphics();
    const eyeShadowGfxR = new PIXI.Graphics(); // Soft dynamic upper-eyelid AO shadow INSIDE right eye clip mask (eliminates sticker look!)
    const eyeShadowGfxL = new PIXI.Graphics(); // Soft dynamic upper-eyelid AO shadow INSIDE left eye clip mask!
    const mouthMask = new PIXI.Graphics();
    const faceOverlayGfx = new PIXI.Graphics(); // Silky watercolor blush, misty waterline shimmer, gloom, refined mouth & closed lashes (under bangs!)
    const browOverlayGfx = new PIXI.Graphics(); // Ultra-delicate semi-translucent anime brows peeking organically through silver bangs!
    eyeShadowGfxR.mask = eyeMaskR;
    eyeShadowGfxL.mask = eyeMaskL;
    headStack.addChild(eyeMaskR, eyeMaskL, mouthMask);

    const meshEntries = [];
    const entryById = Object.create(null);

    const BACK_PARTS = new Set(['PartTail', 'PartWings', 'PartHairBack', 'PartBodyLower', 'PartTorso', 'PartArmsBack']);
    const RELAX_ARM_PARTS = new Set(['PartArmsRelaxed']);
    const FOLD_ARM_PARTS = new Set(['PartArmsFolded', 'PartArmsHug']);
    let faceOverlayInserted = false;

    for (const layer of manifest.layers) {
      const tex = textures[layer.atlas.page];
      const data = buildSubdividedMeshData(layer.rect, layer.atlas, layer.grid);
      const mesh = new PIXI.SimpleMesh(tex, data.workXY, data.uvs, data.indices);
      mesh.autoUpdate = false;
      mesh.visible = !!layer.visible;
      mesh.alpha = layer.visible ? 1 : 0;

      // Wire genuine WebGL clipping masks!
      if (layer.id === 'Eye_Sclera_R' || layer.id === 'Eye_Iris_R' || layer.id === 'Eye_Highlight_R') mesh.mask = eyeMaskR;
      else if (layer.id === 'Eye_Sclera_L' || layer.id === 'Eye_Iris_L' || layer.id === 'Eye_Highlight_L') mesh.mask = eyeMaskL;
      else if (layer.id === 'Mouth_Interior' || layer.id === 'Mouth_Teeth_Upper' || layer.id === 'Mouth_Teeth_Lower' || layer.id === 'Mouth_Tongue') {
        mesh.mask = mouthMask;
      }

      if (BACK_PARTS.has(layer.part)) backStack.addChild(mesh);
      else if (RELAX_ARM_PARTS.has(layer.part)) armsRelaxStack.addChild(mesh);
      else if (FOLD_ARM_PARTS.has(layer.part)) armsFoldStack.addChild(mesh);
      else {
        if (!faceOverlayInserted && (layer.part === 'PartHairFront' || layer.id.startsWith('HairBangs_'))) {
          headStack.addChild(faceOverlayGfx);
          faceOverlayInserted = true;
        }
        headStack.addChild(mesh);
        // Place dynamic orbital upper-eyelid cast shadow right OVER Iris and BELOW glossy cornea Highlight (masked inside eye!)
        if (layer.id === 'Eye_Iris_R') headStack.addChild(eyeShadowGfxR);
        else if (layer.id === 'Eye_Iris_L') headStack.addChild(eyeShadowGfxL);
      }

      const entry = {
        id: layer.id,
        part: layer.part,
        parent: layer.parent,
        pivot: layer.pivot,
        rect: layer.rect,
        data,
        atlas: layer.atlas,
        mesh,
        isHead: isHeadLayer(layer.id),
        depth: HEAD_DEPTH[layer.id] || 0,
        tailWeights: layer.id === 'Tail_Full' ? buildTailArcWeights(data.restXY, data.vCount, L.tailSpine) : null
      };
      meshEntries.push(entry);
      entryById[layer.id] = entry;
    }
    // Keep the independent ankle ornament in front of the train.
    const ankle = entryById.Ankle_Tassel_R;
    if (ankle) backStack.addChild(ankle.mesh);

    // Render crisp semi-translucent anime eyebrows ON TOP of silver bangs so every emotion reads unmistakably!
    headStack.addChild(browOverlayGfx);

    // --- Build Independent Little Blue Cloud Container & Meshes ---
    const cloudContainer = new PIXI.Container();
    const cloudSprites = {};
    const cBaseW = manifest.cloud.baseSize[0];
    const cBaseH = manifest.cloud.baseSize[1];
    const cloudSpriteDefs = [
      { id: 'Cloud_Body_Normal', w: cBaseW, h: cBaseH, gx: 6, gy: 5, vis: true },
      { id: 'Cloud_Body_Storm',  w: cBaseW, h: cBaseH, gx: 6, gy: 5, vis: true },
      { id: 'Cloud_Body_Pillow', w: Math.round(cBaseW * 1.356), h: cBaseH, gx: 7, gy: 4, vis: true },
      { id: 'Cloud_Blush',       w: cBaseW, h: cBaseH, gx: 3, gy: 2, vis: true },
      { id: 'Cloud_Eye_R',       w: 32, h: 38, gx: 3, gy: 3, vis: true },
      { id: 'Cloud_Eye_L',       w: 32, h: 38, gx: 3, gy: 3, vis: true },
      { id: 'Cloud_Lightning',   w: cBaseW, h: cBaseH, gx: 3, gy: 3, vis: true }
    ];
    for (const def of cloudSpriteDefs) {
      const aInfo = manifest.cloud.sprites[def.id];
      const tex = textures[aInfo.page];
      const data = buildSubdividedMeshData([-def.w * 0.5, -def.h * 0.5, def.w, def.h], aInfo, [def.gx, def.gy]);
      const mesh = new PIXI.SimpleMesh(tex, data.workXY, data.uvs, data.indices);
      mesh.autoUpdate = false;
      mesh.visible = def.vis;
      cloudContainer.addChild(mesh);
      cloudSprites[def.id] = { mesh, data, def };
    }
    const cloudExprGfx = new PIXI.Graphics(); // Expressive cloud happy ^ ^ eyes, storm brows, sleepy u u & sparkles!
    const cloudBoltGfx = new PIXI.Graphics(); // Crisp glowing mini forked thunderbolt beneath storm cloud!
    cloudContainer.addChild(cloudExprGfx, cloudBoltGfx);
    let currentCloudZ = 'front';
    cloudFrontSlot.addChild(cloudContainer);

    // Track live deformed landmark coordinates (in character W x H space) for accurate hitTest & cloud anchors!
    const crownBase = L.crown || [L.head[0], 138];
    const tailMidBase = (L.tailSpine && L.tailSpine[2]) ? L.tailSpine[2] : [1095, 1345];
    const tailTipBase = (L.tailSpine && L.tailSpine[L.tailSpine.length - 1]) ? L.tailSpine[L.tailSpine.length - 1] : [160, 1730];
    const liveLandmarks = {
      face: [L.head[0], L.head[1]],
      crown: [crownBase[0], crownBase[1]],
      hornL: [L.hornL[0], L.hornL[1]],
      hornR: [L.hornR[0], L.hornR[1]],
      cheekL: [L.cheekL[0], L.cheekL[1]],
      cheekR: [L.cheekR[0], L.cheekR[1]],
      chest: [L.chest[0], L.chest[1]],
      palmL: [L.palmL[0], L.palmL[1]],
      tailMid: [tailMidBase[0], tailMidBase[1]],
      tailTip: [tailTipBase[0], tailTipBase[1]]
    };

    let lastParams = null;
    let lastCloud = null;
    let lastStageW = 720, lastStageH = 810;
    let disposed = false;

    // Transform a point in 1334x2000 model space through full skeletal torso/head hierarchy
    function transformBodyPoint(x, y, p) {
      const pelvisY = L.pelvis[1];
      const feetY = 1940;
      const upperW = clamp((pelvisY - y) / 480, 0, 1); // 0 below pelvis, 1 at shoulders/head
      const midW = clamp((feetY - y) / (feetY - 560), 0, 1);

      let tx = x;
      let ty = y;

      // Grounded weight shift & gentle torso sway (feet stay locked!)
      tx += p.ParamWeightShift * 14.0 * midW;
      tx += p.ParamBodyAngleX * 1.45 * upperW;
      ty += p.ParamBodyAngleY * 1.10 * upperW;

      // Breathing: gentle chest rise & ribcage expansion
      const bOff = (p.ParamBreath - 0.5) * 2.0; // [-1, 1]
      ty -= bOff * 4.4 * upperW;
      if (y > 430 && y < 840) {
        const chestBand = Math.sin(clamp((y - 430) / 410, 0, 1) * Math.PI);
        tx += (tx - L.chest[0]) * (bOff * 0.014 * chestBand);
      }

      // Upper torso lean (e.g. cozy head-pat lean-in)
      ty += p.ParamBodyLean * 12.0 * upperW;

      // Body Z roll around pelvis pivot
      if (upperW > 0.001) {
        const roll = p.ParamBodyAngleZ * 0.65 * DEG * upperW;
        [tx, ty] = rot2D(tx, ty, L.pelvis[0], pelvisY, roll);
      }
      return [tx, ty];
    }

    // Share the skull transform at the roots with genuine 2.5D depth separation. Below the jaw the
    // neck, hair and collar gradually take their orientation from the chest with zero detached seams.
    function hairRoot(x, y, p, depth = 0) {
      const w = ease((y - 366) / 173);
      const [hx, hy] = transformHeadPoint(x, y, depth, p);
      const [bx, by] = transformBodyPoint(x, y, p);
      return [lerp(hx, bx, w), lerp(hy, by, w)];
    }

    function transformHeadPoint(x, y, depth, p) {
      // First apply body motion to the neck pivot
      const [neckX, neckY] = transformBodyPoint(L.neck[0], L.neck[1], p);
      let dx = x - L.neck[0];
      let dy = y - L.neck[1];

      // Enhanced 2.5D head XYZ cylindrical perspective foreshortening & differential depth parallax!
      const yaw = p.ParamAngleX / 30.0;   // [-1, 1]
      const pitch = p.ParamAngleY / 30.0; // [-1, 1]
      const rollRad = (p.ParamAngleZ * 0.74 + p.ParamBodyAngleZ * 0.26) * DEG;

      // Subtle cylindrical turn depth: parts on the turning-away side compress slightly while near side advances
      const sideFactor = clamp((dx * yaw) / 135.0, -1, 1);
      const scaleX = 1.0 - Math.abs(yaw) * 0.068 - Math.max(0, -sideFactor) * Math.abs(yaw) * 0.045;
      dx = dx * scaleX + yaw * (14.2 + depth * 13.8);
      dy = dy * (1.0 - Math.abs(pitch) * 0.042) - pitch * (10.8 + depth * 8.6);
      // Perspective tilt arc across outer cheeks & horns on combined yaw/pitch
      dy += (dx / 145.0) * yaw * pitch * 4.5;

      // Rotate around live neck pivot
      const c = Math.cos(rollRad), s = Math.sin(rollRad);
      return [
        neckX + dx * c - dy * s,
        neckY + dx * s + dy * c
      ];
    }

    // A single opening for the painted lashes, stencil, and closed lash.
    // t points toward the nose. Both arcs meet at the two canthi, including
    // during a blink, where interpolating two separate ellipses can invert.
    const lidPresence = open => ease((open - .13) / .16);
    const closedArc = (t, smile) => {
      const sm = clamp(smile, 0, 1);
      const bend = lerp(3.4, -lerp(3, 9.2, sm), ease((sm - .08) / .18));
      return 4 + bend * (1 - t * t) - 2.4 * Math.max(0, (-t - .45) / .55);
    };
    function lidMotion(t, open, smile, squint, ba, upper) {
      const arch = 1 - t * t;
      const slant = ba > 0 ? ba * clamp(t + .35, 0, 1.35) * 4.2
                           : -ba * clamp(-t + .25, 0, 1.25) * 3;
      const corner = (slant * .62 - smile * 3.5 + (.78 - open) * 4) * t * t;
      const lift = upper ? (.78 - Math.min(1,open)) * 21 + squint * 3 - smile * 5.2 + slant
                         : -(squint * 4.8 + smile * 7.8);
      const rest = (upper ? -10.6 : 13.45) * arch + 1.05 * t;
      return lerp(closedArc(t, smile) - rest, corner + arch * lift, ease((open - .11) / .25));
    }
    function drawDynamicEyeMask(gfx, shadowGfx, center, rx, ry, openVal, smileVal, squintVal, browAngle, eyeShadowBoost, isLeft, p) {
      const yaw = clamp((p.ParamAngleX || 0) / 30.0, -1, 1);
      const farF = clamp(isLeft ? -yaw : yaw, 0, 1);
      const effRx = rx * (1.0 - farF * 0.095);
      const innerSign = isLeft ? -1 : 1;
      const ba = clamp(browAngle || 0, -1, 1);
      const pts = [];
      const topArcUV = [];
      const steps = 18;
      const visibility = lidPresence(openVal);
      for (let i = 0; i <= steps; ++i) {
        const x = 2 * i / steps - 1;
        const t = x * innerSign;
        const lu = x * effRx * (t > 0 ? .94 : 1);
        const arch = 1 - t * t;
        const top = -10.6 * arch + 1.05 * t + lidMotion(t,openVal,smileVal,squintVal,ba,true);
        const bottom = ry * .989 * arch + 1.05 * t + lidMotion(t,openVal,smileVal,squintVal,ba,false);
        const lv = Math.min(top, bottom);
        topArcUV.push([lu, lv, bottom]);
        const [tx, ty] = transformHeadPoint(center[0]+lu*EX[0]+lv*EY[0],center[1]+lu*EX[1]+lv*EY[1],.40,p);
        pts.push(tx, ty);
      }
      for (let i = steps; i >= 0; --i) {
        const [lu, , lv] = topArcUV[i];
        const wx = center[0] + lu * EX[0] + lv * EY[0];
        const wy = center[1] + lu * EX[1] + lv * EY[1];
        const [tx, ty] = transformHeadPoint(wx, wy, 0.40, p);
        pts.push(tx, ty);
      }
      gfx.clear();
      shadowGfx.clear();
      if (visibility > .01) {
        gfx.beginFill(0xffffff, 1).drawPolygon(pts).endFill();
        // Silky 5-step soft-feathered dynamic upper-eyelid ambient occlusion cast shadow INSIDE eye clip mask!
        // Moves organically with the live upper lid so eyeball sits deeply recessed in socket (ZERO sticker feel!).
        const shExtra = clamp(eyeShadowBoost || 0, 0, 1);
        const lidCloseBoost = clamp((0.76 - openVal) / 0.48, 0, 1) * 0.35;
        const depthMul = 1.0 + shExtra * 0.95 + lidCloseBoost;
        const alphaMul = 1.0 + shExtra * 0.85 + lidCloseBoost * 0.45;
        const bands = [
          { d: 2.8 * depthMul, a: 0.13 * alphaMul },
          { d: 5.2 * depthMul, a: 0.095 * alphaMul },
          { d: 7.8 * depthMul, a: 0.065 * alphaMul },
          { d: 10.6 * depthMul, a: 0.042 * alphaMul },
          { d: 13.8 * depthMul, a: 0.022 * alphaMul }
        ];
        for (const b of bands) {
          const sp = [];
          for (let i = 0; i <= steps; ++i) {
            const [lu, lv] = topArcUV[i];
            const [tx, ty] = transformHeadPoint(center[0] + lu * EX[0] + (lv - 3.0) * EY[0], center[1] + lu * EX[1] + (lv - 3.0) * EY[1], 0.41, p);
            sp.push(tx, ty);
          }
          for (let i = steps; i >= 0; --i) {
            const [lu, lv] = topArcUV[i];
            const [tx, ty] = transformHeadPoint(center[0] + lu * EX[0] + (lv + b.d) * EY[0], center[1] + lu * EX[1] + (lv + b.d) * EY[1], 0.41, p);
            sp.push(tx, ty);
          }
          shadowGfx.beginFill(0x463268, clamp(b.a, 0, 0.32)).drawPolygon(sp).endFill();
        }
      }
    }

    function drawExpressiveBrows(gfx, p) {
      gfx.clear();
      const headPt = (cx, cy, lu, lv, depth = 0.54) =>
        transformHeadPoint(cx + lu * EX[0] + lv * EY[0], cy + lu * EX[1] + lv * EY[1], depth, p);
      const yawNorm = clamp((p.ParamAngleX || 0) / 30.0, -1, 1);

      const brows = [
        { cx: L.eyeR[0] + 1.0, cy: L.eyeR[1] - 23.6, isLeft: false, by: p.ParamBrowRY || 0, ba: p.ParamBrowRAngle || 0, bf: p.ParamBrowRForm || 0 },
        { cx: L.eyeL[0] - 1.0, cy: L.eyeL[1] - 23.6, isLeft: true,  by: p.ParamBrowLY || 0, ba: p.ParamBrowLAngle || 0, bf: p.ParamBrowLForm || 0 }
      ];
      for (const b of brows) {
        const innerSign = b.isLeft ? -1 : 1;
        const farF = clamp(b.isLeft ? -yawNorm : yawNorm, 0, 1);
        const halfW = 19.0 * (1.0 - farF * 0.11);
        const N = 14;
        const centerPts = [];
        for (let i = 0; i <= N; ++i) {
          const t = -1 + 2 * (i / N);
          const lu = t * halfW;
          const isOuter = (t * innerSign) < 0;
          // Natural orbital brow-bone arch (soft rounded brow head, graceful tapering outer sweep!)
          const baseArch = -2.3 * (1 - t * t) + (isOuter ? 1.75 * Math.pow(Math.abs(t), 1.5) : 0.35 * Math.pow(Math.abs(t), 1.6));
          const lv = baseArch - b.by * 7.2 + b.ba * (innerSign * t) * 6.4 - b.bf * (1 - t * t) * 4.2;
          centerPts.push({ t, lu, lv });
        }
        // Build tapered calligraphic anime brushstroke polygon (full, natural brow volume visible at medium & close framing!)
        const buildRibbon = (scaleW, yOff = 0) => {
          const top = [];
          const bot = [];
          for (let i = 0; i <= N; ++i) {
            const { t, lu, lv } = centerPts[i];
            const prog = (t * innerSign + 1) * 0.5; // 0 = outer tail, 1 = inner head
            // Taper smoothly to fine points at both tips, fullest across inner-mid arch (matching anime brow weight!)
            const tipFade = Math.sin(Math.pow(clamp(prog, 0, 1), 0.68) * Math.PI);
            const headFullness = lerp(0.50, 1.15, clamp(prog, 0, 1));
            const halfH = Math.max(0.24, tipFade * headFullness * 2.38 * scaleW);
            top.push(headPt(b.cx, b.cy, lu, lv + yOff - halfH * 0.90, 0.54));
            bot.push(headPt(b.cx, b.cy, lu, lv + yOff + halfH * 1.06, 0.54));
          }
          const poly = [];
          for (let i = 0; i <= N; ++i) poly.push(top[i][0], top[i][1]);
          for (let i = N; i >= 0; --i) poly.push(bot[i][0], bot[i][1]);
          return poly;
        };

        const intensity = clamp(Math.abs(b.ba) * 0.6 + Math.abs(b.by) * 0.4, 0, 1);
        // 1. Soft lilac-mauve hair-peek feathered halo
        gfx.beginFill(0x9b80a6, 0.24).drawPolygon(buildRibbon(1.52, 0.25)).endFill();
        // 2. Lush warm ash-plum main brow body (harmonizes 1:1 with #503547 open lashes, clearly legible through silver bangs!)
        gfx.beginFill(0x5d4460, lerp(0.66, 0.78, intensity)).drawPolygon(buildRibbon(1.0, 0)).endFill();
        // 3. Rich core brow anchor
        gfx.beginFill(0x452f49, lerp(0.46, 0.60, intensity)).drawPolygon(buildRibbon(0.56, 0.12)).endFill();
      }

      // Delicate anime vertical deadpan gloom lines (|||) beside temple on speechless!
      const gloom = clamp(p.ParamGloom || 0, 0, 1);
      if (gloom > 0.35) {
        const ga = clamp((gloom - 0.35) / 0.55, 0, 1) * 0.42;
        const lines = [
          { x: L.eyeL[0] + 38, y0: L.eyeL[1] - 42, y1: L.eyeL[1] - 14 },
          { x: L.eyeL[0] + 44, y0: L.eyeL[1] - 38, y1: L.eyeL[1] - 8 },
          { x: L.eyeL[0] + 50, y0: L.eyeL[1] - 32, y1: L.eyeL[1] - 12 }
        ];
        gfx.lineStyle(1.05, 0x6274a8, ga);
        for (const ln of lines) {
          const [x0, y0] = headPt(ln.x, ln.y0, 0, 0, 0.55);
          const [x1, y1] = headPt(ln.x, ln.y1, 0, 0, 0.55);
          gfx.moveTo(x0, y0).lineTo(x1, y1);
        }
        gfx.lineStyle(0);
      }
    }

    function drawDynamicMouthMask(gfx, p) {
      gfx.clear();
    }

    function drawFaceExpressiveAccents(gfx, p) {
      gfx.clear();
      const headPt = (cx, cy, lu, lv, depth = 0.44) =>
        transformHeadPoint(cx + lu * EX[0] + lv * EY[0], cy + lu * EX[1] + lv * EY[1], depth, p);

      // 0. Deadpan/Cold Forehead Gloom Veil (speechless / disdain) — smooth curved gradient with zero boxy corners!
      const gloom = clamp(p.ParamGloom || 0, 0, 1);
      if (gloom > 0.06) {
        const bands = [
          { y0: 274, y1: 304, a: 0.062 * gloom },
          { y0: 276, y1: 316, a: 0.050 * gloom },
          { y0: 278, y1: 328, a: 0.038 * gloom },
          { y0: 281, y1: 339, a: 0.026 * gloom },
          { y0: 285, y1: 348, a: 0.016 * gloom }
        ];
        for (const b of bands) {
          const gp = [];
          for (let i = 0; i <= 8; ++i) {
            const u = -1 + 2 * (i / 8);
            const [tx, ty] = headPt(L.head[0] + u * 72, b.y0 + u * u * 6, 0, 0, 0.34);
            gp.push(tx, ty);
          }
          for (let i = 8; i >= 0; --i) {
            const u = -1 + 2 * (i / 8);
            const [tx, ty] = headPt(L.head[0] + u * 60, b.y1 - u * u * 4, 0, 0, 0.34);
            gp.push(tx, ty);
          }
          gfx.beginFill(0x526296, b.a).drawPolygon(gp).endFill();
        }
      }

      // 1. Airbrushed porcelain-warm peach-sakura watercolor cheek blush (ZERO concentric rings, ZERO cartoon /// slashes!)
      const cheek = clamp(p.ParamCheek || 0, 0, 1);
      const puffMax = Math.max(p.ParamCheekPuffL || 0, p.ParamCheekPuffR || 0);
      if (cheek > 0.015 || puffMax > 0.22) {
        const cheeks = [
          { cx: L.cheekR[0] + 3.0, cy: L.cheekR[1] - 5.2, rx: 20.5, ry: 9.8, tilt: -0.10, puff: p.ParamCheekPuffR || 0, sign: -1 },
          { cx: L.cheekL[0] - 3.0, cy: L.cheekL[1] - 5.2, rx: 21.0, ry: 10.0, tilt:  0.10, puff: p.ParamCheekPuffL || 0, sign:  1 }
        ];
        // 10-step Gaussian-like watercolor feather in warm peach-apricot -> tender coral-rose (melts seamlessly into fair skin!)
        const layers = [
          { sx: 1.48, sy: 1.44, color: 0xfac8c4, a: 0.020 },
          { sx: 1.32, sy: 1.28, color: 0xf9bebc, a: 0.026 },
          { sx: 1.16, sy: 1.14, color: 0xf7b2b4, a: 0.032 },
          { sx: 1.02, sy: 1.00, color: 0xf5a6ac, a: 0.038 },
          { sx: 0.88, sy: 0.86, color: 0xf49ba4, a: 0.044 },
          { sx: 0.74, sy: 0.73, color: 0xf2909c, a: 0.048 },
          { sx: 0.60, sy: 0.60, color: 0xf08696, a: 0.046 },
          { sx: 0.46, sy: 0.47, color: 0xee7e90, a: 0.040 },
          { sx: 0.32, sy: 0.34, color: 0xec788c, a: 0.032 },
          { sx: 0.20, sy: 0.22, color: 0xeb7488, a: 0.022 }
        ];
        const blushStrength = Math.pow(cheek, 0.88) * 0.86;
        for (const ch of cheeks) {
          if (cheek > 0.015) {
            const ct = Math.cos(ch.tilt), stt = Math.sin(ch.tilt);
            for (const lg of layers) {
              const pts = [];
              for (let i = 0; i < 18; ++i) {
                const ang = (i / 18) * Math.PI * 2;
                const ex = Math.cos(ang) * ch.rx * lg.sx;
                const ey = Math.sin(ang) * ch.ry * lg.sy;
                const rxp = ex * ct - ey * stt;
                const ryp = ex * stt + ey * ct;
                const [tx, ty] = headPt(ch.cx, ch.cy, rxp, ryp, 0.36);
                pts.push(tx, ty);
              }
              gfx.beginFill(lg.color, clamp(lg.a * blushStrength, 0, 0.14)).drawPolygon(pts).endFill();
            }
          }
          // Subtle diffused peach-pearl cheek-puff cushion highlight (gentle skin volume, no dot artifact!)
          if (ch.puff > 0.30) {
            const pa = clamp((ch.puff - 0.30) / 0.65, 0, 1);
            for (const [rad, al] of [[11.0, 0.08], [7.2, 0.11], [4.2, 0.12]]) {
              const [hx, hy] = headPt(ch.cx + ch.sign * 8.5, ch.cy + 6.5, 0, 0, 0.38);
              gfx.beginFill(0xfff5f8, al * pa).drawCircle(hx, hy, rad).endFill();
            }
          }
        }
        // Subtle continuous warm peach bridge across nose on deep shy / tsundere embarrassment (classic light-novel watercolor!)
        if (cheek > 0.44) {
          const ba = clamp((cheek - 0.44) / 0.42, 0, 1);
          const bridgeY = (L.cheekR[1] + L.cheekL[1]) * 0.5 - 5.8;
          for (const [bx, by, al] of [[44, 7.6, 0.036], [32, 5.4, 0.044], [20, 3.6, 0.038]]) {
            const bpts = [];
            for (let i = 0; i < 16; ++i) {
              const ang = (i / 16) * Math.PI * 2;
              const [tx, ty] = headPt(L.head[0], bridgeY, Math.cos(ang) * bx, Math.sin(ang) * by, 0.36);
              bpts.push(tx, ty);
            }
            gfx.beginFill(0xf6a9b0, al * ba).drawPolygon(bpts).endFill();
          }
        }
      }

      // 2. Natural Eye Waterline Shimmer, Soft Peach Lower-Lid Cheek Lift & Sculpted Anime Closed-Eye Lashes!
      // (Note: Upper-eyelid shadow lives natively INSIDE each eye clip mask for true recessed 3D depth!)
      const eyeShadow = clamp(p.ParamEyeShadow || 0, 0, 1);
      const eyeTear = clamp(p.ParamEyeTear || 0, 0, 1);
      const eyes = [
        { c: L.eyeR, rx: 22.8, open: p.ParamEyeROpen, smile: p.ParamEyeRSmile, squint: p.ParamEyeRSquint, ba: p.ParamBrowRAngle || 0, isLeft: false },
        { c: L.eyeL, rx: 23.2, open: p.ParamEyeLOpen, smile: p.ParamEyeLSmile, squint: p.ParamEyeLSquint, ba: p.ParamBrowLAngle || 0, isLeft: true }
      ];
      for (const ey of eyes) {
        // 2B. Airbrushed misty lower-waterline sheen (hurt / teary — natural glassy moisture, ZERO cartoon cyan wedge!)
        if (eyeTear > 0.12 && ey.open > 0.28) {
          for (const band of [{ yTop: 7.4, yBot: 11.4, a: 0.22 }, { yTop: 8.4, yBot: 10.6, a: 0.26 }]) {
            const tp = [];
            for (let i = 0; i <= 10; ++i) {
              const t = -1 + 2 * (i / 10);
              const [tx, ty] = headPt(ey.c[0], ey.c[1], t * ey.rx * 0.72, band.yTop - 2.6 * t * t, 0.44);
              tp.push(tx, ty);
            }
            for (let i = 10; i >= 0; --i) {
              const t = -1 + 2 * (i / 10);
              const [tx, ty] = headPt(ey.c[0], ey.c[1], t * ey.rx * 0.72, band.yBot - 3.6 * t * t, 0.44);
              tp.push(tx, ty);
            }
            gfx.beginFill(0xf2f8ff, band.a * eyeTear).drawPolygon(tp).endFill();
          }
          const [d1x, d1y] = headPt(ey.c[0], ey.c[1], (ey.isLeft ? 7.8 : -7.8), 9.2, 0.45);
          gfx.beginFill(0xffffff, 0.74 * eyeTear).drawCircle(d1x, d1y, 1.75).endFill();
        }

        // 2B2. Soft feathered warm-peach lower-lid smile cheek cushion (replaces harsh floating purple vector stripe!)
        if (ey.smile > 0.22 && ey.open >= 0.28) {
          const smA = clamp((ey.smile - 0.22) / 0.40, 0, 1);
          const liftY = 11.2 - ey.smile * 3.4;
          const sp = [];
          for (let i = 0; i <= 10; ++i) {
            const t = -1 + 2 * (i / 10);
            const [sx, sy] = headPt(ey.c[0], ey.c[1], t * ey.rx * 0.62, liftY + 2.0 * t * t - 1.1 * (1 - t * t), 0.43);
            sp.push(sx, sy);
          }
          for (let i = 10; i >= 0; --i) {
            const t = -1 + 2 * (i / 10);
            const [sx, sy] = headPt(ey.c[0], ey.c[1], t * ey.rx * 0.62, liftY + 2.0 * t * t + 2.2 * (1 - t * t), 0.43);
            sp.push(sx, sy);
          }
          gfx.beginFill(0xe8a4b4, 0.16 * smA).drawPolygon(sp).endFill();
        }

        // 2C. Lush anime closed-eye & blissful smile eyelashes — 1:1 matched to open-eye Eye_LidUpper thickness (~6.8-8.5px arch, lush outer flare, #503547 plum-espresso)!
        if (ey.open < .29) {
          const a = 1 - lidPresence(ey.open);
          const sm = clamp(ey.smile || 0, 0, 1);
          const outerDir = ey.isLeft ? 1 : -1;
          const N = 18;

          // 2C-0. Soft orbital eyelid shadow halo grounding closed lash into socket
          const shTop = [], shBot = [];
          for (let i = 0; i <= N; ++i) {
            const t = -1 + 2 * (i / N);
            const lu = t * ey.rx * 1.06;
            const lv = closedArc(clamp(-t * outerDir, -1, 1), sm);
            const bell = 1 - t * t;
            shTop.push(headPt(ey.c[0], ey.c[1], lu, lv - 6.0 * bell - 1.2, 0.43));
            shBot.push(headPt(ey.c[0], ey.c[1], lu, lv + 4.4 * bell + 1.0, 0.43));
          }
          const shPoly = [];
          for (let i = 0; i <= N; ++i) shPoly.push(shTop[i][0], shTop[i][1]);
          for (let i = N; i >= 0; --i) shPoly.push(shBot[i][0], shBot[i][1]);
          gfx.beginFill(0xd09db4, 0.19 * a).drawPolygon(shPoly).endFill();

          // 2C-1. Exact thickness-matched sculpted eyelash silhouette matching open-eye Eye_LidUpper (inner ~2.2px -> mid ~6.8px -> outer flare ~8.6px -> swept wing tip!)
          const buildLashRibbon = (thickScale = 1.0) => {
            const topE = [], botE = [];
            for (let i = 0; i <= N; ++i) {
              const frac = i / N; // 0 = inner corner, 1 = outer swept wing tip
              const tAxis = lerp(-0.90, 1.28, frac);
              const lu = tAxis * outerDir * ey.rx;
              const arcT = clamp(-tAxis, -1, 1);
              const wingOver = Math.max(0, tAxis - 0.78);
              const wingLift = wingOver > 0 ? -Math.pow(wingOver / 0.50, 1.48) * (5.8 - sm * 1.4) : 0;
              const lv = closedArc(arcT, sm) + wingLift;
              // Fullness curve directly matching measured Eye_LidUpper_R (5.2 -> 7.0 -> 8.5px outer flare -> fine winged tip)
              const env = Math.sin(Math.pow(frac, 0.74) * Math.PI);
              const outerFlare = lerp(0.56, 1.42, ease(frac / 0.76)) * (1 - 0.62 * ease((frac - 0.80) / 0.20));
              const thickUp = Math.max(0.24, env * outerFlare * 4.35 * thickScale);
              const thickDn = Math.max(0.20, env * outerFlare * 2.25 * thickScale);
              topE.push(headPt(ey.c[0], ey.c[1], lu, lv - thickUp, 0.44));
              botE.push(headPt(ey.c[0], ey.c[1], lu, lv + thickDn, 0.44));
            }
            const poly = [];
            for (let i = 0; i <= N; ++i) poly.push(topE[i][0], topE[i][1]);
            for (let i = N; i >= 0; --i) poly.push(botE[i][0], botE[i][1]);
            return { poly, topE, botE };
          };

          const outerFeather = buildLashRibbon(1.16);
          const coreLash = buildLashRibbon(1.00);
          // Soft painterly outer edge halo matching Nano Banana 3's feathered dark-plum ink
          gfx.beginFill(0x63445b, 0.52 * a).drawPolygon(outerFeather.poly).endFill();
          // Rich deep plum-espresso main lash silhouette (matches open Eye_LidUpper #503547 / dark core 1:1!)
          gfx.beginFill(0x3a2436, 0.96 * a).drawPolygon(coreLash.poly).endFill();

          // Soft luminous lilac-mauve upper-arch highlight sheen (signature painted anime eyelash depth!)
          gfx.lineStyle(1.45, 0xa886a6, 0.40 * a);
          for (let i = 4; i <= N - 4; ++i) {
            const hx = lerp(coreLash.topE[i][0], coreLash.botE[i][0], 0.30);
            const hy = lerp(coreLash.topE[i][1], coreLash.botE[i][1], 0.30);
            if (i === 4) gfx.moveTo(hx, hy); else gfx.lineTo(hx, hy);
          }
          gfx.lineStyle(0);

          // 2C-2. Lush swept outer cat-eye wing & subtle nested lower-outer corner lash matching open Eye_LidUpper flare!
          const fBaseU = 0.80 * outerDir * ey.rx;
          const fBaseV = closedArc(-0.80, sm);
          const wingPoly = [
            headPt(ey.c[0], ey.c[1], fBaseU, fBaseV - 3.6, 0.44),
            headPt(ey.c[0], ey.c[1], fBaseU + outerDir * 12.8, fBaseV - 4.4 + sm * 1.1, 0.44),
            headPt(ey.c[0], ey.c[1], fBaseU + outerDir * 4.4, fBaseV + 2.2, 0.44)
          ].flat();
          gfx.beginFill(0x472d43, 0.88 * a).drawPolygon(wingPoly).endFill();

          const loBaseU = 0.72 * outerDir * ey.rx;
          const loBaseV = closedArc(-0.72, sm) + 2.0;
          const loFlick = [
            headPt(ey.c[0], ey.c[1], loBaseU, loBaseV - 0.6, 0.438),
            headPt(ey.c[0], ey.c[1], loBaseU + outerDir * 8.4, loBaseV + 2.4, 0.438),
            headPt(ey.c[0], ey.c[1], loBaseU + outerDir * 1.8, loBaseV + 1.9, 0.438)
          ].flat();
          gfx.beginFill(0x5c3e55, 0.62 * a).drawPolygon(loFlick).endFill();

          // 2C-3. Clearly visible graceful double-eyelid fold crease (二重) floating smoothly above lush closed lash!
          const cN = 12;
          for (let i = 0; i < cN; ++i) {
            const f0 = i / cN, f1 = (i + 1) / cN;
            const fm = (f0 + f1) * 0.5;
            const t0 = lerp(-0.72, 0.86, f0), t1 = lerp(-0.72, 0.86, f1);
            const foldH = 7.4 + sm * 1.5;
            const v0 = closedArc(clamp(-t0, -1, 1), sm) - foldH - 1.3 * (1 - t0 * t0);
            const v1 = closedArc(clamp(-t1, -1, 1), sm) - foldH - 1.3 * (1 - t1 * t1);
            const [cx0, cy0] = headPt(ey.c[0], ey.c[1], t0 * outerDir * ey.rx, v0, 0.435);
            const [cx1, cy1] = headPt(ey.c[0], ey.c[1], t1 * outerDir * ey.rx, v1, 0.435);
            const fadeEnd = Math.sin(fm * Math.PI);
            gfx.lineStyle(lerp(0.65, 1.35, fadeEnd), 0x805d7b, 0.48 * a * fadeEnd);
            gfx.moveTo(cx0, cy0).lineTo(cx1, cy1);
          }
          gfx.lineStyle(0);

          // 2C-4. Soft curved peach cheek-lift blush under closed smile eye (replaces stiff horizontal purple bar!)
          if (sm > 0.25) {
            const lp = [];
            for (let i = 0; i <= 10; ++i) {
              const t = -1 + 2 * (i / 10);
              const u = t * ey.rx * 0.56;
              const vBase = closedArc(-t * outerDir, sm) + 6.4 - sm * 1.0;
              lp.push(headPt(ey.c[0], ey.c[1], u, vBase - 1.2 * (1 - t * t), 0.425));
            }
            const lpPoly = [];
            for (let i = 0; i <= 10; ++i) lpPoly.push(lp[i][0], lp[i][1]);
            for (let i = 10; i >= 0; --i) {
              const t = -1 + 2 * (i / 10);
              const [bx, by] = headPt(ey.c[0], ey.c[1], t * ey.rx * 0.56, closedArc(-t * outerDir, sm) + 9.2 - sm * 1.0 + 1.2 * (1 - t * t), 0.425);
              lpPoly.push(bx, by);
            }
            gfx.beginFill(0xeca4b4, 0.17 * a * sm).drawPolygon(lpPoly).endFill();
          }
        }
      }

      // 3. Natural Painterly Anime Lips & Soft Multi-Layer Oral Cavity (ZERO vector wire / ZERO emoji ~ / ZERO sticker bean!)
      const open = clamp(p.ParamMouthOpenY || 0, 0, 1);
      const form = clamp(p.ParamMouthForm || 0, -1, 1);
      const round = clamp(p.ParamMouthRound || 0, 0, 1);
      const cL = clamp(p.ParamMouthCornerL || 0, -1, 1);
      const cR = clamp(p.ParamMouthCornerR || 0, -1, 1);
      const puff = Math.max(p.ParamCheekPuffL || 0, p.ParamCheekPuffR || 0);
      const fang = clamp(p.ParamFangHint || 0, 0, 1);
      const lipPout = clamp(p.ParamLipPout || 0, 0, 1);
      const lipShift = clamp(p.ParamLipShift || 0, -1, 1);
      const lipTint = clamp(p.ParamLipTint == null ? 0.94 : p.ParamLipTint, 0.5, 1.3);
      const isAngryScowl = (p.ParamBrowLAngle || 0) > 0.50 && form < -0.42;
      const mx0 = L.mouth[0] + lipShift * 2.1;
      const my0 = L.mouth[1];

      if (open < 0.085) {
        const exprMag = Math.max(Math.abs(form + 0.04), Math.abs(cL), Math.abs(cR), puff * 0.85, lipPout * 0.75, gloom * 0.45);
        const smileBoost = clamp((form - 0.10) / 0.28, 0, 1);
        // Subtle center breath ONLY on calm neutral daily/shy faces — smiles stay rich, lush & clearly sculpted!
        const isRelaxedBreath = Math.abs(form) < 0.14 && Math.abs(cL) < 0.10 && Math.abs(cR) < 0.10 && lipPout < 0.45 && puff < 0.35;
        const baseHalfW = lerp(8.4, 15.2, clamp(0.42 + form * 0.56 + fang * 0.12, 0, 1));
        const halfW = baseHalfW * (1.0 - lipPout * 0.26 - puff * 0.22);
        const N = 16;
        const curve = [];
        for (let i = 0; i <= N; ++i) {
          const t = -1 + 2 * (i / N);
          const lu = t * halfW;
          const corner = t >= 0 ? cL : cR;
          // Graceful lush smile curve (clearly expressive at medium shot without cartoon U-bowl!)
          const smileLift = -(form * 3.15 + corner * 5.8) * Math.pow(Math.abs(t), 1.82);
          // Anatomical Cupid's bow center kiss
          const cupidDip = (0.62 + lipPout * 0.45 + smileBoost * 0.25) * Math.exp(-t * t * 7.2);
          // Authentic soft pinched anime bud pout
          const poutArch = lipPout * (-0.58 * (1 - t * t) + 0.52 * Math.pow(Math.abs(t), 1.55));
          const centerSettle = form > 0.08 ? 0.95 * (1 - t * t) : (puff > 0.50 ? -0.45 * (1 - t * t) : 0);
          const lv = 0.65 + smileLift + centerSettle + cupidDip + poutArch;
          curve.push({ t, lu, lv, pt: headPt(mx0, my0, lu, lv, 0.45) });
        }

        // 3A. Plush painterly rose-peach upper lip M-bow volume (clearly readable soft anime upper lip at ALL distances!)
        for (const [hMul, col, al] of [
          [1.56, 0xf2a0b0, 0.145],
          [1.00, 0xe7849a, 0.215],
          [0.58, 0xdc728b, 0.175]
        ]) {
          const uTop = [], uBot = [];
          for (let i = 0; i <= N; ++i) {
            const { t, lu, lv } = curve[i];
            const bowM = Math.sin(Math.pow(1 - Math.abs(t), 0.78) * Math.PI * 0.5) * (0.76 + 0.34 * Math.sin(Math.abs(t) * Math.PI));
            const hUp = (2.65 + lipPout * 0.85 + smileBoost * 0.75) * bowM * hMul;
            uTop.push(headPt(mx0, my0, lu, lv - hUp, 0.442));
            uBot.push(headPt(mx0, my0, lu, lv + 0.45, 0.442));
          }
          const upPoly = [];
          for (let i = 0; i <= N; ++i) upPoly.push(uTop[i][0], uTop[i][1]);
          for (let i = N; i >= 0; --i) upPoly.push(uBot[i][0], uBot[i][1]);
          gfx.beginFill(col, clamp(al * lipTint, 0, 0.32)).drawPolygon(upPoly).endFill();
        }

        // 3B. Lush plump coral-rose lower lip pillow (genuinely dimensional painted lower lip, especially radiant on smiles!)
        const lowerPlump = 4.35 + lipPout * 1.15 + smileBoost * 1.35;
        for (const [wS, hS, col, al] of [
          [1.04, 1.40, 0xf5a8b6, 0.165],
          [0.86, 1.04, 0xeb8ca0, 0.235],
          [0.66, 0.74, 0xdf748e, 0.225]
        ]) {
          const lTop = [], lBot = [];
          for (let i = 0; i <= N; ++i) {
            const { t, lu, lv } = curve[i];
            const env = Math.max(0, 1 - (t / wS) * (t / wS));
            const lDepth = Math.pow(env, 0.74) * lowerPlump * hS;
            lTop.push(headPt(mx0, my0, lu * wS, lv - 0.15, 0.443));
            lBot.push(headPt(mx0, my0, lu * wS, lv + lDepth + 0.45, 0.443));
          }
          const loPoly = [];
          for (let i = 0; i <= N; ++i) loPoly.push(lTop[i][0], lTop[i][1]);
          for (let i = N; i >= 0; --i) loPoly.push(lBot[i][0], lBot[i][1]);
          gfx.beginFill(col, clamp(al * lipTint, 0, 0.38)).drawPolygon(loPoly).endFill();
        }

        // 3C. Soft under-lip chin shadow grounding lush lower lip volume!
        const midLv = curve[N >> 1].lv;
        for (const [sw, sh, al] of [[halfW * 0.62, 1.95, 0.14], [halfW * 0.40, 1.25, 0.20]]) {
          const shP = [];
          for (let i = 0; i < 14; ++i) {
            const ang = (i / 14) * Math.PI * 2;
            const [sx, sy] = headPt(mx0, my0, Math.cos(ang) * sw, midLv + lowerPlump + 1.35 + Math.sin(ang) * sh, 0.44);
            shP.push(sx, sy);
          }
          gfx.beginFill(0xb97b94, al).drawPolygon(shP).endFill();
        }

        // 3D. Luminous moist pearl specular highlight on plump lower lip cushion!
        const specW = Math.max(3.2, halfW * 0.35);
        for (const [sx, sy, al] of [[specW * 1.22, 1.45, 0.34], [specW * 0.72, 0.88, 0.56]]) {
          const hlP = [];
          for (let i = 0; i < 12; ++i) {
            const ang = (i / 12) * Math.PI * 2;
            const [hx, hy] = headPt(mx0, my0, halfW * 0.08 + Math.cos(ang) * sx, midLv + lowerPlump * 0.52 + Math.sin(ang) * sy, 0.455);
            hlP.push(hx, hy);
          }
          gfx.beginFill(0xfff7fa, clamp(al * lipTint, 0, 0.68)).drawPolygon(hlP).endFill();
        }

        // 3E. Rich sculpted warm rose-plum parting line (lush tapered fullness on smiles — never razor-thin!)
        const lipTopE = [], lipBotE = [];
        for (let i = 0; i <= N; ++i) {
          const { t, lu, lv } = curve[i];
          const absT = Math.abs(t);
          const arch = Math.sin(Math.pow(1 - absT, 0.72) * Math.PI * 0.5);
          // Slightly fuller center kiss & lush smiling curve, fine corners
          const halfStroke = lerp(0.32, 1.05 + smileBoost * 0.32 + lipPout * 0.22, arch);
          lipTopE.push(headPt(mx0, my0, lu, lv - halfStroke * 0.75, 0.45));
          lipBotE.push(headPt(mx0, my0, lu, lv + halfStroke * 0.95, 0.45));
        }
        const partingPoly = [];
        for (let i = 0; i <= N; ++i) partingPoly.push(lipTopE[i][0], lipTopE[i][1]);
        for (let i = N; i >= 0; --i) partingPoly.push(lipBotE[i][0], lipBotE[i][1]);
        gfx.beginFill(0x63364a, isRelaxedBreath ? 0.68 : clamp(lerp(0.76, 0.92, clamp(exprMag / 0.28, 0, 1)), 0.72, 0.92))
          .drawPolygon(partingPoly).endFill();

        // Warm soft corner dimples so smiling & pouting lips nestle organically into cheeks
        if (Math.abs(form) > 0.14 || lipPout > 0.35 || Math.abs(cL - cR) > 0.16) {
          const dAlpha = clamp(Math.max(Math.abs(form), lipPout * 0.75, Math.abs(cL - cR)) * 0.44, 0, 0.38);
          for (const endIdx of [0, N]) {
            const pt = curve[endIdx].pt;
            gfx.beginFill(0x9a5971, dAlpha).drawCircle(pt[0], pt[1], 1.75).endFill();
          }
        }

        // 3F. Dainty, refined pearl upper canine peek on teasing smirk (tiny & soft-edged, zero cartoonish dark outline!)
        if (fang > 0.45) {
          const fa = clamp((fang - 0.45) / 0.48, 0, 1);
          const fSide = cR >= cL ? -0.46 : 0.46;
          const fIdx = Math.round(((fSide + 1) * 0.5) * N);
          const fBase = curve[clamp(fIdx, 2, N - 2)];
          const [shx, shy] = headPt(mx0, my0, fBase.lu, fBase.lv + 0.9, 0.455);
          gfx.beginFill(0xb06e84, 0.22 * fa).drawCircle(shx, shy, 1.8).endFill();
          const [f0x, f0y] = headPt(mx0, my0, fBase.lu - 1.15, fBase.lv - 0.15, 0.46);
          const [f1x, f1y] = headPt(mx0, my0, fBase.lu + 1.15, fBase.lv - 0.15, 0.46);
          const [f2x, f2y] = headPt(mx0, my0, fBase.lu, fBase.lv + 1.75, 0.46);
          gfx.beginFill(0xfff9fc, 0.92 * fa).drawPolygon([f0x, f0y, f1x, f1y, f2x, f2y]).endFill();
          gfx.lineStyle(0.55, 0x8d6375, 0.45 * fa);
          gfx.moveTo(f0x, f0y).lineTo(f2x, f2y).lineTo(f1x, f1y);
          gfx.lineStyle(0);
        }
      } else {
        // Rich, soft-blended painterly anime open / semi-parted mouth (surprised, sleepy, hurt, angry, yawn, speech A/I/U/E/O!)
        const rx = lerp(11.0, 6.2, round) * (1 + 0.18 * clamp(form, -0.40, 0.72)) * (isAngryScowl ? 1.08 : 1.0) * (1 - lipPout * 0.18);
        const ryTop = Math.max(1.15, open * lerp(4.0, 5.6, round));
        const ryBot = Math.max(1.85, open * lerp(11.2, 12.6, round)) * (isAngryScowl ? 0.74 : 1.0);
        const yOff = open * (isAngryScowl ? 1.3 : 2.3);

        // Anatomical mouth contour with subtle Cupid's bow M-dip on upper lip & soft fuller curve on lower lip!
        const mouthPt = (ang, radialScale = 1.0, extraY = 0) => {
          const ca = Math.cos(ang), sa = Math.sin(ang);
          const lu = ca * rx * radialScale;
          const ry = sa < 0 ? ryTop : ryBot;
          const corner = ca >= 0 ? cL : cR;
          const liftCorner = isAngryScowl ? 3.8 : -(form * 2.1 + corner * 3.4);
          let bow = 1.0;
          if (sa < 0) {
            // Subtle Cupid's bow dip at center of upper lip (softens on rounded O/U or angry scowl)
            const cupidFactor = isAngryScowl ? -0.18 : lerp(0.14, 0.04, round);
            bow = (isAngryScowl ? 1.18 - 0.28 * ca * ca : (0.94 + 0.08 * ca * ca)) - cupidFactor * (1 - ca * ca) * (1 - ca * ca);
          } else {
            // Slightly fuller softly flattened lower lip pillow
            bow = 0.96 + 0.06 * (1 - ca * ca);
          }
          const lv = yOff + sa * ry * bow * radialScale + liftCorner * ca * ca * 0.42 + extraY;
          return headPt(mx0, my0, lu, lv, 0.45);
        };

        // 3G-0. Soft feathered outer rose-peach lip volume halo surrounding open mouth (eliminates sticker look!)
        const M = 24;
        for (const [rS, yS, col, al] of [
          [1.36, 1.45, 0xf5b1ba, 0.085],
          [1.18, 0.85, 0xee9aa9, 0.135]
        ]) {
          const haloPts = [];
          for (let i = 0; i < M; ++i) {
            const ang = (i / M) * Math.PI * 2;
            const sa = Math.sin(ang);
            const [tx, ty] = mouthPt(ang, sa > 0 ? rS : lerp(1.0, rS, 0.58), sa > 0 ? yS : -0.35);
            haloPts.push(tx, ty);
          }
          gfx.beginFill(col, clamp(al * lipTint, 0, 0.22)).drawPolygon(haloPts).endFill();
        }

        const polyPts = [];
        for (let i = 0; i < M; ++i) {
          const [tx, ty] = mouthPt((i / M) * Math.PI * 2);
          polyPts.push(tx, ty);
        }

        // 3G-1. Luminous muted warm berry-rose oral cavity (never harsh muddy purple-black!)
        gfx.beginFill(0x9a4d64, clamp(0.84 + open * 0.14, 0, 0.96)).drawPolygon(polyPts).endFill();

        // 3G-2. Two-step feathered upper palate shadow directly beneath upper lip for soft 3D depth
        if (open > 0.11) {
          for (const [depthRatio, shA] of [[0.22, 0.34], [0.02, 0.28]]) {
            const shPts = [];
            for (let i = 0; i <= 12; ++i) {
              const ang = Math.PI + (i / 12) * Math.PI;
              const [tx, ty] = mouthPt(ang);
              shPts.push(tx, ty);
            }
            for (let i = 12; i >= 0; --i) {
              const u = -1 + 2 * (i / 12);
              const [tx, ty] = headPt(mx0, my0, u * rx * 0.88, yOff + ryBot * depthRatio, 0.45);
              shPts.push(tx, ty);
            }
            gfx.beginFill(0x692e46, shA).drawPolygon(shPts).endFill();
          }
        }

        // 3G-3. Soft warm coral-peach tongue pillow rising organically inside lower cavity
        const tongueShow = clamp(Math.max(p.ParamTongueShow || 0, open * 0.56), 0, 1);
        if (open > 0.12 && tongueShow > 0.10) {
          const tPts = [];
          const tyLift = (p.ParamTongueY || 0) * 2.0;
          for (let i = 0; i <= 10; ++i) {
            const u = -1 + 2 * (i / 10);
            const lu = u * rx * 0.68;
            const lv = yOff + ryBot * (0.30 + 0.34 * u * u) - tyLift * 0.42;
            const [tx, ty] = headPt(mx0, my0, lu, lv, 0.45);
            tPts.push(tx, ty);
          }
          for (let i = 10; i >= 0; --i) {
            const ang = (i / 10) * Math.PI;
            const [tx, ty] = mouthPt(ang, 0.86);
            tPts.push(tx, ty);
          }
          gfx.beginFill(0xe990a3, clamp(tongueShow * 0.82, 0.34, 0.86)).drawPolygon(tPts).endFill();
          // Subtle inner coral highlight on tongue center
          const [tlx, tly] = headPt(mx0, my0, 0, yOff + ryBot * 0.58, 0.452);
          gfx.beginFill(0xf5aebc, 0.28 * tongueShow).drawCircle(tlx, tly, Math.max(1.2, rx * 0.26)).endFill();
        }

        // 3G-4. Soft warm-ivory upper teeth edge tucked gently under upper lip (hidden on dainty rounded rosebuds!)
        const teethShow = clamp(p.ParamTeethUpper || (open * 0.38), 0, 1);
        if (open > 0.17 && teethShow > 0.18 && round < 0.66) {
          const thPts = [];
          for (let i = 0; i <= 8; ++i) {
            const ang = Math.PI * 1.18 + (i / 8) * Math.PI * 0.64;
            const [tx, ty] = mouthPt(ang, 0.96);
            thPts.push(tx, ty);
          }
          for (let i = 8; i >= 0; --i) {
            const u = -1 + 2 * (i / 8);
            const [tx, ty] = headPt(mx0, my0, u * rx * 0.62, yOff - ryTop * 0.14 + Math.min(2.2, open * 2.8) * (1 - 0.38 * u * u), 0.45);
            thPts.push(tx, ty);
          }
          gfx.beginFill(0xfff5f8, clamp(teethShow * 0.84, 0.35, 0.88)).drawPolygon(thPts).endFill();
        }

        // 3G-5. Delicate tapered warm rose-plum upper lip ink + whisper-soft translucent lower-lip rim (NO heavy cartoon border!)
        const aOut = clamp(open * 4.6, 0.52, 0.86);
        for (let i = 0; i < 12; ++i) {
          const a0 = Math.PI + (i / 12) * Math.PI;
          const a1 = Math.PI + ((i + 1) / 12) * Math.PI;
          const [x0, y0] = mouthPt(a0);
          const [x1, y1] = mouthPt(a1);
          const mid = Math.abs(Math.cos((a0 + a1) * 0.5));
          gfx.lineStyle(lerp(1.42, 0.78, mid * mid), 0x673e51, aOut);
          gfx.moveTo(x0, y0).lineTo(x1, y1);
        }
        // Soft rose lower rim (gently breathes open across center of lower lip — genuine anime finish!)
        for (let i = 0; i < 12; ++i) {
          if (i >= 4 && i <= 7) continue;
          const a0 = (i / 12) * Math.PI;
          const a1 = ((i + 1) / 12) * Math.PI;
          const [x0, y0] = mouthPt(a0);
          const [x1, y1] = mouthPt(a1);
          gfx.lineStyle(0.75, 0xbc758b, aOut * 0.46);
          gfx.moveTo(x0, y0).lineTo(x1, y1);
        }
        gfx.lineStyle(0);

        // 3G-6. Moist pearl lower-lip sheen + soft chin dimple shadow moving smoothly beneath open lower lip!
        const [hlx, hly] = headPt(mx0, my0, rx * 0.08, yOff + ryBot + 1.55, 0.455);
        const hlp = [];
        for (let i = 0; i < 10; ++i) {
          const ang = (i / 10) * Math.PI * 2;
          hlp.push(hlx + Math.cos(ang) * Math.max(1.8, rx * 0.25), hly + Math.sin(ang) * 0.75);
        }
        gfx.beginFill(0xfff6f9, clamp(0.32 * lipTint, 0, 0.40)).drawPolygon(hlp).endFill();

        const [chx, chy] = headPt(mx0, my0, 0, yOff + ryBot + 3.4, 0.44);
        const chp = [];
        for (let i = 0; i < 12; ++i) {
          const ang = (i / 12) * Math.PI * 2;
          chp.push(chx + Math.cos(ang) * Math.max(2.6, rx * 0.42), chy + Math.sin(ang) * 1.15);
        }
        gfx.beginFill(0xc68fa3, 0.12).drawPolygon(chp).endFill();
      }
    }

    // Both drawings share one elbow, one wrist path and one moving cuff.
    // Convert the painted vertices into forearm coordinates once per pose.
    function armPose(p, left) {
      const side = left ? -1 : 1;
      const key = left ? 'ParamArmL' : 'ParamArmR';
      const raise = clamp(p[key + 'Raise'] || 0, 0, 1);
      const inward = p[key + 'Inward'] || 0;
      const wave = p[key + 'Wave'] || 0;
      const lag = p[key + 'WristLag'] || 0;
      const elbow = left ? L.waveElbowL || [908,808] : L.waveElbowR || [426,808];
      const up = left ? L.waveWristL || [959,641] : L.waveWristR || [375,641];
      const down = left ? L.wristL : L.wristR;
      const raised = raise >= .52 && !!entryById[left ? 'Arm_Wave_L' : 'Arm_Wave_R'];
      const wrist = raised ? up : down;
      const length = Math.hypot(wrist[0]-elbow[0], wrist[1]-elbow[1]);
      const ux = (wrist[0]-elbow[0]) / length, uy = (wrist[1]-elbow[1]) / length;
      const progress = clamp((raise-.025) / .91, 0, 1);
      const start = Math.atan2(down[1]-elbow[1], (down[0]-elbow[0])*side);
      const end = Math.PI*2 + Math.atan2(up[1]-elbow[1], (up[0]-elbow[0])*side);
      const follow = ease((raise-.54)/.36);
      const turn = ease((raise-.26)/.26) * (1-ease((raise-.52)/.27));
      const elbowDeg = Math.min(20, inward * 23 + wave * 8.5) * follow;
      const angle = lerp(start, end, progress) + elbowDeg * DEG;
      const reach = lerp(Math.hypot(down[0]-elbow[0],down[1]-elbow[1]),
        Math.hypot(up[0]-elbow[0],up[1]-elbow[1]), progress);
      const wristDeg = (raised ? 12 : -18) * turn +
        (lag * 14 + wave * 4 + inward * 10) * follow;
      return { raised, elbow, dx: -side * raise * 31, dy: -raise * 21, ux, uy, length, reach,
        dirX: side * Math.cos(angle), dirY: Math.sin(angle), wristRad: side*wristDeg*DEG,
        squeeze: raised ? .42 * turn : 0 };
    }

    function armPoint(x, y, a) {
      const dx = x-a.elbow[0], dy = y-a.elbow[1];
      const along = dx*a.ux + dy*a.uy;
      const hand = ease((along - a.length + 19)/49);
      const across = (dy*a.ux - dx*a.uy) * (1 - a.squeeze * hand);
      const r = a.wristRad * hand;
      const extra = along - a.length;
      const u = along + (a.reach-a.length)*ease(along/a.length)
        + extra*(Math.cos(r)-1) - across*Math.sin(r);
      const v = across*Math.cos(r) + extra*Math.sin(r);
      return [a.elbow[0] + a.dx + a.dirX*u - a.dirY*v,
              a.elbow[1] + a.dy + a.dirY*u + a.dirX*v];
    }

    // The same displacement field is sampled by the joined hands, sleeve
    // lining and flounce. Only the free cloth below the seam may trail.
    function foldedPoint(x, y, p, weight) {
      const cx = L.chest[0], d = Math.abs(x-cx);
      const center = 1-ease(d/219);
      const hug = clamp(p.ParamHugCloud || 0, 0, 1);
      const lift = clamp(p.ParamFoldLift || 0, -.5, 1);
      const rigid = 1-ease((d-56)/68);
      const forearm = 1-ease((d-52)/168);
      const tuck = ease((d-46)/118) * (1-ease((d-134)/108));
      const dx = (p.ParamFoldCarry || 0)*9*center + (cx-x)*
        (Math.max(0,lift)*.045*center + hug*(.025*rigid + .11*tuck));
      const dy = (p.ParamFoldBreath || 0)*6*(.5+.5*center)
        + lift*24*(.25+.75*center) + hug*(12+70*forearm);
      return [x + weight*dx, y - weight*dy];
    }

    // Root fraction, travel, secondary lag, maximum arc in model pixels.
    // A pendant turns about its mounting ring, independent of the cloth
    // it overlaps. Short chain links respond before the weighted fringe.
    const pendants = {
      Waist_Tassel_1: ['belt', .34, .19, .02, 17],
      Waist_Tassel_2: ['belt', .40, .22, .08, 20],
      Waist_Tassel_3: ['belt', .39, .18, .16, 17],
      Waist_Tassel_4: ['belt', .26, .37, .21, 33],
      Ankle_Tassel_R: ['belt', .31, .29, .39, 21],
      Hair_Knot_Tassel: ['tassel', .12, .22, .05, 24]
    };
    const sample = behavior.sampleSilk;
    function pendantPoint(point, v, x, y) {
      const [key, root, travel, offset, length] = point;
      if (v <= root) return [x,y];
      const f = (v-root)/(1-root), lag = offset + f*travel;
      const a = sample(key,lag);
      const follow = sample('cuffL',lag+.17) - sample('cuffL',lag);
      const bend = (.88*a + .46*follow) * f * (.7 + .3*f);
      return [x+length*bend, y-length*.17*bend*bend];
    }

    // Evaluate one travelling wave per mesh row. Fast ripples lag the
    // heavier swing. A small differential across each row opens the folds.
    function silkRow(id, v, row) {
      const sleeve = id.startsWith('Sleeve_');
      const rear = id === 'Skirt_Back', front = id === 'Skirt_Center';
      const side = id.endsWith('_L') ? 1 : -1;
      const root = sleeve ? .393 : rear ? .10 : .19;
      const t = clamp((v-root)/(1-root),0,1);
      const lag = (sleeve ? .82 : rear ? .69 : 1.10)*t + (side > 0 ? .055 : .19);
      const drive = sleeve ? (side>0 ? 'sleeveL' : 'sleeveR') : (side>0 ? 'hemL' : 'hemR');
      const swing = front || rear ? .54*sample('hemL',lag)+.46*sample('hemR',lag+.09) : sample(drive,lag);
      const curl = sample('cuffL',lag*.96+.11) - sample('cuffL',lag*.96+.39);
      const ripple = sample(drive,lag+.23) - sample(drive,lag);
      const flow = .93*swing + (sleeve ? .29 : .20)*curl + .31*ripple;
      const tension = t*t*(2-t);
      const span = sleeve ? 69 : rear ? 22 : front ? 49 : 81;
      row.dx = span*tension*flow;
      row.open = span*tension*(.105*curl + .061*swing);
      row.lift = span*tension*(.145*flow*flow + .055*ripple + .044*curl);
      row.twist = span*tension*(.051*curl - .032*swing);
    }

    function deformAllMeshes(p) {
      // Update live landmarks for hitTest & Cloud anchoring
      liveLandmarks.face = transformHeadPoint(L.head[0], L.head[1], 0.2, p);
      liveLandmarks.crown = transformHeadPoint(crownBase[0], crownBase[1], 0.1, p);
      liveLandmarks.hornL = transformHeadPoint(L.hornL[0], L.hornL[1], -0.2, p);
      liveLandmarks.hornR = transformHeadPoint(L.hornR[0], L.hornR[1], -0.2, p);
      liveLandmarks.cheekL = transformHeadPoint(L.cheekL[0], L.cheekL[1], 0.3, p);
      liveLandmarks.cheekR = transformHeadPoint(L.cheekR[0], L.cheekR[1], 0.3, p);
      // When hugging Little Blue Cloud, nestle cloud right inside her lifted cupped hands (ZERO gap!)
      const hugY = lerp(L.chest[1] + 55, L.chest[1] + 132, clamp(p.ParamHugCloud || 0, 0, 1));
      liveLandmarks.chest = transformBodyPoint(L.chest[0], hugY, p);
      liveLandmarks.palmL = transformBodyPoint(L.palmL[0], L.palmL[1], p);

      // Smooth dual-stance container crossfade (Folded <-> Relaxed, zero hard pop!)
      const fold = clamp(typeof p.ParamStanceFold === 'number' ? p.ParamStanceFold : 1, 0, 1);
      // Exclusive silhouettes prevent translucent extra hands on stance changes.
      const foldVis = fold >= .5;
      armsFoldStack.visible = foldVis;
      armsRelaxStack.visible = !foldVis;
      armsFoldStack.alpha = armsRelaxStack.alpha = 1;
      const armL = armPose(p, true), armR = armPose(p, false);

      // Update dynamic eye & mouth clipping masks + recessed orbital eye shadow + facial accents + delicate brows!
      const eyeRx = L.eyeRx || 23.6;
      const eyeRy = L.eyeRy || 13.6;
      drawDynamicEyeMask(eyeMaskR, eyeShadowGfxR, L.eyeR, eyeRx, eyeRy, p.ParamEyeROpen, p.ParamEyeRSmile, p.ParamEyeRSquint, p.ParamBrowRAngle, p.ParamEyeShadow, false, p);
      drawDynamicEyeMask(eyeMaskL, eyeShadowGfxL, L.eyeL, eyeRx, eyeRy, p.ParamEyeLOpen, p.ParamEyeLSmile, p.ParamEyeLSquint, p.ParamBrowLAngle, p.ParamEyeShadow, true, p);
      drawDynamicMouthMask(mouthMask, p);
      drawFaceExpressiveAccents(faceOverlayGfx, p);
      drawExpressiveBrows(browOverlayGfx, p);

      // Deform EVERY single triangulated mesh layer!
      for (let ei = 0; ei < meshEntries.length; ++ei) {
        const e = meshEntries[ei];
        const id = e.id;
        const { restXY, workXY, uNorm, vNorm, vCount } = e.data;
        const mesh = e.mesh;
        const cover = id.startsWith('CuffCover_');
        const drape = cover || id.startsWith('Sleeve_');
        const pendant = pendants[id];
        const skirt = id.startsWith('Skirt_');
        const silk = (skirt || (drape && !cover)) ? {} : null;

        const left = id.endsWith('_L');
        const arm = left ? armL : armR;
        if (e.part === 'PartArmsFolded') {
          mesh.visible = foldVis;
          if (!foldVis) continue;
        } else if (e.part === 'PartArmsRelaxed') {
          mesh.alpha = 1;
          mesh.visible = !foldVis && !(arm.raised ? id.startsWith('Arm_Relax_') : id.startsWith('Arm_Wave_'));
          if (!mesh.visible) continue;
        } else if (id === 'Brow_L' || id === 'Brow_R') {
          // Rendered crisply semi-translucent OVER silver bangs via browOverlayGfx!
          mesh.alpha = 0;
          mesh.visible = false;
          continue;
        } else if (id === 'Cheek_Blush') {
          mesh.alpha = clamp(p.ParamCheek, 0, 1) * 0.16;
          mesh.visible = mesh.alpha > 0.01;
        } else if (id === 'Mouth_Lip_Upper' || id === 'Mouth_Lip_Lower' || id === 'Mouth_Interior' || id === 'Mouth_Teeth_Upper' || id === 'Mouth_Teeth_Lower' || id === 'Mouth_Tongue') {
          // Drawn cleanly with calligraphy taper & zero-seam oral cavity in faceOverlayGfx!
          mesh.alpha = 0;
          mesh.visible = false;
          continue;
        } else if (id === 'Cheek_Puff_L') {
          mesh.alpha = clamp(p.ParamCheekPuffL, 0, 1);
          mesh.visible = mesh.alpha > 0.01;
        } else if (id === 'Cheek_Puff_R') {
          mesh.alpha = clamp(p.ParamCheekPuffR, 0, 1);
          mesh.visible = mesh.alpha > 0.01;
        } else if (id.startsWith('Eye_Lid')) {
          const open = id.endsWith('_L') ? p.ParamEyeLOpen : p.ParamEyeROpen;
          mesh.alpha = lidPresence(open);
          mesh.visible = mesh.alpha > .01;
        } else if (id === 'Eye_Highlight_L') {
          mesh.alpha = clamp(p.ParamEyeLGlint, 0, 1) * lidPresence(p.ParamEyeLOpen);
          mesh.visible = mesh.alpha > 0.01;
        } else if (id === 'Eye_Highlight_R') {
          mesh.alpha = clamp(p.ParamEyeRGlint, 0, 1) * lidPresence(p.ParamEyeROpen);
          mesh.visible = mesh.alpha > 0.01;
        } else if (id === 'Eye_Iris_L' || id === 'Eye_Sclera_L') {
          mesh.alpha = lidPresence(p.ParamEyeLOpen);
          mesh.visible = mesh.alpha > .01;
        } else if (id === 'Eye_Iris_R' || id === 'Eye_Sclera_R') {
          mesh.alpha = lidPresence(p.ParamEyeROpen);
          mesh.visible = mesh.alpha > .01;
        } else if (id === 'Ear_R' || id === 'Ear_L') {
          mesh.alpha = 1;
          mesh.visible = true;
        }

        if (!mesh.visible) continue;

        // Per-vertex deformation by anatomical group!
        if (id === 'Tail_Full' && e.tailWeights) {
          // Continuous 5-segment spline-skinned scaled dragon tail (ZERO breaks!)
          const { sVals } = e.tailWeights;
          const segs = [p.ParamTail01X, p.ParamTail02X, p.ParamTail03X, p.ParamTail04X, p.ParamTail05X];
          const rootPt = transformBodyPoint(L.tailRoot[0], L.tailRoot[1], p);
          const rootDx = rootPt[0] - L.tailRoot[0];
          const rootDy = rootPt[1] - L.tailRoot[1];
          for (let i = 0; i < vCount; ++i) {
            const s = sVals[i];
            const idxF = s * 4.0;
            const k0 = Math.min(3, Math.floor(idxF));
            const frac = idxF - k0;
            const bend = lerp(segs[k0], segs[k0 + 1], frac);
            // Lift the tip around the section concealed behind the hem. A continuous
            // rotation field keeps the tight curl rigid and avoids kinks at spine joins.
            const x = restXY[i * 2], y = restXY[i * 2 + 1];
            const tip = ease((488 - x) / 245);
            const ring = ease((x - 912) / 172) * ease((y - 972) / 241);
            const arc = (p.ParamTail05Y * 0.15 + bend * .19) * tip;
            const [tx, ty] = rot2D(x, y, 417, 1562, arc);
            workXY[i * 2] = tx + rootDx + ring * bend * 36 + tip * bend * 19;
            workXY[i * 2 + 1] = ty + rootDy - ring * (p.ParamTail01Y * 16 + bend * 17);
          }
          liveLandmarks.tailMid = [tailMidBase[0] + rootDx + segs[2] * 36, tailMidBase[1] + rootDy - segs[2] * 17];
          const tip = rot2D(tailTipBase[0], tailTipBase[1], 417, 1562, p.ParamTail05Y * .15 + segs[4] * .19);
          liveLandmarks.tailTip = [tip[0] + rootDx + segs[4] * 19, tip[1] + rootDy];
        } else if (id === 'Wing_R' || id === 'Wing_L') {
          const isL = id === 'Wing_L';
          const open = isL ? p.ParamWingLOpen : p.ParamWingROpen;
          const flap = isL ? p.ParamWingLFlap : p.ParamWingRFlap;
          const tipLag = isL ? (p.ParamWingLTipLag || 0) : (p.ParamWingRTipLag || 0);
          const openDelta = open - 0.45; // 0 at neutral
          const sign = isL ? 1 : -1;
          const pivX = e.pivot[0], pivY = e.pivot[1];
          const wingAngle = -sign * (openDelta * 24 + flap * 9.5) * DEG;
          const tipAngle = -sign * (tipLag * 13.5) * DEG;
          const spanScale = 1.0 + openDelta * 0.17;
          for (let i = 0; i < vCount; ++i) {
            let x = restXY[i * 2], y = restXY[i * 2 + 1];
            const distFrac = clamp(Math.abs(x - pivX) / 480.0, 0, 1);
            const outerTip = ease((distFrac - 0.38) / 0.62);
            // Keep shoulder root anchored, fold/unfold outer wingtip + elastic tip-lag & membrane billow!
            x = pivX + (x - pivX) * lerp(1.0, spanScale, distFrac);
            y += Math.sin(vNorm[i] * Math.PI) * (flap * 6.0 + tipLag * 8.5) * outerTip;
            const [rx, ry] = rot2D(x, y, pivX, pivY, wingAngle * distFrac + tipAngle * outerTip);
            const [tx, ty] = transformBodyPoint(rx, ry, p);
            workXY[i * 2] = tx;
            workXY[i * 2 + 1] = ty;
          }
        } else if (e.isHead) {
          // Specialized facial & head-attached mesh deformers!
          const yawNorm = clamp((p.ParamAngleX || 0) / 30.0, -1, 1);
          for (let i = 0; i < vCount; ++i) {
            let x = restXY[i * 2];
            let y = restXY[i * 2 + 1];
            const ut = uNorm[i];
            const vt = vNorm[i];

            if (id === 'Head_Base') {
              // Subtle 3D cheek-contour yaw fullness + expressive chipmunk cheek puff & poke dent!
              const jawBand = Math.sin(clamp((y - 265) / 145, 0, 1) * Math.PI);
              x += yawNorm * 4.2 * jawBand * (1 - Math.abs(ut * 2 - 1) * 0.45);
              const dL = Math.hypot(x - (L.cheekL[0] + 6), y - (L.cheekL[1] + 5));
              if (dL < 74) {
                const wL = (1 - dL / 74) * (1 - dL / 74);
                const push = p.ParamCheekPuffL * 17.5 - p.ParamCheekPressL * 11.5;
                x += push * wL;
                y += p.ParamCheekPuffL * 5.0 * wL;
              }
              const dR = Math.hypot(x - (L.cheekR[0] - 6), y - (L.cheekR[1] + 5));
              if (dR < 74) {
                const wR = (1 - dR / 74) * (1 - dR / 74);
                const push = p.ParamCheekPuffR * 17.5 - p.ParamCheekPressR * 11.5;
                x -= push * wR;
                y += p.ParamCheekPuffR * 5.0 * wR;
              }
            } else if (id === 'Eye_Iris_L' || id === 'Eye_Highlight_L') {
              // Bounded jewel iris tracking + startled pupil contraction + 0.78x liquid-glass highlight refraction!
              const isHl = id === 'Eye_Highlight_L';
              const pScale = isHl ? 0.78 : 1.0;
              const pupilS = isHl ? 1.0 : clamp(p.ParamPupilScale || 1.0, 0.78, 1.08);
              const gx = p.ParamEyeBallX * 6.8 * pScale;
              const gy = -p.ParamEyeBallY * 4.4 * pScale;
              const farL = clamp(-yawNorm, 0, 1);
              x = L.eyeL[0] + (x - L.eyeL[0]) * pupilS * (1 - farL * 0.085) + gx * EX[0] + gy * EY[0];
              y = L.eyeL[1] + (y - L.eyeL[1]) * pupilS + gx * EX[1] + gy * EY[1];
            } else if (id === 'Eye_Iris_R' || id === 'Eye_Highlight_R') {
              const isHl = id === 'Eye_Highlight_R';
              const pScale = isHl ? 0.78 : 1.0;
              const pupilS = isHl ? 1.0 : clamp(p.ParamPupilScale || 1.0, 0.78, 1.08);
              const gx = p.ParamEyeBallX * 6.4 * pScale;
              const gy = -p.ParamEyeBallY * 4.2 * pScale;
              const farR = clamp(yawNorm, 0, 1);
              x = L.eyeR[0] + (x - L.eyeR[0]) * pupilS * (1 - farR * 0.085) + gx * EX[0] + gy * EY[0];
              y = L.eyeR[1] + (y - L.eyeR[1]) * pupilS + gx * EX[1] + gy * EY[1];
            } else if (id.startsWith('Eye_Lid')) {
              const isL = id.endsWith('_L');
              const ec = isL ? L.eyeL : L.eyeR;
              const t = clamp((x - ec[0]) * (isL ? -1 : 1) / eyeRx, -1, 1);
              const farF = clamp(isL ? -yawNorm : yawNorm, 0, 1);
              const lift = lidMotion(t, isL ? p.ParamEyeLOpen : p.ParamEyeROpen,
                isL ? p.ParamEyeLSmile : p.ParamEyeRSmile,
                isL ? p.ParamEyeLSquint : p.ParamEyeRSquint,
                (isL ? p.ParamBrowLAngle : p.ParamBrowRAngle) || 0, id.startsWith('Eye_LidUpper'));
              x = ec[0] + (x - ec[0]) * (1 - farF * .095) + lift * EY[0];
              y += lift * EY[1];
            } else if (id === 'Eye_Sclera_L' || id === 'Eye_Sclera_R') {
              const isL = id === 'Eye_Sclera_L';
              const open = isL ? p.ParamEyeLOpen : p.ParamEyeROpen;
              const ec = isL ? L.eyeL : L.eyeR;
              const farF = clamp(isL ? -yawNorm : yawNorm, 0, 1);
              const dx = x - ec[0], dy = y - ec[1];
              const lu = (dx * EX[0] + dy * EX[1]) * (1 - farF * 0.09);
              const lv = (dx * EY[0] + dy * EY[1]) * Math.max(1, open / .78);
              x = ec[0] + lu * EX[0] + lv * EY[0];
              y = ec[1] + lu * EX[1] + lv * EY[1];
            } else if (id === 'Brow_L' || id === 'Brow_R') {
              const isL = id === 'Brow_L';
              const by = isL ? p.ParamBrowLY : p.ParamBrowRY;
              const ba = isL ? p.ParamBrowLAngle : p.ParamBrowRAngle;
              const bf = isL ? p.ParamBrowLForm : p.ParamBrowRForm;
              const t = ut * 2 - 1;
              const innerSign = isL ? -1 : 1;
              const lv = -by * 10.5 + ba * (innerSign * t) * 7.8 - bf * (1 - t * t) * 5.8;
              x += lv * EY[0];
              y += lv * EY[1];
            } else if (id === 'Hair_Ahoge') {
              const tip = (1 - vt) * (1 - vt);
              x += p.ParamAhogeX * 27.0 * tip;
              y -= p.ParamAhogeY * 14.5 * tip;
            } else if (id === 'HairBangs_R' || id === 'HairBangs_Center' || id === 'HairBangs_L') {
              const sway = id === 'HairBangs_L' ? p.ParamBangL : (id === 'HairBangs_R' ? p.ParamBangR : p.ParamHairFront);
              const w = vt * vt;
              x += sway * 7.8 * w;
              y += Math.abs(sway) * 2.6 * w;
            } else if (id === 'HairSide_R' || id === 'HairSide_L') {
              const w = vt * vt;
              const combPull = (id === 'HairSide_R' && (p.ParamArmRInward || 0) > 0.35)
                ? ((p.ParamArmRWave || 0) * 11.5 - (p.ParamArmRInward || 0) * 5.5) * w : 0;
              x += p.ParamHairSide * 10.2 * w + combPull;
            } else if (id === 'Horn_L' || id === 'Horn_R') {
              // 3D cylindrical foreshortening on dragon horns as head turns left/right!
              const isL = id === 'Horn_L';
              const farH = clamp(isL ? -yawNorm : yawNorm, 0, 1);
              const pivX = e.pivot[0];
              x = pivX + (x - pivX) * (1.0 - farH * 0.14);
            } else if (id === 'Ear_L' || id === 'Ear_R') {
              const isL = id === 'Ear_L';
              const twitch = isL ? p.ParamEarL : p.ParamEarR;
              const farE = clamp(isL ? -yawNorm : yawNorm, 0, 1);
              const pivX = e.pivot[0];
              x = pivX + (x - pivX) * (1.0 - farE * 0.22);
              const ang = (isL ? -1 : 1) * twitch * 11.5 * DEG;
              [x, y] = rot2D(x, y, e.pivot[0], e.pivot[1], ang);
            } else if (id === 'Hair_Knot_Tassel') {
              [x,y] = pendantPoint(pendant,vt,x,y);
            }

            const anchored = id === 'Head_Base' || id.startsWith('HairSide_') || id.startsWith('Horn_');
            const z = id.startsWith('HairBangs_') ? e.depth * 0.42 * vt : e.depth;
            const [tx, ty] = anchored ? hairRoot(x, y, p, z) : transformHeadPoint(x, y, z, p);
            workXY[i * 2] = tx;
            workXY[i * 2 + 1] = ty;
          }
        } else {
          // Body, HairBack, Sleeves, Skirt, Tassels, Arms, Hug Arms!
          for (let i = 0; i < vCount; ++i) {
            let x = restXY[i * 2];
            let y = restXY[i * 2 + 1];
            const vt = vNorm[i];
            if (silk && i % e.data.cols === 0) silkRow(id,vt,silk);

            if (id.startsWith('HairBack_')) {
              const free = ease((Math.abs(x - L.head[0]) - 150) / 141);
              x += p.ParamHairBack * 18 * free * ease((y - 315) / 266);
              const pt = hairRoot(x, y, p);
              workXY[i * 2] = pt[0];
              workXY[i * 2 + 1] = pt[1];
              continue;
            } else if (drape) {
              if (id.startsWith('Sleeve_Folded')) {
                const band = ease((y-585)/126) * (1-ease((y-912)/350));
                [x,y] = foldedPoint(x,y,p,band);
              } else {
                const band = cover ? 1 : ease((y-585)/148) * (1-ease((y-900)/336));
                const cuff = cover ? 1 : ease((Math.abs(x-L.chest[0])-120)/65);
                x += arm.dx * band * cuff;
                y += arm.dy * band * cuff;
              }
              if (!cover) {
                const across = 2*uNorm[i]-1;
                x += silk.dx + silk.open*across;
                y -= silk.lift + silk.twist*across;
              }
            } else if (id.startsWith('Arm_Wave_') || id.startsWith('Arm_Relax_')) {
              [x,y] = armPoint(x,y,arm);
            } else if (id === 'Torso_Upper') {
              // Subtle anatomical shoulder lift coupling when raising right or left arm!
              const rLift = clamp(p.ParamArmRRaise || 0, 0, 1);
              const lLift = clamp(p.ParamArmLRaise || 0, 0, 1);
              if (rLift > 0.02 && x < L.chest[0] - 58 && y < 640) {
                const sw = ease((L.chest[0] - 58 - x) / 95) * ease((640 - y) / 140);
                y -= rLift * 6.5 * sw;
                x -= rLift * 3.0 * sw;
              }
              if (lLift > 0.02 && x > L.chest[0] + 58 && y < 640) {
                const sw = ease((x - (L.chest[0] + 58)) / 95) * ease((640 - y) / 140);
                y -= lLift * 6.5 * sw;
                x += lLift * 3.0 * sw;
              }
            } else if (id === 'Arms_Folded') {
              [x,y] = foldedPoint(x,y,p,1);
            } else if (id.startsWith('Shoulder_Folded_')) {
              [x,y] = foldedPoint(x,y,p,ease((y-585)/126));
            } else if (pendant) {
              [x,y] = pendantPoint(pendant,vt,x,y);
            } else if (skirt) {
              // The side paintings overlap the thigh and ankle. Pin the
              // inner seam across that overlap while letting the train fan.
              const free = id === 'Skirt_Drape_R' ? ease((502-x)/125)
                : id === 'Skirt_Drape_L' ? ease((x-811)/135)
                : id === 'Skirt_Center' ? ease((x-606)/72)*(1-ease((x-719)/94))
                    * (1-ease((y-1410)/170)*ease((1860-y)/120))
                : 1;
              const across = 2*uNorm[i]-1;
              x += (silk.dx + silk.open*across) * free;
              y -= (silk.lift + silk.twist*across) * free;
            }

            const [tx, ty] = transformBodyPoint(x, y, p);
            workXY[i * 2] = tx;
            workXY[i * 2 + 1] = ty;
          }
        }

        // Push deformed vertex buffer straight to GPU!
        mesh.geometry.getBuffer('aVertexPosition').update();
      }
    }

    function updateCloudVisuals(cloudOut) {
      if (!cloudOut) return;
      const cp = cloudOut.params;
      cloudContainer.visible = cloudOut.visible;

      // Dynamic Z-layering (behind horn on horn orbit back-arc, inside hug arms when hugged, else front!)
      if (cloudOut.zLayer !== currentCloudZ) {
        currentCloudZ = cloudOut.zLayer;
        if (cloudContainer.parent) cloudContainer.parent.removeChild(cloudContainer);
        if (currentCloudZ === 'behindHorn') cloudBehindHornSlot.addChild(cloudContainer);
        else if (currentCloudZ === 'hugMid') cloudHugSlot.addChild(cloudContainer);
        else cloudFrontSlot.addChild(cloudContainer);
      }

      // Convert normalized stage [0..1] cloud position cleanly into container local coordinates!
      const scX = container.scale.x || 1;
      const scY = container.scale.y || 1;
      const localX = (cloudOut.x * lastStageW - container.position.x) / scX;
      const localY = (cloudOut.y * lastStageH - container.position.y) / scY;
      cloudContainer.position.set(localX, localY);

      // Area-preserving squash & stretch + velocity-coupled playful jelly banking!
      const grip = clamp(lastParams?.ParamHugCloud || 0, 0, 1);
      const targetScale = lerp((cloudOut.radiusPx * 2.18) / Math.max(cBaseW * Math.abs(scX), 1e-3),
        134 / cBaseW, grip);
      const sq = clamp(cp.ParamCloudSquash || 0, -0.35, 0.35);
      const sx = targetScale * (1 - sq * 0.45);
      const sy = targetScale * (1 + sq * 0.55);
      cloudContainer.scale.set(sx, sy);
      cloudContainer.rotation = clamp((cloudOut.vx || 0) * 0.38, -0.20, 0.20) * (1 - grip);

      // Crisp non-ghosting crossfade between Nano Banana Normal / Storm / Pillow body variants
      const storm = clamp(cp.ParamCloudStorm || 0, 0, 1);
      const pillow = clamp(cp.ParamCloudPillow || 0, 0, 1);
      const pilSharp = ease((pillow - 0.12) / 0.72);
      const blush = clamp(cp.ParamCloudBlush || 0, 0, 1);
      const cState = cp.ParamCloudState || 0;
      const isJealousHug = grip > 0.35 && ((lastParams?.ParamEyeShadow || 0) > 0.25 || (lastParams?.ParamCheekPuffL || 0) > 0.25);
      const isHappyArc = (cState === 10 || (grip > 0.38 && !isJealousHug)) && storm < 0.25 && pilSharp < 0.35;

      cloudSprites.Cloud_Body_Normal.mesh.alpha = clamp((1 - storm) * (1 - pilSharp), 0, 1);
      cloudSprites.Cloud_Body_Normal.mesh.visible = cloudSprites.Cloud_Body_Normal.mesh.alpha > 0.02;
      cloudSprites.Cloud_Body_Storm.mesh.alpha = storm;
      cloudSprites.Cloud_Body_Storm.mesh.visible = storm > 0.02;
      cloudSprites.Cloud_Body_Pillow.mesh.alpha = pilSharp;
      cloudSprites.Cloud_Body_Pillow.mesh.visible = pilSharp > 0.02;

      cloudSprites.Cloud_Blush.mesh.alpha = blush;
      cloudSprites.Cloud_Blush.mesh.visible = blush > 0.01;

      const bolt = clamp(cp.ParamCloudBolt || 0, 0, 1);
      cloudSprites.Cloud_Lightning.mesh.alpha = 0;
      cloudSprites.Cloud_Lightning.mesh.visible = false;
      cloudBoltGfx.clear();
      if (bolt > 0.04) {
        // Multi-branch glowing cyan-gold anime forked thunderbolt beneath Nano Banana storm cloud!
        const bPts = [2, 26, -16, 66, 2, 66, -14, 110, 26, 56, 8, 56, 20, 26];
        cloudBoltGfx.lineStyle(8.0, 0x70dcff, 0.34 * bolt).beginFill(0xffe96b, 0.96 * bolt)
          .drawPolygon(bPts).endFill();
        cloudBoltGfx.lineStyle(2.2, 0xffffff, 0.92 * bolt)
          .moveTo(5, 30).lineTo(-9, 62).lineTo(6, 62).lineTo(-8, 98);
        // Secondary mini crackle spark branch
        cloudBoltGfx.lineStyle(2.4, 0x9ef0ff, 0.85 * bolt)
          .moveTo(-12, 64).lineTo(-32, 82).moveTo(18, 54).lineTo(36, 70);
        cloudBoltGfx.lineStyle(0);
      }

      // Independent Cloud Eyes (glossy sapphire jewel eyes OR adorable mood arcs ^ ^ / u u + storm brows!)
      const eyeOpen = clamp(cp.ParamCloudEyeLOpen, 0, 1);
      const lookX = clamp(cp.ParamCloudLookX || 0, -1, 1) * 11.5;
      const lookY = clamp(cp.ParamCloudLookY || 0, -1, 1) * 7.8;
      const showPillowSleep = pillow > 0.45 && eyeOpen < 0.25;
      const showSpriteEyes = !isHappyArc && !showPillowSleep;
      const eyeDefs = [
        { key: 'Cloud_Eye_R', ox: -24 + lookX, oy: -2 + lookY },
        { key: 'Cloud_Eye_L', ox:  20 + lookX, oy: -6 + lookY }
      ];
      for (const ed of eyeDefs) {
        const sp = cloudSprites[ed.key];
        sp.mesh.visible = showSpriteEyes;
        if (!showSpriteEyes) continue;
        const { restXY, workXY, vCount } = sp.data;
        const vScale = Math.max(0.08, eyeOpen);
        for (let i = 0; i < vCount; ++i) {
          workXY[i * 2] = restXY[i * 2] + ed.ox;
          workXY[i * 2 + 1] = restXY[i * 2 + 1] * vScale + ed.oy;
        }
        sp.mesh.geometry.getBuffer('aVertexPosition').update();
      }

      // Expressive Cloud Accents Overlay (Happy ^ ^ eyes, Sleepy u u pillow eyes, Angry Storm brows!)
      cloudExprGfx.clear();
      if (isHappyArc) {
        cloudExprGfx.lineStyle(5.2, 0x2a4594, 0.94);
        for (const [cx, cy] of [[-24 + lookX * 0.5, 2], [20 + lookX * 0.5, -2]]) {
          for (let i = 0; i <= 8; ++i) {
            const t = -1 + 2 * (i / 8);
            const x = cx + t * 14;
            const y = cy - (1 - t * t) * 11;
            if (i === 0) cloudExprGfx.moveTo(x, y);
            else cloudExprGfx.lineTo(x, y);
          }
        }
        // Floating tiny ice-blue joy sparkles beside happy cloud!
        cloudExprGfx.lineStyle(0);
        for (const [sx0, sy0, sr] of [[-82, -54, 7.5], [84, -46, 6.0]]) {
          cloudExprGfx.beginFill(0xd8f3ff, 0.92).drawPolygon([
            sx0, sy0 - sr * 1.5, sx0 + sr * 0.35, sy0 - sr * 0.35,
            sx0 + sr * 1.4, sy0, sx0 + sr * 0.35, sy0 + sr * 0.35,
            sx0, sy0 + sr * 1.5, sx0 - sr * 0.35, sy0 + sr * 0.35,
            sx0 - sr * 1.4, sy0, sx0 - sr * 0.35, sy0 - sr * 0.35
          ]).endFill();
        }
      } else if (showPillowSleep) {
        // Peaceful closed u u sleeping curves on pillow cloud!
        cloudExprGfx.lineStyle(4.4, 0x4b5c9e, 0.88 * pillow);
        for (const [cx, cy] of [[-28, 4], [26, 2]]) {
          for (let i = 0; i <= 8; ++i) {
            const t = -1 + 2 * (i / 8);
            const x = cx + t * 15;
            const y = cy + (1 - t * t) * 8.5;
            if (i === 0) cloudExprGfx.moveTo(x, y);
            else cloudExprGfx.lineTo(x, y);
          }
        }
        cloudExprGfx.lineStyle(0);
      } else if (storm > 0.32) {
        // Adorable grumpy angled thundercloud brows above sapphire eyes!
        const sa = clamp((storm - 0.32) / 0.45, 0, 1);
        cloudExprGfx.lineStyle(5.2, 0x22264e, 0.92 * sa);
        cloudExprGfx.moveTo(-42 + lookX, -28 + lookY).lineTo(-10 + lookX, -15 + lookY);
        cloudExprGfx.moveTo(38 + lookX, -32 + lookY).lineTo(6 + lookX, -19 + lookY);
        cloudExprGfx.lineStyle(0);
      }
    }

    function computeStageAnchors(stageW, stageH) {
      lastStageW = Math.max(120, stageW || 720);
      lastStageH = Math.max(120, stageH || 810);
      const scX = container.scale.x || 1;
      const scY = container.scale.y || 1;
      const toNorm = (pt) => [
        (container.position.x + pt[0] * scX) / lastStageW,
        (container.position.y + pt[1] * scY) / lastStageH
      ];
      const f = toNorm(liveLandmarks.face);
      const cr = toNorm(liveLandmarks.crown);
      const hL = toNorm(liveLandmarks.hornL);
      const hR = toNorm(liveLandmarks.hornR);
      const ch = toNorm(liveLandmarks.chest);
      const pm = toNorm(liveLandmarks.palmL);
      return {
        stageW: lastStageW,
        stageH: lastStageH,
        faceX: f[0], faceY: f[1],
        faceW: 196 * Math.abs(scX),
        faceH: 220 * Math.abs(scY),
        crownX: cr[0], crownY: cr[1],
        hornLX: hL[0], hornLY: hL[1],
        hornRX: hR[0], hornRY: hR[1],
        chestX: ch[0], chestY: ch[1],
        palmX: pm[0], palmY: pm[1]
      };
    }

    function step(dtSec, state, stageW, stageH) {
      if (disposed) return null;
      const anchors = computeStageAnchors(stageW, stageH);
      const out = behavior.step(dtSec, state, anchors);
      lastParams = out.params;
      lastCloud = out.cloud;
      deformAllMeshes(out.params);
      updateCloudVisuals(out.cloud);
      return out;
    }

    // Read a small alpha map once per atlas, only on the first tap. Convert a point
    // in a deformed triangle back to UV space and ignore transparent pixels.
    const alphaPages = new Map();
    function hasInk(page, u, v) {
      if (!alphaPages.has(page)) {
        try {
          const canvas = document.createElement('canvas');
          canvas.width = canvas.height = 512;
          const ctx = canvas.getContext('2d', { willReadFrequently: true });
          ctx.drawImage(textures[page].baseTexture.resource.source, 0, 0, 512, 512);
          const rgba = ctx.getImageData(0, 0, 512, 512).data;
          const alpha = new Uint8Array(512 * 512);
          for (let i = 0; i < alpha.length; ++i) alpha[i] = rgba[i * 4 + 3];
          alphaPages.set(page, alpha);
        } catch (_) { alphaPages.set(page, null); }
      }
      const alpha = alphaPages.get(page);
      return !alpha || alpha[Math.floor(v * 512) * 512 + Math.floor(u * 512)] > 33;
    }

    function containsInk(entry, x, y) {
      const { mesh, data, atlas } = entry;
      if (!mesh.visible || !mesh.parent.visible || mesh.alpha * mesh.parent.alpha < .35) return false;
      const { workXY: xy, indices, uvs } = data;
      for (let i = 0; i < indices.length; i += 3) {
        const a = 2 * indices[i], b = 2 * indices[i + 1], c = 2 * indices[i + 2];
        if (x < Math.min(xy[a], xy[b], xy[c]) || x > Math.max(xy[a], xy[b], xy[c]) ||
            y < Math.min(xy[a+1], xy[b+1], xy[c+1]) || y > Math.max(xy[a+1], xy[b+1], xy[c+1])) continue;
        const bx = xy[b] - xy[a], by = xy[b+1] - xy[a+1];
        const cx = xy[c] - xy[a], cy = xy[c+1] - xy[a+1];
        const dx = x - xy[a], dy = y - xy[a+1];
        const det = bx * cy - by * cx;
        if (Math.abs(det) < 1e-6) continue;
        const wb = (dx * cy - dy * cx) / det, wc = (bx * dy - by * dx) / det;
        if (wb < 0 || wc < 0 || wb + wc > 1) continue;
        return hasInk(atlas.page, (1 - wb - wc) * uvs[a] + wb * uvs[b] + wc * uvs[c],
          (1 - wb - wc) * uvs[a+1] + wb * uvs[b+1] + wc * uvs[c+1]);
      }
      return false;
    }

    // Spec 4.5 strict HitArea priority: Cloud -> HornL/R -> CheekL/R -> Head -> Tail -> Body
    function hitTest(stageX, stageY, stageW, stageH) {
      const W_s = Math.max(1, stageW || lastStageW);
      const H_s = Math.max(1, stageH || lastStageH);
      const snx = stageX / W_s;
      const sny = stageY / H_s;

      // 1. Little Blue Cloud first!
      if (lastCloud && behavior.cloud && behavior.cloud.hitTest(snx, sny, W_s, H_s, lastCloud.radiusPx)) {
        return { area: 'cloud', side: '', stageNx: snx, stageNy: sny };
      }

      // Convert stage pixel to 1334x2000 model coordinates
      const scX = container.scale.x || 1;
      const scY = container.scale.y || 1;
      const mx = (stageX - container.position.x) / scX;
      const my = (stageY - container.position.y) / scY;

      const dist = (pt) => Math.hypot(mx - pt[0], my - pt[1]);

      const hit = (area, side = '') => ({ area, side, stageNx: snx, stageNy: sny });
      const visible = meshEntries.slice().reverse().find(e => containsInk(e, mx, my));
      if (!visible) return hit('');
      if (my < liveLandmarks.face[1] + 115) {
        for (const side of ['L', 'R']) {
          if (containsInk(entryById['Horn_' + side], mx, my)) return hit('horn' + side, side);
          if (dist(liveLandmarks['cheek' + side]) <= 31) return hit('cheek' + side, side);
        }
        return hit('head');
      }
      if (visible.id === 'Tail_Full') return hit('tail');
      return hit('body');
    }

    function dispose() {
      if (disposed) return;
      disposed = true;
      alphaPages.clear();
      behavior.cancelInteractions();
      if (container.parent) container.parent.removeChild(container);
      try {
        container.destroy({ children: true, texture: false, baseTexture: false });
      } catch (_) {}
      for (const tex of textures) {
        try { tex.destroy(true); } catch (_) {}
      }
    }

    return {
      container,
      behavior,
      manifest,
      baseWidth: W,
      baseHeight: H,
      step,
      hitTest,
      setPointer(nx, ny, stageNx, stageNy) { behavior.setPointer(nx, ny, stageNx, stageNy); },
      setStance(next) { behavior.setStance(next); },
      get stance() { return behavior.stance; },
      play(name, meta) { return behavior.triggerAction(name, meta); },
      beginHeadPat(stageNx) { return behavior.beginHeadPat(stageNx); },
      moveHeadPat(stageNx) { behavior.moveHeadPat(stageNx); },
      endHeadPat() { behavior.endHeadPat(); },
      triggerCloudDodge(stageNx, stageNy) {
        return behavior.cloud ? behavior.cloud.triggerDodge(stageNx, stageNy, lastCloud ? lastCloud.radiusPx : 48) : false;
      },
      leaveToClaude(force = false) { return behavior.triggerAction('leaveToClaude', { force }); },
      forceExpressionImmediate(key) { behavior.forceExpressionImmediate(key); },
      resetPhysics() { behavior.resetPhysicsVelocities(); },
      get action() { return behavior.action; },
      get actionLabel() { return behavior.actionLabel; },
      get params() { return lastParams; },
      get cloud() { return lastCloud; },
      snapshot() {
        return {
          params: lastParams ? Object.assign({}, lastParams) : null,
          cloud: lastCloud ? Object.assign({}, lastCloud.params) : null,
          landmarks: liveLandmarks,
          behavior: behavior.snapshot(),
          meshCount: meshEntries.length + cloudSpriteDefs.length
        };
      },
      dispose
    };
  }

  const api = { create: createGptDragonRig, buildSubdividedMeshData };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  if (root) root.EchoGptRig = api;
})(typeof window !== 'undefined' ? window : globalThis);
