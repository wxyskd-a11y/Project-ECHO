# Local settings store. Only endpoint, model and mode are serialized.
function Read-ModelSettings([string]$Path) {
    $empty=[pscustomobject]@{ Endpoint=''; Model=''; Enabled=$false }
    try {
        if ($env:ECHO_API_BASE_URL) {
            $profile=New-EchoProfile $env:ECHO_API_BASE_URL $env:ECHO_MODEL ($env:ECHO_CHAT_MODE -eq 'api')
        } elseif (Test-Path -LiteralPath $Path) {
            $file=Get-Content -LiteralPath $Path -Encoding UTF8 -Raw | ConvertFrom-Json
            $profile=New-EchoProfile $file.Endpoint $file.Model ($file.Enabled -eq $true)
        } else {return $empty}
        if (!$env:ECHO_API_KEY -and !([uri]$profile.Endpoint).IsLoopback) {$profile.Enabled=$false}
        return $profile
    } catch {return $empty}
}

function Write-ModelSettings([string]$Path,$Profile) {
    $json=[ordered]@{Endpoint=$Profile.Endpoint; Model=$Profile.Model; Enabled=$Profile.Enabled} | ConvertTo-Json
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
$api=@{Profile=[pscustomobject]@{Endpoint=''; Model=''; Enabled=$false}
       Client=New-EchoClient; Dialog=$null; Probe=$null; Timeout=60000}
if (!$TestUI) {
    $api.Profile=Read-ModelSettings $apiFile
    # Never attach an environment credential to an address from an unrelated file.
    if (!$env:ECHO_API_BASE_URL -and $env:ECHO_API_KEY) {
        $api.Profile.Enabled=$false
    }
}
$api.KeyEndpoint=if (!$TestUI -and $env:ECHO_API_BASE_URL) {$api.Profile.Endpoint} else {''}

function Get-ModelField([string]$Name) {return $api.Dialog.FindName($Name)}
function Update-AddressHint {
    $address=(Get-ModelField Address).Text
    $resolved=Get-ModelField Resolved
    $resolved.Text=try {Resolve-EchoEndpoint $address} catch {'示例 https://api.example.com/v1 或完整的 /chat/completions 地址'}
    $resolved.ToolTip=$resolved.Text
    (Get-ModelField KeyHint).Text=if ($resolved.Text -ceq $api.KeyEndpoint -and $env:ECHO_API_KEY) {
        '已配置，留空沿用此地址的密钥'
    } else {'本机无鉴权服务可留空'}
}
function Read-ModelForm {
    $online=(Get-ModelField Online).IsChecked
    $address=(Get-ModelField Address).Text
    $model=(Get-ModelField Model).Text
    $profile=New-EchoProfile $address $model $online
    $key=(Get-ModelField Secret).Password.Trim()
    if (!$key -and $profile.Endpoint -ceq $api.KeyEndpoint) {$key=$env:ECHO_API_KEY}
    if (!$key -and !([uri]$profile.Endpoint).IsLoopback) {throw '请输入此地址的 API 密钥。更换地址时需要重新填写。'}
    if ($key -match '[^\x21-\x7e]') {throw '密钥中包含无效字符。'}
    return @{Profile=$profile; Key=$key}
}
function Set-ProbeBusy([bool]$Busy) {
    foreach ($name in 'Address','Model','Secret','Apply','Online','Offline') {(Get-ModelField $name).IsEnabled=!$Busy}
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
        $api.Probe=Start-EchoRequest $api.Client $form.Profile $form.Key @(@{role='user';content='请只回复 OK。'}) 30000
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
    try {Write-ModelSettings $apiFile $profile}
    catch {$feedback.Text='无法保存设置，请检查本机配置目录的写入权限。'; return}
    if ($profile.Enabled) {
        $env:ECHO_API_KEY=$form.Key
        $api.KeyEndpoint=$profile.Endpoint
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
    (Get-ModelField Online).IsChecked=$api.Profile.Enabled
    (Get-ModelField Offline).IsChecked=!$api.Profile.Enabled
    (Get-ModelField Address).Text=$api.Profile.Endpoint
    (Get-ModelField Model).Text=$api.Profile.Model
    Update-AddressHint
    (Get-ModelField Grip).Add_MouseLeftButtonDown({$api.Dialog.DragMove()})
    (Get-ModelField Address).Add_TextChanged({
        (Get-ModelField Secret).Clear()
        Update-AddressHint
        if ((Get-ModelField Address).Text.Trim()) {(Get-ModelField Online).IsChecked=$true}
    })
    (Get-ModelField Model).Add_TextChanged({
        if ((Get-ModelField Model).Text.Trim()) {(Get-ModelField Online).IsChecked=$true}
    })
    (Get-ModelField Secret).Add_PasswordChanged({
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
