$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\src\Workflow.ps1"
function Confirm-Result($Condition,$Name) {if (!$Condition) {throw "Failed: $Name"}}
$s=New-Companion
$now=[datetime]'2026-12-13T10:00:00'
Invoke-CompanionEvent $s start
Confirm-Result ($s.Mood -eq 'ready') 'start'
foreach ($n in 0,181) {
    Invoke-CompanionEvent $s message "专注 $n" $now
    Confirm-Result (!$s.Deadline) 'invalid'
}
Invoke-CompanionEvent $s message '专注 5' $now
Confirm-Result ((Get-RemainingTime $s $now) -eq '05:00') 'remaining'
Invoke-CompanionEvent $s message '专注 8' $now
Confirm-Result ($s.Deadline -eq $now.AddMinutes(5)) 'duplicate'
Invoke-CompanionEvent $s message '几点了' $now
Confirm-Result ($s.Text.Contains('10:00') -and $s.Mood -eq 'focus') 'clock'
Invoke-CompanionEvent $s tick -Now $now.AddSeconds(299)
Confirm-Result (!$s.Notify) 'not early'
Invoke-CompanionEvent $s tick -Now $now.AddMinutes(5)
Confirm-Result ($s.Notify -and !$s.Deadline) 'due'
Invoke-CompanionEvent $s tick -Now $now.AddMinutes(6)
Confirm-Result (!$s.Notify) 'only once'
Invoke-CompanionEvent $s message '专注' $now
Confirm-Result ($s.Deadline -eq $now.AddMinutes(25)) 'default'
Invoke-CompanionEvent $s message '取消'
Invoke-CompanionEvent $s tick -Now $now.AddHours(1)
Confirm-Result (!$s.Notify -and !$s.Deadline) 'cancel'
Invoke-CompanionEvent $s message '你好'
Confirm-Result ($s.Text.Contains('星芽')) 'local chat'
'Workflow OK'
& "$PSScriptRoot\..\src\Desktop.ps1" -TestUI
