import Foundation

public struct EditSnapshot: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let name: String
    public let createdAt: Date
    public let recipe: EditRecipe

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date(), recipe: EditRecipe) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.recipe = recipe
    }
}
