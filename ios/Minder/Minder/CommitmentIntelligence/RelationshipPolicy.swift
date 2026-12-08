import Foundation

/// The sole deterministic router for relationship presentation. It accepts
/// bounded contract evidence and never changes a source record.
enum RelationshipPolicy {
    enum Presentation: String, Equatable, Sendable {
        case together
        case linkedDistinctRows
        case separateRows
        case conflictReview
        case needsReview
    }

    /// A route can only be made in this file. Future projection code must take
    /// this value rather than reinterpreting titles, times, or model output.
    struct RelationshipRoute: Equatable, Sendable {
        let relationship: RelationshipKind
        let presentation: Presentation
        let confidence: ConfidenceBand
        let evidenceSignature: String
        let requiresReview: Bool

        fileprivate init(
            relationship: RelationshipKind,
            presentation: Presentation,
            confidence: ConfidenceBand,
            evidenceSignature: String,
            requiresReview: Bool
        ) {
            self.relationship = relationship
            self.presentation = presentation
            self.confidence = confidence
            self.evidenceSignature = evidenceSignature
            self.requiresReview = requiresReview
        }
    }

    struct Input: Sendable {
        let evidence: [SourceEvidence]
        let candidate: IntelligenceCandidate
        let reviewedRelationship: ReviewedRelationship?
        let reviewedProposal: ReviewProposal?
        let reviewedDecision: DecisionReceipt?
        let now: Date

        init(
            evidence: [SourceEvidence],
            candidate: IntelligenceCandidate,
            reviewedRelationship: ReviewedRelationship? = nil,
            reviewedProposal: ReviewProposal? = nil,
            reviewedDecision: DecisionReceipt? = nil,
            now: Date
        ) {
            self.evidence = evidence
            self.candidate = candidate
            self.reviewedRelationship = reviewedRelationship
            self.reviewedProposal = reviewedProposal
            self.reviewedDecision = reviewedDecision
            self.now = now
        }
    }

    static func resolve(_ input: Input) -> RelationshipRoute {
        let signature = evidenceSignature(for: input.evidence)

        guard hasSupportedShape(input) else {
            return unresolved(signature, confidence: .rejected)
        }

        if hasInvalidatingEvidence(input, signature: signature) {
            return unresolved(signature, confidence: .rejected)
        }

        if input.candidate.hardExclusions.contains(.conflictingField) {
            return route(.conflict, .conflictReview, .conflicting, signature, review: true)
        }

        if let reviewed = currentReviewedRoute(input, signature: signature) {
            return reviewed
        }

        if input.candidate.hardExclusions.contains(.userKeptSeparate) {
            // A keep-separate instruction without its bound review receipt is
            // not trusted as a durable decision. It must be reviewed again.
            return unresolved(signature, confidence: .rejected)
        }

        switch input.candidate.confidenceBand {
        case .exact:
            guard hasExactSharedIdentity(input.evidence, candidate: input.candidate) else {
                return unresolved(signature, confidence: .rejected)
            }
            return route(.sameCommitment, .together, .exact, signature, review: false)

        case .likely, .ambiguous:
            return route(.unresolved, .needsReview, input.candidate.confidenceBand, signature, review: true)

        case .conflicting:
            return route(.conflict, .conflictReview, .conflicting, signature, review: true)

        case .rejected:
            return route(.separate, .separateRows, .rejected, signature, review: false)
        }
    }

    /// Stable and content-minimized. Titles and raw source values deliberately
    /// do not participate, so changing a title cannot create a relationship.
    static func evidenceSignature(for evidence: [SourceEvidence]) -> String {
        evidence
            .map { item in
                let fields = item.fieldEvidence
                    .map { field in
                        [
                            field.meaning.rawValue,
                            field.kind.rawValue,
                            field.opaqueFieldReference,
                            field.valueFingerprint,
                            field.sourceVersion,
                            field.visibility.rawValue
                        ].joined(separator: ":")
                    }
                    .sorted()
                    .joined(separator: ",")
                return [
                    item.id.rawValue.uuidString.lowercased(),
                    item.configuredSourceScopeID.rawValue,
                    item.exactSourceIdentity.rawValue,
                    item.occurrenceIdentity?.rawValue ?? "-",
                    item.recordKind.rawValue,
                    item.sourceVersion,
                    fields
                ].joined(separator: "|")
            }
            .sorted()
            .joined(separator: "\n")
    }

    private static func currentReviewedRoute(_ input: Input, signature: String) -> RelationshipRoute? {
        guard let relationship = input.reviewedRelationship,
              let proposal = input.reviewedProposal,
              let decision = input.reviewedDecision,
              relationship.invalidatedAt == nil,
              let relationshipReviewedAt = relationship.reviewedAt,
              let appliedAt = decision.appliedAt,
              relationship.contractVersion == .current,
              relationship.evidenceSignature == signature,
              relationship.memberEvidenceIDs == orderedEvidenceIDs(input.evidence),
              proposal.state == .accepted,
              input.candidate.createdAt <= proposal.createdAt,
              proposal.createdAt <= decision.reviewedAt,
              decision.reviewedAt <= relationshipReviewedAt,
              relationshipReviewedAt <= appliedAt,
              appliedAt <= input.now,
              proposal.expiresAt.map({ $0 > input.now }) ?? true,
              proposal.exactTargets == input.candidate.exactTargets,
              proposal.evidenceSignature == signature,
              proposal.scope == .minderPresentationOnly,
              decision.exactTargets == input.candidate.exactTargets,
              decision.evidenceSignature == signature,
              decision.scope == .minderPresentationOnly,
              decision.result == .minderOwnedChangeApplied,
              targetsBindExactly(input.candidate.exactTargets, to: input.evidence) else {
            return nil
        }

        do {
            try TrustedDayContractValidator.validate(proposal)
            try TrustedDayContractValidator.validate(decision, for: proposal)
        } catch {
            return nil
        }

        switch (relationship.relationship, decision.selectedChoice) {
        case (.sameCommitment, .showTogether):
            return route(.sameCommitment, .together, .exact, signature, review: false)
        case (.related, .linkRelated):
            return route(.related, .linkedDistinctRows, .exact, signature, review: false)
        case (.separate, .keepSeparate):
            return route(.separate, .separateRows, .rejected, signature, review: false)
        case (.conflict, .chooseMinderPresentation), (.conflict, .reviewSource):
            return route(.conflict, .conflictReview, .conflicting, signature, review: true)
        case (.unresolved, _):
            return unresolved(signature, confidence: .ambiguous)
        default:
            return nil
        }
    }

    private static func hasSupportedShape(_ input: Input) -> Bool {
        guard input.candidate.kind == .relationship,
              input.candidate.contractVersion == .current,
              input.evidence.count >= 2,
              input.evidence.map(\.id).count == Set(input.evidence.map(\.id)).count,
              input.candidate.evidenceIDs == orderedEvidenceIDs(input.evidence),
              input.candidate.exactTargets.count == input.evidence.count else {
            return false
        }
        return true
    }

    private static func hasInvalidatingEvidence(_ input: Input, signature: String) -> Bool {
        guard input.candidate.createdAt <= input.now else { return true }
        let exclusions = Set(input.candidate.hardExclusions)
        let blocking: Set<HardExclusion> = [
            .sourceUnavailable,
            .permissionDenied,
            .exactTargetMissing,
            .changedEvidence,
            .privacyBoundary,
            .sourceWriteRequired,
            .expiredEvidence
        ]
        guard exclusions.isDisjoint(with: blocking) else { return true }
        guard input.candidate.expiresAt.map({ $0 > input.now }) ?? true else { return true }
        if let reviewed = input.reviewedRelationship,
           reviewed.evidenceSignature != signature {
            return true
        }
        return false
    }

    private static func hasExactSharedIdentity(_ evidence: [SourceEvidence], candidate: IntelligenceCandidate) -> Bool {
        guard candidate.deterministicSignals.contains(.exactOccurrenceIdentity) else { return false }
        let records = evidence.compactMap { item -> String? in
            guard let occurrence = item.occurrenceIdentity else { return nil }
            return "\(item.exactSourceIdentity.rawValue)|\(occurrence.rawValue)"
        }
        return records.count == evidence.count && Set(records).count == 1
    }

    private static func targetsBindExactly(_ targets: [ExactTargetIdentity], to evidence: [SourceEvidence]) -> Bool {
        let expected = Set(evidence.map { item in
            ExactTargetIdentity(
                kind: item.recordKind,
                opaqueID: item.occurrenceIdentity?.rawValue ?? item.exactSourceIdentity.rawValue
            )
        })
        return Set(targets) == expected
    }

    private static func orderedEvidenceIDs(_ evidence: [SourceEvidence]) -> [SourceEvidenceID] {
        evidence.map(\.id).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }
    }

    private static func unresolved(_ signature: String, confidence: ConfidenceBand) -> RelationshipRoute {
        route(.unresolved, .needsReview, confidence, signature, review: true)
    }

    private static func route(
        _ relationship: RelationshipKind,
        _ presentation: Presentation,
        _ confidence: ConfidenceBand,
        _ signature: String,
        review: Bool
    ) -> RelationshipRoute {
        .init(
            relationship: relationship,
            presentation: presentation,
            confidence: confidence,
            evidenceSignature: signature,
            requiresReview: review
        )
    }
}
