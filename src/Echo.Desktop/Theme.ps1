# Dedicated desktop theme & dynamic wallpaper preference manager.
# Implements Moonlight First-Snow ("snowbound") palette for GPT Dragon Girl alongside
# preserved Warm Dusk ("warm") palette for Claude & Makise Kurisu, persisting user choices atomically.
Set-StrictMode -Version Latest

$script:EchoThemes = @{
    warm = @{
        Id='warm'; Name='暮色暖金'
        Gold='#E9A466'; Paper='#F9E9D4'; Faded='#BEAB96'; Rule='#45382D'
        Ink='#151518'; Cream='#FFF4DD'; Amber='#FFB641'; Muted='#C7C2B9'; Line='#48474A'
        BgStop0='#39291E'; BgStop1='#201B16'; BgStop2='#131210'
        Invitation='#E0B78F'; UserBubble='#382C22'; ZhColor='#BFA992'
        PetBg='#EB1B1612'; PetBorder='#9C744A'; PetSpeaker='#E9A466'; PetText='#F9E9D4'; PetZh='#C9B59C'
        WebViewBg=[System.Drawing.Color]::FromArgb(255,48,32,22)
    }
    lab = @{
        Id='lab'; Name='未来实验室'
        Gold='#FF9F50'; Paper='#F2F6F3'; Faded='#A5C5C4'; Rule='#36565B'
        Ink='#081619'; Cream='#F2F6F3'; Amber='#FF9F50'; Muted='#A5C5C4'; Line='#36565B'
        BgStop0='#17393F'; BgStop1='#0E252B'; BgStop2='#051115'
        Invitation='#87E2DC'; UserBubble='#153337'; ZhColor='#B4CFCF'
        PetBg='#EB0E252B'; PetBorder='#427E81'; PetSpeaker='#FF9F50'; PetText='#F2F6F3'; PetZh='#A5C5C4'
        WebViewBg=[System.Drawing.Color]::FromArgb(255,8,22,25)
    }
    snowbound = @{
        Id='snowbound'; Name='月下拾光'
        Gold='#CBBEFF'; Paper='#F6F8FF'; Faded='#C6CFE0'; Rule='#42516D'
        Ink='#101522'; Cream='#F6F8FF'; Amber='#A3DEFF'; Muted='#A9B5CC'; Line='#42516D'
        BgStop0='#26334C'; BgStop1='#192238'; BgStop2='#101522'
        Invitation='#D6F2FF'; UserBubble='#202A40'; ZhColor='#A9B5CC'
        PetBg='#EB202A40'; PetBorder='#7084A8'; PetSpeaker='#A3DEFF'; PetText='#F6F8FF'; PetZh='#C6CFE0'
        WebViewBg=[System.Drawing.Color]::FromArgb(255,16,21,34)
    }
}

function New-EchoThemeConfig {
    return [pscustomobject]@{
        version=1
        theme=[pscustomobject]@{ mode='auto'; id=$null; colors=[ordered]@{} }
        wallpaper=[pscustomobject]@{ mode='auto'; kind=$null; path=$null; paused=$false }
        motion='system'
        perPersona=[ordered]@{}
    }
}

function Repair-EchoThemeConfig($Raw) {
    $cfg=New-EchoThemeConfig
    if (!$Raw -or ($Raw -isnot [pscustomobject] -and $Raw -isnot [Collections.IDictionary])) { return $cfg }
    if ($Raw -is [Collections.IDictionary]) { $Raw=[pscustomobject]$Raw }
    if ($Raw.PSObject.Properties['theme'] -and $Raw.theme) {
        $t=$Raw.theme
        if ($t.PSObject.Properties['mode'] -and $t.mode -in 'auto','fixed','custom') { $cfg.theme.mode=[string]$t.mode }
        if ($t.PSObject.Properties['id'] -and $t.id -in 'warm','snowbound') { $cfg.theme.id=[string]$t.id }
    }
    if ($Raw.PSObject.Properties['wallpaper'] -and $Raw.wallpaper) {
        $w=$Raw.wallpaper
        if ($w.PSObject.Properties['mode'] -and $w.mode -in 'auto','custom','none') { $cfg.wallpaper.mode=[string]$w.mode }
        if ($w.PSObject.Properties['kind'] -and $w.kind -in 'image','video') { $cfg.wallpaper.kind=[string]$w.kind }
        if ($w.PSObject.Properties['path'] -and $w.path -is [string] -and $w.path.Trim()) { $cfg.wallpaper.path=$w.path.Trim() }
        if ($w.PSObject.Properties['paused'] -and $w.paused -is [bool]) { $cfg.wallpaper.paused=$w.paused }
    }
    if ($Raw.PSObject.Properties['motion'] -and $Raw.motion -in 'system','full','reduce') { $cfg.motion=[string]$Raw.motion }
    if ($Raw.PSObject.Properties['perPersona'] -and $Raw.perPersona) {
        $pp=$Raw.perPersona
        $names=if ($pp -is [Collections.IDictionary]) { @($pp.Keys) } else { @($pp.PSObject.Properties | ForEach-Object { $_.Name }) }
        foreach ($personaKey in $names) {
            if ($personaKey -cnotmatch '\A[a-z][a-z0-9_-]{0,31}\z') { continue }
            $entry=if ($pp -is [Collections.IDictionary]) { $pp[$personaKey] } else { $pp.$personaKey }
            if ($entry) { $cfg.perPersona[$personaKey]=$entry }
        }
    }
    return $cfg
}

function Read-EchoThemeConfig([string]$Path="$env:LOCALAPPDATA\EchoDesktop\theme.json") {
    try {
        if ($Path -and [IO.File]::Exists($Path)) {
            $raw=[IO.File]::ReadAllText($Path,[Text.UTF8Encoding]::new($false,$true))
            if ($raw.TrimStart().StartsWith('{')) {
                $parsed=ConvertFrom-Json -InputObject $raw -ErrorAction Stop
                if ($parsed.PSObject.Properties['version'] -and [int]$parsed.version -gt 1) { return (New-EchoThemeConfig) }
                return (Repair-EchoThemeConfig $parsed)
            }
        }
    } catch {}
    return (New-EchoThemeConfig)
}

function Write-EchoThemeConfig([string]$Path="$env:LOCALAPPDATA\EchoDesktop\theme.json",$Config) {
    if (!$Path) { return }
    $json=(Repair-EchoThemeConfig $Config) | ConvertTo-Json -Depth 6
    $full=[IO.Path]::GetFullPath($Path)
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($full))
    $tmp="$full.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tmp,$json,[Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($full)) { [IO.File]::Replace($tmp,$full,[System.Management.Automation.Language.NullString]::Value) }
        else { [IO.File]::Move($tmp,$full) }
    } finally {
        if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
    }
}

function Resolve-EchoTheme([string]$PersonaId,$ThemeConfig,[string]$RuntimeDir='') {
    $cfg=if ($ThemeConfig) { $ThemeConfig } else { New-EchoThemeConfig }
    $defaultTheme=if ($PersonaId -eq 'gpt') { 'snowbound' } elseif ($PersonaId -eq 'kurisu') { 'lab' } else { 'warm' }
    $effectiveTheme=$defaultTheme

    # 1. Global explicit theme override (respects user pinning warm or snowbound!)
    if ($cfg.theme.mode -eq 'fixed' -and $cfg.theme.id -in 'warm','snowbound') {
        $effectiveTheme=$cfg.theme.id
    }
    # 2. Per-persona explicit override if set
    if ($cfg.perPersona -and $cfg.perPersona.Contains($PersonaId)) {
        $pp=$cfg.perPersona[$PersonaId]
        if ($pp -and $pp.PSObject.Properties['themeId'] -and $pp.themeId -in 'warm','snowbound') {
            $effectiveTheme=[string]$pp.themeId
        }
    }

    # 3. Wallpaper resolution (independent channel from theme!)
    $wpMode=$cfg.wallpaper.mode
    $wpKind=''; $wpPath=''; $wpPoster=''
    if ($wpMode -eq 'custom' -and $cfg.wallpaper.path) {
        $wpKind=if ($cfg.wallpaper.kind) { $cfg.wallpaper.kind } else { 'image' }
        $wpPath=$cfg.wallpaper.path
    } elseif ($wpMode -eq 'auto' -and $PersonaId -eq 'gpt' -and $RuntimeDir) {
        $mp4=Join-Path $RuntimeDir 'wallpapers\gpt-snowbound.mp4'
        $jpg=Join-Path $RuntimeDir 'wallpapers\gpt-snowbound.jpg'
        if (Test-Path -LiteralPath $mp4) { $wpKind='video'; $wpPath=$mp4 }
        if (Test-Path -LiteralPath $jpg) { $wpPoster=$jpg; if (!$wpPath) { $wpKind='image'; $wpPath=$jpg } }
    }

    return [pscustomobject]@{
        ThemeId=$effectiveTheme
        Palette=$script:EchoThemes[$effectiveTheme]
        WallpaperMode=$wpMode
        WallpaperKind=$wpKind
        WallpaperPath=$wpPath
        WallpaperPoster=$wpPoster
        Paused=[bool]$cfg.wallpaper.paused
    }
}

function New-EchoFrozenBrush([string]$Hex) {
    $b=[Windows.Media.BrushConverter]::new().ConvertFromString($Hex)
    $b.Freeze()
    return $b
}

$theme=@{
    Path=Join-Path $env:LOCALAPPDATA 'EchoDesktop\theme.json'
    Config=$null
    Effective=$null
    LastThemeId=''
}
$theme.Config=if ((Get-Variable -Name TestUI -ErrorAction SilentlyContinue) -and $TestUI) {
    New-EchoThemeConfig
} else {
    Read-EchoThemeConfig $theme.Path
}

function Save-EchoThemeSettings {
    if ((Get-Variable -Name TestUI -ErrorAction SilentlyContinue) -and $TestUI) { return }
    try { Write-EchoThemeConfig $theme.Path $theme.Config } catch {}
}

function Set-EchoThemeMode([string]$Mode,[string]$ThemeId='') {
    if ($Mode -notin 'auto','fixed') { return }
    $theme.Config.theme.mode=$Mode
    $theme.Config.theme.id=if ($Mode -eq 'fixed' -and $ThemeId -in 'warm','snowbound') { $ThemeId } else { $null }
    Save-EchoThemeSettings
    Apply-EchoDesktopTheme -Force
}

function Apply-EchoDesktopTheme([switch]$Force) {
    if (!(Get-Variable -Name state -ErrorAction SilentlyContinue) -or !$state -or !$state.Persona) { return }
    $runtimeRoot=if (Get-Variable -Name folder -ErrorAction SilentlyContinue) { $folder } else { Join-Path $PSScriptRoot '..\..\runtime' }
    $eff=Resolve-EchoTheme -PersonaId $state.Persona.id -ThemeConfig $theme.Config -RuntimeDir $runtimeRoot
    $theme.Effective=$eff
    $pal=$eff.Palette
    $changed=$Force -or ($theme.LastThemeId -ne $eff.ThemeId)
    $theme.LastThemeId=$eff.ThemeId

    if ($changed -and (Get-Variable -Name lounge -ErrorAction SilentlyContinue) -and $lounge) {
        try {
            $lounge.Resources['Gold']=New-EchoFrozenBrush $pal.Gold
            $lounge.Resources['Paper']=New-EchoFrozenBrush $pal.Paper
            $lounge.Resources['Faded']=New-EchoFrozenBrush $pal.Faded
            $lounge.Resources['Rule']=New-EchoFrozenBrush $pal.Rule
            $lounge.Resources['Panel']=New-EchoFrozenBrush $pal.UserBubble
            $lounge.Resources['StageBase']=New-EchoFrozenBrush $pal.BgStop2
            $lounge.Foreground=$lounge.Resources['Paper']

            # Update Lounge root radial gradient cleanly
            $rootGrid=$lounge.Content.Child
            if ($rootGrid -is [Windows.Controls.Grid]) {
                $grad=[Windows.Media.RadialGradientBrush]::new()
                $grad.Center=[Windows.Point]::new(0.8,0.28)
                $grad.GradientOrigin=[Windows.Point]::new(0.8,0.28)
                $grad.RadiusX=0.85; $grad.RadiusY=0.9
                [void]$grad.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.ColorConverter]::ConvertFromString($pal.BgStop0),0.0))
                [void]$grad.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.ColorConverter]::ConvertFromString($pal.BgStop1),0.51))
                [void]$grad.GradientStops.Add([Windows.Media.GradientStop]::new([Windows.Media.ColorConverter]::ConvertFromString($pal.BgStop2),1.0))
                $grad.Freeze()
                $rootGrid.Background=$grad
            }
            $inv=Get-DeskPart Invitation
            if ($inv) { $inv.Foreground=New-EchoFrozenBrush $pal.Invitation }
            $halo=Get-DeskPart Halo
            if ($halo -and $halo.PSObject.Properties['Stroke']) { $halo.Stroke=$lounge.Resources['Gold'] }
        } catch {}
    }

    if ($changed -and (Get-Variable -Name window -ErrorAction SilentlyContinue) -and $window) {
        try {
            $window.Resources['Ink']=New-EchoFrozenBrush $pal.Ink
            $window.Resources['Cream']=New-EchoFrozenBrush $pal.Cream
            $window.Resources['Amber']=New-EchoFrozenBrush $pal.Amber
            $window.Resources['Muted']=New-EchoFrozenBrush $pal.Muted
            $window.Resources['Line']=New-EchoFrozenBrush $pal.Line
            $window.Background=$window.Resources['Ink']
        } catch {}
    }

    # Update Dust particle colors (warm amber vs moonlight ice-blue snow dust)
    if ($changed -and (Get-Command Set-EchoDustTheme -ErrorAction SilentlyContinue)) {
        Set-EchoDustTheme $eff.ThemeId
    }

    # Update Desktop Pet bubble styling cleanly
    if ((Get-Variable -Name pet -ErrorAction SilentlyContinue) -and $pet -and $pet.BubbleParts -and $pet.BubbleParts.Count -gt 0) {
        try {
            if ($pet.BubbleParts.ContainsKey('Card') -and $pet.BubbleParts.Card) {
                $pet.BubbleParts.Card.Background=New-EchoFrozenBrush $pal.PetBg
                $pet.BubbleParts.Card.BorderBrush=New-EchoFrozenBrush $pal.PetBorder
            }
            if ($pet.BubbleParts.ContainsKey('Speaker') -and $pet.BubbleParts.Speaker) {
                $pet.BubbleParts.Speaker.Foreground=New-EchoFrozenBrush $pal.PetSpeaker
            }
            if ($pet.BubbleParts.ContainsKey('Text') -and $pet.BubbleParts.Text) {
                $pet.BubbleParts.Text.Foreground=New-EchoFrozenBrush $pal.PetText
            }
            if ($pet.BubbleParts.ContainsKey('Zh') -and $pet.BubbleParts.Zh) {
                $pet.BubbleParts.Zh.Foreground=New-EchoFrozenBrush $pal.PetZh
            }
        } catch {}
    }

    # Update WebView2 stage theme & Snowbound video backdrop when active
    if ((Get-Variable -Name live2d -ErrorAction SilentlyContinue) -and $live2d -and $live2d.Control -and $live2d.Control.CoreWebView2) {
        try {
            $live2d.Control.DefaultBackgroundColor=$pal.WebViewBg
            $tidJson=ConvertTo-Json $eff.ThemeId
            [void]$live2d.Control.CoreWebView2.ExecuteScriptAsync("window.echoStage && window.echoStage.setTheme && window.echoStage.setTheme($tidJson);")
        } catch {}
    }
}
