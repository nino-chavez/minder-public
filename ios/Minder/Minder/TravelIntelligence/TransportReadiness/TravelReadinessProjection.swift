import Foundation

/// The travel families that can be shown together without claiming that Minder
/// can contact, change, or merge the underlying reservation providers.
enum TravelReadinessCategory: String, CaseIterable, Equatable, Sendable {
    case flight
    case lodging
    case rail
    case rentalCar
    case groundTransport

    init?(_ kind: TravelItinerarySegmentKind) {
        switch kind {
        case .flight: self = .flight
        case .lodging: self = .lodging
        case .rail: self = .rail
        case .rentalCar: self = .rentalCar
        case .groundTransfer: self = .groundTransport
        case .parking, .cruiseOrFerry, .activity, .restaurant, .meeting, .note: return nil
        }
    }
}

/// A visible reason that an automated readiness value was not used. These are
/// intentionally presentation-safe states, not instructions to write a source.
enum TravelReadinessFallbackReason: Hashable, Sendable {
    case unsupportedTravelCategory
    case changedSource
    case conflictingSource
    case staleSource
    case unavailableSource
    case noReviewedTransport
    case transportEvidenceChanged
    case transportUnavailable
    case transportBindingRevoked
    case transportReplay
    case transportCorrection
    case transportCollision
    case providerUnavailable
    case weatherUnavailable(WeatherPreparationAvailability)
}

struct TravelReadinessProjection: Equatable, Sendable {
    let category: TravelReadinessCategory
    let segmentID: UUID
    let sourceEvidenceIDs: Set<String>
    let reviewedTransportRequestID: String?
    let transportMode: TransportMode?
    /// A leave-by value is present only when the reviewed TD-62 snapshot has a
    /// complete route and a controlling airport/connection milestone. The
    /// snapshot already treats boarding, security, check-in, terminal transfer,
    /// parking, and departure as separate values.
    let leaveBy: Date?
    let controllingMilestone: TransportMilestone?
    let weather: WeatherPreparationOutcome
}

enum TravelReadinessProjectionOutcome: Equatable, Sendable {
    case ready(TravelReadinessProjection)
    case manualFallback(category: TravelReadinessCategory?, reasons: Set<TravelReadinessFallbackReason>)
}

/// Exact binding from a reviewed TD-62 snapshot to one itinerary segment. A
/// matching title, carrier, hotel, route, or clock time is never sufficient.
struct ReviewedTransportTravelBinding: Equatable, Sendable {
    fileprivate let bindingID: UUID
    fileprivate let segmentID: UUID
    fileprivate let occurrence: TravelItineraryOccurrence
    fileprivate let sourceEvidenceIDs: Set<String>
    fileprivate let transportRequestID: String
    fileprivate let transportGeneratedAt: Date
    fileprivate let bindingAuthority: UUID
    fileprivate let generation: Int
}

/// Owns the binding issuer identity and its active sealed records. It is local
/// state only: it cannot fetch a route, alter a calendar, or call a provider.
final class ReviewedTransportTravelBindingLedger: @unchecked Sendable {
    fileprivate struct Record: Equatable {
        let binding: ReviewedTransportTravelBinding
    }

    fileprivate struct State {
        let authority: UUID
        let generation: Int
        let record: Record?
        let requestSeen: Bool
    }

    private let lock = NSLock()
    private let authority = UUID()
    private var generation = 0
    private var records: [UUID: Record] = [:]
    private var seenRequests = Set<String>()

    fileprivate func issueFixture(segment: TravelItinerarySegment, snapshot: TransportReadinessSnapshot) -> ReviewedTransportTravelBinding? {
        lock.lock(); defer { lock.unlock() }
        guard !seenRequests.contains(snapshot.requestID) else { return nil }
        let binding = ReviewedTransportTravelBinding(
            bindingID: UUID(),
            segmentID: segment.id,
            occurrence: segment.occurrence,
            sourceEvidenceIDs: Set(segment.sourceEvidence.map(\.id)),
            transportRequestID: snapshot.requestID,
            transportGeneratedAt: snapshot.generatedAt,
            bindingAuthority: authority,
            generation: generation
        )
        records[binding.bindingID] = .init(binding: binding)
        seenRequests.insert(snapshot.requestID)
        return binding
    }

    fileprivate func revokeFixture(_ binding: ReviewedTransportTravelBinding) {
        lock.lock(); defer { lock.unlock() }
        records.removeValue(forKey: binding.bindingID)
    }

    fileprivate func markFixtureRequestSeen(_ requestID: String) {
        lock.lock(); defer { lock.unlock() }
        seenRequests.insert(requestID)
    }

    fileprivate func invalidateFixtureGeneration() {
        lock.lock(); defer { lock.unlock() }
        generation += 1
        records.removeAll()
    }

    fileprivate func state(for binding: ReviewedTransportTravelBinding) -> State {
        lock.lock(); defer { lock.unlock() }
        return .init(authority: authority, generation: generation, record: records[binding.bindingID], requestSeen: seenRequests.contains(binding.transportRequestID))
    }

    fileprivate func hasSeenRequest(_ requestID: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return seenRequests.contains(requestID)
    }
}

/// There is deliberately no Release issuer. Central composition must provide a
/// reviewed local binding before a TD-62 route can affect an itinerary card.
enum ReviewedTransportTravelBindingAuthority {
    static func currentAuthority() -> UUID? { nil }

    #if DEBUG
    static func issueFixture(
        segment: TravelItinerarySegment,
        snapshot: TransportReadinessSnapshot,
        into ledger: ReviewedTransportTravelBindingLedger
    ) -> ReviewedTransportTravelBinding? {
        ledger.issueFixture(segment: segment, snapshot: snapshot)
    }

    static func revokeFixture(
        _ binding: ReviewedTransportTravelBinding,
        from ledger: ReviewedTransportTravelBindingLedger
    ) {
        ledger.revokeFixture(binding)
    }

    static func substituteFixtureAuthority(
        _ binding: ReviewedTransportTravelBinding
    ) -> ReviewedTransportTravelBinding {
        .init(
            bindingID: binding.bindingID,
            segmentID: binding.segmentID,
            occurrence: binding.occurrence,
            sourceEvidenceIDs: binding.sourceEvidenceIDs,
            transportRequestID: binding.transportRequestID,
            transportGeneratedAt: binding.transportGeneratedAt,
            bindingAuthority: UUID(),
            generation: binding.generation
        )
    }

    static func markFixtureRequestSeen(
        _ requestID: String,
        in ledger: ReviewedTransportTravelBindingLedger
    ) {
        ledger.markFixtureRequestSeen(requestID)
    }

    static func invalidateFixtureGeneration(in ledger: ReviewedTransportTravelBindingLedger) {
        ledger.invalidateFixtureGeneration()
    }
    #endif
}

/// Read-only composition across current itinerary evidence, a TD-62 snapshot,
/// and weather preparation. It never fetches a provider, requests permissions,
/// writes a calendar, or executes a reservation action.
struct TravelReadinessProjectionResolver: Sendable {
    func resolve(
        segment: TravelItinerarySegment,
        transportSnapshot: TransportReadinessSnapshot?,
        transportLedger: TransportReadinessLedger?,
        transportBinding: ReviewedTransportTravelBinding?,
        transportBindingLedger: ReviewedTransportTravelBindingLedger?,
        weather: WeatherPreparationOutcome,
        clock: TransportReadinessClock
    ) -> TravelReadinessProjectionOutcome {
        guard let category = TravelReadinessCategory(segment.kind) else {
            return .manualFallback(category: nil, reasons: [.unsupportedTravelCategory])
        }

        let weatherReasons = weatherFallbackReasons(for: weather)
        let sourceReasons = sourceFallbackReasons(for: segment)
        guard sourceReasons.isEmpty else {
            return .manualFallback(category: category, reasons: sourceReasons.union(weatherReasons))
        }

        guard let transportSnapshot, let transportLedger, let transportBinding, let transportBindingLedger else {
            return .manualFallback(category: category, reasons: Set([.noReviewedTransport]).union(weatherReasons))
        }
        switch bindingValidity(segment: segment, snapshot: transportSnapshot, binding: transportBinding, bindingLedger: transportBindingLedger) {
        case .current:
            break
        case .evidenceChanged:
            return .manualFallback(category: category, reasons: Set([.transportEvidenceChanged]).union(weatherReasons))
        case .revoked:
            return .manualFallback(category: category, reasons: Set([.transportBindingRevoked]).union(weatherReasons))
        case .replay:
            return .manualFallback(category: category, reasons: Set([.transportReplay]).union(weatherReasons))
        case .correction:
            return .manualFallback(category: category, reasons: Set([.transportCorrection]).union(weatherReasons))
        case .collision:
            return .manualFallback(category: category, reasons: Set([.transportCollision]).union(weatherReasons))
        }
        guard TransportReadinessAuthority.usable(transportSnapshot, in: transportLedger, clock: clock) else {
            return .manualFallback(category: category, reasons: Set([.transportUnavailable]).union(weatherReasons))
        }

        return .ready(.init(
            category: category,
            segmentID: segment.id,
            sourceEvidenceIDs: Set(segment.sourceEvidence.map(\.id)),
            reviewedTransportRequestID: transportSnapshot.requestID,
            transportMode: transportSnapshot.mode,
            leaveBy: transportSnapshot.leaveBy,
            controllingMilestone: transportSnapshot.controllingMilestone,
            weather: weather
        ))
    }

    private func sourceFallbackReasons(for segment: TravelItinerarySegment) -> Set<TravelReadinessFallbackReason> {
        switch (segment.status, segment.reviewState, segment.availability) {
        case (.changed, _, _): [.changedSource]
        case (_, .conflicting, _): [.conflictingSource]
        case (_, .stale, _): [.staleSource]
        case (_, _, .offline), (_, _, .unavailable): [.unavailableSource]
        case (.cancelled, _, _): [.unavailableSource]
        case (_, .unsupported, _): [.unavailableSource]
        case (.scheduled, .current, .available): []
        }
    }

    private func weatherFallbackReasons(for weather: WeatherPreparationOutcome) -> Set<TravelReadinessFallbackReason> {
        guard case let .unavailable(availability) = weather else { return [] }
        guard availability != .available else { return [] }
        // Weather is optional preparation context. Its absence is visible but
        // does not erase a separately reviewed route or itinerary fact.
        return [.weatherUnavailable(availability)]
    }

    private enum BindingValidity {
        case current
        case evidenceChanged
        case revoked
        case replay
        case correction
        case collision
    }

    private func bindingValidity(
        segment: TravelItinerarySegment,
        snapshot: TransportReadinessSnapshot,
        binding: ReviewedTransportTravelBinding,
        bindingLedger: ReviewedTransportTravelBindingLedger
    ) -> BindingValidity {
        let bindingState = bindingLedger.state(for: binding)
        guard binding.bindingAuthority == bindingState.authority,
              binding.generation == bindingState.generation else {
            return .collision
        }
        guard let record = bindingState.record else {
            return bindingState.requestSeen ? .revoked : .collision
        }
        guard record.binding == binding else { return .collision }
        guard binding.segmentID == segment.id,
              binding.occurrence == segment.occurrence,
              binding.sourceEvidenceIDs == Set(segment.sourceEvidence.map(\.id)) else {
            return .evidenceChanged
        }
        guard binding.transportRequestID == snapshot.requestID,
              binding.transportGeneratedAt == snapshot.generatedAt else {
            return bindingLedger.hasSeenRequest(snapshot.requestID) ? .replay : .collision
        }
        return snapshot.correctionOfRequestID == nil ? .current : .correction
    }
}

/// The live provider client is intentionally unavailable until a selected,
/// configured provider is introduced by a separate authority-owned mount.
enum LiveTravelProviderRuntimeBoundary {
    static func selectedProvider() -> LiveTravelProviderIdentity? { nil }
}
