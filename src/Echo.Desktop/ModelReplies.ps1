# Requests are owned by the conversation that started them. Insert a placeholder
# before sending so a later timer notification cannot steal the reply.
$api.Blocked=$false
$api.CopiedText=''
$book.Ready=$true

function Format-EchoLatency([int]$Ms) {
    if ($Ms -lt 0) { return '' }
    return ('{0:0.1}s' -f ([Math]::Max(0.1,$Ms/1000.0)))
}

function Copy-EchoText([string]$Text) {
    $api.CopiedText=$Text
    if (!$TestUI -and $Text) {
        try { [Windows.Clipboard]::SetText($Text) } catch {}
    }
}

function Get-ActiveModelLabel {
    if (!$api.Profile.Enabled) { return '本地对话' }
    if ($api.Profile.PSObject.Properties['Name'] -and $api.Profile.Name) { return $api.Profile.Name }
    return $api.Profile.Model
}

function Sync-ModelStatus {
    $item=$book.Items[$book.Index]
    $base=Get-ActiveModelLabel
    $label=$base
    if ($item.Pending) {
        $prefix=if ($item.Pending.Streaming) {'输出中 · '} else {'生成中 · '}
        $label=$prefix+$base
    } elseif ($api.Profile.Enabled -and $null -ne $item.LastElapsedMs) {
        $label="$base · $(Format-EchoLatency $item.LastElapsedMs)"
    }
    (Get-DeskPart ModelLabel).Text='·   '+$label
    $tip=if ($api.Profile.Enabled) {
        $modeTag=if ($api.Profile.Stream) {'流式'} else {'非流式'}
        "模型：$($api.Profile.Model)（$modeTag，超时 $($api.Profile.TimeoutSec)s）· 点击打开设置"
    } else {'本地对话 · 点击打开模型设置'}
    if ($api.Profile.Enabled -and $null -ne $item.LastElapsedMs) {
        $tip+=" · 上次耗时 $(Format-EchoLatency $item.LastElapsedMs)"
    }
    (Get-DeskPart ModelLabel).ToolTip=$tip
    $pendingVis=if ($item.Pending) {'Visible'}else{'Collapsed'}
    $retryVis=if (!$item.Pending -and $api.Profile.Enabled -and $item.LastPrompt) {'Visible'}else{'Collapsed'}
    (Get-DeskPart AbortReply).Visibility=$pendingVis
    (Get-DeskPart RetryReply).Visibility=$retryVis
    $window.FindName('StationAbort').Visibility=$pendingVis
    $window.FindName('StationSettings').ToolTip="模型设置 · $label"
    $window.FindName('StationSettings').Opacity=if ($api.Profile.Enabled) {1.0}else{0.8}
    $window.FindName('PersonaNumber').Text=if ($api.Profile.Enabled) {
        if ($api.Profile.Stream) {'API / STREAM'} else {'API / ONLINE'}
    } else {'LOCAL'}
}

function Update-ModelReplyChunk($Session,[string]$Text) {
    $pending=$Session.Pending
    if (!$pending) { return }
    $wasStreaming=$pending.Streaming
    $pending.Streaming=$true
    $pending.Partial=$Text
    $pending.Place.Text=$Text
    if ([object]::ReferenceEquals($Session,$book.Items[$book.Index])) {
        $state.Text=$Text
        # Do not reinterpret partial words on every streamed token.
        if ($state.Persona.id -notin 'claude','kurisu','gpt' -or !$pending.User) { Set-EchoLive2DEmotion $Text }
        $sub=Resolve-EchoSubtitle $Text
        Set-EchoStationReply $Text
        if ($pending.Place.BodyView) { $pending.Place.BodyView.Text=$sub.Main }
        if ($pending.Place.PSObject.Properties['ZhView'] -and $pending.Place.ZhView) {
            $pending.Place.ZhView.Text=$sub.Zh
            $pending.Place.ZhView.Visibility=if ($sub.Zh) {'Visible'} else {'Collapsed'}
        }
        if ((Get-Variable -Name pet -ErrorAction SilentlyContinue) -and $pet.Active) {
            Show-EchoPetBubble $Text 10
        }
        (Get-DeskPart Transcript).ScrollToEnd()
        if (!$wasStreaming) {
            Sync-ModelStatus
            if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence }
        }
    }
}

function Complete-ModelReply($Session,[string]$Text,[bool]$Success,[int]$ElapsedMs=-1) {
    $pending=$Session.Pending
    $Session.Pending=$null
    $isProactive=($pending.PSObject.Properties['Proactive'] -and $pending.Proactive)
    if (!$Success -and $isProactive -and $pending.Fallback) {
        $Text=$pending.Fallback
        $Success=$true
    }
    $pending.Place.Text=$Text
    if (!$isProactive) { $Session.LastSucceeded=$Success }
    if ($ElapsedMs -ge 0) { $Session.LastElapsedMs=$ElapsedMs }
    $base=Get-ActiveModelLabel
    if ($Success) {
        if ($isProactive) {
            $pending.Place.Meta=if ($ElapsedMs -ge 0) { "主动陪伴 · $base · $(Format-EchoLatency $ElapsedMs)" } else { '主动陪伴' }
        } else {
            $pending.Place.Meta=if ($ElapsedMs -ge 0) { "$base · $(Format-EchoLatency $ElapsedMs)" } else { $base }
            [void]$Session.Context.Add([pscustomobject]@{User=$pending.User;Reply=$Text})
            if ($Session.Context.Count -gt 6) {$Session.Context.RemoveAt(0)}
        }
    } else {
        $pending.Place.Author='ECHO'
        $pending.Place.Meta=if ($ElapsedMs -ge 0) { "未完成 · $(Format-EchoLatency $ElapsedMs)" } else { '已中止' }
    }
    if ([object]::ReferenceEquals($Session,$book.Items[$book.Index])) {
        $pendingPersona=if ($pending.PSObject.Properties['PersonaId']) { [string]$pending.PersonaId } else { $state.Persona.id }
        if ($pendingPersona -eq $state.Persona.id) {
            $state.Text=$Text
            if ($state.Persona.id -in 'claude','kurisu','gpt' -and !$isProactive) {
                if ($Success) { Set-KurisuChatTurn $pending.User $Text -Done }
                else { $live2d.ChatTurn=$null }
            } else { Set-EchoLive2DEmotion $Text }
            Set-EchoStationReply $Text
        }
        $window.FindName('Dialogue').ScrollToTop()
        (Get-DeskPart Messages).Children.Clear()
        foreach ($turn in $Session.Turns) {Add-TurnView $turn}
        (Get-DeskPart Transcript).ScrollToEnd()
        Sync-ModelStatus
        if ($Success -and $pendingPersona -eq $state.Persona.id -and (Get-Command Speak-EchoReply -ErrorAction SilentlyContinue)) {
            Speak-EchoReply $Text -PersonaId $pendingPersona
        }
        if ($pendingPersona -eq $state.Persona.id -and (Get-Command Sync-EchoPetView -ErrorAction SilentlyContinue)) { Sync-EchoPetView $Text }
        if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence }
    }
}

function Start-ProactiveModelReply([string]$Prompt,[string]$FallbackText) {
    $item=$book.Items[$book.Index]
    if ($item.Pending) { return }
    Add-ConversationTurn '正在打个招呼…' $false '主动陪伴'
    $item.Pending=[pscustomobject]@{
        User=''; PersonaId=$state.Persona.id; Place=$item.Turns[$item.Turns.Count-1]; Job=$null
        Streaming=$false; Partial=''; Proactive=$true; Fallback=$FallbackText
    }
    try {
        $memCtx=if (Get-Command Get-ActiveMemoryContext -ErrorAction SilentlyContinue) { Get-ActiveMemoryContext } else { '' }
        $messages=New-EchoMessages $state.Persona $Prompt $item.Context $api.Profile.SystemPrompt $memCtx
        $key=Get-EchoMemoryKey $api.Profile.Endpoint
        $item.Pending.Job=Start-EchoRequest $api.Client $api.Profile $key $messages $api.Timeout
        Sync-ModelStatus
        if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence }
        Sync-PollRate
    } catch {
        Complete-ModelReply $item $FallbackText $true -1
    }
}

function Start-ModelReply([string]$Text,[switch]$IsRetry) {
    if (Get-Command Interrupt-EchoVoice -ErrorAction SilentlyContinue) { Interrupt-EchoVoice }
    $item=$book.Items[$book.Index]
    if ($item.Pending) {
        $api.Blocked=$true
        $state.Text='正在生成，请等待完成或点击「停止生成」。'
        Set-EchoStationReply $state.Text
        (Get-DeskPart ModelLabel).Text='·   请等待回复或停止生成'
        return
    }
    if ($IsRetry) {
        if ($item.Turns.Count -gt 0 -and !$item.Turns[$item.Turns.Count-1].Mine) {
            $item.Turns.RemoveAt($item.Turns.Count-1)
            (Get-DeskPart Messages).Children.Clear()
            foreach ($turn in $item.Turns) {Add-TurnView $turn}
        }
    } else {
        Add-ConversationTurn $Text $true
    }
    Set-KurisuChatTurn $Text
    $item.LastPrompt=$Text
    $item.LastSucceeded=$false
    Add-ConversationTurn $state.Text $false
    $item.Pending=[pscustomobject]@{User=$Text; PersonaId=$state.Persona.id; Place=$item.Turns[$item.Turns.Count-1]; Job=$null; Streaming=$false; Partial=''}
    Set-EchoStationReply $state.Text
    $window.FindName('Dialogue').ScrollToTop()
    try {
        $memCtx=if (Get-Command Get-ActiveMemoryContext -ErrorAction SilentlyContinue) { Get-ActiveMemoryContext } else { '' }
        $messages=New-EchoMessages $state.Persona $Text $item.Context $api.Profile.SystemPrompt $memCtx
        $key=Get-EchoMemoryKey $api.Profile.Endpoint
        $item.Pending.Job=Start-EchoRequest $api.Client $api.Profile $key $messages $api.Timeout
        Sync-ModelStatus
        if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence }
        Sync-PollRate
    } catch {
        Complete-ModelReply $item '请求未发出，请检查模型设置、地址和密钥。' $false -1
    }
}

function Retry-ModelReply {
    $item=$book.Items[$book.Index]
    if (!$api.Profile.Enabled -or $item.Pending -or !$item.LastPrompt) { return }
    if ($item.LastSucceeded -and $item.Context.Count -gt 0) {
        $item.Context.RemoveAt($item.Context.Count-1)
    }
    $state.Text='正在等待模型回复…'
    Start-ModelReply $item.LastPrompt -IsRetry
}

function Stop-ModelReply($Session) {
    if (!$Session.Pending) {return}
    $elapsed=if ($Session.Pending.Job) { [int]$Session.Pending.Job.Timer.ElapsedMilliseconds } else { -1 }
    $partial=$Session.Pending.Partial
    Close-EchoRequest $Session.Pending.Job
    $text=if ($partial -and $partial.Trim()) { "$($partial.Trim())`n`n（已停止生成）" } else { '已停止生成。' }
    Complete-ModelReply $Session $text $false $elapsed
}

function Sync-PollRate {
    if (!(Get-Variable -Name timer -ErrorAction SilentlyContinue) -or !$timer) { return }
    $active=[bool]$api.Probe
    if (!$active) {
        foreach ($item in $book.Items) {
            if ($item.Pending) { $active=$true; break }
        }
    }
    $want=if ($active) {80} else {250}
    if ($timer.Interval.TotalMilliseconds -ne $want) {
        $timer.Interval=[TimeSpan]::FromMilliseconds($want)
    }
}

function Receive-ModelReplies {
    if ($api.Probe) {
        $answer=Read-EchoResult $api.Probe
        if ($answer -and $answer.Done) {
            $api.Probe=$null
            Set-ProbeBusy $false
            (Get-ModelField Feedback).Text=if ($answer.OK) {
                "连接成功，模型已返回文本（$(Format-EchoLatency $answer.ElapsedMs)）。点击保存并应用即可使用。"
            } else {$answer.Text}
        }
    }
    foreach ($item in $book.Items) {
        if (!$item.Pending) {continue}
        $answer=Read-EchoResult $item.Pending.Job
        if ($answer) {
            if ($answer.Done) { Complete-ModelReply $item $answer.Text $answer.OK $answer.ElapsedMs }
            else { Update-ModelReplyChunk $item $answer.Text }
        }
    }
    Sync-PollRate
}

(Get-DeskPart ModelLabel).Add_MouseLeftButtonUp({Show-ModelSettings})
(Get-DeskPart AbortReply).Add_Click({Stop-ModelReply $book.Items[$book.Index]})
(Get-DeskPart RetryReply).Add_Click({Retry-ModelReply})
$window.FindName('StationAbort').Add_Click({Stop-ModelReply $book.Items[$book.Index]})
$window.Add_Closed({
    foreach ($item in $book.Items) {
        if ($item.Pending) {Close-EchoRequest $item.Pending.Job}
    }
    $api.Client.Dispose()
})
Sync-ModelStatus
