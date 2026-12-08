import Foundation

/// Test-local decoder for the synthetic Trusted Day corpus. Production code must
/// define and own its own contract types; this fixture format deliberately does
/// not create that dependency before the shared contract is integrated.
struct TrustedDayFixtureManifest: Decodable {
    let schemaVersion: String
    let syntheticData: Bool
    let contractVersion: String
    let files: [File]

    struct File: Decodable {
        let file: String
        let contentID: String
        let caseIDs: [String]
        let capabilityIDs: [String]
        let expectedEvidenceLayer: String
    }
}

struct TrustedDayFixtureScenario: Decodable {
    let schemaVersion: String
    let scenarioID: String
    let syntheticData: Bool
    let configuredSources: [Source]
    let sourceSnapshots: [Snapshot]
    let dayViews: [DayView]
    let relationships: [Relationship]
    let cases: [Case]

    struct Source: Decodable {
        let id: String
        let adapterKind: String
        let exactSourceIdentity: String
        let displayName: String
    }

    struct Snapshot: Decodable {
        let id: String
        let adapterKind: String
        let configuredScope: Source
        let refreshState: String
        let permissionState: String
        let completeness: String
        let observedAt: String
        let lastSuccessfulObservationAt: String?
        let sourceVersion: String
        let evidenceIDs: [String]
        let retainedEvidencePolicy: String
        let issueReason: String?
        let recoveryRoute: SourceRecoveryRoute
        let records: [Record]

        struct SourceRecoveryRoute: Decodable {
            let kind: String
            let opaqueRouteID: String?
        }
    }

    struct Record: Decodable {
        let id: String
        let evidenceID: String
        let recordKind: String
        let title: String
        let start: String?
        let end: String?
        let fieldVisibility: [String: String]
    }

    struct DayView: Decodable {
        let id: String
        let name: String
        let kind: String
        let membership: Membership

        struct Membership: Decodable {
            let kind: String
            let sourceIDs: [String]?
        }
    }

    struct Relationship: Decodable {
        let id: String
        let recordIDs: [String]
        let state: String
        let reviewState: String
        let evidenceSignature: String
    }

    struct Case: Decodable {
        let id: String
        let name: String
        let capabilityIDs: [String]
        let activeDayViewID: String
        let featureEnabled: Bool
        let sourceStates: [SourceState]
        let expected: Expected
    }

    struct SourceState: Decodable {
        let sourceID: String
        let permissionState: String
        let refreshState: String
        let completeness: String
        let lastSuccessfulObservationAt: String?
        let retainedEvidencePolicy: String
        let issueReason: String?
        let recoveryRoute: SourceRecoveryRoute

        struct SourceRecoveryRoute: Decodable {
            let kind: String
            let opaqueRouteID: String?
        }
    }

    struct Expected: Decodable {
        let viewCompleteness: String
        let safetyCoverage: String
        let affectedItemCount: AffectedItemCount
        let excludedSourceCount: Int
        let projectionRecordIDs: [String]
        let relationshipStates: [String]
        let reviews: [ReviewExpectation]?
        let crossViewWarnings: [CrossViewWarning]
        let travelReadiness: TravelReadiness?
        let featureOff: FeatureOffExpectation?
    }

    enum AffectedItemCount: Decodable, Equatable {
        case known(Int)
        case unknown

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let value = try container.decode(Value.self)
            switch value.state {
            case "known":
                guard let count = value.value else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "known affectedItemCount needs value")
                }
                self = .known(count)
            case "unknown":
                guard value.value == nil else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "unknown affectedItemCount cannot have value")
                }
                self = .unknown
            default:
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "affectedItemCount state must be known or unknown")
            }
        }

        private struct Value: Decodable {
            let state: String
            let value: Int?
        }
    }

    struct ReviewExpectation: Decodable {
        let relationshipID: String
        let choices: [String]
        let evidenceSignature: String
        let deterministicExplanation: DeterministicExplanation
        let exactTargets: [ExactTarget]
        let visibleEffect: String
        let scope: String
        let hardExclusions: [String]
        let selectedChoice: String
        let decisionResult: String
        let recovery: Recovery

        struct DeterministicExplanation: Decodable {
            let templateID: String
            let evidenceIDs: [String]
        }

        struct Recovery: Decodable {
            let kind: String
            let opaqueRecoveryID: String?
        }

        struct ExactTarget: Decodable {
            let kind: String
            let opaqueID: String
        }
    }

    struct CrossViewWarning: Decodable {
        let id: String
        let visibleTarget: ReviewExpectation.ExactTarget
        let allowedSourceLabel: String?
        let allowedOverlapWindow: OverlapWindow?
        let reason: String
        let freshness: String
        let reviewRoute: SourceRecoveryRoute

        struct OverlapWindow: Decodable {
            let start: String
            let end: String
        }

        struct SourceRecoveryRoute: Decodable {
            let kind: String
            let opaqueRouteID: String?
        }
    }

    struct TravelReadiness: Decodable {
        let recordID: String
        let departureMinute: Int?
        let boardingMinute: Int?
        let checkInDeadlineMinute: Int?
        let securityCheckInBufferMinute: Int?
        let airportReadyMinute: Int?
        let eventStartMinute: Int?
        let arriveByMinute: Int?
        let routeMinute: Int
        let parkingTransitBufferMinute: Int
        let personalBufferMinute: Int
        let leaveMinute: Int
        let operationalTarget: String
        let fieldMeanings: [String]
    }

    struct FeatureOffExpectation: Decodable {
        let legacyPath: String
        let migration: String
        let sourceMutation: String
    }
}

enum TrustedDayFixtureLoader {
    static let schemaVersion = "trusted-day-fixture-v1"

    static func manifest() throws -> TrustedDayFixtureManifest {
        try decode(TrustedDayFixtureManifest.self, named: "manifest.json")
    }

    static func scenarios() throws -> [TrustedDayFixtureScenario] {
        try manifest().files.map { try decode(TrustedDayFixtureScenario.self, named: $0.file) }
    }

    private static func decode<T: Decodable>(_ type: T.Type, named fileName: String) throws -> T {
        let data = try Data(contentsOf: directory.appendingPathComponent(fileName))
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("TrustedDay", isDirectory: true)
    }
}
