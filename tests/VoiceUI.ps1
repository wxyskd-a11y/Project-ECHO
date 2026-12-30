function Check-VoiceUI($Condition,[string]$Name) {
    if (!$Condition) { throw "Voice UI check failed: $Name" }
}
function Send-VoiceUI([string]$Message) {
    $draft.Text=$Message
    Press-Chat Post
}
Check-VoiceUI ($TestUI -and $voice.Session.Backend -eq 'mock') 'mock only'
Press-Control OpenLounge
$voiceMock=$voice.Session
$uiClient=$null
try {
    $brand=(Get-DeskPart LoungeHandle).Children[0]
    $rootGrid=$brand.Parent.Parent
    $brandBox=$brand.TransformToAncestor($rootGrid).TransformBounds([Windows.Rect]::new($brand.RenderSize))
    foreach ($key in 'PlanToggle','VoiceToggle','Quit') {
        $btn=Get-DeskPart $key
        $box=$btn.TransformToAncestor($rootGrid).TransformBounds([Windows.Rect]::new($btn.RenderSize))
        Check-VoiceUI ($box.Left -ge $brandBox.Right -and $box.Right -le 1000 -and $box.Width -gt 0) "$key bounds"
    }
    foreach ($pair in @('History','Shelf'),@('PlanToggle','PlanShelf'),@('MemoryToggle','MemoryShelf'),@('BridgeToggle','BridgeShelf')) {
        Press-Chat $pair[0]
        Check-VoiceUI ((Get-DeskPart $pair[1]).IsVisible -and !(Get-DeskPart VoiceShelf).IsVisible) "$pair closes voice"
        Press-Chat VoiceToggle
        Check-VoiceUI ((Get-DeskPart VoiceShelf).IsVisible -and !(Get-DeskPart $pair[1]).IsVisible) "voice closes $pair"
    }
    Press-Chat History
    Check-VoiceUI (!(Get-DeskPart VoiceShelf).IsVisible) 'history closes voice'
    foreach ($key in 'VoiceTtsEnabled','VoiceAutoSpeak','VoiceMicEnabled') {
        Check-VoiceUI (!(Get-DeskPart $key).IsChecked) "$key off"
    }
    Press-Chat VoicePtt
    Check-VoiceUI (!$voiceMock.MockMicOpens -and (Get-DeskPart VoiceFeedback).IsVisible -and (Get-DeskPart VoiceFeedback).Text.Contains('麦克风')) 'mic guidance'
    (Get-DeskPart VoiceSelect).SelectedIndex=1
    Press-Chat VoiceRateMore
    Press-Chat VoiceVolumeLess
    Check-VoiceUI ($voiceMock.Config.Rate -eq 1 -and $voiceMock.Config.Volume -eq 75 -and $voiceMock.Config.VoiceName -eq $voice.Names[0]) 'settings'
    (Get-DeskPart VoiceTtsEnabled).IsChecked=$true
    (Get-DeskPart VoiceAutoSpeak).IsChecked=$true
    Press-Chat DismissVoice
    Send-VoiceUI '你好'
    Check-VoiceUI ((Test-EchoVoiceSpeaking) -and (Get-Live2DStatePayload).speaking -and (Get-DeskPart VoiceStopBar).IsVisible) 'auto speak'
    Press-Chat VoiceStopBar
    Check-VoiceUI (!(Test-EchoVoiceSpeaking) -and !(Get-Live2DStatePayload).speaking -and !(Get-DeskPart VoiceStopBar).IsVisible) 'stop speech'
    $messages=(Get-DeskPart Messages).Children
    $readBtn=$messages[$messages.Count-2].Children[1].Children[1]
    $readBtn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Check-VoiceUI ($readBtn.Content -eq '朗读' -and $voiceMock.CurrentText -eq (Format-EchoSpeechText $state.Text)) 'read reply'
    $cancelCount=$voiceMock.MockCancels
    Send-VoiceUI '几点了'
    Check-VoiceUI ($voiceMock.MockCancels -eq $cancelCount+1 -and $voiceMock.CurrentText.Contains('现在是')) 'new message interrupts'
    Press-Chat VoiceToggle
    (Get-DeskPart VoiceMicEnabled).IsChecked=$true
    Press-Chat VoiceTestBtn
    Press-Chat VoicePtt
    Check-VoiceUI ((Test-EchoVoiceListening) -and !(Test-EchoVoiceSpeaking) -and (Get-DeskPart VoiceLiveBar).IsVisible) 'barge in'
    Push-EchoMockTranscript $voiceMock '几点了' -Final
    Step-EchoVoiceTick
    Check-VoiceUI ((Get-DeskPart VoicePartialText).Text.Contains('几点了')) 'partial preview'
    $chatTurns=$book.Items[$book.Index].Turns
    $beforeVoice=$chatTurns.Count
    Press-Chat VoicePtt
    Check-VoiceUI (!(Test-EchoVoiceListening) -and $chatTurns.Count -eq $beforeVoice+2 -and $chatTurns[$beforeVoice].Text -eq '几点了' -and $state.Text -match '现在是.*\d\d:\d\d') 'auto send'
    (Get-DeskPart VoicePttAutoSend).IsChecked=$false
    $beforeVoice=$chatTurns.Count
    Press-Chat VoiceDrawerPtt
    Push-EchoMockTranscript $voiceMock '草稿语音内容'
    Press-Chat VoicePtt
    Check-VoiceUI ($draft.Text -eq '草稿语音内容' -and $draft.CaretIndex -eq $draft.Text.Length -and $chatTurns.Count -eq $beforeVoice) 'draft only'
    Press-Chat VoiceToggle
    Press-Chat VoiceDrawerPtt
    Push-EchoMockTranscript $voiceMock '取消这段'
    Press-Chat VoiceCancelPttBtn
    Check-VoiceUI (!(Test-EchoVoiceListening) -and !$voiceMock.PartialTranscript -and $draft.Text -eq '草稿语音内容' -and $chatTurns.Count -eq $beforeVoice) 'discard'
    $lastText=$state.Text
    Send-VoiceUI '读一下'
    Check-VoiceUI ($voiceMock.CurrentText -eq (Format-EchoSpeechText $lastText)) 'read last reply'
    Complete-EchoMockSpeech $voiceMock
    Step-EchoVoiceTick
    Check-VoiceUI (!(Get-DeskPart VoiceStopBar).IsVisible) 'completion tick'
    Send-VoiceUI '语音状态'
    Check-VoiceUI ($state.Text.Contains('麦克风：开')) 'status'
    Press-Chat VoicePtt
    Send-VoiceUI '关闭麦克风'
    Check-VoiceUI (!(Test-EchoVoiceListening) -and !(Get-DeskPart VoiceMicEnabled).IsChecked -and $state.Text.Contains('已关闭麦克风')) 'disable mic'
    Send-VoiceUI '关闭朗读'
    Check-VoiceUI (!$voiceMock.Config.TtsEnabled -and !$voiceMock.Config.AutoSpeak -and $state.Text.Contains('已关闭朗读')) 'disable speech'

    # VoiceCore registers an in-process WAV handler before Desktop starts.
    $uiHandler=[EchoVoiceTestHandler]::new()
    $uiClient=[Net.Http.HttpClient]::new($uiHandler)
    $voiceMock.HttpClient=$uiClient
    Open-EchoVoiceShelf
    Press-Chat VoiceProviderGsvV1
    (Get-DeskPart VoiceGsvRefAudio).Text='sample.wav'
    Press-Chat VoiceGsvPresetHayami
    $uiCfg=$voiceMock.Config
    Check-VoiceUI ($uiCfg.Provider -eq 'gsv_v2' -and $uiCfg.GsvPromptLang -eq 'ja' -and $uiCfg.GsvTextLang -eq 'ja' -and
        $uiCfg.GsvRefAudioPath -eq 'sample.wav' -and (Get-DeskPart VoiceTtsEnabled).IsChecked -and (Get-DeskPart VoiceAutoSpeak).IsChecked -and
        (Get-DeskPart VoiceGsvPanel).IsVisible -and !(Get-DeskPart VoiceSelect).IsVisible) 'Hayami preset'
    (Get-DeskPart VoiceGsvUrl).Text='http://example.org'
    Press-Chat VoiceGsvSaveBtn
    Check-VoiceUI ((Get-DeskPart VoiceFeedback).Text.Contains('HTTPS')) 'invalid endpoint'
    (Get-DeskPart VoiceGsvUrl).Text='http://localhost:9880'
    (Get-DeskPart VoiceGsvRefAudio).Text='hayami.wav'
    (Get-DeskPart VoiceGsvPromptText).Text='こんにちは'
    (Get-DeskPart VoiceGsvKey).Password='ui-test-secret'
    Press-Chat VoiceGsvSpeedMore
    Press-Chat VoiceGsvSaveBtn
    Check-VoiceUI ($uiCfg.GsvSpeed -eq 1.1 -and (Get-DeskPart VoiceGsvSpeedValue).Text -eq '1.1x' -and
        $uiCfg.GsvBaseUrl -eq 'http://localhost:9880' -and $uiCfg.GsvRefAudioPath -eq 'hayami.wav' -and $uiCfg.GsvPromptText -eq 'こんにちは' -and
        $voiceMock.MemoryApiKey -eq 'ui-test-secret' -and ($uiCfg | ConvertTo-Json) -notmatch 'ui-test-secret|ApiKey') 'session key and saved fields'
    Check-VoiceUI ((Get-DeskPart VoiceGsvEmotionInfo).Text.Contains('默认参考音频') -and !(Get-DeskPart VoiceGsvParallelInfer).IsChecked) 'CPU drawer defaults'
    $uiCfg.GsvEmotionRefs=[ordered]@{
        happy=@{RefAudioPath='happy.wav'; Speed=1.3}
        shy=@{RefAudioPath='shy.wav'; Speed=0.9}
    }
    Render-EchoVoiceShelf
    Check-VoiceUI ((Get-DeskPart VoiceGsvEmotionInfo).Text.Contains('2 种')) 'emotion count'
    (Get-DeskPart VoiceGsvParallelInfer).IsChecked=$true
    Check-VoiceUI $uiCfg.GsvParallelInfer 'parallel enabled'
    (Get-DeskPart VoiceGsvParallelInfer).IsChecked=$false
    Check-VoiceUI (!$uiCfg.GsvParallelInfer) 'parallel disabled'
    Speak-EchoReply '太棒了，真开心！'
    $uiWatch=[Diagnostics.Stopwatch]::StartNew()
    while ($voiceMock.Synthesizing -and $uiWatch.ElapsedMilliseconds -lt 5000) {
        Start-Sleep -Milliseconds 10
        Step-EchoVoiceTick
    }
    $uiBody=$uiHandler.Body | ConvertFrom-Json
    Check-VoiceUI ($uiHandler.Last -eq 'POST /tts' -and $uiBody.ref_audio_path -eq 'happy.wav' -and
        $uiBody.speed_factor -eq 1.3 -and $voiceMock.CurrentEmotion -eq 'happy') 'automatic happy voice'
    Interrupt-EchoVoice
    Check-VoiceUI (!$voiceMock.CurrentEmotion) 'stop clears emotion'
    $uiHandler.Delay=$true
    Press-Chat VoiceTestBtn
    Check-VoiceUI ($uiHandler.Waiting.Wait(3000) -and (Get-DeskPart VoiceHeaderStatus).Text -eq '合成中' -and
        (Get-DeskPart VoiceStopBar).IsVisible -and (Get-DeskPart VoiceStopBtn).IsEnabled -and !(Get-Live2DStatePayload).speaking) 'pending synthesis'
    Press-Chat VoiceStopBtn
    Check-VoiceUI (!$voiceMock.Synthesizing -and $uiHandler.Cancelled.Wait(3000)) 'cancel pending request'
    $uiHandler.Delay=$false
    (Get-DeskPart VoiceGsvPromptText).Text='こんばんは'
    Press-Chat VoiceTestBtn
    $uiWatch=[Diagnostics.Stopwatch]::StartNew()
    while ($voiceMock.Synthesizing -and $uiWatch.ElapsedMilliseconds -lt 5000) {
        Start-Sleep -Milliseconds 10
        Step-EchoVoiceTick
    }
    $uiBody=$uiHandler.Body | ConvertFrom-Json
    Check-VoiceUI ($uiHandler.Last -eq 'POST /tts' -and $uiHandler.Auth -eq 'Bearer ui-test-secret' -and
        $uiBody.prompt_lang -eq 'ja' -and $uiBody.text_lang -eq 'ja' -and $uiBody.text.Contains('こんにちは') -and $uiBody.prompt_text -eq 'こんばんは' -and
        $uiBody.speed_factor -eq 1.1 -and (Get-DeskPart VoiceStopBar).IsVisible -and (Get-Live2DStatePayload).speaking) 'GSV playback'
    Press-Chat VoiceStopBar
    Check-VoiceUI (!$voiceMock.Speaking -and !(Get-Live2DStatePayload).speaking) 'interrupt WAV'
    (Get-DeskPart VoiceGsvGptWeights).Text='voice.ckpt'
    (Get-DeskPart VoiceGsvSovitsWeights).Text='voice.pth'
    Press-Chat VoiceGsvApplyWeights
    Check-VoiceUI ($uiHandler.Previous -eq 'GET /set_gpt_weights?weights_path=voice.ckpt' -and
        $uiHandler.Last -eq 'GET /set_sovits_weights?weights_path=voice.pth' -and (Get-DeskPart VoiceFeedback).Text.Contains('已加载')) 'weights'
    Press-Chat VoiceProviderOpenAi
    Check-VoiceUI ((Get-DeskPart VoiceOpenAiRow).IsVisible -and !(Get-DeskPart VoiceGsvRefRow).IsVisible) 'OpenAI fields'
    Press-Chat VoiceProviderSystem
    Check-VoiceUI ($uiCfg.Provider -eq 'system' -and (Get-DeskPart VoiceSelect).IsVisible) 'system provider'
    Send-VoiceUI '使用早见沙织'
    Check-VoiceUI ($uiCfg.Provider -eq 'gsv_v2') 'GSV command'
    Send-VoiceUI '切换系统语音'
    Check-VoiceUI ($uiCfg.Provider -eq 'system') 'system command'

    # Local dual-persona Japanese voice provider & automatic persona switching.
    Open-EchoVoiceShelf
    Press-Chat VoiceProviderPersonaJa
    Check-VoiceUI ($uiCfg.Provider -eq 'persona_ja' -and (Get-DeskPart VoicePersonaPanel).IsVisible -and
        (Get-DeskPart VoiceFallbackSystem).IsVisible -and !(Get-DeskPart VoiceSelect).IsVisible -and
        !(Get-DeskPart VoiceGsvPanel).IsVisible -and (Get-DeskPart VoicePersonaInfo).Text.Contains('Claude') -and
        (Get-DeskPart VoicePersonaInfo).Text.Contains('0.95')) 'persona_ja drawer layout'
    (Get-DeskPart VoiceTtsEnabled).IsChecked=$true
    (Get-DeskPart VoiceAutoSpeak).IsChecked=$true
    Press-Chat VoiceTestBtn
    Check-VoiceUI ((Test-EchoVoiceSpeaking) -and $voiceMock.SpeakingPersonaId -eq 'claude' -and
        $voiceMock.MockPersonaRequests[-1].PersonaId -eq 'claude' -and $voiceMock.MockPersonaRequests[-1].Speed -eq 0.95 -and
        $voiceMock.MockPersonaRequests[-1].Text -eq (Format-EchoSpeechText $state.Persona.welcome)) 'persona_ja audition uses active persona welcome'
    $beforeSwitchCancels=$voiceMock.MockCancels
    Press-Chat Change
    Check-VoiceUI ($state.Persona.id -eq 'kurisu' -and $voiceMock.MockCancels -ge ($beforeSwitchCancels + 1) -and
        $voiceMock.CurrentPersonaId -eq 'kurisu' -and $voiceMock.SpeakingPersonaId -eq 'kurisu' -and
        $voiceMock.MockPersonaRequests[-1].PersonaId -eq 'kurisu' -and $voiceMock.MockPersonaRequests[-1].Speed -eq 1.0 -and
        $voiceMock.MockPersonaRequests[-1].Text -eq (Format-EchoSpeechText $state.Persona.greeting) -and
        (Get-DeskPart VoicePersonaInfo).Text.Contains('牧濑红莉栖') -and (Get-DeskPart VoicePersonaInfo).Text.Contains('原速')) 'switch to kurisu stops claude and switches voice'
    $kurisuTurnIndex=(Get-DeskPart Messages).Children.Count - 2
    $beforeReturnCancels=$voiceMock.MockCancels
    Press-Chat Change
    Check-VoiceUI ($state.Persona.id -eq 'gpt' -and $voiceMock.MockCancels -ge ($beforeReturnCancels + 1) -and
        $voiceMock.CurrentPersonaId -eq 'gpt' -and $voiceMock.SpeakingPersonaId -eq 'gpt' -and
        $voiceMock.MockPersonaRequests[-1].PersonaId -eq 'gpt' -and $voiceMock.MockPersonaRequests[-1].Speed -eq 1.0 -and
        $voiceMock.MockPersonaRequests[-1].Text -eq (Format-EchoSpeechText $state.Persona.greeting) -and
        (Get-DeskPart VoicePersonaInfo).Text.Contains('GPT 龙娘')) 'switch to gpt stops kurisu and uses dedicated gpt voice'
    Press-Chat Change
    Check-VoiceUI ($state.Persona.id -eq 'claude' -and
        $voiceMock.CurrentPersonaId -eq 'claude' -and $voiceMock.SpeakingPersonaId -eq 'claude' -and
        $voiceMock.MockPersonaRequests[-1].PersonaId -eq 'claude' -and $voiceMock.MockPersonaRequests[-1].Speed -eq 0.95 -and
        (Get-DeskPart VoicePersonaInfo).Text.Contains('Claude')) 'switch back to claude restores voice'
    $kurisuReadBtn=(Get-DeskPart Messages).Children[$kurisuTurnIndex].Children[1].Children[1]
    $kurisuReadBtn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Check-VoiceUI ($voiceMock.SpeakingPersonaId -eq 'kurisu' -and $voiceMock.MockPersonaRequests[-1].PersonaId -eq 'kurisu') 'turn read button keeps original persona voice'
    Press-Chat VoiceProviderSystem
    Send-VoiceUI '使用角色日语'
    Check-VoiceUI ($uiCfg.Provider -eq 'persona_ja' -and (Get-DeskPart VoicePersonaPanel).IsVisible) 'persona_ja chat command'
    Send-VoiceUI '切换系统语音'
    Check-VoiceUI ($uiCfg.Provider -eq 'system') 'restore system voice'
} finally {
    Close-EchoVoiceRuntime
    if ($uiClient) { $uiClient.Dispose() }
    (Get-DeskPart VoiceGsvKey).Clear()
    $voice.Session=New-EchoVoiceSession -Backend 'mock'
    Render-EchoVoiceShelf
    Close-EchoVoiceShelf
    Press-Chat StationView
}
'Echo Voice UI OK'
