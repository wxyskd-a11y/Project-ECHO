# Standalone headless QQ & AstrBot memory bridge for Project ECHO (no WPF dependency).
param(
    [string]$BaseUrl='',
    [string]$Token='',
    [string]$Mode='',
    [string]$AllowUsers='',
    [string]$AllowGroups='',
    [switch]$SyncOnly,
    [switch]$Once,
    [int]$PollMs=1200
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. "$root\src\Echo.Persona\Persona.ps1"
. "$root\src\Echo.Core\Workflow.ps1"
. "$root\src\Echo.Core\ChatApi.ps1"
. "$root\src\Echo.Core\Planner.ps1"
. "$root\src\Echo.Memory\Memory.ps1"
. "$root\src\Echo.Bridge\AstrBotBridge.ps1"

$dataRoot=Join-Path $env:LOCALAPPDATA 'EchoDesktop'
$prefPath=Join-Path $dataRoot 'persona.txt'
$memPath=Join-Path $dataRoot 'memory.json'
$planPath=Join-Path $dataRoot 'plan.json'
$bridgePath=Join-Path $dataRoot 'bridge.json'
$modelPath=Join-Path $dataRoot 'model.json'

$personas=@(Get-EchoPersonas)
$state=New-Companion -Personas $personas -PreferredId (Read-EchoPreference $prefPath)
$memStore=Read-EchoMemoryStore $memPath
$planStore=Read-EchoPlanStore $planPath
$cfg=Read-EchoBridgeConfig $bridgePath

if ($BaseUrl) { $cfg.BaseUrl=Resolve-EchoBridgeUrl $BaseUrl }
if ($Mode -in 'coexist','takeover') { $cfg.Mode=$Mode }
if ($PSBoundParameters.ContainsKey('AllowUsers')) { $cfg.AllowUsers=ConvertTo-EchoIdList $AllowUsers }
if ($PSBoundParameters.ContainsKey('AllowGroups')) { $cfg.AllowGroups=ConvertTo-EchoIdList $AllowGroups }

# Optional model profile (reads ECHO_API_* or local model.json without persisting keys)
$modelProfile=$null
$modelKey=if ($env:ECHO_API_KEY) { $env:ECHO_API_KEY.Trim() } else { '' }
try {
    if ($env:ECHO_API_BASE_URL -and $env:ECHO_MODEL) {
        $modelProfile=New-EchoProfile -Address $env:ECHO_API_BASE_URL -Model $env:ECHO_MODEL -Enabled ($env:ECHO_CHAT_MODE -eq 'api') -Stream $false
    } elseif (Test-Path -LiteralPath $modelPath) {
        $rawModel=Get-Content -LiteralPath $modelPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $hasEp=$rawModel -and $rawModel.PSObject.Properties['Endpoint'] -and $rawModel.Endpoint
        $hasMod=$rawModel -and $rawModel.PSObject.Properties['Model'] -and $rawModel.Model
        if ($hasEp -and $hasMod) {
            $mEnabled=$rawModel.PSObject.Properties['Enabled'] -and ($rawModel.Enabled -eq $true)
            $mPrompt=if ($rawModel.PSObject.Properties['SystemPrompt'] -and $null -ne $rawModel.SystemPrompt) {[string]$rawModel.SystemPrompt} else {''}
            $modelProfile=New-EchoProfile -Address ([string]$rawModel.Endpoint) -Model ([string]$rawModel.Model) -Enabled $mEnabled -Stream $false -SystemPrompt $mPrompt
            if (!$modelKey -and !([uri]$modelProfile.Endpoint).IsLoopback) { $modelProfile.Enabled=$false }
        }
    }
} catch { $modelProfile=$null }

$client=New-EchoBridgeClient
$llmClient=New-EchoClient
$resolvedToken=Resolve-EchoBridgeToken -Config $cfg -MemoryToken $Token
$contexts=@{}

function Write-BridgeLog([string]$Text) {
    Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Text)
}

function Invoke-HeadlessMemorySync {
    $q="?include_companion=$(if($cfg.SyncCompanion){'1'}else{'0'})&include_notebook=$(if($cfg.SyncNotebook){'1'}else{'0'})"
    $pull=Invoke-EchoBridgeApi -Client $client -BaseUrl $cfg.BaseUrl -Path "/v1/memories$q" -Token $resolvedToken -TimeoutMs 6000
    if ($pull.OK -and $pull.Data) {
        $merged=Merge-EchoAstrBotMemories -Store $memStore -PersonaId $state.Persona.id -RemoteItems @($pull.Data.items)
        if ($merged.Added -gt 0 -or $merged.Updated -gt 0) {
            Write-EchoMemoryStore $memPath $memStore
        }
        $pushed=0
        if ($cfg.PushEchoMemories) {
            $localItems=Get-EchoLocalMemoriesForPush -Store $memStore -PersonaId $state.Persona.id
            $pushRes=Invoke-EchoBridgeApi -Client $client -BaseUrl $cfg.BaseUrl -Path '/v1/memories/sync' -Method 'POST' -Token $resolvedToken -Body @{
                persona_id=$state.Persona.id; persona_name=$state.Persona.name; items=$localItems; replace_persona=$true
            } -TimeoutMs 6000
            if ($pushRes.OK -and $pushRes.Data) { $pushed=[int]$pushRes.Data.total }
        }
        Write-BridgeLog "记忆同步完成（HTTP）：新增 $($merged.Added) 条，更新 $($merged.Updated) 条，跳过 $($merged.Skipped) 条；已推送 Echo 记忆 $pushed 条到 AstrBot。"
        return $true
    }
    # Offline read-only fallback
    $direct=Read-EchoAstrBotMemoriesDirect -AstrBotDataDir $cfg.AstrBotDataDir -IncludeCompanion:$cfg.SyncCompanion -IncludeNotebook:$cfg.SyncNotebook
    if ($direct -and $direct.PSObject.Properties['items'] -and $null -ne $direct.items) {
        $merged=Merge-EchoAstrBotMemories -Store $memStore -PersonaId $state.Persona.id -RemoteItems @($direct.items)
        if ($merged.Added -gt 0 -or $merged.Updated -gt 0) {
            Write-EchoMemoryStore $memPath $memStore
        }
        Write-BridgeLog "记忆同步完成（本机只读兜底）：新增 $($merged.Added) 条，更新 $($merged.Updated) 条，跳过 $($merged.Skipped) 条。"
        return $true
    }
    Write-BridgeLog "记忆同步失败：$($pull.Error)"
    return $false
}

try {
    Write-BridgeLog "Echo QQ 独立桥接启动 · 角色：$($state.Persona.name) · 地址：$($cfg.BaseUrl) · 模式：$($cfg.Mode)"
    [void](Invoke-HeadlessMemorySync)
    if ($SyncOnly) { return }

    $cfgRes=Invoke-EchoBridgeApi -Client $client -BaseUrl $cfg.BaseUrl -Path '/v1/config' -Method 'POST' -Token $resolvedToken -Body (ConvertTo-EchoBridgeConfigPayload $cfg) -TimeoutMs 5000
    if (!$cfgRes.OK) {
        Write-BridgeLog "连接桥接服务失败：$($cfgRes.Error)"
        if ($Once) { exit 1 }
    } else {
        Write-BridgeLog "已连接 AstrBot 桥接，开始监听 QQ 事件（按 Ctrl+C 停止）…"
    }

    $hb=Invoke-EchoBridgeApi -Client $client -BaseUrl $cfg.BaseUrl -Path '/v1/heartbeat' -Method 'POST' -Token $resolvedToken -Body @{client='headless'} -TimeoutMs 4000
    $cursor=if ($hb.OK -and $hb.Data -and $hb.Data.PSObject.Properties['latest_seq']) { [int]$hb.Data.latest_seq } else { 0 }
    $lastSync=Get-Date

    while ($true) {
        $evRes=Invoke-EchoBridgeApi -Client $client -BaseUrl $cfg.BaseUrl -Path "/v1/qq/events?after=$cursor&limit=30&client=headless" -Token $resolvedToken -TimeoutMs 5000
        if ($evRes.OK -and $evRes.Data) {
            foreach ($ev in @($evRes.Data.events)) {
                if ([int]$ev.seq -gt $cursor) { $cursor=[int]$ev.seq }
                $label=Format-EchoQQEventLabel $ev
                Write-BridgeLog "[$label] $($ev.text)"
                if ($ev.direction -eq 'in' -and $ev.needs_reply) {
                    $useApi=($null -ne $modelProfile -and $modelProfile.Enabled)
                    $replyObj=Resolve-EchoTakeoverReply -State $state -Text ([string]$ev.text) -PlanStore $planStore -MemoryStore $memStore -UseModel:$useApi
                    if ($replyObj.ChangedPlan) { Write-EchoPlanStore $planPath $planStore }
                    if ($replyObj.ChangedMemory) {
                        Write-EchoMemoryStore $memPath $memStore
                        [void](Invoke-HeadlessMemorySync)
                    }
                    $outText=$replyObj.Text
                    if ($replyObj.NeedsModel -and $useApi) {
                        $ctxKey=[string]$ev.unified_msg_origin
                        if (!$contexts.ContainsKey($ctxKey)) { $contexts[$ctxKey]=[Collections.ArrayList]::new() }
                        $memCtx=Format-EchoMemoryContext -Store $memStore -PersonaId $state.Persona.id
                        $msgs=New-EchoMessages $state.Persona ([string]$ev.text) $contexts[$ctxKey] $modelProfile.SystemPrompt $memCtx
                        $job=Start-EchoRequest -Client $llmClient -Profile $modelProfile -Key $modelKey -Messages $msgs -NoStream
                        while ($true) {
                            $ans=Read-EchoResult $job
                            if ($ans -and $ans.Done) {
                                if ($ans.OK) {
                                    $outText=$ans.Text
                                    [void]$contexts[$ctxKey].Add([pscustomobject]@{User=[string]$ev.text; Reply=$outText})
                                    if ($contexts[$ctxKey].Count -gt 6) { $contexts[$ctxKey].RemoveAt(0) }
                                } else { $outText=$ans.Text }
                                break
                            }
                            Start-Sleep -Milliseconds 40
                        }
                    }
                    if ($outText) {
                        $sendRes=Invoke-EchoBridgeApi -Client $client -BaseUrl $cfg.BaseUrl -Path '/v1/qq/send' -Method 'POST' -Token $resolvedToken -Body @{
                            unified_msg_origin=[string]$ev.unified_msg_origin
                            chat_type=[string]$ev.chat_type
                            target_id=$(if ($ev.chat_type -eq 'group') {[string]$ev.group_id} else {[string]$ev.user_id})
                            text=$outText
                        } -TimeoutMs 8000
                        if ($sendRes.OK) { Write-BridgeLog "[ECHO -> QQ] $outText" }
                        else { Write-BridgeLog "发送 QQ 回复失败：$($sendRes.Error)" }
                    }
                }
            }
        }
        if ($cfg.AutoSyncMinutes -gt 0 -and ((Get-Date) - $lastSync).TotalMinutes -ge $cfg.AutoSyncMinutes) {
            [void](Invoke-HeadlessMemorySync)
            $lastSync=Get-Date
        }
        if ($Once) { break }
        Start-Sleep -Milliseconds ([Math]::Max(300,$PollMs))
    }
} finally {
    $client.Dispose()
    $llmClient.Dispose()
}
