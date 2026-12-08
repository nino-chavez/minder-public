import Foundation
import Testing
@testable import Minder

struct TrustedDayFocusExecutionTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func productionSeamIsUnavailableAndPlacementReceiptProjectsOneLocalFocus() throws {
        #expect(TrustedDayFocusLedger.unavailable() == nil)
        let (placement, store, _, _) = try placementFixture()
        let block = try TrustedDayTimePlacementEngine().propose(placement, ledger: store)
        let proof = try TrustedDayTimePlacementEngine().focusProof(for: block.id, input: placement, ledger: store)
        let authority = try TrustedDayFocusAuthority.placement(proof: proof, input: placement, ledger: store, evaluatedAt: now, maximumEvidenceAge: 300)
        let ledger = try #require(TrustedDayFocusLedger.createFixture(url: tempURL(), key: Data(repeating: 1, count: 32)))
        let surface = try ledger.surface(.init(focusID: UUID(), authority: authority, reviewAccepted: true, conflicts: false), now: now)
        #expect(surface.why == .reviewedPlacement && surface.localOnly && surface.sourceStatus == .currentComplete)
    }

    @Test func placementFocusRequiresLedgerIssuedCurrentProofNotAReadableReceipt() throws {
        let (placement, store, _, _) = try placementFixture()
        let engine = TrustedDayTimePlacementEngine(), block = try engine.propose(placement, ledger: store)
        _ = try engine.focusProof(for: block.id, input: placement, ledger: store)
        let skip = try engine.operation(kind: .skip, input: placement, ledger: store)
        _ = try engine.apply(skip, to: block, current: placement, ledger: store)
        // `TrustedDayFocusAuthority.placement` has no raw-receipt overload;
        // the ledger also refuses an old readable create receipt after change.
        #expect(throws: TrustedDayTimePlacementError.ledgerUnavailable) { _ = try engine.focusProof(for: block.id, input: placement, ledger: store) }
    }

    @Test func alreadyIssuedPlacementProofIsRejectedAfterThePlanChanges() throws {
        let (placement, store, _, _) = try placementFixture()
        let engine = TrustedDayTimePlacementEngine(), block = try engine.propose(placement, ledger: store)
        let proof = try engine.focusProof(for: block.id, input: placement, ledger: store)
        let skip = try engine.operation(kind: .skip, input: placement, ledger: store)
        _ = try engine.apply(skip, to: block, current: placement, ledger: store)
        #expect(throws: TrustedDayFocusError.reviewRequired) { _ = try TrustedDayFocusAuthority.placement(proof: proof, input: placement, ledger: store, evaluatedAt: now, maximumEvidenceAge: 300) }
    }

    @Test func existingPlacementFocusInputRechecksTD51BeforeIssuingOrApplying() throws {
        let (placement, store, _, _) = try placementFixture()
        let engine = TrustedDayTimePlacementEngine(), block = try engine.propose(placement, ledger: store)
        let proof = try engine.focusProof(for: block.id, input: placement, ledger: store)
        let authority = try TrustedDayFocusAuthority.placement(proof: proof, input: placement, ledger: store, evaluatedAt: now, maximumEvidenceAge: 300)
        let input = TrustedDayFocusInput(focusID: UUID(), authority: authority, reviewAccepted: true, conflicts: false)
        let focus = try #require(TrustedDayFocusLedger.createFixture(url: tempURL(), key: Data(repeating: 10, count: 32)))
        let skip = try engine.operation(kind: .skip, input: placement, ledger: store)
        _ = try engine.apply(skip, to: block, current: placement, ledger: store)
        #expect(throws: TrustedDayFocusError.reviewRequired) { _ = try focus.issue(action: .pauseSuggestion, input: input, now: now) }
        #expect(throws: TrustedDayFocusError.reviewRequired) { _ = try focus.surface(input, now: now) }
    }

    @Test func flexibleReceiptBindsExactJournalOccurrenceAndSourceEvidence() throws {
        let (item, evaluation) = try flexibleFixture()
        var review = TrustedDayFlexibleTimeDebugAuthority.ledger()
        let receipt = try TrustedDayFlexibleTimePlanner.applyLocalReview(action: .move, to: item, dayStart: now, fixedCommitments: [], evaluation: evaluation, featureEnabled: true, operationID: .init(rawValue: UUID()), ledger: &review, proposedLocalClock: try .init(hour: 10, minute: 0))
        let authority = try TrustedDayFocusAuthority.flexible(receipt: receipt, evaluation: evaluation)
        #expect(authority.flexible?.journalID == receipt.lineage.journalID)
        #expect(authority.flexible?.occurrenceID == item.occurrenceID)
        #expect(authority.evidence.map(\.id) == evaluation.authority.evidence.map(\.id))
    }

    @Test func actionReplayCollisionExpiryAndRelaunchAreBounded() throws {
        let authority = try fixtureAuthority()
        let input = TrustedDayFocusInput(focusID: UUID(), authority: authority, reviewAccepted: true, conflicts: false)
        let url = tempURL(), key = Data(repeating: 2, count: 32)
        let first = try #require(TrustedDayFocusLedger.createFixture(url: url, key: key))
        let id = UUID(), operation = try first.issue(id: id, action: .pauseSuggestion, input: input, now: now)
        let receipt = try first.apply(operation, action: .pauseSuggestion, input: input, now: now)
        #expect(!receipt.sourceWasChanged)
        let reopened = try #require(TrustedDayFocusLedger.openFixture(url: url, key: key))
        #expect(try reopened.apply(operation, action: .pauseSuggestion, input: input, now: now.addingTimeInterval(299)) == receipt)
        #expect(throws: TrustedDayFocusError.collision) { _ = try reopened.apply(operation, action: .completeSuggestion, input: input, now: now) }
        let fresh = try reopened.issue(action: .skipSuggestion, input: input, now: now)
        #expect(throws: TrustedDayFocusError.expired) { _ = try reopened.apply(fresh, action: .skipSuggestion, input: input, now: now.addingTimeInterval(300)) }
    }

    @Test func sourceHealthAndReviewGatesFailClosed() throws {
        let valid = try fixtureAuthority()
        let input = TrustedDayFocusInput(focusID: UUID(), authority: valid, reviewAccepted: true, conflicts: false)
        let ledger = try #require(TrustedDayFocusLedger.createFixture(url: tempURL(), key: Data(repeating: 3, count: 32)))
        #expect(throws: TrustedDayFocusError.reviewRequired) { _ = try ledger.surface(.init(focusID: input.focusID, authority: valid, reviewAccepted: false, conflicts: false), now: now) }
        #expect(throws: TrustedDayFocusError.conflict) { _ = try ledger.surface(.init(focusID: input.focusID, authority: valid, reviewAccepted: true, conflicts: true), now: now) }
        #expect(throws: TrustedDayFocusError.unavailable) { _ = try ledger.surface(.init(focusID: UUID(), authority: TrustedDayFocusFixtureAuthorityIssuer.tampered(valid), reviewAccepted: true, conflicts: false), now: now) }
        for changed in invalidAuthorities(from: valid) {
            #expect(throws: TrustedDayFocusError.unavailable) { _ = try ledger.surface(.init(focusID: UUID(), authority: changed, reviewAccepted: true, conflicts: false), now: now) }
        }
    }

    @Test func sealedStoreWrongKeyTamperAndTwoHandlesFailClosed() throws {
        let authority = try fixtureAuthority(), input = TrustedDayFocusInput(focusID: UUID(), authority: authority, reviewAccepted: true, conflicts: false)
        let url = tempURL(), key = Data(repeating: 4, count: 32)
        let one = try #require(TrustedDayFocusLedger.createFixture(url: url, key: key))
        let two = try #require(TrustedDayFocusLedger.openFixture(url: url, key: key))
        let operation = try one.issue(action: .pauseSuggestion, input: input, now: now)
        _ = try two.apply(operation, action: .pauseSuggestion, input: input, now: now)
        #expect(TrustedDayFocusLedger.openFixture(url: url, key: Data(repeating: 5, count: 32)) == nil)
        try Data("tampered".utf8).write(to: url)
        #expect(TrustedDayFocusLedger.openFixture(url: url, key: key) == nil)
    }

    @Test func issuedCapabilityCapacityFailsClosedWithoutForgettingAnOperation() throws {
        let authority = try fixtureAuthority(), input = TrustedDayFocusInput(focusID: UUID(), authority: authority, reviewAccepted: true, conflicts: false)
        let ledger = try #require(TrustedDayFocusLedger.createFixture(url: tempURL(), key: Data(repeating: 6, count: 32)))
        var operations: [TrustedDayFocusOperation] = []
        for _ in 0..<64 { operations.append(try ledger.issue(action: .pauseSuggestion, input: input, now: now)) }
        #expect(throws: TrustedDayFocusError.capacity) { _ = try ledger.issue(action: .pauseSuggestion, input: input, now: now) }
        #expect(try ledger.apply(operations[0], action: .pauseSuggestion, input: input, now: now).sourceWasChanged == false)
    }

    @Test func undoIsExactLocalAndCannotRunTwiceAcrossRelaunch() throws {
        let authority = try fixtureAuthority(), input = TrustedDayFocusInput(focusID: UUID(), authority: authority, reviewAccepted: true, conflicts: false)
        let url = tempURL(), key = Data(repeating: 7, count: 32)
        let ledger = try #require(TrustedDayFocusLedger.createFixture(url: url, key: key))
        let action = try ledger.issue(action: .completeSuggestion, input: input, now: now)
        let completed = try ledger.apply(action, action: .completeSuggestion, input: input, now: now)
        let undo = try ledger.issue(action: .undoSuggestion, input: input, now: now)
        let undone = try ledger.apply(undo, action: .undoSuggestion, input: input, now: now)
        #expect(undone.reversesOperationID == completed.operationID && undone.after == "active" && !undone.sourceWasChanged)
        let reopened = try #require(TrustedDayFocusLedger.openFixture(url: url, key: key))
        #expect(try reopened.apply(undo, action: .undoSuggestion, input: input, now: now) == undone)
        let another = try reopened.issue(action: .undoSuggestion, input: input, now: now)
        #expect(throws: TrustedDayFocusError.undoUnavailable) { _ = try reopened.apply(another, action: .undoSuggestion, input: input, now: now) }
    }

    @Test func debugCapacityHarnessRetiresExactIDsThenStopsWithoutEviction() throws {
        let authority = try fixtureAuthority(), input = TrustedDayFocusInput(focusID: UUID(), authority: authority, reviewAccepted: true, conflicts: false)
        let ledger = try #require(TrustedDayFocusLedger.createFixture(url: tempURL(), key: Data(repeating: 8, count: 32), activeCapacity: 2, retiredCapacity: 4, issuedCapacity: 2))
        var first: TrustedDayFocusOperation?
        for index in 0..<6 {
            let operation = try ledger.issue(id: UUID(), action: .pauseSuggestion, input: input, now: now)
            if index == 0 { first = operation }
            _ = try ledger.apply(operation, action: .pauseSuggestion, input: input, now: now)
        }
        let retained = try #require(first)
        #expect(throws: TrustedDayFocusError.replay) { _ = try ledger.issue(id: retained.id, action: .pauseSuggestion, input: input, now: now) }
        let terminal = try ledger.issue(action: .pauseSuggestion, input: input, now: now)
        #expect(throws: TrustedDayFocusError.capacity) { _ = try ledger.apply(terminal, action: .pauseSuggestion, input: input, now: now) }
    }

    @Test func rolloverRetiresUnconsumedCapabilitiesWithoutStrandingCapacity() throws {
        let authority = try fixtureAuthority(), input = TrustedDayFocusInput(focusID: UUID(), authority: authority, reviewAccepted: true, conflicts: false)
        let ledger = try #require(TrustedDayFocusLedger.createFixture(url: tempURL(), key: Data(repeating: 9, count: 32), activeCapacity: 2, retiredCapacity: 6, issuedCapacity: 3))
        for _ in 0..<2 {
            let operation = try ledger.issue(action: .pauseSuggestion, input: input, now: now)
            _ = try ledger.apply(operation, action: .pauseSuggestion, input: input, now: now)
        }
        let staleID = UUID(), stale = try ledger.issue(id: staleID, action: .pauseSuggestion, input: input, now: now)
        let rollover = try ledger.issue(action: .pauseSuggestion, input: input, now: now)
        _ = try ledger.apply(rollover, action: .pauseSuggestion, input: input, now: now)
        #expect(throws: TrustedDayFocusError.replay) { _ = try ledger.apply(stale, action: .pauseSuggestion, input: input, now: now) }
        #expect(throws: TrustedDayFocusError.replay) { _ = try ledger.issue(id: staleID, action: .pauseSuggestion, input: input, now: now) }
        _ = try ledger.issue(action: .skipSuggestion, input: input, now: now)
    }

    private func placementFixture() throws -> (TrustedDayTimePlacementInput, TrustedDayTimePlacementLedger, URL, TrustedDayTimePlacementLedgerSeal) {
        let evidenceID = SourceEvidenceID(rawValue: UUID())
        let scope = ConfiguredSourceScope(id: .init(rawValue: "tasks"), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "tasks"), displayName: "Tasks")
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: scope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "1", evidenceIDs: [evidenceID])
        let projection = TrustedProjection(id: UUID(), dayViewID: .init(rawValue: UUID()), includedSnapshotIDs: [snapshot.id], sourceStatuses: [.init(configuredScope: scope, permissionState: .authorized, refreshState: .current, completeness: .complete, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none)], relationshipIDs: [], visibleEvidenceIDs: [evidenceID], excludedSourceCount: 0, affectedItemCount: .init(state: .known, value: 0), crossViewConflictDisclosures: [], unresolvedRelationshipIDs: [], viewCompleteness: .current, safetyCoverage: .complete, generatedAt: now, expiresAt: now.addingTimeInterval(600))
        let identity = TrustedDayCapacityExternalIdentity(sourceID: "tasks", objectID: "write", revision: "1")
        let day = TrustedDayCapacityTimeRange(start: now, end: now.addingTimeInterval(8 * 3_600))
        let task = TrustedDayCapacityTask(identity: identity, dueAt: nil, doAt: nil, hardDeadline: nil, estimate: .init(duration: 3_600), priority: nil, dependencies: [], project: nil, context: nil, assignee: nil, completionAuthority: .personOnly)
        let source = TrustedDayCapacitySource(snapshot: snapshot)
        let capacity = TrustedDayCapacityInput(featureEnabled: true, clock: .init(now: now, day: day, timeZoneIdentifier: "America/Chicago"), authority: .init(projection: projection, sources: [source]), tasks: [task], commitments: [], availableWindows: [.init(identity: .init(sourceID: "tasks", objectID: "availability", revision: "1"), time: day)], travelAndPreparation: [], boundaries: [], unknowns: [])
        let authority = try TrustedDayTimePlacementFixtureAuthorityIssuer.issue(snapshot: capacity)
        let input = TrustedDayTimePlacementInput(featureEnabled: true, blockID: UUID(), reviewID: UUID(), taskIdentity: identity, authority: authority, proposedRange: .init(start: now, end: now.addingTimeInterval(3_600)), target: .minderOwnedPlan, effect: .createOrUpdateLocalPlan)
        let url = tempURL(), seal = TrustedDayTimePlacementFixtureLedgerIssuer.issue()
        return (input, try #require(TrustedDayTimePlacementLedger.create(url: url, seal: seal)), url, seal)
    }

    private func flexibleFixture() throws -> (TrustedDayFlexibleTimeItem, TrustedDayFlexibleTimeEvaluation) {
        let id = SourceEvidenceID(rawValue: UUID()), scope = ConfiguredSourceScopeID(rawValue: "personal")
        let configured = ConfiguredSourceScope(id: scope, adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal")
        let field = FieldEvidence(meaning: .title, kind: .sourceField, opaqueFieldReference: "title", valueFingerprint: "title", value: .text("focus"), visibility: .activeView, observedAt: now, sourceVersion: "v1")
        let evidence = SourceEvidence(id: id, configuredSourceScopeID: scope, exactSourceIdentity: .init(rawValue: "source"), occurrenceIdentity: .init(rawValue: "focus"), recordKind: .reminder, fieldEvidence: [field], observedAt: now, sourceVersion: "v1")
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: configured, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [id])
        let authority = try TrustedDayFlexibleTimeDebugAuthority.issue(snapshot: snapshot, evidence: [evidence], evaluatedAt: now, authoritativeNow: now, maximumEvidenceAge: 300)
        let evaluation = try TrustedDayFlexibleTimeDebugAuthority.evaluate(authority: authority)
        let local = localDate(now)
        let series = TrustedDayFlexibleTimeSeriesID(rawValue: UUID())
        let item = try TrustedDayFlexibleTimeItem(seriesID: series, occurrenceID: try .init(seriesID: series, localDate: local), kind: .routine, recurrence: .once, duration: 1_800, minimumUsefulDuration: 900, allowedWindow: try .init(start: .init(hour: 9, minute: 0), end: .init(hour: 11, minute: 0)), priority: .normal, skipBehavior: .mustReviewBeforeSkip, timeZoneIdentifier: "America/Chicago", reviewState: .readyForReview, provenance: try .init(ownerScope: scope, sourceEvidenceIDs: [id], observedAt: now))
        return (item, evaluation)
    }

    private func fixtureAuthority() throws -> TrustedDayFocusAuthority {
        let (item, evaluation) = try flexibleFixture()
        var ledger = TrustedDayFlexibleTimeDebugAuthority.ledger()
        let receipt = try TrustedDayFlexibleTimePlanner.applyLocalReview(action: .move, to: item, dayStart: now, fixedCommitments: [], evaluation: evaluation, featureEnabled: true, operationID: .init(rawValue: UUID()), ledger: &ledger, proposedLocalClock: try .init(hour: 10, minute: 0))
        return try TrustedDayFocusAuthority.flexible(receipt: receipt, evaluation: evaluation)
    }

    private func invalidAuthorities(from authority: TrustedDayFocusAuthority) -> [TrustedDayFocusAuthority] {
        let source = authority.snapshots[0]
        func changed(_ snapshot: SourceSnapshot) -> TrustedDayFocusAuthority { TrustedDayFocusFixtureAuthorityIssuer.altered(authority, snapshots: [snapshot]) }
        func base(permission: SourcePermissionState? = nil, refresh: SourceRefreshState? = nil, completeness: SourceCompleteness? = nil, policy: RetainedEvidencePolicy? = nil, issue: SourceIssueReason?? = nil, observed: Date? = nil, success: Date?? = nil, version: String? = nil, evidenceIDs: [SourceEvidenceID]? = nil) -> SourceSnapshot { .init(id: source.id, adapterKind: source.adapterKind, configuredScope: source.configuredScope, permissionState: permission ?? source.permissionState, refreshState: refresh ?? source.refreshState, completeness: completeness ?? source.completeness, observedAt: observed ?? source.observedAt, lastSuccessfulObservationAt: success ?? source.lastSuccessfulObservationAt, retainedEvidencePolicy: policy ?? source.retainedEvidencePolicy, issueReason: issue ?? source.issueReason, recoveryRoute: source.recoveryRoute, sourceVersion: version ?? source.sourceVersion, evidenceIDs: evidenceIDs ?? source.evidenceIDs) }
        return [changed(base(permission: .denied)), changed(base(refresh: .stale)), changed(base(completeness: .partial)), changed(base(policy: .labeledLastKnown)), changed(base(issue: .refreshFailed)), changed(base(observed: now.addingTimeInterval(-301))), changed(base(success: now.addingTimeInterval(-301))), changed(base(version: "v2")), changed(base(evidenceIDs: []))]
    }

    private func tempURL() -> URL { let url = URL.temporaryDirectory.appending(path: "td57-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }; return url }
    private func localDate(_ value: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "America/Chicago")!; f.dateFormat = "yyyy-MM-dd"; return f.string(from: value) }
}
