# Keep the desktop controller separate from the speech backend.
$voice=@{
    Path=Join-Path $env:LOCALAPPDATA 'EchoDesktop\voice.json'
    UpdatingUi=$false
    Hold=$null
    Snapshot=$null
    Providers=@{ VoiceProviderSystem='system'; VoiceProviderPersonaJa='persona_ja'; VoiceProviderGsvV2='gsv_v2'; VoiceProviderGsvV1='gsv_v1'; VoiceProviderOpenAi='openai_tts' }
    Fields=@{
        Url='GsvBaseUrl'; RefAudio='GsvRefAudioPath'; PromptText='GsvPromptText'
        Model='GsvModel'; Voice='GsvVoice'; GptWeights='GsvGptWeightsPath'; SovitsWeights='GsvSovitsWeightsPath'
    }
    Checks=@{
        VoiceGsvParallelInfer='GsvParallelInfer'
        VoiceFallbackSystem='FallbackToSystem'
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
$voice.Session.CurrentPersonaId=$state.Persona.id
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
    } elseif ($s.Synthesizing) {
        $color='#E9A466'
        $label=$status='合成中'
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
    (Get-DeskPart VoiceStopBar).Visibility=if ($s.Speaking -or $s.Synthesizing) {'Visible'} else {'Collapsed'}
    (Get-DeskPart VoiceStopBtn).IsEnabled=$s.Speaking -or $s.Synthesizing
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
    if (Get-Command Sync-EchoPetBubble -ErrorAction SilentlyContinue) { Sync-EchoPetBubble }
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
        Sync-EchoProviderControls
        foreach ($id in $voice.Fields.Keys) {
            (Get-DeskPart "VoiceGsv$id").Text=$cfg.($voice.Fields[$id])
        }
        (Get-DeskPart VoiceGsvPromptLang).SelectedItem=$cfg.GsvPromptLang
        (Get-DeskPart VoiceGsvTextLang).SelectedItem=$cfg.GsvTextLang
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

function Sync-EchoVoicePersona([string]$PersonaId=$state.Persona.id) {
    if (!$PersonaId) { return }
    $interrupted=Set-EchoVoicePersona $voice.Session $PersonaId
    if ($interrupted) { Sync-EchoVoiceActivity }
    Sync-EchoProviderControls
    if (!$TestUI -and (Get-Command Start-EchoVoiceWarmup -ErrorAction SilentlyContinue)) {
        $null=Start-EchoVoiceWarmup $voice.Session $PersonaId
    }
}

function Speak-EchoReply([string]$Text,[switch]$Manual,[string]$Emotion='',[string]$PersonaId='') {
    $cfg=$voice.Session.Config
    if (!$Manual -and !($cfg.TtsEnabled -and $cfg.AutoSpeak)) { return }
    if (Test-EchoVoiceListening) {
        if (!$Manual) { return }
        Abort-EchoVoicePushToTalk
    }
    $who=if ($PersonaId) { $PersonaId } else { $state.Persona.id }
    $resolvedEmotion=$Emotion.Trim()
    if (!$resolvedEmotion) {
        if ((Get-Command Get-EchoActiveEmotion -ErrorAction SilentlyContinue) -and $live2d.EmotionPin) {
            $resolvedEmotion=Get-EchoActiveEmotion
        } elseif (Get-Command Get-EchoTextEmotion -ErrorAction SilentlyContinue) {
            $resolvedEmotion=Get-EchoTextEmotion -Text $Text -Mood $state.Mood
        }
    }
    $result=Start-EchoSpeech $voice.Session $Text -Force:$Manual -Emotion $resolvedEmotion -PersonaId $who
    Sync-EchoVoiceActivity
    if (!$result.OK) {
        Open-EchoVoiceShelf
        if ($result.Reason -eq 'empty') { Set-EchoVoiceFeedback '没有可朗读的内容。' }
        else { Set-EchoVoiceFeedback $voice.Session.LastError }
    } else { Set-EchoVoiceFeedback '' }
}

function Invoke-EchoTurnSpeech([string]$Text,[string]$PersonaId='') {
    $who=if ($PersonaId) { $PersonaId } else { $state.Persona.id }
    $sameTurn=($voice.Session.Synthesizing -or (Test-EchoVoiceSpeaking)) -and
        $voice.Session.CurrentText -ceq (Format-EchoSpeechText $Text) -and
        (!$voice.Session.SpeakingPersonaId -or $voice.Session.SpeakingPersonaId -eq $who)
    if ($sameTurn) {
        Interrupt-EchoVoice
    } else { Speak-EchoReply $Text -Manual -PersonaId $who }
}

function Interrupt-EchoVoice([switch]$StopListening) {
    if ($voice.Session.Synthesizing -or (Test-EchoVoiceSpeaking)) { $null=Stop-EchoSpeech $voice.Session }
    if ($StopListening -and (Test-EchoVoiceListening)) { $null=Cancel-EchoPushToTalk $voice.Session }
    Sync-EchoVoiceActivity
}

function Begin-EchoVoicePushToTalk {
    if (!$voice.Session.Config.MicEnabled) { Interrupt-EchoVoice }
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
    $result=Invoke-EchoVoiceCommand $voice.Session $Text $lastReply $state.Persona.id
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
    $prevVisemes=$voice.Session.SystemVisemes.Count
    $new=Sync-EchoVoiceState $voice.Session
    if ($old.Synthesizing -ne $new.Synthesizing -or $old.Speaking -ne $new.Speaking -or $old.Listening -ne $new.Listening -or
        $old.PartialTranscript -cne $new.PartialTranscript -or $old.LastError -ne $new.LastError) {
        Sync-EchoVoiceActivity
        if ($new.LastError) { Set-EchoVoiceFeedback $new.LastError }
    } elseif ($new.Speaking -and $voice.Session.SystemVisemes.Count -ne $prevVisemes) {
        if (Get-Command Sync-Live2DState -ErrorAction SilentlyContinue) { Sync-Live2DState }
    }
}

function Close-EchoVoiceRuntime { Close-EchoVoiceSession $voice.Session }

(Get-DeskPart VoiceToggle).Add_Click({
    if ((Get-DeskPart VoiceShelf).IsVisible) { Close-EchoVoiceShelf } else { Open-EchoVoiceShelf }
})
(Get-DeskPart DismissVoice).Add_Click({ Close-EchoVoiceShelf })
(Get-DeskPart VoiceTestBtn).Add_Click({
    $provider=$voice.Session.Config.Provider
    if ($provider -eq 'persona_ja') {
        Speak-EchoReply $state.Persona.welcome -Manual -PersonaId $state.Persona.id
    } elseif ($provider -eq 'system' -or (Read-EchoGsvInputs)) {
        Speak-EchoReply 'こんにちは。今日も一緒に頑張ろうね。' -Manual
    }
})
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
        (Get-DeskPart VoiceRateValue).Text=$cfg.Rate.ToString('+0;-0;0')
        (Get-DeskPart VoiceVolumeValue).Text="$($cfg.Volume)%"
    })
}

function Sync-EchoProviderControls {
    $cfg=$voice.Session.Config
    $provider=$cfg.Provider
    foreach ($id in $voice.Providers.Keys) {
        $btn=Get-DeskPart $id
        $active=$provider -eq $voice.Providers[$id]
        $btn.Foreground=if ($active) {$lounge.Resources['Gold']} else {$lounge.Resources['Faded']}
        $btn.BorderBrush=if ($active) {$btn.Foreground} else {[Windows.Media.Brushes]::Transparent}
        $btn.Background=if ($active) {[Windows.Media.BrushConverter]::new().ConvertFromString('#362A1F')} else {[Windows.Media.Brushes]::Transparent}
    }
    $count=$cfg.GsvEmotionRefs.Count
    (Get-DeskPart VoiceGsvEmotionInfo).Text=if ($count) { "情绪音色：已联动 $count 种情绪参考音频" } else { '情绪音色：使用上方默认参考音频' }
    $spec=Get-EchoPersonaVoiceSpec $state.Persona.id
    $personaInfo=if ($spec) { "当前角色：$($state.Persona.name)（$($spec.VoiceLabel)）" } else { "当前角色：$($state.Persona.name)（暂无本地日语声线）" }
    if (!$TestUI -and $provider -eq 'persona_ja') {
        $pack=Resolve-EchoPersonaVoicePack -RootDir $cfg.PersonaVoiceDir -PersonaId $state.Persona.id
        if ($pack.OK) {
            $cached=$pack.CachedCounts[$spec.PersonaId]
            $accel=if ($pack.Accelerator -eq 'gpu') { 'GPU 加速' } else { 'CPU' }
            $personaInfo+=" · $accel · 预合成 $cached 条"
        } else {
            $personaInfo+=" · $($pack.Error)"
        }
    } elseif ($spec) {
        $personaInfo+=' · 切换角色自动换音色'
    }
    (Get-DeskPart VoicePersonaInfo).Text=$personaInfo
    $isGsv=$provider -in 'gsv_v2','gsv_v1','openai_tts'
    $rows=@{
        VoiceGsvParallelInfer=$provider -eq 'gsv_v2'
        VoiceGsvEmotionInfo=$provider -like 'gsv_*'
        VoiceSelect=$provider -eq 'system'
        VoiceRateRow=$provider -eq 'system'
        VoicePersonaPanel=$provider -eq 'persona_ja'
        VoiceGsvPanel=$isGsv
        VoiceFallbackSystem=$provider -ne 'system'
        VoiceGsvRefRow=$provider -like 'gsv_*'
        VoiceGsvPromptRow=$provider -like 'gsv_*'
        VoiceGsvLangRow=$provider -like 'gsv_*'
        VoiceOpenAiRow=$provider -eq 'openai_tts'
        VoiceGsvWeightsRow=$provider -eq 'gsv_v2'
    }
    foreach ($id in $rows.Keys) {
        (Get-DeskPart $id).Visibility=if ($rows[$id]) {'Visible'} else {'Collapsed'}
    }
    (Get-DeskPart VoiceGsvSpeedValue).Text=$cfg.GsvSpeed.ToString('0.0',[cultureinfo]::InvariantCulture)+'x'
}

function Read-EchoGsvInputs {
    $cfg=$voice.Session.Config
    $endpoint=Resolve-EchoVoiceEndpoint (Get-DeskPart VoiceGsvUrl).Text $cfg.Provider
    if (!$endpoint.OK) { Set-EchoVoiceFeedback $endpoint.Error; return $false }
    foreach ($id in $voice.Fields.Keys) {
        $cfg.($voice.Fields[$id])=(Get-DeskPart "VoiceGsv$id").Text.Trim()
    }
    $cfg.GsvPromptLang=(Get-DeskPart VoiceGsvPromptLang).SelectedItem
    $cfg.GsvTextLang=(Get-DeskPart VoiceGsvTextLang).SelectedItem
    $voice.Session.MemoryApiKey=(Get-DeskPart VoiceGsvKey).Password.Trim()
    return $true
}

foreach ($id in $voice.Fields.Keys) {
    (Get-DeskPart "VoiceGsv$id").Add_TextChanged({
        (Get-DeskPart ($this.Name+'Hint')).Visibility=if ($this.Text) {'Collapsed'} else {'Visible'}
    })
}
(Get-DeskPart VoiceGsvKey).Add_PasswordChanged({
    (Get-DeskPart VoiceGsvKeyHint).Visibility=if ($this.SecurePassword.Length) {'Collapsed'} else {'Visible'}
})
(Get-DeskPart VoiceGsvPromptLang).ItemsSource=@('ja','zh','en','yue','ko','auto','all_zh','all_ja')
(Get-DeskPart VoiceGsvTextLang).ItemsSource=@('zh','ja','en','auto','all_zh','all_ja','auto_yue')
foreach ($id in $voice.Providers.Keys) {
    (Get-DeskPart $id).Add_Click({
        Interrupt-EchoVoice
        $voice.Session.Config.Provider=$voice.Providers[$this.Name]
        Sync-EchoProviderControls
        Set-EchoVoiceFeedback ''
        Save-EchoVoiceSettings
        if (!$TestUI -and $voice.Session.Config.Provider -eq 'persona_ja' -and (Get-Command Start-EchoVoiceWarmup -ErrorAction SilentlyContinue)) {
            $null=Start-EchoVoiceWarmup $voice.Session $state.Persona.id
        }
    })
}
(Get-DeskPart VoiceGsvPresetHayami).Add_Click({
    Interrupt-EchoVoice
    $preset=Get-EchoGsvPreset 'hayami_saori'
    $cfg=$voice.Session.Config
    $cfg.Provider=$preset.Provider
    if (!(Get-DeskPart VoiceGsvUrl).Text.Trim()) { (Get-DeskPart VoiceGsvUrl).Text=$preset.GsvBaseUrl }
    Sync-EchoProviderControls
    if (!(Read-EchoGsvInputs)) { return }
    foreach ($field in 'GsvPromptLang','GsvTextLang','GsvSpeed','GsvVoice') { $cfg.$field=$preset.$field }
    $cfg.TtsEnabled=$cfg.AutoSpeak=$true
    Render-EchoVoiceShelf
    Set-EchoVoiceFeedback '已启用早见沙织 · 日文参考 → 日语朗读。请确认参考音频与台词。'
    Save-EchoVoiceSettings
})
foreach ($id in 'VoiceGsvSpeedLess','VoiceGsvSpeedMore') {
    (Get-DeskPart $id).Add_Click({
        $step=if ($this.Name.EndsWith('More')) {0.1} else {-0.1}
        $cfg=$voice.Session.Config
        $cfg.GsvSpeed=[math]::Max(0.5,[math]::Min(2.0,[math]::Round($cfg.GsvSpeed+$step,1)))
        Save-EchoVoiceSettings
        Sync-EchoProviderControls
    })
}
foreach ($id in 'Ref','Gpt','Sovits') {
    (Get-DeskPart "VoiceGsvBrowse$id").Add_Click({
        if ($TestUI) { return }
        $dialog=[Microsoft.Win32.OpenFileDialog]::new()
        switch ($this.Name) {
            VoiceGsvBrowseRef { $target='VoiceGsvRefAudio'; $dialog.Filter='音频|*.wav;*.mp3;*.flac' }
            VoiceGsvBrowseGpt { $target='VoiceGsvGptWeights'; $dialog.Filter='GPT|*.ckpt' }
            VoiceGsvBrowseSovits { $target='VoiceGsvSovitsWeights'; $dialog.Filter='SoVITS|*.pth' }
        }
        if ($dialog.ShowDialog($window)) { (Get-DeskPart $target).Text=$dialog.FileName }
    })
}
(Get-DeskPart VoiceGsvSaveBtn).Add_Click({
    if (!(Read-EchoGsvInputs)) { return }
    Set-EchoVoiceFeedback '语音配置已保存，密钥仅在本次运行有效。'
    Save-EchoVoiceSettings
})
(Get-DeskPart VoiceGsvApplyWeights).Add_Click({
    if (!(Read-EchoGsvInputs)) { return }
    Interrupt-EchoVoice
    $result=Set-EchoGsvWeights $voice.Session
    if ($result.OK) { Set-EchoVoiceFeedback $result.Text } else { Set-EchoVoiceFeedback $result.Error }
})
Render-EchoVoiceShelf
