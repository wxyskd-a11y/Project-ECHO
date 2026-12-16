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

[personas.json](../src/Echo.Persona/personas.json) 的第一项为首次启动角色。每个角色包含稳定的 id、名称、显示方式、欢迎语、问候、休息建议、学习提示、专注和结束文案。专注文案可引用 `{minutes}`。portrait 使用 assets 下的 PNG 文件名。当前仅提供 Claude，只有配置多个角色后才显示切换按钮。

[Persona.ps1](../src/Echo.Persona/Persona.ps1) 校验配置并提供偏好读写。增加立绘角色时复制一条 portrait 记录，修改字段并放入图片。提交前注意检查 .gitignore 的图片白名单。角色轮换按配置顺序执行，无需在界面添加角色名判断。

### Echo Memory

[Memory.ps1](../src/Echo.Memory/Memory.ps1) 提供无 WPF 依赖的长期记忆核心：按 `PersonaId` 严格隔离保存、查询、搜索、修改、置顶、删除与清空操作，使用原子文件替换读写 `%LOCALAPPDATA%\EchoDesktop\memory.json`，并提供有界的 `Format-EchoMemoryContext` 供可选 API 模式按开关注入系统提示词。[Desktop/Memory.ps1](../src/Echo.Desktop/Memory.ps1) 负责暮色电台「记忆」抽屉渲染与本地自然语言指令接线。

### Echo Desktop

[Desktop.ps1](../src/Echo.Desktop/Desktop.ps1) 是启动入口，组合角色数据、核心和 [Window.xaml](../src/Echo.Desktop/Window.xaml)。窗口负责按钮、表情、立绘缓存、系统提示音和每秒时钟。系统提示音独立于未来的语音模块。

## 实施顺序

| 阶段 | 交付目标 | 验收条件 |
| --- | --- | --- |
| 1 · 已完成 | Echo Core、Echo Persona、Echo Desktop 分离 | 断网可运行，切换视图不重置计时，旧角色 ID 回退到 Claude |
| 2 · 已完成 | Echo Core 可选模型与短期上下文 | 可选择本地规则或模型，网络超时可取消，计时不中断，测试使用模拟响应 |
| 3 · 当前 | Echo Memory | 用户主动保存、查询、修改、删除记忆，默认按角色隔离 |
| 4 | Echo Voice | 可选语音合成与按键说话，支持中断，默认关闭麦克风 |
| 5 | Echo Mobile | 设备配对、撤销和跨端消息，复用核心事件 |
| 6 | Echo Robotics | 先用模拟设备验证表情和状态同步，再接实际硬件 |

## 边界

第一阶段不依赖外部服务。规划中的三个模块（Voice、Mobile、Robotics）暂不建立空实现。M2 的密钥由进程环境提供，也可在模型设置里临时输入，角色配置、记忆文件和日志均不记录密钥。QQ、AnimaVN、n8n 可作为后续适配器，当前没有连接或改动这些服务。
