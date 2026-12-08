import SwiftUI

struct IntelligenceReviewChoicesSection: View {
    let proposal: IntelligenceReviewProposal
    let choose: (IntelligenceReviewChoice) -> Void

    var body: some View {
        Section("Your choices") {
            ForEach(Array(proposal.offeredChoices).sorted { $0.rawValue < $1.rawValue }) { choice in
                IntelligenceReviewChoiceButton(choice: choice, choose: choose)
            }
        }
    }
}
