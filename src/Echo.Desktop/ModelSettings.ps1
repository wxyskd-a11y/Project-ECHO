# Local settings and presets store. Only non-secret fields are serialized; API keys stay in memory only.
function New-EmptyModelProfile {
    return [pscustomobject]@{
        Name=''; Endpoint=''; Model=''; Enabled=$false; Stream=$true
        SystemPrompt=''; Temperature=$null; TimeoutSec=60
    }
}

function Read-ModelProfileFromObject($Obj,[bool]$DefaultEnabled=$false) {
    $enabled=if ($Obj.PSObject.Properties['Enabled']) { $Obj.Enabled -eq $true } else { $DefaultEnabled }
    $stream=if ($Obj.PSObject.Properties['Stream']) { $Obj.Stream -ne $false } else { $true }
    $prompt=if ($Obj.PSObject.Properties['SystemPrompt'] -and $null -ne $Obj.SystemPrompt) { [string]$Obj.SystemPrompt } else { '' }
    $temp=if ($Obj.PSObject.Properties['Temperature']) { $Obj.Temperature } else { $null }
    $timeout=if ($Obj.PSObject.Properties['TimeoutSec'] -and $null -ne $Obj.TimeoutSec) { $Obj.TimeoutSec } else { 60 }
    $name=if ($Obj.PSObject.Properties['Name'] -and $null -ne $Obj.Name) { [string]$Obj.Name } else { '' }
    return New-EchoProfile -Address ([string]$Obj.Endpoint) -Model ([string]$Obj.Model) -Enabled $enabled -Stream $stream -SystemPrompt $prompt -Temperature $temp -TimeoutSec $timeout -Name $name
}

function Read-ModelSettings([string]$Path) {
    $empty=New-EmptyModelProfile
    try {
        if ($env:ECHO_API_BASE_URL) {
            $envStream=if ($env:ECHO_STREAM) { !($env:ECHO_STREAM -match '^(0|false|no|off)$') } else { $true }
            $envTemp=if ($env:ECHO_TEMPERATURE) { $env:ECHO_TEMPERATURE } else { $null }
            $envTimeout=if ($env:ECHO_TIMEOUT_SEC) { $env:ECHO_TIMEOUT_SEC } else { 60 }
            $envPrompt=if ($env:ECHO_SYSTEM_PROMPT) { $env:ECHO_SYSTEM_PROMPT } else { '' }
            $profile=New-EchoProfile -Address $env:ECHO_API_BASE_URL -Model $env:ECHO_MODEL -Enabled ($env:ECHO_CHAT_MODE -eq 'api') -Stream $envStream -SystemPrompt $envPrompt -Temperature $envTemp -TimeoutSec $envTimeout
        } elseif (Test-Path -LiteralPath $Path) {
            $file=Get-Content -LiteralPath $Path -Encoding UTF8 -Raw | ConvertFrom-Json
            $profile=Read-ModelProfileFromObject $file
        } else {return $empty}
        if (!$env:ECHO_API_KEY -and !([uri]$profile.Endpoint).IsLoopback) {$profile.Enabled=$false}
        return $profile
    } catch {return $empty}
}

function Read-ModelPresets([string]$Path) {
    $list=[Collections.ArrayList]::new()
    if (!(Test-Path -LiteralPath $Path)) { return ,$list }
    try {
        $file=Get-Content -LiteralPath $Path -Encoding UTF8 -Raw | ConvertFrom-Json
        if ($file -and $file.PSObject.Properties['Presets'] -and $file.Presets) {
            foreach ($entry in @($file.Presets)) {
                if ($list.Count -ge 20) { break }
                try {
                    $p=Read-ModelProfileFromObject $entry $false
                    if (!$p.Name) { $p.Name=$p.Model }
                    [void]$list.Add($p)
                } catch {}
            }
        }
    } catch {}
    return ,$list
}

function Write-ModelSettings([string]$Path,$Profile,$Presets=$null) {
    $presetItems=@()
    if ($null -ne $Presets) {
        foreach ($item in $Presets) {
            $presetItems+=[ordered]@{
                Name=$item.Name
                Endpoint=$item.Endpoint
                Model=$item.Model
                Stream=[bool]$item.Stream
                SystemPrompt=$item.SystemPrompt
                Temperature=$item.Temperature
                TimeoutSec=[int]$item.TimeoutSec
            }
        }
    }
    $stream=if ($Profile.PSObject.Properties['Stream']) { [bool]$Profile.Stream } else { $true }
    $prompt=if ($Profile.PSObject.Properties['SystemPrompt'] -and $null -ne $Profile.SystemPrompt) { [string]$Profile.SystemPrompt } else { '' }
    $temp=if ($Profile.PSObject.Properties['Temperature']) { $Profile.Temperature } else { $null }
    $timeout=if ($Profile.PSObject.Properties['TimeoutSec'] -and $Profile.TimeoutSec -gt 0) { [int]$Profile.TimeoutSec } else { 60 }
    $name=if ($Profile.PSObject.Properties['Name'] -and $null -ne $Profile.Name) { [string]$Profile.Name } else { '' }
    $json=[ordered]@{
        Name=$name
        Endpoint=$Profile.Endpoint
        Model=$Profile.Model
        Enabled=[bool]$Profile.Enabled
        Stream=$stream
        SystemPrompt=$prompt
        Temperature=$temp
        TimeoutSec=$timeout
        Presets=$presetItems
    } | ConvertTo-Json -Depth 5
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

$apiFile=Join-Path $env:LOCALAPPDATA 'EchoDesktop\model.json'
$api=@{
    Profile=New-EmptyModelProfile
    Presets=[Collections.ArrayList]::new()
    Keys=@{}
    Client=New-EchoClient
    Dialog=$null
    Probe=$null
    Timeout=0
    LoadingPreset=$false
}
if (!$TestUI) {
    $api.Profile=Read-ModelSettings $apiFile
    $api.Presets=Read-ModelPresets $apiFile
    # Never attach an environment credential to an address from an unrelated file.
    if (!$env:ECHO_API_BASE_URL -and $env:ECHO_API_KEY) {
        $api.Profile.Enabled=$false
    }
}
$api.KeyEndpoint=if (!$TestUI -and $env:ECHO_API_BASE_URL) {$api.Profile.Endpoint} else {''}
if ($api.KeyEndpoint -and $env:ECHO_API_KEY) {
    $api.Keys[$api.KeyEndpoint]=$env:ECHO_API_KEY
}

function Get-EchoMemoryKey([string]$Endpoint) {
    if (!$Endpoint) { return '' }
    if ($api.Keys.ContainsKey($Endpoint)) { return [string]$api.Keys[$Endpoint] }
    if ($Endpoint -ceq $api.KeyEndpoint -and $env:ECHO_API_KEY) { return [string]$env:ECHO_API_KEY }
    return ''
}

function Set-EchoMemoryKey([string]$Endpoint,[string]$Key) {
    if ($Endpoint -and $Key) {
        $api.Keys[$Endpoint]=$Key
        $api.KeyEndpoint=$Endpoint
        $env:ECHO_API_KEY=$Key
    }
}

function Get-ModelField([string]$Name) {return $api.Dialog.FindName($Name)}

function Update-AddressHint {
    $address=(Get-ModelField Address).Text
    $resolved=Get-ModelField Resolved
    $resolved.Text=try {Resolve-EchoEndpoint $address} catch {'示例 https://api.example.com/v1 或完整的 /chat/completions 地址'}
    $resolved.ToolTip=$resolved.Text
    (Get-ModelField KeyHint).Text=if (Get-EchoMemoryKey $resolved.Text) {
        '已配置，留空沿用此地址的密钥'
    } else {'本机无鉴权服务可留空'}
}

function Read-ModelForm([switch]$AllowMissingKey) {
    $online=[bool](Get-ModelField Online).IsChecked
    $stream=[bool](Get-ModelField StreamCheck).IsChecked
    $address=(Get-ModelField Address).Text
    $model=(Get-ModelField Model).Text
    $temp=(Get-ModelField TempBox).Text
    $timeout=(Get-ModelField TimeoutBox).Text
    $prompt=(Get-ModelField SystemPromptBox).Text
    $name=(Get-ModelField PresetName).Text
    $profile=New-EchoProfile -Address $address -Model $model -Enabled $online -Stream $stream -SystemPrompt $prompt -Temperature $temp -TimeoutSec $timeout -Name $name
    $key=(Get-ModelField Secret).Password.Trim()
    if (!$key) { $key=Get-EchoMemoryKey $profile.Endpoint }
    if (!$AllowMissingKey -and !$key -and !([uri]$profile.Endpoint).IsLoopback) {throw '请输入此地址的 API 密钥。更换地址时需要重新填写。'}
    if ($key -and $key -match '[^\x21-\x7e]') {throw '密钥中包含无效字符。'}
    return @{Profile=$profile; Key=$key}
}

function Sync-PresetPicker([string]$SelectName='') {
    $picker=Get-ModelField PresetList
    $api.LoadingPreset=$true
    try {
        $picker.Items.Clear()
        [void]$picker.Items.Add('（当前配置）')
        $chosen=0
        for ($i=0; $i -lt $api.Presets.Count; $i++) {
            $item=$api.Presets[$i]
            [void]$picker.Items.Add($item.Name)
            if ($SelectName -and $item.Name -ceq $SelectName) { $chosen=$i+1 }
        }
        $picker.SelectedIndex=$chosen
        (Get-ModelField DeletePreset).IsEnabled=($chosen -gt 0)
    } finally { $api.LoadingPreset=$false }
}

function Load-PresetIntoForm($Preset) {
    $api.LoadingPreset=$true
    try {
        (Get-ModelField Address).Text=$Preset.Endpoint
        (Get-ModelField Model).Text=$Preset.Model
        (Get-ModelField StreamCheck).IsChecked=($Preset.Stream -ne $false)
        (Get-ModelField TempBox).Text=if ($null -ne $Preset.Temperature) { [string]$Preset.Temperature } else { '' }
        (Get-ModelField TimeoutBox).Text=[string]$Preset.TimeoutSec
        (Get-ModelField SystemPromptBox).Text=$Preset.SystemPrompt
        (Get-ModelField PresetName).Text=$Preset.Name
        (Get-ModelField Secret).Clear()
        if ($Preset.Endpoint) { (Get-ModelField Online).IsChecked=$true }
        Update-AddressHint
    } finally { $api.LoadingPreset=$false }
}

function Save-CurrentPreset {
    $feedback=Get-ModelField Feedback
    try {
        $form=Read-ModelForm -AllowMissingKey
    } catch { $feedback.Text=$_.Exception.Message; return }
    $preset=$form.Profile
    $preset.Enabled=$false
    if (!$preset.Name) {
        $preset.Name=if ($preset.Model.Length -gt 40) { $preset.Model.Substring(0,40) } else { $preset.Model }
    }
    $replaced=$false
    for ($i=0; $i -lt $api.Presets.Count; $i++) {
        if ($api.Presets[$i].Name -ceq $preset.Name) {
            $api.Presets[$i]=$preset
            $replaced=$true
            break
        }
    }
    if (!$replaced) {
        if ($api.Presets.Count -ge 20) {
            $feedback.Text='最多保存 20 个配置预设，请先删除不需要的预设。'
            return
        }
        [void]$api.Presets.Add($preset)
    }
    if ($form.Key) { Set-EchoMemoryKey $preset.Endpoint $form.Key }
    try { Write-ModelSettings $apiFile $api.Profile $api.Presets }
    catch { $feedback.Text='无法保存预设，请检查本机配置目录的写入权限。'; return }
    (Get-ModelField PresetName).Text=$preset.Name
    Sync-PresetPicker $preset.Name
    Update-AddressHint
    $feedback.Text="已保存预设「$($preset.Name)」（不含密钥）。"
}

function Remove-SelectedPreset {
    $feedback=Get-ModelField Feedback
    $index=(Get-ModelField PresetList).SelectedIndex - 1
    if ($index -lt 0 -or $index -ge $api.Presets.Count) { return }
    $removed=$api.Presets[$index].Name
    $api.Presets.RemoveAt($index)
    try { Write-ModelSettings $apiFile $api.Profile $api.Presets }
    catch { $feedback.Text='无法更新本机配置文件。'; return }
    Sync-PresetPicker ''
    $feedback.Text="已删除预设「$removed」。"
}

function Set-ProbeBusy([bool]$Busy) {
    foreach ($name in 'Address','Model','Secret','Apply','Online','Offline','StreamCheck','TempBox','TimeoutBox','SystemPromptBox','PresetList','PresetName','SavePreset','ResetPrompt') {
        (Get-ModelField $name).IsEnabled=!$Busy
    }
    (Get-ModelField DeletePreset).IsEnabled=(!$Busy) -and ((Get-ModelField PresetList).SelectedIndex -gt 0)
    (Get-ModelField Probe).Content=if ($Busy) {'取消测试'}else{'测试连接'}
}

function Invoke-ModelProbe {
    $feedback=Get-ModelField Feedback
    if ($api.Probe) {
        Close-EchoRequest $api.Probe
        $api.Probe=$null
        Set-ProbeBusy $false
        $feedback.Text='测试已取消。'
        return
    }
    try {
        (Get-ModelField Online).IsChecked=$true
        $form=Read-ModelForm
        $api.Probe=Start-EchoRequest $api.Client $form.Profile $form.Key @(@{role='user';content='请只回复 OK。'}) 30000 -NoStream
        Set-ProbeBusy $true
        $feedback.Text='正在测试此地址和模型…'
    } catch {$feedback.Text=$_.Exception.Message}
}

function Apply-ModelSettings {
    $feedback=Get-ModelField Feedback
    if ((Get-ModelField Online).IsChecked) {
        try {$form=Read-ModelForm} catch {$feedback.Text=$_.Exception.Message; return}
        $profile=$form.Profile
    } else {
        # Switching off is always available, even after an invalid edit.
        $profile=$api.Profile.PSObject.Copy()
        $profile.Enabled=$false
    }
    try {Write-ModelSettings $apiFile $profile $api.Presets}
    catch {$feedback.Text='无法保存设置，请检查本机配置目录的写入权限。'; return}
    if ($profile.Enabled -and $form.Key) {
        Set-EchoMemoryKey $profile.Endpoint $form.Key
    }
    foreach ($session in $book.Items) {
        if ($session.Pending) {Stop-ModelReply $session}
        $session.Context.Clear()
    }
    $api.Profile=$profile
    $api.Dialog.Close()
    Sync-ModelStatus
}

function Show-ModelSettings {
    if ($api.Dialog) {[void]$api.Dialog.Activate();return}
    $api.Dialog=[Windows.Markup.XamlReader]::Parse((Get-Content "$PSScriptRoot\ModelSettings.xaml" -Raw -Encoding UTF8))
    $api.Dialog.Owner=$window
    if ($TestUI) {$api.Dialog.WindowStartupLocation='Manual';$api.Dialog.Left=-5000}
    (Get-ModelField SettingsMark).Source=$window.Icon
    $api.LoadingPreset=$true
    try {
        (Get-ModelField Online).IsChecked=$api.Profile.Enabled
        (Get-ModelField Offline).IsChecked=!$api.Profile.Enabled
        (Get-ModelField StreamCheck).IsChecked=($api.Profile.Stream -ne $false)
        (Get-ModelField Address).Text=$api.Profile.Endpoint
        (Get-ModelField Model).Text=$api.Profile.Model
        (Get-ModelField TempBox).Text=if ($null -ne $api.Profile.Temperature) { [string]$api.Profile.Temperature } else { '' }
        (Get-ModelField TimeoutBox).Text=[string]$api.Profile.TimeoutSec
        (Get-ModelField SystemPromptBox).Text=$api.Profile.SystemPrompt
        (Get-ModelField PresetName).Text=$api.Profile.Name
    } finally { $api.LoadingPreset=$false }
    Sync-PresetPicker $api.Profile.Name
    Update-AddressHint
    (Get-ModelField Grip).Add_MouseLeftButtonDown({$api.Dialog.DragMove()})
    (Get-ModelField PresetList).Add_SelectionChanged({
        if ($api.LoadingPreset) { return }
        $idx=(Get-ModelField PresetList).SelectedIndex - 1
        (Get-ModelField DeletePreset).IsEnabled=($idx -ge 0)
        if ($idx -ge 0 -and $idx -lt $api.Presets.Count) {
            Load-PresetIntoForm $api.Presets[$idx]
            (Get-ModelField Feedback).Text="已载入预设「$($api.Presets[$idx].Name)」。点击保存并应用即可切换。"
        }
    })
    (Get-ModelField SavePreset).Add_Click({Save-CurrentPreset})
    (Get-ModelField DeletePreset).Add_Click({Remove-SelectedPreset})
    (Get-ModelField ResetPrompt).Add_Click({
        (Get-ModelField SystemPromptBox).Clear()
        (Get-ModelField Feedback).Text='已恢复角色默认系统提示词。'
    })
    (Get-ModelField Address).Add_TextChanged({
        if ($api.LoadingPreset) { return }
        (Get-ModelField Secret).Clear()
        Update-AddressHint
        if ((Get-ModelField Address).Text.Trim()) {(Get-ModelField Online).IsChecked=$true}
    })
    (Get-ModelField Model).Add_TextChanged({
        if ($api.LoadingPreset) { return }
        if ((Get-ModelField Model).Text.Trim()) {(Get-ModelField Online).IsChecked=$true}
    })
    (Get-ModelField Secret).Add_PasswordChanged({
        if ($api.LoadingPreset) { return }
        if ((Get-ModelField Secret).Password.Length -gt 0) {(Get-ModelField Online).IsChecked=$true}
    })
    (Get-ModelField Probe).Add_Click({Invoke-ModelProbe})
    (Get-ModelField Apply).Add_Click({Apply-ModelSettings})
    (Get-ModelField Dismiss).Add_Click({$api.Dialog.Close()})
    $api.Dialog.Add_PreviewKeyDown({if ($_.Key -eq 'Escape') {$api.Dialog.Close()}})
    $api.Dialog.Add_Closed({
        if ($api.Probe) {Close-EchoRequest $api.Probe; $api.Probe=$null}
        (Get-ModelField Secret).Clear()
        $api.Dialog=$null
    })
    $api.Dialog.Show()
}
(Get-DeskPart ModelSettings).Add_Click({Show-ModelSettings})
$window.FindName('StationSettings').Add_Click({Show-ModelSettings})
