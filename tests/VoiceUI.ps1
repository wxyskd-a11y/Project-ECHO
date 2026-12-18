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
} finally {
    Close-EchoVoiceRuntime
    $voice.Session=New-EchoVoiceSession -Backend 'mock'
    Render-EchoVoiceShelf
    Close-EchoVoiceShelf
    Press-Chat StationView
}
'Echo Voice UI OK'
