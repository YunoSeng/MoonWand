///|
test "locate the pale edge only when the guard is reached" {
  let rgba = gray([255, 210, 255])
  let below = @moonwand.analyze(rgba, 3, 1, 0, [2], 17).unwrap()
  let above = @moonwand.analyze(rgba, 3, 1, 0, [2], 18).unwrap()
  assert_eq(@moonwand.leak_pixel(rgba, below.path).unwrap(), -1)
  assert_eq(@moonwand.leak_pixel(rgba, above.path).unwrap(), 1)
}

///|
test "the first equally weak point on the longer route wins" {
  let rgba = gray([0, 204, 0, 51, 51, 51])
  let forward = @moonwand.analyze(rgba, 3, 2, 0, [2], 80).unwrap()
  let reverse = @moonwand.analyze(rgba, 3, 2, 2, [0], 80).unwrap()
  assert_eq(@moonwand.leak_pixel(rgba, forward.path).unwrap(), 3)
  assert_eq(@moonwand.leak_pixel(rgba, reverse.path).unwrap(), 5)
}

///|
test "rank exact RGB distances independently of alpha and rounded tolerance" {
  let rgba : FixedArray[Byte] = [0, 0, 0, 255, 4, 0, 0, 1, 0, 3, 3, 255]
  assert_eq(@moonwand.leak_pixel(rgba, [0, 1, 2]).unwrap(), 2)
  let flat = gray([255, 255, 255])
  let same = @moonwand.analyze(flat, 3, 1, 0, [2], 0).unwrap()
  assert_eq(@moonwand.leak_pixel(flat, same.path).unwrap(), -1)
}

///|
test "reject malformed buffers and invalid path pixels" {
  let data : FixedArray[Byte] = [0, 0, 0, 255, 0, 0, 0, 0]
  assert_true(@moonwand.leak_pixel([1, 2, 3], [0]) is Err(InvalidImage))
  assert_true(@moonwand.leak_pixel(data, [-1]) is Err(InvalidImage))
  assert_true(@moonwand.leak_pixel(data, [0, 2]) is Err(InvalidImage))
  assert_true(@moonwand.leak_pixel(data, [0, 1]) is Err(InvalidImage))
  assert_true(@moonwand.leak_pixel(data, [0, 0, 0]) is Err(InvalidImage))
}
