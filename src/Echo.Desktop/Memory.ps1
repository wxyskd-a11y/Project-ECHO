# User-managed long-term memory drawer and chat command wiring for Echo Desktop.
$memory=@{
    Path=Join-Path $env:LOCALAPPDATA 'EchoDesktop\memory.json'
    Store=$null
    EditingId=''
    ConfirmClear=$false
}
if ($TestUI) {
    $memory.Store=New-EchoMemoryStore
} else {
    $memory.Store=Read-EchoMemoryStore $memory.Path
}

function Save-EchoMemory {
    if (!$TestUI) {
        try { Write-EchoMemoryStore $memory.Path $memory.Store } catch {}
    }
    if (Get-Command Queue-EchoMemoryPushToAstrBot -ErrorAction SilentlyContinue) {
        Queue-EchoMemoryPushToAstrBot
    }
}

function Get-ActiveMemoryContext {
    if (!$memory.Store) { return '' }
    return (Format-EchoMemoryContext -Store $memory.Store -PersonaId $state.Persona.id)
}

function Set-MemoryFeedback([string]$Text='') {
    $fb=Get-DeskPart MemoryFeedback
    $fb.Text=$Text
    $fb.Visibility=if ($Text) {'Visible'} else {'Collapsed'}
}

function Reset-MemoryForm {
    $memory.EditingId=''
    (Get-DeskPart MemoryContent).Clear()
    (Get-DeskPart MemoryTag).Clear()
    (Get-DeskPart MemorySave).Content='保存'
    (Get-DeskPart MemoryCancelEdit).Visibility='Collapsed'
}

function Begin-MemoryEdit([string]$Id) {
    $item=Find-EchoMemoryItem $memory.Store $state.Persona.id $Id
    if (!$item) { return }
    $memory.EditingId=$item.Id
    $memory.ConfirmClear=$false
    (Get-DeskPart MemoryContent).Text=$item.Content
    (Get-DeskPart MemoryTag).Text=$item.Tag
    (Get-DeskPart MemorySave).Content='更新'
    (Get-DeskPart MemoryCancelEdit).Visibility='Visible'
    Set-MemoryFeedback ''
    Render-EchoMemoryShelf
    $box=Get-DeskPart MemoryContent
    $box.CaretIndex=$box.Text.Length
    [void]$box.Focus()
}

function Format-MemoryStamp([string]$Iso) {
    if (!$Iso) { return '' }
    try {
        return ([datetime]::Parse($Iso)).ToString('MM-dd HH:mm')
    } catch { return '' }
}

function Render-EchoMemoryShelf {
    $pidNow=$state.Persona.id
    $all=Get-EchoMemories $memory.Store $pidNow
    $query=(Get-DeskPart MemorySearch).Text.Trim()
    if ($query) { $shown=Get-EchoMemories $memory.Store $pidNow $query } else { $shown=$all }

    if ($memory.EditingId -and !(Find-EchoMemoryItem $memory.Store $pidNow $memory.EditingId)) {
        Reset-MemoryForm
    }

    (Get-DeskPart MemoryToggleText).Text=if ($all.Count -gt 0) {"记忆 · $($all.Count)"} else {'记忆'}
    (Get-DeskPart MemoryStats).Text="$($state.Persona.name) · $($all.Count) 条"
    (Get-DeskPart MemoryInjectApi).IsChecked=[bool]$memory.Store.InjectToModel

    $clearBtn=Get-DeskPart MemoryClear
    $clearBtn.IsEnabled=($all.Count -gt 0)
    $clearBtn.Content=if ($memory.ConfirmClear -and $all.Count -gt 0) {'确认清空？'} else {'清空'}
    $clearBtn.Foreground=if ($memory.ConfirmClear -and $all.Count -gt 0) {$lounge.Resources['Gold']} else {[Windows.Media.BrushConverter]::new().ConvertFromString('#988673')}

    $empty=Get-DeskPart MemoryEmpty
    if ($shown.Count -gt 0) {
        $empty.Visibility='Collapsed'
    } else {
        $empty.Visibility='Visible'
        $empty.Text=if ($query) {
            "在 $($state.Persona.name) 的记忆中没有找到「$query」。"
        } else {
            "$($state.Persona.name) 还没有长期记忆。可在上方添加，或直接输入「记住 我在学 C 语言」。"
        }
    }

    $panel=Get-DeskPart MemoryItems
    $panel.Children.Clear()
    $conv=[Windows.Media.BrushConverter]::new()
    $cardBg=$conv.ConvertFromString('#231E18')
    $cardBorder=$conv.ConvertFromString('#46382B')
    $editBorder=$conv.ConvertFromString('#E9A466')
    $muted=$conv.ConvertFromString('#8D7D6D')
    $tagBg=$conv.ConvertFromString('#33281E')
    $gold=$lounge.Resources['Gold']
    $paper=$lounge.Resources['Paper']

    foreach ($it in $shown) {
        $isEditing=($memory.EditingId -eq $it.Id)
        $card=[Windows.Controls.Border]::new()
        $card.Background=$cardBg
        $card.BorderBrush=if ($isEditing) {$editBorder} else {$cardBorder}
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

        $pinBtn=[Windows.Controls.Button]::new()
        $pinBtn.Content=if ($it.Pinned) {'★'} else {'☆'}
        $pinBtn.Foreground=if ($it.Pinned) {$gold} else {$muted}
        $pinBtn.FontSize=14
        $pinBtn.Padding=[Windows.Thickness]::new(5,2,5,2)
        $pinBtn.VerticalAlignment='Top'
        $pinBtn.ToolTip=if ($it.Pinned) {'取消置顶'} else {'置顶优先注入上下文'}
        $pinBtn.Tag=$it.Id
        $pinBtn.Add_Click({
            $memory.ConfirmClear=$false
            [void](Toggle-EchoMemoryPin $memory.Store $state.Persona.id ([string]$this.Tag))
            Save-EchoMemory
            Render-EchoMemoryShelf
        })
        [Windows.Controls.Grid]::SetColumn($pinBtn,0)
        [void]$grid.Children.Add($pinBtn)

        $info=[Windows.Controls.StackPanel]::new()
        $info.Margin=[Windows.Thickness]::new(5,1,6,0)
        $body=[Windows.Controls.TextBlock]::new()
        $body.Text=$it.Content
        $body.TextWrapping='Wrap'
        $body.FontSize=12.5
        $body.LineHeight=19
        $body.Foreground=$paper
        [void]$info.Children.Add($body)

        $metaRow=[Windows.Controls.StackPanel]::new()
        $metaRow.Orientation='Horizontal'
        $metaRow.Margin=[Windows.Thickness]::new(0,4,0,0)
        if ($it.Tag) {
            $tagPill=[Windows.Controls.Border]::new()
            $tagPill.Background=$tagBg
            $tagPill.CornerRadius=[Windows.CornerRadius]::new(4)
            $tagPill.Padding=[Windows.Thickness]::new(5,1,5,1)
            $tagPill.Margin=[Windows.Thickness]::new(0,0,6,0)
            $tagTxt=[Windows.Controls.TextBlock]::new()
            $tagTxt.Text=$it.Tag
            $tagTxt.FontSize=10.5
            $tagTxt.Foreground=$gold
            $tagPill.Child=$tagTxt
            [void]$metaRow.Children.Add($tagPill)
        }
        $stamp=[Windows.Controls.TextBlock]::new()
        $stamp.Text=Format-MemoryStamp $it.UpdatedAt
        $stamp.FontSize=10.5
        $stamp.FontFamily=[Windows.Media.FontFamily]::new('Consolas')
        $stamp.Foreground=$muted
        $stamp.VerticalAlignment='Center'
        [void]$metaRow.Children.Add($stamp)
        [void]$info.Children.Add($metaRow)

        [Windows.Controls.Grid]::SetColumn($info,1)
        [void]$grid.Children.Add($info)

        $acts=[Windows.Controls.StackPanel]::new()
        $acts.Orientation='Horizontal'
        $acts.VerticalAlignment='Top'

        $editBtn=[Windows.Controls.Button]::new()
        $editBtn.Content='改'
        $editBtn.FontSize=11
        $editBtn.Foreground=if ($isEditing) {$gold} else {$lounge.Resources['Faded']}
        $editBtn.Padding=[Windows.Thickness]::new(6,3,6,3)
        $editBtn.ToolTip='修改这条记忆'
        $editBtn.Tag=$it.Id
        $editBtn.Add_Click({ Begin-MemoryEdit ([string]$this.Tag) })
        [void]$acts.Children.Add($editBtn)

        $delBtn=[Windows.Controls.Button]::new()
        $delBtn.Content='×'
        $delBtn.FontSize=14
        $delBtn.Foreground=$muted
        $delBtn.Padding=[Windows.Thickness]::new(6,1,6,1)
        $delBtn.ToolTip='删除这条记忆'
        $delBtn.Tag=$it.Id
        $delBtn.Add_Click({
            $idToDel=[string]$this.Tag
            $memory.ConfirmClear=$false
            if ($memory.EditingId -eq $idToDel) { Reset-MemoryForm }
            [void](Remove-EchoMemoryItem $memory.Store $state.Persona.id $idToDel)
            Save-EchoMemory
            Render-EchoMemoryShelf
        })
        [void]$acts.Children.Add($delBtn)

        [Windows.Controls.Grid]::SetColumn($acts,2)
        [void]$grid.Children.Add($acts)

        $card.Child=$grid
        [void]$panel.Children.Add($card)
    }
}

function Save-MemoryFromForm {
    $contentBox=Get-DeskPart MemoryContent
    $tagBox=Get-DeskPart MemoryTag
    $memory.ConfirmClear=$false
    try {
        $rawContent=$contentBox.Text
        $rawTag=$tagBox.Text
        if (!$rawTag.Trim()) {
            $parsed=Split-EchoMemoryInput $rawContent
            if ($parsed.Tag) {
                $rawTag=$parsed.Tag
                $rawContent=$parsed.Content
            }
        }
        if ($memory.EditingId) {
            $updated=Update-EchoMemoryItem -Store $memory.Store -PersonaId $state.Persona.id -Id $memory.EditingId -Content $rawContent -Tag $rawTag
            if (!$updated) { throw '未找到待修改的记忆条目。' }
        } else {
            $item=New-EchoMemoryItem -PersonaId $state.Persona.id -Content $rawContent -Tag $rawTag
            [void](Add-EchoMemoryItem $memory.Store $item)
        }
        Save-EchoMemory
        Reset-MemoryForm
        Set-MemoryFeedback ''
        Render-EchoMemoryShelf
    } catch {
        Set-MemoryFeedback $_.Exception.Message
    }
}

function Try-HandleMemoryMessage([string]$Text) {
    $res=Invoke-EchoMemoryCommand $memory.Store $state.Persona $Text (Get-Date)
    if (!$res -or !$res.Handled) { return $false }
    if ($res.Changed) { Save-EchoMemory }
    $memory.ConfirmClear=$false
    Render-EchoMemoryShelf
    $state.Mood=if ($state.Deadline) {'focus'} else {'ready'}
    $state.Text=$res.Text
    Update-CompanionView
    Add-ConversationTurn $Text $true
    Add-ConversationTurn $state.Text $false '长期记忆'
    return $true
}

(Get-DeskPart MemorySearch).Add_TextChanged({
    (Get-DeskPart MemorySearchHint).Visibility=if ((Get-DeskPart MemorySearch).Text) {'Collapsed'} else {'Visible'}
    Render-EchoMemoryShelf
})
(Get-DeskPart MemoryContent).Add_TextChanged({
    (Get-DeskPart MemoryContentHint).Visibility=if ((Get-DeskPart MemoryContent).Text) {'Collapsed'} else {'Visible'}
})
(Get-DeskPart MemoryTag).Add_TextChanged({
    (Get-DeskPart MemoryTagHint).Visibility=if ((Get-DeskPart MemoryTag).Text) {'Collapsed'} else {'Visible'}
})
(Get-DeskPart MemoryContent).Add_PreviewKeyDown({
    if ($_.Key -eq 'Return' -and [Windows.Input.Keyboard]::Modifiers -eq 'None') {
        $_.Handled=$true
        Save-MemoryFromForm
    }
})
(Get-DeskPart MemoryTag).Add_PreviewKeyDown({
    if ($_.Key -eq 'Return') {
        $_.Handled=$true
        Save-MemoryFromForm
    }
})
(Get-DeskPart MemorySave).Add_Click({ Save-MemoryFromForm })
(Get-DeskPart MemoryCancelEdit).Add_Click({
    Reset-MemoryForm
    Set-MemoryFeedback ''
    Render-EchoMemoryShelf
})
(Get-DeskPart MemoryToggle).Add_Click({
    $shelf=Get-DeskPart MemoryShelf
    if ($shelf.IsVisible) {
        $shelf.Visibility='Collapsed'
    } else {
        (Get-DeskPart Shelf).Visibility='Collapsed'
        Close-EchoVoiceShelf
        (Get-DeskPart PlanShelf).Visibility='Collapsed'
        (Get-DeskPart BridgeShelf).Visibility='Collapsed'
        $memory.ConfirmClear=$false
        Set-MemoryFeedback ''
        Render-EchoMemoryShelf
        $shelf.Visibility='Visible'
        [void](Get-DeskPart MemoryContent).Focus()
    }
})
(Get-DeskPart DismissMemory).Add_Click({
    $memory.ConfirmClear=$false
    (Get-DeskPart MemoryShelf).Visibility='Collapsed'
})
(Get-DeskPart MemoryInjectApi).Add_Click({
    $memory.Store.InjectToModel=[bool](Get-DeskPart MemoryInjectApi).IsChecked
    Save-EchoMemory
})
(Get-DeskPart MemoryClear).Add_Click({
    $all=Get-EchoMemories $memory.Store $state.Persona.id
    if ($all.Count -eq 0) { return }
    if (!$memory.ConfirmClear) {
        $memory.ConfirmClear=$true
        Set-MemoryFeedback "再次点击「确认清空？」将删除 $($state.Persona.name) 的全部 $($all.Count) 条记忆。"
        Render-EchoMemoryShelf
        return
    }
    $memory.ConfirmClear=$false
    [void](Clear-EchoPersonaMemories $memory.Store $state.Persona.id)
    Reset-MemoryForm
    Save-EchoMemory
    Set-MemoryFeedback ''
    Render-EchoMemoryShelf
})
Render-EchoMemoryShelf
