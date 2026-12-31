$movie=$window.FindName('FieldVideo')
$poster=$window.FindName('Poster')
$motion=$window.FindName('Motion')
$wall=$window.FindName('Wallpaper')
$folder=Join-Path $PSScriptRoot '..\..\runtime'
$bg=@{File=(Join-Path $folder 'field.mp4'); Cover=(Join-Path $folder 'field.jpg'); VariantFile=''; VariantCover=''
      SnowFile=(Join-Path $folder 'wallpapers\gpt-snowbound.mp4'); SnowCover=(Join-Path $folder 'wallpapers\gpt-snowbound.jpg')
      Still=$null; SnowStill=$null; Stopped=$false; Chibi=$false; CustomWallpaper=$false; Failed=$false; Opened=$false; ActiveSource=''}
function Read-Backdrop([string]$Path) {
    $image=[Windows.Media.Imaging.BitmapImage]::new()
    $image.BeginInit()
    $image.CacheOption='OnLoad'
    $image.DecodePixelWidth=1200
    $image.UriSource=[uri](Resolve-Path -LiteralPath $Path).Path
    $image.EndInit()
    $image.Freeze()
    return $image
}
if(Test-Path -LiteralPath $bg.Cover) {
    try {$bg.Still=Read-Backdrop $bg.Cover} catch {$bg.Failed=$true}
}
if(Test-Path -LiteralPath $bg.SnowCover) {
    try {$bg.SnowStill=Read-Backdrop $bg.SnowCover} catch {}
}
$poster.Source=$bg.Still

function Sync-EchoStageBackdrop {
    $rooms=@{claude='claude-study.webp';kurisu='kurisu-lab.webp';gpt='gpt-observatory.webp'}
    $room=$rooms[$state.Persona.id]
    # The WPF room belongs to the active persona, even when the palette is pinned.
    if ((Get-Variable -Name lounge -ErrorAction SilentlyContinue) -and $lounge -and
        (Get-Variable -Name theme -ErrorAction SilentlyContinue) -and $theme.Effective) {
        $scene=$lounge.FindName('RoomScene')
        $key=if (!$bg.CustomWallpaper -and $theme.Effective.WallpaperMode -eq 'auto') { $room } else { '' }
        if ($scene -and $scene.Tag -ne $key) {
            $baseLayer=$lounge.FindName('RoomBase')
            $baseLayer.Fill=$null
            $scene.Source=$null
            $scene.Tag=$key
            if ($key) {
                try {
                    $scene.Source=Read-Backdrop (Join-Path $PSScriptRoot "../../site/assets/wallpapers/$key")
                    $canvas=@{claude='#0C0B0A';kurisu='#050D0E';gpt='#0B101C'}
                    $baseLayer.Fill=New-EchoFrozenBrush $canvas[$state.Persona.id]
                }
                catch { Write-Verbose "Room unavailable, retaining theme gradient: $_" }
            }
        }
    }
    if (!(Get-Variable -Name live2d -ErrorAction SilentlyContinue) -or !$live2d.Control -or !$live2d.Control.CoreWebView2) { return }
    if (!$live2d.Enabled -or !$live2d.Ready -or $bg.CustomWallpaper) { return }
    $desc=@{kind='none'}
    # Snowbound includes a painted character. Reserve it for standalone playback.
    if ($room -and $theme.Effective.WallpaperMode -eq 'auto' -and
        ($live2d.Kind -eq 'gpt-mesh' -or (Test-ClaudeCubism)) -and
        (Test-Path -LiteralPath (Join-Path $PSScriptRoot "../../site/assets/wallpapers/$room"))) {
        $desc=@{kind='image';src="https://echo.rooms/$room"}
    }
    if ($theme.Effective.WallpaperMode -eq 'custom' -and $live2d.WallpaperUrl) { return }
    $json=$desc | ConvertTo-Json -Compress
    [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.setBackdrop($json);")
}

function Update-Backdrop {
    $isGpt=($state.Persona.id -eq 'gpt')
    $l2dActive=(Get-Variable -Name live2d -ErrorAction SilentlyContinue) -and $live2d.Enabled -and !$live2d.Failed
    $liveSprite=(Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and $claudeLive.Enabled -and $claudeLive.Assets.Ready

    # Auto-select Snowbound cover for GPT when user hasn't picked a custom wallpaper (and restore wheatfield for Claude!)
    if (!$bg.CustomWallpaper) {
        if ($isGpt -and $bg.SnowStill) {
            if ($poster.Source -ne $bg.SnowStill) { $poster.Source=$bg.SnowStill; $bg.Failed=$false; $bg.Opened=$false }
        } elseif ($bg.Still -and $poster.Source -ne $bg.Still) {
            $poster.Source=$bg.Still; $bg.Failed=$false; $bg.Opened=$false
        }
    }

    $field=$null -ne $bg.Still -and $poster.Source -eq $bg.Still
    $snow=$null -ne $bg.SnowStill -and $poster.Source -eq $bg.SnowStill
    $heroClaude=$field -and !$bg.Chibi -and !$l2dActive -and !$liveSprite -and $state.Persona.id -eq 'claude'
    $heroGpt=$snow -and !$bg.Chibi -and !$l2dActive -and $isGpt
    $hero=$heroClaude -or $heroGpt

    $window.FindName('PortraitPanel').Visibility=if($liveSprite -or (!$heroClaude -and !$l2dActive -and $state.Persona.view -eq 'portrait')){'Visible'}else{'Collapsed'}
    $showCustomBg=(!$field -and !$snow -and $poster.Source -and !$l2dActive)
    $window.FindName('VideoPanel').Visibility=if($showCustomBg -or $hero){'Visible'}else{'Collapsed'}
    $window.FindName('Shade').Opacity=if($heroClaude){0.04}elseif($heroGpt){0.28}elseif($liveSprite -and $showCustomBg){0.22}else{0.58}

    $activeVideo=if ($heroGpt -and (Test-Path -LiteralPath $bg.SnowFile)) {
        $bg.SnowFile
    } elseif ($bg.VariantFile -and (Test-Path -LiteralPath $bg.VariantFile)) {
        $bg.VariantFile
    } else { $bg.File }

    $possible=($hero -and !$bg.Failed -and (Test-Path -LiteralPath $activeVideo) -and (Test-MotionAllowed))
    $motion.Visibility=if($possible){'Visible'}else{'Collapsed'}
    $play=$possible -and !$bg.Stopped -and $window.WindowState -ne 'Minimized'
    if ($play) {
        $targetUri=[uri](Resolve-Path -LiteralPath $activeVideo).Path
        if (!$movie.Source -or $movie.Source -ne $targetUri) {
            $bg.Opened=$false
            $bg.Failed=$false
            $movie.Source=$targetUri
        }
        $movie.Visibility='Visible'
        $movie.Play()
        if ((Get-Variable -Name presence -ErrorAction SilentlyContinue) -and $presence.Profile) {
            try { $movie.SpeedRatio=$presence.Profile.VideoSpeed } catch {}
        }
    } else {
        if ($movie.Source) {$movie.Pause()}
        $movie.Visibility=if($possible -and $bg.Stopped -and $bg.Opened){'Visible'}else{'Collapsed'}
    }
    $motion.ToolTip=if($bg.Stopped){'播放背景'}else{'暂停背景'}
    $window.FindName('MovieIcon').Data=if($bg.Stopped){'M0 0L11 7L0 14Z'}else{'M0 0H4V13H0ZM8 0H12V13H8Z'}
    if (Get-Command Sync-EchoStageBackdrop -ErrorAction SilentlyContinue) { Sync-EchoStageBackdrop }
    if (Get-Command Sync-Live2DState -ErrorAction SilentlyContinue) { Sync-Live2DState }
    if (Get-Command Sync-LoungeFigureLayout -ErrorAction SilentlyContinue) { Sync-LoungeFigureLayout }
}
$movie.Add_MediaOpened({$bg.Opened=$true})
$movie.Add_MediaEnded({$movie.Position=[TimeSpan]::Zero; Update-Backdrop})
$movie.Add_MediaFailed({$bg.Failed=$true; $movie.Close(); Update-Backdrop})
$motion.Add_Click({$bg.Stopped=!$bg.Stopped; if (Get-Variable -Name theme -ErrorAction SilentlyContinue) { $theme.Config.wallpaper.paused=$bg.Stopped; Save-EchoThemeSettings }; Update-Backdrop})
$window.Add_StateChanged({Update-Backdrop})
$window.Add_Closed({$movie.Close()})
$menu=[Windows.Controls.ContextMenu]::new()
$wall.ContextMenu=$menu
function Add-BackgroundOption([string]$Label,[scriptblock]$Action) {
    $item=[Windows.Controls.MenuItem]::new()
    $item.Header=$Label
    $item.Add_Click($Action)
    [void]$menu.Items.Add($item)
}
if ($bg.Still) { Add-BackgroundOption '麦田视讯' {if (Get-Command Enable-EchoLive2D -ErrorAction SilentlyContinue) {[void](Enable-EchoLive2D $false)}; if (Get-Command Enable-ClaudeLiveStage -ErrorAction SilentlyContinue) {[void](Enable-ClaudeLiveStage $false)}; $bg.CustomWallpaper=$false; $poster.Source=$bg.Still; $bg.Chibi=$false; Update-Backdrop} }
Add-BackgroundOption '跟随角色场景' {
    $bg.CustomWallpaper=$false
    $theme.Config.wallpaper.mode='auto'
    Save-EchoThemeSettings
    Set-Live2DCustomWallpaper ''
    Apply-EchoDesktopTheme -Force
    Update-Backdrop
}
if ($bg.SnowStill) { Add-BackgroundOption '月下拾光动态壁纸（GPT 龙娘）' { [void](Enable-EchoLive2D $false); $bg.CustomWallpaper=$false; $bg.Chibi=$false; $bg.Stopped=$false; $poster.Source=$bg.SnowStill; if (Get-Variable -Name theme -ErrorAction SilentlyContinue) { $theme.Config.wallpaper.mode='auto'; $theme.Config.wallpaper.paused=$false; Save-EchoThemeSettings }; Update-Backdrop } }
Add-BackgroundOption '显示 Q 版立绘' {if (Get-Command Enable-EchoLive2D -ErrorAction SilentlyContinue) {[void](Enable-EchoLive2D $false)}; if (Get-Command Enable-ClaudeLiveStage -ErrorAction SilentlyContinue) {[void](Enable-ClaudeLiveStage $false)}; $bg.Chibi=$true; Update-Backdrop; if (Get-Command Update-CompanionView -ErrorAction SilentlyContinue) {Update-CompanionView}}
Add-BackgroundOption '选择本机图片…' {
    $dialog=[Microsoft.Win32.OpenFileDialog]::new()
    $dialog.Filter='图片|*.jpg;*.jpeg;*.png;*.bmp'
    if ($dialog.ShowDialog($window)) {
        try {
            $bg.CustomWallpaper=$true
            $poster.Source=Read-Backdrop $dialog.FileName
            if (Get-Variable -Name theme -ErrorAction SilentlyContinue) {
                $theme.Config.wallpaper.mode='custom'; $theme.Config.wallpaper.kind='image'; $theme.Config.wallpaper.path=$dialog.FileName; Save-EchoThemeSettings
            }
            if (Get-Command Set-Live2DCustomWallpaper -ErrorAction SilentlyContinue) {
                Set-Live2DCustomWallpaper $dialog.FileName
            }
            Update-Backdrop
        } catch {[void][Windows.MessageBox]::Show($window,'图片无法打开，请尝试其他文件。','Project ECHO')}
    }
}
$wall.Add_Click({$menu.PlacementTarget=$wall; $menu.Placement='Bottom'; $menu.IsOpen=$true})
