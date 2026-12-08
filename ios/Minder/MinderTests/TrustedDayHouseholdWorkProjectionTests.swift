import Foundation
import Testing
@testable import Minder

struct TrustedDayHouseholdWorkProjectionTests {
    private let now = Date(timeIntervalSinceReferenceDate: 50_000)

    @Test func everyListPurposeIsSelectedOnceAndItemPurposeCannotChangeIt() {
        for purpose in HouseholdWorkListPurpose.allCases {
            let selected = view(list: "list-\(purpose.rawValue)", purpose: purpose)
            let projected = project(selected, items: [item(list: selected.identity, itemPurpose: .prepareMeal)])
            #expect(projected.result.cards.first?.list.purpose == purpose)
            #expect(projected.result.cards.first?.item.itemPurpose == .prepareMeal)
        }
    }

    @Test func changedGenerationNeedsExactPriorBindingButSameGenerationSubstitutionCollides() {
        let selected = view(list: "chores", purpose: .chores)
        let first = project(selected, items: [item(list: selected.identity)])
        let old = try! #require(first.result.cards.first)
        let replay = project(selected, items: [item(list: selected.identity)], ledger: first.ledger)
        let substitution = project(selected, items: [item(list: selected.identity, title: "Different")], ledger: first.ledger)
        let revisedList = view(list: "chores", purpose: .chores, sourceVersion: "source-v2")
        let unbound = project(revisedList, items: [item(list: revisedList.identity, itemVersion: "item-v2")], ledger: first.ledger, sequence: 2)
        let updated = project(revisedList, items: [item(list: revisedList.identity, itemVersion: "item-v2", priorGeneration: old.generationID)], ledger: first.ledger, sequence: 2)

        #expect(replay.result.outcome == .replay)
        #expect(substitution.result.outcome == .collision)
        #expect(unbound.result.outcome == .collision)
        #expect(updated.result.outcome == .updated)
    }

    @Test func digestBindsAssignmentRecurrenceTemporalCompletionAuthorityAndProvenance() {
        let selected = view(list: "packing", purpose: .packing)
        let baseline = project(selected, items: [item(list: selected.identity, assignee: .assigned(.init(opaqueIdentity: "member-a", displayLabel: "Alex")), recurrenceRule: "weekly", exception: "exception-1", dueAt: now.addingTimeInterval(1), doBlock: .init(start: now.addingTimeInterval(2), end: now.addingTimeInterval(3)), completedAt: now.addingTimeInterval(-1), mayComplete: true)])
        let card = try! #require(baseline.result.cards.first)
        let altered = project(selected, items: [item(list: selected.identity, assignee: .explicitlyUnassigned, recurrenceRule: "monthly", exception: nil, dueAt: now.addingTimeInterval(4), doBlock: .init(start: now.addingTimeInterval(5), end: now.addingTimeInterval(6)), completedAt: nil, mayComplete: false)], ledger: baseline.ledger)

        #expect(card.completionCapability == .readOnly)
        #expect(altered.result.outcome == .collision)
    }

    @Test func assignmentUnassignmentAndReadOnlyCompletionCapabilityRemainVisibleWithoutAWrite() {
        let selected = view(list: "errands", purpose: .errands)
        let assigned = item(list: selected.identity, assignee: .assigned(.init(opaqueIdentity: "member-a", displayLabel: "Alex")), mayComplete: false)
        let unassigned = item(id: "two", occurrence: "two", list: selected.identity, assignee: .explicitlyUnassigned)
        let result = project(selected, items: [assigned, unassigned]).result

        #expect(result.cards.map(\.completionCapability).contains(.readOnly))
        #expect(result.unknowns.contains(where: { $0.contains("Unassigned") }))
        #expect(result.cards.allSatisfy { $0.item.temporal.doBlock == nil })
        #expect(result.cards.allSatisfy { $0.completionCapability == .readOnly })
    }

    @Test func rejectsBadDatesTimezonesControlsAndWrongListProvenance() {
        let selected = view(list: "shopping", purpose: .shopping)
        let badDate = item(list: selected.identity, dueAt: Date(timeIntervalSinceReferenceDate: .infinity))
        let badZone = item(list: selected.identity, timeZone: "not/a-zone")
        let allDayBadZone = item(list: selected.identity, allDay: true, timeZone: "not/a-zone")
        let badText = item(list: selected.identity, title: "Bad\u{202E} title")
        let controlAssignee = item(list: selected.identity, assignee: .assigned(.init(opaqueIdentity: "member-a", displayLabel: "Alex\u{202E}")))
        let oversizedAssignee = item(list: selected.identity, assignee: .assigned(.init(opaqueIdentity: "member-a", displayLabel: String(repeating: "x", count: 513))))
        let wrongProvenance = item(list: selected.identity, provenanceVersion: "other-source-version")
        let futureCompletion = item(list: selected.identity, completedAt: now.addingTimeInterval(1))
        let wrongAuthority = HouseholdWorkItem(occurrence: .init(itemID: .init(rawValue: "item"), occurrenceID: .init(rawValue: "once"), itemVersion: "item-v1", recurrenceRuleID: nil, recurrenceExceptionID: nil), title: "Pick up", itemPurpose: .task, assignee: .explicitlyUnassigned, temporal: .init(dueAt: nil, doBlock: nil, isAllDay: false, timeZoneIdentifier: "UTC"), completion: .open, completionAuthority: .init(accountID: .init(rawValue: "other"), sourceID: selected.identity.sourceID, listID: selected.identity.listID, adapterReportedMayComplete: true), provenance: .init(configuredScopeID: .init(rawValue: "scope-shopping"), sourceIdentity: selected.identity.sourceID, evidenceID: .init(rawValue: UUID(uuidString: "00000000-0000-4000-8000-000000000061")!), observedAt: now, sourceVersion: selected.identity.sourceVersion), priorGenerationID: nil)
        for invalid in [badDate, badZone, allDayBadZone, badText, controlAssignee, oversizedAssignee, wrongProvenance, futureCompletion, wrongAuthority] {
            #expect(project(selected, items: [invalid]).result.outcome == .rejected)
        }
    }

    @Test func boundsTextAndMembershipAndContainsNoSourceOrCalendarOperation() throws {
        let tooManyMembers = HouseholdWorkSelectedView(identity: view(list: "bounded", purpose: .chores).identity, householdMemberIDs: Set((0...64).map { "member-\($0)" }))
        let selected = view(list: "bounded", purpose: .chores)
        let oversized = item(list: selected.identity, title: String(repeating: "x", count: 513))
        #expect(project(tooManyMembers, items: [item(list: tooManyMembers.identity)]).result.outcome == .rejected)
        #expect(project(selected, items: [oversized]).result.outcome == .rejected)

        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Minder/TaskSources/HouseholdWorkProjection.swift"))
        for forbidden in ["EventKit", "CalendarEvent", "saveReminder", "completeTask"] {
            #expect(!source.contains(forbidden))
        }
    }

    @Test func sourceLossAndPermissionStatesAreVisibleAndDoNotChangeLedger() {
        let selected = view(list: "personal", purpose: .personal)
        let initial = HouseholdWorkProjection.fixtureLedger()
        let states: [(TaskSourceUntrustedAdapterObservation, HouseholdWorkSourceState)] = [
            (.init(permission: .authorized, refresh: .stale, issue: .stale), .stale),
            (.init(permission: .authorized, refresh: .removed, issue: .removed), .removed),
            (.init(permission: .authorized, refresh: .failed, issue: .refreshFailed), .lost),
            (.init(permission: .denied, refresh: .current, issue: .permissionDenied), .denied)
        ]
        for (observation, state) in states {
            let entries = [item(list: selected.identity)]
            let result = HouseholdWorkProjection.project(view: selected, items: entries, selection: selection(for: selected.identity), observation: observation, snapshot: snapshot(for: selected.identity, items: entries), observedAt: now, ledger: initial)
            #expect(result.result.outcome == .unavailable(state))
            #expect(result.ledger == initial)
        }
    }

    @Test func ledgerIsRelaunchCodableBoundedAndDoesNotReviveRetainedGeneration() throws {
        let firstView = view(list: "one", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let first = project(firstView, items: [item(list: firstView.identity)], ledger: HouseholdWorkProjection.fixtureLedger(maximumEntries: 1))
        let bytes = try HouseholdWorkFixturePersistence.persist(first.ledger, envelopeURL: envelopeURL, namespace: namespace)
        HouseholdWorkFixturePersistence.simulateProcessReset()
        let relaunched = try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace)
        let replay = project(firstView, items: [item(list: firstView.identity)], ledger: relaunched)
        let secondView = view(list: "two", purpose: .errands)
        let capacity = project(secondView, items: [item(list: secondView.identity), item(id: "two", occurrence: "two", list: secondView.identity)], ledger: relaunched, sequence: 2)
        #expect(replay.result.outcome == .replay)
        #expect(capacity.result.outcome == .capacityExceeded)
        #expect(capacity.ledger == relaunched)
    }

    @Test func delimiterSafeIdentityKeepsSameTitlesAndDifferentListsDistinct() {
        let first = view(list: "a|b", purpose: .other)
        let second = view(list: "a", purpose: .other)
        let firstProjection = project(first, items: [item(id: "x|y", occurrence: "one", list: first.identity, title: "Same")])
        let secondProjection = project(second, items: [item(id: "x", occurrence: "y|one", list: second.identity, title: "Same")], sequence: 2)
        #expect(firstProjection.result.cards.first?.identity != secondProjection.result.cards.first?.identity)
        #expect(secondProjection.result.outcome == .projected)
    }

    @Test func completeSnapshotsRollOverWithoutSaturationAndSurfaceRemoval() throws {
        let selected = view(list: "rolling", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let firstItems = [item(id: "one", occurrence: "one", list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity)]
        let first = project(selected, items: firstItems, ledger: HouseholdWorkProjection.fixtureLedger(maximumEntries: 2), sequence: 1)
        let removedIdentity = HouseholdWorkProjection.snapshotItemIdentity(list: selected.identity, occurrence: firstItems[0].occurrence)
        let secondItems = [item(id: "two", occurrence: "two", list: selected.identity), item(id: "three", occurrence: "three", list: selected.identity)]
        let second = project(selected, items: secondItems, ledger: first.ledger, sequence: 2)
        let thirdItems = [item(id: "one", occurrence: "one", list: selected.identity), item(id: "three", occurrence: "three", list: selected.identity)]
        _ = try HouseholdWorkFixturePersistence.persist(second.ledger, envelopeURL: envelopeURL, namespace: namespace)
        HouseholdWorkFixturePersistence.simulateProcessReset()
        let relaunched = try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace)
        let third = project(selected, items: thirdItems, ledger: relaunched, sequence: 3)

        #expect(first.result.outcome == .projected)
        #expect(second.result.outcome == .updated)
        #expect(second.result.removedIdentities == [removedIdentity])
        #expect(second.result.unknowns.contains("Removed from selected list: \(removedIdentity)"))
        #expect(third.result.outcome == .updated)
        #expect(third.result.cards.count == 2)
        #expect(third.ledger.isWellFormed)
    }

    @Test func partialAndStaleSnapshotsCannotDeleteOrReappearItems() {
        let selected = view(list: "snapshot", purpose: .errands)
        let original = [item(id: "one", occurrence: "one", list: selected.identity)]
        let first = project(selected, items: original, sequence: 4)
        let partial = HouseholdWorkSelectedListSnapshot(snapshotID: "snapshot-5", sequence: 5, itemIdentities: [], pageResponseChainDigest: "pages-5", completeness: .unavailable)
        let partialResult = project(selected, items: [], ledger: first.ledger, snapshotOverride: partial)
        let stale = project(selected, items: original, ledger: first.ledger, sequence: 3)

        #expect(partialResult.result.outcome == .unavailable(.stale))
        #expect(partialResult.ledger == first.ledger)
        #expect(stale.result.outcome == .rejected)
        #expect(stale.ledger == first.ledger)
    }

    @Test func falseCompleteTruncationCannotRemoveWithoutBoundTerminalEvidence() {
        let selected = view(list: "complete", purpose: .chores)
        let original = [item(id: "one", occurrence: "one", list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity)]
        let first = project(selected, items: original, sequence: 1)
        let truncated = [original[0]]
        let falseComplete = HouseholdWorkSelectedListSnapshot(snapshotID: "snapshot-2", sequence: 2, itemIdentities: Set(truncated.map { HouseholdWorkProjection.snapshotItemIdentity(list: selected.identity, occurrence: $0.occurrence) }), pageResponseChainDigest: "pages-2", completeness: .unavailable)
        let result = project(selected, items: truncated, ledger: first.ledger, snapshotOverride: falseComplete)

        #expect(result.result.outcome == .unavailable(.stale))
        #expect(result.result.removedIdentities.isEmpty)
        #expect(result.ledger == first.ledger)
    }

    @Test func terminalEvidenceMustMatchAuthoritativeCountBeforeRemoval() {
        let selected = view(list: "evidence", purpose: .chores)
        let original = [item(id: "one", occurrence: "one", list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity)]
        let first = project(selected, items: original, sequence: 1)
        let retained = [original[0]]
        let sealedOriginal = sealedSnapshot(for: selected.identity, items: original, sequence: 2, authoritativeCount: 2)
        let wrongCount = HouseholdWorkSelectedListSnapshot(snapshotID: sealedOriginal.snapshotID, sequence: sealedOriginal.sequence, itemIdentities: Set(retained.map { HouseholdWorkProjection.snapshotItemIdentity(list: selected.identity, occurrence: $0.occurrence) }), pageResponseChainDigest: sealedOriginal.pageResponseChainDigest, completeness: sealedOriginal.completeness)
        let result = project(selected, items: retained, ledger: first.ledger, snapshotOverride: wrongCount)

        #expect(result.result.outcome == .unavailable(.stale))
        #expect(result.ledger == first.ledger)
        #expect(HouseholdWorkProjection.fixtureSealedSnapshot(for: selected.identity, snapshotID: "bad-terminal", sequence: 3, itemIdentities: [], pageResponseChainDigest: "pages-3", terminalEvidence: .init(terminalPageReached: false, authoritativeItemCount: 0)) == nil)
    }

    @Test func forgedIdentitySetPageChainAndWrongScopeCannotAuthorizeSameCountRemoval() {
        let selected = view(list: "forgery", purpose: .chores)
        let original = [item(id: "one", occurrence: "one", list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity), item(id: "three", occurrence: "three", list: selected.identity)]
        let first = project(selected, items: original, sequence: 1)
        let expectedItems = [original[0], original[1]]
        let substituted = [original[0], original[2]]
        let expected = sealedSnapshot(for: selected.identity, items: expectedItems, sequence: 2, authoritativeCount: 2)
        let forgedIdentities = HouseholdWorkSelectedListSnapshot(snapshotID: expected.snapshotID, sequence: expected.sequence, itemIdentities: Set(substituted.map { HouseholdWorkProjection.snapshotItemIdentity(list: selected.identity, occurrence: $0.occurrence) }), pageResponseChainDigest: expected.pageResponseChainDigest, completeness: expected.completeness)
        let forgedPages = HouseholdWorkSelectedListSnapshot(snapshotID: expected.snapshotID, sequence: expected.sequence, itemIdentities: expected.itemIdentities, pageResponseChainDigest: "substituted-page-chain", completeness: expected.completeness)
        let other = view(list: "other-key", purpose: .chores)
        let wrongScopeCapability = sealedSnapshot(for: other.identity, items: expectedItems, sequence: 2, authoritativeCount: 2)
        let forgedScope = HouseholdWorkSelectedListSnapshot(snapshotID: wrongScopeCapability.snapshotID, sequence: wrongScopeCapability.sequence, itemIdentities: expected.itemIdentities, pageResponseChainDigest: wrongScopeCapability.pageResponseChainDigest, completeness: wrongScopeCapability.completeness)

        #expect(project(selected, items: substituted, ledger: first.ledger, snapshotOverride: forgedIdentities).result.outcome == .unavailable(.stale))
        #expect(project(selected, items: expectedItems, ledger: first.ledger, snapshotOverride: forgedPages).result.outcome == .unavailable(.stale))
        #expect(project(selected, items: expectedItems, ledger: first.ledger, snapshotOverride: forgedScope).result.outcome == .unavailable(.stale))
    }

    @Test func productionCompletenessIsUnavailableAndOldValidLedgerCannotRelaunchAfterNewerCheckpoint() throws {
        let selected = view(list: "rollback", purpose: .errands)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let firstItems = [item(id: "one", occurrence: "one", list: selected.identity)]
        let first = project(selected, items: firstItems, sequence: 1)
        let firstBytes = try HouseholdWorkFixturePersistence.persist(first.ledger, envelopeURL: envelopeURL, namespace: namespace)
        let secondItems = [item(id: "one", occurrence: "one", list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity)]
        let second = project(selected, items: secondItems, ledger: first.ledger, sequence: 2)
        let secondBytes = try HouseholdWorkFixturePersistence.persist(second.ledger, envelopeURL: envelopeURL, namespace: namespace)
        HouseholdWorkFixturePersistence.simulateProcessReset()

        #expect(HouseholdWorkProjection.productionCompletenessUnavailable() == .unavailable)
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) == second.ledger)
        try FileManager.default.removeItem(at: envelopeURL)
        try firstBytes.write(to: envelopeURL)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) }
        try FileManager.default.removeItem(at: envelopeURL)
        try secondBytes.write(to: envelopeURL)
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL)
    }

    @Test func durableAnchorAtomicWriteFailureKeepsAcceptedCheckpoint() throws {
        let selected = view(list: "atomic", purpose: .errands)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let first = project(selected, items: [item(list: selected.identity)], sequence: 1)
        _ = try HouseholdWorkFixturePersistence.persist(first.ledger, envelopeURL: envelopeURL, namespace: namespace)
        let envelopeBefore = try Data(contentsOf: envelopeURL)
        let second = project(selected, items: [item(list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity)], ledger: first.ledger, sequence: 2)

        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.persist(second.ledger, envelopeURL: envelopeURL, namespace: namespace, fault: .beforeWitness) }
        #expect(try Data(contentsOf: envelopeURL) == envelopeBefore)
        HouseholdWorkFixturePersistence.simulateProcessReset()
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) == first.ledger)
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL)
        #expect(!FileManager.default.fileExists(atPath: envelopeURL.path))
        #expect(!FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("pending").path))
        #expect(FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("lock").path))
    }

    @Test func pendingWitnessRecoversBothCrashBoundariesAcrossReset() throws {
        let selected = view(list: "two-phase", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let first = project(selected, items: [item(list: selected.identity)], sequence: 1)
        _ = try HouseholdWorkFixturePersistence.persist(first.ledger, envelopeURL: envelopeURL, namespace: namespace)
        let second = project(selected, items: [item(list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity)], ledger: first.ledger, sequence: 2)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.persist(second.ledger, envelopeURL: envelopeURL, namespace: namespace, fault: .afterPendingBeforeReplace) }
        HouseholdWorkFixturePersistence.simulateProcessReset()
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) == second.ledger)

        let third = project(selected, items: [item(list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity), item(id: "three", occurrence: "three", list: selected.identity)], ledger: second.ledger, sequence: 3)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.persist(third.ledger, envelopeURL: envelopeURL, namespace: namespace, fault: .afterReplaceBeforeFinalize) }
        HouseholdWorkFixturePersistence.simulateProcessReset()
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) == third.ledger)
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL)
    }

    @Test func singleEnvelopeRejectsAlteredCheckpointAndWrongHMACKey() throws {
        let selected = view(list: "envelope-tamper", purpose: .chores)
        let ledger = project(selected, items: [item(list: selected.identity)], sequence: 1).ledger
        let alteredURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let keyURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let data = try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: alteredURL, namespace: namespace)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.restore(envelopeURL: alteredURL, namespace: "wrong-\(namespace)") }
        let altered = String(data: data, encoding: .utf8)!.replacingOccurrences(of: "\"sequence\":1", with: "\"sequence\":2").data(using: .utf8)!
        try FileManager.default.removeItem(at: alteredURL)
        try altered.write(to: alteredURL)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.restore(envelopeURL: alteredURL, namespace: namespace) }

        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["envelopeSeal"] = String(repeating: "0", count: 64)
        try JSONSerialization.data(withJSONObject: object).write(to: keyURL, options: .atomic)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.restore(envelopeURL: keyURL, namespace: namespace) }
        try FileManager.default.removeItem(at: alteredURL)
        try data.write(to: alteredURL)
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: alteredURL)
        try FileManager.default.removeItem(at: keyURL)
    }

    @Test func criticalSectionKeepsConcurrentCommitsCoherent() throws {
        let selected = view(list: "concurrent", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let first = project(selected, items: [item(list: selected.identity)], sequence: 1)
        _ = try HouseholdWorkFixturePersistence.persist(first.ledger, envelopeURL: envelopeURL, namespace: namespace)
        let left = project(selected, items: [item(list: selected.identity), item(id: "left", occurrence: "left", list: selected.identity)], ledger: first.ledger, sequence: 2).ledger
        let right = project(selected, items: [item(list: selected.identity), item(id: "right", occurrence: "right", list: selected.identity)], ledger: first.ledger, sequence: 2).ledger
        let resultLock = NSLock()
        var successes = 0
        DispatchQueue.concurrentPerform(iterations: 2) { index in
            do {
                _ = try HouseholdWorkFixturePersistence.persist(index == 0 ? left : right, envelopeURL: envelopeURL, namespace: namespace)
                resultLock.lock()
                successes += 1
                resultLock.unlock()
            } catch {}
        }
        HouseholdWorkFixturePersistence.simulateProcessReset()
        let restored = try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace)
        #expect(successes == 1)
        #expect(restored == left || restored == right)
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL)
        #expect(!FileManager.default.fileExists(atPath: envelopeURL.path))
        #expect(!FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("pending").path))
        #expect(FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("lock").path))
    }

    @Test func namespaceCannotAdoptAnotherEnvelopeLineage() throws {
        let selected = view(list: "namespace", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespaceA = "minder-household-a-\(UUID().uuidString)"
        let namespaceB = "minder-household-b-\(UUID().uuidString)"
        let ledger = project(selected, items: [item(list: selected.identity)], sequence: 1).ledger
        _ = try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: envelopeURL, namespace: namespaceA)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespaceB) }
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: envelopeURL, namespace: namespaceB) }
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.cleanup(namespace: namespaceB, envelopeURL: envelopeURL) }
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespaceA) == ledger)
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespaceA, envelopeURL: envelopeURL)
    }

    @Test func pathWitnessBlocksTakeoverWhenOwnedEnvelopeTemporarilyMissing() throws {
        let selected = view(list: "path-owner", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespaceA = "minder-household-a-\(UUID().uuidString)"
        let namespaceB = "minder-household-b-\(UUID().uuidString)"
        let ledger = project(selected, items: [item(list: selected.identity)], sequence: 1).ledger
        _ = try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: envelopeURL, namespace: namespaceA)
        try FileManager.default.removeItem(at: envelopeURL)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: envelopeURL, namespace: namespaceB) }
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespaceB) }
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespaceA, envelopeURL: envelopeURL)
        #expect(!FileManager.default.fileExists(atPath: envelopeURL.path))
        #expect(FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("lock").path))
    }

    @Test func cleanupFailureRetainsWitnessUntilSensitiveFilesCanBeRemoved() throws {
        let selected = view(list: "cleanup", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let first = project(selected, items: [item(list: selected.identity)], sequence: 1)
        _ = try HouseholdWorkFixturePersistence.persist(first.ledger, envelopeURL: envelopeURL, namespace: namespace)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL, fault: .beforeEnvelopeDeletion) }
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) == first.ledger)

        let second = project(selected, items: [item(list: selected.identity), item(id: "two", occurrence: "two", list: selected.identity)], ledger: first.ledger, sequence: 2)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.persist(second.ledger, envelopeURL: envelopeURL, namespace: namespace, fault: .afterPendingBeforeReplace) }
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL, fault: .beforePendingDeletion) }
        HouseholdWorkFixturePersistence.simulateProcessReset()
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) == second.ledger)

        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL, fault: .beforeWitnessDeletion) }
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) }
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL)
        #expect(!FileManager.default.fileExists(atPath: envelopeURL.path))
        #expect(!FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("pending").path))
        #expect(FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("lock").path))
    }

    @Test func committedStageCleanupFailureIsVisibleAndRetryRemovesOnlyStage() throws {
        let selected = view(list: "stage-cleanup", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let ledger = project(selected, items: [item(list: selected.identity)], sequence: 1).ledger
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: envelopeURL, namespace: namespace, fault: .afterFinalizeBeforeStageCleanup) }
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) == ledger)
        #expect(FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("pending").path))
        _ = try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: envelopeURL, namespace: namespace)
        #expect(!FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("pending").path))
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL)
    }

    @Test func cleanupRefusesAReplacementCanonicalAndHandlesPendingOnlyCrash() throws {
        let selected = view(list: "corrupt-cleanup", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespaceA = "minder-household-a-\(UUID().uuidString)"
        let namespaceB = "minder-household-b-\(UUID().uuidString)"
        let ledger = project(selected, items: [item(list: selected.identity)], sequence: 1).ledger
        _ = try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: envelopeURL, namespace: namespaceA)
        var corrupt = try Data(contentsOf: envelopeURL)
        corrupt[corrupt.startIndex] ^= 1
        try corrupt.write(to: envelopeURL, options: .atomic)
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.cleanup(namespace: namespaceB, envelopeURL: envelopeURL) }
        #expect(FileManager.default.fileExists(atPath: envelopeURL.path))
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.cleanup(namespace: namespaceA, envelopeURL: envelopeURL) }
        #expect(FileManager.default.fileExists(atPath: envelopeURL.path))
        try HouseholdWorkFixturePersistence.removeWitnessForFixture(envelopeURL: envelopeURL)
        try FileManager.default.removeItem(at: envelopeURL)

        let pendingURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let pendingNamespace = "minder-household-\(UUID().uuidString)"
        #expect(throws: CocoaError.self) { try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: pendingURL, namespace: pendingNamespace, fault: .afterPendingBeforeReplace) }
        #expect(FileManager.default.fileExists(atPath: pendingURL.appendingPathExtension("pending").path))
        try HouseholdWorkFixturePersistence.cleanup(namespace: pendingNamespace, envelopeURL: pendingURL)
        #expect(!FileManager.default.fileExists(atPath: pendingURL.path))
        #expect(!FileManager.default.fileExists(atPath: pendingURL.appendingPathExtension("pending").path))
        #expect(FileManager.default.fileExists(atPath: pendingURL.appendingPathExtension("lock").path))
    }

    @Test func missingWitnessCannotRebindAnExistingEnvelopeToAnotherScope() throws {
        let selectedA = view(list: "missing-witness-a", purpose: .chores)
        let selectedB = view(list: "missing-witness-b", purpose: .errands)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let first = project(selectedA, items: [item(list: selectedA.identity)], sequence: 1)
        let replacement = project(selectedB, items: [item(list: selectedB.identity)], sequence: 1)
        _ = try HouseholdWorkFixturePersistence.persist(first.ledger, envelopeURL: envelopeURL, namespace: namespace)
        try HouseholdWorkFixturePersistence.removeWitnessForFixture(envelopeURL: envelopeURL)

        #expect(throws: CocoaError.self) {
            try HouseholdWorkFixturePersistence.persist(replacement.ledger, envelopeURL: envelopeURL, namespace: namespace)
        }
        #expect(FileManager.default.fileExists(atPath: envelopeURL.path))
        try FileManager.default.removeItem(at: envelopeURL)
    }

    @Test func pendingOnlyCheckpointCannotBeReboundBeforeRecovery() throws {
        let selectedA = view(list: "pending-scope-a", purpose: .chores)
        let selectedB = view(list: "pending-scope-b", purpose: .errands)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let pending = project(selectedA, items: [item(list: selectedA.identity)], sequence: 1)
        let replacement = project(selectedB, items: [item(list: selectedB.identity)], sequence: 1)

        #expect(throws: CocoaError.self) {
            try HouseholdWorkFixturePersistence.persist(pending.ledger, envelopeURL: envelopeURL, namespace: namespace, fault: .afterPendingBeforeReplace)
        }
        HouseholdWorkFixturePersistence.simulateProcessReset()
        #expect(throws: CocoaError.self) {
            try HouseholdWorkFixturePersistence.persist(replacement.ledger, envelopeURL: envelopeURL, namespace: namespace)
        }
        #expect(try HouseholdWorkFixturePersistence.restore(envelopeURL: envelopeURL, namespace: namespace) == pending.ledger)
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL)
    }

    @Test func pendingOnlyCleanupRejectsReplacementCanonicalAndRetainsWitness() throws {
        let selected = view(list: "pending-cleanup", purpose: .chores)
        let envelopeURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let replacementURL = FileManager.default.temporaryDirectory.appendingPathComponent("minder-household-envelope-\(UUID().uuidString)")
        let namespace = "minder-household-\(UUID().uuidString)"
        let ledger = project(selected, items: [item(list: selected.identity)], sequence: 1).ledger

        #expect(throws: CocoaError.self) {
            try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: envelopeURL, namespace: namespace, fault: .afterPendingBeforeReplace)
        }
        _ = try HouseholdWorkFixturePersistence.persist(ledger, envelopeURL: replacementURL, namespace: namespace)
        try Data(contentsOf: replacementURL).write(to: envelopeURL, options: .atomic)

        #expect(throws: CocoaError.self) {
            try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: envelopeURL)
        }
        #expect(FileManager.default.fileExists(atPath: envelopeURL.path))
        #expect(FileManager.default.fileExists(atPath: envelopeURL.appendingPathExtension("pending").path))

        try HouseholdWorkFixturePersistence.removeWitnessForFixture(envelopeURL: envelopeURL)
        try FileManager.default.removeItem(at: envelopeURL)
        try FileManager.default.removeItem(at: envelopeURL.appendingPathExtension("pending"))
        try HouseholdWorkFixturePersistence.cleanup(namespace: namespace, envelopeURL: replacementURL)
    }

    @Test func ledgerRejectsCrossListReuseInsteadOfCrossContaminatingState() {
        let firstList = view(list: "first", purpose: .chores)
        let first = project(firstList, items: [item(list: firstList.identity)], sequence: 1)
        let secondList = view(list: "second", purpose: .errands)
        let result = project(secondList, items: [item(list: secondList.identity)], ledger: first.ledger, sequence: 2)

        #expect(result.result.outcome == .rejected)
        #expect(result.ledger == first.ledger)
    }

    @Test func rolloverRequiresExactPriorBindingAndSameSequenceMutationCollides() {
        let selected = view(list: "exact", purpose: .packing)
        let baseline = [item(list: selected.identity)]
        let first = project(selected, items: baseline, sequence: 1)
        let old = try! #require(first.result.cards.first)
        let changed = [item(list: selected.identity, itemVersion: "item-v2", priorGeneration: old.generationID)]
        let accepted = project(selected, items: changed, ledger: first.ledger, sequence: 2)
        let noPrior = project(selected, items: [item(list: selected.identity, itemVersion: "item-v3")], ledger: accepted.ledger, sequence: 3)
        let sameSequenceMutation = project(selected, items: [item(list: selected.identity, title: "Tampered")], ledger: first.ledger, sequence: 1)

        #expect(accepted.result.outcome == .updated)
        #expect(noPrior.result.outcome == .collision)
        #expect(sameSequenceMutation.result.outcome == .collision)
    }

    @Test func malformedLedgerAndSnapshotAreRejectedWithoutStateChange() {
        let selected = view(list: "malformed", purpose: .shopping)
        let malformed = HouseholdWorkProjectionLedger(maximumEntries: 0)
        let rejectedLedger = project(selected, items: [item(list: selected.identity)], ledger: malformed)
        let valid = project(selected, items: [item(list: selected.identity)], sequence: 1).ledger
        let encodedTamper = String(data: try! JSONEncoder().encode(valid), encoding: .utf8)!.replacingOccurrences(of: "snapshot-1", with: "snapshot-0").data(using: .utf8)!
        let invalidSnapshot = HouseholdWorkSelectedListSnapshot(snapshotID: " bad ", sequence: 1, itemIdentities: [], pageResponseChainDigest: "pages-1", completeness: .unavailable)
        let rejectedSnapshot = project(selected, items: [], snapshotOverride: invalidSnapshot)

        #expect(rejectedLedger.result.outcome == .rejected)
        #expect(rejectedLedger.ledger == malformed)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(HouseholdWorkProjectionLedger.self, from: encodedTamper) }
        #expect(rejectedSnapshot.result.outcome == .rejected)
    }

    private func project(_ view: HouseholdWorkSelectedView, items: [HouseholdWorkItem], ledger: HouseholdWorkProjectionLedger? = nil, sequence: UInt64 = 1, snapshotOverride: HouseholdWorkSelectedListSnapshot? = nil) -> (result: HouseholdWorkProjectionResult, ledger: HouseholdWorkProjectionLedger) {
        HouseholdWorkProjection.project(view: view, items: items, selection: selection(for: view.identity), observation: .init(permission: .authorized, refresh: .current, issue: nil), snapshot: snapshotOverride ?? snapshot(for: view.identity, items: items, sequence: sequence), observedAt: now, ledger: ledger ?? HouseholdWorkProjection.fixtureLedger())
    }

    private func snapshot(for list: HouseholdWorkListIdentity, items: [HouseholdWorkItem], sequence: UInt64 = 1) -> HouseholdWorkSelectedListSnapshot {
        sealedSnapshot(for: list, items: items, sequence: sequence, authoritativeCount: items.count)
    }

    private func sealedSnapshot(for list: HouseholdWorkListIdentity, items: [HouseholdWorkItem], sequence: UInt64, authoritativeCount: Int) -> HouseholdWorkSelectedListSnapshot {
        let snapshotID = "snapshot-\(sequence)"
        let identities = Set(items.map { HouseholdWorkProjection.snapshotItemIdentity(list: list, occurrence: $0.occurrence) })
        return HouseholdWorkProjection.fixtureSealedSnapshot(for: list, snapshotID: snapshotID, sequence: sequence, itemIdentities: identities, pageResponseChainDigest: "pages-\(sequence)", terminalEvidence: .init(terminalPageReached: true, authoritativeItemCount: authoritativeCount))!
    }

    private func selection(for list: HouseholdWorkListIdentity) -> TaskSourceSelection {
        .init(configuredScope: .init(id: .init(rawValue: "scope-\(list.listID.rawValue)"), adapterKind: .reminders, exactSourceIdentity: list.sourceID, displayName: list.listLabel, contractVersion: .current), accountIdentity: list.accountID, listIdentity: list.listID, sourceIdentity: list.sourceID, permissionDisclosure: .remindersSystemGrantMayPermitReadAndWrite)
    }

    private func view(list: String, purpose: HouseholdWorkListPurpose, sourceVersion: String = "source-v1") -> HouseholdWorkSelectedView {
        .init(identity: .init(accountID: .init(rawValue: "account"), sourceID: .init(rawValue: "source"), listID: .init(rawValue: list), listLabel: "Household \(list)", purpose: purpose, membershipRevision: "membership-v1", sourceVersion: sourceVersion), householdMemberIDs: ["member-a", "member-b"])
    }

    private func item(
        id: String = "item",
        occurrence: String = "occurrence",
        list: HouseholdWorkListIdentity,
        title: String = "Pick up",
        itemPurpose: HouseholdWorkItemPurpose = .task,
        assignee: HouseholdWorkAssignee = .explicitlyUnassigned,
        itemVersion: String = "item-v1",
        priorGeneration: String? = nil,
        recurrenceRule: String? = nil,
        exception: String? = nil,
        dueAt: Date? = nil,
        doBlock: TaskScheduledBlock? = nil,
        allDay: Bool = false,
        timeZone: String? = "UTC",
        completedAt: Date? = nil,
        mayComplete: Bool = true,
        provenanceVersion: String? = nil
    ) -> HouseholdWorkItem {
        let completion: HouseholdWorkCompletion = completedAt.map(HouseholdWorkCompletion.completed) ?? .open
        return .init(occurrence: .init(itemID: .init(rawValue: id), occurrenceID: .init(rawValue: occurrence), itemVersion: itemVersion, recurrenceRuleID: recurrenceRule, recurrenceExceptionID: exception), title: title, itemPurpose: itemPurpose, assignee: assignee, temporal: .init(dueAt: dueAt, doBlock: doBlock, isAllDay: allDay, timeZoneIdentifier: timeZone), completion: completion, completionAuthority: .init(accountID: list.accountID, sourceID: list.sourceID, listID: list.listID, adapterReportedMayComplete: mayComplete), provenance: .init(configuredScopeID: .init(rawValue: "scope-\(list.listID.rawValue)"), sourceIdentity: list.sourceID, evidenceID: .init(rawValue: UUID(uuidString: "00000000-0000-4000-8000-000000000061")!), observedAt: now, sourceVersion: provenanceVersion ?? list.sourceVersion), priorGenerationID: priorGeneration)
    }
}
