///|
/// A non-destructive preview suitable for composite(..., false) as well
/// as the editor overlay. Counts describe the binary cleanup, before blur.
pub struct FinishedMask {
  mask : FixedArray[Byte]
  removed_components : Int32
  removed_pixels : Int32
  protection : EdgeAdvice
}

///|
/// Apply optional speck removal, a circular offset and feathering in order.
/// A correction should be applied to the original mask with the same
/// max_area, never to the already feathered output. A value of zero
/// disables cleanup. Neither the input image nor the selection is edited.
pub fn finish_mask(
  rgba : FixedArray[Byte],
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  points : FixedArray[Int32],
  offset : Int32,
  feather : Int32,
  max_area~ : Int32 = 0,
  max_shrink~ : Int32 = 64,
) -> Result[FinishedMask, WandError] {
  if width <= 0 ||
    height <= 0 ||
    width > 536870911 / height ||
    rgba.length() != 4 * width * height ||
    mask.length() != width * height ||
    max_area < 0 ||
    max_shrink < 0 ||
    max_shrink > 64 ||
    offset < -max_shrink ||
    offset > 64 ||
    feather < 0 ||
    feather > 64 {
    return Err(InvalidImage)
  }
  let mut check = false
  for p in points {
    if p < 0 || p >= mask.length() {
      return Err(InvalidProtection)
    }
  }
  let (binary, removed_components, removed_pixels) = if max_area > 0 {
    match remove_specks(rgba, mask, width, height, points, max_area) {
      Err(e) => return Err(e)
      Ok(clean) => (clean.mask, clean.components, clean.pixels)
    }
  } else {
    (mask, 0, 0)
  }
  let output = match refine(binary, width, height, offset, feather) {
    Ok(result) => result
    Err(e) => return Err(e)
  }
  // The full frame is available already. Only search for a new offset if
  // at least one guard actually lost opacity.
  for p in points {
    if output[p] != 0 {
      check = true
      break
    }
  }
  let protection : EdgeAdvice = if check {
    match
      protect_edges(binary, width, height, points, offset, feather, max_shrink~) {
      Ok(hint) => hint
      Err(e) => return Err(e)
    }
  } else {
    { affected: 0, first_index: -1, safe_offset: Some(offset), }
  }
  Ok({ mask: output, removed_components, removed_pixels, protection, })
}
