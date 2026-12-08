import XCTest
@testable import Minder

/// Verifies `CalendarHandoffTarget`'s URL construction and its
/// install-detection fallback (`docs/product-requirements.md` line 410 —
/// provider-specific actions fail closed: a chosen app that is not
/// installed falls back to Apple Calendar rather than doing nothing).
final class CalendarHandoffTargetTests: XCTestCase {

    /// 2026-09-04 15:00 UTC — the S8 defect's own repro date (Sep 4).
    private let referenceDate: Date = {
        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 4
        components.hour = 15
        components.minute = 0
        components.second = 0
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(from: components)!
    }()

    // MARK: - Day URL construction, per target

    func testAppleCalendarDayURLUsesIntegerCalshowSeconds() {
        let url = CalendarHandoffTarget.appleCalendar.dayURL(for: referenceDate)
        XCTAssertEqual(url?.scheme, "calshow")
        // No fractional component: the whole absoluteString after the
        // scheme is digits only.
        let payload = url?.absoluteString.replacingOccurrences(of: "calshow:", with: "") ?? ""
        XCTAssertFalse(payload.contains("."), "calshow: payload should be integer seconds, got \(payload)")
        XCTAssertFalse(payload.isEmpty)
    }

    func testAppleCalendarDayURLSecondsMatchTimeIntervalSinceReferenceDate() {
        let url = CalendarHandoffTarget.appleCalendar.dayURL(for: referenceDate)
        let payload = url?.absoluteString.replacingOccurrences(of: "calshow:", with: "") ?? ""
        let expected = Int(referenceDate.timeIntervalSinceReferenceDate.rounded())
        XCTAssertEqual(Int(payload), expected)
    }

    func testFantasticalDayURLUsesShowDateParameter() {
        let url = CalendarHandoffTarget.fantastical.dayURL(for: referenceDate)
        XCTAssertEqual(url?.scheme, "x-fantastical3")
        XCTAssertEqual(url?.host, "show")
        XCTAssertTrue(url?.query?.contains("date=2026-09-04") ?? false, "expected date=2026-09-04 in \(url?.query ?? "nil")")
    }

    // MARK: - Fastmail is not a shipped target

    func testFastmailIsNotAShippedTarget() {
        XCTAssertNil(CalendarHandoffTarget(rawValue: "fastmail"), "no verified URL scheme exists for Fastmail's iOS app; see the type's doc comment")
    }

    // MARK: - Resolution: fail closed to Apple Calendar

    func testResolveReturnsPreferredWhenInstalled() {
        let resolved = CalendarHandoffTarget.resolve(preferred: .fantastical) { _ in true }
        XCTAssertEqual(resolved, .fantastical)
    }

    func testResolveFallsBackToAppleCalendarWhenNotInstalled() {
        let resolved = CalendarHandoffTarget.resolve(preferred: .fantastical) { _ in false }
        XCTAssertEqual(resolved, .appleCalendar)
    }

    func testResolveNeverProbesForAppleCalendarItself() {
        var probed = false
        let resolved = CalendarHandoffTarget.resolve(preferred: .appleCalendar) { _ in
            probed = true
            return false
        }
        XCTAssertEqual(resolved, .appleCalendar)
        XCTAssertFalse(probed, "Apple Calendar ships with the OS and should never be probed via canOpenURL")
    }

    func testResolveFallsBackForEveryThirdPartyTargetWhenUninstalled() {
        for target in CalendarHandoffTarget.allCases where target != .appleCalendar {
            let resolved = CalendarHandoffTarget.resolve(preferred: target) { _ in false }
            XCTAssertEqual(resolved, .appleCalendar, "\(target) should fall back to Apple Calendar when its scheme is unreachable")
        }
    }

    // MARK: - Detection scheme shape (no "://", matching LSApplicationQueriesSchemes convention)

    func testDetectionSchemesCarryNoSchemeSeparator() {
        for target in CalendarHandoffTarget.allCases {
            guard let scheme = target.detectionScheme else { continue }
            XCTAssertFalse(scheme.contains(":"), "\(target) detectionScheme should be a bare scheme name for Info.plist, got \(scheme)")
        }
    }

    func testEveryDayURLIsWellFormed() {
        for target in CalendarHandoffTarget.allCases {
            XCTAssertNotNil(target.dayURL(for: referenceDate), "\(target) failed to build a day URL")
        }
    }

    /// Google Calendar and Outlook were removed 2026-09-22 (no day link). A
    /// choice stored by the earlier candidate decodes to nothing, which every
    /// caller resolves to Apple Calendar.
    func testRemovedTargetsNoLongerDecode() {
        XCTAssertNil(CalendarHandoffTarget(rawValue: "googleCalendar"))
        XCTAssertNil(CalendarHandoffTarget(rawValue: "outlook"))
        XCTAssertEqual(CalendarHandoffTarget.allCases, [.appleCalendar, .fantastical])
    }
}
