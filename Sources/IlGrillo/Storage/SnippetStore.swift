import Foundation
import Combine

struct Snippet: Codable, Identifiable, Equatable {
    let id: UUID
    var trigger: String
    var content: String

    init(id: UUID = UUID(), trigger: String, content: String) {
        self.id = id
        self.trigger = trigger
        self.content = content
    }
}

@MainActor
class SnippetStore: ObservableObject {
    static let shared = SnippetStore()

    @Published var snippets: [Snippet] = []

    private let fileURL: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("IlGrillo")
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        fileURL = appDir.appendingPathComponent("snippets.json")
        load()
    }

    func add(trigger: String, content: String) {
        let snippet = Snippet(trigger: trigger, content: content)
        snippets.append(snippet)
        save()
    }

    func update(id: UUID, trigger: String, content: String) {
        guard let index = snippets.firstIndex(where: { $0.id == id }) else { return }
        snippets[index].trigger = trigger
        snippets[index].content = content
        save()
    }

    func remove(at offsets: IndexSet) {
        snippets.remove(atOffsets: offsets)
        save()
    }

    func remove(id: UUID) {
        snippets.removeAll { $0.id == id }
        save()
    }

    /// Expands snippet triggers found in text.
    func expandSnippets(in text: String) -> String {
        var result = text
        for snippet in snippets {
            result = result.replacingOccurrences(of: snippet.trigger, with: snippet.content)
        }
        return result
    }

    // MARK: - Persistence

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            snippets = try JSONDecoder().decode([Snippet].self, from: data)
        } catch {
            print("SnippetStore: failed to load — \(error)")
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(snippets)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("SnippetStore: failed to save — \(error)")
        }
    }
}
