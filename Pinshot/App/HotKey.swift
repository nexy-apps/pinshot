import Carbon.HIToolbox

/// Carbon の RegisterEventHotKey を使ったグローバルショートカット。
/// アクセシビリティの許可が要らないので、常駐アプリのショートカットに向いている。
@MainActor
final class HotKey {
    private var hotKeyRef: EventHotKeyRef?
    private let id: UInt32

    private static var nextID: UInt32 = 1
    private static var handlers: [UInt32: @MainActor () -> Void] = [:]
    private static var eventHandlerRef: EventHandlerRef?

    init?(keyCode: UInt32, modifiers: UInt32, action: @escaping @MainActor () -> Void) {
        guard Self.installSharedHandlerIfNeeded() else { return nil }
        let id = Self.nextID
        Self.nextID += 1
        self.id = id

        // 'CPTR' という識別子
        let hotKeyID = EventHotKeyID(signature: OSType(0x4350_5452), id: id)
        var ref: EventHotKeyRef?
        let registerStatus = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard registerStatus == noErr, let ref else { return nil }
        hotKeyRef = ref
        Self.handlers[id] = action
    }

    /// アプリ全体で共有する Carbon イベントハンドラを 1 つだけ登録する
    private static func installSharedHandlerIfNeeded() -> Bool {
        guard eventHandlerRef == nil else { return true }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                guard let event else { return OSStatus(eventNotHandledErr) }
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
                guard status == noErr else { return status }
                return MainActor.assumeIsolated {
                    guard let action = HotKey.handlers[hotKeyID.id] else {
                        return OSStatus(eventNotHandledErr)
                    }
                    action()
                    return noErr
                }
            },
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )
        return status == noErr
    }

    /// 登録を解除する
    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        Self.handlers.removeValue(forKey: id)
    }

    deinit {
        let id = id
        Task { @MainActor in
            _ = Self.handlers.removeValue(forKey: id)
        }
    }
}
