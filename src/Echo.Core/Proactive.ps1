# Proactive companion check-in engine with quiet hours, cooldown and idle-once guard. No WPF dependency.
Set-StrictMode -Version Latest

function New-EchoProactiveState([datetime]$Now=(Get-Date)) {
    return [pscustomobject]@{
        Mode='gentle'
        UseApi=$false
        QuietStart='23:30'
        QuietEnd='07:30'
        LastUserActivity=$Now
        LastProactiveAt=$null
        IdleCheckedIn=$false
    }
}

function Set-EchoProactiveMode($Proactive,[string]$Mode) {
    if ($Mode -notin @('silent','gentle','active')) {
        throw "未知主动对话模式：$Mode"
    }
    $Proactive.Mode=$Mode
}

function Read-EchoProactiveConfig([string]$Path,[datetime]$Now=(Get-Date)) {
    $state=New-EchoProactiveState $Now
    if (!$Path -or !(Test-Path -LiteralPath $Path)) { return $state }
    try {
        $raw=Get-Content -LiteralPath $Path -Encoding UTF8 -Raw | ConvertFrom-Json
        if ($raw.PSObject.Properties['Mode'] -and $raw.Mode -in @('silent','gentle','active')) {
            $state.Mode=[string]$raw.Mode
        }
        if ($raw.PSObject.Properties['UseApi']) {
            $state.UseApi=($raw.UseApi -eq $true)
        }
        if ($raw.PSObject.Properties['QuietStart'] -and [string]$raw.QuietStart -match '^\d{2}:\d{2}$') {
            $state.QuietStart=[string]$raw.QuietStart
        }
        if ($raw.PSObject.Properties['QuietEnd'] -and [string]$raw.QuietEnd -match '^\d{2}:\d{2}$') {
            $state.QuietEnd=[string]$raw.QuietEnd
        }
    } catch {}
    return $state
}

function Write-EchoProactiveConfig([string]$Path,$Proactive) {
    if (!$Path) { return }
    $json=[ordered]@{
        Mode=$Proactive.Mode
        UseApi=[bool]$Proactive.UseApi
        QuietStart=$Proactive.QuietStart
        QuietEnd=$Proactive.QuietEnd
    } | ConvertTo-Json
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    $tmp="$Path.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tmp,$json,[Text.Encoding]::UTF8)
        if ([IO.File]::Exists($Path)) {[IO.File]::Replace($tmp,$Path,[System.Management.Automation.Language.NullString]::Value)}
        else {[IO.File]::Move($tmp,$Path)}
    } finally {
        if ([IO.File]::Exists($tmp)) {[IO.File]::Delete($tmp)}
    }
}

function Touch-EchoUserActivity($Proactive,[datetime]$Now=(Get-Date)) {
    $Proactive.LastUserActivity=$Now
    $Proactive.IdleCheckedIn=$false
}

function Test-EchoQuietHours($Proactive,[datetime]$Now=(Get-Date)) {
    $sp=$Proactive.QuietStart.Split(':')
    $ep=$Proactive.QuietEnd.Split(':')
    $cur=$Now.Hour*60 + $Now.Minute
    $start=[int]$sp[0]*60 + [int]$sp[1]
    $end=[int]$ep[0]*60 + [int]$ep[1]
    if ($start -eq $end) { return $false }
    if ($start -lt $end) { return ($cur -ge $start -and $cur -lt $end) }
    return ($cur -ge $start -or $cur -lt $end)
}

function Get-EchoProactiveCheckIn($Proactive,$PlanStore,$Persona,[datetime]$Now=(Get-Date),[string]$Kind='idle_checkin') {
    $today=Get-EchoTodayPlans $PlanStore $Now
    $nextPending=$null
    foreach ($it in $today) {
        if (!$it.Done) { $nextPending=$it; break }
    }
    $doneCount=@($today | Where-Object {$_.Done}).Count
    $hr=$Now.Hour
    $period=if ($hr -lt 5) {'深夜'} elseif ($hr -lt 11) {'上午'} elseif ($hr -lt 14) {'中午'} elseif ($hr -lt 18) {'下午'} else {'傍晚'}

    if ($nextPending) {
        $when=if ($nextPending.Time) {"$($nextPending.Time) 的"} else {'今天计划里的'}
        $localText="${period}好，休息得怎么样？${when}「$($nextPending.Title)」还在等你，准备好了可以点「计划」直接开一段 $($nextPending.Minutes) 分钟专注。"
        $apiPrompt="现在是 $($Now.ToString('HH:mm'))（$period），用户有一段时间没有说话了。请以 $($Persona.name) 的口吻发一句简短温和的主动关心（不超过 2 句），顺带轻声提醒今天未完成的计划「$($nextPending.Title)」（预计 $($nextPending.Minutes) 分钟），不要催促或说教。"
    } elseif ($today.Count -gt 0 -and $doneCount -eq $today.Count) {
        $localText="今天的 $doneCount 项计划已经全部完成啦。现在可以安心放松一会儿，想聊点什么随时叫我。"
        $apiPrompt="现在是 $($Now.ToString('HH:mm'))（$period），用户今天安排的 $doneCount 项计划已全部完成。请以 $($Persona.name) 的口吻发一句轻松温暖的问候（不超过 2 句）。"
    } else {
        $localText=switch ($period) {
            '深夜' {'夜深了，如果还在忙，记得喝口水、活动下肩膀；准备收工的话我可以陪你总结一下今天。'}
            '上午' {'上午好。今天想先攻克哪一件小事？输入「安排 10:30 …」我帮你记进计划表。'}
            '中午' {'中午啦，记得好好吃顿饭、让眼睛离开屏幕休息几分钟。'}
            '下午' {'下午容易犯困，要不要伸个懒腰，或者一起开一段 25 分钟轻专注？'}
            default {'傍晚的光线很适合收尾。今天过得怎么样，想聊聊还是安排个小任务？'}
        }
        $apiPrompt="现在是 $($Now.ToString('HH:mm'))（$period），请以 $($Persona.name) 的口吻向用户发一句自然、简洁、不打扰的主动陪伴问候（不超过 2 句）。"
    }

    return [pscustomobject]@{
        Kind=$Kind
        Text=$localText
        ApiPrompt=$apiPrompt
        PlanItem=$nextPending
    }
}

function Step-EchoProactiveEngine($Proactive,$PlanStore,$CompanionState,[datetime]$Now=(Get-Date),[bool]$BusyModel=$false) {
    if ($Proactive.Mode -eq 'silent' -or $BusyModel) { return $null }

    # 1. Scheduled plan reminders take priority (once per item at scheduled time).
    $due=Get-EchoDuePlanReminders $PlanStore $Now
    if ($due.Count -gt 0) {
        $item=$due[0]
        $Proactive.LastProactiveAt=$Now
        $localText="到点啦（$($item.Time)）：计划「$($item.Title)」（预计 $($item.Minutes) 分钟）。准备好了就点击顶部「计划」直接开始专注吧。"
        $apiPrompt="现在是 $($item.Time)，用户预定的计划「$($item.Title)」（预计 $($item.Minutes) 分钟）到点了。请以 $($CompanionState.Persona.name) 的口吻发一句简短温和的到点提醒（不超过 2 句），鼓励用户开始。"
        return [pscustomobject]@{
            Kind='plan_due'
            Text=$localText
            ApiPrompt=$apiPrompt
            PlanItem=$item
        }
    }

    # 2. Do not interrupt active focus timer or quiet hours.
    if ($CompanionState.Deadline) { return $null }
    if (Test-EchoQuietHours $Proactive $Now) { return $null }

    # 3. Gentle/active idle check-in (fires at most once per idle stretch).
    if ($Proactive.IdleCheckedIn) { return $null }
    $idleThreshold=if ($Proactive.Mode -eq 'active') {20} else {45}
    $cooldown=if ($Proactive.Mode -eq 'active') {15} else {30}

    $idleMins=($Now - $Proactive.LastUserActivity).TotalMinutes
    if ($idleMins -lt $idleThreshold) { return $null }
    if ($null -ne $Proactive.LastProactiveAt -and ($Now - $Proactive.LastProactiveAt).TotalMinutes -lt $cooldown) {
        return $null
    }

    $Proactive.IdleCheckedIn=$true
    $Proactive.LastProactiveAt=$Now
    return Get-EchoProactiveCheckIn $Proactive $PlanStore $CompanionState.Persona $Now 'idle_checkin'
}
