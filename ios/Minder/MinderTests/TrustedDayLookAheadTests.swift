import Foundation
import Testing
@testable import Minder

struct TrustedDayLookAheadTests {
    private let now = Date(timeIntervalSinceReferenceDate: 900_000_000)

    @Test func currentCompleteSourcesProduceOneBoundedReturnToTodayResult() throws {
        let result = try TrustedDayLookAheadPlanner.prepare(authority(), now: now)
        #expect(result.horizon == .tomorrow)
        #expect(result.returnToToday)
        #expect(result.sourceSnapshotIDs.count == 1)
    }

    @Test func stalePartialUnknownAndTripReadinessFailClosed() throws {
        #expect(throws: TrustedDayLookAheadError.unavailable) { _ = try TrustedDayLookAheadPlanner.prepare(try authority(expires: now), now: now) }
        #expect(throws: TrustedDayLookAheadError.staleAuthority) { _ = try TrustedDayLookAheadPlanner.prepare(try authority(observedAt: now.addingTimeInterval(1)), now: now) }
        #expect(throws: TrustedDayLookAheadError.unavailable) { _ = try TrustedDayLookAheadPlanner.prepare(try authority(load: .indeterminate), now: now) }
        #expect(throws: TrustedDayLookAheadError.unavailable) { _ = try TrustedDayLookAheadPlanner.prepare(try authority(trip: .stale), now: now) }
    }

    @Test func labeledLastKnownSourceFailsClosed() throws {
        #expect(throws: TrustedDayLookAheadError.staleAuthority) {
            _ = try TrustedDayLookAheadPlanner.prepare(try authority(retainedEvidencePolicy: .labeledLastKnown), now: now)
        }
    }

    @Test func tripProvenanceMustBindToAnExactSourceScopeAndVersion() throws {
        let scope = ConfiguredSourceScope(id: .init(rawValue: "calendar"), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Calendar")
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: scope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [])
        let capacity = TrustedDayCapacityAssessment(state: .feasible, availableDuration: 3600, estimatedWorkDuration: 0, taskReports: [], risks: [], evidence: .init(taskIdentities: [], commitmentIdentities: [], reservationIdentities: [], sourceIdentities: []))
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: .trip, selectedDay: now, timeZoneIdentifier: "America/Chicago", generatedAt: now, expiresAt: now.addingTimeInterval(60), sources: [.init(snapshot: snapshot, expiresAt: now.addingTimeInterval(60))], capacity: capacity, trips: [.init(identity: "trip", timeZoneIdentifier: "America/Chicago", startsAt: now, readiness: .ready, sourceScopeID: scope.id, sourceVersion: "substituted")])
        }
    }

    @Test func horizonAndFlexibleReceiptMustBindToTheExactTrustedGraph() throws {
        let base = try authority()
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: .tomorrow, selectedDay: now, timeZoneIdentifier: "America/Chicago", generatedAt: now, expiresAt: now.addingTimeInterval(60), sources: base.sources, capacity: base.capacity.debugAssessment, trips: base.trips)
        }
        let unrelatedSource = TrustedDayLookAheadSource(snapshot: SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: ConfiguredSourceScope(id: .init(rawValue: "other"), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "other"), displayName: "Other"), permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: []), expiresAt: now.addingTimeInterval(60))
        let unrelated = TrustedDayLookAheadDebugAuthority.flexibleReceipt(source: unrelatedSource, expiresAt: now.addingTimeInterval(60))
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: .tomorrow, selectedDay: now.addingTimeInterval(86400), timeZoneIdentifier: "America/Chicago", generatedAt: now, expiresAt: now.addingTimeInterval(60), sources: base.sources, capacity: base.capacity.debugAssessment, flexibleReceipts: [unrelated], trips: base.trips)
        }
        let expired = TrustedDayLookAheadDebugAuthority.flexibleReceipt(source: base.sources[0], expiresAt: now)
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: .tomorrow, selectedDay: now.addingTimeInterval(86400), timeZoneIdentifier: "America/Chicago", generatedAt: now, expiresAt: now.addingTimeInterval(60), sources: base.sources, capacity: base.capacity.debugAssessment, flexibleReceipts: [expired], trips: base.trips)
        }
    }

    @Test func reviewIsExactReplayCollisionReversibleAndBounded() throws {
        let result = try TrustedDayLookAheadPlanner.prepare(authority(), now: now)
        var ledger = try TrustedDayLookAheadDebugReviewLedger.create(key: key); let id = UUID()
        let first = try ledger.review(operationID: id, result: result, action: .openToday, now: now)
        #expect(try ledger.review(operationID: id, result: result, action: .openToday, now: now) == first)
        #expect(throws: TrustedDayLookAheadError.collision) { _ = try ledger.review(operationID: id, result: result, action: .dismiss, now: now) }
        #expect(try ledger.undo(operationID: id, now: now).undone)
        #expect(throws: TrustedDayLookAheadError.replay) { _ = try ledger.undo(operationID: id, now: now) }
        #expect(throws: TrustedDayLookAheadError.replay) { _ = try ledger.review(operationID: id, result: result, action: .openToday, now: now) }
    }

    @Test func receiptIntentAndJournalLineageCannotBeSubstitutedDuringReplay() throws {
        let base = try authority()
        let operationID = UUID()
        let journalID = UUID()
        let original = TrustedDayLookAheadDebugAuthority.flexibleReceipt(operationID: operationID, source: base.sources[0], expiresAt: base.expiresAt, evidenceSeed: "same", intentSeed: "original", journalID: journalID)
        let changedIntent = TrustedDayLookAheadDebugAuthority.flexibleReceipt(operationID: operationID, source: base.sources[0], expiresAt: base.expiresAt, evidenceSeed: "same", intentSeed: "substituted", journalID: journalID)
        let changedJournal = TrustedDayLookAheadDebugAuthority.flexibleReceipt(operationID: operationID, source: base.sources[0], expiresAt: base.expiresAt, evidenceSeed: "same", intentSeed: "original", journalID: UUID())
        let changedSequence = TrustedDayLookAheadDebugAuthority.flexibleReceipt(operationID: operationID, source: base.sources[0], lineageSequence: 1, expiresAt: base.expiresAt, evidenceSeed: "same", intentSeed: "original", journalID: journalID)
        let originalResult = try TrustedDayLookAheadPlanner.prepare(try TrustedDayLookAheadDebugAuthority.issue(horizon: base.horizon, selectedDay: base.selectedDay, timeZoneIdentifier: base.timeZoneIdentifier, generatedAt: base.generatedAt, expiresAt: base.expiresAt, sources: base.sources, capacity: base.capacity.debugAssessment, flexibleReceipts: [original], trips: base.trips), now: now)
        let intentResult = try TrustedDayLookAheadPlanner.prepare(try TrustedDayLookAheadDebugAuthority.issue(horizon: base.horizon, selectedDay: base.selectedDay, timeZoneIdentifier: base.timeZoneIdentifier, generatedAt: base.generatedAt, expiresAt: base.expiresAt, sources: base.sources, capacity: base.capacity.debugAssessment, flexibleReceipts: [changedIntent], trips: base.trips), now: now)
        let journalResult = try TrustedDayLookAheadPlanner.prepare(try TrustedDayLookAheadDebugAuthority.issue(horizon: base.horizon, selectedDay: base.selectedDay, timeZoneIdentifier: base.timeZoneIdentifier, generatedAt: base.generatedAt, expiresAt: base.expiresAt, sources: base.sources, capacity: base.capacity.debugAssessment, flexibleReceipts: [changedJournal], trips: base.trips), now: now)
        let sequenceResult = try TrustedDayLookAheadPlanner.prepare(try TrustedDayLookAheadDebugAuthority.issue(horizon: base.horizon, selectedDay: base.selectedDay, timeZoneIdentifier: base.timeZoneIdentifier, generatedAt: base.generatedAt, expiresAt: base.expiresAt, sources: base.sources, capacity: base.capacity.debugAssessment, flexibleReceipts: [changedSequence], trips: base.trips), now: now)
        var ledger = try TrustedDayLookAheadDebugReviewLedger.create(key: key)
        _ = try ledger.review(operationID: UUID(), result: originalResult, action: .openToday, now: now)
        let reviewID = UUID()
        _ = try ledger.review(operationID: reviewID, result: originalResult, action: .openToday, now: now)
        #expect(throws: TrustedDayLookAheadError.collision) { _ = try ledger.review(operationID: reviewID, result: intentResult, action: .openToday, now: now) }
        #expect(throws: TrustedDayLookAheadError.collision) { _ = try ledger.review(operationID: reviewID, result: journalResult, action: .openToday, now: now) }
        #expect(throws: TrustedDayLookAheadError.collision) { _ = try ledger.review(operationID: reviewID, result: sequenceResult, action: .openToday, now: now) }
    }

    @Test func capacityAuthorityBindsAssessmentEvidenceSourceFreshnessGenerationAndExpiry() throws {
        let base = try authority()
        let changedAssessment = TrustedDayCapacityAssessment(state: .feasible, availableDuration: 7200, estimatedWorkDuration: 0, taskReports: [], risks: [], evidence: .init(taskIdentities: [], commitmentIdentities: [], reservationIdentities: [], sourceIdentities: []))
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: base.horizon, selectedDay: base.selectedDay, timeZoneIdentifier: base.timeZoneIdentifier, generatedAt: base.generatedAt, expiresAt: base.expiresAt, sources: base.sources, capacity: changedAssessment, trips: base.trips, generation: 1, evidenceDigestOverride: String(repeating: "a", count: 64))
        }
    }

    @Test func capacityProofCannotMoveAcrossHorizonDayZoneOrClock() throws {
        let base = try authority()
        let proof = TrustedDayLookAheadDebugAuthority.capacityProof(in: base)
        let assessment = base.capacity.debugAssessment
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: .week, selectedDay: base.selectedDay, timeZoneIdentifier: base.timeZoneIdentifier, generatedAt: base.generatedAt, expiresAt: base.expiresAt, sources: base.sources, capacity: assessment, trips: base.trips, evidenceDigestOverride: proof)
        }
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: .week, selectedDay: base.selectedDay.addingTimeInterval(86_400), timeZoneIdentifier: base.timeZoneIdentifier, generatedAt: base.generatedAt, expiresAt: base.expiresAt, sources: base.sources, capacity: assessment, trips: base.trips, evidenceDigestOverride: proof)
        }
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: .week, selectedDay: base.selectedDay, timeZoneIdentifier: "America/New_York", generatedAt: base.generatedAt, expiresAt: base.expiresAt, sources: base.sources, capacity: assessment, trips: base.trips, evidenceDigestOverride: proof)
        }
        #expect(throws: TrustedDayLookAheadError.unavailable) {
            _ = try TrustedDayLookAheadDebugAuthority.issue(horizon: .week, selectedDay: base.selectedDay, timeZoneIdentifier: base.timeZoneIdentifier, generatedAt: base.generatedAt.addingTimeInterval(1), expiresAt: base.expiresAt, sources: base.sources, capacity: assessment, trips: base.trips, evidenceDigestOverride: proof)
        }
    }

    @Test func reviewedResultCannotBeSubstitutedExpiredOrReopenedWithTamperedState() throws {
        let result = try TrustedDayLookAheadPlanner.prepare(authority(), now: now)
        var ledger = try TrustedDayLookAheadDebugReviewLedger.create(key: key)
        let operationID = UUID()
        _ = try ledger.review(operationID: operationID, result: result, action: .openToday, now: now)
        let changedHorizon = TrustedDayLookAheadResult(horizon: .week, selectedDay: result.selectedDay, timeZoneIdentifier: result.timeZoneIdentifier, generatedAt: result.generatedAt, expiresAt: result.expiresAt, sourceSnapshotIDs: result.sourceSnapshotIDs, sourceProvenance: result.sourceProvenance, load: result.load, risks: result.risks, flexibleReviewReceipts: result.flexibleReviewReceipts, trips: result.trips, returnToToday: result.returnToToday)
        #expect(throws: TrustedDayLookAheadError.collision) { _ = try ledger.review(operationID: operationID, result: changedHorizon, action: .openToday, now: now) }
        #expect(throws: TrustedDayLookAheadError.staleAuthority) { _ = try ledger.review(operationID: UUID(), result: result, action: .openToday, now: result.expiresAt) }
        var sealed = try ledger.sealedState(); sealed[sealed.startIndex] ^= 0x01
        #expect(throws: TrustedDayLookAheadError.unavailable) { _ = try TrustedDayLookAheadDebugReviewLedger.open(sealed, key: key) }
    }

    @Test func sealedReceiptSurvivesRelaunchAndCapacityFailsClosed() throws {
        let result = try TrustedDayLookAheadPlanner.prepare(authority(), now: now)
        var ledger = try TrustedDayLookAheadDebugReviewLedger.create(key: key)
        let first = UUID()
        _ = try ledger.review(operationID: first, result: result, action: .dismiss, now: now)
        var reopened = try TrustedDayLookAheadDebugReviewLedger.open(ledger.sealedState(), key: key)
        #expect(try reopened.review(operationID: first, result: result, action: .dismiss, now: now).action == .dismiss)
        for _ in 0..<255 { _ = try reopened.review(operationID: UUID(), result: result, action: .dismiss, now: now) }
        #expect(throws: TrustedDayLookAheadError.capacity) { _ = try reopened.review(operationID: UUID(), result: result, action: .dismiss, now: now) }
    }

    private func authority(expires: Date? = nil, observedAt: Date? = nil, retainedEvidencePolicy: RetainedEvidencePolicy = .doNotDisplay, load: TrustedDayCapacityLoadState = .feasible, trip: TrustedDayLookAheadReadiness = .ready) throws -> TrustedDayLookAheadAuthority {
        let scope = ConfiguredSourceScope(id: .init(rawValue: "calendar"), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Calendar")
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: scope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: observedAt ?? now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: retainedEvidencePolicy, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [])
        let evidence = TrustedDayCapacityEvidence(taskIdentities: [], commitmentIdentities: [], reservationIdentities: [], sourceIdentities: [])
        let capacity = TrustedDayCapacityAssessment(state: load, availableDuration: 3600, estimatedWorkDuration: 0, taskReports: [], risks: [], evidence: evidence)
        return try TrustedDayLookAheadDebugAuthority.issue(horizon: .tomorrow, selectedDay: now.addingTimeInterval(86400), timeZoneIdentifier: "America/Chicago", generatedAt: now, expiresAt: expires ?? now.addingTimeInterval(60), sources: [.init(snapshot: snapshot, expiresAt: now.addingTimeInterval(60))], capacity: capacity, trips: [.init(identity: "trip", timeZoneIdentifier: "America/Chicago", startsAt: now.addingTimeInterval(86400), readiness: trip, sourceScopeID: scope.id, sourceVersion: "v1")])
    }

    private var key: Data { Data(repeating: 0x2a, count: 32) }
}
