///|
/// Safety information for the final mask, including any previous selection.
/// A safe point has zero removal strength even if the source is translucent.
/// If a safe offset exists, the correction never expands beyond the request.
pub struct EdgeAdvice {
  affected : Int32
  first_index : Int32
  safe_offset : Int32?
}

///|
/// Estimate the smallest change of offset needed to keep every protected
/// point intact, holding the feather radius fixed. None means that even
/// shrinking by max_shrink is insufficient. The default search is -64..offset.
///
/// Unlike analyze, this operates after merging or subtracting selections.
/// It also works on imported binary masks with no associated color image.
pub fn protect_edges(
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  points : FixedArray[Int32],
  offset : Int32,
  feather : Int32,
  max_shrink~ : Int32 = 64,
) -> Result[EdgeAdvice, WandError] {
  if width <= 0 ||
    height <= 0 ||
    width > 536870911 / height ||
    mask.length() != width * height ||
    max_shrink < 0 ||
    max_shrink > 64 ||
    offset < -max_shrink ||
    offset > 64 ||
    feather < 0 ||
    feather > 64 {
    return Err(InvalidImage)
  }
  for p in points {
    if p < 0 || p >= mask.length() {
      return Err(InvalidProtection)
    }
  }
  let mut affected = 0
  let mut first = -1
  let mut best = offset
  let margin = feather + (if offset > max_shrink { offset } else { max_shrink })
  // For a protected pixel, the blur only reads its feather window. Each
  // position in that window depends on a disk of at most max(|offset|).
  // Clipping the combined halo to the real image preserves edge rounding.
  for p in points {
    let x = p % width
    let y = p / width
    let left = if x < margin { 0 } else { x - margin }
    let top = if y < margin { 0 } else { y - margin }
    let right = if x + margin + 1 > width { width } else { x + margin + 1 }
    let bottom = if y + margin + 1 > height { height } else { y + margin + 1 }
    let w = right - left
    let h = bottom - top
    let center = (y - top) * w + x - left
    let window_mask : FixedArray[Byte] = FixedArray::make(w * h, 0)
    for row in 0..<h {
      let from = (row + top) * width + left
      for col in 0..<w {
        window_mask[row * w + col] = mask[from + col]
      }
    }
    fn untouched(amount : Int32) -> Bool {
      // The dimensions and radii are bounded by the validated input.
      match refine(window_mask, w, h, amount, feather) {
        Ok(result) => result[center] == 0
        Err(_) => false
      }
    }
    if untouched(offset) {
      continue
    }
    affected += 1
    if first == -1 {
      first = p
    }
    if best < -max_shrink || (best < offset && untouched(best)) {
      continue
    }
    // Disk inclusion and positive kernel weights make removal strength
    // monotone in the offset. Keep an exclusive, known unsafe upper endpoint.
    let mut lo = -max_shrink - 1
    let mut hi = best
    while hi - lo > 1 {
      let mid = lo + (hi - lo) / 2
      if untouched(mid) {
        lo = mid
      } else {
        hi = mid
      }
    }
    best = lo
  }
  let safe_offset = if best < -max_shrink { None } else { Some(best) }
  Ok({ affected, first_index: first, safe_offset, })
}
