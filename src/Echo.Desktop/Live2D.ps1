# Optional WebView2-hosted stage bridge supporting both 60 FPS Claude WebGL Rig and Live2D Cubism models.
$live2d=@{
    Emotion=''
    EmotionUntil=[datetime]::MinValue
    EmotionPin=''
    ChatTurn=$null
    ChatSequence=0
    Assets=Find-EchoLive2DAssets (Join-Path $PSScriptRoot '..\..\runtime')
    RigReady=$false
    Bundles=@{}
    BuiltInUrls=@()
    ActivePersona=''
    GptFolded=($PreviewPersona -eq 'gpt' -and $PreviewStance -eq 'folded')
    PreferFolded=!($PreviewPersona -and $PreviewStance -eq 'relaxed')
    LoadingUrl=''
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
            if ($motionSettings.PSObject.Properties['heart']) {
                $live2d.Motion.heart=$motionSettings.heart
            }
            foreach ($key in 'turn','sway','follow') {
                if ($motionSettings.PSObject.Properties[$key] -and $motionSettings.$key -is [ValueType]) {
                    $live2d.Motion[$key]=[double]$motionSettings.$key
                }
            }
        } catch { $live2d.Motion=@{} }
    }
}

function Get-EchoPersonaBundle([string]$Name,[string]$Original,[string]$Folded) {
    $marker=Join-Path $live2d.Assets.ModelDir "$Name/$Name.echo.json"
    if (!$live2d.Assets.Ready -or $original -notin $live2d.Assets.Models.RelativeUrl -or !(Test-Path -LiteralPath $marker)) { return }
    try {
        $meta=Get-Content -LiteralPath $marker -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        if ($meta.version -ne 1) { return }
        $keys=$meta.PSObject.Properties
        $isOriginal=$keys['profile'] -and $meta.profile -eq 'original'
        $arms=$isOriginal -and $keys['armRig'] -and $meta.armRig -eq 1
        return @{
            OriginalUrl=$original
            FoldedUrl=if ($arms -and $keys['folded'] -and $meta.folded -eq 1 -and $folded -in $live2d.Assets.Models.RelativeUrl) { $folded } else { '' }
            OriginalRig=$isOriginal
            ArmRig=$arms
            RichRig=($isOriginal -and $keys['rich'] -and $meta.rich -eq 1)
            PortraitRig=($keys['profile'] -and $meta.profile -eq 'portrait')
            Palm=if ($keys['palm']) { [string]$meta.palm } else { '' }
            PalmTip=if ($keys['palmTip'] -and $meta.palmTip -is [ValueType]) { [int]$meta.palmTip } else { -1 }
        }
    } catch { return }
}
foreach ($modelName in 'Claude','Kurisu') {
    $originalUrl="$modelName/$modelName.model3.json"
    $foldedUrl="$modelName/Folded/$($modelName)Folded.model3.json"
    $live2d.BuiltInUrls+=@($originalUrl,$foldedUrl)
    $bundle=Get-EchoPersonaBundle $modelName $originalUrl $foldedUrl
    if ($bundle) { $live2d.Bundles[$modelName.ToLowerInvariant()]=$bundle }
}

function Sync-ActiveLive2DBundle {
    $live2d.ActivePersona=$state.Persona.id
    $bundle=$live2d.Bundles[$state.Persona.id]
    $live2d.CubismClaude=($null -ne $bundle)
    if (!$bundle) {
        $bundle=@{OriginalUrl=''; FoldedUrl=''; OriginalRig=$false; ArmRig=$false; RichRig=$false; PortraitRig=$false; Palm=''; PalmTip=-1}
    }
    foreach ($key in $bundle.Keys) { $live2d[$key]=$bundle[$key] }
    $live2d.ClaudeUrl=if ($live2d.PreferFolded -and $live2d.FoldedUrl) { $live2d.FoldedUrl } else { $live2d.OriginalUrl }
}

function Test-ClaudeCubism {
    return $live2d.CubismClaude -and $live2d.Kind -eq 'cubism' -and $live2d.Assets.ModelRelativeUrl -eq $live2d.ClaudeUrl
}
function Test-GptMeshRig {
    return $state.Persona.id -eq 'gpt' -and $live2d.Assets.RigReadyGpt
}
function Get-StageConfig {
    if ($state.Persona.id -eq 'gpt' -and $live2d.Assets.RigReadyGpt) {
        $folded=[bool]$live2d.GptFolded
        return @{
            Persona='gpt'
            Renderer='mesh'
            EchoClaude=$false
            Original=$false
            Full=$live2d.ShowFull
            Medium=$live2d.ShowMedium
            Motion=@{arms=!$folded; folded=$folded; rich=$true}
        }
    }
    if (Test-ClaudeCubism) {
        $folded=$live2d.ClaudeUrl -eq $live2d.FoldedUrl
        return @{
            Persona=$state.Persona.id
            EchoClaude=$true; Original=$live2d.OriginalRig; Portrait=$live2d.PortraitRig
            Palm=$live2d.Palm; PalmTip=$live2d.PalmTip
            Full=$live2d.ShowFull; Medium=$live2d.ShowMedium
            Motion=($live2d.Motion + @{arms=($live2d.ArmRig -and !$folded); folded=$folded; rich=$live2d.RichRig})
        }
    }
    return $live2d.Assets.Config | Select-Object *,@{Name='Persona';Expression={$state.Persona.id}}
}

function Set-ClaudeFraming([bool]$Full,[switch]$Medium) {
    if (Test-GptMeshRig) {
        $live2d.ShowFull=$Full
        $live2d.ShowMedium=!$Full -and $Medium.IsPresent
        if ($live2d.Kind -ne 'gpt-mesh' -or !$live2d.Enabled) {
            [void](Enable-GptMeshStage $true)
        }
        if ($live2d.Ready -and $live2d.Control) {
            $arg=if ($Full) {'true'} else {'false'}
            $mid=if ($live2d.ShowMedium) {'true'} else {'false'}
            [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.setFraming($arg,$mid);")
        }
        Sync-CompanionPresence
        return
    }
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
    return 'https://echo.stage/stage.html?v=echo-gpt-1'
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
    if ($TestUI -or $live2d.Initialized -or $live2d.Failed -or (!$live2d.Assets.Ready -and !$live2d.RigReady -and !$live2d.Assets.RigReadyGpt)) { return $false }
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
                $rooms=Join-Path $PSScriptRoot '../../site/assets/wallpapers'
                if (Test-Path -LiteralPath $rooms) {
                    $core.SetVirtualHostNameToFolderMapping('echo.rooms',(Resolve-Path $rooms).Path,$access)
                }
                $wpDir=Join-Path (Join-Path $PSScriptRoot '..\..\runtime') 'wallpapers'
                if (Test-Path -LiteralPath $wpDir) {
                    $core.SetVirtualHostNameToFolderMapping('echo.wallpapers',$wpDir,$access)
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
                                } elseif ($live2d.Kind -eq 'gpt-mesh') {
                                    $live2d.LoadingUrl=$live2d.Assets.GptCubismUrl
                                    $effTheme=if ((Get-Variable -Name theme -ErrorAction SilentlyContinue) -and $theme.Effective) { $theme.Effective.ThemeId } else { 'snowbound' }
                                    $initObj=[ordered]@{
                                        modelUrl='https://echo.model/'+$live2d.Assets.GptCubismUrl
                                        manifestUrl='https://echo.model/'+$live2d.Assets.GptCubismUrl
                                        config=(Get-StageConfig)
                                        theme=$effTheme
                                        wallpaperUrl=$live2d.WallpaperUrl
                                        initialState=(Get-Live2DStatePayload)
                                    } | ConvertTo-Json -Depth 6 -Compress
                                    [void]$s.ExecuteScriptAsync("window.echoStage && window.echoStage.init($initObj);")
                                } else {
                                    $live2d.LoadingUrl=$live2d.Assets.ModelRelativeUrl
                                    $effTheme=if ((Get-Variable -Name theme -ErrorAction SilentlyContinue) -and $theme.Effective) { $theme.Effective.ThemeId } else { 'warm' }
                                    $initObj=[ordered]@{
                                        modelUrl='https://echo.model/'+$live2d.Assets.ModelRelativeUrl
                                        config=(Get-StageConfig)
                                        theme=$effTheme
                                        wallpaperUrl=$live2d.WallpaperUrl
                                        initialState=(Get-Live2DStatePayload)
                                    } | ConvertTo-Json -Depth 6 -Compress
                                    [void]$s.ExecuteScriptAsync("window.echoStage && window.echoStage.init($initObj);")
                                }
                            }
                            'ready' {
                                if ($live2d.Enabled -and $live2d.Kind -eq 'cubism' -and $live2d.LoadingUrl -ne $live2d.Assets.ModelRelativeUrl) {
                                    # A selection changed between the WebView boot and first render.
                                    $live2d.Ready=$true
                                    [void](Select-EchoLive2DModel $live2d.Assets.ModelRelativeUrl -Transient)
                                    return
                                }
                                $live2d.Ready=$true
                                $live2d.Failed=$false
                                $live2d.StageError=''
                                Sync-Live2DState -Force
                                Update-Backdrop
                            }
                            'tap' {
                                $area=if ($msg.PSObject.Properties['area']) {[string]$msg.area} else {'body'}
                                Invoke-CompanionStageTap $area
                            }
                            'error' {
                                if ($live2d.Enabled -and $live2d.Kind -eq 'cubism' -and $live2d.LoadingUrl -ne $live2d.Assets.ModelRelativeUrl) {
                                    # The previous model failed during boot. Initialize a fresh stage for the current choice.
                                    $s.Reload()
                                    return
                                }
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

# The stages share the classifier. Pass only the active turn, never the history.
function Set-KurisuChatTurn([string]$UserText, [string]$Reply='', [switch]$Done) {
    if ($state.Persona.id -notin 'claude','kurisu','gpt') { return }
    if (!$Done -or !$live2d.ChatTurn -or $live2d.ChatTurn.done) { $live2d.ChatSequence++ }
    $live2d.Emotion=''
    $live2d.ChatTurn=@{
        id=$live2d.ChatSequence
        user=$UserText.Substring(0,[Math]::Min(600,$UserText.Length))
        reply=$Reply.Substring(0,[Math]::Min(600,$Reply.Length))
        done=[bool]$Done
    }
}

function Set-EchoLive2DEmotion([string]$Text, [string]$Mood=$state.Mood, [int]$HoldSeconds=7) {
    $hadTurn=$null -ne $live2d.ChatTurn
    $live2d.ChatTurn=$null
    $previous=Get-EchoActiveEmotion
    $live2d.Emotion=Get-EchoTextEmotion -Text $Text -Mood $Mood -PersonaId $state.Persona.id
    $live2d.EmotionUntil=(Get-Date).AddSeconds($HoldSeconds)
    if ($hadTurn -or $previous -ne (Get-EchoActiveEmotion)) { Sync-Live2DState }
}

function Set-EchoLive2DExpressionPin([string]$Name) {
    $allowed=@('','smile','happy','shy','surprised','sad','angry','focus','daily','proud','smirk','disdain','speechless','tsundere','puff','hurt','sleepy','serious','gentle','jealous')
    if ($Name -cnotin $allowed) { return }
    $live2d.EmotionPin=$Name
    Sync-Live2DState -Force
}

function Get-Live2DStatePayload {
    $pending=if ($book.Index -ge 0) { $book.Items[$book.Index].Pending } else { $null }
    $voiceSpeaking=(Get-Command Test-EchoVoiceSpeaking -ErrorAction SilentlyContinue) -and (Test-EchoVoiceSpeaking)
    $autoVoice=(Get-Command Test-EchoVoiceSpeaking -ErrorAction SilentlyContinue) -and $voice.Session.Config.TtsEnabled -and $voice.Session.Config.AutoSpeak
    $speaking=[bool](($pending -and $pending.Streaming -and !$autoVoice) -or $voiceSpeaking)
    if ($speaking -and !$voiceSpeaking) {
        if (!$live2d.ContainsKey('StreamSpeechStartedMs') -or !$live2d.StreamSpeechStartedMs) {
            $live2d.StreamSpeechStartedMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        }
    } else {
        $live2d.StreamSpeechStartedMs=[long]0
    }
    $mouthTrack=$null
    if ($voiceSpeaking -and (Get-Command Get-EchoMouthTrack -ErrorAction SilentlyContinue)) {
        $mouthTrack=Get-EchoMouthTrack $voice.Session
    } elseif ($speaking -and $state.Text) {
        $mouthTrack=[ordered]@{ text=$state.Text; startedMs=$live2d.StreamSpeechStartedMs }
    }
    $mode=if ((Get-Variable -Name planner -ErrorAction SilentlyContinue) -and $planner.Proactive) { $planner.Proactive.Mode } else { 'gentle' }
    $prof=Get-EchoPresenceProfile -Mode $mode -Mood $state.Mood -Speaking $speaking -ReducedMotion (!(Test-MotionAllowed))
    $lifeSummary=if (Get-Command Get-EchoLifeSummary -ErrorAction SilentlyContinue) { Get-EchoLifeSummary $state.Persona.id } else { $null }
    return [ordered]@{
        mode=$prof.Mode
        mood=$prof.Mood
        emotion=(Get-EchoActiveEmotion)
        emotionPinned=[bool]$live2d.EmotionPin
        chatTurn=if ($state.Persona.id -in 'claude','kurisu','gpt') { $live2d.ChatTurn } else { $null }
        speechPending=[bool]($autoVoice -and $voice.Session.Synthesizing)
        mouthTrack=$mouthTrack
        speaking=$prof.Speaking
        thinking=($null -ne $pending -and !$speaking)
        reducedMotion=$prof.ReducedMotion
        expression=$prof.Live2DExpression
        motion=$prof.Live2DMotionGroup
        motionSpeed=$prof.Live2DMotionSpeed
        stance=if ($state.Persona.id -eq 'gpt') { if ($live2d.GptFolded) {'folded'} else {'relaxed'} } elseif ($live2d.PreferFolded) {'folded'} else {'relaxed'}
        life=$lifeSummary
    }
}

function Sync-Live2DState([switch]$Force) {
    if (Get-Command Sync-EchoPetLive2DState -ErrorAction SilentlyContinue) { Sync-EchoPetLive2DState -Force:$Force }
    if (!$live2d.Control) { return }
    $petHidden=(Get-Variable -Name pet -ErrorAction SilentlyContinue) -and $pet.Active
    $visible=$live2d.Enabled -and $live2d.Ready -and !$live2d.Failed -and ($window.WindowState -ne 'Minimized') -and !$petHidden
    $live2d.Control.Visibility=if ($visible) {'Visible'} else {'Collapsed'}
    if (!$visible -or !$live2d.Control.CoreWebView2) { return }
    $json=(Get-Live2DStatePayload) | ConvertTo-Json -Depth 5 -Compress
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
    if ($state.Persona.id -ne 'claude' -or !$live2d.RigReady -or $TestUI) { return $false }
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
    if ($picked.RelativeUrl -in $live2d.BuiltInUrls -and
        ($TestUI -or $picked.RelativeUrl -notin @($live2d.OriginalUrl,$live2d.FoldedUrl))) { return $false }
    if (Get-Command Enable-ClaudeLiveStage -ErrorAction SilentlyContinue) { $claudeLive.Enabled=$false }
    if ($picked.RelativeUrl -in @($live2d.OriginalUrl,$live2d.FoldedUrl)) {
        $live2d.ClaudeUrl=$picked.RelativeUrl
        if ($live2d.FoldedUrl) { $live2d.PreferFolded=$picked.RelativeUrl -eq $live2d.FoldedUrl }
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
    $switching=($live2d.Kind -ne 'cubism' -or ($live2d.Failed -and !$live2d.Ready))
    $live2d.Kind='cubism'
    $live2d.Enabled=$true
    $live2d.Failed=$false
    $live2d.LastStateJson=''
    if (!$live2d.Initialized) {
        [void](Initialize-EchoLive2DHost)
    } elseif ($switching -and $live2d.Control) {
        $live2d.Ready=$false
        $stageUri=[uri](Get-Live2DStageUrl)
        if ($live2d.Control.Source -eq $stageUri) { $live2d.Control.Reload() }
        else { $live2d.Control.Source=$stageUri }
    } elseif ($live2d.Control -and $live2d.Control.CoreWebView2 -and $live2d.Ready) {
        $live2d.LoadingUrl=$picked.RelativeUrl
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

function Enable-GptMeshStage([bool]$Enable) {
    if (!$Enable) {
        if ($live2d.Kind -eq 'gpt-mesh') {
            $live2d.Enabled=$false
            Sync-Live2DState
            Update-Backdrop
        }
        return $false
    }
    if ($state.Persona.id -ne 'gpt' -or !$live2d.Assets.RigReadyGpt -or $TestUI) { return $false }
    if (Get-Command Enable-ClaudeLiveStage -ErrorAction SilentlyContinue) { $claudeLive.Enabled=$false }
    $switching=($live2d.Kind -eq 'claude-rig' -or ($live2d.Failed -and !$live2d.Ready))
    $live2d.Kind='gpt-mesh'
    $live2d.Enabled=$true
    $live2d.Failed=$false
    $live2d.LastStateJson=''
    if (!$live2d.Initialized) {
        [void](Initialize-EchoLive2DHost)
    } elseif ($switching -and $live2d.Control) {
        $live2d.Ready=$false
        $stageUri=[uri](Get-Live2DStageUrl)
        if ($live2d.Control.Source -eq $stageUri) { $live2d.Control.Reload() }
        else { $live2d.Control.Source=$stageUri }
    } elseif ($live2d.Control -and $live2d.Control.CoreWebView2 -and $live2d.Ready) {
        $live2d.LoadingUrl=$live2d.Assets.GptCubismUrl
        $url='https://echo.model/'+$live2d.Assets.GptCubismUrl
        $cfgJson=(Get-StageConfig) | ConvertTo-Json -Depth 5 -Compress
        $urlJson=ConvertTo-Json $url
        try { [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.loadModel($urlJson, $cfgJson);") } catch {}
    }
    Sync-Live2DState -Force
    Update-Backdrop
    return $true
}

# Forward pointer positions to Claude, Kurisu, and GPT Dragon renderers.
$window.Add_MouseMove({
    param($s,$e)
    if (!$live2d.Enabled -or !$live2d.Ready -or ($live2d.Kind -notin 'claude-rig','gpt-mesh' -and !(Test-ClaudeCubism)) -or !$live2d.Control -or !$live2d.Control.CoreWebView2) { return }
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

function Switch-EchoPersonaLive2D {
    if ($live2d.ActivePersona -eq $state.Persona.id) { return }
    $live2d.ChatTurn=$null
    $startup=!$live2d.ActivePersona
    $live2d.EmotionPin=''
    $custom=$live2d.Enabled -and $live2d.Kind -eq 'cubism' -and $live2d.Assets.ModelRelativeUrl -notin $live2d.BuiltInUrls
    Sync-ActiveLive2DBundle
    if ($state.Persona.id -ne 'claude') { $claudeLive.Enabled=$false }
    if ($custom) { return }

    if (!$TestUI -and $state.Persona.id -eq 'gpt' -and $live2d.Assets.RigReadyGpt) {
        if ($startup -or !$live2d.Enabled) {
            $live2d.ShowFull=$false
            $live2d.ShowMedium=$true
        }
        [void](Enable-GptMeshStage $true)
        return
    }

    if (!$TestUI -and $live2d.CubismClaude) {
        if ($startup -or !$live2d.Enabled) {
            $live2d.ShowFull=!($live2d.PortraitRig -or $live2d.OriginalRig)
            $live2d.ShowMedium=$live2d.ArmRig
        }
        [void](Select-EchoLive2DModel $live2d.ClaudeUrl -Transient)
        return
    }

    $live2d.Enabled=$false
    Sync-Live2DState
    if ($TestUI -or $state.Persona.id -ne 'claude') { return }
    if (Enable-ClaudeWebGLRig $true) { return }
    if ($claudeLive.Assets.Ready -and (Enable-ClaudeLiveStage $true)) { return }
    if ($startup -and $live2d.Assets.Ready -and $live2d.Assets.ModelRelativeUrl -notin $live2d.BuiltInUrls) {
        [void](Select-EchoLive2DModel $live2d.Assets.ModelRelativeUrl -Transient)
    }
}
Switch-EchoPersonaLive2D

$window.Add_Closed({
    if ($live2d.Control) {
        try { $live2d.Control.Dispose() } catch {}
        $live2d.Control=$null
    }
    if ($live2d.ContainsKey('UserDataDir') -and $live2d.UserDataDir -and (Test-Path -LiteralPath $live2d.UserDataDir)) {
        try { Remove-Item -LiteralPath $live2d.UserDataDir -Recurse -Force -ErrorAction SilentlyContinue } catch {}
    }
})
