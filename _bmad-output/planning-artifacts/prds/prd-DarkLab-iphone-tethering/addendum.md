# Technical Addendum — DarkLab Tether Wire Protocol (`DLT1`)

## Binary Framing
Every packet over `NWConnection` uses big-endian framing:
- `0..3`: Magic ASCII `"DLT1"` (`0x44, 0x4C, 0x54, 0x31`)
- `4`: `TetherPacketKind` (`1 = controlJSON`, `2 = liveFrameJPEG`, `3 = captureReviewJPEG`, `4 = captureFullAsset`)
- `5..8`: `UInt32` payload byte length (hard cap `128 * 1024 * 1024` bytes)
- `9..N`: Raw payload bytes

## Coordinate Mapping
- View canvas normalizes click coordinates `(vx, vy)` inside the aspect-fitted image rect (`0...1`).
- For front-facing cameras (`isMirrored == true`), horizontal axis is mirrored (`sx = 1.0 - vx`, `sy = vy`) before applying `AVCaptureDevice.focusPointOfInterest`.

## Portrait vs. ProRAW Mutual Exclusion
- When `portrait.isEnabled == true`:
  - `format` is coerced from `.proRAW`, `.bayerRAW`, or `.proRAWPlusHEIF` to `.heif`.
  - `lensId` is coerced to the first lens where `supportsDepth == true` if the current lens lacks depth support.
  - `portrait.simulatedAperture` is clamped to `ApertureStopTable` (`1.4 ... 16.0`).
