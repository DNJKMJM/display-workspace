import Foundation
import Testing
@testable import DisplayWorkspace

@MainActor
struct SettingsRulesTests {
    @Test func workspaceCountStaysBetweenOneAndSeven() {
        #expect(SettingsRules.clampedWorkspaceCount(3) == 3)
        #expect(SettingsRules.clampedWorkspaceCount(0) == 1)
        #expect(SettingsRules.clampedWorkspaceCount(-4) == 1)
        #expect(SettingsRules.clampedWorkspaceCount(8) == 7)
    }

    @Test func aliasIsTrimmedAndCut() {
        #expect(SettingsRules.sanitizedAlias("  Work  ") == "Work")
        #expect(SettingsRules.sanitizedAlias("a\nb") == "a b")
        #expect(SettingsRules.sanitizedAlias(String(repeating: "あ", count: 40))?.count == 30)
    }

    @Test func emptyAliasMeansNoAlias() {
        #expect(SettingsRules.sanitizedAlias("") == nil)
        #expect(SettingsRules.sanitizedAlias("   \n ") == nil)
    }

    @Test func unknownLanguageFallsBackToSystem() {
        #expect(SettingsRules.validLanguageCode("ja") == "ja")
        #expect(SettingsRules.validLanguageCode("pt-BR") == "pt-BR")
        #expect(SettingsRules.validLanguageCode("xx") == nil)
        #expect(SettingsRules.validLanguageCode(nil) == nil)
    }

    @Test func everyOfferedLanguageHasTranslationsInTheApp() {
        // 選択肢にある言語は、アプリに訳が入っている（入れ忘れると、選んでも英語のままになる）。
        let bundled = Set(Bundle.main.localizations)
        for language in SettingsRules.languages {
            #expect(bundled.contains(language.code), "\(language.code) の訳が入っていない")
        }
    }

    @Test func settingsSurviveAReload() {
        let name = "DisplayWorkspaceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        #expect(settings.workspaceCount == 3)
        #expect(settings.movesOnCommandTab)
        #expect(!settings.choosesWindowAfterCommandTab)          // 初期値はオフ
        settings.setWorkspaceCount(9)
        settings.setMovesOnCommandTab(false)
        settings.setChoosesWindowAfterCommandTab(true)
        settings.setAlias("  Desk  ", for: "1-2-3")
        settings.setLastWorkspace(2, for: "1-2-3")

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.workspaceCount == 7)
        #expect(!reloaded.movesOnCommandTab)
        #expect(reloaded.choosesWindowAfterCommandTab)
        #expect(reloaded.alias(for: "1-2-3") == "Desk")
        #expect(reloaded.lastWorkspaces["1-2-3"] == 2)

        reloaded.setAlias("", for: "1-2-3")
        #expect(AppSettings(defaults: defaults).alias(for: "1-2-3") == nil)
    }
}
