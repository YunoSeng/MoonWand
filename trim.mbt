///|
/// A tightly packed RGBA image and the position of its top left corner in
/// the original image, in pixels. An empty crop has zero dimensions.
pub struct Crop {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
  rgba : FixedArray[Byte]
}

///|
/// Crop to the smallest rectangle containing all pixels with alpha > cutoff.
/// Padding extends the rectangle within the source, without adding new pixels.
/// The cutoff only affects the bounds. The bytes inside, including the RGB
/// of transparent pixels, are copied verbatim. The source is never modified.
///
/// Returns a zero-sized crop at (0, 0) if no pixel passes the cutoff.
/// A malformed image, cutoff outside 0..255 or negative padding is invalid.
pub fn trim_rgba(
  rgba : FixedArray[Byte],
  width : Int32,
  height : Int32,
  cutoff : Int32,
  padding : Int32,
) -> Result[Crop, WandError] {
  if width <= 0 ||
    height <= 0 ||
    width > 536870911 / height ||
    rgba.length() != width * height * 4 ||
    cutoff < 0 ||
    cutoff > 255 ||
    padding < 0 {
    return Err(InvalidImage)
  }
  let mut left = width
  let mut top = height
  let mut right = 0
  let mut bottom = 0
  // Use exclusive end coordinates. Inspect only the two outermost
  // qualifying pixels per row, regardless of any holes between them.
  for y in 0..<height {
    let alpha = y * width * 4 + 3
    let mut first = 0
    while first < width && rgba[alpha + first * 4].to_int() <= cutoff {
      first += 1
    }
    if first == width {
      continue
    }
    let mut end = width
    while end > first + 1 && rgba[alpha + (end - 1) * 4].to_int() <= cutoff {
      end -= 1
    }
    if first < left {
      left = first
    }
    if end > right {
      right = end
    }
    if top == height {
      top = y
    }
    bottom = y + 1
  }
  if top == height {
    return Ok({ x: 0, y: 0, width: 0, height: 0, rgba: [], })
  }
  // Compare the available margin first so even Int32::MAX is valid padding.
  let x = if padding >= left { 0 } else { left - padding }
  let y = if padding >= top { 0 } else { top - padding }
  let end_x = if padding >= width - right { width } else { right + padding }
  let end_y = if padding >= height - bottom { height } else { bottom + padding }
  let row_bytes = (end_x - x) * 4
  let out : FixedArray[Byte] = FixedArray::make(row_bytes * (end_y - y), 0)
  for row in y..<end_y {
    let src = (row * width + x) * 4
    let dst = (row - y) * row_bytes
    for i in 0..<row_bytes {
      out[dst + i] = rgba[src + i]
    }
  }
  Ok({ x, y, width: end_x - x, height: end_y - y, rgba: out, })
}
