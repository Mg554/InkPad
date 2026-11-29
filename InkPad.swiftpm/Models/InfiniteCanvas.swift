import Foundation

/// One transparent sheet in an infinite canvas. Layers are ordered back to
/// front; hidden layers do not draw, locked layers cannot be dragged.
struct CanvasLayer: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var isVisible: Bool
    var isLocked: Bool

    init(id: UUID = UUID(), name: String, isVisible: Bool = true, isLocked: Bool = false) {
        self.id = id
        self.name = name
        self.isVisible = isVisible
        self.isLocked = isLocked
    }
}

/// What one free-standing card holds. Everything is stored as data inside
/// `workspace.json`, so it travels with backups and the free sync folder.
enum CanvasNodeKind: Codable, Hashable {
    case text(String)
    case ink(Data)
    case note(UUID)
    case image(Data)
    case pdf(UUID, Int)
    case link(String)
}

/// A card on the canvas. Positions and sizes are in canvas points, before
/// the view's pan and zoom are applied.
struct CanvasNode: Codable, Identifiable, Hashable {
    let id: UUID
    var title: String
    var kind: CanvasNodeKind
    var position: CGPoint
    var size: CGSize
    var layerID: UUID
    var rotation: Double

    init(
        id: UUID = UUID(),
        title: String,
        kind: CanvasNodeKind,
        position: CGPoint = .zero,
        size: CGSize = CGSize(width: 200, height: 140),
        layerID: UUID,
        rotation: Double = 0
    ) {
        self.id = id
        self.title = title
        self.kind = kind
        self.position = position
        self.size = size
        self.layerID = layerID
        self.rotation = rotation
    }
}

/// A named, pannable board of cards and layers.
struct CanvasBoard: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var nodes: [CanvasNode]
    var layers: [CanvasLayer]
    let createdAt: Date
    var modifiedAt: Date

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
        let base = CanvasLayer(name: "Base")
        self.layers = [base]
        self.nodes = []
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}
