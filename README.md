# 星芽 · Windows 桌面陪伴助手

这是可运行的本地框架。双击 start.cmd，拖动标题栏移动小窗。需要 Windows 桌面、Windows PowerShell 5.1 和 WPF。无需安装额外依赖。

输入「专注 5」开始五分钟计时，或者点击「专注 25 分钟」。窗口可以最小化。到点后小窗恢复，角色微笑并播放系统提示音。输入「取消」可停止计时，关闭窗口会丢弃当前计时。其他指令有「几点了」「帮助」「你好」。

当前对话由本地规则处理。没有启用模型、语音、QQ、AnimaVN、n8n、开机启动或聊天记录持久化。没有读取个人配置或上传聊天内容。计时以系统时间为准，睡眠期间不唤醒电脑。

## 开发

在仓库根目录执行 `powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests\Run.ps1`。推送和拉取请求会触发 Windows 自动测试，也可手动触发。详细结构见 [工作流说明](docs/spec.md)。

默认角色为 Q 版 Claude，点击标题栏「切换角色」可切回星芽，专注计时保持不变。Claude 使用透明立绘和轻微浮动效果，沿用本地规则回复，不连接 Claude API。
