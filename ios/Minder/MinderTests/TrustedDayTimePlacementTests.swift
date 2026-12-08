import Foundation
import Testing
@testable import Minder

struct TrustedDayTimePlacementTests {
    private final class MutableClock: @unchecked Sendable {
        private let lock = NSLock(); private var value: Date
        init(_ value: Date) { self.value = value }
        func now() -> Date { lock.lock(); defer { lock.unlock() }; return value }
        func advance(to value: Date) { lock.lock(); defer { lock.unlock() }; self.value = value }
    }
    @Test func productionAuthorityAndLedgerAreUnavailableByDefault() {
        #expect(TrustedDayTimePlacementRuntimeAuthority.unavailable() == nil)
        #expect(TrustedDayTimePlacementLedger.unavailable() == nil)
    }

    @Test func ledgerFailsClosedForWrongKeyAndMalformedPersistence() throws {
        let url = URL.temporaryDirectory.appending(path: "td51-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let seal = TrustedDayTimePlacementFixtureLedgerIssuer.issue()
        _ = try #require(TrustedDayTimePlacementLedger.create(url: url, seal: seal))
        try Data("malformed".utf8).write(to: url)
        #expect(TrustedDayTimePlacementLedger(url: url, seal: seal) == nil)
    }

    @Test func deletedAndWrongKeyPlansFailClosed() throws {
        let url = URL.temporaryDirectory.appending(path: "td51-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let first = TrustedDayTimePlacementFixtureLedgerIssuer.issue()
        let other = TrustedDayTimePlacementFixtureLedgerIssuer.issue()
        _ = try #require(TrustedDayTimePlacementLedger.create(url: url, seal: first))
        #expect(TrustedDayTimePlacementLedger.open(url: url, seal: other) == nil)
        try FileManager.default.removeItem(at: url)
        #expect(TrustedDayTimePlacementLedger.open(url: url, seal: first) == nil)
        #expect(TrustedDayTimePlacementLedger(url: url, seal: first) == nil)
    }

    @Test func createFailsClosedWhenItsParentDoesNotAlreadyExist() {
        let url = URL.temporaryDirectory.appending(path: "td51-missing-\(UUID())/plan.json")
        #expect(TrustedDayTimePlacementLedger.create(url: url, seal: TrustedDayTimePlacementFixtureLedgerIssuer.issue()) == nil)
    }

    @Test func independentlyOpenedHandlesReloadAndRejectConflictingBlocks() throws {
        let (first, firstHandle, url, seal) = try fixture(hours: 1)
        let secondHandle = try #require(TrustedDayTimePlacementLedger.open(url: url, seal: seal))
        let engine = TrustedDayTimePlacementEngine()
        let firstBlock = try engine.propose(first, ledger: firstHandle)
        let second = revised(first, blockID: UUID(), range: .init(start: first.proposedRange.end, end: first.proposedRange.end.addingTimeInterval(3_600)))
        let secondBlock = try engine.propose(second, ledger: secondHandle)
        #expect(try firstHandle.block(id: secondBlock.id, input: second) == secondBlock)
        let conflict = revised(first, blockID: UUID(), range: first.proposedRange)
        #expect(throws: TrustedDayTimePlacementError.duplicateConflict) { try engine.propose(conflict, ledger: firstHandle) }
        #expect(try secondHandle.block(id: firstBlock.id, input: first) == firstBlock)
    }

    @Test func injectedAtomicWriteFailureConsumesNeitherMutationNorReceipt() throws {
        let (input, ledger, url, seal) = try fixture(hours: 1)
        let engine = TrustedDayTimePlacementEngine()
        let original = try engine.propose(input, ledger: ledger)
        TrustedDayTimePlacementLedger.failNextFixtureWrite(at: url)
        let operation = try engine.operation(kind: .skip, input: input, ledger: ledger)
        #expect(throws: TrustedDayTimePlacementError.corruptLedger) { try engine.apply(operation, to: original, current: input, ledger: ledger) }
        let reopened = try #require(TrustedDayTimePlacementLedger.open(url: url, seal: seal))
        #expect(try reopened.block(id: original.id, input: input) == original)
        _ = try engine.apply(operation, to: original, current: input, ledger: reopened)
    }

    @Test func policyClockRechecksProjectionExpiryAtMutationTime() throws {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let (input, ledger, _, _) = try fixture(hours: 1, start: start, policyNow: start.addingTimeInterval(3_601))
        #expect(throws: TrustedDayTimePlacementError.authorityUnavailable) { try TrustedDayTimePlacementEngine().propose(input, ledger: ledger) }
    }

    @Test func absoluteDSTArithmeticPreservesGapAndFoldDuration() {
        let zone = TimeZone(identifier: "America/Chicago")!
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let gapStart = calendar.date(from: .init(year: 2027, month: 3, day: 14, hour: 1))!
        let gapEnd = calendar.date(from: .init(year: 2027, month: 3, day: 14, hour: 4))!
        #expect(gapEnd.timeIntervalSince(gapStart) == 2 * 3_600)
        let foldStart = calendar.date(from: .init(year: 2027, month: 11, day: 7, hour: 0))!
        let foldEnd = calendar.date(from: .init(year: 2027, month: 11, day: 7, hour: 3))!
        #expect(foldEnd.timeIntervalSince(foldStart) == 4 * 3_600)
    }

    @Test func DSTGapAndFoldRunThroughThePlacementEngine() throws {
        let zone = TimeZone(identifier: "America/Chicago")!
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let gap = try #require(calendar.date(from: .init(year: 2027, month: 3, day: 14, hour: 1)))
        let fold = try #require(calendar.date(from: .init(year: 2027, month: 11, day: 7, hour: 0)))
        let (gapInput, gapStore, _, _) = try fixture(hours: 2, start: gap)
        let (foldInput, foldStore, _, _) = try fixture(hours: 4, start: fold)
        let gapBlock = try TrustedDayTimePlacementEngine().propose(gapInput, ledger: gapStore)
        let foldBlock = try TrustedDayTimePlacementEngine().propose(foldInput, ledger: foldStore)
        #expect(gapBlock.range.end.timeIntervalSince(gapBlock.range.start) == 2 * 3_600)
        #expect(foldBlock.range.end.timeIntervalSince(foldBlock.range.start) == 4 * 3_600)
    }

    @Test func splitUndoRestoresParentAndRemovesEveryChild() throws {
        let (input, store, _, _) = try fixture(hours: 2)
        let engine = TrustedDayTimePlacementEngine()
        let original = try engine.propose(input, ledger: store)
        let middle = original.range.start.addingTimeInterval(3_600)
        let split = try engine.apply(try engine.operation(kind: .split([.init(start: original.range.start, end: middle), .init(start: middle, end: original.range.end)]), input: input, ledger: store), to: original, current: input, ledger: store)
        #expect(split.createdBlocks.count == 1)
        _ = try store.block(id: split.createdBlocks[0].id, input: input)
        let beforeUndo = try engine.receipt(for: split.operation.id, input: input, ledger: store)
        #expect(try engine.undo(split, current: split.after, input: input, ledger: store) == original)
        let afterUndo = try engine.receipt(for: split.operation.id, input: input, ledger: store)
        #expect(afterUndo.undone)
        #expect(afterUndo.resultDigest != beforeUndo.resultDigest)
        #expect(afterUndo.beforeRange == original.range)
        #expect(afterUndo.beforeState == .planned)
        #expect(throws: TrustedDayTimePlacementError.ledgerUnavailable) { try store.block(id: split.createdBlocks[0].id, input: input) }
    }

    @Test func replayCollisionAndRelaunchUseTheSameReceipt() throws {
        let (input, store, url, seal) = try fixture(hours: 1)
        let engine = TrustedDayTimePlacementEngine(); let block = try engine.propose(input, ledger: store)
        let id = UUID(); let mutation = try engine.apply(try engine.operation(id: id, kind: .skip, input: input, ledger: store), to: block, current: input, ledger: store)
        #expect(try engine.apply(mutation.operation, to: block, current: input, ledger: store) == mutation)
        #expect(throws: TrustedDayTimePlacementError.operationCollision) { try engine.apply(try engine.operation(id: id, kind: .remove, input: input, ledger: store), to: block, current: input, ledger: store) }
        let reopened = try #require(TrustedDayTimePlacementLedger.open(url: url, seal: seal))
        #expect(try reopened.block(id: block.id, input: input) == mutation.after)
        let receipt = try engine.receipt(for: id, input: input, ledger: reopened)
        #expect(receipt.operationID == id)
        #expect(receipt.action == "skip")
        #expect(receipt.beforeID == block.id)
        #expect(receipt.afterID == mutation.after.id)
        #expect(receipt.authorityDigest == input.authority.digest)
    }

    @Test func creationIsSealedAndExactAcrossRelaunch() throws {
        let (input, store, url, seal) = try fixture(hours: 1)
        let engine = TrustedDayTimePlacementEngine()
        let created = try engine.propose(input, ledger: store)
        let replay = try engine.propose(input, ledger: store)
        #expect(replay == created)
        let reopened = try #require(TrustedDayTimePlacementLedger.open(url: url, seal: seal))
        let receipt = try engine.receipt(for: created.id, input: input, ledger: reopened)
        #expect(receipt.action == "create")
        #expect(receipt.beforeID == nil)
        #expect(receipt.afterID == created.id)
        #expect(try engine.propose(input, ledger: reopened) == created)
    }

    @Test func everyTransitionAndUndoAreReceiptBound() throws {
        let (input, ledger, _, _) = try fixture(hours: 1)
        let engine = TrustedDayTimePlacementEngine(); let original = try engine.propose(input, ledger: ledger)
        let locked = try engine.apply(try engine.operation(kind: .lock, input: input, ledger: ledger), to: original, current: input, ledger: ledger)
        #expect(locked.after.locked)
        #expect(try engine.undo(locked, current: locked.after, input: input, ledger: ledger) == original)
        let skipped = try engine.apply(try engine.operation(kind: .skip, input: input, ledger: ledger), to: original, current: input, ledger: ledger)
        let restored = try engine.apply(try engine.operation(kind: .restore, input: input, ledger: ledger), to: skipped.after, current: input, ledger: ledger)
        let removed = try engine.apply(try engine.operation(kind: .remove, input: input, ledger: ledger), to: restored.after, current: input, ledger: ledger)
        #expect(removed.after.state == .removed)
        #expect(try engine.undo(removed, current: removed.after, input: input, ledger: ledger).state == .planned)
    }

    @Test func invalidWindowFixedConflictAndWrongTargetNeverWrite() throws {
        let (input, ledger, _, _) = try fixture(hours: 1)
        let engine = TrustedDayTimePlacementEngine(); let original = try engine.propose(input, ledger: ledger)
        let outside = TrustedDayCapacityTimeRange(start: input.authority.snapshot.clock.day.end, end: input.authority.snapshot.clock.day.end.addingTimeInterval(3_600))
        #expect(throws: TrustedDayTimePlacementError.outsideAllowedWindow) { try engine.apply(try engine.operation(kind: .move(outside), input: input, ledger: ledger), to: original, current: input, ledger: ledger) }
        let wrong = TrustedDayTimePlacementInput(featureEnabled: true, blockID: original.id, reviewID: input.reviewID, taskIdentity: input.taskIdentity, authority: input.authority, proposedRange: input.proposedRange, target: .calendar, effect: .createOrUpdateLocalPlan)
        #expect(throws: TrustedDayTimePlacementError.externalWriteNotAllowed) { try engine.apply(try engine.operation(kind: .skip, input: input, ledger: ledger), to: original, current: wrong, ledger: ledger) }
        #expect(try ledger.block(id: original.id, input: input) == original)
    }

    @Test func splitRejectsWrongParentAndOverlappingChildren() throws {
        let (input, ledger, _, _) = try fixture(hours: 2)
        let engine = TrustedDayTimePlacementEngine(); let original = try engine.propose(input, ledger: ledger)
        let middle = original.range.start.addingTimeInterval(3_600)
        #expect(throws: TrustedDayTimePlacementError.invalidSplit) { try engine.apply(try engine.operation(kind: .split([original.range, .init(start: middle, end: original.range.end)]), input: input, ledger: ledger), to: original, current: input, ledger: ledger) }
        let wrong = TrustedDayWorkBlock(id: UUID(), task: original.task, range: original.range, sourceEvidence: original.sourceEvidence, target: original.target, effect: original.effect, state: .planned, locked: false, parentBlockID: nil)
        #expect(throws: TrustedDayTimePlacementError.evidenceChanged) { try engine.apply(try engine.operation(kind: .skip, input: input, ledger: ledger), to: wrong, current: input, ledger: ledger) }
    }

    @Test func deterministicFailureDoesNotConsumeCreationReceipt() throws {
        let (input, ledger, url, seal) = try fixture(hours: 1)
        TrustedDayTimePlacementLedger.failNextFixtureWrite(at: url)
        #expect(throws: TrustedDayTimePlacementError.corruptLedger) { try TrustedDayTimePlacementEngine().propose(input, ledger: ledger) }
        let reopened = try #require(TrustedDayTimePlacementLedger.open(url: url, seal: seal))
        let created = try TrustedDayTimePlacementEngine().propose(input, ledger: reopened)
        #expect(created.id == input.blockID)
    }

    @Test func generationAndExpiryBoundEveryIssuedMutationCapability() throws {
        let (input, ledger, _, _) = try fixture(hours: 1)
        let engine = TrustedDayTimePlacementEngine(); let original = try engine.propose(input, ledger: ledger)
        let issued = try engine.operation(kind: .skip, input: input, ledger: ledger)
        #expect(throws: TrustedDayTimePlacementError.authorityUnavailable) { try engine.apply(TrustedDayTimePlacementFixtureLedgerIssuer.substituteGeneration(issued), to: original, current: input, ledger: ledger) }
        #expect(throws: TrustedDayTimePlacementError.authorityUnavailable) { try engine.apply(TrustedDayTimePlacementFixtureLedgerIssuer.expire(issued), to: original, current: input, ledger: ledger) }
        #expect(throws: TrustedDayTimePlacementError.authorityUnavailable) { try engine.apply(TrustedDayTimePlacementFixtureLedgerIssuer.tamperTag(issued), to: original, current: input, ledger: ledger) }
        _ = try engine.apply(issued, to: original, current: input, ledger: ledger)
    }

    @Test func retainedReceiptReplaysAfterItsCapabilityExpiresAndAcrossRelaunch() throws {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let clock = MutableClock(start)
        let (input, ledger, url, seal) = try fixture(hours: 1, start: start, policyClock: .init(now: { clock.now() }))
        let engine = TrustedDayTimePlacementEngine(); let original = try engine.propose(input, ledger: ledger)
        let operation = try engine.operation(kind: .skip, input: input, ledger: ledger)
        let applied = try engine.apply(operation, to: original, current: input, ledger: ledger)
        clock.advance(to: start.addingTimeInterval(901))
        let reopened = try #require(TrustedDayTimePlacementLedger.open(url: url, seal: seal))
        #expect(try engine.apply(operation, to: original, current: input, ledger: reopened) == applied)
        #expect(throws: TrustedDayTimePlacementError.operationCollision) {
            try engine.apply(TrustedDayTimePlacementFixtureLedgerIssuer.substituteKind(operation, .remove), to: original, current: input, ledger: reopened)
        }
    }

    @Test func exactCapabilityExpiryRejectsNewMutationWhileRetainedReceiptReplays() throws {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let clock = MutableClock(start)
        let (input, ledger, _, _) = try fixture(hours: 1, start: start, policyClock: .init(now: { clock.now() }))
        let engine = TrustedDayTimePlacementEngine(); let original = try engine.propose(input, ledger: ledger)
        let completed = try engine.operation(kind: .skip, input: input, ledger: ledger)
        let applied = try engine.apply(completed, to: original, current: input, ledger: ledger)
        let newMutation = try engine.operation(kind: .restore, input: input, ledger: ledger)
        clock.advance(to: start.addingTimeInterval(900))
        #expect(try engine.apply(completed, to: original, current: input, ledger: ledger) == applied)
        #expect(throws: TrustedDayTimePlacementError.authorityUnavailable) {
            try engine.apply(newMutation, to: applied.after, current: input, ledger: ledger)
        }
    }

    @Test func receiptCompactionKeepsExactRetainedReplayAndRejectsRetiredIDReuse() throws {
        let (input, ledger, url, seal) = try fixture(hours: 1)
        let engine = TrustedDayTimePlacementEngine(); var block = try engine.propose(input, ledger: ledger)
        let first = try engine.operation(kind: .skip, input: input, ledger: ledger)
        block = try engine.apply(first, to: block, current: input, ledger: ledger).after
        var last: (operation: TrustedDayTimePlacementOperation, before: TrustedDayWorkBlock, mutation: TrustedDayTimePlacementMutation)?
        for index in 1..<1_024 {
            let kind: TrustedDayTimePlacementOperationKind = index.isMultiple(of: 2) ? .skip : .restore
            let before = block; let operation = try engine.operation(kind: kind, input: input, ledger: ledger)
            let mutation = try engine.apply(operation, to: before, current: input, ledger: ledger)
            if index == 1_023 { last = (operation, before, mutation) }
            block = mutation.after
        }
        let retained = try #require(last)
        let reopened = try #require(TrustedDayTimePlacementLedger.open(url: url, seal: seal))
        #expect(try engine.apply(retained.operation, to: retained.before, current: input, ledger: reopened) == retained.mutation)
        #expect(throws: TrustedDayTimePlacementError.replayedOperation) { _ = try engine.operation(id: first.id, kind: .remove, input: input, ledger: reopened) }
        #expect(throws: TrustedDayTimePlacementError.replayedOperation) { try engine.apply(first, to: block, current: input, ledger: reopened) }
    }

    @Test func everyStoredOperationFamilyHasARejectingSemanticCounterpart() throws {
        let (input, ledger, _, _) = try fixture(hours: 2)
        let engine = TrustedDayTimePlacementEngine(); let original = try engine.propose(input, ledger: ledger)
        let invalid: [TrustedDayTimePlacementOperation] = try [
            engine.operation(kind: .lock, input: input, ledger: ledger),
            engine.operation(kind: .move(original.range), input: input, ledger: ledger),
            engine.operation(kind: .split([original.range, original.range]), input: input, ledger: ledger),
            engine.operation(kind: .restore, input: input, ledger: ledger)
        ]
        let locked = try engine.apply(invalid[0], to: original, current: input, ledger: ledger)
        #expect(throws: TrustedDayTimePlacementError.invalidTransition) { try engine.apply(try engine.operation(kind: .lock, input: input, ledger: ledger), to: locked.after, current: input, ledger: ledger) }
        #expect(throws: TrustedDayTimePlacementError.invalidTransition) { try engine.apply(invalid[1], to: locked.after, current: input, ledger: ledger) }
        _ = try engine.undo(locked, current: locked.after, input: input, ledger: ledger)
        #expect(throws: TrustedDayTimePlacementError.invalidSplit) { try engine.apply(invalid[2], to: original, current: input, ledger: ledger) }
        #expect(throws: TrustedDayTimePlacementError.invalidTransition) { try engine.apply(invalid[3], to: original, current: input, ledger: ledger) }
    }

    private func fixture(hours: Int, start: Date = Date(timeIntervalSinceReferenceDate: 800_000_000), policyNow: Date? = nil, policyClock: TrustedDayTimePlacementPolicyClock? = nil) throws -> (TrustedDayTimePlacementInput, TrustedDayTimePlacementLedger, URL, TrustedDayTimePlacementLedgerSeal) {
        let identity = TrustedDayCapacityExternalIdentity(sourceID: "tasks", objectID: "write", revision: "1")
        let scope = ConfiguredSourceScope(id: .init(rawValue: "tasks"), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "tasks"), displayName: "Tasks")
        let snapshot = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: scope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: start, lastSuccessfulObservationAt: start, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "1", evidenceIDs: [])
        let source = TrustedDayCapacitySource(snapshot: snapshot)
        let projection = TrustedProjection(id: UUID(), dayViewID: .init(rawValue: UUID()), includedSnapshotIDs: [snapshot.id], sourceStatuses: [.init(configuredScope: scope, permissionState: .authorized, refreshState: .current, completeness: .complete, lastSuccessfulObservationAt: start, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none)], relationshipIDs: [], visibleEvidenceIDs: [], excludedSourceCount: 0, affectedItemCount: .init(state: .known, value: 0), crossViewConflictDisclosures: [], unresolvedRelationshipIDs: [], viewCompleteness: .current, safetyCoverage: .complete, generatedAt: start, expiresAt: start.addingTimeInterval(3_600))
        let task = TrustedDayCapacityTask(identity: identity, dueAt: nil, doAt: nil, hardDeadline: nil, estimate: .init(duration: Double(hours) * 3_600), priority: nil, dependencies: [], project: nil, context: nil, assignee: nil, completionAuthority: .personOnly)
        let day = TrustedDayCapacityTimeRange(start: start, end: start.addingTimeInterval(8 * 3_600))
        let input50 = TrustedDayCapacityInput(featureEnabled: true, clock: .init(now: start, day: day, timeZoneIdentifier: "America/Chicago"), authority: .init(projection: projection, sources: [source]), tasks: [task], commitments: [], availableWindows: [.init(identity: .init(sourceID: "tasks", objectID: "availability", revision: "1"), time: day)], travelAndPreparation: [], boundaries: [], unknowns: [])
        let authority = try TrustedDayTimePlacementFixtureAuthorityIssuer.issue(snapshot: input50, policyClock: policyClock ?? .fixed(policyNow ?? start))
        let input = TrustedDayTimePlacementInput(featureEnabled: true, blockID: UUID(), reviewID: UUID(), taskIdentity: identity, authority: authority, proposedRange: .init(start: start, end: start.addingTimeInterval(Double(hours) * 3_600)), target: .minderOwnedPlan, effect: .createOrUpdateLocalPlan)
        let url = URL.temporaryDirectory.appending(path: "td51-plan-\(UUID()).json")
        let seal = TrustedDayTimePlacementFixtureLedgerIssuer.issue()
        return (input, try #require(TrustedDayTimePlacementLedger.create(url: url, seal: seal)), url, seal)
    }

    private func revised(_ input: TrustedDayTimePlacementInput, blockID: UUID, range: TrustedDayCapacityTimeRange) -> TrustedDayTimePlacementInput {
        .init(featureEnabled: input.featureEnabled, blockID: blockID, reviewID: input.reviewID, taskIdentity: input.taskIdentity, authority: input.authority, proposedRange: range, target: input.target, effect: input.effect)
    }
}
