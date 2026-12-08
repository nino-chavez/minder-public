import SwiftUI

/// Reusable hostable review surface. It only presents the injected exact
/// proposal; it does not look up, navigate to, or write a source item.
struct IntelligenceReviewView: View {
    @Bindable var controller: IntelligenceReviewController
    @AccessibilityFocusState private var completionFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let outcome = controller.outcome {
                    IntelligenceReviewOutcomeView(
                        outcome: outcome,
                        returnFocus: controller.returnFocus
                    )
                    .accessibilityFocused($completionFocused)
                    .onAppear { completionFocused = true }
                } else {
                    IntelligenceReviewDetailView(
                        proposal: controller.proposal,
                        choose: { controller.choose($0) },
                        deferProposal: { controller.deferProposal() },
                        dismissProposal: { controller.dismissProposal() }
                    )
                }
            }
            .navigationTitle("Review suggestion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: controller.cancel)
                        .accessibilityIdentifier("intelligence-review-cancel")
                }
            }
        }
    }
}
