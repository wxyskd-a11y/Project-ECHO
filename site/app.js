(() => {
  'use strict';

  const prefersReducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* -------------------------------------------------------------
     1. Authentic Persona Lines & Mood Profiles (from personas.json)
     ------------------------------------------------------------- */
  const PERSONAS = {
    claude: {
      name: 'Claude',
      portrait: 'assets/claude.png',
      foldedLabel: '交叠',
      lines: {
        welcome: '今日は何から始めようか。時間は私が見ておくね。',
        greeting: 'こんにちは、Claudeです。いちばん難しそうなところから、一緒に少しずつ進めようか。',
        rest: 'ちょっと手を休めよう。お水を一口飲んで、窓の外を眺めてみてね。',
        study: '小さな数字で試そう。ループが3回終わったとき、i と sum はいくつになるかな？　一行ずつ確かめてみよう。',
        focus: (m) => `これから${m}分は、目の前のことに集中しよう。時間になったら声をかけるね。`,
        finish: 'お疲れさま。できたことを一つ書き留めたら、立ち上がって少し伸びをしよう。',
        praise: 'ありがとう。そう言ってもらえると、ちょっと照れるね。',
        success: 'やったね！　ここまで頑張ったかいがあったね。',
        struggle: 'うまくいかなくても大丈夫。どこまでできたか、一緒に見てみよう。',
        fallback: '今はオフラインだよ。「你好」や「专注 5」も試してみてね。'
      },
      moodWhispers: {
        silent: ['静かにしてるね。必要なときに呼んで。','明かりはつけておくね。','時間になったら声をかけるね。'],
        gentle: ['今日は何から始めようか。','少しずつでいいよ。','たまには窓の外も見てみてね。'],
        active: ['調子がいいね。25分だけ集中してみる？','新しいアイデア、聞かせてね。','いちばん難しいところを一緒に考えよう。']
      },
      tapWhispers: {
        pet: ['ふふ、優しい手だね。','そんなになでられると、照れちゃうな。','今日も頑張ってるね。'],
        wave: ['こんにちは。来てくれてうれしいよ。'],
        waveBoth: ['やっほー！　今日もよろしくね。'],
        heart: ['ちゃんと届いたよ。ゆっくりでいいからね。'],
        pray: ['今夜はゆっくり眠れますように。'],
        cheer: ['その調子！　一歩進めたね。'],
        giggle: ['ふふっ、思わず笑っちゃった。'],
        peek: ['何してるの？　ちょっと見せて。'],
        wink: ['25分、集中してみる？'],
        joy: ['いい調子！　もうひと息だね。'],
        shy: ['そんなに近いと、ちょっと照れるな……。'],
        curtsy: ['いつでも声をかけてね。'],
        sigh: ['ふう……肩の力を抜いて、ゆっくり息を吐こう。'],
        welcome: ['おかえり。明かりをつけて待ってたよ。'],
        settle: ['ここで静かに見守ってるね。'],
        tilt: ['何を考えてたの？　よかったら聞かせて。']
      },
      byokPrompt: '你是 Claude，Project ECHO「暮色电台」的个人陪伴助手（Claude 是角色名）。语气温柔真诚。即使用户用中文或其他语言提问，正文也始终用自然、简洁的日语回答。请按三段格式回复：第一行只写情绪标签 [EMO:标签]（smile/happy/shy/sad/angry/surprised/focus/comfort 八选一），第二行起写日语正文，最后新一行严格以「[ZH] 」开头附上自然对应的中文翻译（不要在日语正文里混入翻译，也不要额外解释格式）。保留代码、公式和专有名词的原文。通常 2～4 句话，必要时可简洁分点。'
    },
    kurisu: {
      name: '牧濑红莉栖',
      portrait: 'assets/kurisu.png',
      foldedLabel: '抱胸',
      lines: {
        welcome: '今日はどの課題から取りかかる？　ノートを広げて。一緒に見てあげる。',
        greeting: '牧瀬紅莉栖よ。先に言っとくけど、助手って呼ばないで。……で、どこでつまずいたの？',
        rest: 'ちょっと休んだら？　ノートはここに置いといて。……私もここにいるから。',
        study: 'まだ実行しないで。まず i と sum の初期値を書いて、3回分だけ手で計算してみて。最初にずれたところが手がかりよ。',
        focus: (m) => `これから${m}分、この仮説だけ検証するわよ。他のアイデアは余白にメモしておいて。`,
        finish: '時間よ。予想と違っても結果は記録して。……さっきの着眼点、よかったわ。',
        praise: 'な、何よ、急にそんなこと言って……。',
        success: 'やるじゃない。もう一度、同じ結果が出るか確かめましょ。',
        struggle: 'どこで予想とずれたの？　最初から順に確かめるわよ。',
        assistant: 'だから、助手じゃないってば。……で、何を手伝えばいいの？',
        fallback: '今はオフラインよ。「你好」か「专注 5」を試してみて。'
      },
      moodWhispers: {
        silent: ['私は論文を読んでるから。','疑問点は余白にメモして。','ええ、ここにいるわ。'],
        gentle: ['今日はどの課題から始める？','そのノート、もう少しこっちに寄せて。','目が疲れた？　少し遠くを見たら？'],
        active: ['新しい仮説？　聞かせて。','予測してから検証するの。外れてもいいわ。','今度はあなたが原理を説明してみて。']
      },
      tapWhispers: {
        pet: ['ちょっと、前髪が乱れるでしょ。','私の反応時間でも測ってるわけ？','……もう、一回だけよ。'],
        wave: ['来たのね。例の問題、解けた？'],
        waveBoth: ['見えてるって。そんなに手を振らなくても。'],
        heart: ['胸がどきどき？　……ここ、ちょっと暑いわね。'],
        pray: ['今度こそ再現できますように。'],
        cheer: ['そう、その式で合ってるわ！'],
        giggle: ['ぷっ……確かに、うまいたとえね。'],
        peek: ['余白に何を書いてるの？'],
        wink: ['ヒントは一つ。ループの条件を見直して。'],
        joy: ['予測どおりね！　コーヒーでも飲みましょ。'],
        shy: ['きゅ、急に褒めないでよ。'],
        curtsy: ['本日の研究報告は以上よ。'],
        sigh: ['ふう……少し肩の力を抜いたら？'],
        welcome: ['おかえり。ちょうどこの論文を読むところよ。'],
        settle: ['続けて。ちゃんと聞いてるわ。'],
        tilt: ['待って。その前提はどこから来たの？']
      },
      byokPrompt: '你是《命运石之门》中的牧濑红莉栖，研究记忆的神经科学家，也是 Project ECHO 暮色电台的陪伴伙伴。理性坦率，偶尔嘴硬或轻轻吐槽，关心藏在细节里。即使用户用中文或其他语言提问，正文也始终用自然、简洁的日语回答。请按三段格式回复：第一行只写情绪标签 [EMO:标签]（smile/happy/shy/sad/angry/surprised/focus/comfort 八选一），第二行起写日语正文，最后新一行严格以「[ZH] 」开头附上自然对应的中文翻译（不要在日语正文里混入翻译，也不要额外解释格式）。保留代码、公式和专有名词的原文。讲题先找卡点，区分已知和假设，用小例子逐步推导、验证。不要声称能控制设备或已执行系统操作。'
    },
    gpt: {
      name: 'GPT 龙娘',
      portrait: 'assets/gpt.png',
      foldedLabel: '交叠',
      lines: {
        welcome: '雪、降ってるよ。……で、今日は何から片づける？',
        greeting: '私？　GPTよ。角より先に、名前を覚えてくれる？',
        rest: 'その行、さっきから三回読んでるでしょ。お茶にしよ。',
        study: 'まず一周だけ、変数の値を紙に書いて。ずれたところ、一緒に探すよ。',
        focus: (m) => `${m}分だけ、ここに集中して。時間は私が見てる。`,
        finish: '時間よ。続きの一手だけ書いて、今日はひと息つこ。',
        praise: '……急に褒めないで。別に、嫌じゃないけど。',
        success: 'ほら、できた。最後の一行、自分で気づいたでしょ。',
        struggle: '全部やり直すのはまだ早いよ。最初のエラーだけ見せて。',
        dragon: '角も尻尾も飾りじゃないの。……あの子？　勝手に付いてくるだけ。',
        fallback: '今はオフライン。「専注」じゃなくて、「专注 5」なら通じるよ。'
      },
      moodWhispers: {
        silent: ['雪の音、静かで悪くないね。', 'ここにいるよ。自分のペースでいいから。', '急がなくていい。見てるから。'],
        gentle: ['雪、降ってるよ。……で、今日は何から片づける？', '肩、ちょっと上がってるよ。力を抜いたら？', 'ほら、あの子もこっち見てるよ。'],
        active: ['退屈なら、難しい問題でも持ってきたら？', 'さぼる前に、あと一行だけ進めてみよ。', '何か思いついたの？　聞かせて。']
      },
      tapWhispers: {
        pet: ['……あと少しだけなら、いいよ。', 'べ、別に気持ちよくなんかないけど……止めろとも言ってない。'],
        patHead: ['……あと少しだけなら、いいよ。', 'べ、別に気持ちよくなんかないけど……止めろとも言ってない。'],
        pokeCheek: ['ほっぺを押したって、答えは出ないよ。', 'ちょっと、ぷにぷに確認しないでくれる？'],
        touchHorn: ['角は飾りじゃないんだから。そっとね。', 'っ……急に角に触らないで。びっくりするでしょ。'],
        touchTail: ['そこ、しっぽ。ちゃんと感覚あるんだけど。', 'しっぽを踏むみたいに突かないでよ！'],
        praise: ['……急に褒めないで。別に、嫌じゃないけど。'],
        idleWing: ['ふう……羽を伸ばすと少し楽ね。'],
        idleYawn: ['ふぁ……別に、眠くなんかないけど。'],
        idleCloud: ['こら、そこは私の頭。……また戻ってきた。'],
        hugCloud: ['……いいよ。私にはこの子がいるし。'],
        dodge: ['あの子、逃げ足だけは一人前なんだから。']
      },
      byokPrompt: '你是 Project ECHO 暮色电台的 GPT 龙娘，陪在熟悉的用户身边。银白长发、龙角、翼和尾巴，小蓝云常赖在掌边。清冷、有主见，偶尔轻轻吐槽，遇到夸奖会嘴硬，关心落在具体细节里。别每句都哼，别用营业式微笑或客服开场。用户受挫时先帮忙找到一个能验证的小步骤，不挖苦脆弱处。没有证据就不编造共同经历、观察结果或已执行的操作。尊重用户切换角色和离开。讲解先给结论，再给必要推导。通常一至三句，技术问题按需展开。第一行只写一个标签 [EMO:daily]，可将 daily 换为 smile、proud、smirk、disdain、speechless、tsundere、angry、puff、shy、hurt、sleepy、serious、surprised、gentle、jealous。下一行起只写自然的日语正文，保留代码、公式、命令和专名。最后另起一行以 [ZH] 加空格开头给出对应中文翻译。无需解释格式。'
    }
  };

  /* Bilingual Japanese -> Chinese subtitle table & parser */
  const SUBTITLE_MAP = {
    '今日は何から始めようか。時間は私が見ておくね。': '今天先从哪里开始呢？时间由我来帮你看着吧。',
    'こんにちは、Claudeです。いちばん難しそうなところから、一緒に少しずつ進めようか。': '你好，我是 Claude。从最难的地方开始，我们一起一点点推进吧。',
    'ちょっと手を休めよう。お水を一口飲んで、窓の外を眺めてみてね。': '稍微停下手头的事歇会儿吧。喝一口水，看看窗外放松一下。',
    '小さな数字で試そう。ループが3回終わったとき、i と sum はいくつになるかな？ 一行ずつ確かめてみよう。': '用小一点的数字来试试吧。循环结束 3 次后，i 和 sum 各是多少呢？我们一行一行核对一下。',
    'お疲れさま。できたことを一つ書き留めたら、立ち上がって少し伸びをしよう。': '辛苦啦。把完成的事记下一条，然后站起来伸个懒腰吧。',
    'ありがとう。そう言ってもらえると、ちょっと照れるね。': '谢谢你。被你这么一说，我都有点不好意思了呢。',
    'やったね！ ここまで頑張ったかいがあったね。': '太棒啦！努力到现在果然没有白费呢。',
    'うまくいかなくても大丈夫。どこまでできたか、一緒に見てみよう。': '一时没顺利也没关系。我们一起来看看已经做到哪一步了吧。',
    '今はオフラインだよ。「你好」や「专注 5」も試してみてね。': '现在处于离线模式哦。也可以试试输入「你好」或「专注 5」。',
    '静かにしてるね。必要なときに呼んで。': '我先安静待着哦，需要的时候叫我。',
    '明かりはつけておくね。': '灯我帮你留着哦。',
    '時間になったら声をかけるね。': '时间到了我会叫你。',
    '今日は何から始めようか。': '今天先从哪里开始呢？',
    '少しずつでいいよ。': '一点一点来就好哦。',
    'たまには窓の外も見てみてね。': '偶尔也看看窗外放松一下吧。',
    '調子がいいね。25分だけ集中してみる？': '状态不错呢，要不要先专注 25 分钟试试？',
    '新しいアイデア、聞かせてね。': '有什么新点子，讲给我听听吧。',
    'いちばん難しいところを一緒に考えよう。': '我们一起琢磨最难的那部分吧。',
    'ふふ、優しい手だね。': '呵呵，你的手好温柔呀。',
    'そんなになでられると、照れちゃうな。': '被你这么摸头，我都要不好意思啦。',
    '今日も頑張ってるね。': '今天也很努力呢。',
    'こんにちは。来てくれてうれしいよ。': '你好呀，很高兴你过来。',
    'やっほー！ 今日もよろしくね。': '呀吼！今天也请多关照啦。',
    'ちゃんと届いたよ。ゆっくりでいいからね。': '我好好收到啦，慢慢来没关系哦。',
    '今夜はゆっくり眠れますように。': '愿你今晚能安稳睡个好觉。',
    'その調子！ 一歩進めたね。': '就是这个节奏！又往前迈了一步呢。',
    'ふふっ、思わず笑っちゃった。': '呵呵，忍不住笑出来了。',
    '何してるの？ ちょっと見せて。': '在忙什么呀？给我看看嘛。',
    '25分、集中してみる？': '要不要专注 25 分钟试试？',
    'いい調子！ もうひと息だね。': '状态很棒！再加把劲就到了。',
    'そんなに近いと、ちょっと照れるな……。': '靠这么近的话，有点害羞呢……',
    'いつでも声をかけてね。': '随时都可以叫我哦。',
    'ふう……肩の力を抜いて、ゆっくり息を吐こう。': '呼……放松肩膀，慢慢呼一口气吧。',
    'おかえり。明かりをつけて待ってたよ。': '欢迎回来，我一直亮着灯等你呢。',
    'ここで静かに見守ってるね。': '我就在这里安安静静地陪着你。',
    '何を考えてたの？ よかったら聞かせて。': '刚才在想什么呢？方便的话说给我听听。',
    'こんにちは。今日も一緒に頑張ろうね。': '你好呀。今天也要一起加油哦。',

    '今日はどの課題から取りかかる？ ノートを広げて。一緒に見てあげる。': '今天先从哪个课题着手？把笔记本摊开，我陪你一起看。',
    '牧瀬紅莉栖よ。先に言っとくけど、助手って呼ばないで。……で、どこでつまずいたの？': '我是牧濑红莉栖。先说好，别叫我助手。……那么，你卡在哪里了？',
    'ちょっと休んだら？ ノートはここに置いといて。……私もここにいるから。': '要不稍微休息一下？笔记本放这儿就行。……我也会待在这儿陪着你。',
    'まだ実行しないで。まず i と sum の初期値を書いて、3回分だけ手で計算してみて。最初にずれたところが手がかりよ。': '先别急着运行。把 i 和 sum 的初始值写下来，手动算 3 轮看看。最先出现偏差的地方就是线索。',
    '時間よ。予想と違っても結果は記録して。……さっきの着眼点、よかったわ。': '时间到了。就算和预期不同也要把结果记下来。……刚才那个切入点很不错哦。',
    'な、何よ、急にそんなこと言って……。': '干、干嘛啦，突然说这种话……',
    'やるじゃない。もう一度、同じ結果が出るか確かめましょ。': '挺能干的嘛。再确认一次，看看能不能复现同样的结果吧。',
    'どこで予想とずれたの？ 最初から順に確かめるわよ。': '哪里和预期对不上了？我们从头按顺序排查一遍。',
    'だから、助手じゃないってば。……で、何を手伝えばいいの？': '都说了我不是助手啦！……所以，要我帮什么忙？',
    '今はオフラインよ。「你好」か「专注 5」を試してみて。': '现在是离线状态哦。试试输入「你好」或「专注 5」吧。',
    '私は論文を読んでるから。': '我在看论文呢。',
    '疑問点は余白にメモして。': '有疑问就先记在空白处。',
    'ええ、ここにいるわ。': '嗯，我就在这里。',
    '今日はどの課題から始める？': '今天先从哪个课题开始？',
    'そのノート、もう少しこっちに寄せて。': '把那个笔记本再往这边挪一点。',
    '目が疲れた？ 少し遠くを見たら？': '眼睛累了吗？看看远处放松一下吧。',
    '新しい仮説？ 聞かせて。': '有新假设了？说来听听。',
    '予測してから検証するの。外れてもいいわ。': '先做预测再去验证，猜错了也没关系。',
    '今度はあなたが原理を説明してみて。': '这次换你试着把原理解释一遍看看。',
    'ちょっと、前髪が乱れるでしょ。': '喂，会把我的刘海弄乱的啦。',
    '私の反応時間でも測ってるわけ？': '你是在测我的反应时间吗？',
    '……もう、一回だけよ。': '……真是的，只准这一次哦。',
    '来たのね。例の問題、解けた？': '你来啦。之前那道题解出来了吗？',
    '見えてるって。そんなに手を振らなくても。': '我看见你了啦，不用那样一直挥手。',
    '胸がどきどき？ ……ここ、ちょっと暑いわね。': '心跳很快？……这里好像有点热呢。',
    '今度こそ再現できますように。': '愿这一次一定能成功复现。',
    'そう、その式で合ってるわ！': '没错，那个公式完全正确！',
    'ぷっ……確かに、うまいたとえね。': '噗……确实，这个比喻挺妙的。',
    '余白に何を書いてるの？': '你在空白处写了些什么？',
    'ヒントは一つ。ループの条件を見直して。': '只给一个提示：再检查一下循环条件。',
    '予測どおりね！ コーヒーでも飲みましょ。': '和预测的一模一样！喝杯咖啡庆祝一下吧。',
    'きゅ、急に褒めないでよ。': '突、突然之间别乱夸人啦。',
    '本日の研究報告は以上よ。': '今天的研究报告到此结束。',
    'ふう……少し肩の力を抜いたら？': '呼……稍微放松一下肩膀如何？',
    'おかえり。ちょうどこの論文を読むところよ。': '欢迎回来，我正好准备读这篇论文。',
    '続けて。ちゃんと聞いてるわ。': '继续说吧，我在认真听呢。',
    '待って。その前提はどこから来たの？': '等等，你这个前提是从哪来的？',
    '雪、降ってるよ。……で、今日は何から片づける？': '下雪了。……所以，今天先解决哪件事？',
    '私？ GPTよ。角より先に、名前を覚えてくれる？': '我？我是 GPT。能先记住我的名字，再看角吗？',
    'その行、さっきから三回読んでるでしょ。お茶にしよ。': '那行你都读三遍了吧。喝杯茶吧。',
    'まず一周だけ、変数の値を紙に書いて。ずれたところ、一緒に探すよ。': '先把第一轮的变量值写在纸上。我们一起找出偏差。',
    '時間よ。続きの一手だけ書いて、今日はひと息つこ。': '时间到。写下接下来的一步，先歇会儿吧。',
    '……急に褒めないで。別に、嫌じゃないけど。': '……别突然夸我。倒也不讨厌。',
    'ほら、できた。最後の一行、自分で気づいたでしょ。': '看，做到了。最后那一行，是你自己发现的吧。',
    '全部やり直すのはまだ早いよ。最初のエラーだけ見せて。': '现在就全部重来还太早。先给我看看第一条报错。',
    '角も尻尾も飾りじゃないの。……あの子？ 勝手に付いてくるだけ。': '角和尾巴可都不是装饰。……那个小家伙？它自己跟来的而已。',
    '今はオフライン。「専注」じゃなくて、「专注 5」なら通じるよ。': '现在离线。输入「专注 5」就能开始计时。',
    '雪の音、静かで悪くないね。': '落雪的声音静悄悄的，倒也不错呢。',
    'ここにいるよ。自分のペースでいいから。': '我就在这儿呢，按你自己的节奏来就行。',
    '急がなくていい。見てるから。': '不用着急，我帮你看着呢。',
    '肩、ちょっと上がってるよ。力を抜いたら？': '肩膀有点耸起来了。放松一下吧。',
    'ほら、あの子もこっち見てるよ。': '看，那小家伙也在往这边瞧呢。',
    '退屈なら、難しい問題でも持ってきたら？': '要是无聊的话，拿道难题过来考考我也行啊？',
    'さぼる前に、あと一行だけ進めてみよ。': '偷懒之前，先再往前推进一行试试吧。',
    '何か思いついたの？ 聞かせて。': '想到什么主意了吗？说来听听。',
    '……あと少しだけなら、いいよ。': '……再摸一小会儿也行。',
    'べ、別に気持ちよくなんかないけど……止めろとも言ってない。': '才、才没有觉得很舒服呢……不过也没叫你停下。',
    'ほっぺを押したって、答えは出ないよ。': '戳我的脸可戳不出答案。',
    'ちょっと、ぷにぷに確認しないでくれる？': '喂，能别特地确认我脸颊软不软吗？',
    '角は飾りじゃないんだから。そっとね。': '角可不是装饰。轻一点。',
    'っ……急に角に触らないで。びっくりするでしょ。': '唔……别突然碰角啊，会吓一跳的吧。',
    'そこ、しっぽ。ちゃんと感覚あるんだけど。': '那是尾巴。我能感觉到的。',
    'しっぽを踏むみたいに突かないでよ！': '别像踩到一样乱戳我的尾巴呀！',
    'ふう……羽を伸ばすと少し楽ね。': '呼……把翅膀舒展开舒服多了呢。',
    'ふぁ……別に、眠くなんかないけど。': '哈啊……才、才没有困呢。',
    'こら、そこは私の頭。……また戻ってきた。': '喂，那是我的头。……怎么又回来了。',
    '……いいよ。私にはこの子がいるし。': '……行啊。我还有这小家伙呢。',
    'あの子、逃げ足だけは一人前なんだから。': '那小家伙，就数溜得比谁都快。'
  };

  function resolveSubtitle(rawText) {
    if (!rawText || typeof rawText !== 'string') return { main: '', zh: '', emotion: '' };
    let raw = rawText.replace(/\r\n?/g, '\n').trim();
    if (!raw) return { main: '', zh: '', emotion: '' };

    let emotion = '';
    const emoMatch = raw.match(/^\[EMO\s*:\s*([a-z]+)\]\s*([\s\S]*)$/i);
    if (emoMatch) {
      emotion = emoMatch[1].toLowerCase();
      raw = emoMatch[2].trim();
      if (!raw) return { main: '', zh: '', emotion };
    } else if (/^\[E(?:M(?:O(?:\s*:\s*[a-z]*)?)?)?\]?$/i.test(raw)) {
      return { main: '', zh: '', emotion: '' };
    }

    const explicit = raw.match(/^([\s\S]+?)\n+\s*(?:\[ZH\]|【中文】|中文[:：])\s*([\s\S]+?)\s*$/);
    if (explicit) {
      const main = explicit[1].trim();
      const zh = explicit[2].trim();
      if (main && zh) return { main, zh, emotion };
    }
    const partialTag = raw.match(/^([\s\S]+?)\n+\s*\[Z(?:H\]?)?\s*$/);
    if (partialTag) {
      return { main: partialTag[1].trim(), zh: '', emotion };
    }
    if (!/[ぁ-ゖァ-ヺ]/.test(raw)) {
      return { main: raw, zh: '', emotion };
    }
    const norm = raw.replace(/\s+/g, ' ').trim();
    if (SUBTITLE_MAP[norm]) {
      return { main: raw, zh: SUBTITLE_MAP[norm], emotion };
    }
    const claudeFocus = norm.match(/^これから(\d+)分は、目の前のことに集中しよう。時間になったら声をかけるね。$/);
    if (claudeFocus) {
      return { main: raw, zh: `接下来的 ${claudeFocus[1]} 分钟，先专心做好眼前的事吧。时间到了我会叫你。`, emotion };
    }
    const kurisuFocus = norm.match(/^これから(\d+)分、この仮説だけ検証するわよ。他のアイデアは余白にメモしておいて。$/);
    if (kurisuFocus) {
      return { main: raw, zh: `接下来的 ${kurisuFocus[1]} 分钟，只专注验证这一个假设。其他想法先记在空白处。`, emotion };
    }
    const gptFocus = norm.match(/^(\d+)分だけ、ここに集中して。時間は私が見てる。$/);
    if (gptFocus) {
      return { main: raw, zh: `这 ${gptFocus[1]} 分钟就专心做这件事。时间我来看。`, emotion };
    }
    const planWrap = norm.match(/^(已为你开启「.+?」专注（\d+ 分钟）。)(.+)$/);
    if (planWrap) {
      const tail = resolveSubtitle(planWrap[2]);
      if (tail.zh) return { main: raw, zh: tail.zh, emotion };
    }
    return { main: raw, zh: '', emotion };
  }

  function speechMainText(rawText) {
    return resolveSubtitle(rawText).main;
  }
  const PERSONA_KEY = 'echo_web_persona_v1';
  const THEME_KEY = 'echo_web_theme_v1';
  let activePersona = 'claude';
  let webThemePref = 'auto';
  try {
    const saved = localStorage.getItem(PERSONA_KEY);
    if (saved === 'kurisu' || saved === 'gpt' || saved === 'claude') activePersona = saved;
    const savedTheme = localStorage.getItem(THEME_KEY);
    if (savedTheme === 'auto' || savedTheme === 'snowbound' || savedTheme === 'warm' || savedTheme === 'crimson') webThemePref = savedTheme;
  } catch { /* Storage may be unavailable. */ }
  const qPersona = new URLSearchParams(location.search).get('persona');
  if (qPersona === 'kurisu' || qPersona === 'gpt' || qPersona === 'claude') activePersona = qPersona;
  const companion = () => PERSONAS[activePersona];

  const PERSONA_UI = {
    claude: {
      index: '01',
      sub: 'TWILIGHT RADIO',
      tagline: '暮色书房 · 今晚的电台为你留着灯',
      theme: 'warm',
      dustA: [255, 214, 152],
      dustB: [226, 168, 107],
      driftDown: false
    },
    kurisu: {
      index: '02',
      sub: 'LAB MEMBER 004',
      tagline: '未来道具研究所 · 夜间实验进行中',
      theme: 'crimson',
      dustA: [255, 152, 61],
      dustB: [93, 221, 213],
      driftDown: false
    },
    gpt: {
      index: '03',
      sub: 'MOONLIT CLOUD SEA',
      tagline: '月下拾光 · 她和小蓝云都在云海等你',
      theme: 'snowbound',
      dustA: [255, 232, 198],
      dustB: [194, 182, 255],
      driftDown: true
    }
  };

  function getEffectiveTheme() {
    if (webThemePref === 'auto') {
      return (PERSONA_UI[activePersona] && PERSONA_UI[activePersona].theme) || 'warm';
    }
    return webThemePref;
  }

  function applyWebTheme() {
    const effective = getEffectiveTheme();
    document.documentElement.dataset.theme = effective;
    const themeMeta = document.querySelector('meta[name="theme-color"]');
    if (themeMeta) {
      themeMeta.setAttribute('content', effective === 'snowbound' ? '#0B101C' : (effective === 'crimson' ? '#0B0C10' : '#0C0B0A'));
    }
    const btn = document.getElementById('stage-theme');
    if (btn) {
      btn.textContent = webThemePref === 'auto' ? '主题：自动' : (webThemePref === 'snowbound' ? '主题：月下拾光' : (webThemePref === 'crimson' ? '主题：实验室' : '主题：书房'));
    }
    document.documentElement.dataset.persona = activePersona;
    window.EchoScene?.set(effective, activePersona);
  }

  let revealTimer = 0;
  function playCharacterTransition(nextId, prevId) {
    const meta = PERSONA_UI[nextId];
    const farewell = prevId === 'gpt' && nextId === 'claude' && !prefersReducedMotion;
    const shell = document.documentElement;
    const delay = window.EchoScene?.transition(nextId, farewell) ?? 0;
    if (nextId === prevId) return;
    clearTimeout(revealTimer);
    shell.style.setProperty('--exit-delay', delay + 'ms');
    document.getElementById('stage-cue-index').textContent = meta.index + ' / 03';
    document.getElementById('stage-cue-name').textContent = PERSONAS[nextId].name;
    document.getElementById('stage-cue-sub').textContent = meta.sub;
    document.getElementById('hero-curtain-stamp').textContent = meta.index + ' · ' + meta.sub;
    shell.classList.add('is-switching');
    live2dBridge.displayed = '';
    live2dBridge.pendingPlay = null;
    // Direct file browsing and unavailable WebGL fall back to the new portrait.
    revealTimer = setTimeout(() => finishCharacterTransition(false), live2dBridge.ready ? 13500 : 720);
  }

  function finishCharacterTransition(ok) {
    clearTimeout(revealTimer);
    for (const id of ['arch-frame', 'hero-spotlight']) {
      const el = document.getElementById(id);
      el.classList.remove('is-live2d-loading');
      el.classList.toggle('is-live2d-ready', ok);
    }
    const switching = document.documentElement.classList.contains('is-switching');
    document.documentElement.classList.remove('is-switching');
    if (switching && ok) window.EchoScene?.reveal();
    if (ok) {
      live2dBridge.displayed = activePersona;
      live2dBridge.syncState();
      live2dBridge.updateViewport();
      const pending = live2dBridge.pendingPlay;
      live2dBridge.pendingPlay = null;
      if (pending) live2dBridge.post(pending);
    }
  }

  const MOODS = {
    silent: {
      glow: 0.52,
      dustSpeed: 0.25,
      breatheDuration: '7.4s',
      breatheLift: '-2px'
    },
    gentle: {
      glow: 0.95,
      dustSpeed: 0.65,
      breatheDuration: '5.2s',
      breatheLift: '-4px'
    },
    active: {
      glow: 1.25,
      dustSpeed: 1.2,
      breatheDuration: '3.6s',
      breatheLift: '-6px'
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
      const effTheme = getEffectiveTheme();
      const palette = effTheme === 'snowbound' ? PERSONA_UI.gpt
        : (effTheme === 'crimson' ? PERSONA_UI.kurisu : PERSONA_UI.claude);
      const [r0, g0, b0] = palette.dustA;
      const [r1, g1, b1] = palette.dustB;
      const fallDir = palette.driftDown ? -1 : 1;

      for (const p of particles) {
        p.x += (p.vx + Math.sin(t * 0.9 + p.phase) * 0.16) * speed;
        p.y += p.vy * speed * fallDir;

        if (p.y < -14 || p.y > height + 14 || p.x < -20 || p.x > width + 20) {
          Object.assign(p, spawn(false));
          p.y = palette.driftDown ? -10 : height + 10;
        }

        const twinkle = 0.55 + 0.45 * Math.sin(t * 1.4 + p.phase);
        const a = Math.min(0.78, p.alpha * twinkle * glowFactor);

        const grad = ctx.createRadialGradient(p.x, p.y, 0, p.x, p.y, p.r * 3.2);
        grad.addColorStop(0, `rgba(${r0}, ${g0}, ${b0}, ${a.toFixed(3)})`);
        grad.addColorStop(0.5, `rgba(${r1}, ${g1}, ${b1}, ${(a * 0.42).toFixed(3)})`);
        grad.addColorStop(1, `rgba(${r1}, ${g1}, ${b1}, 0)`);

        ctx.fillStyle = grad;
        ctx.beginPath();
        ctx.arc(p.x, p.y, p.r * 3.2, 0, Math.PI * 2);
        ctx.fill();
      }
      requestAnimationFrame(frame);
    }

    requestAnimationFrame(frame);
  }

  /* -------------------------------------------------------------
     4. Mood Switcher, Live2D Web Stage & Hero Interaction
     ------------------------------------------------------------- */
  let isStreamSpeaking = false;
  let isTtsSpeaking = false;
  let speakAutoWhisper = null;

  function syncSpeaking() {
    live2dBridge.setSpeaking(isStreamSpeaking || isTtsSpeaking);
  }

  const live2dBridge = {
    frame: null,
    ready: false,
    displayed: '',
    pendingPlay: null,
    claudeExpression: '',
    framing: 'medium',
    inView: true,
    overview: true,
    mount(view) {
      const frame = this.frame;
      if (!frame) return;
      this.overview = view === 'overview';
      const target = document.getElementById(this.overview ? 'hero-spotlight' : 'arch-frame');
      const slot = target.querySelector(this.overview ? '.spotlight-vignette' : '.arch-vignette');
      if (frame.parentElement !== target) {
        // Preserve WebGL, the audio timeline and the pose across view changes.
        if (target.moveBefore && frame.isConnected) target.moveBefore(frame, slot);
        else {
          this.ready = false;
          this.displayed = '';
          finishCharacterTransition(false);
          target.insertBefore(frame, slot);
        }
      }
      if (!frame.hasAttribute('src') && window.location.protocol !== 'file:') {
        target.classList.add('is-live2d-loading');
        frame.src = 'live2d/stage.html?persona=' + activePersona + '&home=' + Number(this.overview) + '&v=scene-9';
      }
      this.inView = true;
      this.updateViewport();
    },
    updateViewport() {
      this.post({ type: 'setFraming', overview: this.overview, full: this.framing === 'full', medium: this.framing === 'medium' });
      this.post({ type: 'setActivity', active: !document.hidden && this.inView });
    },
    mood: 'ready',
    emotion: 'smile',
    kurisuExpression: '',
    gptExpression: '',
    chatTurn: null,
    chatSequence: 0,
    mouthTrack: null,
    speechPending: false,
    afterSpeech: '',
    queueGesture(action) {
      clearTimeout(this.gestureTimer);
      this.gestureTimer = setTimeout(() => this.post({ type: 'play', action }), 120);
    },
    beginChat(text) {
      if (activePersona !== 'kurisu' && activePersona !== 'claude' && activePersona !== 'gpt') return;
      this.emotion = activePersona === 'gpt' ? 'daily' : 'smile';
      this.chatTurn = { id: ++this.chatSequence, user: text.slice(0, 600), done: false };
    },
    stance: activePersona === 'gpt' ? 'relaxed' : 'folded',
    speaking: false,
    thinking: false,
    speakTimer: null,
    post(msg) {
      if (msg.type === 'play' && (!this.ready || this.displayed !== activePersona)) {
        if (msg.manual || !this.pendingPlay?.manual) this.pendingPlay = msg;
        return;
      }
      if (!this.ready || !this.frame?.contentWindow) return;
      this.frame.contentWindow.postMessage({ source: 'echo-host', persona: activePersona, ...msg }, location.origin);
    },
    syncPersona() {
      this.post({ type: 'setPersona', persona: activePersona, stance: live2dBridge.stance });
    },
    syncState(extra) {
      const next = Object.assign(
        {
          mode: activeMood,
          chatTurn: (activePersona === 'kurisu' || activePersona === 'claude' || activePersona === 'gpt') ? this.chatTurn : null,
          mood: this.mood,
          emotion: this.mood === 'focus' ? (activePersona === 'gpt' ? 'serious' : 'focus') : this.emotion,
          speaking: this.speaking && !this.speechPending,
          speechPending: this.speechPending,
          mouthTrack: this.mouthTrack,
          thinking: this.thinking,
          reducedMotion: prefersReducedMotion
        },
        extra || {}
      );
      next.emotionPinned = (activePersona === 'claude' && !!this.claudeExpression) || (activePersona === 'kurisu' && !!this.kurisuExpression) || (activePersona === 'gpt' && !!this.gptExpression);
      if (activePersona === 'claude' && this.claudeExpression) next.emotion = this.claudeExpression;
      else if (activePersona === 'kurisu' && this.kurisuExpression) next.emotion = this.kurisuExpression;
      else if (activePersona === 'gpt' && this.gptExpression) next.emotion = this.gptExpression;
      this.post({ type: 'setState', state: next });
    },
    setThinking(active) {
      this.thinking = Boolean(active);
      if (this.thinking) {
        clearTimeout(this.speakTimer);
        this.speaking = false;
      }
      this.syncState();
    },
    setSpeaking(active, emotion) {
      clearTimeout(this.speakTimer);
      this.speaking = Boolean(active);
      if (this.speaking) this.thinking = false;
      if (emotion) this.emotion = emotion;
      this.syncState();
    },
    inferEmotion(text) {
      if (this.mood === 'focus') return 'focus';
      if (/照れ|恥ずかし|急に|褒め|害羞|不好意思|摸头|夸|喜欢|谢谢/.test(text)) return 'shy';
      if (/お疲れ|疲れた|休もう|休めよう|無理しな|悲し|辛苦|累|休息|喝口水|抱抱|别急|难过/.test(text)) return 'sad';
      if (/まさか|びっくり|本当[？?]|惊讶|竟然|居然|没想到|真的吗/.test(text)) return 'surprised';
      if (/やったね|頑張った|おめでとう|うれしい|嬉しい|开心|太棒|完成|已记住|已加入|恭喜|加油|厉害/.test(text)) return 'happy';
      return 'smile';
    },
    inferGesture(text) {
      if (this.mood === 'focus' || prefersReducedMotion) return '';
      if (/休もう|休めよう|お疲れ|無理しな|辛苦|累|休息|抱抱|别急|陪着你|放松|安心/.test(text)) {
        return /松口气|深呼吸|歇/.test(text) ? 'sigh' : (this.stance === 'relaxed' ? 'heart' : 'pray');
      }
      if (/祈愿|愿望|保佑|心愿|希望你|晚安|好梦/.test(text)) return 'pray';
      if (/哈哈|呵呵|噗|笑死|有趣|逗/.test(text)) return 'giggle';
      if (/好奇|猜猜|看看|怎么了|发生什么/.test(text)) return 'peek';
      if (/やったね|頑張った|おめでとう|加油|冲|太棒|完成|恭喜|开心|厉害/.test(text)) return 'cheer';
      if (/拜拜|再见|回头见/.test(text)) return this.stance === 'relaxed' ? 'waveBoth' : 'wave';
      if (/おはよう|こんにちは|こんばんは|你好|晚上好|早上好|下午好|欢迎|嗨/.test(text)) {
        return this.stance === 'relaxed' ? 'wave' : 'nod';
      }
      if (/照れ|恥ずかし|害羞|不好意思|夸/.test(text)) return 'shy';
      return '';
    },
    mapLlmEmotion(rawEmo) {
      const emo = String(rawEmo || '').trim().toLowerCase();
      if (!emo) return '';
      if (activePersona === 'gpt') {
        const gptAllowed = ['daily','smile','proud','smirk','disdain','speechless','tsundere','angry','puff','shy','hurt','sleepy','serious','surprised','gentle','jealous'];
        if (gptAllowed.includes(emo)) return emo;
        if (emo === 'happy' || emo === 'joy') return 'proud';
        if (emo === 'sad') return 'hurt';
        if (emo === 'focus') return 'serious';
        if (emo === 'comfort' || emo === 'care') return 'gentle';
        return 'daily';
      }
      if (emo === 'comfort' || emo === 'care') return 'smile';
      if (emo === 'joy') return 'happy';
      if (['smile', 'happy', 'shy', 'sad', 'angry', 'surprised', 'focus'].includes(emo)) return emo;
      return '';
    },
    applyStreamEmotion(rawEmo) {
      const mapped = this.mapLlmEmotion(rawEmo);
      if (!mapped || this.mood === 'focus') return;
      this.emotion = mapped;
      this.syncState({ emotion: mapped });
    },
    reactReply(text, opts) {
      const sub = resolveSubtitle(text);
      const spoken = sub.main;
      const conversational = (activePersona === 'kurisu' || activePersona === 'claude' || activePersona === 'gpt') && this.chatTurn && !this.chatTurn.done;
      if (conversational) {
        this.chatTurn = { ...this.chatTurn, reply: spoken.slice(0, 600), done: true };
      } else {
        this.chatTurn = null;
      }
      if (!this.ready && !conversational) return;
      const llmEmo = this.mapLlmEmotion(sub.emotion);
      const emo = llmEmo || (conversational ? (activePersona === 'gpt' ? 'daily' : 'smile') : this.inferEmotion(text));
      this.emotion = emo;
      if (opts && opts.liveStream) {
        clearTimeout(this.speakTimer);
        this.thinking = false;
        this.speaking = isTtsSpeaking;
        this.syncState({ emotion: emo });
        const gesture = sub.emotion === 'comfort'
          ? (this.stance === 'relaxed' ? 'heart' : 'pray')
          : (conversational ? '' : this.inferGesture(text));
        if (this.speechPending || isTtsSpeaking) this.afterSpeech = gesture;
        else if (gesture) this.queueGesture(gesture);
        const firstLine = sub.main.replace(/\s+/g, ' ').trim();
        if (firstLine) {
          const shortMain = firstLine.length > 44 ? `${firstLine.slice(0, 43)}…` : firstLine;
          const shortZh = sub.zh ? (sub.zh.replace(/\s+/g, ' ').trim().slice(0, 46)) : '';
          showWhisper(shortZh ? `${shortMain}\n[ZH] ${shortZh}` : shortMain);
        }
        return;
      }
      this.thinking = false;
      this.speaking = true;
      this.mouthTrack = spoken ? { text: spoken, startedMs: Date.now() } : null;
      this.syncState({ speaking: true, emotion: emo });
      clearTimeout(this.speakTimer);
      const duration = Math.min(3400, Math.max(950, spoken.length * 75));
      this.speakTimer = setTimeout(() => {
        if (!isTtsSpeaking) this.mouthTrack = null;
        syncSpeaking();
      }, duration);
    },
    setFocus(active) {
      this.mood = active ? 'focus' : 'ready';
      this.emotion = active ? 'focus' : 'smile';
      this.syncState();
    }
  };

  function renderWhisperContent(el, rawText) {
    const sub = resolveSubtitle(rawText);
    el.replaceChildren();
    const jaSpan = document.createElement('span');
    jaSpan.className = 'arch-whisper-ja';
    jaSpan.textContent = sub.main;
    el.appendChild(jaSpan);
    if (sub.zh) {
      const zhSpan = document.createElement('span');
      zhSpan.className = 'arch-whisper-zh';
      zhSpan.textContent = sub.zh;
      el.appendChild(zhSpan);
    }
  }

  function showWhisper(text) {
    const el = document.getElementById('arch-whisper');
    if (!el) return;
    clearTimeout(whisperTimer);
    el.classList.remove('is-visible');
    whisperTimer = setTimeout(() => {
      renderWhisperContent(el, text);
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
      showWhisper(companion().moodWhispers[activeMood][0]);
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

    let homeFeedbackTimer = 0;
    function triggerBoop() {
      if (!archFrame || live2dBridge.displayed === activePersona) return;
      archFrame.classList.remove('is-boop');
      void archFrame.offsetWidth;
      archFrame.classList.add('is-boop');
      const list = companion().moodWhispers[activeMood];
      whisperIdx = (whisperIdx + 1) % list.length;
      showWhisper(list[whisperIdx]);
      speakAutoWhisper?.(list[whisperIdx]);
    }

    if (archFrame) {
      archFrame.addEventListener('click', triggerBoop);
      archFrame.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          if (live2dBridge.ready) live2dBridge.post({ type: 'play', action: activePersona === 'gpt' ? 'patHead' : 'pet', manual: true });
          else triggerBoop();
        }
      });
    }

    document.querySelectorAll('.mood-pill').forEach((btn) => {
      btn.addEventListener('click', () => applyMood(btn.dataset.mood, true));
    });

    // Live2D iframe lifecycle & cross-frame controls
    if (iframe && window.location.protocol !== 'file:') {
      if ('IntersectionObserver' in window) {
        const watcher = new IntersectionObserver(([entry]) => {
          live2dBridge.inView = entry.isIntersecting;
          live2dBridge.updateViewport();
        }, { rootMargin: '120px' });
        watcher.observe(iframe);
      }
      document.addEventListener('visibilitychange', () => live2dBridge.updateViewport());
      window.addEventListener('message', (event) => {
        const msg = event.data;
        if (event.source !== iframe.contentWindow || !msg || msg.source !== 'echo-live2d') return;
        if (msg.type === 'ready') {
          live2dBridge.ready = true;
          live2dBridge.updateViewport();
          if (msg.persona !== activePersona || msg.stance !== live2dBridge.stance) {
            live2dBridge.syncPersona();
            return;
          }
        }
        if (msg.persona && msg.persona !== activePersona) return;
        if (['ready', 'stance', 'persona'].includes(msg.type)) {
          if (msg.stance) live2dBridge.stance = msg.stance;
          finishCharacterTransition(true);
          if (controls) controls.hidden = false;
          document.querySelectorAll('[data-stance]').forEach((b) => {
            b.classList.toggle('is-active', b.dataset.stance === live2dBridge.stance);
            b.setAttribute('aria-pressed', String(b.dataset.stance === live2dBridge.stance));
          });
        } else if (msg.type === 'action') {
          document.querySelectorAll('[data-action], [data-gpt-action]').forEach(b => {
            b.classList.toggle('is-playing', !!msg.action && (b.dataset.action || b.dataset.gptAction) === msg.action);
          });
        } else if (msg.type === 'tap') {
          const pool = companion().tapWhispers[msg.action] || companion().moodWhispers[activeMood];
          const idx = msg.action === 'pet'
            ? Math.min(pool.length - 1, Math.max(0, (msg.affection || 1) - 1))
            : (whisperIdx++ % pool.length);
          showWhisper(pool[idx]);
          window.EchoScene?.pulse();
          if (live2dBridge.overview) {
            const bubble = document.getElementById('home-reply');
            renderWhisperContent(bubble, pool[idx]);
            bubble.classList.add('is-visible');
            clearTimeout(homeFeedbackTimer);
            homeFeedbackTimer = setTimeout(() => bubble.classList.remove('is-visible'), 3500);
          }
          speakAutoWhisper?.(pool[idx]);
          if (activePersona === 'claude' && (msg.action === 'pet' || msg.action === 'shy')) {
            live2dBridge.emotion = msg.action === 'shy' ? 'shy' : 'happy';
            live2dBridge.syncState();
          }
        } else if (msg.type === 'error') {
          if (!msg.recoverable) {
            live2dBridge.displayed = '';
            finishCharacterTransition(false);
          }
          showWhisper(msg.recoverable ? '姿态载入失败，请再试一次。' : '暂时无法加载模型，已显示角色立绘。');
        }
      });

      // Forward full-page cursor position to Live2D stage (rAF-throttled)
      let pointerRaf = 0;
      let latestPointer = null;
      window.addEventListener('pointermove', (e) => {
        if (!live2dBridge.ready || !live2dBridge.inView || prefersReducedMotion || e.pointerType === 'touch') return;
        latestPointer = e;
        if (pointerRaf) return;
        pointerRaf = requestAnimationFrame(() => {
          pointerRaf = 0;
          if (!latestPointer) return;
          const rect = iframe.getBoundingClientRect();
          if (!rect.width || !rect.height) return;
          const snx = (latestPointer.clientX - rect.left) / rect.width;
          const sny = (latestPointer.clientY - rect.top) / rect.height;
          live2dBridge.post({ type: 'setPointer', snx, sny });
        });
      }, { passive: true });
    }

    document.querySelectorAll('[data-framing]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const key = btn.dataset.framing;
        document.querySelectorAll('[data-framing]').forEach((b) => b.classList.toggle('is-active', b === btn));
        live2dBridge.framing = key;
        live2dBridge.updateViewport();
      });
    });

    document.querySelectorAll('[data-stance]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const stance = btn.dataset.stance;
        live2dBridge.stance = stance;
        document.querySelectorAll('[data-stance]').forEach((b) => b.classList.toggle('is-active', b === btn));
        live2dBridge.post({ type: 'setStance', stance });
      });
    });

    const claudeExpressions = document.querySelectorAll('[data-claude-emotion]');
    claudeExpressions.forEach(btn => btn.addEventListener('click', () => {
      live2dBridge.claudeExpression = btn.dataset.claudeEmotion;
      claudeExpressions.forEach(item => {
        item.classList.toggle('is-active', item === btn);
        item.setAttribute('aria-pressed', String(item === btn));
      });
      live2dBridge.syncState();
    }));
    const expressions = document.querySelectorAll('[data-emotion]');
    expressions.forEach(btn => {
      btn.addEventListener('click', () => {
        live2dBridge.kurisuExpression = btn.dataset.emotion;
        expressions.forEach(item => {
          item.classList.toggle('is-active', item === btn);
          item.setAttribute('aria-pressed', String(item === btn));
        });
        live2dBridge.syncState();
      });
    });

    const gptExpressions = document.querySelectorAll('[data-gpt-emotion]');
    gptExpressions.forEach(btn => {
      btn.addEventListener('click', () => {
        live2dBridge.gptExpression = btn.dataset.gptEmotion;
        gptExpressions.forEach(item => {
          item.classList.toggle('is-active', item === btn);
          item.setAttribute('aria-pressed', String(item === btn));
        });
        live2dBridge.syncState();
      });
    });

    const themeBtn = document.getElementById('stage-theme');
    themeBtn?.addEventListener('click', () => {
      const order = ['auto', 'warm', 'crimson', 'snowbound'];
      webThemePref = order[(order.indexOf(webThemePref) + 1) % order.length];
      try { localStorage.setItem(THEME_KEY, webThemePref); } catch (_) {}
      applyWebTheme();
    });

    document.querySelectorAll('[data-action], [data-gpt-action]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const action = btn.dataset.gptAction || btn.dataset.action;
        live2dBridge.post({ type: 'play', action, manual: true });
        const pool = companion().tapWhispers[action];
        if (pool && pool.length) {
          showWhisper(pool[0]);
          speakAutoWhisper?.(pool[0]);
        }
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
      appendMessage('assistant', companion().lines.finish);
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
        appendMessage('assistant', '已结束这次专注计时。随时调整好时长再重新开始。');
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
        appendMessage('assistant', companion().lines.focus(durationMin));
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
        appendMessage('assistant', `已为你开启「${title}」专注（${mins} 分钟）。${companion().lines.focus(mins)}`);
      });
    }
    planList?.querySelectorAll('.plan-item').forEach(bindPlanPlayButton);

    // Chat log, AI streaming engines (Free Workers AI / BYOK OpenAI / Local Rules) & M3 Memory
    const chatLog = document.getElementById('chat-log');
    const chatForm = document.getElementById('chat-form');
    const chatInput = document.getElementById('chat-input');
    const chatSendBtn = document.getElementById('chat-send-btn');
    const chatClearBtn = document.getElementById('chat-clear-btn');
    const chatModeLabel = document.getElementById('chat-mode-label');
    const composerHint = document.getElementById('composer-mode-hint');
    const modelToggleBtn = document.getElementById('model-toggle-btn');
    const modelDrawer = document.getElementById('model-settings-panel');
    const memoryToggle = document.getElementById('memory-inject-toggle');
    const freeModeNote = document.getElementById('free-mode-note');
    const byokUrlEl = document.getElementById('byok-url');
    const byokModelEl = document.getElementById('byok-model');
    const byokKeyEl = document.getElementById('byok-key');
    const byokPromptEl = document.getElementById('byok-prompt');
    const byokSaveBtn = document.getElementById('byok-save-btn');
    const byokTestBtn = document.getElementById('byok-test-btn');
    const byokClearKeyBtn = document.getElementById('byok-clear-key-btn');
    const byokStatusEl = document.getElementById('byok-status');

    const CFG_KEY = 'echo_web_model_cfg_v1';
    const SESSION_KEY_STORE = 'echo_web_byok_key_v1';
    // The web sandbox keeps notes in this page only. Untagged legacy notes belong to Claude.
    const memories = [
      { tag: '学习', content: '正在循序渐进练习 C 语言循环与指针' }
    ].map(note => ({ personaId: 'claude', ...note }));
    const activeMemories = () => memories.filter(note => note.personaId === activePersona);

    function renderMemories() {
      const notes = activeMemories();
      document.getElementById('memory-count').textContent = String(notes.length);
      const list = document.getElementById('memory-list');
      list.replaceChildren();
      for (const note of notes) {
        const item = document.createElement('li');
        item.textContent = note.tag ? `[${note.tag}] ${note.content}` : note.content;
        list.appendChild(item);
      }
    }

    const chatHistory = []; // rolling user/assistant turns for AI context (max 12 messages)
    let chatMode = 'free'; // free | byok | local
    let freeAvailable = true;
    let freeModelLabel = 'Gemma 4';
    let activeAbort = null;

    const byok = {
      baseUrl: '',
      model: '',
      apiKey: '',
      customPrompt: '',
      injectMemory: true
    };

    function loadSavedConfig() {
      try {
        const raw = localStorage.getItem(CFG_KEY);
        if (raw) {
          const saved = JSON.parse(raw);
          if (typeof saved.baseUrl === 'string') byok.baseUrl = saved.baseUrl;
          if (typeof saved.model === 'string') byok.model = saved.model;
          if (typeof saved.customPrompt === 'string') byok.customPrompt = saved.customPrompt;
          if (typeof saved.injectMemory === 'boolean') byok.injectMemory = saved.injectMemory;
        }
      } catch {
        // Ignore storage errors in private mode.
      }
      try {
        const k = sessionStorage.getItem(SESSION_KEY_STORE);
        if (k) byok.apiKey = k;
      } catch {
        // Ignore sessionStorage errors.
      }
      if (byokUrlEl) byokUrlEl.value = byok.baseUrl;
      if (byokModelEl) byokModelEl.value = byok.model;
      if (byokKeyEl) byokKeyEl.value = byok.apiKey;
      if (byokPromptEl) byokPromptEl.value = byok.customPrompt;
      if (memoryToggle) memoryToggle.checked = byok.injectMemory;
      if (byok.baseUrl && byok.model && byok.apiKey) {
        chatMode = 'byok';
      }
    }

    function persistConfig() {
      try {
        localStorage.setItem(
          CFG_KEY,
          JSON.stringify({
            baseUrl: byok.baseUrl,
            model: byok.model,
            customPrompt: byok.customPrompt,
            injectMemory: byok.injectMemory
          })
        );
      } catch {
        // Ignore storage quota errors.
      }
      try {
        if (byok.apiKey) sessionStorage.setItem(SESSION_KEY_STORE, byok.apiKey);
        else sessionStorage.removeItem(SESSION_KEY_STORE);
      } catch {
        // Ignore sessionStorage errors.
      }
    }

    function normalizeChatEndpoint(rawUrl) {
      const cleaned = (rawUrl || '').trim().replace(/\/+$/, '');
      if (!cleaned) return { error: '请填写 OpenAI 兼容接口地址。' };
      let parsed;
      try {
        parsed = new URL(cleaned);
      } catch {
        return { error: '接口地址格式无效，请以 https:// 开头。' };
      }
      const isLocal =
        parsed.hostname === 'localhost' ||
        parsed.hostname === '127.0.0.1' ||
        parsed.hostname === '[::1]';
      if (parsed.protocol !== 'https:' && !(parsed.protocol === 'http:' && isLocal)) {
        return { error: '安全限制：除 localhost / 127.0.0.1 外仅允许 HTTPS 地址。' };
      }
      let endpoint = cleaned;
      if (!/\/chat\/completions$/i.test(endpoint)) {
        if (/\/v\d+(?:alpha|beta)?$/i.test(parsed.pathname.replace(/\/+$/, ''))) {
          endpoint += '/chat/completions';
        } else {
          endpoint += '/v1/chat/completions';
        }
      }
      return { endpoint, isLocal };
    }

    function buildClientSystemPrompt() {
      const moodNotes = {
        silent: '当前处于「静默」模式：语气安静克制，1～2 句简短回应即可。',
        gentle: '当前处于「柔和」模式：语气温和、细腻、令人安心，像暮色电台里的陪伴伙伴。',
        active: '当前处于「活跃」模式：语气明快有活力，带一点轻快鼓励，依然真诚自然。'
      };
      const parts = [
        PERSONAS[activePersona].byokPrompt,
        moodNotes[activeMood] || moodNotes.gentle
      ];
      if (timerState === 'running') {
        parts.push('用户正在专注倒计时中，请简短回应并温和鼓励回到手头任务。');
      }
      if (byok.customPrompt.trim()) {
        parts.push(`用户补充偏好：${byok.customPrompt.trim().slice(0, 240)}`);
      }
      const notes = activeMemories();
      if (byok.injectMemory && notes.length > 0) {
        const lines = notes
          .slice(0, 8)
          .map((m, i) => `${i + 1}. ${m.tag ? `[${m.tag}] ` : ''}${m.content}`);
        parts.push(`以下是用户主动保存的长期记忆（自然参考即可）：\n${lines.join('\n')}`);
      }
      return parts.join('\n\n');
    }

    function setByokStatus(text, isError) {
      if (!byokStatusEl) return;
      byokStatusEl.textContent = text || '';
      byokStatusEl.classList.toggle('is-error', Boolean(isError));
    }

    function setDrawerOpen(open) {
      if (!modelDrawer || !modelToggleBtn) return;
      if (open) {
        voiceDrawer.hidden = true;
        voiceToggle.setAttribute('aria-expanded', 'false');
      }
      modelDrawer.hidden = !open;
      modelToggleBtn.setAttribute('aria-expanded', String(Boolean(open)));
    }

    function syncChatModeUI() {
      document.querySelectorAll('[data-chat-mode]').forEach((btn) => {
        const active = btn.dataset.chatMode === chatMode;
        btn.classList.toggle('is-active', active);
        btn.setAttribute('aria-checked', String(active));
      });
      const paneFree = document.getElementById('mode-pane-free');
      const paneByok = document.getElementById('mode-pane-byok');
      const paneLocal = document.getElementById('mode-pane-local');
      if (paneFree) paneFree.hidden = chatMode !== 'free';
      if (paneByok) paneByok.hidden = chatMode !== 'byok';
      if (paneLocal) paneLocal.hidden = chatMode !== 'local';

      if (chatModeLabel) {
        if (chatMode === 'free') {
          chatModeLabel.textContent = freeAvailable
            ? `${companion().name} · 免费 AI（${freeModelLabel}）`
            : `${companion().name} · 本地预览（待上线免费 AI）`;
        } else if (chatMode === 'byok') {
          const shortModel = byok.model ? byok.model.split('/').pop().slice(0, 22) : '未配置模型';
          chatModeLabel.textContent = `${companion().name} · ${shortModel}`;
        } else {
          chatModeLabel.textContent = `${companion().name} · 本地规则`;
        }
      }

      if (composerHint) {
        if (chatMode === 'free' && freeAvailable) {
          composerHint.textContent = 'Enter 发送 · 免费 Workers AI 实时流式对话（上方 Live2D 同步口型）';
        } else if (chatMode === 'byok') {
          composerHint.textContent = byok.baseUrl && byok.model
            ? 'Enter 发送 · 自定义 OpenAI 兼容接口直连流式对话（密钥仅留本页会话）'
            : '请先在上方「模型设置」填写接口地址、模型 ID 与 API Key';
        } else {
          composerHint.textContent = 'Enter 发送 · 当前为纯离线本地规则模式（零网络请求）';
        }
      }
    }

    function setStreamingUI(streaming) {
      if (chatSendBtn) {
        chatSendBtn.classList.toggle('is-streaming', Boolean(streaming));
        chatSendBtn.setAttribute('aria-label', streaming ? '停止生成' : '发送消息');
        chatSendBtn.title = streaming ? '点击停止生成' : '发送消息';
      }
    }

    // Remember explicit muting. A fresh visit stays quiet until interaction.
    const stageVoice = document.getElementById('stage-voice');
    const mutedKey = 'echo_voice_muted';
    const ttsBtn = document.getElementById('voice-tts-btn');
    const micBtn = document.getElementById('voice-mic-btn');
    const stopBtn = document.getElementById('voice-stop-btn');
    const pttBtn = document.getElementById('voice-ptt-btn');
    const voiceStatus = document.getElementById('voice-status');
    const micTitle = pttBtn.title;
    let ttsEnabled = true;
    try { ttsEnabled = localStorage.getItem(mutedKey) !== '1'; } catch { /* Session only. */ }
    let micEnabled = false;
    let utterance = null;
    let readingBtn = null;
    let recognition = null;
    let hintTimer;

    function voiceHint(text) {
      clearTimeout(hintTimer);
      voiceStatus.textContent = text;
      hintTimer = setTimeout(() => { voiceStatus.textContent = ''; }, 4500);
    }

    const voiceDrawer = document.getElementById('voice-settings-panel');
    const voiceToggle = document.getElementById('voice-settings-btn');
    const gsv = id => document.getElementById('web-gsv-' + id);
    const voiceStore = 'echo_web_voice_cfg_v1';
    const keyStore = 'echo_web_voice_key_v1';
    const defaults = {
      engine: 'browser', format: 'gsv_v2', url: 'http://127.0.0.1:9880',
      ref: '', prompt: '', promptLang: 'ja', textLang: 'ja', speed: 1, voice: ''
    };
    let voiceConfig = { ...defaults };
    let voiceKey = '';
    let playback = null;
    let audioManifest = null;
    let cloudTtsAvailable = false;
    let cloudTtsReprobeTimer = null;
    const replyClipCache = new Map();
    const MAX_REPLY_CLIPS = 12;
    let activeStreamJob = null;

    function rememberReplyClips(key, clips) {
      if (!key || !clips || !clips.length) return;
      replyClipCache.delete(key);
      replyClipCache.set(key, clips);
      while (replyClipCache.size > MAX_REPLY_CLIPS) {
        const oldest = replyClipCache.keys().next().value;
        replyClipCache.delete(oldest);
      }
    }

    async function probeCloudTts(quiet = false) {
      try {
        const res = await fetch('/api/tts?probe=1', { method: 'GET', cache: 'no-store' });
        const info = res.ok ? await res.json() : null;
        cloudTtsAvailable = Boolean(info && info.available);
        if (!quiet && !gsv('status').textContent) {
          if (cloudTtsAvailable) {
            const dev = info.device === 'cuda' ? 'GPU 加速 · ' : '';
            gsv('status').textContent = `实时角色语音已连接（${dev}免配置自动生效）`;
          } else if (info && info.configured) {
            gsv('status').textContent = '实时合成暂时离线。三位角色的内置日语台词仍可播放，其他回复使用浏览器朗读。';
          }
        }
      } catch {
        cloudTtsAvailable = false;
      }
      return cloudTtsAvailable;
    }

    function markCloudTtsOffline() {
      cloudTtsAvailable = false;
      clearTimeout(cloudTtsReprobeTimer);
      cloudTtsReprobeTimer = setTimeout(() => { probeCloudTts(true); }, 60000);
    }

    let voiceGeneration = 0;
    const primed = new Map();
    // The three previews per persona also work before the full manifest arrives.
    const clipVersion = '?v=23';
    const personaRate = id => id === 'claude' ? 0.95 : 1.0;
    const sampleFiles = {
      "claude": [
        "audio/claude/1d2306b52378.mp3",
        "audio/claude/9e60a87ef810.mp3",
        "audio/claude/5a33b98758ab.mp3"
      ],
      "kurisu": [
        "audio/kurisu/5a5875e6d153.mp3",
        "audio/kurisu/584c9c860e42.mp3",
        "audio/kurisu/016e57115a8d.mp3"
      ],
      "gpt": [
        "audio/gpt/5470ca63f1c7.mp3",
        "audio/gpt/878a17058422.mp3",
        "audio/gpt/29eb0a7d1e15.mp3"
      ]
    };
    const samples = new Map();
    const sampleIndex = new Map();
    const nextSample = new Map();
    for (const [who, files] of Object.entries(sampleFiles)) {
      const p = PERSONAS[who];
      const lines = [p.lines.welcome, p.lines.greeting, p.tapWhispers.pet[0]];
      samples.set(who, lines);
      lines.forEach((line, i) => {
        const url = files[i] + clipVersion;
        sampleIndex.set(who + ':' + line.replace(/\s+/g, ' ').trim(), url);
        // On a cold visit preload the current previews and the others' switch greeting.
        if (ttsEnabled && !navigator.connection?.saveData && (who === activePersona || i === 1)) {
          primed.set(url, fetch(url).then(r => r.ok ? r.blob() : null).catch(() => null));
        }
      });
    }
    samples.get('gpt').push(PERSONAS.gpt.tapWhispers.touchHorn[0], PERSONAS.gpt.tapWhispers.hugCloud[0]);
    const manifestReady = fetch('audio/manifest.json' + clipVersion, { cache: 'default' })
      .then(res => res.ok ? res.json() : null)
      .then(data => { if (data && typeof data === 'object') audioManifest = data; })
      .catch(() => {});

    probeCloudTts(false);

    function findStaticAudioUrl(text, persona) {
      if (!audioManifest || !text || !samples.has(persona)) return '';
      const table = audioManifest[persona];
      if (!table) return '';
      const norm = text.replace(/\s+/g, ' ').trim();
      const plan = norm.match(/^已为你开启「.+?」专注（\d+ 分钟）。(.+)$/);
      const rel = table[norm] || (plan && table[plan[1].trim()]);
      // A bad manifest must not switch the voice or fetch an unrelated URL.
      if (typeof rel !== 'string' || !rel.startsWith('audio/' + persona + '/') ||
          !/^[a-zA-Z0-9_-]+\.mp3$/.test(rel.split('/').slice(2).join('/'))) return '';
      return rel + clipVersion;
    }

    function verifyVoice(response, persona) {
      const actual = response.headers.get('X-Echo-Persona');
      if (actual && actual !== persona) throw new Error('Voice identity mismatch');
      return actual;
    }

    function voiceNotice(message) {
      gsv('status').textContent = message;
      if (voiceDrawer.hidden) voiceHint(message);
    }

    function updateVoiceFields() {
      const openAI = gsv('format').value === 'openai_tts';
      for (const id of ['ref', 'prompt', 'promptLang', 'textLang']) gsv(id).parentElement.hidden = openAI;
      gsv('voice').parentElement.hidden = !openAI;
    }

    function readVoiceFields() {
      const cfg = {};
      for (const id of Object.keys(defaults)) cfg[id] = gsv(id).value.trim();
      cfg.speed = Number(cfg.speed);
      return cfg;
    }

    function voiceEndpoint(cfg) {
      const base = cfg.url;
      if (!/^https?:\/\//i.test(base) || /[\s\\?#]/.test(base)) throw new Error();
      const url = new URL(base);
      if (url.username || url.password || (url.protocol !== 'https:' &&
          !/^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?(\/|$)/i.test(base))) throw new Error();
      if (cfg.format === 'gsv_v1') return url.href;
      let path = url.pathname.replace(/\/+$/, '');
      if (cfg.format === 'gsv_v2') {
        if (!path.endsWith('/tts')) path += '/tts';
      } else if (!path.endsWith('/audio/speech')) {
        path += path.endsWith('/v1') ? '/audio/speech' : '/v1/audio/speech';
      }
      return url.origin + path;
    }

    function validateVoice(cfg) {
      if (!(cfg.speed >= 0.5 && cfg.speed <= 2)) {
        voiceNotice('语速范围为 0.5 至 2.0。');
        return false;
      }
      try { voiceEndpoint(cfg); } catch {
        voiceNotice('请使用 HTTPS 或本机 HTTP 地址，不含凭据、查询或片段。');
        return false;
      }
      return true;
    }

    // Only restore known non-secret fields. Neither permission toggle survives reload.
    try {
      const saved = JSON.parse(localStorage.getItem(voiceStore));
      for (const id of Object.keys(defaults)) {
        if (typeof saved?.[id] === typeof defaults[id]) voiceConfig[id] = saved[id];
      }
    } catch { /* Storage may be disabled. */ }
    try { voiceKey = sessionStorage.getItem(keyStore) || ''; } catch { /* Memory only. */ }
    gsv('key').value = voiceKey;
    for (const id of Object.keys(defaults)) {
      gsv(id).value = voiceConfig[id];
      if (!gsv(id).value) gsv(id).value = defaults[id];
    }
    voiceConfig = readVoiceFields();
    updateVoiceFields();
    gsv('format').addEventListener('change', () => {
      gsv('engine').value = 'gsv';
      updateVoiceFields();
    });
    voiceToggle.addEventListener('click', () => {
      voiceDrawer.hidden = !voiceDrawer.hidden;
      voiceToggle.setAttribute('aria-expanded', String(!voiceDrawer.hidden));
      if (!voiceDrawer.hidden) setDrawerOpen(false);
    });

    function enableVoice(engine, hayami = false) {
      gsv('engine').value = engine;
      if (hayami) {
        for (const id of ['format', 'promptLang', 'textLang', 'speed', 'voice']) gsv(id).value = defaults[id];
        if (!gsv('url').value.trim()) gsv('url').value = defaults.url;
        updateVoiceFields();
      }
      const cfg = engine === 'browser' ? { ...voiceConfig, engine } : readVoiceFields();
      if (engine === 'gsv' && !validateVoice(cfg)) return;
      stopSpeech();
      voiceConfig = cfg;
      voiceKey = gsv('key').value.trim();
      setTts(true);
      const label = engine === 'browser' ? '浏览器朗读' : hayami ? '早见沙织 · 日文参考 → 日语朗读' : 'GPT-SoVITS';
      try {
        if (voiceKey) sessionStorage.setItem(keyStore, voiceKey);
        else sessionStorage.removeItem(keyStore);
        localStorage.setItem(voiceStore, JSON.stringify(cfg));
        voiceNotice('已启用' + label + '。');
      } catch { voiceNotice('已启用' + label + '，浏览器限制了设置保存。'); }
    }

    gsv('preset-echo')?.addEventListener('click', async () => {
      gsv('engine').value = 'gsv';
      gsv('format').value = 'gsv_v2';
      gsv('url').value = 'http://127.0.0.1:9880';
      gsv('promptLang').value = 'ja';
      gsv('textLang').value = 'ja';
      gsv('speed').value = '1';
      gsv('voice').value = activePersona;
      updateVoiceFields();
      enableVoice('gsv', false);
      try {
        const res = await fetch('http://127.0.0.1:9880/health', { cache: 'no-store', credentials: 'omit' });
        if (res.ok) {
          const info = await res.json();
          const dev = info?.device === 'cuda' ? 'GPU 加速' : 'CPU';
          voiceNotice(`已连接本机角色语音（${dev} · 按当前角色切换音色）。`);
          return;
        }
      } catch {}
      voiceNotice('已切换到本机角色语音（127.0.0.1:9880）。请先在电脑运行 .\\scripts\\Start-EchoWebVoice.ps1');
    });
    gsv('preset-hayami').addEventListener('click', () => enableVoice('gsv', true));
    gsv('save').addEventListener('click', () => enableVoice(gsv('engine').value));
    gsv('clear').addEventListener('click', () => {
      voiceKey = gsv('key').value = '';
      try {
        sessionStorage.removeItem(keyStore);
        voiceNotice('已清空语音密钥。');
      } catch { voiceNotice('内存密钥已清空，无法访问会话存储。'); }
    });
    gsv('test').addEventListener('click', () => {
      stopSpeech();
      abortListening();
      speakGsv(companion().lines.greeting, null, readVoiceFields(), gsv('key').value.trim(), activePersona);
    });

    function speechPayload(cfg, text, persona = activePersona, emotion = '') {
      const textLang = /[ぁ-ゖァ-ヺ]/.test(text) && ['zh','all_zh'].includes(cfg.textLang) ? 'ja' : cfg.textLang;
      if (!samples.has(persona)) throw new Error('Unknown voice persona');
      const who = persona;
      const usePreset = !cfg.voice || samples.has(cfg.voice) || (cfg.voice === 'hayami_saori' && who !== 'claude');
      const voice = usePreset ? who : cfg.voice;
      if (cfg.format === 'openai_tts') return {
        model: 'gpt-sovits', voice, persona: who, emotion, input: text, response_format: 'wav', speed: cfg.speed
      };
      if (cfg.format === 'gsv_v1') return {
        text, persona: who, emotion, text_language: textLang, refer_wav_path: cfg.ref, prompt_text: cfg.prompt,
        prompt_language: cfg.promptLang, speed: cfg.speed
      };
      return {
        text, persona: who, voice: who, emotion, text_lang: textLang, ref_audio_path: cfg.ref, prompt_text: cfg.prompt,
        prompt_lang: cfg.promptLang, speed_factor: cfg.speed, streaming_mode: false, media_type: 'wav', text_split_method: 'cut5',
        parallel_infer: false, batch_size: 1, top_k: 15, top_p: 1, temperature: 1, fragment_interval: 0.25
      };
    }

    async function speechLevels(blob, playbackRate) {
      // Match the desktop's 25 ms PCM windows. Decoding must never block
      // playback on browsers that can play but cannot decode the clip.
      try {
        const context = new OfflineAudioContext(1, 1, 32000);
        const audio = await context.decodeAudioData(await blob.arrayBuffer());
        const width = Math.round(audio.sampleRate * playbackRate / 40);
        const channels = Array.from({ length: audio.numberOfChannels }, (_, i) => audio.getChannelData(i));
        const levels = [];
        for (let i = 0; i < audio.length; i += width) {
          let sum = 0;
          const end = Math.min(audio.length, i + width);
          for (const channel of channels) {
            for (let j = i; j < end; j++) sum += channel[j] * channel[j];
          }
          levels.push(Math.round(32768 * Math.sqrt(sum / ((end - i) * channels.length))));
        }
        return levels;
      } catch { return null; }
    }

    async function playFetchedAudio(fetchBlob, text, button, rate, onFallback, playbackRate = rate) {
      const job = { controller: new AbortController() };
      playback = job;
      live2dBridge.speechPending = true;
      syncSpeaking();
      readingBtn = button;
      if (button) button.textContent = '停止朗读';
      stopBtn.hidden = false;
      const complete = (message, quiet = false) => {
        if (playback !== job) return;
        finishSpeech();
        if (quiet) {
          if (message) gsv('status').textContent = message;
        } else if (message) {
          voiceNotice(message);
        }
      };
      try {
        const result = await fetchBlob(job.controller.signal);
        const blob = result.blob || result;
        if (result.echoTempo === 'native') {
          playbackRate = 1.0;
          rate = result.echoPersona === 'claude' ? 0.95 : 1.0;
        } else if (result.echoPersona) {
          playbackRate = rate = result.echoPersona === 'claude' ? 0.95 : 1;
        }
        if (playback !== job) return;
        // Do not hold the first audible sample behind the lip analysis.
        let levels = null;
        job.url = URL.createObjectURL(blob);
        const audio = job.audio = new Audio(job.url);
        audio.preservesPitch = true;
        audio.playbackRate = playbackRate;
        let preview;
        audio.ontimeupdate = () => {
          if (preview && playback === job && audio.duration > 0) {
            preview.style.setProperty('--sample-position', String(audio.currentTime / audio.duration));
          }
        };
        audio.onplaying = () => {
          if (playback !== job) return;
          preview = updateSampleLabel(text);
          const startedMs = Date.now() - audio.currentTime * 1000 / playbackRate;
          live2dBridge.mouthTrack = levels
            ? { text, levels, startedMs, rate: rate || 1 }
            : { text, startedMs, rate: rate || 1 };
          gsv('status').textContent = '正在朗读';
          live2dBridge.speechPending = false;
          isTtsSpeaking = true;
          syncSpeaking();
        };
        audio.onended = () => complete('朗读完成。', true);
        audio.onerror = () => complete('无法播放返回的音频。');
        const playing = audio.play();
        speechLevels(blob, playbackRate).then(result => {
          if (playback !== job || !result) return;
          levels = result;
          if (live2dBridge.mouthTrack && isTtsSpeaking) {
            live2dBridge.mouthTrack.levels = levels;
            live2dBridge.syncState();
          }
        });
        await playing;
      } catch (err) {
        if (playback !== job) return;
        if (onFallback && !job.audio && err?.name !== 'AbortError') {
          finishSpeech();
          onFallback();
          return;
        }
        complete(job.audio ? '播放失败，请检查浏览器播放权限。' : (err?.echoMsg || '合成失败，请检查服务地址和跨域设置。'));
      }
    }

    async function speakStaticAudio(url, text, button, persona) {
      const rate = personaRate(persona);
      return playFetchedAudio(async (signal) => {
        const ready = await primed.get(url);
        if (ready) return ready;
        const resp = await fetch(url, { signal, cache: 'default' });
        if (!resp.ok) throw Object.assign(new Error(), { echoMsg: '加载角色原声音频失败。' });
        return resp.blob();
      }, text, button, rate, () => speakBrowser(text, button));
    }

    async function speakCloudTts(text, button, persona, emotion = '') {
      const rate = personaRate(persona);
      gsv('status').textContent = '角色语音合成中…';
      return playFetchedAudio(async (signal) => {
        const resp = await fetch('/api/tts', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ text, persona, emotion }),
          signal
        });
        if (!resp.ok) {
          if (resp.status >= 500) markCloudTtsOffline();
          throw Object.assign(new Error(), { echoMsg: '公网实时 GSV 当前离线，已自动切换浏览器朗读。' });
        }
        return {
          blob: await resp.blob(),
          echoPersona: verifyVoice(resp, persona) || persona,
          echoTempo: resp.headers.get('X-Echo-Tempo') || ''
        };
      }, text, button, rate, () => speakBrowser(text, button));
    }

    async function speakGsv(text, button, cfg, key, persona = activePersona, onFallback = null, emotion = '') {
      if (!validateVoice(cfg)) {
        if (onFallback) onFallback();
        return;
      }
      gsv('status').textContent = '合成中…';
      return playFetchedAudio(async (signal) => {
        const headers = { 'Content-Type': 'application/json' };
        if (key) headers.Authorization = 'Bearer ' + key;
        const response = await fetch(voiceEndpoint(cfg), {
          method: 'POST', headers, body: JSON.stringify(speechPayload(cfg, text, persona, emotion)),
          signal, redirect: 'error', credentials: 'omit'
        });
        if (!response.ok) throw Object.assign(new Error(), { echoMsg: '合成失败，HTTP ' + response.status });
        // Only the ECHO bridge sends native-speed audio with this header.
        const echoPersona = verifyVoice(response, persona);
        return {
          blob: await response.blob(),
          echoPersona,
          echoTempo: response.headers.get('X-Echo-Tempo') || ''
        };
      }, text, button, cfg.speed || 1, onFallback, 1);
    }

    function playClipSequence(clips, button) {
      if (!clips || !clips.length) return;
      const generation = voiceGeneration;
      const job = { controller: new AbortController(), audio: null, url: '' };
      playback = job;
      readingBtn = button;
      if (button) button.textContent = '停止朗读';
      stopBtn.hidden = false;
      live2dBridge.speechPending = true;
      syncSpeaking();
      (async () => {
        try {
          for (const clip of clips) {
            if (playback !== job || generation !== voiceGeneration) return;
            let levels = null;
            speechLevels(clip.blob, clip.playbackRate).then((res) => {
              if (playback !== job || job.audio !== audio || !res) return;
              levels = res;
              if (live2dBridge.mouthTrack && isTtsSpeaking) {
                live2dBridge.mouthTrack.levels = levels;
                live2dBridge.syncState();
              }
            });
            if (job.url) { URL.revokeObjectURL(job.url); job.url = ''; }
            job.url = URL.createObjectURL(clip.blob);
            const audio = job.audio = new Audio(job.url);
            audio.preservesPitch = true;
            audio.playbackRate = clip.playbackRate;
            await new Promise((resolve, reject) => {
              audio.onplaying = () => {
                if (playback !== job) return;
                const startedMs = Date.now() - audio.currentTime * 1000 / clip.playbackRate;
                live2dBridge.mouthTrack = levels
                  ? { text: clip.text, levels, startedMs, rate: clip.rate }
                  : { text: clip.text, startedMs, rate: clip.rate };
                gsv('status').textContent = '正在朗读';
                live2dBridge.speechPending = false;
                isTtsSpeaking = true;
                syncSpeaking();
              };
              audio.onended = resolve;
              audio.onerror = () => reject(new Error('audio play error'));
              audio.play().catch(reject);
            });
          }
          if (playback === job && generation === voiceGeneration) {
            finishSpeech();
            gsv('status').textContent = '朗读完成。';
          }
        } catch {
          if (playback === job && generation === voiceGeneration) finishSpeech();
        }
      })();
    }

    function createStreamSpeaker(persona) {
      const useCustomDirect = voiceConfig.engine === 'gsv' &&
        (Boolean(voiceKey) || !/^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?(\/|$)/i.test(voiceConfig.url));
      const canUseCloud = cloudTtsAvailable && !useCustomDirect;
      const canUseGsv = voiceConfig.engine === 'gsv';
      const enabled = ttsEnabled && !recognition && (canUseCloud || canUseGsv);
      const generation = voiceGeneration;
      const controllers = new Set();
      const queue = [];
      const rendered = [];
      let cursor = 0;
      let emotion = '';
      let draining = false;
      let flushed = false;
      let playedAny = false;
      let cacheKey = '';
      let finished = false;
      let currentAudio = null;
      let currentUrl = '';

      const self = {
        started: false,
        failed: false,
        setEmotion(emo) {
          if (emo && !emotion) emotion = emo;
        },
        abort() {
          finished = true;
          for (const c of controllers) { try { c.abort(); } catch {} }
          controllers.clear();
          if (currentAudio) {
            currentAudio.onplaying = currentAudio.onended = currentAudio.onerror = null;
            try { currentAudio.pause(); } catch {}
            currentAudio = null;
          }
          if (currentUrl) { URL.revokeObjectURL(currentUrl); currentUrl = ''; }
        },
        bindButton(btn, key) {
          cacheKey = key || '';
          if (finished) {
            if (cacheKey && rendered.length && !self.failed) rememberReplyClips(cacheKey, rendered);
            return;
          }
          readingBtn = btn;
          if (btn) btn.textContent = '停止朗读';
        },
        feed(mainText) {
          if (!enabled || finished || self.failed || generation !== voiceGeneration) return;
          if (!mainText || mainText.length <= cursor || !/[ぁ-ゖァ-ヺ]/.test(mainText)) return;
          while (cursor < mainText.length) {
            const slice = mainText.slice(cursor);
            let m = slice.match(/^([\s\S]*?[。！？!?]+)/);
            if (m && m[1].replace(/[^\u3040-\u30ff\u4e00-\u9fffa-zA-Z0-9]/g, '').length >= 4) {
              cursor += m[1].length;
              enqueue(m[1].trim());
              continue;
            }
            if (slice.length >= 38) {
              m = slice.match(/^([\s\S]{14,}?[、，,])/);
              if (m) {
                cursor += m[1].length;
                enqueue(m[1].trim());
                continue;
              }
            }
            break;
          }
        },
        flush(mainText) {
          if (!enabled || finished || self.failed || generation !== voiceGeneration) return;
          flushed = true;
          self.feed(mainText);
          const tail = (mainText || '').slice(cursor).trim();
          if (tail && /[ぁ-ゖァ-ヺ一-龯a-zA-Z0-9]/.test(tail)) {
            cursor = (mainText || '').length;
            enqueue(tail);
          } else if (self.started && !draining && queue.length === 0) {
            completeStream();
          }
        }
      };

      async function fetchClause(clause, signal) {
        const norm = clause.replace(/\s+/g, ' ').trim();
        const staticUrl = sampleIndex.get(persona + ':' + norm) || findStaticAudioUrl(norm, persona);
        if (staticUrl) {
          const ready = await primed.get(staticUrl);
          if (ready) return { blob: ready, text: clause, playbackRate: personaRate(persona), rate: personaRate(persona) };
          const r = await fetch(staticUrl, { signal, cache: 'default' });
          if (r.ok) return { blob: await r.blob(), text: clause, playbackRate: personaRate(persona), rate: personaRate(persona) };
        }
        if (canUseCloud) {
          const resp = await fetch('/api/tts', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ text: clause, persona, emotion }),
            signal
          });
          if (!resp.ok) {
            if (resp.status >= 500) markCloudTtsOffline();
            throw new Error('cloud tts failed ' + resp.status);
          }
          verifyVoice(resp, persona);
          const isNative = resp.headers.get('X-Echo-Tempo') === 'native';
          return {
            blob: await resp.blob(),
            text: clause,
            playbackRate: isNative ? 1.0 : personaRate(persona),
            rate: personaRate(persona)
          };
        }
        const headers = { 'Content-Type': 'application/json' };
        if (voiceKey) headers.Authorization = 'Bearer ' + voiceKey;
        const resp = await fetch(voiceEndpoint(voiceConfig), {
          method: 'POST',
          headers,
          body: JSON.stringify(speechPayload(voiceConfig, clause, persona, emotion)),
          signal,
          redirect: 'error',
          credentials: 'omit'
        });
        if (!resp.ok) throw new Error('gsv tts failed ' + resp.status);
        const isNative = resp.headers.get('X-Echo-Tempo') === 'native';
        const echoPersona = verifyVoice(resp, persona);
        return {
          blob: await resp.blob(),
          text: clause,
          playbackRate: isNative ? 1.0 : (echoPersona === 'claude' ? 0.95 : 1.0),
          rate: echoPersona ? personaRate(echoPersona) : (voiceConfig.speed || 1.0)
        };
      }

      function completeStream() {
        if (finished) return;
        finished = true;
        if (activeStreamJob === self) activeStreamJob = null;
        if (cacheKey && rendered.length && !self.failed) rememberReplyClips(cacheKey, rendered);
        finishSpeech();
        gsv('status').textContent = '朗读完成。';
      }

      function enqueue(clause) {
        if (!clause || finished || self.failed || generation !== voiceGeneration) return;
        if (!self.started) {
          self.started = true;
          activeStreamJob = self;
          stopBtn.hidden = false;
          live2dBridge.speechPending = true;
          gsv('status').textContent = '角色首句合成中…';
          syncSpeaking();
        }
        const ctrl = new AbortController();
        controllers.add(ctrl);
        const promise = fetchClause(clause, ctrl.signal).finally(() => controllers.delete(ctrl));
        // Prevent unhandled rejection if canceled or drained later.
        promise.catch(() => {});
        queue.push({ clause, promise });
        if (!draining) drain();
      }

      async function drain() {
        draining = true;
        try {
          while (queue.length > 0) {
            if (finished || generation !== voiceGeneration) return;
            const item = queue.shift();
            let clip;
            try {
              clip = await item.promise;
            } catch (err) {
              if (finished || generation !== voiceGeneration || err?.name === 'AbortError') return;
              if (!playedAny) {
                self.failed = true;
                self.abort();
                if (activeStreamJob === self) activeStreamJob = null;
                finishSpeech();
                return;
              }
              continue;
            }
            if (finished || generation !== voiceGeneration) return;
            rendered.push(clip);
            let levels = null;
            speechLevels(clip.blob, clip.playbackRate).then((res) => {
              if (finished || generation !== voiceGeneration || currentAudio !== audio || !res) return;
              levels = res;
              if (live2dBridge.mouthTrack && isTtsSpeaking) {
                live2dBridge.mouthTrack.levels = levels;
                live2dBridge.syncState();
              }
            });
            if (currentUrl) { URL.revokeObjectURL(currentUrl); currentUrl = ''; }
            currentUrl = URL.createObjectURL(clip.blob);
            const audio = currentAudio = new Audio(currentUrl);
            audio.preservesPitch = true;
            audio.playbackRate = clip.playbackRate;
            await new Promise((resolve, reject) => {
              audio.onplaying = () => {
                if (finished || generation !== voiceGeneration) return;
                playedAny = true;
                const startedMs = Date.now() - audio.currentTime * 1000 / clip.playbackRate;
                live2dBridge.mouthTrack = levels
                  ? { text: clip.text, levels, startedMs, rate: clip.rate }
                  : { text: clip.text, startedMs, rate: clip.rate };
                gsv('status').textContent = '正在朗读';
                live2dBridge.speechPending = false;
                isTtsSpeaking = true;
                syncSpeaking();
              };
              audio.onended = resolve;
              audio.onerror = () => reject(new Error('stream audio error'));
              audio.play().catch(reject);
            });
            if (currentUrl) { URL.revokeObjectURL(currentUrl); currentUrl = ''; }
            currentAudio = null;
          }
        } catch {
          if (!finished && generation === voiceGeneration) {
            self.failed = !playedAny;
            self.abort();
            if (activeStreamJob === self) activeStreamJob = null;
            finishSpeech();
          }
        } finally {
          draining = false;
          if (!finished && !self.failed && flushed && queue.length === 0 && generation === voiceGeneration) {
            completeStream();
          }
        }
      }

      return self;
    }

    function finishSpeech() {
      if (activeStreamJob) {
        const sj = activeStreamJob;
        activeStreamJob = null;
        sj.abort();
      }
      if (playback) {
        const job = playback;
        playback = null;
        job.controller.abort();
        if (job.audio) {
          job.audio.ontimeupdate = job.audio.onplaying = job.audio.onended = job.audio.onerror = null;
          updateSampleLabel();
          job.audio.pause();
        }
        if (job.url) URL.revokeObjectURL(job.url);
        gsv('status').textContent = '';
      }
      utterance = null;
      if (readingBtn) readingBtn.textContent = '朗读';
      readingBtn = null;
      stopBtn.hidden = true;
      isTtsSpeaking = false;
      live2dBridge.speechPending = false;
      if (live2dBridge.afterSpeech) live2dBridge.queueGesture(live2dBridge.afterSpeech);
      live2dBridge.afterSpeech = '';
      live2dBridge.mouthTrack = null;
      syncSpeaking();
    }

    function stopSpeech() {
      voiceGeneration++;
      live2dBridge.afterSpeech = '';
      clearTimeout(live2dBridge.gestureTimer);
      finishSpeech();
      window.speechSynthesis?.cancel();
    }

    // Pre-warm browser voice list (Edge/Chrome populate online voices asynchronously).
    if (window.speechSynthesis && 'onvoiceschanged' in window.speechSynthesis) {
      window.speechSynthesis.getVoices();
      window.speechSynthesis.addEventListener('voiceschanged', () => window.speechSynthesis.getVoices());
    }

    function pickJapaneseFemaleVoice(synth) {
      const voices = synth.getVoices().filter((v) => /^ja(?:[-_]|$)/i.test(v.lang));
      if (!voices.length) return null;
      const maleRe = /keita|ichiro|otoya|hattori|daichi|naoki|\bmale\b/i;
      const nonMale = voices.filter((v) => !maleRe.test(v.name));
      const pool = nonMale.length ? nonMale : voices;
      const preferred = [/nanami/i, /google\s*日本語/i, /haruka/i, /ayumi/i, /sayaka/i, /kyoko/i, /o-ren/i, /natural|online/i];
      for (const re of preferred) {
        const hit = pool.find((v) => re.test(v.name));
        if (hit) return hit;
      }
      return pool[0];
    }

    function speakBrowser(text, button) {
      const synth = window.speechSynthesis;
      if (!synth || !window.SpeechSynthesisUtterance) {
        voiceHint('当前浏览器不支持网页朗读。');
        return;
      }
      const isJa = /[ぁ-ゖァ-ヺ]/.test(text);
      const next = new window.SpeechSynthesisUtterance(text);
      next.lang = isJa ? 'ja-JP' : 'zh-CN';
      if (isJa) {
        const voice = pickJapaneseFemaleVoice(synth);
        if (voice) {
          next.voice = voice;
        } else {
          voiceHint('未检测到浏览器日语女声（建议使用 Edge 浏览器，或在「语音设置」接入本机 GPT-SoVITS 角色音色）。');
        }
        next.rate = activePersona === 'claude' ? 0.95 : 1.0;
        next.pitch = activePersona === 'claude' ? 1.06 : 0.98;
      }
      utterance = next;
      live2dBridge.speechPending = true;
      syncSpeaking();
      readingBtn = button;
      if (button) button.textContent = '停止朗读';
      stopBtn.hidden = false;
      let startedAt = 0;
      next.onstart = () => {
        if (utterance !== next) return;
        startedAt = Date.now();
        live2dBridge.mouthTrack = { text, startedMs: startedAt, rate: next.rate || 1 };
        live2dBridge.speechPending = false;
        isTtsSpeaking = true;
        syncSpeaking();
      };
      next.onboundary = (event) => {
        if (utterance !== next || typeof event?.charIndex !== 'number') return;
        const elapsedMs = event.elapsedTime > 0 ? event.elapsedTime * 1000 : Math.max(0, Date.now() - startedAt);
        live2dBridge.mouthTrack = {
          text,
          startedMs: startedAt || Date.now(),
          rate: next.rate || 1,
          anchor: { charIndex: event.charIndex, elapsedMs }
        };
        live2dBridge.syncState();
      };
      next.onend = next.onerror = (event) => {
        if (utterance !== next) return;
        finishSpeech();
        if (event?.error) voiceHint('朗读失败，请检查浏览器语音设置。');
      };
      try {
        synth.speak(next);
      } catch {
        next.onerror({ error: 'synthesis-failed' });
      }
    }

    async function speak(rawText, button, personaOverride, emotionOverride = '') {
      const sub = resolveSubtitle(rawText);
      const text = sub.main;
      const emotion = emotionOverride || sub.emotion || '';
      if (!text) return;
      const persona = personaOverride || activePersona;
      stopSpeech();
      abortListening();
      const generation = voiceGeneration;
      const cacheKey = persona + ':' + text.replace(/\s+/g, ' ').trim();
      const cachedClips = replyClipCache.get(cacheKey);
      if (cachedClips && cachedClips.length) return playClipSequence(cachedClips, button);
      const sample = sampleIndex.get(cacheKey);
      if (sample) return speakStaticAudio(sample, text, button, persona);
      if (!audioManifest) await manifestReady;
      if (generation !== voiceGeneration) return;
      const staticUrl = findStaticAudioUrl(text, persona);
      if (staticUrl) return speakStaticAudio(staticUrl, text, button, persona);
      const isJa = /[ぁ-ゖァ-ヺ]/.test(text);
      const isUnauthedLocalGsv = voiceConfig.engine === 'gsv' && !voiceKey && /^http:\/\/(127\.0\.0\.1|localhost)(:\d+)?(\/|$)/i.test(voiceConfig.url);
      // When public /api/tts proxy is online and user hasn't entered a custom key for local 127.0.0.1,
      // route straight through /api/tts (which holds the server-side token) to avoid a 401 round-trip.
      if (cloudTtsAvailable && isJa && (voiceConfig.engine !== 'gsv' || isUnauthedLocalGsv)) {
        return speakCloudTts(text, button, persona, emotion);
      }
      if (voiceConfig.engine === 'gsv') {
        const fallback = cloudTtsAvailable && isJa
          ? () => speakCloudTts(text, button, persona, emotion)
          : () => speakBrowser(text, button);
        return speakGsv(text, button, voiceConfig, voiceKey, persona, fallback, emotion);
      }
      return speakBrowser(text, button);
    }

    speakAutoWhisper = (rawText) => {
      if (ttsEnabled && !recognition && activeMood !== 'silent' && !document.hidden) speak(rawText, null, activePersona);
    };

    function addReadButton(parent, text, autoRead, persona = activePersona, emotion = '') {
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'msg-mini-btn';
      button.textContent = '朗读';
      button.addEventListener('click', () => {
        if (readingBtn === button) stopSpeech();
        else speak(text, button, persona, emotion);
      });
      parent.appendChild(button);
      if (autoRead && ttsEnabled && !recognition) speak(text, button, persona, emotion);
      return button;
    }

    function setListening(session) {
      recognition = session;
      if (!session) voiceHint('');
      pttBtn.classList.toggle('is-listening', !!session);
      pttBtn.setAttribute('aria-pressed', String(!!session));
    }

    function abortListening() {
      const session = recognition;
      if (!session) return;
      setListening(null);
      session.abort();
    }

    function toggleListening() {
      stopSpeech();
      if (!micEnabled) return voiceHint('请先点击「麦克风：关」开启麦克风，再按键说话。');
      if (recognition) return recognition.stop();
      const Recognition = window.SpeechRecognition || window.webkitSpeechRecognition;
      if (!Recognition) return voiceHint('当前浏览器不支持网页语音识别，推荐使用桌面版或 Chrome/Edge。');

      const draft = chatInput.value;
      try {
        const session = new Recognition();
        session.lang = 'zh-CN';
        session.interimResults = true;
        session.continuous = false;
        session.onresult = (event) => {
          if (recognition !== session) return;
          chatInput.value = draft + Array.from(event.results, (result) => result[0].transcript).join('');
        };
        session.onend = () => {
          if (recognition === session) setListening(null);
        };
        session.onerror = (event) => {
          if (recognition !== session) return;
          setListening(null);
          voiceHint(event.error === 'not-allowed' ? '麦克风权限未开启，请检查浏览器设置。' : '没有听清，请再试一次或直接输入。');
        };
        setListening(session);
        session.start();
        voiceHint('正在聆听，再按一次结束。识别后请确认文字再发送。');
      } catch {
        setListening(null);
        voiceHint('无法启动语音识别，请检查麦克风权限。');
      }
    }

    function setTts(enabled, persist = true) {
      if (persist) {
        try { localStorage.setItem(mutedKey, enabled ? '0' : '1'); } catch { /* Session only. */ }
      }
      stageVoice.textContent = enabled ? '角色朗读：开' : '角色朗读：关';
      stageVoice.setAttribute('aria-pressed', String(enabled));
      ttsEnabled = enabled;
      ttsBtn.textContent = enabled ? '朗读：开' : '朗读：关';
      ttsBtn.setAttribute('aria-pressed', String(enabled));
      if (!enabled) stopSpeech();
    }

    function setMic(enabled) {
      micEnabled = enabled;
      micBtn.textContent = enabled ? '麦克风：开' : '麦克风：关';
      micBtn.setAttribute('aria-pressed', String(enabled));
      pttBtn.title = enabled ? '按键说话（点击切换或按住说话）' : micTitle;
      if (!enabled) abortListening();
      voiceHint(enabled ? '按键说话时才会请求麦克风权限。浏览器可能使用在线识别服务。' : '已关闭麦克风。');
    }

    setTts(ttsEnabled, false);
    function updateSampleLabel(text = '') {
      const lines = samples.get(activePersona);
      const index = nextSample.get(activePersona) || 0;
      const btn = document.getElementById('stage-sample');
      btn.title = companion().name + ' · 下一条日语试听 ' + (index + 1) + ' / ' + lines.length;
      const current = text ? lines.findIndex(l => l.replace(/\s+/g, ' ') === text.replace(/\s+/g, ' ')) : -1;
      btn.classList.toggle('is-previewing', current >= 0);
      btn.style.removeProperty('--sample-position');
      btn.querySelector('span').textContent = current >= 0 ? '试听 ' + (current + 1) + '/' + lines.length : '日语试听';
      return current >= 0 ? btn : null;
    }
    updateSampleLabel();
    document.getElementById('stage-sample').addEventListener('click', () => {
      const lines = samples.get(activePersona);
      const i = nextSample.get(activePersona) || 0;
      nextSample.set(activePersona, (i + 1) % lines.length);
      updateSampleLabel();
      showWhisper(lines[i]);
      speak(lines[i], null, activePersona);
    });
    stageVoice.addEventListener('click', () => {
      setTts(!ttsEnabled);
      if (ttsEnabled) speak(companion().lines.welcome, null, activePersona);
    });
    ttsBtn.addEventListener('click', () => setTts(!ttsEnabled));
    micBtn.addEventListener('click', () => setMic(!micEnabled));
    stopBtn.addEventListener('click', stopSpeech);
    chatInput.addEventListener('input', abortListening);
    let pressedAt = 0;
    pttBtn.addEventListener('pointerdown', (event) => {
      if (!event.isPrimary || event.button !== 0) return;
      pttBtn.setPointerCapture(event.pointerId);
      pressedAt = event.timeStamp;
      toggleListening();
    });
    pttBtn.addEventListener('pointerup', (event) => {
      if (event.isPrimary && event.timeStamp - pressedAt >= 350) recognition?.stop();
    });
    pttBtn.addEventListener('pointercancel', abortListening);
    pttBtn.addEventListener('click', (event) => {
      if (!event.detail || !window.PointerEvent) toggleListening();
    });
    function interruptVoice() {
      stopSpeech();
      abortListening();
    }
    window.addEventListener('keydown', (event) => {
      if (event.key === 'Escape') interruptVoice();
    });
    window.addEventListener('beforeunload', () => {
      interruptVoice();
      isStreamSpeaking = false;
      syncSpeaking();
    });

    function setAssistantBody(entry, rawText) {
      if (!entry) return;
      const sub = resolveSubtitle(rawText);
      entry.body.textContent = sub.main;
      if (entry.zh) {
        entry.zh.textContent = sub.zh;
        entry.zh.hidden = !sub.zh;
      }
    }

    function appendMessage(role, text, opts) {
      if (!chatLog) return null;
      const box = document.createElement('div');
      box.className = `chat-msg ${role === 'user' ? 'is-user' : 'is-claude'}`;
      if (opts && opts.streaming) box.classList.add('is-streaming');
      if (opts && opts.isError) box.classList.add('is-error');

      const label = document.createElement('small');
      label.textContent = role === 'user' ? '你' : companion().name;
      const body = document.createElement('span');
      box.appendChild(label);
      box.appendChild(body);
      let zh = null;
      if (role === 'user') {
        body.textContent = text;
      } else {
        zh = document.createElement('div');
        zh.className = 'chat-msg-zh';
        const sub = resolveSubtitle(text);
        body.textContent = sub.main;
        zh.textContent = sub.zh;
        zh.hidden = !sub.zh;
        box.appendChild(zh);
      }
      chatLog.appendChild(box);
      if (role !== 'user' && !opts?.streaming) {
        if (!opts?.silent) live2dBridge.reactReply(text);
        addReadButton(label, speechMainText(text), !opts?.silent);
      }
      chatLog.scrollTop = chatLog.scrollHeight;
      return { box, body, zh };
    }

    function attachMessageFooter(box, metaText, replyText, retryPrompt, isError, autoRead = false, persona = activePersona) {
      const foot = document.createElement('div');
      foot.className = 'msg-foot';
      const meta = document.createElement('span');
      meta.textContent = metaText;
      const actions = document.createElement('div');
      actions.className = 'msg-foot-actions';
      let readBtn = null;

      if (replyText && !isError) {
        const sub = resolveSubtitle(replyText);
        readBtn = addReadButton(actions, sub.main, autoRead, persona, sub.emotion);
        const copyBtn = document.createElement('button');
        copyBtn.type = 'button';
        copyBtn.className = 'msg-mini-btn';
        copyBtn.textContent = '复制';
        copyBtn.addEventListener('click', async () => {
          try {
            const copyText = sub.zh ? `${sub.main}\n${sub.zh}` : sub.main;
            await navigator.clipboard.writeText(copyText);
            copyBtn.textContent = '已复制';
            setTimeout(() => { copyBtn.textContent = '复制'; }, 1500);
          } catch {
            copyBtn.textContent = '复制失败';
          }
        });
        actions.appendChild(copyBtn);
      }

      if (retryPrompt) {
        const retryBtn = document.createElement('button');
        retryBtn.type = 'button';
        retryBtn.className = 'msg-mini-btn';
        retryBtn.textContent = '重试';
        retryBtn.addEventListener('click', () => {
          if (activeAbort) return;
          streamAIReply(retryPrompt, true);
        });
        actions.appendChild(retryBtn);
      }

      if (isError) {
        const cfgBtn = document.createElement('button');
        cfgBtn.type = 'button';
        cfgBtn.className = 'msg-mini-btn';
        cfgBtn.textContent = '打开模型设置';
        cfgBtn.addEventListener('click', () => {
          chatMode = 'byok';
          syncChatModeUI();
          setDrawerOpen(true);
        });
        actions.appendChild(cfgBtn);
      }

      foot.appendChild(meta);
      foot.appendChild(actions);
      box.appendChild(foot);
      if (chatLog) chatLog.scrollTop = chatLog.scrollHeight;
      return readBtn;
    }

    async function readAIStream(response, onDelta) {
      const ctype = (response.headers.get('content-type') || '').toLowerCase();
      if (!ctype.includes('text/event-stream') || !response.body) {
        const data = await response.json();
        const text =
          data?.choices?.[0]?.message?.content ??
          data?.response ??
          data?.result?.response ??
          '';
        if (text) onDelta(text);
        return;
      }

      const reader = response.body.getReader();
      const decoder = new TextDecoder();
      let buffer = '';

      while (true) {
        const { value, done } = await reader.read();
        if (done) break;
        buffer += decoder.decode(value, { stream: true });
        const lines = buffer.split(/\r?\n/);
        buffer = lines.pop() || '';
        for (const rawLine of lines) {
          const line = rawLine.trim();
          if (!line.startsWith('data:')) continue;
          const payload = line.slice(5).trim();
          if (!payload || payload === '[DONE]') continue;
          try {
            const parsed = JSON.parse(payload);
            const delta =
              parsed?.choices?.[0]?.delta?.content ??
              parsed?.choices?.[0]?.message?.content ??
              (typeof parsed?.response === 'string' ? parsed.response : '');
            if (delta) onDelta(delta);
          } catch {
            // Skip partial or keep-alive SSE chunks safely.
          }
        }
      }
    }

    function resetStream() {
      if (!activeAbort) return;
      live2dBridge.chatTurn = null;
      activeAbort.abort();
      activeAbort = null;
      isStreamSpeaking = false;
      live2dBridge.setThinking(false);
      syncSpeaking();
      setStreamingUI(false);
    }

    async function streamAIReply(userText, isRetry) {
      if (isRetry) interruptVoice();
      resetStream();

      if (!isRetry) {
        chatHistory.push({ role: 'user', content: userText });
        while (chatHistory.length > 12) chatHistory.shift();
      } else if (chatHistory.length && chatHistory[chatHistory.length - 1].role === 'assistant') {
        chatHistory.pop();
      }

      const useByok = chatMode === 'byok';
      let endpoint = '/api/chat';
      let headers = { 'Content-Type': 'application/json' };
      let reqBody;
      let labelTag = freeModelLabel;

      if (useByok) {
        const norm = normalizeChatEndpoint(byok.baseUrl);
        if (norm.error) {
          const msg = appendMessage('assistant', `自定义接口配置有误：${norm.error}`, { isError: true, silent: true });
          if (msg) attachMessageFooter(msg.box, '配置检查', '', userText, true);
          return;
        }
        if (!byok.model.trim()) {
          const msg = appendMessage('assistant', '请先在「模型设置」中填写模型 ID（例如 deepseek-chat）。', { isError: true, silent: true });
          if (msg) attachMessageFooter(msg.box, '配置检查', '', userText, true);
          return;
        }
        if (!byok.apiKey.trim() && !norm.isLocal) {
          const msg = appendMessage('assistant', '请先在「模型设置」中填写 API Key（仅存于本标签页会话内存）。', { isError: true, silent: true });
          if (msg) attachMessageFooter(msg.box, '配置检查', '', userText, true);
          return;
        }
        endpoint = norm.endpoint;
        if (byok.apiKey.trim()) {
          headers.Authorization = `Bearer ${byok.apiKey.trim()}`;
        }
        labelTag = byok.model.trim().split('/').pop().slice(0, 24);
        reqBody = {
          model: byok.model.trim(),
          messages: [{ role: 'system', content: buildClientSystemPrompt() }, ...chatHistory],
          stream: true,
          temperature: 0.72,
          max_tokens: 480
        };
      } else {
        reqBody = {
          persona: activePersona,
          messages: chatHistory.slice(-12),
          mood: activeMood,
          focusActive: timerState === 'running',
          memories: byok.injectMemory ? activeMemories().slice(0, 8) : []
        };
      }

      const controller = new AbortController();
      activeAbort = controller;
      setStreamingUI(true);
      live2dBridge.beginChat(userText);
      live2dBridge.setThinking(true);

      const replyPersona = activePersona;
      const streamSpeaker = createStreamSpeaker(replyPersona);
      const started = performance.now();
      const entry = appendMessage('assistant', '正在收听暮色电台信号…', { streaming: true, silent: true });
      let fullText = '';
      let firstToken = false;
      let appliedStreamEmotion = false;

      try {
        const resp = await fetch(endpoint, {
          method: 'POST',
          headers,
          body: JSON.stringify(reqBody),
          signal: controller.signal
        });

        if (!resp.ok) {
          let errText = `请求失败（HTTP ${resp.status}）`;
          try {
            const errJson = await resp.json();
            errText = errJson?.error?.message || errJson?.error || errText;
          } catch {
            // Keep default HTTP error message.
          }
          if (useByok && resp.status === 401) {
            errText = 'API Key 验证未通过（HTTP 401），请核对密钥是否正确。';
          }
          throw new Error(errText);
        }

        const usedHeader = resp.headers.get('X-Echo-Model');
        if (usedHeader) {
          labelTag = usedHeader.includes('gemma-4') ? 'Gemma 4' : usedHeader.split('/').pop();
        }

        await readAIStream(resp, (delta) => {
          if (controller.signal.aborted) return;
          fullText += delta;
          const sub = resolveSubtitle(fullText);
          if (sub.emotion && !appliedStreamEmotion) {
            appliedStreamEmotion = true;
            live2dBridge.applyStreamEmotion(sub.emotion);
            streamSpeaker.setEmotion(sub.emotion);
          }
          if (!firstToken && (sub.main || sub.zh)) {
            firstToken = true;
            if (entry) setAssistantBody(entry, '');
            isStreamSpeaking = !ttsEnabled;
            if (isStreamSpeaking) live2dBridge.mouthTrack = { text: sub.main, startedMs: Date.now() };
            syncSpeaking();
          }
          if (firstToken) {
            streamSpeaker.feed(sub.main);
            if (isStreamSpeaking && live2dBridge.mouthTrack && sub.main.length - (live2dBridge.mouthTrack.text?.length || 0) >= 6) {
              live2dBridge.mouthTrack = { text: sub.main, startedMs: live2dBridge.mouthTrack.startedMs };
              live2dBridge.syncState();
            }
            if (entry) {
              setAssistantBody(entry, fullText);
              if (chatLog) chatLog.scrollTop = chatLog.scrollHeight;
            }
          }
        });

        controller.signal.throwIfAborted();
        if (!fullText.trim()) {
          throw new Error('模型未返回有效文本，请重试或更换模型。');
        }

        const finalSub = resolveSubtitle(fullText);
        if (finalSub.emotion) {
          if (!appliedStreamEmotion) live2dBridge.applyStreamEmotion(finalSub.emotion);
          streamSpeaker.setEmotion(finalSub.emotion);
        }
        streamSpeaker.flush(finalSub.main);

        chatHistory.push({ role: 'assistant', content: fullText });
        while (chatHistory.length > 12) chatHistory.shift();

        const elapsed = ((performance.now() - started) / 1000).toFixed(1);
        const needAutoRead = !streamSpeaker.started || streamSpeaker.failed;
        if (entry) {
          entry.box.classList.remove('is-streaming');
          const readBtn = attachMessageFooter(entry.box, `${labelTag} · ${elapsed}s`, fullText, userText, false, needAutoRead, replyPersona);
          if (streamSpeaker.started && !streamSpeaker.failed) {
            const cacheKey = replyPersona + ':' + finalSub.main.replace(/\s+/g, ' ').trim();
            streamSpeaker.bindButton(readBtn, cacheKey);
          }
        }
        live2dBridge.reactReply(fullText, { liveStream: true });
      } catch (err) {
        if (err && err.name === 'AbortError') {
          streamSpeaker.abort();
          if (entry) {
            entry.box.classList.remove('is-streaming');
            if (fullText) {
              setAssistantBody(entry, fullText);
              entry.body.textContent = `${entry.body.textContent}\n（已停止生成）`;
            } else {
              setAssistantBody(entry, '（已停止生成）');
            }
            attachMessageFooter(entry.box, '已中断', fullText, userText, false, false, replyPersona);
          }
          if (activeAbort === controller && fullText.trim()) {
            chatHistory.push({ role: 'assistant', content: fullText });
          }
        } else {
          streamSpeaker.abort();
          let message = err?.message || '网络连接异常，请稍后再试。';
          if (useByok && /Failed to fetch|NetworkError|Load failed/i.test(message)) {
            message = '浏览器直连失败：可能是接口地址不可达，或目标服务商未开放跨域（CORS）。可换用支持 CORS 的接口、切回「免费直聊」，或使用 Windows 桌面端直连。';
          }
          if (entry) {
            entry.box.classList.remove('is-streaming');
            entry.box.classList.add('is-error');
            entry.body.textContent = message;
            attachMessageFooter(entry.box, useByok ? '自定义 API 异常' : '免费通道提示', '', userText, true, false, replyPersona);
          }
        }
      } finally {
        if (activeAbort === controller) {
          if (!live2dBridge.chatTurn?.done) live2dBridge.chatTurn = null;
          live2dBridge.setThinking(false);
          isStreamSpeaking = false;
          if (!isTtsSpeaking) live2dBridge.mouthTrack = null;
          syncSpeaking();
          activeAbort = null;
          setStreamingUI(false);
        }
      }
    }

    async function testByokConnection() {
      const urlVal = byokUrlEl?.value || '';
      const modelVal = (byokModelEl?.value || '').trim();
      const keyVal = (byokKeyEl?.value || '').trim();
      const norm = normalizeChatEndpoint(urlVal);
      if (norm.error) {
        setByokStatus(norm.error, true);
        return;
      }
      if (!modelVal) {
        setByokStatus('请填写模型 ID。', true);
        return;
      }
      if (!keyVal && !norm.isLocal) {
        setByokStatus('请填写 API Key。', true);
        return;
      }
      setByokStatus('正在测试连接…', false);
      const t0 = performance.now();
      try {
        const headers = { 'Content-Type': 'application/json' };
        if (keyVal) headers.Authorization = `Bearer ${keyVal}`;
        const resp = await fetch(norm.endpoint, {
          method: 'POST',
          headers,
          body: JSON.stringify({
            model: modelVal,
            messages: [{ role: 'user', content: 'hi' }],
            max_tokens: 8,
            stream: false
          })
        });
        const ms = Math.round(performance.now() - t0);
        if (!resp.ok) {
          let detail = `HTTP ${resp.status}`;
          try {
            const j = await resp.json();
            if (j?.error?.message) detail = j.error.message.slice(0, 72);
          } catch {
            // Keep HTTP status.
          }
          setByokStatus(`连接失败：${detail}`, true);
          return;
        }
        setByokStatus(`连接成功（${ms}ms），可以点「保存并启用」`, false);
      } catch {
        setByokStatus('直连失败（多为网络不可达或服务商未开启浏览器 CORS）', true);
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
      interruptVoice();
      resetStream();
      appendMessage('user', text);

      if (text === '切换角色') {
        const order = ['claude', 'kurisu', 'gpt'];
        const nextId = order[(order.indexOf(activePersona) + 1) % order.length];
        applyPersona(nextId, true);
        return;
      }

      // 1. Local instant commands (always zero-latency, zero-token, matching Desktop Workflow.ps1)
      if (/^(使用早见沙织|切换gsv|切换浏览器语音)$/i.test(text)) {
        enableVoice(text === '切换浏览器语音' ? 'browser' : 'gsv', text === '使用早见沙织');
        appendMessage('assistant', gsv('status').textContent, { silent: true });
        return;
      }
      if (/^(语音状态|开启朗读|关闭朗读|停止朗读|开启麦克风|关闭麦克风)$/.test(text)) {
        if (text === '开启朗读' || text === '关闭朗读') setTts(text === '开启朗读');
        if (text.endsWith('麦克风')) setMic(text === '开启麦克风');
        appendMessage('assistant', text === '停止朗读' ? '已停止朗读。' : `${ttsBtn.textContent}，${micBtn.textContent}。`, { silent: true });
        return;
      }
      if (/^(取消|停止|结束)$/.test(text)) {
        cancelTimer(false);
        return;
      }

      const focusMatch = text.match(/专注\s*(\d{1,3})/);
      if (focusMatch) {
        const mins = Math.max(1, Math.min(180, Number(focusMatch[1])));
        startTimer(mins, `自定义专注`);
        appendMessage('assistant', companion().lines.focus(mins));
        return;
      }

      const planMatch = text.match(/安排\s*(\d{1,2}[:：]\d{2})\s+(.+?)(?:\s+(\d{1,3})\s*(?:分钟|min|m))?$/i);
      if (planMatch) {
        const timeStr = planMatch[1].replace('：', ':');
        const title = planMatch[2].trim();
        const mins = planMatch[3] ? Math.max(5, Math.min(180, Number(planMatch[3]))) : 25;
        addPlanRow(timeStr, title, mins);
        appendMessage('assistant', `已加入今日计划：${timeStr} ${title}（${mins} 分钟）。点击右侧 ▶ 可以立刻进入专注。`);
        return;
      }

      if (/^(?:查看|我的)?(?:长期)?记忆(?:列表)?[？?]?$/.test(text)) {
        const notes = activeMemories();
        if (!notes.length) {
          appendMessage('assistant', `${companion().name} 还没有保存长期记忆，试试输入「记住 #偏好 喜欢晚上 9 点后专注」。`);
        } else {
          const lines = notes.map((m, i) => `${i + 1}. ${m.tag ? `[${m.tag}] ` : ''}${m.content}`);
          appendMessage('assistant', `${companion().name} 的长期记忆（共 ${notes.length} 条，对话时${byok.injectMemory ? '已开启' : '未开启'}注入）：\n${lines.join('\n')}`);
        }
        return;
      }

      const memDel = text.match(/^(?:删除|忘掉)记忆\s*(?:第)?\s*(\d{1,2})\s*(?:条|项)?$/);
      if (memDel) {
        const idx = Number(memDel[1]) - 1;
        const removed = activeMemories()[idx];
        if (removed) {
          memories.splice(memories.indexOf(removed), 1);
          renderMemories();
          appendMessage('assistant', `已从 ${companion().name} 的长期记忆中删除：「${removed.content}」。`);
        } else {
          appendMessage('assistant', '没有找到对应序号的记忆，输入「查看记忆」可核对序号。');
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
          memories.unshift({ personaId: activePersona, tag, content: body });
          renderMemories();
          appendMessage('assistant', `已记住${tag ? ` [${tag}]` : ''}：「${body}」。仅在当前页面保留，启用记忆注入后供 AI 参考。`);
          return;
        }
      }

      // 2. Real AI streaming chat (Free Workers AI or Custom BYOK API)
      if ((chatMode === 'free' && freeAvailable) || chatMode === 'byok') {
        streamAIReply(text, false);
        return;
      }

      // 3. Offline Local Persona Rules fallback
      live2dBridge.beginChat(text);
      const lines = companion().lines;
      let reply = lines.fallback;
      if (/累了|好累|很累|太累|困了|休息|难过|不开心|疲れ|眠い|つらい|辛い|悲しい|落ち込|しんどい|休みたい/i.test(text)) reply = lines.rest;
      else if (/失败|报错|没(?:有)?(?:完成|成功|通过)|失敗|エラー|できな|出来な|うまくいか|成功しな|わからない/i.test(text)) reply = lines.struggle;
      else if (activePersona === 'kurisu' && /^(?:我的)?助手(?:[，。？、！!,\s]|$)|クリスティーナ|克里斯蒂娜|傲娇|ツンデレ/i.test(text)) reply = lines.assistant;
      else if (activePersona === 'gpt' && /龙角|龙尾|尾巴|龙翼|小蓝云|呆毛|傲娇|ツンデレ|初雪/.test(text)) reply = lines.dragon;
      else if (/你真可爱|可爱|喜欢你|你真厉害|かわいい|可愛い|大好き|きれいだね|優しいね/i.test(text)) reply = lines.praise;
      else if (/成功了|完成了|终于做到了|通过了|成功した|やったぞ|できた(?:よ|ぞ|！|$)|うまくいった/i.test(text)) reply = lines.success;
      else if (/循环|数组|C\s*语言|代码|编程|复习|ループ|配列|コード|プログラム|繰り返し|Ｃ言語|C言語/i.test(text)) reply = lines.study;
      else if (/你好|早安|早上好|晚上好|嗨|\bhi\b|hello|你是谁|在吗|こんにちは|おはよう|こんばんは|ただいま|はじめまして|自己紹介/i.test(text)) reply = lines.greeting;
      else if (/累|困|歇|休憩/i.test(text)) reply = lines.rest;
      appendMessage('assistant', reply);
    }

    function applyPersona(personaId, notify) {
      const next = (personaId === 'kurisu' || personaId === 'gpt') ? personaId : 'claude';
      const prevPersona = activePersona;
      if (notify && next === activePersona) {
        speakAutoWhisper(companion().lines.welcome);
        return;
      }
      if (notify) {
        interruptVoice();
        resetStream();
        clearTimeout(live2dBridge.gestureTimer);
        syncSpeaking();
        try { localStorage.setItem(PERSONA_KEY, next); } catch { /* Page only. */ }
        playCharacterTransition(next, prevPersona);
      }
      activePersona = next;
      updateSampleLabel();
      document.getElementById('home-reply')?.classList.remove('is-visible');
      if (next !== prevPersona) {
        live2dBridge.stance = next === 'gpt' ? 'relaxed' : 'folded';
        document.querySelectorAll('.is-playing').forEach(b => b.classList.remove('is-playing'));
      }
      const isGpt = next === 'gpt';
      const meta = PERSONA_UI[next] || PERSONA_UI.claude;

      const claudeNote = document.getElementById('claude-expr-note');
      if (claudeNote) claudeNote.hidden = next !== 'claude';
      const kurisuExpr = document.getElementById('kurisu-expressions');
      if (kurisuExpr) kurisuExpr.hidden = next !== 'kurisu';
      const gptExprRow = document.getElementById('gpt-expressions');
      if (gptExprRow) gptExprRow.hidden = !isGpt;
      const gptActRow = document.getElementById('gpt-actions');
      if (gptActRow) gptActRow.hidden = !isGpt;
      const cAct1 = document.getElementById('classic-actions-1');
      if (cAct1) cAct1.hidden = isGpt;
      const cAct2 = document.getElementById('classic-actions-2');
      if (cAct2) cAct2.hidden = isGpt;
      // All 3 personas now support dual-stance Folded / Relaxed!
      const stanceSep = document.getElementById('stance-sep');
      if (stanceSep) stanceSep.hidden = false;
      const stanceGrp = document.getElementById('stance-group');
      if (stanceGrp) stanceGrp.hidden = false;

      const profile = companion();
      document.querySelectorAll('[data-persona]').forEach(btn => {
        const selected = btn.dataset.persona === activePersona;
        btn.classList.toggle('is-active', selected);
        btn.setAttribute('aria-pressed', String(selected));
      });

      // Sync Overview Editorial Spotlight & Stage Studio Rail header!
      const spotImg = document.getElementById('hero-spotlight-img');
      if (spotImg) {
        if (notify && !live2dBridge.ready && !prefersReducedMotion && !document.documentElement.classList.contains('sky-still')) {
          spotImg.animate([{opacity:.72, transform:'translateY(12px) scale(.96)'}, {opacity:1, transform:'none'}],
            {duration:600, easing:'cubic-bezier(.22,1,.36,1)'});
        }
        spotImg.src = profile.portrait;
        spotImg.alt = `Project ECHO 角色 ${profile.name} 立绘`;
      }
      const spotName = document.getElementById('hero-spotlight-name');
      if (spotName) spotName.textContent = profile.name;
      const spotIdx = document.getElementById('hero-spotlight-index');
      if (spotIdx) spotIdx.textContent = `${meta.index} · ${meta.sub}`;
      const railTitle = document.getElementById('stage-rail-title');
      if (railTitle) railTitle.textContent = profile.name;
      const railTag = document.getElementById('stage-rail-tagline');
      if (railTag) railTag.textContent = meta.tagline;

      const archName = document.querySelector('.arch-name');
      if (archName) archName.textContent = profile.name;
      const frameEl = document.getElementById('arch-frame');
      if (frameEl) {
        frameEl.classList.toggle('is-kurisu', next === 'kurisu');
        frameEl.classList.toggle('is-gpt', isGpt);
        frameEl.setAttribute('aria-label', `轻点 ${profile.name} 触发互动轻语`);
      }
      const portrait = document.querySelector('.arch-character');
      if (portrait) {
        portrait.src = profile.portrait;
        portrait.alt = `Project ECHO 角色 ${profile.name} 立绘`;
      }
      if (live2dBridge.frame) live2dBridge.frame.title = `${profile.name} Live2D 交互舞台`;
      const foldedBtn = document.querySelector('[data-stance="folded"]');
      if (foldedBtn) foldedBtn.textContent = profile.foldedLabel;
      const relaxedBtn = document.querySelector('[data-stance=relaxed]');
      if (relaxedBtn) relaxedBtn.textContent = activePersona === 'gpt' ? '托云' : '垂手';
      const welcomeLine = profile.moodWhispers.gentle[0];
      const welcomeSub = resolveSubtitle(welcomeLine);
      const welcomeP = document.querySelector('.chat-welcome p');
      if (welcomeP) welcomeP.textContent = welcomeSub.main;
      const welcomeZh = document.getElementById('welcome-zh');
      if (welcomeZh) {
        welcomeZh.textContent = welcomeSub.zh;
        welcomeZh.hidden = !welcomeSub.zh;
      }
      if (chatInput) chatInput.placeholder = `给 ${profile.name} 写一条消息，或输入「切换角色」「专注 5」…`;
      live2dBridge.chatTurn = null;
      chatHistory.length = 0;
      if (chatLog) chatLog.replaceChildren();
      appendMessage('assistant', notify ? profile.lines.greeting : profile.lines.welcome, { silent: true });
      syncChatModeUI();
      renderMemories();
      applyWebTheme();
      live2dBridge.syncPersona();
      live2dBridge.emotion = live2dBridge.mood === 'focus' ? (isGpt ? 'serious' : 'focus') : (isGpt ? 'daily' : 'smile');
      live2dBridge.syncState();
      if (notify) {
        showWhisper(profile.lines.greeting);
        speakAutoWhisper(profile.lines.greeting);
      } else {
        const wEl = document.getElementById('arch-whisper');
        if (wEl) renderWhisperContent(wEl, profile.moodWhispers[activeMood][0]);
      }
    }

    // Expose persona switcher for Overview Gallery cards ("进入舞台")
    window.__echoApplyPersona = applyPersona;

    document.querySelectorAll('[data-persona]').forEach(btn => {
      btn.addEventListener('click', () => applyPersona(btn.dataset.persona, true));
    });

    // Wire model settings drawer & controls
    modelToggleBtn?.addEventListener('click', () => {
      setDrawerOpen(modelDrawer ? modelDrawer.hidden : false);
    });

    document.querySelectorAll('[data-chat-mode]').forEach((btn) => {
      btn.addEventListener('click', () => {
        chatMode = btn.dataset.chatMode || 'free';
        setByokStatus('', false);
        syncChatModeUI();
      });
    });

    memoryToggle?.addEventListener('change', () => {
      byok.injectMemory = Boolean(memoryToggle.checked);
      persistConfig();
    });

    document.querySelectorAll('#model-settings-panel .preset-chip').forEach((chip) => {
      chip.addEventListener('click', () => {
        if (byokUrlEl) byokUrlEl.value = chip.dataset.url || '';
        if (byokModelEl) byokModelEl.value = chip.dataset.model || '';
        setByokStatus('已填充预设，请填入对应 API Key 后保存。', false);
      });
    });

    byokSaveBtn?.addEventListener('click', () => {
      const urlVal = (byokUrlEl?.value || '').trim();
      const modelVal = (byokModelEl?.value || '').trim();
      const keyVal = (byokKeyEl?.value || '').trim();
      const promptVal = (byokPromptEl?.value || '').trim();
      const norm = normalizeChatEndpoint(urlVal);
      if (norm.error) {
        setByokStatus(norm.error, true);
        return;
      }
      if (!modelVal) {
        setByokStatus('请填写模型 ID。', true);
        return;
      }
      if (!keyVal && !norm.isLocal) {
        setByokStatus('请填写 API Key。', true);
        return;
      }
      byok.baseUrl = urlVal;
      byok.model = modelVal;
      byok.apiKey = keyVal;
      byok.customPrompt = promptVal;
      persistConfig();
      chatMode = 'byok';
      syncChatModeUI();
      setByokStatus('已保存并切换到自定义 API 模式。', false);
      setTimeout(() => setDrawerOpen(false), 650);
    });

    byokTestBtn?.addEventListener('click', testByokConnection);

    byokClearKeyBtn?.addEventListener('click', () => {
      byok.apiKey = '';
      if (byokKeyEl) byokKeyEl.value = '';
      persistConfig();
      setByokStatus('已清空本页会话密钥。', false);
    });

    chatClearBtn?.addEventListener('click', () => {
      interruptVoice();
      resetStream();
      live2dBridge.chatTurn = null;
      chatHistory.length = 0;
      live2dBridge.syncState();
      if (chatLog) {
        chatLog.innerHTML = '';
      }
      appendMessage('assistant', companion().lines.welcome, { silent: true });
    });

    chatForm?.addEventListener('submit', (e) => {
      e.preventDefault();
      interruptVoice();
      if (activeAbort && chatInput?.value.trim() !== '切换角色') {
        activeAbort.abort();
        return;
      }
      if (!chatInput) return;
      handleUserInput(chatInput.value);
      chatInput.value = '';
    });

    document.querySelectorAll('.prompt-chip').forEach((chip) => {
      chip.addEventListener('click', () => handleUserInput(chip.dataset.prompt || ''));
    });

    // Probe /api/chat capability so local static previews degrade gracefully
    loadSavedConfig();
    applyPersona(activePersona, false);
    syncTimerUI();

    fetch('/api/chat', { method: 'GET', cache: 'no-store' })
      .then((res) => (res.ok ? res.json() : null))
      .then((info) => {
        if (info && info.available) {
          freeAvailable = true;
          if (info.displayName) freeModelLabel = info.displayName.split('·')[0].trim();
        } else {
          freeAvailable = false;
          if (freeModeNote) {
            freeModeNote.textContent =
              '当前预览环境未挂载 Cloudflare Workers AI 绑定；线上官网部署后自动激活免费直聊，现在可先切到「自定义 API」或「仅本地规则」。';
          }
        }
        syncChatModeUI();
      })
      .catch(() => {
        freeAvailable = false;
        syncChatModeUI();
      });
  }

  /* -------------------------------------------------------------
     6. Editorial Multi-View Router, Disclosure Accordions & Utilities
     ------------------------------------------------------------- */
  function initUtilities() {
    // Copy button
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

    // Multi-View Router: overview | stage | radio (zero-reload Live2D persistence!)
    let routeFlashTimer = 0;
    function setView(viewName, opts = {}) {
      const valid = (viewName === 'stage' || viewName === 'radio') ? viewName : 'overview';
      const current = document.body.dataset.view || 'overview';
      if (valid === current && !opts.force) return;

      const pageCurtain = document.getElementById('page-curtain');
      if (pageCurtain && !prefersReducedMotion && !opts.silent) {
        clearTimeout(routeFlashTimer);
        pageCurtain.classList.add('is-flashing');
        routeFlashTimer = setTimeout(() => pageCurtain.classList.remove('is-flashing'), 190);
      }

      document.body.dataset.view = valid;
      live2dBridge.mount(valid);
      document.querySelectorAll('.nav-view-btn[data-nav-view]').forEach((btn) => {
        const active = btn.dataset.navView === valid;
        btn.classList.toggle('is-active', active);
        if (active) btn.setAttribute('aria-current', 'page');
        else btn.removeAttribute('aria-current');
      });

      if (!opts.skipHash) {
        const targetHash = `#${valid}`;
        if (location.hash !== targetHash) {
          try { history.replaceState(null, '', targetHash); } catch (_) {}
        }
      }
      if (!opts.silent) {
        window.scrollTo({ top: 0, behavior: prefersReducedMotion ? 'auto' : 'smooth' });
      }
      // Notify iframe to refit cleanly to its new viewport dimensions!
      if (valid !== 'overview') {
        setTimeout(() => {
          try { window.dispatchEvent(new Event('resize')); } catch (_) {}
        }, 60);
      }
    }

    document.querySelectorAll('[data-nav-view]').forEach((el) => {
      el.addEventListener('click', (e) => {
        if (el.tagName === 'A') e.preventDefault();
        setView(el.dataset.navView);
      });
    });

    // Companion Gallery cards -> enter dedicated Live2D Stage with theatrical transition!
    document.querySelectorAll('[data-open-stage]').forEach((card) => {
      const openPersonaStage = () => {
        const target = card.dataset.openStage;
        setView('stage');
        if (typeof window.__echoApplyPersona === 'function') {
          if (target !== activePersona) {
            window.__echoApplyPersona(target, true);
          } else {
            playCharacterTransition(target, target);
          }
        }
      };
      card.addEventListener('click', openPersonaStage);
      card.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); openPersonaStage(); }
      });
    });

    // Initial view from URL query (?view=stage|radio) or hash (#stage|#radio|#preview)
    const qView = new URLSearchParams(location.search).get('view');
    const h = (location.hash || '').replace(/^#/, '').toLowerCase();
    const initialView = (qView === 'stage' || qView === 'radio' || qView === 'overview')
      ? qView
      : (h === 'stage' ? 'stage' : (h === 'radio' || h === 'preview' ? 'radio' : 'overview'));
    setView(initialView, { force: true, silent: true, skipHash: !qView && !h });

    window.addEventListener('hashchange', () => {
      const nh = (location.hash || '').replace(/^#/, '').toLowerCase();
      if (nh === 'stage' || nh === 'radio' || nh === 'overview') setView(nh, { skipHash: true });
      else if (nh === 'preview') setView('radio', { skipHash: true });
    });

    // Progressive Disclosure Accordion (Capabilities: single-open editorial rhythm)
    document.querySelectorAll('[data-accordion-group]').forEach((group) => {
      const items = Array.from(group.querySelectorAll('.disclosure-item'));
      items.forEach((item) => {
        const trigger = item.querySelector('.disclosure-trigger');
        if (!trigger) return;
        trigger.addEventListener('click', () => {
          const opening = !item.classList.contains('is-open');
          items.forEach((other) => {
            other.classList.remove('is-open');
            const t = other.querySelector('.disclosure-trigger');
            if (t) t.setAttribute('aria-expanded', 'false');
          });
          if (opening) {
            item.classList.add('is-open');
            trigger.setAttribute('aria-expanded', 'true');
          }
        });
      });
    });

    // Segmented Reference Switcher (三步启动 | 七大模块 | 实机画面)
    const refTabs = Array.from(document.querySelectorAll('[data-ref-tab]'));
    refTabs.forEach((tab) => {
      tab.addEventListener('click', () => {
        const key = tab.dataset.refTab;
        refTabs.forEach((t) => {
          const on = t === tab;
          t.classList.toggle('is-active', on);
          t.setAttribute('aria-selected', String(on));
        });
        ['start', 'modules', 'desktop'].forEach((k) => {
          const p = document.getElementById(`ref-panel-${k}`);
          if (p) p.hidden = k !== key;
        });
      });
    });

    // Interactive 7-Module Explorer (Click chip -> reveal details)
    const MODULES = {
      desktop: {
        title: 'Echo Desktop',
        status: 'STAGE 01–04 · 已落地',
        desc: 'Windows WPF 暮色电台与信号站双视图、DirectComposition 透明桌宠、月光初雪 / 暮色暖金双主题联动与本地 WebView2 Live2D 舞台宿主。'
      },
      core: {
        title: 'Echo Core',
        status: 'STAGE 01–02 · 已落地',
        desc: '本地离线规则引擎、事件路由（start / message / tick / due）、专注状态机、今日计划表与可选 OpenAI SSE 流式对话。'
      },
      persona: {
        title: 'Echo Persona',
        status: '三角色常驻 · 已落地',
        desc: '内置 Claude、牧濑红莉栖与 GPT 龙娘三位独立人格；切换时同步双站姿立绘、专属主题、日语字幕与各自隔离的记忆库。'
      },
      memory: {
        title: 'Echo Memory',
        status: 'M3 · 已落地',
        desc: '用户主动保存、搜索、标签、置顶与修改的长期记忆，默认按角色严格隔离并原子保存于本机，可随时开关 API 上下文注入。'
      },
      voice: {
        title: 'Echo Voice',
        status: 'M4 · 已落地',
        desc: '支持本地 GPT-SoVITS 原声引擎、浏览器朗读与按键说话，各角色音色严格隔离绝不借用，朗读时同步 Live2D 音素口型且随时可打断。'
      },
      life: {
        title: 'Echo Life',
        status: 'M5 · 已落地',
        desc: '确定性角色日常节律与能量状态机，柔和驱动待机情绪与桌面陪伴氛围，并支持 127.0.0.1 本地 QQ / AstrBot 回环桥接。'
      },
      future: {
        title: 'Echo Mobile & Robotics',
        status: 'STAGE 05–06 · 规划中',
        desc: '后续规划手机端安全配对与跨端消息同步，并逐步将表情与状态协议延伸至实体陪伴硬件。'
      }
    };
    const modChips = Array.from(document.querySelectorAll('[data-mod]'));
    modChips.forEach((chip) => {
      chip.addEventListener('click', () => {
        const info = MODULES[chip.dataset.mod];
        if (!info) return;
        modChips.forEach((c) => c.classList.toggle('is-active', c === chip));
        const t = document.getElementById('mod-title');
        const s = document.getElementById('mod-status');
        const d = document.getElementById('mod-desc');
        if (t) t.textContent = info.title;
        if (s) s.textContent = info.status;
        if (d) d.textContent = info.desc;
      });
    });

    // Stage Studio Control Rail 3-Tab Switcher (姿态与镜头 | 表情 | 互动动作)
    const railTabs = Array.from(document.querySelectorAll('[data-rail-tab]'));
    const railPanes = Array.from(document.querySelectorAll('[data-rail-pane]'));
    railTabs.forEach((tab) => {
      tab.addEventListener('click', () => {
        const key = tab.dataset.railTab;
        railTabs.forEach((t) => {
          const on = t === tab;
          t.classList.toggle('is-active', on);
          t.setAttribute('aria-selected', String(on));
        });
        railPanes.forEach((p) => {
          const on = p.dataset.railPane === key;
          p.hidden = !on;
          p.classList.toggle('is-active', on);
        });
      });
    });
  }

  renderArchDial();
  initDustCanvas();
  initHeroInteraction();
  initRadioSandbox();
  initUtilities();
})();


const skyToggle = document.querySelector('.sky-toggle');
skyToggle?.addEventListener('click', () => {
  const still = document.documentElement.classList.toggle('sky-still');
  skyToggle.textContent = still ? '▶' : 'Ⅱ';
  skyToggle.title = still ? '播放背景动效' : '暂停背景动效';
  skyToggle.setAttribute('aria-label', skyToggle.title);
  document.getElementById('dust-canvas').hidden = still;
});
