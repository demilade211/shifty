import Carbon.HIToolbox

/// Global keyboard shortcuts. Carbon hot keys need no extra macOS permission.
@MainActor
final class HotKeys {
    private static var actions: [UInt32: (press: () -> Void, release: () -> Void)] = [:]
    private var references: [EventHotKeyRef] = []

    init() {
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            let number = id.id, isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            MainActor.assumeIsolated { isPress ? HotKeys.actions[number]?.press() : HotKeys.actions[number]?.release() } // Carbon delivers these on the main thread
            return noErr
        }, types.count, &types, nil, nil)
    }

    /// Registers a shortcut, Control+Option+`key` unless told otherwise. Returns false when another app already uses it.
    @discardableResult
    func register(key: Int, modifiers: Int = controlKey | optionKey, action: @escaping () -> Void, release: @escaping () -> Void = {}) -> Bool {
        let number = UInt32(Self.actions.count + 1)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(key), UInt32(modifiers), EventHotKeyID(signature: 0x53484654, id: number),
                                         GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }
        Self.actions[number] = (action, release)
        references.append(reference)
        return true
    }
}
