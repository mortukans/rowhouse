import SpriteKit
import SwiftUI

/// Where the pointing hand starts (tray) and ends (under the target), in scene coordinates (y up).
struct OnboardingHandTips: Equatable {
    let start: CGPoint
    let end: CGPoint
}

/// Runs the three practice boards. The board itself is the real RowhouseBoardScene with a hand-made state,
/// so every drop goes through RowhouseEngine.place exactly as in the game.
/// Flow from ui.js: tutorial(n) → tutMove (done text) → won → next step after 0.7 s (1.5 s after a party).
/// A drop anywhere else does not teach the lesson: the same step starts again (the prototype restarts on a loss).
@MainActor
final class OnboardingModel: ObservableObject {
    @Published private(set) var step: Int
    @Published private(set) var scene: RowhouseBoardScene
    /// Goes up with every new scene, so the SpriteView is rebuilt.
    @Published private(set) var sceneID: Int = 0
    /// The step's drop was made: Mayor Mittens is happy and says the "done" line.
    @Published private(set) var isSolved: Bool = false
    /// Step 3 is solved and its party has played: "Open my town" is shown.
    @Published private(set) var isFinished: Bool = false
    @Published private(set) var isPartyShown: Bool = false

    /// When the current step started; the hand loop counts from here.
    private(set) var startedAt: Date = Date()
    private var isRestarting: Bool = false
    private weak var services: GameServices?
    private var flow: Task<Void, Never>?
    private var signTask: Task<Void, Never>?
    private var hintLoop: Task<Void, Never>?
    /// The highest step already sent as `tutorial_step`, so a restarted step or a second onAppear sends nothing (R01 B-053).
    private var loggedStep: Int = 0

    init(step: Int = 1) {
        let first: Int = min(OnboardingBoards.stepCount, max(1, step))
        self.step = first
        self.scene = OnboardingBoards.scene(step: first)
        wire(scene)
    }

    // MARK: Life cycle

    func start(services: GameServices) {
        if self.services == nil {
            self.services = services
            applySettings(to: scene)
        }
        logStep()
        guard hintLoop == nil else { return }
        // The ghost of the right drop pulses on the board, as `G.hint` in the prototype. It goes on every touch
        // (the scene clears it) and comes back while the piece rests in the tray.
        hintLoop = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard self != nil else { return }
                self?.ensureHint()
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }

    func stop() {
        hintLoop?.cancel()
        hintLoop = nil
        flow?.cancel()
        flow = nil
        signTask?.cancel()
        signTask = nil
    }

    // MARK: Steps

    func go(to n: Int) {
        flow?.cancel()
        flow = nil
        let next: RowhouseBoardScene = OnboardingBoards.scene(step: n)
        applySettings(to: next)
        wire(next)
        step = n
        isSolved = false
        isFinished = false
        isPartyShown = false
        isRestarting = false
        startedAt = Date()
        scene = next
        sceneID += 1
        logStep()
    }

    /// `tutorial_step` (kit event) once per step reached, 1...3. Also for Settings "How to play" (a new model each time).
    private func logStep() {
        guard step > loggedStep, let services = services else { return }
        loggedStep = step
        services.analytics.log(.tutorialStep(step))
    }

    private func applySettings(to scene: RowhouseBoardScene) {
        guard let services = services else { return }
        let progress: RowhouseProgress = services.save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
        scene.liftsHigh = progress.liftsHigh
        // A pass light falls back to Candle when the pass has ended (R01 B-046).
        let chosen: RHSkin = RHSkin(rawValue: services.save.data.selectedSkin) ?? .candle
        scene.skin = chosen.isPassOnly && !services.store.isPass ? RHSkin.candle.rawValue : chosen.rawValue
    }

    private func wire(_ scene: RowhouseBoardScene) {
        scene.onSound = { [weak self] (name: String) in
            self?.services?.audio.play(SoundName(name))
        }
        scene.onHaptic = { [weak self] (kind: RowhouseHaptic) in
            self?.vibrate(kind)
        }
        scene.onMove = { [weak self, weak scene] (_: RowhouseEvents) in
            guard let self = self, let scene = scene, scene === self.scene else { return }
            self.moved(scene.state)
        }
        scene.onEnd = { [weak self, weak scene] (state: RowhouseState) in
            guard let self = self, let scene = scene, scene === self.scene else { return }
            self.ended(state)
        }
        scene.onMessage = { [weak self, weak scene] (kind: String, _: Int) in
            guard let self = self, let scene = scene, scene === self.scene, kind == "party" else { return }
            self.showParty()
        }
    }

    /// tutMove in ui.js: the done line as soon as the winning piece lands.
    private func moved(_ state: RowhouseState) {
        if state.over == 2 {
            isSolved = true
            return
        }
        // Dropped somewhere else: the board would go on with a dealt tray. Start the step again instead.
        guard !isRestarting else { return }
        isRestarting = true
        scene.isUserInteractionEnabled = false
        let again: Int = step
        flow?.cancel()
        flow = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            self?.go(to: again)
        }
    }

    /// UI.won for a tutorial: the next board, or after the third one the "Open my town" button.
    private func ended(_ state: RowhouseState) {
        guard state.over == 2 else { return } // a loss can only follow a missed drop, which already restarts
        let wait: Double = state.parties > 0 ? 1.5 : 0.7
        let current: Int = step
        flow?.cancel()
        flow = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled, let self = self else { return }
            if current < OnboardingBoards.stepCount {
                self.go(to: current + 1)
            } else {
                self.isFinished = true
            }
        }
    }

    private func showParty() {
        isPartyShown = true
        signTask?.cancel()
        signTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_100_000_000)
            guard !Task.isCancelled else { return }
            self?.isPartyShown = false
        }
    }

    // MARK: The hint and the hand

    private var isWaitingForDrop: Bool {
        return scene.isBuilt && !isSolved && !isRestarting && scene.state.over == 0 && scene.draggedSlot == nil
    }

    private func ensureHint() {
        let scene: RowhouseBoardScene = self.scene
        guard isWaitingForDrop, let piece = scene.state.tray[1],
              scene.houseLayer.childNode(withName: "hint") == nil else { return }
        let target: OnboardingBoards.Target = OnboardingBoards.target(step: step)
        let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
        // One holder named "hint" (the scene removes it by name on touch): the pulsing ghost houses,
        // and over them a steady white outline around the gap, like the drag ghost.
        let holder = SKNode()
        holder.name = "hint"
        holder.zPosition = 70
        holder.position = scene.pieceCentre(shape, row: target.row, column: target.column)
        let houses: SKNode = scene.pieceNode(piece, size: scene.cell, light: 0)
        houses.alpha = 0.68
        let pulse = SKAction.repeatForever(.sequence([.fadeAlpha(to: 0.82, duration: 0.6), .fadeAlpha(to: 0.54, duration: 0.6)]))
        houses.run(pulse, withKey: "pulse")
        holder.addChild(houses)
        let outline = SKShapeNode(path: Self.hintOutlinePath(shape, cell: scene.cell))
        outline.strokeColor = UIColor(white: 1, alpha: 0.92)
        outline.fillColor = .clear
        outline.lineWidth = 2.2
        outline.lineCap = .round
        outline.lineJoin = .round
        outline.isAntialiased = true
        outline.zPosition = 5
        holder.addChild(outline)
        scene.houseLayer.addChild(holder)
    }

    /// The outer edge of the target cells, around the piece's own middle (the same frame pieceNode uses:
    /// a cell spans x (column - width/2) * cell ... +cell, y (height/2 - row - 1) * cell ... +cell).
    /// A full rectangle gets one rounded rect; other shapes get their outer edge segments.
    private static func hintOutlinePath(_ shape: RowhouseEngine.Shape, cell s: CGFloat) -> CGPath {
        let inset: CGFloat = 1
        let halfW: CGFloat = CGFloat(shape.width) / 2 * s
        let halfH: CGFloat = CGFloat(shape.height) / 2 * s
        if shape.cells.count == shape.width * shape.height {
            let rect = CGRect(x: -halfW + inset, y: -halfH + inset, width: halfW * 2 - inset * 2, height: halfH * 2 - inset * 2)
            let radius: CGFloat = min(4, rect.width / 2, rect.height / 2)
            return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        var filled = Set<Int>()
        for part in shape.cells { filled.insert(part.row * 64 + part.column) }
        func has(_ row: Int, _ column: Int) -> Bool {
            guard row >= 0, column >= 0 else { return false }
            return filled.contains(row * 64 + column)
        }
        let path = CGMutablePath()
        for part in shape.cells {
            let left: CGFloat = CGFloat(part.column) * s - halfW
            let right: CGFloat = left + s
            let top: CGFloat = halfH - CGFloat(part.row) * s
            let bottom: CGFloat = top - s
            if !has(part.row - 1, part.column) {
                path.move(to: CGPoint(x: left + inset, y: top - inset))
                path.addLine(to: CGPoint(x: right - inset, y: top - inset))
            }
            if !has(part.row + 1, part.column) {
                path.move(to: CGPoint(x: left + inset, y: bottom + inset))
                path.addLine(to: CGPoint(x: right - inset, y: bottom + inset))
            }
            if !has(part.row, part.column - 1) {
                path.move(to: CGPoint(x: left + inset, y: top - inset))
                path.addLine(to: CGPoint(x: left + inset, y: bottom + inset))
            }
            if !has(part.row, part.column + 1) {
                path.move(to: CGPoint(x: right - inset, y: top - inset))
                path.addLine(to: CGPoint(x: right - inset, y: bottom + inset))
            }
        }
        return path
    }

    /// `UI.hand` in ui.js: from the middle tray slot to just under the target, where the finger is when the
    /// lifted piece sits on the gap. Tips are the fingertip; nil hides the hand (dragging, solved, not laid out).
    func handTips() -> OnboardingHandTips? {
        guard isWaitingForDrop, let piece = scene.state.tray[1] else { return nil }
        let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
        let target: OnboardingBoards.Target = OnboardingBoards.target(step: step)
        let tray: CGPoint = scene.trayCentre(1)
        let centre: CGPoint = scene.pieceCentre(shape, row: target.row, column: target.column)
        let bottom: CGFloat = centre.y - CGFloat(shape.height) * scene.cell / 2
        return OnboardingHandTips(
            start: CGPoint(x: tray.x + 5, y: tray.y - 6),
            end: CGPoint(x: centre.x + 5, y: bottom - 32))
    }

    // MARK: Feel

    func playButton() {
        services?.audio.play(SoundName("button"))
    }

    private func vibrate(_ kind: RowhouseHaptic) {
        guard let haptics = services?.haptics else { return }
        switch kind {
        case .tick, .soft: haptics.tick()
        case .light, .double: haptics.tap()
        case .medium: haptics.thump()
        case .party: haptics.boom(strength: 0.5)
        case .swell: haptics.boom(strength: 0.3)
        }
    }
}
