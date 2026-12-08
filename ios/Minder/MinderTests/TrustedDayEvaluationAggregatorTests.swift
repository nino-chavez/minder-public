import Foundation
import Testing

@testable import Minder

@MainActor
struct TrustedDayEvaluationAggregatorTests {
    @Test func manifestCasesHaveExactActualComponentCoverageAndFrozenAggregate() async throws {
        let actual = try await TrustedDayEvaluationAggregator.actual()
        let expected = try TrustedDayEvaluationAggregator.expected()
        #expect(actual == expected)
        let replay = try await TrustedDayEvaluationAggregator.actual()
        #expect(actual == replay)
    }

    @Test func aggregatorFailsClosedForMissingDuplicateUnknownAndMisboundComponents() async throws {
        let components = try await TrustedDayEvaluationAggregator.components()
        #expect(throws: TrustedDayEvaluationAggregationError.self) {
            try TrustedDayEvaluationAggregator.combine(components: components.removingSource(caseID: "TD-FX-01"))
        }
        #expect(throws: TrustedDayEvaluationAggregationError.self) {
            try TrustedDayEvaluationAggregator.combine(components: components.duplicatingRelationship(caseID: "TD-FX-01"))
        }
        #expect(throws: TrustedDayEvaluationAggregationError.self) {
            try TrustedDayEvaluationAggregator.combine(components: components.withUnexpectedRelationship())
        }
        #expect(throws: TrustedDayEvaluationAggregationError.self) {
            try TrustedDayEvaluationAggregator.combine(components: components.withUnknownTravel())
        }
        #expect(throws: TrustedDayEvaluationAggregationError.self) {
            try TrustedDayEvaluationAggregator.combine(components: components.withMisboundGap())
        }
        #expect(throws: TrustedDayEvaluationAggregationError.self) {
            try TrustedDayEvaluationAggregator.combine(components: components.withUnknownGap())
        }
        #expect(throws: TrustedDayEvaluationAggregationError.self) {
            try TrustedDayEvaluationAggregator.combine(components: components.withDuplicateGap())
        }
    }
}

private enum TrustedDayEvaluationAggregationError: Error {
    case invalidExpected
    case missingSource(String)
    case duplicateSource(String)
    case unknownComponent(String)
    case duplicateRelationship(String)
    case incompleteRelationships(String)
    case unexpectedTravel(String)
    case missingTravel(String)
    case unexpectedFeatureOff(String)
    case invalidGap(String)
}

private struct TrustedDayEvaluationAggregate: Codable, Equatable {
    let schemaVersion: String
    let syntheticData: Bool
    let cases: [Case]

    struct Case: Codable, Equatable {
        let caseID: String
        let sourceView: TrustedDaySourceViewEvaluationReceipt
        let relationships: [TrustedDayRelationshipEvaluationReceipt]
        let travel: TrustedDayTravelEvaluationResult?
    }
}

@MainActor
private enum TrustedDayEvaluationAggregator {
    struct Components {
        var source: [TrustedDaySourceViewEvaluationReceipt]
        var relationships: [TrustedDayRelationshipEvaluationReceipt]
        var travel: [TrustedDayTravelEvaluationResult]

        func removingSource(caseID: String) -> Self { .init(source: source.filter { $0.caseID != caseID }, relationships: relationships, travel: travel) }
        func duplicatingRelationship(caseID: String) -> Self { .init(source: source, relationships: relationships + [relationships.first { $0.caseID == caseID }!], travel: travel) }
        func withUnknownTravel() -> Self { .init(source: source, relationships: relationships, travel: travel + [.init(id: "TD-FX-99", classification: "ordinary", milestone: nil, airportReadyMinute: nil, routeArrivalMinute: 1, leaveMinute: 1, operationalEvidenceIDs: [])]) }
        func withUnexpectedRelationship() -> Self { .init(source: source, relationships: relationships + [.init(caseID: "TD-FX-13", relationshipID: "unexpected", evaluation: "evaluated", relationship: "separate", presentation: "separateRows", confidence: "rejected", requiresReview: false, signatureClass: "derived", unavailableReason: nil)], travel: travel) }
        func withMisboundGap() -> Self {
            var copy = source
            let index = copy.firstIndex { $0.caseID == "TD-FX-01" }!
            let item = copy[index]
            copy[index] = .init(caseID: item.caseID, sourceEvaluation: item.sourceEvaluation, completeness: item.completeness, coverage: item.coverage, affected: item.affected, excluded: item.excluded, recordIDs: item.recordIDs, sourceStates: item.sourceStates, disclosureCount: item.disclosureCount, productionGaps: ["productionGap:crossViewDisclosures"], featureOffAuthority: item.featureOffAuthority)
            return .init(source: copy, relationships: relationships, travel: travel)
        }
        func withUnknownGap() -> Self {
            var copy = source
            let index = copy.firstIndex { $0.caseID == "TD-FX-01" }!
            let item = copy[index]
            copy[index] = .init(caseID: item.caseID, sourceEvaluation: item.sourceEvaluation, completeness: item.completeness, coverage: item.coverage, affected: item.affected, excluded: item.excluded, recordIDs: item.recordIDs, sourceStates: item.sourceStates, disclosureCount: item.disclosureCount, productionGaps: ["productionGap:invented"], featureOffAuthority: item.featureOffAuthority)
            return .init(source: copy, relationships: relationships, travel: travel)
        }
        func withDuplicateGap() -> Self {
            var copy = source
            let index = copy.firstIndex { $0.caseID == "TD-FX-01" }!
            let item = copy[index]
            copy[index] = .init(caseID: item.caseID, sourceEvaluation: item.sourceEvaluation, completeness: item.completeness, coverage: item.coverage, affected: item.affected, excluded: item.excluded, recordIDs: item.recordIDs, sourceStates: item.sourceStates, disclosureCount: item.disclosureCount, productionGaps: ["productionGap:selectedIntakeRepresentation", "productionGap:selectedIntakeRepresentation"], featureOffAuthority: item.featureOffAuthority)
            return .init(source: copy, relationships: relationships, travel: travel)
        }
    }

    static func components() async throws -> Components {
        .init(source: try TrustedDaySourceViewEvaluationBridge.receipts(),
              relationships: try TrustedDayRelationshipEvaluationBridge.receipts(),
              travel: try await TrustedDayTravelEvaluationBridge.receipts())
    }

    static func actual() async throws -> TrustedDayEvaluationAggregate {
        try combine(components: await components())
    }

    static func expected() throws -> TrustedDayEvaluationAggregate {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/TrustedDay/evaluation-aggregate-expected-results-v1.json")
        let value = try JSONDecoder().decode(TrustedDayEvaluationAggregate.self, from: Data(contentsOf: url))
        guard value.schemaVersion == "trusted-day-evaluation-aggregate-v1", value.syntheticData else {
            throw TrustedDayEvaluationAggregationError.invalidExpected
        }
        return value
    }

    static func combine(components: Components) throws -> TrustedDayEvaluationAggregate {
        let manifest = try TrustedDayFixtureLoader.manifest()
        let caseIDs = manifest.files.flatMap(\.caseIDs)
        guard Set(caseIDs).count == caseIDs.count else { throw TrustedDayEvaluationAggregationError.invalidExpected }
        let allowed = Set(caseIDs)
        guard components.source.allSatisfy({ allowed.contains($0.caseID) }),
              components.relationships.allSatisfy({ allowed.contains($0.caseID) }),
              components.travel.allSatisfy({ allowed.contains($0.id) }) else {
            throw TrustedDayEvaluationAggregationError.unknownComponent("component outside manifest")
        }
        let sources = Dictionary(grouping: components.source, by: \.caseID)
        let travel = Dictionary(grouping: components.travel, by: \.id)
        let relationships = Dictionary(grouping: components.relationships, by: \.caseID)
        let cases: [TrustedDayEvaluationAggregate.Case] = try caseIDs.map { id in
            guard let candidates = sources[id] else { throw TrustedDayEvaluationAggregationError.missingSource(id) }
            guard candidates.count == 1, let source = candidates.first else { throw TrustedDayEvaluationAggregationError.duplicateSource(id) }
            let relations = (relationships[id] ?? []).sorted { $0.relationshipID < $1.relationshipID }
            let keys = relations.map { $0.relationshipID }
            guard Set(keys).count == keys.count else { throw TrustedDayEvaluationAggregationError.duplicateRelationship(id) }
            let requiredRelationships: [String: Set<String>] = [
                "TD-FX-01": ["relation-mirror", "relation-related-task", "relation-coincidental", "relation-material-conflict", "relation-changed"],
                "TD-FX-02": ["eval-fx-02"], "TD-FX-03": ["eval-fx-03"], "TD-FX-04": ["eval-fx-04"],
                "TD-FX-05": ["eval-fx-05"], "TD-FX-06": ["relation-mirror"], "TD-FX-07": ["relation-coincidental"],
                "TD-FX-08": ["relation-related-task"], "TD-FX-09": ["relation-material-conflict"],
                "TD-FX-10": ["relation-changed"], "TD-FX-11": ["relation-coincidental"], "TD-FX-12": ["relation-flight-mirror"]
            ]
            guard Set(keys) == (requiredRelationships[id] ?? []) else {
                throw TrustedDayEvaluationAggregationError.incompleteRelationships(id)
            }
            let canonicalGapCases: [String: Set<String>] = [
                "TD-FX-01": ["productionGap:selectedIntakeRepresentation"],
                "TD-FX-02": ["productionGap:selectedIntakeRepresentation", "productionGap:crossViewDisclosures"],
                "TD-FX-03": ["productionGap:selectedIntakeRepresentation", "productionGap:crossViewDisclosures"],
                "TD-FX-04": ["productionGap:selectedIntakeRepresentation"],
                "TD-FX-05": ["productionGap:selectedIntakeRepresentation", "productionGap:crossViewDisclosures"],
                "TD-FX-06": ["productionGap:selectedIntakeRepresentation"],
                "TD-FX-07": ["productionGap:selectedIntakeRepresentation"],
                "TD-FX-08": ["productionGap:selectedIntakeRepresentation"],
                "TD-FX-09": ["productionGap:selectedIntakeRepresentation"],
                "TD-FX-10": ["productionGap:selectedIntakeRepresentation"],
                "TD-FX-11": ["productionGap:selectedIntakeRepresentation"],
                "TD-FX-12": [], "TD-FX-13": [], "TD-FX-14": []
            ]
            guard Set(source.productionGaps).count == source.productionGaps.count,
                  source.productionGaps == source.productionGaps.sorted(),
                  Set(source.productionGaps).isSubset(of: ["productionGap:selectedIntakeRepresentation", "productionGap:crossViewDisclosures"]),
                  Set(source.productionGaps) == (canonicalGapCases[id] ?? []) else { throw TrustedDayEvaluationAggregationError.invalidGap(id) }
            if id == "TD-FX-14" {
                guard source.sourceEvaluation == "notEvaluated", source.featureOffAuthority == "legacy", source.affected == nil, source.excluded == nil, source.recordIDs.isEmpty else { throw TrustedDayEvaluationAggregationError.unexpectedFeatureOff(id) }
            } else if source.sourceEvaluation != "evaluated" || source.featureOffAuthority != nil { throw TrustedDayEvaluationAggregationError.unexpectedFeatureOff(id) }
            let travelCandidates = travel[id] ?? []
            if ["TD-FX-12", "TD-FX-13"].contains(id) {
                guard travelCandidates.count == 1 else { throw TrustedDayEvaluationAggregationError.missingTravel(id) }
            } else if !travelCandidates.isEmpty { throw TrustedDayEvaluationAggregationError.unexpectedTravel(id) }
            return TrustedDayEvaluationAggregate.Case(caseID: id, sourceView: source, relationships: relations, travel: travelCandidates.first)
        }.sorted { $0.caseID < $1.caseID }
        return .init(schemaVersion: "trusted-day-evaluation-aggregate-v1", syntheticData: true, cases: cases)
    }
}
