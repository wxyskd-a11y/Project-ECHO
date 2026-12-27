# Single-writer in-memory engines. Opaque handles keep internal maps out of snapshots.
Set-StrictMode -Version Latest
. "$PSScriptRoot/LifeState.ps1"
. "$PSScriptRoot/LifeEvents.ps1"
. "$PSScriptRoot/LifeRules.ps1"
$script:engines = [System.Runtime.CompilerServices.ConditionalWeakTable[object,object]]::new()

function New-EchoLifeEngine {
    param([Parameter(Mandatory)][string[]]$PersonaIds,
          [ValidateRange(-840,840)][int]$DayOffsetMinutes=0)
    $engine = @{ Personas=@{}; FocusOwners=@{}; Plans=@{}; Offset=$DayOffsetMinutes }
    foreach ($id in $PersonaIds) {
        if ($id -cnotmatch '\A[a-z][a-z0-9_-]{0,63}\z' -or $engine.Personas.ContainsKey($id)) {
            throw 'Invalid or repeated PersonaId.'
        }
        $engine.Personas[$id] = @{State=(New-EchoLifeState $id); Events=@{}; Keys=@{}}
    }
    $handle = [object]::new()
    $script:engines.Add($handle,$engine)
    return $handle
}

function Get-EchoLifeRegistry($Engine) {
    $registry=$null
    if (!$script:engines.TryGetValue($Engine,[ref]$registry)) { throw 'Unknown Life engine.' }
    return $registry
}

function Get-EchoLifeState($Engine,[string]$PersonaId) {
    $record = (Get-EchoLifeRegistry $Engine).Personas[$PersonaId]
    if (!$record -or $record.State.PersonaId -cne $PersonaId) { throw 'Unknown PersonaId.' }
    Copy-EchoLifeMap $record.State
}

function Invoke-EchoLifeEvent($Engine,$Event) {
    if (!(Test-EchoLifeEvent $Event)) { throw 'Invalid Life event.' }
    $registry = Get-EchoLifeRegistry $Engine
    $id = $Event.PersonaId
    $record = $registry.Personas[$id]
    if (!$record) { throw 'Unknown PersonaId.' }
    $type = $Event.Type
    $p = $Event.Payload
    $fact = "$type|$($p['FocusSessionId'])|$($p['PlanId'])|$($p['DurationMinutes'])|$($p['Kind'])|$($p['Proactive'])"
    $signature = "$fact|$($Event.OccurredAt.Ticks)|$($Event.IdempotencyKey)|$($Event.CorrelationId)"
    $duplicate = $false
    if ($record.Events.ContainsKey($Event.EventId)) {
        if ($record.Events[$Event.EventId] -cne $signature) { throw 'EventId conflict.' }
        $duplicate=$true
    }
    if ($record.Keys.ContainsKey($Event.IdempotencyKey)) {
        if ($record.Keys[$Event.IdempotencyKey] -cne $fact) { throw 'Idempotency key conflict.' }
        $duplicate=$true
    }
    # Focus and plans are user-level facts. A different persona cannot claim them twice.
    if ($type -like 'Focus*') {
        $session = $registry.FocusOwners[$p.FocusSessionId]
        if ($session) {
            if ($session.Owner -cne $id) { throw 'Focus owner mismatch.' }
            if ($type -eq 'FocusStarted') {
                if ($session.Start -cne $fact) { throw 'Focus start conflict.' }
                $duplicate=$true
            } elseif ($session.End) {
                if ($session.End -eq $type) { $duplicate=$true }
                elseif (!$duplicate) { throw 'Focus session already closed.' }
            }
        }
    }
    $first = $false
    if ($type -eq 'PlanCompleted') {
        $first = !$registry.Plans.ContainsKey($p.PlanId)
        if (!$first -and $registry.Plans[$p.PlanId]) { $duplicate=$true }
    }
    if (!$duplicate) {
        # Validate the entire transition on a private copy before touching any ledger.
        $next = Update-EchoLifeState $record.State $Event $registry.Offset $first
        if ($type -eq 'FocusStarted') {
            $registry.FocusOwners[$p.FocusSessionId]=@{Owner=$id; Start=$fact; End=$null}
        } elseif ($type -in 'FocusCompleted','FocusCancelled','FocusInterrupted') {
            $session.End=$type
        } elseif ($type -eq 'PlanCompleted') {
            $registry.Plans[$p.PlanId]=$true
        } elseif ($type -eq 'PlanReopened' -and $registry.Plans.ContainsKey($p.PlanId)) {
            $registry.Plans[$p.PlanId]=$false
        }
        $record.State=$next
    }
    $record.Events[$Event.EventId]=$signature
    $record.Keys[$Event.IdempotencyKey]=$fact
    [pscustomobject]@{Applied=(!$duplicate); State=(Copy-EchoLifeMap $record.State)}
}

Export-ModuleMember -Function New-EchoLifeEngine,Get-EchoLifeState,New-EchoLifeEvent,Test-EchoLifeEvent,Test-EchoLifeState,Invoke-EchoLifeEvent
