# Technical Addendum — DarkLab v2.2 Develop Studio Pro

## Key Formulas & Contracts
1. **WB Eyedropper (`WhiteBalanceSampler`):**
   - Given sRGB `(r, g, b)` from a 5×5 patch, compute `kelvinDelta = clamp((r - b) / max(r + b, 0.05) * -2800, -2500, 2500)` and `tintDelta = clamp(((r + b) * 0.5 - g) * 140, -50, 50)` so warm casts cool down and green/magenta casts neutralize.
2. **Monotone Cubic Hermite Spline (`SplineCurveEvaluator`):**
   - Fritsch-Carlson tangents guarantee zero overshoot between control points, keeping every LUT sample monotonic and within `0...1`.
3. **Auto-Inscribed Straighten (`GeometryStage`):**
   - For angle `θ` in radians and aspect `a = w / h`, inscribed scale factor `s = max(abs(cos θ) + abs(sin θ) * a, abs(cos θ) + abs(sin θ) / a)` (clamped) ensures rotated images fill the frame when `cropRect == .full`.
4. **Photos Extension (`DarkLabPhotosExtension`):**
   - `PhotosExtensionProcessor` is a pure static helper tested by `PhotosExtensionControllerTests` for `canHandle`, `decodeRecipe`, and `applyAndEncode`.
