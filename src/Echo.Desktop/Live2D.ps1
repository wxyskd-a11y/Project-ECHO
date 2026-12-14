# Optional WebView2-hosted Live2D stage bridge. Falls back cleanly to native WPF stage when unavailable.
$live2d=@{
    Assets=Find-EchoLive2DAssets (Join-Path $PSScriptRoot '..\..\runtime')
    Control=$null
    Initialized=$false
    Enabled=$false
    Ready=$false
    Failed=$false
    Host=$null
    LastStateJson=''
}

function Initialize-EchoLive2DHost {
    if ($TestUI -or $live2d.Initialized -or $live2d.Failed -or !$live2d.Assets.Ready) { return $false }
    $live2d.Initialized=$true
    try {
        Add-Type -AssemblyName System.Drawing
        if ($live2d.Assets.LoaderDll) {
            # Ensure native WebView2Loader.dll directory is searchable for P/Invoke.
            $loaderDir=[IO.Path]::GetDirectoryName($live2d.Assets.LoaderDll)
            if ($env:PATH -notlike "*$loaderDir*") { $env:PATH="$loaderDir;$env:PATH" }
        }
        Add-Type -Path $live2d.Assets.CoreDll
        Add-Type -Path $live2d.Assets.WpfDll

        $wv=[Microsoft.Web.WebView2.Wpf.WebView2]::new()
        $wv.DefaultBackgroundColor=[System.Drawing.Color]::Transparent
        $wv.HorizontalAlignment='Stretch'
        $wv.VerticalAlignment='Stretch'
        $wv.Visibility='Collapsed'

        $userData=Join-Path $env:LOCALAPPDATA 'EchoDesktop\webview2'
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
                $core.SetVirtualHostNameToFolderMapping('echo.vendor',$live2d.Assets.VendorDir,$access)
                $core.SetVirtualHostNameToFolderMapping('echo.model',$live2d.Assets.ModelDir,$access)

                $core.Add_WebMessageReceived({
                    param($s,$msgArgs)
                    try {
                        $raw=$msgArgs.TryGetWebMessageAsString()
                        $msg=$raw | ConvertFrom-Json -ErrorAction Stop
                        switch ($msg.type) {
                            'boot' {
                                $initObj=[ordered]@{
                                    modelUrl='https://echo.model/'+$live2d.Assets.ModelRelativeUrl
                                    config=$live2d.Assets.Config
                                    initialState=(Get-Live2DStatePayload)
                                } | ConvertTo-Json -Depth 6 -Compress
                                [void]$s.ExecuteScriptAsync("window.echoStage && window.echoStage.init($initObj);")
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
                                $live2d.Failed=$true
                                $live2d.Enabled=$false
                                Update-Backdrop
                            }
                        }
                    } catch {}
                })
                $sender.Source=[uri]'https://echo.stage/stage.html'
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

function Get-Live2DStatePayload {
    $speaking=$false
    if (Get-Variable -Name book -ErrorAction SilentlyContinue) {
        foreach ($s in $book.Items) {
            if ($s.Pending -and $s.Pending.Streaming) { $speaking=$true; break }
        }
    }
    $mode=if ((Get-Variable -Name planner -ErrorAction SilentlyContinue) -and $planner.Proactive) { $planner.Proactive.Mode } else { 'gentle' }
    $prof=Get-EchoPresenceProfile -Mode $mode -Mood $state.Mood -Speaking $speaking -ReducedMotion (!(Test-MotionAllowed))
    return [ordered]@{
        mode=$prof.Mode
        mood=$prof.Mood
        speaking=$prof.Speaking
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
    try { [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.setState($json);") } catch {}
}

function Select-EchoLive2DModel([string]$ModelName) {
    if (!$live2d.Assets.Ready) { return $false }
    $picked=$null
    foreach ($m in $live2d.Assets.Models) {
        if ($m.Name -ieq $ModelName) { $picked=$m; break }
    }
    if (!$picked) { return $false }
    $live2d.Assets.ModelName=$picked.Name
    $live2d.Assets.ModelRelativeUrl=$picked.RelativeUrl
    $live2d.Assets.ModelFile=$picked.FullName
    $live2d.Assets.Config.Model=$picked.Name
    if (!$TestUI -and $live2d.Assets.ConfigPath) {
        try {
            $json=$live2d.Assets.Config | ConvertTo-Json -Depth 5
            [IO.File]::WriteAllText($live2d.Assets.ConfigPath,$json,[Text.UTF8Encoding]::new($false))
        } catch {}
    }
    $live2d.Enabled=$true
    $live2d.Failed=$false
    if ($live2d.Control -and $live2d.Control.CoreWebView2 -and $live2d.Ready) {
        $url='https://echo.model/'+$picked.RelativeUrl
        $cfgJson=$live2d.Assets.Config | ConvertTo-Json -Depth 5 -Compress
        $urlJson=ConvertTo-Json $url
        try { [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.loadModel($urlJson, $cfgJson);") } catch {}
    } elseif (!$live2d.Initialized) {
        [void](Initialize-EchoLive2DHost)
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
    $live2d.Enabled=$true
    if (!$live2d.Initialized) { [void](Initialize-EchoLive2DHost) }
    Sync-Live2DState -Force
    Update-Backdrop
    return $true
}

if (!$TestUI -and $live2d.Assets.Ready -and !((Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and $claudeLive.Enabled)) {
    $live2d.Enabled=$true
    [void](Initialize-EchoLive2DHost)
}

$window.Add_Closed({
    if ($live2d.Control) {
        try { $live2d.Control.Dispose() } catch {}
        $live2d.Control=$null
    }
})
