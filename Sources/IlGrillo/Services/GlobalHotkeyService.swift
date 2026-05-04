import Foundation
import Carbon
import AppKit

protocol GlobalHotkeyDelegate: AnyObject {
    func dictationHotkeyPressed()
    func dictationHotkeyReleased()
    func languageToggleHotkeyPressed()
}

class GlobalHotkeyService {
    static let shared = GlobalHotkeyService()

    weak var delegate: GlobalHotkeyDelegate?

    enum HotkeyAction {
        case dictation
        case languageToggle
    }

    private var dictationKeyCombo: (keyCode: UInt16, flags: UInt)?
    private var languageKeyCombo: (keyCode: UInt16, flags: UInt)?
    private var dictationIsDown = false

    // Carbon hotkey refs (no Accessibility permission required)
    private var dictationHotKeyRef: EventHotKeyRef?
    private var languageHotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    // NSEvent monitors (Accessibility required; used as fallback)
    private var globalKeyDownMonitor: Any?
    private var globalKeyUpMonitor: Any?

    // True whenever Carbon hotkeys are registered
    var isActive: Bool { dictationHotKeyRef != nil || languageHotKeyRef != nil }

    private init() {
        installCarbonEventHandler()
        startNSEventMonitors()
    }

    func registerDefaultHotkeys() {
        registerHotkey(keyCombo: parseHotkey(AppSettings.shared.dictationHotkey), for: .dictation)
        registerHotkey(keyCombo: parseHotkey(AppSettings.shared.languageToggleHotkey), for: .languageToggle)
    }

    func registerHotkey(keyCombo: (keyCode: UInt16, flags: UInt)?, for action: HotkeyAction) {
        switch action {
        case .dictation:
            if let ref = dictationHotKeyRef { UnregisterEventHotKey(ref) }
            dictationHotKeyRef = nil
            dictationKeyCombo = keyCombo
            if let combo = keyCombo, combo.keyCode != 0 {
                dictationHotKeyRef = registerCarbonHotkey(keyCode: combo.keyCode, flags: combo.flags, id: 1)
            }
        case .languageToggle:
            if let ref = languageHotKeyRef { UnregisterEventHotKey(ref) }
            languageHotKeyRef = nil
            languageKeyCombo = keyCombo
            if let combo = keyCombo, combo.keyCode != 0 {
                languageHotKeyRef = registerCarbonHotkey(keyCode: combo.keyCode, flags: combo.flags, id: 2)
            }
        }
    }

    // MARK: - Carbon

    private func registerCarbonHotkey(keyCode: UInt16, flags: UInt, id: UInt32) -> EventHotKeyRef? {
        let mods = carbonModifiers(from: flags)
        var hotkeyID = EventHotKeyID(signature: 0x494C4752 /* "ILGR" */, id: id)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(keyCode), mods, hotkeyID, GetApplicationEventTarget(), 0, &ref)
        if status == noErr {
            print("GlobalHotkey: Carbon registered id=\(id) keyCode=\(keyCode) mods=\(mods)")
        } else {
            print("GlobalHotkey: Carbon registration failed id=\(id) status=\(status)")
        }
        return status == noErr ? ref : nil
    }

    private func installCarbonEventHandler() {
        var eventTypes = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        let ptr = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { (_, event, userData) -> OSStatus in
            guard let event, let userData else { return noErr }
            var hotkeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotkeyID)
            let kind = GetEventKind(event)
            let svc = Unmanaged<GlobalHotkeyService>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                if kind == UInt32(kEventHotKeyPressed) {
                    svc.handleCarbonPress(id: hotkeyID.id)
                } else {
                    svc.handleCarbonRelease(id: hotkeyID.id)
                }
            }
            return noErr
        }
        InstallEventHandler(GetEventDispatcherTarget(), callback, 2, &eventTypes, ptr, &eventHandlerRef)
    }

    private func handleCarbonPress(id: UInt32) {
        switch id {
        case 1:
            if !dictationIsDown {
                dictationIsDown = true
                delegate?.dictationHotkeyPressed()
            }
        case 2:
            delegate?.languageToggleHotkeyPressed()
        default: break
        }
    }

    private func handleCarbonRelease(id: UInt32) {
        guard id == 1, dictationIsDown else { return }
        dictationIsDown = false
        if !AppSettings.shared.useToggleMode {
            delegate?.dictationHotkeyReleased()
        }
    }

    // MARK: - NSEvent fallback (fires only when Carbon is not active)

    private func startNSEventMonitors() {
        globalKeyDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !self.isActive else { return }
            let keyCode = UInt16(event.keyCode)
            let flags = self.cgFlags(from: event.modifierFlags)
            if let d = self.dictationKeyCombo,
               self.matchesCombo(keyCode: keyCode, flags: flags, combo: d),
               !self.dictationIsDown {
                self.dictationIsDown = true
                self.delegate?.dictationHotkeyPressed()
            }
            if let l = self.languageKeyCombo,
               self.matchesCombo(keyCode: keyCode, flags: flags, combo: l) {
                self.delegate?.languageToggleHotkeyPressed()
            }
        }
        globalKeyUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyUp) { [weak self] event in
            guard let self, !self.isActive else { return }
            let keyCode = UInt16(event.keyCode)
            if let d = self.dictationKeyCombo, keyCode == d.keyCode, self.dictationIsDown {
                self.dictationIsDown = false
                if !AppSettings.shared.useToggleMode { self.delegate?.dictationHotkeyReleased() }
            }
        }
    }

    // MARK: - Helpers

    private func carbonModifiers(from flags: UInt) -> UInt32 {
        var mods: UInt32 = 0
        if flags & UInt(CGEventFlags.maskCommand.rawValue) != 0 { mods |= UInt32(cmdKey) }
        if flags & UInt(CGEventFlags.maskShift.rawValue) != 0 { mods |= UInt32(shiftKey) }
        if flags & UInt(CGEventFlags.maskAlternate.rawValue) != 0 { mods |= UInt32(optionKey) }
        if flags & UInt(CGEventFlags.maskControl.rawValue) != 0 { mods |= UInt32(controlKey) }
        return mods
    }

    private func cgFlags(from modifierFlags: NSEvent.ModifierFlags) -> CGEventFlags {
        var raw: UInt64 = 0
        if modifierFlags.contains(.command) { raw |= CGEventFlags.maskCommand.rawValue }
        if modifierFlags.contains(.shift) { raw |= CGEventFlags.maskShift.rawValue }
        if modifierFlags.contains(.option) { raw |= CGEventFlags.maskAlternate.rawValue }
        if modifierFlags.contains(.control) { raw |= CGEventFlags.maskControl.rawValue }
        return CGEventFlags(rawValue: raw)
    }

    private func matchesCombo(keyCode: UInt16, flags: CGEventFlags, combo: (keyCode: UInt16, flags: UInt)) -> Bool {
        guard keyCode == combo.keyCode else { return false }
        let flagMask = CGEventFlags(rawValue: UInt64(combo.flags))
        return flags.contains(flagMask)
    }

    func parseHotkey(_ string: String) -> (keyCode: UInt16, flags: UInt) {
        let parts = string.components(separatedBy: "+")
        var flags: UInt = 0
        var keyChar = ""
        for part in parts {
            switch part {
            case "Cmd": flags |= UInt(CGEventFlags.maskCommand.rawValue)
            case "Shift": flags |= UInt(CGEventFlags.maskShift.rawValue)
            case "Opt", "Option": flags |= UInt(CGEventFlags.maskAlternate.rawValue)
            case "Ctrl": flags |= UInt(CGEventFlags.maskControl.rawValue)
            default: keyChar = part
            }
        }
        return (keyCodeForChar(keyChar), flags)
    }

    func hotkeyToString(keyCode: UInt16, flags: UInt) -> String {
        let flagStr = flagsToString(flags)
        let char = charForKeyCode(keyCode)
        return flagStr.isEmpty ? char : "\(flagStr)+\(char)"
    }

    private func flagsToString(_ flags: UInt) -> String {
        var parts = [String]()
        if flags & UInt(CGEventFlags.maskControl.rawValue) != 0 { parts.append("Ctrl") }
        if flags & UInt(CGEventFlags.maskAlternate.rawValue) != 0 { parts.append("Opt") }
        if flags & UInt(CGEventFlags.maskCommand.rawValue) != 0 { parts.append("Cmd") }
        if flags & UInt(CGEventFlags.maskShift.rawValue) != 0 { parts.append("Shift") }
        return parts.joined(separator: "+")
    }

    private func keyCodeForChar(_ char: String) -> UInt16 {
        switch char.uppercased() {
        case "A": return 0;  case "S": return 1;  case "D": return 2;  case "F": return 3
        case "H": return 4;  case "G": return 5;  case "Z": return 6;  case "X": return 7
        case "C": return 8;  case "V": return 9;  case "B": return 11; case "Q": return 12
        case "W": return 13; case "E": return 14; case "R": return 15; case "Y": return 16
        case "T": return 17; case "1": return 18; case "2": return 19; case "3": return 20
        case "4": return 21; case "6": return 22; case "5": return 23; case "9": return 25
        case "7": return 26; case "8": return 28; case "0": return 29; case "O": return 31
        case "U": return 32; case "I": return 34; case "P": return 35; case "L": return 37
        case "J": return 38; case "K": return 40; case "N": return 45; case "M": return 46
        case "SPACE": return 49
        case "F1": return 122; case "F2": return 120; case "F3": return 99;  case "F4": return 118
        case "F5": return 96;  case "F6": return 97;  case "F7": return 98;  case "F8": return 100
        case "F9": return 101; case "F10": return 109; case "F11": return 103; case "F12": return 111
        default: return 0
        }
    }

    private func charForKeyCode(_ code: UInt16) -> String {
        switch code {
        case 0: return "A";  case 1: return "S";  case 2: return "D";  case 3: return "F"
        case 4: return "H";  case 5: return "G";  case 6: return "Z";  case 7: return "X"
        case 8: return "C";  case 9: return "V";  case 11: return "B"; case 12: return "Q"
        case 13: return "W"; case 14: return "E"; case 15: return "R"; case 16: return "Y"
        case 17: return "T"; case 18: return "1"; case 19: return "2"; case 20: return "3"
        case 21: return "4"; case 22: return "6"; case 23: return "5"; case 25: return "9"
        case 26: return "7"; case 28: return "8"; case 29: return "0"; case 31: return "O"
        case 32: return "U"; case 34: return "I"; case 35: return "P"; case 37: return "L"
        case 38: return "J"; case 40: return "K"; case 45: return "N"; case 46: return "M"
        case 49: return "Space"
        case 96: return "F5"; case 97: return "F6"; case 98: return "F7"; case 99: return "F3"
        case 100: return "F8"; case 101: return "F9"; case 103: return "F11"; case 109: return "F10"
        case 111: return "F12"; case 118: return "F4"; case 120: return "F2"; case 122: return "F1"
        default: return "?"
        }
    }

    deinit {
        if let ref = dictationHotKeyRef { UnregisterEventHotKey(ref) }
        if let ref = languageHotKeyRef { UnregisterEventHotKey(ref) }
        if let h = eventHandlerRef { RemoveEventHandler(h) }
        if let m = globalKeyDownMonitor { NSEvent.removeMonitor(m) }
        if let m = globalKeyUpMonitor { NSEvent.removeMonitor(m) }
    }
}
