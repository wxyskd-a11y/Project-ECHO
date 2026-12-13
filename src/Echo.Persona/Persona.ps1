function Get-EchoPersonas([string]$Path="$PSScriptRoot\personas.json") {
    $profiles = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $ids = @{}
    $names = @{}
    if (!$profiles.Count) { throw '角色列表为空' }
    foreach ($p in $profiles) {
        foreach ($key in 'id','name','view','welcome','greeting','rest','study','focus','finish') {
            if (!$p.PSObject.Properties[$key] -or $p.$key -isnot [string] -or !$p.$key.Trim()) {
                throw "角色配置缺少有效的 $key"
            }
        }
        if ($p.id -notmatch '^[a-z][a-z0-9_-]*$' -or $ids.ContainsKey($p.id) -or $names.ContainsKey($p.name)) {
            throw "角色标识无效或重复 $($p.id)"
        }
        $ids[$p.id]=$true
        $names[$p.name]=$true
        if ($p.view -eq 'portrait') {
            if ($p.image -notmatch '^[a-z0-9_-]+\.png$') { throw '立绘文件名无效' }
            $file = Join-Path "$PSScriptRoot\..\..\assets" $p.image
            $p | Add-Member -NotePropertyName ImagePath -NotePropertyValue (Resolve-Path -LiteralPath $file -ErrorAction Stop).Path
        } elseif ($p.view -ne 'robot') { throw "未知显示方式 $($p.view)" }
    }
    return $profiles
}

function Read-EchoPreference([string]$Path) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    try { return ([IO.File]::ReadAllText($Path)).Trim() }
    catch { return '' }
}

function Save-EchoPreference([string]$Path,[string]$Id) {
    try {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
        [IO.File]::WriteAllText($Path,$Id)
        return $true
    } catch { return $false }
}
