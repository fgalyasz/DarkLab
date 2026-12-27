import Foundation

public enum EditActionKind: String, Codable, Equatable, Sendable {
    case original
    case adjustment
    case whiteBalance
    case tone
    case presence
    case toneCurve
    case hsl
    case colorGrading
    case filmGrain
    case mask
    case detail
    case vignette
    case geometry
    case straighten
    case portraitDepth
    case preset
    case aiAutoDevelop
    case aiToneMatch
    case aiStyleMatch
    case aiSmartCrop
    case paste
    case snapshot
    case reset
    case printIntent
}

public struct HistoryEntry: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let label: String
    public let detail: String?
    public let actionKind: EditActionKind
    public let recipe: EditRecipe
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        label: String,
        detail: String? = nil,
        actionKind: EditActionKind = .adjustment,
        recipe: EditRecipe,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.label = label
        self.detail = detail
        self.actionKind = actionKind
        self.recipe = recipe
        self.timestamp = timestamp
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        label = try c.decode(String.self, forKey: .label)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        let fallbackKind: EditActionKind = label == "Original" ? .original : .adjustment
        actionKind = try c.decodeIfPresent(EditActionKind.self, forKey: .actionKind) ?? fallbackKind
        recipe = try c.decode(EditRecipe.self, forKey: .recipe)
        timestamp = try c.decodeIfPresent(Date.self, forKey: .timestamp) ?? Date()
    }
}

public struct EditHistoryStack: Codable, Equatable, Sendable {
    public private(set) var entries: [HistoryEntry]
    public private(set) var cursor: Int

    public init(initial: EditRecipe = .identity, label: String = "Original") {
        self.entries = [HistoryEntry(label: label, actionKind: .original, recipe: initial)]
        self.cursor = 0
    }

    public init(entries: [HistoryEntry], cursor: Int) {
        let safeEntries = entries.isEmpty
            ? [HistoryEntry(label: "Original", actionKind: .original, recipe: .identity)]
            : entries
        self.entries = safeEntries
        self.cursor = min(max(cursor, 0), safeEntries.count - 1)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedEntries = try c.decodeIfPresent([HistoryEntry].self, forKey: .entries) ?? []
        let decodedCursor = try c.decodeIfPresent(Int.self, forKey: .cursor) ?? 0
        self.init(entries: decodedEntries, cursor: decodedCursor)
    }

    public var current: EditRecipe { entries[cursor].recipe }
    public var activeEntryId: UUID { entries[cursor].id }
    public var canUndo: Bool { cursor > 0 }
    public var canRedo: Bool { cursor < entries.count - 1 }

    public mutating func push(
        _ recipe: EditRecipe,
        label: String,
        detail: String? = nil,
        actionKind: EditActionKind = .adjustment
    ) {
        guard recipe != current else { return }
        if cursor < entries.count - 1 {
            entries.removeSubrange((cursor + 1)..<entries.count)
        }
        entries.append(HistoryEntry(label: label, detail: detail, actionKind: actionKind, recipe: recipe))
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

    public func trimmed(maxEntries: Int) -> EditHistoryStack {
        let limit = max(maxEntries, 2)
        guard entries.count > limit else { return self }
        let tailCount = limit - 1
        let tailStart = entries.count - tailCount
        var kept = [entries[0]]
        kept.append(contentsOf: entries[tailStart...])
        let newCursor: Int
        if cursor == 0 {
            newCursor = 0
        } else if cursor >= tailStart {
            newCursor = 1 + (cursor - tailStart)
        } else {
            kept.insert(entries[cursor], at: 1)
            if kept.count > limit { kept.remove(at: 2) }
            newCursor = 1
        }
        return EditHistoryStack(entries: kept, cursor: newCursor)
    }
}
