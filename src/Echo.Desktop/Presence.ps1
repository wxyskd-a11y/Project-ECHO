# Unified companion stage presence: WPF action differentials, tap interactions, and Live2D state sync.
$presence=@{
    Profile=$null
    LastKey=''
    VariantPortraits=@{}
    TapCount=0
    RecentTaps=@()
    ScaleTx=[Windows.Media.ScaleTransform]::new(1.0,1.0)
    RotateTx=[Windows.Media.RotateTransform]::new(0.0)
    MoveTx=[Windows.Media.TranslateTransform]::new(0.0,0.0)
}
$portraitPanel=$window.FindName('PortraitPanel')
$portraitPanel.RenderTransformOrigin=[Windows.Point]::new(0.5,0.82)
$txGroup=[Windows.Media.TransformGroup]::new()
[void]$txGroup.Children.Add($presence.ScaleTx)
[void]$txGroup.Children.Add($presence.RotateTx)
[void]$txGroup.Children.Add($presence.MoveTx)
$portraitPanel.RenderTransform=$txGroup

function Get-PresenceMode {
    if ((Get-Variable -Name planner -ErrorAction SilentlyContinue) -and $planner.Proactive) {
        return $planner.Proactive.Mode
    }
    return 'gentle'
}

function Test-ModelStreamingNow {
    if (!(Get-Variable -Name book -ErrorAction SilentlyContinue)) { return $false }
    if ($book.Index -lt 0) { return $false }
    $pending=$book.Items[$book.Index].Pending
    return ($pending -and $pending.Streaming)
}

function Apply-PortraitDifferential($Profile) {
    $allow=(Test-MotionAllowed) -and ($window.WindowState -ne 'Minimized') -and !($live2d.Enabled -and $live2d.Ready)
    if (!$allow -or $Profile.FloatPx -le 0) {
        $presence.MoveTx.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$null)
        $presence.RotateTx.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty,$null)
        $presence.ScaleTx.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty,$null)
        $presence.MoveTx.Y=0.0
        $presence.RotateTx.Angle=0.0
        $presence.ScaleTx.ScaleY=1.0
        return
    }
    $ease=[Windows.Media.Animation.SineEase]::new()
    $ease.EasingMode='EaseInOut'

    $float=[Windows.Media.Animation.DoubleAnimation]::new()
    $float.From=0.0
    $float.To=-$Profile.FloatPx
    $float.Duration=[TimeSpan]::FromSeconds($Profile.BreathSec)
    $float.AutoReverse=$true
    $float.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
    $float.EasingFunction=$ease
    [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($float,24)
    $presence.MoveTx.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$float)

    $breath=[Windows.Media.Animation.DoubleAnimation]::new()
    $breath.From=1.0
    $breath.To=if ($Profile.Mode -eq 'active') {1.018} elseif ($Profile.Mode -eq 'silent') {1.005} else {1.011}
    $breath.Duration=[TimeSpan]::FromSeconds($Profile.BreathSec)
    $breath.AutoReverse=$true
    $breath.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
    $breath.EasingFunction=$ease
    [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($breath,24)
    $presence.ScaleTx.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty,$breath)

    if ($Profile.TiltDeg -gt 0) {
        $tilt=[Windows.Media.Animation.DoubleAnimation]::new()
        $tilt.From=-$Profile.TiltDeg
        $tilt.To=$Profile.TiltDeg
        $tilt.Duration=[TimeSpan]::FromSeconds($Profile.BreathSec * 1.4)
        $tilt.AutoReverse=$true
        $tilt.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
        $tilt.EasingFunction=$ease
        [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($tilt,20)
        $presence.RotateTx.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty,$tilt)
    } else {
        $presence.RotateTx.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty,$null)
        $presence.RotateTx.Angle=0.0
    }
}

function Apply-StageVariantMedia($Profile) {
    if ($state.Persona.id -eq 'claude' -and (Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and $claudeLive.Enabled) {
        Sync-ClaudeLiveFrame -Force
        return
    }
    $variant=Find-EchoStageVariant $folder $state.Persona.id $Profile.Mode
    if ($state.Persona.view -eq 'portrait') {
        if ($variant.PortraitPath) {
            if (!$presence.VariantPortraits.ContainsKey($variant.PortraitPath)) {
                try {
                    $bmp=[Windows.Media.Imaging.BitmapImage]::new()
                    $bmp.BeginInit()
                    $bmp.CacheOption='OnLoad'
                    $bmp.DecodePixelHeight=750
                    $bmp.UriSource=[uri](Resolve-Path -LiteralPath $variant.PortraitPath).Path
                    $bmp.EndInit()
                    $bmp.Freeze()
                    $presence.VariantPortraits[$variant.PortraitPath]=$bmp
                } catch {}
            }
            if ($presence.VariantPortraits.ContainsKey($variant.PortraitPath)) {
                $window.FindName('PortraitImage').Source=$presence.VariantPortraits[$variant.PortraitPath]
            }
        } elseif ($portraits.ContainsKey($state.Persona.id)) {
            $window.FindName('PortraitImage').Source=$portraits[$state.Persona.id]
        }
    }
    $bg.VariantFile=$variant.VideoPath
    $bg.VariantCover=$variant.CoverPath
    if ($movie.Source) {
        try { $movie.SpeedRatio=$Profile.VideoSpeed } catch {}
    }
}

function Sync-CompanionPresence {
    $mode=Get-PresenceMode
    $speaking=Test-ModelStreamingNow
    $reduced=!(Test-MotionAllowed)
    $prof=Get-EchoPresenceProfile -Mode $mode -Mood $state.Mood -Speaking $speaking -ReducedMotion $reduced
    $presence.Profile=$prof

    $key="$($state.Persona.id)|$($prof.Mode)|$($prof.Mood)|$($prof.Speaking)|$($prof.ReducedMotion)|$($window.WindowState)|$($live2d.Enabled -and $live2d.Ready)"
    if ($key -ne $presence.LastKey) {
        $presence.LastKey=$key
        Apply-PortraitDifferential $prof
        Apply-StageVariantMedia $prof
        if ($book.Open) {
            (Get-DeskPart Halo).Opacity=$prof.HaloOpacity
        }
    }
    Sync-Dust
    Sync-Live2DState
}

function Play-TapBounce {
    if (!(Test-MotionAllowed)) { return }
    $bounce=[Windows.Media.Animation.DoubleAnimation]::new()
    $bounce.From=1.0
    $bounce.To=1.045
    $bounce.Duration=[TimeSpan]::FromMilliseconds(130)
    $bounce.AutoReverse=$true
    $bounce.FillBehavior='Stop'
    $presence.ScaleTx.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty,$bounce)
}

function Invoke-CompanionStageTap([string]$Area='body') {
    $presence.TapCount++
    if ((Get-Variable -Name planner -ErrorAction SilentlyContinue) -and $planner.Proactive) {
        Touch-EchoUserActivity $planner.Proactive
    }
    Play-TapBounce
    if (Get-Command Trigger-ClaudeLiveTapExpression -ErrorAction SilentlyContinue) { Trigger-ClaudeLiveTapExpression }
    Show-Signal ($null -ne $state.Deadline)
    $reply=Get-EchoTapReply -Mode (Get-PresenceMode) -Persona $state.Persona -Focusing ($null -ne $state.Deadline) -Area $Area -Recent $presence.RecentTaps
    $presence.RecentTaps=@($reply)+@($presence.RecentTaps | Select-Object -First 1)
    $state.Text=$reply
    Set-EchoLive2DEmotion $reply
    $window.FindName('Reply').Text=$reply
    $window.FindName('Dialogue').ScrollToTop()
    Add-ConversationTurn $reply $false '互动'
}

$portraitPanel.Cursor=[Windows.Input.Cursors]::Hand
$portraitPanel.Add_MouseLeftButtonUp({
    param($s,$e)
    $e.Handled=$true
    Invoke-CompanionStageTap 'body'
})
(Get-DeskPart Scenery).Cursor=[Windows.Input.Cursors]::Hand
(Get-DeskPart Scenery).Add_MouseLeftButtonUp({
    param($s,$e)
    if ($e.OriginalSource -is [Windows.Controls.Button]) { return }
    $e.Handled=$true
    Invoke-CompanionStageTap 'body'
})

# Rebuild the model section on opening, including when only one rig is installed.
$stageMenuStart=$menu.Items.Count
function Update-EchoStageMenu {
    while ($menu.Items.Count -gt $stageMenuStart) { $menu.Items.RemoveAt($stageMenuStart) }
    $name=$state.Persona.name
    if ($live2d.CubismClaude -or ($state.Persona.id -eq 'claude' -and $live2d.RigReady)) {
        if ($live2d.CubismClaude -and $live2d.FoldedUrl) {
            $stances=[Windows.Controls.MenuItem]::new()
            $stances.Header="$name · 站姿"
            foreach ($url in $live2d.FoldedUrl,$live2d.OriginalUrl) {
                $choice=[Windows.Controls.MenuItem]::new()
                $choice.Header=if ($url -eq $live2d.FoldedUrl) {
                    if ($state.Persona.id -eq 'kurisu') {'抱胸'} else {'双手交叠'}
                } else {'自然垂手'}
                $choice.Tag=$url
                $choice.Add_Click({
                    param($sender,$eventArgs)
                    if ((Test-ClaudeCubism) -and $live2d.Enabled -and $sender.Tag -eq $live2d.ClaudeUrl) { return }
                    [void](Select-EchoLive2DModel $sender.Tag -Transient)
                    Sync-CompanionPresence
                })
                [void]$stances.Items.Add($choice)
            }
            foreach ($item in $stances.Items) {
                $item.IsChecked=(Test-ClaudeCubism) -and $live2d.Enabled -and $item.Tag -eq $live2d.ClaudeUrl
            }
            [void]$menu.Items.Add($stances)
        }
        if ($live2d.FullAvailable -or $live2d.CubismClaude) {
            Add-BackgroundOption "$name · 全身" { Set-ClaudeFraming $true }
        }
        if ($live2d.CubismClaude -and $live2d.ArmRig) {
            Add-BackgroundOption "$name · 中景" { Set-ClaudeFraming $false -Medium }
        }
        Add-BackgroundOption "$name · 近景" { Set-ClaudeFraming $false }
        if ($live2d.Layered -or $live2d.CubismClaude) {
            $gestures=[Windows.Controls.MenuItem]::new()
            $gestures.Header="$name · 动作"
            if ($live2d.CubismClaude -and $live2d.OriginalRig) {
                $gestureNames=[ordered]@{nod='轻轻点头';tilt='歪头';wink='眨单眼';shake='摇头';listen='侧耳倾听';stretch='闭眼深呼吸'}
                if ($live2d.RichRig) {
                    $gestureNames['pet']='摸头回应'
                    $gestureNames['joy']='开心轻晃'
                    $gestureNames['cheer']='元气欢呼'
                    $gestureNames['pray']='双手捧心'
                    $gestureNames['giggle']='掩口轻笑'
                    $gestureNames['peek']='好奇探头'
                    $gestureNames['shy']='害羞微缩'
                    $gestureNames['sigh']='轻叹放松'
                }
                if ($live2d.ArmRig) {
                    $gestureNames['welcome']='展臂欢迎'
                    if ($live2d.RichRig) {
                        $gestureNames['wave']='招手打招呼'
                        $gestureNames['waveBoth']='双手挥挥'
                        $gestureNames['heart']='轻按心口'
                    }
                    $gestureNames['offerR']='右手示意'
                    $gestureNames['offerL']='左手示意'
                    if ($live2d.FoldedUrl) { $gestureNames['settle']=if ($state.Persona.id -eq 'kurisu') {'抱胸'} else {'轻拢双手'} }
                    $gestureNames['curtsy']='欠身致意'
                }
            } else {
                $gestureNames=[ordered]@{wave='挥手';tuck='整理头发';heart='扶胸';think='托腮';fold='双手交叠';stretch='舒展双臂'}
                if ($live2d.CubismClaude -and $live2d.Palm) { $gestureNames['bloom']='掌心花火' }
            }
            foreach ($key in $gestureNames.Keys) {
                $entry=[Windows.Controls.MenuItem]::new()
                $entry.Header=$gestureNames[$key]
                $entry.Tag=$key
                $entry.Add_Click({
                    param($sender,$eventArgs)
                    if (($live2d.Kind -eq 'claude-rig' -or (Test-ClaudeCubism)) -and $live2d.Enabled -and $live2d.Ready) {
                        [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("(window.echoRig || window.echoStage).play('$($sender.Tag)')")
                    }
                })
                [void]$gestures.Items.Add($entry)
            }
            if ($live2d.FoldedUrl) {
                $folded=$live2d.ClaudeUrl -eq $live2d.FoldedUrl
                foreach ($item in $gestures.Items) {
                    $hide=($folded -and $item.Tag -in 'welcome','wave','waveBoth','heart','offerR','offerL') -or (!$folded -and $item.Tag -eq 'settle')
                    $item.Visibility=if ($hide) {'Collapsed'} else {'Visible'}
                }
            }
            if ($gestureNames.Contains('bloom')) {
                $gestures.Items[$gestures.Items.Count-1].Visibility=if (Test-ClaudeCubism) {'Visible'} else {'Collapsed'}
            }
            $gestures.IsEnabled=($live2d.Kind -eq 'claude-rig' -or (Test-ClaudeCubism)) -and $live2d.Enabled -and $live2d.Ready -and (Test-MotionAllowed) -and !$state.Deadline -and !($book.Index -ge 0 -and $book.Items[$book.Index].Pending)
            [void]$menu.Items.Add($gestures)
            if ($live2d.CubismClaude -and $live2d.RichRig) {
                $expressionsMenu=[Windows.Controls.MenuItem]::new()
                $expressionsMenu.Header="$name · 表情"
                $expressionNames=[ordered]@{
                    ''='自动（随对话联动）'; smile='温柔微笑'; happy='开心弯眼'; shy='害羞脸红'
                    surprised='轻微惊讶'; sad='温柔安慰'; angry='小小鼓嘴'; focus='沉静专注'
                }
                foreach ($key in $expressionNames.Keys) {
                    $choice=[Windows.Controls.MenuItem]::new()
                    $choice.Header=$expressionNames[$key]
                    $choice.Tag=$key
                    $choice.IsCheckable=$true
                    $choice.Add_Click({ param($sender,$eventArgs) Set-EchoLive2DExpressionPin $sender.Tag })
                    [void]$expressionsMenu.Items.Add($choice)
                }
                $expressionsMenu.IsEnabled=(Test-ClaudeCubism) -and $live2d.Enabled -and $live2d.Ready
                foreach ($item in $expressionsMenu.Items) {
                    $item.IsChecked=$item.Tag -eq $live2d.EmotionPin
                }
                [void]$menu.Items.Add($expressionsMenu)
            }
        }
    } elseif ($state.Persona.id -eq 'claude' -and (Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and $claudeLive.Assets.Ready) {
        Add-BackgroundOption 'Claude 2.5D 动态立绘' { [void](Enable-ClaudeLiveStage $true); Sync-CompanionPresence }
    }
    if ($live2d.Assets.Ready) {
        foreach ($m in $live2d.Assets.Models) {
            if ($m.RelativeUrl -in $live2d.BuiltInUrls) { continue }
            $custom=[Windows.Controls.MenuItem]::new()
            $custom.Header="Live2D · $($m.Name)"
            $custom.Tag=$m.RelativeUrl
            $custom.Add_Click({
                param($sender,$eventArgs)
                [void](Select-EchoLive2DModel $sender.Tag)
                Sync-CompanionPresence
            })
            [void]$menu.Items.Add($custom)
        }
    } else {
        Add-BackgroundOption 'Live2D 角色（待配置模型）' {
            $hint="Live2D 舞台已内置。运行 scripts\Setup-Live2D.ps1 准备运行库，并将 *.model3.json 模型放入 runtime\live2d\model\ 即可自动启用。"
            $state.Text=$hint
            $window.FindName('Reply').Text=$hint
            Add-ConversationTurn $hint $false 'Live2D'
        }
    }
}
$menu.Add_Opened({ Update-EchoStageMenu })
Update-EchoStageMenu
$window.Add_StateChanged({Sync-CompanionPresence})
Sync-CompanionPresence
