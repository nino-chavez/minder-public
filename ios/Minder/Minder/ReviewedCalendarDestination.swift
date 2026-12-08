import CryptoKit
import Foundation
import SwiftData

/// A person-selected MapKit place for one immutable Calendar occurrence. The
/// source location text is reduced to a fingerprint; Calendar remains read-only.
@Model
final class ReviewedCalendarDestination {
    @Attribute(.unique) var occurrenceKey: String
    var sourceLocationFingerprint: String
    var name: String
    var displayAddress: String?
    var latitude: Double
    var longitude: Double
    var updatedAt: Date

    init(activity: ActivityOccurrence, destination: ExactDestination, updatedAt: Date = .now) {
        occurrenceKey = activity.id.occurrenceKey
        sourceLocationFingerprint = Self.fingerprint(for: activity.locationName)
        name = destination.name
        displayAddress = destination.displayAddress
        latitude = destination.latitude
        longitude = destination.longitude
        self.updatedAt = updatedAt
    }

    var destination: ExactDestination {
        .init(name: name, displayAddress: displayAddress, latitude: latitude, longitude: longitude)
    }

    static func fingerprint(for location: String?) -> String {
        let value = (location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let digest = SHA256.hash(data: Data(value.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// An immutable, persisted review value bound to one source occurrence and
/// the source location text that was present when the person selected it.
/// It carries no Calendar authority; callers must still validate it against
/// the raw occurrence they are about to present.
struct ReviewedCalendarDestinationBinding: Equatable, Sendable {
    let occurrenceKey: String
    let sourceLocationFingerprint: String
    let destination: ExactDestination

    init?(persistedReview: ReviewedCalendarDestination, for occurrence: ActivityOccurrence) {
        guard persistedReview.occurrenceKey == occurrence.id.occurrenceKey,
              persistedReview.sourceLocationFingerprint == ReviewedCalendarDestination.fingerprint(for: occurrence.locationName) else {
            return nil
        }
        occurrenceKey = persistedReview.occurrenceKey
        sourceLocationFingerprint = persistedReview.sourceLocationFingerprint
        destination = persistedReview.destination
    }

    func matches(_ occurrence: ActivityOccurrence) -> Bool {
        occurrenceKey == occurrence.id.occurrenceKey
            && sourceLocationFingerprint == ReviewedCalendarDestination.fingerprint(for: occurrence.locationName)
    }
}

@MainActor
enum ReviewedCalendarDestinationStore {
    static func destination(for activity: ActivityOccurrence, in context: ModelContext) throws -> ExactDestination? {
        guard activity.exactDestination == nil else { return activity.exactDestination }
        let fingerprint = ReviewedCalendarDestination.fingerprint(for: activity.locationName)
        return try context.fetch(FetchDescriptor<ReviewedCalendarDestination>())
            .first { $0.occurrenceKey == activity.id.occurrenceKey && $0.sourceLocationFingerprint == fingerprint }
            .map(\.destination)
    }

    static func save(_ destination: ExactDestination, for activity: ActivityOccurrence, in context: ModelContext) throws {
        guard activity.exactDestination == nil else { return }
        let existing = try context.fetch(FetchDescriptor<ReviewedCalendarDestination>())
            .first { $0.occurrenceKey == activity.id.occurrenceKey }
        let record = existing ?? ReviewedCalendarDestination(activity: activity, destination: destination)
        if existing == nil { context.insert(record) }
        record.sourceLocationFingerprint = ReviewedCalendarDestination.fingerprint(for: activity.locationName)
        record.name = destination.name
        record.displayAddress = destination.displayAddress
        record.latitude = destination.latitude
        record.longitude = destination.longitude
        record.updatedAt = .now
        try context.save()
    }
}
