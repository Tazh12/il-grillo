import Foundation
import Combine

struct DictionaryWord: Codable, Identifiable, Equatable {
    let id: UUID
    var word: String
    var language: String

    init(id: UUID = UUID(), word: String, language: String) {
        self.id = id
        self.word = word
        self.language = language
    }
}

@MainActor
class DictionaryStore: ObservableObject {
    static let shared = DictionaryStore()

    @Published var words: [DictionaryWord] = []

    private let fileURL: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("IlGrillo")
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        fileURL = appDir.appendingPathComponent("dictionary.json")
        load()
    }

    func add(word: String, language: String) {
        let entry = DictionaryWord(word: word, language: language)
        words.append(entry)
        save()
    }

    func remove(at offsets: IndexSet) {
        words.remove(atOffsets: offsets)
        save()
    }

    func remove(id: UUID) {
        words.removeAll { $0.id == id }
        save()
    }

    /// Returns all words for a given language, for use as WhisperKit context.
    func words(for language: String) -> [String] {
        words.filter { $0.language == language }.map { $0.word }
    }

    // MARK: - Persistence

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            words = try JSONDecoder().decode([DictionaryWord].self, from: data)
        } catch {
            print("DictionaryStore: failed to load — \(error)")
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(words)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("DictionaryStore: failed to save — \(error)")
        }
    }
}
