# Optional WebView2-hosted stage bridge supporting both 60 FPS Claude WebGL Rig and Live2D Cubism models.
$live2d=@{
    Emotion=''
    EmotionUntil=[datetime]::MinValue
    EmotionPin=''
    Assets=Find-EchoLive2DAssets (Join-Path $PSScriptRoot '..\..\runtime')
    RigReady=$false
    Palm=''
    PalmTip=-1
    PortraitRig=$false
    OriginalRig=$false
    RichRig=$false
    ArmRig=$false
    OriginalUrl='Claude/Claude.model3.json'
    FoldedUrl=''
    ClaudeUrl='Claude/Claude.model3.json'
    ShowMedium=$false
    StageError=''
    Kind='claude-rig' # 'claude-rig' or 'cubism'
    Control=$null
    Initialized=$false
    Enabled=$false
    Ready=$false
    Failed=$false
    Host=$null
    ClipQueued=$false
    LastStateJson=''
    LastPointerAt=[datetime]::MinValue
    WallpaperUrl=''
}

$pixiFile=Join-Path $live2d.Assets.VendorDir 'pixi.min.js'
$hasWv2=($live2d.Assets.CoreDll -and $live2d.Assets.WpfDll -and (Test-Path -LiteralPath $pixiFile))
$live2d.RigReady=$hasWv2 -and ((Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and $claudeLive.Assets.Ready)

$live2d.FullAvailable=$live2d.RigReady -and (Test-Path -LiteralPath (Join-Path $claudeLive.Assets.RootDir 'full.png'))
$live2d.ShowFull=$live2d.FullAvailable
$live2d.Layered=$live2d.FullAvailable -and (Test-Path (Join-Path $claudeLive.Assets.RootDir 'body.png')) -and (Test-Path (Join-Path $claudeLive.Assets.RootDir 'arms.png'))
$live2d.Motion=@{}
if ($live2d.RigReady) {
    $motionFile=Join-Path $claudeLive.Assets.RootDir 'motion.json'
    if (Test-Path -LiteralPath $motionFile) {
        try {
            $motionSettings=Get-Content -LiteralPath $motionFile -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            foreach ($key in 'turn','sway','follow') {
                if ($motionSettings.PSObject.Properties[$key] -and $motionSettings.$key -is [ValueType]) {
                    $live2d.Motion[$key]=[double]$motionSettings.$key
                }
            }
        } catch { $live2d.Motion=@{} }
    }
}

$live2d.CubismClaude=$false
if ($live2d.Assets.Ready -and @($live2d.Assets.Models | Where-Object RelativeUrl -eq $live2d.OriginalUrl).Count -gt 0) {
    $marker=Join-Path $live2d.Assets.ModelDir 'Claude\Claude.echo.json'
    if (Test-Path -LiteralPath $marker) {
        try {
            $bundle=Get-Content -LiteralPath $marker -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            $live2d.CubismClaude=($bundle.version -eq 1)
            $live2d.OriginalRig=($bundle.PSObject.Properties['profile'] -and $bundle.profile -eq 'original')
            $live2d.RichRig=($live2d.OriginalRig -and $bundle.PSObject.Properties['rich'] -and $bundle.rich -eq 1)
            $live2d.ArmRig=($live2d.OriginalRig -and $bundle.PSObject.Properties['armRig'] -and $bundle.armRig -eq 1)
            $folded='Claude/Folded/ClaudeFolded.model3.json'
            if ($live2d.ArmRig -and $bundle.PSObject.Properties['folded'] -and $bundle.folded -eq 1 -and
                ($live2d.Assets.Models.RelativeUrl -contains $folded)) {
                $live2d.FoldedUrl=$folded
                $live2d.ClaudeUrl=$folded
            }
            $live2d.PortraitRig=($bundle.PSObject.Properties['profile'] -and $bundle.profile -eq 'portrait')
            if ($bundle.PSObject.Properties['palm']) { $live2d.Palm=[string]$bundle.palm }
            if ($bundle.PSObject.Properties['palmTip'] -and $bundle.palmTip -is [ValueType]) { $live2d.PalmTip=[int]$bundle.palmTip }
        } catch { $live2d.CubismClaude=$false }
    }
}
function Test-ClaudeCubism {
    return $live2d.CubismClaude -and $live2d.Kind -eq 'cubism' -and $live2d.Assets.ModelRelativeUrl -eq $live2d.ClaudeUrl
}
function Get-StageConfig {
    if (Test-ClaudeCubism) {
        $folded=$live2d.ClaudeUrl -eq $live2d.FoldedUrl
        return @{
            EchoClaude=$true; Original=$live2d.OriginalRig; Portrait=$live2d.PortraitRig
            Palm=$live2d.Palm; PalmTip=$live2d.PalmTip
            Full=$live2d.ShowFull; Medium=$live2d.ShowMedium
            Motion=($live2d.Motion + @{arms=($live2d.ArmRig -and !$folded); folded=$folded; rich=$live2d.RichRig})
        }
    }
    return $live2d.Assets.Config
}

function Set-ClaudeFraming([bool]$Full,[switch]$Medium) {
    if ($live2d.CubismClaude) {
        $live2d.ShowFull=$Full
        $live2d.ShowMedium=$live2d.ArmRig -and !$Full -and $Medium.IsPresent
        if (!(Test-ClaudeCubism) -or !$live2d.Enabled) {
            [void](Select-EchoLive2DModel $live2d.ClaudeUrl -Transient)
        }
        if ($live2d.Ready -and $live2d.Control) {
            $arg=if ($Full) {'true'} else {'false'}
            $mid=if ($live2d.ShowMedium) {'true'} else {'false'}
            [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.setFraming($arg,$mid);")
        }
        Sync-CompanionPresence
        return
    }
    $live2d.ShowFull=$Full -and $live2d.FullAvailable
    [void](Enable-ClaudeWebGLRig $true)
    if ($live2d.Ready -and $live2d.Control) {
        $arg=if ($live2d.ShowFull) {'true'} else {'false'}
        [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoRig && window.echoRig.setFraming($arg);")
    }
    Sync-CompanionPresence
}

function Get-Live2DStageUrl {
    if ($live2d.Kind -eq 'claude-rig') { return 'https://echo.stage/claude_rig.html' }
    return 'https://echo.stage/stage.html'
}

function Request-StageRegion {
    if (!$live2d.Control -or $live2d.ClipQueued) { return }
    $live2d.ClipQueued=$true
    # Measure the native child after WPF has reparented and scaled it.
    [void]$window.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Loaded,[action]{
        $live2d.ClipQueued=$false
        $view=$live2d.Control
        if (!$view -or !$view.IsVisible) { return }
        if (![Echo.StageRegion]::Apply($view.Handle,$book.Open)) {
            $live2d.Failed=$true
            $live2d.Enabled=$false
            Update-Backdrop
        }
    })
}

function Initialize-EchoLive2DHost {
    if ($TestUI -or $live2d.Initialized -or $live2d.Failed -or (!$live2d.Assets.Ready -and !$live2d.RigReady)) { return $false }
    $live2d.Initialized=$true
    try {
        Add-Type -AssemblyName System.Drawing
        if ($live2d.Assets.LoaderDll) {
            $loaderDir=[IO.Path]::GetDirectoryName($live2d.Assets.LoaderDll)
            if ($env:PATH -notlike "*$loaderDir*") { $env:PATH="$loaderDir;$env:PATH" }
        }
        Add-Type -Path $live2d.Assets.CoreDll
        Add-Type -Path $live2d.Assets.WpfDll
        Add-Type -Path (Join-Path $PSScriptRoot 'StageRegion.cs')

        $wv=[Microsoft.Web.WebView2.Wpf.WebView2]::new()
        $wv.DefaultBackgroundColor=[System.Drawing.Color]::FromArgb(255,48,32,22)
        $wv.HorizontalAlignment='Stretch'
        $wv.VerticalAlignment='Stretch'
        $wv.Visibility='Collapsed'

        $wvBase=Join-Path $env:LOCALAPPDATA 'EchoDesktop'
        $wv.Add_Loaded({Request-StageRegion})
        $wv.Add_IsVisibleChanged({Request-StageRegion})
        $wv.Add_SizeChanged({Request-StageRegion})
        $window.Add_SizeChanged({Request-StageRegion})
        $window.Add_DpiChanged({Request-StageRegion})
        $userData=Join-Path $wvBase "webview2-$PID"
        $live2d.UserDataDir=$userData
        $wv.CreationProperties=[Microsoft.Web.WebView2.Wpf.CoreWebView2CreationProperties]::new()
        $wv.CreationProperties.UserDataFolder=$userData

        $wv.Add_CoreWebView2InitializationCompleted({
            param($sender,$e)
            if (!$e.IsSuccess) {
                $live2d.Failed=$true
                $live2d.Enabled=$false
                Update-Backdrop
                return
            }
            try {
                $core=$sender.CoreWebView2
                $core.Settings.AreDefaultContextMenusEnabled=$false
                $core.Settings.AreDevToolsEnabled=$false
                $core.Settings.IsStatusBarEnabled=$false
                $core.Settings.IsZoomControlEnabled=$false
                $access=[Microsoft.Web.WebView2.Core.CoreWebView2HostResourceAccessKind]::Allow
                $core.SetVirtualHostNameToFolderMapping('echo.stage',(Join-Path $PSScriptRoot 'live2d'),$access)
                if (Test-Path -LiteralPath $live2d.Assets.VendorDir) {
                    $core.SetVirtualHostNameToFolderMapping('echo.vendor',$live2d.Assets.VendorDir,$access)
                }
                if (Test-Path -LiteralPath $live2d.Assets.ModelDir) {
                    $core.SetVirtualHostNameToFolderMapping('echo.model',$live2d.Assets.ModelDir,$access)
                }
                if ((Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $claudeLive.Assets.RootDir)) {
                    $core.SetVirtualHostNameToFolderMapping('echo.claude',$claudeLive.Assets.RootDir,$access)
                }

                $core.Add_WebMessageReceived({
                    param($s,$msgArgs)
                    try {
                        $raw=$msgArgs.TryGetWebMessageAsString()
                        $msg=$raw | ConvertFrom-Json -ErrorAction Stop
                        switch ($msg.type) {
                            'boot' {
                                if ($live2d.Kind -eq 'claude-rig') {
                                    $initObj=[ordered]@{
                                        baseUrl='https://echo.claude/'
                                        fullBodyUrl=if ($live2d.FullAvailable) {'https://echo.claude/full.png'} else {''}
                                        showFull=$live2d.ShowFull
                                        layered=$live2d.Layered
                                        motion=$live2d.Motion
                                        wallpaperUrl=$live2d.WallpaperUrl
                                        initialState=(Get-Live2DStatePayload)
                                    } | ConvertTo-Json -Depth 6 -Compress
                                    [void]$s.ExecuteScriptAsync("window.echoRig && window.echoRig.init($initObj);")
                                } else {
                                    $initObj=[ordered]@{
                                        modelUrl='https://echo.model/'+$live2d.Assets.ModelRelativeUrl
                                        config=(Get-StageConfig)
                                        wallpaperUrl=$live2d.WallpaperUrl
                                        initialState=(Get-Live2DStatePayload)
                                    } | ConvertTo-Json -Depth 6 -Compress
                                    [void]$s.ExecuteScriptAsync("window.echoStage && window.echoStage.init($initObj);")
                                }
                            }
                            'ready' {
                                $live2d.Ready=$true
                                $live2d.Failed=$false
                                Sync-Live2DState -Force
                                Update-Backdrop
                            }
                            'tap' {
                                $area=if ($msg.PSObject.Properties['area']) {[string]$msg.area} else {'body'}
                                Invoke-CompanionStageTap $area
                            }
                            'error' {
                                $live2d.StageError=$raw
                                if (Test-ClaudeCubism) {
                                    $live2d.CubismClaude=$false
                                    if (Enable-ClaudeWebGLRig $true) { return }
                                }
                                $live2d.Failed=$true
                                $live2d.Enabled=$false
                                Update-Backdrop
                            }
                        }
                    } catch {}
                })
                $sender.Source=[uri](Get-Live2DStageUrl)
            } catch {
                $live2d.Failed=$true
                $live2d.Enabled=$false
                Update-Backdrop
            }
        })

        $hostPanel=$window.FindName('PortraitPanel').Parent
        $live2d.Host=$hostPanel
        $live2d.Control=$wv
        [void]$hostPanel.Children.Add($wv)
        if ($window.IsLoaded) {
            [void]$wv.EnsureCoreWebView2Async()
        } else {
            $window.Add_Loaded({
                if ($live2d.Control -and !$live2d.Failed) {
                    try { [void]$live2d.Control.EnsureCoreWebView2Async() } catch { $live2d.Failed=$true; $live2d.Enabled=$false; Update-Backdrop }
                }
            })
        }
        return $true
    } catch {
        $live2d.Failed=$true
        $live2d.Enabled=$false
        return $false
    }
}

function Get-EchoActiveEmotion {
    if ($live2d.EmotionPin) { return $live2d.EmotionPin }
    if ($live2d.Emotion -and (Get-Date) -lt $live2d.EmotionUntil) { return $live2d.Emotion }
    return ''
}

function Set-EchoLive2DEmotion([string]$Text, [string]$Mood=$state.Mood, [int]$HoldSeconds=7) {
    $previous=Get-EchoActiveEmotion
    $live2d.Emotion=Get-EchoTextEmotion -Text $Text -Mood $Mood
    $live2d.EmotionUntil=(Get-Date).AddSeconds($HoldSeconds)
    if ($previous -ne (Get-EchoActiveEmotion)) { Sync-Live2DState }
}

function Set-EchoLive2DExpressionPin([string]$Name) {
    if ($Name -cnotin '','smile','happy','shy','surprised','sad','angry','focus') { return }
    $live2d.EmotionPin=$Name
    Sync-Live2DState -Force
}

function Get-Live2DStatePayload {
    $pending=if ($book.Index -ge 0) { $book.Items[$book.Index].Pending } else { $null }
    $voiceSpeaking=(Get-Command Test-EchoVoiceSpeaking -ErrorAction SilentlyContinue) -and (Test-EchoVoiceSpeaking)
    $speaking=[bool](($pending -and $pending.Streaming) -or $voiceSpeaking)
    $mode=if ((Get-Variable -Name planner -ErrorAction SilentlyContinue) -and $planner.Proactive) { $planner.Proactive.Mode } else { 'gentle' }
    $prof=Get-EchoPresenceProfile -Mode $mode -Mood $state.Mood -Speaking $speaking -ReducedMotion (!(Test-MotionAllowed))
    return [ordered]@{
        mode=$prof.Mode
        mood=$prof.Mood
        emotion=(Get-EchoActiveEmotion)
        emotionPinned=[bool]$live2d.EmotionPin
        speaking=$prof.Speaking
        thinking=($null -ne $pending -and !$speaking)
        reducedMotion=$prof.ReducedMotion
        expression=$prof.Live2DExpression
        motion=$prof.Live2DMotionGroup
        motionSpeed=$prof.Live2DMotionSpeed
    }
}

function Sync-Live2DState([switch]$Force) {
    if (!$live2d.Control) { return }
    $visible=$live2d.Enabled -and $live2d.Ready -and !$live2d.Failed -and ($window.WindowState -ne 'Minimized')
    $live2d.Control.Visibility=if ($visible) {'Visible'} else {'Collapsed'}
    if (!$visible -or !$live2d.Control.CoreWebView2) { return }
    $json=(Get-Live2DStatePayload) | ConvertTo-Json -Depth 4 -Compress
    if (!$Force -and $json -ceq $live2d.LastStateJson) { return }
    $live2d.LastStateJson=$json
    $fn=if ($live2d.Kind -eq 'claude-rig') {'window.echoRig && window.echoRig.setState'} else {'window.echoStage && window.echoStage.setState'}
    try { [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("$fn($json);") } catch {}
}

function Set-Live2DCustomWallpaper([string]$FilePath) {
    if (!$live2d.Control -or !$live2d.Control.CoreWebView2) { return }
    if (!$FilePath -or !(Test-Path -LiteralPath $FilePath)) {
        $live2d.WallpaperUrl=''
        try { [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("(window.echoRig || window.echoStage)?.setWallpaper('');") } catch {}
        return
    }
    try {
        $full=(Resolve-Path -LiteralPath $FilePath).Path
        $dir=[IO.Path]::GetDirectoryName($full)
        $name=[uri]::EscapeDataString([IO.Path]::GetFileName($full))
        $access=[Microsoft.Web.WebView2.Core.CoreWebView2HostResourceAccessKind]::Allow
        $live2d.Control.CoreWebView2.SetVirtualHostNameToFolderMapping('echo.wall',$dir,$access)
        $url="https://echo.wall/$name"
        $live2d.WallpaperUrl=$url
        $uJson=ConvertTo-Json $url
        [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("(window.echoRig || window.echoStage)?.setWallpaper($uJson);")
    } catch {}
}

function Enable-ClaudeWebGLRig([bool]$Enable) {
    if (!$Enable) {
        if ($live2d.Kind -eq 'claude-rig') {
            $live2d.Enabled=$false
            Sync-Live2DState
            Update-Backdrop
        }
        return $false
    }
    if (!$live2d.RigReady) { return $false }
    if (Get-Command Enable-ClaudeLiveStage -ErrorAction SilentlyContinue) { $claudeLive.Enabled=$false }
    $switching=($live2d.Kind -ne 'claude-rig')
    $live2d.Kind='claude-rig'
    $live2d.Enabled=$true
    $live2d.Failed=$false
    $live2d.LastStateJson=''
    if (!$live2d.Initialized) {
        [void](Initialize-EchoLive2DHost)
    } elseif ($switching -and $live2d.Control) {
        $live2d.Ready=$false
        $live2d.Control.Source=[uri](Get-Live2DStageUrl)
    }
    Sync-Live2DState -Force
    Update-Backdrop
    return $true
}

function Select-EchoLive2DModel([string]$ModelName,[switch]$Transient) {
    if (!$live2d.Assets.Ready) { return $false }
    $picked=$null
    foreach ($m in $live2d.Assets.Models) {
        if ($m.Name -ieq $ModelName -or $m.RelativeUrl -ieq $ModelName) { $picked=$m; break }
    }
    if (!$picked) { return $false }
    if (Get-Command Enable-ClaudeLiveStage -ErrorAction SilentlyContinue) { $claudeLive.Enabled=$false }
    if ($picked.RelativeUrl -in @($live2d.OriginalUrl,$live2d.FoldedUrl)) {
        $live2d.ClaudeUrl=$picked.RelativeUrl
    }
    $live2d.Assets.ModelName=$picked.Name
    $live2d.Assets.ModelRelativeUrl=$picked.RelativeUrl
    $live2d.Assets.ModelFile=$picked.FullName
    $live2d.Assets.Config.Model=$picked.Name
    if (!$Transient -and !$TestUI -and $live2d.Assets.ConfigPath) {
        try {
            $json=$live2d.Assets.Config | ConvertTo-Json -Depth 5
            [IO.File]::WriteAllText($live2d.Assets.ConfigPath,$json,[Text.UTF8Encoding]::new($false))
        } catch {}
    }
    $switching=($live2d.Kind -ne 'cubism')
    $live2d.Kind='cubism'
    $live2d.Enabled=$true
    $live2d.Failed=$false
    $live2d.LastStateJson=''
    if (!$live2d.Initialized) {
        [void](Initialize-EchoLive2DHost)
    } elseif ($switching -and $live2d.Control) {
        $live2d.Ready=$false
        $live2d.Control.Source=[uri](Get-Live2DStageUrl)
    } elseif ($live2d.Control -and $live2d.Control.CoreWebView2 -and $live2d.Ready) {
        $url='https://echo.model/'+$picked.RelativeUrl
        $cfgJson=(Get-StageConfig) | ConvertTo-Json -Depth 5 -Compress
        $urlJson=ConvertTo-Json $url
        try { [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.loadModel($urlJson, $cfgJson);") } catch {}
    }
    Sync-Live2DState -Force
    Update-Backdrop
    return $true
}

function Enable-EchoLive2D([bool]$Enable) {
    if (!$Enable) {
        $live2d.Enabled=$false
        Sync-Live2DState
        Update-Backdrop
        return $true
    }
    if (!$live2d.Assets.Ready) {
        $live2d.Enabled=$false
        return $false
    }
    return Select-EchoLive2DModel $live2d.Assets.ModelName
}

# Forward pointer positions to either Claude renderer.
$window.Add_MouseMove({
    param($s,$e)
    if (!$live2d.Enabled -or !$live2d.Ready -or ($live2d.Kind -ne 'claude-rig' -and !(Test-ClaudeCubism)) -or !$live2d.Control -or !$live2d.Control.CoreWebView2) { return }
    $now=Get-Date
    if (($now - $live2d.LastPointerAt).TotalMilliseconds -lt 20) { return }
    $live2d.LastPointerAt=$now
    $pos=$e.GetPosition($window)
    $view=$live2d.Control
    if (!$view.IsVisible) { return }
    $eyeLine=if ((Test-ClaudeCubism) -and $live2d.OriginalRig) {
        if ($live2d.ShowFull) {0.122} elseif ($live2d.ShowMedium) {0.20} else {0.29}
    } elseif ($live2d.ShowFull) {0.14} elseif ($live2d.PortraitRig -and (Test-ClaudeCubism)) {0.29} else {0.27}
    $origin=$view.TranslatePoint([Windows.Point]::new($view.ActualWidth*0.5,$view.ActualHeight*$eyeLine),$window)
    $centerX=$origin.X
    $centerY=$origin.Y
    $nx=[Math]::Round([Math]::Max(-1.0,[Math]::Min(1.0,($pos.X - $centerX) / [Math]::Max(180.0,$window.ActualWidth * 0.32))),3)
    $ny=[Math]::Round([Math]::Max(-1.0,[Math]::Min(1.0,($pos.Y - $centerY) / [Math]::Max(160.0,$window.ActualHeight * 0.36))),3)
    $argsJson=ConvertTo-Json -InputObject @($nx,$ny) -Compress
    try { [void]$view.CoreWebView2.ExecuteScriptAsync("(window.echoRig || window.echoStage)?.setPointer(...$argsJson);") } catch {}
})

# Prefer the local Claude Cubism bundle, retaining the previous fallback stages.
if (!$TestUI) {
    if ($live2d.CubismClaude) {
        $live2d.ShowFull=!($live2d.PortraitRig -or $live2d.OriginalRig)
        $live2d.ShowMedium=$live2d.ArmRig
        [void](Select-EchoLive2DModel $live2d.ClaudeUrl -Transient)
    } elseif ($live2d.RigReady) {
        if (Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) { $claudeLive.Enabled=$false }
        $live2d.Kind='claude-rig'
        $live2d.Enabled=$true
        [void](Initialize-EchoLive2DHost)
    } elseif ($live2d.Assets.Ready -and !((Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and $claudeLive.Enabled)) {
        $live2d.Kind='cubism'
        $live2d.Enabled=$true
        [void](Initialize-EchoLive2DHost)
    }
}

$window.Add_Closed({
    if ($live2d.Control) {
        try { $live2d.Control.Dispose() } catch {}
        $live2d.Control=$null
    }
    if ($live2d.ContainsKey('UserDataDir') -and $live2d.UserDataDir -and (Test-Path -LiteralPath $live2d.UserDataDir)) {
        try { Remove-Item -LiteralPath $live2d.UserDataDir -Recurse -Force -ErrorAction SilentlyContinue } catch {}
    }
})
