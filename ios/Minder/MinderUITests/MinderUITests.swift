//
//  MinderUITests.swift
//  MinderUITests
//
//  Created by Nino Chavez on 8/21/26.
//

import XCTest

final class MinderUITests: XCTestCase {
    private enum TrustedDayContentSize: CaseIterable, Equatable {
        case standard
        case accessibilityXXXL

        var launchArguments: [String] {
            switch self {
            case .standard:
                [
                    "-UIPreferredContentSizeCategoryName",
                    "UICTContentSizeCategoryL"
                ]
            case .accessibilityXXXL:
                [
                    "-UIPreferredContentSizeCategoryName",
                    "UICTContentSizeCategoryAccessibilityXXXL"
                ]
            }
        }

        var testDescription: String {
            switch self {
            case .standard: "standard text"
            case .accessibilityXXXL: "Accessibility XXXL text"
            }
        }
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testTrustedDayProjectionUsesTheExistingTodayHierarchy() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestTrustedDayProjection"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let today = app.scrollViews["today-scroll-view"]
        XCTAssertTrue(today.waitForExistence(timeout: 5), "Trusted projection must use the existing single Today scroll hierarchy.")
        let groupedCommitment = app.staticTexts["Maya science fair"]
        XCTAssertTrue(scrollUntilExists(groupedCommitment, in: app))
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "Maya science fair")).count, 1, "The reviewed together relationship must render once.")
        // FP-19: a combined card exposes every source member in one action.
        let combined = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "today-duplicate-disclosure-calendar-ui-trusted-maya-"
        )).firstMatch
        XCTAssertTrue(scrollUntilHittable(combined, in: app), "The combined card must offer its sources in one action.")
        combined.tap()
        let members = app.descendants(matching: .any)["today-duplicate-disclosure"]
        XCTAssertTrue(members.waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Family calendar", in: app).exists)
        XCTAssertTrue(element(containing: "School calendar", in: app).exists)
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(members.waitForNonExistence(timeout: 5))
        XCTAssertFalse(importedProvenance(from: "Family calendar", in: app).exists, "Source provenance lives in Details, not on the card.")
        XCTAssertFalse(app.otherElements["right-now-card"].staticTexts["Bring poster board"].exists)
        XCTAssertFalse(app.otherElements["up-next-card"].staticTexts["Bring poster board"].exists)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["informational-heading"], in: app))
        XCTAssertTrue(app.staticTexts["Bring poster board"].exists)

        let filters = app.buttons["today-filters"]
        XCTAssertTrue(scrollUntilHittable(filters, in: app))
        filters.tap()
        openTodayFilterSubmenu("source", in: app)
        let family = app.buttons["today-source-family-calendar"]
        XCTAssertTrue(family.waitForExistence(timeout: 5))
        family.tap()
        XCTAssertTrue(scrollUntilExists(groupedCommitment, in: app), "The grouped commitment must remain visible when Family is selected.")

        XCTAssertTrue(scrollUntilHittable(filters, in: app))
        filters.tap()
        openTodayFilterSubmenu("source", in: app)
        let school = app.buttons["today-source-school-calendar"]
        XCTAssertTrue(school.waitForExistence(timeout: 5), "Both contributing source records must remain inspectable through Today.")
        school.tap()
        XCTAssertTrue(scrollUntilExists(groupedCommitment, in: app), "The grouped commitment must remain visible when School is selected.")
    }

    @MainActor
    func testTrustedDayCurrentScenarioShowsInspectableSourcesAtStandardText() throws {
        try assertTrustedDayCurrentScenarioShowsInspectableSources(contentSize: .standard)
    }

    @MainActor
    func testTrustedDayCurrentScenarioShowsInspectableSourcesAtAccessibilityXXXL() throws {
        try assertTrustedDayCurrentScenarioShowsInspectableSources(contentSize: .accessibilityXXXL)
    }

    @MainActor
    func testTrustedDayRefreshingScenarioStaysQuietOnTodayAtStandardText() throws {
        try assertTrustedDayRefreshingScenarioStaysQuietOnToday(contentSize: .standard)
    }

    @MainActor
    func testTrustedDayRefreshingScenarioStaysQuietOnTodayAtAccessibilityXXXL() throws {
        try assertTrustedDayRefreshingScenarioStaysQuietOnToday(contentSize: .accessibilityXXXL)
    }

    @MainActor
    func testTrustedDayRightNowCardKeepsReadableHeaderAtStandardText() throws {
        try assertTrustedDayRightNowCardKeepsReadableHeader(contentSize: .standard)
    }

    @MainActor
    func testTrustedDayRightNowCardKeepsReadableHeaderAtAccessibilityXXXL() throws {
        try assertTrustedDayRightNowCardKeepsReadableHeader(contentSize: .accessibilityXXXL)
    }

    @MainActor
    func testTrustedDayPrivacyLimitedScenarioNamesTheLimitAtStandardText() throws {
        try assertTrustedDayPrivacyLimitedScenarioNamesTheLimit(contentSize: .standard)
    }

    @MainActor
    func testTrustedDayPrivacyLimitedScenarioNamesTheLimitAtAccessibilityXXXL() throws {
        try assertTrustedDayPrivacyLimitedScenarioNamesTheLimit(contentSize: .accessibilityXXXL)
    }

    @MainActor
    func testTrustedDayCrossViewConflictReviewStaysPrivateAtStandardText() throws {
        try assertTrustedDayCrossViewConflictReview(contentSize: .standard)
    }

    @MainActor
    func testTrustedDayCrossViewConflictReviewStaysPrivateAtAccessibilityXXXL() throws {
        try assertTrustedDayCrossViewConflictReview(contentSize: .accessibilityXXXL)
    }

    @MainActor
    private func assertTrustedDayCurrentScenarioShowsInspectableSources(
        contentSize: TrustedDayContentSize
    ) throws {
        let app = launchTrustedDayScenario("currentAllSources", contentSize: contentSize)
        revealTrustedDayScopeBeforeQuerying(contentSize: contentSize, in: app)

        // Healthy sources keep Today quiet: no status surface. The sources
        // stay reachable from the More menu (ADR-0019 harvest, 2026-09-22).
        XCTAssertFalse(
            app.otherElements["trusted-day-trust-status-surface"].exists,
            "Healthy sources should not add a status surface to Today at \(contentSize.testDescription)."
        )
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app), "More menu is not reachable at \(contentSize.testDescription).")
        more.tap()
        let sources = app.buttons["open-trusted-day-sources"]
        XCTAssertTrue(sources.waitForExistence(timeout: 5), "Sources is missing from More at \(contentSize.testDescription).")
        sources.tap()
        XCTAssertTrue(app.otherElements["trusted-day-source-inspection"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Sources"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["trusted-day-source-list"].exists)
        XCTAssertTrue(scrollUntilTrustedDaySourceRow("trusted-day-source-ui-scenario-work", in: app), "Work source is not reachable at \(contentSize.testDescription).")
        XCTAssertTrue(scrollUntilTrustedDaySourceRow("trusted-day-source-ui-scenario-private", in: app), "Private source is not reachable at \(contentSize.testDescription).")
        app.terminate()
    }

    @MainActor
    private func assertTrustedDayRefreshingScenarioStaysQuietOnToday(
        contentSize: TrustedDayContentSize
    ) throws {
        let app = launchTrustedDayScenario("refreshingIncluded", contentSize: contentSize)
        revealTrustedDayScopeBeforeQuerying(contentSize: contentSize, in: app)

        // A refreshing source is normal, not broken: Today stays quiet
        // (Nino, 2026-09-22, PR #28). This test used to expect the status
        // surface and its Try again control; the 2026-08-31 attention gate
        // hid them and the test was never updated.
        XCTAssertFalse(
            app.otherElements["trusted-day-trust-status-surface"].exists,
            "A refreshing source should not add a status surface to Today at \(contentSize.testDescription)."
        )
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app), "More menu is not reachable at \(contentSize.testDescription).")
        more.tap()
        let sources = app.buttons["open-trusted-day-sources"]
        XCTAssertTrue(sources.waitForExistence(timeout: 5), "Sources is missing from More at \(contentSize.testDescription).")
        sources.tap()
        XCTAssertTrue(app.otherElements["trusted-day-source-inspection"].waitForExistence(timeout: 5))
        app.terminate()
    }

    @MainActor
    private func assertTrustedDayRightNowCardKeepsReadableHeader(
        contentSize: TrustedDayContentSize
    ) throws {
        // Idle Right Now only renders when nothing is coming; named trusted-status
        // scenarios seed upcoming commitments before reference now.
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData",
            "-uiTestCalendarFixture", "connected-empty",
        ] + contentSize.launchArguments
        app.launch()
        dismissPilotDataResetNotice(in: app)
        let card = app.otherElements["right-now-card"]
        let heading = app.descendants(matching: .any)["right-now-heading"]
        let clear = app.descendants(matching: .any)["right-now-clear"]

        XCTAssertTrue(scrollUntilExists(card, in: app), "Right Now card is missing at \(contentSize.testDescription).")
        XCTAssertTrue(scrollUntilHittable(heading, in: app), "Right Now heading is not reachable at \(contentSize.testDescription).")
        XCTAssertTrue(scrollUntilHittable(clear, in: app), "Right Now clear sentence is not reachable at \(contentSize.testDescription).")
        XCTAssertEqual(heading.label, "Right now")
        XCTAssertFalse(clear.label.isEmpty, "Right Now clear sentence has no accessible name at \(contentSize.testDescription).")
        XCTAssertFalse(clear.label.contains("Until "))
        XCTAssertFalse(app.descendants(matching: .any)["right-now-status"].exists)
        XCTAssertGreaterThan(heading.frame.width, heading.frame.height, "Right Now heading fragmented at \(contentSize.testDescription).")
        XCTAssertGreaterThan(clear.frame.width, clear.frame.height, "Right Now clear sentence fragmented at \(contentSize.testDescription).")
        if contentSize == .accessibilityXXXL {
            XCTAssertLessThanOrEqual(
                heading.frame.maxY,
                clear.frame.minY,
                "Right Now clear sentence must follow its heading at Accessibility XXXL."
            )
        }
        app.terminate()
    }

    @MainActor
    private func assertTrustedDayPrivacyLimitedScenarioNamesTheLimit(
        contentSize: TrustedDayContentSize
    ) throws {
        let app = launchTrustedDayScenario("excludedPrivateSourceLimited", contentSize: contentSize)
        revealTrustedDayScopeBeforeQuerying(contentSize: contentSize, in: app)

        let status = app.buttons["trusted-day-source-status"]
        XCTAssertTrue(scrollUntilHittable(status, in: app), "Privacy status is not reachable at \(contentSize.testDescription).")
        XCTAssertEqual(status.label, "Conflict check limited — another configured source")
        XCTAssertFalse(status.label.contains("Private family calendar"))
        XCTAssertTrue(app.otherElements["trusted-day-scope-row"].exists)
        app.terminate()
    }

    @MainActor
    private func assertTrustedDayCrossViewConflictReview(
        contentSize: TrustedDayContentSize
    ) throws {
        let app = launchTrustedDayScenario("crossViewExactConflict", contentSize: contentSize)
        revealTrustedDayScopeBeforeQuerying(contentSize: contentSize, in: app)
        let compare = app.buttons["Compare records"]

        XCTAssertTrue(scrollUntilHittable(compare, in: app), "Conflict review is not reachable at \(contentSize.testDescription).")
        XCTAssertTrue(app.staticTexts["Possible conflict outside this Day view"].exists)
        XCTAssertTrue(app.staticTexts["Another configured source may overlap this time."].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "trusted-day-compare-conflict-10000000-0000-0000-0000-000000000041").count, 1)
        ["Private family calendar", "Private person", "Private address"].forEach { privateText in
            XCTAssertFalse(app.staticTexts[privateText].exists, "Compact conflict disclosure leaked \(privateText) at \(contentSize.testDescription).")
        }

        let conflictCard = XCTAttachment(screenshot: app.screenshot())
        conflictCard.name = "Cross-view conflict remains private at \(contentSize.testDescription)"
        conflictCard.lifetime = .keepAlways
        add(conflictCard)

        compare.tap()
        XCTAssertTrue(app.scrollViews["trusted-day-conflict-review"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Review conflict"].exists)
        XCTAssertTrue(app.staticTexts["This review is tied to the visible commitment you opened. The other source stays private."].exists)
        ["Private family calendar", "Private person", "Private address"].forEach { privateText in
            XCTAssertFalse(app.staticTexts[privateText].exists, "Conflict review leaked \(privateText) at \(contentSize.testDescription).")
        }

        let openAllSources = app.buttons["trusted-day-conflict-review-open-all-sources"]
        let keepSeparate = app.buttons["trusted-day-conflict-review-keep-separate"]
        let close = app.buttons["trusted-day-conflict-review-close"]
        [openAllSources, keepSeparate, close].forEach { control in
            XCTAssertTrue(scrollUntilHittable(control, in: app), "Conflict review control \(control.identifier) is not reachable at \(contentSize.testDescription).")
            XCTAssertGreaterThanOrEqual(control.frame.width, 44)
            XCTAssertGreaterThanOrEqual(control.frame.height, 44)
        }

        let reviewSurface = XCTAttachment(screenshot: app.screenshot())
        reviewSurface.name = "Cross-view conflict review before action at \(contentSize.testDescription)"
        reviewSurface.lifetime = .keepAlways
        add(reviewSurface)

        keepSeparate.tap()
        let confirmation = app.alerts["Kept separate"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No relationship was saved. Calendar was not changed."].exists)

        let reviewCard = XCTAttachment(screenshot: app.screenshot())
        reviewCard.name = "Cross-view conflict review stays private at \(contentSize.testDescription)"
        reviewCard.lifetime = .keepAlways
        add(reviewCard)
        app.terminate()
    }

    private func revealTrustedDayScopeBeforeQuerying(
        contentSize: TrustedDayContentSize,
        in app: XCUIApplication
    ) {
        guard contentSize == .accessibilityXXXL else { return }

        // At true Accessibility XXXL, the Today title and primary controls fill
        // the first viewport. Move the trust surface on-screen before asking
        // XCTest for a global button snapshot; querying that off-screen subtree
        // can exhaust the runner's snapshot timeout before a swipe occurs.
        app.swipeUp(velocity: .slow)
        app.swipeUp(velocity: .slow)
    }

    @MainActor
    func testTrustedDayFlagsOffKeepsTrustSurfaceAbsent() throws {
        for contentSize in TrustedDayContentSize.allCases {
            let app = XCUIApplication()
            app.launchArguments = ["-resetPilotData", "-uiTestPilotDay"] + contentSize.launchArguments
            app.launch()
            dismissPilotDataResetNotice(in: app)

            XCTAssertTrue(app.scrollViews["today-scroll-view"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.otherElements["trusted-day-trust-status-surface"].exists)
            XCTAssertFalse(app.buttons["trusted-day-view-picker"].exists)
            app.terminate()
        }
    }

    /// Release ships the `calendarTrustMount` flags and, since ADR-0020, the
    /// freshness policy needs no acceptance. A fresh install with a connected
    /// calendar must therefore reach the trusted projection through the real
    /// mount path, whose only steady-state affordance on Today is Sources in
    /// the More menu (PR #28). The seeded scenarios above bypass that path.
    @MainActor
    func testFreshInstallWithConnectedCalendarReachesSourcesFromMore() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData",
            "-uiTestCalendarFixture", "connected-event",
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertTrue(app.scrollViews["today-scroll-view"].waitForExistence(timeout: 5))
        XCTAssertFalse(
            app.otherElements["trusted-day-trust-status-surface"].exists,
            "A healthy connected calendar keeps Today quiet."
        )
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app), "More menu is not reachable.")
        more.tap()
        let sources = app.buttons["open-trusted-day-sources"]
        XCTAssertTrue(
            sources.waitForExistence(timeout: 5),
            "A fresh install with a refreshed connected calendar must reach Sources from More."
        )
        sources.tap()
        XCTAssertTrue(app.otherElements["trusted-day-source-inspection"].waitForExistence(timeout: 5))
        // Semantics only: the sheet's copy has had no content read (DIRECTION.md).
        XCTAssertTrue(app.descendants(matching: .any)["trusted-day-source-list"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            scrollUntilTrustedDaySourceRow("trusted-day-source-eventkit-calendar:ui-test-family-calendar", in: app),
            "The connected calendar must be listed as a source."
        )
    }

    @MainActor
    func testWidgetDeepLinkOpensTheExactActivityDetails() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true) + ["-uiTestWidgetDeepLink"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        // The reset acknowledgement owns the first presentation transaction.
        // Relaunch so the deep-link route is the only startup presentation.
        app.terminate()
        app.launchArguments = pilotDayArguments() + ["-uiTestWidgetDeepLink"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Imported calendar · read-only"].exists)
        XCTAssertTrue(app.staticTexts["Gymnastics"].exists)
        XCTAssertTrue(app.buttons["Close"].isHittable)
    }

    @MainActor
    func testCoalescedTripKeepsCalendarTravelGuidanceVisibleInUpNext() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true) + ["-uiTestTravelGuidanceDuplicate"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let upNext = app.otherElements["up-next-card"]
        XCTAssertTrue(upNext.waitForExistence(timeout: 5))
        XCTAssertTrue(upNext.staticTexts["ORD to EWR"].exists)
        let travel = upNext.descendants(matching: .any)["up-next-travel-guidance"]
        XCTAssertTrue(travel.waitForExistence(timeout: 5), "Travel guidance must be exposed with the Up Next activity.")
        XCTAssertTrue(app.frame.intersects(travel.frame), "Travel guidance must remain visible before a person opens Details.")
        let details = upNext.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@", "activity-details-", "trip-details-")
        ).firstMatch
        XCTAssertTrue(scrollUntilExists(details, in: app))
        XCTAssertLessThan(
            travel.frame.minY,
            details.frame.minY,
            "Travel guidance must come before Details in the visible Up Next sequence."
        )
        // The source line moved off the card into Details (faf1f08b). The provider must
        // not repeat on the card, and must still be visible once in Trip details.
        XCTAssertEqual(
            upNext.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "United")).count,
            0,
            "Provider copy belongs in Trip details, not on the card."
        )
        let tripDetails = upNext.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "trip-details-")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(tripDetails, in: app))
        tripDetails.tap()
        let provider = app.descendants(matching: .any)["trip-detail-provider"]
        XCTAssertTrue(provider.waitForExistence(timeout: 5), "Trip details must name the reviewed provider.")
        XCTAssertTrue((provider.label + " " + ((provider.value as? String) ?? "")).contains("United"))
        XCTAssertEqual(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "United")).count,
            1,
            "The provider is named once in Trip details."
        )
        app.buttons["Close"].tap()

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Travel guidance before Trip controls in Up Next"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testActiveTodayFiltersExplainUntimedScope() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        // The scope note's wording has not passed a content read (DIRECTION.md), so this
        // asserts what the note claims instead of its copy: untimed work stays visible.
        let unscheduledTitle = "Library return"
        let addActivity = app.buttons["add-activity-header"]
        XCTAssertTrue(scrollUntilHittable(addActivity, in: app))
        addActivity.tap()
        let activityTitle = app.textFields["activity-title"]
        XCTAssertTrue(activityTitle.waitForExistence(timeout: 5))
        replaceText(in: activityTitle, with: unscheduledTitle)
        selectScheduleKind("Unscheduled", in: app)
        XCTAssertTrue(scrollUntilHittable(app.buttons["review-activity"], in: app))
        app.buttons["review-activity"].tap()
        XCTAssertTrue(scrollUntilHittable(app.buttons["save-activity"], in: app))
        app.buttons["save-activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Done"].tap()

        let taskTitle = "Return library books"
        let addTask = app.buttons["add-task-header"]
        XCTAssertTrue(scrollUntilHittable(addTask, in: app))
        addTask.tap()
        let taskField = app.textFields["activity-title"]
        XCTAssertTrue(taskField.waitForExistence(timeout: 5))
        replaceText(in: taskField, with: taskTitle)
        XCTAssertTrue(scrollUntilHittable(app.buttons["review-activity"], in: app))
        app.buttons["review-activity"].tap()
        XCTAssertTrue(scrollUntilHittable(app.buttons["save-activity"], in: app))
        app.buttons["save-activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Done"].tap()

        let scope = app.staticTexts["today-filter-scope"]
        XCTAssertFalse(scope.exists)

        let filters = app.buttons["today-filters"]
        XCTAssertTrue(scrollUntilHittable(filters, in: app))
        filters.tap()
        openTodayFilterSubmenu("person", in: app)
        let maya = app.buttons["today-person-maya"]
        XCTAssertTrue(maya.waitForExistence(timeout: 5))
        maya.tap()

        XCTAssertTrue(scope.waitForExistence(timeout: 5))
        XCTAssertFalse(scope.label.isEmpty, "An active filter explains its scope.")
        XCTAssertTrue(
            scrollUntilExists(element(containing: unscheduledTitle, in: app), in: app),
            "A person filter must not hide an unscheduled activity."
        )
        XCTAssertTrue(
            scrollUntilExists(element(containing: taskTitle, in: app), in: app),
            "A person filter must not hide a Task."
        )

        XCTAssertTrue(scrollUntilHittable(filters, in: app))
        filters.tap()
        openTodayFilterSubmenu("person", in: app)
        let allPeople = app.buttons["All people"]
        XCTAssertTrue(allPeople.waitForExistence(timeout: 5))
        allPeople.tap()
        XCTAssertTrue(scope.waitForNonExistence(timeout: 5), "The scope note leaves with the last filter.")
    }

    @MainActor
    func testImportedAndMinderOwnedActivitiesDefaultToPriority() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        // Up Next carries no attention control; its attention lives in Details.
        XCTAssertFalse(importedAttentionControl(for: "maya-gymnastics", in: app).exists)
        XCTAssertTrue(app.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)
        openUpNextDetails(in: app)
        let gymnasticsAttention = importedDetailAttentionControl(for: "maya-gymnastics", in: app)
        XCTAssertTrue(scrollUntilHittable(gymnasticsAttention, in: app))
        XCTAssertEqual(gymnasticsAttention.label, "Attention for Gymnastics: Priority")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForNonExistence(timeout: 5))

        // Right Now carries its attention control on the card itself.
        let focusAttention = attentionControl(for: "minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210", in: app)
        XCTAssertTrue(scrollUntilHittable(focusAttention, in: app))
        XCTAssertEqual(focusAttention.label, "Attention for Personal focus time: Priority")
        XCTAssertTrue(app.otherElements["right-now-card"].staticTexts["Personal focus time"].exists)

        let focusDetails = app.buttons["activity-details-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        XCTAssertTrue(returnToTop(in: app, until: focusDetails))
        focusDetails.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        let detailAttention = app.descendants(matching: .any)["activity-detail-attention-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        XCTAssertTrue(scrollUntilHittable(detailAttention, in: app))
        XCTAssertEqual(detailAttention.label, "Attention for Personal focus time: Priority")
        app.buttons["Close"].tap()
    }

    @MainActor
    func testInformationalActivityUsesItsOwnListAndUndoRestoresPriority() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        changeAttention(
            ofImportedEvent: "maya-gymnastics",
            to: "Informational",
            in: app
        )

        XCTAssertFalse(app.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)
        XCTAssertFalse(app.otherElements["right-now-card"].staticTexts["Gymnastics"].exists)

        undoLocalChange(in: app)
        XCTAssertTrue(scrollUntilExists(app.otherElements["up-next-card"], in: app))
        XCTAssertTrue(app.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)

        // The Undo banner stays available without blocking the Today surface.
        // Keep this change, then prove the named list is reachable.
        changeAttention(
            ofImportedEvent: "maya-gymnastics",
            to: "Informational",
            in: app
        )
        dismissLocalUndo(in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["informational-heading"], in: app))
        XCTAssertTrue(scrollUntilExists(importedTimelineItem(for: "maya-gymnastics", in: app), in: app))
        XCTAssertFalse(app.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)
        XCTAssertTrue(app.staticTexts["informational-heading"].exists)
    }

    @MainActor
    func testHiddenTodayActivityStaysVisibleAndCanBeRestored() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        // Attention sits on the Right Now card itself; nothing needs expanding first.
        changeAttention(
            of: "minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210",
            to: "Hidden today",
            in: app
        )
        dismissLocalUndo(in: app)

        let hiddenToday = app.buttons["hidden-today-disclosure"]
        XCTAssertTrue(scrollUntilHittable(hiddenToday, in: app))
        XCTAssertTrue(hiddenToday.label.contains("1"), "Hidden today must begin collapsed with its item count.")
        let hiddenFocus = app.otherElements["hidden-timeline-item-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        XCTAssertFalse(hiddenFocus.exists, "A hidden row must not remain expanded by default.")
        XCTAssertFalse(app.otherElements["right-now-card"].staticTexts["Personal focus time"].exists)

        hiddenToday.tap()
        XCTAssertTrue(hiddenFocus.waitForExistence(timeout: 5))
        XCTAssertTrue(hiddenFocus.staticTexts["Personal focus time"].exists)
        XCTAssertTrue(hiddenFocus.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "PM")).firstMatch.exists)
        XCTAssertFalse(hiddenFocus.buttons["Mark done"].exists)
        XCTAssertFalse(hiddenFocus.descendants(matching: .any)["activity-attention-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"].exists)

        let restore = app.buttons["restore-hidden-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        XCTAssertTrue(scrollUntilHittable(restore, in: app))
        restore.tap()
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)
        XCTAssertTrue(app.otherElements["right-now-card"].staticTexts["Personal focus time"].waitForExistence(timeout: 5))

        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = pilotDayArguments(mixed: true)
        relaunched.launch()
        XCTAssertTrue(relaunched.otherElements["right-now-card"].staticTexts["Personal focus time"].waitForExistence(timeout: 5))

        let screenshot = XCTAttachment(screenshot: relaunched.screenshot())
        screenshot.name = "Hidden Today collapsed then restored"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testTodayPrimaryActionsHaveOneOwnerAndMoreContainsSecondaryDestinations() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let addActivity = app.buttons["add-activity-header"]
        let addTask = app.buttons["add-task-header"]
        XCTAssertTrue(scrollUntilHittable(addActivity, in: app))
        XCTAssertTrue(addTask.exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier == %@", "add-activity-header")).count, 1)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier == %@", "add-task-header")).count, 1)
        XCTAssertTrue(app.frame.intersects(addActivity.frame))
        XCTAssertTrue(app.frame.intersects(addTask.frame))

        let filters = app.buttons["today-filters"]
        XCTAssertTrue(scrollUntilHittable(filters, in: app))
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        XCTAssertTrue(more.isHittable)
        XCTAssertEqual(addActivity.frame.width, addTask.frame.width, accuracy: 2)
        XCTAssertLessThan(
            more.frame.width,
            addTask.frame.width,
            "More should remain a compact overflow control instead of squeezing both creation actions."
        )
        XCTAssertLessThanOrEqual(addActivity.frame.maxX, addTask.frame.minX)
        XCTAssertLessThanOrEqual(addTask.frame.maxX, more.frame.minX)
        more.tap()
        XCTAssertTrue(app.buttons["open-routines"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["calendar-setup-link"].exists)
        XCTAssertTrue(app.buttons["review-sweep-quick-link"].exists)
        XCTAssertTrue(app.buttons["open-minder-settings"].exists)
        XCTAssertTrue(filters.exists, "Filters must remain its own Today control, outside More.")

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Today primary actions and More menu"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testImportedCalendarDetailUsesMinderDetailsReviewWithoutGlobalShortcut() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertFalse(app.buttons["Add to Minder"].exists, "Today must not expose a global Add to Minder shortcut.")
        XCTAssertFalse(app.staticTexts["Add to Minder"].exists, "Today copy must name the exact imported-detail action.")
        let details = revealedMinderDetailsButton(for: "maya-gymnastics", in: app)
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        XCTAssertEqual(details.label, "Add Minder details")
        details.tap()

        XCTAssertTrue(app.navigationBars["Add Minder details"].waitForExistence(timeout: 5))
        let field = app.textFields["minder-detail-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Use the east entrance")
        let review = app.buttons["review-minder-detail"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        XCTAssertEqual(review.label, "Review details")
        review.tap()
        XCTAssertTrue(app.navigationBars["Review details"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your family calendar stays unchanged."].exists)
        let save = app.buttons["save-to-minder"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        XCTAssertEqual(save.label, "Save details")
    }

    @MainActor
    func testClearRightNowNamesTheClearWindowWithoutRepeatingUpNext() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertFalse(app.descendants(matching: .any)["right-now-status"].exists)
        let quietNow = app.descendants(matching: .any)["right-now-quiet"]
        let upNext = app.otherElements["up-next-card"]
        let routineControls = app.otherElements["today-routine-controls"]
        XCTAssertTrue(quietNow.waitForExistence(timeout: 5))
        XCTAssertTrue(upNext.waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["right-now-card"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["right-now-clear"].exists)
        XCTAssertTrue(scrollUntilExists(routineControls, in: app))
        XCTAssertLessThan(
            quietNow.frame.maxY,
            upNext.frame.minY,
            "Quiet now sits above Up Next and does not use the raised Right Now card."
        )
        XCTAssertLessThan(
            upNext.frame.maxY,
            routineControls.frame.minY,
            "Add and the week rail wait until after Up Next when something is coming."
        )
        XCTAssertEqual(
            app.staticTexts.matching(NSPredicate(format: "label == %@", "Gymnastics")).count,
            1,
            "The next activity title belongs in Up Next once, not again in Right Now."
        )
    }

    @MainActor
    func testStaleImportedDetailRequiresReviewInsteadOfAttachingAProbableMatch() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData", "-uiTestCalendarFixture", "stale-detail-review",
            "-uiTestStaleDetailReviewFixture"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let hiddenToday = app.buttons["hidden-today-disclosure"]
        XCTAssertTrue(scrollUntilHittable(hiddenToday, in: app))
        hiddenToday.tap()
        let hiddenItem = hiddenImportedTimelineItem(
            for: "ui-test-daily-scrum-current",
            in: app
        )
        XCTAssertTrue(hiddenItem.waitForExistence(timeout: 5))
        XCTAssertTrue(hiddenItem.staticTexts["Saved details need review"].exists)
        XCTAssertFalse(
            app.staticTexts["needs-review-section"].exists,
            "A strong possible match belongs with the current item, not in a duplicate standalone section."
        )

        let review = minderButton(prefix: "review-possible-match-ui-test-daily-scrum-old-", in: app)
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        review.tap()
        XCTAssertTrue(app.navigationBars["Review saved detail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Saved details need review"].exists)
        XCTAssertTrue(app.staticTexts["Possible calendar match"].exists)
        XCTAssertTrue(app.staticTexts["Team Daily Standup"].exists)
        let packingFact = app.descendants(matching: .any)["unmatched-detail-packing-items"]
        XCTAssertTrue(packingFact.exists)
        XCTAssertTrue(packingFact.label.contains("Daily agenda"))
        let packedFact = app.descendants(matching: .any)["unmatched-detail-packed-items"]
        XCTAssertTrue(packedFact.exists)
        XCTAssertTrue(packedFact.label.contains("Daily agenda"))
        let completionFact = app.descendants(matching: .any)["unmatched-detail-completion"]
        XCTAssertTrue(completionFact.exists)
        XCTAssertTrue(completionFact.label.contains("Complete in Minder"))
        let attentionFact = app.descendants(matching: .any)["unmatched-detail-attention"]
        XCTAssertTrue(attentionFact.exists)
        XCTAssertTrue(attentionFact.label.contains("Hidden today"))
        let attach = minderButton(prefix: "attach-unmatched-ui-test-daily-scrum-old-", in: app)
        XCTAssertTrue(attach.isHittable, "The possible match must still require an explicit attach action.")

        attach.tap()
        XCTAssertTrue(app.navigationBars["Review saved detail"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(review.exists)
        XCTAssertTrue(hiddenItem.waitForExistence(timeout: 5), "Attaching details must preserve the item’s Hidden today state.")

        let notice = app.otherElements["unmatched-change-notice"]
        XCTAssertTrue(returnToTop(in: app, until: notice))
        XCTAssertTrue(notice.staticTexts["Saved details attached in Minder. Family calendar unchanged."].exists)
        notice.buttons["Undo"].tap()
        XCTAssertTrue(scrollUntilHittable(hiddenToday, in: app))
        if !hiddenItem.exists { hiddenToday.tap() }
        XCTAssertTrue(minderButton(prefix: "review-possible-match-ui-test-daily-scrum-old-", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testTodayRemainsLightAndHittableWhenTheDeviceLaunchesInDarkAppearance() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true) + ["-AppleInterfaceStyle", "Dark"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertTrue(app.otherElements["today-light-surface"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["right-now-card"].isHittable)
        XCTAssertTrue(scrollUntilHittable(app.buttons["today-filters"], in: app))
        XCTAssertTrue(scrollUntilHittable(app.buttons["today-more-menu"], in: app))

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Today light surface under device Dark Mode"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testTodayPrimaryControlsRemainHittableWithinCurrentDeviceSafeAreas() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let controls = [
            app.buttons["today-filters"],
            app.buttons["add-activity-header"],
            app.buttons["add-task-header"],
            app.buttons["today-more-menu"],
        ]
        for control in controls {
            XCTAssertTrue(scrollUntilHittable(control, in: app), "\(control.identifier) must remain usable inside the current device safe area.")
        }

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Today controls inside current device safe areas"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testTodayHeaderStacksBeforeStandardDynamicTypeControlsCollide() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true) + [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryXXXL",
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let addActivity = app.buttons["add-activity-header"]
        let addTask = app.buttons["add-task-header"]
        let more = app.buttons["today-more-menu"]
        for control in [addActivity, addTask, more] {
            XCTAssertTrue(scrollUntilHittable(control, in: app))
            XCTAssertTrue(app.frame.contains(control.frame))
        }

        XCTAssertLessThanOrEqual(addActivity.frame.maxY, addTask.frame.minY)
        XCTAssertLessThanOrEqual(addTask.frame.maxY, more.frame.minY)
    }

    @MainActor
    func testExplicitInformationalAttentionPersistsAcrossRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        changeAttention(
            ofImportedEvent: "maya-gymnastics",
            to: "Informational",
            in: app
        )
        dismissLocalUndo(in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["informational-heading"], in: app))

        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = pilotDayArguments(mixed: true)
        relaunched.launch()

        XCTAssertTrue(scrollUntilExists(relaunched.staticTexts["informational-heading"], in: relaunched))
        XCTAssertTrue(scrollUntilExists(importedTimelineItem(for: "maya-gymnastics", in: relaunched), in: relaunched))
        XCTAssertFalse(relaunched.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)
    }

    @MainActor
    func testQuickSourceFilterAndSwipeHideAreDiscoverableAndReversible() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let filters = app.buttons["today-filters"]
        XCTAssertTrue(scrollUntilHittable(filters, in: app))
        XCTAssertFalse(app.buttons["today-person-maya"].exists, "Person choices belong inside Filters, not in the primary Today surface")
        filters.tap()
        openTodayFilterSubmenu("person", in: app)
        let maya = app.buttons["today-person-maya"]
        XCTAssertTrue(maya.waitForExistence(timeout: 5))
        maya.tap()
        XCTAssertTrue(app.buttons["today-filters"].label.contains("Maya"))
        app.buttons["today-filters"].tap()
        app.buttons["clear-today-filters"].tap()

        filters.tap()
        openTodayFilterSubmenu("source", in: app)
        let minderSource = app.buttons["today-source-minder"]
        XCTAssertTrue(minderSource.waitForExistence(timeout: 5))
        minderSource.tap()
        XCTAssertTrue(app.buttons["today-filters"].label.contains("Minder"))
        XCTAssertTrue(app.otherElements["right-now-card"].staticTexts["Personal focus time"].exists)
        XCTAssertFalse(app.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)
        app.buttons["today-filters"].tap()
        app.buttons["clear-today-filters"].tap()

        let soccer = importedTimelineItem(for: "leo-soccer", in: app)
        XCTAssertTrue(scrollUntilHittable(soccer, in: app))
        soccer.swipeLeft()
        let hide = swipeAttentionButton("hiddenToday", for: "leo-soccer", in: app)
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        XCTAssertTrue(hide.isHittable)
        XCTAssertTrue(hide.frame.intersects(soccer.frame), "The revealed Hide button must occupy the Soccer card's visible action region")
        hide.tap()
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)

        let hiddenToday = app.buttons["hidden-today-disclosure"]
        XCTAssertTrue(scrollUntilHittable(hiddenToday, in: app))
        hiddenToday.tap()
        let hiddenSoccer = hiddenImportedTimelineItem(for: "leo-soccer", in: app)
        XCTAssertTrue(hiddenSoccer.waitForExistence(timeout: 5))
        XCTAssertFalse(hiddenSoccer.buttons["Mark done"].exists)
        let restore = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "restore-hidden-calendar-leo-soccer-")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(restore, in: app))
        restore.tap()
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)
        XCTAssertFalse(app.buttons["hidden-today-disclosure"].exists)

        // The restored exact occurrence remains Priority after relaunch.
        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = pilotDayArguments(mixed: true)
        relaunched.launch()
        let restoredSoccerAttention = importedAttentionControl(for: "leo-soccer", in: relaunched)
        XCTAssertTrue(scrollUntilHittable(restoredSoccerAttention, in: relaunched))
        XCTAssertEqual(restoredSoccerAttention.label, "Attention for Soccer practice: Priority")
    }

    /// A fast vertical flick that starts on the Up Next card scrolls the day at the default
    /// text size. Until 2026-09-25 the attention drawer's drag gesture held it, up or down.
    /// The Later rows share the drawer; a flick that starts on one was held only at some
    /// distances, so this guard uses Up Next (`docs/evidence/today-swipe-card-scroll-2026-09-25.md`).
    @MainActor
    func testVerticalFlickThatStartsOnUpNextScrollsTheDayAtDefaultTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let upNext = app.otherElements["up-next-card"]
        XCTAssertTrue(upNext.waitForExistence(timeout: 5))
        XCTAssertTrue(upNext.isHittable, "Up Next is on screen at launch.")

        let before = upNext.frame.minY
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: upNext.frame.midX, dy: upNext.frame.minY + 30))
        start.press(
            forDuration: 0,
            thenDragTo: start.withOffset(CGVector(dx: 0, dy: -200)),
            withVelocity: .fast,
            thenHoldForDuration: 0
        )
        XCTAssertLessThan(
            upNext.frame.minY,
            before - 100,
            "A vertical flick that starts on Up Next scrolls the day instead of being held by the attention drawer."
        )
    }

    @MainActor
    func testUpNextAttentionChangesBySwipeWithoutACardButton() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let upNext = app.otherElements["up-next-card"]
        XCTAssertTrue(scrollUntilHittable(upNext, in: app))
        XCTAssertTrue(upNext.staticTexts["Gymnastics"].exists)
        XCTAssertFalse(
            importedAttentionControl(for: "maya-gymnastics", in: app).exists,
            "Up Next keeps no visible attention button; swipe and VoiceOver carry it."
        )

        upNext.swipeLeft()
        let info = swipeAttentionButton("informational", for: "maya-gymnastics", in: app)
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        XCTAssertTrue(info.isHittable)
        XCTAssertTrue(info.frame.intersects(upNext.frame), "The revealed action must sit on the Up Next card")
        info.tap()
        expectLocalUndo(in: app)
        XCTAssertFalse(app.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)

        undoLocalChange(in: app)
        XCTAssertTrue(scrollUntilExists(app.otherElements["up-next-card"], in: app))
        XCTAssertTrue(app.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)
    }

    @MainActor
    func testReviewSweepAppliesOncePersistsAndCanUndoLocalCategories() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestPilotDay"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(returnToTop(in: app, until: more))
        more.tap()
        let review = app.buttons["review-sweep-quick-link"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        review.tap()
        XCTAssertTrue(app.navigationBars["Review categories"].waitForExistence(timeout: 5))

        let work = app.buttons["Work"].firstMatch
        XCTAssertTrue(scrollUntilHittable(work, in: app))
        work.tap()
        XCTAssertFalse(app.buttons["Skip"].exists)
        XCTAssertFalse(app.navigationBars["Pending batch"].exists)
        XCTAssertTrue(app.buttons["review-sweep-apply"].waitForExistence(timeout: 5))
        app.buttons["review-sweep-apply"].tap()
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)

        let filters = app.buttons["today-filters"]
        XCTAssertTrue(scrollUntilHittable(filters, in: app))
        filters.tap()
        openTodayFilterSubmenu("category", in: app)
        XCTAssertTrue(app.buttons["today-category-work"].waitForExistence(timeout: 5))
        app.buttons["today-category-work"].tap()

        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = ["-uiTestPilotDay"]
        relaunched.launch()
        XCTAssertTrue(scrollUntilHittable(relaunched.buttons["today-filters"], in: relaunched))

        // Apply a second reviewed batch, then use its batch-level Undo. Categories
        // are local presentation metadata; this must not touch the source event.
        let relaunchedMore = relaunched.buttons["today-more-menu"]
        XCTAssertTrue(returnToTop(in: relaunched, until: relaunchedMore))
        relaunchedMore.tap()
        let secondReview = relaunched.buttons["review-sweep-quick-link"]
        XCTAssertTrue(scrollUntilHittable(secondReview, in: relaunched))
        secondReview.tap()
        let personal = relaunched.buttons["Personal"].firstMatch
        XCTAssertTrue(scrollUntilHittable(personal, in: relaunched))
        personal.tap()
        relaunched.buttons["review-sweep-apply"].tap()
        expectLocalUndo(in: relaunched)
        undoLocalChange(in: relaunched)
        relaunched.buttons["today-filters"].tap()
        openTodayFilterSubmenu("category", in: relaunched)
        XCTAssertFalse(relaunched.buttons["today-category-personal"].exists)
    }

    @MainActor
    func testSyntheticAssistantReviewRequiresPreflightAndKeepsSaveExplicit() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData", "-uiTestPilotDay", "-uiTestCalendarFixture", "no-access",
            "-uiTestAssistantProposalFixture"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let openFixture = app.buttons["open-assistant-proposal-fixture"]
        XCTAssertTrue(scrollUntilHittable(openFixture, in: app))
        openFixture.tap()

        XCTAssertTrue(app.navigationBars["Review suggestion"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Review the suggested values")).firstMatch.exists)
        XCTAssertFalse(app.buttons["assistant-proposal-save"].exists)

        let continueReview = app.buttons["assistant-proposal-continue"]
        XCTAssertTrue(scrollUntilHittable(continueReview, in: app))
        continueReview.tap()
        XCTAssertTrue(app.navigationBars["Review suggestion"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["assistant-proposal-field-title"].exists)
        XCTAssertTrue(app.textFields["assistant-proposal-field-location"].exists)
        let save = app.buttons["assistant-proposal-save"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))

        app.buttons["assistant-proposal-cancel"].tap()
        XCTAssertFalse(app.navigationBars["Review suggestion"].waitForExistence(timeout: 1))

        XCTAssertTrue(returnToTop(in: app, until: openFixture))
        openFixture.tap()
        XCTAssertTrue(app.navigationBars["Review suggestion"].waitForExistence(timeout: 5))
        let details = app.buttons["Details"]
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        details.tap()
        let removeLocation = app.buttons["assistant-proposal-remove-location"]
        XCTAssertTrue(scrollUntilHittable(removeLocation, in: app))
        removeLocation.tap()
        scrollToTop(in: app)
        XCTAssertTrue(continueReview.isHittable)
        continueReview.tap()

        XCTAssertTrue(app.navigationBars["Review suggestion"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Suggestion unavailable"].exists)
        XCTAssertFalse(app.textFields["assistant-proposal-field-title"].exists)
        XCTAssertFalse(app.buttons["Save to Minder"].exists)
    }

    @MainActor
    func testSyntheticAssistantUnresolvedReviewShowsLimitsWithoutValuesOrSaveRoute() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData", "-uiTestPilotDay", "-uiTestCalendarFixture", "no-access",
            "-uiTestAssistantProposalFixture"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let openFixture = app.buttons["open-assistant-proposal-unresolved-fixture"]
        XCTAssertTrue(scrollUntilHittable(openFixture, in: app))
        openFixture.tap()

        let continueReview = app.buttons["assistant-proposal-continue"]
        XCTAssertTrue(scrollUntilHittable(continueReview, in: app))
        continueReview.tap()

        XCTAssertTrue(app.navigationBars["Review suggestion"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.textFields["assistant-proposal-field-title"].exists)
        XCTAssertTrue(app.textFields["assistant-proposal-field-notes"].exists)
        XCTAssertFalse(app.textFields["assistant-proposal-field-start"].exists)
        XCTAssertFalse(app.textFields["assistant-proposal-field-location"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["assistant-proposal-unresolved-start"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["assistant-proposal-unresolved-location"].exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Two possible local times")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "No local location")).firstMatch.exists)
        XCTAssertFalse(app.buttons["Save to Minder"].exists)
    }

    @MainActor
    func testOnDeviceAnalysisUnavailableStateDoesNotOfferSaveOrAutoRun() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData", "-uiTestPilotDay", "-uiTestCalendarFixture", "no-access",
            "-uiTestAssistantProposalFixture", "-uiTestOnDeviceAssistantUnavailable"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let openSpike = app.buttons["open-on-device-analysis-spike"]
        XCTAssertTrue(scrollUntilHittable(openSpike, in: app))
        openSpike.tap()

        XCTAssertTrue(app.navigationBars["On-device analysis"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["on-device-analysis-unavailable"].exists)
        XCTAssertFalse(app.buttons["on-device-analysis-start"].exists)
        XCTAssertFalse(app.buttons["Save to Minder"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["on-device-analysis-progress"].exists)
    }

    @MainActor
    func testOnDeviceAnalysisAvailableStateRequiresExplicitStartAndShowsOnlyAValidatedLocalDraft() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData", "-uiTestPilotDay", "-uiTestCalendarFixture", "no-access",
            "-uiTestAssistantProposalFixture", "-uiTestOnDeviceAssistantAvailable"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let openSpike = app.buttons["open-on-device-analysis-spike"]
        XCTAssertTrue(scrollUntilHittable(openSpike, in: app))
        openSpike.tap()

        XCTAssertTrue(app.navigationBars["On-device analysis"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["on-device-analysis-start"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["on-device-analysis-progress"].exists)
        XCTAssertFalse(app.staticTexts["on-device-analysis-draft-target"].exists)
        XCTAssertFalse(app.buttons["Save to Minder"].exists)

        app.buttons["on-device-analysis-start"].tap()

        let draftTarget = app.staticTexts["on-device-analysis-draft-target"]
        XCTAssertTrue(draftTarget.waitForExistence(timeout: 5))
        XCTAssertTrue(draftTarget.label.contains("Uncommitted draft"))
        XCTAssertTrue(app.staticTexts["on-device-analysis-no-save"].exists)
        XCTAssertFalse(app.buttons["Save to Minder"].exists)
    }

    @MainActor
    func testOnDeviceAnalysisCloseCancelsDeferredSyntheticRequestWithoutAStoredDraft() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData", "-uiTestPilotDay", "-uiTestCalendarFixture", "no-access",
            "-uiTestAssistantProposalFixture", "-uiTestOnDeviceAssistantDeferred"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let openSpike = app.buttons["open-on-device-analysis-spike"]
        XCTAssertTrue(scrollUntilHittable(openSpike, in: app))
        openSpike.tap()
        XCTAssertTrue(app.buttons["on-device-analysis-start"].waitForExistence(timeout: 5))

        app.buttons["on-device-analysis-start"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["on-device-analysis-progress"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["on-device-analysis-draft-target"].exists)
        XCTAssertFalse(app.buttons["Save to Minder"].exists)

        app.buttons["on-device-analysis-close"].tap()
        XCTAssertFalse(app.navigationBars["On-device analysis"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["on-device-analysis-draft-target"].exists)
        XCTAssertFalse(app.buttons["Save to Minder"].exists)

        scrollToTop(in: app)
        XCTAssertTrue(scrollUntilHittable(openSpike, in: app))
        openSpike.tap()
        XCTAssertTrue(app.buttons["on-device-analysis-start"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["on-device-analysis-progress"].exists)
        XCTAssertFalse(app.staticTexts["on-device-analysis-draft-target"].exists)
        XCTAssertFalse(app.buttons["Save to Minder"].exists)
    }

    @MainActor
    func testFirstLaunchExplainsMinderBeforeCalendarSetup() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "no-access"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        // Resetting the fixture presents its own acknowledgement alert. Relaunch
        // after that acknowledgement so the assertion observes first launch,
        // rather than competing presentation requests in the reset process.
        app.terminate()
        app.launchArguments = ["-uiTestFirstLaunch", "-uiTestCalendarFixture", "no-access"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Welcome to Minder"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Make today easier to run"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["welcome-create-or-calendar"].exists)
        XCTAssertTrue(app.staticTexts["Keep Calendar unchanged"].exists)
        XCTAssertFalse(app.buttons["welcome-not-now"].exists)
        let welcomeContinue = app.buttons["welcome-continue"]
        XCTAssertTrue(welcomeContinue.exists)
        addKeptScreenshot(named: "welcome", from: app)
        welcomeContinue.tap()

        XCTAssertTrue(app.navigationBars["Calendar setup"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["calendar-read-only-explanation"].exists)
        XCTAssertTrue(app.buttons["continue-calendar-access"].exists)
        XCTAssertFalse(app.navigationBars["Calendar setup"].buttons["Done"].exists)
        addKeptScreenshot(named: "calendar-setup", from: app)
    }

    @MainActor
    func testSettingsShowsRealAppBasicsWithoutEmptyDestinations() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-event"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openMinderSettingsFromToday(in: app)

        XCTAssertTrue(app.navigationBars["Minder Settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["manage-calendars"].exists)
        XCTAssertTrue(scrollUntilExists(app.descendants(matching: .any)["calendar-read-only-boundary"], in: app))
        XCTAssertTrue(scrollUntilExists(app.buttons["reset-minder-data"], in: app))
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertFalse(app.staticTexts["Accounts"].exists)
        XCTAssertFalse(app.staticTexts["Parent Review"].exists)
    }

    @MainActor
    func testMinderNoticedPackingIsExactReversibleAndPersistsAcrossRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true) + ["-uiTestMinderNoticePacking"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertFalse(app.otherElements["minder-noticed-shelf"].exists)
        openMinderSettingsFromToday(in: app)
        let control = app.buttons["local-suggestion-enabled-departurePacking"]
        XCTAssertTrue(scrollUntilHittable(control, in: app))
        XCTAssertEqual(control.value as? String, "Muted")
        XCTAssertGreaterThanOrEqual(control.frame.height, 44)
        control.tap()
        XCTAssertEqual(control.value as? String, "Enabled")
        app.buttons["minder-settings-done"].tap()

        let shelf = app.otherElements["minder-noticed-shelf"]
        XCTAssertTrue(scrollUntilExistsSlowly(shelf, in: app))
        XCTAssertFalse(app.staticTexts["Destination needed for directions"].exists)
        XCTAssertFalse(app.otherElements["up-next-card"].buttons["travel-choose-map-place"].exists)
        let targetNotice = app.otherElements.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "minder-notice-card-departurePacking:")
        ).firstMatch
        XCTAssertTrue(targetNotice.exists)
        let reviewPacking = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "minder-notice-open-departurePacking:")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(reviewPacking, in: app))
        XCTAssertTrue(shelf.staticTexts["Finish packing"].exists)
        reviewPacking.tap()

        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Packing"].exists)
        XCTAssertTrue(app.staticTexts["Passport"].exists)
        app.buttons["Close"].tap()

        let more = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "minder-notice-more-departurePacking:")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        app.buttons["Hide this"].tap()
        XCTAssertFalse(targetNotice.exists)
        XCTAssertTrue(app.otherElements["local-undo-banner"].waitForExistence(timeout: 5))
        app.buttons["local-undo-action"].tap()
        XCTAssertTrue(targetNotice.waitForExistence(timeout: 5))

        let mute = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "minder-notice-more-departurePacking:")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(mute, in: app))
        mute.tap()
        app.buttons["Mute this kind"].tap()
        XCTAssertFalse(scrollUntilExistsSlowly(shelf, in: app))
        app.buttons["local-undo-action"].tap()
        XCTAssertTrue(scrollUntilExistsSlowly(shelf, in: app))

    }

    @MainActor
    func testMinderNoticeHidePersistsAndCanBeRestoredFromSettings() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true) + ["-uiTestMinderNoticePacking"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openMinderSettingsFromToday(in: app)
        let control = app.buttons["local-suggestion-enabled-departurePacking"]
        XCTAssertTrue(scrollUntilHittable(control, in: app))
        control.tap()
        app.buttons["minder-settings-done"].tap()

        let shelf = app.otherElements["minder-noticed-shelf"]
        XCTAssertTrue(scrollUntilExistsSlowly(shelf, in: app))
        let more = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "minder-notice-more-departurePacking:")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        app.buttons["Hide this"].tap()
        XCTAssertFalse(scrollUntilExistsSlowly(shelf, in: app))

        app.terminate()
        app.launchArguments = pilotDayArguments() + ["-uiTestMinderNoticePacking"]
        app.launch()
        returnToTop(in: app)
        XCTAssertFalse(scrollUntilExistsSlowly(app.otherElements["minder-noticed-shelf"], in: app))

        openMinderSettingsFromToday(in: app)
        let hiddenNotices = app.buttons["open-local-suggestion-history"]
        XCTAssertTrue(scrollUntilHittable(hiddenNotices, in: app))
        hiddenNotices.tap()
        let restore = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "local-suggestion-restore-")
        ).firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        restore.tap()
        app.swipeRight()
        XCTAssertTrue(app.navigationBars["Minder Settings"].waitForExistence(timeout: 5))
        app.buttons["minder-settings-done"].tap()
        XCTAssertTrue(scrollUntilExistsSlowly(app.otherElements["minder-noticed-shelf"], in: app))
    }

    @MainActor
    func testCalendarSetupExplainsTheBoundaryBeforePermission() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "no-access"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(returnToTop(in: app, until: more))
        more.tap()
        let calendarLink = app.buttons["calendar-setup-link"]
        XCTAssertTrue(calendarLink.waitForExistence(timeout: 5))
        calendarLink.tap()

        XCTAssertTrue(app.navigationBars["Calendar setup"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["calendar-setup-purpose"].exists)
        XCTAssertTrue(app.staticTexts["calendar-read-only-explanation"].exists)
        XCTAssertTrue(app.buttons["continue-calendar-access"].exists)
        XCTAssertFalse(app.navigationBars["Calendar setup"].buttons["Done"].exists)
    }

    @MainActor
    func testPendingSharedSelectionRequiresReviewBeforeCreatingOneMinderActivity() throws {
        let app = launchWithPendingSharedDraft()

        XCTAssertTrue(app.navigationBars["Review shared selection"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["shared-pending-raw-selection"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["shared-pending-source-url"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["shared-pending-uncertainties"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["shared-pending-end-needs-review"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["shared-pending-not-saved"].exists)

        let title = app.textFields["activity-title"]
        XCTAssertTrue(scrollUntilHittable(title, in: app))
        XCTAssertEqual(title.value as? String, "School pickup")

        let review = app.buttons["review-activity"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        review.tap()

        XCTAssertTrue(app.navigationBars["Review before saving"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollUntilExists(element(containing: "School pickup", in: app), in: app))
        let schedule = app.descendants(matching: .any)["activity-review-schedule"]
        XCTAssertTrue(scrollUntilExists(schedule, in: app))
        let expectedLocalStartTime = Date(timeIntervalSince1970: 1_787_689_800)
            .formatted(date: .omitted, time: .shortened)
        XCTAssertTrue(schedule.label.contains(expectedLocalStartTime))
        XCTAssertTrue(app.descendants(matching: .any)["shared-review-end-needs-review"].exists)

        let save = app.buttons["save-activity"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()

        let secondRawSelection = app.descendants(matching: .any)["shared-pending-raw-selection"]
        XCTAssertTrue(secondRawSelection.waitForExistence(timeout: 5))
        XCTAssertTrue(secondRawSelection.label.contains("Dentist form"))
        XCTAssertTrue(app.descendants(matching: .any)["shared-pending-not-saved"].exists)
        // The review list grew; the title field sits below the fold of a lazy list.
        let secondTitle = app.textFields["activity-title"]
        XCTAssertTrue(scrollUntilHittable(secondTitle, in: app))
        XCTAssertEqual(secondTitle.value as? String, "Dentist form")
        app.buttons["keep-shared-draft"].tap()

        XCTAssertTrue(app.staticTexts["School pickup"].exists)
        XCTAssertFalse(app.staticTexts["Dentist form"].exists)
    }

    @MainActor
    func testKeepingPendingShareDefersItUntilLaterActivationAndAllowsNextEligibleDraft() throws {
        let app = launchWithPendingSharedDraft()

        let editor = app.navigationBars["Review shared selection"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        app.buttons["keep-shared-draft"].tap()

        XCTAssertTrue(editor.waitForNonExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["School pickup saved in Minder."].exists)
        XCTAssertFalse(app.staticTexts["School pickup"].exists)

        XCUIDevice.shared.press(.home)
        app.activate()

        let secondRawSelection = app.descendants(matching: .any)["shared-pending-raw-selection"]
        XCTAssertTrue(secondRawSelection.waitForExistence(timeout: 5))
        XCTAssertTrue(secondRawSelection.label.contains("Dentist form"))
        XCTAssertTrue(app.descendants(matching: .any)["shared-pending-not-saved"].exists)
        XCTAssertFalse(app.staticTexts["School pickup saved in Minder."].exists)
        XCTAssertFalse(app.staticTexts["School pickup"].exists)
    }

    @MainActor
    func testDiscardingOnePendingShareCreatesNothingAndShowsNextDraft() throws {
        let app = launchWithPendingSharedDraft()

        XCTAssertTrue(app.navigationBars["Review shared selection"].waitForExistence(timeout: 5))
        let discard = app.buttons["discard-shared-draft"]
        XCTAssertTrue(scrollUntilHittable(discard, in: app))
        discard.tap()

        XCTAssertTrue(app.staticTexts["Discard this shared draft?"].waitForExistence(timeout: 5))
        let confirmDiscard = app.buttons.matching(
            NSPredicate(format: "label == %@", "Discard shared draft")
        ).allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(confirmDiscard)
        confirmDiscard?.tap()

        let secondRawSelection = app.descendants(matching: .any)["shared-pending-raw-selection"]
        XCTAssertTrue(secondRawSelection.waitForExistence(timeout: 5))
        XCTAssertTrue(secondRawSelection.label.contains("Dentist form"))
        XCTAssertTrue(app.descendants(matching: .any)["shared-pending-not-saved"].exists)
        XCTAssertFalse(app.staticTexts["School pickup saved in Minder."].exists)
    }

    @MainActor
    func testUnmatchedDetailCanBeKeptAndUndone() throws {
        let app = launchWithUnmatchedDetail()

        XCTAssertTrue(app.staticTexts["needs-review-section"].waitForExistence(timeout: 5))
        let review = unmatchedReviewButton(in: app)
        XCTAssertTrue(scrollUntilExists(review, in: app))
        review.tap()

        XCTAssertTrue(app.navigationBars["Review saved detail"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-arrival-instructions"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-people"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-notes"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-reminders"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-related-tasks"].exists)
        let keep = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'keep-unmatched-'")).firstMatch
        XCTAssertTrue(keep.exists)
        keep.tap()

        XCTAssertTrue(app.otherElements["unmatched-change-notice"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Saved notes"].exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["needs-review-section"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testUnmatchedDetailRemovalCanBeCancelledAndUndone() throws {
        let app = launchWithUnmatchedDetail()
        // Wait for the seeded unmatched detail, as testUnmatchedDetailCanBeKeptAndUndone does;
        // scrolling first races the seed. The seed runs after launch, so allow for a loaded host.
        XCTAssertTrue(app.staticTexts["needs-review-section"].waitForExistence(timeout: 15))
        let review = unmatchedReviewButton(in: app)
        XCTAssertTrue(scrollUntilExists(review, in: app))
        review.tap()

        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-people"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-notes"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-reminders"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-related-tasks"].exists)

        let remove = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'remove-unmatched-'")).firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertTrue(app.staticTexts["Remove all Minder data?"].waitForExistence(timeout: 5))
        let confirmationMessage = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "family calendar stays unchanged")
        ).firstMatch
        XCTAssertTrue(confirmationMessage.exists)
        // The confirmation is a system alert over Review saved detail.
        app.alerts["Remove all Minder data?"].buttons["Cancel"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["unmatched-detail-arrival-instructions"].exists)

        remove.tap()
        app.alerts["Remove all Minder data?"].buttons["Remove all Minder data"].tap()
        XCTAssertTrue(app.otherElements["unmatched-change-notice"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["needs-review-section"].exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["needs-review-section"].waitForExistence(timeout: 5))
    }
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTodayShowsOneMixedTimelineWithoutInventedTravel() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertTrue(app.staticTexts["Harper’s Day"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Pilot family · Thursday, August 20"].exists)
        XCTAssertTrue(scrollUntilExists(app.otherElements["right-now-card"], in: app))
        XCTAssertTrue(app.staticTexts["Personal focus time"].exists)
        XCTAssertFalse(app.staticTexts["In Minder · My day · editable"].exists, "Source provenance lives in Details, not on the card.")

        let referenceDate = Calendar.current.date(from: DateComponents(
            year: 2026,
            month: 8,
            day: 20,
            hour: 15
        ))!
        let todayButton = app.buttons[
            "day-\(Int(Calendar.current.startOfDay(for: referenceDate).timeIntervalSince1970))"
        ]
        XCTAssertEqual(todayButton.value as? String, "Today")

        let completion = app.buttons[
            "activity-completion-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"
        ]
        XCTAssertTrue(completion.exists)
        XCTAssertEqual(completion.value as? String, "Not completed")
        completion.tap()
        expectLocalUndo(in: app)
        XCTAssertTrue(app.staticTexts["Marked done."].exists)
        undoLocalChange(in: app)
        XCTAssertEqual(completion.value as? String, "Not completed")

        let options = app.buttons["activity-options-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        XCTAssertTrue(options.exists)
        XCTAssertEqual(options.label, "Manage activity Personal focus time")
        let details = app.buttons[
            "activity-details-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"
        ]
        XCTAssertTrue(details.exists)
        // Details and Manage are the same compact icon size, side by side.
        XCTAssertEqual(options.frame.width, details.frame.width, accuracy: 2)
        XCTAssertEqual(options.frame.midY, details.frame.midY, accuracy: 2)
        options.tap()
        XCTAssertFalse(app.buttons["Edit activity"].exists)
        XCTAssertTrue(app.buttons["Duplicate activity"].waitForExistence(timeout: 5))
        let deleteActivity = app.buttons["Delete activity"]
        XCTAssertTrue(deleteActivity.waitForExistence(timeout: 5))
        deleteActivity.tap()
        XCTAssertTrue(app.alerts["Delete this activity?"].waitForExistence(timeout: 5))
        app.alerts["Delete this activity?"].buttons["Delete activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Personal focus time"].waitForExistence(timeout: 5))
        if app.alerts["Minder updated"].exists {
            app.alerts["Minder updated"].buttons["Done"].tap()
        }

        // Packing and preparation live in Details; the card carries no expander.
        XCTAssertFalse(app.descendants(matching: .any)["right-now-details"].exists)
        XCTAssertFalse(app.staticTexts["Notebook"].exists)
        XCTAssertTrue(scrollUntilExists(app.otherElements["up-next-card"], in: app))
        XCTAssertTrue(app.staticTexts["Gymnastics"].exists)
        XCTAssertFalse(
            importedProvenance(from: "Synthetic family calendar", in: app).exists,
            "Source provenance lives in Details, not on the card."
        )
        XCTAssertFalse(app.otherElements["up-next-card"].buttons["travel-choose-map-place"].exists)
        XCTAssertFalse(app.staticTexts["Destination needed for directions"].exists)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["later-heading"], in: app))
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Soccer practice"], in: app))
        let soccerDetails = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "activity-details-calendar-leo-soccer-"
        )).firstMatch
        XCTAssertTrue(scrollUntilExists(soccerDetails, in: app))
        XCTAssertFalse(app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "activity-completion-calendar-"
        )).firstMatch.exists, "Imported Calendar events have no completion control")
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Pick up from Montessori"], in: app))
        XCTAssertFalse(app.staticTexts["Shin guards"].exists)
        XCTAssertFalse(app.staticTexts["Leave in 12 min · 3:27 PM"].exists)
        XCTAssertFalse(app.staticTexts["18 min estimated drive · synthetic"].exists)
    }

    @MainActor
    func testRegularWidthKeepsTodayVisibleBesideTheSelectedActivity() throws {
        try XCTSkipIf(
            UIDevice.current.userInterfaceIdiom == .phone,
            "Regular-width layout needs an iPad destination; an iPhone is compact width."
        )
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertTrue(app.otherElements["adaptive-planning-regular"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["adaptive-planning-two-column"].exists, "Today should use the full regular-width canvas until work is selected")
        let details = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "activity-details-minder-"
        )).firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        details.tap()

        XCTAssertTrue(app.otherElements["adaptive-planning-two-column"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)[
            "activity-detail-header-minder:A2D7D72E-8121-4A1B-A97A-BD8260F60210"
        ].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Today"].exists)
        XCTAssertTrue(app.staticTexts["Personal focus time"].exists)
        XCTAssertEqual(details.value as? String, "Shown beside Today")
        XCTAssertEqual(details.label, "Hide details for Personal focus time")

        details.tap()
        XCTAssertTrue(app.otherElements["adaptive-planning-two-column"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["adaptive-planning-regular"].exists)
        XCTAssertEqual(details.label, "Open details for Personal focus time")

        details.tap()
        XCTAssertTrue(app.otherElements["adaptive-planning-two-column"].waitForExistence(timeout: 5))

        let close = app.buttons["adaptive-detail-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(app.otherElements["adaptive-planning-two-column"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["adaptive-planning-regular"].exists)
    }

    @MainActor
    func testRegularWidthReviewIsTemporaryAndKeepsTodayVisible() throws {
        try XCTSkipIf(
            UIDevice.current.userInterfaceIdiom == .phone,
            "Regular-width layout needs an iPad destination; an iPhone is compact width."
        )
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(returnToTop(in: app, until: more))
        more.tap()
        let review = app.buttons["review-sweep-quick-link"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        review.tap()

        XCTAssertTrue(app.otherElements["adaptive-planning-two-column"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Review categories"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Today"].exists)
        let work = app.buttons["Work"].firstMatch
        XCTAssertTrue(scrollUntilHittable(work, in: app))
        work.tap()
        XCTAssertTrue(app.buttons["review-sweep-apply"].waitForExistence(timeout: 5))
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.isHittable)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Regular iPad review inspector"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        cancel.tap()
        let discard = app.buttons["Discard changes"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.tap()
        XCTAssertTrue(app.otherElements["adaptive-planning-two-column"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["adaptive-planning-regular"].exists)
    }

    @MainActor
    func testRegularWidthLandscapeKeepsTheDayPrimaryWhenTheInspectorOpens() throws {
        try XCTSkipIf(
            UIDevice.current.userInterfaceIdiom == .phone,
            "Regular-width layout needs an iPad destination; an iPhone is compact width."
        )
        XCUIDevice.shared.orientation = .landscapeLeft
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let fullDay = app.otherElements["adaptive-planning-regular"]
        XCTAssertTrue(fullDay.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(fullDay.frame.width, app.frame.width * 0.9)
        let dayScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        dayScreenshot.name = "Regular iPad landscape day canvas"
        dayScreenshot.lifetime = .keepAlways
        add(dayScreenshot)

        let details = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "activity-details-minder-"
        )).firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        details.tap()

        XCTAssertTrue(app.otherElements["adaptive-planning-two-column"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Today"].exists)
        XCTAssertTrue(app.otherElements["right-now-card"].staticTexts["Personal focus time"].exists)
        XCTAssertEqual(details.value as? String, "Shown beside Today")
        let close = app.buttons["adaptive-detail-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(close.frame.midX, app.frame.midX)
        let selectedScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        selectedScreenshot.name = "Regular iPad landscape selected inspector"
        selectedScreenshot.lifetime = .keepAlways
        add(selectedScreenshot)
    }

    @MainActor
    func testCompactWidthUsesTheExistingDetailAndBackPath() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertFalse(app.otherElements["adaptive-planning-two-column"].exists)
        let details = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "activity-details-minder-"
        )).firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        details.tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(details.waitForExistence(timeout: 5))
    }

    @MainActor
    func testImportedPackingTogglePersistsPerOccurrenceAndCanBeUndone() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        // Packing lives in Details; the Up Next card opens it with one tap.
        XCTAssertTrue(scrollUntilExists(app.otherElements["up-next-card"], in: app))
        openUpNextDetails(in: app)

        let packing = app.buttons["activity-detail-packing-Leotard"]
        XCTAssertTrue(scrollUntilHittable(packing, in: app))
        XCTAssertEqual(packing.value as? String, "Not packed")
        packing.tap()
        expectLocalUndo(in: app)
        XCTAssertTrue(app.staticTexts["Leotard marked packed."].exists)
        undoLocalChange(in: app)
        XCTAssertEqual(packing.value as? String, "Not packed")

        packing.tap()
        dismissLocalUndo(in: app)
        app.terminate()
        app.launchArguments = pilotDayArguments(mixed: true)
        app.launch()
        XCTAssertTrue(scrollUntilExists(app.otherElements["up-next-card"], in: app))
        openUpNextDetails(in: app)
        XCTAssertTrue(scrollUntilHittable(packing, in: app))
        XCTAssertEqual(packing.value as? String, "Packed")
        packing.tap()
        expectLocalUndo(in: app)
        XCTAssertTrue(app.staticTexts["Leotard marked not packed."].exists)
        undoLocalChange(in: app)
        XCTAssertEqual(packing.value as? String, "Packed")
    }

    @MainActor
    func testMinderOwnedPackingToggleHasAccessibleStateAndUndo() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        // Packing lives in Details; the Right Now card opens it with one tap.
        openPersonalFocusDetail(in: app)
        let packing = app.buttons["activity-detail-packing-Notebook"]
        XCTAssertTrue(scrollUntilHittable(packing, in: app))
        XCTAssertEqual(packing.label, "Notebook, not packed")
        XCTAssertEqual(packing.value as? String, "Not packed")
        packing.tap()
        expectLocalUndo(in: app)
        XCTAssertEqual(packing.value as? String, "Packed")
        dismissLocalUndo(in: app)
        app.terminate()
        app.launchArguments = pilotDayArguments(mixed: true)
        app.launch()
        openPersonalFocusDetail(in: app)
        XCTAssertTrue(scrollUntilHittable(packing, in: app))
        XCTAssertEqual(packing.value as? String, "Packed")
        packing.tap()
        expectLocalUndo(in: app)
        XCTAssertEqual(packing.value as? String, "Not packed")
        undoLocalChange(in: app)
        XCTAssertEqual(packing.value as? String, "Packed")
    }

    @MainActor
    func testAddMinderDetailsReviewAndSave() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openUpNextDetails(in: app)

        // Below the fold of the Details list; scroll by identity, then check it adds.
        let addButton = app.buttons["activity-detail-edit-details"]
        XCTAssertTrue(scrollUntilHittable(addButton, in: app))
        XCTAssertEqual(addButton.label, "Add Minder details")
        addButton.tap()

        XCTAssertTrue(app.navigationBars["Add Minder details"].waitForExistence(timeout: 5))
        let field = app.textFields["minder-detail-field"]
        XCTAssertTrue(field.exists)
        field.tap()
        field.typeText("Use the east entrance")

        let review = app.buttons["review-minder-detail"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        review.tap()
        XCTAssertTrue(app.navigationBars["Review details"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Your family calendar stays unchanged."].exists)
        XCTAssertEqual(app.staticTexts["reviewed-minder-detail"].label, "Arrival instructions, Use the east entrance")

        let save = app.buttons["save-to-minder"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        XCTAssertEqual(save.label, "Save details")
        save.tap()
        XCTAssertTrue(app.otherElements["minder-save-notice"].waitForExistence(timeout: 5))
        assertMayaSavedDetail("Use the east entrance", isShown: true, in: app)

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        let editButton = revealedMinderDetailsButton(for: "maya-gymnastics", in: app)
        XCTAssertEqual(editButton.label, "Edit Minder details")
        assertMayaSavedDetail("Use the east entrance", isShown: true, in: app)
    }

    @MainActor
    func testRemoveFromMinderCanBeCancelledAndUndone() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        addMinderDetail("Use the east entrance", in: app)

        openMayaSharedDetail(in: app)
        let removeButton = app.buttons["activity-detail-remove-details"]
        XCTAssertTrue(scrollUntilHittable(removeButton, in: app))
        removeButton.tap()

        XCTAssertTrue(app.staticTexts["Remove Minder details?"].waitForExistence(timeout: 5))
        let confirmationMessage = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "family calendar stays unchanged")
        ).firstMatch
        XCTAssertTrue(confirmationMessage.waitForExistence(timeout: 5))
        XCTAssertTrue(confirmationMessage.label.contains("Maya’s Gymnastics"))
        XCTAssertTrue(confirmationMessage.label.contains("Aug 20, 2026"))
        XCTAssertTrue(confirmationMessage.label.contains("Your family calendar stays unchanged."))
        app.alerts["Remove Minder details?"].buttons["Cancel"].tap()
        assertMayaSavedDetail("Use the east entrance", isShown: true, in: app)

        openMayaSharedDetail(in: app)
        XCTAssertTrue(scrollUntilHittable(removeButton, in: app))
        removeButton.tap()
        // Details closes before the confirmation presents; wait for it rather than
        // tapping into the transition.
        let confirm = app.alerts["Remove Minder details?"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.buttons["Remove details"].tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        let notice = app.otherElements["minder-save-notice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        if app.navigationBars["Activity details"].exists {
            app.buttons["Close"].tap()
            XCTAssertTrue(app.navigationBars["Activity details"].waitForNonExistence(timeout: 5))
        }
        XCTAssertTrue(notice.buttons["Undo"].waitForExistence(timeout: 5))
        let undo = notice.buttons["Undo"]
        assertMayaSavedDetail("Use the east entrance", isShown: false, in: app)

        XCTAssertTrue(undo.waitForExistence(timeout: 5), "Undo must outlast a look at Details.")
        undo.tap()
        assertMayaSavedDetail("Use the east entrance", isShown: true, in: app)

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        assertMayaSavedDetail("Use the east entrance", isShown: true, in: app)
    }

    @MainActor
    func testMinderDetailsRequiresAtLeastOneLocalDetail() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let addButton = revealedMinderDetailsButton(for: "maya-gymnastics", in: app)
        XCTAssertTrue(scrollUntilExists(addButton, in: app))
        addButton.tap()

        let reviewButton = app.buttons["review-minder-detail"]
        XCTAssertTrue(reviewButton.waitForExistence(timeout: 5))
        reviewButton.tap()

        let error = app.staticTexts["minder-details-error"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(error.label.contains("Add at least one Minder detail before reviewing."))
        XCTAssertTrue(app.textFields["minder-detail-field"].exists)

        // Arrival instructions are optional: any one other detail is enough to review.
        let people = app.descendants(matching: .any)["minder-people-field"]
        if !people.exists {
            let moreDetails = app.buttons["Add more details"]
            XCTAssertTrue(scrollUntilHittable(moreDetails, in: app))
            moreDetails.tap()
        }
        XCTAssertTrue(scrollUntilHittable(people, in: app))
        people.tap()
        people.typeText("Jordan")
        XCTAssertTrue(scrollUntilHittable(reviewButton, in: app))
        reviewButton.tap()
        XCTAssertTrue(app.navigationBars["Review details"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["reviewed-minder-people"].label.contains("Jordan"))
    }

    @MainActor
    func testNoAccessShowsNoSyntheticPilotContent() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "no-access"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertTrue(app.descendants(matching: .any)["right-now-clear"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["calendar-empty-state"].exists)
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        XCTAssertTrue(app.buttons["calendar-setup-link"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Harper’s Day · pilot family"].exists)
        XCTAssertFalse(app.staticTexts["Maya"].exists)
        XCTAssertFalse(app.staticTexts["Leo"].exists)
        XCTAssertFalse(app.staticTexts["Sam"].exists)
        XCTAssertFalse(app.staticTexts["Thursday, August 20"].exists)
    }

    @MainActor
    func testConnectedEmptyUsesHonestEmptyState() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-empty"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertFalse(app.staticTexts["Calendar connected · imported events stay read-only"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["today-status-inline"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["right-now-clear"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["right-now-quiet"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["today-day-empty"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["right-now-status"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["today-schedule-controls"].exists)
        XCTAssertFalse(app.otherElements["up-next-card"].exists)
        XCTAssertFalse(app.staticTexts["later-heading"].exists)
        XCTAssertFalse(app.staticTexts["Maya"].exists)
        XCTAssertFalse(app.staticTexts["Thursday, August 20"].exists)
    }

    @MainActor
    func testDeniedCalendarCanCreateAnActivityAndTheLessonReturnsWhenTheDayIsEmptyAgain() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "denied-access"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        app.terminate()
        app.launchArguments = ["-uiTestFirstLaunch", "-uiTestCalendarFixture", "denied-access"]
        app.launch()

        let welcomeContinue = app.buttons["welcome-continue"]
        XCTAssertTrue(welcomeContinue.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["welcome-create-or-calendar"].exists)
        welcomeContinue.tap()

        XCTAssertTrue(app.navigationBars["Calendar setup"].waitForExistence(timeout: 5))
        app.buttons["Not now"].tap()

        let emptySlot = app.descendants(matching: .any)["right-now-clear"]
        XCTAssertTrue(emptySlot.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["calendar-empty-state"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["today-schedule-controls"].exists)

        let title = "Library return"
        let addActivity = app.buttons["add-activity-header"]
        XCTAssertTrue(scrollUntilHittable(addActivity, in: app))
        addActivity.tap()
        let titleField = app.textFields["activity-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        replaceText(in: titleField, with: title)
        selectScheduleKind("Unscheduled", in: app)
        XCTAssertTrue(scrollUntilHittable(app.buttons["review-activity"], in: app))
        app.buttons["review-activity"].tap()
        XCTAssertTrue(scrollUntilHittable(app.buttons["save-activity"], in: app))
        app.buttons["save-activity"].tap()
        let saved = app.alerts["Minder updated"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.buttons["Done"].tap()

        XCTAssertTrue(scrollUntilExists(element(containing: title, in: app), in: app))
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["calendar-empty-state"].exists)

        let options = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@ OR label == %@", "activity-options-", "Manage activity \(title)")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(options, in: app))
        options.tap()
        app.buttons["Delete activity"].tap()
        let confirm = app.alerts["Delete this activity?"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.buttons["Delete activity"].tap()
        let removed = app.alerts["Minder updated"]
        XCTAssertTrue(removed.waitForExistence(timeout: 5))
        removed.buttons["Done"].tap()

        XCTAssertTrue(emptySlot.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        XCTAssertFalse(app.staticTexts[title].exists)
        XCTAssertFalse(app.descendants(matching: .any)["calendar-empty-state"].exists)
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()
        XCTAssertTrue(app.buttons["calendar-setup-link"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTaskOnlyDayRetiresTheLessonWithoutScheduleControls() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-empty"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertTrue(app.descendants(matching: .any)["right-now-clear"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["today-schedule-controls"].exists)

        let title = "Return library books"
        let addTask = app.buttons["add-task-header"]
        XCTAssertTrue(scrollUntilHittable(addTask, in: app))
        addTask.tap()
        let titleField = app.textFields["activity-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        replaceText(in: titleField, with: title)
        XCTAssertTrue(scrollUntilHittable(app.buttons["review-activity"], in: app))
        app.buttons["review-activity"].tap()
        XCTAssertTrue(scrollUntilHittable(app.buttons["save-activity"], in: app))
        app.buttons["save-activity"].tap()
        let saved = app.alerts["Minder updated"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.buttons["Done"].tap()

        XCTAssertTrue(scrollUntilExists(app.staticTexts["tasks-section"], in: app))
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["today-schedule-controls"].exists)
    }

    @MainActor
    func testTripOnlyDayRetiresTheLesson() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-empty", "-uiTestTripOnly"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertTrue(app.staticTexts["Solo trip segment"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        // A same-day flight is two scheduled moments, so Filters stay.
        XCTAssertTrue(app.descendants(matching: .any)["today-schedule-controls"].exists)
    }

    @MainActor
    func testActiveFilterStaysWhenItHidesEveryScheduledItem() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetPilotData",
            "-uiTestCalendarFixture", "connected-event",
            "-uiTestFilterPerson",
            "-uiTestSelectedPerson", "Alex",
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let filters = app.buttons["today-filters"]
        XCTAssertTrue(scrollUntilHittable(filters, in: app))
        XCTAssertTrue(filters.label.contains("Alex"))
        XCTAssertTrue(app.staticTexts["today-filter-scope"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["today-schedule-controls"].exists)
        XCTAssertFalse(app.staticTexts["Test calendar appointment"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
    }

    @MainActor
    func testAnotherDaySelectionAndDayControlsChangeTheVisibleDate() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-empty"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: today))
        let dayAfterTomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: today))
        let tomorrowButton = app.buttons["day-\(Int(tomorrow.timeIntervalSince1970))"]

        let nextDay = app.buttons["next-day"]
        XCTAssertTrue(nextDay.waitForExistence(timeout: 5))
        let previousDay = app.buttons["previous-day"]
        let dayChips = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "day-"))
        XCTAssertGreaterThanOrEqual(dayChips.count, 5)
        for index in 0..<dayChips.count {
            let chip = dayChips.element(boundBy: index)
            guard chip.exists, chip.isHittable else { continue }
            XCTAssertGreaterThanOrEqual(chip.frame.minX.rounded(), previousDay.frame.maxX.rounded())
            XCTAssertLessThanOrEqual(chip.frame.maxX.rounded(), nextDay.frame.minX.rounded())
        }

        XCTAssertTrue(tomorrowButton.waitForExistence(timeout: 5))
        tomorrowButton.tap()
        XCTAssertTrue(app.staticTexts.matching(identifier: "today-date-header").firstMatch.label.contains(
            tomorrow.formatted(.dateTime.weekday(.wide).month(.wide).day())
        ))

        XCTAssertTrue(nextDay.isHittable)
        XCTAssertEqual(nextDay.frame.width.rounded(), 44)
        XCTAssertEqual(nextDay.frame.height.rounded(), 44)
        nextDay.tap()
        XCTAssertTrue(app.staticTexts.matching(identifier: "today-date-header").firstMatch.label.contains(
            dayAfterTomorrow.formatted(.dateTime.weekday(.wide).month(.wide).day())
        ))
        let dayAfterTomorrowButton = app.buttons["day-\(Int(dayAfterTomorrow.timeIntervalSince1970))"]
        XCTAssertTrue(dayAfterTomorrowButton.isHittable)
        XCTAssertTrue(dayAfterTomorrowButton.isSelected)

        XCTAssertTrue(previousDay.isHittable)
        XCTAssertEqual(previousDay.frame.width.rounded(), 44)
        XCTAssertEqual(previousDay.frame.height.rounded(), 44)
        previousDay.tap()
        XCTAssertTrue(app.staticTexts.matching(identifier: "today-date-header").firstMatch.label.contains(
            tomorrow.formatted(.dateTime.weekday(.wide).month(.wide).day())
        ))
        XCTAssertTrue(tomorrowButton.isHittable)
        XCTAssertTrue(tomorrowButton.isSelected)
    }

    @MainActor
    func testConnectedEventUsesCurrentDateAndFixtureContent() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-event"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertFalse(app.staticTexts["Calendar connected · imported events stay read-only"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["empty-day-lesson"].exists)
        XCTAssertTrue(app.otherElements["up-next-card"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Test calendar appointment", in: app).exists)
        XCTAssertFalse(app.staticTexts["The next priority activity in your day"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["today-schedule-controls"].exists)
        XCTAssertFalse(app.staticTexts["📅"].exists)
        XCTAssertFalse(app.otherElements["up-next-card"].staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "From ")
        ).firstMatch.exists)
        let attention = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Attention for ")
        ).firstMatch
        XCTAssertFalse(attention.exists)
        openUpNextDetails(in: app)
        XCTAssertTrue(attention.waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        let expectedDate = Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day())
        XCTAssertTrue(app.staticTexts.matching(identifier: "today-date-header").firstMatch.label.contains(expectedDate))
        XCTAssertFalse(app.staticTexts["Thursday, August 20"].exists)
        XCTAssertFalse(app.staticTexts["Maya"].exists)
    }

    @MainActor
    func testReferenceCalendarRoleSavesAndSurvivesRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-event"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openCalendarSetupFromToday(in: app)
        XCTAssertTrue(app.navigationBars["Calendar setup"].waitForExistence(timeout: 5))
        let referenceRole = app.buttons["calendar-role-ui-test-family-calendar-reference"]
        XCTAssertTrue(scrollUntilHittable(referenceRole, in: app))
        referenceRole.tap()
        XCTAssertEqual(referenceRole.value as? String, "Selected")

        let save = app.buttons["use-selected-calendars"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()

        XCTAssertTrue(app.navigationBars["Calendar setup"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["up-next-card"].exists)

        openCalendarSetupFromToday(in: app)
        XCTAssertTrue(referenceRole.waitForExistence(timeout: 5))
        XCTAssertEqual(referenceRole.value as? String, "Selected")
        app.buttons["Done"].tap()

        app.terminate()
        app.launchArguments = ["-uiTestCalendarFixture", "connected-event"]
        app.launch()

        XCTAssertFalse(app.otherElements["up-next-card"].exists)
        openCalendarSetupFromToday(in: app)
        XCTAssertTrue(referenceRole.waitForExistence(timeout: 5))
        XCTAssertEqual(referenceRole.value as? String, "Selected")
    }

    @MainActor
    func testReferenceCalendarRoleCanBeCanceledWithoutChangingToday() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-event"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openCalendarSetupFromToday(in: app)
        let referenceRole = app.buttons["calendar-role-ui-test-family-calendar-reference"]
        XCTAssertTrue(scrollUntilHittable(referenceRole, in: app))
        referenceRole.tap()
        app.buttons["Done"].tap()

        XCTAssertTrue(app.otherElements["up-next-card"].waitForExistence(timeout: 5))
        assertPilotCalendarStillNamed(in: app)
        XCTAssertFalse(app.staticTexts["reference-calendars-heading"].exists)

        app.terminate()
        app.launchArguments = ["-uiTestCalendarFixture", "connected-event"]
        app.launch()

        XCTAssertTrue(app.otherElements["up-next-card"].waitForExistence(timeout: 5))
        assertPilotCalendarStillNamed(in: app)
        XCTAssertFalse(app.staticTexts["reference-calendars-heading"].exists)
    }

    @MainActor
    func testUnavailableCalendarCanBeRemovedSavedAndStaysRemovedAfterRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "unavailable-calendar"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let calendarAttention = app.buttons["calendar-needs-attention"]
        XCTAssertTrue(calendarAttention.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Test calendar appointment"].exists)
        calendarAttention.tap()

        XCTAssertTrue(app.navigationBars["Calendar setup"].waitForExistence(timeout: 5))
        let removeUnavailable = app.buttons["remove-unavailable-calendars"]
        XCTAssertTrue(scrollUntilHittable(removeUnavailable, in: app))
        removeUnavailable.tap()
        XCTAssertTrue(removeUnavailable.waitForNonExistence(timeout: 5))

        let save = app.buttons["use-selected-calendars"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()

        XCTAssertTrue(app.staticTexts["Test calendar appointment"].waitForExistence(timeout: 5))
        XCTAssertTrue(calendarAttention.waitForNonExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["-uiTestCalendarFixture", "unavailable-calendar"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Test calendar appointment"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["calendar-needs-attention"].exists)
    }

    @MainActor
    func testUnavailableCalendarRemovalCanBeCanceledAndReturnsAfterRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "unavailable-calendar"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let calendarAttention = app.buttons["calendar-needs-attention"]
        XCTAssertTrue(calendarAttention.waitForExistence(timeout: 5))
        calendarAttention.tap()

        let removeUnavailable = app.buttons["remove-unavailable-calendars"]
        XCTAssertTrue(scrollUntilHittable(removeUnavailable, in: app))
        removeUnavailable.tap()
        XCTAssertTrue(removeUnavailable.waitForNonExistence(timeout: 5))
        app.buttons["Done"].tap()

        XCTAssertTrue(calendarAttention.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Test calendar appointment"].exists)

        app.terminate()
        app.launchArguments = ["-uiTestCalendarFixture", "unavailable-calendar"]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["calendar-needs-attention"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Test calendar appointment"].exists)
    }

    @MainActor
    func testChooseEmojiAndColorCanUndoWithoutChangingCalendarCopy() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-event"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openImportedAppearanceFromDetails(in: app)

        XCTAssertTrue(app.navigationBars["Appearance"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "never changes your Calendar events")
        ).firstMatch.exists)
        let soccerEmoji = app.buttons["Soccer ball emoji, suggested emoji"]
        XCTAssertTrue(scrollUntilHittable(soccerEmoji, in: app))
        soccerEmoji.tap()
        let berryColor = app.buttons["Berry color, not selected"]
        for _ in 0..<4 where !berryColor.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(berryColor.isHittable)
        berryColor.tap()
        let save = app.buttons["save-activity-appearance"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()

        // An appearance save is a simple local change: it reports through the shared
        // local Undo banner (the "Activity look updated" notice is retired).
        undoLocalChange(in: app)
        XCTAssertTrue(app.staticTexts["Test calendar appointment"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["📅"].exists)
        XCTAssertFalse(app.staticTexts["⚽️"].exists)
        assertPilotCalendarStillNamed(in: app)

        app.terminate()
        app.launchArguments = ["-uiTestCalendarFixture", "connected-event"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Test calendar appointment"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["📅"].exists)
        XCTAssertFalse(app.staticTexts["⚽️"].exists)
    }

    @MainActor
    func testChooseEmojiAndColorPersistsWithoutChangingCalendarCopy() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-event"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openImportedAppearanceFromDetails(in: app)
        let soccerEmoji = app.buttons["Soccer ball emoji, suggested emoji"]
        XCTAssertTrue(scrollUntilHittable(soccerEmoji, in: app))
        soccerEmoji.tap()
        let berryColor = app.buttons["Berry color, not selected"]
        XCTAssertTrue(scrollUntilHittable(berryColor, in: app))
        berryColor.tap()
        let save = app.buttons["save-activity-appearance"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()
        dismissLocalUndo(in: app)
        XCTAssertTrue(app.staticTexts["⚽️"].waitForExistence(timeout: 5))
        assertPilotCalendarStillNamed(in: app)

        app.terminate()
        app.launchArguments = ["-uiTestCalendarFixture", "connected-event"]
        app.launch()
        XCTAssertTrue(app.staticTexts["⚽️"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAppearanceSupportsExpandedPresetsAndCanonicalCustomHexForImportedActivities() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-event"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openImportedAppearanceFromDetails(in: app)

        let tangerine = app.buttons["Tangerine color, not selected"]
        XCTAssertTrue(scrollUntilHittable(tangerine, in: app))
        tangerine.tap()
        let hex = app.textFields["activity-appearance-hex"]
        XCTAssertTrue(scrollUntilHittable(hex, in: app))
        XCTAssertEqual(hex.value as? String, "#E9902A")

        replaceText(in: hex, with: "#a1b2c3")
        XCTAssertEqual(hex.value as? String, "#A1B2C3")
        XCTAssertTrue(element(containing: "Selected: Custom #A1B2C3", in: app).exists)
        app.buttons["save-activity-appearance"].tap()
        dismissLocalUndo(in: app)

        app.terminate()
        app.launchArguments = ["-uiTestCalendarFixture", "connected-event"]
        app.launch()
        openImportedAppearanceFromDetails(in: app)
        let reopenedHex = app.textFields["activity-appearance-hex"]
        XCTAssertTrue(scrollUntilHittable(reopenedHex, in: app))
        XCTAssertEqual(reopenedHex.value as? String, "#A1B2C3")
    }

    @MainActor
    func testMinderActivityEditorUsesDetailsAppearanceAndSynchronizesHexWithPresets() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openPersonalFocusDetailsForEditing(in: app)

        // Appearance sits inside the editor's optional-details section, whose title is
        // unread copy (DIRECTION.md content reads); wait for the controls themselves.
        let berry = app.buttons["minder-activity-preset-berry"]
        XCTAssertTrue(scrollUntilHittable(berry, in: app))
        // Checked while the presets are on screen; the lazy form drops the label once the
        // hex field below is scrolled into view.
        XCTAssertTrue(app.staticTexts["Appearance"].exists)
        berry.tap()
        let hex = app.textFields["minder-activity-hex"]
        XCTAssertTrue(scrollUntilHittable(hex, in: app))
        XCTAssertEqual(hex.value as? String, "#D15296")
        replaceText(in: hex, with: "#a1b2c3")
        XCTAssertEqual(hex.value as? String, "#A1B2C3")
        XCTAssertTrue(element(containing: "Selected: Custom #A1B2C3", in: app).exists)
    }

    @MainActor
    func testImportedAppearanceResetCancelAndConfirmedResetPersistAcrossRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = importedDetailsArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openMayaSharedDetail(in: app)
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)
        let editAppearance = app.buttons["activity-detail-edit-appearance"]
        XCTAssertTrue(scrollUntilHittable(editAppearance, in: app))
        editAppearance.tap()

        let soccerEmoji = app.buttons["Soccer ball emoji, suggested emoji"]
        XCTAssertTrue(scrollUntilHittable(soccerEmoji, in: app))
        soccerEmoji.tap()
        let tangerine = app.buttons["Tangerine color, not selected"]
        XCTAssertTrue(scrollUntilHittable(tangerine, in: app))
        tangerine.tap()
        let save = app.buttons["save-activity-appearance"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()
        dismissAppearanceUndo(in: app)

        app.terminate()
        app.launchArguments = importedDetailsArguments()
        app.launch()
        openMayaSharedDetail(in: app)
        XCTAssertTrue(scrollUntilExists(element(containing: "⚽️ Tangerine", in: app), in: app))
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)

        let reset = app.buttons["activity-detail-use-minder-defaults"]
        XCTAssertTrue(scrollUntilHittable(reset, in: app))
        XCTAssertGreaterThanOrEqual(reset.frame.height, 44)
        XCTAssertGreaterThanOrEqual(reset.frame.width, 44)
        reset.tap()
        XCTAssertTrue(app.alerts["Use Minder defaults?"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Calendar facts, Minder details, packing, completion, and other activities stay unchanged", in: app).exists)
        app.alerts["Use Minder defaults?"].buttons["Keep custom appearance"].tap()

        app.terminate()
        app.launchArguments = importedDetailsArguments()
        app.launch()
        openMayaSharedDetail(in: app)
        XCTAssertTrue(scrollUntilExists(element(containing: "⚽️ Tangerine", in: app), in: app))
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)
        let confirmedReset = app.buttons["activity-detail-use-minder-defaults"]
        XCTAssertTrue(scrollUntilHittable(confirmedReset, in: app))
        confirmedReset.tap()
        let useDefaults = app.alerts["Use Minder defaults?"].buttons["Use Minder defaults"]
        XCTAssertTrue(useDefaults.waitForExistence(timeout: 5))
        useDefaults.tap()

        dismissAppearanceUndo(in: app)

        app.terminate()
        app.launchArguments = importedDetailsArguments()
        app.launch()
        openMayaSharedDetail(in: app)
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)
        XCTAssertFalse(app.descendants(matching: .any)["activity-detail-appearance-value"].exists)
        XCTAssertFalse(app.buttons["activity-detail-use-minder-defaults"].exists)
        let finalEditAppearance = app.buttons["activity-detail-edit-appearance"]
        XCTAssertTrue(scrollUntilHittable(finalEditAppearance, in: app))
        finalEditAppearance.tap()
        XCTAssertEqual(app.textFields["activity-emoji-field"].value as? String, "🌸")
        let defaultHex = app.textFields["activity-appearance-hex"]
        XCTAssertTrue(scrollUntilHittable(defaultHex, in: app))
        XCTAssertEqual(defaultHex.value as? String, "#D15296")
    }

    @MainActor
    func testMinderOwnedAppearanceResetCancelAndConfirmedResetPersistAcrossRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openPersonalFocusDetailsForEditing(in: app)
        let tangerine = app.buttons["minder-activity-preset-tangerine"]
        XCTAssertTrue(scrollUntilHittable(tangerine, in: app))
        tangerine.tap()
        let review = app.buttons["review-activity"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        review.tap()
        let save = app.buttons["save-activity"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Done"].tap()

        relaunchMixedDay(app)
        openPersonalFocusDetail(in: app)
        XCTAssertTrue(scrollUntilExists(element(containing: "📚 Tangerine", in: app), in: app))
        assertPersonalFocusNonAppearanceFieldsAreUnchanged(in: app)

        let reset = app.buttons["activity-detail-use-minder-defaults"]
        XCTAssertTrue(scrollUntilHittable(reset, in: app))
        XCTAssertGreaterThanOrEqual(reset.frame.height, 44)
        XCTAssertGreaterThanOrEqual(reset.frame.width, 44)
        reset.tap()
        XCTAssertTrue(app.alerts["Use Minder defaults?"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "title, schedule, location, people, notes, packing, reminders, tasks, completion, and identity stay unchanged", in: app).exists)
        app.alerts["Use Minder defaults?"].buttons["Keep custom appearance"].tap()

        app.terminate()
        app.launchArguments = pilotDayArguments(mixed: true)
        app.launch()
        openPersonalFocusDetail(in: app)
        XCTAssertTrue(scrollUntilExists(element(containing: "📚 Tangerine", in: app), in: app))
        assertPersonalFocusNonAppearanceFieldsAreUnchanged(in: app)
        let confirmedReset = app.buttons["activity-detail-use-minder-defaults"]
        XCTAssertTrue(scrollUntilHittable(confirmedReset, in: app))
        confirmedReset.tap()
        let useDefaults = app.alerts["Use Minder defaults?"].buttons["Use Minder defaults"]
        XCTAssertTrue(useDefaults.waitForExistence(timeout: 5))
        useDefaults.tap()

        dismissAppearanceUndo(in: app)

        app.terminate()
        app.launchArguments = pilotDayArguments(mixed: true)
        app.launch()
        openPersonalFocusDetail(in: app)
        assertPersonalFocusNonAppearanceFieldsAreUnchanged(in: app)
        XCTAssertTrue(scrollUntilExists(element(containing: "✨ Lavender", in: app), in: app))
        XCTAssertFalse(app.buttons["activity-detail-use-minder-defaults"].exists)
    }

    @MainActor
    func testSharedActivityDetailSeparatesImportedAndMinderAuthority() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let importedDetails = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "activity-details-calendar-maya-gymnastics-"
        )).firstMatch
        XCTAssertTrue(scrollUntilExists(importedDetails, in: app))
        importedDetails.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Calendar · read-only"].exists)
        XCTAssertTrue(app.staticTexts["Editable in Minder"].exists)
        XCTAssertTrue(scrollUntilExists(app.buttons["activity-detail-edit-details"], in: app))
        app.buttons["Close"].tap()

        let minderDetails = app.buttons["activity-details-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        XCTAssertTrue(minderDetails.waitForExistence(timeout: 5))
        minderDetails.tap()
        XCTAssertTrue(app.staticTexts["In Minder · editable"].exists)
        XCTAssertTrue(element(containing: "Finish the reading notes", in: app).exists)
        XCTAssertTrue(element(containing: "Notebook", in: app).exists)
        XCTAssertTrue(element(containing: "Review chapter three", in: app).exists)
    }

    @MainActor
    func testDetailCompletionPersistsAcrossRelaunchAndCanBeReopened() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let detailsIdentifier = "activity-details-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"
        let details = app.buttons[detailsIdentifier]
        XCTAssertTrue(scrollUntilExists(details, in: app))
        details.tap()

        let completion = app.buttons["activity-detail-toggle-completion"]
        XCTAssertTrue(scrollUntilHittable(completion, in: app))
        XCTAssertEqual(completion.label, "Mark activity complete")
        completion.tap()
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)
        let cardCompletion = app.buttons[
            "activity-completion-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"
        ]
        XCTAssertTrue(cardCompletion.waitForExistence(timeout: 5))
        XCTAssertEqual(cardCompletion.value as? String, "Completed")

        relaunchMixedDay(app)
        XCTAssertTrue(cardCompletion.waitForExistence(timeout: 5))
        XCTAssertEqual(cardCompletion.value as? String, "Completed")
        let relaunchedDetails = app.buttons[detailsIdentifier]
        XCTAssertTrue(scrollUntilExists(relaunchedDetails, in: app))
        relaunchedDetails.tap()
        XCTAssertTrue(scrollUntilHittable(app.buttons["activity-detail-toggle-completion"], in: app))
        XCTAssertEqual(app.buttons["activity-detail-toggle-completion"].label, "Mark activity not complete")
    }

    @MainActor
    func testMinderActivityCanEditReviewSaveAndPersist() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openPersonalFocusDetailsForEditing(in: app)
        let title = app.textFields["activity-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        replaceText(in: title, with: "Personal focus updated")
        let review = app.buttons["review-activity"]
        XCTAssertTrue(review.isHittable)
        review.tap()

        XCTAssertTrue(element(containing: "Harper", in: app).exists)
        XCTAssertTrue(scrollUntilExists(element(containing: "Finish the reading notes", in: app), in: app))
        XCTAssertTrue(scrollUntilExists(element(containing: "Notebook", in: app), in: app))
        XCTAssertTrue(scrollUntilExists(element(containing: "Send the outline", in: app), in: app))
        XCTAssertTrue(scrollUntilExists(element(containing: "Review chapter three", in: app), in: app))
        let save = app.buttons["save-activity"]
        XCTAssertTrue(save.isHittable)
        // The review lists included details directly (53d5de5a). This activity fills every
        // optional kind, so none may be reported as not added.
        XCTAssertFalse(
            app.descendants(matching: .any)["activity-review-absent-optional-details"].exists,
            "Every optional detail on this activity is included."
        )
        save.tap()

        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Personal focus updated", in: app).exists)
        app.alerts["Minder updated"].buttons["Done"].tap()

        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = pilotDayArguments(mixed: true)
        relaunched.launch()
        for _ in 0..<6 { relaunched.swipeDown() }
        XCTAssertTrue(scrollUntilExists(relaunched.staticTexts["Personal focus updated"], in: relaunched))

        openPersonalFocusDetailsForEditing(in: relaunched)
        replaceText(in: relaunched.textFields["activity-title"], with: "Unsaved draft")
        relaunched.buttons["Cancel"].tap()
        XCTAssertTrue(relaunched.buttons["Discard changes"].waitForExistence(timeout: 5))
        relaunched.buttons["Discard changes"].tap()
        XCTAssertTrue(scrollUntilExists(relaunched.staticTexts["Personal focus updated"], in: relaunched))
        XCTAssertFalse(relaunched.staticTexts["Unsaved draft"].exists)
    }

    @MainActor
    func testMinderActivityCreateCancelAndSavePersistAcrossRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        tapAddActivity(in: app)
        let title = app.textFields["activity-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        replaceText(in: title, with: "Canceled activity")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
        app.buttons["Discard changes"].tap()
        XCTAssertFalse(app.staticTexts["Canceled activity"].exists)

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        XCTAssertFalse(app.staticTexts["Canceled activity"].waitForExistence(timeout: 2))

        tapAddActivity(in: app)
        let savedTitle = app.textFields["activity-title"]
        XCTAssertTrue(savedTitle.waitForExistence(timeout: 5))
        replaceText(in: savedTitle, with: "Workflow activity")
        XCTAssertTrue(app.buttons["review-activity"].isHittable)
        app.buttons["review-activity"].tap()
        XCTAssertTrue(app.buttons["save-activity"].isHittable)
        XCTAssertEqual(
            app.staticTexts["activity-review-save-effect"].label,
            "Choosing Save activity will save this activity in Minder. Calendar stays unchanged."
        )
        app.buttons["save-activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Workflow activity", in: app).exists)
        app.alerts["Minder updated"].buttons["Done"].tap()

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        returnToTop(in: app)
        openEarlierActivitiesIfNeeded(in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Workflow activity"], in: app))
        XCTAssertFalse(app.staticTexts["Canceled activity"].exists)
    }

    @MainActor
    func testUnscheduledActivityCreateDiscardRescheduleCancelAndSavePersistAcrossRelaunch() throws {
        let savedTitle = "Unscheduled lifecycle activity"
        let discardedTitle = "Discarded unscheduled activity"
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        tapAddActivity(in: app)
        let discardedTitleField = app.textFields["activity-title"]
        XCTAssertTrue(discardedTitleField.waitForExistence(timeout: 5))
        replaceText(in: discardedTitleField, with: discardedTitle)
        selectScheduleKind("Unscheduled", in: app)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
        app.buttons["Discard changes"].tap()
        XCTAssertFalse(app.staticTexts[discardedTitle].exists)

        tapAddActivity(in: app)
        let savedTitleField = app.textFields["activity-title"]
        XCTAssertTrue(savedTitleField.waitForExistence(timeout: 5))
        replaceText(in: savedTitleField, with: savedTitle)
        selectScheduleKind("Unscheduled", in: app)
        app.buttons["review-activity"].tap()
        XCTAssertEqual(app.staticTexts["activity-review-schedule"].label, "Unscheduled")
        app.buttons["save-activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Done"].tap()
        XCTAssertTrue(scrollUntilExists(app.staticTexts["unscheduled-section"], in: app))
        XCTAssertTrue(scrollUntilExists(app.staticTexts[savedTitle], in: app))

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        returnToTop(in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["unscheduled-section"], in: app))
        XCTAssertTrue(scrollUntilExists(app.staticTexts[savedTitle], in: app))
        XCTAssertFalse(app.staticTexts[discardedTitle].exists)

        let details = app.buttons["Open details for \(savedTitle)"]
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        XCTAssertTrue(app.buttons["activity-detail-edit-details"].waitForExistence(timeout: 5))
        app.buttons["activity-detail-edit-details"].tap()
        selectScheduleKind("Date and time", in: app)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Discard changes"].waitForExistence(timeout: 5))
        app.buttons["Discard changes"].tap()

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        returnToTop(in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts["unscheduled-section"], in: app))
        XCTAssertTrue(scrollUntilExists(app.staticTexts[savedTitle], in: app))

        returnToTop(in: app)
        tapNextDay(in: app)
        XCTAssertTrue(app.staticTexts["today-date-header"].firstMatch.label.contains("August 21"))
        let rescheduleDetails = app.buttons["Open details for \(savedTitle)"]
        XCTAssertTrue(scrollUntilHittable(rescheduleDetails, in: app))
        rescheduleDetails.tap()
        app.buttons["activity-detail-edit-details"].tap()
        selectScheduleKind("Date and time", in: app)
        app.buttons["review-activity"].tap()
        XCTAssertFalse(app.staticTexts["activity-review-schedule"].label.contains("Unscheduled"))
        app.buttons["save-activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Done"].tap()
        XCTAssertFalse(app.staticTexts["unscheduled-section"].exists)
        XCTAssertTrue(scrollUntilExists(app.staticTexts[savedTitle], in: app))

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        returnToTop(in: app)
        tapNextDay(in: app)
        XCTAssertTrue(scrollUntilExists(app.staticTexts[savedTitle], in: app))
        XCTAssertFalse(app.staticTexts["unscheduled-section"].exists)
        app.buttons["previous-day"].tap()
        XCTAssertFalse(app.staticTexts[savedTitle].waitForExistence(timeout: 2))
    }

    @MainActor
    func testTaskStaysInItsOwnUntimedTodaySectionAcrossRelaunch() throws {
        let title = "Return library books"
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let completedActivity = app.buttons[
            "activity-completion-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"
        ]
        XCTAssertTrue(completedActivity.waitForExistence(timeout: 5))
        XCTAssertEqual(completedActivity.value as? String, "Not completed")
        completedActivity.tap()
        XCTAssertEqual(completedActivity.value as? String, "Completed")
        dismissLocalUndo(in: app)

        returnToTop(in: app)
        let addTask = app.buttons["add-task-header"]
        XCTAssertTrue(scrollUntilHittable(addTask, in: app))
        addTask.tap()
        let titleField = app.textFields["activity-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        replaceText(in: titleField, with: title)
        XCTAssertTrue(app.buttons["review-activity"].isHittable)
        app.buttons["review-activity"].tap()
        XCTAssertEqual(app.staticTexts["activity-review-schedule"].label, "No date or time")
        XCTAssertEqual(
            app.staticTexts["activity-review-save-effect"].label,
            "Choosing Save task will save this task in Minder. Calendar stays unchanged."
        )
        app.buttons["save-activity"].tap()
        let saved = app.alerts["Minder updated"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.buttons["Done"].tap()
        XCTAssertTrue(scrollUntilExists(app.staticTexts["tasks-section"], in: app, maxSwipes: 12))
        XCTAssertTrue(scrollUntilExists(app.staticTexts[title], in: app, maxSwipes: 12))

        app.terminate()
        app.launchArguments = pilotDayArguments(mixed: true)
        app.launch()
        returnToTop(in: app)
        XCTAssertEqual(completedActivity.value as? String, "Completed")
        XCTAssertTrue(scrollUntilExists(app.staticTexts["tasks-section"], in: app, maxSwipes: 12))
        XCTAssertTrue(scrollUntilExists(app.staticTexts[title], in: app, maxSwipes: 12))

        let details = app.buttons["Open details for \(title)"]
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        XCTAssertTrue(app.navigationBars["Task details"].waitForExistence(timeout: 5))
        let detailCompletion = app.buttons["activity-detail-toggle-completion"]
        XCTAssertTrue(scrollUntilHittable(detailCompletion, in: app))
        XCTAssertEqual(detailCompletion.label, "Mark task complete")
        let editDetails = app.buttons["activity-detail-edit-details"]
        XCTAssertTrue(scrollUntilHittable(editDetails, in: app))
        XCTAssertEqual(editDetails.label, "Edit task")
        XCTAssertFalse(
            app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@", "activity-detail-attention-")
            ).firstMatch.exists,
            "An untimed task must not expose Today attention that cannot hide or restore it."
        )

        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()

        let manageTask = app.buttons.matching(
            NSPredicate(format: "label == %@", "Manage task \(title)")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(manageTask, in: app))
        manageTask.tap()
        XCTAssertTrue(app.buttons["Duplicate task"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Delete task"].exists)
        XCTAssertFalse(app.buttons["Duplicate activity"].exists)
        XCTAssertFalse(app.buttons["Delete activity"].exists)
    }

    @MainActor
    func testStaleAttentionUndoRefusesAfterActivityBecomesTaskAndPersists() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openPersonalFocusDetail(in: app)
        let attention = app.descendants(matching: .any)[
            "activity-detail-attention-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"
        ]
        XCTAssertTrue(scrollUntilHittable(attention, in: app))
        attention.tap()
        let informational = app.buttons[attentionChoiceIdentifier(for: "Informational")]
        XCTAssertTrue(informational.waitForExistence(timeout: 5))
        informational.tap()
        let staleUndo = app.otherElements["local-undo-banner"]
        // The detail sheet stays open, so the banner is not yet tappable. Its
        // presence is the old Undo we will exercise after saving the newer edit.
        XCTAssertTrue(staleUndo.waitForExistence(timeout: 5))

        let edit = app.buttons["activity-detail-edit-details"]
        XCTAssertTrue(scrollUntilHittable(edit, in: app))
        edit.tap()
        XCTAssertTrue(app.navigationBars["Edit activity"].waitForExistence(timeout: 5))
        selectScheduleKind("Task (no time)", in: app)
        app.buttons["review-activity"].tap()
        XCTAssertEqual(app.staticTexts["activity-review-schedule"].label, "No date or time")
        let save = app.buttons["save-activity"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()
        let saved = app.alerts["Minder updated"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.buttons["Done"].tap()

        XCTAssertTrue(app.staticTexts["tasks-section"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Personal focus time"], in: app))
        XCTAssertTrue(staleUndo.waitForExistence(timeout: 5))
        app.buttons["local-undo-action"].tap()

        let refusalQuery = app.alerts.matching(identifier: "Minder couldn’t make that change")
        XCTAssertTrue(waitForCount(1, in: refusalQuery, timeout: 5))
        let refusal = refusalQuery.firstMatch
        let refusalDoneQuery = refusal.buttons.matching(identifier: "Done")
        XCTAssertTrue(waitForCount(1, in: refusalDoneQuery, timeout: 5))
        let refusalDone = refusalDoneQuery.firstMatch
        XCTAssertTrue(refusal.staticTexts[
            "That item’s attention changed after this Undo was offered. Nothing was changed."
        ].exists)
        refusalDone.tap()
        dismissLocalUndo(in: app)

        app.terminate()
        app.launchArguments = pilotDayArguments(mixed: true)
        app.launch()
        returnToTop(in: app)
        XCTAssertTrue(app.staticTexts["tasks-section"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollUntilExists(app.staticTexts["Personal focus time"], in: app))
        let details = app.buttons["Open details for Personal focus time"]
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        XCTAssertTrue(app.navigationBars["Task details"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons[
            "activity-detail-attention-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"
        ].exists)
    }

    @MainActor
    func testMixedPilotTravelMapPlaceControlNamesItsAction() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        XCTAssertFalse(app.otherElements["up-next-card"].buttons["travel-choose-map-place"].exists)
        openUpNextDetails(in: app)
        let chooseMapPlace = app.buttons["review-calendar-location"]
        XCTAssertTrue(scrollUntilHittable(chooseMapPlace, in: app))
        XCTAssertEqual(chooseMapPlace.label, "Choose map place")
        app.buttons["Close"].tap()

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Mixed pilot map-place action"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testManualTravelOnlyConfirmsWhenTheDraftChanged() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        tapAddActivity(in: app)
        XCTAssertTrue(app.buttons["start-manual-travel"].waitForExistence(timeout: 5))
        app.buttons["start-manual-travel"].tap()
        XCTAssertTrue(app.navigationBars["Paste travel confirmation"].waitForExistence(timeout: 5))

        app.buttons["cancel-manual-travel"].tap()
        XCTAssertFalse(app.navigationBars["Paste travel confirmation"].waitForExistence(timeout: 2))

        tapAddActivity(in: app)
        app.buttons["start-manual-travel"].tap()
        let confirmation = app.textFields["manual-travel-confirmation"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        confirmation.typeText("United Flight UA 661 ORD to EWR")

        app.buttons["cancel-manual-travel"].tap()
        XCTAssertTrue(app.staticTexts["Discard travel confirmation?"].waitForExistence(timeout: 5))
        app.buttons["Discard travel confirmation"].tap()
        XCTAssertFalse(app.navigationBars["Paste travel confirmation"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testManualTravelBackConfirmsOnlyEditedReviewFields() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        tapAddActivity(in: app)
        app.buttons["start-manual-travel"].tap()
        let confirmation = app.textFields["manual-travel-confirmation"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        confirmation.typeText("United Flight UA 661 ORD to EWR Aug 26, 2026 9:00 AM to Aug 26, 2026 12:15 PM")
        app.buttons["review-manual-travel"].tap()
        XCTAssertTrue(app.navigationBars["Review travel details"].waitForExistence(timeout: 5))

        let title = app.textFields["manual-travel-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        replaceText(in: title, with: "Corrected flight title")
        app.buttons["back-manual-travel"].tap()
        XCTAssertTrue(app.staticTexts["Discard reviewed changes?"].waitForExistence(timeout: 5))
        app.buttons["Discard reviewed changes"].tap()
        XCTAssertTrue(app.navigationBars["Paste travel confirmation"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testUnscheduledActivityCanBeRescheduledAllDayWithAValidRange() throws {
        let title = "All-day unscheduled reschedule"
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        tapAddActivity(in: app)
        let titleField = app.textFields["activity-title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        replaceText(in: titleField, with: title)
        selectScheduleKind("Unscheduled", in: app)
        app.buttons["review-activity"].tap()
        app.buttons["save-activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Done"].tap()

        let details = app.buttons["Open details for \(title)"]
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        app.buttons["activity-detail-edit-details"].tap()
        selectScheduleKind("All day", in: app)
        app.buttons["review-activity"].tap()
        XCTAssertTrue(app.staticTexts["activity-review-schedule"].label.contains("All day"))
        app.buttons["save-activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Done"].tap()
        XCTAssertTrue(scrollUntilExists(app.staticTexts[title], in: app))
        XCTAssertFalse(app.staticTexts["unscheduled-section"].exists)
    }

    @MainActor
    func testMinderActivityDuplicateDeleteCancelUndoAndPersistAcrossRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let personalManageButtons = manageButtons(for: "Personal focus time", in: app)
        XCTAssertTrue(waitForCount(1, in: personalManageButtons))
        openManage(for: "Personal focus time", in: app)
        XCTAssertTrue(app.buttons["Duplicate activity"].waitForExistence(timeout: 5))
        app.buttons["Duplicate activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Personal focus time duplicated in Minder.", in: app).exists)
        app.alerts["Minder updated"].buttons["Done"].tap()
        XCTAssertTrue(waitForCount(2, in: personalManageButtons))

        relaunchMixedDay(app)
        XCTAssertTrue(waitForCount(2, in: manageButtons(for: "Personal focus time", in: app)))

        openManage(
            for: "Personal focus time",
            excludingIdentifier: "activity-options-A2D7D72E-8121-4A1B-A97A-BD8260F60210",
            in: app
        )
        app.buttons["Delete activity"].tap()
        XCTAssertTrue(app.alerts["Delete this activity?"].waitForExistence(timeout: 5))
        app.alerts["Delete this activity?"].buttons["Cancel"].tap()
        XCTAssertTrue(waitForCount(2, in: manageButtons(for: "Personal focus time", in: app)))

        relaunchMixedDay(app)
        XCTAssertTrue(waitForCount(2, in: manageButtons(for: "Personal focus time", in: app)))
        openManage(
            for: "Personal focus time",
            excludingIdentifier: "activity-options-A2D7D72E-8121-4A1B-A97A-BD8260F60210",
            in: app
        )
        app.buttons["Delete activity"].tap()
        app.alerts["Delete this activity?"].buttons["Delete activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Undo"].tap()
        if app.alerts["Minder updated"].exists {
            app.alerts["Minder updated"].buttons["Done"].tap()
        }
        XCTAssertTrue(waitForCount(2, in: manageButtons(for: "Personal focus time", in: app)))

        relaunchMixedDay(app)
        XCTAssertTrue(waitForCount(2, in: manageButtons(for: "Personal focus time", in: app)))
        openManage(
            for: "Personal focus time",
            excludingIdentifier: "activity-options-A2D7D72E-8121-4A1B-A97A-BD8260F60210",
            in: app
        )
        app.buttons["Delete activity"].tap()
        app.alerts["Delete this activity?"].buttons["Delete activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
        app.alerts["Minder updated"].buttons["Done"].tap()
        XCTAssertTrue(waitForCount(1, in: manageButtons(for: "Personal focus time", in: app)))

        relaunchMixedDay(app)
        XCTAssertTrue(waitForCount(1, in: manageButtons(for: "Personal focus time", in: app)))
    }

    @MainActor
    func testMinderActivityReviewAndSaveStayReachableAtAccessibilityTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true) + [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraLarge"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openPersonalFocusDetailsForEditing(in: app, scrollingToDetails: true)
        let review = app.buttons["review-activity"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        XCTAssertTrue(app.frame.intersects(review.frame))
        review.tap()

        let save = app.buttons["save-activity"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        XCTAssertTrue(app.frame.intersects(save.frame))
        save.tap()

        let saved = app.alerts["Minder updated"]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Personal focus time", in: app).exists)
        saved.buttons["Done"].tap()
    }

    @MainActor
    func testImportedDetailUndoPreservesPackedState() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        let details = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "activity-details-calendar-maya-gymnastics-"
        )).firstMatch
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        let packing = app.buttons["activity-detail-packing-Leotard"]
        XCTAssertTrue(scrollUntilHittable(packing, in: app))
        packing.tap()
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)
        // Details stays open with its own Undo; packing no longer closes the sheet.
        XCTAssertTrue(app.navigationBars["Activity details"].exists)
        XCTAssertTrue(scrollUntilHittable(app.buttons["activity-detail-edit-details"], in: app))
        app.buttons["activity-detail-edit-details"].tap()

        let field = app.textFields["minder-detail-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Use the east entrance")
        let review = app.buttons["review-minder-detail"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        review.tap()
        let save = app.buttons["save-to-minder"]
        XCTAssertTrue(scrollUntilHittable(save, in: app))
        save.tap()
        XCTAssertTrue(app.otherElements["minder-save-notice"].waitForExistence(timeout: 5))
        app.otherElements["minder-save-notice"].buttons["Undo"].tap()

        XCTAssertTrue(scrollUntilExists(details, in: app))
        details.tap()
        let restoredPacking = app.buttons["activity-detail-packing-Leotard"]
        XCTAssertTrue(scrollUntilHittable(restoredPacking, in: app))
        XCTAssertEqual(restoredPacking.value as? String, "Packed")
    }

    @MainActor
    func testImportedStructuredDetailsReviewBackSaveAndPersist() throws {
        let app = XCUIApplication()
        app.launchArguments = importedDetailsArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openMayaSharedDetail(in: app)
        XCTAssertTrue(scrollUntilExists(element(containing: "Bring the signed waiver.", in: app), in: app))
        XCTAssertTrue(scrollUntilHittable(app.buttons["activity-detail-edit-details"], in: app))
        app.buttons["activity-detail-edit-details"].tap()

        XCTAssertTrue(app.staticTexts["Editable in Minder"].waitForExistence(timeout: 5))
        // That arrival instructions are optional is proven by behavior in
        // testMinderDetailsRequiresAtLeastOneLocalDetail; its helper copy was removed (598b323a).
        let arrival = app.descendants(matching: .any)["minder-detail-field"]
        XCTAssertTrue(scrollUntilHittable(arrival, in: app))
        placeCursor(atEndOf: arrival)
        arrival.typeText(" Please arrive at 3:30.")
        let people = app.descendants(matching: .any)["minder-people-field"]
        XCTAssertTrue(scrollUntilHittable(people, in: app))
        people.tap()
        people.typeText(", Jordan")

        let review = app.buttons["review-minder-detail"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        review.tap()
        XCTAssertTrue(app.navigationBars["Review details"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["reviewed-minder-detail"].label, "Arrival instructions, Use the side entrance by Studio B. Please arrive at 3:30.")
        XCTAssertTrue(app.staticTexts["reviewed-minder-people"].label.contains("Maya"))
        XCTAssertTrue(app.staticTexts["reviewed-minder-people"].label.contains("Jordan"))

        app.buttons["Back to edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit Minder details"].waitForExistence(timeout: 5))
        let correctedArrival = app.textFields["minder-detail-field"]
        let editorForm = app.collectionViews.firstMatch
        for _ in 0..<6 where !correctedArrival.isHittable {
            editorForm.swipeDown()
        }
        XCTAssertTrue(correctedArrival.isHittable)
        placeCursor(atEndOf: correctedArrival)
        correctedArrival.typeText(" Promptly.")
        let reviewAgain = app.buttons["review-minder-detail"]
        XCTAssertTrue(scrollUntilHittable(reviewAgain, in: app))
        reviewAgain.tap()
        XCTAssertEqual(app.staticTexts["reviewed-minder-detail"].label, "Arrival instructions, Use the side entrance by Studio B. Please arrive at 3:30. Promptly.")
        app.buttons["save-to-minder"].tap()
        XCTAssertTrue(app.otherElements["minder-save-notice"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = importedDetailsArguments()
        app.launch()
        openMayaSharedDetail(in: app)
        XCTAssertTrue(scrollUntilExists(element(containing: "Use the side entrance by Studio B. Please arrive at 3:30. Promptly.", in: app), in: app))
    }

    @MainActor
    func testImportedStructuredDetailsRemovalPreservesPackingAndCanUndo() throws {
        let app = XCUIApplication()
        app.launchArguments = importedDetailsArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openMayaSharedDetail(in: app)
        let packing = app.buttons["activity-detail-packing-Leotard"]
        XCTAssertTrue(scrollUntilHittable(packing, in: app))
        packing.tap()
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)

        openMayaSharedDetail(in: app)
        XCTAssertTrue(scrollUntilHittable(app.buttons["activity-detail-remove-details"], in: app))
        app.buttons["activity-detail-remove-details"].tap()
        XCTAssertTrue(app.alerts["Remove Minder details?"].waitForExistence(timeout: 5))
        let confirmationMessage = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Packing and completion stay saved")
        ).firstMatch
        XCTAssertTrue(confirmationMessage.exists)
        app.alerts["Remove Minder details?"].buttons["Cancel"].tap()

        openMayaSharedDetail(in: app)
        XCTAssertTrue(scrollUntilExists(element(containing: "Bring the signed waiver.", in: app), in: app))
        XCTAssertTrue(scrollUntilHittable(app.buttons["activity-detail-remove-details"], in: app))
        app.buttons["activity-detail-remove-details"].tap()
        XCTAssertTrue(app.alerts["Remove Minder details?"].waitForExistence(timeout: 5))
        app.alerts["Remove Minder details?"].buttons["Remove details"].tap()
        XCTAssertTrue(app.otherElements["minder-save-notice"].waitForExistence(timeout: 5))

        openMayaSharedDetail(in: app)
        let retainedPacking = app.buttons["activity-detail-packing-Leotard"]
        XCTAssertTrue(scrollUntilHittable(retainedPacking, in: app))
        XCTAssertEqual(retainedPacking.value as? String, "Packed")
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        app.otherElements["minder-save-notice"].buttons["Undo"].tap()

        openMayaSharedDetail(in: app)
        // Restored details sit lower in the Details list; scroll to each.
        for restored in [
            "Use the side entrance by Studio B.",
            "Coach Renee",
            "Bring the signed waiver.",
            "Leave at 3:25 PM.",
            "Check in at the front desk.",
        ] {
            XCTAssertTrue(scrollUntilExists(element(containing: restored, in: app), in: app), "Undo must restore \(restored)")
        }
        let restoredPacking = app.buttons["activity-detail-packing-Leotard"]
        XCTAssertTrue(scrollUntilHittable(restoredPacking, in: app))
        XCTAssertEqual(restoredPacking.value as? String, "Packed")
    }

    @MainActor
    func testStaleMinderDetailUndoRefusesAfterNewerPackingChange() throws {
        let app = XCUIApplication()
        app.launchArguments = importedDetailsArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openMayaSharedDetail(in: app)
        XCTAssertTrue(scrollUntilHittable(app.buttons["activity-detail-remove-details"], in: app))
        app.buttons["activity-detail-remove-details"].tap()
        XCTAssertTrue(app.alerts["Remove Minder details?"].waitForExistence(timeout: 5))
        app.alerts["Remove Minder details?"].buttons["Remove details"].tap()
        let oldNotice = app.otherElements["minder-save-notice"]
        XCTAssertTrue(oldNotice.waitForExistence(timeout: 5))

        openMayaSharedDetail(in: app)
        let packing = app.buttons["activity-detail-packing-Leotard"]
        XCTAssertTrue(scrollUntilHittable(packing, in: app))
        XCTAssertEqual(packing.value as? String, "Not packed")
        packing.tap()
        XCTAssertEqual(packing.value as? String, "Packed")
        app.buttons["Close"].tap()
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)

        oldNotice.buttons["Undo"].tap()
        let refusal = app.alerts["Minder couldn’t make that change"]
        XCTAssertTrue(refusal.waitForExistence(timeout: 5))
        refusal.buttons["Done"].tap()

        openMayaSharedDetail(in: app)
        XCTAssertFalse(element(containing: "Use the side entrance by Studio B.", in: app).exists)
        XCTAssertTrue(scrollUntilHittable(packing, in: app))
        XCTAssertEqual(packing.value as? String, "Packed")
    }

    private func addMinderDetail(_ detail: String, in app: XCUIApplication) {
        let addButton = revealedMinderDetailsButton(for: "maya-gymnastics", in: app)
        XCTAssertTrue(scrollUntilExists(addButton, in: app))
        addButton.tap()

        let field = app.textFields["minder-detail-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(detail)
        let review = app.buttons["review-minder-detail"]
        XCTAssertTrue(scrollUntilHittable(review, in: app))
        review.tap()
        XCTAssertTrue(app.buttons["save-to-minder"].waitForExistence(timeout: 5))
        app.buttons["save-to-minder"].tap()
        XCTAssertTrue(app.otherElements["minder-save-notice"].waitForExistence(timeout: 5))
        assertMayaSavedDetail(detail, isShown: true, in: app)
    }

    /// Saved Minder details live in Activity details, not on the Today card (card refit,
    /// 2026-09-23). Opens Details, scrolls its list for the detail, then returns to Today.
    private func assertMayaSavedDetail(_ detail: String, isShown: Bool, in app: XCUIApplication) {
        openMayaSharedDetail(in: app)
        let text = element(containing: detail, in: app)
        if isShown {
            XCTAssertTrue(scrollUntilExists(text, in: app), "Details must show the saved detail \(detail).")
        } else {
            _ = scrollUntilExists(text, in: app)
            XCTAssertFalse(text.exists, "Details must not show the removed detail \(detail).")
        }
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForNonExistence(timeout: 5))
    }

    private func importedDetailsArguments(reset: Bool = false) -> [String] {
        var arguments = ["-uiTestPilotDay", "-uiTestCalendarFixture", "no-access", "-uiTestImportedDetails"]
        if reset { arguments.insert("-resetPilotData", at: 0) }
        return arguments
    }

    private func openMayaSharedDetail(in app: XCUIApplication) {
        // Packing and other local changes keep Details open with its own Undo, so the
        // sheet may already be showing this activity.
        if app.navigationBars["Activity details"].exists, element(containing: "Gymnastics", in: app).exists {
            return
        }
        let details = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@",
            "activity-details-calendar-maya-gymnastics-"
        )).firstMatch
        // A save notice or Undo banner floats over Today. Tapping a card beneath it
        // lands on the banner instead (it once undid a removal), so start from the top
        // and refuse to tap through an overlay.
        let overlays = [app.otherElements["minder-save-notice"], app.otherElements["local-undo-banner"]]
        func isCovered() -> Bool { overlays.contains { $0.exists && $0.frame.intersects(details.frame) } }
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        // The banners sit at the bottom, so move a covered card up and away from them.
        for _ in 0..<3 where isCovered() {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(details.isHittable)
        XCTAssertFalse(isCovered(), "A banner covers the Details button.")
        details.tap()
        let navigationBar = app.navigationBars["Activity details"]
        if !navigationBar.waitForExistence(timeout: 2) {
            XCTAssertTrue(scrollUntilHittable(details, in: app))
            details.tap()
        }
        XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
    }

    private func openPersonalFocusDetailsForEditing(
        in app: XCUIApplication,
        scrollingToDetails: Bool = false
    ) {
        let details = app.otherElements["right-now-card"].buttons["activity-details-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        let detailsReached = scrollingToDetails
            ? scrollUntilHittable(details, in: app)
            : returnToTop(in: app, until: details)
        XCTAssertTrue(detailsReached)
        if scrollingToDetails {
            XCTAssertTrue(app.frame.intersects(details.frame))
        }
        openPersonalFocusDetail(in: app)
        let edit = app.buttons["activity-detail-edit-details"]
        XCTAssertTrue(scrollUntilHittable(edit, in: app))
        edit.tap()
        XCTAssertTrue(app.navigationBars["Edit activity"].waitForExistence(timeout: 5))
    }

    private func openPersonalFocusDetail(in app: XCUIApplication) {
        let details = app.buttons["activity-details-minder-A2D7D72E-8121-4A1B-A97A-BD8260F60210"]
        if details.exists && !app.frame.intersects(details.frame) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        let navigationBar = app.navigationBars["Activity details"]
        if !navigationBar.waitForExistence(timeout: 2) {
            XCTAssertTrue(scrollUntilHittable(details, in: app))
            details.tap()
        }
        XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
    }

    private func assertMayaNonAppearanceFieldsAreUnchanged(in app: XCUIApplication) {
        returnActivityDetailToTop(in: app)
        XCTAssertFalse(
            app.buttons["activity-detail-toggle-completion"].exists,
            "Imported Calendar events have no completion action"
        )
        for value in [
            "Gymnastics",
            "Westside Gymnastics",
            "Synthetic family calendar",
            "Use the side entrance by Studio B.",
            "Coach Renee",
            "Bring the signed waiver.",
            "Leave at 3:25 PM.",
            "Check in at the front desk.",
        ] {
            XCTAssertTrue(
                scrollUntilExists(element(containing: value, in: app), in: app),
                "Missing imported detail: \(value)"
            )
        }
        let packing = app.buttons["activity-detail-packing-Leotard"]
        XCTAssertTrue(scrollUntilExistsSlowly(packing, in: app))
        XCTAssertEqual(packing.value as? String, "Not packed")
    }

    private func assertPersonalFocusNonAppearanceFieldsAreUnchanged(in app: XCUIApplication) {
        returnActivityDetailToTop(in: app)
        let completion = app.buttons["activity-detail-toggle-completion"]
        XCTAssertTrue(scrollUntilExists(completion, in: app))
        XCTAssertTrue(completion.label.contains("Mark activity complete"))
        XCTAssertTrue(app.descendants(matching: .any)["activity-detail-header-minder:A2D7D72E-8121-4A1B-A97A-BD8260F60210"].exists)
        for value in [
            "Personal focus time",
            "Harper",
            "Finish the reading notes",
            "Send the outline",
            "Review chapter three",
            "Library",
        ] {
            XCTAssertTrue(
                scrollUntilExistsSlowly(element(containing: value, in: app), in: app),
                "Missing Minder-owned detail: \(value)"
            )
        }
        let packing = app.buttons["activity-detail-packing-Notebook"]
        XCTAssertTrue(scrollUntilExistsSlowly(packing, in: app))
        XCTAssertEqual(packing.value as? String, "Not packed")
    }

    @MainActor
    private func openManage(
        for title: String,
        excludingIdentifier: String? = nil,
        in app: XCUIApplication
    ) {
        returnToTop(in: app)
        var matches = manageButtons(for: title, in: app)
        if let excludingIdentifier {
            matches = matches.matching(NSPredicate(format: "identifier != %@", excludingIdentifier))
        }
        let manage = matches.firstMatch
        XCTAssertTrue(scrollUntilHittable(manage, in: app))
        manage.tap()
    }

    @MainActor
    private func openEarlierActivitiesIfNeeded(in app: XCUIApplication) {
        let earlier = app.buttons["Earlier"]
        guard scrollUntilHittable(earlier, in: app) else { return }
        earlier.tap()
    }

    private func manageButtons(for title: String, in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(
            NSPredicate(format: "label == %@", "Manage activity \(title)")
        )
    }

    @MainActor
    private func relaunchMixedDay(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments = pilotDayArguments(mixed: true)
        app.launch()
        returnToTop(in: app)
    }

    @MainActor
    private func relaunchRoutineDay(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments = routineDayArguments()
        app.launch()
        returnToTop(in: app)
    }

    @MainActor
    private func returnToTop(in app: XCUIApplication) {
        for _ in 0..<6 { app.swipeDown() }
    }

    @MainActor
    private func waitForCount(
        _ expectedCount: Int,
        in query: XCUIElementQuery,
        timeout: TimeInterval = 5
    ) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            if query.count == expectedCount { return true }
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.1))
        } while Date.now < deadline
        return query.count == expectedCount
    }

    private func minderButton(prefix: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", prefix)
        ).firstMatch
    }

    private func minderDetailsButton(for sourceEventIdentifier: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "minder-details-\(sourceEventIdentifier)-"
            )
        ).firstMatch
    }

    private func openUpNextDetails(in app: XCUIApplication) {
        let details = app.otherElements["up-next-card"].buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@", "activity-details-", "trip-details-")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
    }

    /// Imported appearance moved off the card into Activity details (the card's
    /// "Appearance" button lived in the retired `activityCard`).
    private func openImportedAppearanceFromDetails(in app: XCUIApplication) {
        let details = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-details-calendar-ui-test-connected-event-")
        ).firstMatch
        XCTAssertTrue(scrollUntilHittable(details, in: app))
        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        let edit = app.buttons["activity-detail-edit-appearance"]
        XCTAssertTrue(scrollUntilHittable(edit, in: app))
        edit.tap()
        XCTAssertTrue(app.navigationBars["Appearance"].waitForExistence(timeout: 5))
    }

    private func assertPilotCalendarStillNamed(in app: XCUIApplication) {
        openUpNextDetails(in: app)
        // The calendar name is one combined fact row ("Calendar, <name>").
        let calendarFact = app.staticTexts["activity-detail-fact-calendar"]
        XCTAssertTrue(calendarFact.waitForExistence(timeout: 5))
        XCTAssertTrue(calendarFact.label.contains("Minder Pilot Test"))
        XCTAssertTrue(app.staticTexts["Calendar · read-only"].exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForNonExistence(timeout: 5))
    }

    private func revealedMinderDetailsButton(for sourceEventIdentifier: String, in app: XCUIApplication) -> XCUIElement {
        let button = minderDetailsButton(for: sourceEventIdentifier, in: app)
        if button.exists { return button }

        openUpNextDetails(in: app)
        if button.waitForExistence(timeout: 1) { return button }

        // Details grew (Open in Calendar, Choose map place), so its edit action sits below
        // the fold of a lazy list. Scroll to it by identity, then confirm it is the
        // imported-detail action rather than an owned-activity edit.
        let detailsButton = app.buttons["activity-detail-edit-details"]
        XCTAssertTrue(scrollUntilHittable(detailsButton, in: app))
        XCTAssertTrue(["Add Minder details", "Edit Minder details"].contains(detailsButton.label))
        return detailsButton
    }

    private func launchWithUnmatchedDetail() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTestCalendarFixture", "missing-occurrence",
            "-uiTestResetAndSeedUnmatched"
        ]
        app.launch()
        return app
    }

    @MainActor
    func testRoutineCreateReorderCancelDeleteUndoAndRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openRoutineLibrary(in: app)
        createRoutine(named: "Soccer bag", packingItems: ["Water", "Shin guards"], in: app)
        let moveUp = app.buttons["Move Shin guards up"]
        XCTAssertTrue(scrollUntilHittable(moveUp, in: app))
        XCTAssertGreaterThanOrEqual(moveUp.frame.width, 44)
        XCTAssertGreaterThanOrEqual(moveUp.frame.height, 44)
        moveUp.tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Soccer bag"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        openRoutineLibrary(in: app)
        XCTAssertTrue(app.staticTexts["Soccer bag"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Shin guards, Water"].waitForExistence(timeout: 5))

        let routineRow = app.staticTexts["Soccer bag"]
        routineRow.swipeLeft()
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        app.buttons["Edit"].tap()
        let name = app.textFields["Routine name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText(" changed")
        app.buttons["Cancel"].tap()

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        openRoutineLibrary(in: app)
        XCTAssertTrue(app.staticTexts["Soccer bag"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Shin guards, Water"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Soccer bag changed"].exists)

        app.staticTexts["Soccer bag"].swipeLeft()
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.alerts["Delete routine?"].waitForExistence(timeout: 5))
        app.alerts["Delete routine?"].buttons["Delete"].tap()
        XCTAssertTrue(app.alerts["Routine deleted"].waitForExistence(timeout: 5))
        app.alerts["Routine deleted"].buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Soccer bag"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = pilotDayArguments()
        app.launch()
        openRoutineLibrary(in: app)
        XCTAssertTrue(app.staticTexts["Soccer bag"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testRoutineRowControlsStayReachableAtAccessibilityTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true) + [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraLarge"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        openRoutineLibrary(in: app)
        createRoutine(named: "Large text bag", packingItems: ["Water", "Shin guards"], in: app)

        let moveUp = app.buttons["Move Shin guards up"]
        XCTAssertTrue(scrollUntilHittable(moveUp, in: app))
        XCTAssertGreaterThanOrEqual(moveUp.frame.width, 44)
        XCTAssertGreaterThanOrEqual(moveUp.frame.height, 44)

        let moveDown = app.buttons["Move Shin guards down"]
        XCTAssertTrue(moveDown.exists)
        XCTAssertFalse(moveDown.isEnabled)
        XCTAssertGreaterThanOrEqual(moveDown.frame.width, 44)
        XCTAssertGreaterThanOrEqual(moveDown.frame.height, 44)

        let remove = app.buttons["Remove Shin guards"]
        XCTAssertTrue(scrollUntilHittable(remove, in: app))
        XCTAssertGreaterThanOrEqual(remove.frame.width, 44)
        XCTAssertGreaterThanOrEqual(remove.frame.height, 44)
    }

    @MainActor
    func testLocalUndoBannerStaysReachableAtAccessibilityExtraLarge() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true, mixed: true) + [
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraLarge"
        ]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        changeAttention(ofImportedEvent: "maya-gymnastics", to: "Informational", in: app)
        let banner = app.otherElements["local-undo-banner"]
        XCTAssertTrue(banner.isHittable)
        XCTAssertGreaterThanOrEqual(app.buttons["local-undo-action"].frame.height, 44)
        XCTAssertGreaterThanOrEqual(app.buttons["local-undo-dismiss"].frame.height, 44)
        undoLocalChange(in: app)
        XCTAssertTrue(app.otherElements["up-next-card"].staticTexts["Gymnastics"].exists)
    }

    @MainActor
    func testImportedRoutineApplyCancelUndoAndRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = routineDayArguments(reset: true)
        app.launch()
        openRoutineLibrary(in: app)
        createRoutine(named: "Gym bag", packingItems: ["Routine water"], handoffNote: "Text after class", in: app)
        app.buttons["Save"].tap()
        app.buttons["Close"].tap()

        openMayaSharedDetail(in: app)
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)
        openRoutineReview(named: "Gym bag", in: app)
        XCTAssertTrue(app.staticTexts["Gymnastics"].exists)
        XCTAssertTrue(element(containing: "Aug 20", in: app).exists)
        XCTAssertTrue(app.staticTexts["Routine water"].exists)
        app.buttons["Cancel"].tap()

        relaunchRoutineDay(app)
        openMayaSharedDetail(in: app)
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)
        assertActivityDetail("Routine water", isPresent: false, in: app)
        assertActivityDetail("Text after class", isPresent: false, in: app)

        relaunchRoutineDay(app)
        openMayaSharedDetail(in: app)
        openRoutineReview(named: "Gym bag", in: app)
        applyRoutineFromConfirmation(in: app)
        expectLocalUndo(in: app)
        undoLocalChange(in: app)

        relaunchRoutineDay(app)
        openMayaSharedDetail(in: app)
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)
        assertActivityDetail("Routine water", isPresent: false, in: app)
        assertActivityDetail("Text after class", isPresent: false, in: app)

        relaunchRoutineDay(app)
        openMayaSharedDetail(in: app)
        openRoutineReview(named: "Gym bag", in: app)
        applyRoutineFromConfirmation(in: app)
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)

        relaunchRoutineDay(app)
        openMayaSharedDetail(in: app)
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)
        assertActivityDetail("Routine water", isPresent: true, in: app)
        assertActivityDetail("Text after class", isPresent: true, in: app)
        let appliedPacking = app.buttons["activity-detail-packing-Routine water"]
        XCTAssertTrue(scrollUntilExistsSlowly(appliedPacking, in: app))
        XCTAssertEqual(appliedPacking.value as? String, "Not packed")

        relaunchRoutineDay(app)
        openPersonalFocusDetail(in: app)
        assertPersonalFocusNonAppearanceFieldsAreUnchanged(in: app)
    }

    @MainActor
    func testMinderOwnedRoutineApplyCancelUndoAndRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = routineDayArguments(reset: true)
        app.launch()
        openRoutineLibrary(in: app)
        createRoutine(named: "Focus prep", packingItems: ["Routine charger"], handoffNote: "Call after focus", in: app)
        app.buttons["Save"].tap()
        app.buttons["Close"].tap()

        openPersonalFocusDetail(in: app)
        assertPersonalFocusNonAppearanceFieldsAreUnchanged(in: app)
        openRoutineReview(named: "Focus prep", in: app)
        XCTAssertTrue(app.staticTexts["Personal focus time"].exists)
        XCTAssertTrue(app.staticTexts["Routine charger"].exists)
        app.buttons["Cancel"].tap()

        relaunchRoutineDay(app)
        openPersonalFocusDetail(in: app)
        assertPersonalFocusNonAppearanceFieldsAreUnchanged(in: app)
        assertActivityDetail("Routine charger", isPresent: false, in: app)
        assertActivityDetail("Call after focus", isPresent: false, in: app)

        relaunchRoutineDay(app)
        openPersonalFocusDetail(in: app)
        openRoutineReview(named: "Focus prep", in: app)
        applyRoutineFromConfirmation(in: app)
        expectLocalUndo(in: app)
        undoLocalChange(in: app)

        relaunchRoutineDay(app)
        openPersonalFocusDetail(in: app)
        assertPersonalFocusNonAppearanceFieldsAreUnchanged(in: app)
        assertActivityDetail("Routine charger", isPresent: false, in: app)
        assertActivityDetail("Call after focus", isPresent: false, in: app)

        relaunchRoutineDay(app)
        openPersonalFocusDetail(in: app)
        openRoutineReview(named: "Focus prep", in: app)
        applyRoutineFromConfirmation(in: app)
        expectLocalUndo(in: app)
        dismissLocalUndo(in: app)

        relaunchRoutineDay(app)
        openPersonalFocusDetail(in: app)
        assertPersonalFocusNonAppearanceFieldsAreUnchanged(in: app)
        assertActivityDetail("Routine charger", isPresent: true, in: app)
        assertActivityDetail("Call after focus", isPresent: true, in: app)
        let appliedPacking = app.buttons["activity-detail-packing-Routine charger"]
        XCTAssertTrue(scrollUntilExistsSlowly(appliedPacking, in: app))
        XCTAssertEqual(appliedPacking.value as? String, "Not packed")

        relaunchRoutineDay(app)
        openMayaSharedDetail(in: app)
        assertMayaNonAppearanceFieldsAreUnchanged(in: app)
    }

    private func openRoutineLibrary(in app: XCUIApplication) {
        let resetNotice = app.alerts["Minder Settings"]
        if resetNotice.waitForExistence(timeout: 1) {
            dismissPilotDataResetNotice(in: app)
        }

        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(returnToTop(in: app, until: more))
        more.tap()

        let routines = app.buttons["open-routines"]
        XCTAssertTrue(routines.waitForExistence(timeout: 5))
        XCTAssertTrue(routines.isHittable)
        routines.tap()
        XCTAssertTrue(app.navigationBars["Routines"].waitForExistence(timeout: 5))
    }

    private func openCalendarSetupFromToday(in app: XCUIApplication) {
        let more = app.buttons["today-more-menu"]
        XCTAssertTrue(returnToTop(in: app, until: more))
        more.tap()

        let calendar = app.buttons["calendar-setup-link"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 5))
        calendar.tap()
        XCTAssertTrue(app.navigationBars["Calendar setup"].waitForExistence(timeout: 5))
    }

    private func dismissAppearanceUndo(in app: XCUIApplication) {
        let undoBanner = app.otherElements["local-undo-banner"]
        XCTAssertTrue(undoBanner.waitForExistence(timeout: 5))
        XCTAssertTrue(undoBanner.buttons["local-undo-action"].exists)
        undoBanner.buttons["local-undo-dismiss"].tap()
        XCTAssertTrue(undoBanner.waitForNonExistence(timeout: 5))
    }

    private func createRoutine(
        named name: String,
        packingItems: [String],
        handoffNote: String? = nil,
        in app: XCUIApplication
    ) {
        app.buttons["new-routine"].tap()
        XCTAssertTrue(app.navigationBars["New routine"].waitForExistence(timeout: 5))
        app.textFields["Routine name"].tap()
        app.textFields["Routine name"].typeText(name)
        for item in packingItems {
            app.textFields["Packing item"].tap()
            app.textFields["Packing item"].typeText(item)
            let add = app.buttons["Add"]
            XCTAssertGreaterThanOrEqual(add.frame.width, 44)
            XCTAssertGreaterThanOrEqual(add.frame.height, 44)
            add.tap()
        }
        if let handoffNote {
            app.textFields["Optional handoff note"].tap()
            app.textFields["Optional handoff note"].typeText(handoffNote)
        }
    }

    private func openRoutineReview(named name: String, in app: XCUIApplication) {
        let apply = app.buttons["activity-detail-apply-routine"]
        XCTAssertTrue(scrollUntilHittable(apply, in: app))
        apply.tap()
        XCTAssertTrue(app.navigationBars["Routines"].waitForExistence(timeout: 5))
        let routine = app.staticTexts[name]
        XCTAssertTrue(routine.waitForExistence(timeout: 5))
        routine.tap()
        XCTAssertTrue(app.navigationBars["Review routine"].waitForExistence(timeout: 5))
    }

    private func openRoutineApplyConfirmation(in app: XCUIApplication) {
        let apply = app.buttons["confirm-routine-apply"]
        XCTAssertTrue(scrollUntilHittable(apply, in: app))
        XCTAssertGreaterThanOrEqual(apply.frame.width, 44)
        XCTAssertGreaterThanOrEqual(apply.frame.height, 44)
        XCTAssertTrue(app.navigationBars["Review routine"].exists)
    }

    private func applyRoutineFromConfirmation(in app: XCUIApplication) {
        openRoutineApplyConfirmation(in: app)
        app.buttons["confirm-routine-apply"].tap()
    }

    @MainActor
    private func assertActivityDetail(_ text: String, isPresent: Bool, in app: XCUIApplication) {
        returnActivityDetailToTop(in: app)
        XCTAssertEqual(
            scrollUntilExistsSlowly(element(containing: text, in: app), in: app),
            isPresent,
            "Unexpected presence for activity detail: \(text)"
        )
    }

    private func returnActivityDetailToTop(in app: XCUIApplication) {
        let header = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-detail-header-")
        ).firstMatch
        let scrollView = app.scrollViews.firstMatch
        for _ in 0..<6 where !header.exists {
            scrollView.swipeDown()
        }
    }

    @MainActor
    func testManualTravelPasteRequiresReviewBeforeSavingStructuredActivity() throws {
        let app = XCUIApplication()
        app.launchArguments = pilotDayArguments(reset: true)
        app.launch()
        dismissPilotDataResetNotice(in: app)

        tapAddActivity(in: app)
        let startManualTravel = app.buttons["start-manual-travel"]
        XCTAssertTrue(scrollUntilHittable(startManualTravel, in: app))
        startManualTravel.tap()

        let confirmation = app.textFields["manual-travel-confirmation"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        replaceText(in: confirmation, with: "United\nFlight UA 661\nORD -> EWR\nAug 26, 2026 9:00 AM - Aug 26, 2026 12:15 PM\nConfirmation: ABC123")
        app.buttons["review-manual-travel"].tap()
        XCTAssertTrue(app.staticTexts["Flight: UA 661"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["continue-manual-travel"].isHittable)
        app.buttons["continue-manual-travel"].tap()

        let title = app.textFields["activity-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "UA 661 · ORD → EWR")
        app.buttons["review-activity"].tap()
        XCTAssertTrue(app.buttons["save-activity"].waitForExistence(timeout: 5))
        app.buttons["save-activity"].tap()
        XCTAssertTrue(app.alerts["Minder updated"].waitForExistence(timeout: 5))
    }

    private func launchWithPendingSharedDraft() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetPilotData", "-uiTestCalendarFixture", "connected-empty", "-uiTestPendingShareDraft"]
        app.launch()
        dismissPilotDataResetNotice(in: app)

        // Resetting pilot data presents its own acknowledgement alert. Relaunch
        // after that acknowledgement so the pending Share review is the only
        // startup presentation request under test.
        app.terminate()
        app.launchArguments = ["-uiTestCalendarFixture", "connected-empty", "-uiTestPendingShareDraft"]
        app.launch()
        return app
    }

    private func attentionControl(for itemKey: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["activity-attention-\(itemKey)"]
    }

    private func importedAttentionControl(for sourceEventIdentifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-attention-calendar-\(sourceEventIdentifier)-")
        ).firstMatch
    }

    private func importedDetailAttentionControl(for sourceEventIdentifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-detail-attention-calendar-\(sourceEventIdentifier)-")
        ).firstMatch
    }

    private func importedTimelineItem(for sourceEventIdentifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "timeline-item-calendar-\(sourceEventIdentifier)-")
        ).firstMatch
    }

    private func hiddenImportedTimelineItem(for sourceEventIdentifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "hidden-timeline-item-calendar-\(sourceEventIdentifier)-")
        ).firstMatch
    }

    private func swipeAttentionButton(
        _ attentionRawValue: String,
        for sourceEventIdentifier: String,
        in app: XCUIApplication
    ) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@",
                "swipe-attention-\(attentionRawValue)-calendar-\(sourceEventIdentifier)-"
            )
        ).firstMatch
    }

    @MainActor
    private func changeAttention(of itemKey: String, to choice: String, in app: XCUIApplication) {
        let control = attentionControl(for: itemKey, in: app)
        XCTAssertTrue(scrollUntilHittable(control, in: app), "Missing attention control for \(itemKey)")
        control.tap()
        let option = app.buttons[attentionChoiceIdentifier(for: choice)]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Missing \(choice) attention option")
        option.tap()
        expectLocalUndo(in: app)
    }

    @MainActor
    private func changeAttention(ofImportedEvent sourceEventIdentifier: String, to choice: String, in app: XCUIApplication) {
        var control = importedAttentionControl(for: sourceEventIdentifier, in: app)
        var changedInDetails = false
        if !control.exists {
            // Up Next carries no attention control; its attention lives in Details
            // (3d17096c, cold review docs/evidence/screen-reviews/today-cards-16007df.md).
            // Only the Up Next item takes this route, so a row that loses its control fails.
            let upNextDetails = app.otherElements["up-next-card"].buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@",
                "activity-details-calendar-\(sourceEventIdentifier)-"
            )).firstMatch
            XCTAssertTrue(
                scrollUntilHittable(upNextDetails, in: app),
                "Missing attention control for \(sourceEventIdentifier)"
            )
            upNextDetails.tap()
            XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
            control = importedDetailAttentionControl(for: sourceEventIdentifier, in: app)
            changedInDetails = true
        }
        XCTAssertTrue(scrollUntilHittable(control, in: app), "Missing attention control for \(sourceEventIdentifier)")
        control.tap()
        let option = app.buttons[attentionChoiceIdentifier(for: choice)]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Missing \(choice) attention option")
        option.tap()
        expectLocalUndo(in: app)
        if changedInDetails {
            // Undo shows inside Details while it is open and stays reachable on Today after.
            app.buttons["Close"].tap()
            XCTAssertTrue(app.navigationBars["Activity details"].waitForNonExistence(timeout: 5))
            expectLocalUndo(in: app)
        }
    }

    private func expectLocalUndo(in app: XCUIApplication) {
        XCTAssertTrue(app.otherElements["local-undo-banner"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["local-undo-action"].isHittable)
    }

    private func undoLocalChange(in app: XCUIApplication) {
        expectLocalUndo(in: app)
        app.buttons["local-undo-action"].tap()
        XCTAssertTrue(app.otherElements["local-undo-banner"].waitForNonExistence(timeout: 5))
    }

    private func dismissLocalUndo(in app: XCUIApplication) {
        expectLocalUndo(in: app)
        app.buttons["local-undo-dismiss"].tap()
        XCTAssertTrue(app.otherElements["local-undo-banner"].waitForNonExistence(timeout: 5))
    }

    /// Matches an imported card's source line by its semantics (source name and
    /// read-only authority), not by the attention-role wording between them,
    /// which is copy under content review (DoD test rule).
    private func importedProvenance(from source: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@ AND label ENDSWITH %@",
            "From \(source) · ",
            "· read-only"
        )).firstMatch
    }

    private func pilotDayArguments(reset: Bool = false, mixed: Bool = false) -> [String] {
        var arguments = ["-uiTestPilotDay", "-uiTestCalendarFixture", "no-access"]
        if mixed { arguments.append("-uiTestMixedDay") }
        if reset { arguments.insert("-resetPilotData", at: 0) }
        return arguments
    }

    @MainActor
    private func launchTrustedDayScenario(
        _ scenario: String,
        contentSize: TrustedDayContentSize = .standard
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestTrustedDayScenario", scenario] + contentSize.launchArguments
        app.launch()
        return app
    }

    private func attentionChoiceIdentifier(for choice: String) -> String {
        let rawValue = switch choice {
        case "Priority": "priority"
        case "Informational": "informational"
        case "Hidden today": "hiddenToday"
        default: choice
        }
        return "activity-attention-choice-\(rawValue)"
    }

    private func routineDayArguments(reset: Bool = false) -> [String] {
        pilotDayArguments(reset: reset, mixed: true) + ["-uiTestImportedDetails"]
    }

    @MainActor
    private func selectScheduleKind(_ scheduleKind: String, in app: XCUIApplication) {
        let picker = app.buttons["activity-schedule-kind"]
        XCTAssertTrue(scrollUntilHittable(picker, in: app))
        picker.tap()
        let option = app.buttons[scheduleKind]
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
    }

    private func unmatchedReviewButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Review saved detail for")
        ).firstMatch
    }

    private func scrollUntilExists(
        _ element: XCUIElement,
        in app: XCUIApplication,
        maxSwipes: Int = 6
    ) -> Bool {
        for _ in 0..<maxSwipes {
            if element.exists { return true }
            app.swipeUp()
        }
        return element.exists
    }


    private func tapAddActivity(in app: XCUIApplication) {
        let addActivity = app.buttons["add-activity-header"]
        XCTAssertTrue(scrollUntilHittable(addActivity, in: app))
        addActivity.tap()
    }

    private func tapNextDay(in app: XCUIApplication) {
        let nextDay = app.buttons["next-day"]
        XCTAssertTrue(scrollUntilHittable(nextDay, in: app))
        nextDay.tap()
    }

    private func scrollUntilExistsSlowly(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<12 {
            if element.exists { return true }
            app.swipeUp(velocity: .slow)
        }
        return element.exists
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

    private func scrollUntilTrustedDaySourceRow(_ identifier: String, in app: XCUIApplication) -> Bool {
        let sourceList = app.descendants(matching: .any)["trusted-day-source-list"]
        guard sourceList.waitForExistence(timeout: 5) else { return false }
        let row = app.descendants(matching: .any)[identifier]

        for _ in 0..<10 {
            if row.isHittable && sourceList.frame.intersects(row.frame) { return true }
            sourceList.swipeUp(velocity: .slow)
        }
        return row.isHittable && sourceList.frame.intersects(row.frame)
    }

    private func returnToTop(in app: XCUIApplication, until element: XCUIElement) -> Bool {
        let today = app.scrollViews["today-scroll-view"]
        guard today.waitForExistence(timeout: 5) else { return false }

        for _ in 0..<6 {
            if element.isHittable && app.frame.intersects(element.frame) { return true }
            today.swipeDown()
        }
        return element.isHittable && app.frame.intersects(element.frame)
    }

    private func openMinderSettingsFromToday(in app: XCUIApplication) {
        let more = app.buttons["today-more-menu"]
        scrollToTop(in: app)
        XCTAssertTrue(scrollUntilHittable(more, in: app))
        more.tap()

        let settings = app.buttons["open-minder-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
    }

    private func openTodayFilterSubmenu(_ kind: String, in app: XCUIApplication) {
        let submenu = app.descendants(matching: .any)["today-filter-\(kind)-menu"]
        XCTAssertTrue(submenu.waitForExistence(timeout: 5), "Missing \(kind) filter menu")
        submenu.tap()
    }

    private func scrollToTop(in app: XCUIApplication) {
        for _ in 0..<8 {
            app.swipeDown()
        }
    }

    @MainActor
    private func addKeptScreenshot(named name: String, from app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func dismissPilotDataResetNotice(in app: XCUIApplication) {
        let resetNotice = app.alerts["Minder Settings"]
        guard resetNotice.waitForExistence(timeout: 5) else { return }
        resetNotice.buttons["Done"].tap()
        XCTAssertTrue(resetNotice.waitForNonExistence(timeout: 5))
        let fixturesReady = app.descendants(matching: .any)["ui-test-fixtures-ready"]
        XCTAssertTrue(
            fixturesReady.waitForExistence(timeout: 10),
            "Reset-based UI tests must wait until all requested fixtures finish seeding."
        )
    }

    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", text)
        ).firstMatch
    }

    /// A tap's cursor position depends on the field's layout, so an edit that appends
    /// says where it types instead of relying on it.
    private func placeCursor(atEndOf field: XCUIElement) {
        field.tap()
        // The existing text sits on the first line; the end of that line is the end of it.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.15)).tap()
    }

    private func replaceText(in field: XCUIElement, with value: String) {
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 128))
        field.typeText(value)
    }

}
