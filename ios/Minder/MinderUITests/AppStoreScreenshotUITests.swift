import XCTest

/// Captures App Store candidate screenshots from explicit DEBUG-only fixtures.
/// These tests never read a calendar, share provider, or device data.
final class AppStoreScreenshotUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testCaptureToday() throws {
        let app = launchPilotDay(reset: true, mixed: true)
        XCTAssertTrue(app.buttons["add-activity-header"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your Day"].exists)
        XCTAssertTrue(app.staticTexts["Sample day · fictional details"].exists)
        XCTAssertFalse(app.staticTexts["Harper’s Day"].exists)
        addScreenshot(named: "01-today", from: app)
    }

    @MainActor
    func testCaptureActivityReview() throws {
        let app = launchPilotDay(reset: true)
        XCTAssertTrue(scrollUntilHittable(app.buttons["add-activity-header"], in: app))
        app.buttons["add-activity-header"].tap()
        let title = app.textFields["activity-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        replaceText(in: title, with: "Afternoon pickup")
        app.buttons["review-activity"].tap()
        XCTAssertTrue(app.navigationBars["Review before saving"].waitForExistence(timeout: 5))
        addScreenshot(named: "02-activity-review", from: app)
    }

    @MainActor
    func testCaptureTaskReview() throws {
        let app = launchPilotDay(reset: true)
        XCTAssertTrue(scrollUntilHittable(app.buttons["add-task-header"], in: app))
        app.buttons["add-task-header"].tap()
        let title = app.textFields["activity-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        replaceText(in: title, with: "Pack the blue backpack")
        app.buttons["review-activity"].tap()
        XCTAssertTrue(app.navigationBars["Review before saving"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["activity-review-schedule"].label, "No date or time")
        addScreenshot(named: "03-task-review", from: app)
    }

    @MainActor
    func testCaptureSharedReview() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData",
            "-uiTestAppStoreDay",
            "-uiTestCalendarFixture", "connected-empty",
            "-uiTestPendingShareDraft",
        ]
        app.launch()
        dismissResetNotice(in: app)

        app.terminate()
        app.launchArguments = [
            "-uiTestAppStoreDay",
            "-uiTestCalendarFixture", "connected-empty",
            "-uiTestPendingShareDraft",
        ]
        app.launch()
        XCTAssertTrue(app.navigationBars["Review shared selection"].waitForExistence(timeout: 5))
        addScreenshot(named: "04-shared-review", from: app)
    }

    @MainActor
    private func launchPilotDay(reset: Bool, mixed: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-uiTestAppStoreDay", "-uiTestCalendarFixture", "no-access"]
        if mixed { arguments.append("-uiTestMixedDay") }
        if reset { arguments.insert("-resetPilotData", at: 0) }
        app.launchArguments = arguments
        app.launch()
        if reset { dismissResetNotice(in: app) }
        return app
    }

    @MainActor
    private func dismissResetNotice(in app: XCUIApplication) {
        let resetNotice = app.alerts["Minder Settings"]
        if resetNotice.waitForExistence(timeout: 5) {
            resetNotice.buttons["Done"].tap()
            XCTAssertTrue(resetNotice.waitForNonExistence(timeout: 5))
        }
        XCTAssertTrue(app.descendants(matching: .any)["ui-test-fixtures-ready"].waitForExistence(timeout: 10))
    }


    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<8 {
            if element.isHittable && app.frame.intersects(element.frame) { return true }
            app.swipeUp()
        }
        return element.isHittable && app.frame.intersects(element.frame)
    }

    private func replaceText(in field: XCUIElement, with value: String) {
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 128))
        field.typeText(value)
    }

    private func addScreenshot(named name: String, from app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
