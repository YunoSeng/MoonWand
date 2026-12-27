# MoonWand

用 MoonBit 从 RGBA 像素生成抠图选区和局部重绘蒙版。给魔棒指定一个背景起点和几个想保留的像素，`analyze` 会返回选区、通向保护点的误选路径和最高安全容差。

核心库只依赖 MoonBit 标准库。图片的解码和保存由调用方负责。想直接处理图片，可以使用 [离线编辑器](https://github.com/YunoSeng/MoonWand#readme)。

## 在自己的模块中使用

在模块根目录执行 `moon add YunoSeng/moonwand`，再把下面的导入项加入使用它的包的 `moon.pkg`。

```moonbit nocheck
///|
import {
  "YunoSeng/moonwand",
}
```

## 三个像素的例子

左边是白色背景，右边是白色主体，中间隔着一道浅灰色的边。容差为 18 时，魔棒能越过这道边。把容差降到 17，导出的灰度蒙版就只会把左边的背景标成白色。

在仓库根目录运行 `moon test README.mbt.md`。如果在自己的包里试用，把下面的代码保存为 `example_test.mbt`，运行 `moon test example_test.mbt`。

```mbt check
///|
test "keep the white subject behind the gray edge" {
  let rgba : FixedArray[Byte] = [
    255, 255, 255, 255, 210, 210, 210, 255, 255, 255, 255, 255,
  ]
  let leak = @moonwand.analyze(rgba, 3, 1, 0, [2], 18).unwrap()
  assert_eq(leak.hit_index, 2)
  assert_eq(@moonwand.leak_pixel(rgba, leak.path).unwrap(), 1)
  assert_eq(leak.safe_max, 17)
  let safe = @moonwand.analyze(rgba, 3, 1, 0, [2], leak.safe_max).unwrap()
  let matte = @moonwand.removal_matte(rgba, safe.mask).unwrap()
  assert_eq(matte[0].to_int(), 255)
  assert_eq(matte[4].to_int(), 0)
  assert_eq(matte[8].to_int(), 0)
  let cutout = @moonwand.composite(rgba, safe.mask, false).unwrap()
  assert_eq(cutout[3].to_int(), 0)
  assert_eq(cutout[11].to_int(), 255)
}
```

## 读懂结果

- 起点和保护点按行编号，从 0 开始。坐标 `(x, y)` 的编号是 `y * width + x`。示例使用固定输入，处理外部数据时请检查返回的 `Result`。
- `mask` 的每个字节代表一个像素。255 表示去除，0 表示保留。`removal_matte` 输出不透明的灰度 RGBA 图，`composite` 可以导出带透明通道的抠图。
- `safe_max` 是建议值，需要重新调用 `analyze` 才会改变选区。值为 −1 表示容差降到 0 仍会误选，100 表示未设置保护点或所有保护点都不可达。
- 扩张和羽化也可能影响保护点。用 `finish_mask` 处理边缘后，请检查 `protection.affected` 和 `protection.safe_offset`。

[开发指南与算法原理](https://github.com/YunoSeng/MoonWand/blob/main/docs/moonbit.md) · [ComfyUI 示例](https://github.com/YunoSeng/MoonWand/tree/main/docs/comfyui) · [MIT 许可证](https://github.com/YunoSeng/MoonWand/blob/main/LICENSE)
