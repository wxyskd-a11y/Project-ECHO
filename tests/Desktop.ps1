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
function Press-Chat($Key) {
    $button=Get-DeskPart $Key
    if (!$button.IsVisible) {throw "Missing lounge control: $Key"}
    $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
    $window.UpdateLayout()
}
# Simulate WebView startup without installing the optional WebView2 runtime.
$live2d.Enabled=$true
Update-Backdrop
$window.UpdateLayout()
if ($scene.IsVisible -or $movie.IsVisible -or $figure.ActualWidth -ne 272 -or $figure.ActualHeight -ne 306) {
    throw 'WebGL startup must reserve the arch and hide the video before ready'
}
$pick=(Get-DeskPart StagePick).TranslatePoint([Windows.Point]::new(0,0),(Get-DeskPart Portal))
if ($pick.Y -lt $figure.ActualHeight) {throw 'WebGL overlaps the stage picker'}
$live2d.Enabled=$false
Update-Backdrop

# Exercise real Win32 region assignment on an invisible test HWND.
Add-Type -Path "$PSScriptRoot\..\src\Echo.Desktop\StageRegion.cs"
$params=[Windows.Interop.HwndSourceParameters]::new('Echo stage region test',408,459)
$params.WindowStyle=0
$source=[Windows.Interop.HwndSource]::new($params)
try {
    if (![Echo.StageRegion]::Apply($source.Handle,$true)) {throw 'Arch clip failed'}
    if (![Echo.StageRegion]::Apply($source.Handle,$false)) {throw 'Station reset failed'}
} finally { $source.Dispose() }
Wait-Ui 1050
if (!(Get-DeskPart WelcomeDust).IsVisible -or (Get-DeskPart Dust).IsHitTestVisible) {throw 'Dust layer placement'}
if ((Get-DeskPart Dust).Children[0].RenderTransform.HasAnimatedProperties -ne (Test-MotionAllowed)) {throw 'Motion preference'}
Save-Preview 'lounge'
if ($Preview) {
    $plate=[Windows.Media.DrawingVisual]::new()
    $draw=$plate.RenderOpen()
    $draw.DrawRectangle(([Windows.Media.BrushConverter]::new().ConvertFromString('#161310')),$null,[Windows.Rect]::new(0,0,384,384))
    $draw.DrawImage((New-EchoMark),[Windows.Rect]::new(0,0,384,384))
    $draw.Close()
    $bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new(384,384,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($plate)
    $png=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $png.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $file=[IO.File]::Create([IO.Path]::ChangeExtension($Preview,'logo.png'))
    try {$png.Save($file)} finally {$file.Dispose()}
}
Press-Chat Study
if ($state.Text -ne $state.Persona.study) {throw 'Study reply'}
$draft.Text='我有点累了，想休息一会儿。'
Press-Chat Post
Wait-Ui 150
if ((Get-DeskPart WelcomeDust).IsVisible) {throw 'Dust behind conversation'}
Save-Preview 'chat'
if ($book.Items[0].Turns.Count -ne 4) {throw 'Conversation turns'}
Press-Chat New
Press-Chat History
$older=(Get-DeskPart Sessions).Children[1]
$older.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
if ($book.Index -ne 0) {throw 'Conversation switch'}
Press-Chat Zoom
Wait-Ui 140
if ($Preview -and $bg.Opened) {Wait-Ui 4500}
Save-Preview 'wide'
Press-Chat Zoom
Press-Chat New
$draft.Text='一条未发送的草稿'
Press-Chat History
(Get-DeskPart Sessions).Children[2].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
Press-Chat History
(Get-DeskPart Sessions).Children[0].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
if ($draft.Text -ne '一条未发送的草稿') {throw 'Draft failed'}
$draft.Text='测试较长的消息内容。'*25
Press-Chat Post
Press-Chat TimerAction
Press-Chat TimerAction
if ($null -eq $ui.Paused) {throw 'Lounge pause'}
if ($dustState.Moving) {throw 'Dust still moving while focusing'}
if ((Get-DeskPart Change).Visibility -ne 'Visible') {throw 'Missing lounge role switch'}
$pausedSeconds=$ui.Paused
$pausedDeadline=$state.Deadline
function Check-PausedPersona($Id,$Name) {
    if ($state.Persona.id -ne $Id -or (Get-DeskPart Speaker).Text -ne $Name -or $window.FindName('RoleName').Text -ne $Name) {throw "Wrong labels: $Id"}
    if ($window.FindName('PortraitImage').Source -ne $portraits[$Id] -or $live2d.Enabled -or $claudeLive.Enabled) {throw "Wrong portrait: $Id"}
    if (!$state.Text.Contains('暂停')) {throw "Paused switch message: $Id"}
    if ($ui.Paused -ne $pausedSeconds -or $state.Deadline -ne $pausedDeadline -or $state.Mood -ne 'focus') {throw "Timer changed: $Id"}
    if ($live2d.Bundles.ContainsKey($Id)) {
        Update-EchoStageMenu
        if ($live2d.FoldedUrl) {
            $stanceMenu=$menu.Items | Where-Object Header -eq "$Name · 站姿"
            $label=if ($Id -eq 'kurisu') {'抱胸'} else {'双手交叠'}
            if ($stanceMenu.Items[0].Header -ne $label -or $stanceMenu.Items[0].Tag -ne $live2d.FoldedUrl -or $stanceMenu.Items[1].Tag -ne $live2d.OriginalUrl) {throw "Wrong stance menu: $Id"}
        }
    }
}
Press-Chat Change
Check-PausedPersona 'kurisu' '牧濑红莉栖'
if (!(Get-DeskPart Invitation).Text.Contains('课题') -or !$window.FindName('PortraitImage').IsVisible) {throw 'Kurisu lounge fallback'}
Wait-Ui 120
$scroll=Get-DeskPart Transcript
if (!$scroll.ScrollableHeight -or ($scroll.ScrollableHeight-$scroll.VerticalOffset) -gt 1) {throw 'Transcript scroll'}
Press-Chat StationView
if ($null -eq $ui.Paused) {throw 'Paused state lost'}
if ($window.FindName('SwitchRole').Visibility -ne 'Visible') {throw 'Missing station role switch'}
Press-Control SwitchRole
Check-PausedPersona 'gpt' 'GPT 龙娘'
if ($theme.Effective.ThemeId -ne 'snowbound') {throw 'GPT snowbound theme'}
Press-Control SwitchRole
Check-PausedPersona 'claude' 'Claude'
if ($theme.Effective.ThemeId -ne 'warm') {throw 'Claude warm theme restored'}
Press-Control 'OpenLounge'
Press-Chat TimerAction
if ($null -ne $ui.Paused -or !$state.Deadline) {throw 'Resume in lounge'}
Press-Chat Stop
if ($state.Deadline -or $ui.Signals -ne 2) {throw 'Stop in lounge'}
$ui.Signals=0
Press-Chat StationView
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
$pausedSeconds=$ui.Paused
$pausedDeadline=$state.Deadline
Press-Control SwitchRole
Check-PausedPersona 'kurisu' '牧濑红莉栖'
Check-Layout
Press-Control SwitchRole
Check-PausedPersona 'gpt' 'GPT 龙娘'
Check-Layout
Press-Control SwitchRole
Check-PausedPersona 'claude' 'Claude'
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
. "$PSScriptRoot\Model.ps1"
. "$PSScriptRoot\PlannerUI.ps1"
. "$PSScriptRoot\MemoryUI.ps1"
. "$PSScriptRoot\BridgeUI.ps1"
. "$PSScriptRoot\VoiceUI.ps1"
. "$PSScriptRoot\DesktopPetUI.ps1"
Press-Control 'CloseApp'
if ($window.IsVisible) {throw 'Close failed'}
'UI OK'
