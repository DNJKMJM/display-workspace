import CoreGraphics
import Foundation

extension PrivateAPI {
    /// 内蔵ディスプレイ（と Apple 製の一部の外付け）の明るさ。
    ///
    /// 非公開の DisplayServices フレームワークを、起動後に名前で探して呼ぶ。
    /// フレームワークや関数が見つからない macOS では、すべて「使えない」として返す（落とさない）。
    ///
    /// 動作を確かめた macOS: 26.7
    enum DisplayServicesBrightness {
        private typealias GetFunction = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
        private typealias SetFunction = @convention(c) (CGDirectDisplayID, Float) -> Int32
        private typealias CanChangeFunction = @convention(c) (CGDirectDisplayID) -> Bool

        private static let handle = dlopen(
            "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
            RTLD_LAZY
        )

        private static let getFunction: GetFunction? = symbol("DisplayServicesGetBrightness")
        private static let setFunction: SetFunction? = symbol("DisplayServicesSetBrightness")
        private static let canChangeFunction: CanChangeFunction? = symbol("DisplayServicesCanChangeBrightness")

        private static func symbol<T>(_ name: String) -> T? {
            guard let handle, let pointer = dlsym(handle, name) else { return nil }
            return unsafeBitCast(pointer, to: T.self)
        }

        /// このディスプレイの明るさを、この仕組みで変えられるか。
        static func canChange(_ id: CGDirectDisplayID) -> Bool {
            guard getFunction != nil, setFunction != nil, let canChangeFunction else { return false }
            return canChangeFunction(id)
        }

        /// 今の明るさ（0〜1）。読めなければ nil。
        static func brightness(of id: CGDirectDisplayID) -> Double? {
            guard let getFunction else { return nil }
            var value: Float = 0
            guard getFunction(id, &value) == 0 else { return nil }
            return Double(value)
        }

        /// 明るさ（0〜1）を設定する。
        /// - Returns: 設定できたら true。
        static func setBrightness(_ value: Double, of id: CGDirectDisplayID) -> Bool {
            guard let setFunction else { return false }
            return setFunction(id, Float(value)) == 0
        }
    }
}
