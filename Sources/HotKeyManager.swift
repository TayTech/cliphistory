import AppKit
import Carbon.HIToolbox

private func clipHotKeyHandler(_ next: EventHandlerCallRef?,
                               _ event: EventRef?,
                               _ userData: UnsafeMutableRawPointer?) -> OSStatus {
    DispatchQueue.main.async {
        HotKeyManager.shared.onPressed?()
    }
    return noErr
}

final class HotKeyManager {
    static let shared = HotKeyManager()

    var onPressed: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var handlerInstalled = false

    /// ⌘⇧V di default; modificabili con
    /// `defaults write com.tradingfarm.cliphistory hotKeyCode -int <n>`
    var keyCode: UInt32 {
        let stored = UserDefaults.standard.integer(forKey: "hotKeyCode")
        return stored > 0 ? UInt32(stored) : UInt32(kVK_ANSI_V)
    }

    var modifiers: UInt32 {
        let stored = UserDefaults.standard.integer(forKey: "hotKeyModifiers")
        return stored > 0 ? UInt32(stored) : UInt32(cmdKey | shiftKey)
    }

    var describedShortcut: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        s += Self.keyName(keyCode)
        return s
    }

    private init() {}

    @discardableResult
    func register() -> Bool {
        unregister()

        if !handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                     eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(),
                                             clipHotKeyHandler, 1, &spec, nil, &handlerRef)
            guard status == noErr else { return false }
            handlerInstalled = true
        }

        let id = EventHotKeyID(signature: OSType(0x434C4950) /* 'CLIP' */, id: 1)
        let status = RegisterEventHotKey(keyCode, modifiers, id,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        return status == noErr
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    private static func keyName(_ code: UInt32) -> String {
        let map: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D",
            kVK_ANSI_E: "E", kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H",
            kVK_ANSI_I: "I", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L",
            kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O", kVK_ANSI_P: "P",
            kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
            kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X",
            kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z", kVK_Space: "Spazio",
        ]
        return map[Int(code)] ?? "tasto \(code)"
    }
}
