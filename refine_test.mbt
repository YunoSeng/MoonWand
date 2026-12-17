///|
test "offset grows a true disk, including the 3-4-5 boundary" {
  let mask : FixedArray[Byte] = FixedArray::make(121, 0)
  mask[60] = 1
  let out = @moonwand.refine(mask, 11, 11, 5, 0).unwrap()
  for i in 0..<121 {
    let dx = i % 11 - 5
    let dy = i / 11 - 5
    let expected = if dx * dx + dy * dy <= 25 { 255 } else { 0 }
    assert_eq(out[i].to_int(), expected)
  }
  assert_eq(mask[60].to_int(), 1)
  assert_eq(mask[59].to_int(), 0)
}

///|
test "erosion ignores off-image neighbors even at a corner" {
  let mask : FixedArray[Byte] = [255, 255, 0, 255, 0, 0]
  let out = @moonwand.refine(mask, 3, 2, -1, 0).unwrap()
  assert_eq(out[0].to_int(), 255)
  for i in 1..<6 {
    assert_eq(out[i].to_int(), 0)
  }
}

///|
test "one-pixel images and all-constant images survive maximum radii" {
  for offset in [-64, 0, 64] {
    let a = @moonwand.refine([5], 1, 1, offset, 64).unwrap()
    let b = @moonwand.refine([0], 1, 1, offset, 64).unwrap()
    assert_eq(a[0].to_int(), 255)
    assert_eq(b[0].to_int(), 0)
    let full = @moonwand.refine([1, 2, 3, 4], 2, 2, offset, 64).unwrap()
    for v in full {
      assert_eq(v.to_int(), 255)
    }
  }
}

///|
test "zero radii normalize nonzero values and return an independent array" {
  let src : FixedArray[Byte] = [0, 7, 255]
  let out = @moonwand.refine(src, 3, 1, 0, 0).unwrap()
  assert_eq(out[1].to_int(), 255)
  out[0] = 11
  assert_eq(src[0].to_int(), 0)
  assert_eq(src[1].to_int(), 7)
}

///|
test "feather clips windows and rounds the horizontal pass first" {
  // One selected center produces [128,85,128] horizontally. Averaging
  // vertically and rounding again gives 43 at the left and right edges.
  let mask : FixedArray[Byte] = [0, 0, 0, 0, 1, 0, 0, 0, 0]
  let out = @moonwand.refine(mask, 3, 3, 0, 1).unwrap()
  let expected : FixedArray[Byte] = [64, 43, 64, 43, 28, 43, 64, 43, 64]
  for i in 0..<9 {
    assert_eq(out[i].to_int(), expected[i].to_int())
  }
  // Reversing the order of the passes would yield 191 instead of 192.
  let asymmetric : FixedArray[Byte] = [255, 255, 255, 255, 0, 255, 255, 0]
  let wide = @moonwand.refine(asymmetric, 2, 4, 0, 64).unwrap()
  assert_eq(wide[0].to_int(), 192)
}

///|
test "feather follows the offset and respects single-row boundaries" {
  let mask : FixedArray[Byte] = [0, 0, 255, 0, 0]
  let expected : FixedArray[Byte] = [128, 170, 255, 170, 128]
  for width in [1, 5] {
    let out = @moonwand.refine(mask, width, 5 / width, 1, 1).unwrap()
    for i in 0..<5 {
      assert_eq(out[i].to_int(), expected[i].to_int())
    }
  }
}

///|
test "feather across a column chunk boundary preserves neighboring rows" {
  let width = 1027
  let mask : FixedArray[Byte] = FixedArray::make(width * 5, 0)
  mask[width * 2 + 1023] = 255
  let out = @moonwand.refine(mask, width, 5, 0, 1).unwrap()
  for y in 0..<5 {
    for x in 0..<width {
      let inside = x >= 1022 && x <= 1024 && y >= 1 && y <= 3
      assert_eq(out[y * width + x].to_int(), if inside { 28 } else { 0 })
    }
  }
}

///|
test "exhaustive small masks agree with a geometric neighborhood scan" {
  for bits in 0..<512 {
    let src : FixedArray[Byte] = FixedArray::make(9, 0)
    let mut packed = bits
    for i in 0..<9 {
      src[i] = (packed % 2).to_byte()
      packed = packed / 2
    }
    for offset in [-2, -1, 1, 2] {
      let out = @moonwand.refine(src, 3, 3, offset, 0).unwrap()
      for i in 0..<9 {
        let mut selected = offset < 0
        for j in 0..<9 {
          let dx = i % 3 - j % 3
          let dy = i / 3 - j / 3
          if dx * dx + dy * dy <= offset * offset {
            if offset > 0 {
              selected = selected || src[j] != 0
            } else {
              selected = selected && src[j] != 0
            }
          }
        }
        assert_eq(out[i].to_int(), if selected { 255 } else { 0 })
      }
    }
  }
}

///|
test "reject invalid radius, empty image, bad length and overflowing dimensions" {
  let mask : FixedArray[Byte] = [0]
  assert_true(@moonwand.refine(mask, 0, 1, 0, 0) is Err(InvalidImage))
  assert_true(@moonwand.refine(mask, 1, 0, 0, 0) is Err(InvalidImage))
  assert_true(@moonwand.refine(mask, 2, 2, 0, 0) is Err(InvalidImage))
  assert_true(@moonwand.refine(mask, 65536, 65536, 0, 0) is Err(InvalidImage))
  assert_true(@moonwand.refine(mask, 1, 1, -65, 0) is Err(InvalidImage))
  assert_true(@moonwand.refine(mask, 1, 1, 65, 0) is Err(InvalidImage))
  assert_true(@moonwand.refine(mask, 1, 1, 0, -1) is Err(InvalidImage))
  assert_true(@moonwand.refine(mask, 1, 1, 0, 65) is Err(InvalidImage))
}
