///|
/// A new removal mask and counts of the newly removed islands and pixels.
/// Original mask bytes are preserved outside the islands. New removals use 255.
pub struct Cleanup {
  mask : FixedArray[Byte]
  components : Int32
  pixels : Int32
}

///|
/// Add isolated foreground islands of area at most max_area to a removal mask.
/// Foreground means source alpha > 0 and mask == 0. Diagonals are connected.
/// The largest island always survives. Ties favor the first pixel in row-major
/// order. A protected foreground pixel preserves its whole island, even if it
/// is very small. Points on transparent or already removed pixels do nothing.
///
/// max_area counts pixels. Zero returns a copy. Thresholds above the image
/// area have the same effect as the image area. Invalid dimensions, lengths
/// or negative thresholds return InvalidImage. Out-of-bounds protection
/// indices return InvalidProtection. The inputs are never modified.
pub fn remove_specks(
  rgba : FixedArray[Byte],
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  protect : FixedArray[Int32],
  max_area : Int32,
) -> Result[Cleanup, WandError] {
  if width <= 0 ||
    height <= 0 ||
    width > 536870911 / height ||
    rgba.length() != width * height * 4 ||
    mask.length() != width * height ||
    max_area < 0 {
    return Err(InvalidImage)
  }
  let n = mask.length()
  for p in protect {
    if p < 0 || p >= n {
      return Err(InvalidProtection)
    }
  }
  let out : FixedArray[Byte] = FixedArray::make(n, 0)
  if max_area == 0 {
    for i in 0..<n {
      out[i] = mask[i]
    }
    return Ok({ mask: out, components: 0, pixels: 0, })
  }
  // The output doubles as working storage. Each pass recolors an island:
  // 0/1 unvisited (plain/guarded), 2 background or kept, 3 under consideration,
  // 4 marked for removal. Only the active traversal uses larger values.
  for i in 0..<n {
    if mask[i] != 0 || rgba[4 * i + 3] == 0 {
      out[i] = 2
    }
  }
  for p in protect {
    if out[p] == 0 {
      out[p] = 1
    }
  }
  let mut largest = 0
  let mut anchor = 0
  let mut components = 0
  let mut pixels = 0
  for seed in 0..<n {
    if out[seed] <= 1 {
      let (area, guarded) = visit_island(out, width, seed, 0, 1, 3)
      if area > largest {
        largest = area
        anchor = seed
      }
      let remove = area <= max_area && !guarded
      if remove {
        components += 1
        pixels += area
      }
      let destination : Byte = if remove { 4 } else { 2 }
      ignore(visit_island(out, width, seed, 3, 3, destination))
    }
  }
  // The winner is known only after visiting the final island. Restore it
  // once if it qualified for removal. Distinct islands cannot be eight-neighbors.
  if largest > 0 && out[anchor] == 4 {
    ignore(visit_island(out, width, anchor, 4, 4, 2))
    components -= 1
    pixels -= largest
  }
  for i in 0..<n {
    out[i] = if out[i] == 4 { 255 } else { mask[i] }
  }
  Ok({ mask: out, components, pixels, })
}

///|
// Iterative depth-first traversal with back-pointers in the output bytes.
// On descent, encode the direction from parent to child as 8 + a 3×3 cell
// number. The center cell (12) marks the root. Each step descends a new edge
// or finishes a pixel, and checks at most eight neighbors. No stack or queue
// proportional to image size is needed, even for a single long contour.
fn visit_island(
  state : FixedArray[Byte],
  width : Int32,
  seed : Int32,
  low : Byte,
  high : Byte,
  destination : Byte,
) -> (Int32, Bool) {
  let mut guarded = state[seed] == 1
  let mut area = 1
  let mut i = seed
  state[i] = 12
  while true {
    let x = i % width
    let mut descended = false
    for cell in 0..<9 {
      if cell == 4 {
        continue
      }
      let dx = cell % 3 - 1
      let dy = cell / 3 - 1
      let j = i + dy * width + dx
      if x + dx >= 0 && x + dx < width && j >= 0 && j < state.length() {
        let value = state[j]
        if value >= low && value <= high {
          if value == 1 {
            guarded = true
          }
          area += 1
          state[j] = (8 + cell).to_byte()
          i = j
          descended = true
          break
        }
      }
    }
    if !descended {
      let cell = state[i].to_int() - 8
      state[i] = destination
      if cell == 4 {
        break
      }
      i = i - (cell / 3 - 1) * width - (cell % 3 - 1)
    }
  }
  (area, guarded)
}
