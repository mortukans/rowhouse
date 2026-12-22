import SwiftUI

/// Replaces Template/App/GameApp.swift and ExampleBoard.swift. make-app.sh puts it in place.
@main
struct RowhouseApp: App {
    @StateObject private var services = GameServices(
        mode: ProcessInfo.processInfo.arguments.contains("-preview") ? .preview : .live,
        gameSounds: SoundName.rowhouse
    )

    var body: some Scene {
        WindowGroup {
            AppShell(services: services, title: "Rowhouse", levelCount: 300) { session, isPaused in
                RowhouseBoardView(session: session, isPaused: isPaused)
            }
            .preferredColorScheme(.dark)
            .statusBarHidden()
        }
    }
}

extension SoundName {
    /// The game's own events. The common ones (button, coin, win ...) are loaded by the kit.
    /// PORT: variants. sounds.json lists place_1 to place_4 and so on; pick one at random, never the same twice in a row.
    static let rowhouse: [SoundName] = [
        "pick_up", "place", "no_fit", "line_clear", "street_party", "night_falls", "cat_meow", "doorbell"
    ].map { SoundName($0) }
}
