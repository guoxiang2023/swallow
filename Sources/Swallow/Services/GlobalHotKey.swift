import Carbon.HIToolbox
import Foundation

final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var handler: (@MainActor () -> Void)?

    private static let signature: OSType = 0x4D4E5348 // 'MNSH'

    func setHandler(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
    }

    @discardableResult
    func register(keyCode: UInt32, modifiers: UInt32) -> Bool {
        unregister()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, data in
                guard let data else { return noErr }
                let instance = Unmanaged<GlobalHotKey>.fromOpaque(data).takeUnretainedValue()
                DispatchQueue.main.async {
                    let handler = instance.handler
                    Task { @MainActor in handler?() }
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &handlerRef
        )
        guard status == noErr else { return false }

        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: 1)
        let registerStatus = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard registerStatus == noErr, let ref else {
            if let current = handlerRef {
                RemoveEventHandler(current)
                handlerRef = nil
            }
            return false
        }
        hotKeyRef = ref
        return true
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let current = handlerRef {
            RemoveEventHandler(current)
            handlerRef = nil
        }
    }

    deinit {
        unregister()
    }
}
