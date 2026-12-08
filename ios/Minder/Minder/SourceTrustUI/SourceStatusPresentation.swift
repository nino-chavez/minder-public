import Foundation

struct SourceStatusPresentation: Equatable {
    enum Kind: Equatable {
        case current
        case refreshing
        case partial
        case limited
        case noSources
    }

    let kind: Kind
    let title: String
    let detail: String
    let systemImage: String
    let recoveryRoute: SourceRecoveryRoute

    static func make(
        projection: TrustedProjection,
        activeViewName: String,
        privateFallbackLabel: String = "another configured source"
    ) -> SourceStatusPresentation {
        let statuses = projection.sourceStatuses
        // Snapshot identifiers and source scope identifiers intentionally have
        // different types. The projection's completeness is the authoritative
        // included-source answer; this UI never guesses membership from labels.

        if statuses.isEmpty {
            return SourceStatusPresentation(
                kind: .noSources,
                title: "No sources configured",
                detail: "Minder-owned items may still appear.",
                systemImage: "tray",
                recoveryRoute: .none
            )
        }
        if projection.viewCompleteness == .partial {
            let failed = statuses.first(where: {
                $0.completeness != .complete
                    || $0.permissionState != .authorized
                    || $0.refreshState != .current
                    || $0.issueReason != nil
            })
            // `TrustedProjection` deliberately does not identify which status
            // belongs to the active view. Naming the first degraded status here
            // could disclose an excluded source. Keep the status and recovery
            // generic until an included-membership contract explicitly permits
            // a source label and exact recovery route.
            return SourceStatusPresentation(
                kind: .partial,
                title: "Partial — a required source \(reasonText(failed))",
                detail: "This view may be missing commitments. The affected item count is unknown until the source returns.",
                systemImage: "exclamationmark.triangle",
                recoveryRoute: .none
            )
        }
        if projection.safetyCoverage == .limited {
            // The contract does not carry an explicit approval to reveal an
            // excluded source label or its exact recovery route. This must win
            // over a source-specific refreshing state until that policy exists.
            let label = privateFallbackLabel
            return SourceStatusPresentation(
                kind: .limited,
                title: "Conflict check limited — \(label)",
                detail: "\(activeViewName) is current. Minder cannot fully check it against every configured source.",
                systemImage: "exclamationmark.triangle",
                recoveryRoute: .none
            )
        }
        if let refreshing = statuses.first(where: { $0.refreshState == .refreshing }) {
            return SourceStatusPresentation(
                kind: .refreshing,
                title: "Refreshing \(refreshing.configuredScope.displayName)…",
                detail: "Today remains visible with its freshness label.",
                systemImage: "arrow.triangle.2.circlepath",
                recoveryRoute: refreshing.recoveryRoute
            )
        }
        return SourceStatusPresentation(
            kind: .current,
            title: "Sources current",
            detail: "\(activeViewName) has current source evidence.",
            systemImage: "checkmark.circle",
            recoveryRoute: .none
        )
    }

    private static func reasonText(_ status: ProjectedSourceStatus?) -> String {
        if status?.refreshState == .refreshing {
            return "is refreshing"
        }
        return switch status?.issueReason {
        case .permissionDenied: "access is off"
        case .permissionRevoked: "access was revoked"
        case .refreshFailed: "could not refresh"
        case .stale: "is out of date"
        case .removed: "is no longer configured"
        case .unsupported: "is not available on this device"
        case .unavailable, .none: "is unavailable"
        }
    }
}
