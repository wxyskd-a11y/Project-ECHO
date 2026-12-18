# Pure core tests for Echo.Voice. Never open an audio device.
$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\src\Echo.Voice\Voice.ps1"

function Confirm-Voice($Condition,[string]$Name) {
    if (!$Condition) { throw "Voice core check failed: $Name" }
}

$voiceConfig=New-EchoVoiceConfig
Confirm-Voice (!$voiceConfig.MicEnabled -and !$voiceConfig.TtsEnabled -and !$voiceConfig.AutoSpeak) 'privacy defaults'
Confirm-Voice ($voiceConfig.PushToTalkAutoSend -and $voiceConfig.Culture -eq 'zh-CN' -and !$voiceConfig.VoiceName -and $voiceConfig.Rate -eq 0 -and $voiceConfig.Volume -eq 85) 'speech defaults'
$tmpVoice=Join-Path ([IO.Path]::GetTempPath()) "$([guid]::NewGuid()).json"
try {
    Confirm-Voice (!(Read-EchoVoiceConfig $tmpVoice).MicEnabled) 'missing file'
    $voiceConfig.VoiceName='语音 A'
    $voiceConfig.MicEnabled=$true
    $voiceConfig.PushToTalkAutoSend=$false
    $voiceConfig.Rate=11
    $voiceConfig.Volume=-1
    Add-Member -InputObject $voiceConfig -NotePropertyName Token -NotePropertyValue 'discard'
    Write-EchoVoiceConfig $tmpVoice $voiceConfig
    $saved=Read-EchoVoiceConfig $tmpVoice
    Confirm-Voice ($saved.MicEnabled -and !$saved.PushToTalkAutoSend -and $saved.VoiceName -eq '语音 A') 'round trip'
    Confirm-Voice ($saved.Rate -eq 10 -and $saved.Volume -eq 0) 'upper rate and lower volume'
    Confirm-Voice ([IO.File]::ReadAllBytes($tmpVoice)[0] -eq 123 -and [IO.File]::ReadAllText($tmpVoice) -notmatch 'Token|discard') 'BOM-free allowlisted JSON'
    $saved.Rate=-99
    $saved.Volume=101
    Write-EchoVoiceConfig $tmpVoice $saved
    $saved=Read-EchoVoiceConfig $tmpVoice
    Confirm-Voice ($saved.Rate -eq -10 -and $saved.Volume -eq 100 -and !(Test-Path "$tmpVoice.*.tmp")) 'atomic replacement'
    [IO.File]::WriteAllText($tmpVoice,'{"MicEnabled":"false","Rate":"bad","Volume":null,"VoiceName":{},"Culture":"???"}')
    $saved=Read-EchoVoiceConfig $tmpVoice
    Confirm-Voice (!$saved.MicEnabled -and !$saved.TtsEnabled -and $saved.Volume -eq 85 -and !$saved.Rate -and !$saved.VoiceName -and $saved.Culture -eq 'zh-CN') 'invalid fields'
    [IO.File]::WriteAllText($tmpVoice,'{"MicEnabled":true,')
    Confirm-Voice (!(Read-EchoVoiceConfig $tmpVoice).MicEnabled) 'corrupt JSON'
} finally {
    if (Test-Path -LiteralPath $tmpVoice) { Remove-Item -LiteralPath $tmpVoice }
}

$markdown=@'
# **标题**
- *第一* `code`
1. [链接](https://example.org) http://example.org
```ps1
hidden
```
'@
Confirm-Voice ((Format-EchoSpeechText $markdown) -eq '标题 第一 code 链接') 'markdown and links'
Confirm-Voice (!(Format-EchoSpeechText 'https://example.org')) 'nothing to speak'
Confirm-Voice ((Format-EchoSpeechText 'hello world' 8) -eq 'hello' -and (Format-EchoSpeechText ('字'*610)).Length -eq 600) 'natural and hard limits'
$voices=@(
    [pscustomobject]@{Name='A'; Culture='en-US'; Enabled=$true}
    [pscustomobject]@{Name='B'; Culture='zh-TW'; Enabled=$true}
    [pscustomobject]@{Name='C'; Culture='zh-CN'; Enabled=$true}
)
Confirm-Voice ((Select-EchoPreferredVoice $voices 'A') -eq 'A' -and (Select-EchoPreferredVoice $voices) -eq 'C') 'name then exact culture'
Confirm-Voice ((Select-EchoPreferredVoice $voices '' 'zh-HK') -eq 'B' -and (Select-EchoPreferredVoice $voices '' 'fr-FR') -eq 'A' -and (Select-EchoPreferredVoice @()) -eq '') 'language and fallback'

$voiceSession=New-EchoVoiceSession -Backend 'mock'
try {
    $v=$voiceSession
    Confirm-Voice (!(Start-EchoSpeech $v '测试').OK -and !$v.MockSpokenLog.Count) 'disabled'
    Confirm-Voice ((Start-EchoSpeech $v ' ' -Force).Reason -eq 'empty') 'empty'
    $first=Start-EchoSpeech $v '**一**' -Force
    Confirm-Voice ($first.OK -and !$first.Interrupted -and $v.MockSpokenLog[0] -eq '一') 'manual playback'
    $blocked=Start-EchoPushToTalk $v
    Confirm-Voice (!$blocked.OK -and $blocked.Reason -eq 'mic_disabled' -and !$v.Listening -and !$v.MockMicOpens -and $v.Speaking) 'microphone gate before barge-in'
    $v.Config.TtsEnabled=$true
    $second=Start-EchoSpeech $v '二'
    Complete-EchoMockSpeech $v $first.UtteranceId
    Confirm-Voice ($second.OK -and $second.Interrupted -and $v.InterruptCount -eq 1 -and $v.MockCancels -eq 1) 'interrupt previous'
    Confirm-Voice ((Sync-EchoVoiceState $v).Speaking -and $v.CurrentText -eq '二') 'ignore stale completion'
    Confirm-Voice ((Stop-EchoSpeech $v) -and !$v.Speaking -and !$v.CurrentText -and $v.InterruptCount -eq 2 -and !(Stop-EchoSpeech $v)) 'stop once'
    $v.Config.MicEnabled=$true
    $null=Start-EchoSpeech $v '三'
    Confirm-Voice ((Start-EchoPushToTalk $v).OK -and $v.Listening -and !$v.Speaking -and $v.InterruptCount -eq 3) 'barge-in'
    Confirm-Voice ((Start-EchoPushToTalk $v).AlreadyListening -and $v.MockMicOpens -eq 1) 'one open per press'
    Push-EchoMockTranscript $v '你'
    Confirm-Voice ((Sync-EchoVoiceState $v).PartialTranscript -eq '你') 'live preview'
    Push-EchoMockTranscript $v ' 你好 ' -Final
    Push-EchoMockTranscript $v ' 世界 '
    $spoken=Stop-EchoPushToTalk $v
    Confirm-Voice ($spoken.OK -and !$spoken.Empty -and $spoken.Transcript -eq '你好 世界' -and !$v.Listening -and $v.LastTranscript -eq $spoken.Transcript) 'final plus latest partial'
    $null=Start-EchoPushToTalk $v
    Push-EchoMockTranscript $v '丢弃' -Final
    Push-EchoMockTranscript $v '部分'
    Confirm-Voice ((Cancel-EchoPushToTalk $v).Cancelled -and !$v.Listening -and !$v.PartialTranscript -and !$v.MockPendingTranscript) 'discard recording'
    Push-EchoMockTranscript $v 'late'
    Confirm-Voice ((Stop-EchoPushToTalk $v).Empty) 'ignore late input'
} finally { Close-EchoVoiceSession $voiceSession }

$v=New-EchoVoiceSession -Backend 'mock'
try {
    Confirm-Voice ($null -eq (Invoke-EchoVoiceCommand $v '普通聊天')) 'pass through'
    $reply=Invoke-EchoVoiceCommand $v '语音状态'
    Confirm-Voice ($reply.Handled -and !$reply.Changed -and $reply.Text.Contains('麦克风：关')) 'status'
    $reply=Invoke-EchoVoiceCommand $v '开启朗读'
    Confirm-Voice ($reply.Changed -and $reply.Action -eq 'tts_on' -and $v.Config.TtsEnabled -and $v.Config.AutoSpeak) 'enable speech'
    $reply=Invoke-EchoVoiceCommand $v '朗读 测试'
    Confirm-Voice ($reply.Handled -and $v.CurrentText -eq '测试') 'read body'
    Confirm-Voice ((Invoke-EchoVoiceCommand $v '停止朗读').Action -eq 'stop_speech' -and !$v.Speaking) 'stop command'
    $reply=Invoke-EchoVoiceCommand $v '开启麦克风'
    Confirm-Voice ($reply.Changed -and $reply.Action -eq 'mic_on' -and $v.Config.MicEnabled -and !$v.MockMicOpens) 'permission alone does not listen'
    $null=Start-EchoPushToTalk $v
    Push-EchoMockTranscript $v '取消'
    $reply=Invoke-EchoVoiceCommand $v '关闭麦克风'
    Confirm-Voice ($reply.Changed -and $reply.Action -eq 'mic_off' -and !$v.Listening -and !$v.Config.MicEnabled -and !$v.PartialTranscript) 'revoke mic'
    $null=Start-EchoSpeech $v '停止'
    $reply=Invoke-EchoVoiceCommand $v '关闭朗读'
    Confirm-Voice ($reply.Changed -and $reply.Action -eq 'tts_off' -and !$v.Speaking -and !$v.Config.AutoSpeak -and !$v.Config.TtsEnabled) 'disable speech'
    $null=Invoke-EchoVoiceCommand $v '读一下' '上次回复'
    Confirm-Voice ($v.CurrentText -eq '上次回复') 'manual last reply'
    Complete-EchoMockSpeech $v
    Confirm-Voice (!$v.Speaking -and !$v.CurrentText) 'normal completion'
    $v.Config.MicEnabled=$true
    $null=Start-EchoPushToTalk $v
    $null=Start-EchoSpeech $v '关闭测试' -Force
} finally { Close-EchoVoiceSession $v }
Confirm-Voice ($v.Disposed -and !$v.Listening -and !$v.Speaking -and !(Start-EchoPushToTalk $v).OK -and !(Start-EchoSpeech $v 'test' -Force).OK) 'close and prevent reopen'

$v=New-EchoVoiceSession -Backend 'mock' -MockSpeakHandler { param($text,$session) $session.LastTranscript=$text } -MockRecognizeHandler { ' 模拟输入 ' }
try {
    $null=Start-EchoSpeech $v '模拟输出' -Force
    Confirm-Voice ($v.LastTranscript -eq '模拟输出') 'speech hook'
    $v.Config.MicEnabled=$true
    $null=Start-EchoPushToTalk $v
    Confirm-Voice ((Stop-EchoPushToTalk $v).Transcript -eq '模拟输入') 'recognition hook'
} finally { Close-EchoVoiceSession $v }
'Echo Voice Core OK'
