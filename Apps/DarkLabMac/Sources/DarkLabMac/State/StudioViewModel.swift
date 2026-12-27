import AppKit
@preconcurrency import CoreImage
import DarkLabAI
import DarkLabCore
import DarkLabPhotos
import DarkLabRender
import Foundation
import Observation

public enum LibrarySourceKind: Equatable, Sendable {
    case applePhotos(collectionId: String, title: String)
    case localFolder(URL)
    case demoShoot
}

public enum StudioWorkspaceMode: String, Equatable, Sendable {
    case library
    case develop
    case tether
}

public enum SaveExecutionMode: String, Equatable, Sendable {
    case updateNonDestructive
    case saveAsNewCopy
}

public enum SavePreference: String, Equatable, Sendable {
    case ask
    case updateNonDestructive
    case saveAsNewCopy
}

@MainActor
@Observable
public final class StudioViewModel {
    public var permissionState: PhotoPermissionState = .notDetermined
    public var collections: [PhotoCollectionItem] = []
    public var localFolders: [URL] = []
    public var activeSource: LibrarySourceKind = .demoShoot
    public var workspaceMode: StudioWorkspaceMode = .library

    public var assets: [PhotoAssetItem] = []
    public var selectedAssetIds: Set<String> = []
    public var activeAssetId: String?
    public private(set) var loadedAssetId: String?

    public var recipesByAssetId: [String: EditRecipe] = [:]
    public var historyByAssetId: [String: EditHistoryStack] = [:]
    public var snapshotsByAssetId: [String: [EditSnapshot]] = [:]
    public var cullResultsByAssetId: [String: CullResult] = [:]
    public var cullAnalyzedInputsByAssetId: [String: CullInput] = [:]
    public var lastCulledAssetIds: [String] = []
    public var libraryCullFilter: LibraryCullFilter = .all
    public var cullStrictnessMode: CullStrictnessMode {
        didSet {
            UserDefaults.standard.set(cullStrictnessMode.rawValue, forKey: Self.cullStrictnessModeKey)
        }
    }
    public var resolvedMasksByAssetId: [String: [UUID: CIImage]] = [:]
    public var thumbnails: [String: CGImage] = [:]

    public var activeOriginalCI: CIImage?
    public var activePreviewCI: CIImage?
    public var activeDepthDisparityCI: CIImage?
    public var renderedCI: CIImage?
    public var uncroppedRenderedCI: CIImage?
    public var renderRevision: Int = 0
    public var histogram: RGBHistogram = .empty
    public var showBeforeAfter = false
    public var splitPosition: Double = 0.5
    public var showClipping = false
    public var zoomActualSize = false
    public var isFitToWindow = true
    public var zoomScale: Double = 1.0
    public var panOffset: CGSize = .zero
    public var canvasViewSize: CGSize = .zero
    public var canvasBackingScale: Double = 2.0
    private var usesFullResRender = false
    public var isCropMode = false {
        didSet {
            if isCropMode {
                isStraightenMode = false
                isEyedropperActive = false
                isPickingPortraitFocus = false
            }
            if isCropMode && !activeRecipe.enabledSections.geometry {
                setSectionEnabled(.geometry, true)
            } else {
                reRenderActive()
            }
        }
    }
    public var isStraightenMode = false {
        didSet {
            if isStraightenMode {
                isCropMode = false
                isEyedropperActive = false
                isPickingPortraitFocus = false
            }
            if isStraightenMode && !activeRecipe.enabledSections.straighten {
                setSectionEnabled(.straighten, true)
            }
        }
    }
    public var isAdjustingStraightenSlider = false
    public var isEyedropperActive = false
    public var isPickingPortraitFocus = false
    public var isHoldingBefore = false
    public var showHistoryPanel = true
    public var hoveredRGB: SampledRGB?
    public var floatingHistogramOrigin: FloatingWindowOrigin?
    public var histogramPositionResetToken: Int = 0
    public var showHistogramWindow: Bool {
        didSet {
            UserDefaults.standard.set(showHistogramWindow, forKey: Self.showHistogramWindowKey)
        }
    }
    public var selectedMaskId: UUID?
    public var showMaskOverlay = false {
        didSet { reRenderActive() }
    }
    public var brushRadius: Double = 0.06
    public var brushErase = false
    public var activeMaskOverlayCI: CIImage?

    public var clipboardRecipe: EditRecipe?
    public var autoSyncEnabled = false
    public var isBusy = false
    public var statusBanner: String?

    public var showSmartCullSheet = false
    public var showToneMatchSheet = false
    public var showStyleMatchSheet = false
    public var showBatchCropSheet = false
    public var showPrintExportSheet = false
    public var showSelectivePasteSheet = false
    public var showBatchSaveSheet = false
    public var showModelPacksSheet = false
    public var showSaveOptionsSheet = false
    public var lastAutoSavedAt: Date?

    public var savePreference: SavePreference {
        didSet {
            UserDefaults.standard.set(savePreference.rawValue, forKey: Self.savePreferenceKey)
        }
    }

    public var developFilmstripHeight: Double {
        didSet {
            let clamped = DevelopFilmstripMath.clampHeight(developFilmstripHeight)
            if clamped != developFilmstripHeight { developFilmstripHeight = clamped }
            UserDefaults.standard.set(clamped, forKey: Self.developFilmstripHeightKey)
        }
    }

    public var libraryColumnsPerRow: Int {
        didSet {
            let clamped = LibraryGridLayoutMath.clampColumns(libraryColumnsPerRow)
            if clamped != libraryColumnsPerRow { libraryColumnsPerRow = clamped }
            UserDefaults.standard.set(clamped, forKey: Self.libraryColumnsKey)
        }
    }

    public var userPresets: [UserPreset] = []
    public var activePresetId: UUID?
    public var presetBaseRecipe: EditRecipe?
    public var presetTargetRecipe: EditRecipe?
    public var presetAmount: Double = 1.0
    public var batchSaveProgress: BatchSaveProgress?
    public var batchSaveSummary: BatchSaveSummary?

    private let presetStore: UserPresetStore
    private let editHistoryStore: EditHistoryStore?
    private let libraryChangeObserver: PhotoLibraryChangeObserving
    private static let savePreferenceKey = "darklab.v2.savePreference"
    private static let developFilmstripHeightKey = "darklab.v2.developFilmstripHeight"
    private static let libraryColumnsKey = "darklab.v2.libraryColumnsPerRow"
    private static let showHistogramWindowKey = "darklab.v2.showHistogramWindow"
    private static let histogramOriginXKey = "darklab.v2.floatingHistogramOriginX"
    private static let histogramOriginYKey = "darklab.v2.floatingHistogramOriginY"
    private static let cullStrictnessModeKey = "darklab.v2.cullStrictnessMode"

    private var activeSession: LoadedEditingSession?
    private let photoRepo: PhotoLibraryProviding
    private var loadingThumbnailIds: Set<String> = []
    private var histogramTask: Task<Void, Never>?
    private var libraryRefreshDebounceTask: Task<Void, Never>?
    private var historyDebounceTask: Task<Void, Never>?
    private var pendingHistoryAssetId: String?
    private var pendingHistoryLabel: String?
    private var pendingHistoryDetail: String?
    private var pendingHistoryKind: EditActionKind = .adjustment
    private var pendingHistoryRecipe: EditRecipe?

    public init(
        photoRepo: PhotoLibraryProviding = PhotoLibraryRepository.shared,
        presetStore: UserPresetStore = UserPresetStore(),
        editHistoryStore: EditHistoryStore? = try? EditHistoryStore(),
        libraryChangeObserver: PhotoLibraryChangeObserving = PhotoLibraryChangeMonitor(),
        screenLogicalWidth: Double? = nil
    ) {
        self.photoRepo = photoRepo
        self.presetStore = presetStore
        self.editHistoryStore = editHistoryStore
        self.libraryChangeObserver = libraryChangeObserver
        let rawPref = UserDefaults.standard.string(forKey: Self.savePreferenceKey) ?? ""
        self.savePreference = SavePreference(rawValue: rawPref) ?? .ask
        let savedFilmstrip = UserDefaults.standard.object(forKey: Self.developFilmstripHeightKey) as? Double
        self.developFilmstripHeight = DevelopFilmstripMath.clampHeight(savedFilmstrip ?? DevelopFilmstripMath.defaultHeight)
        let savedCols = UserDefaults.standard.object(forKey: Self.libraryColumnsKey) as? Int
        let width = screenLogicalWidth ?? Double(NSScreen.main?.frame.width ?? 1728)
        self.libraryColumnsPerRow = LibraryGridLayoutMath.clampColumns(savedCols ?? LibraryGridLayoutMath.defaultColumnsPerRow(screenLogicalWidth: width))
        let savedHist = UserDefaults.standard.object(forKey: Self.showHistogramWindowKey) as? Bool
        self.showHistogramWindow = savedHist ?? true
        let rawCullMode = UserDefaults.standard.string(forKey: Self.cullStrictnessModeKey) ?? ""
        self.cullStrictnessMode = CullStrictnessMode(rawValue: rawCullMode) ?? .strict
        if let hx = UserDefaults.standard.object(forKey: Self.histogramOriginXKey) as? Double,
           let hy = UserDefaults.standard.object(forKey: Self.histogramOriginYKey) as? Double {
            self.floatingHistogramOrigin = FloatingWindowOrigin(x: hx, y: hy)
        }
        self.localFolders = BookmarkStore.restoreFolders()
        self.libraryChangeObserver.onLibraryChanged = { [weak self] in
            Task { @MainActor in self?.scheduleApplePhotosRefresh() }
        }
    }

    public var activeAsset: PhotoAssetItem? {
        assets.first { $0.id == activeAssetId }
    }

    public var activeRecipe: EditRecipe {
        guard let id = activeAssetId else { return .identity }
        return recipesByAssetId[id] ?? .identity
    }

    public var activeHistoryStack: EditHistoryStack {
        guard let id = activeAssetId else { return EditHistoryStack(initial: .identity, label: "Original") }
        return historyByAssetId[id] ?? EditHistoryStack(initial: .identity, label: "Original")
    }

    public var canUndo: Bool { activeHistoryStack.canUndo }
    public var canRedo: Bool { activeHistoryStack.canRedo }
    public var undoLabel: String? { canUndo ? activeHistoryStack.entries[activeHistoryStack.cursor].label : nil }
    public var redoLabel: String? { canRedo ? activeHistoryStack.entries[activeHistoryStack.cursor + 1].label : nil }

    public var selectedAssets: [PhotoAssetItem] {
        let sel = assets.filter { selectedAssetIds.contains($0.id) }
        if !sel.isEmpty { return sel }
        if let active = activeAsset { return [active] }
        return Array(assets.prefix(4))
    }

    public var targetAssetsForAI: [PhotoAssetItem] {
        if workspaceMode == .develop && !autoSyncEnabled, let active = activeAsset {
            return [active]
        }
        var list = selectedAssets
        if let active = activeAsset, !list.contains(where: { $0.id == active.id }) {
            list.insert(active, at: 0)
        }
        return list
    }

    public var modifiedAssetIds: [String] {
        assets.filter { (recipesByAssetId[$0.id] ?? .identity) != .identity }.map(\.id)
    }

    public var cullTargetAssetsForSelection: [PhotoAssetItem] {
        assets.filter { selectedAssetIds.contains($0.id) }
    }

    public var filteredLibraryAssets: [PhotoAssetItem] {
        switch libraryCullFilter {
        case .all:
            return assets
        case .kept:
            return assets.filter { cullResultsByAssetId[$0.id]?.decision == .keep }
        case .rejected:
            return assets.filter { cullResultsByAssetId[$0.id]?.decision == .reject }
        }
    }

    public var cullSummary: CullSummary {
        CullSummary.summarize(Array(cullResultsByAssetId.values))
    }

    public func bootstrap() async {
        loadUserPresets()
        permissionState = photoRepo.authorizationState()
        if permissionState == .authorized || permissionState == .limited {
            libraryChangeObserver.start()
            collections = await photoRepo.fetchCollections()
            if let recents = collections.first {
                await selectSource(.applePhotos(collectionId: recents.id, title: recents.title))
                return
            }
        }
        await selectSource(.demoShoot)
    }

    public func requestPhotosPermission() async {
        permissionState = await photoRepo.requestAuthorization()
        if permissionState == .authorized || permissionState == .limited {
            libraryChangeObserver.start()
            collections = await photoRepo.fetchCollections()
            if let recents = collections.first {
                await selectSource(.applePhotos(collectionId: recents.id, title: recents.title))
            }
        }
    }

    public func scheduleApplePhotosRefresh() {
        libraryRefreshDebounceTask?.cancel()
        libraryRefreshDebounceTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await refreshActiveApplePhotosSource()
        }
    }

    public func refreshActiveApplePhotosSource() async {
        guard case .applePhotos(let cid, _) = activeSource,
              permissionState == .authorized || permissionState == .limited else { return }
        let newCollections = await photoRepo.fetchCollections()
        let newAssets = await photoRepo.fetchAssets(in: cid)
        if newCollections != collections { collections = newCollections }
        guard newAssets != assets else { return }
        evictStaleThumbnails(oldAssets: assets, newAssets: newAssets)
        assets = newAssets
        reconcileSelectionAfterRefresh(newAssets: newAssets)
    }

    private func evictStaleThumbnails(oldAssets: [PhotoAssetItem], newAssets: [PhotoAssetItem]) {
        let newById = Dictionary(uniqueKeysWithValues: newAssets.map { ($0.id, $0) })
        for old in oldAssets {
            if let updated = newById[old.id], updated.modificationDate == old.modificationDate { continue }
            thumbnails.removeValue(forKey: old.id)
        }
    }

    private func reconcileSelectionAfterRefresh(newAssets: [PhotoAssetItem]) {
        let validIds = Set(newAssets.map(\.id))
        if let active = activeAssetId, !validIds.contains(active) {
            activeAssetId = newAssets.first?.id
            loadedAssetId = nil
        } else if activeAssetId == nil {
            activeAssetId = newAssets.first?.id
        }
        let filtered = selectedAssetIds.intersection(validIds)
        selectedAssetIds = filtered.isEmpty ? (activeAssetId.map { [$0] } ?? []) : filtered
    }

    public func setDevelopFilmstripHeight(_ height: Double) {
        developFilmstripHeight = DevelopFilmstripMath.clampHeight(height)
    }

    public func resetDevelopFilmstripHeight() {
        developFilmstripHeight = DevelopFilmstripMath.defaultHeight
    }

    public func setLibraryColumnsPerRow(_ columns: Int) {
        libraryColumnsPerRow = LibraryGridLayoutMath.clampColumns(columns)
    }

    public func increaseLibraryThumbnailSize() {
        setLibraryColumnsPerRow(libraryColumnsPerRow - 1)
    }

    public func decreaseLibraryThumbnailSize() {
        setLibraryColumnsPerRow(libraryColumnsPerRow + 1)
    }

    public func openLocalFolderPanel() async {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? BookmarkStore.saveFolder(url)
        if !localFolders.contains(url) { localFolders.append(url) }
        await selectSource(.localFolder(url))
    }

    public func selectSource(_ source: LibrarySourceKind) async {
        activeSource = source
        clearCullResults()
        isBusy = true
        defer { isBusy = false }
        switch source {
        case .demoShoot:
            assets = SampleShootGenerator.ensureDemoShoot()
        case .localFolder(let url):
            assets = await Task.detached(priority: .userInitiated) {
                (try? LocalFolderSource.scan(folderURL: url)) ?? []
            }.value
        case .applePhotos(let cid, _):
            assets = await photoRepo.fetchAssets(in: cid)
        }
        selectedAssetIds = assets.first.map { [$0.id] } ?? []
        activeAssetId = assets.first?.id
        if case .demoShoot = source, let first = assets.first {
            await openAsset(first, enterDevelop: false)
        } else {
            loadedAssetId = nil
            activeOriginalCI = nil
            activePreviewCI = nil
            renderedCI = nil
        }
    }

    public func ensureThumbnail(for asset: PhotoAssetItem) async {
        if thumbnails[asset.id] != nil || loadingThumbnailIds.contains(asset.id) { return }
        loadingThumbnailIds.insert(asset.id)
        defer { loadingThumbnailIds.remove(asset.id) }
        if let url = asset.localURL {
            let cg: CGImage? = await Task.detached(priority: .utility) {
                guard let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else { return nil }
                let scale = min(1.0, 560.0 / max(ci.extent.width, ci.extent.height))
                let small = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                return MetalKernelLibrary.shared.ciContext.createCGImage(small, from: small.extent)
            }.value
            if let cg { thumbnails[asset.id] = cg }
        } else if let cg = await photoRepo.loadThumbnail(for: asset.id, targetSize: CGSize(width: 560, height: 560)) {
            thumbnails[asset.id] = cg
        }
    }

    public func openAsset(_ asset: PhotoAssetItem, enterDevelop: Bool = true) async {
        flushPendingHistory()
        hoveredRGB = nil
        activeAssetId = asset.id
        if enterDevelop {
            workspaceMode = .develop
            if !autoSyncEnabled || !selectedAssetIds.contains(asset.id) {
                selectedAssetIds = [asset.id]
            }
        }
        if loadedAssetId == asset.id, activePreviewCI != nil {
            reRenderActive()
            return
        }
        let storeDoc = try? editHistoryStore?.fetch(assetId: asset.id)
        if let url = asset.localURL {
            activeSession = nil
            let (orig, prev, disp, sidecarDoc) = await Task.detached(priority: .userInitiated) {
                let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true])
                let raster = Self.rasterizePreviewCG(from: ci)
                let disparity = PortraitDepthExtractor.extractDisparity(from: url)
                let sidecar = try? SidecarRecipeStore.loadDocument(for: url)
                return (ci, raster, disparity, sidecar)
            }.value
            activeOriginalCI = orig
            activePreviewCI = prev.map { CIImage(cgImage: $0) } ?? orig
            activeDepthDisparityCI = disp
            applyReconciledDocument(sourceDoc: sidecarDoc, storeDoc: storeDoc, for: asset.id)
        } else {
            if let session = try? await AssetEditingLoader.loadEditingSession(for: asset.id) {
                activeSession = session
                let fullURL = session.fullSizeImageURL
                let (orig, prev, disp) = await Task.detached(priority: .userInitiated) {
                    let ci = fullURL.flatMap { CIImage(contentsOf: $0, options: [.applyOrientationProperty: true]) }
                    let raster = Self.rasterizePreviewCG(from: ci)
                    let disparity = fullURL.flatMap { PortraitDepthExtractor.extractDisparity(from: $0) }
                    return (ci, raster, disparity)
                }.value
                activeOriginalCI = orig
                activePreviewCI = prev.map { CIImage(cgImage: $0) } ?? orig
                activeDepthDisparityCI = disp
                let sessionDoc: AssetEditDocument? = session.hasExternalEdits ? nil : session.document
                applyReconciledDocument(sourceDoc: sessionDoc, storeDoc: storeDoc, for: asset.id)
            } else {
                activeSession = nil
                activeOriginalCI = nil
                activePreviewCI = nil
                activeDepthDisparityCI = nil
                applyReconciledDocument(sourceDoc: nil, storeDoc: storeDoc, for: asset.id)
            }
            if activeOriginalCI == nil,
               let cg = await photoRepo.loadThumbnail(for: asset.id, targetSize: CGSize(width: 1600, height: 1600)) {
                let ci = CIImage(cgImage: cg)
                activeOriginalCI = ci
                activePreviewCI = ci
            }
        }
        loadedAssetId = asset.id
        syncPresetUIFromActiveRecipe()
        resolveMasksIfNeeded(for: asset.id)
        reRenderActive()
    }

    private func applyReconciledDocument(sourceDoc: AssetEditDocument?, storeDoc: AssetEditDocument?, for id: String) {
        if let resolved = Self.reconcileDocument(sourceDoc: sourceDoc, storeDoc: storeDoc) {
            if recipesByAssetId[id] == nil {
                recipesByAssetId[id] = resolved.history.current
            }
            if historyByAssetId[id] == nil {
                historyByAssetId[id] = resolved.history
            }
            if snapshotsByAssetId[id] == nil && !resolved.snapshots.isEmpty {
                snapshotsByAssetId[id] = resolved.snapshots
            }
            return
        }
        setInitialRecipe(recipesByAssetId[id] ?? .identity, for: id)
    }

    private static func reconcileDocument(sourceDoc: AssetEditDocument?, storeDoc: AssetEditDocument?) -> AssetEditDocument? {
        switch (sourceDoc, storeDoc) {
        case (.none, .none):
            return nil
        case (.some(let s), .none):
            return s
        case (.none, .some(let d)):
            return d
        case (.some(let s), .some(let d)):
            if d.recipe == s.recipe && d.history.entries.count >= s.history.entries.count {
                return d
            }
            return d.updatedAt >= s.updatedAt ? d : s
        }
    }

    private nonisolated static func rasterizePreviewCG(from image: CIImage?) -> CGImage? {
        guard let image else { return nil }
        let maxDim = max(image.extent.width, image.extent.height)
        let scaled: CIImage
        if maxDim > 1440 {
            let s = 1440.0 / maxDim
            scaled = image.transformed(by: CGAffineTransform(scaleX: s, y: s))
        } else {
            scaled = image
        }
        return MetalKernelLibrary.shared.ciContext.createCGImage(scaled, from: scaled.extent)
    }

    private func setInitialRecipe(_ recipe: EditRecipe, for id: String) {
        if recipesByAssetId[id] == nil {
            recipesByAssetId[id] = recipe
        }
        if historyByAssetId[id] == nil {
            var stack = EditHistoryStack(initial: .identity, label: "Original")
            if recipe != .identity {
                stack.push(recipe, label: "Saved Edits")
            }
            historyByAssetId[id] = stack
        }
    }

    public func currentDocument(for assetId: String) -> AssetEditDocument {
        let recipe = recipesByAssetId[assetId] ?? .identity
        let stack = historyByAssetId[assetId] ?? EditHistoryStack(initial: .identity, label: "Original")
        let snaps = snapshotsByAssetId[assetId] ?? []
        return AssetEditDocument(recipe: recipe, history: stack, snapshots: snaps, updatedAt: Date())
    }

    public func persistHistoryStep(for assetId: String) {
        guard let store = editHistoryStore else { return }
        let doc = currentDocument(for: assetId)
        try? store.upsert(assetId: assetId, document: doc)
        if let url = assets.first(where: { $0.id == assetId })?.localURL {
            try? SidecarRecipeStore.saveDocument(doc, for: url)
        }
        lastAutoSavedAt = doc.updatedAt
    }

    public func recordBatchEdit(
        for assetId: String,
        recipe: EditRecipe,
        label: String,
        detail: String? = nil,
        actionKind: EditActionKind = .adjustment
    ) {
        let prevGeo = recipesByAssetId[assetId]?.geometry
        let prevGeoEnabled = recipesByAssetId[assetId]?.enabledSections.geometry
        recipesByAssetId[assetId] = recipe
        if prevGeo != recipe.geometry || prevGeoEnabled != recipe.enabledSections.geometry {
            resolvedMasksByAssetId[assetId] = nil
        }
        var stack = historyByAssetId[assetId] ?? EditHistoryStack(initial: .identity, label: "Original")
        stack.push(recipe, label: label, detail: detail, actionKind: actionKind)
        historyByAssetId[assetId] = stack
        persistHistoryStep(for: assetId)
    }

    public func flushPendingHistory() {
        historyDebounceTask?.cancel()
        historyDebounceTask = nil
        guard let assetId = pendingHistoryAssetId,
              let label = pendingHistoryLabel,
              let recipe = pendingHistoryRecipe else { return }
        let detail = pendingHistoryDetail
        let kind = pendingHistoryKind
        pendingHistoryAssetId = nil
        pendingHistoryLabel = nil
        pendingHistoryDetail = nil
        pendingHistoryKind = .adjustment
        pendingHistoryRecipe = nil
        var stack = historyByAssetId[assetId] ?? EditHistoryStack(initial: .identity, label: "Original")
        stack.push(recipe, label: label, detail: detail, actionKind: kind)
        historyByAssetId[assetId] = stack
        persistHistoryStep(for: assetId)
    }

    public func previewRecipe(_ recipe: EditRecipe) {
        guard let id = activeAssetId else { return }
        if pendingHistoryAssetId != nil {
            flushPendingHistory()
        }
        let prev = recipesByAssetId[id]
        recipesByAssetId[id] = recipe
        if spatialStateChanged(from: prev, to: recipe) {
            resolvedMasksByAssetId[id] = nil
            resolveMasksIfNeeded(for: id)
        }
        reRenderActive()
    }

    public func commitRecipeAction(
        label: String,
        detail: String? = nil,
        actionKind: EditActionKind = .adjustment
    ) {
        guard let id = activeAssetId else { return }
        historyDebounceTask?.cancel()
        historyDebounceTask = nil
        pendingHistoryAssetId = nil
        pendingHistoryLabel = nil
        pendingHistoryDetail = nil
        pendingHistoryKind = .adjustment
        pendingHistoryRecipe = nil
        let recipe = activeRecipe
        var stack = historyByAssetId[id] ?? EditHistoryStack(initial: .identity, label: "Original")
        guard recipe != stack.current else { return }
        stack.push(recipe, label: label, detail: detail, actionKind: actionKind)
        historyByAssetId[id] = stack
        persistHistoryStep(for: id)
        if autoSyncEnabled {
            for targetId in selectedAssetIds where targetId != id {
                recordBatchEdit(for: targetId, recipe: recipe, label: label, detail: detail, actionKind: actionKind)
            }
        }
    }

    public func updateRecipe(
        _ recipe: EditRecipe,
        label: String = "Adjustment",
        detail: String? = nil,
        actionKind: EditActionKind = .adjustment,
        recordHistoryNow: Bool = false
    ) {
        guard let id = activeAssetId else { return }
        let prev = recipesByAssetId[id]
        recipesByAssetId[id] = recipe
        if spatialStateChanged(from: prev, to: recipe) {
            resolvedMasksByAssetId[id] = nil
            resolveMasksIfNeeded(for: id)
        }
        if recordHistoryNow {
            if pendingHistoryLabel != label || pendingHistoryAssetId != id {
                flushPendingHistory()
            } else {
                historyDebounceTask?.cancel()
                pendingHistoryAssetId = nil
                pendingHistoryLabel = nil
                pendingHistoryDetail = nil
                pendingHistoryKind = .adjustment
                pendingHistoryRecipe = nil
            }
            var stack = historyByAssetId[id] ?? EditHistoryStack(initial: .identity, label: "Original")
            stack.push(recipe, label: label, detail: detail, actionKind: actionKind)
            historyByAssetId[id] = stack
            persistHistoryStep(for: id)
        } else {
            if pendingHistoryLabel != label || pendingHistoryAssetId != id {
                flushPendingHistory()
            }
            pendingHistoryAssetId = id
            pendingHistoryLabel = label
            pendingHistoryDetail = detail
            pendingHistoryKind = actionKind
            pendingHistoryRecipe = recipe
            historyDebounceTask?.cancel()
            historyDebounceTask = Task {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                self.flushPendingHistory()
            }
        }
        if autoSyncEnabled {
            for targetId in selectedAssetIds where targetId != id {
                recordBatchEdit(for: targetId, recipe: recipe, label: label, detail: detail, actionKind: actionKind)
            }
        }
        reRenderActive()
    }

    public func setSectionEnabled(_ section: DevelopSection, _ enabled: Bool) {
        var r = activeRecipe
        guard r.isSectionEnabled(section) != enabled else { return }
        r.setSectionEnabled(section, enabled)
        if !enabled {
            if section == .geometry { isCropMode = false }
            if section == .straighten { isStraightenMode = false }
            if section == .whiteBalance { isEyedropperActive = false }
            if section == .portraitDepth { isPickingPortraitFocus = false }
        }
        updateRecipe(
            r,
            label: "\(enabled ? "Enable" : "Disable") \(section.displayName)",
            detail: enabled ? "On" : "Off",
            actionKind: section.actionKind,
            recordHistoryNow: true
        )
        if section == .presets { syncPresetUIFromActiveRecipe() }
    }

    public func addMask(_ kind: SemanticMaskKind, name: String) {
        guard let id = activeAssetId else { return }
        var r = activeRecipe
        r.enabledSections.masks = true
        let mask = LocalMask(kind: kind, name: name, exposure: 0.35)
        r.masks.append(mask)
        selectedMaskId = mask.id
        resolveSingleMask(mask, for: id, from: activePreviewCI ?? activeOriginalCI)
        updateRecipe(r, label: "Add \(name) Mask", recordHistoryNow: true)
    }

    public func removeMask(id maskId: UUID) {
        guard let assetId = activeAssetId else { return }
        var r = activeRecipe
        r.masks.removeAll { $0.id == maskId }
        resolvedMasksByAssetId[assetId]?[maskId] = nil
        if selectedMaskId == maskId { selectedMaskId = r.masks.first?.id }
        updateRecipe(r, label: "Remove Mask", recordHistoryNow: true)
    }

    public func updateMaskExposure(id maskId: UUID, exposure: Double) {
        updateMask(id: maskId, label: "Mask Exposure", recordHistoryNow: false) { $0.exposure = exposure }
    }

    public func updateMask(
        id maskId: UUID,
        label: String = "Mask Adjustment",
        recordHistoryNow: Bool = false,
        mutate: (inout LocalMask) -> Void
    ) {
        var r = activeRecipe
        guard let idx = r.masks.firstIndex(where: { $0.id == maskId }) else { return }
        mutate(&r.masks[idx])
        updateRecipe(r, label: label, recordHistoryNow: recordHistoryNow)
    }

    public func appendBrushStroke(maskId: UUID, stroke: MaskBrushStroke) {
        updateMask(id: maskId, label: "Brush Stroke", recordHistoryNow: true) { mask in
            mask.brushStrokes.append(stroke)
        }
    }

    public func toggleMaskInvert(id maskId: UUID) {
        updateMask(id: maskId, label: "Invert Mask", recordHistoryNow: true) { mask in
            mask.inverted.toggle()
        }
    }

    private func resolveMasksIfNeeded(for assetId: String) {
        let masks = recipesByAssetId[assetId]?.masks ?? []
        guard !masks.isEmpty, let src = activePreviewCI ?? activeOriginalCI else { return }
        for mask in masks where resolvedMasksByAssetId[assetId]?[mask.id] == nil {
            resolveSingleMask(mask, for: assetId, from: src)
        }
    }

    private func resolveSingleMask(_ mask: LocalMask, for assetId: String, from source: CIImage?) {
        guard mask.kind != .radialGradient && mask.kind != .linearGradient,
              let source else {
            return
        }
        let geoEnabled = recipesByAssetId[assetId]?.enabledSections.geometry ?? true
        let straightEnabled = recipesByAssetId[assetId]?.enabledSections.straighten ?? true
        let geometry = recipesByAssetId[assetId]?.geometry ?? GeometrySettings()
        let aligned = (geoEnabled || straightEnabled)
            ? GeometryStage.apply(source, geometry: geometry, applyStraighten: straightEnabled, applyCropAndTransform: geoEnabled)
            : source
        guard let cg = MetalKernelLibrary.shared.ciContext.createCGImage(aligned, from: aligned.extent),
              let generated = SemanticMaskGenerator.generateMask(for: mask.kind, in: cg) else {
            return
        }
        var dict = resolvedMasksByAssetId[assetId] ?? [:]
        dict[mask.id] = generated
        resolvedMasksByAssetId[assetId] = dict
    }

    public func reRenderActive() {
        guard let src = renderSourceForCurrentZoom() else {
            clearRenderedOutputs()
            return
        }
        usesFullResRender = (src === activeOriginalCI && activeOriginalCI != nil)
        let masks = activeAssetId.flatMap { resolvedMasksByAssetId[$0] } ?? [:]
        let out = RenderPipeline.render(src, recipe: activeRecipe, resolvedMasks: masks, depthDisparity: activeDepthDisparityCI, interactivePreview: true)
        renderedCI = out
        updateMaskOverlayAndUncropped(src: src, masks: masks, out: out)
        renderRevision &+= 1
        scheduleHistogramUpdate(for: out)
    }

    private func clearRenderedOutputs() {
        renderedCI = nil
        uncroppedRenderedCI = nil
        activeMaskOverlayCI = nil
        histogram = .empty
        hoveredRGB = nil
        usesFullResRender = false
        renderRevision &+= 1
    }

    public func toggleHistogramWindow() {
        showHistogramWindow.toggle()
    }

    public func setFloatingHistogramOrigin(_ origin: FloatingWindowOrigin) {
        floatingHistogramOrigin = origin
        UserDefaults.standard.set(origin.x, forKey: Self.histogramOriginXKey)
        UserDefaults.standard.set(origin.y, forKey: Self.histogramOriginYKey)
    }

    public func resetFloatingHistogramPosition() {
        floatingHistogramOrigin = nil
        UserDefaults.standard.removeObject(forKey: Self.histogramOriginXKey)
        UserDefaults.standard.removeObject(forKey: Self.histogramOriginYKey)
        histogramPositionResetToken &+= 1
    }

    private func renderSourceForCurrentZoom() -> CIImage? {
        shouldUseFullResRender() ? (activeOriginalCI ?? activePreviewCI) : (activePreviewCI ?? activeOriginalCI)
    }

    private func updateMaskOverlayAndUncropped(src: CIImage, masks: [UUID: CIImage], out: CIImage) {
        if showMaskOverlay && activeRecipe.enabledSections.masks,
           let selId = selectedMaskId ?? activeRecipe.masks.first?.id,
           let mask = activeRecipe.masks.first(where: { $0.id == selId }) {
            activeMaskOverlayCI = MaskCompositeStage.redOverlay(for: mask, resolvedMasks: masks, extent: out.extent)
        } else {
            activeMaskOverlayCI = nil
        }
        if isCropMode {
            var uncropped = activeRecipe
            uncropped.geometry.cropRect = .full
            uncroppedRenderedCI = RenderPipeline.render(src, recipe: uncropped, resolvedMasks: masks, depthDisparity: activeDepthDisparityCI, interactivePreview: true)
        } else {
            uncroppedRenderedCI = nil
        }
    }

    public func updateCanvasMetrics(viewSize: CGSize, backingScale: Double) {
        let s = max(backingScale, 1.0)
        if abs(canvasViewSize.width - viewSize.width) > 0.5 || abs(canvasViewSize.height - viewSize.height) > 0.5 {
            canvasViewSize = viewSize
        }
        if abs(canvasBackingScale - s) > 0.01 { canvasBackingScale = s }
    }

    public var logicalDisplayedImageSize: CGSize {
        let displayed = isCropMode ? (uncroppedRenderedCI ?? renderedCI) : renderedCI
        let renderedSize = displayed?.extent.size ?? activePreviewCI?.extent.size ?? activeOriginalCI?.extent.size ?? .zero
        let previewSize = usesFullResRender ? activeOriginalCI?.extent.size : activePreviewCI?.extent.size
        return CanvasViewportMath.logicalPixelSize(
            renderedSize: renderedSize,
            previewSourceSize: previewSize,
            originalSourceSize: activeOriginalCI?.extent.size
        )
    }

    public var effectiveZoomScale: Double {
        guard isFitToWindow else { return zoomScale }
        let fit = CanvasViewportMath.fitZoomScale(imageSize: logicalDisplayedImageSize, viewSize: canvasViewSize, backingScale: canvasBackingScale)
        return fit > 0 ? fit : 1.0
    }

    private func shouldUseFullResRender() -> Bool {
        guard !isFitToWindow, let orig = activeOriginalCI else { return false }
        let origMax = max(orig.extent.width, orig.extent.height)
        let prevMax = activePreviewCI.map { max($0.extent.width, $0.extent.height) } ?? origMax
        let ratio = origMax > 0 ? prevMax / origMax : 1.0
        return zoomScale > ratio
    }

    public func setZoom(_ scale: Double) {
        isFitToWindow = false
        zoomScale = CanvasViewportMath.clampZoom(scale)
        zoomActualSize = abs(zoomScale - 1.0) < 0.01
        panOffset = CanvasViewportMath.clampPan(offset: panOffset, imageSize: logicalDisplayedImageSize, viewSize: canvasViewSize, scale: zoomScale, backingScale: canvasBackingScale)
        if shouldUseFullResRender() != usesFullResRender { reRenderActive() }
    }

    public func zoomFit() {
        isFitToWindow = true
        zoomScale = 1.0
        panOffset = .zero
        zoomActualSize = false
        if shouldUseFullResRender() != usesFullResRender { reRenderActive() }
    }

    public func zoom100() {
        isFitToWindow = false
        zoomScale = 1.0
        panOffset = .zero
        zoomActualSize = true
        if shouldUseFullResRender() != usesFullResRender { reRenderActive() }
    }

    public func zoomIn() {
        setZoom(CanvasViewportMath.nextZoomStep(after: effectiveZoomScale))
    }

    public func zoomOut() {
        let prev = CanvasViewportMath.previousZoomStep(before: effectiveZoomScale)
        let fit = CanvasViewportMath.fitZoomScale(imageSize: logicalDisplayedImageSize, viewSize: canvasViewSize, backingScale: canvasBackingScale)
        if !isFitToWindow, fit > 0, prev <= fit * 1.02 { zoomFit() } else { setZoom(prev) }
    }

    public func applyEyedropper(at normalizedPoint: CGPoint) {
        guard let src = renderedCI ?? activePreviewCI ?? activeOriginalCI,
              let rgb = PixelColorSampler.sampleSRGB(from: src, normalizedPoint: normalizedPoint) else { return }
        var r = activeRecipe
        r.enabledSections.whiteBalance = true
        r.wb = WhiteBalanceSampler.solveTempTint(r: rgb.0, g: rgb.1, b: rgb.2, current: r.wb)
        isEyedropperActive = false
        updateRecipe(
            r,
            label: "WB Eyedropper",
            detail: "\(Int(r.wb.temp)) K",
            actionKind: .whiteBalance,
            recordHistoryNow: true
        )
        statusBanner = "WB Eyedropper: \(Int(r.wb.temp)) K, Tint \(Int(r.wb.tint))"
    }

    public func rotate90(clockwise: Bool) {
        var r = activeRecipe
        r.enabledSections.geometry = true
        let delta = clockwise ? 90 : 270
        r.geometry.rotation90 = (r.geometry.rotation90 + delta) % 360
        updateRecipe(r, label: clockwise ? "Rotate Right" : "Rotate Left", recordHistoryNow: true)
    }

    public func flipHorizontal() {
        var r = activeRecipe
        r.enabledSections.geometry = true
        r.geometry.flipHorizontal.toggle()
        updateRecipe(r, label: "Flip Horizontal", recordHistoryNow: true)
    }

    public func flipVertical() {
        var r = activeRecipe
        r.enabledSections.geometry = true
        r.geometry.flipVertical.toggle()
        updateRecipe(r, label: "Flip Vertical", recordHistoryNow: true)
    }

    public func resetGeometry() {
        var r = activeRecipe
        r.enabledSections.geometry = true
        let keepAngle = r.geometry.straightenAngle
        r.geometry = GeometrySettings(straightenAngle: keepAngle)
        updateRecipe(r, label: "Reset Crop & Geometry", recordHistoryNow: true)
    }

    public func setStraightenAngle(_ degrees: Double, commit: Bool, label: String = "Straighten") {
        var r = activeRecipe
        r.enabledSections.straighten = true
        r.geometry.straightenAngle = StraightenMath.roundTenth(StraightenMath.clampAngle(degrees))
        let detail = String(format: "%+.1f°", r.geometry.straightenAngle)
        if commit {
            updateRecipe(r, label: label, detail: detail, actionKind: .straighten, recordHistoryNow: true)
        } else {
            previewRecipe(r)
        }
    }

    public func nudgeStraighten(by delta: Double) {
        setStraightenAngle(activeRecipe.geometry.straightenAngle + delta, commit: true)
    }

    public func applyStraightenReferenceLine(from start: CGPoint, to end: CGPoint) {
        guard let delta = StraightenMath.referenceLineDeltaDegrees(from: start, to: end) else { return }
        let next = StraightenMath.combinedAngle(current: activeRecipe.geometry.straightenAngle, delta: delta)
        setStraightenAngle(next, commit: true, label: "Level Horizon")
    }

    public func runAutoStraighten() async {
        guard let asset = activeAsset, let cg = await loadUnstraightenedCGImage(for: asset) else { return }
        guard let angle = HorizonStraightenDetector.detectAngle(in: cg) else {
            statusBanner = "No clear horizon detected; adjust Straighten manually."
            return
        }
        setStraightenAngle(angle, commit: true, label: "Auto Straighten")
        statusBanner = String(format: "Auto Straighten: %+.1f°", angle)
    }

    public func resetStraighten() {
        var r = activeRecipe
        r.enabledSections.straighten = true
        r.geometry.straightenAngle = 0
        updateRecipe(r, label: "Reset Straighten", detail: "0.0°", actionKind: .straighten, recordHistoryNow: true)
    }

    private func loadUnstraightenedCGImage(for asset: PhotoAssetItem) async -> CGImage? {
        guard let baseCI = await loadBaseCIImage(for: asset) else { return nil }
        var recipe = recipesByAssetId[asset.id] ?? .identity
        recipe.enabledSections.straighten = false
        let rendered = RenderPipeline.render(baseCI, recipe: recipe, interactivePreview: true)
        return MetalKernelLibrary.shared.ciContext.createCGImage(rendered, from: rendered.extent)
    }

    private func spatialStateChanged(from old: EditRecipe?, to new: EditRecipe) -> Bool {
        old?.geometry != new.geometry
            || old?.enabledSections.geometry != new.enabledSections.geometry
            || old?.enabledSections.straighten != new.enabledSections.straighten
    }

    private func scheduleHistogramUpdate(for image: CIImage) {
        histogramTask?.cancel()
        let targetImage = image
        histogramTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            let computed = HistogramCalculator.compute(targetImage)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.histogram = computed
            }
        }
    }

    public func setPortraitFocusPoint(_ normalized: CGPoint, recordHistoryNow: Bool = true) {
        var r = activeRecipe
        r.portraitDepth.isEnabled = true
        r.portraitDepth.focusPointX = min(max(Double(normalized.x), 0), 1)
        r.portraitDepth.focusPointY = min(max(Double(normalized.y), 0), 1)
        if recordHistoryNow { isPickingPortraitFocus = false }
        updateRecipe(r, label: "Portrait Focus", recordHistoryNow: recordHistoryNow)
    }

    public func undo() {
        flushPendingHistory()
        guard let id = activeAssetId, var stack = historyByAssetId[id], let prev = stack.undo() else { return }
        let old = recipesByAssetId[id]
        historyByAssetId[id] = stack
        recipesByAssetId[id] = prev
        if spatialStateChanged(from: old, to: prev) { resolvedMasksByAssetId[id] = nil }
        syncPresetUIFromActiveRecipe()
        persistHistoryStep(for: id)
        resolveMasksIfNeeded(for: id)
        reRenderActive()
    }

    public func redo() {
        flushPendingHistory()
        guard let id = activeAssetId, var stack = historyByAssetId[id], let next = stack.redo() else { return }
        let old = recipesByAssetId[id]
        historyByAssetId[id] = stack
        recipesByAssetId[id] = next
        if spatialStateChanged(from: old, to: next) { resolvedMasksByAssetId[id] = nil }
        syncPresetUIFromActiveRecipe()
        persistHistoryStep(for: id)
        resolveMasksIfNeeded(for: id)
        reRenderActive()
    }

    public func resetActiveRecipe() {
        if let id = activeAssetId {
            resolvedMasksByAssetId[id] = nil
        }
        updateRecipe(.identity, label: "Reset", recordHistoryNow: true)
        syncPresetUIFromActiveRecipe()
    }

    public func copyActiveRecipe() {
        clipboardRecipe = activeRecipe
        statusBanner = "Copied adjustments from \(activeAsset?.filename ?? "photo")"
    }

    public func pasteToSelection() {
        guard let clip = clipboardRecipe else { return }
        for asset in selectedAssets {
            recordBatchEdit(for: asset.id, recipe: clip, label: "Paste Adjustments")
        }
        reRenderActive()
        statusBanner = "Pasted adjustments to \(selectedAssets.count) photo(s)"
    }

    public func pasteSelectedGroups(_ groups: Set<RecipeGroup>) {
        guard let clip = clipboardRecipe, !groups.isEmpty else { return }
        for asset in selectedAssets {
            let current = recipesByAssetId[asset.id] ?? .identity
            let updated = RecipeSync.apply(groups: groups, from: clip, to: current)
            recordBatchEdit(for: asset.id, recipe: updated, label: "Selective Paste")
        }
        reRenderActive()
        statusBanner = "Pasted \(groups.count) group(s) to \(selectedAssets.count) photo(s)"
    }

    public func loadUserPresets() {
        userPresets = UserPresetStore.builtInPresets + presetStore.loadUserPresets()
    }

    public func saveCurrentAsPreset(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let preset = UserPreset(name: trimmed, category: "Custom", isBuiltIn: false, recipe: activeRecipe)
        userPresets.append(preset)
        try? presetStore.saveUserPresets(userPresets)
        activePresetId = preset.id
        presetBaseRecipe = activeRecipe
        presetAmount = 1.0
        statusBanner = "Saved preset '\(trimmed)'"
    }

    public func deletePreset(id: UUID) {
        userPresets.removeAll { $0.id == id && !$0.isBuiltIn }
        try? presetStore.saveUserPresets(userPresets)
        if activePresetId == id { activePresetId = nil }
    }

    public func applyPreset(_ preset: UserPreset) {
        let base = activeRecipe
        var composed = RecipeSync.applyPreset(preset.recipe, onto: base)
        composed.enabledSections.presets = true
        composed.appliedPreset = AppliedPresetState(
            presetId: preset.id,
            presetName: preset.name,
            amount: 1.0,
            base: PresetLayerValues(from: base),
            target: PresetLayerValues(from: composed)
        )
        activePresetId = preset.id
        presetBaseRecipe = base
        presetTargetRecipe = composed
        presetAmount = 1.0
        updateRecipe(composed, label: "Preset: \(preset.name)", detail: "100%", actionKind: .preset, recordHistoryNow: true)
    }

    public func updatePresetAmount(_ amount: Double) {
        let clamped = min(max(amount, 0), 1)
        presetAmount = clamped
        if var ap = activeRecipe.appliedPreset {
            var r = activeRecipe
            ap.amount = clamped
            r.appliedPreset = ap
            r.enabledSections.presets = true
            RecipeSync.blendPresetLayer(from: ap.base, to: ap.target, amount: clamped).apply(to: &r)
            previewRecipe(r)
            return
        }
        guard let base = presetBaseRecipe, let target = presetTargetRecipe else { return }
        let blended = RecipeSync.blend(from: base, to: target, amount: clamped)
        previewRecipe(blended)
    }

    private func syncPresetUIFromActiveRecipe() {
        if let ap = activeRecipe.appliedPreset {
            activePresetId = ap.presetId
            presetAmount = ap.amount
        } else if activeRecipe == .identity {
            activePresetId = nil
            presetAmount = 1.0
        }
    }

    public func commitPresetAmount() {
        guard let id = activePresetId,
              let preset = userPresets.first(where: { $0.id == id }) else { return }
        commitRecipeAction(label: "Preset: \(preset.name)", detail: "\(Int(presetAmount * 100))%", actionKind: .preset)
    }

    public func jumpToHistory(index: Int) {
        flushPendingHistory()
        guard let id = activeAssetId, var stack = historyByAssetId[id],
              let recipe = stack.jump(to: index) else { return }
        let old = recipesByAssetId[id]
        historyByAssetId[id] = stack
        recipesByAssetId[id] = recipe
        if spatialStateChanged(from: old, to: recipe) { resolvedMasksByAssetId[id] = nil }
        syncPresetUIFromActiveRecipe()
        persistHistoryStep(for: id)
        resolveMasksIfNeeded(for: id)
        reRenderActive()
    }

    public func createSnapshot(name: String) {
        guard let id = activeAssetId else { return }
        flushPendingHistory()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapName = trimmed.isEmpty ? "Snapshot \((snapshotsByAssetId[id]?.count ?? 0) + 1)" : trimmed
        let snap = EditSnapshot(name: snapName, recipe: activeRecipe)
        var list = snapshotsByAssetId[id] ?? []
        list.append(snap)
        snapshotsByAssetId[id] = list
        persistHistoryStep(for: id)
        statusBanner = "Created snapshot '\(snapName)'"
    }

    public func restoreSnapshot(_ snapshot: EditSnapshot) {
        updateRecipe(snapshot.recipe, label: "Snapshot: \(snapshot.name)", recordHistoryNow: true)
        syncPresetUIFromActiveRecipe()
    }

    public func deleteSnapshot(id snapId: UUID) {
        guard let id = activeAssetId else { return }
        snapshotsByAssetId[id]?.removeAll { $0.id == snapId }
        persistHistoryStep(for: id)
    }

    public func requestSaveActive() {
        switch savePreference {
        case .ask:
            showSaveOptionsSheet = true
        case .updateNonDestructive:
            Task { await saveActive(mode: .updateNonDestructive) }
        case .saveAsNewCopy:
            Task { await saveActive(mode: .saveAsNewCopy) }
        }
    }

    public func saveActive(mode: SaveExecutionMode = .updateNonDestructive) async {
        guard let asset = activeAsset else { return }
        flushPendingHistory()
        let recipe = activeRecipe
        let doc = currentDocument(for: asset.id)
        try? editHistoryStore?.upsert(assetId: asset.id, document: doc)
        lastAutoSavedAt = doc.updatedAt
        if let url = asset.localURL {
            do {
                try SidecarRecipeStore.saveDocument(doc, for: url)
                if mode == .saveAsNewCopy {
                    let outURL = SidecarRecipeStore.uniqueEditedCopyURL(for: url, fileExtension: "jpg")
                    let src = activeOriginalCI ?? activePreviewCI
                    if let src {
                        let masks = resolvedMasksByAssetId[asset.id] ?? [:]
                        let rendered = RenderPipeline.render(src, recipe: recipe, resolvedMasks: masks, depthDisparity: activeDepthDisparityCI)
                        let finalImg = recipe.printIntent.upscaleFactor != .x1
                            ? TiledSuperResEngine.upscale(rendered, scale: recipe.printIntent.upscaleFactor, deSmartphone: recipe.printIntent.deSmartphone)
                            : rendered
                        try PrintExporter.export(finalImg, recipe: .identity, format: .jpeg, to: outURL)
                    }
                    statusBanner = "Saved new copy \(outURL.lastPathComponent) (original preserved)"
                } else if recipe.printIntent.upscaleFactor != .x1, let orig = activeOriginalCI {
                    let masks = resolvedMasksByAssetId[asset.id] ?? [:]
                    let rendered = RenderPipeline.render(orig, recipe: recipe, resolvedMasks: masks, depthDisparity: activeDepthDisparityCI)
                    let upscaled = TiledSuperResEngine.upscale(rendered, scale: recipe.printIntent.upscaleFactor, deSmartphone: recipe.printIntent.deSmartphone)
                    let outURL = url.deletingPathExtension().appendingPathExtension("upscaled-\(recipe.printIntent.upscaleFactor.rawValue)x.jpg")
                    try PrintExporter.export(upscaled, recipe: .identity, format: .jpeg, to: outURL)
                    statusBanner = "Saved history & \(recipe.printIntent.upscaleFactor.rawValue)x image for \(asset.filename)"
                } else {
                    statusBanner = "Saved non-destructive edits & history for \(asset.filename)"
                }
            } catch {
                statusBanner = "Sidecar save failed: \(error.localizedDescription)"
            }
            return
        }
        guard let orig = activeOriginalCI else {
            statusBanner = "No active image data to save."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let masks = resolvedMasksByAssetId[asset.id] ?? [:]
            let jpeg: Data
            if recipe.printIntent.upscaleFactor != .x1 {
                let rendered = RenderPipeline.render(orig, recipe: recipe, resolvedMasks: masks, depthDisparity: activeDepthDisparityCI)
                let upscaled = TiledSuperResEngine.upscale(rendered, scale: recipe.printIntent.upscaleFactor, deSmartphone: recipe.printIntent.deSmartphone)
                jpeg = try PrintExporter.renderData(upscaled, recipe: .identity, format: .jpeg, quality: 0.94)
            } else {
                jpeg = try PrintExporter.renderData(orig, recipe: recipe, format: .jpeg, quality: 0.94, resolvedMasks: masks)
            }
            if mode == .saveAsNewCopy {
                _ = try await PhotoLibraryAssetSaver.saveImageData(jpeg, fileExtension: "jpg", albumName: "")
                statusBanner = "Saved new photo copy to Apple Photos (original untouched)"
            } else {
                guard let session = activeSession else {
                    statusBanner = "No active Apple Photos editing session."
                    return
                }
                try await AssetEditingSaver.shared.commitDocument(session: session, renderedJPEGData: jpeg, document: doc)
                activeSession = try? await AssetEditingLoader.loadEditingSession(for: asset.id)
                statusBanner = "Updated \(asset.filename) in Apple Photos (original preserved)"
            }
        } catch {
            statusBanner = "Apple Photos save failed: \(error.localizedDescription)"
        }
    }

    public func saveAllModified() async {
        let targets = assets.filter { (recipesByAssetId[$0.id] ?? .identity) != .identity }
        guard !targets.isEmpty else {
            batchSaveSummary = BatchSaveSummary(succeededIds: [], failedIds: [:])
            statusBanner = "No modified photos to save."
            return
        }
        showBatchSaveSheet = true
        batchSaveSummary = nil
        batchSaveProgress = BatchSaveProgress(completed: 0, total: targets.count)
        let summary = await executeBatchSave(targets: targets)
        batchSaveSummary = summary
        statusBanner = "Batch saved \(summary.succeededIds.count)/\(targets.count) photo(s)"
    }

    private func executeBatchSave(targets: [PhotoAssetItem]) async -> BatchSaveSummary {
        flushPendingHistory()
        var succeeded: [String] = []
        var failed: [String: String] = [:]
        var photoItems: [BatchSaveItem] = []
        for (idx, asset) in targets.enumerated() {
            let recipe = recipesByAssetId[asset.id] ?? .identity
            let doc = currentDocument(for: asset.id)
            try? editHistoryStore?.upsert(assetId: asset.id, document: doc)
            if let url = asset.localURL {
                do {
                    try SidecarRecipeStore.saveDocument(doc, for: url)
                    succeeded.append(asset.id)
                } catch {
                    failed[asset.id] = error.localizedDescription
                }
            } else if let session = try? await AssetEditingLoader.loadEditingSession(for: asset.id),
                      let fullURL = session.fullSizeImageURL,
                      let orig = CIImage(contentsOf: fullURL, options: [.applyOrientationProperty: true]),
                      let jpeg = try? PrintExporter.renderData(orig, recipe: recipe, format: .jpeg, quality: 0.94) {
                photoItems.append(BatchSaveItem(session: session, renderedData: jpeg, recipe: recipe, document: doc))
            } else {
                failed[asset.id] = "Unable to load Apple Photos editing session"
            }
            batchSaveProgress = BatchSaveProgress(completed: idx + 1, total: targets.count)
        }
        if !photoItems.isEmpty {
            let pkSummary = await BatchSaveCoordinator.run(items: photoItems)
            succeeded.append(contentsOf: pkSummary.succeededIds)
            for (k, v) in pkSummary.failedIds { failed[k] = v }
        }
        return BatchSaveSummary(succeededIds: succeeded, failedIds: failed)
    }

    public func runAIAutoDevelopOnSelection(naturalCamera: Bool = true) async {
        isBusy = true
        defer { isBusy = false }
        let targets = targetAssetsForAI
        var appliedCount = 0
        for asset in targets {
            if let cg = await loadCGImage(for: asset) {
                let stats = SceneStatsExtractor.extract(from: cg)
                let base = recipesByAssetId[asset.id] ?? .identity
                var solved = AIAutoDevelopSolver.solve(stats: stats, baseRecipe: base, naturalCamera: naturalCamera, strength: 1.0)
                solved.enabledSections.whiteBalance = true
                solved.enabledSections.tone = true
                recordBatchEdit(
                    for: asset.id,
                    recipe: solved,
                    label: "AI Auto-Develop",
                    detail: naturalCamera ? "Natural" : "Standard",
                    actionKind: .aiAutoDevelop
                )
                appliedCount += 1
            }
        }
        reRenderActive()
        if appliedCount > 0 {
            statusBanner = "AI Auto-Develop applied to \(appliedCount) photo(s)"
        } else {
            statusBanner = "AI Auto-Develop could not load image data for selection."
        }
    }

    public func runAIWhiteBalanceOnSelection() async {
        isBusy = true
        defer { isBusy = false }
        var appliedCount = 0
        for asset in targetAssetsForAI {
            if let cg = await loadCGImage(for: asset) {
                let stats = SceneStatsExtractor.extract(from: cg)
                let base = recipesByAssetId[asset.id] ?? .identity
                var solved = AIAutoDevelopSolver.solveWhiteBalance(stats: stats, baseRecipe: base)
                solved.enabledSections.whiteBalance = true
                recordBatchEdit(
                    for: asset.id,
                    recipe: solved,
                    label: "AI White Balance",
                    detail: "\(Int(solved.wb.temp)) K",
                    actionKind: .whiteBalance
                )
                appliedCount += 1
            }
        }
        reRenderActive()
        statusBanner = appliedCount > 0 ? "AI White Balance applied to \(appliedCount) photo(s)" : "AI White Balance could not load image data."
    }

    public func runAIBasicToneOnSelection() async {
        isBusy = true
        defer { isBusy = false }
        var appliedCount = 0
        for asset in targetAssetsForAI {
            if let cg = await loadCGImage(for: asset) {
                let stats = SceneStatsExtractor.extract(from: cg)
                let base = recipesByAssetId[asset.id] ?? .identity
                var solved = AIAutoDevelopSolver.solveBasicTone(stats: stats, baseRecipe: base)
                solved.enabledSections.tone = true
                recordBatchEdit(
                    for: asset.id,
                    recipe: solved,
                    label: "AI Basic Tone",
                    detail: String(format: "%+.2f EV", solved.tone.exposure),
                    actionKind: .tone
                )
                appliedCount += 1
            }
        }
        reRenderActive()
        statusBanner = appliedCount > 0 ? "AI Basic Tone applied to \(appliedCount) photo(s)" : "AI Basic Tone could not load image data."
    }

    public func loadCurrentRenderedCGImage(for asset: PhotoAssetItem, includeCrop: Bool = true) async -> CGImage? {
        guard let baseCI = await loadBaseCIImage(for: asset) else { return nil }
        var recipe = recipesByAssetId[asset.id] ?? .identity
        if !includeCrop { recipe.geometry.cropRect = .full }
        let masks = resolvedMasksByAssetId[asset.id] ?? [:]
        let depth = asset.id == activeAssetId ? activeDepthDisparityCI : nil
        let rendered = RenderPipeline.render(baseCI, recipe: recipe, resolvedMasks: masks, depthDisparity: depth, interactivePreview: true)
        return MetalKernelLibrary.shared.ciContext.createCGImage(rendered, from: rendered.extent)
    }

    private func loadBaseCIImage(for asset: PhotoAssetItem) async -> CIImage? {
        if asset.id == activeAssetId, let ci = activePreviewCI ?? activeOriginalCI {
            return ci
        }
        if let url = asset.localURL,
           let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) {
            return ci
        }
        if let cg = await photoRepo.loadThumbnail(for: asset.id, targetSize: CGSize(width: 1024, height: 1024)) {
            return CIImage(cgImage: cg)
        }
        return nil
    }

    public func loadCGImage(for asset: PhotoAssetItem) async -> CGImage? {
        if asset.id == activeAssetId, let ci = activePreviewCI ?? activeOriginalCI {
            if let cg = MetalKernelLibrary.shared.ciContext.createCGImage(ci, from: ci.extent) {
                return cg
            }
        }
        if let url = asset.localURL,
           let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) {
            return MetalKernelLibrary.shared.ciContext.createCGImage(ci, from: ci.extent)
        }
        return await photoRepo.loadOriginalThumbnail(for: asset.id, targetSize: CGSize(width: 1024, height: 1024))
    }

    public func applyCullResults(
        _ results: [CullResult],
        mode: CullStrictnessMode,
        analyzedInputs: [CullInput] = [],
        replaceExisting: Bool = true
    ) {
        for input in analyzedInputs { cullAnalyzedInputsByAssetId[input.id] = input }
        if replaceExisting { cullResultsByAssetId.removeAll() }
        for r in results { cullResultsByAssetId[r.id] = r }
        lastCulledAssetIds = results.map(\.id)
        cullStrictnessMode = mode
        updateCullStatusBanner(mode: mode)
    }

    @discardableResult
    public func rerankCachedCull(mode: CullStrictnessMode, weights: CullWeights = CullWeights()) -> [CullResult] {
        cullStrictnessMode = mode
        let targetIds = lastCulledAssetIds.isEmpty ? Array(cullResultsByAssetId.keys) : lastCulledAssetIds
        let inputs = targetIds.compactMap { cullAnalyzedInputsByAssetId[$0] }
        guard !inputs.isEmpty else { return [] }
        let ranked = CullScorer.rank(inputs, mode: mode, weights: weights)
        for r in ranked { cullResultsByAssetId[r.id] = r }
        updateCullStatusBanner(mode: mode)
        return ranked
    }

    public func selectCulledDecision(_ decision: CullDecision) {
        let matching = assets.filter { cullResultsByAssetId[$0.id]?.decision == decision }.map(\.id)
        guard !matching.isEmpty else { return }
        selectedAssetIds = Set(matching)
        activeAssetId = matching.first
    }

    public func clearCullResults() {
        cullResultsByAssetId.removeAll()
        lastCulledAssetIds.removeAll()
        libraryCullFilter = .all
    }

    private func updateCullStatusBanner(mode: CullStrictnessMode) {
        let s = cullSummary
        statusBanner = "AI Cull (\(mode.title)): kept \(s.keptCount) of \(s.totalCount), filtered out \(s.rejectedCount)"
    }
}
