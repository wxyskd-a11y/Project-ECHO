# Non-blocking bridge connecting Echo.Desktop lifecycle & user interactions to src/Echo.Life/Life.psm1.
Set-StrictMode -Version Latest

$lifeBridge=@{
    Engine=$null
    Seq=0
    SessionId="desk-$([guid]::NewGuid().ToString('N').Substring(0,8))"
    FocusSeq=0
    ActiveFocusId=''
    ActiveFocusOwner=''
    LastTapAt=[datetime]::MinValue
    EventCount=0
}

function Initialize-EchoLifeBridge {
    if ($lifeBridge.Engine) { return }
    $modPath=Join-Path $PSScriptRoot '..\Echo.Life\Life.psm1'
    if (!(Test-Path -LiteralPath $modPath)) { return }
    try {
        Import-Module $modPath -Force -ErrorAction Stop
        $ids=@($state.Personas | ForEach-Object { [string]$_.id })
        if (!$ids.Count) { return }
        $offset=[int][TimeZoneInfo]::Local.BaseUtcOffset.TotalMinutes
        $lifeBridge.Engine=New-EchoLifeEngine -PersonaIds $ids -DayOffsetMinutes $offset
        $now=[datetimeoffset]::UtcNow
        foreach ($id in $ids) {
            $null=Send-EchoLifeEvent -PersonaId $id -Source 'Lifecycle' -Type 'PersonaCreated' -At $now
        }
        $null=Send-EchoLifeEvent -PersonaId $state.Persona.id -Source 'Lifecycle' -Type 'PersonaOnline' -At $now.AddMilliseconds(1)
    } catch {
        $lifeBridge.Engine=$null
    }
}

function Send-EchoLifeEvent {
    param(
        [Parameter(Mandatory)][string]$PersonaId,
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Type,
        [hashtable]$Payload=@{},
        [datetimeoffset]$At=[datetimeoffset]::UtcNow,
        [string]$IdempotencyKey=''
    )
    if (!$lifeBridge.Engine) { return $null }
    try {
        $lifeBridge.Seq++
        $eid="$($lifeBridge.SessionId)_$($lifeBridge.Seq)"
        $ikey=if ($IdempotencyKey) { $IdempotencyKey } else { $eid }
        $ev=New-EchoLifeEvent -PersonaId $PersonaId -Type $Type -OccurredAt $At -Source $Source -EventId $eid -Payload $Payload -CorrelationId $eid -IdempotencyKey $ikey
        $res=Invoke-EchoLifeEvent $lifeBridge.Engine $ev
        if ($res.Applied) { $lifeBridge.EventCount++ }
        return $res
    } catch {
        # Never allow Life Engine validation errors to interrupt Desktop UI or focus timers.
        return $null
    }
}

function Notify-EchoLifeSwitch([string]$FromId,[string]$ToId) {
    if (!$lifeBridge.Engine -or !$FromId -or !$ToId -or $FromId -eq $ToId) { return }
    $now=[datetimeoffset]::UtcNow
    $null=Send-EchoLifeEvent -PersonaId $FromId -Source 'Lifecycle' -Type 'PersonaSwitchedOut' -At $now
    $null=Send-EchoLifeEvent -PersonaId $ToId -Source 'Lifecycle' -Type 'PersonaSwitchedIn' -At $now.AddMilliseconds(1)
}

function Notify-EchoLifeTap([string]$PersonaId,[string]$Area='') {
    if (!$lifeBridge.Engine -or !$PersonaId -or $Area -eq 'cloud') { return }
    $now=Get-Date
    if (($now - $lifeBridge.LastTapAt).TotalSeconds -lt 2.0) { return }
    $lifeBridge.LastTapAt=$now
    $null=Send-EchoLifeEvent -PersonaId $PersonaId -Source 'Interaction' -Type 'PersonaTapped'
}

function Notify-EchoLifeMessage([string]$PersonaId) {
    if (!$lifeBridge.Engine -or !$PersonaId) { return }
    $null=Send-EchoLifeEvent -PersonaId $PersonaId -Source 'Interaction' -Type 'UserMessageAccepted'
}

function Notify-EchoLifeFocusStarted([string]$PersonaId,[int]$Minutes,[string]$PlanId='') {
    if (!$lifeBridge.Engine -or !$PersonaId) { return }
    $lifeBridge.FocusSeq++
    $fid="$($lifeBridge.SessionId)_f$($lifeBridge.FocusSeq)"
    $lifeBridge.ActiveFocusId=$fid
    $lifeBridge.ActiveFocusOwner=$PersonaId
    $mins=[math]::Max(1,[math]::Min(180,$Minutes))
    $payload=@{ FocusSessionId=$fid; DurationMinutes=$mins }
    if ($PlanId -and $PlanId -cmatch '\A[A-Za-z0-9_][A-Za-z0-9_.:-]{0,127}\z') { $payload['PlanId']=$PlanId }
    $null=Send-EchoLifeEvent -PersonaId $PersonaId -Source 'Desktop.FocusTimer' -Type 'FocusStarted' -Payload $payload
}

function Notify-EchoLifeFocusEnded([string]$Kind='FocusCompleted') {
    if (!$lifeBridge.Engine -or !$lifeBridge.ActiveFocusId -or !$lifeBridge.ActiveFocusOwner) { return }
    $fid=$lifeBridge.ActiveFocusId
    $owner=$lifeBridge.ActiveFocusOwner
    $lifeBridge.ActiveFocusId=''
    $lifeBridge.ActiveFocusOwner=''
    $null=Send-EchoLifeEvent -PersonaId $owner -Source 'Desktop.FocusTimer' -Type $Kind -Payload @{ FocusSessionId=$fid }
}

function Get-EchoLifeSummary([string]$PersonaId) {
    if (!$lifeBridge.Engine -or !$PersonaId) { return $null }
    try {
        $st=Get-EchoLifeState $lifeBridge.Engine $PersonaId
        if (!$st) { return $null }
        return [ordered]@{
            mood=[int]$st.Mood
            energy=[int]$st.Energy
            affinity=[int]$st.Affinity
            state=[string]$st.Activity
        }
    } catch { return $null }
}

function Close-EchoLifeBridge {
    if (!$lifeBridge.Engine) { return }
    try {
        if ((Get-Variable -Name state -ErrorAction SilentlyContinue) -and $state -and $state.Persona) {
            $null=Send-EchoLifeEvent -PersonaId $state.Persona.id -Source 'Lifecycle' -Type 'PersonaOffline'
        }
    } catch {}
}
