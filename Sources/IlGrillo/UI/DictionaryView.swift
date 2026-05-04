import SwiftUI

struct DictionaryView: View {
    @ObservedObject var store = DictionaryStore.shared
    @State private var showAddSheet = false
    @State private var searchText = ""

    var filteredWords: [DictionaryWord] {
        if searchText.isEmpty { return store.words }
        return store.words.filter {
            $0.word.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Search words...", text: $searchText)
                    .textFieldStyle(.roundedBorder)

                Button("Add") {
                    showAddSheet = true
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()

            List {
                ForEach(filteredWords) { word in
                    HStack {
                        Text(word.word)
                            .font(.body)
                        Spacer()
                        Text(word.language == "es" ? "🇨🇱" : "🇺🇸")
                            .font(.caption)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            store.remove(id: word.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddDictionaryWordView { word, language in
                store.add(word: word, language: language)
            }
        }
    }
}

struct AddDictionaryWordView: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (String, String) -> Void

    @State private var word = ""
    @State private var language = "en"

    var body: some View {
        VStack(spacing: 16) {
            Text("Add Dictionary Word")
                .font(.headline)

            TextField("Word", text: $word)
                .textFieldStyle(.roundedBorder)

            Picker("Language", selection: $language) {
                Text("English").tag("en")
                Text("Español").tag("es")
            }
            .pickerStyle(.segmented)

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)

                Button("Add") {
                    onAdd(word, language)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding()
        .frame(width: 300)
    }
}