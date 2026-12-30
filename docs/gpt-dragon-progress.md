# Project ECHO — GPT 龙娘（GptDragon）共享进度文档

- **角色 ID / 名称 / 资源目录**：`gpt` / `GPT 龙娘` / `GptDragon`
- **工作分支**：`feat/gpt-dragon-girl`（备份分支 `backup/pre-gpt-dragon-20261229` 与 `main` 均保持于 `af32506` 未修改）
- **用户数据备份**：本机私有配置目录 `%LOCALAPPDATA%\EchoDesktop\` 已于改造前本地备份（不入库）
- **执行分工记录**：
  - Stage 1 实际调用本机 Codex CLI v0.180.0 完成完整 462 行技术规格书（`docs/gpt-dragon-tech-spec.md`）；Stage 10–11 由 Codex CLI 结合 `ui-ux-pro-max` 完成三场景与全屏转场升级；Stage 14（v8 最终精修）多 Agent 分工完成：Codex 完成任务 A（92px 眼距重建）、任务 B（零穿模手臂与折袖联动）、任务 C（120Hz 丝绸行波与流苏剥离）及 Web 转场升级，随后 Antigravity 接棒完成任务 D（Desktop WebView2 三角色转场与 30fps 确定性录屏修复）、任务 E（`ui-ux-pro-max` 三角色主题鼠标动效 UI）、v8.2 面部唇/眉/腮红/闭眼睫毛自然化精修、全套验收图板 + 终版 MP4 抽帧验收与全仓 12/12 回归测试。
- **最终状态**：**Stages 0–14 全部 100% 完成并验收通过（v8.2 92px 原画级眼距 + 饱满自然唇眉腮红与 1:1 闭眼睫毛 + 0 穿模双臂 + 120Hz 丝绸衣摆流苏 + 双端 1320ms 三角色转场 + `ui-ux-pro-max` 鼠标动效 UI + 月下拾光 + 沢城みゆき专属日语声线 + 12/12 全绿）**

---

## 阶段进度总表

| 阶段 | 内容 | 状态 | 关键产物 / 验收指标 |
|---|---|---|---|
| **Stage 0** | 源码审计、环境检查、分支与配置备份 | ✅ 完成 | 确认 Cubism 5.3 未验证 PRO 授权且无 CLI；建立 `feat/gpt-dragon-girl` 与本地配置备份 |
| **Stage 1** | Codex 编写架构与动画技术规格书 | ✅ 完成 | `docs/gpt-dragon-tech-spec.md`（462 行） |
| **Stage 2 (v1→v2)** | 高保真原画重绘（按 Claude/红莉栖双站姿流程） | ✅ 完成 | 正面对称平视 `Relaxed（垂手）` 与 `Folded（交叠）` 双底图（头/腿像素对齐偏差仅 `0.63 / 1.06`），更新 `assets/gpt.png` & `site/assets/gpt.png` |
| **Stage 3 (v2)** | 精细拆层、遮挡补绘、可编辑 PSD、Cubism 规范与图集 | ✅ 完成 | **68 角色图层 + 7 小蓝云图层 = 75 图层 / 17 Cubism 分组**；Folded/Relaxed 重组误差仅 `1.46` / `1.03`；3 张 2048×2048 图集；可编辑 19.0 MB `GptDragon.psd`；完整 `model3/cdi3/physics3/16×exp3` |
| **Stage 4 (v2)** | 60 FPS WebGL 网格形变引擎、双站姿、16 表情、8 互动、小蓝云 | ✅ 完成 | `gpt-dragon-{speech,cloud,behavior,rig}.js`（桌面/网页 SHA-256 一致）；支持 `交叠 / 垂手` 切换与动作自动展开、120Hz 固定步长物理、日语口型同步、小蓝云 11 种状态 + 抱云 + 10 分钟零遮挡 |
| **Stage 5** | 月光初雪专属主题、初雪动态壁纸与 ECHO 全模块深度接入 | ✅ 完成 | `Theme.ps1`、`LifeBridge.ps1`、`Backdrop.ps1`、`Dust.ps1`、`Live2D.ps1`、`Presence.ps1`、`DesktopPet*`、`Echo.Core/*`、`Echo.Voice` 严格音色隔离、`site/` 与 `functions/api/` |
| **Stage 6** | 真机 WebGL / WPF 逐项视觉验收与性能内存压测 | ✅ 完成 | 16 表情特写网格、14 动作/小蓝云/双站姿网格、Web 三角色界面、WPF 月光初雪界面全部目视验收；实测 **1.04 ms/帧（p95 1.6 ms）**、30 轮重建释放 `stageChildren=1` 零泄漏 |
| **Stage 7** | 12 套自动化测试全绿、演示视频压制与交付报告 | ✅ 完成 | 12/12 测试套件全绿；压制 `GPT-Dragon-ECHO-Demo.mp4`（1280×720 @ 30fps, 15s, 8.01 MB）；产出 `docs/gpt-dragon-delivery.md` |
| **Stage 8 (v4)** | 线性去混色 Alpha 抠图重制与全图层缺陷清理 | ✅ 完成 | 基于原始 JPEG 零腐蚀重抠（`clean_v4.py` / `rebuild_dragon_v4.py`）；清除全部 274 处尾巴纯黑像素、翼根纸片、双层重影与首页双角色闪现；压缩为 2×2048 图集 |
| **Stage 9 (v5)** | Nano Banana 3 美术部件升级 + 2.5D 建模与动作物理深度精修 | ✅ 完成 | 调用 Nano Banana 3 生成原画级挥手右臂 `Arm_Wave_R` 与 4 形态无眼小蓝云（普通/雷云/抱枕/害羞）；71 角色层 + 7 云层 = **78 图层 / 8,667 顶点 / 14,736 三角面**；升级 2.5D 头/角/耳/眼透视、紧致眼眶遮罩与星光虹膜、日式渐细笔触口型与立体口腔、双关节挥手、翼尖弹性滞后、摸头眯眼享受与小蓝云表情系统；WebGL 实测 **1.83 ms/帧（p95 2.2 ms）**，6 套自动化测试 + 15 帧首页三场景实测 0 报错 |
| **Stage 10 (Codex + ui-ux-pro-max)** | Codex CLI 额度重置后调用 `ui-ux-pro-max` 执行三场景华丽升级与角色华丽转场 | ✅ 完成 | 实际调用本机 `codex exec`（`gpt-6.3-astra`）并遵循 `ui-ux-pro-max` 升级 `site/{index.html,styles.css,scenes.css,scenes.js,app.js}`；完成暮色书房/夜间实验室/月光初雪三套精雕液态玻璃场景与 910ms 可打断戏剧化全屏转场 |
| **Stage 11 (Codex 迭代 + 终版验收)** | 定制 Claude ECHO 徽标转场 & GPT 天龙座星座图转场、重录综合演示视频、全仓 12/12 测试全绿 | ✅ 完成 | 续接 Codex 会话升级 Claude 黄金 ECHO 徽标光环转场与 GPT 天龙座初雪星座图转场（`α–ε DRA`、`0°–270°` 刻度、渐绘星链）；同步桌面端 `stage.html` 缓存版本号 `echo-gpt-5`；重录 1280×720@30fps 综合演示视频 `GPT-Dragon-ECHO-Demo.mp4`；全仓 **12/12 自动化测试套件 + 28 帧实机 Chrome WebGL 巡检全绿** |
| **Stage 12 (v6 表情与手部动作深度精修)** | 16 套表情全面重制 + 新增原画级左手 `Arm_Wave_L` + 挥手/拢发/拍云/抱云零重影精修 | ✅ 完成 | `rebuild_dragon_v6.py` 扩展至 **72 角色层 + 7 云层 = 79 图层（8,966 顶点 / 15,264 三角面，0 纯黑伪影，2×2048 图集）**；新增刘海上层半透精绘眉（`browOverlayGfx`）、情绪联动上睑倾角、下睑笑眼弧线、额头五层渐变黑线、`smirk` 不对称挑眉与小虎牙、`hurt` 下睑水光泪珠、`puff` 饱满鼓脸与紧抿小嘴；右手挥手与左手拍云均实现 `[0.50..0.545]` 像素级对齐无重影交接 + 65ms 腕尖延迟回弹，`idleHair` 手势内拢抚发并联动侧发摆动，`Arms_Folded` 抱云改用刚性指节托举紧贴云底且无横向拉伸；同步 `?v=v6`/`?v=echo-gpt-6`、重录 v6 演示视频，**12/12 自动化测试 + 16 表情/8 手势/10 连拍交接帧全绿** |
| **Stage 13 (v7 零贴图手绘眼 + 月下拾光 + 沢城みゆき专属语音微调)** | 4× 超采样手绘眼部重制、16 表情自然化、月下拾光场景替换、RTX 5060 雷电将军日语声优（沢城みゆき）语音微调接入 | ✅ 完成 | `rebuild_dragon_v7.py` 用 Nano Banana 3 手绘淡紫水彩虹膜、纯净上睫毛与双眼皮折痕、精致下睫毛及分离高光全面替换 37px 低分数学圆贴图（**4× 超采样入图集，0 纯黑伪影**）；`gpt-dragon-rig.js` 新增眼睑内侧动态环境光遮蔽投影（`eyeShadowGfxR/L`）、视线-眼睑耦合、柔和半透细眉与空气感水光泪线，5.4× 眼部特写彻底消除贴图感；接入本地 `ECHO-Moongrass-Live.mp4`（月下拾光）动态壁纸及无人物纯风景云海网页场景；基于 52 段（14.55 分钟）雷电将军/影日语素材在本机 RTX 5060 上完成 12 轮 GPT-SoVITS v2 S1 专属微调（`top3_acc = 92.25%`），产出独立 `GPT_GptDragon_Sawashiro_v2.ckpt` 并预缓存 15 条常用台词，全链路接入 `PersonaSpeech.py`/`PersonaSpeechHttp.py`/`Voice.ps1`/`functions/api/tts.js`，**12/12 自动化测试全绿** |
| **Stage 14 (v8 眼距/穿模/衣摆/双端转场/鼠标动效终版)** | 92px 眼距收敛、0 穿模双臂与折袖同步、120Hz 丝绸衣裙流苏物理、双端 1320ms 三角色转场、30fps 确定性录屏修复、`ui-ux-pro-max` 三角色鼠标动效 UI | ✅ 完成 | Codex 完成任务 A/B/C（`rebuild_dragon_v8.py` 收敛眼距 `102 → 92px` 并清掉残眉与半闭眼双线；1,911 帧 7,434,594 次三角形检查 0 翻面，肘部最大偏差 `0.0063px`、折袖接缝 `0.421px`；120Hz 弹簧历史行波衣裙 + 6 条剥离流苏）及 Web 1320ms 转场；Antigravity 接棒完成 Desktop `stage.html` 1:1 三角色转场（区分 Persona，同角色换站姿零误触发，保留 GPT→Claude 395ms 离场抱云）、新建 `site/cursor-fx.{css,js}`（`warm/crimson/snowbound` 三主题星环/HUD/菱形星芒 + 磁吸限幅 + 卡片微光 + Live2D 同源 iframe 桥接 + 空闲 1.2s 停帧与 `sky-still`/减少动画关闭）、修复 `record_v5_showcase.mjs` 按 1000/30ms 步进 WAAPI 时钟重录 `GPT-Dragon-ECHO-Demo.mp4`（三次转场各完整可见 **1.233s** / 峰值 **0.70–0.73s**），产出 5+2 张 v8 验收图板并跑通 **12/12 自动化测试 + `baseline.py` 双端 SHA-256 校验全绿** |

---

## 技术路线诚实标注

1. **生产实时渲染路线**：**PixiJS 6 WebGL 79 图层（72 角色层 + 7 云层）双站姿索引三角网格形变 + 层级骨骼 + 动态眼睑/刘海上精绘眉/情绪叙事层 + 120Hz 固定步长物理 + Cubism 兼容参数总线**（非整图缩放平移假 Live2D；共 8,966 顶点 / 15,264 三角面，与桌面 WebView2、透明 DirectComposition 桌宠、Web 舞台完全共用）。
2. **Cubism 迁移能力保留**：因本机 Live2D Cubism 5.3 未激活 PRO 商业授权且不提供命令行编译接口，已完整交付可直接导入 Cubism 5.3 的分层 `.psd`（79 图层 / 17 分组，含 `PartArmsFolded` 与 `PartArmsRelaxed`（含 `Arm_Wave_R/L`））及规范文件（`GptDragon.model3.json`、`GptDragon.cdi3.json`、`GptDragon.physics3.json`、16 个 `expressions/*.exp3.json`）。
3. **专属日语语音训练（沢城みゆき / 雷电将军声优）**：基于 52 段（14.55 分钟）雷电将军 / 影纯净日语语音素材，在本机 RTX 5060 GPU 上完成 12 轮 GPT-SoVITS v2 S1 专属微调（`loss 1884 → 555`，`top3_acc 92.25%`），独立部署于 `voice-ja/gpt/`（`GPT_GptDragon_Sawashiro_v2.ckpt` + `SV_GptDragon_Sawashiro_v2.pth` + 收紧停顿版 `ref_cool/ref_warm/ref_regal` + 15 条预缓存台词），严格与 Claude / 红莉栖目录隔离（缺少 `gpt/` 权重时绝不借用其他角色声线）。
