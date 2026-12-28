param(
    [string]$VoiceDir='',
    [ValidateSet('127.0.0.1','localhost','::1')][string]$BindHost='127.0.0.1',
    [ValidateRange(1,65535)][int]$Port=9880,
    [string]$Token=$env:ECHO_WEB_VOICE_TOKEN,
    [ValidateSet('none','claude','kurisu','all')][string]$Warm='all',
    [int]$RateLimit=30,
    [string[]]$AllowOrigin=@(),
    [switch]$Tunnel,
    [string]$NamedTunnelToken=$env:ECHO_CF_TUNNEL_TOKEN,
    [string]$PublicUrl='',
    [switch]$InstallStartup,
    [switch]$RemoveStartup,
    [switch]$DryRun
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\src\Echo.Voice\Voice.ps1"

$startupDir=[Environment]::GetFolderPath('Startup')
$startupLnk=Join-Path $startupDir 'Project-ECHO-WebVoice.lnk'
if ($RemoveStartup) {
    if (Test-Path -LiteralPath $startupLnk) {
        Remove-Item -LiteralPath $startupLnk -Force
        Write-Host "已移除开机自启快捷方式: $startupLnk" -ForegroundColor Yellow
    } else {
        Write-Host "未检测到开机自启快捷方式。" -ForegroundColor Gray
    }
    return
}

if ($InstallStartup) {
    $scriptFull=(Get-Item -LiteralPath $PSCommandPath).FullName
    $argParts=@('-NoProfile','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File',"`"$scriptFull`"")
    if ($Port -ne 9880) { $argParts+=@('-Port',"$Port") }
    if ($Token -and $Token.Trim()) { $argParts+=@('-Token',$Token.Trim()) }
    if ($NamedTunnelToken -and $NamedTunnelToken.Trim()) { $argParts+=@('-NamedTunnelToken',$NamedTunnelToken.Trim()) }
    elseif ($Tunnel) { $argParts+='-Tunnel' }
    if ($PublicUrl -and $PublicUrl.Trim()) { $argParts+=@('-PublicUrl',$PublicUrl.Trim()) }
    $ws=New-Object -ComObject WScript.Shell
    $sc=$ws.CreateShortcut($startupLnk)
    $sc.TargetPath=(Get-Command powershell.exe).Source
    $sc.Arguments=($argParts -join ' ')
    $sc.WorkingDirectory=(Split-Path $scriptFull -Parent)
    $sc.WindowStyle=7
    $sc.Description='Project ECHO 本地双角色日语语音服务（自动后台启动）'
    $sc.Save()
    Write-Host "已配置开机自启: $startupLnk" -ForegroundColor Green
    return
}

$pack=Resolve-EchoPersonaVoicePack -RootDir $VoiceDir
if (!$pack.OK) { throw $pack.Error }

$httpScript=Join-Path $PSScriptRoot '..\src\Echo.Voice\PersonaSpeechHttp.py'
$httpScript=(Get-Item -LiteralPath $httpScript).FullName

$listeners=[Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
if ($Port -in $listeners.Port) {
    if (!$DryRun) { throw "端口 $Port 已被占用，请更换 -Port 或关闭现有语音服务。" }
    Write-Warning "端口 $Port 已被占用。"
}

$argsList=@('-u',$httpScript,'-a',$BindHost,'-p',"$Port",'--warm',$Warm,'--rate-limit',"$RateLimit")
if ($Token -and $Token.Trim()) { $argsList+=@('--token',$Token.Trim()) }
foreach ($origin in $AllowOrigin) { $argsList+=@('--allow-origin',$origin) }

if ($DryRun) {
    $quoted=@($pack.PythonExe)+$argsList | ForEach-Object { "'" + $_.Replace("'","''") + "'" }
    return "Push-Location '$($pack.RootDir)'; & " + ($quoted -join ' ')
}

$accel=if ($pack.Accelerator -eq 'gpu') { 'GPU 加速 (CUDA)' } else { 'CPU' }
Write-Host "Project ECHO 双角色日语语音服务（Claude 早见沙织 0.95x / 牧濑红莉栖 原速）" -ForegroundColor Cyan
Write-Host "  目录: $($pack.RootDir)"
Write-Host "  引擎: $accel ($($pack.PythonExe))"
Write-Host "  地址: http://${BindHost}:${Port}"
if ($Token -and $Token.Trim()) { Write-Host "  鉴权: Bearer Token 已开启" }

$stateDir=Join-Path $env:LOCALAPPDATA 'EchoDesktop'
[void][IO.Directory]::CreateDirectory($stateDir)
$statePath=Join-Path $stateDir 'web-voice-state.json'

$tunnelProc=$null
try {
    $resolvedPublic=$PublicUrl.Trim()
    if ($NamedTunnelToken -and $NamedTunnelToken.Trim()) {
        $cf=Get-Command cloudflared -ErrorAction SilentlyContinue
        if (!$cf) {
            throw '未找到 cloudflared。请先安装：winget install Cloudflare.cloudflared'
        }
        Write-Host "  固定隧道: 正在启动 Cloudflare Named Tunnel -> http://${BindHost}:${Port} ..." -ForegroundColor Yellow
        $cfLogDir=Join-Path $stateDir 'logs'
        [void][IO.Directory]::CreateDirectory($cfLogDir)
        $cfErrLog=Join-Path $cfLogDir 'web-tunnel.err.log'
        $cfOutLog=Join-Path $cfLogDir 'web-tunnel.out.log'
        foreach ($f in $cfErrLog,$cfOutLog) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue } }
        $tunnelProc=Start-Process -FilePath $cf.Source -ArgumentList @('tunnel','--no-autoupdate','run','--token',$NamedTunnelToken.Trim()) -WindowStyle Hidden -RedirectStandardOutput $cfOutLog -RedirectStandardError $cfErrLog -PassThru
        Write-Host "  >>> Cloudflare Named Tunnel 已启动（固定域名永久有效）" -ForegroundColor Green
    } elseif ($Tunnel) {
        $cf=Get-Command cloudflared -ErrorAction SilentlyContinue
        if (!$cf) {
            throw '未找到 cloudflared。请先安装：winget install Cloudflare.cloudflared'
        }
        Write-Host "  公网隧道: 正在启动 Cloudflare Quick Tunnel -> http://${BindHost}:${Port} ..." -ForegroundColor Yellow
        $cfLogDir=Join-Path $stateDir 'logs'
        [void][IO.Directory]::CreateDirectory($cfLogDir)
        $cfErrLog=Join-Path $cfLogDir 'web-tunnel.err.log'
        $cfOutLog=Join-Path $cfLogDir 'web-tunnel.out.log'
        for ($try=1; $try -le 2 -and !$resolvedPublic; $try++) {
            foreach ($f in $cfErrLog,$cfOutLog) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue } }
            $tunnelProc=Start-Process -FilePath $cf.Source -ArgumentList @('tunnel','--url',"http://${BindHost}:${Port}",'--no-autoupdate') -WindowStyle Hidden -RedirectStandardOutput $cfOutLog -RedirectStandardError $cfErrLog -PassThru
            $deadline=(Get-Date).AddSeconds(20)
            while ((Get-Date) -lt $deadline -and !$tunnelProc.HasExited) {
                if (Test-Path -LiteralPath $cfErrLog) {
                    $raw=Get-Content -LiteralPath $cfErrLog -Raw -ErrorAction SilentlyContinue
                    if ($raw -match 'https://[a-z0-9-]+\.trycloudflare\.com') {
                        $resolvedPublic=$Matches[0]
                        break
                    }
                }
                Start-Sleep -Milliseconds 300
            }
            if (!$resolvedPublic -and $tunnelProc -and !$tunnelProc.HasExited) {
                try { $tunnelProc.Kill() } catch {}
                $tunnelProc=$null
            }
        }
        if ($resolvedPublic) {
            Write-Host ""
            Write-Host "  >>> 公网 HTTPS 地址已生成: $resolvedPublic" -ForegroundColor Green
            Write-Host "  >>> 可直接填入网页「语音设置 → 服务地址」，或设为 Cloudflare Pages 环境变量 ECHO_GSV_URL" -ForegroundColor Green
            Write-Host ""
        } else {
            Write-Warning '未在 25 秒内解析到 trycloudflare.com 地址，请检查网络。'
        }
    } else {
        Write-Host "  提示: 打开 https://project-echo-254.pages.dev → 语音设置 → 点击「本机双角色 GSV」即可连入。" -ForegroundColor Green
    }

    try {
        [ordered]@{
            StartedAt=(Get-Date).ToString('o')
            LocalUrl="http://${BindHost}:${Port}"
            TunnelUrl=$resolvedPublic
            TunnelMode=if ($NamedTunnelToken -and $NamedTunnelToken.Trim()) { 'named' } elseif ($Tunnel) { 'quick' } else { 'local' }
            Token=if ($Token) { $Token.Trim() } else { '' }
        } | ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding UTF8
    } catch {}

    Push-Location -LiteralPath $pack.RootDir
    try {
        & $pack.PythonExe @argsList
    } finally {
        Pop-Location
    }
} finally {
    if ($tunnelProc -and !$tunnelProc.HasExited) {
        try { $tunnelProc.Kill() } catch {}
    }
}
