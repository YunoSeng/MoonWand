# MoonWand

**点一下背景，再点一下想保留的细节。** MoonWand 会算出魔棒能用的最大安全容差。背景一旦连到保护点，画面上就会出现一条虚线，帮你找到误选从哪儿穿了过去。

MoonWand 0.2.0 包含一个可独立使用的 **MoonBit 图像处理库**和一个离线抠图网页。魔棒、画笔、杂点清理、边缘修整、透明度合成与裁切都在 MoonBit 中实现。浏览器负责交互、显示、文件读写和 PNG 编码。

[下载单文件离线版](https://github.com/YunoSeng/MoonWand/raw/refs/heads/main/docs/index.html) · [快捷键与鼠标操作](#快捷键与鼠标操作) · [MoonBit 接口](pkg.generated.mbti) · [示例与单元测试](wand_test.mbt) · [自动检查](https://github.com/YunoSeng/MoonWand/actions/workflows/checks.yml)

![机器人贴纸的浅色描边使背景与身体相通，虚线从 A 穿过描边直到 B](docs/editor.png)

## 试一试

1. 下载 `index.html`，用现代浏览器打开。示例里紫色表示会被删除的区域。默认容差 26，背景 A 会穿过机器人左侧的浅色描边，选中身体内的 B。
2. 点「应用安全容差」。容差降到 17，身体内部保留下来。切到「效果」看透明背景，导出 PNG 不会带上点位、路径和选区颜色。
3. 拖入自己的图片，按 **W** 点背景，再按 **P** 点想保留的位置。可以添加最多 32 个保护点。检查选区后，点「导出 PNG」保存。

## 处理白边和杂点

| 遇到的问题 | 操作 |
| --- | --- |
| 主体周围留了一圈背景色 | 在「边缘调整」中把去除区扩张到 +1 px。主体被削薄时往负值方向收缩。 |
| 轮廓有锯齿 | 从羽化半径 1 px 开始，切换到「效果」检查半透明边缘。 |
| 背景上散落小点 | 勾选「清理孤立小点」。先给想保留的小装饰加上保护点，或在清理后标出它们，编辑器会重新计算。 |
| 需要紧贴内容的透明 PNG | 勾选「导出时裁掉透明空边」。裁切只去掉外围完全透明的行和列，哪怕透明度只剩 1/255 也会保留。 |

**安全容差和边缘修正分两步。** 例如，魔棒已经避开了保护点，但扩张和羽化又让这个位置变成了半透明。编辑器会提示受影响的点数。点提示下方的修正按钮，就能在保持羽化半径的同时，把去除区收回到刚好避开这些点的位置。若滑块范围内没有可用的修正，试着减小羽化或用恢复画笔修整。提示不会强制阻止导出。

清理小点默认关闭。开启后，程序先查找面积不超过 16 像素的独立前景块，斜角相接也算连通。最大的前景块和含有保护点的前景块会保留，最大面积并列时保留按行扫描遇到的第一块。然后再对去除区做收缩、扩张和羽化。滑块调整始终从原有选区重算。取消勾选可以恢复小点，「重置」会把扩张和羽化归零。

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

图片在本机处理。支持 PNG、JPEG、WebP 静态图片，单张最多 32 MiB、16,777,216 像素，单边不超过 8192。默认导出保留输入尺寸。大图占用的内存随像素数增长，请在打开下一张图前保存结果。

## 安全容差保护什么

安全容差只约束**这一次魔棒能到达的像素**。添加、减去、反选和画笔都可能改变选区。没有魔棒起点、使用减去模式，或添加前已选中保护点时，安全容差按钮会停用。减去模式下魔棒覆盖的位置会恢复，提示按扣除后的选区判断。保护点用于检查和提示，仍需自行确认周围轮廓。如果容差为 0 仍会误选，同色像素之间已经存在通路。沿虚线检查边界，或直接用恢复画笔修正。工具适合平涂图标、线稿和贴纸，复杂照片中的头发和半透明边缘通常需要手工处理。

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

  // 按安全容差重新选取，尝试扩张 1 px 并羽化 1 px。
  let base = @moonwand.analyze(rgba, 3, 1, 0, [2], s.safe_max).unwrap()
  let preview = @moonwand.finish_mask(rgba, base.mask, 3, 1, [2], 1, 1).unwrap()
  assert_eq(preview.protection.safe_offset, Some(0))

  // 用建议值重算，最后一个白色像素应保持完全不透明。
  let fixed = @moonwand.finish_mask(rgba, base.mask, 3, 1, [2], 0, 1).unwrap()
  let output = @moonwand.composite(rgba, fixed.mask, false).unwrap()
  assert_eq(output[11].to_int(), 255)
}
```

- `analyze(rgba, width, height, seed, protect, tolerance)` 接收逐行 RGBA 字节。起点和保护点用从 0 开始的像素编号 `y * width + x`。
- `mask` 是当前容差下的二值选区，每个像素占一个字节，255 表示选中。完全透明的像素不能通行，半透明像素按 RGB 比较。
- `safe_max` 的范围是 0 到 100。若容差为 0 就会误选，返回 -1。所有保护点不可达或未设置保护点时返回 100。
- `hit_index` 是到达的一个保护点的像素编号。未触及时返回 -1 和空路径。路径包含两端，体现最低连通容差，长度不一定最短。
- `combine` 提供替换、并集、减去和反选。输入不被修改。错误的尺寸、索引和容差通过 `Result` 返回，具体见 [公开接口](pkg.generated.mbti)。

### 图像处理接口

以下函数可直接在 MoonBit 项目中使用。二值选区用 0 表示保留，非零表示去除。羽化后的蒙版用 0 到 255 表示去除强度。每次调整都应传入二值选区，避免重复模糊。

| 实现 | 用途 | 测试 |
| --- | --- | --- |
| [`stroke`、`composite`、`coverage`](paint.mbt) | `stroke` 原地绘制连续圆形笔画。合成返回新 RGBA，预览时叠加紫色，输出时按去除强度降低原有透明通道的值。覆盖率以千分数表示。 | [笔画和透明度](paint_test.mbt) |
| [`remove_specks`](cleanup.mbt) | 按八连通清理前景，返回新选区、清理块数和像素数。面积阈值为 0 时关闭。 | [全部 512 种 3×3 选区](cleanup_test.mbt) |
| [`refine`](refine.mbt) | 按圆形邻域扩张或收缩，然后先水平再垂直做均值羽化。库支持偏移 −64 到 +64、羽化 0 到 64 像素，网页上限为 32。 | [与逐像素计算对照](refine_test.mbt) |
| [`protect_edges`](protect.mbt) | 检查保护点附近的区域，二分查找不超过请求值的最大安全偏移。`None` 表示在允许的收缩范围内没有解。 | [与全图逐档搜索对照](protect_test.mbt) |
| [`finish_mask`](finish.mbt) | 依次执行清理、偏移、羽化和保护检查。可选参数 `max_area` 默认 0，`max_shrink` 默认 64。 | [多步处理与复原](finish_test.mbt) |
| [`trim_rgba`](trim.mbt) | 根据透明通道阈值和留白裁切，返回左上角、尺寸和像素。完全透明时返回空图。 | [边界和留白](trim_test.mbt) |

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

`npm test` 检查 MoonBit 模块，运行默认目标和 JavaScript 测试，打包网页，再使用独立的逐档填充算法对照 500 张固定随机种子的小图。[浏览器测试](tests/editor.mjs)会重新读取导出的 PNG，核对保护点、羽化渐变、杂点清理、裁切尺寸与撤销结果，并检查窄屏布局。Windows 未安装 Playwright Chromium 时，可使用已安装的 Edge。

只构建网页时，运行 `npm run build` 后打开 `dist/index.html`。发布用的 [单文件版本](docs/index.html) 来自这个产物。页面通过 [JS 桥接](cmd/bridge/bridge.mbt) 调用 MoonBit 生成的代码，在 Web Worker 中计算选区及边缘。只检查核心库时可运行 `moon test` 和 `moon test --target js`。`moon package` 会在本地生成模块压缩包。

## 许可与来源

项目采用 [MIT 许可证](LICENSE)。MoonBit 核心、编辑器及示例图为本项目独立编写，开发过程中使用了 AI 编程辅助。示例图由 [绘图代码](web/art.js) 生成。
