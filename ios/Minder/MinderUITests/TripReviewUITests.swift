import XCTest

/// Exercises the actual manual-travel and Trip-review screens. This stays on
/// the local pilot route: it creates no Calendar event, provider action, or
/// network request.
final class TripReviewUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testReviewedManualTravelCreatesOneTripThenProjectsAfterRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let addActivity = app.buttons["add-activity-header"]
        XCTAssertTrue(scrollUntilHittable(addActivity, in: app))
        addActivity.tap()

        let manualTravel = app.buttons["start-manual-travel"]
        XCTAssertTrue(scrollUntilHittable(manualTravel, in: app))
        manualTravel.tap()

        let confirmation = app.textFields["manual-travel-confirmation"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        replaceText(
            in: confirmation,
            with: "United\nFlight UA 661\nORD -> EWR\nAug 26, 2026 9:00 AM - Aug 26, 2026 12:15 PM\nConfirmation: ABC123"
        )
        app.buttons["review-manual-travel"].tap()
        XCTAssertTrue(app.navigationBars["Review travel details"].waitForExistence(timeout: 5))

        app.buttons["review-manual-trip"].tap()
        XCTAssertTrue(app.navigationBars["Review Trip"].waitForExistence(timeout: 5))

        // This UI proof supplies all missing schedule fields explicitly. The
        // deterministic Trip tests separately cover rejected raw confirmation.
        let save = app.buttons["save-reviewed-trip"]
        XCTAssertTrue(scrollUntilHittable(app.buttons["set-trip-start"], in: app))
        app.buttons["set-trip-start"].tap()
        XCTAssertTrue(scrollUntilHittable(app.buttons["set-trip-end"], in: app))
        app.buttons["set-trip-end"].tap()
        // The form's defaults are now and now + 1 hour. Read as Chicago then New York wall
        // times, that is a zero-length segment in every device timezone, which the review
        // correctly refuses. Enter the confirmation's own schedule instead.
        setTripPicker("trip-start", day: "August 26", month: "August 2026", hour: "9", minute: "00", period: "AM", in: app)
        setTripPicker("trip-end", day: "August 26", month: "August 2026", hour: "12", minute: "15", period: "PM", in: app)
        replaceText(in: app.textFields["trip-start-timezone"], with: "America/Chicago")
        replaceText(in: app.textFields["trip-end-timezone"], with: "America/New_York")

        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()

        // The receipt and any error render at the top of a lazy form; scroll back to it.
        let receipt = app.descendants(matching: .any)["trip-review-saved-receipt"]
        let reviewError = app.descendants(matching: .any)["trip-review-error"]
        let form = app.collectionViews.firstMatch
        for _ in 0..<6 where !receipt.waitForExistence(timeout: 1) && !reviewError.exists {
            form.swipeDown()
        }
        guard receipt.waitForExistence(timeout: 5) else {
            let error = reviewError
            XCTFail("Expected a saved Trip receipt; review error: \(error.exists ? error.label : "none")")
            return
        }
        let identities = app.staticTexts["trip-review-saved-identities"]
        XCTAssertTrue(identities.exists)
        XCTAssertTrue(identities.label.contains("Trip "))
        XCTAssertTrue(identities.label.contains("segment "))
        XCTAssertFalse(save.isEnabled, "The saved receipt must block a re-tap from creating another segment.")

        app.buttons["close-trip-review-receipt"].tap()
        XCTAssertTrue(app.buttons["add-activity-header"].waitForExistence(timeout: 5))

        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = pilotDayArguments()
        relaunched.launch()
        XCTAssertTrue(relaunched.buttons["add-activity-header"].waitForExistence(timeout: 5))

        // The pilot day is August 20; the reviewed schedule above is August 26. Navigate by the visible
        // day control instead of injecting or mutating persisted Trip data.
        for _ in 0..<6 {
            let nextDay = relaunched.buttons["next-day"]
            XCTAssertTrue(scrollUntilHittable(nextDay, in: relaunched))
            nextDay.tap()
        }

        // Each projected leg carries one Trip details button. The departure leads the day
        // as the Up Next card; the arrival follows in Later.
        let projections = relaunched.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "trip-details-trip-")
        )
        XCTAssertTrue(scrollUntilExists(projections.firstMatch, in: relaunched))
        XCTAssertTrue(scrollUntilExists(relaunched.otherElements.matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@", "timeline-item-trip-", ":flightArrival:")
        ).firstMatch, in: relaunched))
        XCTAssertEqual(projections.count, 2, "One reviewed flight segment projects one departure and one arrival on its reviewed day.")
        XCTAssertEqual(projections.matching(NSPredicate(format: "identifier CONTAINS %@", ":flightDeparture:")).count, 1)
        XCTAssertEqual(projections.matching(NSPredicate(format: "identifier CONTAINS %@", ":flightArrival:")).count, 1)
        XCTAssertTrue(relaunched.staticTexts["UA 661 · ORD → EWR"].exists)
    }

    /// Sets a reviewed Trip picker to an exact wall time, independent of the
    /// simulator's clock. The date goes through the calendar popover and the time
    /// through the wheels. While a popover is open the picker's buttons reorder, so
    /// each opener is tapped at the screen position recorded before it opened.
    private func setTripPicker(
        _ identifier: String,
        day: String,
        month: String,
        hour: String,
        minute: String,
        period: String,
        in app: XCUIApplication
    ) {
        let picker = app.datePickers[identifier]
        XCTAssertTrue(scrollUntilHittable(picker.buttons.element(boundBy: 1), in: app))

        let dateFrame = picker.buttons.element(boundBy: 1).frame
        tap(dateFrame, in: app)
        let dayButton = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", day)).firstMatch
        for _ in 0..<3 where !app.staticTexts[month].exists && !app.buttons[month].exists {
            app.buttons["Previous Month"].tap()
        }
        XCTAssertTrue(dayButton.waitForExistence(timeout: 5), "Missing calendar day \(day)")
        dayButton.tap()
        dismissTripPickerPopover(tapping: dateFrame, in: app)

        let timeFrame = picker.buttons.element(boundBy: 2).frame
        tap(timeFrame, in: app)
        let wheels = app.pickerWheels
        XCTAssertTrue(wheels.firstMatch.waitForExistence(timeout: 5))
        wheels.element(boundBy: 0).adjust(toPickerWheelValue: hour)
        wheels.element(boundBy: 1).adjust(toPickerWheelValue: minute)
        wheels.element(boundBy: 2).adjust(toPickerWheelValue: period)
        dismissTripPickerPopover(tapping: timeFrame, in: app)
    }

    private func tap(_ frame: CGRect, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.midY))
            .tap()
    }

    /// Tapping the opener's position lands outside the popover; its dimming layer takes
    /// the tap and dismisses.
    private func dismissTripPickerPopover(tapping opener: CGRect, in app: XCUIApplication) {
        let calendar = app.buttons["Previous Month"]
        let wheels = app.pickerWheels.firstMatch
        for _ in 0..<2 where calendar.exists || wheels.exists {
            tap(opener, in: app)
            _ = calendar.waitForNonExistence(timeout: 2)
            _ = wheels.waitForNonExistence(timeout: 2)
        }
        XCTAssertFalse(calendar.exists || wheels.exists, "The date popover must close.")
    }

    /// Resetting pilot data presents its own acknowledgement alert, which covers Today.
    private func dismissPilotDataResetNotice(in app: XCUIApplication) {
        let resetNotice = app.alerts["Minder Settings"]
        guard resetNotice.waitForExistence(timeout: 5) else { return }
        resetNotice.buttons["Done"].tap()
        XCTAssertTrue(resetNotice.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["ui-test-fixtures-ready"].waitForExistence(timeout: 10))
    }

    private func pilotDayArguments(reset: Bool = false) -> [String] {
        var arguments = ["-uiTestPilotDay", "-uiTestCalendarFixture", "no-access"]
        if reset { arguments.insert("-resetPilotData", at: 0) }
        return arguments
    }

    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<8 {
            if element.isHittable && app.frame.intersects(element.frame) { return true }
            app.swipeUp()
        }
        for _ in 0..<8 {
            if element.isHittable && app.frame.intersects(element.frame) { return true }
            app.swipeDown()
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

    private func replaceText(in field: XCUIElement, with value: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 128))
        field.typeText(value)
    }
}
