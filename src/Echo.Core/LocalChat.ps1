function Get-CompanionReply([string]$Message,$Persona) {
    if ($Message -match '累了|好累|很累|太累|困了|休息|难过|不开心|疲れ|眠い|つらい|辛い|悲しい|落ち込|しんどい|休みたい') { return $Persona.rest }
    if ($Message -match '失败|报错|没(?:有)?(?:完成|成功|通过)|失敗|エラー|できな|出来な|うまくいか|成功しな|わからない') { return $Persona.struggle }
    if ($Persona.id -eq 'kurisu' -and $Message -match '^(?:我的)?助手(?:[，。？、！!,\s]|$)|クリスティーナ|克里斯蒂娜|傲娇|ツンデレ') { return $Persona.assistant }
    if ($Persona.id -eq 'gpt' -and $Persona.PSObject.Properties['dragon'] -and $Message -match '龙角|角|尾巴|龙尾|龙翼|翅膀|小蓝云|蓝云|初雪|呆毛|傲娇|ツンデレ|つの|しっぽ|くも') { return $Persona.dragon }
    if ($Message -match '你真可爱|可爱|喜欢你|你真厉害|かわいい|可愛い|大好き|きれいだね|優しいね') { return $Persona.praise }
    if ($Message -match '成功了|完成了|终于做到了|通过了|成功した|やったぞ|できた(?:よ|ぞ|！|$)|うまくいった') { return $Persona.success }
    if ($Message -match '循环|数组|C\s*语言|代码|编程|复习|ループ|配列|コード|プログラム|繰り返し|Ｃ言語|C言語') { return $Persona.study }
    if ($Message -match '你好|早安|早上好|晚上好|嗨|\bhi\b|hello|你是谁|在吗|こんにちは|おはよう|こんばんは|ただいま|はじめまして|自己紹介') { return $Persona.greeting }
    if ($Message -match '累|困|歇|休憩') { return $Persona.rest }
    return $Persona.fallback
}
