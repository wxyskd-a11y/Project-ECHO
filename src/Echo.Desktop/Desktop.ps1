param([switch]$TestUI,[string]$Preview,[switch]$ReducedMotion,[string]$PreviewPersona,[ValidateSet('folded','relaxed')][string]$PreviewStance='folded',[Alias('Pet')][switch]$PetMode)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName PresentationFramework
. "$PSScriptRoot\..\Echo.Persona\Persona.ps1"
. "$PSScriptRoot\..\Echo.Core\Workflow.ps1"
. "$PSScriptRoot\..\Echo.Core\Subtitles.ps1"
$preferencePath=Join-Path $env:LOCALAPPDATA 'EchoDesktop\persona.txt'
$preferred=if ($TestUI) { '' } elseif ($PreviewPersona) { $PreviewPersona } else { Read-EchoPreference $preferencePath }
$state=New-Companion -Personas @(Get-EchoPersonas) -PreferredId $preferred
$window=[Windows.Markup.XamlReader]::Parse((Get-Content "$PSScriptRoot\Window.xaml" -Raw -Encoding UTF8))
$area=[Windows.SystemParameters]::WorkArea
$window.Left=[Math]::Max($area.Left,$area.Right-$window.Width-18)
$window.Top=[Math]::Max($area.Top,$area.Bottom-$window.Height-18)
$inputBox=$window.FindName('MessageBox')
$portraits=@{}
$ui=@{Minutes=25; Total=0; Large=$false; Paused=$null; Running=$false; LastRole=''; Signals=0; EmotionTick=0}
function Test-MotionAllowed {return !$ReducedMotion -and [Windows.SystemParameters]::ClientAreaAnimation}
. "$PSScriptRoot\Backdrop.ps1"
. "$PSScriptRoot\Lounge.ps1"
. "$PSScriptRoot\Theme.ps1"
. "$PSScriptRoot\LifeBridge.ps1"
. "$PSScriptRoot\..\Echo.Core\ChatApi.ps1"
. "$PSScriptRoot\..\Echo.Core\Planner.ps1"
. "$PSScriptRoot\..\Echo.Core\Proactive.ps1"
. "$PSScriptRoot\..\Echo.Core\Presence.ps1"
. "$PSScriptRoot\..\Echo.Core\DesktopPet.ps1"
. "$PSScriptRoot\..\Echo.Memory\Memory.ps1"
. "$PSScriptRoot\..\Echo.Bridge\AstrBotBridge.ps1"
. "$PSScriptRoot\..\Echo.Voice\Voice.ps1"
. "$PSScriptRoot\ModelSettings.ps1"
. "$PSScriptRoot\ModelReplies.ps1"
. "$PSScriptRoot\Planner.ps1"
. "$PSScriptRoot\Memory.ps1"
. "$PSScriptRoot\Bridge.ps1"
. "$PSScriptRoot\ClaudeStage.ps1"
. "$PSScriptRoot\Live2D.ps1"
. "$PSScriptRoot\Voice.ps1"
$window.Add_Closed({
    if (Get-Command Close-EchoLifeBridge -ErrorAction SilentlyContinue) { Close-EchoLifeBridge }
    if (Get-Command Close-EchoPetRuntime -ErrorAction SilentlyContinue) { Close-EchoPetRuntime }
    Close-EchoVoiceRuntime
})
. "$PSScriptRoot\Presence.ps1"
. "$PSScriptRoot\DesktopPet.ps1"

function Update-Clock {
    $window.FindName('Clock').Text=(Get-Date).ToString('HH:mm')
    if ($state.Deadline) {
        $left=if ($null -ne $ui.Paused) {$ui.Paused} else {($state.Deadline-(Get-Date)).TotalSeconds}
        $s=[Math]::Max(0.0,[Math]::Ceiling($left))
        $window.FindName('Status').Text='{0:00}:{1:00}' -f [Math]::Floor($s/60),($s%60)
        $window.FindName('Progress').Width=244*[Math]::Max(0.0,[Math]::Min(1.0,1-$left/[Math]::Max(1.0,$ui.Total)))
    } else {
        $window.FindName('Status').Text=('{0:00}:00' -f $ui.Minutes)
        $window.FindName('Progress').Width=0
    }
    (Get-DeskPart Time).Text=$window.FindName('Status').Text
    if (Get-Command Sync-EchoPetBubble -ErrorAction SilentlyContinue) { Sync-EchoPetBubble }
}

function Set-DisplaySize([bool]$Large) {
    $right=$window.Left+$window.Width
    $bottom=$window.Top+$window.Height
    $ui.Large=$Large
    $scale=if($Large){[Math]::Min(1.5,[Math]::Min($area.Width/684,$area.Height/488))}else{1.0}
    $window.Width=684*$scale
    $window.Height=488*$scale
    if (!$TestUI) { $window.Left=[Math]::Max($area.Left,$right-$window.Width) }
    $window.Top=[Math]::Max($area.Top,$bottom-$window.Height)
    $window.FindName('Compact').ToolTip=if($Large){'恢复大小'}else{'放大窗口'}
}
function Show-Signal([bool]$Active) {
    $ui.Signals++
    $edge=if ($book.Open) {Get-DeskPart Halo} else {$window.FindName('Signal')}
    $edge.BeginAnimation([Windows.UIElement]::OpacityProperty,$null)
    $edge.Opacity=if ($book.Open) {if ($Active) {0.85} else {0.48}} elseif ($Active) {0.44} else {0.0}
    if (!(Test-MotionAllowed)) {return}
    $flash=[Windows.Media.Animation.DoubleAnimation]::new()
    $flash.From=if ($book.Open -and $Active) {0.1} else {1.0}
    $flash.To=$edge.Opacity
    $flash.Duration=[TimeSpan]::FromMilliseconds(620)
    $flash.FillBehavior='Stop'
    $edge.BeginAnimation([Windows.UIElement]::OpacityProperty,$flash)
}
function Set-EchoStationReply([string]$Text) {
    $sub=Resolve-EchoSubtitle $Text
    $window.FindName('Reply').Text=$sub.Main
    $zhBlock=$window.FindName('ReplyZh')
    if ($zhBlock) {
        $zhBlock.Text=$sub.Zh
        $zhBlock.Visibility=if ($sub.Zh) {'Visible'} else {'Collapsed'}
    }
}
function Update-CompanionView([string]$ChatInput='') {
    $p=$state.Persona
    $isPortrait=$p.view -eq 'portrait'
    $window.Title="PROJECT ECHO / $($p.name) 信号站"
    $window.FindName('Station').Text="$($p.name) 信号站"
    $window.FindName('RoleName').Text=$p.name
    $window.FindName('SwitchRole').Visibility=if ($state.Personas.Count -gt 1) {'Visible'} else {'Collapsed'}
    if ($ui.LastRole -ne $p.id) {
        $prevRole=$ui.LastRole
        if ($prevRole) {
            if (Get-Command Notify-EchoLifeSwitch -ErrorAction SilentlyContinue) { Notify-EchoLifeSwitch $prevRole $p.id }
            if (Get-Command Sync-EchoVoicePersona -ErrorAction SilentlyContinue) { Sync-EchoVoicePersona $p.id }
            $memory.ConfirmClear=$false
            Reset-MemoryForm
            (Get-DeskPart MemorySearch).Clear()
        } elseif (Get-Command Sync-EchoVoicePersona -ErrorAction SilentlyContinue) {
            Sync-EchoVoicePersona $p.id
        }
        $ui.LastRole=$p.id
        if (Get-Command Switch-EchoPersonaLive2D -ErrorAction SilentlyContinue) { Switch-EchoPersonaLive2D }
        if (Get-Command Apply-EchoDesktopTheme -ErrorAction SilentlyContinue) { Apply-EchoDesktopTheme }
        Update-Backdrop
        if (Get-Command Render-EchoMemoryShelf -ErrorAction SilentlyContinue) { Render-EchoMemoryShelf }
    }
    if ($isPortrait) {
        if (!$portraits.ContainsKey($p.id)) {
            $bitmap=[Windows.Media.Imaging.BitmapImage]::new()
            $bitmap.BeginInit()
            $bitmap.CacheOption='OnLoad'
            $bitmap.DecodePixelHeight=750
            $bitmap.UriSource=[uri]$p.ImagePath
            $bitmap.EndInit()
            $bitmap.Freeze()
            $portraits[$p.id]=$bitmap
        }
        if ($p.id -eq 'claude' -and (Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and $claudeLive.Enabled) {
            Sync-ClaudeLiveFrame -Force
        } else {
            $window.FindName('PortraitImage').Source=$portraits[$p.id]
        }
    }
    if ($ChatInput -and $p.id -in 'claude','kurisu','gpt') {
        Set-KurisuChatTurn $ChatInput $state.Text -Done
        Sync-Live2DState
    } else { Set-EchoLive2DEmotion $state.Text }
    Set-EchoStationReply $state.Text
    $window.FindName('PersonaNumber').Text='PERSONA / {0:00}' -f ([array]::IndexOf($state.Personas,$p)+1)
    $window.FindName('Hint').Text="给 $($p.name) 发送消息…"
    $active=$null -ne $state.Deadline
    $window.FindName('Dialogue').ScrollToTop()
    if (!$active) {$ui.Paused=$null}
    $paused=$null -ne $ui.Paused
    $window.FindName('Badge').Tag=if($paused){'paused'}elseif($active){'running'}else{'idle'}
    $window.FindName('Mode').Text=if($paused){'已暂停'}elseif($active){'专注中'}else{'待机'}
    $window.FindName('FocusLabel').Text=if($active){'剩余时间'}else{'专注计时'}
    $window.FindName('PauseBtn').Content=if($paused){'恢复计时'}else{'暂停计时'}
    $window.FindName('FocusBtn').Visibility=if($active){'Collapsed'}else{'Visible'}
    $window.FindName('Duration').Visibility=$window.FindName('FocusBtn').Visibility
    $window.FindName('ActiveActions').Visibility=if($active){'Visible'}else{'Collapsed'}
    if ($active -ne $ui.Running) {
        $ui.Running=$active
        Show-Signal $active
    }
    Update-Clock
    Sync-Lounge
    Sync-ModelStatus
    if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence }
    if (Get-Command Sync-EchoPetView -ErrorAction SilentlyContinue) { Sync-EchoPetView $state.Text }
    if ($state.Notify) {Add-ConversationTurn $state.Text $false}
    if ($state.Notify -and !$TestUI) {
        $window.WindowState='Normal'
        [System.Media.SystemSounds]::Asterisk.Play()
    }
}
function Submit-Message([string]$Text) {
    $api.Blocked=$false
    if (!$Text.Trim()) {return}
    Touch-EchoUserActivity $planner.Proactive
    if ($Text.Trim() -match '^(?:桌宠|桌宠模式|上桌面|桌面模式)$' -and (Get-Command Set-EchoPetMode -ErrorAction SilentlyContinue)) {
        Set-EchoPetMode $true
        return
    }
    if ($Text.Trim() -match '^(?:返回电台|回到电台|退出桌宠)$' -and (Get-Command Set-EchoPetMode -ErrorAction SilentlyContinue)) {
        Set-EchoPetMode $false
        return
    }
    if (Try-HandleVoiceMessage $Text) { return }
    Interrupt-EchoVoice
    if (Try-HandlePlanMessage $Text) { return }
    if (Try-HandleMemoryMessage $Text) { return }
    if (Try-HandleBridgeMessage $Text) { return }
    $previous=$state.Persona.id
    $before=$state.Deadline
    Invoke-CompanionEvent $state message $Text -UseModel:$api.Profile.Enabled
    if ($state.RemoteRequested) {
        Start-ModelReply $Text
        return
    }
    if (!$before -and $state.Deadline) {
        $ui.Total=[Math]::Round(($state.Deadline-(Get-Date)).TotalSeconds)
        if (Get-Command Notify-EchoLifeFocusStarted -ErrorAction SilentlyContinue) {
            Notify-EchoLifeFocusStarted $state.Persona.id ([int][Math]::Max(1,[Math]::Round($ui.Total / 60.0)))
        }
    }
    if ($before -and !$state.Deadline) {
        $planner.Store.ActivePlanId=''
        Render-EchoPlanShelf
        if (Get-Command Notify-EchoLifeFocusEnded -ErrorAction SilentlyContinue) {
            Notify-EchoLifeFocusEnded $(if ($state.Mood -eq 'happy') {'FocusCompleted'} else {'FocusCancelled'})
        }
    }
    if ($previous -eq $state.Persona.id -and (Get-Command Notify-EchoLifeMessage -ErrorAction SilentlyContinue)) {
        Notify-EchoLifeMessage $state.Persona.id
    }
    if ($previous -ne $state.Persona.id -and $state.Deadline -and $null -ne $ui.Paused) {
        $state.Text="我是$($state.Persona.name)，专注计时仍在暂停中。"
    }
    if (!$TestUI -and !$PreviewPersona -and $previous -ne $state.Persona.id) {
        if (!(Save-EchoPreference $preferencePath $state.Persona.id)) {
            $state.Text='已切换，本次未能保存角色偏好。'
        }
    }
    if ($previous -eq $state.Persona.id) { Update-CompanionView -ChatInput $Text }
    else { Update-CompanionView }
    Add-ConversationTurn $Text $true
    Add-ConversationTurn $state.Text $false
    Speak-EchoReply $state.Text
}

$window.FindName('Compact').Add_Click({Set-DisplaySize (!$ui.Large)})
$window.FindName('Less').Add_Click({$ui.Minutes=[Math]::Max(5,$ui.Minutes-5); Update-Clock})
$window.FindName('More').Add_Click({$ui.Minutes=[Math]::Min(180,$ui.Minutes+5); Update-Clock})
$inputBox.Add_TextChanged({
    $window.FindName('Hint').Visibility=if($inputBox.Text.Length){'Collapsed'}else{'Visible'}
})
function Toggle-FocusPause {
    if (!$state.Deadline) { return }
    $now=Get-Date
    if ($null -eq $ui.Paused) {
        $ui.Paused=($state.Deadline-$now).TotalSeconds
        if ($ui.Paused -le 0) {
            Invoke-CompanionEvent $state tick -Now $now
        } else { $state.Text='计时已暂停。准备好了就按「恢复计时」。' }
    } else {
        $state.Deadline=$now.AddSeconds($ui.Paused)
        $ui.Paused=$null
        $state.Text='继续刚才的专注。'
    }
    Update-CompanionView
    if (!$state.Notify) {Add-ConversationTurn $state.Text $false}
}
$window.FindName('PauseBtn').Add_Click({Toggle-FocusPause})
$window.FindName('SwitchRole').Add_Click({Submit-Message '切换角色'})
$window.FindName('Send').Add_Click({Submit-Message $inputBox.Text; if (!$api.Blocked) {$inputBox.Clear()}})
$window.FindName('Handle').Add_MouseLeftButtonDown({$window.DragMove()})
$window.FindName('FocusBtn').Add_Click({Submit-Message "专注 $($ui.Minutes)"})
$window.FindName('CancelBtn').Add_Click({Submit-Message '取消'})
$window.FindName('HelpBtn').Add_Click({Submit-Message '帮助'})
$window.FindName('Minimize').Add_Click({$window.WindowState='Minimized'})
$window.FindName('CloseApp').Add_Click({$window.Close()})
if (Get-Command Initialize-EchoLifeBridge -ErrorAction SilentlyContinue) { Initialize-EchoLifeBridge }
Invoke-CompanionEvent $state start
Update-CompanionView
if (Get-Command Apply-EchoDesktopTheme -ErrorAction SilentlyContinue) { Apply-EchoDesktopTheme -Force }
Set-Lounge $true

# Independent launches (station and pet) share only the selected persona.
# Do not submit a second message, save the preference back or replay speech.
function Sync-EchoSelectedPersona {
    if ($TestUI -or $PreviewPersona) { return }
    $id=Read-EchoPreference $preferencePath
    if (!$id -or $id -eq $state.Persona.id) { return }
    $target=$state.Personas | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if (!$target) { return }
    Interrupt-EchoVoice
    $state.Persona=$target
    $state.Text=if (!$state.Deadline) { $target.greeting }
        elseif ($null -ne $ui.Paused) { '专注计时仍在暂停中。' }
        else { '专注计时还在继续。' }
    $state.Notify=$false
    Update-CompanionView
}

$timer=[Windows.Threading.DispatcherTimer]::new()
$timer.Interval=[TimeSpan]::FromMilliseconds(250)
$timer.Add_Tick({
    Sync-EchoSelectedPersona
    Receive-ModelReplies
    if (Get-Command Step-EchoVoiceTick -ErrorAction SilentlyContinue) { Step-EchoVoiceTick }
    $ui.EmotionTick=($ui.EmotionTick+1)%4
    if (!$ui.EmotionTick -and !$live2d.EmotionPin -and $live2d.Emotion -and (Get-Date) -ge $live2d.EmotionUntil) {
        $live2d.Emotion=''
        Sync-Live2DState
    }
    if ($null -eq $ui.Paused) {
        Invoke-CompanionEvent $state tick
        if ($state.Notify) {
            Complete-ActivePlanIfAny
            Update-CompanionView
            if (Get-Command Speak-EchoReply -ErrorAction SilentlyContinue) { Speak-EchoReply $state.Text }
        }
    }
    Step-EchoProactiveTick
    if (Get-Command Step-EchoBridgeTick -ErrorAction SilentlyContinue) { Step-EchoBridgeTick }
    if (Get-Command Step-ClaudeLiveAnimation -ErrorAction SilentlyContinue) { Step-ClaudeLiveAnimation }
    Update-Clock
})
if ($TestUI) {
    . "$PSScriptRoot\..\..\tests\Desktop.ps1"
    return
}
$appFrame=[Windows.Threading.DispatcherFrame]::new()
$window.Add_Closed({ $appFrame.Continue=$false })
$timer.Start()
if (!$TestUI -and (Get-Command Start-EchoVoiceWarmup -ErrorAction SilentlyContinue)) {
    $warmTimer=[Windows.Threading.DispatcherTimer]::new()
    $warmTimer.Interval=[TimeSpan]::FromMilliseconds(1200)
    $warmTimer.Add_Tick({
        $this.Stop()
        $null=Start-EchoVoiceWarmup $voice.Session $state.Persona.id
    })
    $warmTimer.Start()
}
if ($PetMode) {
    # Defer entering Pet Mode until PushFrame installs WPF's STA DispatcherSynchronizationContext
    # so async CoreWebView2CompositionController continuations stay on the UI thread.
    [void][Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke(
        [Windows.Threading.DispatcherPriority]::Loaded,
        [action]{ Set-EchoPetMode $true })
} else {
    $window.Show()
}
try { [void][Windows.Threading.Dispatcher]::PushFrame($appFrame) } finally { $timer.Stop() }
