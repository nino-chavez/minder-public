import Foundation

/// Provider-neutral itinerary values. They retain the meaning of source facts
/// without implying that Minder can contact or change the provider.
enum TravelItinerarySegmentKind: String, CaseIterable, Codable, Equatable, Sendable {
    case flight
    case lodging
    case rail
    case rentalCar
    case groundTransfer
    case parking
    case cruiseOrFerry
    case activity
    case restaurant
    case meeting
    case note
}

enum TravelItineraryMomentKind: String, CaseIterable, Codable, Equatable, Sendable {
    case checkInOpens
    case checkInDeadline
    case bagDropDeadline
    case checkOut
    case pickup
    case returnAt
    case gateReady
    case boarding
    case departure
    case arrival
    case stationArrival
    case transferDeparture
    case transferArrival
    case minimumChangeComplete
    case start
    case end
}

enum TravelItineraryStatus: String, Codable, Equatable, Sendable {
    case scheduled
    case changed
    case cancelled
}

enum TravelItineraryAvailability: String, Codable, Equatable, Sendable {
    case available
    case offline
    case unavailable
}

enum TravelItineraryReviewState: String, Codable, Equatable, Sendable {
    case current
    case stale
    case unsupported
    case conflicting
}

enum TravelItineraryFactKind: String, CaseIterable, Codable, Equatable, Sendable {
    case provider
    case carrier
    case property
    case agency
    case confirmation
    case route
    case address
    case phone
    case sourceLink
    case status
}

struct TravelItineraryFact: Codable, Equatable, Sendable {
    let kind: TravelItineraryFactKind
    let value: String
    let evidenceID: String

    init(kind: TravelItineraryFactKind, value: String, evidenceID: String) throws {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TravelItineraryValidationError.blankFactValue(kind)
        }
        guard !evidenceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TravelItineraryValidationError.blankEvidenceID
        }
        if kind == .sourceLink {
            guard let link = URL(string: value), link.scheme?.lowercased() == "https", link.host != nil else {
                throw TravelItineraryValidationError.invalidSourceLink
            }
        }
        self.kind = kind
        self.value = value
        self.evidenceID = evidenceID
    }
}

/// Exact identity and explicit correction lineage keep a corrected re-share
/// separate from an unrelated conflicting record that merely looks similar.
struct TravelItineraryOccurrence: Codable, Equatable, Sendable {
    let sourceID: String
    let sourceOccurrenceID: String
    let version: String
    let replacesVersion: String?

    init(sourceID: String, sourceOccurrenceID: String, version: String, replacesVersion: String? = nil) throws {
        guard !sourceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw TravelItineraryValidationError.blankSourceID }
        guard !sourceOccurrenceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw TravelItineraryValidationError.blankOccurrenceID }
        guard !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw TravelItineraryValidationError.blankVersion }
        self.sourceID = sourceID
        self.sourceOccurrenceID = sourceOccurrenceID
        self.version = version
        if let replacesVersion {
            guard !replacesVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, replacesVersion != version else {
                throw TravelItineraryValidationError.invalidReplacementLineage
            }
        }
        self.replacesVersion = replacesVersion
    }
}

struct TravelItineraryEvidence: Codable, Equatable, Sendable {
    let id: String
    let sourceID: String
    let observedAt: Date
    let version: String?

    init(id: String, sourceID: String, observedAt: Date, version: String? = nil) throws {
        guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TravelItineraryValidationError.blankEvidenceID
        }
        guard !sourceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TravelItineraryValidationError.blankSourceID
        }

        self.id = id
        self.sourceID = sourceID
        self.observedAt = observedAt
        self.version = version
    }
}

struct TravelItineraryMoment: Codable, Equatable, Sendable {
    let kind: TravelItineraryMomentKind
    let instant: Date
    let timeZoneIdentifier: String
    let evidenceID: String

    init(kind: TravelItineraryMomentKind, instant: Date, timeZoneIdentifier: String, evidenceID: String) throws {
        guard TimeZone(identifier: timeZoneIdentifier) != nil else {
            throw TravelItineraryValidationError.invalidTimeZone(kind)
        }
        guard !evidenceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TravelItineraryValidationError.blankEvidenceID
        }

        self.kind = kind
        self.instant = instant
        self.timeZoneIdentifier = timeZoneIdentifier
        self.evidenceID = evidenceID
    }
}

enum TravelItineraryValidationError: Error, Equatable {
    case blankTitle
    case blankProvider
    case blankEvidenceID
    case blankSourceID
    case blankOccurrenceID
    case blankVersion
    case blankFactValue(TravelItineraryFactKind)
    case invalidSourceLink
    case invalidReplacementLineage
    case missingSourceEvidence
    case duplicateEvidenceID(String)
    case occurrenceSourceMismatch
    case unknownMomentEvidence(String)
    case unknownFactEvidence(String)
    case duplicateFact(TravelItineraryFactKind)
    case missingStatusFact
    case mismatchedStatusFact
    case duplicateMoment(TravelItineraryMomentKind)
    case invalidTimeZone(TravelItineraryMomentKind)
    case unsupportedMoment(TravelItinerarySegmentKind, TravelItineraryMomentKind)
    case missingOperationalMoment(TravelItinerarySegmentKind)
    case invalidMomentOrder(TravelItineraryMomentKind, TravelItineraryMomentKind)
    case duplicateSegmentID(UUID)
    case duplicateSortOrdinal(Int)
    case segmentTripMismatch(UUID)
}

struct TravelItinerarySegment: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let tripID: UUID
    let kind: TravelItinerarySegmentKind
    let title: String
    let status: TravelItineraryStatus
    let availability: TravelItineraryAvailability
    let reviewState: TravelItineraryReviewState
    let sortOrdinal: Int
    let occurrence: TravelItineraryOccurrence
    let sourceEvidence: [TravelItineraryEvidence]
    let facts: [TravelItineraryFact]
    let moments: [TravelItineraryMoment]

    init(
        id: UUID = UUID(),
        tripID: UUID,
        kind: TravelItinerarySegmentKind,
        title: String,
        status: TravelItineraryStatus = .scheduled,
        availability: TravelItineraryAvailability = .available,
        reviewState: TravelItineraryReviewState = .current,
        sortOrdinal: Int,
        occurrence: TravelItineraryOccurrence,
        sourceEvidence: [TravelItineraryEvidence],
        facts: [TravelItineraryFact] = [],
        moments: [TravelItineraryMoment]
    ) throws {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { throw TravelItineraryValidationError.blankTitle }
        guard !sourceEvidence.isEmpty else { throw TravelItineraryValidationError.missingSourceEvidence }

        var evidenceIDs = Set<String>()
        for evidence in sourceEvidence where !evidenceIDs.insert(evidence.id).inserted {
            throw TravelItineraryValidationError.duplicateEvidenceID(evidence.id)
        }
        guard sourceEvidence.contains(where: { $0.sourceID == occurrence.sourceID }) else {
            throw TravelItineraryValidationError.occurrenceSourceMismatch
        }

        var momentKinds = Set<TravelItineraryMomentKind>()
        for moment in moments {
            guard evidenceIDs.contains(moment.evidenceID) else {
                throw TravelItineraryValidationError.unknownMomentEvidence(moment.evidenceID)
            }
            guard Self.supportedMoments[kind, default: []].contains(moment.kind) else {
                throw TravelItineraryValidationError.unsupportedMoment(kind, moment.kind)
            }
            guard momentKinds.insert(moment.kind).inserted else {
                throw TravelItineraryValidationError.duplicateMoment(moment.kind)
            }
        }
        var factKinds = Set<TravelItineraryFactKind>()
        for fact in facts {
            guard evidenceIDs.contains(fact.evidenceID) else {
                throw TravelItineraryValidationError.unknownFactEvidence(fact.evidenceID)
            }
            guard factKinds.insert(fact.kind).inserted else {
                throw TravelItineraryValidationError.duplicateFact(fact.kind)
            }
        }
        guard let statusFact = facts.first(where: { $0.kind == .status }) else {
            throw TravelItineraryValidationError.missingStatusFact
        }
        guard statusFact.value == status.rawValue else {
            throw TravelItineraryValidationError.mismatchedStatusFact
        }

        if status != .cancelled, !Self.hasRequiredOperationalMoment(kind: kind, moments: moments) {
            throw TravelItineraryValidationError.missingOperationalMoment(kind)
        }
        try Self.validateMomentOrder(moments)

        self.id = id
        self.tripID = tripID
        self.kind = kind
        self.title = trimmedTitle
        self.status = status
        self.availability = availability
        self.reviewState = reviewState
        self.sortOrdinal = sortOrdinal
        self.occurrence = occurrence
        self.sourceEvidence = sourceEvidence
        self.facts = facts
        self.moments = moments
    }

    func moment(_ kind: TravelItineraryMomentKind) -> TravelItineraryMoment? {
        moments.first { $0.kind == kind }
    }

    private static let supportedMoments: [TravelItinerarySegmentKind: Set<TravelItineraryMomentKind>] = [
        .flight: [.checkInOpens, .checkInDeadline, .bagDropDeadline, .gateReady, .boarding, .departure, .arrival, .minimumChangeComplete],
        .lodging: [.checkInOpens, .checkInDeadline, .checkOut],
        .rail: [.stationArrival, .transferDeparture, .transferArrival, .minimumChangeComplete, .departure, .arrival],
        .rentalCar: [.pickup, .returnAt],
        .groundTransfer: [.pickup, .arrival],
        .parking: [.start, .end, .arrival],
        .cruiseOrFerry: [.checkInOpens, .checkInDeadline, .bagDropDeadline, .gateReady, .boarding, .departure, .arrival, .minimumChangeComplete],
        .activity: [.start, .end],
        .restaurant: [.start, .end],
        .meeting: [.start, .end],
        .note: [.start, .end]
    ]

    private static func hasRequiredOperationalMoment(kind: TravelItinerarySegmentKind, moments: [TravelItineraryMoment]) -> Bool {
        let kinds = Set(moments.map(\.kind))
        switch kind {
        case .flight, .cruiseOrFerry:
            return !kinds.intersection([.boarding, .departure, .arrival]).isEmpty
        case .lodging:
            return kinds.contains(.checkInOpens) && kinds.contains(.checkOut)
        case .rail:
            return kinds.contains(.departure) && kinds.contains(.arrival)
        case .rentalCar:
            return kinds.contains(.pickup) && kinds.contains(.returnAt)
        case .groundTransfer:
            return kinds.contains(.pickup) && kinds.contains(.arrival)
        case .parking:
            return kinds.contains(.start)
        case .activity, .restaurant, .meeting:
            return kinds.contains(.start)
        case .note:
            return true
        }
    }

    private static func validateMomentOrder(_ moments: [TravelItineraryMoment]) throws {
        let values = Dictionary(uniqueKeysWithValues: moments.map { ($0.kind, $0.instant) })
        try validate(.checkInOpens, before: .checkInDeadline, values: values)
        try validate(.checkInOpens, before: .boarding, values: values)
        try validate(.checkInDeadline, before: .boarding, values: values)
        try validate(.bagDropDeadline, before: .boarding, values: values)
        try validate(.gateReady, before: .boarding, values: values)
        try validate(.boarding, before: .departure, values: values)
        try validate(.stationArrival, before: .departure, values: values)
        try validate(.transferDeparture, before: .transferArrival, values: values)
        try validate(.transferArrival, before: .minimumChangeComplete, values: values)
        try validate(.pickup, before: .arrival, values: values)
        try validate(.pickup, before: .returnAt, values: values)
        try validate(.departure, before: .arrival, values: values)
        try validate(.checkInOpens, before: .checkOut, values: values)
        try validate(.start, before: .end, values: values)
    }

    private static func validate(
        _ earlier: TravelItineraryMomentKind,
        before later: TravelItineraryMomentKind,
        values: [TravelItineraryMomentKind: Date]
    ) throws {
        guard let earlierValue = values[earlier], let laterValue = values[later], earlierValue > laterValue else { return }
        throw TravelItineraryValidationError.invalidMomentOrder(earlier, later)
    }
}
