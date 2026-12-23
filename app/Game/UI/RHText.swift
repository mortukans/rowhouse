import Foundation

/// The game's words from Resources/strings.en.json (R01 B-049), looked up by a dotted key such as "toast.noAd".
/// Placeholders are written in braces, as in the package copy: "Best {n}" with ["n": "12"].
/// A key that is missing comes back as the key itself, so a gap shows up in review instead of an empty line.
enum RHText {
    private static let root: [String: Any] = {
        guard let url = Bundle.main.url(forResource: "strings.en", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return [:]
        }
        return object
    }()

    /// The text at `key`, with every "{name}" in it replaced by `values[name]`.
    static func string(_ key: String, _ values: [String: String] = [:]) -> String {
        var node: Any? = root
        for part in key.split(separator: ".") {
            guard let table = node as? [String: Any] else {
                node = nil
                break
            }
            node = table[String(part)]
        }
        guard var text = node as? String else { return key }
        for (name, value) in values {
            text = text.replacingOccurrences(of: "{" + name + "}", with: value)
        }
        return text
    }

    /// Short form for the one-number texts: "{n}" becomes `n`.
    static func string(_ key: String, n: Int) -> String {
        return string(key, ["n": String(n)])
    }
}
