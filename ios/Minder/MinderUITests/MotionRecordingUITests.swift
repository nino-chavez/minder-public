import XCTest

/// Drives Today's two moving interactions, the attention swipe drawer and the
/// Undo banner, for a screen recording of their motion. It covers the paths the
/// motion guide asks a recording to show: a fast release, a short release that
/// snaps back, a swipe interrupted while it settles, the banner's entrance and
/// exit, Undo tapped while the banner is still arriving, and Dismiss revealing
/// the next queued Undo.
///
/// Skipped unless the runner sets MINDER_RECORD_MOTION=1, for example
/// `TEST_RUNNER_MINDER_RECORD_MOTION=1 xcodebuild test ...`, so ordinary suite
/// runs never spend time on it. `scripts/record-motion.sh` records the video and
/// reads the MOTION-MARK lines this test prints.
final class MotionRecordingUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testRecordTodayMotion() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["MINDER_RECORD_MOTION"] == "1",
            "Recording-only; set MINDER_RECORD_MOTION=1 to run it."
        )

        // Seed once, then relaunch so the reset notice never appears on camera.
        let seed = XCUIApplication()
        seed.launchArguments = ["-resetPilotData", "-uiTestAppStoreDay", "-uiTestCalendarFixture", "no-access", "-uiTestMixedDay"]
        seed.launch()
        let resetNotice = seed.alerts["Minder Settings"]
        if resetNotice.waitForExistence(timeout: 5) {
            resetNotice.buttons["Done"].tap()
        }
        XCTAssertTrue(seed.descendants(matching: .any)["ui-test-fixtures-ready"].waitForExistence(timeout: 10))
        seed.terminate()

        let app = XCUIApplication()
        app.launchArguments = ["-uiTestAppStoreDay", "-uiTestCalendarFixture", "no-access", "-uiTestMixedDay"]
        app.launch()
        let upNext = app.otherElements["up-next-card"]
        XCTAssertTrue(upNext.waitForExistence(timeout: 10))
        pause(1.5)

        let right = upNext.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.25))
        let left = upNext.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.25))
        let shortLeft = upNext.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.25))

        mark("swipe-fast-open")
        right.press(forDuration: 0.02, thenDragTo: left, withVelocity: XCUIGestureVelocity(2_400), thenHoldForDuration: 0)
        pause(1.5)

        mark("swipe-fast-close")
        left.press(forDuration: 0.02, thenDragTo: right, withVelocity: XCUIGestureVelocity(2_400), thenHoldForDuration: 0)
        pause(1.5)

        mark("swipe-short-release")
        right.press(forDuration: 0.02, thenDragTo: shortLeft, withVelocity: XCUIGestureVelocity(300), thenHoldForDuration: 0)
        pause(1.5)

        mark("swipe-slow-open")
        right.press(forDuration: 0.02, thenDragTo: left, withVelocity: XCUIGestureVelocity(400), thenHoldForDuration: 0)
        pause(1.5)
        mark("swipe-slow-close")
        left.press(forDuration: 0.02, thenDragTo: right, withVelocity: XCUIGestureVelocity(400), thenHoldForDuration: 0)
        pause(1.5)

        mark("swipe-interrupted")
        right.press(forDuration: 0.02, thenDragTo: left, withVelocity: XCUIGestureVelocity(2_400), thenHoldForDuration: 0)
        left.press(forDuration: 0.02, thenDragTo: right, withVelocity: XCUIGestureVelocity(2_400), thenHoldForDuration: 0)
        pause(1.5)

        mark("undo-enter")
        tapAttention("informational", on: upNext, in: app)
        let undo = app.buttons["local-undo-action"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        pause(2.0)
        mark("undo-exit")
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        pause(2.0)

        mark("undo-mid-entrance")
        tapAttention("informational", on: upNext, in: app)
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        pause(2.0)

        mark("undo-queued")
        tapAttention("informational", on: upNext, in: app)
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        pause(1.0)
        tapAttention("informational", on: upNext, in: app)
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Undo remains available for 1 more")
        ).firstMatch.waitForExistence(timeout: 5))
        pause(2.0)
        mark("undo-dismiss-to-next")
        let dismiss = app.buttons["local-undo-dismiss"]
        dismiss.tap()
        pause(2.0)
        mark("undo-dismiss-last")
        dismiss.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        pause(2.0)

        // With no banner, the end of the day must sit where it always has: the
        // banner's empty slot may not add space below the last card.
        mark("scroll-end")
        for _ in 0..<4 { app.swipeUp() }
        pause(2.0)
        mark("end")
    }

    /// Opens Up Next's drawer and taps one attention choice for whatever item
    /// leads Up Next now.
    @MainActor
    private func tapAttention(_ choice: String, on upNext: XCUIElement, in app: XCUIApplication) {
        upNext.swipeLeft()
        let button = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "swipe-attention-\(choice)-")
        ).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    private func mark(_ name: String) {
        print("MOTION-MARK \(name) \(Date().timeIntervalSince1970)")
    }

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }
}
