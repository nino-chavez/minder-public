import XCTest

/// Captures full-screen Today screenshots for the S1 cold design review
/// (`docs/design/redesign-plan.md` S1, states listed in `DIRECTION.md`).
///
/// These tests never read a real calendar, share provider, or device data.
/// Every state is produced from the DEBUG-only PilotFixtures / UITestFixtures
/// launch-argument fixtures named in `docs/native-test-strategy.md` line 150
/// and `ios/Minder/Minder/UITestFixtures.swift` lines 199-204. They assert
/// only enough to prove the intended state rendered before attaching the
/// screenshot; they are not a substitute for the semantic UI test suite.
final class ScreenReviewCaptureUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: - States 1, 5, 6: real-time calendar fixture, no PilotFixtures.
    //
    // `ContentView.activities` sources Today's card list from
    // `PilotFixtures.activities` unconditionally whenever `-uiTestPilotDay` is
    // present (ContentView.swift:220-226), which makes `-uiTestCalendarFixture`
    // a no-op for card content under that flag — confirmed empirically: an
    // earlier version of this file combined both flags for state 1 and the
    // "Test calendar appointment" fixture title never rendered. The
    // `UITestFixtures.connectedActivity` / `staleDetailStart` fixtures are
    // anchored to `.now` (UITestFixtures.swift:57, 124), not
    // `PilotFixtures.now`, so these three states omit `-uiTestPilotDay`
    // entirely and rely on `referenceNow == Date.now` instead, matching the
    // pattern `VisualCorrectionUITests.launchConnectedDay` already uses.

    @MainActor
    func testCapture01ActiveImportedCalendarEvent() throws {
        let app = launchCalendarOnly(calendarFixture: "connected-event")
        XCTAssertTrue(app.descendants(matching: .any)["right-now-quiet"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["right-now-card"].exists)
        XCTAssertTrue(scrollUntilHittable(app.otherElements["up-next-card"], in: app))
        addScreenshot(named: "01-active-imported-calendar-event", from: app)
    }

    @MainActor
    func testCapture05EmptyDay() throws {
        let app = launchCalendarOnly(calendarFixture: "connected-empty")
        // Empty today is identified by the idle Right Now slot.
        // A second rest-of-day sentence was judged redundant with that slot.
        XCTAssertTrue(scrollUntilHittable(app.descendants(matching: .any)["right-now-clear"], in: app))
        XCTAssertFalse(app.descendants(matching: .any)["today-day-empty"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        addScreenshot(named: "05-empty-day", from: app)
    }

    @MainActor
    func testCapture06CalendarRefreshFailure() throws {
        let app = launchCalendarOnly(calendarFixture: "unavailable-calendar")
        // `calendar-needs-attention` (ContentView.swift:1872) is an
        // accessibility identifier on the containing VStack, not a leaf
        // hit-testable element, so `isHittable` never turns true on it even
        // once it is on screen. Its "Open Calendar setup" button
        // (ContentView.swift:1866) is a real Button and stands in for it.
        let openCalendarSetup = app.buttons["Open Calendar setup"]
        XCTAssertTrue(scrollUntilHittable(openCalendarSetup, in: app, maxSwipes: 20))
        addScreenshot(named: "06-calendar-refresh-failure", from: app)
    }

    // MARK: - State 2: pilot day, no-access calendar fixture (PilotFixtures family activities)

    @MainActor
    func testCapture02UpcomingFamilyActivity() throws {
        let app = launch(calendarFixture: "no-access")
        XCTAssertTrue(scrollUntilHittable(app.staticTexts["Gymnastics"], in: app))
        addScreenshot(named: "02-upcoming-family-activity", from: app)
    }

    // MARK: - State 3: closest available to `TodayCardItem.importedTask`.
    //
    // No DEBUG fixture stages a `TrustedTaskTodayCard` (the source-linked task
    // object DIRECTION.md's matrix calls "Task"). Confirmed by grep: no
    // `-uiTest*` launch argument in `ContentView.swift` seeds
    // `TrustedTaskSourceProjectionAdapter`. The closest reachable state is a
    // Minder-owned untimed task, created the same way
    // `testTaskStaysInItsOwnUntimedTodaySectionAcrossRelaunch`
    // (`MinderUITests.swift:2449`) does. See MANIFEST.md for the caveat.

    @MainActor
    func testCapture03ActionableTask() throws {
        let app = launch(calendarFixture: "no-access")
        let addTask = app.buttons["add-task-header"]
        XCTAssertTrue(scrollUntilHittable(addTask, in: app))
        addTask.tap()
        let titleField = app.textFields["activity-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        replaceText(in: titleField, with: "Pack the gym bag")
        XCTAssertTrue(app.buttons["review-activity"].isHittable)
        app.buttons["review-activity"].tap()
        XCTAssertTrue(app.navigationBars["Review before saving"].waitForExistence(timeout: 5))
        app.buttons["save-activity"].tap()
        let saved = app.alerts["Minder updated"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.buttons["Done"].tap()
        XCTAssertTrue(scrollUntilHittable(app.staticTexts["Pack the gym bag"], in: app, maxSwipes: 12))
        addScreenshot(named: "03-actionable-task", from: app)
    }

    // MARK: - State 4: dense mixed day

    @MainActor
    func testCapture04DenseMixedDay() throws {
        let app = launch(calendarFixture: "no-access", mixed: true)
        XCTAssertTrue(scrollUntilHittable(app.staticTexts["Personal focus time"], in: app))
        addScreenshot(named: "04-dense-mixed-day", from: app)
    }

    // MARK: - State 8: Accessibility XXXL of state 4, via a per-launch
    // content-size override so the shared simulator's default text size is
    // never touched (`VisualCorrectionUITests.swift` already uses this
    // `-UIPreferredContentSizeCategoryName` pattern for the same reason).

    @MainActor
    func testCapture08AccessibilityXXXL() throws {
        let app = launch(
            calendarFixture: "no-access",
            mixed: true,
            additionalArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        )
        XCTAssertTrue(scrollUntilHittable(app.staticTexts["Personal focus time"], in: app, maxSwipes: 12))
        addScreenshot(named: "08-accessibility-xxxl", from: app)
    }

    // MARK: - State 9: Increased Contrast of state 1. There is no in-app
    // launch-argument override for the real "Increase Contrast" accessibility
    // setting (only `-MinderUITestColorScheme` for light/dark exists in
    // source), so this state depends on the simulator's `simctl ui
    // increase_contrast` setting being enabled by the caller before this test
    // runs and disabled again immediately after — see MANIFEST.md and the
    // capture command that ran this test in isolation.

    @MainActor
    func testCapture09IncreasedContrast() throws {
        let app = launchCalendarOnly(calendarFixture: "connected-event")
        XCTAssertTrue(scrollUntilHittable(app.otherElements["up-next-card"], in: app))
        addScreenshot(named: "09-increased-contrast", from: app)
    }

    // MARK: - State 10: completion + Undo. Completes the mixed-day
    // Minder-owned activity (not a `TodayCardItem.importedTask`) because that
    // is the item this fixture set already wires to a completion control and
    // an Undo banner; see MANIFEST.md.

    @MainActor
    func testCapture10CompletedWithUndo() throws {
        let app = launch(calendarFixture: "no-access", mixed: true)
        let completion = app.buttons["activity-completion-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        XCTAssertTrue(scrollUntilHittable(completion, in: app))
        XCTAssertEqual(completion.value as? String, "Not completed")
        completion.tap()
        XCTAssertEqual(completion.value as? String, "Completed")
        let banner = app.otherElements["local-undo-banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        addScreenshot(named: "10-completed-task-with-undo", from: app)
    }

    // MARK: - State 11: the add-activity review sheet.

    @MainActor
    func testCapture11AddActivityReviewSheet() throws {
        let app = launch(calendarFixture: "connected-event")
        let add = app.buttons["add-activity-header"]
        XCTAssertTrue(scrollUntilHittable(add, in: app))
        add.tap()
        let titleField = app.textFields["activity-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        replaceText(in: titleField, with: "Afternoon pickup")
        app.buttons["review-activity"].tap()
        XCTAssertTrue(app.navigationBars["Review before saving"].waitForExistence(timeout: 5))
        addScreenshot(named: "11-add-activity-review-sheet", from: app)
    }

    // MARK: - State 12: the activity Details sheet for the imported calendar
    // event captured in state 1.

    @MainActor
    func testCapture12ActivityDetailsSheet() throws {
        let app = launchCalendarOnly(calendarFixture: "connected-event")
        let details = app.buttons.matching(
            NSPredicate(format: "label == %@", "Open details for Test calendar appointment")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        addScreenshot(named: "12-activity-details-sheet", from: app)
    }

    // MARK: - States 13 and 14: a reviewed together card and the sheet naming its
    // members (FP-19), from the trusted-day projection fixture.

    @MainActor
    func testCapture13ReviewedTogetherCardAndMembers() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestTrustedDayProjection"]
        app.launch()
        dismissResetNotice(in: app)
        let combined = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "today-duplicate-disclosure-calendar-ui-trusted-maya-"
        )).firstMatch
        XCTAssertTrue(scrollUntilHittable(combined, in: app))
        addScreenshot(named: "13-reviewed-together-card", from: app)
        combined.tap()
        XCTAssertTrue(app.descendants(matching: .any)["today-duplicate-disclosure"].waitForExistence(timeout: 5))
        addScreenshot(named: "14-reviewed-together-members", from: app)
    }

    // MARK: - State 15: Trip details naming the reviewed provider.

    @MainActor
    func testCapture15TripDetailsProvider() throws {
        let app = launch(calendarFixture: "no-access", additionalArguments: ["-uiTestTravelGuidanceDuplicate"])
        let tripDetails = app.otherElements["up-next-card"].buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "trip-details-")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(tripDetails, in: app))
        tripDetails.tap()
        XCTAssertTrue(app.descendants(matching: .any)["trip-detail-provider"].waitForExistence(timeout: 5))
        addScreenshot(named: "15-trip-details-provider", from: app)
    }

    // MARK: - States 16 and 17: a fresh install with a connected calendar.
    // Since ADR-0020 the trusted projection mounts without any acceptance, so
    // these are what production shows from Today's ••• menu: Sources, and the
    // Sources sheet. Today itself on an active and an empty day is states 1
    // and 5.

    @MainActor
    func testCapture16FreshInstallMoreMenu() throws {
        let app = launchCalendarOnly(calendarFixture: "connected-event")
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        XCTAssertTrue(app.buttons["open-trusted-day-sources"].waitForExistence(timeout: 5), "Sources is missing from More.")
        addScreenshot(named: "16-fresh-install-more-menu", from: app)
    }

    @MainActor
    func testCapture17FreshInstallSourcesSheet() throws {
        let app = launchCalendarOnly(calendarFixture: "connected-event")
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        let sources = app.buttons["open-trusted-day-sources"]
        XCTAssertTrue(sources.waitForExistence(timeout: 5), "Sources is missing from More.")
        sources.tap()
        XCTAssertTrue(app.otherElements["trusted-day-source-inspection"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["trusted-day-source-list"].waitForExistence(timeout: 5))
        addScreenshot(named: "17-fresh-install-sources-sheet", from: app)
    }

    // MARK: - Helpers

    @MainActor
    private func launch(
        calendarFixture: String,
        mixed: Bool = false,
        additionalArguments: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = [
            "-resetPilotData",
            "-uiTestPilotDay",
            "-uiTestCalendarFixture", calendarFixture,
        ]
        if mixed { arguments.append("-uiTestMixedDay") }
        arguments.append(contentsOf: additionalArguments)
        app.launchArguments = arguments
        app.launch()
        dismissResetNotice(in: app)
        return app
    }

    /// For states 1, 5, 6, 9, 12, 16, and 17, which need `-uiTestCalendarFixture`
    /// content to actually reach Today's card list. See the comment above
    /// `testCapture01ActiveImportedCalendarEvent`.
    @MainActor
    private func launchCalendarOnly(calendarFixture: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData",
            "-uiTestCalendarFixture", calendarFixture,
        ]
        app.launch()
        dismissResetNotice(in: app)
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

    /// `element.exists` reports accessibility-tree presence, not on-screen
    /// visibility — SwiftUI can keep an off-screen element's node reachable,
    /// so a `scrollUntilExists` gate can pass while the element (and the
    /// content it names) is not actually in the captured frame. Every
    /// screenshot gate here uses hittable-and-on-frame instead, after two
    /// captures (states 1/6 and 2/3) came back pixel-identical because their
    /// gating checks were satisfied without the claimed content on screen.
    private func scrollUntilHittable(
        _ element: XCUIElement,
        in app: XCUIApplication,
        maxSwipes: Int = 8
    ) -> Bool {
        for _ in 0..<maxSwipes {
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
        XCUIDevice.shared.orientation = .portrait
        XCTAssertLessThan(
            app.frame.width,
            app.frame.height,
            "Screen-review captures must be portrait; got \(Int(app.frame.width))×\(Int(app.frame.height))."
        )
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
