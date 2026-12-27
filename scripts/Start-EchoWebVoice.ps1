param(
    [string]$VoiceDir='',
    [ValidateSet('127.0.0.1','localhost','::1')][string]$BindHost='127.0.0.1',
    [ValidateRange(1,65535)][int]$Port=9880,
    [string]$Token=$env:ECHO_WEB_VOICE_TOKEN,
    [ValidateSet('none','claude','kurisu','all')][string]$Warm='all',
    [int]$RateLimit=20,
    [string[]]$AllowOrigin=@(),
    [switch]$Tunnel,
    [switch]$DryRun
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\src\Echo.Voice\Voice.ps1"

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
Write-Host "Project ECHO 双角色日语语音服务（Claude 早见沙织 1.15x / 牧濑红莉栖 原速）" -ForegroundColor Cyan
Write-Host "  目录: $($pack.RootDir)"
Write-Host "  引擎: $accel ($($pack.PythonExe))"
Write-Host "  地址: http://${BindHost}:${Port}"
if ($Token -and $Token.Trim()) { Write-Host "  鉴权: Bearer Token 已开启" }

$tunnelProc=$null
try {
    if ($Tunnel) {
        $cf=Get-Command cloudflared -ErrorAction SilentlyContinue
        if (!$cf) {
            throw '未找到 cloudflared。请先安装：winget install Cloudflare.cloudflared'
        }
        Write-Host "  公网隧道: 正在启动 Cloudflare Quick Tunnel -> http://${BindHost}:${Port} ..." -ForegroundColor Yellow
        $cfLogDir=Join-Path $env:LOCALAPPDATA 'EchoDesktop\logs'
        [void][IO.Directory]::CreateDirectory($cfLogDir)
        $cfErrLog=Join-Path $cfLogDir 'web-tunnel.err.log'
        $cfOutLog=Join-Path $cfLogDir 'web-tunnel.out.log'
        foreach ($f in $cfErrLog,$cfOutLog) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue } }
        $tunnelProc=Start-Process -FilePath $cf.Source -ArgumentList @('tunnel','--url',"http://${BindHost}:${Port}",'--no-autoupdate') -WindowStyle Hidden -RedirectStandardOutput $cfOutLog -RedirectStandardError $cfErrLog -PassThru
        $deadline=(Get-Date).AddSeconds(25)
        $publicUrl=''
        while ((Get-Date) -lt $deadline -and !$tunnelProc.HasExited) {
            if (Test-Path -LiteralPath $cfErrLog) {
                $raw=Get-Content -LiteralPath $cfErrLog -Raw -ErrorAction SilentlyContinue
                if ($raw -match 'https://[a-z0-9-]+\.trycloudflare\.com') {
                    $publicUrl=$Matches[0]
                    break
                }
            }
            Start-Sleep -Milliseconds 300
        }
        if ($publicUrl) {
            Write-Host ""
            Write-Host "  >>> 公网 HTTPS 地址已生成: $publicUrl" -ForegroundColor Green
            Write-Host "  >>> 可直接填入网页「语音设置 → 服务地址」，或设为 Cloudflare Pages 环境变量 ECHO_GSV_URL" -ForegroundColor Green
            Write-Host ""
        } else {
            Write-Warning '未在 25 秒内解析到 trycloudflare.com 地址，请检查网络。'
        }
    } else {
        Write-Host "  提示: 打开 https://project-echo-254.pages.dev → 语音设置 → 点击「本机双角色 GSV」即可连入。" -ForegroundColor Green
    }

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
