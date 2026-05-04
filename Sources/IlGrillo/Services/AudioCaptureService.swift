import Foundation
import AVFoundation
import Combine

@MainActor
class AudioCaptureService: NSObject, ObservableObject {
    static let shared = AudioCaptureService()

    private let audioEngine = AVAudioEngine()
    private var recordingBuffer: AVAudioPCMBuffer?
    private var isTapInstalled = false

    @Published var isRecording = false
    @Published var inputLevel: Float = 0.0
    @Published var isMonitoring = false

    private var selectedDeviceUID: String = ""
    private let sampleRate: Double = 16000

    override private init() {
        super.init()
        loadMicrophonePreference()
    }

    func availableMicrophones() -> [(uid: String, name: String)] {
        let devices = findAudioDevices()
        var result = [(uid: String, name: String)]()
        result.append(("default", "Default (System Input)"))
        for device in devices {
            result.append((device.uid, device.name))
        }
        return result
    }

    func selectMicrophone(uid: String) {
        selectedDeviceUID = uid
        UserDefaults.standard.set(uid, forKey: "selectedMicrophoneUID")
        restartAudioSession()
    }

    @discardableResult
    func startRecording() -> AVAudioPCMBuffer? {
        if audioEngine.isRunning {
            stopMonitoring()
        }

        if selectedDeviceUID != "default" {
            applyDeviceSelection()
        }

        let recordFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                         sampleRate: sampleRate,
                                         channels: 1,
                                         interleaved: false)!

        recordingBuffer = AVAudioPCMBuffer(pcmFormat: recordFormat,
                                           frameCapacity: AVAudioFrameCount(30 * sampleRate))!

        let node = audioEngine.inputNode
        let nodeFormat = node.outputFormat(forBus: 0)

        // Install tap using the node's native format, then convert if needed
        node.installTap(onBus: 0, bufferSize: 4096, format: nodeFormat) { [weak self] buffer, _ in
            guard let self else { return }

            // Convert to our recording format if needed
            if let converter = AVAudioConverter(from: nodeFormat, to: recordFormat),
               let convertedBuffer = AVAudioPCMBuffer(pcmFormat: recordFormat,
                                                       frameCapacity: buffer.frameCapacity) {
                var error: NSError?
                let status = converter.convert(to: convertedBuffer, error: &error) { _, outStatus in
                    outStatus.pointee = .haveData
                    return buffer
                }
                if status == .haveData {
                    self.appendBuffer(convertedBuffer, to: self.recordingBuffer!)
                }
            } else {
                // Formats already match
                self.appendBuffer(buffer, to: self.recordingBuffer!)
            }

            let level = self.rmsLevel(from: buffer)
            Task { @MainActor in
                self.inputLevel = level
            }
        }
        isTapInstalled = true

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isRecording = true
        } catch {
            print("AudioCapture: engine start failed: \(error)")
            removeTap()
            return nil
        }

        return recordingBuffer
    }

    func stopRecording() -> AVAudioPCMBuffer? {
        audioEngine.stop()
        removeTap()
        isRecording = false
        inputLevel = 0

        guard let buffer = recordingBuffer, buffer.frameLength > 0 else { return nil }
        return buffer
    }

    func startMonitoring() {
        guard !audioEngine.isRunning else { return }

        let node = audioEngine.inputNode
        let nodeFormat = node.outputFormat(forBus: 0)

        node.installTap(onBus: 0, bufferSize: 4096, format: nodeFormat) { [weak self] buffer, _ in
            guard let self else { return }
            let level = self.rmsLevel(from: buffer)
            Task { @MainActor in
                self.inputLevel = level
            }
        }
        isTapInstalled = true

        audioEngine.prepare()
        try? audioEngine.start()
        isMonitoring = true
    }

    func stopMonitoring() {
        audioEngine.stop()
        removeTap()
        isMonitoring = false
        inputLevel = 0
    }

    private func removeTap() {
        guard isTapInstalled else { return }
        audioEngine.inputNode.removeTap(onBus: 0)
        isTapInstalled = false
    }

    private func rmsLevel(from buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData else { return 0 }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<count {
            let sample = data.pointee[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(count))
        return min(1.0, rms * 3.0)
    }

    private func appendBuffer(_ buffer: AVAudioPCMBuffer, to target: AVAudioPCMBuffer) {
        let capacity = target.frameCapacity
        let current = target.frameLength
        let remaining = capacity - current
        let toCopy = min(buffer.frameLength, remaining)
        guard toCopy > 0 else { return }

        if let src = buffer.floatChannelData, let dst = target.floatChannelData {
            memcpy(dst.pointee.advanced(by: Int(current)),
                   src.pointee,
                   Int(toCopy) * MemoryLayout<Float>.size)
        }
        target.frameLength = current + toCopy
    }

    private func findAudioDevices() -> [(uid: String, name: String)] {
        var result = [(uid: String, name: String)]()
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject),
                                       &propertyAddress, 0, nil, &dataSize)
        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: deviceCount)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),
                                   &propertyAddress, 0, nil, &dataSize, &devices)

        for device in devices {
            if isInputDevice(device) {
                if let name = getDeviceName(device), let uid = getDeviceUID(device) {
                    result.append((uid, name))
                }
            }
        }
        return result
    }

    private func isInputDevice(_ device: AudioDeviceID) -> Bool {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        AudioObjectGetPropertyDataSize(device, &propertyAddress, 0, nil, &dataSize)
        return dataSize > 0
    }

    private func getDeviceName(_ device: AudioDeviceID) -> String? {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: CFString?
        var dataSize = UInt32(MemoryLayout<CFString?>.size)
        AudioObjectGetPropertyData(device, &propertyAddress, 0, nil, &dataSize, &name)
        return name as String?
    }

    private func getDeviceUID(_ device: AudioDeviceID) -> String? {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var uid: CFString?
        var dataSize = UInt32(MemoryLayout<CFString?>.size)
        AudioObjectGetPropertyData(device, &propertyAddress, 0, nil, &dataSize, &uid)
        return uid as String?
    }

    private func applyDeviceSelection() {
        guard selectedDeviceUID != "default" else { return }
        for device in findAllDeviceIDs() {
            if getDeviceUID(device) == selectedDeviceUID {
                var deviceID = device
                var propertyAddress = AudioObjectPropertyAddress(
                    mSelector: kAudioHardwarePropertyDefaultInputDevice,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                let size = UInt32(MemoryLayout<AudioDeviceID>.size)
                AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject),
                                          &propertyAddress, 0, nil, size, &deviceID)
                return
            }
        }
    }

    private func findAllDeviceIDs() -> [AudioDeviceID] {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject),
                                       &propertyAddress, 0, nil, &dataSize)
        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var devices = [AudioDeviceID](repeating: 0, count: deviceCount)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),
                                   &propertyAddress, 0, nil, &dataSize, &devices)
        return devices
    }

    private func loadMicrophonePreference() {
        selectedDeviceUID = UserDefaults.standard.string(forKey: "selectedMicrophoneUID") ?? "default"
    }

    private func restartAudioSession() {
        if isRecording {
            _ = stopRecording()
            startRecording()
        }
    }
}