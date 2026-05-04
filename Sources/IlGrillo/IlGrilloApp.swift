import SwiftUI

@main
struct IlGrilloApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var onboardingService = OnboardingService.shared

    var body: some Scene {
        WindowGroup {
            if onboardingService.needsOnboarding {
                OnboardingView()
                    .frame(width: 420, height: 360)
            } else {
                Color.clear
                    .frame(width: 0, height: 0)
            }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)

        Settings {
            SettingsView()
        }
    }
}