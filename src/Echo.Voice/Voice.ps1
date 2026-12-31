# Optional system, local persona Japanese, and HTTP speech and push-to-talk. No WPF dependency.
Set-StrictMode -Version Latest
$script:EchoVoiceScriptDir=$PSScriptRoot

function New-EchoVoiceConfig {
    return [pscustomobject]@{
        TtsEnabled=$false
        AutoSpeak=$false
        MicEnabled=$false
        Provider='system'
        PersonaVoiceDir=''
        GsvBaseUrl='http://127.0.0.1:9880'
        GsvRefAudioPath=''
        GsvPromptText=''
        GsvPromptLang='ja'
        GsvTextLang='zh'
        GsvSpeed=1.0
        GsvParallelInfer=$false
        GsvTopK=15
        GsvTopP=1.0
        GsvTemperature=1.0
        GsvEmotionRefs=[ordered]@{}
        GsvGptWeightsPath=''
        GsvSovitsWeightsPath=''
        GsvModel='gpt-sovits'
        GsvVoice='hayami_saori'
        GsvTimeoutSec=25
        FallbackToSystem=$false
        VoiceName=''
        Rate=0
        Volume=85
        PushToTalkAutoSend=$true
        Culture='zh-CN'
    }
}

function Get-EchoGsvPreset([ValidateSet('hayami_saori')][string]$Name='hayami_saori') {
    $cfg=New-EchoVoiceConfig
    $cfg.Provider='gsv_v2'
    $cfg.GsvTextLang='ja'
    return $cfg | Select-Object Provider,GsvBaseUrl,GsvPromptLang,GsvTextLang,GsvSpeed,GsvVoice,GsvModel
}

function Resolve-EchoVoiceEndpoint([string]$BaseUrl,[string]$Provider='gsv_v2') {
    $value=$BaseUrl.Trim()
    $uri=$null
    if ($value -match '[\s\\?#]' -or ![uri]::TryCreate($value,[UriKind]::Absolute,[ref]$uri) -or
        !$uri.Host -or $uri.UserInfo -or ($uri.Scheme -ne 'https' -and
        $value -notmatch '^http://(?:localhost|127\.0\.0\.1|\[::1\])(?::[0-9]+)?(?:/|$)')) {
        return [pscustomobject]@{ OK=$false; Error='请使用 HTTPS 或本机回环 HTTP 地址，不要包含凭据、查询参数或片段。' }
    }
    $path=$uri.AbsolutePath.TrimEnd('/')
    $origin=$uri.GetLeftPart([UriPartial]::Authority)
    # Windows PowerShell can expand ::1 to eight groups. Keep the allowlisted spelling.
    if ($value -match '^https?://\[::1\]') { $origin=$origin.Replace($uri.Host,'[::1]') }
    switch ($Provider) {
        'gsv_v2' {
            if ($path -notmatch '/tts$') { $path+='/tts' }
            $prefix=$path -replace '/tts$',''
        }
        'gsv_v1' { $prefix=$path; $path=$uri.AbsolutePath }
        'openai_tts' {
            if ($path -notmatch '/audio/speech$') {
                if ($path -notmatch '/v1$') { $path+='/v1' }
                $path+='/audio/speech'
            }
            $prefix=$path -replace '(/v1)?/audio/speech$',''
        }
        default { return [pscustomobject]@{ OK=$false; Error='未知语音服务。' } }
    }
    return [pscustomobject]@{ OK=$true; Endpoint=$origin+$path; RootUrl=$origin+$prefix; Error='' }
}

function Resolve-EchoGsvRef($Config,[string]$Emotion='') {
    $result=[pscustomobject]@{
        RefAudioPath=$Config.GsvRefAudioPath; PromptText=$Config.GsvPromptText
        PromptLang=$Config.GsvPromptLang; Speed=$Config.GsvSpeed; MatchedEmotion=''
    }
    # Direct callers can supply sparse entries before a settings round trip.
    $refs=Repair-EchoEmotionRefs $Config.GsvEmotionRefs
    $key=$Emotion.Trim().ToLowerInvariant()
    if (!$refs[$key] -or !$refs[$key].RefAudioPath) {
        if ($result.RefAudioPath) { return $result }
        $key='calm'
    }
    $entry=$refs[$key]
    if ($entry -and $entry.RefAudioPath) {
        $result.MatchedEmotion=$key
        $result.RefAudioPath=$entry.RefAudioPath
        if ($null -ne $entry.Speed) { $result.Speed=$entry.Speed }
        foreach ($field in 'PromptText','PromptLang') {
            if ($entry.$field) { $result.$field=$entry.$field }
        }
    }
    return $result
}

function New-EchoGsvRequest($Config,[string]$Text,[string]$MemoryApiKey='',[string]$Emotion='') {
    $url=Resolve-EchoVoiceEndpoint $Config.GsvBaseUrl $Config.Provider
    $req=[pscustomobject]@{ OK=$false; Endpoint=''; Method='POST'; BodyJson=''; MatchedEmotion=''; Headers=@{}; Error=$url.Error }
    if (!$url.OK) { return $req }
    $cfg=Repair-EchoVoiceConfig $Config
    # Older profiles used Chinese for all replies. Kana identifies Japanese
    # without changing the reference clip language or Chinese command readback.
    $textLang=if ($Text -match '[ぁ-ゖァ-ヺ]' -and $cfg.GsvTextLang -in 'zh','all_zh') { 'ja' } else { $cfg.GsvTextLang }
    $ref=Resolve-EchoGsvRef $cfg $Emotion
    $req.MatchedEmotion=$ref.MatchedEmotion
    switch ($cfg.Provider) {
        'gsv_v2' { $body=[ordered]@{
            text=$Text; text_lang=$textLang; ref_audio_path=$ref.RefAudioPath
            prompt_text=$ref.PromptText; prompt_lang=$ref.PromptLang; speed_factor=$ref.Speed
            parallel_infer=$cfg.GsvParallelInfer; batch_size=1; fragment_interval=0.25
            top_k=$cfg.GsvTopK; top_p=$cfg.GsvTopP; temperature=$cfg.GsvTemperature
            media_type='wav'; streaming_mode=$false; text_split_method='cut5'
        } }
        'gsv_v1' { $body=[ordered]@{
            text=$Text; text_language=$textLang; refer_wav_path=$ref.RefAudioPath
            prompt_text=$ref.PromptText; prompt_language=$ref.PromptLang; speed=$ref.Speed
        } }
        'openai_tts' { $body=[ordered]@{
            model=$cfg.GsvModel; voice=$cfg.GsvVoice; input=$Text; speed=$ref.Speed; response_format='wav'
        } }
    }
    if ($MemoryApiKey.Trim()) { $req.Headers.Authorization='Bearer '+$MemoryApiKey.Trim() }
    $req.BodyJson=ConvertTo-Json $body -Compress
    $req.Endpoint=$url.Endpoint
    $req.OK=$true
    return $req
}

function ConvertTo-EchoVoiceNumber($Value,[double]$Min,[double]$Max,$Default) {
    $n=0.0
    if ($Value -isnot [array] -and [double]::TryParse([string]$Value,'Float',[cultureinfo]::InvariantCulture,[ref]$n) -and
        ![double]::IsNaN($n) -and ![double]::IsInfinity($n)) {
        return [math]::Max($Min,[math]::Min($Max,$n))
    }
    return $Default
}

function Repair-EchoEmotionRefs($Refs) {
    $clean=[ordered]@{}
    if ($Refs -is [Collections.IDictionary]) { $Refs=[pscustomobject]$Refs }
    if ($Refs -isnot [pscustomobject]) { return $clean }
    foreach ($key in 'calm','smile','happy','shy','sad','angry','surprised','focus') {
        if (!$Refs.PSObject.Properties[$key]) { continue }
        $item=$Refs.$key
        if ($item -is [Collections.IDictionary]) { $item=[pscustomobject]$item }
        if ($item -isnot [pscustomobject]) { continue }
        $entry=[pscustomobject]@{ RefAudioPath=''; PromptText=''; PromptLang=''; Speed=$null }
        foreach ($field in 'RefAudioPath','PromptText','PromptLang') {
            if ($item.PSObject.Properties[$field] -and $item.$field -is [string]) {
                $entry.$field=$item.$field.Trim()
            }
        }
        if (!$entry.RefAudioPath) { continue }
        $entry.PromptLang=$entry.PromptLang.ToLowerInvariant()
        if ($entry.PromptLang -notin 'ja','zh','en','yue','ko','all_zh','all_ja','auto') { $entry.PromptLang='' }
        if ($item.PSObject.Properties['Speed']) {
            $entry.Speed=ConvertTo-EchoVoiceNumber $item.Speed 0.5 2.0 $null
        }
        $clean[$key]=$entry
    }
    return $clean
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
                elseif ($key -eq 'GsvTimeoutSec') { $clean.GsvTimeoutSec=[math]::Max(5,[math]::Min(120,$n)) }
                elseif ($key -eq 'GsvTopK') { $clean.GsvTopK=[math]::Max(1,[math]::Min(100,$n)) }
                else { $clean.Volume=[math]::Max(0,[math]::Min(100,$n)) }
            }
        } elseif ($key -eq 'GsvEmotionRefs') {
            $clean.GsvEmotionRefs=Repair-EchoEmotionRefs $value
        } elseif ($key -eq 'GsvSpeed') {
            $clean.GsvSpeed=ConvertTo-EchoVoiceNumber $value 0.5 2.0 1.0
        } elseif ($key -eq 'GsvTopP') {
            $clean.GsvTopP=ConvertTo-EchoVoiceNumber $value 0.1 1.0 1.0
        } elseif ($key -eq 'GsvTemperature') {
            $clean.GsvTemperature=ConvertTo-EchoVoiceNumber $value 0.1 2.0 1.0
        } elseif ($value -is [string] -and $value.Trim()) {
            $value=$value.Trim()
            switch ($key) {
                'Culture' { try { $clean.Culture=[cultureinfo]::GetCultureInfo($value).Name } catch {} }
                'Provider' { if ($value -in 'system','persona_ja','gsv_v2','gsv_v1','openai_tts') { $clean.$key=$value.ToLowerInvariant() } }
                'GsvBaseUrl' { if ((Resolve-EchoVoiceEndpoint $value).OK) { $clean.$key=$value } }
                'GsvPromptLang' { if ($value -in 'ja','zh','en','yue','ko','all_zh','all_ja','auto') { $clean.$key=$value.ToLowerInvariant() } }
                'GsvTextLang' { if ($value -in 'zh','ja','en','auto','all_zh','all_ja','auto_yue') { $clean.$key=$value.ToLowerInvariant() } }
                default { $clean.$key=$value }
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
    $json=Repair-EchoVoiceConfig $Config | ConvertTo-Json -Depth 5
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
    $clean=$Text.Replace("`r`n","`n").Replace("`r","`n").Trim()
    # Strip optional leading emotion tag "[EMO:xxx]" so TTS never reads it aloud.
    $clean=$clean -replace '(?si)^\[EMO\s*:\s*[a-z]+\]\s*',''
    # Strip trailing bilingual Chinese translation block so Japanese TTS only reads the main text.
    if ($clean -match '(?s)^(?<main>.+?)\n+\s*(?:\[ZH\]|【中文】|中文[:：]).*$') {
        $clean=$Matches['main']
    } elseif ($clean -match '(?s)^(?<main>.+?)\n+\s*\[Z(?:H\]?)?\s*$') {
        $clean=$Matches['main']
    }
    $clean=$clean -replace '(?s)(~~~|```).*?(?:\1|$)',' '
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

function ConvertTo-EchoSapiViseme([int]$VisemeId) {
    switch ($VisemeId) {
        0  { return 'sil' }
        { $_ -in 1,2,11 } { return 'a' }
        { $_ -in 6,12 }   { return 'i' }
        { $_ -in 7,13 }   { return 'u' }
        { $_ -in 4,5 }    { return 'e' }
        { $_ -in 3,8,9,10 } { return 'o' }
        21 { return 'mbp' }
        18 { return 'fv' }
        default { return 'c' }
    }
}

# Speech callbacks run on threads without a PowerShell runspace. Keep them entirely in .NET.
function Initialize-EchoSpeechEvents {
    if ('EchoSpeechEvents' -as [type]) { return }
    Add-Type -AssemblyName System.Speech -ErrorAction Stop
    Add-Type -ReferencedAssemblies ([System.Speech.Synthesis.SpeechSynthesizer].Assembly.Location) -ErrorAction Stop -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Globalization;
using System.Speech.Synthesis;
using System.Speech.Recognition;

public static class EchoSpeechEvents {
    private static string MapViseme(int id) {
        if (id == 0) return "sil";
        if (id == 1 || id == 2 || id == 11) return "a";
        if (id == 6 || id == 12) return "i";
        if (id == 7 || id == 13) return "u";
        if (id == 4 || id == 5) return "e";
        if (id == 3 || id == 8 || id == 9 || id == 10) return "o";
        if (id == 21) return "mbp";
        if (id == 18) return "fv";
        return "c";
    }

    public static Prompt Speak(SpeechSynthesizer synth, string text, int id, ConcurrentQueue<int> done, ConcurrentQueue<string> visemes) {
        var prompt = new Prompt(text);
        EventHandler<VisemeReachedEventArgs> vHandler = null;
        if (visemes != null) {
            vHandler = (sender, e) => {
                if (e.Prompt != prompt) return;
                string t = e.AudioPosition.TotalSeconds.ToString("0.000", CultureInfo.InvariantCulture);
                string d = Math.Max(0.03, e.Duration.TotalSeconds).ToString("0.000", CultureInfo.InvariantCulture);
                visemes.Enqueue(id.ToString(CultureInfo.InvariantCulture) + "|" + t + "|" + d + "|" + MapViseme(e.Viseme));
            };
            synth.VisemeReached += vHandler;
        }
        EventHandler<SpeakCompletedEventArgs> handler = null;
        handler = (sender, e) => {
            if (e.Prompt != prompt) return;
            synth.SpeakCompleted -= handler;
            if (vHandler != null) synth.VisemeReached -= vHandler;
            done.Enqueue(e.Error == null ? id : -id);
        };
        synth.SpeakCompleted += handler;
        try { synth.SpeakAsync(prompt); }
        catch {
            synth.SpeakCompleted -= handler;
            if (vHandler != null) synth.VisemeReached -= vHandler;
            throw;
        }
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

function Get-EchoPersonaVoiceSpec([string]$PersonaId='') {
    switch ($PersonaId.Trim().ToLowerInvariant()) {
        'claude' { return [pscustomobject]@{ PersonaId='claude'; DisplayName='Claude'; VoiceLabel='早见沙织声线 · 0.95×'; Speed=0.95 } }
        'kurisu' { return [pscustomobject]@{ PersonaId='kurisu'; DisplayName='牧濑红莉栖'; VoiceLabel='原版声线 · 原速'; Speed=1.0 } }
        'gpt'    { return [pscustomobject]@{ PersonaId='gpt'; DisplayName='GPT 龙娘'; VoiceLabel='沢城みゆき声线 · 专属微调'; Speed=1.0 } }
        default { return $null }
    }
}

function Get-EchoPersonaLineHash([string]$Text) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try {
        $bytes=[Text.UTF8Encoding]::new($false).GetBytes($Text)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLowerInvariant())
    } finally { $sha.Dispose() }
}

function Test-EchoDefaultVoiceRoot([string]$RootDir) {
    if ($env:ECHO_PERSONA_VOICE_DIR) { return $false }
    if (!$RootDir) { return $true }
    $docs=[Environment]::GetFolderPath('MyDocuments')
    if (!$docs) { return $false }
    try {
        $standard=Join-Path $docs 'ChatGPT\echo\voice-ja'
        return [IO.Path]::GetFullPath($RootDir.Trim()).TrimEnd('\','/') -eq $standard
    } catch { return $false }
}

function Find-EchoPersonaCachedLine([string]$RootDir,[string]$PersonaId,[string]$RawText,[string]$CleanText='',[switch]$UseBuiltIn) {
    $who=$PersonaId.Trim().ToLowerInvariant()
    if (!$RootDir -or $who -notin 'claude','kurisu','gpt') { return '' }
    $linesDir=Join-Path (Join-Path $RootDir $who) 'lines'
    $rawMain=$RawText
    if ($rawMain) {
        $normRaw=$rawMain.Replace("`r`n","`n").Replace("`r","`n")
        if ($normRaw -match '(?s)^(?<main>.+?)\n+\s*(?:\[ZH\]|【中文】|中文[:：]).*$') { $rawMain=$Matches['main'] }
    }
    $candidates=[Collections.Generic.List[string]]::new()
    foreach ($t in @($rawMain,$CleanText)) {
        if ($t -and $t.Trim()) {
            $trimmed=$t.Trim()
            if (!$candidates.Contains($trimmed)) { [void]$candidates.Add($trimmed) }
        }
    }
    # Only the default installed GPT voice can use the reviewed site recordings.
    # Explicit voice packs retain their own clips and pronunciation.
    if ($UseBuiltIn -and $who -eq 'gpt' -and !$env:ECHO_PERSONA_VOICE_DIR) {
        $repoRoot=Split-Path (Split-Path $script:EchoVoiceScriptDir -Parent) -Parent
        $builtIn=Join-Path $repoRoot 'runtime\echo-voice\builtin\gpt'
        foreach ($candidate in $candidates) {
            $normalized=($candidate -replace '\s+',' ').Trim()
            $path=Join-Path $builtIn "$(Get-EchoPersonaLineHash $normalized).wav"
            if ([IO.File]::Exists($path) -and [IO.FileInfo]::new($path).Length -gt 44) { return $path }
        }
    }
    if (![IO.Directory]::Exists($linesDir)) { return '' }
    foreach ($candidate in $candidates) {
        $hash=Get-EchoPersonaLineHash $candidate
        $path=Join-Path $linesDir "v1-$hash.wav"
        if ($who -eq 'claude') {
            $fast=Join-Path $linesDir "desktop095-v1-$hash.wav"
            if ([IO.File]::Exists($fast) -and [IO.File]::GetLastWriteTimeUtc($fast) -ge [IO.File]::GetLastWriteTimeUtc($path) -and [IO.FileInfo]::new($fast).Length -gt 44) { return $fast }
        }
        if ([IO.File]::Exists($path)) {
            try {
                if ([IO.FileInfo]::new($path).Length -gt 44) { return $path }
            } catch {}
        }
    }
    return ''
}

function Resolve-EchoPersonaVoicePack([string]$RootDir='',[string]$PersonaId='') {
    $scriptPath=Join-Path $script:EchoVoiceScriptDir 'PersonaSpeech.py'
    $result=[pscustomobject]@{
        OK=$false; RootDir=''; PythonExe=''; ScriptPath=$scriptPath; Accelerator='cpu'
        ReadyPersonas=@(); CachedCounts=[ordered]@{}; Error=''
    }
    if (![IO.File]::Exists($scriptPath)) {
        $result.Error='未找到本地角色语音脚本 PersonaSpeech.py。'
        return $result
    }
    $roots=[Collections.Generic.List[string]]::new()
    if ($RootDir -and $RootDir.Trim()) {
        [void]$roots.Add($RootDir.Trim())
    } else {
        if ($env:ECHO_PERSONA_VOICE_DIR -and $env:ECHO_PERSONA_VOICE_DIR.Trim()) {
            [void]$roots.Add($env:ECHO_PERSONA_VOICE_DIR.Trim())
        }
        $repoRoot=Split-Path (Split-Path $script:EchoVoiceScriptDir -Parent) -Parent
        [void]$roots.Add((Join-Path $repoRoot 'runtime\voice-ja'))
        $docs=[Environment]::GetFolderPath('MyDocuments')
        if ($docs) { [void]$roots.Add((Join-Path $docs 'ChatGPT\echo\voice-ja')) }
        if ($env:LOCALAPPDATA) { [void]$roots.Add((Join-Path $env:LOCALAPPDATA 'EchoDesktop\voice-ja')) }
    }
    $foundRoot=''; $foundPython=''
    foreach ($candidate in $roots) {
        if (!$candidate -or ![IO.Directory]::Exists($candidate)) { continue }
        $py=''
        foreach ($rel in 'gpu\Scripts\python.exe','cpu\Scripts\python.exe','.venv\Scripts\python.exe','venv\Scripts\python.exe') {
            $p=Join-Path $candidate $rel
            if ([IO.File]::Exists($p)) { $py=$p; break }
        }
        if ($py -and [IO.Directory]::Exists((Join-Path $candidate 'GPT-SoVITS'))) {
            $foundRoot=[IO.Path]::GetFullPath($candidate)
            $foundPython=$py
            break
        }
    }
    if (!$foundRoot) {
        $result.Error='未找到本地日语语音包目录（需包含 GPT-SoVITS 与 Python 环境）。'
        return $result
    }
    $result.RootDir=$foundRoot
    $result.PythonExe=$foundPython
    $result.Accelerator=if ($foundPython -like '*\gpu\Scripts\python.exe') { 'gpu' } else { 'cpu' }
    $ready=[Collections.Generic.List[string]]::new()
    foreach ($who in 'claude','kurisu','gpt') {
        $dir=Join-Path $foundRoot $who
        $refDir=Join-Path $dir 'reference'
        $hasCkpt=[IO.Directory]::Exists($dir) -and (@([IO.Directory]::GetFiles($dir,'*.ckpt')).Count -gt 0)
        $hasPth=[IO.Directory]::Exists($dir) -and (@([IO.Directory]::GetFiles($dir,'*.pth')).Count -gt 0)
        if ($hasCkpt -and $hasPth -and
            [IO.File]::Exists((Join-Path $dir 'local.yaml')) -and
            [IO.File]::Exists((Join-Path $refDir 'reference.wav')) -and
            [IO.File]::Exists((Join-Path $refDir 'reference.txt'))) {
            [void]$ready.Add($who)
        }
        $linesDir=Join-Path $dir 'lines'
        $result.CachedCounts[$who]=if ([IO.Directory]::Exists($linesDir)) { @([IO.Directory]::GetFiles($linesDir,'v1-*.wav')).Count } else { 0 }
    }
    $result.ReadyPersonas=@($ready.ToArray())
    if ($PersonaId -and $PersonaId.Trim()) {
        $who=$PersonaId.Trim().ToLowerInvariant()
        if ($who -notin 'claude','kurisu','gpt') {
            $result.Error='当前角色暂无本地日语语音模型。'
            return $result
        }
        if ($who -notin $result.ReadyPersonas) {
            $result.Error="未找到角色 $who 的本地日语语音权重或参考音频。"
            return $result
        }
    } elseif ($result.ReadyPersonas.Count -eq 0) {
        $result.Error='本地日语语音包中未找到可用的角色模型权重。'
        return $result
    }
    $result.OK=$true
    return $result
}

function Initialize-EchoHttpAudioPlayer {
    if ('EchoHttpAudioPlayer' -as [type]) { return }
    Add-Type -AssemblyName System.Net.Http
    Add-Type -ReferencedAssemblies System.dll,System.Net.Http.dll -ErrorAction Stop -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Media;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

public sealed class EchoLocalSpeechWorker : IDisposable {
    private readonly string _pythonExe;
    private readonly string _scriptPath;
    private readonly string _workDir;
    private readonly SemaphoreSlim _gate = new SemaphoreSlim(1, 1);
    private readonly object _procLock = new object();
    private Process _proc;
    private volatile bool _disposed;
    public int CancelKillGraceMs = 12000;

    public EchoLocalSpeechWorker(string pythonExe, string scriptPath, string workDir) {
        _pythonExe = pythonExe;
        _scriptPath = scriptPath;
        _workDir = workDir;
    }

    private Process EnsureStartedLocked() {
        lock (_procLock) {
            if (_disposed) throw new ObjectDisposedException("EchoLocalSpeechWorker");
            if (_proc != null && !_proc.HasExited) return _proc;
            KillProcessLocked();
            var psi = new ProcessStartInfo {
                FileName = _pythonExe,
                Arguments = "-u \"" + _scriptPath + "\"",
                WorkingDirectory = _workDir,
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardInput = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                StandardOutputEncoding = Encoding.ASCII,
                StandardErrorEncoding = Encoding.UTF8
            };
            var p = new Process { StartInfo = psi };
            p.ErrorDataReceived += (s, e) => { };
            p.Start();
            p.BeginErrorReadLine();
            _proc = p;
            return p;
        }
    }

    private void KillProcessLocked() {
        if (_proc == null) return;
        var p = _proc;
        _proc = null;
        try { p.StandardInput.Close(); } catch {}
        try {
            if (!p.HasExited && !p.WaitForExit(150)) {
                try {
                    using (var killer = Process.Start(new ProcessStartInfo {
                        FileName = "taskkill.exe",
                        Arguments = "/PID " + p.Id + " /T /F",
                        UseShellExecute = false,
                        CreateNoWindow = true,
                        RedirectStandardOutput = true,
                        RedirectStandardError = true
                    })) {
                        if (killer != null) killer.WaitForExit(2000);
                    }
                } catch {}
                if (!p.HasExited) p.Kill();
            }
        } catch {}
        try { p.Dispose(); } catch {}
    }

    public void KillProcess() {
        lock (_procLock) { KillProcessLocked(); }
    }

    public Task WarmupAsync(string personaId, int timeoutSec) {
        if (_disposed || string.IsNullOrWhiteSpace(personaId)) return Task.CompletedTask;
        return Task.Run(async () => {
            if (_disposed) return;
            bool entered = false;
            try {
                entered = await _gate.WaitAsync(0).ConfigureAwait(false);
                if (!entered || _disposed) return;
                Process proc = EnsureStartedLocked();
                await proc.StandardInput.WriteLineAsync("WARM|" + personaId.Trim().ToLowerInvariant()).ConfigureAwait(false);
                await proc.StandardInput.FlushAsync().ConfigureAwait(false);
                Task<string> readTask = proc.StandardOutput.ReadLineAsync();
                int ms = Math.Max(5000, timeoutSec * 1000);
                Task completed = await Task.WhenAny(readTask, Task.Delay(ms)).ConfigureAwait(false);
                if (completed != readTask) {
                    KillProcess();
                } else {
                    try { await readTask.ConfigureAwait(false); } catch {}
                }
            } catch {}
            finally {
                if (entered) { try { _gate.Release(); } catch {} }
            }
        });
    }

    public async Task<byte[]> SynthesizeAsync(string personaId, string text, int timeoutSec, CancellationToken token) {
        if (_disposed) throw new ObjectDisposedException("EchoLocalSpeechWorker");
        token.ThrowIfCancellationRequested();
        await _gate.WaitAsync(token).ConfigureAwait(false);
        try {
            if (_disposed) throw new ObjectDisposedException("EchoLocalSpeechWorker");
            token.ThrowIfCancellationRequested();
            Process proc = EnsureStartedLocked();
            string payload = personaId + "|" + Convert.ToBase64String(Encoding.UTF8.GetBytes(text));
            await proc.StandardInput.WriteLineAsync(payload).ConfigureAwait(false);
            await proc.StandardInput.FlushAsync().ConfigureAwait(false);
            Task<string> readTask = proc.StandardOutput.ReadLineAsync();
            int ms = Math.Max(5000, timeoutSec * 1000);
            Task cancelTask = Task.Delay(Timeout.Infinite, token);
            Task completed = await Task.WhenAny(readTask, Task.Delay(ms), cancelTask).ConfigureAwait(false);
            if (completed == cancelTask && token.IsCancellationRequested) {
                int grace = Math.Max(50, Math.Min(ms, CancelKillGraceMs));
                Task drained = await Task.WhenAny(readTask, Task.Delay(grace)).ConfigureAwait(false);
                if (drained != readTask) {
                    KillProcess();
                } else {
                    try { await readTask.ConfigureAwait(false); } catch {}
                }
                throw new OperationCanceledException(token);
            }
            if (completed != readTask) {
                KillProcess();
                if (token.IsCancellationRequested) throw new OperationCanceledException(token);
                throw new TimeoutException("本地角色语音合成超时。");
            }
            string line = await readTask.ConfigureAwait(false);
            if (token.IsCancellationRequested) throw new OperationCanceledException(token);
            if (string.IsNullOrEmpty(line)) {
                KillProcess();
                throw new InvalidDataException("本地角色语音进程意外退出，请重试。");
            }
            line = line.Trim();
            if (line == "ERROR") throw new InvalidDataException("本地角色语音合成失败。");
            return Convert.FromBase64String(line);
        } finally {
            try { _gate.Release(); } catch {}
        }
    }

    public void Dispose() {
        _disposed = true;
        KillProcess();
    }
}

public static class EchoHttpAudioPlayer {
    public sealed class Handle {
        internal readonly CancellationTokenSource CancelSource = new CancellationTokenSource();
        internal volatile SoundPlayer Player;
        public int[] Levels;
        public long StartedMs;
    }

    // 25 ms RMS windows, before playback gain. Unsupported encodings use
    // the stage's regular speech animation. No samples cross the WebView.
    public static int[] LipLevels(byte[] data) {
        int samples = 0;
        for (int p = 12; p <= data.Length - 8; ) {
            string name = Encoding.ASCII.GetString(data,p,4);
            int size = BitConverter.ToInt32(data,p+4);
            p += 8;
            if (size < 0 || size > data.Length-p) break;
            if (name == "fmt " && size >= 16 && BitConverter.ToUInt16(data,p) == 1 &&
                BitConverter.ToUInt16(data,p+14) == 16) {
                int rate = BitConverter.ToInt32(data,p+4), channels = BitConverter.ToUInt16(data,p+2);
                if (rate < 8000 || rate > 192000 || channels < 1 || channels > 8) return null;
                samples = (int)Math.Round(rate / 40.0, MidpointRounding.AwayFromZero) * channels;
            }
            if (name == "data" && samples > 0 && size >= 2) {
                int count = size / 2;
                var levels = new int[(count + samples - 1) / samples];
                for (int i=0; i<levels.Length; i++) {
                    int first = i * samples, end = Math.Min(count,first + samples);
                    double sum = 0;
                    for (int j=first; j<end; j++) {
                        double x = BitConverter.ToInt16(data,p+2*j);
                        sum += x*x;
                    }
                    levels[i] = (int)Math.Round(Math.Sqrt(sum / (end-first)));
                }
                return levels;
            }
            p += size + (size & 1);
        }
        return null;
    }

    public static void Cancel(Handle h) {
        if (h == null) return;
        try { h.CancelSource.Cancel(); } catch {}
        try { var player = h.Player; if (player != null) player.Stop(); } catch {}
    }

    // RIFF chunks can include metadata and odd-length padding before the samples.
    public static byte[] ScaleWave(byte[] data, int volume) {
        if (data.Length < 12 || Encoding.ASCII.GetString(data,0,4) != "RIFF" ||
            Encoding.ASCII.GetString(data,8,4) != "WAVE")
            throw new InvalidDataException("服务端返回了非 WAV 音频，请确认 media_type=wav。");
        bool pcm16 = false;
        for (int p = 12; p <= data.Length - 8; ) {
            string name = Encoding.ASCII.GetString(data,p,4);
            int size = BitConverter.ToInt32(data,p+4);
            p += 8;
            if (size < 0 || size > data.Length-p) break;
            if (name == "fmt " && size >= 16)
                pcm16 = BitConverter.ToUInt16(data,p) == 1 && BitConverter.ToUInt16(data,p+14) == 16;
            if (name == "data" && size > 0) {
                if (!pcm16 || volume == 100) return data;
                byte[] copy = (byte[])data.Clone();
                double gain = Math.Max(0, Math.Min(100,volume)) / 100.0;
                for (int i=p; i<p+size-1; i+=2) {
                    int sample = (int)Math.Round(BitConverter.ToInt16(data,i)*gain);
                    copy[i]=(byte)sample;
                    copy[i+1]=(byte)(sample >> 8);
                }
                return copy;
            }
            p += size + (size & 1);
        }
        throw new InvalidDataException("WAV 音频数据不完整。");
    }

    private static void DeliverWave(Handle h, byte[] data, int volumePercent, string id,
        bool playAudio, ConcurrentQueue<string> stateQueue, CancellationToken token) {
        token.ThrowIfCancellationRequested();
        byte[] scaled = ScaleWave(data, volumePercent);
        h.Levels = LipLevels(data);
        if (!playAudio) {
            h.StartedMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            stateQueue.Enqueue("S" + id);
            return;
        }
        using (var stream = new MemoryStream(scaled))
        using (var player = new SoundPlayer(stream)) {
            player.Load();
            h.Player = player;
            token.ThrowIfCancellationRequested();
            h.StartedMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            stateQueue.Enqueue("S" + id);
            player.PlaySync();
            if (!token.IsCancellationRequested) stateQueue.Enqueue("D" + id);
        }
    }

    public static Handle StartLocalWaveSpeech(string wavePath, int volumePercent, int utteranceId,
        bool playAudio, ConcurrentQueue<string> stateQueue) {
        var h = new Handle();
        var token = h.CancelSource.Token;
        string id = utteranceId.ToString();
        Action<string> fail = message => {
            if (!token.IsCancellationRequested) stateQueue.Enqueue("E" + id + "|" + message);
        };
        Task.Run(() => {
            try {
                token.ThrowIfCancellationRequested();
                byte[] data = File.ReadAllBytes(wavePath);
                if (data.Length == 0) { fail("预合成语音文件为空。"); return; }
                DeliverWave(h, data, volumePercent, id, playAudio, stateQueue, token);
            } catch (OperationCanceledException) {}
              catch (InvalidDataException e) { fail(e.Message); }
              catch (Exception) { fail("本地角色语音播放失败，请检查音频文件和输出设备。"); }
            finally { h.Player = null; h.CancelSource.Dispose(); }
        });
        return h;
    }

    public static Handle StartLocalProcessSpeech(EchoLocalSpeechWorker worker, string personaId, string text,
        int timeoutSec, int volumePercent, int utteranceId, bool playAudio, ConcurrentQueue<string> stateQueue) {
        var h = new Handle();
        var token = h.CancelSource.Token;
        string id = utteranceId.ToString();
        Action<string> fail = message => {
            if (!token.IsCancellationRequested) stateQueue.Enqueue("E" + id + "|" + message);
        };
        Task.Run(async () => {
            try {
                byte[] data = await worker.SynthesizeAsync(personaId, text, timeoutSec, token).ConfigureAwait(false);
                if (data.Length == 0) { fail("本地角色语音返回了空音频。"); return; }
                DeliverWave(h, data, volumePercent, id, playAudio, stateQueue, token);
            } catch (TimeoutException e) { fail(e.Message); }
              catch (OperationCanceledException) { fail("本地角色语音合成超时。"); }
              catch (InvalidDataException e) { fail(e.Message); }
              catch (Exception) { fail("本地角色语音合成或播放失败，请检查本地语音环境与输出设备。"); }
            finally { h.Player = null; h.CancelSource.Dispose(); }
        });
        return h;
    }

    public static Handle StartHttpSpeech(HttpClient client, string url, string jsonBody,
        string bearerToken, int timeoutSec, int volumePercent, int utteranceId,
        bool playAudio, ConcurrentQueue<string> stateQueue) {
        var h = new Handle();
        var token = h.CancelSource.Token;
        string id = utteranceId.ToString();
        Action<string> fail = message => {
            if (!token.IsCancellationRequested) stateQueue.Enqueue("E"+id+"|"+message);
        };
        Task.Run(async () => {
            try {
                byte[] data;
                using (var timeout = CancellationTokenSource.CreateLinkedTokenSource(token))
                using (var request = new HttpRequestMessage(HttpMethod.Post,url)) {
                    timeout.CancelAfter(TimeSpan.FromSeconds(timeoutSec));
                    request.Content = new StringContent(jsonBody,Encoding.UTF8,"application/json");
                    if (!String.IsNullOrWhiteSpace(bearerToken))
                        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer",bearerToken.Trim());
                    using (var response = await client.SendAsync(request,timeout.Token).ConfigureAwait(false)) {
                        data = response.Content == null ? new byte[0] :
                            await response.Content.ReadAsByteArrayAsync().ConfigureAwait(false);
                        timeout.Token.ThrowIfCancellationRequested();
                        if (!response.IsSuccessStatusCode) {
                            string error = "HTTP " + (int)response.StatusCode + " " + Encoding.UTF8.GetString(data).Trim();
                            if (!String.IsNullOrEmpty(bearerToken)) error = error.Replace(bearerToken,"***");
                            fail(error.Substring(0,Math.Min(error.Length,160)));
                            return;
                        }
                    }
                }
                if (data.Length == 0) { fail("服务端返回了空音频。"); return; }
                if (!playAudio) { stateQueue.Enqueue("S"+id); return; }
                DeliverWave(h, data, volumePercent, id, true, stateQueue, token);
            } catch (OperationCanceledException) { fail("语音合成超时。"); }
              catch (InvalidDataException e) { fail(e.Message); }
              catch (Exception) { fail("语音合成或播放失败，请检查服务地址、参考音频和输出设备。"); }
            finally { h.Player = null; h.CancelSource.Dispose(); }
        });
        return h;
    }
}
'@
}

function Set-EchoGsvWeights($Session,[string]$GptPath='',[string]$SovitsPath='') {
    $cfg=$Session.Config
    $url=Resolve-EchoVoiceEndpoint $cfg.GsvBaseUrl $cfg.Provider
    $result=[pscustomobject]@{ OK=$false; Text=''; Error=$url.Error }
    if (!$url.OK) { return $result }
    if ($Session.Disposed -or !$Session.HttpClient) { $result.Error='语音服务未连接。'; return $result }
    if (!$GptPath -and !$SovitsPath) {
        $GptPath=$cfg.GsvGptWeightsPath
        $SovitsPath=$cfg.GsvSovitsWeightsPath
    }
    if (!$GptPath -and !$SovitsPath) { $result.Error='请指定权重路径。'; return $result }
    $paths=[ordered]@{ gpt=$GptPath; sovits=$SovitsPath }
    foreach ($kind in $paths.Keys) {
        if (!$paths[$kind]) { continue }
        $target=$url.RootUrl+"/set_${kind}_weights?weights_path="+[uri]::EscapeDataString($paths[$kind])
        $timer=[Threading.CancellationTokenSource]::new([timespan]::FromSeconds($cfg.GsvTimeoutSec))
        $request=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Get,$target)
        $response=$null
        try {
            if ($Session.MemoryApiKey) { $request.Headers.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$Session.MemoryApiKey) }
            $response=$Session.HttpClient.SendAsync($request,$timer.Token).GetAwaiter().GetResult()
            if (!$response.IsSuccessStatusCode) { $result.Error="加载 $kind 权重失败，HTTP $([int]$response.StatusCode)。"; return $result }
        } catch { $result.Error="加载 $kind 权重失败，请检查服务和路径。"; return $result }
        finally {
            if ($response) { $response.Dispose() }
            $request.Dispose()
            $timer.Dispose()
        }
    }
    $result.OK=$true
    $result.Text='语音模型权重已加载。'
    return $result
}

function New-EchoVoiceSession {
    param(
        $Config=(New-EchoVoiceConfig),
        [ValidateSet('system','mock')][string]$Backend='system',
        [scriptblock]$MockSpeakHandler=$null,
        [scriptblock]$MockRecognizeHandler=$null,
        $HttpClient=$null
    )
    $owned=$Backend -eq 'system' -and !$HttpClient
    if ($owned) {
        Add-Type -AssemblyName System.Net.Http
        $handler=[Net.Http.HttpClientHandler]::new()
        $handler.AllowAutoRedirect=$false
        $handler.UseCookies=$false
        $HttpClient=[Net.Http.HttpClient]::new($handler)
        $HttpClient.Timeout=[Threading.Timeout]::InfiniteTimeSpan
        $HttpClient.MaxResponseContentBufferSize=33554432
    }
    return [pscustomobject]@{
        Config=Repair-EchoVoiceConfig $Config
        Backend=$Backend
        HttpClient=$HttpClient
        OwnsHttpClient=$owned
        MemoryApiKey=''
        ActiveHttpHandle=$null
        Synthesizing=$false
        AudioEvents=[Collections.Concurrent.ConcurrentQueue[string]]::new()
        MockHttpRequests=[Collections.ArrayList]::new()
        MockPersonaRequests=[Collections.ArrayList]::new()
        CurrentPersonaId='claude'
        SpeakingPersonaId=''
        LocalWorker=$null
        LocalWorkerKey=''
        LocalWorkerRoot=''
        PersonaVoiceDirOverride=''
        Speaking=$false
        Listening=$false
        CurrentEmotion=''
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
        VisemeQueue=[Collections.Concurrent.ConcurrentQueue[string]]::new()
        SystemVisemes=[Collections.ArrayList]::new()
        SystemSpeechStartedMs=[long]0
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

function Start-EchoSystemSpeech($Session,[string]$clean) {
    Initialize-EchoSpeechEvents
    if (!$Session.Synth) { $Session.Synth=[System.Speech.Synthesis.SpeechSynthesizer]::new() }
    $cfg=$Session.Config
    $culture=if ($clean -match '[ぁ-ゖァ-ヺ]') { 'ja-JP' } else { $cfg.Culture }
    $name=Select-EchoPreferredVoice @(Get-EchoInstalledVoices) $cfg.VoiceName $culture
    if ($name) { $Session.Synth.SelectVoice($name) }
    $Session.Synth.Rate=$cfg.Rate
    $Session.Synth.Volume=$cfg.Volume
    $Session.SystemVisemes.Clear()
    $Session.SystemSpeechStartedMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $Session.Prompt=[EchoSpeechEvents]::Speak($Session.Synth,$clean,$Session.UtteranceId,$Session.Completed,$Session.VisemeQueue)
}

function Set-EchoVoicePersona($Session,[string]$PersonaId) {
    if (!$Session -or $Session.Disposed) { return $false }
    $who=$PersonaId.Trim().ToLowerInvariant()
    if (!$who) { return $false }
    if ($Session.CurrentPersonaId -eq $who) { return $false }
    $interrupted=$false
    if ($Session.Speaking -or $Session.Synthesizing) {
        $interrupted=Stop-EchoSpeech $Session -CountInterrupt
    }
    $Session.CurrentPersonaId=$who
    return $interrupted
}

function Start-EchoVoiceWarmup($Session,[string]$PersonaId='') {
    if (!$Session -or $Session.Disposed -or $Session.Backend -ne 'system') { return $false }
    $cfg=$Session.Config
    if ($cfg.Provider -ne 'persona_ja' -or !$cfg.TtsEnabled) { return $false }
    $who=if ($PersonaId -and $PersonaId.Trim()) { $PersonaId.Trim().ToLowerInvariant() }
         elseif ($Session.CurrentPersonaId) { $Session.CurrentPersonaId.Trim().ToLowerInvariant() }
         else { 'claude' }
    if ($who -notin 'claude','kurisu','gpt') { return $false }
    $rootOverride=if ($Session.PersonaVoiceDirOverride) { $Session.PersonaVoiceDirOverride } else { $cfg.PersonaVoiceDir }
    $pack=Resolve-EchoPersonaVoicePack -RootDir $rootOverride -PersonaId $who
    if (!$pack.OK) { return $false }
    try {
        Initialize-EchoHttpAudioPlayer
        $workerKey="$($pack.PythonExe)|$($pack.ScriptPath)|$($pack.RootDir)"
        if (!$Session.LocalWorker) {
            $Session.LocalWorker=[EchoLocalSpeechWorker]::new($pack.PythonExe,$pack.ScriptPath,$pack.RootDir)
            $Session.LocalWorkerKey=$workerKey
            $Session.LocalWorkerRoot=$pack.RootDir
        } elseif ($Session.LocalWorkerKey -and $Session.LocalWorkerKey -ne $workerKey) {
            try { $Session.LocalWorker.Dispose() } catch {}
            $Session.LocalWorker=[EchoLocalSpeechWorker]::new($pack.PythonExe,$pack.ScriptPath,$pack.RootDir)
            $Session.LocalWorkerKey=$workerKey
            $Session.LocalWorkerRoot=$pack.RootDir
        }
        $null=$Session.LocalWorker.WarmupAsync($who, 90)
        return $true
    } catch { return $false }
}

function Start-EchoSpeech($Session,[string]$Text,[switch]$Force,[string]$Emotion='',[string]$PersonaId='') {
    $result=[pscustomobject]@{ OK=$false; Reason=''; Interrupted=$false; UtteranceId=0 }
    if ($Session.Disposed) { $result.Reason='disposed'; return $result }
    if (!$Force -and !$Session.Config.TtsEnabled) { $result.Reason='tts_disabled'; return $result }
    $clean=Format-EchoSpeechText $Text
    if (!$clean) { $result.Reason='empty'; return $result }
    if ($Session.Speaking -or $Session.Synthesizing) { $result.Interrupted=Stop-EchoSpeech $Session -CountInterrupt }
    $Session.UtteranceId++
    $result.UtteranceId=$Session.UtteranceId
    $cfg=$Session.Config
    $who=if ($PersonaId -and $PersonaId.Trim()) { $PersonaId.Trim().ToLowerInvariant() }
         elseif ($Session.CurrentPersonaId) { $Session.CurrentPersonaId.Trim().ToLowerInvariant() }
         else { 'claude' }
    $Session.CurrentText=$clean
    $Session.SpeakingPersonaId=$who
    $Session.LastError=''
    try {
        if ($cfg.Provider -eq 'persona_ja') {
            # Pure non-Japanese system replies (e.g. Chinese timer/clock notices) should not be forced through Japanese G2P.
            if ($Session.Backend -eq 'system' -and $clean -notmatch '[ぁ-ゖァ-ヺ]') {
                if ($cfg.FallbackToSystem) {
                    $Session.Speaking=$true
                    $Session.SystemVisemes.Clear()
                    $Session.SystemSpeechStartedMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                    Start-EchoSystemSpeech $Session $clean
                    $result.OK=$true
                    return $result
                }
                $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
                $result.Reason='non_japanese_skipped'
                return $result
            }
            $spec=Get-EchoPersonaVoiceSpec $who
            $rootOverride=if ($Session.PersonaVoiceDirOverride) { $Session.PersonaVoiceDirOverride } else { $cfg.PersonaVoiceDir }
            $useRealLocal=($Session.Backend -eq 'system') -or [bool]$Session.PersonaVoiceDirOverride -or [bool]$Session.LocalWorker
            if (!$useRealLocal) {
                if (!$spec) {
                    $Session.LastError='当前角色暂无本地日语语音模型。'
                    $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
                    $result.Reason='persona_voice_unavailable'
                    return $result
                }
                [void]$Session.MockPersonaRequests.Add([pscustomobject]@{
                    PersonaId=$who; Text=$clean; RawText=$Text; Speed=$spec.Speed; Cached=$false; CachePath=''
                })
                $Session.Speaking=$true
                $Session.SystemVisemes.Clear()
                $Session.SystemSpeechStartedMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                [void]$Session.MockSpokenLog.Add($clean)
                if ($Session.MockSpeakHandler) { $null=& $Session.MockSpeakHandler $clean $Session }
                $result.OK=$true
                return $result
            }
            $cached=''
            $pack=$null
            if ($Session.LocalWorker) {
                if (!$spec) {
                    $Session.LastError='当前角色暂无本地日语语音模型。'
                    $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
                    $result.Reason='persona_voice_unavailable'
                    return $result
                }
                $cacheRoot=if ($rootOverride) { $rootOverride } else { $Session.LocalWorkerRoot }
                if ($cacheRoot) { $cached=Find-EchoPersonaCachedLine $cacheRoot $who $Text $clean -UseBuiltIn:(Test-EchoDefaultVoiceRoot $rootOverride) }
            } else {
                $pack=Resolve-EchoPersonaVoicePack -RootDir $rootOverride -PersonaId $who
                if (!$pack.OK) {
                    if ($cfg.FallbackToSystem -and $Session.Backend -eq 'system') {
                        $Session.Speaking=$true
                        $Session.SystemVisemes.Clear()
                        $Session.SystemSpeechStartedMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                        Start-EchoSystemSpeech $Session $clean
                        $result.OK=$true
                        return $result
                    }
                    $Session.LastError=$pack.Error
                    $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
                    $result.Reason='persona_voice_unavailable'
                    return $result
                }
                $cached=Find-EchoPersonaCachedLine $pack.RootDir $who $Text $clean -UseBuiltIn:(Test-EchoDefaultVoiceRoot $rootOverride)
            }
            if ($Session.Backend -eq 'mock') {
                [void]$Session.MockPersonaRequests.Add([pscustomobject]@{
                    PersonaId=$who; Text=$clean; RawText=$Text; Speed=$spec.Speed; Cached=[bool]$cached; CachePath=$cached
                })
            }
            Initialize-EchoHttpAudioPlayer
            $Session.Synthesizing=$true
            $playAudio=($Session.Backend -eq 'system')
            if ($cached) {
                $Session.ActiveHttpHandle=[EchoHttpAudioPlayer]::StartLocalWaveSpeech(
                    $cached,$cfg.Volume,$Session.UtteranceId,$playAudio,$Session.AudioEvents)
            } else {
                if (!$Session.LocalWorker) {
                    $workerKey="$($pack.PythonExe)|$($pack.ScriptPath)|$($pack.RootDir)"
                    $Session.LocalWorker=[EchoLocalSpeechWorker]::new($pack.PythonExe,$pack.ScriptPath,$pack.RootDir)
                    $Session.LocalWorkerKey=$workerKey
                    $Session.LocalWorkerRoot=$pack.RootDir
                } elseif ($pack) {
                    $workerKey="$($pack.PythonExe)|$($pack.ScriptPath)|$($pack.RootDir)"
                    if ($Session.LocalWorkerKey -and $Session.LocalWorkerKey -ne $workerKey) {
                        try { $Session.LocalWorker.Dispose() } catch {}
                        $Session.LocalWorker=[EchoLocalSpeechWorker]::new($pack.PythonExe,$pack.ScriptPath,$pack.RootDir)
                        $Session.LocalWorkerKey=$workerKey
                        $Session.LocalWorkerRoot=$pack.RootDir
                    }
                }
                $timeout=if ($Session.Backend -eq 'system') { [math]::Max(60,$cfg.GsvTimeoutSec) } else { $cfg.GsvTimeoutSec }
                $Session.ActiveHttpHandle=[EchoHttpAudioPlayer]::StartLocalProcessSpeech(
                    $Session.LocalWorker,$who,$clean,$timeout,$cfg.Volume,$Session.UtteranceId,$playAudio,$Session.AudioEvents)
            }
            $result.OK=$true
            return $result
        }
        if ($cfg.Provider -ne 'system') {
            $req=New-EchoGsvRequest $cfg $clean $Session.MemoryApiKey -Emotion $Emotion
            if (!$req.OK) {
                $Session.LastError=$req.Error
                $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
                $result.Reason='invalid_endpoint'
                return $result
            }
            $Session.CurrentEmotion=$req.MatchedEmotion
            if ($Session.Backend -eq 'mock') {
                [void]$Session.MockHttpRequests.Add([pscustomobject]@{ Method=$req.Method; Emotion=$req.MatchedEmotion; Endpoint=$req.Endpoint; BodyJson=$req.BodyJson })
            }
            if ($Session.HttpClient) {
                Initialize-EchoHttpAudioPlayer
                $Session.Synthesizing=$true
                $Session.ActiveHttpHandle=[EchoHttpAudioPlayer]::StartHttpSpeech(
                    $Session.HttpClient,$req.Endpoint,$req.BodyJson,$Session.MemoryApiKey.Trim(),
                    $cfg.GsvTimeoutSec,$cfg.Volume,$Session.UtteranceId,($Session.Backend -eq 'system'),$Session.AudioEvents)
                $result.OK=$true
                return $result
            }
        }
        $Session.Speaking=$true
        $Session.SystemVisemes.Clear()
        $Session.SystemSpeechStartedMs=[DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        if ($Session.Backend -eq 'mock') {
            [void]$Session.MockSpokenLog.Add($clean)
            if ($Session.MockSpeakHandler) { $null=& $Session.MockSpeakHandler $clean $Session }
        } else { Start-EchoSystemSpeech $Session $clean }
        $result.OK=$true
    } catch {
        $Session.Speaking=$false
        $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
        $Session.LastError='无法朗读，请检查系统语音和音频输出设备。'
        $Session.Synthesizing=$false
        if ($cfg.Provider -eq 'persona_ja') { $Session.LastError='无法启动本地角色日语语音进程。' }
        elseif ($cfg.Provider -ne 'system') { $Session.LastError='无法启动语音合成服务。' }
        $result.Reason='tts_unavailable'
    }
    return $result
}

function Stop-EchoSpeech($Session,[switch]$CountInterrupt) {
    if (!$Session.Speaking -and !$Session.Synthesizing) { return $false }
    if ($Session.ActiveHttpHandle) {
        [EchoHttpAudioPlayer]::Cancel($Session.ActiveHttpHandle)
        $Session.ActiveHttpHandle=$null
    }
    $Session.Synthesizing=$false
    $Session.Speaking=$false
    $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
    $Session.SystemVisemes.Clear()
    $Session.SystemSpeechStartedMs=[long]0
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
        if ($Session.ActiveHttpHandle) { [EchoHttpAudioPlayer]::Cancel($Session.ActiveHttpHandle) }
        $Session.ActiveHttpHandle=$null
        $Session.Synthesizing=$false
        $Session.Speaking=$false
        $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
        $Session.SystemVisemes.Clear()
        $Session.SystemSpeechStartedMs=[long]0
    }
}

function Start-EchoPushToTalk($Session) {
    if ($Session.Config.MicEnabled -isnot [bool] -or !$Session.Config.MicEnabled) {
        return [pscustomobject]@{ OK=$false; Reason='mic_disabled'; Text='麦克风默认关闭。请先在「语音」抽屉启用麦克风后再按键说话。' }
    }
    if ($Session.Disposed) { return [pscustomobject]@{ OK=$false; Reason='disposed'; Text='语音会话已关闭。' } }
    if ($Session.Speaking -or $Session.Synthesizing) { $null=Stop-EchoSpeech $Session -CountInterrupt }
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
        Provider=$cfg.Provider; PersonaVoiceDir=$cfg.PersonaVoiceDir; Synthesizing=$Session.Synthesizing
        CurrentPersonaId=$Session.CurrentPersonaId; SpeakingPersonaId=$Session.SpeakingPersonaId
        GsvBaseUrl=$cfg.GsvBaseUrl; GsvSpeed=$cfg.GsvSpeed; GsvRefAudioPath=$cfg.GsvRefAudioPath
        GsvPromptLang=$cfg.GsvPromptLang; GsvTextLang=$cfg.GsvTextLang
        Speaking=$Session.Speaking; Listening=$Session.Listening
        VoiceName=$cfg.VoiceName; Rate=$cfg.Rate; Volume=$cfg.Volume
        InterruptCount=$Session.InterruptCount; CurrentText=$Session.CurrentText; CurrentEmotion=$Session.CurrentEmotion
        PartialTranscript=$Session.PartialTranscript; LastTranscript=$Session.LastTranscript; LastError=$Session.LastError
    }
}

function Get-EchoMouthTrack($Session) {
    if (!$Session -or !$Session.Speaking) { return $null }
    $text=$Session.CurrentText
    if ($Session.ActiveHttpHandle -and $Session.ActiveHttpHandle.StartedMs -gt 0) {
        $rate=$Session.Config.GsvSpeed
        if ($Session.Config.Provider -eq 'persona_ja') {
            $spec=Get-EchoPersonaVoiceSpec $(if ($Session.SpeakingPersonaId) { $Session.SpeakingPersonaId } else { $Session.CurrentPersonaId })
            $rate=if ($spec) { $spec.Speed } else { 1.0 }
        }
        $track=[ordered]@{
            text=$text
            startedMs=$Session.ActiveHttpHandle.StartedMs
            rate=$rate
        }
        if ($Session.ActiveHttpHandle.Levels) { $track['levels']=$Session.ActiveHttpHandle.Levels }
        return $track
    }
    if (!$text) { return $null }
    $rate=[math]::Round([math]::Pow(1.08,$Session.Config.Rate),3)
    $track=[ordered]@{
        text=$text
        startedMs=$Session.SystemSpeechStartedMs
        rate=$rate
    }
    $voicedCues=@($Session.SystemVisemes | Where-Object { $_.v -ne 'sil' })
    if ($voicedCues.Count -ge 2) {
        $track['cues']=@($Session.SystemVisemes.ToArray())
    }
    return $track
}

function Sync-EchoVoiceState($Session) {
    $vItem=''
    while ($Session.VisemeQueue.TryDequeue([ref]$vItem)) {
        $parts=$vItem.Split('|')
        if ($parts.Count -eq 4 -and $parts[0] -eq [string]$Session.UtteranceId) {
            [void]$Session.SystemVisemes.Add([ordered]@{
                t=[double]::Parse($parts[1],[cultureinfo]::InvariantCulture)
                d=[double]::Parse($parts[2],[cultureinfo]::InvariantCulture)
                v=$parts[3]
            })
        }
    }
    $eventText=''
    while ($Session.AudioEvents.TryDequeue([ref]$eventText)) {
        if (!$Session.ActiveHttpHandle -or $eventText -notmatch '(?s)^([SDE])(\d+)(?:\|(.*))?$' -or
            $Matches[2] -ne [string]$Session.UtteranceId) { continue }
        $Session.Synthesizing=$false
        if ($Matches[1] -eq 'S') { $Session.Speaking=$true; continue }
        $Session.ActiveHttpHandle=$null
        $Session.Speaking=$false
        $clean=$Session.CurrentText
        $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
        if ($Matches[1] -eq 'E') {
            $Session.LastError=$Matches[3]
            if ($Session.Config.FallbackToSystem -and $Session.Backend -eq 'system') {
                try {
                    Start-EchoSystemSpeech $Session $clean
                    $Session.CurrentText=$clean
                    $Session.Speaking=$true
                } catch { $Session.LastError+=' 本机语音也无法播放。' }
            }
        }
    }
    if ($Session.Backend -eq 'system') {
        $id=0
        while ($Session.Completed.TryDequeue([ref]$id)) {
            if ($Session.Speaking -and [math]::Abs($id) -eq $Session.UtteranceId) {
                if ($id -lt 0) { $Session.LastError='朗读失败，请检查音频输出设备。' }
                $Session.Speaking=$false
                $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
            }
        }
        # Ready before the new prompt starts can belong to the previous cancellation.
        if ($Session.Speaking -and !$Session.ActiveHttpHandle -and $Session.Synth) {
            if ($Session.Synth.State -eq 'Ready' -and $Session.Prompt.IsCompleted) {
                $Session.Speaking=$false
                $Session.CurrentText=$Session.CurrentEmotion=$Session.SpeakingPersonaId=''
            }
        }
        Receive-EchoTranscript $Session
    }
    return Get-EchoVoiceStatus $Session
}

function Close-EchoVoiceSession($Session) {
    $null=Stop-EchoSpeech $Session
    $null=Cancel-EchoPushToTalk $Session
    if ($Session.LocalWorker) {
        try { $Session.LocalWorker.Dispose() } catch {}
        $Session.LocalWorker=$null
        $Session.LocalWorkerKey=''
        $Session.LocalWorkerRoot=''
    }
    if ($Session.Synth) {
        try { $Session.Synth.Dispose() } catch {}
        $Session.Synth=$null
    }
    if ($Session.OwnsHttpClient -and $Session.HttpClient) { $Session.HttpClient.Dispose() }
    $Session.HttpClient=$null
    $Session.MemoryApiKey=''
    $Session.Disposed=$true
}

function Invoke-EchoVoiceCommand($Session,[string]$Message,[string]$LastReply='',[string]$PersonaId='') {
    $cfg=$Session.Config
    $changed=$false
    switch -Regex ($Message.Trim()) {
        '^(?:切换|使用)角色日语(?:语音)?$' {
            $null=Stop-EchoSpeech $Session
            $cfg.Provider='persona_ja'
            $cfg.TtsEnabled=$cfg.AutoSpeak=$changed=$true
            $action='provider_persona_ja'
            $text='已切换到角色日语语音（Claude 0.95× / 红莉栖 原速），切换角色时会自动换音色。'
            break
        }
        '^(?:切换|使用)(?:gsv|gpt-?sovits|早见沙织)(?:语音)?$' {
            $null=Stop-EchoSpeech $Session
            if (!$cfg.GsvBaseUrl) {
                foreach ($field in (Get-EchoGsvPreset).PSObject.Properties) { $cfg.($field.Name)=$field.Value }
            }
            $cfg.Provider='gsv_v2'
            $cfg.TtsEnabled=$changed=$true
            $action='provider_gsv'; $text='已切换到 GPT-SoVITS v2。'
            if (!$cfg.GsvRefAudioPath) { $text+=' 未指定参考音频，请确认服务端已配置默认参考。' }
            break
        }
        '^(?:切换|使用)(?:本机|系统)语音$' {
            $null=Stop-EchoSpeech $Session
            $cfg.Provider='system'
            $changed=$true
            $action='provider_system'; $text='已切换到本机语音。'
            break
        }
        '^(?:语音状态|查看语音|语音设置)$' {
            $action='status'
            $voice=if ($cfg.VoiceName) { $cfg.VoiceName } else { '系统自动选择' }
            $engine=@{ system='本机语音'; persona_ja='角色日语'; gsv_v2='GPT-SoVITS v2'; gsv_v1='GPT-SoVITS v1'; openai_tts='OpenAI TTS' }
            $flag=@('关','开')
            $text='语音合成：{0}，自动朗读：{1}，麦克风：{2}，声音：{3}，语速：{4}，音量：{5}%，正在朗读：{6}，正在聆听：{7}。' -f
                $flag[[int]$cfg.TtsEnabled],$flag[[int]$cfg.AutoSpeak],$flag[[int]$cfg.MicEnabled],$voice,
                $cfg.Rate,$cfg.Volume,$flag[[int]$Session.Speaking],$flag[[int]$Session.Listening]
            $text+=" 引擎：$($engine[$cfg.Provider])。"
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
            $result=Start-EchoSpeech $Session $body -Force -PersonaId $PersonaId
            $text=if ($result.OK) { '正在朗读。' } elseif ($Session.LastError) { $Session.LastError } else { '没有可朗读的内容。' }
            break
        }
        default { return $null }
    }
    return [pscustomobject]@{ Handled=$true; Changed=$changed; Action=$action; Text=$text }
}
