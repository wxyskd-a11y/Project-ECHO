# Project ECHO

回响计划是一款从 Windows 桌面起步的个人陪伴助手。默认离线运行，支持专注计时、本地规则和可选的模型对话。内置 **Claude（默认 · 暮色电台）**、**牧濑红莉栖（夜间实验室）** 与 **GPT 龙娘（月下拾光）** 三位常驻角色。点击角色切换按钮或输入「切换角色」，正在运行或暂停的专注计时都会保留。角色与对话模型可分别选择。

[English](README_EN.md) · [线上官网与 Live2D 预览](https://project-echo-254.pages.dev) · [架构与实施顺序](docs/architecture.md) · [运行与测试规范](docs/spec.md) · [GPT 龙娘交付说明](docs/gpt-dragon-delivery.md) · [自动测试](https://github.com/wxyskd-a11y/Project-ECHO/actions)

## 快速开始

在 Windows 上下载并解压完整项目，双击 [start.cmd](start.cmd)。需要 Windows PowerShell 5.1 和 WPF，无需安装第三方依赖。拖动标题栏可移动窗口。

<img src="docs/desktop.png" width="684" alt="Project ECHO 桌面客户端中的 Claude">

默认进入「暮色电台」。左侧可发送消息，右侧显示角色和专注计时。按 Enter 发送，Shift + Enter 换行。点击「新对话」另开会话，通过「会话」切回之前的记录和草稿。消息与草稿只留在当前进程，退出即清空。各会话共用当前角色和计时器。

点击「信号站」可切换到紧凑视图，标题栏的对话图标可以切回。两种视图共用一个视频播放器和计时状态。

1. 输入「你好」或「我在学循环」，看看 Claude 的回答。
2. 点击「开始专注」默认计时 25 分钟，或在信号站用加减键调整时长。支持暂停、恢复和结束。也可以输入「专注 5」。
3. 计时期间可在暮色电台和信号站间切换，剩余时间保持不变。
4. 到点后窗口恢复，并播放系统提示音。可以提前输入「取消」。关闭窗口会结束计时。

信号站标题栏的图片按钮可选择本机壁纸或显示 Q 版角色。背景选择只在本次运行有效。斜箭头切换标准与放大窗口。

麦田视讯使用本机 runtime/field.mp4 和 runtime/field.jpg（封面），私人素材不随仓库分发。缺少这些素材时使用 Q 版角色。影片静音循环，最小化时暂停。系统关闭动态效果时使用静帧。

桌面端仅在本机保存角色偏好、今日计划、主动保存的长期记忆与语音设置。语音配置不含密钥，不保存录音或聊天流水。麦克风、自动朗读、开机启动与云端服务默认关闭。

## 线上官网与网页端 Live2D 舞台

无需下载安装即可在浏览器直接体验 Project ECHO 三场景主题与三位常驻角色 Live2D 舞台。

- **在线预览**：https://project-echo-254.pages.dev （由 Cloudflare Pages 直接从本仓库 `site/` 目录自动构建部署）
- **实时 Live2D 交互舞台**（[site/live2d](site/live2d)）：支持全页鼠标视线跟随、镜头切换（近景 / 中景 / 全身）、三角色专属主题场景与转场（Claude 暮色电台 · ECHO 日轮、牧濑红莉栖夜间实验室 · Nixie 辉光管、GPT 龙娘月下拾光 · 天龙座星座图），以及摸头、招手、戳脸、轻触龙角/龙尾、互动小蓝云等动作与表情联动；开启系统减少动态效果时自动回退静帧立绘。
- **浏览器互动试玩**支持免费 Workers AI、自定义 OpenAI 兼容接口和本地规则。舞台和聊天区的角色选择同步，浏览器会记住上次选择。切换角色会重开网页对话。网页记忆按角色分开，仅在当前页面内保留。首次访问默认开启角色朗读，点击角色、切换角色或聊天后播放，关闭后浏览器会记住静音选择。麦克风每次加载默认关闭。开启麦克风后按键才会请求权限，识别文字可先修改再发送。浏览器语音服务可能联网，在线对话会发送消息及已启用的记忆上下文。

## 项目架构

实线表示已接通的调用，虚线表示规划中的连接。

```mermaid
flowchart LR
    Desktop["Echo Desktop · Windows"] --> Core["Echo Core · 事件与对话"]
    Desktop --> Persona["Echo Persona · 角色配置"]
    Persona -->|角色数据| Core
    Mobile["Echo Mobile · 移动端"] -.-> Core
    Robotics["Echo Robotics · 实体机器人"] -.-> Core
    Core --> Memory["Echo Memory · 长期记忆"]
    Core --> Voice["Echo Voice · 语音"]
```

| 模块 | 当前进度 |
| --- | --- |
| [Echo Core](src/Echo.Core) | 本地规则、事件路由、专注状态与提醒 |
| [Echo Persona](src/Echo.Persona) | 角色配置、立绘校验、角色偏好 |
| [Echo Desktop](src/Echo.Desktop) | WPF 悬浮窗、视图切换和交互 |
| [Echo Memory](src/Echo.Memory) | 用户主动管理的长期记忆（按角色隔离与可选上下文注入） |
| [Echo Voice](src/Echo.Voice) | 可中断的离线朗读、按键说话与 Live2D 口型联动，默认关闭麦克风 |
| Echo Mobile | 规划中，手机端配对与交互 |
| Echo Robotics | 远期，实体设备连接 |

## M2 自定义模型

在暮色电台或信号站顶部打开「模型设置」（或直接点击暮色电台顶部的模型名称），填入地址、模型 ID 和密钥，按「测试连接」或直接「保存并应用」。测试会向指定服务发送一条简短请求，可能计费。

- 使用 OpenAI 兼容的 Chat Completions 接口，默认开启 **SSE 流式输出**（实时逐字显示，服务不支持时自动回退为非流式 JSON）。可填 `https://api.example.com/v1` 或完整的 `/chat/completions` 地址。只允许 HTTPS，本机回环地址还可以使用 HTTP 和空密钥。
- 支持保存多套**配置预设**（地址、模型、流式开关、温度、超时秒数、自定义系统提示词）并一键切换，保存在 `%LOCALAPPDATA%\EchoDesktop\model.json`，不含任何密钥。手填密钥按接口地址仅保存在当前进程内存，更换到未配置密钥的新地址时会清空输入框。
- 自动配置时，在启动前设置进程环境变量 `ECHO_API_BASE_URL`、`ECHO_MODEL`、`ECHO_API_KEY` 及 `ECHO_CHAT_MODE=api`（可选 `ECHO_STREAM`、`ECHO_TEMPERATURE`、`ECHO_TIMEOUT_SEC`、`ECHO_SYSTEM_PROMPT`）。环境地址配置优先于本地文件。不要把密钥写入仓库。
- 仅普通聊天发送给服务商，包括系统提示词和本会话最近最多 6 轮成功对话。支持流式中断（保留已生成内容）、一键「重试上一条」、单条回复「复制」以及模型响应耗时显示，等待期间仍可正常使用本地计时和帮助。

## 今日计划表与主动陪伴

在暮色电台顶部点击「计划」可打开侧边计划抽屉，或在对话中直接使用自然语言管理日程：

- **快捷指令**：输入「安排 20:30 复习循环 30分钟」「今日计划」「完成计划 1」「删除计划 1」，均在本地即时处理，不消耗模型额度。
- **与专注计时联动**：点击某条计划旁的 `▶` 直接按该任务时长开启专注；倒计时自然结束时会自动勾选完成并播报专属反馈。计划保存在 `%LOCALAPPDATA%\EchoDesktop\plan.json`。
- **克制的主动陪伴**：支持「静默 / 柔和 / 活跃」三档模式与免打扰时段（默认 `23:30–07:30`）。计划到点触发一次提醒；空闲后最多轻声搭话一次直到你恢复互动，绝不连续刷屏。默认使用零费用本地问候，也可勾选「主动搭话调用 API」交由自定义模型生成，或点击「搭话」随时体验。

## M3 · Echo Memory 长期记忆

在暮色电台顶部点击「记忆」打开长期记忆侧边抽屉，或在对话中使用本地自然语言指令管理当前角色的专属记忆：

- **主动保存与标签**：在抽屉表单添加，或直接输入「记住 我正在学 C 语言」「记住 #偏好 喜欢晚上 9 点后专注」。支持按内容或标签实时搜索，以及 `★` 置顶排序。
- **查询、修改与删除**：支持「查看记忆」「搜索记忆 关键词」「修改记忆 1 新内容」「置顶记忆 1」「删除记忆 1 / 关键词」「清空记忆（需二次确认）」，全部在本地处理，不消耗模型额度。
- **严格按角色隔离**：每条记忆绑定所属 `PersonaId`，存储在 `%LOCALAPPDATA%\EchoDesktop\memory.json`（原子写入，不含任何密钥）；切换角色时记忆列表、清空操作与模型注入均互不串扰。
- **可选模型上下文注入**：勾选抽屉底部的「对话时注入模型上下文」（默认开启）后，在 API 模式下会把当前角色置顶及近期记忆（受条数与字符上限约束）注入系统提示词；关闭后绝不随请求发送。

## QQ 与 AstrBot 桥接（可选）

如果你本机已经通过 AstrBot + NapCat 连接了 QQ，可以在不改动原有 QQ 连接的前提下，将 QQ 消息与 AstrBot 长期记忆桥接到 Project ECHO：

- **安装 AstrBot 桥接插件**：仓库提供 [astrbot_plugin_echo_bridge](integrations/astrbot_plugin_echo_bridge)，运行 `powershell -ExecutionPolicy Bypass -File scripts\Install-AstrBotBridge.ps1 -AstrBotDataDir C:\AstrBot\data` 后在 AstrBot 管理台重启即可。插件仅监听本机回环 `http://127.0.0.1:6189`，通过 `plugin_data\astrbot_plugin_echo_bridge\bridge_token.txt` 的随机本地令牌鉴权。
- **双向记忆同步**：支持只读拉取 AstrBot「我会永远陪着你」(`companion-v2.sqlite3`) 与「Amadeus 手记本」(`notebook.db`) 的长期记忆到当前角色（自动去重并保留置顶/标签），同时将 Echo 本地新增记忆反向同步给 AstrBot（默认仅注入私聊上下文以保护隐私）。AstrBot 离线时仍可通过本地只读兜底拉取记忆。
- **QQ 共存联动与可切换接管**：在暮色电台顶部点击「QQ」打开桥接抽屉。默认「共存联动」模式下，AstrBot 继续正常回复 QQ，Echo 同步展示私聊及群内 `@机器人` 对话流并触发 Live2D 反馈；也支持随时切换为「Echo 接管」白名单回复（带心跳租约保护，关闭 Echo 后自动恢复 AstrBot 原回复），以及通过抽屉或对话指令（`同步记忆`、`QQ状态`、`发QQ <QQ号> <内容>`、`发QQ 群 <群号> <内容>`）交互。
- **独立无界面运行**：纯 PowerShell 核心 [Echo.Bridge](src/Echo.Bridge/AstrBotBridge.ps1) 不依赖 WPF，可运行 `powershell -ExecutionPolicy Bypass -File scripts\Start-EchoQQBridge.ps1`（或加 `-SyncOnly` 仅同步记忆）在命令行后台常驻。配置文件保存在 `%LOCALAPPDATA%\EchoDesktop\bridge.json`，不含任何密钥或令牌。

## M4 · Echo Voice 语音合成与按键说话

在桌面端暮色电台打开「语音」抽屉，按需开启 Windows 离线合成，选择自动朗读或只朗读单条回复。麦克风默认关闭，开启后按住输入框旁的说话键听写。可用语音与识别语言取决于系统安装的语音组件。

桌面「语音」和网页「语音设置」均支持 GPT-SoVITS（api_v2、api_v1 或 OpenAI TTS 兼容接口）。先启动服务（默认 `http://127.0.0.1:9880`），选择「早见沙织（中日跨语）」预设，填入服务端可读的参考音频路径及对应日文台词，试听中文朗读。预设不含模型或音频。桌面 GSV v2 可选填 GPT 和 SoVITS 权重路径并手动切换。

桌面端可在 `%LOCALAPPDATA%\EchoDesktop\voice.json` 中添加 `"GsvEmotionRefs": {"happy": {"RefAudioPath": "happy.wav", "Speed": 1.1}}`。可选填 `PromptText` 和 `PromptLang`。朗读优先采用固定的 Live2D 表情，否则根据回复和心情选音。未匹配时使用默认音频，默认路径为空时尝试 `calm`。桌面与网页 v2 默认关闭并行推理，独显用户可在桌面抽屉开启。

网页连接本机 v2 时，将 `ECHO_GSV_DIR` 设为含 `api_v2.py` 的目录，运行 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-EchoGsv.ps1 -DryRun` 检查命令，去掉 `-DryRun` 后启动。可用 `-PythonExe` 指定解释器，或用 `-AllowOrigin` 添加可信网页来源。启动器仅监听回环地址，无需修改 GPT-SoVITS。

桌面 API Key 仅保存在内存中，网页密钥仅存于当前标签页的 `sessionStorage`。参考路径和台词会随设置保存在本机。网页每次加载默认关闭朗读和麦克风，跨域调用需服务端允许本站来源。

朗读时当前角色的 Live2D 口型随播放状态联动。点击「停止朗读」、按 Esc、按键说话或发送新消息都可立即打断。也可直接输入本地指令 `语音状态`、`开启朗读`、`关闭朗读`、`朗读 …`、`停止朗读`、`开启麦克风`、`关闭麦克风`。

## 三角色全身 Live2D 舞台

桌面版从 `runtime/live2d/model/` 读取本机模型包，网页版从 `site/live2d/model/` 读取网页模型包。桌面安装 Cubism 运行库后，将 `Claude`、`Kurisu` 与 `GptDragon` 目录放在模型根目录，保留各自的标记、贴图和物理文件。

- **牧濑红莉栖**：使用 `Kurisu/Kurisu.model3.json`（自然垂手）和 `Kurisu/Folded/KurisuFolded.model3.json`（抱胸）。两种站姿齐备时默认抱胸中景。切换角色沿用当前站姿，桌面缺少红莉栖模型时显示 `assets/kurisu.png`。
- **GPT 龙娘（月下拾光）**：使用 79 层精修网格骨骼模型（`GptDragon/`，含 4× 超采样手绘紫晶瞳孔、92px 原画级眼距、16 种傲娇清冷性格表情、0 穿模双臂动作、120Hz 丝绸衣裙流苏物理与独立生命系统小蓝云），配套「月下拾光」主题场景与专属本地语音扩展接口；桌面缺少模型时自动回退 `assets/gpt.png`。详见 [docs/gpt-dragon-delivery.md](docs/gpt-dragon-delivery.md)。

### Claude 模型兼容性

- **整张原画版**使用 `"profile": "original"`。一张完整纹理绑定一个 ArtMesh，基础版默认近景。轻点头部触发歪头、眨单眼或侧耳倾听，轻点身体触发点头、闭眼深呼吸或摇头。视线、呼吸、发梢、裙摆和轻微唇动都在同一张图上完成。
- **整图站姿扩展**在上述标记中增加 `"armRig": 1`，默认中景。自然垂手时，只有手动选择展臂或左右手示意才会抬手，结束后双手回到身侧。对应的双手交叠版还需 `"folded": 1` 和 `Claude/Folded/ClaudeFolded.model3.json` 及其配套文件。两版齐备时默认双手交叠，在形象菜单的「Claude · 站姿」里可随时切换，当次选择不写入设置。切换站姿时通过三段式动作预备与姿态交接实现「交叠 ↔ 垂手」自然衔接；招手（`wave`）与扶胸（`heart`）具备肩→大臂→肘→腕→手掌层级延迟、柔和弧线与掌指张合表现，桌面端（[claude-original.js](src/Echo.Desktop/live2d/claude-original.js)）与网页端（[site/live2d/claude-original.js](site/live2d/claude-original.js)）共用同一套控制器逻辑。
- **分层版**使用 `"profile": "portrait"`，默认近景。肩、肘、腕和手型有独立绑定，支持挥手、托腮等动作。`palm` 指向张开手掌的 ArtMesh ID，供掌心花火定位。
- 早期没有 `profile` 字段的专用包保留原来的全身视角和动作映射。

通过形象菜单选择「Claude · 全身」「Claude · 近景」或「Claude · 动作」。整图版和分层版支持平滑切换镜头。系统开启减少动态效果后直接切换，并保持角色静止。说话口型根据流式回复与朗读状态模拟，无需摄像头和麦克风。

可以通过形象菜单切换到其他模型，再选择当前角色的镜头返回。切换角色时保留已选第三方模型。Claude 未安装专用模型时仍可使用原有 WebGL 立绘。运行 `node tests/Motion.js` 检查各套动作控制器。

## M2.5 · Echo Motion

在暮色电台右下角打开形象菜单，选择「Claude · 动作」预览挥手、整理头发、扶胸、托腮、双手交叠或舒展双臂。需先启用 Claude 的 WebGL 全身或近景视角。专注、等待回复、流式输出和系统减少动态效果期间，手动动作会暂停使用。

- 柔和或活跃模式启动时挥手，点头部整理头发，点身体扶胸。等待当前会话的模型回复时托腮，流式输出时扶胸并配合口型，进入专注后双手交叠。
- 在下面的全身素材基础上，`runtime/claude-live/body.png` 是 887×1774 的无手臂底图，`arms.png` 是 1774×887 的上臂、前臂、自然手和张开手掌图集。分层素材缺失或尺寸不符时沿用原立绘。手臂采用双骨骼逆向运动学，肩部跟随身体网格。转头通过二维曲面投影模拟，只适合正面的小角度转动。
- 如需调节，可在同目录新建 `motion.json`，保存后重启。下面依次为转头幅度、待机摆动幅度和头肩跟随速度。前两项范围 0–1.5，速度范围 0.5–1.5。默认均为 1。

```json
{ "turn": 1.0, "sway": 1.0, "follow": 1.0 }
```

开发验证可运行 `node tests/Motion.js`。桌面客户端本身不依赖 Node.js。

## 动作差分与可选 Live2D 舞台

在暮色电台右下角打开形象菜单，可切换 Claude 的全身和近景。切换视角不会重启计时或清空对话。启用 WebGL 时会暂停并隐藏麦田视讯，避免两个人物重叠。

本地 WebGL 舞台使用 WebView2、PixiJS 和 `runtime/claude-live/` 下的六张 860×1088 透明表情图（gentle、blink、talk、silent、active、focus）。同目录可选的 `full.png` 是与这套表情对齐的 887×1774 全身立绘。它存在时默认显示全身，缺少时沿用近景。表情和骨骼位置按这套图的坐标设计。个人立绘和运行库均不随仓库分发。

- **三档动作与氛围差分**：「静默 / 柔和 / 活跃」会实时联动角色立绘呼吸与摆动幅度、拱门光晕亮度、暖金浮尘节奏与麦田视讯播放倍速；点击暮色电台或信号站的角色画面可触发弹跳反馈与模式专属互动轻语。
- **本地差分素材槽**：可将自定义差分素材放入 `runtime/`（`field-silent.mp4` / `field-active.mp4` 或 `claude-silent.png` / `claude-active.png`，均不入库），切换模式时自动生效，缺失时无缝回退默认素材。
- **可选 Live2D 舞台（WebView2）**：支持加载你本机的 Cubism 4/5 模型（`*.model3.json`），支持鼠标视线跟随、点击触发 Motion、流式输出口型动效，以及「静默 / 柔和 / 活跃 / 专注」自动切换 Expression 与 Motion。运行 `powershell -ExecutionPolicy Bypass -File scripts\Setup-Live2D.ps1` 准备运行库，再将 `live2dcubismcore.min.js` 放入 `runtime\live2d\vendor\`、模型放入 `runtime\live2d\model\` 即可自动启用；未配置模型时默认使用麦田视讯与动作差分。

## 开源协议

Project ECHO 仓库内原创源代码采用 [MIT License](LICENSE) 开源。`site/live2d/vendor/` 下的第三方运行库遵循各自原协议；`runtime/` 下的本机私人素材不随仓库分发。
