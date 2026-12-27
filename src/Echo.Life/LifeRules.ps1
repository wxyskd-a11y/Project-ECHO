# No wall clock, I/O, randomness or shared persona references in the reducer.
function Measure-EchoLifeUnits($Remainders, $Name, [long]$Ticks, [int]$Minutes) {
    $unit = [long]$Minutes * [timespan]::TicksPerMinute
    $total = $Remainders[$Name] + $Ticks
    $Remainders[$Name] = $total % $unit
    return [int][math]::Floor($total / $unit)
}

function Settle-EchoLifeTime($State, [datetimeoffset]$At) {
    if ($null -eq $State.LastUpdatedAt) { return }
    $ticks = ($At - $State.LastUpdatedAt).Ticks

    # Bound passive recovery on large forward clock jumps.
    $bounded = [math]::Min($ticks, [timespan]::FromDays(7).Ticks)
    $r = $State.RemainderTicks
    $steps = Measure-EchoLifeUnits $r Mood $bounded 120
    $State.Mood -= [math]::Sign($State.Mood) * [math]::Min([math]::Abs($State.Mood), 2*$steps)
    if ($State.ActiveFocus) {
        $f = $State.ActiveFocus
        if (!$f.Paused) {
            $limit = [long]$f.DurationMinutes * [timespan]::TicksPerMinute
            $f.ElapsedTicks = [math]::Min($limit, $f.ElapsedTicks + $ticks)
        }
    } elseif ($State.Activity -eq 'Resting') {
        $State.Energy += 5 * (Measure-EchoLifeUnits $r Rest $bounded 15)
    } elseif (!$State.IsOnline -and $null -ne $State.LastOfflineAt) {
        $State.Energy += 5 * (Measure-EchoLifeUnits $r Offline $bounded 30)
    }
    $State.Energy = [math]::Min(100, $State.Energy)
}

function Update-EchoLifeState($Previous, $Event, $OffsetMinutes, $FirstPlanCompletion) {
    $s = Copy-EchoLifeMap $Previous
    $at = $Event.OccurredAt
    $type = $Event.Type
    $p = $Event.Payload
    if ($null -ne $s.LastUpdatedAt -and $at -lt $s.LastUpdatedAt) { throw 'Out-of-order Life event.' }
    # An interruption confirms only the elapsed ticks already observed before the gap.
    if ($type -notin 'FocusInterrupted','ClockAnomalyDetected','SessionRecovered') {
        Settle-EchoLifeTime $s $at
    }
    $f = $s.ActiveFocus
    if ($type -like 'Focus*' -and $type -ne 'FocusStarted') {
        if (!$f -or $f.FocusSessionId -cne $p.FocusSessionId) { throw 'Wrong focus session.' }
    }
    if (!$s.IsOnline -and $type -in 'UserMessageAccepted','PersonaTapped','InteractionEnded','FocusStarted','RestStarted','RestEnded') {
        throw 'Interaction requires an online persona.'
    }
    switch ($type) {
        'PersonaCreated' {
            if ($s.Revision -ne 0) { throw 'Persona already initialized.' }
        }
        { $_ -in 'PersonaOnline','PersonaSwitchedIn' } {
            if (!$s.IsOnline) {
                $s.IsOnline = $true
                $s.LastOnlineAt = $at
                $s.Activity = if (!$f) { 'Idle' } elseif ($f.Paused) { 'Paused' } else { 'Focusing' }
            }
        }
        { $_ -in 'PersonaOffline','PersonaSwitchedOut' } {
            if ($s.IsOnline) {
                $s.IsOnline = $false
                $s.LastOfflineAt = $at
                $s.Activity = 'Offline'
            }
        }
        { $_ -in 'UserMessageAccepted','PersonaTapped' } {
            $s.LastInteraction = $at
            $s.Counters.InteractionCount++
            $r = $s.Rewards
            $day = $at.AddMinutes($OffsetMinutes).ToString('yyyy-MM-dd',[cultureinfo]::InvariantCulture)
            if ($day -ne $r.Day) { $r.Day=$day; $r.Messages=0; $r.Taps=0 }
            if ($type -eq 'UserMessageAccepted') {
                if (!$f) { $s.Activity = 'Interacting' }
                $s.Energy--
                $s.Mood++
                if ($r.Messages -lt 20 -and (!$r.LastMessage -or ($at-$r.LastMessage).TotalSeconds -ge 60)) {
                    $r.Messages++; $r.LastMessage=$at; $s.Affinity++
                }
            } else {
                $s.Mood++
                if ($r.Taps -lt 5 -and (!$r.LastTap -or ($at-$r.LastTap).TotalMinutes -ge 5)) {
                    $r.Taps++; $r.LastTap=$at; $s.Affinity++
                }
            }
        }
        'InteractionEnded' { if ($s.Activity -eq 'Interacting') { $s.Activity='Idle' } }
        'RestStarted' {
            if ($s.Activity -ne 'Idle') { throw 'Rest requires Idle.' }
            $s.Activity='Resting'
        }
        'RestEnded' {
            if ($s.Activity -ne 'Resting') { throw 'No active rest.' }
            $s.Activity='Idle'
        }
        'FocusStarted' {
            if ($f -or $s.Activity -eq 'Resting') { throw 'Cannot start focus now.' }
            $s.ActiveFocus = [ordered]@{
                FocusSessionId=$p.FocusSessionId; DurationMinutes=$p.DurationMinutes
                PlanId=$p['PlanId']; StartedAt=$at; ElapsedTicks=0L; Paused=$false
            }
            $s.Activity='Focusing'
        }
        { $_ -in 'FocusPaused','FocusResumed' } {
            $pause = $type -eq 'FocusPaused'
            if ($f.Paused -eq $pause) { throw 'Invalid pause transition.' }
            $f.Paused = $pause
            if ($s.IsOnline) { $s.Activity = if ($pause) { 'Paused' } else { 'Focusing' } }
        }
        { $_ -in 'FocusCompleted','FocusCancelled','FocusInterrupted' } {
            if ($type -eq 'FocusCompleted') {
                if ($f.Paused -or $f.ElapsedTicks -lt $f.DurationMinutes * [timespan]::TicksPerMinute) {
                    throw 'Focus has not finished.'
                }
                foreach ($field in 'DurationMinutes','PlanId') {
                    if ($p.Contains($field) -and $p[$field] -cne $f[$field]) { throw 'Focus metadata mismatch.' }
                }
                $s.Mood+=6; $s.Affinity+=3; $s.Counters.CompletedFocusCount++
            }
            $s.Energy -= [int][math]::Floor($f.ElapsedTicks / (5 * [timespan]::TicksPerMinute))
            $s.ActiveFocus=$null
            $s.Activity = if ($s.IsOnline) { 'Idle' } else { 'Offline' }
        }
        'PlanCompleted' {
            if ($FirstPlanCompletion) {
                $s.Mood+=4; $s.Affinity+=2; $s.Counters.CompletedPlanCount++
            }
        }
        'BehaviorDelivered' {
            if ($p.Kind -eq 'Speak') { $s.Behavior.LastSpeakAt=$at } else { $s.Behavior.LastActionAt=$at }
            if ($p['Proactive']) { $s.Behavior.LastProactiveAt=$at }
        }
        # Other validated notifications only advance the event cursor and settle time.
    }
    $s.Mood = [math]::Max(-100,[math]::Min(100,$s.Mood))
    $s.Energy = [math]::Max(0,[math]::Min(100,$s.Energy))
    $s.Affinity = [math]::Max(0,[math]::Min(1000,$s.Affinity))
    $s.Revision++
    $s.LastUpdatedAt=$at
    $s.LastEventId=$Event.EventId
    if (!(Test-EchoLifeState $s)) { throw 'Life state invariant failed.' }
    return $s
}
