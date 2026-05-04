import SwiftUI

struct SnippetListView: View {
    @ObservedObject var store = SnippetStore.shared
    @State private var showAddSheet = false
    @State private var editingSnippet: Snippet?
    @State private var showEditSheet = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Voice Snippets")
                    .font(.headline)
                Spacer()
                Button("Add") {
                    showAddSheet = true
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()

            List {
                ForEach(store.snippets) { snippet in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("\"\(snippet.trigger)\"")
                                .font(.headline)
                                .foregroundColor(.accentColor)
                            Text("→")
                                .foregroundColor(.secondary)
                            Text(snippet.content)
                                .font(.body)
                                .lineLimit(1)
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            store.remove(id: snippet.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            editingSnippet = snippet
                            showEditSheet = true
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .tint(.orange)
                    }
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddSnippetView(onSave: { trigger, content in
                store.add(trigger: trigger, content: content)
            })
        }
        .sheet(isPresented: $showEditSheet) {
            if let snippet = editingSnippet {
                EditSnippetView(snippet: snippet) { trigger, content in
                    store.update(id: snippet.id, trigger: trigger, content: content)
                }
            }
        }
    }
}

struct AddSnippetView: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (String, String) -> Void

    @State private var trigger = ""
    @State private var content = ""

    var body: some View {
        VStack(spacing: 16) {
            Text("New Snippet")
                .font(.headline)

            TextField("Trigger phrase", text: $trigger)
                .textFieldStyle(.roundedBorder)

            TextField("Expanded content", text: $content, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...6)

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)

                Button("Save") {
                    onSave(trigger, content)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(trigger.trimmingCharacters(in: .whitespaces).isEmpty
                          || content.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding()
        .frame(width: 320)
    }
}

struct EditSnippetView: View {
    @Environment(\.dismiss) private var dismiss
    let snippet: Snippet
    let onSave: (String, String) -> Void

    @State private var trigger: String
    @State private var content: String

    init(snippet: Snippet, onSave: @escaping (String, String) -> Void) {
        self.snippet = snippet
        self.onSave = onSave
        _trigger = State(initialValue: snippet.trigger)
        _content = State(initialValue: snippet.content)
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Edit Snippet")
                .font(.headline)

            TextField("Trigger phrase", text: $trigger)
                .textFieldStyle(.roundedBorder)

            TextField("Expanded content", text: $content, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...6)

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)

                Button("Save") {
                    onSave(trigger, content)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(trigger.trimmingCharacters(in: .whitespaces).isEmpty
                          || content.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding()
        .frame(width: 320)
    }
}