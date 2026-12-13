param([switch]$TestUI,[string]$Preview)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName PresentationFramework
. "$PSScriptRoot\Workflow.ps1"
$state=New-Companion
$window=[Windows.Markup.XamlReader]::Parse((Get-Content "$PSScriptRoot\Window.xaml" -Raw -Encoding UTF8))
$area=[Windows.SystemParameters]::WorkArea
$window.Left=[Math]::Max($area.Left,$area.Right-$window.Width-18)
$window.Top=[Math]::Max($area.Top,$area.Bottom-$window.Height-18)
$inputBox=$window.FindName('MessageBox')
$portrait=[Windows.Media.Imaging.BitmapImage]::new()
$portrait.BeginInit()
$portrait.CacheOption='OnLoad'
$portrait.DecodePixelHeight=750
$portrait.UriSource=[uri](Resolve-Path "$PSScriptRoot\..\assets\claude.png").Path
$portrait.EndInit()
$window.FindName('ClaudeImage').Source=$portrait
function Set-Role([bool]$Claude) {
    $role=if($Claude){'Claude'}else{'星芽'}
    $window.Title="$role · 桌面助手"
    $window.FindName('RoleName').Text=$role
    $window.FindName('Robot').Visibility=if($Claude){'Collapsed'}else{'Visible'}
    $window.FindName('ClaudePanel').Visibility=if($Claude){'Visible'}else{'Collapsed'}
    $window.FindName('Reply').Text=$state.Text.Replace('我是星芽',"我是$role")
}
$window.FindName('SwitchRole').Add_Click({Set-Role ($window.FindName('Robot').Visibility -eq 'Visible')})
Set-Role $true
function Update-CompanionView {
    Set-Role ($window.FindName('ClaudePanel').Visibility -eq 'Visible')
    $window.FindName('Status').Text=Get-RemainingTime $state
    $window.FindName('Eyes').Visibility=if ($state.Mood -eq 'ready') {'Visible'} else {'Hidden'}
    $window.FindName('Expression').Data=switch ($state.Mood) {
        'happy' {'M106 88 Q114 72 122 88 M158 88 Q166 72 174 88'}
        'focus' {'M107 85 L122 87 M158 87 L173 85'}
        default {[Windows.Media.Geometry]::Empty}
    }
    if ($state.Notify -and !$TestUI) {
        $window.WindowState='Normal'
        Send-LocalReminder
    }
}
function Submit-Message([string]$Text) {
    Invoke-CompanionEvent $state message $Text
    Update-CompanionView
}
$window.FindName('Send').Add_Click({Submit-Message $inputBox.Text; $inputBox.Clear()})
$window.FindName('Handle').Add_MouseLeftButtonDown({$window.DragMove()})
$window.FindName('FocusBtn').Add_Click({Submit-Message '专注 25'})
$window.FindName('CancelBtn').Add_Click({Submit-Message '取消'})
$window.FindName('HelpBtn').Add_Click({Submit-Message '帮助'})
$window.FindName('Minimize').Add_Click({$window.WindowState='Minimized'})
$window.FindName('CloseApp').Add_Click({$window.Close()})
Invoke-CompanionEvent $state start
Update-CompanionView
if ($TestUI) {
    $window.ShowInTaskbar=$false; $window.Left=-5000; $window.Show(); $window.UpdateLayout()
    $surface=$window.Content
    if ($window.FindName("Send").ActualWidth -lt 10) {throw "Button layout failed"}
    if ($Preview) {
        $img=[Windows.Media.Imaging.RenderTargetBitmap]::new(350,570,96,96,[Windows.Media.PixelFormats]::Pbgra32)
        $img.Render($surface)
        $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
        $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($img))
        $stream=[IO.File]::Create($Preview)
        try {$encoder.Save($stream)} finally {$stream.Dispose()}
    }
    if ($portrait.PixelHeight -lt 1 -or $window.FindName('ClaudeImage').ActualHeight -lt 100) {throw 'Missing portrait'}
    Submit-Message '你好'
    if (!$window.FindName('Reply').Text.Contains('Claude')) {throw 'Role greeting failed'}
    $inputBox.Text='专注 5'
    $window.FindName('Send').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    if ($state.Mood -ne 'focus') { throw 'Send failed' }
    $window.FindName('SwitchRole').RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    if ($window.FindName('Robot').Visibility -ne 'Visible' -or !$state.Deadline) {throw 'Switch failed'}
    Invoke-CompanionEvent $state tick -Now $state.Deadline
    Update-CompanionView
    if ($state.Mood -ne 'happy') { throw 'Timer failed' }
    $window.Close()
    'UI OK'
    return
}
$timer=[Windows.Threading.DispatcherTimer]::new()
$timer.Interval=[TimeSpan]::FromSeconds(1)
$timer.Add_Tick({
    Invoke-CompanionEvent $state tick
    if ($state.Notify) {Update-CompanionView}
    else {$window.FindName('Status').Text=Get-RemainingTime $state}
})
$timer.Start()
$float=[Windows.Media.Animation.DoubleAnimation]::new()
$float.From=0; $float.To=-5; $float.Duration=[TimeSpan]::FromSeconds(1.7)
$float.AutoReverse=$true; $float.RepeatBehavior=[Windows.Media.Animation.RepeatBehavior]::Forever
$window.FindName('Buddy').RenderTransform=[Windows.Media.TranslateTransform]::new()
$window.FindName('Buddy').RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$float)
$window.FindName('ClaudeImage').RenderTransform=[Windows.Media.TranslateTransform]::new()
$window.FindName('ClaudeImage').RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty,$float)
try { [void]$window.ShowDialog() } finally { $timer.Stop() }



