import Cocoa
import SwiftUI
import Combine

class AppDelegate: NSObject, NSApplicationDelegate {
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        MenuBarService.shared.setup()

        GlobalHotkeyService.shared.delegate = self
        GlobalHotkeyService.shared.registerDefaultHotkeys()

        NotificationCenter.default.publisher(for: .onboardingComplete)
            .sink { [weak self] _ in
                self?.onboardingComplete()
            }
            .store(in: &cancellables)

        if !OnboardingService.shared.needsOnboarding {
            Task { @MainActor in
                DictationController.shared.prepareModel()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if AudioCaptureService.shared.isRecording {
            _ = AudioCaptureService.shared.stopRecording()
        }
    }

    private func onboardingComplete() {
        NSApp.windows.first { $0.contentView is NSHostingView<OnboardingView> }?.close()
        Task { @MainActor in
            DictationController.shared.prepareModel()
        }
    }
}

extension AppDelegate: GlobalHotkeyDelegate {
    func dictationHotkeyPressed() {
        Task { @MainActor in
            DictationController.shared.startDictation()
        }
    }

    func dictationHotkeyReleased() {
        Task { @MainActor in
            DictationController.shared.stopDictation()
        }
    }

    func languageToggleHotkeyPressed() {
        Task { @MainActor in
            DictationController.shared.toggleLanguage()
        }
    }
}