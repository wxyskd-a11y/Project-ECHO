# QQ & AstrBot bidirectional bridge drawer and non-blocking event/memory sync for Echo Desktop.
$bridge=@{
    Path=Join-Path $env:LOCALAPPDATA 'EchoDesktop\bridge.json'
    Config=$null
    Client=New-EchoBridgeClient
    MemoryToken=''
    Connected=$false
    Reconnecting=$false
    PollFailures=0
    Cursor=0
    LastPollAt=[datetime]::MinValue
    LastAutoSyncAt=[datetime]::MinValue
    PollJob=$null
    PullMemJob=$null
    PushMemJob=$null
    NeedMemoryPush=$false
    PendingReplies=[Collections.ArrayList]::new()
    RecentTargets=@()
    MemoryCounts=$null
    SendType='private'
    Contexts=@{}
}
if ($TestUI) {
    $bridge.Config=New-EchoBridgeConfig -Enabled $false -AstrBotDataDir ''
} else {
    $bridge.Config=Read-EchoBridgeConfig $bridge.Path
}
$bridge.SendType=$bridge.Config.LastTargetType

function Save-EchoBridgeSettings {
    if (!$TestUI) {
        try { Write-EchoBridgeConfig $bridge.Path $bridge.Config } catch {}
    }
}

function Get-EchoBridgeActiveToken {
    return (Resolve-EchoBridgeToken -Config $bridge.Config -MemoryToken $bridge.MemoryToken)
}

function Set-BridgeFeedback([string]$Text='') {
    $fb=Get-DeskPart BridgeFeedback
    $fb.Text=$Text
    $fb.Visibility=if ($Text) {'Visible'} else {'Collapsed'}
}

function Sync-BridgeHints {
    (Get-DeskPart BridgeUrlHint).Visibility=if ((Get-DeskPart BridgeUrl).Text) {'Collapsed'} else {'Visible'}
    (Get-DeskPart BridgeTokenHint).Visibility=if ((Get-DeskPart BridgeToken).Password) {'Collapsed'} else {'Visible'}
    (Get-DeskPart BridgeAllowUsersHint).Visibility=if ((Get-DeskPart BridgeAllowUsers).Text) {'Collapsed'} else {'Visible'}
    (Get-DeskPart BridgeAllowGroupsHint).Visibility=if ((Get-DeskPart BridgeAllowGroups).Text) {'Collapsed'} else {'Visible'}
    (Get-DeskPart BridgeTargetIdHint).Visibility=if ((Get-DeskPart BridgeTargetId).Text) {'Collapsed'} else {'Visible'}
    (Get-DeskPart BridgeSendTextHint).Visibility=if ((Get-DeskPart BridgeSendText).Text) {'Collapsed'} else {'Visible'}
}

function Sync-BridgeModeButtons {
    $gold=$lounge.Resources['Gold']
    $faded=$lounge.Resources['Faded']
    $activeBg=[Windows.Media.BrushConverter]::new().ConvertFromString('#362A1F')
    $idleBg=[Windows.Media.Brushes]::Transparent
    foreach ($pair in @(@('BridgeModeCoexist','coexist'),@('BridgeModeTakeover','takeover'))) {
        $btn=Get-DeskPart $pair[0]
        $sel=($bridge.Config.Mode -eq $pair[1])
        $btn.Foreground=if ($sel) {$gold} else {$faded}
        $btn.BorderBrush=if ($sel) {$gold} else {[Windows.Media.Brushes]::Transparent}
        $btn.Background=if ($sel) {$activeBg} else {$idleBg}
    }
    foreach ($pair in @(@('BridgeSendPrivate','private'),@('BridgeSendGroup','group'))) {
        $btn=Get-DeskPart $pair[0]
        $sel=($bridge.SendType -eq $pair[1])
        $btn.Foreground=if ($sel) {$gold} else {$faded}
        $btn.BorderBrush=if ($sel) {$gold} else {[Windows.Media.Brushes]::Transparent}
        $btn.Background=if ($sel) {$activeBg} else {$idleBg}
    }
}

function Render-EchoBridgeTargets {
    $wrap=Get-DeskPart BridgeRecentTargets
    $wrap.Children.Clear()
    $conv=[Windows.Media.BrushConverter]::new()
    $bg=$conv.ConvertFromString('#1B1612')
    $border=$conv.ConvertFromString('#47382B')
    $faded=$lounge.Resources['Faded']
    $shown=0
    foreach ($t in @($bridge.RecentTargets)) {
        if (!$t -or !$t.target_id) { continue }
        if ($shown -ge 6) { break }
        $kind=if ($t.chat_type -eq 'group') {'群'} else {'私聊'}
        $chip=[Windows.Controls.Button]::new()
        $chip.Content="$kind $($t.target_id)"
        $chip.FontSize=10.5
        $chip.Foreground=$faded
        $chip.Background=$bg
        $chip.BorderBrush=$border
        $chip.Padding=[Windows.Thickness]::new(7,2,7,2)
        $chip.Margin=[Windows.Thickness]::new(0,0,5,4)
        $chip.Tag=[pscustomobject]@{Type=$t.chat_type; Id=$t.target_id}
        $chip.Add_Click({
            $info=$this.Tag
            $bridge.SendType=$info.Type
            (Get-DeskPart BridgeTargetId).Text=$info.Id
            $bridge.Config.LastTargetType=$info.Type
            $bridge.Config.LastTargetId=$info.Id
            Sync-BridgeModeButtons
            Sync-BridgeHints
        })
        [void]$wrap.Children.Add($chip)
        $shown++
    }
}

function Render-EchoBridgeShelf {
    $c=$bridge.Config
    (Get-DeskPart BridgeUrl).Text=$c.BaseUrl
    (Get-DeskPart BridgeAllowUsers).Text=(Format-EchoIdList $c.AllowUsers)
    (Get-DeskPart BridgeAllowGroups).Text=(Format-EchoIdList $c.AllowGroups)
    (Get-DeskPart BridgeSyncQQ).IsChecked=[bool]$c.SyncQQToTranscript
    (Get-DeskPart BridgeGroupRequireAt).IsChecked=[bool]$c.GroupRequireAt
    (Get-DeskPart BridgeSyncCompanion).IsChecked=[bool]$c.SyncCompanion
    (Get-DeskPart BridgeSyncNotebook).IsChecked=[bool]$c.SyncNotebook
    (Get-DeskPart BridgePushEcho).IsChecked=[bool]$c.PushEchoMemories
    (Get-DeskPart BridgeInjectGroups).IsChecked=[bool]$c.InjectInGroups
    if (!(Get-DeskPart BridgeTargetId).Text -and $c.LastTargetId) {
        (Get-DeskPart BridgeTargetId).Text=$c.LastTargetId
    }

    $conv=[Windows.Media.BrushConverter]::new()
    if ($bridge.Connected -and $bridge.Reconnecting) {
        (Get-DeskPart BridgeDot).Fill=$conv.ConvertFromString('#E9A466')
        (Get-DeskPart BridgeStatusText).Text='重连中 · 等待 AstrBot'
        (Get-DeskPart BridgeStatusText).Foreground=$lounge.Resources['Gold']
        (Get-DeskPart BridgeConnectBtn).Content='断开'
        (Get-DeskPart BridgeToggleText).Text='QQ · 重连中'
    } elseif ($bridge.Connected) {
        $modeZh=if ($c.Mode -eq 'takeover') {'接管'} else {'共存'}
        (Get-DeskPart BridgeDot).Fill=$conv.ConvertFromString('#74C69D')
        (Get-DeskPart BridgeStatusText).Text="已连接 · $modeZh"
        (Get-DeskPart BridgeStatusText).Foreground=$conv.ConvertFromString('#74C69D')
        (Get-DeskPart BridgeConnectBtn).Content='断开'
        (Get-DeskPart BridgeToggleText).Text='QQ · 在线'
    } else {
        (Get-DeskPart BridgeDot).Fill=$conv.ConvertFromString('#7D6C5A')
        (Get-DeskPart BridgeStatusText).Text='未连接'
        (Get-DeskPart BridgeStatusText).Foreground=$lounge.Resources['Faded']
        (Get-DeskPart BridgeConnectBtn).Content='连接'
        (Get-DeskPart BridgeToggleText).Text='QQ'
    }

    if ($bridge.MemoryCounts) {
        $mc=$bridge.MemoryCounts
        (Get-DeskPart BridgeMemoryStats).Text="陪伴 $($mc.companion) · 手记 $($mc.notebook) · Echo $($mc.echo)"
    }
    Sync-BridgeModeButtons
    Sync-BridgeHints
    Render-EchoBridgeTargets
}

function Read-BridgeFormIntoConfig {
    $rawUrl=(Get-DeskPart BridgeUrl).Text
    $cleanUrl=Resolve-EchoBridgeUrl $rawUrl
    $tok=(Get-DeskPart BridgeToken).Password.Trim()
    if ($tok) { $bridge.MemoryToken=$tok }
    $bridge.Config.BaseUrl=$cleanUrl
    $bridge.Config.AllowUsers=ConvertTo-EchoIdList (Get-DeskPart BridgeAllowUsers).Text
    $bridge.Config.AllowGroups=ConvertTo-EchoIdList (Get-DeskPart BridgeAllowGroups).Text
    $bridge.Config.SyncQQToTranscript=[bool](Get-DeskPart BridgeSyncQQ).IsChecked
    $bridge.Config.GroupRequireAt=[bool](Get-DeskPart BridgeGroupRequireAt).IsChecked
    $bridge.Config.SyncCompanion=[bool](Get-DeskPart BridgeSyncCompanion).IsChecked
    $bridge.Config.SyncNotebook=[bool](Get-DeskPart BridgeSyncNotebook).IsChecked
    $bridge.Config.PushEchoMemories=[bool](Get-DeskPart BridgePushEcho).IsChecked
    $bridge.Config.InjectInGroups=[bool](Get-DeskPart BridgeInjectGroups).IsChecked
    $bridge.Config.LastTargetType=$bridge.SendType
    $tid=(Get-DeskPart BridgeTargetId).Text.Trim()
    if ($tid -match '^\d{4,20}$') { $bridge.Config.LastTargetId=$tid }
}

function Push-EchoBridgeConfigToServer {
    if (!$bridge.Connected) { return $null }
    $tok=Get-EchoBridgeActiveToken
    return (Invoke-EchoBridgeApi -Client $bridge.Client -BaseUrl $bridge.Config.BaseUrl -Path '/v1/config' -Method 'POST' -Token $tok -Body (ConvertTo-EchoBridgeConfigPayload $bridge.Config) -TimeoutMs 4000)
}

function Queue-EchoMemoryPushToAstrBot {
    if ($TestUI -or !$bridge.Connected -or !$bridge.Config.PushEchoMemories) { return }
    $bridge.NeedMemoryPush=$true
}

function Invoke-EchoDesktopMemorySync([switch]$Silent) {
    $tok=Get-EchoBridgeActiveToken
    $c=$bridge.Config
    $q="?include_companion=$(if($c.SyncCompanion){'1'}else{'0'})&include_notebook=$(if($c.SyncNotebook){'1'}else{'0'})"
    $pull=Invoke-EchoBridgeApi -Client $bridge.Client -BaseUrl $c.BaseUrl -Path "/v1/memories$q" -Token $tok -TimeoutMs 5000
    $sourceTag='AstrBot 桥接'
    $remoteItems=$null

    if ($pull.OK -and $pull.Data) {
        $remoteItems=@($pull.Data.items)
        if ($pull.Data.PSObject.Properties['counts']) { $bridge.MemoryCounts=$pull.Data.counts }
    } elseif (!$TestUI) {
        $direct=Read-EchoAstrBotMemoriesDirect -AstrBotDataDir $c.AstrBotDataDir -IncludeCompanion:$c.SyncCompanion -IncludeNotebook:$c.SyncNotebook
        if ($direct -and $direct.PSObject.Properties['items']) {
            $remoteItems=@($direct.items)
            $sourceTag='本机只读兜底'
            if ($direct.PSObject.Properties['counts']) { $bridge.MemoryCounts=$direct.counts }
            if ($direct.PSObject.Properties['targets']) { $bridge.RecentTargets=@($direct.targets) }
        }
    }

    if ($null -eq $remoteItems) {
        $msg="同步失败：$($pull.Error)"
        if (!$Silent) { Set-BridgeFeedback $msg }
        return [pscustomobject]@{OK=$false; Text=$msg}
    }

    $merged=Merge-EchoAstrBotMemories -Store $memory.Store -PersonaId $state.Persona.id -RemoteItems $remoteItems
    if ($merged.Added -gt 0 -or $merged.Updated -gt 0) {
        Save-EchoMemory
        Render-EchoMemoryShelf
    }

    $pushed=0
    if ($pull.OK -and $c.PushEchoMemories) {
        $localItems=Get-EchoLocalMemoriesForPush -Store $memory.Store -PersonaId $state.Persona.id
        $pushRes=Invoke-EchoBridgeApi -Client $bridge.Client -BaseUrl $c.BaseUrl -Path '/v1/memories/sync' -Method 'POST' -Token $tok -Body @{
            persona_id=$state.Persona.id; persona_name=$state.Persona.name; items=$localItems; replace_persona=$true
        } -TimeoutMs 5000
        if ($pushRes.OK -and $pushRes.Data) {
            $pushed=[int]$pushRes.Data.total
            if ($bridge.MemoryCounts) {
                $bridge.MemoryCounts=[pscustomobject]@{
                    companion=$bridge.MemoryCounts.companion
                    notebook=$bridge.MemoryCounts.notebook
                    echo=$pushed
                }
            }
        }
    }

    $bridge.LastAutoSyncAt=Get-Date
    $summary="已从 $sourceTag 同步记忆：新增 $($merged.Added) 条，更新 $($merged.Updated) 条，跳过 $($merged.Skipped) 条"
    if ($pull.OK -and $c.PushEchoMemories) { $summary+="；已共享 $pushed 条 Echo 记忆给 AstrBot" }
    $summary+='。'
    Render-EchoBridgeShelf
    if (!$Silent) { Set-BridgeFeedback $summary }
    return [pscustomobject]@{OK=$true; Text=$summary; Merged=$merged; Pushed=$pushed}
}

function Connect-EchoAstrBotBridge([switch]$Silent) {
    try {
        if ((Get-DeskPart BridgeShelf).IsVisible) { Read-BridgeFormIntoConfig }
    } catch {
        if (!$Silent) { Set-BridgeFeedback $_.Exception.Message }
        return $false
    }
    $tok=Get-EchoBridgeActiveToken
    $st=Invoke-EchoBridgeApi -Client $bridge.Client -BaseUrl $bridge.Config.BaseUrl -Path '/v1/status' -Token $tok -TimeoutMs 4000
    if (!$st.OK) {
        $bridge.Connected=$false
        Render-EchoBridgeShelf
        if (!$Silent) { Set-BridgeFeedback $st.Error }
        return $false
    }
    $bridge.Connected=$true
    $bridge.Reconnecting=$false
    $bridge.PollFailures=0
    $bridge.Config.Enabled=$true
    if ($st.Data) {
        if ($st.Data.PSObject.Properties['latest_seq']) { $bridge.Cursor=[int]$st.Data.latest_seq }
        if ($st.Data.PSObject.Properties['memory_counts']) { $bridge.MemoryCounts=$st.Data.memory_counts }
        if ($st.Data.PSObject.Properties['recent_targets']) { $bridge.RecentTargets=@($st.Data.recent_targets) }
    }
    [void](Push-EchoBridgeConfigToServer)
    [void](Invoke-EchoBridgeApi -Client $bridge.Client -BaseUrl $bridge.Config.BaseUrl -Path '/v1/heartbeat' -Method 'POST' -Token $tok -Body @{client='desktop'} -TimeoutMs 3000)
    $syncRes=Invoke-EchoDesktopMemorySync -Silent:$Silent
    Save-EchoBridgeSettings
    Render-EchoBridgeShelf
    if (!$Silent) {
        $modeLabel=if ($bridge.Config.Mode -eq 'takeover') {'Echo 接管白名单'} else {'共存联动'}
        $extra=if ($syncRes.OK) {" $($syncRes.Text)"} else {''}
        Set-BridgeFeedback "已连接 AstrBot（$modeLabel）。$extra"
    }
    return $true
}

function Disconnect-EchoAstrBotBridge {
    $bridge.Connected=$false
    $bridge.Reconnecting=$false
    $bridge.PollFailures=0
    $bridge.Config.Enabled=$false
    if ($bridge.PollJob) { Close-EchoBridgeCall $bridge.PollJob; $bridge.PollJob=$null }
    if ($bridge.PullMemJob) { Close-EchoBridgeCall $bridge.PullMemJob; $bridge.PullMemJob=$null }
    if ($bridge.PushMemJob) { Close-EchoBridgeCall $bridge.PushMemJob; $bridge.PushMemJob=$null }
    Save-EchoBridgeSettings
    Render-EchoBridgeShelf
    Set-BridgeFeedback '已断开与 AstrBot 的实时连接（AstrBot 将继续独立正常回复 QQ）。'
}

function Send-EchoQQMessage([string]$ChatType,[string]$TargetId,[string]$Body,[string]$Umo='') {
    $cleanBody=if ($null -eq $Body) {''} else {$Body.Trim()}
    if (!$cleanBody) { return [pscustomobject]@{OK=$false; Error='请输入要发送的消息内容。'} }
    $cleanType=if ($ChatType -eq 'group') {'group'} else {'private'}
    $cleanTarget=if ($null -eq $TargetId) {''} else {$TargetId.Trim()}
    if (!$Umo -and $cleanTarget -notmatch '^\d{4,20}$') {
        return [pscustomobject]@{OK=$false; Error='请填写有效的 QQ 号或群号。'}
    }
    $tok=Get-EchoBridgeActiveToken
    $payload=[ordered]@{
        chat_type=$cleanType
        target_id=$cleanTarget
        platform_id=$bridge.Config.QQPlatformId
        text=$cleanBody
    }
    if ($Umo) { $payload['unified_msg_origin']=$Umo }
    $res=Invoke-EchoBridgeApi -Client $bridge.Client -BaseUrl $bridge.Config.BaseUrl -Path '/v1/qq/send' -Method 'POST' -Token $tok -Body $payload -TimeoutMs 8000
    if ($res.OK) {
        if ($res.Data -and $res.Data.PSObject.Properties['event'] -and $res.Data.event -and [int]$res.Data.event.seq -gt $bridge.Cursor) {
            $bridge.Cursor=[int]$res.Data.event.seq
        }
        $bridge.Config.LastTargetType=$cleanType
        if ($cleanTarget) { $bridge.Config.LastTargetId=$cleanTarget }
        Save-EchoBridgeSettings
        return [pscustomobject]@{OK=$true; Error=''}
    }
    return [pscustomobject]@{OK=$false; Error=$res.Error}
}

function Handle-IncomingEchoQQEvent($Event) {
    if (!$Event) { return }
    if ([int]$Event.seq -gt $bridge.Cursor) { $bridge.Cursor=[int]$Event.seq }
    $dir=if ($Event.PSObject.Properties['direction']) {[string]$Event.direction} else {'in'}
    $text=if ($Event.PSObject.Properties['text']) {[string]$Event.text} else {''}
    if (!$text.Trim()) { return }
    if ($dir -eq 'echo_out') { return }

    $label=Format-EchoQQEventLabel $Event
    if ($bridge.Config.SyncQQToTranscript) {
        if ($dir -eq 'in') {
            Add-ConversationTurn "[$label] $text" $true
        } else {
            Add-ConversationTurn $text $false $label
        }
        $state.Text=$text
        $window.FindName('Reply').Text=$text
        Set-EchoLive2DEmotion $text
        Show-Signal $true
    }

    if ($dir -eq 'in' -and $Event.PSObject.Properties['needs_reply'] -and $Event.needs_reply) {
        $before=$state.Deadline
        $replyObj=Resolve-EchoTakeoverReply -State $state -Text $text -PlanStore $planner.Store -MemoryStore $memory.Store -UseModel:$api.Profile.Enabled
        if ($replyObj.ChangedPlan) { Save-EchoPlanner; Render-EchoPlanShelf }
        if ($replyObj.ChangedMemory) { Save-EchoMemory; Render-EchoMemoryShelf; Queue-EchoMemoryPushToAstrBot }
        if (!$before -and $state.Deadline) { $ui.Total=[Math]::Round(($state.Deadline-(Get-Date)).TotalSeconds) }
        if ($before -and !$state.Deadline) { $planner.Store.ActivePlanId=''; Render-EchoPlanShelf }
        Update-CompanionView

        $umo=if ($Event.PSObject.Properties['unified_msg_origin']) {[string]$Event.unified_msg_origin} else {''}
        $chatType=if ($Event.PSObject.Properties['chat_type']) {[string]$Event.chat_type} else {'private'}
        $targetId=if ($chatType -eq 'group') {[string]$Event.group_id} else {[string]$Event.user_id}

        if ($replyObj.NeedsModel -and $api.Profile.Enabled) {
            try {
                $pId=$state.Persona.id
                $baseKey=if ($umo) {$umo} else {"$chatType`:$targetId"}
                $ctxKey="${pId}|${baseKey}"
                if (!$bridge.Contexts.ContainsKey($ctxKey)) { $bridge.Contexts[$ctxKey]=[Collections.ArrayList]::new() }
                $memCtx=if (Get-Command Get-ActiveMemoryContext -ErrorAction SilentlyContinue) { Get-ActiveMemoryContext } else { '' }
                $msgs=New-EchoMessages $state.Persona $text $bridge.Contexts[$ctxKey] $api.Profile.SystemPrompt $memCtx
                $key=Get-EchoMemoryKey $api.Profile.Endpoint
                $job=Start-EchoRequest -Client $api.Client -Profile $api.Profile -Key $key -Messages $msgs -TimeoutMs $api.Timeout -NoStream
                [void]$bridge.PendingReplies.Add([pscustomobject]@{
                    Job=$job; Umo=$umo; ChatType=$chatType; TargetId=$targetId; CtxKey=$ctxKey; PersonaId=$pId; UserText=$text
                })
            } catch {
                [void](Send-EchoQQMessage $chatType $targetId '模型暂时不可用，请检查 Echo 的模型设置。' $umo)
            }
        } elseif ($replyObj.Text) {
            $sr=Send-EchoQQMessage $chatType $targetId $replyObj.Text $umo
            if ($sr.OK -and $bridge.Config.SyncQQToTranscript) {
                Add-ConversationTurn $replyObj.Text $false "ECHO -> QQ"
            }
        }
    }
}

function Step-EchoBridgeTick {
    # Drain any pending takeover LLM replies first
    for ($i=$bridge.PendingReplies.Count-1; $i -ge 0; $i--) {
        $p=$bridge.PendingReplies[$i]
        $ans=Read-EchoResult $p.Job
        if ($ans -and $ans.Done) {
            $bridge.PendingReplies.RemoveAt($i)
            $outText=$ans.Text
            if ($ans.OK) {
                if (!$bridge.Contexts.ContainsKey($p.CtxKey)) { $bridge.Contexts[$p.CtxKey]=[Collections.ArrayList]::new() }
                [void]$bridge.Contexts[$p.CtxKey].Add([pscustomobject]@{User=$p.UserText; Reply=$outText})
                if ($bridge.Contexts[$p.CtxKey].Count -gt 6) { $bridge.Contexts[$p.CtxKey].RemoveAt(0) }
            }
            $sr=Send-EchoQQMessage $p.ChatType $p.TargetId $outText $p.Umo
            if ($sr.OK -and $bridge.Config.SyncQQToTranscript) {
                Add-ConversationTurn $outText $false 'ECHO -> QQ'
                $replyOwner=if ($p.PSObject.Properties['PersonaId']) { [string]$p.PersonaId } else { $state.Persona.id }
                if ($replyOwner -eq $state.Persona.id) {
                    $state.Text=$outText
                    Set-EchoStationReply $outText
                    Set-EchoLive2DEmotion $outText
                }
            }
        }
    }

    if (!$bridge.Connected) { return }

    # Drain async memory push job
    if ($bridge.PushMemJob) {
        $pr=Read-EchoBridgeCall $bridge.PushMemJob
        if ($pr -and $pr.Done) {
            $bridge.PushMemJob=$null
            if ($pr.OK -and $pr.Data -and $bridge.MemoryCounts) {
                $bridge.MemoryCounts=[pscustomobject]@{
                    companion=$bridge.MemoryCounts.companion
                    notebook=$bridge.MemoryCounts.notebook
                    echo=[int]$pr.Data.total
                }
                if ((Get-DeskPart BridgeShelf).IsVisible) { Render-EchoBridgeShelf }
            }
        }
    } elseif ($bridge.NeedMemoryPush -and $bridge.Config.PushEchoMemories) {
        $bridge.NeedMemoryPush=$false
        try {
            $tok=Get-EchoBridgeActiveToken
            $localItems=Get-EchoLocalMemoriesForPush -Store $memory.Store -PersonaId $state.Persona.id
            $bridge.PushMemJob=Start-EchoBridgeCall -Client $bridge.Client -BaseUrl $bridge.Config.BaseUrl -Path '/v1/memories/sync' -Method 'POST' -Token $tok -Body @{
                persona_id=$state.Persona.id; persona_name=$state.Persona.name; items=$localItems; replace_persona=$true
            } -TimeoutMs 5000 -Tag 'push_mem'
        } catch {}
    }

    # Drain or schedule async QQ events poll (non-blocking!)
    if ($bridge.PollJob) {
        $res=Read-EchoBridgeCall $bridge.PollJob
        if ($res -and $res.Done) {
            $bridge.PollJob=$null
            if ($res.OK) {
                $recovered=$bridge.Reconnecting
                $bridge.PollFailures=0
                $bridge.Reconnecting=$false
                if ($res.Data -and $res.Data.PSObject.Properties['events']) {
                    foreach ($ev in @($res.Data.events)) {
                        Handle-IncomingEchoQQEvent $ev
                    }
                    if ($res.Data.PSObject.Properties['latest_seq'] -and [int]$res.Data.latest_seq -gt $bridge.Cursor) {
                        $bridge.Cursor=[int]$res.Data.latest_seq
                    }
                }
                if ($recovered) { Render-EchoBridgeShelf }
            } else {
                $bridge.PollFailures++
                if ($bridge.PollFailures -ge 3 -and !$bridge.Reconnecting) {
                    $bridge.Reconnecting=$true
                    Render-EchoBridgeShelf
                }
            }
        }
    } else {
        $now=Get-Date
        if (($now - $bridge.LastPollAt).TotalMilliseconds -ge 1200) {
            $bridge.LastPollAt=$now
            try {
                $tok=Get-EchoBridgeActiveToken
                $bridge.PollJob=Start-EchoBridgeCall -Client $bridge.Client -BaseUrl $bridge.Config.BaseUrl -Path "/v1/qq/events?after=$($bridge.Cursor)&limit=25&client=desktop" -Method 'GET' -Token $tok -TimeoutMs 4000 -Tag 'poll'
            } catch {}
        }
    }

    # Periodic non-blocking auto memory sync (never blocks the WPF UI thread)
    if ($bridge.PullMemJob) {
        $pullRes=Read-EchoBridgeCall $bridge.PullMemJob
        if ($pullRes -and $pullRes.Done) {
            $pullOwner=if ($bridge.ContainsKey('PullMemPersonaId') -and $bridge.PullMemPersonaId) { $bridge.PullMemPersonaId } else { $state.Persona.id }
            $bridge.PullMemJob=$null
            if ($pullRes.OK -and $pullRes.Data -and $pullRes.Data.PSObject.Properties['items']) {
                if ($pullRes.Data.PSObject.Properties['counts']) { $bridge.MemoryCounts=$pullRes.Data.counts }
                $merged=Merge-EchoAstrBotMemories -Store $memory.Store -PersonaId $pullOwner -RemoteItems @($pullRes.Data.items)
                if ($merged.Added -gt 0 -or $merged.Updated -gt 0) {
                    Save-EchoMemory
                    Render-EchoMemoryShelf
                }
                if ($bridge.Config.PushEchoMemories) { $bridge.NeedMemoryPush=$true }
                if ((Get-DeskPart BridgeShelf).IsVisible) { Render-EchoBridgeShelf }
            }
        }
    } elseif (!$TestUI -and !$bridge.Reconnecting -and $bridge.Config.AutoSyncMinutes -gt 0 -and ((Get-Date) - $bridge.LastAutoSyncAt).TotalMinutes -ge $bridge.Config.AutoSyncMinutes) {
        $bridge.LastAutoSyncAt=Get-Date
        try {
            $tok=Get-EchoBridgeActiveToken
            $q="?include_companion=$(if($bridge.Config.SyncCompanion){'1'}else{'0'})&include_notebook=$(if($bridge.Config.SyncNotebook){'1'}else{'0'})"
            $bridge.PullMemPersonaId=$state.Persona.id
            $bridge.PullMemJob=Start-EchoBridgeCall -Client $bridge.Client -BaseUrl $bridge.Config.BaseUrl -Path "/v1/memories$q" -Method 'GET' -Token $tok -TimeoutMs 5000 -Tag 'pull_mem'
        } catch {}
    }
}

function Try-HandleBridgeMessage([string]$Text) {
    $cmd=Invoke-EchoBridgeCommand $Text
    if (!$cmd -or !$cmd.Handled) { return $false }
    $reply=''
    switch ($cmd.Action) {
        'sync_memory' {
            $res=Invoke-EchoDesktopMemorySync
            $reply=$res.Text
        }
        'status' {
            $modeZh=if ($bridge.Config.Mode -eq 'takeover') {'Echo 接管白名单'} else {'共存联动'}
            $conn=if ($bridge.Connected -and $bridge.Reconnecting) {'重连中（等待 AstrBot）'} elseif ($bridge.Connected) {'已连接'} else {'未连接'}
            $memInfo=if ($bridge.MemoryCounts) {"陪伴记忆 $($bridge.MemoryCounts.companion) 条 / 手记本 $($bridge.MemoryCounts.notebook) 条 / Echo 共享 $($bridge.MemoryCounts.echo) 条"} else {'尚未同步'}
            $reply="QQ · AstrBot 桥接：$conn（模式：$modeZh，地址：$($bridge.Config.BaseUrl)）。记忆：$memInfo。"
        }
        'send_qq' {
            $sr=Send-EchoQQMessage $cmd.ChatType $cmd.TargetId $cmd.Body
            $kindZh=if ($cmd.ChatType -eq 'group') {"群 $($cmd.TargetId)"} else {"QQ $($cmd.TargetId)"}
            $reply=if ($sr.OK) {"已发送至 ${kindZh}：$($cmd.Body)"} else {"发送失败：$($sr.Error)"}
        }
    }
    $state.Mood=if ($state.Deadline) {'focus'} else {'ready'}
    $state.Text=$reply
    Update-CompanionView
    Add-ConversationTurn $Text $true
    Add-ConversationTurn $state.Text $false 'QQ 桥接'
    return $true
}

# Wire UI events
foreach ($boxName in 'BridgeUrl','BridgeAllowUsers','BridgeAllowGroups','BridgeTargetId','BridgeSendText') {
    (Get-DeskPart $boxName).Add_TextChanged({ Sync-BridgeHints })
}
(Get-DeskPart BridgeToken).Add_PasswordChanged({ Sync-BridgeHints })
(Get-DeskPart BridgeModeCoexist).Add_Click({
    $bridge.Config.Mode='coexist'
    Sync-BridgeModeButtons
    Save-EchoBridgeSettings
    [void](Push-EchoBridgeConfigToServer)
    Render-EchoBridgeShelf
    Set-BridgeFeedback '已切换为「共存联动」：AstrBot 继续正常回复 QQ，Echo 同步展示与反馈。'
})
(Get-DeskPart BridgeModeTakeover).Add_Click({
    $bridge.Config.Mode='takeover'
    Sync-BridgeModeButtons
    Save-EchoBridgeSettings
    [void](Push-EchoBridgeConfigToServer)
    Render-EchoBridgeShelf
    Set-BridgeFeedback '已切换为「Echo 接管」：白名单私聊/群内 @机器人 将由 Echo 回复（关闭 Echo 自动恢复 AstrBot）。'
})
(Get-DeskPart BridgeSendPrivate).Add_Click({ $bridge.SendType='private'; Sync-BridgeModeButtons })
(Get-DeskPart BridgeSendGroup).Add_Click({ $bridge.SendType='group'; Sync-BridgeModeButtons })
(Get-DeskPart BridgeConnectBtn).Add_Click({
    if ($bridge.Connected) { Disconnect-EchoAstrBotBridge } else { [void](Connect-EchoAstrBotBridge) }
})
(Get-DeskPart BridgeSyncBtn).Add_Click({
    try {
        Read-BridgeFormIntoConfig
        Save-EchoBridgeSettings
        [void](Invoke-EchoDesktopMemorySync)
    } catch { Set-BridgeFeedback $_.Exception.Message }
})
(Get-DeskPart BridgeSaveBtn).Add_Click({
    try {
        Read-BridgeFormIntoConfig
        Save-EchoBridgeSettings
        if ($bridge.Connected) { [void](Push-EchoBridgeConfigToServer) }
        Render-EchoBridgeShelf
        Set-BridgeFeedback '配置已保存（令牌仅保存在当前进程内存，不写入配置文件）。'
    } catch { Set-BridgeFeedback $_.Exception.Message }
})
(Get-DeskPart BridgeSendBtn).Add_Click({
    $tid=(Get-DeskPart BridgeTargetId).Text.Trim()
    $txt=(Get-DeskPart BridgeSendText).Text
    $res=Send-EchoQQMessage $bridge.SendType $tid $txt
    if ($res.OK) {
        (Get-DeskPart BridgeSendText).Clear()
        $kindZh=if ($bridge.SendType -eq 'group') {"群 $tid"} else {"QQ $tid"}
        Set-BridgeFeedback "已发送至 $kindZh。"
        if ($bridge.Config.SyncQQToTranscript) {
            Add-ConversationTurn $txt $true "已发至 $kindZh"
        }
    } else {
        Set-BridgeFeedback $res.Error
    }
})
(Get-DeskPart BridgeSendText).Add_PreviewKeyDown({
    if ($_.Key -eq 'Return' -and [Windows.Input.Keyboard]::Modifiers -eq 'None') {
        $_.Handled=$true
        (Get-DeskPart BridgeSendBtn).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    }
})
(Get-DeskPart BridgeToggle).Add_Click({
    $shelf=Get-DeskPart BridgeShelf
    if ($shelf.IsVisible) {
        $shelf.Visibility='Collapsed'
    } else {
        (Get-DeskPart Shelf).Visibility='Collapsed'
        Close-EchoVoiceShelf
        (Get-DeskPart PlanShelf).Visibility='Collapsed'
        (Get-DeskPart MemoryShelf).Visibility='Collapsed'
        Set-BridgeFeedback ''
        Render-EchoBridgeShelf
        $shelf.Visibility='Visible'
    }
})
(Get-DeskPart DismissBridge).Add_Click({ (Get-DeskPart BridgeShelf).Visibility='Collapsed' })

$window.Add_Closed({
    if ($bridge.PollJob) { Close-EchoBridgeCall $bridge.PollJob }
    if ($bridge.PullMemJob) { Close-EchoBridgeCall $bridge.PullMemJob }
    if ($bridge.PushMemJob) { Close-EchoBridgeCall $bridge.PushMemJob }
    foreach ($p in $bridge.PendingReplies) {
        if ($p.Job) { Close-EchoRequest $p.Job }
    }
    $bridge.Client.Dispose()
})

Render-EchoBridgeShelf
if (!$TestUI -and $bridge.Config.Enabled) {
    $window.Add_Loaded({ [void](Connect-EchoAstrBotBridge -Silent) })
}
