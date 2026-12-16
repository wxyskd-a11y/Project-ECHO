# Pure core tests for Echo.Bridge (config validation, secret-free persistence, memory merge, NL commands, mock HTTP transport).
. "$PSScriptRoot\..\src\Echo.Persona\Persona.ps1"
. "$PSScriptRoot\..\src\Echo.Core\Workflow.ps1"
. "$PSScriptRoot\..\src\Echo.Core\Planner.ps1"
. "$PSScriptRoot\..\src\Echo.Memory\Memory.ps1"
. "$PSScriptRoot\..\src\Echo.Bridge\AstrBotBridge.ps1"

function Confirm-Bridge($Condition,[string]$Name) {
    if (!$Condition) { throw "Bridge core check failed: $Name" }
}

# 1. URL security validation (loopback HTTP ok, remote HTTP rejected, HTTPS ok)
Confirm-Bridge ((Resolve-EchoBridgeUrl 'http://127.0.0.1:6189/') -eq 'http://127.0.0.1:6189') 'loopback http'
Confirm-Bridge ((Resolve-EchoBridgeUrl 'https://bridge.example.com/') -eq 'https://bridge.example.com') 'remote https'
foreach ($badUrl in 'http://example.com:6189', 'http://user:pass@127.0.0.1:6189', 'http://127.0.0.1:6189?a=1', 'ftp://127.0.0.1:6189') {
    $rej=$false
    try { $null=Resolve-EchoBridgeUrl $badUrl } catch { $rej=$true }
    Confirm-Bridge $rej "reject bad bridge url: $badUrl"
}

# 2. ID list parsing
$ids=ConvertTo-EchoIdList '100001, 200001；abc 100001  99'
Confirm-Bridge ($ids.Count -eq 2 -and $ids[0] -eq '100001' -and $ids[1] -eq '200001') 'id list dedupe and sanitize'

# 3. Config persistence (never stores tokens)
$tmpCfg=[IO.Path]::Combine([IO.Path]::GetTempPath(),"echo-bridge-$([guid]::NewGuid()).json")
try {
    $cfg=New-EchoBridgeConfig -Enabled $true -BaseUrl 'http://127.0.0.1:6189' -Mode 'takeover' -AllowUsers '100001' -AllowGroups '200001' -GroupRequireAt $true -InjectInGroups $false -AutoSyncMinutes 10 -LastTargetType 'group' -LastTargetId '200001'
    Write-EchoBridgeConfig $tmpCfg $cfg
    $rawText=Get-Content -LiteralPath $tmpCfg -Raw -Encoding UTF8
    Confirm-Bridge (!$rawText.Contains('Token')) 'bridge.json stores no token'
    $reloaded=Read-EchoBridgeConfig $tmpCfg -NoAutoDetect
    Confirm-Bridge ($reloaded.Enabled -and $reloaded.Mode -eq 'takeover' -and $reloaded.AllowUsers[0] -eq '100001' -and $reloaded.AllowGroups[0] -eq '200001' -and $reloaded.AutoSyncMinutes -eq 10) 'config roundtrip'
} finally {
    if (Test-Path -LiteralPath $tmpCfg) { Remove-Item -LiteralPath $tmpCfg }
}

# 4. Bidirectional memory merge, deduplication, update-in-place, and local push filtering
$now=[datetime]'2026-12-16T21:00:00'
$memStore=New-EchoMemoryStore
[void](Add-EchoMemoryItem $memStore (New-EchoMemoryItem -PersonaId 'claude' -Content '我在 Echo 本地记下的习惯' -Tag '本地' -Now $now))
$remote=@(
    [pscustomobject]@{source_id='astrbot:notebook:1'; content='约定每周五一起复盘代码'; tag='手记·约定'; pinned=$true; updated_at='2026-12-12T20:00:00'},
    [pscustomobject]@{source_id='astrbot:companion:a1'; content=('非常长的记忆内容' * 60); tag='陪伴记忆'; pinned=$false; updated_at='2026-12-13T10:00:00'},
    [pscustomobject]@{source_id='astrbot:companion:dup'; content='我在 Echo 本地记下的习惯'; tag='陪伴记忆'; pinned=$false; updated_at='2026-12-14T10:00:00'}
)
$m1=Merge-EchoAstrBotMemories -Store $memStore -PersonaId 'claude' -RemoteItems $remote -Now $now
Confirm-Bridge ($m1.Added -eq 2 -and $m1.Updated -eq 0 -and $m1.Skipped -eq 1) 'initial merge adds 2 and skips local dup'
Confirm-Bridge ((Get-EchoMemories $memStore 'claude').Count -eq 3) 'merged total 3'
$nbItem=Find-EchoMemoryBySource $memStore 'claude' 'astrbot:notebook:1'
Confirm-Bridge ($null -ne $nbItem -and $nbItem.Pinned -eq $true -and $nbItem.Tag -eq '手记·约定') 'preserves notebook pin and tag'
$longItem=Find-EchoMemoryBySource $memStore 'claude' 'astrbot:companion:a1'
Confirm-Bridge ($null -ne $longItem -and $longItem.Content.Length -le 300 -and $longItem.Content.EndsWith('…')) 'truncates oversized remote memory safely'

# Second merge: identical skipped, modified updated in place
$remote2=@(
    [pscustomobject]@{source_id='astrbot:notebook:1'; content='约定每周六一起复盘代码'; tag='手记·约定'; pinned=$true; updated_at='2026-12-16T21:05:00'},
    [pscustomobject]@{source_id='astrbot:companion:a1'; content=$longItem.Content; tag='陪伴记忆'; pinned=$false; updated_at='2026-12-13T10:00:00'}
)
$m2=Merge-EchoAstrBotMemories -Store $memStore -PersonaId 'claude' -RemoteItems $remote2 -Now $now.AddMinutes(5)
Confirm-Bridge ($m2.Added -eq 0 -and $m2.Updated -eq 1 -and $m2.Skipped -eq 1) 'incremental update in place'
Confirm-Bridge ((Find-EchoMemoryBySource $memStore 'claude' 'astrbot:notebook:1').Content -eq '约定每周六一起复盘代码') 'updated content stored'

# Local push list excludes astrbot:* imported memories so no echo loop occurs
$toPush=Get-EchoLocalMemoriesForPush -Store $memStore -PersonaId 'claude'
Confirm-Bridge ($toPush.Count -eq 1 -and $toPush[0].content -eq '我在 Echo 本地记下的习惯') 'push only local non-astrbot memories'

# Source field persists across memory.json write/read
$tmpMem=[IO.Path]::Combine([IO.Path]::GetTempPath(),"echo-mem-src-$([guid]::NewGuid()).json")
try {
    Write-EchoMemoryStore $tmpMem $memStore
    $memReload=Read-EchoMemoryStore $tmpMem $now
    $reNb=Find-EchoMemoryBySource $memReload 'claude' 'astrbot:notebook:1'
    Confirm-Bridge ($null -ne $reNb -and $reNb.Source -eq 'astrbot:notebook:1') 'memory Source roundtrip'
} finally {
    if (Test-Path -LiteralPath $tmpMem) { Remove-Item -LiteralPath $tmpMem }
}

# 5. Natural language bridge commands & takeover router
$cSync=Invoke-EchoBridgeCommand '同步记忆'
Confirm-Bridge ($cSync.Handled -and $cSync.Action -eq 'sync_memory') 'nl sync command'
$cPriv=Invoke-EchoBridgeCommand '发QQ 100001 晚上好呀'
Confirm-Bridge ($cPriv.Handled -and $cPriv.Action -eq 'send_qq' -and $cPriv.ChatType -eq 'private' -and $cPriv.TargetId -eq '100001' -and $cPriv.Body -eq '晚上好呀') 'nl send private qq'
$cGrp=Invoke-EchoBridgeCommand '发QQ 群 200001 大家好'
Confirm-Bridge ($cGrp.Handled -and $cGrp.Action -eq 'send_qq' -and $cGrp.ChatType -eq 'group' -and $cGrp.TargetId -eq '200001' -and $cGrp.Body -eq '大家好') 'nl send group qq'
Confirm-Bridge ($null -eq (Invoke-EchoBridgeCommand '今天天气怎么样')) 'normal text not captured'

$st=New-Companion -Personas @(Get-EchoPersonas)
$planStore=New-EchoPlanStore
$r1=Resolve-EchoTakeoverReply -State $st -Text '专注 10' -PlanStore $planStore -MemoryStore $memStore -Now $now
Confirm-Bridge (!$r1.NeedsModel -and $null -ne $st.Deadline -and $r1.Text.Contains('10')) 'takeover routes focus'
$r2=Resolve-EchoTakeoverReply -State $st -Text '记住 #QQ 从 QQ 里记下的事' -PlanStore $planStore -MemoryStore $memStore -Now $now
Confirm-Bridge (!$r2.NeedsModel -and $r2.ChangedMemory -and (Get-EchoMemories $memStore 'claude' 'QQ').Count -eq 1) 'takeover routes memory command'
$r3=Resolve-EchoTakeoverReply -State $st -Text '聊聊近况吧' -PlanStore $planStore -MemoryStore $memStore -UseModel $true -Now $now
Confirm-Bridge ($r3.NeedsModel) 'takeover flags model request when API enabled'

# 6. Mock HTTP client test for Invoke-EchoBridgeApi (including 401 handling & token header)
if (!('EchoBridgeFixture' -as [type])) {
    Add-Type -ReferencedAssemblies 'System.Net.Http' -TypeDefinition @'
using System.Net;
using System.Net.Http;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
public sealed class EchoBridgeFixture : HttpMessageHandler {
    public int StatusCode = 200;
    public string ResponseJson = "{\"ok\":true}";
    public string LastToken = "";
    public string LastUrl = "";
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct) {
        LastUrl = request.RequestUri.ToString();
        LastToken = request.Headers.Contains("X-Echo-Token") ? string.Join("", request.Headers.GetValues("X-Echo-Token")) : "";
        var resp = new HttpResponseMessage((HttpStatusCode)StatusCode);
        resp.Content = new StringContent(ResponseJson, Encoding.UTF8, "application/json");
        return Task.FromResult(resp);
    }
}
'@
}
$mock=[EchoBridgeFixture]::new()
$mockClient=[Net.Http.HttpClient]::new($mock)
try {
    $mock.StatusCode=200
    $mock.ResponseJson='{"ok":true,"latest_seq":7,"events":[]}'
    $okRes=Invoke-EchoBridgeApi -Client $mockClient -BaseUrl 'http://127.0.0.1:6189' -Path '/v1/qq/events?after=0' -Token 'secret-tok-123456'
    Confirm-Bridge ($okRes.OK -and $okRes.Data.latest_seq -eq 7 -and $mock.LastToken -eq 'secret-tok-123456') 'http api sends token and parses json'

    $mock.StatusCode=401
    $mock.ResponseJson='{"ok":false,"error":"unauthorized"}'
    $badRes=Invoke-EchoBridgeApi -Client $mockClient -BaseUrl 'http://127.0.0.1:6189' -Path '/v1/status' -Token 'wrong'
    Confirm-Bridge (!$badRes.OK -and $badRes.Status -eq 401 -and $badRes.Error.Contains('令牌')) 'http api surfaces 401 clearly'
} finally {
    $mockClient.Dispose()
}

'Bridge core OK'
