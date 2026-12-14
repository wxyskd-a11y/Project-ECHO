# Daily focus planner and natural-language schedule commands. No WPF dependency.
Set-StrictMode -Version Latest

function Resolve-EchoPlanTime([string]$Value) {
    if ($null -eq $Value) { return '' }
    $raw=$Value.Trim()
    if (!$raw) { return '' }
    $h=-1; $m=0
    if ($raw -match '^(?<h>\d{1,2})\s*[:：]\s*(?<m>\d{1,2})$') {
        $h=[int]$Matches['h']; $m=[int]$Matches['m']
    } elseif ($raw -match '^(?<p>今晚|晚上|下午|傍晚|上午|早上|清晨|明早)?\s*(?<h>\d{1,2})\s*[点时]\s*(?:(?<half>半)|(?<m>\d{1,2})\s*分?)?$') {
        $h=[int]$Matches['h']
        $m=if ($Matches['half']) {30} elseif ($Matches['m']) {[int]$Matches['m']} else {0}
        $period=$Matches['p']
        if ($period -match '今晚|晚上|下午|傍晚' -and $h -ge 1 -and $h -le 11) { $h+=12 }
    } else {
        throw '时间格式请填如 20:30 或 今晚9点半，也可留空。'
    }
    if ($h -lt 0 -or $h -gt 23 -or $m -lt 0 -or $m -gt 59) {
        throw '时间范围需在 00:00 到 23:59 之间。'
    }
    return ('{0:00}:{1:00}' -f $h,$m)
}

function Resolve-EchoPlanMinutes($Value) {
    if ($null -eq $Value -or !([string]$Value).Trim()) { return 25 }
    $parsed=0
    if (![int]::TryParse(([string]$Value).Trim(),[ref]$parsed) -or $parsed -lt 1 -or $parsed -gt 180) {
        throw '专注时长请填写 1 到 180 分钟。'
    }
    return $parsed
}

function New-EchoPlanItem {
    param(
        [Parameter(Mandatory)][string]$Title,
        [string]$Time='',
        $Minutes=25,
        [string]$Date='',
        [string]$Id='',
        [bool]$Done=$false,
        [bool]$Reminded=$false,
        [datetime]$Now=(Get-Date)
    )
    $clean=$Title.Trim() -replace '\s+',' '
    if (!$clean -or $clean.Length -gt 120 -or $clean -match '[\x00-\x1f]') {
        throw '请填写 1 到 120 字以内的计划内容。'
    }
    $normTime=Resolve-EchoPlanTime $Time
    $mins=Resolve-EchoPlanMinutes $Minutes
    $day=if ($Date -and $Date.Trim() -match '^\d{4}-\d{2}-\d{2}$') { $Date.Trim() } else { $Now.ToString('yyyy-MM-dd') }
    $itemId=if ($Id -and $Id.Trim()) { $Id.Trim() } else { [guid]::NewGuid().ToString('N').Substring(0,8) }
    return [pscustomobject]@{
        Id=$itemId; Date=$day; Time=$normTime; Title=$clean
        Minutes=$mins; Done=$Done; Reminded=$Reminded
    }
}

function New-EchoPlanStore {
    return [pscustomobject]@{
        Items=[Collections.ArrayList]::new()
        ActivePlanId=''
    }
}

function Sort-EchoPlanItems($Store) {
    $ordered=@($Store.Items | Sort-Object @{Expression={$_.Done}}, @{Expression={if ($_.Time){0}else{1}}}, @{Expression={$_.Time}}, @{Expression={$_.Title}})
    $Store.Items.Clear()
    foreach ($it in $ordered) { [void]$Store.Items.Add($it) }
}

function Add-EchoPlanItem($Store,$Item) {
    if ($Store.Items.Count -ge 100) { throw '计划数量已达上限（100 条），请先清理旧计划。' }
    [void]$Store.Items.Add($Item)
    Sort-EchoPlanItems $Store
    return $Item
}

function Get-EchoTodayPlans($Store,[datetime]$Now=(Get-Date)) {
    $today=$Now.ToString('yyyy-MM-dd')
    $list=[Collections.ArrayList]::new()
    foreach ($item in $Store.Items) {
        if ($item.Date -eq $today) { [void]$list.Add($item) }
    }
    return ,$list
}

function Find-EchoPlanItem($Store,[string]$Id) {
    if (!$Id) { return $null }
    foreach ($item in $Store.Items) {
        if ($item.Id -eq $Id) { return $item }
    }
    return $null
}

function Toggle-EchoPlanDone($Store,[string]$Id) {
    $item=Find-EchoPlanItem $Store $Id
    if (!$item) { return $null }
    $item.Done=!$item.Done
    Sort-EchoPlanItems $Store
    return $item
}

function Complete-EchoPlanItem($Store,[string]$Id) {
    $item=Find-EchoPlanItem $Store $Id
    if (!$item) { return $null }
    $item.Done=$true
    Sort-EchoPlanItems $Store
    return $item
}

function Remove-EchoPlanItem($Store,[string]$Id) {
    for ($i=0; $i -lt $Store.Items.Count; $i++) {
        if ($Store.Items[$i].Id -eq $Id) {
            $removed=$Store.Items[$i]
            $Store.Items.RemoveAt($i)
            if ($Store.ActivePlanId -eq $Id) { $Store.ActivePlanId='' }
            return $removed
        }
    }
    return $null
}

function Read-EchoPlanStore([string]$Path,[datetime]$Now=(Get-Date)) {
    $store=New-EchoPlanStore
    if (!$Path -or !(Test-Path -LiteralPath $Path)) { return $store }
    $today=$Now.ToString('yyyy-MM-dd')
    try {
        $raw=Get-Content -LiteralPath $Path -Encoding UTF8 -Raw | ConvertFrom-Json
        if ($raw -and $raw.PSObject.Properties['Items'] -and $raw.Items) {
            foreach ($entry in @($raw.Items)) {
                try {
                    $day=if ($entry.PSObject.Properties['Date']) {[string]$entry.Date} else {$today}
                    if ($day -ne $today) { continue }
                    $time=if ($entry.PSObject.Properties['Time'] -and $null -ne $entry.Time) {[string]$entry.Time} else {''}
                    $mins=if ($entry.PSObject.Properties['Minutes']) {$entry.Minutes} else {25}
                    $id=if ($entry.PSObject.Properties['Id']) {[string]$entry.Id} else {''}
                    $done=if ($entry.PSObject.Properties['Done']) {$entry.Done -eq $true} else {$false}
                    $rem=if ($entry.PSObject.Properties['Reminded']) {$entry.Reminded -eq $true} else {$false}
                    $item=New-EchoPlanItem -Title ([string]$entry.Title) -Time $time -Minutes $mins -Date $day -Id $id -Done $done -Reminded $rem -Now $Now
                    [void]$store.Items.Add($item)
                } catch {}
            }
            Sort-EchoPlanItems $store
        }
    } catch {}
    return $store
}

function Write-EchoPlanStore([string]$Path,$Store) {
    if (!$Path) { return }
    $items=@()
    foreach ($it in $Store.Items) {
        $items+=[ordered]@{
            Id=$it.Id; Date=$it.Date; Time=$it.Time; Title=$it.Title
            Minutes=[int]$it.Minutes; Done=[bool]$it.Done; Reminded=[bool]$it.Reminded
        }
    }
    $json=[ordered]@{Items=$items} | ConvertTo-Json -Depth 4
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

function Get-EchoDuePlanReminders($Store,[datetime]$Now=(Get-Date)) {
    $due=[Collections.ArrayList]::new()
    $today=$Now.ToString('yyyy-MM-dd')
    foreach ($item in $Store.Items) {
        if ($item.Date -ne $today -or $item.Done -or $item.Reminded -or !$item.Time) { continue }
        $parts=$item.Time.Split(':')
        $sched=[datetime]::new($Now.Year,$Now.Month,$Now.Day,[int]$parts[0],[int]$parts[1],0)
        $diff=($Now - $sched).TotalMinutes
        if ($diff -ge 0 -and $diff -le 60) {
            $item.Reminded=$true
            [void]$due.Add($item)
        }
    }
    return ,$due
}

function Format-EchoPlanSummary($Store,[datetime]$Now=(Get-Date)) {
    $today=Get-EchoTodayPlans $Store $Now
    if ($today.Count -eq 0) {
        return '今天还没有安排计划。可以点击顶部「计划」，或直接说「安排 20:30 复习循环 30分钟」。'
    }
    $doneCount=@($today | Where-Object {$_.Done}).Count
    $lines=[Collections.Generic.List[string]]::new()
    [void]$lines.Add("今日计划（已完成 $doneCount / $($today.Count)）：")
    for ($i=0; $i -lt $today.Count; $i++) {
        $it=$today[$i]
        $mark=if ($it.Done) {'✓'} else {'○'}
        $timeTag=if ($it.Time) {"$($it.Time) "} else {''}
        [void]$lines.Add("$($i+1). [$mark] $timeTag$($it.Title)（$($it.Minutes) 分钟）")
    }
    return ($lines -join "`n")
}

function Invoke-EchoPlanCommand($Store,[string]$Message,[datetime]$Now=(Get-Date)) {
    $text=$Message.Trim()
    if (!$text) { return $null }

    # List today's plans
    if ($text -match '^(查看|打开|看下|看看)?(今日|今天)?(计划表?|日程|待办)(列表)?[？?]?$') {
        return [pscustomobject]@{Handled=$true; Changed=$false; Action='list'; Text=(Format-EchoPlanSummary $Store $Now)}
    }

    # Complete a plan by 1-based index or title keyword
    if ($text -match '^(?:完成|勾掉|打卡)\s*(?:计划|日程|待办)?\s*(?<target>.+)$') {
        $target=$Matches['target'].Trim()
        if ($target -match '^(?:第)?\s*(?<idx>\d{1,2})\s*(?:条|项)?$') {
            $today=Get-EchoTodayPlans $Store $Now
            $idx=[int]$Matches['idx']-1
            if ($idx -ge 0 -and $idx -lt $today.Count) {
                $done=Complete-EchoPlanItem $Store $today[$idx].Id
                return [pscustomobject]@{Handled=$true; Changed=$true; Action='done'; Item=$done; Text="已将「$($done.Title)」标记为完成，干得漂亮！"}
            }
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text='没有找到对应序号的今日计划，试试输入「今日计划」查看序号。'}
        }
        if ($text -match '^完成\s*(?:计划|日程|待办)\s+(?<kw>.+)$') {
            $kw=$Matches['kw'].Trim()
            $today=Get-EchoTodayPlans $Store $Now
            foreach ($it in $today) {
                if (!$it.Done -and $it.Title.IndexOf($kw,[StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    $done=Complete-EchoPlanItem $Store $it.Id
                    return [pscustomobject]@{Handled=$true; Changed=$true; Action='done'; Item=$done; Text="已将「$($done.Title)」标记为完成。"}
                }
            }
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text="在未完成的今日计划里没有找到「$kw」。"}
        }
    }

    # Delete a plan by 1-based index
    if ($text -match '^(?:删除|移除|取消)\s*(?:计划|日程|待办)\s*(?:第)?\s*(?<idx>\d{1,2})\s*(?:条|项)?$') {
        $today=Get-EchoTodayPlans $Store $Now
        $idx=[int]$Matches['idx']-1
        if ($idx -ge 0 -and $idx -lt $today.Count) {
            $removed=Remove-EchoPlanItem $Store $today[$idx].Id
            return [pscustomobject]@{Handled=$true; Changed=$true; Action='remove'; Item=$removed; Text="已从今日计划中移除「$($removed.Title)」。"}
        }
        return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text='没有找到对应序号的今日计划。'}
    }

    # Add a plan: 安排 / 计划 / 添加计划 / 提醒我 [时间] <内容> [时长分钟]
    if ($text -match '^(?:(?:添加|新增|新建)?(?:计划|日程|待办)|安排|提醒我)\s*[:：]?\s*(?<body>.+)$') {
        $body=$Matches['body'].Trim()
        if (!$body) { return $null }
        $timeStr=''
        $mins=25
        # Extract optional time token
        $tm=[regex]::Match($body,'(?:今晚|晚上|下午|傍晚|上午|早上|清晨)?\s*\d{1,2}\s*[:：]\s*\d{1,2}|(?:今晚|晚上|下午|傍晚|上午|早上|清晨)?\s*\d{1,2}\s*[点时](?:\s*半|\s*\d{1,2}\s*分?)?')
        if ($tm.Success) {
            try {
                $timeStr=Resolve-EchoPlanTime $tm.Value
                $body=($body.Remove($tm.Index,$tm.Length)).Trim()
            } catch {}
        }
        # Extract optional duration like "30分钟" / "45 分"
        $dm=[regex]::Match($body,'(?<d>\d{1,3})\s*(?:分钟|min|分)(?!\d)','IgnoreCase')
        if ($dm.Success) {
            $cand=[int]$dm.Groups['d'].Value
            if ($cand -ge 1 -and $cand -le 180) {
                $mins=$cand
                $body=($body.Remove($dm.Index,$dm.Length)).Trim()
            }
        }
        $body=($body -replace '^[的去要,，、\s]+','' -replace '[,，、\s]+$','').Trim()
        if (!$body) {
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text='请告诉我计划内容，例如「安排 20:30 写代码 45分钟」。'}
        }
        try {
            $item=Add-EchoPlanItem $Store (New-EchoPlanItem -Title $body -Time $timeStr -Minutes $mins -Now $Now)
            $when=if ($item.Time) {"$($item.Time) "} else {''}
            return [pscustomobject]@{Handled=$true; Changed=$true; Action='add'; Item=$item; Text="已加入今日计划：$when「$($item.Title)」（$($item.Minutes) 分钟）。点击顶部「计划」可随时一键开专注。"}
        } catch {
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text=$_.Exception.Message}
        }
    }

    return $null
}
