import Foundation

/// The calendar app "Open in Calendar" hands off to. Apple Calendar is
/// always available, is the default, and is the fallback: a chosen app that
/// is not installed falls back to it rather than doing nothing
/// (`docs/product-requirements.md` line 410 — provider-specific actions
/// fail closed).
///
/// **No target here supports opening the specific event, only its day —**
/// Apple Calendar included. `calshow:` takes a date, not an event id
/// (Apple developer forum threads 759266 and 18099, both confirming no
/// `eventID`-style parameter exists; `EKEventViewController` can show one
/// exact event, but only in-process, not as a handoff to another app).
/// Fantastical's own current scheme, `x-fantastical3://show?date=`, is the
/// same shape (flexibits.com/fantastical-ios/help/integration, fetched
/// 2026-09-03).
///
/// **Google Calendar and Outlook are deliberately absent** (Nino, 2026-09-22).
/// Neither publishes a link that opens a given day: Outlook's
/// `apple-app-site-association` scopes every path to `/mail/*/applink/...`,
/// and calendar.google.com serves no AASA at all (both fetched 2026-09-03). The
/// Marquee line offered them anyway by opening the bare app, and on device that
/// opened Google Calendar at its current view, which only looked right because
/// the event was that day. A stored choice of either now falls back to Apple
/// Calendar.
///
/// **Fastmail is deliberately absent.** `docs/design/redesign-plan.md` §
/// 8b claims "Fastmail, Fantastical, Google Calendar and Outlook all
/// publish URL schemes." A session search of Fastmail's own docs
/// (fastmail.com/help, fastmail.help), its GitHub presence, and the
/// community URL-scheme lists that do cover Fastmail's *mail* integrations
/// (Hookmark, Drafts) found no scheme for the iOS app, calendar or
/// otherwise, as of 2026-09-03. Shipping a guessed scheme would fail
/// `canOpenURL` silently forever and read as "not installed" rather than
/// "no scheme exists" — worse than leaving it out, which reads honestly as
/// "never offered."
enum CalendarHandoffTarget: String, CaseIterable, Identifiable, Codable {
    case appleCalendar
    case fantastical

    var id: String { rawValue }

    /// `UserDefaults` key for the person's chosen target, read by both
    /// `MinderSettingsView` (the picker) and `ActivityDetailView`
    /// (`openInCalendar`) via `@AppStorage`.
    static let userDefaultsKey = "minder.calendar-handoff-target"

    var displayName: String {
        switch self {
        case .appleCalendar: "Apple Calendar"
        case .fantastical: "Fantastical"
        }
    }

    /// The scheme `canOpenURL` probes to detect the app is installed, and
    /// what `Info.plist`'s `LSApplicationQueriesSchemes` must declare
    /// (without `://`) for that probe to return anything but a silent
    /// false — the exact trap: an undeclared scheme makes every app in
    /// this table look uninstalled, and the picker would offer nothing
    /// while appearing to work. `nil` for Apple Calendar: it ships with
    /// the OS and is never probed.
    ///
    /// `x-fantastical3` is corroborated by Flexibits' own current
    /// documentation, fetched 2026-09-03.
    var detectionScheme: String? {
        switch self {
        case .appleCalendar: nil
        case .fantastical: "x-fantastical3"
        }
    }

    /// How sure `dayURL(for:)` is to actually land on the given day, for
    /// this session's own honesty — not shown to the person choosing a
    /// target.
    enum DayLinkConfidence: Equatable {
        /// Built and confirmed landing on the right day this session, via
        /// a cross-app XCUITest asserting Calendar's own rendered day
        /// header (`CalendarHandoffUITests`).
        case verified
        /// Built from the vendor's own current documentation, fetched
        /// this session, but not independently exercised against the
        /// real app — Simulator cannot install App Store apps.
        case vendorDocumented
    }

    var dayLinkConfidence: DayLinkConfidence {
        switch self {
        case .appleCalendar: .verified
        case .fantastical: .vendorDocumented
        }
    }

    /// A day-level deep link for this target, or `nil` if `date` cannot be
    /// represented (should not happen for any real `Date`).
    func dayURL(for date: Date) -> URL? {
        switch self {
        case .appleCalendar:
            // Integer seconds, not the fractional
            // `timeIntervalSinceReferenceDate` this line used to carry:
            // both forms navigated correctly in this session's simulator
            // testing (see `CalendarHandoffTargetTests`), but integer
            // seconds is the cleaner, more conservative form and there is
            // no reason to keep the fraction.
            let seconds = Int(date.timeIntervalSinceReferenceDate.rounded())
            return URL(string: "calshow:\(seconds)")
        case .fantastical:
            return URL(string: "x-fantastical3://show?date=\(Self.isoDay(date))")
        }
    }

    private static func isoDay(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Choose the target to actually open: `preferred` when it is
    /// genuinely installed, Apple Calendar otherwise. `canOpenURL` is
    /// injected so this fallback path is unit-testable without
    /// `UIApplication` (`docs/product-requirements.md` line 410 — a
    /// chosen app that is not installed falls back rather than doing
    /// nothing).
    static func resolve(preferred: CalendarHandoffTarget, canOpenURL: (URL) -> Bool) -> CalendarHandoffTarget {
        guard preferred != .appleCalendar else { return .appleCalendar }
        guard let scheme = preferred.detectionScheme, let probe = URL(string: "\(scheme):") else {
            return .appleCalendar
        }
        return canOpenURL(probe) ? preferred : .appleCalendar
    }
}
