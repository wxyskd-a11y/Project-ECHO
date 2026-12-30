# UI and mock-API integration tests for M3 Echo Memory drawer, chat commands and persona isolation.
function Check-MemoryUI($Condition,[string]$Name) {
    if (!$Condition) { throw "Memory UI check failed: $Name" }
}

Press-Control 'OpenLounge'
Press-Chat MemoryToggle
Check-MemoryUI ((Get-DeskPart MemoryShelf).IsVisible -and !(Get-DeskPart Shelf).IsVisible -and !(Get-DeskPart PlanShelf).IsVisible) 'open memory shelf'

# Add a memory through UI form (with tag)
(Get-DeskPart MemoryContent).Text='我正在复习数据结构与算法'
(Get-DeskPart MemoryTag).Text='学习'
Press-Chat MemorySave
Check-MemoryUI ((Get-EchoMemories $memory.Store $state.Persona.id).Count -eq 1 -and (Get-DeskPart MemoryToggleText).Text -eq '记忆 · 1') 'ui add memory'
Check-MemoryUI ((Get-DeskPart MemoryItems).Children.Count -eq 1) 'memory card rendered'

Press-Chat Change
Check-MemoryUI ((Get-EchoDefaultSystemPrompt $state.Persona).Contains('牧濑红莉栖')) 'Kurisu default prompt'
Check-MemoryUI ($state.Persona.id -eq 'kurisu' -and (Get-DeskPart MemoryItems).Children.Count -eq 0 -and (Get-DeskPart MemoryEmpty).IsVisible -and (Get-DeskPart MemoryToggleText).Text -eq '记忆') 'Kurisu shelf starts empty'
(Get-DeskPart MemoryContent).Text='周五讨论海马体实验'
Press-Chat MemorySave
Check-MemoryUI ((Get-DeskPart MemoryItems).Children.Count -eq 1 -and (Get-DeskPart MemoryItems).Children[0].Child.Children[1].Children[0].Text -eq '周五讨论海马体实验') 'only Kurisu card visible'
Press-Chat Change
Check-MemoryUI ((Get-EchoDefaultSystemPrompt $state.Persona).Contains('GPT 龙娘')) 'GPT default prompt'
Check-MemoryUI ($state.Persona.id -eq 'gpt' -and (Get-DeskPart MemoryItems).Children.Count -eq 0 -and (Get-DeskPart MemoryEmpty).IsVisible) 'GPT shelf starts empty'
(Get-DeskPart MemoryContent).Text='初雪夜里一起写完 Live2D 引擎'
Press-Chat MemorySave
Check-MemoryUI ((Get-DeskPart MemoryItems).Children.Count -eq 1 -and (Get-DeskPart MemoryItems).Children[0].Child.Children[1].Children[0].Text -eq '初雪夜里一起写完 Live2D 引擎') 'only GPT card visible'
Press-Chat Change
Check-MemoryUI ($state.Persona.id -eq 'claude' -and (Get-DeskPart MemoryItems).Children.Count -eq 1 -and (Get-DeskPart MemoryItems).Children[0].Child.Children[1].Children[0].Text -eq '我正在复习数据结构与算法') 'only Claude card restored'
Check-MemoryUI ((Get-EchoMemories $memory.Store 'kurisu')[0].Content -eq '周五讨论海马体实验' -and (Get-EchoMemories $memory.Store 'gpt')[0].Content -eq '初雪夜里一起写完 Live2D 引擎' -and !(Get-ActiveMemoryContext).Contains('海马体') -and !(Get-ActiveMemoryContext).Contains('初雪夜里')) 'Kurisu and GPT memories retained and excluded from Claude context'

# Seed an isolated memory for another persona and verify it never leaks into Claude's UI or context
[void](Add-EchoMemoryItem $memory.Store (New-EchoMemoryItem -PersonaId 'other-role' -Content '其他角色的私密记忆' -Tag '隐私'))
Render-EchoMemoryShelf
Check-MemoryUI ((Get-DeskPart MemoryItems).Children.Count -eq 1 -and (Get-DeskPart MemoryToggleText).Text -eq '记忆 · 1') 'persona isolation in UI'

# Search filter in UI
(Get-DeskPart MemorySearch).Text='不存在的词'
Check-MemoryUI ((Get-DeskPart MemoryItems).Children.Count -eq 0 -and (Get-DeskPart MemoryEmpty).IsVisible) 'search empty state'
(Get-DeskPart MemorySearch).Text='学习'
Check-MemoryUI ((Get-DeskPart MemoryItems).Children.Count -eq 1) 'search by tag in UI'
(Get-DeskPart MemorySearch).Text=''

# Edit memory in place via card Edit button
$memCard=(Get-DeskPart MemoryItems).Children[0]
$memActs=$memCard.Child.Children[2]
$editBtn=$memActs.Children[0]
$editBtn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
Check-MemoryUI ((Get-DeskPart MemorySave).Content -eq '更新' -and (Get-DeskPart MemoryCancelEdit).IsVisible) 'enter edit mode'
(Get-DeskPart MemoryContent).Text='我正在学习 C 语言与嵌入式开发'
Press-Chat MemorySave
Check-MemoryUI ((Get-EchoMemories $memory.Store $state.Persona.id)[0].Content -eq '我正在学习 C 语言与嵌入式开发' -and (Get-DeskPart MemorySave).Content -eq '保存') 'ui edit memory'

# Toggle pin button in UI
$memCard2=(Get-DeskPart MemoryItems).Children[0]
$pinBtn=$memCard2.Child.Children[0]
$pinBtn.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
Check-MemoryUI ((Get-EchoMemories $memory.Store $state.Persona.id)[0].Pinned -eq $true) 'ui toggle pin'

# Mutual exclusion across all three shelves
Press-Chat PlanToggle
Check-MemoryUI ((Get-DeskPart PlanShelf).IsVisible -and !(Get-DeskPart MemoryShelf).IsVisible) 'plan closes memory shelf'
Press-Chat MemoryToggle
Check-MemoryUI ((Get-DeskPart MemoryShelf).IsVisible -and !(Get-DeskPart PlanShelf).IsVisible) 'memory closes plan shelf'
Press-Chat History
Check-MemoryUI ((Get-DeskPart Shelf).IsVisible -and !(Get-DeskPart MemoryShelf).IsVisible) 'history closes memory shelf'
Press-Chat DismissShelf

# Chat natural-language commands (add / query / modify / delete)
$draft.Text='记住 #偏好 喜欢晚上 9 点后专注'
Press-Chat Post
Check-MemoryUI ((Get-EchoMemories $memory.Store $state.Persona.id).Count -eq 2 -and $state.Text.Contains('偏好')) 'chat add memory'
$draft.Text='查看记忆'
Press-Chat Post
Check-MemoryUI ($state.Text.Contains('嵌入式开发') -and $state.Text.Contains('晚上 9 点后专注') -and !$state.Text.Contains('其他角色的私密记忆')) 'chat list memory isolated'
$draft.Text='修改记忆 2 喜欢晚上 10 点后安静写代码'
Press-Chat Post
Check-MemoryUI ((Get-EchoMemories $memory.Store $state.Persona.id)[1].Content -eq '喜欢晚上 10 点后安静写代码') 'chat edit memory'

# Verify model API context injection + toggle using mock transport
$prevClient=$api.Client
$prevProfile=$api.Profile
$memMock=[EchoFixture]::new()
$memMock.Data='{"choices":[{"message":{"content":"明白，我记着呢。"}}]}'
$api.Client=[Net.Http.HttpClient]::new($memMock)
$api.Profile=New-EchoProfile -Address 'https://example.invalid/v1' -Model 'mem-demo' -Enabled $true -Stream $false
$api.Keys[$api.Profile.Endpoint]='mem-secret'
try {
    Press-Chat New
    Submit-Message '我平时几点写代码？'
    for ($n=0; $n -lt 60; $n++) {
        Receive-ModelReplies
        if (!$book.Items[$book.Index].Pending) { break }
        Wait-Ui 40
    }
    $sentWithMem=$memMock.Body | ConvertFrom-Json
    Check-MemoryUI ($sentWithMem.messages[0].content.Contains('喜欢晚上 10 点后安静写代码') -and !$sentWithMem.messages[0].content.Contains('其他角色的私密记忆')) 'api injects active persona memory only'

    # Disable injection via UI checkbox and verify memory is no longer sent
    Press-Chat MemoryToggle
    (Get-DeskPart MemoryInjectApi).IsChecked=$false
    (Get-DeskPart MemoryInjectApi).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    Check-MemoryUI ($memory.Store.InjectToModel -eq $false) 'ui disable memory injection'
    Press-Chat DismissMemory

    Press-Chat New
    Submit-Message '再次测试'
    for ($n=0; $n -lt 60; $n++) {
        Receive-ModelReplies
        if (!$book.Items[$book.Index].Pending) { break }
        Wait-Ui 40
    }
    $sentNoMem=$memMock.Body | ConvertFrom-Json
    Check-MemoryUI (!$sentNoMem.messages[0].content.Contains('喜欢晚上 10 点后安静写代码')) 'api omits memory when disabled'
} finally {
    $api.Client.Dispose()
    $api.Client=$prevClient
    $api.Profile=$prevProfile
    $memory.Store.InjectToModel=$true
    Render-EchoMemoryShelf
}

# Delete via chat & two-step clear in UI (keeps other persona intact)
$draft.Text='删除记忆 2'
Press-Chat Post
Check-MemoryUI ((Get-EchoMemories $memory.Store $state.Persona.id).Count -eq 1) 'chat delete memory'

Press-Chat MemoryToggle
Press-Chat MemoryClear
Check-MemoryUI ($memory.ConfirmClear -and (Get-EchoMemories $memory.Store $state.Persona.id).Count -eq 1) 'ui clear step 1 confirms'
Press-Chat MemoryClear
Check-MemoryUI (!$memory.ConfirmClear -and (Get-EchoMemories $memory.Store $state.Persona.id).Count -eq 0 -and (Get-EchoMemories $memory.Store 'other-role').Count -eq 1) 'ui clear step 2 clears only current persona'
Press-Chat DismissMemory
Press-Chat StationView
'Memory UI OK'
