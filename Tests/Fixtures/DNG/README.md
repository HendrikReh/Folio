# Synthetic DNG fixtures

These charts come from the DNG review of Folio 0.9.3 and subsequent
compatibility tests. They contain no camera photos. `DNGRegressionTests.swift` expands each fixture with Foundation's
`NSData.decompressed(using: .zlib)` in a temporary directory. The streams use
raw DEFLATE. In Python the equivalent is `zlib.decompress(data, -15)`.

- `patchesdng` is a 513 × 401 rendered colour chart. It exercises partial
  lossless JPEG tiles, an RGB thumbnail and a JPEG preview. The tests rename
  copies, truncate payloads and corrupt offsets.
- `chart-split-strip-fit` uses a strip and a type 13 SubIFD pointer.
  `cfaBESingle` puts a big-endian CFA image in IFD0.
- The four `ramp` files encode the same levels in uncompressed 8- and 16-bit
  RGB, as strips and as tiles. `u8` and `u8lossy` compare uncompressed and
  lossy JPEG LinearRaw on odd dimensions.
- `small-panorama` and `small-chart` are synthetic Folio exports from
  `7ac0792` with solid red IFD0 thumbnails. Their 16-bit primaries are
  a 320 × 58 grey panorama and a 32 × 22 RGB chart. The latter has trailing
  zeroes up to 102,399 bytes so the test can cross 100 KiB with one byte.
- The 512 × 512 floating-point charts come from the DNG compatibility
  investigation at `ba99957`. The `c-float` series is scene-referred and
  `s-float` is display-referred. Each has an intact thumbnail and preview.
  `plain` is uncompressed. `zip` is Deflate with no Predictor tag, `zip-p1`
  and `zip-p3` set it explicitly. Adobe DNG SDK 1.7.1 produced identical
  stage 1 samples for all four scene-referred Float16 layouts. The Float24
  and Float32 pairs exercise both uncompressed and predicted storage.
- `grid` is a 6144 × 4800 chart for testing the 1% RAW scale boundary.
- `far` and `location` carry invented GPS, EXIF and XMP data. Both show
  09:00 on 7 March 2026 with respective offsets of −07:00 and +01:00.

Run `swift test --filter ImporterTests/dng` from the repository root.
