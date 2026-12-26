import CoreImage
import DarkLabCore
import Foundation

public enum RenderPipeline {
    public static func render(
        _ input: CIImage,
        recipe: EditRecipe,
        resolvedMasks: [UUID: CIImage] = [:],
        depthDisparity: CIImage? = nil,
        interactivePreview: Bool = false
    ) -> CIImage {
        var img = GeometryStage.apply(input, geometry: recipe.geometry)
        img = PortraitDepthStage.apply(img, depthDisparity: depthDisparity, settings: recipe.portraitDepth)
        img = WhiteBalanceStage.apply(img, wb: recipe.wb)
        img = BasicToneStage.apply(img, tone: recipe.tone)
        img = PresenceStage.apply(img, presence: recipe.presence)
        img = ToneCurveStage.apply(img, curve: recipe.toneCurve)
        img = HSLMixerStage.apply(img, hsl: recipe.hsl)
        img = ColorGradingStage.apply(img, grading: recipe.colorGrading)
        img = MaskCompositeStage.apply(img, masks: recipe.masks, resolvedMasks: resolvedMasks)
        img = DetailStage.apply(img, detail: recipe.detail, interactivePreview: interactivePreview)
        img = VignetteStage.apply(img, vignette: recipe.vignette)
        img = FilmGrainStage.apply(img, settings: recipe.filmGrain)
        return img
    }
}
