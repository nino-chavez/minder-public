import SwiftUI

/// A presentation-only review for one visible commitment. It deliberately has
/// no excluded-source fields and delegates every choice to its eventual owner.
struct CrossViewConflictReviewView: View {
    let resolution: CrossViewConflictReviewResolver.Resolution
    let onAction: (CrossViewConflictReviewResolver.Action) -> Void

    @Environment(\.dismiss) private var dismiss

    init(
        presentation: TrustedDayTrustStatusPresentation?,
        visibleTarget: ExactTargetIdentity,
        requestedRoute: SourceRecoveryRoute,
        onAction: @escaping (CrossViewConflictReviewResolver.Action) -> Void
    ) {
        resolution = CrossViewConflictReviewResolver.resolve(
            presentation: presentation,
            visibleTarget: visibleTarget,
            requestedRoute: requestedRoute
        )
        self.onAction = onAction
    }

    var body: some View {
        ScrollView {
            Group {
                switch resolution {
                case let .ready(review):
                    readyContent(review)
                case .unavailable:
                    unavailableContent
                }
            }
            .padding(.horizontal, MinderLayout.standardSpacing)
            .padding(.vertical, MinderLayout.standardSpacing)
        }
        .navigationTitle("Review conflict")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("trusted-day-conflict-review")
    }

    private func readyContent(_ review: CrossViewConflictReviewResolver.ReadyReview) -> some View {
        VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
            Label("Review possible conflict", systemImage: "exclamationmark.triangle")
                .font(.headline)
                .foregroundStyle(.minderRose)
            Text(reviewCopy(for: review.reason))
                .font(.body)
            Text("This review is tied to the visible commitment you opened. The other source stays private.")
                .font(.subheadline)
                .foregroundStyle(.minderSecondaryInk)
            Text("These choices do not change Calendar or save a decision here.")
                .font(.subheadline)
                .foregroundStyle(.minderSecondaryInk)
            actionButton("Open All sources", action: .openAllSources)
            actionButton("Keep separate", action: .keepSeparate)
            actionButton("Close", action: .close)
        }
        .minderCard(.rose)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Review possible conflict. This review is tied to the visible commitment you opened. The other source stays private.")
    }

    private var unavailableContent: some View {
        VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
            ContentUnavailableView(
                "Review unavailable",
                systemImage: "exclamationmark.triangle",
                description: Text("This exact review is no longer available. Calendar was not changed.")
            )
            actionButton("Close", action: .close)
        }
        .minderCard(.quiet)
    }

    private func actionButton(
        _ title: LocalizedStringKey,
        action: CrossViewConflictReviewResolver.Action
    ) -> some View {
        Button {
            onAction(action)
            dismiss()
        } label: {
            Text(title)
                .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier(accessibilityIdentifier(for: action))
    }

    private func reviewCopy(for reason: ConflictDisclosureReason) -> String {
        switch reason {
        case .overlappingTime:
            "Another configured source may overlap this time."
        case .conflictingScheduleFact:
            "Another configured source may not agree with this commitment."
        case .unavailableComparisonEvidence:
            "Minder cannot verify the comparison details right now."
        }
    }

    private func accessibilityIdentifier(for action: CrossViewConflictReviewResolver.Action) -> String {
        switch action {
        case .openAllSources:
            "trusted-day-conflict-review-open-all-sources"
        case .keepSeparate:
            "trusted-day-conflict-review-keep-separate"
        case .close:
            "trusted-day-conflict-review-close"
        }
    }
}
