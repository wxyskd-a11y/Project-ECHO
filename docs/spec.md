# Project ECHO 第一阶段运行规范

## 状态与数据

- 当前仅有 Claude。角色偏好存放于 `%LOCALAPPDATA%\EchoDesktop\persona.txt`，仅包含 ID。文件缺失、不可读或 ID 已不存在时回退到目录第一项。无法写入时本次切换仍然生效。
- 单个窗口持有一个会话。专注范围为 1～180 分钟，默认 25 分钟。重复开始不覆盖已有计时。最小化后计时继续，睡眠期间不唤醒电脑，恢复后按系统时间检查截止时间。
- 计时到期先清除截止时间再发一次提醒，按当前角色显示完成文案。退出后不恢复计时或聊天记录。
- 本地事件工作流由桌面进程执行。GitHub Actions 仅负责仓库自动测试。

## 测试

在仓库根目录运行以下命令。

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests\Run.ps1
```

测试使用临时偏好文件、模拟时钟与实际 WPF 控件。覆盖角色恢复、重复 ID、计时边界、重复启动、切换、取消、到期通知和立绘显示。不会读写用户角色偏好或播放测试音。推送、拉取请求或手动启动均可触发 [Windows checks](../.github/workflows/check.yml)。

模块边界及后续计划见 [架构文档](architecture.md)。

`tests/VoiceCore.ps1` 与 `tests/VoiceUI.ps1` 严格使用模拟语音后端，不打开音频设备或麦克风。

## 暮色电台

Echo.Desktop/Lounge.xaml 与 Lounge.ps1 实现默认对话窗口。Window.xaml 保留信号站。Emblem.ps1 为两个界面和窗口图标绘制点阵标志。切换时复用角色画面与计时状态。会话和草稿仅存在内存中。计时提醒进入当前会话。自定义壁纸可从信号站的图片菜单载入。

tests/Desktop.ps1 还会检查会话记录、长文本滚动、草稿、跨界面计时控制及单角色下隐藏切换按钮。UI 测试跳过个人偏好写入。
