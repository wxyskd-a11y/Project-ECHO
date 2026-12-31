# Local setup helper for optional Live2D stage in Project ECHO.
# Downloads WebView2 WPF bridge + open-source PixiJS/pixi-live2d-display into gitignored runtime\live2d\.
$ErrorActionPreference='Stop'
if ([int][Net.ServicePointManager]::SecurityProtocol -ne 0) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root=Resolve-Path (Join-Path $PSScriptRoot '..')
$l2d=Join-Path $root 'runtime\live2d'
$wv2Dir=Join-Path $l2d 'webview2'
$vendorDir=Join-Path $l2d 'vendor'
$modelDir=Join-Path $l2d 'model'
foreach ($d in $l2d,$wv2Dir,$vendorDir,$modelDir) {
    [void][IO.Directory]::CreateDirectory($d)
}

# 1. Create starter config.json if missing.
$cfgPath=Join-Path $l2d 'config.json'
if (!(Test-Path -LiteralPath $cfgPath)) {
    $starter=[ordered]@{
        Scale=1.0
        OffsetX=0
        OffsetY=0
        Expressions=[ordered]@{
            silent='silent'
            gentle='gentle'
            active='active'
            focus='focus'
            happy='happy'
        }
        Motions=[ordered]@{
            silent='Idle'
            gentle='Idle'
            active='TapBody'
            focus='Idle'
            happy='TapBody'
            tap='TapBody'
        }
    } | ConvertTo-Json -Depth 4
    [IO.File]::WriteAllText($cfgPath,$starter,[Text.UTF8Encoding]::new($false))
    Write-Host "[OK] 已生成默认配置：$cfgPath"
}

# 2. Download Microsoft.Web.WebView2 NuGet package and extract net462 WPF DLLs + win-x64 loader.
$coreOut=Join-Path $wv2Dir 'Microsoft.Web.WebView2.Core.dll'
$wpfOut=Join-Path $wv2Dir 'Microsoft.Web.WebView2.Wpf.dll'
$loaderOut=Join-Path $wv2Dir 'WebView2Loader.dll'
if (!(Test-Path -LiteralPath $coreOut) -or !(Test-Path -LiteralPath $wpfOut) -or !(Test-Path -LiteralPath $loaderOut)) {
    $wv2Ver='1.0.2903.40'
    $nupkg=Join-Path ([IO.Path]::GetTempPath()) "webview2-$wv2Ver.nupkg"
    $extract=Join-Path ([IO.Path]::GetTempPath()) "webview2-$wv2Ver-$([guid]::NewGuid().ToString('N').Substring(0,6))"
    Write-Host "[1/2] 正在下载 Microsoft.Web.WebView2 $wv2Ver ..."
    Invoke-WebRequest -UseBasicParsing -Uri "https://www.nuget.org/api/v2/package/Microsoft.Web.WebView2/$wv2Ver" -OutFile $nupkg
    try {
        [IO.Compression.ZipFile]::ExtractToDirectory($nupkg,$extract)
        Copy-Item (Join-Path $extract 'lib\net462\Microsoft.Web.WebView2.Core.dll') $coreOut -Force
        Copy-Item (Join-Path $extract 'lib\net462\Microsoft.Web.WebView2.Wpf.dll') $wpfOut -Force
        Copy-Item (Join-Path $extract 'runtimes\win-x64\native\WebView2Loader.dll') $loaderOut -Force
        Write-Host "[OK] WebView2 WPF 桥接组件已就绪：$wv2Dir"
    } finally {
        if (Test-Path -LiteralPath $nupkg) { Remove-Item -LiteralPath $nupkg -Force }
        if (Test-Path -LiteralPath $extract) { Remove-Item -LiteralPath $extract -Recurse -Force }
    }
} else {
    Write-Host "[OK] WebView2 桥接组件已存在，跳过下载。"
}

# 3. Download open-source PixiJS v6 and pixi-live2d-display (Cubism 4).
$downloads=@(
    @{ Name='pixi.min.js'; Url='https://cdn.jsdelivr.net/npm/pixi.js@6.5.10/dist/browser/pixi.min.js' },
    @{ Name='pixi-live2d-display-cubism4.min.js'; Url='https://cdn.jsdelivr.net/npm/pixi-live2d-display@0.4.0/dist/cubism4.min.js' }
)
foreach ($d in $downloads) {
    $target=Join-Path $vendorDir $d.Name
    if (!(Test-Path -LiteralPath $target)) {
        Write-Host "[2/2] 正在下载 $($d.Name) ..."
        Invoke-WebRequest -UseBasicParsing -Uri $d.Url -OutFile $target
        Write-Host "[OK] 已下载：$target"
    } else {
        Write-Host "[OK] $($d.Name) 已存在，跳过下载。"
    }
}

# 4. Copy bundled site Live2D Cubism core & persona models into gitignored runtime\live2d if available.
$siteL2d=Join-Path $root 'site\live2d'
$siteCubism=Join-Path $siteL2d 'vendor\live2dcubismcore.min.js'
$dstCubism=Join-Path $vendorDir 'live2dcubismcore.min.js'
if (!(Test-Path -LiteralPath $dstCubism) -and (Test-Path -LiteralPath $siteCubism)) {
    Copy-Item -LiteralPath $siteCubism -Destination $dstCubism -Force
    Write-Host "[OK] 已复用内置 Cubism Core：$dstCubism"
}
foreach ($personaDir in 'Claude','Kurisu','GptDragon','Moonlit') {
    $srcModel=Join-Path $siteL2d "model\$personaDir"
    $dstModel=Join-Path $modelDir $personaDir
    if (!(Test-Path -LiteralPath $dstModel) -and (Test-Path -LiteralPath $srcModel)) {
        Copy-Item -LiteralPath $srcModel -Destination $dstModel -Recurse -Force
        Write-Host "[OK] 已复用内置角色模型：$dstModel"
    }
}

Write-Host ''
if ((Test-Path -LiteralPath $dstCubism) -and (Get-ChildItem -LiteralPath $modelDir -Recurse -Filter '*.model3.json' -ErrorAction SilentlyContinue | Select-Object -First 1)) {
    Write-Host '[完成] Live2D 舞台与透明桌宠组件已全部就绪！重启 Project ECHO 即可使用。'
} else {
    Write-Host '================ 下一步（只需两步） ================'
    Write-Host "1. 从 Live2D 官方 Cubism SDK for Web 获取 live2dcubismcore.min.js，放入："
    Write-Host "   $vendorDir\live2dcubismcore.min.js"
    Write-Host "2. 将你的 Live2D 模型目录（含 *.model3.json 与贴图）放入："
    Write-Host "   $modelDir\"
    Write-Host '完成后重启 Project ECHO 即可自动启用 Live2D 舞台与透明桌宠模式。'
}
