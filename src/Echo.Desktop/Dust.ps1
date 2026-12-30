# Draw the specks once per theme, then move whole depth planes on the WPF compositor.
function New-DustPlane([int]$Depth, [bool]$WelcomeOnly, [string]$ThemeId='warm') {
    $rng=[Random]::new(191+$Depth+100*[int]$WelcomeOnly)
    $art=[Windows.Media.DrawingGroup]::new()
    $dc=$art.Open()
    $dc.DrawRectangle([Windows.Media.Brushes]::Transparent,$null,[Windows.Rect]::new(0,0,1000,620))
    $snow=($ThemeId -eq 'snowbound')
    $glow=if ($snow) {
        [Windows.Media.RadialGradientBrush]::new(
            [Windows.Media.Color]::FromArgb(46,163,222,255),
            [Windows.Media.Color]::FromArgb(0,203,190,255))
    } else {
        [Windows.Media.RadialGradientBrush]::new(
            [Windows.Media.Color]::FromArgb(51,255,181,78),
            [Windows.Media.Color]::FromArgb(0,255,157,49))
    }
    $count=if ($snow) {
        if ($WelcomeOnly) { @(22,10,5)[$Depth] } else { @(32,16,8)[$Depth] }
    } elseif ($WelcomeOnly) { @(35,15,7)[$Depth] } else { @(64,28,12)[$Depth] }
    for ($i=0;$i -lt $count;$i++) {
        if ($WelcomeOnly) {
            $t=$rng.NextDouble()
            $x=580-270*$t*$t
            $y=120+325*$rng.NextDouble()
            if ($x -lt 375 -and $y -gt 295 -and $y -lt 412) {continue}
        } elseif ($i%3 -eq 0) {
            $x=607+41*$rng.NextDouble()
            $y=102+343*$rng.NextDouble()
        } elseif ($i%3 -eq 1) {
            $x=950+44*$rng.NextDouble()
            $y=110+350*$rng.NextDouble()
        } else {
            $a=$rng.NextDouble()*[Math]::PI
            $r=151+54*$rng.NextDouble()
            $x=802+$r*[Math]::Cos($a)
            $y=235-$r*[Math]::Sin($a)
            if ($y -lt 85) {continue}
        }
        $point=[Windows.Point]::new($x,$y)
        $size=@(0.65,1.0,1.55)[$Depth]*(0.7+0.6*$rng.NextDouble())
        $alpha=@(98,153,208)[$Depth]*(0.62+0.38*$rng.NextDouble())
        $ink=if ($snow) {
            if ($i % 3 -eq 0) { [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromArgb([byte]$alpha,203,190,255)) }
            elseif ($i % 2 -eq 0) { [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromArgb([byte]$alpha,163,222,255)) }
            else { [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromArgb([byte]$alpha,246,248,255)) }
        } else {
            [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromArgb([byte]$alpha,255,$rng.Next(166,224),128))
        }
        if ($Depth -gt 0) {$dc.DrawEllipse($glow,$null,$point,4.5*$size,4.5*$size)}
        $dc.DrawEllipse($ink,$null,$point,$size,$size)
    }
    $dc.Close()
    $art.Freeze()
    $plane=[Windows.Controls.Image]::new()
    $plane.Source=[Windows.Media.DrawingImage]::new($art)
    $plane.RenderTransform=[Windows.Media.TranslateTransform]::new()
    $plane.Tag=$Depth
    return $plane
}

$dustState=@{Moving=$false; Scale=1.0; ThemeId='warm'}
function Rebuild-EchoDustPlanes([string]$ThemeId='warm') {
    $dustState.ThemeId=$ThemeId
    $dustState.Moving=$false
    foreach ($name in 'Dust','WelcomeDust') {
        $hostPanel=Get-DeskPart $name
        if (!$hostPanel) { continue }
        $hostPanel.Children.Clear()
        foreach ($depth in 0..2) {
            [void]$hostPanel.Children.Add((New-DustPlane $depth ($name -eq 'WelcomeDust') $ThemeId))
        }
    }
}
function Set-EchoDustTheme([string]$ThemeId='warm') {
    if ($dustState.ThemeId -eq $ThemeId) { return }
    Rebuild-EchoDustPlanes $ThemeId
    Sync-Dust
}
Rebuild-EchoDustPlanes 'warm'

function Sync-Dust {
    $prof=if ((Get-Variable -Name presence -ErrorAction SilentlyContinue) -and $presence.Profile) { $presence.Profile } else { $null }
    $modeAllows=if ($prof) { $prof.DustMoving } else { $true }
    $scale=if ($prof -and $prof.DustScale -gt 0) { $prof.DustScale } else { 1.0 }
    $moving=$book.Open -and !$bg.Stopped -and !$state.Deadline -and $modeAllows -and
        $window.WindowState -ne 'Minimized' -and (Test-MotionAllowed)
    if ($dustState.Moving -eq $moving -and $dustState.Scale -eq $scale) {return}
    $dustState.Moving=$moving
    $dustState.Scale=$scale
    $snow=($dustState.ThemeId -eq 'snowbound')
    foreach ($name in 'Dust','WelcomeDust') {
        foreach ($plane in (Get-DeskPart $name).Children) {
            $depth=$plane.Tag
            foreach ($axis in 'X','Y') {
                $prop=if ($axis -eq 'X') {[Windows.Media.TranslateTransform]::XProperty} else {[Windows.Media.TranslateTransform]::YProperty}
                $anim=$null
                if ($moving) {
                    $anim=[Windows.Media.Animation.DoubleAnimation]::new()
                    # Gentle drifting snow descent in snowbound theme vs warm upward embers in warm theme
                    $toY=if ($snow) { @(6,11,16)[$depth] } else { @(-7,-11,-17)[$depth] }
                    $anim.To=$(if ($axis -eq 'X') {@(4,-6,7)[$depth]} else {$toY}) * $scale
                    $dur=$(if ($axis -eq 'X') {11-$depth} else {9-$depth}) / [Math]::Max(0.75,[Math]::Min(1.35,$scale))
                    $anim.Duration=[TimeSpan]::FromSeconds($dur)
                    $anim.AutoReverse=$true
                    $anim.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
                    $anim.EasingFunction=[Windows.Media.Animation.SineEase]::new()
                    $anim.EasingFunction.EasingMode='EaseInOut'
                    [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($anim,20)
                }
                $plane.RenderTransform.BeginAnimation($prop,$anim)
            }
        }
    }
}
$window.Add_StateChanged({Sync-Dust})
