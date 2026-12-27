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
            VStack(alignment: .leading, spacing: 6) {
                headerTitleRow(stack: stack)
                headerActionRow(stack: stack)
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(stack.entries.enumerated()), id: \.element.id) { idx, entry in
                            historyRow(idx: idx, entry: entry, cursor: stack.cursor)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .onAppear { scrollToActive(proxy: proxy, stack: stack) }
                .onChange(of: stack.activeEntryId) { _, _ in scrollToActive(proxy: proxy, stack: stack) }
                .onChange(of: vm.activeAssetId) { _, _ in scrollToActive(proxy: proxy, stack: stack) }
            }

            Divider()
            snapshotsSection
        }
        .frame(width: 204)
        .background(Color(red: 0.10, green: 0.10, blue: 0.12))
    }

    private func headerTitleRow(stack: EditHistoryStack) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Text("History")
                .font(.caption.bold())
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Text("\(max(stack.entries.count - 1, 0))")
                .font(.system(size: 9, design: .monospaced).bold())
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.white.opacity(0.10), in: Capsule())
            Spacer(minLength: 4)
            if vm.lastAutoSavedAt != nil {
                Circle().fill(Color.green).frame(width: 6, height: 6)
                    .help("All edit steps auto-saved locally in DarkLab")
            }
        }
    }

    private func headerActionRow(stack: EditHistoryStack) -> some View {
        HStack(spacing: 6) {
            Button("Original") { vm.jumpToHistory(index: 0) }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .disabled(stack.cursor == 0)
                .help("Revert to Original")
            Spacer(minLength: 4)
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
    }

    private func scrollToActive(proxy: ScrollViewProxy, stack: EditHistoryStack) {
        let anchor: UnitPoint = stack.cursor == stack.entries.count - 1 ? .bottom : .center
        withAnimation(.easeOut(duration: 0.15)) {
            proxy.scrollTo(stack.activeEntryId, anchor: anchor)
        }
    }

    private func historyRow(idx: Int, entry: HistoryEntry, cursor: Int) -> some View {
        let isCurrent = idx == cursor
        let isFuture = idx > cursor
        let amber = Color(red: 0.83, green: 0.64, blue: 0.35)
        return Button {
            vm.jumpToHistory(index: idx)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isCurrent ? "arrowtriangle.right.fill" : (idx == 0 ? "photo" : "circle.fill"))
                    .font(.system(size: isCurrent ? 8 : 5))
                    .foregroundStyle(isCurrent ? amber : .secondary)
                Text(entry.label)
                    .font(.caption2.weight(isCurrent ? .bold : .regular))
                    .italic(isFuture)
                    .lineLimit(1)
                Spacer()
                if let detail = entry.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(isCurrent ? .white.opacity(0.85) : .secondary)
                        .lineLimit(1)
                }
                Text("#\(idx)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(isCurrent ? amber : .secondary.opacity(0.7))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isCurrent ? amber.opacity(0.26) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isCurrent ? amber.opacity(0.85) : .clear, lineWidth: 1)
            )
            .foregroundStyle(isCurrent ? Color.white : (isFuture ? Color.secondary.opacity(0.55) : Color.primary))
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
