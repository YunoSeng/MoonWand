///|
test "islands count diagonal connections without wrapping between rows" {
  // Row 0 ends in an isolated speck. The pixel at the start of row 1
  // is instead connected diagonally to the second pixel of row 2.
  let rgba : FixedArray[Byte] = FixedArray::make(48, 255)
  let mask : FixedArray[Byte] = [9, 9, 9, 0, 0, 9, 9, 9, 9, 0, 9, 9]
  let out = @moonwand.remove_specks(rgba, mask, 4, 3, [], 1).unwrap()
  assert_eq(out.components, 1)
  assert_eq(out.pixels, 1)
  assert_eq(out.mask[3].to_int(), 255)
  assert_eq(out.mask[4].to_int(), 0)
  assert_eq(out.mask[9].to_int(), 0)
  assert_eq(out.mask[0].to_int(), 9)
  assert_eq(mask[3].to_int(), 0)
}

///|
test "largest component tie favors first, protected islands survive independently" {
  let rgba : FixedArray[Byte] = FixedArray::make(44, 255)
  let mask : FixedArray[Byte] = [0, 0, 255, 0, 0, 255, 0, 0, 255, 0, 255]
  let out = @moonwand.remove_specks(rgba, mask, 11, 1, [7, 7, 2], 2).unwrap()
  assert_eq(out.components, 2)
  assert_eq(out.pixels, 3)
  let expected : FixedArray[Byte] = [
    0, 0, 255, 255, 255, 255, 0, 0, 255, 255, 255,
  ]
  for i in 0..<11 {
    assert_eq(out.mask[i].to_int(), expected[i].to_int())
  }
  let again = @moonwand.remove_specks(rgba, out.mask, 11, 1, [7], 2).unwrap()
  assert_eq(again.components, 0)
  assert_eq(again.pixels, 0)
  for i in 0..<11 {
    assert_eq(again.mask[i].to_int(), expected[i].to_int())
  }
}

///|
test "transparent pixels separate foreground and partial alpha counts as one" {
  let rgba : FixedArray[Byte] = FixedArray::make(24, 255)
  rgba[3] = 1
  rgba[7] = 0
  rgba[15] = 0
  let mask : FixedArray[Byte] = FixedArray::make(6, 0)
  let out = @moonwand.remove_specks(rgba, mask, 1, 6, [1, 3], 99).unwrap()
  assert_eq(out.components, 2)
  assert_eq(out.pixels, 2)
  let expected : FixedArray[Byte] = [255, 0, 255, 0, 0, 0]
  for i in 0..<6 {
    assert_eq(out.mask[i].to_int(), expected[i].to_int())
  }
}

///|
test "a single object, no visible foreground, and disabled cleanup return copies" {
  let rgba : FixedArray[Byte] = FixedArray::make(12, 255)
  let a : FixedArray[Byte] = [0, 0, 0]
  let b : FixedArray[Byte] = [2, 255, 3]
  for mask in [a, b] {
    let out = @moonwand.remove_specks(rgba, mask, 3, 1, [], 3).unwrap()
    assert_eq(out.pixels, 0)
    assert_eq(out.components, 0)
    for i in 0..<3 {
      assert_eq(out.mask[i].to_int(), mask[i].to_int())
    }
    out.mask[0] = 99
    assert_true(mask[0] != 99)
  }
  let mask : FixedArray[Byte] = [0, 255, 0]
  let noop = @moonwand.remove_specks(rgba, mask, 3, 1, [], 0).unwrap()
  assert_eq(noop.pixels, 0)
  assert_eq(noop.mask[2].to_int(), 0)
  noop.mask[2] = 7
  assert_eq(mask[2].to_int(), 0)
}

///|
test "a long narrow island does not depend on the call stack" {
  let n = 65536
  let rgba : FixedArray[Byte] = FixedArray::make(n * 4, 255)
  let mask : FixedArray[Byte] = FixedArray::make(n, 0)
  mask[1] = 255
  let out = @moonwand.remove_specks(rgba, mask, n, 1, [], n).unwrap()
  assert_eq(out.pixels, 1)
  assert_eq(out.components, 1)
  assert_eq(out.mask[0].to_int(), 255)
  assert_eq(out.mask[n - 1].to_int(), 0)
}

///|
test "cleanup rejects bad sizes, thresholds and invalid guards before traversal" {
  let rgba : FixedArray[Byte] = [0, 0, 0, 255]
  let mask : FixedArray[Byte] = [0]
  assert_true(
    @moonwand.remove_specks(rgba, mask, 1, 0, [], 1) is Err(InvalidImage),
  )
  assert_true(
    @moonwand.remove_specks(rgba, mask, 65536, 65536, [], 1)
    is Err(InvalidImage),
  )
  assert_true(
    @moonwand.remove_specks([], mask, 1, 1, [], 1) is Err(InvalidImage),
  )
  assert_true(
    @moonwand.remove_specks(rgba, [], 1, 1, [], 1) is Err(InvalidImage),
  )
  assert_true(
    @moonwand.remove_specks(rgba, mask, 1, 1, [], -1) is Err(InvalidImage),
  )
  for p in [-1, 1] {
    assert_true(
      @moonwand.remove_specks(rgba, mask, 1, 1, [p], 0)
      is Err(InvalidProtection),
    )
  }
}

///|
// An independent 3×3 graph oracle. Transitive closure gives the membership
// of each component without depending on the production traversal or labels.
test "cleanup matches graph reachability on all 512 binary masks" {
  let rgba : FixedArray[Byte] = FixedArray::make(36, 255)
  for bits in 0..<512 {
    let mask : FixedArray[Byte] = FixedArray::make(9, 0)
    let mut value = bits
    for i in 0..<9 {
      mask[i] = (value % 2).to_byte()
      value = value / 2
    }
    let graph = FixedArray::make(81, false)
    for i in 0..<9 {
      for j in 0..<9 {
        let dx = i % 3 - j % 3
        let dy = i / 3 - j / 3
        graph[i * 9 + j] = mask[i] == 0 &&
          mask[j] == 0 &&
          dx * dx + dy * dy <= 2
      }
    }
    for k in 0..<9 {
      for i in 0..<9 {
        if graph[i * 9 + k] {
          for j in 0..<9 {
            if graph[k * 9 + j] {
              graph[i * 9 + j] = true
            }
          }
        }
      }
    }
    let areas = FixedArray::make(9, 0)
    let mut largest = 0
    for i in 0..<9 {
      for j in 0..<9 {
        if graph[i * 9 + j] {
          areas[i] = areas[i] + 1
        }
      }
      if areas[i] > areas[largest] {
        largest = i
      }
    }
    let guard_index = bits % 9
    for threshold in [1, 2, 9] {
      let result = @moonwand.remove_specks(
        rgba,
        mask,
        3,
        3,
        [guard_index],
        threshold,
      ).unwrap()
      let mut pixels = 0
      let mut islands = 0
      for i in 0..<9 {
        if mask[i] == 0 &&
          areas[i] <= threshold &&
          !graph[i * 9 + largest] &&
          !graph[i * 9 + guard_index] {
          pixels += 1
          let mut first = true
          for j in 0..<i {
            if graph[i * 9 + j] {
              first = false
            }
          }
          if first {
            islands += 1
          }
          assert_eq(result.mask[i].to_int(), 255)
        } else {
          assert_eq(result.mask[i].to_int(), mask[i].to_int())
        }
      }
      assert_eq(result.pixels, pixels)
      assert_eq(result.components, islands)
    }
  }
}
