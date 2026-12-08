import CoreLocation
import Foundation
import Testing
@testable import Minder

@MainActor
struct TrustedDayTravelEvaluationHarnessTests {
    @Test func syntheticTravelAuthorityRunsRealFlightAndOrdinaryChainsAgainstFrozenResults() async throws {
        let authority = try TrustedDayTravelEvaluationLoader.authority()
        let expected = try TrustedDayTravelEvaluationLoader.expectedResults()
        try TrustedDayTravelEvaluationValidator().validate(authority, expected: expected)

        var actual: [TrustedDayTravelEvaluationResult] = []
        for fixtureCase in authority.cases {
            actual.append(try await TrustedDayTravelEvaluationMapper().evaluate(fixtureCase))
        }
        #expect(actual == expected.results)

        let flight = try #require(actual.first { $0.id == "TD-FX-12" })
        #expect(flight.classification == "flight")
        #expect(flight.milestone == TravelReadinessMilestone.checkInDeadline.rawValue)
        #expect(flight.airportReadyMinute == 735)
        #expect(flight.routeArrivalMinute == 695)
        #expect(flight.leaveMinute == 640)
        #expect(flight.operationalEvidenceIDs.count == 3)

        let ordinary = try #require(actual.first { $0.id == "TD-FX-13" })
        #expect(ordinary.classification == "ordinary")
        #expect(ordinary.milestone == nil)
        #expect(ordinary.routeArrivalMinute == 595)
        #expect(ordinary.leaveMinute == 575)
    }

    @Test func syntheticTravelAuthorityFailsClosedBeforeMappingMalformedOrUnsafeCases() throws {
        let authority = try TrustedDayTravelEvaluationLoader.authority()
        let validator = TrustedDayTravelEvaluationValidator()
        let flight = try #require(authority.cases.first { $0.id == "TD-FX-12" })

        var missingEvidence = flight
        missingEvidence.sources = []
        #expect(throws: TrustedDayTravelEvaluationError.missingEvidence("TD-FX-12")) {
            try validator.validateCase(missingEvidence)
        }

        var duplicateEvidence = flight
        duplicateEvidence.sources.append(flight.sources[0])
        #expect(throws: TrustedDayTravelEvaluationError.duplicateEvidence("TD-FX-12")) {
            try validator.validateCase(duplicateEvidence)
        }

        var unknownMeaning = flight
        unknownMeaning.sources[0].fields[0].meaning = "inventedMeaning"
        #expect(throws: TrustedDayTravelEvaluationError.invalidFieldMeaning("TD-FX-12")) {
            try validator.validateCase(unknownMeaning)
        }

        var mismatchedOccurrence = flight
        mismatchedOccurrence.sources[0].occurrence = "other-occurrence"
        #expect(throws: TrustedDayTravelEvaluationError.occurrenceMismatch("TD-FX-12")) {
            try validator.validateCase(mismatchedOccurrence)
        }

        var stale = flight
        stale.observedAtMinute = -1
        #expect(throws: TrustedDayTravelEvaluationError.staleEvidence("TD-FX-12")) {
            try validator.validateCase(stale)
        }

        var negativeRoute = flight
        negativeRoute.route?.travelSeconds = -1
        #expect(throws: TrustedDayTravelEvaluationError.invalidDuration("TD-FX-12")) {
            try validator.validateCase(negativeRoute)
        }

        var mismatchedDestination = flight
        mismatchedDestination.route?.destinationLatitude = 0
        #expect(throws: TrustedDayTravelEvaluationError.destinationMismatch("TD-FX-12")) {
            try validator.validateCase(mismatchedDestination)
        }

        var badOrdering = flight
        badOrdering.sources[2].fields[0].instantMinute = 900
        #expect(throws: TrustedDayTravelEvaluationError.invalidOrdering("TD-FX-12")) {
            try validator.validateCase(badOrdering)
        }

        var missingRouteTimestamp = flight
        missingRouteTimestamp.route?.expectedArrivalMinute = nil
        #expect(throws: TrustedDayTravelEvaluationError.missingRouteTimestamp("TD-FX-12")) {
            try validator.validateCase(missingRouteTimestamp)
        }

        let ordinary = try #require(authority.cases.first { $0.id == "TD-FX-13" })
        var mismatchedOrdinaryStart = ordinary
        mismatchedOrdinaryStart.sources[0].fields[0].instantMinute = ordinary.ordinary!.startMinute + 1
        #expect(throws: TrustedDayTravelEvaluationError.startFactMismatch("TD-FX-13")) {
            try validator.validateCase(mismatchedOrdinaryStart)
        }
    }

    @Test func replayReturnsTheSameNormalizedTravelResultsWithoutUsingFrozenOutputsAsInputs() async throws {
        let authority = try TrustedDayTravelEvaluationLoader.authority()
        try TrustedDayTravelEvaluationValidator().validate(authority)

        let mapper = TrustedDayTravelEvaluationMapper()
        var first: [TrustedDayTravelEvaluationResult] = []
        var replay: [TrustedDayTravelEvaluationResult] = []
        for fixtureCase in authority.cases {
            first.append(try await mapper.evaluate(fixtureCase))
            replay.append(try await mapper.evaluate(fixtureCase))
        }

        #expect(first == replay)
    }
}

@MainActor
enum TrustedDayTravelEvaluationBridge {
    static func receipts() async throws -> [TrustedDayTravelEvaluationResult] {
        let authority = try TrustedDayTravelEvaluationLoader.authority()
        try TrustedDayTravelEvaluationValidator().validate(authority)
        let mapper = TrustedDayTravelEvaluationMapper()
        var values: [TrustedDayTravelEvaluationResult] = []
        for item in authority.cases {
            values.append(try await mapper.evaluate(item))
        }
        return values.sorted { $0.id < $1.id }
    }
}

private enum TrustedDayTravelEvaluationError: Error, Equatable {
    case invalidSchema
    case duplicateCaseID
    case missingEvidence(String)
    case duplicateEvidence(String)
    case invalidFieldMeaning(String)
    case invalidEnum(String)
    case occurrenceMismatch(String)
    case staleEvidence(String)
    case invalidDuration(String)
    case destinationMismatch(String)
    case invalidOrdering(String)
    case missingRouteTimestamp(String)
    case startFactMismatch(String)
    case unmappableProductionGap(String)
}

private struct TrustedDayTravelEvaluationAuthority: Decodable {
    let schemaVersion: String
    let syntheticData: Bool
    var cases: [Case]

    struct Case: Decodable {
        let id: String
        let kind: String
        let target: Target
        var observedAtMinute: Int
        let maximumEvidenceAgeSeconds: Int?
        var sources: [Source]
        let airport: Airport?
        let profile: Profile?
        var route: Route?
        let ordinary: Ordinary?

        struct Target: Decodable {
            let recordKind: String
            let occurrence: String
        }

        struct Source: Decodable {
            let id: String
            let sourceVersion: String
            var occurrence: String
            var fields: [Field]
        }

        struct Field: Decodable {
            var meaning: String
            var instantMinute: Int?
        }

        struct Airport: Decodable {
            let name: String
            let address: String?
            let latitude: Double
            let longitude: Double
            let evidenceID: String
        }

        struct Profile: Decodable {
            let securityCheckInBufferSeconds: Int
            let parkingTransitBufferSeconds: Int
            let personalBufferSeconds: Int
            let preferredAirportArrivalLeadSeconds: Int
        }

        struct Route: Decodable {
            let occurrence: String
            var destinationLatitude: Double
            let destinationLongitude: Double
            var travelSeconds: Int
            let calculatedAtMinute: Int?
            let expectedDepartureMinute: Int?
            var expectedArrivalMinute: Int?
        }

        struct Ordinary: Decodable {
            let startMinute: Int
            let destination: Destination
            let routeSeconds: Int
            let calculatedAtMinute: Int
        }

        struct Destination: Decodable {
            let name: String
            let address: String?
            let latitude: Double
            let longitude: Double
        }
    }
}

private struct TrustedDayTravelEvaluationExpectedResults: Decodable {
    let schemaVersion: String
    let syntheticData: Bool
    let results: [TrustedDayTravelEvaluationResult]
}

struct TrustedDayTravelEvaluationResult: Codable, Equatable {
    let id: String
    let classification: String
    let milestone: String?
    let airportReadyMinute: Int?
    let routeArrivalMinute: Int?
    let leaveMinute: Int?
    let operationalEvidenceIDs: [String]
}

private enum TrustedDayTravelEvaluationLoader {
    static func authority() throws -> TrustedDayTravelEvaluationAuthority {
        try decode(TrustedDayTravelEvaluationAuthority.self, named: "authority-v1.json")
    }

    static func expectedResults() throws -> TrustedDayTravelEvaluationExpectedResults {
        try decode(TrustedDayTravelEvaluationExpectedResults.self, named: "expected-results-v1.json")
    }

    private static func decode<T: Decodable>(_ type: T.Type, named name: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(contentsOf: directory.appendingPathComponent(name)))
    }

    private static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent("TrustedDayTravelEvaluation", isDirectory: true)
    }
}

private struct TrustedDayTravelEvaluationValidator {
    private let authoritySchema = "trusted-day-travel-evaluation-v1"

    func validate(_ authority: TrustedDayTravelEvaluationAuthority) throws {
        guard authority.schemaVersion == authoritySchema, authority.syntheticData else {
            throw TrustedDayTravelEvaluationError.invalidSchema
        }
        guard authority.cases.map(\.id).count == Set(authority.cases.map(\.id)).count else {
            throw TrustedDayTravelEvaluationError.duplicateCaseID
        }
        for fixtureCase in authority.cases {
            try validateCase(fixtureCase)
        }
    }

    func validate(
        _ authority: TrustedDayTravelEvaluationAuthority,
        expected: TrustedDayTravelEvaluationExpectedResults
    ) throws {
        try validate(authority)
        guard expected.schemaVersion == "trusted-day-travel-evaluation-expected-v1",
              expected.syntheticData,
              expected.results.map(\.id).count == Set(expected.results.map(\.id)).count,
              Set(expected.results.map(\.id)) == Set(authority.cases.map(\.id)) else {
            throw TrustedDayTravelEvaluationError.invalidSchema
        }
    }

    func validateCase(_ fixtureCase: TrustedDayTravelEvaluationAuthority.Case) throws {
        guard let recordKind = SourceRecordKind(rawValue: fixtureCase.target.recordKind),
              !fixtureCase.target.occurrence.isEmpty else {
            throw TrustedDayTravelEvaluationError.invalidEnum(fixtureCase.id)
        }
        _ = recordKind
        guard !fixtureCase.sources.isEmpty else {
            throw TrustedDayTravelEvaluationError.missingEvidence(fixtureCase.id)
        }
        let sourceIDs = fixtureCase.sources.map(\.id)
        guard sourceIDs.count == Set(sourceIDs).count,
              sourceIDs.allSatisfy({ UUID(uuidString: $0) != nil }) else {
            throw TrustedDayTravelEvaluationError.duplicateEvidence(fixtureCase.id)
        }
        guard fixtureCase.sources.allSatisfy({
            $0.occurrence == fixtureCase.target.occurrence && !$0.sourceVersion.isEmpty
        }) else {
            throw TrustedDayTravelEvaluationError.occurrenceMismatch(fixtureCase.id)
        }
        guard fixtureCase.sources.flatMap(\.fields).allSatisfy({
            SourceFieldMeaning(rawValue: $0.meaning) != nil && $0.instantMinute != nil
        }) else {
            throw TrustedDayTravelEvaluationError.invalidFieldMeaning(fixtureCase.id)
        }
        let meanings = fixtureCase.sources.flatMap(\.fields).map(\.meaning)
        guard meanings.count == Set(meanings).count else {
            throw TrustedDayTravelEvaluationError.duplicateEvidence(fixtureCase.id)
        }

        switch fixtureCase.kind {
        case "flight": try validateFlight(fixtureCase)
        case "ordinary": try validateOrdinary(fixtureCase)
        default: throw TrustedDayTravelEvaluationError.invalidEnum(fixtureCase.id)
        }
    }

    private func validateFlight(_ fixtureCase: TrustedDayTravelEvaluationAuthority.Case) throws {
        guard let airport = fixtureCase.airport,
              let profile = fixtureCase.profile,
              let route = fixtureCase.route,
              route.occurrence == fixtureCase.target.occurrence else {
            throw TrustedDayTravelEvaluationError.occurrenceMismatch(fixtureCase.id)
        }
        guard airport.latitude == route.destinationLatitude,
              airport.longitude == route.destinationLongitude else {
            throw TrustedDayTravelEvaluationError.destinationMismatch(fixtureCase.id)
        }
        guard profile.securityCheckInBufferSeconds >= 0,
              profile.parkingTransitBufferSeconds >= 0,
              profile.personalBufferSeconds >= 0,
              profile.preferredAirportArrivalLeadSeconds >= 0,
              route.travelSeconds >= 0 else {
            throw TrustedDayTravelEvaluationError.invalidDuration(fixtureCase.id)
        }
        guard let calculated = route.calculatedAtMinute,
              let departure = route.expectedDepartureMinute,
              let arrival = route.expectedArrivalMinute else {
            throw TrustedDayTravelEvaluationError.missingRouteTimestamp(fixtureCase.id)
        }
        let maximumAge = fixtureCase.maximumEvidenceAgeSeconds ?? -1
        guard maximumAge >= 0,
              TimeInterval((calculated - fixtureCase.observedAtMinute) * 60) < TimeInterval(maximumAge) else {
            throw TrustedDayTravelEvaluationError.staleEvidence(fixtureCase.id)
        }
        guard departure <= arrival,
              arrival - departure == route.travelSeconds / 60 else {
            throw TrustedDayTravelEvaluationError.invalidOrdering(fixtureCase.id)
        }
        let facts = Dictionary(uniqueKeysWithValues: fixtureCase.sources.flatMap { source in
            source.fields.map { ($0.meaning, $0.instantMinute!) }
        })
        guard let departureFact = facts[SourceFieldMeaning.departure.rawValue],
              let boarding = facts[SourceFieldMeaning.boarding.rawValue],
              let checkIn = facts[SourceFieldMeaning.checkInDeadline.rawValue],
              departureFact > boarding,
              boarding > checkIn else {
            throw TrustedDayTravelEvaluationError.invalidOrdering(fixtureCase.id)
        }
    }

    private func validateOrdinary(_ fixtureCase: TrustedDayTravelEvaluationAuthority.Case) throws {
        guard let ordinary = fixtureCase.ordinary,
              ordinary.routeSeconds >= 0,
              !ordinary.destination.name.isEmpty,
              (-90...90).contains(ordinary.destination.latitude),
              (-180...180).contains(ordinary.destination.longitude),
              fixtureCase.sources.flatMap(\.fields).contains(where: { $0.meaning == SourceFieldMeaning.start.rawValue }) else {
            throw TrustedDayTravelEvaluationError.invalidEnum(fixtureCase.id)
        }
        let starts = fixtureCase.sources
            .flatMap(\.fields)
            .filter { $0.meaning == SourceFieldMeaning.start.rawValue }
            .compactMap(\.instantMinute)
        guard starts == [ordinary.startMinute] else {
            throw TrustedDayTravelEvaluationError.startFactMismatch(fixtureCase.id)
        }
    }
}

@MainActor
private struct TrustedDayTravelEvaluationMapper {
    func evaluate(_ fixtureCase: TrustedDayTravelEvaluationAuthority.Case) async throws -> TrustedDayTravelEvaluationResult {
        switch fixtureCase.kind {
        case "flight": try evaluateFlight(fixtureCase)
        case "ordinary": try await evaluateOrdinary(fixtureCase)
        default: throw TrustedDayTravelEvaluationError.invalidEnum(fixtureCase.id)
        }
    }

    private func evaluateFlight(_ fixtureCase: TrustedDayTravelEvaluationAuthority.Case) throws -> TrustedDayTravelEvaluationResult {
        guard let airportAuthority = fixtureCase.airport,
              let profileAuthority = fixtureCase.profile,
              let routeAuthority = fixtureCase.route,
              let recordKind = SourceRecordKind(rawValue: fixtureCase.target.recordKind),
              let maximumAge = fixtureCase.maximumEvidenceAgeSeconds,
              let calculatedMinute = routeAuthority.calculatedAtMinute,
              let expectedDepartureMinute = routeAuthority.expectedDepartureMinute,
              let expectedArrivalMinute = routeAuthority.expectedArrivalMinute else {
            throw TrustedDayTravelEvaluationError.unmappableProductionGap(fixtureCase.id)
        }

        let target = ExactTargetIdentity(kind: recordKind, opaqueID: fixtureCase.target.occurrence)
        let observedAt = time(fixtureCase.observedAtMinute)
        let evidence = try fixtureCase.sources.map { source in
            guard let sourceID = UUID(uuidString: source.id) else {
                throw TrustedDayTravelEvaluationError.invalidEnum(fixtureCase.id)
            }
            return SourceEvidence(
                id: SourceEvidenceID(rawValue: sourceID),
                configuredSourceScopeID: ConfiguredSourceScopeID(rawValue: "synthetic-flight"),
                exactSourceIdentity: OpaqueSourceIdentity(rawValue: "synthetic-flight-source"),
                occurrenceIdentity: OpaqueOccurrenceIdentity(rawValue: source.occurrence),
                recordKind: recordKind,
                fieldEvidence: try source.fields.map { field in
                    guard let meaning = SourceFieldMeaning(rawValue: field.meaning), let minute = field.instantMinute else {
                        throw TrustedDayTravelEvaluationError.invalidFieldMeaning(fixtureCase.id)
                    }
                    return FieldEvidence(
                        meaning: meaning,
                        kind: .sourceField,
                        opaqueFieldReference: "synthetic-\(meaning.rawValue)",
                        valueFingerprint: "synthetic-\(meaning.rawValue)-\(minute)",
                        value: .instant(time(minute)),
                        visibility: .activeView,
                        observedAt: observedAt,
                        sourceVersion: source.sourceVersion
                    )
                },
                observedAt: observedAt,
                sourceVersion: source.sourceVersion
            )
        }

        guard TravelActivityClassifier().classify(evidence: evidence) == .flight,
              let security = reviewedDuration(.securityCheckInBuffer, seconds: profileAuthority.securityCheckInBufferSeconds, observedAt: observedAt),
              let parking = reviewedDuration(.parkingTransitBuffer, seconds: profileAuthority.parkingTransitBufferSeconds, observedAt: observedAt),
              let personal = reviewedDuration(.personalBuffer, seconds: profileAuthority.personalBufferSeconds, observedAt: observedAt),
              let preferred = reviewedDuration(.airportReady, seconds: profileAuthority.preferredAirportArrivalLeadSeconds, observedAt: observedAt),
              let profile = ReadinessProfile(
                scope: .thisFlight(target),
                preferredAirportArrivalLead: preferred,
                securityCheckInBuffer: security,
                parkingTransitBuffer: parking,
                personalBuffer: personal,
                reviewedAt: observedAt
              ),
              let airport = ReviewedAirportDestination(
                exactTarget: target,
                destination: ExactDestination(name: airportAuthority.name, displayAddress: airportAuthority.address, latitude: airportAuthority.latitude, longitude: airportAuthority.longitude),
                evidence: reviewedLocation(id: airportAuthority.evidenceID, observedAt: observedAt),
                reviewedAt: observedAt
              ) else {
            throw TrustedDayTravelEvaluationError.unmappableProductionGap(fixtureCase.id)
        }

        let facts = FlightReadinessFactsBuilder().build(exactTarget: target, evidence: evidence)
        guard case let .ready(readinessTarget) = TravelReadinessFactResolver().resolve(
            facts: facts,
            profile: profile,
            airport: airport,
            now: time(calculatedMinute),
            maximumEvidenceAge: TimeInterval(maximumAge)
        ) else {
            throw TrustedDayTravelEvaluationError.unmappableProductionGap(fixtureCase.id)
        }
        let estimate = TravelEstimate(
            occurrenceKey: routeAuthority.occurrence,
            destinationFingerprint: airport.destination.fingerprintSource,
            expectedTravelSeconds: TimeInterval(routeAuthority.travelSeconds),
            distanceMeters: 1_000,
            expectedDepartureDate: time(expectedDepartureMinute),
            expectedArrivalDate: time(expectedArrivalMinute),
            calculatedAt: time(calculatedMinute),
            readinessEvidenceSignature: readinessTarget.evidenceSignature,
            readinessMilestone: readinessTarget.milestone
        )
        let plan = try TravelReadinessPlan(target: readinessTarget, routeEstimate: estimate, generatedAt: time(calculatedMinute))
        return TrustedDayTravelEvaluationResult(
            id: fixtureCase.id,
            classification: "flight",
            milestone: readinessTarget.milestone.rawValue,
            airportReadyMinute: minute(readinessTarget.airportReadyAt),
            routeArrivalMinute: minute(readinessTarget.routeArrivalTarget),
            leaveMinute: minute(plan.leaveBy),
            operationalEvidenceIDs: readinessTarget.sourceEvidenceIDs.map { $0.rawValue.uuidString.lowercased() }
        )
    }

    private func evaluateOrdinary(_ fixtureCase: TrustedDayTravelEvaluationAuthority.Case) async throws -> TrustedDayTravelEvaluationResult {
        guard let ordinary = fixtureCase.ordinary,
              let recordKind = SourceRecordKind(rawValue: fixtureCase.target.recordKind),
              let source = fixtureCase.sources.first,
              let sourceID = UUID(uuidString: source.id),
              let sourceStart = source.fields.first(where: { $0.meaning == SourceFieldMeaning.start.rawValue }),
              let startMinute = sourceStart.instantMinute,
              startMinute == ordinary.startMinute else {
            throw TrustedDayTravelEvaluationError.unmappableProductionGap(fixtureCase.id)
        }
        let observedAt = time(fixtureCase.observedAtMinute)
        let evidence = SourceEvidence(
            id: SourceEvidenceID(rawValue: sourceID),
            configuredSourceScopeID: ConfiguredSourceScopeID(rawValue: "synthetic-ordinary"),
            exactSourceIdentity: OpaqueSourceIdentity(rawValue: "synthetic-ordinary-source"),
            occurrenceIdentity: OpaqueOccurrenceIdentity(rawValue: source.occurrence),
            recordKind: recordKind,
            fieldEvidence: [FieldEvidence(
                meaning: .start,
                kind: .sourceField,
                opaqueFieldReference: "synthetic-start",
                valueFingerprint: "synthetic-start-\(startMinute)",
                value: .instant(time(startMinute)),
                visibility: .activeView,
                observedAt: observedAt,
                sourceVersion: source.sourceVersion
            )],
            observedAt: observedAt,
            sourceVersion: source.sourceVersion
        )
        guard TravelActivityClassifier().classify(evidence: [evidence]) == .ordinary else {
            throw TrustedDayTravelEvaluationError.unmappableProductionGap(fixtureCase.id)
        }

        let destination = ExactDestination(
            name: ordinary.destination.name,
            displayAddress: ordinary.destination.address,
            latitude: ordinary.destination.latitude,
            longitude: ordinary.destination.longitude
        )
        let activity = ActivityOccurrence(
            id: ActivityIdentity(calendarIdentifier: "synthetic", sourceEventIdentifier: "ordinary-13", occurrenceStart: time(startMinute)),
            childName: "Synthetic",
            emoji: "calendar",
            color: .lavender,
            title: "Synthetic ordinary travel",
            start: time(startMinute),
            end: time(startMinute + 60),
            locationName: destination.name,
            locationAddress: destination.displayAddress,
            packingItems: [],
            notes: [],
            exactDestination: destination
        )
        guard activity.id.occurrenceKey == fixtureCase.target.occurrence else {
            throw TrustedDayTravelEvaluationError.occurrenceMismatch(fixtureCase.id)
        }
        let calculator = TravelEvaluationRouteAuthority(routeSeconds: ordinary.routeSeconds, calculatedAt: time(ordinary.calculatedAtMinute))
        let model = ActivityTravelModel(
            locationProvider: TravelEvaluationLocationAuthority(),
            calculator: calculator
        )
        await model.calculate(for: activity)
        guard case let .current(estimate) = model.state else {
            throw TrustedDayTravelEvaluationError.unmappableProductionGap(fixtureCase.id)
        }
        return TrustedDayTravelEvaluationResult(
            id: fixtureCase.id,
            classification: "ordinary",
            milestone: nil,
            airportReadyMinute: nil,
            routeArrivalMinute: minute(estimate.expectedArrivalDate),
            leaveMinute: minute(estimate.expectedDepartureDate),
            operationalEvidenceIDs: []
        )
    }

    private func reviewedDuration(_ meaning: SourceFieldMeaning, seconds: Int, observedAt: Date) -> ReviewedReadinessDuration? {
        ReviewedReadinessDuration(
            evidence: FieldEvidence(
                meaning: meaning,
                kind: .reviewedValue,
                opaqueFieldReference: "reviewed-\(meaning.rawValue)",
                valueFingerprint: "reviewed-\(meaning.rawValue)-\(seconds)",
                value: .durationSeconds(seconds),
                visibility: .activeView,
                observedAt: observedAt,
                sourceVersion: "synthetic-reviewed-v1"
            ),
            expectedMeaning: meaning
        )
    }

    private func reviewedLocation(id: String, observedAt: Date) -> FieldEvidence {
        FieldEvidence(
            meaning: .location,
            kind: .reviewedValue,
            opaqueFieldReference: "reviewed-location",
            valueFingerprint: id,
            value: .text("Synthetic International"),
            visibility: .activeView,
            observedAt: observedAt,
            sourceVersion: "synthetic-reviewed-v1"
        )
    }

    private func time(_ minute: Int) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + TimeInterval(minute * 60))
    }

    private func minute(_ date: Date) -> Int {
        Int(date.timeIntervalSince1970 - 1_800_000_000) / 60
    }
}

@MainActor
private final class TravelEvaluationLocationAuthority: OneShotLocationProviding {
    let authorizationState: LocationAuthorizationState = .enabled

    func requestCurrentLocation() async throws -> CLLocation {
        CLLocation(latitude: 41.9, longitude: -87.6)
    }

    func cancel() {}
}

@MainActor
private final class TravelEvaluationRouteAuthority: DriveTimeCalculating {
    let routeSeconds: Int
    let calculatedAt: Date

    init(routeSeconds: Int, calculatedAt: Date) {
        self.routeSeconds = routeSeconds
        self.calculatedAt = calculatedAt
    }

    func estimate(
        occurrenceKey: String,
        origin: CLLocationCoordinate2D,
        destination: ExactDestination,
        arriveBy: Date
    ) async throws -> TravelEstimate {
        TravelEstimate(
            occurrenceKey: occurrenceKey,
            destinationFingerprint: destination.fingerprintSource,
            expectedTravelSeconds: TimeInterval(routeSeconds),
            distanceMeters: 1_000,
            expectedDepartureDate: arriveBy.addingTimeInterval(-TimeInterval(routeSeconds)),
            expectedArrivalDate: arriveBy,
            calculatedAt: calculatedAt
        )
    }

    func openInMaps(destination: ExactDestination) -> Bool { false }
    func cancel() {}
}
