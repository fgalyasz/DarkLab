import SwiftUI

public struct StudioRootView: View {
    @Bindable var vm: StudioViewModel
    @Bindable var updateVM: UpdateViewModel
    @Bindable var tetherVM: TetherViewModel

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
                if let banner = vm.statusBanner {
                    HStack {
                        Text(banner).font(.caption)
                        Spacer()
                        Button("Dismiss") { vm.statusBanner = nil }.buttonStyle(.borderless).font(.caption)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.83, green: 0.64, blue: 0.35).opacity(0.18))
                }
                if vm.workspaceMode == .library {
                    LibraryGridView(vm: vm)
                } else if vm.workspaceMode == .tether {
                    TetherStudioView(studioVM: vm, tetherVM: tetherVM)
                } else {
                    developStudioView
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
                    Toggle(isOn: $vm.showBeforeAfter) {
                        Label("Compare", systemImage: "rectangle.split.2x1")
                    }
                    Toggle(isOn: $vm.zoomActualSize) {
                        Label("1:1", systemImage: "1.magnifyingglass")
                    }
                }
                Button { Task { await vm.saveActive() } } label: {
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
        .sheet(isPresented: $updateVM.showUpdateSheet) { UpdateSheet(updateVM: updateVM) }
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
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    MetalCanvasView(
                        originalImage: vm.activePreviewCI ?? vm.activeOriginalCI,
                        renderedImage: vm.renderedCI,
                        renderRevision: vm.renderRevision,
                        showBeforeAfter: vm.showBeforeAfter,
                        splitPosition: vm.splitPosition,
                        zoomActualSize: vm.zoomActualSize
                    )
                    HistogramOverlayView(histogram: vm.histogram)
                        .padding(14)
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
                Divider()
                developFilmstrip
            }
            Divider()
            InspectorView(vm: vm)
        }
    }

    private var developFilmstrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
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
                        .frame(width: 68, height: 48)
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
        .frame(height: 66)
        .background(Color(red: 0.10, green: 0.10, blue: 0.12))
    }
}
