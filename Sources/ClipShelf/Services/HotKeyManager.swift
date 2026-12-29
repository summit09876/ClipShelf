import Carbon
import Foundation

final class HotKeyManager {
    fileprivate static let signature: OSType = 0x434C5053 // "CLPS"
    fileprivate static let hotKeyIDValue: UInt32 = 1

    var onHotKeyPressed: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    init() {
        installHandler()
    }

    deinit {
        unregister()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    func register(preset: HotkeyPreset) {
        unregister()

        let (keyCode, modifiers) = carbonBinding(for: preset)
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyIDValue)

        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    private func installHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            clipShelfHotKeyCallback,
            1,
            &eventSpec,
            userData,
            &eventHandlerRef
        )
    }

    private func carbonBinding(for preset: HotkeyPreset) -> (keyCode: UInt32, modifiers: UInt32) {
        switch preset {
        case .cmdShiftV:
            return (UInt32(kVK_ANSI_V), UInt32(cmdKey | shiftKey))
        case .cmdOptionV:
            return (UInt32(kVK_ANSI_V), UInt32(cmdKey | optionKey))
        case .cmdShiftC:
            return (UInt32(kVK_ANSI_C), UInt32(cmdKey | shiftKey))
        case .ctrlOptionV:
            return (UInt32(kVK_ANSI_V), UInt32(controlKey | optionKey))
        }
    }
}

private func clipShelfHotKeyCallback(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else {
        return OSStatus(eventNotHandledErr)
    }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )

    guard status == noErr,
          hotKeyID.signature == HotKeyManager.signature,
          hotKeyID.id == HotKeyManager.hotKeyIDValue else {
        return OSStatus(eventNotHandledErr)
    }

    let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
    DispatchQueue.main.async {
        manager.onHotKeyPressed?()
    }
    return noErr
}
