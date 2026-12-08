import Foundation
import SwiftData

/// A local itinerary aggregate. Its child IDs are a projection only; segment
/// identity remains stable when schedule ordering changes.
@Model
final class Trip {
    @Attribute(.unique) var id: UUID
    var title: String
    var segmentIDs: [UUID]
    var createdAt: Date
    var updatedAt: Date
    var version: Int

    init(
        id: UUID = UUID(),
        title: String,
        segmentIDs: [UUID] = [],
        createdAt: Date = .now,
        updatedAt: Date = .now,
        version: Int = 1
    ) {
        self.id = id
        self.title = title
        self.segmentIDs = segmentIDs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.version = version
    }
}
