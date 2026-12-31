# Test the installed preference handler without opening a window or using user settings.
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/src/Echo.Persona/Persona.ps1"
. "$root/src/Echo.Core/Workflow.ps1"
$path=Join-Path $root 'src/Echo.Desktop/Desktop.ps1'
$ast=[Management.Automation.Language.Parser]::ParseFile($path,[ref]$null,[ref]$null)
$handler=$ast.Find({param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq 'Sync-EchoSelectedPersona'},$true)
function Sync-EchoSelectedPersona { . ($handler.Body.GetScriptBlock()) }
$TestUI=$false
$PreviewPersona=''
$state=New-Companion -Personas @(Get-EchoPersonas) -PreferredId 'claude'
$ui=@{Paused=$null;Updates=0;Stops=0}
function Interrupt-EchoVoice { $ui.Stops++ }
function Update-CompanionView { $ui.Updates++ }
$preferencePath=[IO.Path]::GetTempFileName()
try {
    foreach ($id in 'gpt','kurisu','claude') {
        if (!(Save-EchoPreference $preferencePath $id)) { throw 'temporary preference write' }
        Sync-EchoSelectedPersona
        Sync-EchoSelectedPersona
        if ($state.Persona.id -ne $id) {throw "switch to $id"}
    }
    [IO.File]::WriteAllText($preferencePath,'nonexistent')
    Sync-EchoSelectedPersona
    if ($ui.Stops -ne 3 -or $ui.Updates -ne 3 -or $state.Persona.id -ne 'claude') { throw 'unexpected extra switch' }
    $state.Deadline=(Get-Date).AddMinutes(8)
    $due=$state.Deadline
    $ui.Paused=120
    [IO.File]::WriteAllText($preferencePath,'gpt')
    Sync-EchoSelectedPersona
    if ($state.Deadline -ne $due -or $ui.Paused -ne 120 -or $state.Persona.id -ne 'gpt') {throw 'paused focus'}
} finally {Remove-Item -LiteralPath $preferencePath}
$web=Get-Content "$root/site/scenes.css" -Raw
$desk=Get-Content "$root/src/Echo.Desktop/Backdrop.ps1" -Raw -Encoding UTF8
foreach ($asset in 'claude-study.webp','kurisu-lab.webp','gpt-observatory.webp') {
    if (!$web.Contains($asset) -or !$desk.Contains($asset) -or !(Test-Path "$root/site/assets/wallpapers/$asset")) {throw "missing $asset"}
}
# The snowbound stage overrides the general room position to keep the moon visible.
$stage=Get-Content "$root/src/Echo.Desktop/live2d/stage.html" -Raw -Encoding UTF8
$position=[regex]::Match($web,'html\[data-theme="snowbound"\]\s+\.studio-backdrop\s*\{\s*background-position:\s*([^;]+);')
if (!$position.Success -or !$stage.Contains('gpt-observatory.webp"] { object-position:'+$position.Groups[1].Value+';')) {
    throw 'Moonlit desktop crop must match the web stage'
}
Write-Output 'PASS desktop persona changes, voice interruption, focus and three web scenes'
