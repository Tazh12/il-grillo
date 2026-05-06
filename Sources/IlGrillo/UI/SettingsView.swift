import SwiftUI
import AVFoundation

struct SettingsView: View {
    private var settings = AppSettings.shared
    @State private var selectedTab = 0
    @State private var modelDownloadProgress: Float = 0.0
    @State private var isDownloadingModel = false
    @State private var downloadedModels: Set<String> = []

    var body: some View {
        TabView(selection: $selectedTab) {
            GeneralSettingsTab()
                .tabItem { Label("General", systemImage: "gear") }
                .tag(0)

            AudioSettingsTab(
                modelDownloadProgress: $modelDownloadProgress,
                isDownloadingModel: $isDownloadingModel,
                downloadedModels: $downloadedModels
            )
            .tabItem { Label("Audio", systemImage: "waveform") }
            .tag(1)

            DictionaryView()
                .tabItem { Label("Dictionary", systemImage: "book") }
                .tag(2)

            SnippetListView()
                .tabItem { Label("Snippets", systemImage: "text.insert") }
                .tag(3)
        }
        .frame(width: 520, height: 400)
        .onAppear {
            checkDownloadedModels()
        }
    }

    private func checkDownloadedModels() {
        for option in AppSettings.modelOptions {
            if SpeechRecognitionService.shared.isModelDownloaded(option.key) {
                downloadedModels.insert(option.key)
            }
        }
    }
}

// MARK: - General Tab (Language + Hotkeys + Preferences merged)

struct GeneralSettingsTab: View {
    @AppStorage("language") private var language: String = "en"
    @AppStorage("languageToggleHotkey") private var languageToggleHotkey: String = "Cmd+Shift+L"
    @AppStorage("dictationHotkey") private var dictationHotkey: String = "Cmd+Shift+D"
    @AppStorage("useToggleMode") private var useToggleMode: Bool = false
    @AppStorage("autoEditEnabled") private var autoEditEnabled: Bool = true
    @AppStorage("showFloatingMic") private var showFloatingMic: Bool = true
    @AppStorage("launchAtLogin") private var launchAtLogin: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GroupBox("Language") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Active Language", selection: $language) {
                            Text("🇺🇸 English (US)").tag("en")
                            Text("🇨🇱 Español (Chile)").tag("es")
                        }
                        .pickerStyle(.radioGroup)

                        HotkeyRecorder(hotkey: $languageToggleHotkey, label: "Toggle language")
                    }
                    .padding(.vertical, 4)
                }

                GroupBox("Dictation") {
                    VStack(alignment: .leading, spacing: 12) {
                        HotkeyRecorder(hotkey: $dictationHotkey, label: "Dictation hotkey")

                        Toggle(isOn: $useToggleMode) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Toggle mode")
                                Text("Press once to start recording, press again to stop")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                GroupBox("Preferences") {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Auto-edit transcription", isOn: $autoEditEnabled)
                        Toggle("Show floating mic overlay", isOn: $showFloatingMic)
                        Toggle("Launch at login", isOn: $launchAtLogin)
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding()
        }
        .onChange(of: dictationHotkey) { _, newValue in
            GlobalHotkeyService.shared.registerHotkey(
                keyCombo: GlobalHotkeyService.shared.parseHotkey(newValue), for: .dictation)
        }
        .onChange(of: languageToggleHotkey) { _, newValue in
            GlobalHotkeyService.shared.registerHotkey(
                keyCombo: GlobalHotkeyService.shared.parseHotkey(newValue), for: .languageToggle)
        }
    }
}

// MARK: - Audio Tab

struct AudioSettingsTab: View {
    @AppStorage("transcriptionBackend") private var transcriptionBackend: String = "local"
    @AppStorage("whisperModel") private var selectedModel: String = "whisper-small"
    @AppStorage("groqTranscriptionModel") private var groqTranscriptionModel: String = "whisper-large-v3-turbo"
    @AppStorage("groqPolishModel") private var groqPolishModel: String = "llama-3.3-70b-versatile"
    @AppStorage("groqPolishEnabled") private var groqPolishEnabled: Bool = true

    @Binding var modelDownloadProgress: Float
    @Binding var isDownloadingModel: Bool
    @Binding var downloadedModels: Set<String>

    @StateObject private var audioCapture = AudioCaptureService.shared
    @State private var availableMics: [(uid: String, name: String)] = []
    @State private var selectedMicUID: String = "default"
    @State private var groqAPIKeyField: String = ""
    @State private var keychainRevision = 0

    private var usesGroq: Bool { transcriptionBackend == "groq" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GroupBox("Transcription") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Engine", selection: $transcriptionBackend) {
                            Text("On-device (WhisperKit)").tag("local")
                            Text("Groq Cloud").tag("groq")
                        }
                        .pickerStyle(.radioGroup)

                        if usesGroq {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .firstTextBaseline) {
                                    SecureField("Groq API key", text: $groqAPIKeyField)
                                        .textFieldStyle(.roundedBorder)
                                    Button("Save key") {
                                        GroqAPIKeyStore.setKey(groqAPIKeyField)
                                        keychainRevision += 1
                                    }
                                    .disabled(groqAPIKeyField.isEmpty)
                                }
                                if GroqAPIKeyStore.hasKey() {
                                    HStack {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.green)
                                        Text("API key stored in Keychain")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Button("Remove key") {
                                            GroqAPIKeyStore.deleteKey()
                                            groqAPIKeyField = ""
                                            keychainRevision += 1
                                        }
                                        .font(.caption)
                                    }
                                }

                                TextField("ASR model", text: $groqTranscriptionModel)
                                    .textFieldStyle(.roundedBorder)

                                TextField("Polish model (chat)", text: $groqPolishModel)
                                    .textFieldStyle(.roundedBorder)

                                Toggle("AI polish (Llama)", isOn: $groqPolishEnabled)

                                Text(
                                    "When Groq Cloud is enabled, microphone audio is sent to Groq for transcription."
                                    + " If polish is on, transcript text is also sent for cleanup."
                                    + " Offline use requires On-device (WhisperKit)."
                                )
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            }

                            Divider().padding(.vertical, 4)

                            Text(
                                "\"Auto-edit transcription\" (General tab) applies to WhisperKit,"
                                + " or to Groq when AI polish is off."
                            )
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if !usesGroq {
                    GroupBox("Whisper Model") {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(AppSettings.modelOptions, id: \.key) { option in
                                ModelRow(
                                    option: option,
                                    isSelected: selectedModel == option.key,
                                    isDownloaded: downloadedModels.contains(option.key),
                                    isDownloading: isDownloadingModel && selectedModel == option.key,
                                    progress: modelDownloadProgress,
                                    onSelect: {
                                        selectModel(option.key)
                                    }
                                )
                            }

                            if isDownloadingModel {
                                ProgressView(value: modelDownloadProgress) {
                                    Text("Downloading model... \(Int(modelDownloadProgress * 100))%")
                                        .font(.caption)
                                }
                                .progressViewStyle(.linear)
                                .padding(.top, 8)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                GroupBox("Microphone") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Input Device", selection: $selectedMicUID) {
                            ForEach(availableMics, id: \.uid) { mic in
                                Text(mic.name).tag(mic.uid)
                            }
                        }
                        .onChange(of: selectedMicUID) { _, newValue in
                            audioCapture.selectMicrophone(uid: newValue)
                        }

                        VStack(spacing: 4) {
                            HStack {
                                Text("Input Level")
                                    .font(.caption)
                                Spacer()
                                Text("\(Int(audioCapture.inputLevel * 100))%")
                                    .font(.caption)
                                    .monospacedDigit()
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(Color.gray.opacity(0.2))
                                        .frame(height: 8)
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(levelColor(audioCapture.inputLevel))
                                        .frame(width: geo.size.width * CGFloat(audioCapture.inputLevel),
                                               height: 8)
                                }
                            }
                            .frame(height: 8)
                        }
                    }
                    .padding(.vertical, 4)
                }

                TestDictationSection()
            }
            .padding()
        }
        .onAppear {
            if GroqAPIKeyStore.hasKey() {
                groqAPIKeyField = GroqAPIKeyStore.getKey() ?? ""
            }
            loadMicrophones()
            startLevelMeter()
        }
        .onDisappear {
            audioCapture.stopMonitoring()
        }
        .onChange(of: transcriptionBackend) { _, newValue in
            if newValue == "groq", GroqAPIKeyStore.hasKey() {
                groqAPIKeyField = GroqAPIKeyStore.getKey() ?? ""
            }
        }
    }

    private func loadMicrophones() {
        availableMics = audioCapture.availableMicrophones()
        let saved = UserDefaults.standard.string(forKey: "selectedMicrophoneUID") ?? "default"
        selectedMicUID = availableMics.contains(where: { $0.uid == saved }) ? saved : "default"
    }

    private func startLevelMeter() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            audioCapture.startMonitoring()
        }
    }

    private func selectModel(_ key: String) {
        guard key != selectedModel else { return }
        selectedModel = key

        if SpeechRecognitionService.shared.isModelDownloaded(key) {
            return
        }

        isDownloadingModel = true
        modelDownloadProgress = 0.0

        Task {
            do {
                try await SpeechRecognitionService.shared.downloadModel(key)
                await MainActor.run {
                    modelDownloadProgress = 1.0
                    isDownloadingModel = false
                    downloadedModels.insert(key)
                }
            } catch {
                await MainActor.run {
                    isDownloadingModel = false
                }
            }
        }
    }

    private func levelColor(_ level: Float) -> Color {
        if level < 0.3 { return .green }
        if level < 0.6 { return .yellow }
        return .red
    }
}

// MARK: - Test Dictation Section

struct TestDictationSection: View {
    @StateObject private var audioCapture = AudioCaptureService.shared
    @State private var isTestRecording = false
    @State private var testStatus = "Press Start to test dictation"
    @State private var testResult = ""
    @State private var wasMonitoring = false

    var body: some View {
        GroupBox("Test Dictation") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Button(isTestRecording ? "Stop & Transcribe" : "Start Recording") {
                        if isTestRecording {
                            stopTest()
                        } else {
                            startTest()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isTestRecording ? .red : .accentColor)

                    Text(testStatus)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !testResult.isEmpty {
                    Text(testResult)
                        .font(.body)
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func startTest() {
        testResult = ""
        wasMonitoring = audioCapture.isMonitoring
        if audioCapture.isMonitoring { audioCapture.stopMonitoring() }
        isTestRecording = true
        testStatus = "Recording... speak now"
        _ = audioCapture.startRecording()
    }

    private func stopTest() {
        isTestRecording = false
        testStatus = "Transcribing..."
        guard let buffer = audioCapture.stopRecording() else {
            testStatus = "No audio captured"
            restoreMonitoring()
            return
        }
        Task { @MainActor in
            let speech = SpeechRecognitionService.shared
            let settings = AppSettings.shared
            do {
                if settings.usesGroqTranscription {
                    guard let apiKey = GroqAPIKeyStore.getKey(), !apiKey.isEmpty else {
                        testStatus = "Add Groq API key in Audio › Transcription"
                        restoreMonitoring()
                        return
                    }
                    testStatus = "Transcribing (Groq)..."
                    let wavURL = try WAVExporter.writeTempWAV(from: buffer)
                    defer { try? FileManager.default.removeItem(at: wavURL) }
                    var text = try await GroqTranscriptionClient.transcribe(
                        fileURL: wavURL,
                        apiKey: apiKey,
                        model: settings.groqTranscriptionModel,
                        language: settings.language
                    )
                    var polishFailed = false
                    if settings.groqPolishEnabled {
                        testStatus = "Polishing..."
                        do {
                            text = try await GroqChatClient.polishTranscript(
                                text,
                                apiKey: apiKey,
                                model: settings.groqPolishModel,
                                language: settings.language
                            )
                        } catch {
                            polishFailed = true
                        }
                    } else if settings.autoEditEnabled {
                        text = AutoEditService.shared.process(
                            text: text, language: settings.language, wordTimings: [])
                    }
                    testStatus = polishFailed ? "Done (polish failed — transcript only)" : "Done"
                    testResult = text.trimmingCharacters(in: .whitespaces).isEmpty
                        ? "(no speech detected)"
                        : text
                } else {
                    if !speech.modelDownloaded {
                        testStatus = "Loading model..."
                        try await speech.loadModel(settings.whisperModel)
                    }
                    let result = try await speech.transcribeWithTimings(
                        audioBuffer: buffer, language: settings.language)
                    testStatus = "Done"
                    testResult = result.text.trimmingCharacters(in: .whitespaces).isEmpty
                        ? "(no speech detected)"
                        : result.text
                }
            } catch {
                testStatus = "Error: \(error.localizedDescription)"
            }
            restoreMonitoring()
        }
    }

    private func restoreMonitoring() {
        if wasMonitoring {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                audioCapture.startMonitoring()
            }
        }
    }
}

struct ModelRow: View {
    let option: (key: String, name: String, size: String)
    let isSelected: Bool
    let isDownloaded: Bool
    let isDownloading: Bool
    let progress: Float
    let onSelect: () -> Void

    var body: some View {
        HStack {
            Image(systemName: isSelected ? "circle.fill" : "circle")
                .foregroundColor(isSelected ? .accentColor : .secondary)
                .onTapGesture { onSelect() }

            VStack(alignment: .leading, spacing: 2) {
                Text(option.name)
                    .font(.body)
                Text("\(option.size)\(isDownloaded ? " • Downloaded" : "")")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if isDownloading {
                ProgressView()
                    .scaleEffect(0.7)
            } else if isDownloaded {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
    }
}

// MARK: - Hotkey Recorder

struct HotkeyRecorder: View {
    @Binding var hotkey: String
    let label: String

    @State private var isRecording = false

    var body: some View {
        HStack {
            Text(label)
                .frame(width: 120, alignment: .trailing)

            Button(isRecording ? "Press keys..." : hotkey) {
                isRecording = true
            }
            .buttonStyle(.bordered)
            .background(
                KeyCaptureView(isRecording: $isRecording, hotkey: $hotkey)
                    .frame(width: 0, height: 0)
            )

            Button("Clear") {
                hotkey = ""
            }
            .disabled(hotkey.isEmpty)
        }
    }
}

struct KeyCaptureView: NSViewRepresentable {
    @Binding var isRecording: Bool
    @Binding var hotkey: String

    func makeNSView(context: Context) -> KeyCaptureNSView {
        KeyCaptureNSView(isRecording: $isRecording, hotkey: $hotkey)
    }

    func updateNSView(_ nsView: KeyCaptureNSView, context: Context) {
        if isRecording {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }
}

class KeyCaptureNSView: NSView {
    private let isRecording: Binding<Bool>
    private let hotkey: Binding<String>

    init(isRecording: Binding<Bool>, hotkey: Binding<String>) {
        self.isRecording = isRecording
        self.hotkey = hotkey
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard isRecording.wrappedValue else { return }

        // Escape cancels recording without saving
        if event.keyCode == 53 {
            isRecording.wrappedValue = false
            window?.makeFirstResponder(nil)
            return
        }

        var parts = [String]()
        if event.modifierFlags.contains(.command) { parts.append("Cmd") }
        if event.modifierFlags.contains(.shift) { parts.append("Shift") }
        if event.modifierFlags.contains(.option) { parts.append("Opt") }
        if event.modifierFlags.contains(.control) { parts.append("Ctrl") }

        let keyName = Self.keyName(for: event.keyCode)
        parts.append(keyName)

        hotkey.wrappedValue = parts.joined(separator: "+")
        isRecording.wrappedValue = false
        window?.makeFirstResponder(nil)
    }

    private static func keyName(for keyCode: UInt16) -> String {
        switch keyCode {
        case 0: return "A"; case 1: return "S"; case 2: return "D"; case 3: return "F"
        case 4: return "H"; case 5: return "G"; case 6: return "Z"; case 7: return "X"
        case 8: return "C"; case 9: return "V"; case 11: return "B"; case 12: return "Q"
        case 13: return "W"; case 14: return "E"; case 15: return "R"; case 16: return "Y"
        case 17: return "T"; case 18: return "1"; case 19: return "2"; case 20: return "3"
        case 21: return "4"; case 22: return "6"; case 23: return "5"; case 25: return "9"
        case 26: return "7"; case 28: return "8"; case 29: return "0"; case 31: return "O"
        case 32: return "U"; case 34: return "I"; case 35: return "P"; case 37: return "L"
        case 38: return "J"; case 40: return "K"; case 45: return "N"; case 46: return "M"
        case 49: return "Space"
        case 96: return "F5"; case 97: return "F6"; case 98: return "F7"; case 99: return "F3"
        case 100: return "F8"; case 101: return "F9"; case 103: return "F11"; case 109: return "F10"
        case 111: return "F12"; case 118: return "F4"; case 120: return "F2"; case 122: return "F1"
        default: return "?"
        }
    }
}