# Standalone, no UI, real clocks, files or external services.
$ErrorActionPreference='Stop'
Import-Module "$PSScriptRoot/../src/Echo.Life/Life.psm1"
$checks=0
function Assert-Life($Condition,[string]$Name) {
    if (!$Condition) { throw "Life check failed: $Name" }
    $script:checks++
}
function Reject-Life([scriptblock]$Operation,[string]$Name) {
    $rejected=$false
    try { $null=& $Operation } catch { $rejected=$true }
    Assert-Life $rejected $Name
}
$zero=[datetimeoffset]'2026-01-01T00:00:00Z'
function Send-Life($Type,$Minute,$Id,$Payload=@{},$Who='a',$Key=$Id) {
    $source = switch -Wildcard ($Type) {
        'Focus*' { 'Desktop.FocusTimer' }
        'Plan*' { 'Planner' }
        'PersonaTapped' { 'Interaction'; break }
        'Persona*' { 'Lifecycle' }
        'Behavior*' { 'Behavior' }
        'Elapsed*' { 'Clock' }
        default { 'Interaction' }
    }
    $v=New-EchoLifeEvent $Who $Type ($zero.AddMinutes($Minute)) $source $Id $Payload -IdempotencyKey $Key
    Invoke-EchoLifeEvent $engine $v
}
function Read-Life([string]$Who='a') { Get-EchoLifeState $engine $Who }
function Life-Json($State) { ConvertTo-Json $State -Depth 8 -Compress }

Reject-Life { New-EchoLifeEngine a,a } 'duplicate persona'
Reject-Life { New-EchoLifeEngine '../a' } 'path rejected'
$engine=New-EchoLifeEngine a,b
$s=Read-Life
Assert-Life ($s.Activity -eq 'Offline' -and $s.Energy -eq 80 -and !$s.Mood -and !$s.Affinity -and $null -eq $s.LastInteraction) 'defaults'
Assert-Life (Test-EchoLifeState $s) 'valid state'
$s.Activity='Invalid'
Assert-Life (!(Test-EchoLifeState $s)) 'invalid activity'
Reject-Life { Read-Life c } 'unknown persona'
Reject-Life { Send-Life PersonaOnline 0 a1 @{} c } 'unknown event target'
Reject-Life { Send-Life PersonaTapped 0 tap } 'offline tap'
Reject-Life { New-EchoLifeEvent a PlanCompleted $zero Interaction e @{PlanId='p'} } 'source mismatch'
Reject-Life { New-EchoLifeEvent a Unknown $zero Lifecycle e } 'unknown type'
Reject-Life { Send-Life PersonaOnline 0 a1 @{Affinity=999} } 'state injection'
Reject-Life { Send-Life FocusStarted 0 a1 @{FocusSessionId='f';DurationMinutes='25'} } 'invalid duration type'
Reject-Life { Send-Life PlanCompleted 0 a1 @{} } 'missing plan'
$v=New-EchoLifeEvent a PersonaOnline $zero Lifecycle a1
$v.Payload['Mood']=100
Reject-Life { Invoke-EchoLifeEvent $engine $v } 'mutated event revalidated'
Assert-Life ((Read-Life).Revision -eq 0) 'invalid events atomic'
$r=Send-Life PersonaOnline 0 a1
Assert-Life ($r.Applied -and $r.State.Activity -eq 'Idle') 'online'
Assert-Life (!(Send-Life PersonaOnline 0 a1).Applied) 'same event'
Reject-Life { Send-Life PersonaOffline 0 a1 } 'id conflict'
$null=Send-Life UserMessageAccepted 1 msg @{} a business
Assert-Life (!(Send-Life UserMessageAccepted 2 retry @{} a business).Applied) 'business key'
Reject-Life { Send-Life PersonaTapped 2 bad @{} a business } 'business conflict'
$s=(Send-Life UserMessageAccepted 1.5 msg2).State
Assert-Life ($s.Affinity -eq 1 -and $s.LastInteraction -eq $zero.AddSeconds(90) -and $s.Energy -eq 78) 'cooldown with interaction'
$s.Counters.InteractionCount=900
$s.Rewards.Messages=900
Assert-Life ((Read-Life).Counters.InteractionCount -eq 2 -and (Read-Life).Rewards.Messages -eq 1) 'nested result detached'
Reject-Life { Send-Life PersonaTapped 1 early } 'out of order'
$null=Send-Life InteractionEnded 2 end
$null=Send-Life RestStarted 2 rest
$null=Send-Life ElapsedTimeSettled 9 settle
$s=(Send-Life RestEnded 17 wake).State
Assert-Life ($s.Energy -eq 83 -and $s.Activity -eq 'Idle') 'rest remainder'
$null=Send-Life PersonaOffline 18 off
$null=Send-Life ElapsedTimeSettled 38 elapsed
$s=(Send-Life PersonaOnline 198 back).State
Assert-Life ($s.Energy -eq 100 -and $s.Mood -eq 0) 'offline cap and mood decay'
Assert-Life ((Read-Life b).Revision -eq 0) 'persona isolated'

$engine=New-EchoLifeEngine a,b
$null=Send-Life PersonaOnline 0 on
$null=Send-Life PersonaOnline 0 on @{} b
$f=@{FocusSessionId='focus1'}
$start=@{FocusSessionId='focus1'; DurationMinutes=25; PlanId='p'}
$null=Send-Life FocusStarted 0 fs $start
$s=Read-Life
$s.ActiveFocus.DurationMinutes=1
Assert-Life ((Read-Life).ActiveFocus.DurationMinutes -eq 25) 'detached focus'
$null=Send-Life FocusPaused 10 pause $f
Reject-Life { Send-Life FocusCompleted 25 complete $f } 'paused completion'
$null=Send-Life FocusResumed 30 resume $f
Assert-Life ((Send-Life PersonaTapped 31 tap).State.Activity -eq 'Focusing') 'tap keeps focus'
$null=Send-Life PersonaSwitchedOut 32 out
Reject-Life { Send-Life FocusCompleted 45 wrong $f b } 'wrong owner'
Reject-Life { Send-Life FocusCompleted 44 complete $f } 'pause excluded'
$s=(Send-Life FocusCompleted 45 complete $f).State
Assert-Life ($s.Activity -eq 'Offline' -and $s.Energy -eq 75 -and $s.Affinity -eq 4 -and $s.Counters.CompletedFocusCount -eq 1) 'offline completion'
Assert-Life (!(Send-Life FocusCompleted 46 again $f).Applied) 'duplicate completion'
Assert-Life (!(Send-Life FocusStarted 47 restart $start).Applied) 'closed session cannot restart'
Reject-Life { Send-Life FocusCancelled 47 cancel $f } 'conflicting end'
$p=@{PlanId='p'}
$s=(Send-Life PlanCompleted 45 plan $p).State
Assert-Life ($s.Affinity -eq 6 -and $s.Mood -eq 11) 'plan reward'
Assert-Life (!(Send-Life PlanCompleted 46 double $p b).Applied) 'shared plan only once'
$null=Send-Life PlanReopened 47 reopen $p
$s=(Send-Life PlanCompleted 48 check $p).State
Assert-Life ($s.Affinity -eq 6 -and $s.Counters.CompletedPlanCount -eq 1) 'reopen does not farm'
Assert-Life ((Read-Life b).Revision -eq 1 -and !(Read-Life b).Affinity) 'no secondary owner reward'
$null=Send-Life PersonaSwitchedIn 49 back
$null=Send-Life FocusStarted 50 new @{FocusSessionId='f2';DurationMinutes=25}
$s=(Send-Life FocusCancelled 61 cancel @{FocusSessionId='f2'}).State
Assert-Life ($s.Energy -eq 73 -and $s.Affinity -eq 6 -and $s.Activity -eq 'Idle') 'cancel charges elapsed only'

function Replay-Life {
    $engine=New-EchoLifeEngine a -DayOffsetMinutes 480
    $null=Send-Life PersonaOnline 0 on
    foreach ($i in 1..105) { $null=Send-Life UserMessageAccepted $i "m$i" }
    foreach ($i in 1..7) { $null=Send-Life PersonaTapped (105+5*$i) "t$i" }
    $s=Read-Life
    Assert-Life ($s.Affinity -eq 25 -and $s.Mood -eq 100 -and $s.Energy -eq 0) 'daily limits and bounds'
    $s=(Send-Life PersonaTapped 960 next).State
    Assert-Life ($s.Affinity -eq 26 -and $s.Rewards.Taps -eq 1) 'explicit day boundary'
    Life-Json $s
}
Assert-Life ((Replay-Life) -ceq (Replay-Life)) 'deterministic replay'
$engine=New-EchoLifeEngine a,b
Assert-Life (!(Test-EchoLifeState @{Mood=0;Energy=1;Affinity=0})) 'incomplete snapshot rejected'
$null=Send-Life PersonaCreated 0 create
$null=Send-Life PersonaOnline 0 online
$null=Send-Life PersonaOnline 0 online @{} b
Reject-Life { Send-Life FocusStarted 0 start @{FocusSessionId='shared';DurationMinutes=181} } 'workflow duration limit'
$start=@{FocusSessionId='shared';DurationMinutes=30}
$null=Send-Life FocusStarted 0 start $start
Reject-Life { Send-Life FocusStarted 1 other $start b } 'session cannot be claimed by b'
$null=Send-Life ElapsedTimeSettled 11 observed
$s=(Send-Life FocusInterrupted 120 interrupt @{FocusSessionId='shared'}).State
Assert-Life ($s.Energy -eq 78 -and !$s.Affinity -and !$s.ActiveFocus) 'unconfirmed interval not charged'
$null=Send-Life PersonaOffline 121 off
$null=Send-Life PersonaOnline 136 on2
$null=Send-Life PersonaOffline 137 off2
$s=(Send-Life PersonaOnline 152 on3).State
Assert-Life ($s.Energy -eq 83) 'two offline intervals preserve remainder'
$null=Send-Life BehaviorFailed 153 failed @{Kind='Speak'}
Assert-Life ($null -eq (Read-Life).Behavior.LastSpeakAt) 'failed delivery has no cooldown'
$s=(Send-Life BehaviorDelivered 154 delivered @{Kind='Speak';Proactive=$true}).State
Assert-Life ($s.Behavior.LastSpeakAt -eq $zero.AddMinutes(154) -and $s.Behavior.LastProactiveAt -eq $s.Behavior.LastSpeakAt) 'delivered timestamps'
$before=Life-Json (Read-Life)
Reject-Life { Send-Life FocusResumed 180 lost @{FocusSessionId='unknown'} } 'invalid transition'
Assert-Life ((Life-Json (Read-Life)) -ceq $before) 'rejected transition commits nothing'
$null=Send-Life PersonaTapped 155 lost
Assert-Life ((Read-Life).LastInteraction -eq $zero.AddMinutes(155)) 'invalid event did not reserve key'
$null=Send-Life PersonaTapped 156 fast
Assert-Life ((Read-Life).Affinity -eq 1) 'tap cooldown'
$null=Send-Life PersonaTapped 160 exact
Assert-Life ((Read-Life).Affinity -eq 2) 'tap cooldown at threshold'
$engine=New-EchoLifeEngine a
foreach ($i in 1..501) { $null=Send-Life PlanCompleted 0 "event$i" @{PlanId="plan$i"} }
Assert-Life ((Read-Life).Affinity -eq 1000 -and (Read-Life).Mood -eq 100) 'affinity saturates'
"LifeCore OK ($checks checks)"
