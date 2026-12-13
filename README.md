# Project ECHO

回响计划是一款从 Windows 桌面起步的个人陪伴助手。当前版本离线运行，提供 Claude 和星芽两个角色、专注计时和本地规则回复。Claude 是角色名称，目前没有连接 Claude API。

[架构与实施顺序](docs/architecture.md) · [运行与测试规范](docs/spec.md) · [自动测试](https://github.com/wxyskd-a11y/Project-ECHO/actions)

## 快速开始

在 Windows 上下载并解压完整项目，双击 [start.cmd](start.cmd)。需要 Windows PowerShell 5.1 和 WPF，无需安装第三方依赖。拖动标题栏可移动窗口。

<img src="docs/desktop.png" width="300" alt="Project ECHO 桌面客户端中的 Claude">

1. 输入「你好」或「我在学循环」，看看 Claude 的回答。
2. 输入「专注 5」或点击「专注 25 分钟」。计时中可以最小化窗口。
3. 点击「切换角色」或输入同名指令。星芽会接手剩余计时，重启后仍会选中星芽。
4. 到点后窗口恢复，并播放系统提示音。可以提前输入「取消」。关闭窗口会结束计时。

只保存角色 ID。项目当前不保存聊天内容，不启用麦克风、开机启动或云端服务。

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
| [Echo Desktop](src/Echo.Desktop) | WPF 悬浮窗、角色切换和交互 |
| Echo Memory | 规划中，用户可管理的长期记忆 |
| Echo Voice | 规划中，语音输入与合成 |
| Echo Mobile | 规划中，手机端配对与交互 |
| Echo Robotics | 远期，实体设备连接 |

下一步是给 Echo Core 增加可选的模型适配器，保留离线模式。详见[实施顺序](docs/architecture.md#实施顺序)。
