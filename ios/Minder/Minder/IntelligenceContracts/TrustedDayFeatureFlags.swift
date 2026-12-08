import Foundation

/// Inert by default. Runtime composition may read an individual flag, but every
/// default preserves the existing app path until a fully bound input is supplied.
public struct TrustedDayFeatureFlags: Codable, Equatable, Sendable {
    public var sourceSnapshotsEnabled: Bool
    public var sourceHealthEnabled: Bool
    public var relationshipReviewEnabled: Bool
    public var dayViewsEnabled: Bool
    public var trustedProjectionEnabled: Bool
    public var travelReadinessEnabled: Bool
    public var onDeviceUnderstandingEnabled: Bool
    public var reviewExperienceEnabled: Bool
    public var proactiveInsightsEnabled: Bool
    public var remindersReadAdapterEnabled: Bool
    public var systemSurfacesEnabled: Bool

    public init(
        sourceSnapshotsEnabled: Bool = false,
        sourceHealthEnabled: Bool = false,
        relationshipReviewEnabled: Bool = false,
        dayViewsEnabled: Bool = false,
        trustedProjectionEnabled: Bool = false,
        travelReadinessEnabled: Bool = false,
        onDeviceUnderstandingEnabled: Bool = false,
        reviewExperienceEnabled: Bool = false,
        proactiveInsightsEnabled: Bool = false,
        remindersReadAdapterEnabled: Bool = false,
        systemSurfacesEnabled: Bool = false
    ) {
        self.sourceSnapshotsEnabled = sourceSnapshotsEnabled
        self.sourceHealthEnabled = sourceHealthEnabled
        self.relationshipReviewEnabled = relationshipReviewEnabled
        self.dayViewsEnabled = dayViewsEnabled
        self.trustedProjectionEnabled = trustedProjectionEnabled
        self.travelReadinessEnabled = travelReadinessEnabled
        self.onDeviceUnderstandingEnabled = onDeviceUnderstandingEnabled
        self.reviewExperienceEnabled = reviewExperienceEnabled
        self.proactiveInsightsEnabled = proactiveInsightsEnabled
        self.remindersReadAdapterEnabled = remindersReadAdapterEnabled
        self.systemSurfacesEnabled = systemSurfacesEnabled
    }

    /// The read-only Calendar trust wedge. It deliberately excludes planning,
    /// relationships, travel, reminders, providers, and every action lane.
    public static let calendarTrustMount = TrustedDayFeatureFlags(
        sourceSnapshotsEnabled: true,
        sourceHealthEnabled: true,
        dayViewsEnabled: true,
        trustedProjectionEnabled: true,
        systemSurfacesEnabled: true
    )
}
