# Requests are owned by the conversation that started them. Insert a placeholder
# before sending so a later timer notification cannot steal the reply.
$api.Blocked=$false
$book.Ready=$true
function Sync-ModelStatus {
    $item=$book.Items[$book.Index]
    $label=if ($api.Profile.Enabled) {$api.Profile.Model} else {'本地对话'}
    if ($item.Pending) {$label='生成中 · '+$label}
    (Get-DeskPart ModelLabel).Text='·   '+$label
    (Get-DeskPart ModelLabel).ToolTip=$label
    $visibility=if ($item.Pending) {'Visible'}else{'Collapsed'}
    (Get-DeskPart AbortReply).Visibility=$visibility
    $window.FindName('StationAbort').Visibility=$visibility
    $window.FindName('StationSettings').ToolTip="模型设置 · $label"
    $window.FindName('StationSettings').Opacity=if ($api.Profile.Enabled) {1.0}else{0.8}
    $window.FindName('PersonaNumber').Text=if ($api.Profile.Enabled) {'API / ONLINE'}else{'LOCAL'}
}

function Complete-ModelReply($Session,[string]$Text,[bool]$Success) {
    $pending=$Session.Pending
    $Session.Pending=$null
    $pending.Place.Text=$Text
    if ($Success) {
        [void]$Session.Context.Add([pscustomobject]@{User=$pending.User;Reply=$Text})
        if ($Session.Context.Count -gt 6) {$Session.Context.RemoveAt(0)}
    } else {
        $pending.Place.Author='ECHO'
    }
    if ([object]::ReferenceEquals($Session,$book.Items[$book.Index])) {
        $state.Text=$Text
        $window.FindName('Reply').Text=$Text
        $window.FindName('Dialogue').ScrollToTop()
        (Get-DeskPart Messages).Children.Clear()
        foreach ($turn in $Session.Turns) {Add-TurnView $turn}
        (Get-DeskPart Transcript).ScrollToEnd()
        Sync-ModelStatus
    }
}

function Start-ModelReply([string]$Text) {
    $item=$book.Items[$book.Index]
    if ($item.Pending) {
        $api.Blocked=$true
        $state.Text='正在生成，请等待完成或点击「停止生成」。'
        $window.FindName('Reply').Text=$state.Text
        (Get-DeskPart ModelLabel).Text='·   请等待回复或停止生成'
        return
    }
    Add-ConversationTurn $Text $true
    Add-ConversationTurn $state.Text $false
    $item.Pending=[pscustomobject]@{User=$Text; Place=$item.Turns[$item.Turns.Count-1]; Job=$null}
    $window.FindName('Reply').Text=$state.Text
    $window.FindName('Dialogue').ScrollToTop()
    try {
        $messages=New-EchoMessages $state.Persona $Text $item.Context
        $key=if ($api.Profile.Endpoint -ceq $api.KeyEndpoint) {$env:ECHO_API_KEY} else {''}
        $item.Pending.Job=Start-EchoRequest $api.Client $api.Profile $key $messages $api.Timeout
        Sync-ModelStatus
    } catch {
        Complete-ModelReply $item '请求未发出，请检查模型设置、地址和密钥。' $false
    }
}

function Stop-ModelReply($Session) {
    if (!$Session.Pending) {return}
    Close-EchoRequest $Session.Pending.Job
    Complete-ModelReply $Session '已停止生成。' $false
}

function Receive-ModelReplies {
    if ($api.Probe) {
        $answer=Read-EchoResult $api.Probe
        if ($answer) {
            $api.Probe=$null
            Set-ProbeBusy $false
            (Get-ModelField Feedback).Text=if ($answer.OK) {'连接成功，模型已返回文本。点击保存并应用即可使用。'} else {$answer.Text}
        }
    }
    foreach ($item in $book.Items) {
        if (!$item.Pending) {continue}
        $answer=Read-EchoResult $item.Pending.Job
        if ($answer) { Complete-ModelReply $item $answer.Text $answer.OK }
    }
}

(Get-DeskPart AbortReply).Add_Click({Stop-ModelReply $book.Items[$book.Index]})
$window.FindName('StationAbort').Add_Click({Stop-ModelReply $book.Items[$book.Index]})
$window.Add_Closed({
    foreach ($item in $book.Items) {
        if ($item.Pending) {Close-EchoRequest $item.Pending.Job}
    }
    $api.Client.Dispose()
})
Sync-ModelStatus
