///|
/// Indices are zero-based and row-major. A protected pixel may appear in the
/// requested mask. Its presence indicates a leak, not an automatic correction.
pub struct Selection {
  safe_max : Int32
  hit_index : Int32
  path : FixedArray[Int32]
  mask : FixedArray[Byte]
}

///|
#derive(Eq)
pub(all) enum WandError {
  InvalidImage
  InvalidSeed
  InvalidProtection
  InvalidTolerance
  DifferentSizes
}

///|
/// Four-connected selection against a fixed seed color, ignoring fully
/// transparent pixels. Tolerance is the inclusive percentage of the maximum
/// RGB distance. A pixel with alpha > 0 participates at its unmodified RGB.
///
/// safe_max is the greatest integer tolerance preserving all protected pixels.
/// It is -1 for a leak at zero and 100 if no protected point can be reached.
/// hit_index is the *pixel index* of the first protected point reached at or
/// below the requested tolerance, or -1. Path includes both endpoints.
pub fn analyze(
  rgba : FixedArray[Byte],
  width : Int32,
  height : Int32,
  seed : Int32,
  protect : FixedArray[Int32],
  tolerance : Int32,
) -> Result[Selection, WandError] {
  if width <= 0 ||
    height <= 0 ||
    width > 536870911 / height ||
    rgba.length() != width * height * 4 {
    return Err(InvalidImage)
  }
  let n = width * height
  if seed < 0 || seed >= n {
    return Err(InvalidSeed)
  }
  if tolerance < 0 || tolerance > 100 {
    return Err(InvalidTolerance)
  }
  for p in protect {
    if p < 0 || p >= n {
      return Err(InvalidProtection)
    }
  }
  let mask : FixedArray[Byte] = FixedArray::make(n, 0)
  if rgba[seed * 4 + 3] == 0 {
    return Ok({ safe_max: 100, hit_index: -1, path: [], mask, })
  }
  let (safe_max, hit_index, path) = walk(
    rgba, width, seed, protect, tolerance, mask,
  )
  Ok({ safe_max, hit_index, path, mask, })
}

///|
// The maximum squared distance is 3 * 255^2. Multiplying by 10,000 still
// fits a signed Int. Integer comparisons give identical rounding on all targets.
fn distance_limit(level : Int32) -> Int32 {
  195075 * level * level / 10000
}

///|
// A bucket for each tolerance. For a path, the cost is the largest color
// distance along it. All incoming edges of p share the same pixel cost.
// The first settled neighbor of p therefore gives its best possible cost.
// Enqueue each pixel at most once, with a single linked-list slot per pixel.
fn walk(
  rgba : FixedArray[Byte],
  width : Int32,
  seed : Int32,
  protect : FixedArray[Int32],
  tolerance : Int32,
  mask : FixedArray[Byte],
) -> (Int32, Int32, FixedArray[Int32]) {
  let n = mask.length()
  let r = rgba[4 * seed].to_int()
  let g = rgba[4 * seed + 1].to_int()
  let b = rgba[4 * seed + 2].to_int()
  let heads = FixedArray::make(101, -1)
  let tails = FixedArray::make(101, -1)
  let links = FixedArray::make(n, -1)
  // A nonzero direction marks a discovered pixel. 5 marks the root or a wall.
  let parent : FixedArray[Byte] = FixedArray::make(n, 0)
  for p in protect {
    mask[p] = 1
  }
  parent[seed] = 5
  heads[0] = seed
  tails[0] = seed
  let mut safe_max = 100
  let mut hit = -1
  let mut finish = if protect.length() == 0 { tolerance } else { 100 }
  fn discover(
    index : Int32,
    direction : Byte,
    current : Int32,
    limit : Int32,
  ) -> Unit {
    if parent[index] != 0 {
      return
    }
    parent[index] = direction
    let pos = 4 * index
    if rgba[pos + 3] == 0 {
      return
    }
    let dr = rgba[pos].to_int() - r
    let dg = rgba[pos + 1].to_int() - g
    let db = rgba[pos + 2].to_int() - b
    let d = dr * dr + dg * dg + db * db
    let mut bucket = current
    if d > limit {
      if d > distance_limit(finish) {
        return
      }
      let mut lo = current + 1
      let mut hi = finish
      while lo < hi {
        let mid = (lo + hi) / 2
        if d > distance_limit(mid) {
          lo = mid + 1
        } else {
          hi = mid
        }
      }
      bucket = lo
    }
    if heads[bucket] == -1 {
      heads[bucket] = index
    } else {
      links[tails[bucket]] = index
    }
    tails[bucket] = index
  }
  let mut level = 0
  while level <= finish {
    let limit = distance_limit(level)
    while heads[level] >= 0 {
      let i = heads[level]
      heads[level] = links[i]
      if mask[i] == 1 && safe_max == 100 {
        safe_max = level - 1
        finish = tolerance
        if level > tolerance {
          break
        }
        hit = i
      }
      if level <= tolerance {
        mask[i] = 255
      }
      let x = i % width
      if x > 0 {
        discover(i - 1, 1, level, limit)
      }
      if x + 1 < width {
        discover(i + 1, 2, level, limit)
      }
      if i >= width {
        discover(i - width, 3, level, limit)
      }
      if i < n - width {
        discover(i + width, 4, level, limit)
      }
    }
    level += 1
  }
  for p in protect {
    if mask[p] == 1 {
      mask[p] = 0
    }
  }
  if hit < 0 {
    return (safe_max, -1, [])
  }
  fn previous(i : Int32) -> Int32 {
    match parent[i].to_int() {
      1 => i + 1
      2 => i - 1
      3 => i + width
      _ => i - width
    }
  }
  let mut length = 1
  let mut pixel = hit
  while pixel != seed {
    pixel = previous(pixel)
    length += 1
  }
  let path = FixedArray::make(length, seed)
  pixel = hit
  for j = length - 1; j > 0; j = j - 1 {
    path[j] = pixel
    pixel = previous(pixel)
  }
  (safe_max, hit, path)
}
