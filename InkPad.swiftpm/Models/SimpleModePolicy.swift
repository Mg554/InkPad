import Foundation

/// What Simple Mode hides, in one place: the sidebar rows, pinned
/// destinations, command palette entries and keyboard shortcuts must agree
/// (D6 in the implementation brief). It never hides Settings, so it can
/// always be turned off again.
enum SimpleModePolicy {
    /// Advanced tools hidden while Simple Mode is on.
    static let hiddenScopes: Set<LibraryScope> = [.boards, .insights, .web, .meetings, .plugins]

    static func hides(_ scope: LibraryScope) -> Bool {
        hiddenScopes.contains(scope)
    }
}
