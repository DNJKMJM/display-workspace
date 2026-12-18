import Carbon.HIToolbox

/// どのアプリを使っているときでも効くショートカットを、macOS に登録する。
///
/// 使うのは Carbon の `RegisterEventHotKey`（公開の API。アクセシビリティなどの許可は要らない）。
/// Carbon に触るのはこのファイルだけにする。
final class HotKeyCenter {
    /// ショートカットが押された。番号はワークスペース（0 始まり）。
    var onPress: ((Int) -> Void)?

    private var registered: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    /// このアプリの登録だと見分ける値（"DDKY"）。
    private static let signature: OSType = 0x4444_4B59
    /// 数字キー 1〜7 のキーコード（キーの位置で決まり、配列によらない）。
    private static let digitKeyCodes = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7,
    ]

    init() {
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                var id = EventHotKeyID()
                let status = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id
                )
                guard status == noErr, let userData else { return OSStatus(eventNotHandledErr) }
                let number = id.id
                let address = Int(bitPattern: userData)
                // この呼び出しは、アプリのメインスレッドで届く。
                MainActor.assumeIsolated {
                    guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
                    Unmanaged<HotKeyCenter>.fromOpaque(pointer).takeUnretainedValue().pressed(number)
                }
                return noErr
            },
            1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
    }

    /// 登録をやり直す。
    /// - Parameters:
    ///   - show: 「ワークスペースを出す」の組み合わせ。nil は使わない。
    ///   - count: ワークスペースの数。数字キーは 1 からこの数まで登録する。
    /// - Returns: macOS に登録を断られたら true。
    func register(show: ShortcutModifiers?, count: Int) -> Bool {
        for ref in registered {
            UnregisterEventHotKey(ref)
        }
        registered = []
        guard let show else { return false }
        var failed = false
        for (index, keyCode) in Self.digitKeyCodes.prefix(count).enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(index))
            let status = RegisterEventHotKey(
                UInt32(keyCode), Self.carbonFlags(show), id, GetApplicationEventTarget(), 0, &ref
            )
            if status == noErr, let ref {
                registered.append(ref)
            } else {
                failed = true
            }
        }
        return failed
    }

    private func pressed(_ number: UInt32) {
        onPress?(Int(number))
    }

    private static func carbonFlags(_ modifiers: ShortcutModifiers) -> UInt32 {
        var flags = 0
        if modifiers.contains(.control) { flags |= controlKey }
        if modifiers.contains(.option) { flags |= optionKey }
        if modifiers.contains(.shift) { flags |= shiftKey }
        if modifiers.contains(.command) { flags |= cmdKey }
        return UInt32(flags)
    }
}
