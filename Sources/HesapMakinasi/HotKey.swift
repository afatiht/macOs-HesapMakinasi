import AppKit
import Carbon.HIToolbox

/// Uygulama öne gelmeden çalışan genel klavye kısayolu (Carbon HotKey API).
/// Erişilebilirlik izni gerektirmez.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    /// Kısayola basıldığında ana iş parçacığında çağrılır.
    var handler: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    private init() {}

    func register(_ choice: HotKeyChoice) {
        unregister()
        guard let combo = choice.combo else { return }
        installHandlerIfNeeded()

        let hotKeyID = EventHotKeyID(signature: OSType(0x4853_4D4B), id: 1) // 'HSMK'
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.modifiers,
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &reference
        )
        if status == noErr {
            hotKeyRef = reference
        }
    }

    func unregister() {
        if let reference = hotKeyRef {
            UnregisterEventHotKey(reference)
            hotKeyRef = nil
        }
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetEventDispatcherTarget(),
            hotKeyEventHandler,
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )
    }

    fileprivate func fire() {
        handler?()
    }
}

private func hotKeyEventHandler(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    DispatchQueue.main.async {
        HotKeyCenter.shared.fire()
    }
    return noErr
}
