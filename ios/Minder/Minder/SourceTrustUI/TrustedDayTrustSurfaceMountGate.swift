import Foundation

/// The sole future mount decision for the Trusted Day source-status surface.
///
/// It only validates already-owned immutable inputs. It does not refresh,
/// project, persist, or otherwise change source or day-view state.
struct TrustedDayTrustSurfaceMountGate {
    static func presentation(
        flags: TrustedDayFeatureFlags,
        projection: TrustedProjection?,
        dayViewStore: DayViewStore,
        now: Date
    ) -> TrustedDayTrustStatusPresentation? {
        guard flags.sourceSnapshotsEnabled,
              flags.sourceHealthEnabled,
              flags.dayViewsEnabled,
              flags.trustedProjectionEnabled else {
            return nil
        }

        return TrustedDayTrustStatusPresentation.make(
            projection: projection,
            dayViewStore: dayViewStore,
            now: now
        )
    }
}
