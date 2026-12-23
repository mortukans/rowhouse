import XCTest

/// R02 screenshots through XCUITest. Apps started with `simctl launch` on the review Mac stayed "inactive" for SwiftUI,
/// so cards and sheets opened after launch never reached the screen in the pictures. XCUIApplication.launch()
/// brings the app to the front as a player's tap would.
///
/// The list comes from the review script in the runner's environment (xcodebuild passes TEST_RUNNER_SHOTS as SHOTS):
/// entries "name|wait seconds|launch arguments" separated by ";;". Each picture is a kept attachment "shot-<name>".
final class CaptureTests: XCTestCase {
    func testShots() {
        continueAfterFailure = true
        let list: String = ProcessInfo.processInfo.environment["SHOTS"] ?? ""
        let entries: [String] = list.components(separatedBy: ";;").filter { !$0.isEmpty }
        XCTAssertFalse(entries.isEmpty, "SHOTS is empty")
        let app = XCUIApplication()
        for entry in entries {
            let parts: [String] = entry.components(separatedBy: "|")
            guard parts.count >= 3 else { continue }
            let name: String = parts[0]
            let wait: UInt32 = UInt32(parts[1]) ?? 8
            let arguments: [String] = ["-preview"] + parts[2].split(separator: " ").map(String.init)
            app.terminate()
            app.launchArguments = arguments
            app.launch()
            sleep(wait)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "shot-" + name
            shot.lifetime = .keepAlways
            add(shot)
            print("[CAPTURE] " + name + " <- " + arguments.joined(separator: " "))
        }
        app.terminate()
    }
}
