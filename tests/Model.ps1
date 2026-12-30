# A fake HTTP transport in the test process. No network, secrets or user settings.
Add-Type -ReferencedAssemblies System.Net.Http -TypeDefinition @"
using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
public sealed class EchoFixture : HttpMessageHandler {
 public int Count, Delay, ChunkDelay, Status=200;
 public readonly ManualResetEventSlim Sent = new ManualResetEventSlim(false);
 public TaskCompletionSource<bool> Hold;
 public string Address, Body, Auth, Agent, Accept, Data, ContentType="application/json";
 public string[] Chunks;
 protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage req,CancellationToken token){
  Count++;
  Address=req.RequestUri.AbsoluteUri;
  Body=await req.Content.ReadAsStringAsync().ConfigureAwait(false);
  Auth=req.Headers.Authorization==null?"":req.Headers.Authorization.ToString();
  Agent=req.Headers.UserAgent.ToString();
  Accept=req.Headers.Accept.ToString();
  var hold = Hold;
  Sent.Set();
  if (hold != null) {
   using (token.Register(() => hold.TrySetCanceled())) {
    await hold.Task.ConfigureAwait(false);
   }
  }
  await Task.Delay(Delay,token).ConfigureAwait(false);
  if (Chunks != null && Status >= 200 && Status < 300) {
   var pipe = new EchoPipeStream(Chunks, ChunkDelay);
   var res = new HttpResponseMessage((HttpStatusCode)Status) { Content = new StreamContent(pipe) };
   res.Content.Headers.ContentType = new MediaTypeHeaderValue("text/event-stream");
   return res;
  }
  var content = new StringContent(Data ?? "", Encoding.UTF8, ContentType);
  return new HttpResponseMessage((HttpStatusCode)Status){Content=content};
 }
}
public sealed class EchoPipeStream : Stream {
 private readonly string[] chunks;
 private readonly int delayMs;
 private readonly CancellationTokenSource cts = new CancellationTokenSource();
 private int index;
 private byte[] current;
 private int offset;
 public EchoPipeStream(string[] chunks, int delayMs) {
  this.chunks = chunks; this.delayMs = delayMs;
 }
 protected override void Dispose(bool disposing) {
  if (disposing) { try { cts.Cancel(); cts.Dispose(); } catch {} }
  base.Dispose(disposing);
 }
 public override bool CanRead { get { return true; } }
 public override bool CanSeek { get { return false; } }
 public override bool CanWrite { get { return false; } }
 public override long Length { get { throw new NotSupportedException(); } }
 public override long Position {
  get { throw new NotSupportedException(); }
  set { throw new NotSupportedException(); }
 }
 public override void Flush() {}
 public override long Seek(long o, SeekOrigin origin) { throw new NotSupportedException(); }
 public override void SetLength(long value) { throw new NotSupportedException(); }
 public override void Write(byte[] buffer, int offset, int count) { throw new NotSupportedException(); }
 public override int Read(byte[] buffer, int offset, int count) {
  return ReadAsync(buffer, offset, count, cts.Token).GetAwaiter().GetResult();
 }
 public override async Task<int> ReadAsync(byte[] buffer, int offset, int count, CancellationToken token) {
  using (var linked = CancellationTokenSource.CreateLinkedTokenSource(cts.Token, token)) {
   while (current == null || this.offset >= current.Length) {
    if (index >= chunks.Length) return 0;
    if (delayMs > 0) await Task.Delay(delayMs, linked.Token).ConfigureAwait(false);
    current = Encoding.UTF8.GetBytes(chunks[index++]);
    this.offset = 0;
   }
   int n = Math.Min(count, current.Length - this.offset);
   Buffer.BlockCopy(current, this.offset, buffer, offset, n);
   this.offset += n;
   return n;
  }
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
    for ($n=0;$n -lt 80;$n++) {
        Receive-ModelReplies
        if (!$api.Probe -and !$book.Items[$book.Index].Pending) {return}
        Wait-Ui 40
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
foreach ($badTemp in '-0.1','2.5','abc') {
    $rejected=$false
    try {$null=Resolve-EchoTemperature $badTemp} catch {$rejected=$true}
    Check-Model $rejected 'invalid temperature'
}
foreach ($badTimeout in '5','999','xyz') {
    $rejected=$false
    try {$null=Resolve-EchoTimeoutSec $badTimeout} catch {$rejected=$true}
    Check-Model $rejected 'invalid timeout'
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
$env:ECHO_STREAM=''
$env:ECHO_TEMPERATURE=''
$env:ECHO_TIMEOUT_SEC=''
$env:ECHO_SYSTEM_PROMPT=''
$api.Keys.Clear()
$api.Presets.Clear()
try {
    Press-Control 'OpenLounge'
    Press-Chat ModelSettings
    Wait-Ui 120
    Check-Model ((Get-ModelField Offline).IsChecked) 'starts offline'
    (Get-ModelField Address).Text='https://example.invalid/custom/v1'
    Check-Model ((Get-ModelField Online).IsChecked) 'auto-select online on edit'
    (Get-ModelField Model).Text='provider/demo-model'
    (Get-ModelField Secret).Password='demo-only'
    (Get-ModelField TempBox).Text='0.7'
    (Get-ModelField TimeoutBox).Text='45'
    (Get-ModelField SystemPromptBox).Text='你是自定义助手 {persona}。'
    (Get-ModelField PresetName).Text='演示预设'
    Press-Setting SavePreset
    Check-Model ($api.Presets.Count -eq 1 -and (Get-ModelField PresetList).Items.Count -eq 2) 'save preset'
    Check-Model (!([IO.File]::ReadAllText($apiFile).Contains('demo-only'))) 'preset no secret'
    Check-Model ((Read-ModelPresets $apiFile).Count -eq 1) 'reload presets'
    # Save a second local preset and switch back to verify preset loading & per-endpoint key cache.
    (Get-ModelField Address).Text='http://127.0.0.1:11434/v1'
    (Get-ModelField Model).Text='local-qwen'
    (Get-ModelField TempBox).Text=''
    (Get-ModelField TimeoutBox).Text='90'
    (Get-ModelField SystemPromptBox).Text=''
    (Get-ModelField PresetName).Text='本地模型'
    Press-Setting SavePreset
    Check-Model ($api.Presets.Count -eq 2) 'second preset'
    (Get-ModelField PresetList).SelectedIndex=1
    Check-Model ((Get-ModelField Model).Text -eq 'provider/demo-model' -and (Get-ModelField TempBox).Text -eq '0.7' -and (Get-ModelField TimeoutBox).Text -eq '45') 'load preset fields'
    Check-Model ((Get-ModelField KeyHint).Text.Contains('已配置')) 'per-endpoint memory key kept'
    (Get-ModelField PresetList).SelectedIndex=2
    Press-Setting DeletePreset
    Check-Model ($api.Presets.Count -eq 1) 'delete preset'
    (Get-ModelField PresetList).SelectedIndex=1
    if ($Preview) {
        $api.Dialog.UpdateLayout()
        $img=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$api.Dialog.ActualWidth,[int]$api.Dialog.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
        $img.Render($api.Dialog.Content)
        $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
        $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($img))
        $stream=[IO.File]::Create([IO.Path]::ChangeExtension($Preview,'settings.png'))
        try {$encoder.Save($stream)} finally {$stream.Dispose()}
    }
    Press-Setting Probe
    Wait-Answer
    Check-Model ((Get-ModelField Feedback).Text.Contains('成功') -and (Get-ModelField Feedback).Text.Contains('s）')) 'probe with latency'
    Check-Model ($mock.Count -eq 1 -and $mock.Auth -eq 'Bearer demo-only' -and $mock.Address -eq 'https://example.invalid/custom/v1/chat/completions') 'header'
    Check-Model ($mock.Agent.Contains('Project-ECHO/') -and $mock.Accept.Contains('application/json')) 'compat headers'
    Press-Setting Apply
    Check-Model ($api.Profile.Enabled -and !$api.Dialog) 'enable'
    Check-Model ($window.FindName('PersonaNumber').Text -eq 'API / STREAM') 'stream badge'
    Check-Model (!([IO.File]::ReadAllText($apiFile).Contains('demo-only'))) 'no plaintext secret'
    $reloaded=Read-ModelSettings $apiFile
    Check-Model ($reloaded.Model -eq 'provider/demo-model' -and $reloaded.Temperature -eq 0.7 -and $reloaded.TimeoutSec -eq 45) 'reload full profile'
    Press-Chat ModelSettings
    (Get-ModelField Address).Text='https://other.invalid'
    Press-Setting Probe
    Check-Model ($mock.Count -eq 1 -and (Get-ModelField Feedback).Text.Contains('密钥')) 'prevent key reuse'
    Press-Setting ResetPrompt
    Check-Model (!(Get-ModelField SystemPromptBox).Text) 'reset prompt'
    Press-Setting Dismiss
    # Non-streaming fallback when Stream=true and provider replies with JSON.
    $draft.Text='新的消息'
    Press-Chat Post
    Wait-Answer
    $body=$mock.Body | ConvertFrom-Json
    Check-Model ($body.messages.Count -eq 2 -and $body.model -eq 'provider/demo-model' -and $body.messages[1].content -eq '新的消息') 'no offline transcript'
    Check-Model ($body.stream -eq $true -and $body.temperature -eq 0.7 -and $body.messages[0].content.StartsWith('你是自定义助手 Claude。') -and $body.messages[0].content.Contains('日语')) 'custom params sent'
    Check-Model ($state.Text -eq '你好，测试成功！') 'unicode response'
    Check-Model ((Get-DeskPart ModelLabel).Text.Contains('s')) 'latency label'
    # Copy reply button check (without modifying real Windows clipboard in TestUI).
    $msgs=(Get-DeskPart Messages).Children
    $headerGrid=$msgs[$msgs.Count-2]
    $copyBtn=$headerGrid.Children[1].Children[0]
    $copyBtn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Check-Model ($api.CopiedText -eq '你好，测试成功！' -and $copyBtn.Content -eq '已复制') 'copy reply'
    # Real SSE streaming incremental update test.
    $mock.ChunkDelay=90
    $mock.Chunks=@(
        "data: {`"choices`":[{`"delta`":{`"role`":`"assistant`",`"content`":`"`"}}]} `n`n",
        "data: {`"choices`":[{`"delta`":{`"content`":`"流式`"}}]} `n`n",
        "data: {`"choices`":[{`"delta`":{`"content`":`"输出成功`"}}]} `n`n",
        "data: [DONE]`n`n"
    )
    Submit-Message '测试流式'
    Check-Model (Get-Live2DStatePayload).thinking 'pending gesture'
    $sawPartial=$false
    for ($step=0;$step -lt 40;$step++) {
        Receive-ModelReplies
        if ($book.Items[$book.Index].Pending -and $state.Text -eq '流式') { $sawPartial=$true }
        if (!$book.Items[$book.Index].Pending) { break }
        Wait-Ui 40
    }
    Check-Model ($sawPartial -and $state.Text -eq '流式输出成功') 'sse incremental streaming'
    # Bilingual SSE streaming hides partial [Z tag and renders Chinese subtitle below Japanese.
    $mock.ChunkDelay=60
    $mock.Chunks=@(
        "data: {`"choices`":[{`"delta`":{`"content`":`"おはよう。`"}}]} `n`n",
        "data: {`"choices`":[{`"delta`":{`"content`":`"\n[Z`"}}]} `n`n",
        "data: {`"choices`":[{`"delta`":{`"content`":`"H] 早安。`"}}]} `n`n",
        "data: [DONE]`n`n"
    )
    Submit-Message '测试双语流式'
    $hidPartialTag=$false
    for ($step=0;$step -lt 40;$step++) {
        Receive-ModelReplies
        $pTurn=$book.Items[$book.Index].Pending
        if ($pTurn -and $pTurn.Partial.Contains('[Z') -and $pTurn.Place.BodyView.Text -eq 'おはよう。' -and $pTurn.Place.ZhView.Visibility -eq 'Collapsed') {
            $hidPartialTag=$true
        }
        if (!$pTurn) { break }
        Wait-Ui 35
    }
    $biTurn=$book.Items[$book.Index].Turns[$book.Items[$book.Index].Turns.Count - 1]
    Check-Model ($hidPartialTag -and $biTurn.BodyView.Text -ceq 'おはよう。' -and $biTurn.ZhView.Text -ceq '早安。' -and $biTurn.ZhView.Visibility -eq 'Visible' -and $window.FindName('Reply').Text -ceq 'おはよう。' -and $window.FindName('ReplyZh').Text -ceq '早安。') 'bilingual sse streaming hides partial tag and renders zh subtitle'
    # Mid-stream cancel preserves partial output and does not pollute context.
    $mock.ChunkDelay=150
    $mock.Chunks=@(
        "data: {`"choices`":[{`"delta`":{`"content`":`"半截内容`"}}]} `n`n",
        "data: {`"choices`":[{`"delta`":{`"content`":`"不会到达`"}}]} `n`n",
        "data: [DONE]`n`n"
    )
    $ctxBefore=$book.Items[$book.Index].Context.Count
    Submit-Message '测试流式中断'
    for ($step=0;$step -lt 25;$step++) {
        Receive-ModelReplies
        if ($state.Text -eq '半截内容') { break }
        Wait-Ui 40
    }
    Check-Model (Get-Live2DStatePayload).speaking 'stream mouth'
    Press-Chat AbortReply
    Check-Model (!(Get-Live2DStatePayload).speaking -and !(Get-Live2DStatePayload).thinking) 'stop gesture'
    Check-Model ($state.Text.Contains('半截内容') -and $state.Text.Contains('停止') -and $book.Items[$book.Index].Context.Count -eq $ctxBefore) 'mid-stream stop keeps partial'
    $mock.Chunks=$null
    $mock.ChunkDelay=0
    # Clear back to clean session for concurrency, isolation, timeout, error, retry and bounded history checks.
    Press-Chat New
    Submit-Message '第一轮'
    Wait-Answer
    $item=$book.Items[$book.Index]
    Check-Model ($item.LastSucceeded -and $item.Context.Count -eq 1) 'first round entered context'
    # Keep the second response pending until the test explicitly switches sessions.
    $mock.Sent.Reset()
    $mock.Hold=[Threading.Tasks.TaskCompletionSource[bool]]::new()
    $timer.Start()
    Submit-Message '继续'
    Check-Model ($mock.Sent.Wait(3000)) 'second request sent'
    $body=$mock.Body | ConvertFrom-Json
    Check-Model ($body.messages.Count -eq 4 -and $body.messages[2].content -eq '你好，测试成功！' -and $body.messages[3].content -eq '继续') "context (messages=$($body.messages.Count))"
    $draft.Text='请保留草稿'
    Press-Chat Post
    $countBefore=$mock.Count
    Check-Model ($draft.Text -eq '请保留草稿') 'concurrent draft'
    Press-Chat TimerAction
    Check-Model ($state.Deadline -and $mock.Count -eq $countBefore -and $item.Pending) 'local during request'
    Press-Chat New
    Check-Model (!(Get-Live2DStatePayload).thinking) 'inactive chat does not animate'
    $mock.Hold.SetResult($true)
    $mock.Hold=$null
    Wait-Ui 1350
    Check-Model (!$item.Pending -and $item.Context.Count -eq 2 -and !$book.Items[$book.Index].Turns.Count) 'late reply isolated'
    Check-Model ((Get-DeskPart Time).Text -ne '25:00') 'timer running'
    Press-Chat Stop
    $mock.Delay=700
    $mock.Sent.Reset()
    Submit-Message '不同会话'
    Check-Model ($mock.Sent.Wait(3000)) 'new conversation sent'
    Check-Model (($mock.Body | ConvertFrom-Json).messages.Count -eq 2) 'new conversation'
    Press-Chat AbortReply
    Check-Model ($state.Text.Contains('停止') -and !$book.Items[$book.Index].Pending) 'cancel'
    $api.Timeout=40
    Submit-Message '模拟超时'
    Wait-Answer
    Check-Model ($state.Text.Contains('超时')) 'timeout'
    $api.Timeout=0
    $mock.Delay=0
    $mock.Data='demo-only'
    foreach ($code in 302,401,429,500,200) {
        $mock.Status=$code
        Submit-Message '错误处理'
        Wait-Answer
        Check-Model (!$state.Text.Contains('demo-only') -and !$book.Items[$book.Index].Context.Count) 'redacted error'
        if ($code -eq 302) { Check-Model ($state.Text.Contains('重定向')) 'redirect hint' }
    }
    # Retry last failed prompt in place without duplicating user turn.
    $turnsBeforeRetry=$book.Items[$book.Index].Turns.Count
    $mock.Status=200
    $mock.Data='{"choices":[{"message":{"content":"重试成功"}}]}'
    Press-Chat RetryReply
    Wait-Answer
    Check-Model ($state.Text -eq '重试成功' -and $book.Items[$book.Index].Turns.Count -eq $turnsBeforeRetry -and $book.Items[$book.Index].Context.Count -eq 1) 'retry last reply'
    $book.Items[$book.Index].Context.Clear()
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
    Check-Model (!(Get-Live2DStatePayload).chatTurn) 'no Kurisu cue for Claude'
    Press-Control SwitchRole
    Submit-Message '助手，帮个忙？'
    $cue=(Get-Live2DStatePayload).chatTurn
    Check-Model ($cue.user -eq '助手，帮个忙？' -and !$cue.done) 'Kurisu prompt'
    Press-Control StationAbort
    Check-Model (!(Get-Live2DStatePayload).chatTurn) 'cancel Kurisu cue'
    $mock.Delay=0
    $mock.Data='{"choices":[{"message":{"content":"突、突然说什么啊……"}}]}'
    Submit-Message '红莉栖，你真可爱。'
    $cue=(Get-Live2DStatePayload).chatTurn
    Wait-Answer
    $completed=(Get-Live2DStatePayload).chatTurn
    Check-Model ($completed.done -and $cue.id -eq $completed.id -and $completed.user -eq '红莉栖，你真可爱。' -and $completed.reply -eq '突、突然说什么啊……') 'Kurisu reply'
    Press-Control SwitchRole
    Check-Model ($state.Persona.id -eq 'gpt' -and !(Get-Live2DStatePayload).chatTurn) 'switch to gpt clears cue'
    Submit-Message '你好聪明又可爱！'
    $gptCue=(Get-Live2DStatePayload).chatTurn
    Wait-Answer
    $gptDone=(Get-Live2DStatePayload).chatTurn
    Check-Model ($gptDone.done -and $gptCue.id -eq $gptDone.id -and $gptDone.user -eq '你好聪明又可爱！') 'GPT reply cue'
    Press-Control SwitchRole
    Check-Model ($state.Persona.id -eq 'claude' -and !(Get-Live2DStatePayload).chatTurn) 'persona clears cue'
    Press-Control StationSettings
    (Get-ModelField Offline).IsChecked=$true
    Press-Setting Apply
    Check-Model (!$api.Profile.Enabled -and !$api.Dialog -and !$item.Context.Count) 'disable and reset'
    Press-Control SwitchRole
    Submit-Message '今天好累'
    $cue=(Get-Live2DStatePayload).chatTurn
    Check-Model ($cue.done -and $cue.user -eq '今天好累' -and $cue.reply -eq $state.Text) 'offline Kurisu reaction'
    Press-Control SwitchRole
    Check-Model ($state.Persona.id -eq 'gpt') 'cycle through gpt'
    Press-Control SwitchRole
    Check-Model ($state.Persona.id -eq 'claude') 'restore claude after Model test'
    $timer.Stop()
    'Model workflow OK'
} finally {
    if (Test-Path -LiteralPath $apiFile) {Remove-Item -LiteralPath $apiFile}
}
