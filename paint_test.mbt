///|
test "a round brush clips at the image corner without spilling to the next row" {
  let m : FixedArray[Byte] = FixedArray::make(12, 0)
  @moonwand.stroke(m, 4, 3, 3.5, 0.5, 3.5, 0.5, 3, true).unwrap()
  let expected : FixedArray[Byte] = [0, 0, 255, 255, 0, 0, 255, 255, 0, 0, 0, 0]
  for i in 0..<m.length() {
    assert_eq(m[i].to_int(), expected[i].to_int())
  }
  @moonwand.stroke(m, 4, 3, 3.5, -1.0, 3.5, 8.0, 1, false).unwrap()
  assert_eq(m[2].to_int(), 255)
  assert_eq(m[3].to_int(), 0)
  assert_eq(m[6].to_int(), 255)
  assert_eq(m[7].to_int(), 0)
}

///|
test "a fast diagonal stroke is connected and independent of direction" {
  let forward : FixedArray[Byte] = FixedArray::make(256, 0)
  let reverse : FixedArray[Byte] = FixedArray::make(256, 0)
  @moonwand.stroke(forward, 16, 16, 0.5, 15.5, 15.5, 0.5, 1, true).unwrap()
  @moonwand.stroke(reverse, 16, 16, 15.5, 0.5, 0.5, 15.5, 1, true).unwrap()
  for i in 0..<256 {
    assert_eq(forward[i].to_int(), reverse[i].to_int())
    let on_line = i / 16 + i % 16 == 15
    assert_eq(forward[i].to_int(), if on_line { 255 } else { 0 })
  }
}

///|
test "one pixel click and a horizontal stroke crossing both image edges" {
  let m : FixedArray[Byte] = FixedArray::make(15, 0)
  @moonwand.stroke(m, 5, 3, 1.0, 0.0, 1.0, 0.0, 1, true).unwrap()
  assert_eq(m[1].to_int(), 255)
  @moonwand.stroke(m, 5, 3, 8.5, 1.5, -2.0, 1.5, 1, true).unwrap()
  for i in 0..<15 {
    let painted = i == 1 || (i >= 5 && i < 10)
    assert_eq(m[i].to_int(), if painted { 255 } else { 0 })
  }
}

///|
test "splitting a drag at a collinear sample preserves a broad brush" {
  let whole : FixedArray[Byte] = FixedArray::make(16 * 9, 0)
  let split : FixedArray[Byte] = FixedArray::make(16 * 9, 0)
  @moonwand.stroke(whole, 16, 9, 1.5, 1.5, 13.5, 7.5, 4, true).unwrap()
  @moonwand.stroke(split, 16, 9, 1.5, 1.5, 7.5, 4.5, 4, true).unwrap()
  @moonwand.stroke(split, 16, 9, 7.5, 4.5, 13.5, 7.5, 4, true).unwrap()
  for i in 0..<whole.length() {
    assert_eq(whole[i].to_int(), split[i].to_int())
  }
}

///|
test "invalid strokes make no changes" {
  let m : FixedArray[Byte] = [30]
  for d in [0, -1, 161] {
    assert_true(
      @moonwand.stroke(m, 1, 1, 0.5, 0.5, 0.5, 0.5, d, true)
      is Err(InvalidImage),
    )
  }
  assert_true(
    @moonwand.stroke(m, 0, 1, 0.5, 0.5, 0.5, 0.5, 1, true) is Err(InvalidImage),
  )
  assert_true(
    @moonwand.stroke(m, 65536, 65536, 0.5, 0.5, 0.5, 0.5, 1, true)
    is Err(InvalidImage),
  )
  assert_eq(m[0].to_int(), 30)
}

///|
test "transparent export preserves RGB, rounds alpha and does not mutate inputs" {
  let pixels : FixedArray[Byte] = [
    1, 2, 3, 255, 4, 5, 6, 128, 7, 8, 9, 0, 10, 11, 12, 64,
  ]
  let mask : FixedArray[Byte] = [255, 128, 201, 0]
  let out = @moonwand.composite(pixels, mask, false).unwrap()
  let expected : FixedArray[Byte] = [0, 64, 0, 64]
  for i in 0..<4 {
    assert_eq(out[4 * i + 3].to_int(), expected[i].to_int())
    for j in 0..<3 {
      assert_eq(out[4 * i + j].to_int(), pixels[4 * i + j].to_int())
    }
  }
  assert_eq(pixels[3].to_int(), 255)
  assert_eq(pixels[7].to_int(), 128)
  assert_eq(mask[1].to_int(), 128)
}

///|
test "preview tints only visible pixels, proportionally to soft mask strength" {
  let pixels : FixedArray[Byte] = [
    0, 0, 0, 255, 0, 0, 0, 100, 1, 2, 3, 0, 255, 255, 255, 255,
  ]
  let preview = @moonwand.composite(pixels, [255, 128, 255, 255], true).unwrap()
  let expected : FixedArray[Byte] = [
    55, 39, 95, 255, 28, 20, 48, 100, 1, 2, 3, 0, 213, 197, 253, 255,
  ]
  for i in 0..<pixels.length() {
    assert_eq(preview[i].to_int(), expected[i].to_int())
  }
}

///|
test "coverage counts only visible pixels and retains fractional strengths" {
  let pixels : FixedArray[Byte] = [1, 1, 1, 255, 0, 0, 0, 1, 2, 2, 2, 0]
  assert_eq(@moonwand.coverage(pixels, [0, 255, 255]).unwrap(), 500)
  assert_eq(@moonwand.coverage(pixels, [128, 128, 0]).unwrap(), 502)
  assert_eq(@moonwand.coverage([1, 2, 3, 0], [255]).unwrap(), 0)
  assert_eq(@moonwand.coverage([], []).unwrap(), 0)
  assert_true(@moonwand.coverage(pixels, [0]) is Err(DifferentSizes))
  assert_true(@moonwand.composite([0, 1, 0], [], true) is Err(DifferentSizes))
}
