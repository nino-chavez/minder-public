import Foundation
import Testing
@testable import Minder

struct LocalSuggestionTests {
    @Test func suggestionsAreDisabledByDefault() {
        let engine = fixtureEngine()

        #expect(engine.suggestions(from: [.lodging(lodging())], preferences: .init()).isEmpty)
        #expect(engine.suggestions(from: [.departure(departure())], preferences: .init()).isEmpty)
    }

    @Test func noticeMigrationClearsLegacyOptInsOnceThenPreservesNewChoices() throws {
        let suite = "MinderNoticePreferenceMigrationTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsLocalSuggestionStateStore(defaults: defaults)
        let controller = try LocalSuggestionPreferenceController(store: store)
        try controller.setEnabled(true, for: .departurePacking)

        try MinderNoticePreferenceMigration.resetLegacyStateIfNeeded(defaults: defaults)
        #expect(try LocalSuggestionPreferenceController(store: store).state == .init())

        let newController = try LocalSuggestionPreferenceController(store: store)
        try newController.setEnabled(true, for: .departurePacking)
        try MinderNoticePreferenceMigration.resetLegacyStateIfNeeded(defaults: defaults)
        #expect(try LocalSuggestionPreferenceController(store: store).state.isEnabled(.departurePacking))
    }

    @Test func reviewedPriorityEvidenceProducesBothEligibleSuggestionShapes() throws {
        let engine = fixtureEngine()
        let preferences = LocalSuggestionPreferenceState(enabledKinds: [.lodgingAddress, .departurePacking])

        let lodgingSuggestion = try #require(engine.suggestion(from: .lodging(lodging()), preferences: preferences))
        let departureSuggestion = try #require(engine.suggestion(from: .departure(departure()), preferences: preferences))

        #expect(lodgingSuggestion.kind == .lodgingAddress)
        #expect(lodgingSuggestion.reason == .reviewedLodgingNeedsAddress)
        #expect(lodgingSuggestion.visibleEffect == .showInTodaySuggestions)
        #expect(lodgingSuggestion.reviewDestination == .reviewedDetails(target()))
        #expect(lodgingSuggestion.expiresAt == Date(timeIntervalSince1970: 2_000))
        #expect(departureSuggestion.kind == .departurePacking)
        #expect(departureSuggestion.reason == .reviewedDepartureNeedsPacking)
        #expect(departureSuggestion.expiresAt == Date(timeIntervalSince1970: 1_500))
    }

    @Test func attentionRawAmbiguousAbsentAndExpiredEvidenceFailsClosed() {
        let engine = fixtureEngine()
        let preferences = LocalSuggestionPreferenceState(enabledKinds: [.lodgingAddress, .departurePacking])
        let priority = lodging()

        #expect(engine.suggestion(from: .lodging(.init(
            target: priority.target,
            attention: .informational,
            reviewState: .reviewed,
            stayStart: priority.stayStart,
            reviewedAddress: nil
        )), preferences: preferences) == nil)
        #expect(engine.suggestion(from: .lodging(.init(
            target: priority.target,
            attention: .hiddenToday,
            reviewState: .reviewed,
            stayStart: priority.stayStart,
            reviewedAddress: nil
        )), preferences: preferences) == nil)
        #expect(engine.suggestion(from: .lodging(.init(
            target: priority.target,
            attention: .priority,
            reviewState: .raw,
            stayStart: priority.stayStart,
            reviewedAddress: nil
        )), preferences: preferences) == nil)
        #expect(engine.suggestion(from: .lodging(.init(
            target: priority.target,
            attention: .priority,
            reviewState: .reviewed,
            stayStart: .ambiguous,
            reviewedAddress: nil
        )), preferences: preferences) == nil)
        #expect(engine.suggestion(from: .lodging(.init(
            target: nil,
            attention: .priority,
            reviewState: .reviewed,
            stayStart: priority.stayStart,
            reviewedAddress: nil
        )), preferences: preferences) == nil)
        #expect(engine.suggestion(from: .lodging(.init(
            target: priority.target,
            attention: .priority,
            reviewState: .reviewed,
            stayStart: priority.stayStart,
            reviewedAddress: "1403 Irving Street, Rahway, NJ"
        )), preferences: preferences) == nil)
        #expect(engine.suggestion(from: .departure(.init(
            target: target(),
            attention: .priority,
            reviewState: .reviewed,
            departure: .exact(Date(timeIntervalSince1970: 999)),
            packingItems: [localIncompleteItem()],
            reviewedRevision: "review-1"
        )), preferences: preferences) == nil)
        #expect(engine.suggestion(from: .departure(.init(
            target: target(),
            attention: .priority,
            reviewState: .reviewed,
            departure: .exact(Date(timeIntervalSince1970: 90_000)),
            packingItems: [localIncompleteItem()],
            reviewedRevision: "review-1"
        )), preferences: preferences) == nil)
    }

    @Test func evidenceDigestBindsTheExactTargetAndOnlyPersistedDigestIsOpaque() throws {
        let engine = fixtureEngine()
        let preferences = LocalSuggestionPreferenceState(enabledKinds: [.lodgingAddress])
        let first = try #require(engine.suggestion(from: .lodging(lodging()), preferences: preferences))
        let otherTarget = LocalSuggestionTargetIdentity(token: uuid("BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB"))
        let second = try #require(engine.suggestion(from: .lodging(lodging(target: otherTarget)), preferences: preferences))

        #expect(first.target == target())
        #expect(first.evidenceDigest != second.evidenceDigest)
        #expect(first.id != second.id)
        #expect(!first.evidenceDigest.contains("Hotel"))
        #expect(!first.evidenceDigest.contains("address"))
    }

    @Test func dismissalPersistsAcrossRelaunchAndUnrelatedSegmentChangesDoNotReappear() throws {
        let store = InMemorySuggestionStateStore()
        let controller = try LocalSuggestionPreferenceController(store: store, clock: FixedSuggestionClock(now: Date(timeIntervalSince1970: 1_000)))
        try controller.setEnabled(true, for: .lodgingAddress)
        let engine = fixtureEngine()
        let initial = try #require(engine.suggestion(from: .lodging(lodging()), preferences: controller.state))

        try controller.dismiss(initial)
        let relaunched = try LocalSuggestionPreferenceController(store: store, clock: FixedSuggestionClock(now: Date(timeIntervalSince1970: 1_000)))
        #expect(engine.suggestion(from: .lodging(lodging()), preferences: relaunched.state) == nil)

        // A title, phone, source reference, or unrelated segment-version update
        // must not make a dismissed missing-address cue return.
        let unrelatedChange = lodging()
        #expect(engine.suggestion(from: .lodging(unrelatedChange), preferences: relaunched.state) == nil)

        let changedStay = lodging(stayStart: .exact(Date(timeIntervalSince1970: 2_100)))
        let changed = try #require(engine.suggestion(from: .lodging(changedStay), preferences: relaunched.state))
        #expect(changed.evidenceDigest != initial.evidenceDigest)

        let addressAdded = lodging(address: "1403 Irving Street, Rahway, NJ")
        #expect(engine.suggestion(from: .lodging(addressAdded), preferences: relaunched.state) == nil)
    }

    @Test func optOutRemovesImmediatelyAndExternalPackingCannotTriggerSuggestion() throws {
        let engine = fixtureEngine()
        let preferences = LocalSuggestionPreferenceState(enabledKinds: [.departurePacking])
        let current = try #require(engine.suggestion(from: .departure(departure()), preferences: preferences))
        let optedOut = preferences.settingEnabled(false, for: .departurePacking)

        #expect(engine.suggestion(from: .departure(departure()), preferences: optedOut) == nil)
        #expect(engine.suggestion(from: .departure(.init(
            target: current.target,
            attention: .priority,
            reviewState: .reviewed,
            departure: .exact(Date(timeIntervalSince1970: 1_500)),
            packingItems: [.init(
                identity: .init(token: uuid("DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")),
                ownership: .imported,
                isComplete: false
            )],
            reviewedRevision: "review-1"
        )), preferences: preferences) == nil)
    }

    @Test func failedSaveAndResetLeaveTheLastPersistedStateUntouched() throws {
        let store = InMemorySuggestionStateStore()
        let controller = try LocalSuggestionPreferenceController(store: store, clock: FixedSuggestionClock(now: Date(timeIntervalSince1970: 1_000)))
        try controller.setEnabled(true, for: .lodgingAddress)
        let engine = fixtureEngine()
        let suggestion = try #require(engine.suggestion(from: .lodging(lodging()), preferences: controller.state))
        try controller.dismiss(suggestion)
        let beforeFailure = controller.state

        store.shouldFailSave = true
        #expect(throws: InMemorySuggestionStateStore.Error.writeFailed) {
            try controller.setEnabled(true, for: .departurePacking)
        }
        #expect(controller.state == beforeFailure)
        #expect(throws: InMemorySuggestionStateStore.Error.writeFailed) {
            try controller.reset()
        }
        #expect(controller.state == beforeFailure)
        #expect(try LocalSuggestionPreferenceController(store: store, clock: FixedSuggestionClock(now: Date(timeIntervalSince1970: 1_000))).state == beforeFailure)

        store.shouldFailSave = false
        try controller.reset()
        #expect(controller.state == .init())
        #expect(try LocalSuggestionPreferenceController(store: store, clock: FixedSuggestionClock(now: Date(timeIntervalSince1970: 1_000))).state == .init())
    }

    @Test func settingsRestoreEnablesTheKindAndRemovesOnlyTheExactDismissalTogether() throws {
        let store = InMemorySuggestionStateStore()
        let controller = try LocalSuggestionPreferenceController(store: store, clock: FixedSuggestionClock(now: Date(timeIntervalSince1970: 1_000)))
        let engine = fixtureEngine()
        let enabled = LocalSuggestionPreferenceState(enabledKinds: [.departurePacking])
        let suggestion = try #require(engine.suggestion(from: .departure(departure()), preferences: enabled))

        try controller.setEnabled(true, for: .departurePacking)
        try controller.dismiss(suggestion)
        try controller.setEnabled(false, for: .departurePacking)
        let dismissal = try #require(controller.state.dismissals.first)

        try controller.enableAndRestore(dismissal)

        #expect(controller.state.isEnabled(.departurePacking))
        #expect(!controller.state.dismissals.contains(dismissal))
        #expect(try LocalSuggestionPreferenceController(store: store, clock: FixedSuggestionClock(now: Date(timeIntervalSince1970: 1_000))).state == controller.state)
    }

    private func fixtureEngine() -> LocalSuggestionEngine {
        .init(clock: FixedSuggestionClock(now: Date(timeIntervalSince1970: 1_000)))
    }

    private func target() -> LocalSuggestionTargetIdentity {
        .init(token: uuid("AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA"))
    }

    private func lodging(
        target: LocalSuggestionTargetIdentity? = nil,
        stayStart: LocalSuggestionTime = .exact(Date(timeIntervalSince1970: 2_000)),
        address: String? = nil
    ) -> LocalSuggestionLodgingEvidence {
        .init(
            target: target ?? self.target(),
            attention: .priority,
            reviewState: .reviewed,
            stayStart: stayStart,
            reviewedAddress: address
        )
    }

    private func departure() -> LocalSuggestionDepartureEvidence {
        .init(
            target: target(),
            attention: .priority,
            reviewState: .reviewed,
            departure: .exact(Date(timeIntervalSince1970: 1_500)),
            packingItems: [localIncompleteItem()],
            reviewedRevision: "review-1"
        )
    }

    private func localIncompleteItem() -> LocalSuggestionPackingItem {
        .init(
            identity: .init(token: uuid("CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")),
            ownership: .local,
            isComplete: false
        )
    }

    private func uuid(_ string: String) -> UUID {
        UUID(uuidString: string) ?? UUID()
    }
}

private struct FixedSuggestionClock: LocalSuggestionClock {
    let now: Date
}

private final class InMemorySuggestionStateStore: LocalSuggestionStateStoring {
    enum Error: Swift.Error, Equatable {
        case writeFailed
    }

    var persisted = LocalSuggestionPreferenceState()
    var shouldFailSave = false

    func load() throws -> LocalSuggestionPreferenceState {
        persisted
    }

    func save(_ state: LocalSuggestionPreferenceState) throws {
        guard !shouldFailSave else { throw Error.writeFailed }
        persisted = state
    }
}
