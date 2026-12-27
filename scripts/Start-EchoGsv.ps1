param(
    [string]$GsvDir=$env:ECHO_GSV_DIR,
    [string]$PythonExe=$env:ECHO_GSV_PYTHON,
    [string]$ConfigPath='GPT_SoVITS/configs/tts_infer.yaml',
    [ValidateSet('127.0.0.1','localhost','::1')][string]$BindHost='127.0.0.1',
    [ValidateRange(1,65535)][int]$Port=9880,
    [string[]]$AllowOrigin=@(),
    [switch]$DryRun
)
$ErrorActionPreference='Stop'
if (!$GsvDir) { $GsvDir=$PWD.Path }
$GsvDir=(Get-Item -LiteralPath $GsvDir).FullName
if (!(Test-Path -LiteralPath (Join-Path $GsvDir 'api_v2.py') -PathType Leaf)) {
    throw 'Set -GsvDir or ECHO_GSV_DIR to the folder containing api_v2.py.'
}
if (!$PythonExe) {
    foreach ($relative in '..\gpu\Scripts\python.exe','..\cpu\Scripts\python.exe','..\venv\Scripts\python.exe','runtime\python.exe') {
        $candidate=Join-Path $GsvDir $relative
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $PythonExe=$candidate; break }
    }
}
if (!$PythonExe) { throw 'Specify -PythonExe or ECHO_GSV_PYTHON.' }
$PythonExe=(Get-Command $PythonExe -CommandType Application | Select-Object -First 1).Source
if (![IO.Path]::IsPathRooted($ConfigPath)) { $ConfigPath=Join-Path $GsvDir $ConfigPath }
$ConfigPath=(Get-Item -LiteralPath $ConfigPath).FullName
$listeners=[Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
if ($Port -in $listeners.Port) {
    if (!$DryRun) { throw "TCP port $Port is already listening. Choose another -Port." }
    Write-Warning "TCP port $Port is already listening."
}
$wrapper=Join-Path $PSScriptRoot 'gsv_cors_wrapper.py'
$arguments=@($wrapper,'--gsv-dir',$GsvDir,'-a',$BindHost.ToLowerInvariant(),'-p',"$Port",'-c',$ConfigPath)
foreach ($origin in $AllowOrigin) { $arguments+=@('--allow-origin',$origin) }
if ($DryRun) {
    $quoted=@($PythonExe)+$arguments | ForEach-Object { "'" + $_.Replace("'","''") + "'" }
    return "& " + ($quoted -join ' ')
}
& $PythonExe @arguments
if ($LASTEXITCODE) { throw "GPT-SoVITS exited with code $LASTEXITCODE." }
