# Transparent Desktop Pet mode: DirectComposition Live2D overlay with WPF transparent portrait fallback,
# per-pixel alpha click-through, floating speech bubble, quick chat, global gaze, and system tray.
Add-Type -AssemblyName System.Drawing
if (!('Echo.DesktopPetNative' -as [type])) {
    Add-Type -Path (Join-Path $PSScriptRoot 'DesktopPetHost.cs') -ReferencedAssemblies System.Drawing.dll
}

$pet=@{
    Path=Join-Path $env:LOCALAPPDATA 'EchoDesktop\pet.json'
    Config=$null
    Active=$false
    Renderer=''          # 'live2d' or 'portrait'
    DirectComp=$null
    Live2DReady=$false
    Live2DLoadingUrl=''
    Live2DLastJson=''
    Live2DUserData=''
    PortraitWin=$null
    PortraitImg=$null
    PortraitScaleTx=$null
    PortraitMoveTx=$null
    PortraitDrag=$null
    BubbleWin=$null
    BubbleParts=@{}
    BubbleUntil=[datetime]::MinValue
    QuickChatOpen=$false
    MaskBytes=$null
    MaskW=48
    MaskH=64
    PngMasks=@{}
    ClickThroughActive=$false
    LastGazeKey=''
    LastBubbleText=''
    Menu=$null
    MenuOpen=$false
    Tray=$null
    TrayIcon=$null
    FastTimer=$null
    ReturnToLounge=$true
    Disposed=$false
    Bounds=@{ Left=0.0; Top=0.0; Width=300; Height=400 }
}
$pet.Config=if ($TestUI) { New-EchoPetConfig } else { Read-EchoPetConfig $pet.Path }

function Save-EchoPetSettings {
    if ($TestUI) { return }
    try { Write-EchoPetConfig $pet.Path $pet.Config } catch {}
}

function Get-EchoPetWorkArea {
    $wa=[Windows.SystemParameters]::WorkArea
    # If Windows reports full screen height (e.g. taskbar overlap in some Win11 configs), keep feet cleanly clear of a 48 DIP taskbar.
    $scrH=[Windows.SystemParameters]::PrimaryScreenHeight
    $bottom=$wa.Bottom
    if ($scrH -gt 200 -and [math]::Abs($scrH - $wa.Bottom) -lt 4) { $bottom=$scrH - 48.0 }
    return [pscustomobject]@{ Left=$wa.Left; Top=$wa.Top; Right=$wa.Right; Bottom=$bottom }
}

function Get-EchoPetDpiScale {
    $hwnd=[IntPtr]::Zero
    if ($pet.DirectComp -and $pet.DirectComp.Handle -ne [IntPtr]::Zero) {
        $hwnd=$pet.DirectComp.Handle
    } elseif ($pet.PortraitWin) {
        try { $hwnd=([Windows.Interop.WindowInteropHelper]::new($pet.PortraitWin)).Handle } catch {}
    } else {
        try { $hwnd=([Windows.Interop.WindowInteropHelper]::new($window)).Handle } catch {}
    }
    return [Echo.DesktopPetNative]::GetDpiScale($hwnd)
}

function Get-EchoPetActiveHandle {
    if ($pet.Renderer -eq 'live2d' -and $pet.DirectComp) { return $pet.DirectComp.Handle }
    if ($pet.PortraitWin) {
        try { return ([Windows.Interop.WindowInteropHelper]::new($pet.PortraitWin)).Handle } catch {}
    }
    return [IntPtr]::Zero
}

function Get-EchoPetPngMask([string]$PersonaId,[string]$ImagePath) {
    if (!$PersonaId -or !$ImagePath -or !(Test-Path -LiteralPath $ImagePath)) { return $null }
    if (!$pet.PngMasks.ContainsKey($PersonaId)) {
        try {
            $pet.PngMasks[$PersonaId]=[Echo.DesktopPetNative]::BuildPngAlphaMask($ImagePath,48,64)
        } catch { $pet.PngMasks[$PersonaId]=$null }
    }
    return $pet.PngMasks[$PersonaId]
}

function Get-EchoPetStageConfig {
    $cfg=Get-StageConfig
    $f=$pet.Config.Framing
    $full=($f -eq 'full')
    $med=($f -eq 'medium')
    if ($cfg -is [Collections.IDictionary]) {
        $copy=@{}
        foreach ($k in $cfg.Keys) { $copy[$k]=$cfg[$k] }
        $copy['Full']=$full
        $copy['Medium']=$med
        return $copy
    }
    return $cfg
}

function Initialize-EchoPetBubble {
    if ($pet.BubbleWin) { return }
    $xaml=@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ResizeMode="NoResize"
        Width="312" SizeToContent="Height" FontFamily="Microsoft YaHei UI"
        UseLayoutRounding="True" TextOptions.TextFormattingMode="Ideal">
 <Border Name="PetBubbleCard" Margin="6,6,6,8" CornerRadius="12" Background="#EB1B1612" BorderBrush="#9C744A" BorderThickness="1" Padding="12,9">
  <Border.Effect><DropShadowEffect Color="#000000" BlurRadius="14" ShadowDepth="3" Opacity="0.55"/></Border.Effect>
  <StackPanel>
   <Grid Margin="0,0,0,4">
    <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
     <TextBlock Name="PetBubbleSpeaker" Text="✦ Claude" Foreground="#E9A466" FontSize="12.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
     <Border Name="PetBubbleFocusPill" Visibility="Collapsed" Background="#4A331C" CornerRadius="6" Padding="6,1" Margin="8,0,0,0" VerticalAlignment="Center">
      <TextBlock Name="PetBubbleFocusText" Text="专注 25:00" Foreground="#FFD8A8" FontFamily="Consolas" FontSize="11"/>
     </Border>
    </StackPanel>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
     <Button Name="PetBubbleStopVoice" Visibility="Collapsed" Content="■" ToolTip="停止朗读" Foreground="#FF9B73" Background="Transparent" BorderThickness="0" Padding="5,1" FontSize="11" Cursor="Hand"/>
     <Button Name="PetBubbleChatToggle" Content="聊" ToolTip="打开或收起快捷对话" Foreground="#DFC9B1" Background="Transparent" BorderThickness="0" Padding="6,1" FontSize="11.5" Cursor="Hand"/>
     <Button Name="PetBubbleClose" Content="×" ToolTip="收起气泡" Foreground="#9B8976" Background="Transparent" BorderThickness="0" Padding="5,0" FontSize="14" Cursor="Hand"/>
    </StackPanel>
   </Grid>
   <TextBlock Name="PetBubbleText" TextWrapping="Wrap" Foreground="#F9E9D4" FontSize="13.5" LineHeight="20" MaxHeight="110" Cursor="Hand" ToolTip="点击朗读或停止"/>
   <TextBlock Name="PetBubbleZh" Visibility="Collapsed" TextWrapping="Wrap" Foreground="#C8B197" FontSize="11.5" LineHeight="16.5" Margin="0,4,0,0" MaxHeight="88" Cursor="Hand" ToolTip="中文翻译 · 点击朗读日语"/>
   <Border Name="PetQuickChatRow" Visibility="Collapsed" Margin="0,8,0,0" Background="#FF14100D" BorderBrush="#644A34" BorderThickness="1" CornerRadius="8" Padding="6,4">
    <Grid>
     <Grid.ColumnDefinitions>
      <ColumnDefinition Width="*"/>
      <ColumnDefinition Width="Auto"/>
     </Grid.ColumnDefinitions>
     <Grid>
      <TextBlock Name="PetQuickHint" Text="说点什么… (Enter 发送)" Foreground="#8E7B68" FontSize="12" VerticalAlignment="Center" Margin="4,0,0,0" IsHitTestVisible="False"/>
      <TextBox Name="PetQuickInput" Background="Transparent" BorderThickness="0" Foreground="#F9E9D4" CaretBrush="#E9A466" FontSize="12.5" MaxLength="4000" VerticalContentAlignment="Center" Padding="3,2"/>
     </Grid>
     <Button Grid.Column="1" Name="PetQuickSend" Content="发送" Background="#E9A466" Foreground="#1B140E" BorderThickness="0" Padding="9,3" Margin="6,0,0,0" FontSize="11.5" FontWeight="SemiBold" Cursor="Hand"/>
    </Grid>
   </Border>
  </StackPanel>
 </Border>
</Window>
'@
    $bw=[Windows.Markup.XamlReader]::Parse($xaml)
    $pet.BubbleWin=$bw
    foreach ($n in 'PetBubbleCard','PetBubbleSpeaker','PetBubbleFocusPill','PetBubbleFocusText','PetBubbleStopVoice','PetBubbleChatToggle','PetBubbleClose','PetBubbleText','PetBubbleZh','PetQuickChatRow','PetQuickHint','PetQuickInput','PetQuickSend') {
        $pet.BubbleParts[$n]=$bw.FindName($n)
    }
    $pet.BubbleParts['PetBubbleStopVoice'].Add_Click({
        if (Get-Command Interrupt-EchoVoice -ErrorAction SilentlyContinue) { Interrupt-EchoVoice }
        Sync-EchoPetBubble
    })
    $pet.BubbleParts['PetBubbleChatToggle'].Add_Click({
        Toggle-EchoPetQuickChat
    })
    $pet.BubbleParts['PetBubbleClose'].Add_Click({
        $pet.QuickChatOpen=$false
        $pet.BubbleParts['PetQuickChatRow'].Visibility='Collapsed'
        $pet.BubbleUntil=[datetime]::MinValue
        $pet.BubbleWin.Hide()
    })
    $replayAction={
        $txt=$pet.BubbleParts['PetBubbleText'].Text
        if ($txt -and (Get-Command Invoke-EchoTurnSpeech -ErrorAction SilentlyContinue)) {
            Invoke-EchoTurnSpeech $txt $state.Persona.id
            Sync-EchoPetBubble
        }
    }
    $pet.BubbleParts['PetBubbleText'].Add_MouseLeftButtonUp($replayAction)
    $pet.BubbleParts['PetBubbleZh'].Add_MouseLeftButtonUp($replayAction)
    $pet.BubbleParts['PetQuickInput'].Add_TextChanged({
        $pet.BubbleParts['PetQuickHint'].Visibility=if ($pet.BubbleParts['PetQuickInput'].Text) {'Collapsed'} else {'Visible'}
    })
    $pet.BubbleParts['PetQuickInput'].Add_PreviewKeyDown({
        if ($_.Key -eq 'Return' -and [Windows.Input.Keyboard]::Modifiers -eq 'None') {
            $_.Handled=$true
            Send-EchoPetQuickChat
        } elseif ($_.Key -eq 'Escape') {
            $_.Handled=$true
            Toggle-EchoPetQuickChat -Open:$false
        }
    })
    $pet.BubbleParts['PetQuickSend'].Add_Click({ Send-EchoPetQuickChat })
    $bw.Add_SizeChanged({ Position-EchoPetBubble })
}

function Send-EchoPetQuickChat {
    if (!$pet.BubbleWin) { return }
    $box=$pet.BubbleParts['PetQuickInput']
    $text=$box.Text.Trim()
    if (!$text) { return }
    $box.Clear()
    Submit-Message $text
    if ($pet.Active) {
        Show-EchoPetBubble $state.Text 9
    }
}

function Toggle-EchoPetQuickChat {
    param([Nullable[bool]]$Open=$null)
    if (!$pet.Active) { return }
    Initialize-EchoPetBubble
    $next=if ($null -ne $Open) { [bool]$Open } else { !$pet.QuickChatOpen }
    $pet.QuickChatOpen=$next
    $pet.BubbleParts['PetQuickChatRow'].Visibility=if ($next) {'Visible'} else {'Collapsed'}
    $pet.BubbleParts['PetQuickHint'].Text="给 $($state.Persona.name) 发消息… (Enter 发送)"
    if ($next) {
        $text=if ($state.Text) { $state.Text } else { $state.Persona.welcome }
        Show-EchoPetBubble $text 30 -Force
        if (!$TestUI) {
            try { [void]$pet.BubbleWin.Activate() } catch {}
        }
        [void]$pet.BubbleParts['PetQuickInput'].Focus()
    } else {
        $pet.BubbleUntil=(Get-Date).AddSeconds(4)
    }
    Position-EchoPetBubble
}

function Position-EchoPetBubble {
    if (!$pet.BubbleWin -or !$pet.BubbleWin.IsVisible) { return }
    $wa=Get-EchoPetWorkArea
    $bw=if ($pet.BubbleWin.ActualWidth -gt 40) { $pet.BubbleWin.ActualWidth } else { 312.0 }
    $bh=if ($pet.BubbleWin.ActualHeight -gt 30) { $pet.BubbleWin.ActualHeight } else { 96.0 }
    $pos=Resolve-EchoPetBubblePosition $pet.Bounds.Left $pet.Bounds.Top $pet.Bounds.Width $pet.Bounds.Height $bw $bh $wa
    if ($TestUI) {
        $pet.BubbleWin.Left=-5000
        $pet.BubbleWin.Top=$pos.Top
    } else {
        $pet.BubbleWin.Left=$pos.Left
        $pet.BubbleWin.Top=$pos.Top
    }
}

function Sync-EchoPetBubble {
    if (!$pet.Active -or !$pet.BubbleWin) { return }
    $pet.BubbleParts['PetBubbleSpeaker'].Text="✦ $($state.Persona.name)"
    $pet.BubbleParts['PetQuickHint'].Text="给 $($state.Persona.name) 发消息… (Enter 发送)"
    $speaking=(Get-Command Test-EchoVoiceSpeaking -ErrorAction SilentlyContinue) -and ((Test-EchoVoiceSpeaking) -or $voice.Session.Synthesizing)
    $pet.BubbleParts['PetBubbleStopVoice'].Visibility=if ($speaking) {'Visible'} else {'Collapsed'}
    if ($state.Deadline) {
        $left=if ($null -ne $ui.Paused) { $ui.Paused } else { ($state.Deadline - (Get-Date)).TotalSeconds }
        $s=[math]::Max(0.0,[math]::Ceiling($left))
        $tag=if ($null -ne $ui.Paused) {'暂停'} else {'专注'}
        $pet.BubbleParts['PetBubbleFocusText'].Text=('{0} {1:00}:{2:00}' -f $tag,[math]::Floor($s/60),($s%60))
        $pet.BubbleParts['PetBubbleFocusPill'].Visibility='Visible'
    } else {
        $pet.BubbleParts['PetBubbleFocusPill'].Visibility='Collapsed'
    }
    if ($speaking) {
        $pet.BubbleUntil=(Get-Date).AddSeconds(6)
    }
}

function Show-EchoPetBubble([string]$Text='',[int]$HoldSeconds=7,[switch]$Force) {
    if (!$pet.Active) { return }
    if (!$Force -and !$pet.Config.ShowBubble -and !$pet.QuickChatOpen) { return }
    Initialize-EchoPetBubble
    $rawText=if ($Text) { $Text } elseif ($pet.LastBubbleText) { $pet.LastBubbleText } elseif ($state.Text) { $state.Text } else { $state.Persona.welcome }
    $pet.LastBubbleText=$rawText
    $sub=Resolve-EchoSubtitle $rawText
    $pet.BubbleParts['PetBubbleText'].Text=$sub.Main
    if ($pet.BubbleParts.ContainsKey('PetBubbleZh')) {
        $pet.BubbleParts['PetBubbleZh'].Text=$sub.Zh
        $pet.BubbleParts['PetBubbleZh'].Visibility=if ($sub.Zh) {'Visible'} else {'Collapsed'}
    }
    Sync-EchoPetBubble
    $pet.BubbleUntil=(Get-Date).AddSeconds($HoldSeconds)
    if (!$pet.BubbleWin.IsVisible) {
        if ($TestUI) { $pet.BubbleWin.Left=-5000 }
        $pet.BubbleWin.Show()
        $pet.BubbleWin.UpdateLayout()
    }
    Position-EchoPetBubble
}

function Build-EchoPetContextMenu {
    $cm=[Windows.Controls.ContextMenu]::new()
    $cm.Add_Opened({ $pet.MenuOpen=$true })
    $cm.Add_Closed({ $pet.MenuOpen=$false })
    $addItem={
        param([string]$Header,[scriptblock]$Action,[switch]$Checkable,[bool]$Checked=$false)
        $mi=[Windows.Controls.MenuItem]::new()
        $mi.Header=$Header
        if ($Checkable) { $mi.IsCheckable=$true; $mi.IsChecked=$Checked }
        if ($Action) { $mi.Add_Click($Action) }
        [void]$cm.Items.Add($mi)
        return $mi
    }
    $addSep={ [void]$cm.Items.Add([Windows.Controls.Separator]::new()) }

    $null=& $addItem '快捷对话…' { Toggle-EchoPetQuickChat -Open:$true }
    if ($state.Personas.Count -gt 1) {
        $nextIdx=([array]::IndexOf($state.Personas,$state.Persona)+1) % $state.Personas.Count
        $nextName=$state.Personas[$nextIdx].name
        $null=& $addItem "切换角色 → $nextName" { Submit-Message '切换角色' }
    }
    & $addSep

    if (!$state.Deadline) {
        $null=& $addItem "开始 $($ui.Minutes) 分钟专注" { Submit-Message "专注 $($ui.Minutes)" }
    } else {
        $pauseLabel=if ($null -ne $ui.Paused) {'恢复专注计时'} else {'暂停专注计时'}
        $null=& $addItem $pauseLabel { Toggle-FocusPause; Show-EchoPetBubble $state.Text 5 }
        $null=& $addItem '结束专注计时' { Submit-Message '取消' }
    }

    if ($pet.Renderer -eq 'live2d' -and $pet.Live2DReady) {
        $poseMenu=[Windows.Controls.MenuItem]::new()
        $poseMenu.Header="$($state.Persona.name) · 姿态与动作"
        foreach ($pair in @(@('全身（站立桌面）','full'),@('中景','medium'),@('近景','close'))) {
            $fi=[Windows.Controls.MenuItem]::new()
            $fi.Header=$pair[0]
            $fi.IsCheckable=$true
            $fi.IsChecked=($pet.Config.Framing -eq $pair[1])
            $fi.Tag=$pair[1]
            $fi.Add_Click({
                $pet.Config.Framing=[string]$this.Tag
                Save-EchoPetSettings
                Sync-EchoPetLive2DFraming
            })
            [void]$poseMenu.Items.Add($fi)
        }
        if ($live2d.CubismClaude -and $live2d.FoldedUrl) {
            [void]$poseMenu.Items.Add([Windows.Controls.Separator]::new())
            foreach ($pair in @(
                @($(if ($state.Persona.id -eq 'kurisu') {'站姿：抱胸'} else {'站姿：双手交叠'}),$live2d.FoldedUrl),
                @('站姿：自然垂手',$live2d.OriginalUrl)
            )) {
                $si=[Windows.Controls.MenuItem]::new()
                $si.Header=$pair[0]
                $si.IsCheckable=$true
                $si.IsChecked=($live2d.ClaudeUrl -eq $pair[1])
                $si.Tag=$pair[1]
                $si.Add_Click({
                    $live2d.ClaudeUrl=[string]$this.Tag
                    $live2d.PreferFolded=($live2d.ClaudeUrl -eq $live2d.FoldedUrl)
                    Sync-EchoPetPersonaModel -Force
                })
                [void]$poseMenu.Items.Add($si)
            }
        }
        [void]$poseMenu.Items.Add([Windows.Controls.Separator]::new())
        foreach ($g in @(@('摸头回应','pet'),@('开心轻晃','joy'),@('眨单眼','wink'),@('歪头','tilt'),@('欠身致意','curtsy'))) {
            $gi=[Windows.Controls.MenuItem]::new()
            $gi.Header="动作：$($g[0])"
            $gi.Tag=$g[1]
            $gi.Add_Click({
                if ($pet.DirectComp -and $pet.Live2DReady) {
                    $pet.DirectComp.ExecuteScript("window.echoStage && window.echoStage.play('$($this.Tag)', true);")
                }
            })
            [void]$poseMenu.Items.Add($gi)
        }
        [void]$cm.Items.Add($poseMenu)
    }

    & $addSep
    $autoOn=(Get-Variable -Name voice -ErrorAction SilentlyContinue) -and $voice.Session.Config.TtsEnabled -and $voice.Session.Config.AutoSpeak
    $null=& $addItem '自动朗读日语语音' {
        $cfg=$voice.Session.Config
        $next=!($cfg.TtsEnabled -and $cfg.AutoSpeak)
        $cfg.TtsEnabled=$cfg.AutoSpeak=$next
        if (!$next) { Interrupt-EchoVoice }
        Save-EchoVoiceSettings
        Render-EchoVoiceShelf
        Sync-EchoPetBubble
    } -Checkable -Checked:$autoOn
    if ((Get-Command Test-EchoVoiceSpeaking -ErrorAction SilentlyContinue) -and ((Test-EchoVoiceSpeaking) -or $voice.Session.Synthesizing)) {
        $null=& $addItem '停止朗读' { Interrupt-EchoVoice; Sync-EchoPetBubble }
    }

    $sizeMenu=[Windows.Controls.MenuItem]::new()
    $sizeMenu.Header='桌宠尺寸与位置'
    foreach ($sz in @(@('小号 (240×320)',240,320),@('标准 (300×400)',300,400),@('大号 (380×500)',380,500))) {
        $si=[Windows.Controls.MenuItem]::new()
        $si.Header=$sz[0]
        $si.IsCheckable=$true
        $si.IsChecked=([math]::Abs($pet.Config.Width - $sz[1]) -le 12)
        $si.Tag=@($sz[1],$sz[2])
        $si.Add_Click({ Set-EchoPetSize ([int]$this.Tag[0]) ([int]$this.Tag[1]) })
        [void]$sizeMenu.Items.Add($si)
    }
    [void]$sizeMenu.Items.Add([Windows.Controls.Separator]::new())
    $reset=[Windows.Controls.MenuItem]::new()
    $reset.Header='重置到桌面右下角'
    $reset.Add_Click({ Reset-EchoPetPosition })
    [void]$sizeMenu.Items.Add($reset)
    [void]$cm.Items.Add($sizeMenu)

    $null=& $addItem '锁定穿透（可在系统托盘解除）' {
        Set-EchoPetLocked (!$pet.Config.Locked)
    } -Checkable -Checked:$pet.Config.Locked

    & $addSep
    $null=& $addItem '返回暮色电台' { Set-EchoPetMode $false }
    $null=& $addItem '退出 Project ECHO' {
        Set-EchoPetMode $false -Silent
        $window.Close()
    }
    $pet.Menu=$cm
    return $cm
}

function Open-EchoPetContextMenu {
    $cm=Build-EchoPetContextMenu
    $cm.Placement='MousePoint'
    $cm.IsOpen=$true
}

function Initialize-EchoPetTray {
    if ($TestUI -or $pet.Tray) { return }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $ni=[Windows.Forms.NotifyIcon]::new()
        $ni.Text="Project ECHO · $($state.Persona.name)（桌宠模式）"
        # Render a crisp 32x32 golden ECHO emblem icon in memory.
        $bmp=[Drawing.Bitmap]::new(32,32)
        $g=[Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode=[Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.Clear([Drawing.Color]::FromArgb(255,24,19,15))
        $pen=[Drawing.Pen]::new([Drawing.Color]::FromArgb(255,233,164,102),2.5)
        $g.DrawEllipse($pen,3,3,26,26)
        $brush=[Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(255,233,164,102))
        $pts=[Drawing.PointF[]]@(
            [Drawing.PointF]::new(16,7),[Drawing.PointF]::new(18.5,13.5),[Drawing.PointF]::new(25,16),
            [Drawing.PointF]::new(18.5,18.5),[Drawing.PointF]::new(16,25),[Drawing.PointF]::new(13.5,18.5),
            [Drawing.PointF]::new(7,16),[Drawing.PointF]::new(13.5,13.5)
        )
        $g.FillPolygon($brush,$pts)
        $pen.Dispose(); $brush.Dispose(); $g.Dispose()
        $hIcon=$bmp.GetHicon()
        $pet.TrayIcon=[Drawing.Icon]::FromHandle($hIcon)
        $bmp.Dispose()
        $ni.Icon=$pet.TrayIcon

        $menu=[Windows.Forms.ContextMenuStrip]::new()
        $mReturn=$menu.Items.Add('返回暮色电台')
        $mReturn.Add_Click({ $window.Dispatcher.BeginInvoke([action]{ Set-EchoPetMode $false }) | Out-Null })
        $mChat=$menu.Items.Add('快捷对话')
        $mChat.Add_Click({ $window.Dispatcher.BeginInvoke([action]{ Toggle-EchoPetQuickChat -Open:$true }) | Out-Null })
        $mSwitch=$menu.Items.Add('切换角色')
        $mSwitch.Add_Click({ $window.Dispatcher.BeginInvoke([action]{ Submit-Message '切换角色' }) | Out-Null })
        $mLock=$menu.Items.Add('解除 / 切换锁定穿透')
        $mLock.Add_Click({ $window.Dispatcher.BeginInvoke([action]{ Set-EchoPetLocked (!$pet.Config.Locked) }) | Out-Null })
        $mReset=$menu.Items.Add('重置到桌面右下角')
        $mReset.Add_Click({ $window.Dispatcher.BeginInvoke([action]{ Reset-EchoPetPosition }) | Out-Null })
        [void]$menu.Items.Add([Windows.Forms.ToolStripSeparator]::new())
        $mQuit=$menu.Items.Add('退出 Project ECHO')
        $mQuit.Add_Click({ $window.Dispatcher.BeginInvoke([action]{ Set-EchoPetMode $false -Silent; $window.Close() }) | Out-Null })
        $ni.ContextMenuStrip=$menu
        $ni.Add_DoubleClick({
            $window.Dispatcher.BeginInvoke([action]{
                if ($pet.Config.Locked) { Set-EchoPetLocked $false }
                else { Set-EchoPetMode $false }
            }) | Out-Null
        })
        $ni.Visible=$true
        $pet.Tray=$ni
    } catch {}
}

function Dispose-EchoPetTray {
    if ($pet.Tray) {
        try { $pet.Tray.Visible=$false; $pet.Tray.Dispose() } catch {}
        $pet.Tray=$null
    }
    if ($pet.TrayIcon) {
        try { $pet.TrayIcon.Dispose() } catch {}
        $pet.TrayIcon=$null
    }
}

function Set-EchoPetLocked([bool]$Locked) {
    $pet.Config.Locked=$Locked
    Save-EchoPetSettings
    $hwnd=Get-EchoPetActiveHandle
    if ($hwnd -ne [IntPtr]::Zero -and !$TestUI) {
        [void][Echo.DesktopPetNative]::SetWindowClickThrough($hwnd,$Locked)
        $pet.ClickThroughActive=$Locked
    }
    if ($pet.Active) {
        $msg=if ($Locked) {'已锁定鼠标穿透，可在右下角系统托盘双击解除。'} else {'已解除穿透锁定，可以点击互动或拖动。'}
        Show-EchoPetBubble $msg 4 -Force
    }
}

function Apply-EchoPetBounds([double]$Left,[double]$Top,[int]$Width,[int]$Height) {
    $pet.Bounds.Left=$Left
    $pet.Bounds.Top=$Top
    $pet.Bounds.Width=$Width
    $pet.Bounds.Height=$Height
    $pet.Config.Left=$Left
    $pet.Config.Top=$Top
    $pet.Config.Width=$Width
    $pet.Config.Height=$Height
    if ($pet.Renderer -eq 'live2d' -and $pet.DirectComp) {
        $scale=Get-EchoPetDpiScale
        $pet.DirectComp.SetBoundsPx(
            [int][math]::Round($Left * $scale),
            [int][math]::Round($Top * $scale),
            [int][math]::Round($Width * $scale),
            [int][math]::Round($Height * $scale))
        if ($pet.Live2DReady) {
            $pet.DirectComp.ExecuteScript('window.echoStage && window.echoStage.requestAlphaMask && window.echoStage.requestAlphaMask();')
        }
    } elseif ($pet.PortraitWin) {
        $pet.PortraitWin.Width=$Width
        $pet.PortraitWin.Height=$Height
        if ($TestUI) {
            $pet.PortraitWin.Left=-5000
            $pet.PortraitWin.Top=$Top
        } else {
            $pet.PortraitWin.Left=$Left
            $pet.PortraitWin.Top=$Top
        }
    }
    Position-EchoPetBubble
}

function Set-EchoPetSize([int]$Width,[int]$Height) {
    $w=[math]::Max(180,[math]::Min(560,$Width))
    $h=[math]::Max(240,[math]::Min(740,$Height))
    $wa=Get-EchoPetWorkArea
    $bottom=$pet.Bounds.Top + $pet.Bounds.Height
    $centerX=$pet.Bounds.Left + $pet.Bounds.Width * 0.5
    $snapped=Snap-EchoPetPosition ($centerX - $w * 0.5) ($bottom - $h) $w $h $wa $pet.Config.SnapToTaskbar
    Apply-EchoPetBounds $snapped.Left $snapped.Top $w $h
    Save-EchoPetSettings
}

function Reset-EchoPetPosition {
    $pet.Config.Left=$null
    $pet.Config.Top=$null
    $b=Resolve-EchoPetBounds $pet.Config (Get-EchoPetWorkArea)
    Apply-EchoPetBounds $b.Left $b.Top $b.Width $b.Height
    Save-EchoPetSettings
}

function Initialize-EchoPetPortraitWindow {
    if ($pet.PortraitWin) { return }
    $pw=[Windows.Window]::new()
    $pw.Title='Project ECHO Pet'
    $pw.WindowStyle='None'
    $pw.AllowsTransparency=$true
    $pw.Background=[Windows.Media.Brushes]::Transparent
    $pw.Topmost=$true
    $pw.ShowInTaskbar=$false
    $pw.ResizeMode='NoResize'
    $pw.Width=$pet.Bounds.Width
    $pw.Height=$pet.Bounds.Height

    $grid=[Windows.Controls.Grid]::new()
    $grid.Background=[Windows.Media.Brushes]::Transparent
    $img=[Windows.Controls.Image]::new()
    $img.Stretch='Uniform'
    $img.VerticalAlignment='Bottom'
    $img.HorizontalAlignment='Center'
    [Windows.Media.RenderOptions]::SetBitmapScalingMode($img,'HighQuality')
    $shadow=[Windows.Media.Effects.DropShadowEffect]::new()
    $shadow.Color=[Windows.Media.Colors]::Black
    $shadow.BlurRadius=14
    $shadow.ShadowDepth=4
    $shadow.Opacity=0.45
    $img.Effect=$shadow

    $img.RenderTransformOrigin=[Windows.Point]::new(0.5,0.92)
    $sTx=[Windows.Media.ScaleTransform]::new(1.0,1.0)
    $mTx=[Windows.Media.TranslateTransform]::new(0.0,0.0)
    $gTx=[Windows.Media.TransformGroup]::new()
    [void]$gTx.Children.Add($sTx)
    [void]$gTx.Children.Add($mTx)
    $img.RenderTransform=$gTx
    [void]$grid.Children.Add($img)
    $pw.Content=$grid

    $pet.PortraitWin=$pw
    $pet.PortraitImg=$img
    $pet.PortraitScaleTx=$sTx
    $pet.PortraitMoveTx=$mTx

    $pw.Add_SourceInitialized({
        try {
            $h=([Windows.Interop.WindowInteropHelper]::new($this)).Handle
            [void][Echo.DesktopPetNative]::SetToolWindow($h)
        } catch {}
    })
    $pw.Add_MouseLeftButtonDown({
        param($s,$e)
        if ($e.ClickCount -ge 2) {
            $pet.PortraitDrag=$null
            $this.ReleaseMouseCapture()
            Toggle-EchoPetQuickChat
            $e.Handled=$true
            return
        }
        $cur=[Echo.DesktopPetNative]::GetCursorScreenPos()
        $pet.PortraitDrag=@{
            StartX=$cur.X; StartY=$cur.Y
            WinLeft=$this.Left; WinTop=$this.Top
            Dragging=$false
            ClickY=$e.GetPosition($this).Y
        }
        [void]$this.CaptureMouse()
        $e.Handled=$true
    })
    $pw.Add_MouseMove({
        param($s,$e)
        if (!$pet.PortraitDrag) { return }
        $cur=[Echo.DesktopPetNative]::GetCursorScreenPos()
        $scale=[math]::Max(0.5,(Get-EchoPetDpiScale))
        $dx=($cur.X - $pet.PortraitDrag.StartX) / $scale
        $dy=($cur.Y - $pet.PortraitDrag.StartY) / $scale
        if (!$pet.PortraitDrag.Dragging -and ([math]::Abs($dx) -gt 5 -or [math]::Abs($dy) -gt 5)) {
            $pet.PortraitDrag.Dragging=$true
        }
        if ($pet.PortraitDrag.Dragging) {
            $nl=$pet.PortraitDrag.WinLeft + $dx
            $nt=$pet.PortraitDrag.WinTop + $dy
            $pet.Bounds.Left=$nl
            $pet.Bounds.Top=$nt
            if (!$TestUI) { $this.Left=$nl; $this.Top=$nt }
            Position-EchoPetBubble
        }
    })
    $pw.Add_MouseLeftButtonUp({
        param($s,$e)
        if (!$pet.PortraitDrag) { return }
        $drag=$pet.PortraitDrag
        $pet.PortraitDrag=$null
        $this.ReleaseMouseCapture()
        if ($drag.Dragging) {
            $snapped=Snap-EchoPetPosition $pet.Bounds.Left $pet.Bounds.Top $pet.Bounds.Width $pet.Bounds.Height (Get-EchoPetWorkArea) $pet.Config.SnapToTaskbar
            Apply-EchoPetBounds $snapped.Left $snapped.Top $pet.Bounds.Width $pet.Bounds.Height
            Save-EchoPetSettings
        } else {
            $area=if ($drag.ClickY -lt ($this.ActualHeight * 0.34)) {'head'} else {'body'}
            Invoke-EchoPetTap $area
        }
        $e.Handled=$true
    })
    $pw.Add_MouseRightButtonUp({
        param($s,$e)
        $e.Handled=$true
        Open-EchoPetContextMenu
    })
    $pw.Add_MouseWheel({
        param($s,$e)
        if (([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Control) -ne 0) {
            $step=if ($e.Delta -gt 0) { 24 } else { -24 }
            Set-EchoPetSize ($pet.Bounds.Width + $step) ([int][math]::Round(($pet.Bounds.Width + $step) * 4.0 / 3.0))
            $e.Handled=$true
        }
    })
}

function Sync-EchoPetPortraitVisual {
    if (!$pet.PortraitWin -or !$pet.PortraitImg) { return }
    $p=$state.Persona
    if ($portraits.ContainsKey($p.id)) {
        $pet.PortraitImg.Source=$portraits[$p.id]
    }
    $mask=Get-EchoPetPngMask $p.id $p.ImagePath
    if ($mask) {
        $pet.MaskBytes=$mask
        $pet.MaskW=48
        $pet.MaskH=64
    }
    if (Test-MotionAllowed) {
        $ease=[Windows.Media.Animation.SineEase]::new()
        $ease.EasingMode='EaseInOut'
        $float=[Windows.Media.Animation.DoubleAnimation]::new(0.0,-4.0,[TimeSpan]::FromSeconds(3.6))
        $float.AutoReverse=$true; $float.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
        $float.EasingFunction=$ease
        [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($float,24)
        $pet.PortraitMoveTx.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$float)
        $breath=[Windows.Media.Animation.DoubleAnimation]::new(1.0,1.012,[TimeSpan]::FromSeconds(3.6))
        $breath.AutoReverse=$true; $breath.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
        $breath.EasingFunction=$ease
        [Windows.Media.Animation.Timeline]::SetDesiredFrameRate($breath,24)
        $pet.PortraitScaleTx.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty,$breath)
    } else {
        $pet.PortraitMoveTx.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$null)
        $pet.PortraitScaleTx.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty,$null)
        $pet.PortraitMoveTx.Y=0.0
        $pet.PortraitScaleTx.ScaleY=1.0
    }
}

function Initialize-EchoPetDirectComp {
    if ($TestUI -or (!$live2d.Assets.Ready -and !$live2d.Assets.RigReadyGpt) -or !$live2d.Assets.CoreDll) { return $false }
    try {
        if ($live2d.Assets.LoaderDll) {
            $loaderDir=[IO.Path]::GetDirectoryName($live2d.Assets.LoaderDll)
            if ($env:PATH -notlike "*$loaderDir*") { $env:PATH="$loaderDir;$env:PATH" }
        }
        if (!('Microsoft.Web.WebView2.Core.CoreWebView2CompositionController' -as [type])) {
            Add-Type -Path $live2d.Assets.CoreDll
        }
        if (!('Echo.DirectCompPetWindow' -as [type])) {
            Add-Type -Path (Join-Path $PSScriptRoot 'DesktopPetLive2D.cs') -ReferencedAssemblies System.Drawing.dll,$live2d.Assets.CoreDll
        }
        $scale=Get-EchoPetDpiScale
        $dc=[Echo.DirectCompPetWindow]::new(
            [int][math]::Round($pet.Bounds.Left * $scale),
            [int][math]::Round($pet.Bounds.Top * $scale),
            [int][math]::Round($pet.Bounds.Width * $scale),
            [int][math]::Round($pet.Bounds.Height * $scale))
        $pet.DirectComp=$dc
        $pet.Live2DReady=$false
        $pet.Live2DLastJson=''
        # Clean up stale WebView2 pet temp dirs from previous forced exits.
        $baseDir=Join-Path $env:LOCALAPPDATA 'EchoDesktop'
        if (Test-Path -LiteralPath $baseDir) {
            Get-ChildItem -LiteralPath $baseDir -Directory -Filter 'webview2-pet-*' -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -lt (Get-Date).AddMinutes(-10) } |
                ForEach-Object { try { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue } catch {} }
        }
        $pet.Live2DUserData=Join-Path $baseDir "webview2-pet-$PID"
        $claudeDir=if ((Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath $claudeLive.Assets.RootDir)) { $claudeLive.Assets.RootDir } else { '' }
        $dc.Show()
        $null=$dc.InitializeWebViewAsync(
            $pet.Live2DUserData,
            (Join-Path $PSScriptRoot 'live2d'),
            $live2d.Assets.VendorDir,
            $live2d.Assets.ModelDir,
            $claudeDir,
            'https://echo.stage/stage.html?pet=1&v=echo-gpt-1')
        return $true
    } catch {
        if ($pet.DirectComp) {
            try { $pet.DirectComp.Dispose() } catch {}
            $pet.DirectComp=$null
        }
        return $false
    }
}

function Sync-EchoPetLive2DState([switch]$Force) {
    if (!$pet.Active -or $pet.Renderer -ne 'live2d' -or !$pet.DirectComp -or !$pet.Live2DReady) { return }
    $json=(Get-Live2DStatePayload) | ConvertTo-Json -Depth 5 -Compress
    if (!$Force -and $json -ceq $pet.Live2DLastJson) { return }
    $pet.Live2DLastJson=$json
    $pet.DirectComp.ExecuteScript("window.echoStage && window.echoStage.setState($json);")
}

function Sync-EchoPetLive2DFraming {
    if (!$pet.Active -or $pet.Renderer -ne 'live2d' -or !$pet.DirectComp -or !$pet.Live2DReady) { return }
    $full=if ($pet.Config.Framing -eq 'full') {'true'} else {'false'}
    $med=if ($pet.Config.Framing -eq 'medium') {'true'} else {'false'}
    $pet.DirectComp.ExecuteScript("window.echoStage && window.echoStage.setFraming($full,$med);")
    $pet.DirectComp.ExecuteScript('window.echoStage && window.echoStage.requestAlphaMask && window.echoStage.requestAlphaMask();')
}

function Sync-EchoPetPersonaModel([switch]$Force) {
    if (!$pet.Active) { return }
    if ($pet.Tray) { $pet.Tray.Text="Project ECHO · $($state.Persona.name)（桌宠模式）" }
    if ($pet.Renderer -eq 'portrait') {
        Sync-EchoPetPortraitVisual
        return
    }
    if (!$pet.DirectComp -or !$pet.Live2DReady) { return }
    $targetRel=if ($state.Persona.id -eq 'gpt' -and $live2d.Assets.RigReadyGpt) {
        $live2d.Assets.GptManifestUrl
    } elseif ($live2d.CubismClaude -and $live2d.ClaudeUrl) {
        $live2d.ClaudeUrl
    } else {
        $live2d.Assets.ModelRelativeUrl
    }
    if (!$targetRel) { return }
    if (!$Force -and $pet.Live2DLoadingUrl -eq $targetRel) { return }
    $pet.Live2DLoadingUrl=$targetRel
    $urlJson=ConvertTo-Json ('https://echo.model/' + $targetRel)
    $cfgJson=(Get-EchoPetStageConfig) | ConvertTo-Json -Depth 6 -Compress
    $pet.DirectComp.ExecuteScript("window.echoStage && window.echoStage.loadModel($urlJson, $cfgJson);")
    if (Get-Command Apply-EchoDesktopTheme -ErrorAction SilentlyContinue) { Apply-EchoDesktopTheme }
}

function Invoke-EchoPetTap([string]$Area='body') {
    if ($pet.Renderer -eq 'portrait' -and $pet.PortraitScaleTx -and (Test-MotionAllowed)) {
        $bounce=[Windows.Media.Animation.DoubleAnimation]::new(1.0,1.05,[TimeSpan]::FromMilliseconds(120))
        $bounce.AutoReverse=$true; $bounce.FillBehavior='Stop'
        $pet.PortraitScaleTx.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty,$bounce)
    }
    if (Get-Command Invoke-CompanionStageTap -ErrorAction SilentlyContinue) {
        Invoke-CompanionStageTap $Area
    }
    Show-EchoPetBubble $state.Text 7
    if (Get-Command Speak-EchoReply -ErrorAction SilentlyContinue) {
        Speak-EchoReply $state.Text
    }
}

function Step-EchoPetFastTick {
    if (!$pet.Active) { return }
    # 1. Drain DirectComposition UI and WebView messages.
    if ($pet.Renderer -eq 'live2d' -and $pet.DirectComp) {
        $ev=''
        while ($pet.DirectComp.UiEvents.TryDequeue([ref]$ev)) {
            $parts=$ev.Split('|')
            switch ($parts[0]) {
                'drag_move' {
                    $scale=[math]::Max(0.5,(Get-EchoPetDpiScale))
                    $pet.Bounds.Left=[math]::Round(([int]$parts[1]) / $scale,1)
                    $pet.Bounds.Top=[math]::Round(([int]$parts[2]) / $scale,1)
                    Position-EchoPetBubble
                }
                'drag_end' {
                    $scale=[math]::Max(0.5,(Get-EchoPetDpiScale))
                    $l=([int]$parts[1]) / $scale
                    $t=([int]$parts[2]) / $scale
                    $snapped=Snap-EchoPetPosition $l $t $pet.Bounds.Width $pet.Bounds.Height (Get-EchoPetWorkArea) $pet.Config.SnapToTaskbar
                    Apply-EchoPetBounds $snapped.Left $snapped.Top $pet.Bounds.Width $pet.Bounds.Height
                    Save-EchoPetSettings
                }
                'dblclick' { Toggle-EchoPetQuickChat }
                'rclick' { Open-EchoPetContextMenu }
                'wheel_resize' {
                    $delta=[int]$parts[1]
                    $step=if ($delta -gt 0) { 24 } else { -24 }
                    Set-EchoPetSize ($pet.Bounds.Width + $step) ([int][math]::Round(($pet.Bounds.Width + $step) * 4.0 / 3.0))
                }
                'webview_failed' {
                    # Fall back seamlessly to transparent WPF portrait pet.
                    try { $pet.DirectComp.Dispose() } catch {}
                    $pet.DirectComp=$null
                    $pet.Renderer='portrait'
                    Initialize-EchoPetPortraitWindow
                    Sync-EchoPetPortraitVisual
                    Apply-EchoPetBounds $pet.Bounds.Left $pet.Bounds.Top $pet.Bounds.Width $pet.Bounds.Height
                    $pet.PortraitWin.Show()
                }
            }
        }
        $raw=''
        while ($pet.DirectComp -and $pet.DirectComp.WebMessages.TryDequeue([ref]$raw)) {
            try {
                $msg=$raw | ConvertFrom-Json -ErrorAction Stop
                switch ($msg.type) {
                    'boot' {
                        $targetRel=if ($state.Persona.id -eq 'gpt' -and $live2d.Assets.RigReadyGpt) {
                            $live2d.Assets.GptManifestUrl
                        } elseif ($live2d.CubismClaude -and $live2d.ClaudeUrl) {
                            $live2d.ClaudeUrl
                        } else {
                            $live2d.Assets.ModelRelativeUrl
                        }
                        $pet.Live2DLoadingUrl=$targetRel
                        $initObj=[ordered]@{
                            modelUrl='https://echo.model/' + $targetRel
                            manifestUrl='https://echo.model/' + $targetRel
                            config=(Get-EchoPetStageConfig)
                            initialState=(Get-Live2DStatePayload)
                        } | ConvertTo-Json -Depth 6 -Compress
                        $pet.DirectComp.ExecuteScript("window.echoStage && window.echoStage.init($initObj);")
                    }
                    'ready' {
                        $firstReady=!$pet.Live2DReady
                        $pet.Live2DReady=$true
                        Sync-EchoPetLive2DState -Force
                        $pet.DirectComp.ExecuteScript('window.echoStage && window.echoStage.requestAlphaMask && window.echoStage.requestAlphaMask();')
                        if ($firstReady) {
                            $greeting=if ($state.Text) { $state.Text } else { $state.Persona.welcome }
                            Show-EchoPetBubble $greeting 7
                        }
                    }
                    'alphaMask' {
                        $pet.MaskBytes=[Convert]::FromBase64String([string]$msg.data)
                        $pet.MaskW=[int]$msg.w
                        $pet.MaskH=[int]$msg.h
                    }
                    'tap' {
                        $area=if ($msg.PSObject.Properties['area']) { [string]$msg.area } else { 'body' }
                        Invoke-EchoPetTap $area
                    }
                    'error' {
                        # Fallback to transparent portrait on stage error.
                        try { $pet.DirectComp.Dispose() } catch {}
                        $pet.DirectComp=$null
                        $pet.Renderer='portrait'
                        Initialize-EchoPetPortraitWindow
                        Sync-EchoPetPortraitVisual
                        Apply-EchoPetBounds $pet.Bounds.Left $pet.Bounds.Top $pet.Bounds.Width $pet.Bounds.Height
                        $pet.PortraitWin.Show()
                    }
                }
            } catch {}
        }
    }

    # 2. Global cursor hit-test for transparent click-through & global gaze tracking.
    $hwnd=Get-EchoPetActiveHandle
    if (!$TestUI -and $hwnd -ne [IntPtr]::Zero) {
        $busyDrag=($pet.Renderer -eq 'live2d' -and $pet.DirectComp -and ($pet.DirectComp.IsDragging -or $pet.DirectComp.IsMouseDown)) -or ($null -ne $pet.PortraitDrag) -or $pet.MenuOpen
        $cur=[Echo.DesktopPetNative]::GetCursorScreenPos()
        $rect=[Echo.DesktopPetNative]::GetWindowBoundsPx($hwnd)
        $rw=[math]::Max(1,($rect.Right - $rect.Left))
        $rh=[math]::Max(1,($rect.Bottom - $rect.Top))
        if (!$busyDrag) {
            $wantPass=$false
            if ($pet.Config.Locked) {
                $wantPass=$true
            } elseif ($pet.Config.ClickThrough) {
                $nx=($cur.X - $rect.Left) / [double]$rw
                $ny=($cur.Y - $rect.Top) / [double]$rh
                $inside=($nx -ge 0.0 -and $nx -lt 1.0 -and $ny -ge 0.0 -and $ny -lt 1.0)
                if ($inside) {
                    $hit=Test-EchoPetAlphaHit $pet.MaskBytes $pet.MaskW $pet.MaskH $nx $ny 20
                    $wantPass=!$hit
                } else {
                    $wantPass=$false
                }
            }
            if ($wantPass -ne $pet.ClickThroughActive) {
                [void][Echo.DesktopPetNative]::SetWindowClickThrough($hwnd,$wantPass)
                $pet.ClickThroughActive=$wantPass
            }
        }
        # Global gaze tracking (even while working in other windows).
        if ($pet.Renderer -eq 'live2d' -and $pet.DirectComp -and $pet.Live2DReady -and (Test-MotionAllowed) -and !$state.Deadline) {
            $gaze=ConvertTo-EchoPetGaze $cur.X $cur.Y $rect.Left $rect.Top $rw $rh 0.22
            $gKey="$($gaze.X),$($gaze.Y)"
            if ($gKey -ne $pet.LastGazeKey) {
                $pet.LastGazeKey=$gKey
                $pet.DirectComp.ExecuteScript("window.echoStage && window.echoStage.setPointer($($gaze.X),$($gaze.Y));")
            }
        }
    }

    # 3. Auto-hide speech bubble when idle.
    if ($pet.BubbleWin -and $pet.BubbleWin.IsVisible -and !$pet.QuickChatOpen) {
        $speaking=(Get-Command Test-EchoVoiceSpeaking -ErrorAction SilentlyContinue) -and ((Test-EchoVoiceSpeaking) -or $voice.Session.Synthesizing)
        $pending=($book.Index -ge 0 -and $null -ne $book.Items[$book.Index].Pending)
        if (!$speaking -and !$pending -and !$pet.BubbleWin.IsMouseOver -and (Get-Date) -ge $pet.BubbleUntil) {
            $pet.BubbleWin.Hide()
        }
    }
}

function Sync-EchoPetView([string]$ReplyText='') {
    if (!$pet.Active) { return }
    Sync-EchoPetPersonaModel
    Sync-EchoPetLive2DState
    $txt=if ($ReplyText) { $ReplyText } else { $state.Text }
    if ($txt -and $txt -cne $pet.LastBubbleText) {
        Show-EchoPetBubble $txt 7
    } else {
        Sync-EchoPetBubble
    }
}

function Set-EchoPetMode([bool]$Enable,[switch]$Silent) {
    if ($pet.Disposed -or $pet.Active -eq $Enable) { return }
    if ($Enable) {
        $pet.Active=$true
        $pet.ReturnToLounge=$book.Open
        $pet.MaskBytes=$null
        $pet.ClickThroughActive=$false
        $pet.LastBubbleText=''
        $b=Resolve-EchoPetBounds $pet.Config (Get-EchoPetWorkArea)
        $pet.Bounds.Left=$b.Left; $pet.Bounds.Top=$b.Top; $pet.Bounds.Width=$b.Width; $pet.Bounds.Height=$b.Height

        if (!$TestUI) {
            foreach ($key in 'Shelf','PlanShelf','MemoryShelf','BridgeShelf','VoiceShelf') {
                (Get-DeskPart $key).Visibility='Collapsed'
            }
            $window.Hide()
        }

        if (!$pet.DirectComp -and (Initialize-EchoPetDirectComp)) {
            $pet.Renderer='live2d'
        } elseif ($pet.DirectComp) {
            $pet.Renderer='live2d'
            Apply-EchoPetBounds $b.Left $b.Top $b.Width $b.Height
            $pet.DirectComp.Show()
            Sync-EchoPetPersonaModel
            Sync-EchoPetLive2DState -Force
        } else {
            $pet.Renderer='portrait'
            Initialize-EchoPetPortraitWindow
            Sync-EchoPetPortraitVisual
            Apply-EchoPetBounds $b.Left $b.Top $b.Width $b.Height
            $pet.PortraitWin.Show()
        }

        Initialize-EchoPetTray
        if (!$pet.FastTimer) {
            $pet.FastTimer=[Windows.Threading.DispatcherTimer]::new()
            $pet.FastTimer.Interval=[TimeSpan]::FromMilliseconds(33)
            $pet.FastTimer.Add_Tick({ Step-EchoPetFastTick })
        }
        $pet.FastTimer.Start()
        if (!$Silent) {
            $greeting=if ($state.Text) { $state.Text } else { $state.Persona.welcome }
            Show-EchoPetBubble $greeting 7
        }
    } else {
        $pet.Active=$false
        $pet.QuickChatOpen=$false
        if ($pet.FastTimer) { $pet.FastTimer.Stop() }
        if ($pet.BubbleWin) {
            $pet.BubbleParts['PetQuickChatRow'].Visibility='Collapsed'
            $pet.BubbleWin.Hide()
        }
        if ($pet.DirectComp) { $pet.DirectComp.Hide() }
        if ($pet.PortraitWin) { $pet.PortraitWin.Hide() }
        Dispose-EchoPetTray
        if (!$TestUI -and !$Silent) {
            $window.Show()
            $window.WindowState='Normal'
            try { [void]$window.Activate() } catch {}
            if ($pet.ReturnToLounge) { Set-Lounge $true }
            Sync-CompanionPresence
        }
    }
}

function Close-EchoPetRuntime {
    $pet.Disposed=$true
    $pet.Active=$false
    if ($pet.FastTimer) {
        try { $pet.FastTimer.Stop() } catch {}
        $pet.FastTimer=$null
    }
    Dispose-EchoPetTray
    if ($pet.BubbleWin) {
        try { $pet.BubbleWin.Close() } catch {}
        $pet.BubbleWin=$null
    }
    if ($pet.PortraitWin) {
        try { $pet.PortraitWin.Close() } catch {}
        $pet.PortraitWin=$null
    }
    if ($pet.DirectComp) {
        try { $pet.DirectComp.Dispose() } catch {}
        $pet.DirectComp=$null
    }
    if ($pet.Live2DUserData -and (Test-Path -LiteralPath $pet.Live2DUserData)) {
        try { Remove-Item -LiteralPath $pet.Live2DUserData -Recurse -Force -ErrorAction SilentlyContinue } catch {}
    }
}

if (Get-DeskPart PetModeBtn) {
    (Get-DeskPart PetModeBtn).Add_Click({ Set-EchoPetMode $true })
}
if ($window.FindName('StationPetBtn')) {
    $window.FindName('StationPetBtn').Add_Click({ Set-EchoPetMode $true })
}
