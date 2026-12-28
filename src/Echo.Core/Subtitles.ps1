# Bilingual Japanese + Chinese subtitle parser and built-in translation table. No WPF dependency.
Set-StrictMode -Version Latest

$script:EchoSubtitleMap=@{
    # Claude shipped persona lines
    '今日は何から始めようか。時間は私が見ておくね。'='今天先从哪里开始呢？时间由我来帮你看着吧。'
    'こんにちは、Claudeです。いちばん難しそうなところから、一緒に少しずつ進めようか。'='你好，我是 Claude。从最难的地方开始，我们一起一点点推进吧。'
    'ちょっと手を休めよう。お水を一口飲んで、窓の外を眺めてみてね。'='稍微停下手头的事歇会儿吧。喝一口水，看看窗外放松一下。'
    '小さな数字で試そう。ループが3回終わったとき、i と sum はいくつになるかな？ 一行ずつ確かめてみよう。'='用小一点的数字来试试吧。循环结束 3 次后，i 和 sum 各是多少呢？我们一行一行核对一下。'
    'お疲れさま。できたことを一つ書き留めたら、立ち上がって少し伸びをしよう。'='辛苦啦。把完成的事记下一条，然后站起来伸个懒腰吧。'
    'ありがとう。そう言ってもらえると、ちょっと照れるね。'='谢谢你。被你这么一说，我都有点不好意思了呢。'
    'やったね！ ここまで頑張ったかいがあったね。'='太棒啦！努力到现在果然没有白费呢。'
    'うまくいかなくても大丈夫。どこまでできたか、一緒に見てみよう。'='一时没顺利也没关系。我们一起来看看已经做到哪一步了吧。'
    '今はオフラインだよ。「你好」や「专注 5」も試してみてね。'='现在处于离线模式哦。也可以试试输入「你好」或「专注 5」。'

    # Kurisu shipped persona lines
    '今日はどの課題から取りかかる？ ノートを広げて。一緒に見てあげる。'='今天先从哪个课题着手？把笔记本摊开，我陪你一起看。'
    '牧瀬紅莉栖よ。先に言っとくけど、助手って呼ばないで。……で、どこでつまずいたの？'='我是牧濑红莉栖。先说好，别叫我助手。……那么，你卡在哪里了？'
    'ちょっと休んだら？ ノートはここに置いといて。……私もここにいるから。'='要不稍微休息一下？笔记本放这儿就行。……我也会待在这儿陪着你。'
    'まだ実行しないで。まず i と sum の初期値を書いて、3回分だけ手で計算してみて。最初にずれたところが手がかりよ。'='先别急着运行。把 i 和 sum 的初始值写下来，手动算 3 轮看看。最先出现偏差的地方就是线索。'
    '時間よ。予想と違っても結果は記録して。……さっきの着眼点、よかったわ。'='时间到了。就算和预期不同也要把结果记下来。……刚才那个切入点很不错哦。'
    'な、何よ、急にそんなこと言って……。'='干、干嘛啦，突然说这种话……'
    'やるじゃない。もう一度、同じ結果が出るか確かめましょ。'='挺能干的嘛。再确认一次，看看能不能复现同样的结果吧。'
    'どこで予想とずれたの？ 最初から順に確かめるわよ。'='哪里和预期对不上了？我们从头按顺序排查一遍。'
    'だから、助手じゃないってば。……で、何を手伝えばいいの？'='都说了我不是助手啦！……所以，要我帮什么忙？'
    '今はオフラインよ。「你好」か「专注 5」を試してみて。'='现在是离线状态哦。试试输入「你好」或「专注 5」吧。'

    # Audition / generic greeting
    'こんにちは。今日も一緒に頑張ろうね。'='你好呀。今天也要一起加油哦。'
    'おかえりなさい。今日は何から始めようか。時間は私が見ておくね。'='欢迎回来。今天先从哪里开始呢？时间由我来帮你看着吧。'

    # Claude tap replies
    '集中していてね。時間は私が見ておくよ。'='专心忙你的吧，时间由我来帮你看着。'
    '今は集中する時間だね。あと少しだけ進めよう。'='现在是专注时间哦，再往前推进一点吧。'
    'うん、集中が終わったらゆっくり話そう。'='嗯，等专注结束我们再慢慢聊。'
    'うん、ここにいるよ。'='嗯，我就在这里哦。'
    'そのくらいがちょうどいいな。'='这样刚刚好呢。'
    '静かにそばにいるね。'='我会安安静静陪在你身边的。'
    '頭をなでてくれたの？ お花も揺れたよ。'='摸我的头了吗？头上的小花也跟着晃起来了呢。'
    'ふふっ、また頭をなでてくれたんだね。'='呵呵，又摸我头了呢。'
    '頭をなでてもらって元気が出たよ。次は私の番！'='被你摸摸头就充满精神啦，下次换我来！'
    'ふふ、優しい手だね。'='呵呵，你的手好温柔呀。'
    'そっと触れたから、風かと思ったよ。'='你碰得好轻，我还以为是风吹过呢。'
    'もう一回なでたら、リボンがほどけちゃうよ。'='再摸一次的话，蝴蝶结都要散开啦。'
    '静かに見守ってるね。'='我会安静地守着你哦。'
    '静かにここに座っていよう。'='就安安静静坐在这里陪你吧。'
    '静かな時間だね。焦らなくていいよ。'='好安静的时光呀，不用着急哦。'
    '一緒に何かしようか？'='要不要一起做点什么？'
    '小さな目標を一つ決めたら、私が時間を計るね。'='先定一个小目标吧，我来帮你计时。'
    '今日はどんなことがあった？'='今天发生了什么事呀？'
    '今日はどこから続けようか。'='今天从哪里继续呢？'
    'うん、聞いてるよ。'='嗯，我在听哦。'
    'さっきは何をしてたの？'='刚才在忙什么呢？'
    '一緒に少し休もうか。'='要不要一起歇一会儿？'

    # Kurisu tap replies
    'まだ集中する時間よ。ここまで計算してしまいましょ。'='现在还是专注时间哦，先把这部分算完吧。'
    '集中してる間は、疑問点を余白に書いといて。'='专注期间有疑问就先记在空白处。'
    '集中が切れるでしょ。話は後で聞くから。'='会打断思路的吧，有话等会儿再听你说。'
    'ん……髪、乱さないでね。'='唔……别把我的头发弄乱呀。'
    '髪に何かついてる？'='头发上沾到什么了吗？'
    'そっとして。今考えてるの。'='别吵，我现在正在思考呢。'
    'ちょっと、頭をなでても実験は進まないわよ！'='喂，光摸头实验可不会自己推进哦！'
    'また？ 対照実験はどうするつもり？'='又来？那对照实验你打算怎么办？'
    '髪に触れたら記憶が読めるとでも？'='摸摸头发就能读取记忆吗？怎么可能。'
    '髪に何か……？ ただなでたかっただけ？'='头发上有什么吗……？还是说只是想摸摸而已？'
    'せっかく前髪を整えたのに。'='我好不容易才把刘海理好的说。'
    'もう、手をどけてよ。……怒ってないから。'='真是的，把手拿开啦。……我才没有生气。'
    'ノートを読んでるところよ。'='我正在看笔记呢。'
    '続けて。静かに待ってるから。'='你继续吧，我会安静等着的。'
    '結論を急ぐことはないわ。'='不用急着下结论哦。'
    '新しい仮説？ 聞かせて。'='有新假设了？说来听听。'
    '結論は後よ。まずデータを見せて。'='结论放后面，先把数据拿给我看。'
    '紅莉栖でいいの。助手って呼ばないで！'='叫我红莉栖就好，别叫助手！'
    '詰まった？ ノートをこっちに寄せて。'='卡住了？把笔记本挪过来点。'
    '聞いてるわよ。どこが引っかかるの？'='我在听哦，是哪里想不通？'
    'コーヒー、冷めちゃった。……少し休まない？'='咖啡都凉了。……要不要稍微歇会儿？'

    # Proactive idle check-ins
    'もう夜も遅いね。ひと息ついて、肩を回してみたら？'='已经很晚啦。喘口气，活动一下肩膀吧？'
    'おはよう。今日は何から始めようか。'='早安。今天先从哪里开始呢？'
    'お昼だね。ご飯を食べて、少し目を休めよう。'='到中午啦。吃顿饭，让眼睛也休息一下吧。'
    'ちょっと伸びをして、25分だけ集中してみる？'='伸个懒腰，要不要先专注 25 分钟试试？'
    '今日も一日お疲れさま。少し話そうか。'='今天一整天辛苦啦，要不要聊一会儿？'
}

function Normalize-EchoSubtitleKey([string]$Text) {
    if (!$Text) { return '' }
    return ($Text -replace '\s+',' ').Trim()
}

function Split-EchoBilingualText([string]$Text) {
    if (!$Text) { return [pscustomobject]@{ Main=''; Zh=''; Emotion=''; HasExplicitZh=$false } }
    $raw=$Text.Replace("`r`n","`n").Replace("`r","`n").Trim()
    $emotion=''
    # Strip optional leading emotion tag "[EMO:comfort]" (or partial streaming prefix "[EMO...")
    if ($raw -match '(?si)^\[EMO\s*:\s*([a-z]+)\]\s*(.*)$') {
        $emotion=$Matches[1].ToLowerInvariant()
        $raw=$Matches[2].Trim()
    } elseif ($raw -match '(?i)^\[E(?:M(?:O(?::[a-z]*)?)?)?\]?$') {
        return [pscustomobject]@{ Main=''; Zh=''; Emotion=''; HasExplicitZh=$false }
    }
    # Explicit bilingual marker emitted by online AI model:
    #   <Japanese text>
    #   [ZH] <Chinese translation>
    # Also accept 【中文】 / （中文：...） on a trailing line.
    if ($raw -match '(?s)^(?<main>.+?)\n+\s*(?:\[ZH\]|【中文】|中文[:：])\s*(?<zh>.+?)\s*$') {
        $main=$Matches['main'].Trim()
        $zh=$Matches['zh'].Trim()
        if ($main -and $zh) {
            return [pscustomobject]@{ Main=$main; Zh=$zh; Emotion=$emotion; HasExplicitZh=$true }
        }
    }
    # Handle streaming partial tag "[ZH" at the very tail so raw tag never flashes during streaming.
    if ($raw -match '(?s)^(?<main>.+?)\n+\s*\[Z(?:H\]?)?\s*$') {
        return [pscustomobject]@{ Main=$Matches['main'].Trim(); Zh=''; Emotion=$emotion; HasExplicitZh=$false }
    }
    return [pscustomobject]@{ Main=$raw; Zh=''; Emotion=$emotion; HasExplicitZh=$false }
}

function Resolve-EchoSubtitle([string]$Text) {
    $split=Split-EchoBilingualText $Text
    if ($split.HasExplicitZh -or !$split.Main) {
        return [pscustomobject]@{ Main=$split.Main; Zh=$split.Zh }
    }
    $main=$split.Main
    # Pure Chinese / non-Japanese system text needs no duplicate Chinese subtitle.
    if ($main -notmatch '[ぁ-ゖァ-ヺ]') {
        return [pscustomobject]@{ Main=$main; Zh='' }
    }
    $key=Normalize-EchoSubtitleKey $main
    if ($script:EchoSubtitleMap.ContainsKey($key)) {
        return [pscustomobject]@{ Main=$main; Zh=$script:EchoSubtitleMap[$key] }
    }
    # Template matches (focus start, plan completion suffix, proactive plan check-ins & due reminders).
    if ($key -match '^これから(\d+)分は、目の前のことに集中しよう。時間になったら声をかけるね。$') {
        return [pscustomobject]@{ Main=$main; Zh="接下来的 $($Matches[1]) 分钟，先专心做好眼前的事吧。时间到了我会叫你。" }
    }
    if ($key -match '^これから(\d+)分、この仮説だけ検証するわよ。他のアイデアは余白にメモしておいて。$') {
        return [pscustomobject]@{ Main=$main; Zh="接下来的 $($Matches[1]) 分钟，只专注验证这一个假设。其他想法先记在空白处。" }
    }
    if ($key -match '^「(.+?)」专注完成！已自动勾选今日计划。(.+)$') {
        $tail=Resolve-EchoSubtitle $Matches[2]
        if ($tail.Zh) {
            return [pscustomobject]@{ Main=$main; Zh="「$($Matches[1])」专注完成！$($tail.Zh)" }
        }
    }
    if ($key -match '^少し休めた？\s*(.+?)「(.+?)」、準備ができたら「计划」から(\d+)分だけ集中してみよう。$') {
        $when=if ($Matches[1] -match '^(\d{2}:\d{2})') { "$($Matches[1]) 的" } else { '今天的' }
        return [pscustomobject]@{ Main=$main; Zh="稍微缓过来了吗？$($when)「$($Matches[2])」，准备好了就从「计划」开 $($Matches[3]) 分钟专注试试吧。" }
    }
    if ($key -match '^今日の予定は(\d+)\s*件、全部終わったね。お疲れさま。ゆっくり休んでね。$') {
        return [pscustomobject]@{ Main=$main; Zh="今天的 $($Matches[1]) 项计划全部完成啦。辛苦了，好好休息吧。" }
    }
    if ($key -match '^(\d{2}:\d{2})だね。「(.+?)」の時間だよ。予定は(\d+)分だよ。$') {
        return [pscustomobject]@{ Main=$main; Zh="$($Matches[1]) 到点啦，该做「$($Matches[2])」咯，预计 $($Matches[3]) 分钟。" }
    }
    return [pscustomobject]@{ Main=$main; Zh='' }
}

function Get-EchoKnownJapaneseLines($Personas) {
    # Returns @{ claude = string[]; kurisu = string[] } of all shipped built-in lines for pre-synthesis caching.
    $claude=[Collections.Generic.List[string]]::new()
    $kurisu=[Collections.Generic.List[string]]::new()
    $add={
        param($list,[string]$line)
        if ($line -and $line.Trim() -and !$list.Contains($line)) { [void]$list.Add($line) }
    }
    foreach ($p in $Personas) {
        if ($p.id -eq 'kurisu') { $target=$kurisu }
        elseif ($p.id -eq 'claude') { $target=$claude }
        else { continue }
        foreach ($k in 'greeting','welcome','rest','finish','success','praise','struggle','study','assistant','fallback') {
            if ($p.PSObject.Properties[$k]) { & $add $target ([string]$p.$k) }
        }
        if ($p.PSObject.Properties['focus'] -and $p.focus) {
            foreach ($mins in 5,15,25,30,45,60) {
                & $add $target (([string]$p.focus).Replace('{minutes}',[string]$mins))
            }
        }
    }
    & $add $claude 'こんにちは。今日も一緒に頑張ろうね。'
    & $add $kurisu 'こんにちは。今日も一緒に頑張ろうね。'
    foreach ($line in @(
        '集中していてね。時間は私が見ておくよ。','今は集中する時間だね。あと少しだけ進めよう。','うん、集中が終わったらゆっくり話そう。',
        'うん、ここにいるよ。','そのくらいがちょうどいいな。','静かにそばにいるね。',
        '頭をなでてくれたの？　お花も揺れたよ。','ふふっ、また頭をなでてくれたんだね。','頭をなでてもらって元気が出たよ。次は私の番！',
        'ふふ、優しい手だね。','そっと触れたから、風かと思ったよ。','もう一回なでたら、リボンがほどけちゃうよ。',
        '静かに見守ってるね。','静かにここに座っていよう。','静かな時間だね。焦らなくていいよ。',
        '一緒に何かしようか？','小さな目標を一つ決めたら、私が時間を計るね。','今日はどんなことがあった？',
        '今日はどこから続けようか。','うん、聞いてるよ。','さっきは何をしてたの？','一緒に少し休もうか。',
        'もう夜も遅いね。ひと息ついて、肩を回してみたら？','おはよう。今日は何から始めようか。','お昼だね。ご飯を食べて、少し目を休めよう。',
        'ちょっと伸びをして、25分だけ集中してみる？','今日も一日お疲れさま。少し話そうか。'
    )) { & $add $claude $line }
    foreach ($line in @(
        'まだ集中する時間よ。ここまで計算してしまいましょ。','集中してる間は、疑問点を余白に書いといて。','集中が切れるでしょ。話は後で聞くから。',
        'ん……髪、乱さないでね。','髪に何かついてる？','そっとして。今考えてるの。',
        'ちょっと、頭をなでても実験は進まないわよ！','また？　対照実験はどうするつもり？','髪に触れたら記憶が読めるとでも？',
        '髪に何か……？　ただなでたかっただけ？','せっかく前髪を整えたのに。','もう、手をどけてよ。……怒ってないから。',
        'ノートを読んでるところよ。','続けて。静かに待ってるから。','結論を急ぐことはないわ。',
        '新しい仮説？　聞かせて。','結論は後よ。まずデータを見せて。','紅莉栖でいいの。助手って呼ばないで！',
        '詰まった？　ノートをこっちに寄せて。','聞いてるわよ。どこが引っかかるの？','コーヒー、冷めちゃった。……少し休まない？',
        'もう夜も遅いね。ひと息ついて、肩を回してみたら？','おはよう。今日は何から始めようか。','お昼だね。ご飯を食べて、少し目を休めよう。',
        'ちょっと伸びをして、25分だけ集中してみる？','今日も一日お疲れさま。少し話そうか。'
    )) { & $add $kurisu $line }
    return [pscustomobject]@{ claude=@($claude.ToArray()); kurisu=@($kurisu.ToArray()) }
}
