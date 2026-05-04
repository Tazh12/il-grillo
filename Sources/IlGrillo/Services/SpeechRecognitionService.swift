import Foundation
import AVFoundation
import WhisperKit

@MainActor
class SpeechRecognitionService: ObservableObject {
    static let shared = SpeechRecognitionService()

    @Published var isProcessing = false
    @Published var isModelDownloading = false
    @Published var downloadProgress: Float = 0.0
    @Published var modelDownloaded: Bool = false

    private var whisperKit: WhisperKit?

    private init() {}

    func loadModel(_ modelKey: String) async throws {
        isProcessing = true
        defer { isProcessing = false }

        let config = WhisperKitConfig(
            model: modelKey,
            computeOptions: ModelComputeOptions(
                melCompute: .cpuAndGPU,
                audioEncoderCompute: .cpuAndNeuralEngine,
                textDecoderCompute: .cpuAndNeuralEngine
            ),
            verbose: false
        )
        whisperKit = try await WhisperKit(config)
        modelDownloaded = true
    }

    func transcribeWithTimings(audioBuffer: AVAudioPCMBuffer, language: String) async throws -> (text: String, timings: [Float]) {
        guard let whisperKit else {
            throw NSError(domain: "SpeechRecognition", code: -1,
                         userInfo: [NSLocalizedDescriptionKey: "Model not loaded"])
        }

        isProcessing = true
        defer { isProcessing = false }

        let audioArray = audioBuffer.toFloatArray()
        let options = DecodingOptions(
            task: .transcribe,
            language: language == "es" ? "es" : "en",
            withoutTimestamps: true     // skip timestamp tokens — meaningfully faster decoding
            // noSpeechThreshold defaults to 0.6 — sufficient; lower values cause hallucinations
            // chunkingStrategy: leave nil — .vad hurts short clips by discarding speech segments
        )

        let results = try await whisperKit.transcribe(audioArray: audioArray, decodeOptions: options)
        return (results.first?.text ?? "", [])
    }

    func isModelDownloaded(_ modelKey: String) -> Bool {
        let folder = modelStorageFolder(for: modelKey)
        return FileManager.default.fileExists(atPath: folder)
    }

    func downloadModel(_ modelKey: String) async throws {
        guard !isModelDownloaded(modelKey) else { return }

        isModelDownloading = true
        downloadProgress = 0.0
        defer { isModelDownloading = false }

        _ = try await WhisperKit.download(variant: modelKey) { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.downloadProgress = Float(progress.fractionCompleted)
            }
        }
        downloadProgress = 1.0
    }

    private func modelStorageFolder(for modelKey: String) -> String {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("huggingface/models/argmaxinc/whisperkit-coreml/\(modelKey)").path
    }
}

private extension AVAudioPCMBuffer {
    func toFloatArray() -> [Float] {
        guard let channelData = floatChannelData else { return [] }
        let frameCount = Int(frameLength)
        return Array(UnsafeBufferPointer(start: channelData[0], count: frameCount))
    }
}
