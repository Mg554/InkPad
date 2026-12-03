import Foundation

/// A stamp shown in About, so the build actually running on the iPad can be
/// told apart from an older copy (Swift Playgrounds and the installed app
/// share one bundle identifier).
enum InkPadBuild {
    /// Bumped with each batch of fixes.
    static let number = 3
    /// The day this stamp was last written.
    static let day = "3 Dec 2026"
    static var stamp: String { "\(number) · \(day)" }
}
