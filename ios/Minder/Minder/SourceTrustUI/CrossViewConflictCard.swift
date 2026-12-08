import SwiftUI

/// Displays only the privacy-filtered disclosure supplied by the contract.
struct CrossViewConflictCard: View {
    let disclosure: PrivacySafeConflictDisclosure
    let onCompare: (SourceRecoveryRoute) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MinderLayout.compactSpacing) {
            Label("Possible conflict outside this Day view", systemImage: "exclamationmark.triangle")
                .font(.headline)
                .foregroundStyle(.minderRose)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.minderSecondaryInk)
            Button("Compare records") { onCompare(disclosure.reviewRoute) }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("trusted-day-compare-conflict-\(disclosure.id.uuidString)")
        }
        .minderCard(.rose)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Possible conflict outside this Day view. \(detail)")
    }

    private var detail: String {
        let source = disclosure.allowedSourceLabel ?? "another configured source"
        guard let window = disclosure.allowedOverlapWindow else {
            return "Another configured source may overlap this time."
        }
        return "\(source.capitalized) overlaps \(window.start.formatted(date: .omitted, time: .shortened))–\(window.end.formatted(date: .omitted, time: .shortened))."
    }
}
