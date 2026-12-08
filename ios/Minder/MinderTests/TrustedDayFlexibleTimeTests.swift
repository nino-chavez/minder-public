import Foundation
import Testing
@testable import Minder

struct TrustedDayFlexibleTimeTests {
    private final class FixtureClock: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Date

        init(_ value: Date) { self.value = value }

        func now() -> Date {
            lock.lock()
            defer { lock.unlock() }
            return value
        }

        func set(_ value: Date) {
            lock.lock()
            defer { lock.unlock() }
            self.value = value
        }
    }

    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private let scope = ConfiguredSourceScopeID(rawValue: "personal")
    private let id = SourceEvidenceID(rawValue: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!)

    @Test func allActionsRequireTrustedContextAndMissClosure() throws {
        for action in TrustedDayFlexibleTimeAction.allCases {
            let state: TrustedDayFlexibleTimeReviewState = action == .restore ? .skippedLocally : (action == .undo ? .acceptedLocally : .readyForReview)
            let item = try makeItem(state: state)
            let evaluation = try evaluate()
            var ledger = TrustedDayFlexibleTimeDebugAuthority.ledger()
            #expect(throws: TrustedDayFlexibleTimeValidationError.invalidReviewAction) { _ = try apply(action, item, day: day, evaluation: evaluation, enabled: false, ledger: &ledger) }
            var wrongDay = TrustedDayFlexibleTimeDebugAuthority.ledger()
            #expect(throws: TrustedDayFlexibleTimeValidationError.invalidReviewAction) { _ = try apply(action, item, day: day.addingTimeInterval(86_400), evaluation: evaluation, ledger: &wrongDay) }
        }
        var ledger = TrustedDayFlexibleTimeDebugAuthority.ledger()
        let reviewTime = date(10, 0)
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidReviewAction) { _ = try apply(.miss, try makeItem(skip: .marksMissedWhenWindowCloses, provenanceObserved: reviewTime), day: day, evaluation: try evaluate(observed: reviewTime, issued: reviewTime, now: reviewTime), ledger: &ledger) }
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) { _ = try evaluate(observed: day, issued: day, age: 60, now: day.addingTimeInterval(61)) }
        _ = ledger
    }

    @Test func missedOnlyAfterActionableWindowCloses() throws {
        let observation = date(9, 59)
        let item = try makeItem(skip: .marksMissedWhenWindowCloses, window: try window(9, 0, 10, 0), provenanceObserved: observation)
        #expect(assess(item, evaluation: try evaluate(observed: observation, issued: observation, now: date(9, 59)))?.disposition == .readyForReview)
        #expect(assess(item, evaluation: try evaluate(observed: observation, issued: observation, now: date(10, 0)))?.disposition == .readyForReview)
        #expect(assess(item, evaluation: try evaluate(observed: observation, issued: observation, now: date(10, 1)))?.disposition == .missedAtWindowClose)
        var atLedger = TrustedDayFlexibleTimeDebugAuthority.ledger()
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidReviewAction) { _ = try apply(.miss, item, day: day, evaluation: try evaluate(observed: observation, issued: observation, now: date(10, 0)), ledger: &atLedger) }
        var afterLedger = TrustedDayFlexibleTimeDebugAuthority.ledger()
        let receipt = try apply(.miss, item, day: day, evaluation: try evaluate(observed: observation, issued: observation, now: date(10, 1)), ledger: &afterLedger)
        #expect(receipt.resultingState == .missedLocally)
    }

    @Test func strictDSTWindowAndMoveRejectsSpringAndFall() throws {
        let series = TrustedDayFlexibleTimeSeriesID(rawValue: UUID())
        let spring = localDate(2027, 3, 14), fall = localDate(2027, 11, 7)
        let springItem = try makeItem(series: series, date: "2027-03-14", weekday: 1, window: try window(2, 30, 4, 0), provenanceObserved: spring)
        #expect(assess(springItem, day: spring)?.disposition == .unrepresentableLocalTime)
        let springMove = try makeItem(series: series, date: "2027-03-14", weekday: 1, window: try window(1, 0, 4, 0), provenanceObserved: spring)
        var a = TrustedDayFlexibleTimeDebugAuthority.ledger()
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidMoveTime) { _ = try apply(.move, springMove, day: spring, evaluation: try evaluate(day: spring), ledger: &a, clock: try .init(hour: 2, minute: 30)) }
        let fallItem = try makeItem(series: series, date: "2027-11-07", weekday: 1, window: try window(1, 30, 3, 0), provenanceObserved: fall)
        #expect(assess(fallItem, day: fall)?.disposition == .unrepresentableLocalTime)
        let fallMove = try makeItem(series: series, date: "2027-11-07", weekday: 1, window: try window(0, 30, 3, 0), provenanceObserved: fall)
        var b = TrustedDayFlexibleTimeDebugAuthority.ledger()
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidMoveTime) { _ = try apply(.move, fallMove, day: fall, evaluation: try evaluate(day: fall), ledger: &b, clock: try .init(hour: 1, minute: 30)) }
    }

    @Test func provenanceAndCommitmentTimesMustExactlyMatchEvidence() throws {
        let item = try makeItem()
        let second = SourceEvidenceID(rawValue: UUID())
        #expect(assess(item, evaluation: try evaluate(ids: [id, second]))?.disposition == .readyForReview)
        #expect(assess(try makeItem(provenance: [id, .init(rawValue: UUID())]))?.disposition == .staleEvidence)
        let target = ExactTargetIdentity(kind: .calendarEvent, opaqueID: "flight")
        let commitment = try TrustedDayFixedCommitment(exactTarget: target, start: date(12, 0), end: date(13, 0), ownerScope: scope, sourceVersion: "v1", evidenceIDs: [id])
        let prep = try makeItem(kind: .preparationBuffer, target: target)
        #expect(assess(prep, commitments: [commitment], evaluation: try evaluate(fixed: [commitment], fields: times(commitment.start, commitment.end)))?.disposition == .readyForReview)
        #expect(assess(prep, commitments: [commitment])?.disposition == .staleEvidence)
        #expect(assess(prep, commitments: [commitment], evaluation: try evaluate(fields: times(date(11, 0), commitment.end)))?.disposition == .staleEvidence)
        #expect(assess(prep, commitments: [commitment], evaluation: try evaluate(occurrence: "hotel", fields: times(commitment.start, commitment.end)))?.disposition == .staleEvidence)
        #expect(assess(prep, commitments: [commitment], evaluation: try evaluate(kind: .reminder, fields: times(commitment.start, commitment.end)))?.disposition == .staleEvidence)
    }

    @Test func receiptsAreSeamIssuedAndOperationsCannotReplay() throws {
        let item = try makeItem(), evaluation = try evaluate(), operation = TrustedDayFlexibleTimeOperationID(rawValue: UUID())
        var ledger = TrustedDayFlexibleTimeDebugAuthority.ledger()
        let receipt = try apply(.move, item, day: day, evaluation: evaluation, operation: operation, ledger: &ledger, clock: try .init(hour: 10, minute: 0))
        #expect(receipt.operationID == operation && receipt.priorState == .readyForReview && receipt.resultingState == .acceptedLocally)
        #expect(receipt.proposedLocalStart == date(10, 0) && receipt.sourceWasChanged == false && !receipt.planSignature.isEmpty)
        let replay = try apply(.move, item, day: day, evaluation: evaluation, operation: operation, ledger: &ledger, clock: try .init(hour: 10, minute: 0))
        #expect(replay.lineage == receipt.lineage)
        #expect(item.reviewState == .readyForReview)
    }

    @Test func exactRetiredIDsSurviveCompactionAndGenerationChanges() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td52-exact-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let key = Data(repeating: 3, count: 32)
        var ledger = try #require(TrustedDayFlexibleTimeDebugAuthority.createLedger(journalURL: url, key: key))
        let first = TrustedDayFlexibleTimeOperationID(rawValue: UUID())
        var state: TrustedDayFlexibleTimeReviewState = .readyForReview
        var firstReceipt: TrustedDayFlexibleTimeReviewReceipt?
        var compactedReceipt: TrustedDayFlexibleTimeReviewReceipt?
        // 513 exact transitions force one bounded compaction and a new generation.
        for number in 0...512 {
            let operation = number == 0 ? first : .init(rawValue: UUID())
            let action: TrustedDayFlexibleTimeAction = state == .skippedLocally ? .restore : .skip
            let receipt = try apply(action, try makeItem(state: state), day: day, evaluation: try evaluate(), operation: operation, ledger: &ledger)
            if number == 0 { firstReceipt = receipt }
            if number == 512 { compactedReceipt = receipt }
            state = receipt.resultingState
        }
        let receipt = try #require(firstReceipt)
        #expect(receipt.lineage.generation == 1)
        #expect(try #require(compactedReceipt).lineage.generation == 2)
        #expect(throws: TrustedDayFlexibleTimeValidationError.replayedOperation) {
            _ = try apply(.skip, try makeItem(state: .readyForReview), day: day, evaluation: try evaluate(), operation: first, ledger: &ledger)
        }
    }

    @Test func failedDurableWriteRollsBackAndAllowsTheSameReviewedOperationToRetry() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td52-write-failure-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let key = Data(repeating: 4, count: 32)
        var ledger = try #require(TrustedDayFlexibleTimeDebugAuthority.createLedger(journalURL: url, key: key))
        let operation = TrustedDayFlexibleTimeOperationID(rawValue: UUID())
        TrustedDayFlexibleTimeDebugAuthority.failNextLedgerWrite(journalURL: url)
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try apply(.skip, try makeItem(), day: day, evaluation: try evaluate(), operation: operation, ledger: &ledger)
        }
        let retried = try apply(.skip, try makeItem(), day: day, evaluation: try evaluate(), operation: operation, ledger: &ledger)
        #expect(retried.resultingState == .skippedLocally)
        let reopened = try #require(TrustedDayFlexibleTimeDebugAuthority.openLedger(journalURL: url, key: key))
        _ = reopened
    }

    @Test func operationCannotBeSubstitutedAcrossReviewedDecisionInputs() throws {
        let operation = TrustedDayFlexibleTimeOperationID(rawValue: UUID())
        let item = try makeItem()
        let evaluation = try evaluate()
        let fixed = try TrustedDayFixedCommitment(exactTarget: .init(kind: .calendarEvent, opaqueID: "later"), start: date(12, 0), end: date(13, 0), ownerScope: scope, sourceVersion: "v1", evidenceIDs: [id])
        let fixedEvaluation = try evaluate(occurrence: "later", fixed: [fixed], fields: times(fixed.start, fixed.end))
        var ledger = TrustedDayFlexibleTimeDebugAuthority.ledger()
        _ = try apply(.move, item, day: day, evaluation: evaluation, operation: operation, ledger: &ledger, clock: try .init(hour: 9, minute: 0))
        let alternatives: [(TrustedDayFlexibleTimeAction, TrustedDayFlexibleTimeItem, TrustedDayFlexibleTimeEvaluation, TrustedDayFlexibleTimeClock?, [TrustedDayFixedCommitment])] = [
            (.skip, item, evaluation, nil, []),
            (.move, item, evaluation, try .init(hour: 9, minute: 30), []),
            (.move, try makeItem(series: .init(rawValue: UUID())), evaluation, try .init(hour: 9, minute: 0), []),
            (.move, try makeItem(weekday: 6), evaluation, try .init(hour: 9, minute: 0), []),
            (.move, item, try evaluate(ids: [id, .init(rawValue: UUID())]), try .init(hour: 9, minute: 0), []),
            (.move, item, fixedEvaluation, try .init(hour: 9, minute: 0), [fixed])
        ]
        for alternative in alternatives {
            #expect(throws: TrustedDayFlexibleTimeValidationError.replayedOperation) {
                _ = try apply(alternative.0, alternative.1, day: day, evaluation: alternative.2, operation: operation, ledger: &ledger, clock: alternative.3, commitments: alternative.4)
            }
        }
    }

    @Test func operationCannotSubstituteAnyEvidenceFreshnessVisibilityOrOptionalAxis() throws {
        let operation = TrustedDayFlexibleTimeOperationID(rawValue: UUID())
        let item = try makeItem()
        let baseline = try evaluateExactEvidence()
        var ledger = TrustedDayFlexibleTimeDebugAuthority.ledger()
        _ = try apply(.skip, item, day: day, evaluation: baseline, operation: operation, ledger: &ledger)
        let changed: [TrustedDayFlexibleTimeEvaluation] = [
            try evaluateExactEvidence(recordObservedAt: day.addingTimeInterval(-1)),
            try evaluateExactEvidence(fieldVisibility: .sourceInspectionOnly),
            try evaluateExactEvidence(fieldObservedAt: day.addingTimeInterval(-1)),
            try evaluateExactEvidence(sourceVersion: "v2"),
            try evaluateExactEvidence(occurrence: .init(rawValue: "flight|optional:changed")),
            try evaluateExactEvidence(lastSuccessfulObservationAt: day.addingTimeInterval(-1)),
            try evaluateExactEvidence(recoveryRoute: .action(kind: .viewSource, opaqueRouteID: "source|route:changed"))
        ]
        for alternative in changed {
            #expect(alternative.evidenceSignature != baseline.evidenceSignature)
            #expect(throws: TrustedDayFlexibleTimeValidationError.replayedOperation) {
                _ = try apply(.skip, item, day: day, evaluation: alternative, operation: operation, ledger: &ledger)
            }
        }
    }

    @Test func evidenceSignatureLengthDelimitsAdversarialSourceAndFieldValues() throws {
        let first = try evaluateExactEvidence(occurrence: .init(rawValue: "a|7:field"), fieldReference: "b#c|d")
        let second = try evaluateExactEvidence(occurrence: .init(rawValue: "a"), fieldReference: "7:field|b#c|d")
        #expect(first.evidenceSignature != second.evidenceSignature)
    }

    @Test func evidenceIDsAndFieldVersionsMustBindOneExactFreshSnapshot() throws {
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try evaluateExactEvidence(fieldObservedAt: day.addingTimeInterval(1))
        }
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try evaluateExactEvidence(fieldSourceVersion: "field-v2")
        }

        let firstScope = ConfiguredSourceScope(id: .init(rawValue: "first"), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "first-source"), displayName: "First")
        let secondScope = ConfiguredSourceScope(id: .init(rawValue: "second"), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "second-source"), displayName: "Second")
        let firstID = SourceEvidenceID(rawValue: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
        let secondID = SourceEvidenceID(rawValue: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!)
        let firstSnapshot = SourceSnapshot(id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!, adapterKind: .calendar, configuredScope: firstScope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [firstID])
        let secondSnapshot = SourceSnapshot(id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!, adapterKind: .calendar, configuredScope: secondScope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [secondID])
        let swapped = [
            SourceEvidence(id: secondID, configuredSourceScopeID: firstScope.id, exactSourceIdentity: firstScope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: "a"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1"),
            SourceEvidence(id: firstID, configuredSourceScopeID: secondScope.id, exactSourceIdentity: secondScope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: "b"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1")
        ]
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: firstSnapshot, snapshots: [firstSnapshot, secondSnapshot], evidence: swapped, evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        }

        let duplicateMembership = SourceSnapshot(id: firstSnapshot.id, adapterKind: .calendar, configuredScope: firstScope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [firstID, firstID])
        let firstRecord = SourceEvidence(id: firstID, configuredSourceScopeID: firstScope.id, exactSourceIdentity: firstScope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: "a"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1")
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: duplicateMembership, evidence: [firstRecord], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        }

        let overlappingMembership = SourceSnapshot(id: firstSnapshot.id, adapterKind: .calendar, configuredScope: firstScope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [firstID, secondID])
        let correctlyBound = [
            firstRecord,
            SourceEvidence(id: secondID, configuredSourceScopeID: secondScope.id, exactSourceIdentity: secondScope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: "b"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1")
        ]
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: overlappingMembership, snapshots: [overlappingMembership, secondSnapshot], evidence: correctlyBound, evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        }

        let substitutedContract = SourceEvidence(id: firstID, configuredSourceScopeID: firstScope.id, exactSourceIdentity: firstScope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: "a"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1", contractVersion: .v2)
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: firstSnapshot, evidence: [substitutedContract], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        }

        let substitutedSnapshotContract = SourceSnapshot(id: firstSnapshot.id, adapterKind: .calendar, configuredScope: firstScope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [firstID], contractVersion: .v2)
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: substitutedSnapshotContract, evidence: [firstRecord], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        }

        let allV2Scope = ConfiguredSourceScope(id: firstScope.id, adapterKind: .calendar, exactSourceIdentity: firstScope.exactSourceIdentity, displayName: "First", contractVersion: .v2)
        let allV2Snapshot = SourceSnapshot(id: firstSnapshot.id, adapterKind: .calendar, configuredScope: allV2Scope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [firstID], contractVersion: .v2)
        let allV2Record = SourceEvidence(id: firstID, configuredSourceScopeID: firstScope.id, exactSourceIdentity: firstScope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: "a"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1", contractVersion: .v2)
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: allV2Snapshot, evidence: [allV2Record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        }
    }

    @Test func primarySnapshotMustBeAnExactUnambiguousSignedMember() throws {
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let record = SourceEvidence(id: id, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: .init(rawValue: "flight"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1")
        func snapshot(snapshotID: UUID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!, permission: SourcePermissionState = .authorized, refresh: SourceRefreshState = .current, completeness: SourceCompleteness = .complete, observed: Date = day, recovery: SourceRecoveryRoute = .none, version: String = "v1") -> SourceSnapshot {
            .init(id: snapshotID, adapterKind: .calendar, configuredScope: configured, permissionState: permission, refreshState: refresh, completeness: completeness, observedAt: observed, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: recovery, sourceVersion: version, evidenceIDs: [id])
        }
        let base = snapshot()
        let primarySubstitutions = [
            snapshot(recovery: .action(kind: .viewSource, opaqueRouteID: "changed")),
            snapshot(version: "v2"),
            snapshot(observed: day.addingTimeInterval(-1)),
            snapshot(refresh: .stale),
            snapshot(permission: .denied),
            snapshot(completeness: .partial)
        ]
        for alteredPrimary in primarySubstitutions {
            #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
                _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: alteredPrimary, snapshots: [base], evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
            }
        }
        let duplicateScope = snapshot(snapshotID: UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!)
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: base, snapshots: [base, duplicateScope], evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        }
        let authority = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: base, snapshots: [base], evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        #expect(authority.snapshot == base && authority.snapshots == [base])
    }

    @Test func currentSourceSnapshotRequiresMatchingAdapterAndFreshSuccessfulObservation() throws {
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let record = SourceEvidence(id: id, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: .init(rawValue: "flight"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1")
        func snapshot(adapter: SourceAdapterKind = .calendar, lastSuccess: Date?) -> SourceSnapshot {
            .init(id: UUID(), adapterKind: adapter, configuredScope: configured, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: lastSuccess, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [id])
        }
        for invalid in [
            snapshot(lastSuccess: nil),
            snapshot(lastSuccess: day.addingTimeInterval(-901)),
            snapshot(lastSuccess: day.addingTimeInterval(1)),
            snapshot(adapter: .reminders, lastSuccess: day)
        ] {
            #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
                _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: invalid, evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
            }
        }
    }

    @Test func labeledLastKnownSnapshotCannotMintFlexibleTimeAuthority() throws {
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let record = SourceEvidence(id: id, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: .init(rawValue: "flight"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1")
        let lastKnown = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: configured, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .labeledLastKnown, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [id])
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: lastKnown, evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        }
    }

    @Test func currentnessExpiresWhenTheSuccessfulObservationAgesOut() throws {
        let clock = FixtureClock(day)
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let record = SourceEvidence(id: id, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: .init(rawValue: "flight"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day, sourceVersion: "v1")
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: configured, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day.addingTimeInterval(-899), retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [id])
        let authority = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: snapshot, evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900, policyClock: .init(now: { clock.now() }))
        #expect(authority.expiresAt == day.addingTimeInterval(1))
        _ = try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
        clock.set(day.addingTimeInterval(1))
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
        }
    }

    @Test func currentnessExpiresWhenBoundRecordEvidenceAgesOut() throws {
        let clock = FixtureClock(day)
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let record = SourceEvidence(id: id, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: .init(rawValue: "flight"), recordKind: .calendarEvent, fieldEvidence: [], observedAt: day.addingTimeInterval(-899), sourceVersion: "v1")
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: configured, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [id])
        let authority = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: snapshot, evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900, policyClock: .init(now: { clock.now() }))
        #expect(authority.expiresAt == day.addingTimeInterval(1))
        _ = try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
        clock.set(day.addingTimeInterval(1))
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
        }
    }

    @Test func currentnessExpiresWhenBoundFieldEvidenceAgesOut() throws {
        let clock = FixtureClock(day)
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let field = FieldEvidence(meaning: .start, kind: .sourceField, opaqueFieldReference: "start", valueFingerprint: "start", value: .instant(day), visibility: .activeView, observedAt: day.addingTimeInterval(-899), sourceVersion: "v1")
        let record = SourceEvidence(id: id, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: .init(rawValue: "flight"), recordKind: .calendarEvent, fieldEvidence: [field], observedAt: day, sourceVersion: "v1")
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: configured, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [id])
        let authority = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: snapshot, evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900, policyClock: .init(now: { clock.now() }))
        #expect(authority.expiresAt == day.addingTimeInterval(1))
        _ = try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
        clock.set(day.addingTimeInterval(1))
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidAuthority) {
            _ = try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
        }
    }

    @Test func terminalExactReplayCapacityFailsClosedWithoutForgettingHistory() throws {
        var ledger = TrustedDayFlexibleTimeDebugAuthority.ledger()
        var state: TrustedDayFlexibleTimeReviewState = .readyForReview
        for _ in 0..<2_560 {
            let action: TrustedDayFlexibleTimeAction = state == .skippedLocally ? .restore : .skip
            let receipt = try apply(action, try makeItem(state: state), day: day, evaluation: try evaluate(), ledger: &ledger)
            state = receipt.resultingState
        }
        let action: TrustedDayFlexibleTimeAction = state == .skippedLocally ? .restore : .skip
        #expect(throws: TrustedDayFlexibleTimeValidationError.ledgerCapacityExceeded) {
            _ = try apply(action, try makeItem(state: state), day: day, evaluation: try evaluate(), ledger: &ledger)
        }
    }

    @Test func independentlyOpenedPersistentHandlesSerializeOneExactDecision() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td52-handles-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let key = Data(repeating: 5, count: 32)
        var first = try #require(TrustedDayFlexibleTimeDebugAuthority.createLedger(journalURL: url, key: key))
        var second = try #require(TrustedDayFlexibleTimeDebugAuthority.openLedger(journalURL: url, key: key))
        let item = try makeItem()
        _ = try apply(.skip, item, day: day, evaluation: try evaluate(), operation: .init(rawValue: UUID()), ledger: &first)
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidReviewAction) {
            _ = try apply(.move, item, day: day, evaluation: try evaluate(), operation: .init(rawValue: UUID()), ledger: &second, clock: try .init(hour: 9, minute: 0))
        }
        let reopened = try #require(TrustedDayFlexibleTimeDebugAuthority.openLedger(journalURL: url, key: key))
        _ = reopened
    }

    @Test func durableLedgerReconstructsStateAcrossOpenAndRejectsStaleCaller() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td52-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let key = Data(repeating: 7, count: 32)
        var first = try #require(TrustedDayFlexibleTimeDebugAuthority.createLedger(journalURL: url, key: key))
        let item = try makeItem()
        _ = try apply(.skip, item, day: day, evaluation: try evaluate(), ledger: &first)
        // The old source item is still ready.  It cannot create a second branch.
        #expect(throws: TrustedDayFlexibleTimeValidationError.invalidReviewAction) {
            _ = try apply(.move, item, day: day, evaluation: try evaluate(), ledger: &first, clock: try .init(hour: 10, minute: 0))
        }
        var reopened = try #require(TrustedDayFlexibleTimeDebugAuthority.openLedger(journalURL: url, key: key))
        let skipped = try makeItem(state: .skippedLocally)
        let restored = try apply(.restore, skipped, day: day, evaluation: try evaluate(), ledger: &reopened)
        #expect(restored.priorState == .skippedLocally && restored.resultingState == .restoredForReview)
    }

    @Test func durableLedgerRejectsTamperedEnvelope() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td52-tamper-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let key = Data(repeating: 9, count: 32)
        var ledger = try #require(TrustedDayFlexibleTimeDebugAuthority.createLedger(journalURL: url, key: key))
        _ = try apply(.skip, try makeItem(), day: day, evaluation: try evaluate(), ledger: &ledger)
        var bytes = try Data(contentsOf: url)
        bytes[bytes.startIndex] ^= 1
        try bytes.write(to: url, options: .atomic)
        #expect(TrustedDayFlexibleTimeDebugAuthority.openLedger(journalURL: url, key: key) == nil)
    }

    @Test func signedSemanticMalformedTransitionsFailClosedForEveryActionFamily() {
        // Each fixture is syntactically complete and passes through the private
        // receipt builder.  Only its semantic state/action pairing is wrong.
        let malformed: [(String, String, String, Double?, String, Double, Double)] = [
            ("move", "readyForReview", "acceptedLocally", nil, "mustReviewBeforeSkip", 100, 90),
            ("skip", "readyForReview", "acceptedLocally", nil, "mustReviewBeforeSkip", 100, 90),
            ("miss", "readyForReview", "missedLocally", nil, "mustReviewBeforeSkip", 100, 90),
            ("restore", "readyForReview", "restoredForReview", nil, "mustReviewBeforeSkip", 100, 90),
            ("undo", "readyForReview", "restoredForReview", nil, "mustReviewBeforeSkip", 100, 90)
        ]
        for fixture in malformed {
            #expect(!TrustedDayFlexibleTimeDebugAuthority.acceptsSignedMalformedTransition(action: fixture.0, prior: fixture.1, result: fixture.2, start: fixture.3, skipBehavior: fixture.4, now: fixture.5, windowEnd: fixture.6))
        }
        #expect(TrustedDayFlexibleTimeDebugAuthority.acceptsSignedMalformedTransition(action: "miss", prior: "readyForReview", result: "missedLocally", start: nil, skipBehavior: "marksMissedWhenWindowCloses", now: 100, windowEnd: 90))
    }

    private func assess(_ item: TrustedDayFlexibleTimeItem, day: Date? = nil, commitments: [TrustedDayFixedCommitment] = [], evaluation: TrustedDayFlexibleTimeEvaluation? = nil) -> TrustedDayFlexibleTimeAssessment? { TrustedDayFlexibleTimePlanner.assess(item: item, dayStart: day ?? self.day, fixedCommitments: commitments, evaluation: evaluation ?? (try! evaluate(day: day ?? self.day)), featureEnabled: true) }
    private func apply(_ action: TrustedDayFlexibleTimeAction, _ item: TrustedDayFlexibleTimeItem, day: Date, evaluation: TrustedDayFlexibleTimeEvaluation, enabled: Bool = true, operation: TrustedDayFlexibleTimeOperationID = .init(rawValue: UUID()), ledger: inout TrustedDayFlexibleTimeReviewLedger, clock: TrustedDayFlexibleTimeClock? = nil, commitments: [TrustedDayFixedCommitment] = []) throws -> TrustedDayFlexibleTimeReviewReceipt {
        return try TrustedDayFlexibleTimePlanner.applyLocalReview(action: action, to: item, dayStart: day, fixedCommitments: commitments, evaluation: evaluation, featureEnabled: enabled, operationID: operation, ledger: &ledger, proposedLocalClock: clock)
    }
    private func evaluateExactEvidence(recordObservedAt: Date? = nil, fieldVisibility: FieldVisibility = .activeView, fieldObservedAt: Date? = nil, sourceVersion: String = "v1", fieldSourceVersion: String? = nil, occurrence: OpaqueOccurrenceIdentity? = .init(rawValue: "flight"), lastSuccessfulObservationAt: Date? = nil, recoveryRoute: SourceRecoveryRoute = .none, fieldReference: String = "field") throws -> TrustedDayFlexibleTimeEvaluation {
        let observed = recordObservedAt ?? day
        let field = FieldEvidence(meaning: .title, kind: .sourceField, opaqueFieldReference: fieldReference, valueFingerprint: "fingerprint", value: .text("value"), visibility: fieldVisibility, observedAt: fieldObservedAt ?? day, sourceVersion: fieldSourceVersion ?? sourceVersion)
        let record = SourceEvidence(id: id, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: occurrence, recordKind: .calendarEvent, fieldEvidence: [field], observedAt: observed, sourceVersion: sourceVersion)
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let snapshot = SourceSnapshot(id: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!, adapterKind: .calendar, configuredScope: configured, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: day, lastSuccessfulObservationAt: lastSuccessfulObservationAt ?? day, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: recoveryRoute, sourceVersion: sourceVersion, evidenceIDs: [id])
        let authority = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: snapshot, evidence: [record], evaluatedAt: day, authoritativeNow: day, maximumEvidenceAge: 900)
        return try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
    }
    private func evaluate(day: Date? = nil, observed: Date? = nil, issued: Date? = nil, age: TimeInterval = 900, ids: [SourceEvidenceID]? = nil, occurrence: String = "flight", kind: SourceRecordKind = .calendarEvent, fixed: [TrustedDayFixedCommitment] = [], fields: [FieldEvidence] = [], now: Date? = nil) throws -> TrustedDayFlexibleTimeEvaluation {
        let d = day ?? self.day, observation = observed ?? d, evidenceIDs = ids ?? [id]
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let records = evidenceIDs.map { SourceEvidence(id: $0, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: .init(rawValue: occurrence), recordKind: kind, fieldEvidence: fields, observedAt: observation, sourceVersion: "v1") }
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: configured, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: observation, lastSuccessfulObservationAt: observation, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: evidenceIDs)
        let authority = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: snapshot, evidence: records, fixedCommitments: fixed, evaluatedAt: issued ?? d, authoritativeNow: now ?? (issued ?? d), maximumEvidenceAge: age)
        return try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
    }
    private func makeItem(series: TrustedDayFlexibleTimeSeriesID = .init(rawValue: UUID()), date: String? = nil, weekday: Int? = nil, kind: TrustedDayFlexibleTimeKind = .routine, state: TrustedDayFlexibleTimeReviewState = .readyForReview, skip: TrustedDayFlexibleTimeSkipBehavior = .mustReviewBeforeSkip, window: TrustedDayFlexibleTimeWindow? = nil, provenance: [SourceEvidenceID]? = nil, target: ExactTargetIdentity? = nil, provenanceObserved: Date? = nil) throws -> TrustedDayFlexibleTimeItem { let local = date ?? localString(day); let occurrence = try TrustedDayFlexibleTimeOccurrenceID(seriesID: series, localDate: local); let recurrence: TrustedDayFlexibleTimeRecurrence = weekday.map { try! .validatedWeekly(weekdays: [$0]) } ?? .once; return try .init(seriesID: series, occurrenceID: occurrence, kind: kind, recurrence: recurrence, duration: 1_800, minimumUsefulDuration: 900, allowedWindow: window ?? self.window(9, 0, 11, 0), priority: .normal, skipBehavior: skip, timeZoneIdentifier: "America/Chicago", reviewState: state, provenance: try .init(ownerScope: scope, sourceEvidenceIDs: provenance ?? [id], observedAt: provenanceObserved ?? day), preparationFor: target) }
    private func times(_ start: Date, _ end: Date) -> [FieldEvidence] { [.init(meaning: .start, kind: .sourceField, opaqueFieldReference: "start", valueFingerprint: "start", value: .instant(start), visibility: .activeView, observedAt: day, sourceVersion: "v1"), .init(meaning: .end, kind: .sourceField, opaqueFieldReference: "end", valueFingerprint: "end", value: .instant(end), visibility: .activeView, observedAt: day, sourceVersion: "v1")] }
    private func window(_ a: Int, _ b: Int, _ c: Int, _ d: Int) throws -> TrustedDayFlexibleTimeWindow { try .init(start: .init(hour: a, minute: b), end: .init(hour: c, minute: d)) }
    private func date(_ hour: Int, _ minute: Int) -> Date { localDateComponents(day, hour, minute) }
    private func localDate(_ y: Int, _ m: Int, _ d: Int) -> Date { localDateComponents(Date(timeIntervalSince1970: 0), 12, 0, year: y, month: m, day: d) }
    private func localDateComponents(_ base: Date, _ hour: Int, _ minute: Int, year: Int? = nil, month: Int? = nil, day: Int? = nil) -> Date { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Chicago")!; let p = c.dateComponents([.year, .month, .day], from: base); return c.date(from: DateComponents(timeZone: c.timeZone, year: year ?? p.year, month: month ?? p.month, day: day ?? p.day, hour: hour, minute: minute))! }
    private func localString(_ value: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "America/Chicago")!; f.dateFormat = "yyyy-MM-dd"; return f.string(from: value) }
}
