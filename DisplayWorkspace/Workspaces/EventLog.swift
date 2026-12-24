import Foundation
import os

/// 不具合の原因を調べるための記録。macOS のログ（この Mac の中）に 1 行ずつ残す。どこへも送らない。
///
/// 残すのは、出来事の名前と数（画面の台数・ワークスペースの番号・ウィンドウの枚数・秒数）だけ。
/// アプリの名前・ウィンドウの題名・画面の型番などの文字列は渡せない形にしてある。
///
/// 読むとき:
/// `log show --last 12h --predicate 'subsystem == "io.github.displayworkspace.app"'`
nonisolated enum EventLog {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.displayworkspace.app", category: "workspaces"
    )

    /// 1 行にまとめる（例: `displays before=1 now=2 changed=1`）。
    static func line(_ event: StaticString, _ numbers: KeyValuePairs<StaticString, Int>) -> String {
        numbers.reduce(into: "\(event)") { $0 += " \($1.key)=\($1.value)" }
    }

    static func note(_ event: StaticString, _ numbers: KeyValuePairs<StaticString, Int> = [:]) {
        let text = line(event, numbers)
        logger.notice("\(text, privacy: .public)")
    }
}
