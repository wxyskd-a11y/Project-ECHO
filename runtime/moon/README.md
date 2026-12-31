# Moonlit · 银发龙娘

## 交付索引

- 本轮保留核准立绘，重新制作透明蒙版和说话绑定，校正半闭眼。抠图流程、模型对比及局部修补输入见 docs/moonlit-matting.md。
- deliver/Art 为原尺寸素材、Alpha、三种网络对比及六背景检查图。Rig 前缀为 Cubism 实际透明帧。Eyes 和 Vowels 左侧返工前，右侧返工后。
- ECHO-Silver.mp4 为 1920 × 1080、60 fps。0 秒待机与切换，9 秒追踪，18 秒摸头，27 秒日语语音，36 秒起每 1.5 秒一种表情，60 秒结束。使用真实 Cubism 模型固定步长采集，鼠标轨迹和互动由脚本驱动，未使用补帧。这不代表设备实时性能。
- 本机旧版位于 runtime/moon/pre-matte，保留原始素材、两套旧模型、控制器、构建程序和此前的交付文件。回退须成套恢复，使用备份中的 Moonlit 覆盖网页和桌面运行目录，moonlit.js 覆盖两端控制器。不要把旧目录混入新交付。

## 本地体验

用开启 WebGL 的 Edge 或 Chrome 打开交付目录中的 ECHO.html。可按住头顶约 3.5 秒再松开，也可点龙角、脸颊、尾巴、小蓝云或身体。下方可以切换表情、站姿和景别。日语试听使用项目已有的本地语音，离线页没有接入聊天和记忆。

## 重新构建

源包解压至独立目录。在解压根目录中，使用安装了 NumPy、SciPy、Pillow 的 Python 3.11 或更新版本运行以下命令。脚本将覆盖该目录下同名的构建输出，不要覆盖另一个工作树。

```powershell
python -B runtime/moon/model.py
python -B runtime/moon/layers.py
node tests/Moonlit.mjs
```

- runtime/moon/source 中 master.png 是定稿，fold.png 和 close.png 是交叠及闭眼说话补画。source/ 的两个旧 Alpha 供对照。clean/ 中四幅非预乘 PNG 是当前模型的分层输入。立绘为 941 × 1672，运行坐标为 1334 × 2000，图集为 2048 × 2048。
- art.py 拆分和修复图层。open、clasp 中的 PNG 为构建输出，坐标见同名 JSON。要替换图层，把同名同尺寸 RGBA 文件放入 runtime/moon/override/open 或 runtime/moon/override/clasp 再运行 model.py。两个姿势要分别覆盖。
- Moonlit-open.psd、Moonlit-clasp.psd 各含 17 层，提供原位眼口及隐藏的闭眼、说话参考。Moonlit-UV.psd 含 17 层（包括 SmileLip、PoutLip、BrowR、BrowL），用来编辑实际的眉毛、眼睑、虹膜、嘴型和腮红展开纹理。编辑后按原 PNG 大小和名称导出至 override 目录。PSD 不包含变形器，改参考层不会自动反映到绑定上。
- model.py 生成两个模型各自的纹理、曲面、关键形状、遮罩、物理配置和参数说明。compiler.py 使用随附的 [py-moc3](https://github.com/Ludentes/py-moc3) 二进制写入器，许可证见 py-moc3/LICENSE。无 Cubism Editor 的 .cmo3 文件。
- site/live2d/moonlit.js 负责运行时表情、动作、接触区域与语音。修改后复制到 src/Echo.Desktop/live2d/moonlit.js，运行 node tests/Moonlit.mjs。stage.html 是 ECHO 宿主入口，单独运行需要完整项目自带的 Cubism Core 及 PixiJS 等依赖。
- 安装脚本会在桌面缺少 Moonlit 目录时复制网页模型。构建脚本直接同步至 runtime/live2d/model/Moonlit。旧 GptDragon 路径只用于兼容识别。两套站姿各 29 个 ArtMesh，11 个 Warp 变形器，2 个眼部遮罩，放松 50 个参数、交叠 49 个。没有载入旧龙娘网格或旧五官。
- 本机完整工程保留了离线打包、浏览器录制和对比板脚本。依次使用 python runtime/moon/package.py、node runtime/moon/offline.mjs --moon --cubism、node runtime/moon/movie.mjs --moon --cubism、python runtime/moon/encode.py、python runtime/moon/boards.py、python runtime/moon/verify.py。它们需要完整工作树中的浏览器测试工具、旧版截图、背景、语音与电平记录，另需 soundfile 和 imageio-ffmpeg。成片是 Chrome 实际渲染逐帧采集，固定时间步，后期混入两句日语。演示没有调用在线对话。

## 现有限制

原画为单一侧倾视角，正脸大幅转头和被挡住的肢体没有独立多视角补画。站姿按模型切换，没有完整的中间手臂过渡。瞳孔和高光随虹膜移动，眉毛局部变形，牙齿、舌头与口腔同属说话贴图。日语口型根据电平和读音位置估计，也可提供按毫秒标注的 mouthTrack.vowels 数组，含 startMs、endMs、vowel。试听没有做音素强制对齐。刘海、耳朵和头部部分共用网格，部分饰物随衣料联动。放大可见原画分辨率限制，强变形时需留意眼尾、袖口和翼根。截图和视频用于视觉审核，不等于已验证每个极端组合。
