import SwiftUI

struct FloatingMicOverlayView: View {
    @ObservedObject var overlayState: FloatingMicOverlayState

    var body: some View {
        ZStack {
            Circle()
                .fill(backgroundColor)
                .frame(width: 44, height: 44)
                .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 2)

            switch overlayState.state {
            case .idle:
                Image(systemName: "mic.fill")
                    .font(.system(size: 18))
                    .foregroundColor(.white)
            case .recording:
                HStack(spacing: 2) {
                    ForEach(0..<4) { i in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.white)
                            .frame(width: 3, height: levelHeight(i))
                            .animation(.easeInOut(duration: 0.3).repeatForever(), value: overlayState.levels)
                    }
                }
            case .processing:
                ProgressView()
                    .progressViewStyle(.circular)
                    .scaleEffect(0.7)
                    .tint(.white)
            case .done:
                Image(systemName: "checkmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .frame(width: 44, height: 44)
    }

    private var backgroundColor: Color {
        switch overlayState.state {
        case .idle: return .gray
        case .recording: return .red
        case .processing: return .orange
        case .done: return .green
        }
    }

    private func levelHeight(_ index: Int) -> CGFloat {
        let base: CGFloat = 8
        let random = CGFloat(overlayState.levels[index % overlayState.levels.count])
        return base + random * 12
    }
}

@MainActor
class FloatingMicOverlayState: ObservableObject {
    static let shared = FloatingMicOverlayState()

    enum DisplayState {
        case idle
        case recording
        case processing
        case done
    }

    @Published var state: DisplayState = .idle
    @Published var levels: [Double] = [0.3, 0.5, 0.7, 0.4]
    @Published var inputLevel: Float = 0.0

    private var window: NSWindow?
    private var levelTimer: Timer?
    private var hideWorkItem: DispatchWorkItem?

    func show() {
        if let existingWindow = window {
            existingWindow.orderFrontRegardless()
            return
        }

        let view = FloatingMicOverlayView(overlayState: self)
        let hostingController = NSHostingController(rootView: view)

        let newWindow = NSWindow(contentViewController: hostingController)
        newWindow.setContentSize(NSSize(width: 44, height: 44))
        newWindow.styleMask = [.borderless, .nonactivatingPanel]
        newWindow.level = .floating
        newWindow.backgroundColor = .clear
        newWindow.isOpaque = false
        newWindow.hasShadow = false
        newWindow.ignoresMouseEvents = true
        newWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let origin = NSPoint(
                x: screenFrame.maxX - 60,
                y: screenFrame.minY + 20
            )
            newWindow.setFrameOrigin(origin)
        }

        window = newWindow
        newWindow.orderFrontRegardless()
    }

    func hide() {
        window?.orderOut(nil)
        window = nil
    }

    func startRecording() {
        state = .recording
        show()
        startLevelAnimation()
    }

    func startProcessing() {
        state = .processing
        stopLevelAnimation()
    }

    func markDone() {
        state = .done
        hideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.state = .idle
                self?.hide()
            }
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }

    private func startLevelAnimation() {
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.state == .recording else { return }
                let raw = AudioCaptureService.shared.inputLevel
                self.levels = [
                    Double.random(in: 0.2...max(0.3, Double(raw))),
                    Double.random(in: 0.2...max(0.5, Double(raw))),
                    Double.random(in: 0.2...max(0.7, Double(raw))),
                    Double.random(in: 0.2...max(0.4, Double(raw)))
                ]
            }
        }
    }

    private func stopLevelAnimation() {
        levelTimer?.invalidate()
        levelTimer = nil
        levels = [0.3, 0.5, 0.7, 0.4]
    }
}