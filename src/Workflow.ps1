Set-StrictMode -Version Latest
. "$PSScriptRoot\Providers.ps1"

function New-Companion {
    $flow = Get-Content -LiteralPath "$PSScriptRoot\workflow.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    return [pscustomobject]@{
        Routes=$flow.routes; Deadline=$null; Mood='ready'; Text=''; Notify=$false
    }
}

function Invoke-CompanionEvent {
    param($State, [ValidateSet('message','tick','start')][string]$Event, [string]$Message='', [datetime]$Now=(Get-Date))
    $routeEvent=$Event; $State.Notify=$false
    $Message=$Message.Trim()
    if ($Event -eq 'tick') {
        if (!$State.Deadline -or $Now -lt $State.Deadline) { return }
        $routeEvent='due'
    }
    if ($Event -eq 'message' -and !$Message) { return }
    foreach ($route in $State.Routes) {
        if ($route.event -ne $routeEvent) { continue }
        $minutes=25
        if ($route.PSObject.Properties['pattern']) {
            $match=[regex]::Match($Message,$route.pattern,'IgnoreCase',[timespan]::FromMilliseconds(150))
            if (!$match.Success) { continue }
            if ($match.Groups['minutes'].Success) { $minutes=[int]$match.Groups['minutes'].Value }
        }
        foreach ($action in $route.actions) {
            switch ($action) {
                'welcome' { $State.Text='今天一起完成一件小事吧。告诉我「专注 25」，时间到了我会提醒你。' }
                'help' { $State.Text='输入「专注 1」到「专注 180」开始计时，输入「取消」停止。也可以问我「几点了」。' }
                'clock' { $State.Text='现在是 '+$Now.ToString('HH:mm')+'。' }
                'chat' { $State.Text=Get-CompanionReply $Message }
                'focus' {
                    if ($minutes -lt 1 -or $minutes -gt 180) { $State.Text='请设置 1 到 180 分钟。' }
                    elseif ($State.Deadline) { $State.Text='已经在计时了。想换个时长，可以先取消。' }
                    else {
                        $State.Deadline=$Now.AddMinutes($minutes)
                        $State.Text="专注 $minutes 分钟。先关掉无关的窗口，我们开始吧。"
                    }
                }
                'cancel' {
                    $State.Text=if ($State.Deadline) {'计时已取消。'} else {'当前没有正在进行的计时。'}
                    $State.Deadline=$null
                }
                'finish' { $State.Deadline=$null; $State.Text='时间到啦！站起来活动一下，看看远处。' }
                'notify' { $State.Notify=$true }
                default { throw "未知动作 $action" }
            }
        }
        $State.Mood=if ($State.Deadline) {'focus'} elseif ($State.Notify) {'happy'} else {'ready'}
        return
    }
    throw "没有匹配的事件 $Event"
}
function Get-RemainingTime($State,[datetime]$Now=(Get-Date)) {
    if (!$State.Deadline) { return '待命中' }
    $s=[Math]::Max(0.0,[Math]::Ceiling(($State.Deadline-$Now).TotalSeconds))
    return ('{0:00}:{1:00}' -f [Math]::Floor($s/60),($s%60))
}

