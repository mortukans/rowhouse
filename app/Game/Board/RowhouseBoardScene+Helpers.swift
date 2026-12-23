import SpriteKit
import UIKit

/// The parts of the helpers that only show things: lift away (crane, revive), the hint, the delayed messages.
extension RowhouseBoardScene {
    func liftAway(_ indices: [Int]) {
        for index in indices {
            guard let node = houses[index] else { continue }
            houses[index] = nil
            node.zPosition = 64 + CGFloat(index)
            node.setLight(1, night: false, duration: 0.05)
            let up = SKAction.group([.moveBy(x: 0, y: 260, duration: 0.52), .fadeOut(withDuration: 0.52)])
            up.timingMode = .easeIn
            node.run(.sequence([.wait(forDuration: Double(index & 7) * 0.03), up, .removeFromParent()]))
            particles.burst(at: middle(index), colour: SKColor(red: 1, green: 0.914, blue: 0.812, alpha: 1), count: 8)
        }
        run(.wait(forDuration: 0.05)) { [weak self] in
            guard let self = self else { return }
            self.relinkHouses()
            for index in 0..<64 { self.showMailbox(index) }
            self.updateWindows(animated: true)
            self.updateBulbs(animated: true)
            self.showTray(animated: false)
        }
    }

    /// Plans on a background thread, then shows the first move until the next touch.
    /// `shown` is called once on the main thread: true when a hint is on the board (charge it then), false when not.
    func showHint(shown: @escaping (Bool) -> Void) {
        let current: RowhouseState = state
        isHintRunning = true
        Task { @MainActor [weak self] in
            defer { self?.isHintRunning = false }
            let plan = await Task.detached(priority: .userInitiated) { RowhousePlanner.safePlan(current) }.value
            guard let self = self, self.state == current, self.draggedSlot == nil,
                  let move = plan?.first, let piece = current.tray[move.slot] else {
                shown(false)
                return
            }
            self.clearHint()
            let shape: RowhouseEngine.Shape = RowhouseEngine.shapes[piece.s]
            let node: SKNode = self.pieceNode(piece, size: self.cell, light: 0)
            node.name = "hint"
            node.alpha = 0.68
            node.zPosition = 70
            node.position = self.pieceCentre(shape, row: move.row, column: move.column)
            node.run(.repeatForever(.sequence([.fadeAlpha(to: 0.82, duration: 0.6), .fadeAlpha(to: 0.54, duration: 0.6)])), withKey: "pulse")
            self.houseLayer.addChild(node)
            self.onSound?("hint")
            shown(true)
        }
    }

    /// A hint is on the board or on its way: another tap must not pay for a second one (R01 B-007).
    var hasHint: Bool { return isHintRunning || houseLayer.childNode(withName: "hint") != nil }

    func clearHint() {
        houseLayer.childNode(withName: "hint")?.removeFromParent()
    }

    func message(_ kind: String, _ number: Int, after delay: TimeInterval, sound: String? = nil) {
        run(.wait(forDuration: delay)) { [weak self] in
            if let sound = sound { self?.onSound?(sound) }
            self?.onMessage?(kind, number)
        }
    }
}

enum RowhouseHaptic {
    /// pick up: light. place: medium. no_fit: soft. line_clear: two light. combo: medium.
    /// street_party: rich pattern, 5 beats. night_falls: slow swell.
    case tick, light, soft, medium, double, party, swell
}
