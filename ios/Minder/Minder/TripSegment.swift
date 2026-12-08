import Foundation
import SwiftData

enum TripSegmentKind: String, Codable, CaseIterable, Equatable {
    case flight
    case lodging
}

enum TripSegmentScheduleResolution: String, Codable, Equatable {
    case reviewed
}

/// Values selected in review. These are deliberately separate from parser
/// output, so an unreviewed date or timezone cannot become a scheduled segment.
struct TripSegmentDraft: Equatable {
    let title: String
    let kind: TripSegmentKind
    let startInstant: Date
    let endInstant: Date
    let startTimeZoneIdentifier: String
    let endTimeZoneIdentifier: String
    let reviewedStartWallTime: String
    let reviewedEndWallTime: String
    let provider: TravelProvider?
    let flightNumber: String?
    let originAirportCode: String?
    let destinationAirportCode: String?
    let propertyName: String?
    let lodgingAddress: String?
    let lodgingPhone: String?
    let sourceInputFingerprint: String
    let sourceReceivedAt: Date
    let exactSharedHTTPSURL: URL?
    let evidenceFields: [String]

    init(
        review: ManualTravelIntakeReview,
        title: String,
        startInstant: Date,
        endInstant: Date,
        startTimeZoneIdentifier: String,
        endTimeZoneIdentifier: String,
        reviewedStartWallTime: String,
        reviewedEndWallTime: String
    ) throws {
        guard endInstant > startInstant,
              TimeZone(identifier: startTimeZoneIdentifier) != nil,
              TimeZone(identifier: endTimeZoneIdentifier) != nil else {
            throw TripPersistenceError.unresolvedSchedule
        }

        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.startInstant = startInstant
        self.endInstant = endInstant
        self.startTimeZoneIdentifier = startTimeZoneIdentifier
        self.endTimeZoneIdentifier = endTimeZoneIdentifier
        self.reviewedStartWallTime = reviewedStartWallTime
        self.reviewedEndWallTime = reviewedEndWallTime
        provider = review.proposal.source.provider
        sourceInputFingerprint = review.sourceInputFingerprint
        sourceReceivedAt = review.receivedAt
        exactSharedHTTPSURL = review.proposal.source.sharedURL

        switch review.proposal.segment {
        case .flight(let flight):
            kind = .flight
            flightNumber = flight.flightNumber
            originAirportCode = flight.originAirportCode
            destinationAirportCode = flight.destinationAirportCode
            propertyName = nil
            lodgingAddress = nil
            lodgingPhone = nil
            evidenceFields = ["carrier", "flightNumber", "originAirportCode", "destinationAirportCode", "schedule"]
        case .lodging(let lodging):
            kind = .lodging
            flightNumber = nil
            originAirportCode = nil
            destinationAirportCode = nil
            propertyName = lodging.propertyName
            lodgingAddress = lodging.address
            lodgingPhone = lodging.phone
            evidenceFields = ["propertyName", "stayDates", "schedule"]
        }

        guard !self.title.isEmpty else { throw TripPersistenceError.missingTitle }
    }

    var dedupeIdentity: String {
        TripSegmentIdentity.dedupe(
            kind: kind,
            flightNumber: flightNumber,
            originAirportCode: originAirportCode,
            destinationAirportCode: destinationAirportCode,
            propertyName: propertyName,
            reviewedStartWallTime: reviewedStartWallTime
        )
    }

    var updateMatchIdentity: String {
        TripSegmentIdentity.updateMatch(
            kind: kind,
            flightNumber: flightNumber,
            originAirportCode: originAirportCode,
            destinationAirportCode: destinationAirportCode,
            propertyName: propertyName,
            reviewedStartWallTime: reviewedStartWallTime
        )
    }
}

@Model
final class TripSegment {
    @Attribute(.unique) var id: UUID
    var tripID: UUID
    var kindRaw: String
    var title: String
    var dedupeIdentity: String
    var startInstant: Date
    var endInstant: Date
    var startTimeZoneIdentifier: String
    var endTimeZoneIdentifier: String
    var reviewedStartWallTime: String
    var reviewedEndWallTime: String
    var scheduleResolutionRaw: String
    var providerRaw: String?
    var flightNumber: String?
    var originAirportCode: String?
    var destinationAirportCode: String?
    var propertyName: String?
    var lodgingAddress: String?
    var lodgingPhone: String?
    var sourceReferenceIDs: [UUID]
    var attentionRaw: String?
    var createdAt: Date
    var updatedAt: Date
    var version: Int

    init(
        id: UUID = UUID(),
        tripID: UUID,
        draft: TripSegmentDraft,
        sourceReferenceID: UUID,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.tripID = tripID
        kindRaw = draft.kind.rawValue
        title = draft.title
        dedupeIdentity = draft.dedupeIdentity
        startInstant = draft.startInstant
        endInstant = draft.endInstant
        startTimeZoneIdentifier = draft.startTimeZoneIdentifier
        endTimeZoneIdentifier = draft.endTimeZoneIdentifier
        reviewedStartWallTime = draft.reviewedStartWallTime
        reviewedEndWallTime = draft.reviewedEndWallTime
        scheduleResolutionRaw = TripSegmentScheduleResolution.reviewed.rawValue
        providerRaw = draft.provider?.rawValue
        flightNumber = draft.flightNumber
        originAirportCode = draft.originAirportCode
        destinationAirportCode = draft.destinationAirportCode
        propertyName = draft.propertyName
        lodgingAddress = draft.lodgingAddress
        lodgingPhone = draft.lodgingPhone
        sourceReferenceIDs = [sourceReferenceID]
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        version = 1
    }

    var kind: TripSegmentKind { TripSegmentKind(rawValue: kindRaw) ?? .flight }
    var provider: TravelProvider? { providerRaw.flatMap(TravelProvider.init(rawValue:)) }
    var scheduleResolution: TripSegmentScheduleResolution {
        TripSegmentScheduleResolution(rawValue: scheduleResolutionRaw) ?? .reviewed
    }
    var attention: ActivityAttention {
        get { ActivityAttention(rawValue: attentionRaw ?? "") ?? .priority }
        set { attentionRaw = newValue.rawValue }
    }

    var updateMatchIdentity: String {
        TripSegmentIdentity.updateMatch(
            kind: kind,
            flightNumber: flightNumber,
            originAirportCode: originAirportCode,
            destinationAirportCode: destinationAirportCode,
            propertyName: propertyName,
            reviewedStartWallTime: reviewedStartWallTime
        )
    }

    /// Recomputes the current source-independent identity instead of trusting
    /// the persisted value, which may have been created by the earlier
    /// provider-scoped identity format.
    var sourceIndependentDedupeIdentity: String {
        TripSegmentIdentity.dedupe(
            kind: kind,
            flightNumber: flightNumber,
            originAirportCode: originAirportCode,
            destinationAirportCode: destinationAirportCode,
            propertyName: propertyName,
            reviewedStartWallTime: reviewedStartWallTime
        )
    }
}

/// The exact state produced by a locally reviewed Trip attention change.
/// `version` is a monotonic token: it makes an A → B → A sequence stale even
/// when the visible attention value happens to match again.
struct TripSegmentAttentionSnapshot: Equatable {
    let segmentID: UUID
    let attention: ActivityAttention
    let version: Int
    let updatedAt: Date
}

struct TripSegmentAttentionMutationReceipt: Equatable {
    let previous: TripSegmentAttentionSnapshot
    let current: TripSegmentAttentionSnapshot
}

@MainActor
enum TripSegmentStore {
    typealias PersistOperation = @MainActor (ModelContext) throws -> Void

    /// Changes only the local Trip attention fields and returns both exact
    /// states. A failed save is rolled back before the error leaves this API,
    /// so it cannot leak into a later unrelated save.
    @discardableResult
    static func setAttentionWithReceipt(
        _ attention: ActivityAttention,
        for segment: TripSegment,
        in context: ModelContext,
        now: Date = .now,
        save: PersistOperation = { try $0.save() }
    ) throws -> TripSegmentAttentionMutationReceipt {
        let previous = snapshot(of: segment)
        segment.attention = attention
        segment.updatedAt = now
        segment.version += 1
        let current = snapshot(of: segment)

        do {
            try save(context)
            return .init(previous: previous, current: current)
        } catch {
            context.rollback()
            // SwiftData rollback restores persisted state. Reapply the exact
            // prior values as a defensive live-object repair, then clear the
            // repair from the pending transaction as well.
            apply(previous, to: segment)
            context.rollback()
            throw error
        }
    }

    /// Reverts only a receipt whose exact post-change state is still current.
    /// The undo is itself a new mutation, so its version remains monotonic.
    @discardableResult
    static func undo(
        _ receipt: TripSegmentAttentionMutationReceipt,
        for segment: TripSegment,
        in context: ModelContext,
        now: Date = .now,
        save: PersistOperation = { try $0.save() }
    ) throws -> Bool {
        guard snapshot(of: segment) == receipt.current else { return false }

        let beforeUndo = snapshot(of: segment)
        segment.attention = receipt.previous.attention
        segment.updatedAt = now
        segment.version += 1

        do {
            try save(context)
            return true
        } catch {
            context.rollback()
            apply(beforeUndo, to: segment)
            context.rollback()
            throw error
        }
    }

    static func snapshot(of segment: TripSegment) -> TripSegmentAttentionSnapshot {
        .init(
            segmentID: segment.id,
            attention: segment.attention,
            version: segment.version,
            updatedAt: segment.updatedAt
        )
    }

    private static func apply(_ snapshot: TripSegmentAttentionSnapshot, to segment: TripSegment) {
        guard segment.id == snapshot.segmentID else { return }
        segment.attention = snapshot.attention
        segment.version = snapshot.version
        segment.updatedAt = snapshot.updatedAt
    }
}

private enum TripSegmentIdentity {
    static func dedupe(
        kind: TripSegmentKind,
        flightNumber: String?,
        originAirportCode: String?,
        destinationAirportCode: String?,
        propertyName: String?,
        reviewedStartWallTime: String
    ) -> String {
        [
            updateMatch(
                kind: kind,
                flightNumber: flightNumber,
                originAirportCode: originAirportCode,
                destinationAirportCode: destinationAirportCode,
                propertyName: propertyName,
                reviewedStartWallTime: reviewedStartWallTime
            ),
            startWindow(reviewedStartWallTime),
        ].joined(separator: "|")
    }

    static func updateMatch(
        kind: TripSegmentKind,
        flightNumber: String?,
        originAirportCode: String?,
        destinationAirportCode: String?,
        propertyName: String?,
        reviewedStartWallTime: String
    ) -> String {
        let occurrenceDate = String(reviewedStartWallTime.prefix(10))
        switch kind {
        case .flight:
            return [
                kind.rawValue,
                normalized(flightNumber),
                normalized(originAirportCode),
                normalized(destinationAirportCode),
                occurrenceDate,
            ].joined(separator: "|")
        case .lodging:
            return [
                kind.rawValue,
                normalized(propertyName),
                occurrenceDate,
            ].joined(separator: "|")
        }
    }

    private static func startWindow(_ wallTime: String) -> String {
        let pieces = wallTime.split(separator: " ")
        guard pieces.count == 2,
              let hourText = pieces.last?.split(separator: ":").first,
              let hour = Int(hourText) else {
            return "window-unknown"
        }
        return "window-\(hour / 6)"
    }

    private static func normalized(_ value: String?) -> String {
        (value ?? "")
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
    }
}
