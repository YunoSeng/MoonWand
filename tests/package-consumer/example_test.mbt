///|
test "consume the published archive and run the three pixel example" {
  let rgba : FixedArray[Byte] = [
    255, 255, 255, 255,
    210, 210, 210, 255,
    255, 255, 255, 255,
  ]
  let leak = @moonwand.analyze(rgba, 3, 1, 0, [2], 18).unwrap()
  assert_eq(leak.safe_max, 17)
  assert_eq(leak.hit_index, 2)
  assert_eq(@moonwand.leak_pixel(rgba, leak.path).unwrap(), 1)
  let safe = @moonwand.analyze(rgba, 3, 1, 0, [2], leak.safe_max).unwrap()
  let matte = @moonwand.removal_matte(rgba, safe.mask).unwrap()
  assert_eq(matte[0].to_int(), 255)
  assert_eq(matte[4].to_int(), 0)
  assert_eq(matte[8].to_int(), 0)
  let cutout = @moonwand.composite(rgba, safe.mask, false).unwrap()
  assert_eq(cutout[3].to_int(), 0)
  assert_eq(cutout[11].to_int(), 255)
}
