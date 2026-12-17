///|
/// Build an opaque grayscale RGBA removal matte, one pixel per mask byte.
/// White removes, black keeps, and intermediate values preserve the exact
/// feathered removal strength. A partially transparent source pixel uses the
/// same strength as an opaque one. Fully transparent pixels always yield black.
///
/// The output never aliases either input. Two empty inputs yield an empty
/// buffer. A partial RGBA pixel or mismatched pixel count gives DifferentSizes.
pub fn removal_matte(
  rgba : FixedArray[Byte],
  mask : FixedArray[Byte],
) -> Result[FixedArray[Byte], WandError] {
  if rgba.length() % 4 != 0 || rgba.length() / 4 != mask.length() {
    return Err(DifferentSizes)
  }
  let out : FixedArray[Byte] = FixedArray::make(rgba.length(), 255)
  for i in 0..<mask.length() {
    let pos = i * 4
    let gray : Byte = if rgba[pos + 3] == 0 { 0 } else { mask[i] }
    out[pos] = gray
    out[pos + 1] = gray
    out[pos + 2] = gray
  }
  Ok(out)
}
