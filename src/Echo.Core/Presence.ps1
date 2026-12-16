# Companion presence state, action differentials, and local Live2D/media asset discovery. No WPF dependency.
Set-StrictMode -Version Latest

function Get-EchoTextEmotion([string]$Text='', [string]$Mood='ready') {
    if ($Mood -eq 'focus') { return 'focus' }
    if ($Mood -eq 'happy') { return 'happy' }
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    if ($Text -match '居然|竟然|真的吗|不会吧|天哪|没想到|诶|咦|哇|？！|！？|\b(wow|whoa)\b|\breally\?') { return 'surprised' }
    if ($Text -match '害羞|不好意思|脸红|摸头|发带|夸我|谢谢你|多谢|喜欢你|乖|红了脸|\b(blush|shy|thank you)\b') { return 'shy' }
    if ($Text -match '哼|气鼓鼓|不准|讨厌|生气|别熬夜|快去睡|不行哦|\b(hmph|angry)\b') { return 'angry' }
    if ($Text -match '辛苦|难过|抱歉|对不起|抱抱|委屈|累了|失落|叹气|别太勉强|难受|歇一会儿|\b(sorry|tired|sad)\b') { return 'sad' }
    if ($Text -match '开心|太棒|太好了|恭喜|加油|哈哈|嘿嘿|嘻嘻|太厉害|完成|真棒|耶|庆祝|\b(happy|awesome|great|yay)\b') { return 'happy' }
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
    $name=if ($Persona -and $Persona.PSObject.Properties['name']) { $Persona.name } else { 'Claude' }
    $lines=if ($Focusing) {
        '还在专注呢，我帮你看着时间。','专注时间里，先做完手上这一小步吧。','收到，等专注结束再慢慢聊。'
    } elseif ($Area -match 'head|hair') {
        switch ($Mode) {
            'silent' { '嗯，我在呢。','轻轻的，刚刚好。','陪你安静一会儿。' }
            'active' { '摸头收到！花也跟着晃了一下。','嘿，又来摸头啦？','摸头充电成功！换我给你加油。' }
            default  { '轻轻拍一下，我就知道是你了。','拍得好轻，差点以为是风。','再拍一下，发带就要松啦。' }
        }
    } else {
        switch ($Mode) {
            'silent' { '我在一旁安静守着。','好，陪你安静坐一会儿。','这会儿很安静，慢慢来。' }
            'active' { "$name 在呢！想一起做点什么？",'要不要挑个小目标？我来计时。','来啦！今天有什么新鲜事？' }
            default  { '我在。今天想从哪里继续？','嗯，我听着呢。','想说说刚才在忙什么吗？','歇一会儿也好，我陪你。' }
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

    return [pscustomobject]@{
        Ready=($missing.Count -eq 0)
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
