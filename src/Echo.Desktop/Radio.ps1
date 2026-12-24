# F8 opens a session-only radio. Nothing is sampled when closed or paused.
function Get-EchoBand([bool]$Active,[string]$App,[string]$Last,[int]$Count) {
    if (!$Active -or $App -notin @('steam','steamwebhelper','YuanShen','GenshinImpact')) {
        return @{Band='clear';Count=0}
    }
    $band=if ($App -in @('steam','steamwebhelper')) {'Steam'} else {'原神'}
    if ($Last -ne $band) { $Count=0 }
    return @{Band=$band;Count=[Math]::Min(3,($Count+1))}
}

function Get-EchoFrontApp {
    if (!('EchoRadioNative' -as [type])) {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class EchoRadioNative {
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint id);
    public static int Foreground() {
        uint id;
        return GetWindowThreadProcessId(GetForegroundWindow(), out id)==0 ? 0 : (int)id;
    }
}
'@
    }
    $ownerId=[EchoRadioNative]::Foreground()
    if ($ownerId -le 0 -or $ownerId -eq $PID) { return '' }
    try {
        $proc=[Diagnostics.Process]::GetProcessById($ownerId)
        try { return $proc.ProcessName } finally { $proc.Dispose() }
    } catch { return '' }
}

function New-EchoRadio {
    [xml]$layout=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
 Width="330" Height="122" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
 ShowActivated="False" ShowInTaskbar="False" Topmost="True" ResizeMode="NoResize"
 WindowStartupLocation="Manual" FontFamily="Microsoft YaHei UI" Foreground="#FFF4E1" Title="ECHO · 随身电台">
 <Border Background="#F5192532" BorderBrush="#51616E" BorderThickness="1" CornerRadius="18" Padding="14,10">
  <Grid>
   <Grid.RowDefinitions><RowDefinition Height="26"/><RowDefinition/><RowDefinition Height="28"/></Grid.RowDefinitions>
   <Grid Name="Grip" Background="Transparent" Cursor="SizeAll" Margin="0,0,30,0" ToolTip="拖动电台，靠近屏幕边缘自动吸附">
    <TextBlock Name="Dial" FontFamily="Consolas" FontSize="14" FontWeight="Bold" Foreground="#73E2CA" VerticalAlignment="Center">E C H O   /   98.6 FM</TextBlock>
   </Grid>
   <Button Name="Off" Content="×" HorizontalAlignment="Right" Width="25" Background="Transparent" BorderThickness="0" Foreground="#DDDFEA" FontSize="17" ToolTip="关闭并停止识别"/>
   <Grid Grid.Row="1">
    <Canvas Name="Bot" Width="54" Height="42" HorizontalAlignment="Left" Background="Transparent">
     <Path Stroke="#F9CA84" StrokeThickness="2" Data="M 26,12 L 36,3"/>
     <Ellipse Fill="#F9CA84" Canvas.Left="34" Width="6" Height="6"/>
     <Rectangle Canvas.Top="10" Width="51" Height="29" RadiusX="11" RadiusY="11" Fill="#344655"/>
     <TextBlock Name="Eyes" Canvas.Top="11" Width="51" TextAlignment="Center" FontFamily="Consolas" FontSize="19" FontWeight="Bold" Foreground="#73E2CA">o_o</TextBlock>
    </Canvas>
    <TextBlock Name="Line" Margin="64,0,0,0" VerticalAlignment="Center" TextWrapping="Wrap" FontSize="13"/>
   </Grid>
   <CheckBox Name="Watch" Grid.Row="2" VerticalAlignment="Center" Foreground="#CBD7DE" Content="专注时识别 Steam / 原神" ToolTip="只在本次开启期间检查前台进程名，不读标题、不截图、不记录"/>
   <Button Name="Demo" Grid.Row="2" HorizontalAlignment="Right" Width="66" Height="24" Background="#F9CA84" BorderThickness="0" Foreground="#162331" Content="试播"/>
  </Grid>
 </Border>
</Window>
'@
    $panel=[Windows.Markup.XamlReader]::Load([Xml.XmlNodeReader]::new($layout))
    $r=@{Panel=$panel;Band='clear';Count=0;DemoUntil=[datetime]::MinValue;Error=$false;Hover=$false}
    foreach ($key in 'Grip','Off','Demo','Watch','Eyes','Bot','Line','Dial') { $r[$key]=$panel.FindName($key) }
    return $r
}

function Place-EchoRadio($r,[bool]$ResetPosition) {
    $a=[Windows.SystemParameters]::WorkArea
    $right=$a.Right-$r.Panel.Width-8
    $bottom=$a.Bottom-$r.Panel.Height-8
    if ($ResetPosition -or $r.Panel.Left -ge $right-22) { $r.Panel.Left=$right }
    elseif ($r.Panel.Left -lt $a.Left+22) { $r.Panel.Left=$a.Left+8 }
    if ($ResetPosition -or $r.Panel.Top -ge $bottom-22) { $r.Panel.Top=$bottom }
    elseif ($r.Panel.Top -lt $a.Top+22) { $r.Panel.Top=$a.Top+8 }
}

function Step-EchoRadio([switch]$Sample) {
    $r=$echoRadio.Current
    if (!$r -or !$r.Panel.IsVisible) { return }
    $active=$state.Deadline -and $null -eq $ui.Paused -and (Get-Date) -lt $state.Deadline
    $demo=(Get-Date) -lt $r.DemoUntil
    $watch=$active -and $r.Watch.IsChecked -and !$demo
    if (!$watch -or $Sample) {
        $app=''
        if ($watch) {
            try { $app=Get-EchoFrontApp } catch {
                $r.Error=$true
                $r.Watch.IsChecked=$false
            }
        }
        $next=Get-EchoBand $watch $app $r.Band $r.Count
        $r.Band=$next.Band
        $r.Count=$next.Count
    }
    $noise=$demo -or $r.Count -ge 3
    $color=if ($noise) {'#FFAA80'} else {'#73E2CA'}
    $r.Dial.Foreground=$color
    $r.Eyes.Foreground=$color
    $r.Dial.Text=if ($demo) {'E C H O   /   TEST  ////'} elseif ($noise) {'E C H O   /   LOST  ////'} else {'E C H O   /   98.6 FM'}
    $r.Eyes.Text=if ($r.Hover) {'^_^'} elseif ($noise) {'>_<' } else {'o_o'}
    $r.Line.Text=if ($demo) {'试播 · Steam 也算工作软件？'} elseif ($r.Error) {'识别不可用，已关闭。仍可试播。'} elseif ($noise) {
        if ($r.Band -eq 'Steam') {'串台了。Steam 也算工作软件？'} else {'原神频道？这道题在提瓦特做？'}
    } elseif (!$r.Watch.IsChecked) {'识别已关。点试播看看效果。'} elseif (!$active) {'等待专注 · 当前不读取应用'} else {'信号清晰。专心做你的事吧。'}
}

function Switch-EchoRadio {
    if ($echoRadio.Current) { $echoRadio.Current.Panel.Close(); return }
    $r=New-EchoRadio
    $echoRadio.Current=$r
    $r.Panel.Add_Closed({ $echoRadio.Current=$null })
    $r.Off.Add_Click({ $echoRadio.Current.Panel.Close() })
    $r.Grip.Add_MouseLeftButtonDown({
        $currentRadio=$echoRadio.Current
        $currentRadio.Panel.DragMove()
        Place-EchoRadio $currentRadio $false
    })
    $r.Bot.Add_MouseEnter({ $echoRadio.Current.Hover=$true; Step-EchoRadio })
    $r.Bot.Add_MouseLeave({ if ($echoRadio.Current) { $echoRadio.Current.Hover=$false; Step-EchoRadio } })
    $r.Demo.Add_Click({ $echoRadio.Current.DemoUntil=(Get-Date).AddSeconds(4); Step-EchoRadio })
    $r.Watch.Add_Click({ $echoRadio.Current.Error=$false; $echoRadio.Current.DemoUntil=[datetime]::MinValue; Step-EchoRadio })
    Place-EchoRadio $r $true
    $r.Panel.Show()
    Step-EchoRadio
}
