import XCTest

/// A compact production-surface gate for the visual corrections release.
///
/// These tests use only deterministic Calendar fixtures. They deliberately
/// assert the absence of prototype controls that made the reviewed Today view
/// look like a diagnostic console, without depending on a real account or a
/// pixel-by-pixel screenshot comparison.
final class VisualCorrectionUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testTodayShowsTheDayWithoutDiagnosticControls() throws {
        let app = launchConnectedDay(reset: true)

        XCTAssertTrue(
            scrollUntilExists(app.otherElements["up-next-card"], in: app),
            "The deterministic day content must be reachable before any optional setup."
        )
        XCTAssertFalse(app.descendants(matching: .any)["reviewed-route-origin-name"].exists)
        XCTAssertFalse(app.buttons["offline-save-trusted-day"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["selected-communication-explicit-entry"].exists)
        XCTAssertFalse(app.buttons["trusted-day-planning-entry"].exists)
    }

    @MainActor
    func testRightNowPrecedesRoutineTodayControls() throws {
        let app = launchConnectedDay(reset: true)

        let quietNow = app.descendants(matching: .any)["right-now-quiet"]
        let upNext = app.descendants(matching: .any)["up-next-card"]
        let routineControls = app.descendants(matching: .any)["today-routine-controls"]

        XCTAssertTrue(quietNow.waitForExistence(timeout: 5))
        XCTAssertTrue(upNext.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["right-now-card"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["right-now-clear"].exists)
        XCTAssertTrue(scrollUntilExists(routineControls, in: app))
        XCTAssertFalse(app.descendants(matching: .any)["today-schedule-controls"].exists)
        XCTAssertLessThan(
            quietNow.frame.maxY,
            upNext.frame.minY,
            "Quiet now sits above Up Next without a raised Right Now card."
        )
        XCTAssertLessThan(
            upNext.frame.minY,
            routineControls.frame.minY,
            "Creation and date controls wait until after Up Next when something is coming."
        )

        XCTAssertTrue(scrollUntilHittable(app.buttons["add-activity-header"], in: app))
        XCTAssertTrue(scrollUntilHittable(app.buttons["today-more-menu"], in: app))
    }

    @MainActor
    func testTodayCardsExposeStateSeparatelyFromActivityIdentity() throws {
        let app = launchConnectedDay(reset: true)

        let upNext = app.descendants(matching: .any)["up-next-card"]
        XCTAssertTrue(scrollUntilExists(upNext, in: app))
        let summary = upNext.value as? String ?? ""
        XCTAssertTrue(summary.contains("State: Priority"))
        XCTAssertTrue(summary.contains("Identity:"))
    }

    @MainActor
    func testUpNextActionsExposeClearActionAndMenuSemantics() throws {
        let app = launchConnectedDay(
            reset: true,
            additionalArguments: [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            ]
        )
        let upNext = app.descendants(matching: .any)["up-next-card"]
        XCTAssertTrue(scrollUntilExists(upNext, in: app))

        let completion = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-completion-calendar-")
        ).firstMatch
        let details = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-details-calendar-")
        ).firstMatch
        let attention = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Attention for Test calendar appointment")
        ).firstMatch

        XCTAssertFalse(completion.exists, "Imported Calendar events have no completion control")

        XCTAssertTrue(scrollUntilHittable(details, in: app))
        XCTAssertEqual(details.label, "Open details for Test calendar appointment")
        XCTAssertGreaterThanOrEqual(details.frame.height, 44)

        // Up Next carries no attention control; it lives in Details (3d17096c, cold review
        // docs/evidence/screen-reviews/today-cards-16007df.md).
        XCTAssertFalse(upNext.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Attention for Test calendar appointment")
        ).firstMatch.exists)

        let initialScreenshot = XCTAttachment(screenshot: upNext.screenshot())
        initialScreenshot.name = "Up Next action cluster"
        initialScreenshot.lifetime = .keepAlways
        add(initialScreenshot)

        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollUntilHittable(attention, in: app))
        XCTAssertEqual(attention.label, "Attention for Test calendar appointment: Priority")
        XCTAssertGreaterThanOrEqual(attention.frame.height, 44)

    }

    @MainActor
    func testUpNextActionsStayLegibleAtAccessibilityTextSize() throws {
        let app = launchConnectedDay(
            reset: true,
            additionalArguments: [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        )
        let upNext = app.descendants(matching: .any)["up-next-card"]
        XCTAssertTrue(scrollUntilExists(upNext, in: app))

        let completion = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-completion-calendar-")
        ).firstMatch
        let details = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-details-calendar-")
        ).firstMatch
        let attention = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Attention for Test calendar appointment")
        ).firstMatch

        XCTAssertFalse(completion.exists, "Imported Calendar events have no completion control")
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        XCTAssertFalse(upNext.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Attention for Test calendar appointment")
        ).firstMatch.exists, "Up Next's attention lives in Details.")
        XCTAssertGreaterThanOrEqual(details.frame.height, 44)
        XCTAssertGreaterThanOrEqual(details.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(details.frame.maxX, app.frame.maxX)

        let screenshot = XCTAttachment(screenshot: upNext.screenshot())
        screenshot.name = "Up Next action cluster at Accessibility XXXL"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollUntilHittable(attention, in: app))
        XCTAssertGreaterThanOrEqual(attention.frame.height, 44)
        XCTAssertGreaterThanOrEqual(attention.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(attention.frame.maxX, app.frame.maxX)

    }

    @MainActor
    func testMinderOwnedSecondaryActionsStackAtAccessibilityTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData",
            "-uiTestPilotDay",
            "-uiTestCalendarFixture", "no-access",
            "-uiTestMixedDay",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let itemKey = "minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210" // gitleaks:allow (fixture item ID, not a secret)
        let attention = app.buttons["activity-attention-\(itemKey)"]
        let manage = app.buttons["activity-options-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]

        XCTAssertTrue(scrollUntilHittable(attention, in: app))
        XCTAssertTrue(scrollUntilHittable(manage, in: app))
        [attention, manage].forEach {
            XCTAssertGreaterThanOrEqual($0.frame.height, 44)
            XCTAssertLessThan($0.frame.height, 160)
            XCTAssertGreaterThanOrEqual($0.frame.minX, app.frame.minX)
            XCTAssertLessThanOrEqual($0.frame.maxX, app.frame.maxX)
        }
    }

    @MainActor
    func testMoreOwnsSelectedItemIntakeInsteadOfATimelineOverlay() throws {
        let app = launchConnectedDay(reset: true)

        XCTAssertFalse(app.descendants(matching: .any)["selected-communication-explicit-entry"].exists)

        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()

        let selectedItem = app.buttons["add-selected-item-from-more"]
        XCTAssertTrue(
            selectedItem.waitForExistence(timeout: 5),
            "Selected-item intake belongs in More, alongside other secondary actions."
        )
        XCTAssertTrue(selectedItem.isHittable)
    }

    @MainActor
    func testSettingsKeepWorkingCalendarPrivacyAndDataControlsWithoutRoadmapRows() throws {
        let app = launchConnectedDay(reset: true)
        openSettings(in: app)

        XCTAssertTrue(scrollUntilExists(app.buttons["manage-calendars"], in: app))
        XCTAssertTrue(scrollUntilExists(app.descendants(matching: .any)["calendar-read-only-boundary"], in: app))
        XCTAssertTrue(scrollUntilExists(app.buttons["reset-minder-data"], in: app))

        [
            "Household sharing",
            "Private iCloud sync",
            "Leave-time Live Activity",
            "Trusted Day notices",
            "Travel provider actions",
            "Product and purchase",
        ].forEach { title in
            XCTAssertFalse(
                app.staticTexts[title].exists,
                "\(title) must stay out of Settings until it gives this person a working, immediate choice."
            )
        }
    }

    @MainActor
    func testCalendarSetupUsesPlainLanguageForCalendarRoles() throws {
        let app = launchConnectedDay(reset: true)

        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        let calendar = app.buttons["calendar-setup-link"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 5))
        calendar.tap()

        XCTAssertTrue(app.navigationBars["Calendar setup"].waitForExistence(timeout: 5))
        let primaryRole = app.buttons["calendar-role-ui-test-family-calendar-myDay"]
        let referenceRole = app.buttons["calendar-role-ui-test-family-calendar-reference"]
        XCTAssertTrue(scrollUntilHittable(primaryRole, in: app))
        XCTAssertTrue(scrollUntilHittable(referenceRole, in: app))
        XCTAssertEqual(primaryRole.label, "Shapes my day")
        XCTAssertEqual(referenceRole.label, "Show for reference")
        XCTAssertFalse(app.staticTexts["My day"].exists)
        XCTAssertFalse(app.staticTexts["Reference"].exists)
    }

    @MainActor
    func testAccessibilityTextUsesAlternativeDateNavigationInsteadOfFixedDayCards() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData",
            "-uiTestCalendarFixture", "connected-event",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)
        attachScreenshot(app, named: "today-accessibility-xxxl")

        let navigation = app.buttons["accessible-day-picker"]
        XCTAssertTrue(
            navigation.waitForExistence(timeout: 5),
            "Accessibility text needs a compact date-navigation control, not clipped fixed day cards."
        )
        XCTAssertTrue(scrollUntilHittable(app.buttons["previous-day"], in: app))
        XCTAssertTrue(scrollUntilHittable(app.buttons["next-day"], in: app))
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "day-")).count,
            0,
            "The fixed seven-day rail must not remain alongside the large-text navigation control."
        )
        let upNext = app.descendants(matching: .any)["up-next-card"]
        let routineControls = app.descendants(matching: .any)["today-routine-controls"]
        XCTAssertTrue(scrollUntilExists(upNext, in: app))
        XCTAssertTrue(app.descendants(matching: .any)["right-now-quiet"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["right-now-card"].exists)
        XCTAssertTrue(scrollUntilExists(routineControls, in: app))
        XCTAssertFalse(app.descendants(matching: .any)["today-schedule-controls"].exists)
        XCTAssertLessThan(upNext.frame.minY, routineControls.frame.minY)
        XCTAssertTrue(scrollUntilHittable(app.buttons["add-activity-header"], in: app))
        XCTAssertTrue(scrollUntilHittable(app.buttons["today-more-menu"], in: app))
    }

    /// A vertical flick that starts on the Up Next card scrolls the day; the card's
    /// sideways attention drawer does not take it. Until 2026-09-25 the drawer's drag
    /// gesture held fast flicks that started on the card, so at Accessibility XXXL,
    /// where the card covers the middle of the screen, the date controls below it could
    /// not be reached (`docs/evidence/today-swipe-card-scroll-2026-09-25.md`).
    @MainActor
    func testVerticalFlickThatStartsOnUpNextScrollsTheDay() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData",
            "-uiTestCalendarFixture", "connected-event",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let upNext = app.descendants(matching: .any)["up-next-card"]
        let title = upNext.staticTexts["Test calendar appointment"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.frame.contains(CGPoint(x: title.frame.midX, y: title.frame.midY)),
            "The flick starts on the card's title, which is on screen at launch."
        )

        let before = upNext.frame.minY
        let start = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(
            forDuration: 0,
            thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300)),
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        XCTAssertLessThan(
            upNext.frame.minY,
            before - 100,
            "A vertical flick that starts on Up Next scrolls the day instead of being held by the attention drawer."
        )
    }

    /// This is an automated rendering and accessibility-value check. It proves
    /// that local attention remains legible in words while the color treatment
    /// changes; it does not measure human comprehension or VoiceOver speech.
    @MainActor
    func testTodayAttentionStatesAreExplicitAcrossAppearanceFixtures() throws {
        for appearance in ["Light", "Dark"] {
            let priority = launchConnectedDay(reset: true, appearance: appearance)
            let priorityCard = priority.descendants(matching: .any)["up-next-card"]
            XCTAssertTrue(scrollUntilExists(priorityCard, in: priority))
            XCTAssertTrue((priorityCard.value as? String ?? "").contains("State: Priority"))
            attachScreenshot(priority, named: "today-priority-\(appearance.lowercased())")

            let informational = launchConnectedDay(reset: true, appearance: appearance)
            setAttention("informational", in: informational)
            XCTAssertTrue(scrollUntilExists(informational.staticTexts["Informational"], in: informational))
            XCTAssertTrue(scrollUntilExists(informational.staticTexts["Test calendar appointment"], in: informational))
            XCTAssertTrue(
                informational.staticTexts["Visible for awareness. These never change Right Now, Up Next, the widget, or Minder notices."].exists
            )
            attachScreenshot(informational, named: "today-informational-\(appearance.lowercased())")

            let hidden = launchConnectedDay(reset: true, appearance: appearance)
            setAttention("hiddenToday", in: hidden)
            let disclosure = hidden.buttons["hidden-today-disclosure"]
            XCTAssertTrue(scrollUntilHittable(disclosure, in: hidden))
            XCTAssertEqual(disclosure.value as? String, "Collapsed")
            disclosure.tap()
            XCTAssertEqual(disclosure.value as? String, "Expanded")
            XCTAssertTrue(scrollUntilExists(hidden.staticTexts["Test calendar appointment"], in: hidden))
            attachScreenshot(hidden, named: "today-hidden-expanded-\(appearance.lowercased())")
        }
    }

    /// System increased-contrast rendering is selected by the test process,
    /// not by a Minder setting. The explicit card value is the stable assertion
    /// because screenshot pixels alone cannot establish the state meaning.
    @MainActor
    func testTodayPriorityStateRemainsExplicitWithIncreasedContrast() throws {
        let app = launchConnectedDay(
            reset: true,
            appearance: "Dark"
        )
        let card = app.descendants(matching: .any)["up-next-card"]
        XCTAssertTrue(scrollUntilExists(card, in: app))
        XCTAssertTrue((card.value as? String ?? "").contains("State: Priority"))
        XCTAssertTrue((card.value as? String ?? "").contains("Identity:"))
        attachScreenshot(app, named: "today-priority-dark-increased-contrast")
    }

    @MainActor
    func testReviewUsesQuietOmittedFieldsDisclosureAndKeepsSaveEffectAdjacent() throws {
        let sparse = launchConnectedDay(reset: true)
        openNewActivityReview(in: sparse, title: "Sparse review fixture")
        let sparseDisclosure = sparse.buttons["activity-review-absent-optional-details"]
        XCTAssertTrue(scrollUntilHittable(sparseDisclosure, in: sparse))
        XCTAssertTrue(sparse.staticTexts["Choosing Save activity will save this activity in Minder. Calendar stays unchanged."].exists)
        XCTAssertEqual(sparseDisclosure.value as? String, "Collapsed")
        attachScreenshot(sparse, named: "review-sparse-collapsed")
        sparseDisclosure.tap()
        XCTAssertEqual(sparseDisclosure.value as? String, "Expanded")
        ["People", "Notes", "Things to bring", "Reminders", "Tasks"].forEach { label in
            XCTAssertTrue(scrollUntilExists(sparse.staticTexts["\(label) not added"], in: sparse))
        }
        attachScreenshot(sparse, named: "review-sparse-expanded")

        let full = launchConnectedDay(reset: true)
        openConnectedMinderDetails(in: full)
        fill(full.descendants(matching: .any)["minder-detail-field"], with: "Use north entrance", in: full)
        let optionalDetails = full.staticTexts["Add more details"]
        XCTAssertTrue(scrollUntilHittable(optionalDetails, in: full))
        optionalDetails.tap()
        fill(full.descendants(matching: .any)["minder-people-field"], with: "Alex", in: full)
        fill(full.descendants(matching: .any)["minder-notes-field"], with: "Bring form", in: full)
        fill(full.descendants(matching: .any)["minder-reminders-field"], with: "Leave at 3", in: full)
        fill(full.descendants(matching: .any)["minder-related-tasks-field"], with: "Check in", in: full)
        let review = full.buttons["review-minder-detail"]
        XCTAssertTrue(scrollUntilHittable(review, in: full))
        review.tap()
        XCTAssertTrue(full.navigationBars["Review details"].waitForExistence(timeout: 5))
        XCTAssertFalse(full.descendants(matching: .any)["minder-review-absent-optional-details"].exists)
        XCTAssertTrue(full.staticTexts["Save only the reviewed local details above. Calendar stays read-only."].exists)
        XCTAssertTrue(full.buttons["save-to-minder"].isHittable)
        attachScreenshot(full, named: "review-full")
    }

    @MainActor
    private func launchConnectedDay(
        reset: Bool,
        appearance: String? = nil,
        additionalArguments: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (reset ? ["-resetPilotData"] : []) + [
            "-uiTestCalendarFixture", "connected-event",
        ] + (appearance.map { ["-MinderUITestColorScheme", $0.lowercased()] } ?? []) + additionalArguments
        app.launch()
        if reset {
            dismissPilotDataResetNotice(in: app)
        }
        return app
    }

    @MainActor
    private func setAttention(_ attention: String, in app: XCUIApplication) {
        let details = app.otherElements["up-next-card"].buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-details-")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        let control = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Attention for Test calendar appointment")).firstMatch
        XCTAssertTrue(scrollUntilHittable(control, in: app))
        control.tap()
        let choice = app.descendants(matching: .any)["activity-attention-choice-\(attention)"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        let dismiss = app.buttons["Dismiss"]
        if dismiss.waitForExistence(timeout: 5) {
            dismiss.tap()
            XCTAssertTrue(dismiss.waitForNonExistence(timeout: 5))
        }
        // Details stays open after a local change (its Undo lives in the sheet); return to Today.
        if app.navigationBars["Activity details"].exists {
            app.buttons["Close"].tap()
            XCTAssertTrue(app.navigationBars["Activity details"].waitForNonExistence(timeout: 5))
        }
    }

    @MainActor
    private func openNewActivityReview(in app: XCUIApplication, title: String) {
        let add = app.buttons["add-activity-header"]
        XCTAssertTrue(scrollUntilHittable(add, in: app))
        add.tap()
        let titleField = app.textFields["activity-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText(title)
        let review = app.buttons["review-activity"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        review.tap()
        XCTAssertTrue(app.navigationBars["Review before saving"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func openConnectedMinderDetails(in app: XCUIApplication) {
        let details = app.otherElements["up-next-card"].buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-details-")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        let addDetails = app.buttons["Add Minder details"]
        XCTAssertTrue(scrollUntilHittable(addDetails, in: app))
        addDetails.tap()
        XCTAssertTrue(app.navigationBars["Add Minder details"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func fill(_ field: XCUIElement, with value: String, in app: XCUIApplication) {
        XCTAssertTrue(scrollUntilHittable(field, in: app))
        field.tap()
        field.typeText(value)
    }

    @MainActor
    private func attachScreenshot(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func openSettings(in app: XCUIApplication) {
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        let settings = app.buttons["open-minder-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Minder Settings"].waitForExistence(timeout: 5))
    }

    private func scrollUntilExists(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<10 {
            if element.exists { return true }
            app.swipeUp(velocity: .slow)
        }
        for _ in 0..<10 {
            if element.exists { return true }
            app.swipeDown(velocity: .slow)
        }
        return element.exists
    }

    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<10 {
            if element.isHittable && app.frame.intersects(element.frame) { return true }
            app.swipeUp(velocity: .slow)
        }
        for _ in 0..<10 {
            if element.isHittable && app.frame.intersects(element.frame) { return true }
            app.swipeDown(velocity: .slow)
        }
        return element.isHittable && app.frame.intersects(element.frame)
    }

    private func dismissPilotDataResetNotice(in app: XCUIApplication) {
        let resetNotice = app.alerts["Minder Settings"]
        guard resetNotice.waitForExistence(timeout: 5) else { return }
        resetNotice.buttons["Done"].tap()
        XCTAssertTrue(resetNotice.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["ui-test-fixtures-ready"].waitForExistence(timeout: 10))
    }
}
