import SwiftUI

struct IntelligenceReviewDetailView: View {
    let proposal: IntelligenceReviewProposal
    let choose: (IntelligenceReviewChoice) -> Void
    let deferProposal: () -> Void
    let dismissProposal: () -> Void

    var body: some View {
        Form {
            IntelligenceReviewExplanationSection(proposal: proposal)
            if proposal.readiness == .ready {
                IntelligenceReviewChoicesSection(proposal: proposal, choose: choose)
                IntelligenceReviewRecoverySection(deferProposal: deferProposal, dismissProposal: dismissProposal)
            } else {
                Section("Fresh review needed") {
                    Text("Minder cannot offer actions until the exact item and evidence are current. Nothing changed.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.minderCanvas)
    }
}
