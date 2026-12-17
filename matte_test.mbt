///|
test "removal matte respects visibility without premultiplying gray" {
  let rgba : FixedArray[Byte] = [
    4, 17, 200, 0, 9, 15, 45, 1, 200, 91, 24, 128, 31, 65, 110, 255,
  ]
  let mask : FixedArray[Byte] = [255, 255, 101, 0]
  let out = @moonwand.removal_matte(rgba, mask).unwrap()
  let expected : FixedArray[Byte] = [0, 255, 101, 0]
  assert_eq(out.length(), rgba.length())
  for i in 0..<4 {
    for c in 0..<3 {
      assert_eq(out[i * 4 + c].to_int(), expected[i].to_int())
    }
    assert_eq(out[i * 4 + 3].to_int(), 255)
  }
  out[0] = 77
  out[2] = 22
  assert_eq(rgba[0].to_int(), 4)
  assert_eq(rgba[2].to_int(), 200)
  assert_eq(rgba[3].to_int(), 0)
  assert_eq(mask[0].to_int(), 255)
  assert_eq(mask[2].to_int(), 101)
}

///|
test "an inverted mask excludes invisible background" {
  let mask = @moonwand.combine([0, 0, 255], [], Invert).unwrap()
  let rgba : FixedArray[Byte] = [255, 0, 0, 0, 0, 0, 0, 100, 4, 5, 6, 255]
  let out = @moonwand.removal_matte(rgba, mask).unwrap()
  assert_eq(out[0].to_int(), 0)
  assert_eq(out[4].to_int(), 255)
  assert_eq(out[8].to_int(), 0)
}

///|
test "refined edges preserve partial coverage as matte grays" {
  let input : FixedArray[Byte] = [255, 255, 0, 0, 0]
  let feathered = @moonwand.refine(input, 5, 1, 0, 1).unwrap()
  let rgba : FixedArray[Byte] = FixedArray::make(20, 255)
  let out = @moonwand.removal_matte(rgba, feathered).unwrap()
  let expected : FixedArray[Byte] = [255, 170, 85, 0, 0]
  for i in 0..<5 {
    assert_eq(out[4 * i].to_int(), expected[i].to_int())
    assert_eq(out[4 * i + 3].to_int(), 255)
  }
}

///|
test "all source alphas and strengths agree with exported opacity" {
  let rgba : FixedArray[Byte] = FixedArray::make(256 * 4, 0)
  let mask : FixedArray[Byte] = FixedArray::make(256, 0)
  for i in 0..<256 {
    mask[i] = i.to_byte()
  }
  for alpha in 0..<256 {
    for i in 0..<256 {
      rgba[i * 4 + 3] = alpha.to_byte()
    }
    let matte = @moonwand.removal_matte(rgba, mask).unwrap()
    let exported = @moonwand.composite(rgba, mask, false).unwrap()
    for i in 0..<256 {
      let gray = matte[4 * i].to_int()
      assert_eq(gray, if alpha == 0 { 0 } else { i })
      // Amount removed must be within half an alpha step of alpha*gray/255.
      // Check this without reusing the export implementation's division.
      let removed = alpha - exported[4 * i + 3].to_int()
      let residual = removed * 255 - alpha * gray
      assert_true(residual >= -127 && residual <= 127)
    }
  }
}

///|
test "matte handles empty inputs and rejects malformed pixel buffers" {
  assert_eq(@moonwand.removal_matte([], []).unwrap().length(), 0)
  assert_true(@moonwand.removal_matte([1, 2, 3], []) is Err(DifferentSizes))
  let pixel : FixedArray[Byte] = [1, 2, 3, 4]
  assert_true(@moonwand.removal_matte(pixel, []) is Err(DifferentSizes))
  assert_true(@moonwand.removal_matte(pixel, [0, 0]) is Err(DifferentSizes))
  assert_true(@moonwand.removal_matte([], [0]) is Err(DifferentSizes))
}
