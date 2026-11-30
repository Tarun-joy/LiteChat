import AppKit
import Carbon
import LiteChatCore

@MainActor final class GlobalHotKey {
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private let action: @MainActor () -> Void

    init(action: @escaping @MainActor () -> Void) { self.action = action }

    func register(modifier: HotKeyModifier, key: HotKeyKey) -> String? {
        unregister()
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            // Carbon dispatches application hotkey events on the main event loop.
            MainActor.assumeIsolated {
                Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue().action()
            }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { return "Could not install the global hotkey." }
        let modifiers: Int = switch modifier {
        case .option: optionKey
        case .command: cmdKey
        case .control: controlKey
        case .optionShift: optionKey | shiftKey
        case .commandShift: cmdKey | shiftKey
        }
        let code: Int = switch key {
        case .space: kVK_Space
        case .a: kVK_ANSI_A
        case .c: kVK_ANSI_C
        case .l: kVK_ANSI_L
        case .k: kVK_ANSI_K
        case .returnKey: kVK_Return
        case .f2: kVK_F2
        case .f3: kVK_F3
        case .f4: kVK_F4
        }
        let result = RegisterEventHotKey(UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0x4C434854, id: 1), GetApplicationEventTarget(), 0, &registration)
        guard result == noErr else { unregister(); return "That hotkey is unavailable. Choose another combination." }
        return nil
    }

    func unregister() {
        if let registration { UnregisterEventHotKey(registration); self.registration = nil }
        if let handler { RemoveEventHandler(handler); self.handler = nil }
    }
}
