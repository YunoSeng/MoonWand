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
