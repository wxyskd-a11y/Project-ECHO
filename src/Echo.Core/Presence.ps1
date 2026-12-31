# Companion presence state, action differentials, and local Live2D/media asset discovery. No WPF dependency.
Set-StrictMode -Version Latest

function Get-EchoTextEmotion([string]$Text='', [string]$Mood='ready', [string]$PersonaId='') {
    if ($PersonaId -eq 'gpt') {
        if ($Mood -eq 'focus') { return 'serious' }
        if ($Mood -eq 'happy') { return 'proud' }
        if ([string]::IsNullOrWhiteSpace($Text)) { return 'daily' }
        if ($Text -match 'びっくり|まさか|本当[？?]|居然|竟然|真的吗|不会吧|天哪|没想到|？！|！？|\b(wow|whoa)\b|\breally\?') { return 'surprised' }
        if ($Text -match '吃醋|嫉妒|私にはこの子|claude|クロード') { return 'jealous' }
        if ($Text -match '鼓脸|ほっぺ|ぷく|鼓起脸') { return 'puff' }
        if ($Text -match '照れ|急に褒め|恥ずかし|害羞|不好意思|脸红|夸我|別に、嫌じゃない') { return 'shy' }
        if ($Text -match '哼|才不是|べつに|傲娇|ツンデレ|勘違い|角は飾りじゃない') { return 'tsundere' }
        if ($Text -match '嫌弃|烦死了|离远点|そこは私の頭|また戻ってきた|啧') { return 'disdain' }
        if ($Text -match '无语|真是服了|またそのミス|……はあ') { return 'speechless' }
        if ($Text -match '坏笑|ふふっ、引っかかった|看穿你了|有意思') { return 'smirk' }
        if ($Text -match 'やめてよ|しっぽ|怒|生气|不准|讨厌|别熬夜|\b(hmph|angry)\b') { return 'angry' }
        if ($Text -match '眠|困|打哈欠|好困|睡着|おやすみ') { return 'sleepy' }
        if ($Text -match '委屈|悲しい|寂しい|难过|抱歉|对不起|失落|\b(sorry|sad)\b') { return 'hurt' }
        if ($Text -match 'お茶にしよ|お疲れ|休も|無理しな|辛苦|别勉强|歇会儿|おかえり|優しく') { return 'gentle' }
        if ($Text -match 'ほら、できた|やった|やるじゃない|おめでとう|太棒|成功|完成|真棒|\b(awesome|great)\b') { return 'proud' }
        if ($Text -match '変数|エラー|コード|検証|確認|最初|代码|报错|推导|分析') { return 'serious' }
        if ($Text -match 'ありがとう|おはよう|こんにちは|谢谢|你好|浅笑') { return 'smile' }
        return 'daily'
    }
    if ($Mood -eq 'focus') { return 'focus' }
    if ($Mood -eq 'happy') { return 'happy' }
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    if ($Text -match 'びっくり|まさか|本当[？?]|居然|竟然|真的吗|不会吧|天哪|没想到|诶|咦|哇|？！|！？|\b(wow|whoa)\b|\breally\?') { return 'surprised' }
    if ($Text -match '照れ|急に|恥ずかし|褒め|害羞|不好意思|脸红|摸头|发带|夸我|谢谢你|多谢|喜欢你|乖|红了脸|\b(blush|shy|thank you)\b') { return 'shy' }
    if ($Text -match '助手じゃない|ってば|やめてよ|哼|气鼓鼓|不准|讨厌|生气|别熬夜|快去睡|不行哦|\b(hmph|angry)\b') { return 'angry' }
    if ($Text -match 'お疲れ|休んだら|休めよう|休もう|悲しい|無理しな|辛苦|难过|抱歉|对不起|抱抱|委屈|累了|失落|叹气|别太勉强|难受|歇一会儿|\b(sorry|tired|sad)\b') { return 'sad' }
    if ($Text -match 'やったね|頑張った|やるじゃない|おめでとう|うれしい|嬉しい|开心|太棒|太好了|恭喜|加油|哈哈|嘿嘿|嘻嘻|太厉害|完成|真棒|耶|庆祝|\b(happy|awesome|great|yay)\b') { return 'happy' }
    # Greetings and all remaining conversational text share the gentle smile.
    return 'smile'
}

function Get-EchoPresenceProfile {
    param(
        [string]$Mode='gentle',
        [string]$Mood='ready',
        [bool]$Speaking=$false,
        [bool]$ReducedMotion=$false
    )
    if ($Mode -notin @('silent','gentle','active')) { $Mode='gentle' }
    $isFocus=($Mood -eq 'focus')
    $isHappy=($Mood -eq 'happy')

    $base=switch ($Mode) {
        'silent' {
            @{ VideoSpeed=0.72; HaloOpacity=0.26; DustMoving=$false; DustScale=0.0; FloatPx=1.0; TiltDeg=0.0; BreathSec=6.2; Expr='silent'; Motion='IdleSilent'; MotionSpeed=0.65; Badge='静默值守' }
        }
        'active' {
            @{ VideoSpeed=1.15; HaloOpacity=0.72; DustMoving=$true; DustScale=1.45; FloatPx=5.4; TiltDeg=1.8; BreathSec=2.5; Expr='active'; Motion='IdleActive'; MotionSpeed=1.2; Badge='活跃互动' }
        }
        default {
            @{ VideoSpeed=1.0; HaloOpacity=0.48; DustMoving=$true; DustScale=1.0; FloatPx=3.0; TiltDeg=0.5; BreathSec=4.0; Expr='gentle'; Motion='Idle'; MotionSpeed=1.0; Badge='柔和陪伴' }
        }
    }

    if ($isFocus) {
        $base.HaloOpacity=0.85
        $base.DustMoving=$false
        $base.DustScale=0.0
        $base.VideoSpeed=0.88
        $base.FloatPx=1.4
        $base.TiltDeg=0.0
        $base.BreathSec=5.2
        $base.Expr='focus'
        $base.Motion='Focus'
        $base.MotionSpeed=0.8
        $base.Badge='专注陪跑'
    } elseif ($isHappy) {
        if ($Mode -ne 'silent') { $base.HaloOpacity=0.82 }
        $base.Expr='happy'
        $base.Motion='Celebrate'
        $base.MotionSpeed=1.15
    }

    if ($ReducedMotion) {
        $base.DustMoving=$false
        $base.DustScale=0.0
        $base.FloatPx=0.0
        $base.TiltDeg=0.0
        $base.VideoSpeed=1.0
    }

    return [pscustomobject]@{
        Mode=$Mode
        Mood=$Mood
        Speaking=$Speaking
        ReducedMotion=$ReducedMotion
        VideoSpeed=[double]$base.VideoSpeed
        HaloOpacity=[double]$base.HaloOpacity
        DustMoving=[bool]$base.DustMoving
        DustScale=[double]$base.DustScale
        FloatPx=[double]$base.FloatPx
        TiltDeg=[double]$base.TiltDeg
        BreathSec=[double]$base.BreathSec
        Live2DExpression=[string]$base.Expr
        Live2DMotionGroup=[string]$base.Motion
        Live2DMotionSpeed=[double]$base.MotionSpeed
        Badge=[string]$base.Badge
    }
}

function Get-EchoTapReply {
    param(
        [string]$Mode='gentle',
        $Persona,
        [bool]$Focusing=$false,
        [string]$Area='',
        [string[]]$Recent=@()
    )
    $lines=if ($Persona -and $Persona.PSObject.Properties['id'] -and $Persona.id -eq 'gpt') {
        if ($Focusing) {
            '今は集中する時間よ。終わったあとで相手してあげる。','時計は私が見てるから、画面に戻って。','手を止めないで。もう少しで区切りがつくでしょ。'
        } elseif ($Area -match 'horn') {
            '角は飾りじゃないんだから。そっとね。','っ……急に角に触らないで。びっくりするでしょ。','角の鱗、デリケートなの。分かってる？'
        } elseif ($Area -match 'tail') {
            'そこ、しっぽ。ちゃんと感覚あるんだけど。','しっぽを踏むみたいに突かないでよ！','……もう、尻尾をいじるのがそんなに楽しいの？'
        } elseif ($Area -match 'cheek') {
            'ほっぺを押したって、答えは出ないよ。','ちょっと、ぷにぷに確認しないでくれる？','……もう一回突いたら、本当に拗ねるから。'
        } elseif ($Area -match 'cloud') {
            'こら、そこは私の頭。……また戻ってきた。','あの子、逃げ足だけは一人前なんだから。','青い雲ばっかり構って、私には用ないの？'
        } elseif ($Area -match 'head|hair') {
            switch ($Mode) {
                'silent' { '……髪、ほどけるよ。そっとね。','静かにしてるから、あと少しだけ。','呆毛が跳ねるでしょ……。' }
                'active' { '……あと少しだけなら、いいよ。','べ、別に気持ちよくなんかないけど……止めろとも言ってない。','また頭？　まあ、悪くはないけど。' }
                default  { '……あと少しだけなら、いいよ。','髪飾り、引っ掛けないでよ。','……もう。好きにすれば。' }
            }
        } else {
            switch ($Mode) {
                'silent' { 'ここにいるよ。自分のペースでいいから。','雪の音、静かで悪くないね。','急がなくていい。見てるから。' }
                'active' { '何か思いついたの？　聞かせて。','さぼる前に、あと一行だけ進めてみよ。','退屈なら、難しい問題でも持ってきたら？' }
                default  { '肩、ちょっと上がってるよ。力を抜いたら？','おかえり。続き、ここからだったよね。','詰まったなら、最初の条件から見直そ。','ほら、あの子もこっち見てるよ。' }
            }
        }
    } elseif ($Persona -and $Persona.PSObject.Properties['id'] -and $Persona.id -eq 'kurisu') {
        if ($Focusing) {
            'まだ集中する時間よ。ここまで計算してしまいましょ。','集中してる間は、疑問点を余白に書いといて。','集中が切れるでしょ。話は後で聞くから。'
        } elseif ($Area -match 'head|hair') {
            switch ($Mode) {
                'silent' { 'ん……髪、乱さないでね。','髪に何かついてる？','そっとして。今考えてるの。' }
                'active' { 'ちょっと、頭をなでても実験は進まないわよ！','また？　対照実験はどうするつもり？','髪に触れたら記憶が読めるとでも？' }
                default  { '髪に何か……？　ただなでたかっただけ？','せっかく前髪を整えたのに。','もう、手をどけてよ。……怒ってないから。' }
            }
        } else {
            switch ($Mode) {
                'silent' { 'ノートを読んでるところよ。','続けて。静かに待ってるから。','結論を急ぐことはないわ。' }
                'active' { '新しい仮説？　聞かせて。','結論は後よ。まずデータを見せて。','紅莉栖でいいの。助手って呼ばないで！' }
                default  { '詰まった？　ノートをこっちに寄せて。','聞いてるわよ。どこが引っかかるの？','コーヒー、冷めちゃった。……少し休まない？' }
            }
        }
    } elseif ($Focusing) {
        '集中していてね。時間は私が見ておくよ。','今は集中する時間だね。あと少しだけ進めよう。','うん、集中が終わったらゆっくり話そう。'
    } elseif ($Area -match 'head|hair') {
        switch ($Mode) {
            'silent' { 'うん、ここにいるよ。','そのくらいがちょうどいいな。','静かにそばにいるね。' }
            'active' { '頭をなでてくれたの？　お花も揺れたよ。','ふふっ、また頭をなでてくれたんだね。','頭をなでてもらって元気が出たよ。次は私の番！' }
            default  { 'ふふ、優しい手だね。','そっと触れたから、風かと思ったよ。','もう一回なでたら、リボンがほどけちゃうよ。' }
        }
    } else {
        switch ($Mode) {
            'silent' { '静かに見守ってるね。','静かにここに座っていよう。','静かな時間だね。焦らなくていいよ。' }
            'active' { '一緒に何かしようか？','小さな目標を一つ決めたら、私が時間を計るね。','今日はどんなことがあった？' }
            default  { '今日はどこから続けようか。','うん、聞いてるよ。','さっきは何をしてたの？','一緒に少し休もうか。' }
        }
    }
    $choices=@($lines | Where-Object {$_ -notin $Recent})
    if (!$choices.Count) { $choices=$lines }
    return Get-Random -InputObject $choices
}

function Find-EchoStageVariant([string]$RuntimeDir,[string]$PersonaId,[string]$Mode) {
    $result=[pscustomobject]@{ VideoPath=''; CoverPath=''; PortraitPath='' }
    if (!$RuntimeDir -or !(Test-Path -LiteralPath $RuntimeDir)) { return $result }
    $suffix=if ($Mode -in @('silent','gentle','active')) { $Mode } else { '' }
    if ($suffix) {
        $v=Join-Path $RuntimeDir "field-$suffix.mp4"
        if (Test-Path -LiteralPath $v) { $result.VideoPath=$v }
        $c=Join-Path $RuntimeDir "field-$suffix.jpg"
        if (Test-Path -LiteralPath $c) { $result.CoverPath=$c }
        if ($PersonaId) {
            $p=Join-Path $RuntimeDir "$PersonaId-$suffix.png"
            if (Test-Path -LiteralPath $p) { $result.PortraitPath=$p }
        }
    }
    return $result
}

function Get-EchoLive2DDefaultConfig {
    return [pscustomobject]@{
        Model=''
        Scale=1.0
        OffsetX=0.0
        OffsetY=0.0
        Expressions=[pscustomobject]@{
            silent='silent'
            gentle='gentle'
            active='active'
            focus='focus'
            happy='happy'
        }
        Motions=[pscustomobject]@{
            silent='Idle'
            gentle='Idle'
            active='TapBody'
            focus='Idle'
            happy='TapBody'
            tap='TapBody'
        }
    }
}

function Find-EchoLive2DAssets([string]$RuntimeDir) {
    $root=Join-Path $RuntimeDir 'live2d'
    $modelDir=Join-Path $root 'model'
    $vendorDir=Join-Path $root 'vendor'
    $wv2Dir=Join-Path $root 'webview2'
    $cfgPath=Join-Path $root 'config.json'

    $missing=[Collections.Generic.List[string]]::new()
    $coreDll=''; $wpfDll=''; $loaderDll=''
    if (Test-Path -LiteralPath $wv2Dir) {
        $c=Join-Path $wv2Dir 'Microsoft.Web.WebView2.Core.dll'
        $w=Join-Path $wv2Dir 'Microsoft.Web.WebView2.Wpf.dll'
        $l=Join-Path $wv2Dir 'WebView2Loader.dll'
        if (Test-Path -LiteralPath $c) { $coreDll=$c }
        if (Test-Path -LiteralPath $w) { $wpfDll=$w }
        if (Test-Path -LiteralPath $l) { $loaderDll=$l }
    }
    if (!$coreDll -or !$wpfDll) {
        [void]$missing.Add('WebView2 WPF 桥接组件（可运行 scripts\Setup-Live2D.ps1 自动准备）')
    }

    $hasPixi=(Test-Path -LiteralPath (Join-Path $vendorDir 'pixi.min.js'))
    $hasDisplay=(Test-Path -LiteralPath (Join-Path $vendorDir 'pixi-live2d-display-cubism4.min.js'))
    $hasCubism=(Test-Path -LiteralPath (Join-Path $vendorDir 'live2dcubismcore.min.js'))
    if (!$hasPixi -or !$hasDisplay) {
        [void]$missing.Add('PixiJS / pixi-live2d-display 渲染脚本（可运行 scripts\Setup-Live2D.ps1）')
    }
    if (!$hasCubism) {
        [void]$missing.Add('live2dcubismcore.min.js（需从 Live2D 官方 Cubism SDK for Web 放入 runtime\live2d\vendor\）')
    }

    $cfg=Get-EchoLive2DDefaultConfig
    if (Test-Path -LiteralPath $cfgPath) {
        try {
            $raw=Get-Content -LiteralPath $cfgPath -Encoding UTF8 -Raw | ConvertFrom-Json
            if ($raw.PSObject.Properties['Model'] -and $null -ne $raw.Model) { $cfg.Model=[string]$raw.Model }
            if ($raw.PSObject.Properties['Scale']) { $cfg.Scale=[double]$raw.Scale }
            if ($raw.PSObject.Properties['OffsetX']) { $cfg.OffsetX=[double]$raw.OffsetX }
            if ($raw.PSObject.Properties['OffsetY']) { $cfg.OffsetY=[double]$raw.OffsetY }
            if ($raw.PSObject.Properties['Expressions'] -and $raw.Expressions) { $cfg.Expressions=$raw.Expressions }
            if ($raw.PSObject.Properties['Motions'] -and $raw.Motions) { $cfg.Motions=$raw.Motions }
        } catch {}
    }

    $models=[Collections.Generic.List[object]]::new()
    if (Test-Path -LiteralPath $modelDir) {
        $baseFull=(Resolve-Path -LiteralPath $modelDir).Path.TrimEnd('\','/')
        $found=@(Get-ChildItem -LiteralPath $modelDir -Recurse -File -Filter '*.model3.json' -ErrorAction SilentlyContinue | Sort-Object Name)
        foreach ($f in $found) {
            $mName=$f.BaseName -replace '\.model3$',''
            $mRel=$f.FullName.Substring($baseFull.Length).TrimStart('\','/').Replace('\','/')
            [void]$models.Add([pscustomobject]@{ Name=$mName; RelativeUrl=$mRel; FullName=$f.FullName })
        }
    }

    $selected=$null
    if ($models.Count -gt 0) {
        $selected=$models[0]
        if ($cfg.Model) {
            foreach ($m in $models) {
                if ($m.Name -ieq $cfg.Model -or $m.RelativeUrl -ieq $cfg.Model) { $selected=$m; break }
            }
        }
    }
    $modelFile=if ($selected) { $selected.FullName } else { $null }
    $modelRel=if ($selected) { $selected.RelativeUrl } else { '' }
    $modelName=if ($selected) { $selected.Name } else { '' }
    if (!$modelRel) {
        [void]$missing.Add('Live2D 模型文件（请将 *.model3.json 及贴图文件夹放入 runtime\live2d\model\）')
    }

    $gptManifest=Join-Path $modelDir 'Moonlit\Moonlit.model3.json'
    $gptFold=Join-Path $modelDir 'Moonlit\Folded\Moonlit.model3.json'
    $rigReadyGpt=([bool]$coreDll -and [bool]$wpfDll -and $hasPixi -and $hasDisplay -and $hasCubism -and (Test-Path -LiteralPath $gptManifest) -and (Test-Path -LiteralPath $gptFold))

    return [pscustomobject]@{
        Ready=($missing.Count -eq 0)
        RigReadyGpt=$rigReadyGpt
        GptManifestPath=if ($rigReadyGpt) { $gptManifest } else { '' }
        GptCubismUrl=if ($rigReadyGpt) { 'Moonlit/Moonlit.model3.json' } else { '' }
        GptManifestUrl=if ($rigReadyGpt) { 'GptDragon/GptDragon.rig.json' } else { '' }
        RootDir=$root
        ModelDir=$modelDir
        VendorDir=$vendorDir
        WebView2Dir=$wv2Dir
        ConfigPath=$cfgPath
        CoreDll=$coreDll
        WpfDll=$wpfDll
        LoaderDll=$loaderDll
        ModelFile=$modelFile
        ModelRelativeUrl=$modelRel
        ModelName=$modelName
        Models=@($models.ToArray())
        Config=$cfg
        Missing=@($missing.ToArray())
    }
}

function Find-EchoLiveSpriteAssets([string]$RuntimeDir) {
    $dir=Join-Path $RuntimeDir 'claude-live'
    $frames=@{}
    if (Test-Path -LiteralPath $dir) {
        foreach ($name in 'gentle','blink','talk','silent','active','focus') {
            $path=Join-Path $dir "$name.png"
            if (Test-Path -LiteralPath $path) { $frames[$name]=$path }
        }
    }
    return [pscustomobject]@{
        Ready=$frames.ContainsKey('gentle')
        RootDir=$dir
        Frames=$frames
    }
}

function Get-EchoLiveSpriteFrameName {
    param(
        [string]$Mode='gentle',
        [string]$Mood='ready',
        [bool]$Blinking=$false,
        [bool]$MouthOpen=$false,
        [bool]$TapHappy=$false
    )
    if ($Blinking) { return 'blink' }
    if ($MouthOpen) { return 'talk' }
    if ($TapHappy -or $Mood -eq 'happy') { return 'active' }
    if ($Mood -eq 'focus') { return 'focus' }
    if ($Mode -eq 'silent') { return 'silent' }
    if ($Mode -eq 'active') { return 'active' }
    return 'gentle'
}
