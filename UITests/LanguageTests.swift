import XCTest

final class LanguageTests: XCTestCase {
    @MainActor
    func testSwitchesFromEnglishToBrazilianPortugueseAndBack() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing-in-memory", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE",
        ]
        app.launch()

        let englishSettings = app.navigationBars.buttons["Settings"]
        guard englishSettings.waitForExistence(timeout: 10) else {
            XCTFail("Expected English Home controls. \(app.debugDescription)")
            return
        }
        englishSettings.tap()
        let language = app.descendants(matching: .any)["app-language"].firstMatch
        XCTAssertTrue(language.waitForExistence(timeout: 5))
        language.tap()
        let portuguese = app.buttons["language-pt-BR"]
        guard portuguese.waitForExistence(timeout: 5) else {
            XCTFail("Expected Brazilian Portuguese option. \(app.debugDescription)")
            return
        }
        portuguese.tap()

        let work = app.tabBars.buttons["Trabalho"]
        guard work.waitForExistence(timeout: 5) else {
            XCTFail("Expected translated tabs after switching languages. \(app.debugDescription)")
            return
        }
        XCTAssertTrue(app.tabBars.buttons["Cofrinhos"].exists)
        let portugueseSettings = app.navigationBars.buttons["Ajustes"]
        XCTAssertTrue(portugueseSettings.waitForExistence(timeout: 5))
        portugueseSettings.tap()
        language.tap()
        let english = app.buttons["language-en"]
        XCTAssertTrue(english.waitForExistence(timeout: 5))
        english.tap()

        XCTAssertTrue(app.tabBars.buttons["Work"].waitForExistence(timeout: 5))
    }
}
