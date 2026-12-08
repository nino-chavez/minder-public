import Foundation
import Testing
@testable import Minder

struct LocalSuggestionTodayPresentationTests {
    @Test func defaultOffOptInAndExactReviewDestination() throws {
        let segment = try lodging()
        let adapter = fixtureAdapter()

        #expect(adapter.active(segments: [segment], preferences: .init()).isEmpty)

        let preferences = LocalSuggestionPreferenceState(enabledKinds: [.lodgingAddress])
        let suggestions = adapter.active(segments: [segment], preferences: preferences)
        let suggestion = try #require(suggestions.first)
        #expect(suggestions.count == 1)
        #expect(suggestion.targetTitle == "Example Hotel")
        #expect(suggestion.reasonText == "Add the stay address before you go.")
        #expect(suggestion.effectText.contains("will not notify"))

        let item = try #require(adapter.todayItem(for: suggestion.suggestion, in: [segment]))
        guard case .trip(let exactSegment) = item else {
            Issue.record("Suggestion must open a Trip detail, never an inferred target.")
            return
        }
        #expect(exactSegment.segment.id == segment.id)
    }

    @Test func onlyPriorityReviewedUnexpiredLodgingFactsRenderAndDuplicatesCollapse() throws {
        let adapter = fixtureAdapter()
        let preferences = LocalSuggestionPreferenceState(enabledKinds: [.lodgingAddress])
        let priority = try lodging()
        let informational = try lodging(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
        informational.attention = .informational
        let expired = try lodging(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            checkIn: Date(timeIntervalSince1970: 900)
        )

        #expect(adapter.active(segments: [priority, priority], preferences: preferences).count == 1)
        #expect(adapter.active(segments: [informational], preferences: preferences).isEmpty)
        #expect(adapter.active(segments: [expired], preferences: preferences).isEmpty)
        #expect(adapter.active(
            segments: [priority],
            preferences: preferences.settingEnabled(false, for: .lodgingAddress)
        ).isEmpty)
    }

    @Test func dismissalHistorySurvivesUnrelatedUpdatesAndChangesOnlyForRelevantLodgingFacts() throws {
        let store = InMemorySuggestionStore()
        let controller = try LocalSuggestionPreferenceController(store: store, clock: FixedClock(now: Date(timeIntervalSince1970: 1_000)))
        try controller.setEnabled(true, for: .lodgingAddress)
        let adapter = fixtureAdapter()
        let segment = try lodging()
        let initial = try #require(adapter.active(segments: [segment], preferences: controller.state).first)

        try controller.dismiss(initial.suggestion)
        let relaunched = try LocalSuggestionPreferenceController(store: store, clock: FixedClock(now: Date(timeIntervalSince1970: 1_000)))
        #expect(adapter.active(segments: [segment], preferences: relaunched.state).isEmpty)
        let history = adapter.dismissed(segments: [segment], preferences: relaunched.state)
        let record = try #require(history.first)
        #expect(record.targetTitle == "Example Hotel")

        try relaunched.restore(record.dismissal)
        #expect(adapter.active(segments: [segment], preferences: relaunched.state).count == 1)

        try relaunched.dismiss(initial.suggestion)
        // Version tracks every accepted segment change. It is intentionally not
        // part of this cue's evidence because title, phone, or source changes
        // do not make a missing address newly relevant.
        segment.version = 2
        #expect(adapter.active(segments: [segment], preferences: relaunched.state).isEmpty)

        segment.startInstant = Date(timeIntervalSince1970: 2_100)
        segment.endInstant = Date(timeIntervalSince1970: 88_500)
        #expect(adapter.active(segments: [segment], preferences: relaunched.state).count == 1)

        segment.lodgingAddress = "1403 Irving Street, Rahway, NJ"
        #expect(adapter.active(segments: [segment], preferences: relaunched.state).isEmpty)

        try relaunched.reset()
        #expect(relaunched.state == .init())
        #expect(adapter.active(segments: [segment], preferences: relaunched.state).isEmpty)
    }

    @Test func dismissalHistoryDoesNotBorrowATitleAcrossDifferentExpiry() throws {
        let adapter = fixtureAdapter()
        let segment = try lodging()
        let currentSuggestion = try #require(adapter.active(
            segments: [segment],
            preferences: .init(enabledKinds: [.lodgingAddress])
        ).first?.suggestion)
        let mismatchedExpiry = LocalSuggestionDismissal(
            kind: currentSuggestion.kind,
            target: currentSuggestion.target,
            evidenceDigest: currentSuggestion.evidenceDigest,
            expiresAt: currentSuggestion.expiresAt.addingTimeInterval(60)
        )

        let history = adapter.dismissed(
            segments: [segment],
            preferences: .init(enabledKinds: [.lodgingAddress], dismissals: [mismatchedExpiry])
        )
        let record = try #require(history.first)

        #expect(record.dismissal == mismatchedExpiry)
        #expect(record.targetTitle == nil)
    }

    @Test func userDefaultsRetentionExpiryPruningAndResetAreLocalAndDeterministic() throws {
        let suiteName = "Minder.LocalSuggestionTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsLocalSuggestionStateStore(defaults: defaults)
        let clock = FixedClock(now: Date(timeIntervalSince1970: 1_000))
        let controller = try LocalSuggestionPreferenceController(store: store, clock: clock)
        try controller.setEnabled(true, for: .lodgingAddress)
        let suggestion = try #require(fixtureAdapter().active(
            segments: [try lodging()],
            preferences: controller.state
        ).first)
        try controller.dismiss(suggestion.suggestion)

        let relaunched = try LocalSuggestionPreferenceController(store: store, clock: clock)
        #expect(relaunched.state.isEnabled(.lodgingAddress))
        #expect(relaunched.state.isDismissed(suggestion.suggestion, at: clock.now))

        let afterExpiry = try LocalSuggestionPreferenceController(
            store: store,
            clock: FixedClock(now: Date(timeIntervalSince1970: 2_001))
        )
        #expect(afterExpiry.state.dismissals.isEmpty)
        #expect(afterExpiry.state.isEnabled(.lodgingAddress))

        try afterExpiry.reset()
        let afterReset = try LocalSuggestionPreferenceController(
            store: store,
            clock: FixedClock(now: Date(timeIntervalSince1970: 2_001))
        )
        #expect(afterReset.state == .init())
    }

    private func fixtureAdapter() -> LocalSuggestionTodayAdapter {
        .init(engine: .init(clock: FixedClock(now: Date(timeIntervalSince1970: 1_000))))
    }

    private func lodging(
        id: UUID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!,
        checkIn: Date = Date(timeIntervalSince1970: 2_000)
    ) throws -> TripSegment {
        let prepared = ManualTravelIntakeReview.prepare(
            selectedText: "Hilton\nHotel: Example Hotel\nCheck-in: Aug 26, 2026\nCheck-out: Aug 28, 2026",
            sourceURLText: "",
            selectedDay: Date(timeIntervalSince1970: 0),
            now: Date(timeIntervalSince1970: 0)
        )
        guard case .ready(let review) = prepared else {
            throw TripPersistenceError.unresolvedSchedule
        }
        let draft = try TripSegmentDraft(
            review: review,
            title: "Example Hotel",
            startInstant: checkIn,
            endInstant: checkIn.addingTimeInterval(86_400),
            startTimeZoneIdentifier: "America/New_York",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "Reviewed check-in",
            reviewedEndWallTime: "Reviewed check-out"
        )
        return TripSegment(
            id: id,
            tripID: UUID(),
            draft: draft,
            sourceReferenceID: UUID(),
            createdAt: checkIn,
            updatedAt: checkIn
        )
    }
}

private struct FixedClock: LocalSuggestionClock {
    let now: Date
}

private final class InMemorySuggestionStore: LocalSuggestionStateStoring {
    var state = LocalSuggestionPreferenceState()

    func load() throws -> LocalSuggestionPreferenceState { state }

    func save(_ state: LocalSuggestionPreferenceState) throws {
        self.state = state
    }
}
