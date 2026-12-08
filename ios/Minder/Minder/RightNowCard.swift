import SwiftUI

/// A concrete SwiftUI boundary for the Today screen's most composition-heavy card.
///
/// `currentContent` is intentionally erased at this boundary. A physical launch
/// crashed while SwiftUI recursively resolved the card's generated generic metadata
/// as part of `ContentView.body`; keeping the card concrete prevents that root-view
/// expansion without changing the controls contained in the card.
struct RightNowCard: View {
    let status: String
    let emptyTitle: String
    let emptySummary: String
    let currentContent: AnyView?
    let emptyAccessibilityIdentifier: String?
    let emptySummaryAccessibilityIdentifier: String?

    var body: some View {
        VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
            header

            if let currentContent {
                currentContent
            } else {
                Text(emptyTitle)
                    .font(.headline)
                    .foregroundStyle(.minderInk)
                    .accessibilityIdentifier(emptyAccessibilityIdentifier ?? "")

                if !emptySummary.isEmpty {
                    emptySummaryText
                }
            }
        }
        .minderCard(.raised)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("right-now-card")
    }

    @ViewBuilder
    private var emptySummaryText: some View {
        let summary = Text(emptySummary)
            .font(.subheadline)
            .foregroundStyle(.minderSecondaryInk)
        if let emptySummaryAccessibilityIdentifier {
            summary.accessibilityIdentifier(emptySummaryAccessibilityIdentifier)
        } else {
            summary
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: MinderLayout.standardSpacing) {
                heading
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                statusIndicator
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
                heading
                statusIndicator
            }
        }
    }

    private var heading: some View {
        Label("RIGHT NOW", systemImage: "circle.fill")
            .font(.caption.weight(.bold))
            .foregroundStyle(.minderInk)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Right now")
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("right-now-heading")
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if status.isEmpty {
            EmptyView()
        } else if currentContent != nil {
            MinderStatusBadge(
                title: status,
                systemImage: "clock.fill",
                tone: .rose
            )
            .accessibilityLabel("Current status: \(status)")
            .accessibilityIdentifier("right-now-status")
        } else {
            Label(status, systemImage: "checkmark.circle")
                .font(.subheadline.bold())
                .foregroundStyle(.minderSecondaryInk)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Current status: \(status)")
                .accessibilityIdentifier("right-now-status")
        }
    }
}
