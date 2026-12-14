# A fake HTTP transport in the test process. No network, secrets or user settings.
Add-Type -ReferencedAssemblies System.Net.Http -TypeDefinition @"
using System;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
public sealed class EchoFixture : HttpMessageHandler {
 public int Count, Delay, Status=200;
 public string Address, Body, Auth, Agent, Accept, Data;
 protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage req,CancellationToken token){
  Count++;
  Address=req.RequestUri.AbsoluteUri;
  Body=await req.Content.ReadAsStringAsync().ConfigureAwait(false);
  Auth=req.Headers.Authorization==null?"":req.Headers.Authorization.ToString();
  Agent=req.Headers.UserAgent.ToString();
  Accept=req.Headers.Accept.ToString();
  await Task.Delay(Delay,token).ConfigureAwait(false);
  return new HttpResponseMessage((System.Net.HttpStatusCode)Status){Content=new StringContent(Data)};
 }
}
"@
function Check-Model($Condition,[string]$Name) {
    if (!$Condition) {throw "Model check failed: $Name"}
}
function Press-Setting([string]$Name) {
    $button=Get-ModelField $Name
    if (!$button.IsEnabled) {throw "Disabled: $Name"}
    $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
}
function Wait-Answer {
    for ($n=0;$n -lt 50;$n++) {
        Receive-ModelReplies
        if (!$api.Probe -and !$book.Items[$book.Index].Pending) {return}
        Wait-Ui 50
    }
    throw 'Timed out waiting for fixture'
}
Check-Model ((Resolve-EchoEndpoint 'https://example.invalid') -eq 'https://example.invalid/v1/chat/completions') 'root'
Check-Model ((Resolve-EchoEndpoint 'http://127.0.0.1:1234/compat/v1/') -eq 'http://127.0.0.1:1234/compat/v1/chat/completions') 'base path'
Check-Model ((Resolve-EchoEndpoint 'https://example.invalid/a/chat/completions') -eq 'https://example.invalid/a/chat/completions') 'full'
foreach ($bad in 'http://example.invalid','ftp://localhost','https://user@example.invalid/v1','https://example.invalid/?token=demo','') {
    $rejected=$false
    try {$null=Resolve-EchoEndpoint $bad} catch {$rejected=$true}
    Check-Model $rejected 'invalid endpoint'
}
$api.Client.Dispose()
$mock=[EchoFixture]::new()
$mock.Data='{"choices":[{"message":{"content":"你好，测试成功！"}}]}'
$api.Client=[Net.Http.HttpClient]::new($mock)
$apiFile=[IO.Path]::Combine([IO.Path]::GetTempPath(),([guid]::NewGuid().ToString()+'.json'))
$env:ECHO_API_KEY=''
$env:ECHO_API_BASE_URL=''
$env:ECHO_MODEL=''
$env:ECHO_CHAT_MODE=''
try {
    Press-Control 'OpenLounge'
    Press-Chat ModelSettings
    Wait-Ui 120
    Check-Model ((Get-ModelField Offline).IsChecked) 'starts offline'
    (Get-ModelField Address).Text='https://example.invalid/custom/v1'
    Check-Model ((Get-ModelField Online).IsChecked) 'auto-select online on edit'
    (Get-ModelField Model).Text='provider/demo-model'
    (Get-ModelField Secret).Password='demo-only'
    if ($Preview) {
        $api.Dialog.UpdateLayout()
        $img=[Windows.Media.Imaging.RenderTargetBitmap]::new(516,564,96,96,[Windows.Media.PixelFormats]::Pbgra32)
        $img.Render($api.Dialog.Content)
        $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
        $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($img))
        $stream=[IO.File]::Create([IO.Path]::ChangeExtension($Preview,'settings.png'))
        try {$encoder.Save($stream)} finally {$stream.Dispose()}
    }
    Press-Setting Probe
    Wait-Answer
    Check-Model ((Get-ModelField Feedback).Text.Contains('成功')) 'probe'
    Check-Model ($mock.Count -eq 1 -and $mock.Auth -eq 'Bearer demo-only' -and $mock.Address -eq 'https://example.invalid/custom/v1/chat/completions') 'header'
    Check-Model ($mock.Agent.Contains('Project-ECHO/') -and $mock.Accept.Contains('application/json')) 'compat headers'
    Press-Setting Apply
    Check-Model ($api.Profile.Enabled -and !$api.Dialog) 'enable'
    Check-Model (!([IO.File]::ReadAllText($apiFile).Contains('demo-only'))) 'no plaintext secret'
    Check-Model ((Read-ModelSettings $apiFile).Model -eq 'provider/demo-model') 'reload'
    Press-Chat ModelSettings
    (Get-ModelField Address).Text='https://other.invalid'
    Press-Setting Probe
    Check-Model ($mock.Count -eq 1 -and (Get-ModelField Feedback).Text.Contains('密钥')) 'prevent key reuse'
    Press-Setting Dismiss
    $draft.Text='新的消息'
    Press-Chat Post
    Wait-Answer
    $body=$mock.Body | ConvertFrom-Json
    Check-Model ($body.messages.Count -eq 2 -and $body.model -eq 'provider/demo-model' -and $body.messages[1].content -eq '新的消息') 'no offline transcript'
    Check-Model ($state.Text -eq '你好，测试成功！') 'unicode response'
    $item=$book.Items[$book.Index]
    $mock.Delay=700
    $timer.Start()
    Submit-Message '继续'
    $body=$mock.Body | ConvertFrom-Json
    Check-Model ($body.messages.Count -eq 4 -and $body.messages[2].content -eq '你好，测试成功！') 'context'
    $draft.Text='请保留草稿'
    Press-Chat Post
    Check-Model ($draft.Text -eq '请保留草稿' -and $mock.Count -eq 3) 'concurrent draft'
    Press-Chat TimerAction
    Check-Model ($state.Deadline -and $mock.Count -eq 3 -and $item.Pending) 'local during request'
    Press-Chat New
    Wait-Ui 1350
    Check-Model (!$item.Pending -and $item.Context.Count -eq 2 -and !$book.Items[$book.Index].Turns.Count) 'late reply isolated'
    Check-Model ((Get-DeskPart Time).Text -ne '25:00') 'timer running'
    Press-Chat Stop
    Submit-Message '不同会话'
    Check-Model (($mock.Body | ConvertFrom-Json).messages.Count -eq 2) 'new conversation'
    Press-Chat AbortReply
    Check-Model ($state.Text.Contains('停止') -and !$book.Items[$book.Index].Pending) 'cancel'
    $api.Timeout=40
    Submit-Message '模拟超时'
    Wait-Answer
    Check-Model ($state.Text.Contains('超时')) 'timeout'
    $api.Timeout=60000
    $mock.Delay=0
    $mock.Data='demo-only'
    foreach ($code in 302,401,429,500,200) {
        $mock.Status=$code
        Submit-Message '错误处理'
        Wait-Answer
        Check-Model (!$state.Text.Contains('demo-only') -and !$book.Items[$book.Index].Context.Count) 'redacted error'
        if ($code -eq 302) { Check-Model ($state.Text.Contains('重定向')) 'redirect hint' }
    }
    $mock.Status=200
    $mock.Data=([char]0xFEFF)+'{"choices":[{"message":{"content":[{"type":"text","text":"分块"},{"type":"text","text":"回复"}]}}]}'
    Submit-Message '分块内容测试'
    Wait-Answer
    Check-Model ($state.Text -eq '分块回复') 'bom and content parts'
    $book.Items[$book.Index].Context.Clear()
    $mock.Data='{"choices":[{"message":{"content":"有效回复"}}]}'
    for ($n=0;$n -lt 8;$n++) {Submit-Message "消息$n"; Wait-Answer}
    $body=$mock.Body | ConvertFrom-Json
    Check-Model ($body.messages.Count -eq 14 -and $body.messages[1].content -eq '消息1') 'bounded history'
    Press-Chat StationView
    $mock.Delay=3000
    $inputBox.Text='取消测试'
    Press-Control Send
    Press-Control StationAbort
    Check-Model (!$book.Items[$book.Index].Pending) 'station cancel'
    Press-Control StationSettings
    (Get-ModelField Offline).IsChecked=$true
    Press-Setting Apply
    Check-Model (!$api.Profile.Enabled -and !$api.Dialog -and !$item.Context.Count) 'disable and reset'
    $timer.Stop()
    'Model workflow OK'
} finally {
    if (Test-Path -LiteralPath $apiFile) {Remove-Item -LiteralPath $apiFile}
}
