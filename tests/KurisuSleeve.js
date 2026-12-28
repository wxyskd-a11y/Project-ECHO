'use strict';
// Exercise the exported sleeve as well as the controller. Signed joint
// angles alone cannot detect a change in the width of a deformed mesh.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '../site/live2d');
const core = vm.runInNewContext(fs.readFileSync(path.join(root, 'vendor/live2dcubismcore.min.js'), 'utf8') +
  ';Live2DCubismCore', { console, setTimeout, clearTimeout, process, require, __dirname, Buffer });

module.exports = function checkSleeve(stage) {
  const bytes = fs.readFileSync(path.join(root, 'model/Kurisu/Kurisu.moc3'));
  const moc = core.Moc.fromArrayBuffer(new Uint8Array(bytes).buffer);
  const model = core.Model.fromMoc(moc);
  try {
    const p = model.parameters, d = model.drawables;
    const id = d.ids.indexOf('ArtMeshLayerR');
    const vertices = d.vertexPositions[id], uv = d.vertexUvs[id];
    const { CanvasOriginY, PixelsPerUnit } = model.canvasinfo;
    const { shoulder, elbow, wristPivot } = globalThis.EchoOriginal.solveChest();
    const rows = new Map();
    p.values.set(p.defaultValues);
    model.update();
    // The upper line on the face now has its own mesh. As the lips part,
    // exactly one stroke's worth of opacity must remain across both layers.
    const seal = d.ids.indexOf('ArtMeshMouth_Seal');
    const lip = d.ids.indexOf('ArtMeshMouth_LipLine');
    const opening = p.ids.indexOf('ParamMouthOpenY');
    let previous = 1;
    for (let step = 0; step <= 20; step++) {
      p.values[opening] = step / 100;
      model.update();
      assert.ok(Math.abs(d.opacities[seal] + d.opacities[lip] - 1) < .001);
      assert.ok(d.opacities[seal] <= previous && previous - d.opacities[seal] < .1);
      previous = d.opacities[seal];
    }
    assert.ok(previous < .001, 'closed lip line remained visible during speech');
    p.values.set(p.defaultValues);
    model.update();
    // Cubism can still rasterize a hidden folded sleeve as a clipping mask.
    // The coat must cover the hair without depending on the hidden arms.
    for (const side of ['L', 'R']) {
      const coat = d.ids.indexOf('ArtMeshCape_' + side);
      const hair = d.ids.indexOf('ArtMeshBackHair_' + side);
      const sleeve = d.ids.indexOf('ArtMeshLayer' + side);
      assert.ok(d.renderOrders[hair] < d.renderOrders[coat] &&
        d.renderOrders[coat] < d.renderOrders[sleeve], 'back hair, coat and sleeve order');
      assert.equal(d.maskCounts[coat], 0, 'invisible arms must not punch holes in the coat');
    }
    // Keep the elbow crease clipped to the sleeve and let it release
    // when the elbow straightens, even during an interrupted chest pose.
    const pleat = d.ids.indexOf('ArtMeshChestPleat_R');
    assert.ok(pleat >= 0 && d.renderOrders[pleat] > d.renderOrders[id]);
    assert.deepEqual(Array.from(d.masks[pleat]), [id], 'crease clipped to right sleeve');
    const chest = p.ids.indexOf('ParamEchoChestR'), bend = p.ids.indexOf('ParamEchoElbowR');
    const creaseAt = (angle, load) => {
      p.values[bend] = angle;
      p.values[chest] = load;
      model.update();
      return d.opacities[pleat];
    };
    assert.ok(creaseAt(-1, 0) < .001, 'no chest crease on other gestures');
    assert.ok(creaseAt(0, 1) < .001, 'crease left over on straight sleeve');
    const partial = creaseAt(-.5, 1);
    assert.ok(partial > .2 && partial < .8 && creaseAt(-1, 1) > .99, 'crease follows elbow bend');
    p.values.set(p.defaultValues);
    model.update();
    const palm = d.ids.indexOf('ArtMeshHandwearR2');
    const shade = d.ids.indexOf('ArtMeshPalmShade_R');
    assert.ok(d.renderOrders[d.ids.indexOf('ArtMeshSash_Front')] < d.renderOrders[shade] &&
      d.renderOrders[shade] < d.renderOrders[palm], 'palm shadow above the tie and below the hand');
    const hand = d.vertexPositions[palm];
    const handLength = () => {
      let span = 0;
      for (let a = 0; a < hand.length; a += 2) {
        for (let b = a + 2; b < hand.length; b += 2) {
          span = Math.max(span, Math.hypot(hand[a]-hand[b], hand[a+1]-hand[b+1]));
        }
      }
      return span;
    };
    // Vary only the finger control. A layer swap or moving a rigid hand
    // cannot produce this gradual change in tip position relative to the cuff.
    const aperture = p.ids.indexOf('ParamEchoHandOpenR');
    const relaxed = hand.slice();
    const offset = i => Math.hypot(hand[i]-relaxed[i], hand[i+1]-relaxed[i+1]);
    const rowsUV = d.vertexUvs[palm].filter((_, i) => i % 2 === 1);
    const base = rowsUV.indexOf(Math.max(...rowsUV)) * 2;
    let lastTravel = 0;
    for (let step = 1; step <= 20; step++) {
      p.values[aperture] = step / 20;
      model.update();
      let travel = 0;
      for (let i = 0; i < hand.length; i += 2) travel = Math.max(travel, offset(i));
      assert.ok(travel > lastTravel && travel - lastTravel < .06 * handLength(),
        'finger mesh must unfold gradually');
      assert.ok(offset(base) < .001, 'finger control pulled the cuff');
      lastTravel = travel;
    }
    const openLength = handLength();
    assert.ok(lastTravel > .15 * openLength, 'missing finger articulation');
    p.values.set(p.defaultValues);
    model.update();
    // The hand grid runs from wrist to nails. Each pair of columns
    // brackets one finger. Compare the projected direction at its root
    // and tip in a moving frame, independent of the forearm rotation.
    const handUV = d.vertexUvs[palm];
    const strips = [...new Set(rowsUV)].sort((a, b) => b-a).map(v => {
      const row = [];
      for (let i = 0; i < handUV.length; i += 2) if (handUV[i+1] === v) row.push(i);
      return row.sort((a, b) => handUV[a] - handUV[b]);
    });
    const fingers = [5, 6, 8, 7].map((last, digit) => {
      const center = (r, axis) => {
        const row = strips[r], i = digit * 2;
        return (hand[row[i]+axis] + hand[row[i+1]+axis]) / 2;
      };
      const direction = r => Math.atan2(center(r+1, 1) - center(r, 1), center(r+1, 0) - center(r, 0));
      return () => {
        const root = direction(3);
        for (let r = 4; r < last; r++) {
          const delta = direction(r) - root;
          assert.ok(Math.cos(delta) > Math.cos(22 * Math.PI / 180),
            'finger ' + digit + ' bends sideways into a hook');
        }
      };
    });
    let contactFrames = 0;
    // Follow the same pairs of vertices even when the cuff swings sideways.
    for (let i = 0; i < vertices.length; i += 2) {
      const y = CanvasOriginY - PixelsPerUnit * vertices[i + 1];
      if (y < elbow[1] - (elbow[1] - shoulder[1]) * .4 ||
          y > elbow[1] + (wristPivot[1] - elbow[1]) * .7) continue;
      const row = rows.get(uv[i+1]) || [];
      row.push(i);
      rows.set(uv[i+1], row);
    }
    const widths = Array.from(rows.values(), row => {
      row.sort((a,b) => uv[a] - uv[b]);
      const a = row[0], b = row.at(-1);
      const length = () => Math.hypot(vertices[a]-vertices[b], vertices[a+1]-vertices[b+1]);
      const rest = length();
      return () => length() / rest;
    });
    assert.ok(widths.length >= 10, 'missing sleeve cross sections');
    const lining = d.ids.indexOf('ArtMeshUnderarm_R');
    const coat = d.ids.indexOf('ArtMeshCape_R');
    assert.ok(lining >= 0 && d.renderOrders[lining] > d.renderOrders[d.ids.indexOf('ArtMeshBody_Base')] &&
      d.renderOrders[lining] < d.renderOrders[coat], 'underarm panel tucked under jacket');
    const drape = p.ids.indexOf('ParamEchoDrapeR');
    assert.ok(drape >= 0 && d.opacities[lining] < .001);
    const handRest = hand.slice(), hemRest = d.vertexPositions[coat].slice();
    p.values[drape] = 1;
    model.update();
    assert.ok(d.opacities[lining] < .001 && d.opacities[pleat] < .001,
      'loose cloth must not reveal hidden lining or elbow creases');
    assert.deepEqual(hand, handRest, 'cloth simulation moved the fingers');
    assert.ok(hemRest.some((x, i) => Math.abs(x - d.vertexPositions[coat][i]) * PixelsPerUnit > 10),
      'coat hem should move independently of the hand');
    p.values.set(p.defaultValues);
    model.update();
    let rise = 0, fall = 0, tail = 0;
    const channels = p.ids.map(id => id.slice(5));
    let min = 1, max = 1;
    stage.driver.play('heart');
    stage.advance(3, values => {
      channels.forEach((key, j) => { if (key in values) p.values[j] = values[key]; });
      model.update();
      assert.ok(d.opacities[palm] > .999 && d.opacities[d.ids.indexOf('ArtMeshHandwearR3')] < .001,
        'the same palm must remain visible throughout the lift and return');
      for (const check of fingers) check();
      tail = values.EchoDrapeR;
      rise = Math.max(rise, tail);
      fall = Math.min(fall, tail);
      if (values.EchoChestR > .15) {
        assert.ok(d.opacities[lining] > .999, 'underarm panel missing during lift or return');
      }
      if (!values.EchoHandOpenR || values.EchoElbowR > -.8) {
        assert.ok(d.opacities[shade] < .001, 'no cast shadow before contact');
      }
      if (values.EchoChestR > .99 && values.EchoElbowR < -.93 && d.opacities[palm] > .99) {
        assert.ok(d.opacities[shade] > .2 && d.opacities[shade] < .5, 'missing soft contact shadow');
        const ratio = handLength() / openLength;
        assert.ok(ratio > .7 && ratio < .94, 'fingers should relax without collapsing at contact');
        contactFrames++;
      }
      for (const width of widths) {
        const ratio = width();
        min = Math.min(min, ratio);
        max = Math.max(max, ratio);
      }
    });
    console.log('Kurisu sleeve width range', min, max);
    assert.ok(rise > .4 && fall < -.4 && Math.abs(tail) < .04, 'fabric should trail, reverse and settle');
    assert.ok(d.opacities[lining] < .001, 'underarm panel visible after return');
    assert.ok(contactFrames > 0, 'missing visible chest contact');
    assert.ok(min > .82 && max < 1.2, 'sleeve pinched or ballooned during heart');
    stage.advance(1);
    const sleeves = ['R','L'].map(side => {
      const mesh = d.ids.indexOf('ArtMeshLayer' + side);
      const v = d.vertexPositions[mesh], ix = d.indices[mesh];
      const seam = globalThis.EchoOriginal.waveSleeve(model, side);
      const area = (a, b, c) => (v[b]-v[a])*(v[c+1]-v[a+1]) - (v[b+1]-v[a+1])*(v[c]-v[a]);
      return {side, check(weight) {
        const original = v.slice(), areas = [];
        for (let j=0; j<ix.length; j+=3) areas.push(area(ix[j]*2,ix[j+1]*2,ix[j+2]*2));
        seam(weight);
        let tip = 0;
        for (let j=0; j<v.length; j+=2) {
          assert.equal(v[j], original[j]);
          tip = Math.max(tip, (original[j+1]-v[j+1])*PixelsPerUnit);
        }
        for (let j=0; j<ix.length; j+=3) {
          const next = area(ix[j]*2,ix[j+1]*2,ix[j+2]*2);
          assert.ok(next * areas[j/3] >= 0, 'folded triangle ' + side + ' ' + j);
        }
        seam(0);
        assert.deepEqual(v, original);
        return tip;
      }};
    });
    for (const name of ['wave','waveBoth']) {
      stage.driver.play(name);
      const peaks = {R:0,L:0};
      stage.advance(3.6, values => {
        channels.forEach((key, j) => { if (key in values) p.values[j] = values[key]; });
        model.update();
        for (const {side, check} of sleeves) {
          const x = Math.max(0, Math.min(1, (values['EchoElbow'+side]-.48)/.32));
          if (x) peaks[side] = Math.max(peaks[side], check(x*x*(3-2*x)));
        }
      });
      assert.ok(peaks.R > 15 && (name === 'wave' ? peaks.L === 0 : peaks.L > 15));
    }
    console.log('Kurisu wave elbow seam, triangle orientation and recovery OK');
  } finally {
    model.release();
    moc._release();
  }
};
