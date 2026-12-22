import Testing
@testable import DisplayWorkspace

/// 設定の「適用」「元に戻す」を押せるかどうかの判定。
struct SettingsDraftTests {
    private let saved = SettingsDraft(
        workspaceCount: 3, selectionMode: .bring, showShortcut: 3, moveShortcut: 7, pinShortcut: 7,
        aliases: ["a": "Desk"], languageCode: "", launchesAtLogin: false
    )

    @Test func unchangedDraftDoesNotDiffer() {
        #expect(!saved.differs(from: saved))
    }

    @Test func eachFieldCountsAsAChange() {
        var draft = saved
        draft.workspaceCount = 4
        #expect(draft.differs(from: saved))

        draft = saved
        draft.selectionMode = .switchWorkspace
        #expect(draft.differs(from: saved))

        draft = saved
        draft.showShortcut = 9
        #expect(draft.differs(from: saved))

        draft = saved
        draft.moveShortcut = 9
        #expect(draft.differs(from: saved))

        draft = saved
        draft.pinShortcut = 9
        #expect(draft.differs(from: saved))

        draft = saved
        draft.languageCode = "ja"
        #expect(draft.differs(from: saved))

        draft = saved
        draft.launchesAtLogin = true
        #expect(draft.differs(from: saved))

        draft = saved
        draft.aliases["a"] = "Desk 2"
        #expect(draft.differs(from: saved))
    }

    @Test func whitespaceOnlyAliasEditsAreNotChanges() {
        var draft = saved
        draft.aliases["a"] = "  Desk  "     // 前後の空白は保存のときに落ちる
        draft.aliases["b"] = "   "          // 空の別名は「別名なし」と同じ
        #expect(!draft.differs(from: saved))

        draft.aliases["a"] = ""             // 別名を消すのは変更
        #expect(draft.differs(from: saved))
    }
}
