import SwiftUI

/// The same deterministic travel facts shown in the Share extension, rendered
/// before the host-side activity editor is saved.
struct TravelReviewFactsView: View {
    let proposal: TravelIntakeProposal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MinderStatusBadge(title: "Travel source · review", systemImage: "airplane", tone: .gold)
            ForEach(TravelIntakePresentation.detailLines(for: proposal), id: \.self) { line in
                Text(line)
            }
            ForEach(proposal.uncertainties, id: \.self) { uncertainty in
                Label(TravelIntakePresentation.uncertaintyDescription(uncertainty), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.minderGold)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Travel details. \(TravelIntakePresentation.detailLines(for: proposal).joined(separator: ". "))")
        .accessibilityIdentifier("shared-pending-travel-details")
    }
}
