import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "mic.badge.plus")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)

            Text("Il Grillo")
                .font(.largeTitle)
                .bold()

            Text("Version 1.0.0")
                .foregroundColor(.secondary)

            Text("macOS Voice Dictation App")
                .font(.headline)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Label("Bilingual dictation (English / Español)", systemImage: "globe")
                Label("WhisperKit-powered transcription", systemImage: "waveform")
                Label("AI auto-editing with punctuation", systemImage: "text.and.cursor")
                Label("System-wide text injection", systemImage: "arrow.right.doc.on.clipboard")
            }
            .font(.caption)
            .foregroundColor(.secondary)

            Spacer()

            Text("Built with SwiftUI • WhisperKit")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(40)
    }
}