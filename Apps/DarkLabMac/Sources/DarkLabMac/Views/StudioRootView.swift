import SwiftUI

public struct StudioRootView: View {
    @Bindable var vm: StudioViewModel
    @Bindable var updateVM: UpdateViewModel

    public init(vm: StudioViewModel, updateVM: UpdateViewModel) {
        self.vm = vm
        self.updateVM = updateVM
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
    }

    private var developStudioView: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                MetalCanvasView(
                    originalImage: vm.activeOriginalCI,
                    renderedImage: vm.renderedCI,
                    showBeforeAfter: vm.showBeforeAfter,
                    splitPosition: vm.splitPosition,
                    zoomActualSize: vm.zoomActualSize
                )
                HistogramOverlayView(histogram: vm.histogram)
                    .padding(14)
            }
            Divider()
            InspectorView(vm: vm)
        }
    }
}
