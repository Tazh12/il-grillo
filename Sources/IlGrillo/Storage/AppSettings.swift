import Foundation
import SwiftUI

class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @AppStorage("language") var language: String = "en"

    @AppStorage("whisperModel") var whisperModel: String = "whisper-small"
    @AppStorage("selectedMicrophoneUID") var selectedMicrophoneUID: String = ""

    @AppStorage("dictationHotkey") var dictationHotkey: String = "Cmd+Shift+D"
    @AppStorage("languageToggleHotkey") var languageToggleHotkey: String = "Cmd+Shift+L"
    @AppStorage("useToggleMode") var useToggleMode: Bool = false

    @AppStorage("showFloatingMic") var showFloatingMic: Bool = true
    @AppStorage("autoEditEnabled") var autoEditEnabled: Bool = true
    @AppStorage("launchAtLogin") var launchAtLogin: Bool = false

    /// `"local"` = WhisperKit on-device; `"groq"` = Groq Cloud ASR.
    @AppStorage("transcriptionBackend") var transcriptionBackend: String = "local"
    @AppStorage("groqTranscriptionModel") var groqTranscriptionModel: String = "whisper-large-v3-turbo"
    @AppStorage("groqPolishModel") var groqPolishModel: String = "llama-3.3-70b-versatile"
    @AppStorage("groqPolishEnabled") var groqPolishEnabled: Bool = true

    var usesGroqTranscription: Bool { transcriptionBackend == "groq" }

    static let modelOptions: [(key: String, name: String, size: String)] = [
        ("whisper-tiny", "Tiny", "~75 MB"),
        ("whisper-small", "Small", "~244 MB"),
        ("whisper-medium", "Medium", "~770 MB"),
        ("whisper-large-v3", "Large v3", "~1.5 GB")
    ]

    static let modelSizes: [String: Int64] = [
        "whisper-tiny": 75_000_000,
        "whisper-small": 244_000_000,
        "whisper-medium": 770_000_000,
        "whisper-large-v3": 1_500_000_000
    ]
}
