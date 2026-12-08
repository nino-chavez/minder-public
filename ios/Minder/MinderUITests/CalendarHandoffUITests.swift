import XCTest

/// Cross-app checks for Activity details' Open in Calendar: tap it, then assert
/// where Calendar.app actually lands. Ported from the Marquee line (S8 defect 3,
/// a year-grid landing) onto the original Today's Details.
final class CalendarHandoffUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// On a fresh simulator Calendar asks for location, then notification,
    /// permission the first time it opens. An unanswered alert outlives the
    /// test and covers Minder in the next one, where nothing is hittable.
    override func tearDownWithError() throws {
        Self.dismissCalendarPermissionPrompts()
        XCUIApplication(bundleIdentifier: "com.apple.mobilecal").terminate()
    }

    @MainActor
    func testOpenInCalendarLandsCalendarAppOnTheEventsDay() throws {
        let app = launchWithConnectedEvent()
        openInCalendarFromUpNextDetails(in: app)

        let calendarApp = XCUIApplication(bundleIdentifier: "com.apple.mobilecal")
        XCTAssertEqual(
            calendarApp.wait(for: .runningForeground, timeout: 10),
            true,
            "Calendar.app did not come to the foreground after tapping Open in Calendar"
        )
        Self.dismissCalendarPermissionPrompts()

        let expectedDay = Self.expectedDayHeaderFragment()
        let dayHeader = calendarApp.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", expectedDay)
        ).firstMatch
        XCTAssertTrue(
            dayHeader.waitForExistence(timeout: 10),
            "expected Calendar to show a header containing \"\(expectedDay)\", the fixture event's day"
        )
        let yearOnlyLabel = calendarApp.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "^[0-9]{4}$")
        ).firstMatch
        XCTAssertFalse(yearOnlyLabel.exists, "a bare 4-digit year label suggests Calendar opened on the Year grid")
    }

    @MainActor
    func testChoosingAnUninstalledTargetStillLandsAppleCalendarOnTheEventsDay() throws {
        let app = launchWithConnectedEvent(extraArguments: ["-\(calendarHandoffTargetDefaultsKey)", "fantastical"])
        openInCalendarFromUpNextDetails(in: app)

        let calendarApp = XCUIApplication(bundleIdentifier: "com.apple.mobilecal")
        XCTAssertEqual(
            calendarApp.wait(for: .runningForeground, timeout: 10),
            true,
            "chose Fantastical (not installed); Apple Calendar should open as the fallback"
        )
        Self.dismissCalendarPermissionPrompts()

        let dayHeader = calendarApp.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", Self.expectedDayHeaderFragment())
        ).firstMatch
        XCTAssertTrue(dayHeader.waitForExistence(timeout: 10), "fallback to Apple Calendar did not land on the event's day")
    }

    private let calendarHandoffTargetDefaultsKey = "minder.calendar-handoff-target"

    @MainActor
    private func launchWithConnectedEvent(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-event"] + extraArguments
        app.launch()
        let resetNotice = app.alerts["Minder Settings"]
        if resetNotice.waitForExistence(timeout: 5) {
            resetNotice.buttons["Done"].tap()
        }
        return app
    }

    @MainActor
    private func openInCalendarFromUpNextDetails(in app: XCUIApplication) {
        let details = app.otherElements["up-next-card"].buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-details-")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(details, in: app), "Up Next Details is not reachable")
        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))

        let openInCalendar = app.buttons["open-in-calendar"]
        XCTAssertTrue(scrollUntilHittable(openInCalendar, in: app), "Open in Calendar is not reachable in Details")
        openInCalendar.tap()
    }

    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists && element.isHittable
    }

    /// SpringBoard presents the permission alerts over whichever app is in
    /// front. Don't Allow settles each one for the simulator, so Calendar does
    /// not ask again in a later test; Allow Once would ask again next launch.
    private static func dismissCalendarPermissionPrompts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let dontAllow = springboard.alerts.buttons.matching(
            NSPredicate(format: "label IN %@", ["Don’t Allow", "Don't Allow"])
        ).firstMatch
        for _ in 0..<3 {
            guard dontAllow.waitForExistence(timeout: 3) else { return }
            dontAllow.tap()
        }
    }

    /// Mirrors `UITestFixtures.connectedActivity`'s start: an hour out, or five
    /// minutes out when an hour would cross midnight.
    private static func expectedDayHeaderFragment() -> String {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date.now
        let oneHour = calendar.date(byAdding: .hour, value: 1, to: now)!
        let startOfTomorrow = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now)!)
        let start = oneHour < startOfTomorrow ? oneHour : now.addingTimeInterval(5 * 60)
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: start)
    }
}
