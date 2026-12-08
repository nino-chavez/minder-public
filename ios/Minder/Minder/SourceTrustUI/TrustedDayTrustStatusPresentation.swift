import Foundation

/// The trust surface has three possible input shapes:
/// 1. Let the view infer status from `DayViewStore` (smallest, but unsafe).
/// 2. Let each child validate its own projection (duplicates authority rules).
/// 3. Validate one immutable projection/store pair here, then render that result.
///
/// Shape 3 is intentionally chosen: it fails closed once, keeps the SwiftUI
/// surface presentation-only, and does not create another source authority.
struct TrustedDayTrustStatusPresentation: Equatable {
    enum Authority: Equatable {
        case unavailable
        case trusted
    }

    let authority: Authority
    let heading: String
    let summary: String
    let activeViewName: String?
    let includedSourceCount: Int?
    let excludedSourceCount: Int?
    /// The exact immutable snapshot that passed the authority checks below.
    /// Keeping it with the presentation prevents the surface from rendering a
    /// separately supplied, unvalidated projection.
    let projection: TrustedProjection?
    /// Derived only from the exact store that passed validation. The surface
    /// must not accept a second, potentially stale picker snapshot.
    let viewOptions: [DayViewSelectionPresentation]
    let sourceStatus: SourceStatusPresentation?
    let viewCompleteness: ViewCompleteness?
    let safetyCoverage: SafetyCoverage?
    let sourceStatuses: [ProjectedSourceStatus]
    let dayViews: [DayView]
    let conflicts: [PrivacySafeConflictDisclosure]

    static func make(
        projection: TrustedProjection?,
        dayViewStore: DayViewStore,
        now: Date
    ) -> TrustedDayTrustStatusPresentation {
        guard let projection,
              let activeView = dayViewStore.activeDayView,
              isValidAndBound(projection, to: activeView, in: dayViewStore, now: now) else {
            return unavailable
        }

        let status = sourceStatus(projection: projection, activeView: activeView, store: dayViewStore)
        return .init(
            authority: .trusted,
            heading: "Sources for \(activeView.name)",
            summary: summary(
                included: dayViewStore.includedSourceIDs.count,
                excluded: dayViewStore.excludedSourceCount,
                completeness: projection.viewCompleteness,
                safety: projection.safetyCoverage
            ),
            activeViewName: activeView.name,
            includedSourceCount: dayViewStore.includedSourceIDs.count,
            excludedSourceCount: dayViewStore.excludedSourceCount,
            projection: projection,
            viewOptions: DayViewSelectionPresentation.make(store: dayViewStore),
            sourceStatus: status,
            viewCompleteness: projection.viewCompleteness,
            safetyCoverage: projection.safetyCoverage,
            sourceStatuses: projection.sourceStatuses,
            dayViews: dayViewStore.dayViews,
            conflicts: projection.crossViewConflictDisclosures
        )
    }

    /// Routes are deliberately opaque here. The owner that supplied the route
    /// remains responsible for validating it before any recovery action occurs.
    static func forwardRecovery(
        _ route: SourceRecoveryRoute,
        to handler: (SourceRecoveryRoute) -> Void
    ) {
        handler(route)
    }

    private static let unavailable = TrustedDayTrustStatusPresentation(
        authority: .unavailable,
        heading: "Source status unavailable",
        summary: "Minder has not received a current trusted source status for this view.",
        activeViewName: nil,
        includedSourceCount: nil,
        excludedSourceCount: nil,
        projection: nil,
        viewOptions: [],
        sourceStatus: nil,
        viewCompleteness: nil,
        safetyCoverage: nil,
        sourceStatuses: [],
        dayViews: [],
        conflicts: []
    )

    private static func isValidAndBound(
        _ projection: TrustedProjection,
        to activeView: DayView,
        in store: DayViewStore,
        now: Date
    ) -> Bool {
        let configured = store.configuredSources
        let configuredIDs = configured.map(\.id)
        let statusIDs = projection.sourceStatuses.map(\.configuredScope.id)
        guard projection.contractVersion == .current,
              activeView.contractVersion == .current,
              (try? TrustedDayContractValidator.validate(activeView)) != nil,
              projection.dayViewID == activeView.id,
              projection.generatedAt <= now,
              projection.expiresAt.map({ $0 > now }) ?? true,
              Set(configuredIDs).count == configuredIDs.count,
              Set(statusIDs).count == statusIDs.count,
              statusIDs.count == configured.count,
              projection.excludedSourceCount == store.excludedSourceCount,
              Set(statusIDs) == Set(configuredIDs),
              Set(projection.includedSnapshotIDs).count == projection.includedSnapshotIDs.count,
              (try? TrustedDayContractValidator.validate(projection.affectedItemCount)) != nil,
              disclosuresAreBound(projection.crossViewConflictDisclosures) else {
            return false
        }

        let configuredByID = Dictionary(uniqueKeysWithValues: configured.map { ($0.id, $0) })
        guard projection.sourceStatuses.allSatisfy({ status in
            status.configuredScope.contractVersion == .current
                && configuredByID[status.configuredScope.id] == status.configuredScope
                && (!isUsable(status) || status.lastSuccessfulObservationAt != nil)
                && status.lastSuccessfulObservationAt.map {
                    $0 <= projection.generatedAt && $0 <= now
                } ?? true
        }) else {
            return false
        }

        let membershipIsBound = membership(of: activeView, isBoundTo: Set(configuredIDs))
        let includedStatuses = projection.sourceStatuses.filter {
            store.includedSourceIDs.contains($0.configuredScope.id)
        }
        let allCurrent = membershipIsBound && projection.sourceStatuses.allSatisfy(isUsable)
        let viewCurrent = membershipIsBound && includedStatuses.allSatisfy(isUsable)
        guard (projection.viewCompleteness == .current) == viewCurrent,
              (projection.safetyCoverage == .complete) == allCurrent else {
            return false
        }
        return true
    }

    private static func sourceStatus(
        projection: TrustedProjection,
        activeView: DayView,
        store: DayViewStore
    ) -> SourceStatusPresentation {
        let recoverableIncluded = projection.sourceStatuses.filter {
            store.includedSourceIDs.contains($0.configuredScope.id)
                && !isUsable($0)
                && $0.recoveryRoute.kind != .none
        }
        guard recoverableIncluded.count == 1, let source = recoverableIncluded.first else {
            return SourceStatusPresentation.make(projection: projection, activeViewName: activeView.name)
        }
        if source.refreshState == .refreshing {
            return .init(
                kind: .refreshing,
                title: "Refreshing \(source.configuredScope.displayName)…",
                detail: "\(source.configuredScope.displayName) is refreshing. Today may be incomplete until it returns.",
                systemImage: "arrow.triangle.2.circlepath",
                recoveryRoute: source.recoveryRoute
            )
        }
        let copy = recoveryCopy(for: source)
        return .init(
            kind: .partial,
            title: "Partial — \(copy.title)",
            detail: "\(copy.sentence) This view may be missing commitments.",
            systemImage: "exclamationmark.triangle",
            recoveryRoute: source.recoveryRoute
        )
    }

    private static func recoveryCopy(for source: ProjectedSourceStatus) -> (title: String, sentence: String) {
        let name = source.configuredScope.displayName
        return switch source.issueReason {
        case .permissionDenied: ("\(name) access is off", "\(name) access is off.")
        case .permissionRevoked: ("\(name) access was revoked", "\(name) access was revoked.")
        case .refreshFailed: ("\(name) could not refresh", "\(name) could not refresh.")
        case .stale: ("\(name) is out of date", "\(name) is out of date.")
        case .removed: ("\(name) is no longer configured", "\(name) is no longer configured.")
        case .unsupported: ("\(name) is unavailable on this device", "\(name) is unavailable on this device.")
        case .unavailable: ("\(name) is unavailable", "\(name) is unavailable.")
        case .none:
            switch source.refreshState {
            case .stale: ("\(name) is out of date", "\(name) is out of date.")
            case .failed: ("\(name) could not refresh", "\(name) could not refresh.")
            case .removed: ("\(name) is no longer configured", "\(name) is no longer configured.")
            case .unsupported: ("\(name) is unavailable on this device", "\(name) is unavailable on this device.")
            case .current, .refreshing: permissionCopy(for: source.permissionState, name: name)
            }
        }
    }

    private static func permissionCopy(for permission: SourcePermissionState, name: String) -> (title: String, sentence: String) {
        return switch permission {
        case .denied, .notRequested, .restricted: ("\(name) access is off", "\(name) access is off.")
        case .revoked: ("\(name) access was revoked", "\(name) access was revoked.")
        case .unavailable, .authorized: ("\(name) is unavailable", "\(name) is unavailable.")
        }
    }

    private static func membership(of view: DayView, isBoundTo configuredIDs: Set<ConfiguredSourceScopeID>) -> Bool {
        switch view.membership {
        case .allConfigured:
            return true
        case let .exact(ids):
            return Set(ids).isSubset(of: configuredIDs)
        }
    }

    private static func disclosuresAreBound(_ disclosures: [PrivacySafeConflictDisclosure]) -> Bool {
        let disclosureIDs = disclosures.map(\.id)
        let targetKeys = disclosures.map { "\($0.visibleTarget.kind.rawValue)|\($0.visibleTarget.opaqueID)" }
        return Set(disclosureIDs).count == disclosureIDs.count
            && Set(targetKeys).count == targetKeys.count
            && disclosures.allSatisfy {
                $0.freshness == .current
                    && $0.reviewRoute.kind == .openExactReview
                    && $0.reviewRoute.opaqueRouteID?.isEmpty == false
                    && !$0.visibleTarget.opaqueID.isEmpty
                    && $0.allowedSourceLabel.map { !$0.isEmpty } ?? true
                    && $0.allowedOverlapWindow.map { $0.start < $0.end } ?? true
            }
    }

    nonisolated private static func isUsable(_ status: ProjectedSourceStatus) -> Bool {
        status.permissionState == .authorized
            && status.completeness == .complete
            && status.refreshState == .current
            && status.issueReason == nil
            && status.retainedEvidencePolicy == .doNotDisplay
    }

    private static func summary(
        included: Int,
        excluded: Int,
        completeness: ViewCompleteness,
        safety: SafetyCoverage
    ) -> String {
        let includedText = "\(included) source\(included == 1 ? "" : "s") included"
        let excludedText = "\(excluded) excluded"
        let completenessText = completeness == .current ? "view complete" : "view partial"
        let safetyText = safety == .complete ? "conflict check complete" : "conflict check limited"
        return [includedText, excludedText, completenessText, safetyText].joined(separator: " · ")
    }
}
