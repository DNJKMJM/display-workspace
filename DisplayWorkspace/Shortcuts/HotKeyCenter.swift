import Carbon.HIToolbox

/// どのアプリを使っているときでも効くショートカットを、macOS に登録する。
///
/// 使うのは Carbon の `RegisterEventHotKey`（公開の API。アクセシビリティなどの許可は要らない）。
/// Carbon に触るのはこのファイルだけにする。
final class HotKeyCenter {
    /// ショートカットで行う動き。番号はワークスペース（0 始まり）。
    enum Action: Equatable {
        /// そのワークスペースを、マウスがある画面に出す。
        case show(Int)
        /// 使っているウィンドウを、そのワークスペースへ移す。
        case move(Int)
        /// 使っているウィンドウの固定を付ける・外す。
        case togglePin
    }

    /// ショートカットが押された。
    var onPress: ((Action) -> Void)?

    private var registered: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    /// このアプリの登録だと見分ける値（"DDKY"）。
    private static let signature: OSType = 0x4444_4B59
    /// 数字キー 1〜7 のキーコード（キーの位置で決まり、配列によらない）。
    private static let digitKeyCodes = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7,
    ]
    /// 登録の番号。「出す」は 0 から、「移す」は 100 から、「固定」は 200。
    private static let moveBase: UInt32 = 100
    private static let pinID: UInt32 = 200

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
    ///   - move: 「使っているウィンドウを移す」の組み合わせ。nil は使わない。
    ///   - pin: 「使っているウィンドウを固定する」の組み合わせ（数字の 0 と一緒に押す）。nil は使わない。
    ///   - count: ワークスペースの数。数字キーは 1 からこの数まで登録する。
    /// - Returns: macOS に登録を断られたものがあるか（3 つを分けて返す）。
    func register(
        show: ShortcutModifiers?, move: ShortcutModifiers?, pin: ShortcutModifiers?, count: Int
    ) -> (showFailed: Bool, moveFailed: Bool, pinFailed: Bool) {
        for ref in registered {
            UnregisterEventHotKey(ref)
        }
        registered = []
        var showFailed = false
        var moveFailed = false
        for (index, keyCode) in Self.digitKeyCodes.prefix(count).enumerated() {
            if let show, !add(keyCode: keyCode, modifiers: show, id: UInt32(index)) {
                showFailed = true
            }
            if let move, !add(keyCode: keyCode, modifiers: move, id: Self.moveBase + UInt32(index)) {
                moveFailed = true
            }
        }
        var pinFailed = false
        if let pin, !add(keyCode: kVK_ANSI_0, modifiers: pin, id: Self.pinID) {
            pinFailed = true
        }
        return (showFailed, moveFailed, pinFailed)
    }

    /// 1 つ登録する。断られたら false。
    private func add(keyCode: Int, modifiers: ShortcutModifiers, id: UInt32) -> Bool {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(
            UInt32(keyCode), Self.carbonFlags(modifiers), hotKeyID, GetApplicationEventTarget(), 0, &ref
        )
        guard status == noErr, let ref else { return false }
        registered.append(ref)
        return true
    }

    private func pressed(_ number: UInt32) {
        if number == Self.pinID {
            onPress?(.togglePin)
        } else if number >= Self.moveBase {
            onPress?(.move(Int(number - Self.moveBase)))
        } else {
            onPress?(.show(Int(number)))
        }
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
