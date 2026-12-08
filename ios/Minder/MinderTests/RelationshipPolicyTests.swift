import Foundation
import Testing
@testable import Minder

struct RelationshipPolicyTests {
    private let now = Date(timeIntervalSince1970: 1_800_100_000)

    @Test func exactSharedOccurrenceCanPresentTogetherWithoutReadingTitles() {
        let evidence = exactEvidence()

        let route = RelationshipPolicy.resolve(input(evidence: evidence, confidence: .exact, signals: [.exactOccurrenceIdentity]))

        #expect(route.relationship == .sameCommitment)
        #expect(route.presentation == .together)
        #expect(!route.requiresReview)
    }

    @Test func titleOnlyAndTimeLikeSignalsNeverCreateGrouping() {
        let evidence = [
            sourceEvidence(id: 1, source: "calendar-a", occurrence: "first-occurrence", titleFingerprint: "same-title"),
            sourceEvidence(id: 2, source: "calendar-b", occurrence: "second-occurrence", titleFingerprint: "same-title")
        ]

        let route = RelationshipPolicy.resolve(input(evidence: evidence, confidence: .likely, signals: [.matchingTimeWindow]))

        #expect(route.relationship == .unresolved)
        #expect(route.presentation == .needsReview)
        #expect(route.requiresReview)
    }

    @Test(arguments: [ConfidenceBand.likely, .ambiguous]) func uncertainCandidatesAlwaysNeedExactTargetReview(_ confidence: ConfidenceBand) {
        let route = RelationshipPolicy.resolve(input(evidence: distinctEvidence(), confidence: confidence, signals: [.matchingTimeWindow]))

        #expect(route.relationship == .unresolved)
        #expect(route.presentation == .needsReview)
        #expect(route.requiresReview)
    }

    @Test func conflictAndUnsupportedInputsFailClosed() {
        let conflict = RelationshipPolicy.resolve(input(evidence: distinctEvidence(), confidence: .conflicting, signals: [.conflictingField], exclusions: [.conflictingField]))
        #expect(conflict.relationship == .conflict)
        #expect(conflict.presentation == .conflictReview)

        let unsupportedCandidate = IntelligenceCandidate(
            id: .init(rawValue: uuid(9)),
            kind: .travelReadiness,
            proposedRelationship: .sameCommitment,
            evidenceIDs: [],
            exactTargets: [],
            deterministicSignals: [],
            confidenceBand: .exact,
            createdAt: now,
            expiresAt: nil
        )
        let unsupported = RelationshipPolicy.resolve(.init(evidence: distinctEvidence(), candidate: unsupportedCandidate, now: now))
        #expect(unsupported.relationship == .unresolved)
        #expect(unsupported.presentation == .needsReview)
        #expect(unsupported.confidence == .rejected)
    }

    @Test func rejectedCandidatesStaySeparateAndBlockingExclusionsStayUnresolved() {
        let rejected = RelationshipPolicy.resolve(input(evidence: distinctEvidence(), confidence: .rejected, signals: []))
        #expect(rejected.relationship == .separate)
        #expect(rejected.presentation == .separateRows)
        #expect(!rejected.requiresReview)

        for exclusion in [
            HardExclusion.sourceUnavailable,
            .permissionDenied,
            .exactTargetMissing,
            .changedEvidence,
            .privacyBoundary,
            .sourceWriteRequired,
            .expiredEvidence
        ] {
            let blocked = RelationshipPolicy.resolve(input(evidence: distinctEvidence(), confidence: .exact, signals: [.exactOccurrenceIdentity], exclusions: [exclusion]))
            #expect(blocked.relationship == .unresolved)
            #expect(blocked.presentation == .needsReview)
        }
    }

    @Test func currentReviewedSameAndRelatedRelationshipsRouteOnlyThroughBoundReceipt() throws {
        let sameEvidence = exactEvidence()
        let sameInput = try reviewedInput(evidence: sameEvidence, relationship: .sameCommitment, choice: .showTogether)
        let same = RelationshipPolicy.resolve(sameInput)
        #expect(same.relationship == .sameCommitment)
        #expect(same.presentation == .together)
        #expect(!same.requiresReview)

        let relatedEvidence = distinctEvidence()
        let relatedInput = try reviewedInput(evidence: relatedEvidence, relationship: .related, choice: .linkRelated)
        let related = RelationshipPolicy.resolve(relatedInput)
        #expect(related.relationship == .related)
        #expect(related.presentation == .linkedDistinctRows)
        #expect(!related.requiresReview)
    }

    @Test func changedSignaturesInvalidateReviewedRelationshipAndReturnToReview() throws {
        let original = exactEvidence()
        let reviewed = try reviewedInput(evidence: original, relationship: .sameCommitment, choice: .showTogether)
        let changed = [
            sourceEvidence(id: 1, source: "calendar-shared", occurrence: "shared-occurrence", titleFingerprint: "changed-a", sourceVersion: "v2"),
            sourceEvidence(id: 2, source: "calendar-shared", occurrence: "shared-occurrence", titleFingerprint: "b")
        ]

        let route = RelationshipPolicy.resolve(.init(
            evidence: changed,
            candidate: reviewed.candidate,
            reviewedRelationship: reviewed.reviewedRelationship,
            reviewedProposal: reviewed.reviewedProposal,
            reviewedDecision: reviewed.reviewedDecision,
            now: now
        ))

        #expect(route.relationship == .unresolved)
        #expect(route.presentation == .needsReview)
        #expect(route.confidence == .rejected)
    }

    @Test func reviewedKeepSeparateSuppressesSameSignatureSuggestionAndChangedEvidenceReturnsToReview() throws {
        let evidence = distinctEvidence()
        let reviewed = try reviewedInput(evidence: evidence, relationship: .separate, choice: .keepSeparate)

        let keptSeparate = RelationshipPolicy.resolve(reviewed)
        #expect(keptSeparate.relationship == .separate)
        #expect(keptSeparate.presentation == .separateRows)
        #expect(!keptSeparate.requiresReview)

        let changed = [
            sourceEvidence(id: 3, source: "calendar-a", occurrence: "first-occurrence", titleFingerprint: "a", sourceVersion: "v2"),
            sourceEvidence(id: 4, source: "calendar-b", occurrence: "second-occurrence", titleFingerprint: "b")
        ]
        let route = RelationshipPolicy.resolve(.init(
            evidence: changed,
            candidate: reviewed.candidate,
            reviewedRelationship: reviewed.reviewedRelationship,
            reviewedProposal: reviewed.reviewedProposal,
            reviewedDecision: reviewed.reviewedDecision,
            now: now
        ))
        #expect(route.relationship == .unresolved)
        #expect(route.requiresReview)
    }

    @Test func futureOrUnappliedAuthorityNeverComposesAReviewedRelationship() throws {
        let evidence = exactEvidence()
        let future = now.addingTimeInterval(30)
        let futureCandidate = candidate(
            evidence: evidence,
            confidence: .exact,
            signals: [.exactOccurrenceIdentity],
            createdAt: future
        )
        let premature = RelationshipPolicy.resolve(.init(evidence: evidence, candidate: futureCandidate, now: now))
        #expect(premature.relationship == .unresolved)
        #expect(premature.requiresReview)

        let reviewed = try reviewedInput(evidence: evidence, relationship: .sameCommitment, choice: .showTogether)
        let relationship = try #require(reviewed.reviewedRelationship)
        let proposal = try #require(reviewed.reviewedProposal)
        let decision = try #require(reviewed.reviewedDecision)
        let futureRelationship = ReviewedRelationship(
            id: relationship.id,
            memberEvidenceIDs: relationship.memberEvidenceIDs,
            relationship: relationship.relationship,
            evidenceSignature: relationship.evidenceSignature,
            reviewedAt: future,
            invalidatedAt: nil
        )
        let futureDecision = DecisionReceipt(
            id: decision.id,
            proposalID: decision.proposalID,
            exactTargets: decision.exactTargets,
            evidenceSignature: decision.evidenceSignature,
            selectedChoice: decision.selectedChoice,
            scope: decision.scope,
            reviewedAt: future,
            appliedAt: future,
            recovery: decision.recovery,
            result: decision.result
        )
        let futureRoute = RelationshipPolicy.resolve(.init(
            evidence: evidence,
            candidate: reviewed.candidate,
            reviewedRelationship: futureRelationship,
            reviewedProposal: proposal,
            reviewedDecision: futureDecision,
            now: now
        ))
        #expect(futureRoute.relationship == .unresolved)
        #expect(futureRoute.requiresReview)

        let unappliedDecision = DecisionReceipt(
            id: decision.id,
            proposalID: decision.proposalID,
            exactTargets: decision.exactTargets,
            evidenceSignature: decision.evidenceSignature,
            selectedChoice: decision.selectedChoice,
            scope: decision.scope,
            reviewedAt: decision.reviewedAt,
            appliedAt: nil,
            recovery: decision.recovery,
            result: decision.result
        )
        let unappliedRoute = RelationshipPolicy.resolve(.init(
            evidence: evidence,
            candidate: reviewed.candidate,
            reviewedRelationship: relationship,
            reviewedProposal: proposal,
            reviewedDecision: unappliedDecision,
            now: now
        ))
        #expect(unappliedRoute.relationship == .unresolved)
        #expect(unappliedRoute.requiresReview)

        for nonAppliedResult in [DecisionResult.noChange, .recoveryAvailable] {
            let misleadingDecision = DecisionReceipt(
                id: decision.id,
                proposalID: decision.proposalID,
                exactTargets: decision.exactTargets,
                evidenceSignature: decision.evidenceSignature,
                selectedChoice: decision.selectedChoice,
                scope: decision.scope,
                reviewedAt: decision.reviewedAt,
                appliedAt: decision.appliedAt,
                recovery: decision.recovery,
                result: nonAppliedResult
            )
            let route = RelationshipPolicy.resolve(.init(
                evidence: evidence,
                candidate: reviewed.candidate,
                reviewedRelationship: relationship,
                reviewedProposal: proposal,
                reviewedDecision: misleadingDecision,
                now: now
            ))
            #expect(route.relationship == .unresolved)
            #expect(route.requiresReview)
        }
    }

    @Test func frozenCorpusRetainsEveryRelationshipPolicyExitCase() throws {
        let cases = try TrustedDayFixtureLoader.scenarios().flatMap(\.cases)
        let expected: [String: Set<String>] = [
            "TD-FX-06": [RelationshipKind.sameCommitment.rawValue],
            "TD-FX-07": [RelationshipKind.separate.rawValue],
            "TD-FX-08": [RelationshipKind.related.rawValue],
            "TD-FX-09": [RelationshipKind.conflict.rawValue],
            "TD-FX-10": [RelationshipKind.unresolved.rawValue],
            "TD-FX-11": [RelationshipKind.separate.rawValue]
        ]

        for (id, state) in expected {
            let fixture = try #require(cases.first(where: { $0.id == id }))
            #expect(Set(fixture.expected.relationshipStates) == state)
        }
    }

    @Test func relationshipRouteConstructionIsSealedToThePolicyOwner() throws {
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Minder")
        let owner = sourceRoot.appendingPathComponent("CommitmentIntelligence/RelationshipPolicy.swift").standardizedFileURL
        let forbiddenConstruction = try swiftSources(in: sourceRoot)
            .filter { $0.standardizedFileURL != owner }
            .filter { source in
                let contents = try String(contentsOf: source)
                return contents.contains("RelationshipPolicy.RelationshipRoute(")
                    || contents.contains("RelationshipPolicy.RelationshipRoute.init(")
            }

        #expect(forbiddenConstruction.isEmpty)
    }

    private func input(
        evidence: [SourceEvidence],
        confidence: ConfidenceBand,
        signals: [DeterministicSignal],
        exclusions: [HardExclusion] = []
    ) -> RelationshipPolicy.Input {
        .init(
            evidence: evidence,
            candidate: candidate(evidence: evidence, confidence: confidence, signals: signals, exclusions: exclusions),
            now: now
        )
    }

    private func reviewedInput(
        evidence: [SourceEvidence],
        relationship: RelationshipKind,
        choice: ProposalChoice
    ) throws -> RelationshipPolicy.Input {
        let candidate = candidate(evidence: evidence, confidence: .likely, signals: [.matchingTimeWindow])
        let signature = RelationshipPolicy.evidenceSignature(for: evidence)
        let proposal = ReviewProposal(
            id: .init(rawValue: uuid(30)),
            candidateID: candidate.id,
            exactTargets: candidate.exactTargets,
            evidenceSignature: signature,
            deterministicExplanation: .init(templateID: "relationship.test.v1", evidenceIDs: candidate.evidenceIDs),
            generationKind: .deterministic,
            choices: [choice, .deferProposal, .dismiss],
            visibleEffect: visibleEffect(for: relationship),
            scope: .minderPresentationOnly,
            hardExclusions: [],
            assumptions: [],
            uncertainty: .likely,
            state: .accepted,
            createdAt: now,
            expiresAt: now.addingTimeInterval(60)
        )
        let decision = DecisionReceipt(
            id: .init(rawValue: uuid(31)),
            proposalID: proposal.id,
            exactTargets: proposal.exactTargets,
            evidenceSignature: signature,
            selectedChoice: choice,
            scope: proposal.scope,
            reviewedAt: now,
            appliedAt: now,
            recovery: .init(kind: .undo, opaqueRecoveryID: "relationship-test", expiresAt: nil),
            result: .minderOwnedChangeApplied
        )
        try TrustedDayContractValidator.validate(proposal)
        try TrustedDayContractValidator.validate(decision, for: proposal)
        let reviewed = ReviewedRelationship(
            id: uuid(32),
            memberEvidenceIDs: evidence.map(\.id).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString },
            relationship: relationship,
            evidenceSignature: signature,
            reviewedAt: now,
            invalidatedAt: nil
        )
        return .init(evidence: evidence, candidate: candidate, reviewedRelationship: reviewed, reviewedProposal: proposal, reviewedDecision: decision, now: now)
    }

    private func visibleEffect(for relationship: RelationshipKind) -> ProposalVisibleEffect {
        switch relationship {
        case .sameCommitment: .showTogetherInMinder
        case .related: .linkDistinctMinderRows
        case .separate: .retainSeparateMinderRows
        case .conflict: .retainConflictWithLocalPresentation
        case .unresolved: .noChange
        }
    }

    private func exactEvidence() -> [SourceEvidence] {
        [
            sourceEvidence(id: 1, source: "calendar-shared", occurrence: "shared-occurrence", titleFingerprint: "a"),
            sourceEvidence(id: 2, source: "calendar-shared", occurrence: "shared-occurrence", titleFingerprint: "b")
        ]
    }

    private func distinctEvidence() -> [SourceEvidence] {
        [
            sourceEvidence(id: 3, source: "calendar-a", occurrence: "first-occurrence", titleFingerprint: "a"),
            sourceEvidence(id: 4, source: "calendar-b", occurrence: "second-occurrence", titleFingerprint: "b")
        ]
    }

    private func candidate(
        evidence: [SourceEvidence],
        confidence: ConfidenceBand,
        signals: [DeterministicSignal],
        exclusions: [HardExclusion] = [],
        createdAt: Date? = nil
    ) -> IntelligenceCandidate {
        let createdAt = createdAt ?? now
        return .init(
            id: .init(rawValue: uuid(20)),
            kind: .relationship,
            proposedRelationship: .sameCommitment,
            evidenceIDs: evidence.map(\.id).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString },
            exactTargets: evidence.map(exactTarget(for:)),
            deterministicSignals: signals,
            hardExclusions: exclusions,
            confidenceBand: confidence,
            createdAt: createdAt,
            expiresAt: createdAt.addingTimeInterval(60)
        )
    }

    private func exactTarget(for evidence: SourceEvidence) -> ExactTargetIdentity {
        .init(kind: evidence.recordKind, opaqueID: evidence.occurrenceIdentity?.rawValue ?? evidence.exactSourceIdentity.rawValue)
    }

    private func sourceEvidence(
        id: Int,
        source: String,
        occurrence: String,
        titleFingerprint: String,
        sourceVersion: String = "v1"
    ) -> SourceEvidence {
        .init(
            id: .init(rawValue: uuid(id)),
            configuredSourceScopeID: .init(rawValue: "scope-\(source)"),
            exactSourceIdentity: .init(rawValue: source),
            occurrenceIdentity: .init(rawValue: occurrence),
            recordKind: .calendarEvent,
            fieldEvidence: [
                .init(
                    meaning: .title,
                    kind: .sourceField,
                    opaqueFieldReference: "title",
                    valueFingerprint: titleFingerprint,
                    value: .text("redacted"),
                    visibility: .sourceInspectionOnly,
                    observedAt: now,
                    sourceVersion: sourceVersion
                )
            ],
            observedAt: now,
            sourceVersion: sourceVersion
        )
    }

    private func swiftSources(in root: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    private func uuid(_ value: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", value))!
    }
}
