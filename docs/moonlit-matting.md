# Moonlit 银发龙娘批量抠图

在 feat/gpt-dragon-girl 所在工程根目录执行。独立环境使用 Python 3.12，CPU 推理。第一次安装和下载权重需要网络，已有本机环境可跳过前两行。

```powershell
uv venv --python 3.12 runtime/moon/env
uv pip install --python runtime/moon/env/Scripts/python.exe -r scripts/moonlit-matte-requirements.txt
$env:REMBG_HOME=(Resolve-Path runtime/moon).Path
$env:OPENBLAS_NUM_THREADS=1
$py="runtime/moon/env/Scripts/python.exe"
& $py -B scripts/moonlit_matte.py runtime/moon/source --out runtime/moon/check --sky site/assets/wallpapers/gpt-observatory.webp --cache runtime/moon/cache --models isnet-anime birefnet-general birefnet-general-lite --compare
& $py -B tests/test_moonlit_matte.py
```

输入是单层文件夹，可混用 PNG、WebP 和 JPEG，每个文件主名唯一。输出到独立目录，重复执行会覆盖该目录下的同名结果。配套灰度图使用「文件名_alpha.png」。请按原图像素坐标标注，脚本不改变分辨率。透明 PNG 和其他立绘附带的已有 Alpha 默认跳过分割。原始签名匹配的三幅白底图走专用流程，原有两个轮廓蒙版只作先验。fold 额外生成独立的 Nimbus，避免保留托云图的速度线。

## 选择依据

项目的 art.py 已有蒙版读取、轮廓分析和最近实色恢复。延续这些做法，移除旧的按亮度猜缝隙逻辑。在三张源图上各跑一次 rembg 的 isnet-anime、BiRefNet General 和 Lite。看 deliver/Art/Models.png，每组从上到下依次为耳后、左卷发、指缝或交叠站姿右卷发。General 会封住几处背景。Lite 的一些细发不够完整。三个模型都误留了托云指缝。采用前两者 66% 和 34% 的粗轮廓先验，第三个仅用于比较。线稿分区和已核对的缝隙优先级更高。其他图片默认同样使用前两项。自选 --models 时第一和第二个才参与融合。

四连通检查外部和内部，保留相邻线稿。原图以 SHA-256 绑定手工检查的背景种子。以轮廓附近两像素建立三值图，用 PyMatting 闭式解和局部实色约束处理半透明边缘，按估计的背景和覆盖率还原前景色。导出非预乘 RGBA。Cubism 所用 Pixi 纹理实测 alphaMode 为 1，WebGL 画布 premultipliedAlpha 为 true，不应在 PNG 中再乘一次。

## 已有素材局部修补

```powershell
& $py -B scripts/moonlit_matte.py input --out output --hints hints.json --sky site/assets/wallpapers/gpt-observatory.webp
```

示例仅用于说明字段。坐标取自目标图内部，左上角为零点。background 指向被线稿包围的背景。crops 最多四组，供放大板取样。

```json
{"pose1":{"background":[[757,390]],"paper":[255,255,255],"crops":[[757,390],[344,308],[615,273],[685,405]]}}
```

已有 RGBA 无标记则逐像素保留。有标记时只更新指定封闭区和窄边，过大或未封闭的选区会报错。仅当已确认边缘预混了白色背景，才给这个文件增加 white_matted 为 true。对普通无蒙版原图也可使用 foreground 提示保留被线稿围住的亮部。新图没有专属种子和审校保证，需在多背景下检查发丝、指缝，必要时补点。没有提供背景且找不到工程壁纸时只生成五种测试背景。

## 发布到本地模型

先检查透明图、灰度 Alpha、六背景、400% 和 before-after 对照，后者左侧是原图或原有 Alpha 合成，右侧是输出。通过后只把 master.png、fold.png、close.png、Nimbus.png 四个 RGBA 拷贝到 runtime/moon/clean，再按 runtime/moon/README.md 运行模型构建。勿覆盖 source。预览、脚本与模型均为本地文件，构建不执行 Git 发布。

模型权重和分割缓存没有打进源包。使用不同权重时换一个 --cache 目录。只重建 Cubism 时直接使用 clean 即可，无需模型下载。