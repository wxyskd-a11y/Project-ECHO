# UI and mock-transport integration tests for QQ & AstrBot Bridge drawer, memory sync and QQ event routing.
function Check-BridgeUI($Condition,[string]$Name) {
    if (!$Condition) { throw "Bridge UI check failed: $Name" }
}

if (!('EchoBridgeUiFixture' -as [type])) {
    Add-Type -ReferencedAssemblies 'System.Net.Http' -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
public sealed class EchoBridgeUiFixture : HttpMessageHandler {
    public List<string> Requests = new List<string>();
    public int ForceEventsStatus = 200;
    public string LastBody = "";
    public string LastSendBody = "";
    public string LastSyncBody = "";
    public string MemoriesJson = "{\"ok\":true,\"counts\":{\"companion\":1,\"notebook\":1,\"echo\":0},\"items\":[{\"source_id\":\"astrbot:notebook:1\",\"source_kind\":\"notebook\",\"content\":\"手记测试约定\",\"tag\":\"手记·约定\",\"pinned\":true,\"updated_at\":\"2026-12-12T20:00:00\"},{\"source_id\":\"astrbot:companion:a1\",\"source_kind\":\"companion\",\"content\":\"陪伴记忆偏好\",\"tag\":\"陪伴记忆\",\"pinned\":false,\"updated_at\":\"2026-12-13T10:00:00\"}]}";
    public string EventsJson = "{\"ok\":true,\"latest_seq\":5,\"events\":[]}";
    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct) {
        var path = request.RequestUri.PathAndQuery;
        Requests.Add(request.Method.Method + " " + path);
        string body = request.Content != null ? await request.Content.ReadAsStringAsync() : "";
        LastBody = body;
        string payload = "{\"ok\":true}";
        int code = 200;
        if (path.StartsWith("/v1/status")) {
            payload = "{\"ok\":true,\"latest_seq\":5,\"memory_counts\":{\"companion\":1,\"notebook\":1,\"echo\":0},\"recent_targets\":[{\"chat_type\":\"private\",\"target_id\":\"100001\"},{\"chat_type\":\"group\",\"target_id\":\"200001\"}]}";
        } else if (path.StartsWith("/v1/memories/sync")) {
            LastSyncBody = body;
            payload = "{\"ok\":true,\"stored\":1,\"total\":1}";
        } else if (path.StartsWith("/v1/memories")) {
            payload = MemoriesJson;
        } else if (path.StartsWith("/v1/qq/events")) {
            code = ForceEventsStatus;
            payload = code == 200 ? EventsJson : "{\"ok\":false,\"error\":\"offline\"}";
        } else if (path.StartsWith("/v1/qq/send")) {
            LastSendBody = body;
            payload = "{\"ok\":true,\"unified_msg_origin\":\"napcat:FriendMessage:100001\",\"event\":{\"seq\":6}}";
        } else if (path.StartsWith("/v1/heartbeat")) {
            payload = "{\"ok\":true,\"latest_seq\":5,\"mode\":\"coexist\",\"takeover_active\":false}";
        } else if (path.StartsWith("/v1/config")) {
            payload = "{\"ok\":true,\"takeover_active\":false}";
        }
        var resp = new HttpResponseMessage((HttpStatusCode)code);
        resp.Content = new StringContent(payload, Encoding.UTF8, "application/json");
        return resp;
    }
}
'@
}

$prevBridgeClient=$bridge.Client
$prevBridgeConfig=$bridge.Config
$mockBridge=[EchoBridgeUiFixture]::new()
$bridge.Client=[Net.Http.HttpClient]::new($mockBridge)
$bridge.Config=New-EchoBridgeConfig -Enabled $false -BaseUrl 'http://127.0.0.1:6189' -AstrBotDataDir ''
$bridge.MemoryToken='ui-test-token-123456'
$bridge.Connected=$false
$bridge.Cursor=0
try {
    Press-Control 'OpenLounge'
    Press-Chat BridgeToggle
    Check-BridgeUI ((Get-DeskPart BridgeShelf).IsVisible -and !(Get-DeskPart Shelf).IsVisible -and !(Get-DeskPart PlanShelf).IsVisible -and !(Get-DeskPart MemoryShelf).IsVisible) 'open bridge shelf exclusively'

    # Mutual exclusion across all four shelves
    Press-Chat MemoryToggle
    Check-BridgeUI ((Get-DeskPart MemoryShelf).IsVisible -and !(Get-DeskPart BridgeShelf).IsVisible) 'memory closes bridge shelf'
    Press-Chat BridgeToggle
    Check-BridgeUI ((Get-DeskPart BridgeShelf).IsVisible -and !(Get-DeskPart MemoryShelf).IsVisible) 'bridge closes memory shelf'
    Press-Chat PlanToggle
    Check-BridgeUI ((Get-DeskPart PlanShelf).IsVisible -and !(Get-DeskPart BridgeShelf).IsVisible) 'plan closes bridge shelf'
    Press-Chat BridgeToggle

    # Seed one local Echo memory and test masked PasswordBox token entry before connecting
    [void](Add-EchoMemoryItem $memory.Store (New-EchoMemoryItem -PersonaId $state.Persona.id -Content '桌面端本地记忆测试' -Tag '桌面'))
    Check-BridgeUI ((Get-DeskPart BridgeToken) -is [Windows.Controls.PasswordBox]) 'token input is masked PasswordBox'
    (Get-DeskPart BridgeToken).Password='ui-masked-token-987654'
    Check-BridgeUI (!(Get-DeskPart BridgeTokenHint).IsVisible) 'token hint hides on password input'

    # Connect via UI button: fetches status, pulls AstrBot memories, pushes local Echo memories, populates recent target chips
    Press-Chat BridgeConnectBtn
    Check-BridgeUI ($bridge.MemoryToken -eq 'ui-masked-token-987654') 'reads token from PasswordBox'
    Check-BridgeUI ($bridge.Connected -and (Get-DeskPart BridgeToggleText).Text -eq 'QQ · 在线') 'ui connect succeeds'
    Check-BridgeUI ((Get-EchoMemories $memory.Store $state.Persona.id).Count -eq 3) 'pulled 2 astrbot memories alongside 1 local'
    Check-BridgeUI ($mockBridge.LastSyncBody.Contains('桌面端本地记忆测试') -and !$mockBridge.LastSyncBody.Contains('手记测试约定')) 'pushed only local memories back to astrbot'
    Check-BridgeUI ((Get-DeskPart BridgeRecentTargets).Children.Count -eq 2) 'rendered recent qq target chips'

    # Click first target chip (private 100001) and send message from drawer
    (Get-DeskPart BridgeRecentTargets).Children[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    Check-BridgeUI ((Get-DeskPart BridgeTargetId).Text -eq '100001' -and $bridge.SendType -eq 'private') 'recent chip populates target'
    (Get-DeskPart BridgeSendText).Text='测试从桌面发给 QQ'
    Press-Chat BridgeSendBtn
    Check-BridgeUI ($mockBridge.LastSendBody.Contains('测试从桌面发给 QQ') -and !(Get-DeskPart BridgeSendText).Text) 'drawer sends qq message'

    # Switch to takeover mode & handle incoming QQ event requiring local Echo reply
    Press-Chat BridgeModeTakeover
    Check-BridgeUI ($bridge.Config.Mode -eq 'takeover') 'ui switches to takeover mode'
    Press-Chat DismissBridge

    $incomingEv=[pscustomobject]@{
        seq=7; direction='in'; chat_type='private'; platform_id='napcat'
        unified_msg_origin='napcat:FriendMessage:100001'; user_id='100001'
        sender_name='测试好友'; group_id=''; text='几点了'; is_at_bot=$false; needs_reply=$true
    }
    $mockBridge.LastSendBody=''
    Handle-IncomingEchoQQEvent $incomingEv
    Check-BridgeUI ($mockBridge.LastSendBody.Contains('现在是')) 'takeover event routed through Echo Core and sent back to QQ'

    # Natural language chat commands in Lounge
    $draft.Text='QQ状态'
    Press-Chat Post
    Check-BridgeUI ($state.Text.Contains('已连接') -and $state.Text.Contains('Echo 接管白名单')) 'chat status command'

    $mockBridge.LastSendBody=''
    $draft.Text='发QQ 群 200001 大家晚上好'
    Press-Chat Post
    Check-BridgeUI ($mockBridge.LastSendBody.Contains('200001') -and $mockBridge.LastSendBody.Contains('大家晚上好')) 'chat send group qq command'

    # Verify consecutive poll failures surface amber reconnecting state, then auto-recover
    $mockBridge.ForceEventsStatus=503
    for ($attempt=0; $attempt -lt 3; $attempt++) {
        $bridge.LastPollAt=[datetime]::MinValue
        Step-EchoBridgeTick
        for ($w=0; $w -lt 20 -and $bridge.PollJob; $w++) { Wait-Ui 25; Step-EchoBridgeTick }
    }
    Check-BridgeUI ($bridge.Reconnecting -and (Get-DeskPart BridgeToggleText).Text -eq 'QQ · 重连中') 'poll failures enter reconnecting state'
    $mockBridge.ForceEventsStatus=200
    $bridge.LastPollAt=[datetime]::MinValue
    Step-EchoBridgeTick
    for ($w=0; $w -lt 20 -and $bridge.PollJob; $w++) { Wait-Ui 25; Step-EchoBridgeTick }
    Check-BridgeUI (!$bridge.Reconnecting -and $bridge.PollFailures -eq 0 -and (Get-DeskPart BridgeToggleText).Text -eq 'QQ · 在线') 'successful poll recovers online state'

    # Disconnect via UI
    Press-Chat BridgeToggle
    Press-Chat BridgeConnectBtn
    Check-BridgeUI (!$bridge.Connected -and (Get-DeskPart BridgeToggleText).Text -eq 'QQ') 'ui disconnect resets state'
    Press-Chat DismissBridge
    Press-Chat StationView
} finally {
    $bridge.Connected=$false
    $bridge.Client.Dispose()
    $bridge.Client=$prevBridgeClient
    $bridge.Config=$prevBridgeConfig
    $bridge.MemoryToken=''
    [void](Clear-EchoPersonaMemories $memory.Store $state.Persona.id)
    Render-EchoMemoryShelf
    Render-EchoBridgeShelf
}
'Bridge UI OK'
