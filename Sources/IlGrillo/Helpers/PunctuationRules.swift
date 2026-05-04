import Foundation

struct PunctuationRules {

    static func applyPunctuation(to text: String, wordTimings: [Float]) -> String {
        guard !wordTimings.isEmpty else { return capitalizeSentences(text) }

        let words = text.split(separator: " ", omittingEmptySubsequences: true)
        var result = [String]()
        var gapThresholds: [Float] = wordTimings

        if gapThresholds.count < words.count {
            let padding = Array(repeating: Float(0.1), count: words.count - gapThresholds.count)
            gapThresholds.append(contentsOf: padding)
        }

        for (index, word) in words.enumerated() {
            let gap = index < gapThresholds.count ? gapThresholds[index] : 0.1
            if index > 0 {
                if gap > 0.7 {
                    result.append("\n\n")
                } else if gap > 0.3 {
                    result.append(". ")
                } else if gap > 0.15 {
                    result.append(", ")
                } else {
                    result.append(" ")
                }
            }
            result.append(String(word))
        }

        return capitalizeSentences(result.joined())
    }

    static func fixRepeatedWords(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\b(\\w+)\\s+\\1\\b", options: [.caseInsensitive]) else {
            return text
        }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1")
    }

    // fixCommonErrors removed — unconditional find-and-replace introduced more
    // errors than it fixed. Context-aware correction belongs in a future LLM-based v2.

    static func fixSpacing(_ text: String) -> String {
        var result = text
        result = result.replacingOccurrences(of: " ,", with: ",")
        result = result.replacingOccurrences(of: " .", with: ".")
        result = result.replacingOccurrences(of: "  ", with: " ")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func capitalizeSentences(_ text: String) -> String {
        guard !text.isEmpty else { return text }

        // Capitalize after sentence-ending punctuation + space, and the very first character
        let result = text
        var capitalizeNext = true

        var output = ""
        for char in result {
            if capitalizeNext && char.isLetter {
                output.append(char.uppercased())
                capitalizeNext = false
            } else {
                output.append(char)
                if char == "." || char == "!" || char == "?" {
                    capitalizeNext = true
                } else if char == "\n" {
                    capitalizeNext = true
                } else if capitalizeNext && !char.isWhitespace {
                    capitalizeNext = false
                }
            }
        }

        return output
    }
}