import Foundation

/// Optional per-note fields used by board views, filters and sorting.
/// Every field is Optional so older `library.json` files keep decoding
/// without a migration. Empty properties are written back as `nil`.
struct NoteProperties: Codable, Hashable {
    enum Field: String, Codable, CaseIterable, Identifiable, Hashable {
        case status
        case subject
        case week
        case confidence

        var id: Self { self }

        /// The key used when translating the label through `tr(...)`.
        var label: String {
            switch self {
            case .status: "Status"
            case .subject: "Subject"
            case .week: "Week"
            case .confidence: "Confidence"
            }
        }

        var systemImage: String {
            switch self {
            case .status: "flag"
            case .subject: "book"
            case .week: "calendar"
            case .confidence: "gauge"
            }
        }
    }

    var status: String?
    var subject: String?
    var week: Int?
    var confidence: Int?
    /// Owner-defined fields, kept as plain text to stay easy to back up.
    var custom: [String: String]?

    init(status: String? = nil,
         subject: String? = nil,
         week: Int? = nil,
         confidence: Int? = nil,
         custom: [String: String]? = nil) {
        self.status = status
        self.subject = subject
        self.week = week
        self.confidence = confidence
        self.custom = custom
    }

    var isEmpty: Bool {
        status == nil && subject == nil && week == nil && confidence == nil && (custom ?? [:]).isEmpty
    }

    func value(_ field: Field) -> String? {
        switch field {
        case .status: status
        case .subject: subject
        case .week: week.map(String.init)
        case .confidence: confidence.map(String.init)
        }
    }

    /// A version with the field changed, trimming empty text to `nil`.
    func setting(_ field: Field, to raw: String?) -> NoteProperties {
        var copy = self
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed?.isEmpty == true ? nil : trimmed
        switch field {
        case .status: copy.status = value
        case .subject: copy.subject = value
        case .week: copy.week = value.flatMap(Int.init)
        case .confidence: copy.confidence = value.flatMap(Int.init)
        }
        return copy
    }
}
