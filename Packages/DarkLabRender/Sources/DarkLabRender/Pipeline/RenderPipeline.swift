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
        let on = recipe.enabledSections
        var img = (on.geometry || on.straighten)
            ? GeometryStage.apply(input, geometry: recipe.geometry, applyStraighten: on.straighten, applyCropAndTransform: on.geometry)
            : input
        img = PortraitDepthStage.apply(img, depthDisparity: depthDisparity, settings: recipe.portraitDepth)
        if on.whiteBalance { img = WhiteBalanceStage.apply(img, wb: recipe.wb) }
        if on.tone { img = BasicToneStage.apply(img, tone: recipe.tone) }
        if on.presence { img = PresenceStage.apply(img, presence: recipe.presence) }
        if on.toneCurve { img = ToneCurveStage.apply(img, curve: recipe.toneCurve) }
        if on.hsl { img = HSLMixerStage.apply(img, hsl: recipe.hsl) }
        if on.colorGrading { img = ColorGradingStage.apply(img, grading: recipe.colorGrading) }
        if on.masks { img = MaskCompositeStage.apply(img, masks: recipe.masks, resolvedMasks: resolvedMasks) }
        if on.detail { img = DetailStage.apply(img, detail: recipe.detail, interactivePreview: interactivePreview) }
        if on.vignette { img = VignetteStage.apply(img, vignette: recipe.vignette) }
        if on.filmGrain { img = FilmGrainStage.apply(img, settings: recipe.filmGrain) }
        return img
    }
}
