import Foundation

/// The only link between the board (Game/Board) and the play screen shell (Game/App) besides PlaySession.
/// Board side: call `helperEmpty(_:)` when the player taps a helper with 0 left, and set `onHelperGranted`
/// to refresh its counts. Shell side: RowhousePlayScreen attaches itself (`attach(owner:onHelperEmpty:)`), shows
/// HelperSheet, and after an ad or a coin purchase adds the helper through Economy, then calls `granted(_:)`.
/// Keys are the save keys: "undo", "hint", "crane", "van".
@MainActor
enum RowhousePlayBridge {
    /// Set by the play screen while it is on screen.
    static var onHelperEmpty: ((String) -> Void)?
    /// Set by the board while it is on screen. Called after a helper was added (ad or coins).
    static var onHelperGranted: ((String) -> Void)?

    /// The play screen that set `onHelperEmpty`. When "Next" swaps one play screen for another, SwiftUI does not
    /// promise that the old one disappears before the new one appears, so only the owner may clear the handler.
    private static var owner: ObjectIdentifier?

    static func helperEmpty(_ key: String) { onHelperEmpty?(key) }
    static func granted(_ key: String) { onHelperGranted?(key) }

    static func attach(owner id: ObjectIdentifier, onHelperEmpty handler: @escaping (String) -> Void) {
        owner = id
        onHelperEmpty = handler
    }

    static func detach(owner id: ObjectIdentifier) {
        guard owner == id else { return }
        owner = nil
        onHelperEmpty = nil
    }

    /// Onboarding / "How to play": the play screen is not used; the onboarding view hosts its own board.
    static func reset() {
        owner = nil
        onHelperEmpty = nil
        onHelperGranted = nil
    }
}
