# Project ECHO · GPT 龙娘技术规格（Stage 1）

2026-12-29 · `feat/gpt-dragon-girl` · 代码基线 `af32506` · 交 Antigravity 审查  
**决定**　第三位常驻角色用 `gpt` / `GPT 龙娘` / 资源目录 `GptDragon`。先交付可导入 Cubism 5.3 的分层 PSD 和可运行的 PixiJS 网格角色。保留官方 Cubism 导出路径，运行时按能力选后端。小蓝云始终由独立实体驱动。

本轮依据 [共享进度](gpt-dragon-progress.md)、[现有架构](architecture.md)、工作树源码、用户原画、本机只读探测及下列官方手册。第 1、2 章标明现状。其余接口、数字、文件及验收线均为后续实施规格。未生成模型、安装依赖、改变授权或用户配置。Stage 0 绿灯来自共享记录，本轮未重跑会写文件的工作流或 WPF 套件。

## 1. 现有架构与双角色（Claude / 牧濑红莉栖）完整盘点

### 1.1 数据流与不可破坏的边界

- `start.cmd` / `start-pet.cmd` → Windows PowerShell STA → `Desktop.ps1` → Persona 加载、Workflow、Window 与 Lounge → 主舞台或桌宠。首项 Claude 为缺省和未知偏好回退。顺序固定 `claude → kurisu → gpt → claude`。保留「切换角色」循环与直接选择两种入口。只把已知 ID 作为目录注册表的键，不能从输入拼接路径。`-PreviewPersona gpt`、`-TestUI` 不写真实偏好。
- 两位旧角色均有 `model/<Name>/<Name>.model3.json` 与 `Folded/<Name>Folded.model3.json`。`<Name>.echo.json` 版本 1、`profile=original`、`armRig/folded/rich=1` 使双姿态生效。Claude 默认双手交叠，红莉栖抱胸，另有自然垂手。保留原站姿偏好、构图、口型、情绪、Claude 掌心效果（如资源支持）、红莉栖袖形与胸前接触约束。同角色切姿传递物理，红莉栖采用单模型换入，旧角色间正常动效交叉淡入 240 ms。跨角色清空物理。第三角色用单套网格，抱云是动作，绝不能改写 `PreferFolded`。
- 主舞台 `echo.stage` 由 WebView2 加载脚本，`echo.vendor` 与 `echo.model` 指向本机运行目录，`echo.claude` 服务 Claude 专用回退。桌宠另有 DirectComposition WebView、消息队列与透明命中掩码。网页使用独立 iframe 和相对 URL。三者共享行为协议，分别实现宿主适配。用户选中的第三方模型、静态立绘模式、旧角色资源缺失回退均须保留。
- 【改】表示后续改动点，【核】表示保持通用实现并回归，【增】表示拟新增。下表每组以分组路径为根。行号均指本次基线。

### 1.2 桌面与服务文件清单

|路径|现状与实施要求|
|---|---|
|`src/Echo.Persona/personas.json`【改】、`Persona.ps1`【核】|末尾追加 `id/name/view=portrait/image=gpt.png` 及 `welcome/greeting/rest/study/focus/finish/praise/success/struggle/fallback`。`Get-EchoPersonas` 校验唯一性并直接 Resolve-Path，须先落地 `assets/gpt.png`，打包缺图会使全体启动失败。|
|`src/Echo.Core/Workflow.ps1`、`workflow.json`【核/按需改】|`New-Companion` 依偏好选择，`Invoke-CompanionEvent` 已按 Count 取模。无需写死 3。若增加「切换到 GPT 龙娘」在 chat 前匹配注册别名，直接选中并复用一次切换事务，禁止循环模拟多次切换。|
|`src/Echo.Core/LocalChat.ps1`、`ChatApi.ps1`【改】|前者复用疲劳、失败、夸奖等优先顺序，保留 Kurisu 专有 assistant 触发。补龙角、云、雪等本地意图。后者在 `Get-EchoDefaultSystemPrompt` 通用分支前加入 GPT，`New-EchoMessages` 保留自定义提示及上下文限制。|
|`src/Echo.Core/Presence.ps1`【改】|`Get-EchoTapReply` 目前非 Kurisu 走 Claude 文案。新增独立表及冷却。`Get-EchoTextEmotion` 兼容旧标签。`Find-EchoStageVariant` 的状态素材与壁纸分开。`Find-EchoLive2DAssets` 递归搜 `*.model3.json`，需另设 `RigReadyGpt`，不能要求 Cubism Core、display 和任一旧模型全部可用。|
|`src/Echo.Core/Proactive.ps1`、`Subtitles.ps1`【改】|保留静默时段、间隔、计划优先及忙碌判定。补日文主动提示与动态翻译。`Get-EchoKnownJapaneseLines` 的集合、分流和返回对象现仅两人，改按 ID 建表，兼容 `.claude/.kurisu`。|
|`src/Echo.Core/Planner.ps1`、`DesktopPet.ps1`【核】|保持全局计划、桌宠配置、屏幕边界和穿透设置。检查缩放、边缘贴靠和透明区。|
|`src/Echo.Life/Life.psm1`、`LifeEvents.ps1`、`LifeRules.ps1`、`LifeState.ps1`【核】，`src/Echo.Desktop/LifeBridge.ps1`【增】|独立的多 ID 内存引擎。桌面尚未接入该模块。桥接器负责事件、时钟与幂等，规则层保持确定性，见 6.5。|
|`src/Echo.Memory/Memory.ps1`【核】、`src/Echo.Desktop/Memory.ps1`【核】|已有 PersonaId，继续共用 `memory.json`。对读写、检索、删除、编辑状态、注入逐项做三人隔离测试。|
|`src/Echo.Bridge/AstrBotBridge.ps1`【核】、`src/Echo.Desktop/Bridge.ps1`【改】|现 `$ctxKey` 只按 UMO 或类型和目标划分。补 persona 维度，拉取、推送、接管与异步回包都绑定发起角色。|
|`integrations/astrbot_plugin_echo_bridge/{main.py,http_server.py,bridge_store.py,_conf_schema.json}`【核】|检查显式 persona_id 传递、缺省分支和外部记忆来源。存储主键已有 (persona_id,id)。禁止把无归属的远端条目自动复制给三人。|
|`src/Echo.Voice/Voice.ps1`【改】|`Get-EchoPersonaVoiceSpec`、缓存路径、模型发现、ReadyPersonas、Set-EchoVoicePersona、播报文案都有限定。分离角色存在与音源可用两种状态。|
|`src/Echo.Voice/PersonaSpeech.py`、`PersonaSpeechHttp.py`【改】|消除非 Claude 默认套 Kurisu 参考、版本、情绪及未知语音默认为 Claude 的风险。覆盖目录、profile、catalog、warm、管道、HTTP、缓存与健康检查。|
|`scripts/Start-EchoWebVoice.ps1`【改】、`Start-EchoGsv.ps1`【核】|同步 ValidateSet、启动说明、可用音源枚举。无 GPT 权重时旧音源仍能独立启动。|

**以下路径相对 `src/Echo.Desktop/`。**

|文件|接入点|
|---|---|
|`Desktop.ps1`【改】|`Submit-Message` 捕获 previous，`Update-CompanionView` 中 LastRole 只提交一次。同步标题、偏好、记忆、语音、主题、Life、舞台。129 行本地 chatTurn 限定两人。保留暂停文本、计时与通知。|
|`Lounge.xaml`、`Lounge.ps1`、`Window.xaml`【改】|Change、SwitchRole、电台与信号站标题、Invitation、Speaker、肖像布局、菜单及焦点状态。角色名单动态生成。替换固定暖色及第 405 行旧双人语音提示，保留历史消息作者与朗读 ID。|
|`Theme.ps1`【增】、`Backdrop.ps1`、`Dust.ps1`【改】、`Emblem.ps1`【核】|背景现仅 Claude hero 可播，粒子硬编码暖色。统一解析主题、背景源、播放状态、粒子色和徽记色，保留麦田与自选图片。|
|`Live2D.ps1`【改】|54–110 行识别 bundle，启动/ready/error、`Get-StageConfig`、`Get-Live2DStatePayload`、`Set-KurisuChatTurn`、`Set-EchoLive2DExpressionPin`、指针过滤、`Switch-EchoPersonaLive2D` 和关闭均分派到后端。保留旧函数签名及第三方模型 `$custom` 早退。切 GPT 不得覆盖 Cubism 用户配置。|
|`Presence.ps1`、`ModelReplies.ps1`【改】|`Invoke-CompanionStageTap` 的默认弹跳、Claude 特效与通用重算情绪在 GPT 分支隔离。增加精细区域、16 表情菜单、构图及动作。后者 66/111/170 行处理流式、完成、发起。扩展能力分派，取消、重试、主动回复及过期回调均受守卫。|
|`Voice.ps1`、`Planner.ps1`【改】，`ModelSettings.ps1/.xaml`【核】|自动换声、单条手动朗读、语音抽屉、计划到点、主动陪伴、用户模板与清空上下文。模型预设和凭证不随主题迁移。|
|`DesktopPet.ps1`【改】|气泡内嵌 XAML、托盘、静态 PNG 掩码、`Get-EchoPetStageConfig`、695 行就绪门槛、767/838 行双 URL 取值、`Step-EchoPetFastTick` 消息与失败回退都要覆盖。桌宠禁止壁纸。|
|`DesktopPetLive2D.cs`【改】、`DesktopPetHost.cs`、`StageRegion.cs`【核】|现鼠标抬起才合成快速 down/up。新增按住摸头仲裁、捕获丢失取消。保留 WM_NCHITTEST、DPI、拖拽、窗口裁剪、完全穿透及静态宿主。|
|`live2d/stage.html`【改】|`echoStage.init/loadModel/setState/setPointer/setFraming/setWallpaper/requestAlphaMask/renderFrame` 按后端转发。GPT 绕开 Live2DModel.from、internalModel、旧模型手臂索引、头身二分与双重 ticker。|
|`live2d/claude-original.js`【核】|旧 `EchoOriginal.bind`、反应、挥袖与换姿保持。复用已公开的 `japanesePhonemes/buildMouthTimeline`，不把 GPT 传给双人控制器。|
|`ClaudeStage.ps1`、`live2d/{claude_rig.html,claude-cubism.js,claude-portrait.js,motion.js}`【核】|保留 Claude 原生精灵、专属 WebGL、旧 Cubism 适配与姿态路径，检查启动时 Claude 自动激活不会覆盖 GPT。|

### 1.3 Web、资源与交付

|文件|改动与兼容条件|
|---|---|
|`site/index.html`【改】|顶部和聊天栏两组按钮都加第三项，更新 aria-pressed、alt、iframe title、输入提示、角色介绍及试听说明。保留 `kurisu-expressions`，GPT 单独 16 项。|
|`site/app.js`【改】|`PERSONAS`、字幕字典、focus 正则、`echo_web_persona_v1`、URL 预览、`applyPersona`、2552 行二选一、消息与表情固定、tapWhispers、chatTurn、BYOK、speechPayload、静态音频、分句流、语速及 samples 全查。按自有键白名单校验，预览不落盘。试听无文件也须有可读示例，防 `lines.length` 空值。|
|`site/styles.css`【改】|作用域变量、拱框、三按钮换行、窄屏字幕、焦点与减少动效。`.is-claude` 目前兼作助手消息样式，保持旧选择器，新增中性类。|
|`site/live2d/stage.html`【改】、`site/live2d/claude-original.js`【核】|`MODELS`、requestedPersona、316 行 switchStance 白名单、468 行首载、消息、tap、缩放和错误恢复均需识别自定义渲染。两端 stage 和旧 JS 有差异，不能整文件互拷。|
|`functions/api/chat.js`【改】|143/159/197 行分别为人设、记忆称呼、请求归一化。合法 GPT 进入独立分支，未知维持 Claude。保留请求清洗、流式、速率与服务端系统消息。|
|`functions/api/tts.js`、`site/audio/manifest.json`【改】|211/248 行能力和角色路由同步。授权音频到位才登记 `site/audio/gpt/`，不能用其他人音频占位。|
|`scripts/Setup-Live2D.ps1`、`.gitignore`【改】|93 行仅复制两目录。独立复制并验证 GptDragon 运行包。`runtime/` 与 `*.png` 被忽略，明确放行 `assets/gpt.png`、`site/assets/gpt.png` 与 Web 图集。桌面高精包、工作 PSD、壁纸走有校验清单的单独分发，干净克隆须能从网页包降级。|
|`wrangler.jsonc`、`site/_headers`（如使用）、`README.md`、`README_EN.md`、`docs/architecture.md`【核/交付时更新】|确认网站根、静态文件、缓存版本、视频体积与回退。更新支持矩阵和安装步骤，不承诺未提供的音色或官方模型。|

两端 `live2d/`【增】同源 `gpt-dragon-rig.js`、`gpt-dragon-cloud.js`、`gpt-dragon-behavior.js`、`gpt-dragon-speech.js`。以桌面源为主，构建复制到站点并比对散列。模型、目录和清单见 2.3。`assets/gpt.png` 与站点副本采用带云的完整静态图，运动舞台不叠画该图。

### 1.4 测试中的双人假设与零回归策略

|测试位置|实际断言与后续动作|
|---|---|
|`tests/Run.ps1:7–14,33–36`|第 8 行唯一直接 `$profiles.Count -eq 2`。改为精确有序 ID 三元组、唯一、三张图可解析。加 gpt 偏好恢复和第二次切到 gpt，第三次回 Claude。逐次验证同一 Deadline、Mood、只通知一次。保留 unknown 回退及单人/双人夹具。|
|`tests/Desktop.ps1:117–141,194–198`|电台 Change 与信号站 SwitchRole 均两步返回。两处增加 GPT 暂停态、标题、Invitation、背景及回切断言，不能跳过旧检查。|
|`tests/Model.ps1:342–366`|四次 SwitchRole 隐含两轮循环。分别显式走 Kurisu→GPT→Claude，再验证原离线 Kurisu cue。补 GPT 请求、取消、流中切人、迟到回包。|
|`tests/MemoryUI.ps1:17–25`、`VoiceUI.ps1:183–198`、`DesktopPetUI.ps1:7–8,29–50`|二次切换预期 Claude。插入 GPT，验证空记忆、新增及隔离、停旧声、旧消息按原作者重读、第三张掩码及气泡，最后恢复 Claude。保留 [0]/[1] 次序测试。|
|`tests/Original.js:834,969`|明确 `['claude','kurisu']` 测逐音素和动作中说话。保留原二人专属夹具，另用 GPT 驱动跑同一音素样本和所有动作。`KurisuSleeve.js` 由 Original 调用。|
|`tests/VoiceCore.ps1:363,372,390,415–472`|双人规格、假文件循环、管道、切声、缓存、口型。补三人和只装旧两人两种夹具，保留 Claude 0.95、Kurisu 1.0、未知空值。|
|`tests/PresenceCore.ps1:60–75,104`|[1] 是 Kurisu，新增 GPT 区域、去重、专注和缺资源。`Models.Count -eq 2` 是两个合成模型文件，保持 2。|
|`tests/SubtitlesCore.ps1:34–51`|已遍历全部角色和 25 分钟模板。50–51 行只检查两人各 ≥35 句及拼接。追加 GPT ≥35、逐句翻译、去重与占位符测试。|
|`tests/WebChat.js:146–175,313–361`|现 `['kurisu','unknown']` 和两人 TTS。加 gpt 提示、记忆名、标签、安全清洗、音源缺失与响应头。消息数/调用次数 2 不改。|
|`tests/{LifeCore,MemoryCore,PlannerCore,PlannerUI,DesktopPetCore,BridgeCore,BridgeUI}.ps1`、`BridgePlugin.py`|保留通用 ID、记录条数与计划断言。增三人同名记忆、跨人专注所有权、QQ 同一目标隔离、事件重放与失效回调。|

`tests/Desktop.ps1` 会依次执行多个 UI 文件，每个用例须归还 Claude、清定时器和临时偏好。`tests/Run.ps1` 未包含 LifeCore。`.github/workflows/check.yml` 现跑 Motion、WebChat、BridgePlugin、Run。后续补独立 LifeCore、Original 两端、Portrait 及 `tests/GptRig.js`、`GptCloud.js`、`GptIntegration.ps1`、`GptWeb.js`。保留原双角色快照和断言，不机械替换全部数字 2。

## 2. 本机 Live2D Cubism 5.3 与工具链实测评估

### 2.1 证据、限制和结论

|检查|本轮观察|对选型的影响|
|---|---|---|
|`C:\Program Files\Live2D Cubism 5.3`|Editor EXE 文件/产品版本 `5.3.00`，有 Viewer、常规与 d3d BAT、ProxyConfig、app/lib 下 Live2D_Cubism、Core、MotionSync、PFUtils JAR，`app\jre\bin\java -version` 为 OpenJDK 17.0.3.1。|证明安装完整到可识别组件，不能据此推断授权。|
|授权|检查时无运行中的 Cubism 窗口可读。安装根 `license` 下为中英日协议 HTML。未见可证明已激活 PRO 的状态。未启动试用、登录、切换许可、读序列号、修改安装或调用内部类。|**PRO 未确认，实际激活/试用余期未知**。将来由授权持有人在正常启动界面核对版本状态，记录模式及可保存/导出结果。见[官方启动与授权](https://docs.live2d.com/en/cubism-editor-manual/cubism-editor-activation/)。|
|批量导出|枚举非 JRE EXE/BAT/CMD，未见独立模型导出工具。`CubismEditor5.bat` 最后传入 `"%~f1"`，英文 ReadMe 未检出命令行导出说明。|本机未验证任何受支持的无头 PSD→CMO3→MOC3 CLI。可传文件启动、[外部应用联动 API](https://docs.live2d.com/cubism-editor-manual/external-application-integration-api/) 和 [Editor 导出对话框](https://docs.live2d.com/en/cubism-editor-manual/export-moc3-motion3-files/) 各有不同用途。没有证据表明买 PRO 就获得批处理 CLI，也不把未发现 CLI 说成 FREE 独有禁令。|
|FREE|[官方功能比较](https://www.live2d.com/en/cubism/comparison/) 列出 30 个运动参数（含混合形状，后者最多 3）、100 ArtMesh、50 变形器、30 Parts、1 张最高 2048 px 纹理。超限影响保存。|本规格仅脸和身体就接近或超过参数预算，全量工程超出多项。不能以 FREE 保证完整保存导出。导入与完整可保存须分开验收。|
|Python|`C:\AI\ComfyUI_windows_portable\python_embeded\python.exe -B` 实际导入 3.13.14、torch 2.14.1+cu130、NumPy 2.5.4、SciPy 1.18.1、Pillow 13.0.0。CUDA 可用，RTX 5060 Laptop GPU。该解释器未检出 psd_tools、pytoshop 或 cv2。系统 Python 3.12.10 + Pillow 13.0.0 成功读取原图尺寸。|可做蒙版校验、边缘距离场、网格与图集。多层 PSD 用经过实导验证的 Photoshop/CSP 导出，或隔离环境安装支持组及透明通道的写入器并回读；Pillow 单图保存不能验收为分层工程。|
|运行时|Node.js v26.15.1，两端 PixiJS 文件头均 6.5.10，vendor 有 Cubism Core 和 pixi-live2d-display-cubism4，setup 固定 display 0.4.0。|Node 负责离线验证与固定时钟。尚未实测 WebGL 上下文、60 FPS 或 Cubism 5.3 新格式兼容。验收需实际 WebView2、桌宠和浏览器。|
|视频|自带 `tools\ffmpeg\ffmpeg.exe` 解码 1 帧到 null 成功。`runtime/wallpapers/gpt-snowbound.mp4` 33,257,994 字节，18.00 s，1920×1200，H.264 High，yuv420p，60 fps，仅视频流。|共享记录提到的同名 JPG 在本工作树未找到。补封面与循环验收见 6.3。FFmpeg 可读不代表 WPF 一定可播。|

### 2.2 选型

|维度|官方 Cubism 工程|本期 PixiJS 6 WebGL|
|---|---|---|
|生产|导入 PSD，配置网格、变形器、关键形、参数、裁剪、图集与物理，保存 `.cmo3`，用 Editor 导出 `.moc3`。可在 Editor 里继续调模。|PSD 同源分层，显式索引三角网格、父子变换、局部关键形、透明裁剪、固定步长弹簧和 Cubism 同名参数。需自建调参及回归工具。|
|依赖|受有效授权、目标 SDK、导出格式和人工建模质量约束。|依赖 Pixi/WebGL，逻辑可离线重放，云与语音由 ECHO 自管。不能宣称自定义包是官方 Live2D 模型。|
|验收|Editor 重开工程、Viewer 核验及目标 Core 实载。|逐部件网格、遮挡、物理、交互、性能和跨端一致性。静态图只做故障回退。|

**本期采用右列 + 标准 PSD + Cubism 迁移资料。** 任何整体平移、旋转、缩放仅可用于构图，不可替代关节、表情、衣发或尾部变形。后续具备有效完整导出条件时保留同一宿主与参数语义，单独完成 Cubism 建模和性能复验。能切换的是已验收的运行包，不承诺一键生成官方工程。

### 2.3 文件契约与迁移

1. `runtime/gpt-dragon-work/psd/GptDragon.psd`、`layers/<Layer>.png`、`layers/index.json` 保存全画布坐标、锚点、Z、Part、父级、蒙版、可见性、裁切矩形与源散列。可另存绘画源。`runtime/gpt-dragon-work/cubism-spec/` 存下表的预导出文件及 IDs 对照表，与线上模型发现路径隔离。
2. 桌面 `runtime/live2d/model/GptDragon/` 和网页 `site/live2d/model/GptDragon/` 各放 `GptDragon.echo.json`（`version:2, persona:gpt, renderer:mesh, rig:GptDragon.rig.json`）、`GptDragon.rig.json`、`parameters.json`、`cloud.json`、`atlas/`、`expressions/`、`checksums.json`。v2 专用读取器与旧 v1 并存。清单列版本、纹理尺寸、DPR 上限、相对路径、散列与能力。只接受包内路径。运行包缺件不发布。
3. rig 每层记录 `id,part,parent,z,maskIds,texture,rect,pivot,xy,uv,indices,weights,keys`。xy 为原画绝对像素，UV 是本页归一化坐标，索引三元组，绑定权重含骨名与归一权值，keys 为参数采样值和相对静止网格位移。检查非有限数、索引越界、重名、循环依赖、权重和及纹理越界。parameters 保存默认值、范围、方向、消费者及别名。

|Cubism 文件（目录内相对名）|内容与可用性|
|---|---|
|`GptDragon.model3.json`|迁移目录内 Version 3 模板。FileReferences 指向预定 Moc、Textures、DisplayInfo、Physics、Expressions 的 Name/File。Groups 设置 EyeBlink 双眼、LipSync 嘴开合。HitAreas 的 Id 指向实际 drawable，Name 为区域。没有真实 Moc 时只作模板，CI 禁止复制进运行目录。|
|`GptDragon.cdi3.json`|Version 3，Parameters 的 Id/GroupId/Name、ParameterGroups、Parts 与表逐一对应。参数范围和网格权重留在工程与 parameters，显示信息不会创建绑定。|
|`GptDragon.physics3.json`|Version 3，Meta 中总数、Fps、EffectiveForces 与 PhysicsSettings 一致。各组含 Id、Input.Source、Output.Destination、Vertices、Normalization。逐项设 Weight、Type、Reflect、Scale 与 VertexIndex。以 Editor 实导校准，数值弹簧不能机械当作 Cubism 粒子系数。|
|`expressions/<英文键>.exp3.json`|16 个 `Type=Live2D Expression`，FadeInTime 0.18、FadeOutTime 0.28，Parameters 项为 Id、Value、Blend。按 4.3 绝对目标生成 Overwrite（布尔/枚举不插值）。逐帧眨眼与说话由总线最后合成。|
|`GptDragon.cmo3`、`GptDragon.moc3`|前者仅在授权 Editor 实际保存后交工作源，后者与官方纹理、model3 等配套实导。禁止空文件、改扩展名和手拼二进制。|

迁移时用 [PSD 导入流程](https://docs.live2d.com/en/cubism-editor-manual/psd-import/) 建立 Parts，重新绑定、保存、选[兼容目标版本](https://docs.live2d.com/en/cubism-editor-manual/target-version-selection/)，再用官方导出结果替换模板。按运行中 Core 可加载的版本和混合模式测试，不假设 display-cubism4 支持所有 5.3 功能。校对参数 ID、默认、极值、正负方向、表达式和物理采样。若有差别，适配表记录 `id,scale,offset,clamp`。云的外部参数继续在宿主消费，官方角色图集排除云，避免重影。不可用的 SDK 特性保留 mesh 后端。完整验证后通过 manifest 切 `renderer=cubism` 并登记实际 model3 URL。缺件或不兼容回 mesh，再回同角色 PNG。

统一接口 `create({root,manifest,epoch,clock,seed}) → {ready,setState,setPointer,hitTest,play,setFraming,step,snapshot,dispose}`。宿主 owns ticker，`step(dtSeconds)` 只由其调用。`snapshot` 输出参数、锚点、Z 和可见区供自动验收。Cubism 适配器使用同一总线写参数后更新模型。每条物理/表情链只允许一个计算源，启用 SDK physics 后停同组 JS 解算。按固定输入比较两后端的五官中心、手云接触及尾尖轨迹，超差留在旧后端。

## 3. GPT 龙娘精细分层拆图规范

### 3.1 原画审校与坐标

[原画（本机工作目录）](../runtime/gpt-dragon-work/reference/gpt_dragon_original.jpg) 为 1116×2000 的白底 JPG。银白长发及腰，发底有冷紫背光，单根弯呆毛，白色分节鳞角向上内弯。淡紫瞳、低上睑、小嘴、清冷侧视。画面右侧是可见尖耳、OpenAI 结形发饰、耳链流苏和摊掌，画面左手在领口。白色高开衩长裙、敞肩垂袖、左右胯结、银腰链与菱坠、腿环、踝链、鞋带、尖头高跟鞋结饰、裙边重复结纹都须保留。淡紫半透明翼膜有深色骨缘，粗长白鳞尾从画右绕到裙后，细尖从左下露出。小蓝云有蓝色底影、双深蓝眼和白点高光，独立漂在掌上方。背景速度线只在动作中生成。

原图是偏转姿势。Stage 2 正面稿须重定双眼透视、补远耳和远侧肢体，保留不对称发饰与服装。不得镜像复制饰品、把两个露尾片段画成两条尾巴，或用白色阈值抠图误删银发和翼膜。先验收正面中性稿、全身轮廓、近脸和透明棋盘图，再拆层。建议画布 3072×5120，留角、翼、尾、裙和云运动安全边。统一左上原点，x 向右、y 向下。L/R 按角色自身，L 在观者右侧。原图归一化粗锚点为双眼 (0.45,0.156)/(0.525,0.144)、嘴 (0.493,0.175)、云 (0.887,0.166)、摊掌 (0.80,0.25)。仅供审稿，绑定与命中按最终稿重标。

### 3.2 PSD 交付、Part 与 Z 表

按 [PSD 制作注意事项](https://docs.live2d.com/en/cubism-editor-manual/precautions-for-psd-data/) 采用标准 PSD、RGB 8 bit/channel、sRGB、透明背景、唯一英文层名、普通栅格层。每个可动件内部合并线稿/底色/局部阴影。导入副本烘焙图层样式、矢量、智能对象和 Photoshop 剪贴效果为像素。另保留无裁切补绘源；活动裁剪依下表在引擎与 Editor 重建，不能把虹膜按默认眼缝永久切掉。含合成预览和图层数据，不用 PSB 冒充 PSD。以 5.3「文件→打开」实导，核组名、层数、透明、边缘、默认可见性和重导替换，另核完整工程是否可保存。

下表由后到前，PSD 面板上方是高 Z。`Part` 为文件夹，`Layer` 为唯一叶层。父级指最近的变形器，`—` 无裁剪，`@` 为由轮廓生成的动态裁剪区，`D` 表示差分默认隐藏。跨组用实际 drawOrder，先按表合成比对。每层无特别说明时都要补足到邻层最大位移外再多 8 个源像素。

|Z|Part|Layer|父级|遮罩|被遮挡区补绘 / 约束|
|---:|---|---|---|---|---|

共 **15 个 Part、153 个叶层**（含状态差分）。Layer、Deformer、ArtMesh 分别用不同命名空间，导入后分配 `Art<Layer>` 与 `Def<父级>`。D 只由状态开关，未选中的差分透明且不命中。`@Leg` 为同侧腿联合轮廓，`@Tail` 为连续尾面，`@Cloud` 取当前云身；`@Eye` 由白眼与上下睑开口相交，白眼自身也受开口裁剪；`@Mouth` 用双唇内缘生成。云在独立容器中按 Z 插入，抱云时双指在最前。拍走时 HandPatL 临时排到云前，结束立即复位。头发压手时把接触手、腕及前臂一起前移，禁止仅切掌层。

### 3.3 补绘与防破图

- **补绘量可测**。由位移包络反推静止层扩边。肩肘膝腕至少覆盖局部直径 30%，颈发根至少 20%，裙后尾巴按完整中心线补足。把遮挡层隐藏，逐一检查后脑、领口、衣身、翼根、腿和五段尾的连续性。补绘只延伸原有可见材质。银发与白裙用独立线稿和冷紫阴影，逐束清除白色底边。
- **接缝**。相邻网格共用端点/边界权重，肘膝用圆盖和内侧压缩修正形。尾段使用公共截面，鳞片接缝标同一 UV 基准，重叠区只出一条轮廓线。检查所有三角形方向、不允许零面积或翻面，翻转前限幅并启用组合修正形。翼膜只在所属翼骨内伸缩，轮廓与翼指共边，不把背景画进半透明区。
- **脸与穿插**。五官共用 FacePlane，眼球在睑内运动，眉毛随额面，鼻口随脸中线。闭眼帧虹膜、白眼、高光完全消隐；闭口时牙舌不可见。耳挂和发结各随锚点，流苏只动下端。发束碰撞颊/肩/手的胶囊体；袖摆避开脸与裙衩，尾部保持身后，碰撞只投影活动点。抱云用专用前臂差分和连续关节轨迹，在遮挡最多的姿势换层，禁止叠出四只手。
- **图集与验收**。源 PNG 保留直通 alpha，纹理上传只预乘一次，边缘扩色 4 px、图块间隔 ≥8 px，mipmap 逐级防串色。对透明、白、黑、高饱和棋盘底各查一遍。按正面、XYZ 极值及对角、闭眼说话、袖摆过脸、翼展尾摆、拥抱与解除逐帧看 100%/200% 图。中性重合误差目标为五官中心 ≤眼距 1%，关节边界 ≤2 个源像素。任何漏底、残眼、飞饰、粘连或断线退回该层处理。

## 4. 骨骼、网格、参数、物理与 16 表情设计规范

### 4.1 层级、采样和约束

`Root → Balance → Pelvis → Spine → Chest → NeckBase → Head → FaceWarp → FacePlane`。双脚通过 Pelvis→Hip→Knee→Ankle→Foot 落地，踝坠挂 Ankle。尾巴从 Pelvis 的骶骨锚依次连接 Tail01…05，TailSkin 取五节权重。裙摆、腰坠随 Pelvis，翼根、双肩随 Chest。UpperArm→Forearm→Wrist→Palm，CuffSwing 与 Sleeve 各从腕/上臂派生，HugArm/HugPalm 使用同一肩肘腕解。Head 下有角、耳、HairBase、鬓角与饰物。FacePlane 下挂双眼、眉、颊与 Mouth→Jaw。后发、刘海、长鬓发和呆毛分链。CloudRoot 是舞台空间同级节点，锚定时只追目标点。

|区域|建议拓扑与绑定|关键形与校正|
|---|---|---|
|面、颈、五官|脸 9×11 控制格，眼 9×5，嘴 11×5；眼角、虹膜、唇缘各加 12–24 个轮廓点。|头 XY 各取 −30/0/30 的九宫格，Z 旋转独立，四角校正脸宽、远眼缩短、耳位、鬓发影。眼睑取 0/.35/.78/1/1.2，嘴开合 0/.25/.6/1 × Form −1/0/1。|
|身体与四肢|躯干 7×10，袖 6×12，每骨段横向 4–6 列，关节两侧加三圈边。|逆绑定矩阵后每点最多四权重，归一化。双臂二骨 IK，肘弯方向固定，目标夹在可达环内。脚底锁地，胸口呼吸不得牵动绑腿。|
|发、裙、流苏|短束 3×7，长束 5×14，裙片 8×14，流苏 3×6，根部权重固定，末端递增。|静止、双向极限和碰肩修正。飞发及发饰分别解算，链饰只允许微伸。|
|翼、尾、云|每片翼按骨指划扇形，膜每区至少 4×6。尾每段 ≥6 横截面，每截面 5–9 点，鳞密处加密。云体 7×5，眼独立。|翼根锁肩胛，开合与拍动正交。尾段保长、弯外侧补体积。云挤压保持面积近似恒定。|

使用 `PIXI.Mesh + Geometry + Shader` 或等价 Pixi 6 Mesh 管线。约束三角剖分沿轮廓和孔洞布边，SciPy Delaunay 结果需剔除跨凹口、孔洞与错误边。先插值局部关键形，再用加权骨骼矩阵变换并施加接缝校正。动态更新 position buffer，UV 和 index 常驻。闭合轮廓用 stencil，柔边用独立 alpha 纹理采样；按 Z 稳定排序，仅合批相邻同纹理同裁剪项。不得为省 draw call 改变透明层顺序。

### 4.2 参数字典 v1

`{L,R}`、`{X,Y}`、`{01…05}` 表示逐项展开为独立 ID，例如 `ParamEyeLOpen`，无花括号字符。S 为 Cubism 常用标准 ID，E 为本项目扩展，C 为外置云通道。范围是本模型约定。`U` = 0…1，`B` = −1…1。默认未注明均为 0。角度单位 °。X 正向画右，视线和仰头 Y 正向上，Z 正向顺时针。左右成对的外展/内收以自身镜像为正负。禁止 NaN、无界累加及借用别人的私有参数。

|类|完整 ID 或展开式|范围 / 默认|用途与写入者|
|---|---|---|---|
|S|ParamAngleX、ParamAngleY、ParamAngleZ|±30、±30、±30|转头、俯仰、侧倾，注视与动作|
|S|ParamBodyAngleX、ParamBodyAngleY、ParamBodyAngleZ|±10、±10、±10|胸廓跟随，低于头部幅度|
|S|ParamBreath|U / .5|呼吸周期 4.8 s，胸与肩反相微动|
|E|ParamWeightShift、ParamBodyLean|B|重心左右、前倾，足底固定|
|S|ParamEye{L,R}Open|0…1.2 / .78|开眼目标乘眨眼权重|
|S|ParamEye{L,R}Smile|U|下睑弯曲，独立于嘴角|
|S|ParamEyeBallX、ParamEyeBallY|B|共同眼球跟踪|
|E|ParamEye{L,R}Squint、ParamEye{L,R}Glint|U / 0、.65|局部眯眼、高光强度|
|E|ParamEyeSide、ParamEyeConverge|B、U|侧目偏置、双眼各向内最多眼宽 4%|
|S|ParamBrow{L,R}Y、ParamBrow{L,R}X|B|抬眉与横移，横向正值向外|
|S|ParamBrow{L,R}Angle、ParamBrow{L,R}Form|B|正值眉内端下压、正值弓起|
|S|ParamMouthOpenY、ParamMouthForm|U、B / 0、−.08|开口与横向嘴形，正值浅扬|
|S|ParamCheek|U|红晕透明度|
|E|ParamCheekPuff{L,R}、ParamCheekPress{L,R}|U|鼓脸、戳压，压侧抑制同侧鼓起|
|E|ParamMouthCorner{L,R}、ParamMouthRound|B、U|单侧嘴角追加、圆唇|
|E|ParamOralDepth、ParamTeethUpper、ParamTeethLower、ParamTongueShow|U|口腔暗部、上下齿、舌显露，受开口遮罩|
|E|ParamTongueY、ParamJawX|B|舌高、下颌侧移|
|S|ParamHairFront、ParamHairSide、ParamHairBack|B|前、侧、后发主摆|
|E|ParamBang{L,R}、ParamLock{L,R}、ParamHairBack{L,R}、ParamHairLift|B|刘海差动、长鬓束、后发末端与升降|
|E|ParamAhogeX、ParamAhogeY、ParamEar{L,R}、ParamTasselSwing、ParamTasselLift|B|呆毛双轴、尖耳抖动、发饰流苏双轴|
|E|ParamSleeve{L,R}、ParamCuff{L,R}、ParamHem{L,R}、ParamHemFront、ParamBeltSwing|B|袖褶、腕坠、裙摆及银链惯性|
|E|ParamWing{L,R}Open、ParamWing{L,R}Flap、ParamWing{L,R}Curl|U / .45、B、U|独立舒展、上下拍、卷翼。Open=0 收拢|
|E|ParamTail{01…05}X、ParamTail{01…05}Y|B|五段各自的平面弯角和抬升偏移，根到尖增幅|
|E|ParamArm{L,R}Raise、ParamArm{L,R}Reach、ParamElbow{L,R}、ParamWrist{L,R}|B、B、U / .35、B|肩抬举、向前伸、屈肘、腕旋。零位已含原画两臂不同朝向|
|E|ParamHand{L,R}Grip、ParamPatCloud、ParamHugCloud|U|指收拢、拍走进度、拥抱姿势权重|
|C|ParamCloudState|整数 0…10 / 0|第 5 章枚举，阶跃切换|
|C|ParamCloudX、ParamCloudY|0…1 / .887、.166|当前可见视口归一化中心，Y 向下，初始值需避障|
|C|ParamCloudEye{L,R}Open、ParamCloudLook{X,Y}|U / 1、B|云眨眼与视线|
|C|ParamCloudSquash、ParamCloudStorm、ParamCloudBolt、ParamCloudPillow、ParamCloudCover|B、U、U、U、U|弹跳形变、乌云、闪电、枕形、挡脸混合|

**更新顺序**　每帧从默认值重建目标 → 基础姿势与 Life 偏置 → 表情 → 行为、注视和手云 IK → 语音口腔、眨眼 → 物理二级链 → 限幅、互斥、裁剪与绘制。高优先级只接管所需通道。姿态取绝对覆盖，摆动加法，眨眼乘法，显隐状态离散。AI 不能直接提供数值或任意动作名。

### 4.3 16 表情精确矩阵

表内是静止、无指针、无语音时的绝对目标。双值 `L/R`，单值对两侧同赋。O=EyeOpen，S=EyeSmile，Q=Squint，G=Glint，X=EyeSide，Y=EyeBallY，BY/BA/BF=Brow Y/Angle/Form，M=MouthForm，A=MouthOpenY，K=MouthCorner，C=Cheek，P=CheekPuff，Z=AngleZ。列名省略 Param 和侧别。未列项取 4.2 默认，EyeBallX 默认为 0，最终水平注视为 `clamp(X + 0.65×pointerX,−1,1)`。口腔派生量见 6.6。所有英文键保持纯小写字母以适配现有 EMO 正则。

|表情 / 文件键|O|S|Q|G|X|Y|BY|BA|BF|M|A|K|C|P|Z°|
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
|日常 daily|.78|0|0|.65|0|0|0|0|0|−.08|0|0|0|0|0|
|浅笑 smile|.74|.18|.06|.72|.06|0|.04|−.05|.08|.24|0|.04/0|.08|0|2|
|得意 proud|.66/.72|.08|.18|.78|.22|.12|.28/.06|.08|.22|.32|.02|.16/0|.05|0|−4|
|坏笑 smirk|.56/.74|.12/.03|.32/.08|.75|−.34|.04|.02/.32|.14/−.06|.26|.22|.08|.02/.34|.06|0|5|
|嫌弃 disdain|.48/.60|0|.42/.22|.40|.55|−.18|−.15/.16|.32/.06|−.18|−.46|.03|−.18/0|0|0|−6|
|无语 speechless|.46|0|.26|.28|0|−.17|−.12|0|−.32|−.16|0|0|0|0|0|
|傲娇 tsundere|.69/.63|0|.12|.68|−.60|.06|.03/−.10|.30|.04|−.22|.02|.09/−.08|.40|.08|6|
|生气 angry|.87|0|.16|.58|0|.06|−.42|.78|−.34|−.64|.14|−.10|.18|.06|−2|
|鼓脸 puff|.73|0|.08|.62|.28|−.08|−.21|.40|−.10|−.52|0|0|.30|.90|3|
|害羞 shy|.57|.09|.15|.80|−.48|−.42|.08|−.32|.16|.06|0|0|.82|.03|−7|
|委屈 hurt|.84|0|.03|.96|.13|−.30|.14|−.68|.30|−.60|.05|−.12|.22|.10|4|
|困倦 sleepy|.27/.31|0|.16|.25|0|−.24|−.16|−.08|−.10|−.12|.09|0|0|0|8|
|认真 serious|.86|0|.04|.63|0|0|−.11|.24|−.08|−.08|0|0|0|0|0|
|惊讶 surprised|1.16|0|0|1|0|.08|.72|−.08|.48|−.63|.62|0|.04|0|−3|
|温柔 gentle|.72|.22|.03|.84|0|−.08|.09|−.22|.19|.21|.02|.02|.16|0|3|
|吃醋 jealous|.61/.69|0|.20/.10|.66|.59|−.16|−.16/.06|.32/.14|−.12|−.39|0|−.08/.03|.35|.38/.22|−5|

主表现是低眼睑、迟半拍的视线和不对称嘴角。日常嘴角略平，夸奖时先移开目光再泛红，照顾用户时只略放松眉尾。禁用旧 `Get-EchoTextEmotion` 未匹配就 smile 的默认值。无情绪返回 daily。矩阵存储时用 ASCII 负号和十进制 JSON 数字。按列独立 smoothstep，普通进入 180 ms、保持 2.4 s、退出 280 ms，惊讶进入 90 ms、保持 0.65 s。手动 pin 仅锁表情目标，切人清除，不能锁死眨眼或口型。

### 4.4 物理解算与调参起点

使用固定 `h=1/120 s` 半隐式积分，目标渲染 60 FPS。`ω=2πf`，`a=ω²(target−x)−2ζωv+external`，先更新 v 再 x。每帧累计最多 50 ms、最多六步，超时丢弃积压，切后台冻结，恢复先归零速度，再缓入 200 ms。惯性输入取上一帧与当前父级速度差并低通、限幅。抵达边界清除外向速度。参数值映射到下表的局部最大量。所有数字是初始调参值。

|链|驱动与末端|频率 Hz / 阻尼比 ζ|限位与防穿|
|---|---|---|---|
|颈与身体|注视→头→胸→重心|3.2/.88，2.0/.90|日常头 ±12°，身 ±4°，脚跟锁定|
|前发、侧束、后发|头部角加速度 + 呼吸→发梢|3.8/.74，2.7/.72，1.7/.78|±7°、12°、15°。根固定，颊/肩投影|
|呆毛、精灵耳|俯仰、触角短冲量|5.4/.48，4.6/.73|±19°、8°。角本体刚性|
|发流苏、腕坠、腰坠|各挂点的水平加速度|3.0/.57，3.4/.63，2.3/.67|±21°、18°、12°。两粒子保长|
|袖、裙|前臂、重心、低频风|1.9/.74，1.25/.84|袖 ±16°，裙 ±8°，近手阻尼增大|
|双翼|呼吸、警觉、触碰|1.55/.82|Open 约束 0…1，拍动 ±12°，膜缘不反折|
|尾 01→05|骨盆反摆、上一节角速度、触尾冲量|1.8/1.65/1.5/1.35/1.2，ζ=.82/.80/.78/.76/.74|逐节角 ±6/9/12/15/19°，Y 为节长 ±3/4/5/6/8%。两轮前向保长投影，根部锁死，尖端避脚与翼尖|
|云与手|云目标与手腕接触约束|见第 5 章|伸手不可达时缩短云路径，禁止拉长手臂|

### 4.5 八类互动与仲裁

将 CSS/设备坐标依次经 DPI、画布、相机、父级逆变换，按当前变形后的三角形重心坐标求 UV，并测试纹理 alpha ≥.15、可见性与裁剪。命中顺序 Cloud → HornL/R → CheekL/R → Head → Tail01…05 → Body。角根仅露出部分有效，颊区用眼下至唇角外侧椭圆（各半径脸宽 .12、脸高 .09），排除眼口。近景不可见尾不设屏幕代理热区。文本、计时和生命周期事件没有虚构点击区。

状态流 `Idle → Armed → Enter → Hold → Recover → Cooldown`。任意态遇取消、视图卸载或过期 epoch 立即解绑输入并复位。每个事件含 `persona,epoch,seq,kind,area,side,atMs,seed`，同一 seq 只结算一次。优先级 P 高者抢占冲突通道，同级先到优先，最多保留一条 500 ms 内的直接输入。随机种子由会话种子和事件序号派生，连续两次不复用同一句。冷却按单调时间、角色与行为计，自 Enter 开始。停止、用户关闭、减少动效和静音策略优先于所有表演。

|类别 / HitArea 或来源|进入、变化、退出|P / 冷却 / 随机|
|---|---|---|
|1 摸头渐变 / Head，发顶至眉线上缘|按住 300 ms 后捕获，`w=clamp((按住秒−.3)/1.7,0,1)`，横向往返可加至 .15。由疑惑侧目→耳放松→半闭眼偏头靠近，w>.8 才浅笑。抬起 450 ms 恢复，短按只瞥一眼。|80 / 3 s / 高权重时 30% 轻抖呆毛|
|2 戳脸 / CheekL、CheekR|按下 90 ms 该侧 Press=.8，嘴角内移，松手 220 ms 回弹。1.2 s 内第二戳改鼓脸 1.6 s，第三戳收手侧视。|82 / 单击去抖 .25 s，连击组后 4 s / 首次 70% 嫌弃、30% 无语|
|3 触龙角 / HornL、HornR|眼睁大 100 ms，同侧耳缩、头偏离 6°、翼打开 .15，.7 s 转傲娇，1.8 s 回位。|85 / 5 s / 25% 云绕另一角|
|4 触龙尾 / Tail01…05|命中节及后继按距离衰减注入一次反向冲量，回头、护尾，1.4 s 后衰减至静止。|83 / 4 s / 60% 生气、40% 惊讶|
|5 夸奖 / userText 或本地 praise|只取用户本轮明确赞美，排除否定、引用、回复重复。先得意 .45 s，再避视害羞 2 s，翼尖轻收。|60 / 12 s / 35% 挡脸，否则抱臂旁观或低头，语音时禁挡嘴|
|6 长待机 / visibleIdle|可见无输入 90 s 后，从整理流苏 2.2 s、伸翼收翼 3.0 s、尾尖拨裙 2.6 s、云落头顶再拍走 3.4 s 中选一。输入立即打断。|10 / 下次 45–90 s / 权重 30、25、25、20%，不连选|
|7 用户回归 / resume、activity|失焦或无有效输入 ≥180 s 后首次有效活动，先转眼再转头，.6 s 微扬眉、温柔 1.8 s，云回掌。首次启动不算回归。|50 / 120 s / 70% 无声，30% 短句须通过主动策略|
|8 切向 Claude / from=gpt,to=claude|仅直接转移且旧舞台可见。旧角色侧目、收翼，云贴胸，双臂接住，鼓脸吃醋，淡出。禁止回复、写记忆、阻止切换或冒充 Claude。|100 / 60 s / 首次满足必演，左右视线变化 ±.05。转 Kurisu、预览、连切与减少动效直接跳过|

**细节**　桌宠在 Head 内先保留候选，300 ms 前移动超过 6 DIP 即交还拖窗，之后在头内轻扫由摸头捕获。其它部位维持原拖动，释放不能再合成第二次 tap。完全穿透无事件。Web 触屏取消、窗口失焦、鼠标捕获丢失均发 cancel。专注期间关闭随机待机、回归语音和抢镜动作，用户直接轻触只给短视觉反馈。silent 不主动播报。减少动效只呈静态表情与必要文字，保留用户朗读时的可选口型。

切换特例使用**有上限的离场视图**。点击即提交新角色、隔离旧回调与语音，旧画面只读，不再处理输入。0–140 ms 视线转开，100–390 ms 云到胸口并切抱姿，390–560 ms 停留，最后 200 ms 与新画面淡接。新资源预加载并行，至 760 ms 强制释放旧视图。超时显示新角色 PNG。若再次切人或内存不足立即跳过。旧两人之间仍沿用自身 240 ms 规则。

## 5. 小蓝云独立生命系统设计

### 5.1 实体与轨迹

`CloudEntity` 拥有独立 sprite/mesh、时钟、随机流、位置 p、速度 v、半径 r、情绪、目标锚、眼部计时器、冷却、路径与 ownerEpoch。通过 `step(dt,anchors,obstacles,intent)` 消费当前帧的头角、掌心、胸口和视口信息，只返回姿态、接触点、事件与占用区域。角色不可反向直接修改云网格。云不建第四个人格，不请求 AI、TTS 或记忆，不写入用户事件日志正文。独立生命指自主决策和物理，宿主仍只用一个更新循环。

1. 使用等比例舞台像素求距离，输出时才换成归一坐标。原图云宽约画宽 .10。按构图取半径 r 约脸宽 .22，限为视口短边的 .045–.11。默认掌上方 1.8r 并偏外 .6r。窄屏若掌出框，用可见肩外侧点。重排后重新选锚，不能瞬移横穿脸。
2. 把当前双眼内外角、眉、鼻、唇角和下巴上方点围成凸包，按 r 加脸宽 8% 做 Minkowski 膨胀，含未来 100 ms 头动预测。硬边界为视口内缩 r+8 px；角尖、首饰、手指、字幕与 UI 保留区为附加障碍。头顶落点、触掌时只豁免指定接触面。仅状态 8 可越过五官禁区。
3. 每帧优先测试当前位置到目标的扫掠线段。阻挡时在脸外左右及上侧生成切点候选，选长度 + 转向代价 + UI 重叠惩罚最小的可行折线。二次曲线平滑后重新做整段检测。无路时同侧悬停，缩到下限仍无空间则暂隐，禁止跨脸传送。终点和积分后的路径都要检测，碰撞投影到最近合法点，去掉向内速度。挡脸结束沿原路径退出，完全离开再解除豁免。
4. 普通跟随采用 4.4 弹簧，f=1.25 Hz、ζ=.80，最大速度 5r/s、加速度 24r/s²。躲避调整为 3.4 Hz、.72、12r/s、90r/s²，抱云临近时用 2.8 Hz、1.0。先确定胸前锚，再算云和双手，禁止手追云、云又追手形成正反馈。接触距离 ≤.15r 时手指闭合，释放保留初速度的 35%。与角色同一单调时钟，后台不积累弹跳。

### 5.2 十一种可测试行为

需求中的「随机眨眼看鼠标」拆成可并发的眨眼、注视两项，「拍走再回来」保留为完整因果链。0–10 与 ParamCloudState 一一对应。2/3 可作为并行子态，只有主态为 0 时才把子态写入枚举，眨眼优先于注视。行为优先级为抱云约束 > 点击躲避 > 显式情绪 > 联动动作 > 自主漂浮。抱云复用 0 的位置约束，云身保留蓝白色，不增加第十二个枚举。

|ID / 行为|进入与轨迹|退出、冷却与验收|
|---|---|---|
|0 漂浮|掌上锚加 `(.42r sin(1.3t),.27r sin(2.1t+.7))`，t 为秒|默认/复位，速度连续，重选锚间隔 ≥4 s|
|1 绕龙角|空闲 20–45 s 抽签或触角带动。沿近角外侧安全椭圆绕行，2.6 s 一周，绕背时置角后|空间不足沿外侧半弧返回。冷却 18 s，不能绕进眼区|
|2 随机眨眼|独立间隔 2.4–5.6 s，闭合 70 ms、停 40 ms、张开 110 ms|10% 概率隔 .22 s 再眨，闭眼时隐藏高光|
|3 看鼠标|距云 7r 内，双瞳用 110 ms 平滑追踪，最大偏移眼宽 .20|移出或触屏无输入 .8 s 后回正，眼球不过轮廓|
|4 被点击迅速躲开|命中云身且未抱住，沿远离指针的安全方向急退 2.2r，先压缩再弹开|.25 s 退、.55 s 偷看、.9 s 回来。冷却 2 s，只消费云事件|
|5 落头顶→被拍走→回来|.8 s 落于双角间，.5 s 压扁，龙娘嫌弃抬眼，手接触帧派发一次 pat，云沿外侧抛物线飞开 .65 s，停 .35 s，1.1 s 归掌|冷却 60 s。手不可达时仅瞥视，云自行退回；打断即解手部锁|
|6 思考绕圈|thinking 连续 >350 ms，在外侧肩上绕半径 .75r 小圆，1.6 s/圈|首个可读片段、失败或取消时退出，最多 3 圈后静候|
|7 生气乌云与小闪电|angry 持续 .25 s，.3 s 渐变深蓝灰，单次局部闪电轮廓 130 ms|1.6 s 复色，冷却 10 s。无全屏闪光，减少动效只换色|
|8 害羞挡脸|shy 且不在说话，.4 s 靠近两颊之间，优先遮下半脸，留出眼神|最多停 .9 s，.45 s 退回。冷却 16 s，发声前先退出|
|9 困倦变枕头|sleepy 持续 2 s，云移向颊外或肩窝，宽 ×1.4、高 ×.72，闭眼|活动、说话或 8 s 后 .5 s 复原，冷却 25 s。用变化后半径避障|
|10 开心跳动|成功/表扬后在掌上做两次半正弦上跳，高 .9r 与 .55r，各 .46 s|落地挤压 .14，.3 s 恢复。冷却 6 s，不触发角色再奖励|

自主事件由可见舞台调度。角色退出、切桌宠、销毁时取消路径与一次性回调。快照仅在同一角色跨宿主交接姿势和剩余计时，换人全部清空。用种子重放 10 分钟、四角缩放、极窄画幅和快速反复切换，除状态 8 外每步断言膨胀禁区交集为零；抱云时断言掌心在后、指在前、云不重复绘制。

## 6. 专属清冷主题、初雪动态壁纸与 ECHO 深度接入设计

### 6.1 月光初雪色板

目标是让银发白裙在深色电台里有清晰轮廓，字幕不直接压在雪景高光上。下表为 sRGB。WPF 八位色按 AARRGGBB，Web 使用相应 rgba。背景覆盖率单独控制，避免把 WPF 透明度字节放到 CSS 的错误一端。

|语义|颜色|WPF 与桌宠|Web 变量或用途|
|---|---|---|---|
|夜空 / 基底|#101522 / #192238 / #26334C|Window 背景、Ink、Lounge 底与渐变|--bg-void / --bg-dusk / --bg-warm|
|面板 / 卡片 / 实心层|#161E30 90% / #202A40 92% / #29354C 98%|抽屉、输入框、宠物气泡底 #EB202A40|--surface-panel / --surface-card / --surface-strong|
|月光白|#F6F8FF|Paper、Cream、日语正文、PetBubbleText|--paper|
|银灰|#C6CFE0 / #A9B5CC|Faded、Muted、中文、时间与次要说明|--faded / --muted|
|薰衣草紫|#CBBEFF / #E1D9FF / #A594DB|Gold、选中态、悬停、按下、发言者描边|--gold / --gold-bright / --gold-deep|
|柔和冰蓝|#A3DEFF / #D6F2FF|Amber、Signal、Halo、PetBubbleSpeaker、焦点外框、雪尘|--amber / --ice-light|
|分隔 / 强边|#42516D / #7084A8|Rule、Line、气泡边、控件轮廓|--rule / --rule-strong|
|洗色 / 选区|#D6F2FF 8% / #CBBEFF 18%|hover 与选区底|--wash / --wash-strong|
|强调底前景 / 成功 / 提醒 / 错误|#131A2B / #A1E5D2 / #FFE0AC / #FFB6C9|主按钮文字、完成、暂停、失败|--on-accent / --success / --warning / --error|

`Lounge.xaml` 和 `Window.xaml` 同步替换资源字典中的对应键，动态项改 `DynamicResource`。不要原地改冻结画刷。审计 StaticResource、硬编码 Path/渐变、动态生成聊天项和 `Lounge.ps1` 直接读取的 Gold。主题切换重绑这些项，保留作者与历史内容。`DesktopPet.ps1` 的内联 XAML、三角尾、输入框和托盘菜单分别刷新。`Dust.ps1` 用低亮冰蓝、银白双层雪尘，近远景不超过 24/36 粒，视频已下雪时减半或关闭。网页根节点 `data-theme="snowbound"` 限定覆盖，iframe 收到语义主题而非任意 CSS，拱框加暗蓝渐晕。普通文字按最终合成色目标 ≥4.5:1，焦点与大字 ≥3:1，键盘焦点和暂停图标不能只靠颜色区分。

### 6.2 偏好与切换事务

当前 `persona.txt` 保留；未在仓库或本机 EchoDesktop 目录检出可复用的 theme.json 结构。`Backdrop.ps1` 的 CustomWallpaper/Stopped 主要是会话状态。拟新增 `%LOCALAPPDATA%\EchoDesktop\theme.json`，不替换现有语音、计划、记忆、模型与桌宠配置。缺文件时只在内存提供下列默认值，用户明确修改才保存。

```json
{
  "version": 1,
  "theme": { "mode": "auto", "id": null, "colors": {} },
  "wallpaper": { "mode": "auto", "kind": null, "path": null, "paused": false },
  "motion": "system",
  "perPersona": {}
}
```

- 两条通道独立解析。theme.mode 取 auto、fixed、custom；wallpaper.mode 取 auto、custom、none，kind 取 image 或 video。`perPersona.gpt` 可显式提供同结构单项覆盖。优先级为本次临时用户选择 → 当前角色显式项 → 全局显式项 → 角色默认 → 内置安全底。固定暖色 + 自动初雪、自选图片 + 自动冷色均有效。切换只算 effective 值，不把自动结果写回用户偏好。清除覆盖须按项单独执行，缺文件保持原路径并提示，避免静默丢失选择。
- auto 下 GPT 取 snowbound，Claude 和 Kurisu 恢复各自原暖色及原背景判定。首次升级若已有活动自选图先保留。若遇未知旧结构，只映射可识别合法字段并保留扩展字段；未知高版本或损坏文件不自动覆盖。颜色、路径、枚举、文件存在性逐项校验。保存用同目录临时文件、关闭流、原子替换及备份，首次写用原子重命名。并发写入用用户级互斥、重读合并改动，失败退回会话设置。`-TestUI` 与预览只用内存或测试临时目录。
- Web 保留 `echo_web_persona_v1`，主题另用 `echo_web_theme_v1`。与桌面共享枚举，不共享绝对路径。拒绝存储时仅本页有效。用户本地文件使用 Blob URL 并及时释放，需跨刷新保存时经用户选择存 IndexedDB，localStorage 只留资源键。暂停和减少动效开关对两端分别生效。
- `switchPersona(from,to)` 先验证目标且跳过同 ID。发起时递增 epoch，保存旧视图只读快照，取消旧手势、pin、合成/播放、流式发声和主动提醒。提交 Persona、重置记忆编辑/二次确认/最近点击，发送 Life out/in，更新 UI、偏好、主题、背景、舞台与语音。最后只给当前人一次 greeting。专注中沿用剩余/暂停状态，不重启计时，不新增通知。异步任务始终带 `personaId,conversationId,requestId,epoch`，同角色切回也不接纳旧 epoch。主窗和桌宠共用同一次提交结果。

### 6.3 初雪视频与舞台

**资源**　默认路径 `runtime/wallpapers/gpt-snowbound.mp4`。Stage 2/5 可在仓库根用下列命令抽取缺失封面（本轮未执行）。先查看第 1 秒构图，避开转场，再确认最终取帧。只写衍生图，保留原视频。

```powershell
& 'C:\Program Files\Live2D Cubism 5.3\tools\ffmpeg\ffmpeg.exe' -n -ss 1 -i 'runtime/wallpapers/gpt-snowbound.mp4' -frames:v 1 -q:v 2 'runtime/wallpapers/gpt-snowbound.jpg'
```

- `Resolve-Backdrop` 输出 `{owner,kind,src,poster,fit,paused,epoch}`。同一可见场景仅一个解码器。静态 WPF/无 WebView 时复用 `VideoPanel/FieldVideo/Poster`，把能否播放与原 Claude hero 分开。播放条件为已选视频、文件就绪、动效允许、未暂停、窗口可见、非桌宠。保留用户的 Motion 按钮和暂停图标，切电台/信号站时沿用播放位置。切源时重置 Failed/Opened 并忽略旧源的 MediaEnded/Failed。
- 现有 `setWallpaper(url)` 只设置 CSS 背景图，WPF 背后的视频可能被 WebView 不透明背景遮住。GPT 舞台由 WebView 持有时在透明 Pixi canvas 下放 `video muted loop playsinline`，`object-fit:cover`，同场景 WPF 停播。保留旧图片接口，新增 `setBackdrop(descriptor)`。内置资源以受限虚拟主机只映射壁纸目录。自选文件用受控单文件响应或专用缓存，避免公开用户整目录。背景不参加透明命中采样。
- 统一暗蓝蒙层在角色之后、背景之前，透明度 .20–.36。人物底部轻接触影，保留角尖与尾尖边距。信号站窄画幅优先完整脸、角与云。视频 60 fps 只作源规格，低功耗可用另制 30 fps 版本。Web 单独准备体积合适的 `site/assets/wallpapers/gpt-snowbound.{mp4,jpg}`，部署前检查限制。首屏只取封面，节流网络、saveData 或自动播放失败保留封面，不依赖本机 runtime。
- `Test-MotionAllowed`、系统动画设置、`-ReducedMotion`、用户 motion=reduce、Web `matchMedia` change、visibilitychange、最小化、桌宠化统一生效。用户暂停保持当前帧或封面，临时不可见只冻结、不覆盖 paused，恢复时仅自动恢复此前允许播放者。减少动效禁雪尘、位移、闪电、随机待机和长淡化。MP4 解码失败→JPG→静态渐变，壁纸失败绝不关掉模型。桌宠两层都透明无背景。

### 6.4 双语台词与 AI

建议将台词用稳定键维护，桌面 `personas.json` 放日语，`Subtitles.ps1` 与站点字典以规范化日语查中文；动态值用严格锚定模板，`focus` 覆盖 1–180 分钟。主动计划标题作为数据单独转义。下表是首批可直接落地的台词，后续按表现和热区扩至 ≥35 条唯一短句，所有触发分支都要可查译文，不用复制同一句凑数。

|键|日语正文|中文字幕|
|---|---|---|
|welcome|雪、降ってるよ。……で、今日は何から片づける？|下雪了。……所以，今天先解决哪件事？|
|greeting|私？　GPTよ。角より先に、名前を覚えてくれる？|我？我是 GPT。能先记住我的名字，再看角吗？|
|rest|その行、さっきから三回読んでるでしょ。お茶にしよ。|那行你都读三遍了吧。喝杯茶吧。|
|study|まず一周だけ、変数の値を紙に書いて。ずれたところ、一緒に探すよ。|先把第一轮的变量值写在纸上。我们一起找出偏差。|
|focus|{minutes}分だけ、ここに集中して。時間は私が見てる。|这 {minutes} 分钟就专心做这件事。时间我来看。|
|finish|時間よ。続きの一手だけ書いて、今日はひと息つこ。|时间到。写下接下来的一步，先歇会儿吧。|
|praise|……急に褒めないで。別に、嫌じゃないけど。|……别突然夸我。倒也不讨厌。|
|success|ほら、できた。最後の一行、自分で気づいたでしょ。|看，做到了。最后那一行，是你自己发现的吧。|
|struggle|全部やり直すのはまだ早いよ。最初のエラーだけ見せて。|现在就全部重来还太早。先给我看看第一条报错。|
|fallback|今はオフライン。「専注」じゃなくて、「专注 5」なら通じるよ。|现在离线。输入「专注 5」就能开始计时。|
|head|……あと少しだけなら、いいよ。|……再摸一小会儿也行。|
|cheek|ほっぺを押したって、答えは出ないよ。|戳我的脸可戳不出答案。|
|horn|角は飾りじゃないんだから。そっとね。|角可不是装饰。轻一点。|
|tail|そこ、しっぽ。ちゃんと感覚あるんだけど。|那是尾巴。我能感觉到的。|
|cloud|こら、そこは私の頭。……また戻ってきた。|喂，那是我的头。……怎么又回来了。|
|return|おかえり。続き、ここからだったよね。|回来了啊。上次做到这里了吧。|
|idle|肩、ちょっと上がってるよ。力を抜いたら？|肩膀有点耸起来了。放松一下吧。|
|jealous|……いいよ。私にはこの子がいるし。|……行啊。我还有这小家伙呢。|

最后一句只供离场画面可选短字幕，禁自动朗读。涉及用户现实活动的句子只在有相应证据时用，否则换成普通休息提示。专注时短答。双语字幕分别显示，TTS 仅用日语正文，代码、命令和专名保持原样。

**GPT 默认系统提示词**　桌面 `Get-EchoDefaultSystemPrompt`、网页免费通道 `functions/api/chat.js` 和 BYOK `PERSONAS.gpt.byokPrompt` 共用语义及测试样例。以下文本只在 gpt 分支使用。

> 你是 Project ECHO 暮色电台的 GPT 龙娘，陪在熟悉的用户身边。银白长发、龙角、翼和尾巴，小蓝云常赖在掌边。清冷、有主见，偶尔轻轻吐槽，遇到夸奖会嘴硬，关心落在具体细节里。别每句都哼，别用营业式微笑或客服开场。用户受挫时先帮忙找到一个能验证的小步骤，不挖苦脆弱处。没有证据就不编造共同经历、观察结果或已执行的操作。尊重用户切换角色和离开。讲解先给结论，再给必要推导。通常一至三句，技术问题按需展开。第一行只写一个标签 [EMO:daily]，可将 daily 换为 smile、proud、smirk、disdain、speechless、tsundere、angry、puff、shy、hurt、sleepy、serious、surprised、gentle、jealous。下一行起只写自然的日语正文，保留代码、公式、命令和专名。最后另起一行以 [ZH] 加空格开头给出对应中文翻译。无需解释格式。

用户自定义桌面 SystemPrompt 继续按原优先级替换 `{persona}` 并追加语言约束。Web 服务端继续丢弃伪造 system、限制消息和记忆长度，附加当前 mood、focus 与已允许的本角色记忆；GPT 单独替换既有八选一规则，不能叠加冲突要求。兼容旧标签 `happy→proud, sad→hurt, focus→serious, comfort→gentle`，smile/shy/angry/surprised 同名，其他归 daily。jealous 标签仅影响脸，离场必须有本地真实切换事件。只有用户赞美能触发夸奖动作，不能靠模型文本触发点击或 Life 事件。

流式先缓冲可能残缺的 `[EMO:…]`、`[ZH]` 标记，按完整行定界，分别更新 main/zh，避免读出标签或将中文提前送入分句 TTS。兼容无标签、无翻译、CRLF 与现有别名。无译文先查本地表，仍无结果显示原文。API 中断只保留已完成文本，不伪造翻译。

### 6.5 长期记忆、对话与 Life Engine

**隔离边界**

- 桌面继续读写 `%LOCALAPPDATA%\EchoDesktop\memory.json`。查找、预览、注入、置顶、按来源去重、编辑、删除和「清空」均以 `personaId + itemId/source` 限定。切换清搜索、编辑、ConfirmClear，不迁移或复制 Claude/红莉栖条目。关闭注入时连记忆标题也不发。网站 `activeMemories()` 保持本页作用域，历史无角色标签的 Web 条目仍属 Claude，不对外宣称网页跨设备持久化。
- 现桌面 `$item.Context` 保存最近六轮，`Complete-ModelReply` 在当前会话下更新正文和表情早于语音的 persona 校验。增加按 conversationId + personaId 索引的上下文，向后兼容 `.Context` 为当前分区引用。每区保留原 6 轮/12,000 字符，重试只回退本区最后成功轮。模型设置重置时清各对应分区。可见历史仍按原顺序带作者，手动朗读使用当时 PersonaId。Web 保留切换时清空 rolling chatHistory 的行为，发请求时取本角色最多 12 条的副本。
- 发起请求时快照 persona、记忆、上下文和配置。逐块、完成、错误、重试、主动消息、音频回调都先验 ownership。切人后取消未完成请求或只更新原会话占位，不可更新当前字幕、口型、云或语气。`Bridge.ps1` 的异步拉取不能使用完成时才读取的 `$state.Persona.id`。推送队列从单一布尔值改为按角色待同步集合，发送明确 `persona_id`。QQ 接管 key 包含角色与聊天目标。远端无归属数据只按用户启用的来源及导入目标处理，切换不会自动将旧人的数据写给新人。

**Life 接线**　桌面启动只创建一次 `New-EchoLifeEngine -PersonaIds @($profiles.id)`。`New-EchoLifeEvent` → `Test-EchoLifeEvent` → `Invoke-EchoLifeEvent`，读取 `Get-EchoLifeState` 的快照，不修改 reducer 内部表。OccurredAt 为 UTC DateTimeOffset，SchemaVersion=1，使用唯一 EventId 和稳定 IdempotencyKey，重试复用同一业务键，CorrelationId 串起一次动作。相同时间按宿主序号排序。上游只传合法 Payload，不扩写 heat、area、文本或模型状态字段。

|Source|事件及约束|
|---|---|
|Lifecycle|各 ID 初始化一次 PersonaCreated，首人 PersonaOnline。切换旧人 PersonaSwitchedOut、新人 PersonaSwitchedIn，关闭 PersonaOffline。桌宠和电台相互交接不重复上线。|
|Interaction|真正接收的用户消息 UserMessageAccepted，角色热区每次手势只发一次 PersonaTapped，结束 InteractionEnded。payload 均为空。云眨眼、自动动作、拖窗、冷却内输入不计奖。RestStarted 仅 Idle 可入，RestEnded 成对。|
|Desktop.FocusTimer|启动存 `{FocusSessionId,DurationMinutes,PlanId?}`，固定 owner 为启动角色。FocusPaused、FocusResumed、FocusCompleted、FocusCancelled、FocusInterrupted 回原 owner，即使其已离线。沿用真实计时，不用渲染时钟。|
|Planner|PlanCreated/Due/Completed/Reopened/Deleted 带原 PlanId，遵循跨角色首次完成去重。|
|Proactive、Behavior|UserIdleReached、ProactiveDue 与原提醒共用一次调度。实际交付或失败才报 BehaviorDelivered/Failed，Payload 只含 Kind=Speak 或 Action 和可选布尔 Proactive。|
|Clock|有需要时发 ElapsedTimeSettled、ClockAnomalyDetected，防系统时间倒退，不按渲染帧灌事件。|

Life 的 Energy 低于 30 时可提高困倦权重，Mood 负值只降低主动活跃度，Affinity 只轻微改变回归和摸头反应。所有偏置服从静默、专注和用户动效偏好。沿用 LifeRules 的消息/点击奖励间隔和日上限。应用不可因 Life 拒绝事件而中断计时、模型回复或切人。现有引擎为内存态，初版不伪造跨启动成长。若后续持久化，在独立文件按版本保存可重放事件与幂等信息，不能仅恢复计数、跳过 FocusOwners 和 Plans。Web 本期以同语义只读行为快照/页面内状态模拟，不直接执行 PowerShell 或向服务端同步桌面 Life 数据。

### 6.6 TTS 与口型

1. 角色规格与音源分离。保留 Claude 0.95×、Kurisu 1.0×，修正 Lounge 中与实际不符的 Claude 1.15× 提示。GPT 先以日语原速 1.0×、克制语气为调音起点。未确认专属权重和音频。`Resolve-EchoPersonaVoicePack` 按角色检查 `.ckpt/.pth/local.yaml/reference/reference.wav/reference/reference.txt`，再核独立样式所需参考与对应模型版本。缺一角色不得阻断其余两人。Python profile、HTTP 请求、静态清单、缓存和健康响应都显式匹配 gpt，未就绪返回可判定的 unavailable，不借用旧音色。
2. 按用户选择走 persona_ja、本机系统、已配置的 GSV/HTTP 或网页语音。专属模式优先本角色已授权缓存，再动态音源。不可用时按用户允许回退系统日语，否则静音保留字幕并提示。禁未授权上传文本。云端校验 `X-Echo-Persona` 及可用能力，旧服务不识 GPT 时不上送。缓存隔离键至少为角色、音源版本、语速、风格和规范化日语，保留既有旧包路径及 Claude 专用变速缓存。试听、单条重读、自动朗读和流式句队列都要测。
3. `Get-EchoMouthTrack` → `Get-Live2DStatePayload` / Web bridge → `mouthTrack={text,startedMs,rate,hz?,levels?,cues?,anchor?}`。`startedMs` 为音频实际开始的 Unix 毫秒，`cues[].t/d` 为秒，含 v 和可选 charIndex，levels 沿用 0…255、默认 40 Hz，Web boundary 锚为 charIndex、elapsedMs。优先真实 viseme cues，再日语音素与有声区对齐，再 boundary/文本估时，只有包络时用能量驱动。推算时间采用单调时钟与音频位置校正，已变速 PCM 不二次乘 rate。
4. `speechPending` 或仅合成中保持闭口，thinking 交给云。自动朗读关闭时如需沿用无声流式演口型，单列 `visualSpeech` 标志并允许关闭。语音时覆盖开合与圆唇，表情保留眉眼和嘴角。示例目标如下，`A` 为开度，`F` 为 Form，`R` 为 Round，`T` 为舌显露。

|音素|A|F|R|T|
|---|---:|---:|---:|---:|
|a|.82|.10|.05|.42|
|i|.28|.68|0|.10|
|u|.22|−.48|.72|.05|
|e|.48|.44|.08|.22|
|o|.61|−.64|.90|.16|
|m/b/p 闭合段、sil、促音停顿|0|0|0|0|

`OralDepth=clamp(1.25A,0,1)`，`TeethUpper=clamp(.55A+.35max(F,0),0,1)`，`TeethLower=.18A`，舌高按元音平滑，静态开口时 T=.22A。A<.04 强制隐藏齿舌和口腔。`Ffinal=.82F+.18M`，圆唇时禁止笑形拉平。预读下一音素 35 ms 只变嘴形，不提前张口。眨眼与语音独立。停止、换人、失败或队列耗尽后 80 ms 内清口型，再恢复表情。重读非当前作者时可播放原音，当前龙娘不代为张口。

### 6.7 舞台消息、资源和性能

- 主窗与桌宠增加 `Kind=gpt-mesh`，`Get-StageConfig` 指明 `Persona=gpt,Renderer=mesh,ManifestUrl,Epoch,Full,Medium`。统一解析 target，旧 `ModelRelativeUrl` 仅供 Cubism 使用。主窗和宠物的 boot/init 与热切 loadModel 同走一个选择器。两份 stage 在引用 `PIXI.live2d.Live2DModel.registerTicker`、检查 modelUrl 和 MODELS 之前分支。mesh 只要求 Pixi、有效清单和宿主。启动 GPT 缺旧 Core 也可用，旧渲染器失败只影响其自身。
- 保留 `boot → init → ready → setState/setPointer → tap/error`；Web 沿用 `setPersona/play/stance` 及 `source=echo-live2d`。状态包含 mode、mood、emotion、emotionPinned、chatTurn、speechPending、speaking、thinking、mouthTrack、reducedMotion、epoch 与可选 Life 摘要。chatTurn 保留 `id,user,reply,done` 和原 600 字上限。对云只传枚举与锚点。主页面同时检查 iframe contentWindow、同源 origin、类型和 epoch，再更新 ready。WebView 核对可信 stage 源，序列化传参，拒绝任意脚本、路径或非有限坐标。旧包可经适配器补默认值。
- 透明桌宠沿用 `postrender → alphaMask` 的 48×64、膨胀 1 格、base64 和签名去重。现有非脏帧约 320 ms 采一次，云/尾快速移动时置脏并限制至 12–15 Hz，切模型/构图强制刷新。先验证大小与 epoch 再换掩码，手势捕获期间保持拖动。只采角色与云，排除壁纸、阴影特效和速度线。透明空隙由原生 WS_EX_TRANSPARENT 放行，舞台内部用精确网格再测。PNG 路径仍用 `BuildPngAlphaMask`。
- 每个可见宿主最多一个 Pixi Application、一个 ticker 和一条音频队列。离场只保留限时旧容器。加载新包用递增 generation 与 AbortController，迟到成功也销毁。监听 pointer、visibility、resize、消息、postrender 和 contextlost/restored 成对解除。dispose 必须幂等，清 timer、RAF、回调、物理、网格 buffer、mask、filter、RenderTexture、云容器、缓存与 Blob URL。共享 BaseTexture 通过引用计数在最后释放，旧 Cubism 按原释放逻辑，禁止全局清空其它角色资源。
- 电台与信号站复用宿主。进入宠物后暂停隐藏主舞台，内存紧张时只留 CPU 快照并释放其 GPU 包。离开时断开 DirectComp 队列、控制器与事件。视频先 pause 再清 src/load，WPF MediaElement.Close，解绑事件。WebView2 与窗口关闭取消请求并 Dispose。WebGL 丢失时展示同角色 PNG，恢复后按当前 epoch 重建一次。连续失败终止重试，保留静态互动和字幕。
- 目标预算按 RGBA8 算，4096² 约 64 MiB、2048² 约 16 MiB，完整 mip 链另加约 1/3。桌面优先 ≤2 张 4096，Web ≤4 张 2048，低端降到 2K 并限制 DPR。先检查 MAX_TEXTURE_SIZE。初始角色预算 ≤25k 顶点、≤45k 三角形、≤100 次绘制（含遮罩），以实测调整。优先降低粒子、背景帧率、DPR 和不可见层更新，再切 30 FPS。不得牺牲口型时序或改成整图摇摆。

### 6.8 实施顺序与验收门槛

|阶段|交付与放行条件|
|---|---|
|2 正面稿|逐项核原画，透明全身、近脸、翼尾与独立云通过审美审查，定稿锚点，补封面并确认使用范围。|
|3 拆层|15 组 153 层映射全覆盖，PSD 5.3 可打开、重导，逐层补绘和静止复合图通过。输出网格、图集及可被独立检查的迁移资料。记录实际许可证模式和完整工程保存能力。|
|4 驱动|16 表情逐列回读，8 互动、11 云行为在固定 seed 下重放。30/60/120 Hz 同时间对齐归一参数误差目标 ≤.02，接触锚偏差 ≤脸宽 2%。转头、眨眼、语音、拥抱及物理极值组合无翻面、穿模或露底。|
|5 接入|三角色六个有向切换、启动恢复、预览、静态/自定义模型、两种旧姿态、三种构图、专注暂停/到期、记忆和 TTS 互不串用。主题十字组合、丢失自选图、无视频、无权重、无网络、无 Core、禁 WebGL 各有回退。|
|6 实机|WPF 电台、信号站、透明桌宠、Web 宽窄屏，DPI 100/150/200%，循环录制 18 s 壁纸接缝，核首帧、自动恢复及透明点击。目标机前台 1080p 预热 30 s 后采 120 s，平均 ≥58 FPS、p95 帧间隔 ≤20 ms，音画差目标 ≤80 ms。记录设备、DPR、包版本及降级档。|
|7 回归交付|连续 100 次切人、20 次进出桌宠、10 分钟待机和强制资源错误。预热后同一角色稳定 30 s 取基准，最后同条件复测，JS 堆、私有字节与 GPU 占用增幅目标各 ≤10%，无单调增长、残存请求或新增监听。导出截图、性能曲线、散列、授权状态、失败记录与回退包。|

**后续回归命令**（仓库根，独立测试配置，新增套件随对应阶段落地）

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests\Run.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests\LifeCore.ps1
node tests/Original.js
node tests/Original.js --web
node tests/Motion.js
node tests/Portrait.js
node tests/WebChat.js
python tests/BridgePlugin.py
# 新增后
node tests/GptRig.js
node tests/GptRig.js --web
node tests/GptCloud.js
node tests/GptWeb.js
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests\GptIntegration.ps1
```

验收报告分开列出「官方编辑工程」「自定义运行包」「静态回退」「声音资产」四项。单元测试不能代替 Editor 实导、真实透明窗点击和长时间内存测试。发布时保留旧角色目录与配置，若 GPT 资源故障优先禁用对应后端并展示 GPT 静态图，保留两位旧角色完整路径及用户偏好。
