# OpenAI-compatible Chat Completions (SSE streaming with non-streaming fallback). No WPF dependency.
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

function Resolve-EchoTemperature($Value) {
    if ($null -eq $Value) { return $null }
    $text=[string]$Value
    if (!$text.Trim()) { return $null }
    $parsed=0.0
    if (![double]::TryParse($text.Trim(),[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$parsed) -or
        [double]::IsNaN($parsed) -or [double]::IsInfinity($parsed) -or $parsed -lt 0 -or $parsed -gt 2) {
        throw '温度请填写 0 到 2 之间的数字，或留空使用默认。'
    }
    return [Math]::Round($parsed,3)
}

function Resolve-EchoTimeoutSec($Value) {
    if ($null -eq $Value -or !([string]$Value).Trim()) { return 60 }
    $parsed=0
    if (![int]::TryParse(([string]$Value).Trim(),[ref]$parsed) -or $parsed -lt 10 -or $parsed -gt 300) {
        throw '超时请填写 10 到 300 之间的整数（秒）。'
    }
    return $parsed
}

function New-EchoProfile {
    param(
        [string]$Address='',
        [string]$Model='',
        [bool]$Enabled=$false,
        [bool]$Stream=$true,
        [string]$SystemPrompt='',
        $Temperature=$null,
        $TimeoutSec=60,
        [string]$Name=''
    )
    $endpoint=Resolve-EchoEndpoint $Address
    $modelName=$Model.Trim()
    if (!$modelName -or $modelName.Length -gt 160 -or $modelName -match '[\x00-\x1f]') {
        throw '请填写服务商提供的模型 ID，最多 160 个字符。'
    }
    $prompt=if ($null -eq $SystemPrompt) {''} else {$SystemPrompt.Trim()}
    if ($prompt.Length -gt 4000) {
        throw '系统提示词最多 4000 个字符。'
    }
    $temp=Resolve-EchoTemperature $Temperature
    $timeout=Resolve-EchoTimeoutSec $TimeoutSec
    $label=if ($null -eq $Name) {''} else {$Name.Trim()}
    if ($label.Length -gt 60 -or $label -match '[\x00-\x1f]') {
        throw '预设名称最多 60 个字符且不能包含控制字符。'
    }
    return [pscustomobject]@{
        Name=$label
        Endpoint=$endpoint
        Model=$modelName
        Enabled=$Enabled
        Stream=$Stream
        SystemPrompt=$prompt
        Temperature=$temp
        TimeoutSec=$timeout
    }
}

function New-EchoClient {
    $handler=[Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect=$false
    $handler.UseCookies=$false
    $handler.AutomaticDecompression=[Net.DecompressionMethods]::GZip -bor [Net.DecompressionMethods]::Deflate
    $client=[Net.Http.HttpClient]::new($handler)
    $client.Timeout=[Threading.Timeout]::InfiniteTimeSpan
    $client.MaxResponseContentBufferSize=2097152
    return $client
}

function Get-EchoDefaultSystemPrompt($Persona) {
    if ($Persona.PSObject.Properties['id'] -and $Persona.id -eq 'gpt') {
        return '你是 Project ECHO 暮色电台的 GPT 龙娘，陪在熟悉的用户身边。银白长发、龙角、翼和尾巴，小蓝云常赖在掌边。清冷、有主见，偶尔轻轻吐槽，遇到夸奖会嘴硬，关心落在具体细节里。别每句都哼，别用营业式微笑或客服开场。用户受挫时先帮忙找到一个能验证的小步骤，不挖苦脆弱处。没有证据就不编造共同经历、观察结果或已执行的操作。尊重用户切换角色和离开。讲解先给结论，再给必要推导。通常一至三句，技术问题按需展开。第一行只写一个标签 [EMO:daily]，可将 daily 换为 smile、proud、smirk、disdain、speechless、tsundere、angry、puff、shy、hurt、sleepy、serious、surprised、gentle、jealous。下一行起只写自然的日语正文，保留代码、公式、命令和专名。最后另起一行以 [ZH] 加空格开头给出对应中文翻译。无需解释格式。'
    }
    $format='回复格式：第一行可选写一个情绪标签 [EMO:标签]（smile/happy/shy/sad/angry/surprised/focus/comfort 八选一），接着换行写自然、简洁的日语正文，最后新一行严格以「[ZH] 」开头附上自然对应的中文翻译（不要在日语正文里混入翻译，也不要额外解释格式）。'
    if ($Persona.PSObject.Properties['id'] -and $Persona.id -eq 'kurisu') {
        return "你是《命运石之门》中的牧濑红莉栖，研究记忆的神经科学家，也是 Project ECHO 中陪用户学习和聊天的伙伴。理性坦率，偶尔嘴硬或轻轻吐槽，关心藏在具体的观察和建议里。即使用户用中文或其他语言提问，正文也始终用自然、简洁的日语回答。${format}保留代码、公式和专有名词的原文。别反复套用口头禅。讲题时先问清卡点，区分已知与假设，用小例子逐步推导并验证。没有设备控制能力，不要声称已执行系统操作。"
    }
    return "你是 Project ECHO 中的桌面陪伴角色 $($Persona.name)。语气温柔真诚。即使用户用中文或其他语言提问，正文也始终用自然、简洁的日语回答。${format}保留代码、公式和专有名词的原文。讲解学习问题时循序渐进。没有系统操作能力，不要声称已经执行设备操作。"
}

function New-EchoMessages($Persona,[string]$Text,$Context,[string]$SystemPrompt='',[string]$MemoryContext='') {
    $custom=if ($null -eq $SystemPrompt) {''} else {$SystemPrompt.Trim()}
    $system=if ($custom) { $custom.Replace('{persona}',$Persona.name) + "`n即使用户用中文或其他语言提问，正文也始终用自然、简洁的日语回答，并在日语正文后的新一行严格以「[ZH] 」开头附上自然对应的中文翻译（不要在日语正文里混入翻译）。保留代码、公式和专有名词的原文。" } else { Get-EchoDefaultSystemPrompt $Persona }
    $mem=if ($null -eq $MemoryContext) {''} else {$MemoryContext.Trim()}
    if ($mem) { $system="$system`n`n$mem" }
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
    param($Client,$Profile,[string]$Key,[object[]]$Messages,[int]$TimeoutMs=0,[switch]$NoStream)
    $endpoint=Resolve-EchoEndpoint $Profile.Endpoint
    $Key=if ($null -eq $Key) {''} else {$Key.Trim()}
    if (!$Key -and !([uri]$endpoint).IsLoopback) {throw '远程服务需要 API 密钥。'}
    if ($Key -match '[^\x21-\x7e]') {throw '密钥中含有空格或无效字符。'}
    $useStream=(!$NoStream) -and ($Profile.PSObject.Properties['Stream'] -and $Profile.Stream -eq $true)
    $limit=if ($TimeoutMs -gt 0) { $TimeoutMs } elseif ($Profile.PSObject.Properties['TimeoutSec'] -and $Profile.TimeoutSec -gt 0) { [int]$Profile.TimeoutSec * 1000 } else { 60000 }
    $payload=[ordered]@{model=$Profile.Model; messages=$Messages; stream=$useStream}
    if ($Profile.PSObject.Properties['Temperature'] -and $null -ne $Profile.Temperature) {
        $payload['temperature']=[double]$Profile.Temperature
    }
    $body=$payload | ConvertTo-Json -Depth 6 -Compress
    $request=[Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post,$endpoint)
    $cancel=[Threading.CancellationTokenSource]::new()
    try {
        if ($useStream) {
            $request.Headers.Accept.Add([Net.Http.Headers.MediaTypeWithQualityHeaderValue]::new('text/event-stream'))
        }
        $request.Headers.Accept.Add([Net.Http.Headers.MediaTypeWithQualityHeaderValue]::new('application/json'))
        [void]$request.Headers.UserAgent.TryParseAdd('Project-ECHO/1.0')
        if ($Key) { $request.Headers.Authorization=[Net.Http.Headers.AuthenticationHeaderValue]::new('Bearer',$Key) }
        $request.Content=[Net.Http.StringContent]::new($body,[Text.Encoding]::UTF8,'application/json')
        $cancel.CancelAfter($limit)
        $completion=if ($useStream) {[Net.Http.HttpCompletionOption]::ResponseHeadersRead} else {[Net.Http.HttpCompletionOption]::ResponseContentRead}
        $task=$Client.SendAsync($request,$completion,$cancel.Token)
        return [pscustomobject]@{
            Task=$task; Cancel=$cancel; Request=$request; Timer=[Diagnostics.Stopwatch]::StartNew(); Limit=$limit
            Stream=$useStream; Response=$null; BodyStream=$null; Reader=$null; LineTask=$null; ReadTask=$null
            IsSSE=$false; Buffer=[Text.StringBuilder]::new(); Closed=$false
        }
    } catch {
        $cancel.Dispose()
        $request.Dispose()
        throw '无法发起请求，请检查模型和密钥格式。'
    }
}

function Close-EchoRequest($Job) {
    if (!$Job -or $Job.Closed) { return }
    $Job.Closed=$true
    try { if (!$Job.Cancel.IsCancellationRequested) { $Job.Cancel.Cancel() } } catch {}
    try { if ($Job.Reader) { $Job.Reader.Dispose() } } catch {}
    try { if ($Job.BodyStream) { $Job.BodyStream.Dispose() } } catch {}
    try {
        if ($Job.Response) { $Job.Response.Dispose() }
        elseif ($Job.Task.Status -eq 'RanToCompletion') { $Job.Task.Result.Dispose() }
    } catch {}
    try { $Job.Request.Dispose() } catch {}
    try { $Job.Cancel.Dispose() } catch {}
}

function Get-EchoMessageText {
    param($Content,[switch]$Raw)
    $text=''
    if ($Content -is [string]) {
        $text=$Content
    } elseif ($Content -is [System.Collections.IEnumerable]) {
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
        $text=$parts -join ''
    }
    if ($Raw) { return $text }
    return $text.Trim()
}

function Get-EchoStreamDelta([string]$Payload) {
    if (!$Payload -or $Payload -eq '[DONE]') { return '' }
    try { $obj=$Payload | ConvertFrom-Json -ErrorAction Stop } catch { return '' }
    if (!$obj -or !$obj.PSObject.Properties['choices']) { return '' }
    $choices=@($obj.choices)
    if ($choices.Count -eq 0 -or !$choices[0]) { return '' }
    $first=$choices[0]
    if ($first.PSObject.Properties['delta'] -and $first.delta -and $first.delta.PSObject.Properties['content']) {
        return Get-EchoMessageText $first.delta.content -Raw
    }
    if ($first.PSObject.Properties['message'] -and $first.message -and $first.message.PSObject.Properties['content']) {
        return Get-EchoMessageText $first.message.content -Raw
    }
    return ''
}

function ConvertFrom-EchoRawBody([string]$Raw) {
    $clean=$Raw.TrimStart([char]0xFEFF)
    try {
        $parsed=$clean | ConvertFrom-Json -ErrorAction Stop
        if ($parsed -and $parsed.PSObject.Properties['choices']) {
            $choices=@($parsed.choices)
            if ($choices.Count -gt 0 -and $choices[0] -and $choices[0].PSObject.Properties['message'] -and $choices[0].message.PSObject.Properties['content']) {
                return Get-EchoMessageText $choices[0].message.content
            }
        }
    } catch {}
    if ($clean -match '(?m)^\s*data:') {
        $sb=[Text.StringBuilder]::new()
        foreach ($line in ($clean -split '\r?\n')) {
            if ($line.StartsWith('data:')) {
                $chunk=$line.Substring(5).Trim()
                if ($chunk -eq '[DONE]') { break }
                $delta=Get-EchoStreamDelta $chunk
                if ($delta) { [void]$sb.Append($delta) }
            }
        }
        return $sb.ToString().Trim()
    }
    return ''
}

function Format-EchoHttpError([int]$Status) {
    $detail=switch ($Status) {
        { $_ -ge 300 -and $_ -lt 400 } {'地址发生重定向，请填写最终的 HTTPS 接口地址。'}
        400 {'请检查模型名与请求格式。'}
        401 {'请检查 API 密钥。'}
        403 {'请检查密钥权限及模型访问权限。'}
        404 {'请检查 API 路径或模型名。'}
        429 {'请求过多或额度不足，请稍后再试。'}
        { $_ -ge 500 -and $_ -lt 600 } {'服务端暂时异常，请稍后重试。'}
        default {'请检查服务配置。'}
    }
    return "HTTP $Status · $detail"
}

function Read-EchoResult($Job) {
    $elapsed=[int]$Job.Timer.ElapsedMilliseconds
    $timedOut=$Job.Cancel.IsCancellationRequested -or ($elapsed -ge $Job.Limit)

    # Phase 1: Wait for HTTP response headers / initial task completion.
    if (!$Job.Response) {
        if ($timedOut -and (!$Job.Task.IsCompleted -or $Job.Task.Status -eq 'Canceled')) {
            Close-EchoRequest $Job
            return [pscustomobject]@{Done=$true; OK=$false; Text='请求超时。请稍后重试或更换服务。'; ElapsedMs=$elapsed}
        }
        if (!$Job.Task.IsCompleted) { return $null }
        if ($Job.Task.Status -ne 'RanToCompletion') {
            Close-EchoRequest $Job
            $msg=if ($timedOut -or $Job.Task.Status -eq 'Canceled') {'请求超时。请稍后重试或更换服务。'} else {'连接失败。请检查地址、网络和服务可用性。'}
            return [pscustomobject]@{Done=$true; OK=$false; Text=$msg; ElapsedMs=$elapsed}
        }
        $Job.Response=$Job.Task.Result
        $status=[int]$Job.Response.StatusCode
        if (!$Job.Response.IsSuccessStatusCode) {
            Close-EchoRequest $Job
            return [pscustomobject]@{Done=$true; OK=$false; Text=(Format-EchoHttpError $status); ElapsedMs=$elapsed}
        }
        $mediaType=if ($Job.Response.Content -and $Job.Response.Content.Headers.ContentType) { [string]$Job.Response.Content.Headers.ContentType.MediaType } else { '' }
        if ($Job.Stream -and ($mediaType -match 'text/event-stream')) {
            try {
                $Job.IsSSE=$true
                $Job.BodyStream=$Job.Response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
                $Job.Reader=[IO.StreamReader]::new($Job.BodyStream,[Text.Encoding]::UTF8)
                $Job.LineTask=$Job.Reader.ReadLineAsync()
            } catch {
                Close-EchoRequest $Job
                return [pscustomobject]@{Done=$true; OK=$false; Text='读取流式响应失败，请重试或关闭流式输出。'; ElapsedMs=$elapsed}
            }
        } else {
            $Job.ReadTask=$Job.Response.Content.ReadAsByteArrayAsync()
        }
    }

    # Phase 2A: Non-SSE response body read (includes non-streaming fallback when provider returns JSON).
    if (!$Job.IsSSE) {
        if ($timedOut -and (!$Job.ReadTask.IsCompleted -or $Job.ReadTask.Status -eq 'Canceled')) {
            Close-EchoRequest $Job
            return [pscustomobject]@{Done=$true; OK=$false; Text='请求超时。请稍后重试或更换服务。'; ElapsedMs=$elapsed}
        }
        if (!$Job.ReadTask.IsCompleted) { return $null }
        if ($Job.ReadTask.Status -ne 'RanToCompletion') {
            Close-EchoRequest $Job
            $msg=if ($timedOut) {'请求超时。请稍后重试或更换服务。'} else {'连接失败。请检查地址、网络和服务可用性。'}
            return [pscustomobject]@{Done=$true; OK=$false; Text=$msg; ElapsedMs=$elapsed}
        }
        try {
            $raw=[Text.Encoding]::UTF8.GetString($Job.ReadTask.Result)
            $value=ConvertFrom-EchoRawBody $raw
            if (!$value -or $value.Length -gt 64000) { throw 'Invalid content' }
            Close-EchoRequest $Job
            return [pscustomobject]@{Done=$true; OK=$true; Text=$value; ElapsedMs=$elapsed}
        } catch {
            Close-EchoRequest $Job
            return [pscustomobject]@{Done=$true; OK=$false; Text='回复格式异常，请确认服务兼容 Chat Completions 并返回文本。'; ElapsedMs=$elapsed}
        }
    }

    # Phase 2B: SSE streaming line draining without blocking the UI thread.
    $updated=$false
    $steps=0
    while ($Job.LineTask -and $Job.LineTask.IsCompleted -and $steps -lt 64) {
        $steps++
        if ($Job.LineTask.Status -ne 'RanToCompletion') {
            Close-EchoRequest $Job
            $msg=if ($timedOut -or $Job.LineTask.Status -eq 'Canceled') {'请求超时。请稍后重试或更换服务。'} else {'流式连接中断，请重试。'}
            return [pscustomobject]@{Done=$true; OK=$false; Text=$msg; ElapsedMs=$elapsed}
        }
        $line=$Job.LineTask.Result
        if ($null -eq $line) {
            $final=$Job.Buffer.ToString().Trim()
            Close-EchoRequest $Job
            if ($final -and $final.Length -le 64000) {
                return [pscustomobject]@{Done=$true; OK=$true; Text=$final; ElapsedMs=$elapsed}
            }
            return [pscustomobject]@{Done=$true; OK=$false; Text='回复格式异常，请确认服务兼容 Chat Completions 并返回文本。'; ElapsedMs=$elapsed}
        }
        if ($line.StartsWith('data:')) {
            $payload=$line.Substring(5).Trim()
            if ($payload -eq '[DONE]') {
                $final=$Job.Buffer.ToString().Trim()
                Close-EchoRequest $Job
                if ($final -and $final.Length -le 64000) {
                    return [pscustomobject]@{Done=$true; OK=$true; Text=$final; ElapsedMs=$elapsed}
                }
                return [pscustomobject]@{Done=$true; OK=$false; Text='回复格式异常，请确认服务兼容 Chat Completions 并返回文本。'; ElapsedMs=$elapsed}
            }
            $delta=Get-EchoStreamDelta $payload
            if ($delta) {
                if (($Job.Buffer.Length + $delta.Length) -le 64000) {
                    [void]$Job.Buffer.Append($delta)
                    $updated=$true
                }
            }
        }
        $Job.LineTask=$Job.Reader.ReadLineAsync()
    }

    if ($timedOut) {
        Close-EchoRequest $Job
        return [pscustomobject]@{Done=$true; OK=$false; Text='请求超时。请稍后重试或更换服务。'; ElapsedMs=$elapsed}
    }
    if ($updated) {
        return [pscustomobject]@{Done=$false; OK=$true; Text=$Job.Buffer.ToString(); ElapsedMs=$elapsed}
    }
    return $null
}
