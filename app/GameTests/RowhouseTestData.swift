import Foundation

/// Finds the JSON files the tests compare against. First the test bundle (XcodeGen copies .json from GameTests and
/// Resources/levels.json there), then the source tree next to this file, which also exists on CI.
final class RowhouseTestData {
    struct MissingFile: Error, CustomStringConvertible {
        let name: String
        var description: String { return "\(name).json is neither in the test bundle nor in the source tree" }
    }

    static func data(_ name: String) throws -> Data {
        if let url = Bundle(for: RowhouseTestData.self).url(forResource: name, withExtension: "json") {
            return try Data(contentsOf: url)
        }
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let candidates = [
            here.appendingPathComponent("\(name).json"),
            here.deletingLastPathComponent().appendingPathComponent("Resources").appendingPathComponent("\(name).json")
        ]
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            return try Data(contentsOf: url)
        }
        throw MissingFile(name: name)
    }
}
