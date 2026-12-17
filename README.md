# MoonWand

**点一下背景，再点一下需要保留的颜色。** MoonWand 会算出魔棒能用的最大安全容差。如果背景已经选中了保护点，虚线会标出一条导致误选的路径。

[下载单文件离线版](https://github.com/YunoSeng/MoonWand/raw/refs/heads/main/docs/index.html) · [快捷键与鼠标操作](#快捷键与鼠标操作) · [MoonBit 接口](pkg.generated.mbti) · [示例与单元测试](wand_test.mbt)

![机器人贴纸的浅色描边使背景与身体相通，虚线从 A 穿过描边直到 B](docs/editor.png)

## 试一试

1. 下载 `index.html`，用现代浏览器打开。示例里紫色表示会被删除的区域。默认容差 26，背景 A 会穿过机器人左侧的浅色描边，选中身体内的 B。
2. 点「应用安全容差」。容差降到 17，身体内部保留下来。切到「效果」看透明背景，导出 PNG 不会带上点位、路径和选区颜色。
3. 拖入自己的图片，按 **W** 点背景，再按 **P** 点想保留的位置。可以添加多个保护点。检查选区后，点「导出 PNG」保存。

## 快捷键与鼠标操作

在编辑器右上角点 **?** 可以随时打开操作指南。字母键用于切换工具，切换后在画布上点击或拖动。

| 按键或手势 | 用法 |
| --- | --- |
| <kbd>W</kbd> 魔棒 | 点击背景设置起点 A，紫色区域会在导出时变透明。 |
| <kbd>P</kbd> 保护点 | 点击要保留的位置设置 B，再点已有的 B 可移除它。 |
| <kbd>E</kbd> 去除 | 在想去掉的像素上拖动画笔。 |
| <kbd>R</kbd> 恢复 | 在误删的位置拖动，恢复原图的颜色和透明度。 |
| <kbd>H</kbd> 平移 | 拖动画布，在平移模式下双击画布可重新适应窗口。 |
| 按住空格拖动，或按住鼠标中键拖动 | 临时平移，松开后继续使用当前工具。 |
| 滚动鼠标滚轮 | 以鼠标位置为中心缩放。 |
| <kbd>Ctrl</kbd> + <kbd>Z</kbd> | 撤销上一步。 |
| <kbd>Ctrl</kbd> + <kbd>Y</kbd> 或 <kbd>Ctrl</kbd> + <kbd>Shift</kbd> + <kbd>Z</kbd> | 重做。 |
| <kbd>Ctrl</kbd> + <kbd>V</kbd> | 粘贴剪贴板中的图片，替换当前编辑。 |

在 macOS 上用 <kbd>⌘</kbd> 代替 <kbd>Ctrl</kbd>。也可以直接点击工具栏，或点「打开图片」选择文件。

图片在本机处理。支持 PNG、JPEG、WebP 静态图片，单张最多 32 MiB、16,777,216 像素，单边不超过 8192。导出保留输入尺寸。大图占用的内存随像素数增长，请在打开下一张图前保存结果。

## 安全容差保护什么

容差仅约束**这一次魔棒能到达的像素**。保护点周围的轮廓、旧选区和手动画笔需要自己检查。如果容差为 0 仍会误选，同色像素之间已经存在通路。沿虚线检查边界，或直接用恢复画笔修正。工具适合平涂图标、线稿和贴纸，复杂照片中的头发和半透明边缘通常需要手工处理。

## 在 MoonBit 项目里调用

核心包只依赖 MoonBit 标准库。可以从本地源码运行 `moon test`，或在其他模块中添加指向本仓库的本地路径依赖，在调用方的 `moon.pkg` 中导入 `"YunoSeng/moonwand"`。下面的三个像素分别代表白色背景、浅灰边界和白色主体。

```moonbit
test "a pale edge" {
  let rgba : FixedArray[Byte] = [
    255, 255, 255, 255,
    210, 210, 210, 255,
    255, 255, 255, 255,
  ]
  let s = @moonwand.analyze(rgba, 3, 1, 0, [2], 18).unwrap()
  assert_eq(s.safe_max, 17)
  assert_eq(s.hit_index, 2)
  assert_eq(s.path.length(), 3)
}
```

- `analyze(rgba, width, height, seed, protect, tolerance)` 接收逐行 RGBA 字节。起点和保护点用从 0 开始的像素编号 `y * width + x`。
- `mask` 是当前容差下的二值选区，每个像素占一个字节，255 表示选中。完全透明的像素不能通行，半透明像素按 RGB 比较。
- `safe_max` 的范围是 0 到 100。若容差为 0 就会误选，返回 -1。所有保护点不可达或未设置保护点时返回 100。
- `hit_index` 是到达的一个保护点的像素编号。未触及时返回 -1 和空路径。路径包含两端，体现最低连通容差，长度不一定最短。
- `combine` 提供替换、并集、减去和反选。输入不被修改。错误的尺寸、索引和容差通过 `Result` 返回，具体见 [公开接口](pkg.generated.mbti)。

### 算法

[selection.mbt](selection.mbt) 只沿上下左右扩展。每个像素都和起点比较 RGB 欧氏距离，允许距离为 `sqrt(3) × 255 × 容差 / 100`。代码用平方后的整数比较，避免在容差边界上引入浮点误差。

一条路径需要的容差取决于路径上与起点颜色相差最大的像素。程序把候选点按所需容差放入 101 个队列，按容差从小到大处理。一个像素的颜色代价与从哪边进入无关，所以首次从已处理的邻居发现它时，所需容差已是最小值。第一次到达任一保护点的容差减一，就是全部保护点的共同安全上限。每个像素最多进入一次队列，固定 101 档时，时间和空间均随像素数线性增长。

## 本地构建与核验

安装 [MoonBit](https://www.moonbitlang.com/download/) 和 Node.js 24，确保 `moon` 在 PATH 中。首次开发使用的编译器为 `moonc v1.0.0-rc2+ca74ebe6d`。

```sh
npm ci
npm test
npx playwright install chromium
npm run test:web
```

`npm test` 检查 MoonBit 模块，运行默认目标和 JavaScript 测试，打包网页，再使用独立的逐档填充算法对照 500 张固定随机种子的小图。浏览器测试会重新读取导出的 PNG，检查背景、保护点和部分透明像素，并验证选区操作与窄屏布局。Windows 未安装 Playwright Chromium 时，可使用已安装的 Edge。

只构建网页时，运行 `npm run build` 后打开 `dist/index.html`。发布用的 [单文件版本](docs/index.html) 来自这个产物。页面通过 [JS 桥接](cmd/bridge/bridge.mbt) 调用 MoonBit 生成的代码，在 Web Worker 中计算选区。

## 许可与来源

项目采用 [MIT 许可证](LICENSE)。MoonBit 核心、编辑器及示例图为本项目独立编写，开发过程中使用了 AI 编程辅助。示例图由 [绘图代码](web/art.js) 生成。
