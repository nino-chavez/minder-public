import SwiftUI

struct IntelligenceReviewRecoverySection: View {
    let deferProposal: () -> Void
    let dismissProposal: () -> Void

    var body: some View {
        Section {
            Button("Decide later", action: deferProposal)
                .buttonStyle(MinderSecondaryButtonStyle())
                .accessibilityHint("Keeps this review available without changing anything")
                .accessibilityIdentifier("intelligence-review-defer")
            Button("Dismiss suggestion", role: .destructive, action: dismissProposal)
                .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight)
                .accessibilityHint("Stops this suggestion. It does not cancel or change a source item")
                .accessibilityIdentifier("intelligence-review-dismiss")
        }
    }
}
