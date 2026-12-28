import XCTest

/// 1.0.1: a lost Daily counts toward the games played before the consent questions (only won Dailies did).
@MainActor
final class RowhouseR101Tests: XCTestCase {

    private func makeSave() -> SaveStore {
        return SaveStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent("r101-\(UUID().uuidString)"))
    }

    func testLostDailiesAreCounted() {
        let save = makeSave()
        let economy = Economy(save: save, config: RemoteConfig(hostedURL: nil), analytics: ConsoleAnalytics())
        XCTAssertEqual(save.data.dailyGamesLost, 0)
        economy.recordDailyLoss()
        economy.recordDailyLoss()
        XCTAssertEqual(save.data.dailyGamesLost, 2)
    }

    /// COPY of GameServices.enoughGamesForConsent: won + lost Dailies. Three lost Dailies bring the questions.
    func testThreeLostDailiesMakeConsentDue() {
        let values = RemoteConfigValues()
        let lost: Int = 3
        let won: Int = 0
        XCTAssertFalse(values.isConsentDue(progressLevel: 0, dailyBlocksDone: won + 2, classicRunsDone: 0))
        XCTAssertTrue(values.isConsentDue(progressLevel: 0, dailyBlocksDone: won + lost, classicRunsDone: 0))
        XCTAssertTrue(values.isConsentDue(progressLevel: 0, dailyBlocksDone: 1 + 2, classicRunsDone: 0), "mixed won and lost")
    }

    /// Saves from 1.0 have no dailyGamesLost key: they still load, with 0; merging two devices keeps the higher count.
    func testOldSavesLoadAndMergeKeepsTheHigherCount() throws {
        let json = Data("{\"coins\":40,\"dailyDoneKeys\":[\"2026-12-27\"]}".utf8)
        let old: SaveData = try JSONDecoder().decode(SaveData.self, from: json)
        XCTAssertEqual(old.dailyGamesLost, 0)
        XCTAssertEqual(old.coins, 40)
        var a = SaveData(); a.dailyGamesLost = 4
        var b = SaveData(); b.dailyGamesLost = 1
        XCTAssertEqual(SaveData.merged(a, b).dailyGamesLost, 4)
        XCTAssertEqual(SaveData.merged(b, a).dailyGamesLost, 4)
    }
}
