import Foundation

// MARK: Planner

struct PlanTask: Codable, Identifiable, Equatable {
    enum Status: String, Codable, CaseIterable, Identifiable {
        case todo, inProgress, done
        var id: Self { self }
        var title: String {
            switch self {
            case .todo: "To Do"
            case .inProgress: "In Progress"
            case .done: "Done"
            }
        }
        var systemImage: String {
            switch self {
            case .todo: "circle"
            case .inProgress: "circle.lefthalf.filled"
            case .done: "checkmark.circle.fill"
            }
        }
    }

    enum Priority: String, Codable, CaseIterable, Identifiable {
        case low, medium, high
        var id: Self { self }
        var title: String { rawValue.capitalized }
    }

    let id: UUID
    var title: String
    var notes: String
    var status: Status
    var priority: Priority
    var dueDate: Date?
    var tags: [String]
    let createdAt: Date
    /// Minutes the task is expected to take.
    var estimateMinutes: Int?
    /// Seconds of focus logged on it with Flowmodoro.
    var focusSeconds: Int?
    /// When it is planned today (time blocking).
    var scheduledAt: Date?
    var completedAt: Date?
    /// Eisenhower matrix: set when moved by hand; otherwise worked out from
    /// priority (important) and due date (urgent).
    var isImportant: Bool?
    var isUrgent: Bool?
    /// Study-linked: the note (or book) and chapter it is about.
    var noteID: UUID?
    var chapterTitle: String?
    /// The page it came from (a sticky note), zero-based.
    var notePage: Int?
    /// Steps inside the task (To-Do list).
    var subtasks: [Subtask]?
    /// Order in the To-Do list (smaller first); nil sorts by date.
    var sortIndex: Double?

    struct Subtask: Codable, Identifiable, Equatable {
        let id: UUID
        var title: String
        var isDone: Bool

        init(title: String) {
            id = UUID()
            self.title = title
            isDone = false
        }
    }

    /// Steps done, out of all steps.
    var stepProgress: (done: Int, total: Int)? {
        guard let subtasks, !subtasks.isEmpty else { return nil }
        return (subtasks.filter(\.isDone).count, subtasks.count)
    }
    /// When done, schedule spaced reviews (1, 3, then 7 days later).
    var schedulesReviews: Bool?
    /// 0 for the task itself, 1–3 for its reviews.
    var reviewStep: Int?

    /// Days until the next review after this one is done, if any.
    var nextReviewDays: Int? {
        guard schedulesReviews == true else { return nil }
        let days = [1, 3, 7]
        let step = reviewStep ?? 0
        return step < days.count ? days[step] : nil
    }

    var important: Bool { isImportant ?? (priority == .high) }

    var urgent: Bool {
        if let isUrgent { return isUrgent }
        guard let dueDate else { return false }
        return dueDate < Date().addingTimeInterval(2 * 24 * 3600)
    }

    init(title: String = "", status: Status = .todo, dueDate: Date? = nil) {
        id = UUID()
        self.title = title
        notes = ""
        self.status = status
        priority = .medium
        self.dueDate = dueDate
        tags = []
        createdAt = Date()
    }
}

// MARK: Expenses

struct Expense: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case expense, income
        var id: Self { self }
        var title: String { rawValue.capitalized }
    }

    enum Category: String, Codable, CaseIterable, Identifiable {
        case food, transport, shopping, bills, health, education, entertainment, salary, other
        var id: Self { self }
        var title: String { rawValue.capitalized }
        var systemImage: String {
            switch self {
            case .food: "fork.knife"
            case .transport: "car"
            case .shopping: "bag"
            case .bills: "doc.text"
            case .health: "cross.case"
            case .education: "book"
            case .entertainment: "gamecontroller"
            case .salary: "banknote"
            case .other: "ellipsis.circle"
            }
        }
    }

    let id: UUID
    var title: String
    var amount: Decimal
    var kind: Kind
    var category: Category
    var date: Date
    var note: String

    init(kind: Kind = .expense) {
        id = UUID()
        title = ""
        amount = 0
        self.kind = kind
        category = kind == .income ? .salary : .food
        date = Date()
        note = ""
    }
}

/// The persisted planner, expenses, mind maps and slide decks (`workspace.json`).
struct WorkspaceFile: Codable {
    static let currentVersion = 1

    var version: Int
    var tasks: [PlanTask]
    var expenses: [Expense]
    /// Monthly spending budget; `nil` means none.
    var monthlyBudget: Decimal?
    /// ISO 4217 code, e.g. "USD".
    var currencyCode: String?
    /// `false` (default) shows whole amounts without decimals.
    var showsCents: Bool?
    var mindMaps: [MindMap]?
    var slideDecks: [SlideDeck]?
    var flashcardDecks: [FlashcardDeck]?
    var quizzes: [Quiz]?
    var studyChats: [StudyChat]?
    /// General chats with an AI service, not about any note.
    var aiChats: [AIChat]?
    var flowTasks: [FlowTask]?
    var flowSessions: [FlowSession]?
    var flowTimer: FlowTimer?
    var flowBreakShare: Int?
    var distractions: [Distraction]?
    var knowledgeMaps: [KnowledgeMap]?
    /// Future-Me Marginalia: questions that wait in a page's margin.
    var marginalia: [MarginalQuestion]?
    /// Saved table/cards/kanban views over the library.
    var boards: [BoardSpec]?
    /// Reusable jumps to notes, pages and searches.
    var bookmarks: [SavedBookmark]?
    /// Infinite canvas boards with their layers.
    var canvases: [CanvasBoard]?
}

/// One saved way of looking at the same notes. The board is a view, not a
/// copy: notes keep their own properties and appear in every board that
/// matches them.
struct BoardSpec: Codable, Identifiable, Hashable {
    enum ViewKind: String, Codable, CaseIterable, Identifiable {
        case table
        case cards
        case kanban

        var id: Self { self }
        var label: String {
            switch self {
            case .table: "Table"
            case .cards: "Cards"
            case .kanban: "Kanban"
            }
        }
        var systemImage: String {
            switch self {
            case .table: "tablecells"
            case .cards: "square.grid.2x2"
            case .kanban: "rectangle.split.3x1"
            }
        }
    }

    enum SortKey: String, Codable, CaseIterable, Identifiable {
        case modified
        case title
        case property

        var id: Self { self }
        var label: String {
            switch self {
            case .modified: "Last Edited"
            case .title: "Title"
            case .property: "Board Property"
            }
        }
    }

    let id: UUID
    var name: String
    var view: ViewKind
    /// The property that makes the columns or card groups.
    var groupBy: NoteProperties.Field
    /// What the rows/cards are ordered by.
    var sortBy: SortKey
    var ascending: Bool
    /// Optional contains filter over the grouped property.
    var filterField: NoteProperties.Field?
    var filterText: String?
    /// `nil` means all notes; otherwise just this folder.
    var folderID: UUID?

    init(id: UUID = UUID(),
         name: String = "New Board",
         view: ViewKind = .kanban,
         groupBy: NoteProperties.Field = .status,
         sortBy: SortKey = .modified,
         ascending: Bool = false,
         filterField: NoteProperties.Field? = nil,
         filterText: String? = nil,
         folderID: UUID? = nil) {
        self.id = id
        self.name = name
        self.view = view
        self.groupBy = groupBy
        self.sortBy = sortBy
        self.ascending = ascending
        self.filterField = filterField
        self.filterText = filterText
        self.folderID = folderID
    }
}

// MARK: Distraction Box

/// The little token a caught thought becomes in the jar. `auto` picks one
/// from the thought's id, so an old distraction still has a stable shape.
enum DistractionShape: String, Codable, CaseIterable, Identifiable {
    case auto, paper, pebble, leaf, star, cloud, drop

    var id: Self { self }

    var label: String {
        switch self {
        case .auto: "Auto"
        case .paper: "Paper Ball"
        case .pebble: "Pebble"
        case .leaf: "Leaf"
        case .star: "Star"
        case .cloud: "Cloud"
        case .drop: "Drop"
        }
    }

    var systemImage: String {
        switch self {
        case .auto: "wand.and.stars"
        case .paper: "circle.fill"
        case .pebble: "oval.fill"
        case .leaf: "leaf.fill"
        case .star: "star.fill"
        case .cloud: "cloud.fill"
        case .drop: "drop.fill"
        }
    }
}

/// A stray thought caught while focusing, to deal with later.
struct Distraction: Codable, Identifiable, Equatable {
    let id: UUID
    var text: String
    /// Handwriting (a PKDrawing) when it was written with the pen.
    var ink: Data?
    let createdAt: Date
    /// What was being worked on.
    var duringTask: String?
    var isDone: Bool
    /// Sent to Reminders.
    var isReminder: Bool
    /// The jar token shape; `nil` means choose from the id.
    var shape: DistractionShape?

    init(text: String, ink: Data? = nil, duringTask: String?) {
        id = UUID()
        self.text = text
        self.ink = ink
        createdAt = Date()
        self.duringTask = duringTask
        isDone = false
        isReminder = false
        shape = nil
    }
}

// MARK: Mind maps

struct MindNode: Codable, Identifiable, Equatable {
    let id: UUID
    var text: String
    /// `nil` for the central topic.
    var parentID: UUID?
    /// Position in map coordinates; the central topic starts at (0, 0).
    var x: Double
    var y: Double
    /// `nil` uses the branch's default color.
    var color: FolderColor?
    /// `nil` uses the map's shape.
    var shape: MindMapStyle.NodeShape?
    /// Handwriting shown instead of the typed text (a PKDrawing).
    var ink: Data?

    init(text: String, parentID: UUID?, x: Double, y: Double, color: FolderColor? = nil) {
        id = UUID()
        self.text = text
        self.parentID = parentID
        self.x = x
        self.y = y
        self.color = color
    }
}

struct MindMap: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var nodes: [MindNode]
    let createdAt: Date
    var modifiedAt: Date
    /// `nil` is the classic look.
    var style: MindMapStyle?
    /// A freehand sketch of the map (a PKDrawing), before Reshape.
    var sketch: Data?

    init(title: String) {
        id = UUID()
        self.title = title
        nodes = [MindNode(text: title, parentID: nil, x: 0, y: 0, color: .purple)]
        createdAt = Date()
        modifiedAt = Date()
    }

    var root: MindNode? { nodes.first { $0.parentID == nil } }

    func children(of id: UUID) -> [MindNode] {
        nodes.filter { $0.parentID == id }
    }

    /// The node and everything below it.
    func subtree(of id: UUID) -> Set<UUID> {
        var result: Set<UUID> = [id]
        var queue = [id]
        while let next = queue.popLast() {
            for child in children(of: next) where result.insert(child.id).inserted {
                queue.append(child.id)
            }
        }
        return result
    }

    /// Lays the map out as a tree growing right from the central topic,
    /// each branch getting vertical room for its leaves.
    mutating func autoLayout(horizontalSpacing: Double = 230, verticalSpacing: Double = 64) {
        guard let root else { return }
        var leafCounts: [UUID: Int] = [:]
        func leaves(_ id: UUID, visited: inout Set<UUID>) -> Int {
            guard visited.insert(id).inserted else { return 0 }
            let kids = children(of: id)
            let count = kids.isEmpty ? 1 : kids.reduce(0) { $0 + leaves($1.id, visited: &visited) }
            leafCounts[id] = count
            return count
        }
        var visited: Set<UUID> = []
        _ = leaves(root.id, visited: &visited)

        var positions: [UUID: (Double, Double)] = [:]
        func place(_ id: UUID, depth: Int, top: Double) {
            let span = Double(leafCounts[id] ?? 1) * verticalSpacing
            positions[id] = (Double(depth) * horizontalSpacing, top + span / 2)
            var childTop = top
            for child in children(of: id) where leafCounts[child.id] != nil && positions[child.id] == nil {
                place(child.id, depth: depth + 1, top: childTop)
                childTop += Double(leafCounts[child.id] ?? 1) * verticalSpacing
            }
        }
        let total = Double(leafCounts[root.id] ?? 1) * verticalSpacing
        place(root.id, depth: 0, top: -total / 2)
        for index in nodes.indices {
            if let position = positions[nodes[index].id] {
                nodes[index].x = position.0
                nodes[index].y = position.1
            }
        }
    }
}
