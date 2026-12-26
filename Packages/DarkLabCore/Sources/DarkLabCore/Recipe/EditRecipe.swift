import Foundation

public struct WhiteBalanceSettings: Codable, Equatable, Sendable {
    public var temp: Double
    public var tint: Double

    public init(temp: Double = 5500, tint: Double = 0) {
        self.temp = temp
        self.tint = tint
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        temp = try c.decodeIfPresent(Double.self, forKey: .temp) ?? 5500
        tint = try c.decodeIfPresent(Double.self, forKey: .tint) ?? 0
    }
}

public struct ToneSettings: Codable, Equatable, Sendable {
    public var exposure: Double
    public var contrast: Double
    public var highlights: Double
    public var shadows: Double
    public var whites: Double
    public var blacks: Double

    public init(
        exposure: Double = 0,
        contrast: Double = 0,
        highlights: Double = 0,
        shadows: Double = 0,
        whites: Double = 0,
        blacks: Double = 0
    ) {
        self.exposure = exposure
        self.contrast = contrast
        self.highlights = highlights
        self.shadows = shadows
        self.whites = whites
        self.blacks = blacks
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exposure = try c.decodeIfPresent(Double.self, forKey: .exposure) ?? 0
        contrast = try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 0
        highlights = try c.decodeIfPresent(Double.self, forKey: .highlights) ?? 0
        shadows = try c.decodeIfPresent(Double.self, forKey: .shadows) ?? 0
        whites = try c.decodeIfPresent(Double.self, forKey: .whites) ?? 0
        blacks = try c.decodeIfPresent(Double.self, forKey: .blacks) ?? 0
    }
}

public struct PresenceSettings: Codable, Equatable, Sendable {
    public var texture: Double
    public var clarity: Double
    public var dehaze: Double
    public var vibrance: Double
    public var saturation: Double

    public init(
        texture: Double = 0,
        clarity: Double = 0,
        dehaze: Double = 0,
        vibrance: Double = 0,
        saturation: Double = 0
    ) {
        self.texture = texture
        self.clarity = clarity
        self.dehaze = dehaze
        self.vibrance = vibrance
        self.saturation = saturation
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        texture = try c.decodeIfPresent(Double.self, forKey: .texture) ?? 0
        clarity = try c.decodeIfPresent(Double.self, forKey: .clarity) ?? 0
        dehaze = try c.decodeIfPresent(Double.self, forKey: .dehaze) ?? 0
        vibrance = try c.decodeIfPresent(Double.self, forKey: .vibrance) ?? 0
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 0
    }
}

public struct CurvePoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct ToneCurveSettings: Codable, Equatable, Sendable {
    public var shadowsLift: Double
    public var darks: Double
    public var lights: Double
    public var highlightsLift: Double
    public var rgbPoints: [CurvePoint]
    public var redPoints: [CurvePoint]
    public var greenPoints: [CurvePoint]
    public var bluePoints: [CurvePoint]

    public static let linearPoints = [CurvePoint(x: 0, y: 0), CurvePoint(x: 1, y: 1)]

    public init(
        shadowsLift: Double = 0,
        darks: Double = 0,
        lights: Double = 0,
        highlightsLift: Double = 0,
        rgbPoints: [CurvePoint] = ToneCurveSettings.linearPoints,
        redPoints: [CurvePoint] = ToneCurveSettings.linearPoints,
        greenPoints: [CurvePoint] = ToneCurveSettings.linearPoints,
        bluePoints: [CurvePoint] = ToneCurveSettings.linearPoints
    ) {
        self.shadowsLift = shadowsLift
        self.darks = darks
        self.lights = lights
        self.highlightsLift = highlightsLift
        self.rgbPoints = rgbPoints
        self.redPoints = redPoints
        self.greenPoints = greenPoints
        self.bluePoints = bluePoints
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shadowsLift = try c.decodeIfPresent(Double.self, forKey: .shadowsLift) ?? 0
        darks = try c.decodeIfPresent(Double.self, forKey: .darks) ?? 0
        lights = try c.decodeIfPresent(Double.self, forKey: .lights) ?? 0
        highlightsLift = try c.decodeIfPresent(Double.self, forKey: .highlightsLift) ?? 0
        rgbPoints = try c.decodeIfPresent([CurvePoint].self, forKey: .rgbPoints) ?? Self.linearPoints
        redPoints = try c.decodeIfPresent([CurvePoint].self, forKey: .redPoints) ?? Self.linearPoints
        greenPoints = try c.decodeIfPresent([CurvePoint].self, forKey: .greenPoints) ?? Self.linearPoints
        bluePoints = try c.decodeIfPresent([CurvePoint].self, forKey: .bluePoints) ?? Self.linearPoints
    }
}

public struct HSLBand: Codable, Equatable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var luminance: Double

    public init(hue: Double = 0, saturation: Double = 0, luminance: Double = 0) {
        self.hue = hue
        self.saturation = saturation
        self.luminance = luminance
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hue = try c.decodeIfPresent(Double.self, forKey: .hue) ?? 0
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 0
        luminance = try c.decodeIfPresent(Double.self, forKey: .luminance) ?? 0
    }
}

public struct HSLSettings: Codable, Equatable, Sendable {
    public var red: HSLBand
    public var orange: HSLBand
    public var yellow: HSLBand
    public var green: HSLBand
    public var aqua: HSLBand
    public var blue: HSLBand
    public var purple: HSLBand
    public var magenta: HSLBand

    public init(
        red: HSLBand = HSLBand(),
        orange: HSLBand = HSLBand(),
        yellow: HSLBand = HSLBand(),
        green: HSLBand = HSLBand(),
        aqua: HSLBand = HSLBand(),
        blue: HSLBand = HSLBand(),
        purple: HSLBand = HSLBand(),
        magenta: HSLBand = HSLBand()
    ) {
        self.red = red
        self.orange = orange
        self.yellow = yellow
        self.green = green
        self.aqua = aqua
        self.blue = blue
        self.purple = purple
        self.magenta = magenta
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        red = try c.decodeIfPresent(HSLBand.self, forKey: .red) ?? HSLBand()
        orange = try c.decodeIfPresent(HSLBand.self, forKey: .orange) ?? HSLBand()
        yellow = try c.decodeIfPresent(HSLBand.self, forKey: .yellow) ?? HSLBand()
        green = try c.decodeIfPresent(HSLBand.self, forKey: .green) ?? HSLBand()
        aqua = try c.decodeIfPresent(HSLBand.self, forKey: .aqua) ?? HSLBand()
        blue = try c.decodeIfPresent(HSLBand.self, forKey: .blue) ?? HSLBand()
        purple = try c.decodeIfPresent(HSLBand.self, forKey: .purple) ?? HSLBand()
        magenta = try c.decodeIfPresent(HSLBand.self, forKey: .magenta) ?? HSLBand()
    }
}

public struct ColorWheel: Codable, Equatable, Hashable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var luminance: Double

    public init(hue: Double = 0, saturation: Double = 0, luminance: Double = 0) {
        self.hue = hue
        self.saturation = saturation
        self.luminance = luminance
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hue = try c.decodeIfPresent(Double.self, forKey: .hue) ?? 0
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 0
        luminance = try c.decodeIfPresent(Double.self, forKey: .luminance) ?? 0
    }
}

public struct ColorGradingSettings: Codable, Equatable, Sendable {
    public var shadows: ColorWheel
    public var midtones: ColorWheel
    public var highlights: ColorWheel
    public var global: ColorWheel
    public var balance: Double
    public var blending: Double

    public init(
        shadows: ColorWheel = ColorWheel(),
        midtones: ColorWheel = ColorWheel(),
        highlights: ColorWheel = ColorWheel(),
        global: ColorWheel = ColorWheel(),
        balance: Double = 0,
        blending: Double = 0.5
    ) {
        self.shadows = shadows
        self.midtones = midtones
        self.highlights = highlights
        self.global = global
        self.balance = balance
        self.blending = blending
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shadows = try c.decodeIfPresent(ColorWheel.self, forKey: .shadows) ?? ColorWheel()
        midtones = try c.decodeIfPresent(ColorWheel.self, forKey: .midtones) ?? ColorWheel()
        highlights = try c.decodeIfPresent(ColorWheel.self, forKey: .highlights) ?? ColorWheel()
        global = try c.decodeIfPresent(ColorWheel.self, forKey: .global) ?? ColorWheel()
        balance = try c.decodeIfPresent(Double.self, forKey: .balance) ?? 0
        blending = try c.decodeIfPresent(Double.self, forKey: .blending) ?? 0.5
    }
}

public struct DetailSettings: Codable, Equatable, Sendable {
    public var sharpening: Double
    public var luminanceNR: Double
    public var colorNR: Double
    public var deSmartphoneHalo: Double

    public init(
        sharpening: Double = 0,
        luminanceNR: Double = 0,
        colorNR: Double = 0,
        deSmartphoneHalo: Double = 0
    ) {
        self.sharpening = sharpening
        self.luminanceNR = luminanceNR
        self.colorNR = colorNR
        self.deSmartphoneHalo = deSmartphoneHalo
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sharpening = try c.decodeIfPresent(Double.self, forKey: .sharpening) ?? 0
        luminanceNR = try c.decodeIfPresent(Double.self, forKey: .luminanceNR) ?? 0
        colorNR = try c.decodeIfPresent(Double.self, forKey: .colorNR) ?? 0
        deSmartphoneHalo = try c.decodeIfPresent(Double.self, forKey: .deSmartphoneHalo) ?? 0
    }
}

public struct CropRect: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public static let full = CropRect(x: 0, y: 0, width: 1, height: 1)

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public enum AspectRatioPreset: String, Codable, Equatable, Sendable, CaseIterable {
    case original
    case ratio4x5 = "4:5"
    case ratio3x2 = "3:2"
    case ratio1x1 = "1:1"
    case ratio16x9 = "16:9"
    case ratio5x4 = "5:4"
    case custom
}

public struct GeometrySettings: Codable, Equatable, Sendable {
    public var cropRect: CropRect
    public var straightenAngle: Double
    public var aspectRatioPreset: AspectRatioPreset
    public var verticalPerspective: Double
    public var horizontalPerspective: Double
    public var flipHorizontal: Bool
    public var flipVertical: Bool
    public var rotation90: Int

    public init(
        cropRect: CropRect = .full,
        straightenAngle: Double = 0,
        aspectRatioPreset: AspectRatioPreset = .original,
        verticalPerspective: Double = 0,
        horizontalPerspective: Double = 0,
        flipHorizontal: Bool = false,
        flipVertical: Bool = false,
        rotation90: Int = 0
    ) {
        self.cropRect = cropRect
        self.straightenAngle = straightenAngle
        self.aspectRatioPreset = aspectRatioPreset
        self.verticalPerspective = verticalPerspective
        self.horizontalPerspective = horizontalPerspective
        self.flipHorizontal = flipHorizontal
        self.flipVertical = flipVertical
        self.rotation90 = ((rotation90 % 360) + 360) % 360
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cropRect = try c.decodeIfPresent(CropRect.self, forKey: .cropRect) ?? .full
        straightenAngle = try c.decodeIfPresent(Double.self, forKey: .straightenAngle) ?? 0
        aspectRatioPreset = try c.decodeIfPresent(AspectRatioPreset.self, forKey: .aspectRatioPreset) ?? .original
        verticalPerspective = try c.decodeIfPresent(Double.self, forKey: .verticalPerspective) ?? 0
        horizontalPerspective = try c.decodeIfPresent(Double.self, forKey: .horizontalPerspective) ?? 0
        flipHorizontal = try c.decodeIfPresent(Bool.self, forKey: .flipHorizontal) ?? false
        flipVertical = try c.decodeIfPresent(Bool.self, forKey: .flipVertical) ?? false
        let rawRot = try c.decodeIfPresent(Int.self, forKey: .rotation90) ?? 0
        rotation90 = ((rawRot % 360) + 360) % 360
    }
}

public enum SemanticMaskKind: String, Codable, Equatable, Sendable, CaseIterable {
    case subject
    case sky
    case background
    case skin
    case linearGradient
    case radialGradient
    case brush
}

public struct MaskBrushStroke: Codable, Equatable, Sendable {
    public var points: [CurvePoint]
    public var radius: Double
    public var feather: Double
    public var erase: Bool

    public init(
        points: [CurvePoint] = [],
        radius: Double = 0.06,
        feather: Double = 0.5,
        erase: Bool = false
    ) {
        self.points = points
        self.radius = radius
        self.feather = feather
        self.erase = erase
    }
}

public struct LocalMask: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var kind: SemanticMaskKind
    public var name: String
    public var inverted: Bool
    public var opacity: Double
    public var exposure: Double
    public var contrast: Double
    public var saturation: Double
    public var warmth: Double
    public var temp: Double
    public var tint: Double
    public var highlights: Double
    public var shadows: Double
    public var clarity: Double
    public var dehaze: Double
    public var centerX: Double
    public var centerY: Double
    public var endX: Double
    public var endY: Double
    public var radiusX: Double
    public var radiusY: Double
    public var feather: Double
    public var brushStrokes: [MaskBrushStroke]

    public init(
        id: UUID = UUID(),
        kind: SemanticMaskKind,
        name: String,
        inverted: Bool = false,
        opacity: Double = 1,
        exposure: Double = 0,
        contrast: Double = 0,
        saturation: Double = 0,
        warmth: Double = 0,
        temp: Double = 0,
        tint: Double = 0,
        highlights: Double = 0,
        shadows: Double = 0,
        clarity: Double = 0,
        dehaze: Double = 0,
        centerX: Double = 0.5,
        centerY: Double = 0.5,
        endX: Double = 0.5,
        endY: Double = 0.8,
        radiusX: Double = 0.4,
        radiusY: Double = 0.4,
        feather: Double = 0.5,
        brushStrokes: [MaskBrushStroke] = []
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.inverted = inverted
        self.opacity = opacity
        self.exposure = exposure
        self.contrast = contrast
        self.saturation = saturation
        self.warmth = warmth
        self.temp = temp
        self.tint = tint
        self.highlights = highlights
        self.shadows = shadows
        self.clarity = clarity
        self.dehaze = dehaze
        self.centerX = centerX
        self.centerY = centerY
        self.endX = endX
        self.endY = endY
        self.radiusX = radiusX
        self.radiusY = radiusY
        self.feather = feather
        self.brushStrokes = brushStrokes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decode(SemanticMaskKind.self, forKey: .kind)
        name = try c.decode(String.self, forKey: .name)
        inverted = try c.decodeIfPresent(Bool.self, forKey: .inverted) ?? false
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 1
        exposure = try c.decodeIfPresent(Double.self, forKey: .exposure) ?? 0
        contrast = try c.decodeIfPresent(Double.self, forKey: .contrast) ?? 0
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 0
        warmth = try c.decodeIfPresent(Double.self, forKey: .warmth) ?? 0
        temp = try c.decodeIfPresent(Double.self, forKey: .temp) ?? 0
        tint = try c.decodeIfPresent(Double.self, forKey: .tint) ?? 0
        highlights = try c.decodeIfPresent(Double.self, forKey: .highlights) ?? 0
        shadows = try c.decodeIfPresent(Double.self, forKey: .shadows) ?? 0
        clarity = try c.decodeIfPresent(Double.self, forKey: .clarity) ?? 0
        dehaze = try c.decodeIfPresent(Double.self, forKey: .dehaze) ?? 0
        centerX = try c.decodeIfPresent(Double.self, forKey: .centerX) ?? 0.5
        centerY = try c.decodeIfPresent(Double.self, forKey: .centerY) ?? 0.5
        endX = try c.decodeIfPresent(Double.self, forKey: .endX) ?? 0.5
        endY = try c.decodeIfPresent(Double.self, forKey: .endY) ?? 0.8
        radiusX = try c.decodeIfPresent(Double.self, forKey: .radiusX) ?? 0.4
        radiusY = try c.decodeIfPresent(Double.self, forKey: .radiusY) ?? 0.4
        feather = try c.decodeIfPresent(Double.self, forKey: .feather) ?? 0.5
        brushStrokes = try c.decodeIfPresent([MaskBrushStroke].self, forKey: .brushStrokes) ?? []
    }
}

public struct VignetteSettings: Codable, Equatable, Sendable {
    public var amount: Double
    public var midpoint: Double
    public var feather: Double

    public init(amount: Double = 0, midpoint: Double = 0.5, feather: Double = 0.5) {
        self.amount = amount
        self.midpoint = midpoint
        self.feather = feather
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        midpoint = try c.decodeIfPresent(Double.self, forKey: .midpoint) ?? 0.5
        feather = try c.decodeIfPresent(Double.self, forKey: .feather) ?? 0.5
    }
}

public struct FilmGrainSettings: Codable, Equatable, Hashable, Sendable {
    public var amount: Double
    public var size: Double
    public var roughness: Double
    public var shadowWeight: Double
    public var midtoneWeight: Double
    public var highlightWeight: Double
    public var chromaticity: Double
    public var seed: UInt32

    public init(
        amount: Double = 0,
        size: Double = 0.35,
        roughness: Double = 0.45,
        shadowWeight: Double = 0.65,
        midtoneWeight: Double = 1.0,
        highlightWeight: Double = 0.25,
        chromaticity: Double = 0.15,
        seed: UInt32 = 42
    ) {
        self.amount = amount
        self.size = size
        self.roughness = roughness
        self.shadowWeight = shadowWeight
        self.midtoneWeight = midtoneWeight
        self.highlightWeight = highlightWeight
        self.chromaticity = chromaticity
        self.seed = seed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        size = try c.decodeIfPresent(Double.self, forKey: .size) ?? 0.35
        roughness = try c.decodeIfPresent(Double.self, forKey: .roughness) ?? 0.45
        shadowWeight = try c.decodeIfPresent(Double.self, forKey: .shadowWeight) ?? 0.65
        midtoneWeight = try c.decodeIfPresent(Double.self, forKey: .midtoneWeight) ?? 1.0
        highlightWeight = try c.decodeIfPresent(Double.self, forKey: .highlightWeight) ?? 0.25
        chromaticity = try c.decodeIfPresent(Double.self, forKey: .chromaticity) ?? 0.15
        seed = try c.decodeIfPresent(UInt32.self, forKey: .seed) ?? 42
    }
}

public enum UpscaleFactor: Int, Codable, Equatable, Sendable, CaseIterable {
    case x1 = 1
    case x2 = 2
    case x4 = 4
}

public enum PrintMediaType: String, Codable, Equatable, Sendable, CaseIterable {
    case glossy
    case matte
}

public enum OutputColorProfile: String, Codable, Equatable, Sendable, CaseIterable {
    case displayP3
    case sRGB
    case adobeRGB
}

public struct PrintIntentSettings: Codable, Equatable, Sendable {
    public var upscaleFactor: UpscaleFactor
    public var deSmartphone: Bool
    public var media: PrintMediaType
    public var colorProfile: OutputColorProfile

    public init(
        upscaleFactor: UpscaleFactor = .x1,
        deSmartphone: Bool = false,
        media: PrintMediaType = .matte,
        colorProfile: OutputColorProfile = .displayP3
    ) {
        self.upscaleFactor = upscaleFactor
        self.deSmartphone = deSmartphone
        self.media = media
        self.colorProfile = colorProfile
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        upscaleFactor = try c.decodeIfPresent(UpscaleFactor.self, forKey: .upscaleFactor) ?? .x1
        deSmartphone = try c.decodeIfPresent(Bool.self, forKey: .deSmartphone) ?? false
        media = try c.decodeIfPresent(PrintMediaType.self, forKey: .media) ?? .matte
        colorProfile = try c.decodeIfPresent(OutputColorProfile.self, forKey: .colorProfile) ?? .displayP3
    }
}

public struct PortraitDepthSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var aperture: Double
    public var focusPointX: Double
    public var focusPointY: Double

    public init(
        isEnabled: Bool = false,
        aperture: Double = 2.8,
        focusPointX: Double = 0.5,
        focusPointY: Double = 0.5
    ) {
        self.isEnabled = isEnabled
        self.aperture = aperture
        self.focusPointX = focusPointX
        self.focusPointY = focusPointY
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        aperture = try c.decodeIfPresent(Double.self, forKey: .aperture) ?? 2.8
        focusPointX = try c.decodeIfPresent(Double.self, forKey: .focusPointX) ?? 0.5
        focusPointY = try c.decodeIfPresent(Double.self, forKey: .focusPointY) ?? 0.5
    }
}

public enum DevelopSection: String, CaseIterable, Codable, Equatable, Sendable {
    case presets
    case straighten
    case geometry
    case portraitDepth
    case whiteBalance
    case tone
    case presence
    case toneCurve
    case hsl
    case colorGrading
    case filmGrain
    case masks
    case detail
    case vignette

    public var displayName: String {
        switch self {
        case .presets: return "Presets"
        case .straighten: return "Straighten"
        case .geometry: return "Crop & Geometry"
        case .portraitDepth: return "Portrait Depth"
        case .whiteBalance: return "White Balance"
        case .tone: return "Basic Tone"
        case .presence: return "Presence"
        case .toneCurve: return "Tone Curve"
        case .hsl: return "8-Band HSL"
        case .colorGrading: return "Color Grading"
        case .filmGrain: return "Film Grain"
        case .masks: return "Masks"
        case .detail: return "Detail"
        case .vignette: return "Vignette"
        }
    }

    public var actionKind: EditActionKind {
        switch self {
        case .presets: return .preset
        case .straighten: return .straighten
        case .geometry: return .geometry
        case .portraitDepth: return .portraitDepth
        case .whiteBalance: return .whiteBalance
        case .tone: return .tone
        case .presence: return .presence
        case .toneCurve: return .toneCurve
        case .hsl: return .hsl
        case .colorGrading: return .colorGrading
        case .filmGrain: return .filmGrain
        case .masks: return .mask
        case .detail: return .detail
        case .vignette: return .vignette
        }
    }
}

public struct SectionToggles: Codable, Equatable, Sendable {
    public var presets: Bool
    public var straighten: Bool
    public var geometry: Bool
    public var whiteBalance: Bool
    public var tone: Bool
    public var presence: Bool
    public var toneCurve: Bool
    public var hsl: Bool
    public var colorGrading: Bool
    public var filmGrain: Bool
    public var masks: Bool
    public var detail: Bool
    public var vignette: Bool

    public init(
        presets: Bool = true,
        straighten: Bool = true,
        geometry: Bool = true,
        whiteBalance: Bool = true,
        tone: Bool = true,
        presence: Bool = true,
        toneCurve: Bool = true,
        hsl: Bool = true,
        colorGrading: Bool = true,
        filmGrain: Bool = true,
        masks: Bool = true,
        detail: Bool = true,
        vignette: Bool = true
    ) {
        self.presets = presets
        self.straighten = straighten
        self.geometry = geometry
        self.whiteBalance = whiteBalance
        self.tone = tone
        self.presence = presence
        self.toneCurve = toneCurve
        self.hsl = hsl
        self.colorGrading = colorGrading
        self.filmGrain = filmGrain
        self.masks = masks
        self.detail = detail
        self.vignette = vignette
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        presets = try c.decodeIfPresent(Bool.self, forKey: .presets) ?? true
        straighten = try c.decodeIfPresent(Bool.self, forKey: .straighten) ?? true
        geometry = try c.decodeIfPresent(Bool.self, forKey: .geometry) ?? true
        whiteBalance = try c.decodeIfPresent(Bool.self, forKey: .whiteBalance) ?? true
        tone = try c.decodeIfPresent(Bool.self, forKey: .tone) ?? true
        presence = try c.decodeIfPresent(Bool.self, forKey: .presence) ?? true
        toneCurve = try c.decodeIfPresent(Bool.self, forKey: .toneCurve) ?? true
        hsl = try c.decodeIfPresent(Bool.self, forKey: .hsl) ?? true
        colorGrading = try c.decodeIfPresent(Bool.self, forKey: .colorGrading) ?? true
        filmGrain = try c.decodeIfPresent(Bool.self, forKey: .filmGrain) ?? true
        masks = try c.decodeIfPresent(Bool.self, forKey: .masks) ?? true
        detail = try c.decodeIfPresent(Bool.self, forKey: .detail) ?? true
        vignette = try c.decodeIfPresent(Bool.self, forKey: .vignette) ?? true
    }
}

public struct PresetLayerValues: Codable, Equatable, Sendable {
    public var wb: WhiteBalanceSettings
    public var tone: ToneSettings
    public var presence: PresenceSettings
    public var toneCurve: ToneCurveSettings
    public var hsl: HSLSettings
    public var colorGrading: ColorGradingSettings
    public var detail: DetailSettings
    public var vignette: VignetteSettings
    public var filmGrain: FilmGrainSettings

    public init(
        wb: WhiteBalanceSettings = WhiteBalanceSettings(),
        tone: ToneSettings = ToneSettings(),
        presence: PresenceSettings = PresenceSettings(),
        toneCurve: ToneCurveSettings = ToneCurveSettings(),
        hsl: HSLSettings = HSLSettings(),
        colorGrading: ColorGradingSettings = ColorGradingSettings(),
        detail: DetailSettings = DetailSettings(),
        vignette: VignetteSettings = VignetteSettings(),
        filmGrain: FilmGrainSettings = FilmGrainSettings()
    ) {
        self.wb = wb
        self.tone = tone
        self.presence = presence
        self.toneCurve = toneCurve
        self.hsl = hsl
        self.colorGrading = colorGrading
        self.detail = detail
        self.vignette = vignette
        self.filmGrain = filmGrain
    }

    public init(from recipe: EditRecipe) {
        self.wb = recipe.wb
        self.tone = recipe.tone
        self.presence = recipe.presence
        self.toneCurve = recipe.toneCurve
        self.hsl = recipe.hsl
        self.colorGrading = recipe.colorGrading
        self.detail = recipe.detail
        self.vignette = recipe.vignette
        self.filmGrain = recipe.filmGrain
    }

    public func apply(to recipe: inout EditRecipe) {
        recipe.wb = wb
        recipe.tone = tone
        recipe.presence = presence
        recipe.toneCurve = toneCurve
        recipe.hsl = hsl
        recipe.colorGrading = colorGrading
        recipe.detail = detail
        recipe.vignette = vignette
        recipe.filmGrain = filmGrain
    }
}

public struct AppliedPresetState: Codable, Equatable, Sendable {
    public var presetId: UUID
    public var presetName: String
    public var amount: Double
    public var base: PresetLayerValues
    public var target: PresetLayerValues

    public init(
        presetId: UUID,
        presetName: String,
        amount: Double = 1.0,
        base: PresetLayerValues,
        target: PresetLayerValues
    ) {
        self.presetId = presetId
        self.presetName = presetName
        self.amount = amount
        self.base = base
        self.target = target
    }
}

public struct EditRecipe: Codable, Equatable, Sendable {
    public var version: String
    public var wb: WhiteBalanceSettings
    public var tone: ToneSettings
    public var presence: PresenceSettings
    public var toneCurve: ToneCurveSettings
    public var hsl: HSLSettings
    public var colorGrading: ColorGradingSettings
    public var detail: DetailSettings
    public var geometry: GeometrySettings
    public var masks: [LocalMask]
    public var vignette: VignetteSettings
    public var filmGrain: FilmGrainSettings
    public var printIntent: PrintIntentSettings
    public var portraitDepth: PortraitDepthSettings
    public var enabledSections: SectionToggles
    public var appliedPreset: AppliedPresetState?

    public static let identity = EditRecipe()

    public init(
        version: String = DarkLabBuildInfo.recipeFormatVersion,
        wb: WhiteBalanceSettings = WhiteBalanceSettings(),
        tone: ToneSettings = ToneSettings(),
        presence: PresenceSettings = PresenceSettings(),
        toneCurve: ToneCurveSettings = ToneCurveSettings(),
        hsl: HSLSettings = HSLSettings(),
        colorGrading: ColorGradingSettings = ColorGradingSettings(),
        detail: DetailSettings = DetailSettings(),
        geometry: GeometrySettings = GeometrySettings(),
        masks: [LocalMask] = [],
        vignette: VignetteSettings = VignetteSettings(),
        filmGrain: FilmGrainSettings = FilmGrainSettings(),
        printIntent: PrintIntentSettings = PrintIntentSettings(),
        portraitDepth: PortraitDepthSettings = PortraitDepthSettings(),
        enabledSections: SectionToggles = SectionToggles(),
        appliedPreset: AppliedPresetState? = nil
    ) {
        self.version = version
        self.wb = wb
        self.tone = tone
        self.presence = presence
        self.toneCurve = toneCurve
        self.hsl = hsl
        self.colorGrading = colorGrading
        self.detail = detail
        self.geometry = geometry
        self.masks = masks
        self.vignette = vignette
        self.filmGrain = filmGrain
        self.printIntent = printIntent
        self.portraitDepth = portraitDepth
        self.enabledSections = enabledSections
        self.appliedPreset = appliedPreset
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(String.self, forKey: .version) ?? DarkLabBuildInfo.recipeFormatVersion
        wb = try c.decodeIfPresent(WhiteBalanceSettings.self, forKey: .wb) ?? WhiteBalanceSettings()
        tone = try c.decodeIfPresent(ToneSettings.self, forKey: .tone) ?? ToneSettings()
        presence = try c.decodeIfPresent(PresenceSettings.self, forKey: .presence) ?? PresenceSettings()
        toneCurve = try c.decodeIfPresent(ToneCurveSettings.self, forKey: .toneCurve) ?? ToneCurveSettings()
        hsl = try c.decodeIfPresent(HSLSettings.self, forKey: .hsl) ?? HSLSettings()
        colorGrading = try c.decodeIfPresent(ColorGradingSettings.self, forKey: .colorGrading) ?? ColorGradingSettings()
        detail = try c.decodeIfPresent(DetailSettings.self, forKey: .detail) ?? DetailSettings()
        geometry = try c.decodeIfPresent(GeometrySettings.self, forKey: .geometry) ?? GeometrySettings()
        masks = try c.decodeIfPresent([LocalMask].self, forKey: .masks) ?? []
        vignette = try c.decodeIfPresent(VignetteSettings.self, forKey: .vignette) ?? VignetteSettings()
        filmGrain = try c.decodeIfPresent(FilmGrainSettings.self, forKey: .filmGrain) ?? FilmGrainSettings()
        printIntent = try c.decodeIfPresent(PrintIntentSettings.self, forKey: .printIntent) ?? PrintIntentSettings()
        portraitDepth = try c.decodeIfPresent(PortraitDepthSettings.self, forKey: .portraitDepth) ?? PortraitDepthSettings()
        enabledSections = try c.decodeIfPresent(SectionToggles.self, forKey: .enabledSections) ?? SectionToggles()
        appliedPreset = try c.decodeIfPresent(AppliedPresetState.self, forKey: .appliedPreset)
    }

    public func isSectionEnabled(_ section: DevelopSection) -> Bool {
        switch section {
        case .presets: return enabledSections.presets
        case .straighten: return enabledSections.straighten
        case .geometry: return enabledSections.geometry
        case .portraitDepth: return portraitDepth.isEnabled
        case .whiteBalance: return enabledSections.whiteBalance
        case .tone: return enabledSections.tone
        case .presence: return enabledSections.presence
        case .toneCurve: return enabledSections.toneCurve
        case .hsl: return enabledSections.hsl
        case .colorGrading: return enabledSections.colorGrading
        case .filmGrain: return enabledSections.filmGrain
        case .masks: return enabledSections.masks
        case .detail: return enabledSections.detail
        case .vignette: return enabledSections.vignette
        }
    }

    public mutating func setSectionEnabled(_ section: DevelopSection, _ enabled: Bool) {
        switch section {
        case .presets: togglePresetsSection(enabled)
        case .straighten: enabledSections.straighten = enabled
        case .geometry: enabledSections.geometry = enabled
        case .portraitDepth: portraitDepth.isEnabled = enabled
        case .whiteBalance: enabledSections.whiteBalance = enabled
        case .tone: enabledSections.tone = enabled
        case .presence: enabledSections.presence = enabled
        case .toneCurve: enabledSections.toneCurve = enabled
        case .hsl: enabledSections.hsl = enabled
        case .colorGrading: enabledSections.colorGrading = enabled
        case .filmGrain: enabledSections.filmGrain = enabled
        case .masks: enabledSections.masks = enabled
        case .detail: enabledSections.detail = enabled
        case .vignette: enabledSections.vignette = enabled
        }
    }

    private mutating func togglePresetsSection(_ enabled: Bool) {
        enabledSections.presets = enabled
        guard let ap = appliedPreset else { return }
        let layer = enabled
            ? RecipeSync.blendPresetLayer(from: ap.base, to: ap.target, amount: ap.amount)
            : ap.base
        layer.apply(to: &self)
    }
}
