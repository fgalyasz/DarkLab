import AppKit
import DarkLabCore
import SwiftUI

public struct StudioRootView: View {
    @Bindable var vm: StudioViewModel
    @Bindable var updateVM: UpdateViewModel
    @Bindable var tetherVM: TetherViewModel
    @State private var filmstripDragStartHeight: Double?

    public init(vm: StudioViewModel, updateVM: UpdateViewModel, tetherVM: TetherViewModel = TetherViewModel()) {
        self.vm = vm
        self.updateVM = updateVM
        self.tetherVM = tetherVM
    }

    public var body: some View {
        NavigationSplitView {
            SidebarView(vm: vm)
        } detail: {
            VStack(spacing: 0) {
                if vm.workspaceMode == .library {
                    LibraryGridView(vm: vm)
                } else if vm.workspaceMode == .tether {
                    TetherStudioView(studioVM: vm, tetherVM: tetherVM)
                } else {
                    developStudioView
                }
            }
            .overlay(alignment: .top) {
                FloatingStatusToast(text: vm.workspaceMode == .tether ? nil : vm.statusBanner) {
                    vm.statusBanner = nil
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Picker("Mode", selection: $vm.workspaceMode) {
                    Text("Photos").tag(StudioWorkspaceMode.library)
                    Text("Develop").tag(StudioWorkspaceMode.develop)
                    Text("Tether").tag(StudioWorkspaceMode.tether)
                }
                .pickerStyle(.segmented)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                if vm.workspaceMode == .develop {
                    Button { vm.undo() } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!vm.canUndo)
                    .help(vm.undoLabel.map { "Undo \($0)" } ?? "Nothing to Undo")

                    Button { vm.redo() } label: {
                        Label("Redo", systemImage: "arrow.uturn.forward")
                    }
                    .disabled(!vm.canRedo)
                    .help(vm.redoLabel.map { "Redo \($0)" } ?? "Nothing to Redo")

                    Toggle(isOn: $vm.showHistoryPanel) {
                        Label("History", systemImage: "clock.arrow.circlepath")
                    }
                    Toggle(isOn: $vm.showHistogramWindow) {
                        Label("Histogram", systemImage: "chart.xyaxis.line")
                    }
                    .help("Show or Hide Floating Histogram Window (H)")
                    Toggle(isOn: $vm.isStraightenMode) {
                        Label("Straighten", systemImage: "level")
                    }
                    .help("Straighten & Horizon Level Tool (L)")
                    Toggle(isOn: $vm.isCropMode) {
                        Label("Crop", systemImage: "crop")
                    }
                    Toggle(isOn: $vm.showClipping) {
                        Label("Clip", systemImage: "exclamationmark.triangle")
                    }
                    Toggle(isOn: $vm.showBeforeAfter) {
                        Label("Compare", systemImage: "rectangle.split.2x1")
                    }
                    Button {
                        if vm.isFitToWindow { vm.zoom100() } else { vm.zoomFit() }
                    } label: {
                        Label(vm.isFitToWindow ? "100%" : "Fit", systemImage: "1.magnifyingglass")
                    }
                }
                Button { Task { await vm.saveAllModified() } } label: {
                    Label("Save All", systemImage: "square.and.arrow.down.on.square")
                }
                .disabled(vm.modifiedAssetIds.isEmpty)
                Button { vm.requestSaveActive() } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.83, green: 0.64, blue: 0.35))
            }
        }
        .sheet(isPresented: $vm.showSmartCullSheet) { SmartCullSheet(vm: vm) }
        .sheet(isPresented: $vm.showToneMatchSheet) { ToneMatchSheet(vm: vm) }
        .sheet(isPresented: $vm.showStyleMatchSheet) { StyleMatchSheet(vm: vm) }
        .sheet(isPresented: $vm.showBatchCropSheet) { BatchCropSheet(vm: vm) }
        .sheet(isPresented: $vm.showPrintExportSheet) { PrintExportSheet(vm: vm) }
        .sheet(isPresented: $vm.showSelectivePasteSheet) { SelectivePasteSheet(vm: vm) }
        .sheet(isPresented: $vm.showBatchSaveSheet) { BatchSaveSheet(vm: vm) }
        .sheet(isPresented: $vm.showModelPacksSheet) { ModelPacksSheet() }
        .sheet(isPresented: $vm.showSaveOptionsSheet) { SaveOptionsSheet(vm: vm) }
        .sheet(isPresented: $updateVM.showUpdateSheet) { UpdateSheet(updateVM: updateVM) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await vm.refreshActiveApplePhotosSource() }
        }
        .task(id: vm.activeSource) {
            guard case .applePhotos = vm.activeSource else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled, !vm.isBusy else { continue }
                await vm.refreshActiveApplePhotosSource()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
            vm.flushPendingHistory()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            vm.flushPendingHistory()
        }
        .task {
            await vm.bootstrap()
            await updateVM.checkOnStartup()
        }
        .onChange(of: vm.workspaceMode) { _, newMode in
            if newMode == .develop, let asset = vm.activeAsset,
               (vm.loadedAssetId != asset.id || vm.activePreviewCI == nil) {
                Task { await vm.openAsset(asset, enterDevelop: true) }
            }
        }
    }

    private var developStudioView: some View {
        HStack(spacing: 0) {
            if vm.showHistoryPanel {
                ActionHistoryPanelView(vm: vm)
                Divider()
            }
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    DevelopCanvasContainerView(vm: vm)
                    if vm.showBeforeAfter {
                        VStack {
                            Spacer()
                            HStack(spacing: 10) {
                                Text("Before").font(.caption2.bold())
                                Slider(value: $vm.splitPosition, in: 0.05...0.95)
                                    .frame(width: 180)
                                Text("After").font(.caption2.bold())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.bottom, 12)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                filmstripResizeHandle
                developFilmstrip
            }
            Divider()
            InspectorView(vm: vm)
        }
    }

    private var filmstripResizeHandle: some View {
        ZStack {
            Color(red: 0.12, green: 0.12, blue: 0.14)
            Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
            Capsule()
                .fill(Color.white.opacity(0.32))
                .frame(width: 36, height: 3)
        }
        .frame(height: 8)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let base = filmstripDragStartHeight ?? vm.developFilmstripHeight
                    if filmstripDragStartHeight == nil { filmstripDragStartHeight = base }
                    vm.setDevelopFilmstripHeight(base - Double(value.translation.height))
                }
                .onEnded { _ in filmstripDragStartHeight = nil }
        )
        .onTapGesture(count: 2) {
            vm.resetDevelopFilmstripHeight()
        }
        .help("Drag to resize filmstrip (double-click to reset)")
    }

    private var developFilmstrip: some View {
        let thumbSize = DevelopFilmstripMath.thumbnailSize(forPanelHeight: vm.developFilmstripHeight)
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(vm.assets) { asset in
                    let isActive = asset.id == vm.activeAssetId
                    Button {
                        Task { await vm.openAsset(asset, enterDevelop: true) }
                    } label: {
                        Group {
                            if let cg = vm.thumbnails[asset.id] {
                                Image(decorative: cg, scale: 1.0)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                Color.white.opacity(0.08)
                            }
                        }
                        .frame(width: thumbSize.width, height: thumbSize.height)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(isActive ? Color(red: 0.83, green: 0.64, blue: 0.35) : .white.opacity(0.12), lineWidth: isActive ? 2 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .task(id: asset.id) {
                        await vm.ensureThumbnail(for: asset)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(height: vm.developFilmstripHeight)
        .background(Color(red: 0.10, green: 0.10, blue: 0.12))
    }
}
