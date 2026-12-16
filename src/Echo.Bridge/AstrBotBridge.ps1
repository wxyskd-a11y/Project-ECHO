# AstrBot & QQ local bridge core for Project ECHO. Pure PowerShell 5.1, no WPF dependency.
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Net.Http

function Resolve-EchoBridgeUrl([string]$Address) {
    $value=if ($null -eq $Address) {''} else {$Address.Trim()}
    if (!$value) { $value='http://127.0.0.1:6189' }
    $uri=$null
    if ($value -match '[\s\\?#]' -or ![uri]::TryCreate($value,[UriKind]::Absolute,[ref]$uri) -or !$uri.Host -or $uri.UserInfo) {
        throw '请填写有效的桥接地址（例如 http://127.0.0.1:6189）。'
    }
    if ($uri.Scheme -ne 'https' -and !($uri.Scheme -eq 'http' -and $uri.IsLoopback)) {
        throw '远程桥接地址必须使用 HTTPS。仅本机回环地址支持 HTTP。'
    }
    return $uri.AbsoluteUri.TrimEnd('/')
}

function ConvertTo-EchoIdList($Value) {
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $out=[Collections.Generic.List[string]]::new()
    $parts=[Collections.Generic.List[string]]::new()
    if ($null -eq $Value) { return ,([string[]]@()) }
    if ($Value -is [string]) {
        foreach ($seg in ($Value -split '[\s,;，；]+')) { [void]$parts.Add([string]$seg) }
    } elseif ($Value -is [System.Collections.IEnumerable]) {
        foreach ($v in $Value) {
            if ($v -is [System.Collections.IEnumerable] -and !($v -is [string])) {
                foreach ($sub in $v) { [void]$parts.Add([string]$sub) }
            } else {
                [void]$parts.Add([string]$v)
            }
        }
    } else {
        [void]$parts.Add([string]$Value)
    }
    foreach ($p in $parts) {
        $clean=([string]$p).Trim()
        if ($clean -match '^\d{4,20}$' -and $seen.Add($clean)) {
            [void]$out.Add($clean)
        }
    }
    return ,([string[]]$out.ToArray())
}

function Format-EchoIdList($List) {
    $arr=ConvertTo-EchoIdList $List
    return ($arr -join ', ')
}

function Find-EchoAstrBotDataDir([string]$Hint='') {
    $candidates=@()
    if ($Hint -and $Hint.Trim()) { $candidates+=$Hint.Trim() }
    if ($env:ECHO_ASTRBOT_DATA) { $candidates+=$env:ECHO_ASTRBOT_DATA.Trim() }
    $candidates+='C:\AstrBot\data'
    if ($env:USERPROFILE) {
        $candidates+=(Join-Path $env:USERPROFILE 'AstrBot\data')
    }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c -PathType Container)) { return $c }
    }
    return ''
}

function New-EchoBridgeConfig {
    param(
        [bool]$Enabled=$false,
        [string]$BaseUrl='http://127.0.0.1:6189',
        [string]$AstrBotDataDir='',
        [string]$Mode='coexist',
        $AllowUsers=@(),
        $AllowGroups=@(),
        [bool]$GroupRequireAt=$true,
        [bool]$SyncCompanion=$true,
        [bool]$SyncNotebook=$true,
        [bool]$PushEchoMemories=$true,
        [bool]$InjectInGroups=$false,
        [int]$AutoSyncMinutes=5,
        [bool]$SyncQQToTranscript=$true,
        [string]$QQPlatformId='napcat',
        [string]$LastTargetType='private',
        [string]$LastTargetId=''
    )
    $cleanUrl=Resolve-EchoBridgeUrl $BaseUrl
    $cleanMode=if ($Mode -eq 'takeover') {'takeover'} else {'coexist'}
    $cleanInterval=[Math]::Max(0,[Math]::Min(120,[int]$AutoSyncMinutes))
    $cleanPlatform=if ($QQPlatformId -and $QQPlatformId.Trim()) {$QQPlatformId.Trim()} else {'napcat'}
    $cleanTargetType=if ($LastTargetType -eq 'group') {'group'} else {'private'}
    $cleanTargetId=if ($LastTargetId -and $LastTargetId.Trim() -match '^\d{4,20}$') {$LastTargetId.Trim()} else {''}
    $cleanDataDir=if ($AstrBotDataDir -and $AstrBotDataDir.Trim()) {$AstrBotDataDir.Trim()} else {''}
    return [pscustomobject]@{
        Version=1
        Enabled=[bool]$Enabled
        BaseUrl=$cleanUrl
        AstrBotDataDir=$cleanDataDir
        Mode=$cleanMode
        AllowUsers=(ConvertTo-EchoIdList $AllowUsers)
        AllowGroups=(ConvertTo-EchoIdList $AllowGroups)
        GroupRequireAt=[bool]$GroupRequireAt
        SyncCompanion=[bool]$SyncCompanion
        SyncNotebook=[bool]$SyncNotebook
        PushEchoMemories=[bool]$PushEchoMemories
        InjectInGroups=[bool]$InjectInGroups
        AutoSyncMinutes=$cleanInterval
        SyncQQToTranscript=[bool]$SyncQQToTranscript
        QQPlatformId=$cleanPlatform
        LastTargetType=$cleanTargetType
        LastTargetId=$cleanTargetId
    }
}

function Read-EchoBridgeConfig([string]$Path,[switch]$NoAutoDetect) {
    $fallbackDir=if ($NoAutoDetect) {''} else {Find-EchoAstrBotDataDir}
    if (!$Path -or !(Test-Path -LiteralPath $Path)) {
        return (New-EchoBridgeConfig -AstrBotDataDir $fallbackDir)
    }
    try {
        $raw=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        $dataDir=if ($raw.PSObject.Properties['AstrBotDataDir'] -and $raw.AstrBotDataDir) {[string]$raw.AstrBotDataDir} else {$fallbackDir}
        $enabledVal=if ($raw.PSObject.Properties['Enabled']) {$raw.Enabled -eq $true} else {$false}
        $urlVal=if ($raw.PSObject.Properties['BaseUrl'] -and $raw.BaseUrl) {[string]$raw.BaseUrl} else {'http://127.0.0.1:6189'}
        $modeVal=if ($raw.PSObject.Properties['Mode'] -and $raw.Mode) {[string]$raw.Mode} else {'coexist'}
        $usersVal=if ($raw.PSObject.Properties['AllowUsers']) {$raw.AllowUsers} else {@()}
        $groupsVal=if ($raw.PSObject.Properties['AllowGroups']) {$raw.AllowGroups} else {@()}
        $reqAtVal=if ($raw.PSObject.Properties['GroupRequireAt']) {$raw.GroupRequireAt -ne $false} else {$true}
        $compVal=if ($raw.PSObject.Properties['SyncCompanion']) {$raw.SyncCompanion -ne $false} else {$true}
        $nbVal=if ($raw.PSObject.Properties['SyncNotebook']) {$raw.SyncNotebook -ne $false} else {$true}
        $pushVal=if ($raw.PSObject.Properties['PushEchoMemories']) {$raw.PushEchoMemories -ne $false} else {$true}
        $injGrpVal=if ($raw.PSObject.Properties['InjectInGroups']) {$raw.InjectInGroups -eq $true} else {$false}
        $syncMinVal=if ($raw.PSObject.Properties['AutoSyncMinutes'] -and $null -ne $raw.AutoSyncMinutes) {[int]$raw.AutoSyncMinutes} else {5}
        $qqTransVal=if ($raw.PSObject.Properties['SyncQQToTranscript']) {$raw.SyncQQToTranscript -ne $false} else {$true}
        $platVal=if ($raw.PSObject.Properties['QQPlatformId'] -and $raw.QQPlatformId) {[string]$raw.QQPlatformId} else {'napcat'}
        $lastTypeVal=if ($raw.PSObject.Properties['LastTargetType'] -and $raw.LastTargetType) {[string]$raw.LastTargetType} else {'private'}
        $lastIdVal=if ($raw.PSObject.Properties['LastTargetId'] -and $raw.LastTargetId) {[string]$raw.LastTargetId} else {''}
        return New-EchoBridgeConfig `
            -Enabled $enabledVal `
            -BaseUrl $urlVal `
            -AstrBotDataDir $dataDir `
            -Mode $modeVal `
            -AllowUsers $usersVal `
            -AllowGroups $groupsVal `
            -GroupRequireAt $reqAtVal `
            -SyncCompanion $compVal `
            -SyncNotebook $nbVal `
            -PushEchoMemories $pushVal `
            -InjectInGroups $injGrpVal `
            -AutoSyncMinutes $syncMinVal `
            -SyncQQToTranscript $qqTransVal `
            -QQPlatformId $platVal `
            -LastTargetType $lastTypeVal `
            -LastTargetId $lastIdVal
    } catch {
        return (New-EchoBridgeConfig -AstrBotDataDir $fallbackDir)
    }
}

function Write-EchoBridgeConfig([string]$Path,$Config) {
    if (!$Path -or !$Config) { return }
    # Strictly non-secret fields only. Bridge tokens are never written to bridge.json.
    $payload=[ordered]@{
        Version=1
        Enabled=[bool]$Config.Enabled
        BaseUrl=(Resolve-EchoBridgeUrl $Config.BaseUrl)
        AstrBotDataDir=if ($Config.AstrBotDataDir) {[string]$Config.AstrBotDataDir} else {''}
        Mode=if ($Config.Mode -eq 'takeover') {'takeover'} else {'coexist'}
        AllowUsers=([string[]](ConvertTo-EchoIdList $Config.AllowUsers))
        AllowGroups=([string[]](ConvertTo-EchoIdList $Config.AllowGroups))
        GroupRequireAt=[bool]$Config.GroupRequireAt
        SyncCompanion=[bool]$Config.SyncCompanion
        SyncNotebook=[bool]$Config.SyncNotebook
        PushEchoMemories=[bool]$Config.PushEchoMemories
        InjectInGroups=[bool]$Config.InjectInGroups
        AutoSyncMinutes=[int]$Config.AutoSyncMinutes
        SyncQQToTranscript=[bool]$Config.SyncQQToTranscript
        QQPlatformId=if ($Config.QQPlatformId) {[string]$Config.QQPlatformId} else {'napcat'}
        LastTargetType=if ($Config.LastTargetType -eq 'group') {'group'} else {'private'}
        LastTargetId=if ($Config.LastTargetId) {[string]$Config.LastTargetId} else {''}
    } | ConvertTo-Json -Depth 4
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    $tmp="$Path.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tmp,$payload,[Text.Encoding]::UTF8)
        if ([IO.File]::Exists($Path)) {[IO.File]::Replace($tmp,$Path,[System.Management.Automation.Language.NullString]::Value)}
        else {[IO.File]::Move($tmp,$Path)}
    } finally {
        if ([IO.File]::Exists($tmp)) {[IO.File]::Delete($tmp)}
    }
}

function Resolve-EchoBridgeToken {
    param(
        $Config,
        [string]$MemoryToken=''
    )
    if ($MemoryToken -and $MemoryToken.Trim()) { return $MemoryToken.Trim() }
    if ($env:ECHO_BRIDGE_TOKEN -and $env:ECHO_BRIDGE_TOKEN.Trim()) { return $env:ECHO_BRIDGE_TOKEN.Trim() }
    try {
        $uri=[uri](Resolve-EchoBridgeUrl $Config.BaseUrl)
        if ($uri.IsLoopback) {
            $dataDir=Find-EchoAstrBotDataDir $Config.AstrBotDataDir
            if ($dataDir) {
                $tokFile=Join-Path $dataDir 'plugin_data\astrbot_plugin_echo_bridge\bridge_token.txt'
                if (Test-Path -LiteralPath $tokFile) {
                    $tok=(Get-Content -LiteralPath $tokFile -Raw -Encoding UTF8).Trim()
                    if ($tok.Length -ge 16) { return $tok }
                }
            }
        }
    } catch {}
    return ''
}

function Format-EchoTruncatedText([string]$Text,[int]$Limit) {
    if ($null -eq $Text) { return '' }
    $clean=($Text.Trim() -replace '[\r\n]+',' ' -replace '[\x00-\x1f]+',' ' -replace '\s+',' ').Trim()
    if ($clean.Length -le $Limit) { return $clean }
    return ($clean.Substring(0,[Math]::Max(1,$Limit-1)).TrimEnd() + '…')
}

function Merge-EchoAstrBotMemories {
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$PersonaId,
        [AllowEmptyCollection()][object[]]$RemoteItems=@(),
        [datetime]$Now=(Get-Date)
    )
    $added=0; $updated=0; $skipped=0
    foreach ($raw in @($RemoteItems)) {
        if (!$raw) { continue }
        $src=if ($raw.PSObject.Properties['source_id'] -and $raw.source_id) {[string]$raw.source_id} else {''}
        $contentRaw=if ($raw.PSObject.Properties['content'] -and $raw.content) {[string]$raw.content} else {''}
        $content=Format-EchoTruncatedText $contentRaw 300
        if (!$content) { $skipped++; continue }
        $tagRaw=if ($raw.PSObject.Properties['tag'] -and $raw.tag) {[string]$raw.tag} else {'AstrBot'}
        $tag=Format-EchoTruncatedText ($tagRaw -replace '^#+','') 24
        $pinned=[bool]($raw.PSObject.Properties['pinned'] -and $raw.pinned -eq $true)
        $stamp=if ($raw.PSObject.Properties['updated_at'] -and $raw.updated_at) {[string]$raw.updated_at} else {$Now.ToString('yyyy-MM-ddTHH:mm:ss')}

        $existingBySrc=if ($src) { Find-EchoMemoryBySource $Store $PersonaId $src } else { $null }
        if ($existingBySrc) {
            if ($existingBySrc.Content -eq $content -and $existingBySrc.Tag -eq $tag -and [bool]$existingBySrc.Pinned -eq $pinned) {
                $skipped++
                continue
            }
            try {
                [void](Update-EchoMemoryItem -Store $Store -PersonaId $PersonaId -Id $existingBySrc.Id -Content $content -Tag $tag -Pinned $pinned -Now $Now)
                $updated++
            } catch {
                $skipped++
            }
            continue
        }

        $dup=$false
        foreach ($it in (Get-EchoMemories $Store $PersonaId)) {
            if ($it.Content.Equals($content,[StringComparison]::OrdinalIgnoreCase)) { $dup=$true; break }
        }
        if ($dup) { $skipped++; continue }

        try {
            $item=New-EchoMemoryItem -PersonaId $PersonaId -Content $content -Tag $tag -Pinned $pinned -Source $src -CreatedAt $stamp -UpdatedAt $stamp -Now $Now
            [void](Add-EchoMemoryItem $Store $item)
            $added++
        } catch {
            $skipped++
        }
    }
    return [pscustomobject]@{
        Added=$added
        Updated=$updated
        Skipped=$skipped
        Total=@($RemoteItems).Count
    }
}

function Get-EchoLocalMemoriesForPush {
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$PersonaId
    )
    $list=@()
    foreach ($it in (Get-EchoMemories $Store $PersonaId)) {
        $src=if ($it.PSObject.Properties['Source'] -and $null -ne $it.Source) {[string]$it.Source} else {''}
        if ($src -and $src.StartsWith('astrbot:',[StringComparison]::OrdinalIgnoreCase)) { continue }
        $list+=[ordered]@{
            id=$it.Id
            content=$it.Content
            tag=$it.Tag
            pinned=[bool]$it.Pinned
            updated_at=$it.UpdatedAt
        }
    }
    return ,$list
}

function New-EchoBridgeClient {
    $handler=[Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect=$false
    $handler.UseCookies=$false
    $client=[Net.Http.HttpClient]::new($handler)
    $client.Timeout=[Threading.Timeout]::InfiniteTimeSpan
    return $client
}

function Start-EchoBridgeCall {
    param(
        [Parameter(Mandatory)]$Client,
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$Path,
        [string]$Method='GET',
        [string]$Token='',
        $Body=$null,
        [int]$TimeoutMs=5000,
        [string]$Tag=''
    )
    $url=(Resolve-EchoBridgeUrl $BaseUrl) + $Path
    $httpMethod=New-Object System.Net.Http.HttpMethod($Method.ToUpperInvariant())
    $req=[Net.Http.HttpRequestMessage]::new($httpMethod,$url)
    $cancel=[Threading.CancellationTokenSource]::new()
    try {
        [void]$req.Headers.Accept.Add([Net.Http.Headers.MediaTypeWithQualityHeaderValue]::new('application/json'))
        if ($Token -and $Token.Trim()) {
            [void]$req.Headers.TryAddWithoutValidation('X-Echo-Token',$Token.Trim())
        }
        if ($null -ne $Body) {
            $json=if ($Body -is [string]) {$Body} else { $Body | ConvertTo-Json -Depth 6 -Compress }
            $req.Content=[Net.Http.StringContent]::new($json,[Text.Encoding]::UTF8,'application/json')
        }
        $cancel.CancelAfter([Math]::Max(500,$TimeoutMs))
        $task=$Client.SendAsync($req,[Net.Http.HttpCompletionOption]::ResponseContentRead,$cancel.Token)
        return [pscustomobject]@{
            Tag=$Tag; Task=$task; ReadTask=$null; Response=$null; Request=$req; Cancel=$cancel
            Timer=[Diagnostics.Stopwatch]::StartNew(); Limit=$TimeoutMs; Closed=$false
        }
    } catch {
        $cancel.Dispose()
        $req.Dispose()
        throw
    }
}

function Close-EchoBridgeCall($Job) {
    if (!$Job -or $Job.Closed) { return }
    $Job.Closed=$true
    try { if (!$Job.Cancel.IsCancellationRequested) { $Job.Cancel.Cancel() } } catch {}
    try {
        if ($Job.Response) { $Job.Response.Dispose() }
        elseif ($Job.Task.Status -eq 'RanToCompletion') { $Job.Task.Result.Dispose() }
    } catch {}
    try { $Job.Request.Dispose() } catch {}
    try { $Job.Cancel.Dispose() } catch {}
}

function Read-EchoBridgeCall($Job) {
    if (!$Job) { return $null }
    $timedOut=$Job.Cancel.IsCancellationRequested -or ($Job.Timer.ElapsedMilliseconds -ge $Job.Limit)
    if (!$Job.Response) {
        if ($timedOut -and (!$Job.Task.IsCompleted -or $Job.Task.Status -eq 'Canceled')) {
            Close-EchoBridgeCall $Job
            return [pscustomobject]@{Done=$true; OK=$false; Status=0; Data=$null; Error='连接 AstrBot 桥接超时，请确认 AstrBot 已启动并启用 Echo 桥接插件。'}
        }
        if (!$Job.Task.IsCompleted) { return $null }
        if ($Job.Task.Status -ne 'RanToCompletion') {
            Close-EchoBridgeCall $Job
            return [pscustomobject]@{Done=$true; OK=$false; Status=0; Data=$null; Error='无法连接 AstrBot 本地桥接（127.0.0.1:6189），请确认插件已加载。'}
        }
        $Job.Response=$Job.Task.Result
        $Job.ReadTask=$Job.Response.Content.ReadAsByteArrayAsync()
    }
    if (!$Job.ReadTask.IsCompleted) {
        if ($timedOut) {
            Close-EchoBridgeCall $Job
            return [pscustomobject]@{Done=$true; OK=$false; Status=0; Data=$null; Error='读取 AstrBot 桥接响应超时。'}
        }
        return $null
    }
    $status=[int]$Job.Response.StatusCode
    if ($Job.ReadTask.Status -ne 'RanToCompletion') {
        Close-EchoBridgeCall $Job
        return [pscustomobject]@{Done=$true; OK=$false; Status=$status; Data=$null; Error='读取桥接响应失败。'}
    }
    $raw=[Text.Encoding]::UTF8.GetString($Job.ReadTask.Result)
    Close-EchoBridgeCall $Job
    $data=$null
    try { if ($raw) { $data=$raw | ConvertFrom-Json -ErrorAction Stop } } catch {}
    if ($status -eq 401) {
        return [pscustomobject]@{Done=$true; OK=$false; Status=401; Data=$data; Error='桥接令牌未通过验证，请检查令牌或 AstrBot 数据目录设置。'}
    }
    if ($status -lt 200 -or $status -ge 300) {
        $detail=if ($data -and $data.PSObject.Properties['error'] -and $data.error) {[string]$data.error} else {"HTTP $status"}
        return [pscustomobject]@{Done=$true; OK=$false; Status=$status; Data=$data; Error="桥接请求失败（$detail）。"}
    }
    return [pscustomobject]@{Done=$true; OK=$true; Status=$status; Data=$data; Error=''}
}

function Invoke-EchoBridgeApi {
    param(
        [Parameter(Mandatory)]$Client,
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$Path,
        [string]$Method='GET',
        [string]$Token='',
        $Body=$null,
        [int]$TimeoutMs=5000
    )
    $job=Start-EchoBridgeCall -Client $Client -BaseUrl $BaseUrl -Path $Path -Method $Method -Token $Token -Body $Body -TimeoutMs $TimeoutMs
    try {
        while ($true) {
            $res=Read-EchoBridgeCall $job
            if ($res -and $res.Done) { return $res }
            Start-Sleep -Milliseconds 15
        }
    } finally {
        Close-EchoBridgeCall $job
    }
}

function Read-EchoAstrBotMemoriesDirect {
    param(
        [string]$AstrBotDataDir='',
        [bool]$IncludeCompanion=$true,
        [bool]$IncludeNotebook=$true
    )
    $dir=Find-EchoAstrBotDataDir $AstrBotDataDir
    if (!$dir) { return $null }
    $scriptPath=Join-Path $PSScriptRoot '..\..\integrations\astrbot_plugin_echo_bridge\bridge_store.py'
    if (!(Test-Path -LiteralPath $scriptPath)) { return $null }
    $pyCandidates=@(
        (Join-Path $env:APPDATA 'uv\tools\astrbot\Scripts\python.exe'),
        'python',
        'py'
    )
    $py=''
    foreach ($cand in $pyCandidates) {
        if ($cand -eq 'python' -or $cand -eq 'py') {
            $cmd=Get-Command $cand -ErrorAction SilentlyContinue
            if ($cmd) { $py=$cmd.Source; break }
        } elseif ($cand -and (Test-Path -LiteralPath $cand)) {
            $py=$cand; break
        }
    }
    if (!$py) { return $null }
    $argList=@($scriptPath,'--astrbot-data',$dir)
    if (!$IncludeCompanion) { $argList+='--no-companion' }
    if (!$IncludeNotebook) { $argList+='--no-notebook' }
    try {
        $prevEnc=[Console]::OutputEncoding
        [Console]::OutputEncoding=[Text.Encoding]::UTF8
        try {
            $raw=& $py @argList 2>$null
        } finally {
            [Console]::OutputEncoding=$prevEnc
        }
        if ($LASTEXITCODE -ne 0 -or !$raw) { return $null }
        $joined=($raw -join "`n").Trim()
        if (!$joined) { return $null }
        return ($joined | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        return $null
    }
}

function ConvertTo-EchoBridgeConfigPayload($Config) {
    return [ordered]@{
        mode=if ($Config.Mode -eq 'takeover') {'takeover'} else {'coexist'}
        qq_platform_id=if ($Config.QQPlatformId) {[string]$Config.QQPlatformId} else {'napcat'}
        allow_users=([string[]](ConvertTo-EchoIdList $Config.AllowUsers))
        allow_groups=([string[]](ConvertTo-EchoIdList $Config.AllowGroups))
        group_require_at=[bool]$Config.GroupRequireAt
        inject_echo_memories=[bool]$Config.PushEchoMemories
        inject_in_groups=[bool]$Config.InjectInGroups
    }
}

function Format-EchoQQEventLabel($Event) {
    $dir=if ($Event.PSObject.Properties['direction']) {[string]$Event.direction} else {'in'}
    $chat=if ($Event.PSObject.Properties['chat_type']) {[string]$Event.chat_type} else {'private'}
    $sender=if ($Event.PSObject.Properties['sender_name'] -and $Event.sender_name) {[string]$Event.sender_name} elseif ($Event.PSObject.Properties['user_id']) {[string]$Event.user_id} else {'QQ'}
    $gid=if ($Event.PSObject.Properties['group_id']) {[string]$Event.group_id} else {''}
    $uid=if ($Event.PSObject.Properties['user_id']) {[string]$Event.user_id} else {''}
    if ($dir -eq 'out') {
        if ($chat -eq 'group' -and $gid) { return "QQ 群 $gid · AstrBot 回复" }
        return "QQ 私聊 $uid · AstrBot 回复"
    }
    if ($dir -eq 'echo_out') {
        if ($chat -eq 'group' -and $gid) { return "已发至 QQ 群 $gid" }
        return "已发至 QQ $uid"
    }
    if ($chat -eq 'group' -and $gid) {
        $atTag=if ($Event.PSObject.Properties['is_at_bot'] -and $Event.is_at_bot) {' @'} else {''}
        return "QQ 群 $gid · $sender$atTag"
    }
    return "QQ 私聊 · $sender"
}

function Invoke-EchoBridgeCommand([string]$Message) {
    $text=if ($null -eq $Message) {''} else {$Message.Trim()}
    if (!$text) { return $null }

    if ($text -match '^(?:同步|拉取|更新)\s*(?:AstrBot\s*)?(?:长期)?记忆$' -or $text -match '^AstrBot\s*同步(?:记忆)?$') {
        return [pscustomobject]@{Handled=$true; Action='sync_memory'}
    }
    if ($text -match '^(?:查看)?(?:QQ|qq|AstrBot|桥接)\s*状态[？?]?$') {
        return [pscustomobject]@{Handled=$true; Action='status'}
    }
    if ($text -match '^(?:发\s*QQ|发送\s*QQ|给\s*QQ)\s*群\s*(?<id>\d{4,20})\s*(?:发|说|发送)?\s*[:：]?\s*(?<body>.+)$') {
        return [pscustomobject]@{Handled=$true; Action='send_qq'; ChatType='group'; TargetId=$Matches['id']; Body=$Matches['body'].Trim()}
    }
    if ($text -match '^(?:发\s*QQ|发送\s*QQ|给\s*QQ)\s*(?:私聊|好友)?\s*(?<id>\d{4,20})\s*(?:发|说|发送)?\s*[:：]?\s*(?<body>.+)$') {
        return [pscustomobject]@{Handled=$true; Action='send_qq'; ChatType='private'; TargetId=$Matches['id']; Body=$Matches['body'].Trim()}
    }
    return $null
}

function Resolve-EchoTakeoverReply {
    param(
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)][string]$Text,
        $PlanStore=$null,
        $MemoryStore=$null,
        [bool]$UseModel=$false,
        [datetime]$Now=(Get-Date)
    )
    $clean=if ($null -eq $Text) {''} else {$Text.Trim()}
    if (!$clean) { return [pscustomobject]@{NeedsModel=$false; Text=''; ChangedPlan=$false; ChangedMemory=$false} }

    if ($PlanStore -and (Get-Command Invoke-EchoPlanCommand -ErrorAction SilentlyContinue)) {
        $pr=Invoke-EchoPlanCommand $PlanStore $clean $Now
        if ($pr -and $pr.Handled) {
            return [pscustomobject]@{NeedsModel=$false; Text=$pr.Text; ChangedPlan=[bool]$pr.Changed; ChangedMemory=$false}
        }
    }
    if ($MemoryStore -and (Get-Command Invoke-EchoMemoryCommand -ErrorAction SilentlyContinue)) {
        $mr=Invoke-EchoMemoryCommand $MemoryStore $State.Persona $clean $Now
        if ($mr -and $mr.Handled) {
            return [pscustomobject]@{NeedsModel=$false; Text=$mr.Text; ChangedPlan=$false; ChangedMemory=[bool]$mr.Changed}
        }
    }
    Invoke-CompanionEvent $State message $clean -Now $Now -UseModel:$UseModel
    if ($State.RemoteRequested) {
        return [pscustomobject]@{NeedsModel=$true; Text=''; ChangedPlan=$false; ChangedMemory=$false}
    }
    return [pscustomobject]@{NeedsModel=$false; Text=$State.Text; ChangedPlan=$false; ChangedMemory=$false}
}
