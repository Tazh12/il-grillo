import SwiftUI
import AVFoundation
import ApplicationServices

struct OnboardingView: View {
    @StateObject private var onboardingService = OnboardingService.shared
    @State private var timer: Timer?

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "mic.badge.plus")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)

            Text("Welcome to Il Grillo")
                .font(.largeTitle)
                .bold()

            Text("Il Grillo needs two permissions to work:")
                .foregroundColor(.secondary)

            PermissionRow(
                icon: "hand.point.up.fill",
                title: "Accessibility",
                description: "To insert text into any app",
                isGranted: onboardingService.accessibilityGranted,
                action: onboardingService.openAccessibilityPreferences
            )

            PermissionRow(
                icon: "waveform",
                title: "Microphone",
                description: "To capture your voice for dictation",
                isGranted: onboardingService.microphoneGranted,
                action: { Task { await onboardingService.requestMicrophonePermission() } }
            )

            Spacer()
        }
        .padding(40)
        .frame(width: 420, height: 360)
        .onAppear {
            startPolling()
        }
    }

    private func startPolling() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            onboardingService.checkPermissions()
            if !onboardingService.needsOnboarding {
                timer?.invalidate()
                timer = nil
                NotificationCenter.default.post(name: .onboardingComplete, object: nil)
            }
        }
    }
}

struct PermissionRow: View {
    let icon: String
    let title: String
    let description: String
    let isGranted: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .frame(width: 30)
                .foregroundColor(isGranted ? .green : .secondary)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if isGranted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.green)
                    .font(.title2)
            } else {
                Button("Grant") {
                    action()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(12)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }
}

extension Notification.Name {
    static let onboardingComplete = Notification.Name("onboardingComplete")
}