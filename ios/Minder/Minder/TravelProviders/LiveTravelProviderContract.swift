import Foundation

/// A provider-neutral, read-only contract for volatile travel facts. This
/// contract intentionally contains no provider SDK, credential, network, or
/// source-write capability.
enum LiveTravelProviderContract {
    static let schemaVersion = "1"

    static func isPresent(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static let allowedFacts: [LiveTravelSegmentKind: Set<LiveTravelFactKind>] = [
        .flight: [.operationalStatus, .cancellation, .departureTime, .arrivalTime, .boardingTime, .gate],
        .lodging: [.operationalStatus, .cancellation, .checkInTime, .checkOutTime],
        .rail: [.operationalStatus, .cancellation, .departureTime, .arrivalTime],
        .rentalCar: [.operationalStatus, .cancellation, .pickupTime, .returnTime],
        .groundTransport: [.operationalStatus, .cancellation, .pickupTime, .transferTime]
    ]

    static let allowedMilestones: [LiveTravelSegmentKind: Set<LiveTravelMilestone>] = [
        .flight: [.checkInOpens, .checkInDeadline, .boarding, .departure, .arrival],
        .lodging: [.checkInOpens, .checkInDeadline],
        .rail: [.departure, .arrival, .transferDeparture, .transferArrival],
        .rentalCar: [.pickup, .returnAt],
        .groundTransport: [.pickup, .arrival, .transferDeparture, .transferArrival]
    ]
}

enum LiveTravelSegmentKind: String, CaseIterable, Codable, Equatable, Sendable {
    case flight
    case lodging
    case rail
    case rentalCar
    case groundTransport

    init?(_ itineraryKind: TravelItinerarySegmentKind) {
        switch itineraryKind {
        case .flight: self = .flight
        case .lodging: self = .lodging
        case .rail: self = .rail
        case .rentalCar: self = .rentalCar
        case .groundTransfer: self = .groundTransport
        case .parking, .cruiseOrFerry, .activity, .restaurant, .meeting, .note: return nil
        }
    }
}

enum LiveTravelFactKind: String, CaseIterable, Codable, Equatable, Sendable {
    case operationalStatus
    case cancellation
    case departureTime
    case arrivalTime
    case boardingTime
    case gate
    case checkInTime
    case checkOutTime
    case pickupTime
    case returnTime
    case transferTime
}

enum LiveTravelMilestone: String, CaseIterable, Codable, Equatable, Sendable {
    case checkInOpens
    case checkInDeadline
    case boarding
    case departure
    case arrival
    case pickup
    case returnAt
    case transferDeparture
    case transferArrival

    init?(_ itineraryKind: TravelItineraryMomentKind) {
        switch itineraryKind {
        case .checkInOpens: self = .checkInOpens
        case .checkInDeadline: self = .checkInDeadline
        case .boarding: self = .boarding
        case .departure: self = .departure
        case .arrival: self = .arrival
        case .pickup: self = .pickup
        case .returnAt: self = .returnAt
        case .transferDeparture: self = .transferDeparture
        case .transferArrival: self = .transferArrival
        case .bagDropDeadline, .checkOut, .gateReady, .stationArrival, .minimumChangeComplete, .start, .end: return nil
        }
    }
}

enum LiveTravelUpdateState: String, CaseIterable, Codable, Equatable, Sendable {
    case current
    case changed
    case cancelled
    case stale
    case unavailable
    case unsupported
    case rejected
    case uncertain
    case recovered
}

enum SpecialistTravelOperation: String, Codable, Equatable, Sendable {
    case viewStatus
    case manageReservation
}

struct LiveTravelProviderCoverage: Codable, Equatable, Sendable {
    let segmentKind: LiveTravelSegmentKind
    let factKinds: Set<LiveTravelFactKind>
    let milestones: Set<LiveTravelMilestone>

    init(segmentKind: LiveTravelSegmentKind, factKinds: Set<LiveTravelFactKind>, milestones: Set<LiveTravelMilestone>) throws {
        guard !factKinds.isEmpty || !milestones.isEmpty else { throw LiveTravelProviderContractError.emptyCoverage(segmentKind) }
        guard factKinds.isSubset(of: LiveTravelProviderContract.allowedFacts[segmentKind, default: []]),
              milestones.isSubset(of: LiveTravelProviderContract.allowedMilestones[segmentKind, default: []]) else {
            throw LiveTravelProviderContractError.invalidSemanticCoverage(segmentKind)
        }
        self.segmentKind = segmentKind
        self.factKinds = factKinds
        self.milestones = milestones
    }

    func supports(_ fact: LiveTravelFactKind) -> Bool { factKinds.contains(fact) }
    func supports(_ milestone: LiveTravelMilestone) -> Bool { milestones.contains(milestone) }
}

/// Provider identity is explicit and versioned. A catalog entry can cover only
/// part of a trip; absence is represented as unsupported, never guessed.
struct LiveTravelProviderIdentity: Codable, Equatable, Sendable {
    let providerID: String
    let catalogVersion: String
    let coverage: [LiveTravelProviderCoverage]
    let supportedHandoffOperations: Set<SpecialistTravelOperation>

    init(providerID: String, catalogVersion: String, coverage: [LiveTravelProviderCoverage], supportedHandoffOperations: Set<SpecialistTravelOperation> = []) throws {
        guard LiveTravelProviderContract.isPresent(providerID), LiveTravelProviderContract.isPresent(catalogVersion) else {
            throw LiveTravelProviderContractError.malformedProvider
        }
        var kinds = Set<LiveTravelSegmentKind>()
        guard coverage.allSatisfy({ kinds.insert($0.segmentKind).inserted }) else {
            throw LiveTravelProviderContractError.duplicateCoverage
        }
        self.providerID = providerID
        self.catalogVersion = catalogVersion
        self.coverage = coverage
        self.supportedHandoffOperations = supportedHandoffOperations
    }

    func coverage(for kind: LiveTravelSegmentKind) -> LiveTravelProviderCoverage? {
        coverage.first { $0.segmentKind == kind }
    }
}

/// Exact segment and source lineage, constructed from an already-reviewed
/// itinerary segment. No title, confirmation, or route matching is available.
struct LiveTravelTarget: Codable, Equatable, Sendable {
    let segmentID: UUID
    let segmentKind: LiveTravelSegmentKind
    let providerID: String
    let occurrence: TravelItineraryOccurrence
    let sourceEvidence: Set<LiveTravelSourceEvidenceBinding>

    init(segment: TravelItinerarySegment, providerID: String) throws {
        guard let segmentKind = LiveTravelSegmentKind(segment.kind) else {
            throw LiveTravelProviderContractError.unsupportedSegment(segment.kind)
        }
        guard LiveTravelProviderContract.isPresent(providerID) else {
            throw LiveTravelProviderContractError.malformedProvider
        }
        try self.init(
            segmentID: segment.id,
            segmentKind: segmentKind,
            providerID: providerID,
            occurrence: segment.occurrence,
            sourceEvidence: Set(segment.sourceEvidence.map {
                LiveTravelSourceEvidenceBinding(id: $0.id, sourceID: $0.sourceID, version: $0.version)
            })
        )
    }

    init(segmentID: UUID, segmentKind: LiveTravelSegmentKind, providerID: String, occurrence: TravelItineraryOccurrence, sourceEvidence: Set<LiveTravelSourceEvidenceBinding>) throws {
        guard LiveTravelProviderContract.isPresent(providerID),
              !sourceEvidence.isEmpty,
              sourceEvidence.allSatisfy({ LiveTravelProviderContract.isPresent($0.id) && LiveTravelProviderContract.isPresent($0.sourceID) && $0.sourceID == occurrence.sourceID }) else {
            throw LiveTravelProviderContractError.malformedTarget
        }
        self.segmentID = segmentID
        self.segmentKind = segmentKind
        self.providerID = providerID
        self.occurrence = occurrence
        self.sourceEvidence = sourceEvidence
    }

    var isWellFormed: Bool {
        LiveTravelProviderContract.isPresent(providerID)
            && LiveTravelProviderContract.isPresent(occurrence.sourceID)
            && LiveTravelProviderContract.isPresent(occurrence.sourceOccurrenceID)
            && LiveTravelProviderContract.isPresent(occurrence.version)
            && !sourceEvidence.isEmpty
    }
}

struct LiveTravelSourceEvidenceBinding: Codable, Equatable, Hashable, Sendable {
    let id: String
    let sourceID: String
    let version: String?

    init(id: String, sourceID: String, version: String?) {
        self.id = id
        self.sourceID = sourceID
        self.version = version
    }
}

struct LiveTravelFieldEvidence: Codable, Equatable, Sendable {
    let sourceEvidenceID: String
    let sourceID: String
    let sourceEvidenceVersion: String?
    let observedAt: Date

    init(sourceEvidenceID: String, sourceID: String, sourceEvidenceVersion: String?, observedAt: Date) throws {
        guard LiveTravelProviderContract.isPresent(sourceEvidenceID), LiveTravelProviderContract.isPresent(sourceID) else {
            throw LiveTravelProviderContractError.malformedFieldEvidence
        }
        self.sourceEvidenceID = sourceEvidenceID
        self.sourceID = sourceID
        self.sourceEvidenceVersion = sourceEvidenceVersion
        self.observedAt = observedAt
    }

    var sourceBinding: LiveTravelSourceEvidenceBinding {
        .init(id: sourceEvidenceID, sourceID: sourceID, version: sourceEvidenceVersion)
    }
}

struct LiveTravelFreshnessPolicy: Codable, Equatable, Sendable {
    static let v1 = LiveTravelFreshnessPolicy(version: "1", maximumObservationAge: 900, maximumLifetime: 900)

    let version: String
    let maximumObservationAge: TimeInterval
    let maximumLifetime: TimeInterval

    init(version: String, maximumObservationAge: TimeInterval, maximumLifetime: TimeInterval) {
        self.version = version
        self.maximumObservationAge = maximumObservationAge
        self.maximumLifetime = maximumLifetime
    }

    func derivesStale(for response: UntrustedLiveTravelResponse, now: Date) -> Bool? {
        guard version == "1", maximumObservationAge > 0, maximumLifetime > 0,
              response.observedAt <= response.retrievedAt,
              response.retrievedAt <= now,
              response.expiresAt > response.retrievedAt,
              response.expiresAt <= response.retrievedAt.addingTimeInterval(maximumLifetime) else { return nil }
        return now >= response.expiresAt || now.timeIntervalSince(response.observedAt) > maximumObservationAge
    }
}

struct LiveTravelFact: Codable, Equatable, Sendable {
    let kind: LiveTravelFactKind
    let value: String
    let milestone: LiveTravelMilestone?
    let evidence: LiveTravelFieldEvidence

    init(kind: LiveTravelFactKind, value: String, milestone: LiveTravelMilestone? = nil, evidence: LiveTravelFieldEvidence) throws {
        guard LiveTravelProviderContract.isPresent(value) else { throw LiveTravelProviderContractError.malformedFact }
        self.kind = kind
        self.value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        self.milestone = milestone
        self.evidence = evidence
    }
}

/// An untrusted fixture or eventual adapter response. Validation creates a
/// reviewable projection only; it never changes the itinerary or provider.
struct UntrustedLiveTravelResponse: Codable, Equatable, Sendable {
    let schemaVersion: String
    let responseID: String
    let provider: LiveTravelProviderIdentity
    let target: LiveTravelTarget
    let targetVersion: String
    let state: LiveTravelUpdateState
    let facts: [LiveTravelFact]
    let observedAt: Date
    let retrievedAt: Date
    let expiresAt: Date
    let replacesResponseID: String?

    init(
        schemaVersion: String = LiveTravelProviderContract.schemaVersion,
        responseID: String,
        provider: LiveTravelProviderIdentity,
        target: LiveTravelTarget,
        targetVersion: String,
        state: LiveTravelUpdateState,
        facts: [LiveTravelFact] = [],
        observedAt: Date,
        retrievedAt: Date,
        expiresAt: Date,
        replacesResponseID: String? = nil
    ) throws {
        guard schemaVersion == LiveTravelProviderContract.schemaVersion,
              LiveTravelProviderContract.isPresent(responseID),
              LiveTravelProviderContract.isPresent(targetVersion),
              target.isWellFormed,
              observedAt <= retrievedAt,
              retrievedAt < expiresAt else { throw LiveTravelProviderContractError.malformedResponse }
        if let replacesResponseID {
            guard LiveTravelProviderContract.isPresent(replacesResponseID), replacesResponseID != responseID else {
                throw LiveTravelProviderContractError.invalidCorrectionLineage
            }
        }
        self.schemaVersion = schemaVersion
        self.responseID = responseID
        self.provider = provider
        self.target = target
        self.targetVersion = targetVersion
        self.state = state
        self.facts = facts
        self.observedAt = observedAt
        self.retrievedAt = retrievedAt
        self.expiresAt = expiresAt
        self.replacesResponseID = replacesResponseID
    }
}

enum LiveTravelReviewResult: Equatable, Sendable {
    case current(UntrustedLiveTravelResponse)
    case changed(UntrustedLiveTravelResponse)
    case cancelled(UntrustedLiveTravelResponse)
    case stale(lastReviewed: UntrustedLiveTravelResponse?)
    case unavailable(lastReviewed: UntrustedLiveTravelResponse?)
    case unsupported
    case rejected
    case uncertain
    case recovered(UntrustedLiveTravelResponse)
    case replay
    case collision
}

enum LiveTravelFixtureValidator {
    /// Fixture inputs remain untrusted even when structurally valid.
    static func review(
        _ response: UntrustedLiveTravelResponse,
        for exactTarget: LiveTravelTarget,
        now: Date,
        lastReviewed: UntrustedLiveTravelResponse? = nil
    ) -> LiveTravelReviewResult {
        guard response.schemaVersion == LiveTravelProviderContract.schemaVersion,
              response.target == exactTarget,
              response.provider.providerID == exactTarget.providerID,
              response.targetVersion == exactTarget.occurrence.version,
              response.observedAt <= response.retrievedAt else { return .rejected }
        guard response.provider.coverage(for: exactTarget.segmentKind) != nil else { return .unsupported }
        guard let isStale = LiveTravelFreshnessPolicy.v1.derivesStale(for: response, now: now) else { return .rejected }
        if response.replacesResponseID != nil, lastReviewed == nil { return .rejected }
        if let lastReviewed, response.replacesResponseID != nil,
           (response.replacesResponseID != lastReviewed.responseID
            || response.provider.providerID != lastReviewed.provider.providerID
            || response.target.segmentID != lastReviewed.target.segmentID
            || response.target.occurrence != lastReviewed.target.occurrence
            || response.target.sourceEvidence != lastReviewed.target.sourceEvidence
            || response.targetVersion != lastReviewed.targetVersion) {
            return .rejected
        }
        if let lastReviewed, lastReviewed.responseID == response.responseID {
            return lastReviewed == response ? .replay : .collision
        }
        let hasExpiredFieldEvidence = response.facts.contains { $0.evidence.observedAt < response.observedAt }
        guard response.facts.allSatisfy({ fact in
            guard let coverage = response.provider.coverage(for: exactTarget.segmentKind),
                  coverage.supports(fact.kind),
                  exactTarget.sourceEvidence.contains(fact.evidence.sourceBinding),
                  fact.evidence.observedAt <= response.retrievedAt else { return false }
            return fact.milestone.map(coverage.supports) ?? true
        }) else { return .rejected }

        if isStale || hasExpiredFieldEvidence { return .stale(lastReviewed: lastReviewed) }
        if let lastReviewed, lastReviewed.target.sourceEvidence != exactTarget.sourceEvidence, response.state == .current {
            return .changed(response)
        }
        switch response.state {
        case .current: return .current(response)
        case .changed: return .changed(response)
        case .cancelled: return .cancelled(response)
        case .stale: return .stale(lastReviewed: lastReviewed)
        case .unavailable: return .unavailable(lastReviewed: lastReviewed)
        case .unsupported: return .unsupported
        case .rejected: return .rejected
        case .uncertain: return .uncertain
        case .recovered: return .recovered(response)
        }
    }
}

/// The URL must come from the exact reviewed input or catalog validation. No
/// URL composition API exists, so confirmation numbers cannot become links.
struct SpecialistTravelHandoff: Codable, Equatable, Sendable {
    let providerID: String
    let catalogVersion: String
    let target: LiveTravelTarget
    let operation: SpecialistTravelOperation
    let suppliedURL: URL
    let validatedAt: Date
    let validThrough: Date

    init(provider: LiveTravelProviderIdentity, target: LiveTravelTarget, operation: SpecialistTravelOperation, suppliedURL: URL, validatedAt: Date, validThrough: Date, now: Date) throws {
        guard suppliedURL.scheme?.lowercased() == "https", suppliedURL.host != nil,
              provider.providerID == target.providerID,
              provider.supportedHandoffOperations.contains(operation),
              target.isWellFormed, validatedAt <= now, validThrough > validatedAt else {
            throw LiveTravelProviderContractError.invalidHandoff
        }
        self.providerID = provider.providerID
        self.catalogVersion = provider.catalogVersion
        self.target = target
        self.operation = operation
        self.suppliedURL = suppliedURL
        self.validatedAt = validatedAt
        self.validThrough = validThrough
    }

    func isCurrent(at now: Date) -> Bool {
        suppliedURL.scheme?.lowercased() == "https" && suppliedURL.host != nil && now >= validatedAt && now < validThrough
    }
}

/// Production is deliberately unavailable. A future implementation must issue
/// this capability after selected-provider, credential, privacy/lifecycle,
/// cost, current-catalog, and exact-target checks succeed in one runtime seam.
struct LiveTravelRuntimeAuthority: Sendable {
    fileprivate init() {}
}

enum LiveTravelRuntimeBoundary {
    static func authority() -> LiveTravelRuntimeAuthority? { nil }

    static func handoffAvailability(for handoff: SpecialistTravelHandoff, now: Date) -> LiveTravelReviewResult {
        guard handoff.isCurrent(at: now) else { return .unavailable(lastReviewed: nil) }
        return .unavailable(lastReviewed: nil)
    }
}

enum LiveTravelProviderContractError: Error, Equatable {
    case malformedProvider
    case malformedTarget
    case duplicateCoverage
    case emptyCoverage(LiveTravelSegmentKind)
    case invalidSemanticCoverage(LiveTravelSegmentKind)
    case unsupportedSegment(TravelItinerarySegmentKind)
    case malformedFieldEvidence
    case malformedFact
    case malformedResponse
    case invalidCorrectionLineage
    case invalidHandoff
}
