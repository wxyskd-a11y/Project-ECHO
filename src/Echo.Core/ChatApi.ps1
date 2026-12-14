# OpenAI-compatible, non-streaming Chat Completions. No WPF dependency.
Add-Type -AssemblyName System.Net.Http
if ([int][Net.ServicePointManager]::SecurityProtocol -ne 0) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

function Resolve-EchoEndpoint([string]$Address) {
    $value=$Address.Trim()
    $uri=$null
    if (!$value -or $value -match '[\s\\?#]' -or
        ![uri]::TryCreate($value,[UriKind]::Absolute,[ref]$uri) -or !$uri.Host -or $uri.UserInfo) {
        throw '请填写有效的 API 地址，不要包含账号、查询参数或片段。'
    }
    if ($uri.Scheme -ne 'https' -and !($uri.Scheme -eq 'http' -and $uri.IsLoopback)) {
        throw '远程地址请使用 HTTPS。仅本机回环地址支持 HTTP。'
    }
    $url=$uri.AbsoluteUri.TrimEnd('/')
    if ($uri.AbsolutePath -eq '/') {$url+='/v1'}
    if ($url -notmatch '/chat/completions$') {$url+='/chat/completions'}
    return $url
}

function New-EchoProfile([string]$Address,[string]$Model,[bool]$Enabled) {
    $endpoint=Resolve-EchoEndpoint $Address
    $name=$Model.Trim()
    if (!$name -or $name.Length -gt 160 -or $name -match '[\x00-\x1f]') {
        throw '请填写服务商提供的模型 ID，最多 160 个字符。'
    }
    return [pscustomobject]@{ Endpoint=$endpoint; Model=$name; Enabled=$Enabled }
}

function New-EchoClient {
    $handler=[Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect=$false
    $handler.UseCookies=$false
    $handler.AutomaticDecompression=[Net.DecompressionMethods]::GZip -bor [Net.DecompressionMethods]::Deflate
    $client=[Net.Http.HttpClient]::new($handler)
    $client.Timeout=[Threading.Timeout]::InfiniteTimeSpan
    $client.MaxResponseContentBufferSize=1048576
    return $client
}

function New-EchoMessages($Persona,[string]$Text,$Context) {
    $system="你是 Project ECHO 中的桌面陪伴角色 $($Persona.name)。用用户使用的语言自然、简洁地回答。讲解学习问题时循序渐进。没有系统操作能力，不要声称已经执行设备操作。"
    $messages=@([ordered]@{role='system';content=$system})
    $history=@()
    $remaining=12000
    for ($i=$Context.Count-1; $i -ge 0 -and $i -ge $Context.Count-6; $i--) {
        $pair=$Context[$i]
        $remaining-=$pair.User.Length+$pair.Reply.Length
        if ($remaining -lt 0) {break}
        $history=@([ordered]@{role='user';content=$pair.User},
                   [ordered]@{role='assistant';content=$pair.Reply}) + $history
    }
    return $messages+$history+@([ordered]@{role='user';content=$Text})
}

function Start-EchoRequest {
    param($Client,$Profile,[string]$Key,[object[]]$Messages,[int]$TimeoutMs=60000)
    $endpoint=Resolve-EchoEndpoint $Profile.Endpoint
    $Key=$Key.Trim()
    if (!$Key -and !([uri]$endpoint).IsLoopback) {throw '远程服务需要 API 密钥。'}
    if ($Key -match '[^\x21-\x7e]') {throw '密钥中含有空格或无效字符。'}
    $body=[ordered]@{model=$Profile.Model; messages=$Messages; stream=$false} | ConvertTo-Json -Depth 6 -Compress
    $request=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post,$endpoint)
    $cancel=[Threading.CancellationTokenSource]::new()
    try {
        $request.Headers.Accept.Add([Net.Http.Headers.MediaTypeWithQualityHeaderValue]::new('application/json'))
        [void]$request.Headers.UserAgent.TryParseAdd('Project-ECHO/1.0')
        if ($Key) { $request.Headers.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$Key) }
        $request.Content=[Net.Http.StringContent]::new($body,[Text.Encoding]::UTF8,'application/json')
        $cancel.CancelAfter($TimeoutMs)
        # ResponseContentRead buffers the response asynchronously before the UI polls it.
        $task=$Client.SendAsync($request,[Net.Http.HttpCompletionOption]::ResponseContentRead,$cancel.Token)
        return [pscustomobject]@{ Task=$task; Cancel=$cancel; Request=$request; Timer=[Diagnostics.Stopwatch]::StartNew(); Limit=$TimeoutMs }
    } catch {
        $cancel.Dispose()
        $request.Dispose()
        throw '无法发起请求，请检查模型和密钥格式。'
    }
}

function Close-EchoRequest($Job) {
    if (!$Job.Task.IsCompleted) { $Job.Cancel.Cancel() }
    if ($Job.Task.Status -eq 'RanToCompletion') { $Job.Task.Result.Dispose() }
    $Job.Request.Dispose()
    $Job.Cancel.Dispose()
}

function Get-EchoMessageText($Content) {
    if ($Content -is [string]) { return $Content.Trim() }
    if ($Content -is [System.Collections.IEnumerable]) {
        $parts=[Collections.Generic.List[string]]::new()
        foreach ($part in $Content) {
            if ($part -is [string]) {
                if ($part) { [void]$parts.Add($part) }
            } elseif ($part -and $part.PSObject.Properties['text'] -and $part.text -is [string]) {
                $kind=if ($part.PSObject.Properties['type']) { [string]$part.type } else { '' }
                if (!$kind -or $kind -eq 'text' -or $kind -eq 'output_text') {
                    [void]$parts.Add($part.text)
                }
            }
        }
        return ($parts -join '').Trim()
    }
    return ''
}

function Read-EchoResult($Job) {
    $result=[pscustomobject]@{OK=$false; Text=''}
    if ($Job.Cancel.IsCancellationRequested -or (!$Job.Task.IsCompleted -and $Job.Timer.ElapsedMilliseconds -ge $Job.Limit)) {
        $result.Text='请求超时。请稍后重试或更换服务。'
    } elseif (!$Job.Task.IsCompleted) {
        return $null
    } elseif ($Job.Task.Status -ne 'RanToCompletion') {
        $result.Text='连接失败。请检查地址、网络和服务可用性。'
    } else {
        $response=$Job.Task.Result
        $status=[int]$response.StatusCode
        if (!$response.IsSuccessStatusCode) {
            $detail=switch ($status) {
                { $_ -ge 300 -and $_ -lt 400 } {'地址发生重定向，请填写最终的 HTTPS 接口地址。'}
                400 {'请检查模型名与请求格式。'}
                401 {'请检查 API 密钥。'}
                403 {'请检查密钥权限及模型访问权限。'}
                404 {'请检查 API 路径或模型名。'}
                429 {'请求过多或额度不足，请稍后再试。'}
                { $_ -ge 500 -and $_ -lt 600 } {'服务端暂时异常，请稍后重试。'}
                default {'请检查服务配置。'}
            }
            $result.Text="HTTP $status · $detail"
        } else {
            try {
                $raw=[Text.Encoding]::UTF8.GetString($response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()).TrimStart([char]0xFEFF)
                $value=Get-EchoMessageText (($raw | ConvertFrom-Json -ErrorAction Stop).choices[0].message.content)
                if (!$value -or $value.Length -gt 64000) {throw 'Invalid content'}
                $result.Text=$value
                $result.OK=$true
            } catch { $result.Text='回复格式异常，请确认服务兼容 Chat Completions 并返回文本。' }
        }
    }
    Close-EchoRequest $Job
    return $result
}
