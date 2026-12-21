# Project ECHO 架构

Project ECHO 是主项目，七个 Echo 模块各自负责一类能力。第一阶段采用单进程结构，运行中的模块通过 PowerShell 函数和对象协作，无需启动服务器。

## 第一阶段的运行路径

```mermaid
sequenceDiagram
    participant D as Echo Desktop
    participant P as Echo Persona
    participant C as Echo Core
    D->>P: 读取角色目录和上次选择
    P-->>D: 已校验的角色列表与 ID
    D->>C: 创建会话，传入角色列表与偏好
    D->>C: 输入“专注 5”
    C-->>D: 角色文案、截止时间、专注表情
    D->>C: 查询剩余时间
    C-->>D: 剩余时间
    loop 每秒
        D->>C: tick
        C-->>D: 剩余时间或一次性到期通知
    end
```

### Echo Core

[Workflow.ps1](../src/Echo.Core/Workflow.ps1) 管理会话状态。外部事件只有 start、message 和 tick。到期由核心内部转成 due。界面不直接改写截止时间或拼接角色回复。核心不依赖 WPF、窗口控件或角色文件路径。

[workflow.json](../src/Echo.Core/workflow.json) 从上到下匹配，第一条命中即结束。新指令应位于通用 chat 前。动作由代码中的白名单实现。普通聊天按模式选择 LocalChat.ps1 或 ChatApi.ps1。ModelReplies.ps1 按会话管理请求和上下文。计时、取消、切换和查时间继续走本地指令。

### Echo Persona

[personas.json](../src/Echo.Persona/personas.json) 的第一项为首次启动角色。每个角色包含稳定的 id、名称、显示方式、欢迎语、问候、休息建议、学习提示、专注和结束文案。专注文案可引用 `{minutes}`。portrait 使用 assets 下的 PNG 文件名。内置 Claude（`claude`，默认）和牧濑红莉栖（`kurisu`）。桌面和网页均按角色选择本地台词、默认系统提示词和记忆。网页用 `echo_web_persona_v1` 保存选择，向 Workers AI 传递 `persona`。服务端只对 `kurisu` 启用红莉栖提示词，其他值回退到 Claude。

[Persona.ps1](../src/Echo.Persona/Persona.ps1) 校验配置并提供偏好读写。增加立绘角色时复制一条 portrait 记录，修改字段并放入图片。提交前注意检查 .gitignore 的图片白名单。角色轮换按配置顺序执行，无需在界面添加角色名判断。

桌面 `Live2D.ps1` 按 `*.echo.json` 建立角色模型表。4K 桌面模型和 2K 网页模型共用站姿协议，`folded` 表示 Claude 双手交叠或红莉栖抱胸，`relaxed` 表示自然垂手。同角色换姿势时交接手臂动作和物理状态。跨角色时两层模型在 240 毫秒内交叉淡化，不传递物理状态。减少动态效果时直接替换。

### Echo Memory

[Memory.ps1](../src/Echo.Memory/Memory.ps1) 提供无 WPF 依赖的长期记忆核心：按 `PersonaId` 严格隔离保存、查询、搜索、修改、置顶、删除与清空操作，使用原子文件替换读写 `%LOCALAPPDATA%\EchoDesktop\memory.json`，并提供有界的 `Format-EchoMemoryContext` 供可选 API 模式按开关注入系统提示词。[Desktop/Memory.ps1](../src/Echo.Desktop/Memory.ps1) 负责暮色电台「记忆」抽屉渲染与本地自然语言指令接线。

### Echo Voice

[Voice.ps1](../src/Echo.Voice/Voice.ps1) 不依赖 WPF，通过 Windows `System.Speech` 提供可中断的语音合成与按键听写。麦克风与语音合成默认关闭，`%LOCALAPPDATA%\EchoDesktop\voice.json` 仅保存语音设置，不含密钥或录音。测试使用模拟后端。

[Desktop/Voice.ps1](../src/Echo.Desktop/Voice.ps1) 连接暮色电台「语音」抽屉、输入框旁的按键说话、单条朗读与自然语言指令，并将朗读状态同步到 Live2D 口型。桌面也可通过 HttpClient 调用 GPT-SoVITS api_v2（/tts）、api_v1（原地址）或 OpenAI TTS（/v1/audio/speech）。早见沙织预设使用日文参考、中文输出。v2 可通过 /set_gpt_weights 和 /set_sovits_weights 手动切换权重。密钥仅在会话内存中。异步合成完成后调整 PCM 音量并播放，界面轮询状态，合成和播放均可打断，只有播放触发语音口型。

桌面 `voice.json` 的 `GsvEmotionRefs` 只接受 `calm`、`smile`、`happy`、`shy`、`sad`、`angry`、`surprised`、`focus`。每项必须有 `RefAudioPath`，可覆盖 `PromptText`、`PromptLang`、`Speed`。解析顺序为指定情绪、默认参考、`calm`。v1/v2 使用解析后的参考，OpenAI TTS 仅使用语速。v2 默认单批次、关闭并行，桌面可调 `GsvParallelInfer`、`GsvTopK`、`GsvTopP` 和 `GsvTemperature`。

[Start-EchoGsv.ps1](../scripts/Start-EchoGsv.ps1) 检查回环地址与端口，调用 [Python 包装器](../scripts/gsv_cors_wrapper.py) 在进程内给 `api_v2.APP` 添加 CORS 与私有网络预检支持。默认允许 ECHO Pages 主站、预览子域和 localhost、127.0.0.1 上的网页。只应向可信来源开放，跨域规则覆盖整个 API，包括权重切换接口。

网页默认使用 Web Speech，也可直接请求上述三种接口（默认 http://127.0.0.1:9880）。服务需允许网页来源跨域访问。中断时取消 fetch、暂停音频并释放对象 URL。非密钥字段保存在 localStorage 的 echo_web_voice_cfg_v1，密钥仅存 sessionStorage，麦克风和朗读开关每次加载均关闭。

### Echo Bridge（可选 QQ / AstrBot 适配器）

[AstrBotBridge.ps1](../src/Echo.Bridge/AstrBotBridge.ps1) 提供无 WPF 依赖的桥接核心，配合本机回环插件 [astrbot_plugin_echo_bridge](../integrations/astrbot_plugin_echo_bridge) 实现 AstrBot 与 Echo 的双向记忆同步、QQ 私聊/群聊 `@机器人` 事件流联动以及可切换的白名单接管模式。[Desktop/Bridge.ps1](../src/Echo.Desktop/Bridge.ps1) 接入暮色电台「QQ」抽屉与非阻塞轮询，[Start-EchoQQBridge.ps1](../scripts/Start-EchoQQBridge.ps1) 提供无界面命令行运行入口。桥接配置 `%LOCALAPPDATA%\EchoDesktop\bridge.json` 不包含任何令牌或密钥。

### Echo Desktop

[Desktop.ps1](../src/Echo.Desktop/Desktop.ps1) 是启动入口，组合角色数据、核心和 [Window.xaml](../src/Echo.Desktop/Window.xaml)。窗口负责按钮、表情、立绘缓存、系统提示音和每秒时钟。系统提示音独立于 Echo Voice。

## 实施顺序

| 阶段 | 交付目标 | 验收条件 |
| --- | --- | --- |
| 1 · 已完成 | Echo Core、Echo Persona、Echo Desktop 分离 | 断网可运行，切换视图不重置计时，旧角色 ID 回退到 Claude |
| 2 · 已完成 | Echo Core 可选模型与短期上下文 | 可选择本地规则或模型，网络超时可取消，计时不中断，测试使用模拟响应 |
| 3 · 已完成 | Echo Memory | 用户主动保存、查询、修改、删除记忆，默认按角色隔离 |
| 4 · 已完成 | Echo Voice | 可选语音合成与按键说话，支持中断，默认关闭麦克风 |
| 5 | Echo Mobile | 设备配对、撤销和跨端消息，复用核心事件 |
| 6 | Echo Robotics | 先用模拟设备验证表情和状态同步，再接实际硬件 |

## 边界

第一阶段不依赖外部服务。规划中的两个模块（Mobile、Robotics）暂不建立空实现。Echo Voice 默认关闭麦克风，按键说话才启动听写，ECHO 不保存录音。网页语音服务可能由浏览器在线处理。

M2 的密钥由进程环境提供，也可在模型设置里临时输入，角色配置、记忆文件、桥接配置和日志均不记录密钥或令牌。QQ / AstrBot 桥接作为可选本地回环适配器提供，默认关闭。AnimaVN、n8n 可按同样边界作为后续适配器接入。
