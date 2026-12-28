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
    $voiceConfig.GsvEmotionRefs=@{
        happy=@{RefAudioPath=' happy.wav '; PromptText='やった'; PromptLang='ja'; Speed=3; ApiKey='discard'}
        shy=@{RefAudioPath='shy.wav'; PromptLang='bad'; Speed=0}
        calm=@{RefAudioPath='calm.wav'}
        sad=@{RefAudioPath=' '}
        other=@{RefAudioPath='discard'}
    }
    $sparse=Resolve-EchoGsvRef $voiceConfig 'CALM'
    Confirm-Voice ($sparse.MatchedEmotion -ceq 'calm' -and $sparse.Speed -eq 1.0 -and $sparse.PromptLang -eq 'ja') 'sparse reference'
    Write-EchoVoiceConfig $tmpVoice $voiceConfig
    $emCfg=Read-EchoVoiceConfig $tmpVoice
    $refs=$emCfg.GsvEmotionRefs
    Confirm-Voice ($refs.Count -eq 3 -and !$refs.Contains('other') -and !$refs.Contains('sad') -and
        [IO.File]::ReadAllText($tmpVoice) -notmatch 'ApiKey|discard') 'reference allowlist'
    Confirm-Voice ($refs.happy.Speed -eq 2 -and $refs.shy.Speed -eq 0.5 -and !$refs.shy.PromptLang -and
        $null -eq $refs.calm.Speed) 'reference normalization'
    $emCfg.Provider='gsv_v2'
    $emCfg.GsvPromptLang='zh'
    $emCfg.GsvPromptText='默认'
    $emCfg.GsvSpeed=1.2
    $fallback=Resolve-EchoGsvRef $emCfg 'unknown'
    Confirm-Voice ($fallback.MatchedEmotion -eq 'calm' -and $fallback.RefAudioPath -eq 'calm.wav' -and $fallback.Speed -eq 1.2) 'calm fallback'
    $emCfg.GsvRefAudioPath='base.wav'
    $happy=New-EchoGsvRequest $emCfg '测试' -Emotion 'Happy'
    $payload=$happy.BodyJson | ConvertFrom-Json
    Confirm-Voice ($happy.MatchedEmotion -ceq 'happy' -and $payload.ref_audio_path -eq 'happy.wav' -and
        $payload.prompt_text -eq 'やった' -and $payload.prompt_lang -eq 'ja' -and $payload.speed_factor -eq 2) 'happy override'
    Confirm-Voice ($payload.parallel_infer -is [bool] -and !$payload.parallel_infer -and $payload.batch_size -eq 1 -and
        $payload.top_k -eq 15 -and $payload.top_p -eq 1 -and $payload.temperature -eq 1 -and $payload.fragment_interval -eq 0.25) 'CPU defaults'
    $shy=New-EchoGsvRequest $emCfg '测试' -Emotion shy
    $payload=$shy.BodyJson | ConvertFrom-Json
    Confirm-Voice ($shy.MatchedEmotion -eq 'shy' -and $payload.ref_audio_path -eq 'shy.wav' -and $payload.prompt_text -eq '默认' -and
        $payload.prompt_lang -eq 'zh' -and $payload.speed_factor -eq 0.5) 'shy inheritance'
    $unknown=New-EchoGsvRequest $emCfg '测试' -Emotion unknown
    Confirm-Voice (!$unknown.MatchedEmotion -and ($unknown.BodyJson | ConvertFrom-Json).ref_audio_path -eq 'base.wav') 'default before calm'
    $tuned=Repair-EchoVoiceConfig @{GsvTopK=105; GsvTopP=-1; GsvTemperature=4; GsvParallelInfer=$true}
    Confirm-Voice ($tuned.GsvTopK -eq 100 -and $tuned.GsvTopP -eq 0.1 -and $tuned.GsvTemperature -eq 2 -and $tuned.GsvParallelInfer) 'sampling bounds'
    $emSession=New-EchoVoiceSession $emCfg -Backend mock
    $null=Start-EchoSpeech $emSession '测试' -Force -Emotion happy
    Confirm-Voice ((Get-EchoVoiceStatus $emSession).CurrentEmotion -eq 'happy' -and $emSession.MockHttpRequests[0].Emotion -eq 'happy' -and
        $emSession.MockHttpRequests[0].BodyJson -eq $happy.BodyJson) 'mock route'
    Complete-EchoMockSpeech $emSession
    Confirm-Voice (!$emSession.CurrentEmotion) 'clear completed emotion'
    Close-EchoVoiceSession $emSession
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
Confirm-Voice ((Format-EchoSpeechText "おはよう。今日も頑張ろうね。`n[ZH] 早安，今天也要一起加油哦。") -ceq 'おはよう。今日も頑張ろうね。') 'strip [ZH] subtitle before TTS'
Confirm-Voice ((Format-EchoSpeechText "実験開始よ。`n【中文】实验开始哦。") -ceq '実験開始よ。') 'strip 【中文】 subtitle before TTS'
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
$cfg=New-EchoVoiceConfig
Confirm-Voice ($cfg.Provider -eq 'system' -and !$cfg.FallbackToSystem -and $cfg.GsvTimeoutSec -eq 25 -and
    !$cfg.GsvRefAudioPath -and !$cfg.GsvPromptText -and !$cfg.GsvGptWeightsPath -and !$cfg.GsvSovitsWeightsPath) 'GSV defaults'
$preset=Get-EchoGsvPreset
Confirm-Voice ($preset.Provider -eq 'gsv_v2' -and $preset.GsvBaseUrl -eq 'http://127.0.0.1:9880' -and
    $preset.GsvPromptLang -eq 'ja' -and $preset.GsvTextLang -eq 'ja' -and $preset.GsvSpeed -eq 1.0 -and
    $preset.GsvVoice -eq 'hayami_saori' -and $preset.GsvModel -eq 'gpt-sovits') 'Japanese speech preset'
foreach ($url in 'http://127.0.0.1:9880','http://localhost:9880','http://[::1]:9880','https://gsv.example.com') {
    Confirm-Voice ((Resolve-EchoVoiceEndpoint $url).Endpoint -eq "$url/tts") "valid $url"
}
foreach ($url in 'http://example.com:9880','http://127.0.0.2','file:///test','https://user:key@example.org','https://example.org/?token=x') {
    Confirm-Voice (!(Resolve-EchoVoiceEndpoint $url).OK) "reject $url"
}
$root='https://gsv.example.com/proxy'
foreach ($suffix in '','/v1','/v1/audio/speech/') {
    $url=Resolve-EchoVoiceEndpoint ($root+$suffix) openai_tts
    Confirm-Voice ($url.RootUrl -eq $root -and $url.Endpoint -eq "$root/v1/audio/speech") 'proxy prefix'
}
$bad=Repair-EchoVoiceConfig @{ Provider='bad'; GsvBaseUrl='http://example.com'; GsvSpeed=3; GsvTimeoutSec=0; GsvPromptLang='x'; GsvTextLang='x'; FallbackToSystem='true' }
Confirm-Voice ($bad.Provider -eq 'system' -and $bad.GsvBaseUrl -eq $preset.GsvBaseUrl -and $bad.GsvSpeed -eq 2 -and
    $bad.GsvTimeoutSec -eq 5 -and !$bad.FallbackToSystem -and $bad.GsvPromptLang -eq 'ja' -and $bad.GsvTextLang -eq 'zh') 'repair invalid config'
$fields=@{ Provider='openai_tts'; GsvBaseUrl=$root; GsvRefAudioPath='音声.wav'; GsvPromptText='こんにちは'
    GsvPromptLang='all_ja'; GsvTextLang='all_zh'; GsvSpeed=1.25; GsvTimeoutSec=60; GsvModel='test'; GsvVoice='voice'
    GsvGptWeightsPath='a.ckpt'; GsvSovitsWeightsPath='b.pth'; FallbackToSystem=$true }
try {
    Write-EchoVoiceConfig $tmpVoice ($fields+@{MemoryApiKey='discard'; Secret='discard'})
    $saved=Read-EchoVoiceConfig $tmpVoice
    foreach ($key in $fields.Keys) { Confirm-Voice ($saved.$key -eq $fields[$key]) "round trip $key" }
    Confirm-Voice ([IO.File]::ReadAllText($tmpVoice) -notmatch 'MemoryApiKey|Secret|discard') 'secrets excluded'
} finally { Remove-Item -LiteralPath $tmpVoice }

$cfg.GsvRefAudioPath='音声.wav'
$cfg.GsvPromptText='こんにちは'
$cfg.GsvSpeed=1.25
$cfg.TtsEnabled=$true
$cfg.Provider='openai_tts'
$r=New-EchoGsvRequest $cfg '你好' 'temporary'
Confirm-Voice ($r.Endpoint -eq "$($cfg.GsvBaseUrl)/v1/audio/speech" -and $r.Headers.Authorization -eq 'Bearer temporary' -and
    $r.BodyJson -ceq '{"model":"gpt-sovits","voice":"hayami_saori","input":"你好","speed":1.25,"response_format":"wav"}') 'OpenAI request'
$cfg.Provider='gsv_v1'
$r=New-EchoGsvRequest $cfg '你好'
Confirm-Voice ($r.Endpoint -eq "$($cfg.GsvBaseUrl)/" -and !$r.Headers.Count -and
    $r.BodyJson -ceq '{"text":"你好","text_language":"zh","refer_wav_path":"音声.wav","prompt_text":"こんにちは","prompt_language":"ja","speed":1.25}') 'v1 request'
$cfg.Provider='gsv_v2'
$r=New-EchoGsvRequest $cfg '你好'
$v2Body=$r.BodyJson | ConvertFrom-Json
$jp=(New-EchoGsvRequest $cfg 'お疲れさま。').BodyJson | ConvertFrom-Json
Confirm-Voice ($jp.text_lang -eq 'ja' -and $jp.prompt_lang -eq $cfg.GsvPromptLang) 'Japanese reply with an older voice profile'
Confirm-Voice ($r.OK -and $r.Method -eq 'POST' -and $r.Endpoint -eq "$($cfg.GsvBaseUrl)/tts" -and
    $v2Body.text -eq '你好' -and $v2Body.text_lang -eq 'zh' -and $v2Body.ref_audio_path -eq '音声.wav' -and
    $v2Body.prompt_text -eq 'こんにちは' -and $v2Body.prompt_lang -eq 'ja' -and $v2Body.speed_factor -eq 1.25 -and
    $v2Body.media_type -eq 'wav' -and $v2Body.streaming_mode -eq $false -and $v2Body.text_split_method -eq 'cut5') 'v2 request'

$v=New-EchoVoiceSession -Backend mock
try {
    foreach ($command in '使用早见沙织','切换gsv') {
        $reply=Invoke-EchoVoiceCommand $v $command
        Confirm-Voice ($reply.Changed -and $reply.Action -eq 'provider_gsv' -and $v.Config.TtsEnabled -and
            (Invoke-EchoVoiceCommand $v '语音状态').Text.Contains('GPT-SoVITS v2')) $command
        Confirm-Voice ((Start-EchoSpeech $v '测试').OK -and $v.Speaking -and !$v.Synthesizing -and
            $v.MockHttpRequests[-1].Endpoint -eq $r.Endpoint -and $v.MockSpokenLog[-1] -eq '测试') 'offline mock'
        $reply=Invoke-EchoVoiceCommand $v '切换系统语音'
        Confirm-Voice ($reply.Changed -and $reply.Action -eq 'provider_system' -and
            (Invoke-EchoVoiceCommand $v '语音状态').Text.Contains('本机语音')) 'switch to system'
    }
} finally { Close-EchoVoiceSession $v }

Initialize-EchoHttpAudioPlayer
if (!('EchoVoiceTestHandler' -as [type])) {
    Add-Type -ReferencedAssemblies System.dll,System.Net.Http.dll -TypeDefinition @'
using System;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

public class EchoVoiceTestHandler : HttpMessageHandler {
    public string Last, Previous, Body, Auth;
    public bool Delay, Fail;
    public ManualResetEventSlim Waiting = new ManualResetEventSlim();
    public ManualResetEventSlim Cancelled = new ManualResetEventSlim();
    public static byte[] Wave = new byte[] {
        82,73,70,70,38,0,0,0,87,65,86,69,102,109,116,32,16,0,0,0,
        1,0,1,0,64,31,0,0,128,62,0,0,2,0,16,0,100,97,116,97,2,0,0,0,200,0
    };
    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage req, CancellationToken token) {
        Previous = Last;
        Last = req.Method+" "+req.RequestUri.PathAndQuery;
        Body = req.Content == null ? "" : await req.Content.ReadAsStringAsync().ConfigureAwait(false);
        Auth = Convert.ToString(req.Headers.Authorization);
        if (Delay) {
            Waiting.Set();
            try { await Task.Delay(-1,token).ConfigureAwait(false); }
            catch (OperationCanceledException) { Cancelled.Set(); throw; }
        }
        if (Fail) return new HttpResponseMessage(HttpStatusCode.InternalServerError) {
            Content = new StringContent("参考音频不存在"+new string('x',200))
        };
        return new HttpResponseMessage(HttpStatusCode.OK) { Content = new ByteArrayContent(Wave) };
    }
}
'@
}
function Wait-EchoTestSpeech($Session) {
    $watch=[diagnostics.stopwatch]::StartNew()
    while ($Session.Synthesizing -and $watch.ElapsedMilliseconds -lt 5000) {
        Start-Sleep -Milliseconds 10
        $null=Sync-EchoVoiceState $Session
    }
    Confirm-Voice (!$Session.Synthesizing) 'async event deadline'
}
$wave=[EchoVoiceTestHandler]::Wave
Confirm-Voice (([EchoHttpAudioPlayer]::LipLevels($wave))[0] -eq 200) 'PCM amplitude before output gain'
Confirm-Voice ([EchoHttpAudioPlayer]::ScaleWave($wave,50)[44] -eq 100 -and $wave[44] -eq 200) 'PCM volume on copy'
$handler=[EchoVoiceTestHandler]::new()
$client=[Net.Http.HttpClient]::new($handler)
$v=New-EchoVoiceSession $cfg -Backend mock -HttpClient $client
try {
    $v.MemoryApiKey='temporary'
    $first=Start-EchoSpeech $v '**你好**'
    Confirm-Voice ($first.OK -and $v.Synthesizing -and !$v.Speaking) "synthesis starts $($v.LastError)"
    Wait-EchoTestSpeech $v
    Confirm-Voice ($v.Speaking -and $handler.Last -ceq 'POST /tts' -and $handler.Body -ceq $r.BodyJson -and
        $handler.Auth -ceq 'Bearer temporary') 'async POST and playback event'
    $v.AudioEvents.Enqueue("D$($first.UtteranceId)")
    Confirm-Voice (!(Sync-EchoVoiceState $v).Speaking -and !$v.CurrentText) 'audio completion'
    $handler.Delay=$true
    $old=Start-EchoSpeech $v '延迟'
    Confirm-Voice ($handler.Waiting.Wait(5000) -and (Stop-EchoSpeech $v) -and $handler.Cancelled.Wait(5000) -and
        !$v.Synthesizing -and !$v.ActiveHttpHandle) 'cancel pending HTTP'
    $handler.Delay=$false
    $null=Start-EchoSpeech $v '新请求'
    Wait-EchoTestSpeech $v
    $v.AudioEvents.Enqueue("D$($old.UtteranceId)")
    $v.AudioEvents.Enqueue("E$($old.UtteranceId)|stale")
    Confirm-Voice ((Sync-EchoVoiceState $v).Speaking -and $v.CurrentText -eq '新请求' -and !$v.LastError) 'ignore late HTTP events'
    $handler.Fail=$true
    Confirm-Voice ((Start-EchoSpeech $v '失败').Interrupted) 'replace playback'
    Wait-EchoTestSpeech $v
    Confirm-Voice (!$v.Speaking -and !$v.CurrentText -and $v.LastError -match '500.*参考音频' -and $v.LastError.Length -le 160) 'HTTP failure'
    $handler.Fail=$false
    $v.Config.GsvBaseUrl="$root/tts"
    $weights=Set-EchoGsvWeights $v 'a b/x.ckpt' 'c+d&y.pth'
    Confirm-Voice ($weights.OK -and $handler.Previous -eq 'GET /proxy/set_gpt_weights?weights_path=a%20b%2Fx.ckpt' -and
        $handler.Last -eq 'GET /proxy/set_sovits_weights?weights_path=c%2Bd%26y.pth') 'encoded weights'
    $v.Config.MicEnabled=$true
    $handler.Delay=$true
    $null=Start-EchoSpeech $v '打断'
    Confirm-Voice ((Start-EchoPushToTalk $v).OK -and !$v.Synthesizing -and !$v.Speaking) 'barge in during synthesis'
    $null=Cancel-EchoPushToTalk $v
    $v.Config.GsvBaseUrl='http://example.com'
    Confirm-Voice ((Start-EchoSpeech $v '拒绝').Reason -eq 'invalid_endpoint' -and $v.LastError) 'invalid runtime URL'
} finally {
    Close-EchoVoiceSession $v
    $client.Dispose()
}

# SAPI viseme mapping and unified mouthTrack generation (both system visemes and text fallback).
Confirm-Voice ((ConvertTo-EchoSapiViseme 0) -ceq 'sil' -and (ConvertTo-EchoSapiViseme 2) -ceq 'a' -and
    (ConvertTo-EchoSapiViseme 6) -ceq 'i' -and (ConvertTo-EchoSapiViseme 7) -ceq 'u' -and
    (ConvertTo-EchoSapiViseme 4) -ceq 'e' -and (ConvertTo-EchoSapiViseme 8) -ceq 'o' -and
    (ConvertTo-EchoSapiViseme 21) -ceq 'mbp' -and (ConvertTo-EchoSapiViseme 18) -ceq 'fv') 'SAPI viseme mapping'
$lipSession=New-EchoVoiceSession -Backend 'mock'
try {
    $rLip=Start-EchoSpeech $lipSession 'お疲れさま。少し休もうね。' -Force
    $t0=Get-EchoMouthTrack $lipSession
    Confirm-Voice ($t0 -and $t0.text -eq 'お疲れさま。少し休もうね。' -and $t0.startedMs -gt 0 -and !$t0.Contains('cues')) 'text mouthTrack without visemes'
    $lipSession.VisemeQueue.Enqueue("$($rLip.UtteranceId)|0.050|0.120|o")
    $lipSession.VisemeQueue.Enqueue("$($rLip.UtteranceId)|0.170|0.060|mbp")
    $lipSession.VisemeQueue.Enqueue("$($rLip.UtteranceId)|0.230|0.140|a")
    $null=Sync-EchoVoiceState $lipSession
    $t1=Get-EchoMouthTrack $lipSession
    Confirm-Voice ($t1.cues.Count -eq 3 -and $t1.cues[1].v -ceq 'mbp' -and $t1.cues[2].v -ceq 'a') 'SAPI viseme cues queued into mouthTrack'
    $null=Stop-EchoSpeech $lipSession
    Confirm-Voice ($null -eq (Get-EchoMouthTrack $lipSession) -and $lipSession.SystemVisemes.Count -eq 0) 'mouthTrack cleared on stop'
} finally { Close-EchoVoiceSession $lipSession }

# Local persona_ja Japanese dual-voice tests (no audio device, no network port).
$pCfg=Repair-EchoVoiceConfig @{ Provider='persona_ja'; PersonaVoiceDir=' C:\voices\ja '; TtsEnabled=$true; AutoSpeak=$true }
Confirm-Voice ($pCfg.Provider -ceq 'persona_ja' -and $pCfg.PersonaVoiceDir -ceq 'C:\voices\ja' -and $pCfg.TtsEnabled -and $pCfg.AutoSpeak) 'persona_ja config'
$tmpPersonaCfg=Join-Path ([IO.Path]::GetTempPath()) "$([guid]::NewGuid()).json"
try {
    Write-EchoVoiceConfig $tmpPersonaCfg $pCfg
    $savedPersonaCfg=Read-EchoVoiceConfig $tmpPersonaCfg
    Confirm-Voice ($savedPersonaCfg.Provider -ceq 'persona_ja' -and $savedPersonaCfg.PersonaVoiceDir -ceq 'C:\voices\ja') 'persona_ja config round trip'
} finally {
    if (Test-Path -LiteralPath $tmpPersonaCfg) { Remove-Item -LiteralPath $tmpPersonaCfg }
}
Confirm-Voice ((Get-EchoPersonaVoiceSpec 'claude').Speed -eq 0.95 -and (Get-EchoPersonaVoiceSpec 'kurisu').Speed -eq 1.0 -and $null -eq (Get-EchoPersonaVoiceSpec 'other')) 'persona voice specs'

$fakePack=Join-Path ([IO.Path]::GetTempPath()) "echo-voice-ja-$([guid]::NewGuid())"
try {
    [void][IO.Directory]::CreateDirectory((Join-Path $fakePack 'GPT-SoVITS'))
    [void][IO.Directory]::CreateDirectory((Join-Path $fakePack 'cpu\Scripts'))
    [IO.File]::WriteAllText((Join-Path $fakePack 'cpu\Scripts\python.exe'),'stub')
    $claudeRaw='やったね！　ここまで頑張ったかいがあったね。'
    $kurisuRaw='今日はどの課題から取りかかる？　ノートを広げて。一緒に見てあげる。'
    foreach ($who in 'claude','kurisu') {
        $pDir=Join-Path $fakePack $who
        $refDir=Join-Path $pDir 'reference'
        $linesDir=Join-Path $pDir 'lines'
        [void][IO.Directory]::CreateDirectory($refDir)
        [void][IO.Directory]::CreateDirectory($linesDir)
        [IO.File]::WriteAllText((Join-Path $pDir 'm.ckpt'),'ckpt')
        [IO.File]::WriteAllText((Join-Path $pDir 'm.pth'),'pth')
        [IO.File]::WriteAllText((Join-Path $pDir 'local.yaml'),'custom: {}')
        [IO.File]::WriteAllBytes((Join-Path $refDir 'reference.wav'),$wave)
        [IO.File]::WriteAllText((Join-Path $refDir 'reference.txt'),'こんにちは')
    }
    $claudeWav=Join-Path $fakePack "claude\lines\v1-$(Get-EchoPersonaLineHash $claudeRaw).wav"
    $kurisuWav=Join-Path $fakePack "kurisu\lines\v1-$(Get-EchoPersonaLineHash $kurisuRaw).wav"
    [IO.File]::WriteAllBytes($claudeWav,$wave)
    [IO.File]::WriteAllBytes($kurisuWav,$wave)

    $packInfo=Resolve-EchoPersonaVoicePack -RootDir $fakePack
    Confirm-Voice ($packInfo.OK -and $packInfo.Accelerator -eq 'cpu' -and $packInfo.ReadyPersonas.Count -eq 2 -and $packInfo.CachedCounts['claude'] -eq 1 -and $packInfo.CachedCounts['kurisu'] -eq 1) 'resolve fake persona voice pack'
    # When gpu venv is present alongside cpu venv, prefer gpu automatically.
    [void][IO.Directory]::CreateDirectory((Join-Path $fakePack 'gpu\Scripts'))
    [IO.File]::WriteAllText((Join-Path $fakePack 'gpu\Scripts\python.exe'),'stub')
    $gpuPackInfo=Resolve-EchoPersonaVoicePack -RootDir $fakePack
    Confirm-Voice ($gpuPackInfo.OK -and $gpuPackInfo.Accelerator -eq 'gpu' -and $gpuPackInfo.PythonExe.EndsWith('gpu\Scripts\python.exe')) 'prefer gpu venv over cpu venv'
    Remove-Item -LiteralPath (Join-Path $fakePack 'gpu') -Recurse -Force
    Confirm-Voice (!(Resolve-EchoPersonaVoicePack -RootDir (Join-Path $fakePack 'missing')).OK) 'missing voice pack'
    Confirm-Voice (!(Resolve-EchoPersonaVoicePack -RootDir $fakePack -PersonaId 'unknown').OK) 'unsupported persona in pack'
    Confirm-Voice ((Find-EchoPersonaCachedLine $fakePack 'claude' $claudeRaw (Format-EchoSpeechText $claudeRaw)) -eq $claudeWav) 'cached line matches raw full-width space'
    Confirm-Voice ((Find-EchoPersonaCachedLine $fakePack 'claude' "$claudeRaw`n[ZH] 太棒啦！" (Format-EchoSpeechText "$claudeRaw`n[ZH] 太棒啦！")) -eq $claudeWav) 'cached line matches bilingual text with [ZH]'
    Confirm-Voice ((Find-EchoPersonaCachedLine $fakePack 'kurisu' $kurisuRaw (Format-EchoSpeechText $kurisuRaw)) -eq $kurisuWav) 'kurisu cached line matches raw full-width space'
    Confirm-Voice (!(Find-EchoPersonaCachedLine $fakePack '..\claude' $claudeRaw)) 'reject persona path traversal'

    $localSession=New-EchoVoiceSession $pCfg -Backend 'mock'
    try {
        $localSession.PersonaVoiceDirOverride=$fakePack
        $rClaude=Start-EchoSpeech $localSession $claudeRaw -PersonaId 'claude'
        Confirm-Voice ($rClaude.OK -and $localSession.Synthesizing -and $localSession.MockPersonaRequests[-1].Cached -and
            $localSession.MockPersonaRequests[-1].PersonaId -eq 'claude' -and $localSession.MockPersonaRequests[-1].Speed -eq 0.95) 'claude cached playback start'
        Wait-EchoTestSpeech $localSession
        $mtClaude=Get-EchoMouthTrack $localSession
        Confirm-Voice ($localSession.Speaking -and $localSession.SpeakingPersonaId -eq 'claude' -and
            $mtClaude -and $mtClaude.rate -eq 0.95 -and $mtClaude.levels[0] -eq 200) 'claude cached lip sync and speed'

        # Switching persona interrupts previous persona immediately and routes next utterance to kurisu.
        $switched=Set-EchoVoicePersona $localSession 'kurisu'
        Confirm-Voice ($switched -and !$localSession.Speaking -and !$localSession.Synthesizing -and
            $localSession.CurrentPersonaId -eq 'kurisu' -and !$localSession.SpeakingPersonaId) 'switch stops previous persona'

        $rKurisu=Start-EchoSpeech $localSession $kurisuRaw
        Confirm-Voice ($rKurisu.OK -and $localSession.MockPersonaRequests[-1].Cached -and
            $localSession.MockPersonaRequests[-1].PersonaId -eq 'kurisu' -and $localSession.MockPersonaRequests[-1].Speed -eq 1.0) 'kurisu cached playback start'
        Wait-EchoTestSpeech $localSession
        $localSession.AudioEvents.Enqueue("D$($rClaude.UtteranceId)")
        $mtKurisu=Get-EchoMouthTrack $localSession
        Confirm-Voice ((Sync-EchoVoiceState $localSession).Speaking -and $localSession.SpeakingPersonaId -eq 'kurisu' -and
            $mtKurisu -and $mtKurisu.rate -eq 1.0 -and $mtKurisu.levels[0] -eq 200) 'kurisu lip sync ignores stale claude completion'
        $localSession.AudioEvents.Enqueue("D$($rKurisu.UtteranceId)")
        Confirm-Voice (!(Sync-EchoVoiceState $localSession).Speaking -and !$localSession.SpeakingPersonaId) 'kurisu completion clears state'

        # Verify local pipe worker protocol, stderr draining, persona routing, and cancellation if python is present.
        $realPack=Resolve-EchoPersonaVoicePack
        $pyExe=if ($realPack.OK) { $realPack.PythonExe } else { (Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source) }
        if ($pyExe -and [IO.File]::Exists($pyExe)) {
            $mockWorkerScript=Join-Path $fakePack 'mock_worker.py'
            $mockLogPath=Join-Path $fakePack 'worker.log'
            $waveB64=[Convert]::ToBase64String($wave)
            @"
import sys, base64, time
from pathlib import Path
log = Path(r'$mockLogPath')
wave = '$waveB64'
for line in sys.stdin:
    line = line.strip()
    if not line: continue
    who, b64 = line.split('|', 1)
    text = base64.b64decode(b64).decode('utf-8')
    with log.open('a', encoding='utf-8') as f:
        f.write(f'{who}:{text}\n')
    # Emit >8KB stderr to verify async stderr draining never deadlocks.
    sys.stderr.write(('x' * 512 + '\n') * 20)
    sys.stderr.flush()
    if 'SLOW' in text:
        time.sleep(5)
    sys.stdout.write(wave + '\n')
    sys.stdout.flush()
"@ | Set-Content -LiteralPath $mockWorkerScript -Encoding UTF8
            $localSession.LocalWorker=[EchoLocalSpeechWorker]::new($pyExe,$mockWorkerScript,$fakePack)
            $localSession.LocalWorker.CancelKillGraceMs=150
            $rDynClaude=Start-EchoSpeech $localSession 'こんにちは、クロード。' -PersonaId 'claude'
            Confirm-Voice ($rDynClaude.OK -and !$localSession.MockPersonaRequests[-1].Cached) 'dynamic worker request claude'
            Wait-EchoTestSpeech $localSession
            Confirm-Voice ($localSession.Speaking -and $localSession.SpeakingPersonaId -eq 'claude' -and (Get-EchoMouthTrack $localSession).levels[0] -eq 200) 'dynamic worker claude audio'
            $rDynKurisu=Start-EchoSpeech $localSession '実験開始よ。' -PersonaId 'kurisu'
            Confirm-Voice ($rDynKurisu.OK -and $rDynKurisu.Interrupted) 'dynamic worker switch interrupts claude'
            Wait-EchoTestSpeech $localSession
            Confirm-Voice ($localSession.Speaking -and $localSession.SpeakingPersonaId -eq 'kurisu') 'dynamic worker kurisu audio'
            $null=Start-EchoSpeech $localSession 'SLOW' -PersonaId 'claude'
            Start-Sleep -Milliseconds 120
            Confirm-Voice ((Stop-EchoSpeech $localSession) -and !$localSession.Synthesizing -and !$localSession.Speaking) 'cancel slow local worker synthesis'
            $logLines=@(Get-Content -LiteralPath $mockLogPath -Encoding UTF8)
            Confirm-Voice ($logLines[0] -eq 'claude:こんにちは、クロード。' -and $logLines[1] -eq 'kurisu:実験開始よ。') 'local pipe worker received exact persona and text'
        }
    } finally { Close-EchoVoiceSession $localSession }

    $cmdSession=New-EchoVoiceSession -Backend 'mock'
    try {
        $cmdRes=Invoke-EchoVoiceCommand $cmdSession '使用角色日语'
        Confirm-Voice ($cmdRes.Changed -and $cmdRes.Action -eq 'provider_persona_ja' -and $cmdSession.Config.Provider -eq 'persona_ja' -and
            $cmdSession.Config.TtsEnabled -and $cmdSession.Config.AutoSpeak) 'persona_ja voice command'
        Confirm-Voice ((Invoke-EchoVoiceCommand $cmdSession '语音状态').Text.Contains('角色日语')) 'persona_ja status label'
        $null=Invoke-EchoVoiceCommand $cmdSession '朗读 実験開始よ' '' 'kurisu'
        Confirm-Voice ($cmdSession.SpeakingPersonaId -eq 'kurisu' -and $cmdSession.MockPersonaRequests[-1].PersonaId -eq 'kurisu') 'read command passes persona'
    } finally { Close-EchoVoiceSession $cmdSession }
} finally {
    if (Test-Path -LiteralPath $fakePack) { Remove-Item -LiteralPath $fakePack -Recurse -Force -ErrorAction SilentlyContinue }
}

'Echo Voice Core OK'
