import DarkLabCore
import Foundation

public enum PhotoPermissionState: String, Equatable, Sendable {
    case notDetermined
    case authorized
    case limited
    case denied
    case restricted
}

public enum PhotoCollectionKind: String, Equatable, Sendable {
    case recents
    case favorites
    case bursts
    case smartAlbum
    case userAlbum
}

public struct PhotoCollectionItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let kind: PhotoCollectionKind
    public let assetCount: Int

    public init(id: String, title: String, kind: PhotoCollectionKind, assetCount: Int) {
        self.id = id
        self.title = title
        self.kind = kind
        self.assetCount = assetCount
    }
}

public struct PhotoAssetItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let filename: String
    public let creationDate: Date
    public let modificationDate: Date
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isFavorite: Bool
    public let isProRAW: Bool
    public let isHEIC: Bool
    public let isLivePhoto: Bool
    public let isInCloud: Bool
    public let hasDarkLabEdits: Bool
    public let localURL: URL?

    public init(
        id: String,
        filename: String,
        creationDate: Date = Date(),
        modificationDate: Date = Date(),
        pixelWidth: Int = 4032,
        pixelHeight: Int = 3024,
        isFavorite: Bool = false,
        isProRAW: Bool = false,
        isHEIC: Bool = true,
        isLivePhoto: Bool = false,
        isInCloud: Bool = false,
        hasDarkLabEdits: Bool = false,
        localURL: URL? = nil
    ) {
        self.id = id
        self.filename = filename
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.isFavorite = isFavorite
        self.isProRAW = isProRAW
        self.isHEIC = isHEIC
        self.isLivePhoto = isLivePhoto
        self.isInCloud = isInCloud
        self.hasDarkLabEdits = hasDarkLabEdits
        self.localURL = localURL
    }
}

public struct LoadedEditingSession: @unchecked Sendable {
    public let assetId: String
    public let displaySizeImageURL: URL?
    public let fullSizeImageURL: URL?
    public let recipe: EditRecipe
    public let document: AssetEditDocument
    public let hasExternalEdits: Bool
    public let editingInput: AnyObject?

    public init(
        assetId: String,
        displaySizeImageURL: URL?,
        fullSizeImageURL: URL?,
        recipe: EditRecipe,
        document: AssetEditDocument? = nil,
        hasExternalEdits: Bool,
        editingInput: AnyObject? = nil
    ) {
        self.assetId = assetId
        self.displaySizeImageURL = displaySizeImageURL
        self.fullSizeImageURL = fullSizeImageURL
        self.recipe = recipe
        self.document = document ?? AssetEditDocument.fromLegacyRecipe(recipe)
        self.hasExternalEdits = hasExternalEdits
        self.editingInput = editingInput
    }
}
