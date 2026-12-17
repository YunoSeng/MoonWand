///|
// The JS backend normally lowers FixedArray[Int32] to Array<number>.
// Allocate the packed wire output directly so workers can transfer its buffer.
extern "js" fn wire_array(size : Int32) -> FixedArray[Int32] =
  #| (size) => new Int32Array(size)

///|
/// Wire format is [safeMax, hitPixel, pathLength, ...path, ...binaryMask].
/// Invalid requests return a zero-length array.
#export_name("analyze")
pub fn analyze(
  rgba : FixedArray[Byte],
  width : Int32,
  height : Int32,
  seed : Int32,
  protect : FixedArray[Int32],
  tolerance : Int32,
) -> FixedArray[Int32] {
  let result = @moonwand.analyze(rgba, width, height, seed, protect, tolerance)
  guard result is Ok(s) else { return wire_array(0) }
  let offset = s.path.length() + 3
  let output = wire_array(offset + s.mask.length())
  output[0] = s.safe_max
  output[1] = s.hit_index
  output[2] = s.path.length()
  for i in 0..<s.path.length() {
    output[i + 3] = s.path[i]
  }
  for i in 0..<s.mask.length() {
    output[offset + i] = s.mask[i].to_int()
  }
  output
}

///|
#external
pub type BrowserSelection

///|
// Keep the byte mask allocated by the core. The path alone needs conversion
// to transferable Int32 storage. Empty masks indicate invalid bridge input.
extern "js" fn browser_selection(
  safe : Int32,
  hit : Int32,
  path : FixedArray[Int32],
  mask : FixedArray[Byte],
) -> BrowserSelection =
  #| (safe,hit,path,mask) => ({safe,hit,path:Int32Array.from(path),mask})

///|
/// Use separate typed buffers for workers. The original packed analyze
/// entry point above is retained for JS clients using the 0.2 format.
#export_name("analyzeForEditor")
pub fn analyze_for_editor(
  rgba : FixedArray[Byte],
  width : Int32,
  height : Int32,
  seed : Int32,
  protect : FixedArray[Int32],
  tolerance : Int32,
) -> BrowserSelection {
  match @moonwand.analyze(rgba, width, height, seed, protect, tolerance) {
    Ok(s) => browser_selection(s.safe_max, s.hit_index, s.path, s.mask)
    Err(_) => browser_selection(-1, -1, [], [])
  }
}

///|
#export_name("combine")
pub fn combine(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
  op : Int32,
) -> FixedArray[Byte] {
  let operation : @moonwand.MaskOp = match op {
    0 => Replace
    1 => Union
    2 => Subtract
    3 => Invert
    _ => return []
  }
  match @moonwand.combine(a, b, operation) {
    Ok(mask) => mask
    Err(_) => []
  }
}

///|
/// The caller owns the mutable mask and can save a copy for undo.
#export_name("stroke")
pub fn brush(
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
  diameter : Int32,
  erase : Bool,
) -> Bool {
  match @moonwand.stroke(mask, width, height, x0, y0, x1, y1, diameter, erase) {
    Ok(_) => true
    Err(_) => false
  }
}

///|
#export_name("composite")
pub fn render_pixels(
  pixels : FixedArray[Byte],
  mask : FixedArray[Byte],
  preview : Bool,
) -> FixedArray[Byte] {
  match @moonwand.composite(pixels, mask, preview) {
    Ok(output) => output
    Err(_) => []
  }
}

///|
#export_name("coverage")
pub fn removed_fraction(
  pixels : FixedArray[Byte],
  mask : FixedArray[Byte],
) -> Int32 {
  match @moonwand.coverage(pixels, mask) {
    Ok(value) => value
    Err(_) => -1
  }
}

///|
/// Copy dimensions into a caller-owned typed array to avoid re-packing RGBA.
#export_name("trim")
pub fn trim_pixels(
  pixels : FixedArray[Byte],
  width : Int32,
  height : Int32,
  padding : Int32,
  bounds : FixedArray[Int32],
) -> FixedArray[Byte] {
  guard bounds.length() == 4 else { return [] }
  match @moonwand.trim_rgba(pixels, width, height, 0, padding) {
    Err(_) => []
    Ok(crop) => {
      bounds[0] = crop.x
      bounds[1] = crop.y
      bounds[2] = crop.width
      bounds[3] = crop.height
      crop.rgba
    }
  }
}

///|
/// Return mask bytes directly for transfer. The companion buffer contains
/// guard count, first affected index, suggested offset (-65 for None),
/// removed component count and removed pixel count, in this order.
#export_name("finishMask")
pub fn finish_mask(
  rgba : FixedArray[Byte],
  mask : FixedArray[Byte],
  width : Int32,
  height : Int32,
  protect : FixedArray[Int32],
  offset : Int32,
  feather : Int32,
  max_area : Int32,
  stats : FixedArray[Int32],
) -> FixedArray[Byte] {
  guard stats.length() == 5 else { return [] }
  let result = @moonwand.finish_mask(
    rgba,
    mask,
    width,
    height,
    protect,
    offset,
    feather,
    max_area~,
    max_shrink=32,
  )
  guard result is Ok(frame) else { return [] }
  stats[0] = frame.protection.affected
  stats[1] = frame.protection.first_index
  stats[2] = match frame.protection.safe_offset {
    Some(value) => value
    None => -65
  }
  stats[3] = frame.removed_components
  stats[4] = frame.removed_pixels
  frame.mask
}

///|
/// First point at maximum color distance, or -1 if the leak is uniform.
#export_name("leakPixel")
pub fn locate_leak(
  pixels : FixedArray[Byte],
  path : FixedArray[Int32],
) -> Int32 {
  match @moonwand.leak_pixel(pixels, path) {
    Ok(index) => index
    Err(_) => -1
  }
}

///|
/// Full-frame opaque grayscale PNG input, matching the removal preview.
#export_name("removalMatte")
pub fn matte(
  rgba : FixedArray[Byte],
  mask : FixedArray[Byte],
) -> FixedArray[Byte] {
  match @moonwand.removal_matte(rgba, mask) {
    Ok(image) => image
    Err(_) => []
  }
}
