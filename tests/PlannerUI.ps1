# UI tests for the daily planner drawer, plan-linked focus completion, and proactive check-ins.
function Check-PlannerUI($Condition,[string]$Name) {
    if (!$Condition) { throw "Planner UI check failed: $Name" }
}

Press-Control 'OpenLounge'
Press-Chat PlanToggle
Check-PlannerUI ((Get-DeskPart PlanShelf).IsVisible -and !(Get-DeskPart Shelf).IsVisible) 'open plan shelf'

# Add a plan through UI form
(Get-DeskPart PlanTitle).Text='UI 测试专注任务'
(Get-DeskPart PlanTime).Text='21:15'
(Get-DeskPart PlanMinutes).Text='30'
Press-Chat PlanAdd
Check-PlannerUI ((Get-EchoTodayPlans $planner.Store (Get-Date)).Count -eq 1 -and (Get-DeskPart PlanToggleText).Text -eq '计划 · 1') 'ui add plan'
Check-PlannerUI ((Get-DeskPart PlanItems).Children.Count -eq 1) 'plan card rendered'

# Start focus directly from the plan card's play button
$card=(Get-DeskPart PlanItems).Children[0]
$actionsPanel=$card.Child.Children[2]
$playBtn=$actionsPanel.Children[0]
$playBtn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
Check-PlannerUI ($null -ne $state.Deadline -and $ui.Minutes -eq 30 -and $planner.Store.ActivePlanId -ne '') 'start focus from plan'
Check-PlannerUI (!(Get-DeskPart PlanShelf).IsVisible) 'shelf closes on focus start'

# Complete the focus timer and verify linked plan auto-completes
$timer.Start()
$state.Deadline=(Get-Date).AddMilliseconds(80)
Wait-Ui 420
$timer.Stop()
$plansNow=Get-EchoTodayPlans $planner.Store (Get-Date)
Check-PlannerUI ($plansNow[0].Done -and $state.Text.Contains('UI 测试专注任务') -and !$planner.Store.ActivePlanId) 'auto-complete linked plan'
Check-PlannerUI ((Get-DeskPart PlanToggleText).Text -eq '计划') 'badge clears when all done'

# Natural language plan command via chat
$draft.Text='安排 22:00 睡前阅读 15分钟'
Press-Chat Post
Check-PlannerUI ((Get-EchoTodayPlans $planner.Store (Get-Date)).Count -eq 2 -and $state.Text.Contains('睡前阅读')) 'chat add plan'

# Proactive mode toggle, visual action differentials, and manual ping check-in
Press-Chat PlanToggle
Press-Chat ProActive
Check-PlannerUI ($planner.Proactive.Mode -eq 'active' -and $presence.Profile.Mode -eq 'active' -and $presence.Profile.HaloOpacity -gt 0.6) 'proactive active differential'
Press-Chat ProSilent
Check-PlannerUI ($planner.Proactive.Mode -eq 'silent' -and $presence.Profile.Mode -eq 'silent' -and !$dustState.Moving -and $presence.Profile.HaloOpacity -lt 0.35) 'proactive silent differential'
Press-Chat ProGentle
Check-PlannerUI ($planner.Proactive.Mode -eq 'gentle' -and $presence.Profile.Mode -eq 'gentle') 'proactive gentle differential'
$tapsBefore=$presence.TapCount
Invoke-CompanionStageTap 'head'
Check-PlannerUI ($presence.TapCount -eq ($tapsBefore + 1) -and $state.Text -match '優しい手|触れた|なでたら') 'stage tap interaction'
$turnsBefore=$book.Items[$book.Index].Turns.Count
Press-Chat ProPing
Check-PlannerUI ($book.Items[$book.Index].Turns.Count -eq ($turnsBefore + 1) -and $state.Text.Contains('睡前阅读')) 'proactive ping mentions pending plan'
Check-PlannerUI (!(Get-DeskPart PlanShelf).IsVisible) 'shelf closes on ping'

# Mutual exclusion between History shelf and Plan shelf
Press-Chat PlanToggle
Press-Chat History
Check-PlannerUI ((Get-DeskPart Shelf).IsVisible -and !(Get-DeskPart PlanShelf).IsVisible) 'shelves mutually exclusive'
Press-Chat DismissShelf
Press-Chat StationView
'Planner UI OK'
