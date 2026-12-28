// Original illustration rigs. Only rich bundles expose the separate face and physics channels.
(function (root) {
  'use strict';

  const actions = ['nod', 'tilt', 'wink', 'shake', 'listen', 'stretch'];
  const clamp = (x, lo = -1, hi = 1) => Math.min(hi, Math.max(lo, x));
  function smooth(x) {
    const t = clamp(x, 0, 1);
    return t * t * (3 - 2 * t);
  }
  function envelope(t, a, b, c, d) {
    return smooth((t - a) / (b - a)) * (1 - smooth((t - c) / (d - c)));
  }

  const armActions = ['welcome', 'offerR', 'offerL', 'curtsy'];

  const foldedActions = ['settle', 'curtsy'];

  const richActions = [...actions, 'pet', 'joy', 'shy', 'pray', 'cheer', 'giggle', 'peek', 'sigh'];
  const richArmActions = [...armActions, 'wave', 'waveBoth', 'heart'];
  const actionLabels = {
    heart: '扶胸', wave: '挥手', waveBoth: '双手挥动', welcome: '欢迎', offerL: '伸手示意', offerR: '伸手示意',
    shy: '别过脸', wink: '眨眼', tilt: '歪头', sigh: '轻叹', pray: '捧心祈愿', pet: '摸头', joy: '开心',
    nod: '点头', shake: '摇头', listen: '倾听', stretch: '伸懒腰', settle: '抱臂', curtsy: '欠身',
    cheer: '加油', giggle: '轻笑', peek: '偷看', speak: '说话', think: '思考', focus: '专注'
  };

  // Face channels in expression order: jaw, lip curve, eye smile, blush,
  // brow lift/angle/asymmetry, pitch, roll, left/right lid drop, resting gaze X/Y.
  const feelings = {
    smile:     [0,   .82, .62, .34, .24,  .18,  .04,  1.4,  2.2, .14, .16,  .04,  .03],
    happy:     [.52, .85, .98, .66, .48,  .20,  .03,  3.2, -2.6, .28, .30,  0,    .06],
    shy:       [0,   .44, .56, .88, .18,  .62, -.09, -4.6, -3.4, .24, .28, -.58, -.28],
    surprised: [.64,-.82, 0,   .26, .92,  .12,  .04,  4.2,  1.4, 0,   0,    0,    .08],
    sad:       [0,  -.74, .05, .18, -.22, .88,  .08, -3.8,  3.2, .30, .27, -.20, -.46],
    angry:     [0,  -.78, 0,   .38, -.58,-.86, -.12, -2.4, -2.2, .22, .28,  .44,  .04],
    focus:     [0,   .14, .12, .05, -.24,-.26,  .02, -3.0, -.8,  .18, .18,  0,   -.16]
  };
  const lidDrop = { happy: .28, shy: .24, angry: .22, sad: .28, focus: .18, smile: .14 };
  // Gentle chat reaction for Claude: warm encouragement, shy blush on praise, empathetic comfort.
  function claudeReaction(user, reply = '') {
    const clean = text => String(text || '').replace(/\x60{3}[\s\S]*?(?:\x60{3}|$)|\x60[^\x60]*\x60|https?:\/\/\S+/g, ' ');
    const lastClause = text => clean(text).split(/だけど|でも、|けれど|但是|不过|可是|[，,。]\s*(?:但|现在|这次|后来)/).filter(Boolean).pop() || '';
    const prompt = lastClause(user), answer = lastClause(reply);
    const comfort = { emotion: 'sad', gesture: 'nod', relaxed: 'heart' };
    const study = { emotion: 'focus', gesture: 'listen' };
    const pleased = { emotion: 'happy', gesture: 'joy' };
    if (/疲れ|つらい|辛い|悲しい|しんどい|落ち込|寂しい|眠い|休みたい|难过|伤心|[好很太]累|累了|疲惫|压力好大|焦虑|害怕|撑不住|心情(很差|不好)|不开心|想哭|抱抱|失落/.test(prompt)) return comfort;
    if (/失敗|できな|分からない|わからない|うまくいか|成功しな|エラー|失败|报错|没(有)?(能|做)?(完成|成功|通过|做完|搞定|解决)|还(没|差)|未(完成|通过|解决)|不成功|没做出来|卡住|不太懂|搞不懂/.test(prompt)) return study;
    if (/かわいい|可愛い|きれいだね|大好き|好きだよ|優しいね|喜欢你|爱你|(?:你|claude|クロード).{0,6}(?:可爱|漂亮|好看|厉害|温柔|聪明|贴心)/i.test(prompt)
        && !/好きじゃな|可愛くない|不喜欢|不可爱|不爱你|讨厌/.test(prompt)) return { emotion: 'shy', gesture: 'shy' };
    if (/成功した|できた(?:よ|ぞ|！|$)|やったぞ|うまくいった|成功了|完成了|终于(做到了|做完|搞定|通过|解决)|通过了|考过了|太棒了|我做到了/.test(prompt)
        && !/[吗么？?]/.test(prompt)) return pleased;
    if (/まさか|本当[？?]|びっくり|没想到|竟然|居然|真的假的|真的吗|[!?！？]{2,}/.test(prompt)) return { emotion: 'surprised', gesture: 'tilt' };
    if (/コード|ループ|配列|プログラム|帮我(分析|看看)|怎么(做|写|办|解)|为什么|代码|原理|推导|复习|循环|C\s*语言/i.test(prompt)) return study;
    if (/^(?:おはよう|こんにちは|こんばんは|ただいま|またね|你好|嗨|早安|早上好|晚上好|再见|拜拜|hello\b|hi\b)/i.test(prompt)) {
      return { emotion: 'smile', gesture: 'nod', relaxed: 'wave' };
    }
    if (/ありがとう|おやすみ|谢谢|晚安|辛苦了/.test(prompt)) return { emotion: 'smile', gesture: 'nod' };
    if (/休めよう|休もう|お疲れ|無理しな|大丈夫|别难过|别勉强|辛苦了|歇一会|我陪你|喝口水/.test(answer)) return comfort;
    if (/照れ|恥ずかし|急に|褒め|害羞|不好意思/.test(answer)) return { emotion: 'shy', gesture: 'shy' };
    if (/まさか|びっくり|本当[？?]|竟然|没想到|真的吗/.test(answer)) return { emotion: 'surprised', gesture: 'tilt' };
    if (/やったね|頑張った|おめでとう|恭喜|做得漂亮|太棒了|成功了/.test(answer)) return pleased;
    return { emotion: '', gesture: '' };
  }
  // Prefer the speaker's situation over stock lines in a reply (her own
  // greeting mentions "助手"). A reply can still supply a missing cue.
  function kurisuReaction(user, reply = '') {
    const clean = text => String(text || '').replace(/\x60{3}[\s\S]*?(?:\x60{3}|$)|\x60[^\x60]*\x60|https?:\/\/\S+/g, ' ');
    // A later contrast often changes the outcome: “失败过，但这次成功了”.
    const lastClause = text => clean(text).split(/だけど|でも、|けれど|但是|不过|可是|[，,。]\s*(?:但|现在|这次|后来)/).filter(Boolean).pop() || '';
    const prompt = lastClause(user), answer = lastClause(reply);
    const comfort = { emotion: 'sad', gesture: 'nod', relaxed: 'heart' };
    const study = { emotion: 'focus', gesture: 'listen' };
    const pleased = { emotion: 'happy', gesture: 'nod' };
    if (/疲れ|つらい|辛い|悲しい|しんどい|落ち込|寂しい|眠い|休みたい|难过|伤心|[好很太]累|累了|疲惫|压力好大|焦虑|害怕|撑不住|心情(很差|不好)|不开心|想哭|抱抱|失落/.test(prompt)) return comfort;
    if (/失敗|できな|分からない|わからない|うまくいか|成功しな|エラー|失败|报错|没(有)?(能|做)?(完成|成功|通过|做完|搞定|解决)|还(没|差)|未(完成|通过|解决)|不成功|没做出来|卡住|不太懂|搞不懂/.test(prompt)) return study;
    if (/(?:^|[，。！\s])(?:我的|小)?助手(?:啊|哟|さん|[、，。？！,\s!?]|$)|克里斯蒂娜|克莉丝蒂娜|christina|クリスティーナ|ツンデレ|傲娇/i.test(prompt)) {
      return { emotion: 'angry', gesture: 'shake' };
    }
    if (/かわいい|可愛い|きれいだね|大好き|好きだよ|優しいね|喜欢你|爱你|(?:你|红莉栖).{0,6}(?:可爱|漂亮|好看|厉害|温柔|聪明|天才)|天才少女/.test(prompt)
        && !/好きじゃな|可愛くない|不喜欢|不可爱|不爱你|讨厌/.test(prompt)) return { emotion: 'shy', gesture: 'shy' };
    if (/成功した|できた(?:よ|ぞ|！|$)|やったぞ|うまくいった|成功了|完成了|终于(做到了|做完|搞定|通过|解决)|通过了|考过了|太棒了|我做到了/.test(prompt)
        && !/[吗么？?]/.test(prompt)) return pleased;
    if (/まさか|本当[？?]|びっくり|没想到|竟然|居然|真的假的|真的吗|[!?！？]{2,}/.test(prompt)) return { emotion: 'surprised', gesture: 'tilt' };
    if (/実験|仮説|検証|なぜ|どうして|タイムマシン|コード|ループ|原理|帮我(分析|看看)|怎么(做|写|办|解)|为什么|代码|实验|假设|世界线|时间机器|推导|复习|循环/.test(prompt)) return study;
    if (/^(?:おはよう|こんにちは|こんばんは|ただいま|またね|你好|嗨|早安|早上好|晚上好|再见|拜拜|hello\b|hi\b)/i.test(prompt)) {
      return { emotion: 'smile', gesture: 'nod', relaxed: 'wave' };
    }
    if (/ありがとう|おやすみ|谢谢|晚安|辛苦了/.test(prompt)) return { emotion: 'smile', gesture: 'nod' };
    if (/休んだら|休もう|お疲れ|無理しな|別に心配|别难过|别勉强|辛苦了|歇一会|我陪你|喝口水/.test(answer)) return comfort;
    if (/失敗|うまくいか|仮説|検証|確かめて|失败|还没|未完成|不成功|检查一下|验证|推导|先分析/.test(answer)) return study;
    if (/照れ|恥ずかし|急に|勘違いしない|才没有|突然说什么|别误会|不好意思/.test(answer)) return { emotion: 'shy', gesture: 'shy' };
    if (/まさか|びっくり|本当[？?]|竟然|没想到|真的吗/.test(answer)) return { emotion: 'surprised', gesture: 'tilt' };
    if (/やるじゃない|やったね|おめでとう|頑張った|恭喜|做得漂亮|太棒了|成功了/.test(answer)) return pleased;
    return { emotion: '', gesture: '' };
  }

  // Jaw, lip curve, eye smile, blush, brow lift/angle/asymmetry, pitch, roll.
  const kurisuRest = {
    relaxed: [0, .54, .12, .07, .05, .02, .025, .2, .7],
    folded: [0, -.34, 0, .035, -.075, -.18, .20, -.8, 2.8]
  };
  // Kurisu leads with her eyes. The last four channels are left/right lid
  // drop and the resting gaze, independent of head tracking and lip sync.
  const kurisuFeelings = {
    smile:     [0, .74, .48, .19, .15, .16, .065, 1, -1.6, .12, .17, .08, .02],
    happy:     [.02, .79, .96, .38, .31, .22, .025, 2.8, -3.2, .31, .34, 0, .05],
    shy:       [0, -.16, .09, .84, .13, .48, -.14, -4.8, -3, .27, .34, -.71, -.34],
    surprised: [.57, -.83, 0, .085, .76, .08, .035, 3.2, .8, 0, 0, 0, .06],
    sad:       [.015, -.56, 0, .14, -.02, .76, -.05, -3.6, 2, .32, .29, -.23, -.52],
    angry:     [0, -.69, 0, .24, -.32, -.67, .20, -1.6, 3.3, .17, .33, .61, .03],
    focus:     [0, -.04, 0, .015, -.18, -.29, -.015, -2.4, -.7, .19, .19, 0, -.11]
  };
  const emotions = Object.keys(feelings);
  const staticFace = new Set(['sideLook', 'lookX', 'lookY', 'lidL', 'lidR', 'jaw', 'lips',
    'flush', 'smileL', 'smileR', 'liftL', 'liftR', 'angleL', 'angleR']);

  const physics = ['HairFront', 'HairSideL', 'HairSideR', 'HairBackL', 'HairBackR', 'HairY',
    'Ribbon', 'Sash', 'Skirt', 'SleeveL', 'SleeveR', 'EyeBounceL', 'EyeBounceR'];

  // Syllable boundaries in seconds, jaw opening, lip spread. The gaps let the lips meet.
  const phrase = [
    [0, .27, .9, .68], [.27, .44, .36, .83], [.44, .76, .73, -.81],
    [.76, .98, .58, .65], [.98, 1.19, .41, -.69], [1.34, 1.53, .34, .78],
    [1.53, 1.86, .86, .52], [1.86, 2.12, .55, -.76], [2.12, 2.39, .6, .72]
  ];
  function articulation(t) {
    const phase = t % 2.86;
    for (const [start, end, jaw, lips] of phrase) {
      if (phase < start || phase >= end) continue;
      const u = (phase - start) / (end - start);
      return [jaw * envelope(u, 0, .36, .56, 1), lips];
    }
    return [0, .18];
  }

  // Japanese per-phoneme / mora viseme engine shared by Claude and Kurisu across Desktop and Web.
  const JA_READINGS = [
    ['牧瀬紅莉栖', 'まきせくりす'], ['お疲れさま', 'おつかれさま'], ['お疲れ様', 'おつかれさま'],
    ['ありがとう', 'ありがとう'], ['よろしく', 'よろしく'], ['すみません', 'すみません'],
    ['大丈夫', 'だいじょうぶ'], ['着眼点', 'ちゃくがんてん'], ['初期値', 'しょきち'],
    ['手がかり', 'てがかり'], ['世界線', 'せかいせん'], ['お疲れ', 'おつかれ'],
    ['もう一度', 'もういちど'], ['最初', 'さいしょ'], ['最後', 'さいご'],
    ['一行', 'いちぎょう'], ['一口', 'ひとくち'], ['一度', 'いちど'],
    ['一緒', 'いっしょ'], ['集中', 'しゅうちゅう'], ['頑張っ', 'がんばっ'],
    ['頑張', 'がんば'], ['確かめ', 'たしかめ'], ['確か', 'たしか'],
    ['助手', 'じょしゅ'], ['仮説', 'かせつ'], ['検証', 'けんしょう'],
    ['実験', 'じっけん'], ['成功', 'せいこう'], ['失敗', 'しっぱい'],
    ['実行', 'じっこう'], ['計算', 'けいさん'], ['予想', 'よそう'],
    ['結果', 'けっか'], ['記録', 'きろく'], ['余白', 'よはく'],
    ['課題', 'かだい'], ['数字', 'すうじ'], ['時間', 'じかん'],
    ['勉強', 'べんきょう'], ['研究', 'けんきゅう'], ['計画', 'けいかく'],
    ['記憶', 'きおく'], ['問題', 'もんだい'], ['意味', 'いみ'],
    ['理由', 'りゆう'], ['方法', 'ほうほう'], ['準備', 'じゅんび'],
    ['予定', 'よてい'], ['完了', 'かんりょう'], ['休憩', 'きゅうけい'],
    ['全部', 'ぜんぶ'], ['本当', 'ほんとう'], ['絶対', 'ぜったい'],
    ['普通', 'ふつう'], ['特別', 'とくべつ'], ['簡単', 'かんたん'],
    ['無理', 'むり'], ['心配', 'しんぱい'], ['確認', 'かくにん'],
    ['整理', 'せいり'], ['分析', 'ぶんせき'], ['解決', 'かいけつ'],
    ['説明', 'せつめい'], ['質問', 'しつもん'], ['返事', 'へんじ'],
    ['連絡', 'れんらく'], ['相談', 'そうだん'], ['応援', 'おうえん'],
    ['練習', 'れんしゅう'], ['復習', 'ふくしゅう'], ['予習', 'よしゅう'],
    ['試験', 'しけん'], ['宿題', 'しゅくだい'], ['仕事', 'しごと'],
    ['作業', 'さぎょう'], ['目標', 'もくひょう'], ['達成', 'たっせい'],
    ['感謝', 'かんしゃ'], ['約束', 'やくそく'], ['音楽', 'おんがく'],
    ['素敵', 'すてき'], ['最高', 'さいこう'], ['大変', 'たいへん'],
    ['大切', 'たいせつ'], ['元気', 'げんき'], ['毎日', 'まいにち'],
    ['夕方', 'ゆうがた'], ['天気', 'てんき'], ['可愛', 'かわい'],
    ['綺麗', 'きれい'], ['今日', 'きょう'], ['明日', 'あした'],
    ['昨日', 'きのう'], ['手伝', 'てつだ'], ['立ち上が', 'たちあが'],
    ['書き留め', 'かきとめ'], ['難し', 'むずかし'], ['小さ', 'ちいさ'],
    ['少し', 'すこし'], ['嬉し', 'うれし'], ['悲し', 'かなし'],
    ['楽し', 'たのし'], ['優し', 'やさし'], ['静か', 'しずか'],
    ['眠い', 'ねむい'], ['疲れ', 'つかれ'], ['休め', 'やすめ'],
    ['休も', 'やすも'], ['休ん', 'やすん'], ['休み', 'やすみ'],
    ['休', 'やす'], ['始め', 'はじめ'], ['終わ', 'おわ'],
    ['進め', 'すすめ'], ['試そ', 'ためそ'], ['試し', 'ためし'],
    ['眺め', 'ながめ'], ['飲ん', 'のん'], ['伸び', 'のび'],
    ['言っ', 'いっ'], ['言わ', 'いわ'], ['呼ば', 'よば'],
    ['照れ', 'てれ'], ['取り', 'とり'], ['広げ', 'ひろげ'],
    ['置い', 'おい'], ['書い', 'かい'], ['違っ', 'ちがっ'],
    ['同じ', 'おなじ'], ['出る', 'でる'], ['出て', 'でて'],
    ['見て', 'みて'], ['見る', 'みる'], ['見え', 'みえ'],
    ['急に', 'きゅうに'], ['急', 'きゅう'], ['紅莉栖', 'くりす'],
    ['牧瀬', 'まきせ'], ['何から', 'なにから'], ['何よ', 'なによ'],
    ['何', 'なに'], ['私', 'わたし'], ['今', 'いま'],
    ['前', 'まえ'], ['外', 'そと'], ['窓', 'まど'],
    ['水', 'みず'], ['声', 'こえ'], ['手', 'て'],
    ['目', 'め'], ['口', 'くち'], ['顔', 'かお'],
    ['頭', 'あたま'], ['髪', 'かみ'], ['心', 'こころ'],
    ['気', 'き'], ['先', 'さき'], ['他', 'ほか'],
    ['順', 'じゅん'], ['回', 'かい'], ['分', 'ふん'],
    ['秒', 'びょう'], ['時', 'じ'], ['日', 'ひ'],
    ['話', 'はな'], ['聞', 'き'], ['思', 'おも'],
    ['考', 'かんが'], ['戻', 'もど'], ['次', 'つぎ'],
    ['見', 'み'], ['書', 'か'], ['言', 'い'],
    ['出', 'で'], ['少', 'すこ'], ['多', 'おお'],
    ['好', 'す'], ['嫌', 'きら'], ['笑', 'わら'],
    ['泣', 'な'], ['怒', 'おこ'], ['驚', 'おどろ'],
    ['忘', 'わす'], ['覚', 'おぼ'], ['知', 'し'],
    ['作', 'つく'], ['使', 'つか'], ['選', 'えら'],
    ['待', 'ま'], ['来', 'き'], ['行', 'い'],
    ['帰', 'かえ'], ['入', 'はい'], ['開', 'あ'],
    ['閉', 'と'], ['続', 'つづ'], ['止', 'と'],
    ['動', 'うご'], ['変', 'か'], ['直', 'なお'],
    ['守', 'まも'], ['助', 'たす'], ['信', 'しん'],
    ['願', 'ねが'], ['祈', 'いの'], ['朝', 'あさ'],
    ['昼', 'ひる'], ['夜', 'よる'], ['風', 'かぜ'],
    ['光', 'ひかり'], ['空', 'そら'], ['星', 'ほし'],
    ['音', 'おと'], ['一', 'いち'], ['二', 'に'],
    ['三', 'さん'], ['四', 'よん'], ['五', 'ご'],
    ['六', 'ろく'], ['七', 'なな'], ['八', 'はち'],
    ['九', 'きゅう'], ['十', 'じゅう'],
    ['claude', 'くろーど'], ['echo', 'えこー'], ['api', 'えーぴーあい'],
    ['sum', 'さむ'], ['专注', 'しゅうちゅう'], ['你好', 'こんいちは']
  ].sort((a, b) => b[0].length - a[0].length);

  const JA_KANA = {
    'あ': ['', 'a'], 'い': ['', 'i'], 'う': ['', 'u'], 'え': ['', 'e'], 'お': ['', 'o'],
    'ぁ': ['', 'a'], 'ぃ': ['', 'i'], 'ぅ': ['', 'u'], 'ぇ': ['', 'e'], 'ぉ': ['', 'o'],
    'か': ['c', 'a'], 'き': ['c', 'i'], 'く': ['c', 'u'], 'け': ['c', 'e'], 'こ': ['c', 'o'],
    'が': ['c', 'a'], 'ぎ': ['c', 'i'], 'ぐ': ['c', 'u'], 'げ': ['c', 'e'], 'ご': ['c', 'o'],
    'さ': ['c', 'a'], 'し': ['c', 'i'], 'す': ['c', 'u'], 'せ': ['c', 'e'], 'そ': ['c', 'o'],
    'ざ': ['c', 'a'], 'じ': ['c', 'i'], 'ず': ['c', 'u'], 'ぜ': ['c', 'e'], 'ぞ': ['c', 'o'],
    'た': ['c', 'a'], 'ち': ['c', 'i'], 'つ': ['c', 'u'], 'て': ['c', 'e'], 'と': ['c', 'o'],
    'だ': ['c', 'a'], 'ぢ': ['c', 'i'], 'づ': ['c', 'u'], 'で': ['c', 'e'], 'ど': ['c', 'o'],
    'な': ['c', 'a'], 'に': ['c', 'i'], 'ぬ': ['c', 'u'], 'ね': ['c', 'e'], 'の': ['c', 'o'],
    'は': ['c', 'a'], 'ひ': ['c', 'i'], 'ふ': ['fv', 'u'], 'へ': ['c', 'e'], 'ほ': ['c', 'o'],
    'ば': ['mbp', 'a'], 'び': ['mbp', 'i'], 'ぶ': ['mbp', 'u'], 'べ': ['mbp', 'e'], 'ぼ': ['mbp', 'o'],
    'ぱ': ['mbp', 'a'], 'ぴ': ['mbp', 'i'], 'ぷ': ['mbp', 'u'], 'ぺ': ['mbp', 'e'], 'ぽ': ['mbp', 'o'],
    'ま': ['mbp', 'a'], 'み': ['mbp', 'i'], 'む': ['mbp', 'u'], 'め': ['mbp', 'e'], 'も': ['mbp', 'o'],
    'や': ['c', 'a'], 'ゆ': ['c', 'u'], 'よ': ['c', 'o'],
    'ら': ['c', 'a'], 'り': ['c', 'i'], 'る': ['c', 'u'], 'れ': ['c', 'e'], 'ろ': ['c', 'o'],
    'わ': ['c', 'a'], 'ゐ': ['c', 'i'], 'ゑ': ['c', 'e'], 'を': ['c', 'o'],
    'ゔ': ['fv', 'u']
  };
  const JA_YOON = { 'ゃ': 'a', 'ゅ': 'u', 'ょ': 'o', 'ぁ': 'a', 'ぃ': 'i', 'ぅ': 'u', 'ぇ': 'e', 'ぉ': 'o' };
  const JA_DIGITS = ['ぜろ', 'いち', 'に', 'さん', 'よん', 'ご', 'ろく', 'なな', 'はち', 'きゅう'];

  function toKanaStream(text) {
    const raw = String(text || '');
    const lower = raw.toLowerCase();
    const out = [];
    for (let i = 0; i < raw.length; ) {
      let matched = false;
      for (const [src, kana] of JA_READINGS) {
        if (lower.startsWith(src, i)) {
          // Require ASCII word boundaries for short ASCII entries like 'sum' or 'api'.
          const ascii = /^[a-z]+$/.test(src);
          const prevOk = !ascii || i === 0 || !/[a-z0-9]/i.test(raw[i - 1]);
          const nextOk = !ascii || i + src.length >= raw.length || !/[a-z0-9]/i.test(raw[i + src.length]);
          if (prevOk && nextOk) {
            for (const ch of kana) out.push([ch, i]);
            i += src.length;
            matched = true;
            break;
          }
        }
      }
      if (matched) continue;
      const ch = raw[i];
      const code = ch.charCodeAt(0);
      // Katakana -> Hiragana (ァ..ヶ)
      if (code >= 0x30a1 && code <= 0x30f6) {
        out.push([String.fromCharCode(code - 0x60), i++]);
      } else if (ch >= '0' && ch <= '9') {
        let j = i;
        while (j < raw.length && raw[j] >= '0' && raw[j] <= '9') j++;
        const n = Number(raw.slice(i, j));
        let reading = '';
        if (n >= 10 && n <= 99) {
          const tens = Math.floor(n / 10), ones = n % 10;
          reading = (tens > 1 ? JA_DIGITS[tens] : '') + 'じゅう' + (ones ? JA_DIGITS[ones] : '');
        } else {
          for (let k = i; k < j; k++) reading += JA_DIGITS[Number(raw[k])];
        }
        for (const c of reading) out.push([c, i]);
        i = j;
      } else if (/[a-z]/i.test(ch)) {
        const l = ch.toLowerCase();
        if (l === 'i' && (i === 0 || !/[a-z]/i.test(raw[i - 1])) && (i + 1 >= raw.length || !/[a-z]/i.test(raw[i + 1]))) {
          out.push(['あ', i], ['い', i]);
        } else if ('aeiou'.includes(l)) {
          out.push([{ a: 'あ', e: 'え', i: 'い', o: 'お', u: 'う' }[l], i]);
        } else if ('mbp'.includes(l)) {
          out.push(['M', i]);
        } else if ('fv'.includes(l)) {
          out.push(['F', i]);
        } else {
          out.push(['C', i]);
        }
        i++;
      } else {
        out.push([ch, i++]);
      }
    }
    return out;
  }

  function japanesePhonemes(text) {
    const stream = toKanaStream(text);
    const tokens = [];
    let lastVowel = '';
    const pushPause = (v, w, charIndex) => {
      const prev = tokens[tokens.length - 1];
      if (!prev) return;
      if (prev.v === 'p1' || prev.v === 'p2') {
        if (v === 'p2') { prev.v = 'p2'; prev.w = Math.max(prev.w, w); }
        return;
      }
      tokens.push({ v, w, charIndex });
      lastVowel = '';
    };
    for (let i = 0; i < stream.length; i++) {
      const [ch, charIndex] = stream[i];
      if (ch === 'ー' || ch === '〜' || ch === '~') {
        if (lastVowel && tokens.length && tokens[tokens.length - 1].v === lastVowel) {
          tokens[tokens.length - 1].w += .82;
        }
        continue;
      }
      if (ch === 'っ') {
        tokens.push({ v: 'q', w: .62, charIndex });
        lastVowel = '';
        continue;
      }
      if (ch === 'ん') {
        const nextCh = i + 1 < stream.length ? stream[i + 1][0] : '';
        const nextPair = JA_KANA[nextCh];
        const bilabial = (nextPair && nextPair[0] === 'mbp') || nextCh === 'M';
        tokens.push({ v: bilabial ? 'mbp' : 'n', w: bilabial ? .68 : .64, charIndex });
        lastVowel = '';
        continue;
      }
      if (ch === 'M' || ch === 'F' || ch === 'C') {
        const v = ch === 'M' ? 'mbp' : ch === 'F' ? 'fv' : 'c';
        if (!tokens.length || tokens[tokens.length - 1].v !== v) {
          tokens.push({ v, w: v === 'mbp' ? .42 : v === 'fv' ? .36 : .2, charIndex });
        }
        continue;
      }
      if (JA_KANA[ch]) {
        let [cons, vowel] = JA_KANA[ch];
        if (i + 1 < stream.length && JA_YOON[stream[i + 1][0]]) {
          vowel = JA_YOON[stream[i + 1][0]];
          i++;
        }
        if (cons) {
          const prev = tokens[tokens.length - 1];
          // Avoid double-closing when an assimilated 'ん' already emitted mbp.
          if (!(cons === 'mbp' && prev && prev.v === 'mbp')) {
            tokens.push({ v: cons, w: cons === 'mbp' ? .44 : cons === 'fv' ? .36 : .22, charIndex });
          }
        }
        tokens.push({ v: vowel, w: 1, charIndex });
        lastVowel = vowel;
        continue;
      }
      if ('。！？!?…—―\n'.includes(ch)) {
        pushPause('p2', 2.3, charIndex);
        continue;
      }
      if ('、，,　 ・:：;；()（）「」『』'.includes(ch)) {
        pushPause('p1', 1.3, charIndex);
        continue;
      }
      // Fallback for unmapped CJK characters so mixed Chinese/Japanese lines stay articulated.
      const code = ch.charCodeAt(0);
      if (code >= 0x4e00 && code <= 0x9fff) {
        const vowels = ['a', 'e', 'i', 'o', 'u'];
        const vowel = vowels[code % 5];
        tokens.push({ v: code % 7 === 0 ? 'mbp' : 'c', w: code % 7 === 0 ? .42 : .22, charIndex });
        tokens.push({ v: vowel, w: 1, charIndex });
        lastVowel = vowel;
      }
    }
    while (tokens.length && (tokens[tokens.length - 1].v === 'p1' || tokens[tokens.length - 1].v === 'p2')) {
      tokens.pop();
    }
    return tokens;
  }

  // Viseme calibration: [jaw, form, rounded, closure].
  // Claude's open mouth mesh fades in between .03 and .14 and shows clean oval
  // rounding at form <= -.80; keep vowels clear of the thin dark-slit band.
  function visemeTarget(v, kurisu) {
    switch (v) {
      case 'a':   return [kurisu ? .78 : .82,  kurisu ? .18 : .28, false, false];
      case 'i':   return [kurisu ? .26 : .32,  kurisu ? .82 : .84, false, false];
      case 'u':   return [kurisu ? .28 : .38,  kurisu ? -.86 : -.85, true,  false];
      case 'e':   return [kurisu ? .52 : .56,  kurisu ? .54 : .62, false, false];
      case 'o':   return [kurisu ? .64 : .66,  kurisu ? -.70 : -.84, true,  false];
      case 'mbp': return [0, -.05, false, true];
      case 'fv':  return [kurisu ? .06 : .15, -.50, true, false];
      case 'n':   return [.02, .04, false, true];
      case 'q':   return [0, 0, false, true];
      case 'c':   return [.16, .08, false, false];
      default:    return [0, .14, false, true];
    }
  }

  const timelineCache = new WeakMap();

  function detectVoicedIslands(levels, hz = 40) {
    let peak = 0;
    for (let i = 0; i < levels.length; i++) if (levels[i] > peak) peak = levels[i];
    const floor = Math.max(140, peak * .045);
    const active = levels.map(v => v >= floor);
    // Bridge brief intra-word dips (<= 75 ms, i.e. 3 frames at 40 Hz).
    const bridge = Math.max(1, Math.round(hz * .075));
    for (let i = 0; i < active.length; ) {
      if (active[i]) { i++; continue; }
      let j = i;
      while (j < active.length && !active[j]) j++;
      if (i > 0 && j < active.length && (j - i) <= bridge) {
        for (let k = i; k < j; k++) active[k] = true;
      }
      i = j;
    }
    const islands = [];
    for (let i = 0; i < active.length; ) {
      if (!active[i]) { i++; continue; }
      let j = i;
      while (j < active.length && active[j]) j++;
      if (j - i >= 2) islands.push([i / hz, j / hz]);
      i = j;
    }
    return { islands, peak, floor };
  }

  function layoutClause(tokens, tStart, tEnd) {
    if (!tokens.length || tEnd <= tStart) return [];
    const span = tEnd - tStart;
    // Give bilabial/sokuon closures enough width to visibly close, then distribute vowels.
    let closureSum = 0, otherWeight = 0;
    const rawDur = tokens.map(tok => {
      if (tok.v === 'mbp' || tok.v === 'q') {
        const d = clamp(span * (tok.w / 10), .044, .088);
        closureSum += d;
        return d;
      }
      otherWeight += tok.w;
      return -1;
    });
    const maxClosureBudget = span * .38;
    const closureScale = closureSum > maxClosureBudget && closureSum > 0 ? maxClosureBudget / closureSum : 1;
    const remain = Math.max(0, span - closureSum * closureScale);
    const segs = [];
    let cursor = tStart;
    for (let i = 0; i < tokens.length; i++) {
      const tok = tokens[i];
      const dur = rawDur[i] >= 0 ? rawDur[i] * closureScale
        : (otherWeight > 0 ? remain * (tok.w / otherWeight) : 0);
      const t0 = cursor;
      const t1 = i === tokens.length - 1 ? tEnd : Math.min(tEnd, cursor + dur);
      segs.push({ t0, t1, v: tok.v, charIndex: tok.charIndex });
      cursor = t1;
    }
    return segs;
  }

  function buildMouthTimeline(track) {
    if (!track || typeof track !== 'object') return null;
    const cached = timelineCache.get(track);
    if (cached) return cached;
    const hz = Number(track.hz) > 0 ? Number(track.hz) : 40;
    const levels = Array.isArray(track.levels) && track.levels.length ? track.levels : null;
    const cues = Array.isArray(track.cues) && track.cues.length ? track.cues : null;
    let built = null;

    if (cues) {
      const segments = [];
      let end = 0;
      for (const c of cues) {
        if (!c || !Number.isFinite(c.t)) continue;
        const t0 = Math.max(0, Number(c.t));
        const d = Math.max(.025, Number(c.d) || .07);
        const t1 = t0 + d;
        segments.push({ t0, t1, v: String(c.v || 'sil'), charIndex: Number.isFinite(c.charIndex) ? c.charIndex : -1 });
        if (t1 > end) end = t1;
      }
      if (segments.length) {
        segments.sort((a, b) => a.t0 - b.t0);
        built = { mode: 'cues', segments, duration: end, levels, hz };
      }
    }

    if (!built && track.text) {
      const tokens = japanesePhonemes(track.text);
      if (tokens.length) {
        if (levels) {
          const { islands } = detectVoicedIslands(levels, hz);
          const clauses = [];
          let cur = [];
          for (const tok of tokens) {
            if (tok.v === 'p1' || tok.v === 'p2') {
              if (cur.length) { clauses.push(cur); cur = []; }
            } else cur.push(tok);
          }
          if (cur.length) clauses.push(cur);
          const segments = [];
          if (islands.length && clauses.length === islands.length) {
            for (let k = 0; k < clauses.length; k++) {
              segments.push(...layoutClause(clauses[k], islands[k][0], islands[k][1]));
            }
          } else if (islands.length) {
            const flat = clauses.flat();
            const totalW = flat.reduce((s, tok) => s + tok.w, 0);
            const totalVoiced = islands.reduce((s, [a, b]) => s + (b - a), 0);
            let idx = 0, usedW = 0, usedT = 0;
            for (let k = 0; k < islands.length && idx < flat.length; k++) {
              const [a, b] = islands[k];
              const dur = b - a;
              usedT += dur;
              const targetW = k === islands.length - 1 ? totalW : totalW * (usedT / Math.max(1e-4, totalVoiced));
              const slice = [];
              while (idx < flat.length && (slice.length === 0 || usedW + flat[idx].w * .5 <= targetW)) {
                slice.push(flat[idx]);
                usedW += flat[idx].w;
                idx++;
                if (k < islands.length - 1 && usedW >= targetW) break;
              }
              segments.push(...layoutClause(slice, a, b));
            }
          }
          built = { mode: 'aligned', segments, duration: levels.length / hz, levels, hz };
        } else {
          const rate = clamp(Number(track.rate) || 1, .5, 2);
          const mora = .132 / rate;
          const segments = [];
          let cursor = .02;
          for (const tok of tokens) {
            let dur;
            if (tok.v === 'mbp') dur = .056 / rate;
            else if (tok.v === 'q') dur = .078 / rate;
            else if (tok.v === 'fv') dur = .048 / rate;
            else if (tok.v === 'c') dur = .03 / rate;
            else if (tok.v === 'p1') dur = .2 / rate;
            else if (tok.v === 'p2') dur = .34 / rate;
            else dur = tok.w * mora;
            const t0 = cursor, t1 = cursor + dur;
            if (tok.v !== 'p1' && tok.v !== 'p2') {
              segments.push({ t0, t1, v: tok.v, charIndex: tok.charIndex });
            }
            cursor = t1;
          }
          built = { mode: 'text', segments, duration: cursor, levels: null, hz };
        }
      }
    }

    if (!built && levels) {
      built = { mode: 'levels', segments: [], duration: levels.length / hz, levels, hz };
    }
    if (built) timelineCache.set(track, built);
    return built;
  }

  function findSegment(segments, time) {
    let lo = 0, hi = segments.length - 1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const seg = segments[mid];
      if (time < seg.t0) hi = mid - 1;
      else if (time >= seg.t1) lo = mid + 1;
      else return mid;
    }
    return -1;
  }

  function sampleLevels(levels, hz, time) {
    const i = Math.floor(time * hz);
    if (i < 0 || i >= levels.length) return 0;
    const amp = .24 * (levels[i - 1] || 0) + .5 * levels[i] + .26 * (levels[i + 1] || 0);
    return clamp((amp - 150) / 4700, 0, 1);
  }

  // The painted lip seam fades into the open-mouth mesh between .03 and
  // .14. Move through that band on closures instead of holding a dark slit.
  function speechMouth(t, track, kurisu) {
    const timeline = buildMouthTimeline(track);
    if (!timeline) {
      const [open, form] = articulation(t);
      const next = articulation(t + .055)[1];
      return [kurisu ? open : .84 * open, .68 * form + .32 * next, false, open < .04];
    }
    const rawTime = track.startedMs ? (Date.now() - track.startedMs) / 1000 : t;
    let time = rawTime;
    if (timeline.mode === 'text' && track.anchor && Number.isFinite(track.anchor.charIndex) && Number.isFinite(track.anchor.elapsedMs)) {
      const anchored = timeline.segments.find(seg => seg.charIndex >= track.anchor.charIndex);
      if (anchored) time = Math.max(0, anchored.t0 + (rawTime - track.anchor.elapsedMs / 1000));
    }
    if (timeline.mode === 'levels') {
      const [_, form] = articulation(t);
      const i = Math.floor(time * timeline.hz);
      if (i < 0 || i >= timeline.levels.length) return [0, .14, false, true];
      const strength = sampleLevels(timeline.levels, timeline.hz, time);
      const jaw = strength > .015 ? .12 + .56 * Math.sqrt(strength) : 0;
      return [jaw, .14 + (.45 * form - .14) * smooth(jaw / .42), false, jaw < .04];
    }
    if (time < 0 || time > timeline.duration + .06) return [0, .12, false, true];
    const segs = timeline.segments;
    const idx = findSegment(segs, time);
    const lookIdx = findSegment(segs, time + .038);
    if (idx < 0) {
      // In a pause or silence gap: lips close cleanly while gently anticipating an imminent vowel.
      if (lookIdx >= 0 && segs[lookIdx].t0 - time <= .038) {
        const nextT = visemeTarget(segs[lookIdx].v, kurisu);
        return [0, .42 * nextT[1], nextT[2], true];
      }
      return [0, .12, false, true];
    }
    const seg = segs[idx];
    const [baseJaw, baseForm, rounded, closure] = visemeTarget(seg.v, kurisu);
    const span = Math.max(.015, seg.t1 - seg.t0);
    const u = clamp((time - seg.t0) / span, 0, 1);
    const nextSeg = idx + 1 < segs.length && segs[idx + 1].t0 - seg.t1 < .08 ? segs[idx + 1] : null;
    const lookTarget = lookIdx >= 0 && lookIdx !== idx ? visemeTarget(segs[lookIdx].v, kurisu)
      : nextSeg ? visemeTarget(nextSeg.v, kurisu) : null;

    if (closure) {
      // Bilabial / sokuon closure: press lips cleanly shut while subtly pre-shaping corners for the release vowel.
      const preForm = lookTarget && !lookTarget[3] ? .28 * lookTarget[1] : baseForm;
      return [0, preForm, false, true];
    }
    if (seg.v === 'c') {
      const nextForm = lookTarget ? lookTarget[1] : baseForm;
      const nextRounded = lookTarget ? lookTarget[2] : false;
      const dip = timeline.levels ? sampleLevels(timeline.levels, timeline.hz, time) : .6;
      const jaw = dip > .015 ? baseJaw * (.65 + .35 * Math.sqrt(dip)) : 0;
      return [jaw, .35 * baseForm + .65 * nextForm, nextRounded, jaw < .04];
    }
    // Vowel / labiodental shaping: smooth attack and gentle release, modulated by real audio energy when present.
    const attack = smooth(u / .28);
    const release = nextSeg && (nextSeg.v === 'mbp' || nextSeg.v === 'q')
      ? 1 - .55 * smooth((u - .72) / .28)
      : 1 - .22 * smooth((u - .78) / .22);
    let jaw = baseJaw * (.34 + .66 * attack) * release;
    if (timeline.levels) {
      const strength = sampleLevels(timeline.levels, timeline.hz, time);
      if (strength < .012) return [0, .14, false, true];
      jaw *= .58 + .48 * Math.sqrt(strength);
    }
    // Avoid lingering inside Claude's .03..14 lip-seam fade band during voiced vowels.
    if (!kurisu && jaw > .03 && jaw < .14) jaw = jaw >= .085 ? .15 : 0;
    jaw = clamp(jaw, 0, kurisu ? .88 : .88);
    // Anticipatory co-articulation on MouthForm so lips begin rounding/spreading ~38 ms ahead.
    const coForm = lookTarget && !lookTarget[3] && lookIdx !== idx ? (.72 * baseForm + .28 * lookTarget[1]) : baseForm;
    return [jaw, clamp(coForm, -.85, .85), rounded, jaw < .04];
  }

  // Jaw, lip spread, smiling eyes, cheek, brow height, brow angle, asymmetry.
  const expressions = {
    wave: [.32, .85, .55, .45, .42, .13, .05],
    waveBoth: [.44, .85, .76, .55, .48, .12, .02],
    heart: [.04, .73, .49, .58, .18, .27, 0],
    pray: [.03, .68, .78, .5, .2, .3, 0],
    cheer: [.66, .85, .88, .62, .52, .1, .03],
    giggle: [.28, .82, .96, .8, .26, .22, -.05],
    peek: [.18, .24, .22, .24, .58, .22, -.16],
    sigh: [.2, -.24, .46, .18, .08, .36, 0],
    joy: [.57, .85, .95, .63, .39, .14, .04],
    shy: [.04, .38, .44, .88, .14, .55, -.06],
    welcome: [.72, .85, .64, .52, .52, .12, .05],
    offer: [.39, .74, .44, .32, .36, .14, .15],
    curtsy: [.04, .57, .82, .3, .12, .22, 0],
    settle: [.08, .62, .46, .39, .16, .18, -.06],
    wink: [.36, .84, .72, .84, .27, .16, .39],
    tilt: [.13, .45, .3, .2, .47, .24, -.18],
    think: [.055, -.33, .03, .04, .19, .39, .16],
    nod: [.12, .52, .36, .17, .24, .08, .04],
    shake: [.07, -.22, .08, .09, .12, .33, -.1],
    stretch: [.31, .49, .68, .19, .36, .12, 0],
    focus: [0, .05, .03, 0, -.12, -.18, 0]
  };

  // Relaxed model landmarks in PSD units, plus the shoulder and armWarp
  // calibration from KurisuRig. A different rig can override these in settings.heart.
  const kurisuHeart = {
    shoulder: [621, 847], elbow: [590, 1260], wristPivot: [549, 1660],
    target: [201, 358], shoulderSweep: 65, bend: 71, reachBend: 75,
    depth: 49, foldDepth: 39, minAngle: 62, reach: .71, wrist: -.94
  };

  // Local x points towards the sternum and y down. The positive acos branch
  // selects the elbow outside the torso. Both links rotate around their own pivots.
  function solveChest(settings) {
    const rig = { ...kurisuHeart, ...settings };
    const { shoulder: [sx, sy], elbow: [ex, ey], wristPivot: [wx, wy], target: [x, y] } = rig;
    const upperLength = Math.hypot(ex - sx, ey - sy);
    const lowerLength = Math.hypot(wx - ex, wy - ey);
    const radians = Math.PI / 180;
    const upperRest = Math.atan2(sx - ex, ey - sy) / radians;
    const lowerRest = Math.atan2(ex - wx, wy - ey) / radians;
    const degrees = rig.bend + rig.reachBend * rig.reach;
    // Forearm projection depends on flexion in the native mesh. Iterate the
    // cosine rule with that same shortening before mapping to the signed keys.
    let flex = 1, swing;
    for (let i = 0; i < 4; i++) {
      const lower = lowerLength - rig.reach * (rig.depth + rig.foldDepth * rig.reach * flex);
      const distance = clamp(Math.hypot(x, y), Math.abs(upperLength - lower), upperLength + lower);
      const angle = Math.max(rig.minAngle, Math.acos(clamp(
        (upperLength ** 2 + lower ** 2 - distance ** 2) / (2 * upperLength * lower))) / radians);
      const offset = Math.atan2(lower * Math.sin(angle * radians), upperLength - lower * Math.cos(angle * radians));
      swing = (offset - Math.atan2(x, y)) / radians - upperRest;
      flex = clamp((180 - angle + lowerRest - upperRest) / degrees, 0, 1);
    }
    return { ...rig, upper: clamp(swing / rig.shoulderSweep, 0, 1), flex };
  }

  // Each joint holds its own velocity. A new request retargets the current pose,
  // including a hand still catching up with a change of direction at the elbow.
  function armChain(put, side, rich, kurisu, heartRig) {
    const sign = side === 'R' ? 1 : -1;
    const joints = new Map();
    let turningIn = false;

    function joint(name, target, rate, damping, dt, still, neutral = 0, snap = false) {
      // Avoid storing excess spring travel behind a saturated output.
      const low = name === 'Rest' || name === 'HandOpen' ? 0 : -1;
      target = clamp(target, low, 1);
      if (!joints.has(name)) joints.set(name, { x: snap ? target : neutral, v: 0 });
      const z = joints.get(name);
      if (snap) {
        z.x = target;
        z.v = 0;
      } else if (still) {
        z.x = neutral;
        z.v = 0;
      } else {
        // Integrate in small steps so a slow render frame cannot throw the wrist.
        const n = Math.max(1, Math.ceil(dt * 120));
        const h = dt / n;
        for (let i = 0; i < n; i++) {
          z.v += h * (rate * rate * (target - z.x) - 2 * damping * rate * z.v);
          z.x += h * z.v;
          if (z.x < low || z.x > 1) {
            z.x = clamp(z.x, low, 1);
            z.v = 0;
          }
        }
      }
      return z;
    }

    return function update(dt, still, action, t, time, breath, body, roll, level, gather = 0, prepose = false) {
      const lead = action === 'offer' + side;
      const lag = side === 'R' ? 0 : 0.115;
      const phase = 1.27 * time + sign * 0.68;
      const gesture = (a, b, c, d) => envelope(t - lag, a, b, c, d);
      // Only explicit arm gestures lift a hand. Keep the elbows down when
      // following the cursor, talking or thinking, including the first frame.
      const open = action === 'welcome' ? gesture(0.08, 0.76, 1.06, 2.12) : 0;
      const bow = action === 'curtsy' ? gesture(0.04, 0.64, 1.08, 2.08) : 0;
      const offer = lead ? envelope(t, 0.05, 0.7, 1, 2.05) : 0;
      const returning = lead ? envelope(t, 0.92, 1.28, 1.37, 1.87) : 0;
      // RefineRig's upper-arm key at 1 is reserved for the high wave.
      // Right-arm wave/heart and dual-arm waveBoth/pray/cheer/giggle/peek/sigh use
      // staggered shoulder -> upper -> elbow -> wrist -> hand envelopes and follow-through.
      const isWave = rich && (action === 'waveBoth' || (side === 'R' && action === 'wave'));
      const tW = action === 'waveBoth' && side === 'L' ? t - .11 : t;
      const isHeart = rich && side === 'R' && action === 'heart';
      const chest = isHeart && heartRig;
      const isPray = rich && action === 'pray';
      const tP = isPray && side === 'L' ? t - .07 : t;
      const isCheer = rich && action === 'cheer';
      const tC = isCheer && side === 'L' ? t - .08 : t;
      const isGiggle = rich && side === 'R' && action === 'giggle';
      const chestPray = isPray && side === 'R' && heartRig;
      const chestGiggle = isGiggle && heartRig;
      const chestPose = chest || chestPray || chestGiggle;
      const isPeek = rich && side === 'R' && action === 'peek';
      const isSigh = rich && action === 'sigh';

      const waveSh = isWave ? envelope(tW, 0, .46, 1.82, 2.44) : 0;
      // Tuck the elbow during the outward sweep. Only open the upper
      // arm once the palm is rising; reverse this order on the way down.
      const waveUp = !isWave ? 0 : kurisu ? envelope(tW, .24, .68, 1.68, 2.16)
        : envelope(tW, .04, .52, 1.78, 2.42);
      const waveEl = !isWave ? 0 : kurisu ? envelope(tW, .04, .63, 1.79, 2.53)
        : envelope(tW, .1, .58, 1.78, 2.44);
      const waveWr = isWave ? envelope(tW, .16, .64, 1.8, 2.48) : 0;
      const waveHd = isWave ? envelope(tW, .14, .58, 1.78, 2.44) : 0;
      const waveSwing = isWave ? envelope(tW, .46, .78, 1.62, 1.98) : 0;
      const waveLift = isWave ? envelope(tW, .04, .22, .34, .56) : 0;
      const waveDrop = isWave ? envelope(tW, 1.82, 2.06, 2.18, 2.52) : 0;
      const waveOsc = (kurisu ? 7.8 : 9.2) * (tW - .58) + (action === 'waveBoth' && side === 'L' ? .45 : 0);
      const wave = Math.max(waveSh, waveUp, waveEl);

      const heartSh = isHeart ? envelope(t, 0, .56, 1.56, 2.38) : 0;
      const heartRe = isHeart ? envelope(t, .02, .58, 1.54, 2.38) : 0;
      const heartUp = isHeart ? envelope(t, .06, .64, 1.5, 2.34) : 0;
      const heartEl = isHeart ? (chest ? envelope(t, .07, .73, 1.46, 2.31) : envelope(t, .1, .68, 1.46, 2.28)) : 0;
      const heartWr = isHeart ? (chest ? envelope(t, .22, .79, 1.46, 2.16) : envelope(t, .16, .74, 1.42, 2.2)) : 0;
      const heartHd = isHeart ? envelope(t, .18, .72, 1.42, 2.2) : 0;
      const heartOpen = isHeart ? (chest ? envelope(t, .18, .78, 1.42, 2.23) : envelope(t, .2, .54, 1.62, 2.02)) : 0;
      const heartHold = isHeart ? envelope(t, .62, .84, 1.38, 1.62) : 0;
      const heartPress = isHeart ? envelope(t, .7, .96, 1.18, 1.46) : 0;
      const heartArcIn = isHeart ? envelope(t, 0, .16, .24, .46) : 0;
      const heartArcOut = isHeart ? envelope(t, 1.66, 1.92, 2.04, 2.4) : 0;
      const heart = Math.max(heartSh, heartUp, heartEl);

      const praySh = isPray ? envelope(tP, 0, .58, 1.6, 2.42) : 0;
      const prayRe = isPray ? envelope(tP, .02, .6, 1.58, 2.42) : 0;
      const prayUp = isPray ? envelope(tP, .07, .66, 1.52, 2.36) : 0;
      const prayEl = isPray ? envelope(tP, .11, .7, 1.48, 2.3) : 0;
      const prayWr = isPray ? envelope(tP, .16, .74, 1.44, 2.22) : 0;
      const prayOpen = isPray && side === 'R'
        ? (chestPray ? envelope(tP, .18, .78, 1.46, 2.26) : envelope(tP, .22, .56, 1.64, 2.06)) : 0;
      const prayHold = isPray ? envelope(tP, .64, .88, 1.42, 1.66) : 0;
      const prayArcIn = isPray ? envelope(tP, 0, .16, .24, .46) : 0;
      const prayArcOut = isPray ? envelope(tP, 1.68, 1.94, 2.06, 2.42) : 0;
      const pray = Math.max(praySh, prayUp, prayEl);

      const cheerSh = isCheer ? envelope(tC, 0, .42, 1.66, 2.32) : 0;
      const cheerUp = isCheer ? envelope(tC, .04, .48, 1.62, 2.3) : 0;
      const cheerEl = isCheer ? envelope(tC, .08, .52, 1.6, 2.32) : 0;
      const cheerPump = isCheer ? envelope(tC, .34, .58, 1.5, 1.88) * (.5 - .5 * Math.cos(10.8 * (tC - .42))) : 0;
      const cheer = Math.max(cheerSh, cheerUp, cheerEl);

      const giggleEl = isGiggle ? (chestGiggle ? envelope(t, .06, .68, 1.48, 2.28) : envelope(t, .06, .54, 1.5, 2.28)) : 0;
      const giggleRe = isGiggle ? envelope(t, .02, .56, 1.54, 2.34) : 0;
      const giggleOpen = isGiggle
        ? (chestGiggle ? envelope(t, .16, .74, 1.44, 2.22) : envelope(t, .16, .46, 1.56, 1.98)) : 0;
      const giggleBob = isGiggle ? envelope(t, .42, .62, 1.44, 1.82) * Math.sin(14.5 * (t - .42)) : 0;

      const peekArm = isPeek ? envelope(t, .08, .6, 1.46, 2.24) : 0;
      const sighIn = isSigh ? envelope(t, 0, .62, .72, 1.15) : 0;
      const sighOut = isSigh ? envelope(t, .82, 1.32, 1.72, 2.42) : 0;

      const chestEl = Math.max(heartEl, prayEl, giggleEl);
      const breathePulse = breath - .5;
      // The forearm nearest the viewer crosses last and releases first.
      const g = kurisu ? clamp((gather - (side === 'R' ? .15 : 0)) / .85, 0, 1)
        : rich ? clamp(gather, 0, 1) : 0;
      if (kurisu && (prepose || g > .37)) turningIn = true;
      const idle = Math.max(0, 1 - (kurisu ? Math.max(open, offer) : 0) - wave - heart - pray - cheer - giggleEl - .6 * peekArm - .65 * g);
      const tuck = action === 'shy' ? envelope(t, 0, .55, 1.4, 2.35) : 0;
      const weight = clamp(sign * (body * 0.039 - roll * 0.014), -0.26, 0.26);
      const drift = (kurisu ? .42 : 1) * (0.025 * Math.sin(phase) + 0.016 * Math.sin(0.61 * time - sign));
      const lift = (rich ? .5 * open + .38 * offer + .1 * bow
        + .7 * waveSh + (kurisu ? .008 : .05) * waveSwing * Math.sin(waveOsc)
        + .92 * heartSh + .035 * heartPress + .08 * heartHold * breathePulse
        + .88 * praySh + .07 * prayHold * breathePulse
        + .76 * cheerSh + .14 * cheerPump
        + .9 * giggleEl + .08 * giggleBob
        + .3 * peekArm + .26 * sighIn - .24 * sighOut - .12 * tuck :
        0.54 * open + 0.44 * offer + 0.14 * bow) + (kurisu ? .12 : .24) * g;
      const shoulder = joint('Clavicle', lift + idle * level * (0.12 * (breath - 0.5) + weight * 0.34 + drift),
        13.5, 0.90, dt, still, 0, prepose);
      const extension = (rich ? (kurisu ? .24 : .76) * open + (kurisu ? .23 : .48) * offer + (kurisu ? .13 : .17) * bow
        + (kurisu ? .29 : .54) * waveUp + (kurisu ? .003 : .028) * waveSwing * Math.sin(waveOsc + .35)
        + (chest ? chest.upper : -.98) * heartUp + (chest ? .045 : .16) * heartArcIn + (chest ? .018 : .14) * heartArcOut + (chest ? .005 : .035) * heartHold * breathePulse
        + (chestPray ? chestPray.upper : kurisu && heartRig ? heartRig.upper * .68 : -.94) * prayUp + (kurisu ? .04 : .15) * prayArcIn + (kurisu ? .02 : .13) * prayArcOut + (kurisu ? .008 : .03) * prayHold * breathePulse
        + (kurisu ? .36 : .72) * cheerUp + (kurisu ? .05 : .12) * cheerPump
        + (chestGiggle ? chestGiggle.upper * .98 : -.95) * giggleEl + (kurisu ? .018 : .04) * giggleBob
        + (kurisu ? .03 : .26) * peekArm - .055 * tuck :
        0.48 * open + 0.32 * offer + 0.33 * bow) - .56 * g;
      const upper = joint('UpperArm', extension + idle * (0.14 * shoulder.x + level * (drift - weight * 0.1)),
        rich ? 15 : 11.2, 0.93, dt, still, 0, prepose);
      const flex = (rich ? (kurisu ? .62 : .53) * open + (kurisu ? .64 : .9) * offer - .1 * returning + (kurisu ? .18 : .08) * bow
        + (kurisu ? .89 : .91) * waveEl + (kurisu ? .104 : .085) * waveSwing * Math.sin(waveOsc)
        - (chest ? chest.flex : .98) * heartEl + (chest ? 0 : .1) * heartArcIn + (chest ? .012 : .035) * heartHold * breathePulse
        - (chestPray ? chestPray.flex : kurisu ? .74 : .94) * prayEl + (kurisu ? 0 : .1) * prayArcIn + (kurisu ? .012 : .03) * prayHold * breathePulse
        + (kurisu ? .92 : .84) * cheerEl + (kurisu ? .06 : .14) * cheerPump
        - (chestGiggle ? chestGiggle.flex : .96) * giggleEl + (kurisu ? .018 : .04) * giggleBob
        + (kurisu ? .08 : .44) * peekArm :
        0.41 * open + 0.61 * offer - 0.22 * returning - 0.15 * bow) - (kurisu ? (side === 'L' ? .99 : 1) : .74) * g;
      const bendTarget = flex + idle * (level * (0.11 * weight -
        (kurisu ? .015 : .039) * Math.cos(phase - 0.24)) - 0.044 * upper.v);
      // Constrain the target, so an interrupted wave can still ease through neutral.
      const elbow = joint('Elbow', chestPose ? Math.min(0, bendTarget) : bendTarget,
        rich ? 14 : 9.8, 0.85, dt, still, 0, prepose);
      // Reduce outward reach while the elbow is still trailing.
      const reachScale = rich && !chestPose ? 1 - .55 * smooth(upper.x / .45) * (1 - smooth(elbow.x / .8)) : 1;
      const depth = joint('Reach', reachScale * (rich ? (kurisu ? .38 : .09) * open + .96 * offer + .14 * bow
        + .12 * waveUp + .07 * waveLift + .06 * waveDrop + (kurisu ? .006 : .04) * waveSwing * Math.cos(waveOsc)
        + (chest ? chest.reach : .94) * heartRe + (chest ? .012 : .035) * heartPress + (chest ? .012 : .055) * heartHold * breathePulse
        + (chestPray ? chestPray.reach : kurisu ? .46 : .95) * prayRe + (kurisu ? .012 : .05) * prayHold * breathePulse
        + (kurisu ? .18 : .34) * cheerUp + (kurisu ? .04 : .08) * cheerPump
        + (chestGiggle ? chestGiggle.reach : .96) * giggleRe + (kurisu ? .08 : .56) * peekArm :
        0.47 * open + 0.69 * offer + 0.21 * bow) + (kurisu ? (side === 'L' ? .51 : .59) : .48) * g, rich ? 14 : 10.8, 0.91, dt, still, 0, prepose);
      const softWrist = isHeart || isPray || isGiggle;
      const wrist = joint('Wrist', (rich ? (kurisu ? .16 : .84) * open + (kurisu ? .27 : .92) * offer - (kurisu ? .12 : .22) * bow - .16 * returning
        + idle * (.035 * level * Math.sin(phase) - .065 * elbow.v)
        + (kurisu ? -.14 : .42) * waveWr + (kurisu ? .435 : .54) * waveSwing * Math.sin(waveOsc - .85) - .28 * waveLift + .2 * waveDrop
        + (chest ? chest.wrist : -.2) * heartWr - .04 * heartPress + (chest ? .1 : .22) * heartArcIn - (chest ? .06 : .16) * heartArcOut - .045 * heartHold * breathePulse
        + (chestPray ? chestPray.wrist * .92 : kurisu ? -.48 : -.22) * prayWr + (kurisu ? .08 : .2) * prayArcIn - (kurisu ? .05 : .15) * prayArcOut - .04 * prayHold * breathePulse
        + (kurisu ? -.08 : .58) * cheerEl + (kurisu ? .16 : .24) * cheerPump
        + (chestGiggle ? chestGiggle.wrist * .92 : -.14) * giggleEl + .08 * giggleBob + (kurisu ? .06 : .42) * peekArm :
        -0.24 * upper.x - 0.38 * elbow.x - 0.086 * elbow.v +
        0.36 * offer - 0.23 * returning + 0.09 * bow + level * 0.072 * Math.sin(phase - 0.52)) + (kurisu ? -.19 : -.22) * g,
        kurisu ? 19 : softWrist ? 18 : (rich ? 25 : 10.5), softWrist ? 0.88 : 0.80, dt, still, 0, prepose);
      // Relax into the weight-bearing pose as the elbow unfolds. At startup
      // and in reduced motion this pose is already fully engaged.
      // Chest contact uses the probe's default Rest=1 at full flexion.
      const restTarget = rich ? 1 - open - offer - .9 * bow - wave - cheer - (kurisu ? .22 : .65) * peekArm
        - 4 * chestEl * (1 - chestEl) - (kurisu ? .04 : .68) * g :
        1 - 0.92 * open - 0.86 * offer - 0.39 * bow;
      joint('Rest', clamp(restTarget, 0, 1), 10.1, 1, dt, still, 1, prepose);
      // Loose fabric can settle after the hand stops. Drive it by joint speed
      // so holding a pose never leaves the cuff pulled to one side.
      const sleeveGain = rich ? .22 + .12 * Math.max(waveEl, chestEl, cheerEl) : 1;
      joint('Sleeve', sleeveGain * (-0.28 * elbow.v - 0.16 * depth.v - 0.08 * wrist.v), 14, 0.51, dt, still, 0, prepose);
      joint('Hand', (rich ? .82 * open + .84 * offer + .24 * bow + .05 * wrist.v
        + .74 * waveHd + .12 * waveSwing * Math.sin(waveOsc - .95) - .14 * waveLift
        + .2 * heartHd + .1 * heartPress + .22 * heartArcIn + .14 * heartArcOut + .08 * heartHold * breathePulse
        + .24 * prayWr + .2 * prayArcIn + .06 * prayHold * breathePulse
        + .84 * cheerEl + .1 * cheerPump
        + .26 * giggleEl + (kurisu ? .12 : .58) * peekArm :
        0.23 * open - 0.24 * offer + 0.1 * bow + 0.11 * wrist.v +
        level * 0.095 * Math.sin(phase - 0.84)) - .18 * g, 8.4, 0.74, dt, still, 0, prepose);
      if (rich && side === 'R') joint('HandOpen', Math.max(heartOpen, prayOpen, giggleOpen), 18, 0.92, dt, still, 0, prepose);
      if (kurisu && side === 'R') {
        // The loose lining trails the moving arm, then settles under
        // gravity. A held pose carries no persistent sideways force.
        const impulse = chestPose ? .52 * upper.v - .29 * elbow.v : 0;
        joint('Drape', impulse, 10.5, .56, dt, still, 0, prepose);
        // Prepare the curled back of the hand before the wrist turns.
        const chestEnv = chest ? envelope(t, .01, .39, 1.79, 2.31)
          : chestPray ? envelope(tP, .01, .41, 1.82, 2.36)
          : chestGiggle ? envelope(t, .01, .38, 1.74, 2.28) : 0;
        joint('Chest', chestEnv, 18, .95, dt, still, 0, prepose);
      }
      if (kurisu) {
        // The normal hands face up. Roll onto the dorsal drawing at the
        // crossing, driven by the actual elbow rather than a second timer.
        const bend = -elbow.x;
        if (still || (!g && bend < .55)) turningIn = false;
        const start = side === 'R' ? .634 : .648;
        const progress = clamp((bend - start) / (.976 - start), 0, 1);
        // Ease out the last quarter of the path to take up sleeve pressure.
        const turn = progress < .75 ? progress : .75 + .25 *
          (1 - Math.pow(1 - (progress - .75) * 4, 2) * (1 + (progress - .75) * 4));
        const contact = turningIn && turn > 0 ? .01 + .99 * turn : 0;
        put('EchoContact' + side, prepose && g > .9 ? 1 : contact);
      }
      for (const [name, jointState] of joints) {
        // Chest contact animates finger geometry continuously through the wrist turn.
        let x = jointState.x;
        // Negative flex is the outward/downward elbow branch. Limit the
        // spring output using the actual reach, including the press and recoil.
        if ((chestPose || (kurisu && isPray)) && heartRig && name === 'Elbow' && !g) {
          const degrees = heartRig.bend + heartRig.reachBend * Math.max(0, depth.x);
          x = Math.max(x, -(180 - heartRig.minAngle) / degrees);
        }
        if (kurisu && name === 'Elbow' && Math.abs(x - .54) < .004) x = x < .54 ? .536 : .544;
        if (kurisu && name === 'HandOpen' && !chestPose && !(joints.get('Chest')?.x > .001)) {
          x = x < .265 ? 0 : 1;
        }
        if (chestPose && name === 'Hand' && !still) {
          // Roll the fingers in first. Release the index as the wrist lands,
          // keeping the little finger soft, then reverse before turning back.
          const ct = chestPray ? tP : t;
          const curl = .84 * (envelope(ct, .06, .37, .42, .9) + envelope(ct, 1.5, 1.86, 1.91, 2.37));
          x = x * (1 - curl) - curl;
        }
        put('Echo' + name + side, clamp(x, name === 'Rest' || name === 'HandOpen' ? 0 : -1, 1));
      }
    };
  }

  // The exported coat rounds the outside of a flexed elbow into a semicircle.
  // Shape only its outer seam, keeping the inner fold and cuff attached.
  function waveSleeve(core, side) {
    const d = core.drawables, id = d.ids.indexOf('ArtMeshLayer' + side);
    if (id < 0) return;
    const uv = d.vertexUvs[id], edits = [];
    // Kurisu atlas: elbow at v=.906, mirrored sleeves, 4096px texture.
    for (let i = 0; i < uv.length; i += 2) {
      const outer = smooth((side === 'R' ? uv[i] - .959 : .915 - uv[i]) / .03);
      const distance = Math.abs(uv[i+1] - .906) * 4096;
      if (!outer || distance >= 128) continue;
      const tip = 28 * Math.max(0, 1 - distance / 47);
      const taper = 15 * smooth(distance / 46) * smooth((128 - distance) / 72);
      edits.push([i + 1, outer * (taper - tip) / core.canvasinfo.PixelsPerUnit, 0]);
    }
    let applied = false;
    return weight => {
      const v = d.vertexPositions[id];
      if (applied) for (const edit of edits) v[edit[0]] = edit[2];
      applied = weight > 0;
      if (applied) for (const edit of edits) {
        edit[2] = v[edit[0]];
        v[edit[0]] += weight * edit[1];
      }
    };
  }

  function bind(model, settings, state, clock = () => performance.now()) {
    const rig = model.internalModel;
    const put = (key, value) => rig.coreModel.setParameterValueById('Param' + key, value);
    const gain = key => Number.isFinite(settings[key]) ? clamp(settings[key], 0, 1.4) : 1;
    const folded = !!settings.folded;
    const rich = !!settings.rich;
    const kurisu = rich && settings.persona === 'kurisu';
    if (kurisu && !folded && rig.coreModel.getModel) {
      const core = rig.coreModel.getModel();
      const sleeves = ['R', 'L'].map(side => waveSleeve(core, side));
      const blend = [0, 0];
      // Restore Cubism's unmodified vertices before its next evaluation.
      rig.waveSeam = draw => {
        for (let i = 0; i < sleeves.length; i++) {
          const waving = current === 'waveBoth' || (!i && current === 'wave');
          // Fade out if a second gesture interrupts a raised arm.
          if (draw) blend[i] = quiet ? 0 : clamp(blend[i] + (waving ? 1 : -1) * dt / .18, 0, 1);
          const bend = draw && blend[i] ? rig.coreModel.getParameterValueById('ParamEchoElbow' + (i ? 'L' : 'R')) : 0;
          sleeves[i]?.(smooth(blend[i]) * smooth((bend - .48) / .32));
        }
      };
    }
    const heartRig = kurisu && !folded && solveChest(settings.heart);
    const arms = settings.arms && !folded ? ['R', 'L'].map(side => armChain(put, side, rich, kurisu, heartRig)) : [];
    const available = (rich ? richActions : actions).concat(
      folded ? foldedActions : arms.length ? (rich ? richArmActions : armActions) : []);
    const speed = Math.max(0.5, gain('follow'));
    const channels = new Map();
    let now = clock(), elapsed = 0, dt = 0;
    let px = 0, py = 0, lastMove = -10, nextBlink = 2.43, blink = 0;
    let current = 'rest', requested = '', since = 0, quiet = false;
    let affection = 0, lastPet = -10;
    let lastYaw = 0, hair = 0, velocity = 0;
    let transition = null, foldedWeight = 1;
    let expressionKey = '', expressionStart = 0;

    function smootherstep(x) {
      const u = clamp(x, 0, 1);
      return u * u * u * (u * (6 * u - 15) + 10);
    }

    function beginTransition(kind, opts = {}) {
      const defaults = { 'unfold-out': 0.30, 'unfold-in': 0.52, 'fold-out': 0.30, 'fold-in': 0.56 };
      if (!defaults[kind] || state().reducedMotion) {
        transition = null;
        return;
      }
      transition = {
        kind,
        start: elapsed,
        duration: Number.isFinite(opts.duration) && opts.duration > 0.05 ? opts.duration : defaults[kind],
        prepose: !!opts.prepose
      };
    }

    // Wait for the rendered pose, not a wall-clock timer. A newer request
    // or reduced motion releases the waiter even if ticking has stopped.
    let swapReady = null;
    function cancelSwap() {
      if (!swapReady) return;
      transition = null;
      swapReady();
      swapReady = null;
    }
    function prepareSwap(toRelaxed) {
      cancelSwap();
      if (state().reducedMotion) return Promise.resolve();
      requested = '';
      beginTransition(toRelaxed ? 'unfold-out' : 'fold-out', { duration: toRelaxed ? .15 : .77 });
      return new Promise(resolve => { swapReady = resolve; });
    }

    // Cascaded responses retain velocity while a gesture or cursor target changes.
    function follow(key, target, rate, stages = 2) {
      if (!channels.has(key)) channels.set(key, new Float64Array(stages));
      const data = channels.get(key);
      if (quiet) {
        // Reduced motion freezes movement but still allows a face selection.
        const value = kurisu && staticFace.has(key) ? target : 0;
        data.fill(value);
        return value;
      }
      const mix = 1 - Math.exp(-rate * dt);
      for (let i = 0; i < data.length; ++i) {
        data[i] += (target - data[i]) * mix;
        target = data[i];
      }
      return target;
    }

    function automatic(s) {
      if (s.reducedMotion) return 'rest';
      if (s.mood === 'focus') return 'focus';
      if (s.speaking) return 'speak';
      if (s.thinking) return 'think';
      return '';
    }

    // Consume each phase once. Streaming, voice and pose swaps can all
    // re-send the same state. Only an idle rig may start a new gesture.
    let chat = null;
    let lastChatGesture = '', lastChatAt = -Infinity;
    function chatFace(s, active) {
      const turn = s.chatTurn;
      if (!turn || !chat || chat.id !== turn.id || chat.done !== turn.done) {
        if (chat?.playing) requested = '';
        const react = kurisu ? kurisuReaction(turn?.user, turn?.reply) : claudeReaction(turn?.user, turn?.reply);
        chat = turn ? { id: turn.id, done: turn.done, ...react,
          pending: turn.done, playing: false, readyAt: now + 100, until: now + 4900 } : null;
      }
      if (!chat || now >= chat.until) return '';
      if (s.emotionPinned || s.mood === 'focus' || quiet || s.mode === 'silent') {
        if (chat.playing) requested = '';
        chat.playing = chat.pending = false;
        if (s.emotionPinned || s.mood === 'focus') chat.emotion = '';
      }
      if (s.speaking || s.thinking || s.speechPending) chat.until = now + 4900;
      if (chat.pending && !s.speechPending && now >= chat.readyAt && !active && !transition && !swapReady && !requested) {
        chat.pending = false;
        const gesture = !folded && chat.relaxed ? chat.relaxed : chat.gesture;
        // A repeated compliment still gets a blush, without the same
        // full head turn twice in quick succession.
        if (available.includes(gesture) && (gesture !== lastChatGesture || now - lastChatAt >= 7500)) {
          lastChatGesture = gesture;
          lastChatAt = now;
          requested = gesture;
          since = elapsed;
          chat.playing = true;
        }
      }
      return chat.emotion;
    }

    let manualGesture = false;
    function play(name, manual = false) {
      if (swapReady || state().reducedMotion || !available.includes(name)) return;
      if (!manual && (manualGesture || automatic(state()))) return;
      if (name === 'pet') {
        affection = elapsed - lastPet <= 6.5 ? Math.min(3, affection + 1) : 1;
        lastPet = elapsed;
      } else if (!manual && name === requested && elapsed - since < 0.7) return;
      if (chat) chat.playing = chat.pending = false;
      manualGesture = manual;
      requested = name;
      since = elapsed;
    }

    function setPointer(x, y) {
      if (!Number.isFinite(x) || !Number.isFinite(y) || state().reducedMotion) return;
      px = clamp(x);
      py = clamp(-y);
      lastMove = elapsed;
    }

    rig.eyeBlink = null;
    rig.breath = null;
    if (rich && typeof rig.on === 'function') {
      // Pixi evaluates physics between afterMotionUpdate and beforeModelUpdate.
      rig.on('beforeModelUpdate', () => {
        if (quiet) for (const name of physics) put('Phys' + name, 0);
        // The cutout forearms have no loose-sleeve offset. Bring that
        // displacement back gradually after the two poses line up.
        else if (kurisu && foldedWeight < 1 && rig.coreModel.getParameterValueById) {
          for (const side of ['L', 'R']) {
            const key = 'PhysSleeve' + side;
            put(key, foldedWeight * rig.coreModel.getParameterValueById('Param' + key));
          }
        }
      });
    }
    rig.on('afterMotionUpdate', () => {
      const stamp = clock();
      dt = clamp((stamp - now) / 1000, 0, 0.05);
      now = stamp;
      let s = state();
      const quietNow = !!s.reducedMotion;
      quiet = quietNow;
      if (!quiet) elapsed += dt;
      else { cancelSwap(); transition = null; }
      if (elapsed - lastPet >= 10) affection = 0;
      else if (elapsed - lastPet >= 9) affection = Math.min(1, affection);
      else if (elapsed - lastPet >= 8) affection = Math.min(2, affection);
      const active = automatic(s);
      const short = actions.includes(requested) || (kurisu && requested === 'heart');
      if (s.reducedMotion || (active && !manualGesture) || elapsed - since > (short ? 2.7 : 3.48)) requested = '';
      if (!requested) manualGesture = false;
      const emotion = rich && chatFace(s, active);
      if (emotion) s = { ...s, emotion };
      const reacting = chat?.playing && !!requested;
      const action = requested || active || 'rest';
      if (action !== current) {
        current = action;
        since = elapsed;
      }
      const t = elapsed - since;
      const focus = action === 'focus';
      const speak = active === 'speak';
      const redirect = action === 'think' || action === 'listen';
      const lively = rich && s.mode === 'active' && !focus;
      const level = follow('level', focus || s.mode === 'silent' ? 0.2 : lively ? 1.14 : 1, 7);
      const sway = gain('sway') * level;
      const attention = (1 - smooth((elapsed - lastMove - 2.2) / 1.5)) * level;
      const pulse = envelope(t, 0, 0.52, 1.45, 2.35);
      const pet = action === 'pet' ? envelope(t, 0, .38, 1.23, 2.05) : 0;
      const shy = action === 'shy' ? pulse : 0;
      const joy = action === 'joy' ? pulse : 0;
      const wave = action === 'wave' ? envelope(t, 0, .5, 1.75, 2.48) : 0;
      const waveBoth = rich && action === 'waveBoth' ? envelope(t, 0, .5, 1.82, 2.52) : 0;
      const waveLilt = rich && (action === 'wave' || action === 'waveBoth')
        ? envelope(t, .46, .78, 1.62, 1.98) * Math.sin(9.2 * (t - .58) - .35) : 0;
      const heart = action === 'heart' ? pulse : 0;
      const pray = rich && action === 'pray' ? envelope(t, 0, .56, 1.56, 2.4) : 0;
      const cheer = rich && action === 'cheer' ? envelope(t, 0, .44, 1.6, 2.34) : 0;
      const cheerBounce = cheer ? envelope(t, .34, .58, 1.5, 1.88) * (.5 - .5 * Math.cos(10.8 * (t - .42))) : 0;
      const giggle = rich && action === 'giggle' ? envelope(t, 0, .48, 1.52, 2.3) : 0;
      const giggleBob = giggle ? envelope(t, .42, .62, 1.44, 1.82) * Math.sin(14.5 * (t - .42)) : 0;
      const peek = rich && action === 'peek' ? envelope(t, 0, .52, 1.46, 2.26) : 0;
      const peekScan = peek ? Math.sin(5.2 * (t - .42)) * envelope(t, .35, .62, 1.38, 1.82) : 0;
      const sigh = rich && action === 'sigh' ? envelope(t, 0, .58, 1.62, 2.42) : 0;
      const sighIn = rich && action === 'sigh' ? envelope(t, 0, .62, .72, 1.15) : 0;
      const sighOut = rich && action === 'sigh' ? envelope(t, .82, 1.32, 1.72, 2.42) : 0;
      const rock = joy * Math.sin(6.1 * t) + .45 * waveBoth * Math.sin(6.4 * t) + .35 * cheer * Math.sin(7.6 * t);
      const hop = joy * (.5 - .5 * Math.cos(12.2 * t)) + .72 * cheerBounce + .25 * waveBoth * (.5 - .5 * Math.cos(9.2 * t));
      const nuzzle = pet * Math.sin(7.2 * t);
      // The web host sends smile for idle, the desktop sends an empty value.
      const neutralPose = kurisu && (!s.emotion || (s.emotion === 'smile' && !s.emotionPinned && !emotion)) && !speak;
      const portrait = kurisu && !neutralPose && emotions.includes(s.emotion) ? kurisuFeelings[s.emotion]
        : (!kurisu && rich && emotions.includes(s.emotion) ? feelings[s.emotion] : null);
      // A brief first reaction settles into a hold. Keep the start time
      // through a stance swap, and don't replay it on every host update.
      const key = portrait ? s.emotion : '';
      if (key !== expressionKey) {
        expressionKey = key;
        expressionStart = elapsed;
      }
      const age = elapsed - expressionStart;
      const reaction = !quiet && (action === 'rest' || reacting) ? key : '';
      const delight = reaction === 'happy'
        ? (kurisu ? envelope(age, .10, .34, .82, 1.16) : envelope(age, .08, .28, .66, .98)) : 0;
      const startled = reaction === 'surprised' ? envelope(age, 0, .13, .23, .65) : 0;
      const flustered = reaction === 'shy' ? envelope(age, .02, .18, .27, .54) : 0;
      const feeling = neutralPose ? kurisuRest[folded ? 'folded' : 'relaxed']
        : portrait || null;
      const sideLook = kurisu ? follow('sideLook', neutralPose && folded && action === 'rest'
        ? 1 - clamp(attention, 0, 1) : 0, 12) : 0;
      const bow = action === 'curtsy' ? envelope(t, 0.22, 0.89, 1.17, 2.04) : 0;
      const welcome = action === 'welcome' ? envelope(t, 0, 0.46, 1.1, 2.18) : 0;
      const offer = (action === 'offerR' ? -1 : action === 'offerL' ? 1 : 0) *
        envelope(t, 0, 0.4, 1.05, 2.24);
      const looking = rich && action === 'listen' ? pulse : Number(redirect);
      const tilt = action === 'tilt' ? (rich ? 10 : 6.8) * pulse : redirect ? -4.4 * looking : action === 'wink' ? -4 * pulse : 0;
      const nod = action === 'nod' ? -12 * envelope(t, 0, 0.25, 0.36, 0.78)
        + 3 * envelope(t, 0.58, 0.91, 1, 1.44) : 0;
      const shake = action === 'shake' ? Math.sin(5.4 * t) * pulse : 0;
      const reach = action === 'stretch' ? pulse : 0;
      const cycle = 0.5 - 0.5 * Math.cos(elapsed * 1.54 + 0.19 * Math.sin(elapsed * 0.94));
      const breathe = rich ? clamp(.37 + level * (.78 * (cycle - .42) + .07 * Math.sin(2.7 * elapsed) + .044 * Math.sin(3.23 * elapsed + .5)), 0, 1) : cycle;
      const glances = rich && action === 'rest' ? level * smooth(elapsed - lastMove - 1) : 0;
      const glance = envelope(elapsed % 6.7, .51, .6, 1.08, 1.21)
        - .48 * envelope(elapsed % 6.7, 3.18, 3.26, 3.55, 3.64);
      const gazeX = follow('gazeX', redirect ? -0.48 * looking : peek ? .58 * peekScan : (px * attention * (1 - Math.abs(offer))
        + offer * .59) * (1 - shy) + .55 * shy, 25 * speed, 1);
      const gazeY = follow('gazeY', redirect ? 0.42 * looking : focus ? -0.3 : peek ? .22 * peek :
        clamp(py * attention - bow * .53 - Math.abs(offer) * .32) * (1 - shy) + (kurisu ? -.23 : .81) * shy, 23 * speed, 1);
      const eyeWeight = portrait && (action === 'rest' || speak || reacting) ? 1 - clamp(attention, 0, 1) : 0;
      const lookX = rich ? follow('lookX', eyeWeight && portrait.length >= 13 ? clamp(portrait[11] - .16 * flustered) * eyeWeight : 0, 22) : 0;
      const lookY = rich ? follow('lookY', eyeWeight && portrait.length >= 13 ? portrait[12] * eyeWeight : 0, 19) : 0;
      const cadence = rich && speak ? Math.sin(t * 4.4) + .4 * Math.sin(t * 7.1) : 0;
      const yaw = follow('yaw', (rich ? 27 : 19) * gazeX * gain('turn') + 6 * lookX + shake * 16 + cadence + 7 * peek * peekScan, 13 * speed)
        + 2.5 * sway * Math.sin(0.61 * elapsed);
      const posture = 1 - Math.max(pet, shy, joy, wave, waveBoth, heart, pray, cheer, giggle, peek, sigh);
      foldedWeight = 1;
      let tGather = 0, tFoldDrop = 0, tFoldOpen = 0, tFoldGrip = 0;
      let tBow = 0, tPitch = 0, tRise = 0, tBlink = 0, tSmile = 0, preposeArms = false, preposeFold = false;
      if (transition && !quiet) {
        const td = Math.max(0, elapsed - transition.start);
        const p = clamp(td / transition.duration, 0, 1);
        const sEase = smootherstep(p);
        const outEase = 1 - Math.pow(1 - p, 2.4);
        if (transition.kind === 'unfold-out') {
          const bell = envelope(p, 0.02, 0.32, 0.66, 1.0);
          if (kurisu) foldedWeight = 1 - sEase;
          tFoldDrop = (kurisu ? .12 : .78) * outEase;
          tFoldOpen = 0.72 * outEase;
          tFoldGrip = -0.88 * outEase;
          tPitch = -2.4 * bell;
          tRise = -1.7 * bell;
          tBlink = kurisu ? 0 : 0.76 * envelope(p, 0.10, 0.38, 0.58, 0.92);
        } else if (transition.kind === 'unfold-in') {
          tGather = kurisu ? 1 - .39 * smooth(p / .5) - .61 * smooth((p - .27) / .65) : 1 - sEase;
          preposeArms = transition.prepose;
          transition.prepose = false;
          tPitch = -1.8 * tGather;
          tRise = -1.3 * tGather;
          tBlink = kurisu ? 0 : 0.42 * envelope(p, 0.0, 0.08, 0.18, 0.44);
          if (p >= 1) transition = null;
        } else if (transition.kind === 'fold-out') {
          const bell = envelope(p, 0.04, 0.34, 0.68, 1.0);
          // Bring the elbows in first, then slow the last few degrees of
          // pronation so the fingers land without overshooting the cuff.
          tGather = kurisu ? .62 * smooth(p / .46) + .38 * smooth((p - .24) / .57) : outEase;
          tBow = 0.07 * outEase;
          tPitch = -2.6 * bell;
          tRise = -1.8 * bell;
          tBlink = kurisu ? 0 : 0.76 * envelope(p, 0.12, 0.40, 0.60, 0.92);
        } else if (transition.kind === 'fold-in') {
          const easeOut = 1 - sEase;
          const settleWave = envelope(p, 0.34, 0.60, 0.72, 1.0);
          if (kurisu) foldedWeight = sEase;
          tFoldDrop = (kurisu ? .12 : .58) * easeOut - 0.16 * settleWave;
          tFoldOpen = (kurisu ? .11 : .52) * easeOut - 0.12 * settleWave;
          tFoldGrip = -0.60 * easeOut + 0.36 * settleWave;
          tBow = 0.055 * easeOut;
          tPitch = -2.0 * easeOut - 0.9 * settleWave;
          tRise = -1.4 * easeOut + 0.5 * settleWave;
          tSmile = 0.16 * settleWave;
          preposeFold = transition.prepose;
          transition.prepose = false;
          if (p >= 1) transition = null;
        }
        if (swapReady && p >= 1) {
          swapReady();
          swapReady = null;
        }
      }
      const pitch = follow('pitch', (feeling ? feeling[7] * posture : 0) - 10.8 * shy
        - (6 + affection) * pet + 2 * nuzzle + 2 * hop + gazeY * (1 - shy) * (rich ? 17 : 12) * gain('turn') + nod + reach * 7 + welcome * 3.5 - bow * (rich ? 16 : 8) + cadence
        + (rich ? 1.2 * wave + 2.2 * waveBoth - 1.6 * heart - 5.5 * pray + 3.4 * cheer - 3.2 * giggle + 2.2 * giggleBob - 4.5 * peek + 2.5 * sighIn - 5.8 * sighOut : 0)
        + (speak ? Math.sin(3.1 * elapsed) * 2.3 : 0) + tPitch, 14 * speed);
      const roll = follow('roll', (feeling ? feeling[8] * posture : 0)
        + (7 + affection) * pet + 2.7 * nuzzle - 6 * shy + 9 * rock - 6 * wave - 1.3 * waveLilt + 5 * heart + 4.5 * pray + 4.5 * giggle + 1.4 * giggleBob + 12.2 * peek - 3.5 * sighOut
        + tilt - gazeX * 2.4 + welcome * 3.6 - bow * (rich ? 4.2 : 2.2) + (rich ? 7 * offer + cadence : 0), 11)
        + 1.5 * sway * Math.sin(0.77 * elapsed);
      const shift = rich ? sway * (1.16 * Math.sin(.83 * elapsed) + .58 * Math.sin(1.42 * elapsed)) : 0;
      const body = follow('body', yaw * 0.23 - roll * 0.14 + offer * 1.67 + 4.6 * peek + (rich ? 2.4 * bow : 0) + shift, 6);
      put('AngleX', clamp(yaw, -30, 30));
      put('AngleY', clamp(pitch + 1.7 * sway * breathe, -20, 20));
      put('AngleZ', rich ? clamp(roll, -15, 15) : clamp(roll, -10, 10));
      put('BodyAngleX', rich ? clamp(body, -10, 10) : body);
      put('Breath', follow('breath', clamp(breathe * (rich ? 1 : .75) + reach * 0.55 + .35 * hop + .45 * pray + (1 - breathe) * .9 * sighIn - .3 * sighOut, 0, 1), 10));
      if (rich) {
        const rise = 5 * hop - 1.4 * shy + 2.3 * (breathe - .4) + .16 * pitch - 5.2 * bow + 2 * reach + .7 * wave + 1.4 * waveBoth + .5 * heart + 1.2 * pray + 1.6 * cheer + 1.4 * giggleBob - 1.5 * peek + 2.6 * sighIn - 2.4 * sighOut + tRise;
        put('BodyAngleY', follow('rise', clamp(rise, -10, 10), 6));
        put('BodyAngleZ', follow('lean', clamp(7 * rock - 1.15 * shift + .18 * roll + 3.6 * offer - 2.8 * bow - .9 * wave - .55 * waveLilt + .8 * heart + .9 * pray + 3.8 * peek - 1.2 * sighOut - .1 * body, -10, 10), 5));
      }

      if (arms.length || folded || rich) {
        const dip = rich ? .022 * breathe + .04 * Math.max(0, -nod / 12) + .26 * peek + .22 * sighOut + .08 * pray : 0;
        put('EchoBow', follow('bow', clamp(bow + tBow + dip * (1 - bow), 0, 1), 13));
      }
      if (rich) {
        const skirtLift = action === 'curtsy'
          ? (folded ? .42 * bow : envelope(t, .14, .8, 1.24, 2.08))
          : .14 * hop;
        put('EchoSkirt', follow('skirt', clamp(skirtLift, 0, 1), 11));
      }
      if (folded) {
        // The two palms share one contact point. Each elbow independently
        // absorbs shoulder movement while the hands stay together.
        const settle = action === 'settle' ? envelope(t, 0.06, 0.77, 1, 2.32) : 0;
        const shift = Math.sin(0.71 * elapsed + 0.3) * 0.085 * sway;
        const carry = follow('carry', .85 * rock - .35 * shy + .26 * giggleBob + .55 * peek + 0.048 * body + shift + (rich ? .4 : -.36) * settle, 6);
        const easeTarget = .67 * hop + .72 * shy + .88 * pray + .52 * cheer + .56 * giggle + .16 * giggleBob + .32 * peek + .26 * sighIn - .34 * sighOut
          + (breathe - 0.45) * 0.32 * sway + (rich ? -.28 : 0.44) * bow + (rich ? .81 : .68) * settle - tFoldDrop;
        if (preposeFold) {
          channels.set('join', new Float64Array([easeTarget, easeTarget]));
          channels.set('grip', new Float64Array([tFoldGrip, tFoldGrip]));
          channels.set('EchoFoldR', new Float64Array([-tFoldOpen, -tFoldOpen]));
          channels.set('EchoFoldL', new Float64Array([-tFoldOpen, -tFoldOpen]));
        }
        const joinRate = transition ? 16 : 11;
        const gripRate = transition ? 15 : 9;
        const joinVal = follow('join', easeTarget, joinRate);
        put('EchoJoinX', foldedWeight * clamp(carry));
        // The folded drawing lifts by 6 rig pixels per breath. A negative
        // JoinY travels 92 pixels, so cancel only that lift at handoff.
        const lift = (1 - foldedWeight) * channels.get('breath')[1] * (6 / 92);
        put('EchoJoinY', foldedWeight * clamp(joinVal) - lift);
        for (const sign of [-1, 1]) {
          const elbow = sign < 0 ? 'EchoFoldR' : 'EchoFoldL';
          const sleeve = 0.09 * Math.sin(elapsed * 1.19 + sign) * sway;
          put(elbow, foldedWeight * clamp(follow(elbow, sleeve + easeTarget * 0.55 + sign * carry * 0.56 - tFoldOpen, (transition ? 16 : 12) + sign)));
        }
        const grip = follow('grip', .48 * shy + .86 * pray + .72 * cheer + .52 * giggle + .22 * peek - .25 * sighOut + (rich ? .89 : .64) * settle + 0.28 * bow + 0.18 * breathe * sway + tFoldGrip, gripRate);
        put('EchoGrip', rich ? foldedWeight * clamp(grip) : grip);
      }
      for (const update of arms) update(dt, quiet, action, t, elapsed, breathe, body, roll, sway, tGather, preposeArms);

      // Inertial follow through on the outer locks, then the heavier hem.
      velocity += (lastYaw - yaw) * 0.25 + dt * (-64 * hair - 9 * velocity);
      lastYaw = yaw;
      hair += velocity * dt;
      if (quiet) hair = velocity = 0;
      const breeze = rich ? .22 : 1;
      put('EchoHair', breeze * clamp(hair + 0.27 * sway * Math.sin(1.32 * elapsed)));
      put('EchoHem', breeze * follow('hem', body * -0.09 + 0.29 * sway * Math.sin(elapsed), 4));

      if (elapsed > nextBlink + .2) {
        const intervals = rich ? [4.25, 3.54, .34, 5.11, 3.75, 2.9, 4.68, .37, 3.38] : [4.25, 3.54, .39, 5.11, 3.75];
        nextBlink += intervals[blink++ % intervals.length];
      }
      const closing = envelope(elapsed - nextBlink, -0.095, 0, 0.025, 0.156);
      const wink = follow('wink', action === 'wink' ? envelope(t, 0.24, 0.38, 0.72, 0.9) : 0, 32, 1);
      const resting = follow('resting', Math.max(delight, reach, bow * bow, pet, joy * .92, pray, giggle * .92, sigh * .92), 13);
      const open = quiet ? 1 : 1 - Math.max(resting, tBlink, rich && action === 'wink' ? 0 : closing);
      // Let the brows lead the lids while retaining full blink closure.
      const squint = 0;
      const aperture = open * (1 - squint) * (1 - .17 * sideLook);
      // A shy glance dips before the cheeks redden. The lids follow
      // the brows and release again without defeating a normal blink.
      const softLids = rich ? (kurisu ? .15 * shy + .12 * heart + .14 * flustered : .14 * shy + .10 * heart + .12 * flustered) : 0;
      const lidL = rich ? follow('lidL', clamp((portrait && portrait.length >= 11 ? portrait[9] : 0) + softLids, 0, .58), 14) : 0;
      const lidR = rich ? follow('lidR', clamp((portrait && portrait.length >= 11 ? portrait[10] : 0) + softLids, 0, .58), 14) : 0;
      put('EyeLOpen', Math.min(aperture * (1 - lidL), 1 - wink));
      put('EyeROpen', aperture * (1 - lidR) * (1 - .18 * sideLook));
      put('EyeBallX', clamp(gazeX * 0.81 + lookX + .76 * sideLook + glances * (-.21 * glance + .016 * Math.sin(4.3 * elapsed))));
      put('EyeBallY', clamp(gazeY * 0.68 + lookY - glances * (.065 * glance + .011 * Math.cos(3.1 * elapsed))));

      if (rich) {
        const expression = redirect ? 'think' : action.startsWith('offer') ? 'offer' : action;
        let weight = pulse;
        if (speak || focus) weight = 1;
        else if (redirect) weight = looking;
        else if (action === 'pet') weight = pet;
        else if (action === 'wave') weight = wave;
        else if (action === 'waveBoth') weight = waveBoth;
        else if (action === 'pray') weight = pray;
        else if (action === 'cheer') weight = cheer;
        else if (action === 'giggle') weight = giggle;
        else if (action === 'peek') weight = peek;
        else if (action === 'sigh') weight = sigh;
        else if (action === 'curtsy') weight = bow;
        else if (action === 'settle') weight = envelope(t, .04, .57, 1.22, 2.34);
        else if (action === 'welcome') weight = welcome;
        else if (expression === 'offer') weight = Math.abs(offer);
        const [jaw, lips, roundedVowel, lipClosed] = !speak ? [0, 0, false, true] : speechMouth(t, s.mouthTrack, kurisu);
        const face = action === 'pet' ? [.08, .64 + .07 * affection, 1, .58 + .12 * affection, .21, .25, 0]
          : action === 'giggle' ? [clamp(.26 + .12 * giggleBob, 0, .9), .82, .96, .8, .26, .22, -.05]
          : speak ? [jaw, lips, kurisu ? .23 : .32, kurisu ? .17 : .22, .15 + .32 * jaw, .12, .07 * cadence] : kurisu && action === 'shy' ? kurisuFeelings.shy : expressions[expression];
        // Filter the composite targets below. Preserve closures and rounded
        // vowels even under strong smiles, and let explicit gestures peak.
        function blend(index, idle = 0) {
          const base = feeling ? feeling[index] : idle;
          if (!face) return base;
          if (speak && feeling) {
            if (index === 0) return jaw;
            if (index === 1) {
              if (lipClosed && jaw < .04) return .35 * lips + .65 * base;
              const vWeight = roundedVowel ? (kurisu ? .86 : .93) : (kurisu ? .78 : .84);
              return vWeight * lips + (1 - vWeight) * base;
            }
            return .82 * base + .18 * face[index];
          }
          const intensity = feeling && (focus || redirect || reacting) ? .2 * weight : weight;
          return base + intensity * (face[index] - base);
        }
        const parted = blend(0) + .21 * startled + (kurisu ? .19 * flustered : .05 * flustered);
        let curve = blend(1, lively ? .32 : .18) - (kurisu ? .22 : .12) * flustered;
        let aperture = parted;
        if (kurisu) {
          if (!speak) aperture *= .74;
        } else if (action === 'rest') {
          if (aperture < .14) aperture = 0;
        }
        // Asymmetric jaw rates: crisp closures on bilabials/pauses, smooth vowel onset.
        const closingNow = speak && aperture < (channels.get('jaw')?.[0] || 0);
        const jawRate = kurisu
          ? (speak ? (closingNow ? 52 : 36) : 12)
          : (speak ? (closingNow ? 52 : 35) : 15);
        const lipRate = kurisu ? (speak ? 28 : 14) : (speak ? 28 : 13);
        put('MouthOpenY', clamp(follow('jaw', clamp(aperture, 0, .9), jawRate, 1), 0, .9));
        put('MouthForm', clamp(follow('lips', clamp(curve, -.85, .85), lipRate, 1), -.85, .85));
        put('Cheek', follow('flush', blend(3, .045 * level) * (kurisu ? .76 : 1), 8));
        for (const side of ['L', 'R']) {
          const offset = (side === 'L' ? 1 : -1) * blend(6);
          const smile = blend(2, lively ? .16 : .05) + tSmile;
          put('Eye' + side + 'Smile', follow('smile' + side, clamp(smile + .2 * wink * (side === 'L' ? 1 : -1), 0, 1), 17));
          put('Brow' + side + 'Y', follow('lift' + side, clamp(blend(4) + offset + .17 * startled), kurisu ? 23 : 15));
          put('Brow' + side + 'Angle', follow('angle' + side, blend(5) - .5 * offset, 14));
        }
        return;
      }

      // A closed-mouth drawing supports small lip motion, without a separate mouth texture.
      const beat = Math.sin(elapsed * 10.5 + 0.7 * Math.sin(elapsed * 4.8));
      const pause = envelope(t % 2.6, 2.07, 2.23, 2.39, 2.6);
      put('MouthOpenY', follow('mouth', speak ? beat * beat * (1 - pause) : 0, 22, 1));
    });
    function snapshot() {
      const filtered = Object.fromEntries(Array.from(channels, ([k, data]) => [k, Array.from(data)]));
      const pose = {};
      for (const k of ['yaw','pitch','roll','body','gazeX','gazeY']) {
        const values = filtered[k];
        pose[k] = values ? values[values.length - 1] : 0;
      }
      return { ...pose, px, py, lastMove, elapsed, nextBlink, blink, affection, lastPet,
        current, requested, since, lastYaw, hair, velocity, expressionKey, expressionStart,
        lastChatGesture, lastChatAt, chat: chat && { ...chat }, channels: filtered };
    }
    function hydrate(snap) {
      if (!snap) return;
      ({ px, py, lastMove, elapsed, nextBlink, blink, affection, lastPet,
        current, requested, since, lastYaw, hair, velocity, expressionKey, expressionStart, lastChatGesture, lastChatAt, chat } = snap);
      channels.clear();
      for (const [k, values] of Object.entries(snap.channels)) channels.set(k, Float64Array.from(values));
      now = clock();
    }
    return { play, setPointer, beginTransition, snapshot, hydrate, prepareSwap, cancelSwap,
      get preparing() { return !!swapReady; }, get affection() { return affection; },
      get action() { return current; },
      get actionLabel() { return actionLabels[current] || (folded ? '抱臂侧目' : '自然垂手'); } };
  }
  // Resolve thin, diagonal fingers on low-DPI stages without changing
  // logical canvas size, the mesh, or shared hand textures.
  function gestureSampling(renderer) {
    const base = renderer.resolution;
    return (persona, action) => {
      const { width, height } = renderer.screen;
      const small = width * height <= 1024 * 1024;
      const next = persona === 'kurisu' && action === 'heart' && small ? Math.max(base, 2) : base;
      if (next === renderer.resolution) return;
      renderer.resolution = next;
      renderer.resize(width, height);
    };
  }
  root.EchoOriginal = { waveSleeve, claudeReaction, kurisuReaction, solveChest, gestureSampling, japanesePhonemes, buildMouthTimeline, actions, armActions, foldedActions, richActions, richArmActions, emotions, bind };
})(globalThis);
