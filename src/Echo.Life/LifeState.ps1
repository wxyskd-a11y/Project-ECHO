# All nested values in a snapshot are dictionaries or immutable scalars.
function Copy-EchoLifeMap([System.Collections.IDictionary]$Map) {
    $copy = [ordered]@{}
    foreach ($key in $Map.psbase.Keys) {
        $value = $Map[$key]
        if ($value -is [System.Collections.IDictionary]) { $value = Copy-EchoLifeMap $value }
        $copy[$key] = $value
    }
    return $copy
}

function New-EchoLifeState([string]$PersonaId) {
    [ordered]@{
        SchemaVersion=1; RulesVersion=1; PersonaId=$PersonaId; Revision=[long]0
        Mood=0; Energy=80; Activity='Offline'; Affinity=0; LastInteraction=$null
        IsOnline=$false; LastOnlineAt=$null; LastOfflineAt=$null
        LastUpdatedAt=$null; LastEventId=$null; ActiveFocus=$null
        Counters=[ordered]@{InteractionCount=0; CompletedFocusCount=0; CompletedPlanCount=0}
        Behavior=[ordered]@{LastSpeakAt=$null; LastActionAt=$null; LastProactiveAt=$null}
        Rewards=[ordered]@{Day=''; Messages=0; Taps=0; LastMessage=$null; LastTap=$null}
        RemainderTicks=[ordered]@{Mood=0L; Offline=0L; Rest=0L}
    }
}

function Test-EchoLifeState($State) {
    if ($State -isnot [System.Collections.IDictionary]) { return $false }
    $template = New-EchoLifeState 'template'
    foreach ($key in $template.Keys) {
        if (!$State.Contains($key)) { return $false }
        if ($template[$key] -is [System.Collections.IDictionary]) {
            if ($State[$key] -isnot [System.Collections.IDictionary]) { return $false }
            foreach ($subkey in $template[$key].Keys) {
                if (!$State[$key].Contains($subkey)) { return $false }
            }
        }
    }
    if ($State.PersonaId -isnot [string] -or $State.PersonaId -cnotmatch '\A[a-z][a-z0-9_-]{0,63}\z' -or
        $State.IsOnline -isnot [bool] -or $State.Activity -isnot [string] -or
        $State.SchemaVersion -ne 1 -or $State.RulesVersion -ne 1 -or
        $State.Revision -isnot [long] -or $State.Revision -lt 0) { return $false }
    foreach ($stamp in 'LastInteraction','LastOnlineAt','LastOfflineAt','LastUpdatedAt') {
        $value = $State[$stamp]
        if ($null -ne $value -and ($value -isnot [datetimeoffset] -or $value.Offset.Ticks -ne 0)) { return $false }
    }
    $focus = $State.ActiveFocus
    if ($null -ne $focus) {
        if ($focus -isnot [System.Collections.IDictionary] -or !(Test-EchoLifeId $focus['FocusSessionId']) -or
            $focus['Paused'] -isnot [bool] -or $focus['DurationMinutes'] -isnot [int] -or
            $focus.DurationMinutes -lt 1 -or $focus.DurationMinutes -gt 180 -or
            $focus['ElapsedTicks'] -isnot [long] -or $focus.ElapsedTicks -lt 0 -or
            $focus.ElapsedTicks -gt $focus.DurationMinutes * [timespan]::TicksPerMinute) { return $false }
    }
    foreach ($field in 'Mood','Energy','Affinity') {
        if ($State[$field] -isnot [int]) { return $false }
    }
    if ($State.Mood -lt -100 -or $State.Mood -gt 100 -or
        $State.Energy -lt 0 -or $State.Energy -gt 100 -or
        $State.Affinity -lt 0 -or $State.Affinity -gt 1000) { return $false }
    if ($State.Activity -cnotin 'Offline','Idle','Interacting','Focusing','Paused','Resting') { return $false }
    if ($State.IsOnline -ne ($State.Activity -ne 'Offline')) { return $false }
    if ($State.IsOnline -and $State.ActiveFocus) {
        return $State.Activity -ceq $(if ($State.ActiveFocus.Paused) { 'Paused' } else { 'Focusing' })
    }
    return $State.Activity -notin 'Focusing','Paused'
}
