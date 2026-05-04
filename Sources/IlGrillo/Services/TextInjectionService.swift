import Foundation
import AppKit
import ApplicationServices
import Carbon

class TextInjectionService {
    static let shared = TextInjectionService()

    @discardableResult
    func injectText(_ text: String) -> Bool {
        if let app = NSWorkspace.shared.frontmostApplication,
           let bundleID = app.bundleIdentifier {
            let specialHandlers: [String: (String) -> Bool] = [
                "com.microsoft.VSCode": injectViaCGEvent,
                "com.apple.Terminal": injectViaCGEvent,
            ]
            if let handler = specialHandlers[bundleID] {
                return handler(text)
            }
        }

        if injectViaAccessibility(text) {
            return true
        }

        return injectViaCGEvent(text)
    }

    private func injectViaAccessibility(_ text: String) -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return false
        }

        let appRef = AXUIElementCreateApplication(app.processIdentifier)
        var focusedElement: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appRef,
                                                    kAXFocusedUIElementAttribute as CFString,
                                                    &focusedElement)

        guard result == .success, let element = focusedElement else {
            return false
        }

        let elementRef = element as! AXUIElement
        var value: CFTypeRef?
        let valueResult = AXUIElementCopyAttributeValue(elementRef,
                                                         kAXValueAttribute as CFString,
                                                         &value)
        guard valueResult == .success,
              let existing = value as? String else {
            return false
        }

        var selectedRange: CFTypeRef?
        let rangeResult = AXUIElementCopyAttributeValue(elementRef,
                                                         kAXSelectedTextRangeAttribute as CFString,
                                                         &selectedRange)
        if rangeResult == .success, let range = selectedRange {
            var rangeValue = CFRange()
            if AXValueGetValue(range as! AXValue, .cfRange, &rangeValue) {
                let cursorPos = rangeValue.location
                let newText = (existing as NSString).replacingCharacters(in: NSRange(location: cursorPos, length: 0), with: text)
                return AXUIElementSetAttributeValue(elementRef,
                                                    kAXValueAttribute as CFString,
                                                    newText as CFTypeRef) == .success
            }
        }

        let newText = existing + text
        return AXUIElementSetAttributeValue(elementRef, kAXValueAttribute as CFString, newText as CFTypeRef) == .success
    }

    func injectViaCGEvent(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        let previous = pasteboard.string(forType: .string)
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        let source = CGEventSource(stateID: .combinedSessionState)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
              let keyUp   = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags   = .maskCommand

        // Small delay lets the previously-focused window regain focus after we processed the hotkey
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            keyDown.post(tap: .cgAnnotatedSessionEventTap)
            keyUp.post(tap: .cgAnnotatedSessionEventTap)
            // Restore clipboard after paste has likely been processed
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if let prev = previous {
                    pasteboard.clearContents()
                    pasteboard.setString(prev, forType: .string)
                }
            }
        }
        return true
    }
}