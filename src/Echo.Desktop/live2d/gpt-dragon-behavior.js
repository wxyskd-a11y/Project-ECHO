// Project ECHO — GPT Dragon Girl Behavior, 16-Expression Matrix, 120Hz Fixed-Step Physics & 8-Interaction Controller
// Shared identically between Desktop WebView2, Transparent Pet, and Web Stage.
(function (root) {
  'use strict';

  const clamp = (x, lo = -1, hi = 1) => Math.min(hi, Math.max(lo, x));
  const lerp = (a, b, t) => a + (b - a) * t;
  const smooth = (x) => {
    const t = clamp(x, 0, 1);
    return t * t * (3 - 2 * t);
  };

  function makeRng(seed) {
    let a = (seed >>> 0) || 0x20261229;
    return () => {
      a |= 0;
      a = (a + 0x6D2B79F5) | 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  // Exact 16-Expression Parameter Matrix (v8.1: natural, luminous, refined anime expressions — soft lips, brows, blush & lashes!)
  const EXPRESSIONS = {
    daily:      { ParamEyeLOpen: 0.78, ParamEyeROpen: 0.78, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.00, ParamEyeRSquint: 0.00, ParamEyeLGlint: 0.76, ParamEyeRGlint: 0.76, ParamEyeSide:  0.00, ParamEyeBallY:  0.00, ParamBrowLY:  0.00, ParamBrowRY:  0.00, ParamBrowLAngle:  0.00, ParamBrowRAngle:  0.00, ParamBrowLForm:  0.00, ParamBrowRForm:  0.00, ParamMouthForm: -0.04, ParamMouthOpenY: 0.00, ParamMouthCornerL:  0.00, ParamMouthCornerR:  0.00, ParamCheek: 0.04, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ:  0.0 },
    smile:      { ParamEyeLOpen: 0.74, ParamEyeROpen: 0.74, ParamEyeLSmile: 0.30, ParamEyeRSmile: 0.30, ParamEyeLSquint: 0.06, ParamEyeRSquint: 0.06, ParamEyeLGlint: 0.86, ParamEyeRGlint: 0.86, ParamEyeSide:  0.04, ParamEyeBallY:  0.00, ParamBrowLY:  0.08, ParamBrowRY:  0.08, ParamBrowLAngle: -0.06, ParamBrowRAngle: -0.06, ParamBrowLForm:  0.12, ParamBrowRForm:  0.12, ParamMouthForm:  0.26, ParamMouthOpenY: 0.00, ParamMouthCornerL:  0.09, ParamMouthCornerR:  0.09, ParamCheek: 0.14, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ:  2.0 },
    proud:      { ParamEyeLOpen: 0.63, ParamEyeROpen: 0.66, ParamEyeLSmile: 0.28, ParamEyeRSmile: 0.28, ParamEyeLSquint: 0.18, ParamEyeRSquint: 0.16, ParamEyeLGlint: 0.88, ParamEyeRGlint: 0.88, ParamEyeSide:  0.14, ParamEyeBallY: -0.12, ParamBrowLY:  0.24, ParamBrowRY:  0.18, ParamBrowLAngle:  0.04, ParamBrowRAngle:  0.08, ParamBrowLForm:  0.22, ParamBrowRForm:  0.18, ParamMouthForm:  0.34, ParamMouthOpenY: 0.00, ParamMouthCornerL:  0.16, ParamMouthCornerR:  0.07, ParamCheek: 0.12, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ: -4.0 },
    smirk:      { ParamEyeLOpen: 0.54, ParamEyeROpen: 0.72, ParamEyeLSmile: 0.16, ParamEyeRSmile: 0.05, ParamEyeLSquint: 0.30, ParamEyeRSquint: 0.08, ParamEyeLGlint: 0.88, ParamEyeRGlint: 0.88, ParamEyeSide: -0.34, ParamEyeBallY:  0.02, ParamBrowLY: -0.10, ParamBrowRY:  0.32, ParamBrowLAngle:  0.30, ParamBrowRAngle: -0.18, ParamBrowLForm:  0.08, ParamBrowRForm:  0.28, ParamMouthForm:  0.24, ParamMouthOpenY: 0.01, ParamMouthCornerL: -0.04, ParamMouthCornerR:  0.34, ParamCheek: 0.10, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ:  4.8 },
    disdain:    { ParamEyeLOpen: 0.46, ParamEyeROpen: 0.58, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.38, ParamEyeRSquint: 0.22, ParamEyeLGlint: 0.38, ParamEyeRGlint: 0.38, ParamEyeSide:  0.58, ParamEyeBallY: -0.16, ParamBrowLY: -0.12, ParamBrowRY:  0.16, ParamBrowLAngle:  0.40, ParamBrowRAngle:  0.12, ParamBrowLForm: -0.18, ParamBrowRForm: -0.10, ParamMouthForm: -0.18, ParamMouthOpenY: 0.00, ParamMouthCornerL: -0.10, ParamMouthCornerR:  0.05, ParamCheek: 0.02, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ: -5.2 },
    speechless: { ParamEyeLOpen: 0.48, ParamEyeROpen: 0.48, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.26, ParamEyeRSquint: 0.26, ParamEyeLGlint: 0.20, ParamEyeRGlint: 0.20, ParamEyeSide:  0.00, ParamEyeBallY: -0.16, ParamBrowLY:  0.02, ParamBrowRY:  0.02, ParamBrowLAngle:  0.00, ParamBrowRAngle:  0.00, ParamBrowLForm: -0.34, ParamBrowRForm: -0.34, ParamMouthForm: -0.10, ParamMouthOpenY: 0.00, ParamMouthCornerL:  0.00, ParamMouthCornerR:  0.00, ParamCheek: 0.00, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ:  0.0 },
    tsundere:   { ParamEyeLOpen: 0.68, ParamEyeROpen: 0.63, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.14, ParamEyeRSquint: 0.14, ParamEyeLGlint: 0.80, ParamEyeRGlint: 0.80, ParamEyeSide: -0.58, ParamEyeBallY:  0.04, ParamBrowLY:  0.05, ParamBrowRY: -0.10, ParamBrowLAngle:  0.32, ParamBrowRAngle:  0.22, ParamBrowLForm:  0.08, ParamBrowRForm:  0.06, ParamMouthForm: -0.18, ParamMouthOpenY: 0.00, ParamMouthCornerL:  0.06, ParamMouthCornerR: -0.12, ParamCheek: 0.52, ParamCheekPuffL: 0.16, ParamCheekPuffR: 0.12, ParamAngleZ:  5.4 },
    angry:      { ParamEyeLOpen: 0.82, ParamEyeROpen: 0.82, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.20, ParamEyeRSquint: 0.20, ParamEyeLGlint: 0.52, ParamEyeRGlint: 0.52, ParamEyeSide:  0.00, ParamEyeBallY:  0.04, ParamBrowLY: -0.22, ParamBrowRY: -0.22, ParamBrowLAngle:  0.66, ParamBrowRAngle:  0.66, ParamBrowLForm: -0.26, ParamBrowRForm: -0.26, ParamMouthForm: -0.56, ParamMouthOpenY: 0.18, ParamMouthCornerL: -0.16, ParamMouthCornerR: -0.16, ParamCheek: 0.18, ParamCheekPuffL: 0.04, ParamCheekPuffR: 0.04, ParamAngleZ: -2.4 },
    puff:       { ParamEyeLOpen: 0.70, ParamEyeROpen: 0.70, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.10, ParamEyeRSquint: 0.10, ParamEyeLGlint: 0.76, ParamEyeRGlint: 0.76, ParamEyeSide:  0.30, ParamEyeBallY: -0.04, ParamBrowLY: -0.12, ParamBrowRY: -0.12, ParamBrowLAngle:  0.38, ParamBrowRAngle:  0.38, ParamBrowLForm: -0.10, ParamBrowRForm: -0.10, ParamMouthForm: -0.26, ParamMouthOpenY: 0.00, ParamMouthCornerL: -0.06, ParamMouthCornerR: -0.06, ParamCheek: 0.42, ParamCheekPuffL: 0.94, ParamCheekPuffR: 0.94, ParamAngleZ:  3.2 },
    shy:        { ParamEyeLOpen: 0.62, ParamEyeROpen: 0.62, ParamEyeLSmile: 0.14, ParamEyeRSmile: 0.14, ParamEyeLSquint: 0.12, ParamEyeRSquint: 0.12, ParamEyeLGlint: 0.92, ParamEyeRGlint: 0.92, ParamEyeSide: -0.44, ParamEyeBallY: -0.32, ParamBrowLY:  0.14, ParamBrowRY:  0.14, ParamBrowLAngle: -0.34, ParamBrowRAngle: -0.34, ParamBrowLForm:  0.18, ParamBrowRForm:  0.18, ParamMouthForm:  0.04, ParamMouthOpenY: 0.00, ParamMouthCornerL:  0.03, ParamMouthCornerR: -0.02, ParamCheek: 0.68, ParamCheekPuffL: 0.04, ParamCheekPuffR: 0.04, ParamAngleZ: -6.0 },
    hurt:       { ParamEyeLOpen: 0.84, ParamEyeROpen: 0.84, ParamEyeLSmile: 0.02, ParamEyeRSmile: 0.02, ParamEyeLSquint: 0.00, ParamEyeRSquint: 0.00, ParamEyeLGlint: 1.00, ParamEyeRGlint: 1.00, ParamEyeSide:  0.10, ParamEyeBallY: -0.24, ParamBrowLY:  0.18, ParamBrowRY:  0.18, ParamBrowLAngle: -0.58, ParamBrowRAngle: -0.58, ParamBrowLForm:  0.28, ParamBrowRForm:  0.28, ParamMouthForm: -0.34, ParamMouthOpenY: 0.10, ParamMouthCornerL: -0.10, ParamMouthCornerR: -0.10, ParamCheek: 0.28, ParamCheekPuffL: 0.04, ParamCheekPuffR: 0.04, ParamAngleZ:  4.0 },
    sleepy:     { ParamEyeLOpen: 0.30, ParamEyeROpen: 0.33, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.18, ParamEyeRSquint: 0.18, ParamEyeLGlint: 0.34, ParamEyeRGlint: 0.34, ParamEyeSide:  0.00, ParamEyeBallY: -0.22, ParamBrowLY: -0.10, ParamBrowRY: -0.10, ParamBrowLAngle: -0.16, ParamBrowRAngle: -0.16, ParamBrowLForm: -0.10, ParamBrowRForm: -0.10, ParamMouthForm: -0.10, ParamMouthOpenY: 0.12, ParamMouthCornerL:  0.00, ParamMouthCornerR:  0.00, ParamCheek: 0.10, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ:  7.2 },
    serious:    { ParamEyeLOpen: 0.80, ParamEyeROpen: 0.80, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.12, ParamEyeRSquint: 0.12, ParamEyeLGlint: 0.76, ParamEyeRGlint: 0.76, ParamEyeSide:  0.00, ParamEyeBallY:  0.03, ParamBrowLY: -0.08, ParamBrowRY: -0.08, ParamBrowLAngle:  0.34, ParamBrowRAngle:  0.34, ParamBrowLForm: -0.14, ParamBrowRForm: -0.14, ParamMouthForm: -0.12, ParamMouthOpenY: 0.00, ParamMouthCornerL:  0.00, ParamMouthCornerR:  0.00, ParamCheek: 0.02, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ:  0.0 },
    surprised:  { ParamEyeLOpen: 1.10, ParamEyeROpen: 1.10, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.00, ParamEyeRSquint: 0.00, ParamEyeLGlint: 1.00, ParamEyeRGlint: 1.00, ParamEyeSide:  0.00, ParamEyeBallY:  0.06, ParamBrowLY:  0.54, ParamBrowRY:  0.54, ParamBrowLAngle: -0.08, ParamBrowRAngle: -0.08, ParamBrowLForm:  0.38, ParamBrowRForm:  0.38, ParamMouthForm: -0.32, ParamMouthOpenY: 0.42, ParamMouthCornerL:  0.00, ParamMouthCornerR:  0.00, ParamCheek: 0.10, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ: -2.4 },
    gentle:     { ParamEyeLOpen: 0.67, ParamEyeROpen: 0.67, ParamEyeLSmile: 0.46, ParamEyeRSmile: 0.46, ParamEyeLSquint: 0.10, ParamEyeRSquint: 0.10, ParamEyeLGlint: 0.94, ParamEyeRGlint: 0.94, ParamEyeSide:  0.00, ParamEyeBallY: -0.05, ParamBrowLY:  0.14, ParamBrowRY:  0.14, ParamBrowLAngle: -0.30, ParamBrowRAngle: -0.30, ParamBrowLForm:  0.22, ParamBrowRForm:  0.22, ParamMouthForm:  0.30, ParamMouthOpenY: 0.00, ParamMouthCornerL:  0.11, ParamMouthCornerR:  0.11, ParamCheek: 0.24, ParamCheekPuffL: 0.00, ParamCheekPuffR: 0.00, ParamAngleZ:  4.2 },
    jealous:    { ParamEyeLOpen: 0.58, ParamEyeROpen: 0.68, ParamEyeLSmile: 0.00, ParamEyeRSmile: 0.00, ParamEyeLSquint: 0.24, ParamEyeRSquint: 0.12, ParamEyeLGlint: 0.64, ParamEyeRGlint: 0.64, ParamEyeSide:  0.58, ParamEyeBallY: -0.12, ParamBrowLY: -0.12, ParamBrowRY:  0.08, ParamBrowLAngle:  0.36, ParamBrowRAngle:  0.18, ParamBrowLForm: -0.14, ParamBrowRForm: -0.10, ParamMouthForm: -0.22, ParamMouthOpenY: 0.00, ParamMouthCornerL: -0.09, ParamMouthCornerR:  0.05, ParamCheek: 0.36, ParamCheekPuffL: 0.40, ParamCheekPuffR: 0.18, ParamAngleZ: -4.6 }
  };

  // Expressive anime visual storytelling & lip nuance channels per emotion
  const EXPR_FX = {
    daily:      { shadow: 0.00, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 1.00, foldLift:  0.00, lipPout: 0.00, lipShift:  0.00, mouthRound: 0.00, lipTint: 0.88 },
    smile:      { shadow: 0.00, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 1.01, foldLift:  0.04, lipPout: 0.00, lipShift:  0.00, mouthRound: 0.00, lipTint: 1.18 },
    proud:      { shadow: 0.00, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 0.98, foldLift:  0.14, lipPout: 0.00, lipShift:  0.12, mouthRound: 0.00, lipTint: 1.14 },
    smirk:      { shadow: 0.14, tear: 0.00, gloom: 0.00, fang: 0.85, pupil: 0.95, foldLift:  0.12, lipPout: 0.00, lipShift:  0.22, mouthRound: 0.00, lipTint: 1.08 },
    disdain:    { shadow: 0.64, tear: 0.00, gloom: 0.18, fang: 0.00, pupil: 0.91, foldLift: -0.06, lipPout: 0.14, lipShift: -0.22, mouthRound: 0.00, lipTint: 0.78 },
    speechless: { shadow: 0.54, tear: 0.00, gloom: 0.82, fang: 0.00, pupil: 0.89, foldLift: -0.08, lipPout: 0.08, lipShift:  0.00, mouthRound: 0.00, lipTint: 0.74 },
    tsundere:   { shadow: 0.08, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 1.02, foldLift:  0.24, lipPout: 0.68, lipShift:  0.34, mouthRound: 0.00, lipTint: 1.08 },
    angry:      { shadow: 0.70, tear: 0.00, gloom: 0.08, fang: 0.00, pupil: 0.89, foldLift:  0.18, lipPout: 0.00, lipShift:  0.00, mouthRound: 0.14, lipTint: 0.96 },
    puff:       { shadow: 0.08, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 1.00, foldLift:  0.20, lipPout: 1.00, lipShift:  0.00, mouthRound: 0.00, lipTint: 1.12 },
    shy:        { shadow: 0.00, tear: 0.14, gloom: 0.00, fang: 0.00, pupil: 1.04, foldLift:  0.34, lipPout: 0.34, lipShift: -0.10, mouthRound: 0.00, lipTint: 1.16 },
    hurt:       { shadow: 0.10, tear: 0.92, gloom: 0.12, fang: 0.00, pupil: 1.06, foldLift:  0.28, lipPout: 0.28, lipShift:  0.00, mouthRound: 0.48, lipTint: 1.10 },
    sleepy:     { shadow: 0.18, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 1.00, foldLift: -0.16, lipPout: 0.18, lipShift:  0.00, mouthRound: 0.72, lipTint: 0.98 },
    serious:    { shadow: 0.22, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 0.94, foldLift:  0.06, lipPout: 0.08, lipShift:  0.00, mouthRound: 0.00, lipTint: 0.86 },
    surprised:  { shadow: 0.00, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 0.82, foldLift:  0.36, lipPout: 0.00, lipShift:  0.00, mouthRound: 0.82, lipTint: 1.04 },
    gentle:     { shadow: 0.00, tear: 0.00, gloom: 0.00, fang: 0.00, pupil: 1.05, foldLift:  0.14, lipPout: 0.00, lipShift:  0.00, mouthRound: 0.00, lipTint: 1.24 },
    jealous:    { shadow: 0.44, tear: 0.00, gloom: 0.14, fang: 0.00, pupil: 0.94, foldLift:  0.22, lipPout: 0.76, lipShift: -0.62, mouthRound: 0.00, lipTint: 1.04 }
  };

  const EXPRESSION_KEYS = Object.keys(EXPRESSIONS);
  const EXPRESSION_LABELS = {
    daily: '日常', smile: '浅笑', proud: '得意', smirk: '坏笑',
    disdain: '嫌弃', speechless: '无语', tsundere: '傲娇', angry: '生气',
    puff: '鼓脸', shy: '害羞', hurt: '委屈', sleepy: '困倦',
    serious: '认真', surprised: '惊讶', gentle: '温柔', jealous: '吃醋'
  };

  const ACTION_LABELS = {
    patHead: '摸头', pokeCheek: '戳脸', touchHorn: '触碰龙角', touchTail: '触碰尾巴',
    praise: '被夸奖', idleHair: '整理发饰', idleWing: '舒展龙翼', idleYawn: '困倦打哈欠',
    idleCloud: '拍走小蓝云', userReturn: '欢迎回来', hugCloud: '抱紧小蓝云', leaveToClaude: '道别',
    wave: '挥手', nod: '点头', tilt: '歪头', sigh: '轻叹', settle: '拢袖轻理',
    speak: '说话', think: '思考', focus: '专注'
  };

  const LEGACY_MAP = {
    happy: 'proud', sad: 'hurt', focus: 'serious', comfort: 'gentle',
    neutral: 'daily', calm: 'daily', idle: 'daily', joy: 'proud'
  };

  function resolveExpressionKey(name) {
    const k = String(name || '').trim().toLowerCase();
    if (!k) return 'daily';
    if (EXPRESSIONS[k]) return k;
    return LEGACY_MAP[k] || 'daily';
  }

  // GPT Dragon Girl chat reaction classifier (strictly avoids generic customer-service smile!)
  function gptReaction(user, reply = '') {
    const clean = (t) => String(t || '').replace(/`{3}[\s\S]*?(?:`{3}|$)|`[^`]*`|https?:\/\/\S+/g, ' ');
    const lastClause = (t) => clean(t).split(/だけど|でも、|けれど|但是|不过|可是|[，,。]\s*(?:但|现在|这次|后来)/).filter(Boolean).pop() || '';
    const prompt = lastClause(user);
    const answer = lastClause(reply);

    // 1. Fatigue / hurt / stress -> restrained gentle care (never mockery!)
    if (/疲れ|つらい|辛い|悲しい|しんどい|落ち込|寂しい|休みたい|难过|伤心|[好很太]累|累了|疲惫|压力好大|焦虑|撑不住|心情(很差|不好)|失落/.test(prompt)) {
      return { emotion: 'gentle', action: '', praise: false };
    }
    if (/眠い|好困|困死了|想睡觉|熬夜/.test(prompt)) {
      return { emotion: 'sleepy', action: 'idleYawn', praise: false };
    }
    // 2. Explicit user praise (strictly excluding negation or questions!)
    if (/かわいい|可愛い|きれいだね|すごいね|賢い|大好き|好きだよ|聪明|可爱|漂亮|好看|厉害|最棒|真棒|夸夸|好温柔|(?:你|龙娘|gpt).{0,6}(?:可爱|漂亮|聪明|厉害|温柔|最好)/i.test(prompt)
        && !/好きじゃな|可愛くない|不喜欢|不可爱|讨厌|才不|吗|么|[？?]/.test(prompt)) {
      return { emotion: 'shy', action: 'praise', praise: true };
    }
    // 3. Mentioning Claude / comparing -> jealous / disdainful side-eye
    if (/\bclaude\b|クロード|去找.*claude|换.*claude/i.test(prompt)) {
      return { emotion: 'jealous', action: '', praise: false };
    }
    // 4. Teasing dragon horns / tail / tsundere -> tsundere / puff
    if (/龙角|摸角|摸尾巴|龙尾|傲娇|ツンデレ|小蓝云|呆毛/.test(prompt)) {
      return { emotion: 'tsundere', action: '', praise: false };
    }
    // 5. Coding / debugging / math / errors -> sharp serious focus
    if (/失敗|エラー|コード|ループ|変数|配列|报错|失败|卡住|代码|怎么(做|写|解)|为什么|原理|推导|算法|debug|bug/i.test(prompt)) {
      return { emotion: 'serious', action: '', praise: false };
    }
    // 6. Success -> cool proud smirk (happy cloud hop!)
    if (/成功した|できた(?:よ|！|$)|うまくいった|成功了|完成了|搞定|通过了|做出来了/.test(prompt) && !/[吗么？?]/.test(prompt)) {
      return { emotion: 'proud', action: 'happyCloud', praise: false };
    }
    // 7. Surprise
    if (/まさか|本当[？?]|びっくり|没想到|竟然|居然|真的吗|[!?！？]{2,}/.test(prompt)) {
      return { emotion: 'surprised', action: '', praise: false };
    }
    // 8. Greetings / thanks -> restrained smile (NOT hyper cheer!)
    if (/^(?:おはよう|こんにちは|こんばんは|ただいま|你好|早安|晚上好|回来了|hello\b|hi\b)/i.test(prompt) || /ありがとう|谢谢|辛苦了/.test(prompt)) {
      return { emotion: 'smile', action: '', praise: false };
    }
    // Reply-side cues if prompt was neutral
    if (/別に.*嫌じゃない|急に褒め|照れ|别突然夸|才没有/.test(answer)) return { emotion: 'tsundere', action: '', praise: false };
    if (/ほら、できた|やるじゃない|看，做到了/.test(answer)) return { emotion: 'proud', action: '', praise: false };
    if (/お疲れ|休も|お茶にしよ|喝杯茶|歇会儿/.test(answer)) return { emotion: 'gentle', action: '', praise: false };
    return { emotion: 'daily', action: '', praise: false };
  }

  // 2nd-order semi-implicit spring-damper unit (exact spec Section 4.4: ω=2πf, a=ω²(target-x)-2ζωv+ext)
  function createSpring(freqHz, zeta, minVal, maxVal, init = 0) {
    return { f: freqHz, z: zeta, min: minVal, max: maxVal, x: init, v: 0 };
  }

  function stepSpring(s, target, h, ext = 0) {
    const w = Math.PI * 2 * s.f;
    const acc = w * w * (target - s.x) - 2 * s.z * w * s.v + ext;
    s.v += acc * h;
    s.x += s.v * h;
    if (s.x < s.min) {
      s.x = s.min;
      if (s.v < 0) s.v = 0;
    } else if (s.x > s.max) {
      s.x = s.max;
      if (s.v > 0) s.v = 0;
    }
    if (!Number.isFinite(s.x)) s.x = 0;
    if (!Number.isFinite(s.v)) s.v = 0;
    return s.x;
  }

  const EXPR_COLS = Object.keys(EXPRESSIONS.daily);

  function createBehaviorController(opts) {
    const options = opts || {};
    const rng = makeRng(options.seed || 20261229);
    const speechApi = root.EchoGptSpeech || (typeof require === 'function' ? require('./gpt-dragon-speech.js') : null);
    const cloudApi = root.EchoGptCloud || (typeof require === 'function' ? require('./gpt-dragon-cloud.js') : null);

    const speech = speechApi ? speechApi.create() : null;
    const cloud = cloudApi ? cloudApi.create({ seed: (options.seed || 20261229) ^ 0xA5A5 }) : null;

    // Monotonic clock & fixed-step physics accumulator (h = 1/120 s!)
    const H = 1 / 120;
    let physAcc = 0;
    let elapsedSec = 0;
    let clockMs = 0;
    let lastChatTurnId = 0;

    // Pointer tracking (normalized [-1..1] around head + stage [0..1] for cloud)
    let pointerX = 0, pointerY = 0;
    let pointerStageX = 0.5, pointerStageY = 0.5;
    let pointerMoved = false;
    let pointerAt = -Infinity;
    let cloudX = 0.8, cloudY = 0.2;
    const breathe = () => {
      const t = elapsedSec * 1.38 + .21 * Math.sin(elapsedSec * .71);
      return clamp(.5 - .43 * Math.cos(t) + .065 * Math.sin(2 * t), 0, 1);
    };
    let lastUserActivityAt = 0;
    let userWasIdleLong = false;

    // Expression transition state
    let currentExprKey = 'daily';
    let exprHoldUntil = 0;
    let curExpr = Object.assign({}, EXPRESSIONS.daily);
    let curFx = Object.assign({}, EXPR_FX.daily);

    // Random + Double Eye Blinking
    let blinkTimer = 2.9 + rng() * 2.6;
    let blinkPhase = -1;
    let doubleBlink = false;
    let blinkMult = 1.0;

    // Active Interaction / Action State Machine (Priority + Cooldowns + Randomness)
    let activeAction = null; // { kind, priority, startAt, dur, side, phase, holdSec, rubAccum, variant, done }
    let lastIdleRoutine = -1;
    let nextIdleCheckAt = 90.0;
    let cheekPokeStreak = 0;
    let lastCheekPokeAt = -10;
    let headPatActive = false;
    let headPatHoldSec = 0;
    let headPatRub = 0;
    let lastHeadPatX = 0;
    let leaveToClaudeActive = false;
    let leaveStartAt = 0;

    const cooldowns = {
      patHead: 0,
      pokeCheek: 0,
      pokeCombo: 0,
      touchHorn: 0,
      touchTail: 0,
      praise: 0,
      idle: 0,
      userReturn: 0,
      leaveToClaude: 0
    };

    // Physics Spring Bank (Spec Section 4.4 tuned values)
    const S = {
      headX: createSpring(3.2, 0.88, -30, 30, 0),
      headY: createSpring(3.2, 0.88, -30, 30, 0),
      headZ: createSpring(3.0, 0.86, -30, 30, 0),
      bodyX: createSpring(2.0, 0.90, -10, 10, 0),
      bodyY: createSpring(2.0, 0.90, -10, 10, 0),
      bodyZ: createSpring(1.9, 0.90, -10, 10, 0),
      weightShift: createSpring(1.3, 0.92, -1, 1, 0),
      bodyLean: createSpring(1.8, 0.88, -1, 1, 0),

      hairFront: createSpring(3.8, 0.74, -1, 1, 0),
      bangL: createSpring(4.1, 0.70, -1, 1, 0),
      bangR: createSpring(3.5, 0.76, -1, 1, 0),
      hairSide: createSpring(2.7, 0.72, -1, 1, 0),
      hairBack: createSpring(1.7, 0.78, -1, 1, 0),
      ahogeX: createSpring(5.4, 0.48, -1, 1, 0),
      ahogeY: createSpring(5.0, 0.50, -1, 1, 0),
      earL: createSpring(4.6, 0.73, -1, 1, 0),
      earR: createSpring(4.6, 0.73, -1, 1, 0),

      tassel: createSpring(3.0, 0.57, -1, 1, 0),
      belt: createSpring(2.3, 0.67, -1, 1, 0),
      cuffL: createSpring(3.4, 0.63, -1, 1, 0),
      sleeveL: createSpring(1.9, 0.74, -1, 1, 0),
      sleeveR: createSpring(1.64, 0.77, -1, 1, 0),
      hemL: createSpring(1.25, 0.84, -1, 1, 0),
      hemR: createSpring(1.12, 0.81, -1, 1, 0),

      wingLOpen: createSpring(1.55, 0.82, 0, 1, 0.45),
      wingROpen: createSpring(1.55, 0.82, 0, 1, 0.45),
      wingLFlap: createSpring(1.75, 0.78, -1, 1, 0),
      wingRFlap: createSpring(1.75, 0.78, -1, 1, 0),
      wingLTipLag: createSpring(1.35, 0.64, -1, 1, 0),
      wingRTipLag: createSpring(1.35, 0.64, -1, 1, 0),

      // 5-segment cascaded continuous dragon tail springs (progressive freq & damping!)
      tail01X: createSpring(1.80, 0.82, -1, 1, 0),
      tail02X: createSpring(1.65, 0.80, -1, 1, 0),
      tail03X: createSpring(1.50, 0.78, -1, 1, 0),
      tail04X: createSpring(1.35, 0.76, -1, 1, 0),
      tail05X: createSpring(1.20, 0.74, -1, 1, 0),
      tail01Y: createSpring(1.70, 0.82, -1, 1, 0),
      tail05Y: createSpring(1.20, 0.76, -1, 1, 0),

      armLRaise: createSpring(3.0, 0.84, -1, 1, 0),
      armRRaise: createSpring(3.0, 0.84, -1, 1, 0),
      armLWave: createSpring(4.4, 0.72, -1, 1, 0),
      armRWave: createSpring(4.4, 0.72, -1, 1, 0),
      armLInward: createSpring(3.4, 0.82, -1, 1, 0),
      armRInward: createSpring(3.4, 0.82, -1, 1, 0),
      armLWristLag: createSpring(4.8, 0.62, -1, 1, 0),
      armRWristLag: createSpring(4.8, 0.62, -1, 1, 0),
      stanceFold: createSpring(3.8, 0.94, 0, 1, options.stance === 'relaxed' ? 0 : 1),
      foldCarry: createSpring(2.4, 0.86, -1, 1, 0),
      foldBreath: createSpring(2.6, 0.88, -1, 1, 0),
      foldLift: createSpring(3.2, 0.86, -0.5, 1, 0),
      patCloud: createSpring(4.0, 0.82, 0, 1, 0),
      hugCloud: createSpring(2.8, 0.94, 0, 1, 0),
      cheekPressL: createSpring(6.5, 0.78, 0, 1, 0),
      cheekPressR: createSpring(6.5, 0.78, 0, 1, 0),
      eyeBallX: createSpring(7.5, 0.88, -1, 1, 0),
      eyeBallY: createSpring(7.5, 0.88, -1, 1, 0)
    };

    let desiredStance = options.stance === 'relaxed' ? 'relaxed' : 'folded';
    function setStance(next) {
      desiredStance = String(next || '').toLowerCase() === 'relaxed' ? 'relaxed' : 'folded';
    }

    let prevHeadVx = 0, prevHeadVy = 0, prevHeadVz = 0, prevBodyVx = 0;

    // Fixed-step history carries real spring motion down the material.
    // One per character, independent of rendering frequency and wall time.
    const silkKeys = ['sleeveL','sleeveR','hemL','hemR','cuffL','belt','tassel'];
    const historyLength = 216; // 1.8 s at 120 Hz, longer than the train
    const silk = Object.fromEntries(silkKeys.map(k => [k, new Float32Array(historyLength)]));
    let silkFrame = 0, silkStill = false;
    function sampleSilk(key, delay) {
      if (silkStill) return 0;
      const at = clamp(delay/H, 0, historyLength-2);
      const i = (silkFrame + historyLength - Math.floor(at)) % historyLength;
      const track = silk[key];
      return track[i] + (track[(i+historyLength-1)%historyLength] - track[i]) * (at%1);
    }
    function updateSilk(reduced, focusMode, t, breath, bx, bz, hz, bodyAx, headAx, headAz) {
      if (reduced) {
        if (!silkStill) {
          for (const key of silkKeys) {
            S[key].v = S[key].x = 0;
            silk[key].fill(0);
          }
        }
        silkStill = true;
        return 0;
      }
      silkStill = false;
      const gust = .82 + .19*Math.sin(.57*t+.4) + .095*Math.sin(1.09*t-1.3);
      const draft = gust * (.55*Math.sin(1.59*t) + .20*Math.sin(2.47*t+.8)
        + .095*Math.sin(.73*t-1.4)) + .085*Math.sin(4.1*t+2.2);
      const eddy = .16*Math.sin(3.12*t-.82) + .09*Math.sin(5.07*t+.64);
      const turn = clamp(-S.bodyX.v*.014 - S.bodyZ.v*.019,-.32,.32);
      const rise = (breath-.5)*.16;
      const gain = focusMode ? .24 : 1;
      const breeze = draft + turn - bz*.048;
      const drive = (k,goal,kick) => stepSpring(S[k],clamp(goal*gain,-1,1),H,kick*gain);
      drive('sleeveL', breeze + eddy*.69 + rise - .042*S.armLRaise.v,-bodyAx*.070);
      drive('sleeveR', breeze*.91 - eddy*.58 - rise - .11*Math.cos(t*1.59) + .042*S.armRRaise.v,-bodyAx*.064);
      drive('hemL', .94*draft - .046*bx + turn*.68 + .10*Math.sin(2.23*t+.12) + rise,-bodyAx*.058);
      drive('hemR', .89*draft - .043*bx + turn*.72 - .14*Math.cos(1.59*t-.32) - rise,-bodyAx*.051);
      drive('cuffL', breeze*.43 + .36*Math.sin(5.48*t+.54)*gust + eddy*.88,-bodyAx*.085);
      drive('tassel', .62*draft - .044*hz + .25*Math.sin(5.65*t-.63) + eddy,-headAx*.063-headAz*.056);
      drive('belt', breeze*.68 + .22*Math.sin(4.85*t+.83) - .09*Math.sin(6.83*t),-bodyAx*.105);
      silkFrame = (silkFrame+1)%historyLength;
      for (const k of silkKeys) silk[k][silkFrame] = S[k].x;
      // Keep the existing face framing and wing response restrained.
      return draft * .26 * gain;
    }

    function resetPhysicsVelocities() {
      for (const k of silkKeys) silk[k].fill(S[k].x);
      for (const k of Object.keys(S)) S[k].v = 0;
      prevHeadVx = prevHeadVy = prevHeadVz = prevBodyVx = 0;
      physAcc = 0;
    }

    function setPointer(nx, ny, stageNx, stageNy) {
      const nextX = clamp(Number(nx) || 0, -1, 1);
      const nextY = clamp(Number(ny) || 0, -1, 1);
      const jump = Math.hypot(nextX - pointerX, nextY - pointerY);
      if (jump > 0.28 && (elapsedSec - pointerAt) > 0.25) {
        // Subtle lifelike elf-ear micro-twitch when pointer suddenly sweeps near!
        S.earL.v += clamp(nextX * 5.2, -4.5, 4.5);
        S.earR.v += clamp(-nextX * 5.2, -4.5, 4.5);
      }
      pointerX = nextX;
      pointerY = nextY;
      if (typeof stageNx === 'number' && typeof stageNy === 'number') {
        pointerStageX = clamp(stageNx, 0, 1);
        pointerStageY = clamp(stageNy, 0, 1);
      }
      pointerMoved = true;
      pointerAt = elapsedSec;
      // Record user return if returning from long idle (>180s)
      if (userWasIdleLong && (elapsedSec - lastUserActivityAt) >= 180.0) {
        userWasIdleLong = false;
        triggerAction('userReturn');
      }
      lastUserActivityAt = elapsedSec;
      // Interrupt ambient idle routines on direct interaction
      if (activeAction && activeAction.priority <= 15) activeAction = null;
    }

    function beginHeadPat(stageNx) {
      if (leaveToClaudeActive) return false;
      headPatActive = true;
      headPatHoldSec = 0;
      headPatRub = 0;
      lastHeadPatX = Number(stageNx) || 0.5;
      lastUserActivityAt = elapsedSec;
      if (activeAction && activeAction.priority <= 80) activeAction = null;
      return true;
    }

    function moveHeadPat(stageNx) {
      if (!headPatActive) return;
      const dx = Math.abs((Number(stageNx) || 0.5) - lastHeadPatX);
      lastHeadPatX = Number(stageNx) || 0.5;
      if (dx > 0.004) {
        headPatRub = clamp(headPatRub + dx * 0.85, 0, 0.15);
      }
    }

    function endHeadPat() {
      if (!headPatActive) return;
      headPatActive = false;
      const w = clamp((headPatHoldSec - 0.3) / 1.7 + headPatRub, 0, 1);
      if (headPatHoldSec < 0.3) {
        // Short tap on head -> brief aloof side-glance!
        triggerAction('patHeadShort');
      } else {
        cooldowns.patHead = elapsedSec + 3.0;
        activeAction = {
          kind: 'patHeadRecover',
          priority: 70,
          startAt: elapsedSec,
          dur: 0.45,
          finalWeight: w
        };
      }
      headPatHoldSec = 0;
      headPatRub = 0;
    }

    function triggerAction(kind, meta) {
      const manual = !!(meta && meta.manual && Object.hasOwn(ACTION_LABELS, kind));
      const m = manual ? { ...meta, force: true } : (meta || {});
      const isAutonomous = kind === 'swatCloud' || kind === 'idleHair' || kind === 'idleWing' || kind === 'idleYawn' || kind === 'idleCloud' || kind === 'userReturn';
      if (manual || !isAutonomous) lastUserActivityAt = elapsedSec;
      if (leaveToClaudeActive && kind !== 'leaveToClaude') return false;

      // A button press may replace an interaction. Autonomous gestures retain their
      // priority/cooldown rules and never interrupt a real persona departure.
      if (manual) {
        headPatActive = false;
        activeAction = null;
        nextIdleCheckAt = 90;
      }
      if (kind === 'hugCloud') {
        if (activeAction && activeAction.priority > 65) return false;
        activeAction = { kind, priority: 65, startAt: elapsedSec, dur: 2.48 };
        return true;
      }
      if (kind === 'leaveToClaude') {
        if (elapsedSec < cooldowns.leaveToClaude && !m.force) return false;
        cooldowns.leaveToClaude = elapsedSec + 60.0;
        leaveToClaudeActive = true;
        leaveStartAt = elapsedSec;
        headPatActive = false;
        activeAction = { kind: 'leaveToClaude', priority: 100, startAt: elapsedSec, dur: 0.76 };
        return true;
      }

      if (kind === 'touchHorn') {
        if (elapsedSec < cooldowns.touchHorn && !m.force) return false;
        if (activeAction && activeAction.priority > 85) return false;
        cooldowns.touchHorn = elapsedSec + 5.0;
        const side = m.side === 'R' ? 'R' : 'L';
        // Instant ear twitch & horn-startle impulse!
        S.earL.v += side === 'L' ? 14 : 6;
        S.earR.v += side === 'R' ? 14 : 6;
        S.wingLFlap.v += 4.2;
        S.wingRFlap.v += 4.2;
        if (cloud && (rng() < 0.25 || m.orbitCloud)) {
          cloud.triggerHornOrbit(side === 'L' ? 'R' : 'L');
        }
        activeAction = { kind: 'touchHorn', priority: 85, startAt: elapsedSec, dur: 1.9, side };
        return true;
      }

      if (kind === 'touchTail') {
        if (elapsedSec < cooldowns.touchTail && !m.force) return false;
        if (activeAction && activeAction.priority > 83) return false;
        cooldowns.touchTail = elapsedSec + 4.0;
        // Inject sharp retracting wave across all 5 tail segments!
        const dir = rng() < 0.5 ? -1 : 1;
        S.tail01X.v += dir * 6.5;
        S.tail02X.v += dir * 9.0;
        S.tail03X.v += dir * 12.0;
        S.tail04X.v += dir * 15.0;
        S.tail05X.v += dir * 18.0;
        S.tail05Y.v += 11.0;
        const variant = rng() < 0.60 ? 'angry' : 'surprised';
        activeAction = { kind: 'touchTail', priority: 83, startAt: elapsedSec, dur: 1.45, variant };
        return true;
      }

      if (kind === 'pokeCheek') {
        if (elapsedSec < cooldowns.pokeCheek && !m.force) return false;
        if (activeAction && activeAction.priority > 82) return false;
        cooldowns.pokeCheek = elapsedSec + 0.25;
        const side = m.side === 'R' ? 'R' : 'L';
        if ((elapsedSec - lastCheekPokeAt) <= 1.25) {
          cheekPokeStreak = Math.min(3, cheekPokeStreak + 1);
        } else {
          cheekPokeStreak = 1;
        }
        lastCheekPokeAt = elapsedSec;
        if (cheekPokeStreak >= 3) {
          cooldowns.pokeCombo = elapsedSec + 4.0;
          activeAction = { kind: 'pokeCheek', priority: 82, startAt: elapsedSec, dur: 1.35, side, streak: 3, variant: 'disdain' };
          cheekPokeStreak = 0;
        } else if (cheekPokeStreak === 2) {
          activeAction = { kind: 'pokeCheek', priority: 82, startAt: elapsedSec, dur: 1.65, side, streak: 2, variant: 'puff' };
        } else {
          const v = rng() < 0.70 ? 'disdain' : 'speechless';
          activeAction = { kind: 'pokeCheek', priority: 82, startAt: elapsedSec, dur: 0.72, side, streak: 1, variant: v };
        }
        return true;
      }

      if (kind === 'patHead' || kind === 'patHeadShort') {
        if (activeAction && activeAction.priority > 80) return false;
        if (kind === 'patHead') {
          // One-shot full head-pat preview (e.g. menu button / test): plays reluctance -> enjoyment smoothly!
          activeAction = { kind: 'patHeadAuto', priority: 80, startAt: elapsedSec, dur: 2.8 };
        } else {
          activeAction = { kind: 'patHeadShort', priority: 75, startAt: elapsedSec, dur: 0.85 };
        }
        return true;
      }

      if (kind === 'praise') {
        if (elapsedSec < cooldowns.praise && !m.force) return false;
        if (activeAction && activeAction.priority > 60) return false;
        cooldowns.praise = elapsedSec + 12.0;
        const useShield = rng() < 0.35;
        if (cloud && useShield && !m.speaking) cloud.triggerShyShield();
        else if (cloud) cloud.triggerHappyHop();
        activeAction = { kind: 'praise', priority: 60, startAt: elapsedSec, dur: 2.55, useShield };
        return true;
      }

      if (kind === 'happyCloud') {
        if (cloud) cloud.triggerHappyHop();
        return true;
      }

      if (kind === 'userReturn') {
        if (elapsedSec < cooldowns.userReturn && !m.force) return false;
        if (activeAction && activeAction.priority > 50) return false;
        cooldowns.userReturn = elapsedSec + 120.0;
        S.earL.v += 10;
        S.earR.v += 8;
        activeAction = { kind: 'userReturn', priority: 50, startAt: elapsedSec, dur: 2.0 };
        return true;
      }

      if (kind === 'idleHair' || kind === 'idleWing' || kind === 'idleYawn' || kind === 'idleCloud') {
        if (activeAction && activeAction.priority > 15) return false;
        const durMap = { idleHair: 2.2, idleWing: 3.0, idleYawn: 2.6, idleCloud: 3.4 };
        if (kind === 'idleCloud' && cloud && !cloud.triggerHeadPerch(manual)) return false;
        activeAction = { kind, priority: manual ? 32 : 10, startAt: elapsedSec, dur: durMap[kind] };
        return true;
      }

      if (kind === 'swatCloud') {
        if (activeAction && activeAction.priority > 45) return false;
        activeAction = { kind: 'swatCloud', priority: 45, startAt: elapsedSec, dur: 1.15 };
        return true;
      }

      if (kind === 'wave' || kind === 'nod' || kind === 'tilt' || kind === 'sigh' || kind === 'settle') {
        if (activeAction && activeAction.priority > 55) return false;
        const durs = { wave: 2.2, nod: 1.25, tilt: 1.75, sigh: 2.1, settle: 1.8 };
        activeAction = { kind, priority: 55, startAt: elapsedSec, dur: durs[kind] };
        return true;
      }

      if (EXPRESSIONS[kind]) {
        currentExprKey = kind;
        exprHoldUntil = elapsedSec + (kind === 'surprised' ? 0.65 : 2.6);
        return true;
      }
      return false;
    }

    function cancelInteractions() {
      headPatActive = false;
      headPatHoldSec = 0;
      headPatRub = 0;
      leaveToClaudeActive = false;
      activeAction = null;
      // Springs settle continuously if a switch is cancelled before completion.
    }

    // Main step(dtSec, state, anchors) — fixed 120Hz substeps ensure 30/60/120Hz determinism!
    function step(dtSec, state, anchors) {
      const rawDt = clamp(Number(dtSec) || 0, 0, 0.05);
      const st = state || {};
      const reduced = !!st.reducedMotion;
      const focusMode = st.mood === 'focus' || st.mode === 'silent';

      // Process new chatTurn automatically (GPT classifier — never re-runs same turn id!)
      if (st.chatTurn && st.chatTurn.id && st.chatTurn.id !== lastChatTurnId) {
        lastChatTurnId = st.chatTurn.id;
        lastUserActivityAt = elapsedSec;
        const rx = gptReaction(st.chatTurn.user, st.chatTurn.reply);
        if (!st.emotionPinned) {
          currentExprKey = resolveExpressionKey(st.emotion || rx.emotion || 'daily');
          exprHoldUntil = elapsedSec + 3.4;
        }
        if (rx.praise && !reduced) triggerAction('praise', { speaking: !!st.speaking });
        else if (rx.action === 'happyCloud' && !reduced) triggerAction('happyCloud');
        else if (rx.action && !reduced) triggerAction(rx.action);
      }

      // Advance fixed-step accumulator (max 6 substeps per frame per Spec 4.4)
      physAcc += rawDt;
      const maxSteps = 6;
      let steps = 0;
      let cloudOut = null;
      let speechOut = null;

      while (physAcc >= H - 1e-9 && steps < maxSteps) {
        physAcc -= H;
        ++steps;
        elapsedSec += H;
        clockMs += H * 1000;
        if (leaveToClaudeActive && elapsedSec - leaveStartAt > 1.55) cancelInteractions();

        // 1. Long idle trigger (visible >= 90s without input, skipped in focus/silent/reduced)
        const idleDur = elapsedSec - lastUserActivityAt;
        if (idleDur >= 180.0) userWasIdleLong = true;
        if (!focusMode && !reduced && !st.speaking && !activeAction && !headPatActive && idleDur >= nextIdleCheckAt) {
          // Weighted random non-repeating idle routine: 30% hair, 25% wing, 25% yawn, 20% cloud
          const routines = ['idleHair', 'idleWing', 'idleYawn', 'idleCloud'];
          const weights = [0.30, 0.25, 0.25, 0.20];
          let pick = 0;
          for (let tries = 0; tries < 4; ++tries) {
            let r = rng(), accW = 0;
            for (let i = 0; i < 4; ++i) {
              accW += weights[i];
              if (r <= accW) { pick = i; break; }
            }
            if (pick !== lastIdleRoutine) break;
          }
          lastIdleRoutine = pick;
          triggerAction(routines[pick]);
          nextIdleCheckAt = idleDur + 45 + rng() * 45;
        }

        // 2. Determine target expression & action pose overrides
        let targetExprKey = st.emotionPinned
          ? resolveExpressionKey(st.emotion)
          : (st.emotion && st.emotion !== 'daily' ? resolveExpressionKey(st.emotion) : (elapsedSec < exprHoldUntil ? currentExprKey : 'daily'));

        if (st.mood === 'focus' && !st.emotionPinned) targetExprKey = 'serious';

        // Life Engine subtle passive energy bias (low energy < 30 gently increases sleepy tint when daily)
        const life = st.life || null;
        const lifeLowEnergy = life && typeof life.energy === 'number' && life.energy < 30 && !focusMode && targetExprKey === 'daily';

        // Action overlay accumulators
        let actHeadX = 0, actHeadY = 0, actHeadZ = 0;
        let actBodyX = 0, actBodyZ = 0, actLean = 0;
        let actWingOpenAdd = 0, actWingFlapAdd = 0;
        let actArmL = 0, actArmR = 0, actWaveL = 0, actWaveR = 0;
        let actArmLInward = 0, actArmRInward = 0, actFoldLiftAdd = 0;
        let actNeedsRelaxedArms = false, actForceFoldedArms = false, actFoldSettle = 0;
        let actPatCloud = 0, actHugCloud = 0;
        let actPressL = 0, actPressR = 0;
        let actEarL = 0, actEarR = 0;
        let actAhogeWag = 0;
        let actJawYawn = 0;
        let exprOverride = null;
        let exprOverrideKey = '';
        let exprOverrideWeight = 0;

        // Priority: Active sustained head patting!
        if (headPatActive) {
          headPatHoldSec += H;
          const w = clamp((headPatHoldSec - 0.30) / 1.70 + headPatRub, 0, 1);
          if (w < 0.35) {
            // Initially mildly skeptical / disdainful
            exprOverride = EXPRESSIONS.disdain;
            exprOverrideWeight = 0.72 * (1 - w / 0.35);
            actHeadZ = -4.0;
            actHeadY = 2.0;
            actEarL = -0.25;
          } else {
            // Melts into squinted cozy enjoyment + gentle lean + elastic ahoge wag!
            const enjoy = smooth((w - 0.35) / 0.65);
            exprOverride = {
              ParamEyeLOpen: lerp(0.56, 0.24, enjoy),
              ParamEyeROpen: lerp(0.60, 0.24, enjoy),
              ParamEyeLSmile: enjoy * 0.58,
              ParamEyeRSmile: enjoy * 0.58,
              ParamEyeLSquint: enjoy * 0.35,
              ParamEyeRSquint: enjoy * 0.35,
              ParamEyeLGlint: 0.76,
              ParamEyeRGlint: 0.76,
              ParamEyeSide: 0,
              ParamEyeBallY: -0.15 * enjoy,
              ParamBrowLY: 0.08 * enjoy,
              ParamBrowRY: 0.08 * enjoy,
              ParamBrowLAngle: -0.22 * enjoy,
              ParamBrowRAngle: -0.22 * enjoy,
              ParamBrowLForm: 0.16 * enjoy,
              ParamBrowRForm: 0.16 * enjoy,
              ParamMouthForm: lerp(-0.10, 0.34, smooth((w - 0.70) / 0.30)),
              ParamMouthOpenY: 0,
              ParamMouthCornerL: 0.13 * enjoy,
              ParamMouthCornerR: 0.13 * enjoy,
              ParamCheek: 0.42 * enjoy,
              ParamCheekPuffL: 0,
              ParamCheekPuffR: 0,
              ParamAngleZ: 6.5 * enjoy
            };
            exprOverrideWeight = 1.0;
            actHeadY = -5.5 * enjoy;
            actHeadZ = 6.5 * enjoy;
            actLean = 0.28 * enjoy;
            actEarL = -0.35 * enjoy;
            actEarR = -0.35 * enjoy;
            actAhogeWag = Math.sin(elapsedSec * 12.0) * 0.62 * enjoy;
            actWingOpenAdd = -0.10 * enjoy;
          }
        } else if (activeAction) {
          const at = elapsedSec - activeAction.startAt;
          if (at >= activeAction.dur) {
            if (activeAction.kind === 'leaveToClaude') {
              // Bounded hold if a slow or cancelled host transition outlasts the gesture.
              actForceFoldedArms = true;
              actHugCloud = 1.0;
              exprOverride = EXPRESSIONS.jealous;
              exprOverrideWeight = 1.0;
              actHeadX = -8.0;
              actWingOpenAdd = -0.25;
            } else {
              activeAction = null;
            }
          } else {
            const k = activeAction.kind;
            const u = at / Math.max(activeAction.dur, 1e-4);

            if (k === 'leaveToClaude') {
              // 0-140ms avert gaze, 100-390ms cloud hugs chest & arms close, 390-560ms pout jealous!
              const wGaze = smooth(at / 0.14);
              const wHug = smooth((at - 0.10) / 0.29);
              exprOverride = EXPRESSIONS.jealous;
              exprOverrideKey = 'jealous';
              exprOverrideWeight = smooth(at / 0.22);
              actHeadX = -9.5 * wGaze;
              actHeadZ = -5.5 * wGaze;
              actWingOpenAdd = -0.26 * wHug;
              actHugCloud = wHug;
              actForceFoldedArms = true;
              actArmL = -0.45 * wHug;
              actArmR = -0.35 * wHug;
            } else if (k === 'hugCloud') {
              const gather = smooth((at - .06) / .56);
              const hold = gather * (1 - smooth((at - 1.68) / .63));
              actForceFoldedArms = true;
              actHugCloud = hold;
              actHeadY = -8.5 * hold;
              actHeadZ = 4.8 * hold;
              actLean = .18 * hold;
              actWingOpenAdd = -.17 * hold;
              exprOverride = EXPRESSIONS.gentle;
              exprOverrideKey = 'gentle';
              exprOverrideWeight = hold;
            } else if (k === 'patHeadAuto') {
              // Full charming arc: brief aloof skepticism -> melts into blissful squinted-smile eyes + rhythmic ahoge wag!
              const w = clamp((at - 0.20) / 1.35, 0, 1);
              const env = smooth(u / 0.10) * (1 - smooth((u - 0.84) / 0.16));
              const enjoy = smooth((w - 0.28) / 0.62);
              if (w < 0.30) {
                exprOverride = EXPRESSIONS.disdain;
                exprOverrideWeight = 0.76 * (1 - w / 0.30) * env;
                actHeadZ = -4.2 * env;
                actEarL = -0.22 * env;
              } else {
                exprOverride = {
                  ParamEyeLOpen: lerp(0.56, 0.14, enjoy),
                  ParamEyeROpen: lerp(0.60, 0.14, enjoy),
                  ParamEyeLSmile: enjoy * 0.72,
                  ParamEyeRSmile: enjoy * 0.72,
                  ParamEyeLSquint: enjoy * 0.38,
                  ParamEyeRSquint: enjoy * 0.38,
                  ParamEyeLGlint: 0.78,
                  ParamEyeRGlint: 0.78,
                  ParamEyeSide: 0,
                  ParamEyeBallY: -0.14 * enjoy,
                  ParamBrowLY: 0.07 * enjoy,
                  ParamBrowRY: 0.07 * enjoy,
                  ParamBrowLAngle: -0.20 * enjoy,
                  ParamBrowRAngle: -0.20 * enjoy,
                  ParamBrowLForm: 0.16 * enjoy,
                  ParamBrowRForm: 0.16 * enjoy,
                  ParamMouthForm: lerp(-0.08, 0.34, smooth((w - 0.52) / 0.42)),
                  ParamMouthOpenY: 0,
                  ParamMouthCornerL: 0.14 * enjoy,
                  ParamMouthCornerR: 0.14 * enjoy,
                  ParamCheek: 0.42 * enjoy,
                  ParamCheekPuffL: 0,
                  ParamCheekPuffR: 0,
                  ParamAngleZ: 7.0 * enjoy
                };
                exprOverrideKey = 'gentle';
                exprOverrideWeight = env;
                actHeadZ = 7.0 * enjoy * env;
                actHeadY = -5.2 * enjoy * env;
                actLean = 0.24 * enjoy * env;
                actAhogeWag = Math.sin(elapsedSec * 12.5) * 0.68 * enjoy * env;
                actEarL = -0.38 * enjoy * env;
                actEarR = -0.38 * enjoy * env;
                actWingOpenAdd = -0.12 * enjoy * env;
              }
            } else if (k === 'patHeadShort') {
              const env = smooth(u / 0.18) * (1 - smooth((u - 0.65) / 0.35));
              exprOverride = EXPRESSIONS.disdain;
              exprOverrideWeight = 0.65 * env;
              actHeadZ = -3.5 * env;
            } else if (k === 'patHeadRecover') {
              const env = 1 - smooth(u);
              exprOverride = EXPRESSIONS.smile;
              exprOverrideWeight = 0.6 * (activeAction.finalWeight || 0.5) * env;
              actHeadZ = 4.0 * env;
            } else if (k === 'pokeCheek') {
              const pressEnv = smooth(at / 0.09) * (1 - smooth((at - 0.18) / 0.22));
              if (activeAction.side === 'L') actPressL = 0.85 * pressEnv;
              else actPressR = 0.85 * pressEnv;
              const env = smooth(u / 0.14) * (1 - smooth((u - 0.76) / 0.24));
              exprOverride = EXPRESSIONS[activeAction.variant || 'puff'];
              exprOverrideWeight = env;
              actHeadX = (activeAction.side === 'L' ? -5.5 : 5.5) * env;
              actHeadZ = (activeAction.side === 'L' ? 4.0 : -4.0) * env;
            } else if (k === 'touchHorn') {
              const dir = activeAction.side === 'L' ? -1 : 1;
              if (at < 0.65) {
                const env = smooth(at / 0.09);
                exprOverride = EXPRESSIONS.surprised;
                exprOverrideKey = 'surprised';
                exprOverrideWeight = env;
                actHeadX = dir * 6.5 * env;
                actHeadY = 4.0 * env;
                actHeadZ = dir * 5.0 * env;
                actWingOpenAdd = 0.22 * env;
                actFoldLiftAdd = 0.34 * env;
                actEarL = activeAction.side === 'L' ? 0.85 * env : 0.30 * env;
                actEarR = activeAction.side === 'R' ? 0.85 * env : 0.30 * env;
              } else {
                const env = 1 - smooth((at - 1.35) / 0.55);
                exprOverride = EXPRESSIONS.tsundere;
                exprOverrideKey = 'tsundere';
                exprOverrideWeight = env;
                actHeadX = dir * 4.0 * env;
                actWingOpenAdd = 0.08 * env;
                actFoldLiftAdd = 0.16 * env;
              }
            } else if (k === 'touchTail') {
              const env = smooth(u / 0.10) * (1 - smooth((u - 0.72) / 0.28));
              exprOverride = EXPRESSIONS[activeAction.variant || 'angry'];
              exprOverrideKey = activeAction.variant || 'angry';
              exprOverrideWeight = env;
              actHeadX = 11.5 * env;
              actHeadY = -3.0 * env;
              actBodyX = 4.5 * env;
              actWingOpenAdd = 0.16 * env;
              actFoldLiftAdd = 0.22 * env;
              actEarL = 0.55 * env;
            } else if (k === 'praise') {
              if (at < 0.48) {
                const env = smooth(at / 0.16);
                exprOverride = EXPRESSIONS.proud;
                exprOverrideKey = 'proud';
                exprOverrideWeight = env;
                actHeadZ = -4.0 * env;
              } else {
                const env = smooth((at - 0.48) / 0.22) * (1 - smooth((at - 2.10) / 0.45));
                exprOverride = EXPRESSIONS.shy;
                exprOverrideKey = 'shy';
                exprOverrideWeight = env;
                actHeadX = -8.5 * env;
                actHeadY = -4.0 * env;
                actHeadZ = -6.0 * env;
                actWingOpenAdd = -0.14 * env;
                actFoldLiftAdd = 0.28 * env;
              }
            } else if (k === 'userReturn') {
              const env = smooth(u / 0.20) * (1 - smooth((u - 0.72) / 0.28));
              exprOverride = EXPRESSIONS.gentle;
              exprOverrideKey = 'gentle';
              exprOverrideWeight = env;
              actHeadZ = 3.2 * env;
              actEarL = 0.42 * smooth(at / 0.12) * (1 - smooth((at - 0.30) / 0.25));
            } else if (k === 'idleHair') {
              // Genuine side-hair combing pose: tilts head gently toward right hand, curls hand softly inward onto silver side lock!
              const env = smooth(u / 0.18) * (1 - smooth((u - 0.76) / 0.24));
              const brush = smooth((u - 0.22) / 0.14) * (1 - smooth((u - 0.74) / 0.16)) * Math.sin(u * Math.PI * 4.5);
              actHeadZ = -6.8 * env;
              actHeadX = -4.2 * env;
              actArmR = 0.96 * env;
              actArmRInward = (0.76 + 0.055 * brush) * env;
              actWaveR = 0.27 * brush;
              actArmL = 0.06 * env;
              actNeedsRelaxedArms = true;
              S.tassel.v += Math.sin(u * Math.PI * 3.5) * 2.0;
            } else if (k === 'idleWing') {
              const env = smooth(u / 0.24) * (1 - smooth((u - 0.70) / 0.30));
              actWingOpenAdd = 0.36 * env;
              actWingFlapAdd = (Math.sin(u * Math.PI * 1.4) * 0.52 + Math.sin(u * Math.PI * 2.8) * 0.18) * env;
              actBodyZ = 2.4 * Math.sin(u * Math.PI);
              actHeadY = 2.6 * env;
            } else if (k === 'idleYawn') {
              const env = smooth(u / 0.24) * (1 - smooth((u - 0.72) / 0.28));
              exprOverride = EXPRESSIONS.sleepy;
              exprOverrideKey = 'sleepy';
              exprOverrideWeight = env;
              actJawYawn = 0.58 * smooth((u - 0.18) / 0.22) * (1 - smooth((u - 0.62) / 0.22));
              actHeadY = 4.5 * env;
              actHeadZ = 6.5 * env;
              actFoldLiftAdd = 0.18 * env;
            } else if (k === 'swatCloud' || k === 'idleCloud') {
              const env = smooth(u / 0.18) * (1 - smooth((u - 0.72) / 0.28));
              exprOverride = EXPRESSIONS.disdain;
              exprOverrideKey = 'disdain';
              exprOverrideWeight = env;
              actHeadY = 5.5 * env;
              if (k === 'swatCloud') {
                // Uses mirrored Nano Banana Arm_Wave_L reaching outward & upward right toward Little Blue Cloud with brisk shooing flick!
                actNeedsRelaxedArms = true;
                actPatCloud = smooth(at / 0.18) * (1 - smooth((at - 0.52) / 0.32));
                actArmL = 0.96 * actPatCloud;
                actArmLInward = -0.34 * actPatCloud;
                actWaveL = Math.sin(Math.max(0, at - 0.14) * 15.0) * 0.95 * actPatCloud;
                actArmR = 0.10 * actPatCloud;
                if (at >= 0.26 && !activeAction.swatNotified && cloud) {
                  activeAction.swatNotified = true;
                  cloud.notifySwatHit();
                }
              }
            } else if (k === 'wave') {
              // Silky figure-8 greeting wave with Nano Banana Arm_Wave_R + delayed wrist flick + balanced left ease!
              const env = smooth(u / 0.20) * (1 - smooth((u - 0.76) / 0.24));
              const waveEnv = smooth((u - 0.18) / 0.14) * (1 - smooth((u - 0.78) / 0.16));
              const phase = (at - 0.34) * 7.6;
              const osc = waveEnv * Math.sin(phase);
              actNeedsRelaxedArms = true;
              actArmR = 0.96 * env;
              actArmRInward = 0.16 * waveEnv * Math.cos(phase) - 0.06 * env;
              actWaveR = osc;
              actArmL = 0.14 * env;
              actWaveL = -0.18 * osc;
              actHeadZ = -5.2 * env;
              actBodyX = -2.4 * env;
              actWingOpenAdd = 0.10 * env;
              exprOverride = EXPRESSIONS.smile;
              exprOverrideKey = 'smile';
              exprOverrideWeight = 0.82 * env;
            } else if (k === 'nod') {
              const dip = smooth(at / 0.22) * (1 - smooth((at - 0.36) / 0.34));
              actHeadY = -10.5 * dip;
              exprOverride = EXPRESSIONS.smile;
              exprOverrideWeight = 0.45 * smooth(u / 0.2) * (1 - smooth((u - 0.7) / 0.3));
            } else if (k === 'tilt') {
              const env = smooth(u / 0.24) * (1 - smooth((u - 0.72) / 0.28));
              actHeadZ = 9.5 * env;
              actHeadX = -3.0 * env;
            } else if (k === 'sigh') {
              const inhale = smooth(at / 0.55) * (1 - smooth((at - 0.65) / 0.35));
              const exhale = smooth((at - 0.75) / 0.45) * (1 - smooth((at - 1.55) / 0.50));
              actHeadY = 2.8 * inhale - 5.2 * exhale;
              actLean = 0.18 * exhale;
              exprOverride = EXPRESSIONS.speechless;
              exprOverrideWeight = 0.65 * exhale;
            } else if (k === 'settle') {
              // Graceful folded-hands settle motion matching ClaudeFolded!
              const env = smooth(u / 0.25) * (1 - smooth((u - 0.70) / 0.30));
              actForceFoldedArms = true;
              actFoldSettle = env;
              actHeadZ = 3.0 * env;
              exprOverride = EXPRESSIONS.smile;
              exprOverrideWeight = 0.50 * env;
            }
          }
        }

        // 3. Interpolate base expression + action override smoothly (180ms standard / 90ms surprised)
        const baseTarget = EXPRESSIONS[targetExprKey] || EXPRESSIONS.daily;
        const speed = targetExprKey === 'surprised' ? (1 / 0.09) : (1 / 0.18);
        const eAlpha = reduced ? 1 : (1 - Math.exp(-H * speed));

        for (let i = 0; i < EXPR_COLS.length; ++i) {
          const col = EXPR_COLS[i];
          let tv = baseTarget[col];
          if (lifeLowEnergy && (col === 'ParamEyeLOpen' || col === 'ParamEyeROpen')) tv *= 0.84;
          if (exprOverride && exprOverrideWeight > 0) {
            tv = lerp(tv, exprOverride[col], exprOverrideWeight);
          }
          curExpr[col] += (tv - curExpr[col]) * eAlpha;
        }
        const baseFx = EXPR_FX[targetExprKey] || EXPR_FX.daily;
        const overFx = exprOverrideKey ? (EXPR_FX[exprOverrideKey] || EXPR_FX.daily) : null;
        for (const fk of ['shadow', 'tear', 'gloom', 'fang', 'pupil', 'foldLift', 'lipPout', 'lipShift', 'mouthRound', 'lipTint']) {
          let tv = baseFx[fk];
          if (overFx && exprOverrideWeight > 0) tv = lerp(tv, overFx[fk], exprOverrideWeight);
          curFx[fk] += (tv - curFx[fk]) * eAlpha;
        }

        // 4. Independent Random + Double Eye Blinking (never locked by emotion pin!)
        if (reduced) {
          blinkMult = 1.0;
        } else {
          if (blinkPhase >= 0) {
            blinkPhase += H;
            if (blinkPhase < 0.065) blinkMult = 1 - smooth(blinkPhase / 0.065);
            else if (blinkPhase < 0.10) blinkMult = 0;
            else if (blinkPhase < 0.205) blinkMult = smooth((blinkPhase - 0.10) / 0.105);
            else {
              blinkMult = 1.0;
              blinkPhase = -1;
              if (doubleBlink) {
                doubleBlink = false;
                blinkTimer = 0.21;
              } else {
                blinkTimer = 2.8 + rng() * 3.0;
              }
            }
          } else {
            blinkMult = 1.0;
            blinkTimer -= H;
            if (blinkTimer <= 0) {
              blinkPhase = 0;
              doubleBlink = rng() < 0.14;
            }
          }
        }

        // Eyes lead the head. 3-harmonic incommensurate posture sway keeps idle breathing organic & non-repetitive!
        const breath = reduced ? .5 : breathe();
        const ambientSway = reduced ? 0 : (Math.sin(elapsedSec * .66) * .48 + Math.sin(elapsedSec * 1.09 + 1.4) * .32 + Math.sin(elapsedSec * .37 + 2.7) * .20);
        const pointerActive = !reduced && !focusMode && !leaveToClaudeActive;
        const gazeWeight = pointerActive ? (1 - smooth((elapsedSec - pointerAt - 1.35) / 1.65)) * (1 - actHugCloud) : 0;
        const phase = elapsedSec % 13.1;
        const free = pointerActive && !activeAction && !headPatActive && !st.speaking && !st.emotionPinned;
        const atCloud = free ? (1 - gazeWeight) * (smooth((phase - 2.1) / .18) - smooth((phase - 3.18) / .34)) : 0;
        const away = free ? (1 - gazeWeight) * (smooth((phase - 8.25) / .18) - smooth((phase - 8.82) / .22)) : 0;
        const glanceX = atCloud * clamp((cloudX - (anchors?.faceX ?? .5)) * 1.8, -.55, .55) - .24 * away;
        const glanceY = atCloud * clamp(((anchors?.faceY ?? .24) - cloudY) * 2, -.35, .36) + .12 * away - .39 * actHugCloud;
        const phrase = !reduced && st.speaking ? Math.sin(elapsedSec * 6.3) * (.8 + .36 * Math.cos(elapsedSec * 2.8)) : 0;
        const tHeadX = clamp(pointerX * 12 * gazeWeight + glanceX * 9 + actHeadX + ambientSway * 1.8, -28, 28);
        const tHeadY = clamp(-pointerY * 8.8 * gazeWeight + glanceY * 3 + actHeadY + (breath - .5) * 2.4 + phrase, -26, 26);
        const tHeadZ = clamp(curExpr.ParamAngleZ + actHeadZ + pointerX * 2.2 * gazeWeight + ambientSway * 1.6, -26, 26);

        const hx = stepSpring(S.headX, tHeadX, H);
        const hy = stepSpring(S.headY, tHeadY, H);
        const hz = stepSpring(S.headZ, tHeadZ, H);

        // Head angular acceleration feeds secondary hair/tassel/ahoge inertia!
        const headAx = clamp((S.headX.v - prevHeadVx) / H, -220, 220);
        const headAy = clamp((S.headY.v - prevHeadVy) / H, -220, 220);
        const headAz = clamp((S.headZ.v - prevHeadVz) / H, -220, 220);
        prevHeadVx = S.headX.v; prevHeadVy = S.headY.v; prevHeadVz = S.headZ.v;

        const bx = stepSpring(S.bodyX, clamp(hx * 0.28 + actBodyX, -10, 10), H);
        const by = stepSpring(S.bodyY, clamp(hy * 0.22 + (breath - 0.5) * 1.8, -10, 10), H);
        const bz = stepSpring(S.bodyZ, clamp(hz * 0.26 + actBodyZ + ambientSway * 1.1, -10, 10), H);
        const bodyAx = clamp((S.bodyX.v - prevBodyVx) / H, -120, 120);
        prevBodyVx = S.bodyX.v;

        stepSpring(S.weightShift, clamp(bz * 0.08 + ambientSway * 0.24, -1, 1), H);
        stepSpring(S.bodyLean, clamp(actLean + (breath - 0.5) * 0.08, -1, 1), H);

        // Secondary Hair, Ahoge, Ears, Tassels, Sleeves & Skirt Physics!
        const wind = updateSilk(reduced,focusMode,elapsedSec,breath,bx,bz,hz,bodyAx,headAx,headAz);
        stepSpring(S.hairFront, clamp(-hz * 0.025 + wind * 0.5, -1, 1), H, -headAx * 0.032 - headAz * 0.020);
        stepSpring(S.bangL, clamp(-hz * 0.028 + wind * 0.65, -1, 1), H, -headAx * 0.038 - headAz * 0.022);
        stepSpring(S.bangR, clamp(-hz * 0.022 + wind * 0.45, -1, 1), H, -headAx * 0.028 - headAz * 0.018);
        stepSpring(S.hairSide, clamp(-hz * 0.035 - bx * 0.04 + wind * 0.8, -1, 1), H, -headAx * 0.042 - bodyAx * 0.03);
        stepSpring(S.hairBack, clamp(-bx * 0.06 + wind * 1.0, -1, 1), H, -bodyAx * 0.055 - headAx * 0.025);

        stepSpring(S.ahogeX, clamp(-hz * 0.032 + actAhogeWag + wind * 0.5, -1, 1), H, -headAx * 0.055 - headAz * 0.045);
        stepSpring(S.ahogeY, clamp((breath - 0.5) * 0.35 - hy * 0.025, -1, 1), H, -headAy * 0.045);

        stepSpring(S.earL, clamp(actEarL + (targetExprKey === 'sleepy' ? -0.30 : 0), -1, 1), H);
        stepSpring(S.earR, clamp(actEarR + (targetExprKey === 'sleepy' ? -0.30 : 0), -1, 1), H);



        // Dragon Wings (expressive mood modulation + organic breath flap + elastic wingtip-lag follow-through!)
        let exprWing = 0.45;
        if (targetExprKey === 'angry' || targetExprKey === 'surprised') exprWing = 0.74;
        else if (targetExprKey === 'proud' || targetExprKey === 'smirk') exprWing = 0.58;
        else if (targetExprKey === 'shy' || targetExprKey === 'hurt') exprWing = 0.24;
        else if (targetExprKey === 'sleepy') exprWing = 0.28;
        const tWingOpen = clamp(exprWing + actWingOpenAdd + (breath - 0.5) * 0.065, 0, 1);
        const tWingFlap = clamp((breath - 0.5) * 0.26 + actWingFlapAdd, -1, 1);
        stepSpring(S.wingLOpen, tWingOpen, H);
        stepSpring(S.wingROpen, tWingOpen, H);
        stepSpring(S.wingLFlap, tWingFlap, H);
        stepSpring(S.wingRFlap, tWingFlap, H);
        stepSpring(S.wingLTipLag, clamp(-S.wingLFlap.v * 0.22 - S.wingLOpen.v * 0.28 + wind * 0.28, -1, 1), H);
        stepSpring(S.wingRTipLag, clamp(-S.wingRFlap.v * 0.22 - S.wingROpen.v * 0.28 - wind * 0.24, -1, 1), H);

        // 5-Segment Continuous Cascaded Scaled Dragon Tail (genuine traveling phase lag root -> tip!)
        const tailBaseWave = reduced ? 0 : (Math.sin(elapsedSec * 1.18) * 0.34 + Math.sin(elapsedSec * 0.67 + 0.8) * 0.22);
        const tailMoodAmp = (targetExprKey === 'angry' || targetExprKey === 'jealous') ? 1.45
          : (targetExprKey === 'sleepy' ? 0.35 : 1.0);
        const t1 = stepSpring(S.tail01X, clamp(-bx * 0.055 + tailBaseWave * 0.45 * tailMoodAmp, -1, 1), H, -bodyAx * 0.025);
        const t2 = stepSpring(S.tail02X, clamp(t1 * 1.15 + (reduced ? 0 : Math.sin(elapsedSec * 1.18 - 0.55) * 0.16 * tailMoodAmp), -1, 1), H, S.tail01X.v * 0.14);
        const t3 = stepSpring(S.tail03X, clamp(t2 * 1.12 + (reduced ? 0 : Math.sin(elapsedSec * 1.18 - 1.10) * 0.20 * tailMoodAmp), -1, 1), H, S.tail02X.v * 0.16);
        const t4 = stepSpring(S.tail04X, clamp(t3 * 1.10 + (reduced ? 0 : Math.sin(elapsedSec * 1.18 - 1.65) * 0.24 * tailMoodAmp), -1, 1), H, S.tail03X.v * 0.18);
        stepSpring(S.tail05X, clamp(t4 * 1.08 + (reduced ? 0 : Math.sin(elapsedSec * 1.18 - 2.20) * 0.28 * tailMoodAmp), -1, 1), H, S.tail04X.v * 0.20);
        stepSpring(S.tail01Y, clamp((breath - 0.5) * 0.18, -1, 1), H);
        stepSpring(S.tail05Y, reduced ? 0 : clamp(Math.cos(elapsedSec * 1.18 - 2.0) * 0.24 * tailMoodAmp, -1, 1), H);

        // Dual-Stance & Articulated Two-Hand Choreography (Folded expressive posture + zero-ghost Nano Banana raised arms!)
        const hostStance = st.stance === 'relaxed' ? 'relaxed' : (st.stance === 'folded' ? 'folded' : desiredStance);
        const wantFold = actForceFoldedArms ? 1.0 : (actNeedsRelaxedArms ? 0.0 : (hostStance === 'folded' ? 1.0 : 0.0));
        stepSpring(S.stanceFold, wantFold, H);
        stepSpring(S.foldCarry, clamp(bz * 0.08 + ambientSway * 0.25 + actFoldSettle * 0.35, -1, 1), H);
        stepSpring(S.foldBreath, clamp((breath - 0.45) * 0.85 + actFoldSettle * 0.55, -1, 1), H);
        stepSpring(S.foldLift, clamp(curFx.foldLift + actFoldLiftAdd + (headPatActive ? -0.14 : 0), -0.5, 1), H);

        const idleArmDriftL = reduced ? 0 : (0.016 * Math.sin(elapsedSec * 1.22 + 0.65) + 0.02 * (breath - 0.5));
        const idleArmDriftR = reduced ? 0 : (0.016 * Math.sin(elapsedSec * 1.22 - 0.65) + 0.02 * (breath - 0.5));
        stepSpring(S.armLRaise, clamp(actArmL + idleArmDriftL, -1, 1), H);
        stepSpring(S.armRRaise, clamp(actArmR + idleArmDriftR, -1, 1), H);
        stepSpring(S.armLWave, clamp(actWaveL, -1, 1), H);
        stepSpring(S.armRWave, clamp(actWaveR, -1, 1), H);
        stepSpring(S.armLInward, clamp(actArmLInward, -1, 1), H);
        stepSpring(S.armRInward, clamp(actArmRInward, -1, 1), H);
        // Secondary 65ms delayed wrist-flick physics driven by forearm wave & raise velocity!
        stepSpring(S.armLWristLag, clamp(S.armLWave.x * 0.85 - S.armLWave.v * 0.075 - S.armLRaise.v * 0.06, -1, 1), H);
        stepSpring(S.armRWristLag, clamp(S.armRWave.x * 0.85 - S.armRWave.v * 0.075 - S.armRRaise.v * 0.06, -1, 1), H);
        stepSpring(S.patCloud, clamp(actPatCloud, 0, 1), H);
        stepSpring(S.hugCloud, clamp(actHugCloud, 0, 1), H);
        stepSpring(S.cheekPressL, clamp(actPressL, 0, 1), H);
        stepSpring(S.cheekPressR, clamp(actPressR, 0, 1), H);

        const targetEyeX = clamp(curExpr.ParamEyeSide + .67 * pointerX * gazeWeight + glanceX, -1, 1);
        const targetEyeY = clamp(curExpr.ParamEyeBallY - .55 * pointerY * gazeWeight + glanceY, -1, 1);
        stepSpring(S.eyeBallX, targetEyeX, H);
        stepSpring(S.eyeBallY, targetEyeY, H);

        // 6. Step Lip-Sync Speech Engine
        const baseMouthOpen = clamp(Math.max(curExpr.ParamMouthOpenY, actJawYawn), 0, 1);
        speechOut = speech
          ? speech.step(H, st, clockMs, curExpr.ParamMouthForm, baseMouthOpen)
          : { ParamMouthOpenY: baseMouthOpen, ParamMouthForm: curExpr.ParamMouthForm, ParamMouthRound: 0, ParamOralDepth: baseMouthOpen, ParamTeethUpper: 0, ParamTeethLower: 0, ParamTongueShow: 0, ParamTongueY: 0 };

        // 7. Step Independent Little Blue Cloud Entity
        if (cloud) {
          cloudOut = cloud.step(H, anchors || {}, {
            emotion: targetExprKey,
            mood: st.mood,
            mode: st.mode,
            thinking: !!st.thinking,
            speaking: !!st.speaking,
            reducedMotion: reduced,
            hugging: (S.hugCloud.x > .04 && activeAction?.kind !== 'idleCloud') || leaveToClaudeActive,
            pointerStageX,
            pointerStageY,
            pointerMoved
          });
          cloudX = cloudOut.x;
          cloudY = cloudOut.y;
          pointerMoved = false;
          if (cloudOut.events && cloudOut.events.length) {
            for (const ev of cloudOut.events) {
              if (ev.type === 'cloudPerchSwatRequest') {
                triggerAction('swatCloud');
              }
            }
          }
        }
      }

      // If dt was smaller than H (e.g. >120Hz monitor), ensure valid outputs from current state
      if (!speechOut && speech) {
        speechOut = speech.step(0, st, clockMs, curExpr.ParamMouthForm, curExpr.ParamMouthOpenY);
      }
      if (!cloudOut && cloud) {
        cloudOut = cloud.step(0, anchors || {}, {
          emotion: currentExprKey, mood: st.mood, mode: st.mode,
          thinking: !!st.thinking, speaking: !!st.speaking, reducedMotion: reduced,
          hugging: (S.hugCloud.x > .04 && activeAction?.kind !== 'idleCloud') || leaveToClaudeActive,
          pointerStageX, pointerStageY, pointerMoved: false
        });
      }

      // Assemble complete Cubism-compatible parameter dictionary (strictly finite & clamped!)
      const breathNow = reduced ? .5 : breathe();
      const puffL = clamp(curExpr.ParamCheekPuffL * (1 - 0.8 * S.cheekPressL.x), 0, 1);
      const puffR = clamp(curExpr.ParamCheekPuffR * (1 - 0.8 * S.cheekPressR.x), 0, 1);

      // Natural living eyelid-gaze coupling & organic cornea highlight breathing (looking down softens upper lids!)
      const gazeLidDelta = S.eyeBallY.x < 0 ? S.eyeBallY.x * 0.13 : S.eyeBallY.x * 0.06;
      const gazeBrowDelta = S.eyeBallY.x * 0.07;
      const glintShimmer = reduced ? 1.0 : (1.0 + 0.032 * Math.sin(elapsedSec * 2.15) + 0.018 * Math.sin(elapsedSec * 3.7 + 1.1));

      const params = {
        ParamAngleX: S.headX.x,
        ParamAngleY: S.headY.x,
        ParamAngleZ: S.headZ.x,
        ParamBodyAngleX: S.bodyX.x,
        ParamBodyAngleY: S.bodyY.x,
        ParamBodyAngleZ: S.bodyZ.x,
        ParamBreath: breathNow,
        ParamWeightShift: S.weightShift.x,
        ParamBodyLean: S.bodyLean.x,

        ParamEyeLOpen: clamp((curExpr.ParamEyeLOpen + gazeLidDelta) * blinkMult, 0, 1.2),
        ParamEyeROpen: clamp((curExpr.ParamEyeROpen + gazeLidDelta) * blinkMult, 0, 1.2),
        ParamEyeLSmile: clamp(curExpr.ParamEyeLSmile, 0, 1),
        ParamEyeRSmile: clamp(curExpr.ParamEyeRSmile, 0, 1),
        ParamEyeLSquint: clamp(curExpr.ParamEyeLSquint, 0, 1),
        ParamEyeRSquint: clamp(curExpr.ParamEyeRSquint, 0, 1),
        ParamEyeLGlint: clamp(curExpr.ParamEyeLGlint * glintShimmer, 0, 1),
        ParamEyeRGlint: clamp(curExpr.ParamEyeRGlint * glintShimmer, 0, 1),
        ParamEyeBallX: S.eyeBallX.x,
        ParamEyeBallY: S.eyeBallY.x,
        ParamEyeSide: curExpr.ParamEyeSide,

        ParamBrowLY: clamp(curExpr.ParamBrowLY + gazeBrowDelta, -1, 1),
        ParamBrowRY: clamp(curExpr.ParamBrowRY + gazeBrowDelta, -1, 1),
        ParamBrowLAngle: curExpr.ParamBrowLAngle,
        ParamBrowRAngle: curExpr.ParamBrowRAngle,
        ParamBrowLForm: curExpr.ParamBrowLForm,
        ParamBrowRForm: curExpr.ParamBrowRForm,

        ParamMouthOpenY: speechOut ? speechOut.ParamMouthOpenY : 0,
        ParamMouthForm: speechOut ? speechOut.ParamMouthForm : -0.08,
        ParamMouthCornerL: curExpr.ParamMouthCornerL,
        ParamMouthCornerR: curExpr.ParamMouthCornerR,
        ParamMouthRound: clamp(Math.max(speechOut ? speechOut.ParamMouthRound : 0, curFx.mouthRound || 0), 0, 1),
        ParamOralDepth: speechOut ? speechOut.ParamOralDepth : 0,
        ParamTeethUpper: speechOut ? speechOut.ParamTeethUpper : 0,
        ParamTeethLower: speechOut ? speechOut.ParamTeethLower : 0,
        ParamTongueShow: speechOut ? speechOut.ParamTongueShow : 0,
        ParamTongueY: speechOut ? speechOut.ParamTongueY : 0,

        ParamCheek: clamp(curExpr.ParamCheek, 0, 1),
        ParamCheekPuffL: puffL,
        ParamCheekPuffR: puffR,
        ParamCheekPressL: S.cheekPressL.x,
        ParamCheekPressR: S.cheekPressR.x,

        ParamHairFront: S.hairFront.x,
        ParamBangL: S.bangL.x,
        ParamBangR: S.bangR.x,
        ParamHairSide: S.hairSide.x,
        ParamHairBack: S.hairBack.x,
        ParamAhogeX: S.ahogeX.x,
        ParamAhogeY: S.ahogeY.x,
        ParamEarL: S.earL.x,
        ParamEarR: S.earR.x,
        ParamTasselSwing: S.tassel.x,
        ParamBeltSwing: S.belt.x,
        ParamCuffL: S.cuffL.x,
        ParamSleeveL: S.sleeveL.x,
        ParamSleeveR: S.sleeveR.x,
        ParamHemL: S.hemL.x,
        ParamHemR: S.hemR.x,

        ParamWingLOpen: S.wingLOpen.x,
        ParamWingROpen: S.wingROpen.x,
        ParamWingLFlap: S.wingLFlap.x,
        ParamWingRFlap: S.wingRFlap.x,
        ParamWingLTipLag: S.wingLTipLag.x,
        ParamWingRTipLag: S.wingRTipLag.x,

        ParamTail01X: S.tail01X.x,
        ParamTail02X: S.tail02X.x,
        ParamTail03X: S.tail03X.x,
        ParamTail04X: S.tail04X.x,
        ParamTail05X: S.tail05X.x,
        ParamTail01Y: S.tail01Y.x,
        ParamTail05Y: S.tail05Y.x,

        ParamArmLRaise: S.armLRaise.x,
        ParamArmRRaise: S.armRRaise.x,
        ParamArmLWave: S.armLWave.x,
        ParamArmRWave: S.armRWave.x,
        ParamArmLInward: S.armLInward.x,
        ParamArmRInward: S.armRInward.x,
        ParamArmLWristLag: S.armLWristLag.x,
        ParamArmRWristLag: S.armRWristLag.x,
        ParamStanceFold: S.stanceFold.x,
        ParamFoldCarry: S.foldCarry.x,
        ParamFoldBreath: S.foldBreath.x,
        ParamFoldLift: S.foldLift.x,
        ParamPatCloud: S.patCloud.x,
        ParamHugCloud: S.hugCloud.x,
        ParamEyeShadow: clamp(curFx.shadow, 0, 1),
        ParamEyeTear: clamp(curFx.tear, 0, 1),
        ParamGloom: clamp(curFx.gloom, 0, 1),
        ParamFangHint: clamp(curFx.fang, 0, 1),
        ParamPupilScale: clamp(curFx.pupil, 0.78, 1.08),
        ParamLipPout: clamp(curFx.lipPout || 0, 0, 1),
        ParamLipShift: clamp(curFx.lipShift || 0, -1, 1),
        ParamLipTint: clamp(curFx.lipTint == null ? 0.92 : curFx.lipTint, 0.5, 1.3)
      };

      if (cloudOut && cloudOut.params) {
        Object.assign(params, cloudOut.params);
      }

      const actionName = headPatActive ? 'patHead' : (activeAction ? activeAction.kind : (st.speaking ? 'speak' : (st.thinking ? 'think' : '')));
      return {
        params,
        cloud: cloudOut,
        action: actionName,
        actionLabel: ACTION_LABELS[actionName] || EXPRESSION_LABELS[currentExprKey] || '日常',
        expression: currentExprKey,
        headPatProgress: headPatActive ? clamp((headPatHoldSec - 0.3) / 1.7 + headPatRub, 0, 1) : 0
      };
    }

    function forceExpressionImmediate(key) {
      const resolved = resolveExpressionKey(key);
      currentExprKey = resolved;
      exprHoldUntil = elapsedSec + 10.0;
      Object.assign(curExpr, EXPRESSIONS[resolved]);
      Object.assign(curFx, EXPR_FX[resolved] || EXPR_FX.daily);
      blinkPhase = -1;
      blinkMult = 1.0;
    }

    return {
      step,
      setPointer,
      setStance,
      get stance() { return desiredStance; },
      beginHeadPat,
      moveHeadPat,
      endHeadPat,
      triggerAction,
      cancelInteractions,
      resetPhysicsVelocities,
      sampleSilk,
      forceExpressionImmediate,
      cloud,
      speech,
      get action() { return headPatActive ? 'patHead' : (activeAction ? activeAction.kind : ''); },
      get actionLabel() { return ACTION_LABELS[this.action] || EXPRESSION_LABELS[currentExprKey] || '日常'; },
      get expression() { return currentExprKey; },
      snapshot() {
        return {
          elapsedSec, currentExprKey, activeAction: activeAction ? activeAction.kind : '',
          headPatActive, leaveToClaudeActive, cloud: cloud ? cloud.snapshot() : null
        };
      }
    };
  }

  const api = {
    create: createBehaviorController,
    EXPRESSIONS,
    EXPRESSION_KEYS,
    EXPRESSION_LABELS,
    ACTION_LABELS,
    resolveExpressionKey,
    gptReaction
  };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  if (root) root.EchoGptBehavior = api;
})(typeof window !== 'undefined' ? window : globalThis);
