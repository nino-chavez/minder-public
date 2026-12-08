import CryptoKit
import Foundation
import SwiftData

/// A person-selected origin for one immutable source occurrence. This is
/// deliberately independent of device location: routing is possible only when
/// the person has reviewed both endpoints for the exact source facts on screen.
@Model
final class ReviewedCalendarOrigin {
    @Attribute(.unique) var occurrenceKey: String
    var sourceLocationFingerprint: String
    var name: String
    var displayAddress: String?
    var latitude: Double
    var longitude: Double
    var updatedAt: Date

    init(activity: ActivityOccurrence, origin: ExactDestination, updatedAt: Date = .now) {
        occurrenceKey = activity.id.occurrenceKey
        sourceLocationFingerprint = ReviewedCalendarOrigin.fingerprint(for: activity.locationName)
        name = origin.name
        displayAddress = origin.displayAddress
        latitude = origin.latitude
        longitude = origin.longitude
        self.updatedAt = updatedAt
    }

    var origin: ExactDestination { .init(name: name, displayAddress: displayAddress, latitude: latitude, longitude: longitude) }

    static func fingerprint(for location: String?) -> String {
        let value = (location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Typed binding prevents a persisted origin being reused after an occurrence
/// or its source location changes.
struct ReviewedCalendarOriginBinding: Equatable, Sendable {
    let occurrenceKey: String
    let sourceLocationFingerprint: String
    let origin: ExactDestination

    init?(persistedReview: ReviewedCalendarOrigin, for occurrence: ActivityOccurrence) {
        guard persistedReview.occurrenceKey == occurrence.id.occurrenceKey,
              persistedReview.sourceLocationFingerprint == ReviewedCalendarOrigin.fingerprint(for: occurrence.locationName) else { return nil }
        occurrenceKey = persistedReview.occurrenceKey
        sourceLocationFingerprint = persistedReview.sourceLocationFingerprint
        origin = persistedReview.origin
    }

    func matches(_ occurrence: ActivityOccurrence) -> Bool {
        occurrenceKey == occurrence.id.occurrenceKey && sourceLocationFingerprint == ReviewedCalendarOrigin.fingerprint(for: occurrence.locationName)
    }
}

@MainActor
enum ReviewedCalendarOriginStore {
    static func origin(for activity: ActivityOccurrence, in context: ModelContext) throws -> ExactDestination? {
        let fingerprint = ReviewedCalendarOrigin.fingerprint(for: activity.locationName)
        return try context.fetch(FetchDescriptor<ReviewedCalendarOrigin>())
            .first { $0.occurrenceKey == activity.id.occurrenceKey && $0.sourceLocationFingerprint == fingerprint }
            .map(\.origin)
    }

    static func save(_ origin: ExactDestination, for activity: ActivityOccurrence, in context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<ReviewedCalendarOrigin>()).first { $0.occurrenceKey == activity.id.occurrenceKey }
        let record = existing ?? ReviewedCalendarOrigin(activity: activity, origin: origin)
        if existing == nil { context.insert(record) }
        record.sourceLocationFingerprint = ReviewedCalendarOrigin.fingerprint(for: activity.locationName)
        record.name = origin.name
        record.displayAddress = origin.displayAddress
        record.latitude = origin.latitude
        record.longitude = origin.longitude
        record.updatedAt = .now
        try context.save()
    }
}
