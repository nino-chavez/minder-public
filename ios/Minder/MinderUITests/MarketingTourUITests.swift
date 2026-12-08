import XCTest

/// Drives a paced, repeatable tour of Today for screen recording (App Store
/// preview, social, website, tutorial). It uses the store-safe sample day, so no
/// calendar, provider, or device data appears on screen.
///
/// Skipped unless the runner sets MINDER_RECORD_TOUR=1, for example
/// `TEST_RUNNER_MINDER_RECORD_TOUR=1 xcodebuild test ...`, so ordinary suite
/// runs never spend half a minute on it. `scripts/record-tour.sh` records the
/// video and reads the TOUR-MARK lines this test prints.
///
/// When MINDER_TOUR_OUT names a directory, the test also writes a render-kit
/// walkthrough manifest there (`today.interactive.json` plus stills in `today/`),
/// per tools/render-kit/templates/walkthrough/CONTRACT.md. Each step also carries
/// `atEpoch` (for cutting the recording) and `captions` per mode; render-kit
/// ignores both. Caption copy is a draft until Nino approves it.
final class MarketingTourUITests: XCTestCase {
    private struct Captions: Encodable {
        let tutorial: String
        let hype: String
        let sizzle: String
    }

    private struct Hotspot: Encodable {
        let x: Double, y: Double, w: Double, h: Double
    }

    private struct Step: Encodable {
        let frame: String
        let kind: String
        let caption: String
        let hotspot: Hotspot?
        let beat: String
        let atEpoch: Double
        let captions: Captions
    }

    private struct Manifest: Encodable {
        let schemaVersion = 1
        let label: String
        let title: String
        let width: Double
        let height: Double
        let steps: [Step]
    }

    private let label = "today"
    private var steps: [Step] = []
    private var currentBeat = ""
    private var outputDirectory: URL? {
        ProcessInfo.processInfo.environment["MINDER_TOUR_OUT"].map { URL(fileURLWithPath: $0) }
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testRecordTodayTour() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["MINDER_RECORD_TOUR"] == "1",
            "Recording-only tour; set MINDER_RECORD_TOUR=1 to run it."
        )
        if let outputDirectory {
            try FileManager.default.createDirectory(
                at: outputDirectory.appendingPathComponent(label),
                withIntermediateDirectories: true
            )
        }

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

        // Beat 1: the day at a glance, then a look at what comes later.
        mark("beat1-glance")
        step(app, kind: "annotate", hotspot: nil, captions: .init(
            tutorial: "Today shows what's happening now and what's next.",
            hype: "Your day. At a glance.",
            sizzle: "Know what's now. Know what's next."
        ))
        pause(3.0)
        // A swipe flings too little on camera; a held drag shows Later, then returns.
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.80))
        let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.30))
        low.press(forDuration: 0.05, thenDragTo: high, withVelocity: XCUIGestureVelocity(900), thenHoldForDuration: 1.2)
        step(app, kind: "scroll", hotspot: nil, captions: .init(
            tutorial: "Scroll down for the rest of today.",
            hype: "Everything else, right below.",
            sizzle: "The whole day, in order."
        ))
        pause(1.0)
        high.press(forDuration: 0.05, thenDragTo: low, withVelocity: XCUIGestureVelocity(900), thenHoldForDuration: 0.3)
        pause(1.0)

        // Beat 2: one tap opens everything about the next thing.
        mark("beat2-details")
        let details = upNext.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "activity-details-")
        ).firstMatch
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        step(app, kind: "click", hotspot: details, captions: .init(
            tutorial: "Tap the info button to open Details.",
            hype: "One tap. Every detail.",
            sizzle: "One tap. Every detail."
        ))
        details.tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForExistence(timeout: 5))
        step(app, kind: "annotate", hotspot: nil, captions: .init(
            tutorial: "Details show when, where, and which calendar it came from.",
            hype: "",
            sizzle: ""
        ))
        pause(3.0)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.navigationBars["Activity details"].waitForNonExistence(timeout: 5))
        pause(1.0)

        // Beat 3: decide what leads your day, and take it back.
        mark("beat3-attention")
        upNext.swipeLeft()
        // Whatever the sample day puts in Up Next; only its swipe drawer is open.
        let informational = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "swipe-attention-informational-")
        ).firstMatch
        XCTAssertTrue(informational.waitForExistence(timeout: 5))
        step(app, kind: "click", hotspot: informational, captions: .init(
            tutorial: "Swipe left on a card, then tap Informational to keep it off Up Next.",
            hype: "You decide what leads.",
            sizzle: "You set the priorities."
        ))
        pause(1.5)
        informational.tap()
        let undo = app.buttons["local-undo-action"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        step(app, kind: "click", hotspot: undo, captions: .init(
            tutorial: "Changed your mind? Tap Undo.",
            hype: "Undo anytime.",
            sizzle: "Nothing is final."
        ))
        pause(2.5)
        undo.tap()
        XCTAssertTrue(app.otherElements["up-next-card"].waitForExistence(timeout: 5))
        pause(2.0)
        mark("end")

        try writeManifest(app)
    }

    private func mark(_ name: String) {
        currentBeat = name
        print("TOUR-MARK \(name) \(Date().timeIntervalSince1970)")
    }

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// Records one walkthrough step: a still of the screen as it is now, and the
    /// element about to be acted on, in points (render-kit's logical space).
    @MainActor
    private func step(_ app: XCUIApplication, kind: String, hotspot element: XCUIElement?, captions: Captions) {
        let frameName = String(format: "step-%02d.png", steps.count + 1)
        // Time the step before the screenshot, which can take most of a second.
        let at = Date().timeIntervalSince1970
        if let outputDirectory {
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try? png.write(to: outputDirectory.appendingPathComponent(label).appendingPathComponent(frameName))
        }
        let hotspot = element.map { e -> Hotspot in
            let f = e.frame
            // render-kit reads x,y as the target's centre, not its top-left corner.
            return Hotspot(x: f.midX, y: f.midY, w: f.width, h: f.height)
        }
        steps.append(Step(
            frame: frameName,
            kind: kind,
            caption: captions.tutorial,
            hotspot: hotspot,
            beat: currentBeat,
            atEpoch: at,
            captions: captions
        ))
    }

    @MainActor
    private func writeManifest(_ app: XCUIApplication) throws {
        guard let outputDirectory else { return }
        let manifest = Manifest(
            label: label,
            title: "Your day in Minder",
            width: app.frame.width,
            height: app.frame.height,
            steps: steps
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: outputDirectory.appendingPathComponent("\(label).interactive.json"))
    }
}
