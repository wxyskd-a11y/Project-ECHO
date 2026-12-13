# Replace this function with an asynchronous model adapter in a later milestone.
function Get-CompanionReply([string]$Message) {
    if ($Message -match '你好|早安|晚上好|嗨|hello') { return '你好呀，我是星芽。今天想先学点什么？' }
    if ($Message -match '累|困|休息') { return '先让眼睛离开屏幕一会儿吧。喝口水，伸个懒腰。' }
    if ($Message -match '循环|数组|C语言') { return '试着在纸上写下 i 和 sum，每次循环只更新一行。要不要给自己 5 分钟试试？' }
    return '我还在使用本地规则。试试「专注 5」「几点了」或「帮助」。'
}
function Send-LocalReminder {
    [System.Media.SystemSounds]::Asterisk.Play()
}
function Get-ProviderStatus {
    return [ordered]@{ Chat='LocalRules'; Voice='Disabled'; QQ='Disabled'; AnimaVN='Disabled' }
}
