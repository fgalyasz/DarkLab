import CoreImage
import DarkLabCore

public enum WhiteBalanceStage {
    public static func apply(_ image: CIImage, wb: WhiteBalanceSettings) -> CIImage {
        guard abs(wb.temp - 5500) > 1 || abs(wb.tint) > 0.5 else { return image }
        guard let filter = CIFilter(name: "CITemperatureAndTint") else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: 5500, y: 0), forKey: "inputNeutral")
        filter.setValue(CIVector(x: wb.temp, y: wb.tint), forKey: "inputTargetNeutral")
        return filter.outputImage ?? image
    }
}
