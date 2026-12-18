# Keep the desktop controller separate from the speech backend.
$voice=@{
    Path=Join-Path $env:LOCALAPPDATA 'EchoDesktop\voice.json'
    UpdatingUi=$false
    Hold=$null
    Snapshot=$null
    Checks=@{
        VoiceTtsEnabled='TtsEnabled'
        VoiceAutoSpeak='AutoSpeak'
        VoiceMicEnabled='MicEnabled'
        VoicePttAutoSend='PushToTalkAutoSend'
    }
}
if ($TestUI) {
    $voice.Session=New-EchoVoiceSession -Config (New-EchoVoiceConfig) -Backend 'mock'
    $voice.Names=@('模拟中文','模拟英文')
} else {
    $voice.Session=New-EchoVoiceSession -Config (Read-EchoVoiceConfig $voice.Path) -Backend 'system'
    $voice.Names=@(Get-EchoInstalledVoices | ForEach-Object { $_.Name })
}
$voice.DefaultTip=(Get-DeskPart VoicePtt).ToolTip
$selector=Get-DeskPart VoiceSelect
[void]$selector.Items.Add($(if ($voice.Names.Count) { '系统自动选择' } else { '未找到本机语音' }))
foreach ($name in $voice.Names) { [void]$selector.Items.Add($name) }
$selector.IsEnabled=$voice.Names.Count -gt 0

function Test-EchoVoiceSpeaking { return $voice.Session.Speaking }
function Test-EchoVoiceListening { return $voice.Session.Listening }

function Set-EchoVoiceFeedback([string]$Text) {
    (Get-DeskPart VoiceFeedback).Text=$Text
    (Get-DeskPart VoiceFeedback).Visibility=if ($Text) {'Visible'} else {'Collapsed'}
}

function Save-EchoVoiceSettings {
    if ($TestUI) { return }
    try { Write-EchoVoiceConfig $voice.Path $voice.Session.Config }
    catch { Set-EchoVoiceFeedback '无法保存语音设置，本次更改仅在当前会话生效。' }
}

function Sync-EchoVoiceUi {
    $s=$voice.Session
    $cfg=$s.Config
    $voice.Snapshot=Get-EchoVoiceStatus $s
    $label='语音'
    $color='#7D6C5A'
    $status='已关闭'
    if ($s.Listening) {
        $color='#FF8866'
        $label=$status='聆听中'
    } elseif ($s.Speaking) {
        $color='#E9A466'
        $label=$status='朗读中'
    } elseif ($cfg.TtsEnabled -or $cfg.MicEnabled) {
        $color='#BE9572'
        $status=if ($cfg.MicEnabled) {'麦克风待命'} else {'合成已启用'}
    }
    (Get-DeskPart VoiceToggleText).Text=$label
    (Get-DeskPart VoiceDot).Fill=[Windows.Media.BrushConverter]::new().ConvertFromString($color)
    (Get-DeskPart VoiceHeaderStatus).Text=$status
    (Get-DeskPart VoiceStopBar).Visibility=if ($s.Speaking) {'Visible'} else {'Collapsed'}
    (Get-DeskPart VoiceStopBtn).IsEnabled=$s.Speaking
    $ptt=Get-DeskPart VoicePtt
    $ptt.Background=if ($s.Listening) {(Get-DeskPart VoiceDot).Fill} else {[Windows.Media.Brushes]::Transparent}
    $ptt.Foreground=if ($s.Listening) {[Windows.Media.Brushes]::Black} else {$lounge.Resources['Paper']}
    $ptt.ToolTip=if ($s.Listening) {'再次点击结束，Esc 取消'} elseif ($cfg.MicEnabled) {'按住说话，或点击开始和结束'} else {$voice.DefaultTip}
    (Get-DeskPart VoiceDrawerPtt).Content=if ($s.Listening) {'结束按键说话'} else {'开始按键说话'}
    $vis=if ($s.Listening) {'Visible'} else {'Collapsed'}
    (Get-DeskPart VoiceCancelPttBtn).Visibility=$vis
    foreach ($key in 'VoicePartialText','VoiceLiveBar') {
        (Get-DeskPart $key).Visibility=$vis
        (Get-DeskPart $key).Text=if ($s.Listening) { "正在聆听（Esc 取消）  $($s.PartialTranscript)" } else {''}
    }
    if (!$s.Listening -and $voice.Hold) {
        $voice.Hold=$null
        $ptt.ReleaseMouseCapture()
    }
}

function Sync-EchoVoiceActivity {
    Sync-EchoVoiceUi
    if (Get-Command Sync-Live2DState -ErrorAction SilentlyContinue) { Sync-Live2DState }
}

function Render-EchoVoiceShelf {
    $cfg=$voice.Session.Config
    $voice.UpdatingUi=$true
    try {
        foreach ($key in $voice.Checks.Keys) {
            (Get-DeskPart $key).IsChecked=$cfg.($voice.Checks[$key])
        }
        (Get-DeskPart VoiceSelect).SelectedIndex=1+[array]::IndexOf($voice.Names,$cfg.VoiceName)
        (Get-DeskPart VoiceRateValue).Text=$cfg.Rate.ToString('+0;-0;0')
        (Get-DeskPart VoiceVolumeValue).Text="$($cfg.Volume)%"
        Sync-EchoVoiceUi
    } finally { $voice.UpdatingUi=$false }
}

function Open-EchoVoiceShelf {
    foreach ($key in 'Shelf','PlanShelf','MemoryShelf','BridgeShelf') {
        (Get-DeskPart $key).Visibility='Collapsed'
    }
    Render-EchoVoiceShelf
    (Get-DeskPart VoiceShelf).Visibility='Visible'
}
function Close-EchoVoiceShelf { (Get-DeskPart VoiceShelf).Visibility='Collapsed' }

function Speak-EchoReply([string]$Text,[switch]$Manual) {
    $cfg=$voice.Session.Config
    if (!$Manual -and !($cfg.TtsEnabled -and $cfg.AutoSpeak)) { return }
    if (Test-EchoVoiceListening) {
        if (!$Manual) { return }
        Abort-EchoVoicePushToTalk
    }
    $result=Start-EchoSpeech $voice.Session $Text -Force:$Manual
    Sync-EchoVoiceActivity
    if (!$result.OK) {
        Open-EchoVoiceShelf
        if ($result.Reason -eq 'empty') { Set-EchoVoiceFeedback '没有可朗读的内容。' }
        else { Set-EchoVoiceFeedback $voice.Session.LastError }
    } else { Set-EchoVoiceFeedback '' }
}

function Invoke-EchoTurnSpeech([string]$Text) {
    if ((Test-EchoVoiceSpeaking) -and $voice.Session.CurrentText -ceq (Format-EchoSpeechText $Text)) {
        Interrupt-EchoVoice
    } else { Speak-EchoReply $Text -Manual }
}

function Interrupt-EchoVoice([switch]$StopListening) {
    if (Test-EchoVoiceSpeaking) { $null=Stop-EchoSpeech $voice.Session }
    if ($StopListening -and (Test-EchoVoiceListening)) { $null=Cancel-EchoPushToTalk $voice.Session }
    Sync-EchoVoiceActivity
}

function Begin-EchoVoicePushToTalk {
    $res=Start-EchoPushToTalk $voice.Session
    Sync-EchoVoiceActivity
    if (!$res.OK) {
        Open-EchoVoiceShelf
        Set-EchoVoiceFeedback $res.Text
    } else { Set-EchoVoiceFeedback '' }
}

function Complete-EchoVoicePushToTalk {
    if (!(Test-EchoVoiceListening)) { return }
    $res=Stop-EchoPushToTalk $voice.Session
    Sync-EchoVoiceActivity
    if (!$res.Transcript) { Set-EchoVoiceFeedback '没有听清，请再试一次。'; return }
    if ($voice.Session.Config.PushToTalkAutoSend) {
        Submit-Message $res.Transcript
    } else {
        Close-EchoVoiceShelf
        $draft.Text=$res.Transcript
        $draft.CaretIndex=$draft.Text.Length
        [void]$draft.Focus()
    }
}

function Abort-EchoVoicePushToTalk {
    $null=Cancel-EchoPushToTalk $voice.Session
    Sync-EchoVoiceActivity
}

function Toggle-EchoVoicePushToTalk {
    if (Test-EchoVoiceListening) { Complete-EchoVoicePushToTalk }
    else { Begin-EchoVoicePushToTalk }
}

function Try-HandleVoiceMessage([string]$Text) {
    $turns=$book.Items[$book.Index].Turns
    $lastReply=''
    for ($i=$turns.Count-1; $i -ge 0; $i--) {
        if (!$turns[$i].Mine) { $lastReply=$turns[$i].Text; break }
    }
    $result=Invoke-EchoVoiceCommand $voice.Session $Text $lastReply
    if (!$result) { return $false }
    if ($result.Action -eq 'speak' -and (Test-EchoVoiceListening)) { Abort-EchoVoicePushToTalk }
    if ($result.Changed) { Save-EchoVoiceSettings; Render-EchoVoiceShelf }
    $state.Text=$result.Text
    $state.Notify=$false
    Update-CompanionView
    Add-ConversationTurn $Text $true
    Add-ConversationTurn $state.Text $false '语音'
    Sync-EchoVoiceActivity
    return $true
}

function Step-EchoVoiceTick {
    $old=$voice.Snapshot
    $new=Sync-EchoVoiceState $voice.Session
    if ($old.Speaking -ne $new.Speaking -or $old.Listening -ne $new.Listening -or
        $old.PartialTranscript -cne $new.PartialTranscript -or $old.LastError -ne $new.LastError) {
        Sync-EchoVoiceActivity
        if ($new.LastError) { Set-EchoVoiceFeedback $new.LastError }
    }
}

function Close-EchoVoiceRuntime { Close-EchoVoiceSession $voice.Session }

(Get-DeskPart VoiceToggle).Add_Click({
    if ((Get-DeskPart VoiceShelf).IsVisible) { Close-EchoVoiceShelf } else { Open-EchoVoiceShelf }
})
(Get-DeskPart DismissVoice).Add_Click({ Close-EchoVoiceShelf })
(Get-DeskPart VoiceTestBtn).Add_Click({ Speak-EchoReply '你好，这里是暮色电台。' -Manual })
(Get-DeskPart VoiceStopBtn).Add_Click({ Interrupt-EchoVoice })
(Get-DeskPart VoiceStopBar).Add_Click({ Interrupt-EchoVoice })
(Get-DeskPart VoiceDrawerPtt).Add_Click({ Toggle-EchoVoicePushToTalk })
(Get-DeskPart VoiceCancelPttBtn).Add_Click({ Abort-EchoVoicePushToTalk })

# Consume both mouse events so ButtonBase cannot synthesize another Click.
(Get-DeskPart VoicePtt).Add_PreviewMouseLeftButtonDown({
    $_.Handled=$true
    if (Test-EchoVoiceListening) { Complete-EchoVoicePushToTalk; return }
    $watch=[Diagnostics.Stopwatch]::StartNew()
    Begin-EchoVoicePushToTalk
    if (Test-EchoVoiceListening) {
        if ($this.CaptureMouse()) { $voice.Hold=$watch } else { Abort-EchoVoicePushToTalk }
    }
})
(Get-DeskPart VoicePtt).Add_PreviewMouseLeftButtonUp({
    $_.Handled=$true
    if (!$voice.Hold) { return }
    $elapsed=$voice.Hold.ElapsedMilliseconds
    $voice.Hold=$null
    $this.ReleaseMouseCapture()
    if ($elapsed -gt 220) { Complete-EchoVoicePushToTalk }
})
(Get-DeskPart VoicePtt).Add_LostMouseCapture({ if ($voice.Hold) { Abort-EchoVoicePushToTalk } })
(Get-DeskPart VoicePtt).Add_Click({ Toggle-EchoVoicePushToTalk })

foreach ($key in $voice.Checks.Keys) {
    $onChange={
        if ($voice.UpdatingUi) { return }
        $field=$voice.Checks[$this.Name]
        $voice.Session.Config.$field=[bool]$this.IsChecked
        Set-EchoVoiceFeedback ''
        if (!$this.IsChecked) {
            if ($field -eq 'TtsEnabled') { Interrupt-EchoVoice }
            if ($field -eq 'MicEnabled') { Abort-EchoVoicePushToTalk }
        }
        Save-EchoVoiceSettings
        Sync-EchoVoiceUi
    }
    (Get-DeskPart $key).Add_Checked($onChange)
    (Get-DeskPart $key).Add_Unchecked($onChange)
}
$selector.Add_SelectionChanged({
    if ($voice.UpdatingUi) { return }
    $voice.Session.Config.VoiceName=if ($this.SelectedIndex -gt 0) { [string]$this.SelectedItem } else { '' }
    Save-EchoVoiceSettings
})
foreach ($key in 'VoiceRateLess','VoiceRateMore','VoiceVolumeLess','VoiceVolumeMore') {
    (Get-DeskPart $key).Add_Click({
        $cfg=$voice.Session.Config
        $step=if ($this.Name.EndsWith('Less')) {-1} else {1}
        if ($this.Name.StartsWith('VoiceRate')) { $cfg.Rate=[math]::Max(-10,[math]::Min(10,$cfg.Rate+$step)) }
        else { $cfg.Volume=[math]::Max(0,[math]::Min(100,$cfg.Volume+10*$step)) }
        Save-EchoVoiceSettings
        Render-EchoVoiceShelf
    })
}
Render-EchoVoiceShelf
