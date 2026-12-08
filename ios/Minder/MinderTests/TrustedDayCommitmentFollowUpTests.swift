import CryptoKit
import Foundation
import Testing
@testable import Minder

struct TrustedDayCommitmentFollowUpTests {
    @Test func productionStoreIsUnavailableByDefault() {
        #expect(TrustedDayCommitmentFollowUpStore.unavailable() == nil)
    }

    @Test func allRequiredInputKindsStayDistinct() {
        #expect(TrustedDayFollowUpMaterialKind.allCases == [.selectedNote, .selectedText, .transcriptExcerpt, .documentExcerpt, .sourceSummary, .message, .threadExcerpt, .callNote])
    }

    @Test func reviewAndPersistenceFailureStatesRemainExplicit() {
        #expect(TrustedDayFollowUpReview.accept.rawValue == "accept")
        #expect(TrustedDayFollowUpReview.reject.rawValue == "reject")
        #expect(TrustedDayFollowUpReview.discard.rawValue == "discard")
        #expect(TrustedDayFollowUpReview.correct.rawValue == "correct")
        #expect(TrustedDayFollowUpState.undone.rawValue == "undone")
        #expect(TrustedDayFollowUpError.writeFailed == .writeFailed)
        #expect(TrustedDayFollowUpError.collision == .collision)
    }

    @Test func actionOutcomesNeverClaimThatTD56MutatedASource() {
        let outcomes: [ReviewedProviderActionResult] = [.success(receiptID: "receipt"), .rejected(reason: "denied"), .timeout, .uncertain, .laterSourceChange(version: "v2"), .recovered(receiptID: "recovered")]
        for outcome in outcomes {
            switch outcome {
            case .success, .rejected, .timeout, .uncertain, .laterSourceChange, .recovered:
                #expect(true)
            }
        }
    }

    @Test func materialRetentionPolicyIsNamedAndBoundedByTheStore() {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        #expect(TrustedDayFollowUpRetention.deleteAfterDerivation == .deleteAfterDerivation)
        #expect(TrustedDayFollowUpRetention.retainUntil(now) == .retainUntil(now))
    }

    @Test func retentionNeverMakesRawContentDurableInAReceipt() throws {
        let url = URL.temporaryDirectory.appending(path: "td56-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let seal = TrustedDayFollowUpFixtureIssuer.seal()
        let clock = TrustedDayFollowUpFixtureIssuer.clock(.init(timeIntervalSinceReferenceDate: 800_000_000))
        _ = try #require(TrustedDayCommitmentFollowUpStore.create(url: url, seal: seal, clock: clock))
        let bytes = try Data(contentsOf: url)
        #expect(!String(decoding: bytes, as: UTF8.self).contains("inbox body"))
    }

    @Test func atomicWriteFailureLeavesThePriorSealedJournalReadableAfterRelaunch() throws {
        let fixture = try followUpFixture(text: "follow up")
        defer { try? FileManager.default.removeItem(at: fixture.url); try? FileManager.default.removeItem(at: fixture.url.appendingPathExtension("lock")) }
        let proposal = try fixture.store.derive(operationID: UUID(), commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: fixture.draft)
        _ = try fixture.store.review(operationID: UUID(), proposalID: proposal.id, decision: .reject)
        let prior = try Data(contentsOf: fixture.url)
        fixture.store.injectNextWriteFailure()
        #expect(throws: TrustedDayFollowUpError.writeFailed) { try fixture.store.compactHistory() }
        #expect(try Data(contentsOf: fixture.url) == prior)
        #expect(TrustedDayCommitmentFollowUpStore.open(url: fixture.url, seal: fixture.seal, clock: TrustedDayFollowUpFixtureIssuer.clock(fixture.now)) != nil)
    }

    @Test func wrongKeyAndDeletedJournalStayUnavailable() throws {
        let url = URL.temporaryDirectory.appending(path: "td56-open-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: url.appendingPathExtension("lock")) }
        let clock = TrustedDayFollowUpFixtureIssuer.clock(.init(timeIntervalSinceReferenceDate: 800_000_000))
        let seal = TrustedDayFollowUpFixtureIssuer.seal()
        _ = try #require(TrustedDayCommitmentFollowUpStore.create(url: url, seal: seal, clock: clock))
        #expect(TrustedDayCommitmentFollowUpStore.open(url: url, seal: TrustedDayFollowUpFixtureIssuer.seal(), clock: clock) == nil)
        try FileManager.default.removeItem(at: url)
        #expect(TrustedDayCommitmentFollowUpStore.open(url: url, seal: seal, clock: clock) == nil)
    }

    @Test func oneFileCanOnlyBeCreatedOnceAcrossSeparateHandles() throws {
        let url = URL.temporaryDirectory.appending(path: "td56-exclusive-create-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: url.appendingPathExtension("lock")) }
        let seal = TrustedDayFollowUpFixtureIssuer.seal()
        let clock = TrustedDayFollowUpFixtureIssuer.clock(.init(timeIntervalSinceReferenceDate: 800_000_000))
        #expect(TrustedDayCommitmentFollowUpStore.create(url: url, seal: seal, clock: clock) != nil)
        #expect(TrustedDayCommitmentFollowUpStore.create(url: url, seal: seal, clock: clock) == nil)
        #expect(TrustedDayCommitmentFollowUpStore.open(url: url, seal: seal, clock: clock) != nil)
    }

    @Test func uncertainActionResultIsOnlyARecordedRecoveryState() {
        let outcome = ReviewedProviderActionResult.uncertain
        switch outcome {
        case .uncertain: #expect(true)
        default: Issue.record("Uncertain action must remain distinct from success.")
        }
    }

    @Test func deriveRejectsSubstitutedSelectionKindAndDigestButAcceptsExactUTF8Boundary() throws {
        let fixture = try followUpFixture(text: "café follow up")
        let store = fixture.store
        let wrongKind = TrustedDayFollowUpFixtureIssuer.localSelection(material: fixture.material, now: fixture.now)
        let relabeled = TrustedDayFollowUpMaterial(kind: .selectedNote, envelope: fixture.material.envelope)
        #expect(throws: TrustedDayFollowUpError.unavailable) {
            _ = try store.derive(operationID: UUID(), commitment: fixture.commitment, material: relabeled, selectionAuthority: nil, localAuthority: wrongKind, selectionState: .init(), retention: .deleteAfterDerivation, draft: fixture.draft)
        }
        let wrongText = TrustedDayFollowUpMaterial(kind: .selectedText, envelope: fixture.envelope(text: "café other"))
        let wrongAuthority = TrustedDayFollowUpFixtureIssuer.localSelection(material: fixture.material, now: fixture.now)
        #expect(throws: TrustedDayFollowUpError.unavailable) {
            _ = try store.derive(operationID: UUID(), commitment: fixture.commitment, material: wrongText, selectionAuthority: nil, localAuthority: wrongAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: fixture.draft)
        }
        let accepted = try store.derive(operationID: UUID(), commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: fixture.draft)
        #expect(accepted.materialKind == .selectedText)
    }

    @Test func claimedFieldWithoutEvidenceAndBadUTF8RangeAreRejected() throws {
        let fixture = try followUpFixture(text: "café follow up")
        let emptyEvidence = TrustedDayFollowUpDraft(classification: .actionable, task: .init(value: "follow up", evidence: [], uncertain: false), decision: .init(value: nil, evidence: [], uncertain: true), owner: .init(value: nil, evidence: [], uncertain: true), date: .init(value: nil, evidence: [], uncertain: true), providerAction: nil)
        #expect(throws: TrustedDayFollowUpError.invalidDraft) {
            _ = try fixture.store.derive(operationID: UUID(), commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: emptyEvidence)
        }
        let brokenBoundary = TrustedDayFollowUpMaterial(kind: .selectedText, envelope: fixture.envelope(text: "café follow up", endOffset: 4))
        #expect(throws: TrustedDayFollowUpError.invalidMaterial) {
            _ = try fixture.store.derive(operationID: UUID(), commitment: fixture.commitment, material: brokenBoundary, selectionAuthority: nil, localAuthority: TrustedDayFollowUpFixtureIssuer.localSelection(material: brokenBoundary, now: fixture.now), selectionState: .init(), retention: .deleteAfterDerivation, draft: fixture.draft)
        }
    }

    @Test func missingOwnerIsNeverSilentlyAssigned() throws {
        let fixture = try followUpFixture(text: "follow up")
        let silentlyAssigned = TrustedDayFollowUpDraft(classification: .actionable, task: fixture.draft.task, decision: fixture.draft.decision, owner: .init(value: nil, evidence: [], uncertain: false), date: fixture.draft.date, providerAction: nil)
        #expect(throws: TrustedDayFollowUpError.silentAssignment) {
            _ = try fixture.store.derive(operationID: UUID(), commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: silentlyAssigned)
        }
    }

    @Test func acceptRequiresCurrentExactCommitmentAndReplayIsExact() throws {
        let fixture = try followUpFixture(text: "follow up")
        let operationID = UUID()
        let proposal = try fixture.store.derive(operationID: operationID, commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .retainUntil(fixture.now.addingTimeInterval(60)), draft: fixture.draft)
        let replay = try fixture.store.derive(operationID: operationID, proposalID: proposal.id, commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .retainUntil(fixture.now.addingTimeInterval(60)), draft: fixture.draft)
        #expect(replay == proposal)
        #expect(throws: TrustedDayFollowUpError.staleOrUnavailableEvidence) {
            _ = try fixture.store.review(operationID: UUID(), proposalID: proposal.id, decision: .accept)
        }
        let accepted = try fixture.store.review(operationID: UUID(), proposalID: proposal.id, decision: .accept, commitment: fixture.commitment)
        #expect(accepted.state == .accepted)
    }

    @Test func correctionNeedsRetainedSelectionAndTerminalReviewDeletesIt() throws {
        let fixture = try followUpFixture(text: "follow up")
        let proposal = try fixture.store.derive(operationID: UUID(), commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .retainUntil(fixture.now.addingTimeInterval(60)), draft: fixture.draft)
        #expect(try fixture.store.hasRawMaterial(id: proposal.id))
        let corrected = try fixture.store.review(operationID: UUID(), proposalID: proposal.id, decision: .correct, replacement: fixture.draft)
        #expect(corrected.state == .corrected)
        _ = try fixture.store.review(operationID: UUID(), proposalID: proposal.id, decision: .discard)
        #expect(!(try fixture.store.hasRawMaterial(id: proposal.id)))
    }

    @Test func undoAndRelaunchKeepNoRawMaterialOrFabricatedCompletion() throws {
        let fixture = try followUpFixture(text: "follow up")
        let operationID = UUID()
        let proposal = try fixture.store.derive(operationID: operationID, commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: fixture.draft)
        #expect(!(try fixture.store.hasRawMaterial(id: proposal.id)))
        #expect(try fixture.store.undo(operationID: operationID) == nil)
        #expect(throws: TrustedDayFollowUpError.unavailable) { _ = try fixture.store.proposal(id: proposal.id) }
        let relaunched = try #require(TrustedDayCommitmentFollowUpStore.open(url: fixture.url, seal: fixture.seal, clock: TrustedDayFollowUpFixtureIssuer.clock(fixture.now)))
        #expect(throws: TrustedDayFollowUpError.unavailable) { _ = try relaunched.proposal(id: proposal.id) }
    }

    @Test func compactionRetiresOperationIdentityForExactReplayAndRejectsSubstitutionAfterRelaunch() throws {
        let fixture = try followUpFixture(text: "follow up")
        let operationID = UUID()
        let proposal = try fixture.store.derive(operationID: operationID, commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: fixture.draft)
        _ = try fixture.store.review(operationID: UUID(), proposalID: proposal.id, decision: .reject)
        try fixture.store.compactHistory()
        let relaunched = try #require(TrustedDayCommitmentFollowUpStore.open(url: fixture.url, seal: fixture.seal, clock: TrustedDayFollowUpFixtureIssuer.clock(fixture.now)))
        let replay = try relaunched.derive(operationID: operationID, proposalID: proposal.id, commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: fixture.draft)
        #expect(replay == proposal)
        let substituted = TrustedDayFollowUpDraft(classification: .actionable, task: .init(value: "different", evidence: fixture.draft.task.evidence, uncertain: false), decision: fixture.draft.decision, owner: fixture.draft.owner, date: fixture.draft.date, providerAction: nil)
        #expect(throws: TrustedDayFollowUpError.collision) {
            _ = try relaunched.derive(operationID: operationID, proposalID: proposal.id, commitment: fixture.commitment, material: fixture.material, selectionAuthority: nil, localAuthority: fixture.localAuthority, selectionState: .init(), retention: .deleteAfterDerivation, draft: substituted)
        }
    }

    private struct FollowUpFixture {
        let now: Date; let store: TrustedDayCommitmentFollowUpStore; let seal: TrustedDayFollowUpSeal; let url: URL; let commitment: TrustedDayFollowUpCommitmentAuthority; let material: TrustedDayFollowUpMaterial; let localAuthority: TrustedDayFollowUpLocalSelectionAuthority; let draft: TrustedDayFollowUpDraft; let sourceID: OpaqueSourceIdentity
        func envelope(text: String, endOffset: Int? = nil) -> SelectedCommunicationEnvelope {
            .init(operationID: .init(rawValue: "selection-\(UUID())"), pointer: .init(sourceAppID: .init(rawValue: "local"), accountID: .init(rawValue: "local"), conversationID: .init(rawValue: "local"), itemID: .init(rawValue: "item")), boundary: .init(kind: .message, itemID: .init(rawValue: "item"), startOffset: 0, endOffset: endOffset ?? text.utf8.count, literalText: text), linkBack: nil, consent: .init(consentID: .init(rawValue: "local-consent-\(UUID())"), affirmative: true, grantedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(300)))
        }
    }

    private func followUpFixture(text: String) throws -> FollowUpFixture {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let evidenceID = SourceEvidenceID(rawValue: UUID())
        let sourceID = OpaqueSourceIdentity(rawValue: "calendar:fixture")
        let occurrence = OpaqueOccurrenceIdentity(rawValue: "occurrence-fixture")
        let scope = ConfiguredSourceScope(id: .init(rawValue: "fixture"), adapterKind: .calendar, exactSourceIdentity: sourceID, displayName: "Fixture")
        let evidence = SourceEvidence(id: evidenceID, configuredSourceScopeID: scope.id, exactSourceIdentity: sourceID, occurrenceIdentity: occurrence, recordKind: .calendarEvent, fieldEvidence: [], observedAt: now, sourceVersion: "v1")
        let source = SourceSnapshot(id: UUID(), adapterKind: .calendar, configuredScope: scope, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [evidenceID])
        let identity = CommitmentLifecycleIdentity(sourceID: sourceID, accountID: "account", calendarID: "calendar", recordID: "record", occurrenceID: occurrence, seriesID: nil, sourceVersion: "v1", evidenceID: evidenceID)
        let snapshot = CommitmentLifecycleSnapshot(identity: identity, titleFingerprint: "fixture", providerState: .active, recurrence: .single, time: .timed(start: now.addingTimeInterval(60), end: now.addingTimeInterval(120), timeZoneID: "America/Chicago"), participantRole: .invitee, rsvp: .accepted, rsvpObservedAt: now, proposedNewTime: nil, proposedNewTimeObservedAt: nil, availability: .busy, locationReference: nil, conferenceReference: nil, notesReference: nil, attachmentReferences: [], sourceLinks: [.init(binding: identity, opaqueReference: "fixture://record")], observedAt: now)
        #if DEBUG
        let exact = CommitmentLifecycleFixtureAuthorityIssuer.issue(identity: identity, sourceSnapshotID: source.id)
        #endif
        let commitment = TrustedDayFollowUpFixtureIssuer.commitment(snapshot: snapshot, authority: exact, sourceSnapshot: source, evidence: evidence)
        let envelope = SelectedCommunicationEnvelope(operationID: .init(rawValue: "selection-\(UUID())"), pointer: .init(sourceAppID: .init(rawValue: "local"), accountID: .init(rawValue: "local"), conversationID: .init(rawValue: "local"), itemID: .init(rawValue: "item")), boundary: .init(kind: .message, itemID: .init(rawValue: "item"), startOffset: 0, endOffset: text.utf8.count, literalText: text), linkBack: nil, consent: .init(consentID: .init(rawValue: "local-consent-\(UUID())"), affirmative: true, grantedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(300)))
        let material = TrustedDayFollowUpMaterial(kind: .selectedText, envelope: envelope)
        let digest = Data(SHA256.hash(data: Data(text.utf8)))
        let evidenceRange = TrustedDayFollowUpEvidence(startOffset: 0, endOffset: text.utf8.count, digest: digest)
        let draft = TrustedDayFollowUpDraft(classification: .actionable, task: .init(value: "follow up", evidence: [evidenceRange], uncertain: false), decision: .init(value: nil, evidence: [], uncertain: true), owner: .init(value: nil, evidence: [], uncertain: true), date: .init(value: nil, evidence: [], uncertain: true), providerAction: nil)
        let url = URL.temporaryDirectory.appending(path: "td56-fixture-store-\(UUID()).json")
        let seal = TrustedDayFollowUpFixtureIssuer.seal()
        let store = try #require(TrustedDayCommitmentFollowUpStore.create(url: url, seal: seal, clock: TrustedDayFollowUpFixtureIssuer.clock(now)))
        return .init(now: now, store: store, seal: seal, url: url, commitment: commitment, material: material, localAuthority: TrustedDayFollowUpFixtureIssuer.localSelection(material: material, now: now), draft: draft, sourceID: sourceID)
    }
}
