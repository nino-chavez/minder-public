import XCTest

final class AssistantReviewedCommandUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testLocalFixtureReviewCorrectSaveAndRelaunchesIntoToday() throws {
        let app = launch(reset: true)
        openReview(in: app)

        let title = app.textFields["assistant-proposal-field-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        replaceText(in: title, with: "Corrected local pickup")
        XCTAssertTrue(app.descendants(matching: .any)["assistant-proposal-unresolved-start"].exists)

        let save = app.buttons["assistant-proposal-save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()
        XCTAssertTrue(app.navigationBars["Local save record"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["assistant-proposal-audit-outcome"].exists)
        app.buttons["assistant-proposal-audit-close"].tap()
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Corrected local pickup"], in: app))

        app.terminate()
        let relaunched = launch(reset: false)
        XCTAssertTrue(scrollUntilExists(relaunched.staticTexts["Corrected local pickup"], in: relaunched))
    }

    @MainActor
    func testCancelFromLocalReviewCreatesNoActivity() throws {
        let app = launch(reset: true)
        openReview(in: app)

        app.buttons["assistant-proposal-cancel"].tap()
        XCTAssertFalse(app.navigationBars["Review suggestion"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["Synthetic school pickup"].exists)

        app.terminate()
        let relaunched = launch(reset: false)
        XCTAssertFalse(relaunched.staticTexts["Synthetic school pickup"].exists)
    }

    @MainActor
    func testDebugResetClearsTheSavedAssistantFixtureBeforeTheSameRequestCanSaveAgain() throws {
        let app = launch(reset: true)
        saveReviewedFixture("Reset me", in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Reset me"], in: app))

        app.terminate()
        let reset = launch(reset: true)
        XCTAssertFalse(reset.staticTexts["Reset me"].exists)

        saveReviewedFixture("Saved after reset", in: reset)
        XCTAssertTrue(scrollUntilExists(reset.staticTexts["Saved after reset"], in: reset))
    }

    @MainActor
    func testUserResetClearsTheSavedAssistantFixtureBeforeTheSameRequestCanSaveAgain() throws {
        let app = launch(reset: true)
        saveReviewedFixture("Remove by user", in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Remove by user"], in: app))

        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(returnToTop(in: app, until: more))
        more.tap()
        let settings = app.buttons["open-minder-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let reset = app.buttons["reset-minder-data"]
        XCTAssertTrue(scrollUntilHittable(reset, in: app))
        reset.tap()
        XCTAssertTrue(app.alerts["Reset Minder data?"].waitForExistence(timeout: 5))
        app.alerts["Reset Minder data?"].buttons["Reset Minder data"].tap()
        XCTAssertTrue(app.alerts["Minder Settings"].waitForExistence(timeout: 5))
        app.alerts["Minder Settings"].buttons["Done"].tap()

        XCTAssertFalse(app.staticTexts["Remove by user"].exists)
        saveReviewedFixture("Saved after user reset", in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Saved after user reset"], in: app))
    }

    private func launch(reset: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (reset ? ["-resetPilotData"] : []) + [
            "-uiTestPilotDay",
            "-uiTestCalendarFixture", "no-access",
            "-uiTestAssistantProposalFixture"
        ]
        app.launch()
        if reset {
            let acknowledgement = app.alerts["Minder Settings"]
            XCTAssertTrue(acknowledgement.waitForExistence(timeout: 5))
            acknowledgement.buttons["Done"].tap()
            XCTAssertTrue(acknowledgement.waitForNonExistence(timeout: 5))
        }
        return app
    }

    private func openReview(in app: XCUIApplication) {
        let openFixture = app.buttons["open-assistant-proposal-fixture"]
        XCTAssertTrue(returnToTop(in: app, until: openFixture))
        openFixture.tap()
        let continueReview = app.buttons["assistant-proposal-continue"]
        XCTAssertTrue(scrollUntilHittable(continueReview, in: app))
        continueReview.tap()
        XCTAssertTrue(app.navigationBars["Review suggestion"].waitForExistence(timeout: 5))
    }

    private func saveReviewedFixture(_ value: String, in app: XCUIApplication) {
        openReview(in: app)
        let title = app.textFields["assistant-proposal-field-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        replaceText(in: title, with: value)
        let save = app.buttons["assistant-proposal-save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()
        XCTAssertTrue(app.navigationBars["Local save record"].waitForExistence(timeout: 5))
        app.buttons["assistant-proposal-audit-close"].tap()
    }

    private func replaceText(in field: XCUIElement, with value: String) {
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 128))
        field.typeText(value)
    }

    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        let reviewForm = app.collectionViews.firstMatch
        let usesPopoverContainer = reviewForm.exists && reviewForm.frame.width < app.frame.width - 1
        for _ in 0..<8 {
            if usesPopoverContainer {
                let midpoint = CGPoint(x: element.frame.midX, y: element.frame.midY)
                if element.isHittable && reviewForm.frame.contains(midpoint) { return true }
                reviewForm.swipeUp()
            } else {
                if element.isHittable && app.frame.intersects(element.frame) { return true }
                app.swipeUp()
            }
        }
        if usesPopoverContainer {
            let midpoint = CGPoint(x: element.frame.midX, y: element.frame.midY)
            return element.isHittable && reviewForm.frame.contains(midpoint)
        }
        return element.isHittable && app.frame.intersects(element.frame)
    }

    private func scrollUntilExists(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<8 {
            if element.exists { return true }
            app.swipeUp()
        }
        return element.exists
    }

    private func returnToTop(in app: XCUIApplication, until element: XCUIElement) -> Bool {
        let today = app.scrollViews["today-scroll-view"]
        guard today.waitForExistence(timeout: 5) else { return false }
        for _ in 0..<6 {
            if element.isHittable { return true }
            today.swipeDown()
        }
        return element.isHittable
    }

}
