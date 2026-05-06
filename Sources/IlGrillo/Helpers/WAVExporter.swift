import AVFoundation

enum WAVExporterError: LocalizedError {
    case unsupportedFormat
    case writeFailed(Error)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return "Expected mono Float32 PCM for Groq WAV export"
        case .writeFailed(let error):
            return error.localizedDescription
        }
    }
}

/// Exports microphone capture to **16-bit PCM little-endian WAV** (16 kHz mono).
/// Cloud Whisper endpoints expect standard PCM WAV; IEEE float WAV is often mishandled and yields nonsense text.
enum WAVExporter {
    static func writeTempWAV(from buffer: AVAudioPCMBuffer) throws -> URL {
        guard buffer.format.channelCount == 1,
              buffer.format.commonFormat == .pcmFormatFloat32,
              buffer.frameLength > 0,
              let floatCh = buffer.floatChannelData?.pointee else {
            throw WAVExporterError.unsupportedFormat
        }

        let frames = Int(buffer.frameLength)
        let sampleRate = UInt32(buffer.format.sampleRate.rounded())

        var pcmData = Data()
        pcmData.reserveCapacity(frames * MemoryLayout<Int16>.size)

        for i in 0..<frames {
            let f = max(-1.0 as Float, min(1.0, floatCh[i]))
            let scaled = Int32(f * Float(Int16.max))
            let s = Int16(clamping: scaled)
            Swift.withUnsafeBytes(of: s.littleEndian) { pcmData.append(contentsOf: $0) }
        }

        let chunkSizeRIFF = UInt32(36 + pcmData.count)
        let subchunk2Size = UInt32(pcmData.count)
        let byteRate = sampleRate * 2
        let blockAlign: UInt16 = 2

        var file = Data()
        file.reserveCapacity(44 + pcmData.count)

        file.append(contentsOf: "RIFF".utf8)
        file.appendUInt32LE(chunkSizeRIFF)
        file.append(contentsOf: "WAVE".utf8)

        file.append(contentsOf: "fmt ".utf8)
        file.appendUInt32LE(16)
        file.appendUInt16LE(1)
        file.appendUInt16LE(1)
        file.appendUInt32LE(sampleRate)
        file.appendUInt32LE(byteRate)
        file.appendUInt16LE(blockAlign)
        file.appendUInt16LE(16)

        file.append(contentsOf: "data".utf8)
        file.appendUInt32LE(subchunk2Size)
        file.append(pcmData)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ilgrillo-\(UUID().uuidString).wav")

        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }

        do {
            try file.write(to: url, options: .atomic)
            return url
        } catch {
            throw WAVExporterError.writeFailed(error)
        }
    }
}

private extension Data {
    mutating func appendUInt32LE(_ v: UInt32) {
        Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) }
    }

    mutating func appendUInt16LE(_ v: UInt16) {
        Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) }
    }
}
