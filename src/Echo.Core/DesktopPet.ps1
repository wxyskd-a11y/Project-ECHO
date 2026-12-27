# Pure configuration, screen geometry, snap, gaze, and alpha hit-test helpers for Desktop Pet mode. No WPF dependency.
Set-StrictMode -Version Latest

function New-EchoPetConfig {
    return [pscustomobject]@{
        Left=$null
        Top=$null
        Width=300
        Height=400
        ClickThrough=$true
        Locked=$false
        SnapToTaskbar=$true
        Framing='full'
        ShowBubble=$true
    }
}

function Repair-EchoPetConfig($Config) {
    $clean=New-EchoPetConfig
    if ($Config -is [Collections.IDictionary]) { $Config=[pscustomobject]$Config }
    if ($Config -isnot [pscustomobject] -or $Config -is [array]) { return $clean }
    foreach ($key in 'ClickThrough','Locked','SnapToTaskbar','ShowBubble') {
        if ($Config.PSObject.Properties[$key] -and $Config.$key -is [bool]) {
            $clean.$key=$Config.$key
        }
    }
    foreach ($pair in @(@('Width',180,560,300),@('Height',240,740,400))) {
        $k=$pair[0]
        if ($Config.PSObject.Properties[$k] -and $null -ne $Config.$k) {
            $n=0
            if ([int]::TryParse([string]$Config.$k,[ref]$n)) {
                $clean.$k=[math]::Max($pair[1],[math]::Min($pair[2],$n))
            }
        }
    }
    foreach ($k in 'Left','Top') {
        if ($Config.PSObject.Properties[$k] -and $null -ne $Config.$k -and [string]$Config.$k -ne '') {
            $v=0.0
            if ([double]::TryParse([string]$Config.$k,'Float',[cultureinfo]::InvariantCulture,[ref]$v) -and
                ![double]::IsNaN($v) -and ![double]::IsInfinity($v)) {
                $clean.$k=[math]::Round($v,1,[MidpointRounding]::AwayFromZero)
            }
        }
    }
    if ($Config.PSObject.Properties['Framing'] -and $Config.Framing -is [string]) {
        $f=$Config.Framing.Trim().ToLowerInvariant()
        if ($f -in 'full','medium','close') { $clean.Framing=$f }
    }
    return $clean
}

function Read-EchoPetConfig([string]$Path="$env:LOCALAPPDATA\EchoDesktop\pet.json") {
    try {
        if ($Path -and [IO.File]::Exists($Path)) {
            $json=[IO.File]::ReadAllText($Path,[Text.UTF8Encoding]::new($false,$true))
            if ($json.TrimStart().StartsWith('{')) {
                return Repair-EchoPetConfig (ConvertFrom-Json -InputObject $json -ErrorAction Stop)
            }
        }
    } catch {}
    return New-EchoPetConfig
}

function Write-EchoPetConfig([string]$Path="$env:LOCALAPPDATA\EchoDesktop\pet.json",$Config) {
    if (!$Path) { return }
    $json=Repair-EchoPetConfig $Config | ConvertTo-Json -Depth 4
    $Path=[IO.Path]::GetFullPath($Path)
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    $tmp="$Path.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tmp,$json,[Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tmp,$Path,[System.Management.Automation.Language.NullString]::Value) }
        else { [IO.File]::Move($tmp,$Path) }
    } finally {
        if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
    }
}

function Resolve-EchoPetBounds($Config,$WorkArea) {
    $cfg=Repair-EchoPetConfig $Config
    $waLeft=[double]$WorkArea.Left
    $waTop=[double]$WorkArea.Top
    $waRight=[double]$WorkArea.Right
    $waBottom=[double]$WorkArea.Bottom
    $waW=[math]::Max(240.0,$waRight-$waLeft)
    $waH=[math]::Max(280.0,$waBottom-$waTop)
    $w=[math]::Min([double]$cfg.Width,$waW)
    $h=[math]::Min([double]$cfg.Height,$waH)
    $left=if ($null -ne $cfg.Left) { [double]$cfg.Left } else { $waRight - $w - 24.0 }
    $top=if ($null -ne $cfg.Top) { [double]$cfg.Top } else { $waBottom - $h }
    $minLeft=$waLeft - $w * 0.25
    $maxLeft=$waRight - $w * 0.75
    $minTop=$waTop - $h * 0.15
    $maxTop=$waBottom - $h * 0.5
    if ($left -lt $minLeft -or $left -gt $maxLeft -or $top -lt $minTop -or $top -gt $maxTop) {
        $left=[math]::Max($waLeft,[math]::Min($waRight - $w,$left))
        $top=[math]::Max($waTop,[math]::Min($waBottom - $h,$top))
    }
    return [pscustomobject]@{
        Left=[math]::Round($left,1)
        Top=[math]::Round($top,1)
        Width=[int][math]::Round($w)
        Height=[int][math]::Round($h)
    }
}

function Snap-EchoPetPosition([double]$Left,[double]$Top,[double]$Width,[double]$Height,$WorkArea,[bool]$SnapToTaskbar=$true,[double]$Threshold=28.0) {
    $waLeft=[double]$WorkArea.Left
    $waTop=[double]$WorkArea.Top
    $waRight=[double]$WorkArea.Right
    $waBottom=[double]$WorkArea.Bottom
    $x=[math]::Max($waLeft - $Width * 0.2,[math]::Min($waRight - $Width * 0.8,$Left))
    $y=[math]::Max($waTop,[math]::Min($waBottom - $Height * 0.6,$Top))
    $snapped=$false
    if ($SnapToTaskbar -and [math]::Abs(($y + $Height) - $waBottom) -le $Threshold) {
        $y=$waBottom - $Height
        $snapped=$true
    }
    if ([math]::Abs($x - $waLeft) -le 18.0) { $x=$waLeft }
    elseif ([math]::Abs(($x + $Width) - $waRight) -le 18.0) { $x=$waRight - $Width }
    return [pscustomobject]@{
        Left=[math]::Round($x,1)
        Top=[math]::Round($y,1)
        SnappedToTaskbar=$snapped
    }
}

function ConvertTo-EchoPetGaze([double]$CursorX,[double]$CursorY,[double]$PetLeft,[double]$PetTop,[double]$PetWidth,[double]$PetHeight,[double]$EyeLine=0.22) {
    $cx=$PetLeft + $PetWidth * 0.5
    $cy=$PetTop + $PetHeight * $EyeLine
    $rx=[math]::Max(220.0,$PetWidth * 1.45)
    $ry=[math]::Max(200.0,$PetHeight * 0.95)
    $nx=[math]::Round([math]::Max(-1.0,[math]::Min(1.0,($CursorX - $cx) / $rx)),3)
    $ny=[math]::Round([math]::Max(-1.0,[math]::Min(1.0,($CursorY - $cy) / $ry)),3)
    return [pscustomobject]@{ X=$nx; Y=$ny }
}

function Test-EchoPetAlphaHit([byte[]]$Mask,[int]$MaskWidth,[int]$MaskHeight,[double]$NormX,[double]$NormY,[int]$Threshold=20) {
    if ($NormX -lt 0.0 -or $NormX -ge 1.0 -or $NormY -lt 0.0 -or $NormY -ge 1.0) { return $false }
    if (!$Mask -or $MaskWidth -le 0 -or $MaskHeight -le 0 -or $Mask.Length -lt ($MaskWidth * $MaskHeight)) {
        # Fallback central silhouette ellipse before the first alpha mask arrives.
        $dx=($NormX - 0.5) / 0.34
        $dy=($NormY - 0.52) / 0.46
        return (($dx * $dx + $dy * $dy) -le 1.0)
    }
    $gx=[math]::Max(0,[math]::Min($MaskWidth - 1,[int][math]::Floor($NormX * $MaskWidth)))
    $gy=[math]::Max(0,[math]::Min($MaskHeight - 1,[int][math]::Floor($NormY * $MaskHeight)))
    return ([int]$Mask[$gy * $MaskWidth + $gx] -ge $Threshold)
}

function Resolve-EchoPetBubblePosition([double]$PetLeft,[double]$PetTop,[double]$PetWidth,[double]$PetHeight,[double]$BubbleWidth,[double]$BubbleHeight,$WorkArea) {
    $waLeft=[double]$WorkArea.Left
    $waTop=[double]$WorkArea.Top
    $waRight=[double]$WorkArea.Right
    $waBottom=[double]$WorkArea.Bottom
    $x=$PetLeft + ($PetWidth - $BubbleWidth) * 0.5
    $x=[math]::Max($waLeft + 8.0,[math]::Min($waRight - $BubbleWidth - 8.0,$x))
    $y=$PetTop - $BubbleHeight + 12.0
    if ($y -lt ($waTop + 8.0)) {
        $below=$PetTop + $PetHeight - 24.0
        if (($below + $BubbleHeight) -le ($waBottom - 8.0)) { $y=$below }
        else { $y=$waTop + 8.0 }
    }
    return [pscustomobject]@{ Left=[math]::Round($x,1); Top=[math]::Round($y,1) }
}
