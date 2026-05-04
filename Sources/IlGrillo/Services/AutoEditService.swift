import Foundation

class AutoEditService {
    static let shared = AutoEditService()

    func process(text: String, language: String, wordTimings: [Float] = []) -> String {
        var result = text

        result = FillerWords.removeFillers(from: result, language: language)
        result = PunctuationRules.fixRepeatedWords(result)
        result = PunctuationRules.applyPunctuation(to: result, wordTimings: wordTimings)
        // fixCommonErrors removed — unconditional find-and-replace introduced more
        // errors than it fixed (e.g. "their" → "there" always, "ha" → "a" always).
        // Context-aware correction belongs in a future LLM-based v2.
        result = PunctuationRules.fixSpacing(result)

        return result
    }
}