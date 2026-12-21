# Pure core tests for Presence.ps1 (action differentials, tap replies, stage variants, Live2D discovery).
. "$PSScriptRoot\..\src\Echo.Core\Presence.ps1"

function Confirm-Presence($Condition,[string]$Name) {
    if (!$Condition) { throw "Presence check failed: $Name" }
}

Confirm-Presence ((Get-EchoTextEmotion) -ceq '') 'default empty emotion'
Confirm-Presence ((Get-EchoTextEmotion " `r`n`t") -ceq '') 'whitespace emotion'
Confirm-Presence ((Get-EchoTextEmotion 'Wow! 开心' focus) -ceq 'focus') 'focus overrides text'
Confirm-Presence ((Get-EchoTextEmotion '哇！' happy) -ceq 'happy') 'happy overrides text'
Confirm-Presence ((Get-EchoTextEmotion '' focus) -ceq 'focus') 'mood before empty'
$emotionCases=@{
    surprised='居然|竟然|真的吗|不会吧|天哪|没想到|诶|咦|哇|？！|！？|WOW|Really?|whoa'
    shy='害羞|不好意思|脸红|摸头收到！|再拍一下，发带就要松啦。|夸我|谢谢你|多谢|喜欢你|乖|红了脸|blush|shy|Thank you!'
    angry='哼|气鼓鼓|不准|讨厌|生气|别熬夜|快去睡|不行哦|hmph|ANGRY'
    sad='辛苦|难过|抱歉|对不起|抱抱|委屈|累了|失落|叹气|别太勉强|难受|歇一会儿|sorry|tired|Sad.'
    happy='开心|太棒|太好了|恭喜|加油|哈哈|嘿嘿|嘻嘻|太厉害|完成|真棒|耶|庆祝|happy|Awesome!|great|yay'
    smile='你好|早安|晚安|我在|听着呢|陪你|慢慢来|没关系|嗯|！|hello|hi|welcome|普通对话|sadness|unhappy|really|wowzer'
}
$lowerPriority=''
foreach ($emotion in 'smile','happy','sad','angry','shy','surprised') {
    foreach ($phrase in $emotionCases[$emotion].Split('|')) {
        Confirm-Presence ((Get-EchoTextEmotion $phrase) -ceq $emotion) "emotion $emotion for $phrase"
        Confirm-Presence ((Get-EchoTextEmotion "$lowerPriority $phrase") -ceq $emotion) "priority $emotion for $phrase"
    }
    $lowerPriority+=' '+$emotionCases[$emotion].Split('|')[0]
}

$pSilent=Get-EchoPresenceProfile -Mode 'silent' -Mood 'ready' -Speaking $false -ReducedMotion $false
$pGentle=Get-EchoPresenceProfile -Mode 'gentle' -Mood 'ready' -Speaking $false -ReducedMotion $false
$pActive=Get-EchoPresenceProfile -Mode 'active' -Mood 'ready' -Speaking $false -ReducedMotion $false
$pFocus=Get-EchoPresenceProfile -Mode 'active' -Mood 'focus' -Speaking $false -ReducedMotion $false
$pReduced=Get-EchoPresenceProfile -Mode 'active' -Mood 'ready' -Speaking $false -ReducedMotion $true

Confirm-Presence ($pSilent.VideoSpeed -lt $pGentle.VideoSpeed -and $pGentle.VideoSpeed -lt $pActive.VideoSpeed) 'video speed differential'
Confirm-Presence ($pSilent.HaloOpacity -lt $pGentle.HaloOpacity -and $pGentle.HaloOpacity -lt $pActive.HaloOpacity) 'halo opacity differential'
Confirm-Presence (!$pSilent.DustMoving -and $pGentle.DustMoving -and $pActive.DustMoving -and $pActive.DustScale -gt $pGentle.DustScale) 'dust differential'
Confirm-Presence ($pSilent.FloatPx -lt $pGentle.FloatPx -and $pGentle.FloatPx -lt $pActive.FloatPx) 'float differential'
Confirm-Presence ($pSilent.TiltDeg -eq 0 -and $pActive.TiltDeg -gt $pGentle.TiltDeg) 'tilt differential'
Confirm-Presence ($pSilent.Live2DExpression -eq 'silent' -and $pActive.Live2DExpression -eq 'active' -and $pFocus.Live2DExpression -eq 'focus') 'live2d expression mapping'
Confirm-Presence (!$pFocus.DustMoving -and $pFocus.HaloOpacity -eq 0.85) 'focus overrides dust and halo'
Confirm-Presence (!$pReduced.DustMoving -and $pReduced.FloatPx -eq 0 -and $pReduced.TiltDeg -eq 0) 'reduced motion zeroes animations'

$persona=(Get-EchoPersonas)[0]
Confirm-Presence ((Get-EchoTapReply -Mode 'silent' -Persona $persona -Focusing $false).Contains('静')) 'silent tap reply'
Confirm-Presence ((Get-EchoTapReply -Mode 'active' -Persona $persona -Focusing $false -Area 'head').Contains('頭')) 'active head tap reply'
Confirm-Presence ((Get-EchoTapReply -Mode 'active' -Persona $persona -Focusing $true).Contains('集中')) 'focus tap reply'
foreach ($mode in 'silent','gentle','active') {
    foreach ($areaName in 'head','body') {
        $recent=@()
        foreach ($i in 1..12) {
            $line=Get-EchoTapReply -Mode $mode -Area $areaName -Persona $persona -Recent $recent
            Confirm-Presence ($line -is [string] -and $line -and $line -notin $recent) 'tap variety'
            $recent=@($line)+@($recent | Select-Object -First 1)
        }
    }
}

$kurisu=(Get-EchoPersonas)[1]
foreach ($mode in 'silent','gentle','active') {
    foreach ($areaName in 'head','hair','body') {
        $recent=@()
        foreach ($i in 1..3) {
            $line=Get-EchoTapReply -Mode $mode -Area $areaName -Persona $kurisu -Recent $recent
            Confirm-Presence ($line -and $line -notin $recent) 'Kurisu tap variety'
            $recent+=$line
        }
        $pool=$recent -join ' '
        if ($areaName -eq 'body') {
            Confirm-Presence ($pool -match 'ノート|仮説') 'Kurisu body'
        } else {
            Confirm-Presence ($pool -match '髪|頭') 'Kurisu hair'
        }
        Confirm-Presence ((Get-EchoTapReply -Mode $mode -Area $areaName -Persona $kurisu -Focusing $true).Contains('集中')) 'Kurisu focus'
    }
}

# Temporary runtime folder checks for variant media & Live2D discovery
$tmpRt=Join-Path ([IO.Path]::GetTempPath()) "echo-rt-$([guid]::NewGuid().ToString('N').Substring(0,8))"
try {
    [void][IO.Directory]::CreateDirectory($tmpRt)
    $notReady=Find-EchoLive2DAssets $tmpRt
    Confirm-Presence (!$notReady.Ready -and $notReady.Missing.Count -ge 3) 'live2d missing detection'

    [IO.File]::WriteAllText((Join-Path $tmpRt 'field-active.mp4'),'stub')
    [IO.File]::WriteAllText((Join-Path $tmpRt 'claude-silent.png'),'stub')
    $vAct=Find-EchoStageVariant $tmpRt 'claude' 'active'
    $vSil=Find-EchoStageVariant $tmpRt 'claude' 'silent'
    Confirm-Presence ($vAct.VideoPath.EndsWith('field-active.mp4') -and !$vAct.PortraitPath) 'active video variant'
    Confirm-Presence ($vSil.PortraitPath.EndsWith('claude-silent.png') -and !$vSil.VideoPath) 'silent portrait variant'

    foreach ($sub in 'live2d\webview2','live2d\vendor','live2d\model\demo') {
        [void][IO.Directory]::CreateDirectory((Join-Path $tmpRt $sub))
    }
    foreach ($f in 'live2d\webview2\Microsoft.Web.WebView2.Core.dll','live2d\webview2\Microsoft.Web.WebView2.Wpf.dll',
                   'live2d\vendor\pixi.min.js','live2d\vendor\pixi-live2d-display-cubism4.min.js','live2d\vendor\live2dcubismcore.min.js',
                   'live2d\model\demo\claude.model3.json','live2d\model\alt\mao.model3.json') {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName((Join-Path $tmpRt $f)))
        [IO.File]::WriteAllText((Join-Path $tmpRt $f),'{}')
    }
    [IO.File]::WriteAllText((Join-Path $tmpRt 'live2d\config.json'),'{"Model":"mao","Scale":1.2,"OffsetY":10}')
    $ready=Find-EchoLive2DAssets $tmpRt
    Confirm-Presence ($ready.Ready -and $ready.Models.Count -eq 2 -and $ready.ModelName -eq 'mao' -and $ready.ModelRelativeUrl -eq 'alt/mao.model3.json' -and $ready.Config.Scale -eq 1.2) 'live2d multi-model selection'

    # Claude 2.5D live sprite discovery & frame selection
    Confirm-Presence (!(Find-EchoLiveSpriteAssets $tmpRt).Ready) 'live sprite missing'
    [void][IO.Directory]::CreateDirectory((Join-Path $tmpRt 'claude-live'))
    foreach ($fn in 'gentle.png','blink.png','talk.png','silent.png','active.png','focus.png') {
        [IO.File]::WriteAllText((Join-Path $tmpRt "claude-live\$fn"),'png')
    }
    $sp=Find-EchoLiveSpriteAssets $tmpRt
    Confirm-Presence ($sp.Ready -and $sp.Frames.Count -eq 6) 'live sprite ready'
    Confirm-Presence ((Get-EchoLiveSpriteFrameName -Mode 'gentle' -Mood 'ready' -Blinking $true) -eq 'blink') 'sprite blink priority'
    Confirm-Presence ((Get-EchoLiveSpriteFrameName -Mode 'gentle' -Mood 'ready' -MouthOpen $true) -eq 'talk') 'sprite talk priority'
    Confirm-Presence ((Get-EchoLiveSpriteFrameName -Mode 'silent' -Mood 'ready') -eq 'silent') 'sprite silent'
    Confirm-Presence ((Get-EchoLiveSpriteFrameName -Mode 'active' -Mood 'ready') -eq 'active') 'sprite active'
    Confirm-Presence ((Get-EchoLiveSpriteFrameName -Mode 'gentle' -Mood 'focus') -eq 'focus') 'sprite focus'
} finally {
    if (Test-Path -LiteralPath $tmpRt) { Remove-Item -LiteralPath $tmpRt -Recurse -Force }
}
'Presence core OK'
