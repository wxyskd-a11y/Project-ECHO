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

function Sync-GptStageBackdrop {
    if (!(Get-Variable -Name live2d -ErrorAction SilentlyContinue) -or !$live2d.Control -or !$live2d.Control.CoreWebView2) { return }
    if ($live2d.Kind -ne 'gpt-mesh' -or !$live2d.Enabled -or !$live2d.Ready) { return }
    if ($bg.CustomWallpaper) { return }
    $eff=if ((Get-Variable -Name theme -ErrorAction SilentlyContinue) -and $theme.Effective) { $theme.Effective } else { $null }
    $desc=$null
    if ($eff -and $eff.WallpaperMode -eq 'none') {
        $desc=@{ kind='none' }
    } elseif ($eff -and $eff.WallpaperKind -eq 'video' -and (Test-Path -LiteralPath $bg.SnowFile)) {
        $desc=@{
            kind='video'
            src='https://echo.wallpapers/gpt-snowbound.mp4'
            poster=if (Test-Path -LiteralPath $bg.SnowCover) {'https://echo.wallpapers/gpt-snowbound.jpg'} else {''}
            paused=([bool]$bg.Stopped -or $window.WindowState -eq 'Minimized' -or !(Test-MotionAllowed))
        }
    } elseif (Test-Path -LiteralPath $bg.SnowCover) {
        $desc=@{ kind='image'; src='https://echo.wallpapers/gpt-snowbound.jpg' }
    }
    if ($desc) {
        $json=$desc | ConvertTo-Json -Depth 4 -Compress
        try { [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.setBackdrop && window.echoStage.setBackdrop($json);") } catch {}
    }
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

    $gptWebVideo=($l2dActive -and $live2d.Kind -eq 'gpt-mesh' -and !$bg.CustomWallpaper -and (Test-Path -LiteralPath $bg.SnowFile))
    $possible=($hero -and !$bg.Failed -and (Test-Path -LiteralPath $activeVideo) -and (Test-MotionAllowed))
    $motion.Visibility=if($possible -or ($gptWebVideo -and (Test-MotionAllowed))){'Visible'}else{'Collapsed'}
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
    if (Get-Command Sync-GptStageBackdrop -ErrorAction SilentlyContinue) { Sync-GptStageBackdrop }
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
if ($bg.SnowStill) { Add-BackgroundOption '月下拾光动态壁纸（GPT 龙娘）' { $bg.CustomWallpaper=$false; $bg.Chibi=$false; $bg.Stopped=$false; $poster.Source=$bg.SnowStill; if (Get-Variable -Name theme -ErrorAction SilentlyContinue) { $theme.Config.wallpaper.mode='auto'; $theme.Config.wallpaper.paused=$false; Save-EchoThemeSettings }; Update-Backdrop } }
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
