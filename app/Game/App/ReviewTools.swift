#if DEBUG
import Darwin
import Foundation
import QuartzCore
import SpriteKit
import UIKit

/// R01 review capture tooling (docs/review/R01-CONTRACT.md). Debug builds only; nothing here changes the game.
/// Launch arguments:
/// - `-uitest`: running under XCUITest. Read only, changes nothing.
/// - `-startLevel N`: before the shell starts, levels 1...N-1 are won with 3 stars and onboarding is done (not with -preview).
/// - `-autoplay` / `-autoplayBad`: ReviewRobot drags pieces through the scene's real touch handlers.
/// - `-perflog`: `[PERF]` lines every 2 s (fps from a CADisplayLink, phys_footprint memory) and launch to first frame.
/// - `-adlog`: `[ADS]` lines from AdDirector (written there, inside #if DEBUG).
/// - `-endProbe pause` / `-endProbe kill` (R02 A2): when a robot drop wins the level, `pause` posts
///   `ReviewTools.pauseProbe` at once (RowhousePlayScreen calls its own pauseTapped(), as a player's tap in the same
///   moment); `kill` ends the process with exit(0) 0.5 s after the winning drop.
@MainActor
enum ReviewTools {
    enum Autoplay: String {
        case off, best, worst
    }

    static let arguments: [String] = ProcessInfo.processInfo.arguments
    static let isUITest: Bool = arguments.contains("-uitest")
    static let autoplay: Autoplay = arguments.contains("-autoplayBad")
        ? .worst : (arguments.contains("-autoplay") ? .best : .off)
    static let logsPerf: Bool = arguments.contains("-perflog")
    static let logsAds: Bool = arguments.contains("-adlog")

    /// R02 A2: "pause", "kill" or nil.
    static var endProbe: String? {
        guard let index = arguments.firstIndex(of: "-endProbe"), index + 1 < arguments.count else { return nil }
        let value: String = arguments[index + 1]
        return value == "pause" || value == "kill" ? value : nil
    }

    /// Posted by `-endProbe pause` right after a winning robot drop. RowhousePlayScreen (DEBUG) observes the same
    /// name, written there as a string literal.
    static let pauseProbe = Notification.Name("RowhouseReviewPause")

    static var startLevel: Int? {
        guard let index = arguments.firstIndex(of: "-startLevel"), index + 1 < arguments.count else { return nil }
        return Int(arguments[index + 1])
    }

    /// Seconds since 1970 when the process started (sysctl), or when this was first read.
    static let processStart: TimeInterval = ReviewTools.readProcessStart() ?? Date().timeIntervalSince1970

    /// Set by RowhousePlayScreen.begin(): journey, daily or classic. Used by the [ADS] and [PERF] lines.
    static var playMode: String = "journey"
    /// The journey level being played, nil in daily and classic.
    static var playLevel: Int?
    /// The shell's tab when no board is on screen: splash, street, daily, residents, shop.
    static var menuScreen: String = "splash"

    private static var isPrepared = false
    private static var services: GameServices?

    // MARK: Start

    /// Called once from RowhouseApp.makeServices, after PreviewRouter.prepare and before the first screen.
    static func prepare(services: GameServices) {
        guard !isPrepared else { return }
        isPrepared = true
        self.services = services
        _ = processStart
        if let number = startLevel {
            if arguments.contains("-preview") {
                log("[REVIEW] -startLevel ignored: -preview is set")
            } else {
                seed(startLevel: number, services: services)
            }
        }
        if autoplay != .off {
            log("[ROBOT] t=\(seconds()) autoplay=\(autoplay.rawValue) uitest=\(isUITest)")
        }
        if let probe = endProbe {
            log("[ROBOT] endProbe \(probe) armed t=\(seconds()) autoplay=\(autoplay.rawValue)")
        }
        if logsPerf {
            ReviewPerfLog.shared.start()
        }
    }

    /// A save as if levels 1...N-1 were won with 3 stars, onboarding done. The rest of the save stays as it is.
    private static func seed(startLevel number: Int, services: GameServices) {
        let level: Int = min(RowhouseStreet.plotCount, max(1, number))
        let done: Int = level - 1
        var stars: [Int: Int] = [:]
        if done > 0 {
            for finished in 1...done { stars[finished] = 3 }
        }
        services.save.update { data in
            data.highestLevelFinished = done
            data.stars = stars
            data.tutorialDone = true
        }
        var progress: RowhouseProgress = services.save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
        progress.onboardingDone = true
        services.save.setValue(progress, key: RowhouseProgress.key)
        services.save.flush()
        log("[REVIEW] t=\(seconds()) startLevel=\(level) levelsDone=\(done)")
    }

    // MARK: Facts

    static func notePlay(mode: GameMode, level: Int) {
        playMode = modeName(mode)
        playLevel = mode == .journey ? level : nil
    }

    static func modeName(_ mode: GameMode) -> String {
        switch mode {
        case .journey: return "journey"
        case .daily: return "daily"
        case .endless: return "classic"
        }
    }

    /// The board on screen, if any (any RowhouseBoardScene in a window, onboarding included).
    static var visibleBoard: RowhouseBoardScene? {
        guard let scene = ReviewRobot.shared.scene, scene.view?.window != nil else { return nil }
        return scene
    }

    static var screenName: String {
        guard let scene = visibleBoard else { return menuScreen }
        return scene.level.mode == "tut" ? "onboarding" : "play"
    }

    static var levelName: String {
        if let scene = visibleBoard {
            switch scene.level.mode {
            case "street": return "\(scene.level.id)"
            case "tut": return "tut\(scene.level.world)"
            default: return scene.level.mode
            }
        }
        // Menus: the level the Street would open next.
        let next: Int = (services?.save.data.highestLevelFinished ?? 0) + 1
        return "\(min(RowhouseStreet.plotCount, next))"
    }

    // MARK: Output

    /// -perflog only: `[PERF] mark=<name> ms=<since process start>`, for the R01-07 start-up steps
    /// (services_ready, first_frames, levels_ready; launch_to_first_frame_ms comes from ReviewPerfLog).
    static func mark(_ name: String) {
        guard logsPerf else { return }
        let ms: Int = Int(((Date().timeIntervalSince1970 - processStart) * 1000).rounded())
        log("[PERF] mark=\(name) ms=\(ms)")
    }

    static func seconds() -> String {
        return String(format: "%.1f", Date().timeIntervalSince1970 - processStart)
    }

    /// NSLog, so `simctl spawn log stream` and `simctl launch --console-pty` both see it.
    static func log(_ line: String) {
        NSLog("%@", line)
    }

    private static func readProcessStart() -> TimeInterval? {
        var info = kinfo_proc()
        var size: Int = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        let result: Int32 = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
        guard result == 0 else { return nil }
        let start: timeval = info.kp_proc.p_un.__p_starttime
        let value: TimeInterval = TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000
        return value > 0 ? value : nil
    }

    /// Resident memory as Xcode's gauge shows it (phys_footprint), in MB.
    static func memoryMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { raw in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), raw, &count)
            }
        }
        guard result == KERN_SUCCESS else { return -1 }
        return Int(info.phys_footprint / 1_048_576)
    }
}

// MARK: - -perflog

/// Counts display-link frames (the main thread's real frame rate, which SpriteKit renders on) and prints one line
/// every 2 s. The first tick with a key window gives launch_to_first_frame_ms.
@MainActor
final class ReviewPerfLog: NSObject {
    static let shared = ReviewPerfLog()

    private var link: CADisplayLink?
    private var frames: Int = 0
    private var windowStart: CFTimeInterval = 0
    private var didLogFirstFrame = false

    func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        windowStart = CACurrentMediaTime()
    }

    @objc private func tick(_ link: CADisplayLink) {
        if !didLogFirstFrame && hasKeyWindow {
            didLogFirstFrame = true
            let ms: Int = Int(((Date().timeIntervalSince1970 - ReviewTools.processStart) * 1000).rounded())
            ReviewTools.log("[PERF] launch_to_first_frame_ms=\(ms)")
        }
        frames += 1
        let now: CFTimeInterval = CACurrentMediaTime()
        let span: CFTimeInterval = now - windowStart
        guard span >= 2 else { return }
        let fps: Int = Int((Double(frames) / span).rounded())
        frames = 0
        windowStart = now
        ReviewTools.log("[PERF] t=\(ReviewTools.seconds()) screen=\(ReviewTools.screenName) level=\(ReviewTools.levelName) fps=\(fps) memMB=\(ReviewTools.memoryMB())")
    }

    private var hasKeyWindow: Bool {
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            if windowScene.windows.contains(where: { $0.isKeyWindow }) { return true }
        }
        return false
    }
}

// MARK: - -autoplay / -autoplayBad

/// A touch that SpriteKit's handlers read like a real finger. Only location and timestamp are used by
/// RowhouseBoardScene (touchesBegan/Moved/Ended and update()), so only those are overridden.
final class ReviewRobotTouch: UITouch {
    /// In the scene's own coordinates (y up).
    var robotPoint: CGPoint = .zero
    var robotTime: TimeInterval = 0
    weak var robotScene: SKScene?

    override var timestamp: TimeInterval {
        return robotTime
    }

    override func location(in node: SKNode) -> CGPoint {
        guard let scene = robotScene, node !== scene else { return robotPoint }
        return node.convert(robotPoint, from: scene)
    }

    override func previousLocation(in node: SKNode) -> CGPoint {
        return location(in: node)
    }

    override func location(in view: UIView?) -> CGPoint {
        guard let scene = robotScene, let skView = scene.view else { return .zero }
        let inSKView: CGPoint = scene.convertPoint(toView: robotPoint)
        guard let other = view, other !== skView else { return inSKView }
        return skView.convert(inSKView, to: other)
    }

    override func previousLocation(in view: UIView?) -> CGPoint {
        return location(in: view)
    }
}

/// Plays whatever board is on screen at human pace: touch began on the tray slot, ~20 moves over ~0.7 s along a
/// curve, touch ended, a white finger marker on the scene, ~1.2 s between moves. Never taps a menu.
/// Moves: RowhousePlanner.safePlan's first move (the Hint helper's planner); -autoplayBad picks the worst legal move;
/// onboarding boards get their one target (OnboardingBoards.target).
@MainActor
final class ReviewRobot {
    static let shared = ReviewRobot()

    /// The newest board that came on screen. Weak: the robot never keeps a board alive.
    private(set) weak var scene: RowhouseBoardScene?
    private var attachedAt = Date.distantPast
    private var readySince: Date?
    private var lastMoveAt = Date.distantPast
    private var loop: Task<Void, Never>?

    private let steps: Int = 20
    private let duration: Double = 0.7
    private let pause: Double = 1.2

    /// From RowhouseBoardScene.didMove(to:) in any context; hops to the main actor.
    nonisolated static func noteBoard(_ scene: RowhouseBoardScene) {
        Task { @MainActor [weak scene] in
            guard let scene = scene else { return }
            ReviewRobot.shared.attach(scene)
        }
    }

    func attach(_ board: RowhouseBoardScene) {
        guard scene !== board else { return }
        scene = board
        attachedAt = Date()
        readySince = nil
        guard ReviewTools.autoplay != .off else { return }
        ReviewTools.log("[ROBOT] t=\(ReviewTools.seconds()) board level=\(board.level.mode == "street" ? "\(board.level.id)" : board.level.mode)")
        if loop == nil {
            loop = Task { @MainActor in
                await ReviewRobot.shared.run()
            }
        }
    }

    private func run() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard let board = scene, isReady(board) else {
                readySince = nil
                continue
            }
            let now = Date()
            if readySince == nil { readySince = now }
            guard now.timeIntervalSince(attachedAt) >= 2.0,
                  now.timeIntervalSince(readySince ?? now) >= 0.8,
                  now.timeIntervalSince(lastMoveAt) >= pause else { continue }
            await playOne(board)
        }
    }

    /// On screen, drawn, not paused by an overlay or an ad, nothing in the hand, game still going.
    private func isReady(_ board: RowhouseBoardScene) -> Bool {
        guard board.view?.window != nil, board.isBuilt, board.drawnFrames >= 3 else { return false }
        guard !board.wantsPause, !board.isPaused, board.isUserInteractionEnabled else { return false }
        guard UIApplication.shared.applicationState == .active else { return false }
        return board.state.over == 0 && board.draggedSlot == nil && !board.isPickingForCrane
    }

    private func playOne(_ board: RowhouseBoardScene) async {
        let state: RowhouseState = board.state
        guard let move = await chooseMove(board, state: state) else {
            ReviewTools.log("[ROBOT] t=\(ReviewTools.seconds()) no move found")
            lastMoveAt = Date()
            return
        }
        guard scene === board, board.state == state, isReady(board),
              RowhouseEngine.canPlace(state, slot: move.slot, row: move.row, column: move.column) else { return }
        let placed: Bool = await drag(board, move: move)
        // Read before any await: the -endProbe must act in the same moment as the drop.
        let wonAtOnce: Bool = placed && board.state.over == 2
        if wonAtOnce {
            fireEndProbe(board, lateMs: 0)
        }
        lastMoveAt = Date()
        ReviewTools.log("[ROBOT] t=\(ReviewTools.seconds()) slot=\(move.slot) row=\(move.row) col=\(move.column) placed=\(placed)")
        if placed && !wonAtOnce && ReviewTools.endProbe != nil {
            await watchForLateWin(board)
        }
    }

    // MARK: -endProbe (R02 A2)

    /// The board whose win already fired the probe (one probe per board).
    private weak var probedBoard: RowhouseBoardScene?

    /// The scene normally has `over == 2` right after touchesEnded. If it only gets there a moment later, the probe
    /// still fires (within 1 s) and its line says how late, so the test result can be read correctly.
    private func watchForLateWin(_ board: RowhouseBoardScene) async {
        let start = Date()
        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard scene === board else { return }
            if board.state.over == 2 {
                let ms: Int = Int((Date().timeIntervalSince(start) * 1000).rounded())
                fireEndProbe(board, lateMs: ms)
                return
            }
            if board.state.over != 0 { return }
        }
    }

    private func fireEndProbe(_ board: RowhouseBoardScene, lateMs: Int) {
        guard let probe = ReviewTools.endProbe, probedBoard !== board else { return }
        probedBoard = board
        let level: String = board.level.mode == "street" ? "\(board.level.id)" : board.level.mode
        ReviewTools.log("[ROBOT] endProbe \(probe) win level=\(level) t=\(ReviewTools.seconds()) lateMs=\(lateMs)")
        switch probe {
        case "pause":
            NotificationCenter.default.post(name: ReviewTools.pauseProbe, object: nil)
            ReviewTools.log("[ROBOT] endProbe pause posted level=\(level) t=\(ReviewTools.seconds())")
        case "kill":
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 500_000_000)
                ReviewTools.log("[ROBOT] endProbe kill exit(0) level=\(level) t=\(ReviewTools.seconds())")
                exit(0)
            }
        default:
            break
        }
    }

    private func chooseMove(_ board: RowhouseBoardScene, state: RowhouseState) async -> RowhousePlanner.Move? {
        if board.level.mode == "tut" {
            let target: OnboardingBoards.Target = OnboardingBoards.target(step: board.level.world)
            guard let slot = state.tray.indices.first(where: { state.tray[$0] != nil }) else { return nil }
            return RowhousePlanner.Move(slot: slot, row: target.row, column: target.column)
        }
        if ReviewTools.autoplay == .worst {
            return worstMove(state)
        }
        let planned: RowhousePlanner.Move? = await Task.detached(priority: .userInitiated) {
            RowhousePlanner.safePlan(state)?.first
        }.value
        return planned ?? anyMove(state)
    }

    /// The legal move that lights the fewest lines and leaves the least healthy board (RowhousePlanner.shapeScore).
    private func worstMove(_ state: RowhouseState) -> RowhousePlanner.Move? {
        let board: RowhouseEngine.LightBoard = RowhouseEngine.light(state)
        var worst: RowhousePlanner.Move?
        var worstScore: Double = Double.greatestFiniteMagnitude
        for slot in state.tray.indices {
            guard let piece = state.tray[slot] else { continue }
            let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
            for row in 0..<8 {
                for column in 0..<8 where RowhouseEngine.canPlace(state, slot: slot, row: row, column: column) {
                    let drop = RowhouseEngine.dropLight(board, shape, row, column)
                    let score: Double = RowhousePlanner.shapeScore(drop.board) + Double(drop.lines.count) * 50
                    if score < worstScore {
                        worstScore = score
                        worst = RowhousePlanner.Move(slot: slot, row: row, column: column)
                    }
                }
            }
        }
        return worst
    }

    private func anyMove(_ state: RowhouseState) -> RowhousePlanner.Move? {
        for slot in state.tray.indices where state.tray[slot] != nil {
            for row in 0..<8 {
                for column in 0..<8 where RowhouseEngine.canPlace(state, slot: slot, row: row, column: column) {
                    return RowhousePlanner.Move(slot: slot, row: row, column: column)
                }
            }
        }
        return nil
    }

    /// The finger goes from the tray slot to the point where the scene's aim() puts the piece exactly on the target:
    /// target = start + (finger - start) * gain, raised by lift + half the piece height (RowhouseBoardScene.aim).
    /// The path bows upward so the finger always travels more than half a cell (the scene's hasTravelled rule).
    private func drag(_ board: RowhouseBoardScene, move: RowhousePlanner.Move) async -> Bool {
        guard board.state.tray.indices.contains(move.slot), let piece = board.state.tray[move.slot] else { return false }
        let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
        let start: CGPoint = board.trayCentre(move.slot)
        let centre: CGPoint = board.pieceCentre(shape, row: move.row, column: move.column)
        let lift: CGFloat = board.liftsHigh ? BoardTokens.lift : BoardTokens.lowLift
        let height: CGFloat = CGFloat(shape.height) * board.cell
        let end = CGPoint(
            x: start.x + (centre.x - start.x) / BoardTokens.gain,
            y: start.y + (centre.y - lift - height / 2 - start.y) / BoardTokens.gain)
        let control = CGPoint(x: (start.x + end.x) / 2, y: max(start.y, end.y) + board.cell * 1.6)

        let touch = ReviewRobotTouch()
        touch.robotScene = board
        touch.robotPoint = start
        touch.robotTime = ProcessInfo.processInfo.systemUptime
        let touches: Set<UITouch> = [touch]

        let marker: SKShapeNode = makeMarker()
        marker.position = start
        board.addChild(marker)

        board.touchesBegan(touches, with: nil)
        guard board.draggedSlot == move.slot else {
            marker.removeFromParent()
            return false
        }
        // The finger rests a moment on the piece, as a person's does.
        try? await Task.sleep(nanoseconds: 120_000_000)
        let stepNanos = UInt64(duration / Double(steps) * 1_000_000_000)
        for step in 1...steps {
            try? await Task.sleep(nanoseconds: stepNanos)
            guard scene === board, board.draggedSlot == move.slot else {
                marker.removeFromParent()
                return false
            }
            let t: CGFloat = CGFloat(step) / CGFloat(steps)
            let eased: CGFloat = t * t * (3 - 2 * t)
            let point: CGPoint = curve(start, control, end, eased)
            touch.robotPoint = point
            touch.robotTime = ProcessInfo.processInfo.systemUptime
            marker.position = point
            board.touchesMoved(touches, with: nil)
        }
        try? await Task.sleep(nanoseconds: 80_000_000)
        guard board.draggedSlot == move.slot else {
            marker.removeFromParent()
            return false
        }
        let before: RowhouseState = board.state
        touch.robotTime = ProcessInfo.processInfo.systemUptime
        board.touchesEnded(touches, with: nil)
        marker.run(.sequence([.fadeOut(withDuration: 0.15), .removeFromParent()]), withKey: "fade")
        return board.state != before
    }

    private func curve(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        let u: CGFloat = 1 - t
        return CGPoint(
            x: u * u * a.x + 2 * u * t * c.x + t * t * b.x,
            y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
    }

    /// The visible finger: a white circle, 44 points, half see-through, above everything on the board.
    private func makeMarker() -> SKShapeNode {
        let marker = SKShapeNode(circleOfRadius: 22)
        marker.name = "reviewFinger"
        marker.fillColor = SKColor(white: 1, alpha: 0.5)
        marker.strokeColor = SKColor(white: 1, alpha: 0.8)
        marker.lineWidth = 1.5
        marker.zPosition = 20_000
        return marker
    }
}
#endif
