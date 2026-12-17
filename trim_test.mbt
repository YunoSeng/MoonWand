///|
test "trim uses strict alpha bounds and preserves hidden colors and partial alpha" {
  let data : FixedArray[Byte] = FixedArray::make(5 * 3 * 4, 0)
  data[3] = 20
  data[(1 * 5 + 3) * 4 + 3] = 21
  data[(2 * 5 + 1) * 4 + 3] = 255
  data[(2 * 5 + 2) * 4] = 93
  data[(2 * 5 + 3) * 4 + 3] = 12
  let crop = @moonwand.trim_rgba(data, 5, 3, 20, 0).unwrap()
  assert_eq(crop.x, 1)
  assert_eq(crop.y, 1)
  assert_eq(crop.width, 3)
  assert_eq(crop.height, 2)
  assert_eq(crop.rgba.length(), 24)
  for row in 0..<2 {
    for i in 0..<12 {
      assert_eq(
        crop.rgba[row * 12 + i].to_int(),
        data[((row + 1) * 5 + 1) * 4 + i].to_int(),
      )
    }
  }
  crop.rgba[11] = 0
  assert_eq(data[(1 * 5 + 3) * 4 + 3].to_int(), 21)
}

///|
test "trim clips padding independently at the bottom and left edges" {
  let data : FixedArray[Byte] = FixedArray::make(6 * 4 * 4, 0)
  data[3 * 6 * 4 + 3] = 1
  let crop = @moonwand.trim_rgba(data, 6, 4, 0, 2).unwrap()
  assert_eq(crop.x, 0)
  assert_eq(crop.y, 1)
  assert_eq(crop.width, 3)
  assert_eq(crop.height, 3)
  assert_eq(crop.rgba[27].to_int(), 1)
  let entire = @moonwand.trim_rgba(data, 6, 4, 0, 2147483647).unwrap()
  assert_eq(entire.width, 6)
  assert_eq(entire.height, 4)
  entire.rgba[3] = 23
  assert_eq(data[3].to_int(), 0)
}

///|
test "empty alpha bounds stay empty even with padding" {
  let data : FixedArray[Byte] = [7, 8, 9, 0]
  let empty = @moonwand.trim_rgba(data, 1, 1, 0, 9).unwrap()
  assert_eq(empty.x, 0)
  assert_eq(empty.y, 0)
  assert_eq(empty.width, 0)
  assert_eq(empty.height, 0)
  assert_eq(empty.rgba.length(), 0)
  data[3] = 255
  assert_eq(@moonwand.trim_rgba(data, 1, 1, 255, 0).unwrap().width, 0)
  assert_eq(@moonwand.trim_rgba(data, 1, 1, 254, 0).unwrap().width, 1)
}

///|
test "trim rejects invalid sizes, overflow, thresholds and margins" {
  let data : FixedArray[Byte] = [1, 2, 3, 255]
  assert_true(@moonwand.trim_rgba(data, 1, 0, 0, 0) is Err(InvalidImage))
  assert_true(@moonwand.trim_rgba(data, 2, 1, 0, 0) is Err(InvalidImage))
  assert_true(
    @moonwand.trim_rgba(data, 1073741825, 1, 0, 0) is Err(InvalidImage),
  )
  assert_true(@moonwand.trim_rgba(data, 1, 1, -1, 0) is Err(InvalidImage))
  assert_true(@moonwand.trim_rgba(data, 1, 1, 256, 0) is Err(InvalidImage))
  assert_true(@moonwand.trim_rgba(data, 1, 1, 0, -1) is Err(InvalidImage))
}
