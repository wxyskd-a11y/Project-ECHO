# Pure core tests for Echo.Core DesktopPet config, geometry, taskbar snap, gaze, and alpha hit-testing.
$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\src\Echo.Core\DesktopPet.ps1"

function Confirm-Pet($Condition,[string]$Name) {
    if (!$Condition) { throw "DesktopPet core check failed: $Name" }
}

$cfg=New-EchoPetConfig
Confirm-Pet ($null -eq $cfg.Left -and $null -eq $cfg.Top -and $cfg.Width -eq 300 -and $cfg.Height -eq 400 -and
    $cfg.ClickThrough -and !$cfg.Locked -and $cfg.SnapToTaskbar -and $cfg.Framing -eq 'full' -and $cfg.ShowBubble) 'defaults'

$repaired=Repair-EchoPetConfig @{ Left=123.45; Top='bad'; Width=999; Height=50; ClickThrough='false'; Locked=$true; Framing='MEDIUM'; Extra='discard' }
Confirm-Pet ($repaired.Left -eq 123.5 -and $null -eq $repaired.Top -and $repaired.Width -eq 560 -and $repaired.Height -eq 240 -and
    $repaired.ClickThrough -and $repaired.Locked -and $repaired.Framing -ceq 'medium') 'repair clamping and types'

$tmpPet=Join-Path ([IO.Path]::GetTempPath()) "$([guid]::NewGuid()).json"
try {
    Confirm-Pet ((Read-EchoPetConfig $tmpPet).Width -eq 300) 'missing file defaults'
    Write-EchoPetConfig $tmpPet $repaired
    $loaded=Read-EchoPetConfig $tmpPet
    Confirm-Pet ($loaded.Left -eq 123.5 -and $loaded.Width -eq 560 -and $loaded.Height -eq 240 -and
        $loaded.Locked -and $loaded.Framing -ceq 'medium' -and [IO.File]::ReadAllText($tmpPet) -notmatch 'Extra|discard') 'round trip BOM-free allowlisted'
    [IO.File]::WriteAllText($tmpPet,'{"Width":')
    Confirm-Pet ((Read-EchoPetConfig $tmpPet).Width -eq 300) 'corrupt json fallback'
} finally {
    if (Test-Path -LiteralPath $tmpPet) { Remove-Item -LiteralPath $tmpPet }
}

$wa=[pscustomobject]@{ Left=0; Top=0; Right=1920; Bottom=1040 }
$bDefault=Resolve-EchoPetBounds (New-EchoPetConfig) $wa
Confirm-Pet ($bDefault.Left -eq 1596 -and $bDefault.Top -eq 640 -and $bDefault.Width -eq 300 -and $bDefault.Height -eq 400) 'default bottom-right taskbar standing bounds'

$offscreen=New-EchoPetConfig; $offscreen.Left=4000; $offscreen.Top=-500
$bClamped=Resolve-EchoPetBounds $offscreen $wa
Confirm-Pet ($bClamped.Left -eq 1620 -and $bClamped.Top -eq 0) 'offscreen monitor recovery'

$snapped=Snap-EchoPetPosition 1612 622 300 400 $wa $true 28
Confirm-Pet ($snapped.SnappedToTaskbar -and $snapped.Top -eq 640 -and $snapped.Left -eq 1620) 'magnetic snap to taskbar and right edge'
$free=Snap-EchoPetPosition 500 300 300 400 $wa $true 28
Confirm-Pet (!$free.SnappedToTaskbar -and $free.Left -eq 500 -and $free.Top -eq 300) 'free position unchanged'

$gCenter=ConvertTo-EchoPetGaze 1750 728 1600 640 300 400 0.22
Confirm-Pet ($gCenter.X -eq 0 -and $gCenter.Y -eq 0) 'gaze centered on eye line'
$gFar=ConvertTo-EchoPetGaze 0 0 1600 640 300 400 0.22
Confirm-Pet ($gFar.X -eq -1 -and $gFar.Y -eq -1) 'gaze clamped to [-1, 1]'

# Alpha mask hit-test (fallback ellipse + explicit mask).
Confirm-Pet ((Test-EchoPetAlphaHit $null 0 0 0.5 0.5) -and !(Test-EchoPetAlphaHit $null 0 0 0.02 0.02)) 'fallback silhouette ellipse'
$mask=New-Object byte[] (4*4)
$mask[5]=255 # (x=1, y=1)
Confirm-Pet ((Test-EchoPetAlphaHit $mask 4 4 0.30 0.30 20) -and !(Test-EchoPetAlphaHit $mask 4 4 0.05 0.05 20) -and !(Test-EchoPetAlphaHit $mask 4 4 1.0 0.3 20)) 'explicit alpha mask hit test'

# Bubble positioning flips below if pet is near top edge.
$bubAbove=Resolve-EchoPetBubblePosition 1600 640 300 400 292 100 $wa
Confirm-Pet ($bubAbove.Top -eq 552 -and $bubAbove.Left -le (1920 - 292 - 8)) 'bubble above head'
$bubFlip=Resolve-EchoPetBubblePosition 800 10 300 400 292 100 $wa
Confirm-Pet ($bubFlip.Top -gt 350) 'bubble flips below when near top'

'DesktopPet core OK'
