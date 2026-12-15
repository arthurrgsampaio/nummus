import XCTest

final class WorkFlowTests: XCTestCase {
    @MainActor
    func testReturningToWorkRestoresTodayAfterBrowsingAnotherMonth() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing-in-memory", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE",
        ]
        app.launch()
        app.tabBars.buttons["Work"].tap()

        let day = Calendar.current.component(.day, from: .now)
        let today = app.buttons["calendar-day-\(day)"]
        XCTAssertTrue(today.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["calendar-today"].exists)
        app.buttons["Previous month"].tap()
        XCTAssertTrue(app.buttons["calendar-today"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Home"].tap()
        app.tabBars.buttons["Work"].tap()

        XCTAssertTrue(app.buttons["calendar-today"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(today.isSelected)
    }

    @MainActor
    func testArchivesAndRestoresEmployerFromWork() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing-in-memory", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE",
        ]
        app.launch()

        app.tabBars.buttons["Work"].tap()
        let employerButton = app.navigationBars.buttons["Employers"]
        guard employerButton.waitForExistence(timeout: 10) else {
            XCTFail("Expected Work toolbar. \(app.debugDescription)")
            return
        }
        employerButton.tap()
        let addEmployer = app.buttons["Add employer"]
        XCTAssertTrue(addEmployer.waitForExistence(timeout: 5))
        addEmployer.tap()

        let name = app.textFields["Employer name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Sample Employer")
        let hourlyRate = app.textFields["Hourly rate"]
        if !hourlyRate.isHittable { app.swipeUp() }
        hourlyRate.tap()
        hourlyRate.typeText("15")
        app.navigationBars.buttons["Save"].tap()

        let employer = app.descendants(matching: .any).matching(identifier: "employer-row")
            .firstMatch
        guard employer.waitForExistence(timeout: 5) else {
            XCTFail("Expected saved employer. \(app.debugDescription)")
            return
        }
        employer.tap()
        let terms = app.buttons["pay-terms-row"].firstMatch
        terms.tap()
        XCTAssertTrue(app.navigationBars["Edit pay terms"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Cancel"].tap()
        addAndOpenBreakRule(in: app)

        app.buttons["Archive employer"].tap()
        let archive = app.alerts.buttons["Archive"]
        XCTAssertTrue(archive.waitForExistence(timeout: 5))
        archive.tap()

        let archivedSection = app.staticTexts["Archived employers"]
        guard archivedSection.waitForExistence(timeout: 5) else {
            XCTFail("Expected archived section. \(app.debugDescription)")
            return
        }
        employer.tap()
        app.buttons["Restore employer"].tap()
        let restore = app.alerts.buttons["Restore"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        restore.tap()

        XCTAssertTrue(app.navigationBars["Employers"].waitForExistence(timeout: 5))
        XCTAssertFalse(archivedSection.exists)
        addAndDeleteShift(in: app)
        addPayslipDraft(in: app)
    }

    @MainActor
    private func addPayslipDraft(in app: XCUIApplication) {
        app.navigationBars.buttons["Payroll"].tap()
        app.navigationBars.buttons["Add payslip"].tap()
        let net = app.textFields["Net received"]
        XCTAssertTrue(net.waitForExistence(timeout: 5))
        net.tap()
        net.typeText("120")
        app.navigationBars.buttons["Save draft"].tap()
        let receipt = app.buttons["payroll-receipt-row"].firstMatch
        XCTAssertTrue(receipt.waitForExistence(timeout: 5))
        XCTAssertTrue(receipt.label.contains("Draft"), receipt.label)
    }

    @MainActor
    private func addAndDeleteShift(in app: XCUIApplication) {
        app.navigationBars["Employers"].buttons.firstMatch.tap()
        let add = app.buttons["Add shift"]
        guard add.waitForExistence(timeout: 5) else {
            XCTFail("Expected Add shift. \(app.debugDescription)")
            return
        }
        add.tap()
        app.navigationBars.buttons["Save"].tap()
        let shift = app.descendants(matching: .any).matching(identifier: "shift-row").firstMatch
        app.swipeUp()
        guard shift.waitForExistence(timeout: 5) else {
            XCTFail("Expected the saved shift. \(app.debugDescription)")
            return
        }
        shift.tap()
        guard app.navigationBars["Edit shift"].waitForExistence(timeout: 5) else {
            XCTFail("Expected the shift editor. \(app.debugDescription)")
            return
        }
        let delete = app.buttons["Delete shift"]
        if !delete.isHittable { app.swipeUp() }
        delete.tap()
        let confirmation = app.alerts.buttons["Delete shift"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 5))
        XCTAssertFalse(shift.exists)
    }

    @MainActor
    private func addAndOpenBreakRule(in app: XCUIApplication) {
        app.buttons["Break rules"].tap()
        app.buttons["default-break-360"].tap()
        let threshold = app.textFields["break-rule-threshold"]
        XCTAssertTrue(threshold.waitForExistence(timeout: 5))
        XCTAssertEqual(threshold.value as? String, "360")
        let length = app.textFields["break-rule-length"]
        XCTAssertEqual(length.value as? String, "30")
        length.tap()
        length.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "35")
        app.navigationBars.buttons["Save"].tap()

        let rule = app.descendants(matching: .any).matching(identifier: "break-rule-360").firstMatch
        guard rule.waitForExistence(timeout: 5) else {
            XCTFail("Expected saved break rule. \(app.debugDescription)")
            return
        }
        rule.tap()
        XCTAssertTrue(app.navigationBars["Edit break rule"].waitForExistence(timeout: 5))
        XCTAssertEqual(length.value as? String, "35")
        app.navigationBars.buttons["Cancel"].tap()
        app.navigationBars["Break rules"].buttons.firstMatch.tap()
    }
}
