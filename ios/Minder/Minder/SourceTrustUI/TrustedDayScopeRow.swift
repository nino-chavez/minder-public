import SwiftUI

struct TrustedDayScopeRow: View {
    let viewOptions: [DayViewSelectionPresentation]
    let projection: TrustedProjection
    /// Already derived from the exact presentation pair. Do not recompute this
    /// from unscoped source statuses here: that could hide a permitted recovery
    /// route or downgrade an explicit refreshing state to generic partial.
    let sourceStatus: SourceStatusPresentation
    let onSelectView: (DayViewID) -> Void
    let onInspectSources: () -> Void
    let onRecovery: (SourceRecoveryRoute) -> Void
    var onManageViews: (() -> Void)?

    var body: some View {
        let activeView = viewOptions.first(where: \.isSelected)
        let status = sourceStatus
        VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
            if status.kind == .current {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: MinderLayout.standardSpacing) {
                        picker
                        Spacer(minLength: 0)
                        sourceStatusButton(status)
                    }
                    VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
                        picker
                        sourceStatusButton(status)
                    }
                }
            } else {
                // A degraded status is safety information. Keep it stacked so
                // Dynamic Type and long source names never trade explanation
                // or recovery clarity for a compact one-line control.
                VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
                    picker
                    sourceStatusButton(status)
                }
            }
            if let scopeDetail = scopeDetail(for: activeView, projection: projection) {
                Text(scopeDetail)
                    .font(.subheadline)
                    .foregroundStyle(.minderSecondaryInk)
            }
            if status.kind == .partial || status.kind == .limited || status.kind == .refreshing || status.kind == .noSources {
                Text(status.detail)
                    .font(.subheadline)
                    .foregroundStyle(.minderSecondaryInk)
                if status.recoveryRoute.kind != .none {
                    Button {
                        onRecovery(status.recoveryRoute)
                    } label: {
                        Text(recoveryTitle(for: status.recoveryRoute))
                            .frame(
                                minWidth: MinderLayout.minimumControlHeight,
                                minHeight: MinderLayout.minimumControlHeight
                            )
                    }
                    .buttonStyle(.bordered)
                    .frame(
                        minWidth: MinderLayout.minimumControlHeight,
                        minHeight: MinderLayout.minimumControlHeight
                    )
                    .accessibilityIdentifier("trusted-day-source-recovery")
                }
            }
        }
        .minderCard(status.kind == .partial || status.kind == .limited ? .gold : .quiet)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trusted-day-scope-row")
    }

    private var picker: some View {
        DayViewPicker(views: viewOptions, onSelect: onSelectView, onManage: onManageViews)
    }

    private func sourceStatusButton(_ status: SourceStatusPresentation) -> some View {
        Button {
            if status.recoveryRoute.kind == .none { onInspectSources() } else { onRecovery(status.recoveryRoute) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: MinderLayout.compactSpacing) {
                Image(systemName: status.systemImage)
                Text(status.title)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline.bold())
            .foregroundStyle(status.kind == .partial || status.kind == .limited ? .minderGold : .minderSecondaryInk)
            .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight, alignment: .leading)
        }
        .accessibilityLabel(status.title)
        .accessibilityHint(DayViewAccessibilityPresentation.statusHint(status))
        .accessibilityIdentifier("trusted-day-source-status")
    }

    private func scopeDetail(for activeView: DayViewSelectionPresentation?, projection: TrustedProjection) -> String? {
        guard projection.excludedSourceCount > 0 else { return nil }
        let viewName = activeView?.name ?? "This view"
        return "\(projection.excludedSourceCount) configured source\(projection.excludedSourceCount == 1 ? " is" : "s are") outside \(viewName)."
    }

    private func recoveryTitle(for route: SourceRecoveryRoute) -> String {
        switch route.kind {
        case .openSettings: "Open Settings"
        case .retryRefresh: "Try again"
        case .reconfigureSource: "Choose sources"
        case .removeFromDayView: "Edit Day view"
        case .viewSource: "Review source"
        case .openExactReview: "Compare records"
        case .none: "View sources"
        }
    }
}
