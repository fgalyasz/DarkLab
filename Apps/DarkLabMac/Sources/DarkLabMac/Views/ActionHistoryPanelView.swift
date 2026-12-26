import DarkLabCore
import SwiftUI

public struct ActionHistoryPanelView: View {
    @Bindable var vm: StudioViewModel
    @State private var newSnapshotName = ""

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        let stack = vm.activeHistoryStack
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Label("History", systemImage: "clock.arrow.circlepath")
                    .font(.caption.bold())
                if vm.lastAutoSavedAt != nil {
                    Circle().fill(Color.green).frame(width: 6, height: 6)
                        .help("Auto-saved per step")
                }
                Spacer()
                Button { vm.undo() } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(!vm.canUndo)
                .help(vm.undoLabel.map { "Undo \($0)" } ?? "Nothing to Undo")

                Button { vm.redo() } label: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(!vm.canRedo)
                .help(vm.redoLabel.map { "Redo \($0)" } ?? "Nothing to Redo")
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(stack.entries.enumerated()), id: \.element.id) { idx, entry in
                            historyRow(idx: idx, entry: entry, cursor: stack.cursor)
                                .id(idx)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .onChange(of: stack.cursor) { _, newCursor in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(newCursor, anchor: .center)
                    }
                }
            }

            Divider()
            snapshotsSection
        }
        .frame(width: 204)
        .background(Color(red: 0.10, green: 0.10, blue: 0.12))
    }

    private func historyRow(idx: Int, entry: HistoryEntry, cursor: Int) -> some View {
        let isCurrent = idx == cursor
        let isFuture = idx > cursor
        return Button {
            vm.jumpToHistory(index: idx)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isCurrent ? "arrowtriangle.right.fill" : (idx == 0 ? "photo" : "circle.fill"))
                    .font(.system(size: isCurrent ? 8 : 5))
                Text(entry.label)
                    .font(.caption2.weight(isCurrent ? .bold : .regular))
                    .lineLimit(1)
                Spacer()
                Text("#\(idx)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isCurrent ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 5))
            .foregroundStyle(isCurrent ? Color.accentColor : (isFuture ? Color.secondary.opacity(0.55) : Color.primary))
        }
        .buttonStyle(.plain)
    }

    private var snapshotsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Snapshots").font(.caption2.bold()).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                TextField("Name…", text: $newSnapshotName)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.mini)
                Button("+") {
                    vm.createSnapshot(name: newSnapshotName)
                    newSnapshotName = ""
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            if let snaps = vm.activeAssetId.flatMap({ vm.snapshotsByAssetId[$0] }), !snaps.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(snaps) { snap in
                            HStack(spacing: 4) {
                                Button(snap.name) { vm.restoreSnapshot(snap) }
                                    .buttonStyle(.borderless)
                                    .font(.caption2)
                                    .lineLimit(1)
                                Spacer()
                                Button { vm.deleteSnapshot(id: snap.id) } label: {
                                    Image(systemName: "xmark").font(.system(size: 9))
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                .frame(maxHeight: 84)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
    }
}
