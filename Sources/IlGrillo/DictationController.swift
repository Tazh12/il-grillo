import Foundation
import AVFoundation

/// Owns the entire dictation pipeline: start → record → transcribe → edit → inject.
/// Extracted from AppDelegate to keep it focused on lifecycle only.
@MainActor
class DictationController {
    static let shared = DictationController()

    private let audio = AudioCaptureService.shared
    private let speech = SpeechRecognitionService.shared
    private let overlay = FloatingMicOverlayState.shared
    private let settings = AppSettings.shared

    func startDictation() {
        guard !audio.isRecording else {
            if settings.useToggleMode {
                stopDictation()
            }
            return
        }

        print("▶️ startDictation")
        overlay.startRecording()
        MenuBarService.shared.updateIcon(state: .recording)
        settings.selectedMicrophoneUID = UserDefaults.standard.string(forKey: "selectedMicrophoneUID") ?? "default"
        let buf = audio.startRecording()
        print("▶️ startRecording returned buffer=\(buf != nil), isRecording=\(audio.isRecording)")
    }

    func stopDictation() {
        guard audio.isRecording else {
            print("⏹ stopDictation called but not recording — skipping")
            return
        }

        print("⏹ stopDictation — stopping audio")
        overlay.startProcessing()
        MenuBarService.shared.updateIcon(state: .processing)

        Task {
            let audioBuffer = audio.stopRecording()
            print("⏹ stopRecording done — frameLength=\(audioBuffer?.frameLength ?? 0)")

            guard let buffer = audioBuffer else {
                print("❌ no audio buffer — mic may be muted or permission denied")
                overlay.markDone()
                MenuBarService.shared.updateIcon(state: .idle)
                return
            }

            // Pre-flight: skip transcription if recording is near-silence
            let amplitude = averageAmplitude(of: buffer)
            print("🎙 average amplitude: \(amplitude)")
            guard amplitude >= 0.005 else {
                print("⏭ audio too quiet, skipping transcription")
                overlay.markDone()
                MenuBarService.shared.updateIcon(state: .idle)
                return
            }

            do {
                let language = settings.language
                let rawText = try await transcribeAudio(buffer: buffer, language: language)
                print("✅ transcription: '\(rawText)'")

                // Whisper outputs [Mumbling], [stuttering], [Music] etc. when it can't decode.
                // Don't inject these — they mean the model wasn't confident enough.
                guard !isWhisperHallucination(rawText) else {
                    print("⏭ hallucination marker detected — skipping injection (try whisper-medium for better accuracy)")
                    overlay.markDone()
                    MenuBarService.shared.updateIcon(state: .idle)
                    return
                }

                var text = rawText

                if settings.usesGroqTranscription && settings.groqPolishEnabled {
                    if let apiKey = GroqAPIKeyStore.getKey(), !apiKey.isEmpty {
                        do {
                            text = try await GroqChatClient.polishTranscript(
                                text,
                                apiKey: apiKey,
                                model: settings.groqPolishModel,
                                language: language
                            )
                            print("✅ Groq polish applied")
                        } catch {
                            print("⚠️ Groq polish failed — using raw transcription: \(error)")
                            // Fallback: plain ASR text (no AutoEdit — plan: skip double-processing)
                        }
                    }
                } else if settings.autoEditEnabled {
                    // Pass empty timings — WhisperKit segment durations ≠ inter-word pause gaps,
                    // so timing-based punctuation inserts wrong \n\n breaks. WhisperKit already
                    // outputs punctuation from the model.
                    text = AutoEditService.shared.process(text: text, language: language, wordTimings: [])
                }

                text = SnippetStore.shared.expandSnippets(in: text)

                print("💉 injecting: '\(text)'")
                TextInjectionService.shared.injectText(text)
                overlay.markDone()
                MenuBarService.shared.updateIcon(state: .idle)
            } catch {
                print("❌ transcription failed: \(error)")
                overlay.markDone()
                MenuBarService.shared.updateIcon(state: .idle)
            }
        }
    }

    /// Local WhisperKit or Groq Cloud ASR.
    private func transcribeAudio(buffer: AVAudioPCMBuffer, language: String) async throws -> String {
        if settings.usesGroqTranscription {
            guard let apiKey = GroqAPIKeyStore.getKey(), !apiKey.isEmpty else {
                throw GroqClientError.missingAPIKey
            }
            let wavURL = try WAVExporter.writeTempWAV(from: buffer)
            defer {
                try? FileManager.default.removeItem(at: wavURL)
            }
            print("🔤 Groq transcribe model=\(settings.groqTranscriptionModel), lang=\(language)")
            return try await GroqTranscriptionClient.transcribe(
                fileURL: wavURL,
                apiKey: apiKey,
                model: settings.groqTranscriptionModel,
                language: language
            )
        }

        print("🔤 WhisperKit lang=\(language), modelLoaded=\(speech.modelDownloaded)")
        if !speech.modelDownloaded {
            print("⏳ loading model '\(settings.whisperModel)'...")
            try await speech.loadModel(settings.whisperModel)
            print("✅ model loaded")
        }
        print("🔤 running WhisperKit...")
        let result = try await speech.transcribeWithTimings(audioBuffer: buffer, language: language)
        return result.text
    }

    func toggleLanguage() {
        let current = settings.language
        settings.language = current == "en" ? "es" : "en"
    }

    private func isWhisperHallucination(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return true }
        // Whisper wraps failed transcriptions in brackets: [Mumbling], [stuttering], [Music], etc.
        if t.hasPrefix("[") && t.hasSuffix("]") { return true }
        return false
    }

    private func averageAmplitude(of buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData else { return 0 }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<count { sum += abs(data.pointee[i]) }
        return sum / Float(count)
    }

    /// Download (if needed) and load the model into memory at startup.
    func prepareModel() {
        guard !settings.usesGroqTranscription else { return }
        guard !speech.modelDownloaded else { return }
        Task {
            do {
                if !speech.isModelDownloaded(settings.whisperModel) {
                    try await speech.downloadModel(settings.whisperModel)
                }
                try await speech.loadModel(settings.whisperModel)
            } catch {
                print("Failed to prepare model: \(error)")
            }
        }
    }
}
