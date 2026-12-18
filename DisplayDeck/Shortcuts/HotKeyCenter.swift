import Carbon.HIToolbox

/// どのアプリを使っているときでも効くショートカットを、macOS に登録する。
///
/// 使うのは Carbon の `RegisterEventHotKey`（公開の API。アクセシビリティなどの許可は要らない）。
/// Carbon に触るのはこのファイルだけにする。
final class HotKeyCenter {
    /// ショートカットの種類。
    enum Action: UInt32 {
        case show = 0
        case move = 1
    }

    /// ショートカットが押された。番号はワークスペース（0 始まり）。
    var onPress: ((Action, Int) -> Void)?

    private var registered: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    /// このアプリの登録だと見分ける値（"DDKY"）。
    private static let signature: OSType = 0x4444_4B59
    /// 数字キー 1〜7 のキーコード（キーの位置で決まり、配列によらない）。
    private static let digitKeyCodes = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7,
    ]
    private static let idsPerAction: UInt32 = 100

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
    ///   - move: 「ウィンドウを移す」の組み合わせ。nil は使わない。
    ///   - count: ワークスペースの数。数字キーは 1 からこの数まで登録する。
    /// - Returns: macOS に登録を断られたか。
    func register(
        show: ShortcutModifiers?, move: ShortcutModifiers?, count: Int
    ) -> (showFailed: Bool, moveFailed: Bool) {
        for ref in registered {
            UnregisterEventHotKey(ref)
        }
        registered = []
        let showFailed = show.map { !register($0, for: .show, count: count) } ?? false
        let moveFailed = move.map { !register($0, for: .move, count: count) } ?? false
        return (showFailed, moveFailed)
    }

    private func register(_ modifiers: ShortcutModifiers, for action: Action, count: Int) -> Bool {
        var succeeded = true
        for (index, keyCode) in Self.digitKeyCodes.prefix(count).enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(
                signature: Self.signature, id: action.rawValue * Self.idsPerAction + UInt32(index)
            )
            let status = RegisterEventHotKey(
                UInt32(keyCode), Self.carbonFlags(modifiers), id, GetApplicationEventTarget(), 0, &ref
            )
            if status == noErr, let ref {
                registered.append(ref)
            } else {
                succeeded = false
            }
        }
        return succeeded
    }

    private func pressed(_ number: UInt32) {
        guard let action = Action(rawValue: number / Self.idsPerAction) else { return }
        onPress?(action, Int(number % Self.idsPerAction))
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
