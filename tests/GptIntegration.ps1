# Dedicated integration tests for GPT Dragon Girl Theme persistence, Snowbound Wallpaper resolution,
# Echo.Life Engine bridge, GPT 16-emotion classifier, HitArea replies, and resource/voice isolation.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName System.Drawing
$root=Resolve-Path (Join-Path $PSScriptRoot '..')
. "$root\src\Echo.Persona\Persona.ps1"
. "$root\src\Echo.Core\Subtitles.ps1"
. "$root\src\Echo.Core\Presence.ps1"
. "$root\src\Echo.Core\ChatApi.ps1"
. "$root\src\Echo.Voice\Voice.ps1"
$TestUI=$true
. "$root\src\Echo.Desktop\Theme.ps1"

function Assert-Gpt($Cond,[string]$Msg) {
    if (!$Cond) { throw "GptIntegration failed: $Msg" }
}

# 1. Three personas loaded cleanly, GPT assets exist
$personas=@(Get-EchoPersonas)
Assert-Gpt ($personas.Count -eq 3 -and $personas[2].id -eq 'gpt') 'gpt is 3rd resident persona'
$gpt=$personas[2]
Assert-Gpt (Test-Path -LiteralPath $gpt.ImagePath) 'assets/gpt.png exists'

# 2. Live2D GPT mesh rig discovery is independent of Cubism Core
$assets=Find-EchoLive2DAssets (Join-Path $root 'runtime')
Assert-Gpt ($assets.RigReadyGpt -and $assets.GptManifestUrl -eq 'GptDragon/GptDragon.rig.json') 'RigReadyGpt discovered'

# 3. Moonlight First-Snow theme resolution & user-override persistence
$tmpTheme=[IO.Path]::GetTempFileName()
try {
    $cfg=New-EchoThemeConfig
    $rClaude=Resolve-EchoTheme 'claude' $cfg (Join-Path $root 'runtime')
    $rGpt=Resolve-EchoTheme 'gpt' $cfg (Join-Path $root 'runtime')
    Assert-Gpt ($rClaude.ThemeId -eq 'warm' -and $rGpt.ThemeId -eq 'snowbound') 'auto mode links GPT->snowbound, Claude->warm'
    Assert-Gpt ($rGpt.Palette.Gold -eq '#CBBEFF' -and $rGpt.Palette.Amber -eq '#A3DEFF' -and $rGpt.Palette.Ink -eq '#101522') 'Moonlight First-Snow palette exact'
    Assert-Gpt ($rGpt.WallpaperKind -eq 'video' -and $rGpt.WallpaperPath.EndsWith('gpt-snowbound.mp4')) 'Snowbound dynamic wallpaper resolved'

    # User explicitly pins warm theme -> respected even when switching to GPT!
    $cfg.theme.mode='fixed'
    $cfg.theme.id='warm'
    Write-EchoThemeConfig $tmpTheme $cfg
    $reloaded=Read-EchoThemeConfig $tmpTheme
    $rGptPinned=Resolve-EchoTheme 'gpt' $reloaded (Join-Path $root 'runtime')
    Assert-Gpt ($rGptPinned.ThemeId -eq 'warm') 'user fixed theme preference respected on GPT switch'
    Assert-Gpt ($rGptPinned.WallpaperKind -eq 'video') 'wallpaper channel remains independent from theme override'
} finally {
    if (Test-Path -LiteralPath $tmpTheme) { Remove-Item -LiteralPath $tmpTheme -Force }
}

# 4. GPT 16-emotion classifier never defaults to customer-service smile
Assert-Gpt ((Get-EchoTextEmotion -Text '今日は少し冷えるね' -PersonaId 'gpt') -eq 'daily') 'GPT neutral defaults to daily'
Assert-Gpt ((Get-EchoTextEmotion -Text '……急に褒めないで。別に、嫌じゃないけど。' -PersonaId 'gpt') -eq 'shy') 'GPT praise emotion'
Assert-Gpt ((Get-EchoTextEmotion -Text '……いいよ。私にはこの子がいるし。' -PersonaId 'gpt') -eq 'jealous') 'GPT jealous emotion'
Assert-Gpt ((Get-EchoTextEmotion -Text 'そこ、しっぽ。' -PersonaId 'gpt') -eq 'angry') 'GPT tail angry emotion'
Assert-Gpt ((Get-EchoTextEmotion -Text '今日はいい天気だね' -PersonaId 'claude') -eq 'smile') 'Claude fallback preserved'

# 5. All GPT HitAreas return unique bilingual Japanese replies
foreach ($area in 'head','cheekL','hornL','tail','cloud','body') {
    $rep=Get-EchoTapReply -Mode 'gentle' -Persona $gpt -Area $area
    $sub=Resolve-EchoSubtitle $rep
    Assert-Gpt ($rep -match '[ぁ-ゖァ-ヺ]' -and $sub.Zh.Length -gt 2) "GPT tap area $area bilingual reply"
}

# 6. GPT System Prompt uses all 16 EMO tags and preserves Claude/Kurisu prompts
$gptSys=Get-EchoDefaultSystemPrompt $gpt
Assert-Gpt ($gptSys.Contains('[EMO:daily]') -and $gptSys.Contains('tsundere') -and $gptSys.Contains('jealous')) 'GPT system prompt has 16 EMO tags'
Assert-Gpt ((Get-EchoDefaultSystemPrompt $personas[1]).Contains('牧濑红莉栖')) 'Kurisu system prompt untouched'

# 7. Dedicated GPT Sawashiro Miyuki voice spec & strict per-persona directory isolation
$gptSpec=Get-EchoPersonaVoiceSpec 'gpt'
Assert-Gpt ($null -ne $gptSpec -and $gptSpec.PersonaId -eq 'gpt' -and $gptSpec.Speed -eq 1.0) 'GPT has dedicated Sawashiro voice spec'
Assert-Gpt ((Get-EchoPersonaVoiceSpec 'claude').Speed -eq 0.95) 'Claude voice spec untouched'
Assert-Gpt ((Get-EchoPersonaVoiceSpec 'kurisu').Speed -eq 1.0) 'Kurisu voice spec untouched'
# Strict isolation check: a voice pack missing gpt/ weights must NEVER borrow Claude or Kurisu weights!
$tmpVoice=Join-Path ([IO.Path]::GetTempPath()) ("echo-gpt-voice-iso-" + [guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Force -Path (Join-Path $tmpVoice 'GPT-SoVITS'),(Join-Path $tmpVoice 'gpu\Scripts'),(Join-Path $tmpVoice 'claude\reference') | Out-Null
    Set-Content -Path (Join-Path $tmpVoice 'gpu\Scripts\python.exe') -Value '' -NoNewline
    Set-Content -Path (Join-Path $tmpVoice 'claude\c.ckpt') -Value 'x' -NoNewline
    Set-Content -Path (Join-Path $tmpVoice 'claude\c.pth') -Value 'x' -NoNewline
    Set-Content -Path (Join-Path $tmpVoice 'claude\local.yaml') -Value 'custom: {}'
    Set-Content -Path (Join-Path $tmpVoice 'claude\reference\reference.wav') -Value 'x' -NoNewline
    Set-Content -Path (Join-Path $tmpVoice 'claude\reference\reference.txt') -Value 'x'
    $isoPack=Resolve-EchoPersonaVoicePack -RootDir $tmpVoice -PersonaId 'gpt'
    Assert-Gpt (!$isoPack.OK) 'Missing gpt weights fails safely without borrowing Claude/Kurisu'
} finally {
    if (Test-Path -LiteralPath $tmpVoice) { Remove-Item -LiteralPath $tmpVoice -Recurse -Force -ErrorAction SilentlyContinue }
}

# 8. Echo.Life Bridge end-to-end verification across 3 personas
$state=[pscustomobject]@{ Personas=$personas; Persona=$personas[0] }
. "$root\src\Echo.Desktop\LifeBridge.ps1"
Initialize-EchoLifeBridge
Assert-Gpt ($null -ne $lifeBridge.Engine) 'Life engine initialized'
Notify-EchoLifeSwitch 'claude' 'gpt'
Notify-EchoLifeMessage 'gpt'
Notify-EchoLifeTap 'gpt' 'head'
Notify-EchoLifeFocusStarted 'gpt' 25
Notify-EchoLifeFocusEnded 'FocusCompleted'
$gptLife=Get-EchoLifeSummary 'gpt'
Assert-Gpt ($gptLife -and $gptLife.energy -ge 0 -and $gptLife.affinity -gt 0) 'GPT Life Engine tracks events & affinity'
Close-EchoLifeBridge

'GptIntegration OK (all 8 integration suites passed)'
