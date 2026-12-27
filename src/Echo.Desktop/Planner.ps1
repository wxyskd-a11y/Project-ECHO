# Daily focus planner drawer and proactive companion wiring for Echo Desktop.
$planner=@{
    PlanPath=Join-Path $env:LOCALAPPDATA 'EchoDesktop\plan.json'
    ProactivePath=Join-Path $env:LOCALAPPDATA 'EchoDesktop\proactive.json'
    Store=$null
    Proactive=$null
    LastTickCheck=[datetime]::MinValue
}
if ($TestUI) {
    $planner.Store=New-EchoPlanStore
    $planner.Proactive=New-EchoProactiveState
} else {
    $planner.Store=Read-EchoPlanStore $planner.PlanPath
    $planner.Proactive=Read-EchoProactiveConfig $planner.ProactivePath
}

function Save-EchoPlanner {
    if (!$TestUI) {
        try { Write-EchoPlanStore $planner.PlanPath $planner.Store } catch {}
    }
}

function Save-EchoProactive {
    if (!$TestUI) {
        try { Write-EchoProactiveConfig $planner.ProactivePath $planner.Proactive } catch {}
    }
}

function Set-PlanFeedback([string]$Text='') {
    $fb=Get-DeskPart PlanFeedback
    $fb.Text=$Text
    $fb.Visibility=if ($Text) {'Visible'} else {'Collapsed'}
}

function Sync-ProactiveControls {
    $mode=$planner.Proactive.Mode
    $gold=$lounge.Resources['Gold']
    $faded=$lounge.Resources['Faded']
    $activeBg=[Windows.Media.BrushConverter]::new().ConvertFromString('#362A1F')
    $idleBg=[Windows.Media.Brushes]::Transparent
    foreach ($pair in @(@('ProSilent','silent'),@('ProGentle','gentle'),@('ProActive','active'))) {
        $btn=Get-DeskPart $pair[0]
        $selected=($mode -eq $pair[1])
        $btn.Foreground=if ($selected) {$gold} else {$faded}
        $btn.BorderBrush=if ($selected) {$gold} else {[Windows.Media.Brushes]::Transparent}
        $btn.Background=if ($selected) {$activeBg} else {$idleBg}
    }
    (Get-DeskPart ProUseApi).IsChecked=[bool]$planner.Proactive.UseApi
    (Get-DeskPart ProQuiet).Text="免打扰 $($planner.Proactive.QuietStart)–$($planner.Proactive.QuietEnd)"
}

function Start-PlanFocus([string]$PlanId) {
    $item=Find-EchoPlanItem $planner.Store $PlanId
    if (!$item) { return }
    if ($state.Deadline) {
        Set-PlanFeedback '当前已有进行中的专注计时，请先结束或等待完成。'
        return
    }
    $planner.Store.ActivePlanId=$item.Id
    $ui.Minutes=$item.Minutes
    Touch-EchoUserActivity $planner.Proactive
    Set-PlanFeedback ''
    (Get-DeskPart PlanShelf).Visibility='Collapsed'
    Submit-Message "专注 $($item.Minutes)"
    Render-EchoPlanShelf
}

function Render-EchoPlanShelf {
    $today=Get-EchoTodayPlans $planner.Store (Get-Date)
    $doneCount=@($today | Where-Object {$_.Done}).Count
    $pendingCount=$today.Count - $doneCount
    (Get-DeskPart PlanToggleText).Text=if ($pendingCount -gt 0) {"计划 · $pendingCount"} else {'计划'}
    (Get-DeskPart PlanStats).Text="今日 $doneCount / $($today.Count)"
    (Get-DeskPart PlanEmpty).Visibility=if ($today.Count -gt 0) {'Collapsed'} else {'Visible'}

    $panel=Get-DeskPart PlanItems
    $panel.Children.Clear()
    $cardBg=[Windows.Media.BrushConverter]::new().ConvertFromString('#231E18')
    $cardBorder=[Windows.Media.BrushConverter]::new().ConvertFromString('#46382B')
    $activeBorder=[Windows.Media.BrushConverter]::new().ConvertFromString('#E9A466')
    $muted=[Windows.Media.BrushConverter]::new().ConvertFromString('#8D7D6D')
    $gold=$lounge.Resources['Gold']
    $paper=$lounge.Resources['Paper']
    $faded=$lounge.Resources['Faded']

    foreach ($it in $today) {
        $isActive=($planner.Store.ActivePlanId -eq $it.Id -and $null -ne $state.Deadline)
        $card=[Windows.Controls.Border]::new()
        $card.Background=$cardBg
        $card.BorderBrush=if ($isActive) {$activeBorder} else {$cardBorder}
        $card.BorderThickness=[Windows.Thickness]::new(1)
        $card.CornerRadius=[Windows.CornerRadius]::new(8)
        $card.Padding=[Windows.Thickness]::new(8,7,8,7)
        $card.Margin=[Windows.Thickness]::new(0,0,0,8)

        $grid=[Windows.Controls.Grid]::new()
        $c0=[Windows.Controls.ColumnDefinition]::new(); $c0.Width=[Windows.GridLength]::Auto
        $c1=[Windows.Controls.ColumnDefinition]::new(); $c1.Width=[Windows.GridLength]::new(1,[Windows.GridUnitType]::Star)
        $c2=[Windows.Controls.ColumnDefinition]::new(); $c2.Width=[Windows.GridLength]::Auto
        [void]$grid.ColumnDefinitions.Add($c0)
        [void]$grid.ColumnDefinitions.Add($c1)
        [void]$grid.ColumnDefinitions.Add($c2)

        $chk=[Windows.Controls.Button]::new()
        $chk.Content=if ($it.Done) {'✓'} else {'○'}
        $chk.Foreground=if ($it.Done) {$gold} else {$faded}
        $chk.FontSize=15
        $chk.Padding=[Windows.Thickness]::new(6,2,6,2)
        $chk.VerticalAlignment='Center'
        $chk.ToolTip=if ($it.Done) {'标记为未完成'} else {'标记为已完成'}
        $chk.Tag=$it.Id
        $chk.Add_Click({
            Touch-EchoUserActivity $planner.Proactive
            [void](Toggle-EchoPlanDone $planner.Store ([string]$this.Tag))
            Save-EchoPlanner
            Render-EchoPlanShelf
        })
        [Windows.Controls.Grid]::SetColumn($chk,0)
        [void]$grid.Children.Add($chk)

        $info=[Windows.Controls.StackPanel]::new()
        $info.Margin=[Windows.Thickness]::new(6,0,6,0)
        $info.VerticalAlignment='Center'
        $title=[Windows.Controls.TextBlock]::new()
        $title.Text=$it.Title
        $title.TextWrapping='Wrap'
        $title.FontSize=13
        $title.Foreground=if ($it.Done) {$muted} else {$paper}
        if ($it.Done) { $title.TextDecorations=[Windows.TextDecorations]::Strikethrough }
        [void]$info.Children.Add($title)

        $sub=[Windows.Controls.TextBlock]::new()
        $timeTag=if ($it.Time) {$it.Time} else {'不限时'}
        $subText="$timeTag · $($it.Minutes) 分钟"
        if ($isActive) { $subText+=' · 专注中' }
        $sub.Text=$subText
        $sub.FontSize=11
        $sub.FontFamily=[Windows.Media.FontFamily]::new('Consolas')
        $sub.Foreground=if ($isActive) {$gold} else {$muted}
        $sub.Margin=[Windows.Thickness]::new(0,2,0,0)
        [void]$info.Children.Add($sub)
        [Windows.Controls.Grid]::SetColumn($info,1)
        [void]$grid.Children.Add($info)

        $acts=[Windows.Controls.StackPanel]::new()
        $acts.Orientation='Horizontal'
        $acts.VerticalAlignment='Center'
        if (!$it.Done) {
            $play=[Windows.Controls.Button]::new()
            $play.Content='▶'
            $play.FontSize=11
            $play.Foreground=$gold
            $play.Padding=[Windows.Thickness]::new(7,4,7,4)
            $play.ToolTip="以此计划开启 $($it.Minutes) 分钟专注"
            $play.Tag=$it.Id
            $play.Add_Click({ Start-PlanFocus ([string]$this.Tag) })
            [void]$acts.Children.Add($play)
        }
        $del=[Windows.Controls.Button]::new()
        $del.Content='×'
        $del.FontSize=14
        $del.Foreground=$muted
        $del.Padding=[Windows.Thickness]::new(7,2,7,2)
        $del.ToolTip='删除这条计划'
        $del.Tag=$it.Id
        $del.Add_Click({
            Touch-EchoUserActivity $planner.Proactive
            [void](Remove-EchoPlanItem $planner.Store ([string]$this.Tag))
            Save-EchoPlanner
            Render-EchoPlanShelf
        })
        [void]$acts.Children.Add($del)
        [Windows.Controls.Grid]::SetColumn($acts,2)
        [void]$grid.Children.Add($acts)

        $card.Child=$grid
        [void]$panel.Children.Add($card)
    }
    Sync-ProactiveControls
}

function Add-PlanFromForm {
    $titleBox=Get-DeskPart PlanTitle
    $timeBox=Get-DeskPart PlanTime
    $minBox=Get-DeskPart PlanMinutes
    try {
        $item=New-EchoPlanItem -Title $titleBox.Text -Time $timeBox.Text -Minutes $minBox.Text
        [void](Add-EchoPlanItem $planner.Store $item)
        Save-EchoPlanner
        Touch-EchoUserActivity $planner.Proactive
        $titleBox.Clear()
        $timeBox.Clear()
        $minBox.Text='25'
        Set-PlanFeedback ''
        Render-EchoPlanShelf
    } catch {
        Set-PlanFeedback $_.Exception.Message
    }
}

function Try-HandlePlanMessage([string]$Text) {
    $res=Invoke-EchoPlanCommand $planner.Store $Text (Get-Date)
    if (!$res -or !$res.Handled) { return $false }
    if ($res.Changed) { Save-EchoPlanner }
    Render-EchoPlanShelf
    $state.Mood=if ($state.Deadline) {'focus'} else {'ready'}
    $state.Text=$res.Text
    Update-CompanionView
    Add-ConversationTurn $Text $true
    Add-ConversationTurn $state.Text $false '今日计划'
    return $true
}

function Complete-ActivePlanIfAny {
    if (!$planner.Store.ActivePlanId) { return }
    $done=Complete-EchoPlanItem $planner.Store $planner.Store.ActivePlanId
    $planner.Store.ActivePlanId=''
    if ($done) {
        Save-EchoPlanner
        $state.Text="「$($done.Title)」专注完成！已自动勾选今日计划。$($state.Persona.finish)"
    }
    Render-EchoPlanShelf
}

function Invoke-ProactiveCheckIn($Trigger) {
    if (!$Trigger) { return }
    $tag=if ($Trigger.Kind -eq 'plan_due') {'计划提醒'} else {'主动陪伴'}
    if ($planner.Proactive.UseApi -and $api.Profile.Enabled -and !$book.Items[$book.Index].Pending) {
        Start-ProactiveModelReply $Trigger.ApiPrompt $Trigger.Text
    } else {
        $state.Text=$Trigger.Text
        $window.FindName('Reply').Text=$state.Text
        $window.FindName('Dialogue').ScrollToTop()
        Add-ConversationTurn $state.Text $false $tag
        if (Get-Command Sync-EchoPetView -ErrorAction SilentlyContinue) { Sync-EchoPetView $state.Text }
        if ((Get-Variable -Name pet -ErrorAction SilentlyContinue) -and $pet.Active -and (Get-Command Speak-EchoReply -ErrorAction SilentlyContinue)) {
            Speak-EchoReply $state.Text
        }
    }
    if ($Trigger.Kind -eq 'plan_due') {
        Save-EchoPlanner
        Render-EchoPlanShelf
    }
    Show-Signal $true
}

function Step-EchoProactiveTick {
    $now=Get-Date
    if (($now - $planner.LastTickCheck).TotalMilliseconds -lt 950) { return }
    $planner.LastTickCheck=$now
    $busy=$false
    foreach ($s in $book.Items) {
        if ($s.Pending) { $busy=$true; break }
    }
    $trigger=Step-EchoProactiveEngine $planner.Proactive $planner.Store $state $now $busy
    if ($trigger) { Invoke-ProactiveCheckIn $trigger }
}

(Get-DeskPart PlanTitle).Add_TextChanged({ (Get-DeskPart PlanTitleHint).Visibility=if ((Get-DeskPart PlanTitle).Text) {'Collapsed'} else {'Visible'} })
(Get-DeskPart PlanTime).Add_TextChanged({ (Get-DeskPart PlanTimeHint).Visibility=if ((Get-DeskPart PlanTime).Text) {'Collapsed'} else {'Visible'} })
(Get-DeskPart PlanTitle).Add_PreviewKeyDown({
    if ($_.Key -eq 'Return') {
        $_.Handled=$true
        Add-PlanFromForm
    }
})
(Get-DeskPart PlanAdd).Add_Click({ Add-PlanFromForm })
(Get-DeskPart PlanToggle).Add_Click({
    $shelf=Get-DeskPart PlanShelf
    if ($shelf.IsVisible) {
        $shelf.Visibility='Collapsed'
    } else {
        (Get-DeskPart Shelf).Visibility='Collapsed'
        Close-EchoVoiceShelf
        (Get-DeskPart MemoryShelf).Visibility='Collapsed'
        (Get-DeskPart BridgeShelf).Visibility='Collapsed'
        Set-PlanFeedback ''
        Render-EchoPlanShelf
        $shelf.Visibility='Visible'
        [void](Get-DeskPart PlanTitle).Focus()
    }
})
(Get-DeskPart DismissPlan).Add_Click({ (Get-DeskPart PlanShelf).Visibility='Collapsed' })
(Get-DeskPart ProSilent).Add_Click({ Set-EchoProactiveMode $planner.Proactive 'silent'; Save-EchoProactive; Sync-ProactiveControls; if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence } })
(Get-DeskPart ProGentle).Add_Click({ Set-EchoProactiveMode $planner.Proactive 'gentle'; Save-EchoProactive; Sync-ProactiveControls; if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence } })
(Get-DeskPart ProActive).Add_Click({ Set-EchoProactiveMode $planner.Proactive 'active'; Save-EchoProactive; Sync-ProactiveControls; if (Get-Command Sync-CompanionPresence -ErrorAction SilentlyContinue) { Sync-CompanionPresence } })
(Get-DeskPart ProUseApi).Add_Click({
    $planner.Proactive.UseApi=[bool](Get-DeskPart ProUseApi).IsChecked
    Save-EchoProactive
})
(Get-DeskPart ProPing).Add_Click({
    $trigger=Get-EchoProactiveCheckIn $planner.Proactive $planner.Store $state.Persona (Get-Date) 'manual'
    (Get-DeskPart PlanShelf).Visibility='Collapsed'
    Invoke-ProactiveCheckIn $trigger
})
Render-EchoPlanShelf
