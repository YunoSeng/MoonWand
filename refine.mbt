///|
/// Return an independent removal-strength mask in row-major order.
/// Any nonzero input byte belongs to the binary removal selection. A positive
/// offset grows it by a Euclidean disk and a negative offset shrinks it.
/// Coordinates outside the image are ignored in both operations.
///
/// Feathering follows the offset. Each pass averages a clipped window and
/// rounds to the nearest byte (half up), horizontally first, then vertically.
/// 0 keeps the original alpha, 255 removes it. Start from the binary selection
/// for each adjustment so repeated slider changes do not accumulate blur.
///
/// InvalidImage covers invalid dimensions, length mismatch, offsets outside
/// -64..64 and feather radii outside 0..64. Dimensions follow analyze's limit.
pub fn refine(
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  offset : Int32,
  feather : Int32,
) -> Result[FixedArray[Byte], WandError] {
  if width <= 0 ||
    height <= 0 ||
    width > 536870911 / height ||
    mask.length() != width * height ||
    offset < -64 ||
    offset > 64 ||
    feather < 0 ||
    feather > 64 {
    return Err(InvalidImage)
  }
  let out : FixedArray[Byte] = FixedArray::make(mask.length(), 0)
  if offset == 0 {
    for i in 0..<mask.length() {
      if mask[i] != 0 {
        out[i] = 255
      }
    }
    if feather == 0 {
      return Ok(out)
    }
  }
  let scratch : FixedArray[Byte] = FixedArray::make(mask.length(), 0)
  if offset != 0 {
    disk_offset(mask, width, height, offset, out, scratch)
  }
  if feather > 0 {
    soften_rows(out, scratch, width, height, feather)
    soften_columns(scratch, out, width, height, feather)
  }
  Ok(out)
}

///|
// For each horizontal distance d, an inclusive disk covers floor(sqrt(r²-d²))
// rows on either side. Encode this as 1 + reach, reserving 0 for no coverage.
// A monotonically decreasing vertical reach builds the table in O(radius).
fn disk_spans(radius : Int32) -> FixedArray[Byte] {
  let spans : FixedArray[Byte] = FixedArray::make(radius + 2, 0)
  let mut reach = radius
  for dx in 0..<(radius + 1) {
    while dx * dx + reach * reach > radius * radius {
      reach -= 1
    }
    spans[dx] = (reach + 1).to_byte()
  }
  spans
}

///|
// Shrinking a region is equivalent to growing its complement and inverting.
// At fixed x, the nearest source in each row covers every y that a more
// distant source in that row could cover. Two horizontal sweeps therefore
// suffice to obtain the largest vertical span originating at every pixel.
// Propagate the spans down/up, decreasing each by one per row. All sweeps
// traverse contiguous bytes. The same scratch buffer is reused for feathering.
fn disk_offset(
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  offset : Int32,
  out : FixedArray[Byte],
  scratch : FixedArray[Byte],
) -> Unit {
  let grow = offset > 0
  let radius = if grow { offset } else { -offset }
  let spans = disk_spans(radius)
  let far = radius + 1
  for row in 0..<height {
    let base = row * width
    let mut left = far
    for x in 0..<width {
      let i = base + x
      if (mask[i] != 0) == grow {
        left = 0
      } else if left < far {
        left += 1
      }
      scratch[i] = spans[left]
    }
    let mut right = far
    for x = width - 1; x >= 0; x = x - 1 {
      let i = base + x
      if (mask[i] != 0) == grow {
        right = 0
      } else if right < far {
        right += 1
      }
      if spans[right] > scratch[i] {
        scratch[i] = spans[right]
      }
      let from_above = if row == 0 { 0 } else { out[i - width].to_int() - 1 }
      out[i] = if from_above > scratch[i].to_int() {
        from_above.to_byte()
      } else {
        scratch[i]
      }
    }
  }
  for i = mask.length() - 1; i >= 0; i = i - 1 {
    if i + width < mask.length() {
      let from_below = scratch[i + width].to_int() - 1
      if from_below > scratch[i].to_int() {
        scratch[i] = from_below.to_byte()
      }
    }
    let covered = out[i] != 0 || scratch[i] != 0
    out[i] = if covered == grow { 255 } else { 0 }
  }
}

///|
// Maintain the clipped interval [lo, hi) as the center moves right.
fn soften_rows(
  src : FixedArray[Byte],
  dst : FixedArray[Byte],
  width : Int32,
  height : Int32,
  radius : Int32,
) -> Unit {
  for y in 0..<height {
    let base = y * width
    let mut sum = 0
    let mut lo = 0
    let mut hi = 0
    for x in 0..<width {
      if lo < x - radius {
        sum -= src[base + lo].to_int()
        lo += 1
      }
      while hi < width && hi <= x + radius {
        sum += src[base + hi].to_int()
        hi += 1
      }
      let count = hi - lo
      dst[base + x] = ((sum + count / 2) / count).to_byte()
    }
  }
}

///|
// Process adjacent columns together to keep row accesses sequential.
// One bounded set of accumulators handles even extremely wide images.
fn soften_columns(
  src : FixedArray[Byte],
  dst : FixedArray[Byte],
  width : Int32,
  height : Int32,
  radius : Int32,
) -> Unit {
  let chunk = if width < 1024 { width } else { 1024 }
  let sums = FixedArray::make(chunk, 0)
  let mut start = 0
  while start < width {
    let size = if width - start < chunk { width - start } else { chunk }
    for j in 0..<size {
      sums[j] = 0
    }
    let mut top = 0
    let mut bottom = 0
    for y in 0..<height {
      if top < y - radius {
        let base = top * width + start
        for j in 0..<size {
          sums[j] = sums[j] - src[base + j].to_int()
        }
        top += 1
      }
      while bottom < height && bottom <= y + radius {
        let base = bottom * width + start
        for j in 0..<size {
          sums[j] = sums[j] + src[base + j].to_int()
        }
        bottom += 1
      }
      let count = bottom - top
      let base = y * width + start
      for j in 0..<size {
        dst[base + j] = ((sums[j] + count / 2) / count).to_byte()
      }
    }
    start += size
  }
}
