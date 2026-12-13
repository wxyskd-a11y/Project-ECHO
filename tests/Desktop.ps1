$window.ShowInTaskbar=$false
$window.Left=-5000
$window.Show()
$window.UpdateLayout()
function Wait-Ui([int]$Ms) {
    $frame=[Windows.Threading.DispatcherFrame]::new()
    $alarm=[Windows.Threading.DispatcherTimer]::new()
    $alarm.Interval=[TimeSpan]::FromMilliseconds($Ms)
    $alarm.Add_Tick({$alarm.Stop(); $frame.Continue=$false})
    $alarm.Start()
    [void][Windows.Threading.Dispatcher]::PushFrame($frame)
}
function Save-Preview([string]$Suffix) {
    if (!$Preview) {return}
    $window.UpdateLayout()
    $path=if($Suffix){[IO.Path]::ChangeExtension($Preview,"$Suffix.png")}else{$Preview}
    $img=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$window.ActualWidth,[int]$window.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $img.Render($window.Content)
    $encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($img))
    $stream=[IO.File]::Create($path)
    try {$encoder.Save($stream)} finally {$stream.Dispose()}
}
function Press-Control($Name) {
    $control=$window.FindName($Name)
    if (!$control.IsVisible) {throw "Hidden: $Name"}
    $control.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    $window.UpdateLayout()
}
function Check-Layout {
    foreach ($id in 'Send','MessageBox','SwitchRole','HelpBtn','Status','Reply','Compact','CloseApp','FocusBtn','PauseBtn','CancelBtn') {
        $c=$window.FindName($id)
        if (!$c.IsVisible) {continue}
        $box=$c.TransformToAncestor($window.Content).TransformBounds([Windows.Rect]::new($c.RenderSize))
        if($box.Top -lt -1 -or $box.Left -lt -1 -or $box.Bottom -gt ($window.ActualHeight+1) -or $box.Right -gt ($window.ActualWidth+1)) {throw "Overflow $id"}
    }
    if ($window.FindName('Dialogue').ScrollableHeight -gt 0) {throw 'Dialogue clipped'}
}
Wait-Ui 950
"Video opened: $($bg.Opened), time: $($movie.Position), failed: $($bg.Failed)"
Check-Layout
Save-Preview ''
if ($motion.IsVisible) {
    Press-Control 'Motion'
    if (!$bg.Stopped) {throw 'Video pause failed'}
    Press-Control 'Motion'
    if ($bg.Stopped) {throw 'Video resume failed'}
}
if (!(Test-MotionAllowed) -and $movie.Source) {throw 'Reduced motion video'}
if ($Preview) {
    [void]$window.Activate()
    [void]$inputBox.Focus()
    Wait-Ui 80
    "Text focus: $($inputBox.IsKeyboardFocused)"
    [void]$window.FindName('FocusBtn').Focus()
    Wait-Ui 80
    "Start focus: $($window.FindName('FocusBtn').IsKeyboardFocused)"
    Save-Preview 'keyboard'
    [void]$inputBox.Focus()
}
Press-Control 'More'
if ($window.FindName('Status').Text -ne '30:00') {throw 'Increase'}
Press-Control 'Less'
Press-Control 'FocusBtn'
$timer.Start()
if (!(Test-MotionAllowed) -and $window.FindName('Signal').HasAnimatedProperties) {throw 'Reduced motion signal'}
Wait-Ui 1200
if (!$state.Deadline -or $ui.Total -ne 1500 -or $ui.Signals -ne 1) { throw 'Start failed' }
Check-Layout
Press-Control 'Compact'
Wait-Ui 180
if ($Preview -and $bg.Opened) {Wait-Ui 5000}
Check-Layout
Save-Preview 'focus'
Press-Control 'PauseBtn'
$time=$window.FindName('Status').Text
Wait-Ui 1100
if ($null -eq $ui.Paused -or $window.FindName('Status').Text -ne $time) {throw 'Pause failed'}
$inputBox.Text='你好'
Press-Control 'Send'
if (!$state.Text.Contains('Claude') -or $inputBox.Text) {throw 'Send failed'}
Press-Control 'SwitchRole'
if (!$window.FindName('Robot').IsVisible -or $null -eq $ui.Paused) {throw 'Switch failed'}
Press-Control 'SwitchRole'
Press-Control 'PauseBtn'
Wait-Ui 1150
if ($null -ne $ui.Paused -or $time -eq $window.FindName('Status').Text -or $ui.Signals -ne 1) {throw 'Resume failed'}
Press-Control 'Compact'
Wait-Ui 100
Press-Control 'HelpBtn'
Check-Layout
Press-Control 'CancelBtn'
if ($state.Deadline -or $ui.Signals -ne 2) {throw 'Stop failed'}
$bg.Chibi=$true
Update-Backdrop
Wait-Ui 700
Save-Preview 'portrait'
if ($bg.Still) {
    $poster.Source=Read-Backdrop $bg.Cover
    Update-Backdrop
    if (!$window.FindName('VideoPanel').IsVisible -or $movie.IsVisible) {throw 'Custom wallpaper failed'}
}
if (!$window.FindName('PortraitImage').IsVisible) {throw 'Portrait failed'}
Press-Control 'FocusBtn'
$state.Deadline=(Get-Date).AddMilliseconds(80)
Wait-Ui 450
if ($state.Mood -ne 'happy' -or $ui.Signals -ne 4) {throw 'Completion failed'}
$timer.Stop()
Press-Control 'Minimize'
if ($window.WindowState -ne 'Minimized') {throw 'Minimize failed'}
$window.WindowState='Normal'
Wait-Ui 100
Press-Control 'CloseApp'
if ($window.IsVisible) {throw 'Close failed'}
'UI OK'
