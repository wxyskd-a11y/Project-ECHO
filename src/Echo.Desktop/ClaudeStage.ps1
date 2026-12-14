# Native WPF 2.5D live sprite stage for custom Claude expression sheets (zero airspace occlusion).
$claudeLive=@{
    Assets=Find-EchoLiveSpriteAssets (Join-Path $PSScriptRoot '..\..\runtime')
    Enabled=$false
    Bitmaps=@{}
    CurrentFrame=''
    Blinking=$false
    MouthOpen=$false
    TapHappyUntil=[datetime]::MinValue
    NextBlinkAt=(Get-Date).AddSeconds(3.2)
    BlinkEndAt=[datetime]::MinValue
    LastMouthAt=[datetime]::MinValue
    Rng=[Random]::new()
}

function Load-EchoLiveBitmap([string]$Path) {
    $bmp=[Windows.Media.Imaging.BitmapImage]::new()
    $bmp.BeginInit()
    $bmp.CacheOption='OnLoad'
    $bmp.DecodePixelHeight=900
    $bmp.UriSource=[uri](Resolve-Path -LiteralPath $Path).Path
    $bmp.EndInit()
    $bmp.Freeze()
    return $bmp
}

function Initialize-ClaudeLiveSprites {
    if (!$claudeLive.Assets.Ready) { return $false }
    if ($claudeLive.Bitmaps.Count -gt 0) { return $true }
    foreach ($key in $claudeLive.Assets.Frames.Keys) {
        try {
            $claudeLive.Bitmaps[$key]=Load-EchoLiveBitmap $claudeLive.Assets.Frames[$key]
        } catch {}
    }
    return $claudeLive.Bitmaps.ContainsKey('gentle')
}

function Enable-ClaudeLiveStage([bool]$Enable) {
    if (!$Enable) {
        $claudeLive.Enabled=$false
        $claudeLive.CurrentFrame=''
        Update-Backdrop
        return $false
    }
    if (!(Initialize-ClaudeLiveSprites)) {
        $claudeLive.Enabled=$false
        return $false
    }
    if (Get-Command Enable-EchoLive2D -ErrorAction SilentlyContinue) { [void](Enable-EchoLive2D $false) }
    $claudeLive.Enabled=$true
    $bg.Chibi=$false
    $claudeLive.CurrentFrame=''
    Sync-ClaudeLiveFrame -Force
    Update-Backdrop
    return $true
}

function Trigger-ClaudeLiveTapExpression {
    if (!$claudeLive.Enabled) { return }
    $claudeLive.TapHappyUntil=(Get-Date).AddSeconds(2.2)
    Sync-ClaudeLiveFrame -Force
}

function Sync-ClaudeLiveFrame([switch]$Force) {
    if (!$claudeLive.Enabled -or !$claudeLive.Bitmaps.ContainsKey('gentle')) { return }
    $now=Get-Date
    $mode=if (Get-Command Get-PresenceMode -ErrorAction SilentlyContinue) { Get-PresenceMode } else { 'gentle' }
    $tapHappy=($now -lt $claudeLive.TapHappyUntil)
    $frame=Get-EchoLiveSpriteFrameName -Mode $mode -Mood $state.Mood -Blinking $claudeLive.Blinking -MouthOpen $claudeLive.MouthOpen -TapHappy $tapHappy
    if (!$claudeLive.Bitmaps.ContainsKey($frame)) { $frame='gentle' }
    if (!$Force -and $frame -ceq $claudeLive.CurrentFrame) { return }
    $claudeLive.CurrentFrame=$frame
    $window.FindName('PortraitImage').Source=$claudeLive.Bitmaps[$frame]
}

function Step-ClaudeLiveAnimation {
    if (!$claudeLive.Enabled -or $window.WindowState -eq 'Minimized') { return }
    $now=Get-Date
    $allow=Test-MotionAllowed
    $speaking=if (Get-Command Test-ModelStreamingNow -ErrorAction SilentlyContinue) { Test-ModelStreamingNow } else { $false }

    # Lip-sync mouth toggle while streaming model reply
    if ($speaking -and $allow) {
        if (($now - $claudeLive.LastMouthAt).TotalMilliseconds -ge 140) {
            $claudeLive.LastMouthAt=$now
            $claudeLive.MouthOpen=!$claudeLive.MouthOpen
        }
    } elseif ($claudeLive.MouthOpen) {
        $claudeLive.MouthOpen=$false
    }

    # Natural random blinking (every 2.8 - 5.4 seconds, 130ms blink duration)
    if ($allow -and !$claudeLive.MouthOpen) {
        if ($claudeLive.Blinking) {
            if ($now -ge $claudeLive.BlinkEndAt) {
                $claudeLive.Blinking=$false
                $claudeLive.NextBlinkAt=$now.AddMilliseconds($claudeLive.Rng.Next(2800,5400))
            }
        } elseif ($now -ge $claudeLive.NextBlinkAt) {
            $claudeLive.Blinking=$true
            $claudeLive.BlinkEndAt=$now.AddMilliseconds(135)
        }
    } elseif ($claudeLive.Blinking) {
        $claudeLive.Blinking=$false
    }

    Sync-ClaudeLiveFrame
}

# Subtle mouse parallax / gaze tilt when Claude 2.5D is active in gentle/active idle
$window.Add_MouseMove({
    param($s,$e)
    if (!$claudeLive.Enabled -or !(Test-MotionAllowed) -or $window.WindowState -eq 'Minimized') { return }
    $mode=if (Get-Command Get-PresenceMode -ErrorAction SilentlyContinue) { Get-PresenceMode } else { 'gentle' }
    if ($mode -eq 'silent' -or $state.Deadline) {
        if ($presence.MoveTx.X -ne 0.0) { $presence.MoveTx.X=0.0 }
        return
    }
    $pos=$e.GetPosition($window)
    $nx=([Math]::Max(0.0,[Math]::Min(1.0,$pos.X / [Math]::Max(1.0,$window.ActualWidth))) - 0.5) * 2.0
    $gain=if ($mode -eq 'active') {4.5} else {2.6}
    $presence.MoveTx.X=[Math]::Round($nx * $gain,2)
})

# Auto-activate Claude 2.5D on normal launch when runtime\claude-live\gentle.png is available
if (!$TestUI -and $claudeLive.Assets.Ready) {
    if (Initialize-ClaudeLiveSprites) {
        $claudeLive.Enabled=$true
    }
}
