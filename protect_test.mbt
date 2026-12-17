///|
test "expansion stops one pixel before the nearest of two guards" {
  let raw : FixedArray[Byte] = [255, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  let result = @moonwand.protect_edges(raw, 10, 1, [7, 3], 7, 0).unwrap()
  assert_eq(result.affected, 2)
  assert_eq(result.first_index, 7)
  assert_eq(result.safe_offset, Some(2))
  assert_eq(raw[1].to_int(), 0)
}

///|
test "feather can require a small shrink even at zero initial offset" {
  let raw : FixedArray[Byte] = [255, 255, 255, 0, 0, 0]
  let hint = @moonwand.protect_edges(raw, 6, 1, [3], 0, 1).unwrap()
  assert_eq(hint.safe_offset, Some(-1))
  let restricted = @moonwand.protect_edges(raw, 6, 1, [3], 0, 1, max_shrink=0).unwrap()
  assert_eq(restricted.safe_offset, None)
}

///|
test "impossible protection and a safe request are distinct" {
  let solid : FixedArray[Byte] = [255, 255, 255, 255]
  let a = @moonwand.protect_edges(solid, 2, 2, [1], 2, 4).unwrap()
  assert_eq(a.affected, 1)
  assert_eq(a.safe_offset, None)
  let b = @moonwand.protect_edges(solid, 2, 2, [], 2, 4).unwrap()
  assert_eq(b.first_index, -1)
  assert_eq(b.safe_offset, Some(2))
  let empty : FixedArray[Byte] = [0, 0, 0, 0]
  let c = @moonwand.protect_edges(empty, 2, 2, [0, 3], -4, 64).unwrap()
  assert_eq(c.safe_offset, Some(-4))
  assert_eq(c.affected, 0)
}

///|
test "local guard windows agree with exhaustive full-frame trials" {
  let w = 41
  let h = 23
  let field : FixedArray[Byte] = FixedArray::make(w * h, 0)
  for y in 0..<h {
    for x in 0..<w {
      if x < 4 + y % 7 || (x > 21 && y > 15) {
        field[y * w + x] = 255
      }
    }
  }
  let groups : Array[FixedArray[Int32]] = [
    [0],
    [40],
    [10],
    [w * 17 + 22, w * 14 + 19],
    [h * w - 1],
    [8 * w + 13, w * 18 + 20],
  ]
  for points in groups {
    for feather in [0, 1, 3, 6] {
      for requested in [-2, 0, 4, 6] {
        let actual = @moonwand.protect_edges(
          field,
          w,
          h,
          points,
          requested,
          feather,
          max_shrink=5,
        ).unwrap()
        let mut expected = None
        let mut count = 0
        for k in 0..<(requested + 6) {
          let shift = k - 5
          let mask = @moonwand.refine(field, w, h, shift, feather).unwrap()
          count = 0
          for i in points {
            if mask[i] != 0 {
              count += 1
            }
          }
          if count == 0 {
            expected = Some(shift)
          }
        }
        assert_eq(actual.safe_offset, expected)
        assert_eq(actual.affected, count)
      }
    }
  }
}

///|
test "guard validation covers both boundaries and the allowed range" {
  let raw : FixedArray[Byte] = [255, 0]
  assert_true(
    @moonwand.protect_edges(raw, 2, 1, [-1], 0, 1) is Err(InvalidProtection),
  )
  assert_true(
    @moonwand.protect_edges(raw, 2, 1, [2], 0, 1) is Err(InvalidProtection),
  )
  assert_true(
    @moonwand.protect_edges(raw, 2, 1, [0], -3, 0, max_shrink=2)
    is Err(InvalidImage),
  )
  assert_true(
    @moonwand.protect_edges(raw, 2, 1, [0], 0, 65) is Err(InvalidImage),
  )
}
