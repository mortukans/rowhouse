import SwiftUI

/// Replaces Template/App/GameApp.swift and ExampleBoard.swift. make-app.sh puts it in place.
@main
struct RowhouseApp: App {
    @StateObject private var services: GameServices = RowhouseApp.makeServices()

    private static func makeServices() -> GameServices {
        // R01-07: the .ttf files are registered off the main thread while the services and the first screen are
        // built. FontRegistry's table is a lazy static (thread-safe once), so the first RH.font simply waits for it.
        Task.detached(priority: .userInitiated) {
            _ = FontRegistry.postScriptName(file: "baloo-2-800")
        }
        let services = GameServices(
            mode: ProcessInfo.processInfo.arguments.contains("-preview") ? .preview : .live,
            gameSounds: SoundName.rowhouse
        )
        #if DEBUG
        // -preview -screen <name> only: seeds the throw-away save for a CI screenshot (PreviewRouter).
        PreviewRouter.prepare(services: services)
        // R01 review tooling: -startLevel, -autoplay, -perflog, -adlog (ReviewTools.swift).
        ReviewTools.prepare(services: services)
        ReviewTools.mark("services_ready")
        #endif
        return services
    }

    /// R01-07: after the first frames (the splash is on screen), levels.json is read once, so the Street's level
    /// button and the first level start do not decode it. Same RowhouseLevelBook, same data, only earlier.
    @MainActor
    private static func warmUp() async {
        await FirstFrames.wait()
        #if DEBUG
        ReviewTools.mark("first_frames")
        #endif
        _ = RowhouseLevelBook.level(1)
        #if DEBUG
        ReviewTools.mark("levels_ready")
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RowhouseShell(services: services)
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .task {
                    await RowhouseApp.warmUp()
                }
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
