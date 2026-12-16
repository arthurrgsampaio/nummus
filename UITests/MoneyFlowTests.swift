import XCTest

final class MoneyFlowTests: XCTestCase {
    @MainActor
    func testOpeningBalanceAndUnassignedIncomeUpdateAccountBalance() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--ui-testing-in-memory", "-AppleLanguages", "(en)", "-AppleLocale", "en_IE",
        ]
        app.launch()

        app.tabBars.buttons["Money"].tap()
        let addAccount = app.buttons["Add account"]
        guard addAccount.waitForExistence(timeout: 10) else {
            XCTFail("Expected Money. \(app.debugDescription)")
            return
        }
        addAccount.tap()
        let name = app.textFields["Account name"]
        name.tap()
        name.typeText("Sample bank")
        let opening = app.textFields["Opening balance"]
        opening.tap()
        opening.typeText("100")
        app.navigationBars.buttons["Save"].tap()

        let add = app.buttons["Add income"]
        guard add.waitForExistence(timeout: 5) else {
            XCTFail("Expected the saved account. \(app.debugDescription)")
            return
        }
        add.tap()
        XCTAssertFalse(app.textFields["Source or name"].exists)
        let amount = app.textFields["Amount"]
        amount.tap()
        amount.typeText("20")
        app.navigationBars.buttons["Save"].tap()

        XCTAssertTrue(app.navigationBars.buttons["Reports"].exists)
        let account = app.buttons["money-account-row"]
        if !account.isHittable { app.swipeUp() }
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        XCTAssertTrue(account.label.contains("120.00"), account.label)
        XCTAssertTrue(app.buttons["money-transaction-row"].waitForExistence(timeout: 5))

        account.tap()
        XCTAssertTrue(app.navigationBars["Sample bank"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Opening balance"].exists)
        XCTAssertTrue(app.buttons["money-transaction-row"].exists)
        app.navigationBars.buttons["Edit account"].tap()
        XCTAssertTrue(app.navigationBars["Edit account"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Icon"].exists)
        app.navigationBars.buttons["Cancel"].tap()
        addAndPayBill(in: app)
    }

    @MainActor
    private func addAndPayBill(in app: XCUIApplication) {
        app.tabBars.buttons["Budget"].tap()
        let add = app.buttons["Add bill"]
        guard add.waitForExistence(timeout: 5) else {
            XCTFail("Expected Budget. \(app.debugDescription)")
            return
        }
        add.tap()
        let name = app.textFields["Bill name"]
        name.tap()
        name.typeText("Sample bill")
        let amount = app.textFields["Amount"]
        amount.tap()
        amount.typeText("25")
        app.navigationBars.buttons["Save"].tap()

        let bill = app.buttons["budget-bill-row"].firstMatch
        if !bill.isHittable { app.swipeUp() }
        guard bill.waitForExistence(timeout: 5) else {
            XCTFail("Expected the saved bill. \(app.debugDescription)")
            return
        }
        bill.tap()
        let openPayment = app.buttons["Confirm payment"]
        XCTAssertTrue(openPayment.waitForExistence(timeout: 5))
        openPayment.tap()
        let payment = app.navigationBars["Confirm payment"]
        XCTAssertTrue(payment.waitForExistence(timeout: 5))
        payment.buttons["Confirm"].tap()
        guard payment.waitForNonExistence(timeout: 5) else {
            XCTFail("Expected payment to be saved. \(app.debugDescription)")
            return
        }
        if !bill.isHittable { app.swipeUp() }
        let paid = NSPredicate(format: "value == %@", "Paid")
        XCTAssertEqual(
            XCTWaiter.wait(
                for: [XCTNSPredicateExpectation(predicate: paid, object: bill)], timeout: 5),
            .completed, app.debugDescription)

        app.tabBars.buttons["Money"].tap()
        if app.navigationBars["Money"].exists {
            app.buttons["money-account-row"].firstMatch.tap()
        }
        XCTAssertTrue(app.navigationBars["Sample bank"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["€95.00"].firstMatch.waitForExistence(timeout: 5))
        createReservation(in: app)
    }

    @MainActor
    private func createReservation(in app: XCUIApplication) {
        app.tabBars.buttons["Funds"].tap()
        let create = app.buttons["Create fund"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        let name = app.textFields["Fund name"]
        name.tap()
        name.typeText("Sample goal")
        let target = app.textFields["Goal amount"]
        target.tap()
        target.typeText("100")
        app.navigationBars.buttons["Save"].tap()

        let fund = app.buttons["fund-row"].firstMatch
        XCTAssertTrue(fund.waitForExistence(timeout: 5))
        let add = app.buttons["Add money"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let amount = app.textFields["Amount"]
        amount.tap()
        amount.typeText("20")
        app.navigationBars.buttons["Confirm"].tap()
        XCTAssertTrue(fund.waitForExistence(timeout: 5))
        fund.tap()
        let movement = app.descendants(matching: .any)["fund-movement-row"].firstMatch
        XCTAssertTrue(movement.waitForExistence(timeout: 5))
        XCTAssertTrue(movement.label.contains("Manual deposit"), movement.label)

        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.navigationBars["Overview"].waitForExistence(timeout: 5))
        let available = app.staticTexts["available-balance"].firstMatch
        guard available.waitForExistence(timeout: 5) else {
            XCTFail("Expected the available balance. \(app.debugDescription)")
            return
        }
        XCTAssertTrue(available.label.contains("75.00"), available.label)
        let total = app.descendants(matching: .any)["total-balance"].firstMatch
        XCTAssertTrue(total.label.contains("95.00"), total.label)
        XCTAssertLessThan(available.frame.minY, total.frame.minY)
        XCTAssertTrue(app.staticTexts["This month"].exists)
        XCTAssertFalse(app.buttons["Next month"].exists)
        let budget = app.buttons["home-budget"]
        if !budget.isHittable { app.swipeUp() }
        budget.tap()
        XCTAssertTrue(app.navigationBars["Budget"].waitForExistence(timeout: 5))
    }
}
