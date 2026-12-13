function Get-CompanionReply([string]$Message,$Persona) {
    if ($Message -match '你好|早安|晚上好|嗨|hello|你是谁') { return $Persona.greeting }
    if ($Message -match '累|困|休息') { return $Persona.rest }
    if ($Message -match '循环|数组|C\s*语言') { return $Persona.study }
    return '当前使用本地规则。试试「专注 5」「几点了」或「切换角色」。'
}
