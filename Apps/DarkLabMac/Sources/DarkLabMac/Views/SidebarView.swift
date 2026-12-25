import DarkLabPhotos
import SwiftUI

public struct SidebarView: View {
    @Bindable var vm: StudioViewModel

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        List {
            Section("Apple Photos") {
                if vm.permissionState == .authorized || vm.permissionState == .limited {
                    ForEach(vm.collections) { col in
                        Button {
                            Task { await vm.selectSource(.applePhotos(collectionId: col.id, title: col.title)) }
                        } label: {
                            HStack {
                                Image(systemName: iconFor(col.kind))
                                    .foregroundStyle(Color(red: 0.83, green: 0.64, blue: 0.35))
                                Text(col.title)
                                Spacer()
                                Text("\(col.assetCount)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Connect Apple Photos for non-destructive round-trip editing.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Grant Apple Photos Access") {
                            Task { await vm.requestPhotosPermission() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("Local Folders") {
                ForEach(vm.localFolders, id: \.self) { url in
                    Button {
                        Task { await vm.selectSource(.localFolder(url)) }
                    } label: {
                        Label(url.lastPathComponent, systemImage: "folder")
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    Task { await vm.openLocalFolderPanel() }
                } label: {
                    Label("Add Folder…", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.plain)
            }

            Section("Studio Sandbox") {
                Button {
                    Task { await vm.selectSource(.demoShoot) }
                } label: {
                    Label("Demo Studio Shoot", systemImage: "sparkles.rectangle.stack")
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.sidebar)
        .frame(minWidth: 215, idealWidth: 235)
    }

    private func iconFor(_ kind: PhotoCollectionKind) -> String {
        switch kind {
        case .recents: return "photo.on.rectangle"
        case .favorites: return "heart"
        case .bursts: return "square.stack.3d.down.right"
        case .smartAlbum: return "sparkles"
        case .userAlbum: return "rectangle.stack"
        }
    }
}
