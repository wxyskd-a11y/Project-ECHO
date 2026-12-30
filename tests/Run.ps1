$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\src\Echo.Persona\Persona.ps1"
. "$PSScriptRoot\..\src\Echo.Core\Workflow.ps1"
function Confirm-Result($Condition,$Name) {if (!$Condition) {throw "Failed: $Name"}}
$profiles=@(Get-EchoPersonas)
$s=New-Companion -Personas $profiles
Confirm-Result ($s.Persona.id -eq 'claude') 'default persona'
Confirm-Result ($profiles.Count -eq 3 -and $profiles[0].id -eq 'claude' -and $profiles[1].id -eq 'kurisu' -and $profiles[2].id -eq 'gpt') 'three resident personas'
$pref=[IO.Path]::GetTempFileName()
try {
    Confirm-Result (Save-EchoPreference $pref 'kurisu') 'save'
    $other=New-Companion -Personas $profiles -PreferredId (Read-EchoPreference $pref)
    Confirm-Result ($other.Persona.id -eq 'kurisu') 'restore'
    Confirm-Result (Save-EchoPreference $pref 'gpt') 'save gpt'
    $gptC=New-Companion -Personas $profiles -PreferredId (Read-EchoPreference $pref)
    Confirm-Result ($gptC.Persona.id -eq 'gpt') 'restore gpt'
    Confirm-Result ((New-Companion -Personas $profiles -PreferredId 'unknown').Persona.id -eq 'claude') 'fallback'
    ConvertTo-Json -InputObject @($profiles[0],$profiles[0]) | Set-Content $pref -Encoding UTF8
    $rejected=$false
    try { $null=Get-EchoPersonas $pref } catch { $rejected=$true }
    Confirm-Result $rejected 'duplicate id'
} finally { Remove-Item -LiteralPath $pref }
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
Invoke-CompanionEvent $s message '切换角色' $now
Confirm-Result ($s.Persona.id -eq 'kurisu' -and $s.Deadline -eq $now.AddMinutes(5) -and $s.Mood -eq 'focus') 'keep focus on switch'
Invoke-CompanionEvent $s message '切换角色' $now
Confirm-Result ($s.Persona.id -eq 'gpt' -and $s.Deadline -eq $now.AddMinutes(5) -and $s.Mood -eq 'focus') 'keep focus on gpt switch'
Invoke-CompanionEvent $s message '切换角色' $now
Confirm-Result ($s.Persona.id -eq 'claude' -and $s.Deadline -eq $now.AddMinutes(5) -and $s.Mood -eq 'focus') 'keep focus on return'
Invoke-CompanionEvent $s tick -Now $now.AddSeconds(299)
Confirm-Result (!$s.Notify) 'not early'
Invoke-CompanionEvent $s tick -Now $now.AddMinutes(5)
Confirm-Result ($s.Notify -and !$s.Deadline -and $s.Text -eq $s.Persona.finish) 'due'
Invoke-CompanionEvent $s tick -Now $now.AddMinutes(6)
Confirm-Result (!$s.Notify) 'only once'
Invoke-CompanionEvent $s message '专注' $now
Confirm-Result ($s.Deadline -eq $now.AddMinutes(25)) 'default'
Invoke-CompanionEvent $s message '取消'
Invoke-CompanionEvent $s tick -Now $now.AddHours(1)
Confirm-Result (!$s.Notify -and !$s.Deadline) 'cancel'
Invoke-CompanionEvent $s message '你好'
Confirm-Result ($s.Text.Contains('Claude')) 'local chat'
foreach ($person in $profiles) {
    foreach ($inputText in '你好','おはよう','休息','できたよ！','今天好累','你真可爱','失敗した','ループ','その他') {
        Confirm-Result ((Get-CompanionReply $inputText $person) -match '[ぁ-ゖァ-ヺ]') "Japanese local reply $($person.id)"
    }
}
'Workflow OK'
. "$PSScriptRoot\PlannerCore.ps1"
. "$PSScriptRoot\PresenceCore.ps1"
. "$PSScriptRoot\SubtitlesCore.ps1"
. "$PSScriptRoot\DesktopPetCore.ps1"
. "$PSScriptRoot\MemoryCore.ps1"
. "$PSScriptRoot\BridgeCore.ps1"
. "$PSScriptRoot\VoiceCore.ps1"
& "$PSScriptRoot\..\src\Echo.Desktop\Desktop.ps1" -TestUI
