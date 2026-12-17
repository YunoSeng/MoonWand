///|
test "a retained island can still require correction after cleanup" {
  // Keep the five-pixel subject and an isolated protected detail.
  // Discard a stray dot two pixels to the right of that detail.
  let image : FixedArray[Byte] = FixedArray::make(11 * 4, 255)
  let mask : FixedArray[Byte] = [0, 0, 0, 0, 0, 255, 255, 0, 255, 0, 255]
  let preview = @moonwand.finish_mask(image, mask, 11, 1, [7], 0, 1, max_area=2).unwrap()
  assert_eq(preview.removed_components, 1)
  assert_eq(preview.removed_pixels, 1)
  assert_eq(preview.protection.first_index, 7)
  assert_eq(preview.protection.safe_offset, Some(-1))
  assert_eq(preview.mask[7].to_int(), 170)
  assert_eq(preview.mask[9].to_int(), 255)
  let fixed = @moonwand.finish_mask(image, mask, 11, 1, [7], -1, 1, max_area=2).unwrap()
  assert_eq(fixed.mask[7].to_int(), 0)
  assert_eq(fixed.protection.affected, 0)
  assert_eq(fixed.removed_pixels, 1)
  assert_eq(mask[9].to_int(), 0)
}

///|
test "disabling cleanup restores the raw selection for a new render" {
  let image : FixedArray[Byte] = FixedArray::make(16, 255)
  let mask : FixedArray[Byte] = [0, 0, 255, 0]
  let first = @moonwand.finish_mask(image, mask, 4, 1, [], 0, 0, max_area=1).unwrap()
  let second = @moonwand.finish_mask(image, mask, 4, 1, [], 0, 0).unwrap()
  assert_eq(first.mask[3].to_int(), 255)
  assert_eq(second.mask[3].to_int(), 0)
  assert_eq(second.removed_pixels, 0)
  assert_eq(second.protection.safe_offset, Some(0))
  assert_true(
    @moonwand.finish_mask(image, mask, 4, 1, [4], 0, 0)
    is Err(InvalidProtection),
  )
  assert_true(
    @moonwand.finish_mask([], mask, 4, 1, [], 0, 0) is Err(InvalidImage),
  )
}
