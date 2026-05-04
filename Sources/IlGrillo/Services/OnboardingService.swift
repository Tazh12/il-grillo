import Foundation
import AppKit
import AVFoundation
import ApplicationServices

@MainActor
class OnboardingService: ObservableObject {
    static let shared = OnboardingService()

    @Published var needsOnboarding = false
    @Published var accessibilityGranted = false
    @Published var microphoneGranted = false

    private init() {
        checkPermissions()
    }

    func checkPermissions() {
        accessibilityGranted = AXIsProcessTrusted()
        microphoneGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        needsOnboarding = !accessibilityGranted || !microphoneGranted
    }

    func requestMicrophonePermission() async {
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        microphoneGranted = granted
        needsOnboarding = !accessibilityGranted || !microphoneGranted
    }

    func openAccessibilityPreferences() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    func openMicrophonePreferences() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!
        NSWorkspace.shared.open(url)
    }
}