import Foundation
import Testing
@testable import Minder

struct TrustedDayReflectionTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func productionReflectionIsUnavailableUntilTheTypedBridgeIsMounted() {
        #expect(TrustedDayReflectionAuthority.unavailable() == nil)
        #expect(TrustedDayReflectionLedger.unavailable() == nil)
    }

    @Test func dailyReflectionKeepsAllOutcomesDistinctAndChangedEvidenceUnknown() throws {
        let input = fixture(items: [.completed, .missed, .skipped, .moved, nil], changed: [false, false, false, false, true])
        let ledger = try #require(TrustedDayReflectionLedger.createFixture(url: url(), key: key(1)))
        let reflection = try ledger.reflect(input: input, now: now)
        #expect(reflection.items.map(\.outcome) == [.completed, .missed, .skipped, .moved, .unknown])
        #expect(reflection.items.last?.needsReview == true)
        #expect(reflection.items[0].estimateSeconds != reflection.items[0].actualSeconds)
    }

    @Test func explicitCheckInIsOptionalBoundedAndNeverInterpreted() throws {
        let absent = fixture(items: [.missed]); let ledger = try #require(TrustedDayReflectionLedger.createFixture(url: url(), key: key(2)))
        #expect(try ledger.reflect(input: absent, now: now).checkIn == nil)
        let present = fixture(items: [.missed], checkIn: .init(id: UUID(), note: "Need to revisit this tomorrow.", observedAt: now))
        #expect(try ledger.reflect(input: present, now: now).checkIn == present.explicitCheckIn)
        let bad = fixture(items: [.missed], checkIn: .init(id: UUID(), note: String(repeating: "x", count: 241), observedAt: now))
        #expect(throws: TrustedDayReflectionError.reviewRequired) { _ = try ledger.reflect(input: bad, now: now) }
    }

    @Test func dailyWeeklyBoundsTimezoneAndAuthorityExpiryFailClosed() throws {
        let ledger = try #require(TrustedDayReflectionLedger.createFixture(url: url(), key: key(3)))
        let dailyTooLong = fixture(window: .daily, ends: now.addingTimeInterval(37 * 3_600), items: [.missed])
        #expect(throws: TrustedDayReflectionError.outsideWindow) { _ = try ledger.reflect(input: dailyTooLong, now: now) }
        let week = fixture(window: .weekly, ends: now.addingTimeInterval(7 * 86_400), authorityExpires: now.addingTimeInterval(7 * 86_400), items: [.missed])
        #expect(try ledger.reflect(input: week, now: now).window == .weekly)
        let expired = fixture(authorityExpires: now, items: [.missed])
        #expect(throws: TrustedDayReflectionError.invalidAuthority) { _ = try ledger.reflect(input: expired, now: now) }
    }

    @Test func carryForwardRequiresKnownNonCompletedItemAndExplicitReview() throws {
        let ledger = try #require(TrustedDayReflectionLedger.createFixture(url: url(), key: key(4)))
        let reflection = try ledger.reflect(input: fixture(items: [.missed, nil], changed: [false, true]), now: now)
        let proposal = try ledger.proposeCarryForward(reflectionID: reflection.id, itemID: reflection.items[0].planItemID, proposedFor: now.addingTimeInterval(86_400))
        #expect(proposal.state == .proposed)
        #expect(throws: TrustedDayReflectionError.reviewRequired) { _ = try ledger.proposeCarryForward(reflectionID: reflection.id, itemID: reflection.items[1].planItemID, proposedFor: now) }
        let accept = try ledger.issue(proposal: proposal, decision: .accept, now: now)
        let receipt = try ledger.apply(accept, proposal: proposal, decision: .accept, now: now)
        #expect(receipt.after == .accepted && !receipt.sourceWasChanged)
    }

    @Test func correctionRejectAndExactUndoAreLocalAndReplayIsStableAcrossRelaunch() throws {
        let location = url(), store = try #require(TrustedDayReflectionLedger.createFixture(url: location, key: key(5)))
        let reflection = try store.reflect(input: fixture(items: [.moved]), now: now)
        let proposal = try store.proposeCarryForward(reflectionID: reflection.id, itemID: reflection.items[0].planItemID, proposedFor: now)
        let edit = try store.issue(proposal: proposal, decision: .edit, now: now)
        let edited = try store.apply(edit, proposal: proposal, decision: .edit, correction: "Move to next review", now: now)
        #expect(edited.after == .proposed)
        let editedProposal = try store.proposal(id: proposal.id)
        let rejected = try store.issue(proposal: editedProposal, decision: .reject, now: now)
        _ = try store.apply(rejected, proposal: editedProposal, decision: .reject, now: now)
        let reopened = try #require(TrustedDayReflectionLedger.openFixture(url: location, key: key(5)))
        #expect(try reopened.apply(rejected, proposal: editedProposal, decision: .reject, now: now).after == .rejected)
        let rejectedProposal = try reopened.proposal(id: proposal.id)
        let undo = try reopened.issue(proposal: rejectedProposal, decision: .undo, now: now)
        #expect(try reopened.apply(undo, proposal: rejectedProposal, decision: .undo, now: now).after == .proposed)
    }

    @Test func forgedStaleCollisionTamperWrongKeyAndFailedWriteFailClosed() throws {
        let location = url(), store = try #require(TrustedDayReflectionLedger.createFixture(url: location, key: key(6)))
        let bad = fixture(items: [.missed], tampered: true)
        #expect(throws: TrustedDayReflectionError.invalidAuthority) { _ = try store.reflect(input: bad, now: now) }
        let reflection = try store.reflect(input: fixture(items: [.missed]), now: now)
        let proposal = try store.proposeCarryForward(reflectionID: reflection.id, itemID: reflection.items[0].planItemID, proposedFor: now)
        let cap = try store.issue(id: UUID(), proposal: proposal, decision: .accept, now: now)
        #expect(throws: TrustedDayReflectionError.expired) { _ = try store.apply(cap, proposal: proposal, decision: .accept, now: now.addingTimeInterval(300)) }
        #expect(TrustedDayReflectionLedger.openFixture(url: location, key: key(7)) == nil)
        try Data("tamper".utf8).write(to: location)
        #expect(TrustedDayReflectionLedger.openFixture(url: location, key: key(6)) == nil)
    }

    @Test func twoHandlesAndWriteFailurePreserveThePriorLedger() throws {
        let location = url(), first = try #require(TrustedDayReflectionLedger.createFixture(url: location, key: key(8)))
        let second = try #require(TrustedDayReflectionLedger.openFixture(url: location, key: key(8)))
        let input = fixture(items: [.skipped]), reflection = try first.reflect(input: input, now: now)
        #expect(try second.reflect(id: reflection.id, input: input, now: now) == reflection)
        #if DEBUG
        first.simulateNextWriteFailure()
        #expect(throws: TrustedDayReflectionError.writeFailed) { _ = try first.reflect(input: fixture(items: [.missed]), now: now) }
        #endif
        #expect(try #require(TrustedDayReflectionLedger.openFixture(url: location, key: key(8))).reflect(id: reflection.id, input: input, now: now) == reflection)
    }

    @Test func reflectionIDRejectsChangedSourceCheckInAndWindow() throws {
        let ledger = try #require(TrustedDayReflectionLedger.createFixture(url: url(), key: key(9)))
        let id = UUID(), original = fixture(items: [.missed], checkIn: .init(id: UUID(), note: "first", observedAt: now))
        _ = try ledger.reflect(id: id, input: original, now: now)
        #expect(throws: TrustedDayReflectionError.collision) { _ = try ledger.reflect(id: id, input: fixture(items: [.missed], checkIn: .init(id: UUID(), note: "changed", observedAt: now)), now: now) }
        #expect(throws: TrustedDayReflectionError.collision) { _ = try ledger.reflect(id: id, input: fixture(window: .weekly, items: [.missed]), now: now) }
    }

    @Test func reflectionIDAlsoBindsFullFocusEvidence() throws {
        let ledger = try #require(TrustedDayReflectionLedger.createFixture(url: url(), key: key(12)))
        let id = UUID(), base = fixture(items: [.missed])
        let evidence = TrustedDayReflectionFocusEvidence(operationID: UUID(), inputDigest: Data("focus-proof".utf8), action: .completeSuggestion, sourceWasChanged: false)
        let originalAuthority = TrustedDayReflectionFixtureAuthorityIssuer.issue(planDigest: base.authority.planDigest, sourceDigest: base.authority.sourceDigest, now: base.authority.issuedAt, expiresAt: base.authority.expiresAt, timeZoneIdentifier: base.authority.timeZoneIdentifier, focus: [evidence])
        let original = TrustedDayReflectionInput(authority: originalAuthority, window: base.window, startsAt: base.startsAt, endsAt: base.endsAt, planItems: base.planItems, explicitCheckIn: base.explicitCheckIn)
        _ = try ledger.reflect(id: id, input: original, now: now)
        for focus in [[], [evidence, .init(operationID: UUID(), inputDigest: Data("second".utf8), action: .pauseSuggestion, sourceWasChanged: false)], [.init(operationID: evidence.operationID, inputDigest: Data("substituted".utf8), action: .completeSuggestion, sourceWasChanged: false)]] {
            let authority = TrustedDayReflectionFixtureAuthorityIssuer.issue(planDigest: original.authority.planDigest, sourceDigest: original.authority.sourceDigest, now: original.authority.issuedAt, expiresAt: original.authority.expiresAt, timeZoneIdentifier: original.authority.timeZoneIdentifier, focus: focus)
            let changed = TrustedDayReflectionInput(authority: authority, window: original.window, startsAt: original.startsAt, endsAt: original.endsAt, planItems: original.planItems, explicitCheckIn: original.explicitCheckIn)
            #expect(throws: TrustedDayReflectionError.collision) { _ = try ledger.reflect(id: id, input: changed, now: now) }
        }
    }

    @Test func expiredUnusedCapabilitiesRetireAndExactConsumedReplaySurvivesExpiry() throws {
        let location = url(), ledger = try #require(TrustedDayReflectionLedger.createFixture(url: location, key: key(10)))
        let reflection = try ledger.reflect(input: fixture(items: [.missed]), now: now)
        let proposal = try ledger.proposeCarryForward(reflectionID: reflection.id, itemID: reflection.items[0].planItemID, proposedFor: now)
        let consumed = try ledger.issue(proposal: proposal, decision: .edit, now: now)
        let receipt = try ledger.apply(consumed, proposal: proposal, decision: .edit, correction: "keep", now: now)
        #expect(try ledger.apply(consumed, proposal: proposal, decision: .edit, correction: "keep", now: now.addingTimeInterval(300)) == receipt)
        let current = try ledger.proposal(id: proposal.id)
        for _ in 0..<64 { _ = try ledger.issue(proposal: current, decision: .edit, now: now) }
        _ = try ledger.issue(proposal: current, decision: .edit, now: now.addingTimeInterval(300))
    }

    @Test func terminalLineageNeverEvictsAfterMoreThan256CompactionsAndRelaunch() throws {
        let location = url(), ledger = try #require(TrustedDayReflectionLedger.createFixture(url: location, key: key(11)))
        let reflection = try ledger.reflect(input: fixture(items: [.moved]), now: now)
        let proposal = try ledger.proposeCarryForward(reflectionID: reflection.id, itemID: reflection.items[0].planItemID, proposedFor: now)
        let firstID = UUID()
        var current = proposal
        for index in 0..<320 {
            let id = index == 0 ? firstID : UUID()
            let operation = try ledger.issue(id: id, proposal: current, decision: .edit, now: now)
            _ = try ledger.apply(operation, proposal: current, decision: .edit, correction: "edit-\(index)", now: now)
            current = try ledger.proposal(id: proposal.id)
        }
        let reopened = try #require(TrustedDayReflectionLedger.openFixture(url: location, key: key(11)))
        #expect(throws: TrustedDayReflectionError.replay) { _ = try reopened.issue(id: firstID, proposal: current, decision: .edit, now: now) }
        let terminal = try reopened.issue(proposal: current, decision: .edit, now: now)
        #expect(throws: TrustedDayReflectionError.capacity) { _ = try reopened.apply(terminal, proposal: current, decision: .edit, correction: "over terminal capacity", now: now) }
    }

    @Test func consumedOperationCannotBeReissuedWhileItsReceiptIsStillActive() throws {
        let location = url(), ledger = try #require(TrustedDayReflectionLedger.createFixture(url: location, key: key(14)))
        let reflection = try ledger.reflect(input: fixture(items: [.moved]), now: now)
        let proposal = try ledger.proposeCarryForward(reflectionID: reflection.id, itemID: reflection.items[0].planItemID, proposedFor: now)
        let operationID = UUID()
        let operation = try ledger.issue(id: operationID, proposal: proposal, decision: .edit, now: now)
        _ = try ledger.apply(operation, proposal: proposal, decision: .edit, correction: "first", now: now)

        let reopened = try #require(TrustedDayReflectionLedger.openFixture(url: location, key: key(14)))
        let current = try reopened.proposal(id: proposal.id)
        #expect(throws: TrustedDayReflectionError.replay) {
            _ = try reopened.issue(id: operationID, proposal: current, decision: .edit, now: now)
        }
    }

    @Test func undoRestoresExactPriorCorrectionInCausalOrderAcrossCompactionAndRelaunch() throws {
        let location = url(), ledger = try #require(TrustedDayReflectionLedger.createFixture(url: location, key: key(13)))
        let reflection = try ledger.reflect(input: fixture(items: [.moved]), now: now)
        let initial = try ledger.proposeCarryForward(reflectionID: reflection.id, itemID: reflection.items[0].planItemID, proposedFor: now)
        let first = try ledger.issue(proposal: initial, decision: .edit, now: now)
        _ = try ledger.apply(first, proposal: initial, decision: .edit, correction: "first correction", now: now)
        let afterFirst = try ledger.proposal(id: initial.id)
        let second = try ledger.issue(proposal: afterFirst, decision: .edit, now: now)
        _ = try ledger.apply(second, proposal: afterFirst, decision: .edit, correction: "second correction", now: now)
        let afterSecond = try ledger.proposal(id: initial.id)
        let undo = try ledger.issue(proposal: afterSecond, decision: .undo, now: now)
        _ = try ledger.apply(undo, proposal: afterSecond, decision: .undo, now: now)
        #expect(try ledger.proposal(id: initial.id).correctedValue == "first correction")

        var current = try ledger.proposal(id: initial.id)
        for index in 0..<66 {
            let operation = try ledger.issue(proposal: current, decision: .edit, now: now)
            _ = try ledger.apply(operation, proposal: current, decision: .edit, correction: "compacted-\(index)", now: now)
            current = try ledger.proposal(id: initial.id)
        }
        let reopened = try #require(TrustedDayReflectionLedger.openFixture(url: location, key: key(13)))
        let latest = try reopened.proposal(id: initial.id)
        let afterRelaunchUndo = try reopened.issue(proposal: latest, decision: .undo, now: now)
        _ = try reopened.apply(afterRelaunchUndo, proposal: latest, decision: .undo, now: now)
        #expect(try reopened.proposal(id: initial.id).correctedValue == "compacted-64")
        for _ in 0..<65 {
            let value = try reopened.proposal(id: initial.id)
            let operation = try reopened.issue(proposal: value, decision: .undo, now: now)
            _ = try reopened.apply(operation, proposal: value, decision: .undo, now: now)
        }
        #expect(try reopened.proposal(id: initial.id).correctedValue == "first correction")
    }

    private func fixture(window: TrustedDayReflectionWindow = .daily, ends: Date? = nil, authorityExpires: Date? = nil, items: [TrustedDayReflectionOutcome?], changed: [Bool]? = nil, checkIn: TrustedDayReflectionCheckIn? = nil, tampered: Bool = false) -> TrustedDayReflectionInput {
        let plan = Data("reviewed-plan".utf8), source = Data("exact-source-view".utf8)
        let authority = TrustedDayReflectionFixtureAuthorityIssuer.issue(planDigest: plan, sourceDigest: source, now: now, expiresAt: authorityExpires ?? now.addingTimeInterval(7 * 86_400), timeZoneIdentifier: "America/Chicago")
        let sealed = tampered ? TrustedDayReflectionFixtureAuthorityIssuer.tampered(authority) : authority
        let values = items.enumerated().map { index, outcome in TrustedDayReflectionPlanItem(id: UUID(), reviewedPlanDigest: plan, sourceEvidenceDigest: Data("source-\(index)".utf8), estimatedSeconds: 3_600, actualSeconds: index == 0 ? 1_800 : nil, reportedOutcome: outcome, sourceChangedOrUnavailable: changed?[index] ?? false) }
        return .init(authority: sealed, window: window, startsAt: now, endsAt: ends ?? now.addingTimeInterval(window == .daily ? 3_600 : 6 * 86_400), planItems: values, explicitCheckIn: checkIn)
    }
    private func key(_ byte: UInt8) -> Data { Data(repeating: byte, count: 32) }
    private func url() -> URL { URL.temporaryDirectory.appending(path: "td58-\(UUID()).json") }
}
