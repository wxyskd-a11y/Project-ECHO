# Pure core tests for Planner.ps1 and Proactive.ps1 using simulated clocks and temp files.
. "$PSScriptRoot\..\src\Echo.Core\Planner.ps1"
. "$PSScriptRoot\..\src\Echo.Core\Proactive.ps1"

function Confirm-Plan($Condition,[string]$Name) {
    if (!$Condition) { throw "Planner check failed: $Name" }
}

$now=[datetime]'2026-12-13T19:00:00'
Confirm-Plan ((Resolve-EchoPlanTime '9:5') -eq '09:05') 'normalize HH:mm'
Confirm-Plan ((Resolve-EchoPlanTime '今晚9点半') -eq '21:30') 'normalize chinese evening'
Confirm-Plan ((Resolve-EchoPlanTime '下午2点') -eq '14:00') 'normalize afternoon'
Confirm-Plan ((Resolve-EchoPlanTime '') -eq '') 'empty time allowed'
foreach ($bad in '25:00','12:99','abc') {
    $rej=$false; try { $null=Resolve-EchoPlanTime $bad } catch { $rej=$true }
    Confirm-Plan $rej "reject bad time $bad"
}

$store=New-EchoPlanStore
$r1=Invoke-EchoPlanCommand $store '安排 今晚8点半 复习C语言指针 30分钟' $now
Confirm-Plan ($r1.Handled -and $r1.Changed -and $r1.Item.Time -eq '20:30' -and $r1.Item.Minutes -eq 30 -and $r1.Item.Title -eq '复习C语言指针') 'nl add timed'
$r2=Invoke-EchoPlanCommand $store '计划 整理学习笔记 45分钟' $now
Confirm-Plan ($r2.Handled -and $r2.Changed -and $r2.Item.Time -eq '' -and $r2.Item.Minutes -eq 45) 'nl add untimed'
$list=Invoke-EchoPlanCommand $store '今日计划' $now
Confirm-Plan ($list.Handled -and $list.Text.Contains('20:30') -and $list.Text.Contains('复习C语言指针')) 'nl list'

# Persistence round-trip
$tmpPlan=[IO.Path]::Combine([IO.Path]::GetTempPath(),"echo-plan-$([guid]::NewGuid()).json")
$tmpPro=[IO.Path]::Combine([IO.Path]::GetTempPath(),"echo-pro-$([guid]::NewGuid()).json")
try {
    Write-EchoPlanStore $tmpPlan $store
    $reloaded=Read-EchoPlanStore $tmpPlan $now
    Confirm-Plan ((Get-EchoTodayPlans $reloaded $now).Count -eq 2) 'plan reload count'
    Confirm-Plan ((Get-EchoTodayPlans $reloaded $now)[0].Time -eq '20:30') 'plan sort order'

    # Complete & delete via chat command
    $doneRes=Invoke-EchoPlanCommand $reloaded '完成计划 2' $now
    Confirm-Plan ($doneRes.Handled -and $doneRes.Item.Done) 'nl complete'
    $delRes=Invoke-EchoPlanCommand $reloaded '删除计划 2' $now
    Confirm-Plan ($delRes.Handled -and (Get-EchoTodayPlans $reloaded $now).Count -eq 1) 'nl delete'

    # Due plan reminders fire once at scheduled time
    $early=Get-EchoDuePlanReminders $reloaded ([datetime]'2026-12-13T20:29:00')
    Confirm-Plan ($early.Count -eq 0) 'not early reminder'
    $onTime=Get-EchoDuePlanReminders $reloaded ([datetime]'2026-12-13T20:30:00')
    Confirm-Plan ($onTime.Count -eq 1 -and $onTime[0].Title -eq '复习C语言指针') 'due reminder fires'
    $again=Get-EchoDuePlanReminders $reloaded ([datetime]'2026-12-13T20:31:00')
    Confirm-Plan ($again.Count -eq 0) 'due reminder only once'

    # Proactive engine tests
    $pro=New-EchoProactiveState $now
    Set-EchoProactiveMode $pro 'active'
    $pro.UseApi=$true
    Write-EchoProactiveConfig $tmpPro $pro
    $proReloaded=Read-EchoProactiveConfig $tmpPro $now
    Confirm-Plan ($proReloaded.Mode -eq 'active' -and $proReloaded.UseApi -eq $true) 'proactive config roundtrip'

    # Quiet hours check (23:30 - 07:30 overnight)
    Confirm-Plan (Test-EchoQuietHours $pro ([datetime]'2026-12-13T23:45:00')) 'quiet late night'
    Confirm-Plan (Test-EchoQuietHours $pro ([datetime]'2026-12-14T06:15:00')) 'quiet early morning'
    Confirm-Plan (!(Test-EchoQuietHours $pro ([datetime]'2026-12-13T20:00:00'))) 'not quiet evening'

    # Idle trigger in gentle mode (45 min threshold, fires once per idle stretch)
    $pro2=New-EchoProactiveState $now
    $compState=New-Companion -Personas @(Get-EchoPersonas)
    $store2=New-EchoPlanStore
    [void](Add-EchoPlanItem $store2 (New-EchoPlanItem -Title '写练习题' -Time '21:00' -Minutes 20 -Now $now))
    Confirm-Plan ($null -eq (Step-EchoProactiveEngine $pro2 $store2 $compState $now.AddMinutes(30) $false)) 'gentle not before 45m'
    Confirm-Plan ($null -eq (Step-EchoProactiveEngine $pro2 $store2 $compState $now.AddMinutes(50) $true)) 'skip when model busy'
    $trig=Step-EchoProactiveEngine $pro2 $store2 $compState $now.AddMinutes(50) $false
    Confirm-Plan ($null -ne $trig -and $trig.Kind -eq 'idle_checkin' -and $trig.Text.Contains('写练习题')) 'gentle idle triggers with plan context'
    Confirm-Plan ($null -eq (Step-EchoProactiveEngine $pro2 $store2 $compState $now.AddMinutes(110) $false)) 'only once per idle stretch'

    # Plan due trigger takes priority even after idle check-in
    $dueTrig=Step-EchoProactiveEngine $pro2 $store2 $compState ([datetime]'2026-12-13T21:00:00') $false
    Confirm-Plan ($null -ne $dueTrig -and $dueTrig.Kind -eq 'plan_due' -and $dueTrig.Text.Contains('21:00')) 'plan due proactive trigger'

    # Silent mode suppresses all proactive triggers
    Set-EchoProactiveMode $pro2 'silent'
    Touch-EchoUserActivity $pro2 ([datetime]'2026-12-13T18:00:00')
    Confirm-Plan ($null -eq (Step-EchoProactiveEngine $pro2 $store2 $compState ([datetime]'2026-12-13T19:30:00') $false)) 'silent suppresses idle'
} finally {
    if (Test-Path -LiteralPath $tmpPlan) { Remove-Item -LiteralPath $tmpPlan }
    if (Test-Path -LiteralPath $tmpPro) { Remove-Item -LiteralPath $tmpPro }
}
'Planner core OK'
