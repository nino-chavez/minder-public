import XCTest

final class AssistantExactTargetEntryUITests: XCTestCase {
    @MainActor
    func testImportedActivityAskMinderStopsAtAnExactLocalPreflightWithoutSave() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestPilotDay", "-uiTestCalendarFixture", "no-access"]
        app.launch()

        let importedItem = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-details-calendar-maya-gymnastics-")
        ).firstMatch
        XCTAssertTrue(importedItem.waitForExistence(timeout: 5))
        importedItem.tap()

        let askMinder = app.buttons["activity-detail-ask-minder"]
        XCTAssertTrue(scrollUntilHittable(askMinder, in: app))
        askMinder.tap()

        // Ask Minder opens the on-device selected-item review (d4fbecc9). Its preflight
        // binds to this exact occurrence and shows a fixed field boundary before anything
        // runs. Nothing is processed until the person consents, and Save is never offered.
        XCTAssertTrue(app.navigationBars["Ask Minder"].waitForExistence(timeout: 5))
        let target = app.descendants(matching: .any)["on-device-assistant-target"]
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        let targetText = target.label + " " + ((target.value as? String) ?? "")
        XCTAssertTrue(
            targetText.contains("maya-gymnastics"),
            "The preflight names the exact imported occurrence, not a broad search."
        )
        XCTAssertTrue(app.descendants(matching: .any)["on-device-assistant-included"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["on-device-assistant-excluded"].exists)
        let consent = app.buttons["on-device-assistant-consent"]
        XCTAssertTrue(scrollUntilHittable(consent, in: app), "Processing waits for explicit consent.")
        XCTAssertTrue(app.buttons["on-device-assistant-decline"].exists)
        XCTAssertFalse(app.activityIndicators.firstMatch.exists, "Nothing runs on appearance.")
        XCTAssertFalse(app.buttons["Save to Minder"].exists)
        XCTAssertFalse(app.buttons["assistant-proposal-save"].exists)

        let cancel = app.buttons["on-device-assistant-cancel"]
        XCTAssertTrue(cancel.isHittable)
        cancel.tap()
        XCTAssertTrue(app.navigationBars["Ask Minder"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Gymnastics"].exists, "Cancel returns to the same activity.")
    }

    @MainActor
    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists && element.isHittable
    }
}
