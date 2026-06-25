import XCTest

/// Smoke UI tests that tap through every tab without requiring camera access.
final class CombUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func launch(pro: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["COMB_NO_SK"] = "1"   // no StoreKit sign-in prompt
        app.launchEnvironment["COMB_SEED"] = "1"    // one seeded statement
        if pro { app.launchEnvironment["COMB_FORCE_PRO"] = "1" }
        app.launch()
        return app
    }

    func testTabsExistAndSwitch() {
        let app = launch()
        XCTAssertTrue(app.tabBars.buttons["Scan"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Statements"].tap()
        app.tabBars.buttons["Saved"].tap()
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
    }

    func testSeededStatementOpens() {
        let app = launch()
        app.tabBars.buttons["Statements"].tap()
        let cell = app.staticTexts["Chase Sapphire"]
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        cell.tap()
        XCTAssertTrue(app.navigationBars.element.waitForExistence(timeout: 3))
    }

    func testSavedTabShowsLedger() {
        let app = launch(pro: true)
        app.tabBars.buttons["Saved"].tap()
        XCTAssertTrue(app.navigationBars["Saved"].waitForExistence(timeout: 5))
    }
}
