# The two views share one WPF window, one media player and one timer.
$lounge=[Windows.Markup.XamlReader]::Parse((Get-Content "$PSScriptRoot\Lounge.xaml" -Raw -Encoding UTF8))
. "$PSScriptRoot\Emblem.ps1"
$station=$window.Content
$scene=$window.FindName('VideoPanel')
$figure=$window.FindName('PortraitPanel').Parent
$stage=$scene.Parent
$sceneIndex=$stage.Children.IndexOf($scene)
$figureIndex=$stage.Children.IndexOf($figure)
$sceneMargin=$scene.Margin
$figureMargin=$figure.Margin
$draft=$lounge.FindName('Draft')
$book=@{ Items=[Collections.ArrayList]::new(); Index=-1; Large=$false; Open=$false }
function Get-DeskPart([string]$Key) {return $lounge.FindName($Key)}

# Seeded monochrome paper grain, drawn once.
$noise=[byte[]]::new(128*128)
[Random]::new(42).NextBytes($noise)
$tile=[Windows.Media.Imaging.BitmapSource]::Create(128,128,96,96,[Windows.Media.PixelFormats]::Gray8,$null,$noise,128)
$brush=[Windows.Media.ImageBrush]::new($tile)
$brush.ViewportUnits='Absolute'
$brush.Viewport=[Windows.Rect]::new(0,0,128,128)
$brush.TileMode='Tile'
$brush.Freeze()
(Get-DeskPart Grain).Fill=$brush
. "$PSScriptRoot\Dust.ps1"

function Resize-Lounge([bool]$Large) {
    $right=$window.Left+$window.Width
    $bottom=$window.Top+$window.Height
    $book.Large=$Large
    $scale=if($Large){1.25}else{1.0}
    if (!$TestUI) {
        $scale=[Math]::Min($scale,[Math]::Min($area.Width/1000,$area.Height/620))
        $window.Left=[Math]::Max($area.Left,$right-1000*$scale)
        $window.Top=[Math]::Max($area.Top,$bottom-620*$scale)
    }
    $window.Width=1000*$scale
    $window.Height=620*$scale
}
function Sync-Lounge {
    Sync-Dust
    $p=$state.Persona
    (Get-DeskPart Speaker).Text=$p.name
    (Get-DeskPart Change).Visibility=if ($state.Personas.Count -gt 1) {'Visible'} else {'Collapsed'}
    (Get-DeskPart Signature).Text=$p.name
    (Get-DeskPart Prompt).Text="给 $($p.name) 写一条消息…"
    (Get-DeskPart Film).Visibility=$motion.Visibility
    (Get-DeskPart FilmIcon).Data=$window.FindName('MovieIcon').Data
    (Get-DeskPart TimerLabel).Text=if($state.Deadline){$window.FindName('Mode').Text}else{'专注计时'}
    (Get-DeskPart TimerAction).Content=if(!$state.Deadline){'开始专注'}elseif($null -ne $ui.Paused){'恢复'}else{'暂停'}
    (Get-DeskPart Stop).Visibility=$window.FindName('ActiveActions').Visibility
    (Get-DeskPart Time).Text=$window.FindName('Status').Text
    (Get-DeskPart Invitation).Text=if ($p.id -eq 'kurisu') {'今天想先攻克哪个课题？'} elseif ($p.id -eq 'gpt') {'雪、降ってるよ。今天先解决哪件事？'} else {'今天，想从哪里聊起？'}
    $hr=(Get-Date).Hour
    (Get-DeskPart Salute).Text=if($hr -lt 5){'夜深了。'}elseif($hr -lt 12){'早上好。'}elseif($hr -lt 18){'下午好。'}else{'晚上好。'}
    (Get-DeskPart Date).Text=(Get-Date).ToString('MM 月 dd 日  dddd',[Globalization.CultureInfo]::GetCultureInfo('zh-CN'))
    if($book.Open){$window.Title="PROJECT ECHO / 暮色电台 · $($p.name)"}
}
function Sync-LoungeFigureLayout {
    if (!$book.Open) { return }
    $isLiveSprite=(Get-Variable -Name claudeLive -ErrorAction SilentlyContinue) -and $claudeLive.Enabled -and $claudeLive.Assets.Ready
    $isWebGL=(Get-Variable -Name live2d -ErrorAction SilentlyContinue) -and $live2d.Enabled -and !$live2d.Failed
    if ($isLiveSprite) {
        $figure.Margin=[Windows.Thickness]::new(0,0,0,0)
        $figure.Width=264
        $figure.Height=292
        $figure.HorizontalAlignment='Center'
        $figure.VerticalAlignment='Bottom'
    } elseif ($isWebGL) {
        $figure.Margin=[Windows.Thickness]::new(0)
        $figure.Width=(Get-DeskPart Portal).Width
        $figure.Height=306  # Reserve 49 DIPs for the signature and controls.
        $figure.HorizontalAlignment='Center'
        $figure.VerticalAlignment='Top'
    } else {
        $figure.Margin=[Windows.Thickness]::new(0,31,0,0)
        $figure.Width=261
        $figure.Height=286
        $figure.HorizontalAlignment='Center'
        $figure.VerticalAlignment='Top'
    }
}
function Set-Lounge([bool]$Open) {
    if (!$Open -and (Test-EchoVoiceListening)) { Abort-EchoVoicePushToTalk }
    if ($book.Open -eq $Open) {return}
    $book.Open=$Open
    $scene.Parent.Children.Remove($scene)
    $figure.Parent.Children.Remove($figure)
    if ($Open) {
        $window.Content=$lounge
        $scene.Margin=[Windows.Thickness]::new(-167,0,0,0)
        $scene.Width=568
        Sync-LoungeFigureLayout
        [void](Get-DeskPart Scenery).Children.Add($scene)
        [void](Get-DeskPart Figure).Children.Add($figure)
        Resize-Lounge $book.Large
    } else {
        $window.Content=$station
        $window.Title="PROJECT ECHO / $($state.Persona.name) 信号站"
        $scene.Margin=$sceneMargin
        $scene.Width=492
        $figure.Margin=$figureMargin
        $figure.Width=300
        $figure.Height=302
        $figure.HorizontalAlignment='Left'
        $figure.VerticalAlignment='Top'
        $stage.Children.Insert($sceneIndex,$scene)
        $stage.Children.Insert($figureIndex,$figure)
        Set-DisplaySize $ui.Large
    }
    $window.FindName('Signal').Opacity=if ($state.Deadline) {0.44} else {0.0}
    $haloTarget=if ((Get-Variable -Name presence -ErrorAction SilentlyContinue) -and $presence.Profile) { $presence.Profile.HaloOpacity } elseif ($state.Deadline) {0.85} else {0.48}
    (Get-DeskPart Halo).Opacity=$haloTarget
    Update-Backdrop
    Sync-Lounge
    if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence }
}

function Add-TurnView($Turn) {
    $line=[Windows.Controls.TextBlock]::new()
    $line.TextWrapping='Wrap'
    $line.Foreground=$lounge.Resources['Paper']
    $line.FontFamily=$lounge.Resources['Reading']
    $line.FontSize=19
    $line.LineHeight=32
    $line.Margin=[Windows.Thickness]::new(0)
    $line.ToolTip=$Turn.Author
    $Turn.BodyView=$line
    if ($Turn.Mine) {
        $line.Text=$Turn.Text
        $bubble=[Windows.Controls.Border]::new()
        $bubbleHex=if ((Get-Variable -Name theme -ErrorAction SilentlyContinue) -and $theme.Effective) { $theme.Effective.Palette.UserBubble } else { '#382C22' }
        $bubble.Background=[Windows.Media.BrushConverter]::new().ConvertFromString($bubbleHex)
        $bubble.HorizontalAlignment='Right'
        $bubble.CornerRadius=[Windows.CornerRadius]::new(13,13,2,13)
        $bubble.Padding=[Windows.Thickness]::new(16,10,16,10)
        $bubble.Margin=[Windows.Thickness]::new(0,6,17,19)
        $bubble.MaxWidth=417
        $line.FontFamily=$lounge.FontFamily
        $line.FontSize=15
        $line.LineHeight=23
        $bubble.Child=$line
        [void](Get-DeskPart Messages).Children.Add($bubble)
    }else{
        $sub=Resolve-EchoSubtitle $Turn.Text
        $line.Text=$sub.Main
        $header=[Windows.Controls.Grid]::new()
        $header.Margin=[Windows.Thickness]::new(0,0,15,7)
        $left=[Windows.Controls.StackPanel]::new()
        $left.Orientation='Horizontal'
        $label=[Windows.Controls.TextBlock]::new()
        $label.Foreground=$lounge.Resources['Gold']
        $label.FontFamily=$lounge.Resources['Reading']
        $label.FontSize=14
        $label.VerticalAlignment='Center'
        $label.Text="✦  $($Turn.Author)"
        [void]$left.Children.Add($label)
        if ($Turn.Meta) {
            $meta=[Windows.Controls.TextBlock]::new()
            $meta.Foreground=$lounge.Resources['Faded']
            $meta.FontFamily=[Windows.Media.FontFamily]::new('Consolas')
            $meta.FontSize=11
            $meta.VerticalAlignment='Center'
            $meta.Margin=[Windows.Thickness]::new(10,1,0,0)
            $meta.Text="·  $($Turn.Meta)"
            [void]$left.Children.Add($meta)
        }
        [void]$header.Children.Add($left)
        $copy=[Windows.Controls.Button]::new()
        $copy.Content='复制'
        $copy.ToolTip='复制这条回复'
        $copy.HorizontalAlignment='Right'
        $copy.VerticalAlignment='Center'
        $copy.FontSize=11
        $copy.Foreground=$lounge.Resources['Faded']
        $copy.Padding=[Windows.Thickness]::new(8,2,8,2)
        $copy.Tag=$Turn
        $copy.Add_Click({
            Copy-EchoText $this.Tag.Text
            $this.Content='已复制'
        })
        $actions=[Windows.Controls.StackPanel]::new()
        $actions.Orientation='Horizontal'
        $actions.HorizontalAlignment='Right'
        $read=[Windows.Controls.Button]::new()
        $read.Content='朗读'
        $read.ToolTip='朗读这条回复，再次点击停止'
        $read.FontSize=$copy.FontSize
        $read.Foreground=$copy.Foreground
        $read.Padding=$copy.Padding
        $read.Tag=$Turn
        $read.Add_Click({
            $pidTag=if ($this.Tag.PSObject.Properties['PersonaId']) { [string]$this.Tag.PersonaId } else { '' }
            Invoke-EchoTurnSpeech $this.Tag.Text $pidTag
        })
        [void]$actions.Children.Add($copy)
        [void]$actions.Children.Add($read)
        [void]$header.Children.Add($actions)
        $bodyBox=[Windows.Controls.StackPanel]::new()
        $bodyBox.Margin=[Windows.Thickness]::new(0,0,15,22)
        [void]$bodyBox.Children.Add($line)
        $zh=[Windows.Controls.TextBlock]::new()
        $zh.Text=$sub.Zh
        $zh.TextWrapping='Wrap'
        $zhHex=if ((Get-Variable -Name theme -ErrorAction SilentlyContinue) -and $theme.Effective) { $theme.Effective.Palette.ZhColor } else { '#BFA992' }
        $zh.Foreground=[Windows.Media.BrushConverter]::new().ConvertFromString($zhHex)
        $zh.FontFamily=$lounge.FontFamily
        $zh.FontSize=13
        $zh.LineHeight=20
        $zh.Margin=[Windows.Thickness]::new(0,4,0,0)
        $zh.Visibility=if ($sub.Zh) {'Visible'} else {'Collapsed'}
        if ($Turn.PSObject.Properties['ZhView']) { $Turn.ZhView=$zh }
        else { Add-Member -InputObject $Turn -NotePropertyName ZhView -NotePropertyValue $zh }
        [void]$bodyBox.Children.Add($zh)
        [void](Get-DeskPart Messages).Children.Add($header)
        [void](Get-DeskPart Messages).Children.Add($bodyBox)
    }
}
function Add-ConversationTurn([string]$Text,[bool]$Mine,[string]$Meta='') {
    $item=$book.Items[$book.Index]
    $turn=[pscustomobject]@{Text=$Text; Mine=$Mine; Author=$(if ($Mine){'我'}else{$state.Persona.name}); PersonaId=$(if ($Mine){''}else{$state.Persona.id}); Meta=$Meta; BodyView=$null; ZhView=$null}
    if (!$item.Turns.Count) { $item.Title=($Text -replace '\s+',' ').Trim() }
    [void]$item.Turns.Add($turn)
    (Get-DeskPart Welcome).Visibility='Collapsed'
    Add-TurnView $turn
    (Get-DeskPart Transcript).ScrollToEnd()
}
function Select-Conversation([int]$Index) {
    if ($book.Index -ge 0) { $book.Items[$book.Index].Draft=$draft.Text }
    if ($book.ContainsKey('Ready')) { $live2d.ChatTurn=$null }
    $book.Index=$Index
    $item=$book.Items[$Index]
    (Get-DeskPart Messages).Children.Clear()
    (Get-DeskPart Welcome).Visibility=if ($item.Turns.Count){'Collapsed'}else{'Visible'}
    foreach($turn in $item.Turns) { Add-TurnView $turn }
    if ($book.ContainsKey('Ready')) {
        $state.Text=if ($item.Turns.Count) {$item.Turns[$item.Turns.Count-1].Text} else {$state.Persona.welcome}
        Set-EchoStationReply $state.Text
        $window.FindName('Dialogue').ScrollToTop()
        Sync-ModelStatus
        if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence }
    }
    $draft.Text=$item.Draft
    $draft.CaretIndex=$draft.Text.Length
    (Get-DeskPart Shelf).Visibility='Collapsed'
    (Get-DeskPart Transcript).ScrollToEnd()
    [void]$draft.Focus()
}
function New-Conversation {
    if ($book.Index -ge 0 -and !$book.Items[$book.Index].Turns.Count -and !$draft.Text) {
        Select-Conversation $book.Index
        return
    }
    $i=$book.Items.Add([pscustomobject]@{Title='新对话'; Draft=''; Pending=$null; LastPrompt=''; LastSucceeded=$false; LastElapsedMs=$null; Context=[Collections.ArrayList]::new(); Turns=[Collections.ArrayList]::new()})
    Select-Conversation $i
}
function Open-Sessions {
    $panel=Get-DeskPart Sessions
    $panel.Children.Clear()
    for ($i=$book.Items.Count-1; $i -ge 0; $i--) {
        $b=[Windows.Controls.Button]::new()
        $b.Tag=$i
        $text=[Windows.Controls.TextBlock]::new()
        $text.Text=$book.Items[$i].Title
        $text.TextTrimming='CharacterEllipsis'
        $text.MaxWidth=198
        $b.Content=$text
        $b.HorizontalContentAlignment='Left'
        $b.Margin=[Windows.Thickness]::new(0,2,0,2)
        if ($i -eq $book.Index) {$b.Foreground=$lounge.Resources['Gold']}
        $b.Add_Click({ Select-Conversation ([int]$this.Tag) })
        [void]$panel.Children.Add($b)
    }
    (Get-DeskPart PlanShelf).Visibility='Collapsed'
    (Get-DeskPart MemoryShelf).Visibility='Collapsed'
    (Get-DeskPart BridgeShelf).Visibility='Collapsed'
    Close-EchoVoiceShelf
    (Get-DeskPart Shelf).Visibility='Visible'
}
function Send-Draft {
    if (!$draft.Text.Trim()) {return}
    Submit-Message $draft.Text.Trim()
    if (!$api.Blocked) {$draft.Clear()}
    [void]$draft.Focus()
}
$draft.Add_TextChanged({ (Get-DeskPart Prompt).Visibility=if ($draft.Text){'Collapsed'}else{'Visible'} })
$draft.Add_PreviewKeyDown({
    if ($_.Key -eq 'Return' -and [Windows.Input.Keyboard]::Modifiers -eq 'None') {
        $_.Handled=$true
        Send-Draft
    }
})
$window.Add_PreviewKeyDown({
    if ($_.Key -eq 'Escape') {
        Interrupt-EchoVoice -StopListening
        foreach ($key in 'Shelf','PlanShelf','MemoryShelf','BridgeShelf','VoiceShelf') {
            (Get-DeskPart $key).Visibility='Collapsed'
        }
    }
})
(Get-DeskPart LoungeHandle).Add_MouseLeftButtonDown({$window.DragMove()})
(Get-DeskPart New).Add_Click({New-Conversation})
(Get-DeskPart Post).Add_Click({Send-Draft})
(Get-DeskPart History).Add_Click({
    if ((Get-DeskPart Shelf).IsVisible) {(Get-DeskPart Shelf).Visibility='Collapsed'} else {Open-Sessions}
})
(Get-DeskPart DismissShelf).Add_Click({(Get-DeskPart Shelf).Visibility='Collapsed'})
(Get-DeskPart StagePick).Add_Click({
    $menu.PlacementTarget=(Get-DeskPart StagePick)
    $menu.Placement='Top'
    $menu.IsOpen=$true
})
(Get-DeskPart Film).Add_Click({$bg.Stopped=!$bg.Stopped; Update-Backdrop; Sync-Lounge})
(Get-DeskPart Change).Add_Click({Submit-Message '切换角色'})
(Get-DeskPart Commands).Add_Click({Submit-Message '帮助'})
(Get-DeskPart Study).Add_Click({Submit-Message '陪我学 C 语言'})
(Get-DeskPart Rest).Add_Click({Submit-Message '想休息一会儿'})
(Get-DeskPart TimerAction).Add_Click({
    if ($state.Deadline) {Toggle-FocusPause}
    else {Submit-Message "专注 $($ui.Minutes)"}
})
(Get-DeskPart Stop).Add_Click({Submit-Message '取消'})
(Get-DeskPart Min).Add_Click({$window.WindowState='Minimized'})
(Get-DeskPart Quit).Add_Click({$window.Close()})
(Get-DeskPart Zoom).Add_Click({Resize-Lounge (!$book.Large)})
(Get-DeskPart StationView).Add_Click({Set-Lounge $false})
$window.FindName('OpenLounge').Add_Click({Set-Lounge $true})
New-Conversation
