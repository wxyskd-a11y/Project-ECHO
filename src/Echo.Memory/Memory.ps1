# User-managed long-term memory with per-persona isolation and local JSON persistence. No WPF dependency.
Set-StrictMode -Version Latest

function Resolve-EchoMemoryPersonaId([string]$PersonaId) {
    $clean=if ($null -eq $PersonaId) {''} else {$PersonaId.Trim()}
    if (!$clean -or $clean.Length -gt 64 -or $clean -match '[\x00-\x1f\s]') {
        throw '角色标识无效，无法读写长期记忆。'
    }
    return $clean
}

function Resolve-EchoMemoryTag([string]$Tag) {
    if ($null -eq $Tag) { return '' }
    $clean=($Tag.Trim() -replace '^#+','' -replace '\s+',' ').Trim()
    if ($clean.Length -gt 24 -or $clean -match '[\x00-\x1f]') {
        throw '记忆标签最多 24 个字符，且不能包含控制字符。'
    }
    return $clean
}

function Resolve-EchoMemoryContent([string]$Content) {
    if ($null -eq $Content) { throw '请填写 1 到 300 字以内的记忆内容。' }
    $clean=($Content.Trim() -replace '[\r\n]+',' ' -replace '\s+',' ').Trim()
    if (!$clean -or $clean.Length -gt 300 -or $clean -match '[\x00-\x1f]') {
        throw '请填写 1 到 300 字以内的记忆内容。'
    }
    return $clean
}

function Split-EchoMemoryInput([string]$Raw) {
    $text=if ($null -eq $Raw) {''} else {$Raw.Trim()}
    $tag=''
    if ($text -match '^#(?<tag>[^\s#]{1,24})\s+(?<body>.+)$') {
        $tag=$Matches['tag']
        $text=$Matches['body'].Trim()
    } elseif ($text -match '^(?<body>.+?)\s+#(?<tag>[^\s#]{1,24})$') {
        $tag=$Matches['tag']
        $text=$Matches['body'].Trim()
    }
    return [pscustomobject]@{ Tag=$tag; Content=$text }
}

function Resolve-EchoMemorySource([string]$Source) {
    if ($null -eq $Source) { return '' }
    $clean=$Source.Trim()
    if ($clean.Length -gt 160 -or $clean -match '[\x00-\x1f\s]') {
        throw '记忆来源标识无效。'
    }
    return $clean
}

function New-EchoMemoryItem {
    param(
        [Parameter(Mandatory)][string]$PersonaId,
        [Parameter(Mandatory)][string]$Content,
        [string]$Tag='',
        [bool]$Pinned=$false,
        [string]$Id='',
        [string]$CreatedAt='',
        [string]$UpdatedAt='',
        [string]$Source='',
        [datetime]$Now=(Get-Date)
    )
    $pidClean=Resolve-EchoMemoryPersonaId $PersonaId
    $body=Resolve-EchoMemoryContent $Content
    $tagClean=Resolve-EchoMemoryTag $Tag
    $sourceClean=Resolve-EchoMemorySource $Source
    $stamp=$Now.ToString('yyyy-MM-ddTHH:mm:ss')
    $created=if ($CreatedAt -and $CreatedAt.Trim()) { $CreatedAt.Trim() } else { $stamp }
    $updated=if ($UpdatedAt -and $UpdatedAt.Trim()) { $UpdatedAt.Trim() } else { $created }
    $itemId=if ($Id -and $Id.Trim()) { $Id.Trim() } else { [guid]::NewGuid().ToString('N').Substring(0,8) }
    return [pscustomobject]@{
        Id=$itemId
        PersonaId=$pidClean
        Content=$body
        Tag=$tagClean
        Pinned=[bool]$Pinned
        Source=$sourceClean
        CreatedAt=$created
        UpdatedAt=$updated
    }
}

function New-EchoMemoryStore {
    param([bool]$InjectToModel=$true)
    return [pscustomobject]@{
        Version=1
        InjectToModel=[bool]$InjectToModel
        Items=[Collections.ArrayList]::new()
    }
}

function Sort-EchoMemoryItems($Store) {
    $ordered=@($Store.Items | Sort-Object `
        @{Expression={if ($_.Pinned) {0} else {1}}}, `
        @{Expression={$_.UpdatedAt}; Descending=$true}, `
        @{Expression={$_.CreatedAt}; Descending=$true}, `
        @{Expression={$_.Id}})
    $Store.Items.Clear()
    foreach ($it in $ordered) { [void]$Store.Items.Add($it) }
}

function Get-EchoMemories($Store,[string]$PersonaId,[string]$Query='') {
    $pidClean=Resolve-EchoMemoryPersonaId $PersonaId
    $kw=if ($null -eq $Query) {''} else {$Query.Trim()}
    $list=[Collections.ArrayList]::new()
    foreach ($item in $Store.Items) {
        if ($item.PersonaId -ne $pidClean) { continue }
        if ($kw) {
            $hitContent=$item.Content.IndexOf($kw,[StringComparison]::OrdinalIgnoreCase) -ge 0
            $hitTag=$item.Tag -and $item.Tag.IndexOf($kw,[StringComparison]::OrdinalIgnoreCase) -ge 0
            if (!$hitContent -and !$hitTag) { continue }
        }
        [void]$list.Add($item)
    }
    return ,$list
}

function Find-EchoMemoryItem($Store,[string]$PersonaId,[string]$Id) {
    if (!$Id) { return $null }
    $pidClean=Resolve-EchoMemoryPersonaId $PersonaId
    foreach ($item in $Store.Items) {
        if ($item.PersonaId -eq $pidClean -and $item.Id -eq $Id) { return $item }
    }
    return $null
}

function Find-EchoMemoryBySource($Store,[string]$PersonaId,[string]$Source) {
    if (!$Source) { return $null }
    $pidClean=Resolve-EchoMemoryPersonaId $PersonaId
    foreach ($item in $Store.Items) {
        $src=if ($item.PSObject.Properties['Source'] -and $null -ne $item.Source) { [string]$item.Source } else { '' }
        if ($item.PersonaId -eq $pidClean -and $src -eq $Source) { return $item }
    }
    return $null
}

function Add-EchoMemoryItem($Store,$Item) {
    $existing=Get-EchoMemories $Store $Item.PersonaId
    if ($existing.Count -ge 200) {
        throw '当前角色的长期记忆已达上限（200 条），请先清理旧记忆。'
    }
    if ($Store.Items.Count -ge 500) {
        throw '全部长期记忆已达上限（500 条），请先清理旧记忆。'
    }
    foreach ($it in $existing) {
        if ($it.Content.Equals($Item.Content,[StringComparison]::OrdinalIgnoreCase)) {
            throw '这条记忆已经保存过了，如需调整可直接修改。'
        }
    }
    [void]$Store.Items.Add($Item)
    Sort-EchoMemoryItems $Store
    return $Item
}

function Update-EchoMemoryItem {
    param(
        $Store,
        [Parameter(Mandatory)][string]$PersonaId,
        [Parameter(Mandatory)][string]$Id,
        [string]$Content='',
        [string]$Tag='',
        $Pinned=$null,
        [datetime]$Now=(Get-Date)
    )
    $item=Find-EchoMemoryItem $Store $PersonaId $Id
    if (!$item) { return $null }
    $newContent=if ($PSBoundParameters.ContainsKey('Content')) { Resolve-EchoMemoryContent $Content } else { $item.Content }
    $newTag=if ($PSBoundParameters.ContainsKey('Tag')) { Resolve-EchoMemoryTag $Tag } else { $item.Tag }
    $newPinned=if ($PSBoundParameters.ContainsKey('Pinned') -and $null -ne $Pinned) { [bool]$Pinned } else { $item.Pinned }
    foreach ($other in (Get-EchoMemories $Store $PersonaId)) {
        if ($other.Id -ne $item.Id -and $other.Content.Equals($newContent,[StringComparison]::OrdinalIgnoreCase)) {
            throw '当前角色下已存在相同内容的记忆。'
        }
    }
    $item.Content=$newContent
    $item.Tag=$newTag
    $item.Pinned=$newPinned
    $item.UpdatedAt=$Now.ToString('yyyy-MM-ddTHH:mm:ss')
    Sort-EchoMemoryItems $Store
    return $item
}

function Toggle-EchoMemoryPin($Store,[string]$PersonaId,[string]$Id,[datetime]$Now=(Get-Date)) {
    $item=Find-EchoMemoryItem $Store $PersonaId $Id
    if (!$item) { return $null }
    return Update-EchoMemoryItem -Store $Store -PersonaId $PersonaId -Id $Id -Pinned (!$item.Pinned) -Now $Now
}

function Remove-EchoMemoryItem($Store,[string]$PersonaId,[string]$Id) {
    $pidClean=Resolve-EchoMemoryPersonaId $PersonaId
    for ($i=0; $i -lt $Store.Items.Count; $i++) {
        $it=$Store.Items[$i]
        if ($it.PersonaId -eq $pidClean -and $it.Id -eq $Id) {
            $Store.Items.RemoveAt($i)
            return $it
        }
    }
    return $null
}

function Clear-EchoPersonaMemories($Store,[string]$PersonaId) {
    $pidClean=Resolve-EchoMemoryPersonaId $PersonaId
    $removed=0
    for ($i=$Store.Items.Count-1; $i -ge 0; $i--) {
        if ($Store.Items[$i].PersonaId -eq $pidClean) {
            $Store.Items.RemoveAt($i)
            $removed++
        }
    }
    return $removed
}

function Read-EchoMemoryStore([string]$Path,[datetime]$Now=(Get-Date)) {
    $store=New-EchoMemoryStore
    if (!$Path -or !(Test-Path -LiteralPath $Path)) { return $store }
    try {
        $raw=Get-Content -LiteralPath $Path -Encoding UTF8 -Raw | ConvertFrom-Json
        if ($raw -and $raw.PSObject.Properties['InjectToModel']) {
            $store.InjectToModel=($raw.InjectToModel -eq $true)
        }
        if ($raw -and $raw.PSObject.Properties['Items'] -and $raw.Items) {
            foreach ($entry in @($raw.Items)) {
                try {
                    $pidVal=if ($entry.PSObject.Properties['PersonaId']) {[string]$entry.PersonaId} else {''}
                    $contentVal=if ($entry.PSObject.Properties['Content']) {[string]$entry.Content} else {''}
                    $tagVal=if ($entry.PSObject.Properties['Tag'] -and $null -ne $entry.Tag) {[string]$entry.Tag} else {''}
                    $pinVal=if ($entry.PSObject.Properties['Pinned']) {$entry.Pinned -eq $true} else {$false}
                    $idVal=if ($entry.PSObject.Properties['Id']) {[string]$entry.Id} else {''}
                    $createdVal=if ($entry.PSObject.Properties['CreatedAt']) {[string]$entry.CreatedAt} else {''}
                    $updatedVal=if ($entry.PSObject.Properties['UpdatedAt']) {[string]$entry.UpdatedAt} else {''}
                    $sourceVal=if ($entry.PSObject.Properties['Source'] -and $null -ne $entry.Source) {[string]$entry.Source} else {''}
                    $item=New-EchoMemoryItem -PersonaId $pidVal -Content $contentVal -Tag $tagVal -Pinned $pinVal -Id $idVal -CreatedAt $createdVal -UpdatedAt $updatedVal -Source $sourceVal -Now $Now
                    [void](Add-EchoMemoryItem $store $item)
                } catch {}
            }
            Sort-EchoMemoryItems $store
        }
    } catch {}
    return $store
}

function Write-EchoMemoryStore([string]$Path,$Store) {
    if (!$Path) { return }
    $items=@()
    foreach ($it in $Store.Items) {
        $srcVal=if ($it.PSObject.Properties['Source'] -and $null -ne $it.Source) { [string]$it.Source } else { '' }
        $items+=[ordered]@{
            Id=$it.Id
            PersonaId=$it.PersonaId
            Content=$it.Content
            Tag=$it.Tag
            Pinned=[bool]$it.Pinned
            Source=$srcVal
            CreatedAt=$it.CreatedAt
            UpdatedAt=$it.UpdatedAt
        }
    }
    $json=[ordered]@{
        Version=1
        InjectToModel=[bool]$Store.InjectToModel
        Items=$items
    } | ConvertTo-Json -Depth 4
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    $tmp="$Path.$([guid]::NewGuid()).tmp"
    try {
        [IO.File]::WriteAllText($tmp,$json,[Text.Encoding]::UTF8)
        if ([IO.File]::Exists($Path)) {[IO.File]::Replace($tmp,$Path,[System.Management.Automation.Language.NullString]::Value)}
        else {[IO.File]::Move($tmp,$Path)}
    } finally {
        if ([IO.File]::Exists($tmp)) {[IO.File]::Delete($tmp)}
    }
}

function Format-EchoMemoryContext {
    param(
        $Store,
        [Parameter(Mandatory)][string]$PersonaId,
        [int]$MaxItems=12,
        [int]$MaxChars=1500
    )
    if (!$Store -or !$Store.InjectToModel) { return '' }
    $items=Get-EchoMemories $Store $PersonaId
    if ($items.Count -eq 0) { return '' }
    $header='以下是用户主动保存并希望你记住的长期信息（按角色隔离，仅用于自然衔接对话，不要生硬复述）：'
    $lines=[Collections.Generic.List[string]]::new()
    [void]$lines.Add($header)
    $used=$header.Length
    $added=0
    foreach ($it in $items) {
        if ($added -ge $MaxItems) { break }
        $tagPrefix=if ($it.Tag) {"[$($it.Tag)] "} else {''}
        $line="- $tagPrefix$($it.Content)"
        if (($used + $line.Length + 1) -gt $MaxChars) { break }
        [void]$lines.Add($line)
        $used+=$line.Length + 1
        $added++
    }
    if ($added -eq 0) { return '' }
    return ($lines -join "`n")
}

function Format-EchoMemorySummary($Store,$Persona,[string]$Query='') {
    $all=Get-EchoMemories $Store $Persona.id
    if ($all.Count -eq 0) {
        return "$($Persona.name) 还没有保存长期记忆。可以点击顶部「记忆」，或直接输入「记住 我正在学 C 语言」。"
    }
    $kw=if ($null -eq $Query) {''} else {$Query.Trim()}
    $lines=[Collections.Generic.List[string]]::new()
    $matched=0
    if ($kw) {
        [void]$lines.Add("$($Persona.name) 的长期记忆中与「$kw」相关的记录：")
    } else {
        [void]$lines.Add("$($Persona.name) 的长期记忆（共 $($all.Count) 条，按角色隔离）：")
    }
    for ($i=0; $i -lt $all.Count; $i++) {
        $it=$all[$i]
        if ($kw) {
            $hitContent=$it.Content.IndexOf($kw,[StringComparison]::OrdinalIgnoreCase) -ge 0
            $hitTag=$it.Tag -and $it.Tag.IndexOf($kw,[StringComparison]::OrdinalIgnoreCase) -ge 0
            if (!$hitContent -and !$hitTag) { continue }
        }
        $pin=if ($it.Pinned) {'★ '} else {''}
        $tag=if ($it.Tag) {"[$($it.Tag)] "} else {''}
        [void]$lines.Add("$($i+1). $pin$tag$($it.Content)")
        $matched++
    }
    if ($kw -and $matched -eq 0) {
        return "在 $($Persona.name) 的长期记忆里没有找到包含「$kw」的记录。"
    }
    return ($lines -join "`n")
}

function Invoke-EchoMemoryCommand($Store,$Persona,[string]$Message,[datetime]$Now=(Get-Date)) {
    $text=if ($null -eq $Message) {''} else {$Message.Trim()}
    if (!$text) { return $null }

    # 1. Confirm clear current persona's memories
    if ($text -match '^确认(?:清空|清除)(?:当前|全部|所有)?(?:长期)?记忆$') {
        $count=Clear-EchoPersonaMemories $Store $Persona.id
        if ($count -eq 0) {
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='clear'; Text="$($Persona.name) 当前没有可清空的长期记忆。"}
        }
        return [pscustomobject]@{Handled=$true; Changed=$true; Action='clear'; Count=$count; Text="已清空 $($Persona.name) 的全部 $count 条长期记忆（其他角色不受影响）。"}
    }

    # 2. Request clear (requires explicit confirmation)
    if ($text -match '^(?:清空|清除)(?:当前|全部|所有)?(?:长期)?记忆$') {
        $count=(Get-EchoMemories $Store $Persona.id).Count
        if ($count -eq 0) {
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='clear_prompt'; Text="$($Persona.name) 当前还没有保存长期记忆。"}
        }
        return [pscustomobject]@{Handled=$true; Changed=$false; Action='clear_prompt'; Text="即将清空 $($Persona.name) 的 $count 条长期记忆且无法撤销。如确认，请输入「确认清空记忆」。"}
    }

    # 3. List memories
    if ($text -match '^(?:查看|打开|看下|看看|列出)?(?:我的|当前|全部)?(?:长期)?记忆(?:列表)?[？?]?$' -or
        $text -match '^你(?:还)?记得(?:我)?什么[？?]?$') {
        return [pscustomobject]@{Handled=$true; Changed=$false; Action='list'; Text=(Format-EchoMemorySummary $Store $Persona)}
    }

    # 4. Search memories
    if ($text -match '^(?:查询|搜索|查找|检索|查|找)\s*(?:长期)?记忆\s*[:：]?\s*(?<q>.+)$') {
        $q=$Matches['q'].Trim()
        return [pscustomobject]@{Handled=$true; Changed=$false; Action='search'; Query=$q; Text=(Format-EchoMemorySummary $Store $Persona $q)}
    }

    # 5. Pin / Unpin memory by 1-based index
    if ($text -match '^(?<op>取消置顶|置顶)\s*(?:长期)?记忆\s*(?:第)?\s*(?<idx>\d{1,3})\s*(?:条|项)?$') {
        $all=Get-EchoMemories $Store $Persona.id
        $idx=[int]$Matches['idx']-1
        $wantPin=($Matches['op'] -eq '置顶')
        if ($idx -ge 0 -and $idx -lt $all.Count) {
            $updated=Update-EchoMemoryItem -Store $Store -PersonaId $Persona.id -Id $all[$idx].Id -Pinned $wantPin -Now $Now
            $verb=if ($wantPin) {'已置顶'} else {'已取消置顶'}
            return [pscustomobject]@{Handled=$true; Changed=$true; Action='pin'; Item=$updated; Text="${verb}记忆：「$($updated.Content)」。"}
        }
        return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text='没有找到对应序号的长期记忆，输入「查看记忆」可核对序号。'}
    }

    # 6. Update memory by 1-based index
    if ($text -match '^(?:修改|更新|编辑|改一下|改)\s*(?:长期)?记忆\s*(?:第)?\s*(?<idx>\d{1,3})\s*(?:条|项)?\s*(?:(?:为|成|[:：]|->|=>)\s*|\s+)(?<body>.+)$') {
        $all=Get-EchoMemories $Store $Persona.id
        $idx=[int]$Matches['idx']-1
        $rawBody=$Matches['body'].Trim()
        if ($idx -lt 0 -or $idx -ge $all.Count) {
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text='没有找到对应序号的长期记忆，输入「查看记忆」可核对序号。'}
        }
        $parsed=Split-EchoMemoryInput $rawBody
        try {
            $target=$all[$idx]
            $tagToSet=if ($parsed.Tag) {$parsed.Tag} else {$target.Tag}
            $updated=Update-EchoMemoryItem -Store $Store -PersonaId $Persona.id -Id $target.Id -Content $parsed.Content -Tag $tagToSet -Now $Now
            $tagLabel=if ($updated.Tag) {" [$($updated.Tag)]"} else {''}
            return [pscustomobject]@{Handled=$true; Changed=$true; Action='update'; Item=$updated; Text="已更新记忆$tagLabel：「$($updated.Content)」。"}
        } catch {
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text=$_.Exception.Message}
        }
    }

    # 7. Delete memory by 1-based index
    if ($text -match '^(?:删除|移除|忘掉|忘记)\s*(?:长期)?记忆\s*(?:第)?\s*(?<idx>\d{1,3})\s*(?:条|项)?$' -or
        $text -match '^(?:删除|移除|忘掉|忘记)\s*(?:第)?\s*(?<idx>\d{1,3})\s*(?:条|项)(?:长期)?记忆$') {
        $all=Get-EchoMemories $Store $Persona.id
        $idx=[int]$Matches['idx']-1
        if ($idx -ge 0 -and $idx -lt $all.Count) {
            $removed=Remove-EchoMemoryItem $Store $Persona.id $all[$idx].Id
            return [pscustomobject]@{Handled=$true; Changed=$true; Action='remove'; Item=$removed; Text="已从 $($Persona.name) 的长期记忆中删除：「$($removed.Content)」。"}
        }
        return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text='没有找到对应序号的长期记忆，输入「查看记忆」可核对序号。'}
    }

    # 8. Delete memory by keyword (requires explicit "记忆" keyword to avoid capturing normal chat)
    if ($text -match '^(?:删除|移除|忘掉|忘记)\s*(?:长期)?记忆\s*[:：]?\s*(?<kw>.+)$') {
        $kw=$Matches['kw'].Trim()
        $all=Get-EchoMemories $Store $Persona.id
        $hits=[Collections.ArrayList]::new()
        for ($i=0; $i -lt $all.Count; $i++) {
            $it=$all[$i]
            if ($it.Content.IndexOf($kw,[StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                ($it.Tag -and $it.Tag.IndexOf($kw,[StringComparison]::OrdinalIgnoreCase) -ge 0)) {
                [void]$hits.Add([pscustomobject]@{Index=$i+1; Item=$it})
            }
        }
        if ($hits.Count -eq 0) {
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text="在 $($Persona.name) 的长期记忆里没有找到包含「$kw」的记录。"}
        }
        if ($hits.Count -eq 1) {
            $removed=Remove-EchoMemoryItem $Store $Persona.id $hits[0].Item.Id
            return [pscustomobject]@{Handled=$true; Changed=$true; Action='remove'; Item=$removed; Text="已从 $($Persona.name) 的长期记忆中删除：「$($removed.Content)」。"}
        }
        $lines=[Collections.Generic.List[string]]::new()
        [void]$lines.Add("找到 $($hits.Count) 条包含「$kw」的记忆，请用序号精准删除（例如「删除记忆 $($hits[0].Index)」）：")
        foreach ($h in $hits) {
            [void]$lines.Add("$($h.Index). $($h.Item.Content)")
        }
        return [pscustomobject]@{Handled=$true; Changed=$false; Action='ambiguous'; Text=($lines -join "`n")}
    }

    # 9. Save memory: 记住 / 记一下 / 保存记忆 / 添加记忆
    if ($text -match '^(?:请|帮我)?(?:记住|记一下|保存记忆|添加记忆|新增记忆)\s*[:：]?\s*(?<body>.+)$') {
        $rawBody=$Matches['body'].Trim()
        $parsed=Split-EchoMemoryInput $rawBody
        try {
            $item=New-EchoMemoryItem -PersonaId $Persona.id -Content $parsed.Content -Tag $parsed.Tag -Now $Now
            [void](Add-EchoMemoryItem $Store $item)
            $tagLabel=if ($item.Tag) {" [$($item.Tag)]"} else {''}
            return [pscustomobject]@{Handled=$true; Changed=$true; Action='add'; Item=$item; Text="已记住$tagLabel：「$($item.Content)」（仅保存在 $($Persona.name) 的长期记忆中）。"}
        } catch {
            return [pscustomobject]@{Handled=$true; Changed=$false; Action='error'; Text=$_.Exception.Message}
        }
    }

    return $null
}
