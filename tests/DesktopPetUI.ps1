function Check-PetUI($Condition,[string]$Name) {
    if (!$Condition) { throw "DesktopPet UI check failed: $Name" }
}
Check-PetUI ($TestUI -and $null -ne (Get-DeskPart PetModeBtn) -and $null -ne ($window.FindName('StationPetBtn'))) 'pet mode buttons present'

# Verify transparent PNG alpha mask extraction on all three shipped cutouts.
$claudeMask=Get-EchoPetPngMask 'claude' $state.Personas[0].ImagePath
$kurisuMask=Get-EchoPetPngMask 'kurisu' $state.Personas[1].ImagePath
$gptMask=Get-EchoPetPngMask 'gpt' $state.Personas[2].ImagePath
Check-PetUI ($claudeMask -and $claudeMask.Length -eq (48*64) -and $claudeMask[0] -eq 0 -and (Test-EchoPetAlphaHit $claudeMask 48 64 0.5 0.5 20)) 'claude png alpha mask'
Check-PetUI ($kurisuMask -and $kurisuMask.Length -eq (48*64) -and $kurisuMask[0] -eq 0 -and (Test-EchoPetAlphaHit $kurisuMask 48 64 0.5 0.5 20)) 'kurisu png alpha mask'
Check-PetUI ($gptMask -and $gptMask.Length -eq (48*64) -and $gptMask[0] -eq 0 -and (Test-EchoPetAlphaHit $gptMask 48 64 0.5 0.5 20)) 'gpt png alpha mask'

# Enter Desktop Pet mode from Lounge via button.
Press-Control OpenLounge
Press-Chat PetModeBtn
Check-PetUI ($pet.Active -and $pet.Renderer -eq 'portrait' -and $pet.PortraitWin.IsVisible -and $pet.PortraitWin.AllowsTransparency) 'enter pet portrait mode'
Check-PetUI ($pet.BubbleWin.IsVisible -and $pet.BubbleParts['PetBubbleSpeaker'].Text.Contains($state.Persona.name)) 'bubble visible with speaker'

# Tap character in Pet mode -> updates bubble and plays voice when AutoSpeak enabled.
$voice.Session.Config.Provider='persona_ja'
$voice.Session.Config.TtsEnabled=$true
$voice.Session.Config.AutoSpeak=$true
Invoke-EchoPetTap 'head'
Check-PetUI ($pet.BubbleParts['PetBubbleText'].Text -eq $state.Text -and $pet.BubbleParts['PetBubbleZh'].Visibility -eq 'Visible' -and $pet.BubbleParts['PetBubbleZh'].Text.Length -gt 2 -and (Test-EchoVoiceSpeaking) -and $voice.Session.SpeakingPersonaId -eq 'claude') 'pet tap updates bilingual bubble and speaks claude voice'

# Open quick-chat and switch persona directly from Desktop Pet mode!
Toggle-EchoPetQuickChat -Open:$true
Check-PetUI ($pet.QuickChatOpen -and $pet.BubbleParts['PetQuickChatRow'].IsVisible) 'quick chat opens'
$beforePetCancels=$voice.Session.MockCancels
$pet.BubbleParts['PetQuickInput'].Text='切换角色'
Send-EchoPetQuickChat
Check-PetUI ($state.Persona.id -eq 'kurisu' -and $pet.BubbleParts['PetBubbleSpeaker'].Text.Contains('牧濑红莉栖') -and
    $pet.BubbleParts['PetBubbleZh'].Visibility -eq 'Visible' -and $pet.BubbleParts['PetBubbleZh'].Text.Contains('牧濑红莉栖') -and
    $pet.PortraitImg.Source -eq $portraits['kurisu'] -and $voice.Session.MockCancels -ge ($beforePetCancels + 1) -and
    $voice.Session.SpeakingPersonaId -eq 'kurisu') 'quick chat persona switch updates portrait, bilingual bubble, and voice'

# Resize and lock click-through state.
Set-EchoPetSize 360 480
Check-PetUI ($pet.Bounds.Width -eq 360 -and $pet.Bounds.Height -eq 480 -and $pet.PortraitWin.Width -eq 360) 'pet resize'
Set-EchoPetLocked $true
Check-PetUI ($pet.Config.Locked -and $pet.BubbleParts['PetBubbleText'].Text.Contains('穿透') -and $pet.BubbleParts['PetBubbleZh'].Visibility -eq 'Collapsed') 'pet lock click-through collapses zh subtitle'
Set-EchoPetLocked $false
Check-PetUI (!$pet.Config.Locked) 'pet unlock click-through'

# Context menu builds cleanly with persona switch & return to lounge.
$petCm=Build-EchoPetContextMenu
Check-PetUI ($petCm.Items.Count -ge 8) 'context menu items built'

# Switch through GPT Dragon Girl and back to Claude, then exit Pet mode cleanly via chat command.
Submit-Message '切换角色'
Check-PetUI ($state.Persona.id -eq 'gpt' -and $pet.BubbleParts['PetBubbleSpeaker'].Text.Contains('GPT 龙娘') -and $pet.PortraitImg.Source -eq $portraits['gpt']) 'switch to gpt in pet mode'
Submit-Message '切换角色'
Check-PetUI ($state.Persona.id -eq 'claude' -and $voice.Session.SpeakingPersonaId -eq 'claude') 'switch back to claude in pet mode'
Submit-Message '返回电台'
Check-PetUI (!$pet.Active -and !$pet.PortraitWin.IsVisible -and !$pet.BubbleWin.IsVisible) 'exit pet mode cleanly'
# Verify Lounge assistant turn renders both Japanese main text and Chinese subtitle underneath.
$lastTurn=$book.Items[$book.Index].Turns[$book.Items[$book.Index].Turns.Count - 1]
Check-PetUI ($lastTurn.BodyView -and $lastTurn.ZhView -and $lastTurn.ZhView.Visibility -eq 'Visible' -and $lastTurn.ZhView.Text.Contains('Claude')) 'lounge renders bilingual japanese and chinese subtitle'
Interrupt-EchoVoice
$voice.Session.Config=New-EchoVoiceConfig
Render-EchoVoiceShelf
Press-Chat StationView

'DesktopPet UI OK'
