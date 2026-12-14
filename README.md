# Project ECHO

回响计划是一款从 Windows 桌面起步的个人陪伴助手。默认离线运行，支持专注计时、本地规则和可选的模型对话。Claude 是角色名，实际模型由你指定。

[架构与实施顺序](docs/architecture.md) · [运行与测试规范](docs/spec.md) · [自动测试](https://github.com/wxyskd-a11y/Project-ECHO/actions)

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

只持久化角色 ID。项目当前不写入聊天内容，不启用麦克风、开机启动或云端服务。

## 项目架构

实线表示已接通的调用，虚线表示规划中的连接。

```mermaid
flowchart LR
    Desktop["Echo Desktop · Windows"] --> Core["Echo Core · 事件与对话"]
    Desktop --> Persona["Echo Persona · 角色配置"]
    Persona -->|角色数据| Core
    Mobile["Echo Mobile · 移动端"] -.-> Core
    Robotics["Echo Robotics · 实体机器人"] -.-> Core
    Core -.-> Memory["Echo Memory · 长期记忆"]
    Core -.-> Voice["Echo Voice · 语音"]
```

| 模块 | 当前进度 |
| --- | --- |
| [Echo Core](src/Echo.Core) | 本地规则、事件路由、专注状态与提醒 |
| [Echo Persona](src/Echo.Persona) | 角色配置、立绘校验、角色偏好 |
| [Echo Desktop](src/Echo.Desktop) | WPF 悬浮窗、视图切换和交互 |
| Echo Memory | 规划中，用户可管理的长期记忆 |
| Echo Voice | 规划中，语音输入与合成 |
| Echo Mobile | 规划中，手机端配对与交互 |
| Echo Robotics | 远期，实体设备连接 |

## M2 自定义模型

在暮色电台或信号站顶部打开「模型设置」（或直接点击暮色电台顶部的模型名称），填入地址、模型 ID 和密钥，按「测试连接」或直接「保存并应用」。测试会向指定服务发送一条简短请求，可能计费。

- 使用 OpenAI 兼容的 Chat Completions 接口，默认开启 **SSE 流式输出**（实时逐字显示，服务不支持时自动回退为非流式 JSON）。可填 `https://api.example.com/v1` 或完整的 `/chat/completions` 地址。只允许 HTTPS，本机回环地址还可以使用 HTTP 和空密钥。
- 支持保存多套**配置预设**（地址、模型、流式开关、温度、超时秒数、自定义系统提示词）并一键切换，保存在 `%LOCALAPPDATA%\EchoDesktop\model.json`，不含任何密钥。手填密钥按接口地址仅保存在当前进程内存，更换到未配置密钥的新地址时会清空输入框。
- 自动配置时，在启动前设置进程环境变量 `ECHO_API_BASE_URL`、`ECHO_MODEL`、`ECHO_API_KEY` 及 `ECHO_CHAT_MODE=api`（可选 `ECHO_STREAM`、`ECHO_TEMPERATURE`、`ECHO_TIMEOUT_SEC`、`ECHO_SYSTEM_PROMPT`）。环境地址配置优先于本地文件。不要把密钥写入仓库。
- 仅普通聊天发送给服务商，包括系统提示词和本会话最近最多 6 轮成功对话。支持流式中断（保留已生成内容）、一键「重试上一条」、单条回复「复制」以及模型响应耗时显示，等待期间仍可正常使用本地计时和帮助。
