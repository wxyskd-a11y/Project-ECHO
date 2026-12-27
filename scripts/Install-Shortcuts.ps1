# Generate the Project ECHO multi-resolution icon, compile zero-flash native WinExe launchers
# (pinnable to Windows 11 Start Menu & Taskbar), and create Desktop + Start Menu shortcuts.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName PresentationCore, PresentationFramework, WindowsBase

$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$runtimeDir=Join-Path $repo 'runtime'
[void][IO.Directory]::CreateDirectory($runtimeDir)
$icoPath=Join-Path $runtimeDir 'echo.ico'

function New-EchoEmblemBitmap([int]$Size) {
    $compact=($Size -le 48)
    $vis=[Windows.Media.DrawingVisual]::new()
    $dc=$vis.RenderOpen()
    $scale=$Size / 224.0
    $dc.PushTransform([Windows.Media.ScaleTransform]::new($scale,$scale))
    $conv=[Windows.Media.BrushConverter]::new()
    $bg=$conv.ConvertFromString('#18130F')
    $border=$conv.ConvertFromString('#9C744A')
    $dc.DrawRoundedRectangle($bg,[Windows.Media.Pen]::new($border,4.0),[Windows.Rect]::new(4,4,216,216),44,44)

    $ring=$conv.ConvertFromString('#AB906343')
    $core=$conv.ConvertFromString('#FF934E')
    $palette=if($compact) { '#F9A767','#F4A662','#EC904E' } else { '#E69F63','#F4AF71','#C98348' }
    $inks=@($palette | ForEach-Object {$conv.ConvertFromString($_)})
    $rotate=[Windows.Media.RotateTransform]::new(30,112,112)
    $dc.PushTransform([Windows.Media.RotateTransform]::new(24,112,112))
    for ($i=0; $i -lt 12; $i++) {
        $long=($i % 2 -eq 0)
        $rows=if($compact){if($long){7}else{5}}else{if($long){15}else{12}}
        $pitch=if($compact){9.6}else{4.3}
        for ($row=0; $row -lt $rows; $row++) {
            $dist=if($compact){20+$pitch*$row}else{15+$pitch*$row}
            $half=if($compact){if($row -lt 2 -or ($long -and $i % 6 -eq 0)){0}else{0.5}}elseif($long -and $i % 6 -eq 0){1}elseif($row -le 2 -or $row -eq $rows-1){1}elseif($row -le 6){1.5}else{2}
            for ($col=-$half; $col -le $half; $col++) {
                $x=112+$dist
                $y=112+$col*$pitch
                $ink=$inks[($row+$i+[int]($col+2)) % 3]
                $dc.DrawEllipse($ink,$null,[Windows.Point]::new($x,$y),$pitch*0.4,$pitch*0.36)
            }
        }
        $dc.DrawEllipse($core,$null,[Windows.Point]::new(118,112),7.5,1.6)
        $dc.PushTransform($rotate)
    }
    for ($i=0; $i -lt 13; $i++) { $dc.Pop() }
    $count=if($compact){40}else{96}
    $r=if($compact){2.4}else{1.35}
    for ($i=0; $i -lt $count; $i++) {
        if ($i % ($count / 4) -lt 2) { continue }
        $a=$i * 2 * [Math]::PI / $count
        $dc.DrawEllipse($ring,$null,[Windows.Point]::new((112+92*[Math]::Cos($a)),(112+92*[Math]::Sin($a))),$r,$r)
    }
    $dc.Pop()
    $dc.Close()

    $bmp=[Windows.Media.Imaging.RenderTargetBitmap]::new($Size,$Size,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $bmp.Render($vis)
    return $bmp
}

function ConvertTo-EchoIconEntry([int]$Size) {
    $bmp=New-EchoEmblemBitmap $Size
    if ($Size -ge 256) {
        $enc=[Windows.Media.Imaging.PngBitmapEncoder]::new()
        $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
        $ms=[IO.MemoryStream]::new()
        $enc.Save($ms)
        $png=$ms.ToArray()
        $ms.Dispose()
        return @{ Size=$Size; Data=$png }
    }
    $bgra=[Windows.Media.Imaging.FormatConvertedBitmap]::new($bmp,[Windows.Media.PixelFormats]::Bgra32,$null,0)
    $stride=$Size * 4
    $pixels=New-Object byte[] ($stride * $Size)
    $bgra.CopyPixels($pixels,$stride,0)
    $maskStride=[int]([math]::Ceiling($Size / 32.0) * 4)
    $mask=New-Object byte[] ($maskStride * $Size)

    $ms=[IO.MemoryStream]::new()
    $bw=[IO.BinaryWriter]::new($ms)
    $bw.Write([uint32]40)
    $bw.Write([int32]$Size)
    $bw.Write([int32]($Size * 2))
    $bw.Write([uint16]1)
    $bw.Write([uint16]32)
    $bw.Write([uint32]0)
    $bw.Write([uint32]($pixels.Length + $mask.Length))
    $bw.Write([int32]0); $bw.Write([int32]0)
    $bw.Write([uint32]0); $bw.Write([uint32]0)
    for ($y=$Size - 1; $y -ge 0; $y--) {
        $bw.Write($pixels, $y * $stride, $stride)
    }
    for ($y=$Size - 1; $y -ge 0; $y--) {
        for ($x=0; $x -lt $Size; $x++) {
            if ($pixels[$y * $stride + $x * 4 + 3] -lt 16) {
                $byteIdx=($Size - 1 - $y) * $maskStride + [int][math]::Floor($x / 8)
                $bit=7 - ($x % 8)
                $mask[$byteIdx]=$mask[$byteIdx] -bor (1 -shl $bit)
            }
        }
    }
    $bw.Write($mask)
    $bw.Flush()
    $dib=$ms.ToArray()
    $bw.Dispose(); $ms.Dispose()
    return @{ Size=$Size; Data=$dib }
}

# 1. Build multi-resolution icon (DIB for 16..64 + PNG for 256).
$images=@(16,32,48,64,256 | ForEach-Object { ConvertTo-EchoIconEntry $_ })
$fs=[IO.FileStream]::new($icoPath,[IO.FileMode]::Create,[IO.FileAccess]::Write)
$bw=[IO.BinaryWriter]::new($fs)
try {
    $bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$images.Count)
    $offset=6 + 16 * $images.Count
    foreach ($img in $images) {
        $dim=if ($img.Size -ge 256) { [byte]0 } else { [byte]$img.Size }
        $bw.Write($dim); $bw.Write($dim); $bw.Write([byte]0); $bw.Write([byte]0)
        $bw.Write([uint16]1); $bw.Write([uint16]32)
        $bw.Write([uint32]$img.Data.Length); $bw.Write([uint32]$offset)
        $offset+=$img.Data.Length
    }
    foreach ($img in $images) { [byte[]]$data=$img.Data; $bw.Write($data) }
} finally { $bw.Dispose(); $fs.Dispose() }

# 2. Compile tiny native WinExe launchers so Windows 11 allows Pin to Start Menu & Pin to Taskbar
#    without any black CMD/PowerShell console window flash.
$csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (!(Test-Path -LiteralPath $csc)) { $csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (!(Test-Path -LiteralPath $csc)) { throw '未找到 .NET Framework csc.exe 编译器。' }

function Build-EchoLauncherExe([string]$OutExe,[bool]$PetMode,[string]$AppTitle) {
    $csPath=Join-Path ([IO.Path]::GetTempPath()) "echo-launcher-$([guid]::NewGuid().ToString('N')).cs"
    $petFlag=if ($PetMode) { ' -PetMode' } else { '' }
    $src=@"
using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows.Forms;

static class EchoLauncher {
    [STAThread]
    static void Main(string[] args) {
        try {
            string exeDir = Path.GetDirectoryName(typeof(EchoLauncher).Assembly.Location);
            string repoDir = Path.GetFullPath(Path.Combine(exeDir, ".."));
            string desktopPs1 = Path.Combine(repoDir, "src", "Echo.Desktop", "Desktop.ps1");
            if (!File.Exists(desktopPs1)) {
                MessageBox.Show("未找到 Project ECHO 启动脚本：\n" + desktopPs1, "$AppTitle", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            string extra = "$petFlag";
            foreach (string a in args) {
                if (string.Equals(a, "-pet", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(a, "-petmode", StringComparison.OrdinalIgnoreCase)) {
                    extra = " -PetMode";
                }
            }
            string psExe = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(psExe)) psExe = "powershell.exe";
            var psi = new ProcessStartInfo {
                FileName = psExe,
                Arguments = "-NoLogo -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + desktopPs1 + "\"" + extra,
                WorkingDirectory = repoDir,
                UseShellExecute = false,
                CreateNoWindow = true
            };
            var proc = Process.Start(psi);
            if (proc == null) return;
            // Monitor briefly for early startup failure; once running, exit launcher cleanly without holding pipes.
            if (proc.WaitForExit(4000) && proc.ExitCode != 0) {
                MessageBox.Show("启动异常退出（代码 " + proc.ExitCode + "）。可运行 start-pet.cmd 查看详细输出。", "$AppTitle 启动失败", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        } catch (Exception ex) {
            MessageBox.Show(ex.Message, "$AppTitle 启动失败", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }
}
"@
    try {
        [IO.File]::WriteAllText($csPath,$src,[Text.UTF8Encoding]::new($false))
        $out=& $csc /nologo /optimize+ /target:winexe "/win32icon:$icoPath" /r:System.Windows.Forms.dll "/out:$OutExe" $csPath 2>&1
        if ($LASTEXITCODE -ne 0) { throw "编译启动器失败：$($out -join "`n")" }
    } finally {
        if (Test-Path -LiteralPath $csPath) { Remove-Item -LiteralPath $csPath -Force -ErrorAction SilentlyContinue }
    }
}

$mainExe=Join-Path $runtimeDir 'ProjectECHO.exe'
$petExe=Join-Path $runtimeDir 'ProjectECHO-Pet.exe'
Build-EchoLauncherExe $mainExe $false 'Project ECHO'
Build-EchoLauncherExe $petExe $true 'Project ECHO 桌宠'
Write-Host "[OK] 已编译原生无框启动器：$mainExe"
Write-Host "[OK] 已编译原生桌宠启动器：$petExe"

# 3. Create shortcuts on BOTH Desktop and Start Menu Programs (fully pinnable to Windows 11 Start Menu & Taskbar!).
$desktop=[Environment]::GetFolderPath('Desktop')
$startMenuDir=Join-Path ([Environment]::GetFolderPath('Programs')) 'Project ECHO'
[void][IO.Directory]::CreateDirectory($startMenuDir)
$wsh=New-Object -ComObject WScript.Shell

$specs=@(
    @{ Name='Project ECHO.lnk'; Target=$mainExe; Desc='启动 Project ECHO（暮色电台 · 双角色日语语音与 Live2D）' },
    @{ Name='Project ECHO 桌宠.lnk'; Target=$petExe; Desc='直接以透明 Live2D 桌宠模式启动 Project ECHO' }
)
foreach ($folder in $desktop,$startMenuDir) {
    foreach ($spec in $specs) {
        $lnkPath=Join-Path $folder $spec.Name
        $sc=$wsh.CreateShortcut($lnkPath)
        $sc.TargetPath=$spec.Target
        $sc.Arguments=''
        $sc.WorkingDirectory=$repo
        $sc.IconLocation="$($spec.Target),0"
        $sc.Description=$spec.Desc
        $sc.Save()
        Write-Host "[OK] 已创建快捷方式：$lnkPath"
    }
}
