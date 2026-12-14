# Companion presence state, action differentials, and local Live2D/media asset discovery. No WPF dependency.
Set-StrictMode -Version Latest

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
        [string]$Area=''
    )
    $name=if ($Persona -and $Persona.PSObject.Properties['name']) { $Persona.name } else { 'Claude' }
    if ($Focusing) {
        return '嘘，还在专注时间里呢。等你到点了我再陪你慢慢聊。'
    }
    if ($Area -match 'head|hair') {
        switch ($Mode) {
            'silent' { return '嗯，我在呢。静静陪着你。' }
            'active' { return "嘿嘿，被你摸头啦！$name 电量满格，接下来想一起做什么？" }
            default  { return '轻轻拍一下收到啦。需要休息还是继续推进计划？' }
        }
    }
    switch ($Mode) {
        'silent' { return '我在一旁安静守着，有需要随时叫我。' }
        'active' { return "在呢在呢！$name 随时待命，要不要聊两句或者开一段专注？" }
        default  { return "我在。今天想从哪里继续？" }
    }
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
