# Optional local speech and push-to-talk. No WPF dependency.
Set-StrictMode -Version Latest

function New-EchoVoiceConfig {
    return [pscustomobject]@{
        TtsEnabled=$false
        AutoSpeak=$false
        MicEnabled=$false
        VoiceName=''
        Rate=0
        Volume=85
        PushToTalkAutoSend=$true
        Culture='zh-CN'
    }
}

function Repair-EchoVoiceConfig($Config) {
    $clean=New-EchoVoiceConfig
    if ($Config -is [Collections.IDictionary]) { $Config=[pscustomobject]$Config }
    if ($Config -isnot [pscustomobject] -or $Config -is [array]) { return $clean }
    # Only copy known fields. In particular, never cast a nonempty string to a microphone permission.
    foreach ($key in $clean.PSObject.Properties.Name) {
        if (!$Config.PSObject.Properties[$key]) { continue }
        $value=$Config.$key
        if ($clean.$key -is [bool]) {
            if ($value -is [bool]) { $clean.$key=$value }
        } elseif ($clean.$key -is [int]) {
            $n=0
            if ([int]::TryParse([string]$value,[ref]$n)) {
                if ($key -eq 'Rate') { $clean.Rate=[math]::Max(-10,[math]::Min(10,$n)) }
                else { $clean.Volume=[math]::Max(0,[math]::Min(100,$n)) }
            }
        } elseif ($value -is [string] -and $value.Trim()) {
            if ($key -eq 'VoiceName') { $clean.VoiceName=$value.Trim() }
            else {
                try { $clean.Culture=[Globalization.CultureInfo]::GetCultureInfo($value.Trim()).Name } catch {}
            }
        }
    }
    return $clean
}

function Read-EchoVoiceConfig([string]$Path="$env:LOCALAPPDATA\EchoDesktop\voice.json") {
    try {
        if ([IO.File]::Exists($Path)) {
            $json=[IO.File]::ReadAllText($Path,[Text.UTF8Encoding]::new($false,$true))
            if ($json.TrimStart().StartsWith('{')) {
                return Repair-EchoVoiceConfig (ConvertFrom-Json -InputObject $json -ErrorAction Stop)
            }
        }
    } catch {}
    return New-EchoVoiceConfig
}

function Write-EchoVoiceConfig([string]$Path="$env:LOCALAPPDATA\EchoDesktop\voice.json",$Config) {
    if (!$Path) { return }
    $json=Repair-EchoVoiceConfig $Config | ConvertTo-Json
    $Path=[IO.Path]::GetFullPath($Path)
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    $tmp="$Path.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tmp,$json,[Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tmp,$Path,[System.Management.Automation.Language.NullString]::Value) }
        else { [IO.File]::Move($tmp,$Path) }
    } finally {
        if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
    }
}

function Format-EchoSpeechText([string]$Text,[int]$MaxLength=600) {
    if (!$Text -or $MaxLength -le 0) { return '' }
    $clean=$Text -replace '(?s)(~~~|```).*?(?:\1|$)',' '
    $clean=$clean -replace '!?\[([^\]]*)\]\((?:[^()]|\([^()]*\))*\)','$1'
    $clean=$clean -replace 'https?://[^\s<>，。！？；、]+',' '
    $clean=$clean -replace '(?m)^[ \t]*(?:#{1,6}|[-+*]|\d+[.)])\s+',''
    $clean=$clean -replace '[`*]+|__','' -replace '(?<!\w)_([^_]+)_(?!\w)','$1'
    $clean=($clean -replace '\s+',' ').Trim()
    if ($clean.Length -gt $MaxLength) {
        $clean=$clean.Substring(0,$MaxLength)
        if ([char]::IsHighSurrogate($clean[$clean.Length-1])) { $clean=$clean.Substring(0,$clean.Length-1) }
        $clean=($clean -replace '([\s，。！？；,.!?;])[^，。！？；,.!?;\s]*$','$1').TrimEnd()
    }
    if ($clean -notmatch '[\p{L}\p{N}]') { return '' }
    return $clean
}

function Get-EchoInstalledVoices {
    $synth=$null
    try {
        Add-Type -AssemblyName System.Speech -ErrorAction Stop
        $synth=[System.Speech.Synthesis.SpeechSynthesizer]::new()
        foreach ($voice in $synth.GetInstalledVoices()) {
            if (!$voice.Enabled) { continue }
            $info=$voice.VoiceInfo
            [pscustomobject]@{ Name=$info.Name; Culture=$info.Culture.Name; Gender=[string]$info.Gender; Enabled=$true }
        }
    } catch { return @() }
    finally { if ($synth) { $synth.Dispose() } }
}

function Select-EchoPreferredVoice($Voices,[string]$PreferredName='',[string]$Culture='zh-CN') {
    $first=$exact=$related=''
    $language=($Culture -split '-')[0]
    foreach ($voice in $Voices) {
        if (!$voice -or ($voice.PSObject.Properties['Enabled'] -and !$voice.Enabled)) { continue }
        if ($PreferredName -and $voice.Name -eq $PreferredName) { return $voice.Name }
        if (!$first) { $first=$voice.Name }
        if (!$exact -and $voice.Culture -eq $Culture) { $exact=$voice.Name }
        if (!$related -and ($voice.Culture -split '-')[0] -eq $language) { $related=$voice.Name }
    }
    if ($exact) { return $exact }
    if ($related) { return $related }
    return $first
}

# Speech callbacks run on threads without a PowerShell runspace. Keep them entirely in .NET.
function Initialize-EchoSpeechEvents {
    if ('EchoSpeechEvents' -as [type]) { return }
    Add-Type -AssemblyName System.Speech -ErrorAction Stop
    Add-Type -ReferencedAssemblies ([System.Speech.Synthesis.SpeechSynthesizer].Assembly.Location) -ErrorAction Stop -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Speech.Synthesis;
using System.Speech.Recognition;

public static class EchoSpeechEvents {
    public static Prompt Speak(SpeechSynthesizer synth, string text, int id, ConcurrentQueue<int> done) {
        var prompt = new Prompt(text);
        EventHandler<SpeakCompletedEventArgs> handler = null;
        handler = (sender, e) => {
            if (e.Prompt != prompt) return;
            synth.SpeakCompleted -= handler;
            done.Enqueue(e.Error == null ? id : -id);
        };
        synth.SpeakCompleted += handler;
        try { synth.SpeakAsync(prompt); }
        catch { synth.SpeakCompleted -= handler; throw; }
        return prompt;
    }

    public static void Listen(SpeechRecognitionEngine engine, ConcurrentQueue<string> queue) {
        engine.SpeechHypothesized += (s,e) => queue.Enqueue("P" + e.Result.Text);
        engine.SpeechRecognized += (s,e) => queue.Enqueue("F" + e.Result.Text);
        engine.RecognizeCompleted += (s,e) => queue.Enqueue("X");
    }
}
'@
}

function New-EchoVoiceSession {
    param(
        $Config=(New-EchoVoiceConfig),
        [ValidateSet('system','mock')][string]$Backend='system',
        [scriptblock]$MockSpeakHandler=$null,
        [scriptblock]$MockRecognizeHandler=$null
    )
    return [pscustomobject]@{
        Config=Repair-EchoVoiceConfig $Config
        Backend=$Backend
        Speaking=$false
        Listening=$false
        CurrentText=''
        UtteranceId=0
        InterruptCount=0
        PartialTranscript=''
        LastTranscript=''
        LastError=''
        Disposed=$false
        Prompt=$null
        Synth=$null
        Recognizer=$null
        Completed=[Collections.Concurrent.ConcurrentQueue[int]]::new()
        Events=[Collections.Concurrent.ConcurrentQueue[string]]::new()
        FinalText=''
        Hypothesis=''
        MockSpeakHandler=$MockSpeakHandler
        MockRecognizeHandler=$MockRecognizeHandler
        MockSpokenLog=[Collections.ArrayList]::new()
        MockPendingTranscript=''
        MockMicOpens=0
        MockCancels=0
    }
}

function Start-EchoSpeech($Session,[string]$Text,[switch]$Force) {
    $result=[pscustomobject]@{ OK=$false; Reason=''; Interrupted=$false; UtteranceId=0 }
    if ($Session.Disposed) { $result.Reason='disposed'; return $result }
    if (!$Force -and !$Session.Config.TtsEnabled) { $result.Reason='tts_disabled'; return $result }
    $clean=Format-EchoSpeechText $Text
    if (!$clean) { $result.Reason='empty'; return $result }
    if ($Session.Speaking) { $result.Interrupted=Stop-EchoSpeech $Session -CountInterrupt }
    $Session.UtteranceId++
    $result.UtteranceId=$Session.UtteranceId
    $Session.Speaking=$true
    $Session.CurrentText=$clean
    $Session.LastError=''
    try {
        if ($Session.Backend -eq 'mock') {
            [void]$Session.MockSpokenLog.Add($clean)
            if ($Session.MockSpeakHandler) { $null=& $Session.MockSpeakHandler $clean $Session }
        } else {
            Initialize-EchoSpeechEvents
            if (!$Session.Synth) { $Session.Synth=[System.Speech.Synthesis.SpeechSynthesizer]::new() }
            $cfg=$Session.Config
            $name=Select-EchoPreferredVoice @(Get-EchoInstalledVoices) $cfg.VoiceName $cfg.Culture
            if ($name) { $Session.Synth.SelectVoice($name) }
            $Session.Synth.Rate=$cfg.Rate
            $Session.Synth.Volume=$cfg.Volume
            $Session.Prompt=[EchoSpeechEvents]::Speak($Session.Synth,$clean,$Session.UtteranceId,$Session.Completed)
        }
        $result.OK=$true
    } catch {
        $Session.Speaking=$false
        $Session.CurrentText=''
        $Session.LastError='无法朗读，请检查系统语音和音频输出设备。'
        $result.Reason='tts_unavailable'
    }
    return $result
}

function Stop-EchoSpeech($Session,[switch]$CountInterrupt) {
    if (!$Session.Speaking) { return $false }
    $Session.Speaking=$false
    $Session.CurrentText=''
    $Session.InterruptCount++
    if ($Session.Backend -eq 'mock') { $Session.MockCancels++ }
    elseif ($Session.Synth) {
        try { $Session.Synth.SpeakAsyncCancelAll() }
        catch {
            $Session.LastError='无法停止朗读。'
            try { $Session.Synth.Dispose() } catch {}
            $Session.Synth=$null
        }
    }
    return $true
}

function Complete-EchoMockSpeech($Session,[int]$UtteranceId=0) {
    if ($Session.Backend -eq 'mock' -and (!$UtteranceId -or $UtteranceId -eq $Session.UtteranceId)) {
        $Session.Speaking=$false
        $Session.CurrentText=''
    }
}

function Start-EchoPushToTalk($Session) {
    if ($Session.Config.MicEnabled -isnot [bool] -or !$Session.Config.MicEnabled) {
        return [pscustomobject]@{ OK=$false; Reason='mic_disabled'; Text='麦克风默认关闭。请先在「语音」抽屉启用麦克风后再按键说话。' }
    }
    if ($Session.Disposed) { return [pscustomobject]@{ OK=$false; Reason='disposed'; Text='语音会话已关闭。' } }
    if ($Session.Speaking) { $null=Stop-EchoSpeech $Session -CountInterrupt }
    if ($Session.Listening) { return [pscustomobject]@{ OK=$true; AlreadyListening=$true } }
    $Session.LastError=''
    $Session.FinalText=$Session.Hypothesis=$Session.PartialTranscript=$Session.MockPendingTranscript=''
    # A fresh queue isolates late callbacks from a released microphone.
    $Session.Events=[Collections.Concurrent.ConcurrentQueue[string]]::new()
    try {
        if ($Session.Backend -eq 'mock') {
            $Session.MockMicOpens++
        } else {
            Initialize-EchoSpeechEvents
            $installed=[System.Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers()
            if (!$installed.Count) { throw '未安装语音识别器。' }
            $selected=$installed[0]
            foreach ($info in $installed) {
                if ($info.Culture.Name -eq $Session.Config.Culture) { $selected=$info; break }
            }
            $engine=[System.Speech.Recognition.SpeechRecognitionEngine]::new($selected)
            $Session.Recognizer=$engine
            $engine.LoadGrammar([System.Speech.Recognition.DictationGrammar]::new())
            $engine.SetInputToDefaultAudioDevice()
            [EchoSpeechEvents]::Listen($engine,$Session.Events)
            $engine.RecognizeAsync([System.Speech.Recognition.RecognizeMode]::Multiple)
        }
        $Session.Listening=$true
        return [pscustomobject]@{ OK=$true; AlreadyListening=$false }
    } catch {
        $null=Cancel-EchoPushToTalk $Session
        $Session.LastError='无法使用麦克风，请检查录音设备、麦克风权限和系统语音识别语言包。'
        return [pscustomobject]@{ OK=$false; Reason='mic_unavailable'; Text=$Session.LastError }
    }
}

function Receive-EchoTranscript($Session) {
    $item=''
    while ($Session.Events.TryDequeue([ref]$item)) {
        if ($item -eq 'X') {
            if ($Session.Listening) {
                Close-EchoRecognizer $Session
                $Session.LastError='语音识别已中断，请检查麦克风后重试。'
            }
            continue
        }
        $body=$item.Substring(1).Trim()
        if ($item.StartsWith('F')) {
            $Session.FinalText=($Session.FinalText+' '+$body).Trim()
            $Session.Hypothesis=''
        } else { $Session.Hypothesis=$body }
    }
    $Session.PartialTranscript=($Session.FinalText+' '+$Session.Hypothesis).Trim()
}

function Push-EchoMockTranscript($Session,[string]$Text,[switch]$Final) {
    if ($Session.Backend -ne 'mock' -or !$Session.Listening) { return }
    $kind=if ($Final) { 'F' } else { 'P' }
    $Session.Events.Enqueue($kind+$Text)
    Receive-EchoTranscript $Session
    $Session.MockPendingTranscript=$Session.PartialTranscript
}

function Close-EchoRecognizer($Session,[switch]$Cancel) {
    $Session.Listening=$false
    $engine=$Session.Recognizer
    $Session.Recognizer=$null
    if (!$engine) { return }
    try {
        if ($Cancel) { $engine.RecognizeAsyncCancel() }
        else { $engine.RecognizeAsyncStop() }
    } catch { $Session.LastError='语音识别已停止。' }
    finally {
        try { $engine.SetInputToNull() } catch {}
        try { $engine.Dispose() } catch { $Session.LastError='无法释放录音设备。' }
    }
}

function Stop-EchoPushToTalk($Session) {
    $active=$Session.Listening
    Close-EchoRecognizer $Session
    Receive-EchoTranscript $Session
    $text=$Session.PartialTranscript
    if ($Session.Backend -eq 'mock' -and $active) {
        $text=$Session.MockPendingTranscript
        if ($Session.MockRecognizeHandler) {
            try { $text=[string](& $Session.MockRecognizeHandler $Session) }
            catch { $Session.LastError='模拟语音识别失败。' }
        }
    }
    $Session.LastTranscript=$text.Trim()
    $Session.FinalText=$Session.Hypothesis=$Session.PartialTranscript=$Session.MockPendingTranscript=''
    return [pscustomobject]@{ OK=$true; Transcript=$Session.LastTranscript; Empty=(!$Session.LastTranscript) }
}

function Cancel-EchoPushToTalk($Session) {
    Close-EchoRecognizer $Session -Cancel
    $Session.Events=[Collections.Concurrent.ConcurrentQueue[string]]::new()
    $Session.FinalText=$Session.Hypothesis=$Session.PartialTranscript=$Session.MockPendingTranscript=''
    return [pscustomobject]@{ OK=$true; Cancelled=$true }
}

function Get-EchoVoiceStatus($Session) {
    $cfg=$Session.Config
    return [pscustomobject]@{
        TtsEnabled=$cfg.TtsEnabled; AutoSpeak=$cfg.AutoSpeak; MicEnabled=$cfg.MicEnabled
        Speaking=$Session.Speaking; Listening=$Session.Listening
        VoiceName=$cfg.VoiceName; Rate=$cfg.Rate; Volume=$cfg.Volume
        InterruptCount=$Session.InterruptCount; CurrentText=$Session.CurrentText
        PartialTranscript=$Session.PartialTranscript; LastTranscript=$Session.LastTranscript; LastError=$Session.LastError
    }
}

function Sync-EchoVoiceState($Session) {
    if ($Session.Backend -eq 'system') {
        $id=0
        while ($Session.Completed.TryDequeue([ref]$id)) {
            if ($Session.Speaking -and [math]::Abs($id) -eq $Session.UtteranceId) {
                if ($id -lt 0) { $Session.LastError='朗读失败，请检查音频输出设备。' }
                $Session.Speaking=$false
                $Session.CurrentText=''
            }
        }
        # Ready before the new prompt starts can belong to the previous cancellation.
        if ($Session.Speaking -and $Session.Synth) {
            if ($Session.Synth.State -eq 'Ready' -and $Session.Prompt.IsCompleted) {
                $Session.Speaking=$false
                $Session.CurrentText=''
            }
        }
        Receive-EchoTranscript $Session
    }
    return Get-EchoVoiceStatus $Session
}

function Close-EchoVoiceSession($Session) {
    $null=Stop-EchoSpeech $Session
    $null=Cancel-EchoPushToTalk $Session
    if ($Session.Synth) {
        try { $Session.Synth.Dispose() } catch {}
        $Session.Synth=$null
    }
    $Session.Disposed=$true
}

function Invoke-EchoVoiceCommand($Session,[string]$Message,[string]$LastReply='') {
    $cfg=$Session.Config
    $changed=$false
    switch -Regex ($Message.Trim()) {
        '^(?:语音状态|查看语音|语音设置)$' {
            $action='status'
            $voice=if ($cfg.VoiceName) { $cfg.VoiceName } else { '系统自动选择' }
            $flag=@('关','开')
            $text='语音合成：{0}，自动朗读：{1}，麦克风：{2}，声音：{3}，语速：{4}，音量：{5}%，正在朗读：{6}，正在聆听：{7}。' -f
                $flag[[int]$cfg.TtsEnabled],$flag[[int]$cfg.AutoSpeak],$flag[[int]$cfg.MicEnabled],$voice,
                $cfg.Rate,$cfg.Volume,$flag[[int]$Session.Speaking],$flag[[int]$Session.Listening]
            break
        }
        '^(?:开启|打开)(?:语音|语音合成|朗读)$' {
            $cfg.TtsEnabled=$cfg.AutoSpeak=$changed=$true
            $action='tts_on'; $text='已开启自动朗读。'
            break
        }
        '^(?:关闭|禁用)(?:语音|语音合成|朗读)$' {
            $null=Stop-EchoSpeech $Session
            $cfg.TtsEnabled=$cfg.AutoSpeak=$false
            $changed=$true
            $action='tts_off'; $text='已关闭朗读。'
            break
        }
        '^(?:停止朗读|停止说话|闭嘴|别说了|语音静音)$' {
            $null=Stop-EchoSpeech $Session
            $action='stop_speech'; $text='已停止朗读。'
            break
        }
        '^(?:开启|打开|允许)麦克风$' {
            $cfg.MicEnabled=$changed=$true
            $action='mic_on'; $text='已启用麦克风，仅在按住说话时录音。'
            break
        }
        '^(?:关闭|禁用)麦克风$' {
            $null=Cancel-EchoPushToTalk $Session
            $cfg.MicEnabled=$false
            $changed=$true
            $action='mic_off'; $text='已关闭麦克风。'
            break
        }
        '^(?:朗读|读一下|念一下)(?:\s+(?<body>.+))?$' {
            $action='speak'
            $body=if ($Matches['body']) { $Matches['body'] } else { $LastReply }
            $result=Start-EchoSpeech $Session $body -Force
            $text=if ($result.OK) { '正在朗读。' } elseif ($Session.LastError) { $Session.LastError } else { '没有可朗读的内容。' }
            break
        }
        default { return $null }
    }
    return [pscustomobject]@{ Handled=$true; Changed=$changed; Action=$action; Text=$text }
}
