import Foundation

/// The only link between the board (Game/Board) and the play screen shell (Game/App) besides PlaySession.
/// Board side: call `helperEmpty(_:)` when the player taps a helper with 0 left, and read `helperGranted`
/// to refresh its counts. Shell side: set `onHelperEmpty`, show HelperSheet, and after an ad or a coin
/// purchase add the helper through Economy, then call `granted(_:)`.
/// Keys are the save keys: "undo", "hint", "crane", "van".
@MainActor
enum RowhousePlayBridge {
    /// Set by the play screen while it is on screen.
    static var onHelperEmpty: ((String) -> Void)?
    /// Set by the board while it is on screen. Called after a helper was added (ad or coins).
    static var onHelperGranted: ((String) -> Void)?

    static func helperEmpty(_ key: String) { onHelperEmpty?(key) }
    static func granted(_ key: String) { onHelperGranted?(key) }

    /// Onboarding / "How to play": the play screen is not used; the onboarding view hosts its own board.
    static func reset() {
        onHelperEmpty = nil
        onHelperGranted = nil
    }
}
