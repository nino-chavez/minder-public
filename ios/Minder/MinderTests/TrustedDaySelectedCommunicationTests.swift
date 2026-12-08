import Foundation
import Testing
@testable import Minder

struct TrustedDaySelectedCommunicationTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func exactSelectionAndSourceAccountItemThreadSubstitutionAreRejected() {
        let fixture = makeFixture()
        let accepted = reconcile(fixture)
        if case let .accepted(draft) = accepted.1 {
            #expect(draft.pointer.itemID == fixture.envelope.pointer.itemID)
            #expect(draft.boundary?.literalText == fixture.envelope.boundary.literalText)
        } else { Issue.record("Expected the exact fixture selection to be accepted") }

        for pointer in [
            pointer(sourceApp: "other-source"), pointer(account: "other-account"),
            pointer(conversation: "other-thread"), pointer(item: "other-item")
        ] {
            let wrong = envelope(fixture.envelope, pointer: pointer, boundary: boundary(item: pointer.itemID))
            #expect(reconcile(.init(envelope: wrong, authority: fixture.authority)).1 == .rejected(.invalidAuthority))
        }
    }

    @Test func unselectedThreadAndHistoryAreUnavailableAndContentIsMinimized() throws {
        let fixture = makeFixture(kind: .threadExcerpt)
        let (_, result) = reconcile(fixture)
        guard case let .accepted(draft) = result else { Issue.record("Expected accepted draft"); return }
        let data = try JSONEncoder().encode(draft)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains(fixture.envelope.boundary.literalText))
        #expect(!json.contains("unselected thread history"))
        #expect(!json.contains("ambient inbox"))
        #expect(draft.boundary?.endOffset == fixture.envelope.boundary.endOffset)
    }

    @Test func consentReplayAndCollisionFailClosed() {
        let fixture = makeFixture()
        let (state, _) = reconcile(fixture)
        #expect(reconcile(fixture, state: state).1 == .replay(state.drafts[fixture.envelope.operationID]!))

        let other = makeFixture(operation: "other-operation", authority: "other-authority", consent: fixture.envelope.consent.consentID.rawValue)
        #expect(reconcile(other, state: state).1 == .rejected(.consentCollision))
    }

    @Test func consentTimeWindowFailsClosedBeforeReplayOrDedupeAndHonorsExactBoundaries() {
        let future = makeFixture(operation: "future-operation", authority: "future-authority", consent: "future-consent", grantedAt: now.addingTimeInterval(1), expiresAt: now.addingTimeInterval(60))
        let (futureState, futureResult) = reconcile(future)
        #expect(futureResult == .rejected(.consentNotYetGranted))
        #expect(futureState == .init())

        let expired = makeFixture(operation: "expired-operation", authority: "expired-authority", consent: "expired-consent", grantedAt: now.addingTimeInterval(-60), expiresAt: now)
        let (expiredState, expiredResult) = reconcile(expired)
        #expect(expiredResult == .rejected(.consentExpired))
        #expect(expiredState == .init())

        let boundary = makeFixture(operation: "boundary-operation", authority: "boundary-authority", consent: "boundary-consent", grantedAt: now, expiresAt: now.addingTimeInterval(1))
        if case .accepted = reconcile(boundary).1 {} else { Issue.record("Consent must be active at its granted boundary") }
        #expect(reconcile(boundary, at: now.addingTimeInterval(1)).1 == .rejected(.consentExpired))
    }

    @Test func reissuedAuthorityAndDuplicateOperationAreStableDeduplicatedOutcomes() {
        let fixture = makeFixture()
        let (acceptedState, _) = reconcile(fixture)
        let reissued = makeFixture(operation: "operation-2", authority: "authority-2", consent: "consent-2")
        let (deduplicatedState, first) = reconcile(reissued, state: acceptedState)
        #expect(first == .deduplicated)
        #expect(reconcile(reissued, state: deduplicatedState).1 == .deduplicated)

        var altered = reissued.envelope
        altered = SelectedCommunicationEnvelope(operationID: altered.operationID, pointer: altered.pointer, boundary: boundary(item: altered.pointer.itemID, text: "Changed literal"), linkBack: altered.linkBack, consent: altered.consent)
        #expect(reconcile(.init(envelope: altered, authority: reissued.authority), state: deduplicatedState).1 == .rejected(.invalidAuthority))
    }

    @Test func correctionDiscardAndSaveAreExplicitAndRawContentIsRemovedOnSave() {
        let fixture = makeFixture()
        let (state, _) = reconcile(fixture)
        let (correctedState, corrected) = SelectedCommunicationIntake.decide(.correct, operationID: fixture.envelope.operationID, correctionText: "Corrected by the person", into: state, now: now)
        if case let .accepted(draft) = corrected { #expect(draft.status == .corrected) } else { Issue.record("Expected correction") }
        let (savedState, saved) = SelectedCommunicationIntake.decide(.save, operationID: fixture.envelope.operationID, into: correctedState, now: now)
        if case let .accepted(draft) = saved { #expect(draft.status == .saved); #expect(draft.boundary == nil) } else { Issue.record("Expected save") }
        let (_, discarded) = SelectedCommunicationIntake.decide(.discard, operationID: fixture.envelope.operationID, into: savedState, now: now)
        #expect(discarded == .rejected(.invalidDecision))
    }

    @Test func discardAndRetentionDeletionAreIrreversible() {
        let fixture = makeFixture()
        let (state, _) = reconcile(fixture)
        let (discardedState, discarded) = SelectedCommunicationIntake.decide(.discard, operationID: fixture.envelope.operationID, into: state, now: now)
        if case let .accepted(draft) = discarded { #expect(draft.status == .discarded); #expect(draft.boundary == nil) } else { Issue.record("Expected discard") }
        #expect(SelectedCommunicationIntake.decide(.save, operationID: fixture.envelope.operationID, into: discardedState, now: now).1 == .rejected(.invalidDecision))

        let expiring = makeFixture(expiresAt: now.addingTimeInterval(1))
        let (expiringState, _) = reconcile(expiring)
        let (_, deleted) = SelectedCommunicationIntake.decide(.save, operationID: expiring.envelope.operationID, into: expiringState, now: now.addingTimeInterval(1))
        if case let .accepted(draft) = deleted { #expect(draft.status == .deleted); #expect(draft.boundary == nil) } else { Issue.record("Expected retention deletion") }
    }

    @Test func expiryWithoutDecisionPurgesReloadedAndCopiedStateContentAndCounts() throws {
        let fixture = makeFixture(expiresAt: now.addingTimeInterval(1))
        let (state, _) = reconcile(fixture)
        let (correctedState, _) = SelectedCommunicationIntake.decide(.correct, operationID: fixture.envelope.operationID, correctionText: "Person correction", into: state, now: now)
        let data = try JSONEncoder().encode(correctedState)
        let reloaded = try SelectedCommunicationState.reload(data, now: now.addingTimeInterval(1))
        let copied = correctedState
        let (purgedCopied, _) = SelectedCommunicationIntake.reconcile(fixture.envelope, authority: nil, into: copied, now: now.addingTimeInterval(1))
        for value in [reloaded, purgedCopied] {
            let json = try #require(String(data: JSONEncoder().encode(value), encoding: .utf8))
            #expect(!json.contains(fixture.envelope.boundary.literalText))
            #expect(!json.contains("Person correction"))
            #expect(!json.contains("endOffset"))
            #expect(!json.contains("startOffset"))
        }
    }

    @Test func missingLinkAndCopiedValuesCannotBecomeAuthority() {
        let fixture = makeFixture()
        let noLink = withoutLink(fixture.envelope)
        #expect(reconcile(.init(envelope: noLink, authority: authority(for: noLink, id: "missing-link"))).1 == .rejected(.missingLinkBack))

        let (state, _) = reconcile(fixture)
        let copied = makeFixture(operation: "copied-operation", authority: fixture.authority.authorityID.rawValue, consent: "copied-consent")
        #expect(reconcile(copied, state: state).1 == .rejected(.invalidAuthority))
        #expect(SelectedCommunicationSelectionAuthority.runtimeAuthority() == nil)
    }

    private struct Fixture { let envelope: SelectedCommunicationEnvelope; let authority: SelectedCommunicationSelectionAuthority }

    private func makeFixture(kind: SelectedCommunicationKind = .message, operation: String = "operation-1", authority: String = "authority-1", consent: String = "consent-1", grantedAt: Date? = nil, expiresAt: Date? = nil) -> Fixture {
        let literal = "Pickup is at four thirty."
        let item = id("message-44")
        let envelope = SelectedCommunicationEnvelope(operationID: id(operation), pointer: pointer(item: item.rawValue), boundary: boundary(item: item, kind: kind, text: literal), linkBack: .init(opaqueRouteID: id("route-44")), consent: .init(consentID: id(consent), affirmative: true, grantedAt: grantedAt ?? now, expiresAt: expiresAt ?? now.addingTimeInterval(600)))
        return .init(envelope: envelope, authority: self.authority(for: envelope, id: authority))
    }

    private func reconcile(_ fixture: Fixture, state: SelectedCommunicationState = .init(), at date: Date? = nil) -> (SelectedCommunicationState, SelectedCommunicationIntakeResult) {
        SelectedCommunicationIntake.reconcile(fixture.envelope, authority: fixture.authority, into: state, now: date ?? now)
    }

    private func authority(for envelope: SelectedCommunicationEnvelope, id: String) -> SelectedCommunicationSelectionAuthority {
        SelectedCommunicationFixtureAuthorityIssuer.issue(envelope: envelope, authorityID: self.id(id), issuedAt: now, expiresAt: now.addingTimeInterval(60))
    }

    private func pointer(sourceApp: String = "source-app", account: String = "account-1", conversation: String = "conversation-9", item: String = "message-44") -> SelectedCommunicationPointer { .init(sourceAppID: id(sourceApp), accountID: id(account), conversationID: id(conversation), itemID: id(item)) }
    private func id(_ value: String) -> SelectedCommunicationID { .init(rawValue: value) }
    private func boundary(item: SelectedCommunicationID, kind: SelectedCommunicationKind = .message, text: String = "Pickup is at four thirty.") -> SelectedCommunicationBoundary { .init(kind: kind, itemID: item, startOffset: 0, endOffset: text.utf16.count, literalText: text) }
    private func envelope(_ value: SelectedCommunicationEnvelope, pointer: SelectedCommunicationPointer, boundary: SelectedCommunicationBoundary) -> SelectedCommunicationEnvelope { .init(operationID: value.operationID, pointer: pointer, boundary: boundary, linkBack: value.linkBack, consent: value.consent) }
    private func withoutLink(_ value: SelectedCommunicationEnvelope) -> SelectedCommunicationEnvelope { .init(operationID: value.operationID, pointer: value.pointer, boundary: value.boundary, linkBack: nil, consent: value.consent) }
}
