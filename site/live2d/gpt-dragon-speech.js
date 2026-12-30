// Project ECHO — GPT Dragon Girl Japanese Phoneme / Mora Lip-Sync & Oral Viseme Engine
// Shared identically between Desktop WebView2, Transparent Pet, and Web Stage.
(function (root) {
  'use strict';

  const clamp = (x, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, x));
  const lerp = (a, b, t) => a + (b - a) * t;
  const smooth = (x) => {
    const t = clamp(x, 0, 1);
    return t * t * (3 - 2 * t);
  };

  // Exact spec Section 6.6 phoneme targets:
  // A = ParamMouthOpenY, F = ParamMouthForm, R = ParamMouthRound, T = ParamTongueShow, TY = ParamTongueY
  const VISEMES = {
    a:   { A: 0.82, F:  0.10, R: 0.05, T: 0.42, TY: -0.15 },
    i:   { A: 0.28, F:  0.68, R: 0.00, T: 0.10, TY:  0.45 },
    u:   { A: 0.22, F: -0.48, R: 0.72, T: 0.05, TY:  0.10 },
    e:   { A: 0.48, F:  0.44, R: 0.08, T: 0.22, TY:  0.22 },
    o:   { A: 0.61, F: -0.64, R: 0.90, T: 0.16, TY: -0.05 },
    n:   { A: 0.14, F: -0.08, R: 0.12, T: 0.08, TY:  0.28 },
    sil: { A: 0.00, F:  0.00, R: 0.00, T: 0.00, TY:  0.00 }
  };

  const BILABIAL = new Set(['m', 'b', 'p']);

  // GPT Dragon Girl vocabulary + common Japanese readings (sorted longest-first)
  const JA_WORDS = [
    ['お疲れさま', 'おつかれさま'], ['ありがとう', 'ありがとう'], ['おかえり', 'おかえり'],
    ['大丈夫', 'だいじょうぶ'], ['集中', 'しゅうちゅう'], ['変数', 'へんすう'],
    ['最初', 'さいしょ'], ['最後', 'さいご'], ['一行', 'いちぎょう'], ['一緒', 'いっしょ'],
    ['時間', 'じかん'], ['今日', 'きょう'], ['少し', 'すこし'], ['全部', 'ぜんぶ'],
    ['本当', 'ほんとう'], ['普通', 'ふつう'], ['無理', 'むり'], ['確認', 'かくにん'],
    ['整理', 'せいり'], ['解決', 'かいけつ'], ['質問', 'しつもん'], ['応援', 'おうえん'],
    ['休憩', 'きゅうけい'], ['予定', 'よてい'], ['計画', 'けいかく'], ['記憶', 'きおく'],
    ['名前', 'なまえ'], ['飾り', 'かざり'], ['感覚', 'かんかく'], ['答え', 'こたえ'],
    ['続き', 'つづき'], ['一手', 'いって'], ['三回', 'さんかい'], ['一周', 'いっしゅう'],
    ['お茶', 'おちゃ'], ['褒め', 'ほめ'], ['読ん', 'よん'], ['書い', 'かい'],
    ['見せて', 'みせて'], ['見て', 'みて'], ['気づい', 'きづい'], ['覚え', 'おぼえ'],
    ['押した', 'おした'], ['戻って', 'もどって'], ['上がって', 'あがって'], ['抜い', 'ぬい'],
    ['降って', 'ふって'], ['片づけ', 'かたづけ'], ['探し', 'さがし'], ['探す', 'さがす'],
    ['やり直', 'やりなお'], ['早い', 'はやい'], ['嫌', 'いや'], ['急に', 'きゅうに'],
    ['別に', 'べつに'], ['自分', 'じぶん'], ['私', 'わたし'], ['今', 'いま'],
    ['雪', 'ゆき'], ['角', 'つの'], ['尻尾', 'しっぽ'], ['尾', 'お'], ['雲', 'くも'],
    ['頭', 'あたま'], ['肩', 'かた'], ['力', 'ちから'], ['紙', 'かみ'], ['行', 'ぎょう'],
    ['値', 'あたい'], ['子', 'こ'], ['先', 'さき'], ['分', 'ふん'], ['時', 'じ'],
    ['手', 'て'], ['目', 'め'], ['顔', 'かお'], ['髪', 'かみ'], ['声', 'こえ'],
    ['gpt', 'じーぴーてぃー'], ['claude', 'くろーど'], ['echo', 'えこー'],
    ['openai', 'おーぷんえーあい'], ['专注', 'しゅうちゅう'], ['你好', 'こんにちは']
  ].sort((a, b) => b[0].length - a[0].length);

  const KANA_MAP = {
    'あ': ['', 'a'], 'い': ['', 'i'], 'う': ['', 'u'], 'え': ['', 'e'], 'お': ['', 'o'],
    'ぁ': ['', 'a'], 'ぃ': ['', 'i'], 'ぅ': ['', 'u'], 'ぇ': ['', 'e'], 'ぉ': ['', 'o'],
    'か': ['k', 'a'], 'き': ['k', 'i'], 'く': ['k', 'u'], 'け': ['k', 'e'], 'こ': ['k', 'o'],
    'が': ['g', 'a'], 'ぎ': ['g', 'i'], 'ぐ': ['g', 'u'], 'げ': ['g', 'e'], 'ご': ['g', 'o'],
    'さ': ['s', 'a'], 'し': ['s', 'i'], 'す': ['s', 'u'], 'せ': ['s', 'e'], 'そ': ['s', 'o'],
    'ざ': ['z', 'a'], 'じ': ['z', 'i'], 'ず': ['z', 'u'], 'ぜ': ['z', 'e'], 'ぞ': ['z', 'o'],
    'た': ['t', 'a'], 'ち': ['t', 'i'], 'つ': ['t', 'u'], 'て': ['t', 'e'], 'と': ['t', 'o'],
    'だ': ['d', 'a'], 'ぢ': ['d', 'i'], 'づ': ['d', 'u'], 'で': ['d', 'e'], 'ど': ['d', 'o'],
    'な': ['n', 'a'], 'に': ['n', 'i'], 'ぬ': ['n', 'u'], 'ね': ['n', 'e'], 'の': ['n', 'o'],
    'は': ['h', 'a'], 'ひ': ['h', 'i'], 'ふ': ['h', 'u'], 'へ': ['h', 'e'], 'ほ': ['h', 'o'],
    'ば': ['b', 'a'], 'び': ['b', 'i'], 'ぶ': ['b', 'u'], 'べ': ['b', 'e'], 'ぼ': ['b', 'o'],
    'ぱ': ['p', 'a'], 'ぴ': ['p', 'i'], 'ぷ': ['p', 'u'], 'ぺ': ['p', 'e'], 'ぽ': ['p', 'o'],
    'ま': ['m', 'a'], 'み': ['m', 'i'], 'む': ['m', 'u'], 'め': ['m', 'e'], 'も': ['m', 'o'],
    'や': ['y', 'a'], 'ゆ': ['y', 'u'], 'よ': ['y', 'o'],
    'ゃ': ['y', 'a'], 'ゅ': ['y', 'u'], 'ょ': ['y', 'o'],
    'ら': ['r', 'a'], 'り': ['r', 'i'], 'る': ['r', 'u'], 'れ': ['r', 'e'], 'ろ': ['r', 'o'],
    'わ': ['w', 'a'], 'を': ['', 'o'], 'ん': ['n', 'n']
  };

  function katakanaToHiragana(str) {
    let out = '';
    for (let i = 0; i < str.length; ++i) {
      const c = str.charCodeAt(i);
      out += (c >= 0x30A1 && c <= 0x30F6) ? String.fromCharCode(c - 0x60) : str[i];
    }
    return out;
  }

  function textToPhonemes(text) {
    // Delegate to EchoOriginal if loaded and compatible, else run standalone analyzer
    const clean = String(text || '')
      .replace(/\[EMO\s*:[^\]]*\]/gi, '')
      .replace(/\n+\s*(?:\[ZH\]|【中文】|中文[:：])[\s\S]*$/i, '')
      .trim();
    if (!clean) return [];

    let norm = katakanaToHiragana(clean.toLowerCase());
    for (const [word, reading] of JA_WORDS) {
      if (norm.includes(word)) norm = norm.split(word).join(reading);
    }

    const items = [];
    let lastVowel = 'a';
    for (let i = 0; i < norm.length; ++i) {
      const ch = norm[i];
      if (ch === 'っ') {
        items.push({ v: 'sil', c: 'q', dur: 0.075, bilabial: false });
        continue;
      }
      if (ch === 'ー') {
        items.push({ v: lastVowel, c: '', dur: 0.11, bilabial: false });
        continue;
      }
      if (/[、,，\s]/.test(ch)) {
        items.push({ v: 'sil', c: 'p', dur: 0.14, bilabial: false });
        continue;
      }
      if (/[。！？!?…\n]/.test(ch)) {
        items.push({ v: 'sil', c: 'p', dur: 0.24, bilabial: false });
        continue;
      }
      const mapped = KANA_MAP[ch];
      if (mapped) {
        let [cons, vow] = mapped;
        // Handle palatalized digraphs (きゃ, しゅ, ちょ, etc.)
        const next = norm[i + 1];
        if (next && (next === 'ゃ' || next === 'ゅ' || next === 'ょ')) {
          vow = KANA_MAP[next][1];
          ++i;
        }
        if (BILABIAL.has(cons)) {
          items.push({ v: 'sil', c: cons, dur: 0.042, bilabial: true });
        }
        items.push({ v: vow, c: cons, dur: vow === 'n' ? 0.085 : 0.118, bilabial: false });
        if (vow !== 'n') lastVowel = vow;
        continue;
      }
      // ASCII / fallback syllables
      if (/[aeiou]/.test(ch)) {
        items.push({ v: ch, c: '', dur: 0.105, bilabial: false });
        lastVowel = ch;
      } else if (/[mbp]/.test(ch)) {
        items.push({ v: 'sil', c: ch, dur: 0.042, bilabial: true });
      } else if (/[\u4e00-\u9fff]/.test(ch)) {
        // Unmapped kanji: deterministic smooth mora alternation
        const cycle = ['a', 'i', 'o', 'e', 'u'][ch.charCodeAt(0) % 5];
        items.push({ v: cycle, c: '', dur: 0.115, bilabial: false });
        lastVowel = cycle;
      }
    }
    return items;
  }

  function buildTimeline(text, rate = 1.0) {
    const tokens = textToPhonemes(text);
    const invRate = 1 / clamp(Number(rate) || 1.0, 0.6, 1.8);
    const cues = [];
    let t = 0;
    for (const tok of tokens) {
      const d = tok.dur * invRate;
      cues.push({ t, d, v: tok.v, bilabial: !!tok.bilabial });
      t += d;
    }
    return { cues, duration: t };
  }

  function normalizeVowel(v) {
    const s = String(v || 'sil').toLowerCase();
    if (s === 'a' || s === 'aa') return 'a';
    if (s === 'i' || s === 'iy') return 'i';
    if (s === 'u' || s === 'uw') return 'u';
    if (s === 'e' || s === 'eh') return 'e';
    if (s === 'o' || s === 'ow') return 'o';
    if (s === 'n' || s === 'ng') return 'n';
    return 'sil';
  }

  function sampleCues(cues, tSec) {
    if (!cues || !cues.length) return { v: 'sil', weight: 0, nextV: 'sil', nextBlend: 0 };
    let lo = 0, hi = cues.length - 1, idx = -1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const c = cues[mid];
      if (tSec < c.t) hi = mid - 1;
      else if (tSec >= c.t + c.d) lo = mid + 1;
      else { idx = mid; break; }
    }
    if (idx < 0) return { v: 'sil', weight: 0, nextV: 'sil', nextBlend: 0 };
    const cur = cues[idx];
    const u = clamp((tSec - cur.t) / Math.max(cur.d, 1e-4), 0, 1);
    const v = normalizeVowel(cur.v);
    // Natural syllable attack/release bell curve (stays strictly closed on bilabial/sil;
    // keeps smooth legato continuity across adjacent voiced vowels so speech flows naturally!)
    let env = 0;
    if (v !== 'sil') {
      const prevOpen = idx > 0 && normalizeVowel(cues[idx - 1].v) !== 'sil';
      const nextOpen = idx + 1 < cues.length && normalizeVowel(cues[idx + 1].v) !== 'sil';
      const atk = prevOpen ? (0.48 + 0.52 * smooth(u / 0.24)) : smooth(u / 0.24);
      const rel = nextOpen ? (0.48 + 0.52 * (1 - smooth((u - 0.72) / 0.28))) : (1 - smooth((u - 0.72) / 0.28));
      env = atk * rel;
    }
    // 35ms anticipatory co-articulation into next non-silent phoneme (shape only!)
    let nextV = v;
    let nextBlend = 0;
    const rem = (cur.t + cur.d) - tSec;
    if (rem <= 0.035 && idx + 1 < cues.length) {
      const nxt = cues[idx + 1];
      const nv = normalizeVowel(nxt.v);
      if (nv !== 'sil') {
        nextV = nv;
        nextBlend = smooth((0.035 - rem) / 0.035) * 0.45;
      }
    }
    return { v, weight: env, nextV, nextBlend };
  }

  function sampleLevels(levels, hz, tSec) {
    if (!levels || !levels.length) return -1;
    const f = tSec * (Number(hz) || 40);
    if (f < 0 || f >= levels.length) return 0;
    const i0 = Math.floor(f);
    const i1 = Math.min(levels.length - 1, i0 + 1);
    const frac = f - i0;
    const raw = lerp(Number(levels[i0]) || 0, Number(levels[i1]) || 0, frac);
    return clamp(raw / 255, 0, 1);
  }

  function createSpeechDriver() {
    let cachedText = '';
    let cachedRate = 1.0;
    let cachedTimeline = { cues: [], duration: 0 };
    let activeTrackKey = '';
    let trackStartClockMs = 0;
    let speakingWeight = 0;
    let curA = 0, curF = 0, curR = 0, curT = 0, curTY = 0;

    function reset() {
      speakingWeight = 0;
      curA = curF = curR = curT = curTY = 0;
      activeTrackKey = '';
    }

    function step(dtSec, state, clockMs, exprMouthForm = -0.08, exprMouthOpen = 0) {
      const dt = clamp(dtSec, 0, 0.05);
      const st = state || {};
      const pendingOnly = !!st.speechPending && !st.speaking;
      const isSpeaking = !!st.speaking && !pendingOnly;

      // 80ms smooth release tail on stop / cancel / pending
      const targetSw = isSpeaking ? 1 : 0;
      const rateSw = isSpeaking ? (1 / 0.045) : (1 / 0.080);
      speakingWeight = clamp(speakingWeight + (targetSw - speakingWeight) * Math.min(1, dt * rateSw), 0, 1);

      let rawA = 0, rawF = 0, rawR = 0, rawT = 0, rawTY = 0;

      if (isSpeaking) {
        const track = st.mouthTrack || null;
        const rate = track && Number(track.rate) > 0 ? Number(track.rate) : 1.0;
        const trackText = track && track.text ? String(track.text) : '';
        const trackKey = track ? `${track.startedMs || 0}|${trackText.slice(0, 64)}` : 'cadence';

        if (trackKey !== activeTrackKey) {
          activeTrackKey = trackKey;
          trackStartClockMs = clockMs;
        }

        // Elapsed time in seconds along the audio/text track (monotonic + optional audio anchor)
        let tSec = Math.max(0, (clockMs - trackStartClockMs) / 1000);
        if (track && typeof track.elapsedMs === 'number' && isFinite(track.elapsedMs)) {
          tSec = Math.max(0, track.elapsedMs / 1000);
        } else if (track && track.anchor && typeof track.anchor.elapsedMs === 'number') {
          tSec = Math.max(0, track.anchor.elapsedMs / 1000);
        } else if (track && typeof track.startedMs === 'number' && track.startedMs > 1e11 && Date.now() - track.startedMs >= 0 && Date.now() - track.startedMs < 60000) {
          // Real wall-clock audio start synchronization (never double-multiply already-stretched PCM!)
          tSec = Math.max(0, (Date.now() - track.startedMs) / 1000);
        }

        // Priority 1: Explicit viseme cues
        let cues = (track && Array.isArray(track.cues) && track.cues.length) ? track.cues : null;
        let duration = 0;
        if (cues) {
          const last = cues[cues.length - 1];
          duration = (last.t || 0) + (last.d || 0.1);
        } else if (trackText) {
          // Priority 2/3: Japanese phoneme/mora timeline
          if (trackText !== cachedText || rate !== cachedRate) {
            cachedText = trackText;
            cachedRate = rate;
            cachedTimeline = buildTimeline(trackText, rate);
          }
          cues = cachedTimeline.cues;
          duration = cachedTimeline.duration;
        }

        const level = (track && Array.isArray(track.levels) && track.levels.length)
          ? sampleLevels(track.levels, track.hz || 40, tSec)
          : -1;

        if (cues && cues.length) {
          // If speech runs longer than text estimate while audio still active, gently wrap on phrase boundary
          const tSample = duration > 0.1 ? (level >= 0 ? Math.min(tSec, duration) : (tSec % (duration + 0.18))) : 0;
          const s = sampleCues(cues, tSample);
          const curVis = VISEMES[s.v] || VISEMES.sil;
          const nxtVis = VISEMES[s.nextV] || curVis;

          // Anticipatory co-articulation shapes F and R 35ms early without opening jaw early!
          const shapedF = lerp(curVis.F, nxtVis.F, s.nextBlend);
          const shapedR = lerp(curVis.R, nxtVis.R, s.nextBlend);

          let amp = s.weight;
          if (level >= 0) {
            // Audio envelope modulates phoneme amplitude faithfully (silence gates mouth shut!)
            const voiced = smooth((level - 0.04) / 0.22);
            amp = voiced * (0.35 + 0.65 * s.weight) * (0.55 + 0.55 * level);
          }
          rawA = curVis.A * amp;
          rawF = shapedF * Math.max(amp, s.nextBlend);
          rawR = shapedR * Math.max(amp, s.nextBlend);
          rawT = curVis.T * amp;
          rawTY = curVis.TY;
        } else if (level >= 0) {
          // Priority 4: Pure audio energy envelope
          const voiced = smooth((level - 0.04) / 0.20);
          const phase = (tSec * 4.7) % 1;
          rawA = clamp(voiced * (0.28 + 0.68 * level), 0, 0.92);
          rawF = Math.sin(phase * Math.PI * 2) * 0.35 * voiced;
          rawR = Math.max(0, -rawF) * 0.7;
          rawT = 0.24 * rawA;
          rawTY = 0;
        } else {
          // Fallback natural Japanese cadence (only when speaking=true without track)
          const cycle = ['a', 'e', 'o', 'i', 'sil', 'a', 'u', 'e'];
          const idx = Math.floor(tSec / 0.145) % cycle.length;
          const u = (tSec / 0.145) - Math.floor(tSec / 0.145);
          const v = cycle[idx];
          const vis = VISEMES[v];
          const env = v === 'sil' ? 0 : smooth(u / 0.26) * (1 - smooth((u - 0.70) / 0.30));
          rawA = vis.A * env;
          rawF = vis.F * env;
          rawR = vis.R * env;
          rawT = vis.T * env;
          rawTY = vis.TY;
        }
      }

      // Smooth actuator inertia (crisp 30ms attack, 55ms release — no sluggish rubber mouth)
      const alphaUp = 1 - Math.exp(-dt / 0.028);
      const alphaDn = 1 - Math.exp(-dt / 0.048);
      curA += (rawA - curA) * (rawA > curA ? alphaUp : alphaDn);
      curF += (rawF - curF) * alphaUp;
      curR += (rawR - curR) * alphaUp;
      curT += (rawT - curT) * alphaUp;
      curTY += (rawTY - curTY) * alphaDn;

      // Blend speaking output with expression baseline (expression owns mouth when silent)
      const w = speakingWeight;
      const finalA = clamp(lerp(exprMouthOpen, curA, w), 0, 1);
      // Spec 6.6: Ffinal = 0.82*F + 0.18*M, preventing smile from flattening rounded u/o!
      const exprShare = exprMouthForm * (1 - 0.72 * curR);
      const speechForm = 0.82 * curF + 0.18 * exprShare;
      const finalF = clamp(lerp(exprMouthForm, speechForm, w), -1, 1);
      const finalR = clamp(curR * w, 0, 1);

      // Derived oral channels with strict closure threshold at A < 0.04!
      let oralDepth = 0, teethUpper = 0, teethLower = 0, tongueShow = 0, tongueY = 0;
      if (finalA >= 0.04) {
        oralDepth = clamp(1.25 * finalA, 0, 1);
        teethUpper = clamp(0.55 * finalA + 0.35 * Math.max(finalF, 0), 0, 1);
        teethLower = clamp(0.18 * finalA, 0, 1);
        tongueShow = clamp(lerp(0.22 * finalA, curT, w), 0, 1);
        tongueY = clamp(curTY * w, -1, 1);
      }

      return {
        ParamMouthOpenY: finalA,
        ParamMouthForm: finalF,
        ParamMouthRound: finalR,
        ParamOralDepth: oralDepth,
        ParamTeethUpper: teethUpper,
        ParamTeethLower: teethLower,
        ParamTongueShow: tongueShow,
        ParamTongueY: tongueY,
        speakingWeight: w
      };
    }

    return { step, reset, textToPhonemes, buildTimeline };
  }

  const api = { create: createSpeechDriver, textToPhonemes, buildTimeline, VISEMES };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  if (root) root.EchoGptSpeech = api;
})(typeof window !== 'undefined' ? window : globalThis);
