import Foundation
import Testing
@testable import Minder

/// A lane-local, synthetic authority corpus. It is intentionally independent of
/// the product fixture expected values: it constructs real contract inputs,
/// derives their signatures, and freezes only the resulting policy route.
struct TrustedDayRelationshipEvaluationTests {
    @Test func everyTrustedDayRelationshipCaseHasSyntheticAuthority() throws {
        let authority = try RelationshipEvaluationAuthority.load()
        let fixtures = try TrustedDayFixtureLoader.scenarios().flatMap(\.cases)
        let relationshipFixtureIDs = Set(fixtures.filter {
            !$0.expected.relationshipStates.isEmpty || $0.id == "TD-FX-04" || $0.id == "TD-FX-05"
        }.map(\.id))
        #expect(Set(authority.cases.map(\.caseID)) == relationshipFixtureIDs)
        #expect(authority.cases.allSatisfy { !$0.relationshipID.isEmpty })
        #expect(authority.cases.filter { $0.evaluation == .nonEvaluatedUnavailable }.map(\.caseID) == ["TD-FX-04", "TD-FX-05"])
        let fx01 = authority.cases.filter { $0.caseID == "TD-FX-01" }
        #expect(Set(fx01.map(\.relationshipID)) == [
            "relation-mirror", "relation-related-task", "relation-coincidental",
            "relation-material-conflict", "relation-changed"
        ])
        try RelationshipEvaluationAuthorityValidator.validateCorpus(authority, fixtures: fixtures)
    }

    @Test func syntheticRelationshipAuthorityMapsThroughTheRealPolicyAndReplaysExactly() throws {
        for authority in try RelationshipEvaluationAuthority.load().cases {
            guard authority.evaluation == .evaluate else {
                // Unavailable sources are an explicit non-evaluation. They are
                // never turned into fake relationship evidence.
                #expect(authority.evidence == nil)
                #expect(authority.unavailableReason?.isEmpty == false)
                #expect(authority.expected.signatureClass == "none")
                continue
            }

            let input = try RelationshipEvaluationMapper.input(for: authority)
            let first = RelationshipEvaluationMapper.normalize(RelationshipPolicy.resolve(input))
            let replay = RelationshipEvaluationMapper.normalize(RelationshipPolicy.resolve(input))
            #expect(first == replay, "\(authority.caseID) must replay the real normalized route")
            #expect(first == authority.expected, "\(authority.caseID) frozen relationship result changed")
        }
    }

    @Test func authorityValidatorFailsClosedForKnownBindingFailures() throws {
        let valid = try #require(try RelationshipEvaluationAuthority.load().cases.first(where: { $0.caseID == "TD-FX-08" }))
        #expect(throws: Error.self) {
            try RelationshipEvaluationAuthorityValidator.validate(valid.replacing(evidence: []))
        }
        let duplicate = try #require(valid.evidence).map { item in item }
        #expect(throws: Error.self) {
            try RelationshipEvaluationAuthorityValidator.validate(valid.replacing(evidence: [duplicate[0], duplicate[0], duplicate[2]]))
        }
        var mismatched = valid
        mismatched.candidate?.evidenceIDs.removeLast()
        #expect(throws: Error.self) { try RelationshipEvaluationAuthorityValidator.validate(mismatched) }
        var incomplete = valid
        incomplete.review?.decisionID = nil
        #expect(throws: Error.self) { try RelationshipEvaluationAuthorityValidator.validate(incomplete) }
        var missingRelationship = valid
        missingRelationship.review?.reviewedRelationshipID = nil
        #expect(throws: Error.self) { try RelationshipEvaluationAuthorityValidator.validate(missingRelationship) }
    }

    @Test func corpusValidatorFailsClosedForRelationshipCoverageMutations() throws {
        let fixtures = try TrustedDayFixtureLoader.scenarios().flatMap(\.cases)
        let valid = try RelationshipEvaluationAuthority.load()

        var duplicatePair = valid
        duplicatePair.cases.append(try #require(valid.cases.first))
        #expect(throws: Error.self) { try RelationshipEvaluationAuthorityValidator.validateCorpus(duplicatePair, fixtures: fixtures) }

        var duplicateRawID = valid
        duplicateRawID.cases[1].candidate?.id = try #require(valid.cases[0].candidate?.id)
        #expect(throws: Error.self) { try RelationshipEvaluationAuthorityValidator.validateCorpus(duplicateRawID, fixtures: fixtures) }

        var wrongMultiset = valid
        wrongMultiset.cases[0].expected.relationship = "conflict"
        #expect(throws: Error.self) { try RelationshipEvaluationAuthorityValidator.validateCorpus(wrongMultiset, fixtures: fixtures) }

        var evaluatedUnavailable = valid
        let unavailableIndex = try #require(evaluatedUnavailable.cases.firstIndex { $0.caseID == "TD-FX-04" })
        evaluatedUnavailable.cases[unavailableIndex].evaluation = .evaluate
        #expect(throws: Error.self) { try RelationshipEvaluationAuthorityValidator.validateCorpus(evaluatedUnavailable, fixtures: fixtures) }
    }

    @Test func reviewedProposalFieldsMapOnlyFromRawAuthority() throws {
        let authority = try #require(try RelationshipEvaluationAuthority.load().cases.first {
            $0.caseID == "TD-FX-08" && $0.relationshipID == "relation-related-task"
        })
        let proposal = try #require(RelationshipEvaluationMapper.input(for: authority).reviewedProposal)
        #expect(proposal.hardExclusions == [.privacyBoundary])
        #expect(proposal.assumptions == ["synthetic linked task remains a review-only presentation"])
    }
}

struct TrustedDayRelationshipEvaluationReceipt: Codable, Equatable {
    let caseID: String
    let relationshipID: String
    let evaluation: String
    let relationship: String?
    let presentation: String?
    let confidence: String?
    let requiresReview: Bool?
    let signatureClass: String?
    let unavailableReason: String?
}

enum TrustedDayRelationshipEvaluationBridge {
    static func receipts() throws -> [TrustedDayRelationshipEvaluationReceipt] {
        let authority = try RelationshipEvaluationAuthority.load()
        return try authority.cases.map { item in
            switch item.evaluation {
            case .nonEvaluatedUnavailable:
                return .init(caseID: item.caseID, relationshipID: item.relationshipID,
                             evaluation: "nonEvaluatedUnavailable", relationship: nil,
                             presentation: nil, confidence: nil, requiresReview: nil,
                             signatureClass: nil, unavailableReason: item.unavailableReason)
            case .evaluate:
                let outcome = RelationshipEvaluationMapper.normalize(
                    RelationshipPolicy.resolve(try RelationshipEvaluationMapper.input(for: item))
                )
                return .init(caseID: item.caseID, relationshipID: item.relationshipID,
                             evaluation: "evaluated", relationship: outcome.relationship,
                             presentation: outcome.presentation, confidence: outcome.confidence,
                             requiresReview: outcome.requiresReview, signatureClass: outcome.signatureClass,
                             unavailableReason: nil)
            }
        }.sorted { ($0.caseID, $0.relationshipID) < ($1.caseID, $1.relationshipID) }
    }
}

private struct RelationshipEvaluationAuthority: Decodable {
    let schemaVersion: String
    let syntheticData: Bool
    var cases: [Case]

    struct Case: Decodable {
        let caseID: String
        var relationshipID: String
        var evaluation: Evaluation
        let evaluatedAt: String
        let unavailableReason: String?
        var evidence: [Evidence]?
        var candidate: Candidate?
        var review: Review?
        var expected: Expected

        func replacing(evidence: [Evidence]) -> Self {
            var copy = self
            copy.evidence = evidence
            return copy
        }
    }

    enum Evaluation: String, Decodable { case evaluate, nonEvaluatedUnavailable }

    struct Evidence: Decodable {
        let id: String
        let scope: String
        let source: String
        let occurrence: String
        let kind: String
        let observedAt: String
        let sourceVersion: String
        let fields: [Field]
    }

    struct Field: Decodable {
        let meaning: String
        let kind: String
        let reference: String
        let fingerprint: String
        let value: String
        let visibility: String
        let observedAt: String
        let sourceVersion: String
    }

    struct Candidate: Decodable {
        var id: String
        let kind: String
        let proposedRelationship: String
        var evidenceIDs: [String]
        let exactTargets: [Target]
        let signals: [String]
        let hardExclusions: [String]
        let confidence: String
        let createdAt: String
        let expiresAt: String?
    }

    struct Target: Decodable { let kind: String; let opaqueID: String }

    struct Review: Decodable {
        let relationship: String
        let proposalID: String
        var decisionID: String?
        var reviewedRelationshipID: String?
        let choice: String
        let choices: [String]
        let effect: String
        let state: String
        let scope: String
        let deterministicExplanation: DeterministicExplanation
        let hardExclusions: [String]
        let assumptions: [String]
        let reviewedAt: String
        let appliedAt: String
        let recovery: String
        let recoveryID: String
        let result: String
    }

    struct DeterministicExplanation: Decodable {
        let templateID: String
        let evidenceIDs: [String]
    }

    struct Expected: Codable, Equatable {
        var relationship: String
        let presentation: String
        let confidence: String
        let requiresReview: Bool
        let signatureClass: String
    }

    static func load() throws -> Self {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/TrustedDay", isDirectory: true)
        let value = try JSONDecoder().decode(Self.self, from: Data(contentsOf: directory.appendingPathComponent("evaluation-relationship-authority-v1.json")))
        guard value.schemaVersion == "trusted-day-relationship-evaluation-authority-v1", value.syntheticData else {
            throw RelationshipAuthorityError.invalid("synthetic version marker")
        }
        try value.cases.forEach(RelationshipEvaluationAuthorityValidator.validate)
        try RelationshipEvaluationAuthorityValidator.validateCorpus(value, fixtures: TrustedDayFixtureLoader.scenarios().flatMap(\.cases))
        return value
    }
}

private enum RelationshipAuthorityError: Error, CustomStringConvertible {
    case invalid(String)
    var description: String { if case let .invalid(message) = self { message } else { "invalid authority" } }
}

private enum RelationshipEvaluationAuthorityValidator {
    static func validateCorpus(_ corpus: RelationshipEvaluationAuthority, fixtures: [TrustedDayFixtureScenario.Case]) throws {
        let keys = corpus.cases.map { "\($0.caseID)|\($0.relationshipID)" }
        guard Set(keys).count == keys.count else { throw RelationshipAuthorityError.invalid("duplicate case relationship authority") }
        let rawIDs = corpus.cases.flatMap { item -> [String] in
            var values = item.evidence?.map(\.id) ?? []
            if let candidate = item.candidate { values.append(candidate.id) }
            if let review = item.review {
                values += [review.proposalID, review.decisionID ?? "", review.reviewedRelationshipID ?? ""]
            }
            return values
        }.filter { !$0.isEmpty }
        guard Set(rawIDs).count == rawIDs.count else { throw RelationshipAuthorityError.invalid("duplicate raw authority id") }
        let relationshipFixtures = fixtures.filter {
            !$0.expected.relationshipStates.isEmpty || $0.id == "TD-FX-04" || $0.id == "TD-FX-05"
        }
        let fixtureIDs = Set(relationshipFixtures.map(\.id))
        guard Set(corpus.cases.map(\.caseID)) == fixtureIDs else { throw RelationshipAuthorityError.invalid("fixture case coverage") }
        for fixture in relationshipFixtures {
            let entries = corpus.cases.filter { $0.caseID == fixture.id }
            let actual = entries.filter { $0.evaluation == .evaluate }.map { $0.expected.relationship }.sorted()
            guard actual == fixture.expected.relationshipStates.sorted() else {
                throw RelationshipAuthorityError.invalid("fixture relationship-state multiplicity \(fixture.id)")
            }
            if fixture.id == "TD-FX-01", entries.count != 5 {
                throw RelationshipAuthorityError.invalid("TD-FX-01 requires every top-level relationship")
            }
            if fixture.id == "TD-FX-04" || fixture.id == "TD-FX-05" {
                guard entries.count == 1, entries.first?.evaluation == .nonEvaluatedUnavailable else {
                    throw RelationshipAuthorityError.invalid("unavailable fixture must remain non-evaluated")
                }
            }
        }
    }

    static func validate(_ authority: RelationshipEvaluationAuthority.Case) throws {
        guard authority.caseID.hasPrefix("TD-FX-"), !authority.relationshipID.isEmpty,
              try date(authority.evaluatedAt) > .distantPast else { throw RelationshipAuthorityError.invalid("case identity") }
        switch authority.evaluation {
        case .nonEvaluatedUnavailable:
            guard authority.evidence == nil, authority.candidate == nil, authority.review == nil,
                  authority.unavailableReason?.isEmpty == false, authority.expected.signatureClass == "none" else {
                throw RelationshipAuthorityError.invalid("unavailable cases must be non-evaluated")
            }
        case .evaluate:
            guard let evidence = authority.evidence, let candidate = authority.candidate, evidence.count >= 2,
                  Set(evidence.map(\.id)).count == evidence.count,
                  Set(candidate.evidenceIDs).count == candidate.evidenceIDs.count,
                  Set(candidate.evidenceIDs) == Set(evidence.map(\.id)),
                  candidate.exactTargets.count == evidence.count,
                  Set(candidate.exactTargets.map { "\($0.kind)|\($0.opaqueID)" }) ==
                    Set(evidence.map { "\($0.kind)|\($0.occurrence)" }),
                  authority.expected.signatureClass == "derived" else {
                throw RelationshipAuthorityError.invalid("evidence/target binding")
            }
            for item in evidence {
                guard UUID(uuidString: item.id) != nil, !item.scope.isEmpty, !item.source.isEmpty, !item.occurrence.isEmpty,
                      !item.fields.isEmpty, item.fields.allSatisfy({ !$0.reference.isEmpty && !$0.fingerprint.isEmpty }) else {
                    throw RelationshipAuthorityError.invalid("lossless source evidence")
                }
            }
            if let review = authority.review {
                guard UUID(uuidString: review.proposalID) != nil, UUID(uuidString: review.decisionID ?? "") != nil,
                      UUID(uuidString: review.reviewedRelationshipID ?? "") != nil,
                      review.state == "accepted", review.scope == "minderPresentationOnly",
                      !review.recoveryID.isEmpty,
                      !review.deterministicExplanation.templateID.isEmpty,
                      Set(review.deterministicExplanation.evidenceIDs) == Set(candidate.evidenceIDs),
                      review.deterministicExplanation.evidenceIDs.count == candidate.evidenceIDs.count,
                      try review.hardExclusions.allSatisfy { _ = try enumValue($0, HardExclusion.self); return true },
                      Set(review.hardExclusions).count == review.hardExclusions.count,
                      !review.choices.isEmpty,
                      Set(review.choices).count == review.choices.count,
                      review.choices.contains(review.choice),
                      try review.choices.allSatisfy { _ = try enumValue($0, ProposalChoice.self); return true },
                      try enumValue(review.choice, ProposalChoice.self) != .cancel,
                      try date(candidate.createdAt) <= date(review.reviewedAt),
                      try date(review.reviewedAt) <= date(review.appliedAt),
                      try date(review.appliedAt) <= date(authority.evaluatedAt),
                      review.result == "minderOwnedChangeApplied" else {
                    throw RelationshipAuthorityError.invalid("reviewed authority chronology")
                }
            }
        }
    }

    private static func date(_ raw: String) throws -> Date {
        guard let value = ISO8601DateFormatter().date(from: raw) else { throw RelationshipAuthorityError.invalid("date") }
        return value
    }

    private static func enumValue<T: RawRepresentable>(_ raw: String, _ type: T.Type) throws -> T where T.RawValue == String {
        guard let value = T(rawValue: raw) else { throw RelationshipAuthorityError.invalid("enum \(raw)") }
        return value
    }
}

private enum RelationshipEvaluationMapper {
    static func input(for authority: RelationshipEvaluationAuthority.Case) throws -> RelationshipPolicy.Input {
        try RelationshipEvaluationAuthorityValidator.validate(authority)
        let evidence = try #require(authority.evidence).map(sourceEvidence)
        let raw = try #require(authority.candidate)
        let candidate = IntelligenceCandidate(
            id: .init(rawValue: try uuid(raw.id)), kind: try enumValue(raw.kind, IntelligenceCandidateKind.self),
            proposedRelationship: try enumValue(raw.proposedRelationship, RelationshipKind.self),
            evidenceIDs: try raw.evidenceIDs.map { .init(rawValue: try uuid($0)) }.sorted { $0.rawValue.uuidString < $1.rawValue.uuidString },
            exactTargets: try raw.exactTargets.map { .init(kind: try enumValue($0.kind, SourceRecordKind.self), opaqueID: $0.opaqueID) },
            deterministicSignals: try raw.signals.map { try enumValue($0, DeterministicSignal.self) },
            hardExclusions: try raw.hardExclusions.map { try enumValue($0, HardExclusion.self) },
            confidenceBand: try enumValue(raw.confidence, ConfidenceBand.self), createdAt: try date(raw.createdAt), expiresAt: try raw.expiresAt.map(date)
        )
        let signature = RelationshipPolicy.evidenceSignature(for: evidence)
        guard !signature.isEmpty else { throw RelationshipAuthorityError.invalid("derived signature") }
        let evaluatedAt = try date(authority.evaluatedAt)
        guard let review = authority.review else { return .init(evidence: evidence, candidate: candidate, now: evaluatedAt) }
        let proposal = ReviewProposal(
            id: .init(rawValue: try uuid(review.proposalID)), candidateID: candidate.id, exactTargets: candidate.exactTargets,
            evidenceSignature: signature,
            deterministicExplanation: .init(templateID: review.deterministicExplanation.templateID,
                                              evidenceIDs: try review.deterministicExplanation.evidenceIDs.map { .init(rawValue: try uuid($0)) }),
            generationKind: .deterministic, choices: try review.choices.map { try enumValue($0, ProposalChoice.self) },
            visibleEffect: try enumValue(review.effect, ProposalVisibleEffect.self), scope: try enumValue(review.scope, ProposalScope.self),
            hardExclusions: try review.hardExclusions.map { try enumValue($0, HardExclusion.self) },
            assumptions: review.assumptions, uncertainty: candidate.confidenceBand, state: try enumValue(review.state, ProposalState.self),
            createdAt: candidate.createdAt, expiresAt: candidate.expiresAt
        )
        let decision = DecisionReceipt(
            id: .init(rawValue: try uuid(try #require(review.decisionID))), proposalID: proposal.id, exactTargets: candidate.exactTargets,
            evidenceSignature: signature, selectedChoice: try enumValue(review.choice, ProposalChoice.self), scope: proposal.scope,
            reviewedAt: try date(review.reviewedAt), appliedAt: try date(review.appliedAt),
            recovery: .init(kind: try enumValue(review.recovery, RecoveryKind.self), opaqueRecoveryID: review.recoveryID, expiresAt: nil),
            result: try enumValue(review.result, DecisionResult.self)
        )
        try TrustedDayContractValidator.validate(proposal)
        try TrustedDayContractValidator.validate(decision, for: proposal)
        let reviewed = ReviewedRelationship(id: try uuid(try #require(review.reviewedRelationshipID)), memberEvidenceIDs: candidate.evidenceIDs,
                                            relationship: try enumValue(review.relationship, RelationshipKind.self), evidenceSignature: signature,
                                            reviewedAt: decision.reviewedAt, invalidatedAt: nil)
        return .init(evidence: evidence, candidate: candidate, reviewedRelationship: reviewed, reviewedProposal: proposal, reviewedDecision: decision, now: evaluatedAt)
    }

    static func normalize(_ route: RelationshipPolicy.RelationshipRoute) -> RelationshipEvaluationAuthority.Expected {
        .init(relationship: route.relationship.rawValue, presentation: route.presentation.rawValue, confidence: route.confidence.rawValue,
              requiresReview: route.requiresReview, signatureClass: route.evidenceSignature.isEmpty ? "none" : "derived")
    }

    private static func sourceEvidence(_ raw: RelationshipEvaluationAuthority.Evidence) throws -> SourceEvidence {
        .init(id: .init(rawValue: try uuid(raw.id)), configuredSourceScopeID: .init(rawValue: raw.scope),
              exactSourceIdentity: .init(rawValue: raw.source), occurrenceIdentity: .init(rawValue: raw.occurrence),
              recordKind: try enumValue(raw.kind, SourceRecordKind.self),
              fieldEvidence: try raw.fields.map { field in
                  .init(meaning: try enumValue(field.meaning, SourceFieldMeaning.self), kind: try enumValue(field.kind, FieldEvidenceKind.self),
                        opaqueFieldReference: field.reference, valueFingerprint: field.fingerprint, value: .text(field.value),
                        visibility: try enumValue(field.visibility, FieldVisibility.self), observedAt: try date(field.observedAt), sourceVersion: field.sourceVersion)
              }, observedAt: try date(raw.observedAt), sourceVersion: raw.sourceVersion)
    }

    private static func uuid(_ raw: String) throws -> UUID { guard let value = UUID(uuidString: raw) else { throw RelationshipAuthorityError.invalid("uuid") }; return value }
    private static func date(_ raw: String) throws -> Date { guard let value = ISO8601DateFormatter().date(from: raw) else { throw RelationshipAuthorityError.invalid("date") }; return value }
    private static func enumValue<T: RawRepresentable>(_ raw: String, _ type: T.Type) throws -> T where T.RawValue == String {
        guard let value = T(rawValue: raw) else { throw RelationshipAuthorityError.invalid("enum \(raw)") }; return value
    }
}
