# Pure core tests for Echo.Memory (CRUD, persona isolation, persistence, NL commands, context formatting).
. "$PSScriptRoot\..\src\Echo.Memory\Memory.ps1"
. "$PSScriptRoot\..\src\Echo.Core\ChatApi.ps1"

function Confirm-Memory($Condition,[string]$Name) {
    if (!$Condition) { throw "Memory core check failed: $Name" }
}

$now=[datetime]'2026-12-16T20:00:00'
$claude=[pscustomobject]@{id='claude'; name='Claude'}
$other=[pscustomobject]@{id='aria'; name='Aria'}

# Input validation & tag splitting
$split1=Split-EchoMemoryInput '#学习 正在复习指针'
Confirm-Memory ($split1.Tag -eq '学习' -and $split1.Content -eq '正在复习指针') 'prefix tag split'
$split2=Split-EchoMemoryInput '喜欢晚间专注 #偏好'
Confirm-Memory ($split2.Tag -eq '偏好' -and $split2.Content -eq '喜欢晚间专注') 'suffix tag split'

foreach ($badContent in '', '   ', ('a' * 301)) {
    $rej=$false; try { $null=New-EchoMemoryItem -PersonaId 'claude' -Content $badContent -Now $now } catch { $rej=$true }
    Confirm-Memory $rej 'reject invalid content'
}
$rejTag=$false; try { $null=New-EchoMemoryItem -PersonaId 'claude' -Content '有效内容' -Tag ('t' * 25) -Now $now } catch { $rejTag=$true }
Confirm-Memory $rejTag 'reject oversized tag'

# Per-persona isolation CRUD
$store=New-EchoMemoryStore
$m1=Add-EchoMemoryItem $store (New-EchoMemoryItem -PersonaId 'claude' -Content '正在备考计算机二级 C 语言' -Tag '学习' -Now $now)
$m2=Add-EchoMemoryItem $store (New-EchoMemoryItem -PersonaId 'claude' -Content '晚上九点后效率最高' -Tag '偏好' -Now $now.AddMinutes(1))
$mOther=Add-EchoMemoryItem $store (New-EchoMemoryItem -PersonaId 'aria' -Content '正在备考计算机二级 C 语言' -Tag '学习' -Now $now.AddMinutes(2))

Confirm-Memory ((Get-EchoMemories $store 'claude').Count -eq 2) 'claude memory count'
Confirm-Memory ((Get-EchoMemories $store 'aria').Count -eq 1) 'aria memory isolated'
Confirm-Memory ((Get-EchoMemories $store 'claude')[0].Id -eq $m2.Id) 'sorted newest first'

# Duplicate blocked within same persona, allowed across personas (already verified by $mOther)
$dupBlocked=$false
try { $null=Add-EchoMemoryItem $store (New-EchoMemoryItem -PersonaId 'claude' -Content '晚上九点后效率最高' -Now $now) } catch { $dupBlocked=$true }
Confirm-Memory $dupBlocked 'block duplicate within same persona'

# Cross-persona mutation strictly rejected
Confirm-Memory ($null -eq (Find-EchoMemoryItem $store 'aria' $m1.Id)) 'cannot find other persona memory'
Confirm-Memory ($null -eq (Update-EchoMemoryItem -Store $store -PersonaId 'aria' -Id $m1.Id -Content '篡改' -Now $now)) 'cannot update other persona memory'
Confirm-Memory ($null -eq (Remove-EchoMemoryItem $store 'aria' $m1.Id)) 'cannot delete other persona memory'
Confirm-Memory ((Find-EchoMemoryItem $store 'claude' $m1.Id).Content -eq '正在备考计算机二级 C 语言') 'claude memory intact'

# Pinning & search
[void](Toggle-EchoMemoryPin $store 'claude' $m1.Id $now.AddMinutes(3))
Confirm-Memory ((Get-EchoMemories $store 'claude')[0].Id -eq $m1.Id -and (Get-EchoMemories $store 'claude')[0].Pinned) 'pinned sorts first'
Confirm-Memory ((Get-EchoMemories $store 'claude' '指针').Count -eq 0) 'search miss'
Confirm-Memory ((Get-EchoMemories $store 'claude' '学习').Count -eq 1) 'search by tag'
Confirm-Memory ((Get-EchoMemories $store 'claude' '效率').Count -eq 1) 'search by content'

# Update content & tag
$upd=Update-EchoMemoryItem -Store $store -PersonaId 'claude' -Id $m1.Id -Content '正在练习 C 语言指针与结构体' -Tag '考试' -Now $now.AddMinutes(4)
Confirm-Memory ($upd.Content -eq '正在练习 C 语言指针与结构体' -and $upd.Tag -eq '考试') 'update content and tag'

# Context formatting & bounded budget + ChatApi integration
$ctxClaude=Format-EchoMemoryContext -Store $store -PersonaId 'claude'
Confirm-Memory ($ctxClaude.Contains('[考试] 正在练习 C 语言指针与结构体') -and $ctxClaude.Contains('晚上九点后效率最高') -and !$ctxClaude.Contains('aria')) 'context includes claude memories'
$ctxTiny=Format-EchoMemoryContext -Store $store -PersonaId 'claude' -MaxItems 1
Confirm-Memory ($ctxTiny.Contains('正在练习 C 语言指针与结构体') -and !$ctxTiny.Contains('晚上九点后效率最高')) 'context respects max items and prioritizes pinned'
$store.InjectToModel=$false
Confirm-Memory ((Format-EchoMemoryContext -Store $store -PersonaId 'claude') -eq '') 'context empty when injection disabled'
$store.InjectToModel=$true

$msgsNoMem=New-EchoMessages $claude '你好' @() '自定义 {persona}'
Confirm-Memory ($msgsNoMem[0].content.StartsWith('自定义 Claude') -and $msgsNoMem[0].content.Contains('日语') -and !$msgsNoMem[0].content.Contains('正在练习 C 语言指针与结构体')) 'custom Japanese prompt without memory'
$msgsWithMem=New-EchoMessages $claude '你好' @() '自定义 {persona}' $ctxClaude
Confirm-Memory ($msgsWithMem[0].content.StartsWith('自定义 Claude') -and $msgsWithMem[0].content.Contains('正在练习 C 语言指针与结构体')) 'chat messages append memory context'

# Persistence round-trip & corrupt recovery
$tmpMem=[IO.Path]::Combine([IO.Path]::GetTempPath(),"echo-memory-$([guid]::NewGuid()).json")
try {
    $store.InjectToModel=$false
    Write-EchoMemoryStore $tmpMem $store
    $reloaded=Read-EchoMemoryStore $tmpMem $now
    Confirm-Memory ($reloaded.InjectToModel -eq $false) 'persist inject flag'
    Confirm-Memory ((Get-EchoMemories $reloaded 'claude').Count -eq 2 -and (Get-EchoMemories $reloaded 'aria').Count -eq 1) 'persist per-persona items'
    Confirm-Memory ((Get-EchoMemories $reloaded 'claude')[0].Pinned -eq $true -and (Get-EchoMemories $reloaded 'claude')[0].Tag -eq '考试') 'persist pin and tag'

    # Natural language commands
    $rAdd=Invoke-EchoMemoryCommand $reloaded $claude '记住 #目标 本周完成 M3 长期记忆模块' $now.AddMinutes(5)
    Confirm-Memory ($rAdd.Handled -and $rAdd.Changed -and $rAdd.Item.Tag -eq '目标' -and $rAdd.Item.PersonaId -eq 'claude') 'nl add memory'

    $rList=Invoke-EchoMemoryCommand $reloaded $claude '查看记忆' $now.AddMinutes(6)
    Confirm-Memory ($rList.Handled -and !$rList.Changed -and $rList.Text.Contains('共 3 条') -and $rList.Text.Contains('本周完成 M3')) 'nl list memory'

    $rSearch=Invoke-EchoMemoryCommand $reloaded $claude '搜索记忆 M3' $now.AddMinutes(6)
    Confirm-Memory ($rSearch.Handled -and $rSearch.Text.Contains('本周完成 M3') -and !$rSearch.Text.Contains('效率最高')) 'nl search memory'

    $rUpd=Invoke-EchoMemoryCommand $reloaded $claude '修改记忆 2 本周完成 M3 并通过全部测试' $now.AddMinutes(7)
    Confirm-Memory ($rUpd.Handled -and $rUpd.Changed -and $rUpd.Item.Content -eq '本周完成 M3 并通过全部测试' -and $rUpd.Item.Tag -eq '目标') 'nl update memory keeps tag'

    $rPin=Invoke-EchoMemoryCommand $reloaded $claude '取消置顶记忆 1' $now.AddMinutes(8)
    Confirm-Memory ($rPin.Handled -and $rPin.Changed -and !$rPin.Item.Pinned) 'nl unpin memory'

    $rDelKw=Invoke-EchoMemoryCommand $reloaded $claude '删除记忆 效率最高' $now.AddMinutes(9)
    Confirm-Memory ($rDelKw.Handled -and $rDelKw.Changed -and (Get-EchoMemories $reloaded 'claude').Count -eq 2) 'nl delete by unique keyword'

    $rDelIdx=Invoke-EchoMemoryCommand $reloaded $claude '删除记忆 1' $now.AddMinutes(10)
    Confirm-Memory ($rDelIdx.Handled -and $rDelIdx.Changed -and (Get-EchoMemories $reloaded 'claude').Count -eq 1) 'nl delete by index'

    # Normal chat starting with 忘记 should NOT be captured as memory command
    $rNormal=Invoke-EchoMemoryCommand $reloaded $claude '忘记带伞了怎么办' $now.AddMinutes(11)
    Confirm-Memory ($null -eq $rNormal) 'do not hijack normal chat'

    # Two-step clear only clears active persona
    $rClearWarn=Invoke-EchoMemoryCommand $reloaded $claude '清空记忆' $now.AddMinutes(12)
    Confirm-Memory ($rClearWarn.Handled -and !$rClearWarn.Changed -and (Get-EchoMemories $reloaded 'claude').Count -eq 1) 'clear requires confirmation'
    $rClearDo=Invoke-EchoMemoryCommand $reloaded $claude '确认清空记忆' $now.AddMinutes(13)
    Confirm-Memory ($rClearDo.Handled -and $rClearDo.Changed -and (Get-EchoMemories $reloaded 'claude').Count -eq 0 -and (Get-EchoMemories $reloaded 'aria').Count -eq 1) 'clear isolated to active persona'

    # Corrupt file recovery
    [IO.File]::WriteAllText($tmpMem,'{not-valid-json',[Text.Encoding]::UTF8)
    $recovered=Read-EchoMemoryStore $tmpMem $now
    Confirm-Memory ($recovered.Items.Count -eq 0 -and $recovered.InjectToModel -eq $true) 'corrupt file falls back safely'
} finally {
    if (Test-Path -LiteralPath $tmpMem) { Remove-Item -LiteralPath $tmpMem }
}
'Memory core OK'
