///|
pub(all) enum MaskOp {
  Replace
  Union
  Subtract
  Invert
}

///|
/// Create a new binary mask. Nonzero values denote membership. Replace uses
/// the second mask, Invert uses the first, and only binary operations require
/// equal sizes. Neither input is changed.
pub fn combine(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
  op : MaskOp,
) -> Result[FixedArray[Byte], WandError] {
  match op {
    Union | Subtract =>
      if a.length() != b.length() {
        return Err(DifferentSizes)
      }
    _ => ()
  }
  let size = match op {
    Replace => b.length()
    _ => a.length()
  }
  let out : FixedArray[Byte] = FixedArray::make(size, 0)
  for i in 0..<size {
    let selected = match op {
      Replace => b[i] != 0
      Union => a[i] != 0 || b[i] != 0
      Subtract => a[i] != 0 && b[i] == 0
      Invert => a[i] == 0
    }
    if selected {
      out[i] = 255
    }
  }
  Ok(out)
}
