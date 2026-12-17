///|
fn gray(values : FixedArray[Byte]) -> FixedArray[Byte] {
  let rgba : FixedArray[Byte] = FixedArray::make(values.length() * 4, 255)
  for i in 0..<values.length() {
    for channel in 0..<3 {
      rgba[4 * i + channel] = values[i]
    }
  }
  rgba
}

///|
test "the weakest bridge wins even when the shorter route also leaks" {
  // Reaching the third pixel directly requires tolerance 80. The longer
  // second-row path reaches it at 20 and must set the safe limit instead.
  let rgba = gray([0, 204, 0, 51, 51, 51])
  let below = @moonwand.analyze(rgba, 3, 2, 0, [2], 19).unwrap()
  assert_eq(below.safe_max, 19)
  assert_eq(below.hit_index, -1)
  assert_eq(below.path.length(), 0)
  assert_eq(below.mask[0].to_int(), 255)
  assert_eq(below.mask[2].to_int(), 0)
  let above = @moonwand.analyze(rgba, 3, 2, 0, [2], 80).unwrap()
  assert_eq(above.safe_max, 19)
  assert_eq(above.hit_index, 2)
  let expected : FixedArray[Int32] = [0, 3, 4, 5, 2]
  assert_eq(above.path.length(), expected.length())
  for i in 0..<expected.length() {
    assert_eq(above.path[i], expected[i])
  }
  for value in above.mask {
    assert_eq(value.to_int(), 255)
  }
}

///|
test "a 45-level difference leaks at tolerance 18, not 17" {
  let rgba = gray([255, 210, 255])
  for i in 0..<101 {
    let s = @moonwand.analyze(rgba, 3, 1, 0, [2], i).unwrap()
    assert_eq(s.safe_max, 17)
    assert_eq(s.hit_index, if i < 18 { -1 } else { 2 })
    assert_eq(s.mask[2].to_int(), if i < 18 { 0 } else { 255 })
  }
}

///|
test "multiple protection points use the earliest leak, duplicates included" {
  let rgba = gray([0, 255, 0, 102, 0])
  let s = @moonwand.analyze(rgba, 5, 1, 2, [0, 4, 4], 40).unwrap()
  assert_eq(s.safe_max, 39)
  assert_eq(s.hit_index, 4)
  assert_eq(s.path[0], 2)
  assert_eq(s.path[2], 4)
  assert_eq(s.mask[0].to_int(), 0)
  assert_eq(s.mask[4].to_int(), 255)
}

///|
test "transparent barriers and diagonal isolation forbid a shortcut" {
  let rgba = gray([0, 0, 0, 0])
  rgba[3] = 0
  rgba[15] = 0
  for seed in [0, 1] {
    let s = @moonwand.analyze(rgba, 2, 2, seed, [2], 100).unwrap()
    assert_eq(s.safe_max, 100)
    assert_eq(s.hit_index, -1)
    assert_eq(s.mask[1].to_int(), if seed == 0 { 0 } else { 255 })
    assert_eq(s.mask[2].to_int(), 0)
  }
}

///|
test "a fully transparent guard cannot be selected" {
  let rgba = gray([255, 255])
  rgba[7] = 0
  let s = @moonwand.analyze(rgba, 1, 2, 0, [1], 100).unwrap()
  assert_eq(s.safe_max, 100)
  assert_eq(s.mask[1].to_int(), 0)
}

///|
test "same-color leaks, guard at seed, and empty protection" {
  let rgba = gray([0, 0])
  let s = @moonwand.analyze(rgba, 1, 2, 0, [1], 0).unwrap()
  assert_eq(s.safe_max, -1)
  assert_eq(s.path.length(), 2)
  let same = @moonwand.analyze(rgba, 1, 2, 1, [1], 0).unwrap()
  assert_eq(same.safe_max, -1)
  assert_eq(same.path.length(), 1)
  assert_eq(same.hit_index, 1)
  let no_guard = @moonwand.analyze(rgba, 1, 2, 1, [], 0).unwrap()
  assert_eq(no_guard.safe_max, 100)
  assert_eq(no_guard.hit_index, -1)
  assert_eq(no_guard.mask[0].to_int(), 255)
}

///|
test "tolerance measures RGB against the seed, alpha only gates visibility" {
  let rgba : FixedArray[Byte] = [0, 0, 0, 255, 255, 0, 0, 1, 255, 255, 0, 255]
  let result = @moonwand.analyze(rgba, 3, 1, 0, [1], 58).unwrap()
  assert_eq(result.safe_max, 57)
  assert_eq(result.mask[1].to_int(), 255)
  assert_eq(result.mask[2].to_int(), 0)
}

///|
test "reject malformed image, coordinates and tolerance" {
  let rgba = gray([0])
  assert_true(@moonwand.analyze(rgba, 0, 1, 0, [], 1) is Err(InvalidImage))
  assert_true(@moonwand.analyze(rgba, 2, 1, 0, [], 1) is Err(InvalidImage))
  assert_true(
    @moonwand.analyze(rgba, 65536, 65536, 0, [], 1) is Err(InvalidImage),
  )
  assert_true(@moonwand.analyze(rgba, 1, 1, -1, [], 1) is Err(InvalidSeed))
  assert_true(
    @moonwand.analyze(rgba, 1, 1, 0, [1], 0) is Err(InvalidProtection),
  )
  assert_true(
    @moonwand.analyze(rgba, 1, 1, 0, [], 101) is Err(InvalidTolerance),
  )
}

///|
test "mask operations normalize coverage, leave inputs untouched and check sizes" {
  let a : FixedArray[Byte] = [0, 1, 255, 0]
  let b : FixedArray[Byte] = [2, 0, 3, 0]
  let expected : Array[FixedArray[Byte]] = [
    [255, 0, 255, 0],
    [255, 255, 255, 0],
    [0, 255, 0, 0],
    [255, 0, 0, 255],
  ]
  let ops : Array[@moonwand.MaskOp] = [Replace, Union, Subtract, Invert]
  for i in 0..<ops.length() {
    let output = @moonwand.combine(a, b, ops[i]).unwrap()
    for j in 0..<4 {
      assert_eq(output[j].to_int(), expected[i][j].to_int())
    }
  }
  assert_eq(a[1].to_int(), 1)
  assert_eq(b[2].to_int(), 3)
  assert_true(@moonwand.combine(a, [], Union) is Err(DifferentSizes))
}
