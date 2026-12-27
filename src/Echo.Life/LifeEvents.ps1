# Source is a routing contract for trusted callers, not an authentication token.
$script:lifeSources = @{
    Lifecycle = 'PersonaCreated','PersonaOnline','PersonaOffline','PersonaSwitchedIn','PersonaSwitchedOut','SessionRecovered'
    'Desktop.FocusTimer' = 'FocusStarted','FocusPaused','FocusResumed','FocusCompleted','FocusCancelled','FocusInterrupted'
    Planner = 'PlanCreated','PlanDue','PlanCompleted','PlanReopened','PlanDeleted'
    Interaction = 'UserMessageAccepted','PersonaTapped','InteractionEnded','RestStarted','RestEnded'
    Proactive = 'UserIdleReached','ProactiveDue'
    Behavior = 'BehaviorDelivered','BehaviorFailed'
    Clock = 'ElapsedTimeSettled','ClockAnomalyDetected'
}

function Test-EchoLifeId($Value) {
    return ($Value -is [string] -and $Value -cmatch '\A[A-Za-z0-9_][A-Za-z0-9_.:-]{0,127}\z')
}

function Test-EchoLifeEvent($Event) {
    if ($Event -isnot [System.Collections.IDictionary]) { return $false }
    $fields = 'SchemaVersion','EventId','PersonaId','Type','OccurredAt','Source','CorrelationId','IdempotencyKey','Payload'
    if ($Event.psbase.Count -ne $fields.Count) { return $false }
    foreach ($field in $fields) { if (!$Event.Contains($field)) { return $false } }
    if ($Event.SchemaVersion -isnot [int] -or $Event.SchemaVersion -ne 1 -or
        $Event.PersonaId -isnot [string] -or $Event.PersonaId -cnotmatch '\A[a-z][a-z0-9_-]{0,63}\z' -or
        $Event.OccurredAt -isnot [datetimeoffset] -or $Event.OccurredAt.Offset.Ticks -ne 0 -or
        $Event.Source -isnot [string] -or $Event.Source -cnotin $script:lifeSources.Keys -or
        $Event.Type -isnot [string] -or $Event.Type -cnotin $script:lifeSources[$Event.Source]) { return $false }
    foreach ($field in 'EventId','CorrelationId','IdempotencyKey') {
        if (!(Test-EchoLifeId $Event[$field])) { return $false }
    }
    $p = $Event.Payload
    if ($p -isnot [System.Collections.IDictionary]) { return $false }
    $allowed = @()
    if ($Event.Type -like 'Focus*') {
        $allowed = @('FocusSessionId')
        if (!(Test-EchoLifeId $p['FocusSessionId'])) { return $false }
        if ($Event.Type -in 'FocusStarted','FocusCompleted') {
            $allowed += 'DurationMinutes','PlanId'
            if ($p.Contains('PlanId') -and !(Test-EchoLifeId $p.PlanId)) { return $false }
            if ($Event.Type -eq 'FocusStarted' -or $p.Contains('DurationMinutes')) {
                if ($p['DurationMinutes'] -isnot [int] -or $p.DurationMinutes -lt 1 -or $p.DurationMinutes -gt 180) { return $false }
            }
        }
    } elseif ($Event.Type -like 'Plan*') {
        $allowed = @('PlanId')
        if (!(Test-EchoLifeId $p['PlanId'])) { return $false }
    } elseif ($Event.Type -like 'Behavior*') {
        $allowed = @('Kind','Proactive')
        if ($p['Kind'] -isnot [string] -or $p.Kind -cnotin 'Speak','Action') { return $false }
        if ($p.Contains('Proactive') -and $p.Proactive -isnot [bool]) { return $false }
    }
    foreach ($key in $p.psbase.Keys) { if ($key -cnotin $allowed) { return $false } }
    return $true
}

function New-EchoLifeEvent {
    param(
        [Parameter(Mandatory)][string]$PersonaId,
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][datetimeoffset]$OccurredAt,
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$EventId,
        [System.Collections.IDictionary]$Payload=@{},
        [string]$CorrelationId=$EventId,
        [string]$IdempotencyKey=$EventId
    )
    $event = [ordered]@{
        SchemaVersion=1; PersonaId=$PersonaId; Type=$Type; OccurredAt=$OccurredAt.ToUniversalTime()
        Source=$Source; EventId=$EventId; Payload=$Payload
        CorrelationId=$CorrelationId; IdempotencyKey=$IdempotencyKey
    }
    if (!(Test-EchoLifeEvent $event)) { throw 'Invalid Life event or payload.' }
    Copy-EchoLifeMap $event
}
