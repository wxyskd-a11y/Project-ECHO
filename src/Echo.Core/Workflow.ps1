Set-StrictMode -Version Latest
. "$PSScriptRoot\LocalChat.ps1"

function New-Companion {
    param([Parameter(Mandatory)][object[]]$Personas, [string]$PreferredId='')
    $selected=$Personas[0]
    foreach ($p in $Personas) {
        if ($p.id -eq $PreferredId) { $selected=$p }
    }
    $flow = Get-Content -LiteralPath "$PSScriptRoot\workflow.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    return [pscustomobject]@{
        Personas=$Personas; Persona=$selected
        RemoteRequested=$false; Routes=$flow.routes; Deadline=$null; Mood='ready'; Text=''; Notify=$false
    }
}

function Invoke-CompanionEvent {
    param($State, [ValidateSet('message','tick','start')][string]$Event, [string]$Message='', [datetime]$Now=(Get-Date), [switch]$UseModel)
    $State.RemoteRequested=$false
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
                'welcome' { $State.Text=$State.Persona.welcome }
                'switch' {
                    if ($State.Personas.Count -eq 1) {
                        $State.Text="当前只有 $($State.Persona.name) 一个角色。"
                        break
                    }
                    $index=[array]::IndexOf($State.Personas,$State.Persona)
                    $State.Persona=$State.Personas[($index+1) % $State.Personas.Count]
                    $State.Text=if ($State.Deadline) {
                        "我是$($State.Persona.name)，专注计时还在继续。"
                    } else { $State.Persona.greeting }
                }
                'help' { $State.Text='指令：「专注 5」「取消」「今日计划」「安排 20:30 写代码」「记住 …」「查看记忆」「语音状态」「朗读」「停止朗读」。' }
                'clock' { $State.Text='现在是 '+$Now.ToString('HH:mm')+'。' }
                'chat' {
                    if ($UseModel) {
                        $State.RemoteRequested=$true
                        $State.Text='正在等待模型回复…'
                    } else { $State.Text=Get-CompanionReply $Message $State.Persona }
                }
                'focus' {
                    if ($minutes -lt 1 -or $minutes -gt 180) { $State.Text='请设置 1 到 180 分钟。' }
                    elseif ($State.Deadline) { $State.Text='已经在计时了。想换个时长，可以先取消。' }
                    else {
                        $State.Deadline=$Now.AddMinutes($minutes)
                        $State.Text=$State.Persona.focus.Replace('{minutes}',[string]$minutes)
                    }
                }
                'cancel' {
                    $State.Text=if ($State.Deadline) {'计时已取消。'} else {'当前没有正在进行的计时。'}
                    $State.Deadline=$null
                }
                'finish' { $State.Deadline=$null; $State.Text=$State.Persona.finish }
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
