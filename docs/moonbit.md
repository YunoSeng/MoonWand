# 在 MoonBit 中使用 MoonWand

[回到编辑器使用说明](../README.md) · [公开接口](../pkg.generated.mbti) · [构建和测试](#构建和测试)

核心库只依赖 MoonBit 标准库。传入逐行排列的 RGBA 像素，就能得到去除选区和误选路径。图像文件的解码和编码由调用方负责。

使用 `moonc v1.0.0-rc3` 或更高版本。在项目根目录执行 `moon add YunoSeng/moonwand` 添加已发布的 Mooncakes 依赖，再把下面的包导入项合并到需要调用它的 `moon.pkg`。

```moonbit
import {
  "YunoSeng/moonwand",
}
```

## 从三个像素开始

想象一张只有一行的图。左边是白色背景，右边是白色主体，中间隔着一道浅灰色的边。

| 像素编号 | 0 | 1 | 2 |
| --- | --- | --- | --- |
| RGB | 255, 255, 255 | 210, 210, 210 | 255, 255, 255 |
| 作用 | 起点 A | 浅灰边界 | 保护点 B |

容差 18 时，魔棒能穿过中间的灰色像素。降到 17，只有左边的背景会被选中。

```moonbit
test "keep the white subject behind the gray edge" {
  let rgba : FixedArray[Byte] = [
    255, 255, 255, 255,
    210, 210, 210, 255,
    255, 255, 255, 255,
  ]
  let leak = @moonwand.analyze(rgba, 3, 1, 0, [2], 18).unwrap()
  assert_eq(leak.hit_index, 2)
  assert_eq(leak.safe_max, 17)
  assert_eq(@moonwand.leak_pixel(rgba, leak.path).unwrap(), 1)

  let safe = @moonwand.analyze(rgba, 3, 1, 0, [2], leak.safe_max).unwrap()
  let out = @moonwand.composite(rgba, safe.mask, false).unwrap()
  assert_eq(out[3].to_int(), 0)
  assert_eq(out[11].to_int(), 255)
}
```

要运行这段代码，把它保存为仓库根目录下的 `example_test.mbt`，然后运行 `moon test example_test.mbt`。最后两行分别检查背景已完全透明、主体仍完全不透明。示例用固定输入，实际接收用户图片时请处理 `Err`。

### 在另一个本地模块中调用

假设克隆的仓库目录叫 `MoonWand`，你的模块目录叫 `demo`，两者在同一个父目录下。按照 [MoonBit 工作区文档](https://docs.moonbitlang.com/en/latest/toolchain/moon/workspace.html#dependency-resolution)配置本地依赖。

在两个目录的共同父目录创建 `moon.work`。

```toml
members = ["MoonWand", "demo"]
```

在 `demo/moon.mod` 声明模块依赖。在已有项目中把依赖合并到现有的 `import` 块，保留原模块名。

```moonbit
name = "demo/try_wand"
import {
  "YunoSeng/moonwand@0.3.0",
}
```

这次只在测试里使用 MoonWand，所以在 `demo/moon.pkg` 中给测试导入包。要从普通源码调用，去掉末尾的 `for "test"`。

```moonbit
import {
  "YunoSeng/moonwand",
} for "test"
```

把上面的测试保存为 `demo/example_test.mbt`，进入 `demo` 目录运行 `moon test example_test.mbt`。工作区会使用本地源码。

## 如何读懂选区结果

`analyze(rgba, width, height, seed, protect, tolerance)` 接收从 0 开始的像素编号。坐标 `(x, y)` 对应 `y * width + x`。每个像素占四字节，顺序为红、绿、蓝、透明度。完全透明的像素不可通行，半透明像素用原始 RGB 比较。

| 返回值 | 如何使用 |
| --- | --- |
| `mask` | 当前容差下的选区。每个像素占一个字节，0 保留，255 去除。 |
| `safe_max` | 能避开全部保护点的最大整数容差。返回 −1 表示容差 0 仍会误选，返回 100 表示没有保护点或所有保护点都不可达。 |
| `hit_index` | 当前容差下最先触及的保护点编号。没有触及时为 −1。 |
| `path` | 从起点到该保护点的路径，包含两端。未触及时为空。存在多条通路时只返回一条，长度不一定最短。 |

`safe_max` 是建议值。要真正改变选区，需要像示例那样重新调用 `analyze`。先判断它是否为负数，避免把 −1 当作输入容差。

### 为什么羽化后还要再检查？

魔棒只决定哪些像素被选中。扩张会扩大去除区，羽化会让邻近像素变成半透明。两者都可能影响刚刚避开的保护点。

1. 用 `finish_mask` 生成最终蒙版，看 `protection.affected` 是否大于 0。
2. 如果保护点受到影响，读出 `protection.safe_offset`。它是保持羽化半径不变时可用的最大偏移，且不会超过你请求的值。
3. 用这个偏移和**原来的二值选区**重新计算。若返回 `None`，说明允许的收缩范围内没有解，可尝试减小羽化或手动恢复。

```moonbit
test "protect the subject after expanding and feathering" {
  let rgba : FixedArray[Byte] = FixedArray::make(12, 255)
  let mask : FixedArray[Byte] = [255, 0, 0]
  let preview = @moonwand.finish_mask(rgba, mask, 3, 1, [2], 1, 1).unwrap()
  assert_eq(preview.protection.affected, 1)
  assert_eq(preview.protection.safe_offset, Some(0))

  let fixed = @moonwand.finish_mask(rgba, mask, 3, 1, [2], 0, 1).unwrap()
  assert_eq(fixed.mask[2].to_int(), 0)
}
```

## 接口速查

| 要做的事 | MoonBit 接口 | 测试 |
| --- | --- | --- |
| 选择与起点相连的颜色，求安全容差 | [`analyze`](../selection.mbt) | [连通和保护点](../wand_test.mbt) |
| 查找路径中与起点色差最大的第一个像素 | [`leak_pixel`](../leak.mbt) | [多条路径、并列和同色](../leak_test.mbt) |
| 替换、添加、减去或反选 | [`combine`](../mask.mbt) | [二值选区](../wand_test.mbt) |
| 在选区上原地绘制、合成新图、统计去除比例 | [`stroke`、`composite`、`coverage`](../paint.mbt) | [细笔画和透明度](../paint_test.mbt) |
| 清理独立小块，同时保留主体和受保护的细节 | [`remove_specks`](../cleanup.mbt) | [全部 512 种 3×3 选区](../cleanup_test.mbt) |
| 以圆形邻域收缩或扩张，再做水平和垂直羽化 | [`refine`](../refine.mbt) | [逐像素对照](../refine_test.mbt) |
| 根据保护点查找安全的边缘偏移 | [`protect_edges`](../protect.mbt) | [全图逐档对照](../protect_test.mbt) |
| 依次执行清理、偏移、羽化和保护检查 | [`finish_mask`](../finish.mbt) | [多步处理与复原](../finish_test.mbt) |
| 导出与原图对齐的不透明灰度蒙版 | [`removal_matte`](../matte.mbt) | [全部透明度和灰度组合](../matte_test.mbt) |
| 按透明度阈值裁切，保留指定的边距 | [`trim_rgba`](../trim.mbt) | [空图和留白](../trim_test.mbt) |

### 参数和边界情况

- **选区与蒙版。** 二值选区的非零值都表示选中。羽化后的蒙版用 0 到 255 表示去除强度。不要把它当成二值选区再次羽化。
- **单位。** 画笔直径为 1 到 160 像素。偏移范围为 −64 到 +64，羽化半径为 0 到 64，网页里两项的绝对值上限都是 32。覆盖率按原图中可见像素的平均去除强度计算，返回千分数。
- **小块清理。** `max_area` 默认 0，即关闭。斜角相接也算同一块。最大面积并列时保留按行扫描遇到的第一块。含保护点的前景块独立保留。
- **透明像素。** 合成时按蒙版强度降低原有透明通道的值。灰度蒙版把原本完全透明的位置设为黑色，其他位置直接使用去除强度。裁切找不到可见像素时返回零尺寸空图。

## 如何计算安全容差

从起点出发，只沿上、下、左、右四个方向移动。每个像素都和**起点颜色**比较。容差为 `t` 时，允许的最大 RGB 欧氏距离是 `√3 × 255 × t / 100`。实现使用整数比较平方距离，避免边界上的浮点误差。

一条路径要连通，必须越过沿途与起点色差最大的那个像素。假设直走需要容差 80，绕路只需 20，魔棒会先从绕路的那一侧碰到保护点。因此安全上限是 19，即使直线距离更短。[这个测试](../wand_test.mbt)复现了两条路径的竞争。

实现使用 101 个队列，按所需容差从低到高处理候选像素。进入同一像素时的颜色代价与方向无关，所以第一次从已处理的邻居发现它时，所需容差已经最小。每个像素最多入队一次，时间和空间都随像素数线性增长。

## 构建和测试

安装 [MoonBit](https://www.moonbitlang.com/download/)，确认命令行能找到 `moon`。在仓库根目录执行以下命令即可验证核心库。

```sh
moon check
moon test
moon test --target js
```

构建和测试网页还需要 Node.js 24。只构建时运行 `npm ci` 和 `npm run build`，然后打开 `dist/index.html`。完整验证可按下面的顺序执行。

```sh
npm ci
npm test
npx playwright install chromium
npm run test:web
```

- `npm test` 会检查核心库、测试四个编译目标、构建网页并核对 `dist/index.html` 与 `docs/index.html` 是否一致，再用[独立的填充算法](../tests/reference.test.mjs)对照 500 张固定随机种子的小图。
- [浏览器测试](../tests/editor.mjs)会实际导出并读取 PNG，检查保护点、羽化、灰度蒙版、裁切和撤销等行为。Windows 未安装 Playwright Chromium 时，可以使用已安装的 Edge。
- 网页通过 [JS 桥接](../cmd/bridge/bridge.mbt)调用 MoonBit，在 [Web Worker](../web/worker.js) 里计算选区和边缘。修改网页时请编辑 [web](../web) 下的源文件。
- [GitHub Actions](https://github.com/YunoSeng/MoonWand/actions/workflows/checks.yml) 会测试 README 中的可运行示例，生成模块包并在隔离消费者中安装测试，也会实际测试网页离线版。
- 如果离线版检查失败，把新构建的 `dist/index.html` 复制到 `docs/index.html`，再运行 `node scripts/check-offline.mjs`。
- 发布新版时，把测试通过的 `dist/index.html` 以 `moonwand-offline-v<版本号>.html` 为文件名上传到 GitHub Release 的 **Assets**。确认附件能下载后，更新 [README](../README.md) 中的下载直链、文件名和发布页链接。
