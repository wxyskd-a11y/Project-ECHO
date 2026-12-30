# Pure core tests for Echo.Core bilingual subtitles (Japanese main + Chinese subtitle). No WPF dependency.
$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\src\Echo.Persona\Persona.ps1"
. "$PSScriptRoot\..\src\Echo.Core\Subtitles.ps1"

function Confirm-Sub($Condition,[string]$Name) {
    if (!$Condition) { throw "Subtitle core check failed: $Name" }
}

# 1. Explicit bilingual markers from online AI models
$s1=Resolve-EchoSubtitle "今日はいい天気だね。`n[ZH] 今天天气真好呀。"
Confirm-Sub ($s1.Main -ceq '今日はいい天気だね。' -and $s1.Zh -ceq '今天天气真好呀。') 'explicit [ZH] tag'

$s2=Resolve-EchoSubtitle "少し休もうか。`r`n`r`n【中文】要不要稍微休息一下？"
Confirm-Sub ($s2.Main -ceq '少し休もうか。' -and $s2.Zh -ceq '要不要稍微休息一下？') 'explicit 【中文】 tag'

$s3=Resolve-EchoSubtitle "ノートを見せて。`n中文：把笔记给我看看。"
Confirm-Sub ($s3.Main -ceq 'ノートを見せて。' -and $s3.Zh -ceq '把笔记给我看看。') 'explicit 中文： tag'

# 2. Partial streaming tag at tail should never flash raw "[Z" or "[ZH", and leading [EMO:...] parses cleanly
$sPart1=Resolve-EchoSubtitle "おはよう。`n[Z"
Confirm-Sub ($sPart1.Main -ceq 'おはよう。' -and $sPart1.Zh -ceq '') 'streaming partial [Z hidden'
$sPart2=Resolve-EchoSubtitle "おはよう。`n[ZH"
Confirm-Sub ($sPart2.Main -ceq 'おはよう。' -and $sPart2.Zh -ceq '') 'streaming partial [ZH hidden'
$sEmo=Split-EchoBilingualText "[EMO:comfort]`nゆっくり休んでね。`n[ZH] 好好休息吧。"
Confirm-Sub ($sEmo.Emotion -ceq 'comfort' -and $sEmo.Main -ceq 'ゆっくり休んでね。' -and $sEmo.Zh -ceq '好好休息吧。') 'leading [EMO:...] parsed and stripped'
$sEmoPart=Split-EchoBilingualText "[EMO:comf"
Confirm-Sub ($sEmoPart.Main -ceq '' -and $sEmoPart.Emotion -ceq '') 'streaming partial [EMO hidden'

# 3. Pure Chinese system text produces no duplicate Chinese subtitle
$sZh=Resolve-EchoSubtitle '已锁定鼠标穿透，可在右下角系统托盘双击解除。'
Confirm-Sub ($sZh.Main -ceq '已锁定鼠标穿透，可在右下角系统托盘双击解除。' -and $sZh.Zh -ceq '') 'pure Chinese omits subtitle'

# 4. Every shipped persona line (Claude & Kurisu) resolves a Chinese translation
$personas=@(Get-EchoPersonas)
foreach ($p in $personas) {
    foreach ($k in 'welcome','greeting','rest','study','finish','praise','success','struggle','assistant','fallback') {
        if ($p.PSObject.Properties[$k] -and $p.$k) {
            $res=Resolve-EchoSubtitle ([string]$p.$k)
            Confirm-Sub ($res.Main -ceq ([string]$p.$k) -and $res.Zh.Length -gt 2) "persona $($p.id).$k translation"
        }
    }
    $focusText=([string]$p.focus).Replace('{minutes}','25')
    $focusRes=Resolve-EchoSubtitle $focusText
    Confirm-Sub ($focusRes.Zh.Contains('25')) "persona $($p.id).focus template"
}

# 5. All known built-in lines (personas + taps + proactive) have translations and pre-synth catalog
$known=Get-EchoKnownJapaneseLines $personas
Confirm-Sub ($known.claude.Count -ge 35 -and $known.kurisu.Count -ge 35 -and $known.gpt.Count -ge 35) 'known Japanese line catalog counts'
foreach ($line in ($known.claude + $known.kurisu + $known.gpt)) {
    $res=Resolve-EchoSubtitle $line
    Confirm-Sub ($res.Zh.Length -gt 2) "known line translation: $line"
}

# 6. Proactive plan templates and plan completion prefix
$planDone=Resolve-EchoSubtitle '「英语阅读」专注完成！已自动勾选今日计划。お疲れさま。できたことを一つ書き留めたら、立ち上がって少し伸びをしよう。'
Confirm-Sub ($planDone.Zh.Contains('英语阅读') -and $planDone.Zh.Contains('辛苦')) 'plan completion template'
$proDue=Resolve-EchoSubtitle '21:15だね。「睡前阅读」の時間だよ。予定は15分だよ。'
Confirm-Sub ($proDue.Zh.Contains('21:15') -and $proDue.Zh.Contains('睡前阅读') -and $proDue.Zh.Contains('15')) 'proactive due template'
$proAll=Resolve-EchoSubtitle '今日の予定は3件、全部終わったね。お疲れさま。ゆっくり休んでね。'
Confirm-Sub ($proAll.Zh.Contains('3') -and $proAll.Zh.Contains('全部完成')) 'proactive all-done template'

'Subtitles Core OK'
