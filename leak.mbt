///|
/// Locate the first pixel whose RGB distance from the seed is maximal on
/// a leak path returned by analyze. This is a color barrier, not necessarily
/// a geometric gap. An empty or uniform-color path has no such pixel (-1).
pub fn leak_pixel(
  rgba : FixedArray[Byte],
  path : FixedArray[Int32],
) -> Result[Int32, WandError] {
  let count = rgba.length() / 4
  if rgba.length() % 4 != 0 || path.length() > count {
    return Err(InvalidImage)
  }
  if path.length() == 0 {
    return Ok(-1)
  }
  let seed = path[0]
  if seed < 0 || seed >= count {
    return Err(InvalidImage)
  }
  let origin = 4 * seed
  let mut peak = 0
  let mut index = -1
  for pixel in path {
    if pixel < 0 || pixel >= count || rgba[4 * pixel + 3] == 0 {
      return Err(InvalidImage)
    }
    let mut distance = 0
    for channel in 0..<3 {
      let delta = rgba[4 * pixel + channel].to_int() -
        rgba[origin + channel].to_int()
      distance += delta * delta
    }
    if distance > peak {
      peak = distance
      index = pixel
    }
  }
  Ok(index)
}
