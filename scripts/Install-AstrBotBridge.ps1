# Installs or updates the local astrbot_plugin_echo_bridge plugin into an AstrBot data directory.
param(
    [string]$AstrBotDataDir='C:\AstrBot\data'
)
$ErrorActionPreference='Stop'
$src=Join-Path (Split-Path -Parent $PSScriptRoot) 'integrations\astrbot_plugin_echo_bridge'
if (!(Test-Path -LiteralPath $src -PathType Container)) {
    throw "未找到插件源码目录：$src"
}
if (!(Test-Path -LiteralPath $AstrBotDataDir -PathType Container)) {
    throw "未找到 AstrBot 数据目录：$AstrBotDataDir"
}
$dst=Join-Path $AstrBotDataDir 'plugins\astrbot_plugin_echo_bridge'
[void](New-Item -ItemType Directory -Path $dst -Force)

$files=@('__init__.py','main.py','bridge_store.py','http_server.py','metadata.yaml','_conf_schema.json')
foreach ($f in $files) {
    Copy-Item -LiteralPath (Join-Path $src $f) -Destination (Join-Path $dst $f) -Force
}
Write-Host "已部署 astrbot_plugin_echo_bridge 到：$dst"
