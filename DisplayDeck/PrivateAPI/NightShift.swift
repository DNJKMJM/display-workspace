import Foundation
import ObjectiveC

extension PrivateAPI {
    /// Night Shift（画面の色を暖色に寄せる macOS の機能）のオン/オフと強さ。
    ///
    /// 非公開の CoreBrightness フレームワークの `CBBlueLightClient` を、起動後に名前で探して呼ぶ。
    /// クラスやメソッドが見つからない macOS・Night Shift に対応していない Mac では
    /// 「使えない」として返す（落とさない）。
    ///
    /// Night Shift は Mac 全体で 1 つの設定で、画面ごとには変えられない。
    ///
    /// 動作を確かめた macOS: 26.7
    enum NightShift {
        struct Status: Equatable {
            let isEnabled: Bool
            /// 色の暖かさ（0〜1）。
            let strength: Double
        }

        private typealias StatusFunction = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        private typealias GetStrengthFunction = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<Float>) -> Bool
        private typealias SetEnabledFunction = @convention(c) (AnyObject, Selector, Bool) -> Bool
        private typealias SetStrengthFunction = @convention(c) (AnyObject, Selector, Float, Bool) -> Bool
        private typealias SupportsFunction = @convention(c) (AnyClass, Selector) -> Bool

        private static let statusSelector = NSSelectorFromString("getBlueLightStatus:")
        private static let getStrengthSelector = NSSelectorFromString("getStrength:")
        private static let setEnabledSelector = NSSelectorFromString("setEnabled:")
        private static let setStrengthSelector = NSSelectorFromString("setStrength:commit:")
        private static let supportsSelector = NSSelectorFromString("supportsBlueLightReduction")

        /// `getBlueLightStatus:` が書き込む構造体の大きさ。実際は 40 バイト前後だが、
        /// 将来の macOS で増えてもはみ出さないよう余裕を持たせる。
        private static let statusBufferSize = 256
        /// 構造体の中で「オンかどうか」が入っている位置（先頭から 2 バイト目）。
        private static let enabledOffset = 1

        private static let clientClass: NSObject.Type? = {
            guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil
            else { return nil }
            return NSClassFromString("CBBlueLightClient") as? NSObject.Type
        }()

        private static let client: NSObject? = {
            guard let clientClass else { return nil }
            let client = clientClass.init()
            let required = [statusSelector, getStrengthSelector, setEnabledSelector, setStrengthSelector]
            return required.allSatisfy { client.responds(to: $0) } ? client : nil
        }()

        /// この Mac で Night Shift を操作できるか。
        static var isSupported: Bool {
            guard let clientClass, client != nil,
                  let method = class_getClassMethod(clientClass, supportsSelector)
            else { return false }
            let function = unsafeBitCast(method_getImplementation(method), to: SupportsFunction.self)
            return function(clientClass, supportsSelector)
        }

        /// 今の状態。読めなければ nil。
        static func status() -> Status? {
            guard let client else { return nil }
            let buffer = UnsafeMutableRawPointer.allocate(byteCount: statusBufferSize, alignment: 8)
            defer { buffer.deallocate() }
            buffer.initializeMemory(as: UInt8.self, repeating: 0, count: statusBufferSize)

            let statusFunction = unsafeBitCast(client.method(for: statusSelector), to: StatusFunction.self)
            guard statusFunction(client, statusSelector, buffer) else { return nil }
            let isEnabled = buffer.load(fromByteOffset: enabledOffset, as: UInt8.self) != 0

            var strength: Float = 0
            let strengthFunction = unsafeBitCast(client.method(for: getStrengthSelector), to: GetStrengthFunction.self)
            guard strengthFunction(client, getStrengthSelector, &strength) else { return nil }

            return Status(isEnabled: isEnabled, strength: Brightness.clamped(Double(strength)))
        }

        /// 今すぐオン/オフを切り替える（スケジュールは変えない）。
        static func setEnabled(_ isEnabled: Bool) -> Bool {
            guard let client else { return false }
            let function = unsafeBitCast(client.method(for: setEnabledSelector), to: SetEnabledFunction.self)
            return function(client, setEnabledSelector, isEnabled)
        }

        /// 色の暖かさ（0〜1）を設定する。
        static func setStrength(_ strength: Double) -> Bool {
            guard let client else { return false }
            let function = unsafeBitCast(client.method(for: setStrengthSelector), to: SetStrengthFunction.self)
            return function(client, setStrengthSelector, Float(Brightness.clamped(strength)), true)
        }
    }
}
