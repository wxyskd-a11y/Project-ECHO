# Project ECHO — 第三位正式常驻角色「GPT 龙娘」最终交付报告

## 1. 交付概览与技术路线声明

GPT 龙娘（`id: "gpt"`，`name: "GPT 龙娘"`，模型目录 `GptDragon`）已完成全链路制作并深度接入 Project ECHO 桌面端（暮色电台、信号站、DirectComposition 透明桌宠）与 Web 官网，与现有 **Claude**、**牧濑红莉栖**三角色并存且 **零回归**。

### 技术路线如实标注

| 层次 | 交付内容 | 说明 |
|---|---|---|
| **生产实时 Live2D 引擎（v8）** | PixiJS 6 WebGL **72 角色图层 + 7 小蓝云图层 = 79 图层** 双站姿索引三角网格形变引擎（`8,966 顶点 / 15,264 三角面`） | 真正多图层网格形变：**92px 原画级眼距**（10 个眼部裁片与眉毛联动、零残眉、零半闭眼双线）、4× 超采样手绘淡紫水彩龙瞳 + 眼睑内侧动态 AO 投影、**0 穿模双臂与折袖同步**（1,911 帧 7,434,594 次三角形检查 0 翻面，肘部最大偏差 `0.0063px`、袖口 `0.0084px`、折袖接缝 `0.421px`）、**120Hz 独立弹簧历史驱动长袖/裙摆丝绸行波与 6 条独立流苏**、日语假名/音素口型同步 |
| **Nano Banana 3 美术部件升级** | 原画级左右双臂 `Arm_Wave_R` / `Arm_Wave_L` + **4× 手绘眼部素材** + 四形态无眼小蓝云 + **纯风景「月下拾光 · 云海」背景** | 掌心朝前双臂零重影精准交接（挥手/拢发/拍云）；4× 手绘水彩虹膜与独立分离高光；四形态水彩云体与动态情绪眼；纯风景月下云海背景无重复人物遮挡 |
| **双站姿待机流程** | **交叠（Folded，默认待机）↔ 垂手（Relaxed，双臂可动）** | 严格参照 Claude 与牧濑红莉栖制作流程：线性去混色 Alpha Matting 重抠（0 纯黑伪影）；双臂共用肘腕坐标且理发最大内倾 20°；抱云采用同一位移函数联动折袖上抬（零穿模），挥手/拢发/拍云自动平滑展开 |
| **可编辑 Cubism 5.3 工程迁移资产** | **79 图层 / 17 分组** 可编辑 `.psd` + `model3/cdi3/physics3/16×exp3` | 本机 Live2D Cubism 5.3 未激活 PRO 授权且无 headless CLI；v8 最新 79 层 PSD（工作目录与发布目录双份同步）及参数/物理/表情规范完整保留，随时可一键导入 Cubism 5.3 导出 `.moc3` |
| **双端三场景专属转场 & 鼠标动效 UI** | Codex CLI + Antigravity 联合落地 `ui-ux-pro-max` 液态玻璃三场景、**双端 1320ms 三角色转场**与 **主题自适应鼠标动效 UI** | Web（`site/scenes.{js,css}`）与 Desktop WebView2（`src/Echo.Desktop/live2d/stage.html`）同步实现 **1320ms 全程 / 607ms 全显高原**转场（Claude **ECHO 金色日轮 Logo**、红莉栖 **Nixie 1.048596 辉光管 CRT**、GPT **天龙座 Draco 星座图**，保留 GPT→Claude 395ms 离场抱云，同角色切换站姿零误触发）；新增 `site/cursor-fx.{css,js}` 实现 `warm/crimson/snowbound` 三主题星环/HUD/菱形星芒、限幅磁吸焦点控件、卡片径向微光、Live2D 同源 iframe 桥接与空闲 1.2s 自动停帧 |
| **专属日语语音（沢城みゆき微调）** | 本机 RTX 5060 12 轮 GPT-SoVITS v2 S1 微调（`voice-ja/gpt/`） | 基于 52 段（14.55 分钟）雷电将军/影纯净日语素材微调（`top3_acc 92.25%`），支持 `cool / warm / tease` 三种情绪语调与 15 条零延迟预缓存台词，严格独立于 Claude / 红莉栖声线目录 |

---

## 2. 核心交付清单与路径索引

### 2.1 原画、分层素材、PSD 与 Cubism 迁移资产
- **原始参考原画**：`runtime/gpt-dragon-work/reference/gpt_dragon_original.jpg`
- **双站姿正面立绘母版（审美验收通过）**：
  - 垂手母版（Relaxed）：`runtime/gpt-dragon-work/art/gpt_dragon_relaxed_v1.jpg` / `master_relaxed_rgba.png`
  - 交叠母版（Folded）：`runtime/gpt-dragon-work/art/gpt_dragon_folded_v1.jpg` / `master_folded_rgba.png`
  - 小蓝云独立净图：`runtime/gpt-dragon-work/art/cloud_clean_rgba.png`
- **桌面与网页同步静态立绘**：`assets/gpt.png`、`site/assets/gpt.png`
- **79 图层拆层散图（含 Nano Banana 3 独立左右手 `Arm_Wave_R/L`、双站姿手臂、晶透星光紫瞳、四形态小蓝云）**：`runtime/gpt-dragon-work/layers_v2/`
- **可编辑 Cubism 5.3 分层 PSD（17 分组，79 图层）**：`runtime/gpt-dragon-work/psd/GptDragon.psd`
- **Cubism 迁移规范**：
  - `runtime/gpt-dragon-work/cubism-spec/GptDragon.model3.json`
  - `runtime/gpt-dragon-work/cubism-spec/GptDragon.cdi3.json`
  - `runtime/gpt-dragon-work/cubism-spec/GptDragon.physics3.json`
  - `runtime/gpt-dragon-work/cubism-spec/expressions/*.exp3.json`（完整 16 套独立表情）
- **运行时模型包（2 × 2048×2048 高效紧凑图集 + 92px 精修 4× 手绘眼部纹理 + 6 条剥离流苏 + 校验表，桌面与网页 23 文件逐字节同步，`cutoutVersion: 8`）**：
  - 桌面端：`runtime/live2d/model/GptDragon/`（`GptDragon.rig.json`、`GptDragon.echo.json`、`parameters.json`、`cloud.json`、`checksums.json`、`atlas/atlas_00..01.png`、`expressions/*.exp3.json`）
  - 网页端：`site/live2d/model/GptDragon/`（与桌面端完全一致）
  - 双份同步 79 层 PSD：`runtime/gpt-dragon-work/psd/GptDragon.psd`、`runtime/echo-live/GptDragon.psd`

### 2.2 Live2D 运行时引擎与动画/物理/小蓝云源码
以下 4 个核心模块在 `src/Echo.Desktop/live2d/` 与 `site/live2d/` 间保持 **SHA-256 逐字节一致**：
- `gpt-dragon-speech.js`：日语假名/音素（A/I/U/E/O + 双唇音闭合 + 35ms 协同发音 + 连贯元音连音包络 + 口腔内腔/牙齿/舌头通道）
- `gpt-dragon-cloud.js`：小蓝云独立生命系统（全部 11 种状态 `0..10` + 切换抱云 `hugMid` + 2 阶弹簧运动 + 闵可夫斯基面部防遮挡投影）
- `gpt-dragon-behavior.js`：16 种清冷/傲娇/毒舌/温柔表情矩阵（杜绝营业笑）、双站姿状态机（`交叠 ↔ 垂手`）、Claude/红莉栖同级自然呼吸与偶发视线微扫、120Hz 固定步长物理（多组发丝/呆毛/双精灵耳/流苏/广袖/裙摆/双龙翼/5 段连续龙尾）、全部 8 项专属互动 + 挥手/点头/歪头/轻叹/拢袖
- `gpt-dragon-rig.js`：PixiJS 6 WebGL 79 图层双站姿 `PIXI.SimpleMesh` 渲染器、刘海上半透精绘眉（`browOverlayGfx`）、情绪倾角动态眼睑遮罩与下睑笑眼弧线、额头五层渐变黑线/水光泪珠/小虎牙叙事层、双臂 `[0.50..0.545]` 零重影精准交接与刚性指节抱云托举、动态 Z 轴层级与实时变形 HitTest

### 2.3 专属主题、动态壁纸与 Project ECHO 全模块接入
- **月下拾光专属主题与动态壁纸（内部主题 ID `snowbound` 保持向后兼容）**：`#101522 / #192238 / #26334C`、`#F6F8FF`、`#C6CFE0`、`#CBBEFF`、`#FFE6C2`
  - 桌面主题管理与用户覆盖持久化：`src/Echo.Desktop/Theme.ps1`（原子写入 `%LOCALAPPDATA%\EchoDesktop\theme.json`）
  - 冰蓝/星辉飘雪粒子：`src/Echo.Desktop/Dust.ps1`
  - 月下拾光动态壁纸接入：本地 `ECHO-Moongrass-Live.mp4` 同步部署至 `runtime/wallpapers/gpt-snowbound.{mp4,jpg}` 与 `site/assets/wallpapers/gpt-snowbound.{mp4,jpg}`（舞台取景 `object-position: 6% 48%` 展示左侧满月云海）；网页端配套无人物纯风景云海背景 `site/assets/wallpapers/gpt-observatory.webp`
- **角色/对话/记忆/生活/桌宠/桥接/网页深度接入**：
  - 角色定义与台词：`src/Echo.Persona/personas.json`、`src/Echo.Core/{LocalChat,ChatApi,Presence,Subtitles}.ps1`
  - Life Engine 桥接：`src/Echo.Desktop/LifeBridge.ps1`
  - 桌面与透明桌宠：`src/Echo.Desktop/{Desktop,Lounge,Backdrop,Live2D,Presence,ModelReplies,DesktopPet,Bridge}.ps1`、`src/Echo.Desktop/DesktopPetLive2D.cs`（支持桌宠长按摸头转发与双站姿右键菜单）
  - Web 与 Cloudflare Functions：`site/{index.html,styles.css,scenes.css,scenes.js,cursor-fx.css,cursor-fx.js,app.js}`、`site/live2d/stage.html`、`functions/api/{chat,tts}.js`
  - **专属日语语音（沢城みゆき微调）**：`src/Echo.Voice/{PersonaSpeech.py,PersonaSpeechHttp.py,Voice.ps1}` + 本机私有语音目录 `<voice-ja>/gpt/{GPT_GptDragon_Sawashiro_v2.ckpt,SV_GptDragon_Sawashiro_v2.pth,local.yaml,reference/,lines/}`（私人权重与音频不入库）

### 2.4 验收截图与高清演示视频
- **高清综合演示视频（1280×720 @ 30fps，24.8s / 743 帧，14.99 MB，H.264 / +faststart）**：
  `runtime/gpt-dragon-work/deliverables/GPT-Dragon-ECHO-Demo.mp4`（时序校验报告：`runtime/gpt-dragon-work/deliverables/v8/demo_timing.json`）
  采用确定性 1000/30ms WAAPI 时钟逐帧录制，彻底消除截屏漏帧：**第一幕（8.8s）** 完整呈现三场景华丽液态玻璃首页、三角色主题鼠标动效（磁吸主按钮、卡片微光、点击星芒涟漪）以及三次各 **1.233s 清晰可见（0.70–0.73s 全显高原）** 的角色切换转场（Claude → 红莉栖 Nixie `1.048596` → GPT 天龙座 Draco 星座图 → GPT 395ms 抱云离场 + Claude ECHO 金色日轮 Logo）；**第二幕（16.0s）** 完整展示 GPT 龙娘 v8 在「月下拾光」下的 92px 精修眼距、120Hz 丝绸衣裙流苏摆动、0 穿模挥手/理发/左手拍云/抱云及全套性格表情与小蓝云形态。
- **v8 全量必交视觉验收图板（`runtime/gpt-dragon-work/deliverables/v8/`）**：
  1. `01-eyes.png` + `01b-expressions.png`：眼距对比（v7 `102.0px` vs v8 `92.0px` vs 原画 `95.1px`）与 16 套表情 + 6 帧自然无双线眨眼
  2. `02-arms.png` + `02b-handoff.png`：8 大极限姿态手臂/袖口 0 穿模特写与 v7 vs v8 抬手交接零重影对照
  3. `03-silk.png`：合手与垂手双站姿 6 帧丝绸长袖/裙摆/腰间与脚踝流苏行波摆动横条
  4. `04-cursor-fx.png`：三角色主题鼠标动效（`warm`/`crimson`/`snowbound`）与 `sky-still` 静止关闭、1.5s 空闲停帧及 Live2D 同源 iframe 桥接实测图板
  5. `05-transitions.png`：Web（1280×720）与 Desktop WebView2（540×720）双端三角色切换转场峰值实拍与同角色换站姿零误触发断言图板
- **历史阶段对比归档**：
  - `runtime/gpt-dragon-work/captures/v7_eye_audit/`、`captures/v6_audit/`、`captures/audit_v5/`、`captures/luxury/`、`captures/desktop_gpt_snowbound_{lounge,station}.png`

---

## 3. 自动化测试与性能内存压测结果

### 3.1 实时 WebGL 性能与内存泄漏压测（Chrome GPU WebGL，1280×720 / 720×810）
- 数据来源：`runtime/gpt-dragon-work/captures/perf_memory_report.json`
- **连续 180–240 帧平均帧耗时（v5 78 层 8,667 顶点）**：**`1.832 ms/帧`**（p95 **`2.2 ms`**，稳达 **120 FPS+**，远高于 60 FPS 流畅标准）
- **30 轮完整创建/销毁压力测试**：`stageChildren = 1`（零场景图残留），JS 堆内存 `15.49 MB → 19.69 MB`（平稳可控，无 GPU 纹理或事件泄漏）
- **10 分钟（18,000 步）小蓝云离线回放**：全部 11 种状态触发正常，非害羞挡脸状态下面部零遮挡

### 3.2 全量 12 套自动化测试 + 基线哈希校验结果（v8 终版 100% 通过）
0. `python -X utf8 runtime/echo-v8/baseline.py`（双端 4 份 JS SHA-256 一致、23 个模型包文件与校验清单一致、`main`/`backup/*` 停留在 `af32506`）— **PASS**
1. `tests/Run.ps1`（Workflow / Planner / Presence / Subtitles / DesktopPet / Memory / Bridge / Voice / Desktop UI 等全部子套件）— **PASS**
2. `tests/LifeCore.ps1`（58 项 Life Engine 确定性测试）— **PASS**
3. `tests/GptIntegration.ps1`（8 组 GPT 角色/主题/Life/记忆/语音隔离/配置持久化测试）— **PASS**
4. `node tests/GptRig.js --web`（72 角色层 + 7 云层 = 79 图层、8,966 顶点、15,264 三角面、16 表情、8 互动、30/60/120Hz 确定性）— **PASS**
5. `node tests/GptRig.js --desktop`（桌面端同步与 30/60/120Hz 确定性）— **PASS**
6. `node tests/GptCloud.js`（11 状态 + 抱云 + 10 分钟零遮挡）— **PASS**
7. `node tests/Original.js --web`（Claude + 红莉栖 Web 动作与口型零回归）— **PASS**
8. `node tests/Original.js --desktop`（Claude + 红莉栖 Cubism 5.1.0 零回归）— **PASS**
9. `node tests/Motion.js` — **PASS**
10. `node tests/Portrait.js` — **PASS**
11. `node tests/WebChat.js`（Workers AI 接口与限流）— **PASS**
12. `python tests/BridgePlugin.py`（QQ / AstrBot 桥接隔离）— **PASS**

---

## 4. 安全、备份与仓库状态
- **Git 分支**：所有变更严格保留在本地 `feat/gpt-dragon-girl` 分支，未推送远程，未发布，未修改 `main` 与备份分支 `backup/pre-gpt-dragon-20261229`（均停留在 `af32506`）。
- **个人配置安全**：未覆盖用户原有主题/角色偏好，修改前已在本机备份 `%LOCALAPPDATA%\EchoDesktop\`（私有配置与备份文件均不随仓库分发）。
- **启动体验**：
  - 桌面端：直接双击 `start.cmd`（暮色电台）或 `start-pet.cmd`（透明桌宠），点击切换角色至 **GPT 龙娘**，右键即可切换 `交叠站姿 / 垂手站姿`、16 套表情、全部专属互动及界面主题。
  - 网页端：本地起静态服务打开 `site/index.html?persona=gpt` 即可体验完整 WebGL 舞台、双站姿、16 表情、专属互动与月光初雪主题。
