import SwiftUI

/// Presentation-only source status surface. Its callbacks hand opaque routes
/// back to the existing owner; this view does not interpret, persist, or write
/// source state.
struct TrustedDayTrustStatusSurface: View {
    let presentation: TrustedDayTrustStatusPresentation
    let onSelectView: (DayViewID) -> Void
    let onInspectSources: () -> Void
    /// View management is intentionally absent until its owner is mounted.
    /// Passing `nil` keeps both destinations free of a dead control.
    let onManageViews: (() -> Void)?
    let onRecovery: (SourceRecoveryRoute) -> Void
    let onCompareConflict: (SourceRecoveryRoute) -> Void

    var body: some View {
        Group {
            switch presentation.authority {
            case .unavailable:
                unavailableContent
            case .trusted where presentation.projection != nil && presentation.sourceStatus != nil:
                trustedContent
            case .trusted:
                // A trusted surface without its already-authorized status
                // cannot safely reconstruct one from a different input.
                unavailableContent
            }
        }
        .accessibilityIdentifier("trusted-day-trust-status-surface")
    }

    private var unavailableContent: some View {
        VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
            Text(presentation.heading)
                .font(.headline)
            Text(presentation.summary)
                .font(.subheadline)
                .foregroundStyle(.minderSecondaryInk)
        }
        .minderCard(.quiet)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(presentation.heading). \(presentation.summary)")
        .accessibilityIdentifier("trusted-day-trust-status-unavailable")
    }

    private var trustedContent: some View {
        VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
            VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
                Text(presentation.heading)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("trusted-day-trust-status-heading")
                Text(presentation.summary)
                    .font(.subheadline)
                    .foregroundStyle(.minderSecondaryInk)
                    .accessibilityIdentifier("trusted-day-trust-status-summary")
            }
            if let projection = presentation.projection,
               let sourceStatus = presentation.sourceStatus {
                TrustedDayScopeRow(
                    viewOptions: presentation.viewOptions,
                    projection: projection,
                    sourceStatus: sourceStatus,
                    onSelectView: onSelectView,
                    onInspectSources: onInspectSources,
                    onRecovery: forwardRecovery,
                    onManageViews: onManageViews
                )
            }
            NavigationLink {
                SourceListView(
                    sourceStatuses: presentation.sourceStatuses,
                    dayViews: presentation.dayViews,
                    onRecovery: forwardRecovery,
                    onManageViews: onManageViews
                )
            } label: {
                Label("View all sources", systemImage: "list.bullet")
                    .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight, alignment: .leading)
            }
            .accessibilityHint("Opens deliberate source inspection")
            .accessibilityIdentifier("trusted-day-trust-status-view-all-sources")
            ForEach(presentation.conflicts, id: \.id) { disclosure in
                CrossViewConflictCard(disclosure: disclosure, onCompare: forwardConflictRecovery)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityIdentifier("trusted-day-trust-status-authoritative")
    }

    private var accessibilitySummary: String {
        guard let sourceStatus = presentation.sourceStatus else {
            return "\(presentation.heading). \(presentation.summary)"
        }
        return "\(presentation.heading). \(presentation.summary). \(sourceStatus.title)."
    }

    private func forwardRecovery(_ route: SourceRecoveryRoute) {
        TrustedDayTrustStatusPresentation.forwardRecovery(route, to: onRecovery)
    }

    private func forwardConflictRecovery(_ route: SourceRecoveryRoute) {
        TrustedDayTrustStatusPresentation.forwardRecovery(route, to: onCompareConflict)
    }
}
