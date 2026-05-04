import Foundation

struct FillerWords {
    static let english: Set<String> = [
        "umm", "uh", "like", "you know", "sort of", "kind of", "actually",
        "basically", "literally", "honestly", "well", "so", "anyway"
    ]

    static let spanish: Set<String> = [
        "o sea", "este", "eh", "bueno", "como", "digamos", "mm",
        "entonces", "pues", "viste", "sabes"
    ]

    static func fillers(for language: String) -> Set<String> {
        language == "es" ? spanish : english
    }

    static func removeFillers(from text: String, language: String) -> String {
        var result = text
        let fillers = fillers(for: language)
        let pattern = fillers
            .sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
        guard let regex = try? NSRegularExpression(pattern: "\\b(?:\(pattern))\\b", options: [.caseInsensitive]) else {
            return result
        }
        result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "")
        result = result.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
        return result
    }
}