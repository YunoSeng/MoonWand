///|
/// Paint an inclusive stroke in a row-major removal mask. At diameter 1,
/// endpoints snap to their containing pixels (floor). The line paints one
/// pixel per major-axis step, rounding ties towards the larger minor coordinate.
/// It is eight-connected and identical in both directions. Larger brushes use
/// a round tip and pixel centers at (x + 0.5, y + 0.5).
/// Coordinates outside the image are clipped. Diameter is 1 to 160 pixels.
/// An invalid request leaves the mask untouched.
pub fn stroke(
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  diameter : Int32,
  erase : Bool,
) -> Result[Unit, WandError] {
  if width <= 0 ||
    height <= 0 ||
    mask.length() / width != height ||
    mask.length() % width != 0 ||
    diameter < 1 ||
    diameter > 160 {
    return Err(InvalidImage)
  }
  // Limit coordinates to the signed pixel index range before doing geometry.
  for v in [x0, y0, x1, y1] {
    if !v.is_finite() || v.abs() > 2147483647.0 {
      return Err(InvalidImage)
    }
  }
  let value : Byte = if erase { 255 } else { 0 }
  if diameter == 1 {
    pencil_line(
      mask,
      width,
      height,
      x0.floor().to_int64(),
      y0.floor().to_int64(),
      x1.floor().to_int64(),
      y1.floor().to_int64(),
      value,
    )
    return Ok(())
  }
  let w = width.to_double()
  let h = height.to_double()
  fn mark_tip(x : Double, y : Double) -> Unit {
    if x >= 0.0 && y >= 0.0 && x < w && y < h {
      mask[y.to_int() * width + x.to_int()] = value
    }
  }
  mark_tip(x0, y0)
  mark_tip(x1, y1)
  let (ax, ay, bx, by) = if y0 <= y1 {
    (x0, y0, x1, y1)
  } else {
    (x1, y1, x0, y0)
  }
  let dx = bx - ax
  let dy = by - ay
  let length_sq = dx * dx + dy * dy
  let radius = diameter.to_double() * 0.5
  let radius_sq = radius * radius
  let top = (ay - radius).floor().clamp(min=0.0, max=h).to_int()
  let bottom = (by + radius).ceil().clamp(min=0.0, max=h).to_int()
  for y in top..<bottom {
    // Only scan the horizontal interval the brush could touch on this row.
    // A long diagonal then costs roughly its length times its width.
    let py = y.to_double() + 0.5
    let ry = py - ay
    let (u, v) = if dy == 0.0 {
      (ax, bx)
    } else {
      let a = ((ry - radius) / dy).clamp(min=0.0, max=1.0)
      let b = ((ry + radius) / dy).clamp(min=0.0, max=1.0)
      (ax + a * dx, ax + b * dx)
    }
    let (lo, hi) = if u <= v { (u, v) } else { (v, u) }
    let left = (lo - radius).floor().clamp(min=0.0, max=w).to_int()
    let right = (hi + radius).ceil().clamp(min=0.0, max=w).to_int()
    for x in left..<right {
      let rx = x.to_double() + 0.5 - ax
      let dot = rx * dx + ry * dy
      let inside = if dot <= 0.0 {
        rx * rx + ry * ry <= radius_sq
      } else if dot >= length_sq {
        let ex = rx - dx
        let ey = ry - dy
        ex * ex + ey * ey <= radius_sq
      } else {
        let cross = rx * dy - ry * dx
        cross * cross <= radius_sq * length_sq
      }
      if inside {
        mask[y * width + x] = value
      }
    }
  }
  Ok(())
}

///|
// Orient the line along its longest axis. Start interpolation at the smaller
// minor coordinate so a half-step always rounds the same way. Consecutive
// samples differ by at most one on the minor axis, blocking four-way fill.
fn pencil_line(
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  x0 : Int64,
  y0 : Int64,
  x1 : Int64,
  y1 : Int64,
  value : Byte,
) -> Unit {
  let steep = (y1 - y0).abs() > (x1 - x0).abs()
  let (a, b, c, d, length, breadth) = if steep {
    (y0, x0, y1, x1, height, width)
  } else {
    (x0, y0, x1, y1, width, height)
  }
  // Clip before iterating without moving the endpoints or changing the slope.
  let first = a.min(c).max(0)
  let last = a.max(c).min(length.to_int64() - 1)
  if first > last || b.max(d) < 0 || b.min(d) >= breadth.to_int64() {
    return
  }
  let origin = if b <= d { a } else { c }
  let base = b.min(d)
  // Each span is at most 2^32 - 2, so the product plus rounding fits UInt64.
  // For a single dot both spans are zero and the offset stays zero.
  let span = (a - c).abs().reinterpret_as_uint64().max(1)
  let rise = (d - b).abs().reinterpret_as_uint64()
  for i in first.to_int()..<(last.to_int() + 1) {
    let step = (i.to_int64() - origin).abs().reinterpret_as_uint64()
    let j = base + ((step * rise + span / 2) / span).reinterpret_as_int64()
    if j >= 0 && j < breadth.to_int64() {
      let index = if steep {
        i * width + j.to_int()
      } else {
        j.to_int() * width + i
      }
      mask[index] = value
    }
  }
}

///|
// At full coverage the original editor used 62% of each channel plus
// (55, 39, 95). Interpolate before rounding to keep soft edges smooth.
fn preview_byte(channel : Byte, tint : Int32, strength : Int32) -> Byte {
  let c = channel.to_int()
  let blended = c * (25500 - 38 * strength) + tint * 100 * strength
  ((blended + 12750) / 25500).to_byte()
}

///|
/// Render into a fresh RGBA buffer. Mask values are removal strength from
/// 0 (unchanged) to 255 (removed). Preview tints visible pixels and preserves
/// alpha. Export preserves RGB and multiplies the original alpha by the
/// fraction kept, including when the source was already translucent.
pub fn composite(
  rgba : FixedArray[Byte],
  mask : FixedArray[Byte],
  preview : Bool,
) -> Result[FixedArray[Byte], WandError] {
  if rgba.length() % 4 != 0 || rgba.length() / 4 != mask.length() {
    return Err(DifferentSizes)
  }
  let out = rgba.copy()
  for i in 0..<mask.length() {
    let offset = 4 * i
    let strength = mask[i].to_int()
    let alpha = rgba[offset + 3].to_int()
    if strength == 0 || alpha == 0 {
      continue
    }
    if preview {
      out[offset] = preview_byte(rgba[offset], 55, strength)
      out[offset + 1] = preview_byte(rgba[offset + 1], 39, strength)
      out[offset + 2] = preview_byte(rgba[offset + 2], 95, strength)
    } else {
      out[offset + 3] = ((alpha * (255 - strength) + 127) / 255).to_byte()
    }
  }
  Ok(out)
}

///|
/// Compute average removal strength across pixels with nonzero alpha,
/// rounded to per mille (0..1000). Fully transparent images return zero.
pub fn coverage(
  rgba : FixedArray[Byte],
  mask : FixedArray[Byte],
) -> Result[Int32, WandError] {
  if rgba.length() % 4 != 0 || rgba.length() / 4 != mask.length() {
    return Err(DifferentSizes)
  }
  // The largest possible sum times 1000 fits in Double's exact integer
  // range, but even the unscaled sum for a 4K square exceeds signed Int32.
  let mut total = 0.0
  let mut visible = 0.0
  for i in 0..<mask.length() {
    if rgba[i * 4 + 3] != 0 {
      total += mask[i].to_int().to_double()
      visible += 255.0
    }
  }
  if visible == 0.0 {
    return Ok(0)
  }
  Ok(((1000.0 * total + visible * 0.5) / visible).to_int())
}
