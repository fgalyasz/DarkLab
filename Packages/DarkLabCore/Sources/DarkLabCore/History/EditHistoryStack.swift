import Foundation

public struct HistoryEntry: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let label: String
    public let recipe: EditRecipe

    public init(id: UUID = UUID(), label: String, recipe: EditRecipe) {
        self.id = id
        self.label = label
        self.recipe = recipe
    }
}

public struct EditHistoryStack: Equatable, Sendable {
    public private(set) var entries: [HistoryEntry]
    public private(set) var cursor: Int

    public init(initial: EditRecipe = .identity, label: String = "Original") {
        self.entries = [HistoryEntry(label: label, recipe: initial)]
        self.cursor = 0
    }

    public var current: EditRecipe { entries[cursor].recipe }
    public var canUndo: Bool { cursor > 0 }
    public var canRedo: Bool { cursor < entries.count - 1 }

    public mutating func push(_ recipe: EditRecipe, label: String) {
        guard recipe != current else { return }
        if cursor < entries.count - 1 {
            entries.removeSubrange((cursor + 1)..<entries.count)
        }
        entries.append(HistoryEntry(label: label, recipe: recipe))
        cursor = entries.count - 1
    }

    public mutating func undo() -> EditRecipe? {
        guard canUndo else { return nil }
        cursor -= 1
        return current
    }

    public mutating func redo() -> EditRecipe? {
        guard canRedo else { return nil }
        cursor += 1
        return current
    }

    public mutating func jump(to index: Int) -> EditRecipe? {
        guard entries.indices.contains(index) else { return nil }
        cursor = index
        return current
    }
}
