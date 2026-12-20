# 在 ComfyUI 里给机器人换背景

两张图用了同一张机器人贴纸和同一片星空，只有蒙版不同。看机器人眼睛下方的浅色机身，容差 17 时它保持原色，调到 18 时星空就会穿进去。

![左图容差 17，机器人机身完好。右图容差 18，浅色机身被星空覆盖。](compare.png)

这个工作流用 ComfyUI 自带的节点合成两张现成的图片，无需下载模型或安装插件。想让 AI 按提示词画出星空，可以接着试试 [Anima 局部重绘](anima.md)。

## 运行示例

在 GitHub 仓库首页点 **Code → Download ZIP**，解压后打开 `docs/comfyui` 文件夹。

1. 把 [input 文件夹](input)里的四张 PNG 直接复制到 ComfyUI 的 `input` 目录下，保留文件名。复制后应能找到 `input/moonwand-robot.png`。
2. 打开 ComfyUI，把 [moonwand-background.json](moonwand-background.json) 拖进画布。
3. 点击 **运行**。右上方的预览使用容差 17，右下方使用 18。两张图的背景都应变成星空，只有下方的机身也会变成星空。

如果 ComfyUI 没有找到图片，也可以在左侧四个加载节点里按标题分别上传[机器人原图](input/moonwand-robot.png)、[星空背景](input/moonwand-stars.png)、[容差 17 的蒙版](input/moonwand-17.png)和[容差 18 的蒙版](input/moonwand-18.png)。

## 换成自己的蒙版

在 [MoonWand](../../README.md#保存成品或蒙版) 里选中要替换的区域，点 **导出蒙版**。把左侧的机器人和星空换成你的原图和同尺寸的新背景。两个预览共用这两张图，把两处蒙版都换成刚导出的 `-mask.png` 后再运行。要比较两种设置，可以分别导出两张蒙版，各接一路。

- 在 `LoadImageMask` 中选 **red**。MoonWand 把去除强度写在 RGB 通道里，Alpha 通道始终不透明。若预览里背景完全没变，先检查这里。
- 在 `ImageCompositeMasked` 中，原图接 `destination`，新背景接 `source`，蒙版接 `mask`。白色换成新背景，黑色保留原图，灰色按强度混合。
