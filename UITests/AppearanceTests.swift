import XCTest

final class AppearanceTests: XCTestCase {
    @MainActor
    func testHomeShortcutsAndSwitchInLightAndDark() {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = [
                "--ui-testing-in-memory", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE",
                "-appearance", appearance,
            ]
            app.launch()

            let calendar = app.buttons["home-financial-calendar"]
            XCTAssertTrue(calendar.waitForExistence(timeout: 10), appearance)
            calendar.tap()
            let financialCalendar = app.navigationBars["Financial calendar"]
            XCTAssertTrue(financialCalendar.waitForExistence(timeout: 5))
            financialCalendar.buttons.firstMatch.tap()

            let work = app.buttons["home-work"]
            XCTAssertTrue(work.waitForExistence(timeout: 5), appearance)
            work.tap()
            XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 5))
            app.tabBars.buttons["Home"].tap()

            app.navigationBars.buttons["Notifications"].tap()
            let notifications = app.navigationBars["Notification preferences"]
            XCTAssertTrue(notifications.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Send test notification"].exists)
            notifications.buttons.firstMatch.tap()

            app.navigationBars.buttons["Settings"].tap()
            app.buttons["Backup and restore"].tap()
            let password = app.switches["Protect export with a password"]
            XCTAssertTrue(password.waitForExistence(timeout: 5), appearance)
            XCTAssertEqual(password.value as? String, "0")
            // SwiftUI can expose the whole labeled row as the switch's accessibility frame.
            let thumb = password.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
                .withOffset(CGVector(dx: -26, dy: 0))
            thumb.tap()
            XCTAssertTrue(app.secureTextFields["Backup password"].waitForExistence(timeout: 5))
            XCTAssertEqual(password.value as? String, "1")
            thumb.tap()
            XCTAssertTrue(app.secureTextFields["Backup password"].waitForNonExistence(timeout: 5))

            app.terminate()
        }
    }
}
