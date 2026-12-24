import CoreGraphics
import Foundation

extension PrivateAPI {
    /// 画面がロックされているか（ロック画面・パスワードの入力待ち）。
    ///
    /// ロックの間は、ほかのアプリのウィンドウをアクセシビリティ API で読めない（一覧が空で返る・
    /// 「もう無い」と返る）。その答えを信じると、ウィンドウの記録が全部消える。
    ///
    /// `CGSessionCopyCurrentDictionary` は公開の関数だが、ロック中かを表すキーと、ロック・解除の
    /// 知らせの名前は、Apple が文書にしていない。キーが無い macOS では「ロックされていない」として扱う。
    ///
    /// 動作を確かめた macOS: 26.7（実機では未確認。`docs/test-design.md` の「v1.0.4」で確かめる）
    enum SessionLock {
        static var isLocked: Bool {
            guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
            return session["CGSSessionScreenIsLocked"] as? Bool ?? false
        }

        /// 画面がロックされた（`DistributedNotificationCenter` に届く）。
        static let didLock = Notification.Name("com.apple.screenIsLocked")
        /// ロックが解除された（`DistributedNotificationCenter` に届く）。
        static let didUnlock = Notification.Name("com.apple.screenIsUnlocked")
    }
}
