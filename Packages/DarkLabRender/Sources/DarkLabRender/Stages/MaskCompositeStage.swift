import CoreGraphics
import CoreImage
import DarkLabCore
import Foundation

public enum MaskCompositeStage {
    public static func apply(
        _ image: CIImage,
        masks: [LocalMask],
        resolvedMasks: [UUID: CIImage] = [:]
    ) -> CIImage {
        guard !masks.isEmpty else { return image }
        var out = image
        for mask in masks where mask.opacity > 0.001 {
            guard let maskImg = resolveMask(mask, resolvedMasks: resolvedMasks, extent: out.extent) else { continue }
            let adjusted = applyLocalAdjustments(out, mask: mask)
            let effectiveMask = mask.inverted ? invertMask(maskImg) : maskImg
            if let blend = CIFilter(name: "CIBlendWithMask") {
                blend.setValue(adjusted, forKey: kCIInputImageKey)
                blend.setValue(out, forKey: kCIInputBackgroundImageKey)
                blend.setValue(effectiveMask, forKey: kCIInputMaskImageKey)
                out = blend.outputImage ?? out
            }
        }
        return out
    }

    public static func redOverlay(
        for mask: LocalMask,
        resolvedMasks: [UUID: CIImage] = [:],
        extent: CGRect
    ) -> CIImage? {
        guard extent.width > 0, extent.height > 0,
              let maskImg = resolveMask(mask, resolvedMasks: resolvedMasks, extent: extent) else { return nil }
        let effective = mask.inverted ? invertMask(maskImg) : maskImg
        let crimson = CIImage(color: CIColor(red: 0.95, green: 0.15, blue: 0.15, alpha: 0.45)).cropped(to: extent)
        let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: extent)
        guard let blend = CIFilter(name: "CIBlendWithMask") else { return nil }
        blend.setValue(crimson, forKey: kCIInputImageKey)
        blend.setValue(clear, forKey: kCIInputBackgroundImageKey)
        blend.setValue(effective, forKey: kCIInputMaskImageKey)
        return blend.outputImage?.cropped(to: extent)
    }

    private static func resolveMask(
        _ mask: LocalMask,
        resolvedMasks: [UUID: CIImage],
        extent: CGRect
    ) -> CIImage? {
        if let resolved = resolvedMasks[mask.id] { return resolved }
        switch mask.kind {
        case .linearGradient: return linearGradientMask(mask, extent: extent)
        case .radialGradient: return radialGradientMask(mask, extent: extent)
        case .brush: return brushMask(mask, extent: extent)
        case .subject, .sky, .background, .skin: return nil
        }
    }

    private static func applyLocalAdjustments(_ image: CIImage, mask: LocalMask) -> CIImage {
        var out = image
        let op = mask.opacity
        if abs(mask.temp) > 0.5 || abs(mask.tint) > 0.5, let wb = CIFilter(name: "CITemperatureAndTint") {
            wb.setValue(out, forKey: kCIInputImageKey)
            wb.setValue(CIVector(x: 5500, y: 0), forKey: "inputNeutral")
            wb.setValue(CIVector(x: 5500 + mask.temp * op, y: mask.tint * op), forKey: "inputTargetNeutral")
            out = wb.outputImage ?? out
        }
        if abs(mask.exposure) > 0.001, let f = CIFilter(name: "CIExposureAdjust") {
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(mask.exposure * op, forKey: kCIInputEVKey)
            out = f.outputImage ?? out
        }
        if abs(mask.highlights) > 0.001 || abs(mask.shadows) > 0.001,
           let hs = CIFilter(name: "CIHighlightShadowAdjust") {
            hs.setValue(out, forKey: kCIInputImageKey)
            hs.setValue(1.0 + mask.highlights * 0.65 * op, forKey: "inputHighlightAmount")
            hs.setValue(mask.shadows * 0.8 * op, forKey: "inputShadowAmount")
            out = hs.outputImage ?? out
        }
        out = applyLocalColorAndPresence(out, mask: mask, opacity: op)
        return out
    }

    private static func applyLocalColorAndPresence(_ image: CIImage, mask: LocalMask, opacity: Double) -> CIImage {
        var out = image
        let contrastDelta = (mask.contrast * 0.4 + mask.dehaze * 0.25) * opacity
        let satDelta = (mask.saturation + mask.dehaze * 0.15) * opacity
        if abs(contrastDelta) > 0.001 || abs(satDelta) > 0.001, let f = CIFilter(name: "CIColorControls") {
            let srgb = out.applyingFilter("CILinearToSRGBToneCurve")
            f.setValue(srgb, forKey: kCIInputImageKey)
            f.setValue(1.0 + contrastDelta, forKey: kCIInputContrastKey)
            f.setValue(max(1.0 + satDelta, 0), forKey: kCIInputSaturationKey)
            out = (f.outputImage ?? srgb).applyingFilter("CISRGBToneCurveToLinear")
        }
        if abs(mask.clarity) > 0.001, let unsharp = CIFilter(name: "CIUnsharpMask") {
            unsharp.setValue(out, forKey: kCIInputImageKey)
            unsharp.setValue(12.0, forKey: kCIInputRadiusKey)
            unsharp.setValue(max(0, mask.clarity * 0.55 * opacity), forKey: kCIInputIntensityKey)
            out = unsharp.outputImage ?? out
        }
        return out
    }

    private static func linearGradientMask(_ mask: LocalMask, extent: CGRect) -> CIImage? {
        guard let f = CIFilter(name: "CILinearGradient") else { return nil }
        let p0 = CGPoint(x: extent.minX + mask.centerX * extent.width, y: extent.minY + (1.0 - mask.centerY) * extent.height)
        let p1 = CGPoint(x: extent.minX + mask.endX * extent.width, y: extent.minY + (1.0 - mask.endY) * extent.height)
        f.setValue(CIVector(cgPoint: p0), forKey: "inputPoint0")
        f.setValue(CIVector(cgPoint: p1), forKey: "inputPoint1")
        f.setValue(CIColor.white, forKey: "inputColor0")
        f.setValue(CIColor.black, forKey: "inputColor1")
        return f.outputImage?.cropped(to: extent)
    }

    private static func radialGradientMask(_ mask: LocalMask, extent: CGRect) -> CIImage? {
        guard let f = CIFilter(name: "CIRadialGradient") else { return nil }
        let cx = extent.minX + mask.centerX * extent.width
        let cy = extent.minY + (1.0 - mask.centerY) * extent.height
        let rx = max(mask.radiusX * extent.width, 4)
        let ry = max(mask.radiusY * extent.height, 4)
        let baseR = min(rx, ry)
        let innerR = baseR * max(0.05, 1.0 - min(max(mask.feather, 0.05), 0.98))
        f.setValue(CIVector(x: cx, y: cy), forKey: "inputCenter")
        f.setValue(innerR, forKey: "inputRadius0")
        f.setValue(baseR, forKey: "inputRadius1")
        f.setValue(CIColor.white, forKey: "inputColor0")
        f.setValue(CIColor.black, forKey: "inputColor1")
        guard let raw = f.outputImage else { return nil }
        let sx = rx / baseR
        let sy = ry / baseR
        let scaled = raw.transformed(by: CGAffineTransform(translationX: cx, y: cy)
            .scaledBy(x: sx, y: sy)
            .translatedBy(x: -cx, y: -cy))
        return scaled.cropped(to: extent)
    }

    private static func brushMask(_ mask: LocalMask, extent: CGRect) -> CIImage? {
        guard !mask.brushStrokes.isEmpty else { return nil }
        let scale = min(1.0, 512.0 / max(extent.width, extent.height))
        let w = max(Int(extent.width * scale), 16)
        let h = max(Int(extent.height * scale), 16)
        guard let cs = CGColorSpace(name: CGColorSpace.linearGray),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: cs, bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return nil
        }
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        drawStrokes(mask.brushStrokes, into: ctx, width: CGFloat(w), height: CGFloat(h))
        guard let cg = ctx.makeImage() else { return nil }
        let ci = CIImage(cgImage: cg)
        let sx = extent.width / CGFloat(w)
        let sy = extent.height / CGFloat(h)
        return ci.transformed(by: CGAffineTransform(scaleX: sx, y: sy)
            .translatedBy(x: extent.minX / sx, y: extent.minY / sy)).cropped(to: extent)
    }

    private static func drawStrokes(_ strokes: [MaskBrushStroke], into ctx: CGContext, width: CGFloat, height: CGFloat) {
        for stroke in strokes {
            let r = max(CGFloat(stroke.radius) * min(width, height), 3)
            let gray: CGFloat = stroke.erase ? 0.0 : 1.0
            ctx.setFillColor(gray: gray, alpha: 0.85)
            for pt in stroke.points {
                let cx = CGFloat(pt.x) * width
                let cy = (1.0 - CGFloat(pt.y)) * height
                ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            }
        }
    }

    private static func invertMask(_ mask: CIImage) -> CIImage {
        CIFilter(name: "CIColorInvert", parameters: [kCIInputImageKey: mask])?.outputImage ?? mask
    }
}
